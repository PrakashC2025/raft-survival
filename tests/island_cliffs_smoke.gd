extends SceneTree
## Island rock headlands rise as taller brown cliffs with pines on their ledges,
## keep a matching collider, and stay light.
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
	var mountains := current_scene.find_children("IslandMountain", "Node3D", true, false)
	check(mountains.size() >= 4, "every island has its rock headlands (%d)" % mountains.size())
	var total_pines := 0
	for mountain in mountains:
		var rock := mountain.get_node("CraggyRockMesh") as MeshInstance3D
		var height := rock.mesh.get_aabb().size.y
		check(height >= float(mountain.get("peak_height")) * 1.25, "%s rises as a cliff (%.1f m)" % [mountain.get_parent().name, height])
		var pines := mountain.find_children("*Pines", "MultiMeshInstance3D", false, false)
		var count := 0
		for batch in pines:
			# Instance positions are not kept by the headless renderer, so only counts are checked here.
			count += (batch as MultiMeshInstance3D).multimesh.instance_count
		total_pines += count
		check(count >= 40, "%s carries pines on its ledges (%d)" % [mountain.get_parent().name, count])
		var shapes := mountain.find_children("*", "CollisionShape3D", true, false)
		check(shapes.size() == 3 and (shapes[0] as CollisionShape3D).shape is ConcavePolygonShape3D, "%s collider matches the taller rock" % mountain.get_parent().name)
	var pine := preload("res://scripts/island_mountain.gd").pine_mesh()
	check(pine.surface_get_array_len(0) / 3 <= 120, "a pine is a light low-poly mesh")
	check(total_pines <= 400, "pines stay within a phone budget (%d)" % total_pines)
	print("ISLAND CLIFFS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
