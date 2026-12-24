extends CanvasLayer
## The control-room console and the data logs of the secret lab.
const UI := preload("res://scripts/ocean_ui.gd")
const GOLD := Color("dfbd78")
const FADED := Color("91aebb")
const SIZE := Vector2(1120,660)
## group, title, one-line explanation, [choice, button text]
const SECTIONS := [
	["weather","WEATHER","Change the sky over the whole sea.",[["clear","CLEAR"],["rain","RAIN"],["storm","STORM"]]],
	["time","TIME OF DAY","Move the clock forward to this hour.",[["morning","MORNING"],["noon","NOON"],["sunset","SUNSET"],["night","NIGHT"]]],
	["sea","SEA","Set how high the waves are. It stays.",[["calm","CALM"],["medium","MEDIUM"],["rough","ROUGH"]]],
	["stand","MACHINE SIGNAL","Quiet the robots for a day, or call them for loot.",[["","STAND DOWN"],["wave","CALL A WAVE"]]],
	["scan","SATELLITE AND DRONE","Find buried treasure, or drop a crate by your raft.",[["","SCAN"],["drone","SEND DRONE"]]],
	["nova","NOVA LINK","Ask NOVA what to do next.",[["","ASK NOVA"]]],
]
var lab: Node
var panel: PanelContainer
var status: Label
var buttons: Array[Dictionary] = []
var _body: VBoxContainer
var _title: Label
var _console := false
var _tick := 0.0

func _ready() -> void:
	layer = 14
	var shade := ColorRect.new()
	shade.color = Color(.008,.02,.03,.86)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	panel = PanelContainer.new()
	panel.theme = UI.theme()
	panel.add_theme_stylebox_override("panel",UI.box(Color("091e2a"),Color("789194"),20))
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(_label("AEON LAB  /  SITE 7",15,GOLD))
	_title = _label("",30,UI.TEXT)
	titles.add_child(_title)
	var close_button := _button("CLOSE",Vector2(190,60))
	close_button.name = "Close"
	close_button.pressed.connect(close)
	header.add_child(close_button)
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation",10)
	column.add_child(_body)
	status = _label("",20,UI.AQUA)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(SIZE.x-60,56)
	column.add_child(status)
	get_viewport().size_changed.connect(fit)
	hide()

func _label(value: String,size: int,color: Color) -> Label:
	var node := Label.new()
	node.text = value
	node.add_theme_font_size_override("font_size",size)
	node.add_theme_color_override("font_color",color)
	return node

func _button(value: String,size: Vector2) -> Button:
	var node := Button.new()
	node.text = value
	node.custom_minimum_size = size
	node.add_theme_font_size_override("font_size",20)
	return node

func fit() -> void:
	if panel == null: return
	var view := get_viewport().get_visible_rect().size
	var factor := minf((view.x-24)/SIZE.x,(view.y-24)/SIZE.y)
	panel.size = SIZE
	panel.scale = Vector2.ONE*factor
	panel.position = (view-panel.size*factor)*.5

func _open(title: String) -> void:
	for child in _body.get_children(): child.free()
	buttons.clear()
	_title.text = title
	status.text = ""
	show()
	fit()
	GameSettings.release_gameplay_input()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	if not visible: return
	hide()
	_console = false
	GameSettings.release_gameplay_input()
	if not get_tree().paused and not GameSettings.is_open: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func open_log(title: String,text: String) -> void:
	_console = false
	_open(title)
	var words := _label(text,30,UI.TEXT)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.x = SIZE.x-80
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body.add_child(words)

func open_console() -> void:
	_console = true
	_open("Control the world")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",10)
	_body.add_child(grid)
	var bosses: Array = lab.bosses()
	for section in SECTIONS:
		var card := PanelContainer.new()
		var style := UI.box(Color("102b38"),Color("2f5560"),12)
		style.set_content_margin_all(10)
		card.add_theme_stylebox_override("panel",style)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		var column := VBoxContainer.new()
		card.add_child(column)
		column.add_child(_label(section[1],20,GOLD))
		column.add_child(_label(section[2],16,FADED))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",8)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_child(row)
		for entry in section[3]:
			# "wave" and "drone" share a card with their neighbour but not its timer.
			var group: String = entry[0] if entry[0] in ["wave","drone"] else section[0]
			_add(row,group,"" if group == entry[0] else str(entry[0]),str(entry[1]))
	if not bosses.is_empty():
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.y = 70
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_body.add_child(scroll)
		var row := HBoxContainer.new()
		scroll.add_child(row)
		row.add_child(_label("CALL A BOSS  ",20,GOLD))
		for boss in bosses: _add(row,"boss",boss[0],str(boss[1]).to_upper())
	status.text = "Each signal needs a little time before it can be sent again."
	refresh()

func _add(row: HBoxContainer,group: String,choice: String,text: String) -> void:
	var button := _button(text,Vector2(120,56))
	button.name = (group+"_"+choice).validate_node_name()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(button)
	button.pressed.connect(func() -> void:
		var answer: String = lab.command(group,choice)
		if not answer.is_empty(): status.text = answer
		refresh())
	buttons.append({"button":button,"group":group,"choice":choice,"text":text})

func refresh() -> void:
	for entry in buttons:
		var wait: int = lab.ready_in(entry.group)
		var button: Button = entry.button
		button.disabled = wait > 0
		var chosen: bool = entry.group == "sea" and entry.choice == lab.sea
		var text: String = ("• "+entry.text) if chosen else str(entry.text)
		if wait > 0: text += "  %d:%02d"%[wait/60,wait%60] if wait >= 60 else "  %ds"%wait
		button.text = text

func _process(delta: float) -> void:
	if not visible: return
	if Stats.health <= 0.0: close();return
	_tick += delta
	if _console and _tick >= .5:
		_tick = 0.0
		refresh()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
