extends RefCounted
## AEON's six colossal machines, one for each island of the story. Each was built
## for a job and turned into a weapon; the ids stay as they are, saves use them.
## arrive: how it reaches the island (titan_arrival.gd).
## moves: what it can do from the start, besides the slam and the sweep they all
## know. fury: what it adds when it is angry, and when it is furious.
## rises: it stands up once more before that act. vents: its hatch opens by itself.
## counter: what it does out of its guard when the survivor stands close.
const KINDS := {
	"Reefback":{"arrive":"sea","name":"REEFBACK","place":"Reef Isle","sub":"Salvage crab 07 · it takes ships apart","crest":"Claw","size":.98,"knee":200.0,"seal":2,"core":2,"harm":.75,"pace":.88,
		"cover":Color(.42,.40,.30),"cover_amount":.16,"fire":Color(.05,.75,1.0),"burst":"water","moves":["claw","jet","throw"],"fury":[["mines"],["spin","burst"]],"counter":"claw",
		"loot":{"Robot Scrap":8,"Power Cell":1,"Metal":8}},
	"Drifthorn":{"arrive":"sky","name":"DRIFTHORN","place":"Driftwood Cay","sub":"Assault unit 12 · let it hit a wall","crest":"Horns","size":1.0,"knee":240.0,"seal":2,"core":3,"harm":.85,"pace":1.18,
		"cover":Color(.58,.47,.32),"cover_amount":.28,"fire":Color(1.0,.55,.08),"burst":"sand","moves":["charge","cannons","gore"],"fury":[["leap"],["burst"]],"counter":"gore",
		"loot":{"Robot Scrap":10,"Power Cell":1,"Ammo Clip":3}},
	"Cindermaw":{"arrive":"ground","name":"CINDERMAW","place":"Volcano Isle","sub":"Mining furnace 31 · watch the ground","crest":"Drill","size":1.10,"knee":320.0,"seal":3,"core":3,"harm":1.0,"pace":.92,"vents":true,
		"cover":Color(.13,.12,.12),"cover_amount":.40,"fire":Color(1.0,.30,.04),"burst":"fire","moves":["drill","flame","line"],"fury":[["slag","vent"],["burst"]],"counter":"vent",
		"loot":{"Robot Scrap":12,"Power Cell":2,"Metal":12}},
	"Frostmane":{"arrive":"crate","name":"FROSTMANE","place":"Winter Isle","sub":"Arctic gun platform 44 · the white lion","crest":"Mane","size":1.14,"knee":340.0,"seal":3,"core":3,"harm":1.0,"pace":.95,"rises":"seals",
		"cover":Color(.86,.90,.96),"cover_amount":.45,"fire":Color(.35,.78,1.0),"burst":"ice","moves":["salvo","frost","line","tree"],"fury":[["nova"],["charge"]],"counter":"nova",
		"loot":{"Robot Scrap":14,"Power Cell":2,"Medkit":1}},
	"Rootking":{"arrive":"ground","name":"ROOTKING","place":"Spring Isle","sub":"Forest harvester 58 · it cuts down everything","crest":"Antlers","size":1.10,"knee":360.0,"seal":3,"core":3,"harm":1.0,"pace":.95,
		"cover":Color(.17,.21,.09),"cover_amount":.30,"fire":Color(.55,1.0,.16),"burst":"steel","moves":["saw","tree","grapple"],"fury":[["sawrun"],["burst","charge"]],"counter":"saw",
		"loot":{"Robot Scrap":14,"Power Cell":2,"Medkit":1}},
	"Stonekeeper":{"arrive":"statue","name":"STONEKEEPER","place":"Temple Isle","sub":"Guardian 01 · AEON's own shield","crest":"Crown","size":1.32,"knee":460.0,"seal":3,"core":4,"harm":1.1,"pace":1.0,"rises":"core",
		"cover":Color(.24,.27,.17),"cover_amount":.22,"fire":Color(1.0,.13,.07),"burst":"power","moves":["combo","bash","crescent","tree"],"fury":[["drones","burst"],["orbital"]],"counter":"bash",
		"loot":{"Robot Scrap":18,"Power Cell":3,"Medkit":1}},
}
