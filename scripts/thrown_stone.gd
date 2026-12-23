extends "res://scripts/food_pickup.gd"
## A stone thrown by hand. It flies a true arc, knocks fruit out of trees,
## stings an animal or a machine, splashes, and can be picked up again.
const CROWN := preload("res://scripts/fruit_crown.gd")
const AUDIO := preload("res://scripts/contact_audio.gd")
const SPEED := 17.0
var velocity := Vector3.ZERO
var actor: Node3D
var _flying := true
var _age := 0.0
var _bounces := 0

func _ready() -> void:
	item_name = "Stone";amount = 1
	super._ready()
	remove_from_group("debris");collision_layer = 0
	if _visual!=null: _visual.scale *= .42

func _process(delta: float) -> void:
	if _flying or collected: return
	_age += delta
	if _age>240.0: queue_free()

func _physics_process(delta: float) -> void:
	if not _flying: return
	_age += delta
	var after := global_position+velocity*delta+Vector3.DOWN*4.9*delta*delta
	velocity += Vector3.DOWN*9.8*delta
	if _visual!=null: _visual.rotate_x(delta*11.0)
	if CROWN.strike(get_tree(),global_position,after,velocity*.12,.09): velocity *= .55
	var exclude: Array[RID] = []
	if actor is CollisionObject3D: exclude.append(actor.get_rid())
	var query := PhysicsRayQueryParameters3D.create(global_position,after,3,exclude);query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var sea := get_tree().get_first_node_in_group("ocean")
	if sea!=null and after.y<float(sea.call("get_height",after)) and hit.is_empty():
		if is_instance_valid(actor):
			actor.call("play_world_sfx",AUDIO.pick_action("entry"),-11.0,after)
			var director := actor.get_node_or_null("RobotDirector")
			if director!=null: director.effects.surfaces.splash(after,velocity,.05,false)
		queue_free();return
	if hit.is_empty():
		global_position = after
		if _age>7.0: queue_free()
		return
	var normal: Vector3 = hit.normal;var body := hit.collider as Node
	global_position = hit.position+normal*.05
	var speed := velocity.length()
	if is_instance_valid(actor):
		actor.call("play_world_sfx",AUDIO.pick("stone" if normal.y<.6 else "sand"),clampf(-24.0+speed*.9,-22.0,-7.0),global_position)
	if _bounces==0 and body!=null:
		if body.has_method("take_hit"): body.call("take_hit",6.0,global_position,actor)
		elif body.has_method("take_projectile_damage"): body.call("take_projectile_damage",7.0,actor)
		while body!=null and not body.has_method("shake_tree"): body = body.get_parent()
		if body!=null: body.call("shake_tree",3.0,global_position)
	_bounces += 1
	velocity = velocity.bounce(normal)*.32
	if velocity.length()<1.0 or _bounces>5:
		_flying = false;_age = 0.0;add_to_group("debris");set_deferred("collision_layer",2)
