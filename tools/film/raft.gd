extends "res://tools/film/stage.gd"
## After the flood: the raft at dawn, Nova, build, hunt, dive, the machines and
## the survivor in the suit. The real survivor plays every part.
var home := Vector3.ZERO

func rest(frames: int) -> void:
	for i in frames: await physics_frame
func hold(at: Vector3,yaw: float) -> void:
	player.global_position = at;player.velocity = Vector3.ZERO;player.rotation.y = yaw
func isle(label: String) -> Node3D: return current_scene.find_child(label,true,false) as Node3D
func ground(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*30,at+Vector3.DOWN*30,1,[player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else at
func visit(place: Node3D,off: Vector3) -> Vector3:
	hold(place.global_position+off+Vector3.UP*6,0)
	for i in 500:
		player.velocity = Vector3.ZERO;player.global_position = place.global_position+off+Vector3.UP*6
		await physics_frame
		if i>30 and place.get("prepared")!=false: break
	var spot := ground(place.global_position+off);hold(spot+Vector3.UP*.95,0);await rest(60);return spot
func wants(names: Array) -> bool:
	return wanted.is_empty() or names.any(func(n: String) -> bool: return n in wanted)

func shots() -> void:
	var bag := root.get_node("Inventory");bag.unlimited = true;bag.unlock_all = true
	for tool in ["Building Hammer","Hammer","Spear","Wooden Spear"]: bag.add(tool,1)
	player.cam_mode = 1;player.call("_apply_camera_mode");await rest(30)
	home = player.global_position;var first := player.rotation.y
	for n in current_scene.find_children("*Nova*","Node3D",true,false): n.hide()
	var moves := player.get_node("SurvivorMoves")
	if wants(["e_raft","f_nova"]):
		sky.set("current_time",6.45);moves.toggle_sit();await rest(50)
		var h := player.global_position
		await film("e_raft",4.4,func(t: float,_s: float):
			var p := player.global_position;var a: float = -1.1+.5*t;var far := lerpf(13.0,5.2,glide(t))
			aim(p+Vector3(sin(a)*far,lerpf(4.6,1.5,glide(t)),cos(a)*far),p+Vector3(0,-.35,0),46))
		var nova: Node3D = load("res://scripts/nova_visual.gd").new();current_scene.add_child(nova)
		h = player.global_position;var front := -player.global_basis.z;var right := player.global_basis.x
		await film("f_nova",5.4,func(t: float,s: float):
			h = player.global_position
			var stop := h+front*1.05-right*.10+Vector3.UP*(.22+sin(s*1.9)*.04)
			nova.global_position = (stop+front*14+Vector3.UP*7+right*5).lerp(stop,glide(clampf(s/2.0,0,1)))
			nova.look_at(h+Vector3.UP*.18+right*.45*smoothstep(2.0,2.8,s)*(1.0-smoothstep(4.2,4.9,s)),Vector3.UP);nova.rotation.z = .12*sin(s*1.3);nova.mood("awake",smoothstep(.8,1.8,s));nova.mood("talk",(.35+.35*sin(s*17.0)*sin(s*7.3)) if s>2.3 and s<4.5 else 0.0);nova.mood("happy",smoothstep(4.3,4.8,s));nova.mood("blink",exp(-pow((s-3.4)/.06,2.0)));for f in nova.fans: f.rotation.y += 1.7
			aim(h+front*(.75-.15*t)+right*(2.05-.45*glide(t))+Vector3.UP*(.34),h+front*.50+Vector3.UP*.03,44))
		nova.queue_free()
		if moves.get("sitting")==true: moves.toggle_sit()
	if wants(["g_build"]):
		sky.set("current_time",9.5)
		var at := await visit(isle("ReefIsle"),Vector3(-6,0,13))
		var house := Node3D.new();current_scene.add_child(house);house.global_position = at+Vector3(0,.12,-5)
		var parts: Array = []
		for x in [-1.0,1.0]:
			for z in [-1.0,1.0]: parts.append(["modern_floor",Vector3(x,0,z),0.0]);
		for x in [-1.0,1.0]: parts.append(["modern_wall",Vector3(x,1.13,-2.0),0.0])
		for z in [-1.0,1.0]:
			parts.append(["modern_wall",Vector3(-2.0,1.13,z),PI/2]);parts.append(["glass_wall",Vector3(2.0,1.13,z),PI/2])
		for x in [-1.0,1.0]:
			for z in [-1.0,1.0]: parts.append(["modern_roof",Vector3(x,2.44,z),0.0])
		var made: Array = []
		for p in parts:
			var n: Node3D = load("res://scenes/%s.tscn"%p[0]).instantiate();house.add_child(n);n.position = p[1];n.rotation.y = p[2];made.append(n)
		hold(at+Vector3(.4,.95,-1.0),.35);moves.take_tool("Hammer");await rest(60)
		await film("g_build",1.5,func(t: float,_s: float):
			for i in made.size(): made[i].visible = t*1.15>float(i)/made.size()
			aim(at+Vector3(3.4-.7*t,1.7,2.0),at+Vector3(-.1,1.25,-3.4),58))
		house.queue_free()
	if wants(["h_hunt"]):
		sky.set("current_time",16.2)
		var at := await visit(isle("SpringIsle"),Vector3(3,0,16))
		var beast: Node3D
		for a: Node3D in get_nodes_in_group("huntable_animal"):
			if str(a.get("species"))=="Boar" and (beast==null or a.global_position.distance_to(at)<beast.global_position.distance_to(at)): beast = a
		moves.take_tool("Spear");await rest(20)
		if beast!=null: beast.set_physics_process(false);beast.global_position = ground(at+Vector3(1.6,0,-7));beast.rotation.y = 1.9
		await film("h_hunt",1.0,func(t: float,_s: float):
			hold(ground(at+Vector3(0,0,-1.6*t))+Vector3.UP*.93,-.25)
			aim(at+Vector3(-3.3,1.25,-2.4-.8*t),at+Vector3(1.0,.75,-3.2-.6*t),66))
	if wants(["i_dive"]):
		sky.set("current_time",11.0);root.get_node("GameSettings").quality = 1;root.get_node("GameSettings").changed.emit()
		var at := Vector3(140,-10,96);var world := get_first_node_in_group("underwater_world")
		hold(at,0)
		for i in 220:
			hold(at,0);await process_frame
			if i>12 and world.stream._pending.is_empty() and not world.stream._busy: break
		await film("i_dive",1.5,func(t: float,s: float):
			hold(at+Vector3(0,-.4*t,-2.6*s),0)
			aim(at+Vector3(2.6,.7,-4.6-1.2*s),at+Vector3(-.2,.0,-2.6*s-.2),58))
	if wants(["j_machines"]):
		sky.set("current_time",17.2)
		var place := isle("VolcanoIsle");var at := await visit(place,Vector3(0,0,17))
		var director := player.get_node("RobotDirector");var boss: Node3D = director.wake_titan("Cindermaw",place)
		player.set_physics_process(false);player.hide()
		for i in 400:
			await physics_frame
			if boss==null or not boss.arriving(): break
		boss.set_physics_process(false)
		var b := boss.global_position;var to := at-b;to.y = 0;to = to.normalized();var scouts: Array = []
		boss.look_at(b+to,Vector3.UP)
		for i in 5:
			var n: Node3D = load("res://scripts/robot_visual.gd").skimmer();n.scale = Vector3.ONE*1.6;current_scene.add_child(n);scouts.append(n)
		await film("j_machines",2.2,func(t: float,s: float):
			for i in scouts.size():
				var across := to.cross(Vector3.UP)*((i-2)*4.4)
				scouts[i].global_position = b+across+Vector3.UP*(8.5+absf(i-2)*1.3+sin(s*2+i)*.3)+to*(-16+17*t)
				scouts[i].look_at(scouts[i].global_position+to,Vector3.UP)
				scouts[i].get_node("RotorL").rotation.y += 2;scouts[i].get_node("RotorR").rotation.y -= 2
			var wide: Node3D = boss.visual
			var stand: Dictionary = wide.stand();stand.back = Vector3(-.30-.10*sin(s*1.6),.22*sin(s*1.1),0);stand.look = Vector3(.10,-.2*sin(s*1.1),0)
			wide.pose(stand);wide.run_tools(1.0/FPS);wide.spin = 1.4
			aim(ground(b+to*(12.5-2.5*t)+to.cross(Vector3.UP)*2.5)+Vector3.UP*.75,b+Vector3.UP*4.6,56);shake(.004,s))
		for n in scouts: n.queue_free()
		boss.queue_free();player.show();player.set_physics_process(true)
	if wants(["k_hero"]):
		sky.set("current_time",17.3);bag.add("Exo Suit",1)
		var suit := player.get_node("ExoSuit");hold(home+Vector3(40,9,60),0);player.set("active_item","");if not suit.worn: suit.toggle()
		suit.flying = true
		for i in 60: suit._air = 1.0;suit.flying = true;hold(home+Vector3(40,9,60),0);await physics_frame
		await film("k_hero",3.4,func(t: float,s: float):
			suit._air = 1.0;suit.flying = true;hold(home+Vector3(40,9+1.2*glide(t)+sin(s*2)*.08,60),0)
			var p := player.global_position;var a := PI+.75-.75*glide(t);var far := lerpf(6.5,2.9,glide(t))
			aim(p+Vector3(sin(a)*far,.25+.35*t,cos(a)*far),p+Vector3(0,.15,0),46))
	if wants(["l_home"]):
		# The film closes where the game opens: the survivor's own eyes at dawn.
		sky.set("current_time",6.25)
		var suit := player.get_node("ExoSuit");if suit.worn: suit.toggle()
		player.set("active_item","");hold(home,first);await rest(60)
		player.cam_mode = 0;player.call("_apply_camera_mode");await rest(20)
		var eyes: Camera3D = player.camera;var pal: Node3D = load("res://scripts/nova_visual.gd").new();current_scene.add_child(pal)
		await film("l_home",5.6,func(t: float,s: float):
			var g := glide(clampf(t*1.12,0,1));var e := eyes.global_transform;var ahead := -e.basis.z
			player.visible = false
			var from := e.origin+Vector3.UP*(2.6*(1.0-g))-ahead*(3.4*(1.0-g))
			cam.global_transform = e;cam.fov = lerpf(50.0,eyes.fov,g);cam.global_position = from
			cam.rotate_object_local(Vector3.RIGHT,-.34*(1.0-g))
			var stay := e.origin+ahead*1.55+e.basis.x*(.62-.12*sin(s*.7))+Vector3.UP*(.02+sin(s*1.9)*.04)
			pal.global_position = stay;pal.look_at(e.origin.lerp(e.origin+ahead*40.0,smoothstep(.55,.8,t)),Vector3.UP)
			for f in pal.fans: f.rotation.y += 1.7)
		pal.queue_free()
