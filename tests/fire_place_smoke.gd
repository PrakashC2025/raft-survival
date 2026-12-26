extends SceneTree
## Fire burns on the raft and on land, never on or in water.
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1;push_error("FAIL: "+label)
	else: print("PASS: "+label)
func _initialize() -> void:
	create_timer(110).timeout.connect(func() -> void: push_error("FAIL: fire place timeout");quit(1))
	_run.call_deferred()
func _run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.get_node("Inventory").call("new_game_reset",true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	for unused in 110: await process_frame
	var player := get_first_node_in_group("player");var raft := get_first_node_in_group("raft") as Node3D;var sea := get_first_node_in_group("ocean")
	player.set_physics_process(false)
	var place: GDScript = load("res://scripts/fire_place.gd");var bonfire: PackedScene = load("res://scenes/bonfire.tscn")
	var open := raft.global_position+Vector3(60,0,60);open.y = sea.get_height(open)
	var on_raft := bonfire.instantiate() as Node3D;raft.get_node("BuiltPieces").add_child(on_raft);on_raft.position = Vector3(.5,.1,.5)
	var wet := bonfire.instantiate() as Node3D;current_scene.add_child(wet);wet.global_position = open+Vector3.DOWN*1.0
	var land := bonfire.instantiate() as Node3D;current_scene.add_child(land);land.global_position = open+Vector3.UP*3.0
	check(not on_raft.in_water(),"The raft is a dry place")
	on_raft.position.y = -3.0;check(not on_raft.in_water(),"A wave over the deck does not count on the raft");on_raft.position.y = .1
	check(wet.in_water() and wet.exposed_to_rain(),"Under the waves it is too wet")
	check(not land.in_water(),"Dry ground above the sea is a dry place")
	for fire in [on_raft,wet,land]: fire.light_up()
	check(on_raft.burning and land.burning and not wet.burning,"Something hot lights a fire on the raft and on land, not in water")
	wet.fuel = 90.0;wet.burning = true;wet._hot = 30.0
	for unused in 200:
		await process_frame
		if not wet.burning: break
	check(not wet.burning,"Water puts out a burning fire, even a hot one")
	check(on_raft.burning and land.burning,"The dry ones go on burning")
	player.global_position = wet.global_position+Vector3(1,0,0);player.is_swimming = false
	root.get_node("Inventory").add("Stone",2)
	check(not player.get_node("FireActions").start("ignite_fire",wet),"Stones do not light a fire in water")
	var torch := load("res://scenes/wall_torch.tscn").instantiate() as Node3D;current_scene.add_child(torch);torch.global_position = open+Vector3.DOWN*2.0
	torch.restore_survival_state({"fuel":500.0,"burning":true})
	for unused in 200:
		await process_frame
		if not torch.burning: break
	check(not torch.burning,"A wall torch goes out under water")
	var plasma: Node = player.get_node("RobotDirector").effects.plasma()
	for fire in plasma.fires: fire.left = 0.0
	open.y = sea.get_height(open)
	plasma.ignite(open+Vector3.DOWN*.3,1.0);check(plasma.burning()==0,"Plasma leaves no flames on the water")
	plasma.ignite(plasma._ground(open+Vector3.UP*30.0),1.0);check(plasma.burning()==0,"No flames hang in the air over a cliff or the sea")
	plasma.ignite(open+Vector3.UP*3.0,1.0);check(plasma.burning()==1,"On dry ground it burns")
	for fire in plasma.fires: if fire.left>0.0: fire.at = open+Vector3.DOWN*3.0
	for unused in 200:
		await physics_frame
		if plasma.burning()==0: break
	check(plasma.burning()==0,"A wave puts burning ground out")
	open.y = sea.get_height(open)
	check(place.under_water(self,open+Vector3.DOWN*.2) and not place.under_water(self,open+Vector3.UP*1.5),"The rule follows the height of the waves")
	print("FIRE PLACE: %d checks, %d failures"%[checks,failures]);quit(mini(failures,1))
