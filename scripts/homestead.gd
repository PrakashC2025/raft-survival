extends Node3D
## One place the survivor has built on an island. Everything placed there is a
## child of "BuiltPieces" in this node's own level 2 m grid, exactly like the
## raft's pieces, so saves, stair openings and editing share one format.
## kind: "house" (grid with floors), "yard" (loose things standing on the
## ground) or "bunker" (rooms under the ground, entered through a hatch).
const FLOORS := ["Foundation","ModernFloor"]
const WALLS := ["Wall","HalfWall","Door","Window","ModernWall","GlassWall","ModernDoor"]
const ROOFS := ["Roof","ModernRoof"]
const FLIGHTS := ["Stairs","ModernStairs"]
const FLOOR_TOP := 0.15
const ROOF_TOP := 0.075
const CELL := 2.0
var kind := "house"
var island: Node3D
var pieces: Node3D
## Bunkers only: where the hatch stands on the island, in world space.
var hatch_at := Vector3.ZERO
var _frame := -1
var _map := {}

func setup(kind_name: String, on: Node3D, place: Transform3D) -> void:
	kind = kind_name
	island = on
	name = "%s_%d" % [kind_name.capitalize(),get_instance_id()]
	on.add_child(self)
	# The island may itself be scaled; buildings are always true metres.
	global_transform = place
	add_to_group("homestead")
	pieces = Node3D.new()
	pieces.name = "BuiltPieces"
	add_child(pieces)

static func kind_of(piece: Node) -> String:
	var label := str(piece.name)
	return label.get_slice("_",0)

func cell_of(local: Vector3) -> Vector2i:
	return Vector2i(roundi(local.x/CELL),roundi(local.z/CELL))

func living(skip: Node = null) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for piece in pieces.get_children():
		if piece is Node3D and piece != skip and not piece.is_queued_for_deletion(): result.append(piece)
	return result

func has_floor() -> bool:
	for piece in living():
		if kind_of(piece) in FLOORS: return true
	return false

## What stands where: decks [cell,top], walls [edge,base,top], roofs [cell,y].
func layout(skip: Node = null) -> Dictionary:
	var stamp := hash([Engine.get_process_frames(),pieces.get_child_count(),skip])
	if stamp == _frame: return _map
	_frame = stamp
	_map = {"decks":{},"walls":{},"roofs":{},"flights":[]}
	for piece in living(skip):
		var label := kind_of(piece)
		var at := piece.position
		if label in FLOORS:
			_deck(cell_of(at),at.y+FLOOR_TOP,piece)
		elif label in ROOFS:
			_deck(cell_of(at),at.y+ROOF_TOP,piece)
			_map.roofs[Vector3i(roundi(at.x/CELL),roundi(at.y*4.0),roundi(at.z/CELL))] = piece
		elif label in WALLS:
			var half := .625 if label == "HalfWall" else 1.25
			_map.walls[_edge_key(at,at.y-half)] = {"piece":piece,"base":at.y-half,"top":at.y+half,"at":at}
		elif label in FLIGHTS:
			_map.flights.append(piece)
	return _map

func _deck(cell: Vector2i,top: float,piece: Node3D) -> void:
	if not _map.decks.has(cell): _map.decks[cell] = []
	_map.decks[cell].append({"top":top,"piece":piece})

static func _edge_key(at: Vector3,base: float) -> Vector3i:
	return Vector3i(roundi(at.x),roundi(base*4.0),roundi(at.z))

func wall_at(at: Vector3,base: float) -> Dictionary:
	return _map.walls.get(_edge_key(at,base),{})

func deck_near(cell: Vector2i,height: float,tolerance: float = .3) -> Dictionary:
	for deck in _map.decks.get(cell,[]):
		if absf(float(deck.top)-height) < tolerance: return deck
	return {}
