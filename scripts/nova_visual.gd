extends Node3D
## NOVA's body, drawn by code: a palm-sized rescue float with a smooth pearl
## shell, a dark face plate, two ducted fans, swept ears and two small hands.
## It looks along -Z. About 6k triangles; two materials, plus the dive shell.
const BODY := preload("res://shaders/nova_body.gdshader")
const FACE := preload("res://shaders/nova_face.gdshader")
const SHELL := preload("res://shaders/nova_shell.gdshader")
const PEARL := Color(.80,.83,.83)
const SLATE := Color(.075,.125,.155)
const CORAL := Color(.93,.27,.12)
const STEEL := Color(.36,.39,.41)
const DARK := Color(.022,.028,.034)
const PALE := Color(.42,.82,1.0)
const SIZE := Vector3(.150,.128,.140)
static var _meshes: Dictionary = {}
var body: MeshInstance3D
var face: ShaderMaterial
var paint: ShaderMaterial
var shell: MeshInstance3D
var fans: Array[MeshInstance3D] = []
var hands: Array[MeshInstance3D] = []

func _ready() -> void:
	paint = ShaderMaterial.new();paint.shader = BODY
	face = ShaderMaterial.new();face.shader = FACE
	body = _show(_mesh("body"),paint,"Body",self)
	_show(_mesh("face"),face,"Face",body)
	for side in [-1.0,1.0]:
		var fan := _show(_mesh("fan"),paint,"FanL" if side<0 else "FanR",body)
		fan.position = Vector3(side*.222,.012,.018);fan.rotation.z = side*-.16;fans.append(fan)
		fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var hand := _show(_mesh("hand"),paint,"HandL" if side<0 else "HandR",self)
		hand.scale.x = side;hand.position = Vector3(side*.115,-.115,-.075);hands.append(hand)
	var glass := ShaderMaterial.new();glass.shader = SHELL
	var bubble := SphereMesh.new();bubble.radius = .31;bubble.height = .50;bubble.radial_segments = 28;bubble.rings = 14
	shell = _show(bubble,glass,"DiveShell",self);shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;shell.visible = false

func _show(mesh: Mesh, material: Material, label: String, parent: Node3D) -> MeshInstance3D:
	var made := MeshInstance3D.new();made.name = label;made.mesh = mesh;made.material_override = material;parent.add_child(made);return made

func mood(key: String, value: Variant) -> void: face.set_shader_parameter(key,value)
func dive(amount: float) -> void:
	shell.visible = amount>.01
	(shell.material_override as ShaderMaterial).set_shader_parameter("shown",amount)

# ------------------------------------------------------------------ meshes
static func _mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"body": _build_body(st)
			"face": _build_face(st)
			"fan": _build_fan(st)
			"hand": _build_hand(st)
		_meshes[kind] = st.commit()
	return _meshes[kind]

## A grid of points u,v in 0..1 made into a smooth sheet. `paint_of` gives
## [colour, metallic, glow] (or the face's UV as a Vector2).
static func _sheet(st: SurfaceTool, across: int, down: int, spot: Callable, paint_of: Callable, flip: bool = false) -> void:
	var e := .0015
	var points: Array = []
	for j in down+1:
		for i in across+1:
			var u := i/float(across);var v := j/float(down)
			var at: Vector3 = spot.call(u,v)
			var du: Vector3 = spot.call(u+e,v)-spot.call(u-e,v)
			var dv: Vector3 = spot.call(u,minf(v+e,1.0))-spot.call(u,maxf(v-e,0.0))
			var n := dv.cross(du)
			if n.length()<1e-10:
				# A pole: away from the middle row; the visor's centre simply looks out.
				n = (at if paint_of.call(u,v,at) is Vector2 else at-spot.call(u,.5))*(-1.0 if flip else 1.0)
			n = n.normalized()*(-1.0 if flip else 1.0)
			points.append([at,n,paint_of.call(u,v,at)])
	for j in down:
		for i in across:
			var a := j*(across+1)+i;var b := a+1;var c := a+across+1;var d := c+1
			for index in ([a,c,b,b,c,d] if flip else [a,b,c,b,d,c]):
				var p: Array = points[index]
				st.set_normal(p[1])
				if p[2] is Vector2: st.set_uv(p[2])
				else: st.set_color(p[2][0]);st.set_uv(Vector2(p[2][1],p[2][2]))
				st.add_vertex(p[0])

static func _power(x: float, k: float) -> float: return signf(x)*pow(absf(x),k)

## The egg: slightly squared, with real grooves where the shell halves meet.
static func _egg(yaw: float, pitch: float, out: float = 0.0) -> Vector3:
	var c := _power(cos(pitch),.86);var s := _power(sin(pitch),.92)
	var at := Vector3(sin(yaw)*c*SIZE.x,s*SIZE.y,-cos(yaw)*c*SIZE.z)
	if at.y<0.0: at.x *= 1.0-.18*absf(s);at.z *= 1.0-.14*absf(s)
	return at+at.normalized()*out

const GROOVES := [-.17,.62]
static func _build_body(st: SurfaceTool) -> void:
	# Rows crowd round the grooves so the seams are cut, not painted.
	var rows := [-1.5707,-1.25,-.95,-.68,-.45,-.28,-.200,-.186,-.154,-.140,-.02,.16,.34,.50,.588,.604,.636,.652,.80,1.0,1.25,1.5707]
	var row_at := func(v: float) -> float:
		var x := v*(rows.size()-1);var i := clampi(floori(x),0,rows.size()-2);return lerpf(rows[i],rows[i+1],x-i)
	_sheet(st,32,rows.size()-1,func(u: float,v: float) -> Vector3:
		var pitch: float = row_at.call(v);var sink := 0.0
		for groove in GROOVES: sink = maxf(sink,1.0-smoothstep(.012,.028,absf(pitch-groove)))
		return _egg(u*TAU,pitch,-.0045*sink),
		func(u: float,v: float,_at: Vector3) -> Array:
			var pitch: float = row_at.call(v)
			for groove in GROOVES:
				if absf(pitch-groove)<.020: return [DARK,.2,0.0]
			if pitch<GROOVES[0]: return [SLATE,.35,0.0]
			var back := absf(wrapf(u*TAU-PI,-PI,PI))
			if pitch>GROOVES[1] and absf(back)<.30: return [CORAL,.0,0.0]
			return [PEARL,.05,0.0])
	# Bezel round the visor.
	_sheet(st,36,6,func(u: float,v: float) -> Vector3:
		var way := Vector2.from_angle(u*TAU);var tube := v*TAU
		var mid := _visor(way,1.0);var out := mid.normalized()
		var next := _visor(Vector2.from_angle(u*TAU+.02),1.0)
		var side := (next-mid).normalized().cross(out).normalized()
		return mid+out*(cos(tube)*.0055+.001)+side*sin(tube)*.0062,
		func(_u: float,v: float,_at: Vector3) -> Array: return [STEEL if v>.15 and v<.85 else DARK,.75,0.0],true)
	for side in [-1.0,1.0]:
		var hub := Vector3(side*.222,.012,.018);var tilt := Basis(Vector3.BACK,side*-.16)
		# Duct: a proper wing profile rolled into a ring, with a coral lip in front.
		_sheet(st,24,8,func(u: float,v: float) -> Vector3:
			var turn := v*TAU;var r := .058+cos(turn)*.0075*(1.0 if cos(turn)>0 else .55);var y := sin(turn)*.021
			return hub+tilt*Vector3(sin(u*TAU)*r,y,cos(u*TAU)*r),
			func(u: float,v: float,_at: Vector3) -> Array:
				var turn := v*TAU
				if sin(turn)>.72: return [CORAL,.0,0.0] if absf(wrapf(u*TAU-PI,-PI,PI))<.75 else [STEEL,.7,0.0]
				return [DARK,.2,0.0] if cos(turn)<-.2 else [PEARL,.05,0.0],true)
		# Arm, motor and three struts under the blades.
		_tube(st,Vector3(side*.135,.004,.012),hub+Vector3(-side*.056,-.004,0),.016,.011,SLATE,.35)
		_tube(st,hub+Vector3(0,-.018,0),hub+Vector3(0,.004,0),.012,.010,STEEL,.8)
		for index in 3:
			var way := Vector3(cos(index*TAU/3.0+.5),0,sin(index*TAU/3.0+.5))
			_tube(st,hub+Vector3(0,-.014,0),hub+way*.055+Vector3(0,-.012,0),.0030,.0024,DARK,.4,4)
		# Navigation light at the outer rim.
		_ball(st,hub+tilt*Vector3(side*.0665,0,0),Vector3(.006,.009,.012),PALE,1.6)
		# Swept ear: thin, leaf-shaped, coral at the tip.
		_sheet(st,10,9,func(u: float,v: float) -> Vector3:
			var root := Vector3(side*.070,.105,.022);var tip := Vector3(side*.128,.222,.105)
			var mid := root.lerp(tip,v)+Vector3(side*-.004,.020,-.012)*sin(v*PI)
			var wide := .024*sqrt(maxf(0.0,1.0-pow(v,2.4)))+.0004;var thin := .0056*(1.0-v*.7)
			return mid+Vector3(side*cos(u*TAU)*thin,0,sin(u*TAU)*wide),
			func(_u: float,v: float,_at: Vector3) -> Array: return [CORAL,.0,0.0] if v>.72 else ([DARK,.2,0.0] if v>.66 else [PEARL,.05,0.0]),side>0)
		# Three cooling slots on each cheek.
		for index in 3:
			var a := _egg(side*(1.72+index*.13),-.34,.0010);var b := _egg(side*(1.72+index*.13),-.52,.0010)
			_tube(st,a,b,.0034,.0034,DARK,.2,4)
	# Lift ring below: this is the soft light it carries at night.
	_sheet(st,24,5,func(u: float,v: float) -> Vector3:
		var turn := v*TAU;var r := .060+cos(turn)*.0052;return Vector3(sin(u*TAU)*r,-.1155+sin(turn)*.0052,cos(u*TAU)*r),
		func(_u: float,_v: float,_at: Vector3) -> Array: return [PALE,.0,1.5],true)
	# Little beam emitter under the chin, a tail fin and a rescue strap eye on top.
	_tube(st,Vector3(0,-.084,-.090),Vector3(0,-.090,-.137),.0125,.0095,STEEL,.8,14)
	_ball(st,Vector3(0,-.0903,-.1375),Vector3(.0066,.0066,.004),PALE,1.8)
	_sheet(st,8,7,func(u: float,v: float) -> Vector3:
		var mid := Vector3(0,.045,.120).lerp(Vector3(0,.120,.205),v);var wide := .034*(1.0-v*.62)*sqrt(maxf(0.0,1.0-pow(v,6.0)))+.0004
		return mid+Vector3(cos(u*TAU)*.0052*(1.0-v*.6),sin(u*TAU)*wide*.35,-sin(u*TAU)*wide),
		func(_u: float,v: float,_at: Vector3) -> Array: return [CORAL,.0,0.0] if v>.75 else [SLATE,.35,0.0])
	_sheet(st,12,6,func(u: float,v: float) -> Vector3:
		var ring := u*TAU;var turn := v*TAU;var r := .016+cos(turn)*.0034;return Vector3(sin(turn)*.0034,.128+cos(ring)*r,.018+sin(ring)*r),
		func(_u: float,_v: float,_at: Vector3) -> Array: return [STEEL,.85,0.0])

## The visor is a soft rectangle on the front of the egg.
static func _visor(way: Vector2, r: float) -> Vector3:
	var k := pow(pow(absf(way.x),3.0)+pow(absf(way.y),3.0),-1.0/3.0)*r
	return _egg(way.x*k*.98,way.y*k*.50+.17,lerpf(.0052,.0010,pow(r,4.0)))

static func _build_face(st: SurfaceTool) -> void:
	_sheet(st,32,6,func(u: float,v: float) -> Vector3: return _visor(Vector2.from_angle(u*TAU),v),
		func(u: float,v: float,_at: Vector3) -> Vector2: return Vector2.from_angle(u*TAU)*v,true)

static func _build_fan(st: SurfaceTool) -> void:
	for blade in 4:
		var turn := Basis(Vector3.UP,blade*TAU/4.0)
		_sheet(st,6,5,func(u: float,v: float) -> Vector3:
			var r := lerpf(.007,.0475,v);var wide := lerpf(.008,.015,sin(v*PI*.8));var twist := lerpf(.75,.30,v)
			var x := cos(u*TAU)*wide;var y := sin(u*TAU)*.0012
			return turn*Vector3(r,x*sin(twist)+y,x*cos(twist)+v*v*.007),
			func(_u: float,v: float,_at: Vector3) -> Array: return [PEARL if v>.8 else STEEL,.3,0.0])
	_ball(st,Vector3(0,.004,0),Vector3(.0105,.0085,.0105),CORAL,0.0)

## A mitten with a cuff and a thumb.
static func _build_hand(st: SurfaceTool) -> void:
	_ball(st,Vector3.ZERO,Vector3(.021,.026,.018),PEARL,0.0,12,7)
	_ball(st,Vector3(-.017,.004,-.006),Vector3(.0085,.013,.0085),PEARL,0.0,7,5)
	_sheet(st,10,5,func(u: float,v: float) -> Vector3:
		var turn := v*TAU;var r := .0125+cos(turn)*.0042;return Vector3(sin(u*TAU)*r,.024+sin(turn)*.0058,cos(u*TAU)*r),
		func(_u: float,_v: float,_at: Vector3) -> Array: return [SLATE,.35,0.0],true)

static func _ball(st: SurfaceTool, at: Vector3, r: Vector3, tint: Color, glow: float, across: int = 8, down: int = 5) -> void:
	_sheet(st,across,down,func(u: float,v: float) -> Vector3:
		var pitch := (v-.5)*PI;return at+Vector3(sin(u*TAU)*cos(pitch)*r.x,sin(pitch)*r.y,-cos(u*TAU)*cos(pitch)*r.z),
		func(_u: float,_v: float,_at: Vector3) -> Array: return [tint,.0,glow])

static func _tube(st: SurfaceTool, from: Vector3, to: Vector3, ra: float, rb: float, tint: Color, metal: float, across: int = 12) -> void:
	var way := (to-from).normalized();var x := way.cross(Vector3.UP if absf(way.y)<.9 else Vector3.RIGHT).normalized();var z := x.cross(way)
	# Rounded ends: the radius closes over the first and last row.
	_sheet(st,across,5,func(u: float,v: float) -> Vector3:
		var row := v*5.0;var r := lerpf(ra,rb,v)*(minf(1.0,row*1.0) if row<1.0 else minf(1.0,(5.0-row)*1.0))
		var along := clampf((row-1.0)/3.0,0.0,1.0)
		return from.lerp(to,along)+(x*cos(u*TAU)+z*sin(u*TAU))*r,
		func(_u: float,_v: float,_at: Vector3) -> Array: return [tint,metal,0.0])
