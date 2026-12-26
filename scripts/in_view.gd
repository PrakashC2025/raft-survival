extends RefCounted
## Can the player see this spot? What nobody sees thinks and moves its limbs less
## often (animals, fish, birds). One reading of the camera serves a whole frame.
const SLACK := .16                  # radians beyond the edge of the picture
static var _frame := -1
static var _eye := Vector3.ZERO
static var _ahead := Vector3.FORWARD
static var _edge := -1.0            # cosine of the half angle; -1: everything counts as seen
static func seen(who: Node3D, at: Vector3, room: float = 3.0) -> bool:
	var now := Engine.get_process_frames()+Engine.get_physics_frames()
	if now!=_frame: _frame = now;_look(who)
	if _edge<=-1.0: return true
	var to := at-_eye;var away := to.length()
	return away<room or to.dot(_ahead)>away*_edge-room
static func _look(who: Node3D) -> void:
	_edge = -1.0
	var view := who.get_viewport();var camera := view.get_camera_3d() if view!=null else null
	if camera==null: return
	# A second picture (the screen of the remote control) may look anywhere.
	var player := who.get_tree().get_first_node_in_group("player");var army := player.get_node_or_null("RobotArmy") if player!=null else null
	if army!=null and army.remote!=null and army.remote.on: return
	var size := view.get_visible_rect().size;var high := tan(deg_to_rad(camera.fov)*.5);var wide := high*size.x/maxf(size.y,1.0)
	_eye = camera.global_position;_ahead = -camera.global_basis.z.normalized()
	_edge = cos(minf(atan(sqrt(high*high+wide*wide))+SLACK,PI*.95))
