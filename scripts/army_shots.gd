extends Node3D
## Every shot of the robot war in one MultiMesh: no body, no light, one draw.
## A wall is looked for once, when the shot leaves; machines are met by distance.
const MOST := 56
var army: Node
var shots: Array[Dictionary] = []
var _draw: MultiMeshInstance3D
var _live := 0

func _ready() -> void:
	name = "ArmyShots";top_level = true
	var mesh := SphereMesh.new();mesh.radius = .5;mesh.height = 1.0;mesh.radial_segments = 8;mesh.rings = 4
	var paint: StandardMaterial3D = preload("res://scripts/combat_effects.gd").glow(Color.WHITE)
	paint = paint.duplicate();paint.vertex_color_use_as_albedo = true
	mesh.material = paint
	var many := MultiMesh.new();many.transform_format = MultiMesh.TRANSFORM_3D;many.use_colors = true;many.mesh = mesh;many.instance_count = MOST;many.visible_instance_count = 0
	_draw = MultiMeshInstance3D.new();_draw.multimesh = many;_draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_draw.custom_aabb = AABB(Vector3.ONE*-3000,Vector3.ONE*6000);add_child(_draw)
	for index in MOST: shots.append({"live":false})

func clear() -> void:
	for shot in shots: shot.live = false

func fire(from: Vector3, way: Vector3, speed: float, damage: float, foe: bool, source: Node3D, missile: Node3D = null, tint: Color = Color.TRANSPARENT) -> bool:
	var pick: Dictionary = {}
	for shot in shots:
		if not shot.live: pick = shot;break
	if pick.is_empty(): return false
	way = way.normalized()
	var reach := speed*2.6 if missile==null else 70.0
	var hit: Dictionary = army.player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+way*reach,1,[army.player.get_rid()]))
	pick.live = true;pick.at = from;pick.velocity = way*speed;pick.damage = damage;pick.foe = foe;pick.source = source;pick.gone = 0.0
	pick.origin = from;pick.reach = from.distance_to(hit.position) if not hit.is_empty() else reach
	pick.wall = hit.get("normal",Vector3.ZERO);pick.target = missile;pick.homing = missile!=null
	pick.tint = tint if tint.a>0.0 else (Color(1.0,.16,.05) if foe else Color(.30,.75,1.0))
	pick.trail = .0;pick.warned = false
	return true

## The nearest enemy shot about to reach `at`: where a quick machine steps aside.
func threat(at: Vector3) -> Vector3:
	for shot in shots:
		if not shot.live or not shot.foe: continue
		var to: Vector3 = at-shot.at
		var way: Vector3 = shot.velocity.normalized()
		var ahead := to.dot(way)
		if ahead<1.0 or ahead>9.0: continue
		var off := to-way*ahead
		if off.length_squared()<1.4: return (off if off.length()>.05 else way.cross(Vector3.UP)).normalized()
	return Vector3.ZERO

func _physics_process(delta: float) -> void:
	var many := _draw.multimesh;var count := 0
	var foes: Array = army.foes() if _any() else []
	for shot in shots:
		if not shot.live: continue
		if shot.homing: _steer(shot,delta)
		var from: Vector3 = shot.at
		var step: Vector3 = shot.velocity*delta
		var to := from+step
		shot.gone += step.length()
		if _meets(shot,from,to,foes): shot.live = false;continue
		if shot.gone>=shot.reach:
			shot.live = false
			if shot.wall!=Vector3.ZERO or shot.homing: _burst(shot,shot.origin+shot.velocity.normalized()*shot.reach if not shot.homing else to,shot.wall)
			continue
		if to.y<army.sea(to):
			shot.live = false
			var wet: Node = army.effects().surfaces
			if wet!=null: wet.splash(to,shot.velocity*.12,.14 if shot.homing else .07,shot.homing)
			if shot.homing: _burst(shot,to,Vector3.UP)
			continue
		shot.at = to
		var way: Vector3 = shot.velocity.normalized()
		var long := .75 if shot.homing else clampf(shot.velocity.length()*.032,.6,1.9)
		var wide := .20 if shot.homing else (.17 if shot.foe else .09)
		many.set_instance_transform(count,Transform3D(Basis.looking_at(way,Vector3.UP if absf(way.y)<.98 else Vector3.RIGHT)*Basis.from_scale(Vector3(wide,wide,long)),to))
		many.set_instance_color(count,shot.tint);count += 1
	many.visible_instance_count = count
	_live = count

func _any() -> bool:
	for shot in shots:
		if shot.live and not shot.foe: return true
	return false

func _steer(shot: Dictionary, delta: float) -> void:
	shot.trail -= delta
	if shot.trail<=0.0:
		shot.trail = .10;army.smoke(shot.at,.5)
	if not is_instance_valid(shot.target) or shot.target.dying or shot.gone<1.6: return
	var way: Vector3 = shot.velocity.normalized();var to: Vector3 = (shot.target.chest()-shot.at).normalized();var angle := way.angle_to(to)
	if angle>.001: shot.velocity = way.slerp(to,minf(1.0,5.5*delta/angle)).normalized()*minf(30.0,shot.velocity.length()+26.0*delta)

static func _near(at: Vector3, from: Vector3, to: Vector3, reach: float) -> bool:
	return Geometry3D.get_closest_point_to_segment(at,from,to).distance_squared_to(at)<reach*reach

func _meets(shot: Dictionary, from: Vector3, to: Vector3, foes: Array) -> bool:
	if not shot.foe:
		for foe in foes:
			if not is_instance_valid(foe) or foe.dying: continue
			if _near(foe.chest(),from,to,.45+army.reach_of(foe)):
				army.strike(foe,shot.damage,to,shot.source)
				if shot.homing: _burst(shot,to,-shot.velocity.normalized())
				else: army.effects().sparks(to,-shot.velocity.normalized(),6,Color(1,.86,.6))
				return true
		return false
	# A dome or a raised shield stands in the way first.
	for ally in army.robots:
		if not ally.alive(): continue
		var stop: float = ally.shield_reach()
		if stop>0.0 and _near(ally.global_position,from,to,stop) and from.distance_to(ally.global_position)>stop*.7 and ally.shields(from):
			ally.shield_hit(to,shot.damage);return true
		if _near(ally.global_position,from,to,.22+ally.spec().size*.7): ally.hurt(shot.damage,shot.origin);return true
	var remote: Node = army.remote
	var body: Vector3 = army.player.global_position
	if remote.on and _near(remote.home_point()+Vector3.UP*.05,from,to,.55): remote.body_hit(shot.damage);army.effects().sparks(to,Vector3.UP,6,Color(1,.5,.35));return true
	if not (remote.on and remote.driving!=null) and _near(body+Vector3.UP*.1,from,to,.62):
		army.director().hurt_player(shot.origin,shot.damage,"body");army.effects().sparks(to,-shot.velocity.normalized(),6,Color(1,.5,.35));return true
	if not shot.warned and _near(body,from,to,2.0):
		shot.warned = true;army.player.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick("bolt_whiz"),-9.0,to)
	return false

func _burst(shot: Dictionary, at: Vector3, normal: Vector3) -> void:
	if shot.homing:
		army.effects().explosion(at,.8);army.player.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick("explosion"),-8.0,at)
		if not shot.foe:
			for foe in army.foes():
				if foe.chest().distance_to(at)<3.0: army.strike(foe,shot.damage*.4,at,shot.source)
	else: army.effects().sparks(at,normal,5)
