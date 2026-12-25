extends Node
## Speech. Finds the clip for a line (made by tools/generate_voices.py), loads
## it on a worker thread long before it is needed, plays it, turns the rest of
## the game down a little meanwhile, and says how open the mouth is.
const FOLDER := "res://audio/voice/"
const FPS := 15.0
const DUCK := -5.0             # how far everything else goes down, in dB
const LOUD := 4.0
var who := ""
var _player: AudioStreamPlayer
var _env := ""
var _want := ""                # clip that should start as soon as it is loaded
var _wait := 0.0
var _asked := {}               # key -> true while the loader works on it
var _ready_clips := {}         # key -> AudioStream, the last few
var _duck := 0.0
static var _index: Dictionary = {}

var hush := 0.0                # deeper while NOVA listens (nova_mic.gd)
func _init() -> void: name = "Voices"
func _ready() -> void:
	_player = AudioStreamPlayer.new();_player.name = "Speech";add_child(_player)
	index()
static func index() -> Dictionary:
	if _index.is_empty() and ResourceLoader.exists(FOLDER+"index.json"):
		var found := load(FOLDER+"index.json") as JSON
		if found!=null and found.data is Dictionary: _index = found.data
	return _index

## The clip of a line. A line finished at run time ("Not yet. " + what is
## missing) speaks as many of its first sentences as there is a clip for.
static func find(speaker: String, text: String) -> String:
	var rest := text.strip_edges()
	while not rest.is_empty():
		var key := (speaker+"|"+rest).sha1_text().left(12)
		if index().has(key): return key
		var cut := rest.trim_suffix(".").rfind(". ")
		if cut<0: return ""
		rest = rest.left(cut+1)
	return ""
static func length(key: String) -> float: return float(index()[key][0]) if index().has(key) else 0.0
static func on() -> bool: return GameSettings.voices and GameSettings.volume>0.0

func prepare(key: String) -> void:
	if key.is_empty() or not on() or _ready_clips.has(key) or _asked.has(key): return
	if ResourceLoader.exists(FOLDER+key+".ogg") and ResourceLoader.load_threaded_request(FOLDER+key+".ogg","AudioStream")==OK: _asked[key] = true

## Starts now, or in the moment the loader is done. Never waits for it.
func speak(speaker: String, key: String) -> void:
	stop()
	if key.is_empty() or not on(): return
	who = speaker;_env = str(index()[key][1]);_want = key;_wait = 0.0;prepare(key)

func say(speaker: String, text: String) -> float:
	var key := find(speaker,text);speak(speaker,key);return length(key) if on() else 0.0

func stop() -> void:
	_want = "";_env = ""
	if _player!=null: _player.stop()

func speaking() -> bool: return not _want.is_empty() or (_player!=null and _player.playing)
func at() -> float: return _player.get_playback_position() if _player.playing else 0.0
## 0..1, how loud the voice is in this moment.
func mouth() -> float:
	if _env.is_empty() or not _player.playing: return 0.0
	var spot := _player.get_playback_position()*FPS;var step := int(spot)
	if step>=_env.length(): return 0.0
	var now := float(_env.unicode_at(step)-48);var next := float(_env.unicode_at(mini(step+1,_env.length()-1))-48)
	return clampf(lerpf(now,next,spot-step)/9.0,0,1)
func mouth_of(speaker: String) -> float: return mouth() if who==speaker else 0.0

func _process(delta: float) -> void:
	for key in _asked.keys():
		var state := ResourceLoader.load_threaded_get_status(FOLDER+key+".ogg")
		if state==ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		_asked.erase(key)
		if state!=ResourceLoader.THREAD_LOAD_LOADED: continue
		_ready_clips[key] = ResourceLoader.load_threaded_get(FOLDER+key+".ogg")
		if _ready_clips.size()>14: _ready_clips.erase(_ready_clips.keys()[0])
	if not _want.is_empty():
		_wait += delta
		if _ready_clips.has(_want): _player.stream = _ready_clips[_want];_want = "";_player.play()
		elif _wait>2.0: _want = "";_env = ""
	if _player.playing and not on(): stop()
	var goal := minf(hush,DUCK if _player.playing else 0.0)
	if _duck==goal: return
	_duck = move_toward(_duck,goal,delta*(26.0 if goal<_duck else 12.0))
	_level()

## The voice sits on the same bus as everything else, so it goes up by as much
## as the bus goes down.
func _level() -> void:
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(GameSettings.volume,.0001))+_duck)
	_player.volume_db = LOUD-_duck
func _exit_tree() -> void:
	if _duck!=0.0: AudioServer.set_bus_volume_db(0,linear_to_db(maxf(GameSettings.volume,.0001)))
