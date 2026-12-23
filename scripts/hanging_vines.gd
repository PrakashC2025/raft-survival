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
	for index in hangs.size():
		var length: float = hangs[index][1]
		var wide := clampf(length*.55,.9,2.2)
		batch.set_instance_transform(index,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(wide,length,wide)),hangs[index][0]))
		batch.set_instance_custom_data(index,Color(rng.randf(),rng.randf(),0,0))
	var node := MultiMeshInstance3D.new()
	node.name = label;node.multimesh = batch;node.material_override = material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 2.0
	node.visibility_range_end = sight
	parent.add_child(node);return node
