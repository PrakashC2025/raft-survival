extends Node3D
## Pits that suit powers, missiles and the arc cannon blow in open ground. They
## stay as long as the survivor is near or looking, and close later unseen. A pit
## with something built in it is never touched. Pooled; nothing is saved.
const DUG := preload("res://scripts/dug_ground.gd")
const COUNT := 24
const STAYS := 180.0
const CLOSES := 1.0
const SAND := Color(.66,.55,.38)
const EARTH := Color(.29,.22,.155)
static var _shape: ArrayMesh
var pits: Array[Dictionary] = []

func _ready() -> void:
	top_level = true
	for index in COUNT:
		var node := MeshInstance3D.new()
		node.mesh = _mesh()
		node.visible = false
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 90.0
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://shaders/blast_crater.gdshader")
		node.material_override = paint
		add_child(node)
		pits.append({"node":node,"paint":paint,"age":INF,"size":0.0,"id":index,"land":null})
	set_process(false)

## Unit crater: a flat inner disc (the shader digs it) and a thrown-up rim.
static func _mesh() -> ArrayMesh:
	if _shape!=null: return _shape
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[0.0,.035,1.0],[.66,.035,1.0],[.66,.035,0.0],[.78,.13,0.0],[.90,.055,0.0],[1.0,.02,0.0],[1.55,.012,0.0]]
	for band in [0,2,3,4,5]:
		for step in 32:
			var a := Vector2.from_angle(TAU*step/32.0);var b := Vector2.from_angle(TAU*(step+1)/32.0)
			var inner: Array = rings[band];var outer: Array = rings[band+1]
			var corners := [[a,inner],[a,outer],[b,outer],[a,inner],[b,outer],[b,inner]]
			for corner in corners:
				var way: Vector2 = corner[0];var ring: Array = corner[1]
				tool.set_color(Color(ring[2],0,0))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(Vector3(way.x*ring[0],ring[1],way.y*ring[0]))
	_shape = tool.commit()
	return _shape

## A hole dug by hand: grows with each scoop, never hot, never closed again.
func dig_on(at: Vector3, normal: Vector3, step: float) -> Dictionary:
	for pit in pits:
		if pit.node.visible and (pit.node as Node3D).global_position.distance_to(at)<float(pit.size)+.35:
			pit.size = minf(float(pit.size)+step,2.2);pit.kept = true;pit.age = 10.0
			_place(pit,(pit.node as Node3D).global_position,normal)
			return pit
	var pit := dig(at,normal,.34)
	if pit.is_empty(): return pit
	pit.kept = true;pit.age = 10.0
	_show(pit)
	return pit

## Returns the pit used, so a beam digging in one place deepens the same one.
func dig(at: Vector3, normal: Vector3, size: float) -> Dictionary:
	var pick := {}
	for pit in pits:
		if pit.age<STAYS+CLOSES and (pit.node as Node3D).global_position.distance_to(at)<maxf(pit.size,size)*.75:
			pit.size = minf(maxf(pit.size,size)+size*.10,maxf(5.2 if size>1.5 else 2.6,size))
			pit.age = 0.0
			_place(pit,(pit.node as Node3D).global_position,normal)
			return pit
		if not _used(pit) and (pick.is_empty() or (not pit.node.visible and pick.node.visible) or (pit.node.visible==pick.node.visible and pit.age>pick.age)): pick = pit
	if pick.is_empty(): return {}
	_shut(pick);pick.kept = false
	pick.size = size*randf_range(.92,1.10);pick.age = 0.0
	(pick.paint as ShaderMaterial).set_shader_parameter("soil",SAND if at.y<1.7 else EARTH)
	_place(pick,at,normal)
	return pick

func _place(pit: Dictionary, at: Vector3, normal: Vector3) -> void:
	var node := pit.node as Node3D
	var side := normal.cross(Vector3.FORWARD if absf(normal.z)<.9 else Vector3.RIGHT).normalized()
	node.global_transform = Transform3D(Basis(side,normal,side.cross(normal)).scaled_local(Vector3.ONE*float(pit.size)),at)
	_follow(pit)
	node.visible = true
	_dig_real(pit,at,up_side(normal))
	_show(pit)
	set_process(true)

static func up_side(normal: Vector3) -> bool: return normal.y>.6
## On an island's own ground the pit is no drawing but a hole one can walk into.
func _dig_real(pit: Dictionary, at: Vector3, level: bool) -> void:
	var land: Node3D = null
	if level and float(pit.size)>=DUG.LEAST and is_inside_tree():
		if is_instance_valid(pit.land) and pit.land!=null: land = pit.land
		else:
			var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.5,at-Vector3.UP*.8,1))
			if not hit.is_empty(): land = DUG.of(hit.collider as Node)
	if land!=null and not land.open(int(pit.id),at,float(pit.size)): land = null
	if land==null and is_instance_valid(pit.land) and pit.land!=null: pit.land.close(int(pit.id))
	pit.land = land
	(pit.node as MeshInstance3D).mesh = _mesh() if land==null else null
func _shut(pit: Dictionary) -> void:
	if is_instance_valid(pit.land) and pit.land!=null: pit.land.close(int(pit.id))
	pit.land = null
## The water somebody at `at` stands in, when it is a pit's own.
func water_at(at: Vector3, sea: float) -> float:
	for pit in pits: if pit.node.visible and is_instance_valid(pit.land) and pit.land!=null: return _lands(at,sea)
	return sea
func _lands(at: Vector3, sea: float) -> float:
	var out := sea;var seen := {}
	for pit in pits:
		if is_instance_valid(pit.land) and pit.land!=null and not seen.has(pit.land): seen[pit.land] = true;out = minf(out,pit.land.water_at(at,sea))
	return out
func lowered(at: Vector3) -> float:
	for pit in pits: if is_instance_valid(pit.land) and pit.land!=null and (pit.node as Node3D).global_position.distance_to(at)<float(pit.size)*1.4: return pit.land.lowered(at)
	return 0.0

const WAYS := 8
## Bends the rim over the real ground, so no slope or bump can bury the pit.
func _follow(pit: Dictionary) -> void:
	if not is_inside_tree() or float(pit.size)>=DUG.LEAST and is_instance_valid(pit.land) and pit.land!=null: return
	var node := pit.node as Node3D
	var near := PackedFloat32Array();var far := PackedFloat32Array()
	var space := get_world_3d().direct_space_state
	var up := node.global_basis.y.normalized();var size := float(pit.size)
	for ring in [[.62,near],[1.0,far]]:
		for index in WAYS:
			var way := Vector2.from_angle(TAU*index/WAYS)*float(ring[0])
			var at: Vector3 = node.to_global(Vector3(way.x,0,way.y))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at+up*.9,at-up*1.2,1))
			var lift := 0.0
			if not hit.is_empty() and not (hit.collider as Node).is_in_group("build_surface"): lift = clampf(((hit.position as Vector3)-at).dot(up)/size,-.6,.6)
			ring[1].append(lift)
	(pit.paint as ShaderMaterial).set_shader_parameter("near",near)
	(pit.paint as ShaderMaterial).set_shader_parameter("far",far)

func _show(pit: Dictionary) -> void:
	var paint := pit.paint as ShaderMaterial
	paint.set_shader_parameter("open",1.0-smoothstep(STAYS,STAYS+CLOSES,pit.age))
	paint.set_shader_parameter("hot",1.0-smoothstep(0.0,2.2,pit.age))
	if is_instance_valid(pit.land) and pit.land!=null and pit.age<4.0: pit.land.paint(int(pit.id),1.0-smoothstep(0.0,2.2,pit.age),(pit.node as Node3D).global_position.y<1.7)

## Only a pit the survivor has walked away from, or has behind them, may close.
func _unseen(pit: Dictionary) -> bool:
	if pit.age<STAYS: return true
	var camera := get_viewport().get_camera_3d()
	if camera==null: return true
	var to: Vector3 = (pit.node as Node3D).global_position-camera.global_position
	return to.length()>45.0 or (to.length()>14.0 and (-camera.global_basis.z).dot(to.normalized())<-.1)

## Anything built on or in it makes the pit the player's own.
func _used(pit: Dictionary) -> bool:
	if pit.get("kept",false): return true
	if not pit.node.visible: return false
	for group in ["build_surface","homestead","ground_plot","campfire"]:
		for piece in get_tree().get_nodes_in_group(group):
			if piece is Node3D and piece.global_position.distance_to(pit.node.global_position)<float(pit.size)+1.6: pit.kept = true;return true
	return false

func open_count() -> int: return pits.filter(func(pit: Dictionary) -> bool: return pit.node.visible).size()

func _process(delta: float) -> void:
	var any := false
	for pit in pits:
		if not pit.node.visible: continue
		pit.age = minf(pit.age+delta,STAYS) if not _unseen(pit) or _used(pit) else pit.age+delta
		if pit.age>=STAYS+CLOSES: pit.node.visible = false;_shut(pit);continue
		any = true
		_show(pit)
	if not any: set_process(false)
