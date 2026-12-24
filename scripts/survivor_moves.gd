extends Node
## Plain human things: sitting down, carrying a log on the shoulder, digging
## with bare hands, and the "smart move" that puts the right tool in the hand.
const CONTACT := preload("res://scripts/contact_audio.gd")
const LOG_AT := Vector3(.29,.44,.02)
var player: CharacterBody3D
var sitting := false
var seat := 0.0                      # 0 standing, 1 seated
var held: StaticBody3D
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

func toggle_sit() -> void:
	if sitting: sitting = false
	elif can_sit(): sitting = true
	else: return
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
	piece.settle(player.global_position-player.global_basis.z*(1.0+piece.radius),player.global_basis.x)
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
		if moving or Input.is_action_just_pressed("jump") or not can_sit(): sitting = false
	var before := seat
	seat = move_toward(seat,1.0 if sitting else 0.0,delta*2.4)
	if seat!=before: player.get_node("CamPivot").set_meta("seat_offset",Vector3(0,-.62*smoothstep(0,1,seat),0))
	if not carrying(): held = null;return
	if player.is_swimming or Stats.health<=0.0 or is_instance_valid(player.boat_vehicle): put_down();return
	# It rides the shoulder and gives a little with every step.
	_step += delta*Vector2(player.velocity.x,player.velocity.z).length()*2.4
	var give := sin(_step)*.012
	held.global_transform = Transform3D(player.global_basis.orthonormalized()*Basis(Vector3.RIGHT,.06+give),player.to_global(LOG_AT+Vector3(0,held.radius*.4+give,held.length*.12)))
