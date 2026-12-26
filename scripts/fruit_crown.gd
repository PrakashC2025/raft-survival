extends Node3D
## The fruit on one forest tree, each on its own clock: a small green fruit
## swells, colours, stays ripe for a good while and, if nobody comes, falls.
## Fruit can be picked by hand when it is within reach, shaken loose from a
## branch, knocked down with a stone or a shot, or gathered after the tree is cut.
const FRUIT := preload("res://scripts/wild_fruits.gd")
const FALLEN := preload("res://scripts/fallen_fruit.gd")
const LIFE := 2700.0            # seconds from flower to the ground
const FULL := .46               # share of its life when it is full size ...
const RIPE := .58               # ... and when it is ripe
var item := "Mango"
var ages := PackedFloat32Array()
var _places: Array = []
var _batch: MultiMesh
var _tick := 0.0
var _true := 1.0                # a bigger tree does not bear bigger fruit
var _rng := RandomNumberGenerator.new()

static func create(what: String, places: Array, seed_value: int) -> Node3D:
	var crown = load("res://scripts/fruit_crown.gd").new()
	crown.name = "TreeFruit";crown.item = what;crown._places = places.duplicate();crown._rng.seed = seed_value
	for index in places.size(): crown.ages.append(crown._rng.randf_range(.18,.97))
	return crown

func _ready() -> void:
	add_to_group("fruit_crown")
	if get_parent() is Node3D: _true = 1.0/maxf(.3,(get_parent() as Node3D).scale.y)
	_batch = MultiMesh.new();_batch.transform_format = MultiMesh.TRANSFORM_3D;_batch.use_colors = true
	_batch.mesh = FRUIT.fruit_mesh(item);_batch.instance_count = _places.size()
	for index in _places.size(): _show(index)
	var node := MultiMeshInstance3D.new();node.name = "Fruit";node.multimesh = _batch;node.material_override = FRUIT.skin()
	node.visibility_range_end = 45.0;add_child(node)
	_tick = _rng.randf()*2.0

func ripe(index: int) -> bool: return ages[index]>=RIPE
func grown(index: int) -> bool: return ages[index]>=FULL
func spot(index: int) -> Vector3: return global_transform*(_places[index] as Transform3D).origin

func _show(index: int) -> void:
	var size := _true*lerpf(.04,1.0,smoothstep(.05,FULL,ages[index])) if ages[index]>.05 else .0001
	var place: Transform3D = _places[index]
	_batch.set_instance_transform(index,Transform3D(place.basis.scaled(Vector3.ONE*size),place.origin))
	_batch.set_instance_color(index,Color(.66,.95,.45).lerp(Color.WHITE,smoothstep(FULL,RIPE+.06,ages[index])))

func _process(delta: float) -> void:
	_tick += delta
	if _tick<2.0: return
	for index in ages.size():
		ages[index] += _tick/LIFE
		if ages[index]>=1.0:
			drop(index,Vector3.ZERO)
			continue
		if ages[index]<RIPE+.08: _show(index)
	_tick = 0.0

## The fruit goes down with the crown it hangs on; the tree starts anew.
var cut := false
func go_with(top: Node3D) -> Node3D:
	var other := create(item,_places,_rng.randi());other.cut = true;other.ages = ages.duplicate()
	top.add_child(other);other.global_transform = global_transform;other._true = _true
	for index in ages.size(): _gone(index);other._show(index)
	return other

## The crown has hit the ground: a third comes off and rolls, and so does what
## would lie in the earth. The rest hangs on and is cut or picked one by one.
func settle() -> void:
	var space := get_world_3d().direct_space_state
	for index in ages.size():
		if not grown(index): continue
		var at := spot(index);var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*2.0,at+Vector3.DOWN*.12,1))
		if _rng.randf()<.33 or not hit.is_empty():
			var fallen := drop(index,Vector3(_rng.randf_range(-1.2,1.2),_rng.randf_range(.5,1.6),_rng.randf_range(-1.2,1.2)))
			if fallen!=null and not hit.is_empty(): fallen.global_position = hit.position+Vector3.UP*.3

func _gone(index: int) -> void:
	ages[index] = -_rng.randf()*.10 if not cut else -1e6;_show(index)

## Lets one fruit go. Far from the survivor nothing needs to be drawn falling.
func drop(index: int, push: Vector3) -> Node3D:
	var at := spot(index);var was_grown := grown(index)
	_gone(index)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if not was_grown or player==null or player.global_position.distance_to(at)>70.0: return null
	var fallen := FALLEN.new();fallen.item_name = item;fallen.velocity = push
	get_tree().current_scene.add_child(fallen);fallen.global_position = at
	return fallen

## Nearest fruit that a hand at `from` could take, or -1.
func reachable(from: Vector3, reach: float) -> int:
	var best := -1;var near := reach
	for index in ages.size():
		if not grown(index): continue
		var far := spot(index).distance_to(from)
		if far<near: near = far;best = index
	return best

func pick(index: int) -> bool:
	if not Inventory.try_exchange({},{item:1}): return false
	Inventory.notify_pickup(item,1);_gone(index);return true

## First fruit within `radius` of the path from a to b, or -1.
func hit_along(a: Vector3, b: Vector3, radius: float) -> int:
	var along := b-a;var length := along.length_squared()
	if length<.000001: return -1
	var best := -1;var first := 2.0;var size := (FRUIT.TREE_FRUIT[item].size as Vector3).y
	for index in ages.size():
		if ages[index]<.2: continue
		var at := spot(index);var t := clampf((at-a).dot(along)/length,0.0,1.0)
		if a.lerp(b,t).distance_to(at)<radius+size and t<first: first = t;best = index
	return best

## A shaken branch lets ripe fruit go and holds on to green fruit.
func shake(chance: float) -> int:
	var count := 0
	for index in ages.size():
		if ripe(index) and randf()<chance:
			drop(index,Vector3(randf_range(-.6,.6),randf_range(-.2,.4),randf_range(-.6,.6)));count += 1
	return count

## Everything comes off when the crown hits the ground.
func spill() -> void:
	for index in ages.size():
		if grown(index): drop(index,Vector3(randf_range(-1.6,1.6),randf_range(.5,2.0),randf_range(-1.6,1.6)))

## A stone, arrow or bullet passing from a to b. True when it cut a fruit loose.
static func strike(tree: SceneTree, a: Vector3, b: Vector3, push: Vector3, radius: float) -> bool:
	for crown in tree.get_nodes_in_group("fruit_crown"):
		if not crown.is_visible_in_tree(): continue
		var middle: Vector3 = crown.global_position+Vector3.UP*3.5
		if Geometry3D.get_closest_point_to_segment(middle,a,b).distance_to(middle)>7.5: continue
		var index: int = crown.hit_along(a,b,radius)
		if index<0: continue
		var at: Vector3 = crown.spot(index);crown.drop(index,push)
		var player := tree.get_first_node_in_group("player")
		if player!=null:
			player.call("play_world_sfx",preload("res://audio/pickup_rustle.ogg"),-14.0,at)
			var director: Node = player.get_node_or_null("RobotDirector")
			if director!=null: director.effects.surfaces.leaves(at,7,Color(.20,.36,.12),.5)
		return true
	for plant in tree.get_nodes_in_group("fruit_plant"):
		if plant.is_visible_in_tree() and Geometry3D.get_closest_point_to_segment(plant.global_position+Vector3.UP*3.5,a,b).distance_to(plant.global_position+Vector3.UP*3.5)<6.0 and plant.strike_fruit(a,b,radius,push): return true
	return false
