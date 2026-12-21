extends SceneTree
## Distant misty mountain ranges ring the horizon, follow the camera, stay
## cheap, hide underwater, and the open sea uses the slate-teal palette.
var checks := 0
var failures := 0
func _initialize() -> void:call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value:print("PASS: "+message)
	else:failures += 1;push_error("FAIL: "+message)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete:break
	var ocean := get_first_node_in_group("ocean")
	var ranges := ocean.get_node_or_null("HorizonRanges") as Node3D
	check(ranges != null, "horizon mountain ranges are created with the ocean")
	if ranges == null:
		print("HORIZON RANGES: %d checks, %d failures" % [checks, failures]);quit(1);return
	var meshes := ranges.find_children("*", "MeshInstance3D", true, false)
	check(meshes.size() == 3, "three layers of ranges")
	var triangles := 0
	var radii: Array[float] = []
	for node in meshes:
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		triangles += mesh.surface_get_array_index_len(0) / 3
		var vertex: Vector3 = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][0]
		radii.append(Vector2(vertex.x, vertex.z).length())
	check(triangles <= 3000, "ranges stay light (%d triangles)" % triangles)
	check(radii.min() >= 1400.0 and radii.max() <= 3200.0, "ranges sit between 1.4 and 3.2 km, inside the camera's 4 km view")
	var peak := 0.0
	var open_gaps := 0
	var ring := (meshes[0] as MeshInstance3D).mesh as ArrayMesh
	var vertices: PackedVector3Array = ring.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for index in range(1, vertices.size(), 2):
		peak = maxf(peak, vertices[index].y)
		if vertices[index].y < 5.0: open_gaps += 1
	check(peak > 80.0, "nearest ranges rise well above the sea (%.0f m)" % peak)
	check(open_gaps > 10, "some directions keep an open sea horizon")
	var camera := get_root().get_viewport().get_camera_3d()
	await process_frame
	check(Vector2(ranges.global_position.x - camera.global_position.x, ranges.global_position.z - camera.global_position.z).length() < 0.5, "ranges follow the camera so they are never reached")
	var material := (meshes[0] as MeshInstance3D).material_override as ShaderMaterial
	check(material != null and material.shader.resource_path.ends_with("horizon_ranges.gdshader"), "ranges use the haze shader")
	var day: Color = ocean.get("day_color")
	check(day.b < 0.25 and day.g < 0.16 and day.b > day.r, "open sea uses the darker slate-teal palette")
	print("HORIZON RANGES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
