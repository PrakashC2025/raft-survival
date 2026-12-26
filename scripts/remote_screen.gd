extends Node3D
## The handheld: a rugged tablet with two sticks in the survivor's own hands.
## Its screen is a small second picture of the same world, taken from the eyes
## of the machine he flies (remote_control.gd). Built once while the game loads
## and kept; the picture is drawn every second frame and only while he holds it.
const KIT := preload("res://scripts/machine_kit.gd")
const WIDE := .325                     # the glass, in metres
const TALL := WIDE*9.0/16.0
const HAND := 1<<15                    # drawn in his own view only
const LENS := 58.0
const HOLD := Vector3(.287,-.046,.034)      # right hand; the left is its mirror, thumbs on the sticks
const TURN := Vector3(1.0,.15,-.80)
var remote: Node
var held := false
var stick := Vector2.ZERO              # left thumb
var turn := Vector2.ZERO               # right thumb
var pulses := 0
var _view: SubViewport
var _eye: Camera3D
var _marks: Control
var _glass: ShaderMaterial
var _sticks: Array[MeshInstance3D] = []
var _hands: Array[Node3D] = []
var _raised := 0.0
var _clock := 0.0
var _odd := false
var _was := Basis.IDENTITY

func build(owner_remote: Node) -> void:
	remote = owner_remote;name = "RemoteScreen";visible = false
	_view = SubViewport.new();_view.name = "Feed"
	_view.size = Vector2i(480,270) if GameSettings.profile_index()!=1 else Vector2i(400,225)
	_view.msaa_3d = Viewport.MSAA_DISABLED;_view.mesh_lod_threshold = 4.0;_view.positional_shadow_atlas_size = 0
	_view.gui_disable_input = true;_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_eye = Camera3D.new();_eye.near = .1;_eye.far = minf(900.0,remote.player.camera.far);_eye.cull_mask = 0xFFFFF&~(HAND|remote.OWN);_view.add_child(_eye);_eye.current = true
	_marks = Marks.new();_marks.screen = self;_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);_view.add_child(_marks)
	_glass = ShaderMaterial.new();_glass.shader = Shader.new();_glass.shader.code = GLASS;_glass.set_shader_parameter("feed",_view.get_texture())
	_model(self,true)
	for side in [1.0,-1.0]:
		var arm := Node3D.new();arm.name = "HandR" if side>0 else "HandL";add_child(arm)
		var hand: Node3D = remote.player.HUMAN_HAND.instantiate();preload("res://scripts/object_materials.gd").apply_model(hand,preload("res://scripts/object_materials.gd").Kind.SKIN)
		arm.add_child(hand);hand.scale.x = side;_hands.append(arm)
	for part in find_children("*","VisualInstance3D",true,false): part.layers = HAND;part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# One picture now: the second view's drawing programs are made while the game loads.
	_eye.global_transform = remote.player.camera.global_transform;_view.render_target_update_mode = SubViewport.UPDATE_ONCE

## The same tablet, smaller, for the body that others see.
func copy() -> Node3D:
	var made := Node3D.new();made.name = "Handheld";_model(made,false);return made

func _model(into: Node3D, live: bool) -> void:
	var case := KIT.cached("remote_case");var knob := KIT.cached("remote_knob")
	if case==null:
		var kit := KIT.new()
		var dark := Color(.050,.056,.062);var rim := Color(.095,.105,.112);var rubber := Color(.022,.023,.025);var steel := Color(.34,.36,.37);var amber := Color(.86,.42,.05)
		kit.box(Vector3(WIDE+.050,TALL+.056,.024),Vector3(0,0,-.016),dark,.35,Vector3.ZERO,.008)
		for s in [-1.0,1.0]:
			kit.box(Vector3(WIDE+.034,.015,.014),Vector3(0,s*(TALL*.5+.0085),.002),rim,.4,Vector3.ZERO,.004)
			kit.box(Vector3(.013,TALL+.030,.014),Vector3(s*(WIDE*.5+.0075),0,.002),rim,.4,Vector3.ZERO,.004)
			# Side grips lean out a little at the bottom, as the hands do.
			kit.box(Vector3(.056,.196,.036),Vector3(s*.208,-.012,-.008),dark,.25,Vector3(0,0,s*.10),.013)
			kit.box(Vector3(.060,.090,.040),Vector3(s*.213,-.060,-.010),rubber,.05,Vector3(0,0,s*.10),.015)
			for rib in 4: kit.box(Vector3(.050,.005,.043),Vector3(s*(.2115+rib*.0016),-.036-rib*.016,-.010),dark,.1,Vector3(0,0,s*.10),.002)
			kit.ring(.0185,.0035,Vector3(s*.203,.044,.012),steel,.8,Vector3(PI*.5,0,0),20,false,.006)
			kit.lathe(PackedVector2Array([Vector2(.0165,0),Vector2(.011,.004),Vector2(0,.004)]),Vector3(s*.203,.044,.010),rubber,.1,Vector3(PI*.5,0,0),18)
			# Rubber corners and their screws.
			for t in [-1.0,1.0]:
				kit.box(Vector3(.030,.030,.032),Vector3(s*(WIDE*.5+.012),t*(TALL*.5+.014),-.014),rubber,.05,Vector3(0,0,PI*.25),.008)
				kit.bolts([Vector3(s*(WIDE*.5+.007),t*(TALL*.5+.0085),.0095)],.0032,Vector3(PI*.5,0,0))
			kit.box(Vector3(.040,.014,.020),Vector3(s*.195,.094,-.012),amber,.3,Vector3(0,0,s*-.12),.004)      # shoulder keys
		for key in 3: kit.box(Vector3(.013,.0075,.006),Vector3(-.030+key*.030,-TALL*.5-.0085,.010),rubber,.1,Vector3.ZERO,.002)
		# Aerial, with its light at the tip.
		kit.rod(Vector3(.118,TALL*.5+.020,-.018),Vector3(.118,TALL*.5+.046,-.018),.0075,rubber,.1)
		kit.rod(Vector3(.118,TALL*.5+.046,-.018),Vector3(.124,TALL*.5+.112,-.022),.0038,dark,.4,.0026)
		kit.ball(.0048,Vector3(.1245,TALL*.5+.115,-.022),Color(1.0,.36,.12),.1,true,Vector3.ONE,8)
		kit.box(Vector3(.070,.018,.020),Vector3(-.10,TALL*.5+.024,-.018),rim,.4,Vector3.ZERO,.005)
		for light in [[-.120,Color(.25,1.0,.55)],[-.108,Color(.3,.75,1.0)],[-.096,Color(1.0,.62,.16)]]: kit.ball(.0026,Vector3(light[0],TALL*.5+.0085,.0095),light[1],.1,true,Vector3.ONE,8)
		case = kit.finish("remote_case")
		kit = KIT.new()
		kit.rod(Vector3.ZERO,Vector3(0,.013,0),.0050,steel,.7)
		kit.lathe(PackedVector2Array([Vector2(0,.011),Vector2(.0125,.012),Vector2(.0135,.016),Vector2(.0115,.0195),Vector2(.008,.0180),Vector2(0,.0175)]),Vector3.ZERO,rubber,.1,Vector3.ZERO,18)
		knob = kit.finish("remote_knob")
	KIT.node(into,case,Vector3.ZERO,"Case")
	for s in [-1.0,1.0]:
		var top: MeshInstance3D = KIT.node(into,knob,Vector3(s*.203,.044,.012),"Stick");top.rotation.x = PI*.5
		if live: _sticks.append(top)
	var sheet := QuadMesh.new();sheet.size = Vector2(WIDE,TALL);sheet.material = _glass
	if not live:                       # only the feed itself ever sees this one, and it cannot show itself
		var lit := StandardMaterial3D.new();lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;lit.albedo_color = Color(.20,.42,.50);sheet.material = lit
	KIT.node(into,sheet,Vector3(0,0,.0005),"Glass")

func hold(on: bool) -> void:
	if held==on: return
	held = on;visible = on;_raised = 0.0;_was = remote.player.camera.global_basis
	# His hands are gloved when he wears the suit himself and flies a robot.
	if on:
		for hand in _hands: remote.player.get_node("ExoSuit")._glove(hand,remote._wore)
		_place(0.0)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED

## Half the picture's width, and never more than fits its height.
func _place(delta: float) -> void:
	var shape := get_viewport().get_visible_rect().size;var far := .33
	var high := 2.0*far*tan(deg_to_rad(LENS*.5));var wide := high*shape.x/maxf(shape.y,1.0)
	scale = Vector3.ONE*minf(.50*wide/WIDE,.57*high/TALL)
	_raised = minf(1.0,_raised+delta*3.2)
	var up := 1.0-pow(1.0-_raised,3.0)
	position = Vector3(sin(_clock*.9)*.0014,lerpf(-.30,high*.030,up)+sin(_clock*1.7)*.0016,-far)
	rotation = Vector3(lerpf(-.9,-.05,up)+turn.y*.010,turn.x*.012,-turn.x*.012+sin(_clock*.7)*.003)

func tick(delta: float) -> void:
	if not held: return
	_clock += delta
	var camera: Camera3D = remote.player.camera
	var now := camera.global_basis;var spin := now.inverse()*_was.z;_was = now
	var free: bool = not remote._blocked()
	stick = stick.lerp(Input.get_vector("move_left","move_right","move_back","move_forward") if free else Vector2.ZERO,1.0-exp(-16.0*delta))
	turn = turn.lerp((Vector2(-spin.x,-spin.y)/maxf(delta,.004)*.7).limit_length(1.0),1.0-exp(-12.0*delta))
	_place(delta)
	for index in 2:
		var tilt: Vector2 = [stick,turn][index]
		_sticks[index].rotation = Vector3(PI*.5-tilt.y*.42,tilt.x*.42,0)
		var side := 1.0 if index==1 else -1.0
		var hand := _hands[0 if index==1 else 1]
		hand.position = Vector3(side*HOLD.x+tilt.x*.0025,HOLD.y+tilt.y*.0025,HOLD.z);hand.rotation = Vector3(TURN.x-tilt.y*.03,TURN.y*side,TURN.z*side-tilt.x*.03)
	_glass.set_shader_parameter("noise",clampf(remote.weak()*remote.weak()*.85+remote.jolt*.5,0.0,1.0))
	_glass.set_shader_parameter("power",smoothstep(.35,1.0,_raised))
	_odd = not _odd
	if not _odd: return
	_eye.global_transform = camera.global_transform;_eye.fov = camera.fov;_eye.h_offset = camera.h_offset;_eye.v_offset = camera.v_offset
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE;pulses += 1
	_marks.queue_redraw()

## Where the glass lies in his picture.
func rect() -> Rect2:
	var camera := get_parent() as Camera3D
	var a := camera.unproject_position(global_transform*Vector3(-WIDE*.5,TALL*.5,0));var b := camera.unproject_position(global_transform*Vector3(WIDE*.5,-TALL*.5,0))
	return Rect2(a,b-a).abs()
## Moves what a full-screen overlay draws round the machine's own view onto the
## glass: both pictures have the same upright lens, so one scale does it.
func fit(full: Vector2) -> Transform2D:
	var box := rect();var k := box.size.y/maxf(full.y,1.0)
	return Transform2D(0.0,Vector2(k,k),0.0,box.get_center()-full*.5*k)

## Name, health, distance, signal and the aim, drawn into the picture itself.
class Marks extends Control:
	var screen: Node3D
	const INK := Color(.72,.95,1.0)
	func _put(value: String, at: Vector2, px: int, tint: Color, align: float = 0.0) -> void:
		var font := ThemeDB.fallback_font;at.x -= font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*align
		draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color(0,.03,.05,.75));draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)
	func _draw() -> void:
		var remote: Node = screen.remote
		if not remote.on: return
		var k := size.y/270.0;var share: float = remote.share();var low := share<.3
		# All in one corner, on a dark plate: the sky behind is as bright as the letters.
		draw_rect(Rect2(Vector2(8,8)*k,Vector2(170,36)*k),Color(0,.03,.05,.55))
		_put(remote.name_of(remote.driving),Vector2(14,25)*k,roundi(16*k),Color.WHITE)
		var bar := Rect2(Vector2(14,32)*k,Vector2(158,7)*k)
		draw_rect(bar.grow(1.5),Color(0,.04,.06,.65));draw_rect(Rect2(bar.position,Vector2(bar.size.x*share,bar.size.y)),Color(1,.30,.2) if low else Color(.42,.95,.68))
		_put("%d m"%roundi(remote.away()),Vector2(140,25)*k,roundi(16*k),Color.WHITE,1.0)
		var weak: float = remote.weak()
		for step in 4:
			var tall := (4.0+step*3.0)*k
			draw_rect(Rect2(Vector2((146+step*7)*k,25*k-tall),Vector2(5*k,tall)),Color(INK if weak<.8 else Color(1,.4,.25),1.0 if weak<1.0-step*.25 else .22))
		if weak>.85 and fmod(Time.get_ticks_msec()*.001,.8)<.5: _put("WEAK SIGNAL",Vector2(size.x*.5,60*k),roundi(15*k),Color(1,.45,.3),.5)
		var middle := size*.5;var aimed: bool = is_instance_valid(remote.aim_target())
		var tint := Color(1,.35,.22) if aimed else INK
		draw_circle(middle,1.6*k,tint)
		for way in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]: draw_line(middle+way*6*k,middle+way*13*k,tint,1.6*k)
		# Corner brackets, as on any flying camera.
		for corner in [Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]:
			var at: Vector2 = Vector2(6,6)*k+corner*(size-Vector2(12,12)*k);var way: Vector2 = Vector2.ONE-corner*2.0
			draw_polyline(PackedVector2Array([at+Vector2(way.x*16*k,0),at,at+Vector2(0,way.y*16*k)]),Color(INK,.5),1.4*k)
		if remote.jolt>0.0: draw_rect(Rect2(Vector2.ZERO,size),Color(1,.12,.05,.30*minf(1.0,remote.jolt)))

## The world's picture has been through the film curve once already; the glass
## takes that curve back out, so his main view does not darken it a second time.
const GLASS := """shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_back;
uniform sampler2D feed : source_color, filter_linear, repeat_disable;
uniform float noise = 0.0;
uniform float power = 1.0;
float grain(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
vec3 unfilm(vec3 seen) {
	vec3 y = clamp(seen, 0.0, .96) * .9;
	vec3 a = 1.0 - .983729 * y;
	vec3 b = .0245786 - .432951 * y;
	vec3 c = -(.000090537 + .238081 * y);
	return (-b + sqrt(max(b * b - 4.0 * a * c, 0.0))) / (2.0 * a) / 1.8;
}
void fragment() {
	float beat = floor(TIME * 18.0);
	float line = floor(UV.y * 90.0);
	float torn = step(1.0 - noise * .35, grain(vec2(line, beat)));
	vec2 uv = vec2(UV.x + torn * (grain(vec2(beat, line)) - .5) * .09 * noise, UV.y);
	vec3 seen = texture(feed, uv).rgb;
	seen = mix(seen, vec3(grain(floor(UV * vec2(240.0, 135.0)) + beat * 7.0)) * .6, clamp(.012 + noise * .42, 0.0, .6));
	seen *= .97 + .03 * sin(UV.y * 850.0);
	float sweep = fract(UV.y - TIME * .11);
	seen += vec3(.10, .20, .24) * smoothstep(.985, 1.0, sweep) * (.25 + noise);
	vec2 edge = UV * (1.0 - UV);
	seen *= mix(.8, 1.0, smoothstep(0.0, .012, edge.x * edge.y));
	float open = step(abs(UV.y - .5), power * .5 + .004) * step(.001, power);
	ALBEDO = unfilm(seen) * open + vec3(.004, .007, .009);
}
"""
