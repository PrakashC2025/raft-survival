extends Node
## Authoritative local gameplay commands; UI passes intent, never costs or rewards.
const RULES := preload("res://scripts/food_rules.gd")
const JOB := preload("res://scripts/station_job.gd")
const BOX := preload("res://scripts/storage_box.gd")
const HUD_FIELDS := ["_vitals_open","_bag_open","_craft_open","_map_open","_paused","_death_open"]
const LIGHT_GROUPS := ["campfire","wall_torch","electric_lamp"]
const LIGHT_BUDGET := 6
const LIGHT_SELECTION_MARGIN := 1.5
var player: CharacterBody3D
var ui: CanvasLayer
var menu_open := false
var action: Dictionary = {}
var storage: Node3D
var station: Node3D
var focused_job: Node3D
var _action_start := Vector3.ZERO
var _damage_revision := 0
var _light_tick := 0.0
var _light_ids: Dictionary = {}
var _progress_tick := 0.0
var _job_label := ""
var _drops: Array[Node3D] = []

func _ready() -> void:
	player=get_parent() as CharacterBody3D
	ui=preload("res://scripts/survival_service_ui.gd").new();ui.service=self;add_child(ui)
	call_deferred("_restore_drops")
func is_modal() -> bool:
	var salvage:=player.get_node_or_null("OceanSalvage")
	if salvage!=null and salvage.menu_open:return true
	var cargo:=player.get_node_or_null("HuntingCargo")
	if cargo!=null and cargo.menu_open:return true
	var boats:=player.get_node_or_null("BoatBuilding")
	if boats!=null and boats.menu_open:return true
	var garden:=player.get_node_or_null("GardenPrep")
	if garden!=null and garden.menu_open:return true
	var repairs:=player.get_node_or_null("EquipmentRepairs")
	return menu_open or (repairs!=null and repairs.menu_open)
func busy() -> bool:
	var salvage:=player.get_node_or_null("OceanSalvage")
	if salvage!=null and salvage.busy():return true
	var cargo:=player.get_node_or_null("HuntingCargo")
	if cargo!=null and cargo.busy():return true
	var boats:=player.get_node_or_null("BoatBuilding")
	if boats!=null and boats.building:return true
	var garden:=player.get_node_or_null("GardenPrep")
	if garden!=null and garden.busy():return true
	var fire_actions:=player.get_node_or_null("FireActions")
	var repairs:=player.get_node_or_null("EquipmentRepairs")
	return not action.is_empty() or (fire_actions!=null and fire_actions.busy()) or (repairs!=null and repairs.busy())
func equip_owned(item: String) -> void:
	for index in Inventory.SLOT_COUNT:
		if Inventory.slot_item(index)!=item:continue
		var hotbar:=clampi(player.active_slot_index,0,Inventory.HOTBAR_COUNT-1)
		if index>=Inventory.HOTBAR_COUNT:Inventory.swap_slots(index,hotbar)
		else:hotbar=index
		player.call("select_hotbar_slot",hotbar)
		return
func _blocked() -> bool:
	if get_tree().paused or GameSettings.is_open or Stats.health<=0 or player.build_mode or player.get("_editing")!=null:return true
	var hud:=player.get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud!=null:
		for field in HUD_FIELDS:
			if hud.get(field)==true:return true
	return false
func _near(target: Node3D) -> bool:
	return is_instance_valid(target) and not target.is_queued_for_deletion() and target.is_inside_tree() \
		and player.global_position.distance_to(target.global_position)<=5.0
func is_fire(target: Node3D) -> bool:return _near(target) and target.is_in_group("campfire")
func is_filter(target: Node3D) -> bool:
	return _near(target) and str(target.get("machine_type")) in ["SandFilter","WaterPurifier","ElectricPurifier"]
func _station_ready(target: Node3D) -> bool:
	return is_fire(target) and target.get("burning")==true and float(target.get("fuel"))>0.0 \
		and not bool(target.call("exposed_to_rain"))

func use_item(item: String) -> bool:
	if _blocked() or menu_open or busy() or item!=str(player.active_item) or not Inventory.has(item,1):return false
	if player.get_node("SurvivalAction").kind in ["eat","drink","take_fish"]:return false
	if item=="Medkit":
		if Stats.health>=Stats.MAX_VALUE:return false
		_start_action("medkit",1.5,item)
		player.call("play_action","bandage",1.5)
		player.call("play_world_sfx",preload("res://audio/pickup_rustle.ogg"),-20.0)
		return true
	if item in ["Can","Tumbler"]:
		return scoop(item)
	if RULES.edible(item):
		var return_can: Dictionary={"Can":1} if item.ends_with("Water Can") else {}
		if item.ends_with("Tumbler"):return_can={"Tumbler":1}
		if not Inventory.try_exchange({item:1},return_can):return false
		var values:=RULES.effects(item)
		Stats.eat(float(values[0]));Stats.drink(float(values[1]));Stats.change_health(float(values[2]))
		var bonus:=RULES.buff(item)
		if not bonus.is_empty():
			Stats.add_buff(bonus[0],bonus[1])
			player.call("_hud_toast","%s · %s"%[RULES.buff_label(item).to_upper(),RULES.BUFFS[bonus[0]].effect])
		var lens := player.get_node_or_null("CanvasLayer/NovaLens")
		if lens!=null and preload("res://scripts/wild_fruits.gd").KINDS.has(item):lens.learn(item)
		var drinking:=RULES.is_drink(item)
		var journal:=player.get_node("SurvivalProgression")
		if int(values[2])>=0 and not RULES.RAW.has(item):preload("res://scripts/story_radio.gd").remark(player,"drink" if drinking else "eat")
		if drinking and int(values[2])>=0:journal.call("record","drink_safe")
		elif not drinking and int(values[2])>0 and not RULES.RAW.has(item):journal.call("record","eat_cooked")
		player.get_node("SurvivalAction").call("play","drink" if drinking else "eat",2.8 if drinking else (3.6 if preload("res://scripts/eating_ritual.gd").handles(item) else 2.6),Vector3.ZERO,item)
		if item=="Ocean Water Tumbler":player.call("_hud_toast","RAW SEAWATER · -8 HEALTH · BOIL YOUR NEXT CUP")
		elif item in ["Fish","Raw Meat","Raw Crab","Raw Bird"]:player.call("_hud_toast","RAW FOOD · %d HEALTH · COOK YOUR NEXT MEAL"%int(values[2]))
		player.call("_queue_save")
		return true
	return false

## Dips the empty glass or can: he then holds the water, or drinks it at once.
func scoop(vessel: String,then_drink: bool=false) -> bool:
	if _blocked() or menu_open or busy() or vessel!=str(player.active_item) or not Inventory.has(vessel,1):return false
	var at:=ocean_point()
	if not at.is_finite():player.call("_hud_toast","GO TO THE EDGE OF THE RAFT OR THE SHORE TO FILL IT");return false
	_start_action("fill",2.0,vessel);action.drink=then_drink
	player.call("play_action","fill",2.0,at)
	return true

func _start_action(kind: String,seconds: float,item: String) -> void:
	action={"kind":kind,"remaining":seconds,"duration":seconds,"item":item}
	_action_start=player.global_position
	_damage_revision=Stats.damage_revision
	ui.show_progress(kind.to_upper(),0.0)
func cancel_action() -> void:
	if action.is_empty():return
	action.clear();ui.hide_progress()
	player.get_node("SurvivalAction").call("stop")
	player.call("_hud_toast","ACTION CANCELLED · ITEM KEPT")
func advance_action(seconds: float) -> void:
	if action.is_empty():return
	if _blocked() or player.active_item!=action.item or not Inventory.has(action.item,1) \
		or (action.kind=="medkit" and (player.global_position.distance_to(_action_start)>0.12 \
		or player.velocity.length()>0.15 or Stats.damage_revision!=_damage_revision)):
		cancel_action();return
	if action.kind=="fill" and not ocean_point().is_finite():cancel_action();return
	action.remaining=maxf(0.0,float(action.remaining)-seconds)
	ui.show_progress("USING MEDKIT" if action.kind=="medkit" else ("FILLING TUMBLER" if action.item=="Tumbler" else "FILLING CAN"),1.0-float(action.remaining)/float(action.duration))
	if float(action.remaining)>.000001:return
	var completed:=action.duplicate();action.clear();ui.hide_progress()
	player.get_node("SurvivalAction").call("stop")
	if completed.kind=="medkit":
		if Inventory.try_exchange({"Medkit":1},{}):Stats.change_health(Stats.MAX_VALUE*.5)
	elif completed.kind=="fill":
		var vessel:=str(completed.item)
		var filled:="Ocean Water Tumbler" if vessel=="Tumbler" else "Dirty Water Can"
		if Inventory.try_exchange({vessel:1},{filled:1}):
			equip_owned(filled)
			if completed.get("drink",false):use_item(filled)
			else:player.call("_hud_toast","SEA WATER IN YOUR HAND · PUT IT ON A FIRE, OR DRINK" if vessel=="Tumbler" else "SEA WATER IN YOUR HAND · PUT IT ON A FIRE OR FILTER IT")
	player.call("_queue_save")

## Where the cup or can would dip: the water under the crosshair, or else open
## water within arm's reach. In third person the camera stands metres behind, so
## the crosshair alone hardly ever finds the sea.
func ocean_point() -> Vector3:
	var aimed:=_aimed_ocean()
	return aimed if aimed.is_finite() else _ocean_beside()
const DIP_REACH := [1.1,1.8,2.6]
func _ocean_beside() -> Vector3:
	var none:=Vector3(INF,INF,INF)
	var ocean:=get_tree().get_first_node_in_group("ocean")
	if ocean==null:return none
	var space:=player.get_world_3d().direct_space_state
	var chest:=player.global_position+Vector3.UP*.35
	var ahead:=-(player.get_node("CamPivot/SpringArm3D/Camera3D") as Camera3D).global_basis.z;ahead.y=0
	ahead=ahead.normalized() if ahead.length()>.01 else Vector3.FORWARD
	for turn in [0.0,.6,-.6,1.3,-1.3,2.2,-2.2,PI]:
		var way: Vector3=ahead.rotated(Vector3.UP,turn)
		for reach in DIP_REACH:
			var over:=chest+way*float(reach)
			var level:=float(ocean.call("get_height",over))
			if chest.y-level>2.6 or chest.y-level<-1.2:continue
			over.y=maxf(chest.y,level+.1)
			var out:=PhysicsRayQueryParameters3D.create(chest,over,1,[player.get_rid()])
			if not space.intersect_ray(out).is_empty():break      # a wall is in the way
			var at:=Vector3(over.x,level,over.z)
			var down:=PhysicsRayQueryParameters3D.create(over,at+Vector3.DOWN*.06,1,[player.get_rid()])
			if space.intersect_ray(down).is_empty():return at
	return none
func _aimed_ocean() -> Vector3:
	var camera:=player.get_node("CamPivot/SpringArm3D/Camera3D") as Camera3D
	var ocean:=get_tree().get_first_node_in_group("ocean")
	if ocean==null:return Vector3(INF,INF,INF)
	var from:=camera.global_position;var direction: Vector3=-camera.global_basis.z
	if direction.y>=-0.04:return Vector3(INF,INF,INF)
	var height:=float(ocean.call("get_height",from))
	var distance_value: float=(height-from.y)/direction.y
	if distance_value<=0 or distance_value>6:return Vector3(INF,INF,INF)
	var at:=from+direction*distance_value
	for unused in 2:at=from+direction*((float(ocean.call("get_height",at))-from.y)/direction.y)
	if player.global_position.distance_to(at)>5.0:return Vector3(INF,INF,INF)
	var ray:=PhysicsRayQueryParameters3D.create(from,at+direction*.06,1,[player.get_rid()])
	if not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():return Vector3(INF,INF,INF)
	return at

func open_cooking(target: Node3D) -> void:
	if _blocked() or busy() or not is_fire(target):return
	station=target;_open_menu();ui.show_cooking()
func open_filter(target: Node3D) -> void:
	if _blocked() or busy() or not is_filter(target):return
	station=target;_open_menu();ui.show_filter()
func open_storage(target: Node3D) -> void:
	if _blocked() or busy() or not _near(target) or not target.is_in_group("storage_box"):return
	storage=target
	if target.has_method("animate_unlock"):target.call("animate_unlock")
	_open_menu();ui.show_storage()
func _open_menu() -> void:
	menu_open=true
	GameSettings.release_gameplay_input();Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
func close_menu() -> void:
	var salvage:=player.get_node_or_null("OceanSalvage")
	if salvage!=null and salvage.menu_open:salvage.close_journal();return
	var cargo:=player.get_node_or_null("HuntingCargo")
	if cargo!=null and cargo.menu_open:cargo.close()
	var boats:=player.get_node_or_null("BoatBuilding")
	if boats!=null and boats.menu_open:boats.close()
	if is_instance_valid(storage) and not bool(storage.get("loot_bag")) and storage.has_method("animate_close"):
		storage.call("animate_close")
	var garden:=player.get_node_or_null("GardenPrep")
	if garden!=null and garden.menu_open:garden.close()
	var repairs:=player.get_node_or_null("EquipmentRepairs")
	if repairs!=null and repairs.menu_open:repairs.close()
	menu_open=false;storage=null;station=null;ui.close()
	GameSettings.release_gameplay_input()
	if not _blocked():Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
func toggle_storage_lock() -> void:
	if not menu_open or not is_instance_valid(storage) or bool(storage.get("loot_bag")):return
	var box:=storage
	var next_locked:=not bool(box.get("locked"))
	box.call("set_locked",next_locked)
	player.call("_queue_save")
	if next_locked:close_menu()
	else:ui.refresh_storage()
func toggle_station_fire() -> void:
	var target:=station
	if not is_fire(target):return
	close_menu()
	player.get_node("FireActions").start("snuff_fire" if target.burning else "ignite_fire",target)
func fuel_station() -> void:
	if not is_fire(station) or station.fuel>=900 or not Inventory.try_exchange({"Wood":1},{}):return
	station.fuel=minf(station.fuel+90,900);player.call("_queue_save");ui.call("_refresh_cooking")
func can_cook(dish: String) -> bool:
	if _blocked() or not RULES.RECIPES.has(dish) or not _station_ready(station):return false
	var job:=station.get_node_or_null("StationJob")
	if job!=null and not job.job.is_empty():return false
	for item in RULES.RECIPES[dish].ingredients:
		if not Inventory.has(item,int(RULES.RECIPES[dish].ingredients[item])):return false
	return true
func start_cooking(dish: String) -> bool:
	if not can_cook(dish):return false
	var recipe: Dictionary=RULES.RECIPES[dish]
	var empties: Dictionary={}
	if recipe.ingredients.has("Clean Water Can"):empties["Can"]=int(recipe.ingredients["Clean Water Can"])
	if not Inventory.try_exchange(recipe.ingredients,empties):return false
	var target:=station
	var profile_start:=Time.get_ticks_usec()
	var job:=ensure_job(target)
	if "--profile-loading" in OS.get_cmdline_user_args():print("COOK PREP job ",(Time.get_ticks_usec()-profile_start)/1000.0," ms")
	profile_start=Time.get_ticks_usec()
	job.restore_job({"kind":"cook","item":dish,"remaining":recipe.seconds})
	if "--profile-loading" in OS.get_cmdline_user_args():print("COOK PREP visuals ",(Time.get_ticks_usec()-profile_start)/1000.0," ms")
	focused_job=job
	_job_label=dish.to_upper()
	close_menu()
	profile_start=Time.get_ticks_usec()
	player.call("play_action","cook",2.0,target.global_position,dish)
	if "--profile-loading" in OS.get_cmdline_user_args():print("COOK PREP hands ",(Time.get_ticks_usec()-profile_start)/1000.0," ms")
	player.call("_queue_save")
	return true
func start_filtering() -> bool:
	if _blocked() or not is_filter(station) or not Inventory.has("Dirty Water Can",1):return false
	var existing:=station.get_node_or_null("StationJob")
	if existing!=null and not existing.job.is_empty():return false
	if not Inventory.try_exchange({"Dirty Water Can":1},{}):return false
	var target:=station;var job:=ensure_job(target)
	job.restore_job({"kind":"filter","item":"Clean Water Can","remaining":5.0})
	job.begin_insertion(player.global_position+Vector3.UP)
	focused_job=job
	_job_label="FILTERING WATER"
	close_menu();player.call("play_action","install",.8,target.global_position);player.call("_queue_save")
	return true

## Filled vessels that can stand on the fire, and what comes off it.
const BOILS := {"Ocean Water Tumbler":"Boiled Water Tumbler","Dirty Water Can":"Clean Water Can"}
func boil_vessel() -> String:
	var held:=str(player.active_item)
	if BOILS.has(held) and Inventory.has(held,1):return held
	for item in BOILS:
		if Inventory.has(item,1):return item
	return ""
func can_boil() -> bool:
	if _blocked() or busy() or not _station_ready(station) or boil_vessel().is_empty():return false
	var existing:=station.get_node_or_null("StationJob")
	return existing==null or existing.job.is_empty()

func start_boiling() -> bool:
	if not can_boil():return false
	return put_on_fire(station,boil_vessel())
## The filled glass or can leaves his hand and stands on the fire, lit or not.
func put_on_fire(target: Node3D,vessel: String="") -> bool:
	if vessel.is_empty():vessel=str(player.active_item)
	var dish:=RULES.cooks_to(vessel)
	if _blocked() or busy() or not is_fire(target) or not BOILS.has(vessel) and dish.is_empty():return false
	var job:=ensure_job(target)
	if not job.job.is_empty() or not Inventory.try_exchange({vessel:1},{}):return false
	if dish.is_empty():job.restore_job({"kind":"boil","item":BOILS[vessel],"remaining":8.0});_job_label="BOILING WATER"
	else:job.restore_job({"kind":"cook","item":dish,"remaining":RULES.RECIPES[dish].seconds});_job_label=dish.to_upper()
	focused_job=job;close_menu()
	if dish.is_empty():player.call("play_action","fill",.9,target.global_position,vessel)
	else:player.call("play_action","cook",1.4,target.global_position,dish)
	player.get_node("SurvivalAction").get("_label").text="PLACING WATER ON THE FIRE" if dish.is_empty() else "PUTTING %s ON THE FIRE"%vessel.to_upper()
	if not _station_ready(target):player.call("_hud_toast",("THE WATER IS ON" if dish.is_empty() else "THE FOOD IS ON")+" · NOW LIGHT THE FIRE",3.0)
	player.call("_queue_save");return true
## Boiled, it waits on the fire until he takes it, and is then in his hand.
func take_boiled(target: Node3D) -> bool:
	var job:=target.get_node_or_null("StationJob")
	if _blocked() or busy() or job==null or str(job.job.get("kind",""))!="ready":return false
	var item:=str(job.job.item)
	if not Inventory.try_exchange({},{item:1}):player.call("_hud_toast","BAG FULL · MAKE ROOM, THEN TAKE IT");return false
	job.job.clear();job.call("_sync_visual");equip_owned(item)
	player.call("play_action","grab",.7,target.global_position)
	player.call("_hud_toast","CLEAN WATER IN YOUR HAND · DRINK" if RULES.is_drink(item) else item.to_upper()+" IN YOUR HAND · EAT");player.call("_queue_save");return true
func ensure_job(target: Node3D) -> Node3D:
	var existing:=target.get_node_or_null("StationJob") as Node3D
	if existing!=null:return existing
	var job:=JOB.new();job.name="StationJob";target.add_child(job);return job
func finish_station_job(job: Node3D) -> void:
	if not is_instance_valid(job) or job.get_script()!=JOB or job.job.is_empty() or float(job.job.remaining)>0:return
	var item:=str(job.job.item)
	if item not in ["Clean Water Can","Boiled Water Tumbler"] and not RULES.RECIPES.has(item):return
	if str(job.job.kind)=="ready":return
	var boiled:=str(job.job.kind)=="boil"
	var heat_job:=str(job.job.kind) in ["cook","boil"]
	# Clear before inventory signals/save callbacks; completion can only award once.
	job.job.clear();job.call("_sync_visual")
	if heat_job and job.get_parent().has_method("extinguish"):job.get_parent().call("extinguish")
	# Water and food alike wait on the fire until he takes them.
	if heat_job:
		job.restore_job({"kind":"ready","item":item,"remaining":0.0})
		player.call("_hud_toast","THE WATER HAS BOILED · TAKE IT FROM THE FIRE" if boiled else item.to_upper()+" IS READY · TAKE IT FROM THE FIRE",3.0)
		player.call("play_world_sfx",preload("res://audio/action_ready.wav"),-13.0,job.global_position)
		player.call("_queue_save");return
	if Inventory.add(item,1)>0:drop_items([{"item":item,"count":1}],job.global_position+Vector3.UP*.35)
	player.call("_hud_toast","READY · "+item.to_upper())
	player.call("play_world_sfx",preload("res://audio/action_ready.wav"),-13.0)
	player.call("_queue_save")

func transfer(from_box: bool,source: int,to_box: bool,destination: int) -> bool:
	if _blocked() or not menu_open or not _near(storage) or not storage.is_in_group("storage_box"):return false
	var bag: Array=Inventory.slots.duplicate(true);var chest: Array=storage.contents.duplicate(true)
	var source_array: Array=chest if from_box else bag
	var destination_array: Array=chest if to_box else bag
	if source<0 or source>=source_array.size() or destination<0 or destination>=destination_array.size() \
		or (from_box==to_box and source==destination) or source_array[source].is_empty():return false
	var entry: Dictionary=source_array[source];var target: Dictionary=destination_array[destination]
	if target.is_empty():destination_array[destination]=entry;source_array[source]={}
	elif str(target.item)==str(entry.item):
		var amount:=mini(int(entry.count),Inventory.MAX_STACK-int(target.count))
		if amount<=0:return false
		target.count=int(target.count)+amount;entry.count=int(entry.count)-amount
		if int(entry.count)==0:source_array[source]={}
	else:source_array[source]=target;destination_array[destination]=entry
	Inventory.slots=bag;storage.contents=chest;Inventory.call("_recompute");Inventory.changed.emit();storage.contents_changed.emit()
	player.call("_queue_save");ui.refresh_storage();return true

## Whole stacks at once: from the bag into the box or back. The quick bar stays
## with the survivor. `same` moves only what the box already holds some of.
func move_all(to_box: bool, same:=false) -> int:
	if _blocked() or not menu_open or not _near(storage) or not storage.is_in_group("storage_box"):return 0
	var bag: Array=Inventory.slots.duplicate(true);var chest: Array=storage.contents.duplicate(true)
	var from: Array=bag if to_box else chest;var into: Array=chest if to_box else bag
	var held:={};for entry in into:if not entry.is_empty():held[str(entry.item)]=true
	var moved:=0;var order:=range(Inventory.BAG_START,into.size())+range(0,Inventory.BAG_START) if not to_box else range(into.size())
	for index in range(Inventory.BAG_START if to_box else 0,from.size()):
		var entry: Dictionary=from[index]
		if entry.is_empty() or same and not held.has(str(entry.item)):continue
		for pass_index in 2:
			for spot in order:
				if entry.is_empty():break
				var target: Dictionary=into[spot]
				if pass_index==0 and not target.is_empty() and str(target.item)==str(entry.item) and int(target.count)<Inventory.MAX_STACK:
					var amount:=mini(int(entry.count),Inventory.MAX_STACK-int(target.count))
					target.count=int(target.count)+amount;entry.count=int(entry.count)-amount;moved+=amount
					if int(entry.count)==0:from[index]={};entry={}
				elif pass_index==1 and target.is_empty():into[spot]=entry;moved+=int(entry.count);from[index]={};entry={}
	if moved>0:
		Inventory.slots=bag;storage.contents=chest;Inventory.call("_recompute");Inventory.changed.emit();storage.contents_changed.emit()
		player.call("_queue_save");player.call("play_world_sfx",preload("res://audio/contact/cloth.wav"),-12.0)
	var left:=0
	for index in range(Inventory.BAG_START if to_box else 0,from.size()):
		if not from[index].is_empty():left+=1
	player.call("_hud_toast","NOTHING TO MOVE" if moved==0 and (same or left==0) else ("BOX FULL · BUILD ANOTHER STORAGE BOX" if to_box else "BAG FULL · THE REST STAYS IN THE BOX") if left>0 and not same else "MOVED %d ITEMS"%moved,2.5)
	ui.refresh_storage();return moved

func drop_items(items: Array,at: Vector3,species: String="") -> Node3D:
	# A kill always stays the animal it was: when many lie about, the farthest goes.
	if not species.is_empty():_make_room(at)
	var bag: StaticBody3D=BOX.new() if species.is_empty() else preload("res://scripts/animal_carcass.gd").new()
	if not species.is_empty():bag.species=species
	bag.name="LostBackpack" if species.is_empty() else "Hunted"+species;bag.loot_bag=true;bag.capacity=30
	get_tree().current_scene.add_child(bag)
	bag.global_position=at
	var ocean:=get_tree().get_first_node_in_group("ocean")
	var level: float=float(ocean.call("get_height",at)) if ocean!=null else -1000.0
	if species.is_empty():bag.global_position.y=maxf(at.y,level+.35)
	bag.restore_survival_state({"contents":items});if species.is_empty():bag.show_contents()
	if not species.is_empty():
		var water_y: float=float(ocean.call("get_height",at)) if ocean!=null else 0.0
		var ground:=player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.5,at+Vector3.DOWN*1.2,1))
		bag.floating=ground.is_empty() or Vector3(ground.position).y<water_y+.02
		# In the air it falls, under water it rises: nothing jumps to its place.
		if at.y<level-.3 or (ground.is_empty() and at.y>level+.4):bag.let_go(Vector3.ZERO)
		if player.restoration_complete:bag.bleed()
	else:
		var below:=player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.5,Vector3(at.x,level-.3,at.z),1))
		bag.floating=below.is_empty() and at.y<level+1.5;bag.set_process(bag.floating)
	_drops.append(bag)
	return bag
func _make_room(at: Vector3) -> void:
	var lying:=get_tree().get_nodes_in_group("animal_carcass")
	if lying.size()<24:return
	var farthest: Node3D=null;var most:=-1.0
	for body in lying:
		if body.carried or body.is_queued_for_deletion() or body.has_meta("on_rope") or body.get_parent()!=get_tree().current_scene:continue
		var apart:=minf(body.global_position.distance_to(at),body.global_position.distance_to(player.global_position))
		if apart>most:most=apart;farthest=body
	if farthest!=null:farthest.remove_from_group("animal_carcass");farthest.queue_free()
func on_death() -> void:
	player.get_node("HuntingCargo").on_death()
	player.get_node("BoatBuilding").cancel_build()
	player.get_node("BoatBuilding").close()
	cancel_action();close_menu()
	player.get_node("SurvivalAction").stop()
	# Recovery keeps the exact slot layout, including full stacks and hotbar.
	# Existing world loot and chest contents remain available in older saves.
	player.get_node("BoatBuilding").return_home()
	var raft:=get_tree().get_first_node_in_group("raft") as Node3D
	if raft!=null:player.global_position=raft.global_position+Vector3(0,1.4,0)
	player.velocity=Vector3.ZERO;player.is_swimming=false
	player.call("_queue_save")
func save_state() -> Dictionary:
	var drops: Array=[]
	for bag in _drops:
		if not is_instance_valid(bag) or bag.empty():continue
		var at:=bag.global_position
		var entry: Dictionary={"p":[at.x,at.y,at.z],"contents":bag.contents.duplicate(true)}
		if bag.is_in_group("animal_carcass"):
			entry["species"]=bag.species;entry["floating"]=bag.floating;entry["carried"]=bag.carried;entry["yaw"]=bag.global_rotation.y;entry.merge(bag.support_record())
		drops.append(entry)
	return {"version":1,"drops":drops}
func _restore_drops() -> void:
	var data: Variant=Inventory.loaded_meta.get("survival_services",{})
	if not data is Dictionary or not data.get("drops",[]) is Array:return
	for entry in data.get("drops",[]).slice(0,64):
		if not entry is Dictionary or not entry.get("p") is Array or entry.p.size()!=3 or not entry.get("contents") is Array:continue
		var numeric:=true
		for coordinate in entry.p:
			if not (coordinate is float or coordinate is int):numeric=false;break
		if not numeric:continue
		var at:=Vector3(float(entry.p[0]),float(entry.p[1]),float(entry.p[2]))
		if not at.is_finite() or at.length()>200000:continue
		var species: String=str(entry.get("species",""))
		if not species.is_empty() and not preload("res://scripts/animal_carcass.gd").MODELS.has(species):continue
		var bag:=drop_items(entry.contents,at,species)
		if not species.is_empty():
			bag.global_position=at;bag.global_rotation.y=float(entry.get("yaw",0));bag.floating=bool(entry.get("floating",false))
			if entry.get("carried",false)==true:player.get_node("HuntingCargo").restore_carried.call_deferred(bag)
			elif entry.get("support","") in ["boat","raft"]:player.get_node("HuntingCargo").restore_support.call_deferred(bag,entry)

func _process(delta: float) -> void:
	advance_action(delta)
	if menu_open and (_blocked() or (is_instance_valid(storage) and not _near(storage)) or (is_instance_valid(station) and not _near(station))):close_menu()
	_progress_tick+=delta
	if _progress_tick>=.1:
		_progress_tick=0.0
		if is_instance_valid(focused_job) and not focused_job.job.is_empty() and focused_job.job.kind!="ready" and not busy():
			ui.show_progress(_job_label,1.0-float(focused_job.job.remaining)/float(focused_job.job.duration))
		elif not busy():ui.hide_progress()
	_light_tick+=delta
	if _light_tick>=.5:_light_tick=0.0;_limit_lights()
func _limit_lights() -> void:
	var sources: Array[Node3D]=[]
	var eligible: Array[Node3D]=[]
	for group in LIGHT_GROUPS:
		for source in get_tree().get_nodes_in_group(group):
			if source.is_queued_for_deletion():continue
			sources.append(source)
			if _wants_light(source):eligible.append(source)
	# Retain nearby selected lights through small movement around a distance tie.
	eligible.sort_custom(func(a,b):
		var a_distance: float=player.global_position.distance_to(a.global_position)-(LIGHT_SELECTION_MARGIN if _light_ids.has(a.get_instance_id()) else 0.0)
		var b_distance: float=player.global_position.distance_to(b.global_position)-(LIGHT_SELECTION_MARGIN if _light_ids.has(b.get_instance_id()) else 0.0)
		if is_equal_approx(a_distance,b_distance):return a.get_instance_id()<b.get_instance_id()
		return a_distance<b_distance)
	_light_ids.clear()
	for index in mini(LIGHT_BUDGET,eligible.size()):_light_ids[eligible[index].get_instance_id()]=true
	for source in sources:source.set_meta("light_allowed",_light_ids.has(source.get_instance_id()))

func _wants_light(source: Node3D) -> bool:
	if not source.is_in_group("electric_lamp"):
		return source.get("burning")==true and float(source.get("fuel"))>0.0
	if not source.enabled or not source.led_cell or source.led_battery<=0 or not str(source.fault).is_empty():return false
	if not source.automatic_night:return true
	var scene:=get_tree().current_scene
	var sky: Node=scene.get_node_or_null("Sky3D") if scene!=null else null
	var hour: float=float(sky.get("current_time")) if sky!=null else 0.0
	return hour<6.0 or hour>=18.0
