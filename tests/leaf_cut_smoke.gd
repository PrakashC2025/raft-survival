extends SceneTree
## The sword parts what it passes through: palm fronds, limbs, leaves and tree
## tops come off at the cut and fall; the tree itself stays standing.
var checks := 0
var failures := 0
var player: CharacterBody3D
var cutter: Node
var shots := ""
var only := ""
func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok: failures += 1;push_error("FAIL: "+what)
	else: print("PASS  ",what)
func _initialize() -> void: run.call_deferred()
func snap(label: String) -> void:
	if shots.is_empty(): return
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(shots+"/leaf_%s.jpg"%label,.9)
	RenderingServer.render_loop_enabled = false
func read(look: Node3D) -> Dictionary:
	var tree: Dictionary = cutter._know(look)
	for unused in 6000:
		cutter._step(tree)
		if not tree.state.is_empty(): break
		OS.delay_msec(1)
	return tree
## A real swing by the button, the body held before the middle of that wood.
func swing_at(look: Node3D, tree: Dictionary, name_of: String) -> Array:
	var best := -1;var most := 0.0
	for c in tree.state.comps.size():
		var comp: Dictionary = tree.state.comps[c]
		if comp.is_empty() or comp.far or not comp.wood or comp.trunk or comp.box.get_center().y<tree.state.tall*.5: continue
		if comp.box.size.length()>most: most = comp.box.size.length();best = c
	if best<0:
		for c in tree.state.comps.size():
			var comp: Dictionary = tree.state.comps[c]
			if not comp.is_empty() and not comp.far and not comp.wood and comp.box.size.length()>most: most = comp.box.size.length();best = c
	var comp: Dictionary = tree.state.comps[best];var points: PackedVector3Array = tree.state.parts[comp.p].points;var middle := Vector3.ZERO;var foot: Vector3 = tree.state.spots[comp.root]
	var tip := foot;for i in comp.tris: if points[i].distance_to(foot)>tip.distance_to(foot): tip = points[i]
	var goal := foot.lerp(tip,.6);middle = points[comp.tris[0]]
	for i in comp.tris: if points[i].distance_to(goal)<middle.distance_to(goal): middle = points[i]
	middle = look.global_transform*middle
	var out := look.global_basis*(tip-foot);out.y = 0;out = out.normalized()
	var side := out.cross(Vector3.UP);var stand := middle+side*1.25-Vector3.UP*.35
	for piece in get_nodes_in_group("cut_piece"): piece.free()
	var sword: Node = player.get_node("PowerSword")
	for blow in 3:
		player.get_node("Cinematics").skip()
		sword._idle = 0.0;sword.combo = 1;sword.cut = {}
		player.global_position = stand;player.rotation.y = atan2(-(-side).x,-(-side).z);player.cam_pivot.rotation.x = 0.0
		for unused in 3: await physics_frame;player.global_position = stand;player.velocity = Vector3.ZERO
		if blow==0: await snap(name_of+"_0")
		sword.swing()
		for unused in 44: await physics_frame;player.global_position = stand;player.velocity = Vector3.ZERO
		for unused in 40:
			await process_frame
			if not get_nodes_in_group("cut_piece").is_empty(): break
		if not get_nodes_in_group("cut_piece").is_empty(): break
		stand += out*(.34 if blow==0 else -.68)*(1 if side.cross(Vector3.UP).dot(out)<0 else -1)      # the edge passes beside the eye
	return get_nodes_in_group("cut_piece")
func run() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("shots="): shots = word.trim_prefix("shots=")
		elif word.begins_with("only="): only = word.trim_prefix("only=")
	root.size = Vector2i(960,540);RenderingServer.render_loop_enabled = shots.is_empty()
	var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	for unused in 200: await process_frame
	player.get_node("Cinematics").allow = false;player.get_node("Cinematics").skip();player.get_node("RobotDirector").set_process(false)
	inv.add("Power Sword",1);player.cam_mode = 1;player.call("_apply_camera_mode");player.get_node("SurvivalServices").equip_owned("Power Sword")
	for unused in 30: await process_frame
	cutter = player.get_node("PowerSword/LeafCut")
	# ---- a palm frond
	var palm: Node3D = current_scene.get_node("Island/PalmTree")
	check(cutter.looks_near(palm.global_position,2.0).has(palm),"The palm is among the trees that can be cut")
	var tree := read(palm);var crown := palm.find_child("leafs",true,false) as MeshInstance3D;var full := crown.mesh
	check(tree.state.comps.size()>1000 and tree.state.comps.filter(func(comp: Dictionary) -> bool: return not comp.trunk and comp.up<0).is_empty(),"Every leaflet hangs on some wood")
	player.global_position = palm.global_position+Vector3(6,6,0);var pieces := await swing_at(palm,tree,"palm")
	check(not pieces.is_empty() and pieces.any(func(piece: Node) -> bool: return piece._size>.5),"The frond comes off where the blade went through (%s)"%str(pieces.map(func(piece: Node) -> float: return snappedf(piece._size,.01))))
	check(crown.mesh!=full and crown.is_visible_in_tree(),"The rest of the crown stays on the palm")
	check((palm.find_child("leafs_far",true,false) as MeshInstance3D).has_meta("whole"),"The far drawing of the crown lost the same frond")
	await snap("palm_1")
	if not pieces.is_empty():
		pieces.sort_custom(func(a: Node, b: Node) -> bool: return a._size>b._size)
		var frond: Node3D = pieces[0];var high := frond.global_position.y
		for unused in 25: await physics_frame
		await snap("palm_2")
		for unused in 420:
			await physics_frame
			if not is_instance_valid(frond): break
			if frond._state==2: break
		var under := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(frond.global_position+Vector3.UP,frond.global_position+Vector3.DOWN*3,1))
		check(frond._state==2 and frond.global_position.y<high-1.5,"It falls to the ground (%.1f m)"%(high-frond.global_position.y))
		check(frond._floats or not under.is_empty() and absf(under.position.y-frond.global_position.y)<.6,"It lies on the ground, not in the air")
		check(absf((frond.quaternion*frond._thin).normalized().dot(under.normal if not under.is_empty() else Vector3.UP))>.9,"It lies flat")
		player.global_position = frond.global_position+Vector3(2.6,1.2,2.6);player.rotation.y = atan2(2.6,2.6);for unused in 20: await process_frame
		await snap("palm_3")
	var saved_mesh := crown.mesh;cutter.get_script().whole(palm);check(crown.mesh==full and saved_mesh!=full,"The crown can grow whole again")
	# ---- every other kind of tree
	var seen := {}
	var looks: Array = get_nodes_in_group("biome_resource").filter(func(one: Node) -> bool: return one.required_tool=="Axe" and one.health>0 and one.growth>=1.0 and is_instance_valid(one.visual)).map(func(one: Node) -> Node3D: return one.visual)
	looks.append(current_scene.get_node("Island/CoastalGrove/WildTree4"))
	for plant in get_nodes_in_group("plant"): looks.append(plant._container)
	for garden in get_nodes_in_group("island_wild_plants"): for index in garden.records.size(): if int(garden.records[index].kind)<2 and garden.records[index].growth>=1.0 and str(garden.records[index].get("external",""))=="": looks.append(garden.own_look(index))
	for look: Node3D in looks:
		if not is_instance_valid(look) or look.get_child_count()==0 and not look is MeshInstance3D: continue
		var kind := str(look.get_child(0).name).rstrip("0123456789") if look.get_child_count()>0 else str((look as MeshInstance3D).mesh.get_rid().get_id())
		if kind.is_empty() or kind[0]=="@" or seen.has(kind) or seen.size()>=(1 if not shots.is_empty() else 12): continue
		if not only.is_empty() and not kind in only.split(","): continue
		seen[kind] = true;var one := read(look)
		if one.state.is_empty(): check(false,kind+" can be read");continue
		var fell := await swing_at(look,one,kind)
		var owner_of: Array = get_nodes_in_group("biome_resource").filter(func(one: Node) -> bool: return one.visual==look)
		var down: bool = not owner_of.is_empty() and owner_of[0].health<=0 or owner_of.is_empty() and not cutter.looks_near(look.global_position,cutter.NEAR).has(look)
		check(not fell.is_empty() or down,"%s: the sword takes off what it passes through (%s)"%[kind,"the trunk itself, it fell" if down else str(fell.size())])
		await snap(kind+"_1")
	print("LEAF CUT: %d checks, %d failures"%[checks,failures]);quit(1 if failures>0 else 0)
