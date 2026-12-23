extends Node3D
## A ring of light with slow rays, rising sparks and a warm glow on everything
## around it. Deliberately nothing more: no figure, no face, no name.
var _ring: MeshInstance3D
var _glow: OmniLight3D
var _material: ShaderMaterial
var _motes: CPUParticles3D
var _shine := 0.0
var _leaving := false
func _ready() -> void:
	name = "HolyLight"
	_material = ShaderMaterial.new();_material.shader = preload("res://shaders/holy_light.gdshader")
	var quad := QuadMesh.new();quad.size = Vector2.ONE*6.5
	_ring = MeshInstance3D.new();_ring.mesh = quad;_ring.material_override = _material
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_ring.extra_cull_margin = 4.0;add_child(_ring)
	_glow = OmniLight3D.new();_glow.light_color = Color(1,.80,.48);_glow.omni_range = 15.0;_glow.light_energy = 0.0;_glow.omni_attenuation = 1.3;add_child(_glow)
	_motes = CPUParticles3D.new();_motes.amount = 48;_motes.lifetime = 5.0;_motes.preprocess = 1.0
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX;_motes.emission_box_extents = Vector3(2.6,1.5,1.6);_motes.gravity = Vector3(0,.16,0)
	_motes.direction = Vector3.UP;_motes.spread = 60.0;_motes.initial_velocity_min = .04;_motes.initial_velocity_max = .22
	var dot := QuadMesh.new();dot.size = Vector2.ONE*.05
	var spark := StandardMaterial3D.new();spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;spark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;spark.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES;spark.albedo_color = Color(1,.82,.45);spark.albedo_texture = preload("res://textures/fx/flash.png") if ResourceLoader.exists("res://textures/fx/flash.png") else null
	dot.material = spark;_motes.mesh = dot;_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(_motes)
	var hum := AudioStreamPlayer3D.new();hum.stream = preload("res://audio/combat/light_choir.wav");hum.unit_size = 9.0;hum.max_distance = 60.0;add_child(hum);hum.play()
func fade_out() -> void: _leaving = true
func _process(delta: float) -> void:
	_shine = move_toward(_shine,0.0 if _leaving else 1.0,delta/(2.5 if _leaving else 3.5))
	var soft := smoothstep(0.0,1.0,_shine)
	_material.set_shader_parameter("shine",soft)
	_glow.light_energy = 4.2*soft*(1.0+.05*sin(Time.get_ticks_msec()*.0023))
	_motes.emitting = not _leaving
	if _leaving and _shine<=0.0: queue_free()
