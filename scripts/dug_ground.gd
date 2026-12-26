extends Node3D
## Real pits in the ground of one island. Where a blast digs, the drawn cells of
## the terrain and their collision are taken out and finer ones with the bowl in
## them are put there: he walks down into it, stones roll in, and near the sea
## the water seeps in until it stands as high as outside. blast_craters.gd says
## where; the new ground is worked out on another thread.
const FINE := 5                      # new squares along one old one
const BLOCK := 8                     # old squares along one piece of the collision
const SHARE := .84                   # bowl radius in pit sizes
const EDGE := 1.32                   # the thrown-up rim ends here, in bowl radii
const LEAST := .75                   # smaller pits stay a drawing on the ground
static var _soil: Shader
var island: Node3D
var terrain: MeshInstance3D
var body: StaticBody3D
var grid := 0
var radius := 0.0
var heights := PackedFloat32Array()
var pits: Array[Dictionary] = []     # {"id","at","r","deep","node","shape","cells","level","hot","dirty","task"}
var owner_of := {}                   # old square -> id of the pit that draws it
var _blocks: Array[CollisionShape3D] = []
var _whole: CollisionShape3D
var _next := 0
var _tick := 0.0

static func depth_of(size: float) -> float: return minf(size*.36,1.75)

## The digger of the island this ground belongs to, or null (a floor, the sea bed).
static func of(ground: Node) -> Node3D:
	if ground==null or not ground.is_in_group("island_ground"): return null
	var land := ground.get_parent() as Node3D
	if land==null: return null
	var there := land.get_node_or_null("DugGround")
	if there!=null: return there as Node3D
	var mesh := land.get_node_or_null("HomeTerrain" if ground.name=="HomeGround" else "BiomeTerrain") as MeshInstance3D
	if mesh==null or not mesh.mesh.has_meta("heights"): return null
	var made: Node3D = load("res://scripts/dug_ground.gd").new()
	made.name = "DugGround";made.island = land;made.terrain = mesh;made.body = ground
	made.heights = mesh.mesh.get_meta("heights");made.grid = int(sqrt(made.heights.size()))-1;made.radius = mesh.mesh.get_meta("radius")
	land.add_child(made)
	return made

## In pieces, one a frame, before anything is dug: a blast then changes only the
## piece it hits and not the collision of the whole island.
func _ready() -> void:
	_whole = body.get_node("CollisionShape3D")
	for z in range(0,grid,BLOCK):
		for x in range(0,grid,BLOCK):
			var node := CollisionShape3D.new();node.name = "Piece%d_%d"%[x,z];node.disabled = true;node.shape = ConcavePolygonShape3D.new()
			node.set_meta("from",Vector2i(x,z));body.add_child(node);_blocks.append(node)
	set_process(true)
var _filled := 0
func _fill(all: bool) -> void:
	while _filled<_blocks.size():
		_cut(_blocks[_filled]);_filled += 1
		if not all: break
	if _filled==_blocks.size() and not _whole.disabled:
		for node in _blocks: node.disabled = false
		_whole.disabled = true
func _cut(node: CollisionShape3D) -> void:
	var from: Vector2i = node.get_meta("from");var faces := PackedVector3Array()
	for z in range(from.y,mini(from.y+BLOCK,grid)):
		for x in range(from.x,mini(from.x+BLOCK,grid)):
			if owner_of.has(z*grid+x): continue
			var a := _corner(x,z);var b := _corner(x+1,z);var c := _corner(x,z+1);var d := _corner(x+1,z+1)
			faces.append_array(PackedVector3Array([a,b,c,b,d,c]))
	(node.shape as ConcavePolygonShape3D).set_faces(faces)
func _corner(x: int, z: int) -> Vector3:
	return Vector3((float(x)/grid*2.0-1.0)*radius,heights[z*(grid+1)+x],(float(z)/grid*2.0-1.0)*radius)

func _find(id: int) -> Dictionary:
	for pit in pits: if pit.id==id: return pit
	return {}

## Opens pit `id` or makes it bigger. False when this place cannot be dug.
func open(id: int, at: Vector3, size: float) -> bool:
	if size<LEAST: return false
	var spot := island.to_local(at);var middle := Vector2(spot.x,spot.z)
	if absf(middle.x)>radius-2.0 or absf(middle.y)>radius-2.0: return false
	var pit := _find(id)
	if pit.is_empty(): pit = {"id":id,"node":null,"shape":null,"cells":[],"level":-INF,"task":-1,"water":null,"wait":0.0};pits.append(pit)
	pit.at = middle;pit.r = size*SHARE;pit.deep = depth_of(size);pit.dirty = true
	pit.floor = ground_at(middle)-float(pit.deep)
	if pit.level==-INF: pit.level = float(pit.floor)-.05
	_claim();return true

## Every old square has one pit that draws it, so no two lie over each other. A
## pit whose squares or neighbours changed is worked out again.
func _claim() -> void:
	owner_of = {}
	var step := radius*2.0/grid
	for pit in pits:
		var had: Array = pit.cells;pit.cells = []
		var reach: float = float(pit.r)*EDGE+.02;var from: Vector2 = (pit.at-Vector2.ONE*reach+Vector2.ONE*radius)/step;var to: Vector2 = (pit.at+Vector2.ONE*reach+Vector2.ONE*radius)/step
		for z in range(maxi(0,int(from.y)),mini(grid-1,int(to.y))+1):
			for x in range(maxi(0,int(from.x)),mini(grid-1,int(to.x))+1):
				var low := Vector2(x,z)*step-Vector2.ONE*radius
				if (pit.at as Vector2).distance_to((pit.at as Vector2).clamp(low,low+Vector2.ONE*step))>reach: continue
				var cell := z*grid+x
				if owner_of.has(cell):
					if pit.dirty: _find(owner_of[cell]).dirty = true
				else: owner_of[cell] = pit.id;pit.cells.append(cell)
		if had!=pit.cells: pit.dirty = true

func close(id: int) -> void:
	var pit := _find(id)
	if pit.is_empty(): return
	if pit.task>=0: WorkerThreadPool.wait_for_task_completion(pit.task)
	pits.erase(pit)
	for other in pits: if pit.at.distance_to(other.at)<(float(pit.r)+float(other.r))*EDGE+radius*4.0/grid: other.dirty = true
	_claim();_swap()
	for key in ["node","shape","water"]: if pit[key]!=null: pit[key].queue_free()

## Shows and hides the old squares, and mends their collision.
var _hidden := {}
func _swap() -> void:
	var ready_cells := {}
	for pit in pits:
		if pit.node!=null: for cell in pit.get("shown",[]): ready_cells[cell] = true
	var blocks := {};var rid := terrain.mesh.get_rid()
	for list in [[ready_cells,_hidden,true],[_hidden,ready_cells,false]]:
		for cell: int in list[0]:
			if list[1].has(cell): continue
			@warning_ignore("integer_division")
			var x := cell%grid;var z := cell/grid;var i := z*(grid+1)+x;var row := PackedByteArray();row.resize(12)
			if not list[2]: for k in 6: row.encode_u16(k*2,[i,i+1,i+grid+1,i+1,i+grid+2,i+grid+1][k])
			RenderingServer.mesh_surface_update_index_region(rid,0,cell*12,row)
			@warning_ignore("integer_division")
			blocks[z/BLOCK*ceili(float(grid)/BLOCK)+x/BLOCK] = true
	_hidden = ready_cells
	_fill(true)
	var kept := owner_of;owner_of = ready_cells        # only what is already replaced is cut out
	for index in blocks: _cut(_blocks[index])
	owner_of = kept
	for lawn in get_tree().get_nodes_in_group("near_grass"): if lawn.get("island")==island: lawn._refill()
	_seat_stones()
	# What lay there falls after the ground.
	for pit in pits:
		if pit.node==null or pit.get("told",0.0)>=float(pit.r): continue
		pit.told = float(pit.r)
		var at := island.to_global(Vector3(pit.at.x,pit.floor,pit.at.y));var reach: float = float(pit.r)*EDGE
		get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED,"lies_on_ground","wake",at,reach)
		var ball := SphereShape3D.new();ball.radius = reach+.5;var ask := PhysicsShapeQueryParameters3D.new();ask.shape = ball;ask.transform.origin = at;ask.collision_mask = 0xffffffff
		for hit in get_world_3d().direct_space_state.intersect_shape(ask,32): if hit.collider is RigidBody3D: hit.collider.sleeping = false

## Height of the old ground there, on its own triangles.
func ground_at(at: Vector2) -> float: return _surface(at,heights,grid,radius)
static func _surface(at: Vector2, tall: PackedFloat32Array, cells: int, half: float) -> float:
	var place := (at/(half*2.0)+Vector2.ONE*.5)*cells
	var x := clampi(int(place.x),0,cells-1);var y := clampi(int(place.y),0,cells-1);var f := place-Vector2(x,y);var i := y*(cells+1)+x
	if f.x+f.y<=1.0: return tall[i]+(tall[i+1]-tall[i])*f.x+(tall[i+cells+1]-tall[i])*f.y
	return tall[i+cells+2]+(tall[i+cells+1]-tall[i+cells+2])*(1.0-f.x)+(tall[i+1]-tall[i+cells+2])*(1.0-f.y)

## How far the ground is moved there: x = metres (down is minus), y = how bare it is.
static func _moved(at: Vector2, list: Array) -> Vector2:
	var down := 0.0;var rim := 0.0;var bare := 0.0
	for pit: Array in list:
		var off: float = at.distance_to(pit[0])/float(pit[1])
		if off>=EDGE: continue
		if off<1.0: down = maxf(down,float(pit[2])*(1.0-off*off)*(1.0-off*off))       # never too steep to walk out
		# Lumpy: thrown-up earth is never a smooth ring.
		var lump := .75+.25*sin(at.x*5.1+at.y*2.3)*sin(at.y*4.3-at.x*1.7)
		rim = maxf(rim,float(pit[2])*.14*lump*sin(clampf((off-.80)/(EDGE-.80),0.0,1.0)*PI))
		bare = maxf(bare,1.0-smoothstep(.95,EDGE,off))
	return Vector2(rim*(1.0-smoothstep(0.0,.25,down))-down,bare)

## Pure numbers, on another thread.
static func _build(out: Dictionary, cells: Array, tall: PackedFloat32Array, count: int, half: float, list: Array) -> void:
	var points := PackedVector3Array();var normals := PackedVector3Array();var paint := PackedColorArray();var uv := PackedVector2Array();var index := PackedInt32Array();var faces := PackedVector3Array()
	var step := half*2.0/count;var small := step/FINE;var row := FINE+1
	for cell: int in cells:
		@warning_ignore("integer_division")
		var low := Vector2(cell%count,cell/count)*step-Vector2.ONE*half;var first := points.size()
		for z in row:
			for x in row:
				var at := low+Vector2(x,z)*small;var move := _moved(at,list);var y := _surface(at,tall,count,half)+move.x
				points.append(Vector3(at.x,y,at.y));paint.append(Color(1,1,1,move.y));uv.append(at*.1)
				var dx := _surface(at+Vector2(.12,0),tall,count,half)+_moved(at+Vector2(.12,0),list).x-y;var dz := _surface(at+Vector2(0,.12),tall,count,half)+_moved(at+Vector2(0,.12),list).x-y
				normals.append(Vector3(-dx,.12,-dz).normalized())
		for z in FINE:
			for x in FINE:
				var i := first+z*row+x
				for k in [i,i+1,i+row,i+1,i+row+1,i+row]: index.append(k);faces.append(points[k])
	var arrays := [];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points;arrays[Mesh.ARRAY_NORMAL] = normals;arrays[Mesh.ARRAY_COLOR] = paint;arrays[Mesh.ARRAY_TEX_UV] = uv;arrays[Mesh.ARRAY_INDEX] = index
	out.arrays = arrays;out.faces = faces

func _start(pit: Dictionary) -> void:
	pit.dirty = false;pit.made = {};pit.asked = (pit.cells as Array).duplicate()
	var list := [];for other in pits: if pit.at.distance_to(other.at)<(float(pit.r)+float(other.r))*EDGE+radius*6.0/grid: list.append([other.at,other.r,other.deep])
	pit.task = WorkerThreadPool.add_task(_build.bind(pit.made,pit.asked,heights,grid,radius,list),true,"A pit in the ground")
func _finish(pit: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(pit.task);pit.task = -1
	if (pit.asked as Array).is_empty():
		for key in ["node","shape"]: if pit[key]!=null: pit[key].queue_free();pit[key] = null
		pit.shown = [];return
	var mesh := ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,pit.made.arrays)
	if pit.node==null:
		var node := MeshInstance3D.new();node.material_override = terrain.material_override;node.material_overlay = _coat();node.visibility_range_end = terrain.visibility_range_end
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.add_to_group("no_collision");add_child(node);pit.node = node
		var shape := CollisionShape3D.new();shape.shape = ConcavePolygonShape3D.new();body.add_child(shape);pit.shape = shape
	pit.node.mesh = mesh;(pit.shape.shape as ConcavePolygonShape3D).set_faces(pit.made.faces);pit.shown = pit.asked;pit.made = {}
static func _coat() -> ShaderMaterial:
	if _soil==null: _soil = preload("res://shaders/dug_soil.gdshader")
	var out := ShaderMaterial.new();out.shader = _soil;return out

## Everything that is asked for, at once: for tests and before a picture.
func settle() -> void:
	_fill(true)
	for pit in pits:
		if pit.task>=0: _finish(pit)
	for pit in pits: if pit.dirty: _start(pit);_finish(pit)
	_swap()

func _process(delta: float) -> void:
	if not _whole.disabled: for turn in 3: _fill(false)
	var fresh := false
	for pit in pits:
		pit.wait = float(pit.wait)-delta
		if pit.task>=0:
			if WorkerThreadPool.is_task_completed(pit.task): _finish(pit);fresh = true
		elif pit.dirty and pit.wait<=0.0: pit.wait = .16;_start(pit)      # a beam digs all the time
	# Neighbours change hands together, so no square is missing for a moment.
	# The first time that waits until the whole ground is in pieces.
	_owed = _owed or fresh
	if _owed and _whole.disabled: _owed = false;_swap()
	_tick -= delta
	if _tick<=0.0: _tick = .05;_seep(.05)

func paint(id: int, hot: float, sandy: bool) -> void:
	var pit := _find(id)
	if pit.is_empty() or pit.node==null: return
	var coat := pit.node.material_overlay as ShaderMaterial
	coat.set_shader_parameter("hot",hot);coat.set_shader_parameter("soil",Color(.60,.50,.35) if sandy else Color(.29,.22,.155))

# ------------------------------------------------------------ water comes in
## Sand lets the sea through: a pit that is deeper than the sea fills, slowly
## inland, quickly next to the surf, and at once where the sea runs over its rim.
func _seep(delta: float) -> void:
	var ocean := get_tree().get_first_node_in_group("ocean") as Node3D
	if ocean==null: return
	var dry := []
	for pit in pits:
		var world: Vector3 = island.to_global(Vector3(pit.at.x,0,pit.at.y));var sea: float = float(ocean.call("get_height",world))-island.global_position.y
		if float(pit.floor)>=sea-.06: continue
		if pit.node==null: continue
		var beach := INF
		for turn in 8: beach = minf(beach,ground_at(pit.at+Vector2.from_angle(TAU*turn/8.0)*float(pit.r)*1.5))
		var speed := .5 if beach<sea+.02 else .11 if beach<sea+.6 else .045          # metres a second at first
		var gap: float = sea-float(pit.level)
		pit.level = minf(sea,float(pit.level)+maxf(speed*clampf(gap/.8,.12,1.0),.006)*delta) if gap>0.0 else maxf(sea,float(pit.level)-.06*delta)
		# The calm water of the pit is its own: the waves outside never run through it.
		dry.append(Vector4(world.x,world.z,float(pit.r)*1.02,0))
		_show_water(pit)
	if dry.size()!=_dry_sent or not dry.is_empty():
		_dry_sent = dry.size();ocean.call("keep_out",self,dry)
var _dry_sent := 0
var _owed := false
func _show_water(pit: Dictionary) -> void:
	var deep: float = pit.level-float(pit.floor)
	if pit.water==null:
		var disc := MeshInstance3D.new();var flat := CylinderMesh.new();flat.top_radius = 1.0;flat.bottom_radius = 1.0;flat.height = .002;flat.radial_segments = 28;flat.rings = 0;flat.cap_bottom = false;disc.mesh = flat
		disc.material_override = water_paint();disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;disc.visibility_range_end = 90.0;add_child(disc);pit.water = disc
	pit.water.visible = deep>.01
	# As wide as the bowl is at that height.
	var wide: float = float(pit.r)*sqrt(1.0-sqrt(clampf(1.0-deep/float(pit.deep),0.0,1.0)))*1.03
	pit.water.transform = Transform3D(Basis.from_scale(Vector3(maxf(wide,.01),1,maxf(wide,.01))),Vector3(pit.at.x,pit.level,pit.at.y))
static var _water: StandardMaterial3D
static func water_paint() -> StandardMaterial3D:
	if _water==null:
		_water = StandardMaterial3D.new();_water.albedo_color = Color(.05,.30,.33,.62);_water.disable_receive_shadows = true;_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;_water.roughness = .16;_water.metallic_specular = .35
	return _water

## Height of the water for somebody at `at` (world): the pit's own while he is in it.
func water_at(at: Vector3, sea: float) -> float:
	var spot := island.to_local(at)
	for pit in pits:
		if pit.node!=null and pit.at.distance_to(Vector2(spot.x,spot.z))<float(pit.r) and spot.y<ground_at(Vector2(spot.x,spot.z))+.15: return minf(sea,float(pit.level)+island.global_position.y)
	return sea
## How deep it was dug at `at`, for a saved place that must stand on whole ground.
func lowered(at: Vector3) -> float:
	var spot := island.to_local(at);var list := []
	for pit in pits: list.append([pit.at,pit.r,pit.deep])
	return maxf(0.0,-_moved(Vector2(spot.x,spot.z),list).x)
func bare(at: Vector3) -> bool:
	if pits.is_empty(): return false
	var spot := island.to_local(at)
	for pit in pits: if pit.at.distance_to(Vector2(spot.x,spot.z))<float(pit.r)*1.2: return true
	return false

## Boulders sink with the ground they stand on, and come up again with it.
var _sunk := {}                      # "batch/index" -> how far
var _solid := {}                     # the same -> its collision
func _seat_stones() -> void:
	for batch in get_tree().get_nodes_in_group("ground_stones"):
		if not island.is_ancestor_of(batch): continue
		var stones: Array = batch.get_meta("stones")
		for index in stones.size():
			var stone: Transform3D = stones[index];var key := "%s/%d"%[batch.get_path(),index];var down := 0.0
			var world: Vector3 = batch.to_global(stone.origin)
			for pit in pits:
				if pit.node!=null and pit.at.distance_to(Vector2(island.to_local(world).x,island.to_local(world).z))<float(pit.r)*EDGE: down = lowered(world);break
			if is_equal_approx(down,float(_sunk.get(key,0.0))): continue
			if not _solid.has(key):
				_solid[key] = null
				for body_of in batch.get_parent().find_children("*","CollisionShape3D",true,false):
					if body_of.global_position.distance_to(world)<.12: _solid[key] = body_of;break
			var solid: CollisionShape3D = _solid[key]
			if solid!=null and solid.disabled: continue          # it was broken before
			_sunk[key] = down;var tween := create_tween()
			var from: float = batch.multimesh.get_instance_transform(index).origin.y;if DisplayServer.get_name()=="headless": from = stone.origin.y
			if solid!=null: solid.global_position = world+Vector3.DOWN*down
			tween.tween_method(func(y: float) -> void: batch.multimesh.set_instance_transform(index,Transform3D(stone.basis,Vector3(stone.origin.x,y,stone.origin.z))),from,stone.origin.y-down,.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
func _exit_tree() -> void:
	for pit in pits: if int(pit.task)>=0: WorkerThreadPool.wait_for_task_completion(pit.task);pit.task = -1
	for cell: int in _hidden:                    # the mesh is shared with the next game
		@warning_ignore("integer_division")
		var i := cell/grid*(grid+1)+cell%grid;var row := PackedByteArray();row.resize(12)
		for k in 6: row.encode_u16(k*2,[i,i+1,i+grid+1,i+1,i+grid+2,i+grid+1][k])
		RenderingServer.mesh_surface_update_index_region(terrain.mesh.get_rid(),0,cell*12,row)
	_hidden = {}
