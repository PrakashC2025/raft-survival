extends Node
## Being somewhere else. The survivor's own controls, camera and aim move into
## one of his robots, or into the Exo Suit flying alone, while his body stays
## where he left it. The body is a stand-in on the deck or ground under it, so a
## drifting raft carries it. Nothing here is saved: a save made meanwhile is the
## same as one made at home.
## Two ways to see it: from the machine's own eyes, or on the handheld in his
## hands (remote_screen.gd). With the handheld his own camera stays with his
## body; what steers, aims and fires is the same in both.
const CONTACT := preload("res://scripts/contact_audio.gd")
const FLIGHT := .62
const ROBOT_REACH := 170.0
const SUIT_REACH := 420.0
const SCREEN := preload("res://scripts/remote_screen.gd")
const STAND := 1<<16             # his own body, not drawn in front of his own eyes
const OWN := 1<<17               # the machine he flies, not drawn to its own eyes
var army: Node
var player: CharacterBody3D
var on := false
var driving: Node3D              # the robot, or null while the suit is out
var hull := 100.0                # the empty suit's own armour
var suit_wait := 0.0
var hurt_flash := 0.0
var _body: Node3D
var _rig: AnimationPlayer
var _anchor: Node3D
var _local := Transform3D.IDENTITY
var _last := Transform3D.IDENTITY
var _wore := false               # he has the suit on himself while he flies a robot
var _held := ""                  # what his hands put down: the empty suit carries nothing
var _camera: Camera3D
var _flying := -1.0
var _from := Transform3D.IDENTITY
var _fov := 75.0
var _view := 1
var _trigger := false
var _rise := 0.0                # the empty suit lifts off by itself
var _warned := 0.0
var _health := 100.0
var _pitch := 0.0
var _yaw := 0.0
var on_screen := false           # he holds the handheld now
var by_screen := true            # what he chose last; saved with the squad
var jolt := 0.0
var screen: Node3D
var bag: Node                    # what the machine picks up (machine_bag.gd)
var _perch: Camera3D             # his own eyes, where his body stands
var _marked: Array[Array] = []
var _small: Node3D
var _hands: SkeletonModifier3D
var _mark_wait := 0.0
var _mode_was := 0
var _clock := 0.0

func _ready() -> void:
	bag = preload("res://scripts/machine_bag.gd").new();bag.name = "MachineBag";bag.remote = self;bag.player = player;add_child(bag)
	name = "RemoteControl";process_priority = 60
	Stats.player_died.connect(func() -> void: if on: back("",true))

func prepare() -> void:
	if is_instance_valid(_body): return
	_body = Node3D.new();_body.name = "LeftBody";_body.top_level = true;_body.visible = false;add_child(_body)
	var source := player.get_node_or_null("Body/BeachSurvivor") as Node3D
	if source!=null and not source.scene_file_path.is_empty():
		var copy: Node3D = (load(source.scene_file_path) as PackedScene).instantiate();copy.name = "Stand";_body.add_child(copy)
		copy.transform = Transform3D(Basis(Vector3.UP,PI).scaled(Vector3.ONE*.9),Vector3(0,-.84,0))
		for part in copy.find_children("*","AnimationPlayer",true,false):
			_rig = part
			for clip in _rig.get_animation_list():
				if str(clip).get_file().to_lower()=="idle": _rig.get_animation(clip).loop_mode = Animation.LOOP_LINEAR;_rig.play(clip);_rig.speed_scale = .8
	_body.process_mode = Node.PROCESS_MODE_DISABLED
	_camera = Camera3D.new();_camera.far = player.camera.far;_camera.near = player.camera.near;_camera.top_level = true;add_child(_camera)
	_camera.cull_mask = 0xFFFFF&~SCREEN.HAND
	_perch = Camera3D.new();_perch.name = "OwnEyes";_perch.far = player.camera.far;_perch.near = .05;_perch.fov = SCREEN.LENS;_perch.top_level = true;_perch.cull_mask = 0xFFFFF&~STAND;add_child(_perch)
	screen = SCREEN.new();_perch.add_child(screen);screen.build(self)
	var small: Node3D = screen.copy();_body.add_child(small);small.scale = Vector3.ONE*.66;small.position = Vector3(0,.20,-.36);small.rotation.x = -.62
	for part in _body.find_children("*","Skeleton3D",true,false):
		if (part as Skeleton3D).find_bone("Chest")<0: continue
		var hands := Hands.new();hands.name = "HandsOnRemote";hands.player = _body;hands.thing = small;hands.active = false;part.add_child(hands);_hands = hands
	for part in _body.find_children("*","VisualInstance3D",true,false): part.layers = STAND
	small.visible = false;_small = small

# ------------------------------------------------------------------ asking
func name_of(who: Node3D) -> String: return who.kind.to_upper() if who!=null else "SUIT"
## Why he cannot leave his body now, in words he can act on.
func refusal(robot: Node3D) -> String:
	if not bool(player.restoration_complete) or Stats.health<=0.0: return "NOT NOW"
	if robot==null:
		if not Inventory.has("Exo Suit",1): return "BUILD THE EXO SUIT FIRST"
		if suit_wait>0.0: return "THE SUIT REPAIRS ITSELF · %d s"%ceili(suit_wait)
		if player.get_node("ExoSuit").energy<20.0: return "THE SUIT NEEDS POWER · WAIT A LITTLE"
	elif not robot.alive(): return "IT IS BROKEN · BACK IN %d s"%ceili(robot.broken)
	if on: return ""
	if player.is_swimming: return "GET OUT OF THE WATER FIRST"
	if is_instance_valid(player.boat_vehicle): return "LEAVE THE BOAT FIRST"
	if player.get_node("TreeClimber").active or player.get_node("TitanRider").active: return "CLIMB DOWN FIRST"
	if player.build_mode or player._editing!=null: return "PUT THE BUILD PLAN AWAY FIRST"
	if is_instance_valid(player.get_node("HuntingCargo").held) or player.get_node("SurvivorMoves").carrying(): return "PUT DOWN WHAT YOU CARRY FIRST"
	if player.get_node("LandBuilder").underground.inside: return "NO SIGNAL UNDER THE GROUND"
	if not player.is_on_floor(): return "STAND ON FIRM GROUND FIRST"
	return ""

# --------------------------------------------------------------- switching
func enter(robot: Node3D, with_screen: bool = false) -> bool:
	if _flying>=0.0 or (on and robot==driving): return false
	var why := refusal(robot)
	if not why.is_empty(): army.toast(why);return false
	prepare()
	GameSettings.release_gameplay_input()
	_begin_flight()
	_show(false)
	if on: _let_go()
	else: _leave_body()
	if robot==null: _wore = false          # the suit goes, he stays, and the remote is in his own hands
	player.get_node("ExoSuit").worn = robot==null;player.get_node("ExoSuit").flying = false
	on = true;driving = robot;_empty_hands();_warned = 0.0;_health = Stats.health;_trigger = false
	player.velocity = Vector3.ZERO;player.is_swimming = false;player.call("reset_look_input");player.orbit = 0.0
	var suit := player.get_node("ExoSuit")
	if robot!=null:
		robot.driven = true;robot.velocity = Vector3.ZERO
		player.global_position = robot.global_position-_seat(robot)
		var way: Vector3 = robot.aim*Vector3(1,0,1)
		if way.length()>.1: player.rotation.y = atan2(-way.x,-way.z)
		if int(player.cam_mode)==0: _view = 0
	else:
		hull = 100.0;suit.worn = true;suit._build();suit.clock = 0.0
		var up: Vector3 = suit.pieces.place().origin+Vector3.UP*.3 if suit.pieces.out else home_frame().origin-home_frame().basis.z*1.2+Vector3.UP*1.4
		suit.pieces.snap(true)
		player.global_position = up;suit.flying = true;suit._air = 1.0;_rise = .5
	player.call("_apply_camera_mode");_show(with_screen);fix_view()
	# From his own eyes to his own eyes there is nothing to fly.
	if on_screen and _from.origin.distance_to(_perch.global_position)<.4: _flying = -1.0;_perch.make_current()
	player.get_node("SurvivalEquipment").call("set_aiming",false)
	army.toast(("%s · POWER: %s · TAP YOUR OWN ICON TO COME BACK"%[name_of(robot),robot.spec().power]) if robot!=null else "THE SUIT FLIES ALONE · YOU COMMAND FROM HERE",3.0)
	player.call("play_world_sfx",CONTACT.pick("suit_on"),-9.0)
	return true

static func _seat(robot: Node3D) -> Vector3: return Vector3.UP*(.35 if robot.kind=="Ram" else .55)

## The empty suit flies with bare hands; his own things wait where his body is.
func _empty_hands() -> void:
	var bare := on and driving==null
	if bare and _held.is_empty(): _held = str(player.active_item) if not str(player.active_item).is_empty() else "-"
	elif not bare and not _held.is_empty(): _held = ""
	else: return
	player.call("_hold_again")

func _leave_body() -> void:
	if Inventory.has("Exo Suit",1): player.get_node("ExoSuit")._build();player.get_node("ExoSuit").pieces.remember()
	_wore = player.get_node("ExoSuit").worn
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(player.global_position,player.global_position+Vector3.DOWN*2.0,1,[player.get_rid()]))
	_last = Transform3D(Basis(Vector3.UP,player.rotation.y),player.global_position)
	_anchor = hit.collider as Node3D if not hit.is_empty() else null
	if _anchor!=null: _local = _anchor.global_transform.affine_inverse()*_last
	_pitch = player.cam_pivot.rotation.x;_yaw = player.rotation.y;_view = int(player.cam_mode)
	_body.global_transform = _last;_body.visible = true;_body.process_mode = Node.PROCESS_MODE_INHERIT

## `gone`: shot down or his own death. Otherwise the empty suit flies home alone.
func _let_go(gone: bool = false) -> void:
	_trigger = false
	player.get_node("SuitPowers").release()
	if driving!=null and is_instance_valid(driving): driving.driven = false;driving.visible = driving.alive()
	elif driving==null:
		var suit := player.get_node("ExoSuit")
		suit.flying = false;suit.boosting = false;suit.sonic = false;suit.lift = 0.0;suit._jet.stop();suit.worn = false
		if gone or suit_wait>0.0 or suit.pieces.rig==null: suit.pieces.snap(false);suit.pieces.put_away()
		else: suit.pieces.come_home(player.global_transform,player.velocity)

## Home again, wherever the raft has carried the body.
func back(why: String = "", at_once: bool = false) -> void:
	if not on: return
	GameSettings.release_gameplay_input()
	if not at_once: _begin_flight()
	_show(false)
	if why.is_empty() and driving==null: why = "THE SUIT FLIES BACK TO YOU · %d m"%roundi(away())
	_let_go(at_once)
	on = false;driving = null;_empty_hands();player.get_node("ExoSuit").worn = _wore
	var home := home_frame()
	player.global_position = home.origin+Vector3.UP*.05;player.rotation.y = home.basis.get_euler().y;player.velocity = Vector3.ZERO;player.is_swimming = false
	player.orbit = 0.0;player.call("reset_look_input");player.cam_pivot.rotation.x = _pitch
	_body.visible = false;_body.process_mode = Node.PROCESS_MODE_DISABLED
	player._body_visual.visible = true;player.call("_apply_camera_mode")
	if at_once: _flying = -1.0;player.camera.make_current()
	if not why.is_empty(): army.toast(why,3.0)

func lost() -> void:
	army.director().shake(.7);back("YOUR ROBOT IS BROKEN · IT COMES BACK IN 40 s")

func home_frame() -> Transform3D:
	if is_instance_valid(_anchor) and _anchor.is_inside_tree():
		var now := _anchor.global_transform*_local
		if now.origin.is_finite(): _last = Transform3D(Basis(Vector3.UP,now.basis.get_euler().y),now.origin)
	return _last
func home_point() -> Vector3: return home_frame().origin if on else player.global_position

# ------------------------------------------------------------- the camera
func _begin_flight() -> void:
	var eyes := _camera if _flying>=0.0 else _eyes()
	_from = eyes.global_transform;_fov = eyes.fov;_flying = 0.0
## The camera he looks through when nothing flies.
func _eyes() -> Camera3D: return _perch if on_screen else player.camera

## The handheld comes up, or goes down.
func _show(want: bool) -> void:
	if on_screen==want: return
	on_screen = want;screen.hold(want);_small.visible = want;_hands.active = want
	for entry in _marked:
		if is_instance_valid(entry[0]): entry[0].layers = entry[1]
	_marked.clear();_mark_wait = 0.0
	var aim := player.get_node_or_null("CanvasLayer/Crosshair") as CanvasItem
	if aim!=null: aim.modulate.a = 0.0 if want else 1.0        # the aim is on the glass
	if want: _mode_was = int(player.cam_mode);_stand_up()
	else: player.cam_mode = _mode_was;player.camera.visible = true;player.call("_apply_camera_mode")

## From the handheld to the machine's eyes and back, at any time.
func swap() -> void:
	if not on or _flying>=0.0: return
	GameSettings.release_gameplay_input();_trigger = false;player.get_node("SuitPowers").release()
	_begin_flight();_show(not on_screen);by_screen = on_screen;fix_view()
	player.call("play_world_sfx",CONTACT.pick("radio_open"),-12.0)

func _stand_up() -> void:
	var home := home_frame();var breath := sin(_clock*1.6)*.004
	_perch.global_transform = Transform3D(home.basis*Basis(Vector3.RIGHT,-.07+breath*.5),home*(player.cam_pivot.position+Vector3(0,breath,-.06)))
	_perch.h_offset = sin(_clock*47.0)*.012*hurt_flash;_perch.v_offset = cos(_clock*39.0)*.009*hurt_flash

## The machine stays in his sight and out of its own.
func _mark_own() -> void:
	var tops: Array = [driving] if driving!=null else [player._body_visual]
	for top in tops:
		for part in top.find_children("*","VisualInstance3D",true,false):
			if part is Light3D or part.layers==OWN: continue
			_marked.append([part,part.layers]);part.layers = OWN

func away() -> float: return player.global_position.distance_to(home_point()) if on else 0.0
func weak() -> float: return clampf(away()/(SUIT_REACH if driving==null else ROBOT_REACH),0.0,1.0)
func share() -> float: return clampf(hull/100.0 if driving==null else driving.health/driving.full(),0.0,1.0)
func aim_target() -> Node3D: return driving.target if driving!=null else army.aimed(player.camera.global_position,-player.camera.global_basis.z)

func fix_view() -> void:
	if not on: return
	if on_screen: _fix_screen();return
	if driving!=null:
		player._body_visual.visible = false;player.call("_set_viewmodel_visible",false)
		if player._third_person_launcher!=null: player._third_person_launcher.visible = false
		driving.visible = int(player.cam_mode)!=0 or _flying>=0.0
		# Small machines are watched from nearer than a person is.
		if int(player.cam_mode)!=0: player.spring_arm.spring_length = float(player.call("camera_distance"))*(1.0 if driving.kind=="Ram" else .82)

## A robot is seen through as in first person. The suit keeps its flying body,
## which only third person has, with the camera drawn in to the helmet.
func _fix_screen() -> void:
	var mode := 0 if driving!=null else 1
	if int(player.cam_mode)!=mode:
		if int(player.cam_mode)!=_mode_was and _mark_wait>0.0: _mode_was = int(player.cam_mode)
		player.cam_mode = mode;player.call("_apply_camera_mode")
	player.spring_arm.spring_length = 0.0;player.spring_arm.position = Vector3.ZERO
	player._body_visual.visible = driving==null;player.camera.visible = false
	if driving!=null: player.call("_set_viewmodel_visible",false);driving.visible = driving.alive()
	if _flying<0.0 and player.camera.current: _perch.make_current()      # after a staged scene

func _process(delta: float) -> void:
	_clock += delta;jolt = maxf(0.0,jolt-delta*2.5)
	hurt_flash = maxf(0.0,hurt_flash-delta);suit_wait = maxf(0.0,suit_wait-delta)
	if on:
		_body.global_transform = home_frame();fix_view()
		if on_screen:
			_mark_wait -= delta
			if _mark_wait<=0.0: _mark_wait = 1.0;_mark_own()
			_stand_up();screen.tick(delta)
		_warned = maxf(0.0,_warned-delta)
		if Stats.health<_health-.5: _hurt_home()
		_health = Stats.health
	if _flying<0.0: return
	_flying += delta/FLIGHT/maxf(Engine.time_scale,.1)
	var u := smoothstep(0.0,1.0,clampf(_flying,0,1));var eyes := _eyes();var goal := eyes.global_transform
	var arc := sin(u*PI);var far := _from.origin.distance_to(goal.origin)
	_camera.global_transform = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(),u)),_from.origin.lerp(goal.origin,u)+Vector3.UP*arc*minf(far*.18+.5*minf(far,1.0),9.0))
	_camera.fov = lerpf(_fov,eyes.fov,u)+arc*16.0*minf(far,1.0)
	# Not through the head of the body it leaves or comes home to.
	_camera.cull_mask = 0xFFFFF&~(SCREEN.HAND|(STAND if _camera.global_position.distance_to(home_point()+player.cam_pivot.position)<.8 else 0))
	if not _camera.current: _camera.make_current()
	if _flying>=1.0: _flying = -1.0;eyes.make_current();fix_view()

# -------------------------------------------------------- hits while away
func _hurt_home() -> void:
	hurt_flash = 1.2
	if Stats.health<30.0: back("YOU ARE HURT · BACK IN YOUR BODY");return
	if _warned<=0.0: _warned = 5.0;army.hud().warn("YOUR BODY IS HIT","GO BACK OR SEND A ROBOT TO GUARD IT",2.0)
func body_hit(damage: float) -> void:
	Stats.change_health(-damage*.7);player.call("play_world_sfx",CONTACT.pick_action("body_impact"),-6.0)
	if on: _hurt_home();_health = Stats.health
func mend(amount: float) -> void: if Stats.health>0.0: Stats.change_health(amount);_health = Stats.health
func heal_near(at: Vector3, reach: float, amount: float) -> void:
	if home_point().distance_to(at)<reach: mend(amount)
	if on and driving==null and player.global_position.distance_to(at)<reach: hull = minf(100.0,hull+amount*2.0)

## The director asks this before it hurts the survivor.
func takes_hit(from: Vector3, damage: float) -> bool:
	if not on: return false
	jolt = 1.0
	if driving!=null: driving.hurt(damage,from);return true
	hull -= float(player.get_node("ExoSuit").absorb(damage))*2.2;army.director().shake(.3);army.hud().hurt(from,damage)
	if hull<=0.0:
		suit_wait = 25.0
		army.effects().explosion(player.global_position,1.0);army.chunks(player.global_position,Vector3.UP,3,false)
		player.call("play_world_sfx",CONTACT.pick("explosion"),-4.0,player.global_position)
		back("THE SUIT WAS SHOT DOWN · IT REPAIRS ITSELF")
	return true

# ------------------------------------------------------------ the controls
func trigger(down: bool) -> void: _trigger = down
func power() -> void:
	if driving==null: return
	if driving.use_power(): return
	army.toast("%s IS READY IN %d s"%[driving.spec().power,ceili(driving.power_left)],1.2)

func _blocked() -> bool:
	var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return GameSettings.is_open or Stats.health<=0.0 or _flying>=0.0 or (overlay!=null and bool(overlay.call("gameplay_input_blocked")))

## Called first in the survivor's own physics step. True when it moved a robot.
func drive(delta: float) -> bool:
	if not on: return false
	var away := player.global_position-home_point();var reach := SUIT_REACH if driving==null else ROBOT_REACH
	if away.length()>reach*.85 and _warned<=0.0: _warned = 4.0;army.hud().warn("SIGNAL WEAK","TURN BACK TO YOUR BODY",1.6)
	if away.length()>reach:
		player.global_position = home_point()+away.normalized()*reach;player.velocity = player.velocity.slide(away.normalized())
	if driving==null:
		if _rise>0.0: _rise -= delta;player.get_node("ExoSuit").flying = true;player.velocity.y = maxf(player.velocity.y,2.2)
		_keep_suit_up();return false
	if not is_instance_valid(driving) or not driving.alive(): return true
	var robot := driving;var stuck := _blocked()
	var stick := Vector2.ZERO if stuck else Input.get_vector("move_left","move_right","move_back","move_forward")
	var up := 0.0 if stuck else float(Input.is_action_pressed("jump"))-float(Input.is_action_pressed("move_down"))
	var fast := float(robot.spec().speed)*(1.55 if not stuck and Input.is_action_pressed("sprint") else 1.0)*(1.5 if robot._run>0.0 else 1.0)
	var look: Vector3 = -player.camera.global_basis.z
	# Forward goes where he looks; climbing and diving have their own buttons.
	var wish: Vector3 = (player.global_basis.x*stick.x+(look if absf(look.y)>.35 else player.global_basis*Vector3.FORWARD)*stick.y).limit_length(1.0)*fast+Vector3.UP*up*fast*.62
	player.velocity = player.velocity.lerp(wish,1.0-exp(-(4.2 if wish.length()>.2 else 2.6)*delta))
	player.move_and_slide()
	var seat := _seat(robot);var sea: float = army.sea(player.global_position)+.75-seat.y+float(robot.spec().size)*.5
	if player.global_position.y<sea: player.global_position.y = lerpf(player.global_position.y,sea,1.0-exp(-12.0*delta));player.velocity.y = maxf(player.velocity.y,0.0)
	var top: float = army.sea(player.global_position)+42.0
	if player.global_position.y>top: player.global_position.y = top;player.velocity.y = minf(player.velocity.y,0.0)
	player.is_swimming = false
	robot.global_position = player.global_position+seat;robot.velocity = player.velocity;robot.aim = look
	robot.target = army.aimed(player.camera.global_position,look)
	if _trigger and not stuck: robot.shoot(_aim_at(look))
	return true

func _aim_at(look: Vector3) -> Vector3:
	var guns := player.get_node("Firearms");var shot: Dictionary = guns.trace(guns.aim_ray(0.0),90.0)
	# A little help for a thumb on glass: near misses pull onto the machine.
	var foe: Node3D = driving.target
	if foe!=null:
		var to: Vector3 = foe.chest()-player.camera.global_position
		if look.angle_to(to)<.075: return foe.chest()+foe.velocity*to.length()/62.0
	return shot.end

## The empty suit never sinks: over water it is always on its jets.
func _keep_suit_up() -> void:
	var suit := player.get_node("ExoSuit");var sea: float = army.sea(player.global_position)
	if suit.energy<=3.0: back("THE SUIT IS LOW ON POWER · IT FLIES HOME");return
	if player.global_position.y<sea+1.5 and not player.is_on_floor(): suit.flying = true;player.is_swimming = false
	if player.global_position.y<sea+1.05: player.global_position.y = sea+1.05;player.velocity.y = maxf(player.velocity.y,2.0);player.is_swimming = false

## Both hands of the body he left on the handheld's grips.
class Hands extends "res://scripts/held_arm_pose.gd":
	var thing: Node3D
	func _process_modification() -> void:
		var rig := get_skeleton()
		if rig==null or thing==null: return
		for side: float in [1.0,-1.0]:
			var end := ".R" if side>0 else ".L"
			var grip: Vector3 = thing.global_transform*Vector3(side*.225,-.10,-.03)
			_solve(rig,rig.find_bone("UpperArm"+end),rig.find_bone("LowerArm"+end),rig.find_bone("Wrist"+end),grip,side,player.global_basis*Vector3(.6*side,-1,.1))
			for finger in ["Index","Middle","Ring","Pinky"]:
				for joint in [2,3]:
					var bone := rig.find_bone("%s%d%s"%[finger,joint,end])
					if bone>=0: _curl_finger(rig,bone,.7)
