extends "res://scripts/seagrass_near.gd"
## What grows and lies between the meadows, close to the diver: low turf, sea
## lettuce, ferns, red weed, grit. Same fixed world grid as the seagrass, so
## nothing moves when the diver does.
const KINDS := ["Grass", "SeaFern", "SeaLettuce", "RedAlgae"]
const SHARE := [.50, .74, .93, 1.0]
var kind := 0

func _ready() -> void:
	super()
	name = "NearGrowth" + KINDS[kind]
	multimesh.mesh = REEF.mesh(KINDS[kind])

func refill(at: Vector2) -> int:
	_built_at = at
	var limit: int = int(TUFTS[GameSettings.quality] * [.62, .22, .20, .16][kind])
	var placed := 0
	if _offsets.is_empty(): super(at)
	var centre := Vector2i(roundi(at.x / CELL), roundi(at.y / CELL))
	for offset in _offsets:
		if placed >= limit: break
		var cell := centre + offset
		var mixed := absi((cell.x * 83492791) ^ (cell.y * 50331653))
		var pick := float(mixed % 997) / 997.0
		if pick > SHARE[kind] or (kind > 0 and pick <= SHARE[kind - 1]): continue
		var r1 := float((mixed >> 9) % 1000) / 1000.0
		var r2 := float((mixed >> 17) % 1000) / 1000.0
		var point := (Vector2(cell) + Vector2(r1, r2)) * CELL
		# Growth lies in drifts, with clean sand between them.
		var drift := sin(point.x * .9 + sin(point.y * .7) * 1.6) * sin(point.y * .8 - sin(point.x * .6)) + .55 * sin(point.x * .23 + point.y * .17)
		if drift < r1 * .8 - .85 or TERRAIN.meadow_at(point) > .75: continue
		var height := TERRAIN.surface_height(point)
		if height < -58.0: continue
		var size := lerpf(.8, 1.7, r2) * (1.25 if kind == 0 else 1.0)
		multimesh.set_instance_transform(placed, Transform3D(Basis(Vector3.UP, r1 * TAU).scaled(Vector3(size, size * lerpf(.7, 1.1, r1), size)), Vector3(point.x, height - .01, point.y)))
		multimesh.set_instance_color(placed, Color(lerpf(.72, 1.0, r2), lerpf(.80, 1.0, r1), lerpf(.6, .9, r2)))
		placed += 1
	multimesh.visible_instance_count = placed
	return placed
