extends RefCounted
## Held guns (baked models from armoury.gd) and small salvage props. Guns point
## along -Z with the grip at the origin, so the existing hand rigs hold them.
## Each gun has a "Muzzle" marker; slide and magazine are separate moving parts.
const ARMOURY := preload("res://scripts/armoury.gd")
const KIT := preload("res://scripts/machine_kit.gd")
const GUNS := ["Salvage Pistol","Scrap Rifle","Arc Cannon"]
const SEA := ["Harpoon Gun","Net Gun"]
const SEA_GEAR := preload("res://scripts/sea_gear.gd")
const ITEMS := ["Power Sword","Salvage Pistol","Scrap Rifle","Arc Cannon","Ammo Clip","Power Cell","Robot Scrap","Suit Core","Exo Suit","Guard Frame","Guard Legs","Guard Cannon","Guard Mind","Harpoon Gun","Net Gun","Harpoon","Sparrow Robot","Kite Robot","Shell Robot","Mender Robot","Ram Robot"]
const BLACK := Color(.028,.03,.033)
const GUNMETAL := Color(.10,.11,.12)
const STEEL := Color(.30,.32,.34)
const WOOD := Color(.16,.065,.022)
const BRASS := Color(.62,.44,.16)
const RED := Color(.36,.018,.012)
const GOLD := Color(.60,.34,.05)
const CYAN := Color(.05,.55,1.0)

static func create(item: String) -> Node3D:
	if item in SEA or item=="Harpoon": return SEA_GEAR.create(item)
	var ally: String = preload("res://scripts/army_kinds.gd").item_kind(item)
	if not ally.is_empty():
		var small: Node3D = preload("res://scripts/army_kinds.gd").create(ally);small.scale = Vector3.ONE*.28
		return small
	var root := Node3D.new()
	root.name = item.replace(" ","")+"Model"
	match item:
		"Salvage Pistol":
			ARMOURY.node(root,"pistol","Frame",Vector3.ZERO,"Frame")
			ARMOURY.node(root,"pistol","Slide",Vector3(0,.072,-.105),"Slide")
			ARMOURY.node(root,"pistol","Magazine",Vector3(0,-.045,.014),"Magazine").rotation.x = -.22
			_muzzle(root,Vector3(0,.076,-.245))
		"Scrap Rifle":
			ARMOURY.node(root,"rifle","Frame",Vector3.ZERO,"Frame")
			ARMOURY.node(root,"rifle","Slide",Vector3(.030,.075,-.06),"Slide")
			ARMOURY.node(root,"rifle","Magazine",Vector3(0,-.075,-.165),"Magazine").rotation.x = .20
			_muzzle(root,Vector3(0,.068,-.74))
		"Arc Cannon":
			ARMOURY.node(root,"arc","Frame",Vector3.ZERO,"Frame")
			ARMOURY.node(root,"arc","Slide",Vector3(0,.075,-.40),"Slide")
			ARMOURY.node(root,"arc","Magazine",Vector3(0,.0,-.145),"Magazine")
			_muzzle(root,Vector3(0,.075,-.66))
		"Power Sword":
			ARMOURY.node(root,"sword","Frame",Vector3.ZERO,"Frame")
			var tip := Marker3D.new();tip.name = "Tip";tip.position = Vector3(0,0,-1.32);root.add_child(tip)
		"Ammo Clip": KIT.node(root,_bullets(),Vector3.ZERO,"Frame")
		"Power Cell": ARMOURY.node(root,"arc","Magazine",Vector3.ZERO,"Frame")
		"Robot Scrap": KIT.node(root,_scrap(),Vector3.ZERO,"Frame")
		"Suit Core": KIT.node(root,_core(),Vector3.ZERO,"Frame")
		"Exo Suit": ARMOURY.node(root,"suit","ExoSuit",Vector3(0,-1.35,0),"Frame").rotation.y = PI
		"Guard Frame","Guard Legs","Guard Cannon": _guard(root,item)
		"Guard Mind": KIT.node(root,_mind(),Vector3.ZERO,"Frame")
	return root

## The same baked parts Kaval is built from, small enough to carry.
static func _guard(root: Node3D, item: String) -> void:
	var paint := ARMOURY.machine_material("stalker")
	var list: Array = {"Guard Frame":[["Hull",Vector3.ZERO]],"Guard Cannon":[["Turret",Vector3.ZERO]],"Guard Legs":[["Thigh",Vector3(-.16,0,.2)],["Knee",Vector3(-.16,.26,-.32)],["Thigh",Vector3(.16,0,.2)],["Knee",Vector3(.16,.26,-.32)]]}[item]
	var holder := Node3D.new();holder.name = "Frame";holder.scale = Vector3.ONE*(.30 if item!="Guard Cannon" else .42);root.add_child(holder)
	for entry in list:
		var made := ARMOURY.node(holder,"stalker",entry[0],entry[1],entry[0]);made.material_override = paint
		made.set_instance_shader_parameter("tint",Color(.05,.62,1.0,1.0))

static func _mind() -> ArrayMesh:
	var done := KIT.cached("mind")
	if done != null: return done
	var k := KIT.new()
	k.ball(.055,Vector3.ZERO,CYAN,0,true,Vector3.ONE,16)
	for turn in [Vector3.ZERO,Vector3(PI*.5,0,0),Vector3(0,0,PI*.5)]: k.ring(.072,.010,Vector3.ZERO,STEEL,.85,turn,24)
	k.box(Vector3(.09,.022,.09),Vector3(0,-.078,0),BLACK,.5,Vector3.ZERO,.006)
	for side in [-1.0,1.0]: k.rod(Vector3(side*.035,-.07,0),Vector3(side*.066,.02,0),.006,BRASS,.9)
	return k.finish("mind")

static func _muzzle(root: Node3D, at: Vector3) -> void:
	var marker := Node3D.new()
	marker.name = "Muzzle"
	marker.position = at
	root.add_child(marker)

static func _bullets() -> ArrayMesh:
	var done := KIT.cached("bullets")
	if done != null: return done
	var k := KIT.new()
	k.box(Vector3(.17,.05,.10),Vector3(0,-.035,0),Color(.20,.23,.13),.4,Vector3.ZERO,.008)
	for index in 10:
		var at := Vector3(-.062+(index%5)*.031,.0,-.022+floorf(index/5.0)*.044)
		k.lathe(PackedVector2Array([Vector2(.0125,-.03),Vector2(.0125,.032),Vector2(.0095,.040),Vector2(.0095,.048)]),at,BRASS,.9,Vector3.ZERO,10)
		k.lathe(PackedVector2Array([Vector2(.0092,.046),Vector2(.0085,.060),Vector2(.005,.074),Vector2(0,.080)]),at,Color(.55,.24,.11),.8,Vector3.ZERO,10)
	return k.finish("bullets")

static func _scrap() -> ArrayMesh:
	var done := KIT.cached("scrap")
	if done != null: return done
	var k := KIT.new()
	k.box(Vector3(.20,.025,.15),Vector3(0,-.03,0),Color(.43,.45,.455),.3,Vector3(.10,.3,.06),.008,.8)
	k.box(Vector3(.10,.030,.09),Vector3(.02,.005,.0),Color(.62,.17,.02),.2,Vector3(-.2,.9,.12),.006)
	for tooth in 10:
		var a := float(tooth)/10.0*TAU
		k.box(Vector3(.016,.016,.014),Vector3(-.055+cos(a)*.044,.022,.03+sin(a)*.044),STEEL,.85,Vector3(0,-a,0),.002)
	k.ring(.034,.012,Vector3(-.055,.022,.03),STEEL,.85,Vector3.ZERO,16)
	k.rod(Vector3(.0,-.01,-.06),Vector3(.10,.05,-.02),.008,Color(.70,.10,.05),.1,-1.0,7)
	k.rod(Vector3(-.09,-.01,-.04),Vector3(.05,.035,-.07),.012,Color(.30,.33,.36),.8)
	k.ball(.016,Vector3(.06,.035,.035),Color(1,.1,.03),0,true,Vector3.ONE,10)
	return k.finish("scrap")

static func _core() -> ArrayMesh:
	var done := KIT.cached("core")
	if done != null: return done
	var k := KIT.new()
	k.ring(.085,.018,Vector3.ZERO,STEEL,.9,Vector3(PI/2,0,0),26,false,.05)
	k.ball(.055,Vector3.ZERO,CYAN,0,true,Vector3(1,1,.6),18)
	k.ring(.062,.005,Vector3(0,0,-.018),CYAN,0,Vector3(PI/2,0,0),24,true)
	for spoke in 8:
		var a := float(spoke)/8.0*TAU
		k.box(Vector3(.018,.030,.038),Vector3(cos(a)*.072,sin(a)*.072,0),GOLD,.8,Vector3(0,0,a-PI/2),.003)
	return k.finish("core")
