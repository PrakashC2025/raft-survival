extends RefCounted
## Builds every procedural prop once while the game loads, so the shared
## meshes and materials already exist when the first piece of salvage, a
## motor float, the air tank or a tool appears. Without this, the first one of
## each took 2 to 30 ms on a desktop (several times that on a phone) and the
## game hitched. Runs on the loading worker: nodes are never added to a tree.
const ITEMS := ["Wood","Barrel","Plastic","Metal","Rope","Soil","Stone","Sponge","Screw","Wire","Motor","Battery","ElectricLamp"]
## These carry written screens. The text server shares its glyph cache with the
## menu that is drawing at that moment, so making them on the worker crashed
## the loading screen now and then: they are made on the main thread.
const WRITTEN := ["Solar Torch","Walkie Talkie","Binoculars"]
const VARIANT_TRIES := 6   # Plastic and Metal pick one of two shapes at random

static func warm_written() -> void:
	var visuals: GDScript = load("res://scripts/resource_visual.gd")
	for item in WRITTEN: (visuals.call("create", item) as Node).free()

static func warm() -> void:
	var visuals: GDScript = load("res://scripts/resource_visual.gd")
	for item in ITEMS:
		for attempt in (VARIANT_TRIES if item in ["Plastic","Metal"] else 1):
			var prop: Node = visuals.call("create", item)
			prop.free()
	var tank: Node = (load("res://scripts/dive_visual.gd") as GDScript).call("tank")
	tank.free()
	var tools: GDScript = load("res://scripts/survival_tool_visual.gd")
	for tool in tools.ITEMS:
		var made: Node = tools.call("create", tool)
		made.free()
	# Machines, guns and suit plates: a fight must never build a mesh mid-air.
	var machines: GDScript = load("res://scripts/robot_visual.gd")
	for kind in ["Skimmer","Stalker","Warden"]:
		var machine: Node = machines.call("create", kind)
		machine.free()
	var weapons: GDScript = load("res://scripts/weapon_visual.gd")
	for item in weapons.ITEMS:
		var weapon: Node = weapons.call("create", item)
		weapon.free()
	var armoury: GDScript = load("res://scripts/armoury.gd")
	for asset in ["suit","gauntlet"]:
		if armoury.call("has",asset): armoury.call("material",asset)
	# The realistic fish mesh and the held food, drink and medkit shapes.
	(load("res://scripts/fish_visual.gd") as GDScript).call("mesh")
	var items: GDScript = load("res://scripts/survival_item_visual.gd")
	for item in ["Can","Clean Water Can","Medkit","Carrot","Cooking Foil","Wrapped Cooked Fish"]:
		var held: Node = items.call("create", item)
		held.free()
