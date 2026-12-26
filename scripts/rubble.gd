extends Node3D
## Broken stone: pieces that fly from the blow, fall, bounce, roll to rest and
## later sink away, with the dust and grit that come with them. One pooled
## MultiMesh draws every piece, so a shattered boulder costs one draw call.
const COUNT := 72
const REST := 16.0
const CONTACT := preload("res://scripts/contact_audio.gd")
var effects: Node3D
var pieces: Array[Dictionary] = []
var _draw: MultiMeshInstance3D
var _next := 0
var _heard := 0.0
static var _shape: ArrayMesh
static var _paint: StandardMaterial3D

## A split stone: a cube pushed toward a ball, chipped, with hard faces.
static func _chunk() -> ArrayMesh:
	if _shape!=null: return _shape
	var noise := FastNoiseLite.new();noise.seed = 9;noise.frequency = 1.1
	var box := BoxMesh.new();box.size = Vector3.ONE;box.subdivide_width = 2;box.subdivide_height = 2;box.subdivide_depth = 2
	var arrays := box.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tool := SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES);tool.set_smooth_group(-1)
	for index in arrays[Mesh.ARRAY_INDEX]:
		var p: Vector3 = points[index]
		p = p.lerp(p.normalized()*.55,.55)
		tool.add_vertex(p*(1.0+noise.get_noise_3dv(p*3.0)*.55)*Vector3(1.0,.78,.88))
	tool.generate_normals();_shape = tool.commit()
	return _shape

func _ready() -> void:
	top_level = true;add_to_group("lies_on_ground")
	if _paint==null:
		_paint = StandardMaterial3D.new()
		_paint.albedo_texture = preload("res://textures/island/rock_diff.jpg");_paint.albedo_color = Color(.70,.66,.60)
		_paint.normal_enabled = true;_paint.normal_texture = preload("res://textures/island/rock_nor_gl.jpg")
		_paint.vertex_color_use_as_albedo = true;_paint.uv1_triplanar = true;_paint.uv1_scale = Vector3.ONE*.7;_paint.roughness = .95
	var pool := MultiMesh.new();pool.transform_format = MultiMesh.TRANSFORM_3D;pool.use_colors = true;pool.mesh = _chunk();pool.instance_count = COUNT
	for index in COUNT:
		pool.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
		pool.set_instance_color(index,Color.WHITE)
		pieces.append({"live":false})
	_draw = MultiMeshInstance3D.new();_draw.multimesh = pool;_draw.material_override = _paint
	_draw.custom_aabb = AABB(Vector3.ONE*-40000,Vector3.ONE*80000)
	_draw.visible = false
	add_child(_draw)
	set_physics_process(false)

## `radius` is the size of what broke, `power` the speed of its pieces.
func shatter(at: Vector3, radius: float, from: Vector3, power: float, count: int) -> void:
	var push := (at-from);push.y = 0;push = push.normalized()
	for unused in count:
		var way := Vector3(randfn(0,1),randfn(.25,.8),randfn(0,1)).normalized()
		var size := radius*(randf_range(.50,.85) if unused%3==0 else randf_range(.16,.36))
		_throw(at+way*radius*randf_range(.15,.7),(way*randf_range(.35,1.0)+push*.55+Vector3.UP*.35)*power/(.6+size*1.6),size)
	_powder(at,radius)

## Splinters off a stone that holds.
func chip(at: Vector3, normal: Vector3, count: int, power: float) -> void:
	for unused in count: _throw(at+normal*.06,(normal+Vector3(randfn(0,.5),randfn(.2,.4),randfn(0,.5)))*power*randf_range(.6,1.2),randf_range(.05,.13))

func _powder(at: Vector3, radius: float) -> void:
	if effects==null: return
	for step in 3: effects.dust(at+Vector3(randfn(0,.5),.3*step,randfn(0,.5))*radius,(1.6+.5*step)*radius)
	if effects.surfaces!=null: effects.surfaces.sand(at,Vector3.UP,1300.0*radius,Color(.50,.47,.43),false)

## Lumps of earth or sand that a blast tears out of the ground.
func clods(at: Vector3, normal: Vector3, count: int, power: float, sandy: bool) -> void:
	for index in count:
		var way := Vector2.from_angle(TAU*index/count+randf()*.5)
		var out := (normal*randf_range(.9,1.5)+Vector3(way.x,0,way.y)*randf_range(.35,.9)).normalized()
		_throw(at+normal*.25+Vector3(way.x,0,way.y)*randf_range(.2,.9),out*power*randf_range(.7,1.35),randf_range(.12,.42),Color(.78,.70,.56) if sandy else Color(.50,.39,.29))

func _throw(at: Vector3, motion: Vector3, size: float, tint: Color = Color.WHITE) -> void:
	var entry := pieces[_next]
	entry.index = _next;_next = (_next+1)%COUNT
	_draw.multimesh.set_instance_color(entry.index,tint)
	entry.live = true;entry.at = at;entry.motion = motion;entry.size = size;entry.rest = 0.0;entry.age = 0.0
	entry.turn = Basis.from_euler(Vector3(randf(),randf(),randf())*TAU)
	entry.spin = Vector3(randfn(0,1),randfn(0,1),randfn(0,1)).normalized();entry.rate = motion.length()/maxf(.15,size)*.6
	_draw.visible = true
	set_physics_process(true)

## The ground went away under stones that lay there: they roll on into the pit.
func wake(at: Vector3, reach: float) -> void:
	for entry in pieces:
		if not entry.live or entry.rest<=0.0 or entry.rest>=REST or Vector2(entry.at.x-at.x,entry.at.z-at.z).length()>reach: continue
		entry.rest = 0.0;entry.age = 0.0;entry.motion = Vector3(at.x-entry.at.x,0,at.z-entry.at.z)*.5;set_physics_process(true)
func moving() -> int: return pieces.filter(func(entry: Dictionary) -> bool: return entry.live and entry.rest<=0.0).size()
func lying() -> int: return pieces.filter(func(entry: Dictionary) -> bool: return entry.live).size()

func _physics_process(delta: float) -> void:
	var any := false
	_heard -= delta
	var space := get_world_3d().direct_space_state
	var sea := get_tree().get_first_node_in_group("ocean")
	for entry in pieces:
		if not entry.live: continue
		any = true
		entry.age += delta
		if entry.rest>0.0:
			entry.rest += delta
			if entry.rest<REST: continue
			entry.at.y -= delta*.25
			if entry.rest>REST+2.5: entry.live = false;entry.size = 0.0
			_place(entry);continue
		var under: bool = sea!=null and entry.at.y<1.5 and entry.at.y<float(sea.call("get_height",entry.at))
		if under and not entry.get("wet",false) and effects!=null and entry.size>.16: effects.surfaces.splash(entry.at,entry.motion,entry.size*.5,false)
		entry.wet = under
		entry.motion += Vector3.DOWN*(9.81 if not under else 5.0)*delta
		if under: entry.motion *= exp(-2.6*delta)
		var next: Vector3 = entry.at+entry.motion*delta
		var foot: float = entry.size*.36
		var way: Vector3 = entry.motion.normalized()
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(entry.at,next+way*foot,1))
		if not hit.is_empty():
			var speed: float = entry.motion.length()
			var normal: Vector3 = hit.normal
			next = hit.position+normal*foot
			# Stone keeps about a third of its speed off hard ground and rolls on.
			var into: Vector3 = normal*entry.motion.dot(normal)
			entry.motion = (entry.motion-into)*.52-into*.28
			entry.spin = normal.cross(entry.motion).normalized() if entry.motion.length()>.2 else entry.spin
			entry.rate = entry.motion.length()/maxf(foot,.04)
			if speed>2.5 and entry.size>.14 and _heard<=0.0 and effects!=null and is_instance_valid(effects.player):
				_heard = .07
				effects.player.call("play_world_sfx",CONTACT.pick("stone"),clampf(-20.0+speed+entry.size*10.0,-20.0,-5.0),next)
			if normal.y>.5 and entry.motion.length()<1.1 or entry.age>3.5 and normal.y>.1: entry.rest = delta
		if entry.age>9.0 or under and entry.age>4.5 and entry.motion.length()<2.4: entry.rest = delta
		entry.at = next
		if entry.rest<=0.0: entry.turn = Basis(entry.spin,minf(entry.rate,22.0)*delta)*entry.turn
		_place(entry)
	if not any: _draw.visible = false;set_physics_process(false)

func _place(entry: Dictionary) -> void:
	_draw.multimesh.set_instance_transform(entry.index,Transform3D((entry.turn as Basis).orthonormalized().scaled(Vector3.ONE*maxf(entry.size,0.0)),entry.at))
