extends SceneTree
## Island side missions in the real main scene, with isolated storage: offers on
## all eight islands, every mission kind from marker to reward, hiding, failing,
## the day's rest and next-island hint, the search party rules and the save.
var checks := 0
var failures := 0
var player: CharacterBody3D
var inv: Node
var progress: Node
var side: Node
var director: Node

func _initialize() -> void:
	create_timer(420.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int=2) -> void:
	for unused in count: await physics_frame
func go_to(name: String) -> void:
	for index in progress.CHAPTERS.size():
		if progress.CHAPTERS[index][0]==name: progress.level = index+1
## The missions are stepped by hand so timers do not depend on the frame rate.
func pump(seconds: float) -> void:
	var left := seconds
	while left>0.0:
		side._play(.2);side.update(.2)
		left -= .2
		await physics_frame
func stand(at: Vector3) -> void:
	player.global_position = at+Vector3.UP*1.0
	player.velocity = Vector3.ZERO
func clear_robots() -> void:
	for robot in director.robots(): robot.free()
func kill(robot: Node3D) -> void:
	for unused in 3:
		if is_instance_valid(robot) and not robot.dying: robot.take_hit(99999.0,robot.chest(),player)
## Ashore on the island until it offers its job; the named kind comes first.
func offer_on(name: String, kind: String) -> bool:
	side._clear();clear_robots()
	side.turn[name] = side.ISLANDS[name].find(kind)
	side.rest.erase(name)
	var island: Node3D = side.islands()[name]
	player.global_position = island.global_position+Vector3(0,30,6)
	for unused in 600:
		await physics_frame
		if island.get("prepared")==false: continue
		var at: Vector3 = side.find_spot(island,unused,.8,0.0)
		if not at.is_finite(): continue
		stand(at)
		await ticks(2)
		side.update(.2)
		if side.state=="offer": return side.kind==kind
	return false
func accept() -> bool:
	stand(side.site+Vector3(1.0,0,0))
	await ticks(2)
	side.update(.2)
	return side.state=="active"
func hold(seconds: float) -> void:
	Input.action_press("interact")
	await pump(seconds)
	Input.action_release("interact")
func bag(item: String) -> int: return int(inv.total(item))

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory");inv.new_game_reset(true)
	var stats := root.get_node("Stats");stats.enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	await ticks(60)
	progress = player.get_node("SurvivalProgression");side = player.get_node("IslandMissions");director = player.get_node("RobotDirector")
	player.set_physics_process(false);side.set_process(false);director.set_process(false);progress.set_process(false)
	player.get_node("StoryMissions").set_process(false)
	# Missions come with no weapon and early chapters, but only quiet ones.
	go_to("MAKE CAMP")
	check(not side.combat_allowed() and side.next_kind("Driftwood Cay")=="crate","No fights before the story wakes the machines")
	check(side.next_kind("Home Isle")=="crate" and side.next_kind("Winter Isle")=="cable","Every island still has a quiet job early on")
	go_to("REEF HUNTER")
	for item in inv.items.keys(): if item in side.WEAPONS: inv.remove(item,inv.total(item))
	check(not side.combat_allowed(),"No fights without a weapon")
	inv.add("Scrap Rifle",1)
	check(side.combat_allowed(),"Armed after the first scouts, fights are offered")
	var all: Dictionary = side.islands()
	check(all.size()==8,"All eight islands are known: "+str(all.keys()))
	# ---- an offer on every island, on dry open ground
	for name in side.ISLANDS:
		var wanted: String = side.ISLANDS[name][0]
		var got := await offer_on(name,wanted)
		var on: Node3D = side.islands()[name]
		var dry: bool = got and side.site.y>director.effects.surfaces.height(side.site)+.5 and Vector2(side.site.x-on.global_position.x,side.site.z-on.global_position.z).length()<float(on.get_meta("arrival_radius"))
		check(dry,"%s offers %s on dry ground"%[name,wanted])
		if got: check(side.card_title.begins_with("SIDE MISSION") and side.marker.is_finite() and side.root.get_node_or_null("SignalPost")!=null,name+" shows the card, the marker and the signal post")
	# ---- hiding
	check(await offer_on("Home Isle","crate"),"The supply drop is offered again")
	side.hide_offer()
	await accept()
	check(side.state=="offer" and side.card_title.is_empty() and not side.marker.is_finite(),"A hidden offer shows nothing and does not start")
	# ---- supply drop
	clear_robots()
	check(await offer_on("Home Isle","crate") and await accept(),"Walking to the marker starts the supply drop")
	check(side.caption().is_empty(),"The pod cannot be opened while it is falling")
	await pump(6.0)
	stand(side.site+Vector3(1.0,0,0));await ticks(2)
	check(side.caption()=="HOLD · OPEN" and player.can_interact_now() and player.interaction_caption()=="HOLD · OPEN","USE offers to open the pod")
	var medkits := bag("Medkit")
	clear_robots();side._queue.clear()
	await hold(3.6)
	check(side.state=="idle" and bag("Medkit")==medkits+1 and int(side.done.get("Home Isle",0))==1,"Holding USE opens the pod and pays the reward")
	check(float(side.rest["Home Isle"])>side.now()+23.0 and side.turn["Home Isle"]==1,"The island rests a day and takes its next job in turn")
	check(not side.hint.is_empty() and side.hint!="Home Isle" and side.islands()[side.hint].has_meta("side_signal"),"A signal points to another island: "+side.hint)
	side.update(.2)
	check(side.state=="idle","A resting island offers nothing")
	# ---- drill
	clear_robots()
	check(await offer_on("Driftwood Cay","drill") and await accept(),"The drill job starts")
	var drill: Node3D = side.machine
	check(is_instance_valid(drill) and drill.has_method("take_hit") and drill.collision_layer&2!=0 and drill.max_health>=400.0,"The drill is a solid machine with health")
	await pump(5.0)
	check(side.living()>=1 and director.robots().size()<=director.MAX_ACTIVE,"Robots guard the drill, within the limit")
	drill.take_hit(350.0,drill.chest(),player)
	await pump(1.0)
	check(drill.health<drill.max_health*.5 and side.card_note.begins_with("Drill 4"),"Hits wear the drill down and show on the card")
	drill.take_hit(9999.0,drill.chest(),player)
	await ticks(3)
	check(side.state=="idle" and int(side.done.get("Driftwood Cay",0))==1,"The drill explodes and the job is done")
	# ---- relay hack
	clear_robots()
	check(await offer_on("Reef Isle","relay") and await accept(),"The relay job starts")
	stand(side.site+Vector3(1.3,0,0));await ticks(2)
	check(side.caption()=="HOLD · HACK","USE offers the hack")
	await hold(6.0)
	var part: float = side.progress_value
	await pump(3.0)
	check(part>5.0 and side.progress_value==part and side.living()>=1,"The hack keeps its progress and brings scouts")
	await hold(14.0)
	check(side.state=="idle" and int(side.done.get("Reef Isle",0))==1,"The relay is hacked")
	# ---- beacon
	clear_robots()
	check(await offer_on("Far Cove","beacon") and await accept(),"The beacon job starts")
	for second in 84:
		if side.state!="active": break
		await pump(1.0)
		for robot in director.robots(): kill(robot)
	check(side.state=="idle" and int(side.done.get("Far Cove",0))==1,"Holding the beacon through the waves completes it")
	# ---- beacon lost
	clear_robots()
	side.done.erase("Far Cove")
	check(await offer_on("Far Cove","beacon") and await accept(),"The beacon is offered again")
	await pump(3.0)
	side.integrity = 0.2
	for robot in director.robots():
		robot.set_physics_process(false);robot.global_position = side.site+Vector3(3,3,0)
	await pump(1.0)
	check(side.state=="idle" and not side.done.has("Far Cove") and side.turn["Far Cove"]==0,"A broken beacon fails gently and keeps its turn")
	check(float(side.rest["Far Cove"])>side.now() and float(side.rest["Far Cove"])<side.now()+2.0,"It can be retried soon")
	# ---- scout squad
	clear_robots()
	check(await offer_on("Spring Isle","squad") and await accept(),"The scout squad job starts")
	for second in 40:
		if side.state!="active": break
		await pump(1.0)
		for robot in director.robots(): kill(robot)
	check(side.state=="idle" and int(side.done.get("Spring Isle",0))==1,"Destroying the marked squad completes it")
	# ---- cable
	clear_robots()
	check(await offer_on("Winter Isle","cable") and await accept(),"The cable job starts")
	check(side.points.size()>=3 and side.root.get_node_or_null("CableRun")!=null,"Markers and a cable lead away: %d points"%side.points.size())
	var count: int = side.points.size()
	for index in count-1:
		stand(side.points[index].at);await ticks(2);await pump(.4)
	check(side.points[count-2].done and not side.points[count-1].done,"Each marker is passed by walking to it")
	stand(side.points[count-1].at+Vector3(1.0,0,0));await ticks(2)
	check(side.caption()=="HOLD · PULL","The buried core is pulled with USE")
	await hold(4.6)
	check(side.state=="idle" and int(side.done.get("Winter Isle",0))==1,"The core completes the cable job")
	# ---- race against the clock
	clear_robots()
	check(await offer_on("Volcano Isle","race") and await accept(),"The charge job starts")
	check(side.points.size()==4 and side.progress_value>20.0,"Four charges and a fair clock: %d s"%int(side.progress_value))
	for point in side.points.duplicate():
		if side.state!="active": break
		stand(Vector3(point.at)+Vector3(.8,0,0));await ticks(2);await hold(1.4)
	check(side.state=="idle" and int(side.done.get("Volcano Isle",0))==1,"All four charges disarmed in time")
	clear_robots()
	side.done.erase("Volcano Isle")
	check(await offer_on("Volcano Isle","race") and await accept(),"The charges are set again")
	side.progress_value = .3
	await pump(1.0)
	check(side.state=="idle" and not side.done.has("Volcano Isle"),"Running out of time fails the race")
	# ---- samples, with a full bag
	clear_robots()
	check(await offer_on("Reef Isle","samples") and await accept(),"The sample job starts")
	var kept: Array = inv.slots.duplicate(true)
	for point in side.points.duplicate():
		if side.state!="active": break
		if side._left()==1:
			for slot in inv.slots.size(): if inv.slot_empty(slot): inv.add("Harpoon" if slot%2==0 else "Arrow",999)
			for item in ["Kapok Seed","Bamboo Seed","Medkit"]: inv.remove(item,inv.total(item))
			for unused in 60: inv.add("Coconut",99);inv.add("Banana",99)
		stand(Vector3(point.at)+Vector3(.8,0,0));await ticks(2);await hold(2.2)
	check(side.state=="idle","All samples are taken")
	check(not side.spill.is_empty() and side.spill.island=="Reef Isle","What does not fit waits in a crate")
	var waiting: Dictionary = side.spill.duplicate(true)
	# ---- save and restore
	side.stay = 640.0
	var saved: Dictionary = JSON.parse_string(JSON.stringify(side.save_state()))
	side.restore_state({})
	check(side.turn.is_empty() and side.rest.is_empty() and side.spill.is_empty(),"A save without missions gives a clean start")
	side.restore_state(saved)
	check(int(side.done["Home Isle"])==1 and side.turn["Home Isle"]==1 and float(side.rest["Home Isle"])>side.now() and side.stay==640.0 and side.spill.items.size()==waiting.items.size(),"Turns, rests, stay time and the waiting crate survive a save")
	side.restore_state({"turn":"x","rest":{"Nowhere":4},"stay":1.0e30,"spill":{"items":5}})
	check(side.turn.is_empty() and side.rest.is_empty() and side.stay<=side.STAY_LIMIT and side.spill.is_empty(),"Damaged data is ignored")
	side.restore_state(saved)
	player.call("_write_save","main")
	check(inv.loaded_meta.get("island_missions",{}) is Dictionary and player.get_node("IslandMissions").save_state().has("turn"),"The game save carries the missions")
	inv.slots = kept
	inv.new_game_reset(true);inv.add("Scrap Rifle",1)
	stand(Vector3(float(side.spill.p[0]),float(side.spill.p[1]),float(side.spill.p[2]))+Vector3(1.0,0,0));await ticks(2)
	side.update(.2)
	check(side.caption()=="TAKE SUPPLIES" and side.use() and side.spill.is_empty(),"The crate is emptied once there is room")
	# ---- search party
	clear_robots();side._clear()
	var on: Node3D = side.islands()["Reef Isle"]
	stand(side.find_spot(on,3,.8,0.0));await ticks(2)
	side.rest["Reef Isle"] = side.now()+24.0
	player.survival_day = 1
	side.stay = 0.0;side._stay_island = "Reef Isle";side._warned = false
	await pump(1.0)
	check(side.stay>0.5,"Time on one island is counted")
	side.stay = side.STAY_LIMIT-side.WARN_AHEAD
	await pump(1.0)
	check(not side._warned and director.robots().is_empty(),"No search party in the first days")
	player.survival_day = 5
	side.rest["Reef Isle"] = side.now()+24.0
	go_to("BOAR COUNTRY") ;go_to("MAKE CAMP")
	check(not side.party_allowed(),"No search party in the early chapters")
	go_to("REEF HUNTER")
	inv.remove("Scrap Rifle",inv.total("Scrap Rifle"))
	for item in side.WEAPONS: inv.remove(item,inv.total(item))
	check(not side.party_allowed(),"No search party before the survivor has a weapon")
	inv.add("Scrap Rifle",1)
	player.get_node("LandBuilder").underground.inside = true
	check(not side.party_allowed(),"No search party inside a bunker")
	player.get_node("LandBuilder").underground.inside = false
	var boss: Node3D = director.spawn("Warden",side.standing_on().global_position+Vector3.UP*40.0)
	boss.set_physics_process(false)
	check(side.boss_fight() and not side.party_allowed(),"No search party during a boss fight")
	boss.free()
	var sky := current_scene.get_node("Sky3D");sky.set("current_time",12.0)
	side.rest["Reef Isle"] = side.now()+24.0
	side.stay = side.STAY_LIMIT-side.WARN_AHEAD;side._warned = false
	await pump(1.0)
	check(side._warned and director.robots().is_empty(),"Nova warns before anything comes")
	await pump(side.WARN_AHEAD-4.0)
	check(director.robots().is_empty(),"The party does not come early")
	await pump(6.0)
	var number: int = director.robots().size()
	check(number>0 and number<=3 and side.stay<60.0,"Then a small search party arrives: %d"%number)
	clear_robots()
	side.stay = 500.0
	player.global_position += Vector3(0,40,0)
	await ticks(2)
	for index in 190: side._patrol(1.0,null)
	check(side.stay==0.0,"A voyage resets the stay")
	# ---- leaving
	clear_robots()
	side.rest.clear()
	check(await offer_on("Driftwood Cay","squad") and await accept(),"Another job starts")
	player.global_position += Vector3(400,10,0)
	await ticks(2);side.update(.2)
	check(side.state=="idle" and side.root==null,"Sailing away gives the job up and frees its props")
	await ticks(3)
	check(current_scene.get_node_or_null("IslandMission")==null,"No mission props are left behind")
	print("%d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
