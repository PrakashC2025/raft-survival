extends SceneTree
## The empty suit flown from the remote: he keeps the remote, the suit carries
## nothing, RETURN brings it back through the air, and only TAKE SUIT puts it on.
var checks := 0
var failures := 0
var player: CharacterBody3D
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func ticks(count: int=2) -> void:
	for unused in count: await physics_frame
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	var inv: Node = root.get_node("Inventory");inv.new_game_reset(true);var stats := root.get_node("Stats");stats.enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete: break
	await ticks(90)
	var remote: Node = player.get_node("RobotArmy").remote;var suit := player.get_node("ExoSuit");var pieces: Node3D = suit.pieces
	inv.add("Exo Suit",1);inv.add("Scrap Rifle",1);player.get_node("SurvivalServices").equip_owned("Scrap Rifle");await ticks(10);suit.energy = 200.0
	suit.toggle();check(suit.worn,"He wears it")
	var home := player.global_position
	check(remote.enter(null,true),"The suit goes alone");await ticks(50)
	check(not remote._wore and remote._small.visible and remote._body.visible,"He stands there without it, the remote in his hands")
	check(player.active_item=="" and player.get_node("RobotArmy").save_state().size()>0,"The suit's hands are empty")
	player.select_hotbar_slot(player.active_slot_index);inv.changed.emit();check(player.active_item=="","And stay empty")
	for way in [Vector3(150,12,40),Vector3(-30,6,10)]:
		player.global_position = home+way;player.velocity = Vector3.ZERO;await ticks(3)
		remote.back();await ticks(2)
		check(not remote.on and not suit.worn and pieces.out and pieces.stage=="home","RETURN from %d m: he is not in it"%roundi(way.length()))
		check(player.global_position.distance_to(home)<2.0 and player.active_item=="Scrap Rifle","He stands where he stood, his rifle in his hand")
		check(pieces.far()>way.length()*.8,"It is still out there")
		var steps := 0;var leap := 0.0;var top := 0.0;var last: Vector3 = pieces.place().origin
		while pieces.stage=="home" and steps<2400:
			await physics_frame;steps += 1
			var at: Vector3 = pieces.place().origin;leap = maxf(leap,at.distance_to(last));last = at;top = maxf(top,at.y-player.global_position.y)
		print("  seconds %.1f, longest step %.2f m, height %.1f"%[steps/60.0,leap,top])
		check(steps>90 and steps<1500 and leap<1.0,"It flies the whole way, without a jump")
		check(pieces.out and not suit.worn and pieces.far()<2.4 and pieces.far()>.9 and pieces.solid.collision_layer==1,"It stands beside him and waits (%.2f m)"%pieces.far())
		check(absf(pieces.solid.global_basis.y.y-1.0)<.01 and absf(pieces.place().origin.y-player.global_position.y)<.35,"Upright, on the deck")
		await ticks(120);check(not suit.worn and pieces.out,"It does not put itself on")
		if way.x>0: check(remote.enter(null,true) and player.global_position.distance_to(home)<4.0,"It can be sent again from there");await ticks(50)
	player.aim_collider = pieces.solid;player.aim_valid = true
	check(suit.aimed() and player.interaction_caption()=="TAKE SUIT","Looked at: "+player.interaction_caption())
	suit.toggle();await ticks(3);check(suit.worn and not pieces.out,"TAKE SUIT puts it on")
	# Called from far away it comes the same way.
	suit.staged = true;suit.toggle();await ticks(150);check(pieces.out and not suit.worn,"Taken off, it stands there")
	pieces._anchor = null;pieces.solid.global_position = home+Vector3(80,3,0);suit.call_suit()
	check(pieces.stage=="home","CALL SUIT: it sets off");for unused in 1500:
		if pieces.stage!="home": break
		await physics_frame
	check(pieces.far()<2.4 and not suit.worn,"And waits beside him")
	suit.staged = false
	# From robot to robot, shot down, or his own death.
	check(remote.enter(null,true),"Out again");await ticks(50);player.global_position += Vector3(20,5,0);remote.hull = 1.0;remote.takes_hit(player.global_position+Vector3.UP,60.0);await ticks(3)
	check(not remote.on and not pieces.out and pieces.stage=="","Shot down, it does not fly home")
	remote.suit_wait = 0.0;await ticks(60);check(remote.enter(null,true),"Again");await ticks(50);stats.player_died.emit();await ticks(3)
	check(not remote.on and not suit.worn and not pieces.out,"His death ends it")
	print("SUIT HOME SMOKE: %d checks, %d failures"%[checks,failures]);quit(0 if failures==0 else 1)
