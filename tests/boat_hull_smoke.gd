extends SceneTree
## Rowboat on the sea: dry inside at every wave height, rides the slope, and the
## seated survivor's hips, hands and feet are where the boat expects them.
const VISUAL:=preload("res://scripts/rowboat_visual.gd")
var checks:=0
var failures:=0

func _initialize() -> void:
	create_timer(240).timeout.connect(func():quit(1));call_deferred("run")

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures+=1
	print("PASS: " if ok else "FAIL: ",label)

func frames(count: int) -> void:
	for i in count:await physics_frame

func triangles(root_node: Node) -> int:
	var total:=0
	for node in root_node.find_children("*","MeshInstance3D",true,false):
		for surface in node.mesh.get_surface_count():
			var arrays: Array=node.mesh.surface_get_arrays(surface)
			var index: Variant=arrays[Mesh.ARRAY_INDEX]
			total+=(index.size() if index!=null and index.size()>0 else arrays[Mesh.ARRAY_VERTEX].size())/3
	return total

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):print("FAIL: isolated data folder required");quit(2);return
	root.get_node("Inventory").new_game_reset(true);root.get_node("Stats").enabled=false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player: CharacterBody3D=get_first_node_in_group("player")
	for i in 2500:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared:break
	var boats:=player.get_node("BoatBuilding");boats.ready_to_launch=true
	check(boats.launch(),"A rowboat is launched")
	var boat: CharacterBody3D=boats.boat;var sea:=get_first_node_in_group("ocean")
	boat.global_position=Vector3(150,0,-60);boat.rotation.y=.6
	player.global_position=boat.global_position+Vector3(1.6,1.2,0);player.cam_mode=1;player._apply_camera_mode()
	boat.board(player);await frames(70);player.get_node("SurvivalAction").stop()
	var count:=triangles(boat._visual)
	check(count<=6000,"The boat stays under 6000 triangles (%d)"%count)
	var materials: Dictionary={}
	for node in boat._visual.find_children("*","MeshInstance3D",true,false):materials[node.material_override]=true
	check(materials.size()==2,"Timber and iron are the only two materials")
	Input.action_press("move_forward")
	for height in [.5,1.3]:
		sea.wave_height=height
		await frames(90)
		var over:=-INF;var tilt:=0.0;var follow:=0.0;var samples:=0
		for step in 240:
			await physics_frame
			var hull: Node3D=boat._visual
			tilt=maxf(tilt,maxf(absf(boat.rotation.x),absf(boat.rotation.z)))
			follow=maxf(follow,absf(boat.global_position.y-float(sea.get_height(boat.global_position))))
			if step%6!=0:continue
			# Water over the gunwale anywhere in the hull would show inside.
			for t in [.1,.3,.5,.7,.9]:
				for across in [-.9,0.0,.9]:
					var at: Vector3=hull.to_global(Vector3(across*VISUAL.hull_half_width(t,1),0,(t-.5)*VISUAL.HULL_LENGTH))
					at.y=sea.get_height(at)
					var local:=hull.to_local(at);samples+=1
					over=maxf(over,local.y-(VISUAL.HULL_BOTTOM+VISUAL.HULL_DEPTH+VISUAL.keel_lift(t)))
		check(over<0.0,"Waves %.1f: the sea stays below the gunwale (closest %.2f m over %d points)"%[height,over,samples])
		check(follow<.2 and tilt>.01 and tilt<.35,"Waves %.1f: rides the sea (off by %.2f m, tilts %.2f rad)"%[height,follow,tilt])
	Input.action_release("move_forward")
	var material: ShaderMaterial=sea._mat
	var inverse: Transform3D=material.get_shader_parameter("world_to_hull")
	check(material.get_shader_parameter("hull_cut")==true and inverse.is_equal_approx(boat._visual.global_transform.affine_inverse()),"The ocean cut follows the hull's heave, pitch and roll")
	sea.wave_height=.5;await frames(90)
	var rig: Skeleton3D=player.get_node("Body/BeachSurvivor/Rig/Skeleton3D")
	for mode in [1,0]:
		player.cam_mode=mode;player._apply_camera_mode();boat._rowing_weight=0;await frames(4)
		var seen: Dictionary={}
		var reader:=func():
			for bone in ["Hips","Wrist.R","Wrist.L","Foot.R","Foot.L"]:
				seen[bone]=boat.to_local(rig.global_transform*rig.get_bone_global_pose(rig.find_bone(bone)).origin)
		rig.skeleton_updated.connect(reader);await process_frame;await process_frame;rig.skeleton_updated.disconnect(reader)
		var label:="First person" if mode==0 else "Third person"
		check(player.get_node("Body").visible and seen.has("Hips"),label+": the seated body is drawn")
		if not seen.has("Hips"):continue
		check(seen["Hips"].distance_to(boat.HIPS)<.06,label+": hips rest on the bench")
		for side in ["R","L"]:
			var oar: Node3D=boat._visual.get_node("Oars/OarRight" if side=="R" else "Oars/OarLeft")
			var grip:=boat.to_local(oar.to_global(Vector3(-.375 if side=="R" else .375,0,0)))
			check(seen["Wrist."+side].distance_to(grip)<.17,label+": "+side+" hand is on its oar (%.2f m)"%seen["Wrist."+side].distance_to(grip))
			var sole: Vector3=boat.FOOT*Vector3(1 if side=="R" else -1,1,1)
			check(seen["Foot."+side].distance_to(sole)<.08,label+": "+side+" foot is on the floorboards")
	check(player.get_node("CamPivot").has_meta("seat_offset"),"The eye is lowered to a seated height")
	boat._release_driver();await frames(3)
	check(not player.get_node("CamPivot").has_meta("seat_offset") and player.get_node("Body").rotation.is_zero_approx() and player.get_node("Body").visible==(player.cam_mode!=0),"Leaving restores the camera and body")
	print("BOAT_HULL_SMOKE: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
