extends Node3D
## Prepares one of the four small islands: generated level ground with its
## collider, grown palms standing on it, then the grass once physics knows it.

const VEGETATION_VISUAL := preload("res://scripts/vegetation_visual.gd")
const OWNER_PALM_SOURCE := "res://3d models/coconut_palm (1).glb"
# models/coconut_palm.glb is an identical prepared copy of OWNER_PALM_SOURCE;
# coconut_palm_grown.glb is that palm with leaves grown by build_palm_crowns.py.
const DEFAULT_PALM: PackedScene = preload("res://models/coconut_palm_grown.glb")
static var _collision_shapes: Dictionary = {}
@export var island_root: NodePath = ^"../Island"
@export_file("*.glb", "*.gltf") var sketchfab_palm_model := "res://models/coconut_palm_grown.glb"
@export var generate_collision := true
@export var snap_palms := true

var setup_complete := false

func _ready() -> void:
	var island := get_node_or_null(island_root) as Node3D
	if island != null:
		# A setup inside the island runs first, while the island still adds children.
		if not island.is_node_ready(): await island.ready
		_home_terrain(island)
		await _apply_imported_palm_models(island)
	if not is_inside_tree():
		return
	if generate_collision:
		# Cooking a scan mesh can be expensive on mobile. Yield between generated
		# bodies so the startup work does not pile up in a single frame.
		await _create_island_collision()
	if not is_inside_tree():
		return
	await _apply_palm_visuals()
	if not is_inside_tree():
		return
	if snap_palms:
		if generate_collision:
			# Freshly created colliders only enter the physics space after a
			# step — wait one physics frame or every palm ray misses.
			await get_tree().physics_frame
			if not is_inside_tree():
				return
		_snap_palm_trees()
	if island != null and island.has_node("HomeTerrain"):
		_paint_wear(island)
		var character := preload("res://scripts/island_character.gd").new()
		character.name = "IslandCharacter"
		island.add_child(character)
		await character.build(island,str(island.name))
		if not is_inside_tree():
			return
	if generate_collision:
		# IslandGrass raycasts against the collider we just generated, but its
		# own _ready ran earlier in tree order — rebuild it after physics has
		# registered the new body (a plain process frame is too early).
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		var grass := get_node_or_null(island_root_path().path_join("IslandGrass"))
		if grass != null and grass.has_method("rebuild"):
			grass.call("rebuild")
	_settle_crops(island)
	setup_complete = true

## The four small islands share one generated ground: low, level and wide enough
## to build a house on, with a gentle beach all round.
const HOME_RADIUS := 42.0
const HOME_GRID := 56
const HOME_PLATEAU := 22.0
const SEEN_FROM := 430.0
static var _home_data: Dictionary = {}

static func home_seed(island: Node) -> String:
	return "home:%d"%(1+["Island","ReefIsle","DriftwoodCay","FarCove"].find(str(island.name)))

static func home_height(island: Node3D,at: Vector2) -> float:
	return preload("res://scripts/biome_mesh_data.gd").height_at(at,home_seed(island),HOME_RADIUS)

## Height of the drawn and walked triangles, not of the smooth curve behind them.
static func mesh_height(island: Node,at: Vector2,biome: String="",radius: float=HOME_RADIUS,grid: int=HOME_GRID) -> float:
	var key := biome if not biome.is_empty() else home_seed(island)
	var data := preload("res://scripts/biome_mesh_data.gd")
	var place: Vector2 = (at/(radius*2.0)+Vector2.ONE*.5)*grid
	var cell := Vector2(floorf(place.x),floorf(place.y))
	var f := place-cell
	var step := radius*2.0/grid
	var p: Vector2 = (cell/grid-Vector2.ONE*.5)*radius*2.0
	var h10: float = data.height_at(p+Vector2(step,0),key,radius)
	var h01: float = data.height_at(p+Vector2(0,step),key,radius)
	if f.x+f.y <= 1.0:
		var h00: float = data.height_at(p,key,radius)
		return h00+(h10-h00)*f.x+(h01-h00)*f.y
	var h11: float = data.height_at(p+Vector2.ONE*step,key,radius)
	return h11+(h01-h11)*(1.0-f.x)+(h10-h11)*(1.0-f.y)

## The sea reads this picture for its shallow colour. Reef Isle sits on a wide
## coral shelf, so its picture is larger and keeps the water shallow further out.
const REEF_REACH := 52.0
static func _reef_shore() -> Image:
	var shore := PackedFloat32Array()
	for z in 32:
		for x in 32:
			var at := Vector2((float(x)+.5)/32.0*2.0-1.0,(float(z)+.5)/32.0*2.0-1.0)*REEF_REACH
			var shelf := lerpf(-.95,-4.0,smoothstep(43.0,50.0,at.length()+sin(atan2(at.y,at.x)*5.0)*2.0))
			shore.append(maxf(preload("res://scripts/biome_mesh_data.gd").height_at(at,"home:2",HOME_RADIUS),shelf))
	return Image.create_from_data(32,32,false,Image.FORMAT_RF,shore.to_byte_array())

## Fewer palms on the dry reef and cay, so the islands do not look alike.
const BARE_PALMS := {"ReefIsle":["PalmTreeFour","PalmTreeFive","PalmTreeSix"],"DriftwoodCay":["PalmTreeFive","PalmTreeSix"]}

## Trodden soil under the trees and along one winding path, as a small mask.
func _paint_wear(island: Node3D) -> void:
	var terrain := island.get_node("HomeTerrain") as MeshInstance3D
	var image := Image.create(96,96,false,Image.FORMAT_RG8)
	var spots: Array[Vector3] = []
	for child in island.get_children():
		if child is Node3D and child.name.begins_with("Palm"):
			spots.append(Vector3((child as Node3D).position.x,(child as Node3D).position.z,1.9))
	for point in load("res://scripts/island_grove.gd").POINTS:
		spots.append(Vector3(point.x,point.y,1.3))
	var phase := float(home_seed(island).get_slice(":",1).to_int())*1.9
	for y in 96:
		for x in 96:
			var at := Vector2((float(x)+.5)/96.0*2.0-1.0,(float(y)+.5)/96.0*2.0-1.0)*HOME_RADIUS
			var base := 0.0
			for spot in spots:
				base = maxf(base,1.0-smoothstep(spot.z*.25,spot.z,at.distance_to(Vector2(spot.x,spot.y))))
			var line := absf(at.x-sin(at.y*.16+phase)*4.2-sin(at.y*.43+phase*2.0)*.8)
			var path := (1.0-smoothstep(.35,1.25,line))*smoothstep(30.0,24.0,at.length())
			image.set_pixel(x,y,Color(base,path,0))
	(terrain.material_override as ShaderMaterial).set_shader_parameter("worn",ImageTexture.create_from_image(image))

func _home_terrain(island: Node3D) -> void:
	for child in island.get_children():
		if child is Node3D and not _is_gameplay_node(child) and (child.name.begins_with("IslandTerrain") or child.name.begins_with("Sketchfab")):
			island.remove_child(child)
			child.queue_free()
	island.position.y = 0.0
	for label in BARE_PALMS.get(str(island.name),[]):
		var palm := island.get_node_or_null(str(label))
		if palm != null:
			island.remove_child(palm)
			palm.queue_free()
	island.set_meta("arrival_radius",HOME_RADIUS+4.0)
	var key := home_seed(island)
	if not _home_data.has(key):
		var data := preload("res://scripts/biome_mesh_data.gd").new()
		data.build(key,HOME_GRID,HOME_RADIUS)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data.arrays)
		mesh.set_meta("heights",data.tall);mesh.set_meta("radius",HOME_RADIUS)
		_home_data[key] = {"mesh":mesh,"shape":mesh.create_trimesh_shape(),"shore":Image.create_from_data(32,32,false,Image.FORMAT_RF,data.shore_bytes)}
	var made: Dictionary = _home_data[key]
	var terrain := MeshInstance3D.new()
	terrain.name = "HomeTerrain"
	terrain.mesh = made.mesh
	terrain.material_override = home_material(island)
	terrain.visibility_range_end = SEEN_FROM+HOME_RADIUS
	terrain.add_to_group("no_collision")
	island.add_child(terrain)
	var body := StaticBody3D.new()
	body.name = "HomeGround"
	body.add_to_group("island_ground")
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	shape.shape = made.shape
	body.add_child(shape)
	island.add_child(body)
	var ocean := get_tree().get_first_node_in_group("ocean")
	if ocean != null:
		if island.name == "ReefIsle": ocean.call("register_island_shore",island,ImageTexture.create_from_image(_reef_shore()),REEF_REACH)
		else: ocean.call("register_island_shore",island,ImageTexture.create_from_image(made.shore),HOME_RADIUS)

## Each home island has its own sand, turf and flowers over the same ground.
const LOOKS := {
	"Island":{"sand_tint":Vector3(1.02,.93,.79),"turf_tint":Vector3(.98,1.0,.92),"dry_tint":Vector3(1.30,1.10,.68),"lush":.75,"flowers":.45,"shells":.15},
	"ReefIsle":{"sand_tint":Vector3(1.42,1.30,1.22),"turf_tint":Vector3(.92,1.02,1.02),"dry_tint":Vector3(1.34,1.18,.80),"lush":.45,"flowers":.10,"shells":.85},
	"DriftwoodCay":{"sand_tint":Vector3(.95,.93,.90),"turf_tint":Vector3(1.22,1.02,.80),"dry_tint":Vector3(1.55,1.22,.78),"lush":.28,"flowers":0.0,"shells":.40},
	"FarCove":{"sand_tint":Vector3(.82,.74,.62),"turf_tint":Vector3(.70,.92,.70),"dry_tint":Vector3(.95,1.02,.62),"lush":1.0,"flowers":.20,"shells":.10},
	"SpringIsle":{"sand_tint":Vector3(1.10,1.0,.85),"turf_tint":Vector3(1.04,1.14,.82),"dry_tint":Vector3(1.20,1.22,.66),"lush":.95,"flowers":1.0,"shells":.15},
}

static func home_material(island: Node) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/home_ground.gdshader")
	var look: Dictionary = LOOKS.get(str(island.name),LOOKS.Island)
	for key in look: material.set_shader_parameter(key,look[key])
	material.set_shader_parameter("litter_albedo",preload("res://textures/foliage/forest_floor.jpg"))
	material.set_shader_parameter("litter_normal",preload("res://textures/foliage/forest_floor_normal.jpg"))
	material.set_shader_parameter("turf_albedo",preload("res://textures/foliage/turf.jpg"))
	material.set_shader_parameter("turf_normal",preload("res://textures/foliage/turf_normal.jpg"))
	material.set_shader_parameter("sand_albedo",preload("res://textures/island/sand_diff.jpg"))
	material.set_shader_parameter("sand_height",preload("res://textures/island/sand_height.png"));material.set_shader_parameter("sand_normal",preload("res://textures/island/sand_nor_gl.jpg"))
	return material

## Crops planted in saves from before the islands were levelled move with them.
func _settle_crops(island: Node3D) -> void:
	if island == null: return
	for plot in get_tree().get_nodes_in_group("ground_plot"):
		if island.is_ancestor_of(plot):
			var at := island.to_local(plot.global_position)
			plot.global_position.y = island.global_position.y+home_height(island,Vector2(at.x,at.z))

func island_root_path() -> String:
	var p := String(island_root)
	return p if not p.is_empty() else "../Island"

func _apply_imported_palm_models(island: Node3D) -> void:
	var candidates: Array[String] = []
	if not sketchfab_palm_model.is_empty():
		candidates.append(sketchfab_palm_model)
	candidates.append("res://models/coconut_palm_grown.glb")
	candidates.append("res://3d models/coconut_palm (1).glb")
	var template: Node3D = null
	for candidate in candidates:
		template = _load_glb_node(candidate)
		if template != null:
			break
	if template == null:
		return
	# Keep the temporary imported root owned during yields, including exits.
	template.name = "PalmPreparationTemplate"
	template.visible = false
	template.add_to_group("no_collision")
	add_child(template)
	# Authored roots retain their 2.0..2.8 size variation and yaw; normalize
	# the supplied 1.45m asset to 3m locally for 6..8.4m adult island palms.
	var palm_bounds := VEGETATION_VISUAL.local_bounds(template)
	var palm_scale := 3.0 / maxf(palm_bounds.size.y, 0.01)
	for child in island.get_children():
		if not (child is Node3D and child.name.begins_with("Palm")):
			continue
		var palm := child as Node3D
		for old_child in palm.get_children():
			palm.remove_child(old_child)
			old_child.free()
		var inst := template.duplicate() as Node3D
		if inst != null:
			inst.name = "CoconutPalmModel"
			inst.visible = true
			inst.remove_from_group("no_collision")
			var adult_scale := palm_scale * maxf(1.0, 2.0 / palm.global_basis.get_scale().y)
			inst.scale = Vector3.ONE * adult_scale
			inst.position.y = -palm_bounds.position.y * adult_scale
			palm.add_child(inst)
			# Palms leave the view before their island does, never floating alone.
			for part: MeshInstance3D in inst.find_children("*","MeshInstance3D",true,false):
				if part.visibility_range_end <= 0.0 or part.visibility_range_end > SEEN_FROM: part.visibility_range_end = SEEN_FROM
		# Importing every detailed palm in one frame creates a startup hitch.
		await get_tree().physics_frame
		if not is_inside_tree():
			if is_instance_valid(template):
				template.free()
			return
	template.free()

func _load_glb_node(path: String) -> Node3D:
	if path.is_empty():
		return null
	if path == "res://models/coconut_palm_grown.glb":
		return DEFAULT_PALM.instantiate() as Node3D
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is PackedScene:
			return (res as PackedScene).instantiate() as Node3D
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if doc.append_from_buffer(bytes, path.get_base_dir(), state) == OK:
				return doc.generate_scene(state) as Node3D
	return null

func _apply_palm_visuals() -> void:
	var island := get_node_or_null(island_root) as Node3D
	if island == null:
		return
	for child in island.get_children():
		if child is Node3D and child.name.begins_with("Palm"):
			VEGETATION_VISUAL.apply_palm(child as Node3D)
			await get_tree().physics_frame
			if not is_inside_tree():
				return

func _create_island_collision() -> void:
	var island := get_node_or_null(island_root) as Node3D
	if island == null:
		push_warning("IslandSetup: island_root not set/found")
		return
	island.add_to_group("island")
	for mi in island.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		if mesh_inst.mesh == null or not mesh_inst.visible:
			continue
		if _is_collision_skipped(mesh_inst, island):
			continue
		# Only skip this mesh when its own generated collision body exists. A
		# sibling body for another mesh must not suppress this mesh's collider.
		var body_name := mesh_inst.name + "_Body"
		if mesh_inst.get_parent().get_node_or_null(body_name) is StaticBody3D:
			continue
		var body := StaticBody3D.new()
		body.name = body_name
		var shape := CollisionShape3D.new()
		shape.name = "CollisionShape3D"
		# All palms share their imported mesh. Cook it once, including across
		# New Game/Continue; transforms stay on each independent body.
		var mesh_key := mesh_inst.mesh.get_rid().get_id()
		var cached_shape: Shape3D = _collision_shapes.get(mesh_key)
		if cached_shape == null:
			cached_shape = mesh_inst.mesh.create_trimesh_shape()
			_collision_shapes[mesh_key] = cached_shape
		shape.shape = cached_shape
		body.add_child(shape)
		mesh_inst.get_parent().add_child(body)
		# Match the visual transform so the collider hugs the mesh exactly
		body.global_transform = mesh_inst.global_transform
		print("[IslandSetup] collision generated for ", mesh_inst.name)
		await get_tree().physics_frame
		if not is_inside_tree():
			return

## Generated visuals flagged no_collision (beacon pillar/glow) are skipped for
## BOTH collision generation and material overrides.
func _is_collision_skipped(mesh_inst: MeshInstance3D, island: Node3D) -> bool:
	var n: Node = mesh_inst
	while n != null and n != island:
		if n.name == "CoastalGrove": return true
		if n.is_in_group("no_collision"):
			return true
		# Palm fronds are visual-only; colliding with their flat surfaces is
		# expensive and confusing when the player walks near the canopy.
		if n is MeshInstance3D and n.name.findn("leaf") >= 0:
			return true
		n = n.get_parent()
	return false

## Gameplay nodes placed in main.tscn must never be rescaled with the scan.
func _is_gameplay_node(node: Node) -> bool:
	var n := node.name
	return n.begins_with("Palm") or n.begins_with("IslandGrass") \
			or n.begins_with("IslandBeacon") \
			or n.begins_with("IslandBirds") or n == "CoastalGrove" or n == "IslandLandscape" or n == "IslandCharacter"

func _is_gameplay_descendant(node: Node, island: Node3D) -> bool:
	var current := node
	while current != null and current != island:
		if _is_gameplay_node(current):
			return true
		current = current.get_parent()
	return false

func _snap_palm_trees() -> void:
	var island := get_node_or_null(island_root) as Node3D
	if island == null:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	# Only top-level palm instances (children of Island), never the PalmTree
	# mesh wrapper nodes inside each glb instance.
	var palms: Array[Node3D] = []
	for palm in island.get_children():
		if palm is Node3D and palm.name.begins_with("Palm"):
			palms.append(palm)
	if palms.is_empty():
		return
	# Exclude every palm's own collision bodies, otherwise a palm lands on
	# top of its own (pre-move) trunk collider.
	var exclude: Array[RID] = []
	for palm in palms:
		for body in palm.find_children("*", "StaticBody3D", true, false):
			exclude.append((body as CollisionObject3D).get_rid())
	# Long probe: the island crown now rises ~3 m and palms are authored a
	# little above the sand, so a short ±5/±10 ray can start *below* a dune
	# crest and miss the ground entirely (palm left floating / buried).
	for palm in palms:
		var from: Vector3 = palm.global_position + Vector3.UP * 16.0
		var to: Vector3 = palm.global_position + Vector3.DOWN * 16.0
		var q := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
		var hit: Dictionary = space.intersect_ray(q)
		# Authored beach-edge palms can end up below the live sea after scan
		# normalization. Search inland rather than raising a floating trunk.
		if hit.is_empty() or Vector3(hit.position).y < 0.42:
			var local_position := island.to_local(palm.global_position)
			for step in range(1,9):
				var candidate := island.to_global(Vector3(local_position.x,0,local_position.z) * (1.0 - float(step) * 0.085))
				q.from = Vector3(candidate.x,26,candidate.z)
				q.to = Vector3(candidate.x,-28,candidate.z)
				var dry_hit := space.intersect_ray(q)
				if not dry_hit.is_empty() and Vector3(dry_hit.position).y >= 0.42 and Vector3(dry_hit.normal).y > 0.60:
					hit = dry_hit
					break
		if hit.is_empty():
			push_warning("IslandSetup: no ground found under %s" % palm.name)
			continue
		palm.global_position = hit["position"]
		print("[IslandSetup] %s snapped to ground y=%.2f" % [palm.name, hit["position"].y])
