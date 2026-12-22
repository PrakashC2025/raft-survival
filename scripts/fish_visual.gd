extends RefCounted
## A realistic small ocean fish (mackerel-like), built once in code and shared.
## Smooth streamlined body with a dark striped back, a silver flank, a pale
## belly, a lateral line and a gill cover; eyes with a silver ring; two dorsal
## fins, finlets, anal, ventral and pectoral fins and a forked tail.
##
## The mesh faces -Z (head) with the tail toward +Z, 0.45 m long, so a fish
## school can point it with Basis.looking_at(). The swim shader bends the body
## from the head back, more toward the tail. Colours are vertex colours, so a
## MultiMesh instance colour tints each fish.
const LENGTH := .45
const HEAD_Z := -.245
const TAIL_Z := .19
const SWIM_SHADER := preload("res://shaders/underwater_fish.gdshader")
static var _mesh: ArrayMesh
static var _swim_material: ShaderMaterial
static var _still_material: StandardMaterial3D

static func mesh() -> ArrayMesh:
	if _mesh != null: return _mesh
	_mesh = ArrayMesh.new()
	var body := _body()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, body.commit_to_arrays())
	var fins := _fins()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fins.commit_to_arrays())
	return _mesh

## Body thickness from head (t=0) to tail (t=1): a blunt pointed snout, the
## deepest point a third of the way back, and a slim tail stalk.
static func _shape(t: float) -> float:
	var front := smoothstep(0.0, .36, t)
	var back := 1.0 - smoothstep(.36, 1.0, t) * .86
	return sqrt(front) * back

static func _point(t: float, angle: float) -> Vector3:
	var s := _shape(t)
	var z := lerpf(HEAD_Z, TAIL_Z, t)
	# Back is a little rounder than the belly; the body is narrow side to side.
	var height := .056 * s * (1.0 if sin(angle) > 0 else .94)
	return Vector3(cos(angle) * .031 * s, sin(angle) * height - .003 * s, z)

static func _skin(t: float, angle: float, point: Vector3) -> Color:
	var up := sin(angle)
	var back := Color(.07, .20, .24)
	var flank := Color(.58, .66, .70)
	var belly := Color(.90, .92, .90)
	var colour := flank.lerp(back, smoothstep(.05, .7, up)) if up > 0 else flank.lerp(belly, smoothstep(.0, -.6, up))
	# Wavy dark bars over the back, like a mackerel.
	if up > .25:
		var bar := sin(point.z * 120.0 + sin(point.z * 37.0) * 2.2 + absf(cos(angle)) * 6.0)
		colour = colour.darkened(.45 * smoothstep(.55, .9, bar) * smoothstep(.25, .6, up))
	# Lateral line along the side, and the darker edge of the gill cover.
	if absf(up - .18) < .05 and t > .22 and t < .9: colour = colour.darkened(.25)
	var gill := absf(t - (.20 + .025 * cos(up * 2.0)))
	if gill < .012 and up < .75: colour = colour.darkened(.35)
	# Fades toward the snout tip.
	if t < .06: colour = colour.lerp(Color(.35, .40, .42), .5)
	return colour

static func _body() -> SurfaceTool:
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 20; var sides := 12
	for r in rings + 1:
		var t := float(r) / rings
		for j in sides + 1:
			var angle := float(j) / sides * TAU
			var point := _point(t, angle)
			s.set_color(_skin(t, angle, point).srgb_to_linear()); s.set_uv(Vector2(float(j) / sides, t))
			s.add_vertex(point)
	for r in rings:
		for j in sides:
			var a := r * (sides + 1) + j; var b := a + sides + 1
			for index in [a, b, a + 1, a + 1, b, b + 1]: s.add_index(index)
	s.generate_normals()
	return s

static func _tri(s: SurfaceTool, points: Array, colour: Color) -> void:
	var a: Vector3 = points[0]; var b: Vector3 = points[1]; var c: Vector3 = points[2]
	var normal := (b - a).cross(c - a).normalized()
	var linear := colour.srgb_to_linear()
	# Both faces, so thin fins show from either side.
	for point in [a, b, c]: s.set_color(linear); s.set_normal(normal); s.set_uv(Vector2.ZERO); s.add_vertex(point)
	for point in [a, c, b]: s.set_color(linear); s.set_normal(-normal); s.set_uv(Vector2.ZERO); s.add_vertex(point)

static func _fan(s: SurfaceTool, base: Array, tip: Vector3, colour: Color) -> void:
	for index in base.size() - 1: _tri(s, [base[index], base[index + 1], tip], colour)

static func _top(z: float) -> Vector3:
	return _point(clampf((z - HEAD_Z) / (TAIL_Z - HEAD_Z), 0, 1), PI * .5) - Vector3(0, .002, 0)
static func _bottom(z: float) -> Vector3:
	return _point(clampf((z - HEAD_Z) / (TAIL_Z - HEAD_Z), 0, 1), PI * 1.5) + Vector3(0, .002, 0)

static func _fins() -> SurfaceTool:
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fin := Color(.20, .30, .33)
	var pale := Color(.62, .64, .55)
	# First dorsal: spiny, tall at the front. Second dorsal and anal fin are small.
	_fan(s, [_top(-.11), _top(-.08), _top(-.05), _top(-.02)], Vector3(0, .098, -.075), fin)
	_fan(s, [_top(.02), _top(.04), _top(.06)], Vector3(0, .07, .055), fin)
	_fan(s, [_bottom(.025), _bottom(.045), _bottom(.065)], Vector3(0, -.068, .06), pale)
	# Finlets along the tail stalk, above and below.
	for index in 4:
		var z := .085 + index * .022
		_tri(s, [_top(z), _top(z + .012), _top(z + .012) + Vector3(0, .014, .006)], Color(.55, .50, .25))
		_tri(s, [_bottom(z), _bottom(z + .012), _bottom(z + .012) + Vector3(0, -.013, .006)], Color(.55, .50, .25))
	# Paired fins: pectorals behind the gills, ventrals under the belly.
	for side in [-1.0, 1.0]:
		var root_a := Vector3(side * .028, -.012, -.145); var root_b := Vector3(side * .026, -.022, -.125)
		_tri(s, [root_a, root_b, Vector3(side * .052, -.036, -.075)], fin)
		_tri(s, [root_a, Vector3(side * .052, -.036, -.075), Vector3(side * .045, -.018, -.085)], fin)
		_tri(s, [Vector3(side * .012, -.05, -.11), Vector3(side * .010, -.052, -.09), Vector3(side * .03, -.075, -.06)], pale)
	# Forked tail: two curved lobes from the stalk with a notch in the middle.
	var stalk := TAIL_Z - .004
	var upper := [Vector3(0, .012, stalk), Vector3(0, .040, stalk + .040), Vector3(0, .066, stalk + .078), Vector3(0, .080, stalk + .102)]
	var lower := [Vector3(0, -.012, stalk), Vector3(0, -.038, stalk + .040), Vector3(0, -.062, stalk + .078), Vector3(0, -.076, stalk + .100)]
	var notch := Vector3(0, 0, stalk + .046)
	for index in 3:
		_tri(s, [upper[index], upper[index + 1], notch], fin)
		_tri(s, [lower[index], notch, lower[index + 1]], fin)
	_tri(s, [upper[0], notch, lower[0]], fin)
	# Eyes: a silver ring around a dark pupil, slightly domed, on each side.
	for side in [-1.0, 1.0]:
		var t := .085
		var centre := _point(t, 0.0 if side > 0 else PI) + Vector3(side * .0015, .014, 0)
		for ring in 2:
			var radius := .0105 if ring == 0 else .0058
			var colour := Color(.78, .72, .50) if ring == 0 else Color(.01, .01, .012)
			var rim := []
			for step in 9:
				var a := TAU * float(step) / 8.0
				rim.append(centre + Vector3(side * (.0005 + ring * .0012), cos(a) * radius, sin(a) * radius))
			_fan(s, rim, centre + Vector3(side * (.002 + ring * .0015), 0, 0), colour)
	return s

## Swimming material for single fish (the school uses its own instance colours).
static func swim_material() -> ShaderMaterial:
	if _swim_material == null:
		_swim_material = ShaderMaterial.new(); _swim_material.shader = SWIM_SHADER
		_swim_material.set_shader_parameter("single_fish", true)
	return _swim_material

static func still_material() -> StandardMaterial3D:
	if _still_material == null:
		_still_material = StandardMaterial3D.new()
		_still_material.vertex_color_use_as_albedo = true
		_still_material.roughness = .32; _still_material.metallic = .25
	return _still_material

## A fish node whose head points along +X, like the old coastal_fish model, so
## existing code that turns and sizes fish keeps working. `length` in metres.
static func create(length: float = LENGTH, swimming: bool = false) -> Node3D:
	var root := Node3D.new(); root.name = "Fish"
	var body := MeshInstance3D.new(); body.name = "Body"; body.mesh = mesh()
	if swimming: body.material_override = swim_material()
	else: body.material_override = still_material()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.rotation.y = -PI * .5
	body.scale = Vector3.ONE * (length / (LENGTH + .09))
	# Centre the fish (snout to tail tip) on the node.
	body.position.x = (HEAD_Z + TAIL_Z + .10) * .5 * body.scale.x
	root.add_child(body)
	return root
