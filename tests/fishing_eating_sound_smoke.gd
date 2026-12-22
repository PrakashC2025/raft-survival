extends SceneTree
## Owner (2026-12-22): fuller fishing and eating animation, and new swimming,
## underwater and ocean sounds that replace the old ones and follow the
## movements.
var checks:=0
var failures:=0
func _initialize() -> void:
	call_deferred("run")
func frames(n: int=1) -> void:
	for i in n:await process_frame
func check(ok: bool, label: String) -> void:
	checks+=1
	if ok:print("PASS: "+label)
	else:failures+=1;push_error("FAIL: "+label)
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	create_timer(300).timeout.connect(func():push_error("FAIL: fishing eating sound timeout");quit(1))
	# Old sounds are gone; new ones are in place.
	for old in ["res://audio/ocean_ambience.mp3","res://audio/contact/swim_stroke.wav","res://audio/contact/water_entry.wav","res://audio/contact/underwater_loop.wav"]:
		check(not FileAccess.file_exists(old),"Old sound removed: "+old.get_file())
	var bank: Dictionary=(load("res://scripts/contact_audio.gd") as GDScript).ACTION
	for key in ["swim","swim_under","entry","tread","line_whiz","lure_plop","nibble","fish_splash","reel_crank","chew","swallow"]:
		var ok:bool=bank.has(key) and not (bank[key] as Array).is_empty()
		for stream in bank.get(key,[]):ok=ok and (stream as AudioStream).resource_path.begins_with("res://audio/water/")
		check(ok,"New %s sound comes from the new water set"%key)
	var inv:=root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled=false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	var player=get_first_node_in_group("player")
	for i in 3000:
		await frames()
		if player.restoration_complete:break
	var ambience:=current_scene.get_node("OceanAmbience")
	check((ambience.stream as AudioStream).resource_path.ends_with("water/ocean_waves.ogg") and (ambience.stream as AudioStreamOggVorbis).loop,"The ocean plays the new looping waves")
	var bed:AudioStreamPlayer=ambience.get("_underwater")
	check(bed.stream is AudioStreamOggVorbis and (bed.stream as AudioStreamOggVorbis).loop and bed.bus==&"Master","The new underwater bed loops")
	# Swim strokes follow the hands: a stroke sounds when a hand reaches forward.
	player.set_physics_process(false)
	var sea=get_first_node_in_group("underwater_world")
	for i in 3000:
		if sea.prepared and sea.get("_hands")!=null:break
		await frames()
	var hands:Node3D=sea.get("_hands")
	player.cam_mode=0;player.is_swimming=true;player.velocity=Vector3(2.5,0,0)
	hands.visible=true
	for hand in hands.get_children():(hand as Node3D).visible=true
	var played:=0;var at_peak:=false
	for step in 120:
		var phase:=float(step)*.12
		(hands.get_child(0) as Node3D).position.z=-.45-.26*maxf(0,sin(phase))
		(hands.get_child(1) as Node3D).position.z=-.45-.26*maxf(0,sin(phase+PI))
		var stroke:int=player.call("_stroke_reached")
		if stroke>=0:
			played+=1
			var hand_phase:=fposmod(phase+(PI if stroke==1 else 0.0),TAU)
			at_peak=at_peak or absf(hand_phase-PI*.5)<.25
	check(played>=4 and at_peak,"Each stroke sounds as a hand reaches forward into the water (%d strokes)"%played)
	# Fishing: whoosh and line, then four reel turns with the fish thrashing.
	var action:=player.get_node("SurvivalAction");action.set_process(false)
	player.active_item="Fishing Rod";player.is_swimming=false
	action.call("play","cast",.8,player.global_position+Vector3(0,0,-6),"")
	check(action._cue_sounds==["swing","line_whiz"],"Casting whips the rod then the line hisses out")
	action.elapsed=.8*.18;var back: Dictionary=action.call("sample_pose")
	action.elapsed=.8*.36;var whip: Dictionary=action.call("sample_pose")
	check(back.right.y>whip.right.y+.2 and back.right.z>whip.right.z+.4,"The cast raises the rod back over the shoulder, then whips it forward")
	action.call("stop")
	action.call("play","reel",1.6,player.global_position+Vector3(0,0,-6),"")
	var cranks:=0
	for sound in action._cue_sounds:if sound=="reel_crank":cranks+=1
	check(cranks==4 and action._cue_sounds.has("fish_splash"),"Reeling clicks once per handle turn and the fish splashes")
	action.call("stop")
	var equipment:Dictionary=(load("res://scripts/survival_equipment.gd") as GDScript).get_script_constant_map()
	check(float(equipment.FISH_REEL_DURATION)>=1.5 and (equipment.NIBBLES as Array).size()==2,"The fish nibbles twice before a longer reel")
	# Eating: bite, chews, bite, chews, swallow, timed to the head movement.
	var eat_sounds: Array=(load("res://scripts/survival_action.gd") as GDScript).get_script_constant_map().EAT_SOUNDS
	check(eat_sounds.count("bite")==2 and eat_sounds.count("chew")==6 and eat_sounds[-1]=="swallow","Eating has two bites, six chews and a swallow")
	print("FISHING EATING SOUND SMOKE: %d checks, %d failures"%[checks,failures])
	current_scene.queue_free();await frames(20)
	quit(1 if failures>0 else 0)
