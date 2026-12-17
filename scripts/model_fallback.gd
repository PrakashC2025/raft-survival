extends RefCounted
## Some owner-prepared models are kept out of Git by `.gitignore` (models/*.glb).
## A fresh clone must still run, so each optional model falls back to a small
## original low-poly model built with Sculta (sources in tools/sculta/).
const FALLBACKS := {
	"res://models/tomato_plant.glb": "res://models/lowpoly/tomato_plant_lowpoly.glb",
	"res://models/potato_plant.glb": "res://models/lowpoly/potato_plant_lowpoly.glb",
	"res://models/hunting_crocodile.glb": "res://models/lowpoly/crocodile_lowpoly.glb",
	"res://models/hunting_boar.glb": "res://models/wild_boar.glb",
}
static var _cache := {}

static func has(path: String) -> bool:
	return ResourceLoader.exists(path)

## Returns the owner's model when present, otherwise its packaged fallback.
static func resolve(path: String) -> String:
	if ResourceLoader.exists(path):
		return path
	return str(FALLBACKS.get(path, ""))

static func scene(path: String) -> PackedScene:
	if _cache.has(path):
		return _cache[path]
	var chosen := resolve(path)
	var packed: PackedScene = load(chosen) as PackedScene if chosen != "" else null
	_cache[path] = packed
	return packed
