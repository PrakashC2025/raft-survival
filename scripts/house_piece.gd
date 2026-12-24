extends StaticBody3D
## Modern house and bunker parts. Size and grid match the timber parts, so both
## kinds can be mixed in one house. Looks are made here, colliders live in the
## scenes. Each part is one mesh with one shared material, plus glass.
@export var part := "ModernWall"
const KIT := preload("res://scripts/machine_kit.gd")
const WHITE := Color(.36,.35,.325)   # sunlit plaster; brighter than this burns out at noon
const CONCRETE := Color(.27,.27,.26)
const DARK := Color(.075,.08,.085)
const TILE := Color(.28,.265,.24)
const WOOD := Color(.46,.28,.15)
const PLASTER_FINISH := .1
const CONCRETE_FINISH := .3
const WOOD_FINISH := .5
const TILE_FINISH := .7
const METAL_FINISH := .9
static var _surface: ShaderMaterial
static var _glass: StandardMaterial3D
static var _shine: StandardMaterial3D
static var _made := {}

static func surface() -> ShaderMaterial:
	if _surface == null:
		_surface = ShaderMaterial.new()
		_surface.shader = preload("res://shaders/house_surface.gdshader")
		_surface.set_shader_parameter("stone_texture",preload("res://textures/island/rock_diff.jpg"))
		_surface.set_shader_parameter("wood_texture",preload("res://textures/construction/timber_photographic_atlas.png"))
	return _surface

static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.albedo_color = Color(.55,.74,.78,.20)
		_glass.metallic = .3
		_glass.metallic_specular = .9
		_glass.roughness = .05
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glass

static func shine() -> StandardMaterial3D:
	if _shine == null:
		_shine = StandardMaterial3D.new()
		_shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shine.albedo_color = Color(1.0,.93,.80)
	return _shine

## [size, centre, colour, finish] boxes merged into one cached mesh.
static func merged(key: String,boxes: Array) -> ArrayMesh:
	if _made.has(key): return _made[key]
	var kit := KIT.new()
	for box in boxes:
		kit.box(box[0],box[1],box[2],box[3],box[4] if box.size() > 4 else Vector3.ZERO,.008)
	var mesh := kit.finish("house:"+key)
	for index in mesh.get_surface_count(): mesh.surface_set_material(index,surface())
	_made[key] = mesh
	return mesh

static func pane(size: Vector3) -> BoxMesh:
	var key := "pane"+str(size)
	if not _made.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = glass()
		_made[key] = mesh
	return _made[key]

static func strip(size: Vector3) -> BoxMesh:
	var key := "strip"+str(size)
	if not _made.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = shine()
		_made[key] = mesh
	return _made[key]

func _ready() -> void:
	add_to_group("build_surface")
	match part:
		"ModernFloor": show_mesh(self,merged(part,[
			[Vector3(2.0,.06,2.0),Vector3(0,.12,0),TILE,TILE_FINISH],
			[Vector3(1.98,.24,1.98),Vector3(0,-.03,0),CONCRETE,CONCRETE_FINISH]]),Vector3.ZERO,true)
		"ModernWall": show_mesh(self,merged(part,[
			[Vector3(2.0,2.38,.18),Vector3(0,.06,0),WHITE,PLASTER_FINISH],
			[Vector3(2.0,.12,.20),Vector3(0,-1.19,0),DARK,METAL_FINISH],
			[Vector3(.62,2.30,.03),Vector3(-.66,.08,.102),WOOD,WOOD_FINISH]]),Vector3.ZERO,true)
		"GlassWall":
			show_mesh(self,merged(part,[
				[Vector3(2.0,.10,.12),Vector3(0,-1.20,0),DARK,METAL_FINISH],
				[Vector3(2.0,.10,.12),Vector3(0,1.20,0),DARK,METAL_FINISH],
				[Vector3(.07,2.30,.12),Vector3(-.965,0,0),DARK,METAL_FINISH],
				[Vector3(.07,2.30,.12),Vector3(.965,0,0),DARK,METAL_FINISH],
				[Vector3(.05,2.30,.10),Vector3(0,0,0),DARK,METAL_FINISH]]),Vector3.ZERO,true)
			show_mesh(self,pane(Vector3(1.90,2.30,.022)),Vector3.ZERO,false)
		"ModernStairs": _stairs()

static func show_mesh(parent: Node3D,mesh: Mesh,at: Vector3,shadow: bool) -> MeshInstance3D:
	return KIT.node(parent,mesh,at,"HousePart%d"%parent.get_child_count(),shadow)

func _stairs() -> void:
	var boxes := []
	for step in 13:
		var k := float(step)/12.0
		boxes.append([Vector3(1.36,.07,.26),Vector3(0,lerpf(.04,2.50,k),lerpf(.12,2.48,k)),WOOD,WOOD_FINISH])
	for side in [-.60,.60]:
		boxes.append([Vector3(.07,.20,3.52),Vector3(side,1.20,1.22),DARK,METAL_FINISH,Vector3(-atan2(2.55,2.4),0,0)])
	show_mesh(self,merged(part,boxes),Vector3.ZERO,true)
	# The flight is solid underfoot; the open treads show no floating gap.

## Four legs for a timber floor, a closed concrete plinth for a modern one.
static func footing(corners: Array[Vector3],low: float,modern: bool) -> Node3D:
	var root := StaticBody3D.new()
	var visual := MeshInstance3D.new()
	var kit := KIT.new()
	if modern:
		var height := low-.15
		kit.box(Vector3(1.94,height,1.94),Vector3(0,-.15-height*.5,0),CONCRETE*.82,CONCRETE_FINISH,Vector3.ZERO,.004)
	else:
		for corner in corners:
			kit.rod(corner,Vector3(corner.x,-.12,corner.z),.095,Color(.34,.21,.11),WOOD_FINISH,.085,9)
	var mesh := kit.finish("footing")
	KIT._meshes.erase("footing")
	mesh.surface_set_material(0,surface())
	visual.mesh = mesh
	root.add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9,maxf(low-.2,.05),1.9)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = -.15-shape.size.y*.5
	root.add_child(col)
	return root

## Same length of flight as the timber stairs; ceilings read this to open up.
var run := 2.4
