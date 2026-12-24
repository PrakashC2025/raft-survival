extends CharacterBody3D
const RIG := preload("res://scripts/animal_rig.gd")
## Lightweight ocean predator. Mostly it only circles a swimmer at a
## distance and leaves. A real attack is rare, clearly announced (fin, circling
## closer, splashes) and can be broken off with a hit. RaftDefense can also send
## one shark to gnaw at an outer raft foundation while the survivor is aboard.
const DATA:=preload("res://scripts/animal_data.gd")
const CONTACT:=preload("res://scripts/contact_audio.gd")
const WARNING := 7.0
const HIT_REST := 90.0
const TURN_RATE := 1.5
const CHARGE_TURN_RATE := 2.3
const ACCEL := 2.2

@export var max_health := 70.0
@export var chase_speed := 4.1
@export var patrol_speed := 1.7
@export var detect_range := 85.0
@export var bite_range := 2.6
@export var bite_damage := 12.0

var health := 70.0
var _ocean: Ocean = null
var _home := Vector3.ZERO
var _time := 0.0
var _bite_timer := 0.0
var _rig: RefCounted
var _gape := 0.0
var _frame := 0
var _hit_flash := 0.0
var _encounter := 0.0
var _encounter_cooldown := 240.0
var _visit := 0.0
var _visit_cooldown := 45.0
var _flee := 0.0
var _flee_from := Vector3.ZERO
var _dying := 0.0
var _heading := 0.0
var _yaw_rate := 0.0
var _speed := 1.0
var _orbit := 0.0
var _splash := 0.0
var _phase := 0.0
var _size := 1.0
var _visual: Node3D
var _splash_audio: AudioStreamPlayer3D
var _swimmer_time := 0.0
var _warning_time := 0.0
var _rng := RandomNumberGenerator.new()
var _raft_attack: Node = null
var _raft_time := 0.0
var _raft_bites := 0
var _raft_goal := Vector3.ZERO
var _raft_speed := 0.0
const RAFT_WARNING := 6.0
const RAFT_MAX_BITES := 3
const RAFT_MAX_TIME := 50.0

const FISH_PICKUP_SCENE: PackedScene = preload("res://scenes/food_pickup.tscn")

func _ready() -> void:
	add_to_group("shark")
	health = max_health
	_home = global_position
	_ocean = get_tree().get_first_node_in_group("ocean") as Ocean
	_rng.randomize()
	_encounter_cooldown = _rng.randf_range(35,65)
	_visit_cooldown = _rng.randf_range(25,70)
	_size = _rng.randf_range(.9,1.12);_phase = _rng.randf()*TAU
	_heading = _rng.randf_range(-PI,PI);_orbit = _phase
	_visual = RIG.create("Shark")
	_visual.name = "SharkVisual"
	add_child(_visual)
	for part in _visual.find_children("*","MeshInstance3D",true,false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(part as MeshInstance3D).material_overlay = preload("res://scripts/survival_animal.gd").night_outline()
	_rig = RIG.new(_visual,"Shark")
	_visual.scale = Vector3.ONE*_size
	_splash_audio = AudioStreamPlayer3D.new();_splash_audio.unit_size = 8;_splash_audio.max_distance = 40;add_child(_splash_audio)

func _physics_process(delta: float) -> void:
	_time += delta
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if not is_instance_valid(player) or Stats.health <= 0 or GameSettings.is_open:
		velocity = Vector3.ZERO
		return
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud != null and hud.call("gameplay_input_blocked"):
		velocity = Vector3.ZERO
		return
	if _dying > 0.0:
		_dying -= delta
		_visual.rotation.z = move_toward(_visual.rotation.z, PI, delta*3.0)
		global_position.y -= delta*.6
		_phase += delta*7.0
		_rig.spine_wave(["spine1","spine2","spine3","fluke"],[.05,.09,.13,.18],_phase,clampf(_dying-.6,0.0,1.0))
		_rig.turn("jaw",-.3)
		if _dying <= 0.0: queue_free()
		return
	_encounter = maxf(0.0, _encounter - delta)
	_encounter_cooldown = maxf(0.0, _encounter_cooldown - delta)
	_visit_cooldown = maxf(0.0, _visit_cooldown - delta)
	_visit = maxf(0.0, _visit - delta)
	_flee = maxf(0.0, _flee - delta)
	_bite_timer = maxf(0.0, _bite_timer - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)

	var chasing := false
	var surfaced := false
	var turn_limit := TURN_RATE
	var target := _home + Vector3(sin(_time * 0.17 + _phase) * 14.0, 0.0, cos(_time * 0.13 + _phase) * 14.0)
	var speed := patrol_speed
	var raft_mode := _update_raft_attack(delta, player)
	var titan := DATA.titan_near(get_tree(),global_position)
	var swimming: bool = player.get("is_swimming") == true
	if titan != null or _flee > 0.0:
		# Driven off, or a giant is awake: swim hard the other way.
		var from: Vector3 = titan.global_position if titan != null else _flee_from
		target = global_position*2.0 - from
		speed = chase_speed*1.35;turn_limit = 3.2
		_encounter = 0.0;_warning_time = 0.0;_visit = 0.0
	elif raft_mode:
		target = _raft_goal
		speed = _raft_speed
		surfaced = true
	elif swimming:
		_swimmer_time += delta
		var distance := global_position.distance_to(player.global_position)
		if _encounter <= 0 and _encounter_cooldown <= 0 and _swimmer_time > 20 and distance < detect_range:
			if get_parent().has_method("allow_encounter") and get_parent().call("allow_encounter",self):
				_begin_attack(player)
		if _encounter <= 0 and _visit <= 0 and _visit_cooldown <= 0 and _swimmer_time > 8 and distance < 45.0:
			_visit = _rng.randf_range(16.0,26.0)
			_visit_cooldown = _rng.randf_range(100.0,220.0)
			_tell(player,"A SHARK IS LOOKING · STAY CALM")
		_warning_time = maxf(0.0,_warning_time-delta)
		if _encounter > 0 and can_attack(player) and distance < detect_range:
			target = player.global_position
			speed = chase_speed
			turn_limit = CHARGE_TURN_RATE
			chasing = true
			if distance <= bite_range and _bite_timer <= 0.0 and _warning_time <= 0.0 and _clear_bite(player):
				_bite_player(player)
				_bite_timer = 6.0
				_encounter = 0.0
				_back_off(player.global_position,4.0)
		elif _encounter > 0:
			# The warning: circle ever closer with the fin out of the water.
			var near := lerpf(4.5,9.0,clampf(_warning_time/WARNING,0.0,1.0))
			target = _circle(player.global_position,near,delta,patrol_speed*1.7)
			speed = patrol_speed*1.7;turn_limit = CHARGE_TURN_RATE
			surfaced = true
			_splash -= delta
			if _splash <= 0.0:
				_splash = 1.6;_play_splash()
		elif _visit > 0:
			# Curious only: circles at a distance, then swims off.
			target = _circle(player.global_position,11.0 if _visit > 5.0 else 30.0,delta,patrol_speed*1.25)
			speed = patrol_speed*1.25
			surfaced = _visit > 5.0
		elif distance < 14.0:
			target = global_position*2.0 - player.global_position
		if distance > detect_range:
			_swimmer_time = 0.0
	else:
		_swimmer_time = 0.0
		_encounter = 0.0
		_warning_time = 0.0
		_visit = 0.0
	_swim(delta,player,target,speed,turn_limit,chasing,surfaced,raft_mode)

func _circle(centre: Vector3, radius: float, delta: float, speed: float) -> Vector3:
	var at := global_position - centre
	_orbit = atan2(at.z,at.x) + clampf(speed*2.2/maxf(radius,1.0),.3,1.2)
	return centre + Vector3(cos(_orbit),0.0,sin(_orbit))*(radius+sin(_time*.8+_phase)*delta)

## Limited turn rate and acceleration; the body banks into turns, pitches with
## its climb and beats its tail faster the faster it goes.
func _swim(delta: float, player: Node3D, target: Vector3, speed: float, turn_limit: float, chasing: bool, surfaced: bool, raft_mode: bool) -> void:
	var flat := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var off := 0.0
	if flat.length_squared() > 0.04:
		off = wrapf(DATA.heading_of(flat)-_heading,-PI,PI)
	_yaw_rate = move_toward(_yaw_rate,clampf(off*2.5,-turn_limit,turn_limit),turn_limit*3.0*delta)
	_heading = wrapf(_heading+_yaw_rate*delta,-PI,PI)
	# It never stops; it only slows while it comes round.
	var wanted := speed*lerpf(1.0,.55,clampf(absf(off)/PI,0.0,1.0))
	if flat.length_squared() <= 0.04: wanted = 0.3
	_speed = move_toward(_speed,wanted,ACCEL*delta*(1.0 if wanted>_speed else 1.6))
	var surface := float(_ocean.get_height(global_position)) if _ocean != null else 0.0
	var bob := sin(_time * 1.4 + _phase) * 0.14
	var target_y := surface - 0.75 + bob
	if surfaced: target_y = surface - 0.42*_size + bob*.3
	if raft_mode: target_y = surface - 0.38
	if chasing: target_y = player.global_position.y + 0.15
	var vertical := clampf((target_y - global_position.y) * 1.8, -1.2, 1.2)
	var forward := DATA.forward_of(_heading)
	velocity = Vector3(forward.x * _speed, vertical, forward.z * _speed)
	move_and_slide()
	rotation.y = _heading
	var beat := 2.2+_speed*1.6
	_phase = fposmod(_phase+delta*beat,TAU*64.0)
	var ease := 1.0-exp(-delta*5.0)
	_visual.rotation.z = lerpf(_visual.rotation.z,clampf(_yaw_rate*_speed*.09,-.45,.45),ease)
	_visual.rotation.x = lerpf(_visual.rotation.x,atan2(vertical,maxf(1.0,_speed)),ease)
	_frame += 1
	var far := global_position.distance_squared_to(player.global_position) > 900.0
	if not far or _frame%3 == 0:
		_pose(delta*(3.0 if far else 1.0),player,chasing)

## The swimming wave grows toward the tail, the body curves into a turn, the
## head steers against it and the jaws open as it closes on a swimmer.
func _pose(delta: float, player: Node3D, chasing: bool) -> void:
	var strength := clampf(.3+_speed*.22,.3,1.25)
	var bend := clampf(-_yaw_rate*.07,-.14,.14)
	_rig.spine_wave(["spine1","spine2","spine3","fluke"],[.055,.10,.17,.26],_phase,strength,bend)
	var close := 0.0
	if chasing: close = clampf((6.0-global_position.distance_to(player.global_position))/3.0,0.0,1.0)
	# Just after a bite the jaws snap once or twice before shutting.
	if _bite_timer > 5.0: close = absf(sin((6.0-_bite_timer)*14.0))
	_gape = lerpf(_gape,close,1.0-exp(-delta*12.0))
	var jolt := sin(_hit_flash*50.0)*_hit_flash
	_rig.turn("hips",0.0,-sin(_phase+.6)*.022*strength+jolt,jolt*.8)
	_rig.turn("head",.22*_gape,-sin(_phase+1.1)*.03*strength-bend*1.4+jolt)
	_rig.turn("jaw",-.62*_gape-.04*maxf(0.0,sin(_time*2.1)))
	for side in [["l",-1.0],["r",1.0]]:
		_rig.turn("fin_%s"%side[0],0.0,0.0,float(side[1])*clampf(_yaw_rate*float(side[1])*.2,-.2,.2)-float(side[1])*.12*_gape)

func _tell(player: Node3D, text: String) -> void:
	if player.has_method("_hud_toast"): player.call("_hud_toast",text)
	elif player.has_method("hud_toast"): player.call("hud_toast",text,4.0)

func _play_splash() -> void:
	_splash_audio.stream = CONTACT.pick_action("water")
	_splash_audio.pitch_scale = .7
	_splash_audio.play()

func _begin_attack(player: Node3D) -> void:
	_encounter = 42.0
	_warning_time = WARNING
	_encounter_cooldown = _rng.randf_range(110,170)
	_visit = 0.0;_splash = 0.0
	_tell(player,"SHARK ATTACK COMING · GET OUT OR HIT IT")
	if player.has_method("on_sea_attack"): player.call("on_sea_attack",self)

func _back_off(from: Vector3, seconds: float) -> void:
	_flee = seconds
	_flee_from = from
	_visit_cooldown = maxf(_visit_cooldown,60.0)

## A suit power hit: a shark is big, so it takes two strong ones.
func take_power(amount: float, from: Vector3) -> void:
	if amount <= 0 or _dying > 0.0: return
	take_damage(DATA.power_damage("Shark",amount),from)

## Spears, thrown spears and arrows pass the attacking player node; older
## callers passed a position. Both drive the shark away from the attacker.
func take_damage(amount: float, attacker: Variant = null) -> void:
	if _dying > 0.0: return
	health -= amount
	_hit_flash = 0.25
	_encounter = 0.0
	_warning_time = 0.0
	if is_instance_valid(_raft_attack):
		var service := _raft_attack
		_raft_attack = null
		service.call("attack_finished", self, "repelled")
	var attacker_position := Vector3.ZERO
	if attacker is Vector3:
		attacker_position = attacker
	elif attacker is Node3D and is_instance_valid(attacker):
		attacker_position = (attacker as Node3D).global_position
	# A hit breaks off the attack: it turns tail and stays away.
	_back_off(attacker_position if attacker_position != Vector3.ZERO else global_position+DATA.forward_of(_heading), 7.0)
	_encounter_cooldown = maxf(_encounter_cooldown,HIT_REST)
	if attacker_position != Vector3.ZERO:
		var away := (global_position - attacker_position).normalized()
		_home = global_position + Vector3(away.x, 0.0, away.z) * 18.0
	if health <= 0.0:
		_drop_fish()
		remove_from_group("shark")
		collision_layer = 0
		collision_mask = 0
		_dying = 1.6

## Raft attacks: a warned approach, then up to three bites at the bite point the
## RaftDefense service reports each frame (it follows the drifting raft).
func begin_raft_attack(service: Node) -> bool:
	if service == null or _encounter > 0.0 or health <= 0.0 or _flee > 0.0 or is_instance_valid(_raft_attack):
		return false
	_raft_attack = service
	_raft_time = 0.0
	_raft_bites = 0
	_bite_timer = 0.0
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("on_sea_attack"): player.call("on_sea_attack",self)
	# A raid counts as the rare attack: no swimmer attack follows it soon after.
	if get_parent().has_method("hold_attacks"): get_parent().call("hold_attacks")
	return true

func is_attacking_raft() -> bool:
	return is_instance_valid(_raft_attack)

func end_raft_attack() -> void:
	_raft_attack = null

func _update_raft_attack(delta: float, player: Node3D) -> bool:
	if not is_instance_valid(_raft_attack):
		_raft_attack = null
		return false
	var service := _raft_attack
	if player == null or player.get("is_swimming") == true:
		# A swimmer is the more urgent target; the normal warned encounter rules apply.
		_raft_attack = null
		service.call("attack_finished", self, "swimmer")
		return false
	_raft_time += delta
	var bite_at: Vector3 = service.call("bite_point")
	if not bite_at.is_finite() or _raft_time > RAFT_MAX_TIME or _raft_bites >= RAFT_MAX_BITES:
		_raft_attack = null
		service.call("attack_finished", self, "done")
		return false
	if _raft_time < RAFT_WARNING:
		var spin := _raft_time * 0.9 + _home.x
		_raft_goal = bite_at + Vector3(cos(spin), 0.0, sin(spin)) * 7.0
		_raft_speed = patrol_speed * 1.8
		return true
	_raft_goal = bite_at
	_raft_speed = chase_speed * 0.8
	var flat := Vector2(bite_at.x - global_position.x, bite_at.z - global_position.z)
	if flat.length() <= 1.15 and _bite_timer <= 0.0:
		_raft_bites += 1
		_bite_timer = 4.5
		service.call("raft_bitten", self)
	return true

func _drop_fish() -> void:
	var drop := FISH_PICKUP_SCENE.instantiate() as Node3D
	if drop == null:
		return
	drop.set("item_name", "Fish")
	var scene_root := get_tree().current_scene
	if scene_root == null:
		scene_root = get_parent()
	if scene_root == null:
		drop.free()
		return
	scene_root.add_child(drop)
	var water_y := -0.45
	if _ocean != null:
		water_y = float(_ocean.call("get_height", global_position))
	drop.global_position = Vector3(global_position.x, water_y + 0.2, global_position.z)

func _bite_player(player: Node3D) -> void:
	if not can_attack(player): return
	if player.has_method("take_shark_damage"):
		player.call("take_shark_damage", bite_damage)
	else:
		Stats.change_health(-bite_damage)

func can_attack(player: Node3D) -> bool:
	return is_instance_valid(player) and player.get("is_swimming") == true and not is_instance_valid(player.get("boat_vehicle")) and _encounter > 0 and _warning_time <= 0 and Stats.health > 0

func _clear_bite(player: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position,player.global_position,1,[get_rid(),player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()
