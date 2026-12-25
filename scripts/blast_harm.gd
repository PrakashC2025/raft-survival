extends RefCounted
## What a plasma or rocket blast does to the living things and machines around
## it: most beside the blast, less further out, nothing past the radius.
const NEAR := .75          # share of the direct damage right beside the blast
const FAR := .20           # and at the very edge
const FUSE := 1.5          # metres past a body at which a bolt still goes off
const GROUPS := ["robot","huntable_animal","shark","huntable_bird"]

static func _middle(body: Node3D) -> Vector3:
	return body.chest() if body.has_method("chest") else body.global_position+Vector3.UP*(.38 if body is CharacterBody3D else 0.0)

static func _bulk(body: Node3D) -> float:
	if body.has_method("is_titan"): return 3.0
	return .15 if body.is_in_group("huntable_bird") else .7

static func _gone(body: Node3D) -> bool:
	if body.is_in_group("huntable_bird"): return (body as CollisionObject3D).collision_layer==0 or not body.is_visible_in_tree()
	return body.get("dying")==true or float(body.get("respawn") if body.get("respawn")!=null else 0.0)>0.0

static func _same(body: Node, direct: Node) -> bool:
	return direct!=null and (body==direct or body.is_ancestor_of(direct) or direct.get("titan")==body)

static func share(distance: float, radius: float) -> float:
	return 0.0 if distance>=radius else lerpf(NEAR,FAR,clampf(distance/radius,0.0,1.0))

## `full` is what a direct hit does. `direct` has had that already.
static func apply(player: Node3D, at: Vector3, radius: float, full: float, direct: Node = null) -> int:
	var struck := 0;var done := {}
	for group in GROUPS:
		for body in player.get_tree().get_nodes_in_group(group):
			if not body is Node3D or done.has(body) or _same(body,direct) or _gone(body): continue
			var middle := _middle(body)
			var part := share(maxf(0.0,middle.distance_to(at)-_bulk(body)),radius)
			if part<=0.0: continue
			done[body] = true;struck += 1
			if body.has_method("take_hit"): body.take_hit(full*part,at if body.has_method("is_titan") else middle,player)
			elif body.has_method("take_power"):
				body.take_power(full*part,at)
				var director := player.get_node_or_null("RobotDirector")
				if director!=null: director.show_damage(middle,full*part)
			elif group=="huntable_bird" and part>.5: body.get_meta("flock").call("hit_bird",int(body.get_meta("bird_index")))
	return struck

## A bolt that just misses a body goes off beside it. Vector3.INF when none is near.
static func passes(player: Node3D, from: Vector3, end: Vector3, direct: Node = null) -> Vector3:
	var best := Vector3.INF;var nearest := INF;var line := end-from
	if line.length()<3.0: return best
	for group in GROUPS:
		for body in player.get_tree().get_nodes_in_group(group):
			if not body is Node3D or _gone(body): continue
			if _same(body,direct): return Vector3.INF
			var middle := _middle(body)
			var spot := Geometry3D.get_closest_point_to_segment(middle,from,end)
			var along := from.distance_to(spot)
			if along<3.0 or along>=nearest or middle.distance_to(spot)>_bulk(body)+FUSE: continue
			nearest = along;best = spot
	return best
