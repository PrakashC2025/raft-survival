extends Node
## Help for divers: the warning when a sea animal attacks (with the best owned
## weapon put in the hand) and a small checklist once per dive with the air tank.
const CARD := preload("res://scripts/dive_card.gd")
const FOOD := preload("res://scripts/food_rules.gd")
const WATER_ARMS := ["Harpoon Gun","Spear","Axe"]
const DECK_ARMS := ["Scrap Rifle","Arc Cannon","Salvage Pistol","Harpoon Gun","Spear","Bow","Axe"]
const LIGHTS := ["Solar Torch","ElectricLamp"]
const CARD_SECONDS := 25.0        # while something is still missing
const READY_SECONDS := 3.0
var player: CharacterBody3D
var card: Control
var guide: Control            # touch_guide.gd
var making := ""              # what the diver was sent to craft
var _tick := 0.0
var _left := 0.0
var _pending := false
var _shown := false
var _was_worn := false
var _was_swimming := false
var _dry := 99.0
var _warned := {}

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	var layer := CanvasLayer.new()
	layer.name = "DiveLayer"
	layer.layer = 4
	add_child(layer)
	card = CARD.new()
	card.name = "DiveCard"
	card.kit = self
	layer.add_child(card)
	guide = preload("res://scripts/touch_guide.gd").on(self)

# ----------------------------------------------------------------- attacks
func _armed(item: String) -> bool:
	if not Inventory.has(item,1): return false
	if item=="Harpoon Gun": return Inventory.has("Harpoon",1)
	if item=="Bow": return Inventory.has("Arrow",1)
	return true

func _side(attacker: Node3D) -> String:
	var forward := -(player.camera as Camera3D).global_basis.z
	forward.y = 0.0
	var to := attacker.global_position-player.global_position
	to.y = 0.0
	if forward.length_squared()<.001 or to.length_squared()<.01: return "BELOW YOU"
	var angle := forward.signed_angle_to(to,Vector3.UP)
	if absf(angle)<PI*.25: return "AHEAD"
	if absf(angle)>PI*.75: return "BEHIND YOU"
	return "ON YOUR LEFT" if angle>0.0 else "ON YOUR RIGHT"

## A sea animal starts an attack.
func warn(attacker: Node3D) -> void:
	if attacker==null or Stats.health<=0.0: return
	var now := Time.get_ticks_msec()
	var id := attacker.get_instance_id()
	if now-int(_warned.get(id,-100000))<8000: return
	_warned[id] = now
	var kind := str(attacker.get("species")).to_upper() if attacker.get("species")!=null else "SHARK"
	var text := "%s %s!" % [kind,_side(attacker)]
	var arms := WATER_ARMS if player.is_swimming else DECK_ARMS
	var held := str(player.get("active_item"))
	if not (held in arms and _armed(held)):
		var services := player.get_node("SurvivalServices")
		var free: bool = not player.build_mode and not is_instance_valid(player.boat_vehicle) \
			and not services.call("is_modal") and not services.call("busy")
		for item in arms:
			if free and _armed(item):
				services.call("equip_owned",item)
				text += " %s READY" % ("HARPOON GUN" if item=="Harpoon Gun" else item.to_upper())
				break
	player.call("_hud_toast",text,3.0)

# --------------------------------------------------------------- checklist
func _process(delta: float) -> void:
	if not making.is_empty(): _follow_making();return
	if card.visible:
		_left -= delta
		if _left<=0.0 or _keep_quiet(): close()
	_tick += delta
	if _tick<.25: return
	var step := _tick
	_tick = 0.0
	update(step)

## Run four times a second; tests call it directly.
func update(step: float) -> void:
	var progress := player.get_node_or_null("SurvivalProgression")
	if progress==null or not bool(player.get("restoration_complete")): return
	var worn: bool = progress.diving_tank
	var swimming := bool(player.get("is_swimming"))
	if swimming:
		if not _was_swimming and _dry>=20.0 and worn and not _shown: _pending = true
		_dry = 0.0
	else:
		_dry += step
		if _dry>=20.0 and _dry-step<20.0: _shown = false     # the last dive is over
	if worn and not _was_worn and not _shown: _pending = true
	_was_worn = worn
	_was_swimming = swimming
	if not worn:
		_pending = false
		close()
		return
	if _pending and not _keep_quiet() and (swimming or _at_water()):
		_pending = false
		_shown = true
		_left = CARD_SECONDS
		card.visible = true
		refresh()
	elif card.visible:
		var before := done()
		refresh()
		if done() and not before: _left = READY_SECONDS

func _at_water() -> bool:
	var ocean: Node = player.get("ocean")
	return ocean!=null and player.global_position.y-float(ocean.call("get_height",player.global_position))<3.0

## Nothing over a fight, a menu or a boat trip.
func _keep_quiet() -> bool:
	var director := player.get_node_or_null("RobotDirector")
	if director!=null and (director.call("fighting") or director.call("titan")!=null): return true
	if GameSettings.is_open or Stats.health<=0.0 or player.build_mode or is_instance_valid(player.boat_vehicle): return true
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return hud!=null and bool(hud.call("gameplay_input_blocked"))

func close() -> void:
	_left = 0.0
	card.visible = false

func _slot_of(item: String) -> int:
	for index in Inventory.SLOT_COUNT:
		if Inventory.slot_item(index)==item: return index
	return -1

func _ready_slot(item: String) -> bool:
	var index := _slot_of(item)
	return index>=0 and index<Inventory.HOTBAR_COUNT

## A food or drink from the bag, preferring one already in a quick slot.
func _ration(drink: bool) -> String:
	for index in Inventory.SLOT_COUNT:
		var item := Inventory.slot_item(index)
		if not item.is_empty() and FOOD.edible(item) and FOOD.is_drink(item)==drink and not item.begins_with("Raw ") and item!="Seawater":
			return item
	return ""

func refresh() -> void:
	var progress := player.get_node("SurvivalProgression")
	var air: float = progress.air_tank_seconds
	var rows: Array = []
	rows.append(["AIR  %d:%02d" % [floori(air/60.0),int(air)%60],"Tank on your back" if air>30.0 else "LOW · refill on dry ground","ok" if air>30.0 else "none",[]])
	var weapon := ""
	for item in ["Harpoon Gun","Spear","Net Gun","Axe"]:
		if Inventory.has(item,1) and (item!="Harpoon Gun" or Inventory.has("Harpoon",1)):
			weapon = item
			break
	if weapon.is_empty():
		rows.append(["NO SEA WEAPON","Harpoon Gun: make bolts for it" if Inventory.has("Harpoon Gun",1) else "Make a Harpoon Gun","none",["Harpoon" if Inventory.has("Harpoon Gun",1) else "Harpoon Gun"]])
	else:
		rows.append([weapon.to_upper(),"Fires under water" if weapon=="Harpoon Gun" else ("Hauls in fish" if weapon=="Net Gun" else "Works under water"),
			"ok" if _ready_slot(weapon) else "take",[weapon]])
	if weapon!="Net Gun" and Inventory.has("Net Gun",1):
		rows.append(["NET GUN","Hauls in fish","ok" if _ready_slot("Net Gun") else "take",["Net Gun"]])
	var light := ""
	for item in LIGHTS:
		if Inventory.has(item,1):
			light = item
			break
	rows.append(["LIGHT",("Solar Torch" if light=="Solar Torch" else "Salvaged LED") if not light.is_empty() else "None in the bag · make one",
		"none" if light.is_empty() else ("ok" if _ready_slot(light) else "take"),[light if not light.is_empty() else "Solar Torch"]])
	var rations: Array = []
	for drink in [false,true]:
		var item := _ration(drink)
		if not item.is_empty(): rations.append(item)
	var packed := not rations.is_empty() and rations.all(func(item: String) -> bool: return _ready_slot(item))
	rows.append(["FOOD · WATER",", ".join(rations) if not rations.is_empty() else "None in the bag · cook on land",
		"none" if rations.is_empty() else ("ok" if packed else "take"),rations])
	card.rows = rows
	card.layout()

func done() -> bool: return not card.rows.is_empty() and card.rows.all(func(row: Array) -> bool: return row[2]=="ok")

func _hud() -> Node: return player.get_node_or_null("CanvasLayer/SurvivalHUD")

## Something is missing: opens CRAFT at that very thing and lights up the button
## to touch. When it is made it goes into a quick slot and the list comes back.
func make(item: String) -> void:
	var hud := _hud()
	if hud==null: return
	close()
	if not hud._craft_open: hud.toggle_crafting()
	var menu: Control = hud._craft_menu
	if not is_instance_valid(menu): return
	menu.call("select_item",item);making = item
	guide.point(func() -> Rect2: return menu._build.get_global_rect() if is_instance_valid(menu) and menu.is_visible_in_tree() and menu._build.is_visible_in_tree() else Rect2(),
		"TOUCH HERE · "+item.to_upper(),40.0)

func _follow_making() -> void:
	var hud := _hud();var item := making
	if hud!=null and hud._craft_open and not Inventory.has(item,1): return
	making = "";guide.stop()
	if Inventory.has(item,1):
		if hud!=null and hud._craft_open: hud.toggle_crafting()
		if item!="Harpoon": take([item])
	_left = CARD_SECONDS;card.visible = true;refresh()

func _show_slot(item: String) -> void:
	var slot := _slot_of(item);var hud := _hud()
	if hud==null or slot<0 or slot>=Inventory.HOTBAR_COUNT: return
	guide.point(func() -> Rect2: return hud._hotbar_rects[slot] if is_instance_valid(hud) and slot<hud._hotbar_rects.size() else Rect2(),item.to_upper()+" IS HERE",2.6)

## Moves items into quick slots; a weapon also goes into the hand.
func take(items: Array) -> void:
	for item in items:
		if not Inventory.has(item,1): continue
		if item in WATER_ARMS or item=="Net Gun":
			player.get_node("SurvivalServices").call("equip_owned",item)
		elif not _ready_slot(item):
			Inventory.swap_slots(_slot_of(item),_spare_slot(items))
	_left = maxf(_left,8.0)
	refresh()
	if done(): _left = READY_SECONDS
	if not items.is_empty(): _show_slot(items[0])

func _spare_slot(keep: Array) -> int:
	for index in Inventory.HOTBAR_COUNT:
		if Inventory.slot_empty(index): return index
	for index in range(Inventory.HOTBAR_COUNT-1,-1,-1):
		var item := Inventory.slot_item(index)
		if index!=player.active_slot_index and not item in keep and not item in WATER_ARMS and item!="Net Gun" and not item in LIGHTS:
			return index
	return Inventory.HOTBAR_COUNT-1
