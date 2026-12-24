extends Node3D
## Pits that suit powers, missiles and the arc cannon blow in open ground. They
## stay for a while, fill themselves in and vanish. Pooled; nothing is saved.
const COUNT := 14
const STAYS := 9.0
const CLOSES := 6.0
const SAND := Color(.66,.55,.38)
const EARTH := Color(.29,.22,.155)
static var _shape: ArrayMesh
var pits: Array[Dictionary] = []

func _ready() -> void:
	top_level = true
	for index in COUNT:
		var node := MeshInstance3D.new()
		node.mesh = _mesh()
		node.visible = false
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 90.0
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://shaders/blast_crater.gdshader")
		node.material_override = paint
		add_child(node)
		pits.append({"node":node,"paint":paint,"age":INF,"size":0.0})
	set_process(false)

## Unit crater: a flat inner disc (the shader digs it) and a thrown-up rim.
static func _mesh() -> ArrayMesh:
	if _shape!=null: return _shape
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[0.0,.035,1.0],[.66,.035,1.0],[.66,.035,0.0],[.78,.13,0.0],[.90,.055,0.0],[1.0,.02,0.0]]
	for band in [0,2,3,4]:
		for step in 32:
			var a := Vector2.from_angle(TAU*step/32.0);var b := Vector2.from_angle(TAU*(step+1)/32.0)
			var inner: Array = rings[band];var outer: Array = rings[band+1]
			var corners := [[a,inner],[a,outer],[b,outer],[a,inner],[b,outer],[b,inner]]
			for corner in corners:
				var way: Vector2 = corner[0];var ring: Array = corner[1]
				tool.set_color(Color(ring[2],0,0))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(Vector3(way.x*ring[0],ring[1],way.y*ring[0]))
	_shape = tool.commit()
	return _shape

## Returns the pit used, so a beam digging in one place deepens the same one.
func dig(at: Vector3, normal: Vector3, size: float) -> Dictionary:
	var pick: Dictionary = pits[0]
	for pit in pits:
		if pit.age<STAYS+CLOSES and (pit.node as Node3D).global_position.distance_to(at)<maxf(pit.size,size)*.75:
			pit.size = minf(maxf(pit.size,size)+size*.10,2.6)
			pit.age = 0.0
			_place(pit,(pit.node as Node3D).global_position,normal)
			return pit
		if pit.age>pick.age: pick = pit
	pick.size = size*randf_range(.92,1.10);pick.age = 0.0
	(pick.paint as ShaderMaterial).set_shader_parameter("soil",SAND if at.y<1.7 else EARTH)
	_place(pick,at,normal)
	return pick

func _place(pit: Dictionary, at: Vector3, normal: Vector3) -> void:
	var node := pit.node as Node3D
	var side := normal.cross(Vector3.FORWARD if absf(normal.z)<.9 else Vector3.RIGHT).normalized()
	node.global_transform = Transform3D(Basis(side,normal,side.cross(normal)).scaled_local(Vector3.ONE*float(pit.size)),at)
	node.visible = true
	_show(pit)
	set_process(true)

func _show(pit: Dictionary) -> void:
	var paint := pit.paint as ShaderMaterial
	paint.set_shader_parameter("open",1.0-smoothstep(STAYS,STAYS+CLOSES,pit.age))
	paint.set_shader_parameter("hot",1.0-smoothstep(0.0,2.2,pit.age))

func open_count() -> int: return pits.filter(func(pit: Dictionary) -> bool: return pit.node.visible).size()

func _process(delta: float) -> void:
	var any := false
	for pit in pits:
		if not pit.node.visible: continue
		pit.age += delta
		if pit.age>=STAYS+CLOSES: pit.node.visible = false;continue
		any = true
		_show(pit)
	if not any: set_process(false)
