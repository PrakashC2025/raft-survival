extends RefCounted
## The mission card of SurvivalHUD and its gold mark on the chart. Small: the
## title, what to do now and what is missing. Tapped, or for some seconds when
## a new step begins: how to do it. The second tap opens the recipe or the map.
const UI := preload("res://scripts/ui_surface.gd")
const GOLD := Color(1.0,.80,.30)
const INK := Color(.93,.97,.94)
const SOFT := Color(.70,.86,.86)
const WARN := Color(1.0,.66,.42)
const OPEN_SECONDS := 10.0

static func story(hud: Control) -> Node:
	var actor: Node = hud.call("_get_player")
	return actor.get_node_or_null("StoryMissions") if actor!=null else null
static func plan(hud: Control) -> Dictionary:
	var node := story(hud)
	return node.guide() if node!=null and node.player!=null else {}
static func place(hud: Control) -> Node3D:
	var node := story(hud)
	return node.place_node() if node!=null and node.player!=null else null
static func opened(hud: Control) -> bool: return Time.get_ticks_msec()*.001<float(hud.mission_open_until)

static func action(hud: Control) -> String:
	if not str(hud.call("_mission_recipe")).is_empty(): return "TAP FOR THE RECIPE"
	return "TAP FOR THE MAP" if bool(hud.call("has_chart")) and place(hud)!=null else "TAP TO CLOSE"

static func tap(hud: Control) -> void:
	if not opened(hud): hud.mission_open_until = Time.get_ticks_msec()*.001+OPEN_SECONDS
	else:
		hud.mission_open_until = 0.0
		if not str(hud.call("_mission_recipe")).is_empty(): hud.call("_open_mission_recipe")
		elif action(hud)=="TAP FOR THE MAP": hud.call("toggle_map")
	hud.call("_compute_layout");hud.queue_redraw()

## A new step opens the card by itself; the text is part of the redraw key.
static func key(hud: Control) -> String:
	var now := plan(hud)
	var step := str(now.get("title",""))+str(now.get("event",""))
	if step!=hud._mission_step:
		hud._mission_step = step
		hud.mission_open_until = Time.get_ticks_msec()*.001+OPEN_SECONDS
	return "|guide"+step+str(now.get("step",""))+str(now.get("missing",""))+str(now.get("progress",0))+str(opened(hud))

static func _wrap(text: String, wide: float, px: int) -> PackedStringArray:
	var font := ThemeDB.fallback_font
	var lines: PackedStringArray = [];var line := ""
	for word in text.split(" ",false):
		var next := word if line.is_empty() else line+" "+word
		if not line.is_empty() and font.get_string_size(next,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>wide: lines.append(line);line = word
		else: line = next
	if not line.is_empty(): lines.append(line)
	return lines

## Rows of [text, size, colour, line height]
static func _rows(hud: Control, wide: float) -> Array:
	var now := plan(hud);var out := []
	if now.is_empty(): return out
	var count := "   %d of %d"%[now.progress,now.total] if int(now.total)>1 else ""
	for line in _wrap(str(now.step)+count,wide,16): out.append([line,16,INK,21])
	if opened(hud):
		for line in _wrap(str(now.how),wide,14): out.append([line,14,SOFT,19])
	if not str(now.missing).is_empty():
		var lines := _wrap(str(now.missing),wide,13)
		if not opened(hud) and lines.size()>2: lines = lines.slice(0,2);lines[1] += " ..."
		for line in lines: out.append([line,13,WARN,18])
	return out

static func height(hud: Control, wide: float) -> float:
	var tall := 30.0
	for row in _rows(hud,wide-24.0): tall += row[3]
	return maxf(tall+28.0,84.0)

static func draw(hud: Control, rect: Rect2, tall: float) -> void:
	hud.call("_draw_rounded",rect,9,Color(.03,.09,.105,.88))
	hud.draw_rect(Rect2(rect.position+Vector2(0,8),Vector2(3,rect.size.y-16)),GOLD)
	var now := plan(hud)
	if now.is_empty(): return
	hud.call("_draw_text","MAIN TASK · "+str(now.title),rect.position+Vector2(12,20),13,GOLD)
	var y := 24.0
	for row in _rows(hud,rect.size.x-24.0):
		y += row[3]
		hud.call("_draw_text",row[0],rect.position+Vector2(12,y-4.0),row[1],row[2])
	if int(now.total)>1:
		var track := Rect2(rect.position+Vector2(12,tall-24.0),Vector2(rect.size.x-24,4))
		hud.draw_rect(track,Color(1,1,1,.14))
		hud.draw_rect(Rect2(track.position,Vector2(track.size.x*float(now.progress)/float(now.total),4)),UI.EMERALD)
	var foot := action(hud) if opened(hud) else "TAP TO SEE HOW"
	hud.call("_draw_text",foot,rect.position+Vector2(12,tall-7.0),11,Color(.60,.78,.80))

## When the mission is on the raft itself the gold ring sits round the middle.
static func mark_raft(hud: Control) -> void:
	var now := plan(hud)
	if now.is_empty() or now.where==null or place(hud)!=null: return
	var vessel := hud.call("_get_raft") as Node3D
	var at: Vector2 = hud._map_center
	if vessel!=null: at += Vector2(now.where.x-vessel.global_position.x,now.where.z-vessel.global_position.z)/maxf(hud._map_range,1.0)*hud._map_plot_radius
	at = at.clamp(hud._map_area_rect.position+Vector2(20,20),hud._map_area_rect.end-Vector2(20,20))
	hud.draw_arc(at,17.0,0.0,TAU,32,GOLD,2.6,true)
	hud.call("_draw_text","!",at+Vector2(-3.5,-20),15,GOLD)
	# On its own plate, clear of the island names round the middle.
	var words := "%s · MISSION"%now.place
	var wide := ThemeDB.fallback_font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+18.0
	var plate := Rect2(at+Vector2(26,-62),Vector2(wide,24))
	hud.draw_line(at+Vector2(13,-12),plate.position+Vector2(8,24),GOLD,1.6,true)
	hud.call("_draw_rounded",plate,7,Color(.10,.09,.04,.94))
	hud.call("_draw_text",words,plate.position+Vector2(9,17),14,GOLD)
