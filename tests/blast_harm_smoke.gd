extends "land_building_smoke.gd"
## A blast beside something hurts it, less than a hit and less with distance.
class Dummy extends CharacterBody3D:
	var got := 0.0
	func take_power(amount: float, _from: Vector3) -> void: got += amount
	func take_damage(amount: float, _by: Node = null) -> void: got += amount
func look(at: Vector3) -> void:
	for unused in 3:
		var to: Vector3 = at-player.cam_pivot.global_position
		player.rotation.y = atan2(-to.x,-to.z)
		player.cam_pivot.rotation.x = atan2(to.y,Vector2(to.x,to.z).length())
		await frames(2)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	inv = root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	await ready_scene()
	player.get_node("RobotDirector").set_process(false);player.get_node("Cinematics").allow = false
	var powers := player.get_node("SuitPowers");var guns := player.get_node("Firearms")
	inv.add("Exo Suit",1);player.get_node("ExoSuit").toggle();player.cam_mode = 0;player.call("_apply_camera_mode")
	player.set_physics_process(false);player.global_position = Vector3(0,320,0)
	var body := Dummy.new();var shape := CollisionShape3D.new();var ball := SphereShape3D.new();ball.radius = .5
	shape.shape = ball;shape.position.y = .38;body.add_child(shape);body.collision_layer = 1;body.add_to_group("huntable_animal")
	player.get_parent().add_child(body)
	var got := {}
	for weapon in ["Palm Blast","Arc Cannon"]:
		for off in [0.0,1.6,6.0]:
			body.global_position = Vector3(0,320,-20);await frames(3)
			body.got = 0.0;await look(body.global_position+Vector3(off,.38,0))
			if weapon=="Palm Blast":
				player.get_node("ExoSuit").energy = 200.0;powers.chosen = weapon;powers.wait = 0.0;powers.fire()
			else:
				inv.add(weapon,1);player.active_item = weapon;guns.loaded[weapon] = 5;guns.cooldown = 0.0;guns.bloom = 0.0
				check(guns.fire(),"The Arc Cannon fires")
			await frames(60);got[off] = body.got
		print(weapon," ",got)
		check(got[0.0]>50.0,"%s: a true hit counts in full"%weapon)
		check(got[1.6]>10.0 and got[1.6]<got[0.0],"%s: a near miss hurts, but less"%weapon)
		check(got[6.0]==0.0,"%s: far beside does nothing"%weapon)
	var harm := preload("res://scripts/blast_harm.gd");body.got = 0.0
	harm.apply(player,body.global_position+Vector3(2.0,.38,0),5.0,100.0);var close: float = body.got;body.got = 0.0
	harm.apply(player,body.global_position+Vector3(4.5,.38,0),5.0,100.0)
	check(close>body.got and body.got>0.0,"The harm falls with distance (%.0f, %.0f)"%[close,body.got])
	print("BLAST HARM SMOKE: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
