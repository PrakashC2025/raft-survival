extends Node
## The big charged blade. USE swings: three cuts that flow into each other,
## each stronger than the last. USE while rolling is a spinning roll strike.
## Holding AIM raises the flat of the blade and turns most of a frontal hit.
const ITEM := "Power Sword"
const CONTACT := preload("res://scripts/contact_audio.gd")
const REACH := 2.6
## time, moment the edge lands, damage, forward push, from/to: hand place and
## blade direction (euler, relative to the body; the blade points along -Z).
const CUTS := [
	{"time":.50,"at":.44,"damage":46.0,"push":2.2,"from":[Vector3(.42,.50,-.02),Vector3(1.15,-1.15,0)],"to":[Vector3(-.22,-.02,-.46),Vector3(-.42,1.20,0)],"twist":.55},
	{"time":.46,"at":.44,"damage":50.0,"push":2.0,"from":[Vector3(-.30,.26,-.24),Vector3(.30,1.75,0)],"to":[Vector3(.44,.10,-.36),Vector3(-.10,-1.45,0)],"twist":-.60},
	{"time":.66,"at":.52,"damage":92.0,"push":4.2,"from":[Vector3(.08,.66,.04),Vector3(2.25,0,0)],"to":[Vector3(.03,-.76,-.58),Vector3(-1.38,0,0)],"twist":0.0,"bend":-.42},
]
const ROLL_CUT := {"time":.52,"at":.40,"damage":85.0,"push":6.0,"from":[Vector3(.42,.16,.06),Vector3(.05,-2.0,0)],"to":[Vector3(-.34,.10,-.38),Vector3(-.05,2.0,0)],"twist":.8}
const REST_HAND := Vector3(.24,.00,-.36)
const REST_TURN := Vector3(.62,.42,0)
const GUARD_HAND := Vector3(.20,.24,-.42)
const GUARD_TURN := Vector3(.55,1.15,0)
var player: CharacterBody3D
var cut: Dictionary = {}
var clock := 0.0
var combo := 0
var swings := 0
var _landed := false
var _next := false
var _idle := 9.0
const EDGE_LEAST := .70
var edge := 1.0                      # sharpness: rock takes a little, a pause gives it back
var _stuck := 0.0                    # seconds the blade still sits in the wood
var _guard := 0.0
var _trail: MeshInstance3D
var _leaves: Node                    # cuts what it passes through (leaf_cut.gd)
var _halfway := false
var _path: Array = []                # guard and tip through this swing, in the world
var _ribbon: Array = []

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	_trail = MeshInstance3D.new()
	_trail.mesh = ImmediateMesh.new()
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.extra_cull_margin = 40.0
	_trail.material_override = preload("res://scripts/combat_effects.gd").paint("fx_slash",{"both_ends":0.0})
	add_child(_trail)
	_leaves = preload("res://scripts/leaf_cut.gd").new();_leaves.name = "LeafCut";_leaves.player = player;add_child(_leaves)

func held() -> bool: return str(player.get("active_item"))==ITEM and Inventory.has(ITEM,1)
func striking() -> bool: return not cut.is_empty()
func guarding() -> bool: return held() and not striking() and bool(player.get_node("SurvivalEquipment").aiming)
func _blocked() -> bool: return not held() or bool(player.get_node("Firearms").call("blocked"))

## USE. A press during a cut is remembered, so the next one follows on.
func swing() -> bool:
	if _blocked(): return false
	if striking():
		_next = clock/float(cut.time)>.30
		return false
	var dodge := player.get_node_or_null("Dodge")
	if dodge!=null and dodge.rolling(): _begin(ROLL_CUT)
	else:
		combo = 0 if _idle>.75 else (combo+1)%CUTS.size()
		_begin(CUTS[combo])
	return true

func _begin(move: Dictionary) -> void:
	cut = move
	clock = 0.0
	swings += 1
	_leave_marks();_clear = true
	_landed = false;_next = false;_halfway = false;_path = []
	if not _ribbon.is_empty(): _ribbon.append([])      # the last cut goes on fading while this one crosses it
	var ahead := _facing()
	player.velocity += ahead*float(move.push)
	player.call("play_world_sfx",CONTACT.pick("swing"),-3.0)

func _facing() -> Vector3:
	var ahead := -(player.camera as Camera3D).global_basis.z
	ahead.y = 0.0
	return ahead.normalized() if ahead.length_squared()>.01 else -player.global_basis.z

func _physics_process(delta: float) -> void:
	_guard = move_toward(_guard,1.0 if guarding() else 0.0,delta*6.0)
	if cut.is_empty():
		_idle += delta
		if _idle>8.0: edge = minf(1.0,edge+delta*.01)   # honed while it hangs at the side
		return
	if not held(): _leave_marks();cut = {};return
	_idle = 0.0
	if _stuck>0.0: _stuck -= delta;return
	clock += delta
	var t := clock/float(cut.time)
	if not _landed and t>=float(cut.at): _landed = true;_land()
	if not _touch.is_empty() and t>=float(cut.at)+.16 or _path.size()>3 and t>=float(cut.at)+.17 and not _halfway or t>=.84: _leave_marks()
	if t>=float(cut.at)+.17: _halfway = true
	if t<1.0: return
	_send_path();_path = []
	cut = {}
	if _next or Input.is_action_pressed("interact"): swing()

func _land() -> void:
	var director := player.get_node_or_null("RobotDirector")
	var effects: Node = director.effects if director!=null else null
	var ahead := _facing()
	var chest := player.global_position+Vector3.UP*.35
	if effects!=null: effects.clear_bolts(chest+ahead*1.4,1.9)
	var space := player.get_world_3d().direct_space_state
	var shape := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 1.35
	shape.shape = ball
	shape.transform.origin = chest+ahead*(REACH-1.35)
	shape.collision_mask = 3
	shape.collide_with_areas = true
	shape.exclude = [player.get_rid()]
	var struck := {}
	var strong := false
	for found in space.intersect_shape(shape,24):
		var body := found.collider as Node3D
		if body==null: continue
		var target: Node = body
		while target!=null and not (target.has_method("take_hit") or target.has_method("take_power") or target.has_method("shake_tree") or target.is_in_group("breakable_cover")): target = target.get_parent()
		if target==null: continue
		# A machine built of many plates is struck once, on its nearest plate.
		var whole: Node = target.get("titan") if target.get("titan") is Node else target
		if struck.has(whole): continue
		# The edge must have a clear path: no cuts through walls.
		var at := _nearest(body,chest,ahead)
		var ray := PhysicsRayQueryParameters3D.create(chest,at,1,[player.get_rid()])
		var wall := space.intersect_ray(ray)
		if not wall.is_empty() and wall.collider!=body and not target.is_ancestor_of(wall.collider as Node) and (wall.position as Vector3).distance_to(at)>.25: continue
		struck[whole] = true
		var damage := float(cut.damage)*edge
		if target.has_method("take_hit"):
			target.call("take_hit",damage,at,player);strong = true
			# Flash (its shader), whack, splinters along the cut, push, and the pop.
			var way := (ahead+ahead.cross(Vector3.UP)*(.55 if float(cut.twist)>=0.0 else -.55)+Vector3.UP*.25).normalized()
			if effects!=null: effects.burst_along(at,way,24,Color(1,.80,.46))
			player.call("play_world_sfx",CONTACT.pick("armor_hit"),-3.0 if damage>80.0 else -7.0,at)
			if target.has_method("shove"): target.call("shove",ahead,5.0+damage*.045)
			if target.get("dying")==true and target.has_method("pop"): target.call("pop")
			_bounce = maxf(_bounce,1.5 if float(cut.damage)<=80.0 else 2.6)
			if effects!=null: effects.cross_slash(at,-ahead,2.0+.012*damage)
		elif target.has_method("take_power"):
			target.call("take_power",damage,player.global_position)
			_white(target)
			if effects!=null: effects.burst_along(at,(ahead+Vector3.UP*.3).normalized(),14,Color(.62,.05,.04))
			player.call("play_world_sfx",CONTACT.pick_action("body_impact"),-3.0,at)
			_bounce = maxf(_bounce,1.1)
			if effects!=null: effects.slash(at,ahead.cross(Vector3.UP)*(1.0 if float(cut.twist)>=0.0 else -1.0)+Vector3.UP*.5,1.5)
			if director!=null: director.show_damage(at,damage)
		elif target.has_method("shake_tree"):
			# A thin young tree goes down in one cut, a grown one in two.
			var high: Variant = target.get("tree_height")
			# Among the leaves, or high on the trunk, the tree is not felled: what the
			# edge passes through comes off right there.
			if at.distance_to(chest)>REACH+.4: struck.erase(whole);continue
			var grown: float = target.garden.tall(target.plant_index) if target.get("garden")!=null else float(high) if high is float else INF
			if at.y-target.global_position.y>grown*_leaves.HIGH: struck.erase(whole);continue
			if target.call("shake_tree",130.0 if (high is float and high<3.6) else damage*1.6,player.global_position,at,"blade"):
				if effects!=null and effects.surfaces!=null:
					effects.surfaces.wood(at,-ahead,900.0)
					if target.has_method("crown_point"): effects.surfaces.leaves(target.call("crown_point"),10,Color(.22,.38,.14),1.4)
				_stuck = .13
			else: _on_stone(at,-ahead,body,effects);continue
		else: target.call("shatter",at,damage*1.6,player.global_position)
		player.call("play_world_sfx",CONTACT.pick("metal" if target.has_method("take_hit") else "wood"),-2.0,at)
	# The sweep also mows grass and small plants, and rings on bare stone.
	for garden in get_tree().get_nodes_in_group("island_wild_plants"):
		if player.global_position.y<garden.global_position.y+6.0 and garden.mow(player.global_position+ahead*1.4,1.15) and effects!=null and effects.surfaces!=null:
			effects.surfaces.leaves(player.global_position+ahead*1.4+Vector3.DOWN*.5,8,Color(.30,.48,.16),.8)
	_clear = struck.is_empty()
	# Steel on steel throws him back a little too.
	if _bounce>0.0 and player.is_on_floor(): player.velocity -= ahead*_bounce
	_bounce = 0.0
	if director!=null and not struck.is_empty():
		director.shake(.42 if strong and float(cut.damage)>80.0 else .22)
		director.hit_stop(.095 if float(cut.damage)>80.0 else .06)
	if director!=null and director.has_method("noise"): director.noise()

var _bounce := 0.0
## Animals have no flash in their own paint: a white coat for a few frames.
static var _coat: StandardMaterial3D
static func coat() -> StandardMaterial3D:
	if _coat==null:
		_coat = StandardMaterial3D.new();_coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;_coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;_coat.albedo_color = Color(1,1,1,.72)
	return _coat
func _white(target: Node) -> void:
	var worn: Array = target.find_children("*","MeshInstance3D",true,false).filter(func(part: MeshInstance3D) -> bool: return part.visible and part.material_overlay!=coat())
	var under := worn.map(func(part: MeshInstance3D) -> Material: return part.material_overlay)
	for part in worn: part.material_overlay = coat()
	get_tree().create_timer(.07,true,false,true).timeout.connect(func() -> void:
		for index in worn.size(): if is_instance_valid(worn[index]): worn[index].material_overlay = under[index])

## The drawn blade itself is followed through the swing. Only where its steel
## really goes into the ground does it leave a furrow, on timber and stone a
## scratch; water is flung up where it dips in.
var _touch: Array = []               # surface hits of this cut, in order
var _wet := PackedVector3Array()
var _was: Array = []                 # guard and tip one frame ago
var _clear := true
func _follow_edge(guard: Vector3, tip: Vector3) -> void:
	if int(player.cam_mode)==0:
		# The blade of the first-person view is drawn small and near: take the
		# spot it is seen to cover, as far as the real blade reaches.
		var eye: Vector3 = player.camera.global_position
		guard = eye.lerp(tip,.5);tip = eye+(tip-eye).normalized()*FIRST_PERSON_REACH
	var old: Array = _was if not _was.is_empty() else [guard,tip]
	_was = [guard,tip]
	var space := player.get_world_3d().direct_space_state
	var director := player.get_node_or_null("RobotDirector")
	if director==null or director.effects==null or director.effects.surfaces==null: return
	var sea: float = director.effects.surfaces.height(tip)
	for step in 4:
		var s := (step+1)*.25;var from: Vector3 = (old[0] as Vector3).lerp(guard,s);var to: Vector3 = (old[1] as Vector3).lerp(tip,s)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1,[player.get_rid()]))
		if is_finite(sea) and to.y<sea and from.y>sea:
			var at := from.lerp(to,(from.y-sea)/(from.y-to.y))
			if hit.is_empty() or from.distance_to(at)<from.distance_to(hit.position): _wet.append(at);continue
		if hit.is_empty(): continue
		if _touch.is_empty() or (_touch[-1].position as Vector3).distance_to(hit.position)>.025: _touch.append(hit)

const FIRST_PERSON_REACH := 2.35

## Leaves and limbs are cut along the whole way of the blade: once when the edge
## lands and again for the rest of the swing.
func _send_path() -> void:
	if _path.size()<2: return
	_leaves.strike(_path);_path = [_path[-1]]
func _note_edge(guard: Vector3, tip: Vector3) -> void:
	if int(player.cam_mode)==0:
		var eye: Vector3 = player.camera.global_position
		guard = eye.lerp(tip,.35);tip = eye+(tip-eye).normalized()*FIRST_PERSON_REACH
	# A little beyond the point: the wind moves the leaves off their drawn place.
	_path.append([guard,tip+(tip-guard).normalized()*.22])

func _leave_marks() -> void:
	_send_path()
	var touched := _touch;var wet := _wet;_touch = [];_wet = PackedVector3Array();_was = []
	var director := player.get_node_or_null("RobotDirector")
	if touched.is_empty() and wet.is_empty() or director==null or director.effects==null or director.effects.surfaces==null: return
	var effects: Node = director.effects;var ahead := _facing();var clear := _clear
	var guns := player.get_node("Firearms")
	var runs := [];var last := {}
	for hit: Dictionary in touched:
		if not is_instance_valid(hit.collider): continue
		if last.is_empty() or last.collider!=hit.collider or (last.position as Vector3).distance_to(hit.position)>.75: runs.append([])
		runs[-1].append(hit);last = hit
	var hard := float(cut.damage)*edge
	if not wet.is_empty():
		# Speed of the thrown water follows the blow: a flick wets, a slam sends up a wall.
		for index in range(0,wet.size(),maxi(1,wet.size()/3)):
			effects.surfaces.splash(wet[index],Vector3.DOWN*(hard*.105)+ahead*2.0,.05+hard*.0014,index==0)
	for run: Array in runs:
		if run.size()<2:      # one short bite of the point
			var bite: Dictionary = (run[0] as Dictionary).duplicate();var along := ahead-(bite.normal as Vector3)*ahead.dot(bite.normal)
			bite.position = (bite.position as Vector3)-along.normalized()*.22;run.append(bite)
		var points := PackedVector3Array();var normals := PackedVector3Array()
		for hit: Dictionary in run: points.append(hit.position);normals.append(hit.normal)
		var middle: Dictionary = run[run.size()/2]
		var kind: String = effects.plasma().surface(middle,guns)
		if kind=="ground":
			effects.cuts().cut(points,normals,.17+hard*.0012,1.0,Color(.40,.31,.22),middle.collider)
			var grain: Color = Color(.78,.66,.46) if points[0].y<1.7 else Color(.36,.27,.18)
			effects.surfaces.sand(points[points.size()/3],normals[0],hard*5.0,grain,false)
			effects.surfaces.sand(points[points.size()-1],normals[-1],hard*3.0,grain,false)
		elif clear and kind in ["stone","metal"]:
			effects.cuts().cut(points,normals,.07,0.0,Color(.30,.30,.32),middle.collider);_on_stone(middle.position,middle.normal,middle.collider,effects)
		elif clear and kind in ["built","wood"]:
			effects.cuts().cut(points,normals,.08,0.0,Color(.26,.18,.11),middle.collider)
			effects.surfaces.wood(middle.position,middle.normal,hard*6.0);player.call("play_world_sfx",CONTACT.pick("wood"),-4.0,middle.position)

## Steel on rock: a shower of sparks, a chip and a dark mark, and the arm jars.
func _on_stone(at: Vector3, normal: Vector3, body: Node, effects: Node) -> void:
	_stuck = .05
	edge = maxf(EDGE_LEAST,edge-.004)     # about 75 blows on bare rock to go dull
	player.velocity -= _facing()*1.6
	player.call("play_world_sfx",CONTACT.pick("metal"),-1.0,at)
	if effects==null: return
	effects.sparks(at,normal,22,Color(1,.70,.30))
	effects.flare_light(at,Color(1,.7,.35),2.2,.10)
	effects.scorch(at,normal,body,1.1)
	effects.dust(at,.5)

func _nearest(body: Node3D, chest: Vector3, ahead: Vector3) -> Vector3:
	var space := player.get_world_3d().direct_space_state
	for way in [ahead,(body.global_position-chest).normalized(),(ahead+Vector3.UP*.5).normalized(),(ahead+Vector3.DOWN*.4).normalized()]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest,chest+way*(REACH+.3),3,[player.get_rid()]))
		if not hit.is_empty() and hit.collider==body: return hit.position
	return body.global_position

# -------------------------------------------------------------------- pose
const PALM := Vector3(-.01,.015,-.11)        # middle of the closed hand, in the arm model
const SHOULDER := Vector3(.30,-.52,.12)      # below and beside the eyes
var _upper: MeshInstance3D

## First person: the arm always runs from the handle back to the shoulder, so a
## wide cut never shows where the forearm model ends.
func place_arm(hand_item: Node3D) -> void:
	var arm := hand_item.get_node_or_null("HumanHand") as Node3D
	if arm==null: return
	var view: Camera3D = player.camera
	var palm := hand_item.to_global(Vector3(0,-.03,-.13))
	var back := (view.to_global(SHOULDER)-palm).normalized()
	var sword := hand_item.global_basis.orthonormalized()*Basis.from_euler(Vector3(.55,.22,0))
	var up := (-sword.z)*1.0+hand_item.global_basis.y.normalized()*.5
	up -= back*up.dot(back)
	if up.length()<.05: up = view.global_basis.x.cross(back)
	up = up.normalized()
	var size := hand_item.global_basis.get_scale().x
	var turn := Basis(up.cross(back),up,back).scaled(Vector3.ONE*size)
	arm.global_transform = Transform3D(turn,palm-turn*PALM)
	if not is_instance_valid(_upper) or _upper.get_parent()!=arm:
		_upper = MeshInstance3D.new();_upper.name = "UpperArm"
		var tube := CylinderMesh.new();tube.top_radius = .072;tube.bottom_radius = .050;tube.height = .72;tube.radial_segments = 14;tube.rings = 1
		_upper.mesh = tube;_upper.rotation.x = PI*.5;_upper.position = Vector3(0,0,.66)
		_upper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_upper.set_meta("first_person_hand",true);arm.add_child(_upper)
	_upper.material_override = _sleeve(player.get_node("ExoSuit").active())

static var _sleeves := {}
static func _sleeve(suited: bool) -> StandardMaterial3D:
	if not _sleeves.has(suited):
		var made := StandardMaterial3D.new()
		made.albedo_color = Color(.055,.075,.14) if suited else Color(.10,.105,.11)
		made.metallic = .7 if suited else 0.0;made.roughness = .36 if suited else .95
		_sleeves[suited] = made
	return _sleeves[suited]

## Hands, chest and blade for this moment (survival_action.gd asks for it).
func pose() -> Dictionary:
	var hand := REST_HAND.lerp(GUARD_HAND,_guard)
	var turn := REST_TURN.lerp(GUARD_TURN,_guard)
	var twist := 0.0;var bend := 0.0
	if striking():
		var t := clock/float(cut.time)
		var lift := smoothstep(0.0,.24,t)
		var blow := pow(clampf((t-.24)/(float(cut.at)+.10-.24),0.0,1.0),1.7)
		var back := smoothstep(.74,1.0,t)
		hand = hand.lerp(cut.from[0],lift).lerp(cut.to[0],blow).lerp(REST_HAND,back)
		turn = turn.lerp(cut.from[1],lift).lerp(cut.to[1],blow).lerp(REST_TURN,back)
		twist = float(cut.twist)*(-lift+2.0*blow)*(1.0-back)*.6
		# Looking down brings the whole swing down, until the edge meets the ground.
		var down := clampf(-asin(clampf(-(player.camera as Camera3D).global_basis.z.y,-1.0,1.0))-.15,0.0,.9)*blow*(1.0-back)
		hand.y -= down*.45;turn.x -= down*.95
		bend = (float(cut.get("bend",0.0))+down*.35)*blow*(1.0-back)
	var blade := Basis.from_euler(turn)
	var one := {"right":hand,"left":hand+blade*Vector3(0,0,.115),"weight":1.0,"torso":Vector3(-bend,twist,0),"view_pos":Vector3.ZERO,"view_rot":turn}
	one.view_pos = (hand-REST_HAND)*Vector3(.75,.75,.55)+Vector3(-.06,-.02,-.06)
	return one

## The edge draws a thin line of gold fire that hangs in the air for a moment,
## so two quick cuts are seen to cross. An empty entry parts one cut from the next.
const HANG := .30
func _process(delta: float) -> void:
	var ink := _trail.mesh as ImmediateMesh
	ink.clear_surfaces()
	for point: Array in _ribbon:
		if not point.is_empty(): point[2] += delta
	while not _ribbon.is_empty() and (_ribbon[0].is_empty() or _ribbon[0][2]>HANG): _ribbon.pop_front()
	var t := clock/float(cut.time) if striking() else 1.0
	if striking() and t>=.20 and t<1.0:
		var holder: Node = player.get("_hand_item") if int(player.cam_mode)==0 else player.get_node("SurvivalAction").get("_held")
		var tip := holder.find_child("Tip",true,false) as Node3D if is_instance_valid(holder) else null
		if tip!=null:
			_note_edge((tip.get_parent() as Node3D).global_position,tip.global_position)
			if t<=.84: _ribbon.append([tip.global_position,tip.global_position.lerp((tip.get_parent() as Node3D).global_position,.30),0.0])
			if t<=float(cut.at)+.16: _follow_edge((tip.get_parent() as Node3D).global_position,tip.global_position)
			if _ribbon.size()>48: _ribbon.pop_front()
	var run: Array = []
	for index in _ribbon.size()+1:
		if index<_ribbon.size() and not _ribbon[index].is_empty(): run.append(_ribbon[index]);continue
		if run.size()>1: _draw_cut(ink,run)
		run = []

## Four steps between two frames of the swing keep the curve round at 30 FPS.
func _draw_cut(ink: ImmediateMesh, run: Array) -> void:
	ink.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var last := run.size()-1
	for index in last:
		for step in 4 if index<last-1 else 5:
			var t := step*.25;var along := (index+t)/last
			var a: Array = run[maxi(index-1,0)];var b: Array = run[index];var c: Array = run[index+1];var d: Array = run[mini(index+2,last)]
			var fresh := 1.0-clampf(lerpf(b[2],c[2],t)/HANG,0,1)
			for edge_ in 2:
				ink.surface_set_color(Color(1,1,1,fresh));ink.surface_set_uv(Vector2(along,edge_))
				ink.surface_add_vertex((b[edge_] as Vector3).cubic_interpolate(c[edge_],a[edge_],d[edge_],t))
	ink.surface_end()
