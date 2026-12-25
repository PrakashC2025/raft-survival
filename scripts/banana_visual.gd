extends RefCounted
## Original banana pseudostem, broad ribbed leaves and exact shared fruit sockets.
const CROWN := Vector3(0.06,2.15,0)
const BUNCH := Vector3(0.56,1.70,0)
static var bunch_mesh: ArrayMesh
static var bunch_skin_surface := -1
static var leaf_mesh: ArrayMesh
static var leaf_material: StandardMaterial3D
static var stem_material: StandardMaterial3D
const ATLAS: Texture2D = preload("res://textures/ui/coastal_tree_atlas.png")
static var _blades := {}
## The photographed leaf on a folded, hanging blade; the plate version is still.
static func blade_material(growing: bool) -> ShaderMaterial:
	if not _blades.has(growing):
		var mat := ShaderMaterial.new();mat.shader = preload("res://shaders/palm_leaf.gdshader")
		mat.set_shader_parameter("use_albedo_texture",true);mat.set_shader_parameter("albedo_texture",ATLAS)
		mat.set_shader_parameter("leaf_radius",1.7);mat.set_shader_parameter("wind_strength",.07 if growing else 0.0);mat.set_shader_parameter("still",not growing)
		_blades[growing] = mat
	return _blades[growing]
static func material(is_leaf: bool) -> StandardMaterial3D:
	if leaf_material == null:
		leaf_material = StandardMaterial3D.new()
		leaf_material.albedo_color = Color(0.16,0.38,0.045)
		leaf_material.vertex_color_use_as_albedo = true
		leaf_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		leaf_material.roughness = 0.86
		stem_material = StandardMaterial3D.new()
		# Old leaf sheaths from the same photograph wrap the soft stem.
		stem_material.albedo_texture = ATLAS
		stem_material.uv1_scale = Vector3(.47,.94,1);stem_material.uv1_offset = Vector3(.015,.515,0)
		stem_material.albedo_color = Color(0.86,0.92,0.72)
		stem_material.roughness = 0.86
	return leaf_material if is_leaf else stem_material
static func segment(parent: Node3D, a: Vector3, b: Vector3, radius: float, top: float = -1.0) -> void:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.height = a.distance_to(b)
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0 else top
	mesh.radial_segments = 10
	node.mesh = mesh
	node.material_override = material(false)
	node.position = (a+b)*0.5
	node.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	parent.add_child(node)
static func leaf(growing: bool = true) -> Node3D:
	if leaf_mesh == null:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Two wings hang from the midrib; between the splits every strip of the
		# leaf dips on its own, as wind-torn banana leaves do.
		var rows := 16;var across := [-1.0,-.55,0.0,.55,1.0]
		for row in rows+1:
			var t := float(row)/rows
			var middle := Vector3(t*1.65,sin(t*PI)*.34-t*t*.62,0)
			for side: float in across:
				var out := absf(side)
				var sag := .10*out+.15*out*out*(.7+.5*sin(t*23.0+side*2.0))
				var lift := .075*sin(out*PI)*(1.0-t*.5)
				surface.set_uv(Vector2(.2529+side*.1405,.4965-t*.4915))
				surface.set_color(Color.WHITE)
				surface.add_vertex(middle+Vector3(sin(t*17.0+side)*.012*out,lift-sag,side*.46))
		for row in rows:
			for k in across.size()-1:
				var i := row*across.size()+k
				for corner in [i,i+1,i+across.size(),i+1,i+across.size()+1,i+across.size()]: surface.add_index(corner)
		surface.generate_normals()
		leaf_mesh = surface.commit()
	var root := Node3D.new()
	var blade := MeshInstance3D.new()
	blade.mesh = leaf_mesh
	blade.material_override = blade_material(growing)
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(blade)
	return root
static func leaf_base(index: int) -> Vector3:
	return CROWN-Vector3(0,float(index%3)*0.105,0)
static func leaf_angle(index: int) -> float:
	return float(index)*2.4
static func create(cut_mask: int, mature: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "BananaPlantModel"
	segment(root,Vector3.ZERO,CROWN,0.15,0.085)
	# Overlapping leaf sheaths make a soft pseudostem, rather than woody bark.
	for index in 7:
		var angle := float(index)*2.4
		var low := Vector3(cos(angle)*0.09,0.10,sin(angle)*0.09)
		segment(root,low,CROWN-Vector3(0,0.20+float(index%3)*0.12,0),0.025,0.014)
	for index in 8:
		if cut_mask & (1 << index):continue
		var blade := leaf()
		blade.name = "BananaLeaf%d"%index
		blade.position = leaf_base(index)
		blade.rotation.y = leaf_angle(index)
		# Young leaves stand up, old ones hang: no two at the same slope.
		blade.rotation.z = [.05,.62,-.12,.40,.18,.75,-.02,.50][index]
		root.add_child(blade)
	# Furled young spear leaf at the centre of the crown.
	segment(root,CROWN,CROWN+Vector3(-0.07,0.48,0.04),0.024,0.004)
	if mature:
		var path := [CROWN,CROWN+Vector3(0.20,0.12,0),CROWN+Vector3(0.41,0.07,0),Vector3(0.56,1.94,0),BUNCH]
		for index in range(path.size()-1):segment(root,path[index],path[index+1],0.028)
	return root
static func plate() -> Node3D:
	var result := leaf(false)
	result.name = "BananaLeafPlate"
	result.scale = Vector3(0.30,0.12,0.55)
	result.position.x = -0.2475
	return result

static func merge_bunch(root: Node3D, skin: ShaderMaterial) -> void:
	var groups: Dictionary = {}
	for node in root.find_children("*","MeshInstance3D",true,false):
		var part := node as MeshInstance3D
		var transform := part.transform
		var ancestor := part.get_parent()
		while ancestor != root:
			transform = (ancestor as Node3D).transform*transform
			ancestor = ancestor.get_parent()
		var mat := part.material_override
		if not groups.has(mat):groups[mat] = []
		groups[mat].append({"mesh":part.mesh,"transform":transform})
	bunch_mesh = ArrayMesh.new()
	for mat in groups:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part in groups[mat]:surface.append_from(part.mesh,0,part.transform)
		var index := bunch_mesh.get_surface_count()
		surface.commit(bunch_mesh)
		bunch_mesh.surface_set_material(index,mat)
		if mat == skin:bunch_skin_surface = index
	for child in root.get_children():root.remove_child(child);child.free()
	var visual := MeshInstance3D.new()
	visual.name = "ConnectedFruitHands"
	visual.mesh = bunch_mesh
	root.add_child(visual)
