extends SceneTree
## Machines, guns, exo suit, sea tasks and the AEON chapters in the real main
## scene with isolated storage: damage, ammunition, walls, dodging, finishing
## moves, suit power, story migration and save round trips.
var checks := 0
var failures := 0
var player: CharacterBody3D
var inv: Node
var stats: Node
var guns: Node
var director: Node
var suit: Node
var progress: Node

func _initialize() -> void:
	create_timer(240.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int=2) -> void:
	for unused in count: await physics_frame
func equip(item: String) -> void:
	player.get_node("SurvivalServices").equip_owned(item)
	await ticks(3)
func go_to(name: String) -> void:
	for index in progress.CHAPTERS.size():
		if progress.CHAPTERS[index][0]==name: progress.level = index+1
## Puts a still machine straight ahead of the camera and aims at a point on it.
func target(kind: String, distance: float) -> Node3D:
	var ahead := -player.global_basis.z
	var robot: Node3D = director.spawn(kind,player.global_position+ahead*distance+Vector3.UP*.6)
	robot.set_physics_process(false)
	await ticks(2)
	return robot
func look(at: Vector3) -> void:
	var to: Vector3 = at-player.cam_pivot.global_position
	player.rotation.y = atan2(-to.x,-to.z)
	player.cam_pivot.rotation.x = atan2(to.y,Vector2(to.x,to.z).length())
	player.get_node("CamPivot").force_update_transform()
	await ticks(2)
func clear() -> void:
	for robot in director.robots(): robot.free()
	await ticks(2)

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory");inv.new_game_reset(true)
	stats = root.get_node("Stats");stats.enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	await ticks(60)
	guns = player.get_node("Firearms");director = player.get_node("RobotDirector")
	suit = player.get_node("ExoSuit");progress = player.get_node("SurvivalProgression")
	director.set_process(false)
	player.set_physics_process(false)
	player.get_node("CameraSmoother").set_process(false)
	player.cam_mode = 0;player.call("_apply_camera_mode")
	player.global_position += Vector3.UP*14.0   # clear air: nothing between gun and target
	# ---- story data and migration
	check(progress.CHAPTERS.size()==32 and progress.CHAPTERS[5][0]=="OCEAN SURVIVOR" and progress.CHAPTERS[6][0]=="EYES IN THE SKY","The machine chapters follow the first SOS")
	var state: Dictionary = progress.save_state()
	progress.restore_state({"level":7,"events":{}})
	check(progress.CHAPTERS[progress.level-1][0]=="THE DROWNED ISLANDS","An old save on chapter 7 stays on THE DROWNED ISLANDS")
	progress.restore_state({"level":16,"events":{}})
	check(progress.CHAPTERS[progress.level-1][0]=="THE TRUTH","A finished old story continues with THE TRUTH")
	progress.restore_state({"level":3,"events":{}})
	check(progress.level==3,"Early levels keep their number")
	go_to("THE SUIT");var kept: Dictionary = progress.save_state();progress.restore_state(kept)
	check(progress.CHAPTERS[progress.level-1][0]=="THE SUIT","New saves restore by chapter name")
	progress.level = 1
	check(not inv.recipe_unlocked("Salvage Pistol"),"Guns are locked at the start")
	go_to("FIRST SHOT")
	check(inv.recipe_unlocked("Salvage Pistol") and not inv.recipe_unlocked("Exo Suit"),"FIRST SHOT unlocks the pistol but not the suit")
	inv.add("Robot Scrap",60);inv.add("Screw",20)
	check(inv.craft_item("Salvage Pistol") and int(progress.events.get("craft:Salvage Pistol",0))>=1,"The pistol can be crafted from scout parts")
	# ---- pistol
	await equip("Salvage Pistol")
	check(guns.gun()=="Salvage Pistol" and guns.muzzle()!=null,"The pistol is held and has a muzzle")
	check(guns.caption()=="NO AMMO","No ammunition is reported before any is crafted")
	inv.add("Ammo Clip",3)
	check(guns.start_reload(),"Reload starts with a clip in the bag")
	guns._physics_process(1.0);guns._physics_process(1.0)
	check(guns.rounds("Salvage Pistol")==12 and inv.total("Ammo Clip")==2,"One clip fills the magazine")
	var scout := await target("Skimmer",10.0)
	await look(scout.chest()+Vector3(0,.0,0))
	check(guns.fire(),"The pistol fires")
	check(scout.health<scout.max_health and guns.rounds("Salvage Pistol")==11,"A centred shot hits the scout and uses one round")
	var before: float = scout.health
	check(not guns.fire() and scout.health==before,"Fire rate limits the next shot")
	# ---- walls
	var wall := StaticBody3D.new();var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size = Vector3(6,6,.4);shape.shape = box;wall.add_child(shape)
	current_scene.add_child(wall);wall.global_position = player.global_position.lerp(scout.global_position,.5);wall.look_at(player.global_position)
	await ticks(3)
	guns.cooldown = 0.0;guns.fire()
	check(scout.health==before,"A wall stops the bullet")
	check(not scout._sees_player(),"A machine cannot see through a wall")
	stats.reset()
	director.effects.bolt(scout.global_position,(player.global_position-scout.global_position).normalized()*40.0,9.0)
	await ticks(40)
	check(stats.health==100.0,"A wall stops an enemy bolt")
	# A scout driven at the wall slides along it and never ends up inside.
	scout.global_position = wall.global_position+(scout.global_position-wall.global_position).normalized()*2.0
	await ticks(1)
	for unused in 60: scout._glide((player.global_position-scout.global_position).normalized()*.12)
	var local: Vector3 = wall.to_local(scout.global_position)
	check(absf(local.z)>.2+.2 or absf(local.x)>3.0 or absf(local.y)>3.0,"A scout cannot fly through a wall")
	wall.free();await ticks(2)
	# ---- bolts hit and can be dodged
	stats.reset()
	director.effects.bolt(player.global_position+Vector3(0,0,-8),Vector3(0,0,30),9.0)
	await ticks(30)
	check(is_equal_approx(stats.health,91.0),"An unblocked bolt hurts the survivor once")
	stats.reset()
	director.effects.bolt(player.global_position+Vector3(1.2,0,-8),Vector3(0,0,30),9.0)
	await ticks(30)
	check(stats.health==100.0,"A bolt that passes beside the survivor misses")
	# ---- kill, loot
	await clear()
	var victim := await target("Skimmer",9.0)
	var scrap: int = inv.total("Robot Scrap");var kills: int = int(progress.events.get("robot:Skimmer",0))
	victim.take_hit(500.0,victim.chest(),player)
	check(victim.dying and inv.total("Robot Scrap")==scrap+3 and int(progress.events.get("robot:Skimmer",0))==kills+1,"A destroyed scout pays scrap and counts once")
	victim.take_hit(500.0,victim.chest(),player)
	check(int(progress.events.get("robot:Skimmer",0))==kills+1,"A falling scout cannot be counted twice")
	victim.queue_free();await ticks(2)
	# ---- weak point and finisher
	var walker := await target("Stalker",9.0)
	var health: float = walker.health
	check(walker.take_hit(10.0,walker.optic(),player) and is_equal_approx(walker.health,health-20.0),"The optic takes double damage")
	health = walker.health
	walker.take_hit(10.0,walker.chest()+Vector3(0,0,.3),player)
	check(walker.zone(walker.chest()+Vector3(0,0,.3))=="body" and is_equal_approx(walker.health,health-10.0),"A body hit does normal damage")
	health = walker.health
	walker.take_hit(10.0,walker.chest()+Vector3(0,.5,.3),player)
	check(walker.zone(walker.chest()+Vector3(0,.5,.3))=="head" and is_equal_approx(walker.health,health-15.0),"A head hit does half as much again")
	health = walker.health;var limp: float = walker._leg_harm
	walker.take_hit(10.0,walker.chest()+Vector3(0,-.4,.3),player)
	check(walker.zone(walker.chest()+Vector3(0,-.4,.3))=="leg" and is_equal_approx(walker.health,health-6.0) and walker._leg_harm>limp,"A leg hit does the least and makes the walker limp")
	walker.take_hit(walker.health-20.0,walker.chest()+Vector3(0,0,.3),player)
	check(walker.stunned>0.0 and not walker.dying,"A weakened Stalker is stunned instead of dying")
	check(director.finishable()==null,"FINISH needs the survivor to be close")
	walker.global_position = player.global_position-player.global_basis.z*2.4
	await ticks(2)
	check(director.finishable()==walker and player.interaction_caption()=="FINISH" and player.can_interact_now(),"USE becomes FINISH next to a stunned machine")
	stats.reset();stats.change_health(-50.0)
	check(director.finish(),"The finishing move starts")
	for unused in 60:
		await physics_frame
		if walker==null or not is_instance_valid(walker) or walker.dying: break
	check((not is_instance_valid(walker) or walker.dying) and stats.health>=69.0,"The finish destroys it and gives health back")
	await clear()
	# ---- many machines
	for unused in 8: director.spawn("Skimmer",player.global_position+Vector3(randf_range(-9,9),5,-14))
	check(director.robots().size()<=director.MAX_ACTIVE,"No more than %d machines are ever active"%director.MAX_ACTIVE)
	for unused in 3: await ticks(40)
	var sound := true
	for robot in director.robots(): sound = sound and robot.global_position.is_finite() and robot.global_position.distance_to(player.global_position)<60.0
	check(sound and director.robots().size()>0,"Live scouts keep circling the survivor")
	await clear()
	# ---- exo suit
	inv.add("Exo Suit",1);suit.toggle()
	check(suit.active(),"The Exo Suit can be worn")
	check(is_equal_approx(suit.absorb(20.0),2.0) and suit.energy<suit.CAPACITY,"The suit battery takes 90% of a hit")
	suit.energy = 0.0
	check(is_equal_approx(suit.absorb(20.0),9.0),"An empty suit still blunts a hit")
	suit.energy = 100.0;suit.blast_wait = 0.0
	var near := await target("Skimmer",5.0);var hp: float = near.health
	check(suit.blast() and (near.dying or near.health<hp) and is_equal_approx(suit.energy,65.0),"BLAST hits nearby machines and costs 35 power")
	check(not suit.blast(),"BLAST cannot be spammed")
	await clear()
	player.cam_mode = 1;player.call("_apply_camera_mode");await ticks(6)
	check(suit.covered(),"Third person shows the full-body suit over the survivor")
	check(suit._body!=null and suit._body.skin!=null and suit._body.get_parent() is Skeleton3D,"The suit bends with the survivor's own skeleton")
	# ---- every gun
	for item in ["Scrap Rifle","Arc Cannon"]:
		inv.add(item,1);await equip(item)
		guns.loaded[item] = 3;guns.cooldown = 0.0
		check(guns.fire() and guns.rounds(item)==2,"%s fires in third person"%item)
	# ---- saves
	guns.loaded["Salvage Pistol"] = 7
	var saved: Dictionary = guns.save_state();guns.restore_state({});guns.restore_state(saved)
	check(guns.rounds("Salvage Pistol")==7,"Loaded rounds survive a save")
	guns.restore_state({"loaded":{"Salvage Pistol":NAN,"Scrap Rifle":9999,"Arc Cannon":"x"},"spare":5})
	check(guns.rounds("Salvage Pistol")==0 and guns.rounds("Scrap Rifle")==30 and guns.rounds("Arc Cannon")==0,"Damaged save values are cleaned")
	director.restore_state({"next_raid":INF,"kills":-4});suit.restore_state({"worn":true,"energy":NAN})
	check(is_finite(director.next_raid) and director.kills==0 and suit.energy==suit.CAPACITY,"Director and suit reject broken saves")
	# ---- sea tasks
	var sea: Node = player.get_node("SeaTasks");sea.set_process(false)
	sea.current = 0;sea.base = int(progress.events.get("collect_debris",0))
	var screws: int = inv.total("Screw")
	progress.record("collect_debris",8)
	check(sea.done()==8,"Sea tasks count from when they started")
	sea._pay()
	check(sea.current==-1 and inv.total("Screw")==screws+3,"A finished sea task pays its reward once")
	sea.current = 4;var task_state: Dictionary = sea.save_state();sea.restore_state({});sea.restore_state(task_state)
	check(sea.task().id=="dive","The current sea task survives a save")
	# ---- death clears the fight
	director.spawn("Skimmer",player.global_position+Vector3(0,4,-9));stats.reset()
	director._on_player_died();await ticks(3)
	check(director.robots().is_empty(),"Machines leave when the survivor falls")
	progress.restore_state(state)
	print("ROBOT COMBAT: %d checks, %d failures"%[checks,failures])
	current_scene.queue_free();await ticks(5)
	quit(1 if failures else 0)
