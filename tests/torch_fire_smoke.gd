extends SceneTree
## Fire sticks behave like real torches: a burning stick lights unlit fires and
## wall torches, mounts on walls and door frames with a real aim ray, and an
## out-of-reach wall explains itself instead of putting the held flame out.
var checks := 0
var failures := 0
var player: CharacterBody3D
var inv: Node
var prog: Node

func _initialize() -> void:call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value:print("PASS: "+message)
	else:failures += 1;push_error("FAIL: "+message)
func frames(count: int=3) -> void:
	for unused in count:await process_frame
func aim(at: Vector3) -> void:
	player.camera.look_at(at);player.call("_update_aim")
func finish_action(count: int=140) -> void:
	await frames(count)

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await frames(1)
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared:break
	await frames(20)
	prog = player.get_node("SurvivalProgression")
	var built: Node3D = get_first_node_in_group("raft").get_node("BuiltPieces")
	var start: Vector3 = player.global_position
	inv.add("Torch",3);player.get_node("SurvivalServices").equip_owned("Torch")
	var fire: Node3D = player.build_pieces[player.BUILD_RECIPE_NAMES.find("Bonfire")].instantiate()
	built.add_child(fire);fire.global_position = start+Vector3(0,0,1.4);fire.set("burning",true);fire.set("fuel",90.0)
	await frames(5)
	aim(fire.global_position)
	check(player.interaction_caption()=="LIGHT TORCH","An unlit stick offers to light from a burning bonfire")
	prog.use_torch();await finish_action()
	check(prog.is_held_lit() and player.active_item=="Burning Torch","The stick catches fire from the bonfire")
	# Mount on a real wall using the real aim ray.
	var wall: Node3D = player.build_pieces[player.BUILD_RECIPE_NAMES.find("Wall")].instantiate()
	built.add_child(wall);wall.global_position = start+Vector3(0,.15,-2.2)
	await frames(5)
	player.global_position = start;aim(wall.global_position)
	check(player.interaction_caption()=="PLACE TORCH","Aiming at a wall offers PLACE TORCH")
	prog.use_torch();await finish_action()
	var mounted: Node3D = built.find_child("WallTorch_*",false,false)
	check(mounted!=null and mounted.burning,"The burning stick hangs on the wall and keeps burning")
	if mounted==null:print("TORCH FIRE: %d checks, %d failures"%[checks,failures+1]);quit(1);return
	# Light a fresh stick from the wall torch.
	player.get_node("SurvivalServices").equip_owned("Torch");await frames(5)
	aim(mounted.global_position+Vector3(0,.4,0))
	check(player.interaction_caption()=="LIGHT TORCH","A lit wall torch can light another stick")
	prog.use_torch();await finish_action()
	check(prog.is_held_lit(),"A second stick lights from the first one on the wall")
	# A burning stick lights a dead bonfire with no stones.
	fire.set("burning",false);fire.set("fuel",0.0)
	var wood: int = inv.total("Wood");var stones: int = inv.total("Stone")
	aim(fire.global_position)
	check(player.interaction_caption()=="LIGHT FIRE","A burning stick offers to light an unlit bonfire")
	prog.use_torch();await finish_action()
	check(fire.burning and float(fire.fuel)>0 and inv.total("Wood")==wood-1 and inv.total("Stone")==stones,"The bonfire catches from the torch, uses one wood and no stones")
	# A burning stick lights an unlit wall torch.
	mounted.set("burning",false);mounted.set("fuel",0.0);mounted.call("_update_flame")
	aim(mounted.global_position+Vector3(0,.4,0))
	check(player.interaction_caption()=="LIGHT WALL TORCH","A burning stick offers to light an unlit wall torch")
	prog.use_torch();await finish_action()
	check(mounted.burning and float(mounted.end_time)>0,"The wall torch catches and burns until dawn")
	# Door frames hold torches too.
	var door: Node3D = player.build_pieces[player.BUILD_RECIPE_NAMES.find("Door")].instantiate()
	built.add_child(door);door.global_position = start+Vector3(2.0,.15,0);door.rotation.y = PI/2
	await frames(5)
	aim(door.global_position)
	check(bool(player.call("_resolve_wall_torch").get("valid",false)),"A closed door's frame post can take a torch")
	var before: int = built.get_child_count()
	prog.use_torch();await finish_action()
	check(built.get_child_count()==before+1 and prog.is_held_lit(),"The torch mounts beside the door and the next stick stays lit")
	# A wall out of reach explains itself and the flame is kept.
	wall.global_position = start+Vector3(0,.15,-5.2);await frames(5)
	aim(wall.global_position+Vector3(-.6,0,0))
	check(player.interaction_caption()=="PLACE TORCH","A wall a few steps away still reads as a mount target")
	var lit_before: bool = prog.is_held_lit()
	prog.use_torch();await finish_action(100)
	check(lit_before and prog.is_held_lit(),"Trying to mount out of reach keeps the held torch burning")
	print("TORCH FIRE: %d checks, %d failures"%[checks,failures])
	current_scene.queue_free();await frames(5)
	quit(1 if failures else 0)
