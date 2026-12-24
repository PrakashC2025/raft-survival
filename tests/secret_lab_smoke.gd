extends SceneTree
## The hidden AI laboratory on Winter Isle in the real main scene with isolated
## storage: the hatch on the ground, going down and up, the finds, the guards,
## every console option, the map mark and old saves.
var checks := 0
var failures := 0
var player: CharacterBody3D
var inv: Node
var stats: Node
var lab: Node
var director: Node

func _initialize() -> void:
	create_timer(300.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func check(value: bool,message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func frames(count: int = 3) -> void:
	for unused in count: await physics_frame
func seconds(time: float) -> void:
	await frames(int(time*60))
func ray(from: Vector3,to: Vector3,mask: int = 1) -> Dictionary:
	return player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,mask,[player.get_rid()]))

func start() -> void:
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	var isle := current_scene.get_node("WinterIsle")
	var deadline := Time.get_ticks_msec()+180000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if isle.prepared and player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	lab = player.get_node("SecretLab")
	director = player.get_node("RobotDirector")
	await seconds(1.0)

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory");inv.new_game_reset(true);inv.infinite = false
	stats = root.get_node("Stats");stats.enabled = false
	await start()
	var isle := current_scene.get_node("WinterIsle") as Node3D
	var hatch: StaticBody3D = lab.hatch
	# ---- the hatch
	check(is_instance_valid(hatch) and isle.is_ancestor_of(hatch),"The hidden hatch is on Winter Isle")
	if hatch == null: quit(1);return
	var spot := isle.to_local(hatch.global_position)
	var height: float = isle.surface_height(Vector2(spot.x,spot.z))
	print("hatch at ",spot)
	check(absf(spot.y-height)<.05 and height>1.6,"It sits on dry ground (height %.2f)"%height)
	var drop := 0.0
	for index in 8:
		var near := Vector2(spot.x,spot.z)+Vector2.from_angle(index*TAU/8.0)*1.1
		drop = maxf(drop,absf(isle.surface_height(near)-height))
	check(drop<.7,"The ground under its collar is nearly level (%.2f m)"%drop)
	var clear := get_nodes_in_group("biome_resource").all(func(node: Node3D) -> bool: return node.global_position.distance_to(hatch.global_position)>3.9)
	check(clear,"No tree or ore stands on it")
	check(not hatch.has_meta("lab_found") and not isle.has_meta("lab_found") and not lab.found,"It is not marked before it is found")
	check(lab.build_block(hatch.global_position+Vector3(1,0,0)) != "" and lab.build_block(hatch.global_position+Vector3(12,0,0)) == "","Nothing can be built on the hatch")
	player.global_position = hatch.global_position+Vector3(0,1.3,0)
	await seconds(1.0)
	check(player.global_position.y>hatch.global_position.y+.5,"The survivor can stand on the hatch")
	var look := ray(hatch.global_position+Vector3(0,2.0,1.2),hatch.global_position)
	check(not look.is_empty() and look.collider == hatch and hatch.interaction_caption() == "OPEN THE HIDDEN HATCH","Aiming at it offers to open it")
	# ---- down
	var skimmer: Node3D = director.spawn("Skimmer",player.global_position+Vector3(8,4,0))
	hatch.interact_survival(player)
	await seconds(1.5)
	check(lab.inside() and player.global_position.y>600.0,"Using the hatch leads down into the lab")
	check(lab.found and isle.has_meta("lab_found"),"Once found it is marked on the map")
	check(not is_instance_valid(skimmer),"Machines from above do not follow")
	var rooms: Node3D = lab.rooms
	check(rooms.is_visible_in_tree() and lab._hum.playing,"The rooms stay shown and humming after the way down")
	check(player.is_on_floor() and absf(player.global_position.y-rooms.global_position.y)<1.3,"The survivor stands on the lab floor")
	check(lab.build_block(player.global_position) == "NOTHING CAN BE BUILT IN THE AEON LAB" and not player.get_node("LandBuilder").resolve("Foundation").get("valid",false),"Nothing can be built inside")
	check(player.get_node("CanvasLayer/IslandMarker")._modal_open(),"Sea markers are hidden inside")
	var lights := rooms.find_children("*","OmniLight3D",true,false).size()
	var meshes := rooms.find_children("*","MeshInstance3D",true,false).size()
	print("lab lights ",lights," meshes ",meshes)
	check(lights<=14 and meshes<=70,"Few lights and merged meshes (%d, %d)"%[lights,meshes])
	# walls stop rays (and so shots) on every side
	var walls := [[Vector3(0,1.5,-5),Vector3.LEFT],[Vector3(0,1.5,-5),Vector3.RIGHT],[Vector3(0,1.5,-12),Vector3.LEFT],[Vector3(-14,1.5,-20),Vector3.LEFT],
		[Vector3(-14,1.5,-20),Vector3.FORWARD],[Vector3(12,1.5,-17),Vector3.RIGHT],[Vector3(2,1.5,-32),Vector3.LEFT],[Vector3(2,1.5,-32),Vector3.RIGHT],[Vector3(2,1.5,-34),Vector3.FORWARD],
		[Vector3(0,1.5,-17),Vector3.UP],[Vector3(2,1.5,-32),Vector3.UP],[Vector3(2,1.5,-32),Vector3.DOWN]]
	check(walls.all(func(entry: Array) -> bool: return not ray(rooms.to_global(entry[0]),rooms.to_global(entry[0]+entry[1]*14.0)).is_empty()),"Every room is closed by solid walls, floor and roof")
	check(ray(rooms.to_global(Vector3(0,1.2,-2)),rooms.to_global(Vector3(0,1.2,-20))).get("collider") != null,"A closed door stops a shot")
	player.global_position = rooms.to_global(Vector3(0,1.05,-9.0))
	await seconds(1.0)
	check(ray(rooms.to_global(Vector3(0,1.2,-8)),rooms.to_global(Vector3(0,1.2,-10.6))).is_empty(),"The door slides open as the survivor walks up")
	# ---- guards
	check(director.robots().is_empty(),"The corridor is quiet")
	player.global_position = rooms.to_global(Vector3(0,1.05,-12.0))
	await seconds(.6)
	var guards: Array = lab._guards.duplicate()
	check(guards.size()>=2 and guards.size()<=4,"Guards wake in the server hall (%d)"%guards.size())
	stats.enabled = false
	for unused in 8: await seconds(1.0)
	var box := AABB(rooms.to_global(lab.CAGE.position),lab.CAGE.size).grow(.05)
	check(guards.all(func(guard: Node3D) -> bool: return is_instance_valid(guard) and box.has_point(guard.global_position)),"Guards stay inside the hall")
	for guard: Node3D in guards:
		var hit := ray(rooms.to_global(Vector3(0,2.2,-17)),guard.chest(),3)
		if hit.is_empty() or hit.collider != guard: print("guard behind cover ",rooms.to_local(guard.global_position))
		guard.take_hit(5000.0,guard.chest(),player)
		if is_instance_valid(guard) and not guard.dying: guard.take_hit(5000.0,guard.chest(),player)
	await seconds(4.0)
	check(lab.cleared,"Beating them leaves the lab quiet for good")
	# ---- finds
	inv.new_game_reset(true);inv.infinite = false
	for index in inv.SLOT_COUNT: inv.add("Stone",9999)
	check(not lab.take("glass") and not lab.taken.has("glass"),"A full bag leaves the find in its case")
	inv.new_game_reset(true);inv.infinite = false
	var wanted := {"Power Cell":3,"Suit Core":1,"Robot Scrap":10,"Glass":8,"Medkit":2}
	var before := {}
	for item in wanted: before[item] = inv.total(item)
	for id in lab.FINDS:
		var case := rooms.find_child("Find_"+id,true,false)
		case.interact_survival(player)
		case.interact_survival(player)
	check(wanted.keys().all(func(item: String) -> bool: return inv.total(item)-int(before[item]) == wanted[item]),"Each case gives its contents exactly once")
	for id in lab.LOGS: rooms.find_child("Find_"+id,true,false).interact_survival(player)
	check(lab.ui.visible and lab.is_modal() and player.get_node("CanvasLayer/SurvivalHUD").gameplay_input_blocked(),"A data log opens as a panel")
	lab.ui.close()
	check(not lab.is_modal() and lab.taken.size() == 8,"All three logs are read")
	# ---- console
	rooms.find_child("Console",true,false).interact_survival(player)
	check(lab.ui.visible and lab.ui.buttons.size()>=14,"The console opens with its options (%d)"%lab.ui.buttons.size())
	await frames(3)
	var screen: Rect2 = lab.ui.panel.get_global_rect()
	check(screen.size.x<=1281 and screen.size.y<=721,"The panel fits the screen")
	check(lab.ui.buttons.all(func(entry: Dictionary) -> bool: return entry.button.size.y>=55),"Every button is large enough for a thumb")
	var rain := player.get_node("RainSystem")
	lab.command("weather","storm")
	check(rain.is_raining() and rain.gale>2.0 and rain.sky_storm_strength()>.99,"Storm brings rain and wind")
	check(lab.command("weather","clear").begins_with("WAIT"),"An option needs a rest before it is used again")
	lab.cool.clear();lab.command("weather","rain")
	check(rain.is_raining() and rain.gale == 1.0,"Rain without the gale")
	lab.cool.clear();lab.command("weather","clear")
	check(not rain.is_raining(),"Clear stops the rain")
	var sky := current_scene.get_node("Sky3D")
	var day: int = player.survival_day
	for name in ["noon","sunset","night","morning"]:
		lab.cool.clear();lab.command("time",name)
		check(absf(float(sky.current_time)-lab.HOURS[name])<.1,"Time goes to "+name)
	await frames(3)
	check(player.survival_day == day+1,"Morning after night is the next day (%d to %d)"%[day,player.survival_day])
	var ocean := get_first_node_in_group("ocean")
	lab.cool.clear();lab.command("sea","rough")
	await seconds(5.0)
	check(is_equal_approx(ocean.sea_scale,1.3),"A rough sea builds up gently")
	check(ocean.wave_height*ocean.sea_scale*.33 < .45,"Rough waves stay small enough for boats")
	lab.cool.clear();lab.command("sea","calm")
	await seconds(8.0)
	check(is_equal_approx(ocean.sea_scale,.5),"A calm sea settles")
	lab.cool.clear();lab.command("stand")
	check(director.stand_down>=1100.0,"The machines stand down for a day (%.0f s)"%director.stand_down)
	lab.cool.clear()
	check(lab.command("wave").contains("standing down") and not lab.wave_pending,"No wave while they stand down")
	director.stand_down = 0.0
	lab.command("wave")
	check(lab.wave_pending,"A wave is ordered")
	var hunt := player.get_node("TreasureHunt")
	hunt.treasure = {}
	lab.cool.clear()
	var answer: String = lab.command("scan")
	check(hunt.has_treasure() and answer.begins_with("Found"),"The satellite marks a buried treasure: "+answer)
	lab.command("drone")
	check(lab.drone_pending,"The supply drone is ordered")
	check(lab.command("nova").length()>10,"NOVA gives a hint")
	check(lab.bosses().is_empty() == not director.has_method("boss_list"),"Boss calls show only when the machines offer them")
	lab.ui.close()
	# ---- save
	player.checkpoint("TEST")
	var saved: Dictionary = lab.save_state()
	check(saved.found and saved.cleared and saved.taken.size() == 8 and saved.sea == "calm" and saved.has("spot"),"Finds, guards, sea and hatch are saved")
	# ---- up
	rooms.find_child("ExitLadder",true,false).interact_survival(player)
	await seconds(1.5)
	check(not lab.inside() and player.global_position.distance_to(hatch.global_position)<4.0 and not rooms.visible,"The ladder leads back beside the hatch")
	await seconds(1.5)
	check(player.is_on_floor(),"The survivor stands on the snow again")
	var raft := get_first_node_in_group("raft") as Node3D
	player.set_physics_process(false)
	player.global_position = raft.global_position+Vector3(0,1.1,0)
	player.is_swimming = false
	var salvage := player.get_node("OceanSalvage")
	await seconds(11.0)
	check(is_instance_valid(salvage.cache) and not lab.drone_pending and salvage.cache.global_position.distance_to(raft.global_position)<20.0,"The drone drops a crate by the raft")
	check(not lab.wave_pending and director.robots().size()>=1,"The wave arrives once the survivor is up")
	for robot in director.robots(): robot.queue_free()
	# ---- loading again
	lab.restore_state(JSON.parse_string(JSON.stringify(saved)))
	await seconds(1.0)
	check(lab.found and lab.cleared and lab.taken.size() == 8 and lab.sea == "calm" and isle.has_meta("lab_found"),"A save brings everything back")
	check(lab.hatch.global_position.distance_to(isle.to_global(spot))<.05,"The hatch keeps its place")
	lab.restore_state({})
	await seconds(1.0)
	check(not lab.found and lab.taken.is_empty() and not isle.has_meta("lab_found") and is_instance_valid(lab.hatch) and lab.sea == "medium","An old save without the lab loads clean")
	director.restore_state({"next_raid":100.0,"kills":1,"raids":1})
	check(director.stand_down == 0.0,"An old robot record loads")
	print("SECRET LAB: %d checks, %d failures"%[checks,failures])
	current_scene.queue_free();await frames(5)
	quit(1 if failures else 0)
