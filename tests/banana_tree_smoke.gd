extends SceneTree
const VISUAL := preload("res://scripts/banana_visual.gd")
const FOOD := preload("res://scripts/food_rules.gd")
var checks := 0
var failures := 0
var preview := "--preview" in OS.get_cmdline_user_args()
func _initialize() -> void:
	create_timer(45).timeout.connect(func():push_error("FAIL: banana tree timeout");quit(1))
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:print("PASS: "+label)
	else:failures += 1;push_error("FAIL: "+label)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	root.get_node("Stats").enabled = false
	var inventory := root.get_node("Inventory")
	inventory.call("new_game_reset",true)
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var plant = load("res://scripts/plant_instance.gd").new()
	plant.plant_id = "Banana"
	world.add_child(plant)
	plant.set_process(false)
	plant.restore_state({"id":"Banana","stage":3,"fruits":[{"p":[0,80,0],"g":45,"e":18}]})
	var fruit: Dictionary = plant._fruits[0]
	check(preload("res://scripts/item_art.gd").food_texture("Cooked Green Banana") != null and preload("res://scripts/item_art.gd").food_texture("Cooked Banana Stem") != null,"Both cooked dishes have menu pictures")
	check(plant._fruits.size()==1,"One connected bunch replaces legacy scattered slots")
	check(fruit.pos.distance_to(VISUAL.BUNCH*plant._hvar)<0.001,"Legacy sky coordinates rebase to the authored stalk endpoint")
	check(is_equal_approx(float(fruit.elapsed),18.0),"Legacy fruit retains ripeness")
	check(plant.banana_stage(fruit)=="Green Banana","Early bunch is green")
	check(fruit.mesh.get_meta("skin").get_shader_parameter("banana_ripeness")==0.0,"Early skin is visibly green")
	var before := int(inventory.call("total","Green Banana"))
	plant._pick_fruit(fruit)
	check(int(inventory.call("total","Green Banana"))-before>=10 and fruit.elapsed==0.0,"Green bunch can be harvested before ripening")
	fruit.elapsed = 32.0
	plant._update_fruits(0.0)
	check(plant.banana_stage(fruit)=="Partly Ripe Banana","Middle stage is partly yellow")
	check(float(fruit.mesh.get_meta("skin").get_shader_parameter("banana_ripeness"))>0.0,"Middle skin gains yellow")
	plant._pick_fruit(fruit)
	check(int(inventory.call("total","Partly Ripe Banana"))>=10,"Middle-stage fruit is collectable")
	fruit.elapsed = 45.0
	plant._update_fruits(0.0)
	check(plant.banana_stage(fruit)=="Banana" and float(fruit.mesh.get_meta("skin").get_shader_parameter("banana_ripeness"))==1.0,"Final stage is fully yellow")
	check(FOOD.edible("Banana") and FOOD.effects("Banana")[2]==0,"Yellow banana can be eaten directly without raw-food damage")
	check(not FOOD.edible("Green Banana") and FOOD.RECIPES.has("Cooked Green Banana"),"Green banana requires cooking")
	plant._cut_banana_leaf(2)
	plant._cut_banana_leaf(2)
	check(int(inventory.call("total","Banana Leaf"))==1,"One cut gives one leaf with no duplicate harvest")
	check(not plant._container.get_node("BananaPlantModel/BananaLeaf2").visible,"Cut leaf disappears from the plant")
	var saved: Dictionary = plant.save_state()
	plant.restore_state(saved)
	check(plant._container.get_node_or_null("BananaPlantModel/BananaLeaf2")==null,"Cut leaf remains removed after Continue")
	check(plant._roll_fell_drops().get("Banana Stem",0)==3 and not plant._roll_fell_drops().has("Wood"),"Soft pseudostem provides edible core, not timber")
	check(plant._roll_fell_drops().get("Banana Leaf",0)==7,"Cutting the stem rewards only remaining leaves")
	check(FOOD.RECIPES["Cooked Banana Stem"].ingredients.has("Banana Stem"),"Stem core has a cooking recipe")
	inventory.call("add","Cooked Green Banana",1)
	check(inventory.call("try_exchange",{"Cooked Green Banana":1,"Banana Leaf":1},{"Leaf Plate Cooked Green Banana":1}),"Leaf plate atomically consumes one leaf and one cooked meal")
	check(FOOD.effects("Leaf Plate Cooked Green Banana")==FOOD.effects("Cooked Green Banana"),"Serving preserves meal nutrition")
	check(not FOOD.edible("Leaf Plate Coconut Fish Stew"),"A flat leaf plate cannot hold soup")
	# Full bag must not consume a bunch or cut a leaf.
	var slots: Array = inventory.get("slots")
	var old_slots := slots.duplicate(true)
	for index in slots.size():slots[index]={"item":"Wood","count":2000}
	inventory.set("slots",slots)
	var before_full: float = plant._fruits[0].elapsed
	plant._pick_fruit(plant._fruits[0])
	check(plant._fruits[0].elapsed == before_full,"Full bag leaves the bunch attached at its current ripeness")
	plant._cut_banana_leaf(3)
	check(not (plant._banana_cut_leaves & (1<<3)),"Full bag preserves the attached leaf")
	inventory.set("slots",old_slots)
	plant._container.rotation.z = 0.13
	plant._update_fruits(0.0)
	check((plant._fruits[0].hit_shape.position as Vector3).distance_to(plant.to_local(plant._container.to_global(plant._fruits[0].pos)))<0.001,"Fruit targeting follows the growing and swaying tree")
	plant._container.rotation.z = 0.0
	if preview:
		root.size = Vector2i(1280,900)
		var environment := WorldEnvironment.new()
		environment.environment = Environment.new()
		environment.environment.background_mode = Environment.BG_COLOR
		environment.environment.background_color = Color(.28,.39,.39)
		environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.environment.ambient_light_color = Color(.85,.91,1)
		environment.environment.ambient_light_energy = 0.7
		world.add_child(environment)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-45,-30,0)
		light.light_energy = 1.8
		world.add_child(light)
		var floor_mesh := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(20,20)
		floor_mesh.mesh = plane
		var sand := StandardMaterial3D.new()
		sand.albedo_color = Color(.49,.45,.31)
		floor_mesh.material_override = sand
		world.add_child(floor_mesh)
		var camera := Camera3D.new()
		world.add_child(camera)
		camera.position = Vector3(3.1,2.3,-3.1)
		camera.look_at(Vector3(0,1.45,0))
		camera.current = true
		for stage in ["green","turning","yellow"]:
			plant._fruits[0].elapsed = 18.0 if stage=="green" else (32.0 if stage=="turning" else 45.0)
			plant._update_fruits(0.0)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../banana-tree-"+stage+".png")
		var viewport := SubViewport.new()
		viewport.size = Vector2i(256,256)
		viewport.transparent_bg = true
		viewport.own_world_3d = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var icon_environment := WorldEnvironment.new()
		icon_environment.environment = environment.environment.duplicate()
		icon_environment.environment.background_color = Color(0,0,0,0)
		viewport.add_child(icon_environment)
		var icon_light := DirectionalLight3D.new()
		icon_light.rotation_degrees = Vector3(-45,-30,0)
		icon_light.light_energy = 1.5
		viewport.add_child(icon_light)
		var icon_camera := Camera3D.new()
		icon_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		icon_camera.position = Vector3(.28,.31,.36)
		viewport.add_child(icon_camera)
		icon_camera.look_at(Vector3(0,.01,0))
		icon_camera.current = true
		for dish in ["Cooked Green Banana","Cooked Banana Stem","Leaf Plate Cooked Green Banana"]:
			var model: Node3D = load("res://scripts/survival_item_visual.gd").create(dish)
			viewport.add_child(model)
			icon_camera.size = 0.60 if dish.begins_with("Leaf Plate ") else 0.33
			for unused in 6:await process_frame
			await RenderingServer.frame_post_draw
			var output: String = "res://textures/ui/food/"+dish.to_lower().replace(" ","_")+".png" if not dish.begins_with("Leaf Plate ") else "res://../banana-leaf-plate.png"
			check(viewport.get_texture().get_image().save_png(output)==OK,"Rendered "+dish)
			viewport.remove_child(model)
			model.free()
		viewport.queue_free()
		await process_frame
	print("BANANA TREE SMOKE: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
