extends RefCounted
## Puts the soles on the real ground. The walking clips are made for a level
## floor; on a slope, a step or a rock one foot would hang and the other sink.
## Each foot is lifted or lowered to the surface below it, the hips follow the
## lower foot, and a planted sole lies along the slope.
const REACH := .38
var weight := 0.0
var drop := 0.0
var lift := {"R":0.0,"L":0.0}
var normal := {"R":Vector3.UP,"L":Vector3.UP}
## Where each sole last stood: read by the footprints.
var sole := {"R":Vector3.INF,"L":Vector3.INF}
var toe := {"R":Vector3.FORWARD,"L":Vector3.FORWARD}
var height := {"R":0.0,"L":0.0}
var _rise := 0.0
var _still := 0.0
var _clock := 0
var _bones := {}

func _standing(player: CharacterBody3D) -> bool:
	if not player.is_on_floor() or bool(player.is_swimming): return false
	if player.get_node("TreeClimber").active or player.get_node("TitanRider").active: return false
	return not player.get_node("Dodge").rolling() and not player.get_node("ExoSuit").flying

func place(pose: SkeletonModifier3D, rig: Skeleton3D, player: CharacterBody3D) -> void:
	var now := Time.get_ticks_usec()
	var delta := clampf(float(now-_clock)/1000000.0*Engine.time_scale,0.0,.1)
	_clock = now
	weight = move_toward(weight,1.0 if _standing(player) else 0.0,delta*7.0)
	if weight<=0.0: drop = 0.0;return
	if _bones.is_empty():
		_bones.hips = rig.find_bone("Hips")
		for side in ["R","L"]:
			_bones[side] = [rig.find_bone("UpperLeg."+side),rig.find_bone("LowerLeg."+side),rig.find_bone("Foot."+side),rig.find_bone("Toe."+side)]
	if int(_bones.hips)<0: return
	var xf := rig.global_transform
	var space := player.get_world_3d().direct_space_state
	var base := xf.origin.y          # the floor the clips were made for
	var idle: bool = player._gait_speed<.65 and str(player.get_node("SurvivalAction").kind).is_empty()
	_still = move_toward(_still,1.0 if idle else 0.0,delta*(2.5 if idle else 8.0))
	var ankle := {}
	var lowest := REACH
	for side in ["R","L"]:
		var bones: Array = _bones[side]
		var at := xf*rig.get_bone_global_pose(bones[2]).origin
		if _still>0.0:
			# The idle clip stands with one leg thrown forward; bring the shoes
			# back under the hips so both legs carry the body.
			var over := xf*rig.get_bone_global_pose(bones[0]).origin
			at.x = lerpf(at.x,over.x,.55*_still);at.z = lerpf(at.z,over.z,.55*_still)
		ankle[side] = at
		toe[side] = xf*(rig.get_bone_global_pose(bones[3]).origin)-xf*rig.get_bone_global_pose(bones[2]).origin
		height[side] = at.y-base
		var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x,base+REACH+.12,at.z),Vector3(at.x,base-REACH,at.z),1,[player.get_rid()])
		var hit := space.intersect_ray(ray)
		var want := 0.0
		var up := Vector3.UP
		if not hit.is_empty() and Vector3(hit.normal).y>.45:
			want = Vector3(hit.position).y-base
			up = hit.normal
			sole[side] = hit.position
		else: sole[side] = Vector3.INF
		var ease_in := 1.0-exp(-delta*22.0)
		lift[side] = lerpf(lift[side],clampf(want,-REACH,REACH),ease_in)
		normal[side] = Vector3(normal[side]).lerp(up,ease_in).normalized()
		lowest = minf(lowest,lift[side])
	drop = lerpf(drop,lowest,1.0-exp(-delta*14.0))
	if int(player.get("cam_mode"))<1: return
	# The clips keep the knees soft; at rest the body stands up to its height, as
	# far as the straighter leg allows.
	var slack := .12
	for side in ["R","L"]:
		var bones: Array = _bones[side]
		var hip := xf*rig.get_bone_global_pose(bones[0]).origin
		var knee := xf*rig.get_bone_global_pose(bones[1]).origin
		var full := hip.distance_to(knee)+knee.distance_to(ankle[side])
		var foot: Vector3 = ankle[side]+Vector3.UP*(float(lift[side])-drop)
		var flat_away := Vector2(foot.x-hip.x,foot.z-hip.z).length()
		slack = minf(slack,sqrt(maxf(0.0,full*full*.992-flat_away*flat_away))-(hip.y-foot.y))
	var speed: float = player._gait_speed
	_rise = lerpf(_rise,maxf(slack,0.0)*(.85 if speed<.65 else .35 if speed<4.0 else 0.0),1.0-exp(-delta*9.0))
	if absf(drop+_rise)>.002:
		var hips := rig.get_bone_global_pose(_bones.hips)
		hips.origin += xf.basis.inverse()*Vector3(0,(drop+_rise)*weight,0)
		rig.set_bone_global_pose(_bones.hips,hips)
	for side in ["R","L"]:
		var bones: Array = _bones[side]
		var flat := rig.get_bone_global_pose(bones[2])
		var target: Vector3 = ankle[side]+Vector3.UP*float(lift[side])*weight
		var knee := xf*rig.get_bone_global_pose(bones[1]).origin
		var hip := xf*rig.get_bone_global_pose(bones[0]).origin
		# Keep the clip's own knee direction.
		var hint := knee-(hip+target)*.5
		if hint.length()<.03: hint = -(player.get_node("Body") as Node3D).global_basis.z
		pose._solve(rig,bones[0],bones[1],bones[2],target,1.0,hint.normalized())
		# The sole follows the slope while it carries weight.
		var planted := weight*(1.0-smoothstep(.12,.26,float(height[side])))
		var tilt := Quaternion(Vector3.UP,normal[side])
		var world := xf*flat
		world.origin = (xf*rig.get_bone_global_pose(bones[2])).origin
		world.basis = Basis(Quaternion.IDENTITY.slerp(tilt,planted))*world.basis
		rig.set_bone_global_pose(bones[2],xf.affine_inverse()*world)

## The sole that is carrying weight now, for a footprint: [place, toe direction]
## or an empty array.
func planted() -> Array:
	var side := "R" if float(height.R)<float(height.L) else "L"
	if not (sole[side] as Vector3).is_finite() or weight<.5: return []
	return [sole[side],toe[side]]
