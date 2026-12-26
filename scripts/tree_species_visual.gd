extends RefCounted
## Procedural, realistic-looking trees for the planted species that have no
## supplied model: Mango, Kapok and Bamboo. Each tree is one bark mesh and one
## leaf mesh, built once per species and shape variant and then shared, so a
## whole orchard costs two draw calls per tree. Leaves are drawn by
## shaders/broadleaf.gdshader and sway in the wind; bark by tree_bark.gdshader.
##
## build(species, variant, sapling) returns a Node3D whose origin is the base of
## the trunk. It holds "Bark" and "Leaves" meshes and, for full trees, a
## "Canopy" marker that plant_instance.gd uses to hang fruit and pods.

const SPECIES := ["Mango", "Kapok", "Bamboo"]
## Trees grown from how the real ones stand (University of Florida, NParks and
## Virginia Tech dendrology descriptions):
##  Mango: stout trunk, dense round crown to near the ground, whorls of long
##   drooping leaves, coppery new flushes, fruit on long hanging stalks.
##  Apple: short twisted trunk, low wide open crown, rough scaly bark, fruit on spurs.
##  Jackfruit: straight trunk, dense dome of glossy leaves, fruit on the trunk itself.
##  Neem: tall, wide airy crown of feathery drooping leaves, furrowed bark.
##  Lantern: the living-light tree of the story; pale twisted stems and long
##   hanging cords that glow at night like foxfire.
## fork/r: trunk height and radius. crown/size: middle and half-size of the crown.
const GROWN := {
	"Mango":{"fork":1.25,"r":.27,"limbs":5,"crown":Vector3(0,2.75,0),"size":Vector3(1.95,1.45,1.95),"tufts":46,"cards":11,"card":.52,"droop":.62,"flush":.16,"twist":.08,"fruit":"Mango","fruits":16,"low":-.62},
	"Apple":{"fork":.95,"r":.17,"limbs":6,"crown":Vector3(0,2.55,0),"size":Vector3(2.05,1.15,2.05),"tufts":42,"cards":10,"card":.42,"droop":.18,"flush":.10,"twist":.24,"fruit":"Apple","fruits":26,"low":-.35},
	"Jackfruit":{"fork":2.0,"r":.25,"limbs":6,"crown":Vector3(0,4.0,0),"size":Vector3(1.75,1.95,1.75),"tufts":46,"cards":11,"card":.50,"droop":.25,"flush":.05,"twist":.05,"fruit":"Jackfruit","fruits":7,"low":-.62},
	"Neem":{"fork":2.2,"r":.26,"limbs":7,"crown":Vector3(0,5.0,0),"size":Vector3(2.8,1.75,2.8),"tufts":54,"cards":9,"card":.74,"droop":.55,"flush":.08,"twist":.12,"low":-.45},
	"Lantern":{"fork":2.4,"r":.42,"limbs":8,"crown":Vector3(0,5.6,0),"size":Vector3(3.4,1.5,3.4),"tufts":46,"cards":5,"card":.70,"droop":.3,"flush":0.0,"twist":.42,"low":-.15,"strands":64},
}
const VARIANTS := 3

static var _mesh_cache := {}
static var _materials := {}


## How a survivor can climb it: trunk radius, where it forks, and how high the
## feet can go before the crown gets too thin. Bamboo is too smooth and thin.
static func climb_shape(species: String, scale: float) -> Dictionary:
	if GROWN.has(species):
		var g: Dictionary = GROWN[species]
		return {"radius":float(g.r)*.96*scale,"fork":float(g.fork)*scale,"top":float(g.crown.y)*scale-1.25}
	if species=="Kapok": return {"radius":.27*scale,"fork":5.6*scale,"top":4.5*scale}
	if species=="Banyan": return {"radius":.60*scale,"fork":4.2*scale,"top":3.1*scale}
	return {}


static func is_species(id: String) -> bool:
	return id in SPECIES


static func build(species: String, variant: int, sapling: bool) -> Node3D:
	var key := "%s:%d:%s" % [species, variant % VARIANTS, sapling]
	if not _mesh_cache.has(key):
		_mesh_cache[key] = _generate(species, variant % VARIANTS, sapling)
	var data: Dictionary = _mesh_cache[key]
	var root := Node3D.new()
	root.name = species + "Tree"
	var bark := MeshInstance3D.new()
	bark.name = "Bark"
	bark.mesh = data["bark"]
	bark.material_override = _bark_material(species)
	root.add_child(bark)
	var leaves := MeshInstance3D.new()
	leaves.name = "Leaves"
	leaves.mesh = data["leaves"]
	leaves.material_override = _leaf_material(species)
	# Leaf cards are thin; their shadow adds cost on phones for little gain.
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if sapling else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(leaves)
	if data.has("props"):
		var props := MeshInstance3D.new();props.name = "PropRoots";props.mesh = data["props"];props.material_override = _bark_material(species);root.add_child(props)
		props.set_meta("cords",data["prop_cords"])
	if data.has("strands"):
		var cords := MeshInstance3D.new();cords.name = "Strands";cords.mesh = data["strands"];cords.material_override = _leaf_material("Strand");cords.set_meta("cords",data["strand_cords"])
		cords.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(cords)
	if not sapling:
		var canopy := Node3D.new()
		canopy.name = "Canopy"
		canopy.position = data["fruit_center"]
		root.add_child(canopy)
	return root


# ------------------------------------------------------------------ materials
static func _bark_material(species: String) -> ShaderMaterial:
	var key := "bark:" + species
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/tree_bark.gdshader")
	m.set_shader_parameter("bark_tone",preload("res://textures/foliage/bark_tone.png"))
	m.set_shader_parameter("bark_normal",preload("res://textures/foliage/bark_normal.png"))
	match species:
		"Mango":
			m.set_shader_parameter("bark_color", Color(0.36, 0.29, 0.22))
			m.set_shader_parameter("bark_dark", Color(0.16, 0.12, 0.09))
			m.set_shader_parameter("furrows", 16.0)
		"Apple":
			m.set_shader_parameter("bark_color", Color(0.45, 0.41, 0.36))
			m.set_shader_parameter("bark_dark", Color(0.20, 0.175, 0.15))
			m.set_shader_parameter("furrows", 14.0)
			m.set_shader_parameter("lichen_amount", 0.75)
		"Jackfruit":
			m.set_shader_parameter("bark_color", Color(0.43, 0.35, 0.28))
			m.set_shader_parameter("bark_dark", Color(0.21, 0.15, 0.11))
			m.set_shader_parameter("furrows", 7.0)
		"Neem":
			m.set_shader_parameter("bark_color", Color(0.42, 0.37, 0.31))
			m.set_shader_parameter("bark_dark", Color(0.13, 0.10, 0.08))
			m.set_shader_parameter("furrows", 22.0)
		"Lantern":
			m.set_shader_parameter("bark_color", Color(0.50, 0.50, 0.47))
			m.set_shader_parameter("bark_dark", Color(0.19, 0.20, 0.20))
			m.set_shader_parameter("furrows", 7.0)
			m.set_shader_parameter("glow_color", Color(0.20, 0.95, 0.62))
		"Root":
			m.set_shader_parameter("bark_color", Color(0.40, 0.33, 0.24))
			m.set_shader_parameter("tree_height", 60.0)
		"Banyan":
			m.set_shader_parameter("bark_color", Color(0.44, 0.39, 0.32))
			m.set_shader_parameter("bark_dark", Color(0.21, 0.18, 0.14))
			m.set_shader_parameter("furrows", 9.0)
		"Kapok":
			m.set_shader_parameter("bark_color", Color(0.40, 0.385, 0.33))
			m.set_shader_parameter("bark_dark", Color(0.20, 0.19, 0.16))
			m.set_shader_parameter("furrows", 7.0)
		"Bamboo":
			m.set_shader_parameter("bark_color", Color(0.46, 0.58, 0.22))
			m.set_shader_parameter("ring_spacing", 0.42)
			m.set_shader_parameter("gloss", 0.6)
	m.set_shader_parameter("tree_height",{"Kapok":7.0,"Mango":4.5,"Bamboo":3.4,"Banyan":8.0,"Apple":3.8,"Jackfruit":6.0,"Neem":6.8,"Lantern":7.1,"Strand":7.1}.get(species,60.0 if species=="Root" else 6.0))
	_materials[key] = m
	return m


static func _leaf_material(species: String) -> ShaderMaterial:
	var key := "leaf:" + species
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/broadleaf.gdshader")
	match species:
		"Mango":
			m.set_shader_parameter("leaf_color", Color(0.10, 0.27, 0.075))
			m.set_shader_parameter("leaf_young_color", Color(0.33, 0.47, 0.15))
			m.set_shader_parameter("flush_color", Color(0.40, 0.21, 0.13))
			m.set_shader_parameter("leaf_width", 0.085)
			m.set_shader_parameter("leaf_length", 0.50)
			m.set_shader_parameter("leaves_per_card", 7)
			m.set_shader_parameter("gloss", 0.6)
			m.set_shader_parameter("wind_strength", 0.05)
		"Kapok":
			m.set_shader_parameter("leaf_color", Color(0.17, 0.36, 0.11))
			m.set_shader_parameter("leaf_young_color", Color(0.42, 0.56, 0.20))
			m.set_shader_parameter("leaf_width", 0.07)
			m.set_shader_parameter("leaf_length", 0.40)
			m.set_shader_parameter("leaves_per_card", 8)
			m.set_shader_parameter("gloss", 0.3)
			m.set_shader_parameter("wind_strength", 0.08)
		"Bamboo":
			m.set_shader_parameter("leaf_color", Color(0.20, 0.40, 0.12))
			m.set_shader_parameter("leaf_young_color", Color(0.50, 0.62, 0.22))
			m.set_shader_parameter("leaf_width", 0.035)
			m.set_shader_parameter("leaf_length", 0.62)
			m.set_shader_parameter("leaves_per_card", 6)
			m.set_shader_parameter("gloss", 0.35)
			m.set_shader_parameter("wind_strength", 0.12)
		"Banyan":
			m.set_shader_parameter("leaf_color", Color(0.08, 0.24, 0.05))
			m.set_shader_parameter("leaf_young_color", Color(0.26, 0.42, 0.12))
			m.set_shader_parameter("leaf_width", 0.13)
			m.set_shader_parameter("leaf_length", 0.40)
			m.set_shader_parameter("leaves_per_card", 7)
			m.set_shader_parameter("gloss", 0.65)
			m.set_shader_parameter("wind_strength", 0.05)
		"Apple":
			m.set_shader_parameter("leaf_color", Color(0.15, 0.31, 0.10))
			m.set_shader_parameter("leaf_young_color", Color(0.42, 0.54, 0.22))
			m.set_shader_parameter("flush_color", Color(0.52, 0.62, 0.28))
			m.set_shader_parameter("gloss", 0.3)
			m.set_shader_parameter("wind_strength", 0.05)
		"Jackfruit":
			m.set_shader_parameter("leaf_color", Color(0.07, 0.21, 0.05))
			m.set_shader_parameter("leaf_young_color", Color(0.27, 0.43, 0.12))
			m.set_shader_parameter("flush_color", Color(0.62, 0.58, 0.16))
			m.set_shader_parameter("gloss", 0.8)
			m.set_shader_parameter("wind_strength", 0.045)
		"Neem":
			m.set_shader_parameter("leaf_color", Color(0.14, 0.31, 0.09))
			m.set_shader_parameter("leaf_young_color", Color(0.40, 0.54, 0.18))
			m.set_shader_parameter("flush_color", Color(0.55, 0.38, 0.20))
			m.set_shader_parameter("gloss", 0.4)
			m.set_shader_parameter("wind_strength", 0.10)
		"Lantern":
			m.set_shader_parameter("leaf_color", Color(0.09, 0.27, 0.20))
			m.set_shader_parameter("leaf_young_color", Color(0.30, 0.52, 0.40))
			m.set_shader_parameter("glow_color", Color(0.10, 0.80, 0.58))
			m.set_shader_parameter("glow_strength", 0.45)
			m.set_shader_parameter("wind_strength", 0.06)
		"Strand":
			m.set_shader_parameter("leaf_color", Color(0.16, 0.38, 0.30))
			m.set_shader_parameter("leaf_young_color", Color(0.42, 0.66, 0.52))
			m.set_shader_parameter("glow_color", Color(0.36, 0.92, 1.0))
			m.set_shader_parameter("glow_strength", 1.5)
			m.set_shader_parameter("wind_strength", 0.20)
		"Broad":
			m.set_shader_parameter("leaf_color", Color(0.12, 0.28, 0.09))
			m.set_shader_parameter("leaf_young_color", Color(0.34, 0.48, 0.18))
			m.set_shader_parameter("leaf_width", 0.15)
			m.set_shader_parameter("leaf_length", 0.42)
			m.set_shader_parameter("leaves_per_card", 5)
		"Arali":
			m.set_shader_parameter("leaf_color", Color(0.09, 0.22, 0.09))
			m.set_shader_parameter("leaf_young_color", Color(0.28, 0.42, 0.20))
			m.set_shader_parameter("leaf_width", 0.045)
			m.set_shader_parameter("leaf_length", 0.55)
			m.set_shader_parameter("leaves_per_card", 8)
	var art: String = {"Mango":"mango","Apple":"apple","Jackfruit":"jack","Neem":"neem","Lantern":"apple","Strand":"strand","Arali":"long","Banyan":"broad","Broad":"broad","Kapok":"palm","Bamboo":"bamboo"}.get(species,"")
	if art!="":
		m.set_shader_parameter("has_spray",true)
		m.set_shader_parameter("spray",load("res://textures/foliage/spray_%s.png"%art))
	m.set_shader_parameter("tree_height",{"Kapok":7.0,"Mango":4.5,"Bamboo":3.4,"Banyan":8.0,"Apple":3.8,"Jackfruit":6.0,"Neem":6.8,"Lantern":7.1,"Strand":7.1}.get(species,60.0 if species=="Root" else 6.0))
	_materials[key] = m
	return m


# --------------------------------------------------------------- generation
static func _generate(species: String, variant: int, sapling: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(species) + variant * 7919 + (101 if sapling else 0)
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fruit_center := Vector3.ZERO
	if GROWN.has(species) and not sapling:
		var strands := SurfaceTool.new();strands.begin(Mesh.PRIMITIVE_TRIANGLES);_cords = []
		var fruit := _grow(bark, leaves, strands, rng, GROWN[species])
		bark.generate_normals();bark.generate_tangents()
		var made := {"bark": bark.commit(), "leaves": _leaf_mesh(leaves), "fruit_center": Vector3(GROWN[species].crown)+Vector3.DOWN*.25, "fruit":fruit}
		if GROWN[species].has("strands"): made["strands"] = strands.commit();made["strand_cords"] = _cords
		return made
	match species:
		"Mango":
			fruit_center = _mango(bark, leaves, rng, sapling)
		"Kapok":
			fruit_center = _kapok(bark, leaves, rng, sapling)
		"Banyan":
			_cords = [];_props = SurfaceTool.new();_props.begin(Mesh.PRIMITIVE_TRIANGLES)
			fruit_center = _banyan(bark, leaves, rng)
			bark.generate_normals();bark.generate_tangents();_props.generate_normals();_props.generate_tangents()
			return {"bark": bark.commit(), "leaves": _leaf_mesh(leaves), "fruit_center": fruit_center, "props": _props.commit(), "prop_cords": _cords}
		_:
			fruit_center = _bamboo(bark, leaves, rng, sapling)
	bark.generate_normals();bark.generate_tangents()
	return {"bark": bark.commit(), "leaves": _leaf_mesh(leaves), "fruit_center": fruit_center}


## Where fruit hangs on a grown tree, as transforms in the tree's own space.
static func fruit_spots(species: String, variant: int) -> Array:
	return _mesh_cache.get("%s:%d:false" % [species, variant % VARIANTS],{}).get("fruit",[])


## Trunk with a flared foot, limbs that curve up into the crown, a branch to
## every tuft of leaves. Nothing floats: each tuft sits on the end of real wood.
static func _grow(bark: SurfaceTool, leaves: SurfaceTool, strands: SurfaceTool, rng: RandomNumberGenerator, g: Dictionary) -> Array:
	var fork: float = g.fork;var r: float = g.r;var twist: float = g.twist
	var crown: Vector3 = g.crown;var size: Vector3 = g.size
	var knee := Vector3(rng.randf_range(-1,1),0,rng.randf_range(-1,1)).normalized()*twist*.55
	var trunk := [Vector3(0,-.18,0),Vector3(0,.12,0),knee*.5+Vector3.UP*fork*.35,knee+Vector3.UP*fork*.7,knee*.4+Vector3.UP*fork]
	# The trunk runs on into the fork and closes there, so no cut end shows.
	_limb(bark,trunk+[trunk[4]+Vector3.UP*r*.7,trunk[4]+Vector3.UP*r*1.25],[r*1.55,r*1.18,r*.94,r*.88,r*.92,r*.62,r*.05],12,Color.WHITE)
	for foot in 5:
		var a := TAU*foot/5.0+rng.randf_range(-.4,.4);var out := Vector3(cos(a),0,sin(a))
		_limb(bark,[knee*.4+out*r*.45+Vector3.UP*fork*.42,out*r*.95+Vector3.UP*.20,out*r*rng.randf_range(2.2,3.2)+Vector3.DOWN*.12],[r*.32,r*.40,r*.13],7,Color(.96,.96,.95))
	var top: Vector3 = trunk[4]
	# Points spread evenly over the crown, each a tuft that needs a branch.
	var tufts: Array[Vector3] = []
	for index in int(g.tufts):
		var y := lerpf(float(g.low),1.0,(index+.5)/float(g.tufts));var a := index*2.399963+rng.randf_range(-.25,.25)
		var ring := sqrt(maxf(0,1.0-y*y))
		tufts.append(crown+Vector3(cos(a)*ring,y,sin(a)*ring)*size*rng.randf_range(.74,1.0))
	var limbs := []
	for index in int(g.limbs):
		var a := TAU*index/float(g.limbs)+rng.randf_range(-.3,.3);var out := Vector3(cos(a),0,sin(a))
		var reach := rng.randf_range(.50,.70);var rise := rng.randf_range(-.10,.55)
		if index==0: reach = .12;rise = .75                                  # the leader carries the trunk on
		var end := crown+Vector3(out.x*size.x*reach,size.y*rise,out.z*size.z*reach)
		var bend := Vector3(rng.randf_range(-1,1),rng.randf_range(-.4,.6),rng.randf_range(-1,1))*twist
		var points := [top+Vector3.DOWN*rng.randf_range(.05,.25)*fork*.4,top.lerp(end,.34)+out*size.x*.09+bend*.6,top.lerp(end,.68)+Vector3.UP*.10-bend*.5,end]
		_limb(bark,points,[r*.62,r*.42,r*.26,r*.13],8,Color(.97,.97,.97))
		limbs.append(points)
	var spots := []
	for index in tufts.size():
		var tuft := tufts[index]
		var from := top;var near := 1e9;var heading := Vector3.UP
		for limb in limbs:
			for step in 7:
				var t := (.30+step*.115)*3.0;var i := mini(2,int(t))
				var at: Vector3 = (limb[i] as Vector3).lerp(limb[i+1],t-i)
				var cost := at.distance_to(tuft)+maxf(0,at.y-tuft.y)*.8
				if cost<near: near = cost;from = at;heading = ((limb[i+1] as Vector3)-limb[i]).normalized()
		var length := from.distance_to(tuft);var out := (tuft-crown)/size;out = out.normalized()
		var middle := from.lerp(tuft,.5)+heading*length*.14+Vector3(rng.randf_range(-1,1),rng.randf_range(-.3,1),rng.randf_range(-1,1))*length*(.05+twist*.18)
		_tube(bark,[from,middle,tuft],[clampf(length*.035,.018,.05),clampf(length*.022,.012,.032),.007],5,Color(.93,.93,.92))
		var bronze := rng.randf()<float(g.flush)
		_tuft(leaves,tuft,out,int(g.cards),float(g.card),float(g.droop),bronze,rng)
		_tuft(leaves,middle.lerp(tuft,.55),out,maxi(2,int(g.cards)/2),float(g.card)*.9,float(g.droop),false,rng,.70)
		if g.has("fruit") and g.fruit!="Jackfruit" and out.y<.72 and spots.size()<int(g.fruits):
			for pair in (1 if g.fruit=="Mango" else 2):
				# Mangoes hang free on long stalks; apples sit close to their spurs.
				var hang := rng.randf_range(.30,.46) if g.fruit=="Mango" else .10
				spots.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.88,1.14)),(middle.lerp(tuft,.45) if index%2==0 else tuft)+Vector3(out.x,0,out.z)*rng.randf_range(.04,.20)+Vector3(rng.randf_range(-.1,.1),-hang,rng.randf_range(-.1,.1))))
	if g.has("fruit") and g.fruit=="Jackfruit":
		for index in int(g.fruits):
			var a := index*2.4+rng.randf()*.6;var out := Vector3(cos(a),0,sin(a));var y := rng.randf_range(.75,fork+.25)
			spots.append(Transform3D(Basis(Vector3.UP,a).rotated(out.cross(Vector3.UP).normalized(),-.18).scaled(Vector3.ONE*rng.randf_range(.75,1.12)),knee*.7+out*(r*.95+.15)+Vector3.UP*y))
	for index in int(g.get("strands",0)):
		# Cords hang from the outer tufts, longer toward the rim.
		var tuft := tufts[index%tufts.size()]+Vector3(rng.randf_range(-.5,.5),-.05,rng.randf_range(-.5,.5))
		var drop := minf(rng.randf_range(1.2,3.2),tuft.y-1.3);var wide := drop*.42
		if drop<.6: continue
		_cords.append([tuft,drop,wide*.16])
		var a := rng.randf()*TAU
		for cross in 2:
			var right := Vector3(cos(a+cross*PI*.5),0,sin(a+cross*PI*.5))*wide*.5
			var quad := [[tuft-right,Vector2(0,0),0.0],[tuft+right,Vector2(1,0),0.0],[tuft+right+Vector3.DOWN*drop,Vector2(1,1),1.0],[tuft-right+Vector3.DOWN*drop,Vector2(0,1),1.0]]
			for corner in [0,1,2,0,2,3]:
				strands.set_color(Color(rng.randf_range(.98,1.0),1,1,quad[corner][2]));strands.set_normal((Vector3(tuft.x,.6,tuft.z)).normalized());strands.set_uv(quad[corner][1]);strands.set_uv2(Vector2.ZERO);strands.add_vertex(quad[corner][0])
	return spots


## A tuft: sprays that point outward from the twig end and droop as the real
## leaves do. UV2.x marks a flush of new leaves.
static func _tuft(st: SurfaceTool, at: Vector3, out: Vector3, cards: int, size: float, droop: float, bronze: bool, rng: RandomNumberGenerator, open: float = 1.0) -> void:
	for index in cards:
		var fresh := 1.0 if bronze and index%5<3 else 0.0
		var way := Vector3(rng.randf_range(-1,1),rng.randf_range(-.5,1),rng.randf_range(-1,1)).normalized()
		var axis := (out*.75+way*.9+Vector3.DOWN*droop*1.1+Vector3.UP*(1.0-droop)*.45).normalized()
		var face := axis.cross(Vector3(rng.randf_range(-1,1),rng.randf_range(-.3,.3),rng.randf_range(-1,1))).normalized()
		var s := size*rng.randf_range(.80,1.18);var base := at-axis*s*.30+way*size*.22
		var shade := rng.randf_range(.80,1.0);var normal := (out*1.3+way*.5+Vector3.UP*.35).normalized()
		# Low on the crown and deep inside it the leaves stand in shade.
		shade *= open*lerpf(.78,1.0,clampf(out.y*.8+.6,0,1))
		var tints := []
		for corner in 6: tints.append(rng.randf_range(.97,1.0))
		var color := Color(shade,shade*tints[0],shade*.95)
		_spray(st,base,face*s*.5,axis*s,normal,color,.35,.95,droop,Vector2(fresh,0),int(tints[1]*9973.0)%2==0)


## One twig of leaves on a bent card: its tip hangs and its middle bulges, so
## no crown ever shows a flat board. Four triangles, six shared points.
static func _spray(st: SurfaceTool, base: Vector3, right: Vector3, up: Vector3, normal: Vector3, color: Color, low: float, high: float, droop: float, mark: Vector2, mirror: bool) -> void:
	var bulge := right.cross(up).normalized()*right.length()*.42
	if bulge.dot(normal)<0: bulge = -bulge
	var hang := Vector3.DOWN*up.length()*(.08+.20*droop)
	var rows := [[base,0.0],[base+up*.52+bulge,.52],[base+up*.98-bulge*.35+hang,1.0]]
	for row in 2:
		for corner: Vector2i in [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),Vector2i(0,0),Vector2i(1,1),Vector2i(0,1)]:
			var line: Array = rows[row+corner.y];var t: float = line[1];var x := float(corner.x)*2.0-1.0
			color.a = lerpf(low,high,t)
			st.set_color(color);st.set_normal((normal+right.normalized()*x*.30+up.normalized()*(t-.5)*.4).normalized())
			st.set_uv(Vector2(1.0-corner.x if mirror else float(corner.x),1.0-t));st.set_uv2(mark)
			st.add_vertex((line[0] as Vector3)+right*x)


## Shared corners are stored once: a bent card costs no more memory than the
## old flat one did.
static func _leaf_mesh(st: SurfaceTool) -> ArrayMesh:
	st.index()
	return st.commit()


static func _mango(bark: SurfaceTool, leaves: SurfaceTool, rng: RandomNumberGenerator, sapling: bool) -> Vector3:
	if sapling:
		_tube(bark, [Vector3.ZERO, Vector3(0.02, 0.5, 0), Vector3(-0.02, 0.9, 0.03)], [0.035, 0.025, 0.012], 6, Color.WHITE)
		_leaf_ball(leaves, Vector3(0, 0.85, 0), Vector3(0.35, 0.25, 0.35), 10, 0.45, rng, Color(1, 1, 1, 0.5))
		return Vector3(0, 0.6, 0)
	# Short heavy trunk that forks into spreading limbs under a dense dome.
	var fork := Vector3(rng.randf_range(-0.1, 0.1), 1.35, rng.randf_range(-0.1, 0.1))
	_tube(bark, [Vector3(0, -0.1, 0), Vector3(0.03, 0.7, 0), fork], [0.30, 0.22, 0.19], 10, Color.WHITE)
	var limbs := 4
	var crown := Vector3(0, 3.1, 0)
	for i in limbs:
		var a := TAU * float(i) / limbs + rng.randf_range(-0.35, 0.35)
		var dir := Vector3(cos(a), 0, sin(a))
		var mid := fork + dir * 0.75 + Vector3.UP * 0.85
		var tip := fork + dir * rng.randf_range(1.45, 1.8) + Vector3.UP * rng.randf_range(1.55, 1.95)
		_tube(bark, [fork, mid, tip], [0.13, 0.08, 0.035], 7, Color(0.95, 0.95, 0.95))
		_leaf_ball(leaves, tip + Vector3.UP * 0.25, Vector3(1.05, 0.75, 1.05), 38, 0.85, rng, Color(1, 1, 1, 0.8))
	_leaf_ball(leaves, crown + Vector3.UP * 0.2, Vector3(1.6, 0.9, 1.6), 52, 0.9, rng, Color(1, 1, 1, 0.6))
	return Vector3(0, 2.55, 0)


static func _kapok(bark: SurfaceTool, leaves: SurfaceTool, rng: RandomNumberGenerator, sapling: bool) -> Vector3:
	if sapling:
		_tube(bark, [Vector3.ZERO, Vector3(0, 0.7, 0), Vector3(0, 1.2, 0)], [0.04, 0.03, 0.012], 6, Color.WHITE)
		for i in 3:
			var a := TAU * i / 3.0
			_tube(bark, [Vector3(0, 0.9, 0), Vector3(cos(a) * 0.35, 1.0, sin(a) * 0.35)], [0.012, 0.006], 4, Color.WHITE)
			_leaf_ball(leaves, Vector3(cos(a) * 0.35, 1.05, sin(a) * 0.35), Vector3(0.2, 0.1, 0.2), 4, 0.4, rng, Color(1, 1, 1, 0.5))
		return Vector3(0, 0.8, 0)
	# Tall straight grey trunk, buttress roots and tiers of level branches.
	var height := 6.4 + rng.randf_range(-0.3, 0.3)
	_tube(bark, [Vector3(0, -0.1, 0), Vector3(0, height * 0.5, 0), Vector3(0, height, 0)], [0.34, 0.24, 0.12], 10, Color.WHITE)
	for i in 5:
		var a := TAU * float(i) / 5.0 + rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(a), 0, sin(a))
		_tube(bark, [Vector3(0, 2.1, 0) + out * 0.16, out * 0.34 + Vector3.UP * 0.95, out * 0.62 + Vector3.UP * 0.28, out * 1.25 + Vector3.DOWN * 0.14], [0.10, 0.15, 0.15, 0.09], 7, Color(0.92, 0.92, 0.9))
	var tiers := [height * 0.62, height * 0.78, height * 0.92]
	for tier in tiers.size():
		var y: float = tiers[tier]
		var reach: float = 2.3 - tier * 0.5
		var arms := 5 - tier
		for i in arms:
			var a := TAU * float(i) / arms + tier * 0.6 + rng.randf_range(-0.25, 0.25)
			var dir := Vector3(cos(a), 0, sin(a))
			var tip := Vector3(0, y, 0) + dir * reach + Vector3.UP * rng.randf_range(0.2, 0.5)
			_tube(bark, [Vector3(0, y, 0), Vector3(0, y + 0.1, 0) + dir * reach * 0.5, tip], [0.08, 0.05, 0.02], 6, Color.WHITE)
			_leaf_ball(leaves, tip + Vector3.UP * 0.15, Vector3(reach * 0.62, 0.42, reach * 0.62), 30, 0.95, rng, Color(1, 1, 1, 0.85))
	return Vector3(0, height * 0.64, 0)


## An old banyan: a trunk of many fused stems, long level limbs held up by roots
## that grew down from them, and a wide dark crown.
## Where hanging roots and cords hold on: [point, length, thickness].
static var _cords: Array = []
static var _props: SurfaceTool
static func _banyan(bark: SurfaceTool, leaves: SurfaceTool, rng: RandomNumberGenerator) -> Vector3:
	for stem in 7:
		var a := TAU * stem / 7.0 + rng.randf_range(-0.25, 0.25)
		var out := Vector3(cos(a), 0, sin(a))
		_tube(bark, [out * rng.randf_range(1.0, 1.5) + Vector3.DOWN * 0.15, out * 0.48 + Vector3.UP * 0.55, out * 0.30 + Vector3.UP * 2.0, out * 0.34 + Vector3.UP * 3.5], [0.10, 0.27, 0.27, 0.20], 8, Color(1, 0.98, 0.95) * rng.randf_range(0.85, 1.05))
	for i in 7:
		var a := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), 0, sin(a))
		var reach := rng.randf_range(3.4, 4.8)
		var start := dir * 0.3 + Vector3.UP * rng.randf_range(2.6, 3.5)
		var mid := dir * reach * 0.5 + Vector3.UP * rng.randf_range(4.2, 4.9)
		var tip := dir * reach + Vector3.UP * rng.randf_range(5.0, 6.0)
		_tube(bark, [start, mid, tip], [0.21, 0.14, 0.05], 8, Color.WHITE)
		var top := mid + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(1.6, 2.4), rng.randf_range(-0.6, 0.6))
		_tube(bark, [mid, top], [0.09, 0.03], 6, Color.WHITE)
		_leaf_ball(leaves, tip, Vector3(1.5, 0.75, 1.5), 48, 1.0, rng, Color(1, 1, 1, 0.8))
		_leaf_ball(leaves, top, Vector3(1.6, 0.8, 1.6), 46, 1.0, rng, Color(1, 1, 1, 0.7))
		# Roots let down from the limb: some reached the soil and became props.
		for root in 3:
			var t := 0.45 + root * 0.22
			var from := start.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(tip, t * 2.0 - 1.0)
			var low := -0.1 if root == 1 else from.y * rng.randf_range(0.35, 0.6)
			var thick := 0.055 if root == 1 else 0.016
			_cords.append([from,from.y-low,thick])
			_tube(_props, [from, Vector3(from.x + rng.randf_range(-0.1, 0.1), (from.y + low) * 0.5, from.z), Vector3(from.x, low, from.z)], [thick * 0.7, thick, thick * 1.2], 5, Color(0.9, 0.88, 0.82))
	_leaf_ball(leaves, Vector3(0, 6.6, 0), Vector3(2.6, 1.1, 2.6), 60, 1.0, rng, Color(1, 1, 1, 0.6))
	return Vector3(0, 5.0, 0)


static func _bamboo(bark: SurfaceTool, leaves: SurfaceTool, rng: RandomNumberGenerator, sapling: bool) -> Vector3:
	var culms := 4 if sapling else 9
	var top := 1.2 if sapling else 5.6
	for i in culms:
		var a := rng.randf_range(0, TAU)
		var r := rng.randf_range(0.03, 0.42 if not sapling else 0.12)
		var base := Vector3(cos(a) * r, -0.05, sin(a) * r)
		var h := top * rng.randf_range(0.72, 1.08)
		var lean := Vector3(cos(a), 0, sin(a)) * h * rng.randf_range(0.06, 0.16)
		var thick := (0.035 if sapling else 0.06) * rng.randf_range(0.8, 1.15)
		var tint := Color(1.0, rng.randf_range(0.92, 1.05), rng.randf_range(0.8, 1.0))
		var pts := [base, base + Vector3.UP * h * 0.5 + lean * 0.3, base + Vector3.UP * h + lean]
		_tube(bark, pts, [thick, thick * 0.9, thick * 0.55], 7, tint)
		var sprays := 3 if sapling else 9
		for s in sprays:
			var t := 0.45 + 0.55 * float(s) / sprays
			var at: Vector3 = pts[0].lerp(pts[2], t)
			_leaf_ball(leaves, at, Vector3(0.45, 0.25, 0.45) * (0.5 if sapling else 1.0), 3, 0.65 if not sapling else 0.4, rng, Color(1, 1, 1, 0.9))
	return Vector3(0, top * 0.7, 0)


# ------------------------------------------------------------------ helpers
## Rounds a branch: extra rings on a smooth curve through the same points.
static func _limb(st: SurfaceTool, pts: Array, radii: Array, sides: int, tint: Color, steps: int = 3) -> void:
	var fine := [];var wide := []
	for i in pts.size()-1:
		var before: Vector3 = pts[maxi(0,i-1)];var after: Vector3 = pts[mini(pts.size()-1,i+2)]
		for step in steps:
			var t := float(step)/steps
			fine.append((pts[i] as Vector3).cubic_interpolate(pts[i+1],before,after,t));wide.append(lerpf(radii[i],radii[i+1],smoothstep(0.0,1.0,t)))
	fine.append(pts[-1]);wide.append(radii[-1])
	_tube(st,fine,wide,sides,tint)


static func _tube(st: SurfaceTool, pts: Array, radii: Array, sides: int, tint: Color) -> void:
	# Bark tube through pts. Rings are joined into quads; UV.y is length in m.
	var rings := []
	var along := 0.0
	var side := Vector3.RIGHT
	for i in pts.size():
		var p: Vector3 = pts[i]
		if i > 0:
			along += p.distance_to(pts[i - 1])
		var dir: Vector3
		if i == 0:
			dir = (Vector3(pts[1]) - p).normalized()
		elif i == pts.size() - 1:
			dir = (p - Vector3(pts[i - 1])).normalized()
		else:
			dir = (Vector3(pts[i + 1]) - Vector3(pts[i - 1])).normalized()
		# Carry the ring's own direction along the tube: picking a new one at
		# each bend would twist the bark into a flat, open strip.
		side = dir.cross(Vector3.FORWARD if absf(dir.y) > 0.9 else Vector3.UP).normalized() if i == 0 else (side - dir * side.dot(dir)).normalized()
		var up := side.cross(dir).normalized()
		var ring := []
		for s in sides + 1:
			var ang := TAU * float(s) / sides
			ring.append([p + (side * cos(ang) + up * sin(ang)) * float(radii[i]), Vector2(float(s) / sides, along)])
		rings.append(ring)
	st.set_color(tint)
	for i in rings.size() - 1:
		for s in sides:
			var a = rings[i][s]
			var b = rings[i][s + 1]
			var c = rings[i + 1][s + 1]
			var d = rings[i + 1][s]
			for v in [a, c, d, a, b, c]:    # bark faces outward
				st.set_uv(v[1])
				st.add_vertex(v[0])


static func _leaf_ball(st: SurfaceTool, center: Vector3, extent: Vector3, cards: int, size: float, rng: RandomNumberGenerator, sway: Color) -> void:
	# Crossed leaf cards spread through an ellipsoid. Normals point out from the
	# ellipsoid's centre so the clump lights like one soft rounded crown.
	for i in cards:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)).normalized()
		var at := center + dir * extent * rng.randf_range(0.35, 1.0)
		var n := ((at - center) / extent).normalized()
		var depth := lerpf(0.62, 1.0, clampf(((at - center) / extent).length() * 0.8 + n.y * 0.25, 0.0, 1.0))
		var s := size * rng.randf_range(0.75, 1.2)
		var yaw := rng.randf_range(0, TAU)
		var tilt := rng.randf_range(-0.5, 0.5)
		var shade := rng.randf_range(0.82, 1.12)
		var col := Color(shade, shade * rng.randf_range(0.96, 1.04), shade * 0.95, sway.a)
		for k in 2:
			var b := Basis(Vector3.UP, yaw + k * PI * 0.5) * Basis(Vector3.RIGHT, tilt)
			var right: Vector3 = b.x * s * 0.5
			var up: Vector3 = (b.y + Vector3(n.x, -0.25, n.z) * 0.8).normalized() * s
			# Card hangs from its twig base slightly below the leaf mass.
			var base := at - up * 0.35
			# Alternate crossed cards lean away from each other and droop.
			col = Color(shade * depth, shade * depth * 0.99, shade * depth * 0.95)
			_spray(st, base, right, up, (n + Vector3.UP * 0.25).normalized(), col, sway.a * 0.4, sway.a, 0.45, Vector2.ZERO, (i + k) % 2 == 0)
