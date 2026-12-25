extends MultiMeshInstance3D
## Spray torn off wave crests by the wind and thrown up by boulders in the surf.
## One fixed pool, one draw call, moved on the processor: 30 puffs on High, 16 on
## Balanced and Auto, none on Battery Saver. Strong in a storm, a hint in calm.
const POOL := 30
const REACH := 46.0
var sea: MeshInstance3D
var _puffs: Array[Dictionary] = []
var _next := 0
var _wait := 0.0
var _rocks: Array[Vector3] = []
var _scan := 0.0
var _limit := 0

func _ready() -> void:
	name = "SeaMist";top_level = true;global_transform = Transform3D.IDENTITY
	var quad := QuadMesh.new();quad.size = Vector2.ONE
	multimesh = MultiMesh.new();multimesh.transform_format = MultiMesh.TRANSFORM_3D;multimesh.use_colors = true;multimesh.use_custom_data = true
	multimesh.mesh = quad;multimesh.instance_count = POOL
	for index in POOL: _puffs.append({"left":0.0});multimesh.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ONE*.0001),Vector3.DOWN*50));multimesh.set_instance_color(index,Color(1,1,1,0));multimesh.set_instance_custom_data(index,Color())
	material_override = preload("res://scripts/surface_impacts.gd").mist_material()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE*-40000,Vector3.ONE*80000)
	GameSettings.changed.connect(_quality);_quality()

func _quality() -> void:
	_limit = [16,0,16,POOL,POOL][GameSettings.profile_index()];multimesh.visible_instance_count = _limit

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if _limit==0 or camera==null: visible = false;return
	var here := camera.global_position
	var shown := here.y<45.0 and not bool(sea.call("is_camera_underwater"))
	visible = shown
	if not shown: return
	var rain := get_tree().get_first_node_in_group("rain_system")
	var wind := Vector2(2.0,.8);var storm := 0.0
	if rain!=null: wind = rain.call("wind_velocity");storm = float(rain.call("sky_storm_strength"))
	_scan -= delta
	if _scan<=0.0: _scan = 2.5;_find_rocks(here)
	_wait -= delta
	if _wait<=0.0:
		_wait = lerpf(.34,.10,storm)
		if not _rocks.is_empty() and randf()<.55: _at_rock(_rocks[randi()%_rocks.size()],wind)
		else: _at_crest(camera,wind,storm)
	for index in _limit:
		var puff := _puffs[index]
		if puff.left<=0.0: continue
		puff.left -= delta
		var age := clampf(1.0-float(puff.left)/float(puff.life),0.0,1.0)
		puff.speed = (puff.speed as Vector3).lerp(Vector3(wind.x,-.15,wind.y)*.55,1.0-exp(-delta*1.6))+Vector3.DOWN*delta*1.3*(1.0-age)
		puff.at += puff.speed*delta
		var size := float(puff.size)*(.45+1.25*sqrt(age))
		multimesh.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ONE*size),puff.at))
		multimesh.set_instance_color(index,Color(1,1,1,float(puff.thick)*smoothstep(0.0,.12,age)*(1.0-smoothstep(.55,1.0,age))))
		multimesh.set_instance_custom_data(index,Color(puff.turn+age*.5,age,puff.pick,0))

func _spawn(at: Vector3, speed: Vector3, size: float, life: float, thick: float) -> void:
	_puffs[_next] = {"at":at,"speed":speed,"size":size,"life":life,"left":life,"thick":thick,"turn":randf()*TAU,"pick":randf()}
	_next = (_next+1)%_limit

func _at_crest(camera: Camera3D, wind: Vector2, storm: float) -> void:
	var way := -camera.global_basis.z;way.y = 0.0
	if way.length()<.05: return
	way = way.normalized().rotated(Vector3.UP,randf_range(-.75,.75))
	var level := sea.global_position.y
	# Climb to the crest nearest to a chance spot.
	var best := camera.global_position+way*randf_range(7.0,REACH);var top := -INF
	for step in 5:
		var spot := best+way*(step*1.4);var high := float(sea.call("get_height",spot))
		if high>top: top = high;best = spot
	var tall := float(sea.get("wave_height"))*float(sea.get("sea_scale"))
	if top-level<tall*lerpf(.42,.25,storm) or top-level<.12: return
	best.y = top+.05
	_spawn(best,Vector3(wind.x*.5,randf_range(.5,1.1)+storm,wind.y*.5),randf_range(.7,1.5)*(1.0+storm),randf_range(1.0,1.9),lerpf(.20,.50,storm))

func _at_rock(rock: Vector3, wind: Vector2) -> void:
	var lift := float(sea.call("get_height",rock))-sea.global_position.y
	if lift<.02: return       # only while a wave stands against it
	var side := Vector3(randf_range(-1,1),0,randf_range(-1,1)).normalized()
	_spawn(Vector3(rock.x,sea.global_position.y+lift+.1,rock.z)+side*randf_range(.7,1.2),Vector3(wind.x*.25,randf_range(1.6,2.6),wind.y*.25)+side*.5,randf_range(.6,1.1),randf_range(.8,1.3),.42)

func _find_rocks(here: Vector3) -> void:
	_rocks.clear()
	for island in get_tree().get_nodes_in_group("island"):
		if here.distance_to(island.global_position)>90.0: continue
		var batch := island.find_child("ShoreBoulders",true,false) as MultiMeshInstance3D
		if batch==null or batch.multimesh==null: continue
		for index in batch.multimesh.instance_count:
			var at := batch.global_transform*batch.multimesh.get_instance_transform(index).origin
			if at.y<1.15 and at.y>-1.0 and at.distance_to(here)<REACH: _rocks.append(at)
