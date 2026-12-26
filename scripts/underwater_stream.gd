extends Node3D
## Small deterministic tiles with shared geometry/materials and bounded physics.
const TERRAIN := preload("res://scripts/underwater_terrain.gd")
const REEF := preload("res://scripts/underwater_reef_visual.gd")
const BUDGET := preload("res://scripts/frame_work_budget.gd")
const LOOT := preload("res://scripts/underwater_loot.gd")
var world: Node3D
var ground: StaticBody3D
var chunks: Dictionary = {}
var _pending: Array[Vector2i] = []
var _centre := Vector2i(99999,99999)
var _radius := 1
var _active_quality := -1
var _busy := false
var _refresh := 0.0
var _coral: ShaderMaterial
var _colony: ShaderMaterial
var _head: ShaderMaterial
## Colonies built by tools/modelling/reef.py, and the tints they grow in.
const COLONIES := ["Sponge","BranchCoral","FanCoral","BrainCoral","TableCoral","LeafCoral"]
const PIGMENT := {
	"Sponge":[Color(.72,.55,.27),Color(.50,.38,.46),Color(.66,.38,.28),Color(.66,.61,.42)],
	"BranchCoral":[Color(.72,.57,.39),Color(.52,.52,.66),Color(.72,.52,.50),Color(.55,.62,.42)],
	"FanCoral":[Color(.56,.29,.36),Color(.70,.46,.28),Color(.47,.35,.52),Color(.68,.60,.38)],
	"BrainCoral":[Color(.70,.66,.46),Color(.54,.65,.46),Color(.70,.57,.42)],
	"TableCoral":[Color(.68,.57,.42),Color(.56,.60,.46),Color(.62,.52,.44)],
	"LeafCoral":[Color(.70,.58,.42),Color(.56,.60,.44),Color(.66,.50,.44)]}
var _plants: ShaderMaterial
var _kelp: ShaderMaterial
var _algae: ShaderMaterial
var _seagrass: ShaderMaterial
var _far: ShaderMaterial
var _player: Node3D
## Seagrass tufts per 48 m tile by quality (Auto, Low, Medium, High, Ultra);
## each tuft is 54 triangles (nine leaves). Owner (2026-12-22) asked for fuller
## underwater grass, so meadows are about twice as dense as before.
const SEAGRASS_PER_TILE := [200,120,230,330,420]
const SEAGRASS_CLUMP := 12

func _ready() -> void:
	_player=get_tree().get_first_node_in_group("player") as Node3D
	_coral=ShaderMaterial.new();_coral.shader=preload("res://shaders/underwater_organism.gdshader")
	_colony=reef_material(0.0);_head=reef_material(1.0)
	_plants=world._kelp_material
	_kelp=_plants.duplicate() as ShaderMaterial
	_kelp.set_shader_parameter("leaf_colour",Color(.64,.61,.31))
	_algae=_plants.duplicate() as ShaderMaterial;_algae.set_shader_parameter("leaf_colour",Color(.50,.20,.17))
	_seagrass=_plants.duplicate() as ShaderMaterial;_seagrass.set_shader_parameter("leaf_colour",Color(.56,.86,.32))
	_far=world.get_node("OceanSandFloor").material_override
	GameSettings.changed.connect(_quality_changed)
	_quality_changed()

static func reef_material(stone: float) -> ShaderMaterial:
	var made := ShaderMaterial.new();made.shader=preload("res://shaders/reef_coral.gdshader")
	made.set_shader_parameter("stone",stone)
	made.set_shader_parameter("stone_height",preload("res://textures/island/rock_height.png"))
	made.set_shader_parameter("stone_normal",preload("res://textures/island/rock_nor_gl.jpg"));made.set_shader_parameter("stone_colour",preload("res://textures/island/rock_diff.jpg"))
	return made

func _quality_changed() -> void:
	if _active_quality!=GameSettings.quality:
		_active_quality=GameSettings.quality
		for chunk in chunks.values():
			var shape: CollisionShape3D=chunk.get_meta("collision") if chunk.has_meta("collision") else null
			if is_instance_valid(shape):shape.queue_free()
			chunk.queue_free()
		chunks.clear();_pending.clear()
	_radius=[1,1,2,2,3][GameSettings.quality]
	_centre=Vector2i(99999,99999)
	_refresh=1.0

## Nobody sees the sea bed from the air, and a fast flight would build and throw
## away a tile every second, just while the next island comes into view. It is
## built when the flight slows down or comes near the water.
func _passing_over() -> bool:
	var suit:=_player.get_node_or_null("ExoSuit")
	if suit==null or not suit.flying or _player.global_position.y<4.0:return false
	var speed: Vector3=_player.velocity;speed.y=0.0
	return speed.length()>7.0

func _process(delta: float) -> void:
	_refresh+=delta
	_show_life()
	if _refresh>=.2 and is_instance_valid(_player):
		_refresh=0
		if not _passing_over():request_position(Vector2(_player.global_position.x,_player.global_position.z))
	if not _busy and not _pending.is_empty() and not _passing_over():
		_busy=true;call_deferred("_build_next")

## The sea is opaque from above, so the reef under it is never seen from land,
## the raft or the air, yet it was more than half of all triangles drawn there.
## It is drawn only while the eye is near or under the surface.
var _life_shown := true
func _show_life() -> void:
	var camera := get_viewport().get_camera_3d()
	var sea := get_tree().get_first_node_in_group("ocean")
	if camera==null or sea==null:return
	var over := camera.global_position.y-float(sea.call("get_height",camera.global_position))
	var show := over<(1.8 if _life_shown else 1.4)
	if show==_life_shown:return
	_life_shown=show
	for chunk: Node3D in chunks.values():
		for part in chunk.get_children():
			if part is MultiMeshInstance3D:part.visible=show
	for accent: Node3D in world._accents:accent.visible=show

func request_position(point: Vector2) -> void:
	var centre := Vector2i(floori(point.x/TERRAIN.TILE),floori(point.y/TERRAIN.TILE))
	if centre==_centre:return
	_centre=centre;_far.set_shader_parameter("stream_cut",0.0);_pending.clear()
	var wanted: Array[Vector2i]=[]
	for z in range(-_radius,_radius+1):
		for x in range(-_radius,_radius+1):
			var tile := centre+Vector2i(x,z)
			if absi(tile.x)>43 or absi(tile.y)>43:continue
			wanted.append(tile)
			if not chunks.has(tile):_pending.append(tile)
	for tile in chunks.keys():
		if tile in wanted:continue
		var chunk: Node3D=chunks[tile]
		var collision: CollisionShape3D=chunk.get_meta("collision") if chunk.has_meta("collision") else null
		if is_instance_valid(collision):collision.queue_free()
		chunk.queue_free();chunks.erase(tile)
	_pending.sort_custom(func(a: Vector2i,b: Vector2i):return Vector2(a-centre).length_squared()<Vector2(b-centre).length_squared())

func ready_at(point: Vector2) -> bool:
	var tile := Vector2i(floori(point.x/TERRAIN.TILE),floori(point.y/TERRAIN.TILE))
	return chunks.has(tile) and bool(chunks[tile].get_meta("complete",false))

func _build_next() -> void:
	if _pending.is_empty():_busy=false;return
	var tile: Vector2i = _pending.pop_front()
	var chunk := Node3D.new();chunk.name="ReefTile_%d_%d"%[tile.x,tile.y]
	chunk.position=Vector3(tile.x*TERRAIN.TILE,0,tile.y*TERRAIN.TILE);add_child(chunk)
	chunk.set_meta("collision",null);chunk.set_meta("complete",false);chunks[tile]=chunk
	var mesh := await TERRAIN.mesh_at_incremental(tile,get_tree())
	if not is_instance_valid(chunk) or chunk.is_queued_for_deletion():_busy=false;return
	var floor_visual := MeshInstance3D.new();floor_visual.name="SandDetail";floor_visual.mesh=mesh
	floor_visual.material_override=world._ground_material;floor_visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;chunk.add_child(floor_visual)
	if not is_inside_tree(): _busy=false;return
	await get_tree().process_frame
	if not is_instance_valid(chunk) or chunk.is_queued_for_deletion():_busy=false;return
	var collision := CollisionShape3D.new();collision.shape=mesh.get_meta("solid");mesh.remove_meta("solid");collision.position=chunk.position;ground.add_child(collision)
	chunk.set_meta("collision",collision);chunk.set_meta("complete",false);chunks[tile]=chunk
	if not is_inside_tree(): _busy=false;return
	await get_tree().process_frame
	if not is_instance_valid(chunk) or chunk.is_queued_for_deletion():_busy=false;return
	var rng := RandomNumberGenerator.new();rng.seed=tile.x*73856093^tile.y*19349663^68127
	var budget: int = [28,20,40,52,64][GameSettings.quality]
	var reef_tile := (Vector2(tile)+Vector2.ONE*.5)*TERRAIN.TILE-Vector2(140,80)
	# Twelve shared batches per tile; denser plants retain GPU sway and no AI.
	# Reef heads come first: everything that needs hard ground gathers round them.
	var heads: Array[Vector3]=[]
	var solid := StaticBody3D.new();solid.name="ReefHeads";solid.set_meta("surface","stone");chunk.add_child(solid)
	for kind in ["ReefHeadA","ReefHeadB","Seagrass","Grass","Kelp","RibbonWeed","RedAlgae","SeaLettuce","SeaFern","Anemone","Sponge","BranchCoral","FanCoral","BrainCoral","TableCoral","LeafCoral","Urchin","Shell","Rock"]:
		var count: int = budget*4 if kind=="Grass" else (budget*2 if kind=="RibbonWeed" else (maxi(6,floori(float(budget)/2)) if kind=="Kelp" else (8 if kind in ["Rock","RedAlgae"] else 4)))
		if kind=="Seagrass":count=SEAGRASS_PER_TILE[GameSettings.quality]
		var head: bool=kind.begins_with("ReefHead")
		var gathers: bool=kind in COLONIES or kind in ["Anemone","RedAlgae","SeaLettuce","SeaFern","Urchin"]
		if head:count=[7,4,9,11,14][GameSettings.quality]+(4 if reef_tile.length_squared()<14400 else 0)
		elif kind in COLONIES:count=[10,6,13,16,20][GameSettings.quality]
		elif gathers and kind!="Urchin":count=floori(budget*(.4 if kind=="Anemone" else 1.5))
		if reef_tile.length_squared()<14400:
			if kind=="Grass":count*=2
			elif kind=="Kelp":count*=2
		var batch := MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.use_colors=true
		batch.mesh=preload("res://scripts/sculpted_rocks.gd").boulder(tile.x*3+tile.y) if kind=="Rock" else REEF.mesh(kind)
		batch.instance_count=count
		var placed := 0
		var tries := count*3 if kind=="Seagrass" else count
		var clump_at := Vector2.INF
		for index in tries:
			if placed>=count:break
			var local := Vector2(rng.randf_range(1,47),rng.randf_range(1,47));var point := Vector2(chunk.position.x,chunk.position.z)+local
			# Seagrass grows in dense clumps inside meadows (same pattern that
			# tints the sand): every tuft after the first in a clump sits
			# within about a metre and a half of the clump's first tuft.
			if kind=="Seagrass":
				if placed%SEAGRASS_CLUMP!=0 and clump_at!=Vector2.INF:
					local=(clump_at+Vector2(rng.randfn(0,.8),rng.randfn(0,.8))).clamp(Vector2.ONE,Vector2.ONE*47)
					point=Vector2(chunk.position.x,chunk.position.z)+local
				elif rng.randf()>TERRAIN.meadow_at(point):continue
				else:clump_at=local
			elif head and not heads.is_empty() and index%3!=0:
				var beside: Vector3=heads[-1]
				local=(Vector2(beside.x,beside.y)+Vector2.from_angle(rng.randf()*TAU)*(beside.z+rng.randf_range(.4,1.8))).clamp(Vector2.ONE*2,Vector2.ONE*46);point=Vector2(chunk.position.x,chunk.position.z)+local
			elif gathers and not heads.is_empty() and index%5!=0:
				# At the foot of a reef head, thinning out over the sand.
				var home: Vector3=heads[index%heads.size()]
				var away := Vector2.from_angle(rng.randf()*TAU)*(home.z+absf(rng.randfn(0,1.25)))
				local=(Vector2(home.x,home.y)+away).clamp(Vector2.ONE,Vector2.ONE*47);point=Vector2(chunk.position.x,chunk.position.z)+local
			var channel := point.x-140-sin((point.y-80)*.035)*9
			var at_reef := point.distance_squared_to(Vector2(140,80))<8100
			if at_reef and absf(channel)<4.0 and kind!="Shell":continue
			var h := TERRAIN.surface_height(point)
			if h < -58 and kind in ["Seagrass","Kelp","Grass","RibbonWeed","RedAlgae","SeaLettuce","SeaFern","Anemone","Sponge","FanCoral","TableCoral","LeafCoral"]:continue
			var scale_value := rng.randf_range(.65,1.45)
			var size := Vector3.ONE*scale_value
			if kind=="Rock":size=Vector3(rng.randf_range(.8,3.8),rng.randf_range(.7,2.8),rng.randf_range(.8,3.0))
			if kind=="Kelp":size=Vector3(scale_value,rng.randf_range(.65,1.55),scale_value)
			if kind=="Seagrass":size=Vector3(scale_value*1.3,rng.randf_range(.9,1.7),scale_value*1.3)
			if head:size=Vector3.ONE*rng.randf_range(.75,1.7)*Vector3(1,rng.randf_range(.8,1.15),1)
			elif kind in COLONIES:size*=1.15
			var at := Vector3(local.x,h+(size.y*.15 if kind=="Rock" else (-.12*size.y if head else -.025)),local.y)
			var spin := Basis(Vector3.UP,rng.randf()*TAU)
			if kind in COLONIES:spin=Basis(Vector3(rng.randfn(0,1),0,rng.randfn(0,1)).normalized(),rng.randf()*.22)*spin
			batch.set_instance_transform(placed,Transform3D(spin.scaled(size),at))
			var tint := Color(rng.randf_range(.75,1),rng.randf_range(.85,1),rng.randf_range(.72,1))
			if PIGMENT.has(kind):
				var row: Array=PIGMENT[kind];tint=(row[rng.randi()%row.size()] as Color).lerp(tint,.18).srgb_to_linear()*1.35
			batch.set_instance_color(placed,tint)
			if head:
				heads.append(Vector3(local.x,local.y,size.x*1.12))
				var body := CollisionShape3D.new();var ball := SphereShape3D.new();ball.radius=size.x*1.02;body.shape=ball;body.position=at+Vector3.UP*size.y*.22;solid.add_child(body)
			placed+=1
			if BUDGET.exhausted(1,&"reef_stream",24,1500):
				if not is_inside_tree(): _busy=false;return
				await get_tree().process_frame
				if not is_instance_valid(chunk) or chunk.is_queued_for_deletion():_busy=false;return
		batch.visible_instance_count=placed
		var draw := MultiMeshInstance3D.new();draw.name=kind+"Batch";draw.multimesh=batch
		draw.material_override=world._ruin_material if kind=="Rock" else (_kelp if kind=="Kelp" else (_seagrass if kind=="Seagrass" else (_algae if kind=="RedAlgae" else (_plants if kind in ["Grass","RibbonWeed","SeaLettuce","SeaFern"] else (_head if head else (_colony if kind in COLONIES else _coral))))))
		draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;draw.visible=_life_shown
		draw.visibility_range_end=110 if kind in ["Rock","Kelp"] or head else 60 if kind in COLONIES else 42 if kind in ["SeaLettuce","SeaFern","Anemone","Urchin","Shell","Grass"] else (55 if GameSettings.quality==1 else 85)
		chunk.add_child(draw)
		if BUDGET.exhausted(16,&"reef_stream",32,2000):
			if not is_inside_tree(): _busy=false;return
			await get_tree().process_frame
			if not is_instance_valid(chunk) or chunk.is_queued_for_deletion():_busy=false;return
	_make_loot(chunk,tile,rng)
	chunk.set_meta("complete",true);_busy=false
	if _pending.is_empty():
		var middle := (Vector2(_centre)+Vector2.ONE*.5)*TERRAIN.TILE
		var edge := (_radius+.5)*TERRAIN.TILE
		_far.set_shader_parameter("stream_center",middle);_far.set_shader_parameter("stream_cut",edge-26.0)
		var rim := Vector4(middle.x,middle.y,edge-24.0,edge-2.0)
		for shared: ShaderMaterial in [world._ground_material,_plants,_kelp,_algae,_seagrass,_coral,_colony,_head]:shared.set_shader_parameter("rim",rim)

func _make_loot(chunk: Node3D, tile: Vector2i, rng: RandomNumberGenerator) -> void:
	var selector := posmod(tile.x*31+tile.y*17,7)
	var kinds := ["Sponge","Driftwood","Scrap","Shell","Container","Scrap","Rock"]
	var rewards := [{"Sponge":2},{"Wood":3},{"Metal":2},{"Stone":2},{"Wire":1,"Screw":2,"Metal":2},{"Plastic":2},{"Stone":3}]
	var loot := LOOT.new();loot.name="Gatherable";loot.resource_id="reef:%d:%d"%[tile.x,tile.y]
	loot.rewards=rewards[selector];loot.caption="SEARCH SUNKEN BOX" if selector==4 else "COLLECT "+str(loot.rewards.keys()[0]).to_upper()
	if posmod(tile.x*67+tile.y*37,23)==0:
		selector=4;loot.rewards={"Motor":1,"Battery":1,"Wire":2};loot.caption="SEARCH RARE SALVAGE CASE"
	loot.owner_world=world
	var point := Vector2(chunk.position.x,chunk.position.z)+Vector2(rng.randf_range(5,43),rng.randf_range(5,43))
	loot.position=Vector3(point.x-chunk.position.x,TERRAIN.surface_height(point),point.y-chunk.position.z)
	var draw := MeshInstance3D.new();draw.name="Salvage";draw.mesh=preload("res://scripts/sculpted_rocks.gd").boulder(0) if selector==6 else REEF.mesh(kinds[selector]);draw.material_override=world._ruin_material if selector==6 else _coral
	if selector==6:draw.scale=Vector3(.4,.3,.4)
	draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;loot.add_child(draw)
	var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size=Vector3(1,.8,1);shape.shape=box;shape.position.y=.35;loot.add_child(shape)
	chunk.add_child(loot)

func update_light(daylight: float) -> void:
	for lit: ShaderMaterial in [_colony,_head,_seagrass]:lit.set_shader_parameter("daylight",daylight)
	_coral.set_shader_parameter("daylight",daylight);_kelp.set_shader_parameter("daylight",daylight);_algae.set_shader_parameter("daylight",daylight)

func _exit_tree() -> void:
	# Collision shapes live on the shared collectible floor, not their tile node.
	for chunk in chunks.values():
		var shape: CollisionShape3D=chunk.get_meta("collision") if chunk.has_meta("collision") else null
		if is_instance_valid(shape):shape.queue_free()
