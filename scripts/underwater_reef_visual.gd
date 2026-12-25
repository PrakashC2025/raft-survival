extends RefCounted
## Original reusable reef geometry. No downloaded models or runtime textures.
static var _cache: Dictionary = {}
## Corals and reef heads grown by tools/modelling/reef.py.
const GROWN := preload("res://models/reef/reef.glb")

static func _load_grown() -> void:
	var root := GROWN.instantiate()
	for part in root.find_children("*","MeshInstance3D",true,false):_cache[str(part.name)]=(part as MeshInstance3D).mesh
	root.free()

## A leaf from a root point: it rises, bows outward and tapers to a soft tip.
## `ruffle` waves its edges; `bow` is how far the tip hangs over.
static func _leaf(s: SurfaceTool, root: Vector3, lean: Vector3, tall: float, width: float, steps: int, shade: Color, ruffle: float=0.0, bow: float=.35, belly: float=0.0) -> void:
	var out := Vector3(lean.x,0,lean.z);var side := Vector3(out.z,0,-out.x).normalized()
	var twist := root.x*9.0+root.z*7.0
	var row := []
	for step in steps+1:
		var t := float(step)/steps
		var at := root+out*(t*t*1.0)+Vector3.UP*tall*(t-bow*t*t*.5)
		var across := side.rotated(Vector3.UP,(t-.2)*.7*sin(twist))
		var half := width*(lerpf(.55,1.0,minf(t*4.0,1.0)) if belly==0.0 else lerpf(.25,1.0,sin(minf(t*1.25+.05,1.0)*PI)*belly+(1.0-belly)))*sqrt(maxf(0.0,1.0-pow(t,3.0)))
		var wave := Vector3(out.x,.25,out.z).normalized()*sin(t*17.0+twist)*ruffle*t
		row.append([at-across*half+wave,at+across*half-wave,t])
	for step in steps:
		var a: Array=row[step];var b: Array=row[step+1]
		var points := [a[0],a[1],b[0],a[1],b[1],b[0]] if step<steps-1 else [a[0],a[1],b[0]]
		var uv := [Vector2(0,a[2]),Vector2(1,a[2]),Vector2(0,b[2]),Vector2(1,a[2]),Vector2(1,b[2]),Vector2(0,b[2])]
		for v in points.size():s.set_color(shade);s.set_uv(uv[v]);s.add_vertex(points[v])


static func mesh(kind: String) -> ArrayMesh:
	if _cache.has(kind): return _cache[kind]
	if not _cache.has("ReefHeadA"):
		_load_grown()
		if _cache.has(kind): return _cache[kind]
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new(); rng.seed=kind.hash()
	match kind:
		"Arch":
			for section in 18:
				var a := section*PI/18;var b := (section+1)*PI/18
				for ring in 10:
					var c := ring*TAU/10;var d := (ring+1)*TAU/10
					var points := [_arch_point(a,c),_arch_point(a,d),_arch_point(b,c),_arch_point(a,d),_arch_point(b,d),_arch_point(b,c)]
					for point in points:s.set_color(Color.WHITE);s.set_uv(Vector2.ZERO);s.add_vertex(point)
		"Urchin":
			_sphere(s,Vector3(0,.12,0),Vector3.ONE*.12,Color(.11,.055,.13),10,5)
			for spine in 28:
				var a := spine*2.4; var y := .12+float(spine%7)/8
				var direction := Vector3(cos(a)*sqrt(1-y*y),y,sin(a)*sqrt(1-y*y))
				_branch(s,Vector3(0,.12,0)+direction*.10,Vector3(0,.12,0)+direction*.32,.009,Color(.12,.075,.15))
		"Shell":
			_sphere(s,Vector3(0,.035,0),Vector3(.16,.055,.13),Color(.70,.62,.47),12,6)
			for ridge in 9:
				var a := -.7+ridge*.175
				_branch(s,Vector3(0,.04,-.09),Vector3(sin(a)*.14,.065,cos(a)*.13),.005,Color(.84,.77,.61))
		"Kelp":
			# Young giant kelp: two stipes with long ruffled blades and their floats.
			for stem in 2:
				var foot := Vector3(stem*.16,0,stem*.09);var tall := 4.5-stem*1.4
				var before := foot
				for joint in range(1,8):
					var t := float(joint)/7
					var next := foot+Vector3(sin(t*3.0+stem)*.20,tall*t,cos(t*2.4+stem*2.0)*.14)
					_leaf(s,before,next-before,next.y-before.y,.016,1,Color(.55,.50,.34),0.0,0.0)
					for leaf in 3:
						var a := (joint*3+leaf)*2.4+stem;var at := before.lerp(next,float(leaf)/3)
						_leaf(s,at,Vector3(cos(a),0,sin(a))*(.62-.25*t),.42-.30*t+rng.randf()*.2,.075,5,Color(.9,.92+rng.randf()*.1,.8),.035,1.1,.8)
					before = next
		"Grass":
			for leaf in 12:
				var a := leaf*2.4;var r := .06+.16*sqrt(float(leaf)/12)
				_leaf(s,Vector3(cos(a)*r,-.02,sin(a)*r),Vector3(cos(a+rng.randf())*.14,0,sin(a+rng.randf())*.14),.16+rng.randf()*.24,.009,2,Color(.85+rng.randf()*.3,1,.8))
		"Seagrass":
			# Eelgrass: long ribbons from a mat of roots, so tufts grow into a lawn.
			for leaf in 11:
				var a := leaf*2.4+rng.randf()*.6;var r := .30*sqrt((leaf+.5)/11)
				var hang := a+rng.randfn(0,.8)
				_leaf(s,Vector3(cos(a)*r,-.03,sin(a)*r),Vector3(cos(hang),0,sin(hang))*rng.randf_range(.10,.34),rng.randf_range(.45,1.02),rng.randf_range(.011,.017),3,Color(.80+rng.randf()*.35,1,.78),0.0,.45)
		"RibbonWeed":
			# Sugar kelp: broad belts with crimped edges on short stalks.
			for leaf in 6:
				var a := leaf*2.4+rng.randf()*.5;var root := Vector3(cos(a)*.07,-.02,sin(a)*.07)
				_leaf(s,root,Vector3(cos(a),0,sin(a))*rng.randf_range(.35,.75),rng.randf_range(.75,1.55),rng.randf_range(.055,.085),8,Color(1.12,.92+rng.randf()*.1,.62),.045,.8,.7)
		"RedAlgae":
			# Dulse: flat fronds that fork and fork again.
			for stem in 9:
				var a := stem*2.4;var lean := Vector3(cos(a),0,sin(a))*rng.randf_range(.10,.26);var tall := rng.randf_range(.16,.34)
				var root := Vector3(cos(a)*.05,-.02,sin(a)*.05)
				_leaf(s,root,lean,tall,.022,2,Color(.9,.8,.8),0.0,.2)
				for fork: float in [-1.0,1.0]:
					_leaf(s,root+lean*.8+Vector3.UP*tall*.72,Vector3(cos(a+fork*.6),0,sin(a+fork*.6))*.16,tall*.9,.034,3,Color(1.1,.95,.95),.02,.5,.6)
		"SeaLettuce":
			for leaf in 9:
				var a := leaf*2.4;_leaf(s,Vector3(cos(a)*.04,-.02,sin(a)*.04),Vector3(cos(a),0,sin(a))*rng.randf_range(.14,.30),rng.randf_range(.14,.30),rng.randf_range(.07,.11),5,Color(1.0+rng.randf()*.3,1.25,.55),.050,.9,.9)
		"SeaFern":
			# Feathery green algae: a mid rib with paired leaflets.
			for stem in 7:
				var a := stem*2.4;var lean := Vector3(cos(a),0,sin(a))*rng.randf_range(.08,.24);var tall := rng.randf_range(.25,.52);var root := Vector3(cos(a)*.09,-.02,sin(a)*.09)
				for pair in 7:
					var t := (pair+1.0)/8;var at := root+lean*t*t+Vector3.UP*tall*t*.92
					for hand: float in [-1.0,1.0]:
						var reach: Vector3=Vector3(-sin(a),0,cos(a))*hand*.13*sin(t*2.6+.35)
						_leaf(s,at,reach,.05,.008,1,Color(.8,1.1,.7),0.0,0.0)
				_leaf(s,root,lean,tall,.006,3,Color(.7,.9,.6),0.0,.1)
		"Anemone":
			_sphere(s,Vector3(0,.12,0),Vector3(.24,.14,.22),Color(.48,.28,.23))
			for arm in 18:
				var a:=arm*2.4;var start:=Vector3(cos(a)*.13,.15,sin(a)*.13)
				_branch(s,start,start+Vector3(cos(a)*.13,.25+float(arm%4)*.035,sin(a)*.13),.018,Color(.71,.46,.31))
		"Driftwood":
			_branch(s,Vector3(-.7,.15,-.08),Vector3(.8,.22,.10),.13,Color(.31,.25,.16))
			_branch(s,Vector3(.2,.18,0),Vector3(.5,.28,.4),.06,Color(.30,.24,.15))
		"Scrap":
			var box := BoxMesh.new();box.size=Vector3(.6,.08,.4)
			s.set_color(Color(.29,.22,.16));s.append_from(box,0,Transform3D(Basis.from_euler(Vector3(.15,.3,.18)),Vector3(0,.10,0)))
		"Container":
			var box := BoxMesh.new();box.size=Vector3(.7,.42,.48)
			s.set_color(Color(.33,.28,.19));s.append_from(box,0,Transform3D(Basis.IDENTITY,Vector3(0,.21,0)))
	s.generate_normals(); var result := s.commit(); _cache[kind]=result
	return result

static func _sphere(s: SurfaceTool, at: Vector3, size: Vector3, colour: Color, segments: int=10, rings: int=5) -> void:
	var sphere := SphereMesh.new(); sphere.radius=1; sphere.height=2; sphere.radial_segments=segments; sphere.rings=rings
	# append_from preserves the source's vertex channels; apply colour explicitly.
	var arrays := sphere.surface_get_arrays(0)
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	for i in index:
		s.set_color(colour.srgb_to_linear());s.set_uv(Vector2.ZERO);s.add_vertex(at+points[i]*size)

static func _arch_point(angle: float, ring: float) -> Vector3:
	var wear := 1.0+sin(angle*17+ring*3)*.07+cos(angle*9-ring*2)*.04
	var radial := 4.5+cos(ring)*.92*wear
	return Vector3(cos(angle)*radial,.5+sin(angle)*radial,sin(ring)*2.25*wear)

static func _branch(s: SurfaceTool, start: Vector3, end: Vector3, radius: float, colour: Color) -> void:
	var direction := (end-start).normalized()
	var side := direction.cross(Vector3.FORWARD).normalized()
	if side.length_squared()<.1:side=Vector3.RIGHT
	var other := direction.cross(side).normalized()
	for segment in 7:
		var a := segment*TAU/7;var b := (segment+1)*TAU/7
		var pa := (cos(a)*side+sin(a)*other)*radius
		var pb := (cos(b)*side+sin(b)*other)*radius
		for point in [start+pa,start+pb,end+pa*.55,start+pb,end+pb*.55,end+pa*.55]:
			s.set_color(colour.srgb_to_linear());s.set_uv(Vector2.ZERO);s.add_vertex(point)

static func _tube(s: SurfaceTool, at: Vector3, radius: float, height: float, colour: Color) -> void:
	for segment in 12:
		var a := segment*TAU/12; var b := (segment+1)*TAU/12
		var lower_a := at+Vector3(cos(a)*radius,0,sin(a)*radius)
		var lower_b := at+Vector3(cos(b)*radius,0,sin(b)*radius)
		var upper_a := at+Vector3(cos(a)*radius*1.1,height,sin(a)*radius*1.1)
		var upper_b := at+Vector3(cos(b)*radius*1.1,height,sin(b)*radius*1.1)
		var inner_a := at+Vector3(cos(a)*radius*.75,height,sin(a)*radius*.75)
		var inner_b := at+Vector3(cos(b)*radius*.75,height,sin(b)*radius*.75)
		for point in [lower_a,lower_b,upper_a,lower_b,upper_b,upper_a,upper_a,upper_b,inner_a,upper_b,inner_b,inner_a]:
			s.set_color(colour.srgb_to_linear());s.set_uv(Vector2.ZERO);s.add_vertex(point)
		for point in [inner_a,inner_b,inner_a-Vector3.UP*height*.45,inner_b,inner_b-Vector3.UP*height*.45,inner_a-Vector3.UP*height*.45]:
			s.set_color(colour.darkened(.4).srgb_to_linear());s.set_uv(Vector2.ZERO);s.add_vertex(point)

## A light strap leaf: three segments, constant width, rounded tip. Six
## triangles per leaf keeps dense seagrass meadows cheap on phones.
static func _ribbon(s: SurfaceTool, at: Vector3, reach: Vector3, width: float) -> void:
	var side := Vector3(reach.z,0,-reach.x).normalized()
	for segment in 3:
		var a := float(segment)/3; var b := float(segment+1)/3
		var first := at+reach*Vector3(a*a,a,a*a);var last := at+reach*Vector3(b*b,b,b*b)
		var wa := width; var wb := width*(.35 if segment==2 else 1.0)
		var points := [first-side*wa,first+side*wa,last-side*wb,first+side*wa,last+side*wb,last-side*wb]
		var uv := [Vector2(0,a),Vector2(1,a),Vector2(0,b),Vector2(1,a),Vector2(1,b),Vector2(0,b)]
		for v in 6:s.set_color(Color(.85,1,.8));s.set_uv(uv[v]);s.add_vertex(points[v])

static func _blade(s: SurfaceTool, at: Vector3, reach: Vector3, width: float) -> void:
	var side := Vector3(reach.z,0,-reach.x).normalized()
	for segment in 6:
		var a := float(segment)/6; var b := float(segment+1)/6
		var first := at+reach*Vector3(a*a,a,a*a);var last := at+reach*Vector3(b*b,b,b*b)
		var wa := width*sin(a*PI); var wb := width*sin(b*PI)
		var points := [first-side*wa,first+side*wa,last-side*wb,first+side*wa,last+side*wb,last-side*wb]
		var uv := [Vector2(0,a),Vector2(1,a),Vector2(0,b),Vector2(1,a),Vector2(1,b),Vector2(0,b)]
		for v in 6:s.set_color(Color.WHITE);s.set_uv(uv[v]);s.add_vertex(points[v])
