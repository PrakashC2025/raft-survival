extends Node3D
## Draws one small copy of every material and mesh kind in the world while the
## loading picture still covers the screen: above the water, beside a lamp and
## under water. A phone builds its drawing program for a thing the first time it
## is really drawn, which used to stop the game for up to a second when the view
## first turned to it, when a shot lit it, or on the first dive.
signal finished
const BATCH := 36
var longest := 25.0            # seconds; whatever is left is built during play
const EXTRA := ["Skimmer","Stalker","Warden"]
var player: Node3D
var done := 0.0                # 0..1 for the loading bar
var running := false
var shown := 0
var _camera: Camera3D
var _holder: Node3D
var _lamps: Array[OmniLight3D] = []
var _made: Array[Node] = []    # kept until the end so nothing is freed early
var _seen := {}

func _init() -> void: name = "FirstLook"

## Everything that can be drawn below `node`, hidden or not, once per kind.
func collect(node: Node, into: Array[Node3D]) -> void:
	var copy := _copy(node)
	if copy!=null: into.append(copy)
	for child in node.get_children(true):
		if child!=self: collect(child,into)

func _new(mesh: Mesh, materials: Array, tag: String) -> bool:
	var fresh := false
	for index in mesh.get_surface_count():
		var paint: Material = materials[index]
		var format := (mesh as ArrayMesh).surface_get_format(index) if mesh is ArrayMesh else 0
		var key := "%s/%s/%s"%[paint.get_rid().get_id() if paint!=null else 0,format,tag]
		if not _seen.has(key): _seen[key] = true;fresh = true
	return fresh

func _copy(node: Node) -> Node3D:
	var draw := node as GeometryInstance3D
	if draw==null or draw is Label3D: return null
	var mesh: Mesh = null
	var tag := "mesh"
	if draw is MeshInstance3D: mesh = draw.mesh
	elif draw is MultiMeshInstance3D and draw.multimesh!=null:
		mesh = draw.multimesh.mesh
		tag = "multi%s%s"%[draw.multimesh.use_colors,draw.multimesh.use_custom_data]
	elif draw is CPUParticles3D: mesh = draw.mesh;tag = "cpu"
	elif draw is GPUParticles3D: mesh = draw.draw_pass_1;tag = "gpu%d"%(draw.process_material.get_rid().get_id() if draw.process_material!=null else 0)
	if mesh==null or mesh.get_surface_count()==0: return null
	var materials := []
	for index in mesh.get_surface_count():
		var paint: Material = draw.material_override
		if paint==null and draw is MeshInstance3D and index<draw.get_surface_override_material_count(): paint = draw.get_surface_override_material(index)
		if paint==null: paint = mesh.surface_get_material(index)
		materials.append(paint)
	if draw.material_overlay!=null: tag += "o%d"%draw.material_overlay.get_rid().get_id()
	tag += "s%d"%int(draw.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if not _new(mesh,materials,tag): return null
	var made: GeometryInstance3D
	if draw is MeshInstance3D:
		made = MeshInstance3D.new();made.mesh = mesh
		for index in mesh.get_surface_count():
			if draw.material_override==null: made.set_surface_override_material(index,materials[index])
	elif draw is GPUParticles3D:
		made = GPUParticles3D.new();made.amount = 1;made.lifetime = 5.0;made.process_material = draw.process_material;made.draw_pass_1 = mesh
	else:
		var batch := MultiMesh.new();batch.transform_format = MultiMesh.TRANSFORM_3D
		if draw is CPUParticles3D: batch.use_colors = true;batch.use_custom_data = true
		else: batch.use_colors = draw.multimesh.use_colors;batch.use_custom_data = draw.multimesh.use_custom_data
		batch.mesh = mesh;batch.instance_count = 1
		made = MultiMeshInstance3D.new();made.multimesh = batch
	made.material_override = draw.material_override
	made.material_overlay = draw.material_overlay
	made.cast_shadow = draw.cast_shadow
	made.extra_cull_margin = 4.0
	var box := mesh.get_aabb()
	made.scale = Vector3.ONE*(.12/maxf(box.get_longest_axis_size(),.01))
	return made

## What play used to build at the first shot, stroke, step or take-off.
func _prepare() -> void:
	player.call("_make_swim_splash");player.call("_make_sand_puffs")
	player.get_node("SuitPowers").prepare()
	player.get_node("RobotArmy").prepare()
	var life := get_tree().get_first_node_in_group("sea_life")
	if life!=null: life.prepare()
	if Inventory.has("Exo Suit",1): player.get_node("ExoSuit")._build()

## The first three passes must finish even on a slow phone: above the water,
## under it, and under it beside a lamp, because NOVA switches her light on the
## moment he is in the sea. Cutting them left the first dive to build everything
## it saw in one go. Only the lamp passes above water give way to the limit.
func _limit(pass_index: int) -> float: return longest*4.0 if pass_index<3 else longest

func run(owner_player: Node3D) -> void:
	player = owner_player
	running = true
	var began := Time.get_ticks_msec()
	var back := get_viewport().get_camera_3d()
	_camera = Camera3D.new();_camera.far = 400.0;_camera.fov = 70.0;add_child(_camera)
	_holder = Node3D.new();_camera.add_child(_holder);_holder.position.z = -2.2
	for index in 2:
		var lamp := OmniLight3D.new();lamp.omni_range = 5.0;lamp.light_energy = 1.0;lamp.shadow_enabled = false;lamp.visible = false
		lamp.position = Vector3(index*.6-.3,.6,-1.2);_camera.add_child(lamp);_lamps.append(lamp)
	_prepare()
	var things: Array[Node3D] = []
	collect(get_tree().current_scene,things)
	await get_tree().process_frame
	for path in ["res://scripts/robot_visual.gd","res://scripts/weapon_visual.gd"]:
		var maker: GDScript = load(path)
		for item in (EXTRA if path.contains("robot") else maker.get("ITEMS")):
			var made: Node = maker.call("create",item)
			_made.append(made);collect(made,things)
		if not is_inside_tree(): return
		await get_tree().process_frame
	shown = things.size()
	_camera.make_current()
	var sea := get_tree().get_first_node_in_group("ocean")
	var stand := player.global_position+Vector3.UP*2.0
	var water := float(sea.call("get_height",stand)) if sea!=null else 0.0
	var under := Vector3(stand.x+9.0,water-3.0,stand.z+9.0)
	# [place, lamps]: the light count and the water each make their own program.
	var passes := [[stand,0],[under,0],[under,1],[stand,1],[stand,2]]
	var batches := ceili(things.size()/float(BATCH))
	var step := 0
	for pass_index in passes.size():
		for index in 2: _lamps[index].visible = index<int(passes[pass_index][1])
		for batch in maxi(batches,8):
			_camera.global_position = passes[pass_index][0]
			_camera.rotation = Vector3(-.12,TAU*batch/maxi(batches,8),0)
			for old in _holder.get_children(): _holder.remove_child(old)
			for index in range(batch*BATCH,mini((batch+1)*BATCH,things.size())):
				var thing := things[index]
				var slot := index-batch*BATCH
				_holder.add_child(thing)
				thing.position = Vector3((slot%9-4)*.26,(slot/9-1.5)*.26,0)
			# Two frames: the shadow map of a new caster is drawn with the second.
			for frame in 2:
				await get_tree().process_frame
				if not is_inside_tree(): return
			step += 1
			done = step/float(passes.size()*maxi(batches,8))
			if (Time.get_ticks_msec()-began)/1000.0>_limit(pass_index): break
		if (Time.get_ticks_msec()-began)/1000.0>_limit(pass_index): break
	for thing in things: thing.free()
	for made in _made: made.free()
	_made.clear()
	if is_instance_valid(back): back.make_current()
	# Let the sea and the sky put the surface look back before anyone sees it.
	for frame in 3: await get_tree().process_frame
	running = false;done = 1.0
	finished.emit()
	queue_free()
