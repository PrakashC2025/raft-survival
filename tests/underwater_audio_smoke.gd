extends SceneTree
## Diving muffles every game sound through a low-pass on the Master bus, which
## turns itself off above water and is removed when the world closes.
var checks := 0
var failures := 0
func _initialize() -> void:call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value:print("PASS: "+message)
	else:failures += 1;push_error("FAIL: "+message)
func master_filter() -> AudioEffectLowPassFilter:
	for index in AudioServer.get_bus_effect_count(0):
		var effect := AudioServer.get_bus_effect(0, index)
		if effect is AudioEffectLowPassFilter: return effect
	return null
func master_filter_on() -> bool:
	for index in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, index) is AudioEffectLowPassFilter: return AudioServer.is_bus_effect_enabled(0, index)
	return false
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete:break
	var ambience := current_scene.get_node("OceanAmbience")
	check(master_filter() != null, "the Master bus carries the underwater muffle")
	check(not master_filter_on(), "the muffle is off above water")
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.global_position = player.global_position + Vector3(0, -6, 0)
	camera.current = true
	for unused in 120: await process_frame
	check(master_filter_on() and master_filter().cutoff_hz < 3000.0, "under water every sound is muffled (cutoff %.0f Hz)" % master_filter().cutoff_hz)
	camera.global_position = player.global_position + Vector3(0, 6, 0)
	for unused in 240: await process_frame
	check(not master_filter_on(), "surfacing turns the muffle off again")
	ambience.call("stop_environment")
	check(master_filter() == null, "closing the world removes the muffle from the Master bus")
	print("UNDERWATER AUDIO: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
