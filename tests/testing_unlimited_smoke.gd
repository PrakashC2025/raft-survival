extends SceneTree
## Testing defaults: supplies never run out, everything is unlocked, old
## rules return when both switches are off.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("_run")
func check(ok: bool, text: String) -> void:
	checks += 1
	if ok: print("PASS: "+text)
	else: failures += 1;push_error("FAIL: "+text)
func _run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	var project := ConfigFile.new()
	check(project.load("res://project.godot")==OK and bool(project.get_value("game","testing/unlimited",false)) and bool(project.get_value("game","testing/unlock_all",false)),"The project ships with both testing defaults on")
	var inv: Node = root.get_node("Inventory")
	inv.new_game_reset(true)
	inv.unlimited = true;inv.unlock_all = true
	inv.grant_testing_resources()
	check(inv.has("Exo Suit",1) and inv.has("Arc Cannon",1) and inv.has("Pickaxe",1),"Weapons, suit and tools are in the bag at the start")
	check(inv.carried("Wood")==0 and inv.has("Wood",500),"Supplies are endless without filling the bag")
	for recipe in inv.RECIPES: if not inv.can_afford(recipe) and recipe!="ElectricLamp": check(false,recipe+" can be built")
	for item in inv.ITEM_RECIPES: if not inv.can_afford_item(item): check(false,item+" can be made: "+str(inv.ITEM_RECIPES[item]))
	check(inv.craft("Foundation") and inv.has("Wood",500),"Building spends nothing")
	var fish: int = inv.total("Cooked Fish")
	check(fish>1 and inv.try_exchange({"Cooked Fish":1},{}) and inv.total("Cooked Fish")==fish-1,"One eaten is one less, also while testing")
	inv.remove("Cooked Fish",fish-1)
	check(not inv.has("Cooked Fish",1),"and the last one is gone")
	var rules := load("res://scripts/food_rules.gd")
	for food in rules.RECIPES.keys()+rules.RAW.keys():
		inv.add(food,1);var held: int = inv.total(food)
		if held<1: check(false,food+" fits the bag");continue
		inv.try_exchange({food:1},{})
		if inv.total(food)!=held-1: check(false,food+" is used up when eaten")
	var clear := 0
	for index in inv.SLOT_COUNT: if inv.slot_empty(index): clear += 1
	check(clear>=8,"The gear leaves room in the bag (%d free)"%clear)
	inv.save_game({},"quick");inv.new_game_reset(false);inv.load_game("quick")
	for index in inv.SLOT_COUNT: if inv.slot_item(index)=="Pickaxe": inv.slots[index] = {}
	inv.grant_testing_resources()
	check(not inv.has("Pickaxe",1),"Continue does not hand the gear out twice")
	inv.unlimited = false;inv.unlock_all = false
	inv.new_game_reset(false)
	check(not inv.has("Wood",1) and not inv.can_afford("Foundation"),"With the switches off, supplies count again")
	inv.add("Wood",6)
	check(inv.craft("Foundation") and inv.total("Wood")==1,"and building spends them")
	print("TESTING UNLIMITED: %d checks, %d failures"%[checks,failures])
	quit(0 if failures==0 else 1)
