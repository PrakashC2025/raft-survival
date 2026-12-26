extends CanvasLayer
## Keeps the film's last picture, a message and a moving bar on screen while the
## world is prepared, then fades that picture into ready gameplay. The screen is
## never plain black, and slow preparation can never hold the game back for ever.
const ARRIVAL: Texture2D = preload("res://video/intro_arrival.jpg")
const WORK := preload("res://scripts/frame_work_budget.gd")
var arrival_texture: Texture2D
var resuming := false
const VOYAGE := preload("res://scripts/voyage_screen.gd")
var _image: Control
var _background: ColorRect
var _black: ColorRect
var _status: Label
var _bar: ProgressBar
var _shown := 0.02
var _fps := 0
var _began := 0
var _met_player := 0
## Longest real time spent waiting, in seconds after the player exists. Hands and
## recipe cards finish quietly during play; land and saved builds get longer.
var comfort_wait := 14.0
var world_wait := 60.0
var _seconds := 0.0
var _warm_seconds := 0.0
var _ready_wait_seconds := 0.0
var _settled_frames := 0
var _reveal_seconds := 0.0
var _revealing := false
var _player: Node
var _setups: Array[Node] = []
var _stats_enabled := true
var _physics_enabled := true
var _process_enabled := true
var _input_enabled := true
var _unhandled_enabled := true
var _hud_visible := true
var _ui_input_states: Array[Dictionary] = []
var _holding := false
var _waves: AudioStreamPlayer

func _ready() -> void:
	layer = 100
	name = "WakeHandoff"
	_background = ColorRect.new()
	_background.color = Color.BLACK
	add_child(_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The same moving picture as on the menu's side (voyage_screen.gd).
	_image = VOYAGE.new();_image.progress = FROM
	_image.title = _message()
	add_child(_image)
	_black = ColorRect.new()
	_black.color = Color(0.01, 0.04, 0.07, 0)
	add_child(_black)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 20)
	_status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_status.offset_left = -230
	_status.offset_right = 230
	_status.offset_top = -90
	_status.offset_bottom = -40
	_status.add_theme_color_override("font_shadow_color", Color.BLACK)
	_status.add_theme_constant_override("shadow_offset_y", 2)
	_status.text = _message()
	add_child(_status)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.offset_left = -190
	_bar.offset_right = 190
	_bar.offset_top = -44
	_bar.offset_bottom = -36
	_bar.value = 2
	add_child(_bar)
	_status.hide();_bar.hide()
	WORK.covered = true
	# Preparation goes by frames: twice as many of them, half the wait.
	_fps = Engine.max_fps
	if _fps>0: Engine.max_fps = maxi(_fps,60)
	_began = Time.get_ticks_msec()
	_waves = AudioStreamPlayer.new()
	_waves.stream = preload("res://audio/water/ocean_waves.ogg")
	_waves.volume_db = -49
	add_child(_waves)
	_waves.play()

func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()

func _message() -> String:
	return "RESTORING YOUR RAFT" if resuming else "WAKING ON THE OCEAN"

const NEAR := 260.0                    # metres: only what he can see holds the picture up
const FROM := .45                     # the menu's own loading fills the bar up to here
## What he is waiting for, in plain words.
func _doing(done: float) -> String:
	if done<.2: return "Tying the raft together"
	if done<.42: return "Raising the islands"
	if done<.55: return "Filling the sea with life"
	return "Lighting the sun and the water" if done<.85 else "Almost there"

## Share of the preparation that is done, for the bar.
func _prepared() -> float:
	if not is_instance_valid(_player): return 0.05
	var done := 0.10
	if _player.get("restoration_complete") != false: done += 0.10
	var land := 0
	for setup in _setups:
		if not is_instance_valid(setup) or setup.get("setup_complete") == true: land += 1
	done += 0.2 * (float(land) / _setups.size() if not _setups.is_empty() else 1.0)
	if _hands_ready(): done += 0.05
	if _recipes_ready(): done += 0.05
	if _look!=null or _looked: done += 0.5 * (_look.done if is_instance_valid(_look) else 1.0)
	return done

func _process(delta: float) -> void:
	if not _revealing:
		# Creep a little between steps: a still bar reads as a frozen phone.
		_shown = maxf(_shown + minf(delta, 0.25) * 0.004, move_toward(_shown, _prepared(), minf(delta, 0.25) * 0.5))
		_bar.value = minf(_shown, 0.99) * 100
		_status.text = "%s   %d%%" % [_message(), int(_bar.value)]
		_image.progress = lerpf(FROM,1.0,_shown);_image.stage = _doing(_shown)
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
		if _player == null: return
		_met_player = Time.get_ticks_msec()
		_stats_enabled = Stats.enabled
		Stats.enabled = false
		_physics_enabled = _player.is_physics_processing()
		_process_enabled = _player.is_processing()
		_input_enabled = _player.is_processing_input()
		_unhandled_enabled = _player.is_processing_unhandled_input()
		_player.set_physics_process(false)
		# Nothing of the world is drawn until first_look.gd shows it bit by bit.
		if DisplayServer.get_name() != "headless": get_viewport().disable_3d = true
		_player.set_process(false)
		_player.set_process_input(false)
		_player.set_process_unhandled_input(false)
		GameSettings.release_gameplay_input()
		var hud := _player.get_node_or_null("CanvasLayer") as CanvasLayer
		if hud != null:
			_hud_visible = hud.visible
			hud.hide()
			# Global _input callbacks can still run in a hidden CanvasLayer.
			for control in hud.find_children("*", "Control", true, false):
				var direct := control.is_processing_input()
				var unhandled := control.is_processing_unhandled_input()
				if direct or unhandled:
					_ui_input_states.append({"node": control, "direct": direct, "unhandled": unhandled})
					control.set_process_input(false)
					control.set_process_unhandled_input(false)
		_holding = true
		var scene := get_tree().current_scene
		if scene != null:
			# A season island keeps a plain holder under the same name. It never
			# reports completion, so waiting for it would never end.
			for setup in scene.find_children("IslandSetup", "", true, false):
				if "setup_complete" in setup: _setups.append(setup)
	_seconds += minf(delta, 0.1)
	if not _revealing:
		_black.color.a = smoothstep(0, 0.4, _seconds) * 0.35
		_warm_seconds += minf(delta, 0.1)
		_settled_frames = _settled_frames + 1 if delta < 0.05 else 0
		if not _settled: _settled = _world_ready()
		if not _settled: return
		if not _drawn(): return
		_ready_wait_seconds += minf(delta, 0.1)
		# A slower phone must still finish the transition if it never reaches 20 FPS.
		if _warm_seconds < 0.6 or (_settled_frames < 12 and _ready_wait_seconds < 2.0): return
		_revealing = true
		# The picture itself melts into the sea; no black frame in between.
		_status.hide()
		_bar.hide()
		return
	_reveal_seconds += minf(delta, 0.05)
	var cover := 1.0 - smoothstep(0, 1.6, _reveal_seconds)
	_black.color.a = cover * 0.35
	_image.modulate.a = cover
	_background.color.a = cover
	_waves.volume_db = lerpf(-49, -77, clampf(_reveal_seconds / 1.6, 0, 1))
	if _reveal_seconds >= 1.6:
		_release_player()
		queue_free()

## Every material is drawn once behind the picture (first_look.gd).
var _settled := false
var _look: Node3D
var _looked := false
func _drawn() -> bool:
	if _looked: return true
	if DisplayServer.get_name()!="headless" and _look==null and (Time.get_ticks_msec()-_met_player)/1000.0>comfort_wait*3.0: get_viewport().disable_3d = false
	if DisplayServer.get_name()=="headless": _looked = true;return true
	if _look==null:
		# The sea bed is finished a little after the land; it belongs in the look.
		var deep := get_tree().get_first_node_in_group("underwater_world")
		var waited := (Time.get_ticks_msec()-_met_player)/1000.0
		if deep!=null and not deep.prepared and waited<comfort_wait*2.0: return false
		# So does the tall grass, which grows only on finished land. Fields he cannot
		# see from where he wakes grow on quietly while he plays.
		if waited<comfort_wait*2.0 and get_tree().get_nodes_in_group("island_grass").any(func(field: Node) -> bool: return not field.settled() and field.global_position.distance_to(_player.global_position)<NEAR): return false
		_look = preload("res://scripts/first_look.gd").new()
		get_tree().current_scene.add_child(_look)
		_look.finished.connect(func() -> void: _looked = true)
		_look.run(_player)
	return _looked

func _hands_ready() -> bool:
	var action := _player.get_node_or_null("SurvivalAction") if is_instance_valid(_player) else null
	return action == null or action.hands_prepared

func _recipes_ready() -> bool:
	var services := _player.get_node_or_null("SurvivalServices") if is_instance_valid(_player) else null
	return services == null or services.ui.cooking_prepared

func _world_ready() -> bool:
	var waited := (Time.get_ticks_msec() - _met_player) / 1000.0
	if waited > world_wait:
		push_warning("The world was still preparing after %d s; showing it anyway." % int(world_wait))
		return true
	if is_instance_valid(_player) and _player.get("restoration_complete") == false:
		return false
	for setup in _setups:
		if is_instance_valid(setup) and setup.get("setup_complete") != true:
			return false
	return waited > comfort_wait or (_hands_ready() and _recipes_ready())

func _release_player() -> void:
	if is_inside_tree(): get_viewport().disable_3d = false
	if not _holding: return
	_holding = false
	if is_instance_valid(_player):
		GameSettings.release_gameplay_input()
		_player.set_physics_process(_physics_enabled)
		_player.set_process(_process_enabled)
		_player.set_process_input(_input_enabled)
		_player.set_process_unhandled_input(_unhandled_enabled)
		var hud := _player.get_node_or_null("CanvasLayer") as CanvasLayer
		if hud != null: hud.visible = _hud_visible
		for state in _ui_input_states:
			if is_instance_valid(state.node):
				state.node.set_process_input(state.direct)
				state.node.set_process_unhandled_input(state.unhandled)
		_ui_input_states.clear()
		Stats.enabled = _stats_enabled

func _exit_tree() -> void:
	get_tree().root.disable_3d = false
	WORK.covered = false
	Engine.max_fps = _fps
	_release_player()
	if is_instance_valid(_waves): _waves.stop()
