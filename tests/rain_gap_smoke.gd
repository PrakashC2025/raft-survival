extends "suit_powers_smoke.gd"
## Rain is rare: one rain, then one or two whole dry days, on the game's clock.
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	inv = root.get_node("Inventory");inv.new_game_reset(true)
	root.get_node("Stats").enabled = false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for unused in 3000:
		await process_frame
		if player.restoration_complete: break
	var rain: Node = current_scene.find_children("*","Node3D",true,false).filter(func(n: Node) -> bool: return n.has_method("save_weather_state"))[0]
	rain._schedule_timer.stop()
	check(not rain._is_raining and rain._next_rain-rain.game_day()>.9,"A new game starts dry")
	var gaps := {}
	for round_of in 24:
		rain._queue_next_check()
		gaps[roundi(rain._next_rain-rain.game_day())] = true
	check(gaps.keys().size()==2 and gaps.has(1) and gaps.has(2),"The gap is one or two days, by chance %s"%[gaps.keys()])
	var today: float = rain.game_day()
	rain._next_rain = today+.5;rain._on_schedule_timeout()
	check(rain._pending_duration<=0.0 and not rain._is_raining,"No rain inside the dry spell")
	rain._next_rain = today-.01;rain._on_schedule_timeout()
	var due: float = rain._pending_duration
	check(due>0.0,"When the dry spell is over a front comes")
	rain._on_schedule_timeout()
	check(rain._pending_duration==due,"Only one rain at a time")
	rain._pending_duration = 0.0;rain.start_rain(.2)
	for unused in 200:
		await physics_frame
		if not rain._is_raining: break
	check(not rain._is_raining and rain._next_rain-rain.game_day()>.98,"After a rain the next is at least a night and a day away")
	rain._next_rain = rain.game_day()+1.5
	var kept: Dictionary = rain.save_weather_state()
	rain._next_rain = 0.0;rain.restore_weather_state(kept)
	check(absf(rain._next_rain-rain.game_day()-1.5)<.02,"A loaded game keeps its dry spell")
	kept.erase("next_rain_in");rain.restore_weather_state(kept)
	check(rain._next_rain-rain.game_day()>.98,"An older save begins a dry spell")
	print("RAIN GAP SMOKE: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
