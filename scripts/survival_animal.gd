extends CharacterBody3D
const SURFACES := preload("res://scripts/object_materials.gd")
const PICKUP := preload("res://scenes/food_pickup.tscn")
const CONTACT:=preload("res://scripts/contact_audio.gd")
const DATA:=preload("res://scripts/animal_data.gd")
const MODELS := {"Boar": "res://models/wild_boar.glb", "Crab": "res://models/shore_crab.glb", "Turtle": "res://models/sea_turtle.glb"}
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
var _torso: Node3D
var _torso_rest := 0.0
var _ears: Array[Node3D] = []
var _player: Node3D
var _swimming:=false
var _projectile_hit:=false
var _tail: Node3D
var _tail_middle: Node3D
var _tail_tip: Node3D
var _animation: AnimationPlayer
var _playing_clip:=""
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
	var fallback:=preload("res://scripts/model_fallback.gd")
	_model = fallback.scene("res://models/hunting_crocodile.glb").instantiate() as Node3D if species=="Crocodile" else (load(MODELS[species]) as PackedScene).instantiate() as Node3D
	if species=="Boar":_model.free();_model=fallback.scene("res://models/hunting_boar.glb").instantiate() as Node3D
	add_child(_model)
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		if species=="Crocodile":
			var skin:=ShaderMaterial.new();skin.shader=preload("res://shaders/hunting_real_croc.gdshader")
			skin.set_shader_parameter("skin_photo",preload("res://models/hunting_crocodile_Image_7.png"))
			skin.set_shader_parameter("source_details",preload("res://models/hunting_crocodile_croc_diffuse.png"))
			(node as MeshInstance3D).material_override=skin
		elif species=="Boar" and node.name.begins_with("SmoothFullBoarBody"):
			(node as MeshInstance3D).material_override=preload("res://scripts/hunting_materials.gd").skin("Boar")
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if species in ["Boar","Crocodile"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(node as MeshInstance3D).visibility_range_end = 65
		(node as MeshInstance3D).material_overlay = night_outline()
	_tail=_model.find_child("TailFin",true,false) as Node3D
	_tail_middle=_model.find_child("TailMiddle",true,false) as Node3D
	_tail_tip=_model.find_child("TailTip",true,false) as Node3D
	_animation=_model.find_child("AnimationPlayer",true,false) as AnimationPlayer
	if _animation!=null:
		_animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for clip in ["Idle","Walk","Swim"]:
			if _animation.has_animation(clip):_animation.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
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

## Finds the legs, how long they are and where they swing from. Without a
## skeleton the rest of the body hangs from one "torso" node, so it can breathe,
## nod and lean while the feet stay where they are planted.
func _build_rig() -> void:
	var found:=_model.find_children("Leg_*","Node3D",true,false)
	var lowest_pivot:=INF
	for index in found.size():
		var node:=found[index] as Node3D
		var box:=_bounds(node)
		var pivot:=node.position
		# A leg without its own joint swings about the top of its mesh.
		if pivot.length()<.001:pivot=Vector3(box.get_center().x,box.end.y,box.get_center().z)
		var diagonal:=(pivot.x<0.0)!=(pivot.z<0.02)
		var offset:=.5 if diagonal else 0.0
		if species=="Crab":offset=.5 if (index%4+index/4)%2==1 else 0.0
		var side:=-1.0 if pivot.x<0.0 else 1.0
		var reach:=maxf(.04,pivot.y-box.position.y)
		var tip:=Vector3(pivot.x,box.position.y,pivot.z)
		if species in ["Crab","Turtle"]:tip.x=box.position.x if side<0 else box.end.x
		if species=="Turtle":reach=maxf(.1,box.size.x)
		_legs.append({"node":node,"rest":node.transform,"pivot":pivot,"reach":reach,"tip":tip,"offset":offset,"side":side,"front":pivot.z<0.0,"ground":0.0,"goal":0.0,"knee":node.get_node_or_null("Knee")})
		lowest_pivot=minf(lowest_pivot,pivot.y)
	for ear in _model.find_children("Ear_*","Node3D",true,false):_ears.append(ear)
	if _animation!=null:return
	_torso_rest=lowest_pivot if lowest_pivot<INF else .15
	_torso=Node3D.new();_torso.name="Torso";_torso.position.y=_torso_rest
	var parts:=_model.get_children()
	_model.add_child(_torso)
	for part in parts:
		if part is Node3D and not str(part.name).begins_with("Leg_"):
			_model.remove_child(part);_torso.add_child(part);(part as Node3D).position.y-=_torso_rest

## Mesh bounds of a part in the space of the model that holds it.
func _bounds(node: Node3D) -> AABB:
	var result:=AABB();var found:=false
	var meshes:=node.find_children("*","MeshInstance3D",true,false)
	if node is MeshInstance3D:meshes.append(node)
	for mesh in meshes:
		var at: Transform3D=(mesh as Node3D).transform;var above:=(mesh as Node).get_parent()
		while above!=_model:at=(above as Node3D).transform*at;above=above.get_parent()
		var box: AABB=at*(mesh as MeshInstance3D).get_aabb()
		result=result.merge(box) if found else box;found=true
	return result

func _physics_process(delta: float) -> void:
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
		return
	if not _started:
		_started=true;_heading=rotation.y-_side_turn();_want_heading=_heading;_last_at=global_position
	_sample += delta
	if _sample >= 0.15:
		var step := minf(_sample, 0.3)
		_sample = 0
		_think(step)
	_move(delta)
	# Beyond 30 m the pose only refreshes every third frame.
	_frame+=1;_held+=delta
	if distance<900.0 or _frame%3==0:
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
	else:velocity.y = maxf(-3.0, velocity.y - 9.8 * delta)
	# A resting animal on the ground needs no physics step.
	if _speed>0.0 or _knock!=Vector3.ZERO or _swimming or not is_on_floor():move_and_slide()

## One reused query for the rays cast while posing.
func _cast(from: Vector3,to: Vector3) -> Dictionary:
	_ray.from=from;_ray.to=to
	return get_world_3d().direct_space_state.intersect_ray(_ray)

## Sits the body on the ground under it, tilted to the slope.
func _plant(delta: float,distance: float) -> void:
	var offset:=0.0;var normal:=Vector3.UP
	if not _swimming:
		var hit:=_cast(global_position+Vector3.UP*.7,global_position+Vector3.DOWN*1.3)
		if not hit.is_empty():
			offset=clampf(Vector3(hit.position).y-global_position.y,-.8,.3);normal=hit.normal
			if normal.y<.75:normal=Vector3.UP.slerp(normal.normalized(),.6)
	_floor_offset=offset if absf(offset-_floor_offset)<.3 else move_toward(_floor_offset,offset,delta*4.0)
	_floor_normal=_floor_normal.slerp(normal.normalized(),1.0-exp(-delta*10.0)).normalized()
	var local:=global_basis.inverse()*_floor_normal
	var tilt:=Basis(Quaternion(Vector3.UP,local.normalized()))
	_model.transform=Transform3D(tilt.scaled_local(Vector3.ONE*_size),Vector3(0,_floor_offset,0))
	# Feet close to the camera also follow bumps the slope alone misses.
	if distance>196.0 or _swimming or _frame%3!=0:return
	for leg in _legs:
		var foot: Vector3=_model.global_transform*(leg.tip as Vector3)
		var under:=_cast(foot+Vector3.UP*.35,foot+Vector3.DOWN*.4)
		leg.goal=0.0 if under.is_empty() else clampf((Vector3(under.position).y-foot.y)/_size,-.12,.12)

func _animate_motion(delta: float,distance: float=0.0) -> void:
	if delta<=0.0:return
	var moved:=_flat(_last_at,global_position);_last_at=global_position
	if moved>1.5:moved=0.0
	_ground_speed=lerpf(_ground_speed,moved/delta,1.0-exp(-delta*14.0))
	_plant(delta,distance)
	if _animation!=null:
		var clip:="Attack" if _bite>1.6 else (("Swim" if _animation.has_animation("Swim") else "Walk") if _swimming and species=="Crocodile" else ("Walk" if _ground_speed>.05 or absf(_yaw_rate)>.4 else "Idle"))
		if _animation.has_animation(clip):
			if clip!=_playing_clip:_animation.play(clip,.2);_playing_clip=clip
			_animation.speed_scale=clampf(_ground_speed/(float(DATA.TABLE[species].clip)*_size),.35,4.5) if clip=="Walk" else _temper
			_animation.advance(delta)
		return
	_pose_legs(delta,moved)
	_pose_body(delta)

## One full leg cycle per stride of ground covered: the planted foot moves back
## exactly as fast as the body moves forward, so it does not slide.
func _pose_legs(delta: float,moved: float) -> void:
	var row: Dictionary=DATA.TABLE[species]
	var walk:=float(row.walk)
	var pace:=clampf((_ground_speed-walk)/(float(row.run)-walk),0.0,1.0)
	# Eased, so a change of pace never makes a planted foot jump.
	_stride=move_toward(_stride,lerpf(float(row.stride),float(row.run_stride),pace)*clampf(_ground_speed/walk,.45,1.0),delta*.5) if _stride>0.0 else float(row.stride)*.45
	var stride:=_stride
	_stride_phase=fposmod(_stride_phase+(moved/_size+absf(_yaw_rate)*delta*.1)/stride,1.0)
	_move_blend=move_toward(_move_blend,1.0 if _ground_speed>.04 or absf(_yaw_rate)>.35 else 0.0,delta*5.0)
	var lift:=float(row.lift)
	var travel:=Vector3.FORWARD.rotated(Vector3.UP,-_side_turn())
	for index in _legs.size():
		var leg: Dictionary=_legs[index]
		var cycle:=fposmod(_stride_phase+float(leg.offset),1.0)
		var ahead:=stride*(.25-cycle);var up:=0.0
		if cycle>=.5:
			var swing:=(cycle-.5)*2.0
			ahead=lerpf(-stride*.25,stride*.25,smoothstep(0.0,1.0,swing));up=sin(swing*PI)*lift
		ahead*=_move_blend;up*=_move_blend
		leg.ground=move_toward(float(leg.ground),float(leg.goal),delta*.8)
		var reach:=float(leg.reach)
		var turn:=Basis.IDENTITY
		var shift:=Vector3(0,up+float(leg.ground),0)
		# A boar paws the ground while it makes up its mind.
		var pawing: bool=state=="alert" and species=="Boar" and leg.front and leg.side>0.0
		if pawing:
			var scrape:=sin(_time*9.0)
			ahead=scrape*.09;shift.y+=maxf(0.0,cos(_time*9.0))*.07
		if species=="Crab":
			shift+=travel*ahead
		elif species=="Turtle":
			turn=Basis(Vector3.UP,float(leg.side)*asin(clampf(ahead/reach,-.7,.7)))
		else:
			var angle:=asin(clampf(ahead/reach,-.8,.8))
			shift.y-=reach*(1.0-cos(angle))
			if species=="Crocodile" and _swimming:angle=-1.0;shift=Vector3.ZERO
			turn=Basis(Vector3.RIGHT,angle)
		var node:=leg.node as Node3D
		var pivot: Vector3=leg.pivot
		node.transform=Transform3D(turn,pivot-turn*pivot+shift)*(leg.rest as Transform3D)
		var knee:=leg.knee as Node3D
		if knee!=null:knee.rotation.x=-maxf(0.0,up/lift)*.55

## Breathing, grazing, looking about, leaning into turns, lunging and flinching.
func _pose_body(delta: float) -> void:
	var running:=clampf(_ground_speed/float(DATA.TABLE[species].run),0.0,1.0)
	var resting:=state=="idle" and _ground_speed<.05
	var nod:=0.0;var look:=0.0
	if resting and _idle_kind=="graze":nod=-.13+sin(_time*5.0+_phase)*.012
	elif resting and _idle_kind=="look":look=sin(_time*.9+_phase)*.16+sin(_time*2.3)*.03
	if state=="alert":nod={"Boar":-.09,"Crab":.3,"Turtle":.08}.get(species,.05) as float
	if species=="Turtle" and state=="idle":nod*=.3
	_pitch=lerpf(_pitch,nod,1.0-exp(-delta*4.0))
	_look=lerpf(_look,look,1.0-exp(-delta*3.0))
	var lunge:=sin(clampf((2.0-_bite)/.4,0.0,1.0)*PI) if _bite>1.6 else 0.0
	var breath:=sin(_time*TAU*lerpf(.3,1.5,running)*_temper+_phase)*.018
	var beat:=_stride_phase*TAU*2.0
	var sway:=sin(_time*3.8+_phase)*.07 if _swimming else 0.0
	var roll:=clampf(_yaw_rate*_ground_speed*.045,-.12,.12)+sin(_flinch*30.0)*_flinch*.5
	if species=="Crab":roll+=sin(beat*.5)*.02*_move_blend
	var turn:=Basis.from_euler(Vector3(_pitch+sin(beat)*.035*running*_move_blend+lunge*.12,_look+sway,roll))
	var tall:=1.0+breath
	_torso.transform=Transform3D(turn.scaled_local(Vector3(1.0+breath*.5,tall,1.0)),Vector3(0,_torso_rest+absf(sin(beat*.5))*.018*running,-lunge*.18))
	for index in _ears.size():
		# A quick flick now and then, never both ears together.
		var flick:=pow(maxf(0.0,sin(_time*1.3+_phase+index*2.1)),30.0)
		_ears[index].rotation.x=flick*.4
	if _tail!=null:
		var amplitude:=.23 if _swimming else .055
		_tail.rotation.y=sin(_time*3.8+_phase)*amplitude
		if _tail_middle!=null:_tail_middle.rotation.y=sin(_time*3.8+_phase-.7)*amplitude*.9
		if _tail_tip!=null:_tail_tip.rotation.y=sin(_time*3.8+_phase-1.4)*amplitude*.8
	var jaw:=_torso.get_node_or_null("UpperJaw") as Node3D
	if jaw!=null:jaw.rotation.x=lerp_angle(jaw.rotation.x,-.30 if _bite>1.6 else 0.0,1-exp(-delta*14))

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
