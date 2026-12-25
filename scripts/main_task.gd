extends Control
## The one thing that matters now, at the top of the screen and blinking: armed
## machines are coming, then the fight itself. The normal story step stays on
## its own card at the left; this shows only while the danger is real.
const RED := Color(1.0,.30,.20)
var player: CharacterBody3D
var title := ""
var line := ""
var _clock := 0.0
var _shown := 0.0

func _ready() -> void:
	name = "MainTask";mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	_clock += delta
	var director := player.get_node_or_null("RobotDirector")
	var data: Dictionary = director.threat() if director!=null else {}
	if not data.is_empty(): title = data.title;line = data.line
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	var hidden: bool = data.is_empty() or GameSettings.is_open or Stats.health<=0.0 or (hud!=null and bool(hud.call("gameplay_input_blocked")))
	var before := _shown
	_shown = move_toward(_shown,0.0 if hidden else 1.0,delta*4.0)
	if _shown>0.0 or before>0.0: queue_redraw()

func _draw() -> void:
	if _shown<=0.0: return
	var unit := clampf(size.y/720.0,.8,1.5);var font := ThemeDB.fallback_font
	var beat := .5+.5*sin(_clock*5.0)
	var big := roundi(17*unit);var small := roundi(14*unit)
	var head := "MAIN TASK · "+title
	var wide := maxf(font.get_string_size(head,HORIZONTAL_ALIGNMENT_LEFT,-1,big).x,font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,small).x)+44.0*unit
	var box := Rect2(Vector2((size.x-wide)*.5,104.0*unit),Vector2(wide,54.0*unit))
	draw_rect(box,Color(.10,.02,.02,.80*_shown))
	draw_rect(box,Color(RED,lerpf(.25,1.0,beat)*_shown),false,2.0*unit)
	draw_circle(box.position+Vector2(15,18)*unit,5.0*unit,Color(RED,lerpf(.2,1.0,beat)*_shown))
	draw_string(font,box.position+Vector2(28,24)*unit,head,HORIZONTAL_ALIGNMENT_LEFT,-1,big,Color(1,.62,.52).lerp(Color.WHITE,beat)*Color(1,1,1,_shown))
	draw_string(font,box.position+Vector2(28,44)*unit,line,HORIZONTAL_ALIGNMENT_LEFT,-1,small,Color(1,.90,.86,_shown))
