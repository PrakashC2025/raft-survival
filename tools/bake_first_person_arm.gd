extends SceneTree
## Bakes the first-person right forearm and hand into res://models/first_person_arm.scn
## from the textured survivor body (models/mixamo_survivor.glb), so first person
## shows the same skin, nails and knuckles as the third-person character.
## Run: godot --headless --path . --script res://tools/bake_first_person_arm.gd
## The scene points at the survivor's own skin textures, so nothing is copied.
##   GRIP=1 ... bakes models/first_person_arm_grip.scn, the same arm with the fingers
##   closed round a handle, used for whatever the player holds in first person.
##
## Layout kept for every caller: wrist at the origin, fingers toward -Z, back of
## the hand toward +Y, thumb on -X, forearm toward +Z sloping slightly down.

const SOURCE := "res://models/mixamo_survivor.glb"
const OUT := "res://models/first_person_arm.scn"
const OUT_GRIP := "res://models/first_person_arm_grip.scn"
const GRIP_CURL := {"1":0.18,"2":1.05,"3":0.95,"4":0.70}
const GRIP_THUMB := -0.30
const ARM_BONES := ["UpperArm.R","LowerArm.R","Wrist.R"]
const CURL := {"1":0.10,"2":0.55,"3":0.55,"4":0.45}
const THUMB_CURL := -0.30
const WRIST_LIFT := 0.16
const FOREARM_KEEP := 0.355
const TARGET_HAND := 0.198

var _model: Node3D
var _frames := 0

func _initialize() -> void:
	_model = (load(SOURCE) as PackedScene).instantiate()
	root.add_child(_model)

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1:
		_pose()
		return false
	if _frames < 4: return false
	var ok := _bake()
	print("ARM BAKE ", "OK" if ok else "FAILED")
	quit(0 if ok else 1)
	return true

func _grip() -> bool:
	return OS.get_environment("GRIP") == "1"

func _rig() -> Skeleton3D:
	return _model.find_children("*","Skeleton3D",true,false)[0]

func _pose() -> void:
	var rig := _rig()
	for b in rig.get_bone_count():
		var name := rig.get_bone_name(b)
		if not name.ends_with(".R"): continue
		var rest := rig.get_bone_rest(b).basis.get_rotation_quaternion()
		for finger in ["Index","Middle","Ring","Pinky"]:
			if name.begins_with(finger):
				var joint := name.substr(finger.length(),1)
				# Finger bones run along local Y; flexion is positive local X.
				var curls: Dictionary = GRIP_CURL if _grip() else CURL
				rig.set_bone_pose_rotation(b,rest*Quaternion(Vector3.RIGHT,float(curls.get(joint,0.0))))
		if name.begins_with("Thumb") and not name.begins_with("Thumb1"):
			rig.set_bone_pose_rotation(b,rest*Quaternion(Vector3.RIGHT,GRIP_THUMB if _grip() else THUMB_CURL))
		if name == "Wrist.R":
			rig.set_bone_pose_rotation(b,rest*Quaternion(Vector3.RIGHT,WRIST_LIFT))
	rig.force_update_all_bone_transforms()

func _bone(rig: Skeleton3D, name: String) -> Vector3:
	return (rig.global_transform*rig.get_bone_global_pose(rig.find_bone(name))).origin

func _bake() -> bool:
	var rig := _rig()
	var body: MeshInstance3D = null
	for n in _model.find_children("*","MeshInstance3D",true,false):
		if n.name == "Body": body = n
	if body == null: return false
	var wrist := _bone(rig,"Wrist.R")
	var knuckle := _bone(rig,"Middle1.R")
	var index := _bone(rig,"Index1.R")
	var pinky := _bone(rig,"Pinky1.R")
	var elbow := _bone(rig,"LowerArm.R")
	var fingers := (knuckle-wrist).normalized()
	var z := -fingers
	var x := (pinky-index)
	x = (x-z*x.dot(z)).normalized()
	var y := z.cross(x).normalized()
	var to_hand := Transform3D(Basis(x,y,z),wrist).affine_inverse()
	var tip := to_hand*_bone(rig,"Middle4.R")
	var scale := TARGET_HAND/maxf(0.05,-tip.z)
	var elbow_local := to_hand*elbow
	print("hand length ",-tip.z," scale ",scale," elbow ",elbow_local)

	var source := body.mesh.surface_get_arrays(0)
	var rest_verts: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var rest_normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = source[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = source[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = source[Mesh.ARRAY_WEIGHTS]
	var per := bones.size()/rest_verts.size()
	var arm_binds := {}
	for i in body.skin.get_bind_count():
		var bind_name := body.skin.get_bind_name(i)
		if bind_name.is_empty(): bind_name = rig.get_bone_name(body.skin.get_bind_bone(i))
		if bind_name in ARM_BONES or (bind_name.ends_with(".R") and (bind_name.begins_with("Index") or bind_name.begins_with("Middle") or bind_name.begins_with("Ring") or bind_name.begins_with("Pinky") or bind_name.begins_with("Thumb"))):
			arm_binds[i] = true
	# The headless renderer registers no skin, so skin the body on the CPU.
	var bind_xf: Array[Transform3D] = []
	for i in body.skin.get_bind_count():
		var bone := body.skin.get_bind_bone(i)
		if bone < 0: bone = rig.find_bone(body.skin.get_bind_name(i))
		bind_xf.append(rig.get_bone_global_pose(bone)*body.skin.get_bind_pose(i))
	var verts := PackedVector3Array(); verts.resize(rest_verts.size())
	var normals := PackedVector3Array(); normals.resize(rest_verts.size())
	for v in rest_verts.size():
		var p := Vector3.ZERO; var n := Vector3.ZERO; var total := 0.0
		for k in per:
			var w := weights[v*per+k]
			if w <= 0.0: continue
			var xf := bind_xf[bones[v*per+k]]
			p += (xf*rest_verts[v])*w; n += (xf.basis*rest_normals[v])*w; total += w
		verts[v] = p/maxf(total,0.0001); normals[v] = n.normalized()
	var to_local := to_hand*rig.global_transform
	var keep := PackedByteArray()
	keep.resize(verts.size())
	var local := PackedVector3Array()
	local.resize(verts.size())
	var basis_local := to_local.basis.orthonormalized()
	for v in verts.size():
		var arm := 0.0
		for k in per:
			if arm_binds.has(bones[v*per+k]): arm += weights[v*per+k]
		var p := to_local*verts[v]
		local[v] = p*scale
		# Close the cut end: skin past the cut is pressed flat onto it, so the
		# arm ends in a clean round cap instead of a ragged open edge.
		if p.z*scale > FOREARM_KEEP: local[v].z = FOREARM_KEEP
		keep[v] = 1 if arm > 0.5 and p.z*scale < FOREARM_KEEP+0.10 and p.z*scale > -0.25 else 0
	var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var remap := {}
	var count := 0
	var out_index := PackedInt32Array()
	for t in range(0,indices.size(),3):
		var a := indices[t]; var b := indices[t+1]; var c := indices[t+2]
		if not (keep[a] and keep[b] and keep[c]): continue
		for v in [a,b,c]:
			if not remap.has(v):
				remap[v] = count; count += 1
				st.set_uv(uvs[v])
				st.set_normal((basis_local*normals[v]).normalized())
				st.add_vertex(local[v])
			out_index.append(remap[v])
	for i in out_index: st.add_index(i)
	st.generate_tangents()
	var mesh := st.commit()
	var material := StandardMaterial3D.new()
	material.resource_name = "Skin"
	material.albedo_texture = load("res://models/mixamo_survivor_Bodymat_albedo.png")
	material.normal_enabled = true
	material.normal_texture = load("res://models/mixamo_survivor_Bodymat_normal.png")
	material.roughness = 0.72
	mesh.surface_set_material(0,material)
	var aabb := mesh.get_aabb()
	print("verts ",count," tris ",out_index.size()/3," aabb ",aabb)
	var scene := Node3D.new(); scene.name = "HumanHand"
	var mi := MeshInstance3D.new(); mi.name = "Arm"; mi.mesh = mesh
	scene.add_child(mi); mi.owner = scene
	var packed := PackedScene.new()
	if packed.pack(scene) != OK: return false
	return ResourceSaver.save(packed,OUT_GRIP if _grip() else OUT,ResourceSaver.FLAG_COMPRESS) == OK
