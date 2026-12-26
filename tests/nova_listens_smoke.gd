extends SceneTree
## The microphone stays on until it is muted, closes behind the map, works while
## building; NOVA stops when somebody speaks and understands broken English.
var checks := 0
var failures := 0
func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok: failures += 1;push_error("FAIL: "+what)
func _initialize() -> void: run.call_deferred()
func frames(count: int) -> void:
	for frame in count: await process_frame
func run() -> void:
	root.size = Vector2i(1280,720);root.get_node("Inventory").new_game_reset(true)
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player := get_first_node_in_group("player")
	for frame in 2500:
		await process_frame
		if player.restoration_complete: break
	player.get_node("Cinematics").allow = false;player.get_node("CanvasLayer/MobileControls").force_show = true;await frames(60)
	var settings: Node = root.get_node("GameSettings");var mic: Control = player.get_node("CanvasLayer/NovaMic");var hud: Node = player.get_node("CanvasLayer/CombatHUD")
	var overlay: Control = player.get_node("CanvasLayer/SurvivalHUD");var progress: Node = player.get_node("SurvivalProgression");var ears: Node = mic.ears
	for pair in {"where i go":"next","what i do":"next","where me go now":"next","how kill big boss":"beat_robots","me hungry very":"food","water where":"water","how make boat i":"boat","suit how use it":"suit","blood coming heal how":"heal","who that mira girl":"mira","shark come what do":"shark","reload gun how":"weapon"}: pass
	var broken := {"where i go":"next","what i do":"next","where me go now":"next","how kill big boss":"beat_robots","me hungry very":"food","water where":"water","how make boat i":"boat","suit how use it":"suit","blood coming heal how":"heal","who that mira girl":"mira","shark come what do":"shark","reload gun how":"weapon"}
	for text in broken:
		var id: String = mic.talk.find(text,progress);if id.is_empty(): id = mic.talk.hint(text)
		check(id.trim_suffix("_met").trim_suffix("_truth")==broken[text],"\"%s\" is understood as %s (%s)"%[text,broken[text],id])
	# One tap: on, and it stays on.
	mic.begin();check(mic.on and settings.mic_on,"One tap turns the microphone on, and that is kept")
	ears.loaded = true;ears.loading = false;await frames(5);check(ears.listening,"She listens")
	hud._lines.clear();ears.near = PackedStringArray();ears.misfit = 99.0;mic.answer("where is water")
	check(mic.on and hud.talking() and bool(hud._lines[0].answer),"She answers and stays on")
	mic._talk_until = 0.0;hud._lines.clear();mic.answer("la la car");check(not hud.talking() and mic.on,"Noise long after a talk is no question")
	ears.misfit = .8;mic.answer("where is water");check(hud.talking(),"A clear question always is")
	mic._talk_until = 0.0;hud._lines.clear();ears.misfit = 99.0;mic.answer("nova joke");check(hud.talking(),"So is her name")
	# The phone's own recogniser knows better than her ears.
	hud._lines.clear();ears.raw = "wer ay gow nau";ears.near = PackedStringArray(["who is mira"]);ears.misfit = 3.0;ears.readings = PackedStringArray(["wear I go now","where I go now"])
	mic.answer("wear I go now");check(mic.talk.last=="next","Of several readings the one with sense wins (%s)"%mic.talk.last)
	check(mic.talk.sounds(progress).has("wer ay gow nau") and FileAccess.file_exists("user://nova_learned.json"),"Her own ears learn from it")
	ears.readings = PackedStringArray();ears.raw = ""
	# He speaks while she does.
	hud._lines.clear();hud.say("NOVA","Follow my arrow.",0.0,true);hud.say("NOVA","It is far. Take the raft, the boat or the suit.",0.0,true)
	mic._speaking = 1.0;mic._echo = .3;mic._out = .1;ears.guard = true;ears.power = .02
	for frame in 20: mic._out = .1;ears.power = .02;mic._watch(.03)
	check(hud._lines.size()==2,"Her own voice in the microphone does not stop her")
	for frame in 9: ears.power = .3;mic._watch(.03)
	check(hud._lines.is_empty() and not ears.guard,"His voice does, at once")
	hud.say("NOVA","First we make a camp. A fishing rod, a spear, and a fire. Pull in the wood that floats by, then open craft.");hud._lines[0].spoken = true;hud.interrupt()
	check(hud._lines.size()==1 and not hud._lines[0].spoken,"A line of the story waits and is said again")
	hud._lines.clear();hud.hold = false
	# Behind the map the microphone is gone; after it, back.
	await frames(3);check(mic.visible and mic.button.has_area(),"The button is there in play")
	overlay._map_open = true;paused = true;await frames(3);check(not mic.visible and mic.on and not ears.listening,"The map hides it and closes the microphone")
	overlay._map_open = false;paused = false;await frames(5);check(mic.visible and mic.on and ears.listening,"Closing the map opens it again by itself")
	player.build_mode = true;await frames(4);check(mic.button.has_area() and ears.listening,"It works while building");player.build_mode = false
	for frame in 4: await process_frame
	var tap := InputEventScreenTouch.new();tap.pressed = true;tap.position = mic.button.get_center();mic._input(tap)
	check(not mic.on and not settings.mic_on and not ears.listening,"The next tap mutes it, and that is kept too")
	# The speaker beside it: her voice off, her words still written, the microphone as it was.
	mic.begin();await frames(3);var heard: bool = settings.nova_sound;settings.nova_sound = true;hud._lines.clear();hud.voices.stop()
	hud.say("NOVA","Follow my arrow.",0.0,true);hud._speak_line();check(hud.voices.speaking(),"She is heard")
	tap.position = mic.speaker.get_center();mic._input(tap)
	check(mic.speaker.has_area() and not mic.speaker.intersects(mic.button) and not settings.nova_sound and not hud.voices.speaking() and hud.talking(),"One tap: silent at once, the text stays")
	check(mic.on and settings.mic_on and overlay.claims_touch(mic.speaker.get_center()),"The microphone stays on")
	for line in ["Follow my arrow.","சரி, வா போலாம்."]: hud._lines.clear();hud.say("NOVA",line,0.0,true);hud._speak_line();check(hud.talking() and not hud.voices.speaking(),"Only written: "+line)
	hud._lines.clear();hud.say("MIRA",hud.player.get_node("CanvasLayer/NovaMic").TALK.DEAF);check(not hud._dumb("MIRA"),"The others are still heard")
	mic._input(tap);hud._lines.clear();hud.say("NOVA","சரி, வா போலாம்.",0.0,true);hud._speak_line();check(settings.nova_sound and hud.voices.speaking() and hud.voices.after.is_empty(),"The next tap: heard again, her Tamil too")
	settings.nova_sound = heard;mic.mute();hud.voices.stop()
	ears.loaded = false;print("NOVA LISTENS: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
