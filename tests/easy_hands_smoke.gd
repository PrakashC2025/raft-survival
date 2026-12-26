extends SceneTree
## Cooking without a menu, only the buttons that fit the hand, and a bag that
## says when it is full.
var checks := 0
var failures := 0
var player: CharacterBody3D
var inv: Node
var services: Node
var action: Node
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int=3) -> void:
	for unused in count: await physics_frame
func words() -> String: return player.interaction_caption()+" | "+player.second_caption()
func done() -> void: services.advance_action(2.1);action.stop();await ticks()
func press() -> void:
	# Headless runs may see the key edge one frame off: try a few.
	for unused in 6:
		Input.action_press("interact");player._handle_pickup()
		if action.kind!="" or services.busy(): break
		await process_frame;player._handle_pickup()
		if action.kind!="" or services.busy(): break
		Input.action_release("interact");await physics_frame
	Input.action_release("interact");await ticks()
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(1280,720);inv = root.get_node("Inventory");inv.new_game_reset(true);var stats := root.get_node("Stats");stats.enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	await ticks(60)
	services = player.get_node("SurvivalServices");services.set_process(false);action = player.get_node("SurvivalAction");action.set_process(false)
	player.get_node("RainSystem").stop_rain()
	player.set_process(false);player.set_physics_process(false);get_first_node_in_group("raft").set_physics_process(false)
	player.cam_mode = 1;player._apply_camera_mode();player.aim_valid = false;player.aim_collider = null
	var pad: Control = player.get_node("CanvasLayer/MobileControls")
	var raft: Node3D = get_first_node_in_group("raft")
	# On the raft with free hands the build tools are there.
	player.active_item = "";pad.show();pad._sync_mode();check(pad._btn_build.visible,"Free hands beside the raft: BUILD")
	var piece := (load("res://scenes/foundation.tscn") as PackedScene).instantiate() as Node3D;raft.get_node("BuiltPieces").add_child(piece);piece.position = Vector3(2,0,0)
	player.aim_collider = piece;player.aim_valid = true;player.aim_distance = 1.5;pad._sync_mode()
	check(pad._btn_edit.visible,"Free hands at a built piece: EDIT")
	for item in ["Guava","Tumbler","Fish","Bandage"]:
		inv.add(item,1);services.equip_owned(item);pad._sync_mode()
		check(not pad._btn_edit.visible and not pad._btn_build.visible and not pad._btn_sit.visible,"With %s in the hand nothing about building"%item)
	services.equip_owned("Guava");pad._sync_mode();check(player.interaction_caption()=="EAT" and pad._btn_use.visible,"A guava offers EAT: "+words())
	pad._more_left = 5.0;pad._sync_mode();check(pad._btn_edit.visible and pad._btn_build.visible,"The three dots bring the rest back");pad._more_left = 0.0;pad._sync_mode()
	check(not pad._btn_edit.visible,"... and they go again")
	piece.queue_free();player.aim_collider = null;player.aim_valid = false
	# Fish on the fire, without a menu.
	var fire: Node3D = load("res://scenes/cooking_setup.tscn").instantiate();current_scene.add_child(fire)
	fire.global_position = player.global_position+Vector3(0,-.7,-1.3);fire.set_process(false);fire.burning = false;fire.fuel = 100
	services.equip_owned("Fish");player.aim_collider = fire;player.aim_valid = true;player.aim_distance = 1.5
	pad._sync_mode();check(words()=="COOK | " and pad._btn_use.visible and not pad._btn_edit.visible,"Raw fish at a fire: "+words())
	await press();action.stop();await ticks();var job: Node3D = fire.get_node("StationJob");job.set_process(false)
	check(job.job.kind=="cook" and job.job.item=="Cooked Fish" and inv.carried("Fish")==0 and not services.menu_open,"The fish lies in the pan, no menu")
	check(words()=="LIGHT FIRE | ","Next: "+words())
	fire.burning = true;inv.add("Fish",1);services.equip_owned("Fish");check(words().begins_with("COOKING"),"A second fish waits, and is not eaten raw: "+words())
	job.advance(20.0);check(job.job.kind=="ready" and job._meal.visible and inv.carried("Cooked Fish")==0 and not fire.burning,"Done, it waits there")
	var saved: Dictionary = job.save_job();job.job = {};job.restore_job(saved);check(job.job.kind=="ready" and job.job.item=="Cooked Fish","The waiting meal is saved")
	check(words()=="TAKE FOOD | ","Then: "+words())
	await press();action.stop();await ticks();check(player.active_item=="Cooked Fish" and job.job.is_empty(),"TAKE FOOD puts it in his hand")
	services.equip_owned("Guava");fire.burning = true;check(words()=="COOK | EAT","A guava at the fire: "+words())
	player.use_second();check(action.kind=="eat" and inv.carried("Guava")==0,"EAT eats it");action.stop()
	# The kitchen opens on what the bag holds.
	inv.add("Potato",2);services.open_cooking(fire)
	for unused in 200:
		await process_frame
		if services.ui.cooking_prepared: break
	var shown: Array = services.ui._rows.filter(func(row: Dictionary) -> bool: return row.card.visible).map(func(row: Dictionary) -> String: return row.dish)
	check("Cooked Potato" in shown and "Cooked Fish" in shown and shown.all(func(dish: String) -> bool: return services.ui._in_bag(dish)) and shown.size()<services.ui._rows.size(),"COOK NOW lists only what he has food for: "+str(shown))
	services.ui._filter_recipes("ALL");check(services.ui._rows.all(func(row: Dictionary) -> bool: return row.card.visible),"ALL lists everything");services.close_menu()
	# The bag.
	var hud: Control = player.get_node("CanvasLayer/SurvivalHUD")
	check(not hud.bag_alarmed(),"No alarm while there is room")
	inv.add("Stone",inv.SLOT_COUNT*inv.MAX_STACK);check(hud.bag_used()==inv.SLOT_COUNT and hud.bag_alarmed(),"A full bag rings the alarm")
	hud._bag_alarm = 0.0;player._hud_toast("BAG FULL");check(hud.bag_alarmed(),"So does every refused pickup")
	hud.visible = true;hud.queue_redraw();await process_frame
	print("EASY HANDS SMOKE: %d checks, %d failures"%[checks,failures]);quit(0 if failures==0 else 1)
