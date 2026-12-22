extends SceneTree
## Owner (2026-12-22): "make more perfect fish and movements and inside grass".
## Checks the realistic fish mesh, its swim wave, fish that face their own
## direction of travel, and the dense seagrass carpet around a diver.
const TERRAIN:=preload("res://scripts/underwater_terrain.gd")
var checks:=0
var failures:=0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if ok:print("PASS: "+label)
	else:failures+=1;push_error("FAIL: "+label)
func run() -> void:
	create_timer(200).timeout.connect(func():push_error("FAIL: fish grass timeout");quit(1))
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var fish: GDScript=load("res://scripts/fish_visual.gd")
	var mesh: ArrayMesh=fish.call("mesh")
	var triangles:=0
	for surface in mesh.get_surface_count():
		var arrays:=mesh.surface_get_arrays(surface)
		var indices: Variant=arrays[Mesh.ARRAY_INDEX]
		var count: int=(indices as PackedInt32Array).size() if indices is PackedInt32Array else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		triangles+=int(count/3.0)
	print("fish triangles ",triangles)
	check(mesh.get_surface_count()==2 and triangles>400 and triangles<900,"The fish has a smooth body and separate fins, light enough for a school of 32 (%d triangles)"%triangles)
	var body:=mesh.surface_get_arrays(0)
	var colours: PackedColorArray=body[Mesh.ARRAY_COLOR]
	var vertices: PackedVector3Array=body[Mesh.ARRAY_VERTEX]
	var top:=Color.WHITE;var bottom:=Color.BLACK
	for index in vertices.size():
		if vertices[index].y>.045:top=colours[index]
		if vertices[index].y< -.045:bottom=colours[index]
	check(top.get_luminance()<bottom.get_luminance()*.6,"The fish has a dark back and a pale belly")
	var bounds:=mesh.get_aabb()
	check(bounds.size.z>.4 and bounds.size.z>bounds.size.y*3 and bounds.size.y>bounds.size.x*1.4,"The fish is long, deep and narrow, head along -Z")
	var node: Node3D=fish.call("create",.42,false)
	var aabb:=(node.get_child(0) as MeshInstance3D)
	var world_bounds:=aabb.transform*aabb.get_aabb()
	check(absf(world_bounds.get_center().x)<.02 and world_bounds.size.x>.38,"A held or food fish is centred with its head along +X like the old model")
	node.free()
	var shader:=FileAccess.get_file_as_string("res://shaders/underwater_fish.gdshader")
	check(shader.contains("VERTEX.x += wave") and shader.contains("tail * tail"),"The body wave bends sideways and grows toward the tail")
	var shoal_source:=FileAccess.get_file_as_string("res://scripts/underwater_shoal.gd")
	check(shoal_source.contains("FISH.mesh()") and not shoal_source.contains("coastal_fish.glb"),"Underwater schools use the realistic fish in one batch")
	var shoal: Node3D=(load("res://scripts/underwater_shoal.gd") as GDScript).new()
	root.add_child(shoal);await process_frame
	var headings:=[]
	for index in 6:headings.append(-(shoal.call("fish_transform",index) as Transform3D).basis.z.normalized())
	var different:=false
	for index in range(1,6):
		if (headings[index] as Vector3).angle_to(headings[0])>.02:different=true
	check(different,"Each fish in a school faces its own way of travel instead of the whole school turning as one block")
	shoal.free()
	# Dense seagrass around the diver.
	var near: MultiMeshInstance3D=(load("res://scripts/seagrass_near.gd") as GDScript).new()
	root.add_child(near);await process_frame
	var best:=Vector2.ZERO;var score:=-1.0
	for x in range(40,200,6):
		for z in range(-40,140,6):
			var point:=Vector2(x,z)
			if TERRAIN.surface_height(point)>-26 and TERRAIN.meadow_at(point)>score:score=TERRAIN.meadow_at(point);best=point
	var placed: int=near.call("refill",best)
	print("near seagrass ",placed)
	check(placed>=250,"A meadow around the diver gets a dense seagrass carpet (%d tufts)"%placed)
	var first:=near.multimesh.get_instance_transform(0).origin
	near.call("refill",best+Vector2(.01,0))
	check(near.multimesh.get_instance_transform(0).origin.distance_to(first)<.001,"Tufts stay put on a world grid when the diver moves")
	var bare:=Vector2.ZERO;var lowest:=2.0
	for x in range(-300,300,10):
		for z in range(-300,300,10):
			var point:=Vector2(x,z)
			if TERRAIN.meadow_at(point)<lowest and TERRAIN.surface_height(point)>-40:lowest=TERRAIN.meadow_at(point);bare=point
	var on_sand: int=near.call("refill",bare)
	check(on_sand<placed*.5,"Bare sand outside meadows stays mostly open (%d tufts)"%on_sand)
	check(near.multimesh.instance_count<=950,"The carpet is one batch of at most 950 tufts")
	near.free()
	print("FISH GRASS SMOKE: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
