extends Node
## Building Kaval, a guard robot, out of AEON's broken soldiers. Four parts are
## crafted one at a time and fitted by hand: frame, legs, cannon, mind. Each
## can be seen on the machine as it goes on; the mind wakes it. Every titan
## whose fire is put out makes it stronger.
const GUARD := preload("res://scripts/robot_guard.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const PARTS := ["Guard Frame","Guard Legs","Guard Cannon","Guard Mind"]
const DONE := {"Guard Frame":"FRAME SET DOWN · next: GUARD LEGS","Guard Legs":"IT CAN STAND · next: GUARD CANNON","Guard Cannon":"ARMED · next: GUARD MIND","Guard Mind":"KAVAL IS AWAKE"}
var player: CharacterBody3D
var fitted: Array[String] = []
var waiting := false               # told to stay where it is
var guard: Node3D
var _restored := false

func _ready() -> void:
	name = "RobotWorkshop";player = get_parent() as CharacterBody3D
	call_deferred("_restore")
func _restore() -> void:
	while is_inside_tree() and is_instance_valid(player) and not player.restoration_complete: await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(player): return
	restore_state(Inventory.loaded_meta.get("guard",{}));_restored = true

func complete() -> bool: return fitted.size()==PARTS.size()
func next_part() -> String: return "" if complete() else PARTS[fitted.size()]
## One more than the number of titans brought down.
func rank() -> int:
	var progress := player.get_node_or_null("SurvivalProgression")
	var out := 1
	if progress!=null:
		for kind in preload("res://scripts/titan_kinds.gd").KINDS: out += int(int(progress.events.get("titan:"+kind,0))>0)
	return out

## Why the held part cannot go on now; empty when it can.
func refusal(item: String) -> String:
	if not item in PARTS or not Inventory.has(item,1): return "NO PART"
	if item in fitted: return "ALREADY FITTED"
	if item!=next_part(): return "FIT THE %s FIRST"%next_part().to_upper()
	if player.is_swimming or not player.is_on_floor(): return "STAND ON FIRM GROUND"
	if is_instance_valid(guard) and guard.global_position.distance_to(player.global_position)>6.0 and not fitted.is_empty(): return "GO BACK TO THE FRAME"
	if fitted.is_empty() and not GUARD.footing(player,_ahead()).is_finite(): return "NEEDS FLAT SPACE IN FRONT"
	return ""
func _ahead() -> Vector3: return player.global_position-player.global_basis.z*2.3

func caption(item: String) -> String: return "SET DOWN" if item==PARTS[0] else "FIT PART"

func install(item: String) -> bool:
	var why := refusal(item)
	if not why.is_empty(): player.call("_hud_toast",why,3.0);return false
	if not Inventory.try_exchange({item:1},{}): return false
	fitted.append(item)
	if not is_instance_valid(guard): _place(GUARD.footing(player,_ahead()))
	guard.fit(item,true)
	player.call("play_action","build",1.0,guard.global_position)
	player.call("play_world_sfx",CONTACT.pick("hammer"),-4.0,guard.global_position)
	player.call("_hud_toast",DONE[item],4.0)
	if complete():
		guard.wake()
		var overlay := player.get_node_or_null("CanvasLayer/CombatHUD")
		if overlay!=null:
			for line in [["NOVA","I put no orders in it. Only one question: who needs help?"],["KAVAL","...You do. I am Kaval. I will stand in front."],["YOU","You were built to hunt me."],["KAVAL","My parts were. I was built by you."]]: overlay.say(line[0],line[1])
		player.get_node("SurvivalProgression").call("record","guard_awake")
	player.call("_queue_save")
	return true

func _place(at: Vector3) -> void:
	guard = GUARD.new();guard.player = player;guard.workshop = self
	get_tree().current_scene.add_child(guard)
	guard.global_position = at if at.is_finite() else player.global_position+Vector3.DOWN*.9
	guard.rotation.y = player.rotation.y+PI

func _process(_delta: float) -> void:
	# After loading, the unfinished machine stands ready beside the survivor again.
	if not _restored or fitted.is_empty() or is_instance_valid(guard) or not player.is_on_floor() or player.is_swimming: return
	var at: Vector3 = GUARD.footing(player,_ahead())
	for turn in 8:                               # a small raft: any side will do
		if at.is_finite(): break
		at = GUARD.footing(player,player.global_position+player.global_basis.z.rotated(Vector3.UP,turn*PI*.25)*1.6)
	if not at.is_finite(): return
	_place(at)
	for part in fitted: guard.fit(part,false)
	if complete(): guard.wake()

func save_state() -> Dictionary:
	if not _restored:
		var loaded: Variant = Inventory.loaded_meta.get("guard",{})
		return loaded.duplicate(true) if loaded is Dictionary else {}
	return {"fitted":fitted.duplicate(),"waiting":waiting}
func restore_state(data: Variant) -> void:
	fitted.clear()
	if not data is Dictionary: return
	var saved: Variant = data.get("fitted",[])
	if saved is Array:
		for part in PARTS:                       # only in order, only once
			if part in saved and part==next_part(): fitted.append(part)
	var told: Variant = data.get("waiting",false)
	waiting = told is bool and told
