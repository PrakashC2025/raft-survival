extends MeshInstance3D
## A little blood as the sign of a kill: a dark patch that soaks into the ground
## beside the body, or a thin red cloud in the water that spreads and thins out.
const MOST := 10
static var _paint: ShaderMaterial
static var _made: Array = []
const SHADER := preload("res://shaders/blood_mark.gdshader")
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

## One hidden mark, so the first kill of the game builds nothing (first_look.gd).
static func prepare(holder: Node) -> void:
	if holder.has_node("BloodMark"): return
	var mark: MeshInstance3D = load("res://scripts/blood_mark.gd").new()
	mark.name = "BloodMark";mark.visible = false;holder.add_child(mark);mark.set_process(false)

func _ready() -> void:
	var plane := PlaneMesh.new();plane.size = Vector2.ONE*2.0
	mesh = plane;cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;visibility_range_end = 45.0
	if _paint==null: _paint = ShaderMaterial.new();_paint.shader = SHADER;_paint.render_priority = 1
	material_override = _paint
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
