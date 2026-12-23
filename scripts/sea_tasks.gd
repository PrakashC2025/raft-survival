extends Node
## Small ocean jobs that run beside the story, one at a time: fish, cook,
## salvage, dive, stay hydrated, shoot scouts. Each takes a few minutes, pays a
## useful reward, and only appears when the survivor can already do it. Counts
## come from SurvivalProgression.events, measured from when the job started.
const TASKS := [
	{"id":"drift","event":"collect_debris","need":8,"text":"Collect drifting salvage","reward":{"Screw":3,"Rope":3}},
	{"id":"fish","event":"catch_fish","need":2,"text":"Catch fish with your rod","reward":{"Clean Water Can":1},"after":"craft:Fishing Rod"},
	{"id":"cooked","event":"eat_cooked","need":1,"text":"Eat a cooked meal","reward":{"Bandage":1},"after":"build:Campfire"},
	{"id":"water","event":"drink_safe","need":2,"text":"Drink clean water","reward":{"Tumbler":1,"Plastic":4},"after":"purify"},
	{"id":"dive","event":"dive_seconds","need":40,"text":"Explore underwater","reward":{"Sponge":2,"Metal":4},"level":3},
	{"id":"spear","event":"hunt:Fish","need":2,"text":"Spear fish underwater","reward":{"Medkit":1},"level":4},
	{"id":"cargo","event":"salvage_cache","need":1,"text":"Recover drifting cargo","reward":{"Battery":1,"Wire":2},"level":5},
	{"id":"scouts","event":"robot:Skimmer","need":2,"text":"Shoot down Skimmers","reward":{"Ammo Clip":3,"Power Cell":1},"after":"craft:Salvage Pistol"},
	{"id":"raid","event":"raft_patched","need":1,"text":"Repair a shark bite on the raft","reward":{"Wood":12,"Rope":4},"level":6},
	# Jobs the sky hands out. They come first while their moment lasts.
	{"id":"eclipse","event":"robot:Skimmer","need":2,"text":"ECLIPSE: machines are weak, shoot them","reward":{"Power Cell":2,"Ammo Clip":2},"after":"craft:Salvage Pistol","when":"eclipse"},
	{"id":"fullmoon","event":"catch_fish","need":3,"text":"FULL MOON: fish are rising, catch some","reward":{"Medkit":1,"Clean Water Can":1},"after":"craft:Fishing Rod","when":"full"},
	{"id":"newmoon","event":"collect_debris","need":8,"text":"DARK NIGHT: gather salvage unseen","reward":{"Battery":1,"Metal":6},"level":4,"when":"new"},
]
const MOON := preload("res://scripts/moon_calendar.gd")
var player: CharacterBody3D
var current := -1
var base := 0
var finished := 0
var rest := 25.0
var _restored := false
var _tick := 0.0
var _care: Dictionary = {}
var _dive := 0.0
var _sky_done := ""

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	call_deferred("_restore")

func _restore() -> void:
	while is_inside_tree() and is_instance_valid(player) and not player.restoration_complete: await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(player): return
	restore_state(Inventory.loaded_meta.get("sea_tasks",{}))
	_restored = true

func _progress() -> Node: return player.get_node("SurvivalProgression")
func task() -> Dictionary: return TASKS[current] if current>=0 else {}
func done() -> int:
	return clampi(int(_progress().events.get(task().event,0))-base,0,int(task().need)) if current>=0 else 0

func line() -> String:
	if current<0: return ""
	return "%s  %d/%d"%[task().text,done(),int(task().need)]
func reward_line() -> String:
	var parts: PackedStringArray = []
	for item in task().get("reward",{}): parts.append("+%d %s"%[int(task().reward[item]),item])
	return "  ".join(parts)

func available(index: int) -> bool:
	var entry: Dictionary = TASKS[index]
	if entry.has("when") and not sky_moment(str(entry.when)): return false
	var progress := _progress()
	if int(progress.level)<int(entry.get("level",1)): return false
	if entry.has("after") and int(progress.events.get(entry.after,0))<1: return false
	if entry.id=="scouts" and not bool(progress.call("reached","THE DROWNED ISLANDS")): return false
	if entry.id=="raid":
		var defense := player.get_node("RaftDefense")
		for deck in defense.deck_foundations():
			if int(deck.get_meta("shark_damage",0))>0: return true
		return false
	return true

func _process(delta: float) -> void:
	if not _restored: return
	_tick += delta
	if _tick<.5: return
	var step := minf(_tick,1.0)
	_tick = 0.0
	if Stats.health<=0.0 or player.get_node("CanvasLayer/SurvivalHUD").gameplay_input_blocked(): return
	var progress := _progress()
	var ocean := get_tree().get_first_node_in_group("ocean")
	if player.is_swimming and ocean!=null and player.cam_pivot.global_position.y<float(ocean.call("get_height",player.global_position)):
		_dive += step
		if _dive>=1.0:
			progress.record("dive_seconds",floori(_dive))
			_dive = fmod(_dive,1.0)
	_look_after(step)
	if current<0:
		rest -= step
		if rest<=0.0: _next()
	elif done()>=int(task().need): _pay()
	elif task().has("when") and not sky_moment(str(task().when)): current = -1;rest = 20.0
	if current<0 or not task().has("when"):
		for index in TASKS.size():
			if TASKS[index].has("when") and _sky_done!=str(TASKS[index].when)+str(_day()) and available(index): _begin_sky(index);break

func _clock() -> Node:
	var sky := get_tree().current_scene.get_node_or_null("Sky3D") if get_tree().current_scene!=null else null
	return sky.get_node_or_null("TimeOfDay") if sky!=null else null
func _day() -> int: return MOON.date_of(_clock()) if _clock()!=null else 0
func sky_moment(when: String) -> bool:
	if _clock()==null: return false
	var hour := float(_clock().get("current_time"))
	var night := hour>19.5 or hour<4.5
	match when:
		"eclipse": return absf(MOON.crossing(_day(),hour))<1.6
		"full": return night and MOON.lit(MOON.phase(_day(),hour))>.90
		"new": return night and MOON.lit(MOON.phase(_day(),hour))<.10
	return false

func _begin_sky(index: int) -> void:
	var when := str(TASKS[index].when)
	_sky_done = when+str(_day());current = index
	base = int(_progress().events.get(TASKS[index].event,0))
	var overlay := player.get_node("CanvasLayer/CombatHUD")
	var radio := preload("res://scripts/story_radio.gd")
	for entry in (radio.SKY_NOVA if _progress().reached("THE DROWNED ISLANDS") else radio.SKY_ALONE)[when]: overlay.say(entry[0],entry[1])
	if when=="eclipse": player.get_node("RobotDirector").raid(2,2.0)
	player.call("_queue_save")

func _next() -> void:
	# Go round the list from the last job, so the same one never repeats at once.
	for offset in TASKS.size():
		var index := (finished+offset)%TASKS.size()
		if available(index) and not TASKS[index].has("when"):
			current = index
			base = int(_progress().events.get(TASKS[index].event,0))
			player.call("_queue_save")
			return
	rest = 20.0

func _pay() -> void:
	var reward: Dictionary = task().reward
	if not Inventory.try_exchange({},reward):
		if rest<=0.0:
			rest = 20.0
			player.call("_hud_toast","TASK DONE · MAKE ROOM IN YOUR BAG FOR THE REWARD",3.0)
		else: rest -= .5
		return
	for item in reward: Inventory.notify_pickup(item,int(reward[item]))
	player.call("_hud_toast","SEA TASK DONE · "+reward_line().to_upper(),3.5)
	if not task().has("when"): finished = current+1
	current = -1
	rest = randf_range(35.0,60.0)
	player.call("_queue_save")

## Nova speaks up when the survivor needs something, rarely enough to stay kind.
func _look_after(step: float) -> void:
	for key in _care.keys(): _care[key] = maxf(0.0,float(_care[key])-step)
	if not bool(_progress().call("reached","THE DROWNED ISLANDS")): return
	var overlay := player.get_node("CanvasLayer/CombatHUD")
	if overlay.talking() or player.get_node("RobotDirector").fighting(): return
	var sky := get_tree().current_scene.get_node_or_null("Sky3D")
	var hour := float(sky.get("current_time")) if sky!=null else 12.0
	var needs := {"health":Stats.health<30.0,"thirst":Stats.thirst<25.0,"hunger":Stats.hunger<25.0,"night":hour>21.0 and hour<22.0}
	for key in needs:
		if needs[key] and float(_care.get(key,0.0))<=0.0:
			_care[key] = 1500.0 if key=="night" else 240.0
			for entry in preload("res://scripts/story_radio.gd").CARE[key]: overlay.say(entry[0],entry[1])
			return

func save_state() -> Dictionary:
	if not _restored:
		var loaded: Variant = Inventory.loaded_meta.get("sea_tasks",{})
		return loaded.duplicate(true) if loaded is Dictionary else {}
	return {"task":str(task().get("id","")),"base":base,"finished":finished,"rest":rest}
func restore_state(data: Variant) -> void:
	if not data is Dictionary: return
	current = -1
	for index in TASKS.size():
		if TASKS[index].id==str(data.get("task","")): current = index
	base = maxi(0,_whole(data.get("base")))
	finished = clampi(_whole(data.get("finished")),0,TASKS.size())
	rest = clampf(float(_whole(data.get("rest"))),5.0,60.0)
static func _whole(value: Variant) -> int:
	return int(value) if (value is int or value is float) and is_finite(float(value)) else 0
