extends RefCounted
## Tamil letters -> the English ones people chat with ("தண்ணி எங்க" -> "thanni
## enga"). The screen never shows Tamil letters; only the phone's Tamil voice and
## recogniser use them. English words written in Tamil letters get their own spelling.
const LOANS := "கேப்டன்=captain|கேப்டன்னு=captain-nu|பயம்தான்=bayam thaan|அங்கதான்=anga thaan|இங்கதான்=inga thaan|ரீஃப்=Reef|ஃபார்=Far|ஐல்=Isle|ஐல்ல=Isle-la|கோவ்=Cove|கோவ்ல=Cove-la|கே=Cay|ட்ரிஃப்ட்வுட்=Driftwood|ட்ரிஃப்ட்வுட்ல=Driftwood-la|ட்ரிஃப்ட்ஹார்ன்=Drifthorn|ஸ்பிரிங்=Spring|ராஃப்ட்=raft|ராஃப்ட்ல=raft-la|ராஃப்ட்ட=raft-a|ராஃப்ட்கிட்ட=raft kitta|ராஃப்ட்லயே=raft-laye|ராஃப்ட்தான்=raft thaan|ராஃப்ட்க்கு=raft-ku|மீரா=Mira|மீராவோட=Mira-voda|மீராவா=Mira-va|மீராவும்=Mira-vum|ரோபோ=robot|ரோபோக்கு=robot-ku|ரோபோலயும்=robot-layum|ஏயான்=AEON|ஏயான்னு=AEON-nu|ஏயான=AEON-a|ஏயானுக்கு=AEON-ku|நோவா=NOVA|சூட்=suit|சூட்ட=suit-a|சூட்ல=suit-la|கேம்ப்=camp|மேப்=map|மேப்ப=map-a|மேப்பும்=map-um|மேப்ல=map-la|கரண்ட்=current|யூஸ்=use|ப்யூரிஃபையர்=purifier|ரைஃபிள்=rifle|மெஷின்=machine|மெஷின்கிட்ட=machine kitta|மெஷினுக்கு=machine-ku|மெஷின=machine-a|தேங்க்ஸ்=thanks|பேட்டரி=battery|ஃபுல்=full|ஓகே=ok|ஓகேவா=okay va|சூப்பர்=super|சூப்பரா=super-a|சூப்பர்தான்=super thaan|வார்டன்=Warden|லைட்=light|லைட்ட=light-a|லைட்டும்=light-um|பாஸ்=boss|பாஸ்னா=boss na|வாட்டர்=water|பேண்டேஜ்=bandage|கிராஃப்ட்=craft|பில்ட்=build|லைட்ஹவுஸ்=lighthouse|லைட்ஹவுஸ்க்கு=lighthouse-ku|ரேடியோ=radio|ரேடியோல=radio-la|ரேடியோவ=radio-va|ஸ்கவுட்=scout|பவர்=power|ரெடி=ready|ரெடியா=ready-a|ஹாய்=hi|ஃப்ரெண்டுக்கு=friend-ku|ஃப்ரெண்ட்ஸ்=friends|போர்=bore|ரெஸ்ட்=rest|குட்=good|மார்னிங்=morning|பீச்சுக்கு=beach-ku|சார்ஜ்=charge|ஸ்கூலுக்கு=school-ku|லேட்=late|ஆர்டர்=order|கேட்=gate|கேட்ட=gate-a|ஃபைல்=file|லாக்=lock|லாக்க=lock-a|கம்ப்யூட்டர்=computer|ஆன்ல=on-la|ஸ்கிம்மர்=Skimmer|ஸ்டாக்கர்=Stalker|ஸ்டாக்கர=Stalker-a|ஈஸி=easy|சேஃப்=safe|மெட்கிட்=medkit|ரோப்=rope|கன்=gun|கன்னும்=gun-um|பிளாஸ்டிக்கும்=plastic-um|டூல்ஸ்=tools|ஜம்ப்ப=jump-a|ஜம்ப்=jump|ரன்=run|ஏர்=air|டேங்க்=tank|ஹார்ப்பூன்=harpoon|ஆர்க்=arc|கேனன்=cannon|கப்=cup|விண்ட்=wind|ஜெனரேட்டர்=generator|எலக்ட்ரிக்=electric|கனெக்ட்=connect|ரெஸ்க்யூ=rescue|சிக்னல்=signal|பிஸ்டல்=pistol|டைவ்=dive|ஒர்க்ஷாப்=workshop|டார்ச்ச=torch-a|ஸ்கிராப்=scrap|கோர்=core|கோர=core-a|ஸ்லோ=slow|லோட்=load|செல்=cell|டெர்மினலுக்கு=terminal-ku|டைம்=time|பபிள்ல=bubble-la|கோவில்=kovil|ஃபுட்=food|வேர்=where|இஸ்=is|த=the|தி=the|வாட்=what|ஹவ்=how|டு=to|ஐ=I|வீடியோ=video|வீடியோவ=video-va|ரெக்கார்ட்=record|ரெக்கார்டிங்=recording|ஹெல்த்=health|எனிமி=enemy|போட்=boat|ட்ரீ=tree|வுட்=wood|மெட்டல்=metal|ஐலேண்ட்=island|ஐலாண்ட்=island|ஸ்டோரி=story|மிஷன்=mission|டாஸ்க்=task|நெக்ஸ்ட்=next|பிளேஸ்=place|இடம்=idam|மார்க்=mark|ரிமைண்ட்=remind|நேம்=name|ஸ்டாப்=stop|ஸ்டார்ட்=start|சோலார்=solar|டேமேஜ்=damage|சாரி=sorry|ஷார்க்=shark|ஃபிஷ்=fish|ஃபயர்=fire|ஹவுஸ்=house|வெப்பன்=weapon|ஜோக்=joke|பாட்டில்=bottle|கேன்=can|கேன்ல=can-la|ஆஃப்டர்=after|மினிட்ஸ்=minutes|மினிட்=minute|நிமிஷம்=nimisham|ஃபைட்=fight|கில்=kill|நைட்=night"
const FIRM := {0x95:"k",0x99:"n",0x9A:"s",0x9C:"j",0x9E:"nj",0x9F:"t",0xA3:"n",0xA4:"th",0xA8:"n",0xA9:"n",0xAA:"p",0xAE:"m",0xAF:"y",0xB0:"r",0xB1:"r",0xB2:"l",0xB3:"l",0xB4:"zh",0xB5:"v",0xB6:"sh",0xB7:"sh",0xB8:"s",0xB9:"h"}
const OPEN := {0x85:"a",0x86:"aa",0x87:"i",0x88:"ee",0x89:"u",0x8A:"oo",0x8E:"e",0x8F:"e",0x90:"ai",0x92:"o",0x93:"o",0x94:"au",0xBE:"aa",0xBF:"i",0xC0:"ee",0xC1:"u",0xC2:"oo",0xC6:"e",0xC7:"e",0xC8:"ai",0xCA:"o",0xCB:"o",0xCC:"au"}
static var _loans := {}
static var _kept := {}

static func latin(text: String) -> String:
	if _kept.has(text): return _kept[text]
	var out := "";var word := ""
	for letter in text+" ":
		var code := letter.unicode_at(0)
		if code>=0x0B80 and code<=0x0BFF: word += letter;continue
		if not word.is_empty(): out += _word(word);word = ""
		if code!=0x200C and code!=0x200D: out += letter
	out = out.trim_suffix(" ")
	# A sentence begins with a capital, as in her English.
	var start := true;var i := 0
	while i<out.length() and out!=text:
		if start and out[i]!=" ": out[i] = out[i].to_upper();start = false
		if out[i] in ".!?": start = true
		i += 1
	if _kept.size()>300: _kept.clear()
	_kept[text] = out
	return out

static func _word(word: String) -> String:
	if _loans.is_empty():
		for pair: String in LOANS.split("|"): _loans[pair.get_slice("=",0)] = pair.get_slice("=",1)
	if _loans.has(word): return _loans[word]
	var out := "";var i := 0;var last := 0;var vowels := 0;var bound := false    # bound: the sound before carries no vowel
	while i<word.length():
		var c := word.unicode_at(i)-0x0B00;i += 1
		if c==0x83:                                  # the sign that makes F
			if i<word.length(): i += 1
			out += "f";c = 0xAA
		elif OPEN.has(c):
			var plain: String = OPEN[c]
			if c==0xBE and vowels>0: plain = "a"
			out += plain;vowels += 1;last = 0;bound = false;continue
		elif not FIRM.has(c): continue
		else:
			var twin := bound and last==c;var after := last if bound else 0
			var next_to := word.unicode_at(i)-0x0B00 if i<word.length() else 0
			var hard := twin or next_to==0xCD or out.is_empty()
			match c:
				0x95: out += "k" if hard or after!=0 and after!=0x99 else "g"
				0x9A: out = out.trim_suffix("s")+"ch" if twin else out+("j" if after==0x9E else "s")
				0x9E: out += "ny" if out.is_empty() else "n"
				0x9F: out += "t" if hard or after not in [0,0xA3] else "d"
				0xA4: out += "" if twin else "th"
				0xAA: out += "p" if hard or after not in [0,0xAE] else "b"
				0xB1: out = out.trim_suffix("r")+"tr" if twin else out+("dr" if after==0xA9 else "r")
				0xA3,0xA9,0xA8: out += "n"
				_: out += FIRM[c]
		last = c
		var next := word.unicode_at(i)-0x0B00 if i<word.length() else 0
		bound = next==0xCD
		if bound: i += 1
		elif not OPEN.has(next) or next<0xBE: out += "a";vowels += 1
	return out
