extends "land_building_smoke.gd"
## Every action works in every view: a fire at the survivor's feet is found and
## lit in first person and in all three third person cameras, things leave the
## bag, and looking round never turns the body unasked.
func press() -> void:
	Input.action_press("interact");await frames(2);Input.action_release("interact");await frames(2)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	inv = root.get_node("Inventory");inv.new_game_reset(true);inv.infinite = true;inv.unlimited = true;inv.unlock_all = true
	root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	await ready_scene()
	player.get_node("RobotDirector").set_process(false);player.get_node("Cinematics").allow = false
	var island: Node3D
	for candidate in get_nodes_in_group("island"):
		if str(candidate.get_meta("map_label","")) == "Reef Isle": island = candidate
	player.global_position = island.global_position+Vector3(0,8,14);player.set_physics_process(false);player.set_process(false)
	await frames(240)
	var spot := flat_spot(island)
	for beast in get_nodes_in_group("huntable_animal"): beast.set_physics_process(false)
	player.global_position = spot+Vector3(1,1.0,3.4);land._under = true;player.build_mode = true
	check(await build("Bonfire",spot),"A bonfire stands on the island")
	var fire: Node3D = land.homes(island)[0].living()[0]
	player.build_mode = false;player._placement_ray_override = {}
	if player.has_method("_clear_ghost"): player._clear_ghost()
	inv.add("Stone",4);inv.add("Wood",5)
	for index in 6:
		if inv.slot_empty(index): player.call("select_hotbar_slot",index);break
	player.active_item = ""
	player.set_process(true);player.set_physics_process(true)
	for view in 4:
		player.cam_mode = view;player.call("_apply_camera_mode")
		player.global_position = fire.global_position+Vector3(.3,1.1,1.7);player.velocity = Vector3.ZERO
		var to: Vector3 = fire.global_position-player.global_position
		player.rotation.y = atan2(-to.x,-to.z)
		# First person has to look at it; from behind an easy level look is enough.
		player.cam_pivot.rotation.x = -.62 if view==0 else -.12
		fire.burning = false;await frames(40)
		var node: Node = player.aim_collider
		while node!=null and node!=fire: node = node.get_parent()
		check(node==fire and player.aim_distance<=player.PICKUP_RANGE,"View %d: the fire is the thing in reach (%s at %.1f m)"%[view,player.aim_collider,player.aim_distance])
		check(player.can_interact_now(),"View %d: the button shows"%view)
		await press()
		await frames(200)
		check(fire.burning,"View %d: USE lights the fire"%view)
	fire.burning = false
	# ---- the bag
	inv.unlimited = false
	inv.add("Coconut",3);var slot := -1
	for index in inv.SLOT_COUNT: if inv.slot_item(index)=="Coconut": slot = index
	var hud := player.get_node("CanvasLayer/SurvivalHUD");hud._inspect_slot = slot
	var lying := get_nodes_in_group("debris").size()
	hud._drop_selection();await frames(3)
	check(inv.total("Coconut")==0 and get_nodes_in_group("debris").size()==lying+1,"DROP puts the pile on the ground (%d left, %d then %d lying)"%[inv.total("Coconut"),lying,get_nodes_in_group("debris").size()])
	inv.add("Coconut",2)
	for index in inv.SLOT_COUNT: if inv.slot_item(index)=="Coconut": slot = index
	hud._inspect_slot = slot;hud._delete_selection()
	check(inv.total("Coconut")==2,"DELETE asks once more")
	hud._delete_selection();check(inv.total("Coconut")==0,"The second tap removes it")
	inv.add("Exo Suit",1);player.get_node("ExoSuit").toggle()
	for index in inv.SLOT_COUNT: if inv.slot_item(index)=="Exo Suit": slot = index
	var suits: int = inv.total("Exo Suit")
	hud._inspect_slot = slot;hud._drop_selection()
	check(inv.total("Exo Suit")==suits and suits>0 and player.get_node("ExoSuit").worn,"The suit cannot be dropped while worn")
	# ---- looking round
	player.cam_mode = 2;player.call("_apply_camera_mode");player.toggle_look_around()
	var heading: float = player.rotation.y
	player.add_look_input(Vector2(300,0));await frames(30)
	check(absf(angle_difference(heading,player.rotation.y))<.01 and absf(player.orbit)>.2,"LOOK turns only the view")
	player.toggle_look_around();await frames(90)
	check(absf(player.orbit)<.02 and absf(angle_difference(heading,player.rotation.y))<.05,"The view swings back behind the survivor")
	print("EVERY VIEW SMOKE: %d checks, %d failures"%[checks,failures]);quit(failures)
