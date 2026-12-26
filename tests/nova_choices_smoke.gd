extends SceneTree
## NOVA was not sure what was asked: the other questions stand on the screen as buttons.
var checks := 0
var failures := 0
func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok: failures += 1;push_error("FAIL: "+what)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	root.size = Vector2i(1280,720)
	root.get_node("Inventory").new_game_reset(true)
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player := get_first_node_in_group("player")
	for frame in 2500:
		await process_frame
		if player.restoration_complete: break
	player.get_node("Cinematics").allow = false
	for frame in 60: await process_frame
	var mic: Control = player.get_node("CanvasLayer/NovaMic");var hud: Node = player.get_node("CanvasLayer/CombatHUD");var progress: Node = player.get_node("SurvivalProgression")
	mic.talk.phrases(progress);player.get_node("CanvasLayer/MobileControls").force_show = true
	var heard: PackedStringArray = ["where is water","i need water","where is wood","who is mira","tell me a joke","how to swim"]
	var some: PackedStringArray = mic.talk.choices(heard,"water",progress)
	check(some.size()==3 and some[0]=="where is wood","One button for each other subject, three at most (%s)"%[some])
	mic.ears.raw = "o iz mi ra"
	mic.on = true;mic.ears.near = heard;mic.answer("where is water");mic._choices_left = 9.0;mic.queue_redraw()
	for frame in 3: await process_frame
	check(mic.choices.size()==3 and mic.chips.size()==3,"The buttons are on the screen with the answer (%d, %d)"%[mic.choices.size(),mic.chips.size()])
	var area := Rect2(Vector2.ZERO,mic.size);var apart := true
	for a in mic.chips.size(): for b in a: apart = apart and not mic.chips[a].intersects(mic.chips[b])
	check(apart and mic.chips.all(func(chip: Rect2) -> bool: return area.encloses(chip) and chip.size.y>=46.0),"They are big enough, apart and inside the screen")
	var at: Vector2 = mic.chips[1].get_center()
	check(player.get_node("CanvasLayer/SurvivalHUD").claims_touch(at),"Their touch does not turn the view")
	var tap := InputEventScreenTouch.new();tap.pressed = true;tap.position = at;mic._input(tap)
	check(mic.words=="who is mira" and mic._choices_left<=0.0,"A tap asks that question (%s)"%mic.words)
	check(hud._lines.size()>0 and hud._lines.all(func(line: Dictionary) -> bool: return not "water" in str(line.text).to_lower()),"The wrong answer stops at once")
	check(mic.talk.sounds(progress).get("o iz mi ra","")=="who is mira" and FileAccess.file_exists("user://nova_learned.json"),"She learns how he says it")
	check(load("res://scripts/nova_talk.gd").new().sounds(progress).get("o iz mi ra","")=="who is mira","She still knows it after a restart")
	mic.ears.raw = "ver ist wota";mic.ears.near = heard;mic.ears.guess = "where is water";mic.answer("zzz");mic.ears.guess = "";mic.answer("yes")
	check(mic.talk.learned.get("ver ist wota","")=="where is water","A spoken yes teaches her as well")
	mic.talk.learn("who are you","where is water",progress);check(not mic.talk.learned.has("who are you"),"A real question keeps its meaning")
	mic._choices_left = 0.0
	check(mic.on,"She goes on listening afterwards")
	check(not mic.claims(at),"The buttons are gone then")
	mic.answer("blub");check(mic.choices.size()==3,"Without any answer three questions are offered (%s)"%[mic.choices])
	mic.end();print("NOVA CHOICES: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
