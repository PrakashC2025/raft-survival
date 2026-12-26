extends Control
## NOVA's own arrow. When she says where to go or what to fetch, one dark blue
## arrow hangs over it (or turns at the edge of the screen), and the chart shows
## NOVA'S PATH. It stays until the thing is reached or done. Nothing in the
## story waits for it. A second one, orange, leads to the survivor's own mark
## on the chart ("mark") until they arrive or take the mark away.
const OWN := Color(.86,.36,.05)
var own := false
const BLUE := Color(.07,.22,.72)
const EDGE := Color(.42,.68,1.0)
## Said once each time the survivor walks the wrong way, never twice the same.
const WRONG := ["You are going the wrong way. Follow my blue arrow, or go where you like.","Not that way. The place I mean is behind you.","We are getting further away. Turn around if you still want to go there."]  ## voice: NOVA
const WRONG_AT := 18.0
var _warned := false
var _line := 0
var player: CharacterBody3D
var source := ""                   # "story", "side" or ""
var target := Vector3.INF
var place := ""
var _step := ""
var _near := 6.0
var _best := INF
var _tick := 0.0
var _clock := 0.0
var _shown := 0.0

func _ready() -> void:
	name = "NovaPointer";mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func following() -> bool: return not source.is_empty() and target.is_finite()

## NOVA has just told the survivor to do something: "story" or "side".
func follow(what: String) -> void:
	source = what;_best = INF;_warned = false;_step = "";_tick = 0.0
	_read()

## The mark the survivor sets on the chart, and takes away again.
func put_mark(at: Vector3) -> void: own = true;source = "mark";target = at;place = "MARK";_near = 9.0;_step = "";_tick = 0.0
func save_mark() -> Variant: return [target.x,target.y,target.z] if own and following() else null
func load_mark(data: Variant) -> void:
	if not (data is Array and data.size()==3): return
	for part in data: if not (part is float or part is int) or not is_finite(float(part)): return
	put_mark(Vector3(data[0],data[1],data[2]))
func drop() -> void: source = "";target = Vector3.INF;place = ""

func _read() -> void:
	var step := "";var spot := Vector3.INF
	if source=="mark": return
	if source=="story":
		var story := player.get_node_or_null("StoryMissions")
		var data: Dictionary = story.guide() if story!=null else {}
		if data.get("where")!=null: spot = data.where
		step = str(data.get("title",""));place = str(data.get("place",""));_near = float(data.get("near",6.0))
	elif source=="side":
		var jobs := player.get_node_or_null("IslandMissions")
		if jobs!=null: spot = jobs.marker;step = str(jobs.kind);place = str(jobs.card_title).capitalize();_near = 5.0
	# The thing is done, or something else comes next: her words are over.
	if step.is_empty() or (not _step.is_empty() and step!=_step) or not spot.is_finite() and _step.is_empty(): drop();return
	if not spot.is_finite(): return              # not known for a moment: it stays where it was
	if target.is_finite() and spot.distance_to(target)>8.0: _best = INF;_warned = false
	_step = step;target = spot

func _process(delta: float) -> void:
	_clock += delta
	if source.is_empty():
		if _shown>0.0: _shown = 0.0;queue_redraw()
		return
	_tick -= delta
	if _tick<=0.0:
		_tick = .25;_read()
		if source.is_empty(): return
		var away := player.global_position.distance_to(target)
		if own:
			away = Vector2(player.global_position.x-target.x,player.global_position.z-target.z).length()
			if away<=_near and absf(player.global_position.y-target.y)<40.0: player.call("_hud_toast","YOU ARE THERE · MARK REMOVED",2.0);drop();return
		if away<_best-1.0: _best = away
		if away<_best+4.0: _warned = false
		var overlay := player.get_node_or_null("CanvasLayer/CombatHUD")
		if not own and away>_best+WRONG_AT and not _warned and overlay!=null and not overlay.talking():
			_warned = true;overlay.say("NOVA",WRONG[_line%WRONG.size()]);_line += 1
		if not own and away<=_near: drop();return
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	var hidden: bool = GameSettings.is_open or player.get_node("RobotArmy").remote.on_screen or Stats.health<=0.0 or player.get("build_mode")==true and not own or not own and not get_tree().get_nodes_in_group("titan").is_empty() or (hud!=null and bool(hud.call("gameplay_input_blocked")))
	_shown = move_toward(_shown,0.0 if hidden else 1.0,delta*4.0)
	queue_redraw()

func _draw() -> void:
	var blue := OWN if own else BLUE;var edge := Color(1.0,.80,.45) if own else EDGE
	if _shown<=0.0 or not following(): return
	var camera := get_viewport().get_camera_3d()
	if camera==null: return
	var unit := clampf(size.y/720.0,.8,1.5)
	var local := camera.global_transform.affine_inverse()*target
	var frame := Rect2(Vector2(70,120)*unit,size-Vector2(140,290)*unit)
	var spot := camera.unproject_position(target) if local.z<-.1 else Vector2.INF
	var turn := PI*.5                      # pointing down at the thing
	if not spot.is_finite() or not frame.has_point(spot):
		var way := Vector2(local.x,-local.y if local.z<0.0 else maxf(absf(local.y),absf(local.z)*.35)).normalized()
		var middle := frame.get_center();var half := frame.size*.5
		spot = middle+way*minf(half.x/maxf(absf(way.x),.001),half.y/maxf(absf(way.y),.001));turn = way.angle()
		spot = preload("res://scripts/nova_radar.gd").clear(player,spot)
	else: spot += Vector2(0,-(30.0+7.0*sin(_clock*4.0)))*unit
	var forward := Vector2.from_angle(turn);var across := Vector2(-forward.y,forward.x)
	var point := func(along: float, side: float) -> Vector2: return spot+(forward*along+across*side)*unit
	# A folded dart: two halves of different blue, with a bright edge.
	var tip: Vector2 = point.call(20,0);var left: Vector2 = point.call(-18,-17);var right: Vector2 = point.call(-18,17);var notch: Vector2 = point.call(-8,0)
	draw_circle(point.call(-3,0),27.0*unit,Color(blue,.20*_shown))
	draw_colored_polygon(PackedVector2Array([tip,left,notch]),Color(blue.lightened(.14),.96*_shown))
	draw_colored_polygon(PackedVector2Array([tip,notch,right]),Color(blue.darkened(.30),.96*_shown))
	draw_polyline(PackedVector2Array([tip,left,notch,right,tip]),Color(edge,_shown),2.0*unit,true)
	var text := ("MARK · %d m" if own else "NOVA · %d m")%roundi(player.global_position.distance_to(target))
	var px := roundi(15*unit);var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var at := spot+Vector2(-wide*.5,-34.0*unit)
	at.x = clampf(at.x,8.0,size.x-wide-8.0)
	draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,6,Color(.01,.03,.12,.85*_shown))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(edge.lightened(.35),_shown))

## On the chart: a dotted way from the survivor to the place, and its name.
func draw_on_map(hud: Control, from: Vector2, to: Vector2, area: Rect2) -> void:
	var blue := OWN if own else BLUE;var edge := Color(1.0,.80,.45) if own else EDGE
	to = to.clamp(area.position+Vector2(14,14),area.end-Vector2(14,14))
	var length := from.distance_to(to);var way := from.direction_to(to)
	var step := 14.0
	while step<length-10.0:
		hud.draw_line(from+way*step,from+way*minf(step+8.0,length-10.0),blue.lightened(.22),4.0,true);step += 14.0
	var side := Vector2(-way.y,way.x)
	if way==Vector2.ZERO: way = Vector2.DOWN;side = Vector2.RIGHT
	hud.draw_colored_polygon(PackedVector2Array([to,to-way*17.0+side*9.0,to-way*12.0,to-way*17.0-side*9.0]),blue.lightened(.12))
	hud.draw_polyline(PackedVector2Array([to,to-way*17.0+side*9.0,to-way*12.0,to-way*17.0-side*9.0,to]),edge,1.6,true)
	var font := ThemeDB.fallback_font;var text := "YOUR MARK · TAP TO REMOVE" if own else "NOVA'S PATH"
	var wide := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
	var at := (from+to)*.5+Vector2(-wide*.5,-10.0) if length>90.0 else to+Vector2(-wide*.5,-24.0)
	at = at.clamp(area.position+Vector2(6,16),area.end-Vector2(wide+6,6))
	hud.draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,13,6,Color(.01,.03,.12,.9))
	hud.draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,13,edge.lightened(.3))
