extends Node
## A cut tree falls like a real one: a rod standing on its hinge. Gravity turns
## it faster the further it leans (angular acceleration 3g/2L * sin angle), so a
## tall tree hangs, creaks, then comes down hard; air drags on the crown; and it
## bounces a little where the crown meets the actual ground in front of it.
signal struck(speed: float, at: Vector3)     # crown speed in m/s, where it landed
signal finished
const G := 9.81
const START_LEAN := .07
var tree: Node3D                    # what turns, with its origin at the cut
var axis := Vector3.RIGHT           # in the tree's parent space
var length := 5.0
var angle := START_LEAN
var spin := .26
var rest := PI*.5
var bounces := 0
var _upright := Basis.IDENTITY

## `away` is the world direction the tree falls towards.
static func fell(turning: Node3D, away: Vector3, height: float) -> Node:
	var fall = load("res://scripts/tree_fall.gd").new()
	fall.tree = turning
	fall.length = clampf(height,1.0,16.0)
	var flat := Vector3(away.x,0,away.z)
	flat = flat.normalized() if flat.length()>.05 else Vector3.FORWARD
	var into := (turning.get_parent() as Node3D).global_basis.orthonormalized().inverse()
	fall.axis = (into*Vector3.UP.cross(flat)).normalized()
	fall._upright = turning.basis
	fall.rest = fall._ground_angle(turning,flat)
	turning.get_parent().add_child(fall)
	return fall

## Angular acceleration of a leaning tree.
static func pull(lean: float, height: float) -> float: return 1.5*G/height*sin(lean)

## The lean at which the trunk lies on the ground in this direction.
func _ground_angle(turning: Node3D, flat: Vector3) -> float:
	var base := turning.global_position
	var space := turning.get_world_3d().direct_space_state
	var lowest := PI*.5+.35
	for part in [.45,.7,.95]:
		var far: Vector3 = base+flat*length*part
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(far+Vector3.UP*length,far+Vector3.DOWN*6.0,1))
		var drop: float = (hit.position.y if not hit.is_empty() else base.y-1.0)-base.y+.12
		lowest = minf(lowest,PI*.5-atan2(drop,length*part))
	return clampf(lowest,.6,PI*.5+.35)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(tree): queue_free();return
	# Uncut fibres still hold for the first degrees.
	var hold := .55*(1.0-smoothstep(.07,.30,angle)) if bounces==0 else 0.0
	var turn := pull(angle,length)*(1.0-hold)-.020*length*spin*absf(spin)
	spin += turn*delta
	angle += spin*delta
	if angle>=rest:
		angle = rest
		var speed := spin*length
		if bounces==0: struck.emit(speed,tree.global_position+_away()*length*.8)
		bounces += 1
		spin = -spin*.16
		if absf(spin)<.10 or bounces>4:
			_turn()
			finished.emit()
			queue_free()
			set_physics_process(false)
			return
	_turn()

func _away() -> Vector3: return ((tree.get_parent() as Node3D).global_basis.orthonormalized()*axis).cross(Vector3.UP)
func _turn() -> void: tree.basis = Basis(axis,angle)*_upright
