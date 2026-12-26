extends Node3D
## The sea's own life round the player: a pod of dolphins that travels, plays
## and now and then leaps clear of the water, and rare things that really
## happen at sea, one at a time, chosen by hour, depth and place:
##   bait ball      hunted fish pack into a tight ball and it lasts minutes
##   whale          a humpback passes, singing, far larger than anything else
##   glow           plankton lights wherever the water is stirred at night
##   spawning       corals let their eggs go together after dark, a slow upward snow
##   seep           gas breaks out of the sea floor in chains of bubbles
##   tremor         the floor shakes; silt lifts and hides everything a while
##   brine          under winter ice a finger of freezing brine grows downward
## Everything is built once, off the first dive, and only moves while it is near.
const RIG := preload("res://scripts/animal_rig.gd")
const TERRAIN := preload("res://scripts/underwater_terrain.gd")
const VOICES := {
	"dolphin": [preload("res://audio/sea/dolphin1.wav"),preload("res://audio/sea/dolphin2.wav"),preload("res://audio/sea/dolphin3.wav")],
	"whale": preload("res://audio/sea/whale_song.wav"),"quake": preload("res://audio/sea/sea_quake.wav"),
	"gas": preload("res://audio/sea/gas_seep.wav"),"breach": preload("res://audio/sea/breach.wav")}
const G := 9.8
const FIRST_POD := Vector2(50,140)
const POD_REST := Vector2(110,200)          # with the visit itself, a sight every 3 to 5 minutes
const FIRST_EVENT := Vector2(25,70)          # seconds actually spent under water
const EVENT_REST := Vector2(90,210)
const EVENTS := {
	"bait_ball":{"seconds":75.0,"line":"A bait ball. Hunters drive small fish together from below. It never lasts long. Watch."},
	"whale":{"seconds":95.0,"line":"Listen. A humpback is singing. AEON never found them. The deep hid them."},
	"glow":{"seconds":80.0,"line":"Do not worry, that light is alive. Plankton flash when the water moves."},
	"spawning":{"seconds":70.0,"line":"The corals are spawning. All in one night, together. The reef is healing itself."},
	"seep":{"seconds":55.0,"line":"Gas is breaking out of the sea floor. Do not swim into the bubbles, they will not hold you up."},
	"tremor":{"seconds":26.0,"line":"The sea floor is moving. Stay clear of the rocks until the silt settles."},
	"brine":{"seconds":70.0,"line":"See the ice growing down? Salt water colder than ice. Anything it touches freezes."}}
var player: CharacterBody3D
var ocean: Node
var pod: Array[Dictionary] = []
var event := ""
var _pod_wait := randf_range(FIRST_POD.x,FIRST_POD.y)
var _pod_left := 0.0
var _pod_at := Vector3.ZERO
var _pod_way := Vector3.FORWARD
var _play_wait := 6.0
var _event_wait := randf_range(FIRST_EVENT.x,FIRST_EVENT.y)
var _left := 0.0
var _age := 0.0
var _at := Vector3.ZERO
var _way := Vector3.FORWARD
var _time := 0.0
var _slow := 0.0
var _past: Array[String] = []
var _told: Dictionary = {}
var _whale: Node3D
var _whale_rig: RefCounted
var _ball: MultiMeshInstance3D
var _ball_seed: PackedVector3Array = []
var _snow: GPUParticles3D
var _snow_paint: ShaderMaterial
var _bubbles: GPUParticles3D
var _silt: GPUParticles3D
var _silt_paint: StandardMaterial3D
var _ice: MeshInstance3D
var _ice_paint: ShaderMaterial
var _voice: AudioStreamPlayer3D
var _calls: AudioStreamPlayer3D
var _splashes: AudioStreamPlayer3D
var _shaking := 0.0
var _jellies: MultiMeshInstance3D
var _jelly_at: PackedVector3Array = []
var _stung := 0.0
var residents: Array[Node3D] = []
var _settle_wait := 3.0

func _ready() -> void:
	name = "SeaLife";add_to_group("sea_life")
	for label in ["Voice","Calls","Splashes"]:
		var voice := AudioStreamPlayer3D.new();voice.name = label;voice.unit_size = 4.5;voice.max_distance = 75.0
		# Far sounds are quieter and duller, as over real water.
		voice.attenuation_filter_cutoff_hz = 4200.0;voice.attenuation_filter_db = -30.0;add_child(voice)
		set("_"+label.to_lower(),voice)

## Built behind the loading picture, so nothing is made during play.
func prepare() -> void:
	player = get_tree().get_first_node_in_group("player") as CharacterBody3D;ocean = get_tree().get_first_node_in_group("ocean")
	_fetch_pod();_make_whale();_make_ball();_make_drift();_make_bubbles();_make_silt();_make_ice();_make_jellies();_make_residents()

func _surface(at: Vector3) -> float: return float(ocean.call("get_height",at)) if is_instance_valid(ocean) else 0.0
func _floor(at: Vector3) -> float: return TERRAIN.surface_height(Vector2(at.x,at.z))
func _night() -> float: return float(ocean.get("_last_night")) if is_instance_valid(ocean) else 0.0
func _depth() -> float:
	var camera := get_viewport().get_camera_3d()
	return _surface(camera.global_position)-camera.global_position.y if camera!=null else 0.0
func _effects() -> Node:
	var director := player.get_node_or_null("RobotDirector")
	return director.effects if director!=null and is_instance_valid(director.effects) else null
func _busy() -> bool:
	var director := player.get_node_or_null("RobotDirector")
	return director!=null and (director.titan()!=null)

func _process(delta: float) -> void:
	if player==null:
		player = get_tree().get_first_node_in_group("player") as CharacterBody3D;ocean = get_tree().get_first_node_in_group("ocean")
		if player==null: return
	if player.get("restoration_complete")!=true: return
	delta = minf(delta,.1);_time += delta;_slow -= delta
	if pod.is_empty() or _pod_left<=0.0:
		_pod_wait -= delta
		if _pod_wait<=0.0 and not _busy(): call_pod()
	else: _run_pod(delta)
	_settle_wait -= delta
	if _settle_wait<=0.0: _settle_wait = 2.0;_settle()
	_sting(delta)
	if event!="": _run_event(delta)
	elif _slow<=0.0:
		_slow = .5
		var depth := _depth()
		if depth>1.2 and not _busy():
			_event_wait -= .5
			if _event_wait<=0.0:
				var kind := _choose(depth)
				if kind!="": start(kind)
				else: _event_wait = 12.0

# ------------------------------------------------------------------ dolphins
const BODY := preload("res://scripts/dolphin_body.gd")
const LEAPS: Array[AudioStream] = [preload("res://audio/sea/dolphin_splash1.wav"),preload("res://audio/sea/dolphin_splash2.wav"),preload("res://audio/sea/dolphin_splash3.wav")]
const KEEP_OFF := 11.0              # metres no dolphin comes nearer than
func _living() -> Array: return pod.filter(func(one: Dictionary) -> bool: return one.node.visible)

## A shot, a spear or a blast that reaches one hurts it; the others flee.
func _hit_dolphin(amount: float, from: Vector3, index: int) -> void:
	var one: Dictionary = pod[index];var target: Area3D = one.node.get_node("Target")
	if amount<=0.0 or target.dying or not one.node.visible: return
	target.health -= amount
	_pod_left = minf(_pod_left,13.0);_play_wait = 99.0
	for other in pod:
		var away: Vector3 = (other.at-from)*Vector3(1,.3,1);other.vel += away.normalized()*4.0
	if target.health>0.0: return
	target.rest(true);one.node.visible = false
	var services := player.get_node_or_null("SurvivalServices")
	if services==null: return
	var carcass: Node3D = services.drop_items([{"item":"Raw Meat","count":3}],one.at,"Dolphin")
	carcass.global_rotation.y = one.node.global_rotation.y
	player.call("_queue_save")

func _fetch_pod() -> void:
	if not pod.is_empty(): return
	for index in 4:
		var body := Node3D.new();body.name = "Dolphin%d"%index;add_child(body);body.visible = false
		var target := BODY.new();target.name = "Target";body.add_child(target);target.hurt.connect(_hit_dolphin.bind(index))
		var model: Node3D = RIG.create("Dolphin");body.add_child(model)
		var size := [1.0,.94,1.05,.62][index] as float
		model.scale = Vector3.ONE*size
		pod.append({"node":body,"model":model,"rig":RIG.new(model,"Dolphin"),"beat":randf()*TAU,"at":Vector3.ZERO,"vel":Vector3.FORWARD*4.0,"air":false,"spin":0.0,"turn":0.0,"slot":Vector3([-1.6,1.7,0.0,2.7][index],[-.2,-.5,-.1,-.3][index],[.6,1.4,-1.6,2.0][index]),"leap":0.0,"wake":0.0})

## The pod comes in from the open water, up to 90 seconds beside the player.
func call_pod(from: Vector3 = Vector3.INF) -> bool:
	var here := player.global_position
	for attempt in 10:
		var turn := randf()*TAU
		var at := here+Vector3(cos(turn),0,sin(turn))*randf_range(38,52) if not from.is_finite() else from
		if _floor(at)<-4.5:
			_fetch_pod()
			_pod_at = Vector3(at.x,-1.5,at.z);_pod_way = (here-at)*Vector3(1,0,1);_pod_way = _pod_way.normalized().rotated(Vector3.UP,randf_range(-.3,.3))
			_pod_left = randf_range(60,95);_play_wait = 3.0
			for one in pod:
				one.at = _pod_at+one.slot;one.vel = _pod_way*5.0;one.air = false;one.node.visible = true;one.node.get_node("Target").rest(false)
			_say_voice(_calls,VOICES.dolphin.pick_random(),_pod_at,-9.0)
			if not _told.has("pod"): _told["pod"] = true;_nova("Dolphins! They came to look at us. Stay still and they may play.")
			return true
	_pod_wait = 20.0
	return false

func _run_pod(delta: float) -> void:
	_pod_left -= delta
	var here := player.global_position;var away := (_pod_at-here)*Vector3(1,0,1);var apart := away.length()
	# They circle whoever interests them, and leave when they have seen enough.
	var wanted := -away.normalized() if apart>27.0 else away.normalized().slerp(away.normalized().cross(Vector3.UP),.5) if apart>.1 and apart<20.0 else away.normalized().cross(Vector3.UP)
	if _pod_left<14.0: wanted = away.normalized()
	var ahead := _pod_at+_pod_way*9.0
	if _floor(ahead)>-3.6:
		var left := _pod_way.rotated(Vector3.UP,.9);wanted = left if _floor(_pod_at+left*9.0)<_floor(_pod_at-left*9.0) else -left
	_pod_way = _pod_way.slerp(wanted,1.0-exp(-delta*.75)).normalized() if _pod_way.dot(wanted)>-.98 else _pod_way.rotated(Vector3.UP,delta)
	var pace := 5.2 if apart<40.0 else 7.5
	_pod_at += _pod_way*pace*delta
	_pod_at.y = -1.7+sin(_time*.35)*.8
	if player.is_swimming and _depth()>2.0: _pod_at.y = clampf(lerpf(_pod_at.y,here.y+.6,.3),_floor(_pod_at)+1.4,-1.2)
	_play_wait -= delta
	if _play_wait<=0.0 and _pod_left>4.0:
		_play_wait = randf_range(3.5,9.0)
		var there := _living()
		if there.is_empty(): _pod_left = 0.0;return
		_leap(there.pick_random())
		if randf()<.4:
			var second: Dictionary = there.pick_random();if not second.air: second.leap = .25+randf()*.3
		if randf()<.3: _say_voice(_calls,VOICES.dolphin.pick_random(),_pod_at,-10.0)
	if _calls.playing: _calls.global_position = _pod_at
	var far := apart>70.0
	for one in _living(): _swim_dolphin(one,delta,far)
	if _pod_left<=0.0 or apart>150.0:
		_pod_left = 0.0;_pod_wait = randf_range(POD_REST.x,POD_REST.y)
		for one in pod: one.node.visible = false;one.node.get_node("Target").rest(true)

## Up through the surface: the speed it needs is what the height costs.
func _leap(one: Dictionary) -> void:
	if one.air or one.get("rise",false): return
	one["rise"] = true;one["high"] = randf_range(1.3,2.7);one["spin"] = TAU*(1.0 if randf()<.25 else 0.0)*(1 if randf()<.5 else -1)

func _swim_dolphin(one: Dictionary, delta: float, far: bool) -> void:
	var at: Vector3 = one.at;var velocity: Vector3 = one.vel
	var level := _surface(at)
	if one.leap>0.0:
		one.leap -= delta
		if one.leap<=0.0: _leap(one)
	if one.air:
		velocity.y -= G*delta;at += velocity*delta;one.turn += one.spin*delta/maxf(.4,one.time)
		if at.y<level-.1 and velocity.y<0.0:
			one.air = false;one.turn = 0.0;_break_surface(at,velocity,.75,true)
	else:
		if one.get("rise",false):
			var up := sqrt(2.0*G*float(one.high));var run := Vector3(velocity.x,0,velocity.z).normalized()*5.6
			velocity = velocity.lerp(run+Vector3.UP*up,1.0-exp(-delta*4.5))
			if at.y>level-.05:
				velocity.y = up;one.air = true;one.rise = false;one["time"] = 2.0*up/G;_break_surface(at,velocity,.46,false)
			elif at.y<_floor(at)+.8: velocity.y = absf(velocity.y)
		else:
			var side := _pod_way.cross(Vector3.UP);var slot: Vector3 = one.slot
			# Each rises for breath in turn: a slow roll of the back at the surface.
			var breath := maxf(0.0,sin(_time*.42+slot.x*1.3)-.55)*3.4
			var goal := _pod_at+side*slot.x-_pod_way*slot.z+Vector3.UP*(slot.y+breath)
			goal.y = minf(goal.y,level-.22);goal.y = maxf(goal.y,_floor(goal)+.7)
			velocity = velocity.lerp(_pod_way*5.2+(goal-at)*1.1,1.0-exp(-delta*2.2)).limit_length(9.5)
			# A cruising dolphin slopes up and down; it does not stand on its head.
			var run := Vector2(velocity.x,velocity.z).length();velocity.y = clampf(velocity.y,-maxf(run,1.0)*.8,maxf(run,1.0)*.8)
			var gap := at-player.global_position
			if gap.length()<KEEP_OFF: velocity += (gap*Vector3(1,.2,1)).normalized()*(KEEP_OFF-gap.length())*7.0*delta
			one.wake -= delta
			if at.y>level-.34 and one.wake<=0.0 and not far:
				one.wake = .5
				if _effects()!=null and _effects().surfaces!=null: _effects().surfaces.ring(at,.25,.5)
		at += velocity*delta
	one.at = at;one.vel = velocity
	var node: Node3D = one.node;node.global_position = at
	if velocity.length_squared()>.01 and absf(velocity.normalized().y)<.985:
		var aim := Basis.looking_at(velocity.normalized(),Vector3.UP)*Basis(Vector3.FORWARD,one.turn)
		node.global_basis = node.global_basis.orthonormalized().slerp(aim.orthonormalized(),1.0-exp(-delta*(14.0 if one.air else 6.0)))
	if far: return
	var pace := velocity.length();one.beat = fposmod(one.beat+delta*(4.0+pace*1.15)*(.5 if one.air else 1.0),TAU*64.0)
	# Dolphins beat up and down, the whole back driving the flukes.
	var rig: RefCounted = one.rig;var beat: float = one.beat;var arc := -clampf(velocity.y*.03,-.16,.16) if one.air else 0.0
	for index in 3: rig.turn(["spine1","spine2","fluke"][index],sin(beat-index*.8)*[.07,.15,.34][index]+arc)
	rig.turn("head",-sin(beat+.7)*.05-arc)
	rig.turn("jaw",-.14 if one.air else 0.0)

func _break_surface(at: Vector3, velocity: Vector3, radius: float, loud: bool) -> void:
	var effects := _effects()
	if effects!=null and effects.surfaces!=null: effects.surfaces.splash(at,velocity*(1.2 if loud else .9),radius,false,2.6)
	_say_voice(_splashes,LEAPS.pick_random(),at,-11.0 if loud else -17.0,1.0 if loud else 1.15)

# -------------------------------------------------------------------- events
## What can truly happen here, now; the one seen longest ago goes first.
func _choose(depth: float) -> String:
	var here := player.global_position;var bed := _floor(here);var night := _night();var can: Array[String] = []
	if bed<-7.0: can.append("bait_ball")
	if bed<-13.0: can.append("whale")
	if night>.55: can.append_array(["glow","glow"])
	if night>.55 and bed>-16.0 and _reef_near(here): can.append_array(["spawning","spawning"])
	if bed<-5.0 and depth>2.0: can.append_array(["seep","tremor"])
	if _winter(here) and bed<-3.0 and bed>-14.0 and depth<9.0: can.append_array(["brine","brine"])
	var fresh := can.filter(func(kind: String) -> bool: return not _past.has(kind))
	if fresh.is_empty(): fresh = can
	return "" if fresh.is_empty() else fresh.pick_random()

func _reef_near(at: Vector3) -> bool:
	for school in get_tree().get_nodes_in_group("underwater_shoal"):
		if str(school.name).contains("Reef") and (school as Node3D).global_position.distance_to(at)<70.0: return true
	return false
func _winter(at: Vector3) -> bool:
	for island in get_tree().get_nodes_in_group("island"):
		if island is Node3D and str(island.get_meta("biome",""))=="winter" and (island as Node3D).global_position.distance_to(at)<170.0: return true
	return false

func _ahead(far: float, high: float) -> Vector3:
	var camera := get_viewport().get_camera_3d();var way := -camera.global_basis.z*Vector3(1,0,1)
	way = way.normalized() if way.length()>.05 else Vector3.FORWARD
	var at := camera.global_position+way.rotated(Vector3.UP,randf_range(-.45,.45))*far
	at.y = clampf(at.y+high,_floor(at)+2.0,_surface(at)-2.0)
	return at

func start(kind: String, where: Vector3 = Vector3.INF) -> bool:
	if not EVENTS.has(kind) or event!="": return false
	event = kind;_age = 0.0;_left = EVENTS[kind].seconds
	_past.append(kind);if _past.size()>4: _past.pop_front()
	_at = where if where.is_finite() else _ahead(float({"bait_ball":9.0,"brine":6.0,"seep":9.0}.get(kind,15.0)),0.0)
	match kind:
		"bait_ball": _start_ball()
		"whale": _start_whale()
		"glow": _drift(true);_say_voice(_voice,null,_at,0)
		"spawning": _drift(false)
		"seep":
			_at.y = _floor(_at)+.05;_make_bubbles();_bubbles.global_position = _at;_bubbles.emitting = true
			_say_voice(_voice,VOICES.gas,_at,-1.0)
		"tremor":
			_make_silt();var lit := lerpf(1.0,.22,_night());_silt_paint.albedo_color = Color(1.35*lit,1.18*lit,.88*lit)
			_silt.global_position = Vector3(player.global_position.x,_floor(player.global_position)+.4,player.global_position.z)
			_silt.emitting = true;_shaking = 6.0;_say_voice(_voice,VOICES.quake,player.global_position,3.0)
			for school in get_tree().get_nodes_in_group("underwater_shoal"):
				if (school as Node3D).global_position.distance_to(player.global_position)<60.0: school.alarm()
		"brine": _start_ice()
	if not _told.has(kind): _told[kind] = true;_nova(EVENTS[kind].line)
	return true

func finish() -> void:
	for node in [_whale,_ball,_ice]:
		if is_instance_valid(node): node.visible = false
	for cloud in [_snow,_bubbles,_silt]:
		if is_instance_valid(cloud): cloud.emitting = false
	event = "";_shaking = 0.0;_event_wait = randf_range(EVENT_REST.x,EVENT_REST.y)

func _run_event(delta: float) -> void:
	_left -= delta;_age += delta
	var ease := smoothstep(0.0,5.0,_age)*smoothstep(0.0,6.0,_left)
	match event:
		"bait_ball": _run_ball(delta,ease)
		"whale": _run_whale(delta)
		"glow","spawning":
			_snow_paint.set_shader_parameter("strength",ease)
			_snow_paint.set_shader_parameter("stir_at",player.global_position)
			_snow_paint.set_shader_parameter("stir",clampf(player.velocity.length()*.4,0.0,1.0))
			_snow.global_position = player.global_position
			if _night()<.35 and _left>6.0: _left = 6.0
		"seep":
			if not _voice.playing: _say_voice(_voice,VOICES.gas,_at,-1.0)
			# Water full of gas is lighter than a swimmer: it lets them sink.
			var over := player.global_position-_at
			if player.is_swimming and Vector2(over.x,over.z).length()<1.3 and over.y>0.0: player.velocity.y -= 2.6*delta
			if _left<4.0: _bubbles.emitting = false
		"tremor":
			_shaking = maxf(0.0,_shaking-delta)
			var camera := get_viewport().get_camera_3d()
			if camera!=null:
				var force := smoothstep(0.0,2.0,_shaking)*.035
				camera.h_offset = sin(_time*31.0)*force;camera.v_offset = sin(_time*37.0+1.0)*force
			if _age>8.0: _silt.emitting = false
		"brine": _ice_paint.set_shader_parameter("grown",(.22+.78*smoothstep(0.0,26.0,_age))*smoothstep(0.0,5.0,_left))
	if _left<=0.0: finish()

func _make_whale() -> void:
	if _whale==null:
		_whale = Node3D.new();_whale.name = "Humpback";add_child(_whale)
		var model: Node3D = RIG.create("Whale");model.scale = Vector3.ONE*7.0;_whale.add_child(model);_whale_rig = RIG.new(model,"Whale");_whale.visible = false

func _start_whale() -> void:
	_make_whale()
	var camera := get_viewport().get_camera_3d();var right := camera.global_basis.x*Vector3(1,0,1);right = right.normalized()*(1 if randf()<.5 else -1)
	var way := -camera.global_basis.z*Vector3(1,0,1);way = way.normalized()
	# Across the view, near enough to loom out of the blue.
	_at = camera.global_position+way*14.0-right*38.0;_way = (right+way*.12).normalized()
	_at.y = clampf(player.global_position.y+1.0,maxf(_floor(_at),_floor(_at+_way*44.0))+5.0,-3.2)
	_whale.visible = true;_say_voice(_voice,VOICES.whale,_at,4.0)
	_whale.global_position = _at;_whale.global_basis = Basis.looking_at(_way,Vector3.UP)

func _run_whale(delta: float) -> void:
	var bed := maxf(_floor(_at+_way*14.0),_floor(_at))+4.5
	var wanted := clampf(player.global_position.y+sin(_age*.09)*2.5,bed,-3.0) if bed<-3.0 else -3.0
	var climb := clampf((wanted-_at.y)*.12,-.5,.5)
	_at += (_way*2.1+Vector3.UP*climb)*delta
	_way = _way.rotated(Vector3.UP,delta*.012)
	_whale.global_position = _at
	var beat := _age*1.05
	_whale.global_basis = _whale.global_basis.orthonormalized().slerp(Basis.looking_at((_way*2.1+Vector3.UP*climb).normalized(),Vector3.UP)*Basis(Vector3.FORWARD,sin(_age*.21)*.10),1.0-exp(-delta))
	for index in 3: _whale_rig.turn(["spine1","spine2","fluke"][index],sin(beat-index*.75)*[.05,.10,.26][index])
	_whale_rig.turn("head",-sin(beat+.6)*.03)
	for side in [["l",-1.0],["r",1.0]]: _whale_rig.turn("fin_%s"%side[0],0.0,0.0,float(side[1])*(sin(beat*.5+float(side[1])*.4)*.20))
	_voice.global_position = _at
	if not _voice.playing and _left>10.0: _say_voice(_voice,VOICES.whale,_at,4.0,randf_range(.90,1.04))
	if _at.distance_to(player.global_position)>95.0 and _age>20.0: _left = 0.0

func _make_ball() -> void:
	if _ball==null:
		var batch := MultiMesh.new();batch.transform_format = MultiMesh.TRANSFORM_3D;batch.use_custom_data = true
		batch.mesh = preload("res://scripts/fish_visual.gd").mesh();batch.instance_count = 110
		var paint := ShaderMaterial.new();paint.shader = preload("res://shaders/bait_ball.gdshader")
		var like: Material = null
		for school in get_tree().get_nodes_in_group("underwater_shoal"): like = school._parts[0].material_override;break
		if like is ShaderMaterial: paint.set_shader_parameter("fish_skin",like.get_shader_parameter("fish_skin"))
		for fish in 110:
			var turn := fish*2.39996;var y := 1.0-2.0*(fish+.5)/110.0;var shell := .55+.45*fposmod(fish*.618,1.0)
			batch.set_instance_transform(fish,Transform3D(Basis.IDENTITY,Vector3.ZERO))
			batch.set_instance_custom_data(fish,Color(turn,y,shell,fposmod(fish*.37,1.0)))
		_ball = MultiMeshInstance3D.new();_ball.name = "BaitBall";_ball.multimesh = batch;_ball.material_override = paint
		_ball.custom_aabb = AABB(Vector3.ONE*-5,Vector3.ONE*10);_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(_ball);_ball.visible = false

func _start_ball() -> void:
	_make_ball()
	_at.y = minf(maxf(player.global_position.y+1.2,_floor(_at)+3.2),-2.8)
	_ball.visible = true;_ball.global_position = _at
	# The hunters: the pod itself, called to the feast.
	call_pod(_at+Vector3(24,0,8) if _floor(_at+Vector3(24,0,8))<-4.5 else Vector3.INF)

func _run_ball(delta: float, ease: float) -> void:
	_at += Vector3(sin(_age*.23),cos(_age*.31)*.25,cos(_age*.19))*.35*delta
	_ball.global_position = _at
	var bite := 0.0
	for one in pod:
		if one.node.visible: bite = maxf(bite,1.0-smoothstep(1.5,4.5,one.at.distance_to(_at)))
	var diver := player.global_position-_at
	var paint := _ball.material_override as ShaderMaterial
	paint.set_shader_parameter("hunter",diver);paint.set_shader_parameter("size",lerpf(3.4,1.75,ease)*(1.0+bite*.35));paint.set_shader_parameter("shown",ease)
	if _pod_left>0.0:
		_pod_left = maxf(_pod_left,_left);var out := (_pod_at-_at)*Vector3(1,0,1)
		# They ring the ball and cut through it one at a time.
		_pod_at = _at+out.normalized().rotated(Vector3.UP,delta*.62)*lerpf(out.length(),5.5,1.0-exp(-delta*.8));_pod_at.y = _at.y
		_pod_way = out.normalized().cross(Vector3.UP)*-1.0
		if fposmod(_age,4.5)<delta and not _living().is_empty(): var one: Dictionary = _living().pick_random();one.vel = (_at-one.at).normalized()*9.0;_say_voice(_splashes,preload("res://scripts/contact_audio.gd").pick_action("fish_dart"),_at,0.0)

func _make_drift() -> void:
	if _snow==null:
		_snow = GPUParticles3D.new();_snow.name = "LivingWater";_snow.amount = 260;_snow.lifetime = 9.0;_snow.preprocess = 9.0;_snow.local_coords = false
		_snow.visibility_aabb = AABB(Vector3.ONE*-14,Vector3.ONE*28);_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var process := ParticleProcessMaterial.new();process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX;process.emission_box_extents = Vector3(9,5,9)
		process.direction = Vector3.UP;process.spread = 25.0;process.gravity = Vector3.ZERO;process.initial_velocity_min = .06;process.initial_velocity_max = .22
		process.scale_min = .6;process.scale_max = 1.4
		_snow.process_material = process
		var quad := QuadMesh.new();quad.size = Vector2.ONE*.05
		_snow_paint = ShaderMaterial.new();_snow_paint.shader = preload("res://shaders/living_water.gdshader");quad.material = _snow_paint
		_snow.draw_pass_1 = quad;_snow.emitting = false;add_child(_snow)

func _drift(glow: bool) -> void:
	_make_drift()
	_snow_paint.set_shader_parameter("tint",Color(.22,.72,1.0) if glow else Color(1.0,.62,.56))
	_snow_paint.set_shader_parameter("glow",1.0 if glow else 0.0);_snow_paint.set_shader_parameter("strength",0.0)
	_snow.speed_scale = .45 if glow else 1.0;_snow.global_position = player.global_position;_snow.emitting = true

func _make_bubbles() -> void:
	if _bubbles!=null: return
	_bubbles = GPUParticles3D.new();_bubbles.name = "GasSeep";_bubbles.amount = 150;_bubbles.lifetime = 7.0;_bubbles.local_coords = false;_bubbles.emitting = false
	_bubbles.visibility_aabb = AABB(Vector3(-4,0,-4),Vector3(8,16,8));_bubbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new();process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE;process.emission_sphere_radius = .35
	process.direction = Vector3.UP;process.spread = 9.0;process.initial_velocity_min = 1.0;process.initial_velocity_max = 1.7;process.gravity = Vector3(0,.03,0)
	process.turbulence_enabled = true;process.turbulence_noise_strength = .25;process.turbulence_noise_scale = 1.6
	process.scale_min = .35;process.scale_max = 1.5
	var grow := Curve.new();grow.add_point(Vector2(0,.5));grow.add_point(Vector2(1,1));var grown := CurveTexture.new();grown.curve = grow;process.scale_curve = grown
	_bubbles.process_material = process
	var quad := QuadMesh.new();quad.size = Vector2.ONE*.11
	var paint := ShaderMaterial.new();paint.shader = preload("res://shaders/sea_bubble.gdshader");quad.material = paint
	_bubbles.draw_pass_1 = quad;add_child(_bubbles)

func _make_silt() -> void:
	if _silt!=null: return
	_silt = GPUParticles3D.new();_silt.name = "SiltCloud";_silt.amount = 34;_silt.lifetime = 13.0;_silt.explosiveness = .45;_silt.local_coords = false;_silt.emitting = false
	_silt.visibility_aabb = AABB(Vector3(-20,-2,-20),Vector3(40,16,40));_silt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new();process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX;process.emission_box_extents = Vector3(11,.3,11)
	process.direction = Vector3.UP;process.spread = 55.0;process.gravity = Vector3(0,-.02,0);process.initial_velocity_min = .15;process.initial_velocity_max = .55
	process.angle_min = -180;process.angle_max = 180;process.angular_velocity_min = -6;process.angular_velocity_max = 6;process.scale_min = .7;process.scale_max = 1.5
	var fade := Gradient.new();fade.set_color(0,Color(1,1,1,0));fade.set_color(1,Color(1,1,1,0));fade.add_point(.18,Color(1,1,1,.55));fade.add_point(.6,Color(1,1,1,.35))
	var ramp := GradientTexture1D.new();ramp.gradient = fade;process.color_ramp = ramp;_silt.process_material = process
	var quad := QuadMesh.new();quad.size = Vector2.ONE*4.2
	var paint := StandardMaterial3D.new();paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES;paint.vertex_color_use_as_albedo = true;paint.albedo_color = Color(1.35,1.18,.88);_silt_paint = paint;paint.albedo_texture = preload("res://textures/fx/smoke.png")
	paint.particles_anim_h_frames = 2;paint.particles_anim_v_frames = 2;paint.proximity_fade_enabled = true;paint.proximity_fade_distance = 1.2
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA;paint.distance_fade_min_distance = .8;paint.distance_fade_max_distance = 3.0
	quad.material = paint;_silt.draw_pass_1 = quad;add_child(_silt)

func _make_ice() -> void:
	if _ice==null:
		var tube := CylinderMesh.new();tube.top_radius = .55;tube.bottom_radius = .17;tube.height = 1.0;tube.radial_segments = 14;tube.rings = 24;tube.cap_top = false
		_ice_paint = ShaderMaterial.new();_ice_paint.shader = preload("res://shaders/brine_ice.gdshader")
		_ice = MeshInstance3D.new();_ice.name = "BrineIcicle";_ice.mesh = tube;_ice.material_override = _ice_paint;_ice.visible = false;add_child(_ice)

func _start_ice() -> void:
	_make_ice()
	var top := _surface(_at)-.3;var bed := _floor(_at);var tall := maxf(1.5,top-bed)
	_ice.global_position = Vector3(_at.x,top-tall*.5,_at.z);_ice.scale = Vector3(1,tall,1);_ice.custom_aabb = AABB(Vector3(-2,-.6,-2),Vector3(4,1.2,4));_ice.visible = true
	_ice_paint.set_shader_parameter("grown",.22)

# ------------------------------------------------------- jellyfish, residents
const JELLIES := 12
## One bell with four frilled arms and a fringe of threads, drawn in one batch.
static func _jelly_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(at: Vector3, uv: Vector2, kind: float) -> void: tool.set_uv(uv);tool.set_uv2(Vector2(kind,0));tool.add_vertex(at)
	var bell := func(ring: int, seg: int) -> Array:
		var v := ring/7.0;var u := seg/24.0;var polar := v*PI*.54
		return [Vector3(cos(u*TAU)*sin(polar)*.5,cos(polar)*.30,sin(u*TAU)*sin(polar)*.5),Vector2(u,v)]
	for ring in 7:
		for seg in 24:
			var a: Array = bell.call(ring,seg);var b: Array = bell.call(ring,seg+1);var c: Array = bell.call(ring+1,seg);var d: Array = bell.call(ring+1,seg+1)
			for corner in [a,b,c,b,d,c]: put.call(corner[0],corner[1],0.0)
	for strip in 28:
		var arm := strip<4;var turn := TAU*strip/4.0+.4 if arm else TAU*(strip-4)/24.0
		var out := Vector3(cos(turn),0,sin(turn));var side := Vector3(-out.z,0,out.x)*(.075 if arm else .006)
		var root := .07 if arm else .47;var long := .95 if arm else .55+.25*fposmod(strip*.618,1.0);var steps := 9 if arm else 5
		for step in steps:
			var corners := []
			for one in [[step,-1.0],[step,1.0],[step+1,-1.0],[step+1,1.0]]:
				var v: float = one[0]/float(steps);var frill := sin(v*26.0+float(one[1]))*.03 if arm else 0.0
				corners.append([out*(root+frill)+side*float(one[1])*(1.0-v*.7)+Vector3.DOWN*(v*long-.02),Vector2(strip/28.0,v)])
			for index in [0,1,2,1,3,2]: put.call(corners[index][0],corners[index][1],1.0 if arm else 2.0)
	tool.generate_normals();tool.index()
	return tool.commit()

func _make_jellies() -> void:
	if _jellies!=null: return
	var batch := MultiMesh.new();batch.transform_format = MultiMesh.TRANSFORM_3D;batch.use_custom_data = true;batch.mesh = _jelly_mesh();batch.instance_count = JELLIES
	var paint := ShaderMaterial.new();paint.shader = preload("res://shaders/jellyfish.gdshader")
	_jellies = MultiMeshInstance3D.new();_jellies.name = "MoonJellies";_jellies.multimesh = batch;_jellies.material_override = paint
	_jellies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_jellies.top_level = true;add_child(_jellies);_jellies.global_transform = Transform3D.IDENTITY
	_jellies.custom_aabb = AABB(Vector3.ONE*-2000,Vector3.ONE*4000);_jellies.visible = false
	for index in JELLIES:
		_jelly_at.append(Vector3(0,-9999,0));batch.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ONE*.001),Vector3(0,-9999,0)))
		batch.set_instance_custom_data(index,Color(fposmod(index*.618,1.0),0,0,0))

## Eels among the reef rocks, and the changed anglerfish in the deep. They live
## wherever the player dives; they are not part of a save.
func _make_residents() -> void:
	if not residents.is_empty(): return
	for kind in ["Eel","Eel","Angler","Angler"]:
		var animal: Node3D = load("res://scripts/dive_creature.gd").new()
		animal.species = kind;animal.visitor = true;animal.creature_id = "visitor_%d"%residents.size();animal.position = Vector3(0,-400,0)
		add_child(animal);animal.visible = false;animal.process_mode = Node.PROCESS_MODE_DISABLED;animal.collision_layer = 0;residents.append(animal)

## Moves whatever has been left far behind to a place ahead, out of near sight.
func _settle() -> void:
	var here := player.global_position;var near := _depth()>-3.0 and _floor(here)<-2.5
	if _jellies==null:
		if near: _make_jellies();_make_residents()
		return
	_jellies.visible = near
	if not near:
		for animal in residents:
			if animal.visible and animal.global_position.distance_to(here)>45.0: _sleep(animal)
		return
	for index in JELLIES:
		if _jelly_at[index].distance_to(here)<46.0: continue
		var turn := randf()*TAU;var at := here+Vector3(cos(turn),0,sin(turn))*randf_range(17,42);var bed := _floor(at)
		if bed>-4.5: continue
		at.y = randf_range(maxf(bed+2.4,-14.0),-1.9);_jelly_at[index] = at
		_jellies.multimesh.set_instance_transform(index,Transform3D(Basis(Vector3.UP,randf()*TAU).scaled(Vector3.ONE*randf_range(.55,1.15)),at))
	for animal in residents:
		if animal.visible and animal.global_position.distance_to(here)<75.0: continue
		if float(animal.respawn)>0.0: continue
		var turn := randf()*TAU;var at := here+Vector3(cos(turn),0,sin(turn))*randf_range(20,40);var bed := _floor(at);var deep: bool = animal.species=="Angler"
		if bed>(-15.0 if deep else -4.5) or (not deep and bed<-18.0): continue
		at.y = bed+(2.2 if deep else .7);animal.global_position = at;animal.home = at;animal.school_centre = at
		animal.health = animal.maximum_health();animal.visible = true;animal.collision_layer = 2;animal.process_mode = Node.PROCESS_MODE_INHERIT

func _sleep(animal: Node3D) -> void:
	animal.visible = false;animal.collision_layer = 0;animal.process_mode = Node.PROCESS_MODE_DISABLED

## Bare skin on a jelly's threads burns a little; a suit does not feel it.
func _sting(delta: float) -> void:
	_stung = maxf(0.0,_stung-delta)
	if _stung>0.0 or _jellies==null or not _jellies.visible or not player.is_swimming: return
	var suit := player.get_node_or_null("ExoSuit")
	if suit!=null and suit.get("worn")==true: return
	for at in _jelly_at:
		if at.distance_squared_to(player.global_position+Vector3.UP*.4)<1.0:
			_stung = 8.0;Stats.change_health(-2.0)
			if player.has_method("_hud_toast"): player.call("_hud_toast","Jellyfish sting. Keep clear of the threads.")
			return

func _say_voice(voice: AudioStreamPlayer3D, stream: AudioStream, at: Vector3, level: float, pitch: float = 1.0) -> void:
	if stream==null: voice.stop();return
	# A whale and the shaking sea bed carry far; everything else is a near sound.
	var great: bool = stream==VOICES.whale or stream==VOICES.quake
	voice.unit_size = 11.0 if great else 4.5;voice.max_distance = 170.0 if great else 75.0
	voice.stream = stream;voice.global_position = at;voice.volume_db = level;voice.pitch_scale = pitch;voice.play()

func _nova(text: String) -> void:
	var hud := player.get_node_or_null("CanvasLayer/CombatHUD")
	if hud!=null and hud.has_method("say"): hud.say("NOVA",text)
