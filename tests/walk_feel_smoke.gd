extends SceneTree
## Walking on islands: feet speed up and slow down over a moment, soft sand is a
## little slower, rocks sound like stone, wading sounds like water, and each
## sand step kicks up a small puff.
var checks := 0
var failures := 0
func _initialize() -> void:call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value:print("PASS: "+message)
	else:failures += 1;push_error("FAIL: "+message)
var _skip: Array[RID] = []
func ground_y(at: Vector3) -> float:
	# Skip plant, pickup and animal bodies: only solid ground counts.
	var skip := _skip.duplicate()
	for unused in 12:
		var hit := get_root().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.DOWN * 30.0, 1, skip))
		if hit.is_empty(): return -INF
		var body := hit.collider as CollisionObject3D
		if body is StaticBody3D and body.get_script() == null: return Vector3(hit.position).y
		skip.append(body.get_rid())
	return -INF
func place(player: CharacterBody3D, at: Vector3) -> void:
	var y := ground_y(at)
	if not is_finite(y):
		push_error("no ground at %s" % at);return
	player.global_position = Vector3(at.x, y + 0.05, at.z)
	player.velocity = Vector3.ZERO
	for unused in 60:
		await physics_frame
		if player.is_on_floor(): break
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player := get_first_node_in_group("player") as CharacterBody3D
	for unused in 3000:
		await process_frame
		if player.restoration_complete:break
	_skip.append(player.get_rid())
	var island := current_scene.get_node("Island") as Node3D
	var mountain := island.get_node("IslandMountain") as Node3D
	# Island ground is only built when the survivor is near: hover above the beach first.
	player.set_physics_process(false)
	player.global_position = island.global_position + Vector3(0.0, 12.0, 8.0)
	for unused in 600:
		await physics_frame
		if is_finite(ground_y(island.global_position + Vector3(0.0, 0.0, 8.0))) and ground_y(island.global_position + Vector3(0.0, 0.0, 8.0)) > 0.0: break
	await create_timer(1.0).timeout
	player.set_physics_process(true)
	var beach := island.global_position + Vector3(0.0, 0.0, 8.0)
	await place(player, beach)
	check(player.call("_ground_surface") == "sand", "the beach is sand underfoot")
	# The highest point where a ray lands on the rock itself.
	var top := mountain.global_position
	var best := -INF
	for gx in range(-6, 7):
		for gz in range(-6, 7):
			var probe := mountain.global_position + Vector3(gx * 0.6, 0.0, gz * 0.6)
			var hit := get_root().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(probe + Vector3.UP * 30.0, probe + Vector3.DOWN * 5.0, 1, _skip))
			if not hit.is_empty() and (hit.collider as Node).name == "MountainCollision" and Vector3(hit.normal).y > 0.6 and Vector3(hit.position).y > best:
				best = Vector3(hit.position).y; top = probe
	check(best > mountain.global_position.y + 3.0, "the rock headland rises well above the beach (%.1f m)" % (best - mountain.global_position.y))
	# Read the surface right where the survivor would stand on the rock.
	player.set_physics_process(false)
	player.global_position = Vector3(top.x, best + 0.05, top.z)
	check(player.call("_ground_surface") == "stone", "the rock headland is stone underfoot")
	player.set_physics_process(true)
	var sea := get_first_node_in_group("ocean")
	var wading := Vector3.ZERO
	for step in range(0, 40):
		var probe := island.global_position + Vector3(0.0, 0.0, 10.0 + step * 0.5)
		var floor_y := ground_y(probe)
		if floor_y > -INF and float(sea.call("get_height", probe)) > floor_y + 0.15 and float(sea.call("get_height", probe)) < floor_y + 0.7:
			wading = probe;break
	if wading != Vector3.ZERO:
		player.set_physics_process(false)
		player.global_position = Vector3(wading.x, ground_y(wading) + 0.05, wading.z)
		check(player.call("_ground_surface") == "water", "ankle-deep sea at the shore sounds like wading")
		player.set_physics_process(true)
	else:
		check(false, "found ankle-deep water at the shore to wade in")
	await place(player, beach)
	# Face the open beach toward the sea so nothing blocks the walk.
	player.rotation.y = PI
	player.set("_footstep_surface", "sand")
	Input.action_press("move_forward")
	await physics_frame
	await physics_frame
	var early := Vector2(player.velocity.x, player.velocity.z).length()
	check(early > 0.1 and early < 2.0, "feet take a moment to reach walking speed (%.2f m/s after 2 ticks)" % early)
	for unused in ceili(0.5 * Engine.physics_ticks_per_second): await physics_frame
	var cruise := Vector2(player.velocity.x, player.velocity.z).length()
	check(cruise > 1.5, "the survivor walks on the beach (%.2f m/s)" % cruise)
	var factors: Dictionary = player.GROUND_SPEED
	check(float(factors.sand) < 1.0 and float(factors.sand) >= 0.85 and float(factors.water) < float(factors.sand), "soft sand is a little slower than the deck and wading slower still")
	Input.action_release("move_forward")
	await physics_frame
	var stopping := Vector2(player.velocity.x, player.velocity.z).length()
	check(stopping > 0.1 and stopping < cruise, "letting go slows the survivor over a moment (%.2f m/s)" % stopping)
	for unused in ceili(0.3 * Engine.physics_ticks_per_second): await physics_frame
	check(Vector2(player.velocity.x, player.velocity.z).length() < 0.05, "the survivor comes to rest")
	player.call("_kick_sand", false)
	var puffs := player.find_children("SandPuff*", "CPUParticles3D", true, false)
	check(puffs.size() == 3 and puffs.any(func(p): return (p as CPUParticles3D).emitting), "a sand step kicks up a small puff from a reused pool")
	print("WALK FEEL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
