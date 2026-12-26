extends "land_building_smoke.gd"
## Dolphins leap and play, sea events run and end, schools behave like schools,
## the water sounds come from recordings and nothing thumps.
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.get_node("Inventory").new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete: break
	var sea = get_first_node_in_group("underwater_world")
	for unused in 3000:
		await process_frame
		if sea.prepared: break
	player.get_node("RobotDirector").set_process(false);player.get_node("Cinematics").allow = false
	var life: Node3D = get_first_node_in_group("sea_life")
	check(life!=null,"The sea has its own life in the world")
	life.set_process(false);life.prepare()
	var nodes := get_node_count();life.prepare()
	check(get_node_count()==nodes,"Preparing twice builds nothing twice")
	player.set_physics_process(false);player.global_position = Vector3(60,-3,-140);player.is_swimming = true
	player.camera.global_position = player.global_position
	check(life.call_pod(),"A pod of dolphins comes")
	var highest := -99.0;var leapt := false;var steepest := 0.0;var last: Vector3 = life.pod[0].vel;var closest := 99.0
	for step in 1500:
		life._process(1.0/30.0)
		for one in life.pod:
			highest = maxf(highest,one.at.y);leapt = leapt or one.air;closest = minf(closest,one.at.distance_to(player.global_position))
			if not is_finite(one.at.x): check(false,"Dolphins stay in the world");break
		steepest = maxf(steepest,(life.pod[0].vel-last).length());last = life.pod[0].vel
		player.camera.global_position = player.global_position
	check(leapt and highest>.8 and highest<4.5,"Dolphins leap clear of the water and fall back (%.1f m)"%highest)
	check(closest>.8,"They never swim through the player (%.1f m)"%closest)
	for kind in ["bait_ball","whale","glow","spawning","seep","tremor","brine"]:
		if life.event!="": life.finish()
		check(life.start(kind,Vector3(60,-5,-155)) and life.event==kind,"Event starts: "+kind)
		check(not life.start("whale"),"Only one event at a time")
		var length: float = life._left
		for step in int(length*10.0)+10:
			life._process(.1)
			if life.event=="": break
		check(life.event=="","Event ends by itself: "+kind)
	check(life._event_wait>=60.0,"A long quiet follows each event")
	life._settle()
	var placed := 0
	for at in life._jelly_at: placed += int(at.y>-9000.0)
	check(placed>3,"Jellyfish drift near a diver (%d)"%placed)
	check(life.residents.all(func(one): return one.visitor),"Eels and anglers are visitors, never saved")
	var school: Node3D = null
	for one in get_nodes_in_group("underwater_shoal"):
		if school==null or one.global_position.distance_to(Vector3(140,-8,80))<school.global_position.distance_to(Vector3(140,-8,80)): school = one
	school.set_process(false);player.global_position = school.global_position+Vector3(0,40,0)
	for step in 240: school._time += .033;school._centre += school._forward*.036;school._swim(.033)     # its middle travels, as in the game
	var nearest := 99.0;var alike := 0.0
	for a in school.COUNT:
		alike += school._vel[a].normalized().dot(school._forward)
		for b in a: nearest = minf(nearest,school._at[a].distance_to(school._at[b]))
	check(nearest>.12,"Fish in a school keep apart (%.2f m)"%nearest)
	check(alike/school.COUNT>.35,"A calm school mostly shares one heading (%.2f)"%(alike/school.COUNT))
	var before: float = school._vel[0].length();school.alarm()
	player.global_position = school.global_position+school._centre+Vector3(0,.5,2)
	for step in 12: school._time += .033;school._swim(.033)
	var fastest := 0.0
	for velocity in school._vel: fastest = maxf(fastest,velocity.length())
	check(fastest>2.0 and fastest>before,"A frightened school bolts (%.1f m/s)"%fastest)
	var audio: GDScript = load("res://scripts/contact_audio.gd")
	for bank in ["entry","dive"]:
		var sounds: Array = audio.ACTION.get(bank,audio.BANK.get(bank,[]))
		check(sounds.size()==3 and sounds.all(func(one): return one.resource_path.contains("water_entry")),"Going into the water uses the recorded splashes: "+bank)
	player.is_swimming = true;player._fall_into_water = -9.0;player._ears_under = false
	player._update_movement_audio(.016,false,false)
	check(player._entry_audio.playing and player._entry_audio.stream.resource_path.contains("water_entry"),"A jump into the sea plays the splash on its own voice")
	player._swim_audio_clock = 0.0;player.velocity = Vector3(2,0,0);player._update_movement_audio(.05,true,false)
	check(player._entry_audio.playing,"A swimming stroke does not cut the splash short")
	print("SEA LIFE: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
