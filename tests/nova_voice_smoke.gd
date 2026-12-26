extends SceneTree
## NOVA never shows a line without her voice, and an answer is never held back.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("_run")
func check(condition: bool, description: String) -> void:
	checks += 1
	if condition: print("PASS: "+description)
	else: failures += 1;push_error("FAIL: "+description)

func _run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.get_node("Inventory").call("new_game_reset",true);root.get_node("Stats").set("enabled",false)
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player := get_first_node_in_group("player") as CharacterBody3D
	for frame in 500:
		await process_frame
		if player.restoration_complete: break
	var hud := player.get_node("CanvasLayer/CombatHUD");var voices: Node = hud.voices;var director := player.get_node("RobotDirector")
	# Lines put together at run time are spoken to the end.
	var whole := func(text: String) -> bool:
		var sum := 0;for piece in text.replace("? ",". ").replace("! ",". ").trim_suffix(".").split(". "): sum += 1
		var got: PackedStringArray = voices.parts("NOVA",text);var spoken := 0.0
		for key in got: spoken += voices.length(key)
		return not got.is_empty() and spoken>text.length()*.042
	for lacks in [["BRING A WEAPON","HEAL FIRST"],["BRING A ROPE FOR THE HOOK"]]: check(whole.call("Something big is asleep here. Not yet. "+director.wishes(PackedStringArray(lacks))),"Giant asleep: %s"%[lacks])
	for lacks in [["BUILD THE EXO SUIT","BRING A RIFLE"],["PUT THE EXO SUIT ON","BRING AMMUNITION","HEAL FIRST"]]: check(whole.call("Not yet. The Warden will crush you like this. "+director.wishes(PackedStringArray(lacks))),"Warden: %s"%[lacks])
	check(voices.parts("NOVA","Their fleet is close. Not yet. Build one robot of your own. Bring a gun or the exo suit. Heal first.").size()==4,"Fleet: every wish has a voice")
	for isle in player.get_node("IslandMissions").ISLANDS: check(voices.parts("NOVA","Good work. I see a signal at %s."%isle).size()==2,"Signal at "+isle)
	var advice: GDScript = load("res://scripts/nova_advice.gd");var mute := 0
	for item in load("res://scripts/item_guide.gd").PURPOSES: mute += int(voices.parts("NOVA",str(load("res://scripts/item_guide.gd").PURPOSES[item])).is_empty())
	for item in load("res://scripts/wild_fruits.gd").KINDS: mute += int(voices.parts("NOVA",str(load("res://scripts/wild_fruits.gd").KINDS[item].fact)).is_empty())
	check(mute==0,"What the panel tells about a thing is read out (%d mute)"%mute)
	# The voice waits for no island: with the engine's loader busy it still comes.
	hud._lines.clear();voices.stop();voices._ready_clips.clear()
	paused = false
	hud.say("NOVA",hud.player.get_node("CanvasLayer/NovaMic").TALK.DEAF)
	var started := -1.0;var seen := -1.0;var clock := Time.get_ticks_msec()
	while Time.get_ticks_msec()-clock<6000 and started<0.0:
		await process_frame
		if seen<0.0 and hud._line_age>.1: seen = Time.get_ticks_msec()-clock
		if voices._player.playing: started = Time.get_ticks_msec()-clock
	check(started>=0.0 and (seen<0.0 or seen+60.0>=started),"Voice starts at %d ms, text at %d ms"%[started,seen])
	# Asked in a boss fight, she answers at once and before what still waits.
	hud._lines.clear();voices.stop();hud._quiet = true
	hud.say("NOVA",load("res://scripts/story_radio.gd").WEAPONS_CALL if "WEAPONS_CALL" in load("res://scripts/story_radio.gd") else "Something big is asleep here. Not yet.")
	hud.say("NOVA",hud.player.get_node("CanvasLayer/NovaMic").TALK.FIGHTING,0.0,true)
	check(hud._lines[0].answer and not hud._held(),"An answer goes first, also in a boss fight")
	hud._lines.remove_at(0);check(hud._held(),"The story keeps quiet there as before")
	# Two silences: she says it aloud before she stops listening.
	hud._lines.clear();var mic := player.get_node("CanvasLayer/NovaMic");mic.on = true;mic._silences = 0
	mic.answer("");check(hud._lines.size()==1 and mic.on,"Nothing heard: she asks aloud")
	mic.answer("");check(hud._lines.size()==2 and not mic.on and not str(hud._lines[1].clip).is_empty(),"Still nothing: she says goodbye aloud")
	check(voices.hush==0.0,"The game is loud again")
	print("%d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
