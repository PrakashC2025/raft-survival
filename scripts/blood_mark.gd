extends MeshInstance3D
## A little blood as the sign of a kill: a dark patch that soaks into the ground
## beside the body, or a thin red cloud in the water that spreads and thins out.
const MOST := 10
static var _made: Array = []
static var _shader: Shader
var _wet := false
var _age := 0.0
var _size := .5
var _sea: Node

static func under(where: Vector3, world: Node3D, large: float) -> void:
	_made = _made.filter(func(one: Variant) -> bool: return is_instance_valid(one))
	if _made.size()>=MOST: _made.pop_front().queue_free()
	var sea := world.get_tree().get_first_node_in_group("ocean")
	var level := float(sea.call("get_height",where)) if sea!=null else -INF
	var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(where+Vector3.UP*.6,where+Vector3.DOWN*1.6,1))
	var wet: bool = hit.is_empty() or hit.position.y<level
	var mark: MeshInstance3D = load("res://scripts/blood_mark.gd").new()
	mark._wet = wet;mark._sea = sea;mark._size = large*(2.4 if wet else 1.0)
	world.get_tree().current_scene.add_child(mark);_made.append(mark)
	var up: Vector3 = Vector3.UP if wet else hit.normal
	var side := Vector3.RIGHT if absf(up.x)<.9 else Vector3.FORWARD
	var x := side.cross(up).normalized()
	mark.global_transform = Transform3D(Basis(x,up,x.cross(up)),Vector3(where.x,level+.04,where.z) if wet else hit.position+hit.normal*.025)

func _ready() -> void:
	if _shader==null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode cull_disabled,depth_draw_never,shadows_disabled;
instance uniform float seed = 0.0;
instance uniform float strength = 0.0;
instance uniform float wet = 0.0;
void fragment() {
	vec2 p = UV*2.0-1.0;
	float a = atan(p.y,p.x);
	float r = length(p);
	float edge = .62+.13*sin(a*3.0+seed)+.08*sin(a*7.0-seed*2.3)+.05*sin(a*13.0+seed*4.1);
	float body = 1.0-smoothstep(edge-mix(.10,.60,wet),edge,r);
	ALBEDO = mix(vec3(.16,.008,.006),vec3(.30,.02,.018),wet);
	ROUGHNESS = .55;
	SPECULAR = .3;
	ALPHA = body*strength*mix(.86,.42,wet);
}"""
	var plane := PlaneMesh.new();plane.size = Vector2.ONE*2.0
	mesh = plane;cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;visibility_range_end = 45.0
	var paint := ShaderMaterial.new();paint.shader = _shader;paint.render_priority = 1;material_override = paint
	set_instance_shader_parameter("seed",randf()*TAU);set_instance_shader_parameter("wet",1.0 if _wet else 0.0)
	scale = Vector3.ONE*.05

func _process(delta: float) -> void:
	_age += delta
	var life := 16.0 if _wet else 90.0
	if _age>life: queue_free();return
	var grown := 1.0-exp(-_age*(.35 if _wet else 1.3))
	var turn := global_basis.orthonormalized();global_basis = turn.scaled_local(Vector3.ONE*maxf(.05,_size*grown))
	if _wet and is_instance_valid(_sea): global_position.y = float(_sea.call("get_height",global_position))+.04
	set_instance_shader_parameter("strength",minf(1.0,_age*2.0)*(1.0-smoothstep(life*.55,life,_age)))
