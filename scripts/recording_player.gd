extends Control
## Plays one of NOVA's recordings: black bars, a slowly drifting picture and the
## words, spoken and written. A tap goes to the next line, X or Back closes.
signal finished
var entry: Dictionary
var picture: Texture2D
var sketch := false            # no picture was taken: a dim stand-in
var voices: Node
var _line := -1
var _age := 0.0
var _clock := 0.0
var _long := 2.2               # the title card comes first

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter = Control.MOUSE_FILTER_STOP
	for line in entry.lines: voices.prepare(voices.find(str(line[0]),str(line[1])))
func _next() -> void:
	voices.stop();_line += 1;_age = 0.0
	if _line>=entry.lines.size(): _close();return
	var line: Array = entry.lines[_line];var spoken: float = voices.say(str(line[0]),str(line[1]))
	_long = maxf(1.9+str(line[1]).length()*.056,0.0) if spoken<=0.0 else spoken+.6
func _close() -> void: voices.stop();finished.emit()
func _process(delta: float) -> void:
	_clock += delta;_age += delta
	if _age>_long: _next()
	queue_redraw()
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed or event is InputEventScreenTouch and event.pressed:
		accept_event()
		if event.position.x>size.x-90 and event.position.y<90: _close()
		elif _age>.35: _next()
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"): get_viewport().set_input_as_handled();_close()
func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_GO_BACK_REQUEST: _close()
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
	var unit := clampf(size.y/720.0,.8,1.5);var bar := size.y*.115
	if picture!=null:
		# Each line looks at another part of the picture and moves on slowly.
		var turn := float(_line+1);var zoom := 1.10+.10*absf(sin(turn*1.7))+minf(_age,14.0)*.006
		var full := size*zoom;var drift := Vector2(sin(turn*2.1+_age*.05),cos(turn*1.3+_age*.04))*(full-size)*.5
		var from := picture.get_size();var part := from
		if from.x/from.y>size.x/size.y: part.x = from.y*size.x/size.y
		else: part.y = from.x*size.y/size.x
		draw_texture_rect_region(picture,Rect2((size-full)*.5+drift,full),Rect2((from-part)*.5,part),Color(.42,.52,.60) if sketch else Color(.93,.97,1.0))
	# NOVA's memory: thin scan lines and a pale edge, so it reads as a recording.
	for row in 36: draw_rect(Rect2(0,bar+(size.y-bar*2)*fposmod(row/36.0+_clock*.01,1.0),size.x,1.0),Color(.5,.85,1.0,.035))
	draw_rect(Rect2(0,0,size.x,bar),Color.BLACK);draw_rect(Rect2(0,size.y-bar,size.x,bar),Color.BLACK)
	var font := ThemeDB.fallback_font
	draw_circle(Vector2(26*unit,bar*.5),5*unit,Color(1,.25,.15,.55+.45*sin(_clock*4.0)))
	draw_string(font,Vector2(42*unit,bar*.5+6*unit),"NOVA RECORDING  ·  "+str(entry.title),HORIZONTAL_ALIGNMENT_LEFT,-1,int(15*unit),Color(.62,.88,1.0))
	draw_string(font,Vector2(0,bar*.5+6*unit),"CLOSE  ×",HORIZONTAL_ALIGNMENT_RIGHT,size.x-22*unit,int(15*unit),Color(1,1,1,.75))
	if _line<0:
		var serif := preload("res://scripts/combat_hud.gd").serif();var shown := smoothstep(0,.5,_age)
		draw_string_outline(serif,Vector2(0,size.y*.52),str(entry.title),HORIZONTAL_ALIGNMENT_CENTER,size.x,int(44*unit),int(8*unit),Color(0,0,0,.6*shown))
		draw_string(serif,Vector2(0,size.y*.52),str(entry.title),HORIZONTAL_ALIGNMENT_CENTER,size.x,int(44*unit),Color(.98,.92,.80,shown));return
	if _line>=entry.lines.size(): return
	var line: Array = entry.lines[_line];var px := int(20*unit);var wide := size.x*.72
	var high := font.get_multiline_string_size(str(line[1]),HORIZONTAL_ALIGNMENT_CENTER,wide,px).y
	var at := Vector2((size.x-wide)*.5,size.y-bar-high-14*unit)
	draw_string_outline(font,at-Vector2(0,6*unit),str(line[0]),HORIZONTAL_ALIGNMENT_CENTER,wide,int(14*unit),int(5*unit),Color(0,0,0,.7))
	draw_string(font,at-Vector2(0,6*unit),str(line[0]),HORIZONTAL_ALIGNMENT_CENTER,wide,int(14*unit),preload("res://scripts/combat_hud.gd").VOICES.get(str(line[0]),Color.WHITE))
	draw_multiline_string_outline(font,at+Vector2(0,px),str(line[1]),HORIZONTAL_ALIGNMENT_CENTER,wide,px,-1,int(6*unit),Color(0,0,0,.8))
	draw_multiline_string(font,at+Vector2(0,px),str(line[1]),HORIZONTAL_ALIGNMENT_CENTER,wide,px)
