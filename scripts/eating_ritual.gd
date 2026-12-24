extends RefCounted
## Each fruit is opened its own way before the first bite: a banana is peeled,
## a jackfruit broken open and eaten bulb by bulb, a coconut cracked, soft
## fruit split in two. `open` runs 0 to 1 before the bites start.
const PEELED := ["Banana","Partly Ripe Banana"]
const BROKEN := {"Jackfruit":Color(.96,.70,.16),"Coconut":Color(.97,.96,.90),"Custard Apple":Color(.97,.95,.88),"Papaya":Color(.98,.48,.16),"Mango":Color(.99,.66,.14),"Guava":Color(.96,.62,.58)}

static func handles(item: String) -> bool: return item in PEELED or BROKEN.has(item)

static func _paint(tint: Color, rough: float = .6) -> StandardMaterial3D:
	var skin := StandardMaterial3D.new();skin.albedo_color = tint;skin.roughness = rough;skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	return skin

static func _ball(size: Vector3, skin: Material, half: bool = false) -> MeshInstance3D:
	var mesh := SphereMesh.new();mesh.radius = 1.0;mesh.height = 1.0 if half else 2.0;mesh.is_hemisphere = half;mesh.radial_segments = 18;mesh.rings = 9
	var part := MeshInstance3D.new();part.mesh = mesh;part.scale = size;part.material_override = skin
	return part

static func attach(food: Node3D, item: String) -> void:
	var whole: Array[Node] = food.get_children()
	var kit := Node3D.new();kit.name = "Opened"
	if item in PEELED:
		var flesh := _ball(Vector3(.021,.095,.021),_paint(Color(.98,.93,.74),.75));flesh.name = "Flesh";flesh.position.y = .05;kit.add_child(flesh)
		var skin := _paint(Color(.95,.78,.14) if item=="Banana" else Color(.76,.78,.22));var inside := _paint(Color(.97,.92,.72),.85)
		var base := _ball(Vector3(.025,.055,.025),skin);base.position.y = -.045;kit.add_child(base)
		for index in 4:
			var hinge := Node3D.new();hinge.name = "Peel%d"%index;hinge.rotation.y = index*PI*.5
			var bend := Node3D.new();bend.name = "Bend";hinge.add_child(bend);kit.add_child(hinge)
			for layer in 2:
				var strip := MeshInstance3D.new();var shape := PrismMesh.new();shape.size = Vector3(.034,.145,.0025);strip.mesh = shape
				strip.position = Vector3(0,.0725,.0235-layer*.003);strip.material_override = skin if layer==0 else inside;bend.add_child(strip)
	else:
		var flesh_skin := _paint(BROKEN[item],.4)
		var rind := _paint({"Jackfruit":Color(.46,.50,.18),"Coconut":Color(.30,.19,.10),"Custard Apple":Color(.50,.60,.34),"Papaya":Color(.90,.62,.18),"Mango":Color(.86,.52,.16),"Guava":Color(.60,.70,.26)}[item])
		var size := Vector3(.066,.066,.066) if item!="Papaya" else Vector3(.055,.055,.085)
		for side in 2:
			var half := Node3D.new();half.name = "Half%d"%side
			var shell := _ball(size,rind,true);shell.rotation.x = PI;half.add_child(shell)
			var disc := MeshInstance3D.new();var cut := CylinderMesh.new();cut.top_radius = size.x*.94;cut.bottom_radius = size.x*.94;cut.height = .006;cut.radial_segments = 20
			disc.mesh = cut;disc.material_override = flesh_skin;disc.scale.z = size.z/size.x;half.add_child(disc)
			if item in ["Jackfruit","Custard Apple","Papaya"]:
				for seed_of in 6:
					var bulb := _ball(Vector3(.015,.012,.02) if item!="Papaya" else Vector3(.005,.005,.005),_paint(BROKEN[item].lightened(.08),.3) if item!="Papaya" else _paint(Color(.07,.07,.06),.3))
					bulb.position = Vector3(cos(seed_of*1.047)*.034,.009,sin(seed_of*1.047)*.034);half.add_child(bulb)
			kit.add_child(half)
		var piece := _ball(Vector3(.017,.028,.015),flesh_skin);piece.name = "Piece";kit.add_child(piece)
	kit.set_meta("whole",whole)
	food.add_child(kit)
	pose(food,item,0.0,0)

## `open` 0..1 opens it; `bites` is how many have been taken since.
static func pose(food: Node3D, item: String, open: float, bites: int) -> void:
	var kit := food.get_node_or_null("Opened") as Node3D
	if kit==null: return
	for part in kit.get_meta("whole"): if is_instance_valid(part) and part is Node3D: part.visible = open<=.04
	kit.visible = open>.04
	if item in PEELED:
		for index in 4:
			# One strip after another folds down over the hand.
			var down := smoothstep(index*.2,index*.2+.4,open)
			(kit.get_node("Peel%d/Bend"%index) as Node3D).rotation.x = down*2.25
		var flesh := kit.get_node("Flesh") as Node3D
		flesh.scale.y = .095*(1.0-.30*bites);flesh.position.y = .05-.030*bites
		return
	var part_way := smoothstep(.25,1.0,open)
	for side in 2:
		var half := kit.get_node("Half%d"%side) as Node3D
		var way := 1.0 if side==0 else -1.0
		# Two halves stand cut face to cut face, then fall open like a book.
		half.position = Vector3(way*lerpf(.001,.072,part_way),0,.01*part_way)
		half.rotation = Vector3(0,0,-way*PI*.5*(1.0-part_way))
	var piece := kit.get_node("Piece") as Node3D
	piece.visible = open>=1.0 and bites<2
	piece.position = Vector3(0,.055,-.01)
