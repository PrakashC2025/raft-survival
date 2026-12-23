extends StaticBody3D
## A broken concrete wall to hide behind in a boss fight. It is built from
## separate blocks: a hit breaks the blocks nearest to it, those blocks fall and
## tumble under gravity, and any block left with nothing under it falls too.
const CONTACT := preload("res://scripts/contact_audio.gd")
const COLUMNS := 4
const ROWS := 3
const BLOCK := Vector3(.62,.56,.44)
var player: CharacterBody3D
var required_tool := "Pickaxe"   # survival_tools.gd swings it; an axe or a spear does nothing
var health: int: get = blocks_left
var pillar := false            # a broken temple column instead of a wall
var _blocks: Array[Dictionary] = []
var _loose: Array[Dictionary] = []
static var _material: StandardMaterial3D
static var _shapes: Array[ArrayMesh] = []
static var _drum: ArrayMesh

## Uneven stone block: a subdivided box pushed in and out, flat-shaded chips.
static func _block_mesh(seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value;noise.frequency = 2.6
	var box := BoxMesh.new()
	box.size = BLOCK;box.subdivide_width = 4;box.subdivide_height = 4;box.subdivide_depth = 3
	var arrays := box.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index in vertices.size():
		var p := vertices[index]
		var edge := (absf(p.x)/(BLOCK.x*.5)+absf(p.y)/(BLOCK.y*.5)+absf(p.z)/(BLOCK.z*.5))/3.0
		vertices[index] = p*(1.0-.17*maxf(0.0,edge-.60)/.4*(.6+noise.get_noise_3dv(p*2.0)))+p.normalized()*noise.get_noise_3dv(p*3.0+Vector3.ONE*seed_value)*.035
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var tool := SurfaceTool.new()
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	tool.create_from(raw,0)
	tool.generate_normals()
	return tool.commit()

## One drum of a fluted column, chipped at its edges.
static func _drum_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [Vector2(.0,-.36),Vector2(.40,-.36),Vector2(.46,-.32),Vector2(.46,.32),Vector2(.40,.36),Vector2(.0,.36)]
	for ring in rings.size()-1:
		for side in 40:
			var quad: Array[Vector3] = []
			for corner in [[ring,side],[ring+1,side],[ring+1,side+1],[ring,side+1]]:
				var shape: Vector2 = rings[corner[0]]
				var angle := float(corner[1]%40)*TAU/40.0
				var wide := shape.x*(1.0-.055*(.5-.5*cos(angle*20.0))-.05*maxf(0.0,sin(angle*3.0+shape.y*9.0)))
				quad.append(Vector3(cos(angle)*wide,shape.y,sin(angle)*wide))
			for index in [0,1,2,0,2,3]: tool.set_smooth_group(-1);tool.add_vertex(quad[index])
	tool.generate_normals();return tool.commit()

func _ready() -> void:
	name = "BreakableCover"
	collision_layer = 1;collision_mask = 0
	add_to_group("breakable_cover")
	if _shapes.is_empty():
		for index in 4: _shapes.append(_block_mesh(11+index*7))
		_material = StandardMaterial3D.new()
		_material.albedo_color = Color(.66,.76,.90)
		_material.roughness = .95
		_material.albedo_texture = preload("res://textures/island/rock_diff.jpg")
		_material.normal_enabled = true;_material.normal_texture = preload("res://textures/island/rock_nor_gl.jpg")
		_material.normal_scale = 1.3
		_material.uv1_triplanar = true
		_material.uv1_scale = Vector3.ONE*.9
	if pillar:
		if _drum==null: _drum = _drum_mesh()
		for row in 2+randi()%3: _add(_drum,Vector3(randf_range(-.03,.03),row*.70+.22,0),Vector3(randf_range(-.02,.02),randf()*TAU,randf_range(-.02,.02)),Vector3(.86,.70,.86),row,0,44.0)
		return
	for row in ROWS:
		for column in COLUMNS:
			# The top row is already broken: a ruin, not a new wall.
			if row==ROWS-1 and column in [0,3]: continue
			var shift := .16 if row%2==1 else -.05
			var at := Vector3((column-(COLUMNS-1)*.5)*BLOCK.x*.98+shift,(row+.5)*BLOCK.y*.97-.10,0)
			_add(_shapes[(row*3+column)%_shapes.size()],at,Vector3(0,PI*float((row+column)%2)+randf_range(-.05,.05),randf_range(-.03,.03)),BLOCK*.98,row,column,26.0)

func _add(mesh: Mesh, at: Vector3, turn: Vector3, room: Vector3, row: int, column: int, strength: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh;node.material_override = _material
	node.position = at;node.rotation = turn
	add_child(node)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new();box.size = room
	shape.shape = box;shape.position = at
	add_child(shape)
	_blocks.append({"node":node,"shape":shape,"row":row,"column":column,"left":strength,"home":at})

func blocks_left() -> int: return _blocks.size()
func interaction_caption() -> String: return "BREAK WALL" if is_instance_valid(player) and player.get("active_item")==required_tool else "NEEDS PICKAXE"

## A pickaxe takes out about a block a swing, and each block is a stone.
func tool_hit(actor: Node3D, item: String) -> bool:
	if item!=required_tool or _blocks.is_empty() or actor.global_position.distance_to(global_position)>5.0: return false
	var at: Vector3 = actor.aim_point if actor.get("aim_valid") else to_global(_blocks[-1].home)
	var broken := shatter(at,48.0,actor.global_position+Vector3.UP,.25,2.2)
	actor.call("play_world_sfx",CONTACT.pick("stone"),-4.0,at)
	if broken>0 and Inventory.can_store_rewards({"Stone":broken}) and Inventory.try_exchange({},{"Stone":broken}): Inventory.notify_pickup("Stone",broken)
	return true

## Damage at a world point. `force` is how hard the pieces are thrown.
func shatter(at: Vector3, damage: float, from: Vector3, radius: float = .55, force: float = 3.0) -> int:
	var broken := 0
	var local := to_local(at)
	for index in range(_blocks.size()-1,-1,-1):
		var block := _blocks[index]
		var far := maxf(0.0,local.distance_to(block.home)-.30)
		if far>radius: continue
		block.left -= damage*(1.0-far/(radius+.01)*.6)
		if block.left<=0.0:
			_blocks.remove_at(index);_drop(block,(at-from).normalized(),force);broken += 1
	broken += _settle()
	if is_instance_valid(player) and (broken>0 or damage>4.0):
		player.call("play_world_sfx",CONTACT.pick("stone"),-2.0 if broken>0 else -9.0,at)
		var director := player.get_node_or_null("RobotDirector")
		if director!=null: director.effects.dust(at,.5+.25*broken)
	return broken

func take_projectile_damage(amount: float, source: Node = null) -> void:
	var from: Vector3 = source.global_position if source is Node3D else global_position+Vector3.UP
	var at := to_global(Vector3(0,.8,0))
	if source!=null and source.get("aim_valid"): at = source.aim_point
	shatter(at,amount*.35,from)

## A block needs one of the two below it.
func _settle() -> int:
	var fell := 0
	var moved := true
	while moved:
		moved = false
		for index in range(_blocks.size()-1,-1,-1):
			var block := _blocks[index]
			if int(block.row)==0: continue
			var held := false
			for other in _blocks:
				if int(other.row)==int(block.row)-1 and absf(other.home.x-block.home.x)<BLOCK.x*.75: held = true;break
			if not held: _blocks.remove_at(index);_drop(block,Vector3.ZERO,.6);fell += 1;moved = true
	return fell

func _drop(block: Dictionary, push: Vector3, force: float) -> void:
	(block.shape as Node).queue_free()
	var node := block.node as Node3D
	var spin := Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1))*force*1.6
	_loose.append({"node":node,"velocity":push*force*randf_range(.7,1.2)+Vector3(randf_range(-.6,.6),force*randf_range(.25,.6),randf_range(-.6,.6)),"spin":spin,"age":0.0,"rest":false})

func _physics_process(delta: float) -> void:
	for index in range(_loose.size()-1,-1,-1):
		var piece := _loose[index]
		var node := piece.node as Node3D
		piece.age += delta
		if piece.rest:
			if piece.age>9.0: node.scale -= Vector3.ONE*delta
			if piece.age>10.0 or node.scale.x<.05: node.queue_free();_loose.remove_at(index)
			continue
		piece.velocity += Vector3.DOWN*9.81*delta
		var from := node.global_position
		var to: Vector3 = from+piece.velocity*delta
		var ray := PhysicsRayQueryParameters3D.create(from,to+Vector3.DOWN*.24,1,[player.get_rid()] if is_instance_valid(player) else [])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and piece.velocity.y<0.0:
			var speed: float = piece.velocity.length()
			# Concrete keeps about a quarter of its speed on each bounce.
			piece.velocity = (piece.velocity as Vector3).bounce(hit.normal)*.26
			piece.velocity.x *= .7;piece.velocity.z *= .7
			piece.spin *= .45
			to = Vector3(hit.position)+Vector3(hit.normal)*.22
			if speed>2.0 and is_instance_valid(player): player.call("play_world_sfx",CONTACT.pick("stone"),-12.0+speed,to)
			if speed<1.1: piece.rest = true;piece.age = 0.0
		if piece.age>8.0: piece.rest = true
		node.global_position = to
		node.rotation += piece.spin*delta
