extends Node
## Building on land. The raft keeps its own solver; this one answers whenever
## the survivor aims at an island, at something already built there, or at a
## room under the ground. The ground is levelled by the piece, never by the
## player: a floor stands on legs or a plinth that reach down to the earth.
const HOMESTEAD := preload("res://scripts/homestead.gd")
const UNDERGROUND := preload("res://scripts/underground.gd")
const RAFT_ONLY := ["FishingNet","BoatWorkshop"]
const LAND_ONLY := ["ModernFloor","ModernWall","GlassWall","ModernDoor","ModernRoof","ModernStairs","BunkerHatch","BunkerRoom","WaterTank"]
const REACH := 9.0
## How far a floor may stand above the lowest ground below it.
const MAX_DROP := 3.2
const MAX_PIECES := 900
var player: CharacterBody3D
var underground: Node
var restoring := false
var _under := false
var _under_clock := 0.0

func _ready() -> void:
	player = get_parent()
	underground = UNDERGROUND.new()
	underground.name = "Underground"
	underground.builder = self
	add_child(underground)

func _process(delta: float) -> void:
	_under_clock -= delta
	if _under_clock <= 0.0:
		_under_clock = .2
		_under = not island_below(player.global_position).is_empty()

# ---------------------------------------------------------------- the ground

## The island a collider belongs to when it is bare ground, else null. Plants,
## trees, deposits, beacons and buildings standing on it are not ground.
static func ground_island(collider: Object) -> Node3D:
	var node := collider as Node
	while node != null:
		if node.is_in_group("wild_plant") or node.is_in_group("biome_resource") or node.is_in_group("homestead") \
				or node.is_in_group("build_surface") or node is PlantInstance: return null
		var label := str(node.name)
		if label.begins_with("Palm") or label.begins_with("IslandGrass") or label.begins_with("IslandBeacon") or label.begins_with("IslandCharacter"): return null
		if node.is_in_group("island"): return node as Node3D
		node = node.get_parent()
	return null

static func owner_of(collider: Object) -> Node3D:
	var node := collider as Node
	while node != null:
		if node.is_in_group("homestead"): return node as Node3D
		node = node.get_parent()
	return null

static func piece_of(collider: Object) -> Node3D:
	var node := collider as Node
	while node != null:
		var parent := node.get_parent()
		if parent != null and parent.name == "BuiltPieces" and parent.get_parent() != null and parent.get_parent().is_in_group("homestead"): return node as Node3D
		node = parent
	return null

func owns(piece: Node) -> bool:
	return piece != null and owner_of(piece) != null

## Straight down to bare ground, past anything standing on it.
func ground_at(at: Vector3,above: float = 6.0,below: float = 14.0) -> Dictionary:
	var space := player.get_world_3d().direct_space_state
	var skip: Array[RID] = [player.get_rid()]
	var top := at+Vector3.UP*above
	for unused in 12:
		var query := PhysicsRayQueryParameters3D.create(top,at+Vector3.DOWN*below,1,skip)
		var hit := space.intersect_ray(query)
		if hit.is_empty(): return {}
		var land := ground_island(hit.collider)
		if land != null:
			hit.island = land
			return hit
		skip.append(hit.rid)
	return {}

func island_below(at: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.3,at+Vector3.DOWN*3.5,1,[player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty(): return {}
	var home := owner_of(hit.collider)
	if home != null: return {"island":home.island,"home":home}
	var land := ground_island(hit.collider)
	return {} if land == null else {"island":land}

func homes(on: Node3D = null) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for home in get_tree().get_nodes_in_group("homestead"):
		if not home.is_queued_for_deletion() and (on == null or home.island == on): result.append(home)
	return result

# ------------------------------------------------------------------- solving

## Empty when the raft's own solver should answer.
func resolve(kind: String) -> Dictionary:
	var lab := player.get_node_or_null("SecretLab")
	if lab != null:
		var why: String = lab.build_block(player.aim_point)
		if not why.is_empty(): return _no(why)
	var land := _on_land()
	if land.is_empty():
		return _no("BUILD THIS ON AN ISLAND · AIM AT THE GROUND") if kind in LAND_ONLY else {}
	if kind in RAFT_ONLY: return _no("THIS BELONGS ON THE RAFT")
	if kind == "BunkerRoom": return _bunker_room()
	var home: Node3D = land.get("home")
	if home != null and home.kind == "bunker":
		if kind in HOMESTEAD.FLOORS or kind in HOMESTEAD.ROOFS or kind in HOMESTEAD.WALLS or kind in HOMESTEAD.FLIGHTS or kind == "BunkerHatch":
			return _no("DIG MORE ROOMS WITH BUNKER ROOM")
		if kind in ["WallTorch","ElectricLamp"] and absf(player.aim_normal.y) < .5: return _bunker_light(kind,home)
		return _prop(kind,land)
	if kind == "WallTorch" or (kind == "ElectricLamp" and home != null and absf(player.aim_normal.y) < .5): return _light(kind)
	if kind in HOMESTEAD.FLOORS: return _floor(kind,land)
	if kind in HOMESTEAD.WALLS: return _wall(kind,land)
	if kind in HOMESTEAD.ROOFS: return _roof(kind,land)
	if kind in HOMESTEAD.FLIGHTS: return _flight(kind,land)
	return _prop(kind,land)

func _on_land() -> Dictionary:
	if player.aim_valid and is_instance_valid(player.aim_collider):
		var home := owner_of(player.aim_collider)
		if home != null: return {"island":home.island,"home":home}
		var land := ground_island(player.aim_collider)
		if land != null: return {"island":land}
		if player.call("_find_support_piece",player.aim_collider) != null: return {}
	# Aiming past the ground (at the sky for a roof, over a drop): the place
	# under the survivor's own feet decides.
	return island_below(player.global_position) if _under else {}

func _no(reason: String,at: Variant = null) -> Dictionary:
	var answer := {"valid":false,"socket":null,"land":true,"reason":reason}
	if at is Transform3D: answer.transform = at
	return answer

func _yes(at: Transform3D,home: Node3D,extra: Dictionary = {}) -> Dictionary:
	var answer := {"valid":true,"socket":null,"land":true,"transform":at,"home":home,"support":player.aim_collider}
	answer.merge(extra,true)
	return answer

func _eye() -> Vector3: return player.call("_placement_ray_origin")
func _look() -> Vector3: return (player.call("_placement_ray_direction") as Vector3).normalized()

## Where the crosshair means: the thing it touches, else a point in reach.
func _aim() -> Vector3:
	if player.aim_valid and player.aim_point.distance_to(player.global_position) < REACH+4.0: return player.aim_point
	return _eye()+_look()*6.0

func _near_house(point: Vector3,on: Node3D,reach: float) -> Node3D:
	var best: Node3D = null
	for home in homes(on):
		if home.kind != "house": continue
		for piece in home.living(player.get("_editing")):
			var away: float = piece.global_position.distance_to(point)
			if away < reach:
				reach = away
				best = home
	return best

func _floor(kind: String,land: Dictionary) -> Dictionary:
	var point := _aim()
	var on: Node3D = land.island
	var home := _near_house(point,on,7.0)
	var frame: Transform3D
	var cell := Vector2i.ZERO
	var level := NAN
	if home != null:
		frame = home.global_transform
		var map: Dictionary = home.layout(player.get("_editing"))
		cell = home.cell_of(home.to_local(point))
		# Aiming at an existing floor asks for the next free cell beside it.
		if map.decks.has(cell):
			var inside: Vector3 = home.to_local(point)-Vector3(cell.x*2.0,0,cell.y*2.0)
			var aside := _look()
			aside = home.global_basis.inverse()*aside
			var push := Vector2(inside.x,inside.z)*1.2+Vector2(aside.x,aside.z)
			cell += Vector2i(signi(int(signf(push.x))),0) if absf(push.x) > absf(push.y) else Vector2i(0,signi(int(signf(push.y))))
		if map.decks.has(cell): return _no("A FLOOR IS ALREADY HERE · AIM BESIDE IT",frame*Transform3D(Basis.IDENTITY,Vector3(cell.x*2.0,0,cell.y*2.0)))
		var nearest := INF
		for other: Vector2i in map.decks:
			for deck in map.decks[other]:
				if HOMESTEAD.kind_of(deck.piece) in HOMESTEAD.FLOORS and (other-cell).length_squared() < nearest:
					nearest = (other-cell).length_squared()
					level = float(deck.top)-.15
	else:
		frame = Transform3D(Basis(Vector3.UP,player.build_rotation),Vector3(point.x,0,point.z))
	var at := frame*Transform3D(Basis.IDENTITY,Vector3(cell.x*2.0,0,cell.y*2.0))
	var heights := _footprint(at,.98,on)
	if heights.is_empty(): return _no("THE FLOOR NEEDS LAND UNDER ALL OF IT",Transform3D(at.basis,Vector3(at.origin.x,point.y,at.origin.z)))
	if float(heights.high) < .35: return _no("TOO CLOSE TO THE WAVES · GO A LITTLE HIGHER",Transform3D(at.basis,Vector3(at.origin.x,point.y,at.origin.z)))
	var y: float = float(heights.high)+.12-.15
	if not is_nan(level):
		# Keep the house level where the ground allows, else step up a quarter.
		var same := frame.origin.y+level
		var tries := 0
		while same+.15 < float(heights.high)+.03 and tries < 10:
			same += .25
			tries += 1
		if same+.15 >= float(heights.high)+.03: y = same
	at.origin.y = y
	if y-float(heights.low) > MAX_DROP: return _no("THE GROUND DROPS AWAY · FIND A FLATTER SPOT",at)
	if _blocked(Vector3(1.9,1.5,1.9),Transform3D(at.basis,at.origin+Vector3.UP*.95),home,true): return _no("CLEAR THE TREE OR ROCK FIRST",at)
	return _yes(at,home,{"found":"house","island":on,"kind":kind})

## Lowest and highest ground under a square, or nothing if part hangs in air.
func _footprint(at: Transform3D,half: float,on: Node3D) -> Dictionary:
	var low := INF
	var high := -INF
	var guess := player.global_position.y
	for x in [-half,0.0,half]:
		for z in [-half,0.0,half]:
			var spot: Vector3 = at*Vector3(x,0,z)
			spot.y = guess
			var hit := ground_at(spot)
			if hit.is_empty() or hit.island != on: return {}
			low = minf(low,hit.position.y)
			high = maxf(high,hit.position.y)
	return {"low":low,"high":high}

func _blocked(size: Vector3,at: Transform3D,home: Node3D,through_home: bool = false,ignore: Array = []) -> bool:
	var shape := BoxShape3D.new()
	shape.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = at
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	for hit in player.get_world_3d().direct_space_state.intersect_shape(query,16):
		var body: Node = hit.collider
		if ground_island(body) != null: continue
		var piece := piece_of(body)
		if piece != null:
			if piece == player.get("_editing") or piece in ignore: continue
			if through_home and owner_of(piece) == home: continue
		if is_instance_valid(player.ghost) and player.ghost.is_ancestor_of(body): continue
		return true
	return false

func _wall(kind: String,land: Dictionary) -> Dictionary:
	var point := _aim()
	var home := _near_house(point,land.island,6.0)
	if home == null: return _no("PLACE A FLOOR FIRST",Transform3D(Basis(Vector3.UP,player.build_rotation),point+Vector3.UP*1.25))
	var map: Dictionary = home.layout(player.get("_editing"))
	var aim: Vector3 = home.to_local(point)
	var half := .625 if kind == "HalfWall" else 1.25
	var options: Array[Dictionary] = []
	for cell: Vector2i in map.decks:
		if Vector2(cell.x*2.0-aim.x,cell.y*2.0-aim.z).length() > 4.0: continue
		for deck in map.decks[cell]:
			for step in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
				options.append({"at":Vector3(cell.x*2.0+step.x,deck.top,cell.y*2.0+step.y),"yaw":PI/2 if step.x != 0 else 0.0})
	# A second wall may stand on the first where no ceiling is in the way.
	for wall in map.walls.values():
		if absf(wall.at.x-aim.x)+absf(wall.at.z-aim.z) < 4.0:
			options.append({"at":Vector3(wall.at.x,wall.top,wall.at.z),"yaw":PI/2 if posmod(roundi(wall.at.x),2) == 1 else 0.0,"stacked":true})
	var best := {}
	var nearest := 2.1
	for option in options:
		if not home.wall_at(option.at,option.at.y).is_empty(): continue
		var along := Vector3(0,0,1) if option.yaw > 0.0 else Vector3(1,0,0)
		var offset: Vector3 = aim-option.at
		var side := maxf(absf(offset.dot(along))-1.0,0.0)
		var face := absf(offset.x if option.yaw > 0.0 else offset.z)
		var rise := maxf(-offset.y,0.0)+maxf(offset.y-half*2.0,0.0)
		var away := Vector3(side,face,rise).length()+(.35 if option.has("stacked") else 0.0)
		if away < nearest:
			nearest = away
			best = option
	if best.is_empty():
		# Smart move: the free floor edge closest to the reticle's line, outer edges first.
		nearest = 6.0
		for option in options:
			if option.has("stacked") or not home.wall_at(option.at,option.at.y).is_empty(): continue
			var flat := Vector2(aim.x-option.at.x,aim.z-option.at.z).length()
			if flat<nearest: nearest = flat;best = option
	if best.is_empty(): return _no("AIM AT THE EDGE OF A FLOOR",home.global_transform*Transform3D(Basis.IDENTITY,aim+Vector3.UP*half))
	# Turning the piece turns its good side (door handle, window) to the front.
	var flip := PI if cos(player.build_rotation-float(best.yaw)) < 0.0 else 0.0
	var solved: Transform3D = home.global_transform*Transform3D(Basis(Vector3.UP,best.yaw+flip),best.at+Vector3.UP*half)
	if _blocked(Vector3(1.7,half*2.0-.2,.12),solved,home,true): return _no("SOMETHING STANDS IN THE WAY",solved)
	return _yes(solved,home)

func _roof(kind: String,land: Dictionary) -> Dictionary:
	var home := _near_house(_aim(),land.island,8.0)
	if home == null: return _no("PLACE WALLS FIRST",Transform3D(Basis.IDENTITY,_aim()))
	var map: Dictionary = home.layout(player.get("_editing"))
	var spots := {}
	for wall in map.walls.values():
		var across := Vector3(1,0,0) if posmod(roundi(wall.at.x),2) == 1 else Vector3(0,0,1)
		for side in [-1.0,1.0]: _roof_spot(spots,home,wall.at+across*side,float(wall.top)+.075)
	for key: Vector3i in map.roofs:
		var tile: Node3D = map.roofs[key]
		for step in [Vector3(2,0,0),Vector3(-2,0,0),Vector3(0,0,2),Vector3(0,0,-2)]:
			if _held(map,home.cell_of(tile.position+step),tile.position.y): _roof_spot(spots,home,tile.position+step,tile.position.y)
	var eye: Vector3 = home.to_local(_eye())
	var look: Vector3 = home.global_basis.inverse()*_look()
	var aim: Vector3 = home.to_local(_aim())
	var best := Vector3.INF
	var nearest := 3.2
	for spot: Vector3 in spots.values():
		var along := maxf((spot-eye).dot(look),0.0)
		if along > REACH+3.0: continue
		var away := minf((eye+look*along).distance_to(spot),(aim-spot).length()*.9)
		if away < nearest:
			nearest = away
			best = spot
	if not best.is_finite():
		# Smart move: looking anywhere near the house offers its next open place.
		var here: Vector3 = home.to_local(player.global_position)
		for spot: Vector3 in spots.values():
			var away := Vector2(spot.x-here.x,spot.z-here.z).length()-Vector2(look.x,look.z).normalized().dot(Vector2(spot.x-here.x,spot.z-here.z))*.4
			if not best.is_finite() or away<nearest: nearest = away;best = spot
	if not best.is_finite():
		return _no("ALREADY ROOFED" if not map.roofs.is_empty() else "ROOFS REST ON WALLS · BUILD A WALL FIRST",Transform3D(home.global_basis,_aim()))
	var tiles: Array[Transform3D] = []
	for cell: Vector2i in _room(home,map,home.cell_of(best),best.y-2.575):
		if map.roofs.has(Vector3i(cell.x,roundi(best.y*4.0),cell.y)): continue
		tiles.append(home.global_transform*Transform3D(Basis.IDENTITY,Vector3(cell.x*2.0,best.y,cell.y*2.0)))
	if tiles.is_empty() or player.get("_editing") != null: tiles = [home.global_transform*Transform3D(Basis.IDENTITY,best)]
	for tile in tiles:
		if _blocked(Vector3(1.8,.1,1.8),tile,home,true): return _no("CEILING SPACE BLOCKED",tile)
	return _yes(tiles[0],home,{"tiles":tiles})

func _roof_spot(spots: Dictionary,home: Node3D,at: Vector3,y: float) -> void:
	var cell: Vector2i = home.cell_of(at)
	var key := Vector3i(cell.x,roundi(y*4.0),cell.y)
	if not home._map.roofs.has(key): spots[key] = Vector3(cell.x*2.0,y,cell.y*2.0)

## A roof may reach two cells out from the nearest wall that carries it.
func _held(map: Dictionary,cell: Vector2i,y: float) -> bool:
	for wall in map.walls.values():
		if absf(float(wall.top)+.075-y) < .2 and maxf(absf(wall.at.x-cell.x*2.0),absf(wall.at.z-cell.y*2.0)) <= 5.1: return true
	return false

## Every cell of the closed room this cell belongs to, else only this cell.
func _room(home: Node3D,map: Dictionary,start: Vector2i,floor_height: float) -> Array[Vector2i]:
	var alone: Array[Vector2i] = [start]
	if home.deck_near(start,floor_height).is_empty(): return alone
	var queue: Array[Vector2i] = [start]
	var seen := {start:true}
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		for step in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
			if not home.wall_at(Vector3(cell.x*2.0+step.x,0,cell.y*2.0+step.y),floor_height).is_empty(): continue
			var next: Vector2i = cell+step
			if home.deck_near(next,floor_height).is_empty(): return alone
			if not seen.has(next):
				if seen.size() >= 64: return alone
				seen[next] = true
				queue.append(next)
	return queue

func _flight(kind: String,land: Dictionary) -> Dictionary:
	var point := _aim()
	var home := _near_house(point,land.island,6.0)
	var turn := Basis(Vector3.UP,snappedf(player.build_rotation,PI/2))
	if home == null: return _no("PLACE A FLOOR FIRST",Transform3D(turn,point))
	var map: Dictionary = home.layout(player.get("_editing"))
	var aim: Vector3 = home.to_local(point)
	var cell: Vector2i = home.cell_of(aim)
	var deck := {}
	for candidate in map.decks.get(cell,[]):
		if deck.is_empty() or absf(float(candidate.top)-aim.y) < absf(float(deck.top)-aim.y): deck = candidate
	if deck.is_empty(): return _no("STAIRS STAND ON A FLOOR",home.global_transform*Transform3D(turn,aim))
	var origin := Vector3(cell.x*2.0,float(deck.top)+.10,cell.y*2.0)-turn.z*.98
	var solved: Transform3D = home.global_transform*Transform3D(turn,origin)
	for other: Node3D in map.flights:
		if other.position.distance_to(origin) < 1.2: return _no("STAIRS ARE ALREADY HERE",solved)
	if _blocked(Vector3(1.2,1.2,1.7),solved*Transform3D(Basis.IDENTITY,Vector3(0,.95,.9)),home,false,_roofs_over(map,cell)): return _no("CLEAR THE FLOOR FOR THE STAIRS",solved)
	return _yes(solved,home)

func _roofs_over(map: Dictionary,_cell: Vector2i) -> Array:
	return map.roofs.values()

## Anything free-standing: on the ground, on a floor or roof, or in a bunker.
func _prop(kind: String,land: Dictionary) -> Dictionary:
	if not player.aim_valid: return _no("AIM AT THE GROUND OR A FLOOR",Transform3D(Basis(Vector3.UP,player.build_rotation),_aim()))
	var point: Vector3 = player.aim_point
	var home: Node3D = land.get("home")
	var free_turn := Basis(Vector3.UP,player.build_rotation)
	var turn := free_turn
	if home != null and home.kind != "yard": turn = home.global_basis*Basis(Vector3.UP,snappedf(player.build_rotation,PI/4))
	var box := _box_of(kind)
	var lift: float = box.size.y*.5-box.at.y
	var solved := Transform3D(turn,point+Vector3.UP*lift)
	if player.global_position.distance_to(point) > REACH: return _no("COME CLOSER",solved)
	if player.aim_normal.y < .68: return _no("TOO STEEP HERE · AIM AT FLATTER GROUND" if home == null else "AIM AT THE FLOOR",solved)
	var on: Node3D = land.island
	var tilt := 0.0
	if home == null:
		var rest := _rest(solved,box,on)
		if rest.is_empty(): return _no("NO GROUND UNDER PART OF IT",solved)
		if float(rest.low) < .12 and kind != "BeachWell": return _no("THE WAVES REACH HERE · GO A LITTLE HIGHER",solved)
		tilt = float(rest.high)-float(rest.low)
		if tilt > .9: return _no("TOO STEEP HERE · AIM AT FLATTER GROUND",solved)
		# Rest on the middle of the slope: no corner floats, none is buried deep.
		solved.origin.y = lerpf(float(rest.low),float(rest.high),.45)+lift
	var margin: Vector3 = (box.size-Vector3.ONE*.08).max(Vector3.ONE*.05)
	margin.y = maxf(box.size.y-.16-tilt,.08)
	if _blocked(margin,solved*Transform3D(Basis.IDENTITY,box.at+Vector3.UP*(.08+tilt*.5)),home,false,[piece_of(player.aim_collider)]): return _no("SPACE BLOCKED · AIM AT A CLEAR SPOT",solved)
	return _yes(solved,home,{"found":"yard","island":on})

func _box_of(kind: String) -> Dictionary:
	var index: int = player.BUILD_RECIPE_NAMES.find(kind)
	var template: Node3D = player.call("_solver_template",player.build_pieces[index])
	var col := template.find_child("CollisionShape3D",true,false) as CollisionShape3D
	if col != null and col.shape is BoxShape3D: return {"size":col.shape.size,"at":col.position}
	return {"size":Vector3.ONE*.6,"at":Vector3.ZERO}

func _rest(at: Transform3D,box: Dictionary,on: Node3D) -> Dictionary:
	var low := INF
	var high := -INF
	for x in [-.45,0.0,.45]:
		for z in [-.45,0.0,.45]:
			var spot: Vector3 = at*Vector3(x*box.size.x,0,z*box.size.z)
			var hit := ground_at(spot,1.6,3.0)
			if hit.is_empty() or hit.island != on: return {}
			low = minf(low,hit.position.y)
			high = maxf(high,hit.position.y)
	return {"low":low,"high":high}

func _light(kind: String) -> Dictionary:
	var answer: Dictionary = player.call("_resolve_wall_torch",kind)
	answer.land = true
	answer.home = owner_of(player.aim_collider)
	answer.support = player.aim_collider
	if answer.home == null: return _no("AIM AT A WALL OF YOUR HOUSE")
	return answer

func _bunker_light(kind: String,home: Node3D) -> Dictionary:
	var normal: Vector3 = player.aim_normal
	normal.y = 0.0
	normal = normal.normalized()
	var at: Vector3 = player.aim_point+normal*(.21 if kind == "WallTorch" else .16)
	var basis := Basis(Vector3.UP.cross(normal).normalized(),Vector3.UP,normal)
	if kind == "ElectricLamp": basis = basis.rotated(Vector3.UP,PI)
	return _yes(Transform3D(basis,at),home)

func _bunker_room() -> Dictionary:
	var home := owner_of(player.aim_collider) if player.aim_valid else null
	if home == null or home.kind != "bunker": return _no("GO DOWN THROUGH A BUNKER HATCH, THEN AIM AT A WALL")
	var answer: Dictionary = underground.next_room(home,home.to_local(player.aim_point),player.aim_normal)
	if answer.has("reason"): return _no(answer.reason,home.global_transform*(answer.get("at",Transform3D()) as Transform3D))
	return _yes(home.global_transform*(answer.at as Transform3D),home)

# ------------------------------------------------------------------- placing

## Puts a paid-for piece into the world. Returns the piece's homestead.
func place(piece: Node3D,at: Transform3D,answer: Dictionary) -> Node3D:
	var kind := HOMESTEAD.kind_of(piece)
	var home: Node3D = answer.get("home")
	if home == null or not is_instance_valid(home):
		home = null
		if str(answer.get("found")) == "yard":
			for yard in homes(answer.island):
				if yard.kind == "yard": home = yard
		if home == null:
			home = HOMESTEAD.new()
			# A yard keeps world axes; a house takes the axes of its first floor.
			home.setup(str(answer.found),answer.island,Transform3D(Basis.IDENTITY,(answer.island as Node3D).global_position) if str(answer.found) == "yard" else at)
	_add(home,piece,home.global_transform.affine_inverse()*at)
	settle(piece)
	if kind == "BunkerHatch": underground.open_hatch(piece)
	return home

## Low sand near the waves, away from other wells: digging there finds water.
func well_spot(at: Vector3) -> bool:
	if at.y < .10 or at.y > 1.35: return false
	if not player.aim_valid or ground_island(player.aim_collider) == null or player.aim_normal.y < .86: return false
	for well in get_tree().get_nodes_in_group("build_surface"):
		if well is Node3D and str(well.name).begins_with("BeachWell") and well.global_position.distance_to(at) < 6.0: return false
	return true

func dig_well(at: Vector3) -> bool:
	if not well_spot(at): return false
	var well: Node3D = preload("res://scenes/beach_well.tscn").instantiate()
	well.name = "BeachWell_%d"%well.get_instance_id()
	well.set_meta("construction_cost",{})
	var normal: Vector3 = player.aim_normal
	var side := normal.cross(Vector3.FORWARD).normalized()
	place(well,Transform3D(Basis(side,normal,side.cross(normal)).orthonormalized(),at),{"found":"yard","island":ground_island(player.aim_collider)})
	return true

func _add(home: Node3D,piece: Node3D,local: Transform3D) -> void:
	var shapes := piece.find_children("*","CollisionShape3D",true,false)
	for shape in shapes: shape.disabled = true
	piece.transform = local
	home.pieces.add_child(piece)
	for shape in shapes: shape.set_deferred("disabled",false)
	piece.add_to_group("build_surface")

## Legs, plinths and cleared grass follow from where a piece stands, so they are
## made again on every load instead of being saved.
func settle(piece: Node3D) -> void:
	var home := owner_of(piece)
	if home == null or home.kind == "bunker": return
	var kind := HOMESTEAD.kind_of(piece)
	if kind in HOMESTEAD.FLOORS:
		_footing(piece,home)
		_clear_grass(home.island,piece.global_transform,Vector2(1.12,1.12))
	elif home.kind == "yard":
		var box := _box_of(kind)
		_clear_grass(home.island,piece.global_transform,Vector2(box.size.x,box.size.z)*.5+Vector2.ONE*.08)
	for other in home.living():
		if other.has_method("refresh"): other.call("refresh")

func _footing(piece: Node3D,home: Node3D) -> void:
	var old := piece.get_node_or_null("Footing")
	if old != null:
		piece.remove_child(old)
		old.queue_free()
	var modern := HOMESTEAD.kind_of(piece) == "ModernFloor"
	var low := 0.0
	var corners: Array[Vector3] = []
	for x in [-.86,.86]:
		for z in [-.86,.86]:
			var spot: Vector3 = piece.global_transform*Vector3(x,0,z)
			var hit := ground_at(spot,1.0,MAX_DROP+3.0)
			var drop: float = clampf(piece.global_position.y-(hit.position.y if not hit.is_empty() else spot.y-.4),.1,MAX_DROP+1.0)+.25
			corners.append(Vector3(x,-drop,z))
			low = maxf(low,drop)
	var footing := preload("res://scripts/house_piece.gd").footing(corners,low,modern)
	footing.name = "Footing"
	piece.add_child(footing)

func _clear_grass(on: Node3D,at: Transform3D,half: Vector2) -> void:
	get_tree().call_group("near_grass","clear_box",at,half)
	if DisplayServer.get_name() == "headless": return
	var inverse := at.affine_inverse()
	for group in ["island_grass_field","island_landscape_foliage"]:
		for batch in get_tree().get_nodes_in_group(group):
			if not batch is MultiMeshInstance3D or batch.multimesh == null or not on.is_ancestor_of(batch): continue
			var mesh: MultiMesh = batch.multimesh
			var world: Transform3D = batch.global_transform
			var local_centre: Vector3 = world.affine_inverse()*at.origin
			for index in mesh.instance_count:
				var blade := mesh.get_instance_transform(index)
				if absf(blade.origin.x-local_centre.x)+absf(blade.origin.z-local_centre.z) > 8.0: continue
				var spot: Vector3 = inverse*(world*blade.origin)
				if absf(spot.x) < half.x and absf(spot.z) < half.y and absf(spot.y) < 4.0:
					mesh.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ONE*.0001),blade.origin+Vector3.DOWN*3.0))

## Pieces that would be left standing on nothing once `piece` is gone.
func depends_on(piece: Node3D) -> bool:
	var home := owner_of(piece)
	if home == null or home.kind == "yard": return false
	var kind := HOMESTEAD.kind_of(piece)
	if home.kind == "bunker": return kind == "BunkerRoom" and underground.room_needed(home,piece)
	if not (kind in HOMESTEAD.FLOORS or kind in HOMESTEAD.ROOFS): return false
	var top := piece.position.y+(.15 if kind in HOMESTEAD.FLOORS else .075)
	for other in home.living(piece):
		var label := HOMESTEAD.kind_of(other)
		if label in HOMESTEAD.FLOORS or label in HOMESTEAD.ROOFS: continue
		if absf(other.position.x-piece.position.x) > 1.05 or absf(other.position.z-piece.position.z) > 1.05: continue
		if other.position.y < top or other.position.y > top+1.6: continue
		if label in HOMESTEAD.WALLS:
			# The floor on the other side of the wall may still carry it.
			var other_side: Vector3 = piece.position+(other.position-piece.position)*Vector3(2,0,2)
			var map: Dictionary = home.layout(piece)
			if map.decks.has(home.cell_of(other_side)): continue
		return true
	return false

func tidy(home: Node3D) -> void:
	if is_instance_valid(home) and home.living().is_empty(): home.queue_free()

# -------------------------------------------------------------------- saving

func save_state() -> Array:
	var result: Array = []
	for home in homes():
		var built: Array = []
		for piece in home.living():
			var entry: Dictionary = player.call("piece_record",piece)
			if not entry.is_empty(): built.append(entry)
		if built.is_empty(): continue
		var from: Vector3 = home.global_position-home.island.global_position
		var record := {"island":str(home.island.get_path()),"home":home.kind,"p":[from.x,from.y,from.z],"yaw":home.global_rotation.y,"built":built}
		if home.kind == "bunker":
			var hatch: Vector3 = home.hatch_at-home.island.global_position
			record.at = [hatch.x,hatch.y,hatch.z]
		result.append(record)
	return result

func restore(saved: Variant) -> void:
	if not saved is Array or saved.is_empty(): return
	restoring = true
	var count := 0
	for record in saved.slice(0,64):
		if not record is Dictionary or not record.get("built") is Array: continue
		var from: Variant = record.get("p",[])
		if not _point(from) or not str(record.get("home")) in ["house","yard","bunker"]: continue
		var on := get_node_or_null(str(record.get("island",""))) as Node3D
		if on == null or not on.is_in_group("island"): continue
		var home := HOMESTEAD.new()
		var yaw := float(record.get("yaw",0.0))
		home.setup(str(record.home),on,Transform3D(Basis(Vector3.UP,yaw if is_finite(yaw) else 0.0),on.global_position+Vector3(from[0],from[1],from[2])))
		if _point(record.get("at",[])): home.hatch_at = on.global_position+Vector3(record.at[0],record.at[1],record.at[2])
		home.pieces.set_meta("restoring",true)
		for entry in record.built:
			count += 1
			if count > MAX_PIECES: break
			var piece: Node3D = player.call("piece_from_record",entry)
			if piece == null: continue
			_add(home,piece,piece.transform)
			player.call("restore_piece_state",piece,entry)
			if player.FRAME_WORK_BUDGET.exhausted(8):
				await get_tree().process_frame
				if not is_inside_tree(): return
		home.pieces.set_meta("restoring",false)
		if home.kind == "bunker": underground.rebuild(home)
		if home.living().is_empty(): home.queue_free()
	restoring = false
	_settle_all()

## Island ground and grass finish loading a little after the save does.
func _settle_all() -> void:
	for unused in 90: await get_tree().physics_frame
	for home in homes():
		for piece in home.living():
			if not is_instance_valid(piece): continue
			settle(piece)
			await get_tree().process_frame
			if not is_inside_tree(): return

static func _point(value: Variant) -> bool:
	if not value is Array or value.size() != 3: return false
	for number in value:
		if not (number is float or number is int) or not is_finite(float(number)) or absf(float(number)) > 5000.0: return false
	return true
