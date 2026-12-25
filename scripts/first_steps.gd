extends Node
## The first minutes of a new life. Something happens, or something is given,
## at least every 45 seconds: the first catch, the first fire, a drifting box,
## dolphins, a machine high in the sky. Each beat plays once and is saved in
## SurvivalProgression.events ("first:..."); a save that is already past the
## first chapter never starts it.
const RADIO := preload("res://scripts/story_radio.gd")
## Things the survivor does: [beat, event, gift]
const DONE := [["salvage","collect_debris",{"Plastic":2}],["rod","craft:Fishing Rod",{}],["spear","craft:Spear",{}],["fire","build:Bonfire",{}],
	["fish","catch_fish",{"Tumbler":1}],["drink","drink_safe",{"Bandage":1}]]
## Things that come by themselves: [beat, seconds of play]
const COMES := [["hello",22.0],["crate",62.0],["dolphins",105.0],["scout",190.0]]
var player: CharacterBody3D
var clock := 0.0
var _tick := 0.0
var _ready_to_go := false

func _process(delta: float) -> void:
	_tick += delta
	if _tick<.5: return
	var step := minf(_tick,1.0);_tick = 0.0
	if not is_instance_valid(player) or not bool(player.restoration_complete): return
	var progress := player.get_node("SurvivalProgression")
	if not _ready_to_go:
		_ready_to_go = true
		clock = float(progress.events.get("first:clock",0))
		if progress.events.has("first:off") or (int(progress.level)>1 and not progress.events.has("first:clock")):
			progress.events["first:off"] = 1;set_process(false);return
		# This pod is called here, so the sea does not send its own just before.
		var life := get_tree().get_first_node_in_group("sea_life")
		if life!=null and not progress.events.has("first:dolphins"): life._pod_wait = maxf(float(life._pod_wait),150.0)
	if Stats.health<=0.0 or player.get_node("CanvasLayer/SurvivalHUD").gameplay_input_blocked() or player.get_node("Cinematics").busy(): return
	clock += step
	progress.events["first:clock"] = int(clock)
	var left := false
	for beat in DONE:
		if progress.events.has("first:"+beat[0]): continue
		left = true
		if int(progress.events.get(beat[1],0))<1: continue
		if not beat[2].is_empty() and not Inventory.try_exchange({},beat[2]): continue
		for item in beat[2]: Inventory.notify_pickup(item,int(beat[2][item]))
		_play(beat[0],progress);return
	if player.get_node("CanvasLayer/CombatHUD").talking(): return
	for beat in COMES:
		if progress.events.has("first:"+beat[0]): continue
		left = true
		if clock<float(beat[1]) or player.is_swimming: break
		if _bring(beat[0]): _play(beat[0],progress)
		elif clock>float(beat[1])+90.0: progress.events["first:"+beat[0]] = 1   # no room for it here
		break
	if not left: progress.events["first:off"] = 1;set_process(false)

## A mission step just ended: its beat is spoken before the next chapter's words.
func ended(event: String) -> void:
	if not is_processing() or not _ready_to_go: return
	var progress := player.get_node("SurvivalProgression")
	for beat in DONE:
		if beat[1]==event and beat[2].is_empty() and not progress.events.has("first:"+beat[0]): _play(beat[0],progress)

func _play(beat: String, progress: Node) -> void:
	progress.events["first:"+beat] = 1
	if beat=="salvage": progress.events["first:hello"] = 1   # already knows
	for line in RADIO.FIRST[beat]: player.get_node("CanvasLayer/CombatHUD").say(line[0],line[1])
	if player.has_node("CanvasLayer/NovaPointer"): player.get_node("CanvasLayer/NovaPointer").follow("story")
	player.call("_queue_save")

func _bring(beat: String) -> bool:
	match beat:
		"crate":
			var salvage := player.get_node("OceanSalvage")
			if is_instance_valid(salvage.cache): return true
			for turn in 12:
				var way := Vector3.FORWARD.rotated(Vector3.UP,player.rotation.y+float(turn)*PI/6.0*(1 if turn%2==0 else -1))
				if salvage.drop_cache(player.global_position+way*30.0): return true
			return false
		"dolphins":
			var life := get_tree().get_first_node_in_group("sea_life")
			if life==null: return false
			var told: bool = life._told.has("pod")
			life._told["pod"] = true          # these words are said here
			if bool(life.call("call_pod")): return true
			if not told: life._told.erase("pod")
			return false
		"scout":
			var watch := player.get_node_or_null("SkyWatch")
			if watch==null or player.get_node("RobotDirector").fighting(): return false
			watch.start_pass()
	return true
