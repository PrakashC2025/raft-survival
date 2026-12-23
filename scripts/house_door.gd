extends StaticBody3D
## Glass door in a dark frame. It slides behind the fixed pane and back.
const HOUSE := preload("res://scripts/house_piece.gd")
const OPEN_SHIFT := 1.28
var is_open := false
var _slide := 0.0
var _speed := 0.0
var _wait := 0.0
@onready var _leaf: Node3D = $LeafBody

func _ready() -> void:
	add_to_group("build_surface")
	HOUSE.show_mesh(self,HOUSE.merged("ModernDoorFrame",[
		[Vector3(.30,2.15,.18),Vector3(-.85,-.175,0),HOUSE.WHITE,HOUSE.PLASTER_FINISH],
		[Vector3(.30,2.15,.18),Vector3(.85,-.175,0),HOUSE.WHITE,HOUSE.PLASTER_FINISH],
		[Vector3(2.0,.35,.18),Vector3(0,1.075,0),HOUSE.WHITE,HOUSE.PLASTER_FINISH],
		[Vector3(.05,2.15,.20),Vector3(-.685,-.175,0),HOUSE.DARK,HOUSE.METAL_FINISH],
		[Vector3(.05,2.15,.20),Vector3(.685,-.175,0),HOUSE.DARK,HOUSE.METAL_FINISH],
		[Vector3(1.42,.05,.20),Vector3(0,.885,0),HOUSE.DARK,HOUSE.METAL_FINISH],
		[Vector3(1.42,.02,.20),Vector3(0,-1.24,0),HOUSE.DARK,HOUSE.METAL_FINISH]]),Vector3.ZERO,true)
	HOUSE.show_mesh(_leaf,HOUSE.merged("ModernDoorLeaf",[
		[Vector3(.06,2.08,.045),Vector3(-.64,0,0),HOUSE.DARK,HOUSE.METAL_FINISH],
		[Vector3(.06,2.08,.045),Vector3(.64,0,0),HOUSE.DARK,HOUSE.METAL_FINISH],
		[Vector3(1.34,.06,.045),Vector3(0,1.01,0),HOUSE.DARK,HOUSE.METAL_FINISH],
		[Vector3(1.34,.08,.045),Vector3(0,-1.0,0),HOUSE.DARK,HOUSE.METAL_FINISH],
		[Vector3(.03,.42,.10),Vector3(-.56,-.02,0),HOUSE.TILE,HOUSE.METAL_FINISH]]),Vector3.ZERO,true)
	HOUSE.show_mesh(_leaf,HOUSE.pane(Vector3(1.24,1.98,.014)),Vector3.ZERO,false)

func save_survival_state() -> Dictionary: return {"open":is_open}
func restore_survival_state(data: Dictionary) -> void:
	is_open = bool(data.get("open",false))
	_slide = OPEN_SHIFT if is_open else 0.0
	_place()

func toggle(contact_delay: float = 0.0) -> void:
	is_open = not is_open
	_wait = maxf(contact_delay,0.0)
	set_physics_process(true)
	var player := get_tree().get_first_node_in_group("player")
	if player != null: player.call("_queue_save")

func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0: return
	var goal := OPEN_SHIFT if is_open else 0.0
	# Eases off before the stop, like a damped sliding door.
	_speed = move_toward(_speed,clampf((goal-_slide)*4.5,-1.9,1.9),delta*7.0)
	_slide += _speed*delta
	if absf(goal-_slide) < .004 and absf(_speed) < .05:
		_slide = goal
		_speed = 0.0
		set_physics_process(false)
	_place()

func _place() -> void:
	# Fully open, the leaf stands beside the post, in front of the wall.
	_leaf.position = Vector3(_slide,-.175,.0 if _slide < .001 else .125*smoothstep(0.0,.10,_slide))
