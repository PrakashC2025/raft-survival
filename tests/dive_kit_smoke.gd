extends SceneTree
## Attack warnings, the dive checklist and the removable air tank.
var checks := 0
var failures := 0
var player: CharacterBody3D
var bag: Node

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
	bag = root.get_node("Inventory")
	bag.call("new_game_reset", true)
	root.get_node("Stats").set("enabled", false)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	for frame in 30: await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	player.set_process(false)
	player.set_physics_process(false)
	player.set("restoration_complete", true)
	var kit := player.get_node("DiveKit")
	kit.set_process(false)
	var card: Control = kit.get("card")
	var progress := player.get_node("SurvivalProgression")
	var services := player.get_node("SurvivalServices")
	# The tank goes on and off, keeps its air and stays in the bag.
	bag.add("Diving Tank", 1)
	services.equip_owned("Diving Tank")
	player.call("_handle_selected_item_use")
	check(progress.diving_tank and progress.air_tank_seconds == 180.0 and bag.total("Diving Tank") == 1, "A first tank goes on full")
	check(player.call("interaction_caption") == "TAKE OFF" and player.call("can_interact_now"), "USE reads TAKE OFF while worn")
	progress.air_tank_seconds = 70.0
	player.set("is_swimming", true)
	player.call("_handle_selected_item_use")
	check(not progress.diving_tank and progress.air_tank_seconds == 70.0, "It comes off under water with its air kept")
	player.set("is_swimming", false)
	var saved: Dictionary = progress.call("save_state")
	progress.call("restore_state", saved)
	player.call("_handle_selected_item_use")
	check(progress.diving_tank and progress.air_tank_seconds == 70.0, "The air survives a save")
	# An older save wore a tank that was not in the bag.
	bag.remove("Diving Tank", 1)
	progress.call("restore_state", {"diving_tank": true, "air_tank_seconds": 40.0})
	progress.call("_sync_tank_item")
	check(progress.diving_tank and bag.total("Diving Tank") == 1, "An older save gets its worn tank back in the bag")
	progress.call("_sync_tank_item")
	bag.remove("Diving Tank", 1)
	progress.call("_sync_tank_item")
	check(not progress.diving_tank, "A tank that leaves the bag comes off")
	# Checklist.
	bag.add("Diving Tank", 1)
	progress.call("restore_state", {})
	kit.call("update", 1.0)
	for index in bag.SLOT_COUNT:
		if not bag.slot_empty(index): bag.remove(bag.slot_item(index), 100000)
	bag.add("Stone", 1)
	bag.add("Diving Tank", 1)
	for filler in ["Wood", "Plastic", "Metal", "Rope"]: bag.add(filler, 1)
	bag.add("Spear", 1)
	bag.add("Solar Torch", 1)
	bag.add("Coconut", 1)
	progress.diving_tank = true
	progress.air_tank_seconds = 120.0
	kit.call("update", 0.25)
	check(card.visible and card.get("rows").size() >= 4, "Wearing the tank on the raft shows the checklist")
	check(not paused and not player.get_node("CanvasLayer/SurvivalHUD").call("gameplay_input_blocked"), "The checklist is not modal")
	var rows: Array = card.get("rows")
	check(rows[1][0] == "SPEAR" and rows[1][2] == "take", "An owned weapon in the bag offers TAKE")
	card.call("press", (card.get("buttons")[1] as Rect2).get_center())
	check(player.active_item == "Spear" and card.get("rows")[1][2] == "ok", "TAKE puts the weapon in the hand")
	for index in range(2, card.get("rows").size()):
		if card.get("rows")[index][2] == "take": card.call("press", (card.get("buttons")[index] as Rect2).get_center())
	check(card.get("rows").all(func(row: Array) -> bool: return row[2] == "ok"), "Everything taken is ticked %s" % [card.get("rows")])
	card.call("press", (card.get("card") as Rect2).position + Vector2(5, 5))
	check(not card.visible, "A tap closes it")
	player.set("is_swimming", true)
	kit.call("update", 0.25)
	check(not card.visible, "It shows once per dive")
	# Something missing: MAKE leads to that thing in CRAFT and lights its button.
	var sea_hud := player.get_node("CanvasLayer/SurvivalHUD")
	bag.call("remove", "Solar Torch", 1)
	kit.call("refresh")
	var light: Array = card.get("rows").filter(func(row: Array) -> bool: return row[0] == "LIGHT")[0]
	check(light[2] == "none" and light[3] == ["Solar Torch"] and not kit.call("done"), "A missing light offers MAKE and the list is not done")
	kit.call("make", "Solar Torch")
	await process_frame
	check(sea_hud._craft_open and sea_hud._craft_menu.selected == "Solar Torch" and kit.guide.visible, "MAKE opens CRAFT at the torch and marks the button to touch")
	bag.call("add", "Solar Torch", 1)
	kit.call("_process", 0.02)
	check(not sea_hud._craft_open and card.visible and kit.call("_ready_slot", "Solar Torch"), "Once made it is in a quick slot and the list is back")
	kit.call("close")
	# Attacks.
	var shark := Node3D.new()
	current_scene.add_child(shark)
	var camera := player.camera as Camera3D
	camera.global_rotation = Vector3.ZERO
	shark.global_position = player.global_position + Vector3(8, 0, 0)
	bag.add("Harpoon Gun", 1)
	bag.add("Harpoon", 1)
	services.equip_owned("Stone")
	player.call("on_sea_attack", shark)
	var hud := player.get_node("CanvasLayer/SurvivalHUD")
	check(str(hud.get("_toast")).contains("ON YOUR RIGHT"), "The warning names the side: %s" % hud.get("_toast"))
	check(player.active_item == "Harpoon Gun", "The harpoon gun comes to hand")
	var other := Node3D.new()
	current_scene.add_child(other)
	other.global_position = player.global_position + Vector3(0, 0, 8)
	player.call("on_sea_attack", other)
	check(str(hud.get("_toast")).contains("BEHIND") and player.active_item == "Harpoon Gun", "A suitable weapon stays in hand")
	print("DIVE KIT SMOKE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
