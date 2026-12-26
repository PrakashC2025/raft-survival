extends Node
## Speech. Finds the clips for a line (made by tools/generate_voices.py), loads
## them on a thread of its own long before they are needed, plays them, turns the
## rest of the game down a little meanwhile, and says how open the mouth is.
## The thread is its own because the engine's loader may be busy with an island
## for seconds: a line used to give up its voice then and showed only text.
const FOLDER := "res://audio/voice/"
const FPS := 15.0
const DUCK := -5.0             # how far everything else goes down, in dB
const LOUD := 4.0
var who := ""
var _player: AudioStreamPlayer
var _env := ""
var _want := ""                # clip that should start as soon as it is loaded
var _wait := 0.0
var _rest: PackedStringArray = []   # clips that follow the one now
var _asked := {}               # key -> true while the thread works on it
var _thread: Thread
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _jobs: PackedStringArray = []
var _made := {}                # key -> AudioStream or null, from the thread
var _quit := false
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
## Every clip a text needs, in order: whole parts as they were recorded, so a
## line put together at run time is spoken to its end. Unknown parts are left out.
static func parts(speaker: String, text: String) -> PackedStringArray: return _walk(speaker,text)[0]
## What follows the last recorded part: "Captain, it is time! " and then his own words.
static func left(speaker: String, text: String) -> String: return _walk(speaker,text)[1]
static func _walk(speaker: String, text: String) -> Array:
	var out: PackedStringArray = [];var said := text.replace("\n"," ").strip_edges();var cuts: Array[int] = [0];var end := 0
	for i in range(1,said.length()):
		if said[i]==" " and said[i-1] in [".","!","?",":"]: cuts.append(i+1)
	cuts.append(said.length()+1)
	var from := 0
	while from<cuts.size()-1:
		var next := from+1
		for to in range(cuts.size()-1,from,-1):
			var key := (speaker+"|"+said.substr(cuts[from],cuts[to]-cuts[from]-1).strip_edges()).sha1_text().left(12)
			if index().has(key): out.append(key);next = to;end = cuts[to];break
		from = next
	return [out,said.substr(end).strip_edges()]
var after := ""                # read by the phone's own voice once the clips are over
static func long(keys: PackedStringArray) -> float:
	var sum := 0.0
	for key in keys: sum += length(key)+.08
	return sum
static func length(key: String) -> float: return float(index()[key][0]) if index().has(key) else 0.0
static func on() -> bool: return GameSettings.voices and GameSettings.volume>0.0

func prepare(key: String) -> void:
	if key.is_empty() or not on() or _ready_clips.has(key) or _asked.has(key): return
	_asked[key] = true
	if _thread==null: _thread = Thread.new();_thread.start(_load)
	_lock.lock();_jobs.append(key);_lock.unlock();_wake.post()

func _load() -> void:
	while true:
		_wake.wait()
		_lock.lock();var key := "" if _jobs.is_empty() else _jobs[0]
		if not key.is_empty(): _jobs.remove_at(0)
		var done := _quit;_lock.unlock()
		if done: return
		if key.is_empty(): continue
		var clip: Resource = load(FOLDER+key+".ogg") if ResourceLoader.exists(FOLDER+key+".ogg") else null
		_lock.lock();_made[key] = clip;_lock.unlock()

## Starts now, or in the moment the thread is done. Never blocks the game.
func speak(speaker: String, key: String) -> void: speak_all(speaker,[key] if not key.is_empty() else [])
func speak_all(speaker: String, keys: PackedStringArray) -> void:
	stop()
	if keys.is_empty() or not on(): return
	who = speaker;_rest = keys.duplicate();_follow()
func _follow() -> void:
	var key := _rest[0];_rest.remove_at(0)
	_env = str(index()[key][1]);_want = key;_wait = 0.0;prepare(key)
	if not _rest.is_empty(): prepare(_rest[0])

## A line without a recording (her Tamil, his own reminders) is read by the phone's own voice.
var _aloud := -1.0                   # seconds since the phone was asked
static var _throat := {}             # language -> voice, "" for none
static func throat(language: String = "ta") -> String:
	if not _throat.has(language):
		if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH) or not OS.has_feature("android"): return ""
		var found := DisplayServer.tts_get_voices_for_language(language)
		if found.is_empty(): return ""       # its voices come a moment after the start
		var best := found[0]
		for name in found: if not "network" in name: best = name;break
		_throat[language] = best
	return _throat[language]
func read(speaker: String, text: String) -> bool:
	stop()
	# Without a Tamil voice on the phone the English one reads the English letters.
	var tamil := load("res://scripts/nova_tamil.gd").script(text) as bool;var voice := throat("ta") if tamil else throat("en")
	if tamil and voice.is_empty(): voice = throat("en");text = load("res://scripts/nova_letters.gd").latin(text)
	if not on() or voice.is_empty(): return false
	who = speaker;_aloud = 0.0
	DisplayServer.tts_speak(text,voice,int(clampf(GameSettings.volume*130.0,0,100)),1.0,1.0)
	return true
func _reading() -> bool: return _aloud>=0.0

func say(speaker: String, text: String) -> float:
	var keys := parts(speaker,text);speak_all(speaker,keys);return long(keys) if on() else 0.0

func stop() -> void:
	_want = "";_env = "";_rest.clear();after = ""
	if _aloud>=0.0: _aloud = -1.0;DisplayServer.tts_stop()
	if _player!=null: _player.stop()

## The voice of the line is still being fetched: the text waits for it.
func waiting() -> bool: return not _want.is_empty()
func speaking() -> bool: return _reading() or not after.is_empty() or not _want.is_empty() or not _rest.is_empty() or (_player!=null and _player.playing)
func at() -> float: return _player.get_playback_position() if _player.playing else 0.0
## 0..1, how loud the voice is in this moment.
func mouth() -> float:
	if _aloud>.25: return absf(sin(_aloud*9.0)*sin(_aloud*5.3+1.0))
	if _env.is_empty() or not _player.playing: return 0.0
	var spot := _player.get_playback_position()*FPS;var step := int(spot)
	if step>=_env.length(): return 0.0
	var now := float(_env.unicode_at(step)-48);var next := float(_env.unicode_at(mini(step+1,_env.length()-1))-48)
	return clampf(lerpf(now,next,spot-step)/9.0,0,1)
func mouth_of(speaker: String) -> float: return mouth() if who==speaker else 0.0

func _process(delta: float) -> void:
	if _aloud>=0.0:
		_aloud += delta
		if _aloud>.7 and not DisplayServer.tts_is_speaking() or _aloud>25.0: _aloud = -1.0
	if not _asked.is_empty():
		_lock.lock();var made := _made;_made = {};_lock.unlock()
		for key in made:
			_asked.erase(key)
			if made[key]==null:
				if key==_want: _want = ""
				continue
			_ready_clips[key] = made[key]
			if _ready_clips.size()>24:
				for old in _ready_clips.keys():
					if old!=_want and old!=key: _ready_clips.erase(old);break
	if not _want.is_empty():
		_wait += delta
		if _ready_clips.has(_want): _player.stream = _ready_clips[_want];_want = "";_player.play()
		elif not _asked.has(_want): prepare(_want)
		elif _wait>12.0: _want = "";_env = ""
	elif not _rest.is_empty() and not _player.playing: _follow()
	elif not after.is_empty() and not _player.playing: read(who,after)
	if _player.playing and not on(): stop()
	var goal := minf(hush,DUCK if _player.playing or _reading() else 0.0)
	if _duck==goal: return
	_duck = move_toward(_duck,goal,delta*(26.0 if goal<_duck else 12.0))
	_level()

## The voice sits on the same bus as everything else, so it goes up by as much
## as the bus goes down.
func _level() -> void:
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(GameSettings.volume,.0001))+_duck)
	_player.volume_db = LOUD-_duck
func _exit_tree() -> void:
	if _thread!=null: _lock.lock();_quit = true;_lock.unlock();_wake.post();_thread.wait_to_finish();_thread = null
	if _duck!=0.0: AudioServer.set_bus_volume_db(0,linear_to_db(maxf(GameSettings.volume,.0001)))
