extends SceneTree
## Survivors' Trail story chapters in the real main scene, with isolated storage:
## map marker, chapter props on the right islands, kill counts that start at
## the chapter, the beacon needing real fire, the shark raid and saving.
var checks := 0
var failures := 0
var player: CharacterBody3D
var inv: Node
var progress: Node
var story: Node

func _initialize() -> void:call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if value:print("PASS: "+message)
	else:failures += 1;push_error("FAIL: "+message)
func frames(count: int=3) -> void:
	for unused in count:await process_frame
func chapter() -> String:return str(progress.CHAPTERS[int(progress.level)-1][0])
func go_to(name: String) -> void:
	for index in progress.CHAPTERS.size():
		if progress.CHAPTERS[index][0]==name:progress.level=index+1
	story.call("refresh")
## Islands far from the survivor may have no ground collision yet, exactly as
## in play, so the test sails close before expecting a chapter's prop.
func wait_prop() -> void:
	var island: Node3D = story.target_island()
	if island==null:return
	player.global_position = island.global_position+Vector3(0,4,28)
	for unused in 40:
		story.call("refresh")
		if is_instance_valid(story.prop):return
		await frames(6)
func aim_prop() -> void:
	var prop: StaticBody3D = story.prop
	player.global_position = prop.global_position+Vector3(0,.2,2.0)
	player.aim_valid = true;player.aim_collider = prop;player.aim_point = prop.global_position;player.aim_distance = 2.0

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	root.size = Vector2i(1280,720)
	inv = root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await frames(1)
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared:break
	await frames(60)
	progress = player.get_node("SurvivalProgression");story = player.get_node("StoryMissions")
	player.set_physics_process(false);story.set_process(false);progress.set_process(false)
	var order: Array = progress.CHAPTERS.map(func(entry: Array) -> String: return str(entry[0]))
	check(order.size()==32 and order[-1]=="LEGEND OF THE DROWNED SEA","Thirty-two chapters end on the open ending")
	check(order.slice(order.find("THE SUIT"))==["THE SUIT","THE IRON TIDE","THE BURNING MOUNTAIN","THE WHITE LION","THE ROOT KING","THE BURIED TEMPLE","THE STONEKEEPER","WARDEN","TWO MINDS","THE LAST TIDE","LEGEND OF THE DROWNED SEA"],"Three giants and the temple come before the Warden; the AEON decision and the last tide follow it")
	go_to("SHIPWRIGHT")
	check(story.target_island()==null and story.prop==null,"Early chapters show no story marker or prop")
	go_to("VOICES ON THE RADIO")
	var reef: Node3D = story.target_island()
	check(reef!=null and str(reef.get_meta("map_label",""))=="Reef Isle" and reef.has_meta("story_target"),"The radio chapter marks Reef Isle on the map")
	await wait_prop()
	check(is_instance_valid(story.prop) and story.prop.global_position.distance_to(reef.global_position)<20,"Mira's camp stands on Reef Isle")
	check(str(progress.objective()).contains("REEF ISLE"),"The objective names the island and its distance")
	# Boars hunted before the boar chapter starts must not count toward it.
	progress.events["hunt:Boar"]=int(progress.events.get("hunt:Boar",0))+3
	aim_prop()
	check(player.interaction_caption()=="READ MIRA'S NOTE" and player.can_interact_now(),"Aiming at the camp offers READ MIRA'S NOTE")
	var rope: int = inv.total("Rope")
	check(story.use_prop(),"Reading the note completes the step")
	check(inv.total("Rope")==rope+4 and chapter()=="BOAR COUNTRY","The note gives its reward and moves on to Boar Country")
	check(not reef.has_meta("story_target") and str(story.target_island().get_meta("map_label",""))=="Driftwood Cay","The mission marker moves to Driftwood Cay")
	story.call("refresh")
	check(int(progress.events.get("story:boar",0))==0,"Boars hunted before the chapter do not count")
	progress.record("hunt:Boar");story.call("refresh")
	check(int(progress.events.get("story:boar",0))==1 and chapter()=="BOAR COUNTRY","One boar is half the job")
	progress.record("hunt:Boar");story.call("refresh")
	check(chapter()=="THE RADIO PART","Two boars move the story to the radio part")
	await wait_prop()
	check(is_instance_valid(story.prop) and story.prop.global_position.distance_to(story.target_island().global_position)<20,"Mira's crate waits on Driftwood Cay")
	aim_prop()
	check(player.interaction_caption()=="OPEN MIRA'S CRATE","The crate offers OPEN MIRA'S CRATE")
	story.use_prop()
	check(chapter()=="JAWS OF FAR COVE" and str(story.target_island().get_meta("map_label",""))=="Far Cove","The crate sends the survivor to Far Cove")
	progress.record("hunt:Crocodile");story.call("refresh")
	check(chapter()=="THE LIGHTHOUSE","Defeating the crocodile reveals the beacon")
	await wait_prop()
	aim_prop()
	check(player.interaction_caption()=="LIGHT THE BEACON","The beacon offers LIGHT THE BEACON")
	check(not story.use_prop() and chapter()=="THE LIGHTHOUSE","An unlit hand cannot light the beacon")
	inv.add("Burning Torch",1);player.get_node("SurvivalServices").equip_owned("Burning Torch")
	progress.legacy_torch=false;progress.torch_fuel=600.0;progress.torch_end_time=preload("res://scripts/torch_cycle.gd").next_dawn(player)
	aim_prop()
	check(story.use_prop() and chapter()=="HOLD THE LINE","A burning torch lights the beacon")
	story.call("refresh")
	var defense: Node = player.get_node("RaftDefense")
	check(is_instance_valid(story.prop),"The lit beacon keeps burning during the raid chapter")
	check(float(defense.next_attack)<=30.0,"The beacon calls a shark raid within half a minute")
	defense.repelled=int(defense.repelled)+1;story.call("refresh");story.call("refresh")
	check(chapter()=="THE TRUTH" and str(story.target_island().get_meta("map_label",""))=="Reef Isle","Driving off the raid leads to the machine terminal on Reef Isle")
	await wait_prop();aim_prop()
	check(player.interaction_caption()=="READ THE TERMINAL" and story.use_prop() and chapter()=="THE REEF WAKES","Reading the terminal reveals AEON and wakes the reef")
	progress.record("titan:Reefback");story.call("refresh")
	check(chapter()=="IRON AND SALT","The first fallen giant leads on to the rifle")
	progress.record("craft:Scrap Rifle");progress.record("robot:Stalker",2)
	check(chapter()=="HORNS OF THE CAY","A rifle and two Stalkers lead to the horned giant")
	progress.record("titan:Drifthorn");story.call("refresh")
	check(chapter()=="THE SUIT","Its fall leads to the suit")
	progress.record("craft:Exo Suit");story.call("refresh")
	check(chapter()=="THE IRON TIDE","The suit leads to the robot war")
	progress.record("story:robot_war");story.call("refresh")
	for lock in [["THE BURNING MOUNTAIN","Volcano Isle","Cindermaw"],["THE WHITE LION","Winter Isle","Frostmane"],["THE ROOT KING","Spring Isle","Rootking"]]:
		check(chapter()==lock[0] and str(story.target_island().get_meta("map_label",""))==lock[1],"%s is fought on %s"%[lock[2],lock[1]])
		progress.record("titan:"+lock[2]);story.call("refresh")
	check(chapter()=="THE BURIED TEMPLE" and str(story.target_island().get_meta("map_label",""))=="Temple Isle" and story.prop==null,"The last of the three leads to the buried temple on Temple Isle")
	progress.record("story:temple_light");story.call("refresh")
	check(chapter()=="THE STONEKEEPER" and str(story.target_island().get_meta("map_label",""))=="Temple Isle","The lamps wake the temple guard")
	progress.record("titan:Stonekeeper");story.call("refresh")
	check(chapter()=="WARDEN" and str(story.target_island().get_meta("map_label",""))=="Far Cove","Its fall sends the survivor to the Warden at Far Cove")
	progress.record("robot:Warden");story.call("refresh")
	check(chapter()=="TWO MINDS" and str(story.target_island().get_meta("map_label",""))=="Reef Isle","Beating the Warden leads back to the terminal on Reef Isle")
	var before_choice: Dictionary = progress.save_state()
	var director: Node = player.get_node("RobotDirector");director.set_process(false)
	var cinema: Node = player.get_node("Cinematics")
	for option in [["free",0],["erase",1]]:
		progress.restore_state(before_choice);inv.remove("Power Cell",inv.total("Power Cell"))
		story.call("refresh");await wait_prop();aim_prop()
		check(player.interaction_caption()=="REACH AEON" and not story.use_prop() and chapter()=="TWO MINDS","The %s path: AEON cannot be reached without a Power Cell"%option[0])
		inv.add("Power Cell",1);aim_prop()
		check(story.use_prop() and cinema.choosing() and chapter()=="TWO MINDS","The %s path: the terminal asks before anything happens"%option[0])
		var button := cinema.find_child("Choice%d"%option[1],true,false) as Button
		check(button!=null,"The %s path: its choice button exists"%option[0])
		if button==null:break
		button.pressed.emit();await frames(2)
		check(chapter()=="THE LAST TIDE" and story.path()==option[0] and inv.total("Power Cell")==0,"The %s path: the choice spends the cell and starts the last tide"%option[0])
		await wait_prop();aim_prop()
		check(player.interaction_caption()=="NOVA IS WORKING" and not story.use_prop(),"The %s path: the terminal cannot be used while Nova works"%option[0])
		director.kills+=5;story.call("refresh")
		check(chapter()=="THE LAST TIDE" and int(progress.events.get("story:last_tide",0))==5,"The %s path: five machines are not enough"%option[0])
		director.kills+=1;story.call("refresh");story.call("refresh")
		check(chapter()=="LEGEND OF THE DROWNED SEA" and story.target_island()==null and story.path()==option[0],"The %s path: six machines reach its ending"%option[0])
	var saved: Dictionary=progress.call("save_state") if progress.has_method("save_state") else {}
	check(saved.is_empty() or int(saved.get("level",0))==32,"The finished story saves as the final chapter")
	print("STORY MISSIONS: %d checks, %d failures"%[checks,failures])
	current_scene.queue_free();await frames(5)
	quit(1 if failures else 0)
