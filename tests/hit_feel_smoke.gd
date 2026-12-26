extends SceneTree
## A sword blow in the real scene: white flash, whack, splinters along the cut,
## knockback both ways, a short stop, and the burst when nothing is left.
var checks := 0
var failures := 0
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func _initialize() -> void:
	create_timer(100.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func ticks(count: int) -> void:
	for unused in count: await physics_frame
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player: CharacterBody3D = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	var director := player.get_node("RobotDirector");director.set_process(false)
	var cinema := player.get_node("Cinematics")
	cinema.allow = true
	var sword := player.get_node("PowerSword")
	inv.add("Power Sword",1);player.get_node("SurvivalServices").equip_owned("Power Sword");await ticks(30)
	var ahead := -player.global_basis.z
	var foe: Node3D = director.spawn("Skimmer",player.global_position+ahead*2.0+Vector3.UP*.4)
	foe.set_physics_process(false);await ticks(3)
	foe.health = 400.0
	sword.cut = sword.CUTS[0];sword.edge = 1.0
	var back := player.velocity.dot(ahead)
	var stood := foe.global_position
	sword._land()
	check(foe.health<400.0,"The blade reaches the machine (%d left)"%foe.health)
	check(foe._flash>=.99,"It flashes white")
	check(player.velocity.dot(ahead)<back-.5,"He is thrown back a little (%.1f m/s)"%(player.velocity.dot(ahead)-back))
	check(Engine.time_scale<.5,"The picture stands still for a moment")
	var flying := 0
	for entry in director.effects._bursts:
		var node: CPUParticles3D = entry.node
		if float(entry.left)>.5 and node.spread<30.0 and node.direction.dot(ahead)>.5: flying += 1
	check(flying>0,"Splinters fly on the way of the blow")
	await create_timer(.35,true,false,true).timeout
	check(is_equal_approx(Engine.time_scale,1.0),"and the fight goes on at once")
	for unused in 30: foe._slide(1.0/60.0)
	check((foe.global_position-stood).dot(ahead)>.4,"The machine is thrown away from him (%.2f m)"%(foe.global_position-stood).dot(ahead))
	foe.global_position = stood;foe.health = 1.0;foe._shove = Vector3.ZERO;await ticks(3)
	sword.cut = sword.CUTS[0];sword._land()
	check(foe.dying and foe.popping>0.0,"The last blow blows it up")
	foe.set_physics_process(true);var big := 1.0
	for unused in 40:
		await physics_frame
		if not is_instance_valid(foe): break
		big = maxf(big,foe._model.scale.x)
	check(big>1.1 and not is_instance_valid(foe),"like a balloon: it swells (%.2f) and is gone"%big)
	# Animals: the white coat goes on and comes off again.
	var animal: Node3D = null
	for one in get_nodes_in_group("huntable_animal"): if one.visible and not one.find_children("*","MeshInstance3D",true,false).is_empty(): animal = one;break
	if animal!=null:
		var skins := animal.find_children("*","MeshInstance3D",true,false)
		sword._white(animal)
		check(skins.any(func(part: MeshInstance3D) -> bool: return part.material_overlay==sword.coat()),"An animal flashes white too")
		await create_timer(.2,true,false,true).timeout
		check(not skins.any(func(part: MeshInstance3D) -> bool: return part.material_overlay==sword.coat()),"for a few frames only")
	print("HIT FEEL SMOKE: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
