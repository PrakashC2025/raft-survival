extends Node3D
const SURFACES := preload("res://scripts/object_materials.gd")
const FLAME := preload("res://shaders/campfire.gdshader")
const PARTS := preload("res://scripts/machine_visual.gd")
const TIMBER := preload("res://scripts/construction_visual.gd")
const LIGHT_RANGE := 6.0
const LIGHT_ENERGY := 1.1
const LIGHT_ATTENUATION := 1.6
var flames: Node3D
var _burning := false
func _ready() -> void:
	var stick := MeshInstance3D.new()
	stick.mesh = TIMBER.rounded_timber(Vector3(.043,.58,.043))
	stick.rotation.z=.025
	add_child(stick)
	var charred:=SURFACES.make(SURFACES.Kind.WOOD,Color(.035,.026,.016),1.0)
	# Soot streaks running down the stick from earlier burns.
	var soot := preload("res://scripts/prop_meshes.gd")
	soot.part(self,soot.tube("torch_soot_a",PackedVector3Array([Vector3(.018,-.18,.016),Vector3(.022,0,.014),Vector3(.024,.18,-.008)]),.004,5),charred,Vector3.ZERO,"SootStreak")
	soot.part(self,soot.tube("torch_soot_b",PackedVector3Array([Vector3(-.019,-.09,.014),Vector3(-.022,0,.01),Vector3(-.024,.08,-.003)]),.003,5),charred,Vector3.ZERO,"SootStreak")
	var MESH := preload("res://scripts/prop_meshes.gd")
	# Head: a core of pitch-soaked cloth, wound with strips of rag that
	# overlap in a spiral, charred toward the top, and tied off with twine.
	var head := MeshInstance3D.new()
	head.name = "PitchCore"
	head.mesh = MESH.lathe("torch_core", PackedVector2Array([Vector2(.022,0),Vector2(.034,.01),Vector2(.040,.06),Vector2(.041,.11),Vector2(.034,.14),Vector2(.018,.152),Vector2(0,.154)]), 14)
	head.position.y = 0.215
	head.material_override = SURFACES.make(SURFACES.Kind.CLOTH,Color(0.10,0.07,0.035),1.0)
	add_child(head)
	var fibre:=SURFACES.make(SURFACES.Kind.CLOTH,Color(.36,.27,.16),1.0)
	for layer in 2:
		var spiral:=PackedVector3Array()
		for index in 29:
			var t:=float(index)/28.0
			var angle:=t*TAU*3.2+layer*1.4
			var radius:=.041+.004*sin(t*19.0+layer)+(.0025 if layer==1 else 0.0)
			spiral.append(Vector3(cos(angle)*radius,.225+t*(.10 if layer==0 else .075)+layer*.012,sin(angle)*radius))
		MESH.part(self,MESH.tube("torch_rag_%d"%layer,spiral,.0075,5,0.0,0),fibre if layer==0 else charred,Vector3.ZERO,"RagWrap")
	var twine:=SURFACES.make(SURFACES.Kind.CLOTH,Color(.50,.40,.24),.95)
	for index in 2:
		var tie:=PackedVector3Array()
		for step in 13:
			var angle:=TAU*float(step)/12.0
			tie.append(Vector3(cos(angle)*.037,.212+index*.016,sin(angle)*.037))
		MESH.part(self,MESH.tube("torch_twine_%d"%index,tie,.0035,5,35.0,2),twine,Vector3.ZERO,"Twine")
	flames = Node3D.new()
	flames.name = "TorchFlames"
	flames.visible = _burning
	add_child(flames)
	for index in 1:
		var mat := ShaderMaterial.new();mat.shader=FLAME
		mat.set_shader_parameter("flame_phase",index*2.17)
		var visual := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(.145,.27-index*.026)
		mat.set_shader_parameter("torch_readability",1.0)
		mat.set_shader_parameter("torch_flame_size",quad.size)
		visual.mesh = quad
		visual.material_override = mat
		visual.position=Vector3(sin(index*2.17)*.012,.46-index*.013,cos(index*2.17)*.012)
		visual.rotation.y = index*PI/3.0
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Shader expansion must still be rendered at the edge of the camera view.
		visual.extra_cull_margin = 4.0
		flames.add_child(visual)
func set_burning(lit: bool) -> void:
	_burning = lit
	if flames != null: flames.visible = lit

static func light_energy_at(seconds: float) -> float:
	return LIGHT_ENERGY * (1.0 + .045 * sin(seconds * 13.0) + .025 * sin(seconds * 21.0 + 1.7))
