extends SceneTree
## The robot squad: crafting, orders, flying one, the empty suit, the war, saves.
var checks := 0
var failures := 0
var player: CharacterBody3D
func _initialize() -> void:
	create_timer(170.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int=2) -> void:
	for unused in count: await physics_frame
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	var inv: Node = root.get_node("Inventory");inv.new_game_reset(true)
	var stats: Node = root.get_node("Stats");stats.enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	var army: Node = player.get_node("RobotArmy");var remote: Node = army.remote;var war: Node = army.war
	var suit: Node = player.get_node("ExoSuit")
	player.get_node("RobotDirector").next_raid = 9999.0
	army.prepare();await ticks(60)
	var kinds: Dictionary = load("res://scripts/army_kinds.gd").ALLIES
	for kind in kinds:
		var item := str(kinds[kind].item)
		check(inv.ITEM_RECIPES.has(item) and ResourceLoader.exists("res://textures/ui/tools/%s.png"%item.to_lower().replace(" ","_")),"%s can be crafted and has its picture"%item)
		var made: Node3D = load("res://scripts/weapon_visual.gd").create(item)
		check(made.find_children("*","MeshInstance3D",true,false).all(func(part): return part.mesh!=null),"%s can be seen"%item);made.free()
	check(remote.refusal(null)!="","No suit, no remote suit, and the game says why")
	inv.add("Kite Robot",1);inv.add("Shell Robot",1);await ticks(60)
	check(army.owned()==2 and inv.total("Kite Robot")==0,"A finished robot leaves the bag and joins")
	army.give("attack");check(army.order=="attack","Orders are taken")
	# Flying one.
	var home := player.global_position;var kite: Node3D = army.robots[0]
	check(remote.enter(kite) and remote.on and kite.driven,"He can fly a robot")
	Input.action_press("jump");await ticks(70);Input.action_release("jump")
	check(player.global_position.y>home.y+1.0 and remote.home_point().distance_to(home)<1.5,"It climbs while his body stays")
	stats.set("health",100.0);player.get_node("RobotDirector").hurt_player(player.global_position+Vector3.FORWARD,10.0)
	check(float(stats.get("health"))==100.0 and kite.health<kite.full(),"A hit on the robot is not a hit on him")
	check(not player.build_mode and not player.get_node("CanvasLayer/WeaponWheel").can_open(),"No wheel while he flies a robot")
	kite.hurt(9999.0,player.global_position+Vector3.UP);await ticks(3)
	check(not remote.on and player.global_position.distance_to(remote.home_point())<.5 and player.global_position.distance_to(home)<2.0,"When it breaks he is back in his body")
	# The empty suit.
	inv.add("Exo Suit",1);suit.energy = 200.0;await ticks(60)
	check(remote.enter(null) and suit.worn and suit.flying,"The suit flies alone")
	await ticks(60);check(suit.flying and not player.is_swimming,"It stays in the air")
	var state: Dictionary = army.save_state();check(state.robots.size()==2,"The squad is in the save")
	stats.set("health",29.0);await ticks(3)
	check(not remote.on and not suit.worn,"Badly hurt, he comes back, and the suit is off as before")
	stats.set("health",100.0);await ticks(60)
	# The war.
	check(war.guide().has_all(["title","step","how","missing","where","place","progress","total"]),"The story can ask what to do next")
	check(war.call_war() and war.running,"The battle can be called")
	for wave in 4:
		for unused in 900:
			await physics_frame
			stats.set("health",100.0)
			for foe in war.alive(): foe.take_hit(9999.0,foe.chest(),player)
			if war.wave>wave or not war.running: break
		check(war.wave==wave+1 or not war.running,"Wave %d can be beaten"%(wave+1))
		if wave==1:
			check(player.get_node("RobotDirector").robots().size()<=9,"No more than nine enemies at once")
	check(war.wins==1 and not war.running,"The battle is won")
	army.restore_state({"robots":[["Ram",.5],["Nope",1.0],"bad"],"order":7,"wave":"x"})
	check(army.owned()==3 and army.order=="follow","A strange save does no harm")
	print("Robot army: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
