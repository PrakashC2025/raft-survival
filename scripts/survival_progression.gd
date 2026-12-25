extends Node3D
## Activity-based chapters. Materials granted for testing never advance missions.
const UNLOCKS := {"WaterPurifier": 2, "WindGenerator": 3, "ElectricLamp": 3,
	"ElectricPurifier": 4, "RescueRadio": 5,
	"Salvage Pistol": 8, "Ammo Clip": 8, "Power Cell": 9, "Scrap Rifle": 18, "Power Sword": 14, "Suit Core": 22, "Exo Suit": 22, "Arc Cannon": 22,
	"Guard Frame": 20, "Guard Legs": 20, "Guard Cannon": 20, "Guard Mind": 20,
	"Sparrow Robot": 20, "Kite Robot": 20, "Shell Robot": 20, "Mender Robot": 20, "Ram Robot": 20}
## Chapter order of saves written before chapters were saved by name.
const OLD_ORDER := ["MAKE CAMP","SAFE WATER","HARNESS THE WIND","POWERED CAMP","SEND A SIGNAL","OCEAN SURVIVOR","THE DROWNED ISLANDS",
	"REEF HUNTER","SHIPWRIGHT","VOICES ON THE RADIO","BOAR COUNTRY","THE RADIO PART","JAWS OF FAR COVE","THE LIGHTHOUSE","HOLD THE LINE","THE TRUTH"]
const CHAPTERS := [
	["MAKE CAMP", "Craft a fishing rod and spear; build a campfire.", {"craft:Fishing Rod": 1, "craft:Spear": 1, "build:Bonfire": 1}],
	["SAFE WATER", "Build a Water Purifier; collect two distilled waters.", {"build:WaterPurifier": 1, "purify": 2}],
	["HARNESS THE WIND", "Build a Wind Generator; generate power.", {"build:WindGenerator": 1, "power": 1}],
	["POWERED CAMP", "Build an Electric Purifier; collect two powered waters.", {"build:ElectricPurifier": 1, "electric_purify": 2}],
	["SEND A SIGNAL", "Build a Rescue Radio; power and transmit an SOS.", {"build:RescueRadio": 1, "signal": 1}],
	["OCEAN SURVIVOR", "Someone answered your radio. Get food and supplies before the machines come.", {"catch_fish": 3, "salvage_cache": 1}],
	["EYES IN THE SKY", "Your SOS woke the machines. Bring down their scout with an arrow or a spear.", {"robot:Skimmer": 1}],
	["FIRST SHOT", "Turn its parts into a Salvage Pistol and shoot down the next scouts.", {"craft:Salvage Pistol": 1, "robot:Skimmer": 3}],
	["THE DROWNED ISLANDS", "Nova can scan again. Sail to the islands and look for people.", {"explore_island": 2}],
	["REEF HUNTER", "Food runs short. Dive the reef and hunt with your spear.", {"hunt:Fish": 2}],
	["SHIPWRIGHT", "The far islands need a real boat. Build a rowboat at the workshop.", {"build_boat": 1}],
	["VOICES ON THE RADIO", "A survivor called Mira is calling from Reef Isle. Sail there and find her camp.", {"story:mira_camp": 1}],
	["BOAR COUNTRY", "Wild boars wrecked Mira's stores. Hunt two boars on Driftwood Cay.", {"story:boar": 2}],
	["THE RADIO PART", "Find Mira's crate on Driftwood Cay and take the radio part.", {"story:radio_part": 1}],
	["JAWS OF FAR COVE", "A huge crocodile guards the cove at Far Cove. Defeat it.", {"story:croc": 1}],
	["THE LIGHTHOUSE", "Carry a burning torch to the beacon at Far Cove and light it.", {"story:beacon": 1}],
	["HOLD THE LINE", "The beacon drew the sharks. Defend your raft and drive off a shark raid.", {"story:raid": 1}],
	["THE TRUTH", "A machine terminal on Reef Isle is calling you by name. Go and read it.", {"story:terminal": 1}],
	["THE REEF WAKES", "The terminal woke something under Reef Isle. Break its knees, pull it down with a rope, climb its back and put out the core.", {"titan:Reefback": 1}],
	["IRON AND SALT", "Craft a Scrap Rifle and destroy the Stalkers guarding Driftwood Cay.", {"craft:Scrap Rifle": 1, "robot:Stalker": 2}],
	["HORNS OF THE CAY", "Drifthorn charges at anything that moves on Driftwood Cay. Make it hit a wall, then bring it down.", {"titan:Drifthorn": 1}],
	["THE SUIT", "Build a Suit Core from power cells, then the Exo Suit.", {"craft:Exo Suit": 1}],
	["THE IRON TIDE", "AEON is sending an army. Build your own robots and win the war.", {"story:robot_war": 1}],
	["THE BURNING MOUNTAIN", "Three more machines sit on the gates of the far islands. Start with the furnace on Volcano Isle.", {"titan:Cindermaw": 1}],
	["THE WHITE LION", "A white war machine with a steel mane guards Winter Isle. Climb it and break its locks.", {"titan:Frostmane": 1}],
	["THE ROOT KING", "A giant harvester is cutting down Spring Isle. Watch its saw, and stop it.", {"titan:Rootking": 1}],
	["THE BURIED TEMPLE", "Nova sees old stone under the sand of Temple Isle, where AEON has no map. Cut the roots off the gate with an axe, your sword or plasma, then light the four lamps.", {"story:temple_light": 1}],
	["THE STONEKEEPER", "The lamps woke Guardian 01, the largest machine AEON ever built. Bring it down.", {"titan:Stonekeeper": 1}],
	["WARDEN", "AEON's Warden holds Far Cove. Wear the suit, load your rifle, and break the red core in its chest.", {"robot:Warden": 1}],
	["TWO MINDS", "AEON can be reached now. Carry a Power Cell to the terminal on Reef Isle and decide its fate.", {"story:uplink": 1}],
	["THE LAST TIDE", "AEON sends everything it has left. Destroy six machines while Nova works.", {"story:last_tide": 6}],
	["LEGEND OF THE DROWNED SEA", "The long war is over and the sea is yours. Explore, hunt, build, and find who else is left.", {}]
]
var level := 1
var events: Dictionary = {}
var diving_tank := false
const AIR_CAPACITY := 180.0
var air_tank_seconds := 0.0
## The bag keeps the tank while it is worn. A new survivor's first tank comes
## full; after that the remaining air stays with it until it is refilled.
var tank_used := false
var _tank_owed := false     # an older save wore a tank that was not in the bag
var _tank_carried := false
var _air_refill := 0.0
var _refill_damage := 0
var _refill_start := Vector3.ZERO
var _back_tank: Node3D
var _tank_rig: Skeleton3D
var _tank_chest := -1
var _tank_dressed := -1
var _tank_spine := 0
var _tank_neck := 0
## Worn cylinder: a little smaller than the crafted item so it spans the back
## from the hips to just under the head; pushed out half the torso depth
## plus the cylinder radius.
const TANK_WORN_SCALE := .92
const TANK_BACK_OFFSET := .200
const TANK_SUIT_DEPTH := .035
var oxygen := 100.0
var stamina := 100.0
var wetness := 0.0
var torch_fuel := 0.0
var torch_end_time := 0.0
var legacy_torch := false
const TORCH_CYCLE := preload("res://scripts/torch_cycle.gd")
const TORCH_VISUAL := preload("res://scripts/torch_visual.gd")
var _mount_preview: MeshInstance3D
var _preview_tick := 0.0
var _torch_light: OmniLight3D
var _third_torch: Node3D
var _crackle: AudioStreamPlayer3D
var _tick := 0.0
var player: CharacterBody3D

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	var fire_actions:=preload("res://scripts/fire_actions.gd").new()
	fire_actions.name="FireActions";player.add_child(fire_actions)
	add_to_group("survival_progression")
	var saved: Variant = Inventory.loaded_meta.get("progression", {})
	if saved is Dictionary:
		restore_state(saved)
	# Existing owned/built equipment remains valid and contributes to knowledge.
	call_deferred("_recover_existing_camp")
	_torch_light = OmniLight3D.new()
	_torch_light.name = "TorchLight"
	_torch_light.light_color = Color(1,0.51,0.19)
	_torch_light.light_energy = TORCH_VISUAL.LIGHT_ENERGY
	_torch_light.omni_range = TORCH_VISUAL.LIGHT_RANGE
	_torch_light.omni_attenuation = TORCH_VISUAL.LIGHT_ATTENUATION
	_torch_light.shadow_enabled = false
	_torch_light.position = Vector3(0,1.2,0)
	add_child(_torch_light)
	_third_torch = TORCH_VISUAL.new()
	_third_torch.position = Vector3(0.35,0.7,-0.12)
	add_child(_third_torch)
	preload("res://scripts/rope_hand_grip.gd").attach(_third_torch,player.get_node("Body"))
	var grip := _third_torch.get_node_or_null("AnimatedHandGrip")
	if grip != null: grip.set("upright",true)
	_torch_light.hide()
	_third_torch.hide()
	_crackle = AudioStreamPlayer3D.new()
	_crackle.stream = preload("res://scripts/survival_audio.gd").fire_stream()
	_crackle.volume_db = -28
	_crackle.max_distance = 8
	add_child(_crackle)
	_mount_preview=MeshInstance3D.new()
	var ghost:=CylinderMesh.new();ghost.top_radius=.04;ghost.bottom_radius=.02;ghost.height=.72;ghost.radial_segments=8
	var material:=StandardMaterial3D.new();material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;material.albedo_color=Color(0.2,0.8,1.0,0.45);_mount_preview.mesh=ghost
	_mount_preview.material_override=material;_mount_preview.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mount_preview);_mount_preview.hide()
	_back_tank=preload("res://scripts/dive_visual.gd").tank()
	_back_tank.name="EquippedAirTank";player.get_node("Body").add_child(_back_tank)
	preload("res://scripts/dive_visual.gd").add_worn_harness(_back_tank)
	_back_tank.position=Vector3(0,.20,.23)
	_back_tank.hide()
	for candidate in player.get_node("Body").find_children("*", "Skeleton3D", true, false):
		var rig := candidate as Skeleton3D
		var chest := rig.find_bone("Chest")
		if chest>=0:
			_tank_rig=rig;_tank_chest=chest
			rig.skeleton_updated.connect(_update_back_tank)
			_tank_spine=maxi(rig.find_bone("Spine"),0);_tank_neck=maxi(rig.find_bone("Neck"),chest)
			break

func _update_back_tank() -> void:
	if not is_instance_valid(_back_tank): return
	_back_tank.visible=diving_tank and player.cam_mode>=1
	if not _back_tank.visible or not is_instance_valid(_tank_rig) or _tank_chest<0: return
	# The cylinder hangs on the chest bone itself, after every pose has been put
	# on, so it stays on the back while flying, swimming or bending over.
	var rest := _tank_rig.get_bone_global_rest(_tank_chest).basis.orthonormalized()
	var pose := _tank_rig.get_bone_global_pose(_tank_chest)
	var turned := (_tank_rig.global_basis.orthonormalized()*pose.basis.orthonormalized()*rest.inverse()).orthonormalized()
	# The model looks along +z, the survivor along -z.
	var at := Basis(-turned.x,turned.y,-turned.z).orthonormalized()
	var suit := player.get_node_or_null("ExoSuit")
	var dressed: bool = suit!=null and suit.active()
	var depth := TANK_BACK_OFFSET+(TANK_SUIT_DEPTH if dressed else 0.0)
	# The straps reach round the chest, wider and deeper over the suit.
	if _tank_dressed!=int(dressed):
		_tank_dressed = int(dressed)
		var reach := Vector3(1.18,1.0,1.26) if dressed else Vector3(1.0,1.0,1.08)
		for part in _back_tank.get_children():
			if not (str(part.name).begins_with("ShoulderStrap") or str(part.name) in ["WaistBelt","BeltBuckle"]): continue
			if not part.has_meta("fit"): part.set_meta("fit",part.transform)
			part.transform = Transform3D(Basis.from_scale(reach),Vector3.ZERO)*(part.get_meta("fit") as Transform3D)
	_back_tank.global_transform = Transform3D(at.scaled(Vector3.ONE*TANK_WORN_SCALE),_tank_rig.global_transform*pose.origin+at.z*depth-at.y*.05)

func _recover_existing_camp() -> void:
	await get_tree().physics_frame
	for item in Inventory.ITEM_RECIPES:
		if Inventory.has(item, 1):
			record("craft:" + item)
	for piece in get_tree().get_nodes_in_group("build_surface"):
		var type := str(player.call("_find_piece_name", piece))
		if not type.is_empty():
			record("build:" + type)
	# Saves from before the story missions keep an already-built rowboat.
	if bool(player.get("raft_boat_built")) and not events.has("build_boat"):
		record("build_boat")

func record(event: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	events[event] = mini(10000, int(events.get(event, 0)) + amount)
	advance_chapters()

## Moves on through every chapter whose needs are met (story counters can be
## set directly by StoryMissions, which then calls this).
func advance_chapters() -> void:
	var previous := level
	while level < CHAPTERS.size() and chapter_complete():
		level += 1
	if level != previous:
		player.call("_hud_toast", "NEW MISSION · %s" % CHAPTERS[level - 1][0])
		player.call("_queue_save")
		if bool(player.get("restoration_complete")): player.call_deferred("checkpoint",str(CHAPTERS[level-2][0]))

func chapter_complete() -> bool:
	var needs: Dictionary = CHAPTERS[level - 1][2]
	if needs.is_empty():
		return false
	for event in needs:
		if int(events.get(event, 0)) < int(needs[event]):
			return false
	return true

## True once the story has got to this chapter (or past it).
func reached(chapter: String) -> bool:
	for index in CHAPTERS.size():
		if CHAPTERS[index][0]==chapter: return level>index
	return false

## The sea chart is found, not given: it is rolled up in the first drifting
## cargo. Saves already past that point keep theirs.
func has_chart() -> bool:
	return int(events.get("chart",0))>0 or int(events.get("salvage_cache",0))>0 or int(events.get("explore_island",0))>0 or reached("THE DROWNED ISLANDS")

func unlocked(recipe: String) -> bool:
	return level >= int(UNLOCKS.get(recipe, 1))

func objective() -> String:
	var needs: Dictionary = CHAPTERS[level - 1][2]
	for event in needs:
		var have := mini(int(events.get(event, 0)), int(needs[event]))
		if have >= int(needs[event]):
			continue
		var description := str(event).replace("craft:", "Craft ").replace("build:", "Build ")
		match event:
			"purify": description = "Collect distilled water"
			"power": description = "Generate wind electricity"
			"electric_purify": description = "Collect powered water"
			"signal": description = "Transmit powered SOS"
			"catch_fish": description = "Catch fish with your rod"
			"salvage_cache": description = "Recover drifting cargo"
			"explore_island": description = "Explore islands"
			"build_boat": description = "Build a rowboat"
			"hunt:Fish": description = "Spear fish underwater"
			"story:mira_camp": description = "Find Mira's camp"
			"story:boar": description = "Hunt boars on Driftwood Cay"
			"story:radio_part": description = "Recover the radio part"
			"story:croc": description = "Defeat the Far Cove crocodile"
			"story:beacon": description = "Light the lighthouse beacon"
			"story:terminal": description = "Read the machine terminal"
			"titan:Reefback","titan:Drifthorn","titan:Cindermaw","titan:Frostmane","titan:Rootking","titan:Stonekeeper": description = "Bring down "+str(event).trim_prefix("titan:")
			"robot:Skimmer": description = "Shoot down Skimmers"
			"robot:Stalker": description = "Destroy Stalkers"
			"robot:Warden": description = "Defeat the Warden"
			"story:raid": description = "Drive off a shark raid"
		var story := player.get_node_or_null("StoryMissions")
		var where := str(story.call("objective_hint")) if story != null and (str(event).begins_with("story:") or str(event).begins_with("titan:") or str(event) in ["robot:Stalker","robot:Warden"]) else ""
		return "%s · %d/%d%s" % [description, have, int(needs[event]), "" if where.is_empty() else " · "+where]
	var salvage:=player.get_node_or_null("OceanSalvage")
	return str(salvage.objective()) if level==CHAPTERS.size() and salvage!=null else str(CHAPTERS[level - 1][1])

## Puts the tank on the back, or takes it off. The item stays in the bag.
func toggle_tank() -> bool:
	if diving_tank:
		diving_tank = false
		_air_refill = 0.0
		player.call("_hud_toast","AIR TANK OFF · %d:%02d LEFT"%[floori(air_tank_seconds/60.0),int(air_tank_seconds)%60])
	elif Inventory.has("Diving Tank",1):
		diving_tank = true
		if not tank_used: air_tank_seconds = AIR_CAPACITY
		tank_used = true
		player.call("_hud_toast","AIR TANK ON · %d:%02d · REFILL ON DRY GROUND"%[floori(air_tank_seconds/60.0),int(air_tank_seconds)%60])
	else:
		return false
	_update_back_tank()
	player.call("play_action","install",1.2)
	player.call("_queue_save")
	return true

## A worn tank that leaves the bag (stored, dropped, lost) comes off too.
func _sync_tank_item() -> void:
	var has := Inventory.has("Diving Tank",1)
	if _tank_owed and (has or Inventory.add("Diving Tank",1)==0):
		_tank_owed = false
		has = true
	if diving_tank and _tank_carried and not has:
		diving_tank = false
		player.call("_hud_toast","AIR TANK OFF · IT LEFT YOUR BAG")
	_tank_carried = has

func _process(delta: float) -> void:
	var scene:=get_tree().current_scene
	if scene==null:return
	_update_back_tank()
	if _air_refill>0:
		var _hud:=player.get_node_or_null("CanvasLayer/SurvivalHUD")
		if player.is_swimming or GameSettings.is_open or Stats.damage_revision!=_refill_damage or player.global_position.distance_to(_refill_start)>.25:
			_air_refill=0;player.get_node("SurvivalAction").call("stop")
		else:
			_air_refill=maxf(0, _air_refill-delta)
			if _air_refill==0:air_tank_seconds=AIR_CAPACITY;player.call("_hud_toast","AIR TANK REFILLED · 3:00");player.get_node("SurvivalAction").call("stop")
	var equipped := str(player.get("active_item")) in ["Torch", "Burning Torch"]
	var construction: bool = bool(player.get("build_mode")) or is_instance_valid(player.get("_editing"))
	if torch_fuel>0 or torch_end_time>0:
		if torch_end_time<=0:torch_end_time=TORCH_CYCLE.next_dawn(player)
		var remaining:=TORCH_CYCLE.seconds_left(player,torch_end_time)
		if remaining<=0:extinguish_torch()
		elif torch_fuel>0 or Inventory.has("Burning Torch",1):torch_fuel=remaining
	if str(player.get("active_item"))=="Burning Torch" and torch_fuel<=0:extinguish_torch()
	sync_torch_effects()
	var lit := is_held_lit() and Stats.health > 0
	var fire_pose: bool=player.get_node("SurvivalAction").kind in ["ignite_fire","snuff_fire","torch_light","torch_kindle","torch_extinguish"]
	_preview_tick+=delta
	if _preview_tick>=.1:
		_preview_tick=0.0;_update_mount_preview(equipped and not construction and not fire_pose)
	if Stats.health <= 0.0:
		return
	_tick += delta
	if _tick < 0.25:
		return
	var step := minf(_tick, 1.0)
	_tick = 0.0
	_sync_tank_item()
	_check_island_visit()
	var moving := Vector2(player.velocity.x, player.velocity.z).length()
	var swimming := bool(player.get("is_swimming"))
	var rain := get_tree().get_first_node_in_group("rain_system")
	var exposed := false
	if rain != null and rain.call("is_raining"):
		var start: Vector3 = player.get_node("CamPivot").global_position+Vector3.UP*.05
		var ray := PhysicsRayQueryParameters3D.create(start,start+Vector3.UP*8,1,[player.get_rid()])
		exposed = player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	if lit and (swimming or exposed):
		extinguish_torch()
		player.call("_hud_toast","TORCH WET · RELIGHT AT A SHELTERED CAMPFIRE")
	var climber := player.get_node_or_null("TreeClimber")
	stamina = clampf(stamina + (0.0 if climber!=null and climber.active else -5.0 if swimming and moving > 1.8 else (-3.0 if moving > 4.0 else (11.2 if Stats.has_buff("energy") else 7.0))) * step, 0, 100)
	wetness = clampf(wetness + (12.0 if swimming else (3.0*clampf(float(rain.get("_intensity")),0.0,1.0) if exposed else (-10.0 if Stats.has_buff("warm") else -5.0))) * step, 0, 100)
	# Breath follows the survivor's head, not the camera: in third person the
	# camera can sit above the water while the head is under it, or below the
	# surface while the head is in the air.
	var head: Vector3 = (player.get_node("CamPivot") as Node3D).global_position
	var ocean := scene.get_node_or_null("Ocean")
	var underwater := ocean != null and head.y < float(ocean.call("get_height", head))
	var supplied := underwater and diving_tank and air_tank_seconds>0
	if supplied: air_tank_seconds=maxf(0,air_tank_seconds-step)
	var breath_rate := (1.0 if supplied else -5.0) if underwater else 18.0
	oxygen = clampf(oxygen + breath_rate * step, 0, 100)
	if underwater and oxygen <= 0.0:
		Stats.change_health(-8.0 * step)

## Story mission: each island counts once when the survivor stands near its shore.
func _check_island_visit() -> void:
	for island in get_tree().get_nodes_in_group("island"):
		var node := island as Node3D
		if node == null:
			continue
		var key := "visited:" + str(node.name)
		if events.has(key):
			continue
		var reach := float(node.get_meta("arrival_radius", 14.0)) + 6.0
		var offset := player.global_position - node.global_position
		if Vector2(offset.x, offset.z).length() <= reach:
			events[key] = 1
			player.call("_hud_toast", "ISLAND EXPLORED · " + str(node.get_meta("map_label", node.name)).to_upper())
			record("explore_island")

func can_refill_air() -> bool:
	return diving_tank and air_tank_seconds<AIR_CAPACITY-1 and _air_refill<=0 and not player.is_swimming and player.is_on_floor()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT] and _air_refill>0:
		_air_refill=0
		if is_instance_valid(player):player.get_node("SurvivalAction").call("stop")

func refill_air() -> bool:
	if not can_refill_air(): return false
	_air_refill=6.0; _refill_damage=Stats.damage_revision; _refill_start=player.global_position
	player.call("play_action","pump",6.0,player.global_position)
	return true

func save_state() -> Dictionary:
	return {"level": level, "chapter": str(CHAPTERS[level-1][0]), "events": events.duplicate(), "diving_tank": diving_tank, "tank_used": tank_used, "tank_in_bag": not _tank_owed,
		"oxygen": oxygen, "air_tank_seconds": air_tank_seconds, "stamina": stamina, "wetness": wetness, "torch_fuel": torch_fuel, "torch_end_time": torch_end_time, "legacy_torch": legacy_torch}

func restore_state(data: Dictionary) -> void:
	# Chapters are found by name, so one added in the middle (THE IRON TIDE) never
	# sends a save back: a story already past it simply goes on.
	level = clampi(int(data.get("level", 1)), 1, CHAPTERS.size())
	# Older saves only have a number, counted in the older, shorter chapter list.
	var chapter := str(data.get("chapter", OLD_ORDER[mini(level,OLD_ORDER.size())-1]))
	for index in CHAPTERS.size():
		if CHAPTERS[index][0] == chapter: level = index + 1
	events.clear()
	var stored: Variant = data.get("events", {})
	if stored is Dictionary:
		for key in stored:
			events[str(key)] = clampi(int(stored[key]), 0, 10000)
	# Two counters had other names for a while.
	for renamed: Array in [["electric_water","electric_purify"],["build:Campfire","build:Bonfire"]]:
		if events.has(renamed[0]): events[renamed[1]] = maxi(int(events.get(renamed[1],0)),int(events[renamed[0]]))
	diving_tank = bool(data.get("diving_tank", false))
	air_tank_seconds = clampf(float(data.get("air_tank_seconds", AIR_CAPACITY if diving_tank else 0.0)), 0, AIR_CAPACITY)
	tank_used = bool(data.get("tank_used", diving_tank))
	_tank_owed = not bool(data.get("tank_in_bag", not diving_tank))
	_tank_carried = false
	oxygen = clampf(float(data.get("oxygen", 100)), 10, 100)
	stamina = clampf(float(data.get("stamina", 100)), 10, 100)
	wetness = clampf(float(data.get("wetness", 0)), 0, 100)
	torch_fuel = clampf(float(data.get("torch_fuel",0)),0,86400)
	torch_end_time=clampf(float(data.get("torch_end_time",0)),0,2400000000.0)
	legacy_torch=bool(data.get("legacy_torch",torch_fuel>0 and torch_end_time<=0))

func load_state(data: Dictionary) -> void:
	restore_state(data)

func is_held_lit() -> bool:
	return torch_fuel>0 and (str(player.active_item)=="Burning Torch" or (legacy_torch and str(player.active_item)=="Torch"))

func sync_torch_effects() -> void:
	var lit := is_held_lit() and Stats.health > 0
	var construction: bool = bool(player.get("build_mode")) or is_instance_valid(player.get("_editing"))
	var action := player.get_node_or_null("SurvivalAction")
	var fire_pose: bool = action != null and action.kind in ["ignite_fire","snuff_fire","torch_light","torch_kindle","torch_off","torch_extinguish"]
	var first: bool = int(player.get("cam_mode")) == 0
	var source: Node3D = null
	if is_instance_valid(_third_torch):
		_third_torch.visible = str(player.active_item) in ["Torch","Burning Torch"] and not first and not construction and not fire_pose
		_third_torch.call("set_burning",lit)
		if not first: source = _third_torch
	var hand := player.get("_hand_item") as Node3D
	if is_instance_valid(hand):
		for held in hand.get_children():
			if held.get_script() == TORCH_VISUAL and not held.is_queued_for_deletion():
				held.call("set_burning",lit)
				if first: source = held
	if action != null:
		for prop in [action.get("_torch_first"),action.get("_torch_third")]:
			if is_instance_valid(prop): prop.call("set_burning",lit)
		var action_torch := action.get("_torch_first" if first else "_torch_third") as Node3D
		if fire_pose and is_instance_valid(action_torch): source = action_torch
	if is_instance_valid(_torch_light):
		_torch_light.visible = lit and not construction
		_torch_light.light_energy = TORCH_VISUAL.light_energy_at(Time.get_ticks_msec() / 1000.0)
		if is_instance_valid(source): _torch_light.global_position = source.to_global(Vector3(0,.46,0))
	if is_instance_valid(_crackle):
		if is_instance_valid(_torch_light): _crackle.global_position = _torch_light.global_position
		if lit and not _crackle.playing: _crackle.play()
		elif not lit and _crackle.playing: _crackle.stop()

func held_torch_caption() -> String:
	var selected:=str(player.get("active_item"))
	if selected not in ["Torch","Burning Torch"] or not Inventory.has(selected,1):return ""
	var target := player.get("aim_collider") as Node3D
	if bool(player.aim_valid) and is_instance_valid(target):
		if target.is_in_group("wall_torch") and player.global_position.distance_to(target.global_position)<=3.2:
			if is_held_lit() and kindle_target_ready(target):return "LIGHT WALL TORCH"
			return "LIGHT TORCH" if not is_held_lit() and fire_source_ready(target) else "TAKE TORCH"
		if is_held_lit() and kindle_target_ready(target):return "LIGHT FIRE"
	if bool(player.call("_resolve_wall_torch").get("valid",false)) or _aiming_at_wall():return "PLACE TORCH"
	if is_held_lit():return "PUT OUT"
	if bool(player.aim_valid) and is_instance_valid(target) and fire_source_ready(target):return "LIGHT TORCH"
	return ""

func use_torch() -> void:
	var selected:=str(player.get("active_item"))
	if selected not in ["Torch","Burning Torch"] or not Inventory.has(selected,1):return
	if player.get_node("SurvivalServices")._blocked() or player.get_node("SurvivalServices").is_modal():return
	if bool(player.get("aim_valid")) and player.get("aim_collider") != null:
		var target := player.get("aim_collider") as Node3D
		if str(player.call("_find_piece_name",target)) == "WallTorch" and player.global_position.distance_to(target.global_position) <= 3.2:
			if not is_held_lit() and fire_source_ready(target):player.get_node("FireActions").start("torch_light",target)
			elif is_held_lit() and kindle_target_ready(target):player.get_node("FireActions").start("torch_kindle",target)
			else:target.call("interact_survival",player)
			return
		if is_held_lit() and kindle_target_ready(target):
			player.get_node("FireActions").start("torch_kindle",target);return
	if bool(player.call("_resolve_wall_torch").get("valid",false)) or _aiming_at_wall():
		# An invalid spot explains itself instead of snuffing the held flame.
		player.get_node("FireActions").start("torch_mount",player.aim_collider);return
	if is_held_lit():
		player.get_node("FireActions").start("torch_off")
	else:
		var fire:=player.get("aim_collider") as Node3D
		if bool(player.get("aim_valid")) and fire_source_ready(fire):
			player.get_node("FireActions").start("torch_light",fire)
		else:player.call("_hud_toast","AIM AT A LIT TORCH, BONFIRE OR COOKING SETUP")
	player.call("_queue_save")

func extinguish_torch() -> void:
	torch_fuel=0;torch_end_time=0;legacy_torch=false
	var count_value:=Inventory.total("Burning Torch")
	if count_value>0:Inventory.try_exchange({"Burning Torch":count_value},{"Torch":count_value})
	for box in get_tree().get_nodes_in_group("storage_box"):
		var changed:=false
		for entry in box.contents:
			if entry.get("item","")=="Burning Torch":entry.item="Torch";changed=true
		if changed:box.contents_changed.emit()
	sync_torch_effects()

func _update_mount_preview(lit: bool) -> void:
	_mount_preview.hide()
	if not lit or player.get_node("SurvivalServices")._blocked() or player.get_node("SurvivalServices").is_modal():return
	var target:=player.get("aim_collider") as Node3D
	if not is_instance_valid(target) or not player.aim_valid or player.aim_distance>5:return
	if target.name!="LeafBody" and str(player.call("_find_piece_name",target)) not in ["Wall","Window","Door"]:return
	var placement: Dictionary=player.call("_resolve_wall_torch")
	var valid:=bool(placement.get("valid",false))
	if valid:_mount_preview.global_transform=placement.transform;_mount_preview.global_position+=_mount_preview.global_basis.y*.13
	else:_mount_preview.global_position=player.aim_point+player.aim_normal*.2
	(_mount_preview.material_override as StandardMaterial3D).albedo_color=Color(.2,1.,.4,.45) if valid else Color(1.,.15,.1,.45)
	_mount_preview.show()

## An unlit fire, cooking fire or wall torch that a burning held torch can light.
func kindle_target_ready(target: Node3D) -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not target.is_queued_for_deletion() \
		and player.global_position.distance_to(target.global_position)<=3.5 \
		and (target.is_in_group("campfire") or target.is_in_group("wall_torch")) \
		and target.get("burning")!=true and target.has_method("exposed_to_rain") and not target.call("exposed_to_rain")

## Aiming at a wall-like piece within a few steps, even where the exact spot is not usable.
func _aiming_at_wall() -> bool:
	var target:=player.get("aim_collider") as Node3D
	if not bool(player.get("aim_valid")) or not is_instance_valid(target) or player.global_position.distance_to(player.get("aim_point"))>7.0:return false
	if target.name=="LeafBody":return true
	return str(player.call("_find_piece_name",target)) in ["Wall","Window","Door"]

func fire_source_ready(target: Node3D) -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not target.is_queued_for_deletion() \
		and player.global_position.distance_to(target.global_position)<=3.5 \
		and (target.is_in_group("campfire") or target.is_in_group("wall_torch")) \
		and target.get("burning")==true and float(target.get("fuel"))>0 and not target.call("exposed_to_rain")
