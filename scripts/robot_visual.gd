extends RefCounted
## AEON's machines, baked by tools/modelling/robots.py. They face -Z. Moving
## parts stay separate nodes so scripts can turn rotors, heads and legs; every
## machine is one shared material, so a whole scout costs a handful of draws.
const ARMOURY := preload("res://scripts/armoury.gd")

static func create(kind: String) -> Node3D:
	match kind:
		"Skimmer": return skimmer()
		"Stalker": return stalker()
		"Warden": return warden()
	return Node3D.new()

static func _part(parent: Node3D, asset: String, part: String, at: Vector3, label: String) -> MeshInstance3D:
	var made := ARMOURY.node(parent,asset,part,at,label)
	made.material_override = ARMOURY.machine_material(asset)
	return made

static func _root(label: String) -> Node3D:
	var root := Node3D.new()
	root.name = label
	return root

static func _joint(parent: Node3D, at: Vector3, label: String) -> Node3D:
	var made := _root(label)
	made.position = at
	parent.add_child(made)
	return made

## The story's talking machine: a leaning pillar half buried in the beach.
static func terminal() -> Node3D:
	var root := _root("TerminalModel")
	_part(root,"terminal","Terminal",Vector3.ZERO,"Terminal")
	return root

## Flying scout, about 1.7 m across.
static func skimmer() -> Node3D:
	var root := _root("SkimmerModel")
	_part(root,"skimmer","Hull",Vector3.ZERO,"Hull")
	for side in [-1.0,1.0]:
		var rotor := _part(root,"skimmer","Rotor",Vector3(side*.56,.02,.02),"RotorL" if side<0 else "RotorR")
		rotor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root

## Four-legged beach hunter, about 1.7 m tall.
static func stalker() -> Node3D:
	var root := _root("StalkerModel")
	var body := _joint(root,Vector3(0,1.02,0),"Body")
	_part(body,"stalker","Hull",Vector3.ZERO,"Hull")
	_part(body,"stalker","Turret",Vector3(0,.25,-.05),"Turret")
	for index in 4:
		var side := -1.0 if index%2==0 else 1.0
		var fore := -1.0 if index<2 else 1.0
		var hip := _joint(body,Vector3(side*.34,-.02,fore*.36),"Leg%d"%index)
		hip.rotation.y = side*(-PI*.5)+side*fore*(.55)
		_part(hip,"stalker","Thigh",Vector3.ZERO,"Thigh")
		_part(hip,"stalker","Knee",Vector3(0,.26,-.52),"Knee")
	return root

## AEON's guardian, about 3.6 m tall, with a glowing core in its chest.
static func warden() -> Node3D:
	var root := _root("WardenModel")
	var hips := _joint(root,Vector3(0,1.72,0),"Hips")
	_part(hips,"warden","Pelvis",Vector3.ZERO,"Pelvis")
	var torso := _part(hips,"warden","Torso",Vector3(0,.22,0),"Torso")
	_part(torso,"warden","Head",Vector3(0,1.17,-.10),"Head")
	for side in [-1.0,1.0]:
		var tag := "L" if side<0 else "R"
		var arm := _part(torso,"warden","Arm",Vector3(side*.74,.92,0),"Arm"+tag)
		arm.scale.x = side
		_part(arm,"warden","Cannon" if side>0 else "Claw",Vector3(.10,-.62,0),"Fore"+tag)
		var thigh := _part(hips,"warden","Thigh",Vector3(side*.33,-.08,0),"Thigh"+tag)
		_part(thigh,"warden","Shin",Vector3(0,-.76,0),"Shin"+tag)
	return root
