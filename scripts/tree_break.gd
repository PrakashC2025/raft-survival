extends Node3D
## A trunk that breaks: the roots and the stump stay fast in the ground, and only
## what stood above the break comes down (tree_fall.gd turns it on the break).
## The model is parted on a worker, so nothing waits for it. Roots that hung from
## the limbs come loose and lie down along the ground with the fallen crown.
signal struck(speed: float, at: Vector3)
signal finished
const SPLIT := preload("res://scripts/wood_split.gd")
const FALL := preload("res://scripts/tree_fall.gd")
const VINES := preload("res://scripts/hanging_vines.gd")
var top: Node3D                      # what falls, origin at the break
var stump: Node3D
var high := 5.0                      # metres of the whole tree
var at_height := .5
var radius := .2
var _away := Vector3.FORWARD
var _look: Node3D
var _parts: Array[MeshInstance3D] = []

## `look` is the standing model, already without its fruit; this takes it over.
## `cut` is where the wound was, or below zero for the usual height.
static func snap(parent: Node3D, look: Node3D, base: Vector3, height: float, thick: float, away: Vector3, cut: float) -> Node3D:
	var made = load("res://scripts/tree_break.gd").new()
	made.name = "TreeBreak";made.high = height;made.radius = thick;made._away = away;made._look = look
	made.at_height = clampf(cut,.25,maxf(.3,height*.45)) if cut>0.0 else clampf(height*.08,.35,.7)
	parent.add_child(made);made.global_transform = Transform3D(Basis.IDENTITY,base)
	made._begin();return made

func _begin() -> void:
	stump = Node3D.new();stump.name = "Stump";add_child(stump)
	# z runs up the trunk from the ground, as wood_split.gd wants it.
	stump.transform = Transform3D(Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP),Vector3.ZERO)
	top = Node3D.new();top.name = "FelledTree";add_child(top);top.position.y = at_height
	var keep := _look.global_transform
	if _look.get_parent()!=null: _look.reparent(top)
	else: top.add_child(_look);_look.global_transform = keep
	var into := stump.global_transform.affine_inverse();var jobs := []
	for part in SPLIT.parts_of(_look):
		if part.name=="Strands" or part.name=="PropRoots": continue
		var woody := false
		for surface in part.mesh.get_surface_count(): woody = woody or SPLIT.is_wood(part,surface)
		var box: AABB = (into*part.global_transform)*part.get_aabb()
		if not woody or box.position.z>at_height: continue
		_parts.append(part)
		for surface in part.mesh.get_surface_count():
			jobs.append({"turn":into*part.global_transform,"arrays":load("res://scripts/mesh_reader.gd").arrays(part.mesh,surface),"wood":SPLIT.is_wood(part,surface),"paint":part.get_active_material(surface),
				"far":part.visibility_range_end,"shadow":part.cast_shadow,"name":str(part.name)})
	_dirt()
	if jobs.is_empty(): _go();return
	var here := at_height;var ticket := [0];var me: WeakRef = weakref(self)
	ticket[0] = WorkerThreadPool.add_task(func() -> void:
		var made := SPLIT.part(jobs,here)
		_deliver.call_deferred(ticket,me,made),true,"break a trunk")

static func _deliver(ticket: Array, me: WeakRef, made: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(ticket[0])
	if me.get_ref()!=null: me.get_ref()._parted(made)

func _parted(made: Dictionary) -> void:
	for part in _parts:
		if is_instance_valid(part): part.get_parent().remove_child(part);part.queue_free()
	_parts.clear()
	SPLIT.build(stump,made.sides[0],Transform3D.IDENTITY)
	var upper := Node3D.new();upper.name = "Wood";top.add_child(upper);upper.transform = stump.transform
	SPLIT.build(upper,made.sides[1],Transform3D(Basis.IDENTITY,Vector3(0,0,-at_height)))
	_splinters(stump,made.faces,at_height,1.0);_splinters(upper,made.faces,0.0,-1.0)
	_go()

## Torn wood on both sides of the break: pale fibres of uneven length.
func _splinters(holder: Node3D, faces: Array, z: float, way: float) -> void:
	if faces.is_empty(): return
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var random := RandomNumberGenerator.new();random.seed = int(high*100.0)
	for edges: PackedVector2Array in faces:
		var middle := Vector2.ZERO;var reach := 0.0
		for point in edges: middle += point/edges.size()
		for point in edges: reach = maxf(reach,point.distance_to(middle))
		for index in range(0,edges.size(),2):
			for step in 3:
				var r0 := step/3.0;var r1 := (step+1)/3.0
				var a := edges[index]-middle;var b := edges[index+1]-middle;var tone := Color(.72,.54,.34).lerp(Color(.42,.29,.18),random.randf()*.7)
				for point: Vector2 in [a*r0,a*r1,b*r1,a*r0,b*r1,b*r0]:
					var lift := .0 if point.length()>reach*.97 else sin(point.x*91.0+point.y*57.0)*.5+.5
					st.set_color(tone);st.set_normal(Vector3(0,0,way));st.add_vertex(Vector3(middle.x+point.x,middle.y+point.y,z+way*lift*minf(.09,reach*.4)))
		for spike in 9:
			var a := random.randf()*TAU;var foot := middle+Vector2.from_angle(a)*reach*random.randf_range(.25,.85);var wide := reach*random.randf_range(.07,.16)
			var tip := Vector3(foot.x,foot.y,z+way*minf(.30,reach)*random.randf_range(.45,1.15))
			for side in 4:
				var p := foot+Vector2.from_angle(TAU*side/4.0+a)*wide;var q := foot+Vector2.from_angle(TAU*(side+1)/4.0+a)*wide
				for point: Vector3 in [Vector3(p.x,p.y,z),Vector3(q.x,q.y,z),tip]:
					st.set_color(Color(.80,.62,.41) if point==tip else Color(.55,.39,.24));st.set_normal(Vector3((p.x+q.x)*.5-foot.x,(p.y+q.y)*.5-foot.y,wide*.4).normalized());st.add_vertex(point)
	var cap := MeshInstance3D.new();cap.name = "Torn";cap.mesh = st.commit();cap.material_override = preload("res://scripts/tree_log.gd")._face();cap.visibility_range_end = 60.0
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;holder.add_child(cap)

## Bare, heaved earth round the foot; no grass grows against a broken stump.
static var _soil: ShaderMaterial
func _dirt() -> void:
	if _soil==null: _soil = ShaderMaterial.new();_soil.shader = preload("res://shaders/bare_soil.gdshader")
	var reach := clampf(radius*2.2+.35,.6,1.7);var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var space := get_world_3d().direct_space_state
	var rings := [];var skip: Array[RID] = []
	if get_parent() is CollisionObject3D: skip.append(get_parent().get_rid())
	for ring in 3:
		var row := []
		for step in 10:
			var way := Vector2.from_angle(TAU*step/10.0)*reach*(ring/2.0)
			var from := global_position+Vector3(way.x,.8,way.y);var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*1.8,1,skip))
			row.append(Vector3(way.x,(hit.position.y-global_position.y if not hit.is_empty() else 0.0)+[.07,.05,.012][ring],way.y))
		rings.append(row)
	for ring in 2:
		for step in 10:
			var next := (step+1)%10
			for corner in [[ring,step],[ring+1,step],[ring+1,next],[ring,step],[ring+1,next],[ring,next]]:
				st.set_normal(Vector3.UP);st.set_color(Color(1,1,1,1.0-corner[0]*.5));st.add_vertex(rings[corner[0]][corner[1]])
	var soil := MeshInstance3D.new();soil.name = "Soil";soil.mesh = st.commit();soil.material_override = _soil;soil.visibility_range_end = 60.0
	soil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(soil)
	for garden in get_tree().get_nodes_in_group("low_plants"): garden.clear_plants(global_position,reach*.85)

func _go() -> void:
	var fall := FALL.fell(top,_away,maxf(1.0,high-at_height))
	fall.connect("struck",func(speed: float, at: Vector3) -> void: _drape();struck.emit(speed,at))
	fall.connect("finished",func() -> void: finished.emit())

## Hanging roots and cords are soft: they drop from where they hold on and lie
## along the ground instead of standing out stiffly in the air.
func _drape() -> void:
	var space := get_world_3d().direct_space_state
	for part in _look.find_children("*","MeshInstance3D",true,false) if is_instance_valid(_look) else []:
		if not part.has_meta("cords"): continue
		var cords: Array = part.get_meta("cords");var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var into: Transform3D = part.global_transform.affine_inverse()
		var flat: bool = part.name=="Strands";var size: float = part.global_basis.y.length()
		for index in cords.size():
			var cord: Array = cords[index]                      # [where it holds on, length, thickness]
			var from: Vector3 = part.global_transform*(cord[0] as Vector3);var long: float = float(cord[1])*size;var thick: float = float(cord[2])*size
			var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(from+Vector3.UP*2.5,from+Vector3.DOWN*9.0,1))
			var ground: float = under.position.y if not under.is_empty() else from.y-long
			var along := Vector3(sin(index*2.4),0,cos(index*2.4));from.y = maxf(from.y,ground+.05)
			var points := [];var left := long;var at := from;points.append(at)
			var drop := minf(left,from.y-ground-.03);at += Vector3.DOWN*drop+along*drop*.12;left -= drop;points.append(at)
			while left>.05:
				var step := minf(left,.55);left -= step
				along = along.rotated(Vector3.UP,sin(at.x*3.0+at.z*2.0)*.45);at += along*step
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.2,at+Vector3.DOWN*2.5,1))
				if not hit.is_empty(): at.y = hit.position.y+thick*.7+.02
				points.append(at)
			_tube(st,points,thick,into,flat)
		var mesh := st.commit()
		if mesh!=null and mesh.get_surface_count()>0: part.mesh = mesh;part.remove_meta("cords")

static func _tube(st: SurfaceTool, points: Array, thick: float, into: Transform3D, flat: bool) -> void:
	var sides := 2 if flat else 5;var rows := []
	for index in points.size():
		var way: Vector3 = (points[mini(index+1,points.size()-1)]-points[maxi(index-1,0)]).normalized()
		var right := way.cross(Vector3.UP if absf(way.y)<.8 else Vector3.RIGHT).normalized();var up := right.cross(way);var row := []
		for side in sides+1:
			var a := (PI if flat else TAU)*side/sides
			var out: Vector3 = right*(1.0-side) if flat else right*cos(a)+up*sin(a)
			row.append([into*(points[index]+out*thick),into.basis*(Vector3.UP if flat else out),Vector2(side/float(sides),index/float(maxi(1,points.size()-1)))])
		rows.append(row)
	for index in rows.size()-1:
		for side in sides:
			for corner in [[0,0],[1,0],[1,1],[0,0],[1,1],[0,1]]:
				var v: Array = rows[index+corner[0]][side+corner[1]]
				st.set_color(Color(.95,.93,.88,.0));st.set_normal((v[1] as Vector3).normalized());st.set_uv(v[2]);st.set_uv2(Vector2.ZERO);st.add_vertex(v[0])
