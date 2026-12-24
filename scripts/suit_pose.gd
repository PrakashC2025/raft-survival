extends RefCounted
## Body poses the walking clips do not have: flying in the suit, firing from an
## open palm and the dodge roll. held_arm_pose.gd runs these on the final
## skeleton, so they work over any clip.
static func _turn(rig: Skeleton3D, bone: int, by: Basis) -> void:
	var world := rig.global_transform*rig.get_bone_global_pose(bone)
	world.basis = by*world.basis
	rig.set_bone_global_pose(bone,rig.global_transform.affine_inverse()*world)

## Turns a wrist so the fingers lie along `fingers` and the palm faces `palm`.
static func _hand(rig: Skeleton3D, bone: int, fingers: Vector3, palm: Vector3, weight: float) -> void:
	if bone<0: return
	var world := rig.global_transform*rig.get_bone_global_pose(bone)
	var size := world.basis.get_scale()
	var now := world.basis.orthonormalized()
	var y := fingers.normalized()
	var z := (palm-y*palm.dot(y)).normalized()
	if z.length_squared()<.5: return
	var want := Basis(y.cross(z),y,z)
	world.basis = Basis(now.get_rotation_quaternion().slerp(want.get_rotation_quaternion(),weight)).scaled_local(size)
	rig.set_bone_global_pose(bone,rig.global_transform.affine_inverse()*world)

## Whole-body part, before the arms are placed.
static func body(pose: SkeletonModifier3D, rig: Skeleton3D, player: CharacterBody3D) -> void:
	var dodge := player.get_node_or_null("Dodge")
	var suit := player.get_node_or_null("ExoSuit")
	if dodge!=null and dodge.rolling(): _roll(pose,rig,player,dodge)
	elif suit!=null and suit.lift>.01: _fly(pose,rig,player,suit)

static func _roll(pose: SkeletonModifier3D, rig: Skeleton3D, player: CharacterBody3D, dodge: Node) -> void:
	var hips := rig.find_bone("Hips")
	if hips<0: return
	var t: float = dodge.progress()
	var axis: Vector3 = Vector3.UP.cross(dodge.way).normalized()
	var spin := smoothstep(.04,.86,t)*TAU
	var tuck := smoothstep(0.0,.20,t)*(1.0-smoothstep(.72,1.0,t))
	var world := rig.global_transform*rig.get_bone_global_pose(hips)
	if not dodge.flying: world.origin.y -= .52*tuck
	world.basis = Basis(axis,spin)*world.basis
	rig.set_bone_global_pose(hips,rig.global_transform.affine_inverse()*world)
	var frame := Basis(axis,spin)*(player.get_node("Body") as Node3D).global_basis.orthonormalized()
	for name in ["Abdomen","Torso","Chest"]:
		var spine := rig.find_bone(name)
		if spine>=0: _turn(rig,spine,Basis(frame.x,-.42*tuck))
	for side in [1.0,-1.0]:
		var mark := "R" if side>0 else "L"
		var centre := world.origin
		var foot := rig.find_bone("Foot."+mark)
		var rest := (rig.global_transform*rig.get_bone_global_pose(foot)).origin
		var shin := centre+frame*Vector3(.11*side,-.16,-.34)
		pose._solve(rig,rig.find_bone("UpperLeg."+mark),rig.find_bone("LowerLeg."+mark),foot,rest.lerp(shin,tuck),side,frame*Vector3(0,.5,-1))
		var wrist := rig.find_bone("Wrist."+mark)
		var hand := (rig.global_transform*rig.get_bone_global_pose(wrist)).origin
		pose._solve(rig,rig.find_bone("UpperArm."+mark),rig.find_bone("LowerArm."+mark),wrist,hand.lerp(centre+frame*Vector3(.17*side,.14,-.40),tuck),side,frame*Vector3(side,-.4,0))

static func _fly(pose: SkeletonModifier3D, rig: Skeleton3D, player: CharacterBody3D, suit: Node) -> void:
	var hips := rig.find_bone("Hips")
	if hips<0: return
	# The clip underneath may be crouched or falling: straighten the back.
	for name in ["Hips","Abdomen","Torso","Chest","Spine","Neck","Head"]:
		var straight := rig.find_bone(name)
		if straight>=0: rig.set_bone_pose_rotation(straight,rig.get_bone_pose_rotation(straight).slerp(rig.get_bone_rest(straight).basis.get_rotation_quaternion(),suit.lift))
	var body_basis := (player.get_node("Body") as Node3D).global_basis.orthonormalized()
	var turn := Basis(body_basis.x,-suit.lean)*Basis(body_basis.z,-suit.bank)
	_turn(rig,hips,turn)
	var frame := turn*body_basis
	var centre := (rig.global_transform*rig.get_bone_global_pose(hips)).origin
	# Look where you are going: the head lifts against the lean.
	var neck := rig.find_bone("Neck")
	if neck>=0: _turn(rig,neck,Basis(frame.x,suit.lean*.62))
	for side in [1.0,-1.0]:
		var mark := "R" if side>0 else "L"
		var drift := sin(suit.clock*1.9+side)*.018
		# Straight legs trailing; hovering, one knee hangs a little forward.
		var hang: float = (1.0-suit.rush)*(1.0 if side>0 else .35)
		var foot := centre+frame*Vector3(.095*side,-.86+.10*hang,-.10*hang+drift)
		pose._solve(rig,rig.find_bone("UpperLeg."+mark),rig.find_bone("LowerLeg."+mark),rig.find_bone("Foot."+mark),foot,side,frame*Vector3(0,.1,-1))
		_turn(rig,rig.find_bone("Foot."+mark),Basis(frame.x,-.55-.35*suit.rush))

## Arms: the free hands steer the flight, and a firing palm pushes forward.
static func arms(pose: SkeletonModifier3D, rig: Skeleton3D, player: CharacterBody3D) -> void:
	var suit := player.get_node_or_null("ExoSuit")
	if suit==null or not suit.active(): return
	var dodge := player.get_node_or_null("Dodge")
	if dodge!=null and dodge.rolling(): return
	var powers := player.get_node("SuitPowers")
	var holding: bool = not suit.hands_free()
	var body_basis := (player.get_node("Body") as Node3D).global_basis.orthonormalized()
	var frame := Basis(body_basis.x,-suit.lean)*Basis(body_basis.z,-suit.bank)*body_basis
	var aim := -(player.camera as Camera3D).global_basis.z.normalized()
	for side in [1.0,-1.0]:
		var mark := "R" if side>0 else "L"
		var arm := rig.find_bone("UpperArm."+mark);var wrist := rig.find_bone("Wrist."+mark)
		if arm<0 or wrist<0: continue
		var shoulder := (rig.global_transform*rig.get_bone_global_pose(arm)).origin
		var now := (rig.global_transform*rig.get_bone_global_pose(wrist)).origin
		var fire: float = powers.arm_weight(side)
		var steer: float = suit.lift if not holding else 0.0
		if steer>.01:
			var hover := Vector3(.30*side,-.40,-.10)
			var race := Vector3(.13*side,-.50,.10)
			var place := shoulder+frame*hover.lerp(race,suit.rush)
			pose._solve(rig,arm,rig.find_bone("LowerArm."+mark),wrist,now.lerp(place,steer),side,frame*Vector3(.5*side,0,1))
			# The palm looks down the way its jet pushes.
			_hand(rig,wrist,frame*Vector3(.62*side,-.25,-.75).lerp(Vector3(.1*side,-1,-.35),suit.rush*.55),(frame*Vector3(.18*side,-1,.10)).lerp(frame*Vector3(0,-.55,1),suit.rush*.4),steer)
		if fire>.01:
			var kick: float = powers.recoil(side)
			now = (rig.global_transform*rig.get_bone_global_pose(wrist)).origin
			var spot: Vector3 = shoulder+aim*(.50-.10*kick)+Vector3.UP*.02-body_basis.x*side*.05
			pose._solve(rig,arm,rig.find_bone("LowerArm."+mark),wrist,now.lerp(spot,fire),side,Vector3(.35*side,-1,0))
			_hand(rig,wrist,(Vector3.UP+aim*.18).normalized(),aim,fire)
