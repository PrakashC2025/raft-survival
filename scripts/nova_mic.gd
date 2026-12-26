extends Control
## The microphone in the top corner. One tap and NOVA listens all the time, like
## the voice chat of a shooter; the next tap mutes it. The choice is kept. Speak
## while she speaks and she stops, listens and answers. After half a minute
## without talk she only reacts to her name or to a clear question, so the noise
## of a fight is not an order. Works without internet.
const TALK := preload("res://scripts/nova_talk.gd")
const EARS := preload("res://scripts/nova_ears.gd")
const TAMIL := preload("res://scripts/nova_tamil.gd")
const LETTERS := preload("res://scripts/nova_letters.gd")
const HUSH := -16.0                  # the game grows quiet while somebody speaks
const NEAR_TALK := 30.0              # seconds after an answer in which every word is for her
const BREAK := .16                   # seconds of a voice over hers until she stops
const QUIET_BEFORE_MUSING := 330.0
var player: CharacterBody3D
var ears: Node
var talk := TALK.new()
var button := Rect2()
var speaker := Rect2()                # her voice on or off; the microphone has nothing to do with it
var tongues := Rect2()                # TAMIL | ENGLISH, while the microphone is on
var care := Rect2()                   # REPAIR NOVA or CHARGE NOVA, only while she needs it
var on := false                      # not muted
var note := ""                       # what is written under the words
var words := ""                      # what she heard, always in English letters
var tasks: Node                      # reminders, places, lessons, videos
var _note_left := 0.0
var _words_left := 0.0
var _clock := 0.0
var _talk_until := 0.0
var _lost := 0
var _alone := 0.0
var _musing := 0
var _asked := false
var _auto := false
var _away := false                   # another app is in front
var _echo := .35                     # how much of the speaker comes back into the microphone
var _out := 0.0
var _over := 0.0
var _speaking := 0.0
var _broke := -9.0
var _her_words := ""

func _ready() -> void:
	name = "NovaMic";mouse_filter = Control.MOUSE_FILTER_IGNORE;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player = get_parent().get_parent() as CharacterBody3D
	ears = EARS.new();ears.name = "Ears";add_child(ears)
	ears.endless = true
	ears.judge = func(list: PackedStringArray) -> bool:
		var progress := player.get_node("SurvivalProgression")
		for reading in list: if not talk.find(reading,progress).is_empty() or tasks.wants(reading): return true
		return false
	tasks = preload("res://scripts/nova_tasks.gd").new();tasks.name = "Tasks";tasks.player = player;add_child(tasks)
	ears.tongue = GameSettings.nova_speech
	ears.partly.connect(func(text: String) -> void: if near_talk(): words = LETTERS.latin(text);_words_left = 4.0)
	ears.heard.connect(answer);ears.failed.connect(_failed)
	get_tree().on_request_permissions_result.connect(func(which: String, given: bool) -> void:
		if "RECORD_AUDIO" in which and _asked: _asked = false;if given: begin() else: _failed("mic"))
	_musing = Time.get_ticks_usec()%TALK.MUSINGS.size()

func _hud() -> Node: return player.get_node("CanvasLayer/CombatHUD")
func _usable() -> bool:
	var director := player.get_node_or_null("RobotDirector");var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return director!=null and is_instance_valid(director.nova()) and Stats.health>0.0 and overlay!=null and not bool(overlay.call("gameplay_input_blocked"))

func _speak(line: String) -> void: _hud().say("NOVA",line,0.0,true)
func near_talk() -> bool: return _clock<_talk_until
func begin(aloud: bool = true) -> void:
	if not ears.allowed(): _asked = true;OS.request_permission("android.permission.RECORD_AUDIO");return
	on = true;words = "";note = "";_alone = 0.0;_lost = 0
	if aloud:
		if not GameSettings.mic_on: GameSettings.update_setting("mic_on",true)
		_talk_until = _clock+NEAR_TALK
	if not ears.loaded:
		if aloud: _speak(TALK.WAKING)
		ears.prepare()

## TAMIL hears Tamil, Tanglish and English words between them; ENGLISH only that.
func choose(which: String) -> void:
	if GameSettings.nova_speech!=which: GameSettings.update_setting("nova_speech",which)
	note = "NOVA HEARS TAMIL + TANGLISH NOW" if which=="ta-IN" else "NOVA HEARS ENGLISH NOW";_note_left = 4.0;words = ""
	_follow_choice()
func _follow_choice() -> void:
	if ears.tongue==GameSettings.nova_speech or ears.loading or ears.voice or ears.thinking(): return      # never waits for her thread in play
	ears.speak(GameSettings.nova_speech);_lost = 0
	if on: ears.prepare();_talk_until = _clock+NEAR_TALK

func mute() -> void:
	end();_hud().hush_answers()
	if GameSettings.mic_on: GameSettings.update_setting("mic_on",false)

## Her voice off: she says the same things, but they are only written.
func sound(aloud: bool) -> void:
	GameSettings.update_setting("nova_sound",aloud);var voices: Node = _hud().voices
	if not aloud and voices.who=="NOVA": voices.stop()
	note = "NOVA'S VOICE IS ON" if aloud else "NOVA'S VOICE IS OFF · TEXT ONLY";_note_left = 3.0;queue_redraw()

func end() -> void: on = false;words = "";_words_left = 0.0;_rest()

## A menu, the map, another app: the microphone is closed, and opens by itself later.
func _rest() -> void:
	if ears.listening: ears.stop()
	_hud().hold = false;_hush(0.0)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED: hide();if on: _rest()
		NOTIFICATION_UNPAUSED: show()
		NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT: _away = true;if on: _rest()
		NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN: _away = false

func _failed(why: String) -> void:
	end()
	if why=="mic": _speak(TALK.NO_MIC)
	else: _speak(TALK.NO_EARS)

## Out of everything the ears offer, the sentence that makes the most sense.
func _meant(text: String) -> String:
	var progress := player.get_node("SurvivalProgression")
	for reading in ears.readings: if tasks.wants(reading) or not talk.find(reading,progress).is_empty(): return reading
	if tasks.wants(ears.raw) and ears.misfit>EARS.SURE: return ears.raw
	if ears.misfit<EARS.CLEAR and not ears.near.is_empty(): return ears.near[0]
	# Tamil: a phrase that only roughly fits is taken when nothing else is as near.
	# Otherwise she says that she did not get it, which is better than a wrong answer.
	if ears.tamil() and not talk.find(ears.raw,progress).is_empty(): return ears.raw
	if ears.tamil() and ears.readings.is_empty() and ears.misfit<EARS.TA_MAYBE and not ears.near.is_empty() and _one_subject(progress): return ears.near[0]
	for reading in ears.readings: if not talk.hint(reading).is_empty(): return reading
	if not talk.find(text,progress).is_empty(): return text
	if near_talk() and not ears.tamil() and ears.misfit<EARS.MAYBE and not ears.near.is_empty(): return ears.near[0]
	return text

func _one_subject(progress: Node) -> bool:
	var first: String = talk.find(ears.near[0],progress)
	for other in ears.near: if talk.find(other,progress)!=first: return false
	return true

## He speaks, takes a breath and goes on: what he said before belongs to it.
const JOIN := 1.7                    # seconds she waits after "and ..."
const REGRET := 2.6                  # breaking in this soon means he was not done
var _held := ""
var _held_left := 0.0
var _before := {}                    # the last question: text, id, first line, when

func answer(text: String) -> void:
	_hush(0.0);_hud().hold = false
	if not on or text.is_empty() and ears.readings.is_empty(): return
	var best := _meant(text)
	if not _held.is_empty(): best = _held+" "+best;_held = "";ears.readings = PackedStringArray([best])
	if near_talk() and TAMIL.trails(best) and _held_left<=0.0:
		_held = best;_held_left = JOIN;words = LETTERS.latin(best)+" ...";_words_left = JOIN+1.0;return
	_held_left = 0.0;_answer(best,text)

func _answer(meant: String, text: String) -> void:
	var progress := player.get_node("SurvivalProgression")
	var order: bool = tasks.wants(meant)
	var id: String = "task" if order else talk.find(meant,progress)
	# He broke in at once: he had only taken a breath. Both halves are one sentence,
	# or two questions, and then both get their answer.
	var hasty: bool = _broke>float(_before.get("at",-99.0)) and _broke-float(_before.get("at",-99.0))<REGRET
	var too := ""
	if hasty and id.is_empty():
		var whole: String = str(_before.text)+" "+meant
		if not talk.find(whole,progress).is_empty(): meant = whole;id = talk.find(whole,progress)
	elif hasty and id not in talk.SOCIAL and id not in ["bye","again","why"] and str(_before.id) not in talk.SOCIAL and _before.id!=id: too = str(_before.line)
	if id.is_empty(): id = talk.hint(meant)
	var said_all: String = (text+" "+ears.raw+" "+" ".join(ears.readings)).to_lower()
	# Her own voice out of the speaker is not an answer.
	if _clock-_broke<8.0 and _is_hers(ears.raw if not ears.raw.is_empty() else text): return
	if not near_talk() and not "nova" in said_all and not "நோவ" in said_all:
		var clear: bool = " " in meant and not id.is_empty() and (ears.misfit<1.5 or not ears.readings.is_empty())
		if not clear: words = "";return
	# The sentence she understood, as he would type it. A raw guess that means
	# nothing is not shown as if he had said it.
	words = LETTERS.latin(meant) if not id.is_empty() or not ears.readings.is_empty() else "";_words_left = 5.0
	TAMIL.lately = TAMIL.script(meant) or TAMIL.spoken(meant)
	if id.is_empty():
		_lost += 1
		if _lost>2: _talk_until = 0.0;return       # it is not meant for her
	else:
		_lost = 0
		# What the phone understood teaches her own ears, which are faster.
		if not ears.readings.is_empty() and ears.misfit>EARS.SURE: talk.learn(ears.raw,talk.phrase_of(id) if id!="task" else meant if meant in tasks.SAID else "",progress)
	var director := player.get_node("RobotDirector");var told: Dictionary = {}
	var nova: Node = director.nova()
	if nova!=null and nova.mute(): told = {"id":"broken","lines":[],"note":nova.need(),"follow":"","end":false}
	if told.is_empty(): told = tasks.handle(meant,talk)
	if told.has("again"): meant = str(told.again);told = {}
	if told.is_empty(): told = talk.reply(meant,player)
	note = str(told.note);_note_left = 4.0+note.length()*.07;_her_words = " ".join(told.lines).to_lower()
	_before = {"text":meant,"id":str(told.id),"line":str(told.lines[0]) if not told.lines.is_empty() else "","at":_clock}
	_hud().hush_answers()
	if not too.is_empty(): _speak(too)
	for line in told.lines: _speak(str(line))
	if told.id=="call_suit": player.get_node("ExoSuit").call_suit()
	if not str(told.follow).is_empty(): player.get_node("CanvasLayer/NovaPointer").follow(told.follow)
	if nova!=null and told.id in ["joke","praise","love","good","will_do","hello"]: nova.celebrate(1.6)
	_talk_until = 0.0 if told.end else _clock+NEAR_TALK

func _is_hers(text: String) -> bool:
	var heard := text.to_lower().split(" ",false);var same := 0
	if heard.size()<3: return false
	for word in heard: same += int(word in _her_words)
	return same>=heard.size()*.75

func _hush(db: float) -> void: _hud().voices.hush = db

func _process(delta: float) -> void:
	_clock += delta;_note_left -= delta;_words_left -= delta
	var usable := _usable();var before := button
	var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	button = Rect2();speaker = Rect2();care = Rect2();tongues = Rect2()
	if usable and overlay._pause_btn_rect.has_area() and overlay._vitals_rect.has_area():
		var side: float = overlay._pause_btn_rect.size.x*1.22
		var at := Vector2(overlay._vitals_rect.position.x-side*.68,overlay._vitals_rect.get_center().y)
		# On a less wide screen the talking panel reaches as far as here: go below it.
		var unit := clampf(size.y/720.0,.8,1.5)
		if at.x-side*1.6<size.x*.5+minf(size.x*.42,520.0*unit)*.5+6.0: at.y = 128.0*unit+side*.5
		button = Rect2(at-Vector2(side,side)*.5,Vector2(side,side))
		speaker = Rect2(at-Vector2(side*1.55,side*.44),Vector2(side,side)*.88)
		if on: tongues = Rect2(button.position+Vector2(-side*.75,side*1.20),Vector2(side*2.5,side*.50))
		var mate: Node = player.get_node("RobotDirector").nova()
		if mate!=null and not mate.carried and (mate.mute() or mate.charge<.12): care = Rect2(button.position+Vector2(-side*.55,side*(1.80 if on else 1.18)),Vector2(side*2.1,side*.62))
	if on and not usable or _away:
		if ears.listening: _rest()
	elif on: _listen(delta)
	elif GameSettings.mic_on and not _auto and usable and _clock>5.0 and player.get("restoration_complete")==true:
		_auto = true;if ears.allowed(): begin(false)
	_muse(delta,usable)
	if button!=before or on or care.has_area() or tasks.film.on() or _note_left>-.3 or _words_left>-.3: queue_redraw()

func _listen(delta: float) -> void:
	_follow_choice()
	if _held_left>0.0 and not ears.voice and not ears.thinking():
		_held_left -= delta
		if _held_left<=0.0: var whole := _held;_held = "";ears.readings = [];_answer(whole,whole)
	var hud := _hud();var speaking: bool = hud.voices.speaking()
	if not ears.loaded: return
	if not ears.listening: ears.known = talk.sounds(player.get_node("SurvivalProgression"),ears.tamil());ears.guard = speaking;ears.wants_live = near_talk() and not player.get_node("RobotDirector").fighting();ears.listen()
	var fighting: bool = player.get_node("RobotDirector").fighting()
	ears.glance = EARS.GLANCE if near_talk() and not fighting else 3.0
	if speaking and near_talk(): _talk_until = maxf(_talk_until,_clock+NEAR_TALK)
	_speaking = _speaking+delta if speaking else 0.0
	if ears.guard and speaking: _watch(delta)
	elif not speaking and ears.guard: ears.guard = false;_over = 0.0
	elif speaking and not ears.guard and not ears.voice: ears.guard = true;_over = 0.0
	hud.hold = ears.voice or ears.thinking()
	_hush(HUSH if ears.voice else HUSH*.35 if near_talk() and not fighting else 0.0)

## She speaks and the microphone hears her too. How loud that is, she learns from
## her own voice; what is clearly louder is somebody who breaks in.
func _watch(delta: float) -> void:
	_out = maxf(db_to_linear(maxf(AudioServer.get_bus_peak_volume_left_db(0,0),AudioServer.get_bus_peak_volume_right_db(0,0))),_out*exp(-delta*4.0))
	var level: float = ears.power
	if level<=0.0: return
	var back := level/maxf(_out,.02)
	if _speaking<.45: _echo = maxf(_echo*.93,back);return
	if back<_echo*1.6: _echo = lerpf(_echo,back,.03)
	_over = _over+delta if level>maxf(.007,_out*_echo*2.0+.003) else maxf(0.0,_over-delta*1.5)
	if _over>BREAK: break_in()

func break_in() -> void:
	_over = 0.0;_broke = _clock;ears.break_in();_hud().interrupt();_hud().hold = true
	_talk_until = _clock+NEAR_TALK

## After minutes without a word from anybody she says something by herself.
func _muse(delta: float, usable: bool) -> void:
	if near_talk() or ears.voice or _hud().talking() or player.get_node("RobotDirector").fighting(): _alone = 0.0;return
	if not usable or not player.get("restoration_complete")==true: return
	_alone += delta
	if _alone<QUIET_BEFORE_MUSING or player.get_node("RobotDirector").titan()!=null: return
	_alone = -240.0;_hud().say("NOVA",TALK.MUSINGS[_musing%TALK.MUSINGS.size()]);_musing += 1

func _input(event: InputEvent) -> void:
	var at := Vector2.INF
	if event is InputEventScreenTouch and event.pressed: at = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE: at = event.position
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_V and _usable(): at = button.get_center()
	if at!=Vector2.INF and care.has_point(at):
		get_viewport().set_input_as_handled();var mate: Node = player.get_node("RobotDirector").nova()
		if mate!=null: note = mate.mend();_note_left = 6.0
		return
	if at!=Vector2.INF and tongues.grow(6).has_point(at):
		get_viewport().set_input_as_handled();choose("ta-IN" if at.x<tongues.get_center().x else "en-IN");return
	if at!=Vector2.INF and speaker.has_point(at): get_viewport().set_input_as_handled();sound(not GameSettings.nova_sound);return
	if at==Vector2.INF or not button.has_point(at): return
	get_viewport().set_input_as_handled()
	if on: mute()
	else: begin()

func _draw() -> void:
	if not button.has_area(): return
	var at := button.get_center();var r := button.size.x*.5
	var tint := Color(.42,.95,.55) if on else Color(.80,.84,.88)
	draw_circle(at+Vector2(0,2),r+1,Color(0,0,0,.35));draw_circle(at,r,Color(.05,.09,.115,.80))
	draw_arc(at,r-1,0,TAU,40,Color(tint,.85),1.8,true)
	if ears.listening:
		var beat := clampf(ears.loudness*3.0,0.0,1.0)
		draw_arc(at,r+3.0+beat*r*.5,0,TAU,40,Color(tint,.35+.4*beat),2.5,true)
	elif on and not ears.loaded: draw_arc(at,r+3.0,_clock*4.0,_clock*4.0+1.6,16,Color(tint,.9),2.5,true)
	var w := r*.26
	draw_line(at+Vector2(0,-r*.34),at+Vector2(0,r*.02),tint,w*1.5,true)
	draw_circle(at+Vector2(0,-r*.34),w*.75,tint);draw_circle(at+Vector2(0,r*.02),w*.75,tint)
	draw_arc(at+Vector2(0,-r*.02),r*.38,0,PI,16,tint,2.0,true)
	draw_line(at+Vector2(0,r*.36),at+Vector2(0,r*.58),tint,2.0,true);draw_line(at+Vector2(-r*.2,r*.58),at+Vector2(r*.2,r*.58),tint,2.0,true)
	if not on:                                   # muted: a red stroke across
		draw_line(at+Vector2(-r,-r)*.52,at+Vector2(r,r)*.52,Color(0,0,0,.7),6.0,true);draw_line(at+Vector2(-r,-r)*.52,at+Vector2(r,r)*.52,Color(1,.36,.32),3.0,true)
	_draw_speaker()
	var nova_now: Node = player.get_node("RobotDirector").nova()
	if nova_now!=null:                           # her battery, a thin line under the microphone
		var level: float = nova_now.charge;var from := at+Vector2(-r*.62,r+6.0);var broken: bool = nova_now.mute()
		draw_line(from,from+Vector2(r*1.24,0),Color(0,0,0,.55),5.0,true)
		draw_line(from,from+Vector2(r*1.24*level,0),Color(1,.36,.32) if broken or level<.12 else Color(.42,.95,.55),3.0,true)
	if tongues.has_area():                       # what he speaks: one tap on the other changes it
		var type := ThemeDB.fallback_font;var tall := int(tongues.size.y*.50);var half := Vector2(tongues.size.x*.5,tongues.size.y)
		draw_style_box(_glass(1.1),tongues)
		for index in 2:
			var part := Rect2(tongues.position+Vector2(half.x*index,0),half);var mine: bool = (GameSettings.nova_speech=="ta-IN")==(index==0)
			if mine: draw_rect(part.grow(-2),Color(.42,.95,.55,.28))
			draw_string(type,Vector2(part.position.x,part.get_center().y+tall*.36),"TAMIL" if index==0 else "ENGLISH",HORIZONTAL_ALIGNMENT_CENTER,half.x,tall,Color(.92,1,.95) if mine else Color(.62,.70,.74))
	if care.has_area():
		var type := ThemeDB.fallback_font;var tall := int(care.size.y*.44);var name_it := "REPAIR NOVA" if nova_now.mute() and nova_now.strain>=1.0 else "CHARGE NOVA"
		draw_style_box(_glass(1.25),care);draw_rect(care,Color(1,.55,.30,.55+.3*sin(_clock*4.0)),false,2.0)
		draw_string(type,Vector2(care.position.x,care.get_center().y+tall*.36),name_it,HORIZONTAL_ALIGNMENT_CENTER,care.size.x,tall,Color(1,.88,.74))
	if tasks.film.on():                          # it runs: a red light and how long
		var type := ThemeDB.fallback_font;var tall := int(r*.62);var line := "REC %d:%02d"%[int(tasks.film.seconds)/60,int(tasks.film.seconds)%60];var left := at+Vector2(-r*3.3-type.get_string_size(line,0,-1,tall).x,tall*.36)
		draw_string_outline(type,left,line,0,-1,tall,5,Color(0,0,0,.6));draw_string(type,left,line,0,-1,tall,Color(1,.9,.88))
		draw_circle(left+Vector2(-tall*.55,-tall*.34),tall*.26,Color(1,.22,.18,.55+.45*sin(_clock*5.0)))
	# Her words stand under the talking panel, on dark glass, in the middle.
	var font := ThemeDB.fallback_font;var px := int(clampf(size.y*.026,14,28));var wide := minf(size.x*.33,620.0);var y := size.y*(.145 if player.get_node("CanvasLayer/MainTask")._shown<=0.0 else .275)
	var top := "LISTENING..." if ears.voice and near_talk() and words.is_empty() else "\u201c"+words+"\u201d" if _words_left>0.0 and not words.is_empty() else ""
	for entry in [[top,Color(.86,.96,1.0),1.0],[note if _note_left>0.0 else "",Color(1,.9,.62),clampf(_note_left,0,1)]]:
		if str(entry[0]).is_empty(): continue
		var area := font.get_multiline_string_size(entry[0],HORIZONTAL_ALIGNMENT_CENTER,wide,px,5)
		draw_style_box(_glass(entry[2]),Rect2((size.x-area.x)*.5-px*.7,y,area.x+px*1.4,area.y+px*.5))
		draw_multiline_string(font,Vector2((size.x-wide)*.5,y+px*1.2),entry[0],HORIZONTAL_ALIGNMENT_CENTER,wide,px,5,Color(entry[1],entry[2]))
		y += area.y+px*.8

func _draw_speaker() -> void:
	var at := speaker.get_center();var r := speaker.size.x*.5;var loud: bool = GameSettings.nova_sound;var tint := Color(.42,.82,1.0) if loud else Color(.80,.84,.88)
	draw_circle(at+Vector2(0,2),r+1,Color(0,0,0,.35));draw_circle(at,r,Color(.05,.09,.115,.80));draw_arc(at,r-1,0,TAU,40,Color(tint,.85),1.8,true)
	var box := PackedVector2Array()
	for p in [Vector2(-.52,-.17),Vector2(-.30,-.17),Vector2(-.02,-.42),Vector2(-.02,.42),Vector2(-.30,.17),Vector2(-.52,.17)]: box.append(at+p*r)
	draw_colored_polygon(box,tint)
	if loud:
		for wave in 2: draw_arc(at+Vector2(r*.02,0),r*(.26+.22*wave),-.8,.8,12,tint,2.0,true)
	else:
		draw_line(at+Vector2(-r,-r)*.52,at+Vector2(r,r)*.52,Color(0,0,0,.7),6.0,true);draw_line(at+Vector2(-r,-r)*.52,at+Vector2(r,r)*.52,Color(1,.36,.32),3.0,true)

var _box: StyleBoxFlat
func _glass(strength: float) -> StyleBoxFlat:
	if _box==null: _box = StyleBoxFlat.new();_box.set_corner_radius_all(8)
	_box.bg_color = Color(.03,.07,.10,.72*strength);return _box
