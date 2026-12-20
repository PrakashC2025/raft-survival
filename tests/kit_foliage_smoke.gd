extends SceneTree
## Island broadleaf trees, shrubs and grass from the low-poly plant kit use the
## wind leaf shader instead of the imported cut-out material (which drew black).
var checks := 0
var failures := 0
func _initialize() -> void:call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value:print("PASS: "+message)
	else:failures += 1;push_error("FAIL: "+message)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	await process_frame
	var wild: GDScript = load("res://scripts/island_wild_plants.gd")
	wild.call("_prepare_meshes")
	var shader := preload("res://shaders/kit_foliage.gdshader")
	var leaf_surfaces := 0
	var scissor_left := 0
	var bark_kept := 0
	for mesh_value in wild.get("meshes"):
		if not mesh_value is Mesh: continue
		var mesh_res: Mesh = mesh_value
		for surface in mesh_res.get_surface_count():
			var material: Material = mesh_res.surface_get_material(surface)
			if material is ShaderMaterial and (material as ShaderMaterial).shader == shader:
				leaf_surfaces += 1
				check((material as ShaderMaterial).get_shader_parameter("albedo_texture") is Texture2D, "leaf shader keeps the kit's leaf texture")
			elif material is BaseMaterial3D:
				if (material as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR: scissor_left += 1
				else: bark_kept += 1
	check(leaf_surfaces >= 6, "kit leaf surfaces use the wind leaf shader (%d)" % leaf_surfaces)
	check(scissor_left == 0, "no cut-out leaf material is left on the kit")
	check(bark_kept >= 2, "tree bark keeps its own textured material")
	var source := (preload("res://models/island_lowpoly_plants.glb") as PackedScene).instantiate()
	var original := (source.find_child("CanopyA", true, false) as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
	check(original != null and original.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "the imported model itself is left unchanged")
	source.free()
	print("KIT FOLIAGE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
