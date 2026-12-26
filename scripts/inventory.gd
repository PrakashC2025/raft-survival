extends Node
## Register as an Autoload: Project Settings -> Globals -> Autoload
## Path: res://inventory.gd   Node Name: Inventory
##
## AUTHORITATIVE inventory: one array of 30 slots. The first six (0..5) are
## the hotbar (what the bottom bar shows in NORMAL mode); 6..29 is the bag.
## New pickups prefer the bag first so the hotbar stays the player's own
## arrangement (a fresh game starts with Rope in slot 0, per spec).
##
## `items` is a legacy convenience dict of TOTALS kept in sync for older code
## (crafting checks, debug HUD, resource pills). Everything mutates through
## the slot API below so the UI is never out of sync.

const SLOT_COUNT := 30
const HOTBAR_COUNT := 6
# Temporary default testing supplies. Set false to restore survival starts.
const TESTING_RESOURCES_ENABLED := true
const TESTING_RESOURCE_AMOUNT := 2000
const TESTING_RESOURCE_ITEMS := ["Wood", "Rope", "Plastic", "Barrel", "Stone", "Metal"]
const MAX_STACK := 2000 if TESTING_RESOURCES_ENABLED else 99
const BAG_START := HOTBAR_COUNT  # first bag-only slot index

signal changed
signal bag_full(amount: int)  # amount that could not be stored anywhere
signal pickup_received(item: String, amount: int)

const SAVE_PATH := "user://raft_save.json"        # autosave (written on change/quit)
const QUICK_SAVE_PATH := "user://raft_quicksave.json"  # manual quick-save slot
const SAVE_VERSION := 1
const SAVE_STORAGE := preload("res://scripts/save_storage.gd")
var last_save_error := ""
signal save_failed(message: String)

var slots: Array = []          # SLOT_COUNT entries: {} (empty) or {"item": String, "count": int}
var items := {"Wood": 0, "Rope": 0, "Plastic": 0, "Barrel": 0, "Stone": 0, "Metal": 0}
## Meta loaded by load_game() (active hotbar slot, day time, ...) so the game
## scene can restore state after a Continue — the menu applies it.
var loaded_meta: Dictionary = {}
## One-time island pickups are stored separately from inventory so a Continue
## cannot respawn the same resource pile every time the world is reloaded.
var collected_island_pickups: Dictionary = {}

## Testing defaults, both switched in one place: project.godot, section [game].
##   testing/unlimited   supplies never run out and need not be carried
##   testing/unlock_all  every weapon, suit, machine and recipe is open at once
## Set both to false before the release build.
const SUPPLIES := ["Wood","Rope","Plastic","Barrel","Stone","Metal","Soil","Sand","Clay","Sponge","Screw","Wire","Motor","Battery",
	"Robot Scrap","Power Cell","Suit Core","Ammo Clip","Arrow","Harpoon","Cooking Foil","Glass","Concrete"]
## Used up one at a time in play, but only while at least one is carried.
const REFILLED := ["Bandage","Medkit","Repair Kit","Battery","Torch"]
const PLENTY := 9999
var unlimited := bool(ProjectSettings.get_setting("game/testing/unlimited",false))
var unlock_all := bool(ProjectSettings.get_setting("game/testing/unlock_all",false))
var testing_gear := 0
const TESTING_GEAR_REVISION := 2
const TESTING_GEAR := {"Axe":1,"Pickaxe":1,"Spear":1,"Salvage Pistol":1,"Scrap Rifle":1,"Arc Cannon":1,"Exo Suit":1,"Power Sword":1,"Harpoon Gun":1,"Net Gun":1,
	"Shovel":1,"Bow":1,"Fishing Rod":1,"Diving Tank":1,"Medkit":3,"Bandage":5,"Boiled Water Tumbler":1,"Cooked Fish":5,"Tumbler":1,"Can":1}

## True for a supply that never runs out in the current testing set-up.
func endless(item: String) -> bool: return unlimited and canonical_item(item) in SUPPLIES
func _kept(item: String) -> bool:
	return unlimited and (item in SUPPLIES or item in REFILLED or (FOODS.edible(item) and not item.contains("Can") and not item.contains("Tumbler")))
const FOODS := preload("res://scripts/food_rules.gd")

# Test/debug toggle. When true, crafting never consumes resources (handy for
# trying out the building system). Flip it with the debug key in Player.
var infinite: bool = false
var testing_resources_granted: bool = false
var testing_soil_granted: bool = false
const TESTING_SOIL_REVISION := 2
var testing_soil_revision := 0

# What each craftable/placeable thing costs.
const RECIPES := {
	"SeedDryingTray":{"Wood":3,"Rope":1},
	"WallTorch": {"Wood": 2, "Rope": 1},
	"StorageBox": {"Wood":8,"Screw":4},
	"BoatWorkshop":{"Wood":8,"Rope":2},
	"CookingSetup": {"Wood":8,"Stone":4,"Metal":2},
	"HalfWall": {"Wood": 4, "Rope": 1},
	"CargoCrate": {"Wood": 6, "Rope": 2, "Metal": 1},
	"Foundation":      {"Wood": 5},
	"Wall":            {"Wood": 8, "Rope": 1},
	"Roof":            {"Wood": 8, "Rope": 1},
	"Stairs":          {"Wood": 6, "Rope": 1},
	"Door":            {"Wood": 4, "Rope": 1},
	"Window":          {"Wood": 3, "Plastic": 1},
	"Bonfire":         {"Wood": 8, "Stone": 4},
	"RainCollector":   {"Wood": 6, "Barrel": 1, "Rope": 2},
	"Raft Extension":  {"Wood": 10, "Plastic": 2},
	"PlanterPot":      {"Wood": 4, "Soil": 2},
	"PlanterBox":      {"Wood": 6, "Soil": 4},
	"TreePot":         {"Wood": 8, "Rope": 1, "Soil": 6},
	"SandFilter": {"Wood": 6, "Sand": 4, "Sponge": 2, "Plastic": 2},
	"WaterPurifier": {"Metal": 4, "Stone": 3, "Plastic": 2},
	"WindGenerator": {"Wood":8,"Metal":4,"Screw":4,"Wire":2,"Motor":1,"Battery":1},
	"FishingNet": {"Wood":4,"Rope":6,"Stone":2},
	"ElectricLamp": {"Metal": 2, "Plastic": 2},
	"ElectricPurifier": {"Metal": 8, "Plastic": 5, "Rope": 2},
	"RescueRadio": {"Metal": 10, "Plastic": 6, "Rope": 2},
	"ModernFloor": {"Stone":4,"Sand":2},
	"ModernWall": {"Stone":4,"Sand":2,"Wood":2},
	"GlassWall": {"Sand":4,"Metal":2},
	"ModernDoor": {"Sand":3,"Metal":2},
	"ModernRoof": {"Stone":4,"Sand":2},
	"ModernStairs": {"Wood":5,"Metal":2},
	"BunkerHatch": {"Stone":6,"Metal":4},
	"BunkerRoom": {"Stone":8,"Wood":4},
	"WaterTank": {"Plastic":6,"Metal":2},
}

## Portable survival and raft equipment. These recipes produce an inventory
## item; building recipes above are paid when their structure is placed.
const ITEM_RECIPES := {
	"Cooking Foil":{"Metal":1},
	"Axe": {"Wood":3,"Metal":2,"Rope":1},
	"Pickaxe": {"Wood":3,"Metal":3,"Rope":1},
	"Shovel": {"Wood":2,"Metal":2,"Rope":1},
	"Paddle": {"Wood":4,"Plastic":2,"Rope":1},
	"Anchor": {"Metal":4,"Stone":4,"Rope":4},
	"Fishing Rod": {"Wood": 3, "Rope": 2, "Plastic": 1},
	"Barrel": {"Wood": 6, "Metal": 2, "Rope": 2},
	"Spear": {"Wood": 3, "Stone": 2, "Rope": 1},
	"Sail Kit": {"Wood": 8, "Rope": 4, "Plastic": 2},
	"Motor Kit": {"Wood": 10, "Rope": 2, "Plastic": 5, "Metal": 4},
	"Rowboat Kit": {"Wood":12,"Rope":6,"Screw":4},
	"Life Vest": {"Plastic": 5, "Rope": 2},
	"Bow": {"Wood": 5, "Rope": 3},
	"Arrow": {"Wood": 1, "Stone": 1},
	"Diving Tank": {"Plastic": 8, "Rope": 3, "Metal": 2},
	"Bandage": {"Rope": 2},
	"Torch": {"Wood": 2, "Rope": 1},
	"Solar Torch": {"Metal":2,"Plastic":2},
	"Binoculars": {"Metal":2,"Plastic":3},
	"Walkie Talkie": {"Metal":4,"Plastic":3,"Rope":1},
	"Battery": {"Metal":1,"Plastic":1},
	"Repair Kit": {"Metal":2,"Wood":1,"Rope":1},
	"Screw": {"Metal":1},
	"Wire": {"Metal":1,"Plastic":1},
	"Motor": {"Metal":3,"Wire":2,"Screw":2},
	"Medkit": {"Rope":4,"Plastic":2},
	"Can": {"Metal":1},
	"Tumbler": {"Metal":2},
	"Salvage Pistol": {"Metal":6,"Robot Scrap":2,"Screw":2},
	"Ammo Clip": {"Metal":2},
	"Scrap Rifle": {"Metal":12,"Robot Scrap":6,"Screw":4},
	"Power Cell": {"Robot Scrap":3,"Battery":1},
	"Power Sword": {"Metal":10,"Robot Scrap":8,"Power Cell":1},
	"Arc Cannon": {"Robot Scrap":14,"Power Cell":2,"Wire":4},
	"Suit Core": {"Power Cell":3,"Robot Scrap":4},
	"Exo Suit": {"Suit Core":1,"Metal":20,"Robot Scrap":12,"Wire":4},
	"Guard Frame": {"Metal":10,"Robot Scrap":6},
	"Guard Legs": {"Metal":6,"Robot Scrap":5,"Motor":1},
	"Guard Cannon": {"Robot Scrap":6,"Power Cell":1,"Wire":2},
	"Guard Mind": {"Power Cell":1,"Battery":2,"Wire":2},
	"Harpoon Gun": {"Metal":8,"Plastic":4,"Rope":3},
	"Harpoon": {"Metal":1,"Wood":1},
	"Net Gun": {"Metal":5,"Plastic":4,"Rope":8},
	"Sparrow Robot": {"Metal":4,"Robot Scrap":4,"Battery":1},
	"Kite Robot": {"Metal":6,"Robot Scrap":8,"Power Cell":1},
	"Shell Robot": {"Metal":12,"Robot Scrap":10,"Power Cell":1},
	"Mender Robot": {"Metal":6,"Robot Scrap":8,"Wire":4,"Power Cell":1},
	"Ram Robot": {"Metal":16,"Robot Scrap":14,"Motor":2,"Power Cell":2},
}


func _ready() -> void:
	_ensure_slots()


func _ensure_slots() -> void:
	if slots.size() != SLOT_COUNT:
		slots.clear()
		for i in range(SLOT_COUNT):
			slots.append({})


## Grant test materials once per save, including an existing Continue save.
## Real crafting costs still apply; Continue does not refill spent materials.
func grant_testing_resources() -> void:
	if not TESTING_RESOURCES_ENABLED:
		return
	if unlock_all and testing_gear<TESTING_GEAR_REVISION:
		# Every weapon and tool once per save, as far as the bag has room.
		var gear: Array = TESTING_GEAR.keys() if testing_gear<1 else ["Tumbler","Can"]
		testing_gear = TESTING_GEAR_REVISION
		for item in gear:
			if total(item)<1 and can_store(item,TESTING_GEAR[item]): add(item,TESTING_GEAR[item])
	if unlimited: return     # supplies need no bag space at all
	# Separate migration flag grants soil to existing saves without refilling wood etc.
	if testing_soil_revision < TESTING_SOIL_REVISION:
		var soil_needed := maxi(0,TESTING_RESOURCE_AMOUNT-total("Soil"))
		testing_soil_granted = soil_needed == 0 or add("Soil",soil_needed) == 0
		if testing_soil_granted: testing_soil_revision = TESTING_SOIL_REVISION
	if testing_resources_granted:return
	var complete := true
	for material in TESTING_RESOURCE_ITEMS:
		var needed: int = maxi(0, TESTING_RESOURCE_AMOUNT - total(material))
		if needed > 0 and add(material, needed) > 0:
			complete = false
	testing_resources_granted = complete


# ---------------------------------------------------------------
# Slot access helpers (UI + internal)
# ---------------------------------------------------------------
func slot_get(idx: int) -> Dictionary:
	if idx < 0 or idx >= slots.size():
		return {}
	return slots[idx]


func slot_empty(idx: int) -> bool:
	return idx < 0 or idx >= slots.size() or slots[idx].is_empty()


func slot_item(idx: int) -> String:
	var s: Dictionary = slot_get(idx)
	return str(s.get("item", "")) if not s.is_empty() else ""


func slot_count(idx: int) -> int:
	var s: Dictionary = slot_get(idx)
	return int(s.get("count", 0)) if not s.is_empty() else 0


func is_empty() -> bool:
	for s in slots:
		if not s.is_empty():
			return false
	return true


func total_count() -> int:
	var t := 0
	for s in slots:
		if not s.is_empty():
			t += int(s.get("count", 0))
	return t


func canonical_item(item: String) -> String:
	var crop := item.trim_suffix(" Seed")
	return crop if crop in ["Potato","Coconut","Banana","Carrot","Tomato","Onion"] else item

func notify_pickup(item: String, amount: int) -> void:
	pickup_received.emit(canonical_item(item), amount)

func total(item: String) -> int:
	item = canonical_item(item)
	if endless(item): return PLENTY
	return carried(item)

## What is really in the bag, without the endless testing supply.
func carried(item: String) -> int:
	item = canonical_item(item)
	var t := 0
	for i in range(slots.size()):
		if not slot_empty(i) and slot_item(i) == item:
			t += slot_count(i)
	return t


## Place an item directly into a specific slot (used for the fresh-game Rope
## in slot 1). Overwrites nothing — only writes when the slot is empty.
func place_at(idx: int, item: String, count: int) -> bool:
	item = canonical_item(item)
	_ensure_slots()
	if idx < 0 or idx >= slots.size() or not slot_empty(idx) or count <= 0:
		return false
	slots[idx] = {"item": item, "count": int(count)}
	_recompute()
	emit_signal("changed")
	return true


## Move slot a -> slot b. Empty dest = move; same item = merge (remainder
## stays in a); different item = swap. Never duplicates or loses items.
func drop_into(from_idx: int, to_idx: int) -> void:
	_ensure_slots()
	if from_idx == to_idx or from_idx < 0 or from_idx >= slots.size() \
		or to_idx < 0 or to_idx >= slots.size() or slot_empty(from_idx):
		return
	var f: Dictionary = slots[from_idx]
	var t: Dictionary = slots[to_idx]
	if t.is_empty():
		slots[to_idx] = f
		slots[from_idx] = {}
	elif str(t.get("item", "")) == str(f.get("item", "")) and int(t.get("count", 0)) < MAX_STACK:
		var room: int = MAX_STACK - int(t.get("count", 0))
		var take: int = mini(int(f.get("count", 0)), room)
		t["count"] = int(t.get("count", 0)) + take
		f["count"] = int(f.get("count", 0)) - take
		if int(f.get("count", 0)) <= 0:
			slots[from_idx] = {}
	else:
		slots[to_idx] = f
		slots[from_idx] = t
	_recompute()
	emit_signal("changed")


## Half of a pile goes into the first empty slot. Returns that slot, or -1.
func split(idx: int) -> int:
	_ensure_slots()
	if slot_count(idx)<2: return -1
	for to in range(slots.size()-1,-1,-1):
		if not slot_empty(to): continue
		var half := slot_count(idx)/2
		slots[to] = {"item":slot_item(idx),"count":half}
		slots[idx]["count"] = slot_count(idx)-half
		_recompute();emit_signal("changed")
		return to
	return -1

## Empties one slot for good; the caller has already asked.
func discard(idx: int) -> void:
	_ensure_slots()
	if slot_empty(idx): return
	slots[idx] = {}
	_recompute()
	emit_signal("changed")

func swap_slots(a: int, b: int) -> void:
	_ensure_slots()
	if a == b or a < 0 or a >= slots.size() or b < 0 or b >= slots.size():
		return
	var tmp: Dictionary = slots[a]
	slots[a] = slots[b]
	slots[b] = tmp
	_recompute()
	emit_signal("changed")


# ---------------------------------------------------------------
# Legacy count API (used by debris, crafting, refunds, debug HUD)
# ---------------------------------------------------------------
## Add an item. Existing partial stacks are topped up first (bag stacks before
## hotbar stacks), then new stacks go into the bag, and only as a last resort
## into an empty hotbar slot. Whatever cannot be stored is reported via
## bag_full() and returned — nothing is ever silently deleted.
func add(item: String, amount: int = 1) -> int:
	item = canonical_item(item)
	_ensure_slots()
	if amount <= 0:
		return 0
	var remaining: int = amount
	# 1) Top up partial stacks of the same item anywhere (bag first).
	remaining = _fill_partial_stacks(item, remaining, BAG_START, SLOT_COUNT - 1)
	remaining = _fill_partial_stacks(item, remaining, 0, BAG_START - 1)
	# 2) New stacks into bag-only slots.
	remaining = _fill_empty_stacks(item, remaining, BAG_START, SLOT_COUNT - 1)
	# 3) Last resort: new stacks in free hotbar slots.
	remaining = _fill_empty_stacks(item, remaining, 0, BAG_START - 1)
	if remaining > 0:
		emit_signal("bag_full", remaining)
	_recompute()
	emit_signal("changed")
	return remaining


func _fill_partial_stacks(item: String, amount: int, from: int, to: int) -> int:
	var remaining: int = amount
	for i in range(from, to + 1):
		if remaining <= 0:
			break
		if slot_empty(i) or slot_item(i) != item:
			continue
		var room: int = MAX_STACK - slot_count(i)
		if room <= 0:
			continue
		var take: int = mini(remaining, room)
		slots[i]["count"] = slot_count(i) + take
		remaining -= take
	return remaining


func _fill_empty_stacks(item: String, amount: int, from: int, to: int) -> int:
	var remaining: int = amount
	for i in range(from, to + 1):
		if remaining <= 0:
			break
		if not slot_empty(i):
			continue
		var take: int = mini(remaining, MAX_STACK)
		slots[i] = {"item": item, "count": take}
		remaining -= take
	return remaining


## Remove `amount` of an item, consuming bag stacks before hotbar stacks.
func remove(item: String, amount: int) -> void:
	item = canonical_item(item)
	if _kept(item) and total(item)>=amount:
		changed.emit()
		return
	_ensure_slots()
	var remaining: int = amount
	for i in range(SLOT_COUNT - 1, -1, -1):
		if remaining <= 0:
			break
		if slot_empty(i) or slot_item(i) != item:
			continue
		var take: int = mini(remaining, slot_count(i))
		slots[i]["count"] = slot_count(i) - take
		if slot_count(i) <= 0:
			slots[i] = {}
		remaining -= take
	if remaining > 0:
		# Never let a total go negative (guards callers that forget has()).
		push_warning("[Inventory] remove(%s, %d) had only %d" % [item, amount, amount - remaining])
	_recompute()
	emit_signal("changed")


func has(item: String, amount: int) -> bool:
	return total(item) >= amount


func has_collected_island_pickup(pickup_id: String) -> bool:
	return pickup_id != "" and bool(collected_island_pickups.get(pickup_id, false))


func mark_island_pickup_collected(pickup_id: String) -> void:
	if pickup_id.is_empty() or has_collected_island_pickup(pickup_id):
		return
	collected_island_pickups[pickup_id] = true
	emit_signal("changed")


## The filter accepts a salvaged plastic can or a metal container.
func recipe_cost(recipe: String) -> Dictionary:
	if recipe in ["WindGenerator","ElectricLamp"] and has(recipe,1):return {recipe:1}
	var cost: Dictionary = RECIPES.get(recipe,{}).duplicate()
	if recipe=="SandFilter" and total("Plastic")<2 and total("Metal")>=2:
		cost.erase("Plastic")
		cost["Metal"]=2
	return cost

func can_afford(recipe: String) -> bool:
	# Recovered LED kits and old saved lamps remain placeable. New LEDs
	# wash up as salvage; their electronics are not manufactured from scraps.
	if recipe=="ElectricLamp" and not has(recipe,1) and not unlock_all:return false
	if not recipe_unlocked(recipe):
		return false
	if infinite:
		return true
	if not RECIPES.has(recipe):
		return false
	for item in recipe_cost(recipe):
		if total(item) < recipe_cost(recipe)[item]:
			return false
	return true


func craft(recipe: String) -> bool:
	if not RECIPES.has(recipe):
		return false
	# Re-check affordability here too — placement must never spend below zero.
	if not can_afford(recipe):
		return false
	if infinite:
		return true
	return try_exchange(recipe_cost(recipe),{})


func can_afford_item(item_name: String, quantity: int=1) -> bool:
	if not recipe_unlocked(item_name):
		return false
	if not ITEM_RECIPES.has(item_name):
		return false
	if infinite:
		return true
	for item in ITEM_RECIPES[item_name]:
		if total(item) < int(ITEM_RECIPES[item_name][item])*quantity:
			return false
	return true


func can_store(item_name: String, amount: int = 1) -> bool:
	_ensure_slots()
	var simulated := slots.duplicate(true)
	return _simulate_add(simulated, item_name, amount) == 0


## Tests whether the result fits after its recipe ingredients are consumed. This
## lets a full inventory craft a tool when the recipe itself frees a slot.
func can_store_craft_result(item_name: String, quantity: int=1) -> bool:
	if not ITEM_RECIPES.has(item_name):
		return false
	_ensure_slots()
	var simulated := slots.duplicate(true)
	if not infinite:
		for ingredient in ITEM_RECIPES[item_name]:
			var missing := _simulate_remove(simulated, str(ingredient), int(ITEM_RECIPES[item_name][ingredient])*quantity)
			if missing > 0:
				return false
	return _simulate_add(simulated, item_name, quantity) == 0


func can_craft_item(item_name: String, quantity: int=1) -> bool:
	return quantity>=1 and quantity<=99 and ITEM_RECIPES.has(item_name) and can_afford_item(item_name,quantity) \
			and can_store_craft_result(item_name,quantity)


## Tests several rewards together without mutating the live inventory.
func can_store_rewards(rewards: Dictionary) -> bool:
	_ensure_slots()
	var simulated := slots.duplicate(true)
	for item_name in rewards:
		if _simulate_add(simulated, str(item_name), maxi(0, int(rewards[item_name]))) > 0:
			return false
	return true


func _simulate_add(simulated: Array, item_name: String, amount: int) -> int:
	item_name = canonical_item(item_name)
	var remaining := maxi(0, amount)
	remaining = _simulate_fill_partial(simulated, item_name, remaining, BAG_START, SLOT_COUNT - 1)
	remaining = _simulate_fill_partial(simulated, item_name, remaining, 0, BAG_START - 1)
	remaining = _simulate_fill_empty(simulated, item_name, remaining, BAG_START, SLOT_COUNT - 1)
	remaining = _simulate_fill_empty(simulated, item_name, remaining, 0, BAG_START - 1)
	return remaining


func _simulate_fill_partial(simulated: Array, item_name: String, amount: int,
		from_slot: int, to_slot: int) -> int:
	var remaining := amount
	for i in range(from_slot, to_slot + 1):
		if remaining <= 0:
			break
		var entry: Dictionary = simulated[i]
		if entry.is_empty() or str(entry.get("item", "")) != item_name:
			continue
		var room := MAX_STACK - int(entry.get("count", 0))
		if room <= 0:
			continue
		var take := mini(remaining, room)
		entry["count"] = int(entry.get("count", 0)) + take
		simulated[i] = entry
		remaining -= take
	return remaining


func _simulate_fill_empty(simulated: Array, item_name: String, amount: int,
		from_slot: int, to_slot: int) -> int:
	var remaining := amount
	for i in range(from_slot, to_slot + 1):
		if remaining <= 0:
			break
		var entry: Dictionary = simulated[i]
		if not entry.is_empty():
			continue
		var take := mini(remaining, MAX_STACK)
		simulated[i] = {"item": item_name, "count": take}
		remaining -= take
	return remaining


func _simulate_remove(simulated: Array, item_name: String, amount: int) -> int:
	item_name = canonical_item(item_name)
	if _kept(item_name) and total(item_name)>=amount: return 0
	var remaining := maxi(0, amount)
	for i in range(simulated.size() - 1, -1, -1):
		if remaining <= 0:
			break
		var entry: Dictionary = simulated[i]
		if entry.is_empty() or str(entry.get("item", "")) != item_name:
			continue
		var take := mini(remaining, int(entry.get("count", 0)))
		var left := int(entry.get("count", 0)) - take
		if left <= 0:
			simulated[i] = {}
		else:
			entry["count"] = left
			simulated[i] = entry
		remaining -= take
	return remaining


func craft_cost(item_name: String, quantity: int=1) -> Dictionary:
	var costs: Dictionary=ITEM_RECIPES.get(item_name,{}).duplicate()
	for ingredient in costs:costs[ingredient]=int(costs[ingredient])*quantity
	return costs

func craft_item(item_name: String, quantity: int=1) -> bool:
	if not can_craft_item(item_name,quantity):return false
	if not try_exchange({} if infinite else craft_cost(item_name,quantity),{item_name:quantity}):return false
	var progress:=get_tree().get_first_node_in_group("survival_progression")
	if progress!=null:progress.call("record","craft:"+item_name,quantity)
	return true

func recipe_unlocked(recipe: String) -> bool:
	if unlock_all: return true
	if recipe in ["WindGenerator","ElectricLamp"] and has(recipe,1):return true
	var progress := get_tree().get_first_node_in_group("survival_progression")
	return progress == null or bool(progress.call("unlocked", recipe))

## Commit costs and rewards together; a full inventory never loses ingredients.
func can_exchange(costs: Dictionary, rewards: Dictionary) -> bool:
	_ensure_slots()
	var proposed:=slots.duplicate(true)
	for item in costs:
		if _simulate_remove(proposed,str(item),maxi(0,int(costs[item])))>0:return false
	for item in rewards:
		if _simulate_add(proposed,str(item),maxi(0,int(rewards[item])))>0:return false
	return true

func try_exchange(costs: Dictionary, rewards: Dictionary) -> bool:
	_ensure_slots()
	var proposed := slots.duplicate(true)
	for item in costs:
		if _simulate_remove(proposed, str(item), maxi(0, int(costs[item]))) > 0:
			return false
	for item in rewards:
		if _simulate_add(proposed, str(item), maxi(0, int(rewards[item]))) > 0:
			return false
	slots = proposed
	_recompute()
	changed.emit()
	return true


func _recompute() -> void:
	for k in items:
		items[k] = 0
	for i in range(slots.size()):
		if slot_empty(i):
			continue
		var item_name: String = slot_item(i)
		if not items.has(item_name):
			items[item_name] = 0
		items[item_name] = int(items[item_name]) + slot_count(i)


# ================================================================
# Save / Load — two slots under user://:
#   "main"  = autosave  (debounced on change + on quit) — Continue loads this
#   "quick" = manual quick-save snapshot (F5 on desktop, SAVE chip in the bag
#             panel on mobile) — the menu offers it as a second Continue option
# ================================================================
func _save_path_for(slot: String) -> String:
	return QUICK_SAVE_PATH if slot == "quick" else SAVE_PATH


func has_save(slot: String = "main") -> bool:
	finish_saving()
	return FileAccess.file_exists(_save_path_for(slot)) or FileAccess.file_exists(_save_path_for(slot) + ".bak")

func has_cost(cost: Dictionary) -> bool:
	for item in cost:
		if total(str(item)) < int(cost[item]): return false
	return true


## Every read and every direct save waits for an autosave still being written, so
## files are never touched from two threads.
var _save_task := -1

func finish_saving() -> void:
	if _save_task<0: return
	WorkerThreadPool.wait_for_task_completion(_save_task)
	_save_task = -1

func saving() -> bool:
	if _save_task>=0 and WorkerThreadPool.is_task_completed(_save_task): finish_saving()
	return _save_task>=0

func _exit_tree() -> void:
	finish_saving()

func save_game(extra: Dictionary = {}, slot: String = "main") -> bool:
	finish_saving()
	var ok := SAVE_STORAGE.write(_save_path_for(slot), _save_data(extra))
	last_save_error = SAVE_STORAGE.last_error
	if not ok:
		save_failed.emit(last_save_error)
	return ok

## The autosave: gathers the state now, then encrypts, writes and verifies it on
## a worker so play never stops for the disk.
func save_game_later(extra: Dictionary, slot: String = "main") -> void:
	finish_saving()
	var data := _save_data(extra).duplicate(true)
	var path := _save_path_for(slot)
	_save_task = WorkerThreadPool.add_task(func() -> void:
		if not SAVE_STORAGE.write(path,data): _save_missed.call_deferred(SAVE_STORAGE.last_error),false,"autosave")

func _save_missed(error: String) -> void:
	last_save_error = error
	save_failed.emit(error)

func _save_data(extra: Dictionary) -> Dictionary:
	_ensure_slots()
	var slot_data: Array = []
	for i in range(slots.size()):
		if slot_empty(i):
			slot_data.append([])
		else:
			slot_data.append([slot_item(i), slot_count(i)])
	var data := {
		"version": SAVE_VERSION,
		"testing_resources_granted": testing_resources_granted,
		"testing_gear": testing_gear,
		"testing_soil_granted": testing_soil_granted,
		"testing_soil_revision": testing_soil_revision,
		"slots": slot_data,
		"saved_at": Time.get_unix_time_from_system(),
		"collected_island_pickups": collected_island_pickups.keys(),
	}
	for k in extra:
		data[str(k)] = extra[k]
	return data


## Reads just the meta of a slot without touching the live inventory
## (used by the menu to label Continue buttons, e.g. "DAY 2 · 15:30").
func save_info(slot: String = "main") -> Dictionary:
	finish_saving()
	return SAVE_STORAGE.read(_save_path_for(slot))


## Loads a slot's save into the inventory (replacing current contents) and
## returns the meta it carried. Returns {} when there is no save.
func load_game(slot: String = "main") -> Dictionary:
	finish_saving()
	if not has_save(slot):
		return {}
	var data: Dictionary = SAVE_STORAGE.read(_save_path_for(slot))
	last_save_error = SAVE_STORAGE.last_error
	if data.is_empty():
		return {}
	# Only replace the live inventory after the complete file was validated.
	loaded_meta = {}
	collected_island_pickups.clear()
	testing_resources_granted = bool(data.get("testing_resources_granted", false))
	testing_gear = int(data.get("testing_gear",0)) if data.get("testing_gear",0) is float or data.get("testing_gear",0) is int else 0
	testing_soil_granted = bool(data.get("testing_soil_granted", false))
	testing_soil_revision = int(data.get("testing_soil_revision",0))
	var saved_pickups: Variant = data.get("collected_island_pickups", [])
	if saved_pickups is Array:
		for pickup_id in saved_pickups:
			collected_island_pickups[str(pickup_id)] = true
	elif saved_pickups is Dictionary:
		for pickup_id in saved_pickups:
			if bool(saved_pickups[pickup_id]):
				collected_island_pickups[str(pickup_id)] = true
	_ensure_slots()
	for i in range(slots.size()):
		slots[i] = {}
	var stored: Array = data.get("slots", [])
	for i in range(mini(stored.size(), SLOT_COUNT)):
		var entry = stored[i]
		if entry is Array and entry.size() >= 2 and entry[0] is String and entry[0] != "" and (entry[1] is int or entry[1] is float) and is_finite(float(entry[1])) and float(entry[1]) > 0:
			slots[i] = {"item": canonical_item(str(entry[0])), "count": clampi(int(entry[1]),1,MAX_STACK)}
	loaded_meta = data.duplicate()
	loaded_meta.erase("version")
	loaded_meta.erase("slots")
	loaded_meta.erase("saved_at")
	loaded_meta.erase("collected_island_pickups")
	_recompute()
	emit_signal("changed")
	return loaded_meta


## Wipe everything (used by "New Game"). Also removes BOTH save files so the
## next boot offers only New Game until something is collected/saved again.
func new_game_reset(clear_save_files: bool = true) -> void:
	finish_saving()
	_ensure_slots()
	testing_resources_granted = false
	testing_gear = 0
	testing_soil_granted = false
	testing_soil_revision = 0
	for i in range(slots.size()):
		slots[i] = {}
	loaded_meta = {}
	collected_island_pickups.clear()
	_recompute()
	emit_signal("changed")
	if not clear_save_files:
		return
	for slot in [SAVE_PATH, QUICK_SAVE_PATH]:
		for suffix in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(slot + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(slot + suffix))
