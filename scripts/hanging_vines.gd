extends RefCounted
## Leafy vines that hang from branches and ledges. Every vine is one instance
## of a single 1 m mesh, stretched to its own length, so a whole forest of them
## is one draw call. The swinging is done in hanging_vine.gdshader.
static var _mesh: ArrayMesh
static var _material: ShaderMaterial

static func material() -> ShaderMaterial:
	if _material==null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/hanging_vine.gdshader")
	return _material

static func mesh() -> ArrayMesh:
	if _mesh!=null: return _mesh
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new();rng.seed = 4417
	var rings := 7;var sides := 3
	var bend := func(t: float) -> Vector3: return Vector3(sin(t*5.0)*.020,-t,cos(t*4.1)*.020-.02)
	for ring in rings:
		for side in sides:
			for corner in [[0,0],[1,0],[1,1],[0,0],[1,1],[0,1]]:
				var t := float(ring+corner[1])/rings;var a := TAU*float(side+corner[0])/sides
				var out := Vector3(cos(a),0,sin(a))
				st.set_color(Color(.5,0,0));st.set_normal(out);st.set_uv(Vector2(float(side+corner[0])/sides,t));st.set_uv2(Vector2(0,t))
				st.add_vertex(bend.call(t)+out*lerpf(.013,.004,t))
	for leaf in 16:
		var t := .05+.94*float(leaf)/15.0
		var a := float(leaf)*2.4+rng.randf_range(-.4,.4)
		var size := rng.randf_range(.055,.095)*lerpf(1.15,.6,t)
		var turn := Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,rng.randf_range(.5,1.1))
		var at: Vector3 = bend.call(t)+turn*Vector3(0,0,size*.9)
		var tone := rng.randf()
		for corner in [[-1,-1],[1,-1],[1,1],[-1,-1],[1,1],[-1,1]]:
			st.set_color(Color(tone,1,0));st.set_normal((turn*Vector3(corner[0]*.3,.6,1)).normalized())
			st.set_uv(Vector2(corner[0]*.5+.5,corner[1]*.5+.5));st.set_uv2(Vector2(0,t))
			st.add_vertex(at+turn*Vector3(corner[0]*size*.62,-corner[1]*size*.8,0))
	_mesh = st.commit();return _mesh

## `hangs` holds [point, length] pairs in the parent's space.
static func hang(parent: Node3D, hangs: Array, label: String, sight: float = 90.0) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D;batch.use_custom_data = true
	batch.mesh = mesh();batch.instance_count = hangs.size()
	var rng := RandomNumberGenerator.new();rng.seed = hash(label)
	var stands := [];var down := {}      # as they hang, and which lie on the ground
	for index in hangs.size():
		var length: float = hangs[index][1]
		var wide := clampf(length*.55,.9,2.2)
		stands.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(wide,length,wide)),hangs[index][0]));batch.set_instance_transform(index,stands[index])
		batch.set_instance_custom_data(index,Color(rng.randf(),rng.randf(),0,0))
	var node := MultiMeshInstance3D.new()
	node.name = label;node.multimesh = batch;node.material_override = material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 2.0
	node.visibility_range_end = sight
	node.set_meta("hangs",hangs);node.set_meta("stands",stands);node.set_meta("down",down);node.add_to_group("hanging_vines")
	parent.add_child(node);return node

## The vines round a tree that comes down drop to the ground and lie there.
static func let_go(tree: SceneTree, at: Vector3, reach: float, high: float, at_once: bool = false) -> void:
	for node: MultiMeshInstance3D in tree.get_nodes_in_group("hanging_vines"):
		var hangs: Array = node.get_meta("hangs");var picked := []
		for index in hangs.size():
			var root: Vector3 = node.to_global(hangs[index][0])
			if Vector2(root.x-at.x,root.z-at.z).length()<reach and root.y>at.y and root.y<at.y+high+1.0: picked.append(index)
		if picked.is_empty(): continue
		var batch := node.multimesh;var space := node.get_world_3d().direct_space_state;var moves := []
		for index in picked:
			var from: Transform3D = node.get_meta("stands")[index];var down: Dictionary = node.get_meta("down")
			if down.has(index): continue
			down[index] = true
			var root := node.to_global(from.origin);var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(root,root+Vector3.DOWN*14.0,1))
			var ground: Vector3 = hit.position+Vector3.UP*.04 if not hit.is_empty() else Vector3(root.x,at.y+.04,root.z)
			var way := Vector3(root.x-at.x,0,root.z-at.z).normalized();if way.length()<.5: way = Vector3.RIGHT
			var up: Vector3 = hit.get("normal",Vector3.UP);way = (way-up*way.dot(up)).normalized()
			var size := from.basis.get_scale()
			var flat := Transform3D(Basis(way.cross(up),-way,up).orthonormalized()*Basis.from_scale(size),node.to_local(ground))
			moves.append([index,from,flat,maxf(.2,sqrt(2.0*maxf(.1,root.y-ground.y)/9.8))])
			batch.set_instance_custom_data(index,Color(fposmod(index*.37,1.0),0,1.0,0))
		var place := func(time: float) -> void:
			for move in moves:
				var t := clampf(time/float(move[3]),0,1);var a: Transform3D = move[1];var b: Transform3D = move[2]
				var turn := Basis(a.basis.orthonormalized().get_rotation_quaternion().slerp(b.basis.orthonormalized().get_rotation_quaternion(),smoothstep(.35,1.0,t)))
				batch.set_instance_transform(move[0],Transform3D(turn*Basis.from_scale(a.basis.get_scale()),a.origin.lerp(b.origin,t*t)))
		if at_once: place.call(9.0)
		elif not moves.is_empty(): node.create_tween().tween_method(place,0.0,1.7,1.7)

## The tree has grown again, and its vines with it.
static func grow_back(tree: SceneTree, at: Vector3, reach: float) -> void:
	for node: MultiMeshInstance3D in tree.get_nodes_in_group("hanging_vines"):
		var hangs: Array = node.get_meta("hangs")
		for index in hangs.size():
			var root: Vector3 = node.to_global(hangs[index][0]);var down: Dictionary = node.get_meta("down")
			if not down.has(index) or Vector2(root.x-at.x,root.z-at.z).length()>=reach: continue
			down.erase(index);node.multimesh.set_instance_transform(index,node.get_meta("stands")[index]);node.multimesh.set_instance_custom_data(index,Color(fposmod(index*.37,1.0),0,0,0))
