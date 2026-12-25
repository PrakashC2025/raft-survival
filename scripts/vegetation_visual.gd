extends RefCounted
## Shared lightweight materials. Only visual surfaces change; trunk collision,
## fruit sockets and saved transforms keep their existing geometry.

static var _leaves: ShaderMaterial
static var _crowns: Array[ShaderMaterial] = []
## Crowns nearer than this show every leaflet; farther ones are baked cards.
const CROWN_NEAR := {0:12.0,1:8.0,2:12.0,3:17.0,4:24.0}
## Heights are measured to where the first palm model ended, so island and
## planted trees, their fruit and old saves keep the size they always had.
const CROWN_BOX := AABB(Vector3(-.82,.63,-.47),Vector3(1.45,.82,.93))
static var _bark: ShaderMaterial
static var _grass_tuft: ArrayMesh
static var _fronds: ArrayMesh
static var _crop_leaves: Dictionary = {}

static func apply_crop(root: Node3D) -> void:
	# Preserve the owner's leaf textures and normals. Diffuse transmission gives
	# thin leaves a softer underside without expensive subsurface effects.
	for candidate in root.find_children("*","MeshInstance3D",true,false):
		var part := candidate as MeshInstance3D
		if part.mesh == null: continue
		for surface in part.mesh.get_surface_count():
			var original := part.get_active_material(surface) as StandardMaterial3D
			if original == null: continue
			var label := (str(part.name)+original.resource_name).to_lower()
			var tint := original.albedo_color
			if not (label.contains("leaf") or label.contains("leav") or tint.g>tint.r*1.2):continue
			if not _crop_leaves.has(original):
				var leaf := original.duplicate() as StandardMaterial3D
				leaf.roughness=0.83;leaf.metallic=0.0;leaf.metallic_specular=0.18
				leaf.cull_mode=BaseMaterial3D.CULL_DISABLED
				leaf.backlight_enabled=true;leaf.backlight=Color(0.10,0.16,0.035)
				_crop_leaves[original]=leaf
			part.set_surface_override_material(surface,_crop_leaves[original])

static func palm_fronds() -> ArrayMesh:
	if _fronds != null:
		return _fronds
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for frond in range(8):
		var angle := float(frond) * TAU / 8.0
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-sin(angle), 0.0, cos(angle))
		var length := 0.48 + sin(float(frond) * 2.1) * 0.045
		for segment in range(10):
			var t := float(segment + 1) / 11.0
			var center := outward * length * t + Vector3.UP * (sin(t * PI) * 0.09 - t * t * 0.065)
			var leaflet_length := 0.018 + sin(t * PI) * 0.12
			for sign_value in [-1.0, 1.0]:
				var across: Vector3 = side * float(sign_value)
				var front := center + outward * 0.035 + across * leaflet_length * 0.45 + Vector3.UP * 0.006
				var tip := center - outward * 0.022 + across * leaflet_length - Vector3.UP * 0.008
				var back := center - outward * 0.032 + across * leaflet_length * 0.43
				_leaf_triangle(builder, center, front, tip)
				_leaf_triangle(builder, center, tip, back)
		for segment in range(8):
			var a := float(segment) / 8.0
			var b := float(segment + 1) / 8.0
			var pa := outward * length * a + Vector3.UP * (sin(a * PI) * 0.09 - a * a * 0.065)
			var pb := outward * length * b + Vector3.UP * (sin(b * PI) * 0.09 - b * b * 0.065)
			_leaf_triangle(builder, pa - side * 0.008, pb - side * 0.003, pa + side * 0.008)
			_leaf_triangle(builder, pa + side * 0.008, pb - side * 0.003, pb + side * 0.003)
	builder.generate_normals()
	_fronds = builder.commit()
	return _fronds

static func _leaf_triangle(builder: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var vertices: Array[Vector3] = [a, b, c]
	if (b - a).cross(c - a).dot(Vector3.UP) > 0.0:
		vertices[1] = c
		vertices[2] = b
	for point in vertices:
		builder.set_uv(Vector2(point.x, point.z))
		builder.add_vertex(point)

static func grass_tuft() -> ArrayMesh:
	if _grass_tuft != null:
		return _grass_tuft
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in range(3):
		var angle := float(blade) * 2.4
		var side := Vector3(cos(angle), 0.0, sin(angle))
		var lean := Vector3(-sin(angle), 0.0, cos(angle))
		var height: float = [0.30, 0.38, 0.27][blade]
		for segment in range(4):
			var a := float(segment) / 4.0
			var b := float(segment + 1) / 4.0
			var pa := Vector3.UP * height * a + lean * 0.09 * a * a
			var pb := Vector3.UP * height * b + lean * 0.09 * b * b
			var wa := 0.023 * (1.0 - a * a)
			var wb := 0.023 * (1.0 - b * b)
			var vertices: Array[Vector3] = [pa - side * wa, pb - side * wb, pa + side * wa,
				pa + side * wa, pb - side * wb, pb + side * wb]
			var heights: Array[float] = [a, b, a, a, b, b]
			var sides: Array[float] = [0.0, 0.0, 1.0, 1.0, 0.0, 1.0]
			for vertex in range(6):
				builder.set_color(Color(heights[vertex], heights[vertex], heights[vertex], 1.0))
				builder.set_uv(Vector2(sides[vertex], heights[vertex]))
				builder.add_vertex(vertices[vertex])
	builder.generate_normals()
	_grass_tuft = builder.commit()
	return _grass_tuft

static func apply_palm(root: Node3D) -> void:
	if _leaves == null:
		_leaves = ShaderMaterial.new()
		_leaves.shader = preload("res://shaders/palm_leaf.gdshader")
		_bark = ShaderMaterial.new()
		_bark.shader = preload("res://shaders/palm_bark.gdshader")
	for candidate in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var original := mesh_instance.get_active_material(surface)
			if original == null:
				original = mesh_instance.mesh.surface_get_material(surface)
			var tex: Texture2D = null
			if str(mesh_instance.name).begins_with("leafs"):
				_dress_crown(mesh_instance,surface);continue
			if original is BaseMaterial3D:
				tex = (original as BaseMaterial3D).albedo_texture
			var node_name := str(mesh_instance.name).to_lower()
			var label := node_name
			if original != null:
				label += original.resource_name.to_lower()
			if tex != null:
				# Trunk, fibre collar and nuts keep the owner's own photographs.
				continue
			if label.contains("leaf"):
				mesh_instance.mesh = palm_fronds()
				mesh_instance.set_surface_override_material(surface, _leaves)
				mesh_instance.extra_cull_margin = maxf(mesh_instance.extra_cull_margin, 0.3)
			elif label.contains("palm") or label.contains("bark"):
				mesh_instance.set_surface_override_material(surface, _bark)

static func crown_near() -> float:
	var tree := Engine.get_main_loop() as SceneTree
	var settings := tree.root.get_node_or_null("GameSettings") if tree!=null else null
	return float(CROWN_NEAR.get(int(settings.call("profile_index")) if settings!=null else 2,12.0))

## One crown, two drawings: folded leaflets close by, curved cards beyond. Only
## one of them is ever drawn. The cards always throw the shadow.
static func _dress_crown(part: MeshInstance3D, surface: int) -> void:
	if _crowns.is_empty():
		for far in 2:
			var mat := ShaderMaterial.new();mat.shader = preload("res://shaders/palm_leaf.gdshader")
			var picture: Texture2D = preload("res://textures/foliage/palm_frond.png")
			mat.set_shader_parameter("grown",true);mat.set_shader_parameter("card",far==1)
			mat.set_shader_parameter("card_texture",picture);mat.set_shader_parameter("use_albedo_texture",true);mat.set_shader_parameter("albedo_texture",picture)
			_crowns.append(mat)
	var is_far := part.name=="leafs_far"
	part.set_surface_override_material(surface,_crowns[1 if is_far else 0])
	part.extra_cull_margin = maxf(part.extra_cull_margin,.3)
	if part.has_meta("crown"): return
	part.set_meta("crown",true)
	part.add_to_group("palm_crown")
	# The distance is taken from the middle of the box: one box for all, or a
	# crown could drop out for a step where near and far meet.
	var twin := part.get_parent().get_node_or_null("leafs_far") as MeshInstance3D
	if twin!=null: part.custom_aabb = twin.mesh.get_aabb()
	if is_far:
		var shade := part.duplicate() as MeshInstance3D;shade.name = "leafs_shade"
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		part.get_parent().add_child(shade);_crown_ranges(shade,crown_near())
	else: part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crown_ranges(part,crown_near())

static func _crown_ranges(part: MeshInstance3D, near: float) -> void:
	var far := str(part.name)=="leafs_far"
	part.visibility_range_begin = near if far else 0.0
	if not far: part.visibility_range_end = near

## Called when the graphics choice changes.
static func refresh_crowns(tree: SceneTree) -> void:
	for part in tree.get_nodes_in_group("palm_crown"): _crown_ranges(part,crown_near())

static func local_bounds(root: Node3D) -> AABB:
	var found := false
	var lower := Vector3.ZERO
	var upper := Vector3.ZERO
	for candidate in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var relative := mesh_instance.transform
		var ancestor := mesh_instance.get_parent()
		while ancestor != null and ancestor != root:
			if ancestor is Node3D:
				relative = (ancestor as Node3D).transform * relative
			ancestor = ancestor.get_parent()
		if ancestor != root:
			continue
		var mesh_bounds := CROWN_BOX if str(mesh_instance.name).begins_with("leafs") else mesh_instance.mesh.get_aabb()
		for corner in range(8):
			var point: Vector3 = relative * mesh_bounds.get_endpoint(corner)
			if not found:
				lower = point
				upper = point
				found = true
			else:
				lower = lower.min(point)
				upper = upper.max(point)
	return AABB(lower, upper - lower) if found else AABB()


