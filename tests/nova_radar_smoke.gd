extends SceneTree
## NOVA's radar and the quiet music.
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: print("PASS: "+what)
	else: failures += 1;push_error("FAIL: "+what)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(1280,592);root.get_node("Inventory").new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player: Node = get_first_node_in_group("player")
	for frame in 3000:
		await process_frame
		if player.restoration_complete: break
	player.get_node("Cinematics").allow = false;player.get_node("CanvasLayer/MobileControls").force_show = true
	var radar: Control = player.get_node("CanvasLayer/NovaRadar");var progress: Node = player.get_node("SurvivalProgression");var director: Node = player.get_node("RobotDirector")
	for frame in 20: await process_frame
	check(not radar.dial.has_area(),"No radar before the islands chapter")
	var index := 0
	for i in progress.CHAPTERS.size(): if progress.CHAPTERS[i][0]==radar.FROM: index = i
	progress.level = index+2
	for frame in 10: await process_frame
	check(radar.dial.has_area(),"The radar wakes with the islands")
	var controls: Node = player.get_node("CanvasLayer/MobileControls")
	for item in ["Scrap Rifle"]: root.get_node("Inventory").add(item,1);player.get_node("SurvivalServices").equip_owned(item)
	for frame in 10: await process_frame
	var clash := PackedStringArray()
	for button in controls._all_buttons: if button.is_visible_in_tree() and button.get_global_rect().intersects(radar.dial): clash.append(str(button.name))
	check(clash.is_empty() and not radar.dial.intersects(player.get_node("CanvasLayer/NovaPanel").button),"It covers no button (%s, %s)"%[radar.dial,clash])
	var foe: Node3D = director.spawn("Skimmer",player.global_position+Vector3(30,6,0))
	radar.scan();check(radar.blips.any(func(b: Dictionary) -> bool: return b.node==foe and b.tint==radar.RED),"A machine is a red point")
	foe.global_position += Vector3(200,0,0);radar.scan();check(not radar.blips.any(func(b: Dictionary) -> bool: return b.node==foe),"Too far away it is gone");foe.queue_free()
	var thing := Node3D.new();thing.add_to_group("message_bottle");current_scene.add_child(thing);thing.global_position = player.global_position+Vector3(0,0,-20)
	for frame in 3: await process_frame
	director._fight_quiet = 99.0;radar.scan();check(radar.blips.any(func(b: Dictionary) -> bool: return b.still),"An unknown thing is a yellow point")
	var hud: Node = player.get_node("CanvasLayer/CombatHUD");hud._lines.clear();hud.voices.stop()
	for frame in 600:
		await process_frame
		if not hud.talking(): break
	director._fight_quiet = 99.0;radar._wait = 0.0;radar._tell();check(hud.talking() and radar._wait>100.0,"She says that she found something, and not again soon")
	for line in radar.FOUND: check(not hud.voices.find("NOVA",line).is_empty(),"Spoken: "+line.left(30))
	var music: Node = player.get_node("QuietMusic")
	for mood in music.PIECES: check(ResourceLoader.exists(music.PIECES[mood]),"Piece for "+mood)
	director._fight_quiet = 0.0;check(music.wanted()=="fight","Machines near: the pulse");director._fight_quiet = 99.0;check(music.wanted() in ["day","night","deep"],"Quiet: a quiet piece")
	music.mood = music.wanted();music._held = 0.0;music._next = 1.0
	for frame in 240: await process_frame
	check(music._player.playing and music._player.volume_db<=-20.0,"It plays, and quietly (%.0f dB)"%music._player.volume_db)
	var cores: Control = player.get_node("CanvasLayer/DataCores");var tapes: Node = player.get_node("Recordings")
	cores.scout_down(player.global_position+Vector3(3,4,0));check(is_instance_valid(cores.chip),"The first scout drops its memory")
	for frame in 400:
		await process_frame
		if tapes.cores>0: break
	check(tapes.cores==1 and tapes.entries().any(func(e: Dictionary) -> bool: return e.id=="core:0"),"It comes to the hand and is kept with the recordings")
	for frame in 3: await process_frame
	check(cores.card.has_area(),"NOVA projects its picture")
	cores.open();check(paused and tapes.playing(),"A tap plays it on the whole screen and the world waits")
	for frame in 30: await process_frame
	check(tapes.screen._clock>.2,"The recording runs while the world waits")
	tapes.screen._close();for frame in 4: await process_frame
	check(not paused and not tapes.playing(),"Afterwards the world goes on")
	var kept: Dictionary = tapes.save_state();tapes.cores = 0;tapes.restore_state(kept);check(tapes.cores==1,"It is saved")
	tapes.restore_state({"deleted":[]});check(tapes.cores==0,"An older save is fine");tapes.restore_state(kept)
	var mute := 0
	for part in tapes.CORES: for line in part[1]: mute += int(hud.voices.find("NOVA",line).is_empty())
	check(mute==0 and not hud.voices.find("NOVA",cores.FOUND).is_empty() and not hud.voices.find("NOVA",cores.READY).is_empty(),"All of it is spoken (%d without)"%mute)
	print("NOVA RADAR: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
