extends "suit_powers_smoke.gd"
## Logs, sitting, hand-dug pits, AEON's wing and drone, eating, mown grass.
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory");inv.new_game_reset(true)
	root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	await ticks(60)
	director = player.get_node("RobotDirector");director.set_process(false);player.get_node("Cinematics").allow = false
	player.cam_mode = 1;player.call("_apply_camera_mode")
	var moves: Node = player.get_node("SurvivorMoves")
	# ---- sitting
	var eyes: float = player.cam_pivot.position.y
	check(moves.seat_near()==null,"No log, no SIT button")
	moves.toggle_sit(true);await ticks(60)
	check(moves.sitting and moves.seat==1.0 and player.cam_pivot.position.y<eyes-.5,"The survivor sits down and the view comes down too")
	var rig: Skeleton3D = player.get_node("Body").find_children("*","Skeleton3D",true,false)[0]
	await rig.skeleton_updated
	var hips: float = (rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Hips"))).origin.y-player.global_position.y
	check(hips<-.6,"The hips rest near the ground (%.2f)"%hips)
	Input.action_press("move_forward");await ticks(8);Input.action_release("move_forward");await ticks(40)
	check(not moves.sitting and absf(player.cam_pivot.position.y-eyes)<.02,"Walking stands up again")
	# ---- logs
	var log_of: StaticBody3D = load("res://scripts/tree_log.gd").lay(player.global_position,-player.global_basis.z,6.0,.15)
	await ticks(3)
	var whole: float = log_of.length
	var other: StaticBody3D = log_of.cut(log_of.to_global(Vector3(0,0,whole*.5-.9)))
	check(other!=null and absf(other.length-.9)<.02 and absf(log_of.length+other.length-whole)<.001,"The axe cuts a log exactly where it is aimed (%.2f + %.2f m)"%[log_of.length,other.length])
	other.global_position += Vector3(0,0,30);await ticks(3)
	log_of.settle(player.global_position+player.global_basis.z*.75,player.global_basis.x);await ticks(3)
	var stool: bool = moves.seat_near()==log_of
	check(stool,"A thick log lying level offers a seat")
	log_of.radius = .10;check(moves.seat_near()==null,"A thin branch does not");log_of.radius = .15
	moves.toggle_sit();await ticks(70);await rig.skeleton_updated
	var seat_y: float = (rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Hips"))).origin.y
	check(moves.rest==log_of and absf(seat_y-(log_of.global_position.y+.15))<.16,"The hips rest on the log (%.2f over its top)"%(seat_y-log_of.global_position.y-.15))
	moves.toggle_sit();await ticks(50)
	check(moves.lift(log_of),"A log goes up on the shoulder");await ticks(80)
	check(log_of.global_position.y>player.global_position.y+.4 and player.interaction_caption()=="PUT LOG DOWN","It rides on the shoulder and can be put down")
	await rig.skeleton_updated
	var grip: float = (rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Wrist.R"))).origin.distance_to(moves.hand(1))
	check(grip<.12,"The hand really holds it (%.2f m)"%grip)
	moves.put_down();await ticks(4)
	check(not moves.carrying() and log_of.collision_layer==3,"It lies down again")
	var wood: int = inv.total("Wood")
	other.interact_survival(player);await ticks(3)
	check((inv.total("Wood"))>wood and not is_instance_valid(other),"A short piece goes in the bag as firewood")
	# ---- hand-dug pit
	var at: Vector3 = player.global_position+Vector3(60,0,0)
	var first: Dictionary = moves.dig(at,Vector3.UP);var small: float = first.size
	for unused in 5: first = moves.dig(at,Vector3.UP)
	check(first.size>small+.5 and first.kept,"Digging by hand widens the same hole (%.2f to %.2f m)"%[small,first.size])
	for unused in 4: director.effects.surfaces.pits._process(400.0)
	check(first.node.visible,"A hole the survivor dug never closes")
	# ---- grass
	var garden: Node = get_first_node_in_group("island_wild_plants")
	for unused in 400:
		if garden.prepared: break
		await process_frame
	check(garden.mow(garden.global_position,1.2) and garden.cuts.size()==1,"A blade mows grass")
	# ---- eating
	var ritual := load("res://scripts/eating_ritual.gd")
	for item in ["Banana","Jackfruit","Coconut","Mango"]:
		var food: Node3D = load("res://scripts/survival_item_visual.gd").create(item);root.add_child(food)
		ritual.attach(food,item);ritual.pose(food,item,1.0,1)
		check(food.get_node("Opened").visible,item+" is opened before it is eaten");food.free()
	# ---- the wing and its drone
	var sky: Node = player.get_node("SkyWatch")
	check(not sky.ready_to_pass(),"AEON's wing stays away in the first days")
	player.survival_day = 8;sky.start_pass()
	sky.wing.global_position = player.global_position-sky._way*30+Vector3.UP*52;sky._gone = 300.0
	await ticks(150)
	check(is_instance_valid(sky.drone) and sky.drone.watching,"It lets go a drone that only watches")
	sky.drone.take_hit(5.0,sky.drone.chest(),player)
	check(not sky.drone.watching,"The drone fights back once it is hit")
	sky.wing.take_hit(500.0,sky.wing.global_position,player)
	for unused in 700:
		await physics_frame
		if sky.wing==null: break
	check(sky.wing==null,"The wing can be shot down and crashes")
	print("%d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
