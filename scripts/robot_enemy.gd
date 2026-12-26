extends CharacterBody3D
## One of AEON's machines. Skimmers fly and strafe, Stalkers walk an island on
## four legs, the Warden is the boss. All attacks are telegraphed: the optic
## flares and whines before a shot, and bolts are slow enough to side-step.
## Weapons hit through take_projectile_damage()/take_damage() like animals do.
signal destroyed(robot: Node3D)
const MOON := preload("res://scripts/moon_calendar.gd")
const VISUAL := preload("res://scripts/robot_visual.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const SPECS := {
	"Skimmer":{"health":54.0,"damage":5.0,"speed":7.0,"bolt":15.0,"burst":2,"gap":.20,"charge":.62,"rest":[2.0,3.2],"optic":Vector3(0,0,-.44),"size":Vector3(1.6,.55,.95),"centre":Vector3.ZERO,"loot":{"Robot Scrap":3}},
	"Stalker":{"health":210.0,"damage":6.0,"speed":2.4,"bolt":18.0,"burst":4,"gap":.15,"charge":.75,"rest":[2.0,3.0],"optic":Vector3(0,1.40,-.36),"size":Vector3(1.3,1.0,1.4),"centre":Vector3(0,1.15,0),"loot":{"Robot Scrap":6,"Power Cell":1}},
	"Warden":{"health":1250.0,"damage":11.0,"speed":1.7,"bolt":17.0,"burst":3,"gap":.32,"charge":1.15,"rest":[1.8,2.8],"optic":Vector3(0,2.70,-.40),"size":Vector3(1.9,3.5,1.2),"centre":Vector3(0,1.78,0),"loot":{"Robot Scrap":24,"Power Cell":4}},
}
const CRIT_REACH := {"Skimmer":.17,"Stalker":.20,"Warden":.30}
var species := "Skimmer"
var health := 54.0
var max_health := 54.0
var player: CharacterBody3D
var director: Node
var home := Vector3.ZERO        # islanders stay near this spot
var roam := 9.0
var on_guard := false           # stands on its post and has not noticed him
## When set, the machine never leaves this box (guards of a room).
var cage := AABB()
var accuracy := 1.0             # 1 = fair; the first scout shoots wide
var state := "approach"
var dying := false
var leaving := false
var watching := false            # AEON's eye: follows and looks, fights only when hit
var senses: RefCounted          # what it knows; the Warden always knows
var _model: Node3D
var _age := 0.0
var _clock := 0.0
var _rest := 2.0
var _shots := 0
var _orbit := 0.0
var _orbit_way := 1.0
var _flash := 0.0
var _jolt := Vector3.ZERO
var _power := 1.0
var _gait := 0.0
var _slam := 0.0
var stunned := 0.0          # seconds left open to a FINISH
var _stun_used := false
var _called_help := 0
var _leg_harm := 0.0
var _missile_wait := 5.0
## Core double, head half again, body normal, legs least.
const ZONES := {"core":2.0,"head":1.5,"body":1.0,"leg":.6}

func zone(at: Vector3) -> String:
	if species=="Skimmer" or at==chest(): return "body"
	var up := at.y-global_position.y
	if up<(1.55 if species=="Warden" else .82): return "leg"
	return "head" if up>(3.0 if species=="Warden" else 1.50) else "body"
var _hum: AudioStreamPlayer3D
var _glows: Array[MeshInstance3D] = []
var _parts: Array[MeshInstance3D] = []

static func create(kind: String) -> CharacterBody3D:
	var robot: CharacterBody3D = load("res://scripts/robot_enemy.gd").new()
	robot.species = kind
	return robot

static func looped(bank: String) -> AudioStream:
	var stream := CONTACT.pick(bank).duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = floori(float(stream.data.size())/(2.0 if stream.format==AudioStreamWAV.FORMAT_16_BITS else 1.0))
	return stream

func spec() -> Dictionary: return SPECS[species]

func _ready() -> void:
	name = species
	collision_layer = 2
	collision_mask = 0
	add_to_group("robot")
	add_to_group("huntable_animal")   # spear assist and stab targeting
	max_health = float(spec().health)
	health = max_health
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = spec().size
	shape.shape = box
	shape.position = spec().centre
	add_child(shape)
	_model = VISUAL.create(species)
	add_child(_model)
	for part in _model.find_children("*","MeshInstance3D",true,false): _parts.append(part)
	_glows = _parts
	if species!="Warden":
		senses = preload("res://scripts/robot_senses.gd").new()
		senses.setup(self,on_guard and species=="Stalker")
	_orbit = randf()*TAU
	_orbit_way = 1.0 if randf()<.5 else -1.0
	_rest = randf_range(1.6,2.8)
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = looped("robot_rotor" if species=="Skimmer" else "robot_servo")
	_hum.volume_db = -10.0 if species=="Skimmer" else -15.0
	_hum.unit_size = 5.0
	_hum.max_distance = 45.0
	_hum.pitch_scale = randf_range(.94,1.06)
	add_child(_hum)
	_hum.play()

func optic() -> Vector3:
	return to_global(spec().optic)

func core_point() -> Vector3:
	return to_global(Vector3(0,2.70,-.40)) if species=="Warden" else optic()

func chest() -> Vector3:
	return to_global(spec().centre)

func charging() -> bool: return state=="charge"

# ----------------------------------------------------------------- damage
func take_projectile_damage(amount: float, source: Node = null) -> void:
	take_hit(amount,chest(),source)

func take_damage(amount: float, source: Node = null) -> void:
	take_hit(amount,chest(),source)

## Returns true for a weak-point hit (double damage).
func take_hit(amount: float, at: Vector3, _source: Node = null) -> bool:
	if dying or amount<=0.0 or not is_finite(amount): return false
	var critical := at.distance_to(core_point())<=float(CRIT_REACH[species]) and at!=chest()
	var where := "core" if critical else zone(at)
	# Struck from hiding: it was not braced for that.
	if senses!=null:
		if senses.mind in ["calm","doubt"]: amount *= 1.6
		if not watching: senses.notice()
	amount *= float(ZONES[where])*(1.0+.4*MOON.eclipse)   # sunlight is their power
	if where=="leg":
		# Enough hits on the legs and a walker limps for the rest of the fight.
		_leg_harm = minf(1.0,_leg_harm+amount/(max_health*.12))
	health = maxf(0.0,health-amount)
	_flash = 1.0;watching = false
	if is_instance_valid(player): _jolt = ((global_position-player.global_position)*Vector3(1,0,1)).normalized()*clampf(amount*.0045,.05,.34)*(.4 if species=="Warden" else 1.0)
	if species=="Skimmer":
		velocity += (global_position-player.global_position).normalized()*minf(amount*.10,4.0) if is_instance_valid(player) else Vector3.ZERO
		if state=="charge" and amount>=30.0: state="move";_clock=0.0
	if is_instance_valid(director): director.robot_hit(self,amount,critical,at)
	# Heavy machines buckle once at low health: the moment for a FINISH.
	if not _stun_used and species!="Skimmer" and health<=max_health*.20:
		_stun_used = true
		stunned = 7.0
		health = maxf(health,max_health*.06)
		state = "move";_clock = 0.0;_slam = 0.0
		if is_instance_valid(director): director.robot_stunned(self)
	if health<=0.0: _die()
	return critical

## A blade throws it back: a scout far, a walker a step, the Warden hardly.
var _shove := Vector3.ZERO
func shove(way: Vector3, force: float) -> void:
	_shove += (way*Vector3(1,0,1)).normalized()*force*{"Skimmer":1.0,"Stalker":.62,"Warden":.12}[species]
func _slide(delta: float) -> void:
	if _shove.length_squared()<.01: _shove = Vector3.ZERO;return
	var step := _shove*delta;_shove *= exp(-7.5*delta)
	if species=="Skimmer": _glide(step);return
	var next := global_position+step;var ground := _ground(next)
	if ground>-INF and absf(ground-global_position.y)<.9 and ground>_sea(next)-.3: _glide(step);global_position.y = lerpf(global_position.y,ground,.5)
	else: _shove = Vector3.ZERO

## Killed by a blade it swells for a moment and bursts.
var popping := 0.0
func pop() -> void: if dying and species!="Warden": popping = .11

func _die() -> void:
	dying = true
	_age = 0.0
	collision_layer = 0
	remove_from_group("huntable_animal")
	if is_instance_valid(director): director.robot_down(self)
	destroyed.emit(self)

func leave() -> void:
	leaving = true

# ----------------------------------------------------------------- update
func _physics_process(delta: float) -> void:
	delta = minf(delta,.1)
	_age += delta
	_clock += delta
	_flash = maxf(0.0,_flash-delta*7.0)
	_power = move_toward(_power,2.6 if state=="charge" and not dying else 1.0,delta*4.0)
	for part in _parts:
		part.set_instance_shader_parameter("hit_flash",_flash)
		part.set_instance_shader_parameter("power",_power if not dying else absf(sin(_age*31.0)))
	if dying and popping>0.0:
		popping -= delta;_model.scale = Vector3.ONE*(1.0+.38*(1.0-maxf(0.0,popping)/.11))
		for part in _parts: part.set_instance_shader_parameter("hit_flash",1.0)
		if popping<=0.0: _burst(1.25)
		return
	if dying: _fall(delta);return
	if not is_instance_valid(player): queue_free();return
	# A hit rocks the whole machine back for an instant (only the picture moves).
	_model.position = global_basis.orthonormalized().inverse()*_jolt*_flash*_flash
	_slide(delta)
	if stunned>0.0: _buckle(delta);return
	if senses!=null and not watching: senses.step(delta)
	match species:
		"Skimmer": _fly(delta)
		"Stalker": _stalk(delta)
		"Warden": _loom(delta)
	if cage.has_volume(): global_position = global_position.clamp(cage.position,cage.end)

func _sea(at: Vector3) -> float:
	var ocean := get_tree().get_first_node_in_group("ocean")
	return float(ocean.call("get_height",at)) if ocean!=null else 0.0

func _face(target: Vector3, delta: float, rate: float) -> void:
	var to := target-global_position
	if Vector2(to.x,to.z).length()<.05: return
	rotation.y = lerp_angle(rotation.y,atan2(-to.x,-to.z),1.0-exp(-rate*delta))

## Where it believes the survivor is: out of sight, the place it saw him last.
func mark() -> Vector3:
	if senses==null or watching or leaving or senses.seeing or not senses.last.is_finite(): return player.global_position
	return senses.goal() if senses.unaware() else senses.last
func target_point() -> Vector3:
	return (senses.looks_at() if senses!=null and senses.unaware() and not watching else mark())+Vector3.UP*.25

func _sees_player() -> bool:
	if Stats.health<=0.0 or bool(player.get("is_swimming")) and player.global_position.y<_sea(player.global_position)-1.0: return false
	var query := PhysicsRayQueryParameters3D.create(optic(),player.global_position+Vector3.UP*.25,1,[player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

## Shared rhythm: rest, charge with a warning, then a short burst.
func _attack(delta: float) -> void:
	if watching or (is_instance_valid(director) and director.scene_playing()): _clock = 0.0;return
	if senses!=null and senses.unaware() and state not in ["charge","burst"]: _clock = 0.0;return
	match state:
		"charge":
			if _clock>=float(spec().charge):
				state = "burst";_clock = 0.0;_shots = 0
		"burst":
			if _clock>=float(spec().gap)*_shots:
				_shots += 1
				_shoot()
				if _shots>=int(spec().burst):
					state = "move";_clock = 0.0
					var rest: Array = spec().rest
					_rest = randf_range(rest[0],rest[1])*(1.0+.6*MOON.eclipse)
		_:
			if _clock>=_rest and Stats.health>0.0 and global_position.distance_to(player.global_position)<32.0:
				if _sees_player() and (senses==null or senses.seeing):
					state = "charge";_clock = 0.0
					player.call("play_world_sfx",CONTACT.pick("robot_charge"),-3.0 if species!="Warden" else 2.0,optic())
				else: _clock = _rest-.4

func _shoot() -> void:
	var from := optic()
	if species=="Skimmer": from = to_global(Vector3(0,-.165,-.5))
	elif species=="Stalker": from = _model.get_node("Body/Turret").to_global(Vector3(.245 if _shots%2 else -.245,.095,-.66))
	elif species=="Warden": from = _model.get_node("Hips/Torso/ArmR/ForeR").to_global(Vector3(0,-.02,-1.1))
	var speed := float(spec().bolt)
	var to := target_point()
	var lead := player.velocity*clampf(from.distance_to(to)/speed,0.0,1.2)*.45
	lead.y *= .3
	var wide := (.35+from.distance_to(to)*.035)*accuracy
	to += lead+Vector3(randf_range(-1,1),randf_range(-.5,.5),randf_range(-1,1))*wide
	if is_instance_valid(director): director.fire_bolt(self,from,(to-from).normalized()*speed,float(spec().damage))

## Move against walls, roofs, cliffs and trees: slide along, never through.
func _glide(motion: Vector3) -> void:
	collision_mask = 1
	for unused in 3:
		var hit := move_and_collide(motion)
		if hit==null: break
		if hit.get_collider()==player: break
		motion = hit.get_remainder().slide(hit.get_normal())
		velocity = velocity.slide(hit.get_normal())
		if motion.length_squared()<.000001: break
	collision_mask = 0

# ---------------------------------------------------------------- Skimmer
func _fly(delta: float) -> void:
	var goal: Vector3
	if leaving:
		goal = global_position+(global_position-player.global_position).normalized()*20.0+Vector3.UP*8.0
		if global_position.distance_to(player.global_position)>85.0: queue_free();return
	else:
		_orbit += delta*.42*_orbit_way*(0.25 if state!="move" and state!="approach" else 1.0)
		if randf()<delta*.10: _orbit_way = -_orbit_way
		# A scout that only looks hangs almost still in front of him.
		if watching: _orbit -= delta*.30*_orbit_way
		var radius := (8.0 if watching else 10.5)+sin(_age*.6+_orbit)*(.6 if watching else 2.0)
		goal = mark()+Vector3(cos(_orbit)*radius,3.6+sin(_age*.9)*.9,sin(_orbit)*radius)
		goal.y = maxf(goal.y,_sea(goal)+2.4)
	var to := goal-global_position
	var cruise := float(spec().speed)*(1.0-.45*MOON.eclipse)*(2.2 if to.length()>20.0 else 1.0)
	velocity = velocity.lerp(to.limit_length(1.0)*minf(cruise,to.length()*1.6),1.0-exp(-2.6*delta))
	# Keep apart from other scouts.
	for other in get_tree().get_nodes_in_group("robot"):
		if other!=self and other.species=="Skimmer":
			var gap: Vector3 = global_position-other.global_position
			if gap.length()<3.0 and gap.length()>.01: velocity += gap.normalized()*delta*9.0
	var ray := PhysicsRayQueryParameters3D.create(global_position,global_position+velocity*.45,1,[player.get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): velocity.y += delta*26.0
	_glide(velocity*delta)
	_face(target_point() if not leaving else goal,delta,5.0)
	var local := global_basis.orthonormalized().inverse()*velocity
	var pitch := clampf(local.z*.045,-.35,.35)
	if state!="move" and state!="approach": pitch -= clampf((global_position.y-player.global_position.y)*.05,0,.4)
	_model.rotation.x = lerpf(_model.rotation.x,pitch,1.0-exp(-5.0*delta))
	_model.rotation.z = lerpf(_model.rotation.z,clampf(-local.x*.06,-.5,.5),1.0-exp(-5.0*delta))
	_model.get_node("RotorL").rotation.y += delta*42.0
	_model.get_node("RotorR").rotation.y -= delta*42.0
	if state=="approach" and global_position.distance_to(player.global_position)<18.0: state="move";_clock=0.0
	if not leaving: _attack(delta)

# ---------------------------------------------------------------- walkers
func _ground(at: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*4.0,at+Vector3.DOWN*8.0,1,[player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or Vector3(hit.normal).y<.55: return -INF
	return Vector3(hit.position).y

func _walk_to(goal: Vector3, delta: float, stop: float, pace: float = 1.0) -> float:
	var to := goal-global_position
	to.y = 0
	var speed := 0.0
	if to.length()>stop and state in ["move","approach"]:
		var next := global_position+to.normalized()*float(spec().speed)*(1.0-.45*MOON.eclipse)*(1.0-.45*_leg_harm)*pace*delta
		var ground := _ground(next)
		var sea := _sea(next)
		var chest_at := chest()
		var ahead := PhysicsRayQueryParameters3D.create(chest_at,chest_at+to.normalized()*(float(spec().size.z)*.5+.55),1,[player.get_rid()])
		var open := get_world_3d().direct_space_state.intersect_ray(ahead).is_empty()
		if open and ground>-INF and ground>sea-.35 and absf(ground-global_position.y)<1.1 and Vector2(next.x-home.x,next.z-home.z).length()<=roam:
			speed = float(spec().speed)*pace
			velocity = to.normalized()*speed
			global_position = Vector3(next.x,lerpf(global_position.y,ground,1.0-exp(-9.0*delta)),next.z)
		else: _orbit += delta*1.6*_orbit_way
	if speed==0.0: velocity = Vector3.ZERO
	_gait += speed*delta*2.0
	return speed

func _stalk(delta: float) -> void:
	_orbit += delta*.16*_orbit_way
	var spot := mark()
	var near := global_position.distance_to(spot)
	var hunting: bool = senses.unaware()
	var goal: Vector3 = senses.goal() if hunting else spot+Vector3(cos(_orbit),0,sin(_orbit))*8.0 if near<38.0 else home
	var speed := _walk_to(goal,delta,.8,.45 if senses.mind=="calm" else .8 if hunting else 1.0)
	_face(target_point() if hunting else spot if near<38.0 else goal,delta,2.4)
	var body := _model.get_node("Body") as Node3D
	body.position.y = 1.02+sin(_gait*2.0)*.025*signf(speed)+sin(_age*1.7)*.012
	body.rotation.z = sin(_gait)*.03
	for index in 4:
		var phase := _gait+(0.0 if index in [0,3] else PI)
		var leg := body.get_node("Leg%d"%index) as Node3D
		leg.rotation.x = maxf(0.0,sin(phase))*.26*signf(speed)
		var side := -1.0 if index%2==0 else 1.0
		var fore := -1.0 if index<2 else 1.0
		leg.rotation.y = side*(-PI*.5)+side*fore*.55+cos(phase)*.20*side*signf(speed)
		(leg.get_node("Knee") as Node3D).rotation.x = -leg.rotation.x*.8
	var turret := body.get_node("Turret") as Node3D
	var local := body.to_local(target_point())-turret.position
	turret.rotation.y = lerp_angle(turret.rotation.y,atan2(-local.x,-local.z),1.0-exp(-6.0*delta))
	turret.rotation.x = clampf(atan2(local.y,Vector2(local.x,local.z).length()),-.4,.5)
	if near<30.0: _attack(delta)

func _loom(delta: float) -> void:
	var near := global_position.distance_to(player.global_position)
	var speed := _walk_to(player.global_position if near<45.0 else home,delta,5.5)
	_face(player.global_position,delta,1.8)
	var hips := _model.get_node("Hips") as Node3D
	var torso := hips.get_node("Torso") as Node3D
	hips.position.y = 1.72+absf(sin(_gait*.8))*.05
	for tag in ["L","R"]:
		var way := 1.0 if tag=="L" else -1.0
		var swing := sin(_gait*.8)*.42*way*signf(speed)
		(hips.get_node("Thigh"+tag) as Node3D).rotation.x = swing
		(hips.get_node("Thigh"+tag+"/Shin"+tag) as Node3D).rotation.x = -maxf(0.0,-swing)*1.1-.04
	torso.rotation.y = sin(_gait*.8)*.06
	var aim := clampf(atan2(target_point().y-(global_position.y+2.6),near),-.7,.4)
	var right := torso.get_node("ArmR") as Node3D
	var raised := 1.0 if state in ["charge","burst"] else 0.0
	right.rotation.x = lerp_angle(right.rotation.x,aim*raised+sin(_gait*.8)*.1,1.0-exp(-6.0*delta))
	var left := torso.get_node("ArmL") as Node3D
	# Close in and it lifts the claw, then slams a shockwave into the ground.
	if _slam>0.0:
		var before := _slam
		_slam = maxf(0.0,_slam-delta)
		left.rotation.x = lerp_angle(left.rotation.x,2.6 if _slam>.35 else -.4,1.0-exp(-9.0*delta))
		if before>.30 and _slam<=.30 and is_instance_valid(director): director.ground_slam(self,7.0,18.0)
	else:
		left.rotation.x = lerp_angle(left.rotation.x,-sin(_gait*.8)*.2,1.0-exp(-5.0*delta))
		if near<7.0 and state=="move" and _clock>.8:
			_slam = 1.35;_clock = -1.0
			if is_instance_valid(director): director.warn_slam(self,7.0,1.05)
	(torso.get_node("Head") as Node3D).rotation.x = aim*.6
	if _slam<=0.0 and near<34.0: _attack(delta)
	# Hurt, it opens the missile racks on its back: get behind something solid.
	if health<max_health*.70 and _slam<=0.0 and near<34.0 and not (is_instance_valid(director) and director.scene_playing()):
		_missile_wait -= delta
		if _missile_wait<=0.0:
			_missile_wait = 9.5
			if is_instance_valid(director): director.launch_missiles(self)
	if _called_help<2 and health<max_health*(.65-.30*_called_help):
		_called_help += 1
		if is_instance_valid(director): director.warden_calls()

func _buckle(delta: float) -> void:
	stunned = maxf(0.0,stunned-delta)
	velocity = Vector3.ZERO
	var down := minf(1.0,minf((7.0-stunned)*3.0,stunned*2.5))
	if species=="Stalker":
		var body := _model.get_node("Body") as Node3D
		body.position.y = lerpf(1.02,.62,down)
		body.rotation.z = .10*down+sin(_age*21.0)*.012
		(body.get_node("Turret") as Node3D).rotation.x = -.45*down
	else:
		var hips := _model.get_node("Hips") as Node3D
		hips.position.y = lerpf(1.72,1.12,down)
		for tag in ["L","R"]:
			(hips.get_node("Thigh"+tag) as Node3D).rotation.x = .75*down
			(hips.get_node("Thigh"+tag+"/Shin"+tag) as Node3D).rotation.x = -1.45*down
		(hips.get_node("Torso") as Node3D).rotation.x = -.30*down
		(hips.get_node("Torso/Head") as Node3D).rotation.x = -.35*down+sin(_age*17.0)*.03
	if fmod(_age,.5)<delta and is_instance_valid(director): director.effects.sparks(chest(),Vector3.UP,6)
	if stunned<=0.0 and species=="Warden": (_model.get_node("Hips/Torso") as Node3D).rotation.x = 0.0

# ------------------------------------------------------------------ death
func _fall(delta: float) -> void:
	if is_instance_valid(_hum): _hum.pitch_scale = maxf(.35,_hum.pitch_scale-delta*.6)
	if species=="Skimmer":
		velocity += Vector3.DOWN*13.0*delta
		velocity.x *= 1.0-delta*.8;velocity.z *= 1.0-delta*.8
		global_position += velocity*delta
		_model.rotate_y(delta*11.0);_model.rotation.x += delta*3.0
		var floor_y := _ground(global_position)
		var wet := _sea(global_position)
		if global_position.y<=maxf(wet,floor_y)+.15 or _age>3.0:
			# A 38 kg wreck: the sea answers with a crown and a spreading ring.
			if wet>floor_y and is_instance_valid(director) and director.effects.surfaces!=null: director.effects.surfaces.splash(global_position,velocity,.34)
			_burst(1.0)
	elif species=="Stalker":
		var body := _model.get_node("Body") as Node3D
		body.position.y = maxf(.30,body.position.y-delta*1.6)
		body.rotation.z += delta*.35
		if _age>1.1: _burst(1.6)
	else:
		var hips := _model.get_node("Hips") as Node3D
		hips.position.y = maxf(.95,hips.position.y-delta*.55)
		hips.rotation.x = lerpf(hips.rotation.x,.35,delta*1.2)
		if is_instance_valid(director) and fmod(_age,.34)<delta: director.explosion(chest()+Vector3(randf_range(-.7,.7),randf_range(-1,1),randf_range(-.4,.4)),.7)
		if _age>2.4: _burst(3.0)

func _burst(size: float) -> void:
	if is_instance_valid(director): director.explosion(chest(),size)
	queue_free()
