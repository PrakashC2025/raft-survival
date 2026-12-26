extends Node3D
## Owner plant kit and shared original rocks. Terrain rays run in bounded batches.
const WILD_PLANTS := preload("res://scripts/island_wild_plants.gd")
const ROCK_VISUAL := preload("res://scripts/island_mountain.gd")
static var _boulder_mesh: ArrayMesh
var landscape_ready := false

func _ready() -> void:
	call_deferred("_prepare")

func _prepare() -> void:
	var island := get_parent() as Node3D
	var setup := island.get_node_or_null("IslandSetup")
	if setup == null: setup = island.get_node_or_null("../IslandSetup")
	for frame in range(900):
		if setup != null and setup.get("setup_complete") == true: break
		await get_tree().physics_frame
		if not is_inside_tree(): return
	var radius := 33.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(island.get("pickup_seed"))
	var stones: Array[Transform3D] = []
	var shore_rocks: StaticBody3D = preload("res://scripts/shore_rocks.gd").new()
	shore_rocks.name = "ShoreRockCollision"
	shore_rocks.add_to_group("island_ground")
	add_child(shore_rocks)
	for point in [Vector2(-0.82,0.28), Vector2(-0.74,0.48), Vector2(-0.64,0.59),
			Vector2(0.80,0.24), Vector2(0.75,0.47), Vector2(0.65,0.62), Vector2(-0.58,-0.68), Vector2(0.62,-0.66)]:
		var hit := _ground(island.to_global(Vector3(point.x * radius, 0, point.y * radius)))
		if hit.is_empty(): continue
		var position_value := Vector3(hit.position)
		if position_value.y < -1.0: continue
		var scale_value := rng.randf_range(0.75, 1.65)
		# Seated on the lowest ground under it, so no gap shows on the slope.
		for side in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			var under := _ground(Vector3(hit.position)+Vector3(side.x,0,side.y)*scale_value*.8)
			if not under.is_empty(): position_value.y = minf(position_value.y,Vector3(under.position).y)
		position_value.y += 0.30 * scale_value
		var local_position := to_local(position_value)
		stones.append(Transform3D(Basis(Vector3.UP,rng.randf() * TAU).scaled(Vector3.ONE * scale_value),local_position))
		var collider := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = 0.70 * scale_value
		shape.height = 1.40 * scale_value
		collider.shape = shape
		collider.position = local_position
		shore_rocks.add_rock(collider,scale_value)
	var rock: Material = preload("res://scripts/island_character.gd").coral_material() if island.name == "ReefIsle" else ROCK_VISUAL.rock_material()
	_add_batch("ShoreBoulders", preload("res://scripts/sculpted_rocks.gd").boulder(int(island.get("pickup_seed"))), rock, stones, false)
	shore_rocks.batch = get_node_or_null("ShoreBoulders")
	await get_tree().physics_frame
	if not is_inside_tree(): return
	var wild := WILD_PLANTS.new()
	wild.name = "WildPlants"
	add_child(wild)
	await wild.prepare()
	if is_inside_tree(): landscape_ready = true

func _ground(position_value: Vector3) -> Dictionary:
	var from := Vector3(position_value.x, 26.0, position_value.z)
	return get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, Vector3(from.x,-28,from.z), 1))

## A pit has opened here: what grew on that ground is gone with it.
func clear_plants(at: Vector3, reach: float) -> int:
	var taken := 0
	if global_position.distance_to(at)>70.0: return 0
	for batch in get_children():
		if not batch.has_meta("spots"): continue
		var here: Vector3 = (batch as Node3D).to_local(at);var spots: PackedVector3Array = batch.get_meta("spots")
		for index in spots.size():
			if Vector2(spots[index].x-here.x,spots[index].z-here.z).length_squared()<reach*reach: taken += 1;(batch as MultiMeshInstance3D).multimesh.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ZERO),spots[index]))
	return taken

func _add_batch(label: String, mesh_value: Mesh, material_value: Material, transforms: Array[Transform3D], foliage: bool) -> void:
	if transforms.is_empty(): return
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = mesh_value
	batch.multimesh.instance_count = transforms.size()
	for index in range(transforms.size()): batch.multimesh.set_instance_transform(index, transforms[index])
	batch.material_override = material_value
	batch.visibility_range_end = 110.0 if foliage else 220.0
	batch.visibility_range_end_margin = 12.0
	batch.extra_cull_margin = 0.2
	if not foliage: batch.add_to_group("ground_stones");batch.set_meta("stones",transforms)
	if foliage:
		batch.add_to_group("island_landscape_foliage");batch.set_meta("spots",PackedVector3Array(transforms.map(func(one: Transform3D) -> Vector3: return one.origin)))
		if not is_in_group("low_plants"): add_to_group("low_plants")
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if label.ends_with("1") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(batch)
	var performance := get_tree().get_first_node_in_group("mobile_performance")
	if performance != null: performance.call("refresh_foliage")

static func _rock_mesh() -> ArrayMesh:
	if _boulder_mesh != null: return _boulder_mesh
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 20
	sphere.rings = 12
	var arrays := sphere.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for index in range(vertices.size()):
		var p := vertices[index]
		var wear := 1.0 + sin(p.x * 7.0 + p.z * 4.0) * 0.08 + sin(p.y * 9.0 - p.x * 3.0) * 0.05
		vertices[index] = p * Vector3(1.0,0.72,0.86) * wear
		normals[index] = (normals[index] / Vector3(1.0,0.72,0.86)).normalized()
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	_boulder_mesh = ArrayMesh.new()
	_boulder_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _boulder_mesh
