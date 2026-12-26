extends RefCounted
## What can be done now with a glass, a can or raw food in the hand. The big button takes the likely next
## step, a second button beside it the other choice:
##   empty, at the water   TAKE WATER (scoop and hold)    DRINK (scoop and drink)
##   full, at a fire       PUT ON FIRE                    DRINK
##   boiled, on the fire   TAKE WATER (back in the hand)
##   boiled in hand, cold fire: DRINK              LIGHT FIRE
##   full, elsewhere       DRINK                          POUR OUT (at the water)
##   raw food, at a fire   COOK (one piece, on the fire)  EAT, if that does no harm
##   done, on the fire     TAKE FOOD (in the hand: EAT)
## A cup or food may be put on a cold fire; it cooks once LIGHT FIRE is used.
const RULES := preload("res://scripts/food_rules.gd")
const EMPTY := ["Tumbler","Can"]
const FULL := {"Ocean Water Tumbler":"Tumbler","Boiled Water Tumbler":"Tumbler","Dirty Water Can":"Can","Clean Water Can":"Can"}
const SAFE := ["Boiled Water Tumbler","Clean Water Can"]
var player: Node3D
var _frame := -1
var _held := ""
var _near := Vector3.INF

func _init(of: Node3D) -> void: player = of
func _services() -> Node: return player.get_node("SurvivalServices")
func _holds() -> String:
	var item := str(player.active_item)
	return item if (item in EMPTY or FULL.has(item)) and Inventory.has(item,1) else ""

## Food in the hand, other than a drink.
func _food() -> String:
	var item := str(player.active_item)
	return item if not FULL.has(item) and RULES.edible(item) and not RULES.is_drink(item) and Inventory.has(item,1) else ""
static func take_caption(job: Dictionary) -> String: return "TAKE WATER" if FULL.has(str(job.item)) else "TAKE FOOD"
static func wait_caption(job: Dictionary) -> String: return ("BOILING · %d s" if job.kind=="boil" else "COOKING · %d s")%ceili(float(job.remaining))

## The water in reach, looked for once a frame however often it is asked.
func water() -> bool:
	var now := Engine.get_physics_frames()
	if now!=_frame or _held!=str(player.active_item):
		_frame = now;_held = str(player.active_item);_near = _services().ocean_point()
	return _near.is_finite()

static func job_on(fire: Node) -> Dictionary:
	var job := fire.get_node_or_null("StationJob") if is_instance_valid(fire) else null
	return job.job if job!=null else {}
static func ready_on(fire: Node) -> bool: return str(job_on(fire).get("kind",""))=="ready"

## At a fire: take what has boiled, or put on what he holds.
func at_fire() -> String:
	var fire: Node3D = player.fire_ahead(false)
	if fire==null: return ""
	var on := job_on(fire)
	if ready_on(fire): return take_caption(on)
	if not RULES.cooks_to(_food()).is_empty():
		if on.is_empty(): return "COOK"
		return "" if player._fire_is_out(fire) else wait_caption(on)     # never the raw fish instead
	# Just taken off the fire it is for drinking; lighting is then the other choice.
	if _holds() in SAFE and player._fire_is_out(fire) and job_on(fire).is_empty(): return "DRINK"
	return "PUT ON FIRE" if _services().BOILS.has(_holds()) and job_on(fire).is_empty() else ""

func use_fire() -> bool:
	var what := at_fire()
	if what.is_empty(): return false
	var fire: Node3D = player.fire_ahead(false)
	if what=="DRINK": _services().use_item(_holds())
	elif what.begins_with("TAKE"): _services().take_boiled(fire)
	elif not job_on(fire).is_empty(): player._hud_toast("STILL ON THE FIRE · WAIT A MOMENT")
	else: _services().put_on_fire(fire)
	return true

## The other choice, or nothing.
func second(main: String) -> String:
	var held := _holds()
	var food := _food() if held.is_empty() else ""
	if held.is_empty() and food.is_empty() or _services().busy() or player.get_node("SurvivalAction").kind in ["eat","drink"]: return ""
	if player.build_mode or player._editing!=null: return ""
	if not food.is_empty(): return "EAT" if main!="EAT" and int(RULES.effects(food)[2])>=0 else ""
	if held in EMPTY: return "DRINK" if main=="TAKE WATER" and at_fire().is_empty() and water() else ""
	if main!="DRINK": return "DRINK"
	if at_fire()=="DRINK": return "LIGHT FIRE"
	return "POUR OUT" if water() else ""

func use_second() -> void:
	var held := _holds()
	match second(player.interaction_caption()):
		"DRINK":
			if held in EMPTY: _services().scoop(held,true)
			else: _services().use_item(held)
		"EAT": _services().use_item(_food())
		"LIGHT FIRE": player.fire_ahead(true).interact_survival(player)
		"POUR OUT":
			if Inventory.try_exchange({held:1},{FULL[held]:1}):
				_services().equip_owned(FULL[held]);player.play_action("water",.9,_near);player.get_node("SurvivalAction").get("_label").text = "POURING OUT";player._queue_save()
