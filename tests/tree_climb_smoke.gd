extends SceneTree
## Climbing step by step, leaping off, falls that hurt by height, ripening
## fruit, and every way of getting it: hand, shaking, stone, bullet, felling.
var TREES
var CROWN
var CLIMBER
var checks := 0
var failures := 0
var player: CharacterBody3D
var climber: Node
var tree: StaticBody3D

## Loaded late: these scripts use the autoloads, which a test starts before.
func _initialize() -> void: call_deferred("_start")
func _start() -> void:
	TREES = load("res://scripts/tree_species_visual.gd");CROWN = load("res://scripts/fruit_crown.gd");CLIMBER = load("res://scripts/tree_climber.gd")
	_run()
func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: print("PASS: "+label)
	else: failures += 1;push_error("FAIL: "+label)
func frames(count: int) -> void:
	for unused in count: await physics_frame
func until(test: Callable, limit: int = 400) -> bool:
	for unused in limit:
		if test.call(): return true
		await physics_frame
	return false
func plant(kind: String, at: Vector3, scale: float) -> StaticBody3D:
	var made = load("res://scripts/biome_resource.gd").new();made.required_tool = "Axe";made.resource_id = "test:"+kind;made.rewards = {"Wood":6}
	var visual := Node3D.new();var look: Node3D = TREES.build(kind,0,false);look.scale = Vector3.ONE*scale;visual.add_child(look);made.add_child(visual);made.visual = visual
	if TREES.GROWN[kind].has("fruit"): made.fruit = TREES.GROWN[kind].fruit;look.add_child(CROWN.create(made.fruit,TREES.fruit_spots(kind,0),7))
	made.climb = TREES.climb_shape(kind,scale);made.tree_height = 6.0
	var shape := CollisionShape3D.new();var trunk := CylinderShape3D.new();trunk.radius = .42;trunk.height = 4.0;shape.shape = trunk;shape.position.y = 1.9
	made.add_child(shape);current_scene.add_child(made);made.global_position = at;return made
func face(at: Vector3) -> void:
	var to: Vector3 = at-player.camera.global_position
	player.rotation.y = atan2(-to.x,-to.z);player.cam_pivot.rotation.x = 0
	await frames(3)
	to = at-player.camera.global_position
	player.cam_pivot.rotation.x = clampf(atan2(to.y,Vector2(to.x,to.z).length()),-1.2,1.4)
	await frames(3)
func climb_to(height: float) -> void:
	Input.action_press("move_forward")
	for unused in 1500:
		if climber.height>=height or not climber.active: break
		root.get_node("Stats").set("health",100.0);player.get_node("SurvivalProgression").stamina = 100.0
		await physics_frame
	Input.action_release("move_forward")
	await until(func(): return climber.way==0,60)

func _run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	create_timer(170).timeout.connect(func(): push_error("FAIL: timeout");quit(1))
	var stats := root.get_node("Stats");stats.set("enabled",false)
	var bag := root.get_node("Inventory")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	for child in scene.get_children():
		if str(child.name) not in ["Player","Sky3D"]: scene.remove_child(child);child.free()
	var packed := PackedScene.new();packed.pack(scene);scene.free()
	change_scene_to_packed(packed);await scene_changed
	player = current_scene.get_node("Player");climber = player.get_node("TreeClimber")
	var ground := StaticBody3D.new();var collider := CollisionShape3D.new();var box := BoxShape3D.new();box.size = Vector3(80,1,80)
	collider.shape = box;ground.add_child(collider);current_scene.add_child(ground);ground.position.y = -.5
	player.global_position = Vector3(0,1.0,1.35);player.velocity = Vector3.ZERO
	tree = plant("Mango",Vector3.ZERO,1.55)
	player.cam_mode = 0;player.call("_apply_camera_mode")
	await until(func(): return player.restoration_complete,600)
	player.restoration_complete = true
	await frames(260)
	# --- getting on, one step a press
	await face(Vector3(0,1.6,0))
	check(climber.can_start(),"A tree in front of the survivor can be climbed")
	climber.press();check(climber.active and player.cam_mode==1,"CLIMB takes hold of the trunk and shows the body")
	await until(func(): return climber.way==0 and climber._queued==0,120)
	var first: float = climber.height
	var stamina: float = player.get_node("SurvivalProgression").stamina
	climber.press();await frames(2);await until(func(): return climber.way==0 and climber._queued==0,120)
	check(absf(climber.height-first-CLIMBER.STEP)<.02,"One press gains exactly one step")
	check(player.get_node("SurvivalProgression").stamina<stamina,"A step costs strength")
	# --- the hands stay on the bark
	var fixed: Vector3;var slip := 0.0;var on_bark := true
	climber.press();await frames(2);fixed = climber.hand(-climber._mover)
	while climber.way!=0:
		slip = maxf(slip,climber.hand(-climber._mover).distance_to(fixed))
		for side in [1,-1]:
			var hand: Vector3 = climber.hand(side);var middle: Vector3 = climber.core(hand.y)
			if Vector2(hand.x-middle.x,hand.z-middle.z).length()>climber.radius_at(climber.height+1.3)+.2: on_bark = false
		await physics_frame
	check(slip<.02 and on_bark,"The holding hand does not slide while the other reaches (%.3f)"%slip)
	var turn: float = climber.angle
	Input.action_press("move_right");await frames(30);Input.action_release("move_right")
	check(absf(climber.angle-turn)>.2,"Sideways goes round the trunk")
	Input.action_press("move_back");await frames(8);Input.action_release("move_back");await until(func(): return climber.way==0,80)
	check(climber.height<first+CLIMBER.STEP*2.0-.1,"Down goes back a step")
	# --- in the crown
	await climb_to(9.0)
	check(climber.active and climber.height>climber.shape().top-CLIMBER.STEP,"Holding up climbs to the crown at %.1f m"%climber.height)
	var crown: Node3D = climber.crown()
	check(crown!=null and crown.ages.size()>6,"The mango tree bears fruit")
	for index in crown.ages.size(): crown.ages[index] = .30
	crown.ages[0] = .8;crown._places[0].origin = crown.to_local(player.global_position+Vector3(.5,1.2,0))
	var had := _have(bag)
	check(climber.caption()=="PICK MANGO","A fruit within reach can be picked")
	climber.use();check(_have(bag)==had+1 and crown.ages[0]<=0.0,"Picking takes that one fruit and leaves a bare stalk")
	for index in crown.ages.size(): crown.ages[index] = .8;crown._places[index].origin += Vector3(0,6,0)
	check(climber.caption()=="SHAKE BRANCH","Out of reach the branch can be shaken")
	climber.use();await frames(3);check(get_nodes_in_group("fallen_fruit").size()>0,"Shaking brings ripe fruit down")
	for index in crown.ages.size(): crown._places[index].origin -= Vector3(0,6,0)
	await frames(200)
	var rested := 0
	for fruit in get_nodes_in_group("fallen_fruit"):
		if fruit._resting and fruit.global_position.y<.4 and fruit.global_position.y>-.1: rested += 1
	check(rested==get_nodes_in_group("fallen_fruit").size(),"Fallen fruit comes to rest on the ground")
	# --- leap: outward, and the harm follows the height
	stats.set("health",100.0)
	var from := player.global_position;Input.action_press("jump");await frames(2);Input.action_release("jump")
	check(not climber.active and player.velocity.y>1.0,"JUMP leaps off the tree")
	await until(func(): return player.is_on_floor(),300);await frames(3)
	var away := Vector2(player.global_position.x-from.x,player.global_position.z-from.z).length()
	check(away>1.5,"The leap carries the survivor clear of the trunk (%.1f m)"%away)
	check(player.cam_mode==0,"The chosen camera view comes back")
	check(CLIMBER.fall_harm(2.9,1.0)==0.0 and CLIMBER.fall_harm(5.0,1.0)>8.0 and CLIMBER.fall_harm(7.0,1.0)>CLIMBER.fall_harm(5.0,1.0)*1.8 and CLIMBER.fall_harm(9.6,1.0)>=100.0,"Falls: none under 3 m, worse with height, deadly near 10 m")
	for drop in [[2.0,false],[6.0,true]]:
		stats.set("health",100.0);player.velocity = Vector3.ZERO;player.global_position = Vector3(12,.95,12);await frames(20)
		player.global_position.y += drop[0]*.5;await frames(1);player.global_position.y += drop[0]*.5;await frames(1)
		player.velocity = Vector3.ZERO;await until(func(): return player.is_on_floor(),300);await frames(3)
		check((float(stats.get("health"))<99.0)==drop[1],"A %.0f m drop %s (health %.0f)"%[drop[0],"hurts" if drop[1] else "does no harm",stats.get("health")])
	check(climber.leg_factor()<1.0,"A hard landing leaves the survivor limping")
	stats.set("health",100.0)
	# --- ripening
	for index in crown.ages.size(): crown.ages[index] = .30
	crown.ages[1] = .9995;var before := get_nodes_in_group("fallen_fruit").size()
	crown._tick = 2.0;crown._process(.1);check(get_nodes_in_group("fallen_fruit").size()==before+1,"Only a fruit past its time falls by itself")
	check(CROWN.LIFE*(1.0-CROWN.RIPE)>900.0,"Ripe fruit hangs for a quarter of an hour or more")
	# --- stone and bullet
	for index in crown.ages.size(): crown.ages[index] = .8
	player.global_position = Vector3(0,.95,7.0);bag.add("Stone",3);player.active_item = "Stone";await frames(10)
	var goal := 0
	for index in crown.ages.size():
		if crown.spot(index).z>crown.spot(goal).z: goal = index
	await face(crown.spot(goal))
	check(climber.can_throw(),"A stone in the hand can be thrown")
	check(climber.throw_target().distance_to(crown.spot(goal))<1.2,"The throw goes for the fruit under the crosshair")
	before = get_nodes_in_group("fallen_fruit").size();climber.throw_stone()
	check(await until(func(): return get_nodes_in_group("fallen_fruit").size()>before,120),"The stone knocks the fruit out of the tree")
	await until(func(): return get_nodes_in_group("debris").any(func(n): return n.get("item_name")=="Stone"),500)
	check(get_nodes_in_group("debris").any(func(n): return n.get("item_name")=="Stone"),"The stone lies on the ground to be picked up again")
	for index in crown.ages.size(): crown.ages[index] = .8
	var at: Vector3 = crown.spot(goal);var eye: Vector3 = player.camera.global_position
	check(CROWN.strike(self,eye,eye+(at-eye)*1.4,Vector3.ZERO,.045) and crown.ages.count(.8)<crown.ages.size(),"A bullet through a fruit cuts it loose")
	check(not CROWN.strike(self,eye,eye+Vector3(0,-1,3),Vector3.ZERO,.045),"A bullet that misses brings nothing down")
	# --- felling
	for index in crown.ages.size(): crown.ages[index] = .8
	before = get_nodes_in_group("fallen_fruit").size();had = _have(bag)
	tree.health = 1;tree._wounds = 129.0;tree.shake_tree(5.0,player.global_position)
	check((tree.climb_shape() as Dictionary).is_empty(),"A felled tree cannot be climbed")
	check(await until(func(): return get_nodes_in_group("fallen_fruit").size()>before+5,700),"The fruit of a felled tree lies around its crown")
	check(_have(bag)==had,"Felling puts wood in the bag but no fruit")
	print("%d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)

func _have(bag: Node) -> int: return bag.total("Mango")
