extends "land_building_smoke.gd"
## NOVA from the first minute: there, speaking, answering, in the bag and out
## again, never lost or doubled, and its recordings can be deleted and restored.
func run() -> void:
	inv = root.get_node("Inventory");inv.new_game_reset(true)
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	await ready_scene();await frames(40)
	var nova = player.get_node("RobotDirector").nova()
	var panel = player.get_node("CanvasLayer/NovaPanel");var hud = player.get_node("CanvasLayer/CombatHUD")
	check(nova!=null and nova.visible and nova.global_position.distance_to(player.global_position)<4.0,"NOVA is beside the survivor from the start")
	check(not nova._armed(),"Its beam waits for the repair chapter")
	hud._lines.clear();hud.say("NOVA","It can wait. We try again soon.")
	check(hud._lines[0].clip!="" and hud._lines[0].time>1.5,"A line has a clip and lasts as long")
	panel.open()
	check(panel.is_open() and player.get_node("CanvasLayer/SurvivalHUD").gameplay_input_blocked(),"The panel opens and the controls rest")
	for pair in [["Raw Meat","warn"],["Etti Fruit","bad"],["Cooked Fish","good"],["Ocean Water Tumbler","bad"],["Axe","warn"]]:
		player.active_item = pair[0];player.aim_valid = false
		check(panel.ADVICE.food(player).tone==pair[1],"Food answer for "+pair[0])
	for choice in ["next","missing","what"]:
		panel.choose(choice);check(not panel._text.text.is_empty() and not (panel._title.text+panel._text.text).to_lower().contains("level"),"Answers "+choice)
	var tapes = player.get_node("Recordings");var before: int = tapes.entries().size()
	tapes.remove("film");check(tapes.entries().size()==before-1,"A recording is deleted")
	tapes.restore_state(tapes.save_state());check(tapes.deleted.has("film"),"That is saved");tapes.restore_all();check(tapes.entries().size()==before,"And restored")
	panel.choose("bag");await frames(30)
	check(nova.carried and inv.has("Nova",1) and not nova.visible,"Folded into the bag")
	check(nova.save_state().carried,"Saved as carried")
	panel.close();nova.let_out();await frames(40)
	check(nova.visible and not inv.has("Nova",1),"Let out again")
	inv.add("Nova",1);await frames(40);check(not inv.has("Nova",1),"Never two of them")
	for index in inv.slots.size(): inv.slots[index] = {"item":"Axe","count":inv.MAX_STACK}
	inv._recompute();check(not str(nova.stow()).is_empty() and not nova.carried,"A full bag says why")
	print("NOVA COMPANION: %d checks, %d failures"%[checks,failures]);quit(failures)
