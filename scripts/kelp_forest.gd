extends Node3D
## Groves of tall giant kelp rising from the seabed toward the light, around each
## dive site and near the start raft. One MultiMesh per grove; strands are 60 to
## 90 percent of the water depth tall. The Low graphics profile draws half.

const SHADER := preload("res://shaders/kelp_forest.gdshader")
const TERRAIN := preload("res://scripts/underwater_terrain.gd")
const SEGMENTS := 18
static var _mesh: ArrayMesh

var material: ShaderMaterial
var groves: Array[MultiMeshInstance3D] = []

## Grove centres (x, z), strand counts and spread radius in metres.
const GROVES := [
	{"at": Vector2(140, 80), "count": 70, "radius": 32.0},
	{"at": Vector2(-100, -180), "count": 55, "radius": 28.0},
	{"at": Vector2(-650, -480), "count": 55, "radius": 30.0},
	{"at": Vector2(30, -40), "count": 40, "radius": 22.0},
]

func _ready() -> void:
	material = ShaderMaterial.new()
	material.shader = SHADER
	for grove in GROVES:
		groves.append(_grove(grove.at, int(grove.count), float(grove.radius)))

func _grove(centre: Vector2, count: int, radius: float) -> MultiMeshInstance3D:
	var batch := MultiMeshInstance3D.new()
	batch.name = "KelpGrove%d_%d" % [int(centre.x), int(centre.y)]
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = strand_mesh()
	batch.multimesh.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = int(centre.x * 31 + centre.y * 17) + 9091
	for index in count:
		# Clumped: strands gather around a few holdfast patches.
		var patch := Vector2(rng.randf_range(-radius, radius), rng.randf_range(-radius, radius)) * 0.8
		var at := centre + patch + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		var floor_y := TERRAIN.surface_height(at)
		var depth := maxf(4.0, -floor_y - 1.2)
		var height := depth * rng.randf_range(0.6, 0.9)
		var width := rng.randf_range(0.8, 1.2)
		var shape := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(width, height, width))
		batch.multimesh.set_instance_transform(index, Transform3D(shape, Vector3(at.x, floor_y - 0.1, at.y)))
	batch.multimesh.custom_aabb = AABB(Vector3(centre.x - radius - 10, -70, centre.y - radius - 10), Vector3(radius * 2 + 20, 70, radius * 2 + 20))
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.visibility_range_end = 130.0
	batch.visibility_range_end_margin = 10.0
	if GameSettings.profile_index() == 1:
		batch.multimesh.visible_instance_count = int(count / 2.0)
	add_child(batch)
	return batch

## A unit-height strand: two crossed ribbons, 0.84 m wide, UV.y along the strand.
static func strand_mesh() -> ArrayMesh:
	if _mesh != null: return _mesh
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ribbon in 2:
		var across := Vector3(1, 0, 0) if ribbon == 0 else Vector3(0, 0, 1)
		var normal := Vector3(0, 0, 1) if ribbon == 0 else Vector3(1, 0, 0)
		for segment in SEGMENTS:
			var t0 := float(segment) / SEGMENTS
			var t1 := float(segment + 1) / SEGMENTS
			# A slight S-bend so the strand is not ruler straight.
			var bend0 := Vector3(sin(t0 * 3.0) * 0.04, t0, 0)
			var bend1 := Vector3(sin(t1 * 3.0) * 0.04, t1, 0)
			var half := 0.42
			var quad := [bend0 - across * half, bend0 + across * half, bend1 + across * half, bend1 - across * half]
			var uv := [Vector2(0, t0), Vector2(1, t0), Vector2(1, t1), Vector2(0, t1)]
			for corner in [0, 1, 2, 0, 2, 3]:
				surface.set_normal(normal)
				surface.set_uv(uv[corner])
				surface.add_vertex(quad[corner])
	_mesh = surface.commit()
	return _mesh

func set_daylight(value: float) -> void:
	material.set_shader_parameter("daylight", value)
