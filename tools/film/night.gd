extends SceneTree
## The last night, filmed in its own small world: AEON's hall, the city, the street
## market, the breaking ice, a mother and child, the lamp, the wall of sea.
## godot --fixed-fps 24 --script tools/film/night.gd -- <out> <folder of people GLBs> [shot …] [still]
## People: Microsoft Rocketbox (MIT), converted by tools/film/people.py.
const FPS := 24
var out := "";var folk := "";var wanted: Array = [];var still := false
var world: Node3D;var cam: Camera3D;var env: Environment;var moon: DirectionalLight3D
var facade: ShaderMaterial;var wave_mat: ShaderMaterial;var wave: MeshInstance3D
var cast: Dictionary = {};var actors: Array = [];var rain: ColorRect;var rain_mat: ShaderMaterial
var dome: MeshInstance3D;var fine: ImageTexture;var lens: CameraAttributesPractical;var soft: ImageTexture;var set_root: Node3D

func _initialize() -> void:
	var a := OS.get_cmdline_user_args();out = a[0];folk = a[1];still = "still" in a
	for s in a.slice(2): if s!="still": wanted.append(s)
	call_deferred("start")

func start() -> void:
	root.size = Vector2i(960,540);root.msaa_3d = Viewport.MSAA_2X;Engine.max_fps = 0
	RenderingServer.directional_shadow_atlas_set_size(2048,false);root.positional_shadow_atlas_size = 2048
	world = Node3D.new();root.add_child(world)
	cam = Camera3D.new();cam.near = .06;cam.far = 5000;world.add_child(cam);cam.make_current()
	lens = CameraAttributesPractical.new();cam.attributes = lens
	var we := WorldEnvironment.new();env = Environment.new();we.environment = env;world.add_child(we)
	env.background_mode = Environment.BG_COLOR;env.background_color = Color(.02,.03,.04)
	# The sky is a painted dome, not an Environment sky: that one would rebuild its reflections every frame.
	dome = MeshInstance3D.new();var ball := SphereMesh.new();ball.radius = 4600;ball.height = 9200;ball.radial_segments = 48;ball.rings = 24;dome.mesh = ball;fine = lattice();var sm := ShaderMaterial.new();sm.shader = Shader.new();sm.shader.code = SKY;sm.set_shader_parameter("soft",fine);dome.material_override = sm;dome.custom_aabb = AABB(Vector3.ONE*-5000,Vector3.ONE*10000);world.add_child(dome)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color = Color(.30,.42,.58);env.ambient_light_energy = .34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC;env.tonemap_white = 5.0;env.tonemap_exposure = 1.1
	env.glow_enabled = true;env.glow_intensity = .75;env.glow_bloom = .06;env.glow_hdr_threshold = .95;env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true;env.fog_light_color = Color(.085,.115,.155);env.fog_density = .0016;env.fog_sky_affect = .0
	env.adjustment_enabled = true;env.adjustment_contrast = 1.06;env.adjustment_saturation = 1.05
	moon = DirectionalLight3D.new();moon.light_color = Color(.55,.70,.95);moon.light_energy = .5;moon.rotation = Vector3(-.75,2.7,0);world.add_child(moon)
	var layer := CanvasLayer.new();root.add_child(layer);rain = ColorRect.new();rain.set_anchors_preset(Control.PRESET_FULL_RECT);layer.add_child(rain)
	rain_mat = ShaderMaterial.new();rain_mat.shader = Shader.new();rain_mat.shader.code = RAIN;rain.material = rain_mat;rain.hide()
	soft = cloud();await shots();print("FILM DONE");OS.kill(OS.get_process_id())

const SKY := """shader_type spatial;render_mode unshaded,cull_front,fog_disabled,shadows_disabled;varying vec3 way;
uniform float flash=0.0;uniform float clock=0.0;uniform vec3 low=vec3(.075,.085,.105);
float h(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
uniform sampler2D soft:repeat_enable,filter_linear_mipmap;float n(vec2 q){return texture(soft,q/32.0).r;}
float fb(vec2 p){float s=0.0;float a=.5;for(int i=0;i<5;i++){s+=a*n(p);p=p*2.03+17.0;a*=.5;}return s;}
void vertex(){way=VERTEX;}
void fragment(){vec3 d=normalize(way);float y=max(d.y,.02);vec2 p=d.xz/(y+.12)*1.1+vec2(clock*.02,0);
float c=fb(p+fb(p*1.7)*.8);float dark=smoothstep(.25,.75,c);
vec3 k=mix(vec3(.030,.040,.056),vec3(.095,.115,.145),dark);
k=mix(low,k,smoothstep(0.0,.42,d.y));k+=vec3(.55,.68,.95)*flash*smoothstep(.3,.8,c)*.8;ALBEDO=k;}"""
const RAIN := """shader_type canvas_item;render_mode blend_add;uniform float clock=0.0;uniform float amount=1.0;
float h(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
void fragment(){float s=0.0;for(int i=0;i<4;i++){float k=float(i);vec2 g=vec2(70.0-k*14.0,3.2-k*.5);vec2 p=UV*vec2(1.78,1.0);p.x+=p.y*.10;p*=g;p.y-=clock*(9.0+k*2.0);
float col=floor(p.x);p.y+=h(vec2(col,k))*9.0;float r=h(vec2(col,floor(p.y)+k*7.0));float f=fract(p.y);
s+=step(.72,r)*smoothstep(.09+.02*k,.0,abs(fract(p.x)-.5))*smoothstep(0.0,.5,f)*smoothstep(1.0,.75,f)*(.10+.045*k);}
COLOR=vec4(vec3(.62,.74,.88)*s*amount,1.0);}"""

# ---------------------------------------------------------------- pieces
func mat(c: Color,rough := .8,metal := .0,glow := Color.BLACK,power := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new();m.albedo_color = c;m.roughness = rough;m.metallic = metal
	if glow!=Color.BLACK: m.emission_enabled = true;m.emission = glow;m.emission_energy_multiplier = power
	return m
func block(size: Vector3,at: Vector3,m: Material,parent: Node3D) -> MeshInstance3D:
	var o := MeshInstance3D.new();var b := BoxMesh.new();b.size = size;o.mesh = b;o.material_override = m;parent.add_child(o);o.position = at;return o
func pipe(a: Vector3,b: Vector3,r: float,m: Material,parent: Node3D) -> void:
	var o := MeshInstance3D.new();var c := CylinderMesh.new();c.top_radius = r;c.bottom_radius = r;c.height = a.distance_to(b);c.radial_segments = 6;c.rings = 0;o.mesh = c;o.material_override = m;parent.add_child(o)
	o.position = (a+b)*.5;var d := (b-a).normalized();if absf(d.y)<.999: o.basis = Basis(Quaternion(Vector3.UP,d))
func lamp(at: Vector3,c: Color,energy: float,reach: float,parent: Node3D,shade := false) -> OmniLight3D:
	var l := OmniLight3D.new();l.light_color = c;l.light_energy = energy;l.omni_range = reach;l.omni_attenuation = 1.3;l.shadow_enabled = shade;parent.add_child(l);l.position = at;return l
func many(list: Array,m: Material,parent: Node3D,mesh: Mesh = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new();mm.transform_format = MultiMesh.TRANSFORM_3D;mm.use_custom_data = true
	if mesh==null: mesh = BoxMesh.new()
	mm.mesh = mesh;mm.instance_count = list.size()
	for i in list.size(): mm.set_instance_transform(i,list[i][0]);mm.set_instance_custom_data(i,list[i][1] if list[i].size()>1 else Color.WHITE)
	var o := MultiMeshInstance3D.new();o.multimesh = mm;o.material_override = m;parent.add_child(o);return o
func lattice() -> ImageTexture:
	var g: Array = [];for i in 1024: g.append(randf())
	var img := Image.create(256,256,false,Image.FORMAT_RGB8)
	for y in 256: for x in 256:
		var a := x/8;var b := y/8;var f := smoothstep(0.0,1.0,(x%8)/8.0);var k := smoothstep(0.0,1.0,(y%8)/8.0);var a2 := (a+1)%32;var b2 := (b+1)%32
		var v: float = lerpf(lerpf(g[a+b*32],g[a2+b*32],f),lerpf(g[a+b2*32],g[a2+b2*32],f),k);img.set_pixel(x,y,Color(v,v,v))
	img.generate_mipmaps();return ImageTexture.create_from_image(img)
func cloud() -> ImageTexture:
	var img := Image.create(128,128,false,Image.FORMAT_RGBA8);var n := FastNoiseLite.new();n.frequency = .035;n.fractal_octaves = 5
	for y in 128: for x in 128:
		var r := Vector2(x-64,y-64).length()/64.0;var v := clampf((1.0-r)*1.6+n.get_noise_2d(x,y)*1.0-.25,0,1);var l := clampf(.78+n.get_noise_2d(x+500,y)*.5+(64-y)/64.0*.15,0,1)
		img.set_pixel(x,y,Color(l,l,l,v))
	img.generate_mipmaps();return ImageTexture.create_from_image(img)
func puff(at: Vector3,box: Vector3,size: float,amount: int,c: Color,go: Vector3,life := 3.0,parent: Node3D = null,lit := false,seedling := 1) -> CPUParticles3D:
	var p := CPUParticles3D.new();p.amount = amount;p.lifetime = life;p.preprocess = life;p.use_fixed_seed = true;p.seed = seedling;p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX;p.emission_box_extents = box
	p.direction = go.normalized();p.spread = 28;p.initial_velocity_min = go.length()*.5;p.initial_velocity_max = go.length()*1.3;p.gravity = Vector3(0,-go.length()*.18,0)
	p.scale_amount_min = size*.5;p.scale_amount_max = size*1.4;p.angle_max = 360;p.angular_velocity_max = 25
	var q := QuadMesh.new();var m := StandardMaterial3D.new();m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES;m.billboard_keep_scale = true;m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED;m.albedo_texture = soft;q.material = m;p.mesh = q;p.color = c
	var g := Gradient.new();g.set_color(0,Color(1,1,1,0));g.add_point(.15,Color(1,1,1,1));g.set_color(g.get_point_count()-1,Color(1,1,1,0));p.color_ramp = g
	(parent if parent else set_root).add_child(p);p.position = at;p.custom_aabb = AABB(-Vector3.ONE*3000,Vector3.ONE*6000);return p

# ---------------------------------------------------------------- people
## A Rocketbox body playing `move`, held on its spot (root motion taken out).
func person(who: String,move: String,at: Vector3,yaw: float,parent: Node3D,offset := 0.0,speed := 1.0,tint := Color.WHITE) -> Node3D:
	if not cast.has(who):
		var doc := GLTFDocument.new();var st := GLTFState.new()
		if doc.append_from_file("%s/%s.glb"%[folk,who],st)!=OK: push_error(who);return Node3D.new()
		cast[who] = doc.generate_scene(st);settle(cast[who],"f" if who.begins_with("Female") else "m")
	var holder := Node3D.new();parent.add_child(holder);var body: Node3D = cast[who].duplicate();holder.add_child(body)
	holder.position = at;holder.rotation.y = yaw
	var anim: AnimationPlayer = body.find_children("*","AnimationPlayer",true,false)[0];var bones: Skeleton3D = body.find_children("*","Skeleton3D",true,false)[0]
	var key := "";for k in anim.get_animation_list(): if k==move or k.begins_with(move): key = k
	anim.play(key);anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for m: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON;m.custom_aabb = AABB(Vector3.ONE*-300,Vector3.ONE*600)
		for i in m.mesh.get_surface_count():
			var s: BaseMaterial3D = m.mesh.surface_get_material(i).duplicate()
			if s.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED: s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS;s.cull_mode = BaseMaterial3D.CULL_DISABLED
			elif tint!=Color.WHITE and "body" in s.resource_name.to_lower(): s.albedo_color = tint
			m.set_surface_override_material(i,s)
	var a := {"node":holder,"body":body,"anim":anim,"bones":bones,"len":anim.get_animation(key).length,"at":offset,"speed":speed,"hip":maxi(0,bone(bones,"Bip01 Pelvis"))}
	actors.append(a);holder.set_meta("actor",a);return holder
## The motions were made on another rest pose. rest.json (people_rest.py) holds it, so
## every key is turned back to the absolute pose; limb lengths stay the actor's own.
var rests: Dictionary = {}
func settle(body: Node3D,sex: String) -> void:
	if rests.is_empty(): rests = JSON.parse_string(FileAccess.get_file_as_string(folk+"/rest.json"))
	var anim: AnimationPlayer = body.find_children("*","AnimationPlayer",true,false)[0];var sk: Skeleton3D = body.find_children("*","Skeleton3D",true,false)[0]
	for key in anim.get_animation_list():
		var a := anim.get_animation(key);var old: Dictionary = {}
		for m in rests: if m.begins_with(sex) and key.begins_with(m.substr(2)): old = rests[m]
		if old.is_empty(): continue
		for t in range(a.get_track_count()-1,-1,-1):
			var name := a.track_get_path(t).get_concatenated_subnames();var b := sk.find_bone(name);if b<0: continue
			if a.track_get_type(t)!=Animation.TYPE_ROTATION_3D: a.remove_track(t);continue
			if not old.has(name): continue
			var q := Quaternion(old[name][0],old[name][1],old[name][2],old[name][3]);if sk.get_bone_parent(b)<0: q = Quaternion(Vector3.RIGHT,-PI/2)*q
			var fix := q*sk.get_bone_rest(b).basis.get_rotation_quaternion().inverse()
			for k in a.track_get_key_count(t): a.track_set_key_value(t,k,(fix*(a.track_get_key_value(t,k) as Quaternion)).normalized())
func act(s: float) -> void:
	for a in actors:
		if not is_instance_valid(a.node): continue
		a.anim.seek(fmod(a.at+s*a.speed,a.len),true);a.anim.advance(0)
		var sk: Skeleton3D = a.bones;var p: Vector3 = (a.node.global_transform.affine_inverse()*sk.global_transform)*sk.get_bone_global_pose(a.hip).origin
		a.body.position -= Vector3(p.x,0,p.z)
		if a.has("pose"): a.pose.call(sk,s)
func bone(sk: Skeleton3D,name: String) -> int:
	var i := sk.find_bone(name);if i<0: i = sk.find_bone(name.replace(" ","_"))
	return i
## Turns a bone about a world axis, on top of the motion.
func twist(sk: Skeleton3D,name: String,axis: Vector3,angle: float) -> void:
	var i := bone(sk,name);if i<0: return
	var g := sk.global_transform*sk.get_bone_global_pose(i);var b := Basis(axis.normalized(),angle)*g.basis.orthonormalized()
	var w := Transform3D(b.scaled(g.basis.get_scale()),g.origin);sk.set_bone_global_pose(i,sk.global_transform.affine_inverse()*w)

func clear_set() -> void:
	actors.clear();dome.show()
	if is_instance_valid(set_root): set_root.free()
	set_root = Node3D.new();world.add_child(set_root)

func film(name: String,seconds: float,step: Callable) -> void:
	var frames := int(round(seconds*FPS));DirAccess.make_dir_recursive_absolute(out+"/"+name);var sm: ShaderMaterial = dome.material_override;var t0 := Time.get_ticks_msec()
	for i in frames:
		var keep: bool = not still or i in [int(frames*.12),frames/2,int(frames*.9)]
		if still and not keep and i%4!=0: continue
		var s := float(i)/FPS;act(s);step.call(float(i)/maxf(frames-1,1),s);dome.position = cam.position;sm.set_shader_parameter("clock",s);rain_mat.set_shader_parameter("clock",s)
		if facade: facade.set_shader_parameter("clock",s)
		await process_frame
		if not keep: continue
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s/%04d.jpg"%[out,name,i],.95)
	print("SHOT ",name," ",frames," ms/frame ",(Time.get_ticks_msec()-t0)/maxi(1,frames if not still else 3))
func wants(n: String) -> bool: return wanted.is_empty() or n in wanted
func glide(t: float) -> float: return smoothstep(0.0,1.0,t)
func aim(from: Vector3,to: Vector3,fov := 40.0) -> void: cam.fov = fov;cam.global_position = from;cam.look_at(to,Vector3.UP)
func shake(p: float,s: float) -> void: cam.rotation += Vector3(sin(s*37.0)+sin(s*61.0+1.0),sin(s*43.0+2.0)+sin(s*71.0),sin(s*29.0)*.6)*p
func focus(near: float,far: float,amount := .08) -> void:
	lens.dof_blur_far_enabled = far>0;lens.dof_blur_far_distance = maxf(far,.1);lens.dof_blur_far_transition = maxf(far*.8,1.0);lens.dof_blur_near_enabled = near>0;lens.dof_blur_near_distance = maxf(near,.05);lens.dof_blur_near_transition = maxf(near*.7,.2);lens.dof_blur_amount = amount
func bolt(s: float,when: float) -> float: var k := s-when;return 0.0 if k<0 else exp(-k*9.0)+.7*exp(-absf(k-.16)*22.0)
func storm(f: float) -> void:
	(dome.material_override as ShaderMaterial).set_shader_parameter("flash",f);moon.light_energy = .5+f*2.2
	if wave_mat: wave_mat.set_shader_parameter("flash",f)

# ---------------------------------------------------------------- the city
func street(length := 620.0,far_rows := 7,behind := false) -> void:
	seed(11);facade = ShaderMaterial.new();facade.shader = load("res://tools/film/night_city.gdshader")
	var boxes: Array = [];var trim: Array = [];var rails: Array = [];var signs: Array = [];var ac: Array = []
	for side in [-1.0,1.0]:
		var z := 60.0 if behind else 16.0
		while z>-length:
			var w := randf_range(13,23);var h := randf_range(17,34)+(randf_range(8,34) if randf()<.3 else 0.0);var d := 16.0;var id := Color(randf(),randf(),randf())
			var face: float = side*(11.0+randf()*.5);var mid := Vector3(face+side*d*.5,h*.5,z-w*.5)
			for up in [1.0,-1.0]: boxes.append([Transform3D(Basis.from_scale(Vector3(d,h,w)),Vector3(mid.x,mid.y*up,mid.z)),id])
			trim.append([Transform3D(Basis.from_scale(Vector3(.5,.7,w+.1)),Vector3(face-side*.1,h,mid.z))]);trim.append([Transform3D(Basis.from_scale(Vector3(.45,.35,w)),Vector3(face-side*.12,4.05,mid.z))])
			trim.append([Transform3D(Basis.from_scale(Vector3(4,3,4)),Vector3(face+side*7,h+1.5,mid.z+randf_range(-3,3)))])
			if z>-190:
				var cols := int(w/4.0);var bal := randf()<.65
				for fl in range(0,int((h-6)/3.2)):
					for c in cols:
						var bz := z-2.0-c*4.0;var by := 7.35+fl*3.2
						if bal and (c%2==0):
							trim.append([Transform3D(Basis.from_scale(Vector3(1.2,.14,2.7)),Vector3(face-side*.6,by,bz))])
							for k in 9: rails.append([Transform3D(Basis.from_scale(Vector3(.03,.95,.03)),Vector3(face-side*1.17,by+.5,bz-1.3+k*.325))])
							rails.append([Transform3D(Basis.from_scale(Vector3(.05,.05,2.7)),Vector3(face-side*1.17,by+1.0,bz))])
						elif randf()<.22: ac.append([Transform3D(Basis.from_scale(Vector3(.45,.6,.9)),Vector3(face-side*.25,by+.3,bz))])
				if randf()<.8:
					var c: Color = [Color(1,.30,.12),Color(.15,.75,1),Color(1,.75,.30),Color(1,.12,.30),Color(.35,1,.65)][randi()%5];var sh := randf_range(3.5,7.0);var sy := randf_range(6.5,10)
					for up in [1.0,-1.0]: signs.append([Transform3D(Basis.from_scale(Vector3(1.25,sh,.22)),Vector3(face-side*1.0,(sy+sh*.5)*up,z-randf_range(2,w-2))),Color(c.r,c.g,c.b,randf())])
			z -= w+(4.5 if randf()<.16 else .0)
		# Blocks and towers behind the street.
		for row in range(1,far_rows+1):
			z = 30.0
			while z>-length:
				var w := randf_range(18,30);var h := randf_range(26,58)+pow(randf(),3.0)*130.0;var x: float = side*(11.0+row*34.0+randf()*6);var id := Color(randf(),randf(),randf());var up2 := h
				boxes.append([Transform3D(Basis.from_scale(Vector3(24,h,w)),Vector3(x,h*.5,z-w*.5)),id])
				if h>70: boxes.append([Transform3D(Basis.from_scale(Vector3(16,h*.25,w*.65)),Vector3(x,h*1.12,z-w*.5)),id]);trim.append([Transform3D(Basis.from_scale(Vector3(.5,18,.5)),Vector3(x,h*1.25+9,z-w*.5))])
				z -= w+randf_range(4,12)
	var all := many(boxes,facade,set_root);all.custom_aabb = AABB(Vector3(-900,-200,-2000),Vector3(1800,700,2400))
	many(trim,mat(Color(.16,.155,.15),.8),set_root);many(rails,mat(Color(.05,.05,.055),.5,.6),set_root);many(ac,mat(Color(.42,.42,.40),.6),set_root)
	var sg := ShaderMaterial.new();sg.shader = Shader.new();sg.shader.code = SIGN;many(signs,sg,set_root)
	var ground := MeshInstance3D.new();var pl := PlaneMesh.new();pl.size = Vector2(22.4,length+100);ground.mesh = pl;var gm := ShaderMaterial.new();gm.shader = load("res://tools/film/wet_street.gdshader");ground.material_override = gm;set_root.add_child(ground);ground.position = Vector3(0,0,-length*.5+50)
	block(Vector3(2400,1,length+200),Vector3(1211,-.7,-length*.5+60),mat(Color(.03,.032,.036)),set_root);block(Vector3(2400,1,length+200),Vector3(-1211,-.7,-length*.5+60),mat(Color(.03,.032,.036)),set_root)
	# Lamps, wires, traffic lights, parked cars.
	var iron := mat(Color(.06,.065,.07),.45,.6);var bulb := mat(Color.BLACK,.5,0,Color(1.0,.72,.42),7.0);var wire := mat(Color(.01,.01,.012),.9)
	for i in 14:
		for side in [-1.0,1.0]:
			var z := -4.0-i*22.0-(9.0 if side>0 else 0.0);pipe(Vector3(side*7.6,0,z),Vector3(side*7.6,6.4,z),.07,iron,set_root);pipe(Vector3(side*7.6,6.4,z),Vector3(side*5.9,6.7,z),.05,iron,set_root)
			block(Vector3(.7,.12,.26),Vector3(side*5.8,6.66,z),bulb,set_root).add_to_group("bulb");pass
			if i<5: lamp(Vector3(side*5.6,6.2,z),Color(1.0,.70,.42),5.0,15,set_root)
	for i in 9:
		var z := -7.0-i*13.0;var y := 8.0+fmod(i*2.7,4.0);var last := Vector3(-11,y,z);var end := Vector3(11,y+1.5,z-5+fmod(i*3.1,7.0))
		for k in range(1,9): var f := k/8.0;var p := Vector3(-11,y,z).lerp(end,f)-Vector3.UP*sin(f*PI)*1.3;pipe(last,p,.018,wire,set_root);last = p
	for z in [-30.0,-96.0]:
		for side in [-1.0,1.0]:
			pipe(Vector3(side*7.4,0,z),Vector3(side*7.4,5.6,z),.08,iron,set_root);pipe(Vector3(side*7.4,5.5,z),Vector3(side*3.2,5.6,z),.05,iron,set_root);block(Vector3(.36,1.05,.3),Vector3(side*3.2,5.2,z),iron,set_root)
			var red := mat(Color.BLACK,.5,0,Color(1,.05,.02),9)
			for up in [1.0]: block(Vector3(.2,.2,.05),Vector3(side*3.2,5.53*up,z+.17),red,set_root)
const SIGN := """shader_type spatial;render_mode unshaded;varying flat vec4 c;varying vec3 lo;varying vec3 nn;varying float wy;uniform float power=1.0;
float h(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
void vertex(){c=INSTANCE_CUSTOM;lo=VERTEX+.5;nn=NORMAL;wy=(MODEL_MATRIX*vec4(VERTEX,1.0)).y;}
void fragment(){vec3 l=lo;if(wy<0.0){l.x+=sin(wy*7.0+TIME*5.0)*.22+sin(wy*17.0-TIME*3.0)*.12;}vec2 cell=floor(l.xy*vec2(1.0,5.0));vec2 f=fract(l.xy*vec2(1.0,5.0));vec2 s=floor(f*vec2(7.0,8.0));
float ink=step(.45,h(s+cell*13.0+c.a*50.0))*step(1.0,s.x)*step(s.x,5.0)*step(1.0,s.y)*step(s.y,6.0);
float edge=step(.46,max(abs(l.x-.5),abs(l.y-.5)*1.0));float face=step(.5,abs(nn.z));
ALBEDO=c.rgb*(mix(.10,1.9,max(ink,edge*.8))*face+.35*(1.0-face))*power*(wy<0.0?.30:1.0);}"""

func car(at: Vector3,yaw: float,paint: Color,parent: Node3D,front := true) -> Node3D:
	var c := Node3D.new();parent.add_child(c);c.position = at;c.rotation.y = yaw;var pm := mat(paint,.18,.35);var glass := mat(Color(.012,.016,.02),.05,.2);var tyre := mat(Color(.015,.015,.015),.9)
	var body := MeshInstance3D.new();var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := [Vector2(-2.15,.38),Vector2(-2.2,.72),Vector2(-1.95,.92),Vector2(-1.0,1.0),Vector2(1.25,1.0),Vector2(2.05,.86),Vector2(2.2,.62),Vector2(2.12,.34)]
	var top := [Vector2(-1.75,.96),Vector2(-1.15,1.42),Vector2(.2,1.46),Vector2(1.15,1.0)]
	for pack in [[low,.90,.84],[top,.80,.66]]:
		var pts: Array = pack[0]
		for i in pts.size():
			var a: Vector2 = pts[i];var b: Vector2 = pts[(i+1)%pts.size()];var wa: float = lerpf(pack[1],pack[2],clampf((a.y-.9)/.5,0,1));var wb: float = lerpf(pack[1],pack[2],clampf((b.y-.9)/.5,0,1))
			for v in [Vector3(-wa,a.y,a.x),Vector3(wb,b.y,b.x),Vector3(wa,a.y,a.x),Vector3(-wa,a.y,a.x),Vector3(-wb,b.y,b.x),Vector3(wb,b.y,b.x)]: st.add_vertex(v)
		for side in [-1.0,1.0]:
			for i in range(1,pts.size()-1):
				var tri := [pts[0],pts[i],pts[i+1]];if side<0: tri.reverse()
				for v: Vector2 in tri: st.add_vertex(Vector3(side*lerpf(pack[1],pack[2],clampf((v.y-.9)/.5,0,1)),v.y,v.x))
		if pack[0]==low: st.set_material(pm);st.generate_normals();body.mesh = st.commit();st.clear();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED;glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.generate_normals();st.set_material(glass);var cabin := MeshInstance3D.new();cabin.mesh = st.commit();c.add_child(body);c.add_child(cabin)
	block(Vector3(1.28,.05,1.35),Vector3(0,1.47,-.48),pm,c)
	for w in [Vector3(-.82,.33,1.38),Vector3(.82,.33,1.38),Vector3(-.82,.33,-1.35),Vector3(.82,.33,-1.35)]:
		var o := MeshInstance3D.new();var cy := CylinderMesh.new();cy.top_radius = .33;cy.bottom_radius = .33;cy.height = .22;cy.radial_segments = 16;o.mesh = cy;o.material_override = tyre;o.rotation.z = PI/2;o.position = w;c.add_child(o)
	for x in [-.66,.66]:
		block(Vector3(.34,.14,.06),Vector3(x,.72,2.12),mat(Color.BLACK,.5,0,Color(1,.93,.8),8 if front else 1),c);block(Vector3(.32,.13,.06),Vector3(x,.76,-2.13),mat(Color.BLACK,.5,0,Color(1,.05,.03),5),c)
	return c

func make_wave(width := 2600.0,height := 260.0,cols := 420,rows := 90) -> void:
	var profile := [Vector2(210,-8),Vector2(140,10),Vector2(84,38),Vector2(46,78),Vector2(22,122),Vector2(12,164),Vector2(16,200),Vector2(34,228),Vector2(62,243),Vector2(92,240),Vector2(114,222),Vector2(124,198)]
	var curve := Curve2D.new()
	for i in profile.size(): var sd: Vector2 = (profile[mini(i+1,profile.size()-1)]-profile[maxi(i-1,0)])/6.0;curve.add_point(profile[i],-sd,sd)
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var long := curve.get_baked_length()
	for r in rows+1:
		var q := curve.sample_baked(long*r/rows)*height/243.0
		for c in cols+1: st.set_uv(Vector2(float(c)/cols,float(r)/rows));st.add_vertex(Vector3((float(c)/cols-.5)*width,q.y,q.x))
	for r in rows: for c in cols: var i := r*(cols+1)+c;for k in [i,i+cols+1,i+1,i+1,i+cols+1,i+cols+2]: st.add_index(k)
	st.generate_normals();st.generate_tangents();wave = MeshInstance3D.new();wave.mesh = st.commit();wave_mat = ShaderMaterial.new();wave_mat.shader = load("res://tools/film/sea_wall.gdshader");wave_mat.set_shader_parameter("size",height/300.0)
	var n := FastNoiseLite.new();n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH;n.frequency = .010;n.fractal_octaves = 6
	var img := n.get_seamless_image(512,512);img.generate_mipmaps();wave_mat.set_shader_parameter("grain",ImageTexture.create_from_image(img))
	wave.material_override = wave_mat;wave.extra_cull_margin = 500;set_root.add_child(wave)
	puff(Vector3(0,height*.99,height*.33),Vector3(width*.33,height*.05,height*.10),height*.24,260,Color(.62,.72,.80,.62),Vector3(0,26,40),4.0,wave,false,3)
	puff(Vector3(0,height*.05,height*.72),Vector3(width*.3,height*.05,height*.1),height*.26,200,Color(.46,.53,.60,.62),Vector3(0,34,34),3.6,wave,false,5)
	if height<100: return
	var bits: Array = []
	for i in 260: bits.append([Transform3D(Basis.from_euler(Vector3(randf()*6,randf()*6,randf()*6)).scaled(Vector3(randf_range(1,6),randf_range(.4,2),randf_range(2,12))),Vector3(randf_range(-420,420),randf_range(4,46),randf_range(120,200)))])
	many(bits,mat(Color(.05,.048,.045),.8),wave)

func ring_eye(at: Vector3,size: float,c: Color,power: float) -> StandardMaterial3D:
	var m := mat(Color.BLACK,.4,0,c,power)
	for r in [[1.0,.035],[.80,.012],[.55,.045],[.34,.01]]:
		var o := MeshInstance3D.new();var t := TorusMesh.new();t.outer_radius = size*r[0];t.inner_radius = size*(r[0]-r[1]);t.rings = 64;t.ring_segments = 8;o.mesh = t;o.material_override = m;o.rotation.x = PI/2;set_root.add_child(o);o.position = at
	var b := MeshInstance3D.new();var g := SphereMesh.new();g.radius = size*.20;g.height = size*.40;b.mesh = g;b.material_override = m;set_root.add_child(b);b.position = at;return m

# ---------------------------------------------------------------- the shots
func shots() -> void:
	if wants("a_core"): await a_core()
	if wants("b_city"): await b_city()
	if wants("c_market"): await c_market()
	if wants("d_ice"): await d_ice()
	if wants("e_window"): await e_window()
	if wants("f_lamp"): await f_lamp()
	if wants("g_street"): await g_street()
	if wants("h_wave"): await h_wave()
	if wants("i_rush"): await i_rush()
	if wants("j_deep"): await j_deep()

func a_core() -> void:
	clear_set();storm(0);dome.hide();env.background_color = Color(.006,.016,.024);env.fog_density = .012;env.fog_light_color = Color(.03,.09,.13);env.ambient_light_energy = .16;moon.light_energy = 0
	var dark := mat(Color(.03,.035,.042),.35,.5);var floorm := mat(Color(.02,.024,.03),.10,.4);block(Vector3(60,.2,60),Vector3(0,-.1,-10),floorm,set_root)
	var eye := ring_eye(Vector3(0,5.2,-15),4.2,Color(.30,.72,1.0),3.2);lamp(Vector3(0,5,-13.4),Color(.35,.75,1.0),30,40,set_root)
	for i in 15:
		var a := (i-7)*.21;for r in [18.0,18.6]: block(Vector3(.9,17,.5),Vector3(sin(a)*r*1.1,7,-cos(a)*r-.0),dark,set_root)
		block(Vector3(.05,13,.05),Vector3(sin(a+.1)*19.5,6.5,-cos(a+.1)*17.6),mat(Color.BLACK,.5,0,Color(.2,.6,1),1.6),set_root)
	for i in 5: var o := MeshInstance3D.new();var t := TorusMesh.new();t.outer_radius = 6.6+i*1.7;t.inner_radius = 6.3+i*1.7;t.rings = 64;o.mesh = t;o.material_override = dark;o.rotation.x = PI/2;o.position = Vector3(0,5.2,-15+i*3.4);set_root.add_child(o)
	var who := ["Female_Adult_09","Male_Adult_03","Male_Adult_05","Female_Adult_05","Male_Adult_07","Male_Adult_18","Female_Adult_03","Male_Adult_16","Male_Adult_04"]
	var spots := [Vector3(-.85,0,.2),Vector3(.75,0,-.5),Vector3(-2.3,0,-1.5),Vector3(2.4,0,-1.7),Vector3(-.4,0,-3.0),Vector3(1.4,0,-3.8),Vector3(-3.4,0,-3.9),Vector3(3.9,0,-4.4),Vector3(-1.6,0,-5.2)]
	for i in spots.size(): person(who[i],"calm" if i%3 else "look",spots[i],PI+sin(i*2.1)*.22,set_root,i*.9)
	lamp(Vector3(3.5,2.6,3.0),Color(1,.62,.36),2.2,9,set_root);lamp(Vector3(-4,3,1.5),Color(.4,.7,1),2.0,9,set_root)
	focus(0,0)
	await film("a_core",4.2,func(t,s):
		eye.emission_energy_multiplier = 2.6+.7*sin(s*2.2);aim(Vector3(-.5+.7*glide(t),1.75,3.6-1.0*glide(t)),Vector3(.1,2.7,-15),42))

func b_city() -> void:
	clear_set();dome.show();env.fog_density = .0011;env.fog_light_color = Color(.10,.12,.16);env.ambient_light_energy = .42;storm(0)
	street(520,9,true)
	var hub := Node3D.new();set_root.add_child(hub);var black := mat(Color(.02,.023,.028),.25,.8)
	for side in [-1,1]: var o := MeshInstance3D.new();var p := PrismMesh.new();p.size = Vector3(34,330,20);p.left_to_right = .5+side*.5;o.mesh = p;o.material_override = black;hub.add_child(o);o.position = Vector3(side*21,165,-560)
	var eye := ring_eye(Vector3(0,228,-560),21,Color(.35,.75,1.0),4.0);var glow := lamp(Vector3(0,226,-520),Color(.35,.75,1.0),20,420,set_root)
	for side in [-1,1]: block(Vector3(.7,240,.7),Vector3(side*4.6,115,-549),eye,set_root)
	var sea := MeshInstance3D.new();var pl := PlaneMesh.new();pl.size = Vector2(9000,4000);sea.mesh = pl;sea.material_override = mat(Color(.015,.03,.042),.22,.3);set_root.add_child(sea);sea.position = Vector3(0,-3,-2560)
	for i in 26: var c := car(Vector3([-4.2,-1.6,1.6,4.2][i%4],0,-10.0-i*15.0),0 if i%4<2 else PI,Color(.05,.05,.06),set_root);c.set_meta("v",1.0 if i%4<2 else -1.0);c.add_to_group("go")
	for i in 7: puff(Vector3(randf_range(-160,160),50,-120-i*60),Vector3(60,8,30),46,7,Color(.12,.14,.18,.35),Vector3(5,.5,0),12.0,null,false,20+i)
	focus(0,0)
	await film("b_city",6.8,func(t,s):
		for c in get_nodes_in_group("go"): c.position.z += c.get_meta("v")*11.0/FPS
		var red := smoothstep(3.0,3.5,s)*(1.0 if s>3.7 else .55+.45*signf(sin(s*60.0)));var col := Color(.35,.75,1).lerp(Color(1,.05,.02),red);eye.emission = col;glow.light_color = col;eye.emission_energy_multiplier = 4.0+3.0*red
		aim(Vector3(-7+9*glide(t),58+80*glide(t),40-120*glide(t)),Vector3(0,lerpf(76,206,glide(t)),-560),lerpf(44,34,glide(t))))

func market_stalls() -> void:
	var wood := mat(Color(.16,.10,.06),.8);var fruit := [Color(.75,.16,.05),Color(.85,.45,.05),Color(.30,.42,.08),Color(.70,.62,.12),Color(.45,.06,.10)]
	var ball := SphereMesh.new();ball.radius = .055;ball.height = .11;ball.radial_segments = 10;ball.rings = 5
	for i in 9:
		for side in [-1.0,1.0]:
			var z := -1.6-i*3.3-(1.2 if side>0 else 0.0);var x: float = side*3.7;var cloth := mat([Color(.42,.07,.05),Color(.08,.20,.26),Color(.46,.33,.12),Color(.12,.24,.13)][(i+int(side))%4],.85);cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
			block(Vector3(1.5,.08,2.6),Vector3(x,.86,z),wood,set_root);block(Vector3(1.4,.8,2.5),Vector3(x+side*.1,.42,z),mat(Color(.07,.055,.045),.9),set_root)
			for q in [-1.25,1.25]: pipe(Vector3(x-side*.72,0,z+q),Vector3(x-side*.72,2.35,z+q),.028,wood,set_root);pipe(Vector3(x+side*.8,0,z+q),Vector3(x+side*.8,2.8,z+q),.028,wood,set_root)
			var aw := block(Vector3(2.1,.03,2.9),Vector3(x-side*.12,2.62,z),cloth,set_root);aw.rotation.z = side*.24
			for k in 5: block(Vector3(.02,.22,.5),Vector3(x-side*1.14,2.28,z-1.15+k*.58),cloth,set_root)
			for c in 5:
				var pile: Array = []
				for k in 34: pile.append([Transform3D(Basis(),Vector3(x+randf_range(-.6,.6),.95+randf()*.10,z-1.05+c*.52+randf_range(-.19,.19)))])
				many(pile,mat(fruit[(c+i)%5],.45),set_root,ball)
			var gl := mat(Color.BLACK,.5,0,Color(1,.62,.26),6);var lm := MeshInstance3D.new();lm.mesh = ball;lm.scale = Vector3.ONE*1.6;lm.material_override = gl;set_root.add_child(lm);lm.position = Vector3(x-side*.35,2.02,z)
			if i<5: lamp(Vector3(x-side*.5,1.9,z),Color(1,.64,.32),2.6,5.5,set_root,i<1).add_to_group("bulbs")

func c_market() -> void:
	clear_set();env.fog_density = .006;env.fog_light_color = Color(.11,.12,.14);env.ambient_light_energy = .38;storm(0);rain.show()
	street(260,2);market_stalls()
	# The ignored warning: a public screen with a rising sea.
	var scr := MeshInstance3D.new();var q := QuadMesh.new();q.size = Vector2(4.6,2.6);scr.mesh = q;var wm := ShaderMaterial.new();wm.shader = Shader.new();wm.shader.code = WARN;scr.material_override = wm;set_root.add_child(scr);scr.position = Vector3(.2,5.0,-15);block(Vector3(4.8,2.8,.2),Vector3(.2,5.0,-15.15),mat(Color(.02,.02,.02)),set_root)
	for x in [-2.0,2.4]: pipe(Vector3(x,6.2,-15.1),Vector3(x*2.0,12,-15.1),.04,mat(Color(.03,.03,.03)),set_root)
	var glow := lamp(Vector3(.2,4.2,-12.8),Color(1,.16,.08),5,13,set_root);var label := Label3D.new();label.text = "SEA LEVEL WARNING";label.font_size = 96;label.pixel_size = .0036;label.modulate = Color(1,.9,.86);label.position = Vector3(.2,5.75,-14.9);set_root.add_child(label)
	var walk := [["Male_Adult_07",Vector3(-.9,0,-5.6),0.0,.0],["Female_Adult_05",Vector3(.95,0,-7.4),0.0,.4],["Male_Adult_18",Vector3(-1.7,0,-10.5),0.0,.9],["Female_Adult_09",Vector3(1.6,0,-2.2),PI,.3],["Male_Adult_16",Vector3(-.2,0,-12.5),0.0,.6],["Male_Adult_04",Vector3(1.0,0,-13.8),0.0,.2]]
	var goers: Array = []
	for w in walk: var o := person(w[0],"walk",w[1],w[2],set_root,w[3]);o.set_meta("v",1.25 if w[2]==0.0 else -1.2);goers.append([o,w[1]])
	person("Female_Adult_03","look",Vector3(-2.55,0,-3.9),-1.3,set_root,1.2);person("Male_Adult_03","calm",Vector3(4.6,0,-6.0),-1.5,set_root,.5);person("Male_Adult_05","look",Vector3(2.5,0,-9.4),1.4,set_root,2.0);person("Female_Adult_07","calm",Vector3(-4.7,0,-7.5),1.5,set_root,0)
	for i in 3: puff(Vector3([-3.4,3.2,-3.2][i],1.2,-5.0-i*6),Vector3(.3,.1,.3),.9,12,Color(.55,.45,.36,.16),Vector3(.1,.9,0),2.4,null,false,40+i)
	focus(0,9.0,.05)
	await film("c_market",4.0,func(t,s):
		for g in goers: g[0].position = g[1]+Vector3(0,0,g[0].get_meta("v")*s)
		wm.set_shader_parameter("clock",s);var cut: float = 1.0 if s<3.3 or sin(s*70.0)>0 else .25;facade.set_shader_parameter("power",cut);for b in get_nodes_in_group("bulbs"): b.light_energy = 2.6*cut
		aim(Vector3(.25-.3*t,1.62,1.1-.9*t),Vector3(.1,2.1,-15),46);if s>3.2: shake(.004,s))
	facade.set_shader_parameter("power",1.0)
const WARN := """shader_type spatial;render_mode unshaded;uniform float clock=0.0;void fragment(){vec2 u=UV;float w=.62+.05*sin(u.x*14.0+clock*3.0)+.03*sin(u.x*31.0-clock*2.0)-clock*.03;float in_w=smoothstep(w-.004,w+.004,u.y);
float line=smoothstep(.02,.0,abs(u.y-w));vec3 c=mix(vec3(.20,.012,.010),vec3(.75,.06,.03),in_w)+vec3(1.0,.5,.4)*line;c*=.75+.25*step(0.0,sin(clock*6.0));c*=.85+.15*sin(u.y*500.0);ALBEDO=c*1.5;}"""

func d_ice() -> void:
	clear_set();rain.hide();env.fog_density = .0022;env.fog_light_color = Color(.13,.16,.21);env.ambient_light_energy = .5;storm(0);moon.light_energy = 2.4;moon.rotation = Vector3(-.42,2.2,0);moon.shadow_enabled = true;moon.directional_shadow_max_distance = 700
	var ice := ShaderMaterial.new();ice.shader = Shader.new();ice.shader.code = ICE;ice.set_shader_parameter("soft",fine);var n := FastNoiseLite.new();n.seed = 4;n.frequency = .012;n.fractal_octaves = 5
	seed(5);var pieces: Array = []
	for i in 46:
		var w := randf_range(16,34);var x := -430.0+i*19.0;var h := 84.0+n.get_noise_1d(i*9.0)*46.0;var d := randf_range(40,70)
		var o := MeshInstance3D.new();o.mesh = shard(w,h,d,i);o.material_override = ice;set_root.add_child(o);o.position = Vector3(x,-6,-250-absf(x)*.18+randf_range(-9,9));o.set_meta("home",o.position);o.set_meta("late",absf(x+40)*.0065+randf()*.35);o.set_meta("lean",randf_range(-.5,.5));pieces.append(o)
	block(Vector3(1400,80,600),Vector3(0,34,-610),ice,set_root)
	var sea := MeshInstance3D.new();var pl := PlaneMesh.new();pl.size = Vector2(3000,900);sea.mesh = pl;var sm := ShaderMaterial.new();sm.shader = Shader.new();sm.shader.code = CRACK;sm.set_shader_parameter("soft",fine);sea.material_override = sm;set_root.add_child(sea);sea.position = Vector3(0,0,-180)
	var heat := lamp(Vector3(-20,12,-150),Color(1,.22,.06),0,240,set_root)
	var spray := puff(Vector3(-40,6,-228),Vector3(150,6,10),46,90,Color(.62,.70,.78,.6),Vector3(0,42,14),2.4,null,true,8);spray.preprocess = 0;spray.emitting = false
	var steam := puff(Vector3(-10,4,-130),Vector3(120,3,60),38,50,Color(.62,.34,.24,.13),Vector3(0,20,0),2.6,null,false,9);steam.preprocess = .6
	focus(0,0)
	await film("d_ice",3.0,func(t,s):
		sm.set_shader_parameter("clock",s);sm.set_shader_parameter("open",smoothstep(.4,2.8,s));heat.light_energy = 26.0*smoothstep(.5,2.4,s);spray.emitting = s>.9
		for o in pieces: var g := maxf(0,s-.35-o.get_meta("late"));var home: Vector3 = o.get_meta("home");o.position = home+Vector3(0,-g*g*15.0,g*g*5.0);o.rotation = Vector3(minf(g*g*.13,.9),0,o.get_meta("lean")*g*g*.12)
		aim(Vector3(30-14*t,34-5*t,70-22*t),Vector3(-24,34,-250),46);shake(.003+.003*t,s))
	moon.shadow_enabled = false;moon.rotation = Vector3(-.75,2.7,0)
func shard(w: float,h: float,d: float,s: int) -> ArrayMesh:
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var n := FastNoiseLite.new();n.seed = s;n.frequency = .05;n.fractal_octaves = 4;var pts: Array = [];var nx := 9;var ny := 18
	for y in ny+1: for x in nx+1:
		var f := float(x)/nx;var a := (f-.5)*PI;var py := float(y)/ny*h*(1.0+.10*n.get_noise_1d(x*7.0));var k := 1.0+.22*n.get_noise_2d(x*9.0,y*5.0);pts.append(Vector3(sin(a)*w*.62*k,py,cos(a)*9.0*k+n.get_noise_2d(x*22.0,y*11.0)*7.0))
	for y in ny: for x in nx: var i := y*(nx+1)+x;for q in [i,i+nx+1,i+1,i+1,i+nx+1,i+nx+2]: st.add_vertex(pts[q])
	for x in nx: for q in [pts[ny*(nx+1)+x],Vector3(0,h,-d),pts[ny*(nx+1)+x+1]]: st.add_vertex(q)
	st.generate_normals();return st.commit()
const ICE := """shader_type spatial;render_mode cull_disabled;varying vec3 p;varying vec3 nn;float h(vec2 q){q=fract(q*vec2(123.34,456.21));q+=dot(q,q+45.32);return fract(q.x*q.y);}
uniform sampler2D soft:repeat_enable,filter_linear_mipmap;float n(vec2 q){return texture(soft,q/32.0).r;}
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;nn=normalize((MODEL_MATRIX*vec4(NORMAL,0.0)).xyz);}
void fragment(){float a=n(p.xy*vec2(.10,.03))*.5+n(p.xy*vec2(.45,.12))*.3+n(p.xy*vec2(1.6,.6))*.2;float band=n(vec2(p.y*.35,p.x*.01));float cr=smoothstep(.05,.0,abs(n(p.xy*vec2(.22,.07)+3.0)-.5));
vec3 c=mix(vec3(.16,.42,.56),vec3(.72,.84,.90),smoothstep(.3,.7,a));c=mix(c,vec3(.05,.24,.36),cr*.8);c*=.8+.3*band;c=mix(c,vec3(.88,.92,.95),smoothstep(.55,.85,nn.y));ALBEDO=c;ROUGHNESS=.45;SPECULAR=.5;EMISSION=c*vec3(.30,.38,.46)*.55+vec3(.02,.10,.14)*(1.0-a)*.6;}"""
const CRACK := """shader_type spatial;uniform float clock=0.0;uniform float open=0.0;varying vec3 p;float h(vec2 q){q=fract(q*vec2(123.34,456.21));q+=dot(q,q+45.32);return fract(q.x*q.y);}
uniform sampler2D soft:repeat_enable,filter_linear_mipmap;float n(vec2 q){return texture(soft,q/32.0).r;}
float fb(vec2 q){return n(q)*.5+n(q*2.1+9.0)*.25+n(q*4.3+5.0)*.15+n(q*9.0)*.10;}
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){vec2 q=p.xz;float w=fb(q*.03+vec2(clock*.25,clock*.1));float w2=fb(q*.14-vec2(clock*.4,0));
float run=abs(p.x*.35+p.z+150.0+(fb(q*.022)-.5)*120.0);float br=abs(p.x+30.0+(fb(q*.03+4.0)-.5)*110.0+(p.z+150.0)*.2);
float wide=open*(7.0+13.0*fb(q*.05));float hot=step(.02,open)*smoothstep(wide+.02,wide*.15,min(run,br+3.0+abs(p.z+150.0)*.05));float halo=exp(-min(run,br)/(18.0+30.0*open))*open;
vec3 c=mix(vec3(.010,.028,.040),vec3(.05,.10,.13),w2);float floe=smoothstep(.56,.60,fb(q*.055+7.0));c=mix(c,vec3(.55,.64,.70)*(.6+.5*w2),floe*(1.0-hot));ALBEDO=c;ROUGHNESS=mix(.12,.8,floe);
vec3 g=vec3((n(q*.6+clock)-.5),(n(q*.6+30.0-clock)-.5),1.0);NORMAL_MAP=normalize(g*vec3(.8,.8,1.0))*.5+.5;
EMISSION=vec3(1.0,.20,.03)*hot*(2.0+2.5*fb(q*.22+clock*1.4))+vec3(.9,.13,.03)*halo*.35*(.4+w2);}"""

func e_window() -> void:
	clear_set();env.fog_density = .0012;env.fog_light_color = Color(.10,.13,.17);env.ambient_light_energy = .45;storm(0);rain.hide()
	street(560,8,true)
	make_wave(3000,380,300,60);wave.position = Vector3(0,-10,-1300)
	var room := Node3D.new();set_root.add_child(room);room.position = Vector3(1,46,68);room.rotation.y = -.72;var wall := mat(Color(.24,.20,.17),.9);var frame := mat(Color(.36,.33,.29),.6)
	block(Vector3(.2,2.9,1.2),Vector3(-2.3,1.45,.6),wall,room);block(Vector3(6,.75,.18),Vector3(0,.37,0),wall,room);block(Vector3(6,.5,.18),Vector3(0,2.75,0),wall,room);block(Vector3(6.4,.1,7),Vector3(0,-.05,3.4),mat(Color(.10,.065,.04),.4),room);block(Vector3(6.4,.1,7),Vector3(0,3.0,3.4),wall,room)
	block(Vector3(6,.06,.34),Vector3(0,.78,.12),frame,room)
	for x in [-2.2,-.72,.76,2.24]: block(Vector3(.07,1.8,.09),Vector3(x,1.65,0),frame,room)
	block(Vector3(6,.07,.09),Vector3(0,2.46,0),frame,room);block(Vector3(6,.045,.07),Vector3(0,1.95,0),frame,room)
	var cur := ShaderMaterial.new();cur.shader = Shader.new();cur.shader.code = "shader_type spatial;render_mode cull_disabled;void vertex(){VERTEX.z+=sin(VERTEX.x*46.0)*.035+sin(VERTEX.x*19.0)*.03;}void fragment(){ALBEDO=vec3(.30,.20,.15)*(.65+.35*sin(UV.x*46.0*.9));ROUGHNESS=.95;BACKLIGHT=vec3(.15);}"
	for x in [-2.0]: var o := MeshInstance3D.new();var pm := PlaneMesh.new();pm.orientation = PlaneMesh.FACE_Z;pm.size = Vector2(.9,2.3);pm.subdivide_width = 60;o.mesh = pm;o.material_override = cur;room.add_child(o);o.position = Vector3(x,1.6,.2)
	block(Vector3(.10,.16,.10),Vector3(1.15,.87,.16),mat(Color(.5,.14,.08),.4),room)
	var mum := person("Female_Adult_07","calm",Vector3(-.42,0,.62),PI-.38,room,.3,.8);var kid := person("Female_Child_01","calm",Vector3(.10,0,.50),PI-.55,room,.8,.8,Color(.42,.50,.62))
	mum.get_meta("actor")["pose"] = func(sk: Skeleton3D,s: float):
		var r := sk.global_basis;twist(sk,"Bip01 Head",Vector3.UP,-.10-.32*glide(clampf(s-2.2,0,1)));twist(sk,"Bip01 Head",cam.global_basis.x,-.05)
	kid.get_meta("actor")["pose"] = func(sk: Skeleton3D,_s: float): twist(sk,"Bip01 Head",cam.global_basis.x,.12)
	lamp(Vector3(2.4,1.7,2.0),Color(1,.60,.32),1.5,5.0,room,true);var cool := lamp(Vector3(.6,2.0,-1.3),Color(.55,.72,1.0),1.5,4.5,room)
	focus(0,14,.03)
	await film("e_window",4.2,func(t,s):
		var f := bolt(s,1.0)+.8*bolt(s,3.1);storm(f);cool.light_energy = 1.5+5.0*f;facade.set_shader_parameter("dead_from",lerpf(-560,-300,smoothstep(.45,1.0,t)));wave_mat.set_shader_parameter("clock",s);wave.position.z = lerpf(-1300,-720,t);wave.position.y = lerpf(-230,-10,glide(t))
		aim(room.to_global(Vector3(1.55-.25*t,1.50,1.75-.2*t)),room.to_global(Vector3(-.42,1.40,-.6)),44))

func f_lamp() -> void:
	clear_set();env.fog_density = .006;env.fog_light_color = Color(.09,.11,.14);env.ambient_light_energy = .26;storm(0);rain.show()
	street(300,2);facade.set_shader_parameter("dead_from",-60.0);make_wave(1600,260,200,50);wave.position = Vector3(0,-6,-470)
	var man := person("Male_Adult_03","look",Vector3(0,0,-3.2),.35,set_root,.4,.55);var l := Node3D.new();set_root.add_child(l);var iron := mat(Color(.07,.06,.05),.4,.7);var flame := mat(Color.BLACK,.5,0,Color(1,.60,.22),11)
	block(Vector3(.13,.025,.13),Vector3(0,0,0),iron,l);block(Vector3(.14,.03,.14),Vector3(0,.22,0),iron,l);block(Vector3(.035,.09,.035),Vector3(0,.09,0),flame,l)
	for x in [-.06,.06]: for z in [-.06,.06]: pipe(Vector3(x,0,z),Vector3(x,.22,z),.005,iron,l)
	pipe(Vector3(-.05,.23,0),Vector3(0,.33,0),.005,iron,l);pipe(Vector3(.05,.23,0),Vector3(0,.33,0),.005,iron,l)
	var glow := lamp(Vector3(0,.1,.08),Color(1,.60,.27),3.4,6,l,false)
	man.get_meta("actor")["pose"] = func(sk: Skeleton3D,s: float):
		var up := man.global_basis.x;twist(sk,"Bip01 R UpperArm",up,-1.15);twist(sk,"Bip01 R Forearm",up,-.75);twist(sk,"Bip01 Head",Vector3.UP,.22*glide(clampf((s-.7)/1.0,0,1)))
		var i := bone(sk,"Bip01 R Hand");l.global_position = (sk.global_transform*sk.get_bone_global_pose(i)).origin+Vector3(0,-.35,.03)
	var run := [["Male_Adult_16","run",Vector3(-2.4,0,-9)],["Female_Adult_05","run",Vector3(1.9,0,-12)],["Male_Adult_18","run",Vector3(-1.2,0,-15)],["Female_Adult_09","run",Vector3(2.9,0,-17)]];var goers: Array = []
	for r in run: goers.append([person(r[0],r[1],r[2],0,set_root,r[2].z*.3),r[2]])
	focus(0,3.2,.09)
	await film("f_lamp",2.6,func(t,s):
		for g in goers: g[0].position = g[1]+Vector3(0,0,4.3*s)
		glow.light_energy = 3.2+.5*sin(s*19.0)+.3*sin(s*31.0);wave_mat.set_shader_parameter("clock",s);storm(.6*bolt(s,1.5));wave.position.z = -470+60*t
		aim(Vector3(.62-.12*t,1.50,-1.55-.12*t),Vector3(-.10,1.40,-3.2),45))

func crowd(z0: float,z1: float,count: int) -> Array:
	var who := ["Female_Adult_07","Male_Adult_04","Female_Adult_05","Male_Adult_05","Male_Adult_07","Female_Adult_09","Male_Adult_18","Female_Adult_03","Male_Adult_16","Male_Child_02","Male_Adult_03"];var list: Array = []
	for i in count:
		var p := Vector3(randf_range(-5.4,5.4),0,lerpf(z0,z1,(i+randf()*.6)/count));var o := person(who[i%who.size()],"run" if i%3 else "jog",p,randf_range(-.12,.12),set_root,randf()*3,randf_range(.92,1.12));list.append([o,p,randf_range(4.0,5.2)])
	return list

func g_street() -> void:
	clear_set();env.fog_density = .0022;env.fog_light_color = Color(.10,.125,.16);env.ambient_light_energy = .34;storm(0);rain.show()
	street(420,6);make_wave(2600,400);wave.position = Vector3(0,-6,-560)
	seed(3);var run := crowd(-6,-46,20)
	for c in [[Vector3(-5.6,0,-9),.1,Color(.30,.03,.03)],[Vector3(5.5,0,-17),3.0,Color(.35,.37,.40)],[Vector3(-4.6,0,-27),.7,Color(.05,.09,.16)],[Vector3(3.2,0,-36),2.4,Color(.5,.5,.48)]]: car(c[0],c[1],c[2],set_root)
	lamp(Vector3(-1.2,2.7,1.6),Color(1,.70,.45),2.2,9,set_root)
	focus(0,0)
	await film("g_street",4.4,func(t,s):
		for g in run: g[0].position = g[1]+Vector3(0,0,g[2]*s);g[0].visible = g[0].position.z<cam.position.z+.4
		storm(bolt(s,.7)+.9*bolt(s,2.9));wave_mat.set_shader_parameter("clock",s);wave.position.z = lerpf(-560,-350,pow(t,1.3));wave.scale = Vector3(1,lerpf(.92,1.15,t),1);facade.set_shader_parameter("dead_from",lerpf(-330,-120,t))
		aim(Vector3(.4-.3*t,1.25+.25*t,1.5+2.2*t),Vector3(0,lerpf(9.0,24.0,glide(t)),-60),58);shake(.004+.004*t,s))

func h_wave() -> void:
	clear_set();rain.hide();env.fog_density = .0010;env.fog_light_color = Color(.11,.14,.18);env.ambient_light_energy = .42;storm(0)
	street(460,10,true);make_wave(3000,470,420,90);wave.position = Vector3(0,-8,-760)
	puff(Vector3(0,20,-420),Vector3(420,20,30),60,90,Color(.30,.36,.42,.5),Vector3(0,34,26),3.4,wave,false,77).position = Vector3(0,18,215)
	focus(0,0)
	await film("h_wave",3.6,func(t,s):
		storm(1.1*bolt(s,.5)+bolt(s,2.3));wave_mat.set_shader_parameter("clock",s*1.1);wave.position.z = lerpf(-760,-400,pow(t,1.35));facade.set_shader_parameter("dead_from",lerpf(-430,-200,pow(t,1.35)))
		aim(Vector3(-5+5*t,92+10*t,60+16*t),Vector3(0,lerpf(120,190,glide(t)),-430),60);shake(.0015+.003*t,s))

func i_rush() -> void:
	clear_set();rain.show();env.fog_density = .004;env.fog_light_color = Color(.12,.15,.18);env.ambient_light_energy = .5;storm(0)
	street(200,3);make_wave(60,17,200,90);wave.position = Vector3(0,-1.2,-90);facade.set_shader_parameter("dead_from",-46.0)
	var cars: Array = [];for i in 6: cars.append([car(Vector3(-4+i*1.7,0,-60),i,[Color(.3,.03,.03),Color(.35,.37,.40),Color(.05,.09,.16)][i%3],set_root),i])
	seed(8);var run := crowd(-4,-15,6);focus(0,0)
	var front := puff(Vector3(0,3,-62),Vector3(10,2.5,1.5),5,90,Color(.62,.70,.75,.7),Vector3(0,6,5),.9,set_root,false,6);var near := puff(Vector3(0,1,-62),Vector3(10,1,1),1.7,130,Color(.80,.86,.89,.85),Vector3(0,5,6),.6,set_root,false,7)
	await film("i_rush",1.9,func(t,s):
		var z := lerpf(-62,9,pow(t,1.35));wave.position.z = z-11;wave_mat.set_shader_parameter("clock",s*2.6);front.position.z = z;near.position.z = z+1;storm(bolt(s,.3))
		for g in run: g[0].position = g[1]+Vector3(0,0,g[2]*s);g[0].visible = g[0].position.z<1.2
		for c in cars: c[0].position = Vector3(-7+c[1]*2.9,2.2+sin(s*4+c[1])*.9,z-1.5-c[1]%3);c[0].rotation = Vector3(s*1.3+c[1],c[1]*1.4+s*.7,s*.9*(1 if c[1]%2 else -1))
		aim(Vector3(.2,1.35,2.4),Vector3(0,lerpf(3.2,5.0,t),-30),62);shake(.006+.012*t,s))

func j_deep() -> void:
	clear_set();rain.hide();env.fog_density = .050;env.fog_light_color = Color(.022,.135,.165);env.fog_sky_affect = 1.0;env.ambient_light_color = Color(.18,.55,.65);env.ambient_light_energy = 1.5;dome.hide();env.background_color = Color(.022,.135,.165);storm(0);moon.light_energy = .9;moon.light_color = Color(.35,.75,.85);moon.rotation = Vector3(-1.35,.4,0);env.adjustment_saturation = .95
	street(160,2);car(Vector3(-3.4,.25,-9),.9,Color(.30,.04,.03),set_root,true).rotation.z = .2;car(Vector3(3.8,.1,-16),2.2,Color(.3,.32,.35),set_root,false)
	var dust: Array = [];seed(6)
	for i in 420: dust.append([Transform3D(Basis.from_euler(Vector3(randf()*6,randf()*6,0)).scaled(Vector3.ONE*randf_range(.006,.022)),Vector3(randf_range(-7,7),randf_range(.2,6.5),randf_range(-16,2)))])
	var motes := many(dust,mat(Color(.45,.70,.72),.8,0,Color(.10,.22,.24),1.0),set_root)
	var beam := mat(Color(.20,.55,.62,.045),1,0,Color(.10,.36,.42),.45);beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;beam.cull_mode = BaseMaterial3D.CULL_DISABLED;beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;beam.albedo_color = Color(.18,.52,.60,.05)
	var rays: Array = [];for i in 9: var r := block(Vector3(.5+i%3*.5,46,.05),Vector3(-9+i*2.3,14,-13-i%4*3.0),beam,set_root);r.rotation.z = .22;rays.append(r)
	# What was held a moment ago: the lamp, sinking, its flame gone.
	var l := Node3D.new();set_root.add_child(l);var iron := mat(Color(.22,.18,.13),.35,.6);block(Vector3(.13,.025,.13),Vector3.ZERO,iron,l);block(Vector3(.14,.03,.14),Vector3(0,.22,0),iron,l)
	for x in [-.06,.06]: for z in [-.06,.06]: pipe(Vector3(x,0,z),Vector3(x,.22,z),.006,iron,l)
	var ember := mat(Color.BLACK,.5,0,Color(1,.5,.18),4);block(Vector3(.03,.07,.03),Vector3(0,.07,0),ember,l);var eglow := lamp(Vector3(0,.1,0),Color(1,.55,.25),1.2,2.6,l)
	var bub := puff(Vector3(.3,.2,-2.2),Vector3(.1,.1,.1),.05,40,Color(.6,.85,.9,.7),Vector3(0,.8,0),2.6,null,false,4);bub.gravity = Vector3.ZERO;focus(0,6,.05)
	await film("j_deep",3.6,func(t,s):
		motes.position = Vector3(s*.12,-s*.06,s*.10);var out_ := 1.0-smoothstep(1.0,1.9,s);var fl := out_*(.7+.3*sin(s*40.0));ember.emission_energy_multiplier = 4.0*fl;eglow.light_energy = 1.6*fl
		l.scale = Vector3.ONE*1.5;l.position = Vector3(.30-.10*t,1.85-.36*s,-1.15);l.rotation = Vector3(s*.45,s*.8,.35+s*.25);bub.position = l.position;facade.set_shader_parameter("power",(1.0 if sin(s*33.0)>0 else .55)*(1.0-smoothstep(1.2,2.6,s)))
		for b in get_nodes_in_group("bulb"): b.visible = s<1.7 and sin(s*47.0+b.position.z)>-.6
		for i in rays.size(): rays[i].transparency = .35+.35*sin(s*.9+i*1.7)
		aim(Vector3(-.15+.1*t,1.25+.35*t,.4),Vector3(.1,1.35+.9*t,-9),52);cam.rotation.z = .03*sin(s*.8))
