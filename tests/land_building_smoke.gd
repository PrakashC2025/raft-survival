extends SceneTree
## Building on an island: a bonfire on bare ground, a timber and a modern house
## on uneven ground, a bunker under it, a well near the sea, moving, removing
## and saving. Runs in the real main scene with isolated storage.
var checks := 0
var failures := 0
var player: CharacterBody3D
var land: Node
var inv: Node

func _initialize() -> void: call_deferred("run")
func check(value: bool,message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else:
		failures += 1
		push_error("FAIL: "+message)
func frames(count: int = 3) -> void:
	for unused in count: await physics_frame

## Looks at a world point exactly as the camera ray would.
func aim(at: Vector3,from: Vector3 = Vector3.INF) -> void:
	var eye := from if from.is_finite() else player.global_position+Vector3.UP*.7
	var ray := PhysicsRayQueryParameters3D.create(eye,at+(at-eye).normalized()*.4,1,[player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	player._placement_ray_override = {"origin":eye,"direction":(at-eye).normalized()}
	player.aim_valid = not hit.is_empty()
	player.aim_point = hit.get("position",at)
	player.aim_normal = hit.get("normal",Vector3.UP)
	player.aim_collider = hit.get("collider")
	player.aim_distance = eye.distance_to(player.aim_point)

func build(kind: String,at: Vector3,turn: float = NAN) -> bool:
	player.selected_piece_index = player.BUILD_RECIPE_NAMES.find(kind)
	player._spawn_ghost()
	if not is_nan(turn): player.build_rotation = turn
	aim(at)
	var before := count()
	player._update_build_preview()
	if not player.build_valid:
		return false
	player._try_build()
	await frames(3)
	return count() > before

func count() -> int:
	var total := 0
	for home in land.homes(): total += home.living().size()
	return total

func ready_scene() -> void:
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	land = player.get_node("LandBuilder")

func flat_spot(island: Node3D) -> Vector3:
	var best := Vector3.INF
	var smallest := INF
	for x in range(-18,19,3):
		for z in range(-18,19,3):
			var low := INF
			var high := -INF
			for offset in [Vector2.ZERO,Vector2(4,0),Vector2(-2,0),Vector2(0,4),Vector2(0,-2),Vector2(4,4)]:
				var hit: Dictionary = land.ground_at(island.global_position+Vector3(x+offset.x,3,z+offset.y),20,30)
				if hit.is_empty():
					low = -INF
					break
				low = minf(low,hit.position.y)
				high = maxf(high,hit.position.y)
			if low < 1.0 or high-low > smallest: continue
			var at := Transform3D(Basis.IDENTITY,island.global_position+Vector3(x+1,high+1.6,z+1))
			if land._blocked(Vector3(9,2.2,9),at,null): continue
			smallest = high-low
			best = Vector3(island.global_position.x+x,high,island.global_position.z+z)
	return best

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2); return
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory")
	inv.new_game_reset(true)
	inv.infinite = true;inv.unlimited = true
	root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await ready_scene()
	var island: Node3D
	for candidate in get_nodes_in_group("island"):
		if str(candidate.get_meta("map_label","")) == "Reef Isle": island = candidate
	player.global_position = island.global_position+Vector3(0,8,14)
	player.set_physics_process(false)
	player.set_process(false)
	await frames(240)
	var spot := flat_spot(island)
	check(spot.is_finite(),"The island has open ground for a small house")
	if not spot.is_finite(): quit(1); return
	player.global_position = spot+Vector3(1,1.0,3.4)
	land._under = true
	player.build_mode = true
	inv.unlock_all = true;inv.unlimited = true
	check(await build("Bonfire",spot+Vector3(5,0,1.5)),"A bonfire can be built on bare ground")
	var fire: Node3D = land.homes(island)[0].living()[0]
	var under: Dictionary = land.ground_at(fire.global_position)
	check(absf(fire.global_position.y-under.position.y) < .25 and fire.is_in_group("campfire"),"The fire sits on the ground and works as a campfire")
	check(not await build("Bonfire",fire.global_position),"A second fire cannot stand in the first")
	check(await build("Foundation",spot,0.0),"A floor can be laid on the ground")
	var house: Node3D
	for home in land.homes(island):
		if home.kind == "house": house = home
	var first: Node3D = house.living()[0]
	var ground: Dictionary = land._footprint(first.global_transform,.98,island)
	check(first.global_position.y+.15 > ground.high,"No ground shows through the floor")
	check(first.get_node_or_null("Footing") != null,"The floor stands on legs that reach the ground")
	var top := first.global_position+Vector3.UP*.15
	check(await build("ModernFloor",top+Vector3(.8,0,0)),"Aiming past the edge of a floor adds the next one beside it")
	var second: Node3D = house.living()[1]
	check(absf(absf(second.position.x)+absf(second.position.z)-2.0) < .01,"The second floor joins the first exactly")
	var walls := 0
	for side in [Vector3(1,0,0),Vector3(-1,0,0),Vector3(0,0,1),Vector3(0,0,-1)]:
		for piece in [first,second]:
			var edge: Vector3 = house.to_global(piece.position+side)
			var local: Vector3 = piece.position+side
			if local.is_equal_approx((first.position+second.position)*.5): continue
			var kind: String = ["Wall","ModernWall","GlassWall","Window","ModernDoor"][walls%5]
			player.global_position = house.to_global(piece.position-side*.2)+Vector3.UP*1.2
			if await build(kind,edge+Vector3.UP*.17-house.global_basis*side*.03): walls += 1
	check(walls == 6,"Six walls close the two-cell room (%d)"%walls)
	var before := count()
	player.global_position = house.to_global(first.position)+Vector3.UP*1.2
	check(await build("ModernRoof",house.to_global(first.position)+Vector3.UP*2.7) and count() == before+2,"One roof action covers the whole room")
	check(await build("StorageBox",top+Vector3(0,.01,0)),"A storage box stands on the floor inside")
	check(land.depends_on(first),"A floor that carries walls cannot be pulled out")
	# The hatch and the rooms below.
	player.global_position = spot+Vector3(1,1.0,3.4)
	check(await build("BunkerHatch",spot+Vector3(4.8,0,4.6)),"A bunker hatch can be dug in")
	var hatch: Node3D
	for piece in get_nodes_in_group("build_surface"):
		if str(piece.name).begins_with("BunkerHatch") and piece != player.ghost: hatch = piece
	var bunker: Node3D = land.underground.bunker_of(hatch)
	check(bunker != null and bunker.living().size() == 1,"The hatch comes with its first room")
	hatch.interact_survival(player)
	for unused in 200:
		await process_frame
		if land.underground.inside and not land.underground.busy: break
	await frames(3)
	check(land.underground.inside and player.global_position.y > 300,"Going down leads into the room")
	var floor_hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(player.global_position,player.global_position+Vector3.DOWN*3,1,[player.get_rid()]))
	check(not floor_hit.is_empty() and absf(player.global_position.y-floor_hit.position.y-.98) < .1,"The survivor stands on the bunker floor")
	check(await build("BunkerRoom",bunker.global_position+Vector3(2,1.2,0)),"Aiming at a wall digs the next room")
	check(land.underground.rooms(bunker).size() == 2 and bunker.living()[0]._shapes.size() == 6,"The wall between the rooms opens")
	check(await build("Bonfire",bunker.global_position+Vector3(-.8,0,.9)),"Stations can be placed underground")
	check(await build("WallTorch",bunker.global_position+Vector3(0,1.5,1.9)),"A torch hangs on a bunker wall")
	check(not await build("Wall",bunker.global_position+Vector3(0,0,.5)),"House walls are refused underground")
	land.underground.climb_out()
	for unused in 200:
		await process_frame
		if not land.underground.inside and not land.underground.busy: break
	check(player.global_position.distance_to(hatch.global_position) < 3.0,"The ladder leads back beside the hatch")
	# A well in the low sand.
	var shore := Vector3.INF
	for step in 60:
		var hit: Dictionary = land.ground_at(island.global_position+Vector3(0,3,4+step*.5).rotated(Vector3.UP,.6),20,30)
		if not hit.is_empty() and hit.position.y > .3 and hit.position.y < 1.1 and hit.normal.y > .9: shore = hit.position
	player.global_position = shore+Vector3(0,1.2,.6)
	aim(shore)
	check(land.dig_well(player.aim_point),"Digging in low sand near the sea finds water")
	var well: Node3D
	for piece in get_nodes_in_group("build_surface"):
		if str(piece.name).begins_with("BeachWell"): well = piece
	well.advance(60)
	inv.infinite = false;inv.unlimited = false
	var water: int = inv.carried("Water")
	well.interact_survival(player)
	check(inv.carried("Water") > water+3 and well.water == 0,"The well gives fresh water and then fills again")
	inv.infinite = true;inv.unlimited = true
	check(not land.dig_well(player.aim_point),"A second well needs its own ground")
	# Saving and loading.
	var saved: Array = land.save_state()
	var total := count()
	var place := first.global_position
	check(saved.size() == 3 and player.quick_save(),"Yard, house and bunker are saved")
	var state: Dictionary = preload("res://scripts/save_storage.gd").read(inv.QUICK_PATH) if "QUICK_PATH" in inv else {}
	for home in land.homes(): home.free()
	await land.restore(JSON.parse_string(JSON.stringify(saved)))
	check(count() == total,"Every piece returns after loading (%d of %d)"%[count(),total])
	var back := INF
	for home in land.homes():
		for piece in home.living(): back = minf(back,piece.global_position.distance_to(place))
	check(back < .01,"The house stands exactly where it was")
	check(land.homes().any(func(home: Node3D) -> bool: return home.kind == "bunker" and land.underground.rooms(home).size() == 2),"The bunker keeps both rooms")
	# Moving and removing.
	await frames(120)
	for piece in get_nodes_in_group("campfire"):
		if piece.global_position.y < 300 and land.owns(piece): fire = piece
	var old := fire.global_position
	player.global_position = spot+Vector3(1,1.0,3.4)
	player._start_edit(fire)
	aim(old+Vector3(-.6,0,1.6))
	player._confirm_edit()
	check(player._editing == null and fire.global_position.distance_to(old) > .5,"A fire on the ground can be moved")
	await frames(3)
	total = count()
	player._start_edit(fire)
	player._remove_editing()
	await frames(3)
	check(count() == total-1,"It can be taken apart again")
	print("%d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
