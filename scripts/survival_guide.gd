extends RefCounted
## Sectioned guide shown by the HELP button. Food, water and health numbers are
## read from food_rules.gd, so the guide can never disagree with the game.
const FOOD := preload("res://scripts/food_rules.gd")
const PAGES := ["FOOD","WATER","HEALTH","POWER","FIGHTING","CONTROLS"]
const GOOD := "#8fe3b0"
const BAD := "#ff8a70"

static func _row(item: String) -> String:
	var values: Array = FOOD.effects(item)
	var out := "[cell][b]%s[/b]   [/cell]"%item
	for value in values: out += "[cell][color=%s]%s[/color]   [/cell]"%[GOOD if int(value)>0 else BAD if int(value)<0 else "#7f8c8c","%+d"%int(value) if int(value)!=0 else "·"]
	var bonus:=FOOD.buff_label(item)
	return out+"[cell][color=#ffd98a]%s[/color][/cell]"%(bonus if not bonus.is_empty() else "·")

static func _table(items: Array) -> String:
	var text := "[table=5][cell][color=#d8b878]ITEM[/color]   [/cell][cell][color=#d8b878]FOOD[/color]   [/cell][cell][color=#d8b878]WATER[/color]   [/cell][cell][color=#d8b878]HEALTH[/color]   [/cell][cell][color=#d8b878]BENEFIT[/color][/cell]"
	for item in items: text += _row(item)
	return text+"[/table]"

static func _best(raw: bool) -> Array:
	var items: Array = []
	if raw:
		for item in FOOD.RAW:
			# Wild fruit keeps its secret here too: signs and Nova tell, not a table.
			if not FOOD.is_drink(item) and not preload("res://scripts/wild_fruits.gd").KINDS.has(item): items.append(item)
	else: items = FOOD.RECIPES.keys()
	items.sort_custom(func(a: String,b: String) -> bool: return _score(a)>_score(b))
	return items
static func _score(item: String) -> int:
	var values: Array = FOOD.effects(item)
	return int(values[0])+int(values[1])+int(values[2])*3

static func _benefits() -> String:
	var text := "[b]BENEFITS[/b] (timed; eating again restarts the time)"
	for id in FOOD.BUFFS: text += "\n• %s: %s." % [FOOD.BUFFS[id].name,FOOD.BUFFS[id].effect]
	return text

static func page(title: String, controls: String) -> String:
	match title:
		"FOOD": return "[b]COOKED FOOD GIVES HEALTH[/b]\nCook at a Campfire or Cooking Setup. Best meals first.\n\n"+_benefits()+"\n\n"+_table(_best(false))+"\n\n[b]RAW FOOD[/b]\nRed health numbers hurt you. Cook those first.\n\n"+_table(_best(true))
		"WATER": return "[b]NEVER DRINK THE SEA[/b]\nBoil it at a fire, or use a Water Purifier or Rain Collector.\n\n"+_table(["Clean Water Can","Boiled Water Tumbler","Water","Ocean Water Tumbler","Dirty Water Can"])+"\n\nSwimming uses food and water twice as fast. Running uses 1.6 times as much."
		"HEALTH": return "[b]HOW HEALTH WORKS[/b]\n• Food and Water both above 80: health slowly returns by itself.\n• Food or Water at 0: health slowly falls.\n• Bandage: +25 health. Medkit: a full treatment, stand still.\n• Cooked meals give up to +15 health each.\n• Under water, watch OXYGEN. At 0 you lose health quickly.\n• Finishing a stunned machine gives +20 health.\n\n[b]IF YOU ARE IN TROUBLE[/b]\n1. Get away and break its line of sight.\n2. Bandage.\n3. Eat something cooked, then drink."
		"POWER": return "[b]CAMP POWER[/b]\nWind Generator + Wire runs lamps, the Electric Purifier and the Rescue Radio.\n\n[b]POWER CELLS[/b]\nTaken from machines, or crafted from Robot Scrap and a Battery. One cell reloads the Arc Cannon. Three build a Suit Core.\n\n[b]EXO SUIT[/b]\nSelect it and tap SUIT UP.\n• Takes 65% of a hit out of its battery.\n• Hold JUMP in the air to fly.\n• BLAST throws nearby machines back and wipes out their shots (35% power).\n• The battery refills after 2.5 seconds without use.\n\n[b]KAVAL, YOUR OWN ROBOT[/b]\nCraft and fit four parts in order: Guard Frame, Legs, Cannon, Mind. Hold a part and tap FIT PART. Kaval follows you and shoots machines. Tap it to say WAIT HERE or FOLLOW ME. It grows stronger with every stone giant you defeat."
		"FIGHTING": return "[b]BOSS MACHINES[/b]\nOne waits on each island. Bring a weapon and a Rope.\n1. Break the armour on both knees (the round marks).\n2. HOOK THE LEG to bring it down.\n3. CLIMB UP, walk to each shoulder and BREAK LOCK. Tap HOLD ON when it shakes.\n4. HOOK HATCH, then STRIKE CORE while the hatch is open.\n• GUARD UP: it blocks shots from the front. Go round it or wait.\n• OPEN or SYSTEM FAULT: it stands still. Hits do more damage.\n• A filling circle is where a blow lands: leave it. Jump waves. Stand behind a wall against anything it fires.\n• IT HAS YOU: tap BREAK FREE.\nThe weaker it gets, the faster it is. Walls break, but they stop rocks.\nIt may come from the sea, the sky, the ground or a dropped box: leave the red circle. It can pull up trees and throw them, so stand behind a wall. A Pickaxe breaks those walls for Stone.\n\n[b]READ THE MACHINE[/b]\nThe eye flares and whines before every shot. Move sideways as it fires: the bolts can be dodged.\n\n[b]SKIMMER[/b] · flying scout. Aim for the eye. A strong hit stops its shot.\n[b]STALKER[/b] · four legs. Circle it, use rocks as cover. At low health it is stunned: get close and tap FINISH.\n[b]WARDEN[/b] · boss. Shoot the red core in its chest. A red ring means a ground slam: jump or back away. Twice it calls for help.\n\n[b]WEAPONS[/b]\nSalvage Pistol: accurate. Scrap Rifle: fast. Arc Cannon: heavy, hits an area.\nHold FIRE to shoot, AIM to steady, RELOAD before a fight. Weak-point hits do double damage."
	return controls
