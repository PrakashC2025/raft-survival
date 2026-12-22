extends RefCounted
## Procedural meshes for salvage props, the air tank and small parts: lathe
## (turned) bodies, tubes along a path, rounded boxes, corrugated sheet, rope
## coils and lumpy sacks. Every mesh has smooth normals and UVs and is built
## once, then shared. No downloaded models or textures.
static var _cache: Dictionary = {}

## Turned body around Y. profile: (radius, height) pairs from bottom to top.
## A radius of 0 at either end closes that end.
static func lathe(key: String, profile: PackedVector2Array, sides: int = 24) -> ArrayMesh:
	if _cache.has(key): return _cache[key]
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := 0.0
	var lengths: Array[float] = [0.0]
	for i in range(1, profile.size()):
		length += profile[i].distance_to(profile[i-1]); lengths.append(length)
	for i in profile.size():
		for j in sides + 1:
			var a := float(j) / sides * TAU
			s.set_uv(Vector2(float(j) / sides, lengths[i] / maxf(length, .001)))
			s.add_vertex(Vector3(cos(a) * profile[i].x, profile[i].y, sin(a) * profile[i].x))
	for i in profile.size() - 1:
		for j in sides:
			var a := i * (sides + 1) + j; var b := a + sides + 1
			for index in [a, a + 1, b, a + 1, b + 1, b]: s.add_index(index)
	s.generate_normals()
	var mesh := s.commit(); _cache[key] = mesh
	return mesh

## Round tube along a path, with a twist (radians per metre) that rope strands use.
static func tube(key: String, path: PackedVector3Array, radius: float, sides: int = 8, twist: float = 0.0, strands: int = 0) -> ArrayMesh:
	if _cache.has(key): return _cache[key]
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normal := Vector3.UP
	var travelled := 0.0
	for i in path.size():
		var forward: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if i > 0: travelled += path[i].distance_to(path[i - 1])
		# Parallel transport keeps the ring from flipping along curves.
		normal = (normal - forward * normal.dot(forward))
		if normal.length_squared() < .0001: normal = forward.cross(Vector3.RIGHT)
		normal = normal.normalized()
		var binormal := forward.cross(normal)
		for j in sides + 1:
			var a := float(j) / sides * TAU + travelled * twist
			var r := radius
			if strands > 0: r *= 1.0 + .16 * cos(a * strands)
			var offset := (normal * cos(float(j) / sides * TAU) + binormal * sin(float(j) / sides * TAU)) * r
			if strands > 0: offset = (normal * cos(a) + binormal * sin(a)) * r
			s.set_uv(Vector2(float(j) / sides, travelled * 4.0))
			s.add_vertex(path[i] + offset)
	for i in path.size() - 1:
		for j in sides:
			var a := i * (sides + 1) + j; var b := a + sides + 1
			for index in [a, b, a + 1, a + 1, b, b + 1]: s.add_index(index)
	# Close both ends with a small fan.
	for end in 2:
		var ring := 0 if end == 0 else (path.size() - 1) * (sides + 1)
		var centre := path.size() * (sides + 1) + end
		s.set_uv(Vector2(.5, .5)); s.add_vertex(path[0] if end == 0 else path[path.size() - 1])
		for j in sides:
			for index in ([centre, ring + j + 1, ring + j] if end == 0 else [centre, ring + j, ring + j + 1]): s.add_index(index)
	s.generate_normals()
	var mesh := s.commit(); _cache[key] = mesh
	return mesh

## Box with rounded edges and corners (a moulded or worn shape).
static func rounded_box(key: String, size: Vector3, radius: float, steps: int = 4) -> ArrayMesh:
	if _cache.has(key): return _cache[key]
	var inner := (size * .5 - Vector3.ONE * radius).max(Vector3.ZERO)
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := steps * 2 + 2
	# Six faces of a subdivided cube, each vertex pushed out from the inner box.
	var axes := [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]
	var base := 0
	for face in axes:
		var normal: Vector3 = face[0]; var u: Vector3 = face[1]; var v: Vector3 = face[2]
		for i in n + 1:
			for j in n + 1:
				var cube := normal + u * (float(i) / n * 2.0 - 1.0) + v * (float(j) / n * 2.0 - 1.0)
				var direction := cube.normalized()
				var core := Vector3(clampf(cube.x, -1, 1) * inner.x, clampf(cube.y, -1, 1) * inner.y, clampf(cube.z, -1, 1) * inner.z)
				s.set_uv(Vector2(float(i) / n, float(j) / n))
				s.add_vertex(core + direction * radius)
		for i in n:
			for j in n:
				var a := base + i * (n + 1) + j; var b := a + n + 1
				for index in [a, b, a + 1, a + 1, b, b + 1]: s.add_index(index)
		base += (n + 1) * (n + 1)
	s.generate_normals()
	var mesh := s.commit(); _cache[key] = mesh
	return mesh

## A torn piece of corrugated roofing, bent along its length, both faces drawn.
static func corrugated_sheet(key: String, width: float, depth: float, waves: float, height: float, bend: float) -> ArrayMesh:
	if _cache.has(key): return _cache[key]
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := int(waves * 8); var rows := 10
	for side in 2:
		var start := side * (cols + 1) * (rows + 1)
		for r in rows + 1:
			for c in cols + 1:
				var x := (float(c) / cols - .5) * width
				var z := (float(r) / rows - .5) * depth
				# Torn far edge: the sheet length varies across its width.
				z *= 1.0 - .12 * pow(absf(sin(x * 9.0 + 1.3)), 3.0) * float(r == rows)
				var y := sin(float(c) / cols * waves * TAU) * height * .5 + bend * z * z
				y -= .004 if side == 1 else 0.0
				s.set_uv(Vector2(float(c) / cols * waves, float(r) / rows))
				s.add_vertex(Vector3(x, y, z))
		for r in rows:
			for c in cols:
				var a := start + r * (cols + 1) + c; var b := a + cols + 1
				for index in ([a, b, a + 1, a + 1, b, b + 1] if side == 0 else [a, a + 1, b, a + 1, b + 1, b]): s.add_index(index)
	s.generate_normals()
	var mesh := s.commit(); _cache[key] = mesh
	return mesh

## Rope coiled flat on itself: a spiral of three-strand rope with a loose tail.
static func rope_coil(key: String, inner: float, outer: float, turns: float, rope: float) -> ArrayMesh:
	if _cache.has(key): return _cache[key]
	var path := PackedVector3Array()
	var samples := int(turns * 28)
	for i in samples + 1:
		var t := float(i) / samples
		var a := t * turns * TAU
		var r := lerpf(inner, outer, t)
		# Turns ride slightly over and under each other, as a real coil does.
		path.append(Vector3(cos(a) * r, rope * .35 * sin(t * 9.0 + a * .5), sin(a) * r))
	# Loose tail trailing off the outside of the coil.
	var last := path[path.size() - 1]
	var away := Vector3(last.x, 0, last.z).normalized()
	var side := away.cross(Vector3.UP)
	for i in range(1, 9):
		var t := float(i) / 8.0
		path.append(last + (away * .35 + side * .12 * sin(t * 2.4)) * t + Vector3(0, -.01 * t, 0))
	var mesh := tube(key, path, rope, 8, 22.0, 3)
	return mesh

## Burlap sack: a lumpy pear shape with folds, gathered and tied at the neck.
static func sack(key: String) -> ArrayMesh:
	if _cache.has(key): return _cache[key]
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 28; var rings := 16
	for i in rings + 1:
		var t := float(i) / rings
		var y := lerpf(-.16, .24, t)
		var body := sin(clampf(t / .78, 0.0, 1.0) * PI * .92 + .12) * .22
		if t > .78: body = lerpf(.045, .075, (t - .78) / .22)   # neck, then the flared tuft
		for j in sides + 1:
			var a := float(j) / sides * TAU
			var fold := 1.0 + .07 * sin(a * 7.0 + t * 3.0) * (1.0 - absf(t - .5)) + .05 * sin(a * 3.0 + 1.7)
			if t > .78: fold = 1.0 + .25 * pow(absf(sin(a * 6.0)), 2.0)
			var r := body * fold
			var sag := -.03 * (1.0 - t) * sin(a * 2.0)
			s.set_uv(Vector2(float(j) / sides, t))
			s.add_vertex(Vector3(cos(a) * r * 1.08, y + sag, sin(a) * r * .92))
	for i in rings:
		for j in sides:
			var a := i * (sides + 1) + j; var b := a + sides + 1
			for index in [a, a + 1, b, a + 1, b + 1, b]: s.add_index(index)
	s.generate_normals()
	var mesh := s.commit(); _cache[key] = mesh
	return mesh

## Irregular rock with pits. porous=true makes light floating pumice.
static func rock(key: String, radius: float, porous: bool) -> ArrayMesh:
	if _cache.has(key): return _cache[key]
	var sphere := SphereMesh.new(); sphere.radius = radius; sphere.height = radius * 1.45
	sphere.radial_segments = 32; sphere.rings = 18
	var arrays := sphere.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index in vertices.size():
		var p := vertices[index] / radius
		var lump := .13 * sin(p.x * 3.1 + p.z * 2.2) + .08 * cos(p.y * 4.3 - p.x * 2.7) + .05 * sin(p.z * 7.0 + p.y * 5.0)
		var pits := 0.0
		if porous: pits = -.10 * pow(maxf(0.0, sin(p.x * 13.0) * sin(p.y * 11.0) * sin(p.z * 14.0)), 1.5)
		# A flatter underside, as worn stones and pumice float or rest.
		var flat := -.18 * maxf(0.0, -p.y - .35)
		vertices[index] = vertices[index] * (1.0 + lump + pits) + Vector3(0, flat * radius, 0)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var raw := ArrayMesh.new(); raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var s := SurfaceTool.new(); s.create_from(raw, 0); s.generate_normals()
	var mesh := s.commit(); _cache[key] = mesh
	return mesh

static func part(root: Node3D, mesh: Mesh, material: Material, at: Vector3, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new(); node.name = label; node.mesh = mesh
	node.material_override = material; node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return node
