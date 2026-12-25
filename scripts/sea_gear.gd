extends RefCounted
## Held models of the harpoon gun, the net gun, the bolt and the thrown net.
## Metres; the barrel points down local -Z with the pistol grip at the origin.
## "Load" is the part that leaves the gun when it is fired.
const KIT := preload("res://scripts/machine_kit.gd")
const BLACK := Color(.035,.037,.04)
const STEEL := Color(.55,.57,.6)
const ALLOY := Color(.17,.2,.22)
const ORANGE := Color(.86,.62,.04)
const OLIVE := Color(.05,.30,.36)
const BRASS := Color(.62,.44,.16)
const CORD := Color(.70,.66,.50)
const LEAD := Color(.22,.23,.25)
const GRIP_LIFT := Vector3(0,.048,-.006)

static func create(item: String) -> Node3D:
	var root := Node3D.new()
	root.name = item.replace(" ","")+"Model"
	match item:
		"Harpoon Gun":
			KIT.node(root,_harpoon_gun(),Vector3.ZERO,"Frame")
			var load_part := KIT.node(root,bolt_mesh(),Vector3(0,.092,-.74),"Load")
			load_part.scale = Vector3.ONE
			_muzzle(root,Vector3(0,.092,-.58))
		"Net Gun":
			KIT.node(root,_net_gun(),Vector3.ZERO,"Frame")
			KIT.node(root,_packed_net(),Vector3(0,.075,-.385),"Load")
			_muzzle(root,Vector3(0,.075,-.40))
		"Harpoon":
			KIT.node(root,bolt_mesh(),Vector3(0,.012,-.42),"Frame")
	if item!="Harpoon":
		# The fist closes on the middle of the pistol grip, not on its top.
		for part in root.get_children(): (part as Node3D).position += GRIP_LIFT
	return root

static func _muzzle(root: Node3D, at: Vector3) -> void:
	var marker := Node3D.new()
	marker.name = "Muzzle"
	marker.position = at
	root.add_child(marker)

## Pistol grip with finger ridges, trigger and guard, shared by both guns.
static func _grip(k: RefCounted) -> void:
	k.box(Vector3(.034,.125,.048),Vector3(0,-.035,.008),BLACK,.15,Vector3(-.24,0,0),.011)
	for ridge in 3: k.box(Vector3(.037,.008,.05),Vector3(0,-.012-ridge*.027,.006+ridge*.007),ALLOY,.2,Vector3(-.24,0,0),.002)
	k.box(Vector3(.038,.016,.056),Vector3(0,-.098,.024),ORANGE,.2,Vector3(-.24,0,0),.004)
	k.rod(Vector3(0,.016,-.074),Vector3(0,-.038,-.066),.004,STEEL,.85)
	k.rod(Vector3(0,-.038,-.066),Vector3(0,-.044,-.018),.004,STEEL,.85)
	k.box(Vector3(.008,.032,.009),Vector3(0,-.008,-.036),BRASS,.9,Vector3(.25,0,0),.002)

static func _harpoon_gun() -> ArrayMesh:
	var done := KIT.cached("harpoon_gun")
	if done != null: return done
	var k := KIT.new()
	_grip(k)
	# Receiver on the grip, then the long pressure tube with its bands.
	k.box(Vector3(.046,.056,.17),Vector3(0,.038,-.025),ALLOY,.6,Vector3.ZERO,.012)
	k.rod(Vector3(0,.05,.085),Vector3(0,.05,-.52),.026,OLIVE,.55,-1.0,16)
	k.rod(Vector3(0,.05,-.20),Vector3(0,.05,-.30),.0285,ORANGE,.3,-1.0,16)
	k.rod(Vector3(0,.05,.085),Vector3(0,.05,.11),.028,BLACK,.2,.018,16)
	for z in [-.13,-.34,-.50]: k.ring(.027,.006,Vector3(0,.05,z),ORANGE,.3,Vector3(PI*.5,0,0),20,false,.02)
	# Slotted guide rail that carries the bolt on top of the tube.
	k.box(Vector3(.014,.012,.56),Vector3(0,.079,-.25),BLACK,.4,Vector3.ZERO,.003)
	for side in [-1.0,1.0]: k.box(Vector3(.005,.012,.52),Vector3(side*.011,.087,-.25),STEEL,.85,Vector3.ZERO,.0015)
	# Line reel under the tube with wound cord.
	k.rod(Vector3(-.022,.008,-.19),Vector3(.022,.008,-.19),.018,CORD,0.0,-1.0,16)
	for side in [-1.0,1.0]: k.rod(Vector3(side*.022,.008,-.19),Vector3(side*.029,.008,-.19),.031,BLACK,.3,-1.0,18)
	k.box(Vector3(.012,.03,.02),Vector3(0,.022,-.19),ALLOY,.6,Vector3.ZERO,.003)
	k.rod(Vector3(.029,.008,-.19),Vector3(.052,.008,-.19),.005,STEEL,.85)
	k.ball(.009,Vector3(.055,.008,-.19),ORANGE,.2)
	# Line guide at the muzzle and the sight bead.
	k.ring(.013,.003,Vector3(0,.014,-.505),STEEL,.85,Vector3(PI*.5,0,0),14)
	k.box(Vector3(.008,.04,.012),Vector3(0,.084,.035),BLACK,.3,Vector3.ZERO,.002)
	k.ball(.007,Vector3(0,.108,.035),ORANGE,.2)
	return k.finish("harpoon_gun")

## A steel bolt: tip at the origin, shaft and tail running back along +Z.
static func bolt_mesh() -> ArrayMesh:
	var done := KIT.cached("harpoon_bolt")
	if done != null: return done
	var k := KIT.new()
	k.rod(Vector3(0,0,.62),Vector3(0,0,.06),.0065,STEEL,.92,-1.0,8)
	k.rod(Vector3(0,0,.065),Vector3(0,0,0),.012,STEEL,.92,.0006,8)
	for side in [-1.0,1.0]:
		k.rod(Vector3(side*.006,0,.04),Vector3(side*.028,0,.098),.0042,STEEL,.92,.0008,6)
	k.ring(.009,.003,Vector3(0,0,.615),BRASS,.9,Vector3(PI*.5,0,0),12)
	k.rod(Vector3(0,0,.09),Vector3(0,0,.115),.0095,BRASS,.9,-1.0,10)
	return k.finish("harpoon_bolt")

static func _net_gun() -> ArrayMesh:
	var done := KIT.cached("net_gun")
	if done != null: return done
	var k := KIT.new()
	_grip(k)
	k.box(Vector3(.062,.07,.19),Vector3(0,.038,-.02),OLIVE,.45,Vector3.ZERO,.018)
	# Wide bore that holds the folded net, with a flared, ringed mouth.
	k.lathe(PackedVector2Array([Vector2(.0,0),Vector2(.046,0),Vector2(.058,.03),Vector2(.058,.20),Vector2(.066,.27),Vector2(.074,.29),Vector2(.066,.29),Vector2(.05,.22),Vector2(.0,.22)]),
		Vector3(0,.075,-.09),OLIVE,.5,Vector3(-PI*.5,0,0),22)
	for z in [-.13,-.27]: k.ring(.060,.006,Vector3(0,.075,z),ORANGE,.3,Vector3(PI*.5,0,0),22,false,.02)
	k.ring(.071,.005,Vector3(0,.075,-.378),STEEL,.85,Vector3(PI*.5,0,0),24)
	# Gas bottle slung under the barrel, with its brass valve and feed pipe.
	k.rod(Vector3(0,-.008,-.10),Vector3(0,-.008,-.27),.028,ORANGE,.35,-1.0,16)
	k.ball(.028,Vector3(0,-.008,-.27),ORANGE,.35,false,Vector3(1,1,.6))
	k.rod(Vector3(0,-.008,-.10),Vector3(0,-.008,-.072),.012,BRASS,.9)
	k.rod(Vector3(0,-.008,-.08),Vector3(0,.03,-.06),.006,BRASS,.9)
	k.box(Vector3(.016,.03,.02),Vector3(0,.012,-.19),BLACK,.3,Vector3.ZERO,.003)
	k.box(Vector3(.012,.022,.012),Vector3(0,.146,-.33),ORANGE,.2,Vector3.ZERO,.002)
	k.box(Vector3(.01,.04,.014),Vector3(0,.122,-.12),BLACK,.4,Vector3.ZERO,.002)
	k.box(Vector3(.028,.014,.016),Vector3(0,.145,-.12),BLACK,.4,Vector3.ZERO,.002)
	return k.finish("net_gun")

## The folded net seen in the mouth of the gun: coils of cord and the weights.
static func _packed_net() -> ArrayMesh:
	var done := KIT.cached("packed_net")
	if done != null: return done
	var k := KIT.new()
	k.ball(.046,Vector3(0,0,.012),CORD,0.0,false,Vector3(1,1,.45))
	for radius in [.016,.030,.043]: k.ring(radius,.0042,Vector3(0,0,-.010+radius*.12),Color(.45,.43,.33),0.0,Vector3(PI*.5,0,0),16)
	for index in 8:
		var angle := float(index)/8.0*TAU
		k.ball(.010,Vector3(cos(angle)*.052,sin(angle)*.052,.0),LEAD,.8,false,Vector3.ONE,8)
	return k.finish("packed_net")

## The opened net, mouth toward -Z with radius 1, the closed end trailing back.
static func open_net() -> ArrayMesh:
	var done := KIT.cached("open_net")
	if done != null: return done
	var k := KIT.new()
	var rings := [Vector2(.0,.80),Vector2(.38,.66),Vector2(.68,.46),Vector2(.89,.22),Vector2(1.0,.0)]
	var spokes := 14
	for index in spokes:
		for row in rings.size()-1:
			# Cords cross on the diagonal so the mesh reads as netting.
			for lean in [-1.0,1.0]:
				var from: float = float(index)/spokes*TAU+row*lean*TAU/spokes*.5
				var to: float = from+lean*TAU/spokes*.5
				var a: Vector2 = rings[row]
				var b: Vector2 = rings[row+1]
				k.rod(Vector3(cos(from)*a.x,sin(from)*a.x,a.y),Vector3(cos(to)*b.x,sin(to)*b.x,b.y),.0065,CORD,0.0,-1.0,3)
	k.ring(1.0,.012,Vector3.ZERO,Color(.55,.50,.36),0.0,Vector3(PI*.5,0,0),32)
	for index in 10:
		var angle := float(index)/10.0*TAU
		k.ball(.04,Vector3(cos(angle),sin(angle),0),LEAD,.8,false,Vector3.ONE,8)
	return k.finish("open_net")
