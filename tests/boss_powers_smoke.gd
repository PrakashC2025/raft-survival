extends SceneTree
## The six boss machines: every power gives time to leave, ends by itself and
## keeps the feet on the ground; guard, fault, anger, standing up again, the
## claw, the cold, cover, the fight camera, the bars over their heads, the quiet
## round a fight, and calling a boss for testing.
var checks := 0
var failures := 0
var player: CharacterBody3D
var director: Node
var rider: Node
var inv: Node
var stats: Node
var foe: Node3D
const WORDS := preload("res://scripts/titan_powers.gd").WORDS
func _initialize() -> void:
	create_timer(420.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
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
func stand(at: Vector3) -> void:
	var skip: Array[RID] = [player.get_rid()]
	if is_instance_valid(foe): skip.append_array(foe.stone_bodies())
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*14.0,at+Vector3.DOWN*14.0,1,skip))
	player.global_position = (Vector3(hit.position) if not hit.is_empty() else at)+Vector3.UP*.95
	player.velocity = Vector3.ZERO;player.get_node("TreeClimber")._grace = 4.0
func ahead(far: float) -> Vector3: return foe.global_position-foe.global_basis.z*far
func clean() -> void:
	foe.powers.end();foe.powers.hide_all();foe._marks.clear()
	for rock in foe._rocks: rock.node.queue_free()
	foe._rocks.clear();foe.global_position = foe.home;player.velocity = Vector3.ZERO
	for scout in get_nodes_in_group("boss_drone"): scout.queue_free()
	foe._start("walk");foe._rest = 99.0;stats.reset();rider.chilled = 0.0;foe._pressure = 0.0

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	inv = root.get_node("Inventory");inv.new_game_reset(true);stats = root.get_node("Stats");stats.enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	director = player.get_node("RobotDirector");rider = player.get_node("TitanRider");director._story_wait = 99999.0;director.next_raid = 99999.0
	inv.add("Rope",1);inv.add("Spear",1)
	var kinds: Dictionary = load("res://scripts/titan_kinds.gd").KINDS
	# ---- asking for a boss
	var list: Array = director.boss_list();var own := {};var tall := {}
	check(list.size()==6 and list.all(func(entry): return kinds.has(entry.id) and not str(entry.name).is_empty() and not str(entry.place).is_empty()),"Six bosses are listed with name and place")
	inv.unlock_all = false;check(not director.call_boss("Reefback"),"Nobody can call a boss in the real game");inv.unlock_all = true
	for kind in kinds:
		player.set_physics_process(false);player.global_position = island(kinds[kind].place).global_position+Vector3(0,14,14)
		await until(func() -> bool: return island(kinds[kind].place).get("prepared")!=false,900);await ticks(20)
		foe = null
		if kind=="Reefback":
			stand(director._titan_ground(island("Reef Isle"))+Vector3(0,0,12));player.set_physics_process(true);await ticks(10)
			check(director.call_boss(kind),"Reefback comes when called");foe = director.titan()
		else:
			stand(director._titan_ground(island(kinds[kind].place))+Vector3(0,0,12));player.set_physics_process(true);await ticks(4)
			foe = director.wake_titan(kind,island(kinds[kind].place))
		if foe==null: check(false,kind+" is here");continue
		await until(func() -> bool: return foe.act!="wake",900)
		var powers: Array = foe.spec().moves.duplicate()
		for more in foe.spec().fury: powers.append_array(more)
		powers = powers.filter(func(move): return WORDS.has(move) or move in ["tree","charge"])   # logs and the long run belong to one machine each
		for move in powers: own[move] = int(own.get(move,0))+1
		tall[kind] = foe.visual.tall*foe.size
		check(powers.size()>=4,"%s has %d powers of its own %s"%[kind,powers.size(),powers])
		foe.set_physics_process(false);foe.powers.set_physics_process(false)
		for move in powers:
			if move!="tree": await power(kind,move)
		foe.set_physics_process(true);foe.powers.set_physics_process(true);stats.enabled = false;clean()
		match kind:
			"Reefback": await claw();await mood();await quiet()
			"Cindermaw": await vents()
			"Frostmane": await cold();await rises("seals")
			"Stonekeeper": await lens();await rises("core")
		var last := foe
		foe.remove_from_group("titan");foe.queue_free();await until(func() -> bool: return not is_instance_valid(last),30)
	check(own.values().all(func(count): return count==1),"No two bosses share a power %s"%[own.keys()])
	var sizes: Array = tall.values();sizes.sort()
	check(sizes[0]>3.0 and sizes[-1]>9.5 and range(1,6).all(func(index): return sizes[index]-sizes[index-1]>.08),"Six different heights %s"%[tall])
	check(int(player.get_node("SurvivalProgression").events.get("titan:Reefback",0))==0,"A called fight leaves the story alone")
	print("%d checks, %d failures"%[checks,failures]);quit(1 if failures>0 else 0)

## One power against somebody who stands still in front of it.
func power(kind: String, move: String) -> void:
	clean();stats.enabled = true
	var far: float = {"claw":4.0,"spin":3.5,"gore":4.5,"vent":4.0,"nova":5.0,"saw":4.5,"combo":4.5,"bash":5.5,"jet":8.0,"flame":7.0}.get(move,9.0)
	stand(ahead(far*foe.size));await ticks(6);stats.reset()
	foe._start(move)
	var hurt := -1;var shown := false;var worst := 0.0;var low := 0.0;var frame := 0;var again := false
	while frame<720:
		frame += 1
		foe._physics_process(1.0/60.0);foe.powers._physics_process(1.0/60.0);await physics_frame
		if hurt<0 and stats.health<99.0: hurt = frame
		stats.health = maxf(stats.health,60.0)
		shown = shown or foe.act==move
		for leg in foe.visual.legs: low = minf(low,(leg[2] as Node3D).global_position.y-foe.global_position.y)
		worst = maxf(worst,absf(foe.global_position.y-foe._ground(foe.global_position)) if move!="leap" and foe._ground(foe.global_position)>-INF else 0.0)
		if foe.act in ["walk","recover","glitch"] and frame>10: break
	check(shown and frame<720,"%s %s runs its course (%.1f s)"%[kind,move,frame/60.0])
	check(hurt<0 or hurt/60.0>.65,"%s %s is shown before it hurts (%.2f s)"%[kind,move,hurt/60.0])
	if move in ["claw","jet","flame","frost","vent","nova","saw","combo","orbital","cannons","drill","salvo"]: check(hurt>0,"%s %s hurts whoever stands still"%[kind,move])
	check(worst<.35 and low>-.2,"%s %s keeps its feet on the ground (%.2f, %.2f)"%[kind,move,worst,low])
	stats.enabled = false;clean();await ticks(2)

func claw() -> void:
	stand(ahead(4.0));await ticks(4);foe._start("claw")
	check(await until(func() -> bool: return foe.powers.held,160) and rider.caption()=="BREAK FREE","The claw holds the survivor and offers BREAK FREE")
	await ticks(10)
	check(player.global_position.distance_to(foe.visual.muzzle("right"))<1.0,"He hangs in the claw (%.2f)"%player.global_position.distance_to(foe.visual.muzzle("right")))
	for tap in 5: rider.use();await ticks(3)
	check(not foe.powers.held and not rider.active and foe.act=="glitch","Tapping frees him and leaves it reeling")
	await until(func() -> bool: return player.is_on_floor(),200);clean()
	# A wall stops the water.
	var wall: StaticBody3D = load("res://scripts/breakable_cover.gd").new();wall.player = player;current_scene.add_child(wall)
	var at := ahead(6.5);at.y = foe._ground(at);wall.global_position = at;wall.look_at(Vector3(foe.home.x,at.y,foe.home.z),Vector3.UP)
	var from: Vector3 = at+Vector3.UP*.9+foe.global_basis.z*3.0;stand(ahead(8.0));await ticks(4)
	var through: bool = foe.powers.stream(0,from,(player.global_position-from).normalized(),14.0,.6,foe.powers.WATER)
	wall.free();await ticks(3)
	var open: bool = foe.powers.stream(0,from,(player.global_position-from).normalized(),14.0,.6,foe.powers.WATER)
	check(not through and open,"A wall stops the water cannon");foe.powers.still();clean()

func mood() -> void:
	stand(ahead(8.0));await ticks(4)
	foe._start("guard");foe._t = .5
	var before: float = foe.knees[0]
	check(not foe.strike("knee0",20.0,foe.knee_point(0),player) and foe.knees[0]==before,"Its guard blocks a shot from the front")
	stand(foe.global_position+foe.global_basis.z*7.0);await ticks(2);foe._start("guard")
	check(foe.strike("knee0",20.0,foe.knee_point(0),player),"A shot from behind goes past the guard")
	clean();foe.knees.assign([foe.knee_full,foe.knee_full]);foe._glitch_wait = 0.0
	for hit in 8: foe.strike("knee0",foe.knee_full*.05,foe.knee_point(0),player)
	check(foe.act=="glitch" and foe.state_text()=="MALFUNCTION","A lot of damage at once breaks its systems for a moment")
	check(await until(func() -> bool: return foe.act=="walk",150),"and it recovers from that")
	var calm: float = foe.quick();var few: int = foe.arsenal().size()
	foe._glitch_wait = 99.0
	for index in 2:
		for hit in 40:
			if foe.knees[index]>foe.knee_full*.12: foe.strike("knee%d"%index,foe.knee_full*.05,foe.knee_point(index),player)
	check(foe.tier==2 and foe.quick()>=float(foe.spec().pace)*1.29 and foe.arsenal().size()>=few,"Hurt, it is faster and uses more (%d to %d, %.2f to %.2f, tier %d)"%[few,foe.arsenal().size(),calm,foe.quick(),foe.tier])
	clean()

func quiet() -> void:
	var hud: Node = director.hud();stand(ahead(9.0));foe.set_physics_process(false);await ticks(150)
	var bars: Array = hud._bars.filter(func(bar): return bar.id==foe.get_instance_id())
	check(bars.size()==1 and bars[0].shown>.9 and hud._bars.size()>=6,"A bar hangs over its head (%s, %d)"%[bars,hud._bars.size()])
	hud._lines.clear();hud.say("NOVA","Later.");var age: float = hud._line_age;await ticks(30)
	check(hud._quiet and hud._lines.size()==1 and hud._line_age==age,"The radio waits until the fight is over")
	hud._lines.clear();player.get_node("CanvasLayer/SurvivalHUD").show_toast("DRIFT CARGO SIGHTED");check(player.get_node("CanvasLayer/SurvivalHUD")._toast!="DRIFT CARGO SIGHTED","News of the sea waits too")
	director.next_raid = 0.0;director._run_raids(1.0);check(get_nodes_in_group("robot").size()==1 and player.get_node("RaftDefense")._blocked(),"No raid by air or by shark comes in between");director.next_raid = 99999.0
	foe.set_physics_process(true)

func lens() -> void:
	var cinema: Node = player.get_node("Cinematics")
	stand(ahead(9.0));player.cam_mode = 2;player.call("_apply_camera_mode");root.get_node("GameSettings").fight_camera = true
	foe.set_physics_process(false)
	await until(func() -> bool: return cinema._wide>=1.0 and cinema._lift>.05 and cinema._hands_off>4.0,6000)      # it runs on real seconds
	# ---- the testing page of the settings menu
	var settings := root.get_node("GameSettings");var bag := root.get_node("Inventory");bag.unlock_all = false
	settings.open();check(settings._layer.find_child("CallReefback",true,false)==null,"No boss buttons in a normal game");settings.close();await process_frame
	bag.unlock_all = true;settings.open()
	check(settings._layer.find_children("Call*","Button",true,false).size()==7,"Testing offers all six bosses and the war");settings.close();bag.unlock_all = false;await process_frame
	print("camera ",[cinema._wide,cinema._lift,cinema._hands_off,player.camera.fov,player.cam_mode,cinema.foe()])
	check(cinema._lift>.05 and cinema._wide>.9 and is_equal_approx(player.camera.rotation.x,cinema._lift) and player.camera.fov>74.0,"The fight camera is low, wide and looks up (%.2f)"%cinema._lift)
	var eye: Vector3 = player.camera.global_position;var crown: Vector3 = player.camera.to_local(foe.head_at())
	check(eye.y<player.global_position.y+1.6 and eye.y>foe._ground(eye)+.1,"It stays low and above the ground (%.2f)"%(eye.y-player.global_position.y))
	check(crown.z<0.0 and absf(atan2(crown.y,-crown.z))<deg_to_rad(player.camera.fov*.5),"Its head is in the picture")
	foe.set_physics_process(true)

func cold() -> void:
	check(rider.drag()==1.0,"Warm legs run at full speed")
	foe.powers.chill(2.0);check(rider.drag()<.6,"The frost cannon slows him")
	await ticks(150);check(rider.drag()==1.0,"and it wears off")

## Down, up again, down once more, on to the next act.
func rises(before: String) -> void:
	foe.knees.assign([0.0,0.0]);foe._enter("seals");foe.act = "kneel";await ticks(30);foe._buck_wait = 99.0
	for blow in foe._seal_full: foe.seal_blow(0)
	if before=="core":
		check(foe.phase=="seals","One lock is not enough for it")
		for blow in foe._seal_full: foe.seal_blow(1)
	check(foe.phase=="armour" and foe.brace>0.0 and not foe.can_hook(),"%s stands up again before the %s"%[foe.species,before])
	check(await until(func() -> bool: return foe.act=="walk",400),"and fights on");foe._rest = 99.0;stand(ahead(9.0));await ticks(3)
	check(foe.head_at().y-foe.global_position.y>4.6*foe.size,"on its feet")
	foe._glitch_wait = 99.0
	for hit in 60:
		if foe.brace>0.0: foe.strike("knee1",12.0,foe.knee_point(1),player)
	check(foe.knees_broken() and foe.can_hook(),"Its bare joints give way");foe.hook_leg()
	check(await until(func() -> bool: return foe.phase==before,500),"The hook brings it down for the %s"%before)

func vents() -> void:
	foe.knees.assign([0.0,0.0]);foe.seals.assign([0,0]);foe._enter("core");foe.act = "kneel"
	check(await until(func() -> bool: return foe.hatch>0.0 and foe._open>.5,500),"Cindermaw's hatch blows open by itself")
	foe.hatch = .01
	check(await until(func() -> bool: return foe._open==0.0,200),"and falls shut")
