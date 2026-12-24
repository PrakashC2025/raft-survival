extends MultiMeshInstance3D
## Soft dark patch where a body meets the ground (ambient occlusion a phone can
## afford): one draw call for everyone near the camera. The sun's own shadow
## still falls beside it.
const MOST := 14
const NEAR := 32.0
const LOOK_EVERY := .12
var _spots: Dictionary = {}          # body -> {at, normal, wide, gap}
var _clock := 0.0

func _ready() -> void:
	name = "ContactShade";top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := PlaneMesh.new();quad.size = Vector2.ONE*2.0
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_texture = preload("res://textures/fx/glow.png");paint.vertex_color_use_as_albedo = true
	paint.render_priority = -1
	quad.material = paint
	multimesh = MultiMesh.new();multimesh.transform_format = MultiMesh.TRANSFORM_3D;multimesh.use_colors = true
	multimesh.mesh = quad;multimesh.instance_count = MOST;multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3.ONE*-4000.0,Vector3.ONE*8000.0)

static func width_of(body: Node3D) -> float:
	for part in body.find_children("*","CollisionShape3D",true,false):
		var shape: Shape3D = (part as CollisionShape3D).shape
		var grown: Vector3 = (part as CollisionShape3D).global_basis.get_scale()
		if shape is CapsuleShape3D: return maxf(shape.radius,shape.height*.5 if absf((part as Node3D).global_basis.y.normalized().y)<.5 else 0.0)*grown.x*1.25
		if shape is BoxShape3D: return maxf(shape.size.x,shape.size.z)*.62*grown.x
		if shape is SphereShape3D or shape is CylinderShape3D: return shape.radius*1.25*grown.x
	return .6

func _look(body: Node3D, camera: Vector3) -> void:
	if not body.is_visible_in_tree() or body.global_position.distance_to(camera)>NEAR: _spots.erase(body);return
	var query := PhysicsRayQueryParameters3D.create(body.global_position+Vector3.UP*.7,body.global_position+Vector3.DOWN*2.6,1)
	if body is CollisionObject3D: query.exclude = [body.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty(): _spots.erase(body);return
	var spot: Dictionary = _spots.get(body,{})
	if spot.is_empty(): spot = {"wide":clampf(width_of(body),.35,6.0)};_spots[body] = spot
	# Kept relative to the body, so the patch rides a raft or a running animal.
	spot.gap = body.global_position.y-hit.position.y;spot.normal = hit.normal

func _physics_process(delta: float) -> void:
	_clock -= delta
	if _clock>0.0: return
	_clock = LOOK_EVERY
	var camera := get_viewport().get_camera_3d()
	if camera==null: return
	for body in _spots.keys():
		if not is_instance_valid(body): _spots.erase(body)
	for group in ["player","robot","titan","huntable_animal"]:
		for body in get_tree().get_nodes_in_group(group):
			if body is Node3D and (_spots.has(body) or _spots.size()<MOST): _look(body,camera.global_position)

func _process(_delta: float) -> void:
	var shown := 0
	for body in _spots:
		if shown>=MOST: break
		if not is_instance_valid(body) or not (body as Node3D).is_inside_tree(): continue
		var spot: Dictionary = _spots[body]
		var dark := .62*(1.0-smoothstep(.15,1.6,maxf(spot.gap,0.0)))
		if dark<.02: continue
		var up: Vector3 = spot.normal
		var side := up.cross(Vector3.FORWARD).normalized()
		if side.length()<.5: side = Vector3.RIGHT
		var wide: float = spot.wide*(1.0+maxf(spot.gap,0.0)*.4)
		multimesh.set_instance_transform(shown,Transform3D(Basis(side*wide,up,side.cross(up)*wide),(body as Node3D).global_position+Vector3.DOWN*spot.gap+up*.025))
		multimesh.set_instance_color(shown,Color(0,0,0,dark))
		shown += 1
	multimesh.visible_instance_count = shown
