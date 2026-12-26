extends Node
## The staged battle "THE IRON TIDE": four waves above the sea beside Driftwood
## Cay. A wave that is beaten stays beaten: falling or leaving only costs the
## wave that was running. Machines are reused, and only a few attack at once.
const KINDS := preload("res://scripts/army_kinds.gd")
const ROBOT := preload("res://scripts/war_robot.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const CHAPTER := "THE IRON TIDE"
const EVENT := "story:robot_war"
const ISLE := "Driftwood Cay"
const LEAVE := 150.0
var army: Node
var running := false
var wave := 0                    # the next wave to beat; saved
var wins := 0
var centre := Vector3.ZERO
var called := false              # a test or a replay: the story is left alone
var focus: Node3D
var pause := 0.0                 # seconds until the next wave comes
var _queue: Array[String] = []
var _pool: Array[Node3D] = []
var _tick := 0.0
var _wait := 4.0
var _told := 0.0
var _coming := 0.0
var _begun := false

func _ready() -> void: name = "RobotWar"
func most() -> int: return [7,5,7,9,9][clampi(GameSettings.profile_index(),0,4)]
## Fewer machines on a small phone, each a little stronger.
func tougher() -> float: return {5:1.35,7:1.12}.get(most(),1.0)

func alive() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for robot in _pool:
		if is_instance_valid(robot) and not robot.is_queued_for_deletion() and robot.state!="gone" and not robot.dying: out.append(robot)
	return out
func left() -> int: return alive().size()+_queue.size()
func halted() -> bool: return Stats.health<=0.0 or GameSettings.is_open or army.director().scene_playing()

## One of each made while the game loads, so a wave builds nothing.
func prepare() -> void:
	for kind in ["Hive","Lancer","Lancer","Bastion","Bastion"]: _make(kind)
	for index in 5: _make("Shrike")
func _make(kind: String) -> Node3D:
	var made: CharacterBody3D = ROBOT.new();made.species = kind;made.army = army;made.war = self;made.player = army.player;made.state = "gone"
	army.world().add_child(made);_pool.append(made)
	return made
func _take(kind: String) -> Node3D:
	for robot in _pool:
		if is_instance_valid(robot) and not robot.is_queued_for_deletion() and robot.species==kind and robot.state=="gone": return robot
	return _make(kind)

# ------------------------------------------------------------ the story side
func in_story() -> bool:
	var story: Node = army.player.get_node_or_null("StoryMissions")
	return story!=null and str(story.call("chapter_name"))==CHAPTER
func done() -> bool: return int(army.progress().events.get(EVENT,0))>0
func island() -> Node3D:
	var found: Node3D = null
	if army.player.has_node("StoryMissions"): found = army.player.get_node("StoryMissions").call("_island_named",ISLE)
	return found
func spot() -> Vector3:
	var isle := island()
	return isle.global_position if isle!=null else Vector3.INF
func near() -> bool:
	var isle := island()
	return isle!=null and army.body_point().distance_to(isle.global_position)<float(isle.get_meta("arrival_radius",20.0))+30.0
const SAID := ["Their fleet is close. Not yet.","Build one robot of your own.","Bring a gun or the exo suit.","Heal first."] ## voice: NOVA
func lacks() -> PackedStringArray:
	var out: PackedStringArray = []
	if army.robots.is_empty(): out.append("BUILD ONE ROBOT OF YOUR OWN (CRAFT)")
	if not Inventory.has("Exo Suit",1) and not ["Scrap Rifle","Arc Cannon","Salvage Pistol"].any(func(item: String) -> bool: return Inventory.has(item,1)): out.append("BRING A GUN OR THE EXO SUIT")
	if Stats.health<45.0: out.append("HEAL FIRST")
	return out

static func _sentence(text: String) -> String: return text.left(1).to_upper()+text.substr(1).to_lower()

func guide() -> Dictionary:
	var short := lacks();var step := "";var how := ""
	if running: step = "Beat wave %d of %d: %s"%[wave+1,KINDS.WAVES.size(),str(KINDS.WAVES[wave].title).capitalize()];how = _sentence(str(KINDS.WAVES[wave].tip))
	elif not short.is_empty(): step = _sentence(str(short[0]));how = "Open CRAFT and make a robot from Robot Scrap, Metal and a Power Cell. It joins you by itself."
	elif not near(): step = "Sail or fly to "+ISLE;how = "The machine fleet gathers over the water there. Your robots come with you."
	else: step = "Get ready: the fleet is coming";how = "SQUAD gives orders and lets you fly a robot or send your suit out alone."
	var at := spot()
	return {"title":CHAPTER,"step":step,"how":how,"missing":"" if short.is_empty() else _sentence(str(short[0])),"where":at if at.is_finite() else null,"place":ISLE,"node":island(),"near":float(island().get_meta("arrival_radius",20.0))+20.0 if island()!=null else 20.0,"progress":wave,"total":KINDS.WAVES.size()}

# ------------------------------------------------------------------- battle
func start(at: Vector3, test: bool = false) -> bool:
	if running: return false
	centre = at;called = test;running = true;pause = 3.5;_queue.clear();focus = null;_begun = false
	army.restore_all(1.0 if test else .7)
	if army.order=="hold": army.give("follow")
	for robot in army.director().robots(): robot.leave()
	if wave>0 and not test: army.hud().warn("THE FLEET RETURNS","WAVE %d OF %d"%[wave+1,KINDS.WAVES.size()],3.0)
	else: wave = 0;army.hud().card(CHAPTER,"AEON sends its war fleet. Break four waves. Your robots fight beside you.")
	army.player.call("play_world_sfx",CONTACT.pick("alarm"),-4.0)
	army.player.call("checkpoint","BEFORE THE IRON TIDE")
	return true

## Settings > Bosses, and FIGHT AGAIN at the place: over the open water nearby.
func call_war() -> bool:
	if army.player.is_swimming or Stats.health<=0.0: army.toast("STAND ON THE RAFT OR AN ISLAND FIRST");return false
	if army.robots.is_empty() and army.packed_kinds().is_empty() and Inventory.unlock_all: army.grant()
	stop();wave = 0
	return start(_open_water(),true)
func _open_water() -> Vector3:
	var from: Vector3 = army.player.global_position;var best := from+Vector3.FORWARD*26.0;var top := -INF
	for index in 8:
		var at := from+Vector3.FORWARD.rotated(Vector3.UP,index*TAU/8.0)*30.0;var worth := randf()
		for isle in get_tree().get_nodes_in_group("island"):
			if isle is Node3D: worth += minf(isle.global_position.distance_to(at)-float(isle.get_meta("arrival_radius",20.0)),40.0)*.1
		if worth>top: top = worth;best = at
	best.y = army.sea(best)
	return best

func stop() -> void:
	running = false;_queue.clear();focus = null
	for robot in _pool:
		if is_instance_valid(robot) and not robot.is_queued_for_deletion() and robot.state!="gone": robot._retire()
	army.shots.clear()

func _open_wave() -> void:
	_queue.clear()
	var list: Array = KINDS.WAVES[wave].foes.duplicate()
	if most()<=5: while list.size()>5 and list.has("Shrike"): list.remove_at(list.rfind("Shrike"))
	for kind in list: _queue.append(kind)
	army.hud().warn(str(KINDS.WAVES[wave].title),str(KINDS.WAVES[wave].tip),3.6)
	army.player.call("play_world_sfx",CONTACT.pick("alarm"),-9.0);_begun = true;_coming = 0.0

func launch(at: Vector3) -> void:
	for index in 2:
		if alive().size()<most(): _enter("Shrike",at+Vector3(index*1.6-.8,-.4*index,0))

func _enter(kind: String, at: Vector3 = Vector3.INF) -> void:
	var robot := _take(kind)
	if not at.is_finite():
		var out: Vector3 = (centre-army.player.global_position)*Vector3(1,0,1)
		out = (out.normalized() if out.length()>1.0 else Vector3.FORWARD).rotated(Vector3.UP,randf_range(-.6,.6))
		at = army.player.global_position+out*58.0+Vector3.UP*randf_range(7.0,16.0)
		at.y = maxf(at.y,army.sea(at)+5.0)
	robot.rise(at,tougher())

func fallen(robot: Node3D) -> void:
	army.kills += 1
	if focus==robot: focus = null
	army.hud().downed(robot.species.to_upper(),{});army.director().noise()
	army.director().drop_health(robot.global_position,{"Shrike":4.0,"Bastion":12.0,"Lancer":10.0,"Hive":40.0}[robot.species],{"Shrike":1,"Bastion":3,"Lancer":2,"Hive":6}[robot.species])
	if robot.species=="Hive": army.director().slow(.3,1.2)
func free_seat(_robot: Node3D) -> void: pass
func rested(_robot: Node3D) -> void: pass

## Only a few attack at once; the others wait their turn where he can see them.
func may_attack(robot: Node3D) -> bool:
	if robot.species=="Hive": return true
	var busy := 0;var lances := 0
	for other in alive():
		if other==robot or other.species=="Hive": continue
		if other.state in ["charge","hold","dive","burst"]: busy += 1;lances += int(other.species=="Lancer")
	return busy<2+int(wave>0)+int(wave>1)+int(wave>2) and not (robot.species=="Lancer" and lances>0)

## [ally or null, shoot at the body he left]
func pick_target(robot: Node3D) -> Array:
	var remote: Node = army.remote
	if remote.on and randf()<.12: return [null,true]
	if randf()<(.52 if robot.species!="Lancer" else .62): return [remote.driving,false]
	var near_one: Node3D = null;var best := 1e9
	for ally in army.robots:
		if not ally.alive(): continue
		var far: float = ally.global_position.distance_to(robot.global_position)*randf_range(.7,1.4)
		if far<best: best = far;near_one = ally
	return [near_one,false]

func _process(delta: float) -> void:
	if army==null or not army.awake(): return
	_tick += delta
	if running: _run(delta);return
	if _tick<.5: return
	var step := _tick;_tick = 0.0;_told = maxf(0.0,_told-step)
	if not in_story() or done(): return
	if not near() or army.remote.on or army.player.is_swimming: _wait = 5.0;return
	if army.director().titan()!=null: return
	var short := lacks()
	if not short.is_empty():
		if _told<=0.0: _told = 20.0;army.hud().say("NOVA","Their fleet is close. Not yet. "+preload("res://scripts/robot_director.gd").wishes(PackedStringArray(Array(short).map(func(wish: String) -> String: return wish.trim_suffix(" (CRAFT)")))))
		return
	_wait -= step
	if _wait<=0.0:
		_wait = 6.0
		var isle := island();var out: Vector3 = (army.player.global_position-isle.global_position)*Vector3(1,0,1)
		out = out.normalized() if out.length()>2.0 else Vector3.FORWARD
		start(isle.global_position+out*(float(isle.get_meta("arrival_radius",20.0))+30.0))

func _run(delta: float) -> void:
	if halted(): return
	if Vector2(army.body_point().x-centre.x,army.body_point().z-centre.z).length()>LEAVE:
		stop();_wait = 6.0;army.hud().warn("YOU LEFT THE BATTLE","COME BACK: WAVE %d IS WAITING"%(wave+1),3.0);return
	army.director().noise()
	if pause>0.0:
		pause -= delta
		if pause<=0.0: _open_wave()
		return
	_coming -= delta
	if not _queue.is_empty() and _coming<=0.0 and alive().size()<most(): _coming = .55;_enter(_queue.pop_front())
	if _begun and _queue.is_empty() and alive().is_empty():
		wave += 1;_begun = false
		if wave>=KINDS.WAVES.size(): _win();return
		pause = 6.0;army.restore_all(.6);army.rest_all(.35);Stats.change_health(18.0)
		army.hud().warn("WAVE BROKEN","%d OF %d · YOUR ROBOTS ARE MENDED"%[wave,KINDS.WAVES.size()],3.0)
		army.player.call("play_world_sfx",CONTACT.pick("suit_on"),-6.0)
		if not called: army.player.call("checkpoint","WAVE %d BROKEN"%wave)

func _win() -> void:
	var first := not done() and not called
	running = false;wave = 0;wins += 1
	army.shots.clear();army.rest_all(1.0)
	army.hud().card("THE TIDE TURNS","The sky is clear. Your robots did not break.")
	if first or not called: army.director()._give(KINDS.REWARD);army.hud().downed("THE FLEET",KINDS.REWARD)
	army.director().next_raid = maxf(army.director().next_raid,240.0)
	if not called: army.progress().call("record",EVENT,1)
	army.player.call("_queue_save")

func on_death() -> void:
	if not running: return
	stop();_wait = 12.0
	army.toast("BEATEN WAVES STAY BEATEN · COME BACK TO WAVE %d"%(wave+1),5.0)
