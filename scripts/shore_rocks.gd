extends StaticBody3D
## The boulders along a beach. Bullets chip them; plasma breaks them up. Each
## collision shape stands for the instance of the same number in `batch`.
var batch: MultiMeshInstance3D
var _sizes := {}
var _wounds := {}

func add_rock(shape: CollisionShape3D, size: float) -> void:
	_sizes[shape] = size;add_child(shape)

func strength(shape: CollisionShape3D) -> float: return 50.0*float(_sizes[shape])*float(_sizes[shape])

func nearest(at: Vector3) -> CollisionShape3D:
	var pick: CollisionShape3D = null
	for shape in _sizes:
		if shape.disabled: continue
		if pick==null or shape.global_position.distance_squared_to(at)<pick.global_position.distance_squared_to(at): pick = shape
	return pick

## True when the stone went to pieces.
func take_blast(amount: float, at: Vector3, from: Vector3, effects: Node) -> bool:
	var shape := nearest(at)
	if shape==null or shape.global_position.distance_to(at)>float(_sizes[shape])*2.2: return false
	_wounds[shape] = float(_wounds.get(shape,0.0))+amount
	var size := float(_sizes[shape])
	if float(_wounds[shape])<strength(shape):
		if is_instance_valid(effects): effects.rubble().chip(at,(at-shape.global_position).normalized(),clampi(int(amount/9.0),1,8),2.0+amount*.03)
		return false
	shape.set_deferred("disabled",true)
	var index := shape.get_index()
	if is_instance_valid(batch): batch.multimesh.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ONE*.0001),shape.position+Vector3.DOWN*3.0))
	if is_instance_valid(effects): effects.rubble().shatter(shape.global_position,size*.85,from,2.6+minf(amount,130.0)*.022,12+int(size*9.0))
	return true
