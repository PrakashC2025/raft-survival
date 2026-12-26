extends RefCounted
## Brief equipment instructions, shown on deliberate selection only.
const FOOD := preload("res://scripts/food_rules.gd")
const TIPS := {
	"Rope":"Aim near floating salvage from your raft, boat or the shore. A ring marks it. Press and release CAST.",
	"Torch":"Aim at a burning bonfire or lit wall torch to light. A burning torch lights unlit fires and wall torches. Aim at a wall or door frame to mount.",
	"Burning Torch":"Use to put out the flame. Aim at a wall to mount.",
	"Solar Torch":"Use to switch the light. Direct sunlight charges its solar panel.",
	"Binoculars":"Use to look farther. Use again to lower.",
	"Walkie Talkie":"Use to send a signal. Switch off to save power; sunlight charges it.",
	"Axe":"Aim at a tree and use to chop.",
	"Pickaxe":"Aim at a rock or metal deposit and use to mine.",
	"Shovel":"Aim at soil or sand to dig. Aim at a mature root crop to harvest.",
	"Paddle":"Use while aboard the raft to paddle.",
	"Anchor":"Use aboard the raft to lower or raise the anchor.",
	"Fishing Rod":"Aim down at open water and use to cast. After reeling, tap the hand to unhook your fish.",
	"Spear":"Tap to stab nearby creatures. Hold, drag to aim and release to throw. Retrieve your spear after it lands.",
	"Harpoon Gun":"SHOOT sends one bolt on a line, up to 22 m. PULL reels it back with the catch.",
	"Net Gun":"CAST NET at fish. The net opens, wraps them and is hauled back to your bag.",
	"Harpoon":"Bolts for the Harpoon Gun. Select the gun to shoot.",
	"Salvage Pistol":"Hold FIRE to shoot. Aim for the red eye for double damage.",
	"Scrap Rifle":"Hold FIRE for automatic fire. Short bursts stay accurate.",
	"Arc Cannon":"One heavy shot. Hits machines close to the target too.",
	"Exo Suit":"Tap to wear. Hold JUMP to fly, let go to hover. WEAPONS picks its powers; POWER fires them.",
	"Power Sword":"Tap SWING for a three-cut combo. Swing in a DODGE for a spinning cut. AIM raises the blade and blocks.",
	"Bow":"Hold to draw, aim, then release to shoot.",
	"Can":"Stand by the sea and use to fill. Boil at a fire or filter.",
	"Ocean Water Tumbler":"Put it on a fire first. Raw sea water costs health.",
	"Tumbler":"At the sea: TAKE WATER or DRINK. Put it on a fire to boil it.",
	"Medkit":"Use while standing still to heal.",
	"Cooking Foil":"At a cooking fire, wrap a cooked meal for storage or a boat trip.",
	"Bandage":"Use to heal an injury.",
	"Diving Tank":"Use to put it on, use again to take it off. Refill with a pump on dry ground.",
	"Life Vest":"Use to equip before swimming.",
	"Water":"Aim at a planted pot to water it, or use to drink.",
	"Sail Kit":"Use aboard the raft to install a sail.",
	"Motor Kit":"Use aboard the raft to install a motor.",
	"Rowboat Kit":"Use aboard the raft to assemble and launch a boat. Board it, steer with the joystick, or set an island course on MAP.",
	"WindGenerator":"Aim at a supported deck to place your wind generator.",
	"Wire":"Aim at a generator and use to start a cable. Aim at a light, pump or radio and use to connect it.",
	"ElectricLamp":"Use to switch the LED. Mount/Place fits it to a wall or deck. Replace its battery when empty.",
	"Repair Kit":"Aim at damaged equipment and choose Repair to see the required parts."
}

static func for_item(item: String) -> String:
	if item.is_empty():return ""
	if item.begins_with("Wrapped "):return "Foil-wrapped cooked food. Store in a box or use to unwrap and eat."
	if TIPS.has(item):return str(TIPS[item])
	if not preload("res://scripts/garden_items.gd").box_crop(item).is_empty():return "Use to open the rare garden box. Its seeds, fruit and parts are saved in your bag."
	if not preload("res://scripts/garden_items.gd").seed_crop(item,true).is_empty():return "Aim at an empty wooden seed tray to dry these seeds for two minutes."
	if item in preload("res://scripts/garden_items.gd").CROPS:return "Use to eat or cut and save seeds. Dry the seeds on a tray; cook the sliced food."
	if PlantDB.crop_for_item(item)!="":
		return "Aim at empty soil or a filled pot to plant. Use to eat." if FOOD.edible(item) else "Aim at empty soil or a filled pot to plant."
	if item in ["Fish","Raw Meat","Raw Crab","Raw Bird"]:return "Eating raw costs health. Cook this at a bonfire or Cooking Setup first."
	if FOOD.edible(item):return "Use to drink." if FOOD.is_drink(item) else "Use to eat. Cook ingredients at a cooking fire."
	return "Open your bag and Craft to see recipes using %s."%item
