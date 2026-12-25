extends StaticBody3D
## One lightweight interaction target; the island controller owns its lifecycle.
const SPLIT:=preload("res://scripts/wood_split.gd")
var garden: Node
var plant_index := 0
var required_tool: String:
	get:
		if not is_instance_valid(garden) or plant_index>=garden.records.size():return ""
		return "Axe" if int(garden.records[plant_index].kind)<2 else ""
var health: int:
	get:
		if not is_instance_valid(garden) or plant_index>=garden.records.size():return 0
		var record:Dictionary=garden.records[plant_index]
		return int(record.health) if float(record.growth)>0 else 0

## What a titan needs to know to pull the tree up (titan_boss.gd).
var growth: float:
	get: return float(garden.records[plant_index].growth) if health>0 else 0.0
var visual: Node:
	get: return garden if is_instance_valid(garden) else null
var tree_height: float:
	get: return garden.tall(plant_index)
var leaf_tint := Color(.22,.40,.14)
func crown_point() -> Vector3: return global_position+Vector3.UP*(garden.tall(plant_index)*.8 if is_instance_valid(garden) else 2.0)
func shake_tree(damage: float, from: Vector3, at: Vector3=Vector3.INF, kind: String="blow") -> bool:
	return is_instance_valid(garden) and required_tool=="Axe" and garden.shoot_tree(plant_index,damage,from,at,kind,self)
## Palms can be climbed like every other tree (tree_climber.gd).
var _climb := {}
var _climb_at := -1
func climb_shape() -> Dictionary:
	if growth<1.0 or required_tool!="Axe": return {}
	if _climb_at!=int(garden.records[plant_index].cycle):
		_climb_at = int(garden.records[plant_index].cycle)
		_climb = garden.trunk_of(plant_index,global_position)
		if not _climb.is_empty(): _climb.top = float(_climb.top)-1.45;_climb.fork = float(_climb.top)+4.0;_climb.metres = true
	return _climb if not _climb.is_empty() and float(_climb.top)>1.0 else {}
func uproot() -> Node3D: return garden.uproot(plant_index)

func interact_survival(actor: Node3D) -> void:
	if required_tool=="Axe" and SPLIT.chop_with(actor):return
	if is_instance_valid(garden): garden.collect(plant_index, actor)

func tool_hit(actor: Node3D,item: String) -> bool:
	return SPLIT.CUTTERS.has(item) and required_tool=="Axe" and is_instance_valid(garden) and garden.collect(plant_index,actor,false)

func interaction_caption() -> String:
	if not is_instance_valid(garden): return "USE"
	return garden.caption(plant_index)
