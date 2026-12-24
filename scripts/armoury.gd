extends RefCounted
## Baked models made by tools/modelling: guns, the exo suit and its gauntlet.
## Each asset is one mesh file and one shared texture set (colour, packed
## occlusion/roughness/metal, normal, glow), so a whole gun is one material.
const FOLDER := "res://models/armoury/"
static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}

static func has(asset: String) -> bool: return ResourceLoader.exists(FOLDER+asset+".glb")

static func material(asset: String) -> ORMMaterial3D:
	if _materials.has(asset): return _materials[asset]
	if not has(asset): return ORMMaterial3D.new()
	var made := ORMMaterial3D.new()
	made.albedo_texture = load(FOLDER+asset+"_albedo.jpg")
	made.orm_texture = load(FOLDER+asset+"_orm.jpg")
	made.normal_enabled = true
	made.normal_texture = load(FOLDER+asset+"_normal.png")
	made.emission_enabled = true
	made.emission_texture = load(FOLDER+asset+"_glow.jpg")
	made.emission = Color.BLACK
	made.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	made.emission_energy_multiplier = 2.4
	made.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[asset] = made
	return made

## Machines flash when hit and dim when they die, so they use their own shader.
static func machine_material(asset: String) -> ShaderMaterial:
	if _materials.has(asset): return _materials[asset]
	if not has(asset): return null
	var made := ShaderMaterial.new()
	made.shader = preload("res://shaders/baked_surface.gdshader")
	made.set_shader_parameter("albedo_map",load(FOLDER+asset+"_albedo.jpg"))
	made.set_shader_parameter("orm_map",load(FOLDER+asset+"_orm.jpg"))
	made.set_shader_parameter("normal_map",load(FOLDER+asset+"_normal.png"))
	made.set_shader_parameter("glow_map",load(FOLDER+asset+"_glow.jpg"))
	_materials[asset] = made
	return made

## One named part of an asset ("Frame", "Slide", "Magazine").
static func mesh(asset: String, part: String) -> Mesh:
	if not has(asset): return null
	if not _meshes.has(asset):
		var parts := {}
		var scene := (load(FOLDER+asset+".glb") as PackedScene).instantiate()
		for node in scene.find_children("*","MeshInstance3D",true,false): parts[str(node.name)] = (node as MeshInstance3D).mesh
		scene.free()
		_meshes[asset] = parts
	return _meshes[asset].get(part) as Mesh

static func node(parent: Node3D, asset: String, part: String, at: Vector3, label: String) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.name = label
	made.mesh = mesh(asset,part)
	if asset in ["pistol","rifle","arc","suit","gauntlet","sword"]: made.material_override = material(asset)
	made.position = at
	parent.add_child(made)
	return made

## The skinned suit, moved onto the survivor's own skeleton so it bends with
## every animation. Returns the new mesh node.
static func wear(rig: Skeleton3D) -> MeshInstance3D:
	if not has("suit"): return null
	var scene := (load(FOLDER+"suit.glb") as PackedScene).instantiate()
	var suit := scene.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var worn := MeshInstance3D.new()
	worn.name = "ExoSuitBody"
	worn.mesh = suit.mesh
	worn.skin = suit.skin
	worn.material_override = material("suit")
	worn.extra_cull_margin = .8
	worn.ignore_occlusion_culling = true
	rig.add_child(worn)
	worn.transform = suit.transform
	worn.skeleton = NodePath("..")
	scene.free()
	return worn
