extends Node
## What NOVA does because he told her to: she reminds him at a time, keeps the
## places he shows her, learns what he teaches, and records videos (nova_film.gd).
## Everything he teaches stays on this phone, inside the save.
const TAMIL := preload("res://scripts/nova_tamil.gd")
const LETTERS := preload("res://scripts/nova_letters.gd")
const MOST := 40
const AWAY := 160.0                  # he was gone from a place this far before she speaks of it again
const NUMBERS := {1:"one oru onnu ondru",2:"two rendu irandu",3:"three moonu moondru",4:"four naalu naangu",5:"five anju ainthu",6:"six aaru",7:"seven ezhu yelu",8:"eight ettu",9:"nine onbathu ombathu",10:"ten pathu",11:"eleven pathinonnu",12:"twelve pannendu panirendu",15:"fifteen pathinanju",20:"twenty irubathu iruvathu",25:"irubathanju",30:"thirty muppathu",40:"forty naapathu",45:"naapathanju",50:"fifty ambathu",60:"sixty arubathu"}
const MINUTE := "minute minutes min mins nimisham nimishathula nimishathla nimishathuku nimishathukku nimishathuku nimisam nimishathil"
const HOUR := "hour hours hr hrs manineram"
const SECOND := "second seconds sec secs nodi nodila"
const CLOCK := "mani manikku maniku manila oclock o'clock am pm"
const PARTS := {"morning":[7.0,"morning kaalai kaalaila kaalaiyila kalaila kalai"],"noon":[12.0,"noon afternoon mathiyam mathiyanam madhiyam"],"evening":[17.5,"evening saayangalam saayanthiram sayangalam"],"night":[20.0,"night tonight raathiri raathirila iravu"]}
const EVENTS := {"boss":"boss giant titan bossu","robot":"robot robots enemy enemies ethiri machine","shark":"shark sharks sura","night":"night raathiri iruttu dark","morning":"morning kaalai","rain":"rain mazhai raining","hungry":"hungry pasi pasicha food","thirsty":"thirsty thaagam thanni","hurt":"health life adi adipatta kaayam hurt"}
const IF := "when if whenever vantha vandha vanthaa vanthal aana aanaa pothu bothu podhu irunthaa iruntha kammiyana koranja kurainja adicha paatha paarthaa pasicha adipatta peyja peyncha"
const FILL := "nova me to that please ok okay hey the a an it is this antha intha itha ithu athu atha enaku enakku ennaku enna unaku nee naan i you and my about at in on after before next innum kazhichu kalichu kazhithu aprom appuram apuram la ku nu nnu da pa oru konjam enga inga vachuko vechuko vechukko vachikko vechikko vaichuko vei vai vaikkavum pannu pannuda panni podu sollu solu tell"
## What his own small ears may listen for, besides the questions.
const SAID := ["start recording","stop recording","record a video","record the video","record this","stop the video","video record pannu","video eduthuko","recording niruthu","video niruthu","show my videos","video kaattu","remember this place","save this place","mark this place","intha idatha nyabagam vechuko","itha nyabagam vechuko","show my places","enga ellam poirukom","what did i teach you","enna solli kuduthen","show my reminders","forget everything","battery evlo iruku","how is your battery"]
var player: CharacterBody3D
var film: Node
var reminders: Array = []            # {"what","left","clock":"real"|"game"|"phone","at","daily","tamil"}
var places: Array = []               # {"name","x","y","z","day"}
var taught: Array = []               # {"kind":"fact"|"when"|"alias","key","say","tamil"}
var _pending := {}                   # a reminder that still waits for its time
var _pending_left := 0.0
var _hour_was := -1.0
var _tick := 0.0
var _far := {}
var _was := {}
var _told := {}
static var _lists := {}

static func sounds() -> Array:
	var out := SAID.duplicate()
	for word in ["one","two","three","five","ten","fifteen","twenty","thirty"]:
		out.append("remind me in %s minutes"%word)
	for word in ["oru","rendu","moonu","anju","pathu","pathinanju","irubathu"]: out.append("%s nimishathula nyabagapaduthu"%word)
	for word in ["one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve"]: out.append("remind me at %s"%word)
	for word in ["oru","rendu","moonu","naalu","anju","aaru","ezhu","ettu","onbathu","pathu"]: out.append("%s manikku nyabagapaduthu"%word)
	return out

# ------------------------------------------------------------ what he means
static func _plain(text: String) -> PackedStringArray:
	var low := LETTERS.latin(text).to_lower()
	for mark in [",","?","!","\"","\u201c","\u201d"]: low = low.replace(mark," ")
	var out := PackedStringArray()
	for word in low.split(" ",false):
		word = word.trim_suffix(".")
		if word.is_empty(): continue
		# "pidikkanumnu" is "pidikkanum" and "nu".
		if word.length()>5 and word.ends_with("nnu"): out.append(word.trim_suffix("nnu"));out.append("nu")
		elif word.length()>5 and word.ends_with("mnu"): out.append(word.trim_suffix("nu"));out.append("nu")
		elif word.ends_with("-nu") and word.length()>3: out.append(word.trim_suffix("-nu"));out.append("nu")
		else: out.append(word)
	return out
static func _in(word: String, list: String) -> bool:
	if not _lists.has(list):
		var made := {}
		for one in list.split(" ",false): made[one] = true;made[TAMIL.key(one)] = true
		_lists[list] = made
	return _lists[list].has(word) or word.length()>2 and _lists[list].has(TAMIL.key(word))
static func _any(words: PackedStringArray, list: String) -> int:
	for at in words.size(): if _in(words[at],list): return at
	return -1
static func number(word: String) -> float:
	if word.is_valid_float(): return float(word)
	for value in NUMBERS: if _in(word,NUMBERS[value]): return value
	return -1.0

static func _reminds(word: String) -> bool:
	var key := TAMIL.key(word);return word in ["remind","reminds","reminder","reminders","alarm","schedule"] or "apakapat" in key or key.begins_with("ninivupat") or key.begins_with("inapakapat")
static func _keeps(word: String) -> bool:
	var key := TAMIL.key(word);return word in ["remember","save","memorize","learn"] or "apakam" in key or "apakat" in key or key.begins_with("ninivu") or key.begins_with("katuko") or key.begins_with("katuku")

## {"after": seconds} or {"clock": hour} (with "phone" for the real clock), and the words it took.
static func when(words: PackedStringArray) -> Dictionary:
	var used := {};var part := "";var phone := false;var daily := false
	for at in words.size():
		if words[at] in ["phone","real","nijama","actual","original"]: phone = true;used[at] = true
		if words[at] in ["daily","everyday","dinamum","thinamum","thinam"] or words[at]=="every" and at+1<words.size() and words[at+1]=="day": daily = true;used[at] = true;if words[at]=="every": used[at+1] = true
		for name: String in PARTS: if part.is_empty() and _in(words[at],PARTS[name][1]) and not (at+1<words.size() and _in(words[at+1],IF)): part = name;used[at] = true
	for at in words.size():
		var word := words[at];var value := number(word);var minutes := 0.0
		if ":" in word and word.get_slice(":",0).is_valid_int() and word.get_slice(":",1).is_valid_int(): value = float(word.get_slice(":",0));minutes = float(word.get_slice(":",1));used[at] = true
		if value<0.0:
			# "10am", "5pm"
			for tail in ["am","pm"]: if word.ends_with(tail) and word.trim_suffix(tail).is_valid_float(): value = float(word.trim_suffix(tail));part = "morning" if tail=="am" else "evening";used[at] = true
			if value<0.0: continue
		var next := words[at+1] if at+1<words.size() else "";var later := words[at+2] if at+2<words.size() else ""
		if _in(next,MINUTE) or _in(next,HOUR) or _in(next,SECOND) or _in(next,"mani") and later.begins_with("nera"):
			used[at] = true;used[at+1] = true
			if later.begins_with("nera"): used[at+2] = true
			var unit := 60.0 if _in(next,MINUTE) else 1.0 if _in(next,SECOND) else 3600.0
			if at+3<words.size() and words[at+2]=="and" and words[at+3]=="half": value += .5;used[at+2] = true;used[at+3] = true
			return {"after":maxf(5.0,value*unit),"daily":daily,"used":used}
		var clock := _in(next,CLOCK) or used.has(at) or at>0 and words[at-1] in ["at","by"] or not part.is_empty()
		if not clock: continue
		used[at] = true
		if _in(next,CLOCK):
			used[at+1] = true
			if next in ["am","pm"]: part = "morning" if next=="am" else "evening"
		elif number(next)>9.0 and minutes==0.0: minutes = number(next);used[at+1] = true;if _in(later,CLOCK): used[at+2] = true
		if at>0 and words[at-1]=="at": used[at-1] = true
		var hour := fmod(value,24.0)+minutes/60.0;var sure := not part.is_empty() or value>12.0
		if part in ["evening","noon"] and hour<12.0 and not (part=="noon" and hour>=11.0): hour += 12.0
		elif part=="night" and hour>=5.0 and hour<12.0: hour += 12.0
		elif part in ["morning","night"] and hour>=12.0 and hour<13.0: hour -= 12.0
		return {"clock":hour,"sure":sure,"phone":phone,"daily":daily,"used":used}
	if not part.is_empty(): return {"clock":float(PARTS[part][0]),"sure":true,"phone":phone,"daily":daily,"used":used}
	return {}

## The words that are left when the order itself is taken away.
static func _rest(words: PackedStringArray, used: Dictionary = {}) -> String:
	var keep := []
	for at in words.size(): if not used.has(at) and not _reminds(words[at]) and not (_keeps(words[at]) and words[at]!="save"): keep.append(words[at])
	while not keep.is_empty() and _in(keep[0],FILL): keep.pop_front()
	while not keep.is_empty() and _in(keep[-1],FILL): keep.pop_back()
	return " ".join(PackedStringArray(keep))

## "... as my camp", "name it my camp", "my camp nu peru vei".
static func called(words: PackedStringArray) -> String:
	var skip := "video videos record recording recorded place idam idatha idathuku edam save start stop name peru per call"
	for at in words.size():
		if words[at] in ["as","called","named"] and at+1<words.size(): return _rest(words.slice(at+1))
	for at in words.size():
		if words[at]=="nu" and at>0:
			var from := at-1
			while from>0 and not _in(words[from-1],skip+" "+FILL): from -= 1
			if not _in(words[from],skip): return " ".join(words.slice(from,at))
	for at in words.size():
		if words[at] in ["name","peru","per","call"] and at+1<words.size():
			var rest := _rest(words.slice(at+1))
			if not rest.is_empty() and not _in(rest,"vechuko vei podu pannu maathu"): return rest
	return ""

static func _match(pattern: String, text: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(text)

## The order in a sentence: {"do": ...}, or {} when it is only talk.
static func order(text: String) -> Dictionary:
	var words := _plain(text)
	if words.is_empty() or words.size()>40: return {}
	var line := " ".join(words)
	var reminds := Array(words).any(_reminds);var keeps := Array(words).any(_keeps)
	var video := _any(words,"video videos film clip")>=0
	var records := Array(words).any(func(w: String) -> bool: return TAMIL.key(w).begins_with("rikart") or TAMIL.key(w).begins_with("rikurt"))
	var stops := _any(words,"stop niruthu nirutthu nippatu nirutu mudi mudichuko pothum podhum end finish off")>=0
	var shows := _any(words,"show kaattu kaatu kattu play paakanum pakanum paakkanum paaka list open enga where")>=0
	# --- what he teaches comes first: anything may stand inside it
	var two := _match("(?:when|if) i say (.+?) (?:then )?(?:you )?(?:should )?(?:say|tell me|tell|do|it means|means) (.+)",line)
	if two==null: two = _match("^(?:nova )?(?:naan )?(.+?) nu (?:naan )?sonn?aa? (.+?)(?: nu)?(?: artham| sollu| sollanum| pannu)*$",line)
	if two!=null: return {"do":"alias","key":two.get_string(1),"say":two.get_string(2)}
	var forgets := _any(words,"forget cancel delete remove maranthudu marandhudu maranthuru azhichidu eduthudu")>=0
	if forgets:
		if _any(words,"everything all ellam ellathaiyum")>=0: return {"do":"forget","what":""}
		var kind := "reminder" if reminds else "place" if _any(words,"place idam idatha")>=0 else "video" if video else ""
		var gone := _rest(words);for one in ["forget","cancel","delete","remove","reminder","place"]: gone = (" "+gone+" ").replace(" "+one+" "," ").strip_edges()
		if not kind.is_empty() or not gone.is_empty(): return {"do":"forget","what":gone,"kind":kind}
	if records or video:
		var name := called(words)
		if stops: return {"do":"stop","name":name}
		if not records and not name.is_empty() and _any(words,"name peru per as nu")>=0 and not shows and _any(words,"edu eduthuko start")<0: return {"do":"rename","name":name}
		if video and shows and not (records and _any(words,"pannu start")>=0):
			var which := "";for one in words: if not _in(one,FILL+" show kaattu kaatu kattu play paakanum pakanum paakkanum list open where video videos recorded last kadaisi"): which = (which+" "+one).strip_edges()
			return {"do":"show","name":which}
		if records and (video or words.size()<=3 or _any(words,"start pannu podu on this screen game")>=0) or video and _any(words,"edu eduthuko eduka edukanum start take make")>=0: return {"do":"record","name":name}
	if _any(words,"teach taught kuduthen kudutha kathukitta kathukita kathukitiya")>=0 and _any(words,"what enna")>=0: return {"do":"taught"}
	var place := _any(words,"place places idam idatha idathuku idathukku idaththa idathula spot location here inga")>=0
	var time := when(words)
	if place and words.has("my") and shows or _match("(enga ellam|entha idam ellam|which places|what places|where all).*(po|van|vis|been|go|save|place)",line)!=null: return {"do":"places"}
	if reminds:
		if shows and time.is_empty() or _match("(what|enna).*reminders?",line)!=null and time.is_empty(): return {"do":"reminders"}
		if not time.is_empty(): return {"do":"remind","what":_rest(words,time.used),"time":time}
	var event := "" if not (reminds or keeps or _any(words,"tell sollu warn say")>=0) else _event(words)
	if not event.is_empty():
		var tip := _tip(words)
		if not tip.is_empty(): return {"do":"when","key":event,"say":tip}
	if place and (reminds or keeps or _any(words,"mark")>=0): return {"do":"place","name":called(words)}
	if reminds: return {"do":"remind","what":_rest(words),"time":{}}
	if keeps and not words.has("save"):
		var fact := _rest(words)
		if fact.split(" ",false).size()>=2: return {"do":"fact","say":fact}
		if fact.is_empty(): return {"do":"place","name":""}
	if words.has("save") and _any(words,"game")<0 and place: return {"do":"place","name":called(words)}
	if _any(words,"battery charge")>=0 and _any(words,"evlo evalo evvalavu how much level status your un unnoda full iruka percent")>=0 and _any(words,"make craft seiyanum")<0: return {"do":"battery"}
	return {}

## "boss vantha ...", "when it is night ...": the moment he means.
static func _event(words: PackedStringArray) -> String:
	var turn := _any(words,IF)
	if turn<0: return ""
	for at in words.size():
		if absi(at-turn)>4 or at==turn and not _in(words[at],"pasicha adipatta"): continue
		for name: String in EVENTS: if _in(words[at],EVENTS[name]): return name
	return ""
static func _tip(words: PackedStringArray) -> String:
	var turn := _any(words,IF);var from := turn+1;var first := words[turn] in ["when","if","whenever"]
	if first:
		# "remind me to heal when a boss comes": the tip stands before it.
		var before := _rest(words.slice(0,turn))
		if before.split(" ",false).size()>=2: return before
		for at in range(turn+1,words.size()):
			if words[at] in ["comes","come","is","starts","attacks","low","there","near"] or _reminds(words[at]) or words[at] in ["tell","say","warn"]: from = at+1
			elif at>turn+5: break
	return _rest(words.slice(from))

func wants(text: String) -> bool:
	return not _pending.is_empty() and not when(_plain(text)).is_empty() or not order(text).is_empty() or not recall(text).is_empty()

# ------------------------------------------------------------ what she does
func _ready() -> void:
	film = preload("res://scripts/nova_film.gd").new();film.name = "Film";film.told.connect(_film_told);add_child(film)
	restore_state(Inventory.loaded_meta.get("nova_tasks",{}))

func _pick(tamil: bool, ta: String, en: String) -> String: return ta if tamil else en
static func hours(value: float) -> String:
	var minutes := roundi(fposmod(value,24.0)*60.0)%1440;@warning_ignore("integer_division")
	var hour := minutes/60
	return "%d:%02d %s"%[12 if hour%12==0 else hour%12,minutes%60,"AM" if hour<12 else "PM"]

func _hour() -> float:
	var clock := get_tree().current_scene.find_child("TimeOfDay",true,false) if get_tree().current_scene!=null else null
	return float(clock.get("current_time")) if clock!=null and clock.get("current_time")!=null else 12.0
func _day() -> int: return int(player.call("get_survival_day")) if player.has_method("get_survival_day") else 1

func _answer(ta: String, en: String, tamil: bool, note: String = "") -> Dictionary:
	return {"id":"task","lines":[_pick(tamil,ta,en)],"note":note,"follow":"","end":false}

## {} when the sentence is no order. `talk` knows the questions.
func handle(text: String, talk: RefCounted, depth: int = 0) -> Dictionary:
	var tamil := TAMIL.spoken(text) or TAMIL.script(text)
	var words := _plain(text)
	if not _pending.is_empty():
		var late := when(words);var held := _pending;_pending = {}
		if not late.is_empty() and order(text).is_empty(): return _arrange(str(held.what),late,bool(held.tamil))
	var job := order(text)
	match str(job.get("do","")):
		"remind":
			if job.time.is_empty():
				_pending = {"what":job.what,"tamil":tamil};_pending_left = 25.0
				return _answer("சரி. எத்தன மணிக்கு, இல்ல எத்தன நிமிஷத்துல?","All right. At what time, or in how many minutes?",tamil)
			return _arrange(str(job.what),job.time,tamil)
		"reminders":
			if reminders.is_empty(): return _answer("ரிமைண்டர் எதுவும் இல்ல.","There is no reminder.",tamil)
			return _answer("இதெல்லாம் ஞாபகம் வெச்சிருக்கேன்.","These are your reminders.",tamil,"\n".join(PackedStringArray(reminders.map(func(one: Dictionary) -> String: return _due(one)+" · "+(str(one.what) if not str(one.what).is_empty() else "reminder")))))
		"place": return _keep(str(job.name),tamil)
		"places":
			if places.is_empty(): return _answer("இன்னும் எந்த இடமும் சொல்லல. ஒரு இடத்துல நின்னு, இந்த இடத்த ஞாபகம் வெச்சுக்கோ சொல்லு.","You have not shown me a place yet. Stand there and say, remember this place.",tamil)
			return _answer("நம்ம போன இடம் எல்லாம் இதோ.","These are the places we keep.",tamil,"\n".join(PackedStringArray(places.map(func(one: Dictionary) -> String: return "%s · day %d · %d m"%[one.name,one.day,roundi(player.global_position.distance_to(_spot(one)))]))))
		"when","alias","fact":
			_learn({"kind":job.do,"key":str(job.get("key","")),"say":str(job.say),"tamil":tamil})
			return _answer("சரி, கத்துக்கிட்டேன். அந்த நேரத்துல சொல்றேன்." if job.do=="when" else "சரி, கத்துக்கிட்டேன்.","I learned it. I will tell you when it happens." if job.do=="when" else "I learned it.",tamil,(str(job.get("key",""))+" → " if job.has("key") else "")+str(job.say))
		"taught":
			if taught.is_empty(): return _answer("நீ இன்னும் எதுவும் சொல்லிக் குடுக்கல.","You have not taught me anything yet.",tamil)
			return _answer("நீ சொல்லிக் குடுத்தது இதெல்லாம்.","This is what you taught me.",tamil,"\n".join(PackedStringArray(taught.slice(-6).map(func(one: Dictionary) -> String: return (str(one.key)+" → " if not str(one.key).is_empty() else "")+str(one.say)))))
		"forget": return _forget(str(job.what),str(job.get("kind","")),tamil)
		"record":
			var why: String = film.start(str(job.name))
			if why.is_empty(): return _answer("ரெக்கார்ட் பண்றேன். நிறுத்த, ரெக்கார்டிங் நிறுத்து சொல்லு.","Recording. Say, stop recording, when you are done.",tamil,"● REC · "+film.title)
			if why=="on": return _answer("ஏற்கனவே ரெக்கார்ட் ஆகுது.","I am recording already.",tamil,"● REC · "+film.title)
			if why=="space": return _answer("போன்ல இடம் இல்ல. கொஞ்சம் காலி பண்ணு.","The phone is full. Please free some space.",tamil)
			return _answer("இந்த போன்ல வீடியோ ரெக்கார்ட் பண்ண முடியல.","I cannot record video on this device.",tamil)
		"stop":
			if not film.on(): return _answer("இப்ப எதுவும் ரெக்கார்ட் ஆகல.","I am not recording now.",tamil)
			if not str(job.name).is_empty(): film.rename(str(job.name))
			film.stop();return _answer("நிறுத்திட்டேன். சேவ் ஆகுது.","Stopped. I am saving it.",tamil,film.title)
		"rename":
			if not film.rename(str(job.name)): return _answer("இன்னும் வீடியோ எதுவும் இல்ல.","There is no video yet.",tamil)
			return _answer("சரி, அந்த பேரு வெச்சுட்டேன்.","Done. That is its name now.",tamil,film.title)
		"show":
			if film.films.is_empty(): return _answer("இன்னும் வீடியோ எதுவும் இல்ல.","There is no video yet.",tamil)
			var found: Dictionary = film.search(str(job.name))
			if not found.is_empty() and film.show_film(found): return _answer("இதோ பாரு.","Here it is.",tamil,str(found.name))
			return _answer("உன் வீடியோ எல்லாம் இதோ. பேர சொன்னா திறக்குறேன்.","These are your videos. Say a name and I open it.",tamil,"\n".join(PackedStringArray(film.films.slice(-6).map(func(one: Dictionary) -> String: return str(one.name)))))
		"battery":
			var nova: Node = player.get_node("RobotDirector").nova()
			if nova!=null and nova.has_method("care"): return _answer("சோலார்ல சார்ஜ் ஆகுது. கவலப்படாத.","The sun charges me. Do not worry.",tamil,"NOVA · BATTERY %d%%"%roundi(nova.care().charge*100.0))
	# --- his own names and lessons
	var going := _any(words,"enga where take go poganum polam po kootitu show vazhi way route kaattu arrow")>=0
	for one: Dictionary in places:
		if going and _overlap(words,str(one.name))>=1.0:
			player.get_node("CanvasLayer/OwnMark").call("put_mark",_spot(one))
			return _answer("வா போலாம். வழி காட்டுறேன்.","Come, I show you the way.",tamil,"%s · %d m"%[one.name,roundi(player.global_position.distance_to(_spot(one)))])
	var lesson := recall(text,talk)
	if lesson.is_empty(): return {}
	if lesson.kind=="alias" and depth==0:
		var meant := str(lesson.say);var inner := handle(meant,talk,1)
		if not inner.is_empty(): return inner
		if talk!=null and not talk.find(meant,player.get_node("SurvivalProgression")).is_empty(): return {"again":meant}
	return {"id":"task","lines":[str(lesson.say)],"note":"","follow":"","end":false}

## How much of `name` was heard, 0..1.
static func _overlap(words: PackedStringArray, name: String) -> float:
	var need := 0;var got := 0
	for want in name.to_lower().split(" ",false):
		if _in(want,FILL): continue
		need += 1
		for word in words: if word==want or TAMIL.near(TAMIL.key(word),TAMIL.key(want))>=.8: got += 1;break
	return 0.0 if need==0 else float(got)/need

## What he taught that belongs to this sentence. A question of the game that she
## knows anyway keeps its own answer unless he taught nearly these words.
func recall(text: String, talk: RefCounted = null) -> Dictionary:
	if taught.is_empty(): return {}
	var words := _plain(text);var best := {};var top := .6
	var known := talk!=null and not str(talk.find(text,player.get_node("SurvivalProgression"))).is_empty()
	for one: Dictionary in taught:
		var value := 0.0
		if one.kind=="alias":
			value = _overlap(words,str(one.key));if absi(words.size()-str(one.key).split(" ",false).size())>2 or value<.99: value = 0.0
			else: value = 2.0
		elif one.kind=="fact":
			var asks := _any(words,"what who where when how why which enna enga yaaru eppo epdi eppadi evlo ethu entha yen")
			if asks<0: continue
			# Turned round: how much of his question stands in the lesson.
			var bare := PackedStringArray();for word in words: if not _in(word,FILL+" what who where when how why which enna enga yaaru eppo epdi eppadi evlo ethu entha yen iruku irukku are do does was were"): bare.append(word)
			if bare.is_empty(): continue
			value = _overlap(str(one.say).to_lower().split(" ",false)," ".join(bare));if known and (value<1.0 or bare.size()<2): value = 0.0
		if value>=top: top = value;best = one
	return best

func _learn(one: Dictionary) -> void:
	for old: Dictionary in taught.duplicate(): if old.kind==one.kind and (old.key==one.key and one.kind!="fact" and one.kind!="when" or old.say==one.say): taught.erase(old)
	taught.append(one);while taught.size()>MOST: taught.pop_front()
	player.call("_queue_save")

func _spot(one: Dictionary) -> Vector3: return Vector3(one.x,one.y,one.z)
func _keep(name: String, tamil: bool) -> Dictionary:
	var here: Vector3 = player.global_position
	if name.is_empty(): name = "Place %d"%(places.size()+1)
	for old: Dictionary in places.duplicate(): if str(old.name).to_lower()==name.to_lower(): places.erase(old)
	places.append({"name":name,"x":here.x,"y":here.y,"z":here.z,"day":_day()});while places.size()>MOST: places.pop_front()
	_far.erase(name);player.call("_queue_save")
	return _answer("சரி, இந்த இடத்த ஞாபகம் வெச்சுக்கிட்டேன்.","I will remember this place.",tamil,"%s · day %d"%[name,_day()])

func _arrange(what: String, time: Dictionary, tamil: bool) -> Dictionary:
	var one := {"what":what,"daily":bool(time.get("daily",false)),"tamil":tamil,"clock":"real","left":0.0,"at":0.0}
	if time.has("after"): one.left = float(time.after)
	else:
		var goal := float(time.clock);var phone := bool(time.get("phone",false));var now := _hour()
		if phone: var real := Time.get_time_dict_from_system();now = real.hour+real.minute/60.0+real.second/3600.0
		var left := fposmod(goal-now,24.0)
		if not bool(time.get("sure",false)) and left>12.0: left -= 12.0      # "at ten": the next ten that comes
		if left<.02: left += 24.0 if bool(time.get("sure",false)) else 12.0
		one.clock = "phone" if phone else "game";one.at = fposmod(now+left,24.0)
		one.left = Time.get_unix_time_from_system()+left*3600.0 if phone else left
	reminders.append(one);while reminders.size()>MOST: reminders.pop_front()
	_hour_was = _hour();player.call("_queue_save")
	return _answer("சரி, ஞாபகப்படுத்துறேன்.","All right, I will remind you.",tamil,_due(one)+(" · "+what if not what.is_empty() else ""))
func _due(one: Dictionary) -> String:
	if one.clock=="real": return "in %d min"%ceili(float(one.left)/60.0) if one.left>=60.0 else "in %d s"%ceili(float(one.left))
	return ("phone " if one.clock=="phone" else "game ")+hours(float(one.at))+(" · daily" if one.daily else "")

func _forget(what: String, kind: String, tamil: bool) -> Dictionary:
	var before := reminders.size()+places.size()+taught.size()
	if what.is_empty() and kind.is_empty(): reminders.clear();places.clear();taught.clear()
	elif what.is_empty():
		if kind=="reminder": reminders.clear()
		elif kind=="place" and not places.is_empty(): places.pop_back()
	else:
		var words := _plain(what)
		if kind!="place": reminders = reminders.filter(func(one: Dictionary) -> bool: return _overlap(words,str(one.what))<.6);taught = taught.filter(func(one: Dictionary) -> bool: return _overlap(words,str(one.say))<.6 and _overlap(words,str(one.key))<.99)
		if kind!="reminder": places = places.filter(func(one: Dictionary) -> bool: return _overlap(words,str(one.name))<.99)
	if before==reminders.size()+places.size()+taught.size(): return _answer("அப்படி எதுவும் என்கிட்ட இல்ல.","I do not have anything like that.",tamil)
	player.call("_queue_save");return _answer("சரி, மறந்துட்டேன்.","All right, I forgot it.",tamil)

func _say(line: String) -> void: player.get_node("CanvasLayer/CombatHUD").say("NOVA",line,0.0,true)
func _film_told(what: String, name: String) -> void:
	var ta := TAMIL.lately
	match what:
		"done": _say(_pick(ta,"வீடியோ சேவ் ஆயிடுச்சு: ","The video is saved: ")+name)
		"full": _say(_pick(ta,"போன்ல இடம் இல்ல. வீடியோ நிறுத்திட்டேன்.","The phone is full. I stopped the video."))
		"lost": _say(_pick(ta,"சாரி, வீடியோ சேவ் ஆகல.","Sorry, the video was not saved."))

func _process(delta: float) -> void:
	if not _pending.is_empty(): _pending_left -= delta;if _pending_left<=0.0: _pending = {}
	for one: Dictionary in reminders: if one.clock=="real": one.left = float(one.left)-delta
	_tick -= delta
	if _tick>0.0 or player.get("restoration_complete")!=true or Stats.health<=0.0: return
	_tick = .5
	var now := _hour()
	if _hour_was>=0.0:
		var gone := fposmod(now-_hour_was,24.0)
		if gone<20.0: for one: Dictionary in reminders: if one.clock=="game": one.left = float(one.left)-gone      # sleep counts too
	_hour_was = now
	for one: Dictionary in reminders.duplicate():
		if float(one.left)>(Time.get_unix_time_from_system() if one.clock=="phone" else 0.0): continue
		var what := str(one.what)
		_say(_pick(one.tamil,"கேப்டன், நேரம் ஆச்சு! ","Captain, it is time! ")+(what if not what.is_empty() else _pick(one.tamil,"நீ சொன்ன ரிமைண்டர்.","Your reminder.")))
		if one.daily: one.left = float(one.left)+(86400.0 if one.clock=="phone" else 24.0 if one.clock=="game" else 86400.0)
		else: reminders.erase(one)
		player.call("_queue_save")
	_near_places();if not taught.is_empty(): _moments()

func _near_places() -> void:
	var here: Vector3 = player.global_position
	for one: Dictionary in places:
		var away := here.distance_to(_spot(one));var name := str(one.name)
		if away>AWAY: _far[name] = true
		elif away<28.0 and _far.get(name,false):
			_far[name] = false;_say(_pick(TAMIL.lately,"இந்த இடத்துக்கு முன்னாடி வந்திருக்கோம்: ","We have been here before: ")+"%s, day %d."%[name,int(one.day)])

## The moments he may have taught her something about.
func _moments() -> void:
	var director := player.get_node("RobotDirector");var hour := _hour();var talk: RefCounted = get_parent().talk
	var threat: String = talk._threat(player,director);var rain := player.get_node_or_null("RainSystem")
	var now := {"boss":director.titan()!=null,"robot":threat=="robot","shark":threat=="shark","night":hour>=19.0 or hour<4.0,"morning":hour>=5.5 and hour<9.0,"rain":rain!=null and float(rain.get("_intensity"))>.15,"hungry":Stats.hunger<30.0,"thirsty":Stats.thirst<30.0,"hurt":Stats.health<40.0}
	for name: String in now:
		if now[name] and not bool(_was.get(name,true)) and Time.get_ticks_msec()-int(_told.get(name,-999999))>60000:
			for one: Dictionary in taught:
				if one.kind=="when" and one.key==name: _told[name] = Time.get_ticks_msec();_say(_pick(one.tamil,"நீ சொன்னது ஞாபகம் இருக்கு: ","You told me: ")+str(one.say))
		_was[name] = now[name]

# ------------------------------------------------------------ the save
func save_state() -> Dictionary: return {"reminders":reminders.duplicate(true),"places":places.duplicate(true),"taught":taught.duplicate(true)}
func restore_state(data: Variant) -> void:
	reminders = [];places = [];taught = []
	if not data is Dictionary: return
	var good := func(value: Variant) -> bool: return (value is float or value is int) and is_finite(float(value))
	for one in _list(data.get("reminders")):
		if one.get("what") is String and one.get("clock") in ["real","game","phone"] and good.call(one.get("left")) and good.call(one.get("at")): reminders.append({"what":str(one.what).left(160),"clock":one.clock,"left":float(one.left),"at":float(one.at),"daily":one.get("daily")==true,"tamil":one.get("tamil")==true})
	for one in _list(data.get("places")):
		if one.get("name") is String and good.call(one.get("x")) and good.call(one.get("y")) and good.call(one.get("z")): places.append({"name":str(one.name).left(60),"x":float(one.x),"y":float(one.y),"z":float(one.z),"day":int(one.get("day",1)) if good.call(one.get("day",1)) else 1})
	for one in _list(data.get("taught")):
		if one.get("kind") in ["fact","when","alias"] and one.get("say") is String and one.get("key") is String: taught.append({"kind":one.kind,"key":str(one.key).left(160),"say":str(one.say).left(240),"tamil":one.get("tamil")==true})
static func _list(data: Variant) -> Array:
	return (data as Array).filter(func(one: Variant) -> bool: return one is Dictionary).slice(0,MOST) if data is Array else []
