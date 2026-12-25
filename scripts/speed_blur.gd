extends CanvasLayer
## Motion blur for the fast moments: suit flight, falls, a running boat, a quick
## turn. High quality only; the screen copy it needs is skipped entirely while
## the layer is hidden, which is nearly always. Lower qualities rely on the
## stretched drops (spray_streak.gdshader) and pay nothing here.
var _rect: ColorRect
var _paint: ShaderMaterial
var _last := Transform3D.IDENTITY
var _eye: Camera3D
var _power := 0.0
var _turn := Vector2.ZERO
var _warm := 3

func _ready() -> void:
	name = "SpeedBlur";layer = 0
	_paint = ShaderMaterial.new();_paint.shader = preload("res://shaders/speed_blur.gdshader")
	_rect = ColorRect.new();_rect.material = _paint;_rect.set_anchors_preset(Control.PRESET_FULL_RECT);_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect);_rect.visible = GameSettings.profile_index()>=3       # drawn once behind the loading picture

func _process(delta: float) -> void:
	if _warm>0: _warm -= 1;return
	if GameSettings.profile_index()<3: _rect.visible = false;_eye = null;return
	var camera := get_viewport().get_camera_3d()
	if camera==null or delta<=0.0: _rect.visible = false;_eye = null;return
	var now := camera.global_transform
	if camera!=_eye: _eye = camera;_last = now;_power = 0.0;_turn = Vector2.ZERO;_rect.visible = false;return
	var moved := (now.origin-_last.origin)/delta
	var speed := moved.length()
	if speed>90.0: moved = Vector3.ZERO;speed = 0.0            # a cut, not a flight
	var before := _last.basis.z;var spin := now.basis.inverse()*before
	_last = now
	_power = lerpf(_power,smoothstep(6.5,34.0,speed)*.16,1.0-exp(-delta*7.0))
	# Half the angle covered while the shutter would be open, as a share of the view.
	var wide := maxf(deg_to_rad(camera.fov),.3)
	var smear := Vector2(spin.x,-spin.y)/wide*.5*(1.0/60.0)/maxf(delta,1.0/120.0)
	if smear.length()<.006 or speed==0.0 and smear.length()>.2: smear = Vector2.ZERO
	_turn = _turn.lerp(smear.limit_length(.03),1.0-exp(-delta*12.0))
	var on := _power>.006 or _turn.length()>.004
	_rect.visible = on
	if not on: return
	var goal := Vector2(.5,.5)
	if speed>2.0:
		var ahead := now.origin+moved.normalized()*20.0
		var behind := camera.is_position_behind(ahead)
		if behind: ahead = now.origin-moved.normalized()*20.0
		var size := get_viewport().get_visible_rect().size
		goal = (camera.unproject_position(ahead)/size).clamp(Vector2(-.5,-.5),Vector2(1.5,1.5))
	_paint.set_shader_parameter("goal",goal);_paint.set_shader_parameter("amount",_power);_paint.set_shader_parameter("turn",_turn)
	var player := get_tree().get_first_node_in_group("player")
	var third := player!=null and int(player.get("cam_mode"))!=0
	# Third person: the body in the middle. First person: hands and tool below.
	_paint.set_shader_parameter("keep",Vector4(.5,.60,.14,.32) if third else Vector4(.56,1.02,.34,.42))
