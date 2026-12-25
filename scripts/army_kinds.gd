extends RefCounted
## One table for both sides of the robot war, and the baked models they use.
const ARMOURY := preload("res://scripts/armoury.gd")
## His own machines: pale shell, navy, amber and blue light.
const ALLIES := {
	"Sparrow":{"item":"Sparrow Robot","job":"SCOUT · MARKS TARGETS","health":60.0,"speed":15.0,"range":17.0,"damage":5.0,"wait":.42,"power":"MARK","power_wait":8.0,"scale":1.0,"size":.42,"top":.50,"muzzles":[Vector3(0,0,-.20)]},
	"Kite":{"item":"Kite Robot","job":"GUNNER · FAST TWIN GUNS","health":95.0,"speed":14.0,"range":19.0,"damage":8.0,"wait":.24,"power":"STRAFE","power_wait":9.0,"scale":1.0,"size":.70,"top":.55,"muzzles":[Vector3(-.30,-.06,-.52),Vector3(.30,-.06,-.52)]},
	"Shell":{"item":"Shell Robot","job":"SHIELD · BLOCKS SHOTS","health":210.0,"speed":9.5,"range":13.0,"damage":7.0,"wait":.80,"power":"DOME","power_wait":14.0,"scale":1.0,"size":.85,"top":.85,"muzzles":[Vector3(0,-.42,-.40)]},
	"Mender":{"item":"Mender Robot","job":"REPAIR · HEALS YOU AND ROBOTS","health":80.0,"speed":12.0,"range":15.0,"damage":4.0,"wait":.60,"power":"PULSE","power_wait":13.0,"scale":1.0,"size":.50,"top":.65,"muzzles":[Vector3(0,.07,-.26)]},
	"Ram":{"item":"Ram Robot","job":"HEAVY · MISSILES AND SLAM","health":280.0,"speed":8.5,"range":18.0,"damage":15.0,"wait":.85,"power":"SLAM","power_wait":10.0,"scale":1.0,"size":1.0,"top":1.35,"muzzles":[Vector3(-.36,.80,-.20),Vector3(.36,.80,-.20)]},
}
const ORDER := ["Sparrow","Kite","Shell","Mender","Ram"]
## AEON's war fleet: black iron, rust red, red light.
const ENEMIES := {
	"Shrike":{"health":58.0,"damage":5.0,"speed":13.0,"size":Vector3(1.1,.6,1.2),"core":Vector3(0,.09,-.18),"core_reach":.20,"top":.55,"bolt":24.0,"rest":[2.2,4.0],"scale":1.0},
	"Bastion":{"health":300.0,"damage":9.0,"speed":5.0,"size":Vector3(1.2,1.4,1.1),"core":Vector3(0,.02,.55),"core_reach":.32,"top":1.05,"bolt":19.0,"rest":[2.6,3.8],"scale":1.15},
	"Lancer":{"health":130.0,"damage":21.0,"speed":7.0,"size":Vector3(1.0,1.1,1.6),"core":Vector3(0,.02,.70),"core_reach":.28,"top":.90,"bolt":0.0,"rest":[3.2,4.8],"scale":1.0},
	"Hive":{"health":1200.0,"damage":8.0,"speed":4.0,"size":Vector3(3.4,1.3,2.2),"core":Vector3(0,.02,-.95),"core_reach":.42,"top":1.6,"bolt":17.0,"rest":[3.0,4.2],"scale":1.25},
}
const WAVES := [
	{"title":"THE SCOUTING WING","tip":"THEY FLASH BEFORE THEY DIVE · MOVE SIDEWAYS","foes":["Shrike","Shrike","Shrike","Shrike","Shrike","Shrike","Shrike"]},
	{"title":"THE IRON WALL","tip":"HIT BASTIONS WHEN THE SHIELD OPENS, OR FROM BEHIND","foes":["Bastion","Shrike","Shrike","Bastion","Shrike","Shrike","Shrike","Shrike"]},
	{"title":"THE LONG GUNS","tip":"A RED LINE MEANS A LANCER HAS YOU · MOVE BEFORE IT TURNS WHITE","foes":["Lancer","Shrike","Lancer","Bastion","Shrike","Shrike","Shrike","Bastion","Shrike"]},
	{"title":"THE HIVE","tip":"WHEN IT LAUNCHES, ITS RED CORE LIES OPEN","foes":["Hive","Shrike","Shrike","Lancer","Bastion","Shrike","Shrike","Lancer","Bastion"]},
]
const REWARD := {"Robot Scrap":24,"Power Cell":4,"Medkit":2,"Ammo Clip":6}

static func item_kind(item: String) -> String:
	for kind in ALLIES:
		if ALLIES[kind].item==item: return kind
	return ""

static func create(kind: String) -> Node3D:
	var side := "squad" if ALLIES.has(kind) else "legion"
	var root := Node3D.new();root.name = kind+"Model"
	var body := ARMOURY.node(root,side,kind,Vector3.ZERO,"Hull")
	body.material_override = ARMOURY.machine_material(side)
	if kind=="Ram":
		for way in [-1.0,1.0]:
			var arm := ARMOURY.node(root,side,"RamArm",Vector3(way*.56,.40,0),"ArmR" if way>0 else "ArmL")
			arm.material_override = body.material_override
	return root
