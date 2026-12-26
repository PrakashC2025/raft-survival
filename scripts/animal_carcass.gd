extends "res://scripts/storage_box.gd"
## One persistent hunted body owns its meat until preparation succeeds.
var species:="Boar"
var carried:=false
var visual: Node3D
var _sea: Node3D
var _clock:=0.0
var _fall:=1.0
var _fall_from:=Vector3.ZERO
var _fall_turn:=0.0
var _rest:=Transform3D.IDENTITY
const FALL_TIME:=.7
const RIG:=preload("res://scripts/animal_rig.gd")
const FISH:=preload("res://scripts/fish_visual.gd")
## Species that leave a whole body behind.
const MODELS:={"Boar":"boar","Crocodile":"crocodile","Crab":"crab","Turtle":"turtle","Bird":"gull","Fish":"fish","Grouper":"grouper","Ray":"ray","Octopus":"octopus","Shark":"shark","Dolphin":"dolphin","Eel":"eel","Angler":"angler"}
## How each body lies: size, roll onto its side, and the offset that rests it on the ground.
const LIE:={"Boar":[1.0,PI/2,Vector3(.6,.22,0)],"Crocodile":[1.0,.1,Vector3(0,.03,0)],"Crab":[1.1,.06,Vector3(0,.012,0)],"Turtle":[.8,.05,Vector3(0,.0,0)],"Bird":[.9,.18,Vector3(0,.06,0)],"Grouper":[1.0,PI/2,Vector3(0,.17,0)],"Ray":[.6,.04,Vector3(0,.04,0)],"Octopus":[.8,.1,Vector3(0,.0,0)],"Shark":[.9,.55,Vector3(0,.46,0)],"Dolphin":[1.0,1.25,Vector3(.1,0.48,0)],"Eel":[.9,1.2,Vector3(0,.08,0)],"Angler":[.9,1.2,Vector3(0,.35,0)]}
var _rig: RefCounted

func _ready() -> void:
	loot_bag=true;capacity=30;contents.resize(capacity)
	for index in capacity:contents[index]={}
	add_to_group("storage_box");add_to_group("animal_carcass");collision_layer=2;collision_mask=0
	var collision:=CollisionShape3D.new();collision.name="CarcassCollision"
	var box:=BoxShape3D.new();box.size=Vector3(.65,.4,1.6) if species in ["Boar","Crocodile","Shark","Dolphin"] else Vector3(.5,.25,.65);collision.shape=box;collision.position.y=.2;add_child(collision)
	visual=make_visual(species);add_child(visual)
	_sea=get_tree().get_first_node_in_group("ocean") as Node3D
	var caption:=Label3D.new();caption.name="CarcassCaption";caption.text=species.to_upper()+" · CARRY / PREPARE";caption.position.y=.7;caption.font_size=26;caption.pixel_size=.003;caption.billboard=BaseMaterial3D.BILLBOARD_ENABLED;caption.visibility_range_end=8;add_child(caption)

static func make_visual(kind: String) -> Node3D:
	var root:=Node3D.new();root.name="Hunted"+kind
	if kind=="Fish":
		var fish:=FISH.create(.65);fish.rotation.x=PI/2;fish.position.y=.06;root.add_child(fish);return root
	if not LIE.has(kind):
		root.add_child(preload("res://scripts/model_fallback.gd").scene("res://models/raw_meat.glb").instantiate());return root
	var model:=RIG.create(kind);root.add_child(model)
	var lie: Array=LIE[kind]
	model.scale=Vector3.ONE*float(lie[0]);model.rotation.z=float(lie[1]);model.position=lie[2]
	RIG.new(model,kind).limp(1.0)
	return root

var _set_down:=1.0
var _from_hands:=Transform3D.IDENTITY
## From the hands to where it lies, seen all the way.
func lower_from(hands: Transform3D) -> void:
	_from_hands=hands;_set_down=0.0;visual.global_transform=hands
func leaving_hands() -> bool:return _set_down<.75
## Let go in the air or killed there: it falls, or rises to the surface.
func let_go(speed: Vector3) -> void:
	floating=false
	preload("res://scripts/falling_body.gd").drop(self,speed,func(support: Node3D,floats: bool) -> void:
		floating=floats
		while support!=null and not support.is_in_group("raft"):support=support.get_parent() as Node3D
		if support!=null:reparent(support,true),visual)
## A little blood shows the kill.
func bleed() -> void:
	await get_tree().create_timer(.8).timeout
	if is_inside_tree() and not carried:preload("res://scripts/blood_mark.gd").under(global_position,self,{"Boar":.6,"Crocodile":.7,"Shark":.9,"Dolphin":.7,"Bird":.22,"Crab":.2,"Fish":.22}.get(species,.4))

func interaction_caption() -> String:return "HUNTED "+species.to_upper()
func interact_survival(actor: Node) -> void:actor.get_node("HuntingCargo").open(self)

## Shows the death: the body starts upright where the animal stood, is knocked
## along `push`, topples and settles. Only the look; the loot is already here.
func play_fall(at: Vector3,yaw: float,push: Vector3) -> void:
	var model:=visual.get_child(0) as Node3D
	rotation.y=yaw
	if not floating and push.length_squared()>.0001:
		var goal:=global_position+push
		var ground:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(goal+Vector3.UP*1.2,goal+Vector3.DOWN*1.5,1))
		if not ground.is_empty() and absf(Vector3(ground.position).y-at.y)<.8:global_position=Vector3(ground.position)+Vector3.UP*.02
	_rig=RIG.new(model,species) if LIE.has(species) else null
	_rest=model.transform;_fall=0.0;_fall_from=to_local(at);_fall_turn=model.rotation.z
	_pose_fall()

func _pose_fall() -> void:
	var model:=visual.get_child(0) as Node3D
	var t:=clampf(_fall,0.0,1.0)
	var drop:=t*t
	model.transform=_rest
	model.rotation.z=_fall_turn*drop
	# The legs buckle and the neck drops as it goes over.
	if _rig!=null:_rig.limp(smoothstep(0.0,.9,t))
	# Slides out of the hit with a small hop, then thumps down once.
	model.position=_fall_from.lerp(_rest.origin,1.0-(1.0-t)*(1.0-t))+Vector3.UP*(sin(t*PI)*.16+(maxf(0.0,sin((t-.8)*5.0*PI))*.03 if t>.8 else 0.0))

func _process(delta: float) -> void:
	if _fall<1.0:
		_fall=minf(1.0,_fall+delta/FALL_TIME);_pose_fall()
	if _set_down<1.0 and not carried:
		_set_down=minf(1.0,_set_down+delta/.6)
		var eased:=smoothstep(0.0,1.0,_set_down)
		visual.global_transform=_from_hands.interpolate_with(global_transform,eased)
	if carried or get_node_or_null("Falling")!=null or not floating or not is_instance_valid(_sea):return
	_clock+=delta;global_position.y=float(_sea.call("get_height",global_position))+.12+sin(_clock*1.5)*.025
	visual.rotation.z=sin(_clock)*.035

func support_record() -> Dictionary:
	var parent:=get_parent()
	if parent!=null and (parent.is_in_group("player_boat") or parent.is_in_group("raft")):
		return {"support":"boat" if parent.is_in_group("player_boat") else "raft","local_p":[position.x,position.y,position.z],"yaw":rotation.y}
	return {}
