extends Node
## Rooms under the ground. They are real rooms the survivor walks, builds and
## stores things in, kept high above the island where no wave, rain or machine
## reaches them. Going through a hatch fades, moves the survivor and swaps the
## daylight for the light of the rooms.
const HOMESTEAD := preload("res://scripts/homestead.gd")
const ALTITUDE := 420.0
const ROOM := 4.0
const MAX_ROOMS := 24
signal entered
signal left
var builder: Node
var inside := false
var busy := false
## Set for places the survivor did not dig, such as the AI laboratory.
var place := ""
var _way_out := Vector3.ZERO
var _out_yaw := 0.0
var _far := 4000.0
var _lights: Array[Dictionary] = []
var _air: Environment
## A place with its own light, such as the AI laboratory.
var _own_air: Environment
var _fade: ColorRect

func _process(_delta: float) -> void:
	# A rescue after death, or a loaded save, may move the survivor outside.
	if inside and not busy and _player().global_position.y < ALTITUDE*.5: _daylight()

func _player() -> CharacterBody3D: return builder.player

# ------------------------------------------------------------------- bunkers

func open_hatch(hatch: Node3D) -> Node3D:
	var known := bunker_of(hatch)
	if known != null: return known
	var home := HOMESTEAD.new()
	var on: Node3D = builder.owner_of(hatch).island
	var level := 0
	for other in builder.homes():
		if other.kind == "bunker": level = maxi(level,roundi((other.global_position.y-ALTITUDE)/12.0)+1)
	home.setup("bunker",on,Transform3D(Basis.IDENTITY,Vector3(hatch.global_position.x,ALTITUDE+level*12.0,hatch.global_position.z)))
	home.hatch_at = hatch.global_position
	add_room(home,Vector2i.ZERO)
	return home

func bunker_of(hatch: Node3D) -> Node3D:
	for home in builder.homes():
		if home.kind == "bunker" and home.hatch_at.distance_to(hatch.global_position) < 1.0: return home
	return null

func hatch_moved(from: Vector3,to: Vector3) -> void:
	for home in builder.homes():
		if home.kind == "bunker" and home.hatch_at.distance_to(from) < 1.0: home.hatch_at = to

func add_room(home: Node3D,cell: Vector2i) -> Node3D:
	var room: Node3D = preload("res://scenes/bunker_room.tscn").instantiate()
	room.name = "BunkerRoom_%d"%room.get_instance_id()
	room.set_meta("construction_cost",{})
	builder._add(home,room,Transform3D(Basis.IDENTITY,Vector3(cell.x*ROOM,0,cell.y*ROOM)))
	rebuild(home)
	return room

## A paid-for room dug by the survivor.
func dig(home: Node3D,room: Node3D,at: Transform3D) -> void:
	builder._add(home,room,home.global_transform.affine_inverse()*at)
	rebuild(home)

func rooms(home: Node3D,skip: Node = null) -> Dictionary:
	var found := {}
	for piece in home.living(skip):
		if HOMESTEAD.kind_of(piece) == "BunkerRoom": found[Vector2i(roundi(piece.position.x/ROOM),roundi(piece.position.z/ROOM))] = piece
	return found

func rebuild(home: Node3D) -> void:
	var cells := rooms(home)
	for cell: Vector2i in cells:
		var open := []
		for side: Vector2i in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]:
			if cells.has(cell+side): open.append(side)
		cells[cell].ladder = cell == Vector2i.ZERO
		cells[cell].shape_sides(open)

## The free cell behind the wall being looked at.
func next_room(home: Node3D,at: Vector3,normal: Vector3) -> Dictionary:
	var out := Vector2i(-roundi(normal.x),-roundi(normal.z))
	if absf(normal.y) > .5 or absi(out.x)+absi(out.y) != 1: return {"reason":"AIM AT A WALL OF THIS ROOM"}
	var inside_point := at+normal*.3
	var cell := Vector2i(roundi(inside_point.x/ROOM),roundi(inside_point.z/ROOM))
	var next := cell+out
	var solved := Transform3D(Basis.IDENTITY,Vector3(next.x*ROOM,0,next.y*ROOM))
	var cells := rooms(home,_player().get("_editing"))
	if not cells.has(cell) or cells.has(next): return {"reason":"AIM AT A SOLID WALL","at":solved}
	if cell == Vector2i.ZERO and out == Vector2i.UP: return {"reason":"THE LADDER IS ON THIS WALL","at":solved}
	if cells.size() >= MAX_ROOMS: return {"reason":"THE GROUND HOLDS %d ROOMS AT MOST"%MAX_ROOMS,"at":solved}
	return {"at":solved}

## The entrance, or a room others are only reached through, has to stay.
func room_needed(home: Node3D,room: Node3D) -> bool:
	var cells := rooms(home,room)
	var gone := Vector2i(roundi(room.position.x/ROOM),roundi(room.position.z/ROOM))
	if gone == Vector2i.ZERO: return true
	for piece in home.living(room):
		if HOMESTEAD.kind_of(piece) != "BunkerRoom" and absf(piece.position.x-room.position.x) < 2.0 and absf(piece.position.z-room.position.z) < 2.0: return true
	var queue := [Vector2i.ZERO]
	var seen := {Vector2i.ZERO:true}
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for side: Vector2i in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]:
			if cells.has(cell+side) and not seen.has(cell+side):
				seen[cell+side] = true
				queue.append(cell+side)
	return seen.size() < cells.size()

func hatch_in_use(hatch: Node3D) -> bool:
	var home := bunker_of(hatch)
	return home != null and home.living().size() > 1

func fill_in(hatch: Node3D) -> void:
	var home := bunker_of(hatch)
	if home != null: home.queue_free()

# --------------------------------------------------------------- in and out

func enter_hatch(hatch: Node3D) -> void:
	var home := bunker_of(hatch)
	if home == null: home = open_hatch(hatch)
	var out: Vector3 = hatch.global_position+hatch.global_basis.z*1.35
	var ground: Dictionary = builder.ground_at(out,3.0,4.0)
	if not ground.is_empty(): out.y = ground.position.y
	go_in(Transform3D(Basis(Vector3.UP,PI),home.global_position+Vector3(0,0,-.7)),out+Vector3.UP*.98,hatch.global_rotation.y,"bunker")

func go_in(at: Transform3D,way_out: Vector3,out_yaw: float,label: String,air: Environment = null) -> void:
	if inside or busy: return
	busy = true
	_own_air = air
	_way_out = way_out
	_out_yaw = out_yaw
	place = label
	_player().call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick("hammer"),-14.0)
	await _dim(true)
	_move(at.origin+Vector3.UP*.98,at.basis.get_euler().y)
	_lamplight()
	await get_tree().physics_frame
	await _dim(false)
	busy = false
	entered.emit()

func climb_out() -> void:
	if not inside or busy: return
	busy = true
	await _dim(true)
	_move(_way_out,_out_yaw)
	_daylight()
	await get_tree().physics_frame
	await _dim(false)
	busy = false
	left.emit()

func _move(at: Vector3,yaw: float) -> void:
	var player := _player()
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.rotation.y = yaw
	player.reset_physics_interpolation()

func _lamplight() -> void:
	inside = true
	var camera: Camera3D = _player().camera
	_far = camera.far
	camera.far = 90.0
	if _air == null:
		_air = Environment.new()
		_air.background_mode = Environment.BG_COLOR
		_air.background_color = Color(.012,.014,.016)
		_air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_air.ambient_light_color = Color(.62,.68,.74)
		_air.ambient_light_energy = .34
		_air.tonemap_mode = Environment.TONE_MAPPER_ACES
		_air.tonemap_white = 4.0
	camera.environment = _own_air if _own_air != null else _air
	_lights.clear()
	for light in get_tree().current_scene.find_children("*","DirectionalLight3D",true,false):
		_lights.append({"light":light,"mask":light.light_cull_mask})
		light.light_cull_mask = 0

func _daylight() -> void:
	inside = false
	place = ""
	var camera: Camera3D = _player().camera
	camera.far = _far
	camera.environment = null
	for entry in _lights:
		if is_instance_valid(entry.light): entry.light.light_cull_mask = entry.mask
	_lights.clear()

func _dim(dark: bool) -> void:
	if _fade == null:
		var layer := CanvasLayer.new()
		layer.layer = 40
		add_child(layer)
		_fade = ColorRect.new()
		_fade.color = Color(0,0,0,0)
		_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_fade)
	var tween := create_tween()
	tween.tween_property(_fade,"color:a",1.0 if dark else 0.0,.32)
	await tween.finished
