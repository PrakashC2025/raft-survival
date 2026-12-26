extends RefCounted
## What a machine knows about the survivor, and nothing more. It sees in front
## of it, hears steps, running and shots, grows sure little by little, and when
## it loses him it only goes to the place where it saw or heard him last.
const TICK := .2
const SIGHT := 24.0
const FORGET := 3.0             # seconds out of sight before it admits it lost him
const SEARCH := 15.0
## calm: on patrol, doubt: stops and listens, check: walks to the sound,
## sure: fights, search: looks round the last place.
var mind := "sure"
var doubt := 0.0                # 0..1
var last := Vector3.INF         # where it believes he is
var seeing := true
var line := ""                  # a short thought over its head
var line_left := 0.0
var guard := false              # walks a beat and can go back to it
var _robot: CharacterBody3D
var _wait := 0.0
var _unseen := 0.0
var _quiet := 0.0
var _since := 0.0
static var _told := false

func setup(robot: CharacterBody3D, on_guard: bool) -> void:
	_robot = robot;guard = on_guard;_wait = randf()*TICK
	if on_guard: mind = "calm";seeing = false
func unaware() -> bool: return mind!="sure"
func searching() -> bool: return mind=="search"

func step(delta: float) -> void:
	line_left = maxf(0.0,line_left-delta);_since += delta;_wait -= delta
	if _wait>0.0: return
	var passed := TICK-_wait;_wait = TICK
	var player := _robot.player as CharacterBody3D
	seeing = _sees(player)
	if mind=="sure":
		if seeing: last = player.global_position;_unseen = 0.0
		else: _unseen += passed
		if not last.is_finite(): last = player.global_position
		if _unseen>FORGET: _turn("search","WHERE DID YOU GO?");doubt = .8
		return
	var far := _robot.global_position.distance_to(player.global_position)
	var gain := 0.0
	if seeing: gain += lerpf(2.8,.55,clampf((far-4.0)/(SIGHT-4.0),0,1))*(.45 if player.get_node("SurvivorMoves").sitting else 1.0)*(2.0 if mind=="search" else 1.0)
	var heard := loudness(player,far)
	if seeing or heard>0.0: last = player.global_position;_quiet = 0.0
	else: _quiet += passed
	doubt += gain*passed
	# A sound alone never proves it is him: it only brings the machine over.
	if heard>0.0: doubt = maxf(doubt,minf(.95,doubt+heard*passed))
	elif not seeing and _quiet>1.5 and mind!="search": doubt = maxf(0.0,doubt-.09*passed)
	if doubt>=1.0: notice();return
	match mind:
		"calm":
			if doubt>=.35: _turn("doubt","HEARD SOMETHING")
		"doubt":
			if doubt>=.70: _turn("check","WHO IS THERE?")
			elif doubt<.12: _turn("calm","JUST THE WIND")
		"check":
			if doubt<.40: _turn("doubt","NOBODY HERE")
		"search":
			if heard>0.0: _since = 0.0
			if guard and _since>SEARCH: doubt = .34;_turn("doubt","LOST HIM")

## Loudness per second at this distance. Standing, sitting or creeping with the
## stick only half pushed makes no sound at all.
func loudness(player: CharacterBody3D, far: float) -> float:
	if far<45.0 and is_instance_valid(_robot.director) and float(_robot.director.get("_fight_quiet"))<.3: return 4.0
	var suit := player.get_node_or_null("ExoSuit")
	if suit!=null and bool(suit.get("flying")): return .8 if far<26.0 else 0.0
	var pace := Vector2(player.velocity.x,player.velocity.z).length()
	if pace<1.7: return 0.0
	var reach := 17.0 if pace>3.4 else 8.5
	return (.85 if pace>3.4 else .26)*clampf(1.4-far/reach,.35,1.0) if far<reach else 0.0

func _sees(player: CharacterBody3D) -> bool:
	var to := player.global_position-_robot.global_position
	var far := to.length()
	var open := mind=="sure"
	if far>(42.0 if open else SIGHT): return false
	if far>(5.0 if open else 1.6):
		var flat := Vector3(to.x,0,to.z).normalized()
		if (-_robot.global_basis.z).dot(flat)<(-.2 if open else .45 if mind=="calm" else .1): return false
	return _robot._sees_player()

## Sees him for certain, or was hit. Its friends close by come to look.
func notice() -> void:
	var was := mind
	last = _robot.player.global_position;_unseen = 0.0;doubt = 1.0;mind = "sure"
	if was=="sure": return
	line = "THERE YOU ARE!";line_left = 1.8
	_robot.state = "move";_robot._clock = 0.0
	_robot.player.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick("robot_charge"),-6.0,_robot.optic())
	for other in _robot.get_tree().get_nodes_in_group("robot"):
		if other==_robot or other.get("senses")==null or other.global_position.distance_to(_robot.global_position)>22.0: continue
		other.senses.told(last)
func told(at: Vector3) -> void:
	if mind=="sure": return
	last = at;doubt = maxf(doubt,.85);_quiet = 0.0
	if mind!="search": _turn("check","")

func _turn(next: String, says: String) -> void:
	mind = next;_since = 0.0;_unseen = 0.0
	if not says.is_empty(): line = says;line_left = 2.0
	if next=="doubt" and not _told and is_instance_valid(_robot.director) and _robot.director.hud()!=null:
		_told = true;_robot.director.hud().warn("IT HEARD YOU","GO SLOW OR HIDE BEHIND SOMETHING",3.5)

## Where the machine wants to be now, while it is not fighting.
func goal() -> Vector3:
	if mind=="calm":
		var beat := floorf(_robot._age/7.0)*2.4+float(_robot.get_instance_id()%7)
		return _robot.home+Vector3(cos(beat),0,sin(beat))*minf(7.0,_robot.roam*.6)
	if mind=="doubt" or not last.is_finite(): return _robot.global_position
	if mind=="check" or _since<4.0: return last
	var round := floorf(_since/3.5)*2.2
	return last+Vector3(cos(round),0,sin(round))*minf(16.0,3.5+_since*.3)
func looks_at() -> Vector3:
	if mind=="calm" or not last.is_finite(): return goal()
	if mind=="doubt": return last
	return goal() if _robot.global_position.distance_to(goal())>1.5 else _robot.global_position+Vector3(cos(_since*1.3),0,sin(_since*1.3))*4.0
