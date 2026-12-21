extends SceneTree
## Owner's choice (2026-12-21): lamps, pumps and radios get power only through
## a cable laid with Wire. A nearby generator never connects by itself.
var checks:=0
var failures:=0
var player: CharacterBody3D
var built: Node3D
func _initialize() -> void:
	create_timer(120).timeout.connect(func():push_error("FAIL: wire only timeout");quit(1))
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if ok:print("PASS: "+label)
	else:failures+=1;push_error("FAIL: "+label)
func frames(count: int=4) -> void:
	for unused in count:await physics_frame
	await process_frame
func piece(kind: String, at: Vector3) -> Node3D:
	var node: Node3D=player.build_pieces[player.BUILD_RECIPE_NAMES.find(kind)].instantiate()
	node.name=kind+"_WireTest_"+str(node.get_instance_id());node.position=at;built.add_child(node);node.set_process(false);return node
func wire(wiring: Node, from: Node3D, to: Node3D) -> void:
	player.aim_valid=true;player.aim_collider=from;player.aim_point=from.global_position;wiring.use()
	player.aim_collider=to;player.aim_point=to.global_position;wiring.use()
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var inv:=root.get_node("Inventory");inv.new_game_reset(true);root.get_node("Stats").enabled=false
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player=get_first_node_in_group("player");built=get_first_node_in_group("raft").get_node("BuiltPieces")
	current_scene.get_node("DebrisSpawner").set_process(false);await frames(8)
	var generator:=piece("WindGenerator",Vector3(8,.5,0))
	var pump:=piece("ElectricPurifier",Vector3(8,.5,2))
	var lamp:=piece("ElectricLamp",Vector3(9,.5,2));await frames()
	generator.charge=100.0;lamp.enabled=true;lamp.automatic_night=false;lamp.led_battery=50.0
	pump.advance(20.0);lamp.advance(10.0)
	check(pump.wired_source.is_empty() and lamp.wired_source.is_empty(),"Equipment 2 m from a generator stays unconnected without Wire")
	check(pump.water==0 and generator.charge==100.0 and lamp.led_battery<50.0,"Unwired equipment takes no power from a nearby generator")
	check(pump._cable==null or not pump._cable.visible,"No cable appears until Wire is laid")
	inv.add("Wire",6);player.active_item="Wire";player.global_position=generator.global_position+Vector3(0,.4,2)
	var wiring: Node=player._power_wiring()
	var wires: int=inv.total("Wire");wire(wiring,generator,pump)
	check(pump.wired_source==generator.machine_id and inv.total("Wire")==wires-1,"Using Wire connects the pump and spends one Wire")
	check(pump._cable!=null and pump._cable.visible,"The laid cable is visible")
	pump.advance(20.0)
	check(pump.water>0 and generator.charge<100.0,"The cabled pump now makes powered water")
	wires=inv.total("Wire");wire(wiring,generator,pump)
	check(inv.total("Wire")==wires,"A second cable to the same pump is refused without spending Wire")
	wire(wiring,generator,lamp);var lit_before: float=lamp.led_battery;lamp.advance(10.0)
	check(lamp.led_battery>lit_before,"A cabled LED charges its cell from the generator")
	lamp.enabled=false;lamp.led_battery=0.0;lamp.advance(5.0)
	check(lamp.led_battery>0.0,"An empty cabled LED recharges even while switched off")
	generator.enabled=false;var stored: float=generator.charge;pump.seconds=0.0;pump.water=0;pump.advance(5.0)
	check(pump.seconds>0.0 and generator.charge<stored,"Stored charge still flows with the rotor braked")
	check(not pump.request_power(-1.0) and not pump.request_power(0.0),"Zero or negative requests cannot add energy")
	pump.position.x+=20.0;stored=generator.charge;pump.advance(5.0)
	check(generator.charge==stored and not pump._cable.visible,"A cable can't stretch past its 12 m length")
	pump.position.x-=20.0;pump.advance(1.0)
	var saved: Dictionary=pump.save_survival_state();pump.wired_source="";pump.restore_survival_state(saved);pump.advance(1.0)
	check(pump.wired_source==generator.machine_id and pump._cable.visible,"The cable survives save and restore")
	generator.queue_free();await frames()
	pump.advance(1.0)
	check(not pump.has_live_wire() and not pump._cable.visible,"Removing the generator leaves the pump without power")
	var spare:=piece("WindGenerator",Vector3(6,.5,2));await frames();spare.charge=50.0
	wires=inv.total("Wire");wire(wiring,spare,pump)
	check(pump.wired_source==spare.machine_id and inv.total("Wire")<wires,"The pump can be rewired to a new generator")
	print("WIRE ONLY POWER: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
