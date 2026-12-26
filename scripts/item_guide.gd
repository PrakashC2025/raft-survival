extends RefCounted
## Shared player-facing names and practical instructions; inventory IDs stay unchanged.
const FOOD := preload("res://scripts/food_rules.gd")
const HINTS := preload("res://scripts/equipment_hints.gd")
## Temple Isle fruit: the bag never says which ones are poisonous (no health numbers).
const WILD := preload("res://scripts/wild_fruits.gd")
const NAMES := {"Rope Gun":"Rope Launcher", "Torch":"Fire Torch", "Diving Tank":"Air Tank",
	"PlanterPot":"Plant Pot", "PlanterBox":"Plant Bed", "TreePot":"Tree Pot", "RainCollector":"Rain Collector",
	"SandFilter":"Sand Filter", "HalfWall":"Half Wall", "CargoCrate":"Cargo Crate", "WallTorch":"Wall Torch",
	"WaterPurifier":"Water Purifier", "WindGenerator":"Wind Generator", "ElectricLamp":"LED Lamp",
	"ElectricPurifier":"Electric Purifier", "RescueRadio":"Rescue Radio", "SeedDryingTray":"Seed Drying Tray",
	"BoatWorkshop":"Boat Workshop", "StorageBox":"Storage Box", "CookingSetup":"Cooking Setup", "FishingNet":"Fishing Net"}
const PURPOSES := {
	"Harpoon Gun":"Shoots a steel bolt on a line, under water or from the deck. Reaches 22 m. Uses Harpoon bolts.",
	"Harpoon":"Steel bolt for the Harpoon Gun. It comes back on its line.",
	"Net Gun":"Throws a weighted net that wraps fish and hauls them back to you.",
	"Salvage Pistol":"Your first gun, built from scout parts. Accurate, 12 rounds. Uses Ammo Clips.",
	"Scrap Rifle":"Automatic, 30 rounds. Short bursts stay accurate. Uses Ammo Clips.",
	"Arc Cannon":"Heavy energy weapon that also hits machines near the target. Uses Power Cells.",
	"Ammo Clip":"One full magazine for the Salvage Pistol or Scrap Rifle.",
	"Power Cell":"Glowing machine battery. Loads the Arc Cannon and builds the Suit Core.",
	"Robot Scrap":"Armour and circuits from destroyed machines. Builds guns, power cells and the Exo Suit.",
	"Suit Core":"The heart of the Exo Suit.",
	"Guard Frame":"Part 1 of Kaval, your own robot. Hold it on flat ground and press SET DOWN.",
	"Guard Legs":"Part 2 of Kaval. Hold it near the frame and press FIT PART.",
	"Guard Cannon":"Part 3 of Kaval. It shoots machines and the weak points of boss machines.",
	"Guard Mind":"Part 4 of Kaval. A mind that chose your side. It wakes the robot.",
	"Sparrow Robot":"Small scout for your squad. It marks a machine so every hit on it does more. It joins you when finished.",
	"Kite Robot":"Fast gunner for your squad, with twin guns and strafing runs. It joins you when finished.",
	"Shell Robot":"Shield bearer for your squad. It flies in front of you and stops shots. It joins you when finished.",
	"Mender Robot":"Repair robot for your squad. It heals you and the other robots. It joins you when finished.",
	"Ram Robot":"Heavy robot for your squad, with missiles and a ground slam. It joins you when finished.",
	"Power Sword":"Heavy charged blade. Cuts machines, wood and cover, and knocks bolts out of the air.",
	"Exo Suit":"Armour that absorbs hits, flies on jets in the boots and palms, and carries palm blasts, wrist guns, missiles, a chest beam and a shockwave.",
	"Banana":"Ripe yellow banana. Eat directly, cook, or plant in a Tree Pot or island soil.",
	"Green Banana":"Unripe green banana. Cook at a bonfire or Cooking Setup before eating.",
	"Partly Ripe Banana":"Turning yellow. Eat directly or wait for fully yellow fruit on the plant.",
	"Banana Leaf":"Aim at a mature banana leaf and CUT LEAF. At a cooking fire, serve a cooked solid meal on it as a plate.",
	"Banana Stem":"Soft pseudostem from cutting a banana plant. Cook its tender inner core at a fire; it is not timber.",
	"Wood":"Build your raft, make tools, or fuel a cooking fire.",
	"Rope":"Tie tools and structures together. ROPE on the right equips your permanent launcher.",
	"Plastic":"Make water containers, fishing equipment and floating gear.",
	"Metal":"Craft screws, tools, cooking foil and machinery.",
	"Stone":"Make a spear, build a fire, or craft an anchor.",
	"Soil":"Fill a plant pot or bed before planting food.",
	"Sand":"Fill planters or combine with sponge to make a sand filter.",
	"Screw":"Fasten storage boxes, boats and machines. Craft from Metal.",
	"Battery":"Power portable electronics or build a wind generator.",
	"Motor":"A component for your wind generator. Craft it from Metal, Wire and Screw.",
	"Barrel":"Use this wooden barrel to build a rain collector.",
	"Arrow":"Ammunition for a Bow. Hold the Bow action, aim, then release.",
	"Foundation":"Extend your raft from a supported deck edge. Green preview means it can be placed.",
	"Wall":"Build a sheltered room on a supported foundation or floor.",
	"Roof":"Cover your room to keep rain off your cooking fire and seed tray.",
	"Stairs":"Connect a supported deck to the next floor. Keep the landing clear.",
	"Door":"Close an entrance to shelter your camp. Aim at the fitted door to open it.",
	"Window":"Fit a timber wall with an opening to see outside your camp.",
	"HalfWall":"Add a low timber wall around a supported deck.",
	"CargoCrate":"Build a timber crate on your raft as a camp furnishing.",
	"WallTorch":"Mount a fire torch for light near your camp. Keep it sheltered and burning.",
	"Bonfire":"Cook raw food and boil water. Add wood, light it, then open the cooking menu.",
	"CookingSetup":"Prepare meals, boil water and wrap cooked food for your next trip.",
	"WaterPurifier":"Place on your raft to turn ocean water into safe drinking water.",
	"RainCollector":"Collect rain in a barrel, then filter or boil it before drinking.",
	"SandFilter":"Filter collected water using sand and sponge.",
	"ElectricPurifier":"Connect wind power to make safe drinking water.",
	"RescueRadio":"Connect power and transmit an SOS to complete your rescue mission.",
	"BoatWorkshop":"Place on your raft, assemble the boat, then launch it into clear water.",
	"StorageBox":"Keep spare supplies in a box. Aim at the placed box to open it.",
	"FishingNet":"Place at a clear raft edge. Return later to collect fish.",
	"SeedDryingTray":"Dry wet fruit seeds for two minutes. Keep the tray sheltered from rain.",
	"Apple":"Crisp apple picked from a tree in the Temple Isle forest.",
	"Jackfruit":"Huge spiny fruit cut from the trunk of a jackfruit tree. One feeds you for hours.",
	"Guava":"Round green-yellow fruit from the Temple Isle forest. Birds have pecked it. It smells sweet.",
	"Custard Apple":"Knobbly green fruit from the Temple Isle forest. Soft, knobbly and sweet. Ants love it.",
	"Jamun":"Small dark purple fruit from the Temple Isle forest. The ground is purple. Birds feast on it.",
	"Etti Fruit":"Round orange fruit from the Temple Isle forest. Bright and pretty, yet no bird has touched it. Bitter smell.",
	"Arali Pod":"Green pod from the Temple Isle forest. White milky sap. No insects on it.",
	"Oomathai Pod":"Green thorny pod from the Temple Isle forest. Covered in thorns. The leaves smell foul.",
	"PlanterPot":"Place on a deck or roof, fill with soil, then plant a root crop.",
	"PlanterBox":"Place a garden bed, fill with soil, then plant and water crops.",
	"TreePot":"Place a large pot for a fruit tree on your deck or roof."}

static func label(item: String) -> String:
	return str(NAMES.get(item,item))

static func category(item: String) -> String:
	if item in ["PlanterPot","PlanterBox","TreePot","SeedDryingTray"]:return "Garden"
	if FOOD.edible(item) or item in ["Can","Tumbler","Cooking Foil","Bandage","Medkit","Life Vest","Diving Tank"]:return "Survival"
	if Inventory.RECIPES.has(item) or item in ["Sail Kit","Motor Kit","Rowboat Kit","Paddle","Anchor"]:return "Camp & travel"
	if item in ["Axe","Pickaxe","Shovel","Spear","Bow","Arrow","Fishing Rod","Torch","Burning Torch","Solar Torch","Binoculars","Walkie Talkie","Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword","Harpoon Gun","Net Gun","Harpoon","Ammo Clip","Exo Suit","Rope Gun","Repair Kit"]:return "Tools"
	if PlantDB.crop_for_item(item)!="" or item.contains("Seed"):return "Garden"
	return "Materials"

static func purpose(item: String) -> String:
	if item=="Nova":return "Your robot friend, folded up small."
	if item.begins_with("Leaf Plate "):return "Cooked food on a banana leaf plate. Use to eat; the leaf is discarded with the serving."
	if PURPOSES.has(item):return str(PURPOSES[item])
	return HINTS.for_item(item)

static func nutrition(item: String) -> String:
	if WILD.KINDS.has(item):return ""
	var effects:=FOOD.effects(item)
	if effects.is_empty():return ""
	var parts:=PackedStringArray()
	for index in 3:
		var amount:=int(effects[index])
		if amount!=0:parts.append("%s %+d"%[["Food","Water","Health"][index],amount])
	return "  ·  ".join(parts)

## The timed benefit in words, hidden for unknown wild fruit like the numbers are.
static func benefit(item: String) -> String:
	var found:=FOOD.buff(item)
	if found.is_empty() or WILD.KINDS.has(item):return ""
	return "%s %s · %s"%[FOOD.BUFFS[found[0]].name,FOOD.buff_time(found[1]),FOOD.BUFFS[found[0]].effect]

static func quick_action(item: String) -> String:
	if item=="Nova":return "Use to let NOVA out"
	if item in ["Rope","Rope Gun"]:return "Aim at floating salvage · CAST · RETURN recalls"
	if item=="Spear":return "Tap to stab · Hold, aim, release to throw"
	if item in ["Salvage Pistol","Scrap Rifle","Arc Cannon"]:return "Hold FIRE to shoot · AIM to steady · RELOAD (R)"
	if item=="Harpoon Gun":return "SHOOT, then PULL the bolt and its catch back"
	if item=="Net Gun":return "CAST NET at fish · it hauls them in"
	if item.begins_with("Guard "):return "Use on firm ground · Order: Frame, Legs, Cannon, Mind"
	if item=="Exo Suit":return "Tap to wear · Hold JUMP to fly · BLAST (G)"
	if item=="Bow":return "Hold to draw · Aim and release to shoot"
	if item=="Fishing Rod":return "Aim down at water · FISH · Tap TAKE FISH after reeling"
	if item=="Axe":return "Aim at a tree · Use to chop"
	if item=="Pickaxe":return "Aim at rock or metal · Use to mine"
	if item=="Shovel":return "Aim at soil or sand · Use to dig"
	if item in ["Can","Tumbler"]:return "Take water at the sea · Put it on a fire to boil"
	if WILD.KINDS.has(item):return "Not sure it is safe · Look for signs or ask Nova"
	if FOOD.edible(item):
		var effects:=FOOD.effects(item)
		if int(effects[2])<0:return "Cook or boil first · Using this now costs health"
		var bonus:=FOOD.buff_label(item)
		return "Use to drink" if FOOD.is_drink(item) else "Use to eat · "+nutrition(item)+("" if bonus.is_empty() else " · "+bonus)
	if PlantDB.crop_for_item(item)!="":return "Aim at empty soil · Use to plant"
	if item in ["Bandage","Medkit"]:return "Use to heal · Stand still until finished"
	if item=="Diving Tank":return "Use to wear or take off · Refill on dry ground"
	if item=="Life Vest":return "Use to equip before swimming"
	return purpose(item)
