extends SkeletonModifier3D
## Solve two arm bones after animation; legs and torso keep their walking clips.
var player: Node3D
var upper := -1
var lower := -1
var wrist := -1
var _finger_bones: Array[int]=[]
var _thumb_bones: Array[int]=[]
var _spine := -1
var _cached := false

const TWO_HANDED := ["Fishing Rod","Bow","Spear","Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword","Harpoon Gun","Net Gun"]
var _loose := 0.0
var feet := preload("res://scripts/feet_ground.gd").new()
const EXTRA := preload("res://scripts/suit_pose.gd")
func _process_modification() -> void:
	var rig := get_skeleton()
	var free := rig!=null and player!=null and wrist>=0 and int(player.get("cam_mode"))>=1 and not is_instance_valid(player.get("boat_vehicle"))
	if free: EXTRA.body(self,rig,player)
	if rig!=null and player!=null and player.is_inside_tree() and not is_instance_valid(player.get("boat_vehicle")): feet.place(self,rig,player)
	# A tucked roll keeps both hands at the shins, unless the blade is cutting.
	var dodge := player.get_node_or_null("Dodge") if free else null
	if dodge==null or not dodge.rolling() or player.get_node("PowerSword").striking(): _pose_hands()
	if free: EXTRA.arms(self,rig,player)
	# Full hands do not talk or steer.
	var full: bool = free and (player.get_node("HuntingCargo").in_hands() or player.get_node("SurvivorMoves").carrying())
	if free and not full: preload("res://scripts/talk_pose.gd").apply(self,rig,player)

func _pose_hands() -> void:
	var rig := get_skeleton()
	if rig == null or player == null or upper < 0 or lower < 0 or wrist < 0: return
	var boat:=player.get("boat_vehicle") as CharacterBody3D
	if is_instance_valid(boat):
		_seat_in_boat(rig,boat);return
	var moves:=player.get_node_or_null("SurvivorMoves")
	if moves!=null and moves.seat>.01:_sit(rig,smoothstep(0,1,moves.seat))
	if int(player.get("cam_mode")) < 1: return
	var climber:=player.get_node_or_null("TreeClimber")
	if climber!=null and climber.active:
		for side in ["R","L"]:
			var sign_of:=1 if side=="R" else -1
			_solve(rig,rig.find_bone("UpperLeg."+side),rig.find_bone("LowerLeg."+side),rig.find_bone("Foot."+side),climber.foot(sign_of),sign_of,climber.knee_hint(sign_of))
			_solve(rig,rig.find_bone("UpperArm."+side),rig.find_bone("LowerArm."+side),rig.find_bone("Wrist."+side),climber.hand(sign_of),sign_of,climber.elbow_hint(sign_of))
			for finger in ["Index","Middle","Ring","Pinky"]:
				for joint in [2,3]:
					var bone:=rig.find_bone("%s%d.%s"%[finger,joint,side])
					if bone>=0:_curl_finger(rig,bone,.35)
		return
	var cargo:=player.get_node_or_null("HuntingCargo")
	if cargo!=null and cargo.in_hands():
		var suit:=player.get_node("ExoSuit")
		if cargo.bend()>.02 and not suit.flying:
			for part in ["Abdomen","Torso","Chest"]:
				var spine:=rig.find_bone(part)
				if spine>=0:preload("res://scripts/suit_pose.gd")._turn(rig,spine,Basis(player.global_basis.orthonormalized().x,-.30*cargo.bend()))
		_solve(rig,upper,lower,wrist,cargo.hand(1.0),1)
		_solve(rig,rig.find_bone("UpperArm.L"),rig.find_bone("LowerArm.L"),rig.find_bone("Wrist.L"),cargo.hand(-1.0),-1)
		return
	if moves!=null and moves.carrying():
		for side in [1,-1]:
			var end:=".R" if side>0 else ".L"
			_solve(rig,rig.find_bone("UpperArm"+end),rig.find_bone("LowerArm"+end),rig.find_bone("Wrist"+end),moves.hand(side),side,player.global_basis*Vector3(.8*side,-.5,-.2))
			for finger in ["Index","Middle","Ring","Pinky"]:
				for joint in [2,3]:
					var bone:=rig.find_bone("%s%d%s"%[finger,joint,end])
					if bone>=0:_curl_finger(rig,bone,.6)
		return
	if player.call("movement_owns_hands"): return
	var action := player.get_node_or_null("SurvivalAction")
	var pose: Dictionary = action.call("sample_pose") if action!=null else {}
	var acting := not pose.is_empty() and float(pose.weight)>0.001
	var holding := bool(player.get("rope_gun_selected")) or not str(player.get("active_item")).is_empty()
	# Seated, the hands lie on the knees unless they are busy.
	if moves!=null and moves.seat>.4 and not acting:
		_hands_on_knees(rig,smoothstep(.4,1.0,moves.seat));return
	if not holding and not acting:return
	if not _cached:
		_cached=true;_spine=rig.find_bone("Chest")
		for side in ["R","L"]:
			for finger in ["Index","Middle","Ring","Pinky"]:
				for joint in [1,2,3,4]:
					var bone := rig.find_bone("%s%d.%s"%[finger,joint,side])
					if bone>=0:_finger_bones.append(bone)
			var thumb := rig.find_bone("Thumb2."+side)
			if thumb>=0:_thumb_bones.append(thumb)
	var curl := 0.8 if holding else 0.0
	if acting and str(action.get("kind")) in ["drink","cook"]:curl=.8
	# A bowl or a piece of food rests in a cupped hand rather than a fist.
	if acting and str(action.get("kind"))=="eat":curl=1.0 if "Banana" in str(action.get("_ritual")) else .55
	if acting and str(action.get("kind")) in ["grab","pick","harvest","plant","scoop"]:
		var progress:=float(action.get("elapsed"))/float(action.get("duration"))
		curl=.85*smoothstep(.28,.42,progress)*(1.0-smoothstep(.92,1.0,progress))
	if acting and _spine>=0:
		var torso := rig.get_bone_pose_rotation(_spine)
		rig.set_bone_pose_rotation(_spine,Quaternion.from_euler(pose.torso)*torso)
	var aim := (player.get("camera") as Camera3D).global_basis.orthonormalized()
	var target := player.global_transform*Vector3(0.30,0.18,0.0)-aim.z*0.32
	var left_rest := player.global_transform*Vector3(-0.12,0.13,-0.39)
	var right_work: Vector3 = player.global_transform*pose.right if acting else target
	var left_work: Vector3 = player.global_transform*pose.left if acting else left_rest
	if bool(player.get("is_swimming")):
		# A swimmer lies in the water: the hands work in front of and below the
		# shoulders where those are now. For a standing body that was over the head.
		var right_joint: Vector3 = rig.global_transform*rig.get_bone_global_pose(upper).origin
		var left_joint: Vector3 = rig.global_transform*rig.get_bone_global_pose(rig.find_bone("UpperArm.L")).origin
		target = right_joint+player.global_basis*Vector3(.06,-.20,0)-aim.z*.36
		left_rest = left_joint+player.global_basis*Vector3(.16,-.20,0)-aim.z*.42
		if acting:                                   # the same reach, from the lying shoulders
			right_work = right_joint+player.global_basis*(pose.right-Vector3(.17,.36,-.10))
			left_work = right_joint+player.global_basis*(pose.left-Vector3(.17,.36,-.10))
	# A tool that is not in use hangs from a loose arm that swings with the
	# steps; the arm comes up when it works or aims.
	var item := str(player.get("active_item"))
	var tense := acting or bool(player.get("rope_gun_selected")) or item in TWO_HANDED or item in ["Solar Torch","Torch","Burning Torch","Binoculars","Walkie Talkie"] \
		or bool(player.get_node("SurvivalEquipment").aiming) or bool(player.is_swimming) or bool(player.build_mode)
	_loose = move_toward(_loose,0.0 if tense else 1.0,get_process_delta_time()*(7.0 if tense else 2.2))
	if _loose>0.0:
		var hanging := rig.global_transform*rig.get_bone_global_pose(wrist).origin
		hanging += player.global_basis*(Vector3(.05,.13,-.14) if player._gait_speed<4.0 else Vector3(.07,-.06,-.12))
		target = target.lerp(hanging,smoothstep(0.0,1.0,_loose)*.88)
	if acting:
		target=target.lerp(right_work,pose.weight)
	_solve(rig,upper,lower,wrist,target,1.0)
	if acting or str(player.get("active_item")) in TWO_HANDED:
		var left_target: Vector3=left_work if acting else left_rest
		_solve(rig,rig.find_bone("UpperArm.L"),rig.find_bone("LowerArm.L"),rig.find_bone("Wrist.L"),left_target,-1.0)
	if acting and str(action.get("kind")) in ["drink","eat"]:
		# Turn the palm around the cup rather than keeping the idle wrist roll.
		var knuckle:=rig.find_bone("Middle1.R")
		if knuckle>=0:
			var hand_pose:=rig.get_bone_global_pose(wrist)
			var direction:=rig.get_bone_global_pose(knuckle).origin-hand_pose.origin
			var forward:=rig.global_basis.inverse()*player.global_basis*Vector3(0,.12,-1)
			if direction.length_squared()>.000001:
				hand_pose.basis=Basis(Quaternion(direction.normalized(),forward.normalized()))*hand_pose.basis
				rig.set_bone_global_pose(wrist,hand_pose)
	# Apply fingers after the upper/lower-arm global overrides; local pose edits
	# made before those overrides were lost in the rendered skin.
	var left_grip := acting or str(player.get("active_item")) in TWO_HANDED
	var left_curl := curl
	if acting and str(action.get("kind"))=="take_fish":
		left_curl=.85*smoothstep(.26,.40,float(action.get("elapsed"))/float(action.get("duration")))
	for bone in _finger_bones:
		var right_finger:=rig.get_bone_name(bone).ends_with(".R")
		_curl_finger(rig,bone,curl if right_finger else left_curl if left_grip else 0.0)
	for bone in _thumb_bones:
		var right_thumb:=rig.get_bone_name(bone).ends_with(".R")
		_curl_finger(rig,bone,(curl if right_thumb else left_curl if left_grip else 0.0)*.65)

## Hips on the bench, soles on the floorboards, hands round the oar handles.
## In first person the same body is drawn without its head.
## Seated on the ground: hips down, knees up, both soles flat in front.
func _hands_on_knees(rig: Skeleton3D,sat: float) -> void:
	for side in ["R","L"]:
		var sign_of:=1.0 if side=="R" else -1.0
		var hand:=rig.find_bone("Wrist."+side)
		var knee:=rig.find_bone("LowerLeg."+side)
		if hand<0 or knee<0:continue
		var hangs: Vector3=(rig.global_transform*rig.get_bone_global_pose(hand)).origin
		var lap: Vector3=(rig.global_transform*rig.get_bone_global_pose(knee)).origin+player.global_basis*Vector3(-.03*sign_of,.10,.09)
		_solve(rig,rig.find_bone("UpperArm."+side),rig.find_bone("LowerArm."+side),hand,hangs.lerp(lap,sat),sign_of,player.global_basis*Vector3(sign_of*.7,-.5,.5))
		var palm:=rig.find_bone("Middle1."+side)
		if palm<0:continue
		# Fingers lie forward and down over the knee.
		var held:=rig.get_bone_global_pose(hand)
		var points:=(rig.get_bone_global_pose(palm).origin-held.origin).normalized()
		var over:=(rig.global_basis.inverse()*player.global_basis*Vector3(-.15*sign_of,-.35,-1)).normalized()
		held.basis=Basis(Quaternion.IDENTITY.slerp(Quaternion(points,over),sat))*held.basis
		rig.set_bone_global_pose(hand,held)

func _sit(rig: Skeleton3D,sat: float) -> void:
	var hips:=rig.find_bone("Hips")
	if hips<0:return
	var moves:=player.get_node("SurvivorMoves")
	var on_log: bool=moves.rest!=null
	var soles:={}
	for side in ["R","L"]:
		var foot:=rig.find_bone("Foot."+side)
		if foot>=0:soles[side]=rig.get_bone_global_pose(foot)
	var inverse:=rig.global_transform.affine_inverse()
	var pose:=rig.get_bone_global_pose(hips)
	# On a log the hips rest on its top, behind the feet; on the ground they are down.
	var low:=inverse*player.to_global(Vector3(0,-.80+moves.rest_height,.24) if on_log else Vector3(0,-.80,.10))
	pose.origin=pose.origin.lerp(low,sat)
	pose.basis=Basis((inverse.basis*player.global_basis.x).normalized(),(.10 if on_log else .06)*sat)*pose.basis
	rig.set_bone_global_pose(hips,pose)
	for side in soles:
		var sign_of:=1.0 if side=="R" else -1.0
		var foot:=rig.find_bone("Foot."+side)
		var from: Vector3=rig.global_transform*(soles[side] as Transform3D).origin
		var ground: float=player.to_local(from).y
		# Log: shins upright, knees over the feet. Ground: legs crossed, each foot
		# under the other knee, knees out to the sides and low.
		var to:=player.to_global(Vector3(.14*sign_of,ground,-.34) if on_log else Vector3(-.17*sign_of,ground+(.05 if side=="R" else .0),-.31 if side=="R" else -.19))
		var knee:=player.global_basis*(Vector3(sign_of*.1,1,-.6) if on_log else Vector3(sign_of*1.0,.10 if side=="R" else .16,-.30))
		_solve(rig,rig.find_bone("UpperLeg."+side),rig.find_bone("LowerLeg."+side),foot,from.lerp(to,sat),1,knee)
		var placed:=rig.get_bone_global_pose(foot);placed.basis=(soles[side] as Transform3D).basis
		if not on_log:
			# The foot lies on its outer edge, toes pointing across and out.
			placed.basis=Basis((inverse.basis*player.global_basis.y).normalized(),-sign_of*-.95*sat)*placed.basis
			placed.basis=Basis((inverse.basis*-player.global_basis.z).normalized(),sign_of*.75*sat)*placed.basis
		rig.set_bone_global_pose(foot,placed)

func _seat_in_boat(rig: Skeleton3D,boat: CharacterBody3D) -> void:
	var first:=int(player.get("cam_mode"))==0
	var using: bool=player.call("boat_consumption_active")
	var moving: bool=not str(boat.transition_kind).is_empty()
	if first:
		# Shrinking the neck takes the head with it and leaves no open collar.
		var head:=rig.find_bone("Neck")
		if head>=0:rig.set_bone_pose_scale(head,Vector3.ONE*.001)
		# The first person viewmodel takes over the hands while eating.
		if using and not moving:
			for side in ["R","L"]:
				var shoulder:=rig.find_bone("Shoulder."+side)
				if shoulder>=0:rig.set_bone_pose_scale(shoulder,Vector3.ONE*.001)
	var sat:=1.0
	if moving:
		sat=smoothstep(.15,.90,float(boat.transition_progress))
		if boat.transition_kind=="leave":sat=1.0-sat
	var inverse:=rig.global_transform.affine_inverse()
	var hips:=rig.find_bone("Hips")
	if hips>=0:
		var pose:=rig.get_bone_global_pose(hips)
		pose.origin=pose.origin.lerp(inverse*boat.to_global(boat.HIPS),sat)
		rig.set_bone_global_pose(hips,pose)
	var spine:=rig.find_bone("Spine")
	if spine>=0:
		var pose:=rig.get_bone_global_pose(spine)
		var across:=(inverse.basis*boat.global_basis.x).normalized();var ahead:=(inverse.basis*-boat.global_basis.z).normalized()
		# Lean with the stroke and hold the shoulders against the roll.
		pose.basis=Basis(ahead,boat.rotation.z*.5*sat)*Basis(across,-float(boat.lean)*sat)*pose.basis
		rig.set_bone_global_pose(spine,pose)
	for side in ["R","L"]:
		var sign_of:=1.0 if side=="R" else -1.0
		var foot:=rig.find_bone("Foot."+side)
		if foot<0:continue
		var flat:=rig.get_bone_global_pose(foot)
		var sole:=boat.to_global(Vector3(boat.FOOT.x*sign_of,boat.FOOT.y,boat.FOOT.z))
		_solve(rig,rig.find_bone("UpperLeg."+side),rig.find_bone("LowerLeg."+side),foot,(rig.global_transform*flat.origin).lerp(sole,sat),1,boat.global_basis*Vector3(sign_of*.25,1,-.4))
		var placed:=rig.get_bone_global_pose(foot);placed.basis=flat.basis;rig.set_bone_global_pose(foot,placed)
	if using and not moving:return
	var visual:=boat.get("_visual") as Node3D
	for side in ["R","L"]:
		var sign_of:=1.0 if side=="R" else -1.0
		var up:=rig.find_bone("UpperArm."+side);var low:=rig.find_bone("LowerArm."+side);var end:=rig.find_bone("Wrist."+side)
		if up<0 or end<0:continue
		var oar:=visual.get_node("Oars/OarRight" if side=="R" else "Oars/OarLeft") as Node3D
		var grip:=oar.to_global(Vector3(-sign_of*.375,0,0))
		if moving:grip=boat.to_global(Vector3(.60*sign_of,.45,.48))
		var shoulder:=rig.global_transform*rig.get_bone_global_pose(up).origin
		var knuckles:=grip+boat.global_basis.y*.035
		var wrist_at:=knuckles+(shoulder-grip).normalized()*.085
		_solve(rig,up,low,end,wrist_at,sign_of,boat.global_basis*Vector3(sign_of,-.6,.3))
		if moving:continue
		# Knuckles over the handle, fingers wrapped round it.
		var knuckle:=rig.find_bone("Middle1."+side)
		if knuckle>=0:
			var hand:=rig.get_bone_global_pose(end)
			var direction:=rig.get_bone_global_pose(knuckle).origin-hand.origin
			var toward:=inverse*knuckles-hand.origin
			if direction.length_squared()>.000001 and toward.length_squared()>.000001:
				hand.basis=Basis(Quaternion(direction.normalized(),toward.normalized()))*hand.basis
				rig.set_bone_global_pose(end,hand)
		for finger in ["Index","Middle","Ring","Pinky"]:
			for joint in [1,2,3,4]:
				var bone:=rig.find_bone("%s%d.%s"%[finger,joint,side])
				if bone>=0:_curl_finger(rig,bone,1.2)
		var thumb:=rig.find_bone("Thumb2."+side)
		if thumb>=0:_curl_finger(rig,thumb,.6)

func _curl_finger(rig: Skeleton3D,bone: int,curl: float) -> void:
	var finger_pose := rig.get_bone_global_pose(bone)
	# Finger bones extend along local Y; on the animated survivor rig flexion is
	# positive local X (negative bent the fingers backwards, open). The
	# metacarpal stays almost straight while the actual phalanges wrap the grip.
	var angle := curl*0.1 if rig.get_bone_name(bone).contains("1.") else curl
	finger_pose.basis=finger_pose.basis*Basis(Vector3.RIGHT,angle)
	rig.set_bone_global_pose(bone,finger_pose)

func _solve(rig: Skeleton3D,up: int,low: int,end: int,target: Vector3,side: float,bend_hint: Vector3=Vector3.ZERO) -> void:
	if up<0 or low<0 or end<0:return
	var xf := rig.global_transform
	var shoulder := (xf*rig.get_bone_global_pose(up)).origin
	var elbow := (xf*rig.get_bone_global_pose(low)).origin
	var hand := (xf*rig.get_bone_global_pose(end)).origin
	var a := shoulder.distance_to(elbow)
	var b := elbow.distance_to(hand)
	if a < 0.001 or b < 0.001: return
	var direction := (target-shoulder).normalized()
	var reach := clampf(shoulder.distance_to(target),absf(a-b)+0.003,a+b-0.003)
	target = shoulder+direction*reach
	var along := (a*a+reach*reach-b*b)/(2.0*reach)
	var bend := bend_hint if bend_hint.length_squared()>.01 else player.global_basis*Vector3(0.4*side,-1,0)
	bend = (bend-direction*bend.dot(direction)).normalized()
	var desired_elbow := shoulder+direction*along+bend*sqrt(maxf(0.0,a*a-along*along))
	_rotate_segment(rig,up,elbow-shoulder,desired_elbow-shoulder)
	elbow = (xf*rig.get_bone_global_pose(low)).origin
	hand = (xf*rig.get_bone_global_pose(end)).origin
	_rotate_segment(rig,low,hand-elbow,target-elbow)

func _rotate_segment(rig: Skeleton3D,bone: int,from: Vector3,to: Vector3) -> void:
	if from.length_squared()<0.000001 or to.length_squared()<0.000001: return
	var pose := rig.global_transform*rig.get_bone_global_pose(bone)
	pose.basis = Basis(Quaternion(from.normalized(),to.normalized()))*pose.basis
	rig.set_bone_global_pose(bone,rig.global_transform.affine_inverse()*pose)
