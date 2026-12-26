extends RefCounted
## Joins the parts of a small prop that share one skin into one mesh, so the
## phone is asked to draw a can once and not six times. The joined meshes are
## kept: the second can costs nothing.
const READER := preload("res://scripts/mesh_reader.gd")
static var _joined: Dictionary = {}

static func join(root: Node3D) -> void:
	var groups := {}
	for part: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if part.mesh==null or part.mesh.get_surface_count()!=1 or part.get_child_count()>0 or part.get_script()!=null or not part.visible or part.skin!=null: continue
		var skin := part.get_active_material(0)
		if skin==null: continue
		if not groups.has(skin): groups[skin] = []
		groups[skin].append(part)
	for skin in groups:
		var parts: Array = groups[skin]
		if parts.size()<2: continue
		var first: MeshInstance3D = parts[0]
		var home := _place(first,root).affine_inverse();var ways: Array[Transform3D] = [];var key := PackedStringArray()
		for part: MeshInstance3D in parts:
			var way := home*_place(part,root);ways.append(way)
			key.append("%d %s %s"%[part.mesh.get_rid().get_id(),way.basis.get_euler().snappedf(.001),way.origin.snappedf(.001)])
		var name_of := "|".join(key)
		if not _joined.has(name_of): _joined[name_of] = [_mesh(parts,ways),parts.map(func(p):return p.mesh)]   # the parts stay alive, so their numbers stay theirs
		if _joined[name_of][0]==null: continue
		first.mesh = _joined[name_of][0];first.set_surface_override_material(0,skin)
		for i in range(1,parts.size()): parts[i].get_parent().remove_child(parts[i]);parts[i].free()

static func _place(part: Node3D, root: Node3D) -> Transform3D:
	var way := part.transform;var above := part.get_parent()
	while above!=root:
		if above is Node3D: way = (above as Node3D).transform*way
		above = above.get_parent()
	return way

static func _mesh(parts: Array, ways: Array[Transform3D]) -> ArrayMesh:
	var at := PackedVector3Array();var normals := PackedVector3Array();var tangents := PackedFloat32Array();var uv := PackedVector2Array();var colours := PackedColorArray();var order := PackedInt32Array()
	var with_tangents := true;var with_colours := false;var all := []
	for part: MeshInstance3D in parts:
		var numbers := READER.arrays(part.mesh,0);all.append(numbers)
		if numbers[Mesh.ARRAY_NORMAL]==null: return null
		if numbers[Mesh.ARRAY_TANGENT]==null: with_tangents = false
		if numbers[Mesh.ARRAY_COLOR]!=null: with_colours = true
	for i in all.size():
		var numbers: Array = all[i];var way := ways[i];var turn := way.basis.inverse().transposed();var from := at.size()
		var points: PackedVector3Array = numbers[Mesh.ARRAY_VERTEX]
		for point in points: at.append(way*point)
		for normal: Vector3 in numbers[Mesh.ARRAY_NORMAL]: normals.append((turn*normal).normalized())
		if with_tangents:
			var own: PackedFloat32Array = numbers[Mesh.ARRAY_TANGENT]
			for k in points.size():
				var side := (way.basis*Vector3(own[k*4],own[k*4+1],own[k*4+2])).normalized();tangents.append_array([side.x,side.y,side.z,own[k*4+3]])
		if numbers[Mesh.ARRAY_TEX_UV]!=null: uv.append_array(numbers[Mesh.ARRAY_TEX_UV])
		else: uv.resize(from+points.size())
		if with_colours:
			if numbers[Mesh.ARRAY_COLOR]!=null: colours.append_array(numbers[Mesh.ARRAY_COLOR])
			else: for k in points.size(): colours.append(Color.WHITE)
		if numbers[Mesh.ARRAY_INDEX]!=null: for k: int in numbers[Mesh.ARRAY_INDEX]: order.append(from+k)
		else: for k in points.size(): order.append(from+k)
	var made := [];made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = at;made[Mesh.ARRAY_NORMAL] = normals;made[Mesh.ARRAY_TEX_UV] = uv;made[Mesh.ARRAY_INDEX] = order
	if with_tangents: made[Mesh.ARRAY_TANGENT] = tangents
	if with_colours: made[Mesh.ARRAY_COLOR] = colours
	var mesh := ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,made);READER.keep(mesh,0,made)
	return mesh
