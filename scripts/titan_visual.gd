extends Node3D
## The body of a stone titan (tools/modelling/titan.py) and how it is posed.
## Limbs are solved from where hands and feet should be, so feet stay on the
## ground while the body leans, falls to its knees or strikes. All poses are in
## the titan's own frame: metres before scaling, facing -Z, ground at y = 0.
const FOLDER := "res://models/armoury/"
const THIGH := 1.9
const SHIN := 1.86
const SOLE := .42
const UPPER := 1.9
const FORE := 1.85
const FIST := .92
const HIP := Vector3(.62,-.15,0)
const SHOULDER := Vector3(1.72,2.35,0)
const LID_HINGE := Vector3(0,1.92,1.24)
const CORE := Vector3(0,1.28,.86)
const SEALS := [Vector3(-1.36,2.96,.55),Vector3(1.36,2.96,.55)]
const BACK := preload("res://scripts/titan_back.gd")
static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var lid: Node3D
var core: MeshInstance3D
var seals: Array[Node3D] = []
var knees: Array[Node3D] = []
var arms: Array[Array] = [[],[]]     # [upper, fore, hand]
var legs: Array[Array] = [[],[]]     # [thigh, shin, foot]
var parts: Array[MeshInstance3D] = []
var material: ShaderMaterial

static func ready_to_use() -> bool: return ResourceLoader.exists(FOLDER+"titan.glb")

static func mesh(part: String) -> Mesh:
	if _meshes.is_empty() and ready_to_use():
		var scene := (load(FOLDER+"titan.glb") as PackedScene).instantiate()
		for node in scene.find_children("*","MeshInstance3D",true,false): _meshes[str(node.name)] = (node as MeshInstance3D).mesh
		scene.free()
	return _meshes.get(part) as Mesh

static func skin(kind: Dictionary) -> ShaderMaterial:
	var key := str(kind.name)
	if _materials.has(key): return _materials[key]
	var made := ShaderMaterial.new()
	made.shader = preload("res://shaders/titan_stone.gdshader")
	for map in [["albedo_map","titan_albedo.jpg"],["orm_map","titan_orm.jpg"],["normal_map","titan_normal.png"],["glow_map","titan_glow.jpg"]]:
		if ResourceLoader.exists(FOLDER+map[1]): made.set_shader_parameter(map[0],load(FOLDER+map[1]))
	made.set_shader_parameter("grain",preload("res://textures/island/rock_nor_gl.jpg"))
	made.set_shader_parameter("stone",kind.stone);made.set_shader_parameter("cover",kind.cover)
	made.set_shader_parameter("cover_amount",kind.cover_amount);made.set_shader_parameter("fire",kind.fire)
	_materials[key] = made
	return made

func _joint(parent: Node3D, at: Vector3, label: String) -> Node3D:
	var made := Node3D.new();made.name = label;made.position = at;parent.add_child(made);return made

func _part(parent: Node3D, part: String, at: Vector3 = Vector3.ZERO, mirror: bool = false) -> MeshInstance3D:
	var made := MeshInstance3D.new();made.name = part;made.mesh = mesh(part);made.material_override = material;made.position = at
	if mirror: made.scale.x = -1.0
	parent.add_child(made);parts.append(made);return made

func build(kind: Dictionary) -> void:
	material = skin(kind)
	pelvis = _joint(self,Vector3(0,4.2,0),"Pelvis");_part(pelvis,"Pelvis")
	torso = _joint(pelvis,Vector3(0,.45,0),"Torso");_part(torso,"Torso")
	core = _part(torso,"Core",CORE)
	lid = _joint(torso,LID_HINGE,"Lid");_part(lid,"Lid")
	head = _joint(torso,Vector3(0,2.80,-.62),"Head");_part(head,"Head");_part(head,str(kind.crest))
	for index in 2:
		var way := -1.0 if index==0 else 1.0
		var seal := _joint(torso,SEALS[index],"Seal%d"%index);seal.rotation = Vector3(.42,0,-way*.20);_part(seal,"Seal");seals.append(seal)
		var upper := _joint(torso,Vector3(way*SHOULDER.x,SHOULDER.y,SHOULDER.z),"Arm%d"%index);_part(upper,"UpperArm",Vector3.ZERO,way<0)
		var fore := _joint(upper,Vector3(0,-UPPER,0),"Fore");_part(fore,"Forearm")
		var hand := _joint(fore,Vector3(0,-FORE,0),"Hand");_part(hand,"Hand",Vector3.ZERO,way<0)
		arms[index] = [upper,fore,hand]
		var thigh := _joint(pelvis,Vector3(way*HIP.x,HIP.y,HIP.z),"Leg%d"%index);_part(thigh,"Thigh",Vector3.ZERO,way<0)
		var shin := _joint(thigh,Vector3(0,-THIGH,0),"Shin");_part(shin,"Shin")
		knees.append(_part(shin,"Knee"))
		var foot := _joint(shin,Vector3(0,-SHIN,0),"Foot");_part(foot,"Foot")
		legs[index] = [thigh,shin,foot]

# ------------------------------------------------------------------- posing
## Two bones from `from` to `to`; the joint bends toward `bend`. Returns the
## two bases with -Y along each bone and -Z on the side the knee points to.
static func solve(from: Vector3, to: Vector3, a: float, b: float, bend: Vector3) -> Array[Basis]:
	var line := to-from
	var far := clampf(line.length(),absf(a-b)+.02,a+b-.005)
	var way := line.normalized() if line.length()>.001 else Vector3.DOWN
	var side := (bend-way*bend.dot(way)).normalized()
	var along := (a*a+far*far-b*b)/(2.0*far)
	var joint := from+way*along+side*sqrt(maxf(0.0,a*a-along*along))
	return [_bone(joint-from,bend),_bone(from+way*far-joint,bend)]

static func _bone(down: Vector3, front: Vector3) -> Basis:
	var y := -down.normalized()
	var z := -(front-y*front.dot(y))
	z = z.normalized() if z.length()>.01 else Vector3.BACK
	return Basis(y.cross(z),y,z)

func pose(p: Dictionary) -> void:
	pelvis.position = p.hip;pelvis.basis = Basis.from_euler(p.lean)
	torso.basis = Basis.from_euler(p.back);head.basis = Basis.from_euler(p.look)
	var trunk := pelvis.transform*torso.transform
	for index in 2:
		var way := -1.0 if index==0 else 1.0
		var hip := pelvis.transform*Vector3(way*HIP.x,HIP.y,HIP.z)
		var sole: Vector3 = p.feet[index]
		var knee_way := Vector3(way*.28,.10,-1).normalized() if not p.has("knee_way") else Vector3(p.knee_way)*Vector3(way,1,1)
		var bones := solve(hip,sole+Vector3.UP*SOLE,THIGH,SHIN,knee_way)
		(legs[index][0] as Node3D).basis = pelvis.basis.inverse()*bones[0]
		(legs[index][1] as Node3D).basis = bones[0].inverse()*bones[1]
		(legs[index][2] as Node3D).basis = bones[1].inverse()*Basis.from_euler(Vector3(float(p.get("tiptoe",0.0)),-way*.18,0))
		var shoulder := trunk*Vector3(way*SHOULDER.x,SHOULDER.y,SHOULDER.z)
		var wrist: Vector3 = p.hands[index]
		var elbow := (Vector3(way*.75,-.15,.75) if not p.has("elbow_way") else Vector3(p.elbow_way)*Vector3(way,1,1)).normalized()
		var arm := solve(shoulder,wrist,UPPER,FORE,elbow)
		# Forearm and hand keep their front (-Z) turned away from the elbow.
		arm[0] = _bone(-arm[0].y,-elbow);arm[1] = _bone(-arm[1].y,-elbow)
		(arms[index][0] as Node3D).basis = trunk.basis.inverse()*arm[0]
		(arms[index][1] as Node3D).basis = arm[0].inverse()*arm[1]

static func stand() -> Dictionary:
	return {"hip":Vector3(0,3.95,.1),"lean":Vector3(-.06,0,0),"back":Vector3(-.30,0,0),"look":Vector3(.22,0,0),
		"feet":[Vector3(-.95,0,.15),Vector3(.95,0,-.15)],"hands":[Vector3(-2.35,3.05,-1.45),Vector3(2.35,3.05,-1.45)]}

## Fallen to hands and knees: the back becomes a hill to climb.
static func kneel() -> Dictionary:
	return {"hip":Vector3(0,2.05,1.35),"lean":Vector3(-.55,0,0),"back":Vector3(-.62,0,0),"look":Vector3(.35,0,0),
		"feet":[Vector3(-.85,.35,3.10),Vector3(.85,.35,3.10)],"tiptoe":-.75,"knee_way":Vector3(.25,-.55,-1),
		"hands":[Vector3(-1.75,.90,-2.55),Vector3(1.75,.90,-2.55)],"elbow_way":Vector3(1.0,.1,.4)}

static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key in ["hip","lean","back","look"]: out[key] = (a[key] as Vector3).lerp(b[key],t)
	for key in ["feet","hands"]: out[key] = [(a[key][0] as Vector3).lerp(b[key][0],t),(a[key][1] as Vector3).lerp(b[key][1],t)]
	var knee := Vector3(.28,.10,-1);var elbow := Vector3(.75,-.15,.75)
	out.knee_way = (a.get("knee_way",knee) as Vector3).lerp(b.get("knee_way",knee),t)
	out.elbow_way = (a.get("elbow_way",elbow) as Vector3).lerp(b.get("elbow_way",elbow),t)
	out.tiptoe = lerpf(a.get("tiptoe",0.0),b.get("tiptoe",0.0),t)
	return out

## A point of the back's surface in the torso's frame.
static func back_point(at: Vector2) -> Vector3: return Vector3(at.x,at.y,BACK.height(at.x,at.y))
