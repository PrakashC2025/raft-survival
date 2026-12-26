extends SceneTree
## The hand-over from the opening film: never a blank screen, never endless.
var checks := 0
var failures := 0
class Survivor extends Node:
	var restoration_complete := true
	func reset_look_input() -> void: pass
class Hands extends Node:
	var hands_prepared := false
class Land extends Node:
	var setup_complete := false

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)

func _initialize() -> void: _run.call_deferred()

func _handoff(texture: Texture2D, land_ready: bool, comfort: float, world: float) -> Array:
	var scene := Node.new()
	var player := Survivor.new()
	player.add_to_group("player")
	var hands := Hands.new()
	hands.name = "SurvivalAction"
	player.add_child(hands)
	scene.add_child(player)
	var land := Land.new()
	land.name = "IslandSetup"
	land.setup_complete = land_ready
	scene.add_child(land)
	var season := Node.new()
	var holder := Node3D.new()
	holder.name = "IslandSetup"
	season.add_child(holder)
	scene.add_child(season)
	root.add_child(scene)
	land.owner = scene
	current_scene = scene
	var cover: Node = load("res://scripts/wake_transition.gd").new()
	cover.arrival_texture = texture
	cover.comfort_wait = comfort
	cover.world_wait = world
	root.add_child(cover)
	return [cover, scene, hands]

func _dark(cover: Node) -> bool:
	# Blank means: no picture, or a picture hidden under an opaque sheet.
	return cover._image._picture.texture == null or cover._image.modulate.a < 0.99 or cover._black.color.a > 0.5 or not cover._image.is_visible_in_tree()

func _run() -> void:
	# A skipped film passes its own player texture, which may be empty by now.
	var made := _handoff(ImageTexture.new(), true, 1.5, 30.0)
	var cover: Node = made[0]
	check(cover._image._picture.texture == cover.ARRIVAL, "A film player's texture is replaced by the still picture")
	check(not _dark(cover) and cover._status.text != "", "Picture, message and bar show from the first frame")
	var blank := false
	var before: float = cover._bar.value
	var started := Time.get_ticks_msec()
	while is_instance_valid(cover) and not cover._revealing and Time.get_ticks_msec() - started < 9000:
		blank = blank or _dark(cover)

		await process_frame
	check(not blank, "The picture stays visible for the whole wait")
	check(is_instance_valid(cover) and cover._bar.value > before, "The bar moves while the world is prepared")
	check(is_instance_valid(cover) and cover._revealing, "Hands that never finish cannot hold the game back")
	while is_instance_valid(cover) and Time.get_ticks_msec() - started < 15000: await process_frame
	check(not is_instance_valid(cover), "The cover leaves the game on its own")
	made[1].queue_free()
	await process_frame
	made = _handoff(null, false, 0.2, 1.8)
	cover = made[0]
	started = Time.get_ticks_msec()
	while is_instance_valid(cover) and not cover._revealing and Time.get_ticks_msec() - started < 9000: await process_frame
	var waited := (Time.get_ticks_msec() - started) / 1000.0
	check(waited > 1.6 and waited < 6.0, "Unfinished land gets the longer wait, then the game opens (%.1f s)" % waited)
	while is_instance_valid(cover): await process_frame
	made[1].queue_free()
	await process_frame
	made = _handoff(null, true, 30.0, 30.0)
	cover = made[0]
	made[2].hands_prepared = true
	started = Time.get_ticks_msec()
	while is_instance_valid(cover) and not cover._revealing and Time.get_ticks_msec() - started < 9000: await process_frame
	check(is_instance_valid(cover) and cover._revealing, "A season island's plain holder is not waited for")
	print("wake_screen_smoke: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
