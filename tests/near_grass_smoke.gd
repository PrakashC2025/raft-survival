extends "land_building_smoke.gd"
## The living lawn: on turf only, on the ground, follows the survivor cheaply.
var lawn: MultiMeshInstance3D

func blades() -> Array:
	var found := []
	for at in lawn.spots: if at.is_finite(): found.append(lawn.global_position+at)
	return found
func settle() -> void:
	for unused in 500:
		await process_frame
		if lawn.multimesh!=null and lawn.visible and lawn._todo.is_empty(): return
func stand(at: Vector3) -> void:
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*20,at+Vector3.DOWN*30,1,[player.get_rid()]))
	player.global_position = (hit.position if hit else at)+Vector3.UP*.95

func run() -> void:
	create_timer(300).timeout.connect(func() -> void: quit(1))
	inv = root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false;root.get_node("GameSettings").quality = 2
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	await ready_scene()
	player.set_physics_process(false);player.get_node("RobotDirector").set_process(false)
	lawn = player.get_node("NearGrass")
	player.global_position = Vector3(0,40,4000)
	for unused in 60: await process_frame
	check(not lawn.visible,"No lawn out at sea")
	for spot in [["ReefIsle",Vector3(9,0,7)],["TempleIsle",Vector3(14,0,30)]]:
		var island: Node3D = current_scene.get_node(spot[0])
		player.global_position = island.global_position+spot[1]+Vector3.UP*4
		for unused in 1200:
			await physics_frame
			if island.get("prepared")!=false: break
		stand(island.global_position+spot[1]);await settle()
		check(lawn.visible and lawn.island==island,"%s has a lawn"%spot[0])
		var up := blades();check(up.size()>300,"%s: enough grass round the feet (%d)"%[spot[0],up.size()])
		var worst := 0.0;var tested := 0
		var space := player.get_world_3d().direct_space_state
		for index in range(0,up.size(),7):
			var query := PhysicsRayQueryParameters3D.create(up[index]+Vector3.UP*3,up[index]+Vector3.DOWN*3,1,[player.get_rid()])
			var hit := space.intersect_ray(query)
			if not hit or hit.normal.y<.85 or hit.collider!=island and hit.collider.get_parent()!=island: continue
			if absf(hit.position.y-up[index].y)>.5: continue    # a rock or a wall stands there
			tested += 1;worst = maxf(worst,absf(hit.position.y-up[index].y))
		check(tested>20 and worst<.06,"%s: every tuft stands on the ground (%d tested, worst %.3f m)"%[spot[0],tested,worst])
		check(up.all(func(at: Vector3) -> bool: return at.y-island.global_position.y>1.3),"%s: none on the beach"%spot[0])
	var reef: Node3D = current_scene.get_node("ReefIsle")
	stand(reef.global_position+Vector3(9,0,7));await settle()
	# Walking: only rows change, and never for long.
	var longest := 0;var whole := lawn.multimesh
	for step in 90:
		player.global_position += Vector3(-.09,0,-.05)
		var began := Time.get_ticks_usec();lawn._process(.016);longest = maxi(longest,Time.get_ticks_usec()-began)
	print("longest lawn step ",longest," us")
	check(lawn.multimesh==whole and longest<16000,"Walking never rebuilds the lawn")
	await settle()
	var near := 0
	for at: Vector3 in blades(): if Vector2(at.x-player.global_position.x,at.z-player.global_position.z).length()<3.0: near += 1
	check(near>60,"The lawn came along (%d tufts within 3 m)"%near)
	lawn.clear_box(Transform3D(Basis.IDENTITY,player.global_position),Vector2(1.5,1.5));await process_frame;await settle()
	var under := blades().filter(func(at: Vector3) -> bool: return absf(at.x-player.global_position.x)<1.4 and absf(at.z-player.global_position.z)<1.4)
	check(under.is_empty(),"Nothing grows up through a laid floor")
	root.get_node("GameSettings").quality = 1
	for unused in 60: await process_frame
	await settle();check(lawn.multimesh.instance_count<900,"The low profile draws a small lawn (%d)"%lawn.multimesh.instance_count)
	player.global_position.y += 30;await process_frame;await process_frame;check(not lawn.visible,"Hidden while flying high")
	print("Near grass: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
