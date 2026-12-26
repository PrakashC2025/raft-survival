extends CharacterBody3D
const SURFACES := preload("res://scripts/object_materials.gd")
const PICKUP := preload("res://scenes/food_pickup.tscn")
const CONTACT:=preload("res://scripts/contact_audio.gd")
const DATA:=preload("res://scripts/animal_data.gd")
const RIG:=preload("res://scripts/animal_rig.gd")
const IN_VIEW:=preload("res://scripts/in_view.gd")
var species := "Crab"
var animal_id := ""
var home := Vector3.ZERO
var health := 30.0
var respawn := 0.0
var alarm := 0.0
## "idle", "wander", "alert", "charge", "flee" or "return".
var state := "idle"
var chase_time := 0.0
var _bite := 0.0
var _time := 0.0
var _sample := 0.15
var _legs: Array[Dictionary] = []
var _model: Node3D
var _rig: RefCounted
var _near:=true
var _player: Node3D
var _swimming:=false
var _projectile_hit:=false
var _combat_audio: AudioStreamPlayer3D
# Steering: decisions set the wishes, every physics frame eases toward them.
var _heading := 0.0
var _speed := 0.0
var _yaw_rate := 0.0
var _want_heading := 0.0
var _want_speed := 0.0
var _turn_limit := 2.0
var _knock := Vector3.ZERO
var _goal := Vector3.ZERO
var _left := 1.0
var _idle_kind := "stand"
var _calm := 0.0
var _lost := 0.0
var _chase_limit := 13.0
# Body language, one set per individual so a herd never moves in step.
var _rng := RandomNumberGenerator.new()
var _size := 1.0
var _temper := 1.0
var _phase := 0.0
var _stride_phase := 0.0
var _stride := 0.0
var _move_blend := 0.0
var _last_at := Vector3.ZERO
var _ground_speed := 0.0
var _floor_offset := 0.0
var _floor_normal := Vector3.UP
var _pitch := 0.0
var _look := 0.0
var _flinch := 0.0
var _frame := 0
var _held := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _started := false
func maximum_health() -> float:return DATA.health(species)
## How far from home it will go. Crocodiles may follow a boat a little further.
static var _outline: ShaderMaterial
## Shared faint edge light, so animals can be told from the ground after dark.
static func night_outline() -> ShaderMaterial:
	if _outline==null:
		_outline=ShaderMaterial.new();_outline.shader=preload("res://shaders/night_outline.gdshader")
	return _outline

func home_radius() -> float:
	if species=="Crocodile" and _player!=null and is_instance_valid(_player.get("boat_vehicle")):return DATA.CROC_BOAT_LEASH
	return float(DATA.TABLE[species].leash)
func is_predator() -> bool:return species in ["Boar","Crocodile"]
func _ready() -> void:
	add_to_group("huntable_animal")
	collision_layer = 2
	collision_mask = 1
	health = maximum_health()
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.27 if species == "Boar" else (0.25 if species == "Turtle" else 0.15)
	shape.height = 1.0 if species == "Boar" else shape.radius * 2
	collision.shape = shape
	collision.position.y = shape.height * 0.5
	if species=="Crocodile":
		var box:=BoxShape3D.new();box.size=Vector3(.8,.55,2.7);collision.shape=box;collision.position=Vector3(0,.25,.12)
	add_child(collision)
	_model=RIG.create(species)
	add_child(_model)
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if species in ["Boar","Crocodile"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(node as MeshInstance3D).visibility_range_end = 65
		(node as MeshInstance3D).material_overlay = night_outline()
	_rng.seed=hash(animal_id) if not animal_id.is_empty() else randi()
	_size=_rng.randf_range(.92,1.1);_temper=_rng.randf_range(.9,1.1);_phase=_rng.randf()*TAU
	_stride_phase=_rng.randf();_time=_rng.randf()*20.0;_left=_rng.randf_range(.5,4.0);_frame=_rng.randi()%3
	_model.scale=Vector3.ONE*_size
	_build_rig()
	floor_snap_length=.35
	_ray.collision_mask=1;_ray.exclude=[get_rid()]
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_combat_audio=AudioStreamPlayer3D.new();_combat_audio.name="AnimalContactAudio";_combat_audio.unit_size=10;_combat_audio.max_distance=45;_combat_audio.max_polyphony=3;add_child(_combat_audio)

func _contact_sound(attacking: bool) -> void:
	# Recorded wet/body and hide contacts; these are impacts, not animal voices.
	_combat_audio.stream=CONTACT.pick_action("animal_snap" if attacking else "body_impact")
	_combat_audio.volume_db=-4 if attacking else -7
	_combat_audio.pitch_scale=.62 if species=="Crocodile" else .83
	_combat_audio.play()

## The skeleton, and one marker on each sole where the foot really is.
func _build_rig() -> void:
	_rig=RIG.new(_model,species)
	for leg in _rig.legs:
		var mark:=Marker3D.new();mark.position=leg.sole;_model.add_child(mark)
		_legs.append({"node":mark,"rest":Transform3D.IDENTITY,"tip":Vector3.ZERO,"offset":leg.offset})

var _turns := 0
var _owed := 0.0
var _seen := true
var every_step := false            # never takes turns (the tests measure step by step)
var _still := 0.0                 # seconds the legs have stood without a step
var _asleep := 0                   # steps to leave out while the player is on another island
var _slept := 0.0
func _physics_process(delta: float) -> void:
	if _asleep>0:_asleep-=1;_slept+=delta;return
	if _slept>0.0:delta+=_slept;_slept=0.0
	_time += delta
	_bite = maxf(0, _bite - delta)
	alarm = maxf(0, alarm - delta)
	_calm = maxf(0, _calm - delta)
	_flinch = maxf(0, _flinch - delta)
	if respawn > 0:
		respawn = maxf(0, respawn - delta)
		# Nothing comes back to life while the survivor is still around.
		if respawn <= 0 and _player!=null and _flat(home,_player.global_position)<90.0: respawn = 5.0
		if respawn <= 0:
			health = maximum_health()
			visible = true
			collision_layer = 2
			global_position = home
			_rest()
		return
	if _player == null:
		return
	var distance := global_position.distance_squared_to(_player.global_position)
	if distance > 4225:
		_asleep=30 if distance>14400.0 else 6
		return
	if not _started:
		_started=true;_heading=rotation.y-_side_turn();_want_heading=_heading;_last_at=global_position
	# Up to 41 animals share a frame: those further off take turns, with longer
	# steps. Only the near ones move in every frame.
	_turns+=1;_owed+=delta
	# Outside the picture they live on at a slower beat; coming into it they are posed at once.
	var seen:=IN_VIEW.seen(self,global_position);var fresh:=seen and not _seen;_seen=seen
	var every:=1 if every_step or fresh or _knock!=Vector3.ZERO or state=="charge" else ((2 if distance<100.0 else 6) if not seen else ((1 if distance<36.0 or state in ["alert","flee"] else 2) if distance<240.0 else (2 if distance<784.0 else (4 if distance<1764.0 else 6))))
	if (_turns+get_instance_id())%every!=0:return
	var owed:=minf(_owed,.2);_owed=0.0
	delta=owed
	_sample += delta
	if _sample >= 0.15:
		var step := minf(_sample, 0.3)
		_sample = 0
		_think(step)
	_move(delta)
	# Beyond 30 m the pose only refreshes every third frame.
	_frame+=1;_held+=delta
	if seen and distance<900.0 or _frame%3==0:
		_animate_motion(_held,distance)
		_held=0.0

func _rest() -> void:
	state="idle";_left=_rng.randf_range(1.0,3.0);_speed=0;_want_speed=0;_yaw_rate=0;_knock=Vector3.ZERO
	velocity=Vector3.ZERO;chase_time=0;_calm=0;alarm=0;_last_at=global_position

func _side_turn() -> float:return PI*.5 if species=="Crab" else 0.0

func _enter(next: String,time: float=0.0) -> void:
	state=next;_left=time

func _flat(from: Vector3,to: Vector3) -> float:return Vector2(to.x-from.x,to.z-from.z).length()

func _sees_player(aboard: bool) -> bool:
	var query:=PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.4,_player.global_position,1,[get_rid(),_player.get_rid()])
	if aboard and species=="Crocodile":query.exclude=[get_rid(),_player.get_rid(),(_player.get("boat_vehicle") as CharacterBody3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _face(point: Vector3) -> void:
	var direction:=point-global_position
	if Vector2(direction.x,direction.z).length_squared()>.01:_want_heading=DATA.heading_of(direction)

## Ten-ish times a second: decide where to look, where to go and how fast.
func _think(step: float) -> void:
	var row: Dictionary=DATA.TABLE[species]
	var aboard: bool=is_instance_valid(_player.get("boat_vehicle"))
	var away:=_flat(global_position,_player.global_position)
	var from_home:=_flat(home,global_position)
	var leash:=home_radius()
	var walk:=float(row.walk)*_temper
	var run:=float(row.run)*_temper
	_turn_limit=float(row.turn)
	_want_speed=0.0
	_left-=step
	var titan:=DATA.titan_near(get_tree(),global_position)
	var scare: Node3D=titan
	if scare==null and is_predator() and state in ["alert","charge"]:scare=DATA.fire_near(get_tree(),global_position)
	var alarmed:=alarm>0
	var hunting:=false
	if scare!=null:
		# No beast hunts while the stones are walking: everything runs from them.
		if state!="flee":_enter("flee",2.0)
		_left=maxf(_left,1.5)
		_goal=global_position*2.0-scare.global_position
	elif is_predator():
		var prey: bool=Stats.health>0 and _player.global_position.y>(-2.0 if species=="Crocodile" else .2) and (species=="Crocodile" or (not aboard and _player.get("is_swimming")!=true))
		var notice:=(40.0 if aboard else 14.0) if alarmed else ((24.0 if aboard else 12.0) if species=="Crocodile" else 10.0)
		if species=="Crocodile" and aboard:notice=maxf(notice,24.0)
		if state in ["idle","wander","return"]:
			var ready: bool=(_calm<=0 or alarmed) and from_home<leash-2.0
			if prey and ready and away<notice and DATA.fire_near(get_tree(),global_position)==null and _sees_player(aboard):
				# Stare first; a survivor right on top of it gets no warning.
				_enter("alert",0.0 if away<3.5 else (.35 if away<6.0 or alarmed else _rng.randf_range(.7,1.3)))
				chase_time=0.0;_lost=0.0;_chase_limit=_rng.randf_range(12.0,15.0)
		if state=="alert":
			_face(_player.global_position)
			if not prey or away>notice*1.4:_enter("idle",1.0)
			elif _left<=0:
				_enter("charge")
				if species=="Crocodile" and (aboard or _player.get("is_swimming")==true):_sea_alarm()
		if state=="charge":
			chase_time+=step
			_lost=0.0 if _sees_player(aboard) else _lost+step
			if aboard:alarm=maxf(alarm,1.0)
			if not prey or chase_time>_chase_limit or from_home>leash or _lost>2.5 or (not alarmed and away>notice*1.6):
				_enter("return");_calm=12.0;alarm=0.0
			else:
				hunting=true
				_face(_player.global_position)
				_want_speed=run if away>1.3 else 0.0
				# A committed rush turns wide, so it can be side-stepped.
				if away<6.0 and _speed>1.5:_turn_limit=float(row.turn)*.7
	else:
		if away<(14.0 if alarmed else 6.0) and state!="flee":_enter("flee",1.5)
		if state=="flee" and away<(16.0 if alarmed else 7.5):
			_left=maxf(_left,.8);_goal=global_position*2.0-_player.global_position
	match state:
		"flee":
			_face(_goal)
			_want_heading+=sin(_time*3.1+_phase)*.45
			_want_speed=run
			if _left<=0:_enter("return" if from_home>float(row.roam) else "idle",_rng.randf_range(1.0,3.0))
		"return":
			_face(home)
			_want_speed=walk
			if from_home<2.0:_enter("idle",_rng.randf_range(1.5,5.0))
		"wander":
			_face(_goal)
			var left_to_go:=_flat(global_position,_goal)
			_want_heading+=sin(_time*.7+_phase)*.55*clampf(left_to_go/3.0,0.0,1.0)
			_want_speed=walk
			if left_to_go<.7 or _left<=0:
				_enter("idle",_rng.randf_range(1.5,6.0))
				_idle_kind=["stand","graze","graze","look"][_rng.randi()%4]
		"idle":
			if _left<=0:
				var angle:=_rng.randf()*TAU
				_goal=home+Vector3(cos(angle),0,sin(angle))*float(row.roam)*sqrt(_rng.randf())
				_enter("wander",_rng.randf_range(6.0,14.0))
			var rain := get_tree().get_first_node_in_group("rain_system")
			if not is_predator() and rain != null and rain.call("is_raining") and not alarmed:_left=maxf(_left,1.0) # shelter in storms
	if hunting or state=="charge":_try_bite(aboard)
	_check_path(titan!=null)

func _sea_alarm() -> void:
	if _player.has_method("on_sea_attack"):_player.call("on_sea_attack",self)

func _try_bite(aboard: bool) -> void:
	var reach:=5.0 if species=="Crocodile" else 2.8
	if _bite>0 or Stats.health<=0 or global_position.distance_squared_to(_player.global_position)>=reach*reach:return
	# Teeth reach across the ground, not up to someone climbing or flying away.
	if _player.global_position.y-global_position.y>(1.9 if not aboard else 3.0) or _player.get_node("ExoSuit").flying:return
	# It has to be facing the survivor to bite.
	var to:=_player.global_position-global_position
	if Vector2(to.x,to.z).length()>.6 and absf(angle_difference(_heading,DATA.heading_of(to)))>1.2:return
	if not _sees_player(aboard):return
	_contact_sound(true)
	if aboard or _player.get("is_swimming")==true:_sea_alarm()
	if aboard and species=="Crocodile":_player.get("boat_vehicle").call("_water_contact",-3.0)
	Stats.change_health(-_player.get_node("ExoSuit").bite(14.0 if species=="Crocodile" else 10.0))
	_bite = 2
	_player.call("_hud_toast", species.to_upper()+" ATTACK · KEEP YOUR DISTANCE")

## Land animals stop at the water, at a raft and at the edge of their range.
func _walkable(heading: float,ahead: float,titan: bool) -> bool:
	var next := global_position + DATA.forward_of(heading) * ahead
	var from_home:=_flat(home,next)
	if from_home>home_radius()+(15.0 if titan else 0.0) and from_home>_flat(home,global_position):return false
	var ground := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(next+Vector3.UP*2,next+Vector3.DOWN*3,1,[get_rid()]))
	if species=="Crocodile":
		_swimming=ground.is_empty() or Vector3(ground.position).y<-.12
		return true
	if ground.is_empty() or Vector3(ground["position"]).y < 0.20:return false
	var above: Node=ground.collider
	while above!=null:
		if above.is_in_group("raft") or above.is_in_group("player_boat"):return false
		above=above.get_parent()
	return true

func _check_path(titan: bool) -> void:
	if _want_speed<=0.0 and _speed<.1:return
	var ahead:=maxf(.6,_speed*.6)
	if not _walkable(_heading,ahead,titan):
		_speed=0.0
		if state=="wander":_goal=home
	if not _walkable(_want_heading,ahead,titan):
		_want_speed=0.0
		if state=="wander":_enter("idle",_rng.randf_range(.5,2.0));_goal=home

## Turn rate and acceleration are limited, so nothing snaps round or starts at
## full speed. An animal facing the wrong way turns before it sets off.
func _move(delta: float) -> void:
	var row: Dictionary=DATA.TABLE[species]
	var off:=wrapf(_want_heading-_heading,-PI,PI)
	var rate:=clampf(off*4.0,-_turn_limit,_turn_limit)
	_yaw_rate=move_toward(_yaw_rate,rate,_turn_limit*5.0*delta)
	_heading=wrapf(_heading+_yaw_rate*delta,-PI,PI)
	var target:=_want_speed*clampf(cos(off)*1.25,0.0,1.0)
	_speed=move_toward(_speed,target,float(row.accel)*(1.0 if target>_speed else 2.0)*delta)
	rotation.y=_heading+_side_turn()
	var forward:=DATA.forward_of(_heading)
	velocity.x=forward.x*_speed+_knock.x
	velocity.z=forward.z*_speed+_knock.z
	_knock=_knock.move_toward(Vector3.ZERO,delta*14.0)
	if species=="Crocodile" and _swimming:
		var ocean:=get_tree().get_first_node_in_group("ocean")
		var water_y: float=float(ocean.call("get_height",global_position)) if ocean!=null else 0.0
		global_position.y=move_toward(global_position.y,water_y-.23,delta*2);velocity.y=0
	# On the ground the snap holds it down; falling into the floor cost a second slide.
	else:velocity.y = -.05 if is_on_floor() and species!="Crocodile" else maxf(-3.0, velocity.y - 9.8 * delta)
	# A resting animal on the ground needs no physics step.
	if _speed>0.0 or _knock!=Vector3.ZERO or _swimming or not is_on_floor():
		# move_and_slide() knows one physics step only; a longer turn moves as far.
		var pace:=clampf(delta*Engine.physics_ticks_per_second,1.0,6.0)
		velocity*=pace;move_and_slide();velocity/=pace

## One reused query for the rays cast while posing.
func _cast(from: Vector3,to: Vector3) -> Dictionary:
	_ray.from=from;_ray.to=to
	return get_world_3d().direct_space_state.intersect_ray(_ray)

var _stood:=9.0
var _stood_at:=Vector3.INF
var _stood_hit:={}
## Sits the body on the ground under it, tilted to the slope.
func _plant(delta: float,distance: float) -> void:
	var offset:=0.0;var normal:=Vector3.UP
	if not _swimming:
		# The ground under a resting animal is looked up once a second.
		_stood+=delta
		if _stood>1.0 or _stood_at.distance_squared_to(global_position)>.0009:
			_stood=0.0;_stood_at=global_position
			_stood_hit=_cast(global_position+Vector3.UP*.7,global_position+Vector3.DOWN*1.3)
		var hit:=_stood_hit
		if not hit.is_empty():
			offset=clampf(Vector3(hit.position).y-global_position.y,-.8,.3);normal=hit.normal
			if normal.y<.75:normal=Vector3.UP.slerp(normal.normalized(),.6)
	_floor_offset=offset if absf(offset-_floor_offset)<.3 else move_toward(_floor_offset,offset,delta*4.0)
	_floor_normal=_floor_normal.lerp(normal.normalized(),1.0-exp(-delta*10.0)).normalized()
	var local:=global_basis.inverse()*_floor_normal
	var tilt:=Basis(Quaternion(Vector3.UP,local.normalized()))
	_model.transform=Transform3D(tilt.scaled_local(Vector3.ONE*_size),Vector3(0,_floor_offset,0))
	# One short ray per footfall is cheap; very far animals do without it.
	_near=distance<=900.0

## Ground height under a foot that is just touching down.
func _floor_at(point: Vector3) -> float:
	var under:=_cast(point+Vector3.UP*.35,point+Vector3.DOWN*.45)
	return point.y if under.is_empty() else Vector3(under.position).y

func _animate_motion(delta: float,distance: float=0.0) -> void:
	if delta<=0.0:return
	var moved:=_flat(_last_at,global_position);_last_at=global_position
	if moved>1.5:moved=0.0;_rig.release()
	_ground_speed=lerpf(_ground_speed,moved/delta,1.0-exp(-delta*14.0))
	_plant(delta,distance)
	_pose_body(delta)
	# Standing still some way off: only the breath moves, the legs stay as they were set.
	if distance>144.0 and moved<.0005 and _move_blend<=0.0 and _flinch<=0.0 and absf(_yaw_rate)<=.35 and state!="alert":
		_still+=delta
		if _still>.6:return
	else:_still=0.0
	_pose_legs(delta,moved)

## One full leg cycle per stride of ground covered. Feet that are down stay on
## their spot in the world (see AnimalRig.walk), so they cannot slide.
func _pose_legs(delta: float,moved: float) -> void:
	var row: Dictionary=DATA.TABLE[species]
	var walk:=float(row.walk)
	var pace:=clampf((_ground_speed-walk*1.15)/(float(row.run)-walk*1.15),0.0,1.0)
	# Eased, so a change of pace never makes a planted foot jump.
	_stride=move_toward(_stride,lerpf(float(row.stride),float(row.run_stride),pace)*clampf(_ground_speed/walk,.45,1.0),delta*.8) if _stride>0.0 else float(row.stride)*.45
	var reach: float={"Boar":.3,"Crocodile":.55,"Crab":.2,"Turtle":.25}[species]
	_stride_phase=fposmod(_stride_phase+(moved/_size+absf(_yaw_rate)*delta*reach)/_stride,1.0)
	_move_blend=move_toward(_move_blend,1.0 if _ground_speed>.04 or absf(_yaw_rate)>.35 else 0.0,delta*5.0)
	if species=="Crocodile" and _swimming:
		# Legs trail along the flanks; the tail does the work.
		_rig.release()
		for index in 4:
			var side:=-1.0 if index%2==0 else 1.0
			_rig.turn("leg%d_a"%index,0,side*(1.25 if index<2 else -1.3),side*.12)
			_rig.turn("leg%d_b"%index,0,side*(.3 if index<2 else -.1));_rig.turn("leg%d_c"%index,0)
	else:
		var travel:=Vector3.FORWARD.rotated(Vector3.UP,-_side_turn())*clampf(_ground_speed/(walk*.6),0.0,1.0)
		_rig.walk(_stride_phase,_stride,pace,_move_blend,travel,float(row.lift),delta,_floor_at if _near else Callable())
		# A boar paws the ground while it makes up its mind.
		if state=="alert" and species=="Boar" and _move_blend<.5:
			var scrape:=sin(_time*9.0)
			_rig.release();_rig.solve(1,(_rig.legs[1].sole as Vector3)+Vector3(0,maxf(0.0,cos(_time*9.0))*.08,scrape*.11),maxf(0.0,-scrape)*.8)
	for index in _legs.size():
		(_legs[index].node as Node3D).position=_rig.legs[index].at
		_legs[index].offset=_rig.legs[index].offset

## Breathing, grazing, looking about, leaning into turns, lunging and flinching.
func _pose_body(delta: float) -> void:
	var running:=clampf(_ground_speed/float(DATA.TABLE[species].run),0.0,1.0)
	var resting:=state=="idle" and _ground_speed<.05
	var graze:=resting and _idle_kind=="graze"
	var nod:=0.0;var look:=0.0
	if graze:nod=-1.0
	elif resting and _idle_kind=="look":look=sin(_time*.9+_phase)*.55+sin(_time*2.3)*.08
	if state in ["alert","charge"] and is_instance_valid(_player):
		# The head stays on whoever it is watching.
		var to:=_model.global_transform.affine_inverse()*_player.global_position
		look=clampf(atan2(-to.x,-to.z),-.7,.7)
	_pitch=lerpf(_pitch,nod,1.0-exp(-delta*3.0))
	_look=lerpf(_look,look,1.0-exp(-delta*4.0))
	var close:=0.0
	if state=="charge" and is_instance_valid(_player):close=clampf(2.0-global_position.distance_to(_player.global_position)*.5,0.0,1.0)
	# `attack` runs 0..1 through one strike.
	var attack:=clampf((2.0-_bite)/.6,0.0,1.0) if _bite>1.4 else 0.0
	var strike:=sin(attack*PI)
	var lunge:=sin(minf(attack*1.5,1.0)*PI)
	var breath:=sin(_time*TAU*lerpf(.3,1.5,running)*_temper+_phase)
	var beat:=_stride_phase*TAU
	var moving:=_move_blend
	var jolt:=sin(_flinch*30.0)*_flinch
	var roll:=clampf(-_yaw_rate*_ground_speed*.04,-.1,.1)+jolt*.4
	var flick:=pow(maxf(0.0,sin(_time*1.3+_phase)),30.0)
	match species:
		"Boar":
			var gallop:=clampf((running-.35)*2.0,0.0,1.0)*moving
			_rig.shift("hips",Vector3(0,-.018+breath*.004+sin(beat*2.0)*.010*moving*(1.0-gallop)+sin(beat+1.0)*.035*gallop,-lunge*.16))
			_rig.turn("hips",sin(beat)*.085*gallop,jolt*.15,roll+sin(beat)*.02*moving*(1.0-gallop))
			_rig.turn("spine",-sin(beat)*.07*gallop,clampf(_yaw_rate*.06,-.1,.1),0)
			_rig.turn("chest",-sin(beat)*.04*gallop+breath*.006,clampf(_yaw_rate*.06,-.1,.1),0)
			# Head down to root or threaten, tossed up with the tusks to strike.
			var low: float=maxf(-_pitch,0.0)
			var threat:=(.6 if state=="alert" else 0.0)+close
			var root_about:=sin(_time*4.3+_phase)*low
			_rig.turn("neck",-.42*low-.20*threat+strike*.45+sin(beat*2.0+1.0)*.035*moving,_look*.5+root_about*.07,0)
			_rig.turn("head",-.38*low-.10*threat+strike*.35+sin(_time*11.0)*.025*low+breath*.012,_look*.5+root_about*.1,jolt*.6)
			_rig.turn("jaw",-maxf(0.0,sin(_time*8.0))*.09*low-strike*.3-(.12 if _flinch>0.0 else 0.0))
			_rig.turn("ear_l",flick*.5-threat*.35,0,_flinch)
			_rig.turn("ear_r",pow(maxf(0.0,sin(_time*1.7+_phase+2.0)),30.0)*.5-threat*.35,0,-_flinch)
			var raised:=1.0 if state in ["charge","flee","alert"] else 0.0
			_rig.turn("tail1",-1.0*raised,sin(_time*(9.0 if state!="idle" else 2.4)+_phase)*(.25+flick*.6))
			_rig.turn("tail2",-.3*raised,sin(_time*5.0+_phase-1.0)*.2)
		"Crocodile":
			var swim:=1.0 if _swimming else 0.0
			# Belly on the ground while it rests, high-walking when it goes.
			var down:=(1.0-moving)*(1.0-swim)*(1.0 if state in ["idle","return","wander"] else .3)
			var sway:=sin(beat)*moving*(1.0-swim)
			var wave:=_time*(5.2 if _ground_speed>.05 else 1.8)+_phase
			_rig.shift("hips",Vector3(sway*.018,-.042*down+breath*.004+sin(beat*2.0)*.006*moving,-lunge*.2))
			_rig.turn("hips",0,sway*.09+sin(wave)*.05*swim+jolt*.2,roll)
			_rig.turn("spine",0,-sway*.11+clampf(_yaw_rate*.1,-.18,.18))
			_rig.turn("chest",breath*.008,-sway*.07+clampf(_yaw_rate*.1,-.18,.18))
			var gape:=maxf(close,strike)
			# Resting crocodiles bask with the mouth open.
			var bask:=smoothstep(.55,.8,sin(_time*.11+_phase))*down if resting else 0.0
			_rig.turn("neck",.10*gape+(.06 if state=="alert" else 0.0),_look*.35+strike*sin(attack*9.0)*.3)
			_rig.turn("head",.12*gape+.10*bask+sin(_time*.7+_phase)*.015,_look*.35+strike*sin(attack*11.0)*.35,strike*.3+jolt*.5)
			var snap:=smoothstep(.45,.6,attack)
			_rig.turn("jaw",-maxf(close*.6,.7*(1.0-snap) if attack>0.0 else 0.0)-bask*.4-(.15 if state=="alert" else 0.0)-(.2 if _flinch>0.0 else 0.0))
			var curl:=clampf(_yaw_rate*.12,-.2,.2)
			var strength:=.34 if _swimming else (.16*moving+.02)
			var tail_phase:=wave if _swimming else (beat-1.2 if moving>.5 else _time*.9+_phase)
			_rig.spine_wave(["tail1","tail2","tail3","tail4"],[.45,.7,.95,1.2],tail_phase,strength,-curl,.8)
		"Crab":
			var up:=(1.0 if state in ["alert","charge"] else 0.0)+(.8 if state=="flee" else 0.0)
			up=minf(up,1.0)
			_rig.shift("hips",Vector3(0,breath*.002+absf(sin(beat))*.006*moving+up*.012,0))
			_rig.turn("hips",up*.14,jolt,sin(beat)*.03*moving+jolt*.6)
			for side in [["l",-1.0],["r",1.0]]:
				var s: float=side[1]
				# Feeding: the claws pick at the sand and lift to the mouth in turn.
				var pick:=maxf(0.0,sin(_time*3.0+_phase+s*1.6)) if graze else 0.0
				_rig.turn("claw_%s_a"%side[0],up*.55-pick*.12,s*(up*.35-pick*.2))
				_rig.turn("claw_%s_b"%side[0],up*.25+pick*.2,-s*pick*.3)
				_rig.turn("claw_%s_d"%side[0],0,0,-s*(up*.45+absf(sin(_time*13.0))*strike*.5+pick*.25))
				_rig.turn("eye_%s"%side[0],flick*-.5,s*sin(_time*1.1+_phase)*.12,0)
		"Turtle":
			var hide:=clampf((alarm if state=="flee" else 0.0),0.0,1.0)
			_rig.shift("hips",Vector3(0,absf(sin(beat))*.008*moving+breath*.002,0))
			_rig.turn("hips",0,sin(beat)*.05*moving,sin(beat)*.04*moving+jolt*.3)
			_rig.shift("neck",Vector3(0,0,hide*.08))
			_rig.turn("neck",.25*(1.0 if state=="alert" else 0.0)-.3*maxf(-_pitch,0.0),_look*.5)
			_rig.turn("head",.15*maxf(-_pitch,0.0)*sin(_time*6.0),_look*.5)
			_rig.turn("jaw",-maxf(0.0,sin(_time*6.0))*.12*maxf(-_pitch,0.0))
			_rig.turn("tail",0,sin(_time*1.5+_phase)*.2)

## A suit power hit from `from`: knocks the animal back and, if it is strong
## enough, kills an ordinary one at once (a big one takes two).
func take_power(amount: float,from: Vector3) -> void:
	if amount<=0 or respawn>0:return
	var push:=global_position-from;push.y=0
	push=push.normalized() if push.length_squared()>.001 else -DATA.forward_of(_heading)
	_knock=push*5.0
	_hurt(DATA.power_damage(species,amount),get_tree().get_first_node_in_group("player"),push*1.4)

func take_damage(amount: float, _attacker: Node = null) -> void:
	var push:=Vector3.ZERO
	if _attacker is Node3D and is_instance_valid(_attacker):
		push=global_position-(_attacker as Node3D).global_position;push.y=0;push=push.normalized()*.3
	_hurt(amount,_attacker,push)

func _hurt(amount: float,_attacker: Node,push: Vector3) -> void:
	if amount <= 0 or respawn > 0:
		return
	_contact_sound(false)
	health = maxf(0, health-amount)
	alarm = 15
	_calm = 0
	_flinch = .35
	if health <= 0:
		visible = false
		set_deferred("collision_layer",0)
		respawn = 240
		var item:="Raw Crab" if species=="Crab" else "Raw Meat"
		var count:=3 if species=="Crocodile" else (1 if species=="Crab" else 2)
		var service:=_attacker.get_node_or_null("SurvivalServices") if is_instance_valid(_attacker) else null
		if service!=null:
			var body: Node3D=service.call("drop_items",[{"item":item,"count":count}],global_position+Vector3.UP*.2,species)
			# The body itself topples over from where the animal stood.
			if body!=null and body.has_method("play_fall"):body.call("play_fall",global_position+Vector3.UP*_floor_offset,rotation.y,push)
		else:
			var drop := PICKUP.instantiate() as Node3D;drop.set("item_name",item);drop.set("amount",count)
			get_tree().current_scene.add_child(drop);drop.global_position = global_position + Vector3.UP*0.2
		var progress := get_tree().get_first_node_in_group("survival_progression")
		if progress != null:
			progress.call("record","hunt:"+species)
		if is_instance_valid(_attacker):_attacker.call("_queue_save")

func take_projectile_damage(amount: float,actor: Node=null) -> void:
	_projectile_hit=true;take_damage(amount,actor);_projectile_hit=false

func save_state() -> Dictionary:
	return {"health": health,"respawn":respawn}
func restore_state(data: Dictionary) -> void:
	health = clampf(float(data.get("health",maximum_health())),0,maximum_health())
	respawn = clampf(float(data.get("respawn",0)),0,240)
	if health <= 0:
		respawn = maxf(respawn,1)
	visible = respawn <= 0
	collision_layer = 2 if visible else 0
