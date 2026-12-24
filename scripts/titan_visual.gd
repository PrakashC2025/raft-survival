extends Node3D
## The body of a boss machine (tools/modelling/colossus.py) and how it is posed.
## Limbs are solved from where hands and feet should be, so feet stay on the
## ground while the body leans, falls to its knees or strikes. Poses are written
## once, for a machine of ordinary build facing -Z with the ground at y = 0, and
## carried over to each machine's own proportions (titan_frames.gd): its own
## standing and fallen pose plus the movement away from them.
const FOLDER := "res://models/armoury/"
const FRAMES := preload("res://scripts/titan_frames.gd").FRAMES
const BACK := preload("res://scripts/titan_back.gd")
const LID_HINGE := Vector3(0,1.92,1.24)
const CORE := Vector3(0,1.28,.86)
const SEALS := [Vector3(-1.36,2.96,.55),Vector3(1.36,2.96,.55)]
const TOOLS := {"Jaw":Vector3(.12,-.35,0),"Saw":Vector3(0,-1.05,0),"Blade":Vector3.ZERO}
static var _meshes: Dictionary = {}       # one machine at a time: phones have 4 GB
static var _materials: Dictionary = {}
var kind := "Reefback"
var frame: Dictionary
var back: RefCounted
var tall := 7.0                # head height standing, before scaling
var reach := 3.9               # how far ahead both fists land, before scaling
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var lid: Node3D
var core: MeshInstance3D
var seals: Array[Node3D] = []
var knees: Array[Node3D] = []
var arms: Array[Array] = [[],[]]     # [upper, fore, hand]
var legs: Array[Array] = [[],[]]     # [thigh, shin, foot]
var extra: Array[Array] = []         # a crab has more
var tools: Dictionary = {}           # jaw, saw, blade
var parts: Array[MeshInstance3D] = []
var material: ShaderMaterial
var point_at: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]   # what an arm aims at, own frame
var pointing: Array[float] = [0.0,0.0]                       # how far it follows that aim
var spin := 0.0                # drill and saw, turns a second
var jaw := .25                 # 0 shut
var _reach := 3.75
var _limb := 1.0
var _arm := 1.0
var _flex := 1.0
var _top := 6.75

static func path(which: String) -> String: return FOLDER+"boss_"+which.to_lower()
static func ready_to_use(which: String) -> bool: return ResourceLoader.exists(path(which)+".glb")

static func mesh(which: String, part: String) -> Mesh:
	if not _meshes.has(which) and ready_to_use(which):
		_meshes.clear();_materials.clear()
		var found := {}
		var scene := (load(path(which)+".glb") as PackedScene).instantiate()
		for node in scene.find_children("*","MeshInstance3D",true,false): found[str(node.name)] = (node as MeshInstance3D).mesh
		scene.free();_meshes[which] = found
	return (_meshes.get(which,{}) as Dictionary).get(part) as Mesh

static func skin(which: String, spec: Dictionary) -> ShaderMaterial:
	if _materials.has(which): return _materials[which]
	var made := ShaderMaterial.new()
	made.shader = preload("res://shaders/titan_machine.gdshader")
	for map in [["albedo_map","_albedo.jpg"],["orm_map","_orm.jpg"],["normal_map","_normal.png"],["glow_map","_glow.jpg"]]:
		if ResourceLoader.exists(path(which)+map[1]): made.set_shader_parameter(map[0],load(path(which)+map[1]))
	made.set_shader_parameter("grain",preload("res://textures/salvage/steel_arm.jpg"))
	made.set_shader_parameter("cover",spec.cover);made.set_shader_parameter("cover_amount",spec.cover_amount);made.set_shader_parameter("fire",spec.fire)
	_materials[which] = made
	return made

func _joint(parent: Node3D, at: Vector3, label: String) -> Node3D:
	var made := Node3D.new();made.name = label;made.position = at;parent.add_child(made);return made

func _part(parent: Node3D, part: String, at: Vector3 = Vector3.ZERO, mirror: bool = false) -> MeshInstance3D:
	var made := MeshInstance3D.new();made.name = part;made.mesh = mesh(kind,part);made.material_override = material;made.position = at
	if mirror: made.scale.x = -1.0
	parent.add_child(made);parts.append(made);return made

func _leg(way: float, at: Vector3, thigh_long: float, shin_long: float, plated: bool) -> Array:
	var thigh := _joint(pelvis,at,"Leg");_part(thigh,"Thigh",Vector3.ZERO,way<0)
	var shin := _joint(thigh,Vector3(0,-thigh_long,0),"Shin");_part(shin,"Shin",Vector3.ZERO,way<0)
	if plated: knees.append(_part(shin,"Knee"))
	var foot := _joint(shin,Vector3(0,-shin_long,0),"Foot");_part(foot,"Foot",Vector3.ZERO,way<0)
	return [thigh,shin,foot]

func build(which: String, spec: Dictionary) -> void:
	kind = which;frame = FRAMES[kind];back = BACK.new(kind)
	mesh(kind,"Torso");material = skin(kind,spec)
	pelvis = _joint(self,Vector3(0,4.2,0),"Pelvis");_part(pelvis,"Pelvis")
	torso = _joint(pelvis,Vector3(0,frame.waist,0),"Torso");_part(torso,"Torso")
	core = _part(torso,"Core",CORE)
	lid = _joint(torso,LID_HINGE,"Lid");_part(lid,"Lid")
	head = _joint(torso,frame.head,"Head");_part(head,"Head")
	for index in 2:
		var way := -1.0 if index==0 else 1.0;var mirror := Vector3(way,1,1)
		var seal := _joint(torso,SEALS[index],"Seal%d"%index);seal.rotation = Vector3(.42,0,-way*.20);_part(seal,"Seal");seals.append(seal)
		var side := "L" if way<0.0 else "R"
		var upper := _joint(torso,(frame.shoulder as Vector3)*mirror,"Arm%d"%index);_part(upper,"UpperArm",Vector3.ZERO,way<0)
		var fore := _joint(upper,Vector3(0,-float(frame.upper),0),"Fore");_part(fore,"Fore"+side if mesh(kind,"Fore"+side)!=null else "ForeR",Vector3.ZERO,way<0)
		var hand := _joint(fore,Vector3(0,-float(frame.fore),0),"Hand");_part(hand,"Hand"+side if mesh(kind,"Hand"+side)!=null else "HandR",Vector3.ZERO,way<0)
		arms[index] = [upper,fore,hand]
		if index==1:
			for tool in TOOLS:
				if mesh(kind,tool)!=null: tools[tool] = _part(hand,tool,TOOLS[tool])
			if tools.has("Blade"): (tools["Blade"] as MeshInstance3D).set_instance_shader_parameter("blade",1.0)
		legs[index] = _leg(way,(frame.hip as Vector3)*mirror,frame.thigh,frame.shin,true)
	for more in frame.extra: extra.append(_leg(signf(more.hip.x),more.hip,more.thigh,more.shin,false))
	_reach = float(frame.upper)+float(frame.fore);_arm = _reach/3.75
	_limb = (float(frame.thigh)+float(frame.shin)+float(frame.sole))/4.18
	_flex = clampf(1.0-(absf(float(frame.stand.back.x))-.62)*1.0,.30,1.0)      # a body that lies flat bends less
	# Measured once: how high its head is and where a blow of both fists lands.
	pose(blow());reach = -(_seen(arms[0][2]).z+_seen(arms[1][2]).z)*.5+.5
	var still := stand();pose(still);tall = _seen(head).y+1.0
	_top = maxf(_seen(arms[1][0]).y,2.6);pose(still)

func _seen(node: Node3D) -> Vector3:
	var at := node.transform;var up := node.get_parent()
	while up!=self: at = (up as Node3D).transform*at;up = up.get_parent()
	return at.origin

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

## A pose written for the ordinary build, carried over to this machine.
func _own(p: Dictionary) -> Dictionary:
	var down := float(p.get("down",0.0));var a: Dictionary = frame.stand;var b: Dictionary = frame.kneel
	var from := stand();var to := kneel();var out := {"tiptoe":float(p.get("tiptoe",0.0))-lerpf(0.0,to.tiptoe,down)+lerpf(a.tiptoe,b.tiptoe,down)}
	out.hip = (a.hip as Vector3).lerp(b.hip,down)+((p.hip as Vector3)-(from.hip as Vector3).lerp(to.hip,down))*_limb
	for key in ["lean","back","look"]:
		out[key] = (a[key] as Vector3).lerp(b[key],down)+((p[key] as Vector3)-(from[key] as Vector3).lerp(to[key],down))*(_flex if key=="back" else 1.0)
	out.feet = [];out.hands = [];out.step = []
	for index in 2:
		var moved: Vector3 = ((p.feet[index] as Vector3)-(from.feet[index] as Vector3).lerp(to.feet[index],down))*_limb
		out.step.append(moved);out.feet.append((a.feet[index] as Vector3).lerp(b.feet[index],down)+moved)
		var hand: Vector3 = p.hands[index];var rest: Vector3 = (a.hands[index] as Vector3).lerp(b.hands[index],down)
		var made := rest+(hand-(from.hands[index] as Vector3).lerp(to.hands[index],down))*_arm
		# Low hands reach the ground and high hands clear the head on every build.
		var fist := float(frame.fist[index]);var stood: float = a.hands[index].y
		var high := lerpf(fist,stood,(hand.y-.92)/2.13) if hand.y<3.05 else stood+(hand.y-3.05)/3.70*maxf(1.2,_top-stood)
		made.y = maxf(fist*.55,lerpf(high,(b.hands[index] as Vector3).y+(hand.y-.90)*_arm,down))
		out.hands.append(made)
	out.knee = (a.knee as Vector3).lerp(b.knee,down);out.elbow = (a.elbow as Vector3).lerp(b.elbow,down);out.down = down
	return out

func pose(wanted: Dictionary) -> void:
	var p := _own(wanted)
	pelvis.position = p.hip;pelvis.basis = Basis.from_euler(p.lean)
	torso.basis = Basis.from_euler(p.back);head.basis = Basis.from_euler(p.look)
	var trunk := pelvis.transform*torso.transform
	for index in 2:
		var way := -1.0 if index==0 else 1.0;var mirror := Vector3(way,1,1)
		_plant(legs[index],pelvis.transform*((frame.hip as Vector3)*mirror),p.feet[index],frame.thigh,frame.shin,frame.sole,(p.knee as Vector3)*mirror,p.tiptoe,way)
		var shoulder := trunk*((frame.shoulder as Vector3)*mirror)
		var wrist: Vector3 = p.hands[index]
		if pointing[index]>.001: wrist = wrist.lerp(shoulder+(point_at[index]-shoulder).normalized()*_reach*.97,pointing[index])
		var elbow := ((p.elbow as Vector3)*mirror).normalized()
		var arm := solve(shoulder,wrist,frame.upper,frame.fore,elbow)
		# Forearm and hand keep their front (-Z) turned away from the elbow.
		arm[0] = _bone(-arm[0].y,-elbow);arm[1] = _bone(-arm[1].y,-elbow)
		(arms[index][0] as Node3D).basis = trunk.basis.inverse()*arm[0]
		(arms[index][1] as Node3D).basis = arm[0].inverse()*arm[1]
	for index in extra.size():
		var more: Dictionary = frame.extra[index];var row := index/2+1;var side := index%2
		# Legs of the same three step together: front left, middle right, rear left.
		var at: Vector3 = (more.foot as Vector3).lerp(more.down,p.down)+p.step[(side+row)%2]
		_plant(extra[index],pelvis.transform*(more.hip as Vector3),at,more.thigh,more.shin,more.sole,more.bend,0.0,signf(more.hip.x))

func _plant(leg: Array, hip: Vector3, sole: Vector3, thigh: float, shin: float, ankle: float, bend: Vector3, tiptoe: float, way: float) -> void:
	var bones := solve(hip,sole+Vector3.UP*ankle,thigh,shin,bend.normalized())
	(leg[0] as Node3D).basis = pelvis.basis.inverse()*bones[0]
	(leg[1] as Node3D).basis = bones[0].inverse()*bones[1]
	(leg[2] as Node3D).basis = bones[1].inverse()*Basis.from_euler(Vector3(tiptoe,-way*.18,0))

## Moving tools: the drill and the saw turn, the claw opens and shuts.
func run_tools(delta: float) -> void:
	if tools.has("Saw"): (tools.Saw as Node3D).rotate_x(-spin*TAU*delta)
	elif kind=="Cindermaw": (arms[1][2] as Node3D).get_child(0).rotate_y(spin*TAU*delta)
	if tools.has("Jaw"): (tools.Jaw as Node3D).rotation.z = lerp_angle((tools.Jaw as Node3D).rotation.z,jaw,1.0-exp(-12.0*delta))

## Where a weapon's shot leaves it, in the world.
func muzzle(which: String) -> Vector3:
	match which:
		"left": return (arms[0][2] as Node3D).to_global(Vector3(0,-1.45,0))
		"right": return (arms[1][2] as Node3D).to_global(Vector3(0,-1.75,0))
		"cannon_left","cannon_right": return torso.to_global(Vector3(-1.98 if which=="cannon_left" else 1.98,4.05,-1.0))
		"rack_left","rack_right": return torso.to_global(Vector3(-2.02 if which=="rack_left" else 2.02,3.85,-1.0))
	return head.global_position

static func stand() -> Dictionary:
	return {"hip":Vector3(0,3.95,.1),"lean":Vector3(-.06,0,0),"back":Vector3(-.30,0,0),"look":Vector3(.22,0,0),"tiptoe":0.0,"down":0.0,
		"feet":[Vector3(-.95,0,.15),Vector3(.95,0,-.15)],"hands":[Vector3(-2.35,3.05,-1.45),Vector3(2.35,3.05,-1.45)]}

## Fallen to hands and knees: the back becomes a hill to climb.
static func kneel() -> Dictionary:
	return {"hip":Vector3(0,2.05,1.35),"lean":Vector3(-.55,0,0),"back":Vector3(-.62,0,0),"look":Vector3(.35,0,0),"tiptoe":-.75,"down":1.0,
		"feet":[Vector3(-.85,.35,3.10),Vector3(.85,.35,3.10)],"hands":[Vector3(-1.75,.90,-2.55),Vector3(1.75,.90,-2.55)]}

## Both fists on the ground in front of it.
static func blow() -> Dictionary:
	var out := stand();out.hands = [Vector3(-.75,.85,-3.8),Vector3(.75,.85,-3.8)];out.back = Vector3(-.75,0,0);out.hip = Vector3(0,3.1,.2);out.look = Vector3(.5,0,0);return out

static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key in ["hip","lean","back","look"]: out[key] = (a[key] as Vector3).lerp(b[key],t)
	for key in ["feet","hands"]: out[key] = [(a[key][0] as Vector3).lerp(b[key][0],t),(a[key][1] as Vector3).lerp(b[key][1],t)]
	for key in ["tiptoe","down"]: out[key] = lerpf(a.get(key,0.0),b.get(key,0.0),t)
	return out
