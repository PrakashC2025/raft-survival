extends Control
## "Touch this": a pulsing ring of light round one button or slot, with a finger
## of light above it and a few words. It never takes a touch itself.
const GLOW := Color(.35,.80,1.0)
var _where: Callable          # returns the Rect2 on the screen, empty when gone
var _words := ""
var _left := 0.0
var _clock := 0.0

static func on(owner_node: Node) -> Control:
	var layer := CanvasLayer.new();layer.name = "TouchGuideLayer";layer.layer = 90;layer.process_mode = Node.PROCESS_MODE_ALWAYS
	owner_node.add_child(layer)
	var made: Control = load("res://scripts/touch_guide.gd").new();layer.add_child(made)
	return made

func _ready() -> void:
	name = "TouchGuide";mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);hide()

func point(where: Callable, words: String, seconds: float) -> void:
	_where = where;_words = words;_left = seconds;_clock = 0.0;show()

func stop() -> void: _left = 0.0;hide()

func _process(delta: float) -> void:
	if not visible: return
	_left -= delta;_clock += delta
	if _left<=0.0 or not _where.is_valid(): stop();return
	queue_redraw()

func _draw() -> void:
	var spot: Rect2 = _where.call() if _where.is_valid() else Rect2()
	if spot.size.x<=1.0: return
	var unit := clampf(size.y/720.0,.75,2.0)
	var beat := .5+.5*sin(_clock*5.0)
	for ring in 3:
		var box := StyleBoxFlat.new();box.draw_center = false;box.border_color = Color(GLOW,(.95-.3*ring)*(.45+.55*beat))
		box.set_border_width_all(maxi(1,int((4-ring)*unit)));box.set_corner_radius_all(int((10+4*ring)*unit))
		draw_style_box(box,spot.grow((3.0+ring*5.0+beat*3.0)*unit))
	var above := spot.position.y>90.0*unit
	var tip := Vector2(spot.get_center().x,spot.position.y-(12.0+6.0*beat)*unit if above else spot.end.y+(12.0+6.0*beat)*unit)
	var way := -1.0 if above else 1.0
	draw_colored_polygon(PackedVector2Array([tip,tip+Vector2(-13,18*way)*unit,tip+Vector2(13,18*way)*unit]),GLOW)
	var font := ThemeDB.fallback_font;var px := int(17*unit)
	var wide := font.get_string_size(_words,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var at := Vector2(clampf(tip.x-wide*.5,8.0,maxf(8.0,size.x-wide-8.0)),tip.y+((-26.0) if above else 40.0)*unit)
	draw_string_outline(font,at,_words,HORIZONTAL_ALIGNMENT_LEFT,-1,px,7,Color(0,.03,.08,.9))
	draw_string(font,at,_words,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color.WHITE)
