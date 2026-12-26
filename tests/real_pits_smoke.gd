extends SceneTree
## A blast digs a real hole: he goes down into it, near the sea the water comes in
## slowly, stones sink with the ground, and it closes again when he is gone.
var checks := 0;var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1;if not ok: failures += 1
	if ok: print("PASS  ",label)
	else: push_error("FAIL: "+label)
func ticks(n): for i in n: root.get_node("Stats").health=100.0;await physics_frame
func _initialize() -> void: run.call_deferred()
func run():
	root.get_node("Inventory").new_game_reset(true);root.get_node("Stats").enabled=false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player=get_first_node_in_group("player")
	for i in 400:
		if player.restoration_complete: break
		await process_frame
	for i in 60: await process_frame
	player.get_node("Cinematics").skip();player.get_node("Cinematics").allow=false
	var isle=current_scene.get_node("Island");var fx=player.get_node("RobotDirector").effects;fx.surfaces.prepare_pits()
	var space=player.get_world_3d().direct_space_state
	var ray=func(at): return space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*4,at-Vector3.UP*6,1,[player.get_rid()]))
	# open spots: inland and by the shore
	seed(7)
	for want in [1.75,.35]:
		var spot=Vector3.INF
		for k in 4000:
			var p=isle.global_position+Vector3(randf_range(-34,34),0,randf_range(-34,34));var h=ray.call(p)
			if h.is_empty() or not h.collider.is_in_group("island_ground") or absf(h.position.y-want)>.12: continue
			if fx.surfaces.rooted(h.position,3.2): continue
			var free=true
			for w in 8:
				var q=ray.call(p+Vector3.RIGHT.rotated(Vector3.UP,w*TAU/8)*3.4)
				if q.is_empty() or not q.collider.is_in_group("island_ground"): free=false
			if free: spot=h.position;break
		if not spot.is_finite(): check(false,"found a spot");continue
		var t0=Time.get_ticks_usec();fx.surfaces.pit(spot,Vector3.UP,3.0);print("pit call ms ",(Time.get_ticks_usec()-t0)/1000.0)
		var worst=0.0
		for i in 60:
			OS.delay_msec(4)
			var t=Time.get_ticks_usec();await process_frame;worst=maxf(worst,(Time.get_ticks_usec()-t)/1000.0)
		print("worst frame ",worst)
		var land=isle.get_node("DugGround");var h2=ray.call(spot)
		if want<1.0: check(land.pits[-1].level<land.pits[-1].floor+.35,"The water comes little by little (%.2f)"%(land.pits[-1].level-land.pits[-1].floor))
		check(h2.position.y<spot.y-.8,"The ground is gone: %.2f -> %.2f"%[spot.y,h2.position.y])
		player.global_position=spot+Vector3.UP*1.5;player.velocity=Vector3.ZERO;await ticks(90)
		print("player ",player.global_position.y-spot.y," floor ",player.is_on_floor()," swim ",player.is_swimming," pit level ",land.pits[-1].level," floor ",land.pits[-1].floor)
		check(player.global_position.y-.9<spot.y-.5 or player.is_swimming,"He stands down in it")
		# A boulder may stand on one side; the others lead out.
		var out:=0
		for way in 4:
			player.rotation.y=way*PI/2.0;player.global_position=spot+Vector3.UP*.9;player.velocity=Vector3.ZERO;await ticks(40)
			Input.action_press("move_forward");await ticks(130);Input.action_release("move_forward")
			if Vector2(player.global_position.x-spot.x,player.global_position.z-spot.z).length()>3.0: out+=1
		check(out>=3,"He walks out again (%d of 4 ways)"%out)
		var sea: float=get_first_node_in_group("ocean").get_height(spot)-isle.global_position.y
		for q in 5: await ticks(200)
		if want<1.0: check(land.pits[-1].level>land.pits[-1].floor+.4,"The sea has filled it (%.2f m deep)"%(land.pits[-1].level-land.pits[-1].floor))
		else: check(land.pits[-1].level<land.pits[-1].floor or land.pits[-1].floor<sea,"Above the sea it stays dry")
		for i in 5: fx.surfaces.pits._process(400.0)
		await ticks(5)
		for i in 5: fx.surfaces.pits._process(400.0)
		await process_frame;h2=ray.call(spot);check(absf(h2.position.y-spot.y)<.05,"Closed again")
	# A boulder sinks and comes up again.
	var batch=get_nodes_in_group("ground_stones").filter(func(b): return isle.is_ancestor_of(b))[0];var stones=batch.get_meta("stones");var done=false
	for index in stones.size():
		var at=batch.to_global(stones[index].origin);var h=ray.call(at+Vector3(1.6,0,0));if h.is_empty() or not h.collider.is_in_group("island_ground"): continue
		fx.surfaces.pits.dig(h.position,Vector3.UP,3.0);var land=isle.get_node_or_null("DugGround");if land==null or land.pits.is_empty(): continue
		for i in 60: OS.delay_msec(4);await process_frame
		var key="%s/%d"%[batch.get_path(),index];check(land._sunk.get(key,0.0)>.2,"The boulder sank %.2f m"%land._sunk.get(key,0.0));done=true;break
	check(done,"There was a boulder to try")
	print("PITS %d checks %d failures"%[checks,failures]);quit(1 if failures>0 else 0)
