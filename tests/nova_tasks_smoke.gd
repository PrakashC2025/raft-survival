extends SceneTree
## What NOVA does when she is told to: reminders, places, lessons, videos, her
## battery and her repair, and what he said shown in Latin letters.
var checks := 0
var failures := 0
func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok: failures += 1;push_error("FAIL: "+what)
func _initialize() -> void: run.call_deferred()
func frames(count: int) -> void: for frame in count: await process_frame
func run() -> void:
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player: CharacterBody3D = get_first_node_in_group("player")
	for frame in 3000:
		await process_frame
		if player.restoration_complete: break
	player.get_node("Cinematics").skip();player.get_node("Cinematics").allow = false;await frames(10)
	var tasks: Node = player.get_node("CanvasLayer/NovaMic/Tasks");var talk: RefCounted = player.get_node("CanvasLayer/NovaMic").talk
	var kind := load("res://scripts/nova_tasks.gd")
	# ---- understands English and Tanglish
	for line: Array in [["remind me to cook fish in 5 minutes","remind"],["5 nimishathula meen samaikanum nu nyabagapaduthu","remind"],["remember this place as shark bay","place"],["indha idatha nyabagam vechuko","place"],["start recording","record"],["record a video called first island","record"],["video eduthuko","record"],["stop recording","stop"],["show my videos","show"]]:
		var job: Dictionary = kind.order(line[0]);check(str(job.get("do",""))==line[1],"\"%s\" is understood (%s)"%[line[0],job])
	for line: String in ["what should i do next","enna panrathu ippo","where is the boss","how do i boil water","thanni epdi suda vaikurathu","joke sollu"]: check(kind.order(line).is_empty(),"\"%s\" stays a question (%s)"%[line,kind.order(line)])
	# ---- reminds at the time
	tasks.handle("remind me to cook fish in 1 minute",talk);check(tasks.reminders.size()==1 and absf(tasks.reminders[0].left-60.0)<1.0 and "cook" in tasks.reminders[0].what,"A reminder for one minute (%s)"%str(tasks.reminders))
	tasks._process(30.0);tasks._process(1.0);check(tasks.reminders.size()==1,"It waits");tasks._process(31.0);check(tasks.reminders.is_empty(),"It comes when the time is up")
	tasks.handle("remind me to sleep",talk);check(tasks.reminders.is_empty() and not tasks._pending.is_empty(),"Without a time she asks for it")
	tasks.handle("at 9 pm",talk);check(tasks.reminders.size()==1 and tasks.reminders[0].clock=="game" and absf(tasks.reminders[0].at-21.0)<.05,"The answer is the time (%s)"%str(tasks.reminders))
	# ---- places
	tasks.handle("remember this place as shark bay",talk);check(tasks.places.size()==1 and tasks.places[0].name=="shark bay","The place is kept (%s)"%str(tasks.places))
	var away: Vector3 = player.global_position;tasks.handle("take me to shark bay",talk);check(player.get_node("CanvasLayer/OwnMark").following() or player.global_position.distance_to(away)<9.0,"She shows the way there")
	# ---- lessons
	tasks.handle("remember that the storage key is under the red barrel",talk)
	var said: Dictionary = tasks.handle("where is the storage key",talk);check(not said.is_empty() and "red barrel" in str(said.lines),"She answers with what he taught (%s)"%str(said))
	# ---- the save
	var data: Dictionary = JSON.parse_string(JSON.stringify(tasks.save_state()));tasks.restore_state({});check(tasks.places.is_empty(),"Empty data gives empty lists")
	tasks.restore_state(data);check(tasks.places.size()==1 and tasks.reminders.size()==1 and tasks.taught.size()==1,"Everything comes back from the save")
	tasks.restore_state({"places":[1,{"name":3}],"reminders":"x","taught":[{"kind":"fact"}]});check(tasks.places.is_empty() and tasks.reminders.is_empty() and tasks.taught.is_empty(),"Broken data is left out")
	# ---- a video cannot be made here, and she says so
	var film: Dictionary = tasks.handle("start recording",talk);check(not film.is_empty() and not tasks.film.on(),"Without a phone she says that she cannot record (%s)"%str(film.get("lines")))
	# ---- battery and damage
	var nova: Node = player.get_node("RobotDirector").nova();check(nova!=null,"NOVA is there")
	if nova!=null:
		nova.charge = .5;nova.strain = 0.0;check(not nova.mute(),"She speaks with half a battery")
		nova.strain = 1.0;check(nova.mute(),"Broken in a fight she is silent")
		inv.add("Metal",5);inv.add("Wire",5);inv.add("Battery",2);inv.add("Robot Scrap",5);var note: String = nova.mend();check(not nova.mute(),"Mended with parts she speaks again (%s)"%note)
	# ---- what he said, in Latin letters
	var letters := load("res://scripts/nova_letters.gd");var latin := ""
	for method in letters.get_script_method_list(): if method.name in ["latin","write","tanglish"]: latin = method.name
	check(not latin.is_empty(),"There is a Tanglish writer")
	if not latin.is_empty():
		var shown: String = letters.call(latin,"இப்போ என்ன பண்றது");var plain := true
		for i in shown.length(): if shown.unicode_at(i)>=0x0B80 and shown.unicode_at(i)<=0x0BFF: plain = false
		check(plain and "enna" in shown.to_lower(),"Tamil is shown in Latin letters (%s)"%shown)
	print("NOVA TASKS: %d checks, %d failures"%[checks,failures]);quit(1 if failures>0 else 0)
