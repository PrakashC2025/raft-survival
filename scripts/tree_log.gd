extends StaticBody3D
## The trunk of a felled tree. Bare hands lift it onto the shoulder; an axe cuts
## it exactly where the reticle points, so the survivor decides how many pieces
## there are and how long each is. Short pieces go in the bag as firewood.
## A felled tree keeps its own model at its full size (`look`); the plain
## cylinder is only for a log that never was a tree here.
const SPLIT := preload("res://scripts/wood_split.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const LEAST := .35                   # nothing shorter than this is cut off
const SHORT := .95                   # a piece the hand can pocket as firewood
const MOST := 24
const HEAVY := .80                  # cubic metres; more than this nobody lifts
const required_tool := "Axe"
var health := 1
var length := 3.0
var radius := .15
var carried := false
var _parts: Array[MeshInstance3D] = []
var _shape: CollisionShape3D
static var _bark: StandardMaterial3D
static var _wood: StandardMaterial3D

static func lay(base: Vector3, away: Vector3, height: float, thick: float) -> StaticBody3D:
	var tree := Engine.get_main_loop() as SceneTree
	if tree.current_scene==null: return null
	make_room(tree)
	var log_of: StaticBody3D = load("res://scripts/tree_log.gd").new()
	log_of.length = clampf(height*.55,1.6,4.2);log_of.radius = clampf(thick,.10,.24)
	tree.current_scene.add_child(log_of)
	var flat := Vector3(away.x,0,away.z).normalized()
	if flat.length()<.5: flat = Vector3.FORWARD
	# Bullet holes go down with the trunk instead of hanging in the air.
	var effects: Node = log_of._effects()
	if effects!=null: effects.clear_marks(base,1.0,height+1.0)
	log_of.settle(base+flat*(log_of.length*.5+.45),flat)
	return log_of

## The oldest far piece goes first, never one the survivor stands beside.
static func make_room(tree: SceneTree) -> void:
	var logs := tree.get_nodes_in_group("tree_log").filter(func(piece: Node) -> bool: return not piece.carried and not piece.is_queued_for_deletion())
	if logs.size()<MOST: return
	var player := tree.get_first_node_in_group("player") as Node3D
	var gone: Node3D = logs[0]
	if player!=null:
		for piece in logs:
			if piece.global_position.distance_to(player.global_position)>gone.global_position.distance_to(player.global_position)+12.0: gone = piece
	gone.queue_free()

## The tree itself stays where and how it fell. `fallen` is the lying model,
## already in the scene; the log takes it over. `break_at` is the height of the
## worst bullet wound: a cracked trunk snaps there as it lands.
static func lie(fallen: Node3D, high: float, thick: float, break_at: float = -1.0) -> StaticBody3D:
	var tree := Engine.get_main_loop() as SceneTree
	if tree.current_scene==null: return null
	make_room(tree)
	var log_of: StaticBody3D = load("res://scripts/tree_log.gd").new()
	var up := fallen.global_basis.y.normalized()
	log_of.length = high;log_of.radius = thick
	tree.current_scene.add_child(log_of)
	log_of.root_at = fallen.global_position
	log_of.global_transform = Transform3D(Basis.looking_at(-up,Vector3.UP),fallen.global_position+up*high*.5)
	log_of._wear(fallen,SPLIT.measure(log_of,fallen,high,thick))
	log_of._ride(log_of.root_at+Vector3.UP*.3)
	if break_at>.4 and break_at<log_of.length-.4: log_of.cut(fallen.global_position+up*break_at)
	return log_of

## May a tree grow again at this place? An old trunk is cleared once the
## survivor is well away; until then the seedling waits.
static func clear_for(tree: SceneTree, base: Vector3) -> bool:
	var player := tree.get_first_node_in_group("player") as Node3D
	var clear := true
	for piece in tree.get_nodes_in_group("tree_log"):
		if piece.carried or piece.is_queued_for_deletion() or not piece.root_at.is_finite() or piece.root_at.distance_to(base)>1.0: continue
		if player!=null and player.global_position.distance_to(piece.global_position)<45.0: clear = false
		else: piece.queue_free()
	return clear

var look: Node3D                     # the tree's own model
var line := []                       # [[middle, radius], ...] of the trunk in log space
var root_at := Vector3.INF           # where the tree stood
var _busy := false
var _solid: Array[CollisionShape3D] = []
var _wounds := []                    # [[z, damage], ...]

func _wear(model: Node3D, middle: Array) -> void:
	look = model;line = middle
	if model.get_parent()!=self: model.reparent(self)
	if not line.is_empty():
		var foot := -length*.5
		var end: float = line[-1][0].z+.25
		length = maxf(LEAST*2.0,end-foot)
		# Keep the origin in the middle of what is left.
		var shift := (foot+end)*.5
		global_position += global_basis.z*shift;look.position.z -= shift
		for entry in line: entry[0].z -= shift
		radius = line[mini(1,line.size()-1)][1]
	for part in _parts: part.hide()
	_solids();_centre()

## Up to four straight cylinders follow a curved trunk.
func _solids() -> void:
	for shape in _solid: shape.queue_free()
	_solid.clear();_shape.disabled = not line.is_empty()
	if line.is_empty(): return
	var count := clampi(ceili(length/2.0),1,4)
	for index in count:
		var a := middle_at(-length*.5+length*index/count);var b := middle_at(-length*.5+length*(index+1)/count)
		var shape := CollisionShape3D.new();var tube := CylinderShape3D.new()
		tube.height = a[0].distance_to(b[0]);tube.radius = maxf(.05,(a[1]+b[1])*.5);shape.shape = tube
		var way: Vector3 = (b[0]-a[0]).normalized()
		shape.transform = Transform3D(Basis(Quaternion(Vector3.UP,way)),(a[0]+b[0])*.5)
		add_child(shape);_solid.append(shape)

## Middle and radius of the trunk at a place along it.
func middle_at(z: float) -> Array:
	if line.is_empty(): return [Vector3(0,0,z),radius]
	var before: Array = line[0];var after: Array = line[-1]
	for entry in line:
		if entry[0].z<=z: before = entry
		elif entry[0].z>z: after = entry;break
	var span: float = after[0].z-before[0].z
	var t := clampf((z-before[0].z)/span,0.0,1.0) if span>.01 else 0.0
	var at: Vector3 = before[0].lerp(after[0],t);at.z = z
	return [at,lerpf(before[1],after[1],t)]

func _ready() -> void:
	name = "TreeLog"
	collision_layer = 3;collision_mask = 0
	add_to_group("tree_log")
	if _bark==null:
		_bark = StandardMaterial3D.new();_bark.albedo_texture = preload("res://textures/foliage/bark_tone.png");_bark.albedo_color = Color(.52,.40,.29)
		_bark.normal_enabled = true;_bark.normal_texture = preload("res://textures/foliage/bark_normal.png");_bark.roughness = .95;_bark.uv1_scale = Vector3(2,3,1)
		_wood = StandardMaterial3D.new();_wood.albedo_color = Color(.80,.62,.40);_wood.roughness = .85
	_shape = CollisionShape3D.new();_shape.shape = CylinderShape3D.new();_shape.rotation.x = PI*.5;add_child(_shape)
	for index in 5:
		var part := MeshInstance3D.new();part.mesh = CylinderMesh.new() if index<3 else TorusMesh.new()
		part.rotation.x = PI*.5;part.material_override = _bark if index==0 else _wood;part.visibility_range_end = 70.0
		add_child(part);_parts.append(part)
	_shape_up()

func _shape_up() -> void:
	(_shape.shape as CylinderShape3D).radius = radius;(_shape.shape as CylinderShape3D).height = length
	var trunk := _parts[0].mesh as CylinderMesh
	trunk.top_radius = radius*.92;trunk.bottom_radius = radius;trunk.height = length;trunk.radial_segments = 14;trunk.cap_top = false;trunk.cap_bottom = false
	for side in 2:
		var face := _parts[1+side].mesh as CylinderMesh
		face.top_radius = radius*(.93 if side==0 else 1.0)-.004;face.bottom_radius = face.top_radius;face.height = .012;face.radial_segments = 14
		_parts[1+side].position.z = (length*.5-.006)*(1.0 if side==0 else -1.0)
		var ring := _parts[3+side].mesh as TorusMesh       # a growth ring on each cut end
		ring.inner_radius = radius*.50;ring.outer_radius = radius*.56;ring.rings = 14;ring.ring_segments = 4
		_parts[3+side].position.z = length*.5*(1.0 if side==0 else -1.0)
		_parts[3+side].scale.y = .3

## Lies on the ground under both ends.
var _deck: Node3D                    # the raft it lies on, and where on it
var _on_deck := Transform3D.IDENTITY
var _afloat := false
func _physics_process(_delta: float) -> void:
	if carried: return
	if is_instance_valid(_deck): global_transform = (_deck.global_transform*_on_deck).orthonormalized()
	elif _afloat:
		var sea := get_tree().get_first_node_in_group("ocean")
		if sea!=null: global_position.y = float(sea.call("get_height",global_position))-radius*.3
	else: set_physics_process(false)

func settle(centre: Vector3, along: Vector3) -> void:
	_settle(centre,along)
	_ride(global_position)

func _ride(from: Vector3) -> void:
	var below := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*(radius+.5),1,[get_rid()]))
	var under: Node = below.get("collider")
	while under!=null and not under.is_in_group("raft"): under = under.get_parent()
	_deck = under as Node3D
	if _deck!=null: _on_deck = _deck.global_transform.affine_inverse()*global_transform
	set_physics_process(_deck!=null or _afloat)

func _settle(centre: Vector3, along: Vector3) -> void:
	var flat := Vector3(along.x,0,along.z).normalized()
	_afloat = false
	var ends: Array[Vector3] = []
	for side in [1.0,-1.0]:
		var at: Vector3 = centre+flat*length*.42*float(side)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.6,at+Vector3.DOWN*12.0,1,[get_rid()]))
		ends.append(hit.position if not hit.is_empty() else Vector3(at.x,NAN,at.z))
	# An end over nothing: the log balances on what is under its middle, or floats.
	if is_nan(ends[0].y) or is_nan(ends[1].y):
		var under := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(centre+Vector3.UP*1.6,centre+Vector3.DOWN*12.0,1,[get_rid()]))
		var rest_on: float = under.position.y if not under.is_empty() else -4.0
		for end in 2: ends[end].y = rest_on
	var way := (ends[0]-ends[1]).normalized()
	global_transform = Transform3D(Basis.looking_at(-way,Vector3.UP),(ends[0]+ends[1])*.5+Vector3.UP*radius*.9)
	var sea := get_tree().get_first_node_in_group("ocean")
	if sea==null: return
	var level := float(sea.call("get_height",global_position))-radius*.3
	if global_position.y>=level: return
	global_position.y = level;_afloat = true
	var effects := _effects()
	if effects!=null: effects.surfaces.splash(global_position,Vector3.DOWN*6.0,.45)

func _effects() -> Node:
	var player := get_tree().get_first_node_in_group("player")
	var effects: Node = player.get_node("RobotDirector").effects if player!=null else null
	return effects if is_instance_valid(effects) and effects.surfaces!=null else null

func firewood() -> int: return maxi(1,roundi(length*2.0))

func interaction_caption() -> String:
	var player := get_tree().get_first_node_in_group("player")
	if player!=null and SPLIT.CUTTERS.has(str(player.get("active_item"))): return "CUT HERE" if length>=LEAST*2.0 else "TAKE WOOD"
	if length<SHORT: return "TAKE WOOD"
	return "LIFT LOG" if can_lift() else "CUT IT SHORTER TO LIFT"

func can_lift() -> bool: return length<=4.4 and PI*radius*radius*length<=HEAVY

func interact_survival(actor: Node3D) -> void:
	if carried: return
	var cutter := SPLIT.CUTTERS.has(str(actor.get("active_item")))
	if length<LEAST*2.0 or (length<SHORT and not cutter): _pocket(actor)
	elif cutter: SPLIT.chop_with(actor)
	elif not can_lift():
		if not actor.get_node("SurvivorMoves").take_tool("Axe"): actor.call("_hud_toast","TOO HEAVY · CUT IT WITH AN AXE OR SWORD")
	else: actor.get_node("SurvivorMoves").call("lift",self)

func _pocket(actor: Node3D) -> void:
	if not Inventory.try_exchange({},{"Wood":firewood()}): actor.call("_hud_toast","BAG FULL");return
	Inventory.notify_pickup("Wood",firewood())
	actor.call("play_action","grab",.6,global_position,"Wood");actor.call("_queue_save")
	queue_free()

func tool_hit(actor: Node3D, item: String) -> bool:
	if carried or not SPLIT.CUTTERS.has(item) or actor.global_position.distance_to(global_position)>length*.5+4.0: return false
	if length<LEAST*2.0: _pocket(actor);return true
	return cut(actor.get("aim_point"),actor)!=null

## A blade parts it at once where it lands. A bullet leaves a hole; holes close
## together open a crack, and the crack goes on until the log breaks there.
func shake_tree(damage: float, _from: Vector3, at: Vector3 = Vector3.INF, kind: String = "blow") -> bool:
	if carried: return false
	if not at.is_finite() or length<LEAST*2.0: return true
	if kind=="blade": cut(at,get_tree().get_first_node_in_group("player"));return true
	var here := clampf(to_local(at).z,-length*.5+LEAST,length*.5-LEAST)
	var spot := -1
	for index in _wounds.size():
		if absf(_wounds[index][0]-here)<.30: spot = index
	if spot<0:
		if _wounds.size()>=6: _wounds.pop_front();SPLIT.clear_cracks(self)
		_wounds.append([here,0.0,[],Vector3.ZERO,PackedFloat32Array()]);spot = _wounds.size()-1
	_wounds[spot][1] += damage*float(SPLIT.SNAP.get(kind,.5))
	var middle := middle_at(_wounds[spot][0])
	var open: float = _wounds[spot][1]/SPLIT.strength(middle[1])
	var place: Vector3 = to_global(middle[0])
	if open>=1.0:
		var player := get_tree().get_first_node_in_group("player")
		if cut(place,player)!=null:
			var effects := _effects()
			if effects!=null: effects.dust(place,.8);effects.surfaces.wood(place,Vector3.UP,1500.0)
		return true
	if _wounds[spot][3]==Vector3.ZERO: _wounds[spot][3] = global_basis.inverse()*(at-place)*Vector3(1,1,0);_wounds[spot][4] = SPLIT.bark_map(self,look,to_local(place),(_wounds[spot][3] as Vector3).normalized(),Vector3.BACK,middle[1])
	var out: Vector3 = (global_basis*(_wounds[spot][3] as Vector3)).normalized()
	if kind=="bullet": SPLIT._add_hole(_wounds[spot][2],Vector2(clampf(out.signed_angle_to(at-place,global_basis.z),-1.3,1.3),clampf(to_local(at).z-_wounds[spot][0],-.3,.3)))
	SPLIT.crack(self,place+out*middle[1],out,global_basis.z,middle[1],clampf(open,.08,1.0),"Crack%d"%int((_wounds[spot][0]+50.0)*100.0),_wounds[spot][2],_wounds[spot][4])
	return true

## Two logs where there was one; returns the new one.
func cut(at: Vector3, actor: Node3D = null) -> StaticBody3D:
	if length<LEAST*2.0 or _busy: return null
	var here := clampf(to_local(at).z,-length*.5+LEAST,length*.5-LEAST)
	for child in get_children(): if child.has_method("settle") and child.is_in_group("fruit_crown"): child.spill();child.queue_free()
	var along := global_basis.z
	var first := here+length*.5;var second := length-first
	var tail := global_position-global_basis.z*length*.5
	var other: StaticBody3D = load("res://scripts/tree_log.gd").new()
	other.length = second;other.radius = radius*.97;other.root_at = root_at
	make_room(get_tree())
	get_parent().add_child(other)
	if look!=null: _part_look(other,here,first,second)
	else:
		other.settle(tail+along*(first+second*.5+.05),along)
		length = first;_shape_up();settle(tail+along*(first*.5-.05),along)
	_wounds.clear();SPLIT.clear_cracks(self)
	var effects := _effects()
	if effects!=null and effects.has_method("clear_marks"): effects.clear_marks(at-Vector3.UP*(radius+.2),length*.5+.5,radius*2.0+.6)
	if actor!=null:
		actor.call("play_world_sfx",CONTACT.pick("wood"),-4.0,at)
		if effects!=null: effects.surfaces.wood(at,Vector3.UP,500.0)
	return other

## The model is parted on a worker, so a cut never holds up a frame.
func _part_look(other: StaticBody3D, here: float, first: float, second: float) -> void:
	var old := length
	var near := middle_at(here)
	var lines := [[],[]]
	for entry in line: lines[int(entry[0].z>here)].append(entry)
	for side in 2:
		if (lines[side] as Array).is_empty(): lines[side].append([near[0],near[1]])
	var way := global_transform
	other.global_transform = Transform3D(way.basis,way*Vector3(0,0,here+second*.5))
	var low := -old*.5+first*.5;var high := here+second*.5
	for data in [[self,lines[0],low,first],[other,lines[1],high,second]]:
		var piece: StaticBody3D = data[0]
		piece.line = data[1].map(func(entry: Array) -> Array: return [entry[0]-Vector3(0,0,data[2]),entry[1]])
		piece.length = data[3];piece.radius = piece.middle_at(-piece.length*.25)[1]
		for part in piece._parts: part.hide()
		piece._busy = true
	# Cut ends made earlier stay with the piece they belong to.
	for child in get_children():
		if not str(child.name).begins_with("Cap"): continue
		if float(child.get_meta("z"))+child.position.z>here: child.reparent(other)
		else: child.position.z -= low
	global_position = way*Vector3(0,0,low)
	look.position.z -= low
	_solids();other._solids()
	var jobs := SPLIT.gather(self,look)
	var keep: WeakRef = weakref(self);var new_one: WeakRef = weakref(other)
	var here_now := here-low
	var ticket := [0]
	ticket[0] = WorkerThreadPool.add_task(func() -> void:
		var made := SPLIT.part(jobs,here_now)
		_deliver.call_deferred(ticket,keep,new_one,made,here_now,low-high),true,"part a trunk")

static func _deliver(ticket: Array, keep: WeakRef, new_one: WeakRef, made: Dictionary, face: float, shift: float) -> void:
	WorkerThreadPool.wait_for_task_completion(ticket[0])
	if keep.get_ref()!=null: keep.get_ref()._parted(made,0,Transform3D.IDENTITY,face)
	if new_one.get_ref()!=null: new_one.get_ref()._parted(made,1,Transform3D(Basis.IDENTITY,Vector3(0,0,shift)),face+shift)

func _parted(made: Dictionary, side: int, shift: Transform3D, face: float) -> void:
	_busy = false
	if look!=null: look.queue_free()
	look = SPLIT.build(self,made.sides[side],shift)
	# Pale wood with year rings on every limb the cut went through.
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK if side==0 else Vector3.FORWARD)
	for edges: PackedVector2Array in made.faces:
		var middle := Vector2.ZERO
		for point in edges: middle += point/edges.size()
		for band in 8:
			var r0 := band/8.0;var r1 := (band+1)/8.0
			st.set_color(Color(.30,.21,.14) if band==7 else (Color(.74,.56,.36) if band%2==0 else Color(.65,.47,.29)))
			for index in range(0,edges.size(),2):
				var a := edges[index]-middle;var b := edges[index+1]-middle
				for point: Vector2 in [a*r0,a*r1,b*r1,a*r0,b*r1,b*r0]: st.add_vertex(Vector3(middle.x+point.x,middle.y+point.y,face))
	if not (made.faces as Array).is_empty():
		var cap := MeshInstance3D.new();cap.name = "Cap";cap.mesh = st.commit();cap.material_override = _face();cap.visibility_range_end = 60.0;cap.set_meta("z",face)
		add_child(cap)
	_centre()
	if not carried: settle(global_position,global_basis.z)

## Puts the origin back on the middle of the trunk (a curved piece moves off it).
func _centre() -> void:
	var off := Vector3.ZERO
	for entry in line: off += Vector3(entry[0].x,entry[0].y,0)/line.size()
	if off.length()<.02: return
	for entry in line: entry[0] -= off
	for child in get_children():
		if child is Node3D and child!=_shape and not (child is MeshInstance3D and child in _parts): child.position -= off
	global_position += global_basis*off

static var _faces: StandardMaterial3D
static func _face() -> StandardMaterial3D:
	if _faces==null: _faces = StandardMaterial3D.new();_faces.vertex_color_use_as_albedo = true;_faces.vertex_color_is_srgb = true;_faces.roughness = .9;_faces.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _faces
