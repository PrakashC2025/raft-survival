extends Node
## Lets a thing that was let go really fall: gravity, the speed it was carried
## with, a slow tumble, a small bounce with dust or a splash, and in water it
## sinks a little and floats up. One node per falling thing, gone when it lies.
const GRAVITY := 9.8
var body: Node3D
var look: Node3D                     # what tumbles; the body itself stays level
var velocity := Vector3.ZERO
var landed := Callable()             # (support or null, floating)
var _spin := Vector3.ZERO
var _wet := false
var _age := 0.0
var _bounced := false

static func drop(what: Node3D, speed: Vector3, done: Callable = Callable(), tumbles: Node3D = null) -> Node:
	stop(what)
	var made: Node = load("res://scripts/falling_body.gd").new()
	made.name = "Falling";made.body = what;made.velocity = speed;made.landed = done;made.look = tumbles
	made._spin = Vector3(randf_range(-1.6,1.6),0,randf_range(-1.6,1.6))
	what.add_child(made)
	return made
static func stop(what: Node3D) -> void:
	var old := what.get_node_or_null("Falling")
	if old!=null: what.remove_child(old);old.queue_free()

func _surfaces() -> Node:
	var actor := get_tree().get_first_node_in_group("player")
	var director := actor.get_node_or_null("RobotDirector") if actor!=null else null
	return director.effects.surfaces if director!=null and is_instance_valid(director.effects) else null
func _sound(kind: String, level: float) -> void:
	var actor := get_tree().get_first_node_in_group("player")
	if actor!=null: actor.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick_action(kind),level,body.global_position)

func _physics_process(delta: float) -> void:
	_age += delta
	var sea := get_tree().get_first_node_in_group("ocean")
	var at := body.global_position
	var water := float(sea.call("get_height",at)) if sea!=null else -INF
	if at.y<water-.02:
		if not _wet:
			_wet = true
			var hard := clampf(-velocity.y/12.0,.1,1.0)
			if velocity.y<-1.5 and _surfaces()!=null: _surfaces().splash(Vector3(at.x,water,at.z),velocity,.18+.35*hard)
			if velocity.y<-1.5: _sound("water",-10.0+6.0*hard)
			velocity *= .35
		# Buoyancy against the drag of the water.
		velocity.x = move_toward(velocity.x,0,delta*2.5);velocity.z = move_toward(velocity.z,0,delta*2.5)
		velocity.y = move_toward(velocity.y,1.9,delta*9.0)
	else: velocity.y -= GRAVITY*delta
	var next := at+velocity*delta
	if _wet and velocity.y>0.0 and next.y>=water-.02: _rest(null,true,Vector3(next.x,water+.05,next.z));return
	var skip: Array[RID] = []
	if body is CollisionObject3D: skip.append(body.get_rid())
	var actor := get_tree().get_first_node_in_group("player") as CollisionObject3D
	if actor!=null: skip.append(actor.get_rid())
	if velocity.y<=0.0:
		var hit := body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.35,next+Vector3.DOWN*.02,1,skip))
		if not hit.is_empty():
			var speed := -velocity.y
			if _wet: velocity = Vector3(0,.4,0);return
			if speed>1.0: _sound("body_impact",clampf(-16.0+speed*1.1,-16.0,-4.0))
			if speed>3.0 and _surfaces()!=null: _surfaces().sand(hit.position,hit.normal,speed*speed*1.6,Color(.60,.52,.40),false)
			if speed>4.0 and not _bounced:
				_bounced = true;body.global_position = hit.position+Vector3.UP*.03
				velocity = Vector3(velocity.x*.35,speed*.20,velocity.z*.35);_spin *= .4;return
			_rest(hit.collider as Node3D,false,hit.position);return
	else:
		pass
	body.global_position = next
	if is_instance_valid(look) and not _wet: look.rotation += _spin*delta*clampf(velocity.length()*.25,0,2)
	if _age>25.0 or next.y<-60.0: _rest(null,true,Vector3(next.x,water,next.z))

func _rest(support: Node3D, floats: bool, at: Vector3) -> void:
	set_physics_process(false)
	body.global_position = at
	if is_instance_valid(look): body.create_tween().tween_property(look,"rotation",Vector3.ZERO,.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	if landed.is_valid(): landed.call(support,floats)
	queue_free()
