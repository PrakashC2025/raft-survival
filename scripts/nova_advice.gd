extends RefCounted
## What NOVA answers in the Ask panel. Every answer is
## {title, text, tone: good|bad|warn|info, line: spoken words}.
const FOOD := preload("res://scripts/food_rules.gd")
const FRUIT := preload("res://scripts/wild_fruits.gd")
const GUIDE := preload("res://scripts/item_guide.gd")
const LENS := preload("res://scripts/nova_lens.gd")
const SAFE := ["Yes. This is safe to eat.","Yes. You can drink this."]                                 ## voice: NOVA
const POISON := "No! That is poison. Put it down."                                                    ## voice: NOVA
const RAW := "Not like this. Cook it first, then it is safe."                                         ## voice: NOVA
const FOUL := "Do not drink it like this. Clean it first."                                            ## voice: NOVA
const SHOW := "Show it to me. Hold it in your hand, or look at it, and ask again."                    ## voice: NOVA
const NOT_FOOD := "That is not food. Please do not try."                                              ## voice: NOVA
const NEXT := "Here is our next step."                                                                ## voice: NOVA
const LACK := "I counted everything. This is what we still need."                                     ## voice: NOVA
const FINE := "We have all we need. Let us go."                                                       ## voice: NOVA
const KNOW := "I know this one."                                                                      ## voice: NOVA
const NEEDY := {"health":"You are hurt. Heal first, everything else can wait.","thirst":"You need water before anything else.","hunger":"You should eat first."} ## voice: NOVA

static func _answer(title: String, text: String, tone: String = "info", line: String = "") -> Dictionary:
	return {"title":title,"text":text,"tone":tone,"line":line}

## What the survivor looks at, else what they hold.
static func subject(player: Node) -> String:
	if player.get("aim_valid")==true and is_instance_valid(player.get("aim_collider")) and float(player.get("aim_distance"))<9.0:
		var node := player.get("aim_collider") as Node
		var seen := LENS.key_of(LENS.subject(node))
		if not seen.is_empty(): return seen
		for step in 4:
			if node==null: break
			for field in ["item","item_name","food","kind"]:
				var value: Variant = node.get(field)
				if value is String and (FOOD.edible(value) or Inventory.has(value,1)): return value
			node = node.get_parent()
	return str(player.get("active_item"))

static func dishes(item: String) -> PackedStringArray:
	var out := PackedStringArray();var base := FOOD.base_item(item)
	for dish in FOOD.RECIPES:
		if FOOD.RECIPES[dish].ingredients.size()==1 and FOOD.RECIPES[dish].ingredients.has(base): out.append(dish)
	if out.is_empty():
		for dish in FOOD.RECIPES:
			if FOOD.RECIPES[dish].ingredients.has(base) and out.size()<2: out.append(dish)
	return out

static func food(player: Node) -> Dictionary:
	var item := subject(player)
	var tree := {"Mango":"Mango","Apple":"Apple","Jackfruit":"Jackfruit"}
	if tree.has(item): item = tree[item]
	if item.is_empty() or item in ["Rope","Rope Gun"]: return _answer("SHOW ME THE FOOD","Hold it in your hand, or look at a plant or an animal, and ask again.","info",SHOW)
	if FRUIT.KINDS.has(item):
		var kind: Dictionary = FRUIT.KINDS[item]
		if not kind.safe: return _answer("NO · "+item.to_upper()+" IS POISON",str(kind.fact)+" Cooking does not help. If you ate one: rest, drink clean water and use a bandage.","bad",POISON)
	elif item in ["Boar","Crab","Turtle","Crocodile","Bird"]:
		return _answer("NOT RAW","The meat of this animal is good food, but only cooked. Take the meat, put it on a fire and wait until it is done.","warn",RAW)
	if not FOOD.edible(item): return _answer("NOT FOOD",item+" cannot be eaten. "+GUIDE.purpose(item) if not LENS.INFO.has(item) else str(LENS.INFO[item][0])+" is nothing to eat.","warn",NOT_FOOD)
	var effects := FOOD.effects(item);var drink := FOOD.is_drink(item)
	var parts := GUIDE.nutrition(item)
	if int(effects[2])<0:
		if drink: return _answer("NO · NOT CLEAN","Salt and germs. It costs %d health. "%-int(effects[2])+("Boil the tumbler over a fire." if item.ends_with("Tumbler") else "Pour it through a sand filter or a purifier.")+" Then it is safe.","bad",FOUL)
		var how := dishes(item)
		return _answer("NOT RAW","%s costs %d health when it is raw. "%[item,-int(effects[2])]+("Put it on a fire and make %s, then it is safe."%" or ".join(how) if not how.is_empty() else "Cook it first."),"warn",RAW)
	var bonus := GUIDE.benefit(item)
	return _answer("YES · SAFE",("%s is good to %s. %s"%[item,"drink" if drink else "eat",parts])+("" if bonus.is_empty() else "\n"+bonus),"good",SAFE[1 if drink else 0])

## The story part answers through StoryMissions.guide() where it exists:
## {title, step, how, missing, place}. Before that, the chapter's own words.
static func guide(player: Node) -> Dictionary:
	var story := player.get_node_or_null("StoryMissions")
	if story!=null and story.has_method("guide"):
		var told: Variant = story.call("guide")
		if told is Dictionary and not told.is_empty(): return told
	var progress := player.get_node("SurvivalProgression")
	var chapter: Array = progress.CHAPTERS[clampi(int(progress.level)-1,0,progress.CHAPTERS.size()-1)]
	return {"title":str(chapter[0]),"step":str(progress.objective()),"how":str(chapter[1]),"missing":"","where":""}

static func _words(value: Variant) -> String:
	if value is Dictionary:
		var parts := PackedStringArray()
		for key in value: parts.append("%s × %s"%[key,value[key]])
		return ", ".join(parts)
	if value is Array or value is PackedStringArray:
		var parts := PackedStringArray()
		for entry in value: parts.append(_words(entry))
		return ", ".join(parts)
	return "" if value==null else str(value).strip_edges()

static func next_step(player: Node) -> Dictionary:
	var urgent := _urgent()
	var told := guide(player);var rows := PackedStringArray()
	if not urgent.is_empty(): rows.append(urgent[1])
	for key in ["step","how"]:
		var words := _words(told.get(key))
		if not words.is_empty() and not rows.has(words): rows.append(words)
	var place := _words(told.get("place")) if not told.get("where") is String else str(told.where)
	if not place.is_empty(): rows.append("Where: "+place+". The mark in the picture shows the way.")
	if not _words(told.get("missing")).is_empty(): rows.append("Still missing: "+_words(told.missing))
	return _answer(_words(told.get("title")),"\n".join(rows),"warn" if not urgent.is_empty() else "info",str(NEEDY[urgent[0]]) if not urgent.is_empty() else NEXT)

static func _urgent() -> Array:
	if Stats.health<35.0: return ["health","First: heal. Use a bandage or a medkit, then rest."]
	if Stats.thirst<25.0: return ["thirst","First: drink. Boiled, filtered or purified water, or a coconut."]
	if Stats.hunger<25.0: return ["hunger","First: eat. Cooked fish or meat fills you longest."]
	return []

static func missing(player: Node) -> Dictionary:
	var rows := PackedStringArray();var told := guide(player)
	var lacks := _words(told.get("missing"))
	if not lacks.is_empty(): rows.append("For this step: "+lacks)
	var progress := player.get_node("SurvivalProgression")
	var needs: Dictionary = progress.CHAPTERS[clampi(int(progress.level)-1,0,progress.CHAPTERS.size()-1)][2]
	for event in needs:
		var name := str(event)
		if int(progress.events.get(event,0))>=int(needs[event]) or not (name.begins_with("craft:") or name.begins_with("build:")): continue
		var recipe := name.get_slice(":",1);var cost: Dictionary = Inventory.craft_cost(recipe) if name.begins_with("craft:") else Inventory.recipe_cost(recipe)
		var short := PackedStringArray()
		for item in cost:
			if Inventory.total(item)<int(cost[item]): short.append("%d %s"%[int(cost[item])-Inventory.total(item),item])
		rows.append("%s: %s"%[recipe,"you can make it now, open CRAFT" if short.is_empty() else "find "+", ".join(short)])
	for entry in [["Bandage","a bandage for wounds"],["Rope","rope"]]:
		if not Inventory.has(entry[0],1): rows.append("Carry "+entry[1]+".")
	if not ["Spear","Bow","Axe","Salvage Pistol","Scrap Rifle","Power Sword","Arc Cannon"].any(func(item: String) -> bool: return Inventory.has(item,1)): rows.append("Carry a weapon. A spear is quick to make.")
	var urgent := _urgent()
	if not urgent.is_empty(): rows.insert(0,urgent[1])
	if rows.is_empty(): return _answer("NOTHING IS MISSING","You have what the next step needs: "+_words(told.get("step")),"good",FINE)
	return _answer("WHAT WE STILL NEED","\n".join(rows),"warn",LACK)

static func what(player: Node) -> Dictionary:
	var item := subject(player)
	if FRUIT.KINDS.has(item):
		var kind: Dictionary = FRUIT.KINDS[item]
		return _answer(item.to_upper()+(" · SAFE" if kind.safe else " · POISON"),str(kind.fact)+" "+str(kind.clue),"good" if kind.safe else "bad",KNOW if kind.safe else POISON)
	if LENS.INFO.has(item): return _answer(str(LENS.INFO[item][0]).to_upper(),str(LENS.INFO[item][3]),"info",KNOW)
	if item.is_empty(): return _answer("SHOW ME","Look at a thing, or hold it in your hand, and ask again.","info",SHOW)
	return _answer(GUIDE.label(item).to_upper(),GUIDE.purpose(item)+"\n"+GUIDE.quick_action(item),"info",KNOW)
