extends SceneTree
## Owner (2026-12-21): "Why no grass in the land ... inside ocean sand also no
## grass". Island grass now grows all round each island on green turf, the sea
## floor has seagrass meadows, and island shallows fade in a ragged circle.
var checks:=0
var failures:=0
func _initialize() -> void:
	create_timer(240).timeout.connect(func():push_error("FAIL: grass meadows timeout");quit(1))
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if ok:print("PASS: "+label)
	else:failures+=1;push_error("FAIL: "+label)
func frames(count: int=4) -> void:
	for unused in count:await physics_frame
	await process_frame
func source(path: String) -> String:
	return FileAccess.get_file_as_string(path)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var terrain: GDScript=load("res://scripts/underwater_terrain.gd")
	var inside:=0;var lowest:=1.0;var highest:=0.0
	for x in range(-500,500,10):
		for z in range(-500,500,10):
			var m: float=terrain.call("meadow_at",Vector2(x,z))
			lowest=minf(lowest,m);highest=maxf(highest,m)
			if m>0.3:inside+=1
	check(lowest>=0.0 and highest<=1.0,"Meadow strength stays between bare sand and full meadow")
	var share:=float(inside)/10000.0
	check(share>0.2 and share<0.55,"Seagrass meadows cover part of the sea floor, not all of it (%.0f%%)"%(share*100.0))
	var reef: GDScript=load("res://scripts/underwater_reef_visual.gd")
	var tuft: ArrayMesh=reef.call("mesh","Seagrass")
	var triangles:=int(tuft.surface_get_array_len(0)/3.0)
	check(triangles>0 and triangles<=54,"A seagrass tuft is light enough for phones (%d triangles)"%triangles)
	check(tuft.get_aabb().size.y>0.5,"Seagrass leaves stand taller than the old tiny sea grass")
	tuft=null
	var stream_source:=source("res://scripts/underwater_stream.gd")
	check(stream_source.contains("SEAGRASS_PER_TILE := [200,120,230,330,420]"),"Low quality draws the fewest seagrass tufts")
	var sea_floor:=source("res://shaders/undersea_surface.gdshader")
	check(sea_floor.contains("meadow") and sea_floor.contains("sin(sea_point.x*.045+sin(sea_point.z*.031)*2.0)"),"Sand is tinted green under the same meadows as the tufts")
	var grass_source:=source("res://scripts/island_grass.gd")
	check(not grass_source.contains("island_local.z < scatter_radius * 0.60"),"Island grass is no longer kept to one side of each island")
	check(grass_source.contains("ShoreRockCollision"),"Shore rocks stay bare of grass")
	var scene:=source("res://scenes/destination_island.tscn")
	check(scene.contains("scatter_radius = 13.5"),"Destination island grass reaches the whole island")
	check(source("res://shaders/island_terrain.gdshader").contains("turf_amount") and source("res://scripts/island_setup.gd").contains("\"turf_amount\", 0.88"),"Inland ground shows green turf and soil under the grass")
	var ocean_shader:=source("res://shaders/main.gdshader")
	check(ocean_shader.contains("float radial = length(from_centre) * ragged;") and not ocean_shader.contains("min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y))"),"Island shallows fade in a ragged circle, not a square")
	var inv:=root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled=false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player: Node3D=get_first_node_in_group("player")
	for i in 3000:
		await process_frame
		if bool(player.get("restoration_complete")):break
	player.global_position=Vector3(224,-12,78)
	var batch: MultiMeshInstance3D=null
	for i in 2400:
		await process_frame
		for node in current_scene.find_children("SeagrassBatch","MultiMeshInstance3D",true,false):
			var draw:=node as MultiMeshInstance3D
			if draw.global_position.distance_to(Vector3(224,0,78))<80 and draw.multimesh.visible_instance_count>0:batch=draw;break
		if batch!=null:break
	check(batch!=null,"Seagrass tufts are planted on the sea floor near a meadow")
	if batch!=null:
		var mat:=batch.material_override as ShaderMaterial
		var leaf: Color=mat.get_shader_parameter("leaf_colour")
		check(leaf.g>leaf.r and leaf.g>leaf.b,"Seagrass is green")
	batch=null;current_scene.queue_free();await frames(20)
	print("GRASS MEADOWS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
