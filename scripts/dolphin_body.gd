extends Area3D
## What a shot, a spear or a blast meets of a dolphin. The swimming itself is in
## sea_life.gd, which also decides what happens when one is hit.
signal hurt(amount: float, from: Vector3)
var species := "Dolphin"
var health := 30.0
var dying := false

func _ready() -> void:
	add_to_group("huntable_animal")
	collision_mask = 0;monitoring = false
	var shape := CapsuleShape3D.new();shape.radius = .36;shape.height = 2.1
	var node := CollisionShape3D.new();node.shape = shape;node.rotation.x = PI*.5;add_child(node)
	rest(true)

func rest(on: bool) -> void:
	dying = on;health = 30.0
	set_deferred("collision_layer",0 if on else 2)

func take_damage(amount: float, attacker: Variant = null) -> void:
	hurt.emit(amount,(attacker as Node3D).global_position if attacker is Node3D and is_instance_valid(attacker) else global_position)
func take_power(amount: float, from: Vector3) -> void: hurt.emit(amount,from)
