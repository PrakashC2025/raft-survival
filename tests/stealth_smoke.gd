extends SceneTree
## The machines hear, doubt, search the last place, and do not cheat; and the
## cup and can fill at the raft's edge and boil on a fire.
var checks := 0
var failures := 0
var player: CharacterBody3D
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int=2) -> void:
	for unused in count: await physics_frame
func think(robot: Node3D, seconds: float, pace := 0.0) -> void:
	for unused in int(seconds/.1):
		player.velocity = Vector3(pace,0,0);robot.senses.step(.1)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	await ticks(60)
	var director := player.get_node("RobotDirector");director.set_process(false)
	var services := player.get_node("SurvivalServices");services.set_process(false)
	# --- water from the raft, as the game is really played: third person
	player.set_physics_process(false);get_first_node_in_group("raft").set_physics_process(false)
	player.cam_mode = 1;player._apply_camera_mode()
	for vessel in ["Tumbler","Can"]:
		inv.add(vessel,1);services.equip_owned(vessel);await ticks(4)
		var found := false
		for turn in 8:
			player.rotation.y = turn*TAU/8;player.cam_pivot.rotation.x = -.15;await ticks(3)
			found = found or services.ocean_point().is_finite()
		check(found,"The sea beside the raft can be reached with a %s"%vessel)
		check(player.can_interact_now() and player.interaction_caption()=="TAKE WATER" and player.second_caption()=="DRINK","The buttons offer TAKE WATER and DRINK with a %s"%vessel)
		check(services.use_item(vessel),"The %s starts to fill"%vessel)
		services.advance_action(2.1)
		var full := "Ocean Water Tumbler" if vessel=="Tumbler" else "Dirty Water Can"
		check(inv.total(full)==1,"The %s is full of sea water"%vessel)
		var fire: Node3D = load("res://scenes/cooking_setup.tscn").instantiate();current_scene.add_child(fire)
		fire.global_position = player.global_position+Vector3(0,-.7,-1.3);fire.set_process(false);fire.burning = true;fire.fuel = 100
		services.equip_owned(full)
		check(fire.interaction_caption()=="PUT ON FIRE","The fire offers PUT ON FIRE")
		fire.interact_survival(player)
		var job := fire.get_node_or_null("StationJob")
		check(job!=null and job.job.get("kind")=="boil","Holding it to the fire boils it at once")
		if job!=null:
			job.set_process(false);var saved: Dictionary = job.save_job();job.restore_job(saved)
			fire.burning = true;job.advance(20.0);player.get_node("SurvivalAction").stop();check(job.job.get("kind")=="ready","It waits on the fire");services.take_boiled(fire)
		check(inv.total("Boiled Water Tumbler" if vessel=="Tumbler" else "Clean Water Can")==1,"Clean water comes off the fire")
		services.close_menu();fire.queue_free();player.get_node("SurvivalAction").stop();await ticks(3)
	# --- senses, high above everything so only the wall below is in the way
	player.global_position = Vector3(900,60,900);player.velocity = Vector3.ZERO
	director._fight_quiet = 99.0
	var foe: Node3D = director.spawn("Stalker",Vector3(900,60,907),Vector3(900,60,907));foe.set_physics_process(false)
	foe.rotation.y = PI;await ticks(3)          # its back is turned
	check(foe.senses.mind=="calm","A guard starts out knowing nothing")
	think(foe,6.0)
	check(foe.senses.mind=="calm" and foe.senses.doubt<.05,"Standing still behind it stays unnoticed")
	think(foe,6.0,1.3);check(foe.senses.mind=="calm","Creeping makes no sound")
	think(foe,2.5,3.0);check(foe.senses.mind=="doubt","Steps make it doubt, not attack (%s %.2f)"%[foe.senses.mind,foe.senses.doubt])
	think(foe,9.0);check(foe.senses.mind=="calm" and foe.senses.line=="JUST THE WIND","Silence calms it again")
	think(foe,2.5,5.0);check(foe.senses.mind=="check" and foe.senses.doubt<1.0,"Running brings it over")
	var heard: Vector3 = foe.senses.last
	player.global_position += Vector3(14,0,-8);think(foe,1.0)
	check(foe.senses.last==heard and foe.senses.goal()==heard,"It goes to where it heard him, not where he is")
	player.global_position = heard;foe.rotation.y = 0.0;await ticks(2);think(foe,2.0)
	check(foe.senses.mind=="sure" and foe.mark().distance_to(player.global_position)<.1,"Seen in front of it, it is sure")
	# a wall between them
	var wall := StaticBody3D.new();var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size = Vector3(60,30,.5);shape.shape = box;wall.add_child(shape);current_scene.add_child(wall)
	wall.global_position = Vector3(900,60,903.5);await ticks(3)
	think(foe,1.0);var spot: Vector3 = foe.senses.last;player.global_position += Vector3(-12,0,0);await ticks(2);think(foe,3.5)
	check(foe.senses.mind=="search" and foe.senses.last==spot,"Out of sight it searches the last place")
	foe._clock = 9.0;foe.state = "move";foe._attack(.1);check(foe.state=="move","It does not shoot at what it cannot see")
	think(foe,30.0);check(foe.senses.mind in ["doubt","calm"],"In the end it gives up")
	var before: float = foe.health;foe.senses.mind = "calm";foe.take_hit(10.0,foe.chest())
	check(is_equal_approx(before-foe.health,16.0) and foe.senses.mind=="sure","A blow from hiding hurts more and wakes it")
	var scout: Node3D = director.spawn("Skimmer",Vector3(900,64,890));check(scout.senses.mind=="sure","Raiders come knowing where he was")
	for unused in 60: await physics_frame
	check(is_instance_valid(scout) and is_finite(scout.global_position.x),"A scout flies by its senses")
	print("STEALTH SMOKE: %d checks, %d failures"%[checks,failures]);quit(0 if failures==0 else 1)
