extends SceneTree
## Auto graphics on a low-memory phone starts on the Low profile: half the
## island foliage, the small grass budget, fewer drifting specks and a smaller
## fish school, while other phones keep their normal Auto profile.
var checks := 0
var failures := 0
func _initialize() -> void:call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value:print("PASS: "+message)
	else:failures += 1;push_error("FAIL: "+message)
func frames(count: int=3) -> void:
	for unused in count:await process_frame
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	var settings := root.get_node("GameSettings")
	settings.quality = 0
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player = get_first_node_in_group("player")
	for unused in 3000:
		await frames(1)
		if player.restoration_complete:break
	await frames(30)
	var performance := get_first_node_in_group("mobile_performance")
	check(settings.profile_index()==0,"Auto keeps its own profile on an ordinary device")
	settings.force_low_memory = true
	check(settings.low_memory_device() and settings.profile_index()==1,"A low-memory phone runs Auto on the Low profile")
	performance._last_quality = -1;performance.call("_apply_profile")
	var foliage_ok := true;var counted := 0
	for node in get_nodes_in_group("island_landscape_foliage"):
		var batch := node as MultiMeshInstance3D
		if batch==null or batch.multimesh==null or batch.get_meta("interactive_foliage",false):continue
		counted += 1
		if batch.multimesh.visible_instance_count>maxi(1,floori(batch.multimesh.instance_count*0.5)):foliage_ok=false
	check(counted==0 or foliage_ok,"Decorative foliage is halved on a low-memory phone")
	for unused in 1200:
		if get_first_node_in_group("underwater_motes")!=null:break
		await frames(1)
	var motes: MultiMeshInstance3D = get_first_node_in_group("underwater_motes")
	check(motes!=null,"The drifting specks exist once the underwater world is ready")
	if motes!=null:
		motes._ocean=null;motes.set("_strength",1.0)
		var ocean=get_first_node_in_group("ocean");ocean.set("_diving_background",true)
		motes.call("_process",.1)
		check(motes.multimesh.visible_instance_count==motes.HALF_COUNT,"Half the drifting specks are drawn")
		ocean.set("_diving_background",false)
	var shoal: Node3D = get_first_node_in_group("underwater_shoal")
	if shoal!=null:
		shoal.set("_light_tick",1.0);player.global_position=shoal.global_position+Vector3(0,0,5);shoal.call("_process",.1)
		check(shoal._parts[0].multimesh.visible_instance_count==20,"Fish schools draw 20 fish instead of 32")
	settings.force_low_memory = false
	check(settings.profile_index()==0,"Turning the flag off restores Auto")
	print("LOW MEMORY: %d checks, %d failures"%[checks,failures])
	current_scene.queue_free();await frames(5)
	quit(1 if failures else 0)
