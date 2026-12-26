extends StaticBody3D
## Fruit that grows wild on Temple Isle. Some of it feeds you, some of it hurts:
## Nova's lens names it, and before Nova there are only the signs a careful
## person would look for. Plants give fruit again after a few minutes.
const TREES := preload("res://scripts/tree_species_visual.gd")
const KINDS := {
	"Guava":{"tamil":"கொய்யா","safe":true,"color":Color(.58,.70,.22),"blush":Color(.80,.76,.34),"size":Vector3(.050,.056,.050),"count":9,
		"clue":"Birds have pecked it. It smells sweet.","fact":"Eat it whole, skin and all."},
	"Custard Apple":{"tamil":"சீதாப்பழம்","safe":true,"color":Color(.45,.56,.30),"blush":Color(.66,.70,.46),"size":Vector3(.062,.060,.062),"count":7,"knobs":true,
		"clue":"Soft, knobbly and sweet. Ants love it.","fact":"Spit out the black seeds."},
	"Jamun":{"tamil":"நாவல்பழம்","safe":true,"color":Color(.12,.03,.16),"blush":Color(.32,.07,.24),"size":Vector3(.019,.027,.019),"count":26,
		"clue":"The ground is purple. Birds feast on it.","fact":"It turns your tongue purple."},
	"Etti Fruit":{"tamil":"எட்டிக்காய்","safe":false,"color":Color(.93,.44,.05),"blush":Color(.98,.66,.16),"size":Vector3(.046,.046,.046),"count":10,
		"clue":"Bright and pretty, yet no bird has touched it. Bitter smell.","fact":"Very bitter and very poisonous."},
	"Arali Pod":{"tamil":"அரளிக்காய்","safe":false,"color":Color(.26,.42,.12),"blush":Color(.42,.50,.20),"size":Vector3(.030,.032,.038),"count":10,
		"clue":"White milky sap. No insects on it.","fact":"Every part of this plant is poison."},
	"Oomathai Pod":{"tamil":"ஊமத்தங்காய்","safe":false,"color":Color(.30,.44,.16),"blush":Color(.44,.50,.22),"size":Vector3(.040,.040,.040),"count":7,"thorns":true,
		"clue":"Covered in thorns. The leaves smell foul.","fact":"Poison. It makes people see things."},
}
## Fruit of the forest trees, drawn with the same skin.
const TREE_FRUIT := {
	"Mango":{"color":Color(.42,.55,.16),"blush":Color(.88,.52,.16),"size":Vector3(.050,.070,.044),"stalk":.40},
	"Apple":{"color":Color(.62,.66,.24),"blush":Color(.72,.10,.08),"size":Vector3(.042,.038,.042),"stalk":.05,"dimple":true},
	"Jackfruit":{"color":Color(.42,.47,.16),"blush":Color(.60,.55,.24),"size":Vector3(.135,.215,.135),"stalk":.12,"spines":true},
}
const REGROW := 300.0
var kind := "Guava"
var ripe := true
var _wait := 0.0
var _fruit: MultiMeshInstance3D
static var _meshes := {}
static var _bushes := {}
static var _skin: ShaderMaterial

static func create(what: String) -> StaticBody3D:
	var plant = load("res://scripts/wild_fruits.gd").new()
	plant.kind = what
	return plant

static func fruit_mesh(what: String) -> ArrayMesh:
	if _meshes.has(what): return _meshes[what]
	var data: Dictionary = KINDS[what] if KINDS.has(what) else TREE_FRUIT[what];var size: Vector3 = data.size
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var small := size.x<.03
	var rows := 5 if small else (22 if data.has("spines") else 9);var around := 7 if small else (28 if data.has("spines") else 14)
	var point := func(row: int, col: int) -> Array:
		var v := PI*row/rows;var u := TAU*(col%around)/around
		var out := Vector3(sin(v)*cos(u),cos(v),sin(v)*sin(u))
		var bump := 1.0
		if data.has("knobs"): bump += .13*maxf(0,sin(u*4.0+row*1.57))*sin(v)*absf(sin(v*4.5))
		if data.has("spines"): bump += .055 if (row+col)%2==0 else -.02
		if data.has("dimple"): bump -= .30*pow(absf(out.y),14.0)
		return [out*size*bump,out,(data.color as Color).lerp(data.blush,clampf(.5+(out.x*.7 if TREE_FRUIT.has(what) else out.y*.4)+sin(u*3.0+v*2.0)*.25,0,1))]
	for row in rows:
		for col in around:
			for corner in [[0,0],[0,1],[1,1],[0,0],[1,1],[1,0]]:
				var p: Array = point.call(row+corner[0],col+corner[1])
				st.set_normal(p[1]);st.set_color(p[2]);st.set_uv(Vector2(float(col+corner[1])/around,float(row+corner[0])/rows));st.add_vertex(p[0])
	if data.has("thorns"):
		for thorn in 34:
			var y := 1.0-2.0*(thorn+.5)/34.0;var a := thorn*2.39996
			var out := Vector3(sqrt(1-y*y)*cos(a),y,sqrt(1-y*y)*sin(a))
			var side := out.cross(Vector3.UP if absf(out.y)<.9 else Vector3.RIGHT).normalized();var up := side.cross(out)
			for k in 3:
				var a0 := TAU*k/3;var a1 := TAU*(k+1)/3
				for p in [side*cos(a0)+up*sin(a0),side*cos(a1)+up*sin(a1)]:
					st.set_normal(p);st.set_color(data.blush);st.set_uv(Vector2.ZERO);st.add_vertex(out*size*.96+p*.005)
				st.set_normal(out);st.set_color(Color(.62,.62,.34));st.set_uv(Vector2.ZERO);st.add_vertex(out*size*1.42)
	# A short stalk.
	for k in 4:
		var a := Vector3(cos(TAU*k/4),0,sin(TAU*k/4))*.003;var b := Vector3(cos(TAU*(k+1)/4),0,sin(TAU*(k+1)/4))*.003
		var low := Vector3.UP*size.y*.94;var high := low+Vector3.UP*float(data.get("stalk",.16))
		for p in [a+low,b+high,b+low,a+low,a+high,b+high]:
			st.set_normal(a.normalized());st.set_color(Color(.25,.20,.09));st.set_uv(Vector2.ZERO);st.add_vertex(p)
	_meshes[what] = st.commit();return _meshes[what]

static func skin() -> ShaderMaterial:
	if _skin==null:
		_skin = ShaderMaterial.new();_skin.shader = preload("res://shaders/wild_fruit.gdshader")
	return _skin

## Picked fruit, for the hand, the bag icon and pickups.
static func visual(what: String) -> Node3D:
	var root := Node3D.new();root.name = "WildFruit"
	var bunch := 5 if what=="Jamun" else 1
	for index in bunch:
		var one := MeshInstance3D.new();one.mesh = fruit_mesh(what);one.material_override = skin()
		one.position = Vector3(cos(index*2.4),0,sin(index*2.4))*(.024 if bunch>1 else 0.0)+Vector3.UP*index*.006
		root.add_child(one)
	return root

func _ready() -> void:
	add_to_group("wild_fruit")
	collision_layer = 2;collision_mask = 0
	set_meta("lens",kind)
	var shape := CollisionShape3D.new();var ball := SphereShape3D.new();ball.radius = .85
	shape.shape = ball;shape.position.y = 1.25;add_child(shape)
	add_child(_bush())
	var data: Dictionary = KINDS[kind]
	var rng := RandomNumberGenerator.new();rng.seed = hash(kind)+int(position.x*31.0)
	var batch := MultiMesh.new();batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = fruit_mesh(kind);batch.instance_count = data.count
	for index in int(data.count):
		var a := index*2.4+rng.randf()*.5;var y := rng.randf_range(1.0,1.62)
		var out := sqrt(maxf(.05,1.0-pow((y-1.25)/.72,2.0)))*rng.randf_range(.74,.84)
		_places.append(Transform3D(Basis(Vector3.UP,a).rotated(Vector3.RIGHT,rng.randf_range(-.25,.25)).scaled(Vector3.ONE*rng.randf_range(.85,1.15)),Vector3(cos(a)*out,y,sin(a)*out)));batch.set_instance_transform(index,_places[index])
	_back.resize(int(data.count))
	_fruit = MultiMeshInstance3D.new();_fruit.name = "Fruit";_fruit.multimesh = batch;_fruit.material_override = skin()
	_fruit.visibility_range_end = 45.0;add_child(_fruit)
	set_process(false)

func _bush() -> Node3D:
	if not _bushes.has(kind):
		var rng := RandomNumberGenerator.new();rng.seed = hash(kind)
		var bark := SurfaceTool.new();bark.begin(Mesh.PRIMITIVE_TRIANGLES)
		var leaves := SurfaceTool.new();leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
		for limb in 5:
			var a := TAU*limb/5.0+rng.randf_range(-.3,.3);var out := Vector3(cos(a),0,sin(a))
			TREES._tube(bark,[Vector3(0,-.08,0),out*.18+Vector3.UP*.55,out*rng.randf_range(.45,.62)+Vector3.UP*rng.randf_range(1.2,1.6)],[.055,.036,.012],6,Color.WHITE)
			TREES._leaf_ball(leaves,out*.45+Vector3.UP*1.3,Vector3(.42,.42,.42),15,.46,rng,Color(1,1,1,.7))
		TREES._leaf_ball(leaves,Vector3(0,1.45,0),Vector3(.62,.42,.62),18,.48,rng,Color(1,1,1,.7))
		bark.generate_normals();bark.generate_tangents()
		_bushes[kind] = [bark.commit(),TREES._leaf_mesh(leaves)]
	var root := Node3D.new();root.name = "Bush";root.add_to_group("wild_bush")
	for part in 2:
		var mesh := MeshInstance3D.new();mesh.name = ["Bark","Leaves"][part];mesh.mesh = _bushes[kind][part]
		mesh.material_override = TREES._bark_material("Mango") if part==0 else TREES._leaf_material({"Arali Pod":"Arali","Oomathai Pod":"Broad","Custard Apple":"Broad"}.get(kind,"Mango"))
		mesh.visibility_range_end = 110.0
		root.add_child(mesh)
	return root

## One hand takes one fruit (small berries come as a bunch), and only one the arm
## can reach from where the survivor stands: for the far side he walks round.
const ARM := 1.22                # metres from the shoulder to the fingertips, leaning in
const BUNCH := {"Jamun":4}
var _back := PackedFloat32Array()     # seconds until each hangs again; 0 is ripe
var _busy_until := 0
func _spot(index: int) -> Vector3: return _fruit.to_global((_places[index] as Transform3D).origin)
var _places: Array = []
func hanging() -> int:
	var count := 0
	for wait in _back: count += int(wait<=0.0)
	return count

## The fruit within reach that is nearest to where he looks, or -1.
func in_hand(actor: Node3D) -> int:
	var shoulder := actor.global_position+Vector3.UP*.52;var eye: Camera3D = actor.get("camera");var best := -1;var least := INF
	for index in _back.size():
		if _back[index]>0.0: continue
		var at := _spot(index);var far := at.distance_to(shoulder)
		if far>ARM: continue
		var turn := (at-eye.global_position).normalized().angle_to(-eye.global_basis.z) if eye!=null else 0.0
		if far+turn*1.5<least: least = far+turn*1.5;best = index
	return best

func interaction_caption() -> String:
	if hanging()==0: return "NO RIPE FRUIT YET"
	var actor := get_tree().get_first_node_in_group("player") as Node3D
	return "PICK "+kind.to_upper() if actor==null or in_hand(actor)>=0 else "OUT OF REACH · GO NEARER OR WALK ROUND"

func interact_survival(actor: Node3D) -> void:
	if Time.get_ticks_msec()<_busy_until: return
	if hanging()==0: actor.call("_hud_toast","NO RIPE FRUIT YET");return
	var index := in_hand(actor)
	if index<0: actor.call("_hud_toast","OUT OF REACH · GO NEARER OR WALK ROUND");return
	if not Inventory.try_exchange({},{kind:1}): actor.call("_hud_toast","BAG FULL");return
	_busy_until = Time.get_ticks_msec()+650
	var at := _spot(index);var taken := [index]
	while taken.size()<int(BUNCH.get(kind,1)):
		var next := -1
		for other in _back.size():
			if _back[other]<=0.0 and not other in taken and (next<0 or _spot(other).distance_to(at)<_spot(next).distance_to(at)): next = other
		if next<0: break
		taken.append(next)
	for one in taken: _back[one] = REGROW+one*7.0
	ripe = hanging()>0;set_process(true)
	remove_from_group("story_glint")
	actor.call("play_action","pick",.7,at,kind)
	# It leaves the twig when the fingers close on it.
	get_tree().create_timer(.32,false).timeout.connect(func() -> void:
		if not is_inside_tree(): return
		for one in taken: _fruit.multimesh.set_instance_transform(one,Transform3D(Basis.from_scale(Vector3.ONE*.0001),(_places[one] as Transform3D).origin))
		Inventory.notify_pickup(kind,1);actor.call("play_world_sfx",preload("res://audio/pickup_rustle.ogg"),-17.0,at))
	actor.call("_queue_save")

func _process(delta: float) -> void:
	var left := false
	for index in _back.size():
		if _back[index]<=0.0: continue
		_back[index] -= delta
		if _back[index]<=0.0: _back[index] = 0.0;_fruit.multimesh.set_instance_transform(index,_places[index])
		else: left = true
	ripe = hanging()>0
	if not left: set_process(false)
