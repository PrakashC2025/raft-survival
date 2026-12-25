extends RefCounted
## What to do now, how, what is missing and where, for every mission step.
## StoryMissions.guide() is the one door to it: the mission card, the map mark,
## the marker in the world and Nova's "What should I do now?" all read that.
## Words in {braces} become the touch button or the key of this device.
const STEPS := {
	"craft":["Craft a %s","Open {craft}, choose the %s and tap CRAFT.","raft"],
	"build":["Build a %s","Open {craft}, choose the %s and tap PLACE. Put it on a green spot.","raft"],
	"purify":["Collect clean water","Aim at the Water Purifier and {use} to add Wood. One Wood cleans two waters. Wait, then {use} again to take each one.","piece:WaterPurifier"],
	"power":["Make wind power","Put the Wind Generator in open air, with no roof over it. Wait until it turns and charges.","piece:WindGenerator"],
	"electric_purify":["Collect water from the Electric Purifier","Hold Wire and join the Electric Purifier to a charged Wind Generator. Wait, then aim at it and {use} to take the water.","piece:ElectricPurifier"],
	"signal":["Send an SOS","Hold Wire and join the Rescue Radio to a Wind Generator with 20 battery charge. Then aim at the radio and {use}.","piece:RescueRadio"],
	"catch_fish":["Catch fish with your rod","Hold the Fishing Rod, look at the water and {use}. When a fish is on the line, {use} again to take it.","raft"],
	"salvage_cache":["Get a drifting box","Boxes float past every few minutes. Swim or sail to one, aim at it and {use}.","cargo"],
	"explore_island":["Explore islands","Open {map}, choose an island and tap SET COURSE. Then walk on its beach.","new_island"],
	"hunt:Fish":["Hunt fish with your spear","Hold the Spear and dive into the sea. Swim close to a fish, aim at it and {hit}.","reef"],
	"build_boat":["Build a rowboat","Craft a Rowboat Kit. Hold it on the raft, and use it to build the boat on the water.","raft"],
	"robot:Skimmer":["Shoot down Skimmers","Wait on the raft with your weapon in hand. When the red eye shines, move to the side. Then hit it.","skimmer"],
	"robot:Stalker":["Destroy the Stalkers","Stay behind rocks while they shoot. Aim at the head, and move when you reload.","island"],
	"story:mira_camp":["Find Mira's camp","Go to the gold mark on the island. Aim at the camp and {use}.","island"],
	"story:boar":["Hunt boars","Boars run at you in a straight line. Step to the side, then hit them.","island"],
	"story:radio_part":["Open Mira's box","Go to the gold mark on the island. Aim at the box and {use}.","island"],
	"story:croc":["Defeat the crocodile","Stay out of the water, because it is faster there. Hit it from a high place or from far away.","island"],
	"story:beacon":["Light the lighthouse","Craft a Torch and light it at a campfire. Carry it to the beacon and {use}. Rain puts it out.","island"],
	"story:raid":["Drive off the shark","Stand on the edge of the raft with your spear. Hit the shark when it comes to bite.","raft"],
	"story:terminal":["Read the machine terminal","Go to the gold mark on the island. Aim at the terminal and {use}.","island"],
	"story:temple_light":["Light the four temple lamps","Cut the roots off the gate with an axe, a sword or plasma. Go in, and {use} at each lamp.","island"],
	"story:robot_war":["Win the robot war","Build guard robots from Robot Scrap. Let them stand in front, and stay close to cover.","raft"],
	"story:uplink":["Decide what happens to AEON","Carry a Power Cell to the terminal, aim at it and {use}. Then choose.","island"],
	"story:last_tide":["Protect Nova","Destroy the machines that come. Use walls and rocks for cover, and heal between the waves.","island"],
	"robot:Warden":["Defeat the Warden","Wear the Exo Suit. Hide behind walls when it fires, and shoot the red core in its chest when it opens.","island"],
}
const TITAN := ["Bring down %s","Break the armour on both knees. Hook a leg with a rope and pull it down. Climb its back, break the locks, then hit the core.","island"]
## Where each thing comes from, said when it is missing.
const SOURCES := {"Wood":"floats past the raft, or cut a tree","Plastic":"floats past the raft","Rope":"floats past the raft as leaves and rope","Barrel":"floats past the raft",
	"Stone":"lies on the islands, or break rock with a Pickaxe","Metal":"is on the islands and in drifting boxes","Screw":"craft it from Metal","Wire":"craft it from Metal and Plastic","Motor":"craft it from Metal, Wire and Screws",
	"Battery":"craft it from Metal and Plastic","Robot Scrap":"comes from machines that you shoot down","Power Cell":"craft it from Robot Scrap and a Battery","Suit Core":"craft it from Power Cells and Robot Scrap","Sand":"is on the sea floor and the beaches","Soil":"is on the islands"}
## A small thank you for each finished step, {event or kind: things}.
const REWARDS := {"craft:Fishing Rod":{"Bandage":1},"craft:Spear":{"Rope":2},"build:Bonfire":{"Torch":1},"build:WaterPurifier":{"Tumbler":1},"purify":{"Bandage":1},
	"build:WindGenerator":{"Wire":2},"power":{"Battery":1},"build:ElectricPurifier":{"Screw":3},"electric_purify":{"Bandage":2},"build:RescueRadio":{"Wire":1},"signal":{"Medkit":1},
	"catch_fish":{"Bandage":1},"salvage_cache":{"Rope":3},"robot:Skimmer":{"Screw":3},"craft:Salvage Pistol":{"Ammo Clip":2},"explore_island":{"Repair Kit":1},"hunt:Fish":{"Bandage":2},
	"build_boat":{"Repair Kit":1},"story:boar":{"Bandage":2},"story:croc":{"Medkit":1},"story:raid":{"Repair Kit":1},"craft:Scrap Rifle":{"Ammo Clip":3},"robot:Stalker":{"Medkit":1},"craft:Exo Suit":{"Power Cell":1},"story:temple_light":{"Medkit":1}}
const NAMES := preload("res://scripts/item_guide.gd")

static func touch() -> bool: return OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
static func words(text: String) -> String:
	var hands := {"use":"tap the action button","craft":"CRAFT","map":"MAP","hit":"tap HUNT"} if touch() else {"use":"press E","craft":"CRAFT with C","map":"MAP with M","hit":"press E"}
	return text.format(hands)

## The first need of this chapter that is not done yet.
static func open_event(progress: Node) -> String:
	var needs: Dictionary = progress.CHAPTERS[progress.level-1][2]
	for event in needs:
		if int(progress.events.get(event,0))<int(needs[event]): return str(event)
	return ""

static func entry(event: String) -> Array:
	if event.begins_with("titan:"): return [TITAN[0]%event.trim_prefix("titan:").capitalize(),TITAN[1],TITAN[2]]
	for kind in ["craft","build"]:
		if event.begins_with(kind+":"):
			var item: String = NAMES.label(event.get_slice(":",1))
			if item==event.get_slice(":",1): item = item.capitalize()
			var title: String = STEPS[kind][0]%item
			if item.left(1) in ["A","E","I","O"]: title = title.replace(" a "," an ")
			return [title,STEPS[kind][1]%item,STEPS[kind][2]]
	return STEPS.get(event,["Follow the story","Go to the gold mark.","island"])

static func shortfall(costs: Dictionary) -> String:
	var out: PackedStringArray = [];var first := ""
	for item in costs:
		var lack := int(costs[item])-int(Inventory.total(item))
		if lack>0 and not Inventory.has(item,int(costs[item])):
			out.append("%d %s"%[lack,item])
			if first.is_empty() and SOURCES.has(item): first = "%s: %s."%[item,SOURCES[item]]
	return "" if out.is_empty() else "You still need %s. %s"%[", ".join(out),first]

## Exactly what stops this step now; empty when nothing does.
static func missing(player: Node, event: String) -> String:
	if event.begins_with("craft:"): return shortfall(Inventory.craft_cost(event.get_slice(":",1)))
	if event.begins_with("build:"): return shortfall(Inventory.recipe_cost(event.get_slice(":",1)))
	var need_piece := {"purify":"WaterPurifier","power":"WindGenerator","electric_purify":"ElectricPurifier","signal":"RescueRadio"}
	if need_piece.has(event) and piece(player,need_piece[event])==null:
		var name := str(need_piece[event]).capitalize()
		return "Your %s is gone. Build a new one from CRAFT."%name
	match event:
		"purify": return "" if Inventory.has("Wood",1) or int(player.get_node("SurvivalProgression").events.get("purify",0))>0 else shortfall({"Wood":1})
		"electric_purify","signal":
			var machine := piece(player,need_piece[event])
			return "" if Inventory.has("Wire",1) or (machine.has_method("has_live_wire") and machine.has_live_wire()) else shortfall({"Wire":1})
		"catch_fish": return "" if Inventory.has("Fishing Rod",1) else "You need a Fishing Rod. Craft it from CRAFT."
		"hunt:Fish": return "" if Inventory.has("Spear",1) or Inventory.has("Harpoon Gun",1) else "You need a Spear. Craft it from CRAFT."
		"build_boat": return "" if Inventory.has("Rowboat Kit",1) else shortfall(Inventory.craft_cost("Rowboat Kit"))
		"explore_island": return can_sail(player)
		"story:beacon":
			if player.get_node("SurvivalProgression").is_held_lit(): return ""
			return "Light your Torch at a burning campfire, and keep it in your hand." if Inventory.has("Torch",1) else "You need a burning Torch. Craft a Torch, then light it at a campfire." if not Inventory.has("Burning Torch",1) else "Take the Burning Torch in your hand."
		"story:uplink": return "" if Inventory.has("Power Cell",1) else shortfall({"Power Cell":1})
		"robot:Skimmer","robot:Stalker","story:boar","story:croc","story:raid","story:last_tide":
			for item in ["Spear","Bow","Axe","Salvage Pistol","Scrap Rifle","Power Sword","Arc Cannon"]:
				if Inventory.has(item,1): return ""
			return "You need a weapon. Craft a Spear or a Bow from CRAFT."
	var director := player.get_node_or_null("RobotDirector")
	if director!=null and (event.begins_with("titan:") or event=="robot:Warden"):
		var lacks: PackedStringArray = director.boss_lacks() if event=="robot:Warden" else director.titan_lacks()
		var out: PackedStringArray = []
		for lack in lacks: out.append(lack.left(1)+lack.substr(1).to_lower().replace("exo suit","Exo Suit"))
		return "" if out.is_empty() else ". ".join(out)+"."
	return ""

static func can_sail(player: Node) -> String:
	var vessel: Node3D = player.call("navigation_vehicle")
	if vessel==null: return ""
	if vessel.get("anchored")==true: return "Your anchor is down. Raise it before you sail."
	return "" if float(vessel.call("get_navigation_speed"))>0.0 else "You need a Sail Kit or a Rowboat Kit to travel. Craft one from CRAFT."

static func piece(player: Node, type: String) -> Node3D:
	var best: Node3D = null;var far := INF
	for node in player.get_tree().get_nodes_in_group("build_surface"):
		if not node is Node3D or str(player.call("_find_piece_name",node))!=type: continue
		var d: float = player.global_position.distance_to(node.global_position)
		if d<far: far = d;best = node
	return best

static func _near(player: Node, nodes: Array, allow: Callable = Callable()) -> Node3D:
	var best: Node3D = null;var far := INF
	for node in nodes:
		if not node is Node3D or not is_instance_valid(node) or (allow.is_valid() and not allow.call(node)): continue
		var d: float = player.global_position.distance_to(node.global_position)
		if d<far: far = d;best = node
	return best

## {node, at, place, near}: near is how close counts as being there.
static func place(player: Node, story: Node, event: String, kind: String) -> Dictionary:
	var tree := player.get_tree()
	var raft := tree.get_first_node_in_group("raft") as Node3D
	var out := {"node":raft,"at":raft.global_position+Vector3.UP*1.6 if raft!=null else null,"place":"Your raft","near":float(raft.get("_deck_radius"))+3.0 if raft!=null else 6.0}
	if kind.begins_with("piece:"):
		var made := piece(player,kind.get_slice(":",1))
		if made!=null: return {"node":made,"at":made.global_position+Vector3.UP*1.4,"place":kind.get_slice(":",1).capitalize(),"near":3.0}
	elif kind=="cargo":
		var cache := _near(player,tree.get_nodes_in_group("drift_cache"))
		if cache!=null: return {"node":cache,"at":cache.global_position+Vector3.UP*1.6,"place":"Drifting box","near":4.0}
	elif kind=="reef":
		var site := _near(player,tree.get_nodes_in_group("dive_site"))
		if site!=null: return {"node":site,"at":site.global_position+Vector3.UP*2.0,"place":str(site.get_meta("map_label",site.name)),"near":12.0}
	elif kind=="new_island":
		var progress := player.get_node("SurvivalProgression")
		var isle := _near(player,tree.get_nodes_in_group("island"),func(one: Node) -> bool: return not progress.events.has("visited:"+str(one.name)))
		if isle!=null: return _isle(isle)
	elif kind=="skimmer" or event.begins_with("titan:") or event.begins_with("robot:") or event=="story:last_tide":
		var foe := _near(player,player.get_node("RobotDirector").robots(),func(one: Node) -> bool: return (str(one.get("species"))=="Skimmer")==(kind=="skimmer") or event=="story:last_tide")
		if foe!=null and player.global_position.distance_to(foe.global_position)<140.0: return {"node":foe,"at":foe.global_position+Vector3.UP*2.2,"place":event.get_slice(":",1).capitalize() if not event.begins_with("story:") else "Machine","near":5.0}
	if kind=="island":
		if event in ["story:boar","story:croc"]:
			var want := "Boar" if event=="story:boar" else "Crocodile"
			var beast := _near(player,tree.get_nodes_in_group("huntable_animal"),func(one: Node) -> bool: return str(one.get("species"))==want and one.is_inside_tree() and float(one.get("health"))>0.0)
			if beast!=null and player.global_position.distance_to(beast.global_position)<90.0: return {"node":beast,"at":beast.global_position+Vector3.UP*1.8,"place":want,"near":4.0}
		if is_instance_valid(story.prop) and event.begins_with("story:"): return {"node":story.prop,"at":story.prop.global_position+Vector3.UP*2.4,"place":str(story.step().get("island","")),"near":3.0}
		var island: Node3D = story.target_island()
		if island!=null: return _isle(island)
	return out

static func _isle(island: Node3D) -> Dictionary:
	return {"node":island,"at":island.global_position+Vector3.UP*9.0,"place":str(island.get_meta("map_label",island.name)),"near":float(island.get_meta("arrival_radius",14.0))}

static func build(player: Node, story: Node) -> Dictionary:
	var progress := player.get_node("SurvivalProgression")
	var chapter: Array = progress.CHAPTERS[progress.level-1]
	var event := open_event(progress)
	var out := {"title":str(chapter[0]),"event":event,"step":str(chapter[1]),"how":"","missing":"","where":null,"place":"","progress":0,"total":0,"node":null,"near":6.0}
	if event.is_empty():
		var hunt := player.get_node_or_null("TreasureHunt")
		var spot: Dictionary = {}
		if hunt!=null and bool(hunt.has_treasure()):
			out.step = str(hunt.objective());out.how = "Sail there, find the stone X and dig with a Shovel."
			out.missing = "" if Inventory.has("Shovel",1) else "You need a Shovel. Craft it from CRAFT."
			if hunt.treasure_island()!=null: spot = _isle(hunt.treasure_island())
		else:
			out.step = "The sea is yours. Explore, build and find other people."
			out.how = words("Open {map} and choose a place. Drifting boxes, bottles and islands bring new jobs.")
			var cache := _near(player,player.get_tree().get_nodes_in_group("drift_cache"))
			if cache!=null: spot = {"node":cache,"at":cache.global_position+Vector3.UP*1.6,"place":"Drifting box","near":4.0}
		if not spot.is_empty(): out.where = spot.at;out.place = spot.place;out.node = spot.node;out.near = spot.near
		return out
	var words_for := entry(event)
	out.step = words_for[0];out.how = words(words_for[1]);out.missing = missing(player,event)
	out.total = int(chapter[2][event]);out.progress = mini(out.total,int(progress.events.get(event,0)))
	var spot := place(player,story,event,words_for[2])
	out.where = spot.at;out.place = spot.place;out.node = spot.node;out.near = spot.near
	# A far island needs a boat first: say so before anything else.
	if spot.node is Node3D and player.global_position.distance_to(spot.node.global_position)>float(spot.near)+60.0 and out.missing.is_empty(): out.missing = can_sail(player)
	# The robot war knows its own steps.
	if event=="story:robot_war":
		var army := player.get_node_or_null("RobotArmy")
		if army!=null and army.has_method("guide"):
			var own: Variant = army.guide()
			if own is Dictionary: out.merge(own,true)
	return out
