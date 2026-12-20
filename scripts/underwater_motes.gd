extends MultiMeshInstance3D
## Marine snow: a fixed pool of tiny lit specks that wrap around the camera
## while it is underwater. Placement runs on the GPU, so there is no per-frame work.
const COUNT:=140
const HALF_COUNT:=70
const BOX:=14.0
var _material:ShaderMaterial
var _ocean:Node
var _tick:=1.0
var _strength:=0.0
func _ready() -> void:
	add_to_group("underwater_motes")
	var quad:=QuadMesh.new();quad.size=Vector2.ONE
	var pool:=MultiMesh.new();pool.transform_format=MultiMesh.TRANSFORM_3D;pool.use_custom_data=true;pool.mesh=quad;pool.instance_count=COUNT
	var rng:=RandomNumberGenerator.new();rng.seed=55127
	for index in COUNT:
		pool.set_instance_transform(index,Transform3D())
		pool.set_instance_custom_data(index,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	multimesh=pool
	_material=ShaderMaterial.new();_material.shader=preload("res://shaders/underwater_motes.gdshader")
	_material.set_shader_parameter("box_size",BOX)
	material_override=_material
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves every speck to the camera, so the bounds must never cull it.
	custom_aabb=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000))
	top_level=true
	visible=false
func _process(delta:float) -> void:
	_tick+=delta
	if _ocean==null or not is_instance_valid(_ocean):_ocean=get_tree().get_first_node_in_group("ocean")
	var under:=_ocean!=null and bool(_ocean.call("is_camera_underwater"))
	_strength=move_toward(_strength,1.0 if under else 0.0,delta*2.5)
	visible=_strength>0.01
	if not visible:return
	_material.set_shader_parameter("strength",_strength)
	# Low profile and low-memory phones draw half the specks.
	multimesh.visible_instance_count = HALF_COUNT if GameSettings.profile_index()==1 else COUNT
	if _tick>=.5:
		_tick=0
		_material.set_shader_parameter("daylight",1.0-float(_ocean.get("_last_night")))
