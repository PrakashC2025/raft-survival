extends StaticBody3D
## Kaval's body: a rebuilt Stalker. Walks beside the survivor on land and deck,
## leaps to catch up, and shoots machines and the weak points of titans. It
## never lands the last blow on a titan and cannot be destroyed.
const VISUAL := preload("res://scripts/robot_visual.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const BLUE := Color(.05,.62,1.0,1.0)
const SPEED := 4.6
var player: CharacterBody3D
var workshop: Node
var awake := false
var species := "Guard"
var _model: Node3D
var _body: Node3D
var _parts: Array[MeshInstance3D] = []
var _fresh: Array[Dictionary] = []
var _gait := 0.0
var _age := 0.0
var _wait := 1.5
var _power := 0.0
var _leap := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _stand := .36
var _floor: Node3D             # what it stands on, so a drifting raft carries it
var _floor_was := Transform3D.IDENTITY

func _ready() -> void:
	name = "Kaval"
	collision_layer = 2;collision_mask = 0
	add_to_group("robot_guard")
	var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size = Vector3(1.1,1.2,1.2);shape.shape = box;shape.position.y = .8;add_child(shape)
	_model = VISUAL.stalker();add_child(_model)
	_body = _model.get_node("Body")
	for part in _model.find_children("*","MeshInstance3D",true,false):
		_parts.append(part);part.visible = false
		part.set_instance_shader_parameter("tint",BLUE);part.set_instance_shader_parameter("power",0.0)
	_body.position.y = _stand

## Firm, level ground or deck at a point near the survivor.
static func footing(who: CharacterBody3D, at: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x,who.global_position.y+1.6,at.z),Vector3(at.x,who.global_position.y-3.2,at.z),1,[who.get_rid()])
	var hit := who.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or Vector3(hit.normal).y<.7: return Vector3.INF
	var sea := who.get_tree().get_first_node_in_group("ocean")
	if sea!=null and Vector3(hit.position).y<float(sea.call("get_height",hit.position))-.25: return Vector3.INF
	return hit.position

func _pieces(item: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	match item:
		"Guard Frame": out.append(_body.get_node("Hull"))
		"Guard Cannon": out.append(_body.get_node("Turret"))
		"Guard Legs":
			for index in 4: out.append(_body.get_node("Leg%d/Thigh"%index));out.append(_body.get_node("Leg%d/Knee"%index))
	return out

func fit(item: String, fresh: bool) -> void:
	for piece in _pieces(item):
		piece.visible = true
		if fresh: _fresh.append({"node":piece,"home":piece.position,"age":-.05*_fresh.size()})
	if item=="Guard Legs": _stand = 1.02
	if fresh: _fx("sparks")
func wake() -> void: awake = true;_wait = 3.0

func _director() -> Node: return player.get_node_or_null("RobotDirector")
func _fx(kind: String) -> void:
	var boss := _director()
	if boss==null: return
	if kind=="sparks": boss.effects.sparks(global_position+Vector3.UP*.9,Vector3.UP,14,Color(1,.8,.45))
	else: boss.effects.dust(global_position,.9)

func interaction_caption() -> String:
	if not awake: return "NEXT PART"
	return "FOLLOW ME" if workshop.waiting else "WAIT HERE"
func interact_survival(_actor: Node) -> void:
	if not awake:
		player.call("_hud_toast","NEXT: "+str(workshop.next_part()).to_upper()+" · craft it, hold it, press FIT",4.0);return
	workshop.waiting = not workshop.waiting
	player.call("play_world_sfx",CONTACT.pick("robot_servo"),-6.0,global_position)
	player.call("_hud_toast","KAVAL WAITS HERE" if workshop.waiting else "KAVAL FOLLOWS",2.0)
	player.call("_queue_save")

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player): queue_free();return
	_age += delta
	_ride()
	for index in range(_fresh.size()-1,-1,-1):
		var entry := _fresh[index];entry.age += delta
		var u := smoothstep(0.0,.45,entry.age)
		(entry.node as Node3D).position = Vector3(entry.home)+Vector3.UP*(1.0-u)*.6
		if entry.age>=.45: _fresh.remove_at(index)
	_power = move_toward(_power,1.0 if awake else 0.0,delta*.8)
	for part in _parts: part.set_instance_shader_parameter("power",_power)
	_body.position.y = lerpf(_body.position.y,_stand+(sin(_age*1.7)*.012 if awake else 0.0),1.0-exp(-4.0*delta))
	if not awake: return
	var speed := _follow(delta)
	_gait += speed*delta*2.0
	for index in 4:
		var phase := _gait+(0.0 if index in [0,3] else PI)
		var leg := _body.get_node("Leg%d"%index) as Node3D
		var side := -1.0 if index%2==0 else 1.0
		var fore := -1.0 if index<2 else 1.0
		var moving := clampf(speed,0,1)
		leg.rotation.x = maxf(0.0,sin(phase))*.30*moving+(.35 if _leap>0.0 else 0.0)
		leg.rotation.y = side*(-PI*.5)+side*fore*.55+cos(phase)*.22*side*moving
		(leg.get_node("Knee") as Node3D).rotation.x = -leg.rotation.x*.8
	_fight(delta)

func _ride() -> void:
	if _leap>0.0: _floor = null;return
	if is_instance_valid(_floor) and _floor.is_inside_tree():
		var moved := _floor.global_transform*_floor_was.affine_inverse()
		if moved.origin.is_finite() and (moved*global_position).distance_to(global_position)<3.0:
			global_position = moved*global_position
			rotation.y += moved.basis.get_euler().y
	var ray := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.7,global_position+Vector3.DOWN*.9,1,[player.get_rid(),get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	_floor = null if hit.is_empty() else hit.collider as Node3D
	if _floor!=null: _floor_was = _floor.global_transform

func _follow(delta: float) -> float:
	if _leap>0.0:
		_leap -= delta
		var u := 1.0-clampf(_leap/.9,0,1)
		global_position = _from.lerp(_to,u)+Vector3.UP*sin(u*PI)*2.6
		if _leap<=0.0: global_position = _to;_fx("dust");player.call("play_world_sfx",CONTACT.pick("metal"),-6.0,_to)
		return 0.0
	var afloat: bool = player.is_swimming or is_instance_valid(player.boat_vehicle)
	visible = global_position.distance_to(player.global_position)<140.0
	if workshop.waiting or afloat or player.get_node("TitanRider").active or not player.is_on_floor(): return 0.0
	var place := player.global_position+player.global_basis.x*1.9+player.global_basis.z*1.3
	var to := place-global_position;to.y = 0
	var far := to.length()
	if far>11.0 or absf(player.global_position.y-.9-global_position.y)>2.2:
		var spot := footing(player,place)
		# A small raft may have room on one side only.
		for turn in 8:
			if spot.is_finite(): break
			spot = footing(player,player.global_position+player.global_basis.z.rotated(Vector3.UP,turn*PI*.25)*1.7)
		if spot.is_finite(): _from = global_position if far<30.0 else spot+(global_position-spot).normalized()*14.0+Vector3.UP*3.0;_to = spot;_leap = .9
		return 0.0
	# It rides a moving deck like the survivor does: always re-seated on the ground.
	var ground := footing(player,global_position)
	if ground.is_finite(): global_position.y = lerpf(global_position.y,ground.y,1.0-exp(-14.0*delta))
	if far<.7: return 0.0
	var speed := minf(SPEED,far*2.2)
	var next := global_position+to.normalized()*speed*delta
	var below := footing(player,next)
	if not below.is_finite(): return 0.0
	var eye := global_position+Vector3.UP*.9
	if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye,eye+to.normalized()*.95,1,[player.get_rid()])).is_empty(): return 0.0
	global_position = Vector3(next.x,lerpf(global_position.y,below.y,1.0-exp(-12.0*delta)),next.z)
	rotation.y = lerp_angle(rotation.y,atan2(-to.x,-to.z),1.0-exp(-5.0*delta))
	return speed

func damage() -> float: return 11.0+3.0*workshop.rank()

func _fight(delta: float) -> void:
	var boss := _director()
	if boss==null: return
	var target: Node3D = null;var best := 30.0
	for robot in boss.robots():
		if robot.get("watching")==true: continue
		var far: float = robot.chest().distance_to(global_position)
		if robot.has_method("is_titan") and not (robot.phase=="armour" and not robot.knees_broken()) and not (robot.phase=="core" and robot.hatch>0.0): continue
		if far<best: best = far;target = robot
	var turret := _body.get_node("Turret") as Node3D
	var look: Vector3 = target.chest() if target!=null else global_position+Vector3.UP*1.3-player.global_basis.z*6.0
	var local := _body.to_local(look)-turret.position
	turret.rotation.y = lerp_angle(turret.rotation.y,atan2(-local.x,-local.z),1.0-exp(-6.0*delta))
	turret.rotation.x = clampf(atan2(local.y,Vector2(local.x,local.z).length()),-.4,.7)
	_wait -= delta
	if target==null or _wait>0.0 or _leap>0.0 or boss.scene_playing() or Stats.health<=0.0: return
	_wait = 1.25
	var from := turret.to_global(Vector3(0,.095,-.70))
	var block := PhysicsRayQueryParameters3D.create(from,look,1,[player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(block)
	if not hit.is_empty() and not (hit.collider.get("titan")!=null and is_instance_valid(hit.collider.get("titan"))): return
	boss.effects.tracer(from,look,Color(.25,.75,1,.9),.045,.10)
	boss.effects.flare_light(from,Color(.3,.7,1),1.6,.08)
	player.call("play_world_sfx",CONTACT.pick("robot_shot"),-12.0,from)
	target.take_hit(damage(),look,self)
