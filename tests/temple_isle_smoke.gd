extends SceneTree
## Temple Isle in the real main scene with isolated storage: the buried temple's
## root gate and four lamps, the light that saves the survivor once in a fight,
## the good and bad wild fruit and the jungle round the court. The "in play"
## checks press the real use control instead of calling the temple directly.
const FOOD := preload("res://scripts/food_rules.gd")
# Loaded once the autoloads exist: both name Inventory.
var FRUIT: GDScript
var GUIDE: GDScript
var checks := 0
var failures := 0
var player: CharacterBody3D
var inv: Node
var stats: Node
var progress: Node
var tools: Node
var temple: Node3D

func _initialize() -> void:
	create_timer(240.0,true,false,true).timeout.connect(func() -> void: push_error("FAIL: timed out");quit(1))
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value: print("PASS: "+message)
	else: failures += 1;push_error("FAIL: "+message)
func frames(count: int=3) -> void:
	for unused in count: await physics_frame
func equip(item: String) -> void:
	if not inv.has(item,1): inv.add(item,1)
	if player.active_item!=item: player.get_node("SurvivalServices").equip_owned(item)
	await frames(3)
func light_torch() -> void:
	await equip("Burning Torch")
	progress.legacy_torch = false;progress.torch_fuel = 600.0
	progress.torch_end_time = preload("res://scripts/torch_cycle.gd").next_dawn(player)
## Stand beside something and look level at its side, as a survivor would.
func aim(node: Node3D, height: float) -> void:
	player.global_position = node.global_position+Vector3(0,1.0,1.8)
	player.aim_valid = true;player.aim_collider = node;player.aim_point = node.global_position+Vector3(0,height,.4)
	player.aim_normal = Vector3.BACK;player.aim_distance = 1.6
## A press is only "just pressed" from the next physics frame on, as in play.
func press_use() -> void:
	Input.action_press("interact");await physics_frame
	if not Input.is_action_just_pressed("interact"): push_error("FAIL: the test press was not seen");failures += 1
	player.call("_handle_pickup");Input.action_release("interact")
## One press of the use control, followed through to the tool's contact.
func swing(node: Node3D, height: float) -> void:
	tools.cancel();tools.cooldown = 0.0
	aim(node,height);await press_use()
	tools.advance(.6);tools.advance(.6)
	await frames(2)

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	FRUIT = load("res://scripts/wild_fruits.gd");GUIDE = load("res://scripts/item_guide.gd")
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory");inv.new_game_reset(true);inv.infinite = false
	stats = root.get_node("Stats");stats.enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	var isle := current_scene.get_node("TempleIsle") as Node3D
	var deadline := Time.get_ticks_msec()+150000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if isle.prepared and player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	check(isle.prepared and str(isle.get_meta("map_label",""))=="Temple Isle","Temple Isle gets prepared")
	if not isle.prepared: quit(1);return
	await frames(10)
	player.set_process(false);player.set_physics_process(false)
	player.cam_mode = 0;player.call("_apply_camera_mode")
	progress = player.get_node("SurvivalProgression");progress.set_process(false)
	tools = player.get_node("SurvivalTools");tools.set_physics_process(false)
	player.get_node("StoryMissions").set_process(false)
	player.get_node("SurvivalAction").set_process(false)
	player.get_node("RainSystem").call("stop_rain")
	var director: Node = player.get_node("RobotDirector");director.set_process(false)
	temple = isle.get_node("BuriedTemple")
	temple.set_process(false)
	check(temple.lamps.size()==4 and is_instance_valid(temple.gate),"The temple stands with its root gate and four lamps")
	check(temple.lamps.all(func(lamp: Node) -> bool: return not lamp.burning),"Every lamp starts dark")
	# ---- the jungle
	var trees := isle.get_node("Jungle").get_children().filter(func(node: Node) -> bool: return str(node.name).begins_with("JungleTree"))
	check(trees.size()>=40,"The jungle has at least 40 trees (%d)"%trees.size())
	check(trees.all(func(tree: Node3D) -> bool: return maxf(absf(tree.position.x),absf(tree.position.z))>temple.WALL),"No tree stands inside the temple court")
	# ---- wild fruit
	check(FRUIT.KINDS.size()==6,"There are exactly six kinds of wild fruit")
	var safe: Array = FRUIT.KINDS.keys().filter(func(kind: String) -> bool: return FRUIT.KINDS[kind].safe)
	var unsafe: Array = FRUIT.KINDS.keys().filter(func(kind: String) -> bool: return not FRUIT.KINDS[kind].safe)
	check(safe.size()==3 and safe.all(func(kind: String) -> bool: return FOOD.effects(kind).size()==3 and FOOD.effects(kind)[2]>0),"Three fruits are safe and give health")
	check(unsafe.size()==3 and unsafe.all(func(kind: String) -> bool: return FOOD.effects(kind).size()==3 and FOOD.effects(kind)[2]<0),"Three fruits are unsafe and cost health")
	var advice := {}
	for kind in FRUIT.KINDS: advice[GUIDE.quick_action(kind)] = true
	check(advice.size()==1 and FRUIT.KINDS.keys().all(func(kind: String) -> bool: return GUIDE.nutrition(kind).is_empty() and not GUIDE.purpose(kind).is_empty() and not GUIDE.purpose(kind).to_lower().contains("poison")),"The bag describes each fruit without saying which are poisonous")
	var bushes := get_nodes_in_group("wild_fruit")
	var kinds := {}
	for bush in bushes: kinds[bush.kind] = true
	check(kinds.size()==6,"All six fruits grow on the island")
	var bush := bushes[0] as Node3D
	var owned: int = inv.total(bush.kind)
	aim(bush,1.0);var hung: int = bush.hanging();player.global_position.z -= .75;await press_use()
	check(inv.total(bush.kind)==owned+1 and bush.hanging()<hung and bush.ripe,"In play: a hand takes one fruit at a time (%d of %d left)"%[bush.hanging(),hung])
	for pick in 40: bush._busy_until = 0;bush.interact_survival(player)
	check(bush.hanging()>0 and "REACH" in bush.interaction_caption(),"The far side is out of reach (%d left)"%bush.hanging())
	for side in 8:
		player.global_position = bush.global_position+Vector3(cos(side*TAU/8),1.0,sin(side*TAU/8))*Vector3(.95,1,.95)
		for pick in 40: bush._busy_until = 0;bush.interact_survival(player)
	check(bush.hanging()==0 and bush.interaction_caption()=="NO RIPE FRUIT YET","Walking round it picks the bush empty (%d left)"%bush.hanging())
	# ---- the root gate
	var gate: StaticBody3D = temple.gate
	var story := player.get_node("SurvivalProgression")
	story.level = 3
	check(not gate.is_awake() and gate.interaction_caption()=="SEALED · DEFEAT THE ROOT KING" and "ROOT KING" in gate.instruction() and not "LEVEL" in gate.instruction(),"Before its chapter the gate says what opens it")
	check(gate.shake_tree(65.0,player.global_position,gate.global_position+Vector3.UP*1.4,"plasma") and gate.left==5 and gate.roots.any(func(root: Node) -> bool: return root.material_overlay!=null),"Plasma visibly burns the sealed roots, but they stay")
	check(not gate.tool_hit(player,"Axe") and gate.left==5,"No blade opens the gate before its chapter")
	story.level = gate.level_needed()
	check(gate.is_awake() and "PLASMA" in gate.instruction(),"In its chapter the gate says what opens it")
	gate.shake_tree(65.0,player.global_position,gate.global_position+Vector3.UP*1.4,"plasma")
	check(gate.left==4,"One plasma blast burns roots away")
	gate.shake_tree(80.0,player.global_position,gate.global_position+Vector3.UP*1.4,"blade")
	check(gate.left==3,"The sword cuts them too")
	gate.left = 5
	await equip("Axe")
	await swing(gate,1.3)
	check(gate.left==4,"In play: one Axe swing at the root gate cuts it (roots left %d/5)"%gate.left)
	gate.left = 5
	check(not gate.tool_hit(player,"Shovel") and gate.left==5,"A shovel does not cut the gate roots")
	aim(gate,1.3)
	for hit in 4: gate.tool_hit(player,"Axe")
	check(gate.collision_layer!=0 and not temple.done("temple:gate"),"Four Axe hits leave the gate shut")
	check(gate.tool_hit(player,"Axe") and gate.collision_layer==0 and temple.done("temple:gate"),"The fifth Axe hit opens the gate")
	# ---- the covered lamps
	for data in [[2,"Axe","Shovel"],[3,"Shovel","Axe"]]:
		var lamp: StaticBody3D = temple.lamps[data[0]]
		check(lamp.cover==data[1] and lamp.left==3,"Lamp %d needs the %s"%[data[0],data[1]])
		await equip(data[1])
		await swing(lamp,.8)
		check(lamp.left==2,"In play: one %s swing clears part of lamp %d (left %d/3)"%[data[1],data[0],lamp.left])
		lamp.left = 3
		check(not lamp.tool_hit(player,data[2]) and lamp.left==3,"The wrong tool does nothing to lamp %d"%data[0])
		lamp.tool_hit(player,data[1]);lamp.tool_hit(player,data[1])
		check(lamp.cover==data[1],"Two hits are not enough for lamp %d"%data[0])
		check(lamp.tool_hit(player,data[1]) and lamp.cover.is_empty() and temple.done("temple:clear%d"%data[0]),"The third hit uncovers lamp %d"%data[0])
	# ---- lighting
	await equip("Axe")
	var first: StaticBody3D = temple.lamps[0]
	aim(first,1.2);first.interact_survival(player)
	check(not first.burning,"A lamp cannot be lit without a burning torch")
	await light_torch()
	aim(first,1.2)
	check(player.interaction_caption()=="LIGHT THE LAMP","In play: a burning torch aimed at a lamp offers LIGHT THE LAMP (shows %s)"%player.interaction_caption())
	await press_use()
	check(first.burning,"In play: the use control lights the lamp with a burning torch")
	player.get_node("FireActions").cancel()
	for index in 3:
		await light_torch()
		var lamp: StaticBody3D = temple.lamps[index]
		aim(lamp,1.2);lamp.interact_survival(player)
		check(lamp.burning and temple.done("temple:lamp%d"%index),"Lamp %d is lit and remembered"%index)
	check(temple._age<0.0 and not temple.done("story:temple_light"),"Three lamps do not call the light")
	await light_torch()
	stats.reset();stats.change_health(-60.0)
	aim(temple.lamps[3],1.2);temple.lamps[3].interact_survival(player)
	check(temple.lamps[3].burning and temple._age>=0.0,"The fourth lamp calls the light")
	temple._process(3.9)
	check(not temple.done("story:temple_light"),"The light takes a few seconds to reach the survivor")
	temple._process(.2)
	check(temple.done("story:temple_light") and int(progress.events.get("light_ward",0))==1,"The light records story:temple_light and leaves its ward")
	check(is_equal_approx(stats.health,100.0),"The light heals the survivor")
	# ---- the ward
	stats.reset()
	director.hurt_player(player.global_position+Vector3.FORWARD,500.0)
	check(is_equal_approx(stats.health,45.0),"The light lifts the survivor up from a deadly hit")
	director.hurt_player(player.global_position+Vector3.FORWARD,500.0)
	check(stats.health<=0.0,"It does not save twice in the same fight")
	await frames(3)
	stats.reset();director._fight_quiet = 31.0;director._process(.05)
	director.hurt_player(player.global_position+Vector3.FORWARD,500.0)
	check(is_equal_approx(stats.health,45.0),"After the fight goes quiet the ward works once more")
	print("TEMPLE ISLE: %d checks, %d failures"%[checks,failures])
	current_scene.queue_free();await frames(5)
	quit(1 if failures else 0)
