extends Node3D
## Draws one small copy of every material and mesh kind in the world while the
## loading picture still covers the screen: above the water, beside a lamp and
## under water. A phone builds its drawing program for a thing the first time it
## is really drawn, which used to stop the game for up to a second when the view
## first turned to it, when a shot lit it, or on the first dive.
signal finished
const BATCH := 36
const COPIES := 1<<18
## A phone keeps the drawing programs it has built. Once this version has been
## seen through on this phone with these graphics, they only have to be fetched
## again: many more at a time, and one round of the real world.
const NOTE := "user://first_look.json"
const BATCH_KNOWN := 108
static func _mark() -> String: return "%s|%s|%s|%s"%[ProjectSettings.get_setting("application/config/version",""),RenderingServer.get_video_adapter_name(),RenderingServer.get_video_adapter_api_version(),GameSettings.profile_index()]
static func known() -> bool:
	var text := FileAccess.get_file_as_string(NOTE) if FileAccess.file_exists(NOTE) else ""
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return data is Dictionary and data.get("seen") is Array and _mark() in data.seen
static func remember() -> void:
	var text := FileAccess.get_file_as_string(NOTE) if FileAccess.file_exists(NOTE) else ""
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	var seen: Array = data.seen if data is Dictionary and data.get("seen") is Array else []
	if _mark() in seen: return
	seen.append(_mark());var file := FileAccess.open(NOTE,FileAccess.WRITE)
	if file!=null: file.store_string(JSON.stringify({"seen":seen.slice(-6)}))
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
	preload("res://scripts/mesh_reader.gd").prepare(get_tree())
	for lawn in get_tree().get_nodes_in_group("near_grass"): lawn.prepare()
	var life := get_tree().get_first_node_in_group("sea_life")
	if life!=null: life.prepare()
	if Inventory.has("Exo Suit",1): player.get_node("ExoSuit")._build()

## The first three passes must finish even on a slow phone: above the water,
## under it, and under it beside a lamp, because NOVA switches her light on the
## moment he is in the sea. Cutting them left the first dive to build everything
## it saw in one go. The first lamp above water counts as well: every shot and
## blast lights the land, so without it the first shot of a fight stood still.
## Only the pass with two lamps gives way to the limit.
func _limit(pass_index: int) -> float: return longest*4.0 if pass_index<4 else longest

func run(owner_player: Node3D) -> void:
	player = owner_player
	running = true
	var began := Time.get_ticks_msec()
	var back := get_viewport().get_camera_3d()
	# Only the copies are drawn at first, a few at a time: the whole world in one
	# picture made a phone build hundreds of drawing programs in a single frame,
	# and the loading picture stood still for seconds.
	get_viewport().disable_3d = false
	_camera = Camera3D.new();_camera.far = 400.0;_camera.cull_mask = COPIES;_camera.fov = 70.0;add_child(_camera)
	_holder = Node3D.new();_camera.add_child(_holder);_holder.position.z = -2.2
	for index in 2:
		var lamp := OmniLight3D.new();lamp.omni_range = 5.0;lamp.light_energy = 1.0;lamp.shadow_enabled = false;lamp.visible = false
		lamp.position = Vector3(index*.6-.3,.6,-1.2);_camera.add_child(lamp);_lamps.append(lamp)
	_prepare()
	var things: Array[Node3D] = []
	collect(get_tree().current_scene,things)
	# The white coat of a blow (power_sword.gd) over every kind of animal skin.
	var coat: Material = preload("res://scripts/power_sword.gd").coat()
	for animal in get_tree().get_nodes_in_group("huntable_animal"):
		var skins := animal.find_children("*","MeshInstance3D",true,false)
		var under := skins.map(func(part: MeshInstance3D) -> Material: return part.material_overlay)
		for part in skins: part.material_overlay = coat
		collect(animal,things)
		for index in skins.size(): skins[index].material_overlay = under[index]
	await get_tree().process_frame
	for path in ["res://scripts/robot_visual.gd","res://scripts/weapon_visual.gd"]:
		var maker: GDScript = load(path)
		for item in (EXTRA if path.contains("robot") else maker.get("ITEMS")):
			var made: Node = maker.call("create",item)
			_made.append(made);collect(made,things)
		if not is_inside_tree(): return
		await get_tree().process_frame
	# What a killed animal leaves, and the words over it: a blast makes them in
	# the middle of a fight.
	var remains: GDScript = load("res://scripts/animal_carcass.gd")
	for kind in remains.LIE:
		var body: Node = remains.make_visual(kind)
		_made.append(body);collect(body,things)
		await get_tree().process_frame
		if not is_inside_tree(): return
	for far in [0.0,8.0]:
		var words := Label3D.new();words.text = "ABC 012";words.font_size = 26;words.pixel_size = .0006;words.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		words.visibility_range_end = far;things.append(words)
	shown = things.size()
	_camera.make_current()
	var sea := get_tree().get_first_node_in_group("ocean")
	var stand := player.global_position+Vector3.UP*2.0
	var water := float(sea.call("get_height",stand)) if sea!=null else 0.0
	var under := Vector3(stand.x+9.0,water-3.0,stand.z+9.0)
	# [place, lamps]: the light count and the water each make their own program.
	var passes := [[stand,0],[under,0],[under,1],[stand,1],[stand,2]]
	for thing in things:
		if thing is VisualInstance3D: thing.layers = COPIES
		for part in thing.find_children("*","VisualInstance3D",true,false): part.layers = COPIES
	var before := known();var most := BATCH_KNOWN if before else BATCH;var whole := true
	var group := 48 if before else 3;var last := Time.get_ticks_msec()
	for pass_index in passes.size():
		for index in 2: _lamps[index].visible = index<int(passes[pass_index][1])
		var at := 0;var turn := 0
		while at<things.size():
			_camera.global_position = passes[pass_index][0]
			_camera.rotation = Vector3(-.12,TAU*(turn%8)/8.0,0);turn += 1
			for old in _holder.get_children(): _holder.remove_child(old)
			for slot in mini(group,things.size()-at):
				var thing := things[at+slot]
				_holder.add_child(thing)
				thing.position = Vector3((slot%9-4)*.26,(slot/9%4-1.5)*.26,-.3*(slot/36))
			at += group
			# Two frames: the shadow map of a new caster is drawn with the second.
			for frame in 2:
				await get_tree().process_frame
				if not is_inside_tree(): return
			# As many at once as this phone draws without a visible stop.
			var now := Time.get_ticks_msec();var took := now-last;last = now
			group = maxi(1,group/2) if took>180 else (mini(most,group*2) if took<80 else group)
			done = .85*(pass_index+minf(1.0,at/float(things.size())))/float(passes.size())
			if (Time.get_ticks_msec()-began)/1000.0>_limit(pass_index): whole = whole and at>=things.size();break
		if (Time.get_ticks_msec()-began)/1000.0>_limit(pass_index): break
	for old in _holder.get_children(): _holder.remove_child(old)
	# Then the real world, one direction after the other, over and under water.
	_camera.fov = 45.0
	for index in 2: _lamps[index].visible = false
	for look in ([0,2,4,6,8,12] if before else range(16)):
		_camera.cull_mask = 0xFFFFF
		_camera.global_position = passes[0 if look<8 else 1][0]
		_camera.rotation = Vector3(-.12,TAU*look/8.0,0)
		done = .85+.15*(look+1)/16.0
		for frame in 2:
			await get_tree().process_frame
			if not is_inside_tree(): return
	for thing in things: thing.free()
	for made in _made: made.free()
	_made.clear()
	if is_instance_valid(back): back.make_current()
	# Let the sea and the sky put the surface look back before anyone sees it.
	for frame in 3: await get_tree().process_frame
	if whole: remember()
	running = false;done = 1.0
	finished.emit()
	queue_free()
