extends Node
## Very quiet music under the sea and the wind: a calm piece now and then by
## day, a slower one at night, a low pulse while machines fight, a soft one
## under water. Long pauses in between; it steps back when somebody speaks.
const PIECES := {"day":"res://audio/music/calm_day.ogg","night":"res://audio/music/still_night.ogg","fight":"res://audio/music/iron_pulse.ogg","deep":"res://audio/music/deep_water.ogg"}
const LEVEL := {"day":-28.0,"night":-27.0,"fight":-25.0,"deep":-27.0}
const PAUSE := {"day":Vector2(70,150),"night":Vector2(35,90),"fight":Vector2(0,0),"deep":Vector2(20,60)}
var player: Node
var mood := ""
var _player := AudioStreamPlayer.new()
var _next := 45.0
var _look := 0.0
var _loading := ""
var _held := 0.0

func _ready() -> void:
	name = "QuietMusic";player = get_parent();add_child(_player);_player.volume_db = -60.0

func wanted() -> String:
	if player.get_node("RobotDirector").fighting(): return "fight"
	if player.get("is_swimming")==true and player.camera.global_position.y<-1.0: return "deep"
	var clock := player.get_tree().current_scene.find_child("TimeOfDay",true,false) if player.get_tree().current_scene!=null else null
	var hour := float(clock.get("current_time")) if clock!=null else 12.0
	return "night" if hour>=20.0 or hour<5.5 else "day"

func _process(delta: float) -> void:
	_next -= delta;_look -= delta;_held += delta
	if _look<=0.0:
		_look = 1.0;var now := wanted()
		if now!=mood and (_held>8.0 or now=="fight"):
			mood = now;_held = 0.0;_next = 1.5 if now=="fight" else minf(maxf(_next,6.0),30.0)
	var fits: bool = _player.playing and _player.get_meta("mood","")==mood
	var quiet: bool = player.get_node("CanvasLayer/CombatHUD").voices.speaking() or Stats.health<=0.0
	var goal: float = (LEVEL.get(mood,-60.0)-(9.0 if quiet else 0.0)) if fits else -60.0
	_player.volume_db = move_toward(_player.volume_db,goal,delta*(14.0 if goal<_player.volume_db else 7.0))
	if _player.playing and not fits and _player.volume_db<=-55.0: _player.stop()
	if not _player.playing and not mood.is_empty():
		if _loading.is_empty() and _next<2.0: _loading = mood;ResourceLoader.load_threaded_request(PIECES[mood])
		if not _loading.is_empty() and _next<=0.0:
			var state := ResourceLoader.load_threaded_get_status(PIECES[_loading])
			if state==ResourceLoader.THREAD_LOAD_LOADED:
				_player.stream = ResourceLoader.load_threaded_get(PIECES[_loading]);_player.set_meta("mood",_loading);_player.volume_db = -45.0;_player.play()
				var pause: Vector2 = PAUSE[_loading];_next = _player.stream.get_length()+lerpf(pause.x,pause.y,fmod(Time.get_ticks_msec()*.00137,1.0));_loading = ""
			elif state!=ResourceLoader.THREAD_LOAD_IN_PROGRESS: _loading = "";_next = 60.0
