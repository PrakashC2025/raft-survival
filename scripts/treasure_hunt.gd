extends Node
## Messages in bottles and buried treasure. During active play a corked bottle
## drifts toward the survivor on the debris current. Opening it (USE, 2 s) reads
## a castaway's note that marks one island on the MAP with a red X; a small X
## of stones marks the spot on the beach. Dig there three times with a Shovel
## to unearth a chest with a fixed, readable reward. One treasure at a time;
## a full bag keeps the chest buried. No expiry, rerolls or offline timers.
const BOTTLE := preload("res://scripts/message_bottle.gd")
const GUIDE := preload("res://scripts/item_guide.gd")
const NAMES := ["Captain's Toolbox","Ship Doctor's Chest","Gardener's Chest","Navigator's Chest"]
const REWARDS := [
	{"Metal":5,"Screw":6,"Wire":3,"Battery":1},
	{"Medkit":2,"Bandage":3,"Water":3},
	{"Mango Seed":2,"Bamboo Seed":2,"Kapok Seed":1,"Soil":6},
	{"Motor":1,"Plastic":6,"Rope":4,"Battery":1}
]
const NOTES := [
	"I buried my tools above the tide line on %s. Look for stones laid in an X.",
	"Our ship's medicine chest is hidden on %s. Dig beside the stone X.",
	"Seeds from the old world rest under the sand of %s, marked by a stone X.",
	"The navigator's spare motor lies buried on %s. Stones in an X mark the place."
]
const FIRST_BOTTLE := 150.0
const OPEN_SECONDS := 2.0
const DIGS_NEEDED := 3
const DIG_RADIUS := 2.6
const NEAR_HINT := 22.0
const SPOTS := [Vector2(4.5,1.5),Vector2(-4.0,3.0),Vector2(2.0,-5.0),Vector2(-3.5,-4.0),Vector2(6.0,-2.0),Vector2(-6.0,-0.5),Vector2(0.5,6.0),Vector2(3.0,4.5)]
var player: CharacterBody3D
var bottle: StaticBody3D
var next_bottle := FIRST_BOTTLE
var serial := 0
var found := 0
var treasure: Dictionary = {}
var pending: Dictionary = {}
var _marker: Node3D
var _chest: Node3D
var _chest_age := 0.0
var _hinted := false
var _restored := false

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	call_deferred("_restore")

func _restore() -> void:
	while is_inside_tree() and is_instance_valid(player) and not player.restoration_complete:await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(player):return
	restore_state(Inventory.loaded_meta.get("treasure_hunt",{}))
	_restored = true

func chest_name(kind: int) -> String:return NAMES[clampi(kind,0,NAMES.size()-1)]
func manifest(kind: int) -> String:
	var parts: PackedStringArray = []
	var index := clampi(kind,0,REWARDS.size()-1)
	for item in REWARDS[index]:parts.append("%d %s"%[REWARDS[index][item],GUIDE.label(item)])
	return " · ".join(parts)

func busy() -> bool:return not pending.is_empty()
func has_treasure() -> bool:return not treasure.is_empty()

func _blocked() -> bool:
	if not _restored or not is_instance_valid(player) or not player.restoration_complete:return true
	var services := player.get_node("SurvivalServices")
	return services._blocked() or services.is_modal()

func water_clear(at: Vector3) -> bool:
	return bool(player.get_node("OceanSalvage").call("water_clear",at))

# ------------------------------------------------------------------- islands
func island_named(island_name: String) -> Node3D:
	for island in get_tree().get_nodes_in_group("island"):
		if island is Node3D and str(island.name)==island_name:return island as Node3D
	return null

func _candidate_islands() -> Array[Node3D]:
	var all: Array[Node3D] = []
	var away: Array[Node3D] = []
	for island in get_tree().get_nodes_in_group("island"):
		if not island is Node3D or island.is_queued_for_deletion():continue
		all.append(island as Node3D)
		if str(island.get_meta("map_label",""))!="Home Isle":away.append(island as Node3D)
	return away if not away.is_empty() else all

## A dry, gently sloped beach point that belongs to the island's own ground.
func find_spot(island: Node3D, seed_value: int) -> Vector3:
	if island == null or not island.is_inside_tree():return Vector3.INF
	var space := player.get_world_3d().direct_space_state
	var sea := get_tree().get_first_node_in_group("ocean")
	for attempt in SPOTS.size():
		var point: Vector2 = SPOTS[(seed_value+attempt)%SPOTS.size()]
		var from := island.global_position+Vector3(point.x,14.0,point.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*34.0,1,[player.get_rid()]))
		if hit.is_empty() or Vector3(hit.normal).dot(Vector3.UP)<.75:continue
		var ground_island := player.call("_find_island_ancestor",hit.collider) as Node3D
		if ground_island != island:continue
		var at: Vector3 = hit.position
		var water := float(sea.call("get_height",at)) if sea != null else 0.0
		if at.y<water+.35:continue
		var blocked := false
		var node: Node = hit.collider
		while node != null and node != island:
			if node.is_in_group("wild_plant") or node.is_in_group("biome_resource") or str(node.name).begins_with("Palm"):blocked = true
			node = node.get_parent()
		if not blocked:return at
	return Vector3.INF

# ------------------------------------------------------------------- bottles
func spawn_bottle() -> bool:
	if is_instance_valid(bottle) or has_treasure() or _blocked():return false
	var origin := player.global_position
	var stream := get_tree().current_scene.get_node_or_null("DebrisSpawner")
	var upstream := Vector3.FORWARD
	if stream != null:
		var flow: Vector3 = stream.current_direction
		flow.y = 0
		if flow.length_squared()>.01:upstream = -flow.normalized()
	var across := Vector3(-upstream.z,0,upstream.x)
	for attempt in 10:
		var at := origin+upstream*(24.0+float(attempt%3)*5.0)+across*(float(attempt)-4.5)*1.4
		if not water_clear(at):continue
		_create_bottle(at)
		player.call("_hud_toast","A BOTTLE IS BOBBING TOWARD YOU · AIM AT IT AND USE TO OPEN",4.5)
		return true
	return false

func _create_bottle(at: Vector3) -> void:
	bottle = BOTTLE.new()
	bottle.name = "MessageBottle"
	bottle.service = self
	bottle.position = at
	bottle.rotation.y = randf()*TAU
	get_tree().current_scene.add_child(bottle)

func aimed_bottle() -> StaticBody3D:
	if not is_instance_valid(bottle) or not bottle.available or not player.aim_valid:return null
	if player.aim_collider == bottle and player.aim_distance<=5.0 and player.global_position.distance_to(bottle.global_position)<=4.5:return bottle
	return null

func start_open(target: StaticBody3D) -> bool:
	if target == null or target != bottle or _blocked() or busy() or player.get_node("SurvivalServices").busy() or player.get_node("OceanSalvage").busy():return false
	if player.global_position.distance_to(target.global_position)>4.5:return false
	player.rope_system._force_cancel()
	player.get_node("SurvivalEquipment").cancel_draw()
	GameSettings.release_gameplay_input()
	var boat := player.get("boat_vehicle") as Node3D
	if boat != null:boat.call("clear_course")
	pending = {"age":0.0,"damage":Stats.damage_revision,"at":player.global_position,"boat":boat}
	player.call("play_action","open_bottle",OPEN_SECONDS,target.global_position)
	return true

func cancel() -> void:
	if pending.is_empty():return
	pending.clear()
	if is_instance_valid(player):
		player.get_node("SurvivalAction").stop()
		player.call("_hud_toast","BOTTLE STILL CORKED")

func advance_open(delta: float) -> void:
	if pending.is_empty():return
	if _blocked() or not is_instance_valid(bottle) or Stats.damage_revision!=int(pending.damage) \
			or player.global_position.distance_squared_to(pending.at)>1.44 or pending.boat!=player.get("boat_vehicle") \
			or player.global_position.distance_to(bottle.global_position)>5.0:
		cancel()
		return
	pending.age = float(pending.age)+maxf(0.0,delta)
	if float(pending.age)<OPEN_SECONDS:return
	receive()

## The bottle is in the hand, by reach or by rope: the note comes out.
func receive() -> bool:
	if not is_instance_valid(bottle) or not bottle.available:return false
	pending.clear()
	player.get_node("SurvivalAction").stop()
	_discard_bottle()
	if not reveal_treasure(serial):
		next_bottle = 120.0
		player.call("_hud_toast","THE NOTE IS TOO WATER-STAINED TO READ",3.5)
	serial += 1
	player.call("_queue_save")
	return true

func _discard_bottle() -> void:
	if not is_instance_valid(bottle):bottle = null;return
	bottle.available = false
	bottle.collision_layer = 0
	bottle.hide()
	bottle.queue_free()
	bottle = null

## Marks one island and a beach spot from a fixed serial. Returns false when no
## island ground is ready yet (the next bottle then comes sooner).
func reveal_treasure(seed_value: int) -> bool:
	var islands := _candidate_islands()
	if islands.is_empty():return false
	for offset in islands.size():
		var island := islands[(seed_value+offset)%islands.size()]
		var spot := find_spot(island,seed_value)
		if not spot.is_finite():continue
		var kind := seed_value%NAMES.size()
		treasure = {"island":str(island.name),"p":[spot.x,spot.y,spot.z],"kind":kind,"digs":0}
		_hinted = false
		_show_treasure()
		var label := str(island.get_meta("map_label",island.name))
		player.call("_hud_toast","MESSAGE IN A BOTTLE · \""+NOTES[kind]%label+"\" · CHECK THE MAP",7.0)
		return true
	return false

func treasure_island() -> Node3D:
	return island_named(str(treasure.get("island",""))) if has_treasure() else null

func treasure_spot() -> Vector3:
	if not has_treasure():return Vector3.INF
	var p: Array = treasure.p
	return Vector3(float(p[0]),float(p[1]),float(p[2]))

func _show_treasure() -> void:
	_clear_marker()
	var island := treasure_island()
	if island == null:return
	island.set_meta("treasure_marked",true)
	island.set_meta("treasure_label",chest_name(int(treasure.kind)))
	_marker = _stone_x()
	_marker.name = "TreasureStoneX"
	get_tree().current_scene.add_child(_marker)
	_marker.global_position = treasure_spot()

func _clear_marker() -> void:
	for island in get_tree().get_nodes_in_group("island"):
		if island.has_meta("treasure_marked"):island.remove_meta("treasure_marked")
		if island.has_meta("treasure_label"):island.remove_meta("treasure_label")
	if is_instance_valid(_marker):_marker.queue_free()
	_marker = null

func _stone_x() -> Node3D:
	var root := Node3D.new()
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(.43,.42,.39)
	stone.roughness = .95
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(.78,.16,.12)
	cloth.roughness = .85
	for arm in [PI*.25,-PI*.25]:
		for step in 5:
			var mesh := MeshInstance3D.new()
			var rock := SphereMesh.new()
			rock.radius = .13
			rock.height = .15
			rock.radial_segments = 7
			rock.rings = 3
			mesh.mesh = rock
			mesh.material_override = stone
			var along := (float(step)-2.0)*.27
			mesh.position = Vector3(cos(arm)*along,.04,sin(arm)*along)
			mesh.rotation.y = float(step)*1.3
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mesh)
	# A driftwood stake with a red rag makes the spot visible from the shore.
	var stake := MeshInstance3D.new()
	var pole := CylinderMesh.new()
	pole.top_radius = .025
	pole.bottom_radius = .035
	pole.height = 1.2
	pole.radial_segments = 6
	stake.mesh = pole
	stake.material_override = preload("res://scripts/object_materials.gd").make(0,Color(.45,.33,.2),.9)
	stake.position = Vector3(.55,.58,-.35)
	stake.rotation.z = .12
	root.add_child(stake)
	var rag := MeshInstance3D.new()
	var flag := BoxMesh.new()
	flag.size = Vector3(.32,.2,.015)
	rag.mesh = flag
	rag.material_override = cloth
	rag.position = Vector3(.72,1.06,-.35)
	root.add_child(rag)
	return root

# --------------------------------------------------------------------- digging
func near_spot(at: Vector3) -> bool:
	if not has_treasure() or not at.is_finite():return false
	var spot := treasure_spot()
	return Vector2(at.x-spot.x,at.z-spot.z).length()<=DIG_RADIUS and absf(at.y-spot.y)<2.0

## Called by SurvivalTools at the shovel's contact frame. True means the dig
## went into the treasure (no sand is added for that stroke).
func dig_at(at: Vector3) -> bool:
	if not _restored or not near_spot(at):return false
	var digs := int(treasure.get("digs",0))+1
	var kind := int(treasure.kind)
	if digs<DIGS_NEEDED:
		treasure.digs = digs
		player.call("_hud_toast","THE SHOVEL HITS WOOD · KEEP DIGGING %d/%d"%[digs,DIGS_NEEDED],2.5)
		player.call("_queue_save")
		return true
	if not Inventory.try_exchange({},REWARDS[kind]):
		treasure.digs = DIGS_NEEDED-1
		player.call("_hud_toast","BAG FULL · THE CHEST STAYS BURIED · MAKE ROOM FOR "+manifest(kind),4.5)
		return true
	for item in REWARDS[kind]:Inventory.notify_pickup(item,int(REWARDS[kind][item]))
	found += 1
	_open_chest(treasure_spot())
	treasure = {}
	_clear_marker()
	next_bottle = randf_range(240.0,420.0)
	player.call("_hud_toast","TREASURE FOUND · %s · %s"%[chest_name(kind).to_upper(),manifest(kind)],6.0)
	player.call("_queue_save")
	return true

func _open_chest(at: Vector3) -> void:
	if is_instance_valid(_chest):_chest.queue_free()
	_chest = Node3D.new()
	_chest.name = "UnearthedChest"
	var wood := preload("res://scripts/object_materials.gd").make(0,Color(.33,.20,.10),.9)
	var band := StandardMaterial3D.new()
	band.albedo_color = Color(.62,.50,.22)
	band.metallic = .7
	band.roughness = .45
	_box(_chest,Vector3(.8,.42,.52),Vector3(0,.18,0),wood)
	_box(_chest,Vector3(.84,.05,.56),Vector3(0,.05,0),band)
	var lid := Node3D.new()
	lid.position = Vector3(0,.39,-.26)
	lid.rotation.x = -1.1
	_chest.add_child(lid)
	_box(lid,Vector3(.8,.08,.52),Vector3(0,.04,.26),wood)
	_box(_chest,Vector3(.66,.06,.4),Vector3(0,.37,0),band)
	get_tree().current_scene.add_child(_chest)
	_chest.global_position = at
	_chest_age = 0.0

func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)

func objective() -> String:
	if not has_treasure():return ""
	var island := treasure_island()
	var label := str(island.get_meta("map_label",island.name)) if island != null else "an island"
	return "Buried %s on %s · dig at the stone X with a Shovel"%[chest_name(int(treasure.kind)),label]

# --------------------------------------------------------------------- frame
func _process(delta: float) -> void:
	if not _restored:return
	advance_open(delta)
	if is_instance_valid(_chest):
		_chest_age += delta
		if _chest_age>45.0:_chest.queue_free();_chest = null
	if _blocked():return
	if has_treasure():
		if not is_instance_valid(_marker) and treasure_island() != null:_show_treasure()
		var spot := treasure_spot()
		if not _hinted and player.global_position.distance_to(spot)<=NEAR_HINT:
			_hinted = true
			player.call("_hud_toast","TREASURE NEARBY · FIND THE STONE X AND DIG WITH A SHOVEL",4.5)
		return
	if is_instance_valid(bottle):
		# A bottle that drifts far out of reach is lost; another one comes later.
		if player.global_position.distance_to(bottle.global_position)>160.0:
			_discard_bottle()
			next_bottle = 90.0
		return
	next_bottle = maxf(0.0,next_bottle-minf(delta,.5))
	if next_bottle<=0.0 and not spawn_bottle():next_bottle = 20.0

# ----------------------------------------------------------------- save data
func save_state() -> Dictionary:
	if not _restored:
		var loaded: Variant = Inventory.loaded_meta.get("treasure_hunt",{})
		return loaded.duplicate(true) if loaded is Dictionary else {}
	return {"next_bottle":next_bottle,"serial":serial,"found":found,"treasure":treasure.duplicate(true)}

static func _number(value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	return clampf(float(value),minimum,maximum) if (value is int or value is float) and is_finite(float(value)) else fallback

func restore_state(data: Variant) -> void:
	cancel()
	_discard_bottle()
	_clear_marker()
	next_bottle = FIRST_BOTTLE;serial = 0;found = 0;treasure = {}
	if not data is Dictionary:return
	next_bottle = _number(data.get("next_bottle"),FIRST_BOTTLE,0.0,600.0)
	serial = int(_number(data.get("serial"),0,0,1000000))
	found = int(_number(data.get("found"),0,0,1000000))
	var saved: Variant = data.get("treasure",{})
	if not saved is Dictionary or saved.is_empty():return
	if not saved.get("island") is String or not saved.get("p") is Array or saved.p.size()!=3:return
	for coordinate in saved.p:
		if not (coordinate is int or coordinate is float) or not is_finite(float(coordinate)) or absf(float(coordinate))>200000:return
	var kind: Variant = saved.get("kind")
	if not (kind is int or kind is float) or not is_finite(float(kind)) or float(kind)!=floorf(float(kind)) or float(kind)<0 or float(kind)>=NAMES.size():return
	if island_named(saved.island) == null:return
	treasure = {"island":str(saved.island),"p":[float(saved.p[0]),float(saved.p[1]),float(saved.p[2])],"kind":int(kind),
		"digs":int(_number(saved.get("digs"),0,0,DIGS_NEEDED-1))}
	_show_treasure()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:cancel()

func _exit_tree() -> void:
	if is_instance_valid(bottle):bottle.queue_free()
	if is_instance_valid(_marker):_marker.queue_free()
	if is_instance_valid(_chest):_chest.queue_free()
