extends RefCounted
## Modern field equipment for the island side missions, built with MachineKit:
## every still part is one mesh (painted metal plus lamps, one or two draw
## calls) and moving parts are one more. Each root stands with its feet at y=0.
const KIT := preload("res://scripts/machine_kit.gd")
const STEEL := Color(.30,.33,.36)
const DARK := Color(.11,.12,.14)
const BLACK := Color(.045,.048,.055)
const PANEL := Color(.55,.58,.60)
const OLIVE := Color(.24,.29,.17)
const ORANGE := Color(.86,.40,.07)
const YELLOW := Color(.90,.68,.08)
const RED := Color(1.0,.10,.05)
const AMBER := Color(1.0,.62,.12)
const CYAN := Color(.20,.85,1.0)
const GREEN := Color(.30,1.0,.45)

static func _still(root: Node3D, key: String, build: Callable, label: String = "Body", shadow: bool = true) -> MeshInstance3D:
	var mesh := KIT.cached(key)
	if mesh==null:
		var kit := KIT.new()
		build.call(kit)
		mesh = kit.finish(key)
	var made := KIT.node(root,mesh,Vector3.ZERO,label,shadow)
	made.visibility_range_end = 140.0
	return made

## Three splayed legs with flat feet, the stand under most field gear.
static func _tripod(kit: RefCounted, top: float, spread: float, thick: float, color: Color) -> void:
	for index in 3:
		var a := index*TAU/3.0+.5
		var foot := Vector3(cos(a)*spread,.035,sin(a)*spread)
		kit.rod(foot,Vector3(cos(a)*.06,top,sin(a)*.06),thick,color,.7)
		kit.lathe(PackedVector2Array([Vector2(0,0),Vector2(thick*3.2,0),Vector2(thick*2.6,.05),Vector2(0,.07)]),Vector3(foot.x,0,foot.z),BLACK,.6,Vector3.ZERO,8)
		kit.rod(foot.lerp(Vector3(0,top,0),.45),Vector3(0,top*.45,0),thick*.5,DARK)

## AEON's boring rig: four braced outriggers, a lattice mast, a turning bit.
static func drill() -> Node3D:
	var root := Node3D.new();root.name = "AeonDrill"
	_still(root,"mission_drill",func(k: RefCounted) -> void:
		for x in [-1.0,1.0]:
			for z in [-1.0,1.0]:
				var foot := Vector3(x*1.05,0,z*1.05)
				k.lathe(PackedVector2Array([Vector2(0,0),Vector2(.24,0),Vector2(.22,.07),Vector2(.09,.10),Vector2(0,.10)]),foot,BLACK,.6,Vector3.ZERO,10)
				k.rod(foot+Vector3.UP*.08,Vector3(x*.45,.62,z*.45),.065,STEEL)
				k.rod(foot+Vector3.UP*.08,Vector3(x*.40,.30,z*.40),.035,DARK)
				k.rod(Vector3(x*.34,.60,z*.34),Vector3(x*.16,2.55,z*.16),.042,DARK)
		# Deck, motor housing and cable drum.
		k.box(Vector3(1.05,.16,1.05),Vector3(0,.66,0),STEEL,.7)
		k.box(Vector3(.46,.42,.34),Vector3(0,.95,-.38),DARK,.55)
		k.box(Vector3(.40,.03,.30),Vector3(0,1.17,-.38),ORANGE,.3)
		for index in 5: k.box(Vector3(.36,.018,.02),Vector3(0,.82+index*.055,-.555),BLACK,.3)
		k.rod(Vector3(-.36,.93,.36),Vector3(.36,.93,.36),.17,BLACK,.5,-1.0,14)
		for x in [-.38,.38]: k.ring(.19,.025,Vector3(x,.93,.36),STEEL,.7,Vector3(0,0,PI*.5),16)
		k.box(Vector3(.30,.40,.10),Vector3(.45,1.00,0),PANEL,.4,Vector3(0,PI*.5,0))
		k.box(Vector3(.02,.20,.22),Vector3(.51,1.04,0),RED,0.0,Vector3.ZERO,0.0,1.0,true)
		# Mast bracing and crown.
		for level in 4:
			var y := 1.05+level*.42
			var w := lerpf(.31,.17,(y-.6)/1.95)
			for turn in 4:
				var a := Basis(Vector3.UP,turn*PI*.5)
				k.rod(a*Vector3(-w,y,w),a*Vector3(w*.9,y+.40,w*.9),.018,STEEL)
				k.rod(a*Vector3(-w,y,w),a*Vector3(w,y,w),.022,STEEL)
		k.box(Vector3(.46,.12,.46),Vector3(0,2.60,0),STEEL,.7)
		k.box(Vector3(.30,.22,.30),Vector3(0,2.76,0),DARK,.5)
		k.rod(Vector3(0,2.86,0),Vector3(0,3.08,0),.025,STEEL)
		k.ball(.075,Vector3(0,3.12,0),RED,0.0,true)
		for x in [-1.0,1.0]: k.rod(Vector3(x*.20,2.62,0),Vector3(x*.36,.95,.34),.016,BLACK,.2)
		k.ring(.30,.05,Vector3(0,.10,0),BLACK,.4)
		)
	var bit := _still(root,"mission_drill_bit",func(k: RefCounted) -> void:
		k.rod(Vector3(0,.12,0),Vector3(0,2.45,0),.07,PANEL,.85,-1.0,10)
		k.lathe(PackedVector2Array([Vector2(0,0),Vector2(.17,.20),Vector2(.17,.34),Vector2(.07,.40),Vector2(0,.40)]),Vector3.ZERO,STEEL,.8,Vector3.ZERO,6)
		for index in 26:
			var a := index*.75
			var y := .42+index*.048
			k.box(Vector3(.17,.028,.07),Vector3(cos(a)*.11,y,sin(a)*.11),ORANGE,.5,Vector3(0,-a,.16))
		k.lathe(PackedVector2Array([Vector2(0,0),Vector2(.14,0),Vector2(.14,.16),Vector2(0,.16)]),Vector3(0,2.30,0),DARK,.6,Vector3.ZERO,8)
		,"Spin",false)
	bit.position.y = 0.0
	return root

## A relay: equipment cabinet, solar panel, mast with a slowly turning head.
static func relay() -> Node3D:
	var root := Node3D.new();root.name = "AeonRelay"
	_still(root,"mission_relay",func(k: RefCounted) -> void:
		for x in [-.42,.42]:
			k.box(Vector3(.16,.10,.86),Vector3(x,.05,0),BLACK,.5)
		k.box(Vector3(1.02,.90,.62),Vector3(0,.55,0),STEEL,.65)
		k.box(Vector3(1.08,.07,.68),Vector3(0,1.03,0),DARK,.5)
		# Front: screen, keypad, status lamps and vents (faces -Z).
		k.box(Vector3(.50,.34,.03),Vector3(-.19,.72,-.315),BLACK,.4)
		k.box(Vector3(.43,.27,.012),Vector3(-.19,.72,-.332),Color(.02,.30,.38),0.0,Vector3.ZERO,0.0,1.0,true)
		for row in 4: k.box(Vector3(.30-.04*(row%3),.012,.006),Vector3(-.22,.81-row*.055,-.340),CYAN,0.0,Vector3.ZERO,0.0,1.0,true)
		for row in 3:
			for column in 3: k.box(Vector3(.05,.04,.02),Vector3(.20+column*.075,.66+row*.06,-.318),PANEL,.5)
		for index in 3: k.ball(.022,Vector3(.21+index*.075,.90,-.32),[GREEN,AMBER,RED][index],0.0,true)
		for index in 6: k.box(Vector3(.80,.02,.02),Vector3(0,.20+index*.045,-.312),BLACK,.3)
		k.bolts([Vector3(-.47,.96,-.313),Vector3(.47,.96,-.313),Vector3(-.47,.14,-.313),Vector3(.47,.14,-.313)],.022,Vector3(-PI*.5,0,0))
		# Side solar panel on an arm.
		k.rod(Vector3(.50,.85,0),Vector3(.80,1.00,0),.03,DARK)
		k.box(Vector3(.62,.04,.78),Vector3(1.02,1.06,0),DARK,.5,Vector3(0,0,-.32))
		for i in 3:
			for j in 4: k.box(Vector3(.16,.012,.165),Vector3(.83+i*.18,1.148-i*.060,-.27+j*.18),Color(.04,.09,.22),.75,Vector3(0,0,-.32))
		# Mast and guy cables.
		k.rod(Vector3(-.30,1.02,.14),Vector3(-.30,2.55,.14),.04,PANEL,.8,.028)
		for y in [1.5,2.0]: k.ring(.05,.014,Vector3(-.30,y,.14),BLACK,.5)
		for end in [Vector3(-1.05,.02,.55),Vector3(.45,.02,.75),Vector3(-.55,.02,-.85)]:
			k.rod(Vector3(-.30,2.20,.14),end,.008,BLACK,.3)
			k.rod(end-Vector3.UP*.02,end+Vector3.UP*.10,.025,DARK)
		)
	var head := _still(root,"mission_relay_head",func(k: RefCounted) -> void:
		k.box(Vector3(.14,.12,.14),Vector3(0,.04,0),DARK,.6)
		k.lathe(PackedVector2Array([Vector2(0,0),Vector2(.09,.01),Vector2(.22,.06),Vector2(.31,.13),Vector2(.32,.15),Vector2(.28,.14),Vector2(.19,.09),Vector2(.07,.05),Vector2(0,.045)]),Vector3(.04,.16,0),PANEL,.6,Vector3(0,0,-PI*.5),18)
		k.rod(Vector3(.09,.16,0),Vector3(.34,.16,0),.012,DARK)
		k.ball(.035,Vector3(.35,.16,0),CYAN,0.0,true)
		k.rod(Vector3(-.03,.10,0),Vector3(-.03,.52,0),.010,DARK)
		k.ball(.030,Vector3(-.03,.54,0),RED,0.0,true)
		for y in [.24,.34,.44]: k.box(Vector3(.20-y*.2,.012,.012),Vector3(-.03,y,0),DARK,.7)
		,"Spin",false)
	head.position = Vector3(-.30,2.55,.14)
	return root

## The defence beacon: a tripod lamp column with its own power pack.
static func beacon() -> Node3D:
	var root := Node3D.new();root.name = "RescueBeacon"
	_still(root,"mission_beacon",func(k: RefCounted) -> void:
		_tripod(k,1.15,.72,.035,STEEL)
		k.rod(Vector3(0,.55,0),Vector3(0,2.05,0),.06,PANEL,.8,-1.0,12)
		k.box(Vector3(.42,.30,.30),Vector3(0,.62,0),ORANGE,.35)
		k.box(Vector3(.20,.06,.02),Vector3(0,.68,-.155),GREEN,0.0,Vector3.ZERO,0.0,1.0,true)
		for y in [.50,.74]: k.box(Vector3(.44,.025,.32),Vector3(0,y,0),DARK,.6)
		k.rod(Vector3(.21,.55,0),Vector3(.06,1.05,0),.018,BLACK,.2)
		k.lathe(PackedVector2Array([Vector2(0,0),Vector2(.19,0),Vector2(.19,.07),Vector2(0,.07)]),Vector3(0,2.02,0),DARK,.6,Vector3.ZERO,16)
		k.lathe(PackedVector2Array([Vector2(0,0),Vector2(.135,0),Vector2(.135,.22),Vector2(0,.22)]),Vector3(0,2.09,0),AMBER,0.0,Vector3.ZERO,16,true)
		for index in 6:
			var a := index*TAU/6.0
			k.rod(Vector3(cos(a)*.16,2.08,sin(a)*.16),Vector3(cos(a)*.16,2.33,sin(a)*.16),.012,DARK)
		k.lathe(PackedVector2Array([Vector2(0,0),Vector2(.20,0),Vector2(.17,.06),Vector2(.04,.11),Vector2(0,.11)]),Vector3(0,2.31,0),DARK,.6,Vector3.ZERO,16)
		k.rod(Vector3(0,2.41,0),Vector3(0,2.70,0),.010,STEEL)
		k.ball(.028,Vector3(0,2.71,0),RED,0.0,true)
		)
	return root

## A dropped supply pod: ribbed hard case with latches, skids and a lamp.
static func crate() -> Node3D:
	var root := Node3D.new();root.name = "SupplyCrate"
	_still(root,"mission_crate",func(k: RefCounted) -> void:
		for z in [-.30,.30]: k.box(Vector3(1.14,.07,.10),Vector3(0,.035,z),BLACK,.6)
		k.box(Vector3(1.02,.52,.70),Vector3(0,.33,0),OLIVE,.3,Vector3.ZERO,.07)
		k.box(Vector3(1.06,.14,.74),Vector3(0,.66,0),OLIVE*1.15,.3,Vector3.ZERO,.06)
		k.box(Vector3(1.075,.025,.755),Vector3(0,.585,0),BLACK,.4)
		for x in [-.36,.36]:
			k.box(Vector3(.09,.70,.76),Vector3(x,.38,0),DARK,.5,Vector3.ZERO,.02)
			for z in [-.385,.385]: k.box(Vector3(.07,.12,.025),Vector3(x,.59,z),PANEL,.8)
		k.box(Vector3(.34,.20,.012),Vector3(0,.33,-.357),YELLOW,.2)
		for x in [-.09,0.0,.09]: k.box(Vector3(.035,.22,.006),Vector3(x,.33,-.366),BLACK,.2,Vector3(0,0,.6))
		for x in [-.56,.56]: k.rod(Vector3(x,.48,-.18),Vector3(x,.48,.18),.025,PANEL,.8)
		k.box(Vector3(.14,.05,.14),Vector3(0,.755,0),DARK,.5)
		k.ball(.045,Vector3(0,.79,0),AMBER,0.0,true)
		)
	return root

## A half-buried AEON core canister with its cables, and the spoil round it.
static func core() -> Node3D:
	var root := Node3D.new();root.name = "BuriedCore"
	_still(root,"mission_core",func(k: RefCounted) -> void:
		var soil := Color(.30,.23,.14)
		k.lathe(PackedVector2Array([Vector2(.80,-.06),Vector2(.62,.05),Vector2(.42,.12),Vector2(.30,.06),Vector2(0,.05)]),Vector3.ZERO,soil,0.0,Vector3.ZERO,16)
		for index in 9:
			var a := index*2.4
			k.ball(.07+.02*(index%3),Vector3(cos(a)*(.50+.12*(index%2)),.05,sin(a)*(.50+.12*(index%2))),soil*.8,0.0,false,Vector3(1,.6,1.2),7)
		var tilt := Vector3(.5,0,.22)
		var up := Basis.from_euler(tilt)*Vector3.UP
		k.lathe(PackedVector2Array([Vector2(0,0),Vector2(.20,0),Vector2(.20,.46),Vector2(.14,.52),Vector2(0,.52)]),Vector3(0,-.04,0),STEEL,.75,tilt,16)
		for h in [.14,.34]: k.ring(.205,.028,Vector3(0,-.04,0)+up*h,BLACK,.5,tilt)
		k.ring(.208,.012,Vector3(0,-.04,0)+up*.24,CYAN,0.0,tilt,18,true)
		k.ball(.08,Vector3(0,-.04,0)+up*.53,CYAN,0.0,true,Vector3(1,.6,1))
		)
	return root

## A cable marker: a short stake with a lamp and a coil of black cable.
static func post() -> Node3D:
	var root := Node3D.new();root.name = "CableMarker"
	_still(root,"mission_post",func(k: RefCounted) -> void:
		k.lathe(PackedVector2Array([Vector2(0,0),Vector2(.14,0),Vector2(.11,.06),Vector2(0,.07)]),Vector3.ZERO,DARK,.5,Vector3.ZERO,10)
		k.rod(Vector3.ZERO,Vector3(0,.78,0),.028,PANEL,.8)
		for y in [.46,.58]: k.rod(Vector3(0,y,0),Vector3(0,y+.07,0),.034,ORANGE,.3)
		k.box(Vector3(.09,.11,.09),Vector3(0,.83,0),DARK,.5)
		k.ball(.045,Vector3(0,.91,0),AMBER,0.0,true)
		for index in 3: k.ring(.13+index*.012,.016,Vector3(.02,.03+index*.028,.01),BLACK,.2)
		)
	return root

## The job post of an offer: a slim signal mast with a lit diamond.
static func signal_post() -> Node3D:
	var root := Node3D.new();root.name = "SignalPost"
	_still(root,"mission_signal",func(k: RefCounted) -> void:
		_tripod(k,.62,.36,.020,STEEL)
		k.rod(Vector3(0,.50,0),Vector3(0,1.62,0),.026,PANEL,.8)
		k.box(Vector3(.26,.34,.09),Vector3(0,1.15,0),DARK,.55)
		k.box(Vector3(.19,.11,.012),Vector3(0,1.21,-.049),Color(.02,.30,.38),0.0,Vector3.ZERO,0.0,1.0,true)
		k.box(Vector3(.15,.015,.006),Vector3(0,1.08,-.049),CYAN,0.0,Vector3.ZERO,0.0,1.0,true)
		k.box(Vector3(.13,.13,.13),Vector3(0,1.74,0),AMBER,0.0,Vector3(.6155,0,PI*.25),.012,1.0,true)
		k.ring(.14,.008,Vector3(0,1.74,0),DARK,.6,Vector3(PI*.5,0,0))
		)
	return root

## A timed charge on short legs with a red lamp and counter window.
static func charge() -> Node3D:
	var root := Node3D.new();root.name = "AeonCharge"
	_still(root,"mission_charge",func(k: RefCounted) -> void:
		_tripod(k,.30,.30,.018,DARK)
		for x in [-.085,.085]:
			k.rod(Vector3(x,.30,-.19),Vector3(x,.30,.19),.078,Color(.40,.09,.06),.35,-1.0,12)
			for z in [-.12,.12]: k.ring(.082,.012,Vector3(x,.30,z),BLACK,.5,Vector3(PI*.5,0,0),14)
		k.box(Vector3(.22,.07,.18),Vector3(0,.40,0),DARK,.55)
		k.box(Vector3(.13,.012,.07),Vector3(0,.442,-.02),RED,0.0,Vector3.ZERO,0.0,1.0,true)
		k.ball(.035,Vector3(0,.475,.06),RED,0.0,true)
		for x in [-.09,.09]: k.rod(Vector3(x,.37,.19),Vector3(x*.4,.44,.06),.008,YELLOW,.2)
		)
	return root

## Something worth a sample: a cluster of crystals with a survey flag.
static func sample(kind: String) -> Node3D:
	var root := Node3D.new();root.name = "SampleSite"
	var tint: Color = {"volcano":Color(1.0,.36,.08),"winter":Color(.45,.80,1.0),"spring":Color(.45,1.0,.35),"temple":Color(1.0,.78,.25)}.get(kind,Color(.30,1.0,.80))
	_still(root,"mission_sample_"+kind,func(k: RefCounted) -> void:
		var rock := Color(.22,.21,.20)
		k.ball(.24,Vector3(0,.02,0),rock,.1,false,Vector3(1.2,.45,1),9)
		for index in 6:
			var a := index*1.9
			var lean := Vector3(cos(a),0,sin(a))*(.05 if index==0 else .14)
			var tall := .42 if index==0 else .17+.05*(index%3)
			k.rod(lean*.7,lean*1.6+Vector3.UP*tall,.045 if index==0 else .032,tint*.80,.35,.006,6,index%2==0)
		k.rod(Vector3(.34,0,.08),Vector3(.34,.86,.08),.012,PANEL,.8)
		k.box(Vector3(.22,.14,.008),Vector3(.45,.77,.08),ORANGE,.1)
		k.ball(.022,Vector3(.34,.89,.08),tint,0.0,true)
		)
	return root

## The cable lying on the ground between the markers, as one mesh.
static func cable(points: PackedVector3Array) -> MeshInstance3D:
	var kit := KIT.new()
	for index in points.size()-1: kit.rod(points[index],points[index+1],.022,BLACK,.25,-1.0,6)
	var made := MeshInstance3D.new()
	made.name = "CableRun"
	made.mesh = kit.finish("mission_cable_run")
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visibility_range_end = 120.0
	return made
