extends Node
## Plain human things: sitting down, carrying a log on the shoulder, digging
## with bare hands, and the "smart move" that puts the right tool in the hand.
const CONTACT := preload("res://scripts/contact_audio.gd")
const LOG_AT := Vector3(.29,.44,.02)
var player: CharacterBody3D
var sitting := false
var seat := 0.0                      # 0 standing, 1 seated
var held: StaticBody3D
var rest: StaticBody3D               # the log being sat on; null is bare ground, cross-legged
var rest_height := 0.0               # its top above the soles
var _rest_at := Vector3.ZERO
var _rest_yaw := 0.0
var _rest_out := Vector3.ZERO
var _step := 0.0

func _ready() -> void:
	name = "SurvivorMoves"
	player = get_parent() as CharacterBody3D
	if not InputMap.has_action("sit"):
		InputMap.add_action("sit")
		var key := InputEventKey.new();key.physical_keycode = KEY_Z;InputMap.action_add_event("sit",key)

func can_sit() -> bool:
	return player.is_on_floor() and not player.is_swimming and not carrying() and not player.build_mode and not is_instance_valid(player.boat_vehicle) \
		and not player.get_node("ExoSuit").flying and not player.get_node("Dodge").rolling() and Stats.health>0.0 and not player.get_node("TreeClimber").active \
		and not is_instance_valid(player.get_node("HuntingCargo").held)

const FEET := .9
## A log beside the survivor that a person can really sit on: thick enough, long
## enough for the hips, lying level, at stool height, with ground for the feet.
func seat_near() -> StaticBody3D:
	if not can_sit(): return null
	var best: StaticBody3D = null
	var least := 1.25
	for piece in get_tree().get_nodes_in_group("tree_log"):
		if not is_instance_valid(piece) or piece.carried or piece.radius<.13 or piece.length<.7: continue
		if absf(piece.global_basis.z.y)>.26 or not _spot_on(piece): continue
		var away := Vector2(player.global_position.x-_rest_at.x,player.global_position.z-_rest_at.z).length()
		if away<least: least = away;best = piece
	if best!=null: _spot_on(best)
	return best

## Works out where the soles go for this log: in front of it, facing away on the
## side the survivor already looks toward.
func _spot_on(piece: StaticBody3D) -> bool:
	var along := piece.global_basis.z.normalized()
	var reach: float = maxf(piece.length*.5-.3,0.0)
	var on: Vector3 = piece.global_position+along*clampf((player.global_position-piece.global_position).dot(along),-reach,reach)
	var out := Vector3(-along.z,0,along.x).normalized()
	if out.dot(-player.global_basis.z)<0.0: out = -out
	return _side_ok(piece,on,out) or _side_ok(piece,on,-out)

func _side_ok(piece: StaticBody3D, on: Vector3, out: Vector3) -> bool:
	_rest_at = on+out*(piece.radius+.06)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(_rest_at+out*.3+Vector3.UP*.5,_rest_at+out*.3+Vector3.DOWN*.9,1,[player.get_rid(),piece.get_rid()]))
	if hit.is_empty(): return false
	var top: float = on.y+piece.radius-hit.position.y
	if top<.20 or top>.62: return false
	_rest_out = out;rest_height = top;_rest_at.y = hit.position.y+FEET;_rest_yaw = atan2(-out.x,-out.z)
	return true

## `on_ground` is the wheel's SIT DOWN: no log needed.
func toggle_sit(on_ground: bool = false) -> void:
	if sitting: sitting = false
	elif not can_sit(): return
	else:
		rest = null if on_ground else seat_near()
		if rest!=null:
			_spot_on(rest)
			# The legs touch the log; the body must not be pushed off it.
			player.add_collision_exception_with(rest)
		sitting = true
	player.call("play_world_sfx",CONTACT.pick_action("cloth"),-14.0)

func carrying() -> bool: return is_instance_valid(held)

func lift(what: StaticBody3D) -> bool:
	if carrying() or player.is_swimming or is_instance_valid(player.get_node("HuntingCargo").held): return false
	sitting = false
	held = what;held.carried = true;held.collision_layer = 0
	player.call("play_action","lift_carcass",1.0,held.global_position)
	player.call("play_world_sfx",CONTACT.pick("wood"),-10.0,held.global_position)
	player.call("_apply_camera_mode")
	return true

func put_down() -> void:
	if not carrying(): return
	var piece := held;held = null
	piece.carried = false;piece.collision_layer = 3
	var along := player.global_basis.x;var spot: Vector3 = player.global_position-player.global_basis.z*(1.0+float(piece.radius))
	var way: Transform3D = piece.global_transform
	piece.settle(spot,along)
	# It is seen going down: from high up it falls, else the arms lower it.
	var lies: Transform3D = piece.global_transform
	if way.origin.y-lies.origin.y>2.2 or lies.origin.y<-3.0:
		piece.global_transform = way
		preload("res://scripts/falling_body.gd").drop(piece,player.velocity*.7,func(_support: Node3D,_floats: bool) -> void: piece.settle(piece.global_position,along))
	else:
		piece.global_transform = way
		piece.create_tween().tween_property(piece,"global_transform",lies,.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	player.call("play_action","place_carcass",.8,piece.global_position)
	player.call("play_world_sfx",CONTACT.pick_action("body_impact"),-6.0,piece.global_position)
	player.call("_apply_camera_mode")

## The hand on the log, for the arms (held_arm_pose.gd).
func hand(side: int) -> Vector3:
	return player.to_global(LOG_AT+(Vector3(.10,-.10,-.34) if side>0 else Vector3(-.10,-.06,-.52)))

## Puts the tool this job needs in the hand if it is in the bag.
func take_tool(item: String) -> bool:
	if player.active_item==item: return true
	if not Inventory.has(item,1): return false
	player.get_node("SurvivalServices").call("equip_owned",item)
	return player.active_item==item

## One scoop of earth: the same hole gets wider and deeper each time. A hole the
## survivor dug is theirs and never fills itself in.
func dig(at: Vector3, normal: Vector3, how_much: float = .16) -> Dictionary:
	var director := player.get_node_or_null("RobotDirector")
	if director==null or not is_instance_valid(director.effects) or director.effects.surfaces==null: return {}
	return director.effects.surfaces.scoop(at,normal,how_much)

func _process(delta: float) -> void:
	if is_instance_valid(player.get("_ghost_lamp")) and player._ghost_lamp.visible and not player.build_mode: player._ghost_lamp.hide()
	if Input.is_action_just_pressed("sit") and not get_tree().paused: toggle_sit()
	if sitting:
		var moving := Input.get_vector("move_left","move_right","move_forward","move_back").length()>.2
		if moving or Input.is_action_just_pressed("jump") or not can_sit() or (rest!=null and (not is_instance_valid(rest) or rest.carried)): sitting = false
	if sitting and rest!=null and seat<1.0:
		# A step to the log and a turn, while the body goes down.
		_spot_on(rest)
		player.global_position = player.global_position.lerp(Vector3(_rest_at.x,maxf(player.global_position.y,_rest_at.y),_rest_at.z),1.0-exp(-delta*9.0))
		player.rotation.y = lerp_angle(player.rotation.y,_rest_yaw,1.0-exp(-delta*8.0))
	elif rest!=null and not sitting and is_instance_valid(rest):
		# Getting up leads a step clear of the log.
		var clear_of: Vector3 = _rest_at+_rest_out*.42
		if Vector2(player.velocity.x,player.velocity.z).length()<.3: player.global_position = player.global_position.lerp(Vector3(clear_of.x,player.global_position.y,clear_of.z),1.0-exp(-delta*7.0))
	var before := seat
	seat = move_toward(seat,1.0 if sitting else 0.0,delta*2.4)
	if seat!=before: player.get_node("CamPivot").set_meta("seat_offset",Vector3(0,(-.62 if rest==null else -.62+rest_height)*smoothstep(0,1,seat),0))
	if seat<=0.0 and not sitting:
		if is_instance_valid(rest): player.remove_collision_exception_with(rest)
		rest = null
	if not carrying(): held = null;return
	if player.is_swimming or Stats.health<=0.0 or is_instance_valid(player.boat_vehicle): put_down();return
	# It rides the shoulder and gives a little with every step.
	_step += delta*Vector2(player.velocity.x,player.velocity.z).length()*2.4
	var give := sin(_step)*.012
	held.global_transform = Transform3D(player.global_basis.orthonormalized()*Basis(Vector3.RIGHT,.06+give),player.to_global(LOG_AT+Vector3(0,held.radius*.4+give,held.length*.12)))
