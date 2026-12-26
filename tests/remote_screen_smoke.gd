extends SceneTree
## The handheld: two ways to fly a machine, the live picture, and every way out.
var checks := 0
var failures := 0
var player: CharacterBody3D
func _initialize() -> void:
	create_timer(170.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int=2) -> void:
	for unused in count: await physics_frame
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	var inv: Node = root.get_node("Inventory");inv.new_game_reset(true)
	var stats: Node = root.get_node("Stats");stats.enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	var army: Node = player.get_node("RobotArmy");var remote: Node = army.remote;var suit: Node = player.get_node("ExoSuit")
	var bar: Control = player.get_node("CanvasLayer/ArmyBar");var hud: Control = player.get_node("CanvasLayer/CombatHUD")
	player.get_node("RobotDirector").next_raid = 9999.0;player.get_node("Cinematics").allow = false
	army.prepare();inv.add("Kite Robot",1);inv.add("Shell Robot",1);await ticks(60)
	hud._card_left = 0.0;hud._banner_left = 0.0
	var screen: Node3D = remote.screen;var feed: SubViewport = screen._view
	check(screen!=null and not screen.visible and feed.render_target_update_mode!=SubViewport.UPDATE_ALWAYS and not feed.own_world_3d,"The handheld is made while the game loads and rests")
	check(feed.size.x<=480 and feed.msaa_3d==Viewport.MSAA_DISABLED,"Its picture is small")
	var kite: Node3D = army.robots[0];var home := player.global_position;var mode := int(player.cam_mode)
	# The choice.
	bar._pick(2);bar._refresh()
	check(not remote.on and bar.asking==2 and bar._ways[0].visible and bar._ways[1].visible,"Going to a robot offers two ways")
	check(bar._ways[0].size.x>=150.0 and bar._ways[0].size.y>=100.0 and bar.touch_button_at(bar._ways[0].get_global_rect().get_center())==bar._ways[0],"Both are big touch buttons")
	bar._ways[0].pressed.emit();await ticks(50)
	check(remote.on and remote.on_screen and kite.driven and remote.by_screen and not bar._ways[0].visible,"REMOTE SCREEN is chosen and remembered")
	check(root.get_camera_3d()==remote._perch and remote._perch.global_position.distance_to(home+player.cam_pivot.position)<.4,"His own camera stays with his body")
	check(screen.visible and screen._hands.size()==2 and remote._small.visible,"The handheld is in his hands")
	var box: Rect2 = screen.rect();var wide: float = box.size.x/root.get_visible_rect().size.x
	check(wide>.40 and wide<.56 and absf(box.get_center().x/root.get_visible_rect().size.x-.5)<.02,"The glass fills about half the picture (%d %%)"%roundi(wide*100))
	# Flying with it.
	var pulses: int = screen.pulses;var frames := Engine.get_process_frames()
	Input.action_press("jump");await ticks(60);Input.action_release("jump")
	Input.action_press("move_forward");await ticks(50)
	check(screen.stick.y>.5,"The stick on the handheld follows his thumb")
	Input.action_release("move_forward")
	var rate := float(screen.pulses-pulses)/maxf(1.0,Engine.get_process_frames()-frames)
	check(rate>.4 and rate<.6,"The picture is drawn every second frame (%.2f)"%rate)
	check(player.global_position.y>home.y+1.0 and kite.global_position.distance_to(home)>2.0 and remote.home_point().distance_to(home)<1.5,"The robot flies, the body stays")
	check(screen._eye.global_position.distance_to(player.camera.global_position)<1.0 and kite.global_position.distance_to(screen._eye.global_position)<1.0,"The picture comes from the robot's eyes")
	check(kite.visible and kite._hull.layers&screen._eye.cull_mask==0 and kite._hull.layers&remote._perch.cull_mask!=0,"He sees the robot; the robot does not see itself")
	kite._wait = 0.0;remote.trigger(true);await ticks(4);check(kite._wait>0.0,"The trigger fires");remote.trigger(false)
	check(screen.fit(Vector2(1280,720)).x.x<.8,"A full screen overlay can be laid on the glass")
	# Both ways, at any time.
	bar._refresh();check(bar._swap.visible,"A small button swaps")
	bar._swap.pressed.emit();await ticks(50);var drawn: int = screen.pulses;await ticks(10)
	check(remote.on and not remote.on_screen and root.get_camera_3d()==player.camera and player.camera.visible and not screen.visible,"The robot's own eyes")
	check(screen.pulses==drawn and feed.render_target_update_mode!=SubViewport.UPDATE_ALWAYS,"The small picture costs nothing now")
	check(int(player.cam_mode)==mode and kite._hull.layers&(1<<17)==0 and not remote.by_screen,"Views and layers are as before")
	remote.swap();await ticks(50);check(remote.on_screen and root.get_camera_3d()==remote._perch,"And back to the handheld")
	check(remote.enter(army.robots[1],true) and remote.on_screen and remote.driving==army.robots[1] and kite._hull.layers&(1<<17)==0,"From robot to robot the handheld stays up")
	# Ways out.
	stats.set("health",80.0);remote.body_hit(5.0);await ticks(2);check(remote.on and float(stats.get("health"))<80.0,"He can be hurt meanwhile")
	stats.set("health",100.0);await ticks(2)
	bar._home.pressed.emit();await ticks(50)
	check(not remote.on and not remote.on_screen and not screen.visible and root.get_camera_3d()==player.camera and player.camera.visible and int(player.cam_mode)==mode,"RETURN puts it away")
	check(player.global_position.distance_to(home)<2.0 and player.get_node("CanvasLayer/Crosshair").modulate.a==1.0,"He stands where he stood")
	await ticks(10);check(remote.enter(kite,true),"Again");await ticks(50);kite.hurt(9999.0,player.global_position+Vector3.UP);await ticks(50)
	check(not remote.on and not screen.visible and root.get_camera_3d()==player.camera,"A lost robot ends it")
	inv.add("Exo Suit",1);suit.energy = 200.0;await ticks(60)
	check(remote.enter(null,true) and suit.worn and suit.flying,"The suit flies from the handheld");await ticks(70)
	check(player._body_visual.visible and suit._body.layers&screen._eye.cull_mask==0 and player.spring_arm.spring_length==0.0,"He sees his suit fly; the picture is from its helmet")
	stats.player_died.emit();await ticks(3)
	check(not remote.on and not screen.visible and root.get_camera_3d()==player.camera and not suit.worn,"Death ends it at once")
	# Saves.
	check(army.save_state().screen==false or army.save_state().screen==true,"The choice is in the save")
	army.restore_state({"robots":[],"order":"follow","screen":false});check(not remote.by_screen,"It is read back")
	army.restore_state({"robots":[],"order":"follow"});check(remote.by_screen,"An old save starts with the handheld")
	print("Remote screen: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
