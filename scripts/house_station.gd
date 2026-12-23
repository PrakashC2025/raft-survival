extends "res://scripts/house_piece.gd"
## House parts the survivor uses: the way down to a bunker, and a water tank.

func _ready() -> void:
	super._ready()
	if part == "BunkerHatch": _hatch()
	else: _tank()

func _hatch() -> void:
	show_mesh(self,merged(part,[
		[Vector3(1.7,.50,.18),Vector3(0,-.05,-.76),CONCRETE,CONCRETE_FINISH],
		[Vector3(1.7,.50,.18),Vector3(0,-.05,.76),CONCRETE,CONCRETE_FINISH],
		[Vector3(.18,.50,1.34),Vector3(-.76,-.05,0),CONCRETE,CONCRETE_FINISH],
		[Vector3(.18,.50,1.34),Vector3(.76,-.05,0),CONCRETE,CONCRETE_FINISH],
		[Vector3(1.40,.07,1.40),Vector3(0,.20,0),Color(.20,.235,.225),METAL_FINISH],
		[Vector3(.10,.05,1.30),Vector3(-.36,.255,0),DARK,METAL_FINISH],
		[Vector3(.10,.05,1.30),Vector3(.36,.255,0),DARK,METAL_FINISH],
		[Vector3(.40,.05,.05),Vector3(0,.30,.46),Color(.85,.55,.10),METAL_FINISH],
		[Vector3(.05,.10,.05),Vector3(-.18,.26,.46),DARK,METAL_FINISH],
		[Vector3(.05,.10,.05),Vector3(.18,.26,.46),DARK,METAL_FINISH],
		[Vector3(.14,.12,.12),Vector3(-.5,.24,-.70),DARK,METAL_FINISH],
		[Vector3(.14,.12,.12),Vector3(.5,.24,-.70),DARK,METAL_FINISH]]),Vector3.ZERO,true)
	show_mesh(self,strip(Vector3(.5,.03,.03)),Vector3(0,.17,.86),false)

const TANK_HOLDS := 40
var stored := 0

func _tank() -> void:
	var kit := KIT.new()
	kit.lathe(PackedVector2Array([Vector2(0,-.75),Vector2(.62,-.75),Vector2(.64,-.70),Vector2(.64,-.30),Vector2(.62,-.26),Vector2(.62,-.20),Vector2(.64,-.16),Vector2(.64,.26),Vector2(.62,.30),Vector2(.62,.36),Vector2(.64,.40),Vector2(.60,.58),Vector2(.26,.70),Vector2(.24,.76),Vector2(0,.76)]),Vector3.ZERO,Color(.16,.30,.36),METAL_FINISH,Vector3.ZERO,24)
	kit.box(Vector3(.10,.10,.18),Vector3(0,-.48,.69),DARK,METAL_FINISH)
	kit.box(Vector3(.05,.14,.05),Vector3(0,-.53,.80),Color(.75,.58,.20),METAL_FINISH)
	var mesh := kit.finish("house:tank")
	mesh.surface_set_material(0,surface())
	show_mesh(self,mesh,Vector3.ZERO,true)

func interaction_caption() -> String:
	if part == "BunkerHatch": return "GO DOWN"
	if part == "WaterTank": return "TAKE WATER" if stored > 0 and Inventory.total("Water") < 3 else ("STORE WATER" if stored < TANK_HOLDS else "TAKE WATER")
	return "USE"

func interact_survival(actor: Node) -> void:
	if part == "BunkerHatch":
		actor.get_node("LandBuilder").underground.enter_hatch(self)
	elif part == "WaterTank":
		if interaction_caption() == "STORE WATER":
			var amount := mini(Inventory.total("Water"),mini(10,TANK_HOLDS-stored))
			if amount <= 0:
				actor.call("_hud_toast","COLLECT RAIN OR WELL WATER FIRST")
				return
			Inventory.remove("Water",amount)
			stored += amount
			actor.call("_hud_toast","WATER STORED · %d / %d"%[stored,TANK_HOLDS])
		else:
			var amount := mini(stored,5)
			if not Inventory.try_exchange({},{"Water":amount}):
				actor.call("_hud_toast","BAG FULL")
				return
			stored -= amount
			actor.call("_hud_toast","TOOK %d WATER · %d LEFT"%[amount,stored])
		actor.call("play_action","water",.9,global_position)
		actor.call("_queue_save")

func save_survival_state() -> Dictionary: return {"stored":stored} if part == "WaterTank" else {}

func restore_survival_state(data: Dictionary) -> void:
	stored = clampi(int(data.get("stored",0)),0,TANK_HOLDS)
