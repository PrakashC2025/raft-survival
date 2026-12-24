extends Control
## The vitals block in the top-right corner: health, food and water bars, stamina and
## air when they matter, food benefits and a short hint when something runs low.
## It redraws only when something it shows has changed.
const RULES := preload("res://scripts/food_rules.gd")
const ICONS := preload("res://scripts/ui_icons.gd")
const SURFACE := preload("res://scripts/ui_surface.gd")
const GUIDE := preload("res://scripts/item_guide.gd")
const WILD := preload("res://scripts/wild_fruits.gd")
const HEALTH := 0
const FOOD := 1
const WATER := 2
const STAMINA := 3
const AIR := 4
const NAMES := ["HEALTH","FOOD","WATER","STAMINA","AIR"]
const COLORS := [Color("ff3b4e"),Color("ff9414"),Color("1f8fff"),Color("34c94f"),Color("17c9cf")]
const LOW := 25.0

var hud: Control
var unit := 1.0
var hint := ""
var values := [100.0,100.0,100.0,100.0,100.0]
var ghosts := [100.0,100.0,100.0,100.0,100.0]
var pulses := [0.0,0.0,0.0,0.0,0.0]
var _holds := [0.0,0.0,0.0,0.0,0.0]
var _known := false
var _extra: Array[int] = []
var _signature: Array = []
var _hint_for := -2
var _hint_dirty := true
var redraws := 0

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	Inventory.changed.connect(func():_hint_dirty=true)
	hide()

## Everything the bars show, in the order of NAMES.
static func read(player: Node) -> Array:
	var result := [Stats.health,Stats.hunger,Stats.thirst,100.0,100.0]
	var progress: Node = player.get_node_or_null("SurvivalProgression") if player!=null else null
	if progress!=null:
		result[STAMINA]=float(progress.stamina);result[AIR]=float(progress.oxygen)
	return result

## The strongest safe thing in the bag for a low bar, or "". Unknown wild fruit is never suggested.
static func best_item(stat: int) -> String:
	if stat==HEALTH:
		for aid in ["Medkit","Bandage"]:
			if Inventory.total(aid)>0:return aid
	var column: int = 2 if stat==HEALTH else (0 if stat==FOOD else 1)
	var best := ""
	var most := 0
	for key in Inventory.items:
		var item := str(key)
		if Inventory.total(item)<=0 or WILD.KINDS.has(item):continue
		var effects := RULES.effects(item)
		if effects.is_empty() or int(effects[2])<0 or int(effects[column])<=most:continue
		best=item;most=int(effects[column])
	return best

static func advice(stat: int) -> String:
	if stat==AIR:return "Swim up for air"
	if stat==STAMINA:return "Stand still to rest"
	var item := best_item(stat)
	if not item.is_empty():
		var verb: String = "Use" if item in ["Medkit","Bandage"] else ("Drink" if RULES.is_drink(item) else "Eat")
		return "%s %s" % [verb,GUIDE.label(item)]
	return ["Cook a meal or make a Bandage","Eat cooked food: fish or fruit","Drink clean water: boil seawater"][stat]

## Top right corner of the block is `corner`; returns the block's rectangle.
func layout(corner: Vector2, scale_factor: float) -> Rect2:
	unit=scale_factor
	var height := 90.0
	if not _extra.is_empty():height+=22.0
	if not hint.is_empty():height+=21.0
	position=Vector2(corner.x-268.0*unit,corner.y)
	size=Vector2(268.0,height)*unit
	return Rect2(position,size)

func _process(delta: float) -> void:
	var shown: bool = hud.visible and not hud._feedback_only() and not hud.gameplay_input_blocked()
	if not shown:
		visible=false
		return
	advance(delta,read(hud._get_player()))
	if not visible:
		visible=true
		_signature.clear()
	var now := Time.get_ticks_msec()
	var low := _lowest()
	var blink: int = int(now/110)%16 if low>=0 else -1
	var next: Array = [size,hint,blink]
	for index in 5:
		next.append(roundi(values[index]));next.append(roundi(ghosts[index]));next.append(ceili(pulses[index]*20.0))
	for id in Stats.buffs:
		next.append(id);next.append(ceili(float(Stats.buffs[id])/RULES.MAX_BUFF_SECONDS*120.0))
	next.append(_extra.duplicate())
	if next!=_signature:
		_signature=next
		redraws+=1
		queue_redraw()

## The most urgent low bar, or -1.
func _lowest() -> int:
	var result := -1
	var least := 1000.0
	for index in 5:
		var limit := 10.0 if index==STAMINA else LOW
		if values[index]<=limit and values[index]<least:
			result=index;least=values[index]
	return result

func advance(delta: float, now_values: Array) -> void:
	for index in 5:
		var value := clampf(float(now_values[index]),0.0,100.0)
		# A sudden loss leaves a pale segment behind and pulses; slow drain does not.
		if _known and value<values[index]-0.75:
			if _holds[index]<=0.0:ghosts[index]=maxf(ghosts[index],values[index])
			_holds[index]=0.55;pulses[index]=0.7
		values[index]=value
		pulses[index]=maxf(0.0,pulses[index]-delta)
		if _holds[index]>0.0:_holds[index]-=delta
		elif ghosts[index]>value:ghosts[index]=maxf(value,ghosts[index]-delta*55.0)
		if ghosts[index]<value:ghosts[index]=value
	_known=true
	var player: Node = hud._get_player()
	var progress: Node = player.get_node_or_null("SurvivalProgression") if player!=null else null
	var extra: Array[int] = []
	if values[STAMINA]<80.0:extra.append(STAMINA)
	if values[AIR]<99.0 or (progress!=null and progress.diving_tank and player.is_swimming):extra.append(AIR)
	_extra=extra
	var low := _lowest()
	if low!=_hint_for or _hint_dirty:
		_hint_for=low;_hint_dirty=false
		hint="" if low<0 else advice(low)

static func glyph(canvas: CanvasItem, stat: int, center: Vector2, r: float) -> void:
	var ink := Color.WHITE
	match stat:
		HEALTH:
			canvas.draw_rect(Rect2(center-Vector2(r*.22,r*.66),Vector2(r*.44,r*1.32)),ink)
			canvas.draw_rect(Rect2(center-Vector2(r*.66,r*.22),Vector2(r*1.32,r*.44)),ink)
		FOOD:
			# A drumstick: meat, bone and knuckle.
			canvas.draw_circle(center+Vector2(r*.18,-r*.18),r*.48,ink)
			canvas.draw_line(center+Vector2(r*.05,-r*.05),center+Vector2(-r*.46,r*.46),ink,r*.24,true)
			canvas.draw_circle(center+Vector2(-r*.6,r*.4),r*.17,ink);canvas.draw_circle(center+Vector2(-r*.4,r*.6),r*.17,ink)
		WATER:
			canvas.draw_circle(center+Vector2(0,r*.2),r*.46,ink)
			canvas.draw_colored_polygon(PackedVector2Array([center+Vector2(0,-r*.72),center+Vector2(r*.42,0),center+Vector2(-r*.42,0)]),ink)
		STAMINA:
			canvas.draw_colored_polygon(PackedVector2Array([center+Vector2(r*.12,-r*.75),center+Vector2(-r*.45,r*.14),center+Vector2(-r*.02,r*.06)]),ink)
			canvas.draw_colored_polygon(PackedVector2Array([center+Vector2(-r*.12,r*.75),center+Vector2(r*.45,-r*.14),center+Vector2(r*.02,-r*.06)]),ink)
		AIR:
			canvas.draw_arc(center+Vector2(-r*.15,r*.18),r*.4,0,TAU,20,ink,r*.17,true)
			canvas.draw_arc(center+Vector2(r*.36,-r*.34),r*.22,0,TAU,14,ink,r*.14,true)

## One bar: dark track, pale "just lost" segment, colour fill with a gloss line.
static func bar(canvas: CanvasItem, rect: Rect2, color: Color, value: float, ghost: float, glow: float) -> void:
	var radius := rect.size.y*.45
	canvas.draw_style_box(SURFACE.style(radius,Color(0.02,0.035,0.055,.96)),rect)
	var inner := rect.grow(-2.0)
	if ghost>value+.5:
		canvas.draw_style_box(SURFACE.style(radius-2,color.lerp(Color.WHITE,.68)),Rect2(inner.position,Vector2(maxf(radius,inner.size.x*ghost/100.0),inner.size.y)))
	if value>0.0:
		var fill := Rect2(inner.position,Vector2(maxf(radius,inner.size.x*value/100.0),inner.size.y))
		var paint := color.lerp(Color.WHITE,glow)
		canvas.draw_style_box(SURFACE.style(radius-2,paint),fill)
		if fill.size.x>radius*2.0:
			canvas.draw_rect(Rect2(fill.position+Vector2(radius*.5,1),Vector2(fill.size.x-radius,fill.size.y*.3)),Color(1,1,1,.28))
	canvas.draw_style_box(SURFACE.style(radius,Color(1,1,1,.22+glow),false,1.0),rect)

func _text(value: String, at: Vector2, px: int, color: Color, wide: float=-1.0, align: int=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font,at,value,align,wide,px,maxi(3,px/4),Color(0,0.01,0.03,.9))
	draw_string(font,at,value,align,wide,px,color)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE*unit)
	var box := Rect2(Vector2.ZERO,size/unit)
	var time := float(Time.get_ticks_msec())
	var beat := 0.5+0.5*sin(time*0.009)
	var low := _lowest()
	# Solid navy plate with a pale edge: the same contrast over noon sea and night.
	draw_style_box(SURFACE.style(16,Color(0,0,0,.35)),Rect2(box.position+Vector2(0,3),box.size))
	draw_style_box(SURFACE.style(15,Color(0.035,0.075,0.12,.90)),box)
	var edge := Color(1,1,1,.30) if low<0 else Color(1,.32,.26,.55+.45*beat)
	draw_style_box(SURFACE.style(15,edge,false,2.0),box)
	var y := 8.0
	for stat in [HEALTH,FOOD,WATER]:
		_row(stat,Rect2(8,y,252,23),beat,true)
		y+=26.0
	if not _extra.is_empty():
		var wide := 252.0 if _extra.size()==1 else 123.0
		for index in _extra.size():
			_row(_extra[index],Rect2(8+index*129.0,y+1,wide,19),beat,false)
		y+=22.0
	if not hint.is_empty():
		draw_style_box(SURFACE.style(8,Color("7d1620").lerp(Color("b5252f"),beat)),Rect2(6,y+1,256,19))
		var px := 13
		while px>10 and ThemeDB.fallback_font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>246:px-=1
		_text(hint,Vector2(10,y+15),px,Color.WHITE,248,HORIZONTAL_ALIGNMENT_CENTER)
	# Food benefits: a column of small badges whose ring runs down with the time.
	var slot := 0
	for id in Stats.buffs:
		if not RULES.BUFFS.has(id):continue
		var center := Vector2(-15,13+slot*27.0)
		var tint: Color = RULES.BUFFS[id].color
		draw_circle(center,12.5,Color(0.035,0.075,0.12,.94))
		draw_arc(center,11.0,-PI*.5,-PI*.5+TAU*clampf(float(Stats.buffs[id])/RULES.MAX_BUFF_SECONDS,0.03,1.0),32,tint,2.6,true)
		buff_glyph(self,str(id),center,7.5,tint)
		slot+=1
	draw_set_transform(Vector2.ZERO)

func _row(stat: int, rect: Rect2, beat: float, big: bool) -> void:
	var value: float = values[stat]
	var limit := 10.0 if stat==STAMINA else LOW
	var low := value<=limit
	var glow := 0.0
	if low:glow=.30*beat
	if pulses[stat]>0.0:glow=maxf(glow,.55*pulses[stat]/0.7)
	var r := rect.size.y*.5
	var badge := rect.position+Vector2(r,r)
	var swell: float = 1.0+(.22*pulses[stat]/0.7)+(.08*beat if low else 0.0)
	draw_circle(badge,r*swell+1.5,Color(1,1,1,.9))
	draw_circle(badge,r*swell,COLORS[stat])
	glyph(self,stat,badge,r*swell*.92)
	var number_wide := 40.0 if big else 30.0
	var track := Rect2(rect.position+Vector2(rect.size.y+7,2),Vector2(rect.size.x-rect.size.y-10-number_wide,rect.size.y-4))
	bar(self,track,COLORS[stat],value,ghosts[stat],glow)
	if big:_text(NAMES[stat],track.position+Vector2(8,track.size.y-5),11,Color.WHITE)
	var ink := Color.WHITE
	if low:ink=Color(1,.55,.45).lerp(Color.WHITE,beat)
	_text(str(ceili(value)),Vector2(rect.end.x-number_wide,rect.position.y+rect.size.y*.5+(7 if big else 5)),20 if big else 14,ink,number_wide,HORIZONTAL_ALIGNMENT_RIGHT)

static func buff_glyph(canvas: CanvasItem, id: String, center: Vector2, r: float, tint: Color) -> void:
	match id:
		"energy":
			canvas.draw_colored_polygon(PackedVector2Array([center+Vector2(r*.12,-r*.9),center+Vector2(-r*.55,r*.16),center+Vector2(-r*.02,r*.08)]),tint)
			canvas.draw_colored_polygon(PackedVector2Array([center+Vector2(-r*.12,r*.9),center+Vector2(r*.55,-r*.16),center+Vector2(r*.02,-r*.08)]),tint)
		"full":
			canvas.draw_circle(center+Vector2(r*.2,-r*.2),r*.55,tint)
			canvas.draw_line(center,center+Vector2(-r*.65,r*.65),tint,r*.3,true)
		"fresh":
			canvas.draw_circle(center+Vector2(0,r*.25),r*.55,tint)
			canvas.draw_colored_polygon(PackedVector2Array([center+Vector2(0,-r*.9),center+Vector2(r*.5,0),center+Vector2(-r*.5,0)]),tint)
		"warm":
			canvas.draw_circle(center+Vector2(0,r*.25),r*.6,tint)
			canvas.draw_colored_polygon(PackedVector2Array([center+Vector2(r*.15,-r),center+Vector2(r*.55,0),center+Vector2(-r*.55,0)]),tint)
			canvas.draw_circle(center+Vector2(0,r*.38),r*.27,Color(1,.9,.55))
		"mend":
			canvas.draw_rect(Rect2(center-Vector2(r*.24,r*.75),Vector2(r*.48,r*1.5)),tint)
			canvas.draw_rect(Rect2(center-Vector2(r*.75,r*.24),Vector2(r*1.5,r*.48)),tint)
