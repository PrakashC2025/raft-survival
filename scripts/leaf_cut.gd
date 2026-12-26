extends Node
## Whatever part of a tree the sword really passes through comes off there: a
## palm frond, a banana leaf, a twig, a whole limb with all that grows on it, or
## the top of a trunk. The model is read once on a worker (what hangs on what),
## the cut is worked out on a worker, and the loose part falls (cut_piece.gd).
## Low on a trunk the tree itself is felled instead (shake_tree).
const READER := preload("res://scripts/mesh_reader.gd")
const PIECE := preload("res://scripts/cut_piece.gd")
const NEAR := 12.0                   # trees this near are read while the blade is out
const HIGH := .45                    # above this share of its height a trunk is topped, not felled
const THICK := .32                   # metres; more than this no single stroke goes through
const REGROW := 600.0                # seconds, and only while nobody is near
const MOST := 12                     # pieces of one stroke
static var _known := {}              # model key -> analysis, shared by equal trees
static var _busy := {}               # model key -> worker task
var player: Node3D
var _tick := 0.0
var _read_ahead := {}
var _trees := {}                     # look id -> {"look","state","job","queue","parts","since"}

func _ready() -> void: add_to_group("leaf_cut")

# ------------------------------------------------------------ which trees
## Every standing tree model near `at`: [look, foot height].
func looks_near(at: Vector3, reach: float) -> Array:
	var out := []
	for tree in get_tree().get_nodes_in_group("biome_resource"):
		if tree.required_tool=="Axe" and tree.health>0 and tree.growth>=1.0 and is_instance_valid(tree.visual) and _flat(tree.global_position,at)<reach: out.append(tree.visual)
	for garden in get_tree().get_nodes_in_group("island_wild_plants"):
		if _flat(garden.global_position,at)>float(garden.radius)+reach+12.0: continue
		for index in garden.records.size():
			var entry: Dictionary = garden.records[index]
			if int(entry.kind)>=2 or float(entry.growth)<1.0 or _flat(garden.to_global(entry.at),at)>reach: continue
			var look: Node3D = garden.own_look(index)
			if look!=null: out.append(look)
	for plant in get_tree().get_nodes_in_group("plant"):
		if _flat(plant.global_position,at)<reach and is_instance_valid(plant.get("_container")) and plant._container.is_visible_in_tree(): out.append(plant._container)
	for bush in get_tree().get_nodes_in_group("wild_bush"): if _flat(bush.global_position,at)<reach: out.append(bush)
	return out
static func _flat(a: Vector3, b: Vector3) -> float: return Vector2(a.x-b.x,a.z-b.z).length()

static func _wooden(part: MeshInstance3D, surface: int) -> bool:
	for word in ["Trunk","Bark","Stem","PropRoots"]: if word in part.name: return true
	if part.mesh is CylinderMesh: return true
	var paint := part.get_active_material(surface)
	if paint==null: return false
	if "Bark" in paint.resource_name: return true
	return paint is ShaderMaterial and paint.shader!=null and "bark" in paint.shader.resource_path

## The drawn parts of a model, one entry for each surface.
static func gather(look: Node3D) -> Array:
	var out := [];var into := look.global_transform.affine_inverse();var all := look.find_children("*","MeshInstance3D",true,false)
	if look is MeshInstance3D: all.push_front(look)
	for part: MeshInstance3D in all:
		if part.mesh==null or not part.visible or str(part.name)=="leafs_shade" or part.is_queued_for_deletion(): continue
		var holder: Node = part.get_parent()
		if holder!=null and (holder.name=="TreeFruit" or "Bunch" in str(holder.name)): continue
		if str(part.name).begins_with("Crack") or part.name=="CutFace": continue
		for surface in part.mesh.get_surface_count():
			out.append({"node":part,"surface":surface,"turn":into*part.global_transform,"mesh":part.mesh,"name":str(part.name),"wood":_wooden(part,surface),"crown":part.name=="leafs","far":part.name=="leafs_far","paint":part.get_active_material(surface)})
	return out
static func _key(parts: Array) -> String:
	var key := ""
	for part in parts: key += "%d/%d/%s;"%[part.mesh.get_instance_id(),part.surface,str((part.turn as Transform3D).origin.snapped(Vector3.ONE*.01))]
	return key

func _process(delta: float) -> void:
	_tick -= delta
	if _tick<=0.0:
		_tick = .4
		if player.get_node("PowerSword").held():
			for look in looks_near(player.global_position,NEAR): _know(look)
		elif bool(player.restoration_complete):
			# Palm crowns have thousands of leaflets: read quietly beforehand.
			_tick = 3.0
			for crown in get_tree().get_nodes_in_group("palm_crown"):
				if crown.name!="leafs" or _read_ahead.has(crown.mesh) or not crown.is_visible_in_tree(): continue
				var up: Node = crown
				while up!=null and not up.is_in_group("plant") and not str(up.name).begins_with("Palm"): up = up.get_parent()
				_read_ahead[crown.mesh] = true
				var look: Node3D = up.get("_container") if up!=null and up.is_in_group("plant") else up as Node3D
				if look!=null: _know(look)
				break
		_grow_back()
	for id in _trees.keys(): _step(_trees[id])

func _know(look: Node3D) -> Dictionary:
	var id := look.get_instance_id()
	if _trees.has(id): return _trees[id]
	var parts := gather(look)
	if parts.is_empty(): return {}
	var tree := {"look":look,"state":{},"job":-1,"queue":[],"parts":parts,"since":0.0,"out":{},"key":_key(parts),"cut":false,"seen":Time.get_ticks_msec()}
	_trees[id] = tree
	if not _known.has(tree.key) and not _busy.has(tree.key):
		var jobs := []
		for part in parts: jobs.append({"arrays":READER.arrays(part.mesh,part.surface),"turn":part.turn,"wood":part.wood,"crown":part.crown,"far":part.far,"named":part.name=="Bark" or part.crown})
		var box := {};_busy[tree.key] = [WorkerThreadPool.add_task(_analyse.bind(jobs,box),true,"Read a tree"),box]
	return tree

func _step(tree: Dictionary) -> void:
	if not is_instance_valid(tree.look):
		if tree.job>=0: WorkerThreadPool.wait_for_task_completion(tree.job)
		_trees.erase(_trees.find_key(tree));return
	if tree.job>=0:
		if not WorkerThreadPool.is_task_completed(tree.job): return
		WorkerThreadPool.wait_for_task_completion(tree.job);tree.job = -1
		_apply(tree)
	if tree.state.is_empty():
		if _busy.has(tree.key) and WorkerThreadPool.is_task_completed(_busy[tree.key][0]):
			WorkerThreadPool.wait_for_task_completion(_busy[tree.key][0]);_known[tree.key] = _busy[tree.key][1];_busy.erase(tree.key)
		if _known.has(tree.key): tree.state = copy_of(_known[tree.key])
	if tree.state.is_empty() or tree.queue.is_empty(): return
	tree.out = {};var sweep: Array = tree.queue.pop_front()
	tree.job = WorkerThreadPool.add_task(slice.bind(tree.state,sweep,tree.out),true,"Cut a tree")
static func copy_of(known: Dictionary) -> Dictionary:
	var out := known.duplicate();out.comps = known.comps.duplicate();out.parts = known.parts.map(func(part: Dictionary) -> Dictionary: return part.duplicate())
	return out

## The way of the blade in the world: [[guard, tip], ...] in order.
func strike(path: Array) -> void:
	if path.size()<2: return
	var middle := Vector3.ZERO;for pair in path: middle += (pair[1] as Vector3)/path.size()
	for look in looks_near(middle,NEAR):
		var tree := _know(look)
		if tree.is_empty(): continue
		var into: Transform3D = look.global_transform.affine_inverse();var here := []
		for pair in path: here.append([into*(pair[0] as Vector3),into*(pair[1] as Vector3)])
		tree.queue.append(here);_step(tree)

## Finishes everything now (tests).
func settle() -> void:
	for turn in 4000:
		var open := false
		for id in _trees.keys():
			_step(_trees[id]);if _trees.has(id) and (_trees[id].job>=0 or not _trees[id].queue.is_empty()): open = true
		if not open: return
		OS.delay_msec(1)

# --------------------------------------------------------- reading a tree
## Joins equal corners, finds what is one piece, and what each piece hangs on.
static func _analyse(jobs: Array, out: Dictionary) -> void:
	var weld := {};var spots := PackedVector3Array();var parts := [];var comps := [];var tall := 0.0
	for p in jobs.size():
		var job: Dictionary = jobs[p];var arrays: Array = (job.arrays as Array).duplicate();var points: PackedVector3Array = (job.turn as Transform3D)*(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if order.is_empty(): order = PackedInt32Array(range(points.size()))
		var ids := PackedInt32Array();ids.resize(points.size())
		for i in points.size():
			var spot := Vector4i(roundi(points[i].x*2000.0),roundi(points[i].y*2000.0),roundi(points[i].z*2000.0),p)
			var id: int = weld.get(spot,-1)
			if id<0: id = spots.size();weld[spot] = id;spots.append(points[i])
			ids[i] = id;tall = maxf(tall,points[i].y)
		var over := {}                 # corner -> corner it is joined to
		for id in ids: over[id] = id
		for t in range(0,order.size()-2,3):
			var a := _top(over,ids[order[t]])
			for k in [1,2]:
				var b := _top(over,ids[order[t+k]]);if a!=b: over[b] = a
		var uv: Variant = arrays[Mesh.ARRAY_TEX_UV];var made := {}
		for t in range(0,order.size()-2,3):
			var root := _top(over,ids[order[t]])
			if not made.has(root):
				made[root] = comps.size()
				comps.append({"p":p,"wood":bool(job.wood) or bool(job.crown) and uv[order[t]].y>1.5,"far":job.far,"tris":PackedInt32Array(),"root":ids[order[t]],"first":job.named,"up":-1,"on":-1,"trunk":false})
			comps[made[root]].tris.append_array(order.slice(t,t+3))
		parts.append({"arrays":arrays,"points":points,"ids":ids})
	for comp in comps:
		var part: Dictionary = parts[comp.p];var box := AABB(part.points[comp.tris[0]],Vector3.ZERO)
		for i in comp.tris: box = box.expand(part.points[i])
		comp.box = box
	# What stands on the ground is a trunk; the rest hangs on what is bigger.
	var woods := range(comps.size()).filter(func(c: int) -> bool: return comps[c].wood)
	woods.sort_custom(func(a: int, b: int) -> bool: return comps[a].box.size.length_squared()>comps[b].box.size.length_squared())
	var cell := maxf(tall/28.0,.02);var grid := {};var first := true;var spare := []
	for c: int in woods:
		var comp: Dictionary = comps[c];var box: AABB = comp.box
		comp.trunk = first or box.position.y<tall*.12 and box.size.y>tall*.35;first = false
		if comp.trunk:
			var low := INF
			for i in comp.tris: if parts[comp.p].points[i].y<low: low = parts[comp.p].points[i].y;comp.root = parts[comp.p].ids[i]
			_into(grid,comp,c,parts,spots,cell)
		else: spare.append(c)
	for c: int in spare:
		_hang(comps[c],parts,spots,grid,cell);_into(grid,comps[c],c,parts,spots,cell)
	for comp in comps: if not comp.wood: _hang(comp,parts,spots,grid,cell)
	var kids := {}
	for c in comps.size():
		var comp: Dictionary = comps[c]
		if comp.up>=0:
			if not kids.has(comp.up): kids[comp.up] = PackedInt32Array()
			kids[comp.up].append(c)
	out.parts = parts;out.comps = comps;out.spots = spots;out.kids = kids;out.tall = tall
static func _top(over: Dictionary, id: int) -> int:
	while over[id]!=id: over[id] = over[over[id]];id = over[id]
	return id
static func _into(grid: Dictionary, comp: Dictionary, c: int, parts: Array, spots: PackedVector3Array, cell: float) -> void:
	var seen := {};var ids: PackedInt32Array = parts[comp.p].ids
	for i in comp.tris:
		var id := ids[i]
		if seen.has(id): continue
		seen[id] = true;var at := Vector3i((spots[id]/cell).floor())
		if not grid.has(at): grid[at] = []
		grid[at].append([id,c])
## Finds the nearest wood; its own corner there is where it is fixed.
static func _hang(comp: Dictionary, parts: Array, spots: PackedVector3Array, grid: Dictionary, cell: float) -> void:
	var ids: PackedInt32Array = parts[comp.p].ids;var tries := []
	if comp.first and comp.wood: tries = [comp.root]            # drawn from its foot outward
	else:
		var seen := {};for i in comp.tris: seen[ids[i]] = true
		tries = seen.keys()
		if tries.size()>90:
			var every := ceili(tries.size()/90.0);tries = range(0,tries.size(),every).map(func(i: int) -> int: return tries[i])
	var best := INF
	for ring in 9:
		for id: int in tries:
			var at := spots[id];var home := Vector3i((at/cell).floor())
			for x in range(-ring,ring+1):
				for y in range(-ring,ring+1):
					for z in range(-ring,ring+1):
						if maxi(absi(x),maxi(absi(y),absi(z)))!=ring: continue
						for entry: Array in grid.get(home+Vector3i(x,y,z),[]):
							var far := at.distance_squared_to(spots[entry[0]])
							if far<best: best = far;comp.root = id;comp.on = entry[0];comp.up = entry[1]
		if best<=pow(cell*ring,2) or best<INF and ring>=2: return

# ------------------------------------------------------------- the stroke
## Pure numbers, on a worker. `path` is the blade in the space of the model.
static func slice(state: Dictionary, path: Array, out: Dictionary) -> void:
	var reach := AABB(path[0][0],Vector3.ZERO)
	for pair in path: reach = reach.expand(pair[0]).expand(pair[1])
	state.own = {}
	var comps: Array = state.comps;var found := []               # [comp, cuts]
	for c in comps.size():
		var comp: Dictionary = comps[c]
		if comp.is_empty() or comp.far or not (comp.box as AABB).intersects(reach): continue
		var hits := _hits(state,comp,path)
		if not hits.is_empty(): found.append([c,hits])
	# Leaves were cut but their thin stalk just missed the point: it goes too.
	var struck := {};var met := {}
	for entry in found:
		met[entry[0]] = true
		if not comps[entry[0]].wood: struck[comps[entry[0]].up] = int(struck.get(comps[entry[0]].up,0))+1
	var wider := path.map(func(pair: Array) -> Array: var more: Vector3 = (pair[1]-pair[0])*.34;return [pair[0]-more,pair[1]+more])
	for c: int in struck:
		if c<0 or met.has(c) or struck[c]<2 or comps[c].is_empty() or comps[c].trunk: continue
		var hits := _hits(state,comps[c],wider)
		if not hits.is_empty(): found.append([c,hits])
	found.sort_custom(func(a: Array, b: Array) -> bool: return int(comps[a[0]].wood)>int(comps[b[0]].wood))
	var pieces := [];var gone := {}
	for entry in found:
		var c: int = entry[0]
		if gone.has(c) or comps[c].is_empty() or pieces.size()>=MOST and not comps[c].wood: continue
		for hit: Dictionary in (_bunches(entry[1]) if comps[c].wood else [_bunch(entry[1])]):
			var piece := _part(state,c,hit,gone)
			if not piece.is_empty(): pieces.append(piece)
			if comps[c].is_empty(): break
	out.pieces = pieces
	if pieces.is_empty(): return
	var small := pieces.filter(func(piece: Dictionary) -> bool: return not piece.wood)
	small.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.size>b.size)
	out.show = pieces.filter(func(piece: Dictionary) -> bool: return piece.wood)+small.slice(0,5)       # the rest are only crumbs
	# What is left standing, for every part that lost something.
	var left := {}
	for piece in pieces: for p in piece.touched: left[p] = PackedInt32Array()
	for comp in comps:
		if not comp.is_empty() and left.has(comp.p): left[comp.p].append_array(comp.tris)
	out.left = {}
	for p in left:
		var arrays: Array = (state.parts[p].arrays as Array).duplicate();arrays[Mesh.ARRAY_INDEX] = left[p];out.left[p] = arrays

## Where the blade goes through the triangles of a piece: [point, normal, step].
static func _hits(state: Dictionary, comp: Dictionary, path: Array) -> Array:
	var points: PackedVector3Array = state.parts[comp.p].points;var tris: PackedInt32Array = comp.tris;var hits := []
	for k in path.size()-1:
		var g0: Vector3 = path[k][0];var t0: Vector3 = path[k][1];var g1: Vector3 = path[k+1][0];var t1: Vector3 = path[k+1][1]
		var box := AABB(g0,Vector3.ZERO).expand(t0).expand(g1).expand(t1)
		if not box.grow(.001).intersects(comp.box): continue
		var normal := (t1-g0).cross(t0-g1)
		if normal.length_squared()<1e-10: continue
		normal = normal.normalized();var d := normal.dot((g0+t0+g1+t1)*.25)
		# In the plane: along the blade and across it.
		var ex := ((t0-g0)+(t1-g1)).normalized();ex = (ex-normal*ex.dot(normal)).normalized();var ey := normal.cross(ex);var quad := PackedVector2Array()
		for corner: Vector3 in [g0,t0,t1,g1]: quad.append(Vector2(corner.dot(ex),corner.dot(ey)))
		for t in range(0,tris.size(),3):
			var a := points[tris[t]];var b := points[tris[t+1]];var c := points[tris[t+2]]
			var da := a.dot(normal)-d;var db := b.dot(normal)-d;var dc := c.dot(normal)-d
			if (da>0.0)==(db>0.0) and (db>0.0)==(dc>0.0): continue
			var ends := []
			if (da>0.0)!=(db>0.0): ends.append(a.lerp(b,da/(da-db)))
			if (db>0.0)!=(dc>0.0): ends.append(b.lerp(c,db/(db-dc)))
			if (dc>0.0)!=(da>0.0): ends.append(c.lerp(a,dc/(dc-da)))
			var p0 := Vector2(ends[0].dot(ex),ends[0].dot(ey));var p1 := Vector2(ends[1].dot(ex),ends[1].dot(ey))
			if Geometry2D.is_point_in_polygon((p0+p1)*.5,quad): hits.append([(ends[0]+ends[1])*.5,normal,k]);continue
			for side in 4:                                     # a wide triangle: where the edge of the sweep crosses it
				var meets: Variant = Geometry2D.segment_intersects_segment(p0,p1,quad[side],quad[(side+1)%4])
				if meets!=null: hits.append([(ends[0] as Vector3).lerp(ends[1],p0.distance_to(meets)/maxf(.0001,p0.distance_to(p1))),normal,k]);break
	return hits
static func _bunch(hits: Array) -> Dictionary:
	var middle := Vector3.ZERO;for hit in hits: middle += (hit[0] as Vector3)/hits.size()
	var near: Array = hits[0];var wide := 0.0
	for hit in hits:
		if (hit[0] as Vector3).distance_to(middle)<(near[0] as Vector3).distance_to(middle): near = hit
		wide = maxf(wide,(hit[0] as Vector3).distance_to(middle))
	return {"at":middle,"normal":near[1],"d":(near[1] as Vector3).dot(middle),"wide":wide}
## One piece of wood can be met at several limbs: each gets its own cut.
static func _bunches(hits: Array) -> Array:
	var groups := []
	for hit in hits:
		var home: Array = []
		for group in groups: if home.is_empty() and (group[0][0] as Vector3).distance_to(hit[0])<.42: home = group
		if home.is_empty(): groups.append([hit])
		else: home.append(hit)
	return groups.map(_bunch)

## Takes off what is beyond the cut, with all that hangs on it.
static func _part(state: Dictionary, c: int, hit: Dictionary, gone: Dictionary) -> Dictionary:
	var comp: Dictionary = state.comps[c];var part: Dictionary = state.parts[comp.p];var points: PackedVector3Array = part.points;var ids: PackedInt32Array = part.ids
	var normal: Vector3 = hit.normal;var d: float = hit.d;var tris: PackedInt32Array = comp.tris;var root: Vector3 = state.spots[comp.root]
	if comp.wood and (hit.wide>THICK or comp.trunk and hit.at.y<state.tall*HIGH): return {}
	var zone: float = maxf(.14,float(hit.wide)*2.6);var split := PackedInt32Array();var whole := PackedInt32Array()
	for t in range(0,tris.size(),3):
		var a := points[tris[t]];var b := points[tris[t+1]];var e := points[tris[t+2]]
		var up := int(a.dot(normal)>d)+int(b.dot(normal)>d)+int(e.dot(normal)>d)
		if up in [1,2] and (not comp.wood or _near_triangle(hit.at,a,b,e)<zone): split.append(t)
		else: whole.append(t)
	if split.is_empty(): return {}
	var side := root.dot(normal)>d                                       # where it is fixed
	var held := {}
	if comp.wood:
		# Only what can still be reached from its foot stays on.
		var links := {}
		for t in whole:
			for k in 3:
				var id := ids[tris[t+k]]
				if not links.has(id): links[id] = []
				links[id].append(t)
		var open := [comp.root];held[comp.root] = true;var done := {}
		while not open.is_empty():
			for t: int in links.get(open.pop_back(),[]):
				if done.has(t): continue
				done[t] = true
				for k in 3:
					var id := ids[tris[t+k]]
					if not held.has(id): held[id] = true;open.append(id)
	var stay := PackedInt32Array();var loose := PackedInt32Array();var fresh := [];var rim := PackedVector3Array();var count := points.size();var here := side
	for t in whole:
		var on: bool = held.has(ids[tris[t]]) if comp.wood else (points[tris[t]]+points[tris[t+1]]+points[tris[t+2]]).dot(normal)/3.0>d==side
		if on: stay.append_array(tris.slice(t,t+3))
		else: loose.append_array(tris.slice(t,t+3))
	if comp.wood:
		# On which side of this very cut does the held wood lie?
		var vote := 0
		for t in split: for k in 3: if held.has(ids[tris[t+k]]): vote += 1 if points[tris[t+k]].dot(normal)>d else -1
		if vote==0: return {}
		here = vote>0
		for t in split: for k in 3: if held.has(ids[tris[t+k]]) and points[tris[t+k]].dot(normal)>d!=here: return {}      # a notch, not a cut
	for t in split:
		var a := tris[t];var b := tris[t+1];var e := tris[t+2]
		var alone := int(points[a].dot(normal)>d)+int(points[b].dot(normal)>d)+int(points[e].dot(normal)>d)==1
		while points[a].dot(normal)>d!=alone: var keep := a;a = b;b = e;e = keep
		var da := points[a].dot(normal)-d;var sb := da/(da-(points[b].dot(normal)-d));var se := da/(da-(points[e].dot(normal)-d))
		var p := count+fresh.size();fresh.append([a,b,sb]);fresh.append([a,e,se]);rim.append(points[a].lerp(points[b],sb));rim.append(points[a].lerp(points[e],se))
		(stay if alone==here else loose).append_array(PackedInt32Array([a,p,p+1]))
		(loose if alone==here else stay).append_array(PackedInt32Array([p,b,e,p,e,p+1]))
	if loose.is_empty(): return {}
	_add_corners(state,comp.p,fresh)
	points = state.parts[comp.p].points;ids = state.parts[comp.p].ids
	var falls := {}                                                       # part -> triangles
	falls[comp.p] = loose;var lost := {};for i in loose: lost[ids[i]] = true
	for i in stay: lost.erase(ids[i])
	var touched := {comp.p:true}
	if stay.is_empty(): state.comps[c] = {}
	else:
		var rest := comp.duplicate();rest.tris = stay;var box := AABB(points[stay[0]],Vector3.ZERO);for i in stay: box = box.expand(points[i])
		rest.box = box;state.comps[c] = rest
	var open: Array = [];for kid in state.kids.get(c,[]): if not state.comps[kid].is_empty() and lost.has(state.comps[kid].on): open.append(kid)
	while not open.is_empty():
		var kid: int = open.pop_back();var other: Dictionary = state.comps[kid]
		if other.is_empty(): continue
		state.comps[kid] = {};gone[kid] = true;touched[other.p] = true
		if not other.far:
			if not falls.has(other.p): falls[other.p] = PackedInt32Array()
			falls[other.p].append_array(other.tris)
		open.append_array(Array(state.kids.get(kid,[])))
	if comp.wood and not comp.trunk: _cut_far(state,root,hit,touched)
	return _piece(state,falls,hit,rim,touched,comp.wood,here)

static func _near_triangle(at: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	return minf(minf(at.distance_to(Geometry3D.get_closest_point_to_segment(at,a,b)),at.distance_to(Geometry3D.get_closest_point_to_segment(at,b,c))),minf(at.distance_to(Geometry3D.get_closest_point_to_segment(at,c,a)),at.distance_to((a+b+c)/3.0)))

## The same frond in the light drawing of the crown is shortened with it.
static func _cut_far(state: Dictionary, root: Vector3, hit: Dictionary, touched: Dictionary) -> void:
	var best := -1;var score := INF
	for c in state.comps.size():
		var comp: Dictionary = state.comps[c]
		if comp.is_empty() or not comp.far: continue
		var points: PackedVector3Array = state.parts[comp.p].points;var near := INF
		for i in comp.tris: near = minf(near,points[i].distance_squared_to(hit.at))
		near = sqrt(near)+(state.spots[comp.root] as Vector3).distance_to(root)*.5
		if near<score: score = near;best = c
	if best<0 or score>state.tall*.2: return
	var comp: Dictionary = state.comps[best];var points: PackedVector3Array = state.parts[comp.p].points;var stay := PackedInt32Array();var side: bool = root.dot(hit.normal)>hit.d
	for t in range(0,comp.tris.size(),3):
		if (points[comp.tris[t]]+points[comp.tris[t+1]]+points[comp.tris[t+2]]).dot(hit.normal)/3.0>hit.d==side: stay.append_array(comp.tris.slice(t,t+3))
	touched[comp.p] = true
	if stay.is_empty(): state.comps[best] = {}
	else: comp = comp.duplicate();comp.tris = stay;state.comps[best] = comp

static func _add_corners(state: Dictionary, p: int, fresh: Array) -> void:
	var part: Dictionary = state.parts[p]
	if not state.own.has(p):
		# Packed arrays are shared, not copied: other trees of this kind, the drawn
		# mesh and the reader hold the same ones. Every stroke works on its own.
		state.own[p] = true;part.points = part.points.duplicate();part.ids = part.ids.duplicate();part.arrays = (part.arrays as Array).map(func(given: Variant) -> Variant: return given.duplicate() if given!=null else null)
		if state.own.size()==1: state.spots = state.spots.duplicate()
	var arrays: Array = (part.arrays as Array).duplicate();var points: PackedVector3Array = part.points;var ids: PackedInt32Array = part.ids;var spots: PackedVector3Array = state.spots
	for corner: Array in fresh:
		points.append(points[corner[0]].lerp(points[corner[1]],corner[2]));ids.append(spots.size());spots.append(points[-1])
	for kind in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_TANGENT]:
		var given: Variant = arrays[kind]
		if given==null or given.is_empty(): continue
		var wide := 4 if kind==Mesh.ARRAY_TANGENT else 1
		for corner: Array in fresh:
			for k in wide: given.append(lerp(given[corner[0]*wide+k],given[corner[1]*wide+k],corner[2]))
		arrays[kind] = given
	for kind in range(Mesh.ARRAY_CUSTOM0,Mesh.ARRAY_INDEX): arrays[kind] = null
	part.arrays = arrays;part.points = points;part.ids = ids;state.spots = spots

## A loose piece with its own small meshes and the way it wants to lie.
static func _piece(state: Dictionary, falls: Dictionary, hit: Dictionary, rim: PackedVector3Array, touched: Dictionary, wood: bool, here: bool) -> Dictionary:
	var cloud := PackedVector3Array()
	for p in falls: for i in falls[p]: cloud.append(state.parts[p].points[i])
	var middle := Vector3.ZERO;var far: Vector3 = cloud[0]
	for at in cloud: middle += at/cloud.size();if at.distance_squared_to(hit.at)>far.distance_squared_to(hit.at): far = at
	var long := (far-(hit.at as Vector3)).normalized();if long.length()<.5: long = Vector3.RIGHT
	var across := long.cross(Vector3.UP if absf(long.y)<.9 else Vector3.RIGHT).normalized();var most := 0.0
	for at in cloud:
		var off := at-middle;off -= long*off.dot(long)
		if off.length()>most: most = off.length();across = off.normalized()
	var thin := long.cross(across).normalized();var thick := 0.0;var size := 0.0
	for at in cloud: thick = maxf(thick,absf((at-middle).dot(thin)));size = maxf(size,at.distance_to(middle))
	var made := []
	for p in falls: made.append({"p":p,"arrays":_small(state.parts[p].arrays,falls[p])})
	return {"meshes":made,"middle":middle,"long":long,"thin":thin,"thick":thick,"size":size,"at":hit.at,"normal":(hit.normal as Vector3)*(1.0 if here else -1.0),"rim":rim if wood else PackedVector3Array(),"wide":hit.wide if wood else 0.0,"wood":wood,"touched":touched.keys()}
static func _small(arrays: Array, picks: PackedInt32Array) -> Array:
	var slot := {};var source := PackedInt32Array();var order := PackedInt32Array()
	for i in picks:
		if not slot.has(i): slot[i] = source.size();source.append(i)
		order.append(slot[i])
	var out := [];out.resize(Mesh.ARRAY_MAX);out[Mesh.ARRAY_INDEX] = order
	for kind in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_TANGENT]:
		var given: Variant = arrays[kind]
		if given==null or given.is_empty(): continue
		var wide := 4 if kind==Mesh.ARRAY_TANGENT else 1;var taken: Variant = given.slice(0,0);taken.resize(source.size()*wide)
		for i in source.size(): for k in wide: taken[i*wide+k] = given[source[i]*wide+k]
		out[kind] = taken
	return out

# --------------------------------------------------------------- on stage
func _apply(tree: Dictionary) -> void:
	var out: Dictionary = tree.out;tree.out = {}
	if out.get("pieces",[]).is_empty() or not is_instance_valid(tree.look): return
	var look: Node3D = tree.look;var nodes := {}
	for p in out.left: if is_instance_valid(tree.parts[p].node): nodes[tree.parts[p].node] = true
	for node: MeshInstance3D in nodes:
		if not node.has_meta("whole"): node.set_meta("whole",node.mesh)
		var mesh := ArrayMesh.new();var kept := []
		for p in tree.parts.size():
			if tree.parts[p].node!=node: continue
			var arrays: Array = out.left[p] if out.left.has(p) else tree.state.parts[p].arrays
			if arrays[Mesh.ARRAY_INDEX]!=null and arrays[Mesh.ARRAY_INDEX].is_empty(): continue        # all of it is cut off
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);mesh.surface_set_material(mesh.get_surface_count()-1,tree.parts[p].paint);kept.append(arrays)
		for surface in kept.size(): READER.keep(mesh,surface,kept[surface])
		node.set_meta("bare",mesh.get_surface_count()==0);node.mesh = mesh
		for surface in kept.size(): node.set_surface_override_material(surface,mesh.surface_get_material(surface))
		if node.name=="leafs_far":
			var shade := node.get_parent().get_node_or_null("leafs_shade") as MeshInstance3D
			if shade!=null:
				if not shade.has_meta("whole"): shade.set_meta("whole",shade.mesh)
				shade.mesh = mesh;for surface in kept.size(): shade.set_surface_override_material(surface,mesh.surface_get_material(surface))
	tree.cut = true;tree.since = 0.0;tree.seen = Time.get_ticks_msec()
	var actor := player as Node;var director := actor.get_node_or_null("RobotDirector");var effects: Node = director.effects if director!=null and is_instance_valid(director.effects) else null
	var fruits := look.find_child("TreeFruit",true,false);var loud := false
	for piece in out.show:
		var fell := PIECE.let_go(get_tree().current_scene,look,tree.parts,piece,player.global_position)
		if piece.wood:
			loud = true
			if piece.rim.size()>=6: _face(look,piece)
		if fruits!=null and fruits.has_method("drop"):
			var bounds: Transform3D = look.global_transform
			for index in fruits.ages.size():
				if fruits.grown(index) and (fruits.spot(index) as Vector3).distance_to(bounds*(piece.middle as Vector3))<float(piece.size)*bounds.basis.get_scale().x*.8: fruits.drop(index,fell.velocity)
	if effects!=null and effects.surfaces!=null: effects.surfaces.leaves(look.global_transform*(out.pieces[0].at as Vector3),14,Color(.24,.40,.15),.6)
	actor.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick("wood"),-5.0 if loud else -13.0,look.global_transform*(out.pieces[0].at as Vector3))

## Fresh pale wood on the end that stays.
func _face(look: Node3D, piece: Dictionary) -> void:
	var face := MeshInstance3D.new();face.name = "CutFace";face.mesh = PIECE.face_mesh(piece.rim,Vector3.ZERO,-(piece.normal as Vector3));face.material_override = preload("res://scripts/tree_log.gd")._face()
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;face.visibility_range_end = 50.0;look.add_child(face,true);face.add_to_group("cut_face")

## The tree is whole again: after felling and regrowth, or after a long while.
static func whole(look: Node3D) -> void:
	if not is_instance_valid(look): return
	var all: Array = look.find_children("*","MeshInstance3D",true,false);if look is MeshInstance3D: all.append(look)
	for node in all:
		if node.is_in_group("cut_face"): node.queue_free()
		elif node.has_meta("whole"): node.mesh = node.get_meta("whole");node.remove_meta("whole")
	for cutter in look.get_tree().get_nodes_in_group("leaf_cut") if look.is_inside_tree() else []: cutter.forget(look)
func forget(look: Node3D) -> void:
	var id := look.get_instance_id()
	if not _trees.has(id): return
	if _trees[id].job>=0: WorkerThreadPool.wait_for_task_completion(_trees[id].job)
	_trees.erase(id)
func _grow_back() -> void:
	for id in _trees.keys():
		var tree: Dictionary = _trees[id]
		if not is_instance_valid(tree.look): continue
		var far: float = _flat(tree.look.global_position,player.global_position)
		if not tree.cut:
			if far>60.0 and tree.job<0: _trees.erase(id)
			continue
		if far<45.0: tree.seen = maxi(tree.seen,Time.get_ticks_msec()-int(REGROW*500.0))
		if Time.get_ticks_msec()-int(tree.seen)>REGROW*1000.0: whole(tree.look)
func _exit_tree() -> void:
	for id in _trees: if _trees[id].job>=0: WorkerThreadPool.wait_for_task_completion(_trees[id].job)
	for key in _busy: WorkerThreadPool.wait_for_task_completion(_busy[key][0]);_known[key] = _busy[key][1]
	_busy.clear();_trees.clear()
