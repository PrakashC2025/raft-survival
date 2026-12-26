extends Control
## ASK NOVA: a small round button on the left edge (or a tap on NOVA itself)
## opens a compact panel with six choices. The world goes on behind it, the
## controls rest. Escape, Back, X or a tap outside closes it.
const ADVICE := preload("res://scripts/nova_advice.gd")
const OCEAN := preload("res://scripts/ocean_ui.gd")
const TONES := {"good":Color(.42,.95,.55),"bad":Color(1.0,.38,.28),"warn":Color(1.0,.78,.36),"info":Color(.42,.82,1.0)}
const CHOICES := [["next","What should I do now?"],["food","Is this food safe?"],["missing","What am I missing?"],["what","What is this?"],["tapes","Recordings"],["bag","Carry in bag"]]
var player: CharacterBody3D
var button := Rect2()
var _layer: CanvasLayer
var _panel: PanelContainer
var _body: VBoxContainer
var _title: Label
var _text: Label
var _face: Control
var _press := Vector2.INF
var _press_at := 0
var _press_id := -99
var _mouse := Input.MOUSE_MODE_CAPTURED
var _clock := 0.0
var _opened := 0               # the finger that opened it also sends a mouse press

func _ready() -> void:
	name = "NovaPanel";mouse_filter = Control.MOUSE_FILTER_IGNORE;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player = get_parent().get_parent() as CharacterBody3D
func _nova() -> Node3D: return player.get_node("RobotDirector").nova()
func _overlay() -> Node: return player.get_node_or_null("CanvasLayer/SurvivalHUD")
func is_open() -> bool: return is_instance_valid(_layer)
func tapes() -> Node: return player.get_node("Recordings")

func _usable() -> bool:
	return is_instance_valid(_nova()) and Stats.health>0.0 and not player.build_mode and player.get_node("RobotDirector").titan()==null and _overlay()!=null and not bool(_overlay().call("gameplay_input_blocked"))

func _process(delta: float) -> void:
	_clock += delta
	if size!=get_viewport_rect().size: size = get_viewport_rect().size
	var unit := clampf(size.y/720.0,.8,1.35);var side := 54.0*unit
	var before := button
	button = Rect2(Vector2(maxf(12.0,size.y*.022),size.y*.47),Vector2(side,side)) if _usable() else Rect2()
	if button!=before or button.has_area() and _overlay()!=null and player.get_node("CanvasLayer/CombatHUD").mouth("NOVA")>0.0 or fmod(_clock,.5)<delta: queue_redraw()
	if is_open():
		_face.queue_redraw()
		if Stats.health<=0.0: close()

## NOVA's face, drawn small: for the button, the panel and the bag icon.
static func draw_face(canvas: CanvasItem, at: Vector2, r: float, talk: float = 0.0, blink: float = 0.0) -> void:
	for side in [-1.0,1.0]:
		canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(side*r*.32,-r*.66),at+Vector2(side*r*.62,-r*.52),at+Vector2(side*r*.70,-r*1.02)]),Color(.93,.32,.16))
		canvas.draw_arc(at+Vector2(side*r*.95,0),r*.24,0,TAU,18,Color(.80,.84,.85),r*.12,true)
	canvas.draw_circle(at,r*.80,Color(.82,.86,.87))
	canvas.draw_circle(at+Vector2(0,r*.02),r*.64,Color(.02,.045,.06))
	for side in [-1.0,1.0]:
		var eye := at+Vector2(side*r*.27,-r*.06)
		canvas.draw_line(eye-Vector2(0,r*.13*(1.0-blink)),eye+Vector2(0,r*.13*(1.0-blink)),Color(.50,.88,1.0),r*.19,true)
	canvas.draw_line(at+Vector2(-r*.15,r*.32),at+Vector2(r*.15,r*.32),Color(.50,.88,1.0),r*(.05+.16*talk),true)

func _draw() -> void:
	if not button.has_area(): return
	var at := button.get_center();var r := button.size.x*.5
	draw_circle(at+Vector2(0,2),r+1,Color(0,0,0,.35));draw_circle(at,r,Color(.05,.09,.115,.80));draw_arc(at,r-1,0,TAU,40,Color(.42,.82,1.0,.75),1.8,true)
	draw_face(self,at-Vector2(0,r*.12),r*.56,player.get_node("CanvasLayer/CombatHUD").mouth("NOVA"))
	var px := int(clampf(r*.36,9,13))
	draw_string_outline(ThemeDB.fallback_font,at+Vector2(-r,r*.80),"NOVA",HORIZONTAL_ALIGNMENT_CENTER,r*2,px,3,Color(0,0,0,.8))
	draw_string(ThemeDB.fallback_font,at+Vector2(-r,r*.80),"NOVA",HORIZONTAL_ALIGNMENT_CENTER,r*2,px,Color(.86,.96,1.0))

func _on_nova(at: Vector2) -> bool:
	var nova := _nova();var camera := player.camera as Camera3D
	if nova==null or not nova.present() or not _usable() or camera.is_position_behind(nova.global_position): return false
	return at.distance_to(camera.unproject_position(nova.global_position))<clampf(size.y*.30/maxf(1.0,camera.global_position.distance_to(nova.global_position)),30.0,90.0)

## A touch on the button opens at once. A short tap on NOVA opens on release; a
## drag that starts there stays a look around, and only pure taps are taken.
func _input(event: InputEvent) -> void:
	if is_open():
		if event.is_action_pressed("ui_cancel"): get_viewport().set_input_as_handled();close()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_N and _usable(): open();get_viewport().set_input_as_handled();return
	if not event is InputEventScreenTouch and not (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE): return
	var finger: int = event.index if event is InputEventScreenTouch else -2
	if event.pressed:
		if button.has_point(event.position): get_viewport().set_input_as_handled();open();return
		if _on_nova(event.position) and not bool(_overlay().call("claims_touch",event.position)): _press = event.position;_press_at = Time.get_ticks_msec();_press_id = finger
	elif finger==_press_id:
		if event.position.distance_to(_press)<14.0 and Time.get_ticks_msec()-_press_at<260 and _on_nova(event.position): open.call_deferred()
		_press_id = -99

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and is_open(): close()

func open() -> void:
	if is_open() or not _usable(): return
	_opened = Time.get_ticks_msec();GameSettings.release_gameplay_input();_mouse = Input.mouse_mode;Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_layer = CanvasLayer.new();_layer.layer = 58;add_child(_layer)
	var shade := ColorRect.new();shade.color = Color(0,.02,.03,.28);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);_layer.add_child(shade)
	shade.gui_input.connect(func(event: InputEvent): if event is InputEventMouseButton and event.pressed and Time.get_ticks_msec()-_opened>350: close())
	_panel = PanelContainer.new();_panel.theme = OCEAN.theme();_panel.add_theme_stylebox_override("panel",OCEAN.box(Color(.02,.07,.095,.93),Color(.42,.82,1.0,.55),18));_layer.add_child(_panel)
	var unit := clampf(size.y/720.0,.8,1.35)
	_panel.custom_minimum_size = Vector2(minf(470*unit,size.x*.52),0);_panel.position = Vector2(maxf(14.0,size.x*.02),size.y*.09)
	_body = VBoxContainer.new();_body.add_theme_constant_override("separation",int(9*unit));_panel.add_child(_body)
	var top := HBoxContainer.new();top.add_theme_constant_override("separation",int(12*unit));_body.add_child(top)
	_face = Control.new();_face.custom_minimum_size = Vector2(64,58)*unit;top.add_child(_face)
	_face.draw.connect(func():
		var blink := 1.0 if fmod(_clock,3.4)<.12 else 0.0
		draw_face(_face,_face.size*.5,_face.size.y*.46,player.get_node("CanvasLayer/CombatHUD").mouth("NOVA"),blink))
	_title = Label.new();_title.text = "ASK NOVA";_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL;_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART;_title.add_theme_font_size_override("font_size",int(20*unit));_title.add_theme_color_override("font_color",TONES.info);top.add_child(_title)
	var shut := _button("×",close);shut.name = "Close";shut.custom_minimum_size = Vector2(52,48)*unit;top.add_child(shut)
	_text = Label.new();_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART;_text.add_theme_font_size_override("font_size",int(16*unit));_body.add_child(_text)
	_text.custom_minimum_size.x = _panel.custom_minimum_size.x-40.0*unit   # or its first height is a tower
	_menu()

func close() -> void:
	if not is_open(): return
	_layer.queue_free();_layer = null
	player.get_node("CanvasLayer/CombatHUD").voices.stop();Input.mouse_mode = _mouse

func _button(label: String, action: Callable) -> Button:
	var made := Button.new();made.text = label;made.focus_mode = Control.FOCUS_NONE;made.pressed.connect(action)
	made.add_theme_font_size_override("font_size",int(16*clampf(size.y/720.0,.8,1.35)));return made

var _rows: Control
func _clear_rows() -> void:
	if is_instance_valid(_rows): _rows.get_parent().remove_child(_rows);_rows.queue_free()
func _menu() -> void:
	_clear_rows();var unit := clampf(size.y/720.0,.8,1.35)
	if _text.text.is_empty(): _text.text = "I am here. What do you want to know?"
	var grid := GridContainer.new();grid.columns = 2;grid.add_theme_constant_override("h_separation",8);grid.add_theme_constant_override("v_separation",8);_rows = grid;_body.add_child(grid)
	for entry in CHOICES:
		var made := _button(str(entry[1]) if entry[0]!="bag" or not _nova().carried else "Let NOVA out",choose.bind(entry[0]))
		made.name = "Ask_"+str(entry[0]);made.custom_minimum_size = Vector2(0,50)*unit;made.size_flags_horizontal = Control.SIZE_EXPAND_FILL;grid.add_child(made)

func show_answer(answer: Dictionary) -> void:
	_title.text = str(answer.title);_title.add_theme_color_override("font_color",TONES[answer.tone]);_text.text = str(answer.text)
	if GameSettings.nova_sound and not str(answer.line).is_empty(): player.get_node("CanvasLayer/CombatHUD").voices.say("NOVA",str(answer.line)+" "+str(answer.text))
	_panel.reset_size.call_deferred()

func choose(what: String) -> void:
	match what:
		"next": show_answer(ADVICE.next_step(player));player.get_node("CanvasLayer/NovaPointer").follow("story")
		"food": show_answer(ADVICE.food(player))
		"missing": show_answer(ADVICE.missing(player))
		"what": show_answer(ADVICE.what(player))
		"tapes": _tapes()
		"bag":
			if _nova().carried: _nova().let_out();close();return
			var why: String = _nova().stow()
			if why.is_empty(): show_answer({"title":"IN YOUR BAG","text":"I fold up small. Select NOVA in the bag and press USE, or tap my button, to let me out.","tone":"good","line":_nova().STOWED});_menu()
			else: show_answer({"title":"NO ROOM","text":why,"tone":"warn","line":""})

func _tapes() -> void:
	_clear_rows();var unit := clampf(size.y/720.0,.8,1.35);var list: Array = tapes().entries();list.reverse()
	_title.text = "RECORDINGS";_title.add_theme_color_override("font_color",TONES.info);_text.text = "What I kept of our story. Newest first." if not list.is_empty() else "Nothing here. You can bring the deleted ones back."
	var holder := VBoxContainer.new();holder.add_theme_constant_override("separation",8);_rows = holder;_body.add_child(holder)
	var scroll := ScrollContainer.new();scroll.custom_minimum_size = Vector2(0,minf(size.y*.46,58*unit*maxi(1,list.size())));scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED;holder.add_child(scroll)
	var column := VBoxContainer.new();column.size_flags_horizontal = Control.SIZE_EXPAND_FILL;column.add_theme_constant_override("separation",6);scroll.add_child(column)
	for entry in list:
		var row := HBoxContainer.new();column.add_child(row)
		var watch := _button("▶  "+str(entry.title).capitalize() if entry.kind!="film" else "▶  "+str(entry.title),func(): player.get_node("CanvasLayer/CombatHUD").voices.stop();tapes().play(entry))
		watch.alignment = HORIZONTAL_ALIGNMENT_LEFT;watch.clip_text = true;watch.size_flags_horizontal = Control.SIZE_EXPAND_FILL;watch.custom_minimum_size = Vector2(0,50)*unit;row.add_child(watch)
		var drop := _button("Delete",func(): tapes().remove(entry.id);_tapes());drop.custom_minimum_size = Vector2(88,50)*unit;row.add_child(drop)
	var foot := HBoxContainer.new();holder.add_child(foot)
	var back := _button("Back",func(): _title.text = "ASK NOVA";_text.text = "";_menu();_panel.reset_size.call_deferred());back.custom_minimum_size = Vector2(110,48)*unit;foot.add_child(back)
	var again := _button("Bring back deleted (%d)"%tapes().deleted.size(),func(): tapes().restore_all();_tapes());again.disabled = tapes().deleted.is_empty();again.size_flags_horizontal = Control.SIZE_EXPAND_FILL;foot.add_child(again)
	_panel.reset_size.call_deferred()
