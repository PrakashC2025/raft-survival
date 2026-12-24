extends "res://tools/film/stage.gd"
## The lost city: AEON's spire, the red order, the quake and the great wave.
const AT := Vector3(0,0,-9000)
var city: Node3D
var glass: ShaderMaterial
var tall: Array = []                  ## towers that move on their own
var eye: StandardMaterial3D
var eye_light: OmniLight3D
var spire := AT+Vector3(0,0,-420)
var wave: MeshInstance3D
var wave_mat: ShaderMaterial
var dust: Array = []

func mat(colour: Color,rough := .8,metal := 0.0,glow := Color.BLACK,power := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new();m.albedo_color = colour;m.roughness = rough;m.metallic = metal
	if glow!=Color.BLACK: m.emission_enabled = true;m.emission = glow;m.emission_energy_multiplier = power
	return m
func block(size: Vector3,at: Vector3,m: Material,parent: Node = city) -> MeshInstance3D:
	var node := MeshInstance3D.new();var box := BoxMesh.new();box.size = size;node.mesh = box
	node.material_override = m;parent.add_child(node);node.position = at;return node

func build() -> void:
	seed(7)
	city = Node3D.new();current_scene.add_child(city);city.global_position = AT
	glass = ShaderMaterial.new();glass.shader = load("res://tools/film/city.gdshader");glass.set_shader_parameter("heart",spire)
	var ground := mat(Color(.17,.17,.18),.9);block(Vector3(3000,30,2400),Vector3(0,-11,-1190),ground)
	block(Vector3(3000,5,8),Vector3(0,3.2,8),mat(Color(.42,.40,.37),.9))          # sea wall
	var spots: Array = []
	for x in range(-26,27):
		for z in range(0,26):
			if x==0: continue                                                     # the avenue
			var p := Vector3(x*46.0+signf(x)*2.0,4,-34-z*46.0)
			if Vector2(p.x,p.z+420).length()<95.0: continue
			if randf()<.07: continue
			spots.append(p)
	var boxes := MultiMesh.new();boxes.transform_format = MultiMesh.TRANSFORM_3D;boxes.use_custom_data = true
	var unit := BoxMesh.new();unit.size = Vector3.ONE;boxes.mesh = unit
	var parts: Array = []
	for p in spots:
		var core: float = exp(-Vector2(p.x,p.z+420).length()/360.0)
		var h: float = 16.0+randf()*26.0+core*(60.0+randf()*170.0)
		if p.z>-60: h = minf(h,46.0)
		var w := 26.0+randf()*9.0;var d := 26.0+randf()*9.0;var s := randf()
		var steps := 1 if h<50 else 2+int(h>120)
		var own: bool = absf(p.x)<50.0 and p.z<-60.0 and p.z>-330.0 and h>50.0
		var tower: Node3D = null
		if own:
			tower = Node3D.new();city.add_child(tower);tower.position = p;tall.append(tower)
		var base := 0.0
		for k in steps:
			var part: float = h*(.55 if k==0 and steps>1 else .45/maxf(steps-1,1) if steps>1 else 1.0)
			var size := Vector3(w*(1.0-k*.2),part,d*(1.0-k*.2))
			if own:
				var mm := MultiMesh.new();mm.transform_format = MultiMesh.TRANSFORM_3D;mm.use_custom_data = true;mm.mesh = unit;mm.instance_count = 1
				mm.set_instance_transform(0,Transform3D(Basis.from_scale(size),Vector3(0,base+part*.5,0)));mm.set_instance_custom_data(0,Color(s,0,0))
				var node := MultiMeshInstance3D.new();node.multimesh = mm;node.material_override = glass;tower.add_child(node)
			else: parts.append([Transform3D(Basis.from_scale(size),p+Vector3(0,base+part*.5,0)),s])
			base += part
		if h>120:
			var mast := block(Vector3(.8,24,.8),Vector3(0,base+12,0),mat(Color(.3,.3,.32),.5,.6),tower if own else city)
			if not own: mast.position += p
	boxes.instance_count = parts.size()
	for i in parts.size(): boxes.set_instance_transform(i,parts[i][0]);boxes.set_instance_custom_data(i,Color(parts[i][1],0,0))
	var all := MultiMeshInstance3D.new();all.multimesh = boxes;all.material_override = glass;city.add_child(all)
	all.custom_aabb = AABB(Vector3(-1500,-20,-1400),Vector3(3000,500,1500))
	# AEON: a black needle holding an eye of light over the avenue.
	var dark := mat(Color(.025,.028,.033),.22,.85)
	var hub := Node3D.new();city.add_child(hub);hub.position = spire-AT
	for side in [-1,1]:
		var fin := MeshInstance3D.new();var prism := PrismMesh.new();prism.size = Vector3(34,330,20);prism.left_to_right = .5+side*.5
		fin.mesh = prism;fin.material_override = dark;hub.add_child(fin);fin.position = Vector3(side*21,169,0)
	block(Vector3(80,16,70),Vector3(0,8,0),dark,hub)
	eye = mat(Color.BLACK,.3,0,Color(.35,.75,1.0),5.0)
	for r in [[15.0,1.3],[9.0,.7]]:
		var ring := MeshInstance3D.new();var torus := TorusMesh.new();torus.inner_radius = r[0]-r[1];torus.outer_radius = r[0];torus.rings = 48
		ring.mesh = torus;ring.material_override = eye;ring.rotation.x = PI/2;ring.position = Vector3(0,232,0);hub.add_child(ring)
	var ball := MeshInstance3D.new();var globe := SphereMesh.new();globe.radius = 5;globe.height = 10;ball.mesh = globe;ball.material_override = eye;ball.position = Vector3(0,232,0);hub.add_child(ball)
	for side in [-1,1]: block(Vector3(.5,250,.5),Vector3(side*4.4,125,10.2),eye,hub)
	eye_light = OmniLight3D.new();eye_light.omni_range = 340;eye_light.light_energy = 14;eye_light.light_color = Color(.4,.75,1);hub.add_child(eye_light);eye_light.position = Vector3(0,232,30)
	# Avenue: kerbs, lamps, parked and moving cars.
	block(Vector3(28,.3,1200),Vector3(0,4.1,-600),mat(Color(.075,.077,.08),.72))
	for i in 60: block(Vector3(.35,.02,5),Vector3(0,4.27,-14-i*20.0),mat(Color(.8,.8,.76),.8))
	var white := mat(Color.BLACK,.5,0,Color(1,.95,.8),6);var red := mat(Color.BLACK,.5,0,Color(1,.08,.04),5)
	for i in 46:
		for side in [-1,1]:
			block(Vector3(.22,8,.22),Vector3(side*15,8,-20-i*24.0),mat(Color(.2,.2,.21),.5,.6))
			block(Vector3(2.0,.16,.4),Vector3(side*14,12,-20-i*24.0),white)
	for i in 70:
		var lane: float = [-9.5,-5.5,5.5,9.5][i%4];var z := -20.0-randf()*760.0
		var car := Node3D.new();city.add_child(car);car.position = Vector3(lane,4.25,z)
		var paint := mat([Color(.5,.05,.05),Color(.75,.76,.78),Color(.06,.07,.09),Color(.10,.18,.32),Color(.32,.33,.35)][randi()%5],.25,.5)
		block(Vector3(1.85,.62,4.5),Vector3(0,.62,0),paint,car);block(Vector3(1.6,.55,2.3),Vector3(0,1.15,-.1),mat(Color(.03,.04,.05),.1,.4),car)
		for w in [Vector3(-.85,.33,1.4),Vector3(.85,.33,1.4),Vector3(-.85,.33,-1.4),Vector3(.85,.33,-1.4)]: block(Vector3(.24,.64,.64),w,mat(Color(.02,.02,.02),.9),car)
		var toward := lane<0
		for x in [-.65,.65]:
			block(Vector3(.36,.16,.05),Vector3(x,.72,2.27),white if toward else red,car);block(Vector3(.36,.16,.05),Vector3(x,.72,-2.27),red if toward else white,car)
		car.set_meta("way",1.0 if toward else -1.0);car.add_to_group("film_car")
	# The wave: a curling sheet two and a half kilometres wide.
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [Vector2(150,-14),Vector2(96,6),Vector2(58,34),Vector2(32,70),Vector2(17,108),Vector2(12,142),Vector2(18,170),Vector2(34,188),Vector2(56,193),Vector2(74,184),Vector2(82,170)]
	var curve := Curve2D.new()
	for i in profile.size():
		var side: Vector2 = (profile[mini(i+1,profile.size()-1)]-profile[maxi(i-1,0)])/6.0
		curve.add_point(profile[i],-side,side)
	var rows := 40;var cols := 260;var long := curve.get_baked_length()
	for r in rows+1:
		var q := curve.sample_baked(long*r/rows)
		for c in cols+1:
			st.set_uv(Vector2(float(c)/cols,float(r)/rows));st.add_vertex(Vector3((float(c)/cols-.5)*2600.0,q.y,q.x))
	for r in rows:
		for c in cols:
			var i := r*(cols+1)+c;for k in [i,i+cols+1,i+1,i+1,i+cols+1,i+cols+2]: st.add_index(k)
	st.generate_normals();st.generate_tangents()
	wave = MeshInstance3D.new();wave.mesh = st.commit();wave_mat = ShaderMaterial.new();wave_mat.shader = load("res://tools/film/flood_wall.gdshader")
	var noise := FastNoiseLite.new();noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH;noise.frequency = .012;noise.fractal_octaves = 5
	var tex := NoiseTexture2D.new();tex.width = 512;tex.height = 512;tex.seamless = true;tex.noise = noise;tex.generate_mipmaps = true;await tex.changed
	wave_mat.set_shader_parameter("grain",tex);wave.material_override = wave_mat;wave.extra_cull_margin = 200;city.add_child(wave);wave.hide()

func puff(at: Vector3,size: float,amount: int,colour: Color,rise := 5.0) -> CPUParticles3D:
	var p := CPUParticles3D.new();p.amount = amount;p.lifetime = 5.0;p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX;p.emission_box_extents = Vector3(size,size*.25,size)
	p.direction = Vector3.UP;p.spread = 75;p.initial_velocity_min = rise*.4;p.initial_velocity_max = rise*1.6;p.gravity = Vector3(0,-.4,0);p.damping_min = .6;p.damping_max = 1.4
	p.scale_amount_min = size*.5;p.scale_amount_max = size*1.3;p.angle_max = 360;p.angular_velocity_max = 14
	var quad := QuadMesh.new();var m := StandardMaterial3D.new();m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES;m.billboard_keep_scale = true;m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true;m.roughness = 1.0;m.proximity_fade_enabled = true;m.proximity_fade_distance = 4.0
	var img := Image.create(128,128,true,Image.FORMAT_RGBA8);var n := FastNoiseLite.new();n.frequency = .03;n.fractal_octaves = 5
	for y in 128:
		for x in 128:
			var r := Vector2(x-64,y-64).length()/64.0;var v := clampf((1.0-r)*1.7+n.get_noise_2d(x,y)*.9-.25,0,1)
			var l := .72+n.get_noise_2d(x+500,y)*.45+(64-y)/64.0*.18
			img.set_pixel(x,y,Color(l,l,l,v*.8))
	img.generate_mipmaps();m.albedo_texture = ImageTexture.create_from_image(img);quad.material = m;p.mesh = quad;p.color = colour
	var ramp := Gradient.new();ramp.set_color(0,Color(1,1,1,0));ramp.add_point(.12,Color(1,1,1,1));ramp.set_color(ramp.get_point_count()-1,Color(1,1,1,0));p.color_ramp = ramp
	city.add_child(p);p.position = at;p.emitting = false;return p

func order(t: float) -> void:                 ## 0 calm blue … 1 red everywhere
	eye.emission = Color(.35,.75,1).lerp(Color(1,.05,.02),clampf(t*5.0,0,1));eye_light.light_color = eye.emission
	glass.set_shader_parameter("alert",clampf(t*5.0,0,1));glass.set_shader_parameter("reach",t*1500.0)
func traffic(speed: float) -> void:
	for car in get_nodes_in_group("film_car"):
		car.position.z += car.get_meta("way")*speed/FPS
		if car.position.z>-10: car.position.z = -780
		if car.position.z<-790: car.position.z = -14

func shots() -> void:
	await build()
	# The world streams around the player: bring them here, out of sight.
	player.set_physics_process(false);player.hide();player.global_position = AT+Vector3(0,2,60)
	var env: Environment = current_scene.get_world_3d().environment
	sky.set("current_time",17.35)
	for i in 30: await process_frame
	var fog := env.fog_density if env else 0.0
	print("fog ",fog," env ",env)
	order(0)
	await film("a_city",6.3,func(t,_s):
		traffic(12);aim(AT+Vector3(-240+150*glide(t),92+18*t,330-150*glide(t)),AT+Vector3(30,96,-420),44))
	await film("b_order",4.7,func(t,s):
		traffic(12);order(clampf((s-1.9)/2.4,0,1));aim(AT+Vector3(0,150+44*glide(t),-60-120*glide(t)),spire+Vector3(0,214+12*t,0),40))
	order(1);sky.set("current_time",17.6)
	var falling: Array = [];tall.sort_custom(func(a,b): return a.position.z>b.position.z)
	for tower in tall:
		if tower.position.z<-150 and tower.position.z>-300: falling.append(tower)
	for f in falling: dust.append(puff(f.position+Vector3(0,2,0),14,46,Color(.62,.56,.50),9))
	for x in [-14,14]: dust.append(puff(Vector3(x,5,-70),7,30,Color(.60,.55,.49),4))
	await film("c_quake",3.4,func(t,s):
		for d in dust: d.emitting = s>.3
		for i in falling.size():
			var f: Node3D = falling[i];var go := maxf(0.0,s-.5-i*.22);var side := -signf(f.position.x)
			f.rotation.z = -side*minf(go*go*.052,1.1);f.rotation.x = go*go*.012;f.position.y = 4-go*go*2.4
		aim(AT+Vector3(0,17.0,-34-8*t),AT+Vector3(0,46,-190),60);shake(.010*(1.0-.4*t)*minf(s*4,1),s))
	for f in falling: f.hide()
	for d in dust: d.emitting = false
	wave.show();wave.scale = Vector3(1.3,1.75,1.3);wave.rotation.y = 0
	var spray := puff(Vector3.ZERO,60,90,Color(.86,.92,.93),26);spray.reparent(wave,false);spray.emission_box_extents = Vector3(500,8,14);spray.position = Vector3(0,182,60);spray.emitting = true
	var burst := puff(Vector3(0,30,-90),36,120,Color(.88,.94,.95),34);burst.emission_box_extents = Vector3(130,10,20)
	for i in 40: await process_frame
	await film("d_wave",4.6,func(t,s):
		wave_mat.set_shader_parameter("clock",s)
		wave.position = Vector3(0,-6,lerpf(-1150,-200,pow(t,1.5)))
		burst.emitting = s>2.2;burst.position.z = wave.position.z+150
		for tower in tall:
			var close: float = wave.position.z+130-tower.position.z
			if close>0: tower.rotation.x = minf(close*.006,.9);tower.position.y = 4-close*.12
		aim(AT+Vector3(0,lerpf(74,60,t),40+20*t),AT+Vector3(0,lerpf(92,120,t),-420),62);shake(.006+.012*t,s))
