extends Node3D
class_name RainSystem

# ============================================================
# RAIN SYSTEM v2 — random, timed rain events with:
#   - wind-driven, properly-oriented falling rain streaks
#   - impact splashes/sparks where rain hits the raft, roofs, walls,
#     foundations, stairs, doors, windows (raycast-based, pooled for perf)
#   - a softer ripple splash where rain lands on open ocean
#   - sky/ocean darkening + optional lightning + audio
# Attach as a child of Player (like RopeSystem) so the rain volume always
# follows the camera. Fully self-building at runtime — no manual scene
# setup beyond adding this one node and attaching this script.
# ============================================================

# --- Scheduling: after a rain the sky stays dry for one whole night and day,
# or two, picked at random and counted on the game's own clock (sleep counts). ---
var _next_rain := -1.0                 # in game days, see game_day()
@export var min_duration_minutes: float = 1.5
@export var max_duration_minutes: float = 5.0

# --- Falling rain visuals ---
@export var particle_amount: int = 1800
@export var rain_area_size: Vector3 = Vector3(22.0, 14.0, 22.0)
# Near the surface, drag already balances gravity: falling speed is terminal.
# NASA GPM: ordinary rain is below the largest-drop limit of about 10 m/s.
@export var fall_speed: float = 8.5
@export var fade_time: float = 12.0
@export var cloud_build_seconds: float = 45.0
@export var cloud_clear_seconds: float = 65.0
## Horizontal wind in metres/second (east/west, north/south).
@export var wind_direction: Vector2 = Vector2(2.5, 0.9)
@export var toggle_fog_during_rain: bool = true

# --- Indoor cover ("rain must never fall inside a roof/wall/stairs") ---
## While it rains, a ray straight up from the camera detects a roof/deck
## covering the player. Probe rays then measure how far the cover extends;
## the rain emission volume switches from the full box around the camera to a
## RING just outside the covered footprint, so drops only exist outside the
## roof — rain is still visible at every open side, but never indoors.
const COVER_CHECK_INTERVAL := 0.15
const COVER_RAY_LENGTH := 14.0
const COVER_MARGIN := 0.45      ## wind can blow drops sideways under the rim
const COVER_PROBE_RADII := [1.2, 2.4, 3.6]
## Outdoor cap probes: while NOT under a roof, these find nearby building
## roofs/decks so the box top can be lowered below them (drops must never
## spawn above a nearby house and rain through it, visible from outside).
const NEARBY_PROBE_DIRS := [
	Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0),
	Vector2(0.707, 0.707), Vector2(-0.707, 0.707), Vector2(0.707, -0.707), Vector2(-0.707, -0.707)]
const NEARBY_PROBE_RADII := [2.4, 5.0, 8.0]
const RING_SPAWN_ABOVE_CAMERA := 6.0  ## ring spawns this high: drops fall onto/outside the roof, never under it
var _covered := false
var _cover_timer := 0.0
var _cover_check_interval := COVER_CHECK_INTERVAL
var _cover_ring_radius := 4.0
var _last_ring_radius := -1.0  ## last radius actually pushed into the material
## Rain box top (emitter-local Y). Lowered below nearby roof undersides when
## the camera is outdoors next to a building, so drops never spawn above a
## roof and fall through it into the walls.
var _box_top := rain_area_size.y * 0.5

# --- Submerged camera (rain must not render underwater) ---
var _camera_submerged := false

# --- Impact splashes ("sparks") where rain hits solid surfaces ---
@export var splash_enabled: bool = true
@export var splash_pool_size: int = 16
@export var splashes_per_second: float = 28.0   # scaled by current rain intensity
@export var splash_particle_count: int = 7
@export var splash_scan_radius: float = 11.0    # only spawn splashes reasonably close to camera
## Splashes are biased toward the camera's forward cone (where the raft,
## roof and deck are on screen) so rain visibly pounds the surfaces the
## player is looking at instead of scattering across empty ocean.
@export var forward_bias: float = 0.75
@export var forward_cone_radius: float = 4.5
## Also spawn (fainter, rarer) ripple splashes on open water, not just structures.
@export var water_splash_enabled: bool = true

# --- Audio (optional — assign your own .ogg/.wav in the Inspector) ---
@export var rain_sound: AudioStream = preload("res://audio/contact/rain_loop.wav")
@export_range(-40.0, 0.0) var rain_volume_db := -12.0
@export var thunder_sounds: Array[AudioStream] = []
@export var enable_lightning: bool = true
@export var lightning_chance_per_check: float = 0.12

var _player: Node3D = null
var _camera: Camera3D = null
var _sky3d: Node = null
var _sky: Node = null
var _env: Environment = null
var _ocean: Node = null

var _particles: GPUParticles3D = null
var _rain_mat: ShaderMaterial = null
var _splash_mat: ShaderMaterial = null
var _mask_boxes := PackedVector4Array()
var _mask_levels := PackedVector4Array()
var _mask_raft: Node3D
const ROOF_MAP_SIZE := 256
const ROOF_CELL := 0.25
var _roof_image: Image
var _roof_texture: ImageTexture
var _shelter_signature := -1
var _rain_process_mat: ParticleProcessMaterial = null
var _audio: AudioStreamPlayer = null
var _thunder_audio: AudioStreamPlayer = null
var _overlay: ColorRect = null
var _flash: ColorRect = null

var _splash_pool: Array[GPUParticles3D] = []
var _splash_index: int = 0
var _splash_accum: float = 0.0

var _schedule_timer: Timer = null
var _lightning_timer: Timer = null

var _is_raining: bool = false
var _intensity: float = 0.0
var _target_intensity: float = 0.0
var _rain_remaining: float = 0.0
var _cloud_cover := 0.0
var _front_remaining := 0.0
var _pending_duration := 0.0
var _weather_time := 0.0
var _cloud_offset := Vector2.ZERO
var _sea_response := 0.0
## Extra wind of a called storm.
var gale := 1.0
var _wind_tick := 0.0

var _orig_fog_density: float = -1.0
var _orig_ambient_energy: float = -1.0
var _orig_wave_height: float = -1.0


func _ready() -> void:
	add_to_group("rain_system")
	# Rain is an occasional weather event, so keep its particle and ray-query
	# budget conservative on mobile without removing the effect.
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		particle_amount = mini(particle_amount, 1000 if GameSettings.quality != 1 else 650)
		splash_pool_size = mini(splash_pool_size, 8)
		splash_particle_count = mini(splash_particle_count, 5)
		splashes_per_second = minf(splashes_per_second, 10.0)
		_cover_check_interval = 0.4
	_find_refs()
	if GameSettings.mobile_effects_profile():
		toggle_fog_during_rain = false
		_disable_mobile_fog()
	_build_particles()
	_build_splash_pool()
	_build_audio()
	_build_overlay()
	var wet_visual := preload("res://scripts/rain_exposure.gd").new()
	wet_visual.name = "WetSurvivorRain"
	wet_visual.actor = _player
	add_child(wet_visual)

	_schedule_timer = Timer.new()
	_schedule_timer.wait_time = 2.0;_schedule_timer.autostart = true
	add_child(_schedule_timer)
	_schedule_timer.timeout.connect(_on_schedule_timeout)
	_queue_next_check()
	if Inventory.loaded_meta.get("weather", null) is Dictionary:
		restore_weather_state(Inventory.loaded_meta["weather"])

func save_weather_state() -> Dictionary:
	return {"raining": _is_raining, "remaining": _rain_remaining,
		"next_rain_in": _next_rain-game_day(),
		"cloud_cover": _cloud_cover, "front_remaining": _front_remaining,
		"pending_duration": _pending_duration, "intensity": _intensity,
		"cloud_x": _cloud_offset.x, "cloud_z": _cloud_offset.y, "gale": gale}

func _weather_number(state: Dictionary, key: String, fallback: float, lower: float, upper: float) -> float:
	var value: Variant = state.get(key,fallback)
	if not (value is float or value is int) or not is_finite(float(value)):return fallback
	return clampf(float(value),lower,upper)

func restore_weather_state(state: Dictionary) -> void:
	stop_rain()
	var remaining := _weather_number(state,"remaining",0.0,0.0,600.0)
	if state.get("raining",false)==true and remaining>0.0:start_rain(remaining)
	_cloud_cover = _weather_number(state,"cloud_cover",1.0 if _is_raining else 0.0,0.0,1.0)
	_intensity = _weather_number(state,"intensity",1.0 if _is_raining else 0.0,0.0,1.0)
	_front_remaining = _weather_number(state,"front_remaining",0.0,0.0,120.0)
	_pending_duration = _weather_number(state,"pending_duration",0.0,0.0,600.0)
	if _is_raining or _pending_duration<=0.0:_front_remaining=0.0;_pending_duration=0.0
	gale = _weather_number(state,"gale",1.0,1.0,2.4) if _is_raining else 1.0
	_cloud_offset = Vector2(_weather_number(state,"cloud_x",0.0,-10000.0,10000.0),_weather_number(state,"cloud_z",0.0,-10000.0,10000.0))
	# Saves from before the dry days simply begin a new dry spell.
	if state.has("next_rain_in"):_next_rain = game_day()+_weather_number(state,"next_rain_in",1.0,0.0,2.0)
	else:_queue_next_check()

func approach_rain(duration_seconds: float) -> void:
	if _is_raining or _pending_duration>0.0:return
	_cache_environment_originals()
	_pending_duration = clampf(duration_seconds,1.0,600.0)
	_front_remaining = maxf(cloud_build_seconds,1.0)

func sky_storm_strength() -> float:
	return smoothstep(0.0,1.0,_cloud_cover)

func wind_velocity() -> Vector2:
	var gust := 1.0+sin(_weather_time*.14)*.12+sin(_weather_time*.047)*.08
	return wind_direction * lerpf(.55,1.0,sky_storm_strength()) * gust * gale

func _update_weather(delta: float) -> void:
	_weather_time += delta
	RenderingServer.global_shader_parameter_set("world_wind",wind_velocity())
	if _pending_duration>0.0:
		_front_remaining = maxf(0.0,_front_remaining-delta)
		if _front_remaining<=0.0:start_rain(_pending_duration)
	var storm := _is_raining or _pending_duration>0.0
	var seconds := cloud_build_seconds if storm else cloud_clear_seconds
	_cloud_cover = move_toward(_cloud_cover,1.0 if storm else 0.0,delta/maxf(seconds,1.0))
	_cloud_offset += wind_velocity()*delta/6000.0
	_sea_response = move_toward(_sea_response,sky_storm_strength(),delta/30.0)
	_wind_tick += delta
	if _wind_tick>=.25 and _rain_process_mat!=null:
		_wind_tick=0.0
		var wind := wind_velocity()
		var velocity := Vector3(wind.x,-fall_speed,wind.y)
		_rain_process_mat.direction=velocity.normalized()
		_rain_process_mat.initial_velocity_min=velocity.length()*.78
		_rain_process_mat.initial_velocity_max=velocity.length()*1.05


func _find_refs() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _player != null and (_camera == null or not is_instance_valid(_camera)):
		_camera = _player.get_node_or_null("CamPivot/SpringArm3D/Camera3D")
	if _sky3d == null:
		var scene := get_tree().current_scene
		if scene != null:
			_sky3d = scene.get_node_or_null("Sky3D")
			_ocean = scene.get_node_or_null("Ocean")
	if _ocean == null:
		_ocean = get_tree().get_first_node_in_group("ocean")
	if _sky3d != null:
		_sky = _sky3d.get("sky")
		_env = _sky3d.get("environment") as Environment


# ============================================================
# BUILD: falling rain — thin stretched streaks oriented along the actual
# fall direction (wind + gravity), not just camera-facing sprites. This is
# the single biggest visual upgrade: real rain reads as diagonal lines that
# match the wind, not vertical confetti.
# ============================================================
func _build_particles() -> void:
	_particles = GPUParticles3D.new()
	_particles.name = "RainParticles"
	_particles.amount = particle_amount
	_particles.lifetime = maxf(rain_area_size.y / fall_speed, 0.5)
	_particles.emitting = false
	# World-space drops: streaks fall straight down in the world while the
	# emitter (this node) follows the camera — rain never slides with view
	# rotation and the cover ring below stays anchored in the world.
	_particles.local_coords = false
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_particles.visibility_aabb = AABB(-rain_area_size, rain_area_size * 2.0)
	_particles.position.y = rain_area_size.y * 0.5

	var mat := ParticleProcessMaterial.new()
	var fall_dir := Vector3(wind_direction.x, -fall_speed, wind_direction.y).normalized()
	mat.direction = fall_dir
	mat.spread = 4.0
	mat.gravity = Vector3.ZERO
	mat.initial_velocity_min = fall_speed * 0.78
	mat.initial_velocity_max = fall_speed * 1.05
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	# Rain enters from above. Filling the whole volume also spawns drops below
	# water and wastes most of the budget before a drop reaches the view.
	mat.emission_box_extents = Vector3(rain_area_size.x * 0.5, 0.2, rain_area_size.z * 0.5)
	mat.scale_min = 0.85
	mat.scale_max = 1.3
	# THE KEY LINE for a real "streak" look: orient each quad's long axis
	# along its actual velocity (wind + fall) instead of leaving it flat.
	mat.set("particle_flag_align_y_to_velocity", true)
	_particles.process_material = mat
	_rain_process_mat = mat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.008, clampf(fall_speed * 0.020, 0.12, 0.24))
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = preload("res://shaders/rain_sheltered.gdshader")
	quad.material = _rain_mat
	_particles.draw_pass_1 = quad

	add_child(_particles)


# ============================================================
# BUILD: splash/spark impact pool — small one-shot bursts fired wherever a
# raycast finds a raindrop hitting the raft, a roof, a wall top, stairs,
# a door, or a window. Pooled and reused so performance stays flat no
# matter how long it rains (no growing node count).
# ============================================================
func _build_splash_pool() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	# The old unmasked splash droplets bounced up, then fell through ceilings.
	# Share streak shelter clipping while retaining small camera-facing splashes.
	_splash_mat = ShaderMaterial.new()
	_splash_mat.shader = preload("res://shaders/rain_sheltered.gdshader")
	_splash_mat.set_shader_parameter("intensity", 1.0)
	_splash_mat.set_shader_parameter("drop_color", Color(0.24, 0.48, 0.72))
	_splash_mat.set_shader_parameter("drop_opacity", 0.65)
	_splash_mat.set_shader_parameter("align_to_velocity", false)
	quad.material = _splash_mat

	for i in splash_pool_size:
		var p := GPUParticles3D.new()
		p.name = "Splash%d" % i
		p.amount = splash_particle_count
		p.lifetime = 0.45
		p.one_shot = true
		p.explosiveness = 0.95
		p.emitting = false
		# World-space: once fired, these must NOT follow RainSystem's own
		# per-frame repositioning onto the camera.
		p.local_coords = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.draw_pass_1 = quad

		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 55.0
		pm.gravity = Vector3(0, -9.0, 0)
		pm.initial_velocity_min = 1.0
		pm.initial_velocity_max = 2.2
		pm.scale_min = 0.6
		pm.scale_max = 1.2
		pm.damping_min = 1.0
		pm.damping_max = 2.2
		p.process_material = pm

		add_child(p)
		_splash_pool.append(p)


func _build_audio() -> void:
	_audio = AudioStreamPlayer.new()
	_audio.name = "RainAudio"
	_audio.stream = rain_sound
	if _audio.stream is AudioStreamWAV:
		var looping := _audio.stream.duplicate() as AudioStreamWAV
		looping.loop_mode = AudioStreamWAV.LOOP_FORWARD
		looping.loop_end = int(looping.get_length() * looping.mix_rate)
		_audio.stream = looping
	_audio.volume_db = -80.0
	add_child(_audio)

	_thunder_audio = AudioStreamPlayer.new()
	_thunder_audio.name = "ThunderAudio"
	add_child(_thunder_audio)
	# Lightning used to flash in silence because no scene assigned thunder.
	if thunder_sounds.is_empty():
		thunder_sounds = [load("res://audio/thunder_near.wav"), load("res://audio/thunder_far.wav")]

	if enable_lightning:
		_lightning_timer = Timer.new()
		_lightning_timer.wait_time = 6.0
		_lightning_timer.one_shot = false
		add_child(_lightning_timer)
		_lightning_timer.timeout.connect(_maybe_lightning)


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RainOverlay"
	layer.layer = 15
	get_tree().current_scene.add_child.call_deferred(layer)

	_overlay = ColorRect.new()
	_overlay.color = Color(0.55, 0.65, 0.75, 0.0)
	var wet_lens := ShaderMaterial.new()
	wet_lens.shader = preload("res://shaders/rain_lens.gdshader")
	_overlay.material = wet_lens
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.call_deferred("add_child", _overlay)

	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.call_deferred("add_child", _flash)


# ============================================================
# SCHEDULING
# ============================================================
func _queue_next_check() -> void:
	_next_rain = game_day()+float(randi_range(1,2))

## Days on the game's calendar, with the hour as the fraction.
func game_day() -> float:
	var clock := get_node_or_null("/root/Main/Sky3D/TimeOfDay")
	if clock==null and is_inside_tree() and get_tree().current_scene!=null: clock = get_tree().current_scene.get_node_or_null("Sky3D/TimeOfDay")
	if clock==null: return 0.0
	var date := Time.get_unix_time_from_datetime_dict({"year":int(clock.get("year")),"month":int(clock.get("month")),"day":int(clock.get("day")),"hour":0,"minute":0,"second":0})/86400.0
	return floorf(date)+float(clock.get("current_time"))/24.0


func _on_schedule_timeout() -> void:
	if _is_raining or _pending_duration>0.0: return
	var today := game_day()
	# A calendar that was set to another date starts the count again.
	if _next_rain<0.0 or _next_rain-today>2.01 or today-_next_rain>30.0: _queue_next_check()
	elif today>=_next_rain:
		approach_rain(randf_range(min_duration_minutes, max_duration_minutes) * 60.0)


# ============================================================
# PUBLIC CONTROL
# ============================================================
func start_rain(duration_seconds: float) -> void:
	_pending_duration=0.0
	_front_remaining=0.0
	_find_refs()
	if _is_raining:
		_rain_remaining = maxf(_rain_remaining, duration_seconds)
		return
	_is_raining = true
	_rain_remaining = maxf(0.0, duration_seconds)
	_target_intensity = 1.0
	# Re-evaluate cover immediately so a rain that starts while the player is
	# already indoors begins in ring mode (no indoor spray on the first frames).
	_cover_timer = 0.0
	_update_cover_state(0.0)
	if not _camera_submerged:
		_particles.emitting = true
	if rain_sound != null:
		_audio.play()
	if _lightning_timer != null:
		_lightning_timer.start()
	_cache_environment_originals()
	if GameSettings.mobile_effects_profile():
		_disable_mobile_fog()
	elif toggle_fog_during_rain and _sky != null:
		_sky.set("fog_visible", true)


func _disable_mobile_fog() -> void:
	if _sky != null:
		_sky.set("fog_visible",false)
		_sky.set("fog_density",0.0)
	if _sky3d != null:_sky3d.set("fog_enabled",false)
	var sea := get_tree().get_first_node_in_group("ocean") if is_inside_tree() else null
	var underwater := sea != null and sea.has_method("is_camera_underwater") and bool(sea.call("is_camera_underwater"))
	if _env != null and not underwater:
		_env.volumetric_fog_enabled = false   # the light far haze is ocean_atmosphere.gd's


## Weather ordered from the lab console: "clear", "rain" or "storm".
func set_weather(kind: String) -> void:
	if kind=="clear":
		stop_rain()
		_queue_next_check()
		return
	start_rain(300.0)
	_rain_remaining = 300.0
	_cloud_cover = 1.0
	gale = 2.4 if kind=="storm" else 1.0

func stop_rain() -> void:
	gale = 1.0
	_pending_duration=0.0
	_front_remaining=0.0
	_is_raining = false
	_rain_remaining = 0.0
	_target_intensity = 0.0
	if _lightning_timer != null:
		_lightning_timer.stop()


func is_raining() -> bool:
	return _is_raining


func _cache_environment_originals() -> void:
	if _sky != null and _orig_fog_density < 0.0:
		_orig_fog_density = float(_sky.get("fog_density"))
	if _env != null and _orig_ambient_energy < 0.0:
		_orig_ambient_energy = _env.ambient_light_energy
	if _ocean != null and _orig_wave_height < 0.0:
		_orig_wave_height = float(_ocean.get("wave_height"))


func _process(delta: float) -> void:
	_update_weather(delta)
	_follow_player()
	_update_cover_state(delta)
	if is_instance_valid(_mask_raft):
		_set_shelter_parameter("world_to_raft",_mask_raft.global_transform.affine_inverse())
	_update_submerged_state()
	_update_intensity(delta)
	_process_splashes(delta)
	if _is_raining:
		_rain_remaining = maxf(0.0, _rain_remaining - delta)
		if _rain_remaining <= 0.0:
			stop_rain()
			_queue_next_check()
	# Rain only renders while its alpha is visible and the camera is ABOVE
	# the water surface (no drops swirling around underwater). Gating on
	# _intensity (not _is_raining) preserves the smooth 4 s fade-out.
	var should_emit := _intensity > 0.01 and not _camera_submerged
	if _particles.emitting != should_emit:
		_particles.emitting = should_emit
	if not _is_raining and _intensity <= 0.001:
		if toggle_fog_during_rain and _sky != null and _orig_fog_density >= 0.0:
			_sky.set("fog_visible", false)
			_sky.set("fog_density", _orig_fog_density)

# ============================================================
# INDOOR COVER — the core "no rain inside the roof" logic.
# A vertical ray from the camera finds a roof/deck above the player; probe
# rays walking outward measure the covered extent; the rain emission becomes
# a ring hugging just outside that extent. When the cover disappears (player
# walks out or the ray misses) the full box volume is restored.
# ============================================================
func _update_cover_state(delta: float) -> void:
	_cover_timer -= delta
	if _cover_timer > 0.0:
		return
	_cover_timer = _cover_check_interval
	if not _is_raining and _intensity <= 0.01:
		# No rain: skip the raycasts entirely, and make sure the emitter is
		# back in full-box mode for the next downpour.
		if _covered or absf(_box_top - rain_area_size.y * 0.5) > 0.01:
			_covered = false
			_box_top = rain_area_size.y * 0.5
			_apply_cover_mode()
		return
	_refresh_shelter_masks()
	var was := _covered
	var was_top := _box_top
	_covered = false
	_box_top = rain_area_size.y * 0.5
	if _camera != null and is_instance_valid(_camera):
		_covered = _measure_cover()
	if _covered != was or absf(_box_top - was_top) > 0.5 \
			or (_covered and absf(_cover_ring_radius - _last_ring_radius) > 0.5):
		_apply_cover_mode()

## True when the hit is a horizontal-ish face on a BUILDING piece (the
## "build_surface" group). Terrain/palms never count as shelter.
func _is_cover_hit(hit: Dictionary) -> bool:
	if hit.is_empty() or absf((hit["normal"] as Vector3).y) < 0.5:
		return false
	var col: Object = hit.get("collider")
	return col is Node and (col as Node).is_in_group("build_surface")

func _measure_cover() -> bool:
	var space := get_world_3d().direct_space_state
	var cam := _camera.global_position
	var exclude: Array[RID] = []
	if _player != null and is_instance_valid(_player):
		exclude.append(_player.get_rid())

	# 1) Is the camera itself under a roof/deck? The ray hits the UNDERSIDE of
	#    the slab, whose reported face normal may point down (true geometric
	#    normal) or up (backend-flipped toward the ray) — accept either, and
	#    reject only near-vertical faces (wall sides, which can never shelter).
	var q := PhysicsRayQueryParameters3D.create(
		cam + Vector3(0.0, 0.3, 0.0),
		cam + Vector3(0.0, COVER_RAY_LENGTH, 0.0))
	q.collision_mask = 1
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	if _is_cover_hit(hit):
		# How far does the cover extend? Walk 4 axis directions outward; stop
		# at the first radius whose upward ray misses (open sky = rim found).
		var inner := INF
		for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			var extent := 0.0
			for r in COVER_PROBE_RADII:
				var p := cam + Vector3(dir.x * r, 0.3, dir.y * r)
				var pq := PhysicsRayQueryParameters3D.create(
					p, p + Vector3(0.0, COVER_RAY_LENGTH, 0.0))
				pq.collision_mask = 1
				pq.exclude = exclude
				if not _is_cover_hit(space.intersect_ray(pq)):
					break
				extent = r
			inner = minf(inner, extent)
		# Wind margin: gusts push drops sideways as they fall, so the ring starts
		# OUTSIDE the measured footprint (a larger radius = farther out), never
		# under the roof rim.
		_cover_ring_radius = clampf(inner + COVER_MARGIN, 2.0, 12.0)
		return true

	# 2) Outdoors but next to a building: find the LOWEST roof/deck above the
	#    camera and cap the rain box top just below it. Without this, drops
	#    spawning above a nearby house would fall through the roof into the
	#    walls — visible indoors through doors/windows from outside.
	var lowest := -1.0
	for dir in NEARBY_PROBE_DIRS:
		for r in NEARBY_PROBE_RADII:
			var p := cam + Vector3(dir.x * r, 0.3, dir.y * r)
			var pq := PhysicsRayQueryParameters3D.create(
				p, p + Vector3(0.0, COVER_RAY_LENGTH, 0.0))
			pq.collision_mask = 1
			pq.exclude = exclude
			var ph := space.intersect_ray(pq)
			if _is_cover_hit(ph):
				var hy := (ph["position"] as Vector3).y
				if hy > cam.y + 1.0 and (lowest < 0.0 or hy < lowest):
					lowest = hy
	if lowest > 0.0:
		# Spawn at least a little below the roof underside (wind slant + margin).
		_box_top = clampf(lowest - 0.35 - global_position.y, 1.2, rain_area_size.y * 0.5)
	return false

func _apply_cover_mode() -> void:
	if _rain_process_mat == null or _particles == null:
		return
	_particles.restart()
	_last_ring_radius = _cover_ring_radius if _covered else -1.0
	if _covered:
		# Covered: emit ONLY in a ring outside the covered footprint, raised
		# above roof level — drops fall onto the roof top and around the
		# shelter (visible at every open side) but never spawn under the roof,
		# so nothing can appear indoors.
		_rain_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		_rain_process_mat.emission_ring_axis = Vector3.UP
		_rain_process_mat.emission_ring_height = 0.4
		_rain_process_mat.emission_ring_radius = _cover_ring_radius + 2.8
		_rain_process_mat.emission_ring_inner_radius = _cover_ring_radius
		var ring_particle_amount: int = mini(particle_amount + 500, particle_amount * 2)
		if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
			ring_particle_amount = particle_amount
		_particles.amount = ring_particle_amount
		_particles.position = Vector3(0.0, RING_SPAWN_ABOVE_CAMERA, 0.0)
	else:
		# Outdoors: a thin incoming layer, capped below nearby roof undersides.
		# Every particle traverses the visible air rather than starting under water.
		_rain_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		_rain_process_mat.emission_box_extents = Vector3(
			rain_area_size.x * 0.5,
			0.2,
			rain_area_size.z * 0.5)
		_particles.position = Vector3(0.0, _box_top, 0.0)
		_particles.amount = particle_amount

# ============================================================
# SUBMERGED CAMERA — while the camera is below the wave surface, no rain is
# emitted at all (and splash raycasts are skipped). Hysteresis stops the
# state from flickering while bobbing at the surface.
# ============================================================
func _below_ground() -> bool:
	if _player == null or not is_instance_valid(_player): return false
	var land := _player.get_node_or_null("LandBuilder")
	return land != null and land.underground != null and bool(land.underground.inside)

func _update_submerged_state() -> void:
	var was := _camera_submerged
	if _below_ground():
		_camera_submerged = true        # no drop reaches a bunker or the laboratory
	elif _camera == null or not is_instance_valid(_camera) \
			or _ocean == null or not is_instance_valid(_ocean):
		_camera_submerged = false
	else:
		var water_y := float(_ocean.call("get_height", _camera.global_position))
		var depth := water_y - _camera.global_position.y
		if _camera_submerged:
			_camera_submerged = depth > -0.05
		else:
			_camera_submerged = depth > 0.12
	# Entering the water: clear already-falling drops so no streak lingers
	# underwater for the tail of their lifetime.
	if _camera_submerged and not was and _particles != null:
		_particles.restart()
		_particles.emitting = false


func _follow_player() -> void:
	if _camera == null or not is_instance_valid(_camera):
		_find_refs()
		return
	global_position = _camera.global_position


func _update_intensity(delta: float) -> void:
	if fade_time <= 0.001:
		_intensity = _target_intensity
	else:
		_intensity = move_toward(_intensity, _target_intensity, delta / fade_time)

	var daylight := 1.0
	if _sky!=null:
		var sun_transform: Transform3D=_sky.get("_sun_transform")
		daylight=smoothstep(-.12,.15,sun_transform.origin.y)
	var rain_light := lerpf(.14,.92,daylight)
	if _splash_mat!=null:_splash_mat.set_shader_parameter("rain_light",rain_light)
	if _rain_mat != null:
		_rain_mat.set_shader_parameter("rain_light",rain_light)
		_rain_mat.set_shader_parameter("intensity",_intensity)
		_particles.amount_ratio=clampf(_intensity,0.03,1.0)

	if rain_sound != null:
		var shelter_db := -40.0 if _below_ground() else -8.0 if _covered else 0.0
		_audio.volume_db = move_toward(_audio.volume_db, linear_to_db(maxf(db_to_linear(rain_volume_db+shelter_db) * _intensity, 0.0001)),delta*24.0)

	if GameSettings.mobile_effects_profile():
		_disable_mobile_fog()
	elif _sky != null and _orig_fog_density >= 0.0:
		_sky.set("fog_density", lerpf(_orig_fog_density, _orig_fog_density + 0.01, _intensity))
	# OceanAtmosphere owns sky lighting when present, using this same intensity.
	var scene_root := get_tree().current_scene
	# current_scene is briefly null while the game changes scenes.
	var atmosphere := scene_root.get_node_or_null("OceanAtmosphere") if scene_root != null else null
	if atmosphere == null and _env != null and _orig_ambient_energy >= 0.0:
		_env.ambient_light_energy = lerpf(_orig_ambient_energy, _orig_ambient_energy * 0.7, _intensity)
	if _ocean != null and _orig_wave_height >= 0.0:
		_ocean.set("wave_height", lerpf(_orig_wave_height, _orig_wave_height * 1.18, _sea_response))

	if _overlay != null:
		_overlay.color.a = 1.0
		_overlay.material.set_shader_parameter("exposure", _intensity if not _covered and not _camera_submerged else 0.0)
		_overlay.material.set_shader_parameter("light_level",rain_light)

	if _flash != null and _flash.color.a > 0.0:
		_flash.color.a = maxf(_flash.color.a - delta * 2.0, 0.0)


# ============================================================
# IMPACT SPLASHES — periodically raycast down at random points near the
# camera; wherever a drop would land, fire a pooled splash burst. Hits on
# structures (raft/foundation/wall/roof/stairs/door/window, physics layer
# "Structures") get a brighter, faster burst; open water gets a softer one.
# ============================================================
func _process_splashes(delta: float) -> void:
	if not splash_enabled or _splash_pool.is_empty() or not _is_raining \
			or _intensity <= 0.05 or _camera == null:
		return
	if _camera_submerged:
		return  # no splashes while the camera is underwater
	# Never catch up a backlog of raycasts after a slow frame or app resume.
	# A single splash per rendered frame is visually enough and puts a hard cap
	# on the worst-case work this cosmetic effect can trigger.
	_splash_accum = minf(_splash_accum + delta * splashes_per_second * _intensity, 1.0)
	if _splash_accum >= 1.0:
		_splash_accum -= 1.0
		_spawn_one_splash()


func _spawn_one_splash() -> void:
	var cam_pos := _camera.global_position
	# Bias sample points into the camera's forward cone — the raft/roof/surface
	# fill the middle of the screen, so most rain should visibly pound those
	# surfaces; the remaining samples scatter wider for ambient rain everywhere.
	var fwd := -_camera.global_transform.basis.z
	fwd.y = 0.0
	var fwd_n := fwd.normalized()
	var right := Vector3(-fwd_n.z, 0.0, fwd_n.x)
	var x: float
	var z: float
	if fwd_n.length() > 0.01 and randf() < forward_bias:
		var f_dist := sqrt(randf()) * forward_cone_radius
		var f_angle := randf_range(-1.0, 1.0)  # ~ +-57 degrees wide
		x = cam_pos.x + fwd_n.x * f_dist + right.x * f_angle * f_dist
		z = cam_pos.z + fwd_n.z * f_dist + right.z * f_angle * f_dist
	else:
		var angle := randf() * TAU
		var dist := sqrt(randf()) * splash_scan_radius
		x = cam_pos.x + cos(angle) * dist
		z = cam_pos.z + sin(angle) * dist

	var space_state := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(x, cam_pos.y + 14.0, z),
		Vector3(x, cam_pos.y - 20.0, z))
	# Layer 1 = Structures (raft, foundations, walls, roofs, stairs, doors,
	# windows) per the project's physics layer map — never debris (layer 2).
	q.collision_mask = 1
	var hit := space_state.intersect_ray(q)

	if hit:
		if rain_visible_at(hit.position + Vector3.UP * 0.12): _fire_splash(hit.position, true)
		return

	if water_splash_enabled and _ocean != null:
		var water_y := float(_ocean.call("get_height", Vector3(x, 0.0, z)))
		var point := Vector3(x, water_y, z)
		if rain_visible_at(point + Vector3.UP * 0.12): _fire_splash(point, false)


func _fire_splash(pos: Vector3, on_structure: bool) -> void:
	if _splash_pool.is_empty():
		return
	var p: GPUParticles3D = _splash_pool[_splash_index]
	_splash_index = (_splash_index + 1) % _splash_pool.size()
	p.global_position = pos + Vector3(0, 0.02, 0)
	var pm := p.process_material as ParticleProcessMaterial
	if pm != null:
		if on_structure:
			# Rain pounding wood/roof reads better with a slightly stronger,
			# denser burst — this is the "drop hitting the surface" moment.
			pm.initial_velocity_min = 1.4
			pm.initial_velocity_max = 2.8
			p.amount = splash_particle_count + 2
		else:
			# Softer, sparser ripple on open water — rain already animates
			# the ocean surface, this is just a subtle accent.
			pm.initial_velocity_min = 0.5
			pm.initial_velocity_max = 1.0
			p.amount = maxi(splash_particle_count >> 1, 3)
	p.restart()
	p.emitting = true


func _maybe_lightning() -> void:
	if not _is_raining or not enable_lightning:
		return
	if randf() > lightning_chance_per_check:
		return
	if _flash != null:
		_flash.color.a = 0.5
	if thunder_sounds.size() > 0:
		_thunder_audio.stream = thunder_sounds.pick_random()
		_thunder_audio.volume_db = randf_range(-6.0, 2.0)
		await get_tree().create_timer(randf_range(0.3, 1.4)).timeout
		_thunder_audio.play()


# ============================================================
# DEV DEBUG KEY — F11 instantly toggles rain on/off for testing.
# ============================================================
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_F11:
		if _is_raining:
			stop_rain()
		else:
			start_rain(120.0)

func _refresh_shelter_masks() -> void:
	_mask_raft = get_tree().get_first_node_in_group("raft") as Node3D
	if _mask_raft == null or _rain_mat == null:
		_mask_boxes.clear(); _mask_levels.clear(); _shelter_signature = -1
		_set_shelter_parameter("cover_count", 0)
		_set_shelter_parameter("roof_map_enabled", false)
		return
	var pieces := _mask_raft.get_node_or_null("BuiltPieces")
	if pieces == null: return
	var camera_local := _mask_raft.to_local(_camera.global_position) if is_instance_valid(_camera) else Vector3.ZERO
	# Rotation/raft bobbing do not change local roof geometry. Reuse the mask;
	# its 64m window only shifts after two metres of camera travel.
	var map_origin := Vector2(floorf(camera_local.x/2.0),floorf(camera_local.z/2.0))*2.0-Vector2.ONE*32.0
	var signature := hash([pieces.get_instance_id(), map_origin])
	for piece in pieces.get_children():
		if piece is Node3D and not piece.is_queued_for_deletion():
			signature = hash([signature, piece.get_instance_id(), piece.transform, piece.get_meta("geometry_revision", 0)])
	if signature == _shelter_signature:
		_set_shelter_parameter("cover_count", _mask_boxes.size())
		_set_shelter_parameter("roof_map_enabled", true)
		return
	_shelter_signature = signature
	_mask_boxes.clear(); _mask_levels.clear()
	_set_shelter_parameter("cover_count", 0)
	_set_shelter_parameter("roof_map_enabled", false)
	if _roof_image == null:_roof_image=Image.create(ROOF_MAP_SIZE,ROOF_MAP_SIZE,false,Image.FORMAT_RF)
	_roof_image.fill(Color(-1000.0,0,0))
	var candidates: Array[Dictionary] = []
	for piece in pieces.get_children():
		if not piece is Node3D or piece.is_queued_for_deletion(): continue
		# Godot may give repeated scene instances an @-name. Identify the actual
		# scene as well as legacy named nodes, so renamed ceilings still shelter.
		var kind: String=piece.scene_file_path.get_file().get_basename().to_pascal_case()
		if kind.is_empty():kind=str(piece.name)
		var roof: bool = kind.begins_with("Roof")
		var deck: bool = kind.begins_with("Foundation") and piece.position.y > 0.3
		var stair: bool = kind.begins_with("Stairs")
		var wall: bool = kind.begins_with("Wall") or kind.begins_with("Window") or kind.begins_with("Door") or kind.begins_with("HalfWall")
		if kind.begins_with("WallTorch"): continue
		if not roof and not deck and not stair and not wall: continue
		for col: CollisionShape3D in piece.find_children("*","CollisionShape3D",true,false):
			if col.disabled or not col.shape is BoxShape3D: continue
			if stair and col.name != "CollisionLanding": continue
			var xf: Transform3D = _mask_raft.global_transform.affine_inverse()*col.global_transform
			var half: Vector3 = col.shape.size*xf.basis.get_scale()*0.5
			var distance := Vector2(xf.origin.x-camera_local.x,xf.origin.z-camera_local.z).length_squared()
			if distance > 42.0*42.0: continue
			var yaw := xf.basis.get_euler().y
			var bottom := xf.origin.y-half.y-0.08 if wall else -30.0
			if not wall:_raster_roof(xf.origin,half,yaw,map_origin)
			candidates.append({"distance":distance + (800.0 if wall else 0.0),"box":Vector4(xf.origin.x,xf.origin.z,half.x+0.08,half.z+0.08),"level":Vector4(xf.origin.y+half.y+0.04,bottom,sin(yaw),cos(yaw))})
	candidates.sort_custom(func(a: Dictionary,b: Dictionary)->bool: return a.distance<b.distance)
	for index in mini(candidates.size(),64):
		_mask_boxes.append(candidates[index].box)
		_mask_levels.append(candidates[index].level)
	_set_shelter_parameter("cover_count",_mask_boxes.size())
	# Godot uniform arrays keep their fixed shader length.
	var boxes := _mask_boxes.duplicate(); boxes.resize(64)
	var levels := _mask_levels.duplicate(); levels.resize(64)
	_set_shelter_parameter("cover_boxes",boxes)
	_set_shelter_parameter("cover_levels",levels)
	_set_shelter_parameter("world_to_raft",_mask_raft.global_transform.affine_inverse())
	# Complete roof coverage supplements the 64 exact wall/panel boxes. Actual
	# cut collision panels keep stairwells open, regardless of house size.
	if _roof_texture == null:_roof_texture=ImageTexture.create_from_image(_roof_image)
	else:_roof_texture.update(_roof_image)
	_set_shelter_parameter("roof_heights",_roof_texture)
	_set_shelter_parameter("roof_map_origin",map_origin)
	_set_shelter_parameter("roof_map_span",ROOF_MAP_SIZE*ROOF_CELL)
	_set_shelter_parameter("roof_map_enabled",true)

func _raster_roof(at: Vector3, half: Vector3, yaw: float, map_origin: Vector2) -> void:
	var sine:=sin(yaw);var cosine:=cos(yaw)
	var extent:=Vector2(absf(cosine)*half.x+absf(sine)*half.z,absf(sine)*half.x+absf(cosine)*half.z)+Vector2.ONE*0.08
	var lower: Vector2i=Vector2i(((Vector2(at.x,at.z)-extent-map_origin)/ROOF_CELL).floor()).clamp(Vector2i.ZERO,Vector2i.ONE*(ROOF_MAP_SIZE-1))
	var upper: Vector2i=Vector2i(((Vector2(at.x,at.z)+extent-map_origin)/ROOF_CELL).ceil()).clamp(Vector2i.ZERO,Vector2i.ONE*(ROOF_MAP_SIZE-1))
	for z in range(lower.y,upper.y+1):
		for x in range(lower.x,upper.x+1):
			var offset:=map_origin+(Vector2(x,z)+Vector2.ONE*0.5)*ROOF_CELL-Vector2(at.x,at.z)
			var local:=Vector2(offset.x*cosine-offset.y*sine,offset.x*sine+offset.y*cosine)
			# Cover every intersected texel, including a rotated panel's rim.
			# A sub-texel weather margin keeps wind-driven drops outside the eaves;
			# it does not alter collision or the actual walking opening.
			var inset: float=ROOF_CELL*0.5*(absf(sine)+absf(cosine))
			if absf(local.x)<half.x+0.08+inset and absf(local.y)<half.z+0.08+inset:
				_roof_image.set_pixel(x,z,Color(maxf(_roof_image.get_pixel(x,z).r,at.y+half.y+0.04),0,0))

func _set_shelter_parameter(parameter: String, value: Variant) -> void:
	for material in [_rain_mat, _splash_mat]:
		if material != null: material.set_shader_parameter(parameter, value)

func rain_visible_at(world_point: Vector3) -> bool:
	# Mirrors the visual occluder for focused shelter checks.
	if not is_instance_valid(_mask_raft): return true
	var p := _mask_raft.to_local(world_point)
	if _roof_image != null:
		var origin: Vector2=_rain_mat.get_shader_parameter("roof_map_origin")
		var cell:=Vector2i(((Vector2(p.x,p.z)-origin)/ROOF_CELL).floor())
		if cell.x>=0 and cell.y>=0 and cell.x<ROOF_MAP_SIZE and cell.y<ROOF_MAP_SIZE and p.y<_roof_image.get_pixel(cell.x,cell.y).r:return false
	for index in _mask_boxes.size():
		var b := _mask_boxes[index]
		var l := _mask_levels[index]
		var dx := p.x-b.x
		var dz := p.z-b.y
		var local := Vector2(dx*l.w-dz*l.z,dx*l.z+dz*l.w)
		if p.y<l.x and p.y>l.y and absf(local.x)<b.z and absf(local.y)<b.w: return false
	return true
