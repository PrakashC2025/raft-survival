extends SceneTree
## Vitals block, food benefits (and their saving) and the sectioned build menu.
var checks:=0
var failures:=0
var player: CharacterBody3D
var hud: Control

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,label: String) -> void:
	checks+=1
	if ok:print("PASS: "+label)
	else:failures+=1;push_error("FAIL: "+label)

func frames(count: int=4) -> void:
	for unused in count:await process_frame

func tap(at: Vector2) -> void:
	var touch:=InputEventScreenTouch.new();touch.index=31;touch.position=at;touch.pressed=true
	root.push_input(touch,true)
	touch=touch.duplicate();touch.pressed=false;root.push_input(touch,true)

func _run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	create_timer(150).timeout.connect(func():push_error("FAIL: vitals timeout");quit(1))
	root.size=Vector2i(1280,720)
	var inv:=root.get_node("Inventory");inv.new_game_reset(true)
	var stats:=root.get_node("Stats");stats.enabled=false
	var rules: Script=load("res://scripts/food_rules.gd")
	var seen: Dictionary={}
	var sound:=true
	for item in rules.FOOD_BUFFS:
		var entry: Array=rules.FOOD_BUFFS[item]
		sound=sound and rules.edible(item) and rules.BUFFS.has(entry[0]) and entry[1]>0 and entry[1]<=rules.MAX_BUFF_SECONDS and int(rules.effects(item)[2])>=0
	check(sound,"Every food benefit belongs to a real, harmless food")
	for item in rules.RECIPES.keys()+["Coconut","Banana","Mango","Apple","Guava","Jamun","Papaya","Corn","Cucumber"]:
		seen[str(rules.effects(item))+str(rules.buff(item))]=item
	check(seen.size()==rules.RECIPES.size()+9,"Cooked dishes and fruit each have their own numbers or benefit")
	check(rules.buff("Leaf Plate Cooked Meat")==rules.buff("Cooked Meat") and rules.buff("Raw Meat").is_empty(),"A served meal keeps its benefit; raw meat has none")

	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player=get_first_node_in_group("player") as CharacterBody3D
	for unused in 2400:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared:break
	player.set_process(false);player.set_physics_process(false)
	player.get_node("SurvivalProgression").set_process(false);player.get_node("RobotDirector").set_process(false)
	var controls: Control=player.get_node("CanvasLayer/MobileControls")
	controls.force_show=true;controls.call("_update_visibility");controls.call("_sync_mode")
	hud=player.get_node("CanvasLayer/SurvivalHUD");await frames(8)
	var vitals: Control=hud._vitals
	var progress:=player.get_node("SurvivalProgression")

	for index in inv.SLOT_COUNT:inv.slots[index]={}
	inv.items.clear()
	for entry in [[0,"Banana",3],[1,"Coconut",2],[2,"Cooked Meat",1],[3,"Clean Water Can",1],[4,"Raw Meat",2],[5,"Etti Fruit",2]]:
		inv.place_at(entry[0],entry[1],entry[2])
	player.select_hotbar_slot(0)
	stats.load_state({"health":90,"hunger":50,"thirst":50})
	player.get_node("SurvivalServices").use_item("Banana")
	check(stats.has_buff("energy") and is_equal_approx(stats.buffs.energy,60.0),"A banana gives 60 seconds of quick energy")
	stats.add_buff("energy",10);check(is_equal_approx(stats.buffs.energy,60.0),"Eating again never shortens or stacks a benefit")
	stats.add_buff("full",180)
	var saved: Dictionary=stats.save_state()
	stats.reset();check(stats.buffs.is_empty(),"Respawning clears benefits")
	stats.load_state(saved)
	check(is_equal_approx(stats.buffs.energy,60.0) and is_equal_approx(stats.buffs.full,180.0),"Benefits survive a save and load")
	stats.load_state({"health":50,"hunger":50,"thirst":50,"buffs":{"full":99999,"fresh":-4,"nonsense":50,"warm":"x"}})
	check(stats.buffs.keys()==["full"] and stats.buffs.full==rules.MAX_BUFF_SECONDS,"A damaged save cannot give endless or unknown benefits")
	stats.load_state({"health":50,"hunger":50,"thirst":50});check(stats.buffs.is_empty(),"Old saves load with no benefits")
	stats.add_buff("fresh",2);stats.advance_buffs(3);check(not stats.has_buff("fresh"),"Benefits run out")

	var stock: Script=load("res://scripts/save_storage.gd")
	var record: Dictionary={"version":1,"slots":[],"health":50.0,"buffs":{"full":30.0},"build_menu":{"section":"GARDEN","recent":["Wall"],"mode":"build"}}
	check(stock.write("user://vitals_probe.save",record) and stock.read("user://vitals_probe.save").get("buffs",{}).get("full")==30.0,"The save checks accept benefits and build memory")

	stats.load_state({"health":90,"hunger":80,"thirst":80})
	player.build_mode=false;await frames(90)
	var rect: Rect2=hud._vitals_rect
	var clear:=vitals.visible and rect.has_area() and Rect2(Vector2.ZERO,hud.size).encloses(rect)
	for button in controls._all_buttons:
		if button.visible and button.get_global_rect().intersects(rect):clear=false
	check(clear,"Vitals sit in the top corner, clear of the touch buttons")
	var drawn: int=vitals.redraws;await frames(30)
	check(vitals.redraws==drawn,"Vitals do not redraw while nothing changes")
	stats.change_health(-30);await frames(2)
	check(vitals.ghosts[0]>vitals.values[0]+20 and vitals.pulses[0]>0 and vitals.redraws>drawn,"A hit shows the lost part and pulses")
	stats.load_state({"health":90,"hunger":15,"thirst":80});await frames(3)
	check(vitals.hint=="Eat Cooked Meat","Low food names the best food carried: "+vitals.hint)
	stats.load_state({"health":90,"hunger":80,"thirst":10});await frames(3)
	check(vitals.hint=="Drink Clean Water Can","Low water names the best drink: "+vitals.hint)
	inv.remove("Clean Water Can",1);inv.remove("Coconut",2);await frames(3)
	check(vitals.hint.begins_with("Drink Banana") or vitals.hint.begins_with("Eat Cooked Meat") or vitals.hint.begins_with("Eat Banana"),"The hint follows the bag: "+vitals.hint)
	for button in controls._all_buttons:
		if button.visible and button.get_global_rect().intersects(hud._vitals_rect):clear=false
	check(clear,"Vitals with a hint still clear the buttons")
	tap(hud._vitals_rect.get_center());await frames(8)
	check(hud._vitals_open and paused and hud.gameplay_input_blocked() and not vitals.visible,"Tapping the vitals opens the details and pauses")
	var panel: Control=hud._vitals_panel
	check(panel.food_rows.has("Cooked Meat") and panel.food_rows["Cooked Meat"].contains("Food +36") and panel.food_rows["Etti Fruit"].contains("Not sure"),"The panel lists carried food with exact effects and keeps wild fruit secret")
	hud.handle_back();await frames(3)
	check(not hud._vitals_open and not paused,"Back closes the details")

	var sections: Script=load("res://scripts/build_sections.gd")
	check(sections.section_of("SomethingNew")=="STRUCTURE" and sections.section_of("ModernWall")=="HOUSE" and sections.section_of("PlanterPot")=="GARDEN","Pieces map to sections; an unknown one is a structure")
	for item in ["Wood","Rope","Stone","Metal","Plastic"]:inv.add(item,60)
	player.build_mode=true;controls.call("_sync_mode");hud.call("_compute_layout")
	check(hud._more_rect.has_area(),"Building shows an ALL tile beside the pieces")
	tap(hud._more_rect.get_center());await frames(8)
	var menu: Control=hud._craft_menu
	check(is_instance_valid(menu) and menu.mode=="build" and menu.section=="STRUCTURE" and menu.cards.Wall.visible and not menu.cards.Bonfire.visible and not menu.cards.Spear.visible,"The build menu shows one section at a time")
	tap(menu.section_buttons.WATER.get_global_rect().get_center());await frames(8)
	check(menu.cards.Bonfire.visible and not menu.cards.Wall.visible,"A section tab switches the cards")
	var big:=true
	for card: Button in menu.cards.values():
		if card.visible:big=big and card.size.x>=110 and card.size.y>=110
	check(big,"Cards are at least 110 pixels square")
	tap(menu.cards.Bonfire.get_global_rect().get_center());await frames(8)
	check(not hud._craft_open and player.build_mode and player.BUILD_RECIPE_NAMES[player.selected_piece_index]=="Bonfire","One tap on an affordable piece goes straight to placing it")
	hud.open_build_menu();await frames(8);menu=hud._craft_menu
	check(menu.section=="WATER" and menu.recent_buttons.has("Bonfire") and hud.build_memory.recent[0]=="Bonfire","The menu remembers the section and recent pieces")
	menu.show_section("POWER");await frames(4)
	tap(menu.cards.RescueRadio.get_global_rect().get_center());await frames(8)
	check(hud._craft_open and menu.selected=="RescueRadio" and menu._build.disabled,"A piece that cannot be built shows why and stays in the menu")
	hud.call("_close_crafting")
	player.call("_write_save","main")
	check(stock.read(inv.SAVE_PATH).get("build_menu",{}).get("section")=="POWER","The build memory goes into the save")

	current_scene.get_node("OceanAmbience").call("stop_environment")
	current_scene.queue_free();await frames(30)
	print("VITALS FOOD BUILD SMOKE: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
