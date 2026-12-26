extends Node3D
## The forest of Temple Isle: banyans with hanging roots, kapoks, mangoes, palms
## and bamboo, all of which can be cut or shot; vines in the crowns; bushes with
## good and bad fruit; ferns and long grass. Everything small is drawn in blocks
## that disappear with distance, so only what the player can see costs anything.
const VINES := preload("res://scripts/hanging_vines.gd")
const CROWN := preload("res://scripts/fruit_crown.gd")
const TREES := preload("res://scripts/tree_species_visual.gd")
const RESOURCE := preload("res://scripts/biome_resource.gd")
const FRUIT := preload("res://scripts/wild_fruits.gd")
const GROVE := preload("res://scripts/lantern_grove.gd")
const GROVE_AT := Vector2(31,-22)   # the corner of living light
const HEIGHTS := {"Banyan":7.4,"Kapok":7.0,"Mango":4.2,"Bamboo":5.6,"Apple":3.7,"Jackfruit":5.9,"Neem":6.7,"Lantern":7.1}
## How big the forest trees stand next to a garden one.
const SCALE := {"Mango":1.55,"Apple":1.10,"Jackfruit":1.25,"Neem":1.30,"Lantern":1.10}
const CLEAR := 22.5                 # the temple court and its wall
var island: Node3D
static var _tuft: ArrayMesh
static var _fern: ArrayMesh
var _soft: Array = []
var _walker: Node3D

func _path(point: Vector2) -> bool: return absf(point.x-sin(point.y*.12)*2.2)<2.1 and point.y>15.0

func build() -> void:
	name = "Jungle";island = get_parent() as Node3D
	var rng := RandomNumberGenerator.new();rng.seed = 771177
	var spots: Array[Vector2] = [];var hangs := []
	for attempt in 1600:
		if spots.size()>=84: break
		var a := rng.randf()*TAU;var r := sqrt(rng.randf())*48.0
		var point := Vector2(cos(a),sin(a))*r
		if maxf(absf(point.x),absf(point.y))<CLEAR or _path(point): continue
		var ground := float(island.call("surface_height",point))
		if ground<1.35: continue
		var close := false
		for other in spots:
			if other.distance_squared_to(point)<12.5: close = true;break
		if close: continue
		if point.distance_to(GROVE_AT)<GROVE.RADIUS:                      # wide apart in the grove
			for other in spots:
				if other.distance_squared_to(point)<30.0: close = true;break
			if close: continue
		var index := spots.size();spots.append(point)
		var kind: String = ["Banyan","Mango","Neem","Bamboo","Kapok","Jackfruit","Apple","Mango","Neem","Kapok"][index%10]
		if point.distance_to(GROVE_AT)<GROVE.RADIUS: kind = "Lantern"
		if kind=="Banyan":
			for other in spots.slice(0,index):
				if other.distance_squared_to(point)<42.0: kind = "Kapok";break
		var tree := RESOURCE.new();tree.name = "JungleTree%d"%index;tree.resource_id = "TempleIsle:tree%d"%index
		tree.required_tool = "Axe";tree.rewards = {"Wood":8 if kind=="Banyan" else 6};tree.tree_height = HEIGHTS[kind]*SCALE.get(kind,1.0)
		if TREES.GROWN.get(kind,{}).has("fruit"): tree.fruit = TREES.GROWN[kind].fruit
		tree.set_meta("lens",kind);tree.position = Vector3(point.x,ground,point.y)
		var visual := Node3D.new();visual.name = "ResourceVisual";visual.rotation.y = rng.randf()*TAU
		var look := TREES.build(kind,index,false);look.scale = Vector3.ONE*rng.randf_range(.88,1.18)*float(SCALE.get(kind,1.0));_hang_fruit(look,kind,index);visual.add_child(look)
		tree.climb = TREES.climb_shape(kind,look.scale.y)
		for mesh in look.find_children("*","MeshInstance3D",true,false): mesh.visibility_range_end = 330.0
		tree.add_child(visual);tree.visual = visual
		var shape := CollisionShape3D.new();var trunk := CylinderShape3D.new();trunk.radius = {"Banyan":.62,"Bamboo":.42,"Mango":.42,"Lantern":.50,"Apple":.24}.get(kind,.32);trunk.height = 4.0;shape.shape = trunk;shape.position.y = 1.9
		tree.add_child(shape);add_child(tree)
		if kind in ["Banyan","Kapok"]:
			for vine in (9 if kind=="Banyan" else 4):
				var va := rng.randf()*TAU;var out := rng.randf_range(1.3,4.0 if kind=="Banyan" else 2.0)
				hangs.append([tree.position+Vector3(cos(va)*out,HEIGHTS[kind]*(.66 if kind=="Banyan" else .62),sin(va)*out),rng.randf_range(1.4,3.6)])
		if index%3==2:
			await get_tree().process_frame
			if not is_inside_tree(): return
	preload("res://scripts/hanging_vines.gd").hang(self,hangs,"ForestVines",130.0)
	await get_tree().physics_frame
	if not is_inside_tree(): return
	for tree in get_children(): if tree is RESOURCE and tree.health==0: VINES.let_go(get_tree(),tree.global_position,tree.VINE_REACH,tree.tree_height,true)
	var kinds := FRUIT.KINDS.keys();var made := 0
	for attempt in 300:
		if made>=18: break
		var a := rng.randf()*TAU;var point := Vector2(cos(a),sin(a))*rng.randf_range(24.0,42.0)
		var ground := float(island.call("surface_height",point))
		if maxf(absf(point.x),absf(point.y))<CLEAR or _path(point) or ground<1.5: continue
		var close := false
		for other in spots:
			if other.distance_squared_to(point)<4.5: close = true;break
		if close: continue
		spots.append(point)
		var bush := FRUIT.create(kinds[made%kinds.size()]);bush.name = "WildFruit%d"%made;bush.position = Vector3(point.x,ground,point.y);add_child(bush);made += 1
		await get_tree().process_frame
		if not is_inside_tree(): return
	var grove := GROVE.new();grove.position = Vector3(GROVE_AT.x,float(island.call("surface_height",GROVE_AT)),GROVE_AT.y);add_child(grove);grove.build(island,rng)
	await _carpet(rng)

func _hang_fruit(look: Node3D, kind: String, variant: int) -> void:
	var places: Array = TREES.fruit_spots(kind,variant)
	if not places.is_empty(): look.add_child(CROWN.create(TREES.GROWN[kind].fruit,places,variant*7919+11))

func _carpet(rng: RandomNumberGenerator) -> void:
	# Grass and ferns in 11 m blocks; each block switches itself off far away.
	var grass := ShaderMaterial.new();grass.shader = preload("res://shaders/undergrowth.gdshader")
	var fern := grass.duplicate() as ShaderMaterial
	fern.set_shader_parameter("frond",true);fern.set_shader_parameter("spray",preload("res://textures/foliage/frond.png"));fern.set_shader_parameter("bend",.06)
	fern.set_shader_parameter("low_color",Color(.15,.32,.10));fern.set_shader_parameter("tip_color",Color(.38,.55,.19))
	var glow_grass := grass.duplicate() as ShaderMaterial;var glow_fern := fern.duplicate() as ShaderMaterial
	for material in [glow_grass,glow_fern]: material.set_shader_parameter("glow",1.0)
	_soft = [grass,fern,glow_grass,glow_fern]
	for bx in range(-4,5):
		for bz in range(-4,5):
			var middle := Vector2(bx,bz)*11.0
			if middle.length()>52.0: continue
			var rows := [[],[]]
			for blade in 230:
				var point := middle+Vector2(rng.randf_range(-5.5,5.5),rng.randf_range(-5.5,5.5))
				var ground := float(island.call("surface_height",point))
				if ground<1.55 or _path(point) or maxf(absf(point.x),absf(point.y))<CLEAR-2.5: continue
				var what := 1 if blade%5==0 else 0
				if sin(point.x*.31+1.0)*cos(point.y*.27)<-.45 and what==0: continue     # bare patches
				rows[what].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.65,1.45)),Vector3(point.x,ground-.02,point.y)-Vector3(middle.x,0,middle.y)))
			for what in 2:
				if rows[what].is_empty(): continue
				var batch := MultiMesh.new();batch.transform_format = MultiMesh.TRANSFORM_3D;batch.use_custom_data = true
				batch.mesh = fern_mesh() if what==1 else tuft_mesh();batch.instance_count = rows[what].size()
				for index in rows[what].size():
					batch.set_instance_transform(index,rows[what][index]);batch.set_instance_custom_data(index,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
				var node := MultiMeshInstance3D.new();node.name = "Ferns" if what==1 else "Grass";node.position = Vector3(middle.x,0,middle.y);node.multimesh = batch;node.material_override = (fern if what==1 else grass) if middle.distance_to(GROVE_AT)>GROVE.RADIUS+1.0 else (glow_fern if what==1 else glow_grass)
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.visibility_range_end = 48.0 if what==1 else 40.0;node.visibility_range_end_margin = 6.0;add_child(node)
			await get_tree().process_frame
			if not is_inside_tree(): return

## A tuft of curved blades; COLOR.r is how far up the blade a point is.
static func tuft_mesh() -> ArrayMesh:
	if _tuft==null: _tuft = _blades(16,.52,.0085,.20,55)
	return _tuft
static func fern_mesh() -> ArrayMesh:
	if _fern!=null: return _fern
	# Eleven arching fronds, each a bent strip carrying a drawn frond.
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for frond in 11:
		var a := TAU*frond/11.0+sin(frond*5.0)*.25;var out := Vector3(cos(a),0,sin(a));var side := Vector3(-out.z,0,out.x)
		var reach := .62+.16*sin(frond*3.0);var lift := .50+.20*cos(frond*4.0)
		var mid := func(t: float) -> Vector3: return out*reach*t+Vector3.UP*sin(t*2.25)*lift
		for step in 5:
			var t0 := step/5.0;var t1 := (step+1)/5.0
			for corner in [[t0,-1.0],[t0,1.0],[t1,1.0],[t0,-1.0],[t1,1.0],[t1,-1.0]]:
				var t: float = corner[0];var s: float = corner[1]
				st.set_color(Color(t,t,t));st.set_normal((Vector3.UP+out*(t-.3)).normalized());st.set_uv(Vector2(s*.5+.5,1.0-t))
				st.add_vertex(mid.call(t)+side*s*.27+Vector3.DOWN*absf(s)*.05)
	_fern = st.commit();return _fern
static func _blades(count: int, tall: float, wide: float, lean: float, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new();rng.seed = seed_value
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in count:
		var a := rng.randf()*TAU;var out := Vector3(cos(a),0,sin(a));var side := Vector3(-out.z,0,out.x);var base := out*rng.randf()*.10
		var h := tall*rng.randf_range(.55,1.0);var l := lean*rng.randf_range(.4,1.4)
		for step in 3:
			var t0 := step/3.0;var t1 := (step+1)/3.0
			var p0 := base+out*l*t0*t0+Vector3.UP*h*t0;var p1 := base+out*l*t1*t1+Vector3.UP*h*t1
			var w0 := side*wide*(1.0-t0*t0);var w1 := side*wide*(1.0-t1*t1)
			for p in [[p0-w0,t0],[p0+w0,t0],[p1+w1,t1],[p0-w0,t0],[p1+w1,t1],[p1-w1,t1]]:
				st.set_color(Color(p[1],p[1],p[1]));st.set_normal((Vector3.UP*.8+out*.4).normalized());st.set_uv(Vector2(.5,p[1]));st.add_vertex(p[0])
	return st.commit()

func _process(_delta: float) -> void:
	# Grass bends away from whoever walks through it.
	if not is_instance_valid(_walker): _walker = get_tree().get_first_node_in_group("player") as Node3D
	if _walker==null: return
	for material in _soft: material.set_shader_parameter("feet",_walker.global_position-Vector3.UP*.9)
