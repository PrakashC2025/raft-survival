extends RefCounted
## Skinned animals from models/animals/ (built by tools/modelling/animals.py):
## loading, leg IK with feet planted on the ground, and the poses of each kind.
## Every bone rests without rotation, so all turns below are in model axes:
## -Z forward, +X right; a positive X turn lifts a head, pitches a jaw shut.

const DIR:="res://models/animals/"
const FILES:={"Boar":"boar","Crocodile":"crocodile","Crab":"crab","Turtle":"turtle","Bird":"gull","Shark":"shark","Grouper":"grouper","Ray":"ray","Octopus":"octopus","Dolphin":"dolphin","Whale":"whale","Eel":"eel","Angler":"angler"}
const LEGS:={"Boar":4,"Crocodile":4,"Turtle":4,"Crab":8}
## Footfall as fractions of a cycle, legs front-left, front-right, hind-left,
## hind-right. A walk lifts one foot at a time; a boar gallops and a crocodile
## trots when they hurry. Duty is the share of the cycle a foot stays down.
const WALK:=[.75,.25,0.0,.5]
const RUN:={"Boar":[.55,.67,0.0,.12],"Crocodile":[.5,0.0,0.0,.5],"Turtle":[.5,0.0,0.0,.5]}
const DUTY:={"Boar":Vector2(.65,.42),"Crocodile":Vector2(.72,.55),"Turtle":Vector2(.7,.6),"Crab":Vector2(.55,.5)}

static var _scenes: Dictionary={}
static var _materials: Dictionary={}

var model: Node3D
var skeleton: Skeleton3D
var species:=""
var legs: Array[Dictionary]=[]
var _bones: Dictionary={}
var _rest: Array[Vector3]=[]

static func material(kind: String) -> StandardMaterial3D:
	if _materials.has(kind):return _materials[kind]
	var name: String=FILES[kind]
	var skin:=StandardMaterial3D.new()
	var colour:=load(DIR+name+"_albedo.png") as Texture2D
	skin.albedo_texture=colour
	# Roughness rides in the alpha of the colour texture.
	skin.roughness=1.0;skin.roughness_texture=colour;skin.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	skin.normal_enabled=true;skin.normal_texture=load(DIR+name+"_normal.png") as Texture2D
	skin.metallic_specular=.35
	skin.rim_enabled=true;skin.rim=.30;skin.rim_tint=.35
	_materials[kind]=skin
	return skin

## A model in its rest pose: one skeleton, one mesh, one shared material.
static func create(kind: String) -> Node3D:
	if not _scenes.has(kind):_scenes[kind]=load(DIR+str(FILES[kind])+".glb")
	var root:=(_scenes[kind] as PackedScene).instantiate() as Node3D
	root.name=kind+"Body"
	for part in root.find_children("*","MeshInstance3D",true,false):(part as MeshInstance3D).material_override=material(kind)
	return root

func _init(of: Node3D,kind: String) -> void:
	model=of;species=kind
	skeleton=model.find_children("*","Skeleton3D",true,false)[0]
	for index in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(index)]=index
		_rest.append(skeleton.get_bone_global_rest(index).origin)
	for index in int(LEGS.get(kind,0)):
		var names:=["a","b","c","d","tip"].map(func(part):return "leg%d_%s"%[index,part])
		var chain: Array[int]=[]
		for name in names:
			if _bones.has(name):chain.append(_bones[name])
		var sole: Vector3=_rest[chain[-1]]
		legs.append({"chain":chain,"sole":sole,"at":sole,"plant":Vector3.ZERO,"down":false,"from":sole,"settle":1.0,
			"front":index<2 if kind!="Crab" else index%4<2,"side":-1.0 if sole.x<0.0 else 1.0,"offset":_offset(index,0.0),"ground":0.0})

func _offset(index: int,pace: float) -> float:
	if species=="Crab":return .5 if (index%4+index/4)%2==1 else 0.0
	var walk: float=WALK[index];var run: float=RUN.get(species,WALK)[index]
	return lerpf(walk,run,pace)

func has_bone(name: String) -> bool:return _bones.has(name)

func turn(name: String,pitch: float,yaw: float=0.0,roll: float=0.0) -> void:
	var index: int=_bones.get(name,-1)
	if index>=0:skeleton.set_bone_pose_rotation(index,Quaternion.from_euler(Vector3(pitch,yaw,roll)))

func shift(name: String,by: Vector3) -> void:
	var index: int=_bones.get(name,-1)
	if index<0:return
	var parent:=skeleton.get_bone_parent(index)
	var local:=_rest[index]-(_rest[parent] if parent>=0 else Vector3.ZERO)
	skeleton.set_bone_pose_position(index,local+by)

func swell(name: String,by: Vector3) -> void:
	var index: int=_bones.get(name,-1)
	if index>=0:skeleton.set_bone_pose_scale(index,by)

## Where a bone's joint is now, in model space.
func joint(name: String) -> Vector3:return skeleton.get_bone_global_pose(_bones[name]).origin

## ---- legs ----

static func _frame(along: Vector3,normal: Vector3) -> Basis:
	var x:=along.normalized()
	var z:=(normal-x*normal.dot(x)).normalized()
	return Basis(x,z.cross(x),z)

## Bends hip and knee so that the third joint lands on `target`, keeping the
## knee on the side it rests on. Returns the lower bone's model-space turn.
func _reach(a: int,b: int,c: int,target: Vector3) -> Basis:
	var parent:=skeleton.get_bone_parent(a)
	var above:=skeleton.get_bone_global_pose(parent)
	var root:=above*skeleton.get_bone_pose_position(a)
	var upper:=_rest[b]-_rest[a];var lower:=_rest[c]-_rest[b]
	var l1:=upper.length();var l2:=lower.length()
	var rest_line:=_rest[c]-_rest[a]
	var bend:=upper-rest_line*(upper.dot(rest_line)/rest_line.length_squared())
	var to:=target-root
	var far:=clampf(to.length(),absf(l1-l2)+.002,l1+l2-.002)
	var line:=to.normalized() if to.length_squared()>.000001 else Vector3.DOWN
	var out:=(bend-line*bend.dot(line)).normalized()
	var cosine:=clampf((l1*l1+far*far-l2*l2)/(2.0*l1*far),-1.0,1.0)
	var knee:=root+(line*cosine+out*sqrt(1.0-cosine*cosine))*l1
	var end:=root+line*far
	var rest_normal:=rest_line.cross(bend)
	var normal:=line.cross(out)
	var first:=_frame(knee-root,normal)*_frame(upper,rest_normal).transposed()
	var second:=_frame(end-knee,normal)*_frame(lower,rest_normal).transposed()
	skeleton.set_bone_pose_rotation(a,(above.basis.orthonormalized().transposed()*first).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(b,(first.transposed()*second).get_rotation_quaternion())
	return second

## Puts one sole at `sole` (model space). `curl` folds the lower leg and foot
## back, as they do while a leg swings forward.
func solve(index: int,sole: Vector3,curl: float=0.0) -> void:
	var chain: Array=legs[index].chain
	if chain.size()==5:
		var cannon:=Basis(Vector3.RIGHT,-curl);var hoof:=Basis(Vector3.RIGHT,-curl*1.6)
		var fetlock:=sole-hoof*(_rest[chain[4]]-_rest[chain[3]])
		var hock:=fetlock-cannon*(_rest[chain[3]]-_rest[chain[2]])
		var second:=_reach(chain[0],chain[1],chain[2],hock)
		skeleton.set_bone_pose_rotation(chain[2],(second.transposed()*cannon).get_rotation_quaternion())
		skeleton.set_bone_pose_rotation(chain[3],(cannon.transposed()*hoof).get_rotation_quaternion())
	elif chain.size()==4:
		var foot:=Basis(Vector3.RIGHT,-curl)
		var second:=_reach(chain[0],chain[1],chain[2],sole-foot*(_rest[chain[3]]-_rest[chain[2]]))
		skeleton.set_bone_pose_rotation(chain[2],(second.transposed()*foot).get_rotation_quaternion())
	elif chain.size()==3:_reach(chain[0],chain[1],chain[2],sole)      # a turtle's flipper
	legs[index].at=skeleton.get_bone_global_pose(chain[-1]).origin

## One frame of walking. A foot that is down stays where it touched the world, so
## it cannot slide however the body moves or turns; a lifted foot arcs forward to
## meet the ground half a step ahead. `phase` advances one per `stride` metres.
## `floor_at` maps a world point to the ground height under it (or is empty).
func walk(phase: float,stride: float,pace: float,moving: float,travel: Vector3,lift: float,delta: float,floor_at: Callable=Callable()) -> void:
	var to_world:=model.global_transform
	var to_model:=to_world.affine_inverse()
	var duty:=lerpf(DUTY[species].x,DUTY[species].y,pace)
	var stepping:=0
	for leg in legs:
		if leg.settle<1.0:stepping+=1
	for index in legs.size():
		var leg: Dictionary=legs[index]
		leg.offset=_offset(index,pace)
		var cycle:=fposmod(phase+float(leg.offset),1.0)
		var home: Vector3=leg.sole
		var sole:=home
		var curl:=0.0
		if moving>.5 and cycle>=duty:
			if leg.down:leg.down=false;leg.from=to_model*(leg.plant as Vector3)
			leg.settle=1.0
			var t:=(cycle-duty)/(1.0-duty)
			var land:=home+travel*stride*duty*.5
			sole=(leg.from as Vector3).lerp(land,smoothstep(0.0,1.0,t))
			sole.y=lerpf((leg.from as Vector3).y,land.y,t)+sin(t*PI)*lift*lerpf(1.0,1.8,pace)
			curl=sin(t*PI)*lerpf(.7,1.4,pace)
		else:
			if not leg.down:
				# Touching down: remember the spot on the ground.
				var target:=home+travel*stride*(duty*.5-cycle)*(1.0 if moving>.5 else 0.0)
				var world:=to_world*target
				if floor_at.is_valid():world.y=floor_at.call(world)
				leg.plant=world;leg.down=true
			sole=to_model*(leg.plant as Vector3)
			var stray:=Vector2(sole.x-home.x,sole.z-home.z).length()
			var limit:=stride*.75+.05
			if moving<=.5:
				# Standing: shuffle stray feet back under the body, two at a time.
				if leg.settle>=1.0 and stray>.05 and stepping<2:leg.settle=0.0;leg.from=sole;stepping+=1
				if leg.settle<1.0:
					leg.settle=minf(1.0,leg.settle+delta*5.0)
					sole=(leg.from as Vector3).lerp(home,smoothstep(0.0,1.0,leg.settle))
					sole.y+=sin(leg.settle*PI)*lift*.7;curl=sin(leg.settle*PI)*.4
					if leg.settle>=1.0:
						var world:=to_world*home
						if floor_at.is_valid():world.y=floor_at.call(world)
						leg.plant=world
			elif stray>limit:
				sole=home+(sole-home)*Vector3(limit/stray,1,limit/stray);leg.plant=to_world*sole
		solve(index,sole,curl)

## Lets go of the ground, for swimming, falling and teleports.
func release() -> void:
	for leg in legs:leg.down=false;leg.settle=1.0

## ---- whole-body waves ----

## A swimming spine: the wave grows toward the tail. `bend` curves into a turn.
func spine_wave(names: Array,sizes: Array,phase: float,strength: float,bend: float=0.0,lag: float=.75) -> void:
	for index in names.size():
		turn(names[index],0.0,sin(phase-index*lag)*sizes[index]*strength+bend)

## ---- death ----

## The slack pose of a dead animal; `t` eases from alive (0) to limp (1).
func limp(t: float) -> void:
	match species:
		"Boar":
			turn("neck",-.25*t,.1*t);turn("head",-.1*t);turn("jaw",-.28*t)
			turn("tail1",.4*t,.3*t)
			for index in 4:
				var front:=index<2
				turn("leg%d_a"%index,(.35 if front else -.3)*t*(1.0 if index%2==0 else .5),0,(.18 if index%2==0 else -.05)*t)
				turn("leg%d_b"%index,(-.3 if front else .25)*t);turn("leg%d_c"%index,(-.35 if front else -.2)*t)
		"Crocodile":
			turn("neck",-.06*t,.12*t);turn("head",-.04*t,.12*t);turn("jaw",-.22*t)
			turn("tail1",0,.18*t);turn("tail2",0,.28*t);turn("tail3",0,.25*t);turn("tail4",0,.15*t)
			for index in 4:
				var side:=-1.0 if index%2==0 else 1.0
				turn("leg%d_a"%index,0,side*(.5 if index<2 else -.6)*t,side*.14*t)
		"Crab":
			shift("hips",Vector3(0,-.055*t,0))
			for index in 8:
				var side:=-1.0 if index<4 else 1.0
				turn("leg%d_a"%index,0,0,side*-.12*t);turn("leg%d_b"%index,0,0,side*.45*t)
			turn("claw_l_a",0,-.4*t);turn("claw_r_a",0,.4*t)
		"Turtle":
			shift("hips",Vector3(0,-.02*t,0));turn("neck",-.2*t);turn("jaw",-.15*t)
			for index in 4:turn("leg%d_a"%index,0,0,(-.05 if index%2==0 else .05)*t)
		"Bird":
			turn("neck",-.5*t,.4*t);turn("head",-.3*t)
			for side in [["l",-1.0],["r",1.0]]:
				var letter: String=side[0];var s: float=side[1]
				turn("wing_%s1"%letter,0,-s*.5*t,s*.12*t);turn("wing_%s2"%letter,0,-s*.9*t);turn("wing_%s3"%letter,0,s*.5*t)
		"Shark":
			spine_wave(["spine1","spine2","spine3","fluke"],[.05,.09,.12,.15],1.6,t);turn("jaw",-.35*t)
		"Grouper":
			spine_wave(["spine1","spine2","fluke"],[.06,.1,.14],1.6,t);turn("jaw",-.4*t)
		"Ray":
			for side in [["l",-1.0],["r",1.0]]:
				turn("wing_%s2"%side[0],0,0,-float(side[1])*.06*t);turn("wing_%s3"%side[0],0,0,-float(side[1])*.1*t)
		"Octopus":
			shift("hips",Vector3(0,-.025*t,0));turn("mantle",-.55*t,0,.25*t);swell("mantle",Vector3(1.0,1.0-.25*t,1.0))
			for index in 8:
				turn("arm%d_b"%index,0,sin(index*2.3)*.5*t);turn("arm%d_c"%index,0,cos(index*1.7)*.7*t)

## Gull wings. `beat` is the stroke phase, `power` 0 gliding to 1 flapping.
func flap(beat: float,power: float) -> void:
	var stroke:=sin(beat)
	var rising:=maxf(0.0,cos(beat))*power
	for side in [["l",-1.0],["r",1.0]]:
		var letter: String=side[0];var s: float=side[1]
		turn("wing_%s1"%letter,0,-s*.12*rising,s*lerpf(.12,stroke*.55,power))
		turn("wing_%s2"%letter,0,-s*(.08+.35*rising),s*lerpf(-.06,sin(beat-.8)*.4,power))
		turn("wing_%s3"%letter,0,-s*(.05+.3*rising),s*lerpf(-.05,sin(beat-1.5)*.35,power))
	shift("hips",Vector3(0,-stroke*.012*power,0))
	turn("tail",stroke*.08*power)
	turn("head",-.03*stroke*power)
