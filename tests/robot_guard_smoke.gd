extends SceneTree
## Building Kaval: recipes, fitting order, waking, following, shooting, saves.
var checks := 0
var failures := 0
var player: CharacterBody3D
func _initialize() -> void:
	create_timer(150.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int=2) -> void:
	for unused in count: await physics_frame
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	var inv: Node = root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	await ticks(60)
	var shop: Node = player.get_node("RobotWorkshop");var progress: Node = player.get_node("SurvivalProgression");var director: Node = player.get_node("RobotDirector")
	director.set_process(false)
	progress.level = 19;check(not inv.recipe_unlocked("Guard Frame"),"Robot parts stay locked until the first titan falls")
	progress.level = 20
	inv.add("Robot Scrap",40);inv.add("Power Cell",4);inv.add("Motor",1);inv.add("Wire",8);inv.add("Battery",3)
	for part in shop.PARTS:
		check(inv.recipe_unlocked(part) and inv.craft_item(part),"%s can be crafted"%part)
		check(ResourceLoader.exists("res://textures/ui/tools/%s.png"%part.to_lower().replace(" ","_")),"%s has its picture"%part)
		var held: Node3D = load("res://scripts/weapon_visual.gd").create(part)
		check(held.find_children("*","MeshInstance3D",true,false).any(func(m): return m.mesh!=null),"%s can be seen in the hand"%part);held.free()
	check(not shop.install("Guard Cannon") and inv.has("Guard Cannon",1),"The cannon waits for the frame and is not used up")
	# Look for flat space the way a person would, by turning round.
	for turn in 12:
		if shop.refusal("Guard Frame").is_empty(): break
		player.rotation.y += TAU/12.0;await ticks(2)
	player.get_node("SurvivalServices").equip_owned("Guard Frame");await ticks(2)
	check(player.can_interact_now() and player.interaction_caption()=="SET DOWN","The button says SET DOWN")
	Input.action_press("interact");await ticks(2);Input.action_release("interact")
	var guard: Node3D = shop.guard
	check(is_instance_valid(guard) and guard._body.get_node("Hull").visible and not guard._body.get_node("Turret").visible and not inv.has("Guard Frame",1),"Only the frame stands on the deck")
	await ticks(40)
	var low: float = guard._body.position.y
	shop.install("Guard Legs");await ticks(90)
	check(guard._body.position.y>low+.4 and guard._body.get_node("Leg2/Knee").visible,"With legs it rises")
	shop.install("Guard Cannon");await ticks(40)
	check(guard._body.get_node("Turret").visible and not guard.awake,"Armed but still asleep")
	var saved: Dictionary = shop.save_state()
	check(saved.fitted.size()==3,"A half-built robot is saved")
	shop.install("Guard Mind");await ticks(90)
	check(guard.awake and guard._power>.9 and shop.complete(),"The mind wakes it")
	check(not shop.install("Guard Mind"),"Nothing can be fitted twice")
	var scout: Node3D = director.spawn("Skimmer",guard.global_position+Vector3(0,3.0,-7.0))
	scout.set_physics_process(false);var before: float = scout.health
	for unused in 400:
		await physics_frame
		if scout.health<before: break
	check(scout.health<before,"It shoots a scout")
	var weak: float = guard.damage()
	progress.events["titan:Reefback"] = 1
	check(guard.damage()>weak,"A fallen titan makes it stronger")
	scout.free();await ticks(2)
	guard.interact_survival(player);var place := guard.global_position
	check(shop.waiting and guard.interaction_caption()=="FOLLOW ME","It can be told to wait")
	await ticks(3)
	var deck: Node3D = guard._floor
	check(deck!=null,"It knows what it stands on")
	if deck!=null:
		var raft: Node3D = deck
		while raft.get_parent() is Node3D and raft.get_parent()!=current_scene: raft = raft.get_parent()
		var offset: Vector3 = raft.to_local(guard.global_position)
		for unused in 30: raft.global_position.x += .05;await ticks(1)
		check(raft.to_local(guard.global_position).distance_to(offset)<.35,"A drifting raft carries it along (%.2f m off)"%raft.to_local(guard.global_position).distance_to(offset))
	guard.interact_survival(player)
	guard.global_position += Vector3(14,0,0);await ticks(110)
	check(guard.global_position.distance_to(player.global_position)<5.0,"It leaps back when left behind (%.1f m)"%guard.global_position.distance_to(player.global_position))
	guard.queue_free();shop.guard = null;shop.restore_state({"fitted":["Guard Frame","Guard Cannon","junk"],"waiting":"x"})
	check(shop.fitted==["Guard Frame"] and not shop.waiting,"A damaged save keeps only what makes sense")
	shop.restore_state(saved);await ticks(30)
	check(is_instance_valid(shop.guard) and not shop.guard.awake and shop.guard._body.get_node("Turret").visible,"A loaded robot stands there as it was left")
	print("%d checks, %d failures"%[checks,failures]);quit(1 if failures>0 else 0)
