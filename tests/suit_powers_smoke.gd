extends SceneTree
## Suit flight, hand weapons, missiles, sword, dodge roll and weapon wheel.
var player: CharacterBody3D
var director: Node
var suit: Node
var powers: Node
var sword: Node
var dodge: Node
var wheel: Control
var inv: Node
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("PASS  " if ok else "FAIL  ")+label)
func ticks(count: int) -> void:
	for unused in count: await physics_frame
func _initialize() -> void: run.call_deferred()
func look(at: Vector3) -> void:
	for unused in 2:
		var to: Vector3 = at-player.cam_pivot.global_position
		player.rotation.y = atan2(-to.x,-to.z)
		player.cam_pivot.rotation.x = atan2(to.y,Vector2(to.x,to.z).length())
		await ticks(2)
func target(kind: String, distance: float) -> Node3D:
	var robot: Node3D = director.spawn(kind,player.global_position-player.global_basis.z*distance+Vector3.UP*.3)
	robot.set_physics_process(false)
	await ticks(2)
	return robot
func clear() -> void:
	for robot in director.robots(): robot.free()
	await ticks(2)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory");inv.new_game_reset(true)
	root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	await ticks(60)
	director = player.get_node("RobotDirector");suit = player.get_node("ExoSuit");powers = player.get_node("SuitPowers")
	sword = player.get_node("PowerSword");dodge = player.get_node("Dodge");wheel = player.get_node("CanvasLayer/WeaponWheel")
	director.set_process(false);player.get_node("Cinematics").allow = false
	player.cam_mode = 1;player.call("_apply_camera_mode")
	inv.add("Exo Suit",1);inv.add("Power Sword",1);inv.add("Scrap Rifle",1)
	# ---- flight
	suit.toggle()
	var deck := player.global_position.y
	Input.action_press("jump");await ticks(50)
	check(suit.flying and player.global_position.y>deck+1.5,"Holding JUMP lifts the suit into the air")
	await ticks(30);Input.action_release("jump");await ticks(40)
	var height := player.global_position.y
	await ticks(60)
	check(suit.flying and absf(player.global_position.y-height)<.5,"Letting go hovers at the same height (%.2f m drift)"%absf(player.global_position.y-height))
	var shown := 0
	for flame in suit._flames: if flame.visible and flame.is_visible_in_tree(): shown += 1
	check(shown==4,"Flames burn under both boots and both palms (%d)"%shown)
	var foot: Vector3 = suit.boot_at[1.0]
	check(suit._flames[0].to_global(Vector3.UP*.5).distance_to(foot)<.15 and (-suit._flames[0].global_basis.y).normalized().y<-.5,"The boot flame sits on the boot and points down (%.2f m, %s)"%[suit._flames[0].to_global(Vector3.UP*.5).distance_to(foot),-suit._flames[0].global_basis.y])
	Input.action_press("move_forward");Input.action_press("sprint");await ticks(90)
	var speed := Vector2(player.velocity.x,player.velocity.z).length()
	var forward: Vector3 = -(player.get_node("Body") as Node3D).global_basis.z
	check(speed>12.0 and suit.head_way.dot(forward)>.55,"Fast flight leans the body forward (%.1f m/s)"%speed)
	Input.action_release("move_forward");Input.action_release("sprint")
	Input.action_press("jump");await ticks(420);Input.action_release("jump")
	check(player.global_position.y<suit.CEILING+2.5 and player.global_position.y>suit.CEILING-6.0,"Flight stops at medium height (%.1f m)"%player.global_position.y)
	# ---- hand weapons, still in the air
	suit.energy = 100.0;powers.chosen = "Palm Blast"
	var foe := await target("Stalker",12.0);await look(foe.chest())
	var hp: float = foe.health
	powers.wait = 0.0
	var fired: bool = powers.fire();await ticks(14)
	check(fired and foe.health<=hp-20.0,"The palm blast hits what the reticle is on")
	var side: float = powers._side
	await ticks(6)
	check(powers.arm_weight(side)>.9,"The firing arm is raised")
	await process_frame
	var aim: Vector3 = -player.camera.global_basis.z
	check((suit.palm_at[side]-player.global_position).dot(aim)>.25 and suit.palm_way[side].dot(aim)>.75,"The open palm faces the target")
	await ticks(30);powers.fire()
	check(powers._side!=side,"The hands take turns")
	powers.chosen = "Wrist Guns";powers.wait = 0.0;hp = foe.health;powers.press();await ticks(60);powers.release()
	check(foe.health<hp-60.0 or foe.dying,"Wrist guns keep firing while POWER is held")
	await clear();foe = await target("Warden",14.0);await look(foe.chest())
	suit.energy = 100.0;powers.chosen = "Chest Beam";powers.wait = 0.0;hp = foe.health
	check(powers.fire(),"The chest beam starts")
	check(powers.beam_left<=0.0 and powers._charging>0.0,"It draws breath first");await ticks(94)
	check(hp-foe.health>120.0 and powers.beam_left<=0.0,"The beam burns for a second (%d)"%roundi(hp-foe.health))
	suit.energy = 100.0;powers.chosen = "Missiles";powers.wait = 0.0;hp = foe.health
	check(powers.fire(),"Missiles leave the shoulders");await ticks(200)
	check(hp-foe.health>110.0,"Homing missiles find the machine (%d)"%roundi(hp-foe.health))
	await clear()
	# ---- walls stop powers
	var wall := StaticBody3D.new();var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size = Vector3(8,8,.4);shape.shape = box;wall.add_child(shape)
	current_scene.add_child(wall);wall.global_transform = Transform3D(player.global_basis,player.global_position-player.global_basis.z*4.0)
	foe = await target("Stalker",9.0);await look(foe.chest());hp = foe.health
	suit.energy = 100.0;powers.chosen = "Palm Blast";powers.wait = 0.0;powers.fire();await ticks(4)
	check(is_equal_approx(foe.health,hp),"A wall stops the palm blast")
	wall.free();await clear()
	# ---- out of the sea
	var home := player.global_position
	var sea := get_first_node_in_group("ocean")
	suit.flying = false;player.global_position = Vector3(home.x+14.0,.0,home.z+14.0);player.velocity = Vector3.ZERO
	await ticks(90)
	check(player.is_swimming and not suit.flying,"The suit lands in the sea and swims")
	Input.action_press("jump");await ticks(75);Input.action_release("jump")
	var clear_of: float = player.global_position.y-float(sea.get_height(player.global_position))
	check(suit.flying and not player.is_swimming and clear_of>2.0,"Holding JUMP lifts off from the water (%.1f m up)"%clear_of)
	Input.action_press("move_forward");Input.action_press("sprint");await ticks(4);Input.action_release("sprint");await ticks(100)
	var fast := Vector2(player.velocity.x,player.velocity.z).length()
	check(suit.boosting and fast>20.0,"One press of RUN keeps full speed (%.1f m/s)"%fast)
	Input.action_press("sprint");await ticks(4);Input.action_release("sprint");await ticks(90)
	fast = Vector2(player.velocity.x,player.velocity.z).length()
	check(suit.sonic and fast>40.0,"A second press breaks into sonic flight (%.1f m/s)"%fast)
	Input.action_release("move_forward");await ticks(60)
	check(not suit.boosting,"Stopping ends full speed")
	suit.energy = suit.CAPACITY;suit._quiet = 0.0;var full: float = suit.energy
	Input.action_press("jump");await ticks(60);Input.action_release("jump")
	check(full-suit.energy<4.0,"A second of climbing costs little (%.1f of %d)"%[full-suit.energy,int(suit.CAPACITY)])
	player.global_position = home+Vector3.UP;player.velocity = Vector3.ZERO;await ticks(3)
	# ---- bars only over what can hurt the survivor
	var hud: Node = player.get_node("CanvasLayer").find_children("*","Control",true,false).filter(func(node: Node) -> bool: return node.has_method("_watch_beasts"))[0]
	check(hud.BEAST_TOP.has("Boar") and hud.BEAST_TOP.has("Crocodile") and hud.BEAST_TOP.has("Shark") and hud.BEAST_TOP.size()==3,"Only dangerous animals carry a health bar")
	check(is_equal_approx(suit.bite(10.0),.8),"A bite hardly gets through the suit")
	# ---- plasma on each surface
	var plasma: Node = director.effects.plasma()
	# flames need something to lie on
	var floor_body := StaticBody3D.new();var floor_shape := CollisionShape3D.new();var slab := BoxShape3D.new();slab.size = Vector3(20,1,20);floor_shape.shape = slab;floor_body.add_child(floor_shape)
	current_scene.add_child(floor_body);floor_body.global_position = Vector3(300,4.5,300);await ticks(2)
	for kind in ["water","ground","wood","stone","flesh","metal","built"]: plasma.burst(kind,{"normal":Vector3.UP,"collider":player},Vector3(300,5,300),1.0)
	check(plasma.burning()>=3,"Plasma leaves fire on ground and wood (%d)"%plasma.burning())
	floor_body.queue_free()
	director.effects.surfaces.pits._process(400.0);director.effects.surfaces.pits._process(400.0)
	# ---- pits
	var surfaces: Node = director.effects.surfaces
	surfaces.pit(Vector3(200,1,200),Vector3.UP,1.0)
	check(surfaces.pits.open_count()==1,"A power blast opens a pit")
	for pass_of in 3: surfaces.pits._process(surfaces.pits.STAYS)
	check(surfaces.pits.open_count()==0,"The pit closes once nobody looks")
	# ---- back on the deck
	Input.action_press("move_down");await ticks(30)
	var falling: bool = suit.flying and player.velocity.y<-3.0
	Input.action_release("move_down")
	check(falling,"DIVE sinks while flying")
	suit.toggle();player.global_position = get_first_node_in_group("raft").global_position+Vector3.UP*2.0;player.velocity = Vector3.ZERO;await ticks(80)
	check(player.is_on_floor() and not suit.flying,"Without the suit the survivor stands on the raft")
	# ---- dodge
	var from := player.global_position
	check(dodge.start(),"DODGE rolls");await ticks(8)
	hp = root.get_node("Stats").health;director.hurt_player(from+Vector3(0,0,-5),20.0)
	check(is_equal_approx(root.get_node("Stats").health,hp) and dodge.evaded==1,"Nothing hits during the roll")
	await ticks(50)
	check(not dodge.rolling() and Vector2(player.global_position.x-from.x,player.global_position.z-from.z).length()>.4 and player.is_on_floor(),"The roll carries the survivor away")
	director.hurt_player(from+Vector3(0,0,-5),20.0)
	check(root.get_node("Stats").health<hp,"After the roll hits count again")
	# ---- sword
	player.get_node("SurvivalServices").equip_owned("Power Sword");await ticks(6)
	check(player.active_item=="Power Sword" and player.interaction_caption()=="SWING","The Power Sword is held and USE says SWING (%s, %s)"%[player.active_item,player.interaction_caption()])
	player.get_node("Firearms").set_physics_process(false)
	foe = await target("Stalker",2.1);foe.global_position.y = player.global_position.y-.7;await look(foe.chest());hp = foe.health
	check(sword.swing(),"USE swings (blocked %s, floor %s)"%[player.get_node("Firearms").blocked(),player.is_on_floor()]);await ticks(40)
	check(foe.health<hp-15.0,"The cut lands (%d)"%roundi(hp-foe.health))
	sword.swing();await ticks(32);sword.swing();await ticks(60)
	check(sword.swings==3 and sword.combo==2,"Three cuts chain")
	player.get_node("SurvivalEquipment").set_aiming(true);await ticks(20)
	hp = root.get_node("Stats").health;director.hurt_player(foe.global_position,20.0)
	check(hp-root.get_node("Stats").health<6.0,"The raised blade turns most of a hit")
	player.get_node("SurvivalEquipment").set_aiming(false);await clear()
	# ---- wheel
	suit.toggle();await ticks(2)
	check(wheel.show_wheel() and Engine.time_scale<.1,"The weapon wheel almost stops time")
	var spots := {}
	for index in wheel.entries.size():
		var middle: float = (wheel.entries[index].from+wheel.entries[index].to)*.5
		if wheel.at(wheel._centre()+Vector2.from_angle(middle)*wheel._radius()*.8)==index: spots[wheel.entries[index].id] = index
	check(spots.size()==wheel.entries.size() and spots.has("Missiles") and spots.has("Scrap Rifle"),"Every slice answers to its own place (%d)"%spots.size())
	wheel.pick = spots["Missiles"];wheel.close(true)
	check(powers.chosen=="Missiles" and is_equal_approx(Engine.time_scale,1.0),"Choosing a power closes the wheel and time runs again")
	wheel.show_wheel();wheel.pick = spots["Scrap Rifle"];wheel.close(true);await ticks(2)
	check(player.active_item=="Scrap Rifle","The wheel puts a gun in the hand")
	check(player.get_node("Firearms").reach_left(100.0,110.0)<.55 and player.get_node("Firearms").reach_left(10.0,110.0)>.99,"Bullets weaken with distance")
	print("SUIT POWERS SMOKE: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
