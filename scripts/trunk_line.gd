extends RefCounted
## Middle line and thickness of a leaning trunk, read from its own mesh, so a
## survivor can climb any palm. Metres, measured from the foot of the tree.
const ROW := .5
static func read(mesh: Mesh, surface: int, place: Transform3D) -> Dictionary:
	var rows := {}
	for point in preload("res://scripts/mesh_reader.gd").arrays(mesh,surface)[Mesh.ARRAY_VERTEX]:
		var at: Vector3 = place*point
		var key := int(floorf(at.y/ROW))
		if not rows.has(key): rows[key] = []
		rows[key].append(at)
	var keys := rows.keys();keys.sort()
	var line := [];var wide := 0.0;var counted := 0
	for key in keys:
		var middle := Vector3.ZERO
		for at in rows[key]: middle += at
		middle /= float(rows[key].size())
		line.append(middle)
		if key<1 or key>4: continue
		for at in rows[key]: wide += Vector2(at.x-middle.x,at.z-middle.z).length();counted += 1
	if line.size()<2: return {}
	return {"line":line,"radius":clampf(wide/maxf(1.0,counted),.12,.24),"top":(line.back() as Vector3).y}
