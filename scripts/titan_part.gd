extends AnimatableBody3D
## One stone of a titan that weapons can touch. It only knows its name; the
## titan decides what the blow is worth.
var titan: Node3D
var part := ""
var species := "Titan"
func take_hit(amount: float, at: Vector3, source: Node = null) -> bool:
	return is_instance_valid(titan) and bool(titan.strike(part,amount,at,source))
func take_projectile_damage(amount: float, source: Node = null) -> void:
	take_hit(amount,_at(source),source)
func take_damage(amount: float, source: Node = null) -> void:
	take_hit(amount*1.4,_at(source),source)       # a blade at arm's length bites deeper
func _at(source: Node) -> Vector3:
	if source!=null and source.get("aim_valid")==true and source.get("aim_collider")==self: return source.aim_point
	return global_position
