extends Node
## Being somewhere else. The survivor's own controls, camera and aim move into
## one of his robots, or into the Exo Suit flying alone, while his body stays
## where he left it. The body is a stand-in on the deck or ground under it, so a
## drifting raft carries it. Nothing here is saved: a save made meanwhile is the
## same as one made at home.
const CONTACT := preload("res://scripts/contact_audio.gd")
const FLIGHT := .62
const ROBOT_REACH := 170.0
const SUIT_REACH := 420.0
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
var _wore := false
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

func _ready() -> void:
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
func enter(robot: Node3D) -> bool:
	if _flying>=0.0 or (on and robot==driving): return false
	var why := refusal(robot)
	if not why.is_empty(): army.toast(why);return false
	prepare()
	GameSettings.release_gameplay_input()
	_begin_flight()
	if on: _let_go()
	else: _leave_body()
	player.get_node("ExoSuit").worn = robot==null;player.get_node("ExoSuit").flying = false
	on = true;driving = robot;_warned = 0.0;_health = Stats.health;_trigger = false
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
	player.call("_apply_camera_mode");fix_view()
	player.get_node("SurvivalEquipment").call("set_aiming",false)
	army.toast(("%s · POWER: %s · TAP YOUR OWN ICON TO COME BACK"%[name_of(robot),robot.spec().power]) if robot!=null else "THE SUIT FLIES ALONE · YOU COMMAND FROM HERE",3.0)
	player.call("play_world_sfx",CONTACT.pick("suit_on"),-9.0)
	return true

static func _seat(robot: Node3D) -> Vector3: return Vector3.UP*(.35 if robot.kind=="Ram" else .55)

func _leave_body() -> void:
	_wore = player.get_node("ExoSuit").worn
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(player.global_position,player.global_position+Vector3.DOWN*2.0,1,[player.get_rid()]))
	_last = Transform3D(Basis(Vector3.UP,player.rotation.y),player.global_position)
	_anchor = hit.collider as Node3D if not hit.is_empty() else null
	if _anchor!=null: _local = _anchor.global_transform.affine_inverse()*_last
	_pitch = player.cam_pivot.rotation.x;_yaw = player.rotation.y;_view = int(player.cam_mode)
	_body.global_transform = _last;_body.visible = true;_body.process_mode = Node.PROCESS_MODE_INHERIT

func _let_go() -> void:
	_trigger = false
	player.get_node("SuitPowers").release()
	if driving!=null and is_instance_valid(driving): driving.driven = false;driving.visible = driving.alive()
	elif driving==null:
		var suit := player.get_node("ExoSuit")
		suit.flying = false;suit.boosting = false;suit.sonic = false;suit.lift = 0.0;suit._jet.stop();suit.worn = _wore

## Home again, wherever the raft has carried the body.
func back(why: String = "", at_once: bool = false) -> void:
	if not on: return
	GameSettings.release_gameplay_input()
	if not at_once: _begin_flight()
	# The empty suit stays where it came down; over open water it flies home.
	if driving==null and not _wore and why.is_empty(): player.get_node("ExoSuit").pieces.leave(player.global_transform)
	_let_go()
	on = false;driving = null;player.get_node("ExoSuit").worn = _wore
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
	_from = _camera.global_transform if _flying>=0.0 else player.camera.global_transform;_fov = player.camera.fov;_flying = 0.0

func fix_view() -> void:
	if not on: return
	if driving!=null:
		player._body_visual.visible = false;player.call("_set_viewmodel_visible",false)
		if player._third_person_launcher!=null: player._third_person_launcher.visible = false
		driving.visible = int(player.cam_mode)!=0 or _flying>=0.0
		# Small machines are watched from nearer than a person is.
		if int(player.cam_mode)!=0: player.spring_arm.spring_length = float(player.call("camera_distance"))*(1.0 if driving.kind=="Ram" else .82)

func _process(delta: float) -> void:
	hurt_flash = maxf(0.0,hurt_flash-delta);suit_wait = maxf(0.0,suit_wait-delta)
	if on:
		_body.global_transform = home_frame();fix_view()
		_warned = maxf(0.0,_warned-delta)
		if Stats.health<_health-.5: _hurt_home()
		_health = Stats.health
	if _flying<0.0: return
	_flying += delta/FLIGHT/maxf(Engine.time_scale,.1)
	var u := smoothstep(0.0,1.0,clampf(_flying,0,1));var goal: Transform3D = player.camera.global_transform
	var arc := sin(u*PI);var far := _from.origin.distance_to(goal.origin)
	_camera.global_transform = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(),u)),_from.origin.lerp(goal.origin,u)+Vector3.UP*arc*minf(far*.18+.5,9.0))
	_camera.fov = lerpf(_fov,player.camera.fov,u)+arc*16.0
	if not _camera.current: _camera.make_current()
	if _flying>=1.0: _flying = -1.0;player.camera.make_current();fix_view()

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
	if suit.energy<=3.0: back("THE SUIT IS OUT OF POWER · IT FLIES HOME");return
	if player.global_position.y<sea+1.5 and not player.is_on_floor(): suit.flying = true;player.is_swimming = false
	if player.global_position.y<sea+1.05: player.global_position.y = sea+1.05;player.velocity.y = maxf(player.velocity.y,2.0);player.is_swimming = false
