extends RefCounted
## Scan-like boulders and crags (models/rocks, built by tools/modelling/rocks.py).
## Looks only: collision keeps using the plain shapes it always had.
const MODELS := preload("res://models/rocks/rocks.glb")
static var _meshes: Dictionary = {}

static func _load() -> void:
	var root := MODELS.instantiate()
	for part in root.find_children("*","MeshInstance3D",true,false): _meshes[str(part.name)] = (part as MeshInstance3D).mesh
	root.free()

static func boulder(pick: int) -> Mesh:
	if _meshes.is_empty(): _load()
	return _meshes[["BoulderA","BoulderB","BoulderC"][posmod(pick,3)]]

static func crag(pick: int) -> Mesh:
	if _meshes.is_empty(): _load()
	return _meshes[["CragA","CragB"][posmod(pick,2)]]
