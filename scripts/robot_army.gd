extends Node
## The survivor's own robots. A robot is crafted like any tool; it leaves the
## bag by itself and joins the squad. This node owns the squad, its orders, the
## shots and small effects both sides share, being somewhere else
## (remote_control.gd) and the staged battle (robot_war.gd).
const KINDS := preload("res://scripts/army_kinds.gd")
const ALLY := preload("res://scripts/ally_robot.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const OWN_MOST := 8
const ORDERS := ["follow","attack","hold"]
const SAY := {"follow":"ROBOTS · STAY WITH ME","attack":"ROBOTS · ATTACK","hold":"ROBOTS · HOLD THIS PLACE"}
var player: CharacterBody3D
var robots: Array[Node3D] = []
var reserve: Array[Dictionary] = []     # more than the phone can fly at once: [kind, health]
var asleep := {}                        # switched off, in his backpack: kind -> [health share]
var order := "follow"
var hold_point := Vector3.ZERO
var shots: Node3D
var remote: Node
var war: Node
var kills := 0
var granted := false
var _marks := {}
var _restored := false
var _tick := 0.0
var _foes: Array[Node3D] = []
var _foes_at := -1
var _quiet := 99.0
var _chunks: Array[Dictionary] = []
var _puffs: Array[CPUParticles3D] = []
var _puff := 0

func _ready() -> void:
	name = "RobotArmy";player = get_parent() as CharacterBody3D
	remote = preload("res://scripts/remote_control.gd").new();remote.army = self;remote.player = player;add_child(remote)
	war = preload("res://scripts/robot_war.gd").new();war.army = self;add_child(war)
	shots = preload("res://scripts/army_shots.gd").new();shots.army = self;add_child(shots)
	Stats.player_died.connect(func() -> void: war.on_death();order = "follow")
	call_deferred("_restore")

func _restore() -> void:
	while is_inside_tree() and is_instance_valid(player) and not player.restoration_complete: await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(player): return
	restore_state(Inventory.loaded_meta.get("robot_army",{}));_restored = true

# ------------------------------------------------------------------ lookups
func world() -> Node: return get_tree().current_scene
func director() -> Node: return player.get_node("RobotDirector")
func effects() -> Node: return director().effects
func progress() -> Node: return player.get_node("SurvivalProgression")
func hud() -> Node: return player.get_node("CanvasLayer/CombatHUD")
func toast(text: String, seconds: float = 2.4) -> void: player.call("_hud_toast",text,seconds)
func awake() -> bool: return _restored and is_inside_tree() and is_instance_valid(player) and not get_tree().paused and get_tree().current_scene!=null
func leader() -> Vector3: return player.global_position
func leader_basis() -> Basis: return Basis(Vector3.UP,player.global_rotation.y)
func body_point() -> Vector3: return remote.home_point()
func sea(at: Vector3) -> float: return effects().surfaces.height(at)
func most() -> int: return [5,3,4,5,6][clampi(GameSettings.profile_index(),0,4)]
func owned() -> int: return robots.size()+reserve.size()+KINDS.ORDER.reduce(func(sum: int, kind: String) -> int: return sum+sleeping(kind).size(),0)

## Machines that can be shot now. A titan only while something on it is open.
func foes() -> Array[Node3D]:
	var now := Engine.get_physics_frames()
	if now==_foes_at: return _foes
	_foes_at = now;_foes.clear()
	for robot in director().robots():
		if robot.has_method("is_titan") and not (robot.phase=="armour" and not robot.knees_broken()) and not (robot.phase=="core" and robot.hatch>0.0): continue
		if robot.get("watching")==true: continue
		_foes.append(robot)
	return _foes
static func reach_of(foe: Node3D) -> float:
	if foe.has_method("reach"): return foe.reach()
	return {"Skimmer":.7,"Stalker":.9,"Warden":1.3}.get(str(foe.get("species")),1.6)

func nearest(at: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	for foe in foes():
		var far := foe.global_position.distance_to(at)
		if far<reach: reach = far;best = foe
	return best
## What a line of sight points at: the machine with the smallest angle off it.
func aimed(from: Vector3, way: Vector3) -> Node3D:
	var best: Node3D = null;var least := .16
	for foe in foes():
		var to: Vector3 = foe.chest()-from;var angle := way.angle_to(to)
		if to.length()<90.0 and angle<least: least = angle;best = foe
	return best
## Everyone shoots the marked one, then the one he hit, then what is near.
func focus(at: Vector3, reach: float) -> Node3D:
	var best: Node3D = null;var top := -INF
	if order=="attack": reach += 25.0
	for foe in foes():
		var far := foe.global_position.distance_to(at)
		if far>reach and foe.global_position.distance_to(leader())>reach: continue
		var worth := -far+(26.0 if marked(foe) else 0.0)+(16.0 if war.focus==foe else 0.0)
		if foe.has_method("charging") and foe.charging(): worth += 5.0
		if str(foe.get("species"))=="Bastion" and foe.open<=0.0: worth -= 14.0
		if worth>top: top = worth;best = foe
	return best
func mark(foe: Node3D) -> void: _marks[foe.get_instance_id()] = 8.0
func marked(foe: Node3D) -> bool: return _marks.has(foe.get_instance_id())
func strike(foe: Node3D, damage: float, at: Vector3, source: Node3D) -> void:
	if not is_instance_valid(foe) or foe.dying: return
	_quiet = 0.0
	foe.take_hit(damage*(1.35 if marked(foe) else 1.0),at,source if is_instance_valid(source) else null)
func number(at: Vector3, amount: float) -> void:
	var list: Array = hud()._numbers
	if list.size()<10: list.append({"at":at+Vector3(randf_range(-.3,.3),.4,0),"text":str(roundi(amount)),"crit":false,"age":.18,"side":randf_range(-1,1)})
func clear_view(from: Vector3, to: Vector3) -> bool:
	return player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1,[player.get_rid()])).is_empty()
func weakest(but: Node3D) -> Node3D:
	var best: Node3D = null;var least := .93
	for ally in robots:
		if ally==but or not ally.alive(): continue
		var share: float = ally.health/ally.full()
		if share<least: least = share;best = ally
	return best
func needs_mending() -> bool:
	var friend := weakest(null)
	return friend!=null and friend.health<friend.full()*.6 or Stats.health<60.0
func under_fire() -> bool:
	var near := 0
	for shot in shots.shots:
		if shot.live and shot.foe and shot.at.distance_to(leader())<14.0: near += 1
	return near>=3
func cover_point() -> Vector3:
	for ally in robots:
		if ally.kind=="Shell" and ally.alive(): return ally.global_position
	return leader()

## A Lancer's shot: the first thing along the line takes all of it.
func lance(from: Vector3, end: Vector3, damage: float, source: Node3D) -> Vector3:
	var best: Variant = null;var least := from.distance_to(end)
	for ally in robots:
		if not ally.alive(): continue
		var near := Geometry3D.get_closest_point_to_segment(ally.global_position,from,end)
		var wide: float = maxf(ally.shield_reach() if ally.shields(from) else 0.0,ally.spec().size*.6+.15)
		if near.distance_to(ally.global_position)<wide and from.distance_to(near)<least: least = from.distance_to(near);best = ally
	for entry in [[player.global_position+Vector3.UP*.1,"me"],[body_point()+Vector3.UP*.1,"body"]]:
		if entry[1]=="me" and remote.on and remote.driving!=null or entry[1]=="body" and not remote.on: continue
		var near := Geometry3D.get_closest_point_to_segment(entry[0],from,end)
		if near.distance_to(entry[0])<.62 and from.distance_to(near)<least: least = from.distance_to(near);best = entry[1]
	if best==null: return end
	var at := from+(end-from).normalized()*least
	if best is String:
		if best=="me": director().hurt_player(from,damage,"body")
		else: remote.body_hit(damage)
	elif best.shield_reach()>0.0 and best.shields(from): best.shield_hit(at,damage)
	else: best.hurt(damage*1.3,from)
	return at

# ------------------------------------------------------------------- squad
func add_robot(kind: String, share: float = 1.0) -> Node3D:
	if not KINDS.ALLIES.has(kind) or owned()>=OWN_MOST: return null
	if robots.size()>=most(): reserve.append({"kind":kind,"health":share});return null
	var made: Node3D = ALLY.new();made.kind = kind;made.army = self;made.slot = robots.size()
	add_child(made);robots.append(made)
	made.global_position = leader()+leader_basis()*Vector3(.9*(1 if made.slot%2 else -1),1.4,-1.6)
	made.health = made.full()*clampf(share,.05,1.0)
	return made

## A finished robot does not stay in the bag.
func _collect() -> void:
	for kind in KINDS.ORDER:
		var item := str(KINDS.ALLIES[kind].item)
		if Inventory.total(item)<=sleeping(kind).size(): continue
		if owned()>=OWN_MOST:
			if not has_meta("full_told"): set_meta("full_told",true);toast("YOU HAVE %d ROBOTS · THE NEW ONE WAITS IN YOUR BAG"%OWN_MOST,4.0)
			continue
		if not Inventory.try_exchange({item:1},{}): continue
		var made := add_robot(kind)
		if made!=null: effects().ring(made.global_position,.2,1.6,.5,Color(.4,.8,1,.8));effects().sparks(made.global_position,Vector3.UP,12,Color(1,.8,.4))
		player.call("play_world_sfx",CONTACT.pick("suit_on"),-7.0)
		toast("%s JOINS YOU · %s"%[kind.to_upper(),str(KINDS.ALLIES[kind].job)] if made!=null else "%s WAITS IN RESERVE · IT TAKES A BROKEN ONE'S PLACE"%kind.to_upper(),4.0)
		progress().call("record","robot_built");player.call("_queue_save")

## Those of a kind that rest in the bag. One he gave away or dropped is forgotten.
func sleeping(kind: String) -> Array:
	if not asleep.has(kind): asleep[kind] = []
	var here: int = Inventory.total(str(KINDS.ALLIES[kind].item))
	while asleep[kind].size()>here: asleep[kind].pop_back()
	return asleep[kind]
func packed_kinds() -> Array:
	return KINDS.ORDER.filter(func(kind: String) -> bool: return not sleeping(kind).is_empty())

## Switched off and into his backpack. What it carried goes into his bag first.
func pack(robot: Node3D, aloud: bool = true) -> bool:
	if not is_instance_valid(robot) or robot not in robots or remote.driving==robot: return false
	if not robot.alive(): toast("IT IS BROKEN · BACK IN %d s"%ceili(robot.broken));return false
	if war.running: toast("NOT DURING THE BATTLE");return false
	for entry in robot.hold.duplicate():
		var over: int = Inventory.add(str(entry.item),int(entry.count))
		if over>0: entry.count = over
		else: robot.hold.erase(entry)
	var kind: String = robot.kind;var before := sleeping(kind).size()
	if not robot.hold.is_empty() or not Inventory.try_exchange({},{str(KINDS.ALLIES[kind].item):1}): toast("BACKPACK FULL · MAKE ROOM FOR %s"%kind.to_upper());return false
	asleep[kind].resize(before);asleep[kind].append(clampf(robot.health/robot.full(),.05,1.0))
	effects().ring(robot.global_position,.9,.1,.35,Color(.4,.8,1,.7))
	robots.erase(robot);robot.queue_free()
	for index in robots.size(): robots[index].slot = index
	if not reserve.is_empty() and robots.size()<most(): var next: Dictionary = reserve.pop_front();add_robot(str(next.kind),float(next.health))
	if aloud:
		player.call("play_world_sfx",CONTACT.pick("suit_on"),-12.0);toast("%s IS OFF AND IN YOUR BACKPACK"%kind.to_upper())
	player.call("_queue_save");return true
func pack_all() -> void:
	var line := reserve.duplicate();reserve.clear();var count := 0       # nobody takes a place while all go
	for robot in robots.duplicate(): count += int(pack(robot,false))
	reserve = line
	if count>0: player.call("play_world_sfx",CONTACT.pick("suit_on"),-12.0);toast("%d ROBOTS ARE OFF AND IN YOUR BACKPACK"%count)

## Out of the backpack and on again.
func wake(kind: String) -> bool:
	if not KINDS.ALLIES.has(kind) or sleeping(kind).is_empty(): return false
	if robots.size()>=most(): toast("%d ROBOTS FLY ALREADY · SWITCH ONE OFF FIRST"%robots.size());return false
	var share: float = asleep[kind][-1]
	if not Inventory.try_exchange({str(KINDS.ALLIES[kind].item):1},{}): return false
	sleeping(kind);var made := add_robot(kind,share)
	if made!=null: effects().ring(made.global_position,.2,1.6,.5,Color(.4,.8,1,.8))
	player.call("play_world_sfx",CONTACT.pick("suit_on"),-7.0);toast("%s IS ON · %s"%[kind.to_upper(),str(KINDS.ALLIES[kind].job)],3.0)
	player.call("_queue_save");return true

## While everything is open for testing: one of each, once per save.
func grant() -> void:
	granted = true
	for kind in KINDS.ORDER:
		if not robots.any(func(ally: Node3D) -> bool: return ally.kind==kind) and sleeping(kind).is_empty() and robots.size()<most(): add_robot(kind)

func lost(robot: Node3D) -> void:
	if remote.driving!=robot: toast(robot.kind.to_upper()+" IS DOWN · BACK IN 40 s",2.0)
	if not reserve.is_empty():                       # one from the reserve takes its place
		var next: Dictionary = reserve.pop_front();var old_kind: String = robot.kind
		reserve.append({"kind":old_kind,"health":1.0})
		var place := robots.find(robot);robots.erase(robot);robot.queue_free()
		var made := add_robot(str(next.kind),float(next.health))
		if made!=null: made.slot = place;made.hold = robot.hold      # what it carried is not lost
	player.call("_queue_save")
func restore_all(share: float) -> void:
	for ally in robots:
		if not ally.alive(): ally.rebuild(share,leader()+leader_basis()*Vector3(randf_range(-2,2),2.0,1.5))
func rest_all(share: float) -> void:
	for ally in robots: ally.heal(ally.full()*share)

func give(what: String) -> void:
	if what not in ORDERS: return
	order = what;hold_point = leader()
	player.call("play_world_sfx",CONTACT.pick("radio_open"),-12.0);toast(SAY[what],1.6);player.call("_queue_save")

# ------------------------------------------------------- shared small things
var _bubble: SphereMesh
func bubble_mesh() -> SphereMesh:
	if _bubble==null:
		_bubble = SphereMesh.new();_bubble.radius = 1.0;_bubble.height = 2.0;_bubble.radial_segments = 28;_bubble.rings = 14
		var paint := ShaderMaterial.new();paint.shader = preload("res://shaders/army_bubble.gdshader");_bubble.material = paint
	return _bubble
var _beam: BoxMesh
func beam_mesh() -> BoxMesh:
	if _beam==null: _beam = BoxMesh.new();_beam.material = preload("res://scripts/combat_effects.gd").glow(Color(.35,1.0,.62,.75))
	return _beam
var _line: BoxMesh
func line_mesh() -> BoxMesh:
	if _line==null:
		_line = BoxMesh.new();var paint := ShaderMaterial.new();paint.shader = preload("res://shaders/army_line.gdshader");_line.material = paint
	return _line

## Everything the squad and the war draw, made while the game loads.
func prepare() -> void:
	if _puffs.size()>0: return
	var kit := preload("res://scripts/combat_effects.gd")
	for index in 8:
		var puff: CPUParticles3D = effects()._cloud(kit.SMOKE,false,.30,5,1.0,[Color(.30,.27,.25,.55),Color(.22,.22,.23,.34),Color(.3,.3,.32,0)],Vector2(.7,2.4))
		_puffs.append(puff)
	var plate := preload("res://scripts/machine_kit.gd").new()
	plate.box(Vector3(.20,.05,.14),Vector3.ZERO,Color(.13,.13,.14),.7,Vector3(.2,.4,0),.012);plate.rod(Vector3(-.08,.02,0),Vector3(.12,.05,.05),.018,Color(.4,.3,.2),.8)
	var pale := preload("res://scripts/machine_kit.gd").new()
	pale.box(Vector3(.20,.05,.14),Vector3.ZERO,Color(.66,.70,.72),.4,Vector3(.2,.4,0),.012);pale.box(Vector3(.06,.06,.10),Vector3(.09,0,0),Color(.75,.40,.06),.4)
	var iron := plate.finish("war_chunk");var shell := pale.finish("squad_chunk")
	for index in 14:
		var node := MeshInstance3D.new();node.mesh = iron if index<8 else shell;node.top_level = true;node.visible = false;node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(node)
		_chunks.append({"node":node,"iron":index<8,"left":0.0,"velocity":Vector3.ZERO,"spin":Vector3.ZERO})
	bubble_mesh();beam_mesh();line_mesh()
	remote.prepare();remote.bag.prepare();war.prepare()

func smoke(at: Vector3, size: float) -> void:
	if _puffs.is_empty(): return
	var puff := _puffs[_puff];_puff = (_puff+1)%_puffs.size()
	puff.global_position = at;puff.scale_amount_min = .6*size;puff.scale_amount_max = 1.2*size
	puff.initial_velocity_min = .1;puff.initial_velocity_max = .5;puff.gravity = Vector3(0,.7,0);puff.restart()
func chunks(at: Vector3, motion: Vector3, count: int, iron: bool) -> void:
	for entry in _chunks:
		if count<=0: return
		if entry.left>0.0 or entry.iron!=iron: continue
		count -= 1;entry.left = 2.6
		entry.velocity = motion*.6+Vector3(randf_range(-4,4),randf_range(2,6),randf_range(-4,4));entry.spin = Vector3(randf_range(-9,9),randf_range(-9,9),randf_range(-9,9))
		entry.node.global_position = at;entry.node.scale = Vector3.ONE*randf_range(.7,1.5);entry.node.visible = true

func _process(delta: float) -> void:
	for entry in _chunks:
		if entry.left<=0.0: continue
		entry.left -= delta;entry.velocity += Vector3.DOWN*12.0*delta
		var node := entry.node as Node3D
		node.global_position += entry.velocity*delta;node.rotation += entry.spin*delta
		if node.global_position.y<0.8 and node.global_position.y<sea(node.global_position):
			effects().surfaces.ring(node.global_position,.25,.6);entry.left = 0.0
		if entry.left<=0.0: node.visible = false
	if not awake(): return
	_quiet += delta
	for id in _marks.keys():
		_marks[id] -= delta
		if _marks[id]<=0.0: _marks.erase(id)
	for ally in robots:
		if ally.broken>0.0:
			ally.broken -= delta
			if ally.broken<=0.0: ally.rebuild(.6,leader()+leader_basis()*Vector3(1.5,2.4,1.5))
		elif _quiet>8.0 and not war.running and ally.health<ally.full(): ally.heal(3.0*delta)
	_tick += delta
	if _tick<.5: return
	_tick = 0.0
	# They wait above while he is in the shelter or the hidden base.
	var below: bool = player.get_node("LandBuilder").underground.inside
	for ally in robots:
		if ally.is_physics_processing()==below: ally.set_physics_process(not below);ally.visible = not below and ally.alive()
	if not granted and Inventory.unlock_all and (Inventory.testing_resources_granted or Inventory.unlimited): grant();player.call("_queue_save")
	if Stats.health>0.0 and not remote.on: _collect()

func _unhandled_input(event: InputEvent) -> void:
	if remote.driving!=null and (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.device!=-1 or event is InputEventKey and not event.echo and event.physical_keycode==KEY_G): remote.trigger(event.pressed);return
	if not event is InputEventKey or not event.pressed or event.echo or not awake(): return
	match event.physical_keycode:
		KEY_T: switch_next()
		KEY_H: remote.power()
		KEY_J: give(ORDERS[(ORDERS.find(order)+1)%ORDERS.size()])

## Me, the suit, then every robot that flies, and round again.
func switch_next() -> void:
	var line: Array = ["me","suit"];line.append_array(robots)
	var now := 0
	if remote.on: now = 1 if remote.driving==null else line.find(remote.driving)
	for step in range(1,line.size()):
		var next: Variant = line[(now+step)%line.size()]
		if next is String and next=="me": remote.back();return
		var who: Node3D = null if next is String else next
		if remote.refusal(who).is_empty(): remote.enter(who,remote.on_screen if remote.on else remote.by_screen);return
	if not remote.on: toast(remote.refusal(robots[0]) if not robots.is_empty() else "CRAFT A ROBOT FIRST")

func guide() -> Dictionary: return war.guide()

# --------------------------------------------------------------------- save
func save_state() -> Dictionary:
	if not _restored:
		var loaded: Variant = Inventory.loaded_meta.get("robot_army",{})
		return loaded.duplicate(true) if loaded is Dictionary else {}
	var list := []
	for ally in robots: list.append([ally.kind,clampf(ally.health/ally.full(),0.0,1.0),ally.hold.duplicate(true)])
	for entry in reserve: list.append([entry.kind,entry.health])
	return {"robots":list,"order":order,"wave":0 if war.called else war.wave,"wins":war.wins,"kills":kills,"granted":granted,"asleep":asleep.duplicate(true),"screen":remote.by_screen,"suit_hold":remote.bag.suit_hold.duplicate(true)}
func restore_state(data: Variant) -> void:
	if not data is Dictionary: return
	var list: Variant = data.get("robots",[]);remote.bag.suit_hold = remote.bag.clean(data.get("suit_hold",[]))
	if list is Array:
		for entry in list:
			if not entry is Array or entry.size()<2 or not KINDS.ALLIES.has(str(entry[0])) or not (entry[1] is float or entry[1] is int): continue
			var made := add_robot(str(entry[0]),maxf(.3,float(entry[1])) if is_finite(float(entry[1])) else 1.0)
			var held: Array = remote.bag.clean(entry[2]) if entry.size()>2 else []
			if made!=null: made.hold = held
			else: remote.bag.suit_hold.append_array(held)      # it rests in reserve: nothing is lost
	asleep = {};var rest: Variant = data.get("asleep",{})
	if rest is Dictionary:
		for kind in KINDS.ORDER:
			if not rest.get(kind) is Array: continue
			asleep[kind] = rest[kind].filter(func(share: Variant) -> bool: return (share is float or share is int) and is_finite(float(share))).map(func(share: Variant) -> float: return clampf(float(share),.05,1.0))
	order = str(data.get("order","follow"))
	if order not in ["follow","attack"]: order = "follow"      # a held place means nothing after loading
	granted = data.get("granted",false)==true
	remote.by_screen = data.get("screen",true)!=false
	war.wave = clampi(_whole(data.get("wave",0)),0,KINDS.WAVES.size()-1);war.wins = maxi(0,_whole(data.get("wins",0)));kills = maxi(0,_whole(data.get("kills",0)))
static func _whole(value: Variant) -> int: return int(value) if (value is int or value is float) and is_finite(float(value)) else 0
