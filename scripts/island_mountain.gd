extends Node3D
## Original smooth coastal ridge GLB, one shared material and one static collider.

@export_range(3.0, 9.0, 0.1) var base_radius := 4.5
@export_range(4.0, 12.0, 0.1) var peak_height := 7.2
@export_range(16, 64, 1) var radial_segments := 32
@export_range(6, 20, 1) var height_rings := 11
@export var random_seed := 77531

const MOUNTAIN_SHADER: Shader = preload("res://shaders/island_mountain.gdshader")
const RIDGE: PackedScene = preload("res://models/coastal_ridge.glb")
static var _rock_material: ShaderMaterial
static var _ridge_mesh: Mesh
static var _scaled_meshes: Dictionary = {}
static var _shapes: Dictionary = {}
static var _pine_mesh: ArrayMesh
## The rock headlands rise as steep cliffs (owner's reference: tall rocky islands
## topped with pines). Only height grows, so beaches, plants and pickups keep
## their places.
const CLIFF_HEIGHT := 1.3
const PINES_PER_HEADLAND := [34, 18, 18]


func _ready() -> void:
	add_to_group("island_visual_detail")
	if _ridge_mesh == null:
		var model := RIDGE.instantiate()
		_ridge_mesh = (model.find_child("CraggyRockMesh", true, false) as MeshInstance3D).mesh
		model.free()
	var body := StaticBody3D.new()
	body.name = "MountainCollision"
	body.add_to_group("island_ground")
	add_child(body)
	# Three solid, cached headlands retain the existing beach and resource IDs.
	var size := _ridge_mesh.get_aabb().size
	var dimensions := Vector3(base_radius * 2.0 / size.x, peak_height * CLIFF_HEIGHT / size.y, base_radius * 1.65 / size.z)
	for index in range(3):
		var scale_factor: float = [1.0, 0.64, 0.72][index]
		var scale_value := dimensions * scale_factor
		var key := str(scale_value)
		if not _scaled_meshes.has(key):
			var arrays := _ridge_mesh.surface_get_arrays(0).duplicate(true)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for vertex in range(vertices.size()):
				vertices[vertex] *= scale_value
				normals[vertex] = (normals[vertex] / scale_value).normalized()
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			var scaled := ArrayMesh.new()
			scaled.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			_scaled_meshes[key] = scaled
			_shapes[key] = scaled.create_trimesh_shape()
		var visual := MeshInstance3D.new()
		visual.name = "CraggyRockMesh" if index == 0 else "RockHeadland%d" % index
		visual.mesh = _scaled_meshes[key]
		visual.material_override = rock_material()
		visual.position = [Vector3.ZERO, Vector3(-base_radius * 1.1, -0.4, 1.3), Vector3(base_radius * 1.2, -0.65, 2.0)][index]
		visual.rotation.y = [0.0, -0.7, 0.55][index]
		visual.visibility_range_end = 900
		visual.add_to_group("no_collision")
		add_child(visual)
		var collision := CollisionShape3D.new()
		collision.shape = _shapes[key]
		collision.transform = visual.transform
		body.add_child(collision)
		_add_pines(visual, int(PINES_PER_HEADLAND[index]), random_seed + index * 101)

## Small pines on the ledges and tops of a headland, one MultiMesh per headland.
func _add_pines(rock: MeshInstance3D, count: int, seed_value: int) -> void:
	var arrays := rock.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if indices.is_empty():
		for index in vertices.size(): indices.append(index)
	var top := rock.mesh.get_aabb().end.y
	var candidates: Array[int] = []
	for triangle in range(0, indices.size() - 2, 3):
		var a := vertices[indices[triangle]]
		var b := vertices[indices[triangle + 1]]
		var c := vertices[indices[triangle + 2]]
		var normal := (b - a).cross(c - a)
		if normal.length_squared() < 0.0001: continue
		normal = normal.normalized()
		if absf(normal.y) < 0.32: continue
		if (a.y + b.y + c.y) / 3.0 < top * 0.18: continue
		candidates.append(triangle)
	if candidates.is_empty(): return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var transforms: Array[Transform3D] = []
	for unused in count:
		var triangle := candidates[rng.randi_range(0, candidates.size() - 1)]
		var u := rng.randf()
		var v := rng.randf()
		if u + v > 1.0: u = 1.0 - u; v = 1.0 - v
		var a := vertices[indices[triangle]]
		var point := a + (vertices[indices[triangle + 1]] - a) * u + (vertices[indices[triangle + 2]] - a) * v
		var at := rock.transform * point
		var size := rng.randf_range(0.6, 1.15)
		transforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.9, 1.25), size)), at + Vector3.DOWN * 0.12))
	var batch := MultiMeshInstance3D.new()
	batch.name = rock.name + "Pines"
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = pine_mesh()
	batch.multimesh.instance_count = transforms.size()
	for index in transforms.size(): batch.multimesh.set_instance_transform(index, transforms[index])
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.visibility_range_end = 900
	batch.add_to_group("no_collision")
	add_child(batch)

## A low-poly pine: short trunk and three stacked needle cones, vertex coloured.
static func pine_mesh() -> ArrayMesh:
	if _pine_mesh != null: return _pine_mesh
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 7
	var trunk := Color(0.20, 0.13, 0.08)
	for side in sides:
		var a0 := TAU * float(side) / sides
		var a1 := TAU * float(side + 1) / sides
		var p0 := Vector3(cos(a0), 0, sin(a0)) * 0.09
		var p1 := Vector3(cos(a1), 0, sin(a1)) * 0.09
		var normal := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		for vertex in [p0, p0 + Vector3.UP * 0.9, p1, p1, p0 + Vector3.UP * 0.9, p1 + Vector3.UP * 0.9]:
			surface.set_color(trunk); surface.set_normal(normal); surface.add_vertex(vertex)
	var tiers := [[0.45, 1.55, 0.85], [1.05, 2.25, 0.66], [1.65, 2.95, 0.44]]
	for tier_index in tiers.size():
		var tier: Array = tiers[tier_index]
		var base_y: float = tier[0]
		var tip := Vector3(0, float(tier[1]), 0)
		var radius: float = tier[2]
		var shade := 0.78 + 0.11 * float(tier_index)
		for side in sides:
			var a0 := TAU * float(side) / sides
			var a1 := TAU * float(side + 1) / sides
			var p0 := Vector3(cos(a0) * radius, base_y, sin(a0) * radius)
			var p1 := Vector3(cos(a1) * radius, base_y, sin(a1) * radius)
			var normal := (p1 - p0).cross(tip - p0).normalized() * -1.0
			if normal.y < 0.0: normal = -normal
			var needle := Color(0.085, 0.16, 0.075) * shade
			surface.set_color(needle * 0.8); surface.set_normal(normal); surface.add_vertex(p0)
			surface.set_color(needle * 1.15); surface.set_normal(Vector3.UP); surface.add_vertex(tip)
			surface.set_color(needle * 0.8); surface.set_normal(normal); surface.add_vertex(p1)
			# Underside of the skirt so the tier reads solid from below.
			surface.set_color(needle * 0.45); surface.set_normal(Vector3.DOWN); surface.add_vertex(p0)
			surface.set_color(needle * 0.45); surface.set_normal(Vector3.DOWN); surface.add_vertex(p1)
			surface.set_color(needle * 0.45); surface.set_normal(Vector3.DOWN); surface.add_vertex(Vector3(0, base_y + 0.15, 0))
	_pine_mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pine_mesh.surface_set_material(0, material)
	return _pine_mesh

static func rock_material() -> ShaderMaterial:
	if _rock_material == null:
		_rock_material = ShaderMaterial.new()
		_rock_material.shader = MOUNTAIN_SHADER
		_rock_material.set_shader_parameter("rock_albedo", preload("res://textures/island/rock_diff.jpg"))
		_rock_material.set_shader_parameter("rock_normal", preload("res://textures/island/rock_nor_gl.jpg"))
		_rock_material.set_shader_parameter("rock_arm", preload("res://textures/island/rock_arm.jpg"))
	return _rock_material


func _build_mountain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var angle_offsets: PackedFloat32Array = PackedFloat32Array()
	for i in range(radial_segments):
		angle_offsets.append(rng.randf_range(-0.12, 0.12))

	var rings: Array[PackedVector3Array] = []
	for ring in range(height_rings + 1):
		var t := float(ring) / float(height_rings)
		var ring_points := PackedVector3Array()
		var taper := pow(maxf(0.0, 1.0 - t), 0.86)
		for i in range(radial_segments):
			var a := TAU * float(i) / float(radial_segments) + angle_offsets[i]
			var ridge_a := sin(a * 5.0 + 0.8) * 0.11 + sin(a * 9.0 - 1.4) * 0.055
			var broken_ridge := sin(a * 13.0 + t * 8.0) * 0.035
			var radius := base_radius * maxf(0.015, taper * (1.0 + ridge_a + broken_ridge))
			var vertical_crag := sin(a * 4.0 + 1.1) * 0.12 + sin(a * 11.0 + t * 4.0) * 0.055
			var y := peak_height * t + vertical_crag * (1.0 - t * 0.45)
			ring_points.append(Vector3(cos(a) * radius, y, sin(a) * radius))
		rings.append(ring_points)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(height_rings):
		for segment in range(radial_segments):
			var next := (segment + 1) % radial_segments
			var a := rings[ring][segment]
			var b := rings[ring][next]
			var c := rings[ring + 1][segment]
			var d := rings[ring + 1][next]
			_add_rock_triangle(surface, a, c, b)
			_add_rock_triangle(surface, b, c, d)
	# Cap the peak and the buried foot for a closed trimesh collider.
	var summit := Vector3(0.0, peak_height + 0.12, 0.0)
	for segment in range(radial_segments):
		var next := (segment + 1) % radial_segments
		_add_rock_triangle(surface, rings[height_rings][segment], summit, rings[height_rings][next])
		_add_rock_triangle(surface, Vector3.ZERO, rings[0][segment], rings[0][next])

	var mesh := surface.commit()
	if mesh == null:
		return
	var material := ShaderMaterial.new()
	material.shader = MOUNTAIN_SHADER
	var visual := MeshInstance3D.new()
	visual.name = "CraggyRockMesh"
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	visual.add_to_group("no_collision") # this script owns its single collider
	add_child(visual)

	var body := StaticBody3D.new()
	body.name = "MountainCollision"
	body.collision_layer = 1
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.name = "MountainTrimesh"
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)
	print("[IslandMountain] generated %d-facet island peak" % (radial_segments * height_rings * 2))


func _add_rock_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var face_normal := (b - a).cross(c - a).normalized()
	if face_normal.length_squared() < 0.01:
		return
	var center_y := (a.y + b.y + c.y) / 3.0
	var elevation := clampf(center_y / peak_height, 0.0, 1.0)
	var slope := 1.0 - clampf(face_normal.y, 0.0, 1.0)
	var low_rock := Color(0.34, 0.245, 0.16)
	var mid_rock := Color(0.40, 0.39, 0.36)
	var high_rock := Color(0.62, 0.55, 0.43)
	var color := low_rock.lerp(mid_rock, smoothstep(0.08, 0.63, elevation))
	color = color.lerp(high_rock, smoothstep(0.66, 0.98, elevation) * 0.78)
	color = color.lerp(Color(0.26, 0.29, 0.29), clampf(slope * 0.20, 0.0, 0.18))
	var variation := 0.94 + absf(sin((a.x + b.z + c.y) * 21.37)) * 0.10
	color *= variation
	surface.set_color(color)
	surface.set_normal(face_normal)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.set_normal(face_normal)
	surface.add_vertex(b)
	surface.set_color(color)
	surface.set_normal(face_normal)
	surface.add_vertex(c)
