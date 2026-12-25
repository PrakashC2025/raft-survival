extends "land_building_smoke.gd"
## Plasma: far animals are hit, a bird leaves no pit in the sky, open sky stays
## untouched, stones go to pieces, and open sand still gets its crater.
func look(at: Vector3) -> void:
	for unused in 3:
		var to: Vector3 = at-player.cam_pivot.global_position
		player.rotation.y = atan2(-to.x,-to.z)
		player.cam_pivot.rotation.x = atan2(to.y,Vector2(to.x,to.z).length())
		await frames(2)
func fire(powers: Node, name: String = "Palm Blast") -> void:
	player.get_node("ExoSuit").energy = 200.0;powers.chosen = name;powers.wait = 0.0;powers.fire()
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	inv = root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	await ready_scene()
	var director := player.get_node("RobotDirector");director.set_process(false);player.get_node("Cinematics").allow = false
	var powers := player.get_node("SuitPowers");var guns := player.get_node("Firearms")
	inv.add("Exo Suit",1);player.get_node("ExoSuit").toggle();player.cam_mode = 0;player.call("_apply_camera_mode")
	for unused in 1500:
		if not get_nodes_in_group("island_grass").any(func(g: Node) -> bool: return not g.settled()): break
		await process_frame
	var rocks: Node = null
	for body in root.find_children("ShoreRockCollision","StaticBody3D",true,false):
		if body.get_child_count()>3: rocks = body;break
	check(rocks!=null,"The beach has boulders")
	var shape: CollisionShape3D = rocks._sizes.keys()[0]
	for one in rocks._sizes: if rocks._sizes[one]<rocks._sizes[shape]: shape = one
	var at := shape.global_position
	var pits: Callable = func() -> int: return director.effects.surfaces.pits.open_count() if director.effects.surfaces.pits!=null else 0
	player.set_physics_process(false)
	var out: Vector3 = at-(rocks.get_parent().get_parent() as Node3D).global_position;out.y = 0
	player.global_position = at+out.normalized()*7.0+Vector3.UP*4.0
	await look(at+Vector3.UP*.45)
	fire(powers);await frames(14)
	for unused in 3:
		if shape.disabled: break
		fire(powers);await frames(14)
	check(shape.disabled,"Plasma breaks a boulder up")
	check(director.effects.rubble().lying()>=12,"It goes to pieces (%d)"%director.effects.rubble().lying())
	check(pits.call()==0,"A stone never gets a sand crater")
	await frames(330)
	check(director.effects.rubble().moving()<4,"The pieces come to rest (%d still move)"%director.effects.rubble().moving())
	var low := INF
	for piece in director.effects.rubble().pieces: if piece.live: low = minf(low,piece.at.y)
	check(low>-24.0,"None of them falls through the ground (%.1f)"%low)
	# ---- the sky
	await look(player.global_position+Vector3(20,60,5));fire(powers);await frames(80)
	check(pits.call()==0,"A shot into the sky leaves nothing there")
	# ---- a bird
	var bird: Area3D = null
	for one in get_nodes_in_group("huntable_bird"):
		if one.collision_layer!=0 and one.is_visible_in_tree(): bird = one;break
	check(bird!=null,"A bird flies")
	if bird!=null:
		bird.get_meta("flock").set_physics_process(false)
		player.global_position = bird.global_position+Vector3(7,9,7);await look(bird.global_position)
		var shot: Dictionary = guns.trace(guns.aim_ray(),220.0)
		check(shot.hit.get("collider")==bird,"The shot meets the bird")
		check(not guns._is_sand(shot.hit) and director.effects.plasma().surface(shot.hit,guns)=="flesh","A bird is not ground")
		fire(powers);await frames(16)
		check(bird.get_meta("flock")._birds[int(bird.get_meta("bird_index"))].state!="flying","The bird falls")
		check(pits.call()==0,"No crater in the sky")
	# ---- a far animal
	var beast: CharacterBody3D = null
	for one in get_nodes_in_group("huntable_animal"):
		if one is CharacterBody3D and one.collision_layer!=0 and one.is_visible_in_tree() and one.has_method("take_power") and one.global_position.y>.4: beast = one;break
	check(beast!=null,"An animal lives on land")
	if beast!=null:
		beast.set_physics_process(false)
		player.global_position = beast.global_position+Vector3(70,55,40)
		await look(beast.global_position+Vector3.UP*.4)
		var before: float = beast.health
		fire(powers)
		check(powers.bolts.any(func(entry: Dictionary) -> bool: return entry.live),"A far shot is seen to fly")
		await frames(60)
		check(beast.health<before or beast.collision_layer==0,"It hits an animal 97 m away (%s to %s)"%[before,beast.health])
	# ---- open sand
	var isle: Node3D = rocks.get_parent().get_parent()
	var found := false
	for unused in 60:
		var spot := isle.global_position+Vector3(randf_range(-24,24),0,randf_range(-24,24))
		var ray := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(spot+Vector3.UP*30,spot+Vector3.DOWN*5,3))
		if ray.is_empty() or not guns._is_sand(ray) or ray.position.y<.8: continue
		player.global_position = ray.position+Vector3(4,7,4);await look(ray.position)
		fire(powers);await frames(16);found = pits.call()>0
		if found: break
	check(found,"Open sand still gets a crater")
	print("PLASMA RANGE SMOKE: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
