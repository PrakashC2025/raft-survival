extends SceneTree
## Owner (2026-12-22): the game still felt like it was hanging, the worn air
## tank did not sit on the body, the camera view was poor and the cargo flag
## floating in the ocean looked fake. This checks the fixes.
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
func names(root: Node) -> PackedStringArray:
	var found:=PackedStringArray()
	for node in root.find_children("*","Node3D",true,false):found.append(str(node.name))
	return found
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	# First-time prop building moves to the loading screen.
	var started:=Time.get_ticks_usec()
	(load("res://scripts/prop_warmup.gd") as GDScript).call("warm")
	var warm_ms:=(Time.get_ticks_usec()-started)/1000.0
	started=Time.get_ticks_usec()
	var motor: Node3D=(load("res://scripts/resource_visual.gd") as GDScript).call("create","Motor")
	var tank: Node3D=(load("res://scripts/dive_visual.gd") as GDScript).call("tank")
	var again_ms:=(Time.get_ticks_usec()-started)/1000.0
	print("warm-up %.1f ms, motor and tank afterwards %.2f ms"%[warm_ms,again_ms])
	check(again_ms<warm_ms*.25,"After the loading warm-up, a motor and an air tank build from the mesh cache")
	motor.free();tank.free()
	var menu:=FileAccess.get_file_as_string("res://scripts/main_menu.gd")
	check(menu.contains("prop_warmup.gd") and menu.contains("prop warm-up"),"The loading worker runs the prop warm-up")
	var presets:=FileAccess.get_file_as_string("res://export_presets.cfg")
	check(presets.contains("shader_baker/enabled=true"),"The Android export bakes shaders so the phone doesn't compile them mid-game")
	var inv:=root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled=false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player=get_first_node_in_group("player")
	for i in 3000:
		await frames()
		if player.restoration_complete:break
	# Worn tank: on the back, along the spine, with straps.
	var prog:=player.get_node("SurvivalProgression");prog.diving_tank=true;prog.air_tank_seconds=180
	player.cam_mode=1;player.call("_apply_camera_mode")
	await frames(30)
	var worn:Node3D=prog.get("_back_tank")
	var body:Node3D=player.get_node("Body")
	check(worn.visible,"The worn tank shows in third person")
	var local:=body.global_transform.affine_inverse()*worn.global_position
	check(local.z>.05,"The worn tank sits behind the body, not inside the chest (%.2f)"%local.z)
	var up:=body.global_basis.inverse()*worn.global_basis.y.normalized()
	check(up.normalized().y>.85,"The worn tank stands upright along the spine")
	var found:=names(worn)
	check(found.has("ShoulderStrap") and found.has("WaistBelt") and found.has("BeltBuckle"),"The worn tank has shoulder straps and a waist belt")
	# Third-person camera.
	var arm:SpringArm3D=player.get_node("CamPivot/SpringArm3D")
	var camera:Camera3D=arm.get_node("Camera3D")
	check(arm.spring_length<2.6 and arm.position.x>.3,"The third-person camera sits close over the shoulder")
	check(absf(camera.fov-68.0)<.5,"Third person uses a natural field of view")
	check(player.get_node("CamPivot").rotation.x<-.05,"Third person looks a little down at the player and the water")
	player.cam_mode=0;player.call("_apply_camera_mode")
	check(absf(camera.fov-75.0)<.5,"First person keeps its wider view")
	# Drift cargo: lashed crate, marker float, pole and cloth pennant.
	var salvage=player.get_node("OceanSalvage")
	for k in 20:
		if get_nodes_in_group("drift_cache").size()>0:break
		salvage.spawn_cache();await frames(2)
	var cache=get_first_node_in_group("drift_cache")
	check(cache!=null,"Drift cargo appears")
	if cache!=null:
		var parts:=names(cache)
		for part in ["Slat","CornerPost","LidBoard","NetLine","MarkerFloat","WhipPole","PennantCloth","Strobe"]:
			check(parts.has(part),"The drift cargo has its %s"%part)
		var flat_boards:=0
		for node in cache.find_children("*","MeshInstance3D",true,false):
			if (node as MeshInstance3D).mesh is BoxMesh:flat_boards+=1
		check(flat_boards==0,"No flat box flag or box planks remain on the cargo")
		var cloth:MeshInstance3D=cache.find_child("PennantCloth",true,false)
		var before:=(cloth.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		cache._wave_pennant(1.37)
		var after:=(cloth.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		check(before[before.size()-1].distance_to(after[after.size()-1])>.005 and after.size()<60,"The pennant cloth ripples, with a light mesh")
		var hull:Node3D=cache.find_child("Hull",true,false)
		check(hull.position.y<-.1,"The crate rides low in the water")
	print("FIT CARGO HANGING SMOKE: %d checks, %d failures"%[checks,failures])
	current_scene.queue_free();await frames(20)
	quit(1 if failures>0 else 0)
