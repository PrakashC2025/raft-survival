extends SceneTree
## The six boss machines: story wiring, knee armour, hook, climb, seals, hatch,
## core, being thrown off, dying in the fight, and what a save remembers.
var checks := 0
var failures := 0
var player: CharacterBody3D
var director: Node
var rider: Node
var progress: Node
var inv: Node
var stats: Node
func _initialize() -> void:
	create_timer(200.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int=2) -> void:
	for unused in count: await physics_frame
func until(test: Callable, limit: int) -> bool:
	for unused in limit:
		if test.call(): return true
		await physics_frame
	return bool(test.call())
func island(label: String) -> Node3D:
	for found in get_nodes_in_group("island"):
		if str(found.get_meta("map_label",""))==label: return found
	return null
## Stands the survivor on firm ground beside a point.
func stand(at: Vector3) -> void:
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*14.0,at+Vector3.DOWN*14.0,1,[player.get_rid()]))
	player.global_position = (Vector3(hit.position) if not hit.is_empty() else at)+Vector3.UP*.95
	player.velocity = Vector3.ZERO
	player.get_node("TreeClimber")._grace = 4.0       # being placed is not a fall

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	inv = root.get_node("Inventory");inv.new_game_reset(true)
	stats = root.get_node("Stats");stats.enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	await ticks(40)
	director = player.get_node("RobotDirector");rider = player.get_node("TitanRider");progress = player.get_node("SurvivalProgression")
	inv.add("Spear",1)
	# ---- story
	var kinds: Dictionary = load("res://scripts/titan_kinds.gd").KINDS
	var steps: Dictionary = load("res://scripts/story_missions.gd").STEPS
	var places := {};var names := {}
	for index in progress.CHAPTERS.size(): names[progress.CHAPTERS[index][0]] = progress.CHAPTERS[index][2]
	for chapter in steps:
		if not steps[chapter].has("titan"): continue
		var kind: String = steps[chapter].titan
		places[steps[chapter].island] = kind
		check(kinds.has(kind) and kinds[kind].place==steps[chapter].island and names.get(chapter,{}).has("titan:"+kind) and island(steps[chapter].island)!=null and load("res://scripts/story_radio.gd").START.has(chapter),"%s guards %s and its chapter counts it"%[kind,steps[chapter].island])
	check(places.size()==6 and kinds.size()==6,"Six islands, six different titans")
	var crests := {}
	for kind in kinds: crests[kinds[kind].crest] = 1;crests[str(kinds[kind].moves)+kinds[kind].burst] = 1
	check(crests.size()==12,"Every titan has its own crown and its own way to fight")
	progress.restore_state({"level":21,"chapter":"THE BURIED TEMPLE","events":{}})
	check(progress.CHAPTERS[progress.level-1][0]=="THE BURIED TEMPLE","A save from before the titans continues at its own chapter")
	# ---- the first titan wakes for the story
	for index in progress.CHAPTERS.size():
		if progress.CHAPTERS[index][0]=="THE REEF WAKES": progress.level = index+1
	director.next_raid = 9999.0
	var reef := island("Reef Isle")
	var spot: Vector3 = player.get_node("TreasureHunt").find_spot(reef,2)
	if not spot.is_finite():
		player.global_position = reef.global_position+Vector3.UP*9.0;await ticks(30)
		spot = player.get_node("TreasureHunt").find_spot(reef,2)
	stand(spot);await ticks(20)
	check(director.titan()==null,"The giant sleeps while the story is still talking")
	director._story_wait = 0.0
	player.get_node("StoryMissions").refresh();director._story_name = "THE REEF WAKES"
	director._story_wait = .2
	check(await until(func() -> bool: return director.titan()!=null,400),"Reefback stands up when the survivor is on Reef Isle")
	var foe: Node3D = director.titan()
	if foe==null: finish();return
	check(foe.species=="Reefback" and int(progress.events.get("supply:Reefback",0))==1,"Supplies are handed over once before the fight")
	check(await until(func() -> bool: return foe.act!="wake",600),"It finishes rising")
	var lowest := INF
	for leg in foe.visual.legs: lowest = minf(lowest,leg[2].global_position.y-foe.global_position.y)
	check(lowest>-.1 and lowest<1.2*foe.size,"Its feet are on the ground (%.2f)"%lowest)
	# A crab carries its head low: measure the whole body.
	var top := 0.0
	for part in foe.visual.parts:
		if part.mesh!=null: top = maxf(top,(part.global_transform*part.mesh.get_aabb()).end.y-foe.global_position.y)
	check(top>4.0,"It towers over the survivor (%.1f m)"%top)
	# ---- every blow is shown before it lands, and can be left
	stats.enabled = true;stats.reset()
	foe.set_physics_process(false)
	for move in ["slam","sweep","burst","line","throw","charge"]:
		foe.global_position = foe.home;foe._start(move)
		var ahead: Vector3 = foe.global_position-foe.global_basis.z*3.6*foe.size
		stand(ahead);stats.reset();await ticks(8)
		var warned := 0;var hurt := 0
		for frame in 260:
			foe._physics_process(1.0/60.0);await physics_frame
			if stats.health<99.0: hurt = frame;print(move," hurt ",stats.health," act ",foe.act," t ",foe._t," fall ",player.get_node("TreeClimber")._peak-player.global_position.y);break
			if foe.act=="walk": break
			if foe._marks.size()>0 and warned==0: warned = frame
		var lead := hurt/60.0
		check(hurt==0 or lead>.7,"%s gives time to move (%.2f s)"%[move,lead])
		if move in ["slam","sweep"]: check(hurt>0,"%s hurts whoever stays"%move)
		foe._marks.clear()
		for rock in foe._rocks: rock.node.queue_free()
		foe._rocks.clear();foe._start("walk");player.velocity = Vector3.ZERO
	foe.set_physics_process(true);stats.enabled = false;stats.reset()
	# ---- knees
	foe._start("walk");foe._rest = 99.0
	foe.knees.assign([foe.knee_full,foe.knee_full])      # Nova may have been shooting by now
	check(not foe.strike("torso",500.0,foe.global_position) and foe.knees[0]==foe.knee_full,"Bare armour shrugs a bullet off")
	check(not foe.strike("seal0",500.0,foe.global_position) and foe.seals[0]==foe._seal_full,"The seals cannot be reached from below")
	stand(foe.global_position-foe.global_basis.z*8.0);await ticks(6)
	var ray := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(foe.knee_point(0)-foe.global_basis.z*1.2,foe.knee_point(0)+foe.global_basis.z*.4,3,[player.get_rid()]))
	check(not ray.is_empty() and ray.collider.get("part")=="knee0","A shot at the knee meets the plate (%s)"%[ray.get("collider",null) if ray.is_empty() else ray.collider.get("part")])
	check(not foe.can_hook() and rider.caption()!="HOOK THE LEG","The hook finds no hold while the plates are whole")
	(foe._bodies.knee0 as Node).take_hit(foe.knee_full*.5,foe.knee_point(0),player)
	check(foe.bar()[0]>.44 and foe.bar()[0]<.56,"The bar shows half a plate left (%s, act %s)"%[foe.bar(),foe.act])
	foe._start("reel");foe.strike("knee0",foe.knee_full*.3,foe.knee_point(0))
	check(foe.knees[0]<=0.0 and not foe.visual.knees[0].visible,"A staggered titan takes double and the plate comes off")
	foe.take_hit(999.0,foe.knee_point(1),player)
	check(foe.knees_broken() and rider.caption()=="HOOK THE LEG" and player.can_interact_now(),"Both plates gone: the button offers the hook")
	rider.use()
	check(foe.act=="hooked","The rope goes round its leg")
	check(await until(func() -> bool: return foe.phase=="seals",400),"It falls to its hands and knees")
	await ticks(60)
	check(foe.head_at().y-foe.global_position.y<4.2*foe.size,"Its back is low enough to climb")
	# ---- its back
	stand(foe.visual.pelvis.global_position+foe.global_basis.x*2.2*foe.size);await ticks(4)
	check(rider.caption()=="CLIMB UP","CLIMB UP appears beside it")
	rider.use();await ticks(70)
	check(rider.active and player.global_position.distance_to(rider.seat())<.15,"The survivor stands on its moving back")
	check(player.global_position.y-foe.global_position.y>2.2*foe.size,"High above the ground")
	var before: Vector2 = rider.at
	for index in 2:
		var way := -1.0 if index==0 else 1.0
		foe._buck_wait = 60.0
		# Walk there the way a thumb would: a little at a time over firm stone.
		for unused in 400:
			var goal := Vector2(way*1.05,2.45)
			var step: Vector2 = (goal-rider.at).limit_length(.03)
			if step.length()<.01 or rider._near_seal()==index: break
			rider.at += step;await physics_frame
		check(rider._near_seal()==index and rider.caption()=="BREAK LOCK","Lock %d is in reach from the shoulder"%index)
		for blow in foe._seal_full:
			rider.use();await ticks(60)
		check(foe.seals[index]<=0,"Lock %d breaks after %d blows"%[index,foe._seal_full])
	check(before!=rider.at and foe.phase=="core","With both seals gone the core is next")
	# ---- hold on
	foe._buck_wait = 1.0;await ticks(4)
	check(rider.caption()=="HOLD ON","A warning comes before it bucks")
	rider.use();await ticks(80)
	check(rider.active,"Holding on keeps the survivor up there")
	foe._buck = 0.0;rider.grip = 0.0;foe._buck_wait = .05;await ticks(12)
	check(not rider.active,"Letting go means being thrown off")
	await ticks(90)
	check(player.global_position.distance_to(foe.global_position)<20.0,"and landing near it, not out at sea")
	stand(foe.visual.pelvis.global_position+foe.global_basis.x*2.2*foe.size);await ticks(4);rider.use();await ticks(70);foe._buck_wait = 90.0
	# ---- core
	rider.at = Vector2(.9,1.2);await ticks(3)
	check(not foe.strike("core",500.0,foe.core_point()) and rider.caption()=="HOOK HATCH","A shut hatch protects the core")
	rider.use();await ticks(50)
	check(foe.hatch>0.0 and foe._open>.9 and foe.visual.lid.rotation.x<-1.5 and rider.caption()=="STRIKE CORE","The hook swings the hatch open")
	rider.use();await ticks(60)
	check(foe.core_left<=foe._core_full-.99,"A blow reaches the core")
	foe.hatch = .01;await ticks(40);foe._buck_wait = 90.0
	check(foe._open==0.0 and rider.caption()=="HOOK HATCH","The hatch falls shut again")
	var scrap: int = inv.total("Robot Scrap")
	foe._buck_wait = 90.0;rider._wait = 0.0;rider.use();await ticks(60)
	for unused in 6:
		if foe.dying: break
		foe._buck_wait = 90.0;rider.use();await ticks(56)
	check(foe.dying and not rider.active,"The last blow puts its lights out and the survivor leaps clear")
	check(int(progress.events.get("titan:Reefback",0))==1 and inv.total("Robot Scrap")>scrap,"The story counts it and its parts are collected")
	check(progress.CHAPTERS[progress.level-1][0]=="IRON AND SALT","The next chapter begins")
	check(await until(func() -> bool: return not is_instance_valid(foe) or foe._done==1,300),"It comes apart into scrap")
	await until(func() -> bool: return not is_instance_valid(foe),2200)
	check(not is_instance_valid(foe) and get_nodes_in_group("titan").is_empty(),"and the rubble is cleared away (%s)"%[get_nodes_in_group("titan").map(func(t): return [t.species,t._t,t.dying,t.is_queued_for_deletion(),t.act])])
	# ---- falling in the fight
	for index in progress.CHAPTERS.size():
		if progress.CHAPTERS[index][0]=="HORNS OF THE CAY": progress.level = index+1
	var bull: Node3D = director.wake_titan("Drifthorn",reef)
	check(bull!=null,"Another titan can wake")
	await until(func() -> bool: return bull.act!="wake",600)
	var friend := Node.new();root.add_child(friend)
	for unused in 40: bull.strike("knee0",50.0,bull.knee_point(0),friend)
	check(bull.knees[0]>0.0 and bull.knees[0]<bull.knee_full*.2,"A helper wears a knee down but leaves the last blow");friend.free()
	for index in 2: bull.knees[index] = 0.0
	bull.phase = "seals";bull.act = "kneel";await ticks(60)
	stand(bull.visual.pelvis.global_position+bull.global_basis.x*2.2*bull.size);await ticks(4);rider.use();await ticks(60)
	director._on_player_died();await ticks(6)
	check(not rider.active and director.titan()==null and int(progress.events.get("titan:Drifthorn",0))==0,"Dying ends the fight cleanly and the titan still waits (%s %s %s)"%[[rider.active,rider._hop,rider.titan,player.is_physics_processing(),player.process_mode,paused,player.boat_vehicle,bull],director.titan(),progress.events.get("titan:Drifthorn")])
	finish()

func finish() -> void:
	print("%d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
