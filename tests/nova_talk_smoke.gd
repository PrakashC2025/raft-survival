extends SceneTree
## Talking to NOVA: what she understands, that she answers with voiced lines,
## the way to things, the microphone button and, where the library is there,
## the ears themselves (NOVA_EARS_LIB=…/libonnxruntime.so).
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: print("PASS: "+what)
	else: failures += 1;push_error("FAIL: "+what)

const SAID := {
	"okay":"okay","it's okay":"okay","i will do":"will_do","good":"good","good job nova":"praise","thank you so much":"thanks",
	"hello nova":"hello","how are you nova":"how_are_you","i am so lonely":"lonely","tell me a joke":"joke","who are you":"who_nova",
	"what should i do now":"next","where should we go next":"next","nova what do we do now please":"next","where are we now":"where_we",
	"why are we here":"why_here","what happened to the world":"why_here","who is mira":"mira","who is eon":"aeon","where is reef aisle":"isle_reef",
	"where is my raft":"isle_home","how do i fly the suit":"suit","i am hungry":"food","i am thirsty":"water","where can i find metal":"metal",
	"how do i make a spear":"craft","is it safe here":"danger","what time is it":"time","what is this":"this","i'm scared":"scared",
	"what did you say":"again","will we survive":"ending","what is the capital of france":"","i love you nova":"love","be quiet":"bye",
	"how do i kill the big robots":"beat_robots","am i hurt":"state","will it rain today":"weather","good night nova":"tired","are you there nova":"hello",
	"o o k":"okay","'s good":"good","ular good":"good","not good":"","how is my health":"state","where is the volcano":"isle_volcano","can i eat this":"this","yes":"yes","no":"no","i am fine":"fine_me","tell me the story":"why_here",
}

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(1280,720);root.get_node("Inventory").new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player: Node = get_first_node_in_group("player")
	for frame in 3000:
		await process_frame
		if player.restoration_complete: break
	player.get_node("Cinematics").allow = false
	var mic: Control = player.get_node("CanvasLayer/NovaMic");var talk: RefCounted = mic.talk;var progress: Node = player.get_node("SurvivalProgression")
	var voices: Node = player.get_node("CanvasLayer/CombatHUD").voices
	for words in SAID:
		var found: String = talk.find(words,progress)
		check(found==SAID[words],"\"%s\" is understood as %s (%s)"%[words,SAID[words],found])
	var mute := 0;var total := 0
	for id in talk.TOPICS:
		for line in talk.TOPICS[id].say: total += 1;mute += int(voices.find("NOVA",line).is_empty())
	for bank in [talk.LOST,talk.AT_SEA,talk.FAR,talk.HOURS,talk.SKY,talk.MUSINGS,talk.NOW.values(),talk.HERE.values(),talk.WAY.values(),talk.BODY.values(),talk.ALARM.values(),talk.MEANT,[talk.ONCE_MORE,talk.DEAF,talk.WAKING,talk.NO_MIC,talk.FIGHTING,talk.ARROW,talk.BELOW,talk.CALM,talk.LISTED,talk.RECIPE]]:
		for line in bank: total += 1;mute += int(voices.find("NOVA",line).is_empty())
	check(mute==0,"Each of her %d lines has a voice (%d without)"%[total,mute])
	for chapter in progress.CHAPTERS: check(talk.NOW.has(chapter[0]),"She can say the step of "+str(chapter[0]))
	var ears_script: GDScript = load("res://scripts/nova_ears.gd")
	var empty := 0
	for id in talk.TOPICS:
		var told: Dictionary = talk.reply(str(talk.TOPICS[id].ask[0]).trim_prefix("="),player)
		if told.lines.is_empty() or str(told.lines[0]).is_empty(): empty += 1;print("EMPTY ",id)
	check(empty==0,"Every topic gives an answer")
	talk.reply("tell me a joke",player);var one: Array = talk.said.duplicate()
	check(talk.reply("say that again",player).lines==one,"She can say it again")
	check(talk.reply("another joke",player).lines!=one,"The next joke is another one")
	var recipe: Dictionary = talk.reply("how do i make a spear",player)
	check("Spear" in recipe.note and "/" in recipe.note,"A recipe is written down (%s)"%recipe.note)
	check(talk.find("this boss is too strong how do i win",progress)=="beat_robots","The end of a long sentence is the question")
	check(talk.find("i am thirsty where can i find water",progress)=="water","Thirsty is about water, not about metal")
	check(talk.find("the train leaves at half past seven",progress)=="","Other talk is no question for her")
	var names := ["what is this","what is this aeon"]
	check(ears_script._longer(PackedStringArray(["0","-10","1","-30","9"]),names)[0]=="1","The phrase that explains more of the sentence wins")
	check(ears_script._longer(PackedStringArray(["0","-10","1","-190","9"]),names)[0]=="0","But not when it fits much worse")
	var level: int = progress.level;progress.level = 19
	check(talk.find("who is aeon",progress)=="aeon_truth" and talk.find("why are we here",progress)=="why_here_truth","After the truth she tells the truth")
	progress.level = level;check(talk.find("who is aeon",progress)=="aeon","Before it she gives nothing away")
	var forward: Vector3 = -(player.camera as Camera3D).global_basis.z;forward.y = 0;forward = forward.normalized()
	check(talk._way(player,player.global_position+forward*40.0)[0]==talk.WAY.ahead and talk._way(player,player.global_position+forward.rotated(Vector3.UP,PI*.5)*400.0)==[talk.WAY.left,talk.FAR[3]],"She says on which side and how far a thing is")
	player.get_node("CanvasLayer/MobileControls").force_show = true
	for frame in 20: await process_frame
	var overlay: Node = player.get_node("CanvasLayer/SurvivalHUD")
	check(mic.button.has_area() and not mic.button.intersects(overlay._pause_btn_rect) and Rect2(Vector2.ZERO,mic.size).encloses(mic.button),"The microphone sits free in the corner (%s)"%mic.button)
	for wide in [960,1280,1600]:
		root.size = Vector2i(wide,720);for frame in 12: await process_frame
		var unit := clampf(mic.size.y/720.0,.8,1.5);var panel := Rect2(mic.size.x*.5-minf(mic.size.x*.42,520*unit)*.5,16*unit,minf(mic.size.x*.42,520*unit),100*unit);var clash := PackedStringArray()
		if panel.intersects(mic.button): clash.append("panel")
		if overlay._vitals_rect.intersects(mic.button): clash.append("vitals")
		for button in player.get_node("CanvasLayer/MobileControls")._all_buttons: if button.is_visible_in_tree() and button.get_global_rect().intersects(mic.button): clash.append(str(button.name))
		check(clash.is_empty(),"It stays free on a %d x 720 screen (%s) %s"%[wide,clash,mic.button])
	check(overlay.claims_touch(mic.button.get_center()),"Its touch does not turn the view")
	var known: Dictionary = talk.phrases(progress);var lame := PackedStringArray()
	for sound in known: if talk.find(known[sound],progress).is_empty() and not player.get_node("CanvasLayer/NovaMic/Tasks").wants(known[sound]): lame.append(sound)
	check(known.size()>2000 and lame.is_empty(),"Her ears know %d phrases, each with an answer %s"%[known.size(),lame.slice(0,5)])
	var long := known.keys().filter(func(p: String) -> bool: return p.length()>78)
	check(long.is_empty(),"None is too long for the ears %s"%[long.slice(0,3)])
	for words in {"where i can get food":"food","what i have to do now":"next","why we are here":"why_here","how i can beat this boss":"beat_robots","from where i can get wood":"wood","okay i will do it":"will_do","hi nova":"hello"}:
		check(talk.find(words,progress)=={"where i can get food":"food","what i have to do now":"next","why we are here":"why_here","how i can beat this boss":"beat_robots","from where i can get wood":"wood","okay i will do it":"will_do","hi nova":"hello"}[words],"\"%s\" is good enough"%words)
	var unsure: Dictionary = talk.reply("zu bim lo",player,"where is the volcano")
	check(unsure.id=="meant" and "VOLCANO" in unsure.note,"Not sure, she asks back")
	check(talk.reply("yes",player).id=="isle_volcano","... and a yes is enough")
	talk.reply("zu bim lo",player,"where is the volcano");check(talk.reply("no",player).lines==[talk.ONCE_MORE],"... and a no, too")
	mic.on = true;mic._talk_until = 1e9;mic.answer("what should i do now")
	check(player.get_node("CanvasLayer/CombatHUD").talking() and mic.note.length()>0,"A heard question is answered aloud");mic.end()
	if OS.has_environment("NOVA_EARS_LIB"): await ears(mic,talk,progress)
	print("NOVA TALK: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)

func ears(mic: Control, talk: RefCounted, progress: Node) -> void:
	var hearing: Node = mic.ears;hearing.speak("ta-IN" if OS.get_environment("NOVA_EARS_TONGUE")=="ta" else "en-IN");hearing.prepare()
	for frame in 3600:
		await process_frame
		if hearing.loaded: break
		OS.delay_msec(4)
	check(hearing.loaded,"The ears open")
	var folder := OS.get_environment("NOVA_EARS_WAVS");if folder.is_empty(): return
	hearing.known = talk.sounds(progress,hearing.tamil())
	var right := 0;var all := 0;var asked := 0;var spent := 0;var alone := 0;var index := -1
	var every := maxi(1,int(OS.get_environment("NOVA_EARS_EVERY")))
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".wav"): continue
		index += 1
		if index%every!=int(OS.get_environment("NOVA_EARS_FROM")): continue
		var wav := AudioStreamWAV.load_from_file(folder.path_join(file));var pcm := wav.data;var count := pcm.size()/2
		# The way the microphone gives it: stereo at the mixer's rate, in pieces, after a moment of room.
		var step := wav.mix_rate/AudioServer.get_mix_rate();var frames := PackedVector2Array()
		for k in int(AudioServer.get_mix_rate()*.4): frames.append(Vector2.ONE*randf_range(-.0006,.0006))
		for k in int((count-1)/step): var at := k*step;var one := int(at);frames.append(Vector2.ONE*lerpf(pcm.decode_s16(one*2),pcm.decode_s16(one*2+2),at-one)/32768.0)
		for k in int(AudioServer.get_mix_rate()*1.2): frames.append(Vector2.ONE*randf_range(-.0006,.0006))
		var got := [""];var done := [false];hearing.heard.connect(func(text: String) -> void: got[0] = text;done[0] = true,CONNECT_ONE_SHOT)
		hearing.listen(false);var began := Time.get_ticks_msec();var from := 0
		while not done[0] and Time.get_ticks_msec()-began<9000:
			if from<frames.size(): hearing.feed(frames.slice(from,from+3200));from += 3200
			await process_frame;OS.delay_msec(4)
		if from<frames.size() or done[0]: alone += 1
		spent += Time.get_ticks_msec()-began
		var want := file.get_basename().get_slice("-",1).replace("none","");var found: String = talk.find(mic._meant(got[0]) if hearing.tamil() else got[0],progress).trim_suffix("_met");all += 1;right += int(found==want)
		var maybe: String = talk.find(hearing.guess,progress).trim_suffix("_met") if found.is_empty() and not hearing.guess.is_empty() else "";asked += int(found!=want and maybe==want and not want.is_empty())
		print("HEARD %s -> \"%s\" -> %s%s"%[file,got[0],found,"" if found==want else "   <<< "+hearing.guess])
	print("EARS right %d, asks back rightly %d, of %d, %d ms each"%[right,asked,all,spent/maxi(all,1)])
	check(alone==all,"She notices by herself when a sentence is over (%d of %d)"%[alone,all])
	check(right+asked>=all*(.58 if folder.get_file()!="say" else .95),"Spoken sentences are understood (%d and %d by asking, of %d)"%[right,asked,all])
