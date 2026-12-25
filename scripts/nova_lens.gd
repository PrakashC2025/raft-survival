extends Control
## What the survivor can tell about the thing in front of them.
##  - With Nova folded up in the bag: a torn page of field notes with the signs a careful person
##    looks for (birds, sap, thorns). It never says "poison"; the player decides.
##  - With Nova beside you: brackets lock on, a scan line runs down, and a clean card names
##    it in English and Tamil with a verdict and what it gives.
##  - Eating or scanning something once makes it known for good.
## It also marks the few things the story needs now with a soft pulsing diamond,
## so the player never has to try every plant. It never takes input.
const FRUIT := preload("res://scripts/wild_fruits.gd")
const FOOD := preload("res://scripts/food_rules.gd")
const TAMIL := preload("res://textures/ui/fonts/noto_sans_tamil.woff2")
const CYAN := Color(.36,.88,1.0)
const GOOD := Color(.42,.95,.55)
const BAD := Color(1.0,.33,.22)
const GOLD := Color(1.0,.80,.36)
const REACH := 9.0
const MARK_REACH := 38.0
const INFO := {
	"Banyan":["Banyan","ஆலமரம்","TREE","Its hanging roots grow into new trunks. One tree can become a forest.","Old and wide. Roots hang down like ropes."],
	"Kapok":["Kapok","இலவம் மரம்","TREE","Tall and light. Its pods hold cotton that floats.","Very tall, with fins at the foot of the trunk."],
	"Mango":["Mango","மாமரம்","TREE","Fruit hangs on long stalks. New leaves come out copper red.","Dark round crown, long hanging leaves. It smells of sap."],
	"Apple":["Apple","ஆப்பிள் மரம்","TREE","A hill-country tree. Someone planted this one with love.","Low and crooked, with rough grey bark. Red fruit!"],
	"Jackfruit":["Jackfruit","பலா மரம்","TREE","The fruit grows straight out of the trunk. The biggest tree fruit on Earth.","Huge spiny things grow right on the trunk."],
	"Neem":["Neem","வேப்ப மரம்","TREE","Bitter leaves that clean wounds. Resting under it helps you heal.","Feathery leaves, a clean bitter smell. Grandmother trusted this tree."],
	"Lantern":["Lantern Tree","ஒளி மரம்","LIVING LIGHT","My maker grew these from glowing fungus. No power, no signal. AEON cannot see them.","It shines by itself. No fire, no wire. How?"],
	"Bamboo":["Bamboo","மூங்கில்","TREE","A grass, not a tree. Stronger than it looks.","Hollow green poles that knock in the wind."],
	"Root Gate":["Root Gate","வேர் மூடிய வாசல்","OBSTACLE","A hundred years of roots. An axe will open it.","Roots as thick as my arm. They can be cut."],
	"Temple Lamp":["Stone Lamp","கல் விளக்கு","LAMP","Granite, about a thousand years old. It needs a real flame.","Someone carved this so that it would never go out."],
	"Boar":["Wild Boar","காட்டுப்பன்றி","ANIMAL","Charges in a straight line. Step aside.","Fresh tracks. It is watching me."],
	"Crab":["Crab","நண்டு","ANIMAL","Good food once it is cooked.","Quick, and it pinches."],
	"Turtle":["Sea Turtle","கடல் ஆமை","ANIMAL","Slow on sand, fast in water.","It does not seem afraid of me."],
	"Crocodile":["Crocodile","முதலை","DANGER","Its bite is the danger. Stay off the waterline.","Keep away from the water's edge."],
	"Skimmer":["Skimmer","பறக்கும் இயந்திரம்","MACHINE","The red eye flares just before it fires.","The eye glows. That must be the weak spot."],
	"Stalker":["Stalker","வேட்டை இயந்திரம்","MACHINE","Shoot the legs to slow it, the core to stop it.","Heavy steps. The chest glows."],
	"Warden":["Warden","காவல் இயந்திரம்","MACHINE","Only the red core in its chest is weak.","It is huge. There is a red light in its chest."],
}
var player: CharacterBody3D
var _key := ""
var _target: Node3D
var _hold := 0.0          # how long the same thing has been in view
var _shown := 0.0
var _clock := 0.0
var _marks: Array[Node3D] = []
var _look := 0.0
var _was := false

func _ready() -> void:
	name = "NovaLens"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player = get_parent().get_parent() as CharacterBody3D

func progress() -> Node: return player.get_node_or_null("SurvivalProgression")
## NOVA is there from the first minute, so the clean card always is. The torn
## page stays for a time when it is folded up in the bag.
func has_nova() -> bool:
	var director := player.get_node_or_null("RobotDirector") if is_instance_valid(player) else null
	var nova: Node3D = director.nova() if director!=null else null
	return nova==null or not nova.carried
func knows(key: String) -> bool: return progress()!=null and int(progress().events.get("known:"+key,0))>0
func learn(key: String) -> void:
	if progress()!=null and not knows(key):
		progress().events["known:"+key] = 1
		player.call("_queue_save")

## The nearest parent that says what it is.
static func subject(node: Node) -> Node3D:
	while node!=null and node is Node3D:
		if node.has_meta("lens") or node.is_in_group("robot") or node.is_in_group("huntable_animal"): return node as Node3D
		node = node.get_parent()
	return null
static func key_of(node: Node3D) -> String:
	if node==null: return ""
	if node.has_meta("lens"): return str(node.get_meta("lens"))
	return str(node.get("species"))

func _blocked() -> bool:
	var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return GameSettings.is_open or Stats.health<=0.0 or (overlay!=null and bool(overlay.call("gameplay_input_blocked"))) or player.get("build_mode")==true

func _process(delta: float) -> void:
	if not is_instance_valid(player): return
	if size!=get_viewport_rect().size: size = get_viewport_rect().size
	_clock += delta
	var found: Node3D = null
	if not _blocked() and player.get("aim_valid")==true and is_instance_valid(player.get("aim_collider")):
		var node := subject(player.get("aim_collider"))
		var director := player.get_node_or_null("RobotDirector")
		var fighting: bool = director!=null and not director.robots().is_empty()
		if node!=null and player.global_position.distance_to(node.global_position)<(24.0 if node.is_in_group("robot") else REACH) and (not fighting or node.is_in_group("robot")):
			if FRUIT.KINDS.has(key_of(node)) or INFO.has(key_of(node)): found = node
	if found!=null:
		if found!=_target or key_of(found)!=_key: _target = found;_key = key_of(found);_hold = 0.0;_shown = minf(_shown,.35)
		_hold += delta
	_shown = move_toward(_shown,1.0 if found!=null and _hold>.18 else 0.0,delta*(4.0 if found!=null else 5.0))
	if found!=null and has_nova() and _hold>1.1: learn(_key)
	_look -= delta
	if _look<=0.0: _look = .5;_find_marks()
	var live := _shown>0.0 or not _marks.is_empty()
	if live or _was: queue_redraw()
	_was = live

func _find_marks() -> void:
	_marks.clear()
	if _blocked(): return
	for node in get_tree().get_nodes_in_group("story_glint"):
		if node is Node3D and node.is_visible_in_tree() and node.global_position.distance_to(player.global_position)<MARK_REACH: _marks.append(node)
	# Long grass is worth picking only while rope is short.
	if not Inventory.has("Rope",5):
		for garden in get_tree().get_nodes_in_group("island_wild_plants"):
			if garden.global_position.distance_to(player.global_position)>60.0: continue
			for index in garden.targets.size():
				if _marks.size()>=6: return
				if int(garden.records[index].kind)==garden.FIBRE and garden.targets[index].collision_layer!=0 and garden.targets[index].global_position.distance_to(player.global_position)<14.0: _marks.append(garden.targets[index])

# ------------------------------------------------------------------ drawing
func _text(value: String, at: Vector2, px: int, tint: Color, font: Font = null) -> void:
	draw_string(font if font!=null else ThemeDB.fallback_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

func _wrap(value: String, wide: float, px: int) -> PackedStringArray:
	var font := ThemeDB.fallback_font;var rows := PackedStringArray();var row := ""
	for word in value.split(" "):
		var trial := word if row.is_empty() else row+" "+word
		if font.get_string_size(trial,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>wide and not row.is_empty(): rows.append(row);row = word
		else: row = trial
	if not row.is_empty(): rows.append(row)
	return rows

func _draw() -> void:
	if not is_instance_valid(player) or _blocked(): return
	var unit := clampf(size.y/720.0,.8,1.5)
	_draw_marks(unit)
	if _shown<=0.0: return
	if has_nova(): _draw_scan(unit)
	else: _draw_notes(unit)

func _draw_marks(unit: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera==null: return
	for node in _marks:
		if not is_instance_valid(node): continue
		var at := node.global_position+Vector3.UP*(1.9 if node.is_in_group("story_glint") else .85)
		if camera.is_position_behind(at): continue
		var spot := camera.unproject_position(at)
		var away := node.global_position.distance_to(player.global_position)
		var fade := smoothstep(MARK_REACH,MARK_REACH*.7,away)*smoothstep(1.2,2.4,away)
		if fade<=0.0: continue
		var beat := .5+.5*sin(_clock*3.2+node.get_instance_id()%7)
		var r := lerpf(6.5,8.5,beat)*unit
		var diamond := func(k: float) -> PackedVector2Array: return PackedVector2Array([spot+Vector2(0,-k),spot+Vector2(k*.72,0),spot+Vector2(0,k),spot+Vector2(-k*.72,0)])
		draw_colored_polygon(diamond.call(r*2.1),Color(GOLD,.13*fade))
		draw_colored_polygon(diamond.call(r),Color(0,0,0,.5*fade))
		draw_colored_polygon(diamond.call(r*.72),Color(GOLD,(.75+.25*beat)*fade))

## Everything the card says, for drawing and for tests.
func card(key: String) -> Dictionary:
	if FRUIT.KINDS.has(key):
		var data: Dictionary = FRUIT.KINDS[key]
		var sure := has_nova() or knows(key)
		var gives: Array = FOOD.effects(key)
		var chips := []
		if sure:
			for index in 3:
				if int(gives[index])!=0: chips.append([["Food","Water","Health"][index],int(gives[index])])
		return {"name":key if sure else "Unknown fruit","tamil":data.tamil if sure else "","badge":("SAFE TO EAT" if data.safe else "POISON") if sure else "NOT SURE",
			"tint":(GOOD if data.safe else BAD) if sure else GOLD,"chips":chips,"text":data.fact if sure else data.clue}
	var info: Array = INFO[key]
	var tint := BAD if info[2] in ["DANGER","MACHINE"] else (GOLD if info[2] in ["OBSTACLE","LAMP"] else CYAN)
	return {"name":info[0],"tamil":info[1],"badge":info[2],"tint":tint,"chips":[],"text":info[3] if has_nova() else info[4]}

func _spot() -> Rect2:
	# The object's place on the screen, for the brackets.
	var camera := get_viewport().get_camera_3d()
	var unit := clampf(size.y/720.0,.8,1.5)
	var middle := size*.5;var half := 60.0*unit
	if camera!=null and is_instance_valid(_target):
		var at := _target.global_position+Vector3.UP*(1.25 if FRUIT.KINDS.has(_key) else .9)
		if _key in ["Banyan","Kapok","Mango","Bamboo","Apple","Jackfruit","Neem","Lantern"] : at = player.aim_point
		if _target.has_method("chest"): at = _target.chest()
		if not camera.is_position_behind(at):
			middle = camera.unproject_position(at)
			half = clampf(size.y*.62/maxf(1.0,camera.global_position.distance_to(at)),44*unit,150*unit)
	return Rect2(middle-Vector2.ONE*half,Vector2.ONE*half*2.0)

func _draw_scan(unit: float) -> void:
	var info := card(_key);var tint: Color = info.tint
	var ease_in := 1.0-pow(1.0-_shown,3.0)
	var box := _spot().grow((1.0-ease_in)*46.0*unit)
	var arm := box.size.x*.20
	for corner in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
		var at: Vector2 = box.position+box.size*corner
		var way: Vector2 = Vector2.ONE-corner*2.0
		for pair in [Vector2(way.x*arm,0),Vector2(0,way.y*arm)]:
			draw_line(at,at+pair,Color(0,0,0,.4*_shown),4.5*unit,true)
			draw_line(at,at+pair,Color(tint,.95*_shown),2.2*unit,true)
	if _hold<1.1:
		var y := box.position.y+box.size.y*smoothstep(.1,1.0,_hold)
		for trail in 9: draw_line(Vector2(box.position.x+4,y-trail*2.6*unit),Vector2(box.end.x-4,y-trail*2.6*unit),Color(CYAN,(.55-.06*trail)*_shown),1.6*unit)
	# The card sits right of the target, or left when there is no room.
	var wide := 268.0*unit;var px := int(14*unit)
	var rows := _wrap(info.text,wide-32*unit,px)
	var tall := (92.0+rows.size()*19.0+(34.0 if not info.chips.is_empty() else 0.0))*unit
	var room := Rect2(size.x*.14,size.y*.17,size.x*.72,size.y*.60)
	var at := Vector2(box.end.x+26*unit,box.position.y)
	if at.x+wide>room.end.x: at.x = box.position.x-26*unit-wide
	at.x = clampf(at.x,room.position.x,maxf(room.position.x,room.end.x-wide));at.y = clampf(at.y,room.position.y,maxf(room.position.y,room.end.y-tall))
	at.y += (1.0-ease_in)*14*unit
	var from := Vector2(box.end.x if at.x>box.position.x else box.position.x,box.position.y+arm*.5)
	var to := Vector2(at.x if at.x>box.position.x else at.x+wide,at.y+24*unit)
	draw_line(from,from.lerp(to,ease_in),Color(tint,.6*_shown),1.4*unit,true)
	var glass := StyleBoxFlat.new();glass.bg_color = Color(.012,.050,.066,.84*_shown);glass.set_corner_radius_all(int(10*unit));glass.corner_detail = 6
	glass.border_color = Color(tint,.55*_shown);glass.border_width_top = int(maxf(2,2.5*unit));glass.shadow_color = Color(0,0,0,.30*_shown);glass.shadow_size = int(8*unit)
	draw_style_box(glass,Rect2(at,Vector2(wide,tall)))
	var reveal := clampf((_hold-.15)/.8,0,1)
	var name_text: String = info.name
	_text(name_text.left(ceili(name_text.length()*clampf(reveal*2.0,0,1))),at+Vector2(16,30)*unit,int(20*unit),Color(1,1,1,_shown))
	_text(info.tamil,at+Vector2(16,53)*unit,int(16*unit),Color(CYAN,.95*_shown*clampf(reveal*2.0-.4,0,1)),TAMIL)
	var sure := smoothstep(.55,.85,reveal)*_shown
	var badge_px := int(12*unit);var badge_wide := ThemeDB.fallback_font.get_string_size(info.badge,HORIZONTAL_ALIGNMENT_LEFT,-1,badge_px).x+34*unit
	var pill := StyleBoxFlat.new();pill.bg_color = Color(tint,.20*sure);pill.border_color = Color(tint,.9*sure);pill.set_border_width_all(1);pill.set_corner_radius_all(int(11*unit))
	draw_style_box(pill,Rect2(at+Vector2(16,63)*unit,Vector2(badge_wide,22*unit)))
	_sign(at+Vector2(29,74)*unit,5.0*unit,tint,sure,info.badge)
	_text(info.badge,at+Vector2(16*unit+24*unit,78*unit),badge_px,Color(tint.lightened(.35),sure))
	var y := at.y+106*unit
	for row in rows: _text(row,Vector2(at.x+16*unit,y),px,Color(.86,.94,.95,sure));y += 19*unit
	var x := at.x+16*unit
	for chip in info.chips:
		var word := "%s %+d"%chip;var chip_tint: Color = GOOD if int(chip[1])>0 else BAD
		var chip_wide := ThemeDB.fallback_font.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,badge_px).x+16*unit
		var body := StyleBoxFlat.new();body.bg_color = Color(chip_tint,.15*sure);body.set_corner_radius_all(int(6*unit))
		draw_style_box(body,Rect2(x,y-4*unit,chip_wide,22*unit));_text(word,Vector2(x+8*unit,y+11.5*unit),badge_px,Color(chip_tint.lightened(.3),sure));x += chip_wide+6*unit

## Shape as well as colour, so the verdict is clear without seeing red or green.
func _sign(at: Vector2, r: float, tint: Color, alpha: float, badge: String) -> void:
	var ink := Color(tint.lightened(.2),alpha)
	if badge=="SAFE TO EAT": draw_polyline(PackedVector2Array([at+Vector2(-r,0),at+Vector2(-r*.25,r*.75),at+Vector2(r,-r*.8)]),ink,r*.45,true)
	elif badge in ["POISON","DANGER","MACHINE"]:
		draw_polyline(PackedVector2Array([at+Vector2(0,-r*1.1),at+Vector2(r*1.15,r*.9),at+Vector2(-r*1.15,r*.9),at+Vector2(0,-r*1.1)]),ink,r*.34,true)
		draw_line(at+Vector2(0,-r*.3),at+Vector2(0,r*.25),ink,r*.34,true);draw_circle(at+Vector2(0,r*.58),r*.18,ink)
	else: draw_arc(at,r*.8,0,TAU,20,ink,r*.36,true)

func _draw_notes(unit: float) -> void:
	# A page torn from a notebook, pencil marks and all.
	var info := card(_key);var px := int(15*unit);var wide := 262.0*unit
	var rows := _wrap(info.text,wide-44*unit,px)
	var tall := (62.0+rows.size()*22.0)*unit
	var ease_in := 1.0-pow(1.0-_shown,3.0)
	var at := Vector2(size.x*.60,size.y*.30+(1.0-ease_in)*24*unit)
	draw_set_transform(at,-.025,Vector2.ONE)
	var page := PackedVector2Array([Vector2(0,0)])
	page.append(Vector2(wide,0))
	for step in 9: page.append(Vector2(wide-(step%2)*3*unit,tall*step/8.0))
	for step in 14: page.append(Vector2(wide-wide*step/13.0,tall+(4.0 if step%2==0 else -1.0)*unit))
	var shade := PackedVector2Array()
	for point in page: shade.append(point+Vector2(4,6)*unit)
	draw_colored_polygon(shade,Color(0,0,0,.28*_shown))
	draw_colored_polygon(page,Color(.90,.84,.70,.96*_shown))
	for line in rows.size()+1: draw_line(Vector2(14*unit,(47+line*22)*unit),Vector2(wide-14*unit,(47+line*22)*unit),Color(.36,.44,.55,.20*_shown),1)
	draw_line(Vector2(30*unit,4*unit),Vector2(30*unit,tall-4*unit),Color(.75,.25,.2,.28*_shown),1)
	var ink := Color(.17,.15,.17,_shown)
	_text(info.name+("?" if info.badge=="NOT SURE" else ""),Vector2(38,30)*unit,int(18*unit),ink)
	if not str(info.tamil).is_empty() and info.badge!="NOT SURE":
		var shift := ThemeDB.fallback_font.get_string_size(info.name+"  ",HORIZONTAL_ALIGNMENT_LEFT,-1,int(18*unit)).x
		_text(info.tamil,Vector2(38*unit+shift,30*unit),int(15*unit),Color(.35,.22,.12,_shown),TAMIL)
	var y := 63.0*unit
	for row in rows: _text(row,Vector2(38*unit,y),px,Color(ink,.9*_shown));y += 22*unit
	draw_set_transform(Vector2.ZERO)
