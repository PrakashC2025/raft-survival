extends StaticBody3D
## One 4 x 4 m cell of a room under the ground. Sides next to another cell are
## open, the rest are poured concrete. Looks and colliders are remade whenever
## a neighbour is dug or filled in.
const HOUSE := preload("res://scripts/house_piece.gd")
const SIZE := 4.0
const HEIGHT := 2.9
const SIDES := [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]
## Finish of walls and floor; the AI laboratory uses its own.
var wall_tone := HOUSE.CONCRETE*1.12
var wall_finish := HOUSE.CONCRETE_FINISH
var floor_tone := HOUSE.TILE*.72
var glow := Color(1.0,.86,.66)
var ladder := false
var _shapes: Array[CollisionShape3D] = []
var _looks: Node3D
var _style := "bunker"

func _ready() -> void:
	add_to_group("build_surface")
	if _looks == null: shape_sides([])

func use_style(label: String,wall: Color,finish: float,ground: Color,light: Color) -> void:
	_style = label
	wall_tone = wall
	wall_finish = finish
	floor_tone = ground
	glow = light

## `open` lists the sides that lead into another cell.
func shape_sides(open: Array) -> void:
	for shape in _shapes: shape.queue_free()
	_shapes.clear()
	if _looks != null:
		remove_child(_looks)
		_looks.queue_free()
	_looks = Node3D.new()
	_looks.name = "Looks"
	add_child(_looks)
	var boxes := [
		[Vector3(4.0,.20,4.0),Vector3(0,-.10,0),floor_tone,HOUSE.TILE_FINISH],
		[Vector3(4.0,.24,4.0),Vector3(0,HEIGHT+.12,0),wall_tone*.86,wall_finish]]
	_solid(Vector3(4.0,.24,4.0),Vector3(0,HEIGHT+.12,0))
	var key := _style
	for side: Vector2i in SIDES:
		var out := Vector3(side.x,0,side.y)
		var along := Vector3(absf(out.z),0,absf(out.x))
		if side in open:
			key += "o"
			# Two posts and a beam keep the opening looking built, not missing.
			for end in [-1.0,1.0]:
				var post := along*.34+out.abs()*.16+Vector3.UP*HEIGHT
				boxes.append([post,out*1.92+along*end*1.83+Vector3.UP*HEIGHT*.5,wall_tone*.92,wall_finish])
				_solid(post,out*1.92+along*end*1.83+Vector3.UP*HEIGHT*.5)
			boxes.append([along*4.0+out.abs()*.16+Vector3.UP*.26,out*1.92+Vector3.UP*(HEIGHT-.13),wall_tone*.92,wall_finish])
		else:
			key += "x"
			var wall := along*4.0+out.abs()*.24+Vector3.UP*HEIGHT
			boxes.append([wall,out*2.0+Vector3.UP*HEIGHT*.5,wall_tone,wall_finish])
			boxes.append([along*3.9+out.abs()*.05+Vector3.UP*.14,out*1.86+Vector3.UP*.07,HOUSE.DARK,HOUSE.METAL_FINISH])
			boxes.append([along*3.9+out.abs()*.07+Vector3.UP*.07,out*1.84+Vector3.UP*2.55,Color(.30,.33,.33),HOUSE.METAL_FINISH])
			_solid(wall,out*2.0+Vector3.UP*HEIGHT*.5)
	HOUSE.show_mesh(_looks,HOUSE.merged("room:"+key,boxes),Vector3.ZERO,true)
	var lamp := HOUSE.show_mesh(_looks,HOUSE.strip(Vector3(1.5,.05,.16)),Vector3(0,HEIGHT-.03,0),false)
	if _style != "bunker":
		var tint := StandardMaterial3D.new()
		tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tint.albedo_color = glow.lerp(Color.WHITE,.35)
		lamp.material_override = tint
	var light := OmniLight3D.new()
	light.name = "CeilingLight"
	light.light_color = glow
	light.light_energy = 1.5
	light.omni_range = 5.2
	light.omni_attenuation = .9
	light.position = Vector3(0,HEIGHT-.55,0)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 16.0
	light.distance_fade_length = 6.0
	_looks.add_child(light)
	if ladder: _ladder()

func _solid(size: Vector3,at: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = at
	add_child(shape)
	_shapes.append(shape)

func _ladder() -> void:
	var body := preload("res://scripts/bunker_ladder.gd").new()
	body.name = "Ladder"
	body.position = Vector3(0,0,-1.72)
	_looks.add_child(body)
