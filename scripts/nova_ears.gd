extends Node
## NOVA's hearing: microphone to words, offline, on a thread of its own.
## Nothing is loaded before the first tap on the microphone; the model leaves
## memory again after a while without talk. No sound is stored or sent anywhere.
signal ready_to_hear
signal partly(text: String)
signal heard(text: String)          # one finished sentence, "" for silence
signal failed(why: String)          # "mic" or "model"
const ENGLISH := "res://audio/ears/"
const TAMIL := "res://audio/ears_ta/"     # AI4Bharat's Tamil model: real Tamil and English words in it
const FILES := ["tokens.txt","model.onnx"]
const RATE := 16000
const PAUSE := .42                   # seconds of quiet after a whole known question: she answers
const BREATH := .80                  # ... after words that are nothing whole yet
const GOES_ON := 1.45                # ... after "and", "so", "because": he only takes a breath
const PATIENCE := 6.5                # seconds without any voice
const GLANCE := .8                   # a look at the words so far, this often
const CLEAR := 2.5                   # misfit per sound up to which a known phrase was meant
const MAYBE := 4.0                   # ... up to which she asks "did you mean this?"
const FAR := 7.0                     # ... up to which it is offered as a button
const CLOSE := 1.2                   # ... if it is hardly worse than the best one
const LONGEST := 22.0
const THINKING := 2.0                # seconds the phone's own recogniser may take
const TA_MAYBE := 3.4                 # the same for Tamil, where the phrases are closer to each other
const SURE := .6                     # misfit up to which nobody else is asked
const REST := 100.0                  # seconds until the model leaves memory
var listening := false
var loaded := false
var loading := false
var loudness := 0.0
var known := {}                      # how a phrase may sound -> the phrase; set before listen()
var guess := ""                      # the phrase she thinks of when she is not sure
var near: PackedStringArray = []     # known phrases that sound like it, the nearest first
var endless := false                 # the microphone stays open until it is muted
var guard := false                   # NOVA speaks: only watch for somebody who breaks in
var glance := GLANCE
var voice := false                   # somebody is speaking right now
var power := 0.0                     # loudest 20 ms since the last frame, for breaking in
var misfit := 99.0                   # how badly the nearest known phrase fits, per sound
var readings: PackedStringArray = [] # what the phone's own recogniser read, best first
var _helper: Variant = null          # tools/nova_voice, only in the Android build
var _helps := 0                      # 2 on the phone itself, 1 by its service, 0 no
var judge: Callable                  # tells whether a reading makes sense (nova_mic.gd)
var trails: Callable                 # ... and whether it stops in the middle
var tongue := "en-IN"                # his choice: ta-IN is Tamil with English in it, or en-IN; see speak()
var _tongues: Array = []             # the languages still to try for this sentence
var _read: PackedStringArray = []    # what the first of them gave
var _asked := -1.0                   # seconds since it was asked
var _misses := 0
var _pcm := PackedByteArray()
var _burst := false
var _voice := false
var _power := 0.0
var _misfit := 99.0
var _still := 0.0
var _own := false                    # the phone's microphone without its own speaker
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

func tamil() -> bool: return tongue=="ta-IN"
func home() -> String: return TAMIL if tamil() else ENGLISH
static func possible(folder: String = ENGLISH) -> bool: return ClassDB.class_exists("NovaEars") and FileAccess.file_exists(folder+FILES[0])
## He chose the other language: the ears for it are opened.
func speak(which: String) -> void:
	if which==tongue: return
	stop();_leave();tongue = which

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
	if not possible(home()): failed.emit("model");return
	loading = true;_load_state = 0;_quit = false
	_thread = Thread.new();_thread.start(_work,Thread.PRIORITY_LOW)

func listen(microphone: bool = true) -> void:
	if not loaded or listening: return
	_lock.lock();_turn += 1;_words = "";_hunch = "";_near = [];_raw = "";_final = false;_voice = false;_power = 0.0;_misfit = 99.0;_pcm = PackedByteArray();_burst = false;_jobs = [[_turn,known,false,true]];_lock.unlock()
	_shown = "";guess = "";near = [];raw = "";readings = [];misfit = 99.0;_long = 0.0;_ending = 0.0;_asked = -1.0;loudness = 0.0;voice = false;listening = true
	if not microphone: return
	_find_helper()
	if _helps==3 and wants_live and not guard and not tamil() and _helper is Object:
		_close_mic();_live = true;_live_left = 9.0;_live_line = ""
		_helper.ask(PackedByteArray(),"",tongue,false);return
	_open_mic()

## The class that tools/nova_voice puts into the Android build. Without it, or on
## another system, everything works with Godot's microphone and her own ears.
func _find_helper() -> void:
	if _helper!=null or not OS.has_feature("android"): return
	_helper = false
	if not Engine.has_singleton("JavaClassWrapper"): return
	var found: Variant = Engine.get_singleton("JavaClassWrapper").wrap("nova.ears.Voice")
	if found==null or not found.has_java_method("understands"): return
	_helper = found;_helps = int(found.understands())

func _open_mic() -> void:
	_find_helper()
	if _helper is Object:
		if _helper.isOpen(): _helper.take();return      # what came before belongs to nobody
		_own = bool(_helper.open());_still = 0.0
		if _own: return
	if _capture==null:
		var bus := AudioServer.bus_count;AudioServer.add_bus(bus);AudioServer.set_bus_name(bus,"Ears");AudioServer.set_bus_mute(bus,true)
		_capture = AudioEffectCapture.new();_capture.buffer_length = 1.0;AudioServer.add_bus_effect(bus,_capture)
		_mic = AudioStreamPlayer.new();_mic.stream = AudioStreamMicrophone.new();_mic.bus = "Ears";add_child(_mic)
	_capture.clear_buffer()
	if not _mic.playing: _mic.play()

func _close_mic() -> void:
	if _mic!=null: _mic.stop()
	if _own and _helper is Object: _helper.close()
	_own = false

func stop() -> void:
	if _live and _helper is Object: _helper.leave()
	listening = false;voice = false;_live = false;_asked = -1.0;_close_mic()
	_lock.lock();_turn += 1;_jobs.clear();_jobs.append([_turn,PackedFloat32Array(),true,false]);_lock.unlock();_wake.post()

func thinking() -> bool: return listening and _asked>=0.0

## Somebody spoke while NOVA did: her part is over, and his first word counts.
func break_in() -> void:
	guard = false;_lock.lock();_burst = true;_lock.unlock()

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
	if _asked>=0.0: _wait_for_helper(delta);return
	if _live: pass
	elif _own:
		var fresh: PackedByteArray = _helper.take()
		_still = 0.0 if not fresh.is_empty() else _still+delta
		if not fresh.is_empty(): feed(fresh)
		elif _still>2.0:                          # this phone gives that microphone no sound
			_close_mic();_helper = false;_helps = 0;_open_mic()
	elif _capture!=null and _mic.playing:
		var ready_now := _capture.get_frames_available()
		if ready_now>=1024: feed(_capture.get_buffer(ready_now))
	_lock.lock();var words := _words;var final := _final;guess = _hunch;near = _near;raw = _raw;voice = _voice;power = _power;_power = 0.0;misfit = _misfit;_lock.unlock()
	_long = _long+delta if voice or not endless else 0.0
	if _live: _hear_live(delta);return
	# A half guess of her English ears is not shown: his Tamil came out as wrong English.
	if words!=_shown: _shown = words;partly.emit(words if not near.is_empty() and misfit<CLEAR else "")
	if final or _ending>0.0 and _long-_ending>3.0: _finish(words);return
	# The thread hears when a sentence ends; this clock is for a microphone that gives nothing.
	if not _live and _ending<=0.0 and (not endless and words.is_empty() and _long>PATIENCE+2.0 or _long>LONGEST):
		_ending = _long
		if not endless: _close_mic()
		feed(PackedFloat32Array(),true)

## Phones before Android 13 cannot be given a recording: there the recogniser hears
## the microphone itself, while they talk, and her own ears rest.
var _live := false
var _live_left := 0.0
var wants_live := false              # nova_mic.gd: they are talking
var _live_line := ""
func _hear_live(delta: float) -> void:
	_live_left -= delta;var told := str(_helper.told());var part := str(_helper.partly())
	voice = not part.is_empty()
	if part!=_live_line: _live_line = part;partly.emit(part)
	if told.is_empty() and _live_left>0.0 and not guard: return
	_live = false;_live_line = "";voice = false
	if told.is_empty(): _helper.leave()
	if guard or told.is_empty() or told.begins_with("?"):
		if told!="?7" and told!="?6" and told.begins_with("?"): _misses += 1
		if _misses>=4: _helps = 0                 # this phone has no Tamil either way
		listening = false;return
	_misses = 0;readings = told.split("\n",false);misfit = 99.0;near = []
	listening = false;heard.emit(readings[0].strip_edges() if not readings.is_empty() else "")

func _finish(words: String) -> void:
	if not endless: _close_mic()
	# Not sure? The phone's own recogniser hears the same sentence again.
	var plain := judge.is_valid() and not words.is_empty() and bool(judge.call(PackedStringArray([words,raw])))
	if _helps in [1,2] and (not plain if tamil() else misfit>SURE) and _pcm.size()>6400:
		_tongues = [tongue];_read = [];_shown = words;_ask_next();return
	listening = false;voice = false;heard.emit(words.strip_edges())

func _ask_next() -> void:
	_asked = 0.0;tongue_now = _tongues.pop_front()
	_helper.ask(_pcm,"\n".join(names_first()),tongue_now,_helps==2)
var tongue_now := ""

func _wait_for_helper(delta: float) -> void:
	_asked += delta;var told := str(_helper.told())
	if told.is_empty() and _asked<THINKING: return
	_asked = -1.0
	if told.is_empty() or told.begins_with("?"):
		# 7: it understood nothing, which is an answer. Anything else three times: leave it alone.
		if told!="?7" and told!="?": _misses += 1
		if _misses>=3:
			_misses = 0;_helps = 1 if _helps==2 else 3 if _helper is Object and _helper.has_java_method("leave") else 0
	else:
		_misses = 0;var fresh := told.split("\n",false)
		var clear := not judge.is_valid() or bool(judge.call(fresh))
		if clear: readings = fresh
		elif _read.is_empty(): _read = fresh
	if readings.is_empty() and not _tongues.is_empty() and _helps>0: _ask_next();return
	if readings.is_empty(): readings = _read
	listening = false;voice = false;heard.emit((_shown if readings.is_empty() else readings[0]).strip_edges())

## Names and things of this world, so the recogniser expects them.
const NAMES := ["Nova","AEON","Mira","Reef Isle","Driftwood Cay","Far Cove","Volcano Isle","Winter Isle","Spring Isle","Temple Isle","raft","boss","robot","shark","crocodile","exo suit","rope gun","medkit","water purifier","where I go","what I do","how to kill"]
func names_first() -> Array: return NAMES+Array(near)

func _leave() -> void:
	set_process(false);loaded = false;loading = false;listening = false;_close_mic()
	if _thread!=null:
		_quit = true;_wake.post();_thread.wait_to_finish();_thread = null
func _exit_tree() -> void: _leave()

# ---------------------------------------------------------------- the thread
static func _unpack(folder: String) -> bool:
	var COPY := folder.replace("res://audio/","user://")
	DirAccess.make_dir_recursive_absolute(COPY)
	for name: String in FILES:
		# A big model lies in the game in pieces: model.onnx.0, .1, ...
		var parts: Array[FileAccess] = [];var size := 0
		if FileAccess.file_exists(folder+name): parts.append(FileAccess.open(folder+name,FileAccess.READ))
		while parts.size()<9 and FileAccess.file_exists("%s%s.%d"%[folder,name,parts.size()]): parts.append(FileAccess.open("%s%s.%d"%[folder,name,parts.size()],FileAccess.READ))
		if parts.is_empty() or null in parts: return false
		for part in parts: size += part.get_length()
		if FileAccess.file_exists(COPY+name):
			var there := FileAccess.open(COPY+name,FileAccess.READ)
			if there!=null and there.get_length()==size: continue
		var to := FileAccess.open(COPY+name+".part",FileAccess.WRITE)
		if to==null: return false
		for from in parts:
			while from.get_position()<from.get_length(): to.store_buffer(from.get_buffer(mini(1<<20,from.get_length()-from.get_position())))
		var whole := to.get_error()==OK and to.get_length()==size;to.close()
		if not whole or DirAccess.rename_absolute(COPY+name+".part",COPY+name)!=OK: return false
	# Only the ears in use keep a copy on the phone.
	var other := "user://ears/model.onnx" if folder==TAMIL else "user://ears_ta/model.onnx"
	if FileAccess.file_exists(other): DirAccess.remove_absolute(other)
	return true

func _work() -> void:
	var mind: Variant = ClassDB.instantiate("NovaEars");var folder := home();var COPY := folder.replace("res://audio/","user://")
	for old in ["encoder.onnx","decoder.onnx","joiner.onnx"]:      # the ears of 1.3.9
		if FileAccess.file_exists("user://ears/"+old): DirAccess.remove_absolute("user://ears/"+old)
	if not _unpack(folder) or not mind.load_model(library(),ProjectSettings.globalize_path(COPY),FileAccess.get_file_as_string(folder+FILES[0]),2): _load_state = -1;return
	_load_state = 1
	var step := AudioServer.get_mix_rate()/RATE      # the capture effect hears the bus, not the device
	var spot := 0.0;var rest := PackedFloat32Array();var take := PackedFloat32Array()
	var sounds := {};var list := "";var names := []
	var seen := 0;var quiet := 1.0;var voiced := 0;var first := -1;var past := 0;var looked := 0;var same := 0;var waited := 0;var text := "";var patience := BREATH
	while true:
		_wake.wait()
		if _quit: break
		var last := false;var turn := 0
		while true:                                  # everything that came in since the last look
			_lock.lock();var job: Array = _jobs.pop_front() if not _jobs.is_empty() else [];_lock.unlock()
			if job.is_empty(): break
			turn = job[0];last = job[2]
			if job[3]:
				rest.clear();take.clear();spot = 0.0;seen = 0;quiet = 1.0;voiced = 0;first = -1;past = 0;looked = 0;same = 0;waited = 0;text = "";patience = BREATH
				if job[1]!=sounds: sounds = job[1];names = sounds.keys();list = "\n".join(names)
			elif job[1] is PackedByteArray:
				var bytes: PackedByteArray = job[1]
				for at in range(0,bytes.size()-1,2): take.append(bytes.decode_s16(at)/32768.0)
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
		_lock.lock();var broke := _burst;_burst = false;_lock.unlock()
		while seen+320<=take.size():                 # 20 ms at a time: is that a voice?
			var power := 0.0
			for index in range(seen,seen+320): power += take[index]*take[index]
			power = sqrt(power/320.0);seen += 320;loudness = power*3.0
			_lock.lock();_power = maxf(_power,power);_lock.unlock()
			if guard: continue
			if power<.00004: power = 0.0                 # a microphone that is only waking up
			else: quiet = power if power<quiet else minf(quiet*(1.004 if past>0 else 1.02),.05)     # his own voice is not the noise of the sea
			# Once he speaks, softer syllables belong to it too.
			if power>maxf(.0012,quiet*(1.8 if past>0 else 2.4)):
				voiced += 1
				if first<0: first = seen-320
				if voiced>3: past = seen
			else:
				voiced = maxi(0,voiced-1)
				if voiced==0 and past==0: first = -1     # only a knock
		if guard:                                    # keep only the last moment, in case he breaks in
			if take.size()>RATE*7/10: take = take.slice(take.size()-RATE*7/10)
			seen = take.size();continue
		if broke: first = maxi(0,take.size()-RATE*6/10);past = maxi(1,take.size());voiced = 4;quiet = minf(quiet,.004)
		var silent := float(seen-past)/RATE
		_lock.lock();_voice = past>0;_lock.unlock()
		if past==0:
			if last or not endless and waited+seen>PATIENCE*RATE: _tell(turn,"","",true)
			elif first<0 and take.size()>RATE*2: waited += take.size()-RATE;take = take.slice(take.size()-RATE);seen = RATE
			continue
		# Look while she speaks, at the first breath, and at the end.
		var ended := last or silent>patience
		if ended or silent>.28 and looked<past or seen-looked>glance*(1.8 if folder==TAMIL else 1.0)*RATE*maxf(1.0,(seen-first)/float(RATE*5)):
			if looked<past or text.is_empty() or same==0:
				# Only a little room round the voice: much silence beside a noisy
				# voice shifts the measure that her ears take of the sound.
				var from := maxi(0,first-RATE/5);var to := mini(take.size(),past+RATE*3/10)
				var now: String = mind.hear(take.slice(from,to),to-from).strip_edges()
				same = same+1 if now==text and not now.is_empty() else 0
				text = now;looked = seen
			# A loud sea never falls silent: words that stay the same are a sentence too.
			ended = ended or same>=2
			if text.is_empty() and ended and not last: take.clear();seen = 0;first = -1;past = 0;looked = 0;voiced = 0;continue
			var meant := text;var hunch := "";var others: PackedStringArray = [];var fits := 99.0
			if not text.is_empty() and not list.is_empty() and (ended or silent>.28):
				var row: PackedStringArray = mind.match(list).split(" ")
				if folder==ENGLISH: row = _longer(row,names)
				if row.size()>=3:
					fits = -int(row[1])/10.0/maxi(3,int(row[-1]));var phrase: String = sounds[names[int(row[0])]]
					# One small word found in a longer sentence is not what he said.
					var crumb := folder==ENGLISH and not " " in phrase and fits>SURE and text.split(" ",false).size()>2
					if crumb: fits = maxf(fits,MAYBE)
					elif fits<CLEAR: meant = phrase
					elif fits<MAYBE and " " in phrase: hunch = phrase
					for at in range(0,row.size()-1,2):
						var other: String = sounds[names[int(row[at])]]
						var worse := -int(row[at+1])/10.0/maxi(3,int(row[-1]))
						if worse<FAR and worse-fits<CLOSE and not other in others: others.append(other)
				patience = GOES_ON if _open_end(text) else PAUSE if fits<SURE*2.0 and " " in meant else BREATH
			if ended:
				_lock.lock();_misfit = fits
				if _helps>0 and fits>SURE*.5: _pcm = _bytes(take.slice(maxi(0,first-RATE*3/5),mini(take.size(),past+RATE*3/10)))
				_lock.unlock()
			_tell(turn,meant,hunch,ended,others,text)
	mind.close()

static func _open_end(text: String) -> bool:
	var words := text.to_lower().split(" ",false)
	return words.size()>1 and words[-1] in ["and","but","so","then","because","or","if","like","um","uh","the","a","my","to","with","also","of","for","is","apuram","ana","அப்புறம்","ஆனா","அதனால","அப்போ","மற்றும்","இல்லனா"]

## Of phrases that fit about as well, the one that explains more of the sentence:
## "what is this aeon" and not only "what is this". Every letter is worth a little.
const LETTER := 5                    # in the tenths that match() gives
static func _longer(row: PackedStringArray, names: Array) -> PackedStringArray:
	var pairs := []
	for at in range(0,row.size()-1,2): pairs.append([int(row[at+1])+LETTER*str(names[int(row[at])]).length(),row[at],row[at+1]])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0]>b[0])
	var out := PackedStringArray()
	for pair: Array in pairs: out.append(pair[1]);out.append(pair[2])
	out.append(row[-1]);return out

static func _bytes(sound: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray();out.resize(sound.size()*2)
	for at in sound.size(): out.encode_s16(at*2,int(clampf(sound[at],-1.0,1.0)*32767.0))
	return out

func _tell(turn: int, words: String, hunch: String, final: bool, others: PackedStringArray = [], bare: String = "") -> void:
	_lock.lock()
	if turn==_turn and not _final: _words = words;_hunch = hunch;_near = others;_raw = bare;_final = final
	_lock.unlock()
