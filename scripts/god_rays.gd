extends Node3D
## Light shafts round the camera: under water through the waves, on land between
## trees, and wide ones over open water when the sun is low or stands behind
## broken cloud. Three pools, one draw call each, only the one that fits is on.
const POOLS := {"Sea":[14,8,4],"Wood":[12,7,0],"Sky":[7,4,0]}     # High, Balanced/Auto, Battery Saver
var sea: MeshInstance3D
var _pools := {}
var _power := {"Sea":0.0,"Wood":0.0,"Sky":0.0}
var _tick := 0.0
var _goal := {"Sea":0.0,"Wood":0.0,"Sky":0.0}

func _ready() -> void:
	name = "GodRays";top_level = true;global_transform = Transform3D.IDENTITY
	var rng := RandomNumberGenerator.new();rng.seed = 4471
	for kind: String in POOLS:
		var quad := QuadMesh.new();quad.size = Vector2.ONE
		var batch := MultiMesh.new();batch.transform_format = MultiMesh.TRANSFORM_3D;batch.use_custom_data = true;batch.mesh = quad;batch.instance_count = POOLS[kind][0]
		for index in batch.instance_count: batch.set_instance_transform(index,Transform3D());batch.set_instance_custom_data(index,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
		var paint := ShaderMaterial.new();paint.shader = preload("res://shaders/light_shaft.gdshader")
		var draw := MultiMeshInstance3D.new();draw.name = kind+"Shafts";draw.multimesh = batch;draw.material_override = paint;draw.visible = false
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;draw.custom_aabb = AABB(Vector3.ONE*-40000,Vector3.ONE*80000)
		add_child(draw);_pools[kind] = draw
	_set_up("Wood",{"under_water":false,"box":Vector3(34,0,34),"reach":17.0,"wide":1.0,"colour":Vector3(1.0,.88,.66)})
	_set_up("Sky",{"under_water":false,"box":Vector3(520,0,520),"reach":190.0,"wide":24.0,"top":120.0,"colour":Vector3(1.0,.86,.68)})
	GameSettings.changed.connect(_quality);_quality()

func _set_up(kind: String, values: Dictionary) -> void:
	for key: String in values: (_pools[kind].material_override as ShaderMaterial).set_shader_parameter(key,values[key])

func _quality() -> void:
	var step: int = [1,2,1,0,0][GameSettings.profile_index()]
	for kind: String in _pools: _pools[kind].multimesh.visible_instance_count = POOLS[kind][step];_pools[kind].set_meta("off",POOLS[kind][step]==0)

func _process(delta: float) -> void:
	_tick -= delta
	if _tick<=0.0: _tick = .25;_judge()
	for kind: String in _pools:
		_power[kind] = move_toward(_power[kind],_goal[kind],delta*(1.6 if kind=="Sea" else .5))
		var on: bool = _power[kind]>.004 and not _pools[kind].get_meta("off")
		_pools[kind].visible = on
		if on: (_pools[kind].material_override as ShaderMaterial).set_shader_parameter("strength",_power[kind])

func _judge() -> void:
	for kind: String in _goal: _goal[kind] = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera==null: return
	var here := camera.global_position;var level := sea.global_position.y
	var night := float(sea.get("_last_night"));var up := float(sea.get("_sun_elev"))
	var rain := get_tree().get_first_node_in_group("rain_system")
	var cloud := float(rain.call("sky_storm_strength")) if rain!=null else 0.0
	if bool(sea.call("is_camera_underwater")):
		var deep := maxf(0.0,level-here.y)
		_goal.Sea = .30*(1.0-night)*(1.0-cloud*.8)*(1.0-smoothstep(16.0,42.0,deep))
		_set_up("Sea",{"top":level+.2,"reach":clampf(8.0+deep*1.3,10.0,30.0)})
		return
	if up<.03 or night>.5: return
	var low := 1.0-smoothstep(.25,.85,up)
	for island in get_tree().get_nodes_in_group("island"):
		var away := Vector2(here.x-island.global_position.x,here.z-island.global_position.z).length()
		if away<34.0 and here.y>level+.9 and here.y<level+12.0:
			_goal.Wood = (.16+.20*low)*(1.0-cloud*.75)*(1.0-smoothstep(24.0,34.0,away))
			_set_up("Wood",{"top":here.y+7.5})
	# Gaps in the cloud: strongest while a front is coming or leaving.
	if _goal.Wood<=0.0 and here.y<60.0: _goal.Sky = (.05*low+.17*smoothstep(.08,.35,cloud)*(1.0-smoothstep(.55,.9,cloud)))*smoothstep(.03,.12,up)
