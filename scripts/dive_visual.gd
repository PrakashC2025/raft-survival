extends RefCounted
const ART := preload("res://scripts/machine_visual.gd")
const MAT := preload("res://scripts/object_materials.gd")
const MESH := preload("res://scripts/prop_meshes.gd")

## A salvaged dive cylinder, repainted and refitted by hand: domed steel body
## with a rubber boot, brass valve and knob, regulator first stage, hose to a
## mouthpiece, a pressure gauge on its own hose, webbing cam bands with
## buckles on a backplate, and a rope lashing at the neck.
static func tank() -> Node3D:
	var root := Node3D.new(); root.name="HandmadeAirTank"
	var paint:=MAT.worn(MAT.Kind.PLASTIC,Color(.80,.60,.14),.45)
	var rubber:=MAT.make(MAT.Kind.PLASTIC,Color(.045,.048,.05),.9)
	var brass:=MAT.make(MAT.Kind.METAL,Color(.72,.55,.26),.32,.9)
	var chrome:=MAT.make(MAT.Kind.METAL,Color(.70,.72,.74),.25,.95)
	var webbing:=MAT.make(MAT.Kind.CLOTH,Color(.07,.075,.08),.95)
	var plate:=MAT.make(MAT.Kind.PLASTIC,Color(.17,.18,.19),.7)
	var label:=MAT.worn(MAT.Kind.PLASTIC,Color(.80,.80,.74),.6)
	var rope:=MAT.make(MAT.Kind.CLOTH,Color(.55,.42,.24),.95)
	var body:=MESH.lathe("tank_body",PackedVector2Array([Vector2(0,-.272),Vector2(.05,-.271),Vector2(.077,-.264),Vector2(.085,-.245),
		Vector2(.085,.168),Vector2(.081,.205),Vector2(.068,.238),Vector2(.046,.258),Vector2(.025,.268),Vector2(.021,.272),Vector2(.021,.292),Vector2(0,.292)]),22)
	MESH.part(root,body,paint,Vector3.ZERO,"SteelCylinder")
	MESH.part(root,MESH.lathe("tank_boot",PackedVector2Array([Vector2(.0,-.286),Vector2(.082,-.286),Vector2(.0895,-.275),Vector2(.0895,-.185),Vector2(.086,-.18)]),22),rubber,Vector3.ZERO,"RubberBoot")
	MESH.part(root,MESH.lathe("tank_label",PackedVector2Array([Vector2(.0858,.02),Vector2(.0862,.02),Vector2(.0862,.105),Vector2(.0858,.105)]),22),label,Vector3.ZERO,"FadedLabel")
	# Valve: brass body, side outlet, black knob with grip ridges.
	MESH.part(root,MESH.lathe("tank_valve",PackedVector2Array([Vector2(0,.29),Vector2(.024,.29),Vector2(.024,.33),Vector2(.018,.336),Vector2(.012,.336),Vector2(.012,.35),Vector2(0,.35)]),16),brass,Vector3.ZERO,"BrassValve")
	var ridges:=PackedVector2Array([Vector2(0,.35)])
	for i in 7:ridges.append(Vector2(.026 if i%2==0 else .029,.352+i*.003))
	ridges.append(Vector2(0,.373))
	MESH.part(root,MESH.lathe("tank_knob",ridges,20),rubber,Vector3.ZERO,"ValveKnob")
	var outlet:=MESH.part(root,MESH.lathe("tank_outlet",PackedVector2Array([Vector2(0,0),Vector2(.011,0),Vector2(.011,.03),Vector2(0,.03)]),12),brass,Vector3(.02,.315,0),"ValveOutlet")
	outlet.rotation.z=-PI/2
	# Regulator first stage clamped onto the outlet.
	var first:=MESH.part(root,MESH.lathe("tank_first_stage",PackedVector2Array([Vector2(0,0),Vector2(.021,0),Vector2(.024,.006),Vector2(.024,.046),Vector2(.019,.052),Vector2(0,.052)]),18),chrome,Vector3(.05,.315,0),"FirstStage")
	first.rotation.z=-PI/2
	# Hose to the mouthpiece and a shorter one to the pressure gauge.
	var hose_path:=PackedVector3Array()
	for i in 17:
		var t:=float(i)/16
		hose_path.append(Vector3(.1+sin(t*PI)*.06,.315+.03*sin(t*PI*.8)-t*.25,t*.14))
	MESH.part(root,MESH.tube("tank_hose",hose_path,.0085,8),rubber,Vector3.ZERO,"RegulatorHose")
	var end:=hose_path[hose_path.size()-1]
	MESH.part(root,MESH.rounded_box("tank_second_stage",Vector3(.055,.05,.034),.014,2),rubber,end+Vector3(0,-.012,.016),"SecondStage")
	var mouth:=MESH.part(root,MESH.lathe("tank_mouthpiece",PackedVector2Array([Vector2(0,0),Vector2(.013,0),Vector2(.016,.012),Vector2(.016,.02),Vector2(0,.02)]),12),MAT.make(MAT.Kind.PLASTIC,Color(.10,.11,.12),.6),end+Vector3(0,-.012,.034),"Mouthpiece")
	mouth.rotation.x=PI/2
	var gauge_path:=PackedVector3Array()
	for i in 13:
		var t:=float(i)/12
		gauge_path.append(Vector3(.09+sin(t*PI)*.03,.31-t*.42,-.02-t*.02))
	MESH.part(root,MESH.tube("tank_gauge_hose",gauge_path,.0075,8),rubber,Vector3.ZERO,"GaugeHose")
	var gauge_at:=gauge_path[gauge_path.size()-1]+Vector3(0,-.03,0)
	var housing:=MESH.part(root,MESH.lathe("tank_gauge",PackedVector2Array([Vector2(0,0),Vector2(.03,0),Vector2(.033,.006),Vector2(.033,.016),Vector2(.028,.02),Vector2(0,.02)]),20),rubber,gauge_at,"PressureGauge")
	housing.rotation.x=PI/2
	var face:=MESH.part(root,MESH.lathe("tank_gauge_face",PackedVector2Array([Vector2(0,0),Vector2(.026,0),Vector2(.026,.002),Vector2(0,.002)]),20),MAT.make(MAT.Kind.PLASTIC,Color(.92,.92,.88),.4),gauge_at+Vector3(0,0,.0205),"GaugeFace")
	face.rotation.x=PI/2
	ART.box(root,gauge_at+Vector3(.006,.004,.023),Vector3(.016,.0025,.002),MAT.make(MAT.Kind.PLASTIC,Color(.75,.08,.05),.5)).name="GaugeNeedle"
	# Backplate and two webbing cam bands with steel buckles.
	MESH.part(root,MESH.rounded_box("tank_backplate",Vector3(.15,.40,.014),.006,1),plate,Vector3(0,.0,-.098),"Backplate")
	for y in [-.11,.12]:
		MESH.part(root,MESH.lathe("tank_cam_band",PackedVector2Array([Vector2(.0868,-.016),Vector2(.0905,-.016),Vector2(.0905,.016),Vector2(.0868,.016)]),22),webbing,Vector3(0,y,0),"CamBand")
		MESH.part(root,MESH.rounded_box("tank_buckle",Vector3(.042,.036,.012),.004,1),chrome,Vector3(.0,y,.093),"CamBuckle")
	# Handmade touch: a rope lashing tied round the neck as a carry loop.
	var lash:=PackedVector3Array()
	for i in 25:
		var a:=float(i)/24*TAU
		lash.append(Vector3(cos(a)*.03,.262+.004*sin(a*3.0),sin(a)*.03))
	MESH.part(root,MESH.tube("tank_lashing",lash,.0055,5,30.0,3),rope,Vector3.ZERO,"RopeLashing")
	return root

## Shoulder straps and a waist belt for the cylinder when it is worn: they
## run from the backplate over each shoulder and down the chest, so the tank
## reads as strapped on. Local -z points into the wearer's back.
static func add_worn_harness(worn: Node3D) -> void:
	var webbing:=MAT.make(MAT.Kind.CLOTH,Color(.07,.075,.08),.95)
	for side in [-1.0,1.0]:
		var strap:=PackedVector3Array()
		var points:=[Vector3(side*.055,.19,-.10),Vector3(side*.085,.27,-.16),Vector3(side*.095,.25,-.27),Vector3(side*.09,.13,-.34),Vector3(side*.08,-.02,-.345),Vector3(side*.07,-.14,-.33)]
		for index in points.size():strap.append(points[index])
		MESH.part(worn,MESH.tube("tank_shoulder_strap_%d"%int(side),strap,.011,6),webbing,Vector3.ZERO,"ShoulderStrap")
	var belt:=PackedVector3Array()
	for index in 17:
		var a:=lerpf(-PI*.92,PI*.92,float(index)/16.0)
		belt.append(Vector3(sin(a)*.16,-.20,-.21+cos(a)*.13))
	MESH.part(worn,MESH.tube("tank_waist_belt",belt,.012,6),webbing,Vector3.ZERO,"WaistBelt")
	MESH.part(worn,MESH.rounded_box("tank_belt_buckle",Vector3(.05,.04,.012),.004,1),MAT.make(MAT.Kind.METAL,Color(.70,.72,.74),.25,.95),Vector3(0,-.20,-.345),"BeltBuckle")

static func swim_hand(left: bool) -> Node3D:
	var root := Node3D.new();root.name="LeftSwimHand" if left else "RightSwimHand"
	var model:=preload("res://models/first_person_arm.scn").instantiate() as Node3D
	for node in model.find_children("*","MeshInstance3D",true,false):
		var part:=node as MeshInstance3D
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The supplied original model already includes a correctly sized forearm.
	model.scale=Vector3(-1 if left else 1,1,1)
	root.add_child(model)
	return root
