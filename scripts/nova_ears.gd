extends Node
## NOVA's hearing: microphone to words, offline, on a thread of its own.
## Nothing is loaded before the first tap on the microphone; the model leaves
## memory again after a while without talk. No sound is stored or sent anywhere.
signal ready_to_hear
signal partly(text: String)
signal heard(text: String)          # one finished sentence, "" for silence
signal failed(why: String)          # "mic" or "model"
const MODEL := "res://audio/ears/"
const COPY := "user://ears/"
const FILES := ["tokens.txt","decoder.onnx","joiner.onnx","encoder.onnx"]
const RATE := 16000
const SETTLED := 1.0                 # seconds without a new word: the sentence is over
const PATIENCE := 6.5                # seconds without any word
const LONGEST := 13.0
const REST := 100.0                  # seconds until the model leaves memory
var listening := false
var loaded := false
var loading := false
var loudness := 0.0
var _mind: Variant = null
var _thread: Thread
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _quit := false
var _jobs: Array = []                # [samples, last], filled here, emptied by the thread
var _words := ""                     # filled by the thread
var _final := false
var _load_state := 0                 # 1 ready, -1 failed
var _capture: AudioEffectCapture
var _mic: AudioStreamPlayer
var _shown := ""
var _still := 0.0
var _long := 0.0
var _idle := 0.0
var _ending := 0.0
var _turn := 0                       # a cancelled sentence never answers a later one

static func possible() -> bool: return ClassDB.class_exists("NovaEars") and FileAccess.file_exists(MODEL+FILES[3])

static func library() -> String:
	if OS.has_feature("android"): return "libsherpa-onnx-c-api.so"
	return OS.get_environment("NOVA_EARS_LIB") if OS.has_environment("NOVA_EARS_LIB") else "libsherpa-onnx-c-api.so"

func _ready() -> void: set_process(false)

## True when the phone lets us use the microphone; otherwise it is asked for.
static func allowed() -> bool:
	return not OS.has_feature("android") or "android.permission.RECORD_AUDIO" in OS.get_granted_permissions()

func prepare() -> void:
	set_process(true);_idle = 0.0
	if loaded or loading: return
	if not possible(): failed.emit("model");return
	loading = true;_load_state = 0;_quit = false
	_thread = Thread.new();_thread.start(_work,Thread.PRIORITY_LOW)

func listen(microphone: bool = true) -> void:
	if not loaded or listening: return
	_lock.lock();_turn += 1;_words = "";_final = false;_jobs = [[_turn,PackedFloat32Array(),false,true]];_lock.unlock()
	_shown = "";_still = 0.0;_long = 0.0;_ending = 0.0;loudness = 0.0;listening = true
	if microphone: _open_mic()

func _open_mic() -> void:
	if _capture==null:
		var bus := AudioServer.bus_count;AudioServer.add_bus(bus);AudioServer.set_bus_name(bus,"Ears");AudioServer.set_bus_mute(bus,true)
		_capture = AudioEffectCapture.new();_capture.buffer_length = 1.0;AudioServer.add_bus_effect(bus,_capture)
		_mic = AudioStreamPlayer.new();_mic.stream = AudioStreamMicrophone.new();_mic.bus = "Ears";add_child(_mic)
	_capture.clear_buffer();_mic.play()

func stop() -> void:
	listening = false
	if _mic!=null: _mic.stop()
	_lock.lock();_turn += 1;_jobs.clear();_jobs.append([_turn,PackedFloat32Array(),true,false]);_lock.unlock();_wake.post()

## Raw samples at 16 kHz, for tests and for the microphone alike.
func feed(samples: Variant, last: bool = false) -> void:
	_lock.lock();_jobs.append([_turn,samples,last,false]);_lock.unlock();_wake.post()

func _process(delta: float) -> void:
	if loading and _load_state!=0:
		loading = false;loaded = _load_state>0
		if loaded: ready_to_hear.emit()
		else: _thread.wait_to_finish();_thread = null;failed.emit("model")
	if not listening:
		if loaded:
			_idle += delta
			if _idle>REST: _leave()
		return
	_idle = 0.0
	if _capture!=null and _mic.playing:
		var ready_now := _capture.get_frames_available()
		if ready_now>=1024: feed(_capture.get_buffer(ready_now))
	_lock.lock();var words := _words;var final := _final;_lock.unlock()
	_long += delta
	if words!=_shown: _shown = words;_still = 0.0;partly.emit(words)
	else: _still += delta
	if final or _ending>0.0 and _long-_ending>2.5: _finish(words);return
	if _ending<=0.0 and (not words.strip_edges().is_empty() and _still>SETTLED or words.strip_edges().is_empty() and _long>PATIENCE or _long>LONGEST):
		_ending = _long
		if _mic!=null: _mic.stop()
		var tail := PackedFloat32Array();tail.resize(RATE*3/5);feed(tail,true)

func _finish(words: String) -> void:
	listening = false
	if _mic!=null: _mic.stop()
	heard.emit(words.strip_edges())

func _leave() -> void:
	set_process(false);loaded = false;loading = false;listening = false
	if _mic!=null: _mic.stop()
	if _thread!=null:
		_quit = true;_wake.post();_thread.wait_to_finish();_thread = null
func _exit_tree() -> void: _leave()

# ---------------------------------------------------------------- the thread
static func _unpack() -> bool:
	DirAccess.make_dir_recursive_absolute(COPY)
	for name in FILES:
		var from := FileAccess.open(MODEL+name,FileAccess.READ)
		if from==null: return false
		if FileAccess.file_exists(COPY+name):
			var there := FileAccess.open(COPY+name,FileAccess.READ)
			if there!=null and there.get_length()==from.get_length(): continue
		var to := FileAccess.open(COPY+name+".part",FileAccess.WRITE)
		if to==null: return false
		while from.get_position()<from.get_length(): to.store_buffer(from.get_buffer(mini(1<<20,from.get_length()-from.get_position())))
		var whole := to.get_error()==OK and to.get_length()==from.get_length();to.close()
		if not whole or DirAccess.rename_absolute(COPY+name+".part",COPY+name)!=OK: return false
	return true

func _work() -> void:
	var mind: Variant = ClassDB.instantiate("NovaEars")
	if not _unpack() or not mind.load_model(library(),ProjectSettings.globalize_path(COPY),2): _load_state = -1;return
	_load_state = 1
	var rate := AudioServer.get_mix_rate()      # the capture effect hears the bus, not the device
	var step := rate/RATE;var spot := 0.0;var rest := PackedFloat32Array()
	while true:
		_wake.wait()
		if _quit: break
		while true:
			_lock.lock();var job: Array = _jobs.pop_front() if not _jobs.is_empty() else [];var turn := _turn;_lock.unlock()
			if job.is_empty(): break
			var samples := PackedFloat32Array()
			if job[3]: samples.resize(RATE*3/2);rest.clear();spot = 0.0      # a moment of quiet, or the first word is lost
			elif job[1] is PackedVector2Array:
				var loud := 0.0
				# Mean of the frames each 16 kHz sample covers: cheap and without whistles.
				for frame: Vector2 in job[1]: rest.append((frame.x+frame.y)*.5)
				while spot+step<=rest.size():
					var sum := 0.0;var first := int(spot);var past := maxi(first+1,int(spot+step))
					for index in range(first,past): sum += rest[index]
					sum /= past-first;samples.append(sum);loud = maxf(loud,absf(sum));spot += step
				rest = rest.slice(int(spot));spot -= int(spot);loudness = loud
			else: samples = job[1]
			var words: String = mind.hear(samples,samples.size(),1 if job[2] else 0)
			_lock.lock()
			if job[0]==_turn and turn==_turn: _words = words.strip_edges().to_lower();_final = bool(job[2])
			_lock.unlock()
	mind.close()
