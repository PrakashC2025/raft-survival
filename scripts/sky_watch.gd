extends Node3D
## AEON looks for survivors. After some days a flying wing crosses overhead now
## and then and lets go one drone that only follows and watches. Both can be
## shot: the drone fights once it is hit, the wing burns, falls and leaves
## salvage where it comes down.
const CONTACT := preload("res://scripts/contact_audio.gd")
const FIRST_DAY := 6
const SPEED := 27.0
const FAR := 330.0
const HIGH := 52.0
var player: CharacterBody3D
var wait := 90.0
var passes := 0
var wing: StaticBody3D
var drone: Node3D
var _way := Vector3.FORWARD
var _gone := 0.0
var _sent := false
var _fall := Vector3.ZERO
var _smoke := 0.0

class Wing extends StaticBody3D:
	var health := 320.0
	var dying := false
	var owner_watch: Node
	func chest() -> Vector3: return global_position
	func take_hit(amount: float, _at: Vector3, _source: Node = null) -> bool:
		if dying or amount<=0.0: return false
		health -= amount
		if health<=0.0: dying = true;owner_watch.shot_down()
		return true

func _ready() -> void:
	name = "SkyWatch";top_level = true
	player = get_parent() as CharacterBody3D

static func model() -> Node3D:
	var root := Node3D.new()
	var tool := SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A flat flying wing seen mostly from below: nose, swept tips, notched tail.
	var edge := [Vector3(0,0,-6),Vector3(13,.2,4.6),Vector3(11.2,.2,6.2),Vector3(4.2,0,3.4),Vector3(0,0,5.4),Vector3(-4.2,0,3.4),Vector3(-11.2,.2,6.2),Vector3(-13,.2,4.6)]
	for index in edge.size():
		var a: Vector3 = edge[index];var b: Vector3 = edge[(index+1)%edge.size()]
		for corner in [Vector3(0,1.25,0),a,b,Vector3(0,-.75,0),b,a]: tool.add_vertex(corner)
	tool.generate_normals()
	var skin := StandardMaterial3D.new();skin.albedo_color = Color(.10,.115,.13);skin.metallic = .75;skin.roughness = .38;skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := MeshInstance3D.new();body.mesh = tool.commit();body.material_override = skin;root.add_child(body)
	for lamp in [[Vector3(0,-.55,-2.2),Color(1,.12,.06),.42],[Vector3(12.4,.1,5.2),Color(1,.2,.1),.2],[Vector3(-12.4,.1,5.2),Color(.2,1,.4),.2],[Vector3(2.4,.1,4.4),Color(.45,.8,1),.5],[Vector3(-2.4,.1,4.4),Color(.45,.8,1),.5]]:
		var ball := SphereMesh.new();ball.radius = lamp[2];ball.height = lamp[2]*1.4;ball.radial_segments = 10;ball.rings = 6
		var glow := StandardMaterial3D.new();glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;glow.albedo_color = Color(lamp[1])*1.8
		var part := MeshInstance3D.new();part.mesh = ball;part.material_override = glow;part.position = lamp[0];root.add_child(part)
	return root

func ready_to_pass() -> bool:
	return player.get_survival_day()>=FIRST_DAY and wing==null and not player.is_swimming and not player.get_node("RobotDirector").fighting() \
		and not player.get_node("Cinematics").busy() and Stats.health>0.0

func start_pass() -> void:
	if is_instance_valid(wing): return
	var bearing := randf()*TAU
	_way = Vector3(cos(bearing),0,sin(bearing))
	wing = Wing.new();wing.owner_watch = self;wing.collision_layer = 2;wing.collision_mask = 0
	wing.add_child(model())
	var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size = Vector3(20,1.8,9);shape.shape = box;wing.add_child(shape)
	var hum := AudioStreamPlayer3D.new();hum.stream = preload("res://scripts/robot_enemy.gd").looped("robot_rotor");hum.pitch_scale = .45;hum.unit_size = 26.0;hum.max_distance = 340.0;hum.volume_db = 2.0;wing.add_child(hum)
	add_child(wing)
	wing.global_position = player.global_position-_way*FAR+Vector3.UP*HIGH
	wing.look_at(wing.global_position+_way,Vector3.UP)
	hum.play()
	_gone = 0.0;_sent = false;_fall = Vector3.ZERO;passes += 1
	player.call("_hud_toast","SOMETHING IS COMING OVER · AEON IS LOOKING FOR YOU",3.0)

func shot_down() -> void:
	_fall = _way*SPEED
	_effects("explosion",[wing.global_position,2.2])
	player.call("play_world_sfx",CONTACT.pick("explosion"),2.0,wing.global_position)

func _effects(what: String, values: Array) -> void:
	var effects: Node = player.get_node("RobotDirector").effects
	if is_instance_valid(effects): effects.callv(what,values)

func _physics_process(delta: float) -> void:
	if wing==null:
		if is_instance_valid(drone) and drone.get("watching")==true and drone._age>75.0: drone.leave()
		wait -= delta
		if wait<=0.0:
			wait = 20.0
			if ready_to_pass(): start_pass();wait = randf_range(900.0,1500.0)
		return
	if wing.dying: _crash(delta);return
	wing.global_position += _way*SPEED*delta
	_gone += SPEED*delta
	if not _sent and _gone>FAR-12.0:
		_sent = true
		drone = player.get_node("RobotDirector").spawn("Skimmer",wing.global_position+Vector3.DOWN*3.0)
		if drone!=null: drone.watching = true
	if _gone>FAR*2.2: wing.queue_free();wing = null

func _crash(delta: float) -> void:
	_fall.y -= 9.81*delta*.8
	var from := wing.global_position
	var to := from+_fall*delta
	wing.rotate_object_local(Vector3.BACK,delta*.9);wing.rotate_object_local(Vector3.RIGHT,-delta*.35)
	_smoke -= delta
	if _smoke<=0.0: _smoke = .16;_effects("explosion",[from,.7])
	var sea := get_tree().get_first_node_in_group("ocean")
	var level: float = float(sea.call("get_height",to)) if sea!=null else 0.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to+Vector3.DOWN*.5,1))
	wing.global_position = to
	if hit.is_empty() and to.y>level: return
	var at: Vector3 = hit.position if not hit.is_empty() else Vector3(to.x,level,to.z)
	var effects: Node = player.get_node("RobotDirector").effects
	if is_instance_valid(effects):
		effects.plasma().burst("water" if hit.is_empty() else "ground",hit,at,2.6)
		effects.explosion(at,3.0)
	player.call("play_world_sfx",CONTACT.pick("explosion"),4.0,at)
	player.get_node("RobotDirector").shake(clampf(1.2-player.global_position.distance_to(at)/120.0,0.0,.9))
	if player.global_position.distance_to(at)<9.0: player.get_node("RobotDirector").hurt_player(25.0,at)
	player.get_node("SurvivalServices").drop_items([{"item":"Metal","count":8},{"item":"Wire","count":4},{"item":"Motor","count":1},{"item":"Power Cell","count":3}],at+Vector3.UP*.4)
	wing.queue_free();wing = null
	player.call("_queue_save")
