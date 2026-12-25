extends Node3D
## What a low, fast flight does to the sea: a furrow with water standing up on
## both sides (water_trough.gdshader) and two sheets of spray thrown outward.
## Strength follows speed and height, so a slow or high flight leaves nothing.
const POINTS := 14
const REACH := 6.5            # metres above the water where the push ends
const LIFE := 1.5
var suit: Node
var player: CharacterBody3D
var strength := 0.0
var _trail: Array[Dictionary] = []      # newest first
var _strip: MeshInstance3D
var _paint: ShaderMaterial
var _sheets: Array[CPUParticles3D] = []
var _fog: Array[CPUParticles3D] = []

func _ready() -> void:
	name = "SuitWake";top_level = true;global_transform = Transform3D.IDENTITY
	var grid := PlaneMesh.new();grid.size = Vector2.ONE;grid.subdivide_width = 51;grid.subdivide_depth = 13
	_paint = ShaderMaterial.new();_paint.shader = preload("res://shaders/water_trough.gdshader");_paint.render_priority = 2
	_strip = MeshInstance3D.new();_strip.mesh = grid;_strip.material_override = _paint;_strip.visible = false
	_strip.custom_aabb = AABB(Vector3.ONE*-40000,Vector3.ONE*80000);_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_strip)

## Needs the pooled effects, which exist once the robot director is ready.
func _spray() -> void:
	var effects: Node = player.get_node("RobotDirector").effects
	if not is_instance_valid(effects) or effects.surfaces==null: return
	for side in 2:
		var drops: CPUParticles3D = effects.surfaces._emitter(effects.surfaces.DROP,.075,130,Color(.90,.97,1.0,.92))
		var fog: CPUParticles3D = effects.surfaces._emitter(effects.SMOKE,1.25,72,Color(.93,.98,1.0,.30),2)
		var thick := (fog.mesh as QuadMesh).material as ShaderMaterial
		if thick!=null: thick = thick.duplicate();thick.set_shader_parameter("gain",1.35);(fog.mesh as QuadMesh).material = thick
		for cloud in [drops,fog]:
			cloud.one_shot = false;cloud.explosiveness = 0.0;cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			cloud.lifetime = .85 if cloud==drops else .7
		_sheets.append(drops);_fog.append(fog)

func _process(delta: float) -> void:
	for entry in _trail: entry.age += delta
	while not _trail.is_empty() and _trail[-1].age>LIFE: _trail.pop_back()
	var speed := Vector2(player.velocity.x,player.velocity.z).length()
	var high: float = -suit._depth() if suit.flying else INF
	var goal := smoothstep(9.0,34.0,speed)*(1.0-smoothstep(1.2,REACH,high)) if suit.flying and high>0.0 else 0.0
	if goal>.03 and _covered(high): goal = 0.0
	strength = move_toward(strength,goal,delta*3.5)
	if strength<=.03 and _trail.is_empty():
		if _strip.visible: _strip.visible = false
		_emit(false,Vector3.ZERO,Vector3.ZERO,0.0,0.0);return
	var body := player.get_node("Body") as Node3D
	var at := body.global_position if body!=null else player.global_position
	var way := Vector3(player.velocity.x,0,player.velocity.z).normalized()
	at.y = 0.0
	if strength>.03:
		if _trail.is_empty() or Vector2(_trail[0].at.x-at.x,_trail[0].at.z-at.z).length()>clampf(speed*.10,1.4,4.6):
			_trail.push_front({"at":at,"age":0.0,"power":strength})
			if _trail.size()>POINTS-1: _trail.pop_back()
	_emit(strength>.10,at,way,speed,delta)
	_draw_strip(at)

var _checked := 0.0
var _dry := false
## Land or a deck below keeps the sea still.
func _covered(high: float) -> bool:
	_checked -= get_process_delta_time()
	if _checked<=0.0:
		_checked = .1
		var from := player.global_position
		_dry = not player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*(high+.3),1,[player.get_rid()])).is_empty()
	return _dry

func _draw_strip(head: Vector3) -> void:
	var sea := get_tree().get_first_node_in_group("ocean")
	if sea==null or _trail.size()<2: _strip.visible = false;return
	var path := PackedVector4Array();var ages := PackedFloat32Array()
	var list: Array[Dictionary] = []
	if strength>.03: list.append({"at":head,"age":0.0,"power":strength})
	list.append_array(_trail)
	for index in POINTS:
		var entry: Dictionary = list[mini(index,list.size()-1)]
		var at: Vector3 = entry.at
		path.append(Vector4(at.x,float(sea.call("get_height",at)),at.z,entry.power if index<list.size() else 0.0))
		ages.append(entry.age if index<list.size() else LIFE)
	_paint.set_shader_parameter("path",path);_paint.set_shader_parameter("ages",ages)
	_paint.set_shader_parameter("light",1.0-.85*float(sea.get("_last_night")))
	_strip.visible = true

func _emit(on: bool, at: Vector3, way: Vector3, speed: float, delta: float) -> void:
	if on and _sheets.is_empty(): _spray()
	for index in _sheets.size():
		for cloud in [_sheets[index],_fog[index]]:
			if cloud.emitting!=on: cloud.emitting = on
		if not on: continue
		var side := 1.0 if index==0 else -1.0
		var out := way.cross(Vector3.UP)*side
		var sea := get_tree().get_first_node_in_group("ocean")
		var spot := at+out*(.45+.35*strength)-way*speed*delta*.5
		spot.y = float(sea.call("get_height",spot))+.08
		var up := 2.4+4.6*strength
		for cloud in [_sheets[index],_fog[index]]:
			cloud.global_transform = Transform3D(Basis.looking_at(way),spot)
			cloud.emission_box_extents = Vector3(.12,.05,maxf(.2,speed*delta*.6))
			# Outward and a little along: water is dragged after the suit.
			cloud.direction = cloud.global_basis.inverse()*(out*.80+Vector3.UP*.95+way*.35).normalized();cloud.spread = 13.0
			cloud.initial_velocity_min = up*.55;cloud.initial_velocity_max = up*(1.15 if cloud==_sheets[index] else .8)
			cloud.scale_amount_min = .6+.4*strength;cloud.scale_amount_max = 1.2+1.3*strength
