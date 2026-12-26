extends Control
## SQUAD: one small button, and a row it opens. The row has himself, the suit
## and every robot with its health; a tap goes there. Under it are the orders.
## All are real buttons, so mobile_controls.gd owns and releases their touches.
const KINDS := preload("res://scripts/army_kinds.gd")
const BLUE := Color(.42,.82,1.0)
const AMBER := Color(1.0,.74,.32)
const DARK := Color(.02,.075,.095,.80)
const ASK_TIME := 9.0
const ORDER_TEXT := {"follow":"FOLLOW","attack":"ATTACK","hold":"HOLD"}
var player: CharacterBody3D
var army: Node
var open := false
var _main: Button
var _home: Button
var _swap: Button
var _ways: Array[Button] = []        # REMOTE SCREEN, ROBOT'S EYES, INTO THE BACKPACK
var _pack: Button                    # all of them into the backpack
var _packed: Array = []              # kinds that rest there, shown after the others
var asking := -1                     # the row's place he wants to go to
var _ask_left := 0.0
var _units: Array[Button] = []
var _orders: Array[Button] = []
var _tick := 0.0
var _scale := 1.0

func _ready() -> void:
	name = "ArmyBar";mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main = _button(func() -> void: open = not open and asking<0;asking = -1;_refresh())
	_home = _button(func() -> void: army.remote.back())
	_swap = _button(func() -> void: army.remote.swap();_refresh())
	for index in 2: _ways.append(_button(_go.bind(index==0)))
	_ways.append(_button(_put_away));_pack = _button(func() -> void: army.pack_all();_refresh())
	for index in 12: _units.append(_button(_pick.bind(index)))
	for order in KINDS_ORDERS: _orders.append(_button(func() -> void: army.give(order);_refresh()))
const KINDS_ORDERS := ["follow","attack","hold"]

func _button(what: Callable) -> Button:
	var made := Button.new();made.flat = true;made.focus_mode = Control.FOCUS_NONE;made.visible = false
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE if DisplayServer.is_touchscreen_available() else Control.MOUSE_FILTER_STOP
	for style in ["normal","hover","pressed","focus","disabled"]: made.add_theme_stylebox_override(style,StyleBoxEmpty.new())
	made.pressed.connect(what);add_child(made)
	return made

func touch_button_at(at: Vector2) -> Button:
	for made in _ways+[_main,_home,_swap,_pack]+_units+_orders:
		if made.is_visible_in_tree() and made.get_global_rect().has_point(at): return made
	return null

## 0 is himself, 1 the suit, then the robots in the order they joined.
func _pick(index: int) -> void:
	if index==0:
		if army.remote.on: army.remote.back()
		else: army.toast("YOU ARE IN YOUR OWN BODY",1.2);return
	else:
		if index-2>=army.robots.size():
			var rest: int = index-2-army.robots.size()
			if rest<_packed.size(): army.wake(_packed[rest]);_refresh()
			return
		var who: Node3D = null if index==1 else army.robots[index-2];var why: String = army.remote.refusal(who)
		if not why.is_empty(): army.toast(why);return
		# From machine to machine he keeps the way of seeing he has.
		if army.remote.on:
			if not army.remote.enter(who,army.remote.on_screen): return
		else: asking = index;_ask_left = ASK_TIME
	open = false;_refresh()

func _put_away() -> void:
	var index := asking;asking = -1
	if index>1 and index-2<army.robots.size(): army.pack(army.robots[index-2])
	_refresh()

## He chose how to see it: on the handheld, or through its eyes.
func _go(with_screen: bool) -> void:
	var index := asking;asking = -1
	if index==1 or index-2<army.robots.size() and index>1:
		army.remote.by_screen = with_screen
		army.remote.enter(null if index==1 else army.robots[index-2],with_screen)
	_refresh()

func _process(delta: float) -> void:
	if not is_instance_valid(player): return
	if army==null: army = player.get_node_or_null("RobotArmy");return
	_tick -= delta
	if asking>=0:
		_ask_left -= delta
		if _ask_left<=0.0: asking = -1
	if _main.visible and (army.remote.on or army.remote.bag.own_flight()): queue_redraw()
	if _tick>0.0 and army.remote.hurt_flash<=0.0: return
	_tick = .12 if asking>=0 or army.remote.on else .3;_refresh()

func _refresh() -> void:
	if army==null: return
	size = get_viewport_rect().size
	var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD");var wheel := player.get_node_or_null("CanvasLayer/WeaponWheel")
	var busy: bool = not army.awake() or GameSettings.is_open or player.build_mode or player._editing!=null or Stats.health<=0.0 or (overlay!=null and bool(overlay.call("gameplay_input_blocked"))) or (wheel!=null and wheel.open) or army.director().scene_playing()
	var away: bool = army.remote.on
	var some: bool = army.owned()>0 or Inventory.has("Exo Suit",1) or away
	_scale = clampf(size.y/720.0,.80,1.35)
	var u := 60.0*_scale;var gap := 12.0*_scale
	_main.visible = some and not busy;_home.visible = away and not busy
	if busy or away: asking = -1
	_swap.visible = away and not busy
	var each := Vector2(236.0,150.0)*_scale
	for index in 2:
		_ways[index].visible = asking>=0
		_place(_ways[index],Vector2(size.x*.5+(-each.x-gap if index==0 else gap),size.y*.5-each.y*.55),each)
	_ways[2].visible = asking>1
	_place(_ways[2],Vector2(size.x*.5-each.x-gap,size.y*.5+each.y*.45+gap),Vector2(each.x*2.0+gap*2.0,56.0*_scale))
	# Under BUILD, HELP and VIEW in the upper right corner.
	var column := size.x-16.0*_scale-u*3.0-gap*2.0
	_place(_main,Vector2(column,152.0*_scale+u+gap),Vector2.ONE*u)
	_place(_home,Vector2(column-u-gap,152.0*_scale+u+gap),Vector2.ONE*u)
	_place(_swap,Vector2(column-u-gap,152.0*_scale+(u+gap)*2.0),Vector2.ONE*u)
	var suit: bool = Inventory.has("Exo Suit",1)
	_packed = army.packed_kinds() if not away else []
	var count: int = mini(2+army.robots.size()+_packed.size(),_units.size());# A chapter title or a warning uses the same place: the row waits for it.
	var show_row: bool = open and asking<0 and _main.visible and army.hud()._card_left<=0.0 and army.hud()._banner_left<=0.0
	var wide := minf(66.0*_scale,(column-u-gap*2.0-size.x*.24)/count-8.0*_scale);var row: float = count*wide+(count-1)*8.0*_scale
	var left := clampf(size.x*.5-row*.5,size.x*.24,maxf(size.x*.24,column-u-gap*2.0-row));var top := 150.0*_scale
	for index in _units.size():
		_units[index].visible = show_row and index<count and (index!=1 or suit)
		_place(_units[index],Vector2(left+(index-int(index>1 and not suit))*(wide+8.0*_scale),top),Vector2(wide,wide+16.0*_scale))
	for index in 3:
		_orders[index].visible = show_row and not army.robots.is_empty()
		_place(_orders[index],Vector2(left+index*(108.0*_scale+8.0*_scale),top+wide+26.0*_scale),Vector2(108.0,46.0)*_scale)
	_pack.visible = show_row and not away and not army.robots.is_empty()
	_place(_pack,Vector2(left+3*(108.0*_scale+8.0*_scale),top+wide+26.0*_scale),Vector2(150.0,46.0)*_scale)
	queue_redraw()
static func _place(made: Button, at: Vector2, extent: Vector2) -> void:
	if made.position!=at: made.position = at
	if made.size!=extent: made.size = extent

func _text(value: String, middle: Vector2, px: int, tint: Color) -> void:
	var font := ThemeDB.fallback_font;var wide := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string_outline(font,middle-Vector2(wide*.5,0),value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,3,Color(0,0,0,.75))
	draw_string(font,middle-Vector2(wide*.5,0),value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

func _person(at: Vector2, r: float, tint: Color) -> void:
	draw_circle(at-Vector2(0,r*.52),r*.27,tint)
	draw_colored_polygon(PackedVector2Array([at+Vector2(-r*.46,r*.62),at+Vector2(-r*.36,-r*.08),at+Vector2(0,-r*.20),at+Vector2(r*.36,-r*.08),at+Vector2(r*.46,r*.62)]),tint)

func _tablet(at: Vector2, r: float) -> void:
	draw_rect(Rect2(at-Vector2(r,r*.52),Vector2(r*2.0,r*1.04)),Color.WHITE,false,maxf(2.0,r*.09))
	draw_rect(Rect2(at-Vector2(r*.62,r*.32),Vector2(r*1.24,r*.64)),Color(BLUE,.75))
	for side in [-1.0,1.0]: draw_circle(at+Vector2(side*r*.81,0),r*.10,AMBER)
	draw_line(at+Vector2(r*.55,-r*.52),at+Vector2(r*.62,-r*.92),Color.WHITE,maxf(2.0,r*.08))
func _eye(at: Vector2, r: float) -> void:
	var lid := PackedVector2Array()
	for step in 25:
		var turn := TAU*step/24.0
		lid.append(at+Vector2(cos(turn)*r*1.15,sin(turn)*absf(sin(turn))*r*.62))
	draw_polyline(lid,Color.WHITE,maxf(2.0,r*.10),true);draw_circle(at,r*.34,BLUE);draw_circle(at,r*.14,Color(0,.05,.08))

const ART := preload("res://scripts/item_art.gd")
func _draw() -> void:
	if army==null or not _main.visible: return
	var px := roundi(11.0*_scale)
	var middle := _main.position+_main.size*.5;var r := _main.size.x*.5
	draw_circle(middle,r,DARK);draw_arc(middle,r-1.5,0,TAU,32,Color(BLUE,.9 if open else .45),2.0,true)
	for spot in [Vector2(-.36,.08),Vector2(.36,.08),Vector2(0,-.34)]:
		var at: Vector2 = middle+spot*r
		draw_colored_polygon(PackedVector2Array([at+Vector2(0,-r*.24),at+Vector2(r*.22,0),at+Vector2(0,r*.24),at+Vector2(-r*.22,0)]),BLUE if spot.x!=0.0 else AMBER)
	_text("SQUAD",middle+Vector2(0,r*.72),px,Color.WHITE)
	if _home.visible:
		middle = _home.position+_home.size*.5
		var alarm: bool = army.remote.hurt_flash>0.0
		draw_circle(middle,r,Color(.42,.03,.02,.9) if alarm else DARK);draw_arc(middle,r-1.5,0,TAU,32,Color(1,.3,.2) if alarm else AMBER,2.4,true)
		_person(middle-Vector2(0,r*.12),r*.62,Color.WHITE)
		_text("RETURN",middle+Vector2(0,r*.76),px,Color.WHITE)
	if _swap.visible:
		middle = _swap.position+_swap.size*.5
		draw_circle(middle,r,DARK);draw_arc(middle,r-1.5,0,TAU,32,BLUE,2.4,true)
		if army.remote.on_screen: _eye(middle-Vector2(0,r*.14),r*.52)
		else: _tablet(middle-Vector2(0,r*.14),r*.62)
		_text("EYES" if army.remote.on_screen else "SCREEN",middle+Vector2(0,r*.76),px,Color.WHITE)
	_draw_bag(px)
	if asking>=0:
		var who: String = army.remote.name_of(null if asking==1 or asking-2>=army.robots.size() else army.robots[asking-2])
		draw_style_box(_frame(false),Rect2(size.x*.5-190.0*_scale,_ways[0].position.y-44.0*_scale,380.0*_scale,36.0*_scale))
		_text("HOW DO YOU WANT TO CONTROL IT?",Vector2(size.x*.5,_ways[0].position.y-19.0*_scale),roundi(19*_scale),Color.WHITE)
		for index in 2:
			var box := Rect2(_ways[index].position,_ways[index].size);var at := box.position+Vector2(box.size.x*.5,box.size.y*.36)
			draw_style_box(_frame(army.remote.by_screen==(index==0)),box)
			if index==0: _tablet(at,34.0*_scale)
			else: _eye(at,30.0*_scale)
			_text("REMOTE SCREEN" if index==0 else who+"'S EYES",box.position+Vector2(box.size.x*.5,box.size.y*.74),roundi(18*_scale),Color.WHITE)
			_text("STAY HERE, USE THE HANDHELD" if index==0 else "SEE ONLY WHAT IT SEES",box.position+Vector2(box.size.x*.5,box.size.y*.90),px,Color(.72,.84,.88))
		if _ways[2].visible:
			var box := Rect2(_ways[2].position,_ways[2].size);draw_style_box(_frame(false),box)
			_text("SWITCH IT OFF · INTO MY BACKPACK",box.get_center()+Vector2(0,6.0*_scale),roundi(18*_scale),AMBER)
	if _pack.visible:
		var box := Rect2(_pack.position,_pack.size);draw_style_box(_frame(false),box)
		_text("ALL TO BACKPACK",box.get_center()+Vector2(0,5.0*_scale),roundi(14*_scale),AMBER)
	for index in _units.size():
		if not _units[index].visible: continue
		var box := Rect2(_units[index].position,_units[index].size);var ally: Node3D = army.robots[index-2] if index>1 and index-2<army.robots.size() else null
		var here: bool = (index==0 and not army.remote.on) or (index==1 and army.remote.on and army.remote.driving==null) or (ally!=null and army.remote.driving==ally)
		draw_style_box(_frame(here),box)
		var share := 1.0;var label := "YOU";var spot := box.position+Vector2(box.size.x*.5,box.size.x*.44)
		if index==0: _person(spot,box.size.x*.36,Color.WHITE);share = Stats.health/100.0
		elif index==1:
			label = "SUIT";share = (army.remote.hull/100.0 if army.remote.on and army.remote.driving==null else 1.0) if army.remote.suit_wait<=0.0 else 1.0-army.remote.suit_wait/25.0
			if not ART.draw(self,"Exo Suit",spot,box.size.x*.40): _person(spot,box.size.x*.36,AMBER)
		elif ally!=null:
			label = ally.kind.to_upper();share = ally.health/ally.full() if ally.alive() else 1.0-ally.broken/40.0
			if not ART.draw(self,str(ally.spec().item),spot,box.size.x*.42): draw_circle(spot,box.size.x*.2,BLUE)
			if not ally.alive(): draw_rect(box,Color(0,0,0,.55));_text("%d s"%ceili(ally.broken),spot+Vector2(0,4),px+3,AMBER)
		elif index-2-army.robots.size()<_packed.size():       # switched off, in the backpack
			var kind: String = _packed[index-2-army.robots.size()];label = "OFF";share = army.asleep[kind][-1]
			if not ART.draw(self,str(KINDS.ALLIES[kind].item),spot,box.size.x*.42): draw_circle(spot,box.size.x*.2,BLUE)
			draw_rect(box,Color(0,0,0,.45));_text(kind.to_upper(),spot+Vector2(0,4),px,Color(.80,.88,.92))
		_text(label,box.position+Vector2(box.size.x*.5,box.size.y-13.0*_scale),px,Color.WHITE)
		var line := Rect2(box.position+Vector2(6,box.size.y-8.0*_scale),Vector2(box.size.x-12,4.0*_scale))
		draw_rect(line,Color(1,1,1,.16));line.size.x *= clampf(share,0,1)
		draw_rect(line,Color(1,.30,.2) if share<.3 else (AMBER if share<.6 or (ally!=null and not ally.alive()) else Color(.42,.95,.68)))
	for index in 3:
		if not _orders[index].visible: continue
		var box := Rect2(_orders[index].position,_orders[index].size);var on: bool = army.order==KINDS_ORDERS[index]
		draw_style_box(_frame(on),box)
		_text(ORDER_TEXT[KINDS_ORDERS[index]],box.get_center()+Vector2(0,5.0*_scale),roundi(14*_scale),Color.WHITE if on else Color(.72,.84,.88))

## What COLLECT would take, and the places of the machine's bag.
func _draw_bag(px: int) -> void:
	var remote: Node = army.remote;var thing: Node3D = remote.bag.target()
	if thing!=null and not player.camera.is_position_behind(thing.global_position):
		var at: Vector2 = player.camera.unproject_position(thing.global_position+Vector3.UP*.15);var r := 22.0*_scale
		if remote.on_screen: at = remote.screen.fit(size)*at;r *= .6
		for turn in 4:
			var way := Vector2(1,1).rotated(turn*PI*.5)
			draw_polyline(PackedVector2Array([at+way*r-Vector2(way.x,0)*r*.5,at+way*r,at+way*r-Vector2(0,way.y)*r*.5]),AMBER,2.4*_scale)
		_text(preload("res://scripts/floating_things.gd").label(thing).to_upper(),at+Vector2(0,r+16.0*_scale),px+1,Color.WHITE)
	if not remote.on or open: return
	var hold: Array = remote.bag.hold_of(remote.driving);var count: int = remote.bag.places(remote.driving);var each := 34.0*_scale
	var line := mini(count,6);var start := Vector2(_home.position.x-10.0*_scale-line*each,_home.position.y+14.0*_scale)
	_text("%s BAG %d/%d"%[remote.name_of(remote.driving),hold.size(),count],start+Vector2(line*each*.5,-5.0*_scale),px+1,Color.WHITE)
	for index in maxi(count,hold.size()):
		@warning_ignore("integer_division")
		var box := Rect2(start+Vector2(index%line,index/line)*each,Vector2.ONE*(each-3.0*_scale))
		draw_style_box(_frame(index<hold.size()),box)
		if index<hold.size():
			if not ART.draw(self,str(hold[index].item),box.get_center(),each*.36): _text(str(hold[index].item).left(4),box.get_center(),px-1,Color.WHITE)
			if int(hold[index].count)>1: _text(str(hold[index].count),box.end-Vector2(8,3)*_scale,px,Color.WHITE)

var _boxes := {}
func _frame(on: bool) -> StyleBoxFlat:
	if not _boxes.has(on):
		var made := StyleBoxFlat.new();made.bg_color = Color(.05,.24,.31,.92) if on else DARK;made.set_corner_radius_all(10);made.set_border_width_all(2);made.border_color = Color(BLUE,.95 if on else .22);_boxes[on] = made
	return _boxes[on]
