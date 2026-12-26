extends Node3D
## A frond, leaf, branch or tree top that was cut off (leaf_cut.gd). Leaves are
## held up by the air and sail down, wood drops. It turns as it falls, lies down
## flat on the real ground, or floats, and withers away after a while.
const LIES := 80.0
const MOST := 22
var velocity := Vector3.ZERO
var heavy := .3                      # 0 a leaf, 1 a log
var _spin := Vector3.ZERO
var _long := Vector3.RIGHT           # its own long and thin directions
var _thin := Vector3.UP
var _thick := .1
var _size := 1.0
var _state := 0                      # 0 falls, 1 lies down, 2 lies
var _age := 0.0
var _from := Quaternion.IDENTITY
var _to := Quaternion.IDENTITY
var _rest := Vector3.ZERO
var _start := Vector3.ZERO
var _floats := false

static func face_mesh(rim: PackedVector3Array, off: Vector3, normal: Vector3) -> ArrayMesh:
	var middle := Vector3.ZERO;for at in rim: middle += at/rim.size()
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var wide := .001
	for at in rim: wide = maxf(wide,at.distance_to(middle))
	for i in range(0,rim.size()-1,2):
		var a := rim[i];var b := rim[i+1]
		for order in [[middle,a,b],[middle,b,a]]:
			if ((order[1]-order[0]) as Vector3).cross(order[2]-order[0]).dot(normal)>0.0: continue
			for at: Vector3 in order:
				var out := at.distance_to(middle)/wide
				st.set_normal(normal);st.set_color(Color(.80,.62,.41).lerp(Color(.50,.35,.21),smoothstep(.75,1.0,out)));st.add_vertex(at-off+normal*.002)
	return st.commit()

static func let_go(world: Node, look: Node3D, parts: Array, piece: Dictionary, from: Vector3) -> Node3D:
	var old := world.get_tree().get_nodes_in_group("cut_piece")
	if old.size()>=MOST:
		# The smallest one that already lies there makes room, never a frond still falling.
		old.sort_custom(func(a: Node, b: Node) -> bool: return a._size-(100.0 if a._state==2 else 0.0)<b._size-(100.0 if b._state==2 else 0.0))
		old[0].remove_from_group("cut_piece");old[0].queue_free()
	var made: Node3D = load("res://scripts/cut_piece.gd").new();made.name = "CutPiece";made.add_to_group("cut_piece");made.add_to_group("lies_on_ground")
	world.add_child(made);var turn := look.global_transform;made.global_position = turn*(piece.middle as Vector3)
	var scale_of := turn.basis.get_scale().x
	for entry in piece.meshes:
		var part: Dictionary = parts[entry.p];var place: Transform3D = turn*(part.turn as Transform3D);var own: Vector3 = place.affine_inverse()*made.global_position
		var arrays: Array = entry.arrays;var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size(): points[i] -= own
		arrays[Mesh.ARRAY_VERTEX] = points
		# Cut off, it no longer moves with the tree's wind.
		if part.crown: arrays[Mesh.ARRAY_TEX_UV2] = _still(arrays[Mesh.ARRAY_TEX_UV2])
		elif not part.wood and arrays[Mesh.ARRAY_COLOR]!=null:
			var tint: PackedColorArray = arrays[Mesh.ARRAY_COLOR];for i in tint.size(): tint[i].a = 0.0
			arrays[Mesh.ARRAY_COLOR] = tint
		var mesh := ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);mesh.surface_set_material(0,part.paint)
		var node := MeshInstance3D.new();node.mesh = mesh;node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if piece.size*scale_of>.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 90.0;made.add_child(node);node.global_transform = Transform3D(place.basis,made.global_position)
	if piece.rim.size()>=6:
		var face := MeshInstance3D.new();face.mesh = face_mesh(piece.rim,piece.middle,piece.normal);face.material_override = preload("res://scripts/tree_log.gd")._face();face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		made.add_child(face);face.global_transform = Transform3D(turn.basis,made.global_position)
	made._long = (turn.basis*(piece.long as Vector3)).normalized();made._thin = (turn.basis*(piece.thin as Vector3)).normalized();made._thick = float(piece.thick)*scale_of;made._size = float(piece.size)*scale_of
	made.heavy = clampf(float(piece.wide)*scale_of*9.0,.0,1.0)
	var away := (made.global_position-from);away.y = 0.0;away = away.normalized() if away.length()>.1 else Vector3.FORWARD
	made.velocity = away*randf_range(.5,1.1)+Vector3.UP*.2
	# The cut end is the heavy one: it goes down first.
	made._spin = (made._long as Vector3).cross(Vector3.UP).normalized()*randf_range(.35,.8)*(1.0 if randf()<.75 else -1.0)+Vector3.UP*randf_range(-.6,.6)
	return made
static func _still(marks: Variant) -> Variant:
	if marks==null: return null
	var out: PackedVector2Array = marks
	for i in out.size(): out[i].x = 0.0
	return out

func wake(at: Vector3, reach: float) -> void:
	if _state!=2 or _floats or _age>LIES or Vector2(global_position.x-at.x,global_position.z-at.z).length()>reach+_size*.3: return
	_state = 0;_age = 0.0;velocity = Vector3.ZERO;_spin = Vector3.ZERO
func _physics_process(delta: float) -> void:
	_age += delta
	if _state==2:
		if _floats:
			var sea := get_tree().get_first_node_in_group("ocean");if sea!=null: global_position.y = float(sea.call("get_height",global_position))+.02
		if _age>LIES:
			scale = Vector3.ONE*maxf(.02,1.0-(_age-LIES)/3.0)
			if _age>LIES+3.0: queue_free()
		return
	if _state==1:
		var t := minf(1.0,_age/.38);var eased := t*t*(3.0-2.0*t)
		quaternion = _from.slerp(_to,eased);global_position = _start.lerp(_rest,minf(1.0,t*1.25))
		if t>=1.0: _state = 2;_age = 0.0
		return
	# Air: a leaf reaches some 3 m/s, a limb falls almost freely.
	var most := lerpf(2.9,22.0,heavy);var speed := velocity.length()
	velocity += (Vector3.DOWN*9.8-velocity*speed*9.8/(most*most))*delta
	if heavy<.35: velocity += global_basis.x*sin(_age*3.1)*1.3*(1.0-heavy)*delta      # it sails from side to side
	var next := global_position+velocity*delta;var turn := _spin.length()
	if turn>.01: quaternion = Quaternion(_spin/turn,turn*delta)*quaternion
	var sea := get_tree().get_first_node_in_group("ocean");var water := float(sea.call("get_height",next)) if sea!=null else -INF
	# How far it reaches down now.
	var low := absf((quaternion*_long).y)*_size*.55+absf((quaternion*_thin).y)*_thick*.5+.05
	var skip: Array[RID] = [];var actor := get_tree().get_first_node_in_group("player") as CollisionObject3D
	if actor!=null: skip.append(actor.get_rid())
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.1,next+Vector3.DOWN*low,1,skip)) if velocity.y<0.0 else {}
	if not hit.is_empty() and hit.normal.y<.45: velocity = velocity.slide(hit.normal)+hit.normal*.3;hit = {}
	if hit.is_empty() and next.y-low*.5<water: hit = {"position":Vector3(next.x,water,next.z),"normal":Vector3.UP};_floats = true
	global_position = next
	if hit.is_empty():
		if _age>30.0 or next.y<-80.0: queue_free()
		return
	_lie(hit,actor)

func _lie(hit: Dictionary, actor: Node) -> void:
	var up: Vector3 = hit.normal;var now := (quaternion*_thin).normalized()
	if now.dot(up)<0.0: now = -now
	_from = quaternion;_to = (Quaternion(now,up)*quaternion).normalized() if now.dot(up)<.9999 else quaternion
	_start = global_position;_rest = Vector3(global_position.x,hit.position.y,global_position.z)+up*maxf(.03,_thick*lerpf(.30,.75,heavy))
	var hard := absf(velocity.y);_state = 1;_age = 0.0
	if actor==null: return
	var audio := preload("res://scripts/contact_audio.gd");var director := actor.get_node_or_null("RobotDirector");var effects: Node = director.effects if director!=null and is_instance_valid(director.effects) else null
	if _floats:
		if effects!=null and effects.surfaces!=null: effects.surfaces.splash(hit.position,velocity,.06+.25*heavy)
	else:
		actor.call("play_world_sfx",audio.pick_action("body_impact"),clampf(-24.0+hard*1.2+heavy*10.0,-24.0,-3.0),hit.position)
		if effects!=null and heavy>.4: effects.dust(hit.position,.5+heavy)
