extends SceneTree
## Cuts the Exo Suit into the armour pieces that open, fly and lock on
## (scripts/suit_pieces.gd). Run once after the suit's model changes:
##   godot --headless --path . --script tools/split_suit.gd
const OUT := "res://models/armoury/suit_pieces.res"
func _initialize() -> void:
	var scene: Node = load(load("res://scripts/armoury.gd").FOLDER+"suit.glb").instantiate()
	var suit := scene.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var data := suit.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX];var bones: PackedInt32Array = data[Mesh.ARRAY_BONES];var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS];var order: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	# Corners as [point, normal, tangent, uv, bone weights]: a cut edge gets new ones between.
	var corners := []
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL];var tangents: Variant = data[Mesh.ARRAY_TANGENT];var uvs: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	for vertex in points.size():
		var share := {}
		for slot in 4: if weights[vertex*4+slot]>0.0: share[bones[vertex*4+slot]] = float(share.get(bones[vertex*4+slot],0.0))+weights[vertex*4+slot]
		corners.append([points[vertex],normals[vertex],Plane(tangents[vertex*4],tangents[vertex*4+1],tangents[vertex*4+2],tangents[vertex*4+3]) if tangents!=null else Plane(1,0,0,1),uvs[vertex],share,vertex])
	var groups := {}
	for step in order.size()/3:
		for piece in split([[corners[order[step*3]],corners[order[step*3+1]],corners[order[step*3+2]]]]):
			if not groups.has(piece[0]): groups[piece[0]] = []
			groups[piece[0]].append_array(piece[1])
	var made := {}
	for name in groups:
		var tool := SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for corner in groups[name]:
			var order_by: Array = corner[4].keys();order_by.sort_custom(func(a: int, b: int) -> bool: return corner[4][a]>corner[4][b])
			var which := PackedInt32Array([0,0,0,0]);var much := PackedFloat32Array([0,0,0,0]);var sum := 0.0
			for slot in mini(4,order_by.size()): which[slot] = order_by[slot];much[slot] = corner[4][order_by[slot]];sum += much[slot]
			for slot in 4: much[slot] /= sum
			tool.set_normal(corner[1]);tool.set_tangent(corner[2]);tool.set_uv(corner[3]);tool.set_bones(which);tool.set_weights(much);tool.add_vertex(corner[0])
		tool.index()
		var mesh := tool.commit();mesh.resource_name = name;made[name] = mesh
		print(name," ",mesh.surface_get_array_len(0)," ",mesh.get_aabb())
	var box := Resource.new();box.set_meta("pieces",made)
	print(ResourceSaver.save(box,OUT,ResourceSaver.FLAG_COMPRESS));scene.free();quit()

static func between(a: Array, b: Array, k: float) -> Array:
	var share := {}
	for bone in a[4]: share[bone] = a[4][bone]*(1.0-k)
	for bone in b[4]: share[bone] = float(share.get(bone,0.0))+b[4][bone]*k
	var way: Vector3 = a[2].normal.lerp(b[2].normal,k).normalized()
	return [a[0].lerp(b[0],k),a[1].lerp(b[1],k).normalized(),Plane(way,a[2].d),a[3].lerp(b[3],k),share]

## [behind, before] the plane, each a list of triangles.
static func cut(triangles: Array, axis: Vector3, at: float) -> Array:
	var sides := [[],[]]
	for triangle in triangles:
		for side in 2:
			var ring := []
			for index in 3:
				var a: Array = triangle[index];var b: Array = triangle[(index+1)%3]
				var da: float = (axis.dot(a[0])-at)*(1.0 if side==1 else -1.0);var db: float = (axis.dot(b[0])-at)*(1.0 if side==1 else -1.0)
				if da>=0.0: ring.append(a)
				if (da>0.0 and db<0.0) or (da<0.0 and db>0.0): ring.append(between(a,b,da/(da-db)))
			if ring.size()<3: continue
			for index in range(1,ring.size()-1): sides[side].append([ring[0],ring[index],ring[index+1]])
	return sides

## Clean straight seams: [[piece, corners], ...]
static func split(start: Array) -> Array:
	var found := []
	var give := func(name: String, list: Array) -> void:
		var flat := []
		for triangle in list: flat.append_array(triangle)
		if not flat.is_empty(): found.append([name,flat])
	var top := cut(start,Vector3.UP,1.22)
	var rest: Array = top[0]
	var body: Array = top[1]
	for side in [1.0,-1.0]:
		var mark := "L" if side>0 else "R"
		var arm := cut(body,Vector3.RIGHT*side,.205);body = arm[0]
		var hand := cut(arm[1],Vector3.RIGHT*side,.43)
		give.call("Arm"+mark,hand[0]);give.call("Hand"+mark,hand[1])
	var head := cut(body,Vector3.UP,1.575)
	halves(give,"Head",head[1],-.005,false)
	var waist := cut(rest,Vector3.UP,.98)
	halves(give,"Chest",head[0]+waist[1],-.03,true)
	var hips := cut(waist[0],Vector3.UP,.84)
	halves(give,"Hips",hips[1],-.03,true)
	var legs := cut(hips[0],Vector3.RIGHT,0.0)
	for index in 2:
		var knee := cut(legs[index],Vector3.UP,.50);var mark := "L" if index==1 else "R"
		give.call("Boot"+mark,knee[0]);halves(give,"Thigh"+mark,knee[1],-.035,false)
	return found
static func halves(give: Callable, name: String, list: Array, at: float, doors: bool) -> void:
	var both := cut(list,Vector3.BACK,at)
	give.call(name,both[1])
	if not doors: give.call(name+"Back",both[0]);return
	var leaves := cut(both[0],Vector3.RIGHT,0.0)
	give.call(name+"BackL",leaves[1]);give.call(name+"BackR",leaves[0])
