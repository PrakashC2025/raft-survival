extends RefCounted
## The stone guardians AEON woke, one for each island of the story.
## arrive: how it reaches the island (titan_arrival.gd).
## moves: what it can do besides the slam and the sweep every titan knows.
const KINDS := {
	"Reefback":{"arrive":"sea","name":"REEFBACK","place":"Reef Isle","sub":"The reef has grown a crown","crest":"Coral","size":.72,"knee":90.0,"seal":2,"core":2,"harm":.75,"pace":.85,
		"stone":Color(.92,.98,.95),"cover":Color(.42,.40,.24),"cover_amount":.42,"fire":Color(.05,.75,1.0),"burst":"water","moves":["burst","throw"],
		"loot":{"Robot Scrap":8,"Power Cell":1,"Metal":8}},
	"Drifthorn":{"arrive":"crate","name":"DRIFTHORN","place":"Driftwood Cay","sub":"It charges. Let it hit a wall","crest":"Horns","size":.82,"knee":120.0,"seal":2,"core":3,"harm":.85,"pace":1.15,
		"stone":Color(1.0,.88,.72),"cover":Color(.62,.50,.33),"cover_amount":.44,"fire":Color(1.0,.55,.08),"burst":"sand","moves":["charge","tree","throw"],
		"loot":{"Robot Scrap":10,"Power Cell":1,"Ammo Clip":3}},
	"Cindermaw":{"arrive":"ground","name":"CINDERMAW","place":"Volcano Isle","sub":"Do not stand where the ground glows","crest":"Spikes","size":.95,"knee":150.0,"seal":3,"core":3,"harm":1.0,"pace":1.0,
		"stone":Color(.52,.47,.45),"cover":Color(.10,.09,.09),"cover_amount":.42,"fire":Color(1.0,.22,.03),"burst":"fire","moves":["line","burst","throw"],
		"loot":{"Robot Scrap":12,"Power Cell":2,"Metal":12}},
	"Frostmane":{"arrive":"sky","name":"FROSTMANE","place":"Winter Isle","sub":"The lion of the white mountain","crest":"Mane","size":1.0,"knee":160.0,"seal":3,"core":3,"harm":1.05,"pace":.95,
		"stone":Color(.95,.97,1.0),"cover":Color(.84,.89,.96),"cover_amount":.62,"fire":Color(1.0,.32,.06),"burst":"ice","moves":["line","tree","throw","charge"],
		"loot":{"Robot Scrap":14,"Power Cell":2,"Medkit":1}},
	"Rootking":{"arrive":"ground","name":"ROOTKING","place":"Spring Isle","sub":"Its roots follow your feet","crest":"Antlers","size":.95,"knee":160.0,"seal":3,"core":3,"harm":1.0,"pace":.9,
		"stone":Color(.84,.86,.76),"cover":Color(.13,.24,.06),"cover_amount":.66,"fire":Color(.45,1.0,.12),"burst":"root","moves":["burst","tree","charge","throw"],
		"loot":{"Robot Scrap":14,"Power Cell":2,"Medkit":1}},
	"Stonekeeper":{"arrive":"statue","name":"STONEKEEPER","place":"Temple Isle","sub":"A guard who was told to forget the lamps","crest":"Crown","size":1.08,"knee":185.0,"seal":3,"core":4,"harm":1.1,"pace":1.0,
		"stone":Color(1.0,.90,.74),"cover":Color(.20,.26,.10),"cover_amount":.50,"fire":Color(1.0,.42,.08),"burst":"stone","moves":["burst","line","tree","charge","throw"],
		"loot":{"Robot Scrap":18,"Power Cell":3,"Medkit":1}},
}
