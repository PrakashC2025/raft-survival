extends RefCounted
## Everything that happens inside a trunk: where its middle runs, how a plane
## parts the real tree model into two, and the cracks that bullets open.
const CUTTERS := {"Axe":2,"Power Sword":2,"Pickaxe":1}      # what cuts wood, and how well
const SNAP := {"bullet":1.0,"plasma":1.25,"blow":.5}        # how much a hit opens a trunk

static func cuts(item: String, needs: String) -> bool: return item==needs or (needs=="Axe" and CUTTERS.has(item))

## Uses the tool in the hand on what it is aimed at; false when it cannot cut.
static func chop_with(actor: Node) -> bool:
	var item := str(actor.get("active_item"))
	if item=="Power Sword": actor.get_node("PowerSword").call("swing");return true
	if not CUTTERS.has(item): return false
	actor.get_node("SurvivalTools").call("use");return true

## Damage that opens a trunk of this thickness at one place.
static func strength(radius: float) -> float: return 50.0+radius*520.0

static func is_wood(part: MeshInstance3D, surface: int) -> bool:
	if "Trunk" in part.name or "Bark" in part.name: return true
	if "Leaves" in part.name or "Needles" in part.name or "Strands" in part.name or "Frond" in part.name: return false
	var paint := part.get_active_material(surface)
	if paint is ShaderMaterial and (paint as ShaderMaterial).shader!=null: return "bark" in (paint as ShaderMaterial).shader.resource_path or "object_surface" in (paint as ShaderMaterial).shader.resource_path
	return surface==0 and part.mesh.get_surface_count()>1

static func parts_of(look: Node3D) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	if look is MeshInstance3D: found.append(look)
	for part in look.find_children("*","MeshInstance3D",true,false):
		# A palm crown is cut from its light drawing, never from every leaflet.
		if str(part.name) in ["leafs","leafs_shade"]: continue
		if (part as MeshInstance3D).mesh!=null and (part as MeshInstance3D).visible: found.append(part)
	return found

## Middle and thickness of the trunk every half metre along `body`'s z axis,
## from its foot at -length/2. Returns [[Vector3, radius], ...].
static func measure(body: Node3D, look: Node3D, high: float, thick: float) -> Array:
	var step := .5
	var count := maxi(2,ceili(high/step))
	var sums: Array = []
	for index in count: sums.append([Vector2.ZERO,0,[]])
	var into := body.global_transform.affine_inverse()
	for part in parts_of(look):
		var turn := into*part.global_transform
		for surface in part.mesh.get_surface_count():
			if not is_wood(part,surface): continue
			var points: PackedVector3Array = load("res://scripts/mesh_reader.gd").arrays(part.mesh,surface)[Mesh.ARRAY_VERTEX]
			for index in range(0,points.size(),maxi(1,points.size()/1500)):
				var at := turn*points[index]
				var slot := int((at.z+high*.5)/step)
				if slot<0 or slot>=count: continue
				sums[slot][0] += Vector2(at.x,at.y);sums[slot][1] += 1;sums[slot][2].append(Vector2(at.x,at.y))
	var line := []
	var middle := Vector2.ZERO;var wide := thick
	for slot in count:
		if sums[slot][1]>=3:
			var here: Vector2 = sums[slot][0]/float(sums[slot][1])
			var reach := 0.0
			for at: Vector2 in sums[slot][2]: reach += at.distance_to(here)
			reach /= float(sums[slot][1])
			# Beyond the fork the branches spread; the stem goes on, thinner.
			if reach<thick*1.9 and here.distance_to(middle)<thick*1.5+.25: middle = here;wide = clampf(reach,thick*.35,wide*1.25)
			else: wide = maxf(thick*.3,wide*.9)
		elif slot>0 and sums.slice(slot).all(func(entry: Array) -> bool: return entry[1]<3): break
		line.append([Vector3(middle.x,middle.y,-high*.5+(slot+.5)*step),wide])
	return line

## What a worker needs to part the model: plain arrays, no nodes.
static func gather(body: Node3D, look: Node3D) -> Array:
	var jobs := []
	var into := body.global_transform.affine_inverse()
	for part in parts_of(look):
		var turn := into*part.global_transform
		for surface in part.mesh.get_surface_count():
			jobs.append({"turn":turn,"arrays":load("res://scripts/mesh_reader.gd").arrays(part.mesh,surface),"wood":is_wood(part,surface),"paint":part.get_active_material(surface),
				"far":part.visibility_range_end,"shadow":part.cast_shadow,"name":str(part.name)})
	return jobs

## Parts every surface at z = `at` in the body's space. Bark is cut exactly on
## the plane; a leaf goes whole to the side it hangs on. Runs on a worker.
## `faces` holds, for every limb the plane went through, its cut outline as pairs
## of points.
static func part(jobs: Array, at: float) -> Dictionary:
	var sides := [[],[]]
	var rims := PackedVector2Array()
	for job in jobs:
		var turn: Transform3D = job.turn
		var arrays: Array = job.arrays
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if order.is_empty(): order = PackedInt32Array(range(points.size()))
		# z in the body's space, straight from the matrix.
		var row := Vector3(turn.basis.x.z,turn.basis.y.z,turn.basis.z.z);var base := turn.origin.z-at
		var off := PackedFloat32Array();off.resize(points.size())
		for index in points.size(): off[index] = points[index].dot(row)+base
		var low := PackedInt32Array();var high := PackedInt32Array()
		var fresh: Array = []           # corners made on the plane: [from, to, how far]
		var count := points.size()
		for tri in range(0,order.size()-2,3):
			var a := order[tri];var b := order[tri+1];var c := order[tri+2]
			var above := int(off[a]>0.0)+int(off[b]>0.0)+int(off[c]>0.0)
			if above==0 or above==3 or not job.wood:
				if off[a]+off[b]+off[c]>0.0: high.append(a);high.append(b);high.append(c)
				else: low.append(a);low.append(b);low.append(c)
				continue
			# Turn the corners until the one that is alone on its side comes first.
			var alone := above==1
			while (off[a]>0.0)!=alone: var keep := a;a = b;b = c;c = keep
			fresh.append([a,b,off[a]/(off[a]-off[b])]);fresh.append([a,c,off[a]/(off[a]-off[c])])
			var p := count+fresh.size()-2;var q := p+1
			for corner in [a,p,q]:
				if alone: high.append(corner)
				else: low.append(corner)
			for corner in [p,b,c,p,c,q]:
				if alone: low.append(corner)
				else: high.append(corner)
			for corner in [b,c]:
				var share := off[a]/(off[a]-off[corner])
				var flat: Vector3 = turn*points[a].lerp(points[corner],share)
				rims.append(Vector2(flat.x,flat.y))
		if not low.is_empty(): sides[0].append({"arrays":_pick(arrays,low,fresh),"job":job})
		if not high.is_empty(): sides[1].append({"arrays":_pick(arrays,high,fresh),"job":job})
	return {"sides":sides,"faces":_faces(rims)}

## Sorts the cut edges into closed outlines, one for each limb.
static func _faces(rims: PackedVector2Array) -> Array:
	var group := {}                    # point -> outline number
	var made: Array = []
	for index in range(0,rims.size(),2):
		var a := Vector2i((rims[index]*1000.0).round());var b := Vector2i((rims[index+1]*1000.0).round())
		if a==b: continue
		var ga: int = group.get(a,-1);var gb: int = group.get(b,-1)
		var into := ga if ga>=0 else gb
		if into<0: into = made.size();made.append([PackedVector2Array(),[]])
		if ga>=0 and gb>=0 and ga!=gb:
			for point in made[gb][1]: group[point] = ga
			made[ga][1].append_array(made[gb][1]);var edges: PackedVector2Array = made[ga][0];edges.append_array(made[gb][0]);made[ga][0] = edges
			made[gb] = [PackedVector2Array(),[]]
		for point in [a,b]:
			if not group.has(point): group[point] = into;made[into][1].append(point)
		var edges: PackedVector2Array = made[into][0];edges.append(rims[index]);edges.append(rims[index+1]);made[into][0] = edges
	return made.map(func(entry: Array) -> PackedVector2Array: return entry[0]).filter(func(edges: PackedVector2Array) -> bool: return edges.size()>=6)

static func _pick(arrays: Array, picks: PackedInt32Array, fresh: Array) -> Array:
	var out := [];out.resize(Mesh.ARRAY_MAX)
	var from: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var count := from.size()
	var slots := PackedInt32Array();slots.resize(count+fresh.size());slots.fill(-1)
	var order := PackedInt32Array();var source := PackedInt32Array()
	for pick in picks:
		if slots[pick]<0: slots[pick] = source.size();source.append(pick)
		order.append(slots[pick])
	out[Mesh.ARRAY_INDEX] = order
	for kind in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_TANGENT]:
		var given: Variant = arrays[kind]
		if given==null or given.size()==0: continue
		var wide := 4 if kind==Mesh.ARRAY_TANGENT else 1
		var taken: Variant = given.slice(0,0);taken.resize(source.size()*wide)
		for index in source.size():
			var pick := source[index]
			for part_of in wide:
				if pick<count: taken[index*wide+part_of] = given[pick*wide+part_of]
				else:
					var corner: Array = fresh[pick-count]
					taken[index*wide+part_of] = lerp(given[corner[0]*wide+part_of],given[corner[1]*wide+part_of],corner[2])
		out[kind] = taken
	return out

## Turns one half into nodes under `body`, whose space is `shift` along z from
## the space the model was parted in.
static func build(body: Node3D, half: Array, shift: Transform3D) -> Node3D:
	var look := Node3D.new();look.name = "Look";body.add_child(look)
	for entry in half:
		var mesh := ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,entry.arrays)
		var piece := MeshInstance3D.new();piece.name = entry.job.name;piece.mesh = mesh;mesh.surface_set_material(0,entry.job.paint)
		piece.transform = shift*(entry.job.turn as Transform3D);piece.visibility_range_end = entry.job.far;piece.cast_shadow = entry.job.shadow
		look.add_child(piece)
	return look

# ------------------------------------------------------------------- cracks
static var _dark: ShaderMaterial
## A jagged split round the trunk that opens further with every hit. `amount`
## runs from 0 (a hair crack) to 1 (about to break).
static func crack(holder: Node3D, at: Vector3, normal: Vector3, along: Vector3, radius: float, amount: float, key: String, holes: Array = [], bark := PackedFloat32Array()) -> void:
	var old := holder.get_node_or_null(NodePath(key))
	# Rapid fire: the drawing follows about seven times a second, not each round.
	if old!=null and Time.get_ticks_msec()-int(old.get_meta("made",0))<140: return
	if old!=null: old.name = key+"_old";old.queue_free()
	if _dark==null:
		_dark = ShaderMaterial.new();_dark.shader = preload("res://shaders/wood_crack.gdshader")
	var up := along.normalized()
	var out := (normal-up*normal.dot(up)).normalized()
	if out.length()<.5: out = up.cross(Vector3.RIGHT if absf(up.x)<.8 else Vector3.UP).normalized()
	var side := up.cross(out)
	var middle := at-out*radius
	var random := RandomNumberGenerator.new();random.seed = hash(key)
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lines := []                  # [points, way across]
	for branch in 1+int(amount*4.0):
		# The first runs round the trunk; the rest follow the grain up and down.
		var points: Array[Vector3] = []
		var steps := 13
		var spread := lerpf(.35,1.9,amount) if branch==0 else 0.0
		var from := random.randf_range(-.5,.5)*amount*1.6
		var run := random.randf_range(.18,.42)*(1.0 if branch%2==1 else -1.0)*(.5+amount)
		for step in steps:
			var t := step/float(steps-1)
			var angle := lerpf(-spread,spread,t) if branch==0 else from+random.randf_range(-.04,.04)
			var lift := random.randf_range(-.024,.024)+(run*t if branch>0 else 0.0)
			points.append(middle+(out*cos(angle)+side*sin(angle))*(_bark(bark,angle,lift,radius)+.006)+up*lift)
		lines.append([points,up if branch==0 else side.rotated(up,from)])
	# Torn wood first, the black depth of the split and the holes over it. Alpha
	# falls to nothing at every edge.
	for layer in 2:
		var paint := Color(.17,.108,.060) if layer==0 else Color(.010,.007,.005)
		for index in lines.size():
			var points: Array[Vector3] = lines[index][0]
			var way: Vector3 = lines[index][1]*(2.1 if layer==0 else 1.0)
			for step in points.size()-1:
				var t0 := step/float(points.size()-1);var t1 := (step+1)/float(points.size()-1)
				var w0 := (sin(t0*PI) if index==0 else 1.0-t0)*lerpf(.006,.024,amount)*(1.0 if step%3!=1 else .68)
				var w1 := (sin(t1*PI) if index==0 else 1.0-t1)*lerpf(.006,.024,amount)*(1.0 if (step+1)%3!=1 else .68)
				for half: float in [-1.0,1.0]:
					var quad := [points[step],points[step+1],points[step+1]+way*w1*half,points[step]+way*w0*half]
					for corner in [0,1,2,0,2,3]: st.set_color(Color(paint,1.0 if corner<2 else 0.0));st.set_normal(out);st.add_vertex(holder.to_local(quad[corner]))
		for hole: Vector2 in holes:       # angle round the trunk, height above `at`
			var face := out*cos(hole.x)+side*sin(hole.x)
			var across := side*cos(hole.x)-out*sin(hole.x)
			var place := middle+face*(_bark(bark,hole.x,hole.y,radius)+.006)+up*hole.y
			var rim: Array[Vector3] = []
			for step in 9:
				var size := (.031 if layer==0 else .019)*(1.0+.30*sin(step*7.1+hole.x*50.0)*(1.0 if layer==0 else .4))
				rim.append(place+(across*cos(TAU*step/9.0)+up*sin(TAU*step/9.0)*1.25)*size)
			for step in 9:
				st.set_normal(face);st.set_color(Color(paint,1.0));st.add_vertex(holder.to_local(place))
				for corner in [rim[step],rim[(step+1)%9]]: st.set_normal(face);st.set_color(Color(paint,0.0));st.add_vertex(holder.to_local(corner))
	var split := MeshInstance3D.new();split.name = key;split.set_meta("made",Time.get_ticks_msec());split.mesh = st.commit();split.material_override = _dark
	split.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;split.visibility_range_end = 45.0
	holder.add_child(split)

static func clear_cracks(holder: Node) -> void:
	for child in holder.get_children():
		if str(child.name).begins_with("Crack"): child.queue_free()

## One hit on a standing trunk. `wounds` is the tree's own list of
## [height, damage, radius of the bark there, holes, side it was hit from].
static func wound_tree(holder: Node3D, wounds: Array, at: Vector3, from: Vector3, damage: float, kind: String, radius: float, look: Node3D = null) -> void:
	if not at.is_finite() or damage<4.0 or not kind in ["bullet","plasma"]: return
	var high := at.y-holder.global_position.y
	var spot := -1
	for index in wounds.size():
		if absf(wounds[index][0]-high)<.35: spot = index
	if spot<0:
		if wounds.size()>=5: return
		var out := Vector3(from.x-at.x,0,from.z-at.z).normalized()
		var into := holder.global_basis.inverse()
		var bark := bark_map(holder,look,holder.to_local(holder.global_position+Vector3.UP*high),(into*out).normalized(),(into*Vector3.UP).normalized(),radius)
		wounds.append([high,0.0,_bark(bark,0.0,0.0,radius),[],out,bark]);spot = wounds.size()-1
	var wound: Array = wounds[spot]
	wound[1] += damage
	var side := Vector3.UP.cross(wound[4])
	var axis := holder.global_position
	if kind=="bullet": _add_hole(wound[3],Vector2(clampf(asin(clampf((at-axis).dot(side)/maxf(wound[2],.05),-1.0,1.0)),-1.3,1.3),high-wound[0]))
	crack(holder,axis+Vector3.UP*wound[0]+wound[4]*wound[2],wound[4],Vector3.UP,wound[2],clampf(wound[1]/130.0,.08,1.0),"Crack%d"%spot,wound[3],wound[5])

static func _add_hole(holes: Array, at: Vector2) -> void:
	if holes.size()>=8: holes.pop_front()
	holes.append(at)

const TURNS := 13                    # samples round the trunk, from -2 to 2 radians
const LEVELS := 4                    # and up it, from -.6 to .6 m
## Where the drawn bark really lies round one spot, so holes and cracks sit on it
## and not inside it. `middle`, `out` and `up` are in the holder's space.
static func bark_map(holder: Node3D, look: Node3D, middle: Vector3, out: Vector3, up: Vector3, radius: float) -> PackedFloat32Array:
	var map := PackedFloat32Array()
	if look==null: return map
	var into := holder.global_transform.affine_inverse()
	var near := PackedVector3Array()
	for piece in parts_of(look):
		var turn := into*piece.global_transform
		for surface in piece.mesh.get_surface_count():
			if not is_wood(piece,surface): continue
			var arrays: Array = load("res://scripts/mesh_reader.gd").arrays(piece.mesh,surface)
			var points: PackedVector3Array = turn*(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array(range(points.size()))
			for tri in range(0,order.size()-2,3):
				var a := points[order[tri]]-middle;var b := points[order[tri+1]]-middle;var c := points[order[tri+2]]-middle
				var ha := a.dot(up);var hb := b.dot(up);var hc := c.dot(up)
				if minf(ha,minf(hb,hc))>.62 or maxf(ha,maxf(hb,hc))<-.62: continue
				if minf(a.length_squared(),minf(b.length_squared(),c.length_squared()))>radius*radius*6.0+.8: continue
				near.append(a);near.append(b);near.append(c)
	var side := up.cross(out)
	for level in LEVELS:
		for turned in TURNS:
			var angle := lerpf(-2.0,2.0,turned/float(TURNS-1))
			var way := out*cos(angle)+side*sin(angle);var from := up*lerpf(-.6,.6,level/float(LEVELS-1))
			var best := -1.0
			for tri in range(0,near.size(),3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(from,way,near[tri],near[tri+1],near[tri+2])
				if hit!=null:
					var far: float = (hit-from).length()
					if far<radius*2.2 and far>best: best = far
			map.append(best if best>0.0 else radius)
	return map

static func _bark(map: PackedFloat32Array, angle: float, lift: float, radius: float) -> float:
	if map.is_empty(): return radius*1.012
	var x := clampf((angle+2.0)/4.0,0.0,.9999)*(TURNS-1);var y := clampf((lift+.6)/1.2,0.0,.9999)*(LEVELS-1)
	var i := int(x);var j := int(y);var at := j*TURNS+i
	return lerpf(lerpf(map[at],map[at+1],x-i),lerpf(map[at+TURNS],map[at+TURNS+1],x-i),y-j)

## Height of the worst wound, or -1: that is where the trunk breaks on landing.
static func worst(wounds: Array) -> float:
	var best := [-1.0,30.0]
	for wound in wounds:
		if wound[1]>best[1]: best = wound
	return best[0]
