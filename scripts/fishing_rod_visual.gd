extends Node3D
## Tapered, flexible wooden rod with line guides and a working reel handle.
const MAT := preload("res://scripts/object_materials.gd")
var _segments: Array[MeshInstance3D]=[]
var _guides: Array[MeshInstance3D]=[]
var _handle: Node3D
var _tip: Marker3D
var _player: Node3D
func _ready() -> void:
	_player=get_tree().get_first_node_in_group("player") as Node3D
	if get_child_count()>0:
		for index in 7:
			_segments.append(get_node("Rod%d"%index));_guides.append(get_node("Guide%d"%index))
		_handle=get_node("ReelHandle");_tip=get_node("FishingTip");return
	var wood:=MAT.make(MAT.Kind.WOOD,Color(0.30,0.19,0.10),0.42)
	var metal:=MAT.make(MAT.Kind.METAL,Color(0.66,0.68,0.69),0.3,0.9)
	for index in 7:
		var part:=MeshInstance3D.new();part.name="Rod%d"%index
		var shape:=CylinderMesh.new();shape.height=0.205;shape.bottom_radius=lerpf(0.017,0.004,float(index)/7);shape.top_radius=shape.bottom_radius-0.0016;shape.radial_segments=10
		part.mesh=shape;part.material_override=wood;add_child(part);_segments.append(part)
		var guide:=MeshInstance3D.new();guide.name="Guide%d"%index
		var ring:=TorusMesh.new();ring.inner_radius=0.0055;ring.outer_radius=0.0075;ring.rings=12;ring.ring_segments=4
		guide.mesh=ring;guide.material_override=metal;guide.rotation.x=PI/2;add_child(guide);_guides.append(guide)
	var MESH:=preload("res://scripts/prop_meshes.gd")
	var cork:=MAT.make(MAT.Kind.WOOD,Color(.66,.50,.33),.95)
	var black:=MAT.make(MAT.Kind.PLASTIC,Color(.07,.075,.08),.45)
	var steel:=MAT.make(MAT.Kind.METAL,Color(.70,.72,.73),.28,.95)
	# Butt cap, cork grip with sanded rings, metal reel seat and fore grip,
	# turned along the rod from the butt forward.
	var grip:=PackedVector2Array([Vector2(0,0),Vector2(.016,0),Vector2(.020,.006)])
	for index in 9:grip.append(Vector2(.0195+.0012*float(index%2),.012+index*.022))
	grip.append_array(PackedVector2Array([Vector2(.019,.205),Vector2(.0145,.21),Vector2(.0145,.27),Vector2(.0165,.275),Vector2(.0165,.31),Vector2(.0125,.335),Vector2(0,.336)]))
	var handle_part:=MESH.part(self,MESH.lathe("rod_grip",grip,14),cork,Vector3(0,.02,.075),"CorkGrip")
	handle_part.rotation.x=-PI/2
	var seat:=MESH.part(self,MESH.lathe("rod_reel_seat",PackedVector2Array([Vector2(.0152,0),Vector2(.0152,.058),Vector2(0,.059)]),14),steel,Vector3(0,.02,-.136),"ReelSeat")
	seat.rotation.x=-PI/2
	# Spinning reel under the rod: stem, body, spool wound with line and a wire bail.
	MESH.part(self,MESH.rounded_box("reel_stem",Vector3(.012,.045,.03),.004,1),black,Vector3(0,-.005,-.165),"ReelFoot")
	var body:=MESH.part(self,MESH.lathe("reel_body",PackedVector2Array([Vector2(0,0),Vector2(.020,0),Vector2(.026,.018),Vector2(.026,.040),Vector2(.018,.055),Vector2(0,.056)]),16),black,Vector3(0,-.045,-.13),"ReelBody")
	body.rotation.x=-PI/2
	var spool:=MESH.part(self,MESH.lathe("reel_spool",PackedVector2Array([Vector2(0,0),Vector2(.028,0),Vector2(.029,.004),Vector2(.022,.006),Vector2(.022,.030),Vector2(.029,.032),Vector2(.028,.036),Vector2(0,.036)]),18),steel,Vector3(0,-.045,-.186),"Spool")
	spool.rotation.x=-PI/2
	var line:=MESH.part(self,MESH.lathe("reel_line",PackedVector2Array([Vector2(.0235,.006),Vector2(.0245,.018),Vector2(.0235,.030)]),18),MAT.make(MAT.Kind.PLASTIC,Color(.85,.88,.80),.4),Vector3(0,-.045,-.186),"WoundLine")
	line.rotation.x=-PI/2
	var bail:=PackedVector3Array()
	for index in 11:
		var angle:=PI*float(index)/10.0
		bail.append(Vector3(cos(angle)*.031,-.045+sin(angle)*.031,-.20))
	MESH.part(self,MESH.tube("reel_bail",bail,.0018,5),steel,Vector3.ZERO,"Bail")
	_handle=Node3D.new();_handle.name="ReelHandle";_handle.position=Vector3(.030,-.045,-.115);add_child(_handle)
	MESH.part(_handle,MESH.rounded_box("reel_crank_arm",Vector3(.006,.050,.010),.003,1),steel,Vector3(.004,.022,0),"CrankArm")
	var knob:=MESH.part(_handle,MESH.lathe("reel_knob",PackedVector2Array([Vector2(0,0),Vector2(.008,0),Vector2(.010,.012),Vector2(.008,.022),Vector2(0,.022)]),10),black,Vector3(.008,.046,0),"CrankKnob")
	knob.rotation.z=-PI/2
	_tip=Marker3D.new();_tip.name="FishingTip";add_child(_tip)
func _process(delta: float) -> void:
	if _player==null:return
	var action:=_player.get_node_or_null("SurvivalAction")
	var reeling:=action!=null and str(action.get("kind"))=="reel"
	if reeling:_handle.rotation.x+=delta*TAU*2.5
	var waiting:=float(_player.get("_fishing_time_remaining"))>0
	var bend: float=0.08 if waiting else 0.025
	if _player.get("_fishing_catch"):bend=.12
	if reeling:bend=0.19
	var time:=float(_player.get("_hand_time"))
	var start:=Vector3(0,0.02,0.07)
	for index in 7:
		var t:=float(index+1)/7
		var end:=Vector3(0,0.02-bend*t*t+sin(time*4)*t*t*0.006,0.07-t*1.42)
		var part:=_segments[index];part.position=(start+end)*0.5
		part.basis=Basis(Quaternion(Vector3.UP,(end-start).normalized()))
		_guides[index].position=end+Vector3(0,-0.011,0)
		start=end
	_tip.position=start
