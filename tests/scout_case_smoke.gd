extends SceneTree
## The scout that only looks: caught = its secrets, shot or left alone = a hunt.
var checks := 0
var failures := 0
func ok(what: bool, text: String) -> void:
	checks += 1
	if not what: failures += 1;push_error("FAIL: "+text);print("FAIL: "+text)
func frames(count: int) -> void:
	for step in count: await process_frame
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var bag := root.get_node("Inventory");bag.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player: CharacterBody3D = get_first_node_in_group("player")
	while not player.restoration_complete: await process_frame
	await frames(20)
	player.get_node("Cinematics").allow = false
	var progress := player.get_node("SurvivalProgression");progress.level = 20
	bag.add("Spear",1);bag.add("Rope",3)
	var case: Control = player.get_node("CanvasLayer/ScoutCase");var director := player.get_node("RobotDirector");var jobs := player.get_node("IslandMissions")
	director.stand_down = 0.0
	ok(case.send() and case.spying(),"A lone scout comes to look")
	var scout: Node3D = case._spy
	scout.global_position = player.global_position+Vector3(0,4,-8)
	await frames(40)
	ok(case.scan>0.0 and case._beam.visible,"Its beam scans him: %.2f"%case.scan)
	ok(scout.state!="burst" and "SCOUT" in str(director.threat().title),"It does not shoot, and the task says what to do: "+str(director.threat()))
	var floating : GDScript = load("res://scripts/floating_things.gd")
	ok(floating.loose(scout) and floating.afloat(scout) and floating.all(self).has(scout),"The rope gun can catch it in the air")
	var scrap: int = bag.count_of("Robot Scrap") if bag.has_method("count_of") else 0
	floating.take(player,scout);await frames(3)
	ok(not case.spying() and not case.origin.is_empty() and case.place().is_finite(),"Caught: NOVA knows where it came from ("+case.origin+")")
	ok(case.plan.get("knows")==true and case.panel.has_area() or DisplayServer.get_name()=="headless","The map of its memory opens")
	ok(bag.has("Robot Scrap",4),"It is taken apart (%d before)"%scrap)
	ok(jobs.next_kind(case.origin)=="relay","That island has the relay job next")
	var state: Dictionary = JSON.parse_string(JSON.stringify(case.save_state()));var from: String = case.origin
	case.restore_state(state);ok(case.origin==from and case.plan.knows,"It is kept in the save")
	case.restore_state({"alert":"x","plan":[],"origin":7,"peace":INF});ok(case.alert==0 and case.origin=="","A broken save does no harm")
	case.restore_state(state)
	case.relay_down(from);ok(case.peace>600.0 and case.plan.is_empty() and case.origin=="","Relay down: long quiet")
	ok(not case.send(),"No scout in the quiet time");case.peace = 0.0
	# Shot: AEON knows, and a hunt follows.
	ok(case.send(),"Another scout");scout = case._spy;scout.take_hit(5.0,scout.chest(),player);await frames(4)
	ok(case.alert==1 and case.plan.count==2 and not scout.watching,"A shot raises the alarm, and it fights back")
	scout.take_hit(500.0,scout.chest(),player);await frames(4)
	ok("HUNT" in str(director.threat().get("title","")),"The hunt is announced: "+str(director.threat()))
	case.plan.left = .1
	for wait in 200:
		if not director.robots().is_empty(): break
		await process_frame
	ok(director.robots().size()==2 and case._fight,"Two hunters come")
	for hunter in director.robots(): hunter.take_hit(500.0,hunter.chest(),player)
	for wait in 60:
		if not case._fight: break
		await process_frame
	ok(not case._fight and case.alert==1,"Beaten; the alarm stays for a while")
	# Left alone it finishes its picture and attacks.
	director._fight_quiet = 99.0
	for wait in 200:
		if case.send(): break
		await process_frame
	scout = case._spy;case.scan = .995;scout.global_position = player.global_position+Vector3(0,4,-8);await frames(30)
	ok(not scout.watching and case.alert==2,"Left alone, it attacks and calls the others")
	print("SCOUT CASE SMOKE: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
