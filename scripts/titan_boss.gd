extends Node3D
## One of AEON's colossal machines and the fight against it, in three acts:
##  1 KNEE ARMOUR    break the plates on both knees, then hook a leg and pull
##  2 SHOULDER LOCKS climb its back (titan_rider.gd) and break the two locks
##  3 POWER CORE     get the hatch open and strike the core before it shuts
## Two of them stand up again between the acts (spec().rises), one vents its own
## hatch (spec().vents). Every blow is shown first: a raised arm, a circle on the
## ground, a sweep of light. The moves it shares with the others are here, what
## its own hardware does is in titan_powers.gd. As its health drops it gets
## faster and brings out more (tier). It raises a guard that turns shots from the
## front, needs a moment to recover after a big attack, and breaks down for a
## second or two when it is hurt a lot in a short time.
signal destroyed(titan: Node3D)
const KINDS := preload("res://scripts/titan_kinds.gd").KINDS
const VISUAL := preload("res://scripts/titan_visual.gd")
const PART := preload("res://scripts/titan_part.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const HATCH_TIME := 7.5
const HOOK_REACH := 17.0
const POWERS := preload("res://scripts/titan_powers.gd")
const PHASES := {"armour":["KNEE ARMOUR","Break both knee plates. Then hook a leg and pull it down."],
	"seals":["SHOULDER LOCKS","It is down. Climb its back and break both locks."],
	"core":["POWER CORE","Hook the hatch open, then strike the core before it shuts."]}
## Blows for when the survivor stands close.
const CLOSE := ["slam","sweep","claw","spin","gore","vent","nova","saw","combo","bash"]
const GUARD_ARC := 1.22        # 70 degrees either side of its front
var species := "Reefback"
var player: CharacterBody3D
var director: Node
var home := Vector3.ZERO
var roam := 17.0
var stunned := 0.0            # machines use this for FINISH; a titan never does
var dying := false
var velocity := Vector3.ZERO
var phase := "armour"
var act := "wake"
var visual: Node3D
var size := 1.0
var health := 1.0             # share of the current act's bar, for the HUD
var max_health := 1.0
var knees: Array[float] = [1.0,1.0]
var knee_full := 1.0
var seals: Array[int] = [3,3]
var core_left := 3.0
var hatch := 0.0              # seconds the lid stays open
var _core_full := 3.0
var _seal_full := 3
var _open := 0.0
var _t := 0.0
var _age := 0.0
var _rest := 1.6
var _last := ""
var _pose := {}
var _gait := 0.0
var _foot := 0
var _flash := 0.0
var _heat := 1.0
var _aim := Vector3.ZERO
var _done := 0
var _side := 1.0
var _bodies: Dictionary = {}
var _rids: Array[RID] = []
var _stones: Array[Node] = []
var _rocks: Array[Dictionary] = []
var _marks: Array[Dictionary] = []
var _spikes: Array[Dictionary] = []
var _rubble: Array[Dictionary] = []
var _rope: MeshInstance3D
var _rope_to: Node3D
var _light: OmniLight3D
var _buck_wait := 7.0
var _buck := 0.0
var _swat := 6.0
var arrival: Node3D           # titan_arrival.gd, while it is still on its way
var _spike_skin: Material
var _tree: Node3D             # the tree it means to pull up
static var _spike_mesh: Mesh
var powers: Node3D
var tier := 0                 # 0 calm, 1 angry, 2 furious
var brace := 0.0              # what holds it up after it has risen again
var risen := false
var _next := "seals"          # the act that follows when it falls
var _bite := 0.0              # pause between bites of a lasting weapon
var _pressure := 0.0          # damage taken in the last moments
var _glitch_wait := 4.0
var _glitch_time := 1.4
var _open_time := 1.2
var _guard_wait := 5.0
var _said_blocked := 0.0
var _chain := 0
var _cable := false
var _vent_wait := 4.0
var _blind: Array[RID] = []

static func create(kind: String) -> Node3D:
	var made: Node3D = load("res://scripts/titan_boss.gd").new();made.species = kind;return made

func spec() -> Dictionary: return KINDS[species]
func arrive() -> void:
	arrival = preload("res://scripts/titan_arrival.gd").new();arrival.begin(self,str(spec().arrive))
func arriving() -> bool: return is_instance_valid(arrival) and not arrival.done
func is_titan() -> bool: return true
func stone_bodies() -> Array[RID]: return _rids
func charging() -> bool: return (act in ["slam","sweep","charge","line","tree"] or POWERS.WORDS.has(act)) and _t<.9
func leave() -> void: pass
func quick() -> float: return float(spec().pace)*(1.0+.15*tier)
func blind_rids() -> Array[RID]: return _blind
func weary() -> bool: return act in ["reel","glitch","recover"]
func rider() -> Node: return player.get_node("TitanRider")

func _ready() -> void:
	name = "Titan"+species
	add_to_group("robot");add_to_group("titan")
	size = float(spec().size)
	knee_full = float(spec().knee);knees = [knee_full,knee_full]
	_seal_full = int(spec().seal);seals = [_seal_full,_seal_full]
	_core_full = float(spec().core);core_left = _core_full
	visual = VISUAL.new();visual.scale = Vector3.ONE*size;add_child(visual)
	visual.build(species,spec())
	_pose = VISUAL.kneel();visual.pose(_pose)
	for index in 2:
		var mirror := index==0
		_body("knee%d"%index,visual.knees[index],"Knee",2,false,AABB(Vector3(-.48,-.58,-.72),Vector3(.96,1.16,.55)))
		_body("seal%d"%index,visual.seals[index],"Seal",2,false,AABB(Vector3(-.52,-.2,-.52),Vector3(1.05,.44,1.05)))
		_body("shin",visual.legs[index][1],"Shin",3,mirror);_body("thigh",visual.legs[index][0],"Thigh",2,mirror);_body("foot",visual.legs[index][2],"Foot",3,mirror)
		_body("arm",visual.arms[index][1],"ForeL" if mirror and VISUAL.mesh(species,"ForeL")!=null else "ForeR",2,mirror)
	for leg in visual.extra: _body("shin",leg[1],"Shin",3);_body("thigh",leg[0],"Thigh",2);_body("foot",leg[2],"Foot",3)
	# A body that hangs low is solid: nobody walks through its hull.
	var wide: float = visual.frame.shoulder.x
	_body("torso",visual.torso,"",3 if species=="Reefback" else 2,false,AABB(Vector3(-wide,.05,-1.05),Vector3(wide*2.0,3.0,2.05)))
	_body("head",visual.head,"",2,false,AABB(Vector3(-.6,-.2,-.9),Vector3(1.2,1.4,1.4)))
	_body("core",visual.core,"",0,false,AABB(Vector3(-.55,-.55,-.5),Vector3(1.1,1.1,1.0)))
	_blind = _rids.duplicate();_blind.append(player.get_rid())
	powers = POWERS.new();add_child(powers);powers.setup(self)
	_light = OmniLight3D.new();_light.light_color = (spec().fire as Color).lerp(Color(1.0,.86,.70),.5);_light.omni_range = 5.0*size;_light.light_energy = 1.4;_light.shadow_enabled = false
	visual.torso.add_child(_light);_light.position = Vector3(0,1.3,-1.6)
	_rope = MeshInstance3D.new();_rope.top_level = true;_rope.visible = false
	var cord := CylinderMesh.new();cord.top_radius = .022;cord.bottom_radius = .022;cord.height = 1.0;cord.radial_segments = 6;cord.rings = 1
	_rope.mesh = cord
	var fibre := StandardMaterial3D.new();fibre.albedo_color = Color(.50,.38,.22);fibre.roughness = .95;_rope.material_override = fibre
	add_child(_rope)

## A box round a part, taken from the part itself unless one is given.
func _body(part: String, bone: Node3D, from: String, layer: int, mirror: bool = false, room: AABB = AABB()) -> void:
	var made := PART.new();made.name = "Hit_"+part;made.titan = self;made.part = part;made.species = species;made.sync_to_physics = false
	made.collision_layer = layer;made.collision_mask = 0
	var mesh := VISUAL.mesh(species,from) if not from.is_empty() else null
	if mesh!=null: room = mesh.get_aabb();room = AABB(room.position+room.size*.05,room.size*.90)
	elif room.size==Vector3.ZERO: room = AABB(Vector3(-.45,-1.7,-.45),Vector3(.9,1.6,.9))
	if mirror: room.position.x = -room.end.x
	var shape := CollisionShape3D.new();var cube := BoxShape3D.new();cube.size = room.size;shape.shape = cube;shape.position = room.get_center()
	made.add_child(shape);bone.add_child(made);made.position = Vector3.ZERO
	if part.begins_with("knee") or part.begins_with("seal") or part=="core": made.add_to_group("huntable_animal")
	_bodies[part] = made;_stones.append(made);_rids.append(made.get_rid())

# ------------------------------------------------------------ what to aim at
func knee_point(index: int) -> Vector3: return (visual.knees[index] as Node3D).to_global(Vector3(0,.02,-.62))
func seal_point(index: int) -> Vector3: return visual.seals[index].to_global(Vector3(0,.12,0))
func core_point() -> Vector3: return visual.core.global_position
func knees_broken() -> bool: return knees[0]<=0.0 and knees[1]<=0.0 and brace<=0.0
func seals_broken() -> bool: return seals[0]<=0 and seals[1]<=0

func weak_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	match phase:
		"armour":
			for index in 2:
				if knees[index]>0.0 or brace>0.0: out.append(knee_point(index))
			if out.is_empty(): out.append(visual.legs[0][2].global_position);out.append(visual.legs[1][2].global_position)
		"seals":
			for index in 2:
				if seals[index]>0: out.append(seal_point(index))
		"core": out.append(core_point() if hatch>0.0 else visual.lid.to_global(Vector3(0,-.85,.3)))
	return out

## Guns, Nova and the lens aim here: the nearest weak point still standing.
func chest() -> Vector3:
	var best: Vector3 = visual.torso.to_global(Vector3(0,1.5,0));var near := INF
	for at in weak_points():
		var far := at.distance_squared_to(player.global_position)
		if far<near: near = far;best = at
	return best

func bar() -> Array:
	match phase:
		"armour": return [clampf(brace/(knee_full*.7),0,1)] if risen else [clampf(knees[0]/knee_full,0,1),clampf(knees[1]/knee_full,0,1)]
		"seals": return [float(seals[0])/_seal_full,float(seals[1])/_seal_full]
	var out: Array = []
	for index in int(_core_full): out.append(clampf(core_left-index,0,1))
	return out

func state_text() -> String:
	match phase:
		"armour": return "HOOK THE LEG" if knees_broken() else "STAGGERED" if act=="reel" else "MALFUNCTION" if act=="glitch" else "OPEN" if act=="recover" else "GUARD UP" if act=="guard" else ""
		"seals": return "ON ITS BACK" if rider().active else "CLIMB ITS BACK"
	return "HATCH OPEN" if hatch>0.0 else "PRESSURE RISING" if spec().get("vents",false) else "HATCH CLOSED"

# -------------------------------------------------------------------- damage
func take_hit(amount: float, at: Vector3, source: Node = null) -> bool:
	var best := "";var near := INF
	for index in 2:
		if phase=="armour" and (knees[index]>0.0 or brace>0.0) and at.distance_to(knee_point(index))<near: near = at.distance_to(knee_point(index));best = "knee%d"%index
	if phase=="core" and hatch>0.0: best = "core"
	return strike(best,amount,at,source)
func take_projectile_damage(amount: float, source: Node = null) -> void: take_hit(amount,chest(),source)
func take_damage(amount: float, source: Node = null) -> void: take_hit(amount,chest(),source)

## True when the blow landed on something that matters.
func strike(part: String, amount: float, at: Vector3, source: Node = null) -> bool:
	if dying or act=="wake" or amount<=0.0: return false
	var helper := source!=null and source!=player      # friends wear it down; the last blow is the survivor's
	if part.begins_with("knee") and phase=="armour":
		var index := int(part.right(1))
		if knees[index]<=0.0 and brace<=0.0: return false
		var from: Vector3 = source.global_position if source is Node3D else player.global_position
		var front := _in_front(from)
		if act=="guard" and front: _block(at);return false
		var worth := amount*(2.0 if act=="reel" else 1.6 if act=="glitch" else 1.35 if act=="recover" or act=="guard" else 1.0)
		var left := brace if knees[index]<=0.0 else knees[index]
		if helper: worth = minf(worth,left-knee_full*.12)
		if worth<=0.0: return false
		_flash = 1.0;_pressure += worth
		_report(worth,weary() or act=="guard",at)
		if knees[index]<=0.0:
			brace -= worth
			if brace<=0.0: _joints_gone(at)
			return true
		knees[index] -= worth
		if knees[index]<=0.0: _break_knee(index)
		elif _pressure>knee_full*.34 and _glitch_wait<=0.0 and act in ["walk","guard","recover"] or _pressure>knee_full*.60 and _glitch_wait<=0.0 and not act in ["wake","hooked","reel","glitch"] and not powers.held: _glitch()
		_temper()
		return true
	if part.begins_with("seal") and phase=="seals" and rider().active:
		return false              # only a hand on its back can break a seal: seal_blow()
	if part=="core" and phase=="core" and hatch>0.0:
		var share := amount/140.0
		if helper: share = minf(share,core_left-.35)
		if share<=0.0: return false
		_core_blow(share,at);return true
	director.player.call("play_world_sfx",CONTACT.pick("robot_hit"),-9.0,at)
	return false

## Its raised arm or shield stands between the shot and the machine.
func _in_front(from: Vector3) -> bool:
	var to := from-global_position
	return absf(angle_difference(rotation.y,atan2(-to.x,-to.z)))<GUARD_ARC
func _block(at: Vector3) -> void:
	var out := (player.global_position-at).normalized()
	director.effects.sparks(at,out,14,Color(1.0,.86,.55));director.effects.flare_light(at,Color(1,.8,.5),2.0,.08)
	player.call("play_world_sfx",CONTACT.pick("boss_clang"),0.0,at)
	if _age-_said_blocked>2.2: _said_blocked = _age;_say("BLOCKED","GO ROUND IT OR WAIT",1.2)

## 1.0 whole, 0.0 finished: which act it is in and how far that act has come.
func vigour() -> float:
	match phase:
		"armour": return (.30 if _next=="core" else .42)+.10*brace/maxf(1.0,knee_full*.7) if risen else .5+.25*(maxf(0,knees[0])+maxf(0,knees[1]))/knee_full
		"seals": return .30+.10*(maxi(0,seals[0])+maxi(0,seals[1]))/_seal_full
	return .30*core_left/_core_full

## Hurt enough, it speeds up and brings out weapons it had held back.
func _temper() -> void:
	var now := 0 if vigour()>.80 else 1 if vigour()>.58 else 2
	if now<=tier: return
	tier = now
	_say("IT IS ANGRY" if tier==1 else "IT IS FURIOUS","NEW ATTACKS · FASTER",2.0)
	player.call("play_world_sfx",CONTACT.pick("boss_roar"),3.0,head_at());director.shake(.5)

## Too much at once: its systems stutter and it stands open.
func _glitch(seconds: float = 0.0) -> void:
	_pressure = 0.0;_glitch_wait = 11.0;_glitch_time = seconds if seconds>0.0 else randf_range(1.3,1.9)
	_start("glitch");_say("SYSTEM FAULT","STRIKE NOW · MORE DAMAGE",1.6)
	player.call("play_world_sfx",CONTACT.pick("boss_glitch"),3.0,head_at())

func _joints_gone(at: Vector3) -> void:
	brace = 0.0;_crumble(at,5,.30);director.explosion(at,.7);director.shake(.6);director.slow(.35,.5)
	_say("ITS LEGS GIVE WAY","HOOK A LEG AND PULL",2.2);_start("reel")

## Back on its feet between two acts; only its leg joints hold it now.
func _rise(after: String) -> void:
	_next = after;risen = true;brace = knee_full*.7;phase = "armour";_guard_wait = 6.0
	rider().leap_clear();_start("rise")
	for index in 2: (_bodies["knee%d"%index] as CollisionObject3D).collision_layer = 2
	if director.hud()!=null: director.hud().card("IT RISES AGAIN","Shoot the open leg joints, then hook a leg once more.")
	player.call("play_world_sfx",CONTACT.pick("boss_roar"),4.0,head_at())
	_temper()

func _report(amount: float, critical: bool, at: Vector3) -> void:
	health = 1.0
	director.noise()
	director.player.call("play_world_sfx",CONTACT.pick("critical" if critical else "robot_hit"),-5.0,at)
	if director.hud()!=null: director.hud().hit(self,amount,critical,false)

func _break_knee(index: int) -> void:
	var plate := visual.knees[index] as MeshInstance3D
	var at := knee_point(index)
	plate.visible = false;(_bodies["knee%d"%index] as CollisionObject3D).collision_layer = 0
	_crumble(at,6,.34)
	director.explosion(at,.7);director.shake(.6);director.slow(.35,.5)
	_say("PLATE BROKEN","ONE KNEE LEFT" if not knees_broken() else "HOOK A LEG AND PULL",2.2)
	if act not in ["reel"]: _start("reel")

## The survivor's hook flies to the nearer leg and the rope pulls it over.
func can_hook() -> bool:
	return phase=="armour" and knees_broken() and act not in ["hooked","wake"] and not dying and player.global_position.distance_to(global_position)<HOOK_REACH
func hook_leg() -> void:
	if not can_hook(): return
	var near := 0 if visual.legs[0][2].global_position.distance_to(player.global_position)<visual.legs[1][2].global_position.distance_to(player.global_position) else 1
	_rope_to = visual.legs[near][2];_rope.visible = true
	player.call("play_action","throw_spear",.7,_rope_to.global_position)
	player.call("play_world_sfx",CONTACT.pick_action("line_whiz"),-2.0)
	_start("hooked")

func seal_blow(index: int) -> void:
	if phase!="seals" or seals[index]<=0: return
	seals[index] -= 1;_flash = 1.0
	var at := seal_point(index)
	director.effects.sparks(at,Vector3.UP,16,spec().fire);director.effects.dust(at,.7);director.shake(.35)
	_report(100.0/_seal_full,seals[index]==0,at)
	if seals[index]>0: return
	visual.seals[index].visible = false
	_crumble(at,6,.30);director.explosion(at,.6);director.slow(.35,.6);_buck_wait = minf(_buck_wait,2.4)
	var rises := str(spec().get("rises",""))
	if seals_broken():
		if rises=="core": _rise("core")
		else: _enter("core")
	elif rises=="seals": _rise("seals")
	else: _say("LOCK BROKEN","ONE LEFT",1.8)

func can_open() -> bool: return phase=="core" and hatch<=0.0 and not dying
func open_hatch() -> void:
	if not can_open(): return
	hatch = HATCH_TIME;_rope_to = visual.lid;_rope.visible = true
	player.call("play_world_sfx",CONTACT.pick_action("line_whiz"),-3.0)
	player.call("play_world_sfx",CONTACT.pick_action("door_open"),0.0,visual.lid.global_position)
	director.effects.dust(visual.lid.global_position,1.0);director.shake(.3)
	(_bodies.core as CollisionObject3D).collision_layer = 2

func core_strike() -> void:
	if phase=="core" and hatch>0.0: _core_blow(1.0,core_point())
func _core_blow(worth: float, at: Vector3) -> void:
	core_left -= worth;_flash = 1.0
	_report(worth*100.0,true,at);_temper()
	director.effects.sparks(at,visual.torso.global_basis.z.normalized(),12,spec().fire)
	if worth>=.9:
		director.effects.ring(at,.3,3.2*size,.4,Color(spec().fire,.8));director.effects.flare_light(at,spec().fire,4.0,.3);director.shake(.6);director.slow(.3,.45)
	if core_left<=.01: _die()

# ----------------------------------------------------------------- the acts
func _say(title: String, sub: String, seconds: float = 2.2) -> void:
	if director.hud()!=null: director.hud().warn(title,sub,seconds)
func _card(next: String) -> void:
	var words: String = PHASES[next][1]
	if next=="core" and spec().get("vents",false): words = "Pressure throws its hatch open by itself. Be there, and strike the core."
	if director.hud()!=null: director.hud().card(PHASES[next][0],words)

func _enter(next: String) -> void:
	phase = next;_t = 0.0;risen = false
	powers.end();_card(next);_temper()
	if next=="seals": player.call("_hud_toast","CLIMB: stand by its side and press USE",4.0)

func _start(next: String) -> void:
	var was := act
	act = next;_t = 0.0;_done = 0;_bite = 0.0
	if _cable: cable(Vector3.INF,Vector3.INF)
	if POWERS.WORDS.has(was) or powers.held: powers.end()
	if POWERS.WORDS.has(next):
		powers.begin(next);_say(POWERS.WORDS[next][0],POWERS.WORDS[next][1],POWERS.WORDS[next][2])
	_aim = player.global_position
	_side = -1.0 if to_local(player.global_position).x<0.0 else 1.0
	match next:
		"slam": _say("OVERHEAD SLAM","JUMP AS IT LANDS",1.2)
		"sweep": _say("SWEEP","STEP BACK OR JUMP",1.1)
		"tree": _say("IT WANTS THAT TREE","GET BEHIND A WALL",1.8)
		"throw": _say("WRECKAGE","LEAVE THE CIRCLE",1.3)
		"burst": _say("THE GROUND BREAKS","KEEP MOVING",1.4)
		"line": _say("FISSURE","STEP ASIDE",1.2)
		"charge": _say("IT WILL CHARGE","MAKE IT HIT A WALL",1.4)
		"guard": _say("GUARD UP","GO ROUND IT OR WAIT",1.6);player.call("play_world_sfx",CONTACT.pick("boss_hydraulic"),2.0,global_position+Vector3.UP*3.0)
	if next in ["slam","throw","tree","charge","line","burst","sweep"]:
		player.call("play_world_sfx",CONTACT.pick("boss_hydraulic"),1.0,head_at())

func head_at() -> Vector3: return visual.head.global_position

## Everything it may use now: more once it is hurt.
func arsenal() -> Array:
	var out: Array = (spec().moves as Array).duplicate()
	for index in mini(tier,(spec().fury as Array).size()): out.append_array(spec().fury[index])
	return out

func _choose() -> void:
	var far := Vector2(player.global_position.x-global_position.x,player.global_position.z-global_position.z).length()
	var near := far<6.2*size;var all := arsenal()
	if _guard_wait<=0.0 and _pressure>knee_full*.10 and _last!="guard" and far<26.0:
		_guard_wait = randf_range(9.0,13.0);_last = "guard";_start("guard");return
	var list := all.filter(func(move: String) -> bool: return CLOSE.has(move)==near)
	if near: list.append_array(["slam","sweep"])
	elif list.size()<3: list.append("throw")
	if near and randf()<.35: list = all.filter(func(move: String) -> bool: return not CLOSE.has(move) and move not in ["charge","leap"])
	list.erase(_last)
	if list.has("drones") and get_tree().get_nodes_in_group("boss_drone").size()>0: list.erase("drones")
	if list.has("tree"):
		_tree = _find_tree()
		if _tree==null: list.erase("tree")
	if list.is_empty(): list.append("slam")
	_last = list[randi()%list.size()]
	_chain = 0;_start(_last)

func _physics_process(delta: float) -> void:
	delta = minf(delta,.1)
	_age += delta;_t += delta
	_flash = maxf(0.0,_flash-delta*4.0)
	_pressure = maxf(0.0,_pressure-knee_full*.075*delta);_glitch_wait -= delta;_guard_wait -= delta
	if not is_instance_valid(player) or not is_instance_valid(director): queue_free();return
	_fly_rocks(delta);_grow_spikes(delta);_run_marks(delta)
	if dying: _collapse(delta);return
	if director.scene_playing() and act!="wake": _apply(VISUAL.stand() if phase=="armour" else VISUAL.kneel(),3.0,delta);return
	visual.run_tools(delta)
	if phase=="armour": _fight(delta)
	else: _kneeling(delta)
	_glow(delta);_draw_rope()

func _glow(delta: float) -> void:
	var goal := 1.0+.25*sin(_age*2.3)+(1.6 if charging() else 0.0)+(.8 if phase=="core" else 0.0)
	if act=="glitch": _heat = randf_range(.05,1.9) if randf()<.45 else _heat       # its lights stutter
	elif act=="recover": goal *= .45
	_heat = lerpf(_heat,goal+tier*.18,1.0-exp(-4.0*delta))
	_light.light_energy = .9*_heat
	for part in visual.parts:
		part.set_instance_shader_parameter("hit_flash",_flash);part.set_instance_shader_parameter("heat",_heat)
	hatch = maxf(0.0,hatch-delta)
	var open := 1.0 if hatch>0.0 else 0.0
	var before := _open
	_open = move_toward(_open,open,delta*(2.6 if open>0.0 else 4.5))
	visual.lid.rotation.x = -2.05*smoothstep(0,1,_open)
	if before>0.0 and _open==0.0:
		player.call("play_world_sfx",CONTACT.pick("boss_clang"),2.0,visual.lid.global_position);director.shake(.5)
		(_bodies.core as CollisionObject3D).collision_layer = 0;_buck_wait = minf(_buck_wait,1.6)

func _apply(goal: Dictionary, rate: float, delta: float) -> void:
	_pose = VISUAL.blend(_pose,goal,1.0-exp(-rate*delta));visual.pose(_pose)

func _ground(at: Vector3) -> float:
	var skip := _rids.duplicate();skip.append(player.get_rid())
	for unused in 4:
		var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*7.0,at+Vector3.DOWN*9.0,1,skip)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty(): return -INF
		var node := hit.collider as Node
		if Vector3(hit.normal).y>.55 and not node.is_in_group("breakable_cover") and not node.is_in_group("wild_plant"): return Vector3(hit.position).y
		skip.append(hit.rid)
	return -INF

func _face(at: Vector3, rate: float, delta: float) -> void:
	var to := at-global_position
	if Vector2(to.x,to.z).length()>.3: rotation.y = rotate_toward(rotation.y,atan2(-to.x,-to.z),rate*delta)

## Moves over the island; false when the sea, a cliff or its own ground's edge stops it.
func _advance(way: Vector3, speed: float, delta: float) -> bool:
	var next := global_position+way*speed*delta
	var y := _ground(next)
	if y==-INF or y<director.effects.surfaces.height(next)-.5 or absf(y-global_position.y)>1.6 or Vector2(next.x-home.x,next.z-home.z).length()>roam: velocity = Vector3.ZERO;return false
	velocity = way*speed
	if act=="walk": _smash_cover(next+way*1.2*size,.9*size)      # a wall in its way is no wall
	global_position = Vector3(next.x,lerpf(global_position.y,y,1.0-exp(-7.0*delta)),next.z)
	return true

func _step(pose: Dictionary, speed: float, delta: float) -> void:
	if speed<=0.0: return
	var stride: float = 2.6*size*visual._limb
	_gait += speed*delta/stride
	var foot := int(_gait)%2
	if foot!=_foot:
		_foot = foot
		var at: Vector3 = visual.legs[foot][2].global_position+Vector3.DOWN*.3*size
		director.effects.dust(at,1.1*size);player.call("play_world_sfx",CONTACT.pick("boss_step"),2.0,at)
		director.shake(clampf(3.2*size/maxf(3.0,at.distance_to(player.global_position)),0,.45))
	for index in 2:
		var p := fposmod(_gait+index,2.0)
		# Half the time a foot carries the body backwards, half it swings ahead.
		var z := lerpf(-1.05,1.05,p) if p<1.0 else lerpf(1.05,-1.05,smoothstep(0,1,p-1.0))
		pose.feet[index] = Vector3(pose.feet[index].x,sin((p-1.0)*PI)*.75 if p>1.0 else 0.0,z)
	pose.hip += Vector3(sin(_gait*PI)*.14,absf(sin(_gait*PI))*.10-.10,0)
	pose.hands[0] += Vector3(0,0,sin(_gait*PI)*.75);pose.hands[1] -= Vector3(0,0,sin(_gait*PI)*.75)

func _fight(delta: float) -> void:
	var pose := VISUAL.stand()
	var body := player.global_position
	var far := Vector2(body.x-global_position.x,body.z-global_position.z).length()
	var pace := quick()
	var rate := 5.0
	match act:
		"wake":
			if arriving():
				pose = arrival.step(delta);_t = minf(_t,.1) if arriving() else _t
				_pose = pose;visual.pose(pose);return
			rate = 1.5
			if _t<.8: pose = VISUAL.kneel()
			if _done==0 and _t>.8: _done = 1;director.shake(.8);director.effects.dust(global_position,3.0);player.call("play_world_sfx",CONTACT.pick("explosion"),-4.0,global_position)
			if _t>3.4: _card("armour");_start("walk");_rest = 1.2
		"walk":
			_rest -= delta*pace
			var way := Vector3(body.x-global_position.x,0,body.z-global_position.z).normalized()
			_face(body,.9*pace,delta)
			if far>4.6*size and _advance(way,1.75*size*pace,delta): _step(pose,1.75*size*pace,delta)
			elif Vector2(global_position.x-home.x,global_position.z-home.z).length()>roam-1.0: _advance((home-global_position).normalized(),1.2,delta)
			pose.hip.y += .05*sin(_age*1.6);pose.look = Vector3(.22,clampf(angle_difference(rotation.y,atan2(-way.x,-way.z)),-.6,.6),0)
			if _rest<=0.0 and Stats.health>0.0 and far<34.0: _choose()
		"slam":
			if _t<1.15/pace: _face(body,1.4,delta);pose.hands = [Vector3(-.75,7.6,-.7),Vector3(.75,7.6,-.7)];pose.back = Vector3(.12,0,0);_aim = global_position-global_basis.z*visual.reach*size;rate = 4.5
			else:
				rate = 17.0
				pose.hands = [Vector3(-.75,.85,-3.8),Vector3(.75,.85,-3.8)];pose.back = Vector3(-.75,0,0);pose.hip = Vector3(0,3.1,.2);pose.look = Vector3(.5,0,0)
				if _done==0 and _t>1.15/pace+.18: _done = 1;_shockwave(_aim,5.6*size,17.0)
			if _t>1.15/pace+.85: _recover(1.1)
		"sweep":
			var arm := 0 if _side<0 else 1
			if _t<.85/pace:
				_face(body,1.2,delta);pose.hands[arm] = Vector3(_side*4.0,3.4,1.1);pose.back = Vector3(-.35,-_side*.75,0);rate = 5.0
			else:
				var u := clampf((_t-.85/pace)/.42,0,1);rate = 20.0
				var turn := lerpf(1.25,-1.15,u)*_side
				pose.hands[arm] = Vector3(sin(turn)*4.3,1.15,-cos(turn)*4.3);pose.back = Vector3(-.75,turn*-.55,0);pose.hip.y = 3.3
				if _done==0 and u>.45:
					_done = 1;director.effects.dust(global_position-global_basis.z*3.6*size,2.0*size);player.call("play_world_sfx",CONTACT.pick_action("swing"),4.0,global_position)
					var local := to_local(body)
					if far<5.6*size and local.z<1.0 and player.is_on_floor(): _hit_player(15.0,(body-global_position).normalized()*7.0+Vector3.UP*3.5)
					_smash_cover(global_position-global_basis.z*3.2*size,3.4*size)
			if _t>.85/pace+1.1: _calm(1.4)
		"throw":
			if _t<.75: _face(body,1.4,delta);pose.hands[1] = Vector3(1.9,.8,-2.0);pose.back = Vector3(-.8,-.2,0);pose.hip.y = 3.0;rate = 6.0
			elif _t<1.55/pace+.25:
				_face(body,1.4,delta);pose.hands[1] = Vector3(1.7,6.9,1.0);pose.back = Vector3(.1,-.5,0)
				if _done==0: _done = 1;_lift_rock()
			else:
				pose.hands[1] = Vector3(.6,4.4,-3.4);pose.back = Vector3(-.5,.5,0);rate = 16.0
				if _done==1: _done = 2;_hurl()
			if _t>2.7: _calm(1.3)
		"guard":
			# Shield or forearms in front of the knees; it turns slower than you walk.
			_face(body,.42,delta);pose.hip.y = 3.35;pose.back = Vector3(-.50,0,0);pose.look = Vector3(.05,0,0);rate = 7.0
			pose.hands = [Vector3(-.35,2.5,-2.9),Vector3(1.0,2.3,-2.6)] if species!="Stonekeeper" else [Vector3(.05,2.7,-3.0),Vector3(3.0,3.4,.6)]
			if _t>3.4:
				if spec().get("counter","")!="" and far<8.0*size: _start(str(spec().counter))
				else: _calm(.5)
		"glitch":
			var jerk := Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1))*(.16 if int(_t*14.0)%3!=0 else .0)
			pose.hip = Vector3(.12,3.45,.2)+jerk;pose.lean = Vector3(-.1,0,jerk.x);pose.back = Vector3(-.55,jerk.y*1.4,jerk.z);pose.look = Vector3(.5,jerk.x*3.0,jerk.y*2.0)
			pose.hands = [Vector3(-2.2,1.7,-1.4)+jerk*2.0,Vector3(2.2,1.9,-1.2)-jerk*2.0];rate = 16.0
			if int(_t*7.0)!=int((_t-delta)*7.0):
				var from: Vector3 = [head_at(),visual.arms[0][1].global_position,visual.arms[1][0].global_position,visual.torso.to_global(Vector3(0,1.2,-1.0))][randi()%4]
				director.effects.sparks(from,Vector3(randf_range(-1,1),.5,randf_range(-1,1)).normalized(),10,Color(.75,.9,1.0));director.effects.flare_light(from,Color(.6,.8,1.0),3.0,.09)
			if _t>_glitch_time: _calm(.7)
		"recover":
			pose.hip.y = 3.45+.05*sin(_t*6.0);pose.back = Vector3(-.60,0,0);pose.look = Vector3(.50,0,0);pose.hands = [Vector3(-2.1,1.8,-1.7),Vector3(2.1,1.8,-1.7)];rate = 5.0
			if _t>_open_time: _calm(.6)
		"rise":
			rate = 2.6
			if _t<.5: pose = VISUAL.kneel()
			if _done==0 and _t>.6: _done = 1;director.shake(.7);director.effects.dust(global_position,3.0*size)
			if _t>2.4: _calm(.6)
		"tree":
			# Walks to the tree, pulls it up by the roots, lifts it and hurls it.
			if _done==0:
				if not _tree_stands(_tree): _calm(.4);return
				var to := Vector3(_tree.global_position.x-global_position.x,0,_tree.global_position.z-global_position.z)
				_face(_tree.global_position,2.4*pace,delta)
				if to.length()>3.3*size and _advance(to.normalized(),3.4*size*pace,delta): _step(pose,3.4*size*pace,delta)
				elif to.length()>4.6*size: _start("throw");return
				else: _done = 1;_t = 0.0;player.call("play_world_sfx",CONTACT.pick("robot_charge"),0.0,head_at())
				if _t>5.0: _start("throw");return
			elif _done==1:
				pose.hands = [Vector3(-.7,1.5,-3.0),Vector3(.8,1.9,-3.0)];pose.back = Vector3(-.7,0,0);pose.hip.y = 3.0;rate = 6.0
				if _t>.55 and int(_t*8.0)!=int((_t-delta)*8.0): director.effects.dust(_tree.global_position,1.0);director.shake(.2)
				if _t>1.05: _done = 2;_t = 0.0;_uproot(_tree)
			elif _done==2:
				_face(body,2.6,delta);pose.hands = [Vector3(-.9,6.9,.2),Vector3(1.7,7.1,.5)];pose.back = Vector3(.12,-.25,0)
				if _t>1.25/pace: _done = 3;_t = 0.0;_hurl()
			else:
				pose.hands = [Vector3(-.6,3.4,-3.2),Vector3(.9,4.2,-3.5)];pose.back = Vector3(-.55,.3,0);rate = 16.0
				if _t>1.1: _calm(1.6)
		"burst":
			if _t<.9: pose.hands = [Vector3(-1.8,6.8,-.4),Vector3(1.8,6.8,-.4)]
			else: pose.hands = [Vector3(-1.6,.8,-2.6),Vector3(1.6,.8,-2.6)];pose.hip = Vector3(0,2.6,.2);pose.back = Vector3(-.8,0,0);rate = 13.0
			if _t>1.1+_done*.70 and _done<4:
				_done += 1
				_mark(body+player.velocity*Vector3(1,0,1)*.35,1.75,.85,"spike",13.0)
				if _done==1: director.shake(.6);director.effects.dust(global_position-global_basis.z*2.6*size,1.8*size)
			if _t>4.1: _recover(1.0)
		"line":
			if _t<1.0: _face(body,1.6,delta);pose.hands = [Vector3(-1.6,3.0,-1.0),Vector3(1.1,7.4,.2)];_aim = body
			else:
				pose.hands = [Vector3(-1.6,3.0,-1.0),Vector3(.5,.8,-3.8)];pose.back = Vector3(-.8,.3,0);pose.hip.y = 3.1;rate = 16.0
				if _done==0:
					_done = 1;director.shake(.7)
					var way := Vector3(_aim.x-global_position.x,0,_aim.z-global_position.z).normalized()
					for lane in ([0.0] if size<1.0 else [-.30,0.0,.30]):
						for step in 8: _mark(global_position+way.rotated(Vector3.UP,lane)*(3.8*size+step*2.0),1.15,.50+step*.13,"spike",14.0)
			if _t>3.0: _calm(1.5)
		"charge":
			if _t<1.15: _face(body,2.2,delta);pose.back = Vector3(-.85,0,0);pose.look = Vector3(.1,0,0);pose.hip = Vector3(0,3.2,.8);pose.hands = [Vector3(-1.7,1.9,-1.9),Vector3(1.7,1.9,-1.9)];_aim = body
			else:
				pose.back = Vector3(-.85,0,0);pose.look = Vector3(-.15,0,0);pose.hip = Vector3(0,3.3,-.2);pose.hands = [Vector3(-2.0,2.4,-1.2),Vector3(2.0,2.4,-1.2)];rate = 12.0
				var way := -global_basis.z
				_step(pose,7.6*pace,delta)
				var moved := _advance(way,7.6*pace,delta)
				var nose := global_position+way*2.0*size
				if _done==0 and Vector2(body.x-nose.x,body.z-nose.z).length()<2.0*size and absf(body.y-global_position.y)<3.0: _done = 1;_hit_player(18.0,way*9.0+Vector3.UP*4.0)
				if _smash_cover(nose+Vector3.UP,2.0*size)>0: _start("reel");_say("IT HIT THE WALL","STRIKE THE KNEES · DOUBLE DAMAGE",2.4);director.shake(1.0);return
				if not moved or _t>3.2:
					if tier>0 and _chain==0 and _done==0: _chain = 1;_start("charge")
					else: _recover(1.3)
		"reel":
			pose.hip = Vector3(sin(_t*5.0)*.25,3.2,.3);pose.lean = Vector3(-.2,0,sin(_t*5.0)*.10);pose.back = Vector3(-.65,0,0);pose.look = Vector3(-.3,sin(_t*7.0)*.3,0)
			pose.hands = [Vector3(-1.9,1.6,-1.8),Vector3(1.9,1.6,-1.8)];rate = 7.0
			if _t>(3.4 if not knees_broken() else 2.4): _calm(1.4)
		"hooked":
			if _t<.75: pose.hip = Vector3(.5,3.8,.3);pose.lean = Vector3(0,0,.16);pose.hands = [Vector3(-3.4,4.6,-.6),Vector3(3.4,5.0,-.6)]
			else:
				pose = VISUAL.kneel();rate = 7.0
				if _done==0 and _t>1.15:
					_done = 1;_rope.visible = false;director.shake(1.0);director.slow(.3,.9)
					for side in [-1.0,1.0]: director.effects.dust(to_global(Vector3(side*1.9,.3,-2.4)*size),3.0*size)
					director.effects.ring(global_position+Vector3.UP*.2,1.0,8.0*size,.7,Color(.8,.7,.55,.6))
					player.call("play_world_sfx",CONTACT.pick("explosion"),1.0,global_position)
				if _t>1.9: _swat = 9.0;_enter(_next);act = "kneel"
		_:
			if POWERS.WORDS.has(act):
				rate = powers.run(act,_t,delta,pose)
				if not POWERS.WORDS.has(act): return        # it ended or changed on this frame
	_apply(pose,rate,delta)

func _calm(rest: float) -> void:
	_start("walk");_rest = rest*randf_range(.85,1.25)/quick()

## The price of a big attack: it needs a moment, and stands open meanwhile.
func _recover(seconds: float) -> void:
	_open_time = seconds;_start("recover")

# ------------------------------------------------------- down on its knees
func bucking() -> bool: return _buck>0.0
func buck_warning() -> bool: return _buck_wait<1.3 and _buck<=0.0
func _kneeling(delta: float) -> void:
	var pose := VISUAL.kneel()
	pose.hip.y += .06*sin(_age*1.7);pose.back.x += .025*sin(_age*1.7+.6)
	var rate := 6.0
	if rider().active:
		_swat = 7.0
		if _buck>0.0:
			_buck -= delta;rate = 13.0
			pose.lean += Vector3(sin(_age*13.0)*.05,0,sin(_age*9.0)*.17);pose.hip.y += absf(sin(_age*9.0))*.35;pose.look.y = sin(_age*9.0)*.5
			director.shake(.35)
		else:
			_buck_wait -= delta
			if _buck_wait<=0.0:
				_buck = 1.5;_buck_wait = randf_range(7.0,9.5);player.call("play_world_sfx",CONTACT.pick("robot_charge"),2.0,head_at());rider().bucked()
	else:
		_buck = 0.0;_buck_wait = maxf(_buck_wait,5.0)
		_swat -= delta
		# Left alone, it beats the ground around it until someone climbs.
		if _swat<1.0: pose.hands[1] = Vector3(1.9,3.6,-2.8);rate = 5.0
		if _swat<=0.0 and Stats.health>0.0:
			_swat = 6.5;_mark(player.global_position,1.7,.9,"spike",11.0);director.shake(.4)
	# This one cannot hold the pressure of its own furnace.
	if phase=="core" and spec().get("vents",false) and hatch<=0.0 and _open<=0.0:
		_vent_wait -= delta
		if _vent_wait<1.2:
			pose.hip.y += .04*sin(_age*40.0)
			if int(_vent_wait*8.0)!=int((_vent_wait+delta)*8.0): director.effects.dust(visual.lid.global_position,.8)
		if _vent_wait<=0.0:
			_vent_wait = 5.0;hatch = 5.0;(_bodies.core as CollisionObject3D).collision_layer = 2
			player.call("play_world_sfx",CONTACT.pick("boss_steam"),4.0,visual.lid.global_position);director.effects.dust(visual.lid.global_position,2.0);director.shake(.5);_say("THE HATCH BLOWS OPEN","STRIKE THE CORE",1.6)
	_apply(pose,rate,delta)

# ------------------------------------------------------------ blows it deals
func _hit_player(damage: float, push: Vector3) -> void:
	if director.scene_playing(): return
	director.hurt_player(global_position,damage*float(spec().harm),"body")
	player.velocity = push;director.shake(.8)

func _shockwave(at: Vector3, radius: float, damage: float) -> void:
	at.y = _ground(at) if _ground(at)>-INF else global_position.y
	director.effects.ring(at+Vector3.UP*.2,.8,radius,.42,Color(1,.62,.32,.9))
	director.effects.dust(at,2.8*size);director.effects.sparks(at,Vector3.UP,18,spec().fire);_crumble(at+Vector3.UP*.3,4,.22)
	player.call("play_world_sfx",CONTACT.pick("explosion"),0.0,at);director.shake(1.0)
	_smash_cover(at,radius*.8)
	var far := player.global_position.distance_to(at)
	if player.is_on_floor() and far<radius: _hit_player(damage*(1.0-.45*far/radius),(player.global_position-at).normalized()*5.0+Vector3.UP*3.0)

func _smash_cover(at: Vector3, reach: float) -> int:
	var broken := 0
	for wall in get_tree().get_nodes_in_group("breakable_cover"):
		if wall.global_position.distance_to(at)<reach+.6: broken += wall.shatter(wall.global_position+Vector3.UP*.7,90.0,global_position+Vector3.UP,1.5,6.0)
	return broken

## A circle on the ground, then what it promised.
func _mark(at: Vector3, radius: float, wait: float, kind: String, damage: float) -> void:
	var y := _ground(at)
	if y==-INF: return
	var spot := Vector3(at.x,y,at.z)
	powers.circle(spot,radius,wait)
	_marks.append({"at":spot,"radius":radius,"wait":wait,"kind":kind,"damage":damage})

func _run_marks(delta: float) -> void:
	for index in range(_marks.size()-1,-1,-1):
		var entry := _marks[index];entry.wait -= delta
		if entry.wait>0.0: continue
		_marks.remove_at(index)
		var at: Vector3 = entry.at
		if entry.kind=="missile": director.effects.tracer(at+Vector3.UP*16.0,at,Color(1,.7,.4),.16,.10);director.explosion(at+Vector3.UP*.3,entry.radius*.62);_smash_cover(at,entry.radius*.7);director.shake(clampf(4.0/maxf(4.0,at.distance_to(player.global_position)),0,.5))
		else: _erupt(at,entry.radius)
		var flat := Vector2(player.global_position.x-at.x,player.global_position.z-at.z).length()
		if not dying and flat<entry.radius and absf(player.global_position.y-at.y)<2.6 and not rider().active: _hit_player(entry.damage,Vector3.UP*5.5+(player.global_position-at).normalized()*2.5)

func _erupt(at: Vector3, radius: float) -> void:
	var fx: Node = director.effects
	player.call("play_world_sfx",CONTACT.pick("boss_clang") if spec().burst!="water" else CONTACT.pick_action("entry"),0.0,at)
	director.shake(clampf(3.0/maxf(3.0,at.distance_to(player.global_position)),0,.5))
	match str(spec().burst):
		"water": fx.surfaces.splash(at,Vector3.DOWN*12.0,radius*.55,false,5.0);fx.dust(at,radius*.8);return
		"fire": fx.explosion(at,radius*.75)
		"sand": fx.surfaces.sand(at,Vector3.UP,2600.0);fx.dust(at,radius)
		_: fx.dust(at,radius)
	if _spike_mesh==null:
		var cone := CylinderMesh.new();cone.top_radius = .02;cone.bottom_radius = .5;cone.height = 2.2;cone.radial_segments = 9;cone.rings = 7;_spike_mesh = cone
	if _spikes.size()>40: return
	for index in 3:
		var node := MeshInstance3D.new();node.mesh = _spike_mesh;node.top_level = true
		node.material_override = _shard();add_child(node)
		var lean := Vector3(randf_range(-.35,.35),randf()*TAU,randf_range(-.35,.35))
		node.global_position = at+Vector3(cos(index*2.1),0,sin(index*2.1))*radius*.36;node.rotation = lean
		node.scale = Vector3.ONE*radius*randf_range(.45,.72)
		_spikes.append({"node":node,"age":0.0,"y":at.y})

func _shard() -> Material:
	if _spike_skin!=null: return _spike_skin
	var made := ShaderMaterial.new();made.shader = preload("res://shaders/titan_spike.gdshader")
	made.set_shader_parameter("stone_map",preload("res://textures/island/rock_diff.jpg"))
	var look: Array = {"ice":[Color(.80,.93,1.0),Color(.03,.10,.16),.14],"steel":[Color(.30,.32,.33),Color.BLACK,.45],"power":[Color(.12,.12,.14),Color(1.0,.10,.06),.40],"fire":[Color(.34,.30,.29),Color(1.0,.27,.04),.85]}.get(str(spec().burst),[spec().cover,Color.BLACK,.92])
	made.set_shader_parameter("tint",look[0]);made.set_shader_parameter("glow",look[1]);made.set_shader_parameter("rough",look[2])
	_spike_skin = made
	return made

func _grow_spikes(delta: float) -> void:
	for index in range(_spikes.size()-1,-1,-1):
		var entry := _spikes[index];var node := entry.node as Node3D
		entry.age += delta
		var out := smoothstep(0.0,.10,entry.age)*(1.0-smoothstep(1.0,1.7,entry.age))
		node.global_position.y = entry.y-1.5*node.scale.y+2.3*node.scale.y*out
		if entry.age>1.75: node.queue_free();_spikes.remove_at(index)

func _lift_rock() -> void:
	var rock := MeshInstance3D.new();rock.mesh = VISUAL.mesh(species,"Debris");rock.material_override = visual.material;rock.top_level = true;rock.scale = Vector3.ONE*size*1.5
	add_child(rock);_rocks.append({"node":rock,"held":true,"velocity":Vector3.ZERO,"spin":Vector3(randf(),randf(),randf())*5.0,"at":Vector3.ZERO,"left":9.0})
	director.effects.dust(visual.arms[1][2].global_position,1.6*size)

func _tree_stands(tree: Node3D) -> bool:
	return is_instance_valid(tree) and tree.get("required_tool")=="Axe" and int(tree.health)>0 and float(tree.growth)>=1.0 and is_instance_valid(tree.visual)

## The nearest full-grown tree it can walk to, not one the survivor leans on.
func _find_tree() -> Node3D:
	var best: Node3D = null;var near := 17.0
	for tree in get_tree().get_nodes_in_group("biome_resource")+get_tree().get_nodes_in_group("wild_plant"):
		if not tree is Node3D or not _tree_stands(tree) or Vector2(tree.global_position.x-home.x,tree.global_position.z-home.z).length()>roam+3.0*size: continue
		var far: float = tree.global_position.distance_to(global_position)
		if far<near and tree.global_position.distance_to(player.global_position)>2.5: near = far;best = tree
	return best

func _uproot(tree: Node3D) -> void:
	if not _tree_stands(tree): _calm(.4);return
	var at := tree.global_position;var tall := clampf(float(tree.tree_height),3.0,9.0)
	var ratio := tall/maxf(1.0,float(tree.tree_height))
	var node := Node3D.new();node.top_level = true;add_child(node)
	var wood: Node3D = tree.uproot();node.add_child(wood)
	wood.scale = Vector3.ONE*ratio;wood.position = Vector3.DOWN*tall*.38;wood.rotation = Vector3.ZERO
	# A ball of earth comes up with the roots.
	var soil := MeshInstance3D.new();soil.mesh = VISUAL.mesh(species,"Debris");soil.material_override = _shard() if spec().burst=="steel" else visual.material
	soil.scale = Vector3.ONE*.85;soil.position = wood.position;node.add_child(soil)
	_rocks.append({"node":node,"held":true,"tree":true,"tall":tall,"tint":tree.leaf_tint,"velocity":Vector3.ZERO,"spin":Vector3(-4.6,0,0),"at":Vector3.ZERO,"left":9.0})
	director.effects.dust(at,2.4*size);director.effects.surfaces.leaves(at+Vector3.UP*tall*.6,24,tree.leaf_tint,2.0);_crumble(at+Vector3.UP*.3,4,.18);director.shake(.6)
	player.call("play_world_sfx",CONTACT.pick("wood"),3.0,at)

func _hurl() -> void:
	for rock in _rocks:
		if not rock.held: continue
		var from: Vector3 = rock.node.global_position
		var time := clampf(from.distance_to(player.global_position)/15.0,.85,1.7)
		var goal := player.global_position+player.velocity*Vector3(1,0,1)*time*.45;goal.y = _ground(goal) if _ground(goal)>-INF else player.global_position.y-.9
		rock.held = false;rock.at = goal;rock.left = time
		rock.velocity = (goal-from)/time+Vector3.UP*4.9*time
		director.effects.ring(goal+Vector3.UP*.12,3.8 if rock.has("tree") else 2.7,.7,time,Color(1,.35,.1,1))
		player.call("play_world_sfx",CONTACT.pick_action("swing"),4.0,from)

func _fly_rocks(delta: float) -> void:
	for index in range(_rocks.size()-1,-1,-1):
		var rock := _rocks[index];var node := rock.node as Node3D
		if rock.held:
			node.global_position = visual.arms[1][2].to_global(Vector3(0,-.95,-.25))
			if rock.has("tree"): node.global_basis = global_basis*Basis(Vector3.FORWARD,PI*.5*clampf(_t*1.6,0.0,1.0))
			if act not in ["throw","tree"] or dying: rock.held = false;rock.left = .5;rock.at = node.global_position
			continue
		rock.left -= delta;rock.velocity += Vector3.DOWN*9.8*delta
		var was := node.global_position
		node.global_position += rock.velocity*delta
		if rock.has("tree"): node.global_basis = Basis(global_basis.x.normalized(),float(rock.spin.x)*delta)*node.global_basis
		else: node.rotation += rock.spin*delta
		# A wall in the way takes the blow, and breaks for it.
		var skip := _rids.duplicate();skip.append(player.get_rid())
		var ahead := PhysicsRayQueryParameters3D.create(was,node.global_position+(rock.velocity as Vector3).normalized()*.7,1,skip)
		var wall := get_world_3d().direct_space_state.intersect_ray(ahead)
		if not wall.is_empty() and ((wall.collider as Node).is_in_group("biome_resource") or (wall.collider as Node).is_in_group("wild_plant") or str((wall.collider as Node).name).begins_with("Tree_")): wall = {}   # leaves let it through
		if rock.left>0.0 and wall.is_empty(): continue
		if not wall.is_empty(): node.global_position = Vector3(wall.position)
		var at := node.global_position
		_rocks.remove_at(index)
		if _into_water(at): node.queue_free();continue
		if rock.has("tree"): _tree_lands(rock,at);continue
		node.queue_free();_smash_cover(at,1.0)
		director.explosion(at,1.1);director.effects.dust(at,2.2);_crumble(at,5,.26)
		var far := player.global_position.distance_to(at)
		if far<3.0 and not dying:
			var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.6,player.global_position,1,_rids+[player.get_rid()])
			if far<1.3 or get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): _hit_player(16.0*(1.0-far/4.5),(player.global_position-at).normalized()*5.0+Vector3.UP*3.0)

## A thrown rock or trunk that meets open sea goes in with a tall column.
func _into_water(at: Vector3) -> bool:
	var sea := get_tree().get_first_node_in_group("ocean")
	if sea==null: return false
	var level := float(sea.call("get_height",at))
	if at.y>level+.8 or _ground(at)>level-.4: return false
	director.effects.surfaces.splash(at,Vector3.DOWN*14.0,1.3,true,7.0)
	director.shake(clampf(4.0/maxf(5.0,at.distance_to(player.global_position)),0,.5))
	return true

## The trunk comes down flat: a longer reach than a stone, but only wood.
func _tree_lands(rock: Dictionary, at: Vector3) -> void:
	var node := rock.node as Node3D
	director.effects.dust(at,2.8);director.effects.surfaces.leaves(at+Vector3.UP*.8,30,rock.tint,2.4);director.effects.surfaces.wood(at,Vector3.UP,2600.0)
	player.call("play_world_sfx",CONTACT.pick_action("body_impact"),4.0,at);player.call("play_world_sfx",CONTACT.pick("wood"),4.0,at)
	director.shake(clampf(7.0/maxf(5.0,at.distance_to(player.global_position)),0,.9))
	var broke := _smash_cover(at,2.4)
	if broke>0: _say("THE WALL IS GONE","FIND ANOTHER",1.6)
	var far := player.global_position.distance_to(at)
	if far<3.8 and not dying:
		var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.8,player.global_position,1,_rids+[player.get_rid()])
		if far<1.3 or get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): _hit_player(18.0*(1.0-far/6.0),(player.global_position-at).normalized()*6.0+Vector3.UP*3.0)
	var ground := _ground(at);var along := node.global_basis.y;along.y = 0
	if along.length()<.1: along = global_basis.x
	along = along.normalized()
	var lie := Basis(along.cross(Vector3.UP).normalized(),along,Vector3.UP).orthonormalized()
	var rest := create_tween()
	rest.tween_property(node,"global_transform",Transform3D(lie,Vector3(at.x,(ground if ground>-INF else at.y)+.35,at.z)),.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	rest.tween_interval(5.0);rest.tween_property(node,"global_position:y",at.y-3.0,1.6);rest.tween_callback(node.queue_free)

# ------------------------------------------------------------------ pieces
func _crumble(at: Vector3, count: int, big: float) -> void:
	for index in count:
		if _rubble.size()>34: return
		var node := MeshInstance3D.new();node.mesh = VISUAL.mesh(species,"Debris");node.material_override = visual.material;node.top_level = true;add_child(node)
		node.global_position = at+Vector3(randf_range(-.4,.4),randf_range(-.2,.4),randf_range(-.4,.4))*size;node.scale = Vector3.ONE*big*size*randf_range(.5,1.2);node.rotation = Vector3(randf(),randf(),randf())*TAU
		_rubble.append({"node":node,"velocity":Vector3(randf_range(-3,3),randf_range(1.5,5),randf_range(-3,3)),"spin":Vector3(randf_range(-6,6),randf_range(-6,6),0),"floor":-INF,"age":0.0})

func _process(delta: float) -> void:
	for index in range(_rubble.size()-1,-1,-1):
		var piece := _rubble[index];var node := piece.node as Node3D
		piece.age += delta
		if piece.age>(9.0 if dying else 4.5): node.queue_free();_rubble.remove_at(index);continue
		if piece.has("rest"): continue
		if piece.floor==-INF: piece.floor = _ground(node.global_position) if _ground(node.global_position)>-INF else node.global_position.y-3.0
		piece.velocity += Vector3.DOWN*9.8*delta
		node.global_position += piece.velocity*delta;node.rotation += piece.spin*delta
		var low: float = float(piece.floor)+float(piece.get("lift",.35))*node.scale.y
		if node.global_position.y<low:
			node.global_position.y = low
			if absf(piece.velocity.y)<1.4: piece["rest"] = true
			else: piece.velocity = Vector3(piece.velocity.x*.5,-piece.velocity.y*.26,piece.velocity.z*.5);piece.spin *= .4

## The grapple's own cable, from its claw to wherever the hook is.
func cable(from: Vector3, to: Vector3) -> void:
	_cable = from.is_finite();_rope.visible = _cable
	if _cable: _stretch(from,to,3.0)

func _draw_rope() -> void:
	if not _rope.visible or _cable: return
	if not is_instance_valid(_rope_to) or (_rope_to==visual.lid and hatch<=0.0): _rope.visible = false;return
	var from := player.global_position+Vector3.UP*.35-player.global_basis.z*.3
	var to := _rope_to.to_global(Vector3(0,-.85,.3)) if _rope_to==visual.lid else _rope_to.global_position
	var line := to-from
	if line.length()<.05: return
	# The hook takes a moment to cross the gap.
	if phase=="armour": line *= clampf(_t/.35,.05,1.0)
	_stretch(from,from+line,1.0)

func _stretch(from: Vector3, to: Vector3, thick: float) -> void:
	var line := to-from
	if line.length()<.05: return
	var y := line.normalized();var x := y.cross(Vector3.UP if absf(y.y)<.95 else Vector3.RIGHT).normalized()
	_rope.global_transform = Transform3D(Basis(x*thick,y*line.length(),x.cross(y)*thick),from+line*.5)

# --------------------------------------------------------------- its end
func _die() -> void:
	if dying: return
	dying = true;_t = 0.0;_done = 0;_rope.visible = false;powers.end();powers.hide_all()
	for scout in get_tree().get_nodes_in_group("boss_drone"): scout.leave()
	remove_from_group("huntable_animal")
	for body in _stones: (body as CollisionObject3D).collision_layer = 0;(body as Node).remove_from_group("huntable_animal")
	director.slow(.22,1.6);director.shake(1.0)
	for index in 3: director.effects.ring(core_point(),.4+index*.3,(6.0+index*3.0)*size,.8+index*.25,Color(spec().fire,.9))
	rider().leap_clear()
	director.titan_down(self)
	destroyed.emit(self)

## The lights go out, the joints let go, and it is only scrap again.
func _collapse(delta: float) -> void:
	_heat = move_toward(_heat,0.0,delta*.9);_light.light_energy = _heat
	for part in visual.parts:
		if is_instance_valid(part): part.set_instance_shader_parameter("heat",_heat);part.set_instance_shader_parameter("hit_flash",0.0)
	if _t<1.1: 
		var pose := VISUAL.kneel();pose.look = Vector3(.9,0,0);pose.hip.y -= .5*_t;_apply(pose,2.5,delta);return
	if _done==0:
		_done = 1;director.effects.dust(global_position,4.0*size);director.shake(.9);player.call("play_world_sfx",CONTACT.pick("explosion"),0.0,global_position)
		for part in visual.parts:
			var place: Transform3D = part.global_transform
			if not part.is_visible_in_tree(): continue
			part.reparent(self);part.top_level = true;part.global_transform = place
			var box: AABB = part.get_aabb();var out: Vector3 = place*box.get_center()-global_position;out.y = 0
			_rubble.append({"node":part,"velocity":out.normalized()*randf_range(.4,1.8)+Vector3.UP*randf_range(0,1.6),"spin":Vector3(randf_range(-1,1),randf_range(-.6,.6),randf_range(-1,1)),"floor":-INF,"age":-6.0,"lift":clampf(minf(box.size.x,box.size.z)*.35,.1,.7)})
	if _t>14.0: queue_free()
