extends Node3D
## Two additive destinations. Setup yields under the shared 2 ms frame budget.
## Static indexed terrain/collision, shared rocks/trees, no smoke/fog/particles.
@export_enum("volcano","winter","spring","temple") var biome := "volcano"
@export var pickup_seed := 48117
## Crater floor plus the depth of the pool; the rim stands a metre higher.
const SEEN_FROM := 430.0
const LAVA_LEVEL := 6.0
const GRID := 52
const RADIUS := 44.0
var radius := RADIUS
var grid := GRID
const MESH_DATA := preload("res://scripts/biome_mesh_data.gd")
var _mesh_task := -1
var _mesh_data: RefCounted
const RESOURCE := preload("res://scripts/biome_resource.gd")
const ART := preload("res://scripts/machine_visual.gd")
static var _pine_mesh: ArrayMesh
static var _pine_material: ShaderMaterial
var prepared := false
var _tick := 0.0
var winter_exposure := 0.0
var _status: Label
var _player: Node3D
var _lava_light: OmniLight3D

func _enter_tree() -> void:
	add_to_group("island")
	add_to_group("biome_island")
	set_meta("map_label",{"volcano":"Volcano Isle","winter":"Winter Isle","spring":"Spring Isle","temple":"Temple Isle"}.get(biome,"Island"))
	set_meta("biome",biome)
	if biome=="temple":radius=60.0;grid=72
	set_meta("arrival_radius",radius+8.0)

func _ready() -> void:
	var beacon := Node3D.new();beacon.name="IslandBeacon";beacon.add_to_group("island_beacon");beacon.position=Vector3(0,14,0);add_child(beacon)
	winter_exposure=clampf(float(Inventory.loaded_meta.get("winter_exposure",0)),0,240) if biome=="winter" else 0.0
	call_deferred("_prepare")

func height_at(point: Vector2) -> float:
	return MESH_DATA.height_at(point,biome,radius)

func surface_height(point: Vector2) -> float:
	# Interpolate the same indexed triangles used for collision and rendering.
	var place:Vector2=(point/(radius*2.0)+Vector2.ONE*.5)*grid
	var cell:=Vector2(floorf(place.x),floorf(place.y));var f:=place-cell
	var p:Vector2=(cell/grid-Vector2.ONE*.5)*radius*2.0;var step:=radius*2.0/grid
	var h00:=height_at(p);var h10:=height_at(p+Vector2(step,0));var h01:=height_at(p+Vector2(0,step))
	if f.x+f.y<=1:return h00+(h10-h00)*f.x+(h01-h00)*f.y
	var h11:=height_at(p+Vector2.ONE*step)
	return h11+(h01-h11)*(1.0-f.x)+(h10-h11)*(1.0-f.y)

func _prepare() -> void:
	await get_tree().process_frame
	if not is_inside_tree():return
	_mesh_data=MESH_DATA.new()
	_mesh_task=WorkerThreadPool.add_task(Callable(_mesh_data,"build").bind(biome,grid,radius),false,"Biome terrain data")
	while not WorkerThreadPool.is_task_completed(_mesh_task):
		await get_tree().process_frame
		if not is_inside_tree():return
	WorkerThreadPool.wait_for_task_completion(_mesh_task);_mesh_task=-1
	var arrays: Array=_mesh_data.get("arrays")
	var shore_bytes: PackedByteArray=_mesh_data.get("shore_bytes")
	var mesh := ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.set_meta("heights",_mesh_data.get("tall"));mesh.set_meta("radius",radius);_mesh_data=null
	var material := ShaderMaterial.new();material.shader=preload("res://shaders/biome_terrain.gdshader")
	material.set_shader_parameter("winter",biome=="winter")
	if biome=="volcano":material.set_shader_parameter("sand_albedo",preload("res://textures/island/sand_diff.jpg"))
	if biome=="spring":material=preload("res://scripts/island_setup.gd").home_material(self)
	if biome=="temple":
		material=ShaderMaterial.new();material.shader=preload("res://shaders/jungle_ground.gdshader")
		material.set_shader_parameter("litter_albedo",preload("res://textures/foliage/forest_floor.jpg"))
		material.set_shader_parameter("litter_normal",preload("res://textures/foliage/forest_floor_normal.jpg"))
		material.set_shader_parameter("turf_albedo",preload("res://textures/foliage/turf.jpg"))
		material.set_shader_parameter("turf_normal",preload("res://textures/foliage/turf_normal.jpg"))
		material.set_shader_parameter("sand_albedo",preload("res://textures/island/sand_diff.jpg"))
		material.set_shader_parameter("sand_height",preload("res://textures/island/sand_height.png"));material.set_shader_parameter("sand_normal",preload("res://textures/island/sand_nor_gl.jpg"))
	material.set_shader_parameter("rock_albedo",preload("res://textures/island/rock_diff.jpg"))
	material.set_shader_parameter("rock_normal",preload("res://textures/island/rock_nor_gl.jpg"))
	material.set_shader_parameter("rock_arm",preload("res://textures/island/rock_arm.jpg"))
	var terrain:=ART.part(self,mesh,Vector3.ZERO,material,"BiomeTerrain")
	# Land comes over the horizon as you travel; it is not seen across the sea.
	terrain.visibility_range_end=SEEN_FROM+radius
	await get_tree().process_frame
	if not is_inside_tree():return
	var ground := StaticBody3D.new();ground.name="BiomeGround";ground.add_to_group("island_ground");add_child(ground)
	var collision := CollisionShape3D.new();collision.name="CollisionShape3D";collision.shape=mesh.create_trimesh_shape();ground.add_child(collision)
	# Height mask uses the same surface, without hundreds of terrain raycasts.
	var image := Image.create_from_data(32,32,false,Image.FORMAT_RF,shore_bytes)
	var ocean := get_tree().get_first_node_in_group("ocean")
	if ocean!=null:ocean.call("register_island_shore",self,ImageTexture.create_from_image(image),radius)
	if biome=="volcano":_lava()
	if biome=="temple":
		var temple:=preload("res://scripts/buried_temple.gd").new();add_child(temple);await temple.build()
		if not is_inside_tree():return
		var jungle:=preload("res://scripts/jungle.gd").new();add_child(jungle);await jungle.build()
	else:await _resources()
	if not is_inside_tree():return
	if biome=="spring":
		var setup:=Node3D.new();setup.name="IslandSetup";add_child(setup)
		var wild:=preload("res://scripts/island_wild_plants.gd").new();wild.name="WildPlants";setup.add_child(wild)
		await wild.prepare()
		if not is_inside_tree():return
		var grove:=preload("res://scripts/island_grove.gd").new();grove.name="CoastalGrove";add_child(grove)
	if biome=="winter":_ice_outcrops()
	if biome!="temple":
		var character:=preload("res://scripts/island_character.gd").new();character.name="IslandCharacter";add_child(character)
		await character.build(self,biome)
		if not is_inside_tree():return
	prepared=true
	_player=get_tree().get_first_node_in_group("player") as Node3D
	if _player!=null:
		_status=Label.new();_status.name="BiomeStatus"+str(name);_status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		_status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP);_status.offset_left=-260;_status.offset_right=260;_status.offset_top=118;_status.offset_bottom=150
		_status.add_theme_font_size_override("font_size",18);_status.add_theme_color_override("font_shadow_color",Color.BLACK);_status.add_theme_constant_override("shadow_outline_size",3)
		_status.mouse_filter=Control.MOUSE_FILTER_IGNORE;_player.get_node("CanvasLayer").add_child(_status);_status.hide()

func _lava() -> void:
	var material := ShaderMaterial.new();material.shader=preload("res://shaders/volcanic_lava.gdshader")
	var pool := CylinderMesh.new();pool.top_radius=5.4;pool.bottom_radius=5.4;pool.height=.12;pool.radial_segments=48
	ART.part(self,pool,Vector3(0,LAVA_LEVEL,0),material,"CraterLava")
	_lava_light=OmniLight3D.new();_lava_light.name="LavaGlow";_lava_light.position=Vector3(0,LAVA_LEVEL+1.2,0)
	_lava_light.light_color=Color(1,.19,.025);_lava_light.light_energy=1.2;_lava_light.omni_range=14;_lava_light.shadow_enabled=false;_lava_light.hide();add_child(_lava_light)
	# A narrow channel follows the cone instead of floating above a flat plane.
	var surface := SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in 64:
		var a := lava_path(float(index)/64);var b := lava_path(float(index+1)/64)
		var side := (b-a).normalized().orthogonal()*.42
		for point in [a-side,a+side,b-side,a+side,b+side,b-side]:
			surface.add_vertex(Vector3(point.x,surface_height(point)+.075,point.y))
	surface.generate_normals();ART.part(self,surface.commit(),Vector3.ZERO,material,"LavaChannel")

func lava_path(t: float) -> Vector2:
	var angle := 2.4+sin(t*5.0)*.12
	return Vector2(cos(angle),sin(angle))*lerpf(8.2,31.0,t)

func is_lava(point: Vector3) -> bool:
	if biome!="volcano":return false
	var p := Vector2(point.x,point.z)
	if p.length()<5.4:return point.y<LAVA_LEVEL+2.0
	var t := clampf((p.length()-8.2)/22.8,0,1)
	return p.distance_to(lava_path(t))<.65 and point.y<height_at(p)+2.4

func _resources() -> void:
	var rock := preload("res://scripts/sculpted_rocks.gd").boulder(1 if biome=="winter" else 2)
	var mat:Material=preload("res://scripts/island_mountain.gd").rock_material()
	if biome=="volcano":
		mat=get_node("BiomeTerrain").material_override.duplicate()
		(mat as ShaderMaterial).set_shader_parameter("boulder",true)
	var rng := RandomNumberGenerator.new();rng.seed=81223 if biome=="winter" else 91323
	for index in range(20 if biome=="winter" else 12):
		var tree := biome=="winter" and index>=6
		var angle := float(index)*2.39996;var radius := rng.randf_range(21,31)
		var point := Vector2(cos(angle),sin(angle))*radius
		if biome=="volcano" and point.distance_to(lava_path(clampf((radius-8.2)/22.8,0,1)))<1.5:point=point.rotated(.35)
		var node := RESOURCE.new();node.name=("Spruce" if tree else "Mineral")+str(index);node.resource_id=str(name)+":"+str(index)
		node.required_tool="Axe" if tree else "Pickaxe";node.rewards={"Wood":6} if tree else {"Stone":4,"Metal":2 if biome=="volcano" else 1}
		node.position=Vector3(point.x,surface_height(point),point.y)
		var visual := Node3D.new();visual.name="ResourceVisual";node.add_child(visual);node.visual=visual
		var shape := CollisionShape3D.new()
		if tree:
			var trunk := ART.cylinder(visual,Vector3(0,2.1,0),.13,4.2,preload("res://scripts/survival_tool_visual.gd").material("wood"));trunk.name="SpruceTrunk";node.climb={"radius":.14,"fork":9.0,"top":2.9};trunk.visibility_range_end=240
			var needles:=ART.part(visual,_pine(),Vector3.ZERO,_pine_material,"SnowyNeedles")
			needles.visibility_range_end=160;needles.visibility_range_end_margin=15;needles.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var capsule := CylinderShape3D.new();capsule.radius=.22;capsule.height=4.5;shape.shape=capsule;shape.position.y=2.25
		else:
			var size:=rng.randf_range(.8,1.3)
			# Seated on the lowest ground under the stone, never hanging in the air.
			var lowest:=node.position.y
			for side in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:lowest=minf(lowest,surface_height(point+side*size*.8))
			var sink:=lowest-node.position.y+.32*size-.5
			var stone := ART.part(visual,rock,Vector3(0,.5+sink,0),mat,"OreRock");stone.scale=Vector3(1.0,.85,.95)*size;stone.visibility_range_end=220
			for seam in 4:
				var metal := ART.box(visual,Vector3(sin(seam*2.1)*.42,.76+sink+seam*.035,cos(seam*2.1)*.39),Vector3(.34,.035,.07),preload("res://scripts/survival_tool_visual.gd").material("metal"));metal.rotation.y=seam*2.1;metal.visibility_range_end=220
			var sphere := SphereShape3D.new();sphere.radius=.85;shape.shape=sphere;shape.position.y=.52
		node.add_child(shape);add_child(node)
		await get_tree().process_frame
		if not is_inside_tree():return

static func _pine() -> ArrayMesh:
	if _pine_mesh!=null:return _pine_mesh
	_pine_material=ShaderMaterial.new();_pine_material.shader=preload("res://shaders/winter_needles.gdshader")
	var surface := SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Many narrow drooping branch sprays, irregular tips and layered silhouette.
	for layer in 9:
		var y := 1.1+layer*.48;var reach := 1.55*(1.0-float(layer)/10)
		for branch in 9:
			var angle := branch*TAU/9+layer*.53
			var start := Vector3(0,y+.26,0);var direction := Vector3(cos(angle),0,sin(angle));var side := direction.cross(Vector3.UP)
			var tip := direction*reach+Vector3(0,y-.25,0)
			for spray in 3:
				var mid := start.lerp(tip,float(spray+1)/4);var width := reach*.20*(1.0-float(spray)*.20)
				for vertex in [start,mid+side*width,tip,start,tip,mid-side*width,mid+side*width,mid+Vector3.UP*.24,tip,mid-side*width,tip,mid+Vector3.UP*.24]:surface.add_vertex(vertex)
	surface.generate_normals();_pine_mesh=surface.commit();return _pine_mesh

func _ice_outcrops() -> void:
	# Grounded, faceted blue ice amongst the snowy rocks; shared opaque material.
	# Fractured, frosted ice with snow lying on it, not a smooth plastic drop.
	var ice:=ShaderMaterial.new();ice.shader=preload("res://shaders/glacier_ice.gdshader")
	ice.set_shader_parameter("rock_albedo",preload("res://textures/island/rock_diff.jpg"))
	for index in 8:
		var p:=Vector2(cos(index*2.4),sin(index*2.4))*lerpf(13,24,float(index)/8)
		var rock:=ART.part(self,preload("res://scripts/island_character.gd").craggy(),Vector3(p.x,surface_height(p)+.45,p.y),ice,"GlacialIce%d"%index)
		rock.scale=Vector3(1.4,2.6,1.2);rock.rotation.y=index*.8;rock.visibility_range_end=160

func _process(delta: float) -> void:
	_tick+=delta
	if _tick<.5 or not prepared or _player==null:return
	var step := minf(_tick,1.0);_tick=0
	if biome=="temple":
		for resource in get_node("Jungle").get_children():
			if resource.has_method("advance_tree"):resource.call("advance_tree",step)
	if biome=="winter":
		for resource in get_children():
			if resource.has_method("advance_tree"):resource.call("advance_tree",step)
	var local := to_local(_player.global_position)
	var near := Vector2(local.x,local.z).length()<radius and local.y>0 and local.y<35
	if is_instance_valid(_lava_light):_lava_light.visible=local.length_squared()<80.0*80.0
	var hud := _player.get_node_or_null("CanvasLayer/SurvivalHUD")
	var blocked:bool = GameSettings.is_open or Stats.health<=0 or (hud!=null and hud.call("gameplay_input_blocked"))
	if _status!=null:_status.visible=near and not blocked and get_tree().get_nodes_in_group("titan").is_empty()
	if not near or blocked:
		if biome=="winter" and not blocked:winter_exposure=maxf(0,winter_exposure-step*3)
		return
	if biome=="volcano":
		var danger := is_lava(local)
		if _status!=null:_status.text="LAVA - STEP BACK" if danger else "VOLCANO ISLE - WATCH FOR LAVA";_status.modulate=Color(1,.64,.34)
		if danger and Stats.enabled:Stats.change_health(-10.0*step)
	elif biome=="winter":
		var warm:bool = _player.get_node("SurvivalProgression").call("is_held_lit")
		for fire in get_tree().get_nodes_in_group("campfire"):
			if fire.get("burning")==true and _player.global_position.distance_squared_to(fire.global_position)<36:warm=true;break
		winter_exposure=clampf(winter_exposure+(-4.0 if warm else (0.25 if Stats.has_buff("warm") else 1.0))*step,0,240)
		if _status!=null:_status.text="WARMING UP" if warm else ("COLD - WARM UP AT A FIRE" if winter_exposure>=60 else "WINTER ISLE - KEEP A TORCH OR FIRE READY");_status.modulate=Color(.68,.85,1)
		if winter_exposure>=180 and Stats.enabled and not Stats.has_buff("warm"):Stats.change_health(-.3*step)
	elif biome=="temple":
		if _status!=null:_status.hide()
	elif _status!=null:
		_status.text="SPRING ISLE · CLEAR A PATCH AND PLANT YOUR CROPS";_status.modulate=Color(.75,.95,.57)

func _exit_tree() -> void:
	if _mesh_task>=0:
		WorkerThreadPool.wait_for_task_completion(_mesh_task);_mesh_task=-1
	_mesh_data=null
	if is_instance_valid(_status):_status.queue_free()
