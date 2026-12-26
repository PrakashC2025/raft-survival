extends Node
## Climbing trees by hand, falling, and throwing stones.
## The climb is the "frog" way that coconut climbers use: one hand goes high
## behind the trunk, the other holds it at the chest; both feet are drawn up
## together with the knees out and the soles pressed on the bark; then the legs
## push the body up. One press is one such step; holding keeps climbing.
## Up / down: climb. Left / right: go round the trunk. Jump: leap away.
## Use: pick a fruit in reach, or shake the branch to let ripe fruit fall.
const CROWN := preload("res://scripts/fruit_crown.gd")
const STONE := preload("res://scripts/thrown_stone.gd")
const AUDIO := preload("res://scripts/contact_audio.gd")
const STEP := .36                   # metres gained by one step
const STEP_TIME := .66
const EFFORT := 2.4                 # stamina for one step up
const REACH := 2.1
const LOW := 1.24                   # height of the two holds above the feet
const HIGH := 1.60
const SAFE_FALL := 3.0              # metres
const DEADLY_FALL := 9.5
var player: CharacterBody3D
var active := false
var tree: Node3D
var height := 0.0                   # feet above the foot of the tree
var angle := 0.0                    # where on the trunk, seen from above
var phase := 0.0                    # 0..1 through the current step
var way := 0                        # +1 up, -1 down, 0 holding still
var lead := 1                       # which hand reaches next: 1 right, -1 left
var _view := -1
var _peak := -1e9
var _last_y := 0.0
var _limp := 0.0
var _throw_wait := 0.0
var _queued := 0
var _shake_wait := 0.0
var _left: Node3D
var _clear := .95
var leaping := false                # keeps the speed of the leap through the air
var _told := false
var _from := 0.0                    # feet height where this step began (its lower end)
var _mover := 1
var _grace := 4.0

func _ready() -> void:
	name = "TreeClimber";player = get_parent() as CharacterBody3D

# ------------------------------------------------------------------ the tree
static func _trunk(node: Node) -> Node3D:
	while node!=null:
		if node.has_method("climb_shape"): return node as Node3D
		node = node.get_parent()
	return null

func shape() -> Dictionary: return tree.call("climb_shape") if is_instance_valid(tree) else {}

## The tree the survivor stands at and looks at, if it can be climbed now.
func candidate() -> Node3D:
	if active or player.is_swimming or bool(player.build_mode): return null
	var found := _trunk(player.aim_collider) if is_instance_valid(player.aim_collider) and player.aim_valid else null
	if found==null or (found.call("climb_shape") as Dictionary).is_empty(): return _beside()
	if found==null or (found.call("climb_shape") as Dictionary).is_empty(): return null
	var away := found.global_position-player.global_position
	if absf(away.y+.9)>1.6: return _beside()
	var reach := Vector2(player.aim_point.x-player.global_position.x,player.aim_point.z-player.global_position.z).length()
	return found if minf(reach,Vector2(away.x,away.z).length())<2.0 else null

## The crosshair may slip past a leaning palm: the trunk an arm's length in front
## counts as well. Looked for five times a second.
var _found: Node3D
var _look_at := -1000
func _beside() -> Node3D:
	var now := Time.get_ticks_msec()
	if now-_look_at>=200 or not is_instance_valid(_found):
		if now-_look_at<200: return null
		_look_at = now;_found = null
		var ahead := -player.global_basis.z;ahead.y = 0;ahead = ahead.normalized()
		var ball := SphereShape3D.new();ball.radius = .75
		var query := PhysicsShapeQueryParameters3D.new();query.shape = ball;query.collision_mask = 3
		query.transform = Transform3D(Basis.IDENTITY,player.global_position+ahead*.75+Vector3.UP*.2);query.exclude = [player.get_rid()]
		for touch in player.get_world_3d().direct_space_state.intersect_shape(query,8):
			var near := _trunk(touch.collider)
			if near==null or absf(near.global_position.y-player.global_position.y+.9)>1.6 or (near.call("climb_shape") as Dictionary).is_empty(): continue
			_found = near;break
	return _found

func can_start() -> bool: return candidate()!=null and not is_instance_valid(player.get("boat_vehicle"))

## The CLIMB button: gets on the tree, and from then on one press is one step.
func press() -> void:
	if active: _queued = mini(_queued+1,2);return
	var found := candidate()
	if found==null: return
	var out := player.global_position-found.global_position
	tree = found;active = true;angle = atan2(out.z,out.x);height = maxf(.25,out.y-.9);phase = 0.0;way = 0;_queued = 1
	player.velocity = Vector3.ZERO;player.add_collision_exception_with(tree);_left = null
	_view = int(player.cam_mode)
	if _view==0: player.cam_mode = 1;player.call("_apply_camera_mode")      # see the body work
	player.call("play_world_sfx",AUDIO.pick_action("cloth"),-14.0)
	if not _told:
		_told = true;player.call("_hud_toast","UP / DOWN  CLIMB      SIDES  GO ROUND      JUMP  LEAP OFF",4.5)

func let_go(push: Vector3) -> void:
	if not active: return
	active = false;_left = tree if is_instance_valid(tree) else null;_clear = radius_at(1.0)+.65
	if _view==0: player.cam_mode = 0;player.call("_apply_camera_mode")
	leaping = Vector2(push.x,push.z).length()>1.0
	_view = -1;player.velocity = push;_peak = player.global_position.y
	(player.get_node("Body") as Node3D).rotation.y = 0.0

func outward() -> Vector3: return Vector3(cos(angle),0,sin(angle))
func radius_at(y: float) -> float:
	var data := shape()
	return lerpf(float(data.radius),float(data.radius)*.42,smoothstep(float(data.fork)*.8,float(data.top)+1.2,y)) if not data.is_empty() else .3
## Middle of the trunk at a height above its foot.
## (a palm leans and curves, so it gives its own line).
func core(y: float) -> Vector3:
	var line: Array = shape().get("line",[])
	if line.size()<2: return tree.global_position+Vector3.UP*y
	for index in line.size()-1:
		if y<=line[index+1].y or index==line.size()-2:
			var a: Vector3 = line[index];var b: Vector3 = line[index+1]
			var spot := a+(b-a)*((y-a.y)/maxf(.01,b.y-a.y))
			return tree.global_position+spot if shape().get("metres",false) else tree.global_transform*spot
	return tree.global_position+Vector3.UP*y

# ------------------------------------------------------------------ climbing
## Called from the player's physics step instead of walking.
func advance(delta: float) -> void:
	var data := shape()
	if data.is_empty() or Stats.health<=0.0 or not player.visible: let_go(Vector3.ZERO);return
	var blocked: bool = GameSettings.is_open or player.get_node("CanvasLayer/SurvivalHUD").gameplay_input_blocked()
	var input := Vector2.ZERO if blocked else Input.get_vector("move_left","move_right","move_back","move_forward")
	var stamina := player.get_node("SurvivalProgression")
	if not blocked and Input.is_action_just_pressed("jump"):
		# Push off with both legs: away from the trunk, or where the look points.
		var look := -player.global_basis.z;look.y = 0
		var out := outward();var heading := (out*1.2+look.normalized()*(1.0 if look.dot(out)>-.2 else 0.0)).normalized()
		stamina.stamina = maxf(0.0,stamina.stamina-4.0)
		player.call("play_world_sfx",AUDIO.pick_action("swing"),-14.0)
		let_go(heading*3.6+Vector3.UP*3.4);return
	if way==0:
		if input.y>.45 or _queued>0:
			if _queued>0: _queued -= 1
			if height+STEP*.5>float(data.top): _queued = 0
			elif stamina.stamina<EFFORT: _slip(delta,stamina)
			else: way = 1;phase = 0.0;_from = height;_mover = lead;stamina.stamina -= EFFORT
		elif input.y<-.45: way = -1;phase = 0.0;_from = height-STEP;_mover = -lead
	if way!=0:
		var before := phase
		phase = minf(1.0,phase+delta/(STEP_TIME if way>0 else STEP_TIME*.78))
		height = _from+STEP*rise(_along())
		if before<.30 and phase>=.30: player.call("play_world_sfx",AUDIO.pick("wood"),-23.0,hand(_mover))
		if before<.62 and phase>=.62: player.call("play_world_sfx",AUDIO.pick_action("cloth"),-20.0)
		if phase>=1.0: phase = 0.0;way = 0;lead = -lead
	elif absf(input.x)>.35 and way==0:
		angle -= input.x*delta*1.15*(.30/maxf(.18,radius_at(height)))   # right is right as the climber sees it
	if height<=.02 and way<=0 and input.y<-.2: let_go(Vector3.ZERO);return
	height = clampf(height,0.0,float(data.top))
	# Hanging on costs a little as well, so a tired climber must come down.
	stamina.stamina = maxf(0.0,stamina.stamina-delta*.7)
	if stamina.stamina<=0.0: _slip(delta,stamina)
	if not active: return
	var place := core(height+.9)+outward()*(radius_at(height+.6)+.30)
	player.global_position = player.global_position.lerp(place,1.0-exp(-delta*16.0))
	player.velocity = Vector3.ZERO
	(player.get_node("Body") as Node3D).global_rotation = Vector3(0,atan2(outward().x,outward().z),0)
	_peak = player.global_position.y;_shake_wait = maxf(0.0,_shake_wait-delta)

## Body rise through a step: hands (0-.35), feet drawn up (-.62), legs push.
static func rise(t: float) -> float: return smoothstep(.60,.98,t)

func _slip(delta: float, stamina: Node) -> void:
	# Arms give out: slide down against the bark, and near the ground let go.
	height -= 2.6*delta;way = 0;phase = 0.0;_queued = 0
	if fmod(height,.5)<.06: player.call("play_world_sfx",AUDIO.pick_action("cloth"),-14.0)
	if height<=.05: let_go(Vector3.ZERO)
	if stamina.stamina<=0.0 and height>1.0 and randf()<delta*.25:
		player.call("_hud_toast","TOO TIRED TO HOLD ON");let_go(outward()*.8)

# ------------------------------------------------------------ where limbs go
func _side() -> Vector3: return Vector3.UP.cross(outward()).normalized()
## side: 1 right hand, -1 left hand of the climber, who faces the trunk.
## How far up this step is; a step down is a step up played backwards.
func _along() -> float: return (phase if way>0 else 1.0-phase) if way!=0 else 0.0
## The hand that moves goes from the low hold to a new high one while the other
## keeps its place on the bark, so neither ever slides over the trunk.
func hand(side: int) -> Vector3:
	var t := _along()
	var base := _from if way!=0 else height
	var mover := _mover if way!=0 else lead
	var lift := smoothstep(.02,.32,t);var off := sin(lift*PI)*.07        # leaves the bark on the way
	var up := lerpf(LOW,HIGH+STEP,lift) if side==mover else HIGH
	var r := radius_at(base+up)
	return core(base+up)+_side()*side*(r*.92+.015+(off if side==mover else 0.0))-outward()*r*.42
func foot(side: int) -> Vector3:
	var t := _along();var draw := smoothstep(.34,.60,t);var base := _from if way!=0 else height
	var r := radius_at(base+.26+draw*STEP)
	return core(base+.26+draw*STEP)+_side()*side*(r*.66+.05)+outward()*(r*.70+.05+sin(draw*PI)*.05)
func knee_hint(side: int) -> Vector3: return _side()*side*1.0+outward()*.55+Vector3.UP*.45
func elbow_hint(side: int) -> Vector3: return _side()*side*.8+outward()*.5+Vector3.DOWN*.7

# --------------------------------------------------------------------- fruit
func crown() -> Node3D:
	if not is_instance_valid(tree): return null
	for node in get_tree().get_nodes_in_group("fruit_crown"):
		if tree.is_ancestor_of(node): return node
	return null

## A fruit the hands can take now, as [crown or plant, which one, item].
## Up in the tree the nearest will do; from the ground it must be looked at.
func in_reach() -> Array:
	var chest := player.global_position+Vector3.UP*.7
	if active and tree.has_method("fruit_in_reach"):
		var hanging: Array = tree.call("fruit_in_reach",chest,REACH)
		return [tree]+hanging if not hanging.is_empty() else []
	var camera := player.camera as Camera3D
	for fruit in get_tree().get_nodes_in_group("fruit_crown"):
		if fruit.global_position.distance_squared_to(player.global_position)>(400.0 if fruit.cut else 100.0) or not fruit.is_visible_in_tree(): continue
		if active and not tree.is_ancestor_of(fruit): continue
		if active:
			var index: int = fruit.reachable(chest,REACH)
			return [fruit,index,fruit.item] if index>=0 else []
		var best := -1;var off := .16
		for index in fruit.ages.size():
			if not fruit.grown(index) or fruit.spot(index).distance_to(chest)>1.75: continue
			var turn: float = (fruit.spot(index)-camera.global_position).normalized().angle_to(-camera.global_basis.z)
			if turn<off: off = turn;best = index
		if best>=0: return [fruit,best,fruit.item]
	return []

func caption() -> String:
	var held := in_reach()
	if not held.is_empty(): return "PICK "+str(held[2]).to_upper()
	if active and crown()!=null and height>float(shape().get("top",9.0))*.55: return "SHAKE BRANCH"
	return ""

func use() -> void:
	var held := in_reach()
	if not held.is_empty():
		if held[0]==tree: tree.call("take_fruit",held[1]);return
		var at: Vector3 = held[0].spot(held[1])
		if not held[0].pick(held[1]): player.call("_hud_toast","BAG FULL");return
		player.call("play_action","pick",.5,at);player.call("play_world_sfx",preload("res://audio/pickup_rustle.ogg"),-18.0,at)
		player.call("_queue_save")
	elif caption()=="SHAKE BRANCH" and _shake_wait<=0.0:
		_shake_wait = 1.1
		tree.call("shake_tree",0.0,player.global_position)
		var director := player.get_node_or_null("RobotDirector")
		if director!=null: director.effects.surfaces.leaves(player.global_position+Vector3.UP*1.4,14,Color(.20,.36,.12),1.2)
		player.call("play_world_sfx",preload("res://audio/pickup_rustle.ogg"),-12.0)
		if crown().shake(.55)==0: player.call("_hud_toast","NOTHING RIPE CAME LOOSE")

# --------------------------------------------------------------------- stone
func can_throw() -> bool:
	return player.active_item=="Stone" and Inventory.has("Stone",1) and _throw_wait<=0.0 and not active and not player.is_swimming \
		and not bool(player.build_mode) and not is_instance_valid(player.get("boat_vehicle")) and (not player.aim_valid or player.aim_distance>3.4)

## Aims at the fruit nearest the crosshair when there is one close to it.
func throw_target() -> Vector3:
	var camera := player.camera as Camera3D
	var from := camera.global_position;var look := -camera.global_basis.z
	var best := .055;var goal := Vector3.INF
	for fruit in get_tree().get_nodes_in_group("fruit_crown"):
		if fruit.global_position.distance_to(from)>26.0 or not fruit.is_visible_in_tree(): continue
		for index in fruit.ages.size():
			if not fruit.grown(index): continue
			var to: Vector3 = fruit.spot(index)-from
			var off := to.normalized().angle_to(look)
			if off<best: best = off;goal = from+to
	if goal.is_finite(): return goal
	return player.aim_point if player.aim_valid and player.aim_distance<32.0 else from+look*20.0

func throw_stone() -> void:
	if not can_throw() or not Inventory.try_exchange({"Stone":1},{}): return
	_throw_wait = .75
	var from: Vector3 = player.global_transform*Vector3(.30,.72,-.35)
	var goal := throw_target()
	var stone := STONE.new();stone.actor = player
	stone.velocity = preload("res://scripts/survival_equipment.gd").ballistic_velocity(goal-from,STONE.SPEED,9.8)
	player.call("play_action","throw_stone",.45,goal);player.call("play_world_sfx",AUDIO.pick_action("swing"),-12.0)
	get_tree().current_scene.add_child(stone);stone.global_position = from
	player.call("_queue_save")

# ------------------------------------------------------------------- falling
## Harm from a fall. Below 3 m the legs take it; people often live through 7 m
## and rarely through 10. Soft ground, a running roll and the suit all help.
static func fall_harm(drop: float, soft: float) -> float:
	if drop<=SAFE_FALL: return 0.0
	return minf(100.0,100.0*pow((drop-SAFE_FALL)/(DEADLY_FALL-SAFE_FALL),1.35)*soft)

func leg_factor() -> float: return .58 if _limp>0.0 else 1.0

## Runs after every normal movement step.
func watch(delta: float) -> void:
	_throw_wait = maxf(0.0,_throw_wait-delta);_limp = maxf(0.0,_limp-delta)
	var y := player.global_position.y
	if player.is_on_floor() or player.is_swimming: leaping = false
	if not is_instance_valid(_left): _left = null
	else:
		if Vector2(player.global_position.x-_left.global_position.x,player.global_position.z-_left.global_position.z).length()>_clear or player.is_on_floor():
			player.remove_collision_exception_with(_left);_left = null
	_grace = maxf(0.0,_grace-delta) if player.restoration_complete else 4.0
	if _grace>0.0 or absf(y-_last_y)>4.0 or player.is_swimming or is_instance_valid(player.get("boat_vehicle")):
		_peak = y                                     # teleported, in the water or riding: no fall
	elif player.is_on_floor():
		var drop := _peak-y;_peak = y
		if drop>1.6: _land(drop)
	else: _peak = maxf(_peak,y)
	_last_y = y

func _land(drop: float) -> void:
	var speed := Vector2(player.velocity.x,player.velocity.z).length()
	var soft := .80 if str(player.call("_ground_surface")) in ["sand","grass"] else 1.0
	if speed>2.4: soft *= .72                          # rolls with it
	if bool(player.get_node("ExoSuit").call("active")): soft *= .15
	var harm := fall_harm(drop,soft)
	player.call("play_world_sfx",AUDIO.pick_action("body_impact"),clampf(-20.0+drop*2.2,-18.0,-2.0))
	var director := player.get_node_or_null("RobotDirector")
	if director!=null and drop>2.2: director.effects.dust(player.global_position+Vector3.DOWN*.8,clampf(drop*.2,.4,1.4))
	if harm<1.0: return
	Stats.change_health(-harm)
	_limp = 3.0+harm*.12
	player.call("_hud_toast","FELL %.1f M   -%d HEALTH%s"%[drop,roundi(harm),"   LEG HURT" if harm>18.0 else ""],3.0)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_C and (active or can_start()): press()
