extends RefCounted
## The survivor speaking, seen in third person. The body has no jaw, so the head
## nods with the voice and, while standing with a free left hand, the hand talks.
const TURN := preload("res://scripts/suit_pose.gd")
static var _mouth := 0.0
static var _hand := 0.0
static var _last := 0

static func apply(pose: SkeletonModifier3D, rig: Skeleton3D, player: CharacterBody3D) -> void:
	var hud := player.get_node_or_null("CanvasLayer/CombatHUD")
	if hud==null or hud.voices==null: return
	var now := Time.get_ticks_msec();var step := clampf((now-_last)*.001,0.0,.1);_last = now
	var saying: bool = hud.voices.who=="YOU" and hud.voices.speaking()
	_mouth = lerpf(_mouth,hud.mouth("YOU"),1.0-exp(-14.0*step));_hand = move_toward(_hand,1.0 if saying else 0.0,step*1.8)
	if _mouth<.01 and _hand<=0.0: return
	var frame := (player.get_node("Body") as Node3D).global_basis.orthonormalized();var t := now*.001
	var head := rig.find_bone("Head")
	if head>=0: TURN._turn(rig,head,Basis(frame.x,-.13*_mouth)*Basis(frame.y,sin(t*1.7)*.09*_hand)*Basis(frame.z,sin(t*2.3)*.05*_mouth))
	if _hand<=0.0 or player.is_swimming or not str(player.get("active_item")).is_empty() or bool(player.call("movement_owns_hands")): return
	if Vector2(player.velocity.x,player.velocity.z).length()>.4 or player.get_node("ExoSuit").active() or player.get_node("RobotDirector").fighting(): return
	var action := player.get_node_or_null("SurvivalAction")
	if action!=null and not str(action.kind).is_empty(): return
	var wrist := rig.find_bone("Wrist.L");var chest := rig.find_bone("Chest")
	if wrist<0 or chest<0: return
	var rest := (rig.global_transform*rig.get_bone_global_pose(wrist)).origin
	var out := player.global_basis if player.get("look_around")!=true else frame
	var talk := player.global_position+Vector3.UP*(.12+.10*_mouth+.03*sin(t*3.1))+out*Vector3(-.27-.05*sin(t*2.0),0,-.34)
	pose._solve(rig,rig.find_bone("UpperArm.L"),rig.find_bone("LowerArm.L"),wrist,rest.lerp(talk,smoothstep(0,1,_hand)),-1)
