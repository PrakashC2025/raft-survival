extends StaticBody3D
## The trunk of a felled tree. Bare hands lift it onto the shoulder; an axe cuts
## it exactly where the reticle points, so the survivor decides how many pieces
## there are and how long each is. Short pieces go in the bag as firewood.
const CONTACT := preload("res://scripts/contact_audio.gd")
const LEAST := .35                   # nothing shorter than this is cut off
const SHORT := .95                   # a piece the hand can pocket as firewood
const MOST := 16
const required_tool := "Axe"
var health := 1
var length := 3.0
var radius := .15
var carried := false
var _parts: Array[MeshInstance3D] = []
var _shape: CollisionShape3D
static var _bark: StandardMaterial3D
static var _wood: StandardMaterial3D

static func lay(base: Vector3, away: Vector3, height: float, thick: float) -> StaticBody3D:
	var tree := Engine.get_main_loop() as SceneTree
	if tree.current_scene==null: return null
	var logs := tree.get_nodes_in_group("tree_log")
	if logs.size()>=MOST: logs[0].queue_free()
	var log_of: StaticBody3D = load("res://scripts/tree_log.gd").new()
	log_of.length = clampf(height*.55,1.6,4.2);log_of.radius = clampf(thick,.10,.24)
	tree.current_scene.add_child(log_of)
	var flat := Vector3(away.x,0,away.z).normalized()
	if flat.length()<.5: flat = Vector3.FORWARD
	# Bullet holes go down with the trunk instead of hanging in the air.
	var effects: Node = log_of._effects()
	if effects!=null: effects.clear_marks(base,1.0,height+1.0)
	log_of.settle(base+flat*(log_of.length*.5+.45),flat)
	return log_of

func _ready() -> void:
	name = "TreeLog"
	collision_layer = 3;collision_mask = 0
	add_to_group("tree_log")
	if _bark==null:
		_bark = StandardMaterial3D.new();_bark.albedo_texture = preload("res://textures/foliage/bark_tone.png");_bark.albedo_color = Color(.52,.40,.29)
		_bark.normal_enabled = true;_bark.normal_texture = preload("res://textures/foliage/bark_normal.png");_bark.roughness = .95;_bark.uv1_scale = Vector3(2,3,1)
		_wood = StandardMaterial3D.new();_wood.albedo_color = Color(.80,.62,.40);_wood.roughness = .85
	_shape = CollisionShape3D.new();_shape.shape = CylinderShape3D.new();_shape.rotation.x = PI*.5;add_child(_shape)
	for index in 5:
		var part := MeshInstance3D.new();part.mesh = CylinderMesh.new() if index<3 else TorusMesh.new()
		part.rotation.x = PI*.5;part.material_override = _bark if index==0 else _wood;part.visibility_range_end = 70.0
		add_child(part);_parts.append(part)
	_shape_up()

func _shape_up() -> void:
	(_shape.shape as CylinderShape3D).radius = radius;(_shape.shape as CylinderShape3D).height = length
	var trunk := _parts[0].mesh as CylinderMesh
	trunk.top_radius = radius*.92;trunk.bottom_radius = radius;trunk.height = length;trunk.radial_segments = 14;trunk.cap_top = false;trunk.cap_bottom = false
	for side in 2:
		var face := _parts[1+side].mesh as CylinderMesh
		face.top_radius = radius*(.93 if side==0 else 1.0)-.004;face.bottom_radius = face.top_radius;face.height = .012;face.radial_segments = 14
		_parts[1+side].position.z = (length*.5-.006)*(1.0 if side==0 else -1.0)
		var ring := _parts[3+side].mesh as TorusMesh       # a growth ring on each cut end
		ring.inner_radius = radius*.50;ring.outer_radius = radius*.56;ring.rings = 14;ring.ring_segments = 4
		_parts[3+side].position.z = length*.5*(1.0 if side==0 else -1.0)
		_parts[3+side].scale.y = .3

## Lies on the ground under both ends.
var _deck: Node3D                    # the raft it lies on, and where on it
var _on_deck := Transform3D.IDENTITY
func _physics_process(_delta: float) -> void:
	if carried: return
	if is_instance_valid(_deck): global_transform = (_deck.global_transform*_on_deck).orthonormalized()
	else: set_physics_process(false)

func settle(centre: Vector3, along: Vector3) -> void:
	_settle(centre,along)
	var below := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position,global_position+Vector3.DOWN*(radius+.5),1,[get_rid()]))
	_deck = below.collider if not below.is_empty() and (below.collider as Node).is_in_group("raft") else null
	if _deck!=null: _on_deck = _deck.global_transform.affine_inverse()*global_transform
	set_physics_process(_deck!=null)

func _settle(centre: Vector3, along: Vector3) -> void:
	var flat := Vector3(along.x,0,along.z).normalized()
	var ends: Array[Vector3] = []
	for side in [1.0,-1.0]:
		var at: Vector3 = centre+flat*length*.42*float(side)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.6,at+Vector3.DOWN*12.0,1,[get_rid()]))
		ends.append(hit.position if not hit.is_empty() else Vector3(at.x,NAN,at.z))
	# An end over nothing: the log balances on what is under its middle, or floats.
	if is_nan(ends[0].y) or is_nan(ends[1].y):
		var under := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(centre+Vector3.UP*1.6,centre+Vector3.DOWN*12.0,1,[get_rid()]))
		var rest_on: float = under.position.y if not under.is_empty() else -4.0
		for end in 2: ends[end].y = rest_on
	var way := (ends[0]-ends[1]).normalized()
	global_transform = Transform3D(Basis.looking_at(-way,Vector3.UP),(ends[0]+ends[1])*.5+Vector3.UP*radius*.9)
	var sea := get_tree().get_first_node_in_group("ocean")
	if sea==null: return
	var level := float(sea.call("get_height",global_position))-radius*.3
	if global_position.y>=level: return
	global_position.y = level
	var effects := _effects()
	if effects!=null: effects.surfaces.splash(global_position,Vector3.DOWN*6.0,.45)

func _effects() -> Node:
	var player := get_tree().get_first_node_in_group("player")
	var effects: Node = player.get_node("RobotDirector").effects if player!=null else null
	return effects if is_instance_valid(effects) and effects.surfaces!=null else null

func firewood() -> int: return maxi(1,roundi(length*2.0))

func interaction_caption() -> String:
	var player := get_tree().get_first_node_in_group("player")
	if player!=null and player.get("active_item")=="Axe": return "CUT HERE" if length>=LEAST*2.0 else "TAKE WOOD"
	return "TAKE WOOD" if length<SHORT else "LIFT LOG"

func interact_survival(actor: Node3D) -> void:
	if carried: return
	if length<LEAST*2.0 or (length<SHORT and actor.get("active_item")!="Axe"): _pocket(actor)
	elif actor.get("active_item")=="Axe": actor.get_node("SurvivalTools").call("use")
	else: actor.get_node("SurvivorMoves").call("lift",self)

func _pocket(actor: Node3D) -> void:
	if not Inventory.try_exchange({},{"Wood":firewood()}): actor.call("_hud_toast","BAG FULL");return
	Inventory.notify_pickup("Wood",firewood())
	actor.call("play_action","grab",.6,global_position,"Wood");actor.call("_queue_save")
	queue_free()

func tool_hit(actor: Node3D, item: String) -> bool:
	if carried or item!="Axe" or actor.global_position.distance_to(global_position)>length*.5+4.0: return false
	if length<LEAST*2.0: _pocket(actor);return true
	return cut(actor.get("aim_point"),actor)!=null

## Two logs where there was one; returns the new one.
func cut(at: Vector3, actor: Node3D = null) -> StaticBody3D:
	if length<LEAST*2.0: return null
	var here := clampf(to_local(at).z,-length*.5+LEAST,length*.5-LEAST)
	var along := global_basis.z
	var first := here+length*.5;var second := length-first
	var tail := global_position-global_basis.z*length*.5
	var other: StaticBody3D = load("res://scripts/tree_log.gd").new()
	other.length = second;other.radius = radius*.97
	get_parent().add_child(other)
	other.settle(tail+along*(first+second*.5+.05),along)
	length = first;_shape_up();settle(tail+along*(first*.5-.05),along)
	if actor!=null:
		actor.call("play_world_sfx",CONTACT.pick("wood"),-4.0,at)
		var effects: Node = actor.get_node("RobotDirector").effects
		if effects!=null: effects.surfaces.wood(at,Vector3.UP,500.0)
	return other
