extends Node
## Also what a machine does to the survivor's body: the claw that holds him
## (BREAK FREE) and the cold that slows him (drag).
## On the back of a fallen titan: walking over its moving stone, holding on
## when it bucks, and the blows only a hand up there can deal. Everything is
## one USE button whose label says what it will do; JUMP leaps clear.
const VISUAL := preload("res://scripts/titan_visual.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const FEET := .92
const SPEED := 2.5
var player: CharacterBody3D
var active := false
var titan: Node3D
var at := Vector2(0,.2)          # across and along the spine, titan metres
var speed := 0.0
var grip := 0.0
var _wait := 0.0
var _hop := 0.0
var _hop_from := Vector3.ZERO
var _view := -1
var _pending := Callable()
var _pending_left := 0.0
var held := false
var _hold := Callable()          # where the claw is
var chilled := 0.0               # seconds of stiff legs left

func _ready() -> void: name = "TitanRider";player = get_parent() as CharacterBody3D

func _process(delta: float) -> void: chilled = maxf(0.0,chilled-delta)
## How much of his speed the cold leaves him.
func drag() -> float: return .52 if chilled>0.0 else 1.0

## The claw closes round him: he hangs in it until he breaks free or is thrown.
func grabbed(by: Node3D, where: Callable) -> void:
	if active: return
	titan = by;active = true;held = true;_hold = where;speed = 0.0;_hop = 0.0;grip = 0.0;_view = -1
	player.velocity = Vector3.ZERO

func _foe() -> Node3D:
	if is_instance_valid(titan) and not titan.dying: return titan
	titan = null
	for found in get_tree().get_nodes_in_group("titan"):
		if not found.dying and not found.is_queued_for_deletion(): titan = found
	return titan

func seat() -> Vector3: return titan.visual.torso.global_transform*titan.visual.back.point(at)+Vector3.UP*FEET

func can_climb() -> bool:
	var foe := _foe()
	if active or foe==null or foe.phase=="armour" or player.is_swimming or is_instance_valid(player.boat_vehicle): return false
	return _flat(foe.visual.torso.global_position)<3.4*foe.size+.6 or _flat(foe.visual.pelvis.global_position)<2.6*foe.size+.8
func _flat(point: Vector3) -> float: return Vector2(point.x-player.global_position.x,point.z-player.global_position.z).length()

func _near_seal() -> int:
	var best := -1;var near: float = 1.55*titan.size
	for index in 2:
		var far: float = titan.seal_point(index).distance_to(player.global_position+Vector3.DOWN*.7)
		if titan.seals[index]>0 and far<near: near = far;best = index
	return best
func _near_hatch() -> bool: return absf(at.x)<1.35 and at.y>-.1 and at.y<2.55

## What USE does now; empty when nothing here concerns a titan.
func caption() -> String:
	var foe := _foe()
	if foe==null: return ""
	if held: return "BREAK FREE"
	if not active: return "HOOK THE LEG" if foe.can_hook() else "CLIMB UP" if can_climb() else ""
	if _hop>0.0: return ""
	if foe.buck_warning() or foe.bucking(): return "HOLD ON"
	if foe.phase=="seals": return "BREAK LOCK" if _near_seal()>=0 else "TO THE SHOULDER"
	if not _near_hatch(): return "TO THE HATCH"
	return "STRIKE CORE" if foe.hatch>0.0 else "HOOK HATCH"

func use() -> void:
	var foe := _foe()
	if foe==null: return
	match caption():
		"HOOK THE LEG":
			if not Inventory.has("Rope",1): player.call("_hud_toast","YOU NEED A ROPE FOR THE HOOK",3.0)
			else: foe.hook_leg()
		"CLIMB UP": _mount()
		"BREAK FREE": titan.powers.tries += 1;player.call("play_world_sfx",CONTACT.pick("robot_hit"),-4.0,player.global_position)
		"HOLD ON": grip = 1.9
		"BREAK LOCK": _blow(foe.seal_blow.bind(_near_seal()),foe.seal_point(_near_seal()))
		"HOOK HATCH":
			if _wait<=0.0: _wait = .8;foe.open_hatch()
		"STRIKE CORE": _blow(foe.core_strike,foe.core_point())

func _blow(land: Callable, where: Vector3) -> void:
	if _wait>0.0: return
	_wait = .78;_pending = land;_pending_left = .36
	var to := where-player.global_position
	player.rotation.y = atan2(-to.x,-to.z)
	player.call("play_action","mine",.7,where)

func _mount() -> void:
	active = true;grip = 0.0;speed = 0.0;_hop = .75;_hop_from = player.global_position
	var local: Vector3 = titan.visual.torso.global_transform.affine_inverse()*player.global_position
	at = Vector2(clampf(local.x,-.7,.7),.35)
	_view = int(player.cam_mode)
	if _view==0: player.cam_mode = 2;player.call("_apply_camera_mode")
	player.velocity = Vector3.ZERO
	player.call("play_world_sfx",CONTACT.pick("cloth"),-5.0)

func advance(delta: float) -> void:
	if not is_instance_valid(titan) or titan.is_queued_for_deletion(): _release(Vector3.UP*2.0);return
	if titan.dying: leap_clear();return
	if held:
		var claw: Vector3 = _hold.call();player.global_position = player.global_position.lerp(claw+Vector3.DOWN*.15,1.0-exp(-22.0*delta));player.velocity = Vector3.ZERO;return
	_wait = maxf(0.0,_wait-delta);grip = maxf(0.0,grip-delta)
	if _pending_left>0.0:
		_pending_left -= delta
		if _pending_left<=0.0 and _pending.is_valid():
			var land := _pending;_pending = Callable();land.call()
			if not active or titan.dying: return
	if _hop>0.0:
		_hop -= delta
		var u := 1.0-clampf(_hop/.75,0,1)
		player.global_position = _hop_from.lerp(seat(),smoothstep(0,1,u))+Vector3.UP*sin(u*PI)*1.3;speed = 0.0;return
	var input := Vector2.ZERO
	var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	if not GameSettings.is_open and (overlay==null or not overlay.gameplay_input_blocked()): input = Input.get_vector("move_left","move_right","move_back","move_forward")
	speed = 0.0
	if input.length()>.1 and grip<=0.0 and not titan.bucking() and _pending_left<=0.0:
		var way: Vector3 = player.call("_get_movement_direction",input)
		var local: Vector3 = titan.visual.torso.global_basis.orthonormalized().inverse()*way
		var step: Vector2 = Vector2(local.x,local.y).limit_length(1.0)*SPEED*delta/titan.size
		for trial in [step,Vector2(step.x,0),Vector2(0,step.y)]:
			var next: Vector2 = at+trial
			if titan.visual.back.firm(next.x,next.y) and absf(titan.visual.back.height(next.x,next.y)-titan.visual.back.height(at.x,at.y))<.42 and not (titan.hatch>0.0 and absf(next.x)<.55 and absf(next.y-1.28)<.50): at = next;speed = SPEED*input.length();break
	if titan.hatch>0.0 and absf(at.x)<.55 and absf(at.y-1.28)<.50: at.x = .72 if at.x>=0.0 else -.72
	player.global_position = seat();player.velocity = Vector3.ZERO
	if Input.is_action_just_pressed("jump"): _release((player.call("_get_movement_direction",input) as Vector3)*3.5-player.global_basis.z*2.0+Vector3.UP*4.2)

## The titan heaves: whoever is not holding on goes flying.
func bucked() -> void:
	if not active or held or _hop>0.0: return
	if grip>0.0: player.call("play_world_sfx",CONTACT.pick("cloth"),-3.0);return
	var side: Vector3 = titan.visual.torso.global_basis.x.normalized()*(1.0 if at.x>=0.0 else -1.0)
	var foe := titan
	_release(side*6.5+Vector3.UP*4.6)
	foe.director.hurt_player(foe.global_position,9.0*float(foe.spec().harm))
	player.call("_hud_toast","THROWN OFF · press HOLD ON when it stirs",3.0)

func leap_clear() -> void:
	if active: _release(titan.visual.torso.global_basis.x.normalized()*5.0*(1.0 if at.x>=0.0 else -1.0)+Vector3.UP*4.5 if is_instance_valid(titan) else Vector3.UP*3.0)

func _release(push: Vector3) -> void:
	active = false;held = false;speed = 0.0;_pending = Callable();_pending_left = 0.0;_hop = 0.0
	player.velocity = push
	player.get_node("TreeClimber").leaping = true      # keeps the speed of the leap; a leap is not a fall
	player.get_node("TreeClimber")._grace = 2.5
	if _view==0: player.cam_mode = 0;player.call("_apply_camera_mode")
	_view = -1
