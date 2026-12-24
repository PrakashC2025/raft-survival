extends Node3D
## How a titan reaches its island. Each one comes its own way:
##  sea     it wades out of the water          crate   a cargo plane drops it in a steel box
##  ground  it digs itself out of the earth    sky     it falls burning, like a star
##  statue  it stood there all along
## The titan cannot be hurt and deals no blows until `done`. Afterwards this
## node only tidies up what was left lying about.
const CONTACT := preload("res://scripts/contact_audio.gd")
const VISUAL := preload("res://scripts/titan_visual.gd")
const WORDS := {"sea":["IT COMES FROM THE SEA","LOOK TO THE WATER"],"crate":["AEON CARGO PLANE","CLEAR THE LANDING CIRCLE"],
	"ground":["THE GROUND IS MOVING","GET BACK"],"sky":["SOMETHING IS FALLING","CLEAR THE LANDING CIRCLE"],"statue":["THE OLD GUARDIAN WAKES","GET BACK"]}
const PLANE_HEIGHT := 34.0
const PLANE_SPEED := 42.0
const RELEASE := 1.72           # seconds until the box leaves the plane
const FALL := 1.95
var titan: Node3D
var kind := "statue"
var done := false
var focus: Node3D              # what the story camera follows
var home: Node3D               # a still point on the ground
var t := 0.0
var _beat := 0
var _tick := 0.0
var _start := Vector3.ZERO
var _plane: Node3D
var _crate: Node3D
var _sides: Array[Node3D] = []
var _roof: Node3D
var _trail: CPUParticles3D
var _smoke: CPUParticles3D
static var _plane_mesh: ArrayMesh
static var _skins: Dictionary = {}

func begin(owner_titan: Node3D, how: String) -> void:
	name = "TitanArrival";titan = owner_titan;kind = how
	top_level = true
	titan.add_child(self)
	global_transform = Transform3D(Basis(Vector3.UP,titan.global_rotation.y),titan.home)
	home = Node3D.new();add_child(home)
	focus = titan
	if kind=="sea":
		_start = _offshore()
		if not _start.is_finite(): kind = "ground"
	titan._say(WORDS[kind][0],WORDS[kind][1],3.2)
	match kind:
		"sea": titan.global_position = _start+Vector3.DOWN*3.4*titan.size
		"crate": titan.visual.visible = false;_make_plane();_warn_circle(5.0*titan.size,RELEASE+FALL)
		"ground": titan.global_position.y = titan.home.y-(titan.visual.tall+1.6)*titan.size
		"sky": _make_trail();_warn_circle(5.0*titan.size,2.0);_sky(0.0)

func _sound(stream: AudioStream, volume: float, at: Vector3) -> void: titan.player.call("play_world_sfx",stream,volume,at)
func _warn_circle(radius: float, seconds: float) -> void:
	titan.director.effects.ring(titan.home+Vector3.UP*.15,radius*1.1,radius*.5,seconds,Color(1,.32,.10,1))

## One step of the arrival; returns the pose the titan holds meanwhile.
func step(delta: float) -> Dictionary:
	t += delta;_tick += delta
	var fx: Node = titan.director.effects
	var size: float = titan.size
	match kind:
		"sea": return _wade(delta)
		"crate":
			if t>=RELEASE and _beat==0: _beat = 1;_make_crate();focus = _crate;_sound(CONTACT.pick_action("door_open"),4.0,_plane.global_position)
			if _beat==1:
				var u := clampf((t-RELEASE)/FALL,0.0,1.0)
				# It leaves the ramp with the plane's speed and loses it to the air.
				_crate.position = Vector3((_plane_x(RELEASE))*pow(1.0-u,1.6),(PLANE_HEIGHT-4.0)*(1.0-u*u),0)
				_crate.rotation = Vector3(.10*sin(t*2.1),0,.16*sin(t*2.7))*(1.0-u)
				if u>=1.0:
					_beat = 2;titan.visual.visible = true;_land(1.5)
					_sound(CONTACT.pick("metal"),6.0,titan.home)
			if _beat==2 and t>RELEASE+FALL+.75:
				_beat = 3;_open_crate();_sound(CONTACT.pick_action("door_open"),5.0,titan.home);_sound(CONTACT.pick("robot_charge"),0.0,titan.home)
			if t>RELEASE+FALL+1.5: _finish(.8)
			return VISUAL.kneel()
		"ground":
			if t>.25+_beat*.38 and _beat<4:
				_beat += 1
				var way := Vector3(cos(_beat*2.4),0,sin(_beat*2.4))*2.6*size
				titan._erupt(titan.home+way,1.5);titan.director.shake(.5)
			var out := smoothstep(1.0,4.0,t)
			titan.global_position = titan.home+Vector3.DOWN*(titan.visual.tall+1.6)*size*(1.0-out)
			if _tick>.30 and t>.9 and out<1.0: _tick = 0.0;fx.dust(titan.home+Vector3(randf_range(-2,2),.2,randf_range(-2,2))*size,1.8*size);titan._crumble(titan.home+Vector3.UP*.4,2,.24);titan.director.shake(.35);_sound(CONTACT.pick("boss_clang"),1.0,titan.home)
			var pose := VISUAL.stand();var deep: float = (titan.visual.tall+1.6)*(1.0-out)
			# First two hands, then they press on the edge and lift the rest.
			var hold := minf(7.7,deep+.85)
			pose.hands = [Vector3(-2.5,hold,-1.9),Vector3(2.5,hold,-1.9)];pose.back = Vector3(-.55*(1.0-out)-.2,0,0);pose.look = Vector3(.55*(1.0-out),0,0)
			if t>4.15: _finish(1.6)
			return pose
		"sky":
			var u := clampf(t/2.0,0.0,1.0)
			_sky(u)
			if u>=1.0:
				titan.visual.rotation = Vector3.ZERO;_trail.emitting = false;_smoke.emitting = false
				fx.explosion(titan.home+Vector3.UP*.5,2.2);_land(1.9);_finish(0.0)
			return VISUAL.kneel()
	# The guardian: a cold machine under dust, then its lights come on one by one.
	titan._heat = clampf((t-1.0)*.8,0.0,1.0)
	if t>1.0 and _tick>.35: _tick = 0.0;fx.dust(titan.head_at(),.9*size);titan._crumble(titan.head_at(),1,.16);titan.director.shake(.25);_sound(CONTACT.pick("boss_clang"),-2.0,titan.head_at())
	if t>2.6: _finish(1.6)
	var still := VISUAL.stand();still.look = Vector3(.45*(1.0-clampf((t-1.0)*.8,0.0,1.0)),0,0)
	if t>1.0: still.hip.x += .05*sin(t*31.0)
	return still

func _finish(from: float) -> void:
	done = true;t = 0.0
	titan.global_position = titan.home;titan.visual.visible = true
	titan._t = from;titan._done = 0

## Dust, a ring and a push for whoever ignored the circle.
func _land(big: float) -> void:
	var fx: Node = titan.director.effects;var at: Vector3 = titan.home
	fx.dust(at+Vector3.UP*.3,3.0*big);fx.ring(at+Vector3.UP*.2,1.0,8.0*titan.size,.6,Color(.85,.72,.52,.8))
	titan._crumble(at+Vector3.UP*.4,6,.26);titan.director.shake(1.0);titan._smash_cover(at,4.5*titan.size)
	_sound(CONTACT.pick("explosion"),3.0,at)
	var away: Vector3 = titan.player.global_position-at
	if away.length()<5.0*titan.size: titan._hit_player(14.0,away.normalized()*8.0+Vector3.UP*4.0)

# -------------------------------------------------------------------- sea
## The nearest point where the water would cover its waist.
func _offshore() -> Vector3:
	var best := Vector3.INF;var near := INF
	var surfaces: Node = titan.director.effects.surfaces
	for index in 16:
		var way := Vector3(cos(index*TAU/16.0),0,sin(index*TAU/16.0))
		for far in range(10,46,3):
			if far>=near: break
			var at: Vector3 = titan.home+way*far
			var sea: float = surfaces.height(at)
			var bed: float = titan._ground(at)
			if bed==-INF or bed<sea-2.6*titan.size: near = far;best = Vector3(at.x,maxf(bed,sea-4.4*titan.size),at.z);break
	return best

func _wade(delta: float) -> Dictionary:
	var pose := VISUAL.stand()
	var seconds := 4.8
	var u := clampf(t/seconds,0.0,1.0)
	var at := _start.lerp(titan.home,u)
	var surfaces: Node = titan.director.effects.surfaces
	var sea: float = surfaces.height(at);var bed: float = titan._ground(at)
	# Only the horns show at first; the rest rises as it walks.
	var floor_at: float = maxf(bed,sea-4.4*titan.size)-3.4*titan.size*(1.0-smoothstep(0.0,.5,u))
	at.y = lerpf(titan.global_position.y,floor_at,1.0-exp(-6.0*delta))
	titan.global_position = at
	titan._face(titan.home+(titan.home-_start).normalized()*4.0 if u<.85 else titan.player.global_position,3.0,delta)
	titan._step(pose,maxf(1.2,_start.distance_to(titan.home)/seconds),delta)
	if _tick>.42 and at.y<sea-.3:
		_tick = 0.0
		surfaces.splash(Vector3(at.x,sea,at.z)+Vector3(randf_range(-1,1),0,randf_range(-1,1))*titan.size,Vector3.DOWN*8.0,.9*titan.size,true,3.5)
	titan._smash_cover(at,1.4*titan.size)
	if u>=1.0: _finish(2.4)
	return pose

# -------------------------------------------------------------------- sky
func _sky(u: float) -> void:
	var from := global_basis*Vector3(26,66,34)
	titan.global_position = titan.home+from*(1.0-u)
	titan.visual.rotation = Vector3(-1.0,.6,.3)*TAU*(1.0-u)
	for plume in [_trail,_smoke]:
		if plume!=null: plume.global_position = titan.global_position+Vector3.UP*3.0*titan.size

## Two soft layers: fire that burns out behind it, and the smoke that stays.
func _make_trail() -> void:
	_trail = _plume(80,.75,2.6,[Color(1.0,.84,.50,.55),Color(1.0,.44,.10,.45),Color(.8,.13,.03,0.0)])
	_smoke = _plume(70,2.4,3.0,[Color(.62,.55,.50,0.0),Color(.55,.51,.50,.42),Color(.66,.65,.67,0.0)])
	(_trail.mesh.surface_get_material(0) as Material).render_priority = 1      # fire in front of its own smoke

func _plume(count: int, life: float, wide: float, tints: Array) -> CPUParticles3D:
	var made := CPUParticles3D.new();made.local_coords = false;made.amount = count;made.lifetime = life
	var soft := GradientTexture2D.new();soft.width = 64;soft.height = 64;soft.fill = GradientTexture2D.FILL_RADIAL;soft.fill_from = Vector2(.5,.5);soft.fill_to = Vector2(1.0,.5)
	soft.gradient = Gradient.new();soft.gradient.set_color(0,Color.WHITE);soft.gradient.set_color(1,Color(1,1,1,0))
	var skin := StandardMaterial3D.new();skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skin.vertex_color_use_as_albedo = true;skin.albedo_texture = soft;skin.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var card := QuadMesh.new();card.size = Vector2.ONE*wide*2.0*titan.size;card.material = skin;made.mesh = card
	made.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE;made.emission_sphere_radius = 1.2*titan.size
	made.gravity = Vector3.UP*1.2;made.initial_velocity_max = 1.4;made.scale_amount_min = .7;made.scale_amount_max = 1.25
	var ramp := Gradient.new();ramp.set_color(0,tints[0]);ramp.set_color(1,tints[2]);ramp.add_point(.3,tints[1]);made.color_ramp = ramp
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(made);return made

# -------------------------------------------------------- plane and box
func _plane_x(at: float) -> float: return (at-RELEASE)*PLANE_SPEED-20.0

static func _skin(tint: Color, metal: float) -> StandardMaterial3D:
	var key := str(tint)
	if not _skins.has(key):
		var made := StandardMaterial3D.new()
		made.albedo_color = tint;made.metallic = metal;made.roughness = .55
		made.albedo_texture = preload("res://textures/salvage/rust_diff.jpg")
		made.uv1_triplanar = true;made.uv1_scale = Vector3.ONE*.22
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		_skins[key] = made
	return _skins[key]

## Clean grey paint over riveted plates for the plane.
static func _painted() -> StandardMaterial3D:
	var made := _skin(Color(.36,.39,.44),.35)
	made.albedo_texture = null;made.roughness = .42
	made.normal_enabled = true;made.normal_texture = preload("res://textures/salvage/rust_nor_gl.jpg");made.normal_scale = .5
	return made

static func _lamp(tint: Color) -> StandardMaterial3D:
	var made := StandardMaterial3D.new();made.albedo_color = Color.BLACK;made.emission_enabled = true;made.emission = tint;made.emission_energy_multiplier = 4.0
	return made

## A tube through rings of [centre, half width, half height].
static func _loft(tool: SurfaceTool, rings: Array, sides: int = 18) -> void:
	for ring in rings.size()-1:
		for side in sides:
			var quad: Array[Vector3] = []
			for corner in [[ring,side],[ring+1,side],[ring+1,side+1],[ring,side+1]]:
				var shape: Array = rings[corner[0]];var angle := float(corner[1]%sides)*TAU/sides
				quad.append((shape[0] as Vector3)+Vector3(cos(angle)*float(shape[1]),sin(angle)*float(shape[2]),0))
			for index in [0,2,1,0,3,2]: tool.add_vertex(quad[index])

## A wing: sections of [leading edge, chord, thickness], along any direction.
static func _wing(tool: SurfaceTool, sections: Array, up: Vector3) -> void:
	for index in sections.size()-1:
		var rim: Array = []
		for section in [sections[index],sections[index+1]]:
			var lead: Vector3 = section[0];var chord: float = section[1];var thick: float = section[2]
			rim.append([lead,lead+Vector3(0,0,chord*.3)+up*thick,lead+Vector3(0,0,chord),lead+Vector3(0,0,chord*.3)-up*thick])
		for edge in 4:
			var quad: Array[Vector3] = [rim[0][edge],rim[1][edge],rim[1][(edge+1)%4],rim[0][(edge+1)%4]]
			for corner in [0,1,2,0,2,3]: tool.add_vertex(quad[corner])
	var tip: Array = sections[-1];var end: Vector3 = tip[0]
	for corner in [end,end+Vector3(0,0,float(tip[1])*.3)+up*float(tip[2]),end+Vector3(0,0,tip[1]),end,end+Vector3(0,0,tip[1]),end+Vector3(0,0,float(tip[1])*.3)-up*float(tip[2])]: tool.add_vertex(corner)

## AEON's freighter: high wing, four engines, tall tail. Nose toward -Z.
static func plane_mesh() -> ArrayMesh:
	if _plane_mesh!=null: return _plane_mesh
	var tool := SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(tool,[[Vector3(0,-.5,-17),.05,.05],[Vector3(0,-.4,-16.2),1.1,.9],[Vector3(0,-.1,-14),2.3,2.0],[Vector3(0,.1,-11),2.9,2.8],[Vector3(0,.1,6),2.9,2.8],[Vector3(0,.9,11),2.2,1.9],[Vector3(0,1.7,16),1.0,.9],[Vector3(0,2.0,18),.1,.2]])
	for side in [-1.0,1.0]:
		_wing(tool,[[Vector3(side*2.0,2.5,-6.5),6.4,.55],[Vector3(side*9.0,2.2,-3.8),4.6,.38],[Vector3(side*20.0,1.6,.6),2.0,.14]],Vector3.UP)
		_wing(tool,[[Vector3(side*.1,8.2,14.6),3.2,.20],[Vector3(side*6.4,8.0,16.8),1.6,.09]],Vector3.UP)
		for reach in [7.0,12.5]:
			var z: float = -8.4+reach*.40;var y: float = 1.0-reach*.03
			_loft(tool,[[Vector3(side*reach,y,z+.5),.75,.75],[Vector3(side*reach,y,z),1.02,1.02],[Vector3(side*reach,y,z+1.6),1.08,1.08],[Vector3(side*reach,y,z+3.6),.72,.72],[Vector3(side*reach,y,z+4.6),.35,.35]],14)
			_wing(tool,[[Vector3(side*reach,y+.8,z+1.0),2.6,.12],[Vector3(side*reach,y+1.7,z+1.8),2.4,.12]],Vector3.RIGHT)
	_wing(tool,[[Vector3(0,2.2,10.0),6.8,.35],[Vector3(0,8.4,14.4),3.8,.18]],Vector3.RIGHT)
	for side in [-1.0,1.0]: _loft(tool,[[Vector3(side*2.6,-2.0,-3.5),.05,.05],[Vector3(side*2.7,-2.0,-2),.8,.75],[Vector3(side*2.7,-2.0,3),.8,.75],[Vector3(side*2.6,-1.9,5),.05,.05]],10)
	tool.generate_normals();_plane_mesh = tool.commit();return _plane_mesh

func _make_plane() -> void:
	_plane = Node3D.new();_plane.name = "CargoPlane";add_child(_plane)
	_plane.position = Vector3(_plane_x(0.0),PLANE_HEIGHT,0);_plane.rotation.y = -PI*.5       # its nose along +X
	var hull := MeshInstance3D.new();hull.mesh = plane_mesh();hull.material_override = _painted();_plane.add_child(hull)
	var bulb := SphereMesh.new();bulb.radius = .28;bulb.height = .56;bulb.radial_segments = 8;bulb.rings = 4
	for lamp in [[Vector3(-20,1.6,1.4),Color(1,.08,.04)],[Vector3(20,1.6,1.4),Color(.1,1,.25)],[Vector3(0,-2.8,-4),Color(1,.12,.05)],[Vector3(0,8.8,16),Color(1,.12,.05)]]:
		var light := MeshInstance3D.new();light.mesh = bulb;light.material_override = _lamp(lamp[1]);light.position = lamp[0];_plane.add_child(light)
	var eye := MeshInstance3D.new();var band := BoxMesh.new();band.size = Vector3(3.0,.35,.5);eye.mesh = band;eye.material_override = _lamp(Color(1,.10,.04));eye.position = Vector3(0,.75,-14.55);_plane.add_child(eye)
	focus = _plane
	_sound(CONTACT.pick("thruster"),8.0,titan.home+Vector3.UP*18.0)

## A box of ribbed steel walls, hinged at the floor.
func _make_crate() -> void:
	var s: float = titan.size
	var wide := 7.4*s;var tall := 5.6*s;var deep: float = 9.4*s
	_crate = Node3D.new();_crate.name = "TitanCrate";add_child(_crate)
	var steel := _skin(Color(.50,.44,.36),.45);var rib := _skin(Color(.30,.30,.32),.6);var paint := _skin(Color(1.0,.62,.10),.1)
	for side in 4:
		var span := wide if side%2==0 else deep
		var hinge := Node3D.new();hinge.rotation.y = side*PI*.5
		hinge.position = Basis(Vector3.UP,side*PI*.5)*Vector3(0,0,(deep if side%2==0 else wide)*.5)+Vector3(0,0,.4*s)
		_crate.add_child(hinge);_sides.append(hinge)
		_box(hinge,Vector3(span,tall,.14),Vector3(0,tall*.5,0),steel)
		for index in 5: _box(hinge,Vector3(.24,tall,.22),Vector3(lerpf(-.5,.5,index/4.0)*(span-.24),tall*.5,.12),rib)
		for height in [.12,.94]: _box(hinge,Vector3(span,.30,.26),Vector3(0,tall*height,.12),rib)
		_box(hinge,Vector3(span*.92,.42,.05),Vector3(0,tall*.55,.24),paint)
	_box(_crate,Vector3(wide,.16,deep),Vector3(0,.04,.4*s),rib)
	_roof = Node3D.new();_crate.add_child(_roof);_roof.position = Vector3(0,tall,.4*s)
	_box(_roof,Vector3(wide+.2,.18,deep+.2),Vector3.ZERO,steel)
	for index in 4: _box(_roof,Vector3(wide,.24,.26),Vector3(0,.16,lerpf(-.42,.42,index/3.0)*deep),rib)

static func _box(parent: Node3D, room: Vector3, at: Vector3, skin: Material) -> void:
	var node := MeshInstance3D.new();var cube := BoxMesh.new();cube.size = room;node.mesh = cube;node.material_override = skin;node.position = at;parent.add_child(node)

func _open_crate() -> void:
	var size: float = titan.size
	for index in 4:
		# Each wall falls outward and lies on the slope it lands on.
		var hinge := _sides[index]
		var tip := hinge.to_global(Vector3(0,0,5.2*size));var y: float = titan._ground(tip)
		var slope := atan2(titan.home.y-y,5.2*size) if y>-INF else 0.0
		var drop := create_tween();drop.tween_interval(index*.07)
		drop.tween_property(hinge,"rotation:x",PI*.5+clampf(slope,-.35,.5),.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		drop.tween_callback(func() -> void:
			titan.director.effects.dust(tip,1.8);titan.director.shake(.4);_sound(CONTACT.pick("metal"),2.0,tip))
	var fly := create_tween().set_parallel()
	fly.tween_property(_roof,"position",_roof.position+Vector3(9.5,3.0,5.0)*size,.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fly.tween_property(_roof,"rotation",Vector3(1.3,.5,-2.4),1.2)
	fly.chain().tween_property(_roof,"position",_roof.position+Vector3(13.0,-9.5,7.0)*size,.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fly.chain().tween_callback(_roof.hide)

func _process(delta: float) -> void:
	if is_instance_valid(_plane):
		# The plane keeps flying whatever happens below.
		_plane.position.x += PLANE_SPEED*delta
		if _plane.position.x>260.0: _plane.queue_free()
	if not done: return
	t += delta
	if is_instance_valid(_crate) and t>11.0: _crate.position.y -= delta*.25
	if t>14.0 and not is_instance_valid(_plane): queue_free()
