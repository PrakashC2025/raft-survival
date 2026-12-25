extends Node3D
## Lines a blade leaves behind: a shallow furrow in sand and earth, a thin
## scratch in timber and stone. Pooled; nothing is saved.
const COUNT := 18
const STAYS := 95.0
var marks: Array[Dictionary] = []
var _next := 0

func _ready() -> void:
	top_level = true;global_transform = Transform3D.IDENTITY
	for index in COUNT:
		var node := MeshInstance3D.new();node.mesh = ArrayMesh.new();node.visible = false
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.visibility_range_end = 45.0
		var paint := ShaderMaterial.new();paint.shader = preload("res://shaders/blade_mark.gdshader")
		node.material_override = paint;node.top_level = true;add_child(node)
		marks.append({"node":node,"paint":paint,"age":0.0,"body":null,"held":Transform3D.IDENTITY})
	set_process(false)

func lying() -> int: return marks.filter(func(mark: Dictionary) -> bool: return mark.node.visible).size()

## `points` lie on the surface; `wide` is the whole strip, walls included.
func cut(points: PackedVector3Array, normals: PackedVector3Array, wide: float, soft: float, tint: Color, body: Node3D) -> void:
	if points.size()<2: return
	var mark := marks[_next];_next = (_next+1)%COUNT
	var at := points[points.size()/2]
	var verts := PackedVector3Array();var flat := PackedVector2Array();var metres := PackedVector2Array();var index := PackedInt32Array()
	var gone := 0.0
	for step in points.size():
		var way := (points[mini(step+1,points.size()-1)]-points[maxi(step-1,0)]).normalized()
		var side := normals[step].cross(way).normalized()*wide*.5
		if step>0: gone += points[step].distance_to(points[step-1])
		for edge in 2:
			verts.append(points[step]-at+normals[step]*.016+side*(1.0 if edge==1 else -1.0))
			flat.append(Vector2(float(step)/(points.size()-1),edge));metres.append(Vector2(gone,0))
		if step>0: index.append_array([step*2-2,step*2-1,step*2,step*2-1,step*2+1,step*2])
	var parts := [];parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = verts;parts[Mesh.ARRAY_TEX_UV] = flat;parts[Mesh.ARRAY_TEX_UV2] = metres;parts[Mesh.ARRAY_INDEX] = index
	var mesh := mark.node.mesh as ArrayMesh
	mesh.clear_surfaces();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,parts)
	mark.node.global_transform = Transform3D(Basis.IDENTITY,at);mark.age = 0.0;mark.node.visible = true
	# A scratch on the raft or a door travels with it.
	mark.body = body;mark.held = body.global_transform.affine_inverse()*mark.node.global_transform if body!=null else Transform3D.IDENTITY
	mark.paint.set_shader_parameter("soft",soft);mark.paint.set_shader_parameter("tint",tint);mark.paint.set_shader_parameter("fade",1.0)
	set_process(true)

func _process(delta: float) -> void:
	var any := false
	for mark in marks:
		if not mark.node.visible: continue
		mark.age += delta
		if mark.age>=STAYS or not is_instance_valid(mark.body): mark.node.visible = false;continue
		any = true
		if mark.age>STAYS-12.0: mark.paint.set_shader_parameter("fade",(STAYS-mark.age)/12.0)
		var now: Transform3D = mark.body.global_transform*mark.held
		if not now.is_equal_approx(mark.node.global_transform): mark.node.global_transform = now
	if not any: set_process(false)
