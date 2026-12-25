extends Node
## High quality only: a small real mirror for the sea. A camera under the water
## plane draws the raft, the boat and the nearest island at a quarter of the
## screen, every third frame, and the ocean shader bends that picture with its
## waves (main.gdshader, mirror_image). Sky, sun and clouds come from the shader
## itself; Balanced, Auto on phones and Battery Saver keep the drawn silhouettes.
const LAYER := 1<<18
const NEAR := 190.0           # metres from an island's centre
var sea: MeshInstance3D
var strength := 0.0
var _view: SubViewport
var _eye: Camera3D
var _queue: Array[Node] = []
var _scan := 0.0
var _isle: Node3D
var _tick := 0
var _drawn := false

func _ready() -> void:
	name = "SeaMirror"
	_view = SubViewport.new();_view.size = Vector2i(480,270);_view.transparent_bg = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.msaa_3d = Viewport.MSAA_DISABLED;_view.mesh_lod_threshold = 5.0
	_view.positional_shadow_atlas_size = 0
	add_child(_view)
	_eye = Camera3D.new();_eye.cull_mask = LAYER;_eye.near = .1;_eye.far = 320.0
	var air := Environment.new();air.background_mode = Environment.BG_CLEAR_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR;air.ambient_light_color = Color(.55,.66,.78);air.ambient_light_energy = .7
	_eye.environment = air
	_view.add_child(_eye);_eye.current = true

var _off := false
static func wanted() -> bool: return GameSettings.profile_index()>=3

func _process(delta: float) -> void:
	# Below High there is no mirror and nothing to work out.
	if not wanted() and strength==0.0 and _off:return
	_off=not wanted()
	var paint: ShaderMaterial = sea.get("_mat")
	var camera := get_viewport().get_camera_3d()
	if paint==null or camera==null: return
	var over := camera.global_position.y-sea.global_position.y
	var on := wanted() and over>.25 and over<60.0 and not bool(sea.call("is_camera_underwater"))
	strength = move_toward(strength,1.0 if on and _drawn else 0.0,delta*2.0)
	paint.set_shader_parameter("mirror_on",strength)
	if not on:
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED;return
	_scan -= delta
	if _scan<=0.0: _scan = 3.0;_look_round(camera.global_position)
	for step in mini(60,_queue.size()): _tag(_queue.pop_back())
	_tick += 1
	if _tick%3!=0: return
	var from := camera.global_transform
	var plane := sea.global_position.y
	var right := from.basis.x;var up := from.basis.y;var back := from.basis.z
	var flip := Vector3(1,-1,1)
	_eye.global_transform = Transform3D(Basis(right*flip,-up*flip,back*flip),Vector3(from.origin.x,plane*2.0-from.origin.y,from.origin.z))
	_eye.fov = camera.fov;_eye.keep_aspect = camera.keep_aspect
	var shape := get_viewport().get_visible_rect().size
	var wide := Vector2i(480,clampi(int(480.0*shape.y/maxf(shape.x,1.0)),200,360))
	if _view.size!=wide: _view.size = wide
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	paint.set_shader_parameter("mirror_view",_eye.get_camera_projection()*Projection(_eye.global_transform.affine_inverse()))
	if not _drawn: paint.set_shader_parameter("mirror_image",_view.get_texture());_drawn = true

## Marks what is worth mirroring, a few nodes a frame.
func _look_round(here: Vector3) -> void:
	if not _queue.is_empty(): return
	for group in ["raft","player_boat"]:
		var thing := get_tree().get_first_node_in_group(group)
		if thing!=null: _queue.append(thing)
	var best: Node3D = null;var least := NEAR
	for island in get_tree().get_nodes_in_group("island"):
		var away := Vector2(island.global_position.x-here.x,island.global_position.z-here.z).length()
		if away<least: least = away;best = island
	if best!=null: _queue.append(best)
	_isle = best

func _tag(node: Node) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion(): return
	if node.is_in_group("island_grass") or node.is_in_group("island_grass_field") or node.is_in_group("island_decor"): return
	var draw := node as GeometryInstance3D
	if draw!=null and not (draw is Label3D or draw is CPUParticles3D or draw is GPUParticles3D) and draw.get_aabb().get_longest_axis_size()>.6: draw.layers |= LAYER
	for child in node.get_children(): _queue.append(child)
