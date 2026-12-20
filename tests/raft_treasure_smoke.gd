extends SceneTree
## Shark raft raids, foundation repairs, messages in bottles and buried treasure
## in the real main scene, with isolated storage.
const SAVE := preload("res://scripts/save_storage.gd")
var checks := 0
var failures := 0
var player: CharacterBody3D
var inv: Node
var defense: Node
var hunt: Node

func _initialize() -> void:call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value:print("PASS: "+message)
	else:failures += 1;push_error("FAIL: "+message)
func frames(count: int=3) -> void:
	for unused in count:await physics_frame
func clear_bag() -> void:
	for index in inv.SLOT_COUNT:inv.slots[index] = {}
	inv._recompute();inv.changed.emit()
func fill_bag() -> void:
	for index in inv.SLOT_COUNT:inv.slots[index] = {"item":"Stone","count":inv.MAX_STACK}
	inv._recompute();inv.changed.emit()
func aim_at(node: Node3D, at: Vector3) -> void:
	player.aim_valid = true;player.aim_collider = node;player.aim_point = at;player.aim_distance = 2.0

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	defense = player.get_node("RaftDefense");hunt = player.get_node("TreasureHunt")
	for unused in 3000:
		await frames(1)
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared and defense._restored and hunt._restored:break
	check(player.restoration_complete and defense._restored and hunt._restored,"Raft defense and treasure hunt restore with the world")
	player.set_process(false);player.set_physics_process(false)
	for child in ["SurvivalProgression","SurvivalEquipment","SurvivalAction","SurvivalServices","BoatBuilding","OceanSalvage","RaftDefense","TreasureHunt"]:player.get_node(child).set_process(false)
	for animal in get_nodes_in_group("huntable_animal")+get_nodes_in_group("shark"):animal.set_physics_process(false)
	var raft := get_first_node_in_group("raft") as Node3D
	raft.set_physics_process(false)
	player.get_node("RainSystem").stop_rain()
	await raft_checks(raft)
	await treasure_checks()
	print("RAFT TREASURE SMOKE: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func raft_checks(raft: Node3D) -> void:
	player.global_position = raft.global_position+Vector3.UP*1.4
	player.is_swimming = false
	var deck: Array = defense.deck_foundations()
	check(not deck.is_empty(),"The starting deck has a foundation a shark can reach")
	check(is_equal_approx(defense.condition(),1.0) and is_equal_approx(float(raft.hull_condition),1.0),"An unbitten raft sails at full speed")
	check(defense.next_attack>=60.0,"No shark raid starts the moment a game loads")
	var wait: float = defense.next_attack
	player.get_node("CanvasLayer/SurvivalHUD")._bag_open = true;defense._process(.4)
	check(is_equal_approx(defense.next_attack,wait),"Browsing the bag does not bring a raid closer")
	player.get_node("CanvasLayer/SurvivalHUD")._bag_open = false
	check(defense.eligible(),"A survivor standing on the raft can be raided")
	player.is_swimming = true
	check(not defense.eligible(),"Swimmers face the normal shark encounter instead")
	player.is_swimming = false
	check(defense.start_attack(),"A patrolling shark begins a raft raid")
	var shark: Node3D = defense.attacker
	check(is_instance_valid(shark) and shark.is_attacking_raft(),"The chosen shark knows it is raiding the raft")
	check(defense.bite_point().is_finite(),"The raid has a bite point at the deck edge")
	var target: Node3D = defense.target
	defense.raft_bitten(shark)
	check(defense.damage_of(target)==1 and target.get_node_or_null(defense.MARKS)!=null,"A bite leaves visible tooth marks on the foundation")
	check(float(raft.hull_condition)<1.0,"A bitten foundation slows the raft")
	raft.upgrade_tier = 1
	check(is_equal_approx(raft.get_navigation_speed(),2.7*defense.condition()),"Sail speed follows the hull condition")
	raft.upgrade_tier = 0
	var record: Dictionary = {}
	for entry in player._serialize_built_pieces():
		if entry.get("t")=="Foundation" and entry.has("dmg"):record = entry
	check(int(record.get("dmg",0))==1 and record.get("edge") is Array,"The bite is saved on the foundation's own record")
	check(SAVE._valid_tree({"built":[record]}),"The saved bite passes save validation")
	defense.raft_bitten(shark)
	check(defense.damage_of(target)==2 and defense.attacker==shark,"A second bite deepens the damage while the raid continues")
	shark.take_damage(38.0,player)
	check(defense.attacker==null and defense.repelled==1 and not shark.is_attacking_raft(),"A spear hit passing the player node repels the raid")
	check(defense.next_attack>=300.0,"A repelled shark stays away longer")
	defense.target = target
	defense.attacker = shark
	defense.raft_bitten(shark)
	check(defense.damage_of(target)==3,"Three bites break a foundation")
	check(defense.condition()>=defense.MIN_CONDITION,"Raft speed never drops below its floor")
	check(defense.attacker==null,"With no unbroken foundation left the raid ends")
	defense.attacker = shark;defense.target = target
	defense.raft_bitten(shark)
	check(defense.damage_of(target)==3,"A broken foundation cannot take more bites")
	defense.attacker = null;defense.target = null
	# Repairs
	clear_bag()
	player.active_item = "Wood"
	aim_at(target,target.global_position)
	check(defense.aimed_repair()==target and player.interaction_caption()=="REPAIR RAFT","Wood aimed at a bitten foundation offers REPAIR RAFT")
	check(not defense.start_repair(target) and defense.damage_of(target)==3,"Without Wood the bite stays and nothing is spent")
	inv.add("Wood",10);inv.add("Rope",2)
	player.active_item = "Wood"
	check(defense.start_repair(target),"Repair starts with enough Wood and Rope")
	defense.advance_repair(defense.REPAIR_SECONDS+.1)
	check(defense.damage_of(target)==0 and target.get_node_or_null(defense.MARKS)==null,"Patching removes the tooth marks")
	check(inv.total("Wood")==4 and inv.total("Rope")==1,"A broken foundation costs 6 Wood and 1 Rope")
	check(is_equal_approx(float(raft.hull_condition),1.0),"A patched raft sails at full speed again")
	defense.restore_piece(target,{"dmg":NAN,"edge":["x",1]})
	check(defense.damage_of(target)==0,"Malformed saved bites are ignored")
	defense.restore_piece(target,{"dmg":9,"edge":[1,0]})
	check(defense.damage_of(target)==3,"Saved bite levels are capped")
	defense.set_damage(target,0,Vector3.ZERO);defense.refresh_condition()
	defense.restore_state({"next_attack":INF,"attacks":-4})
	check(defense.next_attack==defense.FIRST_ATTACK and defense.attacks==0,"Invalid raid timers fall back to defaults")
	player.active_item = ""
	await frames(2)

func treasure_checks() -> void:
	clear_bag()
	check(not hunt.has_treasure() and hunt.next_bottle>0,"New games start without treasure or a bottle underfoot")
	check(hunt.spawn_bottle(),"A message bottle enters open water")
	var bottle: StaticBody3D = hunt.bottle
	if not is_instance_valid(bottle):return
	player.global_position = bottle.global_position+Vector3(2.5,.6,0)
	aim_at(bottle,bottle.global_position)
	check(hunt.aimed_bottle()==bottle and player.interaction_caption()=="OPEN BOTTLE","Aiming at the bottle offers OPEN BOTTLE")
	check(hunt.start_open(bottle) and hunt.busy(),"Opening the bottle is a short hand action")
	hunt.advance_open(hunt.OPEN_SECONDS+.1)
	check(not is_instance_valid(hunt.bottle) and not hunt.busy(),"The opened bottle is used up")
	check(hunt.has_treasure(),"The note marks buried treasure")
	if not hunt.has_treasure():return
	var island: Node3D = hunt.treasure_island()
	check(island!=null and island.has_meta("treasure_marked"),"The MAP marks the treasure island with an X")
	check(is_instance_valid(hunt._marker),"A stone X marks the spot on the beach")
	var spot: Vector3 = hunt.treasure_spot()
	check(hunt.near_spot(spot) and not hunt.near_spot(spot+Vector3(8,0,0)),"Only digging at the X reaches the chest")
	player.active_item = "Shovel";inv.add("Shovel",1)
	player.aim_point = spot
	check(player.get_node("SurvivalTools").caption()=="DIG FOR TREASURE","The shovel says DIG FOR TREASURE at the X")
	check(not hunt.dig_at(spot+Vector3(8,0,0)),"Digging elsewhere still gathers sand")
	check(hunt.dig_at(spot) and hunt.dig_at(spot) and int(hunt.treasure.digs)==2,"The first two digs uncover the chest lid")
	var saved: Dictionary = hunt.save_state()
	check(SAVE._valid_tree({"treasure_hunt":saved}),"The treasure state passes save validation")
	fill_bag()
	check(hunt.dig_at(spot) and hunt.has_treasure(),"A full bag keeps the chest buried")
	clear_bag()
	var kind: int = hunt.treasure.kind
	check(hunt.dig_at(spot) and not hunt.has_treasure(),"The third dig unearths the chest")
	var rewarded := true
	for item in hunt.REWARDS[kind]:rewarded = rewarded and inv.total(item)>=int(hunt.REWARDS[kind][item])
	check(rewarded and hunt.found==1,"The chest gives its full listed reward")
	check(island==null or not island.has_meta("treasure_marked"),"The map X is cleared once the treasure is found")
	hunt.restore_state(saved)
	check(hunt.has_treasure() and int(hunt.treasure.digs)==2,"Continue restores the buried treasure and dig progress")
	hunt.restore_state({"treasure":{"island":"NoSuchIsland","p":[0,0,0],"kind":1}})
	check(not hunt.has_treasure(),"A treasure on a missing island is dropped")
	hunt.restore_state({"treasure":{"island":saved.treasure.island,"p":[NAN,0,0],"kind":1}})
	check(not hunt.has_treasure(),"Non-finite treasure coordinates are rejected")
	hunt.restore_state({"next_bottle":-5,"serial":"x"})
	check(hunt.next_bottle==0.0 and hunt.serial==0,"Bad bottle timers are clamped")
	player.active_item = ""
