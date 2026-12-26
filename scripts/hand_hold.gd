extends RefCounted
## How the first-person hand takes hold of each thing: which way the handle
## runs through the fist, where the palm goes, and how far the fingers close.
## The finger poses are blend shapes of models/first_person_arm_grip.scn
## (tools/bake_first_person_arm.gd); without any weight the hand grips a handle.
##
## Arm space: wrist at the origin, fingers -Z, back of the hand +Y, thumb -X.

const FIST := Vector3(.004,-.047,-.186)     # centre of the hollow of the fist
const ALONG := Vector3(-.90,-.06,-.42)      # a handle lies slantwise across the palm, thumb end forward
const BOWL := Vector3(0,-.050,-.180)        # where a thing rests in the cupped palm
const SUPPORT := ["Scrap Rifle","Arc Cannon","Harpoon Gun","Net Gun"]
## item -> shape, point in the hand's space, and for a handle its axis and the
## way the palm faces. Things not named here rest in the cupped palm.
const WRAP := {
	"Banana":["",Vector3(0,-.04,-.16),Vector3(.05,1,-.12)],
	"Green Banana":["",Vector3(0,-.04,-.16),Vector3(.05,1,-.12)],
	"Partly Ripe Banana":["",Vector3(0,-.04,-.16),Vector3(.05,1,-.12)],
	"Carrot":["",Vector3(0,-.04,-.16),Vector3(.05,1,-.12)],
	"Salvage Pistol":["trigger",Vector3(0,-.036,-.030),Vector3(0,1,-.24)],
	"Scrap Rifle":["trigger",Vector3(0,-.036,-.030),Vector3(0,1,-.30)],
	"Arc Cannon":["trigger",Vector3(0,-.036,-.030),Vector3(0,1,-.24)],
	"Harpoon Gun":["trigger",Vector3(0,-.05,-.04),Vector3(0,1,-.24)],
	"Net Gun":["trigger",Vector3(0,-.05,-.04),Vector3(0,1,-.24)],
	"Fishing Rod":["thin",Vector3(0,.02,.015),Vector3(0,.30,-1)],
	"Metal":["",Vector3(0,0,-.10),Vector3(0,.0,-1)],
	"Wood":["",Vector3(0,0,-.10),Vector3(0,.0,-1)],
	"Spear":["thin",Vector3(0,-.02,-.16),Vector3(0,0,-1)],
	"Arrow":["thin",Vector3(0,0,-.20),Vector3(0,.42,-.9)],
	"Bow":["thin",Vector3(0,-.02,-.27),Vector3(0,1,0)],
}
const ROUND := ["Tomato","Potato","Baked Potato","Onion","Stone"]

static func spec(item: String) -> Dictionary:
	if item in preload("res://scripts/survival_tool_visual.gd").ITEMS:
		return {"shape":"","at":Vector3(0,-.085,-.122),"axis":Vector3(0,cos(.18),-sin(.18))}
	if WRAP.has(item): return {"shape":WRAP[item][0],"at":WRAP[item][1],"axis":(WRAP[item][2] as Vector3).normalized()}
	return {}

## The fist round a handle. The palm turns to the survivor's left and the
## forearm falls away towards the elbow as a real one does.
static func around(at: Vector3, axis: Vector3, palm: Vector3 = Vector3.LEFT, left := false) -> Transform3D:
	var hand := _frame(ALONG,Vector3.DOWN)
	var world := _frame(axis if not left else Vector3(-axis.x,axis.y,axis.z),palm if not left else Vector3(-palm.x,palm.y,palm.z))
	var basis := world*hand.inverse()
	var made := Transform3D(basis,(at if not left else Vector3(-at.x,at.y,at.z))-basis*FIST)
	return made if not left else Transform3D(Basis.from_scale(Vector3(-1,1,1)),Vector3.ZERO)*made

const SHOULDER := Vector3(.34,-.46,.16)     # in the view's space
const ELBOW := Vector3(0,-.159,.987)        # which way the forearm leaves the wrist
## The fist may turn round its handle and the wrist may give a little: keep the
## forearm on the line to the survivor's own shoulder however the tool swings.
static func settle(hand: Node3D, at: Vector3, axis: Vector3, view: Camera3D, left := false) -> void:
	var parent := hand.get_parent() as Node3D
	var size := parent.global_basis.get_scale().x
	var frame := parent.global_basis.orthonormalized()
	var spot := parent.to_global(at)
	var line := (frame*axis).normalized()
	var turn := frame*around(Vector3.ZERO,axis,Vector3.LEFT,left).basis
	var to := (view.to_global(SHOULDER*Vector3(-1,1,1) if left else SHOULDER)-spot).normalized()
	var arm := turn*ELBOW
	var a := arm-line*arm.dot(line);var b := to-line*to.dot(line)
	if a.length()>.05 and b.length()>.05: turn = Basis(line,a.signed_angle_to(b,line))*turn
	arm = turn*ELBOW
	var bend := arm.cross(to)
	if bend.length()>.01: turn = Basis(bend.normalized(),minf(arm.angle_to(to),.38))*turn
	hand.global_transform = Transform3D(turn*size,spot-turn*FIST*size)

## Remember how a tool in an action is held; `live_tool` keeps it so.
static func fix(hand: Node3D, at: Vector3, axis: Vector3, left := false) -> void:
	hand.set_meta("fix",[at,axis,left])

static func live_tool(tool: Node3D, view: Camera3D) -> void:
	for hand in tool.get_children():
		if hand.has_meta("fix"): settle(hand,hand.get_meta("fix")[0],hand.get_meta("fix")[1],view,hand.get_meta("fix")[2])

## The palm turned up under a thing whose lowest point is `under`.
static func beneath(under: Vector3, roll := 0.0) -> Transform3D:
	var basis := Basis(Vector3.RIGHT,.34)*Basis(Vector3.BACK,PI+roll)
	return Transform3D(basis,under-basis*BOWL)

static func _frame(axis: Vector3, palm: Vector3) -> Basis:
	var x := axis.normalized()
	var y := (palm-x*palm.dot(x)).normalized()
	return Basis(x,y,x.cross(y))

static func bounds(root: Node3D) -> AABB:
	var box := AABB();var found := false
	for part: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if part.has_meta("first_person_hand") or part.mesh==null: continue
		var to := Transform3D.IDENTITY;var node: Node3D = part;var skip := false
		while node!=root:
			if node.has_meta("first_person_hand") or not node.visible: skip = true
			to = node.transform*to;node = node.get_parent()
		if skip: continue
		var one := to*part.get_aabb()
		box = box.merge(one) if found else one;found = true
	return box

## Put the thing the way a person would carry it, then the hand round it.
static func take(item: String, holder: Node3D, hand: Node3D) -> void:
	if not is_instance_valid(hand): return
	if item.is_empty(): set_shape(hand,"cup");return      # at rest the fingers hang half open
	var how := spec(item)
	var thing: Node3D = null
	for child in holder.get_children():
		if child is Node3D and child!=hand and not child.is_queued_for_deletion() and not str(child.name).begins_with("Dropped"): thing = child
	if thing==null: return
	if item in ["Banana","Green Banana","Partly Ripe Banana"]: _stand(thing,Vector3(0,0,PI*.5),how.at,.34)
	elif item=="Carrot": _stand(thing,Vector3.ZERO,how.at,.30)
	if item=="Coconut": thing.position += Vector3(0,.02,.07)
	if item=="Water": thing.position.y += .16
	if item=="Medkit":       # carried by its handle, hanging from the closed hand
		var case := bounds(holder)
		var grip := Vector3(case.get_center().x,case.end.y-.014,case.get_center().z)
		var at := Vector3(0,.035,-.20)
		thing.position += at-grip
		hand.transform = around(at,Vector3(-1,0,0),Vector3(0,-1,-.35));set_shape(hand,"")
	elif how.is_empty():
		var box := bounds(holder)
		var ball := item in ROUND
		hand.transform = beneath(Vector3(box.get_center().x,box.position.y,box.get_center().z),-.55 if ball else 0.0)
		if ball: hand.position += Vector3(box.size.x*.16,box.size.y*.10,0)
		set_shape(hand,"round" if ball else ("open" if box.size.x>.20 else "cup"))
	else:
		hand.transform = around(how.at,how.axis)
		set_shape(hand,how.shape)
		if how.shape!="trigger": fix(hand,how.at,how.axis)
	if item in SUPPORT:
		support(holder,item)

static func support(holder: Node3D, item: String) -> Node3D:
	var second := (load("res://models/first_person_arm_grip.scn") as PackedScene).instantiate() as Node3D
	second.name = "SupportHand";second.set_meta("first_person_hand",true)
	preload("res://scripts/object_materials.gd").apply_model(second,preload("res://scripts/object_materials.gd").Kind.SKIN)
	holder.add_child(second)
	var rest: Vector3 = {"Scrap Rifle":Vector3(.012,.012,-.42),"Arc Cannon":Vector3(.010,.008,-.40)}.get(item,Vector3(.01,.005,-.34) if item!="Salvage Pistol" else Vector3(-.02,-.06,-.12))
	var basis := Basis(Vector3.UP,-.50)*Basis(Vector3.RIGHT,.42)*Basis(Vector3.BACK,PI+.15)*Basis.from_scale(Vector3(-1,1,1))
	second.transform = Transform3D(basis,rest-basis*BOWL)
	set_shape(second,"cup")
	return second

## Turn a long thing upright and slide it so `part` of its length is in the fist.
static func _stand(thing: Node3D, turn: Vector3, at: Vector3, part: float) -> void:
	thing.rotation = turn;thing.position = Vector3.ZERO
	var keep := Node3D.new();thing.get_parent().add_child(keep)
	thing.reparent(keep,false)
	var box := bounds(keep)
	keep.position = at-Vector3(box.get_center().x,box.position.y+box.size.y*part,box.get_center().z)

static func skin(hand: Node3D) -> MeshInstance3D:
	return hand.get_node_or_null("Arm") as MeshInstance3D

static func set_shape(hand: Node3D, shape: String) -> void:
	hand.set_meta("hold",shape);hand.set_meta("closing",0.0)
	weigh(hand,0.0,0.0)

static func weigh(hand: Node3D, closed: float, squeeze: float) -> void:
	var arm := skin(hand)
	if arm==null or arm.mesh==null or arm.mesh.get_blend_shape_count()==0: return
	var shape := str(hand.get_meta("hold",""))
	for index in arm.mesh.get_blend_shape_count():
		var name := str(arm.mesh.get_blend_shape_name(index))
		var weight := closed*(1.0-squeeze) if name==shape else 0.0
		if name=="open": weight = maxf(weight,1.0-closed)
		if absf(arm.get_blend_shape_value(index)-weight)>.002: arm.set_blend_shape_value(index,weight)

## The hand opens to take a new thing, closes on it, and keeps a living grip:
## the fingers ease and tighten a little, and tighten more under a jolt.
static func live(holder: Node3D, delta: float, time: float, jolt: float, view: Camera3D) -> void:
	live_tool(holder,view)
	for name in ["HumanHand","SupportHand"]:
		var hand := holder.get_node_or_null(name) as Node3D
		if hand==null or not hand.has_meta("hold"): continue
		var closing := minf(1.0,float(hand.get_meta("closing"))+delta/.26);hand.set_meta("closing",closing)
		weigh(hand,smoothstep(0,1,closing),clampf(.07+.07*sin(time*1.7)+jolt*.25,0,.4))
