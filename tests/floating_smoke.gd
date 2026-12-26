extends SceneTree
## Everything that floats comes in on the rope gun, and to a swimmer by USE.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("_run")
func check(condition: bool, description: String) -> void:
	checks += 1
	if condition: print("PASS: "+description)
	else: failures += 1;push_error("FAIL: "+description)

func _run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(1280,720)
	var bag := root.get_node("Inventory");bag.call("new_game_reset",true);root.get_node("Stats").set("enabled",false)
	root.get_node("GameSettings").set("third_person",false)
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var stream := current_scene.get_node("DebrisSpawner");stream.set("prewarm_count",0);stream.set_process(false)
	var player := get_first_node_in_group("player") as CharacterBody3D
	for frame in 400:
		await process_frame
		if player.restoration_complete: break
	for frame in 20: await process_frame
	player.set_process(false);player.set_physics_process(false)
	var rope := player.get_node("RopeSystem");rope.set_physics_process(false)
	get_first_node_in_group("raft").set_physics_process(false)
	for thing in get_nodes_in_group("debris"): thing.remove_from_group("debris")
	var ocean := get_first_node_in_group("ocean");var services := player.get_node("SurvivalServices");var salvage := player.get_node("OceanSalvage");var hunt := player.get_node("TreasureHunt")
	player.call("equip_rope_gun")
	var spot := func(way: float,far: float) -> Vector3:
		var at := player.global_position+Vector3(0,0,-far).rotated(Vector3.UP,way);at.y = float(ocean.call("get_height",at));return at
	var makers := {
		"shot fish":func(at: Vector3) -> Node3D: return services.drop_items([{"item":"Fish","count":1}],at,"Fish"),
		"shark":func(at: Vector3) -> Node3D: return services.drop_items([{"item":"Raw Meat","count":3}],at,"Shark"),
		"loot bag":func(at: Vector3) -> Node3D: return services.drop_items([{"item":"Metal","count":5},{"item":"Wire","count":2}],at),
		"dropped thing":func(at: Vector3) -> Node3D:
			var thing: Node3D = load("res://scripts/food_pickup.gd").new();thing.item_name = "Coconut";thing.amount = 2;current_scene.add_child(thing);thing.global_position = at;return thing,
		"cargo":func(at: Vector3) -> Node3D: salvage._create(0,at,0.0);return salvage.cache,
		"bottle":func(at: Vector3) -> Node3D: hunt._create_bottle(at);return hunt.bottle,
		"log":func(at: Vector3) -> Node3D:
			var piece: Node3D = load("res://scripts/tree_log.gd").new();piece.length = 2.0;current_scene.add_child(piece);piece.global_position = at;piece.set("_afloat",true);piece.set_physics_process(true);return piece,
	}
	var camera := player.camera as Camera3D;var eye := camera.global_position
	for far in [9.0,24.0]:
		for name in makers:
			rope.call("_force_cancel")
			if is_instance_valid(salvage.cache): salvage.cache.free();salvage.cache = null
			if is_instance_valid(hunt.bottle): hunt.bottle.free();hunt.bottle = null
			var before := _count(bag);var thing: Node3D = makers[name].call(spot.call(.9,far))
			for frame in 30: await physics_frame
			camera.global_position = eye+Vector3.UP*1.5;camera.look_at(thing.global_position)
			var marked: bool = rope.call("find_target")==thing
			rope.set("_charge_distance",20.0);rope.call("_throw_hook")
			var frames := 0
			while frames<1500 and is_instance_valid(thing) and int(rope.get("_state"))!=0:
				await physics_frame;rope.call("_physics_process",1.0/60.0);frames += 1
			await process_frame
			check(marked and not is_instance_valid(thing) and (name=="bottle" or _count(bag)>before),"Rope gun marks and brings the %s from %d m"%[name,far])
			if is_instance_valid(thing): print("  state ",rope.get("_state")," marked ",marked," at ",thing.global_position," frames ",frames);thing.free()
	rope.call("_force_cancel")
	# A swimmer.
	for name in ["shark","loot bag","log","dropped thing"]:
		player.is_swimming = true
		var at: Vector3 = spot.call(.9,14.0);var before := _count(bag);var home := player.global_position
		var thing: Node3D = makers[name].call(at);player.global_position = at+Vector3(1.2,-.3,.6)
		for frame in 5: await physics_frame
		check(player.can_interact_now() and str(player.interaction_caption()).begins_with("COLLECT"),"A swimmer beside it reads COLLECT: "+name)
		player.call("_collect_debris",player.call("near_debris"));await process_frame
		check(not is_instance_valid(thing) and _count(bag)>before,"and has it: "+name)
		player.global_position = home
	player.is_swimming = false
	# A full bag never eats anything.
	for index in bag.slots.size(): bag.slots[index] = {"item":"Stone","count":bag.MAX_STACK}
	bag.call("_recompute")
	var rest: Node3D = makers["loot bag"].call(spot.call(.9,8.0))
	for frame in 5: await physics_frame
	check(not load("res://scripts/floating_things.gd").take(player,rest) and is_instance_valid(rest) and not rest.is_queued_for_deletion() and int(rest.contents[0].count)==5,"With a full bag it stays on the water, whole")
	var deck: Node3D = services.drop_items([{"item":"Fish","count":1}],player.global_position,"Fish");await physics_frame
	check(not load("res://scripts/floating_things.gd").afloat(deck) or deck.global_position.distance_to(player.global_position)>3.0,"What lies on the deck is not fished by the rope gun")
	print("%d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)

func _count(bag: Node) -> int:
	var sum := 0
	for entry in bag.slots:
		if not entry.is_empty(): sum += int(entry.count)
	return sum
