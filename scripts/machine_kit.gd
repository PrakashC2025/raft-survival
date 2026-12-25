extends RefCounted
## Builds hard-surface models (robots, guns, suit plates) by merging chamfered
## boxes and turned parts into ONE mesh with at most two surfaces: painted
## metal and glowing lamps. Paint is stored in vertex colours, so a whole robot
## part is one or two draw calls and loads no textures. Finished meshes are
## cached and shared.
const SURFACE := preload("res://shaders/robot_surface.gdshader")
const GLOW := preload("res://shaders/robot_glow.gdshader")
static var _meshes: Dictionary = {}
static var _surface: ShaderMaterial
static var _glow: ShaderMaterial

var _parts := [_empty(), _empty()]

static func _empty() -> Dictionary:
	return {"v":PackedVector3Array(),"n":PackedVector3Array(),"c":PackedColorArray(),"i":PackedInt32Array()}

static func cached(key: String) -> ArrayMesh:
	return _meshes.get(key) as ArrayMesh

static func keep(key: String, mesh: ArrayMesh) -> ArrayMesh:
	_meshes[key] = mesh
	return mesh

static func surface_material() -> ShaderMaterial:
	if _surface == null:
		_surface = ShaderMaterial.new()
		_surface.shader = SURFACE
	return _surface

static func glow_material() -> ShaderMaterial:
	if _glow == null:
		_glow = ShaderMaterial.new()
		_glow.shader = GLOW
	return _glow

## Box with flat 45-degree chamfers: 44 triangles, crisp machined highlights.
func box(size: Vector3, at: Vector3, color: Color, metal: float = .5, turn: Vector3 = Vector3.ZERO, chamfer: float = -1.0, taper: float = 1.0, glow: bool = false) -> void:
	var h := size*.5
	var c := chamfer if chamfer >= 0.0 else minf(size.x,minf(size.y,size.z))*.16
	c = minf(c,minf(h.x,minf(h.y,h.z))*.95)
	var xf := Transform3D(Basis.from_euler(turn),at)
	var tone := Color(color.r,color.g,color.b,metal)
	# `taper` narrows the top (+Y) end, which turns boxes into armour plates.
	var point := func(p: Vector3) -> Vector3:
		var k := lerpf(1.0,taper,clampf(p.y/maxf(size.y,.0001)+.5,0.0,1.0))
		return xf*Vector3(p.x*k,p.y,p.z*k)
	for axis in 3:
		var u := (axis+1)%3
		var v := (axis+2)%3
		for s in [-1.0,1.0]:
			var face := PackedVector3Array()
			for corner in [[-1.0,-1.0],[1.0,-1.0],[1.0,1.0],[-1.0,1.0]]:
				var p := Vector3.ZERO
				p[axis] = h[axis]*s
				p[u] = (h[u]-c)*corner[0]
				p[v] = (h[v]-c)*corner[1]
				face.append(point.call(p))
			_polygon(face,xf.origin,tone,glow)
		for s in [-1.0,1.0]:
			for t in [-1.0,1.0]:
				var edge := PackedVector3Array()
				for step in [[0,-1.0],[0,1.0],[1,1.0],[1,-1.0]]:
					var p := Vector3.ZERO
					p[axis] = (h[axis]-c)*step[1]
					p[u] = (h[u]-(0.0 if step[0]==0 else c))*s
					p[v] = (h[v]-(c if step[0]==0 else 0.0))*t
					edge.append(point.call(p))
				_polygon(edge,xf.origin,tone,glow)
	for x in [-1.0,1.0]:
		for y in [-1.0,1.0]:
			for z in [-1.0,1.0]:
				var tip := PackedVector3Array()
				for out in 3:
					var p := Vector3((h.x-c)*x,(h.y-c)*y,(h.z-c)*z)
					p[out] += c*[x,y,z][out]
					tip.append(point.call(p))
				_polygon(tip,xf.origin,tone,glow)

func _polygon(points: PackedVector3Array, centre: Vector3, color: Color, glow: bool) -> void:
	var normal := (points[1]-points[0]).cross(points[2]-points[0]).normalized()
	var outward := normal.dot(points[0]-centre) > 0.0
	if not outward: normal = -normal
	var part: Dictionary = _parts[1 if glow else 0]
	var base: int = part.v.size()
	for p in points:
		part.v.append(p); part.n.append(normal); part.c.append(color)
	for k in range(1,points.size()-1):
		# Godot front faces wind clockwise.
		for index in ([0,k+1,k] if outward else [0,k,k+1]): part.i.append(base+index)

## Turned body along +Y from (radius, height) pairs, with hard edges kept.
func lathe(profile: PackedVector2Array, at: Vector3, color: Color, metal: float = .6, turn: Vector3 = Vector3.ZERO, sides: int = 14, glow: bool = false, squash: Vector3 = Vector3.ONE) -> void:
	var xf := Transform3D(Basis.from_euler(turn)*Basis.from_scale(squash),at)
	var normals := xf.basis.inverse().transposed()
	var part: Dictionary = _parts[1 if glow else 0]
	var tone := Color(color.r,color.g,color.b,metal)
	for row in profile.size()-1:
		var a := profile[row]
		var b := profile[row+1]
		var slope := Vector2(b.y-a.y,a.x-b.x).normalized()
		if slope.length_squared()<.5: continue
		var base: int = part.v.size()
		for j in sides+1:
			var angle := float(j)/sides*TAU
			var ring := Vector3(cos(angle),0,sin(angle))
			for p in [a,b]:
				part.v.append(xf*(ring*p.x+Vector3.UP*p.y))
				part.n.append((normals*(ring*slope.x+Vector3.UP*slope.y)).normalized())
				part.c.append(tone)
		for j in sides:
			var k := base+j*2
			for index in [k,k+2,k+1,k+1,k+2,k+3]: part.i.append(index)

func rod(from: Vector3, to: Vector3, radius: float, color: Color, metal: float = .7, end_radius: float = -1.0, sides: int = 10, glow: bool = false) -> void:
	var along := to-from
	var length := along.length()
	if length < .0001: return
	var up := along/length
	var turn := Basis(Quaternion(Vector3.UP,up)) if up.dot(Vector3.UP)>-.9999 else Basis(Vector3.RIGHT,PI)
	var end := radius if end_radius<0.0 else end_radius
	lathe(PackedVector2Array([Vector2(0,0),Vector2(radius,0),Vector2(end,length),Vector2(0,length)]),from,color,metal,turn.get_euler(),sides,glow)

func ball(radius: float, at: Vector3, color: Color, metal: float = .6, glow: bool = false, squash: Vector3 = Vector3.ONE, sides: int = 14) -> void:
	var profile := PackedVector2Array()
	for k in 9:
		var angle := -PI*.5+PI*float(k)/8.0
		profile.append(Vector2(cos(angle)*radius,sin(angle)*radius))
	lathe(profile,at,color,metal,Vector3.ZERO,sides,glow,squash)

func ring(radius: float, thickness: float, at: Vector3, color: Color, metal: float = .6, turn: Vector3 = Vector3.ZERO, sides: int = 18, glow: bool = false, depth: float = -1.0) -> void:
	var half := thickness if depth<0.0 else depth*.5
	lathe(PackedVector2Array([Vector2(radius-thickness,-half),Vector2(radius+thickness*.7,-half),Vector2(radius+thickness,-half*.6),
		Vector2(radius+thickness,half*.6),Vector2(radius+thickness*.7,half),Vector2(radius-thickness,half),Vector2(radius-thickness,-half)]),at,color,metal,turn,sides,glow)

func bolts(points: Array, radius: float, turn: Vector3 = Vector3.ZERO) -> void:
	for p in points:
		lathe(PackedVector2Array([Vector2(radius,-radius*.3),Vector2(radius,radius*.5),Vector2(0,radius*.6)]),p,Color(.42,.43,.44),.8,turn,6)

func finish(key: String) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for index in 2:
		var part: Dictionary = _parts[index]
		if part.v.is_empty(): continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = part.v
		arrays[Mesh.ARRAY_NORMAL] = part.n
		arrays[Mesh.ARRAY_COLOR] = part.c
		arrays[Mesh.ARRAY_INDEX] = part.i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1,surface_material() if index==0 else glow_material())
	_meshes[key] = mesh
	return mesh

static func node(parent: Node3D, mesh: Mesh, at: Vector3, label: String, shadow: bool = false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
