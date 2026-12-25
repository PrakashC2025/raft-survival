extends SceneTree
## Animal models and rig: one light skinned mesh each, faces outward, legs that
## reach where they are told, limp bodies that rest on the ground, and every
## pose running without error.
var checks:=0
var failures:=0

func check(ok: bool,text: String) -> void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL: "+text)

func _initialize() -> void:
	create_timer(200).timeout.connect(func():quit(1));call_deferred("run")

## Vertices of the mesh as the skeleton currently holds them, in model space.
func skinned(model: Node3D,skeleton: Skeleton3D) -> PackedVector3Array:
	var part: MeshInstance3D=model.find_children("*","MeshInstance3D",true,false)[0]
	var arrays:=part.mesh.surface_get_arrays(0)
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array=arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
	var binds: Array[Transform3D]=[]
	for index in part.skin.get_bind_count():
		var bone:=part.skin.get_bind_bone(index)
		if bone<0:bone=skeleton.find_bone(part.skin.get_bind_name(index))
		binds.append(skeleton.get_bone_global_pose(bone)*part.skin.get_bind_pose(index))
	var each:=bones.size()/points.size()
	var result:=PackedVector3Array();result.resize(points.size())
	for i in points.size():
		var at:=Vector3.ZERO
		for k in each:at+=(binds[bones[i*each+k]]*points[i])*weights[i*each+k]
		result[i]=at
	return result

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var rigs: GDScript=load("res://scripts/animal_rig.gd")
	for species in rigs.FILES:
		var model: Node3D=rigs.create(species);root.add_child(model)
		var meshes:=model.find_children("*","MeshInstance3D",true,false)
		check(meshes.size()==1,species+" is one mesh")
		var part: MeshInstance3D=meshes[0]
		var mesh: Mesh=part.mesh
		check(mesh.get_surface_count()==1 and part.material_override!=null,species+" is one draw call with one material")
		var arrays:=mesh.surface_get_arrays(0)
		var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		check(order.size()/3<9000,"%s has %d triangles, under 9000"%[species,order.size()/3])
		var volume:=0.0
		for i in range(0,order.size(),3):
			# Godot winds front faces clockwise.
			volume+=points[order[i]].dot(points[order[i+2]].cross(points[order[i+1]]))/6.0
		check(volume>0.0,species+" faces point outward")
		var skin: StandardMaterial3D=part.material_override
		check(skin.albedo_texture.get_width()<=1024 and skin.normal_texture!=null,species+" has colour and normal textures of at most 1024 px")
		var rig: RefCounted=rigs.new(model,species)
		check(rig.skeleton.get_bone_count()>=(5 if species in ["Dolphin","Whale"] else 9),species+" has a jointed skeleton")
		for index in rig.legs.size():
			var home: Vector3=rig.legs[index].sole
			# A turtle's hind flippers are short and step half as far.
			var goal:=home+Vector3(0,.03,.04)*(.4 if species=="Turtle" else 1.0)
			rig.solve(index,goal)
			check(rig.legs[index].at.distance_to(goal)<.012,"%s leg %d reaches its footfall (off by %.3f m)"%[species,index,rig.legs[index].at.distance_to(goal)])
			rig.solve(index,home)
		if species=="Bird":rig.flap(1.0,1.0)
		rig.limp(1.0)
		var lowest:=INF;var highest:=-INF
		for at in skinned(model,rig.skeleton):
			check_finite(at,species)
			lowest=minf(lowest,at.y);highest=maxf(highest,at.y)
		model.free()
		# Some leave meat instead of a body (whales, dolphins, deep fish).
		if not load("res://scripts/animal_carcass.gd").LIE.has(species):continue
		var body: Node3D=load("res://scripts/animal_carcass.gd").make_visual(species);root.add_child(body)
		var inner:=body.get_child(0) as Node3D
		var skeleton: Skeleton3D=inner.find_children("*","Skeleton3D",true,false)[0]
		var low:=INF
		for at in skinned(inner,skeleton):low=minf(low,(inner.transform*at).y)
		print("%s: %d triangles, dead body lowest point %.3f m"%[species,order.size()/3,low])
		check(low>-.09 and low<.09,species+" carcass rests on the ground (lowest %.3f m)"%low)
		body.free()
	print("ANIMAL MODEL SMOKE: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)

var _bad:={}
func check_finite(at: Vector3,species: String) -> void:
	if not at.is_finite() and not _bad.has(species):
		_bad[species]=true;check(false,species+" pose is finite")
