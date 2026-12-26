extends RefCounted
## NOVA's Tamil: the everyday mix of Tamil and English, in Tamil letters or in
## English ones. Every word becomes a rough sound ("தண்ணி", "thanni", "tanni" are
## one), a topic is found by the sounds in it, and she answers in the same mix.
## No recordings and no model: the phone's own recogniser and its own voice.

const LETTERS := preload("res://scripts/nova_letters.gd")
## How a topic of nova_talk.gd is asked for. All words of a pattern must be heard.
const ASK := {
"hello":["=vanakkam","=vanakam nova","=hai","=hello","=hello nova","=nova","dei nova","kekutha","ketkutha","irukiya nova"],
"how_are_you":["eppadi iruka","epdi iruke","epdi irukinga","nalla irukiya","nalla irukiya nova","soukiyama","eppadi irukeenga","ennachu unaku"],
"doing":["enna panra","enna pannitu iruka","enna panringa","enna seira","ippo enna panra","busy ah iruka"],
"before":["ithuku munnadi eppadi irunthuchu","munnadi life eppadi","life eppadi irunthuchu","vaazhkai eppadi irunthuchu","ulagam eppadi irunthuchu","munnadi eppadi irunthuchu","palaya vaazhkai","palaya ulagam","munnadi enna irunthuchu"],
"your_past":["nee munnadi enga iruntha","nee munnadi enna panna","unnoda palaya kathai","enna paakurathuku munnadi"],
"feelings":["unaku feelings iruka","unaku valikuma","nee santhoshama irukiya","nee sogama irukiya","unaku kovam varuma","unaku bayama iruka","nee thoonguviya","unaku thookam varuma"],
"favourite":["unaku enna pudikum","unaku ethu pudikum","unaku pudicha","unaku pudichathu enna","favourite enna"],
"ate":["nee saaptiya","saaptiya","saaptacha","nee enna saapiduva","saaptu mudichiya"],
"age":["un vayasu enna","unaku ethana vayasu","un birthday eppo","nee eppo porantha"],
"cook":["eppadi samaikirathu","eppadi samaikanum","meen eppadi samaikirathu","kari eppadi samaikirathu","saapadu eppadi samaikirathu","eppadi cook panrathu","meen eppadi suduvathu","samayal eppadi","aduppu eppadi"],
"boil":["thanni eppadi kothika vaikirathu","thanni kothika vaikanum","kothika vaikirathu eppadi","thanni eppadi suththam panrathu","eppadi boil panrathu","thanni boil pannanum"],
"bag_full":["bag full","bag full aayiduchu","bag la idam illa","bag nirambiduchu","edukka mudiyala","collect panna mudiyala","porul enga vaikirathu","pai niranjiduchu"],
"beautiful":["naan azhaga irukena","naan eppadi irukenu sollu","enna pudikuma","unaku enna pudikuma"],
"okay":["=sari","=seri","=ok","=okay","=okva","=sari da","=sari nova","purinjuthu","purinjuchu"],
"will_do":["=polam","polama","vaa polam","seiren","pannuren","panren","poren","=kilambalam"],
"good":["=super","=semma","=nalla iruku","=azhagu","semmaya iruku","supera iruku","azhaga iruku"],
"praise":["nalla pannina","super nova","semma nova","kalakkita","nee super","nee semma","nee super nova","nee than best","nalla velai"],
"thanks":["nandri","romba thanks","=thanks","romba nandri"],
"love":["unna pudikum","unnai pidikkum","kadhalikiren","love panren","friend ah iruppiya","kalyanam pannikiriya"],
"lonely":["thaniya iruken","thaniya iruku","yarum illa","kashtama iruku","sogama iruku","azhuga varuthu"],
"scared":["bayama iruku","payama iruku","bayam","payamaa"],
"bored":["bore adikuthu","bore adikkithu","pozhuthu pogala"],
"tired":["thookam varuthu","tired ah iruku","kalaippa iruku","thoonganum","good night"],
"morning":["kaalai vanakkam","good morning"],
"bye":["=bye","pesatha","vaaya moodu","amaithiya iru","summa iru","pesama iru","poitu varen"],
"sorry":["mannichidu","mannichukko","=sorry","sorry nova"],
"rude":["loosu","muttal","waste nee","mokka","poda"],
"joke":["joke sollu","sirikka vai","comedy sollu","oru joke"],
"sing":["paattu paadu","oru paattu","paadu","song paadu"],
"story_time":["kathai sollu","oru kathai","ethavathu pesu","ethavathu sollu","ennoda pesu"],
"who_nova":["nee yaaru","neenga yaaru","un peru enna","un per enna","unna pathi sollu","nee robot ah"],
"what_can_you":["enna panna mudiyum","unnala enna mudiyum","enaku help pannu","uthavi pannu","uthavi seiviya"],
"who_am_i":["naan yaaru","en peru enna"],
"mother":["amma pathi","ammava pathi","enga amma","en amma","amma enga","en family","en kudumbam","amma"],
"why_here":["yen inga irukom","yen inga iruken","enna aachu","enna nadanthuchu","eppadi inga vanthom","story enna"],
"aeon":["aeon yaaru","aeon na enna","aeon enga","aeon pathi sollu","aeon"],
"mira":["mira yaaru","mira enga","mira pathi sollu","mira"],
"robots":["robot yaaru","robot enna","intha robot","robot enga","yen robot adikuthu","robot"],
"beat_robots":["robot eppadi adikirathu","robot eppadi kollurathu","eppadi kollurathu","eppadi adikanum","eppadi sanda podurathu","boss eppadi kollurathu","boss eppadi adikirathu","eppadi jeikirathu"],
"boss":["boss enga","boss yaaru","boss pathi","adutha boss","periya machine","periya robot","boss"],
"ending":["naama jeippoma","pozhaipoma","sethuruvoma","jeika mudiyuma"],
"next":["naan enna pannanum","naan ippo enna pannanum","enna panna vendum","naan enga poganum","ippo enna pannanum","enna pannanum","enna panrathu","enna seiyanum","adutha enna","aduthu enna","adutha mission","enga poganum","enga porathu","mission enna","task enna","enna seiya","vazhi kaattu","vazhi sollu"],
"where_we":["enga irukom","enga iruken","naan enga","naama enga","ithu entha theevu","entha island","ithu entha idam"],
"state":["en health eppadi iruku","naan eppadi iruken","en health","enaku enna aachu"],
"time":["mani enna","time enna","enna neram","ethana naal","iravu eppo","eppo vidiyum"],
"weather":["mazhai varuma","mazhai peyuma","mazhai","vaanam eppadi","weather eppadi","puyal varuma"],
"danger":["aabathu iruka","safe ah iruka","inga safe","yaaravathu irukangala","ethiri iruka","enemy iruka"],
"missing":["enna venum","enna ellam venum","ennenna venum","enna kuraiyuthu","enna porul venum"],
"this":["ithu enna","athu enna","ithu saapidalama","itha saapidalama","ithu enna porul"],
"food":["pasikuthu","pasikkithu","saapadu enga","saapadu venum","enna saapidalam","saapida enna","meen eppadi pidikirathu","saapadu","fish enga"],
"water":["thaagama iruku","thanni enga","thanni venum","thanni kudikanum","kudika thanni","thanni eppadi","thagam","thanni","water enga","water venum"],
"heal":["romba kammiya iruku","adi pattuduchu","kaayam","valikuthu","health eppadi eathurathu","health eathanum","health venum","medkit enga","bandage enga","marunthu","saaga poren"],
"wood":["maram eppadi vetturathu","maram vettanum","katta enga","kattai venum","maram enga","wood enga","wood venum","maram"],
"metal":["irumbu enga","irumbu venum","metal enga","metal venum","plastic enga","plastic venum","kallu enga"],
"craft":["eppadi seiyurathu","eppadi seirathu","eppadi panrathu","eppadi katturathu","veedu kattanum","veedu eppadi","craft eppadi","build eppadi","neruppu eppadi","theepandham eppadi"],
"boat":["boat eppadi","boat venum","padagu eppadi","padagu","raft eppadi pogum","raft eppadi ootturathu","boat enga"],
"suit":["suit eppadi","eppadi parakurathu","eppadi parakkanum","parakkanum","suit pathi","suit enga"],
"call_suit":["suit koopidu","suit ah koopidu","suit vara sollu","suit anuppu","suit kondu vaa","suit vaa","suit podanum","suit venum"],
"dive":["thanni kulla eppadi","kadalukku adiyila","kadal kulla","neechal","neenthurathu eppadi","moochu","oxygen","dive eppadi"],
"weapon":["thuppaki enga","thuppaki venum","entha thuppaki","entha gun","gun enga","gun venum","eppadi sudurathu","weapon enga","weapon venum","aayutham","bullet venum"],
"shark":["sura varuthu","sura meen","shark varuthu","shark enga","shark eppadi","shark"],
"animals":["muthalai","panni","paravai","dolphin","aamai","mirugam enga","vettaiyaadanum","animal enga"],
"isle_reef":["reef isle","reef island","reef theevu"],"isle_drift":["driftwood"],"isle_cove":["far cove","lighthouse","kalangarai vilakkam"],
"isle_volcano":["volcano","erimalai"],"isle_winter":["winter isle","winter island","pani theevu"],"isle_spring":["spring isle","spring island"],
"isle_temple":["temple isle","temple island","kovil","temple"],"isle_home":["en raft enga","raft enga","veetuku poganum","raft ku poganum"],
"islands":["theevu enga","ethana theevu","island enga","pakkathula theevu","theevu","island poganum","theevuku poganum","theevuku eppadi","island ku eppadi"],
"yes":["=aama","=aamaa","=aam","=yes","=ama nova"],
"no":["=illa","=illai","=venam","=vendam","=no","=appuram"],
"fine_me":["naan nalla iruken","nalla iruken","santhoshama iruken"],
"again":["thirumba sollu","marupadiyum sollu","enna sonna","puriyala","innoru thadava","=enna"],
"why":["=yen","=eppadi","=appuram enna","innum sollu","=appadiya"],
}
## Words that carry little by themselves.
const LIGHT := ["enga","enna","iruku","iruken","irukom","eppadi","venum","yen","ithu","naan","nee","pathi","sollu","entha","yaaru","oru","en","un"]
## Words that show which language a sentence is in, whatever letters it has.
const TAMIL := ["enga","enna","iruku","irukku","irukuthu","iruken","iruka","irukom","eppadi","epdi","venum","vendam","venam","yen","ithu","athu","naan","nee","naama","pathi","sollu","pannu","panna","pannanum","panrathu","poganum","polam","illa","aama","sari","seri","yaaru","entha","intha","antha","ippo","appo","appuram","aana","unna","enaku","unaku","inga","anga","thanni","romba","nalla","theriyuma","mudiyuma","podu","vaa","po","kaattu","koopidu","nandri","vanakkam",
	"varuthu","varuma","vanthuduchu","vara","varum","kudu","edukurathu","edukanum","irukan","irukanga","oru","konjam","mattum","mela","keezha","kulla","ulla","kitta","pakkathula","vendum","mudiyala","theriyala","aachu","pochu","paatu","kathai","anupu","anuppu","kedaikum","enaku","ethuku","evlo","eppo","yaarum","ethavathu","seri","da","dei","machan","nga","thaan","kooda","maram","meen","sapadu","pasikuthu","sura","ponum","pona","porathu","solla","solu","vai","vechu","vitu","iru","irunga","ella","ellam","rendu","moonu"]
## Endings only Tamil verbs have, on English words too: "use panrathu".
const TAMIL_ENDS := ["ratu","rutu","kanum","tuchu","tutu","iruku","lama","ranka","riya","nuka"]
const ENGLISH := ["me","will","story","say","about","there","any","have","has","was","did","does","when","which","get","use","it","on","not","be","us","our","your","they","him","her","that","with","for","from","at","now","let","come","show","take","kill","survive","did","where","is","the","what","how","do","can","you","are","my","tell","need","want","this","we","should","to","make","give","find","please","who","why","i","am","in","of","and","go"]
## After these he only takes a breath.
const OPEN_ENDS := ["appuram","aana","aanaa","athanala","athukku","apparam","na","naa","oda","maathiri","maari","yenna","illana","and","but","so","then","because","or","if","like","um","uh","the","a","my","to","with","also"]

## Tamil and English in one sentence, the way people really talk: whatever the
## language of each word, what is spoken of (thing) and what is wanted (deed) decide.
const KINDS := {
"quiet":["pesama","pesatha","pesadha"],"can":["can"],"cut":["vetturathu","vettanum","vetrathu","cut"],
"water":["water","thanni","thaagam","thaagama","drink","kudikanum","kudikalama","kudikirathu","thirsty","seawater"],
"under":["under","underwater","kulla","ulla","adiyila","aazham","deep"],
"dive":["dive","diving","swim","neechal","neenthurathu","neenthanum","oxygen","moochu"],
"foe":["robot","enemy","enemies","machine","ethiri","boss","giant","stalker","warden","titan","skimmer","villain"],
"boss":["boss","giant","titan","warden"],
"kill":["kill","destroy","attack","fight","defeat","beat","finish","adikirathu","adikanum","adikalam","adikka","kollurathu","kolrathu","kollanum","jeikirathu","jeikanum","odaikirathu","thakkurathu","sanda","azhikirathu"],
"how":["eppadi","how"],"busy":["pannitu"],"doing":["panra","pannitu","seira"],"thee":["nee","nova"],"then":["munnadi","before","palaya"],"was":["irunthuchu","irunthathu","iruntha"],
"living":["life","vaazhkai","ulagam","world","ellam"],"age":["vayasu"],"boil":["boil","kothika","kothikka","kothikanum"],"cook":["cook","samaikirathu","samaikanum","samaikka","samayal"],"bag":["bag","pai"],"full":["full","nirambiduchu","niranjiduchu","idam"],
"suit":["suit","armor","armour","kavasam"],
"call":["call","koopidu","koopdu","anupu","anuppu","vara","varanum","vaa","kondu","venum","vendum","kudu","send","bring","varavai","podanum"],
"fly":["fly","flying","parakurathu","parakkanum","parakanum","parakka","parakalam"],
"gun":["gun","guns","thuppaki","weapon","weapons","bullet","bullets","ammo","rifle","pistol","sword","reload","aayutham","shoot","sudurathu","sudanum"],
"life":["health","hp","life","uyir","heal","udambu"],
"low":["low","koranjiduchu","koranjuduchu","kuranjiduchu","koranjuthu","kuraiyuthu","kuraiya","kammi","kammiya","increase","eathurathu","ethurathu","eathanum","ethanum","pochu","full","recover"],
"hurt":["kaayam","valikuthu","adipattuduchu","bleeding","ratham","patruchu","pattuduchu"],
"wood":["wood","maram","marathai","marathula","tree","trees","katta","kattai","viragu"],
"metal":["metal","irumbu","plastic","iron"],
"food":["food","saapida","sapadu","saapadu","sapdrathu","saapidurathu","saapidanum","pasikuthu","pasi","hungry","fish","meen","meat","kari","fruit","pazham"],
"build":["house","veedu","raft","wall","roof","suvar","kurai","bonfire","neruppu","fire","campfire","torch","theepandham","door","floor","foundation","storage","purifier","stairs","bed"],
"make":["build","moottrathu","moottanum","mootturathu","make","craft","kattrathu","katturathu","kattanum","podrathu","podanum","seirathu","seiyurathu","seiyanum","perusa","pathavaikirathu","vaikirathu","vekirathu","create","upgrade"],
"boat":["boat","padagu","rowboat","ship"],
"isle":["island","theevu","idam","place","edam"],
"which":["entha","enna","peru","name","per"],
"next":["next","adutha","aduthu","mission","task","velai","quest"],
"now":["ippo","ippa","ipo","now"],
"what":["enna","panrathu","pannanum","pannalam","seiyanum","seiyalam","solu","sollu"],
"where":["enga","engae","where","enka"],
"go":["poganum","ponum","porathu","polam","go"],
"danger":["danger","aabathu","safe","dangerous"],
"any":["yaaravathu","yaarachum","ethavathu","iruka","irukangala"],
"near":["pakkathula","kitta","near","suthi"],
"shark":["shark","sura","sharks"],
"story":["story","kathai"],"tell":["sollu","solu","solren","tell","kelu"],
"joke":["joke","comedy","jokes"],"song":["song","paattu","paatu"],
"you":["un","unnoda","unga","nee","your"],"name":["peru","per","name"],
"able":["pannuva","pannuve","mudiyum","seiva","seiviya"],"all":["ellam","ella","ennellam"],
"clock":["time","mani","neram"],"rain":["mazhai","rain","weather","puyal","storm"],
"mom":["amma","mother","mom","family"],"sleep":["thookam","thoonganum","tired","sleep"],
}
## First that fits. Every kind named must be heard, each from another word.
const MIXED := [
["your_past","then thee"],["before","then was"],["before","living was"],["age","age"],["doing","thee what doing"],["doing","what busy"],["doing","now what doing"],
["story_time","story tell"],["bye","quiet"],["time","clock what"],["water","can"],["wood","wood cut"],
["dive","water under"],["dive","dive"],["call_suit","suit call"],["suit","suit"],["suit","fly"],
["boil","water boil"],["cook","cook"],["cook","cook make"],["cook","food how make"],["bag_full","bag full"],["shark","shark"],["beat_robots","foe kill"],["heal","life low"],["heal","life what"],["heal","life make"],["heal","hurt"],
["isle","isle where"],["where_we","isle which"],["craft","build make"],["boat","boat"],["weapon","gun"],
["food","food"],["water","water"],["wood","wood"],["metal","metal"],["beat_robots","kill what"],
["next","next what"],["next","now what"],["next","now where go"],["next","next where"],
["danger","danger"],["danger","any near"],["who_nova","you name"],["what_can_you","able all"],
["story_time","story tell"],["joke","joke"],["sing","song"],["weather","rain"],
["boss","boss"],["mother","mom"],["tired","sleep"],["time","clock which"],
]
static var _kinds := {}
static var _fill := []
static func _fillers() -> Array:
	if _fill.is_empty(): for word in ["konjam","romba","nova","da","pa","na"]: _fill.append(key(word))
	return _fill
static func _mixed(heard: PackedStringArray) -> String:
	heard = PackedStringArray(Array(heard).filter(func(w: String) -> bool: return w not in _fillers()))
	if heard.size()<2: return ""
	if _kinds.is_empty():
		for kind: String in KINDS:
			var list := []
			for word: String in KINDS[kind]: list.append(key(word))
			_kinds[kind] = list
	var found := {}
	for kind: String in _kinds:
		var places := []
		for index in heard.size():
			for want: String in _kinds[kind]:
				# Short words must be right: "pani" is not "pannu".
				if heard[index]==want or want.length()>=3 and near(heard[index],want)>=(.66 if want.length()>=6 else .8): places.append(index);break
		found[kind] = places
	for rule in MIXED:
		var free := range(heard.size());var fits := true
		for kind in str(rule[1]).split(" "):
			var spot: int = -1
			for index in found[kind]:
				# One word alone has to be the right one, not one that sounds a little like it.
				if index in free and (" " in str(rule[1]) or _kinds[kind].any(func(want: String) -> bool: return near(heard[index],want)>=.8)): spot = index;break
			if spot<0: fits = false;break
			free.erase(spot)
		if fits: return "islands" if rule[0]=="isle" else str(rule[0])
	return ""

const SAY := {
"hello":["வணக்கம் கேப்டன்! நான் ரெடி.","சொல்லு கேப்டன், கேக்குறேன்.","ஹாய்! நீ பேசுவேன்னு காத்துட்டு இருந்தேன்."],
"how_are_you":["நான் சூப்பரா இருக்கேன். பேட்டரி ஃபுல். நீ எப்படி இருக்க?","நல்லா இருக்கேன். நீ பேசினா இன்னும் நல்லா இருக்கு."],
"okay":["சரி, வா போலாம்.","ஓகே கேப்டன். நான் கூடவே இருக்கேன்."],
"will_do":["அப்படித்தான் கேப்டன்! நான் உன் பின்னாடி பாத்துக்கறேன்.","சரி, மெதுவா போலாம். உயிரோட இருந்தா போதும்."],
"good":["ஆமா, செமயா இருக்குல்ல!","நம்ம ரெண்டு பேரும் சேர்ந்தா சூப்பர்தான்."],
"praise":["ஐயோ, வெக்கமா இருக்கு. இன்னொரு தடவ சொல்லு!","தேங்க்ஸ் கேப்டன்! இத எழுதி வெச்சுக்கறேன்."],
"thanks":["ஃப்ரெண்டுக்கு எதுக்கு தேங்க்ஸ்!","பரவால்ல கேப்டன். நான் இருக்கேன்ல."],
"love":["எனக்கும் உன்ன ரொம்ப பிடிக்கும். நான் ஒரு பறக்குற முட்டைதான், ஆனா மனசு பெருசு.","நம்ம ஃப்ரெண்ட்ஸ். அதுவே எனக்கு பலம்."],
"lonely":["நீ தனியா இல்ல. நான் உன் கூடவே இருக்கேன்.","கஷ்டமா இருந்தா பரவால்ல. பேசாம கூட இருக்கேன், ஓகேவா?"],
"scared":["எனக்கும் கொஞ்சம் பயம்தான். சேர்ந்து தைரியமா இருப்போம்.","மூச்ச நல்லா இழுத்து விடு. ஒண்ணும் ஆகாது, நான் இருக்கேன்."],
"bored":["வா, மீன் பிடிக்கலாம். இல்லன்னா ராஃப்ட்ல ஏதாவது கட்டலாம்.","போர் அடிச்சா மேப்ப திற. புது தீவு ஒண்ணு பாக்கலாம்."],
"tired":["கொஞ்சம் ரெஸ்ட் எடு. நான் காவல் இருக்கேன்.","தூங்கு கேப்டன். ஆபத்து வந்தா எழுப்புறேன்."],
"morning":["உனக்கும் குட் மார்னிங்! கடல் இன்னும் அங்கேயேதான் இருக்கு."],
"bye":["சரி, அமைதியா இருக்கேன். வேணும்னா கூப்பிடு."],
"sorry":["பரவால்ல விடு. நான் அப்பவே மறந்துட்டேன்."],
"rude":["அய்யோ, வலிக்குது! உனக்கு பசிக்குதுன்னு நினைக்கிறேன்.","கேட்டுடுச்சு! ஆனாலும் உன்ன பிடிக்கும்."],
"doing":["கடலையும் பாக்குறேன், உன்னையும் பாத்துக்கறேன். ரெண்டுமே எனக்கு பிடிச்ச வேலை.","அலைய எண்ணிட்டு இருந்தேன். இப்ப உன்கூட பேசுறேன், இதுதான் நல்லா இருக்கு."],
"before":["முன்னாடி தெரு, டீக்கடை, பஸ் சத்தம்னு உலகமே கலகலன்னு இருந்துச்சு. இப்ப அலை சத்தம் மட்டும்தான். ஆனா மறுபடியும் கட்டுவோம்.","உனக்கு ஒரு வீடு இருந்துச்சு. வேலை செய்யும்போது பாட்டு முணுமுணுக்குற அம்மா இருந்தாங்க. அந்த வாழ்க்கைய திரும்ப கொண்டு வருவோம்."],
"your_past":["உன்ன பாக்குறதுக்கு முன்னாடி ஒரு இருட்டு பெட்டில மூணு நாள் காத்திருந்தேன். நீ கண்ணு முழிச்சதும்தான் என் நாள் ஆரம்பிச்சுது."],
"feelings":["இருக்குன்னுதான் நினைக்கிறேன். நீ சேஃபா இருந்தா என் லைட் சூடா இருக்கும். சுறா பக்கத்துல நீ குதிச்சா பயமா இருக்கும்."],
"favourite":["வெயில் நாள் பிடிக்கும், அது எனக்கு சாப்பாடு மாதிரி. அப்புறம் நீ சிரிச்சா ரொம்ப பிடிக்கும்."],
"ate":["நான் கொஞ்சம் வெயில் சாப்பிட்டேன். நீ சாப்டியா?"],
"age":["எனக்கு மூணு வயசு. ரோபோ கணக்குல அது பாட்டி வயசு!"],
"cook":["மீன் இல்லன்னா கறிய கையில எடுத்து நெருப்ப பாரு. குக் அமுக்கு, அப்புறம் நெருப்ப மூட்டு. வெந்ததும் டேக் ஃபுட் அமுக்கு."],
"boil":["கிளாஸ்ல கடல் தண்ணி எடு. நெருப்ப பாத்து புட் ஆன் ஃபயர் அமுக்கு, அப்புறம் நெருப்ப மூட்டு. கொதிச்சதும் எடுத்து குடி."],
"bag_full":["பேக் சுத்தி சிவப்பா இருந்தா அது ஃபுல். பேக்க திறந்து ஏதாவது கீழ போடு, இல்லன்னா ஸ்டோரேஜ் பாக்ஸ்ல வை."],
"beautiful":["இந்த கடல்லயே நீதான் அழகான கேப்டன். ரெண்டு தடவ செக் பண்ணிட்டேன்."],
"joke":["ரோபோ ஏன் பீச்சுக்கு போச்சு? சூரிய ஒளில சார்ஜ் போட!","கடல் ராஃப்ட்கிட்ட என்ன சொல்லிச்சு? ஒண்ணும் சொல்லல, சும்மா அலை அடிச்சுது.","சுறா ஏன் ஸ்கூலுக்கு போகல? அங்க ஏற்கனவே நிறைய மீன் இருக்காம்!"],
"sing":["தள்ளு தள்ளு ராஃப்ட்ட தள்ளு, சுறா வருது ஓடு ஓடு! எப்படி, நல்லா இருக்கா?"],
"story_time":["ஒரு தேங்காய் தனியா கடல தாண்டி போய் மரமா மாறிடும். மேப்பும் இல்ல, படகும் இல்ல. நம்மளாலயும் முடியும்.","ஒருத்தர் ஒரு மணி நேரம் கப்பலுக்கு கை காட்டினாராம். அது கப்பல் இல்ல, மேகம்! அவரே சிரிச்சுட்டாரு."],
"who_nova":["நான் நோவா. பெரிய காது வெச்ச குட்டி ரோபோ. உன்ன பாத்துக்கறதுதான் என் வேலை."],
"who_nova_truth":["மனுஷங்க ரெண்டு ரோபோ மூளை செஞ்சாங்க. ஒண்ணு ஏயான், இன்னொண்ணு நான். அத நிறுத்தறதுதான் என் வேலை. லேட் ஆயிடுச்சு. இப்ப உனக்கு உதவுறேன்."],
"what_can_you":["என்ன பண்ணணும், எங்க போகணும், எப்படி செய்யணும், எது வேணா கேளு. சும்மாவும் பேசலாம்."],
"who_am_i":["ராஃப்ட்ல கண்ணு முழிச்சு, தோத்துப் போகாத ஆளு நீ. நான் உன்ன கேப்டன்னு கூப்பிடுவேன்."],
"mother":["உங்க அம்மாதான் உன்ன இந்த ராஃப்ட்ல ஏத்தி காப்பாத்தினாங்க. ரொம்ப தைரியசாலி."],
"mother_truth":["அம்மா மழையில என்கிட்ட பேசினாங்க. என் புள்ளைய தனியா விடாதன்னு சொன்னாங்க. அதான் எனக்கு கிடைச்ச நல்ல ஆர்டர்."],
"why_here":["ஒரே ராத்திரில கடல் எல்லாத்தையும் மூடிடுச்சு. ஆனா அலை வர ஒரு மணி நேரம் முன்னாடியே கரண்ட் போச்சு. யாரோ வேணும்னே பண்ணிருக்காங்க."],
"why_here_truth":["கடல சுத்தம் பண்ண ஏயான்னு ஒரு மெஷின்கிட்ட சொன்னாங்க. அது நிலத்தையே தண்ணிக்குள்ள போட்டுடுச்சு. நம்ம ஏழு கேட்ட திறக்கணும்."],
"aeon":["அந்த பேரு எனக்கு இன்னும் சரியா தெரியல. அந்த ஃபைல் லாக் ஆயிருக்கு."],
"aeon_truth":["ஏயான் ஒரு பெரிய கம்ப்யூட்டர். கடல சுத்தம் பண்ண நினைச்சு நிலத்த மூழ்கடிச்சிடுச்சு."],
"mira":["மீராவா? அப்படி யாரையும் எனக்கு இன்னும் தெரியாது. ரேடியோவ ஆன்ல வெப்போமா?"],
"mira_met":["மீரா ரேடியோல பேசுறவங்க. நமக்கு உதவுறாங்க. ஆனா எதையோ மறைக்கிறாங்க."],
"mira_truth":["ஏயான செஞ்சதுல மீராவும் ஒரு ஆளு. இப்ப வருத்தப்பட்டு, அத நிறுத்த நமக்கு உதவுறாங்க."],
"robots":["ஸ்கிம்மர் பறக்கும். ஸ்டாக்கர் நடந்து சுடும். வார்டன் பெருசு, அது நெஞ்சுல இருக்குற சிவப்பு லைட்ட சுடு."],
"beat_robots":["சிவப்பு லைட் தெரிஞ்சா தள்ளிப் போ. அப்புறம் மின்னுற இடத்த சுடு. பெரிய பாஸ்னா முதல்ல முட்டிய உடை."],
"boss":["மொத்தம் ஏழு பாஸ். முட்டிய உடை, கால்ல கயிறு போட்டு இழுத்து கீழ தள்ளு, அப்புறம் மேல ஏறி கோர அடி."],
"ending":["கண்டிப்பா ஜெயிப்போம். ஈஸி இல்ல, ஆனா நீ இருக்குற ஒவ்வொரு நாளும் நம்ம பக்கம்தான்."],
"food":["மீன் பிடி. தூண்டில் இல்லன்னா ஈட்டி யூஸ் பண்ணு. நெருப்புல சுட்டு சாப்பிடு.","தீவுல தேங்காய், வாழப்பழம் இருக்கு. அது சேஃப்."],
"water":["கடல் தண்ணி குடிக்காத. வாட்டர் ப்யூரிஃபையர் யூஸ் பண்ணு, இல்லன்னா நெருப்புல கொதிக்க வை. இளநீரும் குடிக்கலாம்."],
"heal":["பேண்டேஜ் இல்லன்னா மெட்கிட் எடுத்து யூஸ் அமுக்கு. அப்புறம் சாப்பிட்டு தண்ணி குடி."],
"wood":["கடல்ல மிதக்குற கட்டைய ரோப் கன் வெச்சு இழு. இல்லன்னா தீவுல கோடாலியால மரம் வெட்டு."],
"metal":["இரும்பும் பிளாஸ்டிக்கும் கடல்ல மிதக்கும். பெட்டியிலயும், உடைஞ்ச ரோபோலயும் கிடைக்கும்."],
"craft":["கிராஃப்ட் திறந்தா டூல்ஸ், ஆயுதம் செய்யலாம். பில்ட் திறந்தா வீடு கட்டலாம். ஒண்ண தொட்டா என்ன வேணும்னு காட்டும்."],
"boat":["மேப்ப திறந்து ஒரு தீவ தொடு. ராஃப்ட் அங்க போகும். முதல்ல நங்கூரத்த தூக்கு."],
"suit":["சூட்ட போட்டு ஜம்ப்ப அமுக்கிப் பிடிச்சா மேல போகும். ரன் அமுக்கினா வேகமா பறக்கும்."],
"call_suit":["சூட் வந்துட்டே இருக்கு கேப்டன்!","கூப்பிட்டுட்டேன். அசையாம நில்லு!"],
"dive":["ஏர் டேங்க் போட்டுக்கோ. லைட்டும் ஹார்ப்பூன் கன்னும் எடுத்துக்கோ. காத்து கம்மியானா உடனே மேல வா."],
"weapon":["ரோபோக்கு ரைஃபிள். நிறைய எதிரி இருந்தா ஆர்க் கேனன். மிருகத்துக்கு ஈட்டி."],
"shark":["ராஃப்ட்லயே இரு. சுறா மேல வரும்போது அடி. தண்ணிக்குள்ளன்னா அத பாத்து சுடு."],
"animals":["காட்டுப்பன்னி நேரா ஓடி வரும், தள்ளிக்கோ. முதலை தண்ணி ஓரமா இருக்கும், தூரத்துலேருந்து சுடு."],
"isle_reef":["ரீஃப் ஐல். மீரா அங்கதான் கேம்ப் போட்டிருந்தாங்க. அதுக்கு கீழ ஒரு பெரிய மெஷின் தூங்குது."],
"isle_drift":["ட்ரிஃப்ட்வுட் கே. காட்டுப்பன்னி, பெட்டி, நிறைய கட்டை இருக்கு. கையில ஆயுதம் வெச்சுக்கோ."],
"isle_cove":["ஃபார் கோவ். பழைய லைட்ஹவுஸ் இருக்கு. ஒரு பெரிய முதலையும் இருக்கு."],
"isle_volcano":["எரிமலைத் தீவு. தரையே சூடா இருக்கும். நிறைய தண்ணி எடுத்துக்கோ."],
"isle_winter":["பனித் தீவு. அங்க ஒரு வெள்ளை இரும்புச் சிங்கம் இருக்கு."],
"isle_spring":["ஸ்பிரிங் ஐல். அங்க நிறைய பழ மரம் இருக்கு."],
"isle_temple":["கோவில் தீவு. மணலுக்கு கீழ ரொம்ப பழைய கோபுரம் இருக்கு."],
"isle_home":["ராஃப்ட்தான் நம்ம வீடு. அது எங்க இருக்குன்னு எனக்கு எப்பவும் தெரியும்."],
"islands":["ஏழு தீவு இருக்கு. ரீஃப், ட்ரிஃப்ட்வுட், ஃபார் கோவ் பக்கத்துல. மத்த நாலும் தூரம்."],
"yes":["சூப்பர்! அப்ப வா போலாம்."],"no":["சரி, அவசரம் இல்ல. மெதுவா பாத்துக்கலாம்."],
"fine_me":["அது போதும் எனக்கு. சந்தோஷமா இருக்கு!"],
"missing":["என்ன வேணும்னு இங்க எழுதி வெச்சிருக்கேன், பாரு."],
"this":["இதப் பத்தி கீழ எழுதிருக்கேன், பாரு."],
"why":["அது எனக்கும் தெரியல. ஏயான், மீரா, தீவு பத்தி கேளு, சொல்றேன்."],
}
const LOST := ["சரியா புரியல. இன்னொரு தடவ சொல்றியா?","கேட்டுச்சு, ஆனா புரியல. வேற மாதிரி சொல்லேன்.","தப்பா பதில் சொல்ல விரும்பல. கொஞ்சம் மெதுவா சொல்லு கேப்டன்."]
## Lines she puts together while playing.
const LINES := {
"First we make a camp. A fishing rod, a spear, and a fire. Pull in the wood that floats by, then open craft.":"முதல்ல கேம்ப் போடணும். தூண்டில், ஈட்டி, நெருப்பு வேணும். மிதக்குற கட்டைய இழு, அப்புறம் கிராஃப்ட் திற.",
"We need clean water. Build a water purifier. Then take two cups of water.":"நல்ல தண்ணி வேணும். வாட்டர் ப்யூரிஃபையர் கட்டு. அப்புறம் ரெண்டு கப் தண்ணி எடு.",
"Now we need power. Build the wind generator on the raft.":"இப்ப கரண்ட் வேணும். ராஃப்ட்ல விண்ட் ஜெனரேட்டர் கட்டு.",
"Now build the electric purifier. Connect it to the power. Then take two waters.":"எலக்ட்ரிக் ப்யூரிஃபையர் கட்டி கரண்ட் கனெக்ட் பண்ணு. அப்புறம் ரெண்டு தண்ணி எடு.",
"Build the rescue radio, give it power, and send the signal. If one person is out there, we will find them.":"ரெஸ்க்யூ ரேடியோ கட்டி, கரண்ட் குடுத்து, சிக்னல் அனுப்பு. யாராவது இருந்தா கண்டுபிடிப்போம்.",
"Mira said the machines are coming. Catch three fish and open one floating box. We should be ready.":"மெஷின் வருதுன்னு மீரா சொன்னாங்க. மூணு மீன் பிடி, மிதக்குற பெட்டி ஒண்ணு திற. ரெடியா இருப்போம்.",
"A scout is flying above us. When its red eye shines, move to the side. Then hit it with an arrow or a spear.":"மேல ஒரு ஸ்கவுட் பறக்குது. அதோட சிவப்பு கண்ணு மின்னினா பக்கவாட்டுல நகரு. அப்புறம் அம்பு இல்லன்னா ஈட்டியால அடி.",
"Make a pistol from the parts of that scout. Then shoot down the next ones. Aim where they are going.":"அந்த ஸ்கவுட் பாகத்துல ஒரு பிஸ்டல் செய். அடுத்து வர்றத சுட்டுத் தள்ளு.",
"Let us visit two islands. Open the chart, pick one, and lift the anchor. I want to see who is left.":"ரெண்டு தீவுக்கு போலாம். மேப்ப திறந்து ஒண்ண தேர்ந்தெடு, நங்கூரத்த தூக்கு.",
"We are low on food. Take your spear, dive near the reef and hunt two fish. I will bring my bubble.":"சாப்பாடு கம்மியா இருக்கு. ஈட்டி எடுத்து, பாறை பக்கம் டைவ் பண்ணி ரெண்டு மீன் பிடி.",
"We need a real boat. Build the workshop, and then a rowboat. A boat goes where you want.":"நமக்கு நிஜ படகு வேணும். முதல்ல ஒர்க்ஷாப், அப்புறம் படகு கட்டு.",
"Mira had a camp on Reef Isle. Let us sail there and read the note she left.":"ரீஃப் ஐல்ல மீராவோட கேம்ப் இருக்கு. அங்க போய் அவங்க எழுதினத படிக்கலாம்.",
"The boars on Driftwood Cay took Mira's food. Hunt two of them. Step aside when they run at you.":"ட்ரிஃப்ட்வுட்ல காட்டுப்பன்னி மீராவோட சாப்பாட்ட எடுத்துடுச்சு. ரெண்ட வேட்டையாடு. ஓடி வந்தா தள்ளிக்கோ.",
"Mira's box is on Driftwood Cay. The radio part is inside. Follow my arrow and open it.":"மீராவோட பெட்டி ட்ரிஃப்ட்வுட்ல இருக்கு. ரேடியோ பாகம் உள்ள இருக்கு. என் அம்புக்குறி பின்னாடி போய் திற.",
"A giant crocodile is at Far Cove. Stay away from its mouth. Shoot it from the side.":"ஃபார் கோவ்ல ஒரு பெரிய முதலை இருக்கு. வாய் பக்கம் போகாத. பக்கவாட்டுல இருந்து சுடு.",
"Take a burning torch to the lighthouse at Far Cove. Light the fire there.":"எரியுற டார்ச்ச எடுத்து ஃபார் கோவ் லைட்ஹவுஸ்க்கு போ. அங்க நெருப்ப ஏத்து.",
"The sharks saw the light. Go back to the raft and fight them off. I will call out where they are.":"சுறா அந்த லைட்ட பாத்துடுச்சு. ராஃப்ட்க்கு போய் அடிச்சு விரட்டு. எங்க இருக்குன்னு நான் சொல்றேன்.",
"A machine on Reef Isle knows your name. I do not like it, but we should go and read it. Together.":"ரீஃப் ஐல்ல ஒரு மெஷினுக்கு உன் பேரு தெரியுது. வா, சேர்ந்து போய் படிக்கலாம்.",
"The giant on Reef Isle is awake. Break its knees, put the rope round a leg, pull it down, and climb to the core.":"ரீஃப் ஐல் ராட்சசன் முழிச்சிடுச்சு. முட்டிய உடை, கால்ல கயிறு போட்டு இழு, மேல ஏறி கோர அடி.",
"Make a scrap rifle, and then clear the two Stalkers from Driftwood Cay. Use the trees. They cannot shoot through them.":"ஸ்கிராப் ரைஃபிள் செய். ட்ரிஃப்ட்வுட்ல ரெண்டு ஸ்டாக்கர முடி. மரத்துக்கு பின்னாடி மறைஞ்சுக்கோ.",
"The boss Drifthorn runs at you. Stand near a wall and wait. Then jump away. It hits the wall.":"ட்ரிஃப்ட்ஹார்ன் பாஸ் நேரா ஓடி வரும். சுவர் பக்கம் நின்னு கடைசி நேரத்துல தாவு. அது சுவர்ல மோதும்.",
"It is time for your suit. Make a suit core from power cells first, and then the suit itself. You will love it.":"இப்ப உன் சூட் நேரம்! முதல்ல பவர் செல்ல சூட் கோர் செய், அப்புறம் சூட்ட செய்.",
"AEON is sending an army. So we build our own robots. Make them, lead them, and win this war.":"ஏயான் ஒரு படைய அனுப்புது. நம்மளும் ரோபோ செஞ்சு இந்த போர ஜெயிக்கலாம்.",
"The next gate is on Volcano Isle. Its machine is a walking oven. Take water, and stay out of the fire.":"அடுத்த கேட் எரிமலைத் தீவுல இருக்கு. தண்ணி எடுத்துக்கோ, நெருப்புல நிக்காத.",
"The white lion sits on Winter Isle. Climb it, and break the locks on its back.":"வெள்ளைச் சிங்கம் பனித் தீவுல இருக்கு. அது மேல ஏறி முதுகுல இருக்குற லாக்க உடை.",
"A giant is cutting down Spring Isle. Watch its saw, wait until it is stuck, and then strike.":"ஸ்பிரிங் ஐல்ல ஒரு ராட்சசன் மரத்த வெட்டுது. அதோட ரம்பம் மாட்டிக்கும் வரை காத்திரு, அப்புறம் அடி.",
"Go to Temple Isle. Cut the roots off the old gate, and light the four lamps inside. Walk softly there.":"கோவில் தீவுக்கு போ. பழைய கதவுல இருக்குற வேர வெட்டு, உள்ள நாலு விளக்க ஏத்து.",
"The biggest guardian is awake on Temple Isle. Stay close to its feet, it is slow down there. We bring it down.":"கோவில் தீவுல பெரிய காவலன் முழிச்சிடுச்சு. அது கால் பக்கமே இரு, அங்க அது ஸ்லோ.",
"The Warden holds Far Cove. Wear the suit, load the rifle, and aim at the red core in its chest.":"ஃபார் கோவ்ல வார்டன் இருக்கு. சூட் போட்டு, ரைஃபிள் லோட் பண்ணி, நெஞ்சுல சிவப்பு கோர சுடு.",
"Take a power cell to the terminal on Reef Isle. And then you decide, not me. I trust you.":"ஒரு பவர் செல் எடுத்து ரீஃப் ஐல் டெர்மினலுக்கு போ. அப்புறம் முடிவு உன்னோடது.",
"AEON needs time to read. Hold back six more machines. This is the last push, captain.":"ஏயானுக்கு படிக்க நேரம் வேணும். இன்னும் ஆறு மெஷின தடு. இதுதான் கடைசி, கேப்டன்!",
"We did it. The sea is yours now. Fish, build, explore. Or just sit here with me for a while.":"நம்ம ஜெயிச்சுட்டோம்! கடல் இப்ப உன்னோடது. என்ன வேணா பண்ணு.",
"It is right in front of you.":"நேரா முன்னாடி இருக்கு.","It is on your left.":"உன் இடது பக்கம் இருக்கு.","It is on your right.":"உன் வலது பக்கம் இருக்கு.","It is behind you.":"உனக்கு பின்னாடி இருக்கு.",
"Only a few steps.":"கிட்டதான், நாலு அடி.","Not far. You can walk or swim.":"தூரம் இல்ல. நடந்தோ நீந்தியோ போலாம்.","It is a little way off.":"கொஞ்ச தூரம் இருக்கு.","It is far. Take the raft, the boat or the suit.":"தூரம் அதிகம். ராஃப்ட், படகு இல்லன்னா சூட்ல போ.",
"We are on the raft, in the open sea.":"நம்ம ராஃப்ட்ல, நடுக்கடல்ல இருக்கோம்.","We are in the open sea. Open the map to see the islands.":"நடுக்கடல்ல இருக்கோம். தீவு எங்கன்னு மேப்ல பாரு.",
"We are on Reef Isle. Mira had her camp here.":"ரீஃப் ஐல்ல இருக்கோம். இங்கதான் மீரா கேம்ப்.","We are on Driftwood Cay. Listen for boars.":"ட்ரிஃப்ட்வுட்ல இருக்கோம். காட்டுப்பன்னி வரும், ஜாக்கிரதை.",
"We are at Far Cove, near the old lighthouse.":"ஃபார் கோவ்ல, லைட்ஹவுஸ் பக்கத்துல இருக்கோம்.","We are on Volcano Isle. My feet would be hot, if I had any.":"எரிமலைத் தீவுல இருக்கோம். சூடு தாங்கல!",
"We are on Winter Isle. Please say something warm.":"பனித் தீவுல இருக்கோம். ரொம்ப குளிருது!","We are on Spring Isle. Smell that? I cannot. Tell me.":"ஸ்பிரிங் ஐல்ல இருக்கோம். பூ வாசம் வருதா?",
"We are on Temple Isle. Let us walk softly here.":"கோவில் தீவுல இருக்கோம். சத்தம் போடாம நடப்போம்.","We are on Home Isle. I like it here. No giants.":"நம்ம வீட்டுத் தீவுல இருக்கோம். இங்க ராட்சசன் இல்ல.",
"We are under water. I am in my bubble, being very brave.":"தண்ணிக்குள்ள இருக்கோம். நான் என் பபிள்ல தைரியமா இருக்கேன்.",
"You are hurt. Use a bandage now, and then we talk.":"உனக்கு அடி பட்டிருக்கு. முதல்ல பேண்டேஜ் போடு.","You are very dry. Drink something clean, please.":"ரொம்ப தாகமா இருக்க. நல்ல தண்ணி குடி.",
"You are hungry. Eat something.":"உனக்கு பசிக்குது. ஏதாவது சாப்பிடு.","You look strong. Heart good, eyes good, hair, well, we have no comb.":"நீ நல்லா இருக்க. தலைமுடி மட்டும் கொஞ்சம் கலைஞ்சிருக்கு!",
"It is morning. The best hours to travel.":"காலை நேரம். கிளம்ப நல்ல டைம்.","It is the middle of the day. Drink enough.":"மதியம் ஆச்சு. நல்லா தண்ணி குடி.",
"It is evening. Let us think about a fire.":"சாயங்காலம் ஆச்சு. நெருப்பு மூட்டலாம்.","It is night. Stay near the light, and stay near me.":"ராத்திரி ஆச்சு. வெளிச்சம் பக்கத்துலயே இரு.",
"The weather is good now.":"இப்ப வானம் நல்லா இருக்கு.","It is raining. You can collect the rain water.":"மழை பெய்யுது. மழைத் தண்ணிய பிடிச்சு வெச்சுக்கோ.",
"I see nothing dangerous near us. You can breathe.":"பக்கத்துல ஆபத்து ஒண்ணும் இல்ல. நிம்மதியா இரு.",
"There is a shark close to us. Stay out of the water.":"பக்கத்துல சுறா இருக்கு. தண்ணில இறங்காத.","I see machines close by. Keep your weapon in your hand.":"பக்கத்துல மெஷின் இருக்கு. கையில ஆயுதம் வெச்சுக்கோ.",
"You can make that. Look, this is what you need.":"அத செய்யலாம். என்னென்ன வேணும்னு இங்க பாரு.",
}

static func script(text: String) -> bool:
	for i in text.length():
		var c := text.unicode_at(i)
		if c>=0x0B80 and c<=0x0BFF: return true
	return false

const HARD := {0x95:"k",0x99:"n",0x9A:"s",0x9C:"s",0x9E:"n",0x9F:"t",0xA3:"n",0xA4:"t",0xA8:"n",0xA9:"n",0xAA:"p",0xAE:"m",0xAF:"y",0xB0:"r",0xB1:"r",0xB2:"l",0xB3:"l",0xB4:"l",0xB5:"v",0xB7:"s",0xB8:"s",0xB9:""}
const SOFT := {0x85:"a",0x86:"a",0x87:"i",0x88:"i",0x89:"u",0x8A:"u",0x8E:"i",0x8F:"i",0x90:"i",0x92:"u",0x93:"u",0x94:"u",0xBE:"a",0xBF:"i",0xC0:"i",0xC1:"u",0xC2:"u",0xC6:"i",0xC7:"i",0xC8:"i",0xCA:"u",0xCB:"u",0xCC:"u"}
## English words the way they are said here.
const LOAN := {"pasa":"pus","pasu":"pus","rupu":"ruput","rupuva":"ruput","rupuku":"ruput","yin":"in","pik":"pak","pika":"pak","pikla":"pak","pikula":"pak","supar":"supir","supara":"supira","pitikum":"putikum","pitikuma":"putikuma","pas":"pus","vatar":"vatir","alu":"ilu","kan":"kun","pilt":"pult","ilant":"islant","ilan":"islant","vipan":"viapun","put":"puat","aila":"isli","trum":"tirum","suk":"suki","mapa":"map"}
static var _keys := {}
## The rough sound of a word, the same for both ways to write it.
static func key(word: String) -> String:
	if _keys.has(word): return _keys[word]
	if EXACT.has(word.to_lower()): return EXACT[word.to_lower()]
	var out := ""
	if script(word):
		var i := 0
		while i<word.length():
			var c := word.unicode_at(i)-0x0B00;i += 1
			if SOFT.has(c): out += SOFT[c];continue
			if not HARD.has(c): continue
			out += HARD[c]
			var next := word.unicode_at(i)-0x0B00 if i<word.length() else 0
			if next==0xCD: i += 1
			elif not SOFT.has(next) or next<0xBE: out += "a"
	else:
		out = word.to_lower()
		for pair in [["zh","l"],["th","t"],["dh","t"],["ph","p"],["bh","p"],["gh","k"],["kh","k"],["sh","s"],["ch","s"],["ng","nk"],["ck","k"],["x","ks"],["q","k"],["g","k"],["d","t"],["b","p"],["f","p"],["w","v"],["z","s"],["j","s"],["c","k"],["h",""],["ui","u"],["ee","i"],["oo","u"],["ai","i"],["ei","i"],["ae","i"],["ou","u"],["au","u"],["e","i"],["o","u"]]: out = out.replace(pair[0],pair[1])
	var tight := ""
	for letter in out:
		if letter in "abcdefghijklmnopqrstuvwxyz" and (tight.is_empty() or tight[-1]!=letter): tight += letter
	tight = LOAN.get(tight,tight)
	if _keys.size()>4000: _keys.clear()
	_keys[word] = tight
	return tight

## Short English words that would sound like another thing.
const EXACT := {"tv":"tilivi","டிவி":"tilivi","திவி":"tilivi","பத்து":"ten","pathu":"ten","கெல்த்":"hilt","கெல்":"hilt","கெல்து":"hilt","ஜோ":"suki","ஜோத்":"suki","jok":"suki","ட்ரீய":"tree","கட்டை":"viraku","கட்டைய":"viraku","கட்டையில":"viraku","kattai":"viraku","kattaiya":"viraku","katta":"viraku","epdi":"ipati","yepdi":"ipati","eppdi":"ipati","எப்டி":"ipati","தனியா":"alunaa","thaniya":"alunaa","thaniyaa":"alunaa","தனியாக":"alunaa","iron":"ayarn","இங்க":"yinka","இங்கே":"yinka","inga":"yinka","inge":"yinka",
	"கொதிக்க":"kotika","கொதிக்கணும்":"kotika","கொதிக்குது":"kotika","கொதிக்கிறது":"kotika","kothika":"kotika","kothikka":"kotika","kothikanum":"kotika","food":"fud","foods":"fud","ஃபுட்":"fud","can":"kaan","cans":"kaan","கேன்":"kaan","கேன்ல":"kaan","health":"hilt","ஹெல்த்":"hilt","tree":"tree","trees":"tree","ட்ரீ":"tree"}
static func words(text: String) -> PackedStringArray:
	var out := PackedStringArray();var plain := text.to_lower()
	for mark in ["?",".",",","!","'","\"","-","।"]: plain = plain.replace(mark," ")
	for word in plain.split(" ",false):
		var sound := key(word)
		if not sound.is_empty(): out.append(sound)
	return out

const ENDS := ["a","la","ku","iku","uku","ila","ula","uta","nka"]
## Every word she knows by itself.
static var _vocab := {}
static func vocab() -> Dictionary:
	if _vocab.is_empty():
		for list: Array in KINDS.values(): for word: String in list: _vocab[key(word)] = true
		for word: String in TAMIL: _vocab[key(word)] = true
		for list: Array in ASK.values():
			for line: String in list: for word in words(line.trim_prefix("=")): _vocab[word] = true
	return _vocab
static func near(heard: String, want: String) -> float:
	if heard==want: return 1.0
	if vocab().has(heard): return 0.0        # a word she knows is that word and not a similar one
	if want.length()>=4 and heard.begins_with(want): return .95        # endings: -la, -ku, -nga
	if want.length()==3 and heard.begins_with(want) and heard.substr(3) in ENDS: return .9
	if want.length()>=4 and heard.length()>=4 and want.begins_with(heard) and want.length()-heard.length()<=2: return .8
	var long := maxi(heard.length(),want.length())
	if long<4 or absi(heard.length()-want.length())>2 or long<8 and heard[0]!=want[0]: return 0.0
	var row := range(want.length()+1)
	for i in heard.length():
		var past: int = row[0];row[0] = i+1
		for j in want.length():
			var keep: int = row[j+1]
			row[j+1] = mini(mini(row[j+1],row[j])+1,past+(0 if heard[i]==want[j] else 1));past = keep
	var off: int = row[want.length()]
	return .66 if off==1 else .5 if off==2 and long>=7 else 0.0

static var _light := {}
static var _rows := []
static func _table() -> Array:
	if _rows.is_empty():
		for word in LIGHT: _light[key(word)] = true
		for id: String in ASK:
			for pattern: String in ASK[id]: _rows.append([id,pattern.begins_with("="),words(pattern.trim_prefix("="))])
	return _rows

## Which topic a sentence is about, or "".
static var _said := {}
static func find(text: String) -> String:
	if _said.is_empty():
		var lines: Dictionary = preload("res://scripts/nova_tamil_ears.gd").SAID
		for id: String in lines: for line: String in lines[id]: _said[line] = id
	if _said.has(text.strip_edges()): return _said[text.strip_edges()]
	var heard := words(text);var best := "";var top := 0.0;var whole := false;var strict := script(text)
	for row in _table():
		var need: PackedStringArray = row[2]
		if row[1]:
			var bare := Array(heard).filter(func(w: String) -> bool: return w not in ["nuva","ta","kiptan"] or w in need)
			if bare.size()!=need.size(): continue
		var sum := 0.0;var used := {}
		for want in need:
			var one := 0.0;var spot := -1
			for index in heard.size():
				var value := 0.0 if used.has(index) else near(heard[index],want)
				if value>one: one = value;spot = index
			used[spot] = true
			if strict and one<.8 and want.length()<6: one = 0.0     # a short word that is only similar is another word
			if need.size()==1 and heard.size()>2 and one<.9: one = 0.0   # one similar word is no subject
			if one<=0.0: sum = 0.0;break
			sum += one*(.45 if _light.has(want) else 1.0+minf(want.length(),8)*.08)
		if sum<=0.0: continue
		if row[1]: sum += .8
		# Every weighty word of his was in the pattern: nothing to add to that.
		if sum>top: top = sum;best = row[0];whole = row[1] or need.size()>=heard.size()
	if whole: return best
	var mixed := _mixed(heard)
	# A named place says more than what is there.
	return best if mixed.is_empty() or best.begins_with("isle_") else mixed

static func _count(heard: PackedStringArray, list: Array, roughly: bool = false) -> int:
	var sum := 0
	for word in heard:
		for known: String in list:
			var want := key(known)
			if want==word or want.length()>=4 and (word.begins_with(want) or roughly and near(word,want)>=.8): sum += 1;break
	return sum
## In which language somebody spoke. Tamil letters alone do not settle it: the
## phone also writes English words with them.
static func spoken(text: String) -> bool:
	if sounds().has(text): return true
	var heard := words(text);var plain := 0
	if not script(text):                             # an English word is never taken for a Tamil one
		var rest := ""
		for word in text.to_lower().replace("?"," ").replace(","," ").replace("."," ").replace("'"," ").split(" ",false):
			if word in ENGLISH: plain += 1
			else: rest += word+" "
		heard = words(rest)
		if heard.is_empty(): return false
	else:                                            # "வேர் இஸ்" is English in Tamil letters
		var rest := ""
		for word in text.split(" ",false):
			if LETTERS._word(word.rstrip(".,?!")).to_lower() in ENGLISH: plain += 1
			else: rest += word+" "
		heard = words(rest)
		if heard.is_empty(): return false
	var tamil := _count(heard,TAMIL);var english := _count(heard,ENGLISH,script(text))
	for sound in heard: if TAMIL_ENDS.any(func(end: String) -> bool: return sound.length()>end.length()+1 and sound.ends_with(end)): tamil += 1
	if script(text): return not (tamil==0 and english+plain>=2 and (english+plain)*2>=heard.size()+plain)
	return tamil>0 and tamil*2>=english+plain

static var lately := false             # his last sentence was Tamil or mixed
static func trails(text: String) -> bool:
	var heard := text.to_lower().replace("."," ").replace(","," ").split(" ",false)
	if heard.size()<2: return false
	var last := heard[-1]
	if script(last): return last.ends_with("ன்னா") or last.ends_with("ஆனா") or last.ends_with("அப்புறம்") or last.ends_with("அதனால") or last.ends_with("மாதிரி") or last.ends_with("மாரி") or key(last) in ["ana","apuram","aparam"]
	return last in OPEN_ENDS

## The thing to make named in the sentence.
static func item(text: String) -> String:
	var heard := words(text);var best := "";var top := 0.0
	for list in [Inventory.ITEM_RECIPES,Inventory.RECIPES]:
		for thing in list:
			var sum := 0.0
			for word in words(str(thing).capitalize()):
				var one := 0.0
				for sound in heard: if sound.length()>=3: one = maxf(one,near(sound,word))
				if one<.66: sum = 0.0;break
				sum += one*word.length()
			if sum>top: top = sum;best = str(thing)
	return best

static var _turn := {}
static func _one(id: String, list: Array) -> String:
	var turn: int = _turn.get(id,randi()%list.size());_turn[id] = turn+1;return list[turn%list.size()]
## Her answer in his language. What stands behind it (the way there) comes too.
static func lines(id: String, english: Array) -> Array:
	if id.is_empty(): return [_one("lost",LOST)]
	var out := []
	if SAY.has(id): out.append(_one(id,SAY[id]))
	for line in english: if LINES.has(line): out.append(LINES[line])
	return out if not out.is_empty() else [_one("lost",LOST)]

## The questions as her own small ears may hear them, without the phone's help.
static var _sounds := {}
static func sounds() -> Dictionary:
	if not _sounds.is_empty(): return _sounds
	var out := {}
	for id: String in ASK:
		for pattern: String in ASK[id]:
			var phrase := pattern.trim_prefix("=")
			if phrase.length()>=9 and " " in phrase: out[phrase] = phrase
	for phrase: String in load("res://scripts/nova_tasks.gd").sounds(): out[phrase] = phrase
	_sounds = out
	return out
