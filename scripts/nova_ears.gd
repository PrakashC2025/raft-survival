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
const FILES := ["tokens.txt","model.onnx"]
const RATE := 16000
const PAUSE := .65                   # seconds of quiet after words: the sentence is over
const PATIENCE := 6.5                # seconds without any voice
const GLANCE := .8                   # a look at the words so far, this often
const CLEAR := 2.5                   # misfit per sound up to which a known phrase was meant
const MAYBE := 4.0                   # ... up to which she asks "did you mean this?"
const FAR := 7.0                     # ... up to which it is offered as a button
const CLOSE := 1.2                   # ... if it is hardly worse than the best one
const LONGEST := 13.0
const REST := 100.0                  # seconds until the model leaves memory
var listening := false
var loaded := false
var loading := false
var loudness := 0.0
var known := {}                      # how a phrase may sound -> the phrase; set before listen()
var guess := ""                      # the phrase she thinks of when she is not sure
var near: PackedStringArray = []     # known phrases that sound like it, the nearest first
var raw := ""                        # the bare words, before they became a known phrase
var _raw := ""
var _near: PackedStringArray = []
var _mind: Variant = null
var _thread: Thread
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _quit := false
var _jobs: Array = []                # [samples, last], filled here, emptied by the thread
var _words := ""                     # filled by the thread
var _final := false
var _hunch := ""
var _load_state := 0                 # 1 ready, -1 failed
var _capture: AudioEffectCapture
var _mic: AudioStreamPlayer
var _shown := ""
var _long := 0.0
var _idle := 0.0
var _ending := 0.0
var _turn := 0                       # a cancelled sentence never answers a later one

static func possible() -> bool: return ClassDB.class_exists("NovaEars") and FileAccess.file_exists(MODEL+FILES[1])

static func library() -> String:
	if OS.has_feature("android"): return "libonnxruntime.so"
	return OS.get_environment("NOVA_EARS_LIB") if OS.has_environment("NOVA_EARS_LIB") else "libonnxruntime.so"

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
	_lock.lock();_turn += 1;_words = "";_hunch = "";_near = [];_raw = "";_final = false;_jobs = [[_turn,known,false,true]];_lock.unlock()
	_shown = "";guess = "";near = [];raw = "";_long = 0.0;_ending = 0.0;loudness = 0.0;listening = true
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
	_lock.lock();var words := _words;var final := _final;guess = _hunch;near = _near;raw = _raw;_lock.unlock()
	_long += delta
	if words!=_shown: _shown = words;partly.emit(words)
	if final or _ending>0.0 and _long-_ending>3.0: _finish(words);return
	# The thread hears when a sentence ends; this clock is for a microphone that gives nothing.
	if _ending<=0.0 and (words.is_empty() and _long>PATIENCE+2.0 or _long>LONGEST):
		_ending = _long
		if _mic!=null: _mic.stop()
		feed(PackedFloat32Array(),true)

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
	for old in ["encoder.onnx","decoder.onnx","joiner.onnx"]:      # the ears of 1.3.9
		if FileAccess.file_exists(COPY+old): DirAccess.remove_absolute(COPY+old)
	if not _unpack() or not mind.load_model(library(),ProjectSettings.globalize_path(COPY),FileAccess.get_file_as_string(MODEL+FILES[0]),2): _load_state = -1;return
	_load_state = 1
	var step := AudioServer.get_mix_rate()/RATE      # the capture effect hears the bus, not the device
	var spot := 0.0;var rest := PackedFloat32Array();var take := PackedFloat32Array()
	var sounds := {};var list := "";var names := []
	var seen := 0;var quiet := 1.0;var voiced := 0;var first := -1;var past := 0;var looked := 0;var same := 0;var waited := 0;var text := ""
	while true:
		_wake.wait()
		if _quit: break
		var last := false;var turn := 0
		while true:                                  # everything that came in since the last look
			_lock.lock();var job: Array = _jobs.pop_front() if not _jobs.is_empty() else [];_lock.unlock()
			if job.is_empty(): break
			turn = job[0];last = job[2]
			if job[3]:
				rest.clear();take.clear();spot = 0.0;seen = 0;quiet = 1.0;voiced = 0;first = -1;past = 0;looked = 0;same = 0;waited = 0;text = ""
				if job[1]!=sounds: sounds = job[1];names = sounds.keys();list = "\n".join(names)
			elif job[1] is PackedVector2Array:
				# Mean of the frames each 16 kHz sample covers: cheap and without whistles.
				for frame: Vector2 in job[1]: rest.append((frame.x+frame.y)*.5)
				while spot+step<=rest.size():
					var sum := 0.0;var from := int(spot);var to := maxi(from+1,int(spot+step))
					for index in range(from,to): sum += rest[index]
					take.append(sum/(to-from));spot += step
				rest = rest.slice(int(spot));spot -= int(spot)
			else: take.append_array(job[1])
			if last: break
		if turn!=_turn: continue
		while seen+320<=take.size():                 # 20 ms at a time: is that a voice?
			var power := 0.0
			for index in range(seen,seen+320): power += take[index]*take[index]
			power = sqrt(power/320.0);seen += 320;loudness = power*3.0
			if power<.00004: power = 0.0                 # a microphone that is only waking up
			else: quiet = power if power<quiet else minf(quiet*1.02,.05)
			if power>maxf(.0012,quiet*2.4):
				voiced += 1
				if first<0: first = seen-320
				if voiced>3: past = seen
			else:
				voiced = maxi(0,voiced-1)
				if voiced==0 and past==0: first = -1     # only a knock
		var silent := float(seen-past)/RATE
		if past==0:
			if last or waited+seen>PATIENCE*RATE: _tell(turn,"","",true)
			elif first<0 and take.size()>RATE*2: waited += take.size()-RATE;take = take.slice(take.size()-RATE);seen = RATE
			continue
		# Look while she speaks, at the first breath, and at the end.
		var ended := last or silent>PAUSE
		if ended or silent>.28 and looked<past or seen-looked>GLANCE*RATE:
			if looked<past or text.is_empty() or same==0:
				var from := maxi(0,first-RATE*3/5);var to := mini(take.size(),past+RATE*3/5)
				var now: String = mind.hear(take.slice(from,to),to-from).strip_edges()
				same = same+1 if now==text and not now.is_empty() else 0
				text = now;looked = seen
			# A loud sea never falls silent: words that stay the same are a sentence too.
			ended = ended or same>=2
			if text.is_empty() and ended and not last: take.clear();seen = 0;first = -1;past = 0;looked = 0;voiced = 0;continue
			var meant := text;var hunch := "";var others: PackedStringArray = []
			if not text.is_empty() and not list.is_empty() and (ended or silent>.28):
				var row: PackedStringArray = mind.match(list).split(" ")
				if row.size()>=3:
					var misfit := -int(row[1])/10.0/maxi(3,int(row[-1]));var phrase: String = sounds[names[int(row[0])]]
					if misfit<CLEAR: meant = phrase
					elif misfit<MAYBE and " " in phrase: hunch = phrase
					for at in range(0,row.size()-1,2):
						var other: String = sounds[names[int(row[at])]]
						var worse := -int(row[at+1])/10.0/maxi(3,int(row[-1]))
						if worse<FAR and worse-misfit<CLOSE and not other in others: others.append(other)
			_tell(turn,meant,hunch,ended,others,text)
	mind.close()

func _tell(turn: int, words: String, hunch: String, final: bool, others: PackedStringArray = [], bare: String = "") -> void:
	_lock.lock()
	if turn==_turn and not _final: _words = words;_hunch = hunch;_near = others;_raw = bare;_final = final
	_lock.unlock()
