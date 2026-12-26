extends SceneTree
## NOVA in Tamil and in the mix: understood in both ways of writing, answered in
## the language that was spoken, and a sentence that is not over is waited for.
var checks := 0;var failures := 0
func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok: failures += 1;print("FAIL: ",what)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var ta: GDScript = load("res://scripts/nova_tamil.gd");var talk: RefCounted = load("res://scripts/nova_talk.gd").new()
	for pair in [["தண்ணி எங்க இருக்கு","water"],["thanni enga iruku","water"],["எனக்கு ரொம்ப தாகமா இருக்கு","water"],["பாஸ் எங்க இருக்கான்","boss"],["boss எங்க இருக்கு","boss"],["இப்போ என்ன பண்ணணும்","next"],["ippo enna pannanum nova","next"],["அடுத்து என்ன பண்றது","next"],["எனக்கு பசிக்குது","food"],["சாப்பாடு எங்க கிடைக்கும்","food"],["சூட்ட கூப்பிடு","call_suit"],["suit koopidu","call_suit"],["எப்படி பறக்கறது","suit"],["நீ யாரு","who_nova"],["ஒரு ஜோக் சொல்லு","joke"],["வணக்கம்","hello"],["ஹலோ நோவா","hello"],["எப்படி இருக்க","how_are_you"],["ரோபோவ எப்படி அடிக்கிறது","beat_robots"],["நம்ம எங்க இருக்கோம்","where_we"],["மரம் எப்படி வெட்டுறது","wood"],["சுறா வருது","shark"],["எனக்கு பயமா இருக்கு","scared"],["ரொம்ப நன்றி","thanks"],["எரிமலை எங்க இருக்கு","isle_volcano"],["temple island எப்படி போறது","isle_temple"],["அடி பட்டுடுச்சு","heal"],["துப்பாக்கி வேணும்","weapon"],["சரி","okay"],["இல்ல","no"],["ஆமா","yes"],["மழை வருமா","weather"],["வீடு எப்படி கட்டுறது","craft"],["திரும்ப சொல்லு","again"],["எங்க அம்மா எங்க","mother"],["வாட்டர் எங்க இருக்கு","water"]]:
		check(ta.find(pair[0])==pair[1],"%s -> %s, not %s"%[pair[0],pair[1],ta.find(pair[0])]);check(ta.spoken(pair[0]) or not " " in pair[0],"It is Tamil: "+pair[0])
	for line in ["where is the water","what should i do now","how do i kill the boss","tell me a joke","I need food","வேர் இஸ் த வாட்டர்"]: check(not ta.spoken(line),"It is English: "+line)
	for line in ["i want to go to the","ஆனா","naan volcano ku poitu appuram","எனக்கு தண்ணி வேணும் அப்புறம்"]: check(ta.trails(line) or not " " in line,"He goes on after: "+line)
	check(not ta.trails("where is the water") and not ta.trails("தண்ணி எங்க இருக்கு"),"A whole question is whole")
	# The way he really asks: topic|sentence, and talk that is not meant for her has no topic.
	var asked := FileAccess.get_file_as_string((get_script() as Script).resource_path.get_base_dir().path_join("data/nova_tamil_lines.txt")).split("\n",false)
	check(asked.size()>100,"The list of sentences is there")
	for line in asked:
		var row := line.split("|");check(ta.find(row[1])==row[0] and ta.spoken(row[1]),"%s -> %s, not %s"%[row[1],row[0],ta.find(row[1])])
	for id in ta.ASK: check(talk.TOPICS.has(id),"Topic "+id)
	for id in talk.TOPICS: check(ta.SAY.has(id) or talk.TOPICS[id].has("kind"),"Tamil answer for "+id)
	var spoken := []
	for list in [talk.NOW.values(),talk.WAY.values(),talk.FAR,talk.AT_SEA,talk.HERE.values(),talk.BODY.values(),talk.HOURS,talk.SKY,talk.ALARM.values(),[talk.BELOW,talk.CALM,talk.RECIPE]]: spoken.append_array(list)
	for line in spoken: check(ta.LINES.has(line),"Tamil for: "+line)
	# Every Tamil sentence has her own recorded voice, to its end; what he said himself is read by the phone.
	var box: GDScript = load("res://scripts/voice_box.gd");var mute := 0
	var tamil_lines: Array = ta.LINES.values()+ta.LOST
	for id in ta.SAY: tamil_lines.append_array(ta.SAY[id])
	for line in tamil_lines: if box.parts("NOVA",line).is_empty() or not box.left("NOVA",line).is_empty(): mute += 1;print("NO VOICE: ",line)
	check(mute==0,"Her Tamil is recorded (%d of %d are not)"%[mute,tamil_lines.size()])
	check(box.left("NOVA","கேப்டன், நேரம் ஆச்சு! மீன் சமைக்கணும்")=="மீன் சமைக்கணும்","His own words follow the recording")
	print("NOVA TAMIL SMOKE: %d checks, %d failures"%[checks,failures]);quit(int(failures>0))
