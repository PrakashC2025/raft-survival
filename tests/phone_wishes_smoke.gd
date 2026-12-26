extends SceneTree
## The chart mark and the lasting arrow, birds that scatter, dolphins that can be
## hunted, whole-bag moves, the long flight, the target lock, the reload and pits
## that open only in open ground.
var checks := 0
var failures := 0
func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok: failures += 1;push_error("FAIL: "+what)
func _initialize() -> void: run.call_deferred()
func frames(count: int) -> void:
	for frame in count: await physics_frame
func run() -> void:
	root.size = Vector2i(1280,720);var inv := root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player: CharacterBody3D = get_first_node_in_group("player")
	for frame in 2500:
		await process_frame
		if player.restoration_complete: break
	player.get_node("Cinematics").allow = false;player.get_node("CanvasLayer/MobileControls").force_show = true;await frames(30)
	var hud: Control = player.get_node("CanvasLayer/SurvivalHUD");var mark: Control = player.get_node("CanvasLayer/OwnMark");var arrow: Control = player.get_node("CanvasLayer/NovaPointer")
	# ------------------------------------------------ the chart
	hud._map_open = true;hud.visible = true;hud._compute_layout();await process_frame
	var spot: Vector2 = hud._map_center+Vector2(.3,-.35)*hud._map_plot_radius;hud._tap_mark(spot)
	check(mark.following() and hud._map_point(mark.target).distance_to(spot)<hud._map_plot_radius*.08,"A tap on the chart sets a mark there")
	var saved: Variant = mark.save_mark();mark.drop();mark.load_mark(saved);check(mark.following(),"The mark is saved")
	mark.load_mark(["x",1,2]);check(mark.following(),"A broken record is ignored")
	hud._tap_mark(hud._map_point(mark.target));check(not mark.following(),"A tap on the mark takes it away")
	hud._tap_mark(spot);hud._map_open = false;await frames(20);check(mark.following() and mark._shown>0.0,"The arrow shows the way")
	var home := player.global_position;player.set_physics_process(false);player.global_position = Vector3(mark.target.x+4,home.y,mark.target.z);await frames(20)
	check(not mark.following(),"There, the mark is done");player.global_position = home
	# ------------------------------------------------ NOVA's arrow
	arrow.follow("story");await frames(4)
	if arrow.following():
		var to: Vector3 = arrow.target;player.global_position = home+(home-to).normalized()*130.0;await frames(40);arrow._clock += 400.0
		check(arrow.following(),"NOVA's arrow stays when the survivor goes another way");player.global_position = home;await frames(20)
	arrow.drop()
	# ------------------------------------------------ birds
	var flock: Node3D = current_scene.get_node("OceanBirds")
	for frame in 400:
		await physics_frame
		if flock._birds[0].root.visible: break
	var lead: Node3D = flock._birds[0].root;var suit: Node = player.get_node("ExoSuit")
	flock._startle(lead.global_position,lead.global_position+Vector3(3,-2,1));var before := [];for bird in flock._birds: before.append(bird.root.global_position)
	await frames(100);var ways := []
	for index in flock._birds.size(): if flock._birds[index].off.length()>3.0: ways.append((flock._birds[index].off as Vector3).normalized())
	var apart := 0.0
	for a in ways: for b in ways: apart = maxf(apart,a.angle_to(b))
	check(ways.size()>=5 and apart>.35,"Startled birds fly apart (%d, %.2f)"%[ways.size(),apart])
	flock._pass_age = 43.9
	var seen := true;var eye: Camera3D = player.camera;eye.set_process(false)
	for frame in 60:
		player.global_position = lead.global_position+Vector3(0,-4,30);await physics_frame;seen = seen and lead.visible
	check(seen,"Followed birds do not vanish");player.global_position = home;await frames(5)
	# ------------------------------------------------ dolphins
	var life: Node = null
	for node in get_nodes_in_group("huntable_animal"): if node.get("species")=="Dolphin": life = node.get_parent().get_parent()
	life = current_scene.find_child("SeaLife",true,false) if life==null else life
	check(life!=null and life.call_pod(),"A pod comes")
	await frames(6);var nearest := INF
	for frame in 500:
		await physics_frame;for one in life._living(): nearest = minf(nearest,one.at.distance_to(player.global_position))
	check(nearest>6.0,"Dolphins keep their distance (%.1f m)"%nearest)
	var one: Dictionary = life._living()[0];var body: Area3D = one.node.get_node("Target");await frames(2)
	check(body.collision_layer==2 and player.get_node("Firearms").solid(body),"A shot can hit one")
	body.take_damage(18.0,player);body.take_damage(18.0,player);await frames(3)
	var dead: Array = get_nodes_in_group("animal_carcass").filter(func(c: Node) -> bool: return c.species=="Dolphin")
	check(dead.size()==1 and not one.node.visible,"Two pistol shots kill it")
	await frames(150)
	check(dead[0].floating and absf(dead[0].global_position.y)<1.6 and load("res://scripts/floating_things.gd").loose(dead[0]),"It floats and can be collected (%.1f)"%dead[0].global_position.y)
	var other: Dictionary = life._living()[0];load("res://scripts/blast_harm.gd").apply(player,other.at+Vector3(2,0,0),6.0,125.0);await frames(2)
	check(not other.node.visible,"A blast beside one kills it, too")
	# ------------------------------------------------ storage
	var service: Node = player.get_node("SurvivalServices");var box: Node3D = load("res://scenes/storage_box.tscn").instantiate();current_scene.add_child(box);box.global_position = player.global_position+Vector3(0,0,-1.2);await frames(2)
	for item in ["Wood","Stone","Metal"]: inv.add(item,7)
	service.open_storage(box);var had: int = inv.total("Stone")
	check(service.menu_open and box.contents.size()>=24,"The box opens")
	var moved: int = service.move_all(true);var bag_left := 0
	for index in range(inv.BAG_START,inv.SLOT_COUNT): bag_left += int(not inv.slots[index].is_empty())
	check(moved>0 and bag_left==0 or box.contents.all(func(e: Dictionary) -> bool: return not e.is_empty()),"PUT ALL empties the bag into it (%d, %d left)"%[moved,bag_left])
	service.move_all(false);check(inv.total("Stone")==had,"TAKE ALL brings everything back");service.close_menu();box.queue_free()
	# ------------------------------------------------ flight
	suit.energy = suit.CAPACITY;var used: float = suit.energy
	suit.rush = 1.0;suit.jetting = false;Engine.max_fps = 0
	suit._use((.18+.30)*60.0);used -= suit.energy;check(used<30.0,"A minute of fast flight costs %d %%"%roundi(used/2.0))
	# ------------------------------------------------ reload
	var guns: Node = player.get_node("Firearms");player.set_physics_process(true);inv.add("Scrap Rifle",1);inv.add("Ammo Clip",5)
	for index in 6:
		if inv.slot_item(index)=="Scrap Rifle": player.active_slot = index
	player.set("active_item","Scrap Rifle");player.call("_update_hand_item") if player.has_method("_update_hand_item") else null
	guns.loaded["Scrap Rifle"] = 0;await frames(4)
	if guns.gun()=="Scrap Rifle" and guns.start_reload():
		var gone := false;var hand := 0.0;var highest := 0.0
		for frame in 400:
			await physics_frame;gone = gone or guns.magazine_off().length()>.3;highest = maxf(highest,guns.reload_hold());hand = maxf(hand,guns.view_rotation().length())
			if not guns.reloading(): break
		check(gone and highest>.95 and hand>.4 and guns.rounds("Scrap Rifle")==30,"The magazine is changed for all to see")
	else: check(false,"The rifle can be reloaded (%s)"%guns.gun())
	# ------------------------------------------------ pits
	var marks: Node = player.get_node("RobotDirector").effects.surfaces;marks.prepare_pits();var pool: Node3D = get_first_node_in_group("still_water")
	check(pool!=null,"There is a spring pool")
	if pool!=null:
		var at := pool.to_global(pool._pool_at);var open: int = marks.pits.open_count();marks.pit(at,Vector3.UP,1.5);check(marks.pits.open_count()==open,"No pit opens in water")
		marks.pit(at+Vector3(0,0,9),Vector3.UP,.5)
		var plants := pool.get_children().filter(func(b: Node) -> bool: return b.has_meta("spots"));var spots: PackedVector3Array = plants[0].get_meta("spots");var plant: Vector3 = plants[0].to_global(spots[0])
		check(pool.clear_plants(plant,1.0)>0,"A pit takes the small plants with it")
	print("PHONE WISHES: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
