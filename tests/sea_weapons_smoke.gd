extends SceneTree
## Harpoon gun and net gun: recipes, held models, shooting, catches and the bag.
var checks := 0
var failures := 0
var player: CharacterBody3D
var sea: Node
var bag: Node

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if condition: print("PASS: " + description)
	else:
		failures += 1
		push_error("FAIL: " + description)

func creature(species: String, at: Vector3) -> Node3D:
	var animal: Node3D = load("res://scripts/dive_creature.gd").new()
	animal.species = species
	current_scene.add_child(animal)
	animal.global_position = at
	animal.home = at
	animal.set_physics_process(false)
	return animal

func hold(item: String) -> void:
	bag.add(item, 1)
	player.get_node("SurvivalServices").equip_owned(item)
	player.call("_update_hand_item")

func play_out(limit: int = 900) -> void:
	for step in limit:
		if not sea.call("busy"): return
		sea.call("advance", 1.0 / 60.0)
		await physics_frame

func _run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):
		quit(2)
		return
	bag = root.get_node("Inventory")
	bag.call("new_game_reset", true)
	root.get_node("Stats").set("enabled", false)
	root.get_node("GameSettings").set("third_person", false)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	for frame in 20: await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	player.set_process(false)
	player.set_physics_process(false)
	sea = player.get_node("SeaWeapons")
	sea.set_physics_process(false)
	for spawned in get_nodes_in_group("huntable_animal") + get_nodes_in_group("shark") + get_nodes_in_group("underwater_shoal"):
		spawned.get_parent().remove_child(spawned)
		spawned.queue_free()
	for item in ["Harpoon Gun", "Net Gun", "Harpoon"]:
		check(bag.ITEM_RECIPES.has(item), item + " can be crafted")
		check(load("res://scripts/weapon_visual.gd").create(item).find_children("*", "MeshInstance3D", true, false).size() > 0, item + " has a model")
		check(ResourceLoader.exists("res://textures/ui/tools/%s.png" % item.to_lower().replace(" ", "_")), item + " has an icon")
	# Underwater: well below the surface, looking along -Z.
	player.global_position = Vector3(40, -5, 40)
	player.rotation = Vector3.ZERO
	player.set("is_swimming", true)
	var camera := player.camera as Camera3D
	camera.global_position = player.global_position + Vector3.UP * 0.5
	camera.global_rotation = Vector3.ZERO
	hold("Harpoon Gun")
	await physics_frame
	check(not player.call("movement_owns_hands"), "The harpoon gun stays in a swimmer's hands")
	check(sea.call("gun") == "Harpoon Gun" and sea.call("caption") == "NO BOLTS" and not sea.call("fire"), "No bolt, no shot")
	bag.add("Harpoon", 1)
	check(sea.call("caption") == "SHOOT", "A bolt loads the gun")
	var grouper := creature("Grouper", camera.global_position + Vector3(0.5, -0.3, -12))
	await physics_frame
	var fish_before: int = bag.total("Fish")
	check(sea.call("fire") and sea.get("out") == "Harpoon Gun" and not sea.call("fire"), "One bolt is out at a time")
	sea.call("advance", 1.0 / 60.0)
	check(sea.get("phase") == "fly" and sea.get("shot").global_position.distance_to(camera.global_position) < 2.0, "The bolt takes time to travel")
	await play_out()
	check(not sea.call("busy") and bag.total("Fish") == fish_before + 2 and not grouper.visible, "A grouper is shot, reeled in and put in the bag")
	check(bag.total("Harpoon") == 1, "The bolt comes back on its line")
	var turtle := creature("Turtle", camera.global_position + Vector3(0, 0, -6))
	sea.set("_cooldown", 0.0)
	grouper.queue_free()
	await physics_frame
	turtle.set("health", 100.0)
	sea.call("fire")
	for step in 60:
		sea.call("advance", 1.0 / 60.0)
		await physics_frame
	check(sea.get("phase") == "stuck" and turtle.get("health") == 55.0, "The bolt sticks in an animal that lives")
	check(sea.call("caption") == "PULL", "USE becomes PULL")
	sea.call("trigger")
	await play_out()
	check(not sea.call("busy"), "PULL brings the bolt back")
	turtle.queue_free()
	await physics_frame
	# Net gun.
	hold("Net Gun")
	sea.set("_cooldown", 0.0)
	var school: Array[Node3D] = []
	for offset in [Vector3(0, 0, -6), Vector3(0.45, 0.2, -6.4), Vector3(-0.5, -0.2, -5.6)]:
		school.append(creature("Fish", camera.global_position + offset))
	var far_one := creature("Fish", camera.global_position + Vector3(4, 0, -6))
	await physics_frame
	fish_before = bag.total("Fish")
	check(sea.call("fire"), "The net is thrown")
	for step in 3:
		sea.call("advance", 1.0 / 60.0)
	check(sea.call("net_radius") < 0.5, "The net opens in flight")
	await play_out()
	check(bag.total("Fish") >= fish_before + 3 and far_one.visible, "The net hauls in the whole group round its mouth and leaves a far one")
	var shoal: Node3D = load("res://scripts/underwater_shoal.gd").new()
	current_scene.add_child(shoal)
	shoal.set_process(false)
	await process_frame
	check(shoal.has_method("take_nearby"), "Shoal fish can be netted")
	# A full bag leaves the fish free.
	bag.call("new_game_reset", true)
	hold("Net Gun")
	bag.add("Stone", 100000)
	var spare := creature("Fish", camera.global_position + Vector3(0, 0, -5))
	sea.set("_cooldown", 0.0)
	await physics_frame
	check(not bag.can_store_rewards({"Fish": 1}) and sea.call("fire"), "The net can be thrown with a full bag")
	await play_out()
	check(spare.visible and spare.get("respawn") == 0.0, "A full bag leaves the fish swimming")
	# Guns do not fire in the water.
	bag.call("new_game_reset", true)
	hold("Salvage Pistol")
	var guns := player.get_node("Firearms")
	check(guns.call("caption") == "NO FIRE", "A firearm says it will not fire under water")
	guns.call("pull_trigger")
	check(not guns.get("trigger"), "The trigger does nothing under water")
	print("SEA WEAPONS SMOKE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
