extends SceneTree
## A robot, the remote suit and he himself in flight collect what floats; the
## machine has its own bag and hands over beside his body.
var checks := 0;var failures := 0;var player: CharacterBody3D
func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: print("PASS  ",label)
	else: failures += 1;push_error("FAIL: "+label)
func ticks(n: int) -> void: for i in n: await physics_frame
func frames(n: int) -> void: for i in n: await process_frame
func _initialize() -> void: run.call_deferred()
## The machine and its eyes over `thing`, looking at it.
func look_at_it(thing: Node3D, up: float) -> void:
	player.global_position = thing.global_position+Vector3(0,up,up);player.velocity = Vector3.ZERO
	for i in 3:
		player.rotation.y = 0.0;var to: Vector3 = thing.global_position-player.camera.global_position
		player.cam_pivot.rotation.x = atan2(to.y,Vector2(to.x,to.z).length());await ticks(4)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	var inv: Node = root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for i in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	player.get_node("Cinematics").skip();player.get_node("Cinematics").allow = false
	var army: Node = player.get_node("RobotArmy");var remote: Node = army.remote;var bag: Node = remote.bag;var services: Node = player.get_node("SurvivalServices")
	var controls: Control = player.get_node("CanvasLayer/MobileControls")
	player.get_node("RobotDirector").next_raid = 9999.0;await ticks(40)
	check(army.robots.is_empty() and not inv.has("Exo Suit",1),"A real new game starts with NOVA alone: no robots, no suit")
	army.prepare();inv.add("Kite Robot",1);await ticks(60)
	var kite: Node3D = army.robots[0];var sea := get_first_node_in_group("ocean")
	var spot: Vector3 = player.global_position+Vector3(-45,0,70);spot.y = sea.get_height(spot)
	var bird: Node3D = services.drop_items([{"item":"Raw Meat","count":2}],spot,"Bird");bird.floating = true
	check(remote.enter(kite,false),"He flies the robot");await ticks(60)
	await look_at_it(bird,7.0);await ticks(8);controls._sync_mode()
	check(bag.target()==bird,"Looking at the dead bird marks it")
	check(player.interaction_caption()=="COLLECT BIRD" and controls._btn_use.visible,"COLLECT BIRD is on the screen")
	var had: int = inv.total("Raw Meat");Input.action_press("interact");await frames(2);Input.action_release("interact")
	await ticks(60)
	check(not is_instance_valid(bird) and kite.hold.size()==1 and int(kite.hold[0].count)==2,"It is in the robot's own bag")
	check(inv.total("Raw Meat")==had,"Not in his bag yet")
	var fish: Node3D = services.drop_items([{"item":"Raw Fish","count":1}],spot+Vector3(6,0,0),"Fish");fish.floating = true
	await look_at_it(fish,6.0);await ticks(8);bag.collect();await ticks(60)
	check(kite.hold.size()==2,"A fish too")
	for piece in get_nodes_in_group("debris"):
		if piece.get("item_name")!="Wood" or not bag.FLOATING.loose(piece): continue
		piece.global_position = spot+Vector3(-6,0,0);await look_at_it(piece,6.0);await ticks(8);break
	var wood: Node3D = bag.target();check(wood!=null,"Drifting things are marked as well")
	if wood!=null: bag.collect();await ticks(60)
	check(kite.hold.size()==3,"And go into the bag")
	var state: Dictionary = army.save_state();check(state.robots[0][2].size()==3 and bag.clean(state.robots[0][2])==kite.hold,"The bag is saved")
	kite.hold = [];for i in 6: kite.hold.append({"item":"Stone","count":20})
	var more: Node3D = services.drop_items([{"item":"Raw Meat","count":1}],spot,"Bird");more.floating = true
	await look_at_it(more,6.0);await ticks(8);check(not bag.collect() and is_instance_valid(more),"A full bag leaves it where it floats")
	kite.hold = [{"item":"Raw Meat","count":2}]
	remote.back();await ticks(20);kite.global_position = player.global_position+Vector3(2,2,0);await ticks(50)
	check(kite.hold.is_empty() and inv.total("Raw Meat")==had+2,"Beside him the robot hands everything over")
	inv.add("Exo Suit",1);await ticks(10);player.get_node("ExoSuit").energy = 200.0
	check(remote.enter(null,true),"The suit goes alone");await ticks(60)
	await look_at_it(more,7.0);await ticks(8);check(bag.target()==more,"The remote suit marks it");bag.collect();await ticks(60)
	check(bag.suit_hold.size()==1,"The suit has a bag of its own")
	remote.back();await ticks(90);check(bag.suit_hold.is_empty() or player.get_node("ExoSuit").pieces.out,"It brings it home")
	# Switched off and into the backpack, and out again.
	var share: float = kite.health/kite.full();check(army.pack(kite) and army.robots.is_empty() and inv.has("Kite Robot",1),"A robot goes into the backpack")
	await ticks(90);check(army.robots.is_empty() and army.packed_kinds()==["Kite"],"It stays there, switched off")
	state = army.save_state();check(state.asleep.Kite.size()==1,"That is saved")
	player.active_item = "Kite Robot";player._handle_selected_item_use();await ticks(30)
	check(army.robots.size()==1 and absf(army.robots[0].health/army.robots[0].full()-share)<.2 and not inv.has("Kite Robot",1),"USE switches it on again")
	army.pack_all();army.asleep = {};await ticks(90);check(army.robots.size()==1,"A robot that was only made joins by itself")
	# Things look like themselves.
	var scrap: Node3D = services.drop_items([{"item":"Metal","count":8},{"item":"Wire","count":4},{"item":"Motor","count":1}],player.global_position+Vector3(0,.5,-2))
	check(not scrap._sack.visible and scrap.has_node("Shown") and scrap.contents_label()=="Metal, Wire and 1 more","Dropped things show themselves, not a bag")
	for i in 30: services.drop_items([{"item":"Fish","count":1}],spot+Vector3(i,0,0),"Fish")
	await ticks(3);var last: Node3D = services._drops[-1];check(last.is_in_group("animal_carcass") and get_nodes_in_group("animal_carcass").size()<=25,"The thirtieth fish is still a fish")
	for kind in ["Eel","Angler"]: check(load("res://scripts/animal_carcass.gd").make_visual(kind).get_child_count()>0,kind+" has its own body")
	print("MACHINE BAG: %d checks, %d failures"%[checks,failures]);quit(1 if failures>0 else 0)
