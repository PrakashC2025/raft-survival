extends StaticBody3D
## An AEON field machine that can be shot, stabbed or cut down: it flinches,
## sparks, smokes as it fails and blows apart. The island missions own it.
signal broken
var species := "Drill"
var health := 600.0
var max_health := 600.0
var dying := false
var director: Node
var model: Node3D
var _spin: Node3D
var _flash := 0.0
var _smoke := 0.0

static func create(kind: String, visual: Node3D, points: float, size: Vector3) -> StaticBody3D:
	var made: StaticBody3D = load("res://scripts/mission_machine.gd").new()
	made.species = kind
	made.health = points
	made.max_health = points
	made.model = visual
	made.name = "Aeon"+kind
	made.collision_layer = 3       # solid to the survivor, hit by weapons
	made.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y*.5
	made.add_child(shape)
	made.add_child(visual)
	made._spin = visual.get_node_or_null("Spin")
	made.add_to_group("huntable_animal")   # spear stab and spear assist
	return made

func chest() -> Vector3: return global_position+Vector3.UP*1.0

func take_projectile_damage(amount: float, source: Node = null) -> void:
	take_hit(amount,chest(),source)

func take_damage(amount: float, source: Node = null) -> void:
	take_hit(amount,chest(),source)

func take_hit(amount: float, at: Vector3, _source: Node = null) -> bool:
	if dying or amount<=0.0 or not is_finite(amount): return false
	health = maxf(0.0,health-amount)
	_flash = 1.0
	set_process(true)
	if is_instance_valid(director):
		director.effects.sparks(at,(at-global_position).normalized()+Vector3.UP,8)
		director.robot_hit(self,amount,false,at)
	if health<=0.0:
		dying = true
		collision_layer = 0
		remove_from_group("huntable_animal")
		broken.emit()
	return false

func _process(delta: float) -> void:
	if _spin!=null and not dying: _spin.rotate_y(delta*(2.2 if species=="Drill" else .5))
	if _flash>0.0:
		_flash = maxf(0.0,_flash-delta*5.0)
		# A short shudder and a white flash: the machine feels every hit.
		model.position = Vector3(sin(_flash*47.0),0,cos(_flash*39.0))*_flash*.035
		for part in model.get_children():
			if part is MeshInstance3D: part.set_instance_shader_parameter("hit_flash",_flash*.8)
	if health<max_health*.45 and is_instance_valid(director):
		_smoke -= delta
		if _smoke<=0.0:
			_smoke = .45
			director.effects.sparks(global_position+Vector3(randf_range(-.3,.3),1.1,randf_range(-.3,.3)),Vector3.UP,5,Color(1,.55,.2))
