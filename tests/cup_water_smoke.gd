extends SceneTree
## A glass or can: scoop and hold, or drink; put on the fire, light it, take it
## back boiled, drink. The buttons always offer the choice that fits.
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
	inv = root.get_node("Inventory");inv.new_game_reset(true);var stats := root.get_node("Stats");stats.enabled = false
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
	inv.add("Tumbler",1);services.equip_owned("Tumbler")
	for turn in 8:
		player.rotation.y = turn*TAU/8;player.cam_pivot.rotation.x = -.15;await ticks(3)
		if services.ocean_point().is_finite(): break
	check(words()=="TAKE WATER | DRINK","An empty glass at the sea: "+words())
	pad.show();pad._sync_mode();check(pad._btn_use.visible and pad._btn_second.visible and not pad._btn_second.get_rect().intersects(pad._btn_use.get_rect()),"Two buttons, one above the other")
	await press();check(services.busy() and action.kind=="fill","TAKE WATER scoops");await done()
	check(player.active_item=="Ocean Water Tumbler" and action.kind=="","The full glass is in his hand and he has not drunk")
	check(words()=="DRINK | POUR OUT","Full at the sea: "+words())
	player.use_second();action.stop();await ticks();check(player.active_item=="Tumbler" and inv.total("Tumbler")==1,"POUR OUT empties it")
	stats.load_state({"health":80,"hunger":40,"thirst":10});player.use_second();services.advance_action(2.1)
	check(action.kind=="drink" and stats.thirst==22 and inv.total("Tumbler")==1,"DRINK scoops and drinks");action.stop();services.equip_owned("Tumbler");await ticks()
	await press();await done()
	# At a cold stove.
	var fire: Node3D = load("res://scenes/cooking_setup.tscn").instantiate();current_scene.add_child(fire)
	fire.global_position = player.global_position+Vector3(0,-.7,-1.3);fire.set_process(false);fire.burning = false;fire.fuel = 100
	player.aim_collider = fire;player.aim_valid = true;player.aim_distance = 1.5
	check(player.can_interact_now() and words()=="PUT ON FIRE | DRINK","Full at a cold fire: "+words())
	await press();action.stop();await ticks();var job: Node3D = fire.get_node("StationJob");job.set_process(false)
	check(job.job.kind=="boil" and inv.total("Ocean Water Tumbler")==0 and not services.menu_open,"The glass stands on the fire")
	job.advance(3.0);check(job.job.remaining==8.0 and job._label.text.contains("LIGHT") and job._meal.visible,"Cold, it does not boil")
	check(words()=="LIGHT FIRE | ","Next: "+words())
	fire.burning = true;check(words().begins_with("BOILING"),"Lit: "+words())
	job.advance(9.0);check(job.job.kind=="ready" and job._meal.visible and not fire.burning and inv.total("Boiled Water Tumbler")==0,"Boiled, it waits there")
	job.advance(9.0);var saved: Dictionary = job.save_job();job.job = {};job.restore_job(saved);check(job.job.kind=="ready" and job.job.item=="Boiled Water Tumbler","The waiting glass is saved")
	check(words()=="TAKE WATER | ","Then: "+words())
	await press();action.stop();await ticks();check(player.active_item=="Boiled Water Tumbler" and job.job.is_empty() and not job._meal.visible,"TAKE puts it in his hand")
	check(words()=="DRINK | LIGHT FIRE","Still at the fire: "+words())
	fire.queue_free();player.aim_collider = null;player.aim_valid = false;await ticks()
	check(player.interaction_caption()=="DRINK","And now: "+words())
	stats.load_state({"health":70,"hunger":40,"thirst":10});player._handle_selected_item_use()
	check(stats.thirst==75 and stats.health==70 and inv.total("Tumbler")==1,"Clean water, no harm, and the glass stays");action.stop()
	print("CUP WATER SMOKE: %d checks, %d failures"%[checks,failures]);quit(0 if failures==0 else 1)
