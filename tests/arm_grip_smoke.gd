extends SceneTree
## Owner (2026-12-22, "Fix them"): a real first-person arm and hand, the rod
## raised over the shoulder on the cast wind-up, and hands that actually hold
## the rod, the food and the bowl.
var checks:=0
var failures:=0
func _initialize() -> void:
	call_deferred("run")
func frames(n: int=1) -> void:
	for i in n:await process_frame
func check(ok: bool, label: String) -> void:
	checks+=1
	if ok:print("PASS: "+label)
	else:failures+=1;push_error("FAIL: "+label)
func _arm_mesh(path: String) -> MeshInstance3D:
	var scene:=(load(path) as PackedScene).instantiate() as Node3D
	var found:=scene.find_children("*","MeshInstance3D",true,false)
	var mesh_instance:=found[0] as MeshInstance3D if not found.is_empty() else null
	if mesh_instance!=null:mesh_instance=mesh_instance.duplicate() as MeshInstance3D
	scene.free()
	return mesh_instance
func _tip_on_palm_side(rig: Skeleton3D, side: String) -> float:
	var wrist:=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Wrist."+side))
	var knuckle:=(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Middle1."+side))).origin
	var tip:=(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Middle4."+side))).origin
	var axis:=(knuckle-wrist.origin).normalized()
	var off:=tip-wrist.origin;off-=axis*off.dot(axis)
	return off.dot(wrist.basis.z.normalized())
var _seen:={}
func _capture(rig: Skeleton3D) -> void:
	# Bone poses changed by a modifier are only readable while it reports.
	var GRIP:=load("res://scripts/rope_hand_grip.gd")
	var wrist_bone:=rig.find_bone("Wrist.R");var knuckle_bone:=rig.find_bone("Middle1.R")
	var wrist:=rig.global_transform*rig.get_bone_global_pose(wrist_bone)
	var knuckle:=(rig.global_transform*rig.get_bone_global_pose(knuckle_bone)).origin
	var palm:Vector3=GRIP.palm_point(rig,wrist_bone,knuckle_bone)
	_seen={"curl":_tip_on_palm_side(rig,"R"),"palm":palm,
		"along":(palm-wrist.origin).dot((knuckle-wrist.origin).normalized())/wrist.origin.distance_to(knuckle),
		"depth":(palm-wrist.origin).dot(wrist.basis.z.normalized())}
func _sample(rig: Skeleton3D) -> Dictionary:
	_seen={}
	var modifier:=rig.get_node("HeldArmPose")
	modifier.modification_processed.connect(_capture.bind(rig),CONNECT_ONE_SHOT)
	for i in 30:
		await frames()
		if not _seen.is_empty():break
	return _seen
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	create_timer(300).timeout.connect(func():push_error("FAIL: arm grip timeout");quit(1))
	# The first-person arm is the survivor's own textured skin, not a mannequin.
	var relaxed:=_arm_mesh("res://models/first_person_arm.scn")
	var grip:=_arm_mesh("res://models/first_person_arm_grip.scn")
	check(relaxed!=null and grip!=null,"Both first-person arm poses load")
	var skin:=relaxed.get_active_material(0) as BaseMaterial3D
	check(skin!=null and skin.albedo_texture!=null and skin.albedo_texture.resource_path.ends_with("mixamo_survivor_Bodymat_albedo.png") and skin.normal_texture!=null,"The arm uses the survivor's skin colour and normal maps")
	var box:=relaxed.mesh.get_aabb()
	check(box.position.z<-.18 and box.end.z>.30 and relaxed.mesh.get_faces().size()/3>1000,"Hand reaches forward and the forearm runs back toward the elbow")
	check(grip.mesh.get_aabb().position.y<box.position.y-.01,"The holding pose closes the fingers further than the relaxed hand")
	relaxed.free();grip.free()
	var MAT:=load("res://scripts/object_materials.gd")
	var probe:=(load("res://models/first_person_arm.scn") as PackedScene).instantiate() as Node3D
	MAT.apply_model(probe,MAT.Kind.SKIN)
	var after:=(probe.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D).get_active_material(0) as BaseMaterial3D
	check(after!=null and after.albedo_texture!=null,"The skin material keeps its texture after the shared material pass")
	probe.free()
	var inv:=root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled=false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player=get_first_node_in_group("player")
	for i in 3000:
		await frames()
		if player.restoration_complete:break
	player.set_physics_process(false)
	var service:=player.get_node("SurvivalServices");service.set_process(false)
	var action:=player.get_node("SurvivalAction");action.set_process(false)
	for index in inv.SLOT_COUNT:inv.slots[index]={}
	inv.call("_recompute");inv.changed.emit()
	inv.call("add","Fishing Rod",1);service.call("equip_owned","Fishing Rod")
	player.cam_mode=0;player.call("_apply_camera_mode");player.call("_update_hand_item")
	var hand:Node3D=player._hand_item.get_node_or_null("HumanHand")
	check(hand!=null and hand.scene_file_path=="res://models/first_person_arm_grip.scn","First person holds the rod with the closed-fingered arm")
	# The cast wind-up lifts the rod tip up behind the shoulder, then whips it.
	action.call("play","cast",.8,player.global_position+Vector3(0,0,-7),"")
	action.elapsed=action.duration*.20
	var back:Dictionary=action.call("sample_pose")
	action.elapsed=action.duration*.34
	var whip:Dictionary=action.call("sample_pose")
	check(back.view_rot.x>1.2,"On the wind-up the rod points up over the shoulder")
	check(whip.view_rot.x<back.view_rot.x-.8 and whip.view_rot.x>-.2,"The whip brings the rod forward to a raised finish")
	# Third person: the fingers close round the rod and it sits in the palm.
	player.cam_mode=1;player.call("_apply_camera_mode")
	action.elapsed=action.duration*.20
	var rig:Skeleton3D=player.get_node("Body/BeachSurvivor/Rig/Skeleton3D")
	var held:Dictionary=await _sample(rig)
	check(float(held.get("curl",0.0))>.02,"Third-person fingers curl into the palm while holding")
	check(float(held.get("along",0.0))>.45 and float(held.get("along",1.0))<.8 and float(held.get("depth",0.0))>.01,"Held things sit across the palm, not at the wrist")
	action.call("stop")
	# Eating: the bowl rests in a cupped hand in third person.
	inv.call("add","Cooked Fish",2);service.call("equip_owned","Cooked Fish")
	check(service.call("use_item","Cooked Fish"),"Cooked fish can be eaten")
	action.elapsed=action.duration*.305;action.call("_process",0.0)
	var eating:Dictionary=await _sample(rig)
	var food:Node3D=action._tool
	var item_at:=food.global_position if is_instance_valid(food) else Vector3.INF
	check(not eating.is_empty() and item_at.distance_to(eating.palm)<.12,"Third-person food stays in the hand")
	check(float(eating.get("curl",0.0))>.01,"The eating hand cups round the bowl")
	action.call("stop")
	# First person: every held thing is in the fist or on the palm, never beside the hand.
	player.cam_mode=0;player.call("_apply_camera_mode")
	var hold=load("res://scripts/hand_hold.gd")
	for item in ["Banana","Carrot","Tomato","Coconut","Axe","Medkit","Scrap Rifle","Fishing Rod"]:
		inv.call("add",item,1);player.active_item=item;player.call("_update_hand_item");await frames(2)
		hold.live(player._hand_item,.5,0.0,0.0,player.camera)
		var fist:Node3D=player._hand_item.get_node("HumanHand")
		var closed:MeshInstance3D=hold.skin(fist)
		var spec:Dictionary=hold.spec(item)
		var open_at:=closed.find_blend_shape_by_name("open")
		check(open_at>=0 and closed.get_blend_shape_value(open_at)<.05 or item in ["Medkit"],"The fingers have closed on the "+item)
		if not spec.is_empty():check((fist.transform*hold.FIST).distance_to(spec.at)<.03,"The handle of the %s runs through the fist"%item)
		var elbow:Vector3=player.camera.to_local(fist.to_global(Vector3(0,-.05,.34)))
		check(elbow.y<-.06,"The forearm comes from below, not across the view: "+item)
	print("ARM GRIP SMOKE: %d checks, %d failures"%[checks,failures])
	current_scene.queue_free();await frames(20)
	quit(1 if failures>0 else 0)
