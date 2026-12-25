extends Node
## Smooths the player camera between physics ticks.
## The body moves at 30 or 60 physics ticks a second, but phones rarely draw
## frames exactly on those ticks. When a frame comes early or late the camera
## used to jump by a whole tick of movement, which reads as stutter while
## walking, swimming or riding the raft. This node remembers where the body was
## on the last two ticks and, every drawn frame, slides the camera pivot back
## to the in-between point for that moment. Look rotation is left untouched so
## aiming stays instant. Big jumps (respawn, boarding, fast travel) snap.
## The visible body slides by the same amount. With only the camera smoothed the
## body jumped back and forth in front of it by a whole tick of travel: 1.5 m
## at full flying speed.

const SNAP_DISTANCE := 2.5

var player: CharacterBody3D
var pivot: Node3D
var _base_offset := Vector3.ZERO
var _prev := Vector3.ZERO
var _curr := Vector3.ZERO
var _ready_ticks := 0
var _body: Node3D
var _shown := Vector3.ZERO           # the slide now applied to the body


func setup(owner_player: CharacterBody3D, cam_pivot: Node3D) -> void:
	player = owner_player
	pivot = cam_pivot
	_body = player.get_node_or_null("Body") as Node3D
	_base_offset = pivot.position
	_prev = player.global_position
	_curr = _prev
	# Run after the player's own physics step so the recorded spot is final.
	process_physics_priority = 1000
	process_priority = 1000


func _physics_process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_prev = _curr
	_curr = player.global_position
	if _prev.distance_to(_curr) > SNAP_DISTANCE:
		_prev = _curr
	_ready_ticks = mini(_ready_ticks + 1, 2)


func _process(_delta: float) -> void:
	if pivot == null or not is_instance_valid(pivot) or player == null:
		return
	# A seated survivor (rowboat) looks from lower down.
	var rest: Vector3 = _base_offset + pivot.get_meta("seat_offset", Vector3.ZERO)
	if _ready_ticks < 2 or not player.is_inside_tree():
		pivot.position = rest
		_slide_body(Vector3.ZERO)
		return
	# A teleport inside the current tick is not recorded yet: never trail it.
	if player.global_position.distance_to(_curr) > SNAP_DISTANCE:
		_prev = player.global_position
		_curr = _prev
		pivot.position = rest
		_slide_body(Vector3.ZERO)
		return
	var fraction := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var shown := _prev.lerp(_curr, fraction)
	var lag := shown - player.global_position
	# What carries the survivor (raft, titan) is drawn where the tick put it:
	# only their own movement is smoothed, or the deck would shake underfoot.
	if player.is_on_floor():
		lag += player.get_platform_velocity() * (1.0 - fraction) / Engine.physics_ticks_per_second
	var slide := player.global_basis.inverse() * lag
	pivot.position = rest + slide
	_slide_body(slide if not is_instance_valid(player.boat_vehicle) else Vector3.ZERO)


## Added on top of whatever else places the body (sitting, boarding).
func _slide_body(slide: Vector3) -> void:
	if _body == null: return
	_body.position += slide - _shown
	_shown = slide
