extends SceneTree
## Owner (2026-12-22): the air tank, floating debris and other objects did not
## look or work well. Props are now built from turned, tubed and rounded
## shapes with real parts; floating pieces lean with the waves; air counts
## from the survivor's head.
var checks:=0
var failures:=0
func _initialize() -> void:
	create_timer(240).timeout.connect(func():push_error("FAIL: props realism timeout");quit(1))
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if ok:print("PASS: "+label)
	else:failures+=1;push_error("FAIL: "+label)
func frames(count: int=4) -> void:
	for unused in count:await physics_frame
	await process_frame
func names(root: Node) -> PackedStringArray:
	var found:=PackedStringArray()
	for node in root.find_children("*","MeshInstance3D",true,false):found.append(str(node.name))
	return found
func triangles(root: Node) -> int:
	var total:=0
	for node in root.find_children("*","MeshInstance3D",true,false):
		var mesh:=(node as MeshInstance3D).mesh
		if mesh==null:continue
		for surface in mesh.get_surface_count():
			var arrays:=mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			total+=int((indices.size() if indices.size()>0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())/3.0)
	return total
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var visuals: GDScript=load("res://scripts/resource_visual.gd")
	var tank: Node3D=load("res://scripts/dive_visual.gd").call("tank")
	var parts:=names(tank)
	for part in ["SteelCylinder","RubberBoot","BrassValve","ValveKnob","FirstStage","RegulatorHose","SecondStage","PressureGauge","GaugeNeedle","CamBand","Backplate","RopeLashing"]:
		check(parts.has(part),"Air tank has its "+part)
	check(triangles(tank)<4500,"Air tank stays light for phones (%d triangles)"%triangles(tank))
	tank.free()
	var expected:={"Rope":["RopeCoil"],"Soil":["BurlapSack","TieCord"],"Stone":[],"Wood":["BranchStub"],"Barrel":["BarrelLid","Bung"],"Motor":["FoamFloat"]}
	for item in expected:
		var prop: Node3D=visuals.call("create",item)
		var found:=names(prop)
		var ok:=true
		for part in expected[item]:ok=ok and found.has(part)
		check(ok and found.size()>0,"Floating %s is built from its real parts"%item)
		check(triangles(prop)<3000,"Floating %s stays light for phones (%d triangles)"%[item,triangles(prop)])
		prop.free()
	var plastic_kinds:={};var metal_kinds:={}
	for i in 24:
		var p: Node3D=visuals.call("create","Plastic");var pn:=names(p)
		plastic_kinds["can" if pn.has("CanBody") else ("bottles" if pn.has("BottleBody") else "other")]=true;p.free()
		var m: Node3D=visuals.call("create","Metal");var mn:=names(m)
		metal_kinds["sheet" if mn.has("CorrugatedSheet") else ("panel" if mn.has("Panel") else "other")]=true;m.free()
	check(plastic_kinds.has("can") and plastic_kinds.has("bottles") and not plastic_kinds.has("other"),"Plastic arrives as a jerrycan or a bundle of float bottles")
	check(metal_kinds.has("sheet") and metal_kinds.has("panel") and not metal_kinds.has("other"),"Metal arrives as corrugated roofing or a bolted panel")
	var breath:=FileAccess.get_file_as_string("res://scripts/survival_progression.gd")
	check(breath.contains("(player.get_node(\"CamPivot\") as Node3D).global_position") and not breath.contains("camera.global_position.y < float(ocean.call(\"get_height\""),"Air is used when the head is underwater, not the camera")
	var inv:=root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled=false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player: Node3D=get_first_node_in_group("player")
	for i in 3000:
		await process_frame
		if bool(player.get("restoration_complete")):break
	var raft: Node3D=get_first_node_in_group("raft")
	var log: RigidBody3D=(load("res://scenes/debris.tscn") as PackedScene).instantiate()
	log.set("item_name","Wood");log.set("current_speed",0.0)
	current_scene.add_child(log);log.global_position=raft.global_position+Vector3(0,0,-10)
	var ocean: Node=get_first_node_in_group("ocean")
	var worst:=1.0
	for i in 240:
		await physics_frame
		if i>90 and i%10==0:
			var at:=log.global_position;var y:=float(ocean.call("get_height",at))
			var water_up:=Vector3(y-float(ocean.call("get_height",at+Vector3(.35,0,0))),.35,y-float(ocean.call("get_height",at+Vector3(0,0,.35)))).normalized()
			worst=minf(worst,log.global_basis.y.normalized().dot(water_up))
	check(is_finite(log.global_position.y) and absf(log.global_position.y-float(ocean.call("get_height",log.global_position)))<0.5,"A floating log stays at the surface")
	check(worst>0.97,"A floating log leans with the wave slope (worst match %.3f)"%worst)
	log.queue_free();current_scene.queue_free();await frames(20)
	print("PROPS REALISM: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
