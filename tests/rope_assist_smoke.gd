extends SceneTree
## Aim assist: drifting salvage at several distances and angles is caught when
## the crosshair is near it, and casting works from dry ground too.
var checks := 0
var failures := 0

class Drifter extends RigidBody3D:
	var is_hooked := false
	var collected := false
	var item_name := "Wood"
	var amount := 1
	var freeboard := 0.1

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if condition: print("PASS: " + description)
	else:
		failures += 1
		push_error("FAIL: " + description)

func _run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	root.get_node("Inventory").call("new_game_reset", true)
	root.get_node("Stats").set("enabled", false)
	root.get_node("GameSettings").set("third_person", false)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var stream := current_scene.get_node("DebrisSpawner")
	stream.set("prewarm_count", 0)
	stream.set_process(false)
	for frame in 20: await process_frame
	var player := get_first_node_in_group("player") as CharacterBody3D
	player.set_process(false)
	player.set_physics_process(false)
	var rope := player.get_node("RopeSystem")
	rope.set_physics_process(false)
	get_first_node_in_group("raft").set_physics_process(false)     # the frozen player cannot ride it
	for debris in get_nodes_in_group("debris"): debris.remove_from_group("debris")
	var camera := player.camera as Camera3D
	var ocean := get_first_node_in_group("ocean")
	player.call("equip_rope_gun")
	check(rope.call("can_cast"), "The launcher works from the raft deck")
	var deck := player.global_position
	var eye := deck + Vector3.UP * 3.0
	var shots := 0
	var caught := 0
	var missed: Array[String] = []
	for distance in [6.0, 12.0, 20.0, 32.0, 48.0]:
		for bearing in [-60.0, -20.0, 25.0, 70.0]:
			for offset in [Vector2(0, 0), Vector2(2.6, 0), Vector2(-1.8, 1.8)]:
				rope.call("_force_cancel")
				var item := Drifter.new()
				item.gravity_scale = 0.0
				item.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
				item.collision_layer = 0
				item.collision_mask = 0
				current_scene.add_child(item)
				item.add_to_group("debris")
				var at := eye + Vector3(0, 0, -distance).rotated(Vector3.UP, deg_to_rad(bearing))
				at.y = float(ocean.call("get_height", at)) + 0.1
				item.global_position = at
				item.linear_velocity = Vector3(0.45, 0, 0.3).rotated(Vector3.UP, deg_to_rad(bearing * 2.0))
				await physics_frame
				camera.global_position = eye
				camera.look_at(item.global_position)
				camera.rotate_object_local(Vector3.UP, deg_to_rad(offset.x))
				camera.rotate_object_local(Vector3.RIGHT, deg_to_rad(offset.y))
				rope.set("_charge_distance", 20.0)
				rope.call("_throw_hook")
				for frame in 240:
					if int(rope.get("_state")) != 1: break
					await physics_frame
					rope.call("_handle_throwing", 1.0 / 60.0)
				shots += 1
				if item.is_hooked: caught += 1
				else: missed.append("%d m %d deg %s" % [distance, bearing, offset])
				rope.call("_force_cancel")
				item.queue_free()
				await process_frame
	check(caught >= ceili(shots * 0.95), "Drifting salvage caught %d of %d (missed %s)" % [caught, shots, missed])
	# Nothing near the crosshair: the hook goes exactly where it points.
	camera.global_position = eye
	camera.global_rotation = Vector3(deg_to_rad(-14), 0.6, 0)
	var aim: Vector3 = rope.call("_get_aim_point")
	rope.set("_charge_distance", 20.0)
	rope.call("_throw_hook")
	check(rope.get("_flight_target") == null and (rope.get("_throw_end") as Vector3).distance_to(aim) < 0.05, "An empty cast lands on the crosshair point")
	rope.call("_force_cancel")
	# A wide miss is not pulled onto a far-off item.
	var far := Drifter.new()
	far.gravity_scale = 0.0
	current_scene.add_child(far)
	far.add_to_group("debris")
	far.global_position = eye + Vector3(8, -2, -8)
	camera.global_rotation = Vector3(deg_to_rad(-14), 0, 0)
	check(rope.call("find_target") == null, "An item far from the crosshair is not marked")
	far.queue_free()
	# Dry ground that is not the raft.
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 0.4, 6)
	shape.shape = box
	ground.add_child(shape)
	current_scene.add_child(ground)
	ground.global_position = Vector3(80, 1.0, 80)
	player.global_position = Vector3(80, 2.2, 80)
	await physics_frame
	await physics_frame
	check(rope.call("can_cast") and not rope.call("can_cast_from_raft"), "The launcher also works from the shore")
	player.set("is_swimming", true)
	check(not rope.call("can_cast"), "A swimmer cannot cast")
	print("ROPE ASSIST SMOKE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
