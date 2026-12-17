extends RigidBody3D
class_name Debris

# ---- Identity (kept so Inventory can collect it) ----
@export var item_name := "Wood"

# ---- Ocean current (assigned by the spawner so all debris share a stream) ----
@export var current_direction: Vector3 = Vector3(0, 0, 1)
@export var current_speed: float = 0.32

# ---- Floating profile ----
@export var freeboard: float = 0.15
@export var buoyancy: float = 8.0
@export var max_vertical_speed: float = 2.0

# World position where this piece was spawned; the spawner uses it to
# measure how far downstream it has travelled before despawning.
var travel_start: Vector3 = Vector3.ZERO
var collected: bool = false
var is_hooked: bool = false

var mass_kg: float = 2.0
var ocean: Ocean = null

var _wander_seed: float = 0.0
var _side_drift: float = 0.0
var _speed_variation: float = 1.0
var _rot_speed: float = 0.0

# Fade in/out
var _fade_timer: float = 0.0
var _fade_duration: float = 1.5
var fade_duration: float = 1.5:
	set(value):
		fade_duration = maxf(0.1, value)
		_fade_duration = fade_duration
var amount: int = 1
var _is_fading_in: bool = true
var _is_fading_out: bool = false
var _fade_material: StandardMaterial3D = null
var _model_visual: Node3D = null

const BUOY_DAMPING: float = 3.0
const STONE_SCENE: PackedScene = preload("res://models/kenney_rock_small.glb")
const COCONUT_SCENE: PackedScene = preload("res://models/kenney_coconut.glb")
const OBJECT_MATERIALS := preload("res://scripts/object_materials.gd")
const RESOURCE_VISUAL := preload("res://scripts/resource_visual.gd")
var _visual_geometry: Array[GeometryInstance3D] = []

# Each entry controls how "floaty" that item looks (rides higher/lower).
const ITEM_PROFILES := {
	"WindGenerator": {"mass": 6.0, "freeboard": 0.10, "color": Color(.27, .32, .29)},
	"ElectricLamp": {"mass": 1.0, "freeboard": 0.10, "color": Color(.55, .57, .51)},
	"Wood":         {"mass": 2.0, "freeboard": 0.07, "color": Color(0.85, 0.65, 0.35)},
	"Rope":         {"mass": 1.0, "freeboard": 0.01, "color": Color(0.75, 0.60, 0.35)},
	"Plastic":      {"mass": 0.6, "freeboard": 0.08, "color": Color(0.3, 0.7, 1.0)},
	"Barrel":       {"mass": 5.0, "freeboard": 0.22, "color": Color(0.55, 0.38, 0.22)},
	"Crate":        {"mass": 4.0, "freeboard": 0.14, "color": Color(0.65, 0.48, 0.28)},
	"Scrap":        {"mass": 3.0, "freeboard": 0.02, "color": Color(0.5, 0.5, 0.55)},
	"PalmSeed":     {"mass": 0.4, "freeboard": 0.04, "color": Color(0.45, 0.30, 0.15)},
	"Thatch":       {"mass": 0.5, "freeboard": 0.03, "color": Color(0.80, 0.75, 0.40)},
	"Potato":       {"mass": 0.3, "freeboard": 0.02, "color": Color(0.62, 0.48, 0.28)},
	"Stone":        {"mass": 4.0, "freeboard": 0.01, "color": Color(0.52, 0.54, 0.56)},
	"Coconut":      {"mass": 0.8, "freeboard": 0.06, "color": Color(0.38, 0.24, 0.12)},
}

func _ready() -> void:
	add_to_group("debris")
	
	# Keep simulation predictable & light
	gravity_scale = 0.0
	freeze_mode = FREEZE_MODE_KINEMATIC
	custom_integrator = true
	linear_damp = 1.0
	angular_damp = 2.0

	_wander_seed = randf() * 1000.0
	_side_drift = randf_range(-0.12, 0.12)
	_speed_variation = randf_range(0.85, 1.15)
	_rot_speed = randf_range(-0.4, 0.4)

	_apply_profile()
	_setup_collision()
	_setup_visual()

	ocean = get_tree().get_first_node_in_group("ocean") as Ocean
	_is_fading_in = true
	_fade_timer = 0.0

func setup(p_item_name: String, p_direction: Vector3, p_speed: float) -> void:
	item_name = p_item_name
	current_direction = p_direction.normalized()
	current_speed = p_speed
	_apply_profile()

func _apply_profile() -> void:
	var prof: Dictionary = ITEM_PROFILES.get(item_name, ITEM_PROFILES["Wood"])
	mass_kg = prof.get("mass", 2.0)
	freeboard = prof.get("freeboard", 0.05)
	mass = mass_kg

func _setup_collision() -> void:
	# Reuse any existing CollisionShape3D in scene, else create an approximate one
	if has_node("CollisionShape3D"):
		return
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	match item_name:
		"Barrel":
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.35
			cyl.height = 0.9
			col.shape = cyl
		"Crate":
			box.size = Vector3(0.7, 0.7, 0.7)
			col.shape = box
		"Wood":
			box.size = Vector3(0.25, 0.15, 1.4)
			col.shape = box
		"Rope":
			box.size = Vector3(0.5, 0.1, 0.5)
			col.shape = box
		"Plastic":
			box.size = Vector3(0.4, 0.3, 0.4)
			col.shape = box
		"Stone":
			var sph := SphereShape3D.new()
			sph.radius = 0.22
			col.shape = sph
		"Coconut":
			var sph := SphereShape3D.new()
			sph.radius = 0.20
			col.shape = sph
		_:
			box.size = Vector3(0.4, 0.3, 0.4)
			col.shape = box
	add_child(col)

func _setup_visual() -> void:
	# If artist assigned a mesh child in editor, keep it
	for child in get_children():
		if child is MeshInstance3D:
			return

	var prof: Dictionary = ITEM_PROFILES.get(item_name, ITEM_PROFILES["Wood"])
	var base_col: Color = prof.get("color", Color.WHITE)

	_fade_material = StandardMaterial3D.new()
	_fade_material.albedo_color = base_col
	_fade_material.roughness = 0.6
	_fade_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fade_material.albedo_color.a = 0.0

	var vis := Node3D.new()
	vis.name = "Visual"
	add_child(vis)
	_model_visual = vis

	match item_name:
		"Wood":
			_build_plank_visual(vis)
		"Rope":
			_build_rope_visual(vis)
		"Plastic":
			_build_plastic_visual(vis)
		"Barrel":
			_build_barrel_visual(vis)
		"Crate":
			_build_crate_visual(vis)
		"Scrap":
			_build_scrap_visual(vis)
		"PalmSeed":
			_build_seed_visual(vis)
		"Thatch":
			_build_thatch_visual(vis)
		"Potato":
			_build_potato_visual(vis)
		"Stone":
			_build_scene_visual(vis, STONE_SCENE, Vector3.ONE * 0.85)
		"Coconut":
			_build_scene_visual(vis, COCONUT_SCENE, Vector3.ONE * 0.9)
		"WindGenerator", "ElectricLamp":
			vis.add_child(RESOURCE_VISUAL.create(item_name))
		_:
			_build_box_visual(vis, Vector3(0.4, 0.3, 0.4))
	_cache_visual_geometry(vis)

func _cache_visual_geometry(root: Node) -> void:
	_visual_geometry.clear()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is GeometryInstance3D:
			_visual_geometry.append(node as GeometryInstance3D)
		for child in node.get_children():
			stack.append(child)

func _build_scene_visual(parent: Node3D, scene: PackedScene, model_scale: Vector3) -> void:
	if scene == null:
		_build_box_visual(parent, Vector3(0.3, 0.3, 0.3))
		return
	var inst := scene.instantiate()
	inst.scale = model_scale
	parent.add_child(inst)

func _debris_material(kind: int) -> ShaderMaterial:
	var prof: Dictionary = ITEM_PROFILES.get(item_name, ITEM_PROFILES["Wood"])
	return OBJECT_MATERIALS.make(kind, prof.get("color", Color.WHITE), 0.85)

func _build_plank_visual(parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.12, 1.35)
	mi.mesh = box
	mi.material_override = _debris_material(OBJECT_MATERIALS.Kind.WOOD)
	parent.add_child(mi)

func _build_rope_visual(parent: Node3D) -> void:
	# Torus coil
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.12
	torus.outer_radius = 0.26
	mi.mesh = torus
	mi.rotation_degrees.x = 90.0
	mi.material_override = _debris_material(OBJECT_MATERIALS.Kind.CLOTH)
	parent.add_child(mi)

func _build_plastic_visual(parent: Node3D) -> void:
	# A floating bottle-like shape (cylinder + neck)
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.12
	cyl.height = 0.38
	body.mesh = cyl
	body.rotation_degrees.z = 80.0
	body.material_override = _debris_material(OBJECT_MATERIALS.Kind.PLASTIC)
	parent.add_child(body)

func _build_barrel_visual(parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.32
	cyl.bottom_radius = 0.32
	cyl.height = 0.85
	mi.mesh = cyl
	mi.material_override = _debris_material(OBJECT_MATERIALS.Kind.WOOD)
	parent.add_child(mi)

func _build_crate_visual(parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.65, 0.65, 0.65)
	mi.mesh = box
	mi.material_override = _debris_material(OBJECT_MATERIALS.Kind.WOOD)
	parent.add_child(mi)

func _build_scrap_visual(parent: Node3D) -> void:
	# Angular sheet metal piece
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.05, 0.4)
	mi.mesh = box
	mi.rotation_degrees = Vector3(12, 25, -8)
	mi.material_override = _debris_material(OBJECT_MATERIALS.Kind.METAL)
	parent.add_child(mi)

func _build_seed_visual(parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.12
	sph.height = 0.28
	mi.mesh = sph
	mi.material_override = _debris_material(OBJECT_MATERIALS.Kind.FOOD)
	parent.add_child(mi)

func _build_thatch_visual(parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.45, 0.08, 0.45)
	mi.mesh = box
	mi.material_override = _debris_material(OBJECT_MATERIALS.Kind.CLOTH)
	parent.add_child(mi)

func _build_potato_visual(parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.12
	sph.height = 0.22
	mi.mesh = sph
	mi.material_override = OBJECT_MATERIALS.wood()
	parent.add_child(mi)

func _build_box_visual(parent: Node3D, size: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = _fade_material
	parent.add_child(mi)

func _physics_process(delta: float) -> void:
	if collected:
		return

	_update_fade(delta)

	# Current-driven motion (unless being pulled by the hook)
	if not is_hooked:
		_apply_ocean_drift(delta)

func _apply_ocean_drift(delta: float) -> void:
	# Compute water height at current position
	var water_y := 0.0
	if ocean != null:
		water_y = ocean.get_height(global_position)

	# Target Y: water level + item's freeboard offset
	var target_y := water_y + freeboard

	# Smooth vertical buoyancy movement
	var py := global_position.y
	var diff := target_y - py
	var vy := clampf(diff * buoyancy, -max_vertical_speed, max_vertical_speed)

	# Slight lateral sine-wave wandering so debris streams don't look rigid
	var time_val := Time.get_ticks_msec() * 0.001 + _wander_seed
	var perpendicular := Vector3(-current_direction.z, 0, current_direction.x)
	var wander := perpendicular * (sin(time_val * 0.8) * _side_drift)

	var move_dir := (current_direction * current_speed * _speed_variation) + wander
	global_position += Vector3(move_dir.x, vy, move_dir.z) * delta
	global_position.y = lerpf(global_position.y, target_y, delta * BUOY_DAMPING)

	# Gentle random yaw rotation as it floats
	rotate_y(_rot_speed * delta * 0.3)

func set_pickup_amount(val: int) -> void:
	amount = maxi(1, val)

func start_despawn_fade() -> void:
	if _is_fading_out or collected:
		return
	_is_fading_out = true
	_fade_timer = 0.0

func start_fade_out() -> void:
	start_despawn_fade()

func is_fade_done() -> bool:
	return _is_fading_out and _fade_timer >= _fade_duration

func _update_fade(delta: float) -> void:
	if _is_fading_in:
		_fade_timer += delta
		var alpha := clampf(_fade_timer / _fade_duration, 0.0, 1.0)
		_set_visual_alpha(alpha)
		if _fade_timer >= _fade_duration:
			_is_fading_in = false

	elif _is_fading_out:
		_fade_timer += delta
		var alpha := clampf(1.0 - (_fade_timer / _fade_duration), 0.0, 1.0)
		_set_visual_alpha(alpha)
		if _fade_timer >= _fade_duration:
			queue_free()

func _set_visual_alpha(alpha: float) -> void:
	if _fade_material != null:
		_fade_material.albedo_color.a = alpha
	for geom in _visual_geometry:
		if geom != null and is_instance_valid(geom):
			geom.transparency = clampf(1.0 - alpha, 0.0, 1.0)
