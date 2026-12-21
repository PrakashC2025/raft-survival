extends SceneTree
## Tall kelp groves rise from the seabed toward the light around each dive site,
## reef rock is craggy, and the Low profile draws half the strands.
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
	var forest: Node = null
	for unused in 4000:
		await process_frame
		forest = current_scene.find_child("KelpForest", true, false)
		if forest != null: break
	check(forest != null, "the underwater world grows a kelp forest")
	if forest == null:
		print("KELP FOREST: %d checks, %d failures" % [checks, failures]);quit(1);return
	var groves: Array = forest.get("groves")
	check(groves.size() == 4, "groves at the three dive sites and near the start raft")
	var strands := 0
	for grove in groves:
		strands += (grove as MultiMeshInstance3D).multimesh.instance_count
		check((grove as MultiMeshInstance3D).visibility_range_end <= 140.0, "grove fades out beyond its view range")
	check(strands >= 180 and strands <= 260, "about 220 strands in all (%d)" % strands)
	var strand: ArrayMesh = (load("res://scripts/kelp_forest.gd") as GDScript).call("strand_mesh")
	check(strand.get_aabb().size.y > 0.99 and strand.get_aabb().size.y < 1.01, "strand mesh is unit height, scaled to the water depth")
	check(strand.surface_get_array_len(0) / 3 <= 80, "a strand is light (%d triangles)" % (strand.surface_get_array_len(0) / 3))
	var rock: ArrayMesh = (load("res://scripts/underwater_world.gd") as GDScript).call("craggy_rock_mesh")
	var arrays := rock.surface_get_arrays(0)
	var radii: Array[float] = []
	for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]: radii.append(vertex.length())
	check(radii.max() - radii.min() > 0.25, "reef rock is craggy, not a smooth ball (radius %.2f to %.2f)" % [radii.min(), radii.max()])
	var settings := root.get_node("GameSettings")
	settings.set("force_low_memory", true)
	settings.set("quality", 0)
	var low: Node = (load("res://scripts/kelp_forest.gd") as GDScript).new()
	current_scene.add_child(low)
	var low_grove := (low.get("groves") as Array)[0] as MultiMeshInstance3D
	check(low_grove.multimesh.visible_instance_count > 0 and low_grove.multimesh.visible_instance_count <= low_grove.multimesh.instance_count / 2 + 1, "Low profile draws half the strands")
	settings.set("force_low_memory", false)
	low.queue_free()
	print("KELP FOREST: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
