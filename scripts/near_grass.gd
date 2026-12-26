extends MultiMeshInstance3D
## A living lawn round the survivor. One batch of small grass clumps stands on a
## grid that follows them: a clump that is left behind is set down again ahead,
## so walking moves one row at a time and nothing is ever rebuilt at once. The
## sparse tall tufts of island_grass.gd still cover the whole island.
const LAWNS := {"HomeTerrain":true,"BiomeTerrain":true}
## Reach in metres and distance between clumps for each quality profile.
const LEVELS := [[8.0,.36],[6.0,.44],[7.5,.38],[9.0,.31],[10.0,.29]]
const LOWEST := 1.40                 # metres above the island's zero: below it is beach
const WORK := 900                    # microseconds a frame
var player: Node3D
var island: Node3D
var reach := 8.0
var step := .36
var side := 0
var boxes: Array = []                # floors laid on the ground: [inverse, half size]
var spots := PackedVector3Array()    # where each clump stands; INF when it is hidden
var _heights := PackedFloat32Array()
var _grid := 0
var _radius := 42.0
var _have := Vector2i.ZERO
var _todo: Array[int] = []           # columns still to be filled after a jump
var _tick := 0.0
var _level := -1
static var _clump: ArrayMesh
static var _cache := {}

func _ready() -> void:
	name = "NearGrass";top_level = true;add_to_group("near_grass")
	player = get_parent() as Node3D
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = ShaderMaterial.new();material_override.shader = preload("res://shaders/near_grass.gdshader")
	# One clump exists from the start, so first_look.gd can show the lawn to the
	# phone while the game loads and not on the first step ashore.
	multimesh = MultiMesh.new();multimesh.transform_format = MultiMesh.TRANSFORM_3D;multimesh.use_custom_data = true
	multimesh.mesh = clump();multimesh.instance_count = 1
	hide()

## Ten curved blades in one tuft, about 18 cm high.
static func clump() -> ArrayMesh:
	if _clump!=null: return _clump
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new();random.seed = 77
	for blade in 10:
		var turn := blade*2.399+random.randf()*.6
		var out := Vector3(cos(turn),0,sin(turn));var across := Vector3(-out.z,0,out.x)
		var foot := out*random.randf_range(.02,.21)
		var tall := random.randf_range(.09,.20);var lean := random.randf_range(.35,1.0);var wide := random.randf_range(.0045,.0080)
		var rows := []
		for row in 3:
			var t: float = [0.0,.52,1.0][row]
			rows.append([foot+out*lean*tall*t*t+Vector3.UP*tall*t*(1.0-.18*t*lean),wide*[1.0,.80,0.0][row],t])
		var facing := (out*.8+Vector3.UP*.6).normalized()
		for part in [[0,-1],[0,1],[1,1],[0,-1],[1,1],[1,-1],[1,-1],[1,1],[2,0]]:
			var row: Array = rows[part[0]]
			st.set_normal((facing+across*float(part[1])*.45).normalized());st.set_color(Color(row[2],row[2],row[2]));st.add_vertex(row[0]+across*row[1]*float(part[1]))
	st.index();_clump = st.commit()
	return _clump

## A floor or deck lies here: no blade may come up through it.
func clear_box(at: Transform3D, half: Vector2) -> void:
	boxes.append([at.affine_inverse(),half]);_refill()

func height(at: Vector2) -> float:
	var place := (at/(_radius*2.0)+Vector2.ONE*.5)*_grid
	var x := int(floorf(place.x));var y := int(floorf(place.y))
	if x<0 or y<0 or x>=_grid or y>=_grid: return -10.0
	var f := place-Vector2(x,y);var row := _grid+1
	var h10 := _heights[y*row+x+1];var h01 := _heights[(y+1)*row+x]
	if f.x+f.y<=1.0:
		var h00 := _heights[y*row+x];return h00+(h10-h00)*f.x+(h01-h00)*f.y
	var h11 := _heights[(y+1)*row+x+1];return h11+(h01-h11)*(1.0-f.x)+(h10-h11)*(1.0-f.y)

func _process(delta: float) -> void:
	_tick -= delta
	if _tick<=0.0: _tick = .5;_look_around()
	if not is_instance_valid(island): return
	var at := player.global_position-island.global_position
	var ground := height(Vector2(at.x,at.z))
	visible = ground>-1.0 and at.y>ground-1.0 and at.y<ground+reach
	if not visible: return
	(material_override as ShaderMaterial).set_shader_parameter("feet",player.global_position+Vector3.DOWN*.9)
	custom_aabb = AABB(player.global_position-global_position-Vector3(reach,3,reach),Vector3(reach*2,6,reach*2))
	_follow(Vector2i(roundi(at.x/step),roundi(at.z/step)))

func _follow(want: Vector2i) -> void:
	var started := Time.get_ticks_usec()
	if maxi(absi(want.x-_have.x),absi(want.y-_have.y))>side/3: _have = want;_refill()
	while Time.get_ticks_usec()-started<WORK:
		if want.x!=_have.x:
			var way := signi(want.x-_have.x);_have.x += way
			_column(_have.x+(side/2-1 if way>0 else -side/2))
		elif want.y!=_have.y:
			var way := signi(want.y-_have.y);_have.y += way
			_row(_have.y+(side/2-1 if way>0 else -side/2))
		elif not _todo.is_empty(): _column(_have.x-side/2+_todo.pop_back())
		else: return

func _refill() -> void:
	_todo.clear()
	# From the middle outwards, so what is near the feet comes first.
	for index in side: _todo.append(index)
	_todo.sort_custom(func(a: int, b: int) -> bool: return absi(a-side/2)>absi(b-side/2))

func _column(x: int) -> void:
	for y in range(_have.y-side/2,_have.y+side/2): _plant(x,y)
func _row(y: int) -> void:
	for x in range(_have.x-side/2,_have.x+side/2): _plant(x,y)

func _plant(x: int, y: int) -> void:
	var slot := posmod(y,side)*side+posmod(x,side)
	var seed_of := hash(Vector2i(x,y))
	var a := float(seed_of&1023)/1023.0;var b := float((seed_of>>10)&1023)/1023.0;var c := float((seed_of>>20)&1023)/1023.0
	var at := Vector2((x+a-.5)*step,(y+b-.5)*step)
	var high := height(at)
	var place := Transform3D(Basis(Vector3.UP,c*TAU),Vector3(at.x,high-.012,at.y))
	spots[slot] = place.origin
	if high<LOWEST or _covered(island.global_position+place.origin): place.basis = Basis.from_scale(Vector3.ONE*.0001);spots[slot] = Vector3.INF
	multimesh.set_instance_transform(slot,place)
	multimesh.set_instance_custom_data(slot,Color(a,fmod(b*7.7+c,1.0),fmod(c*5.3+a,1.0),b))

func _covered(at: Vector3) -> bool:
	var dug := island.get_node_or_null("DugGround") if is_instance_valid(island) else null
	if dug!=null and dug.bare(at): return true
	for box in boxes:
		var spot: Vector3 = box[0]*at
		if absf(spot.x)<box[1].x and absf(spot.z)<box[1].y and absf(spot.y)<4.0: return true
	return false

## Which lawn is the survivor on, and how much of it may this phone draw?
func _look_around() -> void:
	var near: Node3D = null;var skin: MeshInstance3D = null
	for land in get_tree().get_nodes_in_group("island"):
		if not land is Node3D or Vector2(land.global_position.x-player.global_position.x,land.global_position.z-player.global_position.z).length()>70.0: continue
		var ground := _lawn(land)
		if ground!=null: near = land;skin = ground
	var level := GameSettings.profile_index()
	var performance := get_tree().get_first_node_in_group("mobile_performance")
	if performance!=null and performance.get("_foliage_reduced")==true: level = 1
	if near==null: island = null;hide();return
	if near!=island or level!=_level: _settle_on(near,skin,level)
	_borrow(skin)

## Reading a mesh back makes the phone wait for its graphics chip, so every
## lawn is read while the game loads (first_look.gd).
func prepare() -> void:
	for land in get_tree().get_nodes_in_group("island"):
		var skin := _lawn(land)
		if skin!=null: _read(str(land.get_path()),skin)

static func _read(key: String, skin: MeshInstance3D) -> void:
	if _cache.has(key): return
	var points: PackedVector3Array = skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var heights := PackedFloat32Array();heights.resize(points.size())
	for index in points.size(): heights[index] = points[index].y
	_cache[key] = [heights,roundi(sqrt(points.size()))-1,absf(points[0].x)]

func _lawn(land: Node) -> MeshInstance3D:
	var skin: MeshInstance3D = null
	for label in LAWNS:
		var ground := land.get_node_or_null(NodePath(label)) as MeshInstance3D
		if ground==null or ground.mesh==null or not ground.material_override is ShaderMaterial: continue
		var file: String = (ground.material_override as ShaderMaterial).shader.resource_path
		if "home_ground" in file or "jungle_ground" in file: skin = ground
	return skin

func _settle_on(land: Node3D, skin: MeshInstance3D, level: int) -> void:
	island = land;_level = level
	reach = LEVELS[level][0];step = LEVELS[level][1];side = ceili(reach/step)*2
	var key := str(land.get_path())
	_read(key,skin)
	_heights = _cache[key][0];_grid = _cache[key][1];_radius = _cache[key][2]
	global_transform = Transform3D(Basis.IDENTITY,land.global_position)
	var batch := MultiMesh.new();batch.transform_format = MultiMesh.TRANSFORM_3D;batch.use_custom_data = true;batch.mesh = clump();batch.instance_count = side*side
	for index in side*side: batch.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ONE*.0001),Vector3.ZERO))
	multimesh = batch;spots.resize(side*side);spots.fill(Vector3.INF)
	_have = Vector2i(1<<20,0)

## The same tint, trodden paths and mown patches as the ground below.
func _borrow(skin: MeshInstance3D) -> void:
	var mine := material_override as ShaderMaterial;var ground := skin.material_override as ShaderMaterial
	var jungle := "jungle" in ground.shader.resource_path
	mine.set_shader_parameter("island",island.global_position);mine.set_shader_parameter("reach",reach);mine.set_shader_parameter("jungle",jungle)
	if not jungle:
		for key in ["turf_tint","dry_tint","lush","worn"]:
			var value: Variant = ground.get_shader_parameter(key)
			if value!=null: mine.set_shader_parameter(key,value)
	mine.set_shader_parameter("use_clearance_mask",false)
	for field in get_tree().get_nodes_in_group("island_grass_field"):
		if not island.is_ancestor_of(field): continue
		var mown := field.material_override as ShaderMaterial
		if mown==null or mown.get_shader_parameter("use_clearance_mask")!=true: continue
		for key in ["clearance_mask","clearance_bounds","use_clearance_mask"]: mine.set_shader_parameter(key,mown.get_shader_parameter(key))
