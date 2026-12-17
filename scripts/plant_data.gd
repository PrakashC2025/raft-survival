extends Node
## Autoload registered in Project Settings as: Path: res://plant_data.gd  Node Name: PlantDB
## Central registry of every plant type in the game.
## TO ADD A NEW PLANT: copy one block inside _build_defs() and edit the
## values. Register edible item aliases/nutrition and any supplied model
## alongside the other produce when adding a new crop.

const Category = {
	ROOT = "ROOT",
	FRUIT_TREE = "FRUIT_TREE",
}

const HarvestType = {
	DIG = "DIG",
	PICK = "PICK",
}

var defs: Dictionary = {}


func _ready() -> void:
	_build_defs()


func _build_defs() -> void:
	defs.clear()
	for crop in preload("res://scripts/garden_items.gd").NEW_CROPS:
		var tree: bool=crop=="Papaya"
		_add({"id":crop,"display_name":crop,"category":Category.FRUIT_TREE if tree else Category.ROOT,
			"harvest_type":HarvestType.PICK if tree else HarvestType.DIG,"seed_item":"Dry "+crop+" Seeds","yield_item":crop,
			"yield_min":2,"yield_max":4,"grow_stage_time":[45.0,75.0,60.0] if tree else [30.0,45.0,45.0],
			"dig_time":1.1,"leaf_color":Color(.12,.36,.10),"planter_categories":["tree_pot"] if tree else ["pot","box"],
			"garden_crop":true,"fruit_regrow_time":90.0,"fruit_count":4,"trunk_height":2.6,"trunk_radius":.09,
			"canopy_radius":.5,"fruit_radius":.13,"fruit_color":Color(.89,.56,.12),"chop_hits_required":3,"wood_yield":3,
			"fell_drops":[["Wood",2,3],["Papaya",1,2]]})
	for crop in ["Carrot", "Tomato", "Onion"]:
		_add({"id": crop, "display_name": crop, "category": Category.ROOT,
			"harvest_type": HarvestType.DIG, "seed_item": crop + " Seed", "yield_item": crop,
			"yield_min": 2, "yield_max": 4, "grow_stage_time": [20.0, 35.0, 25.0],
			"dig_time": 1.2, "leaf_color": Color(0.18, 0.37, 0.12), "planter_categories": ["pot", "box"]})

	# ---------------- POTATO (root crop, dig to harvest) ----------------
	_add({
		"id": "Potato",
		"display_name": "Potato",
		"category": Category.ROOT,
		"harvest_type": HarvestType.DIG,
		"seed_item": "Potato Seed",
		"yield_item": "Potato",
		"yield_min": 2,
		"yield_max": 4,
		"grow_stage_time": [15.0, 25.0, 20.0],   # seed->sprout, sprout->growing, growing->mature
		"dig_time": 1.4,
		"leaf_color": Color(0.25, 0.55, 0.18),
		"planter_categories": ["pot", "box"],
	})

	# ---------------- COCONUT TREE (fruit tree) --------------------------
	_add({
		"id": "Coconut",
		"display_name": "Coconut Tree",
		"category": Category.FRUIT_TREE,
		"harvest_type": HarvestType.PICK,
		"seed_item": "Coconut Seed",
		"yield_item": "Coconut",
		"yield_min": 1,
		"yield_max": 1,
		"grow_stage_time": [30.0, 50.0, 40.0],
		"fruit_regrow_time": 70.0,
		"fruit_count": 4,
		"trunk_height": 5.8,
		"trunk_radius": 0.22,
		"canopy_radius": 2.0,
		"trunk_color": Color(0.5, 0.36, 0.2),
		"canopy_color": Color(0.16, 0.5, 0.22),
		"fruit_color": Color(0.42, 0.3, 0.16),
		"fruit_radius": 0.13,
		"chop_hits_required": 5,
		"wood_yield": 8,
		"fell_drops": [["Wood", 6, 9], ["Coconut", 1, 2]],
		"planter_categories": ["tree_pot"],
	})

	# ---------------- BANANA TREE (fruit tree) ---------------------------
	_add({
		"id": "Banana",
		"display_name": "Banana Tree",
		"category": Category.FRUIT_TREE,
		"harvest_type": HarvestType.PICK,
		"seed_item": "Banana Seed",
		"yield_item": "Banana",
		"yield_min": 2,
		"yield_max": 3,
		"grow_stage_time": [20.0, 35.0, 25.0],
		"fruit_regrow_time": 45.0,
		"fruit_count": 5,
		"trunk_height": 2.1,
		"trunk_radius": 0.11,
		"canopy_radius": 0.85,
		"trunk_color": Color(0.42, 0.55, 0.24),
		"canopy_color": Color(0.24, 0.58, 0.22),
		"fruit_color": Color(0.85, 0.78, 0.25),
		"fruit_radius": 0.09,
		"chop_hits_required": 4,
		"wood_yield": 5,
		"fell_drops": [["Wood", 4, 6], ["Banana", 1, 3]],
		"planter_categories": ["tree_pot"],
	})


	# ------------- NEW TREE SPECIES (procedural realistic visuals) -----------
	# Built by tree_species_visual.gd. Each one fills a different survival need.
	_add({"id":"Mango","display_name":"Mango Tree","category":Category.FRUIT_TREE,
		"harvest_type":HarvestType.PICK,"seed_item":"Mango Seed","yield_item":"Mango",
		"yield_min":1,"yield_max":2,"grow_stage_time":[35.0,55.0,45.0],"fruit_regrow_time":75.0,
		"fruit_count":5,"trunk_height":3.0,"trunk_radius":0.24,"canopy_radius":1.05,
		"fruit_color":Color(0.93,0.62,0.12),"fruit_radius":0.09,"chop_hits_required":5,"wood_yield":6,
		"fell_drops":[["Wood",5,7],["Mango",1,2],["Mango Seed",1,1]],"planter_categories":["tree_pot"]})
	_add({"id":"Kapok","display_name":"Kapok Tree","category":Category.FRUIT_TREE,
		"harvest_type":HarvestType.PICK,"seed_item":"Kapok Seed","yield_item":"Rope",
		"yield_min":1,"yield_max":2,"grow_stage_time":[40.0,60.0,50.0],"fruit_regrow_time":80.0,
		"fruit_count":4,"trunk_height":6.4,"trunk_radius":0.30,"canopy_radius":1.0,
		"fruit_color":Color(0.46,0.42,0.24),"fruit_radius":0.11,"chop_hits_required":7,"wood_yield":12,
		"fell_drops":[["Wood",9,13],["Kapok Seed",1,2]],"planter_categories":["tree_pot"]})
	_add({"id":"Bamboo","display_name":"Bamboo Clump","category":Category.FRUIT_TREE,
		"harvest_type":HarvestType.PICK,"seed_item":"Bamboo Seed","yield_item":"Wood",
		"yield_min":2,"yield_max":3,"grow_stage_time":[18.0,28.0,22.0],"fruit_regrow_time":40.0,
		"fruit_count":3,"trunk_height":5.6,"trunk_radius":0.32,"canopy_radius":0.45,
		"fruit_color":Color(0.50,0.60,0.24),"fruit_radius":0.12,"chop_hits_required":3,"wood_yield":6,
		"fell_drops":[["Wood",5,8],["Bamboo Seed",1,2]],"planter_categories":["tree_pot"]})


func _add(d: Dictionary) -> void:
	d["planter_categories"].append("ground")
	defs[d["id"]] = d

func crop_for_item(item: String) -> String:
	var seed_crop:=preload("res://scripts/garden_items.gd").seed_crop(item)
	if not seed_crop.is_empty():return seed_crop
	var id := item.trim_suffix(" Seed")
	return id if defs.has(id) and not bool(defs[id].get("garden_crop",false)) else ""


func get_def(id: String) -> Dictionary:
	return defs.get(id, {})


func all_ids() -> Array:
	return defs.keys()


func ids_for_planter(planter_category: String) -> Array:
	var out: Array = []
	for id in defs:
		var d: Dictionary = defs[id]
		if d.get("planter_categories", []).has(planter_category):
			out.append(id)
	return out
