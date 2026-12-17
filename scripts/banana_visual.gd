extends RefCounted
## Original banana pseudostem, broad ribbed leaves and exact shared fruit sockets.
const CROWN := Vector3(0.06,2.15,0)
const BUNCH := Vector3(0.56,1.70,0)
static var bunch_mesh: ArrayMesh
static var bunch_skin_surface := -1
static var leaf_mesh: ArrayMesh
static var leaf_rib_mesh: ArrayMesh
static var leaf_material: StandardMaterial3D
static var stem_material: StandardMaterial3D
static func material(is_leaf: bool) -> StandardMaterial3D:
	if leaf_material == null:
		leaf_material = StandardMaterial3D.new()
		leaf_material.albedo_color = Color(0.16,0.38,0.045)
		leaf_material.vertex_color_use_as_albedo = true
		leaf_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		leaf_material.roughness = 0.86
		stem_material = StandardMaterial3D.new()
		stem_material.albedo_color = Color(0.44,0.57,0.20)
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
static func leaf() -> Node3D:
	if leaf_mesh == null:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for row in 20:
			for half in 2:
				var side := -1.0 if half == 0 else 1.0
				for corner in [Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(0,1),Vector2(1,0),Vector2(1,1)]:
					var t: float = (float(row)+float(corner.x))/20.0
					var width := pow(maxf(0.0,sin(t*PI)),0.65)*0.37
					# Small edge notches, taper and parallel rib shading.
					width *= 0.93+0.07*cos(t*PI*26.0)
					surface.set_color(Color(0.82,0.94,0.62).lerp(Color(1,1,1),0.5+0.5*sin(t*PI*40.0)))
					surface.set_uv(Vector2(t,corner.y))
					surface.add_vertex(Vector3(t*1.65,sin(t*PI)*0.32-t*t*0.48-corner.y*0.055,width*side*corner.y))
		surface.generate_normals()
		leaf_mesh = surface.commit()
		var rib_builder := SurfaceTool.new()
		rib_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		for index in 10:
			var a := float(index)/10.0
			var b := float(index+1)/10.0
			var start := Vector3(a*1.65,sin(a*PI)*0.32-a*a*0.48,0)
			var end := Vector3(b*1.65,sin(b*PI)*0.32-b*b*0.48,0)
			var tube := CylinderMesh.new()
			tube.height = start.distance_to(end)
			tube.top_radius = 0.008
			tube.bottom_radius = 0.008
			tube.radial_segments = 6
			rib_builder.append_from(tube,0,Transform3D(Basis(Quaternion(Vector3.UP,(end-start).normalized())),(start+end)*0.5))
		leaf_rib_mesh = rib_builder.commit()
	var root := Node3D.new()
	var blade := MeshInstance3D.new()
	blade.mesh = leaf_mesh
	blade.material_override = material(true)
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(blade)
	var ribs := MeshInstance3D.new()
	ribs.mesh = leaf_rib_mesh
	ribs.material_override = material(false)
	root.add_child(ribs)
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
		root.add_child(blade)
	# Furled young spear leaf at the centre of the crown.
	segment(root,CROWN,CROWN+Vector3(-0.07,0.48,0.04),0.024,0.004)
	if mature:
		var path := [CROWN,CROWN+Vector3(0.20,0.12,0),CROWN+Vector3(0.41,0.07,0),Vector3(0.56,1.94,0),BUNCH]
		for index in range(path.size()-1):segment(root,path[index],path[index+1],0.028)
	return root
static func plate() -> Node3D:
	var result := leaf()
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
