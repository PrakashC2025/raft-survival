extends RefCounted
## Where a fire can burn: on the raft, on land, on a wall. Never on or in water,
## neither the sea nor water that stands in a dug pit.
const ON_WATER := "FIRE CANNOT BURN IN WATER · MOVE TO DRY GROUND OR THE RAFT"

## Water stands higher than `at` (a point in the world).
static func under_water(tree: SceneTree, at: Vector3) -> bool:
	if tree==null: return false
	var sea := tree.get_first_node_in_group("ocean")
	if sea==null: return false
	var level: float = sea.call("get_height",at)
	if at.y>=level: return false
	var player := tree.get_first_node_in_group("player")
	var pits: Node3D = player.call("_pits") if player!=null and player.has_method("_pits") else null
	if pits!=null: level = pits.water_at(at,level)
	return at.y<level

## The same for a thing that burns. What stands on the raft rides over the waves.
static func in_water(thing: Node3D, height: float = .2) -> bool:
	if thing==null or not thing.is_inside_tree(): return false
	var node: Node = thing
	while node!=null:
		if node.is_in_group("raft"): return false
		node = node.get_parent()
	return under_water(thing.get_tree(),thing.global_position+Vector3.UP*height)
