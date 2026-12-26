extends Control
## The microphone in the top corner. Tap it and talk: NOVA answers aloud and
## goes on listening, like a person next to you, until you are quiet or tap
## again. Works without internet.
const TALK := preload("res://scripts/nova_talk.gd")
const EARS := preload("res://scripts/nova_ears.gd")
const HUSH := -16.0                  # the game grows quiet while she listens
const QUIET_BEFORE_MUSING := 330.0
const CHOOSE := 9.0                  # seconds the other questions stay on the screen
var player: CharacterBody3D
var ears: Node
var talk := TALK.new()
var button := Rect2()
var on := false                      # a conversation is going on
var note := ""                       # what is written under the words
var words := ""                      # what she heard
var _wait_voice := false
var _note_left := 0.0
var _words_left := 0.0
var _clock := 0.0
var _silences := 0
var _alone := 0.0
var _musing := 0
var _missed := ""                    # the bare words behind the last answer
var choices: PackedStringArray = []  # what else he may have asked, as buttons
var chips: Array[Rect2] = []
var _choices_left := 0.0
var _asked := false

func _ready() -> void:
	name = "NovaMic";mouse_filter = Control.MOUSE_FILTER_IGNORE;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player = get_parent().get_parent() as CharacterBody3D
	ears = EARS.new();ears.name = "Ears";add_child(ears)
	ears.ready_to_hear.connect(_open);ears.partly.connect(func(text: String) -> void: words = text;_words_left = 4.0)
	ears.heard.connect(answer);ears.failed.connect(_failed)
	get_tree().on_request_permissions_result.connect(func(which: String, given: bool) -> void:
		if "RECORD_AUDIO" in which and _asked: _asked = false;if given: begin() else: _failed("mic"))
	_musing = Time.get_ticks_usec()%TALK.MUSINGS.size()

func _hud() -> Node: return player.get_node("CanvasLayer/CombatHUD")
func _usable() -> bool:
	var director := player.get_node_or_null("RobotDirector");var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return director!=null and is_instance_valid(director.nova()) and Stats.health>0.0 and not player.build_mode and overlay!=null and not bool(overlay.call("gameplay_input_blocked"))

func _speak(line: String) -> void: _hud().say("NOVA",line,0.0,true)
func begin() -> void:
	if not ears.allowed(): _asked = true;OS.request_permission("android.permission.RECORD_AUDIO");return
	on = true;_silences = 0;words = "";note = "";_choices_left = 0.0;_alone = 0.0
	if ears.loaded: _open()
	else: _speak(TALK.WAKING);ears.prepare()

func end() -> void:
	on = false;_wait_voice = false;words = "";_words_left = 0.0
	if ears.listening: ears.stop()
	_hush(0.0)

## Never an open microphone behind a menu or another app.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT] and on: end()

func _open() -> void:
	if on: _wait_voice = true           # first let her finish her own sentence

func _failed(why: String) -> void:
	end()
	if why=="mic": _speak(TALK.NO_MIC)
	else: _speak(TALK.NO_EARS)

func answer(text: String) -> void:
	_hush(0.0)
	if not on: return
	if text.is_empty():
		_silences += 1
		# Nothing heard: she says so aloud, and before she stops listening she says that too.
		if _silences==1: _speak(TALK.DEAF);_wait_voice = true
		else: _speak(TALK.LATER);end()
		return
	words = text;_words_left = 5.0;_silences = 0
	var director := player.get_node("RobotDirector")
	if director.fighting() and director.robots().any(func(foe: Node3D) -> bool: return foe.global_position.distance_to(player.global_position)<30.0):
		_speak(TALK.FIGHTING);end();return
	# "Yes" to her "did you mean this?": now she knows how he says it.
	var asked: String = talk.asked();var told := _reply(text,ears.guess)
	if not asked.is_empty() and told.get("agreed",false): talk.learn(_missed,asked,player.get_node("SurvivalProgression"))
	_missed = ears.raw
	choices = talk.choices(ears.near,"" if told.id=="meant" else told.id,player.get_node("SurvivalProgression"));_choices_left = 0.0 if choices.is_empty() else CHOOSE
	if told.end: end()
	else: _wait_voice = true

## A tap on one of the other questions is an answer as good as a spoken one.
func pick(index: int) -> void:
	var text := choices[index];talk.learn(_missed,text,player.get_node("SurvivalProgression"));_choices_left = 0.0;chips.clear()
	if ears.listening: ears.stop()
	_hush(0.0);on = true;talk.drop();_hud().hush_answers()
	words = text;_words_left = 5.0;_silences = 0
	if _reply(text,"").end: end()
	else: _wait_voice = true

func _reply(text: String, guess: String) -> Dictionary:
	var director := player.get_node("RobotDirector");var told := talk.reply(text,player,guess)
	note = str(told.note);_note_left = 4.0+note.length()*.07
	for line in told.lines: _speak(str(line))
	if not str(told.follow).is_empty(): player.get_node("CanvasLayer/NovaPointer").follow(told.follow)
	var nova: Node = director.nova()
	if nova!=null and told.id in ["joke","praise","love","good","will_do","hello"]: nova.celebrate(1.6)
	return told

func _hush(db: float) -> void: _hud().voices.hush = db

func _process(delta: float) -> void:
	_clock += delta;_note_left -= delta;_words_left -= delta;_choices_left -= delta
	var usable := _usable();var before := button
	var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	button = Rect2()
	if usable and overlay._pause_btn_rect.has_area() and overlay._vitals_rect.has_area():
		var side: float = overlay._pause_btn_rect.size.x*1.22
		var at := Vector2(overlay._vitals_rect.position.x-side*.68,overlay._vitals_rect.get_center().y)
		# On a less wide screen the talking panel reaches as far as here: go below it.
		var unit := clampf(size.y/720.0,.8,1.5)
		if at.x-side*.5<size.x*.5+minf(size.x*.42,520.0*unit)*.5+6.0: at.y = 128.0*unit+side*.5
		button = Rect2(at-Vector2(side,side)*.5,Vector2(side,side))
	if not usable: _choices_left = 0.0
	if on and not usable: end()
	if on and _wait_voice and ears.loaded and not _hud().talking() and not _hud().voices.speaking():
		_wait_voice = false;_hush(HUSH);ears.known = talk.sounds(player.get_node("SurvivalProgression"));ears.listen()
	# A story line comes in between: she must not listen to herself.
	if on and ears.listening and _hud().voices.speaking(): ears.stop();_hush(0.0);_wait_voice = true
	_muse(delta,usable)
	if button!=before or on or _note_left>-.3 or _words_left>-.3 or _choices_left>-.3: queue_redraw()

## After minutes without a word from anybody she says something by herself.
func _muse(delta: float, usable: bool) -> void:
	if on or _hud().talking() or player.get_node("RobotDirector").fighting(): _alone = 0.0;return
	if not usable or not player.get("restoration_complete")==true: return
	_alone += delta
	if _alone<QUIET_BEFORE_MUSING or player.get_node("RobotDirector").titan()!=null: return
	_alone = -240.0;_hud().say("NOVA",TALK.MUSINGS[_musing%TALK.MUSINGS.size()]);_musing += 1

func _input(event: InputEvent) -> void:
	var at := Vector2.INF
	if event is InputEventScreenTouch and event.pressed: at = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE: at = event.position
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_V and _usable(): at = button.get_center()
	if at!=Vector2.INF and _choices_left>0.0:
		for index in chips.size(): if chips[index].has_point(at): get_viewport().set_input_as_handled();pick(index);return
	if at==Vector2.INF or not button.has_point(at): return
	get_viewport().set_input_as_handled()
	if on: end()
	else: begin()

func claims(at: Vector2) -> bool: return button.has_point(at) or _choices_left>0.0 and chips.any(func(chip: Rect2) -> bool: return chip.has_point(at))

func _draw() -> void:
	chips.clear()
	if not button.has_area(): return
	var at := button.get_center();var r := button.size.x*.5
	var tint := Color(.42,.82,1.0) if not ears.listening else Color(.42,.95,.55)
	draw_circle(at+Vector2(0,2),r+1,Color(0,0,0,.35));draw_circle(at,r,Color(.05,.09,.115,.80))
	draw_arc(at,r-1,0,TAU,40,Color(tint,.85),1.8,true)
	if ears.listening:
		var beat := clampf(ears.loudness*3.0,0.0,1.0)
		draw_arc(at,r+3.0+beat*r*.5,0,TAU,40,Color(tint,.35+.4*beat),2.5,true)
	elif on: draw_arc(at,r+3.0,_clock*4.0,_clock*4.0+1.6,16,Color(tint,.9),2.5,true)
	var w := r*.26
	draw_line(at+Vector2(0,-r*.34),at+Vector2(0,r*.02),tint,w*1.5,true)
	draw_circle(at+Vector2(0,-r*.34),w*.75,tint);draw_circle(at+Vector2(0,r*.02),w*.75,tint)
	draw_arc(at+Vector2(0,-r*.02),r*.38,0,PI,16,tint,2.0,true)
	draw_line(at+Vector2(0,r*.36),at+Vector2(0,r*.58),tint,2.0,true);draw_line(at+Vector2(-r*.2,r*.58),at+Vector2(r*.2,r*.58),tint,2.0,true)
	# Her words stand under the talking panel, on dark glass, in the middle.
	var font := ThemeDB.fallback_font;var px := int(clampf(size.y*.026,14,28));var wide := minf(size.x*.33,620.0);var y := size.y*(.145 if player.get_node("CanvasLayer/MainTask")._shown<=0.0 else .275)
	var top := "LISTENING..." if ears.listening and words.is_empty() else "\u201c"+words+"\u201d" if _words_left>0.0 and not words.is_empty() else ""
	for entry in [[top,Color(.86,.96,1.0),1.0],[note if _note_left>0.0 else "",Color(1,.9,.62),clampf(_note_left,0,1)]]:
		if str(entry[0]).is_empty(): continue
		var area := font.get_multiline_string_size(entry[0],HORIZONTAL_ALIGNMENT_CENTER,wide,px,5)
		draw_style_box(_glass(entry[2]),Rect2((size.x-area.x)*.5-px*.7,y,area.x+px*1.4,area.y+px*.5))
		draw_multiline_string(font,Vector2((size.x-wide)*.5,y+px*1.2),entry[0],HORIZONTAL_ALIGNMENT_CENTER,wide,px,5,Color(entry[1],entry[2]))
		y += area.y+px*.8
	if _choices_left<=0.0: return
	var tall := maxf(px*2.5,46.0);var fade := clampf(_choices_left,0.0,1.0);var widths := [];var all := px*.5*(choices.size()-1)
	for phrase in choices: widths.append(font.get_string_size(phrase.to_upper(),HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+px*2.0);all += widths[-1]
	var column := all>size.x*.5;var x := (size.x-all)*.5
	for index in choices.size():
		var chip := Rect2((size.x-widths[index])*.5 if column else x,y,widths[index],tall);chips.append(chip)
		draw_style_box(_glass(fade*1.2),chip);draw_rect(chip.grow(-1.0),Color(.42,.82,1.0,.55*fade),false,1.5)
		draw_string(font,Vector2(chip.position.x+px,y+tall*.5+px*.36),choices[index].to_upper(),HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(.86,.96,1.0,fade))
		if column: y += tall+px*.35
		else: x += widths[index]+px*.5

var _box: StyleBoxFlat
func _glass(strength: float) -> StyleBoxFlat:
	if _box==null: _box = StyleBoxFlat.new();_box.set_corner_radius_all(8)
	_box.bg_color = Color(.03,.07,.10,.72*strength);return _box
