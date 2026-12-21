extends Node3D
## Rings of distant mountain ranges around the sea horizon, following the camera
## so they are never reached. Three layers at 1.5, 2.1 and 2.8 km; nearer layers
## are darker and sharper, farther ones fade into haze. Gaps between ranges keep
## open sea horizon in some directions. About 2,200 triangles in total.

const LAYERS := [
	{"radius": 1500.0, "height": 230.0, "haze": 0.42, "seed": 11, "cover": 0.05},
	{"radius": 2100.0, "height": 360.0, "haze": 0.62, "seed": 23, "cover": 0.0},
	{"radius": 2800.0, "height": 520.0, "haze": 0.78, "seed": 37, "cover": -0.05},
]
const SEGMENTS := 360
const SHADER := preload("res://shaders/horizon_ranges.gdshader")

var materials: Array[ShaderMaterial] = []
var _ocean: Node = null
var _tick := 0.0

func _ready() -> void:
	top_level = true
	for layer in LAYERS:
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = "Range%d" % int(layer.radius)
		mesh_instance.mesh = build_ring(float(layer.radius), float(layer.height), int(layer.seed), float(layer.cover))
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("layer_haze", float(layer.haze))
		mesh_instance.material_override = material
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mesh_instance.extra_cull_margin = 400.0
		add_child(mesh_instance)
		materials.append(material)

## One closed ring: a strip of quads whose top edge traces the range profile.
static func build_ring(radius: float, peak: float, seed_value: int, cover: float) -> ArrayMesh:
	var shape := FastNoiseLite.new()
	shape.seed = seed_value
	shape.noise_type = FastNoiseLite.TYPE_SIMPLEX
	shape.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	shape.fractal_octaves = 5
	shape.frequency = 0.0013
	var groups := FastNoiseLite.new()
	groups.seed = seed_value * 7 + 3
	groups.frequency = 0.00045
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	var circumference := TAU * radius
	for index in SEGMENTS + 1:
		var angle := TAU * float(index) / float(SEGMENTS)
		var along := circumference * float(index % SEGMENTS) / float(SEGMENTS)
		var ridge := clampf(shape.get_noise_1d(along) * 0.5 + 0.55, 0.0, 1.0)
		# Ranges come in groups with open horizon between them.
		var mass := smoothstep(-0.05, 0.35, groups.get_noise_1d(along) + cover)
		var height := peak * mass * (0.18 + 0.82 * pow(ridge, 1.6))
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		vertices.append(direction * radius + Vector3.DOWN * 40.0)
		vertices.append(direction * radius + Vector3.UP * height)
		var u := float(index) / float(SEGMENTS)
		uvs.append(Vector2(u, 0.0)); uvs.append(Vector2(u, 1.0))
		uv2s.append(Vector2(0.0, 0.0)); uv2s.append(Vector2(0.0, 1.0))
		if index < SEGMENTS:
			var base := index * 2
			indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 1, base + 3, base + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		global_position = Vector3(camera.global_position.x, 0.0, camera.global_position.z)
	_tick += delta
	if _tick < 0.5: return
	_tick = 0.0
	if _ocean == null or not is_instance_valid(_ocean):
		_ocean = get_tree().get_first_node_in_group("ocean")
	if _ocean == null: return
	visible = not bool(_ocean.call("is_camera_underwater")) if _ocean.has_method("is_camera_underwater") else true
	var source := _ocean.get("_mat") as ShaderMaterial
	if source == null: return
	for material in materials:
		material.set_shader_parameter("haze_color", source.get_shader_parameter("water_haze_color"))
		material.set_shader_parameter("sun_color", source.get_shader_parameter("sun_glint_color"))
		for key in ["night_factor", "twilight_factor", "storm_amount", "sun_dir"]:
			material.set_shader_parameter(key, source.get_shader_parameter(key))
