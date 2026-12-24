extends SceneTree
## Shoes rest on the real surface on level sand and on slopes, prints lie under
## the shoes, and an idle arm lets a tool hang instead of holding it out.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(value: bool,message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
var player: CharacterBody3D
var rig: Skeleton3D
var soles := {}
func ground(at: Vector3) -> float:
	var skip: Array[RID] = [player.get_rid()]
	for i in 12:
		var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*30,at+Vector3.DOWN*30,1,skip))
		if hit.is_empty(): return -INF
		if hit.collider is StaticBody3D and hit.collider.get_script()==null: return hit.position.y
		skip.append(hit.collider.get_rid())
	return -INF
func read_soles() -> void:
	for side in ["R","L"]:
		soles[side] = rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Toe."+side)).origin
	soles.wrist = player.to_local(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Wrist.R")).origin)
func gap() -> float:
	var worst := 0.0
	for side in ["R","L"]: worst = maxf(worst,absf(soles[side].y-ground(soles[side])))
	return worst
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for i in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	player.get_node("RobotDirector").set_process(false)
	player.cam_mode = 1;player.call("_apply_camera_mode")
	player.rope_gun_selected = false;player.set("active_item","")
	var island := current_scene.get_node("Island") as Node3D
	var beach := island.global_position+Vector3(0,0,24.5)
	player.set_physics_process(false);player.global_position = beach+Vector3.UP*10
	for i in 900:
		await physics_frame
		if ground(beach)>0.0: break
	for i in 60: await physics_frame
	player.set_physics_process(true)
	rig = player.get_node("Body/BeachSurvivor").find_children("*","Skeleton3D",true,false)[0]
	rig.skeleton_updated.connect(read_soles)
	var spots := [beach]
	for x in range(-26,27,4):
		var at := island.global_position+Vector3(x,0,22)
		var across := absf(ground(at+Vector3(.3,0,0))-ground(at-Vector3(.3,0,0)))
		if ground(at)>.9 and across>.05 and across<.30 and spots.size()<4: spots.append(at)
	for at in spots:
		player.global_position = Vector3(at.x,ground(at)+1.0,at.z);player.velocity = Vector3.ZERO
		for i in 90: await physics_frame
		check(gap()<.05,"both shoes rest on the ground (gap %.3f m)"%gap())
	var knee := rig.get_bone_global_pose(rig.find_bone("LowerLeg.R"))
	check(knee.is_finite(),"leg pose stays finite")
	Input.action_press("move_forward")
	var before := int(player.get("_footfall_count"))
	for i in 100: await physics_frame
	Input.action_release("move_forward")
	check(int(player.get("_footfall_count"))>before,"walking makes footfalls")
	var prints: Node = player.get("_footprint_manager")
	var far := 0.0;var shown := 0
	for decal in prints._decals:
		if decal.visible:
			shown += 1;far = maxf(far,absf(decal.global_position.y-ground(decal.global_position)))
	check(shown>0 and far<.04,"%d prints lie on the sand (largest gap %.3f m)"%[shown,far])
	inv.add("Axe",1);player.get_node("SurvivalServices").equip_owned("Axe")
	for i in 90: await physics_frame
	var rest: float = soles.wrist.y
	check(rest<.12,"an idle axe arm hangs loose (wrist %.2f)"%rest)
	player.call("play_action","chop",.8)
	var top := rest
	for i in 45:
		await physics_frame
		top = maxf(top,soles.wrist.y)
	check(top>rest+.08,"the arm comes up to work (wrist %.2f)"%top)
	print("FEET GROUND: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
