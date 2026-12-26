extends Node3D
class_name RopeSystem

const ROPE_VISUAL := preload("res://scripts/rope_launcher_visual.gd")
const CONTACT_AUDIO := preload("res://scripts/contact_audio.gd")
const FLOATING := preload("res://scripts/floating_things.gd")
const MARKER := preload("res://scripts/rope_marker.gd")
## Aim assist: how far off the crosshair a floating item may be and still be
## taken, on top of the item's own apparent size. Touch screens get more.
const ASSIST_DESKTOP := 3.5
const ASSIST_TOUCH := 5.0

## Ocean-survival hook + rope system.
## Works from the raft, a boat or any dry ground. The floating item nearest the
## crosshair is marked, and the hook is thrown to where it will be.
## Q = charge & throw hook toward the crosshair. Right-click (rope_cancel) = recall.
## Fully automatic after the throw:
##   - hook lands ON the water (never sails over it) and keeps checking for debris;
##   - the metal head must touch a piece to catch it;
##   - with a catch  -> hook pauses ~0.4 s, then reels itself back to the hand;
##   - nothing caught -> hook waits ~0.8 s for drift-ins, then RETURNS BY ITSELF fast;
##   - recall anytime: pulls the hook and its catch back; build/edit releases it.

# ============================================================
# STATE MACHINE
# ============================================================
enum State { IDLE, THROWING, EXTENDED, HOOKED, REELING, RETURNING }

var _state: int = State.IDLE

# ============================================================
# EXPORTS
# ============================================================
@export var max_hook_distance: float = 60.0
@export var quick_cast_distance: float = 20.0
@export var charge_speed: float = 50.0
@export var throw_speed: float = 42.0
@export var hook_gravity: float = 9.81
@export var reel_speed: float = 6.0
@export var return_speed: float = 45.0
@export var debris_hook_radius: float = 0.45
@export var collection_radius: float = 1.5
## How long the hook rests when nothing is hooked before auto-returning.
@export var empty_wait_time: float = 0.8
## How long the head settles at its contact before auto-reeling it in.
@export var hook_pause_time: float = 0.25

# ============================================================
# NODES
# ============================================================
var player: Node3D = null
var camera: Camera3D = null

var _hook: Node3D = null
var _hook_origin: Node3D = null
var _rope_mesh: MeshInstance3D = null
var _rope_material: ShaderMaterial = null
var _rope_geometry: ImmediateMesh = null
var _aim_ray: RayCast3D = null
var _charge_bar: ColorRect = null
var _charge_label: Label = null

# ============================================================
# STATE — all world-space, immutable after throw
# ============================================================
var _throw_direction: Vector3 = Vector3.FORWARD
var _throw_start: Vector3 = Vector3.ZERO
var _throw_dist: float = 0.0
var _throw_end := Vector3.ZERO
var _flight_duration := 0.5
var _launch_velocity := Vector3.ZERO
var _launch_kick := 0.0
var _hook_world_pos: Vector3 = Vector3.ZERO
var _hook_travelled: float = 0.0
var _state_timer: float = 0.0

## Every piece captured by the current throw (one hook can scoop several).
var _hooked_debris: Array[Node3D] = []
var _collected: bool = false
var _is_charging: bool = false
var _charge_distance: float = 0.0
var _catch_offset := Vector3.ZERO
var _seen_catches: Dictionary = {}
var _return_requested := false
var _contact_audio: Array[AudioStreamPlayer3D]=[]
var _contact_audio_index:=0
## The marked item while aiming, and the one the flying hook is steering onto.
var aim_target: Node3D
var _flight_target: Node3D
var _aim_hit := false
var _assist_clock := 0.0
var _marker: Control


# ============================================================
# INIT
# ============================================================
func _ready() -> void:
	_ensure_actions()
	_create_hook_origin()
	_create_hook()
	_create_rope_mesh()
	_create_charge_bar()
	_create_aim_ray()
	_marker = MARKER.new()
	_marker.rope = self
	add_child(_marker)
	for index in 3:
		var audio:=AudioStreamPlayer3D.new();audio.name="RopeContactAudio%d"%index
		audio.top_level=true;audio.unit_size=3.0;audio.max_distance=45.0;audio.volume_db=-12
		add_child(audio);_contact_audio.append(audio)

func _play_rope_sound(stream: AudioStream, at: Vector3, level_db: float=-12.0) -> void:
	if stream==null or _contact_audio.is_empty():return
	var audio:=_contact_audio[_contact_audio_index]
	_contact_audio_index=(_contact_audio_index+1)%_contact_audio.size()
	audio.global_position=at;audio.stream=stream;audio.volume_db=level_db;audio.play()


func _ensure_actions() -> void:
	if not InputMap.has_action("rope_throw"):
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_Q
		InputMap.add_action("rope_throw")
		InputMap.action_add_event("rope_throw", ev)
	if not InputMap.has_action("rope_pull"):
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_F
		InputMap.add_action("rope_pull")
		InputMap.action_add_event("rope_pull", ev)
	if not InputMap.has_action("rope_cancel"):
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_RIGHT
		InputMap.add_action("rope_cancel")
		InputMap.action_add_event("rope_cancel", ev)


func _create_hook_origin() -> void:
	_hook_origin = Node3D.new()
	_hook_origin.name = "HookOrigin"
	add_child(_hook_origin)


func _create_hook() -> void:
	_hook = ROPE_VISUAL.create_hook()
	_hook.visible = false
	_hook.top_level = true
	add_child(_hook)

func _create_rope_mesh() -> void:
	_rope_mesh = MeshInstance3D.new()
	_rope_mesh.name = "RopeMesh"
	_rope_geometry = ImmediateMesh.new()
	_rope_mesh.mesh = _rope_geometry
	_rope_material = ShaderMaterial.new()
	_rope_material.shader = preload("res://shaders/rope_fiber.gdshader")
	_rope_mesh.material_override = _rope_material
	_rope_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rope_mesh.visible = false
	_rope_mesh.top_level = true
	add_child(_rope_mesh)

func _create_charge_bar() -> void:
	_charge_bar = ColorRect.new()
	_charge_bar.color = Color(0.9, 0.8, 0.2, 0.75)
	_charge_bar.visible = false
	_charge_bar.size = Vector2(0, 6)
	_charge_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_charge_label = Label.new()
	_charge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_charge_label.add_theme_font_size_override("font_size", 17)
	_charge_label.position = Vector2(-55, -27)
	_charge_label.size = Vector2(310, 24)
	_charge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_charge_bar.add_child(_charge_label)
	add_child(_charge_bar)


func _create_aim_ray() -> void:
	_aim_ray = RayCast3D.new()
	_aim_ray.target_position = Vector3(0, 0, -max_hook_distance)
	_aim_ray.collision_mask = 3
	add_child(_aim_ray)


# ============================================================
# HELPERS
# ============================================================
## Aim point: whatever the crosshair ray meets first, a solid thing or the sea
## surface. _aim_hit is false when it points at the open sky.
func _get_aim_point() -> Vector3:
	_aim_hit = false
	if camera == null:
		return _hook_origin.global_position + Vector3(0, 0, -10)
	var ray := _sight_ray()
	var origin: Vector3 = ray.from
	var dir: Vector3 = ray.direction
	_aim_ray.clear_exceptions()
	if player != null:
		_aim_ray.add_exception(player)
		if is_instance_valid(player.get("boat_vehicle")):
			_aim_ray.add_exception(player.get("boat_vehicle"))
	_aim_ray.global_position = origin
	_aim_ray.global_basis = Basis.looking_at(dir, Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP)
	_aim_ray.target_position = Vector3(0, 0, -max_hook_distance)
	_aim_ray.force_raycast_update()
	var best := max_hook_distance
	var point := origin + dir * max_hook_distance
	if _aim_ray.is_colliding():
		point = _aim_ray.get_collision_point()
		best = origin.distance_to(point)
		_aim_hit = true
	# The seabed lies under the sea, so the surface has to win when it is nearer.
	if dir.y < -0.001:
		# The first wave face the ray meets: walk in small steps, then narrow it.
		var t := INF
		var walked := 0.0
		while walked < best:
			var next := minf(walked + 0.6 + walked * 0.03, best)
			if origin.y + dir.y * next <= _get_ocean_y(origin + dir * next) + 0.15:
				for step in 9:
					var middle := (walked + next) * 0.5
					if origin.y + dir.y * middle <= _get_ocean_y(origin + dir * middle) + 0.15: next = middle
					else: walked = middle
				t = next
				break
			walked = next
		if t > 0.5 and t < best:
			point = origin + dir * t
			_aim_hit = true
	return point

## The ray through the reticle.
func _sight_ray() -> Dictionary:
	var screen := camera.get_viewport().get_visible_rect().size * 0.5
	var reticle := player.get_node_or_null("CanvasLayer/Crosshair") if player != null else null
	if reticle != null:
		screen.y += float(reticle.get("aim_vertical_offset"))
	return {"from": camera.project_ray_origin(screen), "direction": camera.project_ray_normal(screen)}

# ============================================================
# AIM ASSIST
# ============================================================
func _target_point(debris: Node3D) -> Vector3:
	var shape := FLOATING.shape_of(debris)
	return shape.global_position if shape != null else debris.global_position

func _catchable(debris: Node) -> bool:
	return is_instance_valid(debris) and FLOATING.loose(debris)

## The floating item nearest the crosshair, if one is inside the tolerance.
func find_target() -> Node3D:
	if camera == null or player == null:
		return null
	var ray := _sight_ray()
	var from: Vector3 = ray.from
	var dir: Vector3 = ray.direction
	var touch := player.has_method("_mobile_ui_active") and bool(player.call("_mobile_ui_active"))
	var tolerance := deg_to_rad(ASSIST_TOUCH if touch else ASSIST_DESKTOP)
	var hand := _hand_pos()
	var best: Node3D
	var best_score := 1.0
	for node in FLOATING.all(get_tree()):
		var at := _target_point(node)
		var to := at - from
		var distance := to.length()
		if distance < 1.0 or hand.distance_to(at) > max_hook_distance - 0.5:
			continue
		var score := dir.angle_to(to) / (tolerance + atan(0.35 / distance))
		# The marked item keeps the mark unless another is clearly closer.
		if node == aim_target:
			score *= 0.75
		if score < best_score and FLOATING.afloat(node) and _line_clear(from, at):
			best = node
			best_score = score
	return best

func _solid_exclusions() -> Array[RID]:
	var excluded: Array[RID] = []
	if player is CollisionObject3D:
		excluded.append((player as CollisionObject3D).get_rid())
	if player != null and is_instance_valid(player.get("boat_vehicle")):
		excluded.append((player.get("boat_vehicle") as CollisionObject3D).get_rid())
	return excluded

## Nothing solid between two points (the last half metre does not count).
func _line_clear(from: Vector3, to: Vector3) -> bool:
	if from.distance_to(to) <= 0.5:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, to.move_toward(from, 0.5), 1, _solid_exclusions())
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

## Where a drifting item will be in `seconds`, riding the waves.
func _lead(debris: Node3D, seconds: float) -> Vector3:
	var now := _target_point(debris)
	var drift := (debris as RigidBody3D).linear_velocity if debris is RigidBody3D else Vector3.ZERO
	drift.y = 0.0
	var later := now + drift * seconds
	later.y += _get_ocean_y(later) - _get_ocean_y(now)
	return later

## Arc from the current throw settings clears the deck edge and walls.
func _arc_clear() -> bool:
	var excluded := _solid_exclusions()
	var space := get_world_3d().direct_space_state
	var previous := _throw_start
	for step in range(1, 9):
		var next := _flight_position(_throw_dist * step / 8.0)
		var query := PhysicsRayQueryParameters3D.create(previous, next, 1, excluded)
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and (hit.position as Vector3).distance_to(_throw_end) > 0.6:
			return false
		previous = next
	return true

func _set_arc(duration: float) -> void:
	_flight_duration = duration
	_launch_velocity = (_throw_end - _throw_start) / duration + Vector3.UP * (0.5 * hook_gravity * duration)


func _hand_pos() -> Vector3:
	return _hook_origin.global_position


func _get_ocean_y(pos: Vector3) -> float:
	if player == null:
		return 0.0
	var oc = player.get("ocean")
	if oc != null:
		return float(oc.get_height(pos))
	return 0.0


func _is_build_active() -> bool:
	if player == null:
		return false
	var bm = player.get("build_mode")
	return bm != null and bool(bm)


func _is_editing_active() -> bool:
	if player == null:
		return false
	return player.get("_editing") != null


func can_cast_from_raft() -> bool:
	if not is_instance_valid(player) or player.get("is_swimming") == true or is_instance_valid(player.get("boat_vehicle")):
		return false
	var raft := get_tree().get_first_node_in_group("raft") as Node3D
	if raft == null:
		return false
	# Check actual support, including constructed upper decks. Proximity to the
	# raft also includes swimmers beside it and island ground, so is insufficient.
	var query := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 0.1,
		player.global_position + Vector3.DOWN * 1.4, 1, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	var support := hit.get("collider") as Node
	return support != null and (support == raft or raft.is_ancestor_of(support))


## Casting needs the feet on something: raft, island, or a seat in a boat.
func can_cast() -> bool:
	if not is_instance_valid(player) or player.get("is_swimming") == true:
		return false
	var boat: Variant = player.get("boat_vehicle")
	if is_instance_valid(boat):
		var kind: Variant = boat.get("transition_kind")
		return kind == null or str(kind).is_empty()
	var query := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 0.1,
		player.global_position + Vector3.DOWN * 1.4, 1, [player.get_rid()])
	return not player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# ============================================================
# PHYSICS — main update
# ============================================================
func _physics_process(delta: float) -> void:
	_launch_kick = move_toward(_launch_kick, 0.0, delta * 6.0)
	if player == null or camera == null:
		return

	# Block during build/edit
	var cargo:=player.get_node_or_null("HuntingCargo")
	var salvage:=player.get_node_or_null("OceanSalvage")
	var cargo_owns_hands: bool=(cargo!=null and (is_instance_valid(cargo.held) or cargo.busy())) or (salvage!=null and salvage.busy())
	_update_assist(delta)
	if _is_build_active() or _is_editing_active() or not can_cast() or cargo_owns_hands:
		if _state != State.IDLE or _is_charging:
			_force_cancel()
		return

	# Update hook origin (follows the player's hand)
	_update_hook_origin()
	# Keep a restrained two-hand reeling pose while the loaded spool is running.
	if _state == State.REELING and player.has_node("SurvivalAction"):
		var action:=player.get_node("SurvivalAction")
		if str(action.get("kind")) != "reel":player.call("play_action","reel",0.8)

	# State machine
	match _state:
		State.IDLE:
			_handle_idle(delta)
		State.THROWING:
			_handle_throwing(delta)
		State.EXTENDED:
			_handle_extended(delta)
		State.HOOKED:
			_handle_hooked(delta)
		State.REELING:
			_handle_reeling(delta)
		State.RETURNING:
			_handle_returning(delta)

	# Update visuals
	_update_hook_visual()
	_update_rope_visual()
	_update_charge_bar_ui()


## Look for an item to mark ten times a second while the gun is ready.
func _update_assist(delta: float) -> void:
	_assist_clock -= delta
	var usable: bool = _state == State.IDLE and player.get("rope_gun_selected") == true and not _is_build_active() \
		and not _is_editing_active() and can_cast()
	if usable:
		var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
		usable = not GameSettings.is_open and (hud == null or not bool(hud.call("gameplay_input_blocked")))
	if not usable:
		aim_target = null
		return
	if _assist_clock > 0.0:
		return
	_assist_clock = 0.1
	_update_hook_origin()
	aim_target = find_target()


# ============================================================
# HOOK ORIGIN — anchored at the hand, BELOW and to the RIGHT of the
# camera so the rope visibly comes from the player's hand, not the head.
# ============================================================
func _update_hook_origin() -> void:
	if player == null or camera == null:
		return
	if player.has_method("get_rope_launch_origin"):
		_hook_origin.global_position = player.call("get_rope_launch_origin")
	else:
		_hook_origin.global_position = camera.global_transform * Vector3(0.18, -0.22, -0.95)


func get_launcher_kick() -> float:
	return _launch_kick

# ============================================================
# STATE: IDLE
# ============================================================
func _handle_idle(delta: float) -> void:
	if not can_cast():
		_cancel_charge()
		return
	if _take_return_request():
		_cancel_charge()
		return
	if Input.is_action_just_pressed("rope_throw"):
		if player != null and player.has_method("equip_rope_gun") and not bool(player.call("equip_rope_gun")):
			return
		_update_hook_origin()
		_is_charging = true
		_charge_distance = minf(quick_cast_distance, max_hook_distance)
	elif _is_charging and Input.is_action_pressed("rope_throw"):
		_charge_distance = minf(_charge_distance + charge_speed * delta, max_hook_distance)
	elif _is_charging and Input.is_action_just_released("rope_throw"):
		_throw_hook()


func _cancel_charge() -> void:
	_is_charging = false
	_charge_bar.visible = false


# ============================================================
# STATE: THROWING — hook flies along the locked direction, sampled in
# small sub-steps so debris between physics frames can never be skipped.
# ============================================================
func _handle_throwing(delta: float) -> void:
	if _take_return_request():
		_request_return()
		return
	var speed := _throw_dist / maxf(_flight_duration, 0.01)
	var remaining := speed * delta
	while remaining > 0.001 and _state == State.THROWING:
		var step := minf(remaining, 0.5)
		remaining -= step
		var previous := _hook_world_pos
		_hook_travelled = minf(_hook_travelled + step, _throw_dist)
		_steer_to_target()
		_hook_world_pos = _flight_position(_hook_travelled)
		# Sweep every short ballistic segment, preventing walls/terrain tunnelling.
		var ray := PhysicsRayQueryParameters3D.create(previous, _hook_world_pos, 1, _solid_exclusions())
		var solid := get_world_3d().direct_space_state.intersect_ray(ray)
		if not solid.is_empty():
			_hook_world_pos = solid.position + solid.normal * 0.035
		_check_debris(previous)
		if not _hooked_debris.is_empty():
			_enter_hooked()
			return
		if not solid.is_empty():
			_start_return()
			return
		var water_y := _get_ocean_y(_hook_world_pos) + 0.15
		# Descending crossing uses the moving surface, rather than the launch-time
		# wave. A hook steering onto an item does not stop short on a wave crest.
		var sink := (0.45 if _hook_travelled > _throw_dist * 0.92 else 4.0) if is_instance_valid(_flight_target) else 0.0
		if (_hook_world_pos.y <= water_y - sink and _hook_world_pos.y < previous.y) or _hook_travelled >= _throw_dist:
			_hook_world_pos.y = maxf(_hook_world_pos.y, water_y) if _hook_travelled >= _throw_dist else water_y
			_finish_flight()
			return


## Small corrections in flight, so the hook comes down on the drifting item.
func _steer_to_target() -> void:
	if not is_instance_valid(_flight_target) or not _catchable(_flight_target):
		return
	var left := (1.0 - _hook_travelled / maxf(_throw_dist, 0.001)) * _flight_duration
	_throw_end = _lead(_flight_target, left)
	_set_arc(_flight_duration)


func _flight_position(distance_along: float) -> Vector3:
	var progress := clampf(distance_along / maxf(_throw_dist, 0.001), 0.0, 1.0)
	var elapsed := progress * _flight_duration
	return _throw_start + _launch_velocity * elapsed - Vector3.UP * (0.5 * hook_gravity * elapsed * elapsed)

func _finish_flight() -> void:
	_flight_target = null
	_check_debris()
	if _hooked_debris.is_empty():
		_play_rope_sound(CONTACT_AUDIO.pick_action("water"),_hook_world_pos,-16.0)
		_state = State.EXTENDED
	else:
		_enter_hooked()
	_state_timer = 0.0


# ============================================================
# STATE: EXTENDED — hook rests on the water, still hunting: any debris that
# drifts into range is hooked; otherwise it auto-returns after a short wait.
# ============================================================
func _handle_extended(delta: float) -> void:
	if _take_return_request():
		_request_return()
		return
	# Keep the hook riding the wave surface so its reach stays constant
	# (only when it actually landed on/near the water).
	var wy := _get_ocean_y(_hook_world_pos) + 0.2
	if _hook_world_pos.y - wy < 3.0:
		_hook_world_pos.y = lerpf(_hook_world_pos.y, wy, clampf(delta * 4.0, 0.0, 1.0))
	_state_timer += delta
	_check_debris()
	if not _hooked_debris.is_empty():
		_enter_hooked()
		return
	if Input.is_action_just_pressed("rope_throw") or Input.is_action_just_pressed("rope_pull"):
		# Manual reel before the auto-wait expires.
		_state = State.REELING
		_state_timer = 0.0
		return
	if _state_timer >= empty_wait_time:
		# Nothing caught — come back on our own, fast.
		_start_return()


# ============================================================
# STATE: HOOKED — preserve the contact, then tension and reel the line.
# ============================================================
func _handle_hooked(delta: float) -> void:
	_state_timer += delta
	_place_captured_chain(delta)
	if _take_return_request():
		_request_return()
		return
	if Input.is_action_just_pressed("rope_throw") or Input.is_action_just_pressed("rope_pull"):
		_play_rope_sound(CONTACT_AUDIO.pick("rope_reel"),_hand_pos(),-15.0)
		_state = State.REELING
		_state_timer = 0.0
		return
	# Settle at the actual contact, then tension the line; no forward scooping.
	if _state_timer >= hook_pause_time:
		_play_rope_sound(CONTACT_AUDIO.pick("rope_reel"),_hand_pos(),-15.0)
		_state = State.REELING
		_state_timer = 0.0


# ============================================================
# STATE: REELING — hook + captured pieces move toward the hand.
# Empty rope reels at the fast return speed; a loaded rope drags slowly.
# ============================================================
func _handle_reeling(delta: float) -> void:
	if _take_return_request():
		_request_return()
	var hand := _hand_pos()
	var to_hand := hand - _hook_world_pos
	var dist := to_hand.length()

	# Tow on the water, then lift the attached head/catch at the raft edge.
	var target := hand
	var horizontal := Vector2(to_hand.x,to_hand.z).length()
	if not _hooked_debris.is_empty() and horizontal > 2.5:
		target.y = _get_ocean_y(_hook_world_pos) + 0.15
		# From a beach the line drags the catch up over the sand, not through it.
		var down := PhysicsRayQueryParameters3D.create(_hook_world_pos + Vector3.UP * 1.5, _hook_world_pos, 1, _solid_exclusions())
		var ground := get_world_3d().direct_space_state.intersect_ray(down)
		if not ground.is_empty():
			target.y = maxf(target.y, (ground.position as Vector3).y + 0.2)
	# The catch swings in behind the head, along the rope.
	_catch_offset = _catch_offset.move_toward(Vector3.ZERO, delta * 0.8)
	var speed := reel_speed if not _hooked_debris.is_empty() else return_speed
	_hook_world_pos = _hook_world_pos.move_toward(target, speed * delta)
	_hook_travelled = _throw_start.distance_to(_hook_world_pos)

	_place_captured_chain(delta)

	# Collect each trailed piece as it reaches the raft edge (the hook leads,
	# the catch trails behind it in the water — pieces come in one by one).
	var i := 0
	while i < _hooked_debris.size():
		var d: Node3D = _hooked_debris[i]
		if is_instance_valid(d) and hand.distance_to(d.global_position) <= collection_radius:
			_collect_one(d)
			_hooked_debris.remove_at(i)
		elif not is_instance_valid(d):
			_hooked_debris.remove_at(i)
		else:
			i += 1

	if _hooked_debris.is_empty():
		_start_return()
		return

	# A large item's contact can reach the muzzle before its centre does.
	if dist <= 0.25:
		for d in _hooked_debris:
			if is_instance_valid(d):
				d.global_position = d.global_position.move_toward(hand, reel_speed * delta)


# ============================================================
# STATE: RETURNING — hook flies back to the hand (always fast; anything
# hooked was already released by _start_return / collected).
# ============================================================
func _handle_returning(delta: float) -> void:
	_return_requested = false
	var hand := _hand_pos()
	var to_hand := hand - _hook_world_pos
	var dist := to_hand.length()

	if dist <= 0.5:
		_hook.visible = false
		_rope_mesh.visible = false
		_state = State.IDLE
		_state_timer = 0.0
		return

	var dir := to_hand.normalized()
	_hook_world_pos += dir * minf(return_speed * delta, dist)


# ============================================================
# THROW — capture direction ONCE
# ============================================================
func _throw_hook() -> void:
	_is_charging = false
	_charge_bar.visible = false
	if not can_cast():
		return
	_update_hook_origin()

	var hand := _hand_pos()
	var charge := clampf(_charge_distance, minf(quick_cast_distance, max_hook_distance), max_hook_distance)
	_flight_target = find_target()
	aim_target = null
	_throw_start = hand
	if _flight_target != null:
		var seconds := 0.0
		for step in 3:
			_throw_end = _lead(_flight_target, seconds)
			seconds = maxf(0.18, hand.distance_to(_throw_end) / maxf(throw_speed, 1.0))
	else:
		var aim_point := _get_aim_point()
		var to_aim := aim_point - hand
		_throw_direction = to_aim.normalized() if to_aim.length() > 0.001 else -camera.global_transform.basis.z
		if _aim_hit:
			# Exactly where the crosshair points.
			_throw_end = hand + _throw_direction * minf(to_aim.length(), max_hook_distance)
		else:
			# Open sky: the charge sets the range and the hook drops into the sea.
			_throw_end = hand + _throw_direction * charge
			_throw_end.y = _get_ocean_y(_throw_end) + 0.15
			_throw_end = hand + (_throw_end - hand).limit_length(max_hook_distance)
	_throw_dist = minf(hand.distance_to(_throw_end), max_hook_distance)
	_throw_direction = (_throw_end - hand).normalized()
	var flight := maxf(0.18, _throw_dist / maxf(throw_speed, 1.0))
	# Lob higher when the flat throw would strike the deck edge or a rail.
	for lob in [1.0, 1.7, 2.5]:
		_set_arc(flight * lob)
		if _arc_clear():
			break
	_launch_kick = 1.0
	if player.has_method("play_action"):player.call("play_action","hook",0.35)
	_hook_world_pos = hand
	_hook_travelled = 0.0
	_hooked_debris.clear()
	_seen_catches.clear()
	_collected = false
	_state_timer = 0.0

	_hook.visible = true
	_hook.global_position = hand
	_rope_mesh.visible = true
	_play_rope_sound(CONTACT_AUDIO.pick("rope_fire"),hand,-5.0)
	_state = State.THROWING


# ============================================================
# DEBRIS DETECTION — sweep the head against fitted salvage bounds.
# Keep the nearest real contact; a grappling head carries one piece.
# ============================================================
func _check_debris(previous: Vector3 = Vector3.INF) -> void:
	if not _hooked_debris.is_empty(): return
	var start := _hook_world_pos if previous == Vector3.INF else previous
	var nearest: Node3D
	var nearest_contact := Vector3.ZERO
	var nearest_distance := INF
	for d in FLOATING.all(get_tree()):
		if _seen_catches.has(d.get_instance_id()) or d.global_position.distance_squared_to(_hook_world_pos) > 64.0:
			continue
		var contact := _debris_contact(d, start, _hook_world_pos)
		if contact != Vector3.INF and start.distance_squared_to(contact) < nearest_distance and FLOATING.afloat(d):
			nearest = d
			nearest_contact = contact
			nearest_distance = start.distance_squared_to(contact)
	if nearest != null:
		_hook_world_pos = nearest_contact
		_hook_debris(nearest)

func _debris_contact(debris: Node3D, start: Vector3, end: Vector3) -> Vector3:
	var shape := FLOATING.shape_of(debris)
	if shape != null and shape.shape is BoxShape3D:
		var inverse := shape.global_transform.affine_inverse()
		var a := inverse * start
		var b := inverse * end
		var scale_min := maxf(minf(shape.global_basis.x.length(), minf(shape.global_basis.y.length(),shape.global_basis.z.length())), 0.001)
		var half := (shape.shape as BoxShape3D).size * 0.5 + Vector3.ONE * (debris_hook_radius / scale_min)
		var low := 0.0
		var high := 1.0
		for axis in 3:
			var change := b[axis] - a[axis]
			if absf(change) < 0.00001:
				if absf(a[axis]) > half[axis]: return Vector3.INF
			else:
				var first := (-half[axis]-a[axis])/change
				var last := (half[axis]-a[axis])/change
				low = maxf(low,minf(first,last))
				high = minf(high,maxf(first,last))
				if low > high: return Vector3.INF
		return start.lerp(end,low)
	# Small test/custom pickups without a box still require real head contact.
	var middle := _target_point(debris)
	var round_it := debris_hook_radius+((shape.shape as SphereShape3D).radius*.5 if shape != null and shape.shape is SphereShape3D else 0.0)
	var closest := Geometry3D.get_closest_point_to_segment(middle,start,end)
	return closest if closest.distance_to(middle) <= round_it else Vector3.INF


func _hook_debris(debris: Node3D) -> void:
	_hold(debris,true)
	_hooked_debris.append(debris)
	_catch_offset = debris.global_position - _hook_world_pos
	_seen_catches[debris.get_instance_id()] = true
	_play_rope_sound(CONTACT_AUDIO.pick("rope_bite"),_hook_world_pos,-7.0)


func _enter_hooked() -> void:
	_state = State.HOOKED
	_state_timer = 0.0


## Preserve the head's contact offset and bound all catch movement.
func _place_captured_chain(delta: float = 0.0) -> void:
	var n: int = _hooked_debris.size()
	for i in n:
		var d: Node3D = _hooked_debris[i]
		if not is_instance_valid(d):
			continue
		var fb: float = 0.15
		var fbv = d.get("freeboard")
		if fbv != null:
			fb = float(fbv)
		var pos := _hook_world_pos + _catch_offset
		var water_y := _get_ocean_y(pos) + fb
		pos.y = maxf(pos.y,water_y) if _state == State.REELING else water_y
		d.global_position = d.global_position.move_toward(pos,reel_speed * delta)
		if d is RigidBody3D:
			d.linear_velocity = Vector3.ZERO
			d.angular_velocity = Vector3.ZERO


## On the line a thing stops drifting and bobbing by itself; let go, it goes on.
func _hold(d: Node3D, on: bool) -> void:
	if d is RigidBody3D:
		d.set("is_hooked", on)
		d.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		d.freeze = on
	elif on:
		d.set_meta("on_rope",[d.is_processing(),d.is_physics_processing()])
		d.set_process(false);d.set_physics_process(false)
	elif d.has_meta("on_rope"):
		var was: Array = d.get_meta("on_rope");d.remove_meta("on_rope")
		d.set_process(was[0]);d.set_physics_process(was[1])


func _release_debris() -> void:
	for d in _hooked_debris:
		if is_instance_valid(d):
			_hold(d,false)
	_hooked_debris.clear()


func _collect_one(d: Node3D) -> void:
	if not d is RigidBody3D:
		_hold(d,false)
		if FLOATING.take(player,d): _collected = true
		return
	var item_name: String = str(d.get("item_name"))
	if item_name.is_empty() or item_name == "null":
		d.set("is_hooked", false)
		d.freeze = false
		return
	var amount:=maxi(1,int(d.get("amount"))) if "amount" in d else 1
	var overflow:=Inventory.add(item_name,amount)
	if overflow<amount:
		Inventory.notify_pickup(Inventory.canonical_item(item_name),amount-overflow)
		_collected=true
	if overflow > 0:
		# Capacity can change while the rope reels in. Release the catch back to
		# the ocean instead of deleting it when the last slot has filled up.
		d.set("is_hooked", false)
		d.freeze = false
		d.linear_velocity = Vector3.ZERO
		d.angular_velocity = Vector3.ZERO
		if overflow<amount:
			if d.has_method("set_pickup_amount"):d.call("set_pickup_amount",overflow)
			elif "amount" in d:d.set("amount",overflow)
		return
	d.set("collected", true)
	if d.has_method("get_pickup_id"):Inventory.mark_island_pickup_collected(str(d.call("get_pickup_id")))
	d.queue_free()
	_collected = true
	if player != null and player.has_method("play_action"):
		player.call("play_action","grab",0.65,d.global_position,item_name)


func _start_return() -> void:
	_flight_target = null
	_release_debris()
	_play_rope_sound(CONTACT_AUDIO.pick("rope_reel"),_hand_pos(),-15.0)
	_state = State.RETURNING
	_state_timer = 0.0

func _request_return() -> void:
	_cancel_charge()
	if _state in [State.IDLE,State.RETURNING]: return
	if not _hooked_debris.is_empty():
		_state = State.REELING
		_state_timer = 0.0
	else:
		_start_return()

func request_return() -> void:
	# A short mobile tap may begin/end between physics updates. Keep it queued.
	_return_requested = true

func _take_return_request() -> bool:
	var requested := _return_requested or Input.is_action_pressed("rope_cancel")
	_return_requested = false
	return requested


# Convenience for the mobile UI (MobileControls shows Return while
# the rope is out).
func is_active() -> bool:
	return _state != State.IDLE


func _force_cancel() -> void:
	for audio in _contact_audio:audio.stop()
	_return_requested = false
	_release_debris()
	_hook.visible = false
	_rope_mesh.visible = false
	_hooked_debris.clear()
	_seen_catches.clear()
	_flight_target = null
	aim_target = null
	_collected = false
	_is_charging = false
	_charge_bar.visible = false
	_state = State.IDLE
	_state_timer = 0.0


# ============================================================
# VISUALS — hook + rope
# ============================================================
func _update_hook_visual() -> void:
	if _state == State.IDLE:
		_hook.visible = false
		return
	_hook.visible = true
	_hook.global_position = _hook_world_pos
	var elapsed := clampf(_hook_travelled / maxf(_throw_dist,0.001),0.0,1.0) * _flight_duration
	# Ballistic tangent going out, tail-first on the taut returning line.
	var toward := _launch_velocity - Vector3.UP * hook_gravity * elapsed if _state == State.THROWING else _hook_world_pos - _hand_pos()
	if toward.length_squared() > 0.001:
		var direction := toward.normalized()
		var right := _hook.global_basis.x - direction * _hook.global_basis.x.dot(direction)
		if right.length_squared() < 0.0001:
			right = direction.cross(Vector3.RIGHT if absf(direction.y)>0.95 else Vector3.UP)
		right = right.normalized()
		_hook.global_basis = Basis(right,right.cross(direction).normalized(),-direction)


func _update_rope_visual() -> void:
	if _state == State.IDLE:
		_rope_mesh.visible = false
		return
	var from := _hand_pos()
	var to := _hook_world_pos
	var length := from.distance_to(to)
	if length < 0.1:
		_rope_mesh.visible = false
		return
	_rope_mesh.visible = true
	# Twelve short tube segments make the line sag naturally. A single reused
	# mesh/material keeps this independent of cast distance on phones.
	var segments := 12
	var sides := 6
	var direction := (to - from).normalized()
	var right := direction.cross(Vector3.RIGHT if absf(direction.y) > 0.95 else Vector3.UP).normalized()
	var up := right.cross(direction).normalized()
	var sag := minf(0.7, length * 0.02) if _state in [State.THROWING, State.EXTENDED] else minf(0.12, length * 0.004)
	_rope_geometry.clear_surfaces()
	_rope_geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in range(segments):
		var t0 := float(segment) / segments
		var t1 := float(segment + 1) / segments
		var p0 := from.lerp(to, t0) - Vector3.UP * sin(t0 * PI) * sag
		var p1 := from.lerp(to, t1) - Vector3.UP * sin(t1 * PI) * sag
		for side in range(sides):
			var a := TAU * float(side) / sides
			var b := TAU * float(side + 1) / sides
			var na := right * cos(a) + up * sin(a)
			var nb := right * cos(b) + up * sin(b)
			var vertices := [p0 + na * 0.011, p1 + nb * 0.011, p1 + na * 0.011, p0 + na * 0.011, p0 + nb * 0.011, p1 + nb * 0.011]
			for index in range(6):
				var at_end: bool = index in [1, 2, 5]
				var at_next_side: bool = index in [1, 4, 5]
				_rope_geometry.surface_set_normal(nb if at_next_side else na)
				_rope_geometry.surface_set_uv(Vector2(float(side + (1 if at_next_side else 0)) / sides, (t1 if at_end else t0) * length))
				_rope_geometry.surface_add_vertex(vertices[index])
	_rope_geometry.surface_end()

func _update_charge_bar_ui() -> void:
	if _charge_bar == null:
		return
	if _is_charging:
		_charge_bar.visible = true
		var vp := get_viewport().get_visible_rect().size
		var bar_w := (_charge_distance / max_hook_distance) * 200.0
		_charge_bar.size = Vector2(bar_w, 6)
		_charge_bar.position = Vector2(vp.x * 0.5 - 100.0, vp.y * 0.5 + 40.0)
		_charge_label.text = "ON TARGET  ·  RELEASE TO CAST" if is_instance_valid(aim_target) else "CAST %.0f m  ·  RELEASE TO FIRE" % _charge_distance
	else:
		_charge_bar.visible = false
