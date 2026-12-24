extends Node
## DODGE (Left Alt). On the ground the survivor rolls the way the stick points,
## or straight back when standing still; for most of the roll nothing can hit
## them. In the air with the suit flying it is a short sideways burst.
const CONTACT := preload("res://scripts/contact_audio.gd")
const TIME := .62
const STAMINA := 9.0
var player: CharacterBody3D
var clock := 9.0
var wait := 0.0
var way := Vector3.FORWARD
var flying := false
var rolls := 0
var evaded := 0

func _ready() -> void:
	player = get_parent() as CharacterBody3D

func rolling() -> bool: return clock<TIME
func safe() -> bool: return clock>.03 and clock<TIME*.78
func progress() -> float: return clampf(clock/TIME,0,1)

func ready_now() -> bool:
	if wait>0.0 or rolling() or player.is_swimming or bool(player.get_node("Firearms").call("blocked")): return false
	if player.get_node("TreeClimber").active or player.get_node("TitanRider").active: return false
	return player.is_on_floor() or player.get_node("ExoSuit").flying

func start() -> bool:
	if not ready_now(): return false
	var progress_node := player.get_node("SurvivalProgression")
	if float(progress_node.stamina)<STAMINA:
		player.call("_hud_toast","TOO TIRED TO DODGE",1.2)
		return false
	progress_node.stamina = maxf(0.0,float(progress_node.stamina)-STAMINA)
	var stick := Input.get_vector("move_left","move_right","move_back","move_forward")
	way = player.call("_get_movement_direction",stick)
	if way.length_squared()<.05: way = player.global_basis.z
	way.y = 0.0
	way = way.normalized()
	flying = player.get_node("ExoSuit").flying
	clock = 0.0
	wait = TIME+.18
	rolls += 1
	player.call("play_world_sfx",CONTACT.pick("cloth"),-3.0)
	if flying: player.call("play_world_sfx",CONTACT.pick("blast"),-15.0)
	return true

## Speed along the roll: quick away, easing out as the feet come under again.
func speed() -> float:
	var t := progress()
	if not flying and _edge(): return 0.0
	return (17.0 if flying else 8.4)*(1.0-smoothstep(.45,1.0,t)*.72)

## A roll never carries the survivor off the raft or a roof.
func _edge() -> bool:
	if not player.is_on_floor(): return false
	var ahead := player.global_position+way*.75
	var ray := PhysicsRayQueryParameters3D.create(ahead,ahead+Vector3.DOWN*2.6,1,[player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func evade() -> void:
	evaded += 1
	var director := player.get_node_or_null("RobotDirector")
	if director!=null and evaded>0 and is_equal_approx(Engine.time_scale,1.0): director.slow(.45,.22)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_ALT: start()

func _physics_process(delta: float) -> void:
	wait = maxf(0.0,wait-delta)
	if clock<TIME: clock += delta
