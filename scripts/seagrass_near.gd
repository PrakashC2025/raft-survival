extends MultiMeshInstance3D
## A dense seagrass carpet in the meadows around the diver only. The tiled reef
## stream spreads tufts across the whole sea floor and can't be dense
## everywhere on a phone, so this one batch packs extra tufts into the meadows
## within about 14 m, where the diver can actually see them. Tufts sit on a
## fixed world grid (each cell's spot comes from its coordinates), so moving
## doesn't make the grass swim; the batch is refilled after the diver has
## moved about 3.5 m, at most twice a second.
const TERRAIN := preload("res://scripts/underwater_terrain.gd")
const REEF := preload("res://scripts/underwater_reef_visual.gd")
const RADIUS := 14.0
const CELL := .72
## Tufts by quality (Auto, Low, Medium, High, Ultra); 54 triangles each.
const TUFTS := [480, 300, 560, 760, 950]
var _player: Node3D
var _built_at := Vector2.INF
var _tick := 0.0
static var _offsets: Array[Vector2i] = []

func _ready() -> void:
	name = "NearSeagrass"
	_player = get_tree().get_first_node_in_group("player") as Node3D
	var batch := MultiMesh.new(); batch.transform_format = MultiMesh.TRANSFORM_3D; batch.use_colors = true
	batch.mesh = REEF.mesh("Seagrass"); batch.instance_count = TUFTS.max(); batch.visible_instance_count = 0
	multimesh = batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true; global_transform = Transform3D.IDENTITY

func _process(delta: float) -> void:
	_tick += delta
	if _tick < .5 or _player == null: return
	_tick = 0.0
	var at := Vector2(_player.global_position.x, _player.global_position.z)
	var under: bool = _player.global_position.y < -1.0
	visible = under
	if not under or at.distance_to(_built_at) < 3.5: return
	refill(at)

func refill(at: Vector2) -> int:
	_built_at = at
	var limit: int = TUFTS[GameSettings.quality]
	var placed := 0
	if _offsets.is_empty():
		# Grid cells nearest first, so a full batch still surrounds the diver.
		var cells := int(RADIUS / CELL)
		for gx in range(-cells, cells + 1):
			for gz in range(-cells, cells + 1):
				if Vector2(gx, gz).length() * CELL <= RADIUS: _offsets.append(Vector2i(gx, gz))
		_offsets.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	var centre := Vector2i(roundi(at.x / CELL), roundi(at.y / CELL))
	for offset in _offsets:
		if placed >= limit: break
		var cell := centre + offset
		var cell_hash := absi((cell.x * 73856093) ^ (cell.y * 19349663))
		var r1 := float(cell_hash % 1000) / 1000.0
		var r2 := float((cell_hash >> 10) % 1000) / 1000.0
		var r3 := float((cell_hash >> 20) % 1000) / 1000.0
		var point := (Vector2(cell) + Vector2(r1, r2) * .9) * CELL
		# Dense in the middle of a meadow, thinning to bare sand at its edge.
		if r3 > TERRAIN.meadow_at(point) * 1.15: continue
		var height := TERRAIN.surface_height(point)
		if height < -58.0: continue
		var size := lerpf(.7, 1.35, r2)
		var turn := Basis(Vector3.UP, r1 * TAU).scaled(Vector3(size * 1.2, lerpf(.55, 1.1, r3), size * 1.2))
		multimesh.set_instance_transform(placed, Transform3D(turn, Vector3(point.x, height - .025, point.y)))
		multimesh.set_instance_color(placed, Color(lerpf(.78, 1.0, r2), lerpf(.86, 1.0, r1), lerpf(.74, 1.0, r3)))
		placed += 1
	multimesh.visible_instance_count = placed
	return placed
