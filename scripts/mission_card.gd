extends Control
## The side mission card under the story card, and its one world marker with
## the distance. A tap on an offer hides it (SurvivalHUD routes the touch).
const UI := preload("res://scripts/ui_surface.gd")
const GOLD := Color(1.0,.76,.30)
var player: CharacterBody3D
var card := Rect2()
var _missions: Node
var _was := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _showing() -> bool:
	if _missions==null or str(_missions.card_title).is_empty() or _missions.underground(): return false
	if player.build_mode or is_instance_valid(player.get("_editing")) or _missions.blocked(): return false
	var army := player.get_node_or_null("RobotArmy")
	if army!=null and army.war!=null and army.war.running: return false   # the battle speaks from the same corner
	return get_tree().get_nodes_in_group("titan").is_empty()

func _process(_delta: float) -> void:
	if not is_instance_valid(player): return
	if _missions==null: _missions = player.get_node_or_null("IslandMissions")
	if size!=get_viewport_rect().size: size = get_viewport_rect().size
	var live := _showing()
	if not live: card = Rect2()
	if live or _was: queue_redraw()
	_was = live

## True when the touch was on an offer card and hid it.
func tap(at: Vector2) -> bool:
	if not card.has_point(at) or _missions.state!="offer": return false
	_missions.hide_offer()
	card = Rect2()
	return true

func _text(value: String, at: Vector2, px: int, tint: Color, wide: float = -1.0) -> void:
	var font := ThemeDB.fallback_font
	if wide>0.0:
		while px>9 and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>wide: px -= 1
	draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,3,Color(0,.02,.03,.6))
	draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

## Under the story card, and under the sea task and wet lines when they show.
func _place() -> Rect2:
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud==null or size.x<500: return Rect2()
	var story: Rect2 = hud.get("_mission_rect")
	if not story.has_area(): return Rect2()
	var trip: Rect2 = hud.get("_trip_card_rect")
	var top := story.end.y+6.0
	if trip.has_area(): top = trip.end.y+6.0
	else:
		if float(player.get_node("SurvivalProgression").wetness)>=5.0: top += 22.0
		var sea := player.get_node_or_null("SeaTasks")
		if sea!=null and not str(sea.line()).is_empty(): top += 50.0
	return Rect2(Vector2(story.position.x,top),Vector2(story.size.x,76))

func _draw() -> void:
	if not _showing(): return
	card = _place()
	if card.has_area():
		draw_style_box(_box(),card)
		draw_rect(Rect2(card.position+Vector2(0,8),Vector2(3,card.size.y-16)),GOLD)
		var wide := card.size.x-24.0
		_text(_missions.card_title,card.position+Vector2(12,20),13,GOLD,wide)
		_text(_missions.card_line,card.position+Vector2(12,42),13,Color(.90,.95,.92),wide)
		_text(_missions.card_note,card.position+Vector2(12,60),11,Color(.65,.83,.84),wide)
		if _missions.card_fill>=0.0:
			var track := Rect2(card.position+Vector2(12,67),Vector2(wide,4))
			draw_rect(track,Color(1,1,1,.14))
			draw_rect(Rect2(track.position,Vector2(wide*clampf(_missions.card_fill,0.0,1.0),4)),GOLD)
	_marker()

static var _style: StyleBoxFlat
static func _box() -> StyleBoxFlat:
	if _style==null:
		_style = StyleBoxFlat.new()
		_style.bg_color = Color(.03,.10,.115,.80)
		_style.set_corner_radius_all(9)
	return _style

## A gold diamond over the goal; at the screen edge when it is out of sight.
func _marker() -> void:
	var at: Vector3 = _missions.marker
	var camera := get_viewport().get_camera_3d()
	if not at.is_finite() or camera==null: return
	var far := player.global_position.distance_to(at)
	var local := camera.global_transform.affine_inverse()*at
	var spot := camera.unproject_position(at) if local.z<-.1 else size*.5+Vector2(local.x,-local.y).normalized()*size.length()
	var edge := Rect2(Vector2(44,110),size-Vector2(88,230))
	var shown: Vector2 = preload("res://scripts/nova_radar.gd").clear(player,spot.clamp(edge.position,edge.end))
	var reach := 9.0*clampf(size.y/720.0,.8,1.5)
	var shape := PackedVector2Array([shown+Vector2(0,-reach),shown+Vector2(reach,0),shown+Vector2(0,reach),shown+Vector2(-reach,0),shown+Vector2(0,-reach)])
	draw_polyline(shape,Color(0,0,0,.55),5.0,true)
	draw_polyline(shape,GOLD,2.4,true)
	draw_circle(shown,2.4,GOLD)
	if far>3.0: _text("%d m"%roundi(far),shown+Vector2(-12,reach+16),13,Color(1,.93,.72))
