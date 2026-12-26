extends RefCounted
## One editable configuration: effects are [hunger, thirst, health].
const RAW := {
	# Fruit and salad: quick, small, mostly water.
	"Coconut":[5,24,0],"Cucumber":[3,14,0],"Bell Pepper":[6,5,1],"Pumpkin":[6,1,0],"Strawberry":[5,6,1],"Corn":[11,0,0],
	"Banana":[8,1,0],"Partly Ripe Banana":[6,1,0],"Papaya":[10,10,1],"Mango":[11,9,2],"Apple":[9,7,2],"Jackfruit":[22,6,2],
	"Guava":[9,6,3],"Custard Apple":[14,5,1],"Jamun":[5,8,1],
	"Etti Fruit":[2,0,-35],"Arali Pod":[1,-4,-45],"Oomathai Pod":[1,-8,-30],
	# Raw roots, fish and meat cost health: cook them.
	"Potato":[5,-1,-3],"Tomato":[6,3,-2],"Carrot":[5,1,-2],"Onion":[4,-1,-2],
	"Fish":[7,-2,-8],"Raw Bird":[7,-2,-10],"Raw Meat":[8,-2,-10],"Raw Crab":[6,-2,-7],
	"Water":[0,40,0],"Dirty Water Can":[0,12,-8],"Clean Water Can":[0,100,0],
	# The requested simplified game rule: boiling prepares a drinking tumbler.
	"Ocean Water Tumbler":[0,12,-8],"Boiled Water Tumbler":[0,65,0]
}
## Short timed benefits. Eating the same kind again refreshes the time (it does not stack).
const BUFFS := {
	"energy":{"name":"Quick energy","effect":"Stamina returns 60% faster","color":Color("ffd23f")},
	"full":{"name":"Well fed","effect":"Hunger drops 40% slower","color":Color("ff9f2e")},
	"fresh":{"name":"Refreshed","effect":"Thirst drops 40% slower","color":Color("3fc4ff")},
	"warm":{"name":"Warm","effect":"Resists cold, dries faster","color":Color("ff6a3d")},
	"mend":{"name":"Recovering","effect":"Health slowly returns","color":Color("58e08a")}
}
const MAX_BUFF_SECONDS := 240
## item -> [benefit, seconds]. Poisons and raw roots, fish or meat give none.
const FOOD_BUFFS := {
	"Banana":["energy",60],"Partly Ripe Banana":["energy",35],"Strawberry":["energy",30],"Mango":["energy",45],"Custard Apple":["energy",90],
	"Coconut":["fresh",120],"Cucumber":["fresh",60],"Jamun":["fresh",90],"Corn":["full",60],"Jackfruit":["full",180],
	"Bell Pepper":["mend",30],"Papaya":["mend",45],"Apple":["mend",60],"Guava":["mend",90],
	"Cooked Green Banana":["full",90],"Cooked Banana Stem":["fresh",90],"Roasted Pumpkin":["warm",90],"Roasted Corn":["energy",90],
	"Garden Vegetable Stew":["mend",120],"Cucumber Tomato Soup":["fresh",180],"Papaya Banana Mash":["energy",120],"Strawberry Compote":["energy",90],
	"Pepper Fish Skillet":["warm",150],"Pumpkin Corn Soup":["warm",240],"Cooked Potato":["full",90],"Cooked Tomato":["fresh",60],
	"Cooked Fish":["full",150],"Potato Tomato Stew":["warm",150],"Fish Potato Meal":["full",180],"Fish Potato Tomato Soup":["warm",240],
	"Fish Tomato Curry":["warm",180],"Banana Mash":["energy",120],"Roasted Carrot":["mend",60],"Cooked Onion":["warm",60],
	"Tropical Fruit Stew":["fresh",150],"Root Vegetable Soup":["warm",200],"Roast Bird":["full",150],"Cooked Meat":["full",180],
	"Cooked Crab":["mend",90],"Grilled Fish and Onion":["mend",120],"Coconut Fish Stew":["full",240],"Crab Tomato Broth":["mend",150]
}
static func is_drink(item: String) -> bool:return item in ["Water","Dirty Water Can","Clean Water Can","Ocean Water Tumbler","Boiled Water Tumbler"]
const RECIPES := {
	"Cooked Green Banana":{"ingredients":{"Green Banana":1},"seconds":12,"effects":[23,3,5]},
	"Cooked Banana Stem":{"ingredients":{"Banana Stem":1},"seconds":14,"effects":[18,10,5]},
	"Roasted Pumpkin":{"ingredients":{"Sliced Pumpkin":1},"seconds":10,"effects":[25,5,6]},
	"Roasted Corn":{"ingredients":{"Sliced Corn":1},"seconds":10,"effects":[26,4,6]},
	"Garden Vegetable Stew":{"ingredients":{"Sliced Bell Pepper":1,"Sliced Tomato":1,"Clean Water Can":1},"seconds":18,"effects":[37,28,11]},
	"Cucumber Tomato Soup":{"ingredients":{"Sliced Cucumber":1,"Sliced Tomato":1,"Clean Water Can":1},"seconds":16,"effects":[27,38,8]},
	"Papaya Banana Mash":{"ingredients":{"Sliced Papaya":1,"Banana":1,"Clean Water Can":1},"seconds":12,"effects":[35,22,8]},
	"Strawberry Compote":{"ingredients":{"Sliced Strawberry":1,"Clean Water Can":1},"seconds":9,"effects":[23,20,6]},
	"Pepper Fish Skillet":{"ingredients":{"Sliced Bell Pepper":1,"Fish":1},"seconds":17,"effects":[39,9,12]},
	"Pumpkin Corn Soup":{"ingredients":{"Sliced Pumpkin":1,"Sliced Corn":1,"Clean Water Can":1},"seconds":20,"effects":[43,28,12]},
	"Cooked Potato":{"ingredients":{"Potato":1},"seconds":8,"effects":[20,3,5]},
	"Cooked Tomato":{"ingredients":{"Tomato":1},"seconds":7,"effects":[18,8,5]},
	"Cooked Fish":{"ingredients":{"Fish":1},"seconds":12,"effects":[32,4,10]},
	"Potato Tomato Stew":{"ingredients":{"Potato":1,"Tomato":1,"Clean Water Can":1},"seconds":16,"effects":[35,25,10]},
	"Fish Potato Meal":{"ingredients":{"Fish":1,"Potato":1},"seconds":16,"effects":[40,8,13]},
	"Fish Potato Tomato Soup":{"ingredients":{"Fish":1,"Potato":1,"Tomato":1,"Clean Water Can":1},"seconds":20,"effects":[45,30,15]},
	"Fish Tomato Curry":{"ingredients":{"Fish":1,"Tomato":1,"Clean Water Can":1},"seconds":18,"effects":[36,22,12]},
	"Banana Mash":{"ingredients":{"Banana":1,"Clean Water Can":1},"seconds":10,"effects":[24,18,6]},
	"Roasted Carrot":{"ingredients":{"Carrot":1},"seconds":8,"effects":[19,4,5]},
	"Cooked Onion":{"ingredients":{"Onion":1},"seconds":8,"effects":[17,3,5]},
	"Tropical Fruit Stew":{"ingredients":{"Banana":1,"Coconut":1,"Clean Water Can":1},"seconds":15,"effects":[30,34,10]},
	"Root Vegetable Soup":{"ingredients":{"Potato":1,"Carrot":1,"Onion":1,"Clean Water Can":1},"seconds":18,"effects":[40,30,12]},
	"Roast Bird":{"ingredients":{"Raw Bird":1},"seconds":14,"effects":[32,5,8]},
	"Cooked Meat":{"ingredients":{"Raw Meat":1},"seconds":14,"effects":[36,4,9]},
	"Cooked Crab":{"ingredients":{"Raw Crab":1},"seconds":12,"effects":[27,6,9]},
	"Grilled Fish and Onion":{"ingredients":{"Fish":1,"Onion":1},"seconds":16,"effects":[36,5,10]},
	"Coconut Fish Stew":{"ingredients":{"Fish":1,"Coconut":1,"Onion":1,"Clean Water Can":1},"seconds":22,"effects":[46,30,14]},
	"Crab Tomato Broth":{"ingredients":{"Raw Crab":1,"Tomato":1,"Onion":1,"Clean Water Can":1},"seconds":20,"effects":[38,34,12]}
}
## What one piece of raw food becomes when it is simply put on a fire, or "".
static var _alone := {}
static func cooks_to(raw: String) -> String:
	if _alone.is_empty():
		for dish: String in RECIPES:
			var need: Dictionary=RECIPES[dish].ingredients
			if need.size()==1 and int(need.values()[0])==1 and not _alone.has(need.keys()[0]):_alone[need.keys()[0]]=dish
	return str(_alone.get(raw,""))
static func category(dish: String) -> String:
	if dish in ["Banana Mash","Tropical Fruit Stew","Papaya Banana Mash","Strawberry Compote"]:return "FRUIT"
	return "SOUPS & STEWS" if RECIPES[dish].ingredients.has("Clean Water Can") else "GRILL"
static func method(dish: String) -> String:
	if dish=="Cooked Green Banana":return "Peel the green bananas, slice and roast until tender."
	if dish=="Cooked Banana Stem":return "Remove tough outer sheaths; slice and cook the tender inner core."
	if dish=="Grilled Fish and Onion":return "Grill fish over embers with sliced onion."
	if dish=="Coconut Fish Stew":return "Simmer fish and onion in coconut and clean water."
	if dish=="Crab Tomato Broth":return "Simmer crab with diced tomato, onion and clean water."
	if category(dish)=="FRUIT":return "Mash fruit, add clean water and warm gently."
	if category(dish)=="SOUPS & STEWS":return "Slice ingredients, add clean water and simmer."
	return "Prepare and turn over the embers until cooked."
## The plain food behind a plate, a wrap, a sliced crop or an old save's meal.
static func base_item(item: String) -> String:
	if item.begins_with("Leaf Plate "):
		item = item.trim_prefix("Leaf Plate ")
		if not RECIPES.has(item) or RECIPES[item].ingredients.has("Clean Water Can"):return ""
	if item.begins_with("Wrapped "):
		item=item.trim_prefix("Wrapped ")
		if not RECIPES.has(item):return ""
	if not preload("res://scripts/garden_items.gd").sliced_crop(item).is_empty():item=preload("res://scripts/garden_items.gd").sliced_crop(item)
	if item=="Baked Potato":item="Cooked Potato" # legacy meals remain usable
	return item
static func effects(item: String) -> Array:
	item=base_item(item)
	if RAW.has(item):return RAW[item]
	return RECIPES[item].effects if RECIPES.has(item) else []
static func buff(item: String) -> Array:
	return FOOD_BUFFS.get(base_item(item),[])
static func buff_time(seconds: float) -> String:
	var whole:=maxi(0,ceili(seconds))
	return "%d:%02d"%[floori(whole/60.0),whole%60]
## "Quick energy 1:00", or "" for food without a benefit.
static func buff_label(item: String) -> String:
	var found:=buff(item)
	return "" if found.is_empty() else "%s %s"%[BUFFS[found[0]].name,buff_time(found[1])]
static func edible(item: String) -> bool:return not effects(item).is_empty()
