extends AudioStreamPlayer

## Ocean waves, wind/leaf beds, the underwater bed and underwater filtering.
## One scene-owned bus feeds Master, preserving the existing volume/mute setting.
## Owner (2026-12-22): new ocean and underwater beds from
## tools/generate_water_audio.py replace the old recordings.
const OCEAN_STREAM: AudioStream = preload("res://audio/water/ocean_waves.ogg")
const UNDERWATER_STREAM: AudioStream = preload("res://audio/water/underwater_bed.ogg")
const OCEAN_LEVEL_DB := -37.0
const WIND_STREAM: AudioStreamWAV = preload("res://audio/sea_wind.wav")
const FOLIAGE_STREAM: AudioStreamWAV = preload("res://audio/foliage_rustle.wav")

var _wind: AudioStreamPlayer
var _foliage: AudioStreamPlayer
var _underwater: AudioStreamPlayer
var _low_pass: AudioEffectLowPassFilter
## Muffles every game sound (footsteps, tools, splashes, creatures) while the
## camera is underwater, not only the ambience bed.
var _master_low_pass: AudioEffectLowPassFilter
var _master_effect_index := -1
var _bus_name: StringName
var _ocean: Node3D
var _rain: Node
var _islands: Array[Node] = []
var _shore_mix := 0.0
var _under_mix := 0.0
var _context_timer := 0.0
var _elapsed := 0.0

func _ready() -> void:
	stream = OCEAN_STREAM
	var ogg := stream as AudioStreamOggVorbis
	if ogg != null:
		ogg.loop = true
	volume_db = OCEAN_LEVEL_DB
	_bus_name = StringName("OceanEnvironment_%d" % get_instance_id())
	AudioServer.add_bus()
	var bus_index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus_index, _bus_name)
	AudioServer.set_bus_send(bus_index, &"Master")
	_low_pass = AudioEffectLowPassFilter.new()
	_low_pass.cutoff_hz = 18000.0
	_low_pass.resonance = 0.1
	AudioServer.add_bus_effect(bus_index, _low_pass)
	bus = _bus_name
	_master_low_pass = AudioEffectLowPassFilter.new()
	_master_low_pass.cutoff_hz = 20000.0
	_master_low_pass.resonance = 0.15
	AudioServer.add_bus_effect(0, _master_low_pass)
	_master_effect_index = AudioServer.get_bus_effect_count(0) - 1
	AudioServer.set_bus_effect_enabled(0, _master_effect_index, false)
	_wind = _make_layer("SeaWind", WIND_STREAM, -32.0)
	_foliage = _make_layer("FoliageRustle", FOLIAGE_STREAM, -80.0)
	_underwater = _make_layer("UnderwaterBubbles",UNDERWATER_STREAM,-80.0)
	# The bed is already made to sound muffled; only the Master muffle applies.
	_underwater.bus = &"Master"
	_ocean = get_tree().get_first_node_in_group("ocean") as Node3D
	_islands = get_tree().get_nodes_in_group("island")
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		_rain = player.get_node_or_null("RainSystem")
		if _rain != null:
			var rain_audio := _rain.get_node_or_null("RainAudio") as AudioStreamPlayer
			if rain_audio != null:
				rain_audio.bus = _bus_name
	play()


func _make_layer(label: String, source: AudioStream, level: float) -> AudioStreamPlayer:
	var layer := AudioStreamPlayer.new()
	layer.name = label
	var looping := source.duplicate() as AudioStream
	if looping is AudioStreamWAV:
		var wav := looping as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	elif looping is AudioStreamOggVorbis:
		(looping as AudioStreamOggVorbis).loop = true
	layer.stream = looping
	layer.volume_db = level
	layer.bus = _bus_name
	add_child(layer)
	layer.play()
	return layer


func _process(delta: float) -> void:
	_elapsed += delta
	_context_timer -= delta
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if _context_timer <= 0.0:
		_context_timer = 0.15
		_shore_mix = shoreline_factor(camera.global_position)
	var depth := 0.0
	if is_instance_valid(_ocean):
		depth = float(_ocean.call("get_height", camera.global_position)) - camera.global_position.y
	var smoothing := 1.0 - exp(-delta * 3.0)
	_under_mix = lerpf(_under_mix, smoothstep(0.08, 0.85, depth), smoothing)
	var rain_amount := 0.0
	if is_instance_valid(_rain):
		rain_amount = maxf(clampf(float(_rain.get("_intensity")), 0.0, 1.0),float(_rain.call("sky_storm_strength"))*.7)
	var swell := sin(_elapsed * 0.48) * 0.7 + sin(_elapsed * 0.17 + 1.3) * 0.4
	volume_db = lerpf(volume_db, OCEAN_LEVEL_DB + _shore_mix * 5.0 + swell - _under_mix * 5.0, smoothing)
	_wind.volume_db = lerpf(_wind.volume_db, -32.0 + rain_amount * 5.0 - _under_mix * 20.0, smoothing)
	var leaf_target := linear_to_db(maxf(_shore_mix * (1.0 - _under_mix) * 0.018, 0.0001))
	_foliage.volume_db = lerpf(_foliage.volume_db, leaf_target, smoothing)
	# Fade amplitude so even shallow dives are audible; dB interpolation from
	# -80 kept most of the transition effectively silent on small speakers.
	_underwater.volume_db=linear_to_db(maxf(.30*_under_mix,.0001))
	_low_pass.cutoff_hz = lerpf(18000.0, 850.0, _under_mix)
	_set_master_muffle(_under_mix)


func _set_master_muffle(amount: float) -> void:
	if _master_low_pass == null or _master_effect_index < 0: return
	if _master_effect_index >= AudioServer.get_bus_effect_count(0) or AudioServer.get_bus_effect(0, _master_effect_index) != _master_low_pass: return
	var on := amount > 0.02
	if AudioServer.is_bus_effect_enabled(0, _master_effect_index) != on:
		AudioServer.set_bus_effect_enabled(0, _master_effect_index, on)
	_master_low_pass.cutoff_hz = lerpf(20000.0, 2400.0, amount)


func shoreline_factor(listener: Vector3) -> float:
	var nearest := INF
	for island in _islands:
		if is_instance_valid(island) and island is Node3D:
			var offset := listener - (island as Node3D).global_position
			nearest = minf(nearest, Vector2(offset.x, offset.z).length())
	return 1.0 - smoothstep(20.0, 65.0, nearest)


func stop_environment() -> void:
	set_process(false)
	_remove_master_muffle()
	stop()
	if is_instance_valid(_wind):
		_wind.stop()
	if is_instance_valid(_foliage):
		_foliage.stop()
	if is_instance_valid(_underwater):
		_underwater.stop()
	if is_instance_valid(_rain):
		var rain_audio := _rain.get_node_or_null("RainAudio") as AudioStreamPlayer
		if rain_audio != null:
			rain_audio.stop()
			rain_audio.bus = &"Master"


func _remove_master_muffle() -> void:
	if _master_low_pass == null: return
	for index in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
		if AudioServer.get_bus_effect(0, index) == _master_low_pass:
			AudioServer.remove_bus_effect(0, index)
	_master_low_pass = null
	_master_effect_index = -1


func _exit_tree() -> void:
	stop_environment()
	var bus_index := AudioServer.get_bus_index(_bus_name)
	if bus_index > 0:
		AudioServer.remove_bus(bus_index)
