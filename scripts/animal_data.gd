extends RefCounted
## One table of toughness and movement for every animal, plus the shared checks
## they all need (titans, campfires) so no animal scans the tree on its own.

## health: damage it takes. power: strong suit-power hits needed to kill it.
## Speeds in m/s, turn in radians per second, stride = metres per full leg cycle.
const TABLE:={
	"Boar":{"lift":.07,"health":60.0,"power":2,"walk":.75,"run":2.8,"accel":3.2,"turn":2.4,"stride":.5,"run_stride":.95,"leash":22.0,"roam":10.0,"clip":.7},
	"Crocodile":{"lift":.05,"health":90.0,"power":2,"walk":.6,"run":3.2,"accel":2.6,"turn":1.7,"stride":.55,"run_stride":.85,"leash":20.0,"roam":9.0,"clip":.6},
	"Crab":{"lift":.025,"health":30.0,"power":1,"walk":.3,"run":.9,"accel":4.0,"turn":4.0,"stride":.1,"run_stride":.14,"leash":7.0,"roam":4.5,"clip":.45},
	"Turtle":{"lift":.02,"health":30.0,"power":1,"walk":.18,"run":.4,"accel":.7,"turn":1.1,"stride":.22,"run_stride":.3,"leash":7.0,"roam":5.0,"clip":.2},
	"Fish":{"health":20.0,"power":1},
	"Grouper":{"health":40.0,"power":2},
	"Ray":{"health":30.0,"power":1},
	"Octopus":{"health":30.0,"power":1},
	"Shark":{"health":70.0,"power":2},
	"Eel":{"health":40.0,"power":1},
	"Angler":{"health":80.0,"power":2},
}
const CROC_BOAT_LEASH:=35.0
## A power hit at least this strong is a "strong" one; weaker ones add up as usual.
const STRONG_POWER:=15.0
const TITAN_RANGE:=90.0

static var _titans: Array=[]
static var _fires: Array=[]
static var _scanned:=-10000

static func health(species: String) -> float:return float(TABLE.get(species,TABLE.Crab).health)

## Damage one suit-power hit does: an ordinary animal dies in one strong hit,
## a big one in two, however large the number passed in is.
static func power_damage(species: String,amount: float) -> float:
	if amount<STRONG_POWER:return amount
	var row: Dictionary=TABLE.get(species,TABLE.Crab)
	return ceilf(float(row.health)/float(row.power))

static func _scan(tree: SceneTree) -> void:
	var now:=Time.get_ticks_msec()
	if now-_scanned<400:return
	_scanned=now;_titans=tree.get_nodes_in_group("titan");_fires=tree.get_nodes_in_group("campfire")

## Call after spawning a titan or fire when the next check must see it at once.
static func forget() -> void:_scanned=-10000

static func titan_near(tree: SceneTree,at: Vector3) -> Node3D:
	_scan(tree)
	for giant in _titans:
		if is_instance_valid(giant) and giant.is_inside_tree() and giant.is_in_group("titan") and (giant as Node3D).global_position.distance_squared_to(at)<TITAN_RANGE*TITAN_RANGE:return giant
	return null

static func fire_near(tree: SceneTree,at: Vector3,radius: float=6.0) -> Node3D:
	_scan(tree)
	for fire in _fires:
		if is_instance_valid(fire) and fire.is_inside_tree() and fire.burning and (fire as Node3D).global_position.distance_squared_to(at)<radius*radius:return fire
	return null

static func heading_of(direction: Vector3) -> float:return atan2(-direction.x,-direction.z)
static func forward_of(heading: float) -> Vector3:return Vector3(-sin(heading),0,-cos(heading))
