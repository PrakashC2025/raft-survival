extends SceneTree
## How each titan reaches its island, thrown trees, walls that break in the way,
## and breaking a wall yourself with the pickaxe.
var checks := 0
var failures := 0
var player: CharacterBody3D
var director: Node
var inv: Node
func _initialize() -> void:
	create_timer(260.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int) -> void:
	for unused in count: await physics_frame
func until(test: Callable, limit: int) -> bool:
	for unused in limit:
		if test.call(): return true
		await physics_frame
	return bool(test.call())
func island(label: String) -> Node3D:
	for found in get_nodes_in_group("island"):
		if str(found.get_meta("map_label",""))==label: return found
	return null
func stand(at: Vector3) -> void:
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*14.0,at+Vector3.DOWN*14.0,1,[player.get_rid()]))
	player.global_position = (Vector3(hit.position) if not hit.is_empty() else at)+Vector3.UP*.95
	player.velocity = Vector3.ZERO;player.get_node("TreeClimber")._grace = 4.0

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	inv = root.get_node("Inventory");inv.new_game_reset(true)
	root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	director = player.get_node("RobotDirector");director.next_raid = 9999.0;director._story_wait = 9999.0
	var kinds: Dictionary = load("res://scripts/titan_kinds.gd").KINDS
	var ways := {};var beast: Node3D
	for kind in kinds:
		if is_instance_valid(beast): beast.queue_free();await ticks(3)
		var isle := island(kinds[kind].place)
		player.set_physics_process(false);player.global_position = isle.global_position+Vector3(0,14,14)
		await until(func() -> bool: return isle.get("prepared")!=false,900);await ticks(20)
		director._story_wait = 9999.0
		var ground: Vector3 = director._titan_ground(isle)
		stand(ground+Vector3(0,0,13) if kind!="Drifthorn" else ground+Vector3(0,0,9));player.set_physics_process(true)
		beast = director.wake_titan(kind,isle)
		if beast==null: check(false,kind+" finds ground");continue
		var way: String = beast.arrival.kind;ways[way] = 1
		var from := beast.global_position;var hidden: bool = not beast.visual.visible
		check(not beast.strike("knee0",50.0,beast.knee_point(0),player),"%s cannot be hurt while it arrives (%s)"%[kind,way])
		var seen := {"box":false,"plane":false,"far":0.0}
		var landed := await until(func() -> bool:
			if beast.arrival._crate!=null: seen.box = true
			if beast.arrival._plane!=null: seen.plane = true
			seen.far = maxf(seen.far,beast.global_position.distance_to(beast.home))
			return not beast.arriving(),560)
		check(landed and beast.global_position.distance_to(beast.home)<.3 and beast.visual.visible and beast.visual.rotation.length()<.01,"%s has arrived where the fight begins"%kind)
		match way:
			"crate": check(hidden and seen.box and seen.plane,"A plane drops it in a closed box")
			"sea": check(from.distance_to(beast.home)>8.0 and from.y<beast.home.y-1.0,"It starts out in the water (%.1f m away)"%from.distance_to(beast.home))
			"ground": check(from.y<beast.home.y-6.0,"It starts under the ground")
			"sky": check(from.y>beast.home.y+50.0,"It starts high in the sky")
			"statue": check(from.distance_to(beast.home)<.1,"It was standing there all along")
		check(await until(func() -> bool: return beast.act!="wake",300),"%s begins to fight"%kind)
		if kinds[kind].moves.has("tree"): await trees(beast)
	var shoal: Node3D = root.find_child("OpenOceanFish",true,false)
	check(shoal!=null and shoal.global_position.y<=-2.5,"Diving fish stay under water while the survivor is on land")
	check(ways.size()==5,"Five different ways to arrive %s"%[ways.keys()])
	await walls(beast)
	print("%d checks, %d failures"%[checks,failures]);quit(1 if failures>0 else 0)

func trees(beast: Node3D) -> void:
	beast._rest = 999.0;beast._marks.clear()
	var tree: Node3D = beast._find_tree()
	check(tree!=null,beast.species+": there is a tree within its reach")
	if tree==null: return
	check(tree.tree_height>1.5 and tree.tree_height<25.0,"It is a real tree, %.1f m tall"%tree.tree_height)
	stand(beast.home+(beast.home-tree.global_position).normalized()*8.0);await ticks(4)
	beast._tree = tree;beast._start("tree")
	check(await until(func() -> bool: return not beast._rocks.is_empty(),500),"It walks over and pulls the tree up")
	check(int(tree.health)==0 or float(tree.growth)<=0.0,"The tree is gone from its place and will grow again")
	check(not beast._rocks.is_empty() and beast._rocks[0].has("tree"),"The titan holds the tree itself")
	check(await until(func() -> bool: return not beast._rocks.is_empty() and not beast._rocks[0].held,200),"It throws the tree")
	check(await until(func() -> bool: return beast._rocks.is_empty(),240),"The tree lands")
	beast._rest = 999.0

func walls(beast: Node3D) -> void:
	beast.set_physics_process(false);beast._rocks.clear();beast._marks.clear()
	for old in get_nodes_in_group("breakable_cover"): old.free()
	var wall: StaticBody3D = load("res://scripts/breakable_cover.gd").new();wall.player = player;current_scene.add_child(wall)
	var middle: Vector3 = beast.home-beast.global_basis.z*8.0;middle.y = beast._ground(middle)
	wall.global_position = middle;wall.look_at(Vector3(beast.home.x,middle.y,beast.home.z),Vector3.UP)
	var out: Vector3 = (middle-beast.home).normalized();out.y = 0
	stand(middle+out*1.7);await ticks(20)
	var full: int = wall.blocks_left()
	# The player's own tool.
	inv.add("Pickaxe",1);inv.add("Axe",1)
	var to: Vector3 = wall.to_global(wall._blocks[1].home)-player.cam_pivot.global_position
	player.rotation.y = atan2(-to.x,-to.z);player.cam_pivot.rotation.x = atan2(to.y,Vector2(to.x,to.z).length())
	player.active_item = "Axe";await ticks(6)
	check(player.aim_collider==wall and not player.get_node("SurvivalTools").can_use() and wall.interaction_caption()=="NEEDS PICKAXE","An axe is the wrong tool and says so (%s)"%player.aim_collider)
	player.active_item = "Pickaxe";await ticks(6)
	check(player.get_node("SurvivalTools").caption()=="BREAK WALL" and player.get_node("SurvivalTools").can_use(),"The pickaxe offers BREAK WALL")
	var stone: int = inv.total("Stone")
	for swing in 3:
		player.get_node("SurvivalTools").use();await ticks(70)
	check(wall.blocks_left()<full and inv.total("Stone")>stone,"It breaks blocks out and keeps the stone (%d of %d left, +%d)"%[wall.blocks_left(),full,inv.total("Stone")-stone])
	# A stone thrown at someone behind a wall hits the wall.
	wall.free();wall = load("res://scripts/breakable_cover.gd").new();wall.player = player;current_scene.add_child(wall)
	wall.global_position = middle;wall.look_at(Vector3(beast.home.x,middle.y,beast.home.z),Vector3.UP)
	await ticks(4);full = wall.blocks_left()
	var rock := MeshInstance3D.new();rock.top_level = true;beast.add_child(rock);rock.global_position = middle-out*5.0+Vector3.UP*.8
	beast._rocks.append({"node":rock,"held":false,"velocity":out*14.0+Vector3.UP*1.5,"spin":Vector3.ONE,"at":middle+out*4.0,"left":2.0})
	for unused in 60:
		beast._fly_rocks(1.0/60.0);await physics_frame
		if beast._rocks.is_empty(): break
	check(beast._rocks.is_empty() and wall.blocks_left()<full,"A thrown stone breaks the wall in its way (%d of %d left)"%[wall.blocks_left(),full])
