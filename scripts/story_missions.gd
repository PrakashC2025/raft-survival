extends Node
## "Survivors' Trail": the story chapters after the first boat. Each chapter
## sends the survivor to a named island with one clear job: find a camp, clear
## boars, recover a part, beat a crocodile, light a beacon or hold off a shark
## raid. Chapter progress lives in SurvivalProgression.events, so it saves with
## the existing chapter level. Props are small procedural meshes (no new models)
## and only the current chapter's prop exists at a time.
const STEPS := {
	"VOICES ON THE RADIO": {"island":"Reef Isle","prop":"camp","event":"story:mira_camp",
		"caption":"READ MIRA'S NOTE",
		"text":"Mira's note: \"Boars wrecked my stores and dragged a crate across to Driftwood Cay. My radio part is in it. Be careful.\"",
		"reward":{"Rope":4,"Bandage":2,"Water":2}},
	"BOAR COUNTRY": {"island":"Driftwood Cay","kill":"Boar","need":2,"event":"story:boar"},
	"THE RADIO PART": {"island":"Driftwood Cay","prop":"crate","event":"story:radio_part",
		"caption":"OPEN MIRA'S CRATE",
		"text":"Inside the crate: the radio part, wrapped in oilcloth. A scrawl on the lid: \"Far Cove lighthouse. The big crocodile sleeps below it.\"",
		"reward":{"Wire":3,"Battery":1,"Metal":4}},
	"JAWS OF FAR COVE": {"island":"Far Cove","kill":"Crocodile","need":1,"event":"story:croc"},
	"THE LIGHTHOUSE": {"island":"Far Cove","prop":"beacon","event":"story:beacon",
		"caption":"LIGHT THE BEACON","needs_fire":true,
		"text":"The beacon roars into flame. Far away, a ship's horn answers. Rescue is coming, but the sharks have noticed the light too.",
		"reward":{"Medkit":1,"Repair Kit":1}},
	"HOLD THE LINE": {"raid":true,"need":1,"event":"story:raid"},
	"EYES IN THE SKY": {"robot":"Skimmer","need":1,"event":"robot:Skimmer","delay":22.0,"wide":2.2},
	"FIRST SHOT": {"robot":"Skimmer","need":3,"event":"robot:Skimmer","delay":12.0,"wide":1.4,"requires":"Salvage Pistol"},
	"THE TRUTH": {"island":"Reef Isle","prop":"terminal","event":"story:terminal",
		"caption":"READ THE TERMINAL",
		"text":"Order one: heal the sea, and stop whatever harms it. Harm found: the land. Seven drills used. Sea floor lifted. Water clean. The order is signed by seven people.",
		"reward":{"Robot Scrap":6,"Power Cell":1,"Ammo Clip":4}},
	"THE REEF WAKES": {"island":"Reef Isle","titan":"Reefback","event":"titan:Reefback","delay":16.0},
	"IRON AND SALT": {"island":"Driftwood Cay","robot":"Stalker","need":2,"event":"robot:Stalker","delay":2.0,"requires":"Scrap Rifle"},
	"HORNS OF THE CAY": {"island":"Driftwood Cay","titan":"Drifthorn","event":"titan:Drifthorn","delay":12.0},
	"THE IRON TIDE": {"event":"story:robot_war"},
	"THE BURNING MOUNTAIN": {"island":"Volcano Isle","titan":"Cindermaw","event":"titan:Cindermaw","delay":6.0},
	"THE WHITE LION": {"island":"Winter Isle","titan":"Frostmane","event":"titan:Frostmane","delay":6.0},
	"THE ROOT KING": {"island":"Spring Isle","titan":"Rootking","event":"titan:Rootking","delay":6.0},
	"THE BURIED TEMPLE": {"island":"Temple Isle","event":"story:temple_light"},
	"THE STONEKEEPER": {"island":"Temple Isle","titan":"Stonekeeper","event":"titan:Stonekeeper","delay":20.0},
	"WARDEN": {"island":"Far Cove","robot":"Warden","need":1,"event":"robot:Warden","delay":2.0,"requires":"Exo Suit","boss":true},
	"TWO MINDS": {"island":"Reef Isle","prop":"terminal","event":"story:uplink","caption":"REACH AEON","carry":"Power Cell","choice":true,
		"text":"The terminal hums. Two voices share one wire: AEON, and Nova."},
	"THE LAST TIDE": {"island":"Reef Isle","wave":6,"need":6,"event":"story:last_tide","prop":"terminal","caption":"NOVA IS WORKING"},
}
const PROP_REACH := 4.0
var player: CharacterBody3D
var prop: StaticBody3D
var _prop_chapter := ""
var _target_island: Node3D
var _tick := 0.0
var _spoken := ""
const GUIDE := preload("res://scripts/mission_guide.gd")
var _guide: Dictionary = {}
var _guide_at := -1000
var _known := false          # steps finished before this session are not paid again
var _pay_wait := 0.0
var _no_army := 0.0

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	var first := preload("res://scripts/first_steps.gd").new();first.name = "FirstSteps";first.player = player;add_child(first)

func progression() -> Node:
	return player.get_node_or_null("SurvivalProgression") if is_instance_valid(player) else null

func chapter_name() -> String:
	var progress := progression()
	if progress == null:return ""
	return str(progress.CHAPTERS[int(progress.level)-1][0])

func step() -> Dictionary:
	return STEPS.get(chapter_name(),{})

func _process(delta: float) -> void:
	_tick += delta
	if _tick < 0.4:return
	_tick = 0.0
	refresh()

## Keeps the map marker, the chapter prop and kill counts in step with the
## current chapter. Safe to call at any time; it does nothing outside the arc.
func refresh() -> void:
	var progress := progression()
	if progress == null or not bool(player.get("restoration_complete")):return
	var current := step()
	var chapter := chapter_name()
	_finish_steps(progress)
	_speak(chapter)
	_mark_island(_island_named(str(current.get("island",""))) if not current.is_empty() else null)
	if current.get("event","")=="story:robot_war":
		# Without the robot squad in the game the war cannot be fought; go on.
		_no_army = 0.0 if player.has_node("RobotArmy") else _no_army+.4
		if _no_army>10.0:progress.record("story:robot_war")
	if current.has("kill"):
		var key := "hunt:"+str(current.kill)
		var base_key := "story_base:"+chapter
		if not progress.events.has(base_key):progress.events[base_key]=int(progress.events.get(key,0))
		var done := int(progress.events.get(key,0))-int(progress.events[base_key])
		progress.events[current.event]=clampi(done,0,int(current.need))
		progress.advance_chapters()
	elif current.has("wave"):
		# Every machine that falls after the uplink opened counts.
		var director := player.get_node_or_null("RobotDirector")
		var base_key := "story_base:"+chapter
		if director != null and bool(director._restored):
			if not progress.events.has(base_key):progress.events[base_key]=int(director.kills)
			progress.events[current.event]=clampi(int(director.kills)-int(progress.events[base_key]),0,int(current.need))
			progress.advance_chapters()
	elif current.has("raid"):
		var defense := player.get_node_or_null("RaftDefense")
		var base_key := "story_base:"+chapter
		if defense != null and not progress.events.has("story_raid_called"):
			# The beacon draws the sharks: the next raid comes within half a minute.
			progress.events["story_raid_called"]=1
			defense.next_attack=minf(float(defense.next_attack),30.0)
		if defense != null:
			if not progress.events.has(base_key):progress.events[base_key]=int(defense.repelled)
			progress.events[current.event]=clampi(int(defense.repelled)-int(progress.events[base_key]),0,int(current.need))
			progress.advance_chapters()
	if current.has("prop") and int(progress.events.get(current.event,0))<1:
		if _prop_chapter != chapter or not is_instance_valid(prop):_spawn_prop(chapter,current)
	elif is_instance_valid(prop) and not (_prop_chapter=="THE LIGHTHOUSE" and chapter=="HOLD THE LINE"):
		# The lit beacon stays burning while the sharks come for the raft.
		_clear_prop()

## What to do now, for the card, the marks and Nova: title, step, how, missing,
## where (Vector3 or null), place, progress, total; also node, near and event.
func guide() -> Dictionary:
	if progression()==null or not is_inside_tree():return {}
	var now := Time.get_ticks_msec()
	if now-_guide_at>=250 or _guide.is_empty() or _guide.get("title","")!=chapter_name():
		_guide_at = now
		_guide = GUIDE.build(player,self)
	return _guide

## The thing on the chart that the mission is about: an island, a reef, a box,
## or null when that is the raft itself.
func place_node() -> Node3D:
	var node: Variant = guide().get("node")
	if not is_instance_valid(node) or node.is_in_group("raft"):return null
	for group in ["island","dive_site","drift_cache"]:
		if node.is_in_group(group):return node
	var island := target_island()
	return island if island!=null and island.global_position.distance_to(node.global_position)<140.0 else null

## Each finished step gives a small thing, a sound and a word at once. Steps of
## the chapter before are looked at too: the last one opens the next chapter.
func _finish_steps(progress: Node) -> void:
	_pay_wait -= .4
	var index := int(progress.level)-1
	var fresh: PackedStringArray = []
	var closed := false
	for chapter in range(maxi(0,index-1) if _known else 0,index+1):
		var needs: Dictionary = progress.CHAPTERS[chapter][2]
		for event in needs:
			var key := "paid:%s:%s"%[progress.CHAPTERS[chapter][0],event]
			if progress.events.has(key) or int(progress.events.get(event,0))<int(needs[event]):continue
			if not _known:progress.events[key]=1;continue
			var gift: Dictionary = GUIDE.REWARDS.get(event,{})
			if not gift.is_empty() and not Inventory.try_exchange({},gift):
				if _pay_wait<=0.0:
					_pay_wait = 20.0
					player.call("_hud_toast","STEP DONE · MAKE ROOM IN YOUR BAG FOR YOUR REWARD",3.0)
				continue
			progress.events[key]=1
			for item in gift:
				Inventory.notify_pickup(item,int(gift[item]))
				fresh.append("+%d %s"%[int(gift[item]),item])
			if fresh.is_empty():fresh.append(GUIDE.entry(event)[0])
			closed = closed or chapter<index
			get_node("FirstSteps").ended(str(event))
			var overlay := player.get_node_or_null("CanvasLayer/CombatHUD")
			if overlay!=null:
				for line in preload("res://scripts/story_radio.gd").CLUES.get(event,[]):overlay.say(line[0],line[1])
	_known = true
	if fresh.is_empty():return
	player.call("play_world_sfx",preload("res://audio/contact/radio_receive.wav"),-9.0)
	player.call("_hud_toast",("MISSION DONE · %s · NEXT · %s"%[", ".join(fresh),chapter_name()]) if closed else "STEP DONE · "+", ".join(fresh),4.0)
	player.call("_queue_save")

## Radio lines are said once per chapter and remembered in the save.
func _speak(chapter: String) -> void:
	if _spoken == chapter:return
	var overlay := player.get_node_or_null("CanvasLayer/CombatHUD")
	if overlay == null:return
	_spoken = chapter
	var progress := progression()
	if progress.events.has("told:"+chapter):return
	progress.events["told:"+chapter] = 1
	var radio := preload("res://scripts/story_radio.gd")
	var lines: Array = radio.START.get(chapter,[])
	if chapter=="THE LAST TIDE" or chapter=="LEGEND OF THE DROWNED SEA":lines=radio.ENDINGS["free" if path()=="free" else "erase"][chapter]
	for entry in lines:overlay.say(entry[0],entry[1])
	if lines.any(func(entry: Array) -> bool:return entry[0]=="NOVA"):_nova_shows.call_deferred()
	var cinema := player.get_node_or_null("Cinematics")
	if cinema != null:cinema.chapter(chapter)

func _nova_shows() -> void:
	var pointer := player.get_node_or_null("CanvasLayer/NovaPointer")
	if pointer != null:pointer.follow("story")

## The decision at the terminal: "free" teaches AEON, "erase" destroys it.
## Saves from before the choice existed read as "erase", the older ending.
func path() -> String:
	return "free" if int(progression().events.get("story:path_free",0))>0 else "erase"

func choose(free: bool) -> void:
	var progress := progression()
	if progress==null or chapter_name()!="TWO MINDS" or int(progress.events.get("story:uplink",0))>0:return
	if not Inventory.try_exchange({"Power Cell":1},{}):return
	if free:progress.events["story:path_free"]=1
	progress.record("story:uplink")
	refresh()
	player.call("_queue_save")

func _island_named(label: String) -> Node3D:
	if label.is_empty():return null
	for island in get_tree().get_nodes_in_group("island"):
		if island is Node3D and str(island.get_meta("map_label",""))==label:return island as Node3D
	return null

func _mark_island(island: Node3D) -> void:
	if island == _target_island:return
	if is_instance_valid(_target_island):_target_island.remove_meta("story_target")
	_target_island = island
	if is_instance_valid(island):island.set_meta("story_target",true)

func target_island() -> Node3D:
	return _target_island if is_instance_valid(_target_island) else null

func objective_hint() -> String:
	var island := target_island()
	if island == null:return ""
	var label := str(island.get_meta("map_label",island.name))
	var distance := player.global_position.distance_to(island.global_position)
	return "%s · %dm" % [label.to_upper(), int(roundf(distance))]

# --------------------------------------------------------------------- props
func _spawn_prop(chapter: String, current: Dictionary) -> void:
	_clear_prop()
	var island := _island_named(str(current.get("island","")))
	if island == null:return
	var hunt := player.get_node_or_null("TreasureHunt")
	if hunt == null:return
	var at: Vector3 = hunt.call("find_spot",island,7+chapter.length())
	if not at.is_finite():return
	prop = StaticBody3D.new()
	prop.name = "StoryProp"
	prop.collision_layer = 2
	prop.collision_mask = 0
	prop.add_to_group("story_prop");prop.add_to_group("story_glint")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.4,1.6 if current.prop=="beacon" else 1.0,1.4)
	shape.shape = box
	shape.position.y = box.size.y*0.5
	prop.add_child(shape)
	_build_visual(prop,str(current.prop))
	get_tree().current_scene.add_child(prop)
	prop.global_position = at
	prop.rotation.y = float(chapter.length())*0.7
	_prop_chapter = chapter

func _clear_prop() -> void:
	if is_instance_valid(prop):
		prop.collision_layer = 0
		prop.queue_free()
	prop = null
	_prop_chapter = ""

static func _material(color: Color, rough: float = 0.9) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = rough
	return material

static func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation = rot
	parent.add_child(node)
	return node

func _build_visual(root: Node3D, kind: String) -> void:
	var wood := _material(Color(.36,.25,.15))
	var cloth := _material(Color(.62,.55,.40))
	match kind:
		"camp":
			# A lean-to of driftwood poles and a sail, a bedroll and a note pinned to a post.
			var pole := CylinderMesh.new();pole.top_radius=.04;pole.bottom_radius=.05;pole.height=1.8
			for x in [-.7,.7]:_part(root,pole,Vector3(x,.75,-.3),wood,Vector3(-.45,0,0))
			var sail := BoxMesh.new();sail.size=Vector3(1.6,.02,1.4)
			_part(root,sail,Vector3(0,.78,.05),cloth,Vector3(-.95,0,0))
			var roll := CylinderMesh.new();roll.top_radius=.14;roll.bottom_radius=.14;roll.height=.9
			_part(root,roll,Vector3(0,.14,.25),_material(Color(.30,.38,.45)),Vector3(0,0,PI/2))
			var post := BoxMesh.new();post.size=Vector3(.08,1.0,.08)
			_part(root,post,Vector3(.9,.5,.6),wood)
			var note := BoxMesh.new();note.size=Vector3(.22,.28,.01)
			_part(root,note,Vector3(.9,.78,.645),_material(Color(.92,.88,.74)))
		"terminal":
			var kit_node := preload("res://scripts/robot_visual.gd").terminal()
			root.add_child(kit_node)
		"crate":
			var body := BoxMesh.new();body.size=Vector3(1.0,.6,.7)
			_part(root,body,Vector3(0,.3,0),wood)
			var band := BoxMesh.new();band.size=Vector3(1.02,.06,.72)
			for y in [.12,.48]:_part(root,band,Vector3(0,y,0),_material(Color(.22,.22,.24),.6))
			var tusk_marks := BoxMesh.new();tusk_marks.size=Vector3(.5,.04,.01)
			_part(root,tusk_marks,Vector3(.1,.32,.356),_material(Color(.16,.11,.07)),Vector3(0,0,.4))
		"beacon":
			# A squat stone tower carrying an iron fire basket.
			var tower := CylinderMesh.new();tower.top_radius=.45;tower.bottom_radius=.6;tower.height=1.3
			_part(root,tower,Vector3(0,.65,0),_material(Color(.55,.53,.50)))
			var basket := CylinderMesh.new();basket.top_radius=.42;basket.bottom_radius=.25;basket.height=.3
			_part(root,basket,Vector3(0,1.45,0),_material(Color(.16,.15,.15),.5))
			var logs := BoxMesh.new();logs.size=Vector3(.5,.12,.12)
			for turn in [0.0,1.1,2.2]:_part(root,logs,Vector3(0,1.6,0),wood,Vector3(0,turn,0))

func light_beacon_visual() -> void:
	if not is_instance_valid(prop):return
	var flame := preload("res://scripts/torch_visual.gd").new()
	prop.add_child(flame)
	flame.position = Vector3(0,1.45,0)
	flame.scale = Vector3.ONE*3.0
	flame.call("set_burning",true)

# ---------------------------------------------------------------- interaction
func aimed_prop() -> StaticBody3D:
	if not is_instance_valid(prop) or prop.collision_layer == 0 or not bool(player.get("aim_valid")):return null
	if player.get("aim_collider") == prop and player.global_position.distance_to(prop.global_position) <= PROP_REACH:return prop
	return null

func caption() -> String:
	if aimed_prop() == null:return ""
	return str(step().get("caption","USE"))

func use_prop() -> bool:
	if aimed_prop() == null:return false
	var current := step()
	var progress := progression()
	if current.is_empty() or progress == null:return false
	if bool(current.get("needs_fire",false)):
		if not player.get_node("SurvivalProgression").is_held_lit():
			player.call("_hud_toast","YOU NEED A BURNING TORCH · CRAFT A TORCH AND LIGHT IT AT A CAMPFIRE",3.5)
			return false
	if chapter_name()=="THE LAST TIDE":return false
	if current.has("carry") and not Inventory.has(str(current.carry),1):
		player.call("_hud_toast","YOU NEED A %s · CRAFT IT FROM ROBOT SCRAP AND A BATTERY"%str(current.carry).to_upper(),3.5)
		return false
	if bool(current.get("choice",false)):
		player.get_node("Cinematics").ask("WHAT SHOULD HAPPEN TO AEON?",[
			["TEACH IT","Nova joins its mind to AEON's and shows it why people are worth keeping."],
			["ERASE IT","Nova burns AEON out of the network. It may not come back itself."]],
			func(index: int): choose(index==0))
		return true
	var reward: Dictionary = current.get("reward",{})
	if not reward.is_empty() and not Inventory.can_store_rewards(reward):
		player.call("_hud_toast","BAG FULL · MAKE ROOM FOR THE REWARD",3.5)
		return false
	player.call("play_action","pick",0.9,prop.global_position)
	if bool(current.get("needs_fire",false)):light_beacon_visual()
	if not reward.is_empty():
		Inventory.try_exchange({},reward)
		for item in reward:Inventory.notify_pickup(item,int(reward[item]))
	progress.record(str(current.event))
	player.call("_hud_toast",str(current.get("text","")),8.0)
	prop.collision_layer = 0;prop.remove_from_group("story_glint")
	refresh()
	player.call("_queue_save")
	return true
