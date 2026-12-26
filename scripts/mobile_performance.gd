extends Node
## Quality profiles and adaptive Auto resolution on phone and desktop.
## Auto starts at a modest 3D resolution, reduces it under sustained slow frames,
## and recovers quality when there is headroom. The 30/60 FPS setting determines
## the frame budget. Canvas rendering remains clear at every quality level.

const MIN_RENDER_SCALE := 0.58
const MAX_RENDER_SCALE := 1.0
const MOBILE_AUTO_MAX_RENDER_SCALE := 0.90
const SCALE_STEP_DOWN := 0.08
const SCALE_STEP_UP := 0.04
const SAMPLE_WINDOW_SECONDS := 0.55
const SLOW_WINDOWS_BEFORE_SCALE := 2
const FAST_WINDOWS_BEFORE_RECOVERY := 5

var _mobile := false
var _viewport: Viewport
var _can_scale_3d := false
var _render_scale := MAX_RENDER_SCALE
var _sky_material: ShaderMaterial
var _cumulus_reduced := false
var _sample_seconds := 0.0
var _frame_seconds := 0.0
var _frame_count := 0
var _slow_windows := 0
var _fast_windows := 0
var _last_quality := -1
var _last_fps := -1
var _shadow_atlas := 0
var _foliage_reduced := false
# Every change of the 3D buffer or the plants costs a visible hitch, so Auto
# changes seldom: it holds still after a change and never climbs back to a size
# this phone has already failed at.
const FIGHT := preload("res://scripts/fight_load.gd")
const HOLD_AFTER_DROP := 6.0
const HOLD_AFTER_RISE := 15.0
const STEADY_WINDOWS := 28           # about 15 s of good frames before one step up
const SMOOTH_FPS := 60
var _hold := 8.0
var _learned := MAX_RENDER_SCALE
var _rose := false
var _steady := 0
var _worst := 0.0
## Phones start at 30. When there is room, Auto tries 60 for a moment and keeps
## it only if the phone really holds it. It tries once: every change of rate can
## be felt as a jolt, and a phone that failed once fails again.
var live_fps := 30
var _trial := 0
var _tries := 0
var _trial_wait := 25.0
var _live_slow := 0


func _ready() -> void:
	add_to_group("mobile_performance")
	_mobile = GameSettings.mobile_effects_profile()

	# A 60 FPS ceiling avoids running phones at 90/120 Hz when the game cannot
	# usefully present extra frames, reducing heat and performance throttling.
	_set_live(GameSettings.target_fps)

	_viewport = get_viewport()
	_can_scale_3d = _has_viewport_property("scaling_3d_scale")
	if _can_scale_3d:
		_render_scale = clampf(
			float(_viewport.get("scaling_3d_scale")), MIN_RENDER_SCALE, MAX_RENDER_SCALE)
		_viewport.set("scaling_3d_scale", _render_scale)

	# current_scene is assigned after the children enter the tree.
	call_deferred("_apply_profile")
	GameSettings.changed.connect(_apply_profile)
	set_process(GameSettings.quality == 0)


## A 30 FPS phone must not simulate the full world twice for every frame. All
## movement and buoyancy use delta; 60 FPS and desktop run 60 Hz physics.
func _set_live(fps: int) -> void:
	live_fps = fps
	Engine.max_fps = fps
	Engine.physics_ticks_per_second = 30 if _mobile and fps == 30 else 60
	# After one long frame the engine would simulate up to eight steps at once,
	# which makes the next frame long too: one hitch became a row of them.
	if _mobile: Engine.max_physics_steps_per_frame = 3 if fps == 30 else 5


func _apply_profile() -> void:
	_cache_sky_material()
	if _last_fps != GameSettings.target_fps or not GameSettings.fps_auto: _set_live(GameSettings.target_fps)
	if _last_quality == GameSettings.quality and _last_fps == GameSettings.target_fps:
		return
	_last_quality = GameSettings.quality
	# Wet coats, parallax, mirrors and rays read this (surface_kit.gdshaderinc).
	RenderingServer.global_shader_parameter_set("visual_tier", [0.5, 0.0, 0.5, 1.0, 1.0][GameSettings.profile_index()] if _mobile or GameSettings.quality != 0 else 1.0)
	_last_fps = GameSettings.target_fps
	_foliage_reduced = false
	refresh_foliage()
	_viewport.msaa_3d = Viewport.MSAA_DISABLED if GameSettings.quality == 1 or (_mobile and GameSettings.quality == 0) else Viewport.MSAA_2X
	# Smooth silhouettes and alpha-cut foliage even when Auto reduces the 3D buffer.
	_viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	_viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA if _viewport.msaa_3d==Viewport.MSAA_DISABLED and RenderingServer.get_rendering_device()!=null else Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.texture_mipmap_bias=.25 if _viewport.screen_space_aa==Viewport.SCREEN_SPACE_AA_FXAA else 0.0
	_sample_seconds = 0.0
	_frame_seconds = 0.0
	_frame_count = 0
	_slow_windows = 0
	_fast_windows = 0
	set_process(GameSettings.quality == 0)
	_limit_mobile_shadow_distance()
	if not _mobile and GameSettings.quality == 0:
		_set_render_scale(1.0)
		_set_cumulus_visible(true)
		return
	var initial_scale: float = [0.80, 0.62, 0.80, 1.0, 1.0][GameSettings.profile_index()]
	_set_render_scale(initial_scale)
	_set_cumulus_visible(GameSettings.quality >= 3)
	var scene := get_tree().current_scene
	if scene != null:
		var ocean := get_tree().get_first_node_in_group("ocean") as MeshInstance3D
		if ocean != null:
			var water_material := ocean.get_active_material(0) as ShaderMaterial
			if water_material != null:
				water_material.set_shader_parameter("surface_detail", 0.45 if GameSettings.profile_index() == 1 else 1.0)
		var environment_node := scene.get_node_or_null("Sky3D") as WorldEnvironment
		if environment_node != null and environment_node.environment != null:
			# Weak phones go without; Auto drops it first when frames run late.
			environment_node.environment.glow_enabled = GameSettings.profile_index() != 1


func _process(delta: float) -> void:
	if GameSettings.quality != 0:
		set_process(false)
		return
	if get_tree().paused: return
	_hold = maxf(0.0, _hold - delta)
	_trial_wait = maxf(0.0, _trial_wait - delta)
	_sample_seconds += delta
	_frame_seconds += delta
	_worst = maxf(_worst, delta)
	_frame_count += 1
	if _sample_seconds < SAMPLE_WINDOW_SECONDS:
		return
	# One long frame (a file, a save) says nothing about the graphics load.
	var average_frame_time := _frame_seconds / maxf(1.0, float(_frame_count))
	if _frame_count > 3: average_frame_time = (_frame_seconds - _worst) / float(_frame_count - 1)
	_sample_seconds = 0.0
	_frame_seconds = 0.0
	_frame_count = 0
	_worst = 0.0
	# Mid-fight a new buffer or frame rate would be the very hitch it is meant to
	# cure: the effects get lighter instead (fight_load.gd). Only a phone that is
	# hopelessly late may still drop once.
	if FIGHT.on() and average_frame_time < 2.0 / float(maxi(1, GameSettings.target_fps)): return
	if _smoothness(average_frame_time) or _hold > 0.0: return
	var before := _render_scale
	_update_quality(average_frame_time)
	if _render_scale < before:
		if _rose: _learned = _render_scale
		_rose = false
		_hold = HOLD_AFTER_DROP
	elif _render_scale > before:
		_rose = true
		_hold = HOLD_AFTER_RISE
	else: _try_sharper(average_frame_time)


## True while the frame rate itself is being decided; nothing else changes then.
func _smoothness(average: float) -> bool:
	if not _mobile or not GameSettings.fps_auto or GameSettings.target_fps != 30: return false
	if _trial > 0:
		_trial -= 1
		if average > 0.0195 and _trial < 4:      # the first window settles in
			_set_live(30)
			_trial = 0
			_trial_wait = 90.0 * _tries
		return true
	if live_fps == SMOOTH_FPS:
		_live_slow = _live_slow + 1 if average > 0.0225 else 0
		if _live_slow >= 3:
			_live_slow = 0
			_set_live(30)
			_trial_wait = 90.0 * _tries
			_hold = 2.0
		return true
	if _trial_wait <= 0.0 and _tries < 1 and average < 0.0345:
		_tries += 1
		_trial = 5
		_set_live(SMOOTH_FPS)
		return true
	return false


## Behind a frame limit no frame ever looks fast, so after a long steady spell
## one step of sharpness is tried; a step that fails is remembered for good.
func _try_sharper(average: float) -> void:
	var budget := 1.0 / float(maxi(1, GameSettings.target_fps))
	_steady = _steady + 1 if average < budget * 1.06 else 0
	if _steady < STEADY_WINDOWS: return
	_steady = 0
	var limit := minf(_learned, MOBILE_AUTO_MAX_RENDER_SCALE if _mobile else MAX_RENDER_SCALE)
	if _render_scale + 0.001 >= limit: return
	_set_render_scale(minf(_render_scale + SCALE_STEP_UP, limit))
	_rose = true
	_hold = HOLD_AFTER_RISE


## One quality decision per sample window. Kept separate from _process so the
## settings screen and tests can feed it a measured frame time.
func _update_quality(average_frame_time: float) -> void:
	var target_frame_budget := (1.0 / float(GameSettings.target_fps)) if GameSettings.target_fps > 0 else (1.0 / 60.0)
	var slow_threshold := target_frame_budget * 1.15
	var fast_threshold := target_frame_budget * 0.85
	if average_frame_time > slow_threshold:
		_slow_windows += 1
		_fast_windows = 0
		if _slow_windows >= SLOW_WINDOWS_BEFORE_SCALE or average_frame_time > target_frame_budget * 1.50:
			_slow_windows = 0
			if _drop_bloom(): return
			if _can_scale_3d and _render_scale > MIN_RENDER_SCALE:
				_set_render_scale(maxf(_render_scale - SCALE_STEP_DOWN, MIN_RENDER_SCALE))
			elif not _cumulus_reduced and (_mobile or GameSettings.quality < 3):
				_set_cumulus_visible(false)
			elif not _foliage_reduced:
				_foliage_reduced = true
				refresh_foliage()
	elif average_frame_time < fast_threshold:
		_fast_windows += 1
		_slow_windows = 0
		if _fast_windows >= FAST_WINDOWS_BEFORE_RECOVERY:
			if _foliage_reduced:
				_foliage_reduced = false
				refresh_foliage()
				_fast_windows = 0
			else:
				var recovery_limit := MOBILE_AUTO_MAX_RENDER_SCALE if _mobile else MAX_RENDER_SCALE
				if _can_scale_3d and _render_scale < recovery_limit:
					_set_render_scale(minf(_render_scale + SCALE_STEP_UP, recovery_limit))
				elif _cumulus_reduced and (not _mobile or GameSettings.quality >= 3):
					_set_cumulus_visible(true)
				_fast_windows = 0
	else:
		_fast_windows = 0


func _drop_bloom() -> bool:
	var scene := get_tree().current_scene
	var world := scene.get_node_or_null("Sky3D") as WorldEnvironment if scene!=null else null
	if world==null or world.environment==null or not world.environment.glow_enabled: return false
	world.environment.glow_enabled = false
	return true


func _has_viewport_property(property_name: String) -> bool:
	for property_info in _viewport.get_property_list():
		if str(property_info.get("name", "")) == property_name:
			return true
	return false


func refresh_foliage() -> void:
	preload("res://scripts/vegetation_visual.gd").refresh_crowns(get_tree())
	for node in get_tree().get_nodes_in_group("island_landscape_foliage"):
		var batch := node as MultiMeshInstance3D
		if batch == null or batch.multimesh == null: continue
		var fraction: float = [1.0, 0.50, 0.75, 1.0, 1.0][GameSettings.profile_index()]
		if _foliage_reduced: fraction *= 0.65
		# Harvestable plants must remain visible wherever their interaction bodies exist.
		if batch.get_meta("interactive_foliage",false): fraction = 1.0
		_show(batch, maxi(1, floori(batch.multimesh.instance_count * fraction)))
		_reach(batch, 55.0 if GameSettings.profile_index() == 1 else 110.0)
	# Island decoration (no collision, nothing to pick) thins out on weak phones.
	for node in get_tree().get_nodes_in_group("island_decor"):
		var decor := node as MultiMeshInstance3D
		if decor == null or decor.multimesh == null: continue
		var share: float = [1.0, 0.50, 0.75, 1.0, 1.0][GameSettings.profile_index()]
		if _foliage_reduced: share *= 0.65
		_show(decor, maxi(1, floori(decor.multimesh.instance_count * share)))
		_reach(decor, 55.0 if GameSettings.profile_index() == 1 else 100.0)
	if not _mobile:
		return
	var quality := GameSettings.profile_index()
	var budget: int = [1600, 800, 1600, 2400, 2800][quality]
	if _foliage_reduced:
		budget = int(budget * 0.65)
	for node in get_tree().get_nodes_in_group("island_grass_field"):
		var field := node as MultiMeshInstance3D
		if field == null or field.multimesh == null:
			continue
		_show(field, mini(field.multimesh.instance_count, budget))
		_reach(field, 55.0 if quality == 1 else 100.0)


## Writing the same value again still makes the engine walk every instance.
static func _show(draw: MultiMeshInstance3D, count: int) -> void:
	if draw.multimesh.visible_instance_count != count: draw.multimesh.visible_instance_count = count

static func _reach(draw: MultiMeshInstance3D, metres: float) -> void:
	if not is_equal_approx(draw.visibility_range_end, metres): draw.visibility_range_end = metres


func _set_render_scale(value: float) -> void:
	if not _can_scale_3d:
		return
	# Auto may recover detail with headroom, but a low-memory phone stays at
	# or below the Medium buffer size.
	var ceiling := 0.80 if GameSettings.profile_index() == 1 and GameSettings.quality == 0 else MAX_RENDER_SCALE
	_render_scale = clampf(value, MIN_RENDER_SCALE, ceiling)
	_viewport.set("scaling_3d_scale", _render_scale)


func _cache_sky_material() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var world_environment := scene.get_node_or_null("Sky3D") as WorldEnvironment
	if world_environment == null or world_environment.environment == null:
		return
	var sky := world_environment.environment.sky
	if sky != null:
		_sky_material = sky.sky_material as ShaderMaterial


func _set_cumulus_visible(visible: bool) -> void:
	if _sky_material == null:
		return
	_sky_material.set_shader_parameter("cumulus_visible", visible)
	# Visible clouds keep moving; reflection lighting only needs their average.
	_sky_material.set_shader_parameter("fast_radiance_enabled", GameSettings.quality in [1, 2] or (_mobile and GameSettings.quality == 0))
	_cumulus_reduced = not visible


func _limit_mobile_shadow_distance() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	# Soft edges from filtering, not from a wide sun (that needs a blocker search
	# for every pixel). Cascades: the first is small and sharp round the player,
	# the later ones are wide, and the same filter makes them softer with
	# distance. High blends each step into the next and fades the last one out.
	var step := clampi(GameSettings.profile_index(),0,4)
	var rich := step>=3 or (step==0 and not _mobile)
	var plain := step==1
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW if plain else (RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if rich else RenderingServer.SHADOW_QUALITY_SOFT_LOW))
	var atlas := 4096 if rich else 2048     # the engine rounds to a power of two
	if atlas!=_shadow_atlas: _shadow_atlas = atlas;RenderingServer.directional_shadow_atlas_set_size(atlas,true)
	for node in scene.find_children("*", "DirectionalLight3D", true, false):
		var light := node as DirectionalLight3D
		if light.shadow_enabled:
			light.directional_shadow_max_distance = 34.0 if plain else (110.0 if rich else 60.0)
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if rich else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			light.directional_shadow_split_1 = .07 if rich else (.20 if plain else .14)
			light.directional_shadow_split_2 = .20;light.directional_shadow_split_3 = .48
			light.directional_shadow_blend_splits = rich
			light.directional_shadow_fade_start = .72
			# Close to the caster without stripes on it; long casters stay whole.
			light.shadow_bias = .035;light.shadow_normal_bias = 1.1;light.directional_shadow_pancake_size = 30.0
			light.light_angular_distance = 0.0
			light.shadow_blur = 1.25 if rich else 1.6
			light.shadow_opacity = 0.92
