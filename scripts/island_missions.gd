extends Node
## Side missions on the islands. Stepping ashore offers one short job that fits
## the island; walking to its marker starts it, the card can be hidden. After a
## job the island rests for a game day and Nova points to another one. A
## survivor who stays very long on one island gets a small robot search party.
## Only the current job's props exist, and an unfinished job is offered again
## after a load: turns, rests, the stay timer and waiting supplies are saved.
const PROPS := preload("res://scripts/mission_props.gd")
const MACHINE := preload("res://scripts/mission_machine.gd")
const ROBOT_VISUAL := preload("res://scripts/robot_visual.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const WEAPONS := ["Spear","Bow","Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword"]
const MISSIONS := {
	"drill":{"name":"BREAK THE DRILL","offer":"AEON is drilling into this island.","combat":true,"loot":{"Robot Scrap":6,"Metal":4,"Power Cell":1}},
	"relay":{"name":"HACK THE RELAY","offer":"An AEON relay. Hack it, hold off scouts.","combat":true,"loot":{"Power Cell":2,"Wire":3,"Battery":1}},
	"crate":{"name":"SUPPLY DROP","offer":"A drone is dropping a supply pod.","combat":false,"loot":{"Medkit":1,"Metal":3,"Screw":4,"Mango Seed":2}},
	"beacon":{"name":"HOLD THE BEACON","offer":"Keep the rescue beacon alive.","combat":true,"loot":{"Medkit":1,"Ammo Clip":3,"Robot Scrap":4}},
	"squad":{"name":"SCOUT SQUAD","offer":"Marked scouts are mapping this island.","combat":true,"loot":{"Robot Scrap":8,"Power Cell":1,"Ammo Clip":2}},
	"cable":{"name":"FOLLOW THE CABLE","offer":"An old cable runs into the ground.","combat":false,"loot":{"Metal":5,"Wire":2,"Battery":1}},
	"race":{"name":"DISARM THE CHARGES","offer":"Timed charges. Be quick.","combat":false,"loot":{"Metal":4,"Screw":4,"Robot Scrap":3}},
	"samples":{"name":"COLLECT SAMPLES","offer":"Nova wants samples from this island.","combat":false,"loot":{"Kapok Seed":2,"Bamboo Seed":2,"Medkit":1}},
}
## Each island plays its own jobs in turn.
const ISLANDS := {
	"Home Isle":["crate","samples","cable"], "Reef Isle":["relay","samples","race"],
	"Driftwood Cay":["drill","squad","crate"], "Far Cove":["beacon","cable","squad"],
	"Volcano Isle":["drill","race","samples"], "Winter Isle":["relay","beacon","cable"],
	"Spring Isle":["samples","crate","squad"], "Temple Isle":["cable","relay","drill"],
}
const SIGNALS := [                    # one for every island: her voice for the hint
	"I see a signal at Home Isle.","I see a signal at Reef Isle.","I see a signal at Driftwood Cay.","I see a signal at Far Cove.",       ## voice: NOVA
	"I see a signal at Volcano Isle.","I see a signal at Winter Isle.","I see a signal at Spring Isle.","I see a signal at Temple Isle.", ## voice: NOVA
]
const GOOD_WORK := "Good work."                                                                          ## voice: NOVA
const REST_HOURS := 24.0        # one game day
const RETRY_HOURS := 1.5        # about a minute after a failure
const STAY_LIMIT := 1200.0      # seconds: one game day of 20 minutes
const WARN_AHEAD := 90.0
const FIRST_PARTY_DAY := 3
const HACK_SECONDS := 18.0
const BEACON_SECONDS := 75.0
const USE_REACH := 2.4
var player: CharacterBody3D
var state := "idle"             # idle, offer, active
var kind := ""
var label := ""                 # island the survivor stands on
var island: Node3D              # island of the offer or running job
var site := Vector3.INF
var root: Node3D                # every prop of the current job
var machine: StaticBody3D
var points: Array[Dictionary] = []
var progress_value := 0.0       # hack, beacon seconds left or race clock
var integrity := 100.0
var hidden := false
var turn := {}
var rest := {}                  # island -> game hour when a new job may come
var done := {}
var stay := 0.0
var spill := {}                 # {"island","items","p"}: reward that did not fit
var hint := ""
var card_title := ""
var card_line := ""
var card_note := ""
var card_fill := -1.0
var marker := Vector3.INF
var _stay_island := ""
var _away := 0.0
var _warned := false
var _restored := false
var _tick := 0.0
var _hold := 0.0
var _near := -1
var _mine: Array[Dictionary] = []
var _queue: Array[String] = []
var _queue_wait := 0.0
var _waves := 0
var _drone: Node3D
var _drop := 0.0
var _spill_node: Node3D
var _spins: Array[Node3D] = []
var _seed := 0

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	Stats.player_died.connect(_on_player_died)
	call_deferred("_restore")

func _restore() -> void:
	while is_inside_tree() and is_instance_valid(player) and not player.restoration_complete: await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(player): return
	restore_state(Inventory.loaded_meta.get("island_missions",{}))
	_restored = true

# ------------------------------------------------------------------- queries
func director() -> Node: return player.get_node("RobotDirector")
func _land() -> Node: return player.get_node("LandBuilder")
func _hud() -> Node: return player.get_node_or_null("CanvasLayer/CombatHUD")
func _say(text: String) -> void:
	if _hud()!=null: _hud().say("NOVA",text)
	var pointer := player.get_node_or_null("CanvasLayer/NovaPointer")
	if pointer!=null and state!="idle": pointer.follow.call_deferred("side")
func _warn(title: String, sub: String) -> void:
	if _hud()!=null: _hud().warn(title,sub)
func _sound(bank: String, level: float = -8.0, at: Vector3 = Vector3.INF) -> void:
	player.call("play_world_sfx",CONTACT.pick(bank),level,at)
func _action_sound(name: String, level: float = -8.0) -> void:
	player.call("play_world_sfx",CONTACT.pick_action(name),level)

func _reached(chapter: String) -> bool:
	return bool(player.get_node("SurvivalProgression").call("reached",chapter))

## Machines only come once the story has woken them and the survivor is armed.
func armed() -> bool:
	for item in WEAPONS:
		if Inventory.has(item,1): return true
	return false

func combat_allowed() -> bool: return _reached("EYES IN THE SKY") and armed()

## Game hours since the first morning.
func now() -> float:
	var sky := get_tree().current_scene.get_node_or_null("Sky3D")
	return float(player.call("get_survival_day"))*24.0+(float(sky.get("current_time")) if sky!=null else 12.0)

func underground() -> bool: return bool(_land().underground.inside)

func blocked() -> bool:
	if not _restored or Stats.health<=0.0 or GameSettings.is_open or get_tree().paused: return true
	var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	if overlay!=null and bool(overlay.call("gameplay_input_blocked")): return true
	return director().scene_playing()

## A boss fight, the last tide, or a story boss waiting on this island.
func boss_fight() -> bool:
	if director().titan()!=null: return true
	for robot in director().robots():
		if robot.species=="Warden": return true
	return false

func _story_step() -> Dictionary:
	return player.get_node("StoryMissions").call("step")

func _story_here() -> Dictionary:
	var story := player.get_node("StoryMissions")
	var target := story.call("target_island") as Node3D
	return story.call("step") if target!=null and target==island else {}

func _island_label(node: Node3D) -> String: return str(node.get_meta("map_label",""))

func islands() -> Dictionary:
	var out := {}
	for node in get_tree().get_nodes_in_group("island"):
		if node is Node3D and ISLANDS.has(_island_label(node)): out[_island_label(node)] = node
	return out

func _reach_of(node: Node3D) -> float: return float(node.get_meta("arrival_radius",30.0))

func _flat(a: Vector3, b: Vector3) -> float: return Vector2(a.x-b.x,a.z-b.z).length()

## The island under the survivor's feet; empty at sea, on a boat or raft.
func standing_on() -> Node3D:
	if player.is_swimming or is_instance_valid(player.boat_vehicle) or underground(): return null
	var below: Dictionary = _land().island_below(player.global_position)
	return below.get("island") as Node3D

# ------------------------------------------------------------------- frame
func _process(delta: float) -> void:
	if not _restored: return
	if state=="active": _play(delta)
	_tick += delta
	if _tick<.2: return
	var step := minf(_tick,1.0)
	_tick = 0.0
	update(step)

## The slow heartbeat: offers, acceptance, waves, failure and the search party.
func update(step: float) -> void:
	if not _restored or blocked(): return
	if underground(): return
	var ground := standing_on()
	label = _island_label(ground) if ground!=null else ""
	_keep_spill()
	if boss_fight():
		if state!="idle": _clear()
		return
	match state:
		"idle":
			if ground!=null: offer(ground)
		"offer":
			if not is_instance_valid(island) or _flat(player.global_position,island.global_position)>_reach_of(island)+6.0: _clear()
			elif not hidden and _flat(player.global_position,site)<3.6 and absf(player.global_position.y-site.y)<3.5: accept()
		"active":
			if not is_instance_valid(island) or _flat(player.global_position,island.global_position)>_reach_of(island)+45.0: fail("YOU LEFT THE ISLAND")
			else: _run(step)
	_patrol(step,ground)
	_describe()

# ------------------------------------------------------------------- offers
## What the caught scout knew (scout_case.gd): this island has this job next.
var wanted := {}
func want(name: String, job: String) -> void:
	if not ISLANDS.has(name): return
	wanted = {name:job};rest.erase(name);hint = name;_mark_hint()

## The island's next job in turn that the survivor can take now, or "".
func next_kind(name: String) -> String:
	var list: Array = ISLANDS.get(name,[])
	var fighting := combat_allowed()
	if wanted.has(name) and fighting: return wanted[name]
	for offset in list.size():
		var found: String = list[(int(turn.get(name,0))+offset)%list.size()]
		if fighting or not MISSIONS[found].combat: return found
	return ""

func offer(on: Node3D) -> bool:
	var name := _island_label(on)
	if not ISLANDS.has(name) or on.get("prepared")==false: return false
	if int(player.get_node("SurvivalProgression").level)<2 or now()<float(rest.get(name,0.0)): return false
	island = on
	var story := _story_here()
	if story.has("titan") or story.has("wave") or bool(story.get("boss",false)) or _story_step().has("wave"): return false
	var found := next_kind(name)
	# A chapter that wants machines here keeps the island's fights to itself.
	if not found.is_empty() and story.has("robot") and MISSIONS[found].combat: found = ""
	if found.is_empty(): return false
	_seed = absi(hash(name))%97+int(done.get(name,0))*13
	var at := find_spot(on,_seed,1.5,8.0)
	if not at.is_finite(): return false
	kind = found
	site = at
	state = "offer"
	hidden = false
	_root_up()
	var post := PROPS.signal_post()
	_stand(post,at)
	_sound("radio_open",-12.0)
	_describe()
	return true

## The card was tapped away: nothing more until the survivor comes back.
func hide_offer() -> void:
	if state!="offer": return
	hidden = true
	if is_instance_valid(root): root.visible = false
	_describe()

# ------------------------------------------------------------------ spots
## Bare, dry, gentle island ground at `at`, with room to stand something.
func _spot(on: Node3D, at: Vector3, clear: float) -> Vector3:
	var land := _land()
	var hit: Dictionary = land.ground_at(Vector3(at.x,on.global_position.y,at.z),45.0,12.0)
	if hit.is_empty() or hit.island!=on or Vector3(hit.normal).y<.86 or not (hit.collider as Node).is_in_group("island_ground"): return Vector3.INF
	var found: Vector3 = hit.position
	if found.y<director().effects.surfaces.height(found)+.6: return Vector3.INF
	if on.has_method("is_lava") and (on.call("is_lava",on.to_local(found)) or _flat(found,on.global_position)<9.0): return Vector3.INF
	for side in [Vector3(clear,0,0),Vector3(-clear,0,0),Vector3(0,0,clear),Vector3(0,0,-clear)]:
		var near: Dictionary = land.ground_at(found+side,2.5,2.5)
		if near.is_empty() or absf(Vector3(near.position).y-found.y)>clear*.35+.15: return Vector3.INF
	var space := player.get_world_3d().direct_space_state
	var room := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(clear*2.0,2.2,clear*2.0)
	room.shape = box
	room.transform = Transform3D(Basis.IDENTITY,found+Vector3.UP*(1.1+clear*.35+.15))
	room.collision_mask = 3
	room.exclude = [player.get_rid()]
	if not space.intersect_shape(room,1).is_empty(): return Vector3.INF
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(found+Vector3.UP*.4,found+Vector3.UP*7.0,3,[player.get_rid()])).is_empty(): return Vector3.INF
	for tree in get_tree().get_nodes_in_group("biome_resource"):
		if _flat(tree.global_position,found)<clear+1.3: return Vector3.INF
	for thing in get_tree().get_nodes_in_group("story_prop"):
		if _flat(thing.global_position,found)<6.0: return Vector3.INF
	for home in land.homes(on):
		if _flat(home.global_position,found)<10.0: return Vector3.INF
	for grove in get_tree().get_nodes_in_group("lantern_grove"):
		if grove.inside(found): return Vector3.INF
	return found

## A clear place on the island. Around `near` when given, else anywhere inland.
func find_spot(on: Node3D, seed_value: int, clear: float, keep_off: float, near: Vector3 = Vector3.INF, low: float = 0.0, high: float = 0.0, taken: Array = []) -> Vector3:
	var reach := _reach_of(on)
	for attempt in 90:
		var n := seed_value+attempt
		var angle := n*2.39996
		var at: Vector3
		if near.is_finite():
			at = near+Vector3(cos(angle),0,sin(angle))*lerpf(low,high,fposmod(n*.618,1.0))
			if _flat(at,on.global_position)>reach*.72: continue
		else:
			at = on.global_position+Vector3(cos(angle),0,sin(angle))*reach*lerpf(.12,.66,fposmod(n*.618,1.0))
		if _flat(at,player.global_position)<keep_off: continue
		var crowded := false
		for other: Vector3 in taken: crowded = crowded or _flat(other,at)<5.0
		if crowded: continue
		var found := _spot(on,at,clear)
		if found.is_finite(): return found
	return Vector3.INF

func _root_up() -> void:
	if is_instance_valid(root): root.queue_free()
	root = Node3D.new()
	root.name = "IslandMission"
	get_tree().current_scene.add_child(root)

func _stand(node: Node3D, at: Vector3, yaw: float = INF) -> Node3D:
	root.add_child(node)
	node.global_position = at
	node.rotation.y = fposmod(at.x*1.7+at.z,TAU) if yaw==INF else yaw
	return node

func _cover() -> void:
	for index in 3:
		var angle := index*TAU/3.0+float(_seed)
		var at := _spot(island,site+Vector3(cos(angle),0,sin(angle))*(6.0+index%2),.8)
		if not at.is_finite() or _flat(at,player.global_position)<2.0: continue
		var wall: StaticBody3D = preload("res://scripts/breakable_cover.gd").new()
		wall.player = player
		root.add_child(wall)
		wall.global_position = at
		wall.look_at(Vector3(site.x,at.y,site.z),Vector3.UP)

# ----------------------------------------------------------------- accepting
func accept() -> bool:
	if state!="offer": return false
	_root_up()
	state = "active"
	hidden = false
	points.clear()
	_mine.clear()
	_queue.clear()
	_spins.clear()
	_waves = 0
	_hold = 0.0
	_near = -1
	_drop = 0.0
	progress_value = 0.0
	integrity = 100.0
	machine = null
	var late := _reached("IRON AND SALT")
	match kind:
		"drill":
			machine = MACHINE.create("Drill",PROPS.drill(),600.0,Vector3(1.7,3.0,1.7))
			_arm_machine()
			_cover()
			_send(1,1 if late else 0,0 if late else 1)
		"relay":
			var relay := PROPS.relay()
			var body := StaticBody3D.new()
			body.collision_layer = 3
			body.collision_mask = 0
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1.1,1.1,.75)
			shape.shape = box
			shape.position.y = .55
			body.add_child(shape)
			body.add_child(relay)
			_spins.append(relay.get_node("Spin"))
			_stand(body,site)
			points.append({"at":site,"node":body,"done":false})
			_cover()
		"beacon":
			points.append({"at":site,"node":_stand(PROPS.beacon(),site),"done":false})
			progress_value = BEACON_SECONDS
			_cover()
		"crate":
			var pod := _stand(PROPS.crate(),site+Vector3.UP*24.0)
			points.append({"at":site,"node":pod,"done":false})
			_drone = ROBOT_VISUAL.skimmer()
			_drone.scale = Vector3.ONE*.7
			_stand(_drone,site+Vector3.UP*24.9,pod.rotation.y)
			for part in _drone.find_children("*","MeshInstance3D",true,false): part.set_instance_shader_parameter("tint",Color(.05,.62,1.0,1.0))
			_sound("thruster",-6.0,site+Vector3.UP*10.0)
		"squad":
			_send(0 if late else 3,2 if late else 0,1 if late else 0)
		"cable":
			_lay_cable()
		"race":
			var taken: Array = []
			var from := player.global_position
			var length := 0.0
			for index in 4:
				var at := site if index==0 else find_spot(island,_seed+index*17,.6,6.0,Vector3.INF,0,0,taken)
				if not at.is_finite(): continue
				taken.append(at)
				length += _flat(from,at)
				from = at
				points.append({"at":at,"node":_stand(PROPS.charge(),at),"done":false})
			progress_value = length/3.0+points.size()*3.0+15.0
		"samples":
			var biome := str(island.get_meta("biome",""))
			var taken: Array = []
			for index in 4:
				var at := site if index==0 else find_spot(island,_seed+index*23,.6,4.0,Vector3.INF,0,0,taken)
				if not at.is_finite(): continue
				taken.append(at)
				points.append({"at":at,"node":_stand(PROPS.sample(biome),at),"done":false})
	_sound("radio_open",-10.0)
	_warn(str(MISSIONS[kind].name),str(MISSIONS[kind].offer))
	_describe()
	return true

func _arm_machine() -> void:
	machine.director = director()
	machine.broken.connect(_machine_broken,CONNECT_DEFERRED)
	_stand(machine,site)

## The cable runs from the job post to the buried core, marker by marker.
func _lay_cable() -> void:
	var spots: Array[Vector3] = [site]
	for index in 3:
		var at := find_spot(island,_seed+index*31,.6,5.0,spots[-1],9.0,16.0,spots)
		if at.is_finite(): spots.append(at)
	for index in spots.size():
		var last := index==spots.size()-1 and index>0
		points.append({"at":spots[index],"node":_stand(PROPS.core() if last else PROPS.post(),spots[index]),"done":false})
	var run := PackedVector3Array()
	for index in spots.size()-1:
		var steps := maxi(1,ceili(spots[index].distance_to(spots[index+1])))
		for k in steps+1:
			var at := spots[index].lerp(spots[index+1],float(k)/steps)
			var side := (spots[index+1]-spots[index]).cross(Vector3.UP).normalized()*sin(k*1.7)*.12*float(k>0 and k<steps)
			var hit: Dictionary = _land().ground_at(at+side,2.0,3.0)
			run.append((Vector3(hit.position) if not hit.is_empty() else at+side)+Vector3.UP*.025)
	if run.size()>1: root.add_child(PROPS.cable(run))

# -------------------------------------------------------------------- robots
## Asks for machines; they arrive as the director has room.
func _send(skimmers: int, stalkers: int, extra: int = 0) -> void:
	for index in skimmers+extra: _queue.append("Skimmer")
	for index in stalkers: _queue.append("Stalker")
	_queue_wait = 1.5

func _feed_queue(step: float) -> void:
	if _queue.is_empty(): return
	_queue_wait -= step
	if _queue_wait>0.0 or player.is_swimming: return
	var species: String = _queue[0]
	var robot: Node3D = null
	var bearing := randf()*TAU
	if species=="Skimmer":
		robot = director().spawn(species,site+Vector3(cos(bearing)*38.0,13.0,sin(bearing)*38.0))
	else:
		var at := find_spot(island,randi()%97,.9,9.0,site,6.0,18.0)
		if at.is_finite():
			robot = director().spawn(species,at,at)
			if robot!=null: robot.roam = 16.0
		else: _queue[0] = "Skimmer"
	if robot==null: _queue_wait = 1.0;return
	_queue.pop_front()
	_queue_wait = .8
	var entry := {"robot":robot,"species":species,"dead":false}
	_mine.append(entry)
	robot.destroyed.connect(func(_dead: Node3D) -> void: entry.dead = true)

func living() -> int:
	var count := 0
	for entry in _mine:
		if not entry.dead and is_instance_valid(entry.robot): count += 1
	return count

func dead() -> int:
	var count := 0
	for entry in _mine:
		if entry.dead: count += 1
	return count

## Machines that flew off or were left behind come back after a break.
func _recall_lost() -> void:
	for index in range(_mine.size()-1,-1,-1):
		var entry := _mine[index]
		if not entry.dead and (not is_instance_valid(entry.robot) or entry.robot.leaving):
			_queue.append(entry.species)
			_queue_wait = 8.0
			_mine.remove_at(index)

# -------------------------------------------------------------------- running
## Which point the survivor can work on now, or -1.
func _reachable() -> int:
	if state!="active" or kind in ["drill","beacon","squad"]: return -1
	if kind=="crate" and _drop<1.0: return -1
	for index in points.size():
		if points[index].done: continue
		if kind=="cable" and index!=_next_point(): continue
		if _flat(player.global_position,points[index].at)<USE_REACH and absf(player.global_position.y-points[index].at.y)<2.5: return index
	return -1

func _next_point() -> int:
	for index in points.size():
		if not points[index].done: return index
	return -1

func _left() -> int:
	var count := 0
	for point in points:
		if not point.done: count += 1
	return count

## Cable posts only need walking past; everything else needs USE held.
func _needs_hold(index: int) -> bool:
	return kind!="cable" or index==points.size()-1

func _hold_time() -> float:
	return float({"relay":HACK_SECONDS,"crate":3.0,"cable":4.0,"race":1.0,"samples":1.6}.get(kind,2.0))

func _verb() -> String:
	return str({"relay":"HACK","crate":"OPEN","cable":"PULL","race":"DISARM","samples":"SAMPLE"}.get(kind,"USE"))

## The label of the USE button, empty when a job wants nothing here.
func caption() -> String:
	if not _restored or underground(): return ""
	if is_instance_valid(_spill_node) and player.global_position.distance_to(_spill_node.global_position)<USE_REACH: return "TAKE SUPPLIES"
	var index := _reachable()
	return "HOLD · "+_verb() if index>=0 and _needs_hold(index) else ""

## A press of USE. True when the press belongs to a mission.
func use() -> bool:
	var text := caption()
	if text.is_empty(): return false
	if text=="TAKE SUPPLIES": take_spill()
	else:
		player.call("play_action","pick",.8,points[_reachable()].at)
		_action_sound("switch")
	return true

func _play(delta: float) -> void:
	for spin in _spins:
		if is_instance_valid(spin): spin.rotate_y(delta*.7)
	if blocked() or underground(): return
	if kind=="crate" and _drop<1.0: _lower(delta)
	var index := _reachable()
	if index!=_near:
		_near = index
		if kind!="relay": _hold = 0.0
	if index<0: return
	if not _needs_hold(index):
		_finish_point(index)
		return
	if not Input.is_action_pressed("interact"): return
	if kind=="relay":
		# The hack keeps what it has, so a fight does not undo it.
		if _waves==0: _waves = 1;_send(2,0)
		progress_value = minf(HACK_SECONDS,progress_value+delta)
		if progress_value>=HACK_SECONDS*.55 and _waves==1:
			_waves = 2
			var late := _reached("IRON AND SALT")
			_send(0 if late else 2,1 if late else 0)
		if progress_value>=HACK_SECONDS: _finish_point(index)
		return
	if _hold==0.0 and kind=="cable" and combat_allowed() and _waves==0: _waves = 1;_send(2,0)
	_hold += delta
	if _hold>=_hold_time(): _finish_point(index)

func _finish_point(index: int) -> void:
	var point := points[index]
	point.done = true
	_hold = 0.0
	_action_sound("radio_receive" if kind=="relay" else "switch",-6.0)
	if kind in ["race","samples"]:
		if is_instance_valid(point.node): point.node.queue_free()
	if _left()==0: complete()
	else: _describe()

## The delivery drone lets the pod down and climbs away.
func _lower(delta: float) -> void:
	_drop = minf(1.0,_drop+delta/5.0)
	var height := 24.0*pow(1.0-_drop,2.0)
	var pod := points[0].node as Node3D
	pod.global_position = site+Vector3.UP*height
	if is_instance_valid(_drone):
		_drone.global_position = site+Vector3.UP*(height+.9)
		_drone.get_node("RotorL").rotation.y += delta*40.0
		_drone.get_node("RotorR").rotation.y -= delta*40.0
	if _drop>=1.0:
		_action_sound("body_impact",-4.0)
		director().effects.dust(site+Vector3.UP*.1,1.2)
		if combat_allowed() and not _story_here().has("robot"): _send(2,0)

func _run(step: float) -> void:
	# A raid of its own would crowd the job.
	director().next_raid = maxf(director().next_raid,90.0)
	if is_instance_valid(_drone) and _drop>=1.0:
		_drone.global_position += Vector3(1.0,1.4,.6)*step*7.0
		if _drone.global_position.y>site.y+28.0: _drone.queue_free()
	_recall_lost()
	_feed_queue(step)
	match kind:
		"drill":
			if is_instance_valid(machine) and machine.health<machine.max_health*.5 and _waves==0:
				_waves = 1
				_send(1,0)
		"beacon":
			var close := _flat(player.global_position,site)<18.0
			if close:
				progress_value = maxf(0.0,progress_value-step)
				if _waves<3 and progress_value<=BEACON_SECONDS-_waves*25.0:
					_waves += 1
					_send(2,0)
			for entry in _mine:
				if entry.dead or not is_instance_valid(entry.robot): continue
				var robot: Node3D = entry.robot
				if _flat(robot.global_position,site)>22.0: continue
				# Machines near the beacon keep cutting into it: shoot them off.
				integrity = maxf(0.0,integrity-step*.9)
				if randf()<step*.5:
					director().effects.tracer(robot.chest(),site+Vector3.UP*2.1,Color(1,.3,.08,.9),.02,.12)
					director().effects.sparks(site+Vector3.UP*2.1,Vector3.UP,4)
			if integrity<=0.0: fail("THE BEACON IS GONE")
			elif progress_value<=0.0: complete()
		"squad":
			if _queue.is_empty() and not _mine.is_empty() and dead()==_mine.size(): complete()
		"race":
			progress_value = maxf(0.0,progress_value-step)
			if progress_value<=0.0:
				for point in points:
					if not point.done: director().explosion(Vector3(point.at)+Vector3.UP*.3,.7)
				fail("TOO SLOW · THE CHARGES BLEW")

func _machine_broken() -> void:
	if state!="active" or not is_instance_valid(machine): return
	director().explosion(machine.chest(),2.0)
	director().explosion(machine.chest()+Vector3(.3,.8,-.2),1.2)
	director().slow(.45,.5)
	machine.queue_free()
	complete()

# -------------------------------------------------------------------- ending
func complete() -> void:
	if state!="active": return
	var name := _island_label(island)
	var loot: Dictionary = MISSIONS[kind].loot.duplicate()
	if kind=="beacon" and integrity>=75.0: loot["Power Cell"] = 1
	done[name] = int(done.get(name,0))+1
	var list: Array = ISLANDS[name]
	if list.has(kind): turn[name] = (list.find(kind)+1)%list.size()
	if wanted.get(name,"")==kind:
		wanted.erase(name);player.get_node("CanvasLayer/ScoutCase").relay_down.call_deferred(name)
	rest[name] = now()+REST_HOURS
	stay = 0.0
	_warned = false
	_sound("radio_open",-6.0)
	_warn(str(MISSIONS[kind].name)+" · DONE",_listed(loot))
	_give(loot,site)
	hint = _pick_next(name)
	_mark_hint()
	if not hint.is_empty(): _say(GOOD_WORK+" I see a signal at %s."%hint)
	_clear()
	player.call("_queue_save")

## Failing costs nothing: the same job is offered again a little later.
func fail(reason: String) -> void:
	if state!="active": return
	rest[_island_label(island) if is_instance_valid(island) else label] = now()+RETRY_HOURS
	_warn("MISSION LOST",reason)
	_say("It can wait. We try again soon.")
	for entry in _mine:
		if not entry.dead and is_instance_valid(entry.robot): entry.robot.leave();_dismiss_walker(entry.robot)
	_clear()
	player.call("_queue_save")

func _dismiss_walker(robot: Node3D) -> void:
	if robot.species!="Skimmer": robot.queue_free()

func _on_player_died() -> void:
	if state=="active": fail("YOU FELL")

func _listed(loot: Dictionary) -> String:
	var parts: PackedStringArray = []
	for item in loot: parts.append("+%d %s"%[int(loot[item]),str(item).to_upper()])
	return "  ".join(parts)

## The nearest island that is not resting, away from the one just played.
func _pick_next(from: String) -> String:
	var best := ""
	var score := INF
	var all := islands()
	for name in all:
		if name==from or now()<float(rest.get(name,0.0)): continue
		var worth: float = player.global_position.distance_to(all[name].global_position)+int(done.get(name,0))*200.0
		if worth<score: score = worth;best = name
	return best

## The sea chart shows where the next signal came from.
func _mark_hint() -> void:
	var all := islands()
	for name in all:
		if name==hint: all[name].set_meta("side_signal",true)
		elif all[name].has_meta("side_signal"): all[name].remove_meta("side_signal")

# -------------------------------------------------------------------- reward
func _give(loot: Dictionary, at: Vector3) -> void:
	var left := {}
	for item in loot:
		var amount := int(loot[item])
		var fits := _fits(item,amount)
		if fits>0:
			Inventory.try_exchange({},{item:fits})
			Inventory.notify_pickup(item,fits)
		if fits<amount: left[item] = amount-fits
	if left.is_empty(): return
	var name := _island_label(island)
	if not spill.is_empty():
		for item in spill.items: left[item] = int(left.get(item,0))+int(spill.items[item])
	spill = {"island":name,"items":left,"p":[at.x,at.y,at.z]}
	if is_instance_valid(_spill_node): _spill_node.queue_free()
	_spill_node = null
	player.call("_hud_toast","BAG FULL · THE REST WAITS IN A CRATE",3.5)

func _fits(item: String, amount: int) -> int:
	while amount>0 and not Inventory.can_store_rewards({item:amount}): amount -= 1
	return amount

## The waiting crate stands on its island while the survivor is near.
func _keep_spill() -> void:
	if spill.is_empty():
		if is_instance_valid(_spill_node): _spill_node.queue_free();_spill_node = null
		return
	var at := Vector3(float(spill.p[0]),float(spill.p[1]),float(spill.p[2]))
	var near := player.global_position.distance_to(at)<90.0
	if near and not is_instance_valid(_spill_node):
		var all := islands()
		if not all.has(spill.island) or all[spill.island].get("prepared")==false: return
		if _land().ground_at(at,3.0,6.0).is_empty(): return
		_spill_node = PROPS.crate()
		_spill_node.name = "MissionSpill"
		get_tree().current_scene.add_child(_spill_node)
		_spill_node.global_position = at
	elif not near and is_instance_valid(_spill_node):
		_spill_node.queue_free()
		_spill_node = null

func take_spill() -> void:
	if spill.is_empty(): return
	var taken := false
	for item in spill.items.keys():
		var fits := _fits(item,int(spill.items[item]))
		if fits<=0: continue
		Inventory.try_exchange({},{item:fits})
		Inventory.notify_pickup(item,fits)
		spill.items[item] = int(spill.items[item])-fits
		if spill.items[item]<=0: spill.items.erase(item)
		taken = true
	if not taken: player.call("_hud_toast","BAG FULL · MAKE ROOM FIRST",2.5)
	else:
		player.call("play_action","pick",.8,_spill_node.global_position)
		_action_sound("unpack")
	if spill.items.is_empty():
		spill = {}
		_keep_spill()
	player.call("_queue_save")

func _clear() -> void:
	state = "idle"
	kind = ""
	marker = Vector3.INF
	site = Vector3.INF
	points.clear()
	_mine.clear()
	_queue.clear()
	_spins.clear()
	_near = -1
	_hold = 0.0
	machine = null
	_drone = null
	if is_instance_valid(root):
		root.name = "IslandMissionDone"
		root.queue_free()
	root = null
	island = null
	_describe()

# -------------------------------------------------------------- search party
func party_allowed() -> bool:
	if not combat_allowed() or int(player.call("get_survival_day"))<FIRST_PARTY_DAY: return false
	if underground() or boss_fight() or _story_step().has("wave") or director()._hidden(): return false
	return state!="active" and director().robots().is_empty()

func _patrol(step: float, ground: Node3D) -> void:
	if ground==null:
		# A short swim does not shake them off; a voyage does.
		_away += step
		if _away>180.0: stay = 0.0;_warned = false
		return
	var name := _island_label(ground)
	if name!=_stay_island:
		_stay_island = name
		stay = 0.0
		_warned = false
	_away = 0.0
	if state=="active": return
	stay = minf(stay+step,STAY_LIMIT)
	if stay<STAY_LIMIT-WARN_AHEAD or not party_allowed(): return
	if not _warned:
		_warned = true
		stay = STAY_LIMIT-WARN_AHEAD
		_say("We have stayed too long. AEON will send a search party. Arm up, or sail on.")
		return
	if stay>=STAY_LIMIT: send_party()

func send_party() -> bool:
	if not party_allowed(): return false
	if director()._moonless(): stay = STAY_LIMIT-60.0;return false
	var late := _reached("IRON AND SALT")
	var made: int = director().raid(2,1.2)
	if made==0: return false
	var on := standing_on()
	if late and on!=null:
		var at := find_spot(on,randi()%97,.9,18.0,player.global_position,18.0,28.0)
		if at.is_finite():
			var walker: Node3D = director().spawn("Stalker",at,at)
			if walker!=null: walker.roam = 22.0;walker.senses.told(player.global_position)   # they come for him
	_warn("SEARCH PARTY","FIGHT OR FIND COVER")
	director().next_raid = maxf(director().next_raid,300.0)
	stay = 0.0
	_warned = false
	return true

# --------------------------------------------------------------- card, marker
## Texts and the marker for the card overlay, refreshed five times a second.
func _describe() -> void:
	marker = Vector3.INF
	card_fill = -1.0
	card_title = ""
	card_line = ""
	card_note = ""
	if state=="offer":
		if hidden: return
		card_title = "SIDE MISSION · "+str(MISSIONS[kind].name)
		card_line = str(MISSIONS[kind].offer)
		card_note = "Walk to the marker · tap to hide"
		marker = site+Vector3.UP*2.5
		return
	if state!="active": return
	card_title = str(MISSIONS[kind].name)
	var index := _next_point()
	if kind in ["race","samples"]:
		var best := INF
		for k in points.size():
			if not points[k].done and _flat(player.global_position,points[k].at)<best: best = _flat(player.global_position,points[k].at);index = k
	# Above the prop, so the diamond never covers what it points at.
	var above := float({"relay":3.6,"beacon":3.4}.get(kind,1.6))
	if index>=0: marker = Vector3(points[index].at)+Vector3.UP*above
	var total := points.size()
	match kind:
		"drill":
			var share: float = machine.health/machine.max_health if is_instance_valid(machine) else 0.0
			card_line = "Destroy the AEON drill"
			card_note = "Drill %d%%"%ceili(share*100.0)
			card_fill = 1.0-share
			marker = site+Vector3.UP*3.4
		"relay":
			card_line = "Hold USE at the relay"
			card_note = "Hack %d%%"%floori(progress_value/HACK_SECONDS*100.0)
			card_fill = progress_value/HACK_SECONDS
		"crate":
			card_line = "The pod is coming down" if _drop<1.0 else "Hold USE to open the pod"
			card_fill = _hold/_hold_time()
		"beacon":
			card_line = "Hold the beacon · %d s"%ceili(progress_value) if _flat(player.global_position,site)<18.0 else "Get back to the beacon"
			card_note = "Beacon %d%%"%ceili(integrity)
			card_fill = 1.0-progress_value/BEACON_SECONDS
		"squad":
			var all := _mine.size()+_queue.size()
			card_line = "Destroy the marked scouts"
			card_note = "%d of %d down"%[dead(),all]
			card_fill = float(dead())/maxf(1.0,all)
			for entry in _mine:
				if not entry.dead and is_instance_valid(entry.robot): marker = entry.robot.chest()+Vector3.UP*1.0;break
		"cable":
			var at_core := index==total-1
			card_line = "Hold USE to pull the core" if at_core else "Follow the cable markers"
			card_note = "%d of %d"%[total-_left(),total]
			card_fill = _hold/_hold_time() if at_core and _hold>0.0 else float(total-_left())/maxf(1.0,total)
		"race":
			card_line = "Disarm the charges · %d s"%ceili(progress_value)
			card_note = "%d of %d"%[total-_left(),total]
			card_fill = float(total-_left())/maxf(1.0,total)
		"samples":
			card_line = "Hold USE to take samples"
			card_note = "%d of %d"%[total-_left(),total]
			card_fill = float(total-_left())/maxf(1.0,total)

# ---------------------------------------------------------------------- save
func save_state() -> Dictionary:
	if not _restored:
		var loaded: Variant = Inventory.loaded_meta.get("island_missions",{})
		return loaded.duplicate(true) if loaded is Dictionary else {}
	return {"wanted":wanted.duplicate(),"turn":turn.duplicate(),"rest":rest.duplicate(),"done":done.duplicate(),"stay":stay,"island":_stay_island,"spill":spill.duplicate(true),"hint":hint}

static func _number(value: Variant, fallback: float, low: float, high: float) -> float:
	return clampf(float(value),low,high) if (value is int or value is float) and is_finite(float(value)) else fallback

static func _table(value: Variant, high: float) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for name in value:
			if ISLANDS.has(str(name)): out[str(name)] = _number(value[name],0.0,0.0,high)
	return out

func restore_state(data: Variant) -> void:
	_clear()
	wanted = {};turn = {};rest = {};done = {};spill = {};hint = "";stay = 0.0;_stay_island = "";_warned = false
	if is_instance_valid(_spill_node): _spill_node.queue_free();_spill_node = null
	if not data is Dictionary: return
	if data.get("wanted") is Dictionary:
		for name in data["wanted"]: if ISLANDS.has(str(name)) and MISSIONS.has(str(data["wanted"][name])): wanted[str(name)] = str(data["wanted"][name])
	turn = _table(data.get("turn"),100.0)
	rest = _table(data.get("rest"),100000000.0)
	done = _table(data.get("done"),100000.0)
	stay = _number(data.get("stay"),0.0,0.0,STAY_LIMIT-WARN_AHEAD)
	_stay_island = str(data.get("island",""))
	hint = str(data.get("hint","")) if ISLANDS.has(str(data.get("hint",""))) else ""
	_mark_hint()
	var saved: Variant = data.get("spill",{})
	if not saved is Dictionary or not saved.get("items") is Dictionary or not saved.get("p") is Array or saved.p.size()!=3: return
	for coordinate in saved.p:
		if not (coordinate is int or coordinate is float) or not is_finite(float(coordinate)) or absf(float(coordinate))>200000.0: return
	var items := {}
	for item in saved["items"]:
		var amount := int(_number(saved["items"][item],0.0,0.0,200.0))
		if amount>0: items[str(item)] = amount
	if not items.is_empty() and ISLANDS.has(str(saved.get("island",""))):
		spill = {"island":str(saved.island),"items":items,"p":[float(saved.p[0]),float(saved.p[1]),float(saved.p[2])]}

func _exit_tree() -> void:
	if is_instance_valid(root): root.queue_free()
	if is_instance_valid(_spill_node): _spill_node.queue_free()
