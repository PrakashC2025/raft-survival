extends Control
## Weapon wheel. WEAPONS (or X) opens it and time almost stops. Slide to a
## slice and let go, or tap one. Weapons fill the right half; while the suit
## is worn its powers fill the left half.
const Icons := preload("res://scripts/ui_icons.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const WEAPONS := ["Power Sword","Salvage Pistol","Scrap Rifle","Arc Cannon","Spear","Bow","Harpoon Gun","Net Gun"]
const SHORT := {"Power Sword":"SWORD","Salvage Pistol":"PISTOL","Scrap Rifle":"RIFLE","Arc Cannon":"ARC","Spear":"SPEAR","Bow":"BOW","Harpoon Gun":"HARPOON","Net Gun":"NET GUN","Axe":"AXE","Shovel":"SHOVEL","Pickaxe":"PICKAXE","Fishing Rod":"ROD","Binoculars":"LOOK","":"HANDS","Sit":"SIT DOWN"}
const NOTES := {"Power Sword":"46 / 50 / 92 · AIM blocks","Salvage Pistol":"18 a shot · 80 m","Scrap Rifle":"19 a shot · fast","Arc Cannon":"125 · hits a group","Spear":"Throw or stab","Bow":"Quiet, for hunting","Harpoon Gun":"For under water","Net Gun":"Pulls fish in","Axe":"Trees and logs","Shovel":"Digs pits","Pickaxe":"Rock and ore","Fishing Rod":"Cast from land or raft","Binoculars":"5x to 40x","":"Put the weapon away","Sit":"Rest on the ground or a log"}
const SLOW := .06
const CYAN := Color(.36,.86,1.0)
const GOLD := Color(1.0,.82,.45)
var player: CharacterBody3D
var open := false
var entries: Array[Dictionary] = []
var pick := -1
var _shown := 0.0
var _moved := false
var _last_us := 0
var _finger := -1
var ignore := -1                     # the thumb that is still on the joystick
var _pointer := Vector2.ZERO

func _ready() -> void:
	name = "WeaponWheel"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 20
	visible = false
	player = get_parent().get_parent() as CharacterBody3D

func _exit_tree() -> void:
	if open: Engine.time_scale = 1.0

func owned() -> Array:
	return WEAPONS.filter(func(item: String) -> bool: return Inventory.has(item,1))

## Smart order: what this place calls for comes first. Under water that is the
## harpoon, net and spear; by the shore the rod; on land the digging and cutting
## tools join the weapons.
const TOOLS := ["Axe","Shovel","Pickaxe","Fishing Rod","Binoculars"]
func for_place() -> Array:
	var here := owned()
	var tools := TOOLS.filter(func(item: String) -> bool: return Inventory.has(item,1))
	if player.is_swimming:
		var wet := ["Harpoon Gun","Net Gun","Spear"].filter(func(item: String) -> bool: return item in here)
		return wet+here.filter(func(item: String) -> bool: return item not in wet)
	var fight: bool = player.get_node("RobotDirector").fighting()
	here = here.filter(func(item: String) -> bool: return item not in ["Harpoon Gun","Net Gun"])
	if fight: return here
	return tools+here

func can_open() -> bool:
	if not is_instance_valid(player) or player.build_mode or is_instance_valid(player.boat_vehicle) or Stats.health<=0.0: return false
	if get_tree().paused or GameSettings.is_open or not bool(player.restoration_complete): return false
	if player.get_node("RobotArmy").remote.driving!=null: return false
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud!=null and bool(hud.call("gameplay_input_blocked")): return false
	return Inventory.has("Exo Suit",1) or not owned().is_empty()

func show_wheel(finger: int = -1, walking: int = -1) -> bool:
	if open or not can_open(): return false
	entries.clear()
	var weapons := for_place()
	weapons.append("")
	if player.has_node("SurvivorMoves") and player.get_node("SurvivorMoves").can_sit() and not player.get_node("RobotDirector").fighting(): weapons.append("Sit")
	var armour := player.get_node("ExoSuit")
	if Inventory.has("Exo Suit",1) and not armour.pieces.busy():
		weapons.append("@suit")
		weapons.append("@hands")
	var suit: bool = armour.armed()
	# Angles run clockwise from the top of each half.
	var from := -PI*.5
	var span := PI if suit else TAU
	for index in weapons.size():
		var item: String = weapons[index]
		entries.append({"kind":"weapon","id":item,"label":_suit_word(item) if item.begins_with("@") else SHORT.get(item,item.to_upper()),"note":NOTES.get(item,""),"from":from+span*index/weapons.size(),"to":from+span*(index+1)/weapons.size()})
	if suit:
		var powers: Dictionary = player.get_node("SuitPowers").POWERS
		var order: Array = player.get_node("SuitPowers").ORDER
		for index in order.size():
			entries.append({"kind":"power","id":order[index],"label":str(order[index]).to_upper(),"note":powers[order[index]].note,"from":PI*1.5-PI*(index+1)/order.size(),"to":PI*1.5-PI*index/order.size()})
	open = true;pick = -1;_moved = false;_finger = finger;ignore = walking
	_pointer = size*.5
	visible = true
	player.get_node("Firearms").trigger = false
	player.get_node("SuitPowers").release()
	Engine.time_scale = SLOW
	player.call("play_world_sfx",CONTACT.pick("switch"),-9.0)
	return true

func close(choose: bool) -> void:
	if not open: return
	open = false
	Engine.time_scale = 1.0
	if choose and pick>=0:
		var entry := entries[pick]
		if entry.kind=="power": player.get_node("SuitPowers").choose(entry.id)
		elif str(entry.id).is_empty(): put_away()
		elif str(entry.id)=="@suit": player.get_node("ExoSuit").toggle()
		elif str(entry.id)=="@hands": player.get_node("ExoSuit").hands_only()
		elif str(entry.id)=="Sit": player.get_node("SurvivorMoves").toggle_sit(player.get_node("SurvivorMoves").seat_near()==null)
		elif str(player.active_item)!=entry.id: player.get_node("SurvivalServices").call("equip_owned",entry.id)
	queue_redraw()

func _suit_word(id: String) -> String:
	var armour := player.get_node("ExoSuit")
	if id=="@suit": return armour.caption()
	return "HANDS OFF" if armour.pieces.hands_on() and not armour.worn else "HANDS ONLY"

## Empty hands: choose an empty quick slot if there is one.
func put_away() -> void:
	for index in Inventory.HOTBAR_COUNT:
		if Inventory.slot_item(index).is_empty(): player.call("select_hotbar_slot",index);return
	player.call("_hud_toast","KEEP ONE QUICK SLOT EMPTY FOR FREE HANDS",2.0)

func _centre() -> Vector2: return size*.5
func _radius() -> float: return minf(size.x,size.y)*.40

func at(point: Vector2) -> int:
	var way := point-_centre()
	if way.length()<_radius()*.34: return -1
	var angle := way.angle()
	for index in entries.size():
		var middle: float = (float(entries[index].from)+float(entries[index].to))*.5
		if absf(angle_difference(angle,middle))<=(float(entries[index].to)-float(entries[index].from))*.5+.0001: return index
	return -1

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode==KEY_X and not event.echo:
		if event.pressed: show_wheel()
		elif open: close(true)
		return
	if not open: return
	if (event is InputEventScreenDrag or event is InputEventScreenTouch) and event.index==ignore: return
	if event is InputEventMouseMotion and event.device!=-1:
		# A captured mouse has no place on screen: move the pointer by hand.
		_pointer = (_pointer+event.relative-_centre()).limit_length(_radius())+_centre() if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED else event.position
		_hover(_pointer)
	elif event is InputEventScreenDrag:
		if _finger<0 or event.index==_finger:
			if not _moved and _finger>=0:
				# From the button, the slide itself picks the direction.
				_pointer += event.relative*1.6
				_hover(_centre()+(_pointer-_centre()).limit_length(_radius()))
			else: _hover(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_finger = event.index;_moved = true
			_hover(event.position)
			if event.position.distance_to(_centre())>_radius()*1.12: close(false)
		elif event.index==_finger:
			if pick>=0: close(true)
			else: _finger = -1;_moved = true
	elif event is InputEventMouseButton and event.pressed and event.device!=-1: close(event.button_index==MOUSE_BUTTON_LEFT)
	else: return
	get_viewport().set_input_as_handled()

func _hover(point: Vector2) -> void:
	var next := at(point)
	if next!=pick and next>=0: player.call("play_world_sfx",CONTACT.pick("switch"),-20.0)
	pick = next
	queue_redraw()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real := clampf((now-_last_us)*.000001,0.0,.05)
	_last_us = now
	if open and not can_open(): close(false)
	if open: Engine.time_scale = SLOW
	var target := 1.0 if open else 0.0
	if _shown==target:
		if not open: visible = false
		return
	_shown = move_toward(_shown,target,real*8.0)
	queue_redraw()

# ----------------------------------------------------------------- drawing
func _slice(from: float, to: float, inner: float, outer: float, fill: Color) -> void:
	var points := PackedVector2Array()
	var steps := maxi(4,ceili((to-from)*14.0))
	for step in steps+1: points.append(_centre()+Vector2.from_angle(lerpf(from,to,float(step)/steps))*outer)
	for step in steps+1: points.append(_centre()+Vector2.from_angle(lerpf(to,from,float(step)/steps))*inner)
	draw_colored_polygon(points,fill)

func _write(text: String, middle: Vector2, px: int, tint: Color) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string_outline(font,middle-Vector2(wide*.5,0),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color(0,.02,.04,tint.a*.8))
	draw_string(font,middle-Vector2(wide*.5,0),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

func _draw() -> void:
	if _shown<=0.0 or entries.is_empty(): return
	var ease_in := smoothstep(0.0,1.0,_shown)
	draw_rect(Rect2(Vector2.ZERO,size),Color(0,.02,.035,.50*ease_in))
	var outer := _radius()*lerpf(.86,1.0,ease_in)
	var inner := outer*.42
	var powers := player.get_node("SuitPowers")
	var px := int(clampf(outer*.052,12,20))
	for index in entries.size():
		var entry := entries[index]
		var tint := CYAN if entry.kind=="power" else GOLD
		var now: bool = powers.chosen==entry.id if entry.kind=="power" else str(player.active_item)==entry.id
		var hot := index==pick
		var gap := .014
		var reach := outer*(1.05 if hot else 1.0)
		_slice(entry.from+gap,entry.to-gap,inner,reach,Color(tint.r*.40,tint.g*.40,tint.b*.42,.92*ease_in) if hot else Color(.030,.065,.082,.86*ease_in))
		draw_arc(_centre(),reach,entry.from+gap,entry.to-gap,24,Color(tint,(1.0 if hot else .85 if now else .30)*ease_in),4.0 if hot or now else 1.6,true)
		var middle: float = (float(entry.from)+float(entry.to))*.5
		var spot := _centre()+Vector2.from_angle(middle)*(inner+reach)*.52
		var ink := Color(1,1,1,ease_in)
		if entry.kind=="power": power_icon(self,entry.id,spot-Vector2(0,outer*.035),outer*.085,Color(tint,ease_in))
		elif str(entry.id).is_empty(): Icons.hand(self,spot-Vector2(0,outer*.035),outer*.07,3.0,ink)
		elif str(entry.id)=="@hands": power_icon(self,"Palm Blast",spot-Vector2(0,outer*.035),outer*.075,ink)
		else: Icons.item_icon(self,"Exo Suit" if str(entry.id)=="@suit" else entry.id,spot-Vector2(0,outer*.035),outer*.12)
		_write(entry.label,spot+Vector2(0,outer*.115),px,Color(1,1,1,ease_in) if hot or now else Color(.86,.93,.95,.92*ease_in))
	draw_circle(_centre(),inner*.93,Color(.02,.05,.065,.92*ease_in))
	draw_arc(_centre(),inner*.93,0,TAU,64,Color(1,1,1,.18*ease_in),1.5,true)
	var shown := entries[pick] if pick>=0 else {}
	if shown.is_empty(): _write("SLIDE TO CHOOSE",_centre()+Vector2(0,px*.4),px,Color(.85,.92,.94,ease_in))
	else:
		_write(shown.label,_centre()-Vector2(0,px*.2),int(px*1.25),Color(CYAN if shown.kind=="power" else GOLD,ease_in))
		_write(shown.note,_centre()+Vector2(0,px*1.3),int(px*.82),Color(.9,.95,.96,ease_in))

## Simple line art for the suit's powers, shared with the POWER button.
static func power_icon(canvas: CanvasItem, power: String, c: Vector2, r: float, ink: Color) -> void:
	var w := maxf(2.0,r*.14)
	match power:
		"Palm Blast":
			canvas.draw_circle(c,r*.30,ink)
			canvas.draw_arc(c,r*.58,0,TAU,28,ink,w,true)
			for ray in 8: canvas.draw_line(c+Vector2.from_angle(ray*PI/4)*r*.78,c+Vector2.from_angle(ray*PI/4)*r*1.05,ink,w,true)
		"Wrist Guns":
			for side in [-1.0,1.0]:
				canvas.draw_line(c+Vector2(-r*.9,side*r*.34),c+Vector2(-r*.15,side*r*.34),ink,w*1.9,true)
				for dash in 3: canvas.draw_line(c+Vector2(r*(.05+dash*.36),side*r*.34),c+Vector2(r*(.24+dash*.36),side*r*.34),ink,w,true)
		"Missiles":
			for index in 3:
				var at := c+Vector2((index-1)*r*.62,absf(index-1)*r*.26)
				canvas.draw_line(at+Vector2(0,r*.45),at+Vector2(0,-r*.35),ink,w*1.9,true)
				canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(-r*.17,-r*.35),at+Vector2(r*.17,-r*.35),at+Vector2(0,-r*.80)]),ink)
				canvas.draw_line(at+Vector2(0,r*.58),at+Vector2(0,r*.88),Color(ink,ink.a*.55),w,true)
		"Twin Beams":
			for side in [-1.0,1.0]:
				canvas.draw_circle(c+Vector2(-r*.75,side*r*.42),r*.20,ink)
				canvas.draw_line(c+Vector2(-r*.5,side*r*.38),c+Vector2(r*.98,side*r*.06),ink,w*1.3,true)
		"Flame":
			var tongue := PackedVector2Array()
			for step in 25:
				var turn := TAU*step/24.0;var up := (1.0-cos(turn))*.5
				tongue.append(c+Vector2(sin(turn)*r*.62*(1.0-up*.55)+sin(up*5.0)*r*.14,r*.80-up*r*1.75))
			canvas.draw_polyline(tongue,ink,w,true)
			canvas.draw_circle(c+Vector2(0,r*.38),r*.22,ink)
		"Chest Beam":
			canvas.draw_arc(c-Vector2(r*.55,0),r*.34,0,TAU,24,ink,w,true)
			canvas.draw_circle(c-Vector2(r*.55,0),r*.14,ink)
			canvas.draw_line(c-Vector2(r*.16,0),c+Vector2(r*1.05,0),ink,w*2.2,true)
			for side in [-1.0,1.0]: canvas.draw_line(c+Vector2(-r*.05,side*r*.24),c+Vector2(r*.95,side*r*.30),Color(ink,ink.a*.6),w*.8,true)
		_:
			for ring in 3: canvas.draw_arc(c+Vector2(0,r*.25),r*(.30+ring*.34),PI*1.08,PI*1.92,20,Color(ink,ink.a*(1.0-ring*.22)),w,true)
			canvas.draw_line(c+Vector2(-r*.95,r*.45),c+Vector2(r*.95,r*.45),ink,w,true)
