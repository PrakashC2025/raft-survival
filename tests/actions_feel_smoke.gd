extends SceneTree
## Touch stick steers smoothly near straight ahead, and doors swing like real
## hinged doors: they move when the hand reaches them, bounce softly off the
## stop or frame, and settle exactly open or closed.
var checks := 0
var failures := 0
func _initialize() -> void:call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value:print("PASS: "+message)
	else:failures += 1;push_error("FAIL: "+message)
func physics_seconds(seconds: float) -> void:
	var ticks := ceili(seconds * Engine.physics_ticks_per_second)
	for unused in ticks:await physics_frame
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete:break
	var controls := player.get_node("CanvasLayer/MobileControls")
	controls.visible = true
	controls.set("_move_id", 7)
	controls.set("_stick", Vector2(0.17, 0.95))
	controls.call("_update_movement_actions")
	var steer := Input.get_vector("move_left","move_right","move_back","move_forward")
	check(steer.x > 0.12 and steer.y > 0.85, "stick 10 degrees off straight ahead keeps its sideways share (%s)" % steer)
	controls.set("_stick", Vector2(0.10, 0.10))
	controls.call("_update_movement_actions")
	check(Input.get_vector("move_left","move_right","move_back","move_forward") == Vector2.ZERO, "a small touch inside the dead zone does not move")
	controls.set("_stick", Vector2(0.0, 0.5))
	controls.call("_update_movement_actions")
	var half := Input.get_vector("move_left","move_right","move_back","move_forward")
	check(half.y > 0.3 and half.y < 0.5 and is_zero_approx(half.x), "half stick walks straight at part speed (%s)" % half)
	controls.set("_move_id", -1)
	controls.call("_update_movement_actions")
	var door := (load("res://scenes/door.tscn") as PackedScene).instantiate() as Node3D
	current_scene.add_child(door)
	door.global_position = player.global_position + Vector3(40, 0, 40)
	await physics_frame
	var leaf := door.get_node("LeafPivot") as Node3D
	var open_angle := deg_to_rad(float(door.get("open_angle")))
	door.call("toggle", 0.2)
	check(bool(door.get("is_open")), "door is marked open as soon as it is used")
	await physics_seconds(0.1)
	check(is_zero_approx(leaf.rotation.y), "leaf waits for the hand before it moves")
	var hit_stop := false
	var bounced := false
	var peak := 0.0
	for unused in ceili(2.4 * Engine.physics_ticks_per_second):
		await physics_frame
		peak = maxf(peak, leaf.rotation.y)
		if leaf.rotation.y >= open_angle - 0.001: hit_stop = true
		elif hit_stop and leaf.rotation.y < open_angle - 0.03: bounced = true
	check(hit_stop and bounced, "opening leaf reaches the door stop and bounces off it")
	check(peak <= open_angle + 0.001, "leaf never swings past the door stop")
	check(is_equal_approx(leaf.rotation.y, open_angle) and not bool(door.get("_swinging")), "leaf settles fully open")
	door.call("toggle")
	var closed_bounce := false
	var touched_frame := false
	for unused in ceili(2.4 * Engine.physics_ticks_per_second):
		await physics_frame
		check_frame(leaf)
		if leaf.rotation.y <= 0.001: touched_frame = true
		elif touched_frame and leaf.rotation.y > 0.03: closed_bounce = true
	check(touched_frame and closed_bounce, "closing leaf knocks against the frame and bounces")
	check(is_zero_approx(leaf.rotation.y) and not bool(door.get("is_open")), "leaf settles fully closed")
	door.call("restore_survival_state", {"open": true})
	check(is_equal_approx(leaf.rotation.y, open_angle), "a loaded open door appears open at once")
	door.queue_free()
	print("ACTIONS FEEL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
var _never_negative := true
func check_frame(leaf: Node3D) -> void:
	if leaf.rotation.y < -0.001 and _never_negative:
		_never_negative = false
		check(false, "closing leaf never passes through the frame")
