extends StaticBody3D
## A hole dug close to the sea. Rain that sank into the sand floats on the salt
## water below, so it slowly fills with water that can be drunk.
const HOLDS := 6
const REFILL := 18.0
var water := 2
var _since := 0.0
var _surface: MeshInstance3D

func _ready() -> void:
	add_to_group("build_surface")
	var sand := ShaderMaterial.new()
	sand.shader = preload("res://shaders/sand_surface.gdshader")
	var rim := MeshInstance3D.new()
	var kit := preload("res://scripts/machine_kit.gd").new()
	kit.lathe(PackedVector2Array([Vector2(0,-.02),Vector2(.40,-.01),Vector2(.47,.05),Vector2(.55,.10),Vector2(.66,.07),Vector2(.80,-.04)]),Vector3.ZERO,Color(.55,.44,.30),.1,Vector3.ZERO,22)
	rim.mesh = kit.finish("beach_well")
	rim.mesh.surface_set_material(0,sand)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rim)
	# Stones keep the edge from sliding in.
	for index in 9:
		var stone := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = .10
		ball.height = .15
		ball.radial_segments = 9
		ball.rings = 5
		stone.mesh = ball
		stone.material_override = preload("res://scripts/object_materials.gd").make(2,Color(.33,.33,.31))
		var angle := TAU*index/9.0+sin(index*2.3)*.12
		stone.position = Vector3(cos(angle)*.50,.09,sin(angle)*.50)
		stone.scale = Vector3(1.0+.3*sin(index*1.7),.8,1.0+.2*cos(index*2.9))
		stone.rotation.y = index
		add_child(stone)
	_surface = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = .455
	disc.bottom_radius = .455
	disc.height = .004
	disc.radial_segments = 22
	disc.rings = 0
	_surface.mesh = disc
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(.10,.22,.22,.86)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.roughness = .06
	wet.metallic_specular = .8
	_surface.material_override = wet
	add_child(_surface)
	_level()

func _level() -> void:
	_surface.visible = water > 0
	_surface.position.y = lerpf(-.004,.045,float(water)/HOLDS)

func _process(delta: float) -> void: advance(delta)

func advance(seconds: float) -> void:
	if water >= HOLDS: return
	_since += seconds
	while _since >= REFILL and water < HOLDS:
		_since -= REFILL
		water += 1
		_level()

func interaction_caption() -> String: return "COLLECT WATER" if water > 0 else "WELL IS FILLING"

func interact_survival(actor: Node) -> void:
	if water <= 0:
		actor.call("_hud_toast","THE WELL IS FILLING · COME BACK SOON")
		return
	if not Inventory.try_exchange({},{"Water":water}):
		actor.call("_hud_toast","BAG FULL")
		return
	actor.call("_hud_toast","FRESH WATER +%d"%water)
	Inventory.notify_pickup("Water",water)
	water = 0
	_since = 0.0
	_level()
	actor.call("play_action","water",.9,global_position)
	actor.call("_queue_save")

func save_survival_state() -> Dictionary: return {"water":water,"since":_since}
func restore_survival_state(data: Dictionary) -> void:
	water = clampi(int(data.get("water",2)),0,HOLDS)
	_since = clampf(float(data.get("since",0.0)),0.0,REFILL)
	if _surface != null: _level()
