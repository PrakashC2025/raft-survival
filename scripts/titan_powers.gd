extends Node3D
## What each boss machine does with its own hardware. titan_boss.gd runs the
## fight and calls run() while one of these acts is on. Every power is shown
## first (a raised weapon, a circle, a sweep of light), and every one can be
## beaten: jump what runs along the ground, step out of a circle or an aimed
## line, stand behind a wall against anything that flies.
## All nodes here are made once and reused, so a fight allocates nothing big.
const CONTACT := preload("res://scripts/contact_audio.gd")
const STREAM := preload("res://shaders/boss_stream.gdshader")
const MARK := preload("res://shaders/boss_mark.gdshader")
const GRAIN := preload("res://textures/salvage/steel_arm.jpg")
## act: [title, what to do about it, seconds shown]
const WORDS := {
	"claw":["CLAW","STEP ASIDE BEFORE IT SHUTS",1.2],"jet":["WATER CANNON","GET BEHIND A WALL",1.4],"mines":["DEPTH CHARGES","LEAVE THE CIRCLES",1.4],"spin":["IT SPINS","BACK AWAY OR JUMP",1.3],
	"cannons":["SHOULDER CANNONS","KEEP MOVING · USE A WALL",1.3],"leap":["IT LEAPS","LEAVE THE CIRCLE, THEN JUMP",1.4],"gore":["HORNS","STEP ASIDE",1.0],
	"drill":["DRILL","IT COMES UP UNDER YOU · KEEP MOVING",1.5],"flame":["FLAME THROWER","RUN ROUND IT · USE A WALL",1.3],"slag":["MOLTEN SLAG","DO NOT STAND IN IT",1.4],"vent":["FURNACE VENTS","GET AWAY FROM IT",1.3],
	"salvo":["MISSILES","LEAVE THE CIRCLES",1.5],"frost":["FROST CANNON","GET BEHIND A WALL",1.3],"icebomb":["ICE BOMBS","LEAVE THE CIRCLES · THEY SLOW YOU",1.4],"nova":["COLD WAVE","JUMP OVER IT",1.2],
	"saw":["SAW","JUMP AS IT PASSES",1.2],"sawrun":["GROUND SAW","STEP ASIDE · IT COMES BACK",1.4],"grapple":["GRAPPLE","STEP ASIDE OR USE A WALL",1.3],
	"combo":["BLADE","STEP BACK · JUMP THE LAST ONE",1.2],"bash":["SHIELD RUSH","STEP ASIDE",1.1],"drones":["DRONES","SHOOT THEM DOWN",1.4],"orbital":["ORBITAL BEAM","KEEP RUNNING",1.5],"crescent":["ENERGY WAVE","JUMP OVER IT",1.2],
}
const BLOWS := 16
var titan: Node3D
var player: CharacterBody3D
var director: Node
var held := false                 # the claw has the survivor
var tries := 0                    # taps on BREAK FREE
var _marks: Array[Dictionary] = []
var _streams: Array[Dictionary] = []
var _runners: Array[Dictionary] = []
var _shells: Array[Dictionary] = []
var _pools: Array[Dictionary] = []
var _aim := Vector3.ZERO
var _way := Vector3.FORWARD
var _spot := Vector3.ZERO
var _from := Vector3.ZERO
var _tick := 0.0
var _sound_wait := 0.0
var _query := PhysicsRayQueryParameters3D.new()

func setup(owner_titan: Node3D) -> void:
	name = "Powers";top_level = true;titan = owner_titan;player = titan.player;director = titan.director
	var tint: Color = titan.spec().fire
	var flat := PlaneMesh.new();flat.size = Vector2(2,2)
	var paint := ShaderMaterial.new();paint.shader = MARK;paint.set_shader_parameter("tint",Color(1.0,.30,.08).lerp(tint,.35));paint.render_priority = 1
	for index in BLOWS: _marks.append({"node":_node(flat,paint),"left":0.0,"time":1.0})
	for index in 2:
		var tube := CylinderMesh.new();tube.top_radius = 1.0;tube.bottom_radius = .32;tube.height = 1.0;tube.radial_segments = 14;tube.rings = 1;tube.cap_top = false;tube.cap_bottom = false
		var skin := ShaderMaterial.new();skin.shader = STREAM;skin.set_shader_parameter("noise",GRAIN)
		_streams.append({"node":_node(tube,skin),"skin":skin,"on":false})
	# Waves are arcs of light, the ground saw is the saw itself.
	var arc := _arc_mesh();var light := StandardMaterial3D.new();light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.albedo_color = Color(tint,.85);light.cull_mode = BaseMaterial3D.CULL_DISABLED;light.vertex_color_use_as_albedo = true
	for index in 4: _runners.append({"node":_node(arc,light),"live":false})
	if titan.visual.tools.has("Saw"): _runners.append({"node":_node((titan.visual.tools.Saw as MeshInstance3D).mesh,titan.visual.material),"live":false,"saw":true})
	var hull := CapsuleMesh.new();hull.radius = .34;hull.height = 1.05;hull.radial_segments = 14;hull.rings = 4
	var shell := StandardMaterial3D.new();shell.albedo_color = Color(.10,.11,.12);shell.metallic = .6;shell.roughness = .45;shell.emission_enabled = true;shell.emission = tint;shell.emission_energy_multiplier = .35
	for index in 7: _shells.append({"node":_node(hull,shell),"live":false})
	var disc := CylinderMesh.new();disc.top_radius = 1.0;disc.bottom_radius = 1.12;disc.height = .08;disc.radial_segments = 22;disc.rings = 1
	var hot := ShaderMaterial.new();hot.shader = preload("res://shaders/titan_spike.gdshader")
	hot.set_shader_parameter("stone_map",preload("res://textures/island/rock_diff.jpg"));hot.set_shader_parameter("tint",Color(.25,.10,.05));hot.set_shader_parameter("glow",Color(1.0,.30,.05));hot.set_shader_parameter("rough",.8)
	if titan.species=="Cindermaw":
		for index in 5: _pools.append({"node":_node(disc,hot),"left":0.0})

func _node(mesh: Mesh, skin: Material) -> MeshInstance3D:
	var made := MeshInstance3D.new();made.mesh = mesh;made.material_override = skin;made.visible = false;made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(made);return made

## A bow of light 3.4 m wide standing on the ground, thin at its ends.
static func _arc_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for step in 14:
		for corner in [[step,0],[step+1,0],[step+1,1],[step,0],[step+1,1],[step,1]]:
			var u: float = corner[0]/14.0*2.0-1.0;var high := .95*(1.0-u*u)+.02
			tool.set_color(Color(1,1,1,(1.0 if corner[1]==0 else .15)*(1.0-u*u*.6)))
			tool.add_vertex(Vector3(u*1.7,high*corner[1],u*u*.75-(.30 if corner[1]==1 else 0.0)))
	return tool.commit()

# ---------------------------------------------------------------- small tools
func _play(bank: String, volume: float, at: Vector3) -> void: player.call("play_world_sfx",CONTACT.pick(bank),volume,at)
func _body() -> Vector3: return player.global_position
func _far() -> float: return Vector2(_body().x-titan.global_position.x,_body().z-titan.global_position.z).length()
func _riding() -> bool: return titan.rider().active and not held
func _local(at: Vector3) -> Vector3: return titan.to_local(at)/titan.size

## The first solid thing between two points; the survivor and the boss itself do not count.
func _wall(from: Vector3, to: Vector3) -> Dictionary:
	_query.from = from;_query.to = to;_query.collision_mask = 1;_query.exclude = titan.blind_rids()
	return player.get_world_3d().direct_space_state.intersect_ray(_query)

func circle(at: Vector3, radius: float, wait: float) -> void:
	var pick := _marks[0]
	for entry in _marks:
		if entry.left<pick.left: pick = entry
	pick.left = wait;pick.time = maxf(wait,.05)
	var node := pick.node as MeshInstance3D
	# It lies on the slope, not in it.
	var hit := _wall(at+Vector3.UP*2.0,at+Vector3.DOWN*2.0);var up := Vector3.UP if hit.is_empty() or Vector3(hit.normal).y<.7 else Vector3(hit.normal)
	var side := up.cross(Vector3.BACK).normalized()
	node.global_transform = Transform3D(Basis(side*radius,up,side.cross(up)*radius),(at if hit.is_empty() else Vector3(hit.position))+up*.16);node.visible = true
	node.set_instance_shader_parameter("fill",0.0);node.set_instance_shader_parameter("shown",1.0)

func _throw(from: Vector3, goal: Vector3, seconds: float, kind: String) -> void:
	for entry in _shells:
		if entry.live: continue
		var y: float = titan._ground(goal)
		if y==-INF: return
		goal.y = y+.25
		entry.live = true;entry.kind = kind;entry.left = seconds;entry.at = goal;entry.fuse = 0.0
		entry.velocity = (goal-from)/seconds+Vector3.UP*4.9*seconds
		var node := entry.node as MeshInstance3D;node.visible = true;node.global_position = from
		circle(goal,2.5 if kind=="mine" else 1.9,seconds+(.9 if kind=="mine" else 0.0));return

func _send(kind: String, from: Vector3, way: Vector3, speed: float, reach: float, damage: float) -> void:
	for entry in _runners:
		if entry.live or entry.has("saw")!=(kind=="saw"): continue
		entry.live = true;entry.way = way;entry.speed = speed;entry.left = reach;entry.damage = damage;entry.hit = false;entry.back = kind=="saw";entry.reach = reach
		var node := entry.node as MeshInstance3D;node.global_position = from;node.visible = true
		node.global_basis = Basis(way.cross(Vector3.UP).normalized(),Vector3.UP,-way).orthonormalized()*Basis.from_scale(Vector3.ONE*(1.0 if kind=="saw" else 1.35))
		return

## Points a stream from a muzzle along a direction. Walls stop it. Returns true
## when the survivor stands in it.
func stream(index: int, from: Vector3, way: Vector3, reach: float, wide: float, look: Array, thick: float = 1.0) -> bool:
	var entry := _streams[index];var node := entry.node as MeshInstance3D
	var hit := _wall(from,from+way*reach);var long := reach
	if not hit.is_empty(): long = from.distance_to(hit.position);_scatter(hit.position,Vector3(hit.normal),look[0])
	else: _scatter(from+way*long,-way,look[0])
	var side := way.cross(Vector3.UP if absf(way.y)<.95 else Vector3.RIGHT).normalized()
	node.global_transform = Transform3D(Basis(side*wide,way*long,side.cross(way)*wide),from+way*long*.5);node.visible = true
	if not entry.on:
		entry.on = true;var skin := entry.skin as ShaderMaterial
		for pair in [["tint",look[1]],["heart",look[2]],["ragged",look[3]],["speed",look[4]],["solid",thick]]: skin.set_shader_parameter(pair[0],pair[1])
	(entry.skin as ShaderMaterial).set_shader_parameter("long_",long)
	var to := _body()-from;var along := clampf(to.dot(way),0.0,long)
	return to.distance_to(way*along)<lerpf(wide*.35,wide,along/reach)+.42 and along<long-.05 or to.length()<long+.3 and to.distance_to(way*along)<.5
func still(index: int = -1) -> void:
	for at in _streams.size():
		if index<0 or index==at: _streams[at].on = false;(_streams[at].node as MeshInstance3D).visible = false

const WATER := ["water",Color(.55,.80,.92),Color(.92,.98,1.0),.75,4.5]
const FLAME := ["flame",Color(1.0,.34,.05),Color(1.0,.86,.45),1.0,3.2]
const FROST := ["frost",Color(.50,.80,1.0),Color(.96,1.0,1.0),.55,3.8]
const BEAM := ["beam",Color(1.0,.12,.08),Color(1.0,.85,.75),.15,6.0]
func _scatter(at: Vector3, out: Vector3, kind: String) -> void:
	if _tick>0.0: return
	_tick = .13
	match kind:
		"water": director.effects.surfaces.splash(at,out*-7.0,.35,false,1.6)
		"flame": director.effects.dust(at,.8);director.effects.flare_light(at,FLAME[1],2.4,.16)
		"beam": director.effects.explosion(at,.55)
		_: director.effects.dust(at,.6)

## Sound of a lasting weapon, repeated as long as it runs.
func _hum(bank: String, at: Vector3, delta: float, every: float, volume: float = 0.0) -> void:
	_sound_wait -= delta
	if _sound_wait<=0.0: _sound_wait = every;_play(bank,volume,at)

func _hurt(damage: float, push: Vector3) -> void:
	if not titan.dying: titan._hit_player(damage,push)
func chill(seconds: float) -> void:
	if titan.rider().chilled<=0.0: titan._say("FROZEN LEGS","YOU ARE SLOW FOR A MOMENT",1.2)
	titan.rider().chilled = maxf(titan.rider().chilled,seconds)

# ------------------------------------------------------------ what keeps going
func _physics_process(delta: float) -> void:
	if not is_instance_valid(titan) or not is_instance_valid(player): return
	_tick = maxf(0.0,_tick-delta)
	for entry in _marks:
		if entry.left<=-.12: continue
		entry.left -= delta
		var node := entry.node as MeshInstance3D
		if entry.left<=-.12: node.visible = false
		else: node.set_instance_shader_parameter("fill",clampf(1.0-entry.left/entry.time,0,1));node.set_instance_shader_parameter("shown",clampf(1.0+entry.left/.12,0,1))
	_fly_shells(delta);_run_runners(delta);_burn_pools(delta)

func _fly_shells(delta: float) -> void:
	for entry in _shells:
		if not entry.live: continue
		var node := entry.node as MeshInstance3D
		entry.left -= delta
		if entry.left>0.0:
			var was := node.global_position
			entry.velocity += Vector3.DOWN*9.8*delta;node.global_position += entry.velocity*delta;node.rotate_object_local(Vector3.RIGHT,delta*5.0)
			var hit := _wall(was,node.global_position)
			if hit.is_empty() or was.y>node.global_position.y and Vector3(hit.normal).y>.6: continue
			entry.at = hit.position;entry.left = 0.0
		if entry.kind=="mine" and entry.fuse<.9:
			node.global_position = entry.at
			if int(entry.fuse/.18)!=int((entry.fuse+delta)/.18): _play("boss_beep",-4.0,entry.at)
			entry.fuse += delta;continue
		entry.live = false;node.visible = false
		var at: Vector3 = entry.at
		if entry.kind=="mine":
			director.explosion(at,1.3);director.effects.surfaces.splash(at,Vector3.DOWN*10.0,1.1,false,4.0);titan._smash_cover(at,1.6);_blast(at,2.6,15.0)
		elif entry.kind=="ice":
			for index in 3: director.effects.dust(at+Vector3(cos(index*2.1),.3,sin(index*2.1))*.9,1.6)
			director.effects.ring(at+Vector3.UP*.15,.3,2.6,.45,FROST[1]);director.effects.sparks(at,Vector3.UP,16,FROST[2]);_play("boss_frost",2.0,at);titan._smash_cover(at,1.2)
			if _blast(at,2.1,8.0): chill(2.4)
		else:
			director.explosion(at,.8);_blast(at,1.9,9.0);_pool(at,1.8,7.0)

func _blast(at: Vector3, radius: float, damage: float) -> bool:
	var far := _body().distance_to(at)
	if far>radius+.6 or _riding(): return false
	if far>1.2 and not _wall(at+Vector3.UP*.7,_body()).is_empty(): return false
	_hurt(damage*(1.0-.4*far/radius),(_body()-at).normalized()*4.5+Vector3.UP*4.0);return true

func _pool(at: Vector3, radius: float, seconds: float) -> void:
	if preload("res://scripts/fire_place.gd").under_water(director.get_tree(),at+Vector3.UP*.1): return      # the sea cools it at once
	for entry in _pools:
		if entry.left>0.0: continue
		entry.left = seconds;entry.radius = radius
		(entry.node as MeshInstance3D).global_transform = Transform3D(Basis.from_scale(Vector3(radius,1,radius)),at-Vector3.UP*.22);(entry.node as MeshInstance3D).visible = true;return
func _burn_pools(delta: float) -> void:
	for entry in _pools:
		if entry.left<=0.0: continue
		entry.left -= delta;entry["bite"] = maxf(0.0,float(entry.get("bite",0.0))-delta)
		var node := entry.node as MeshInstance3D;var size := float(entry.radius)*clampf(entry.left/1.2,.05,1.0)
		node.scale = Vector3(size,1,size)
		if entry.left<=0.0: node.visible = false;continue
		var to := _body()-node.global_position
		if entry.bite<=0.0 and Vector2(to.x,to.z).length()<size and player.is_on_floor() and to.y<1.8: entry.bite = .8;_hurt(6.0,Vector3.UP*3.0)

func _run_runners(delta: float) -> void:
	for entry in _runners:
		if not entry.live: continue
		var node := entry.node as MeshInstance3D;var saw: bool = entry.has("saw")
		entry.left -= entry.speed*delta
		var next: Vector3 = node.global_position+entry.way*entry.speed*delta
		var y: float = titan._ground(next)
		var lift := .75 if saw else .05
		var hit := _wall(node.global_position+Vector3.UP*(.2 if saw else .8),next+entry.way*.6+Vector3.UP*(.2 if saw else .8))
		var wall: bool = not hit.is_empty() and absf(Vector3(hit.normal).y)<.6
		if wall: titan._smash_cover(hit.position,1.3);director.effects.sparks(hit.position,hit.normal,12,titan.spec().fire);_play("boss_clang",0.0,hit.position)
		if y==-INF or absf(y+lift-next.y)>2.2 or wall or entry.left<=0.0:
			if saw and entry.back:
				entry.back = false;entry.hit = false;entry.left = 60.0
			elif not saw or not entry.back and entry.left<=0.0: entry.live = false;node.visible = false;continue
		if saw and not entry.back:
			var home: Vector3 = titan.visual.muzzle("right")-node.global_position
			if home.length()<1.6*titan.size+1.0: entry.live = false;node.visible = false;continue
			entry.way = Vector3(home.x,0,home.z).normalized();next = node.global_position+entry.way*entry.speed*delta;y = titan._ground(next)
			if y==-INF: y = next.y-lift
		node.global_position = Vector3(next.x,lerpf(node.global_position.y,y+lift,1.0-exp(-14.0*delta)),next.z)
		if saw:
			node.rotate_object_local(Vector3.RIGHT,-16.0*delta)
			if _tick<=0.0: _tick = .09;director.effects.sparks(Vector3(next.x,y+.1,next.z),Vector3.UP-entry.way,5,Color(1,.8,.4))
			_hum("boss_saw",node.global_position,delta,.55,-3.0)
		elif _tick<=0.0: _tick = .12;director.effects.dust(node.global_position,.6)
		var to := _body()-node.global_position;var ahead := absf(to.dot(entry.way));var aside := absf(to.dot(entry.way.cross(Vector3.UP)))
		if not entry.hit and not _riding() and ahead<.8 and aside<(1.0 if saw else 2.2) and player.global_position.y-.9<y+(.95 if saw else .75):
			entry.hit = true;_hurt(entry.damage,entry.way*5.0+Vector3.UP*4.0)

# --------------------------------------------------------------- one power
func begin(act: String) -> void:
	still();_way = -titan.global_basis.z;_aim = _body();_from = titan.global_position;_spot = _body();_sound_wait = 0.0
	titan.visual.pointing[0] = 0.0;titan.visual.pointing[1] = 0.0;titan.visual.spin = 0.0;titan.visual.jaw = .25
	match act:
		"drill","saw","sawrun": titan.visual.spin = 2.2;_play("boss_drill" if act=="drill" else "boss_saw",0.0,titan.visual.muzzle("right"))
		"jet": _play("boss_hydraulic",0.0,titan.visual.muzzle("left"))
		"frost","orbital","combo","crescent","cannons": _play("boss_power_up",0.0,titan.head_at())
		"vent","nova": _play("boss_steam",0.0,titan.global_position+Vector3.UP*2.0)
		"claw","grapple","bash","gore","leap","spin","mines","slag","icebomb","salvo","drones","flame": _play("boss_hydraulic",2.0,titan.head_at())
func end() -> void:
	still();titan.visual.pointing[0] = 0.0;titan.visual.pointing[1] = 0.0;titan.visual.spin = 0.0;titan.visual.jaw = .25
	if titan.visual.tools.has("Saw"): (titan.visual.tools.Saw as Node3D).visible = true
	if held: drop(Vector3.UP*2.0)

func hide_all() -> void:
	for entry in _marks: entry.left = -1.0
	for entry in _runners+_shells: entry.live = false
	for entry in _pools: entry.left = 0.0
	for node in get_children(): (node as Node3D).visible = false

func _look(at: Vector3, rate: float, delta: float) -> void: titan._face(at,rate,delta)
func _point(arm: int, at: Vector3, share: float) -> void:
	titan.visual.point_at[arm] = _local(at);titan.visual.pointing[arm] = share

## One frame of an act: changes the pose and returns how fast the body follows.
func run(act: String, t: float, delta: float, pose: Dictionary) -> float:
	match act:
		"claw": return _claw(t,delta,pose)
		"jet": return _aimed(t,delta,pose,0,"left",WATER,"boss_water",2.3,15.0,.95)
		"flame": return _aimed(t,delta,pose,0,"left",FLAME,"boss_flame",2.6,9.0,1.35)
		"frost": return _aimed(t,delta,pose,1,"right",FROST,"boss_frost",2.3,19.0,.55)
		"spin": return _spin(t,delta,pose)
		"mines","slag","icebomb": return _lob(act,t,delta,pose)
		"cannons": return _cannons(t,delta,pose)
		"leap": return _leap(t,delta,pose)
		"gore","bash": return _rush(act,t,delta,pose)
		"drill": return _drill(t,delta,pose)
		"vent","nova": return _wave(act,t,delta,pose)
		"salvo": return _salvo(t,delta,pose)
		"saw": return _saw(t,delta,pose)
		"sawrun","crescent": return _runner(act,t,delta,pose)
		"grapple": return _grapple(t,delta,pose)
		"combo": return _combo(t,delta,pose)
		"drones": return _drones(t,delta,pose)
		"orbital": return _orbital(t,delta,pose)
	titan._calm(1.0);return 5.0

func _hands(pose: Dictionary, left: Vector3, right: Vector3) -> void: pose.hands[0] = left;pose.hands[1] = right

# Reefback --------------------------------------------------------------------
func _claw(t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = .95/titan.quick()
	if held: return _hold(delta,pose)
	if t<ready:
		_look(_body(),2.0,delta);_aim = _body();titan.visual.jaw = 1.05
		_hands(pose,Vector3(-2.35,3.0,-1.4),Vector3(2.9,4.4,-.2));pose.back = Vector3(-.15,-.35,0);return 5.0
	if t<ready+.42:
		_point(1,_aim,1.0);pose.back = Vector3(-.55,.2,0)
		titan._advance(-titan.global_basis.z,4.5*titan.size,delta)
		titan.visual.jaw = 1.05
		if titan._done==0 and t>ready+.20:
			var grip: Vector3 = titan.visual.muzzle("right")
			if grip.distance_to(_body())<1.75*titan.size and not _riding() and _wall(grip,_body()).is_empty(): titan._done = 1;_grab();return 14.0
		return 15.0
	if titan._done==0:
		titan._done = 2;titan.visual.jaw = 0.0;_play("boss_clang",2.0,titan.visual.muzzle("right"));titan._smash_cover(titan.visual.muzzle("right"),1.6);director.effects.sparks(titan.visual.muzzle("right"),Vector3.UP,14)
	_point(1,_aim,1.0)
	if t>ready+.95: titan._recover(1.5)
	return 10.0

func _grab() -> void:
	held = true;tries = 0;titan.visual.jaw = .32;_play("boss_clang",2.0,_body());director.shake(.8);_hurt(7.0,Vector3.ZERO)
	titan.rider().grabbed(titan,func() -> Vector3: return titan.visual.muzzle("right"))
	titan._say("IT HAS YOU","TAP BREAK FREE",2.0);titan._t = 0.0
func _hold(delta: float, pose: Dictionary) -> float:
	titan.visual.jaw = .32;titan.visual.pointing[1] = move_toward(titan.visual.pointing[1],0.0,delta*4.0)
	_hands(pose,Vector3(-2.35,2.6,-1.6),Vector3(1.6,5.2+sin(titan._age*17.0)*.25,-2.6));pose.back = Vector3(-.1,sin(titan._age*5.0)*.15,0)
	if tries>=5: drop(titan.global_basis.x*4.0+Vector3.UP*3.0);titan._say("YOU BROKE FREE","STRIKE WHILE IT REELS",1.6);titan._glitch(1.4);return 9.0
	if titan._t>2.6: drop(-titan.global_basis.z*8.0+Vector3.UP*5.0);_hurt(11.0,-titan.global_basis.z*8.0+Vector3.UP*5.0);titan._recover(1.0)
	return 8.0
func drop(push: Vector3) -> void:
	held = false
	if titan.rider().active: titan.rider()._release(push)

## A weapon arm that follows the survivor more slowly than he can run.
func _aimed(t: float, delta: float, pose: Dictionary, arm: int, mouth: String, look: Array, sound: String, seconds: float, reach: float, rate: float) -> float:
	var ready: float = 1.0/titan.quick();var body := _body()+Vector3.DOWN*.1
	if t<ready:
		_look(body,1.7,delta);_spot = body+titan.global_basis.x*(1.0 if arm==1 else -1.0)*3.2;_point(arm,_spot,smoothstep(.15,.8,t/ready))
		var tip: Vector3 = titan.visual.muzzle(mouth)
		if _tick<=0.0: _tick = .10;director.effects.flare_light(tip,look[1],2.5*t/ready,.12)
		return 6.0
	if t<ready+seconds:
		# The aim swings toward him at a fixed speed: walk on and it stays behind.
		var to: Vector3 = body-_spot;_spot += to.limit_length((3.4+titan.tier*.45)*delta);_look(_spot,rate,delta);_point(arm,_spot,1.0)
		var from: Vector3 = titan.visual.muzzle(mouth)
		_hum(sound,from,delta,.62,1.0)
		var struck := stream(0,from,(_spot-from).normalized(),reach*maxf(1.0,titan.size),.75 if arm==0 else .42,look,.9)
		titan._bite = maxf(0.0,titan._bite-delta)
		if struck and titan._bite<=0.0 and not _riding():
			titan._bite = .45
			match str(look[0]):
				"water": _hurt(5.0,(body-titan.global_position).normalized()*Vector3(1,0,1)*8.5+Vector3.UP*2.0)
				"flame": _hurt(7.5,Vector3.UP*1.5)
				_: _hurt(5.0,Vector3.ZERO);chill(2.4)
		return 12.0
	still();titan.visual.pointing[arm] = move_toward(titan.visual.pointing[arm],0.0,delta*2.5)
	if t>ready+seconds+.35: titan._recover(1.3)
	return 6.0

func _spin(t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = .95/titan.quick()
	if t<ready: _look(_body(),1.6,delta);_hands(pose,Vector3(-4.0,2.6,.8),Vector3(4.0,2.6,.8));pose.back = Vector3(-.4,-.5*t,0);return 6.0
	if t<ready+1.7:
		var turn := sin(clampf((t-ready)/1.7,0,1)*PI)*TAU*1.25
		titan.rotation.y += turn*delta
		_hands(pose,Vector3(-4.4,1.35,-.8),Vector3(4.4,1.35,-.8))
		var to := _body()-titan.global_position;to.y = 0
		titan._advance(to.normalized(),1.9*titan.size,delta)
		_hum("boss_saw",titan.global_position,delta,.6,-6.0)
		if _tick<=0.0: _tick = .14;director.effects.dust(titan.visual.muzzle("right"),1.2)
		titan._bite = maxf(0.0,titan._bite-delta)
		if titan._bite<=0.0 and _far()<4.7*titan.size and player.is_on_floor() and not _riding(): titan._bite = .9;_hurt(12.0,to.normalized()*8.0+Vector3.UP*4.0)
		titan._smash_cover(titan.global_position+to.normalized()*3.0,1.6)
		return 12.0
	if t>ready+1.9: titan._say("IT IS DIZZY","STRIKE NOW",1.4);titan._recover(2.0)
	return 5.0

func _lob(act: String, t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = .8/titan.quick();var count: int = 3+titan.tier
	_look(_body(),1.3,delta);_hands(pose,Vector3(-2.9,3.6,-.4),Vector3(2.9,3.6,-.4));pose.back = Vector3(.02,0,0);pose.hip.y -= .25*sin(t*9.0)*float(t<ready)
	if titan._done<count and t>ready+titan._done*.32:
		var turn: float = titan._done*TAU/maxf(1.0,count-1.0);var goal := _body()+player.velocity*Vector3(1,0,1)*.5
		if titan._done>0: goal += Vector3(cos(turn),0,sin(turn))*3.4
		titan._done += 1
		var from: Vector3 = titan.visual.torso.to_global(Vector3(-1.1 if titan._done%2==0 else 1.1,2.4,1.5))
		_throw(from,goal,1.25,"mine" if act=="mines" else "ice" if act=="icebomb" else "slag");_play("boss_launch",0.0,from);director.effects.dust(from,1.0);director.effects.flare_light(from,titan.spec().fire,2.5,.12)
	if t>ready+count*.32+.9: titan._recover(1.0)
	return 6.0

# Drifthorn -------------------------------------------------------------------
func _cannons(t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = .95/titan.quick();var rounds: int = 8+titan.tier*4
	pose.back = Vector3(-.42,0,0);pose.hip = Vector3(0,3.5,.3);pose.look = Vector3(.3,0,0);_hands(pose,Vector3(-2.2,1.6,-2.2),Vector3(2.2,1.6,-2.2))
	if t<ready:
		_look(_body(),2.4,delta)
		if _tick<=0.0: _tick = .10;director.effects.flare_light(titan.visual.muzzle("cannon_left" if int(t*20.0)%2==0 else "cannon_right"),titan.spec().fire,3.0*t,.10)
		return 6.0
	_look(_body(),.9,delta)
	# Bursts of four with a breath between them: time to change direction.
	if titan._done<rounds and t>ready+titan._done*.13+floorf(titan._done/4.0)*.42:
		var from: Vector3 = titan.visual.muzzle("cannon_left" if titan._done%2==0 else "cannon_right")
		if titan._done%4==0: _aim = _body()+player.velocity*Vector3(1,0,1)*(from.distance_to(_body())/26.0)*.8
		titan._done += 1
		var way := (_aim+Vector3(randf_range(-.5,.5),randf_range(-.25,.35),randf_range(-.5,.5))-from).normalized()
		director.effects.bolt(from,way*26.0,6.0*float(titan.spec().harm),1.7);director.effects.flare_light(from,titan.spec().fire,3.0,.07);_play("boss_cannon",-1.0,from);director.shake(.12)
	if t>ready+rounds*.13+rounds/4.0*.42+.3: titan._recover(1.2)
	return 9.0

func _leap(t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = 1.0/titan.quick()
	if t<ready:
		_look(_body(),2.2,delta);pose.hip = Vector3(0,2.5,.4);pose.back = Vector3(-.65,0,0);_hands(pose,Vector3(-2.4,1.3,.4),Vector3(2.4,1.3,.4))
		if titan._done==0:
			_from = titan.global_position;var to := _body()-_from;to.y = 0;_spot = _from+to.limit_length(13.0)
			if Vector2(_spot.x-titan.home.x,_spot.z-titan.home.z).length()>titan.roam: _spot = titan.home+(_spot-titan.home).limit_length(titan.roam-.5)
			var y: float = titan._ground(_spot)
			if y==-INF or y<director.effects.surfaces.height(_spot)-.3 or absf(y-_from.y)>3.0: titan._start("charge");return 5.0
			_spot.y = y
			if t>.35/titan.quick(): titan._done = 1;circle(_spot,4.0*titan.size,ready-t+.85)
		return 6.0
	var u := clampf((t-ready)/.85,0.0,1.0)
	if titan._done==1:
		if u==0.0: _play("boss_launch",3.0,_from)
		titan.global_position = _from.lerp(_spot,u)+Vector3.UP*sin(u*PI)*5.2
		pose.hip = Vector3(0,3.4,.2);pose.feet = [Vector3(-.9,.7,.5),Vector3(.9,.7,.3)];_hands(pose,Vector3(-2.6,5.0-u*3.0,-1.6),Vector3(2.6,5.0-u*3.0,-1.6));pose.back = Vector3(-.45,0,0)
		if u>=1.0: titan._done = 2;titan.global_position = _spot;titan._shockwave(_spot,5.4*titan.size,17.0)
		return 14.0
	pose.hip = Vector3(0,2.6,.2);pose.back = Vector3(-.7,0,0);_hands(pose,Vector3(-1.9,.9,-2.6),Vector3(1.9,.9,-2.6))
	if t>ready+1.4: titan._recover(1.6)
	return 14.0

## Horns or shield first: a short straight run, then an upward blow.
func _rush(act: String, t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = maxf(.70,(.90 if act=="gore" else .95)/titan.quick())
	var shield := act=="bash"
	if t<ready:
		_look(_body(),2.6,delta);_way = -titan.global_basis.z
		pose.back = Vector3(-.75 if not shield else -.4,.0 if not shield else -.5,0);pose.hip = Vector3(0,3.3,.6)
		_hands(pose,Vector3(-1.6,2.0,.2) if not shield else Vector3(-.3,3.6,-1.6),Vector3(1.6,2.0,.2));return 7.0
	if t<ready+.50:
		if shield: _hands(pose,Vector3(.1,3.4,-3.4),Vector3(2.4,3.0,.4))
		pose.back = Vector3(-.7,.25 if shield else 0.0,0);pose.look = Vector3(-.2,0,0)
		titan._step(pose,11.0*titan.size,delta);titan._advance(_way,(10.0 if shield else 11.5)*titan.size,delta)
		var nose: Vector3 = titan.global_position+_way*2.6*titan.size
		titan._smash_cover(nose+Vector3.UP,1.8*titan.size)
		if titan._done==0 and Vector2(_body().x-nose.x,_body().z-nose.z).length()<1.7*titan.size and absf(_body().y-titan.global_position.y)<3.4: titan._done = 1;_play("boss_clang",2.0,_body());_hurt(14.0,_way*(9.0 if shield else 4.0)+Vector3.UP*(4.0 if shield else 7.0))
		return 15.0
	pose.back = Vector3(.10,0,0);pose.look = Vector3(-.5,0,0)
	if titan._done<=1: titan._done = 2;_play("swing_big",2.0,titan.head_at())
	if t>ready+.95: titan._recover(1.2)
	return 13.0

# Cindermaw -------------------------------------------------------------------
func _drill(t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = 1.0/titan.quick();titan.visual.spin = 3.2
	if t<ready: _look(_body(),1.6,delta);_hands(pose,Vector3(-2.3,3.0,-1.2),Vector3(1.3,6.4,-1.6));pose.back = Vector3(-.05,-.2,0);return 5.0
	_hands(pose,Vector3(-2.3,2.4,-1.4),Vector3(1.0,.95,-3.2));pose.back = Vector3(-.75,.1,0);pose.hip = Vector3(sin(titan._age*41.0)*.04,3.0,.1)
	var tip: Vector3 = titan.visual.muzzle("right")
	if titan._done==0: titan._done = 1;_spot = Vector3(tip.x,titan.global_position.y,tip.z);director.shake(.7);director.effects.dust(_spot,2.2);_play("boss_clang",1.0,tip)
	_hum("boss_drill",tip,delta,.62,1.0)
	if _tick<=0.0: _tick = .12;director.effects.sparks(tip,Vector3.UP,6,Color(1,.7,.3));director.shake(.12)
	# The tremor runs under the ground after him; the ground opens behind it.
	var to := _body()-_spot;to.y = 0;_spot += to.limit_length((5.0+titan.tier*.5)*delta)
	if titan._done<=8+titan.tier*2 and t>ready+.25+titan._done*.30: titan._done += 1;titan._mark(_spot+to.limit_length(.6),1.35,.55,"spike",11.0)
	if titan._done>8+titan.tier*2 and t>ready+.25+titan._done*.30+.5: titan._recover(1.7)
	return 14.0

func _wave(act: String, t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = 1.15/titan.quick();var reach: float = (5.4 if act=="vent" else 9.0)*titan.size
	if t<ready:
		_hands(pose,Vector3(-2.2,2.2,-.6),Vector3(2.2,2.2,-.6));pose.back = Vector3(-.55,0,0);pose.hip.y = 3.3+sin(titan._age*38.0)*.04
		if titan._done==0: titan._done = 1;circle(titan.global_position,reach,ready)
		if _tick<=0.0: _tick = .16;director.effects.dust(titan.global_position+Vector3(randf_range(-2,2),1.5,randf_range(-2,2)),1.0)
		return 6.0
	_hands(pose,Vector3(-4.0,4.4,-.2),Vector3(4.0,4.4,-.2));pose.back = Vector3(.10,0,0);pose.look = Vector3(-.4,0,0)
	var u := clampf((t-ready)/(.30 if act=="vent" else .75),0.0,1.0)
	if titan._done==1:
		titan._done = 2;_play("boss_steam" if act=="vent" else "boss_frost",4.0,titan.global_position);_play("explosion",-2.0,titan.global_position);director.shake(.8)
		director.effects.ring(titan.global_position+Vector3.UP*.25,.8,reach,.32 if act=="vent" else .75,Color(titan.spec().fire,.9))
		for index in 3: director.effects.dust(titan.global_position+Vector3(cos(index*2.1),.3,sin(index*2.1))*reach*.45,3.0)
	# The front of the wave has to reach him, and he has to be standing in it.
	if titan._done==2 and _far()<reach*u+.4:
		titan._done = 3
		if act=="vent" and _wall(titan.global_position+Vector3.UP*2.0,_body()).is_empty() or act=="nova" and player.is_on_floor():
			if not _riding():
				_hurt(14.0 if act=="vent" else 9.0,(_body()-titan.global_position).normalized()*8.0+Vector3.UP*4.0)
				if act=="nova": chill(3.0)
	if t>ready+1.2: titan._recover(1.5)
	return 13.0

# Frostmane -------------------------------------------------------------------
func _salvo(t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = .9/titan.quick();var count: int = 5+titan.tier*2
	_look(_body(),1.2,delta);pose.back = Vector3(.02,0,0);_hands(pose,Vector3(-2.7,2.6,-1.0),Vector3(2.7,2.6,-1.0));pose.hip.y = 3.7
	if titan._done<count and t>ready+titan._done*.20:
		var left: bool = titan._done%2==0;var from: Vector3 = titan.visual.muzzle("rack_left" if left else "rack_right")
		titan._done += 1
		director.effects.tracer(from,from+Vector3.UP*26.0+titan.global_basis.x*randf_range(-3,3),Color(1,.75,.45),.10,.22);director.effects.dust(from,1.1);director.effects.flare_light(from,Color(1,.7,.4),3.5,.10);_play("boss_launch",0.0,from)
		# One for him, the others around him, so standing still never helps.
		var turn: float = titan._done*2.4;var goal := _body()+player.velocity*Vector3(1,0,1)*.9
		if titan._done%3!=1: goal += Vector3(cos(turn),0,sin(turn))*randf_range(2.6,4.2)
		titan._mark(goal,2.1,1.25,"missile",14.0)
	if t>ready+count*.20+1.3: titan._recover(1.2)
	return 6.0

# Rootking --------------------------------------------------------------------
func _saw(t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = .95/titan.quick();titan.visual.spin = 3.0;var arc := .55
	if t<ready:
		_look(_body(),1.7,delta);_hands(pose,Vector3(-2.2,3.2,-1.2),Vector3(4.4,2.6,1.2));pose.back = Vector3(-.4,-.8,0);_hum("boss_saw",titan.visual.muzzle("right"),delta,.6,-1.0);return 5.0
	var swings: int = 2 if titan.tier>0 else 1;var each := .95;var turn_at := (t-ready)/each;var number := int(turn_at)
	if number>=swings: titan._recover(1.5);return 6.0
	var u := clampf(fmod(turn_at,1.0)*each/arc,0.0,1.0);var way := 1.0 if number%2==0 else -1.0
	var turn := lerpf(1.35,-1.35,smoothstep(0,1,u))*way
	_hands(pose,Vector3(-2.2,3.0,-.6),Vector3(sin(turn)*4.6,1.15,-cos(turn)*4.6));pose.back = Vector3(-.80,turn*-.5,0);pose.hip.y = 3.1
	_hum("boss_saw",titan.visual.muzzle("right"),delta,.5,1.0)
	if _tick<=0.0: _tick = .08;director.effects.sparks(titan.visual.muzzle("right"),Vector3.UP,5,Color(1,.8,.4))
	if titan._done==number and u>.42:
		titan._done = number+1;_play("swing_big",2.0,titan.visual.muzzle("right"))
		if _far()<6.6*titan.size and titan.to_local(_body()).z<1.0 and player.is_on_floor() and not _riding(): _hurt(15.0,titan.global_basis.x*-way*6.0+Vector3.UP*4.0)
		titan._smash_cover(titan.global_position-titan.global_basis.z*4.0*titan.size,3.6*titan.size)
	return 18.0

## The saw blade or a crescent of light runs along the ground.
func _runner(act: String, t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = .95/titan.quick();var saw := act=="sawrun";var count: int = 1 if saw else 1+titan.tier
	if saw: titan.visual.spin = 3.0
	var beat: float = t-ready-titan._done*.62
	if beat<0.0:
		if t>ready-.25 or titan._done>0: _look(_body(),2.8,delta)
		else: _look(_body(),1.8,delta)
		_hands(pose,Vector3(-2.2,3.2,-.8),Vector3(2.4,6.6,.4) if titan._done%2==0 else Vector3(-1.6,5.0,-1.4));pose.back = Vector3(.02,-.35,0);return 8.0
	if titan._done<count:
		titan._done += 1;var from: Vector3 = titan.global_position-titan.global_basis.z*3.4*titan.size
		from.y = titan._ground(from) if titan._ground(from)>-INF else titan.global_position.y
		var way := _body()-from;way.y = 0;way = way.normalized() if way.length()>.5 else -titan.global_basis.z
		_send("saw" if saw else "wave",from+Vector3.UP*(.75 if saw else .05),way,10.0 if saw else 12.5,16.0,13.0);_play("swing_big",3.0,from);director.shake(.35)
		if saw and titan.visual.tools.has("Saw"): (titan.visual.tools.Saw as Node3D).visible = false
	_hands(pose,Vector3(-2.2,2.6,-1.0),Vector3(.6,1.3,-3.8));pose.back = Vector3(-.7,.3,0)
	if saw:
		if not _runners[-1].live or t>7.0: titan._recover(1.2)
	elif t>ready+count*.62+.4: titan._recover(1.2)
	return 16.0

func _grapple(t: float, delta: float, pose: Dictionary) -> float:
	var ready: float = 1.0/titan.quick()
	if t<ready:
		_look(_body(),2.0,delta)
		if t<ready-.32: _aim = _body()
		_point(0,_aim,smoothstep(.1,.7,t/ready));return 7.0
	var from: Vector3 = titan.visual.muzzle("left");var way := (_aim-from).normalized();var long := minf(20.0,from.distance_to(_aim)+1.5)
	_point(0,_aim,1.0)
	if titan._done==0:
		_way = way;var hit := _wall(from,from+way*long);var free := long if hit.is_empty() else from.distance_to(hit.position)
		var u := clampf((t-ready)/.24,0.0,1.0);titan.cable(from,from+way*free*u)
		if u>=1.0:
			_spot = from+way*free
			var near := (_body()-from).dot(way)
			if near<free+.4 and _body().distance_to(from+way*near)<1.05 and not _riding(): titan._done = 1;_play("boss_clang",1.0,_body());_hurt(5.0,Vector3.ZERO);titan._say("IT PULLS YOU IN","JUMP AWAY FROM THE SAW",1.6)
			else: titan._done = 3;titan._smash_cover(_spot,1.3);_play("boss_clang",0.0,_spot);director.effects.sparks(_spot,Vector3.UP,10)
	elif titan._done==1:
		titan.cable(from,_body())
		var goal: Vector3 = titan.global_position-titan.global_basis.z*4.4*titan.size;var pull := goal-_body();pull.y = 0
		player.velocity.x = pull.normalized().x*11.0;player.velocity.z = pull.normalized().z*11.0
		if pull.length()<1.2 or t>ready+1.6: titan.cable(Vector3.INF,Vector3.INF);titan._start("saw");return 10.0
	else:
		titan.cable(from,_spot.lerp(from,clampf((t-ready-.3)/.5,0.0,1.0)))
		if t>ready+.85: titan.cable(Vector3.INF,Vector3.INF);titan._recover(1.6)
	return 12.0

# Stonekeeper -----------------------------------------------------------------
func _combo(t: float, delta: float, pose: Dictionary) -> float:
	var each: float = 1.15/titan.quick();var number := mini(int(t/each),3);var u: float = fmod(t,each)/each
	if number>=3: titan._recover(1.7);return 6.0
	var strike := clampf((u-.52)/.26,0.0,1.0)
	if number<2:
		var way := 1.0 if number==0 else -1.0
		if strike<=0.0: _look(_body(),2.6,delta);_hands(pose,Vector3(-2.2,3.4,-1.2),Vector3(4.0*way,3.9,.8 if way>0.0 else -1.4));pose.back = Vector3(-.15,-.6*way,0);return 8.0
		var turn := lerpf(1.3,-1.3,strike)*way;_hands(pose,Vector3(-2.2,3.4,-1.0),Vector3(sin(turn)*3.9,1.9,-cos(turn)*3.9));pose.back = Vector3(-.45,turn*-.5,0)
	elif strike<=0.0: _look(_body(),2.0,delta);_hands(pose,Vector3(-1.8,3.6,-1.2),Vector3(.5,7.6,-.4));pose.back = Vector3(.12,0,0);return 9.0
	else: _hands(pose,Vector3(-1.8,3.2,-1.2),Vector3(.3,1.1,-3.9));pose.back = Vector3(-.75,0,0);pose.hip.y = 3.3
	if titan._done==number and strike>.4:
		titan._done = number+1;_play("boss_blade",3.0,titan.visual.muzzle("right"))
		var local: Vector3 = titan.to_local(_body());var reach: float = 6.9*titan.size
		if number<2:
			titan._advance(-titan.global_basis.z,6.0,delta)
			if _far()<reach and local.z<.5 and not _riding() and _wall(titan.global_position+Vector3.UP*1.6,_body()).is_empty(): _hurt(11.0,titan.global_basis.x*-(1.0 if number==0 else -1.0)*5.0+Vector3.UP*3.0)
			titan._smash_cover(titan.global_position-titan.global_basis.z*3.8*titan.size,3.0*titan.size)
		else:
			titan._shockwave(titan.global_position-titan.global_basis.z*3.9*titan.size,4.4*titan.size,14.0)
			if titan.tier>0: _send("wave",titan.global_position-titan.global_basis.z*4.0*titan.size,-titan.global_basis.z,12.5,15.0,12.0)
	return 19.0

func _drones(t: float, delta: float, pose: Dictionary) -> float:
	_look(_body(),1.0,delta);_hands(pose,Vector3(-3.2,5.6,-.8),Vector3(3.2,5.6,-.8));pose.look = Vector3(-.25,0,0);pose.back = Vector3(.06,0,0)
	if titan._done==0 and t>.9:
		titan._done = 1
		for side in [-1.0,1.0]:
			var scout: Node3D = director.spawn("Skimmer",titan.visual.torso.to_global(Vector3(side*1.6,3.6,1.2)),titan.home)
			if scout!=null: scout.accuracy = 1.6;scout.add_to_group("boss_drone");director.effects.dust(scout.global_position,1.4)
		_play("boss_launch",2.0,titan.head_at())
	if t>2.0: titan._calm(1.0)
	return 5.0

## A pillar of light from the sky that walks after him, slower than he runs.
func _orbital(t: float, delta: float, pose: Dictionary) -> float:
	_look(_body(),.8,delta);_hands(pose,Vector3(-2.2,3.6,-1.2),Vector3(1.0,8.0,-.2));pose.look = Vector3(-.45,0,0);pose.back = Vector3(.10,0,0)
	if t<1.35/titan.quick():
		if titan._done==0: titan._done = 1;_spot = _body();var y: float = titan._ground(_spot);_spot.y = y if y>-INF else _body().y-.9;circle(_spot,1.9,1.35/titan.quick())
		return 5.0
	if t<1.35/titan.quick()+3.4:
		var to := _body()-_spot;to.y = 0;_spot += to.limit_length((3.0+titan.tier*.4)*delta)
		var ground: float = titan._ground(_spot);_spot.y = lerpf(_spot.y,ground,.3) if ground>-INF else _spot.y
		var top := _spot+Vector3.UP*34.0;_hum("boss_beam",_spot,delta,.62,3.0)
		stream(0,top,Vector3.DOWN,34.4,1.25,BEAM,.85);titan._smash_cover(_spot,1.2);director.shake(.10)
		if _tick<=0.02: director.effects.scorch(_spot+Vector3.UP*.02,Vector3.UP,director.get_tree().current_scene,1.4)
		titan._bite = maxf(0.0,titan._bite-delta)
		if titan._bite<=0.0 and Vector2(to.x,to.z).length()<1.7 and not _riding(): titan._bite = .6;_hurt(10.0,to.normalized()*6.0+Vector3.UP*3.0)
		return 5.0
	still();titan._recover(1.5);return 6.0
