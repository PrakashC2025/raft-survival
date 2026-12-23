extends "res://scripts/food_pickup.gd"
## A fruit on its way down and on the ground: falls, bounces a little, rolls
## to rest and can be collected. In water it splashes and floats.
const FRUIT := preload("res://scripts/wild_fruits.gd")
const ROT := 420.0
var velocity := Vector3.ZERO
var _resting := false
var _afloat := false
var _age := 0.0

func _ready() -> void:
	super._ready()
	add_to_group("fallen_fruit")

func _make_visual() -> Node3D: return FRUIT.visual(item_name)
func _radius() -> float: return (FRUIT.TREE_FRUIT[item_name].size as Vector3).x

func _process(delta: float) -> void:
	if collected: return
	_age += delta
	if _age>ROT: queue_free();return
	var sea := get_tree().get_first_node_in_group("ocean")
	var level := float(sea.call("get_height",global_position)) if sea!=null else -1e9
	if _afloat:
		global_position.y = lerpf(global_position.y,level-_radius()*.35,1.0-exp(-delta*4.0));return
	if _resting: return
	velocity.y -= 9.8*delta
	var after := global_position+velocity*delta
	var query := PhysicsRayQueryParameters3D.create(global_position,after+velocity.normalized()*_radius(),1,fall_exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = after
		if _visual!=null: _visual.rotate_x(velocity.length()*delta*1.6)
		if after.y<level:
			_afloat = true
			var player := get_tree().get_first_node_in_group("player")
			if player!=null: player.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick_action("entry"),-14.0,after)
		return
	var normal: Vector3 = hit.normal
	if normal.length_squared()<.5: _resting = true;return
	global_position = hit.position+normal*_radius()
	var into := -velocity.dot(normal)
	if into>1.2:
		var player := get_tree().get_first_node_in_group("player")
		if player!=null: player.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick("grass"),clampf(-22.0+into*1.6,-20.0,-6.0),global_position)
	# Soft fruit on soft ground gives back about a quarter of its speed.
	velocity = (velocity+normal*into)*.62+normal*into*.24
	if velocity.length()<.45: _resting = true;velocity = Vector3.ZERO
