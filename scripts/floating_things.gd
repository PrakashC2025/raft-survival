extends RefCounted
## Everything that can float on the sea, however it is built: drifting salvage,
## dropped things, hunted animals, loot bags, cargo cases, bottles, logs and
## memory chips. The rope gun and a swimmer collect all of them through here.
const GROUPS := ["debris","storage_box","drift_cache","message_bottle","tree_log","data_core","spy_scout"]

static func height(tree: SceneTree, at: Vector3) -> float:
	var sea := tree.get_first_node_in_group("ocean")
	return float(sea.call("get_height",at)) if sea!=null else 0.0

static func shape_of(thing: Node3D) -> CollisionShape3D:
	for child in thing.get_children():
		if child is CollisionShape3D and not (child as CollisionShape3D).disabled: return child
	return null

## A thing of the right kind that nobody has taken yet. Cheap: asks no physics.
static func loose(thing: Node) -> bool:
	if not thing is Node3D or not is_instance_valid(thing) or thing.is_queued_for_deletion() or not (thing as Node3D).is_visible_in_tree(): return false
	if thing.get("collected")==true or thing.get("is_hooked")==true or thing.get("carried")==true or thing.has_meta("on_rope") or thing.get("available")==false or thing.get("falling")==true or thing.has_node("Falling"): return false
	return not thing.is_in_group("storage_box") or (thing.get("loot_bag")==true and not thing.call("empty"))

## On the water now, not on a deck, a beach or the seabed.
static func afloat(thing: Node3D) -> bool:
	if thing is RigidBody3D or thing.is_in_group("spy_scout"): return true
	var at := thing.global_position;var level := height(thing.get_tree(),at)
	if absf(at.y-level)>1.0: return false
	var on := thing.get_parent()
	while on!=null:
		if on.is_in_group("raft") or on.is_in_group("player_boat"): return false
		on = on.get_parent()
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x,level+1.2,at.z),Vector3(at.x,level-.35,at.z),1)
	if thing is CollisionObject3D: ray.exclude = [(thing as CollisionObject3D).get_rid()]
	return thing.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

static func all(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for group in GROUPS:
		for thing in tree.get_nodes_in_group(group):
			if loose(thing): out.append(thing)
	return out

static func near(player: Node3D, reach: float) -> Node3D:
	var best: Node3D
	# Cargo and bottles have their own, longer action; debris its own search.
	for group in ["storage_box","tree_log","data_core"]:
		for thing in player.get_tree().get_nodes_in_group(group):
			var apart: float = player.global_position.distance_to(thing.global_position)
			if apart<reach and loose(thing) and afloat(thing): reach = apart;best = thing
	return best

static func label(thing: Node) -> String:
	if thing.is_in_group("animal_carcass"): return str(thing.get("species"))
	if thing.is_in_group("storage_box"): return str(thing.call("contents_label"))
	if thing.is_in_group("tree_log"): return "Wood"
	if thing.is_in_group("data_core"): return "Memory chip"
	if thing.is_in_group("spy_scout"): return "Scout"
	if thing.is_in_group("drift_cache"): return "Cargo"
	if thing.is_in_group("message_bottle"): return "Bottle"
	return str(thing.get("item_name"))

## Into the bag. False when something had to stay behind; it is never lost.
static func take(player: CharacterBody3D, thing: Node3D) -> bool:
	if thing.is_in_group("debris"): player.call("_collect_debris",thing);return thing.is_queued_for_deletion()
	if thing.is_in_group("drift_cache"): return bool(player.get_node("OceanSalvage").call("receive"))
	if thing.is_in_group("message_bottle"): return bool(player.get_node("TreasureHunt").call("receive"))
	if thing.is_in_group("tree_log"): thing.call("_pocket",player);return thing.is_queued_for_deletion()
	if thing.is_in_group("data_core"): player.get_node("CanvasLayer/DataCores").call("take");return true
	if thing.is_in_group("spy_scout"): player.get_node("CanvasLayer/ScoutCase").call("caught",thing);return true
	var got := false;var left := false
	for entry in thing.contents:
		if entry.is_empty(): continue
		var count := int(entry.count);var over := Inventory.add(str(entry.item),count)
		if over<count: got = true;Inventory.notify_pickup(Inventory.canonical_item(str(entry.item)),count-over)
		if over>0: entry.count = over;left = true
		else: entry.clear()
	thing.emit_signal("contents_changed")
	if left: player.call("_hud_toast","BAG FULL · THE REST KEEPS FLOATING")
	if got: player.call("play_action","grab",.7,thing.global_position)
	if not left: thing.queue_free()
	player.call("_queue_save")
	return not left
