extends Node3D
## What makes each island itself: coral rock on the reef, drift logs and a wreck
## on the cay, boulders and a spring pool at the cove, cinders on the volcano.
## Everything stands on the drawn ground triangles. Repeated things share one
## MultiMesh; only the large ones get a collider.
const SETUP := preload("res://scripts/island_setup.gd")
const VEGETATION := preload("res://scripts/vegetation_visual.gd")
const BUDGET := preload("res://scripts/frame_work_budget.gd")
const GRASS_SHADER := preload("res://shaders/grass_wind.gdshader")
static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}

var island: Node3D
var rng := RandomNumberGenerator.new()
var _body: StaticBody3D
var _taken: Array[Vector3] = []   # x, z, radius of things already standing

func build(owner_island: Node3D,kind: String) -> void:
	island = owner_island
	rng.seed = hash("character:"+kind)
	for child in island.get_children():
		if child is Node3D and (child.name.begins_with("Palm") or child.is_in_group("biome_resource")):
			var spot := (child as Node3D).position
			_taken.append(Vector3(spot.x,spot.z,2.2))
	_body = StaticBody3D.new()
	_body.name = "CharacterCollision"
	add_child(_body)
	match kind:
		"Island": await _home()
		"ReefIsle": await _reef()
		"DriftwoodCay": await _cay()
		"FarCove": await _cove()
		"volcano": await _volcano()
		"winter": await _winter()
		"spring": await _spring()
	var performance := get_tree().get_first_node_in_group("mobile_performance") if is_inside_tree() else null
	if performance != null: performance.call("refresh_foliage")

# ------------------------------------------------------------------- the ground

func height(at: Vector2) -> float:
	if island.has_method("surface_height"): return island.call("surface_height",at)
	return SETUP.mesh_height(island,at)

## A spot between two heights, clear of everything placed before. INF if none.
func _find(low: float,high: float,near: float,far: float,clear: float,arc: Vector2=Vector2(0,TAU)) -> Vector2:
	for attempt in 40:
		var angle := rng.randf_range(arc.x,arc.y)
		var at := Vector2(cos(angle),sin(angle))*sqrt(rng.randf_range(near*near,far*far))
		var y := height(at)
		if y >= low and y <= high and _free(at,clear): return at
	return Vector2.INF

func _free(at: Vector2,clear: float) -> bool:
	if island.has_method("is_lava") and island.call("is_lava",Vector3(at.x,height(at),at.y)): return false
	for other in _taken:
		if at.distance_to(Vector2(other.x,other.y)) < other.z+clear: return false
	return true

## Stands a thing of this footprint on the lowest ground under it, sunk a little.
func _seat(at: Vector2,footprint: float) -> float:
	var y := height(at)
	for side in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		y = minf(y,height(at+side*footprint))
	return y

# -------------------------------------------------------------------- batching

func _batch(label: String,mesh: Mesh,material: Material,transforms: Array[Transform3D],decor: bool,shadow: bool=false) -> void:
	if transforms.is_empty(): return
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for index in transforms.size():
		multi.set_instance_transform(index,transforms[index])
		multi.set_instance_custom_data(index,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	batch.multimesh = multi
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.visibility_range_end = 100.0 if decor else 230.0
	batch.visibility_range_end_margin = 8.0
	if not decor: batch.add_to_group("ground_stones");batch.set_meta("stones",transforms)
	if decor:
		batch.add_to_group("island_decor");batch.set_meta("spots",PackedVector3Array(transforms.map(func(one: Transform3D) -> Vector3: return one.origin)))
		if not is_in_group("low_plants"): add_to_group("low_plants")
	add_child(batch)

## A pit has opened here: what grew on that ground is gone with it.
func clear_plants(at: Vector3, reach: float) -> int:
	var taken := 0
	if global_position.distance_to(at)>70.0: return 0
	for batch in get_children():
		if not batch.has_meta("spots"): continue
		var here: Vector3 = (batch as Node3D).to_local(at);var spots: PackedVector3Array = batch.get_meta("spots")
		for index in spots.size():
			if Vector2(spots[index].x-here.x,spots[index].z-here.z).length_squared()<reach*reach: taken += 1;(batch as MultiMeshInstance3D).multimesh.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ZERO),spots[index]))
	return taken

func _wait() -> bool:
	if BUDGET.exhausted(): await get_tree().process_frame
	return is_inside_tree()

## Low plants in drifts: `count` of them around `drifts` random centres.
func _drifts(count: int,drifts: int,spread: float,low: float,high: float,near: float,far: float,size: Vector2,arc: Vector2=Vector2(0,TAU)) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var centres: Array[Vector2] = []
	for index in drifts:
		var centre := _find(low,high,near,far,0.0,arc)
		if centre.is_finite(): centres.append(centre)
	if centres.is_empty(): return result
	for index in count*2:
		if result.size() >= count: break
		var at: Vector2 = centres[index%centres.size()]+Vector2.from_angle(rng.randf()*TAU)*absf(rng.randfn(0.0,spread))
		var y := height(at)
		if y < low or y > high or not _free(at,-1.2): continue
		var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(size.x,size.y))
		result.append(Transform3D(basis,Vector3(at.x,y-0.015,at.y)))
	return result

## Stones seated on the ground, the big ones solid.
func _stones(count: int,low: float,high: float,near: float,far: float,size: Vector2,solid_from: float,squash: Vector3,arc: Vector2=Vector2(0,TAU)) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	var group := Vector2.INF
	for index in count:
		var scale_value := rng.randf_range(size.x,size.y)
		var at := Vector2.INF
		# Stones lie in little heaps rather than evenly.
		if group.is_finite() and index%3 != 0:
			var beside := group+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.9,2.0)*size.y
			if height(beside) >= low and height(beside) <= high and _free(beside,scale_value*.4): at = beside
		if not at.is_finite(): at = _find(low,high,near,far,scale_value,arc)
		if not at.is_finite(): continue
		if index%3 == 0: group = at
		var basis := Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(squash*scale_value)
		var y := _seat(at,scale_value*.75)+0.28*squash.y*scale_value
		result.append(Transform3D(basis,Vector3(at.x,y,at.y)))
		if scale_value >= solid_from:
			var shape := CollisionShape3D.new()
			var sphere := SphereShape3D.new()
			sphere.radius = scale_value*0.8*minf(1.0,squash.y+0.25)
			shape.shape = sphere
			shape.position = Vector3(at.x,y,at.y)
			_body.add_child(shape)
			_taken.append(Vector3(at.x,at.y,scale_value*.8))
	return result

# ------------------------------------------------------------------ the islands

func _home() -> void:
	_batch("MossStones",craggy(true),granite(),_stones(16,1.5,2.4,13,31,Vector2(.25,.7),.55,Vector3(1,.7,1)),false,true)
	if not await _wait(): return
	_batch("Meadow",preload("res://scripts/flower_visual.gd").meadow_mesh(),null,_drifts(90,9,1.5,1.75,2.5,11,29,Vector2(.7,1.1)),true)
	_batch("MeadowGrass",clump(),_grass("meadow",Color(.16,.30,.07),Color(.46,.55,.19)),_drifts(260,26,1.3,1.55,2.5,10,31,Vector2(.6,1.1)),true)

func _reef() -> void:
	var rock := coral_material()
	_batch("CoralRock",craggy(),rock,_stones(46,-0.9,1.35,26,44,Vector2(.3,1.25),.8,Vector3(1.15,.65,1)),false,true)
	if not await _wait(): return
	var pieces: Array[Transform3D] = []
	for index in 60:
		var at := _find(0.55,1.55,25,35,0.0)
		if not at.is_finite(): continue
		var basis := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-.25,.25))
		pieces.append(Transform3D(basis.scaled(Vector3.ONE*rng.randf_range(.5,1.2)),Vector3(at.x,height(at)-.01,at.y)))
	_batch("BrokenCoral",_branch_coral(),_plain("coral_white",Color(.86,.76,.70),.9),pieces,true)
	_batch("DuneGrass",clump(),_grass("reef",Color(.22,.34,.12),Color(.62,.62,.30)),_drifts(150,12,1.1,1.5,2.0,22,31,Vector2(.6,1.1)),true)

func _cay() -> void:
	_wreck()
	if not await _wait(): return
	var wood := _wood_material()
	var logs: Array[Transform3D] = []
	for index in 22:
		var at := _find(0.45,1.8,20,34,1.6)
		if not at.is_finite(): continue
		var scale_value := rng.randf_range(.55,1.15)
		# Lies along the shore, its two ends following the slope of the beach.
		var along := at.angle()+PI*.5+rng.randf_range(-.6,.6)
		var reach := Vector2.from_angle(along)*1.5*scale_value
		var a := Vector3(at.x-reach.x,height(at-reach),at.y-reach.y)
		var b := Vector3(at.x+reach.x,height(at+reach),at.y+reach.y)
		var x := (b-a).normalized()
		var z := x.cross(Vector3.UP).normalized()
		var centre := (a+b)*.5
		centre.y = minf(centre.y,height(at))+.13*scale_value
		var basis := Basis(x,z.cross(x),z)
		logs.append(Transform3D(basis*Basis.from_scale(Vector3.ONE*scale_value),centre))
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(3.0,.32,.36)*scale_value
		shape.shape = box
		shape.transform = Transform3D(basis,centre)
		_body.add_child(shape)
		_taken.append(Vector3(at.x,at.y,1.4*scale_value))
	_batch("DriftLogs",_log_mesh(),wood,logs,false,true)
	if not await _wait(): return
	var planks: Array[Transform3D] = []
	for index in 46:
		var at := _find(0.45,1.7,22,34,0.0)
		if not at.is_finite(): continue
		var along := rng.randf()*TAU
		var reach := Vector2.from_angle(along)*.45
		var x := Vector3(reach.x*2.0,height(at+reach)-height(at-reach),reach.y*2.0).normalized()
		var z := x.cross(Vector3.UP).normalized()
		planks.append(Transform3D(Basis(x,z.cross(x),z)*Basis.from_scale(Vector3(rng.randf_range(.4,1.1),1,rng.randf_range(.7,1.2))),Vector3(at.x,height(at)+.012,at.y)))
	var plank := BoxMesh.new()
	plank.size = Vector3(1.0,.04,.15)
	_batch("WreckPlanks",plank,wood,planks,true)
	_batch("DuneGrass",clump(),_grass("cay",Color(.42,.42,.18),Color(.90,.76,.40)),_drifts(520,44,1.2,1.35,2.5,16,32,Vector2(.8,1.5)),true)

## The broken ribs, keel and side planking of a boat, half sunk in the beach.
func _wreck() -> void:
	var at := _find(0.7,1.3,26,33,3.5,Vector2(.55,1.25))
	if not at.is_finite(): at = Vector2.from_angle(.9)*29.0
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	_beam(builder,Vector3(-3.4,.02,0),Vector3(2.8,.10,0),.14)
	_beam(builder,Vector3(2.8,.10,0),Vector3(3.9,1.35,0),.12)
	for index in 8:
		var x := -2.8+index*.76
		var width := 1.45-absf(x)*.18
		for side: float in [-1.0,1.0]:
			var top := 1.5 if (index*7+int(side)+9)%3 != 0 else 0.75
			_beam(builder,Vector3(x,.05,0),Vector3(x,.34,side*width*.75),.075)
			_beam(builder,Vector3(x,.34,side*width*.75),Vector3(x+rng.randf_range(-.1,.1),top,side*width),.065)
	for row in 3:
		var y := .30+row*.27
		_beam(builder,Vector3(-3.0,y,-1.05-row*.13),Vector3(-.2+row*.7,y+.06,-1.42-row*.08),.055)
		if row < 2: _beam(builder,Vector3(-1.6,y,1.15+row*.14),Vector3(2.3-row,y+.12,1.0+row*.16),.055)
	_beam(builder,Vector3(-.4,.35,.2),Vector3(1.5,.06,2.9),.11)   # the fallen mast
	builder.generate_normals()
	var wreck := MeshInstance3D.new()
	wreck.name = "Wreck"
	wreck.mesh = builder.commit()
	wreck.material_override = _wood_material()
	var turn := at.angle()+PI*.5+.35
	wreck.position = Vector3(at.x,_seat(at,2.2)-.04,at.y)
	wreck.rotation.y = -turn
	wreck.scale = Vector3.ONE*1.2
	wreck.visibility_range_end = 260.0
	add_child(wreck)
	for part in [[Vector3(-.2,.6,-1.2),Vector3(5.4,1.2,.5)],[Vector3(.1,.6,1.2),Vector3(4.6,1.2,.45)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[1]
		shape.shape = box
		shape.transform = wreck.transform*Transform3D(Basis.IDENTITY,part[0])
		_body.add_child(shape)
	_taken.append(Vector3(at.x,at.y,4.0))

func _cove() -> void:
	_pool()
	_batch("Boulders",craggy(true),granite(),_stones(26,0.1,2.5,21,35,Vector2(.4,1.4),.8,Vector3(1,.85,.95)),false,true)
	if not await _wait(): return
	load("res://scripts/island_wild_plants.gd").call("_prepare_meshes")
	var kit: Array = load("res://scripts/island_wild_plants.gd").get("meshes")
	_batch("CoveShrubs",kit[2],null,_drifts(46,14,1.6,1.7,2.5,11,30,Vector2(.8,1.3)),true)
	_batch("CoveBushes",kit[3],null,_drifts(36,12,1.6,1.7,2.5,11,30,Vector2(.8,1.3)),true)
	_batch("CoveGrass",clump(),_grass("cove",Color(.07,.22,.05),Color(.28,.46,.13)),_drifts(620,48,1.3,1.5,2.5,9,32,Vector2(.8,1.5)),true)

## A clear spring pool in the middle of the cove: still water, a dark bed seen
## through it and a ring of wet stones. It lies on the ground; feet wade in it.
var _pool_at := Vector3.INF
func wet(at: Vector3) -> bool:
	var off := to_local(at)-_pool_at
	return off.is_finite() and absf(off.y)<1.2 and Vector2(off.x,off.z).length()<2.75
func _pool() -> void:
	var at := Vector2(-9.5,11.0)
	for attempt in 60:
		var spot := _find(1.7,2.5,10,21,4.0,Vector2(.6,2.9))
		if spot.is_finite() and _seat(spot,3.2) > height(spot)-.12:
			at = spot
			break
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge: Array[Vector3] = []
	for step in 33:
		var angle := step*TAU/32.0
		var reach := 2.7+sin(angle*3.0+1.0)*.35+sin(angle*5.0)*.2
		var p := at+Vector2.from_angle(angle)*reach
		edge.append(Vector3(p.x,height(p)+.012,p.y))
	var centre := Vector3(at.x,height(at)+.012,at.y)
	for step in 32:
		for ring in 4:
			var a := centre.lerp(edge[step],ring/4.0)
			var b := centre.lerp(edge[step+1],ring/4.0)
			var c := centre.lerp(edge[step],(ring+1)/4.0)
			var d := centre.lerp(edge[step+1],(ring+1)/4.0)
			for point: Vector3 in [a,c,d,a,d,b]:
				builder.set_color(Color(1,1,1,0.55 if point.distance_to(centre) > 2.0 else 0.92))
				point.y = height(Vector2(point.x,point.z))+.012
				builder.set_normal(Vector3.UP)
				builder.add_vertex(point)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(.035,.16,.15)
	water.vertex_color_use_as_albedo = true
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.04
	water.metallic = 0.35
	water.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pool := MeshInstance3D.new()
	pool.name = "SpringPool"
	pool.mesh = builder.commit()
	pool.material_override = water
	pool.visibility_range_end = 160.0
	add_child(pool)
	_pool_at = Vector3(at.x,centre.y,at.y);add_to_group("still_water")
	var ring: Array[Transform3D] = []
	for step in 30:
		var p := Vector2(edge[step].x,edge[step].z)
		p += (p-at).normalized()*rng.randf_range(0,.25)
		var size := rng.randf_range(.16,.42)
		ring.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(Vector3(1,.65,1)*size),Vector3(p.x,height(p)+size*.12,p.y)))
	_batch("PoolStones",craggy(true),granite(),ring,false,true)
	_taken.append(Vector3(at.x,at.y,3.6))

func _volcano() -> void:
	var basalt := (island.get_node("BiomeTerrain") as MeshInstance3D).material_override.duplicate() as ShaderMaterial
	basalt.set_shader_parameter("boulder",true)
	# The side facing +Z stays a broad flat place, with nothing but grit on it.
	var arc := Vector2(2.6,TAU+.5)
	_batch("BasaltBlocks",craggy(),basalt,_stones(34,0.0,3.0,19,38,Vector2(.35,1.25),.8,Vector3(1,.8,.9),arc),false,true)
	if not await _wait(): return
	_batch("Cinders",craggy(),basalt,_drifts(420,60,1.8,0.45,6.5,8,36,Vector2(.05,.17)),true)
	if not await _wait(): return
	_batch("HardyGrass",clump(),_grass("volcano",Color(.15,.17,.06),Color(.55,.45,.19)),_drifts(330,34,1.0,1.35,3.2,17,33,Vector2(.6,1.3),arc),true)
	load("res://scripts/island_wild_plants.gd").call("_prepare_meshes")
	_batch("HardyShrubs",load("res://scripts/island_wild_plants.gd").get("meshes")[2],null,_drifts(20,9,1.4,1.4,2.8,20,31,Vector2(.5,.85),arc),true)

func _winter() -> void:
	_batch("FrozenRock",craggy(),(island.get_node("BiomeTerrain") as MeshInstance3D).material_override,_stones(20,0.2,3.5,15,37,Vector2(.4,1.2),.8,Vector3(1.1,.6,1)),false,true)
	if not await _wait(): return
	_batch("FrostGrass",clump(),_grass("winter",Color(.19,.15,.08),Color(.60,.52,.36)),_drifts(380,48,0.8,0.8,3.6,9,33,Vector2(.6,1.1)),true)

func _spring() -> void:
	_batch("SpringFlowers",preload("res://scripts/flower_visual.gd").meadow_mesh(),null,_drifts(150,18,1.8,2.1,4.6,8,30,Vector2(.7,1.2)),true)
	if not await _wait(): return
	_batch("SpringGrass",clump(),_grass("spring",Color(.15,.34,.06),Color(.52,.68,.20)),_drifts(900,80,1.5,1.7,4.6,4,34,Vector2(.6,1.2)),true)
	_batch("MossStones",craggy(true),granite(),_stones(14,1.5,4.0,14,34,Vector2(.3,.8),.6,Vector3(1,.7,1)),false,true)

# -------------------------------------------------------------------- meshes

## Faceted for coral and ice; smooth, with moss on top, for granite boulders.
static func craggy(mossy: bool=false) -> ArrayMesh:
	var key := "boulder" if mossy else "craggy"
	if _meshes.has(key): return _meshes[key]
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 22
	sphere.rings = 12
	var arrays := sphere.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_smooth_group(0)
	for index in indices:
		var p := vertices[index].snapped(Vector3.ONE*.001)
		var wear := 1.0+sin(p.x*4.3+p.z*2.9)*.17+sin(p.y*5.7-p.x*3.1)*.12+sin(p.z*9.0+p.y*7.0)*.07
		# Broken ledges and clefts; the rock photo and its normals do the rest.
		wear -= pow(1.0-absf(sin(p.x*3.7-p.y*6.1+p.z*4.4)),4.0)*.13+pow(1.0-absf(sin(p.y*8.3+p.x*2.2)),6.0)*.07
		var moss := smoothstep(.45,.85,p.y+sin(p.x*7.0+p.z*5.0)*.18) if mossy else 0.0
		builder.set_color(Color.WHITE.lerp(Color(.42,.60,.20),moss))
		builder.set_uv(Vector2(p.x,p.z))
		builder.add_vertex(p*wear*Vector3(1.0,.78,.9))
	builder.index()
	builder.generate_normals()
	_meshes[key] = builder.commit()
	return _meshes[key]

static func granite() -> StandardMaterial3D:
	if _materials.has("granite"): return _materials.granite
	var material: StandardMaterial3D = coral_material().duplicate()
	material.albedo_color = Color(.62,.63,.60)
	material.uv1_scale = Vector3.ONE*.5
	material.vertex_color_use_as_albedo = true
	_materials.granite = material
	return material

## A clump of curved blades, rooted at zero, vertex colour black at the root.
static func clump() -> ArrayMesh:
	if _meshes.has("clump"): return _meshes.clump
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 11:
		var angle := blade*2.4
		var side := Vector3(cos(angle),0,sin(angle))
		var lean := Vector3(-sin(angle),0,cos(angle))
		var root := lean*(0.02+0.012*(blade%4))
		var tall := 0.22+0.05*(blade*3%5)
		for segment in 3:
			var a := segment/3.0
			var b := (segment+1)/3.0
			var pa := root+Vector3.UP*tall*a+lean*0.16*a*a
			var pb := root+Vector3.UP*tall*b+lean*0.16*b*b
			var wa := 0.014*(1.0-a*a)
			var wb := 0.014*(1.0-b*b)
			var points := [pa-side*wa,pb-side*wb,pa+side*wa,pa+side*wa,pb-side*wb,pb+side*wb]
			var rise := [a,b,a,a,b,b]
			for index in 6:
				builder.set_color(Color(rise[index],rise[index],rise[index]))
				builder.set_uv(Vector2(0.5,rise[index]))
				builder.add_vertex(points[index])
	builder.generate_normals()
	_meshes.clump = builder.commit()
	return _meshes.clump

## A squared-off tapered limb between two points, added to a builder.
static func _beam(builder: SurfaceTool,a: Vector3,b: Vector3,radius: float,taper: float=0.75,sides: int=6) -> void:
	var along := (b-a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < .9 else Vector3.RIGHT).normalized()
	var other := along.cross(side)
	builder.set_smooth_group(-1)
	for index in sides:
		var t := index*TAU/sides
		var u := (index+1)*TAU/sides
		var p := side*cos(t)+other*sin(t)
		var q := side*cos(u)+other*sin(u)
		for point: Vector3 in [a+p*radius,b+q*radius*taper,b+p*radius*taper,a+p*radius,a+q*radius,b+q*radius*taper,
				b,b+p*radius*taper,b+q*radius*taper,a,a+q*radius,a+p*radius]:
			builder.set_uv(Vector2(point.x+point.z,point.y))
			builder.add_vertex(point)

static func _log_mesh() -> ArrayMesh:
	if _meshes.has("log"): return _meshes.log
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine := [Vector3(-1.6,-.03,0),Vector3(-.6,0,.09),Vector3(.5,.01,-.04),Vector3(1.55,-.02,.07)]
	for index in 3:
		_beam(builder,spine[index],spine[index+1],.20-index*.035,.82,9)
	_beam(builder,Vector3(-.5,.05,.08),Vector3(-.05,.42,.52),.07,.35,6)
	_beam(builder,Vector3(.45,.04,-.03),Vector3(1.05,.22,-.55),.06,.3,6)
	_beam(builder,Vector3(-1.55,0,0),Vector3(-1.95,.20,-.28),.09,.4,6)
	builder.generate_normals()
	_meshes.log = builder.commit()
	return _meshes.log

static func _branch_coral() -> ArrayMesh:
	if _meshes.has("coral"): return _meshes.coral
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in 5:
		var angle := index*1.45
		var end := Vector3(cos(angle)*.19,.05+.035*(index%3),sin(angle)*.19)
		_beam(builder,Vector3(0,.015,0),end,.028,.55,5)
		_beam(builder,end*.6,end*.6+Vector3(cos(angle+1.1)*.1,.07,sin(angle+1.1)*.1),.017,.4,4)
	builder.generate_normals()
	_meshes.coral = builder.commit()
	return _meshes.coral

# ------------------------------------------------------------------ materials

static func _grass(key: String,root: Color,tip: Color) -> ShaderMaterial:
	if _materials.has(key): return _materials[key]
	var material := ShaderMaterial.new()
	material.shader = GRASS_SHADER
	material.set_shader_parameter("grass_color",root)
	material.set_shader_parameter("tip_color",tip)
	material.set_shader_parameter("dry_color",tip.lerp(Color(.55,.44,.22),.6))
	_materials[key] = material
	return material

static func _plain(key: String,colour: Color,rough: float) -> StandardMaterial3D:
	if _materials.has(key): return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = rough
	_materials[key] = material
	return material

## Pale, pitted limestone of old reef.
static func coral_material() -> StandardMaterial3D:
	if _materials.has("coral"): return _materials.coral
	var material := StandardMaterial3D.new()
	material.albedo_texture = preload("res://textures/island/rock_diff.jpg")
	material.albedo_color = Color(.80,.83,.82)
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE*.8
	material.normal_enabled = true
	material.normal_texture = preload("res://textures/island/rock_nor_gl.jpg")
	material.normal_scale = 1.3
	material.metallic_specular = .25
	material.rim_enabled = true;material.rim = .10;material.rim_tint = .3
	material.roughness = 0.94
	_materials.coral = material
	return material

## Sun-bleached grey driftwood.
static func _wood_material() -> StandardMaterial3D:
	if _materials.has("wood"): return _materials.wood
	var material := StandardMaterial3D.new()
	material.albedo_texture = preload("res://textures/foliage/bark_tone.png")
	material.albedo_color = Color(.47,.43,.37)
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(1.6,1.6,1.6)
	material.normal_enabled = true
	material.normal_texture = preload("res://textures/foliage/bark_normal.png")
	material.roughness = 0.92
	_materials.wood = material
	return material
