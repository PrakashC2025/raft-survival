extends "land_building_smoke.gd"
## Felled trees keep their size, every blade cuts, bullets crack wood apart.
var LOG: GDScript
var SPLIT: GDScript

func fallen() -> Array: return get_nodes_in_group("tree_log").filter(func(piece: Node) -> bool: return not piece.is_queued_for_deletion())
func wait(count: int) -> void:
	for unused in count: await physics_frame
func faces(piece: Node) -> int:
	var sum := 0
	if piece.look!=null:
		for part in SPLIT.parts_of(piece.look): sum += part.mesh.get_faces().size()/3
	return sum
func tall_of(piece: Node) -> float:
	var least := INF;var most := -INF
	for part in SPLIT.parts_of(piece.look):
		for point in part.mesh.get_faces():
			var z: float = (piece.to_local(part.to_global(point)) as Vector3).z
			least = minf(least,z);most = maxf(most,z)
	return most-least

func run() -> void:
	create_timer(300).timeout.connect(func() -> void: quit(1))
	LOG = load("res://scripts/tree_log.gd");SPLIT = load("res://scripts/wood_split.gd")
	inv = root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	await ready_scene()
	player.get_node("RobotDirector").set_process(false)
	var island: Node3D
	for candidate in get_nodes_in_group("island"):
		if str(candidate.get_meta("map_label",""))=="Winter Isle": island = candidate
	for unused in 1200:
		await physics_frame
		if island.prepared and current_scene.get_node("TempleIsle").prepared: break
	var spruces := get_nodes_in_group("biome_resource").filter(func(node: Node) -> bool: return node.required_tool=="Axe" and island.is_ancestor_of(node))
	# ---- axe: the whole tree stays
	var tree: StaticBody3D = spruces[0]
	inv.add("Axe",1);inv.add("Pickaxe",1);inv.add("Power Sword",1)
	player.global_position = tree.global_position+Vector3(0,1,2.0)
	tree._cooldown = 0;check(tree.tool_hit(player,"Pickaxe") and tree.health==3,"A pickaxe cuts wood slowly")
	check(not tree.tool_hit(player,"Shovel"),"A shovel does not")
	tree.health = 2;tree._cooldown = 0
	check(tree.tool_hit(player,"Axe") and tree.health==0,"The axe fells it")
	await wait(420)
	var logs := fallen()
	check(logs.size()==1 and logs[0].look!=null,"One trunk lies there with its own model")
	var trunk: StaticBody3D = logs[0]
	check(tall_of(trunk)>4.0 and trunk.length>3.4,"It is as long as the tree was (model %.1f m, trunk %.1f m)"%[tall_of(trunk),trunk.length])
	await wait(1500)
	check(is_instance_valid(trunk) and trunk.look.visible and tall_of(trunk)>4.0,"Half a minute later it still has its full size")
	# ---- every cut parts the real model
	var total := faces(trunk);var length: float = trunk.length
	player.global_position = trunk.global_position+Vector3(0,1.2,1.2)
	check(trunk.shake_tree(80.0,player.global_position,trunk.global_position-trunk.global_basis.z*.6,"blade"),"A sword cut lands")
	await wait(20)
	logs = fallen()
	check(logs.size()==2,"The sword parts the trunk")
	check(absf(logs[0].length+logs[1].length-length)<.05,"The two pieces are as long as the whole")
	check(faces(logs[0])+faces(logs[1])>=total and faces(logs[0])>0 and faces(logs[1])>0,"Both keep their share of the model (%d + %d of %d)"%[faces(logs[0]),faces(logs[1]),total])
	check(logs.all(func(piece: Node) -> bool: return piece.get_children().any(func(child: Node) -> bool: return str(child.name).begins_with("Cap"))),"Fresh wood shows on both cut ends")
	# ---- bullets
	var target: StaticBody3D = logs[0] if logs[0].length>logs[1].length else logs[1]
	var at: Vector3 = target.to_global(target.middle_at(.1)[0]+Vector3(0,target.radius,0))
	target.shake_tree(19.0,player.global_position,at,"bullet")
	check(target.get_children().any(func(child: Node) -> bool: return str(child.name).begins_with("Crack")) and fallen().size()==2,"The first bullet opens a crack, no more")
	var shots := 1
	while fallen().size()==2 and shots<40: target.shake_tree(19.0,player.global_position,at,"bullet");shots += 1
	check(fallen().size()==3 and shots>=4 and shots<=16,"More bullets on the same spot break it in two (%d shots)"%shots)
	await wait(20)
	# ---- a shot tree snaps where the bullets went in
	for piece in fallen(): piece.free()
	var shot: StaticBody3D = spruces[1]
	player.global_position = shot.global_position+Vector3(0,1,6)
	var hole: Vector3 = shot.global_position+Vector3(0,1.4,.15)
	shot.shake_tree(19.0,player.global_position,hole,"bullet")
	check(shot.get_children().any(func(child: Node) -> bool: return str(child.name).begins_with("Crack")) and shot.health>0,"Bullets crack a standing trunk")
	for unused in 8: shot.shake_tree(19.0,player.global_position,hole,"bullet")
	check(shot.health==0,"and bring it down")
	await wait(420)
	logs = fallen()
	check(logs.size()==1 and is_instance_valid(shot._fall) and absf(shot._fall.at_height-1.4)<.1 and logs[0].global_position.distance_to(shot.global_position)>1.0,"It breaks at the holes and only the upper part falls")
	var stump: Node3D = shot._fall.stump;var top_of := 0.0
	for part in stump.find_children("*","MeshInstance3D",true,false): top_of = maxf(top_of,(part.global_transform*part.get_aabb()).end.y-shot.global_position.y)
	check(stump.is_visible_in_tree() and top_of>1.0 and top_of<1.9,"The stump stays rooted (%.2f m)"%top_of)
	# ---- growing again waits for the survivor to leave
	shot.advance_tree(400.0)
	check(shot.health==0 and fallen().size()==1,"Nothing grows through the trunk while the survivor is near")
	player.global_position += Vector3(0,40,200)
	shot.advance_tree(1.0)
	await process_frame
	shot.advance_tree(1.0)
	check(shot.health>0 and fallen().is_empty(),"Far away the old trunk goes and the tree grows")
	player.set_physics_process(false)
	# ---- a wild tree cut by hand on a home island falls too
	var garden: Node = get_nodes_in_group("island_wild_plants")[0]
	garden._fell(0,garden.to_global(garden.records[0].at)+Vector3(2,0,0),-1.0)
	player.global_position = garden.to_global(garden.records[0].at)+Vector3(4,6,0)
	await wait(420)
	check(fallen().size()==1 and tall_of(fallen()[0])>2.5,"A wild tree lies at its full size too")
	# ---- the thickest jungle tree is parted quickly
	var big: StaticBody3D
	for node in get_nodes_in_group("biome_resource"):
		if node.climb.get("radius",0.0)>.5: big = node
	var jobs: Array = SPLIT.gather(big,big.visual)
	var from := Time.get_ticks_usec();SPLIT.part(jobs,.2)
	print("part a banyan: %.1f ms"%((Time.get_ticks_usec()-from)/1000.0))
	from = Time.get_ticks_usec();SPLIT.measure(big,big.visual,big.tree_height,.5)
	print("measure a banyan: %.1f ms"%((Time.get_ticks_usec()-from)/1000.0))
	for number in 30: LOG.lay(player.global_position,Vector3.FORWARD,5.0,.15)
	await process_frame
	check(fallen().size()<=LOG.MOST,"Never more than %d pieces"%LOG.MOST)
	print("Fallen tree: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
