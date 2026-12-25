extends RefCounted
## The weathered coastal rock shared by shore boulders and ore on every island.
const ROCK_SHADER: Shader = preload("res://shaders/island_mountain.gdshader")
static var _rock_material: ShaderMaterial

static func rock_material() -> ShaderMaterial:
	if _rock_material == null:
		_rock_material = ShaderMaterial.new()
		_rock_material.shader = ROCK_SHADER
		_rock_material.set_shader_parameter("rock_albedo", preload("res://textures/island/rock_diff.jpg"))
		_rock_material.set_shader_parameter("rock_normal", preload("res://textures/island/rock_nor_gl.jpg"))
		_rock_material.set_shader_parameter("rock_height", preload("res://textures/island/rock_height.png"))
		_rock_material.set_shader_parameter("rock_arm", preload("res://textures/island/rock_arm.jpg"))
	return _rock_material
