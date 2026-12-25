extends Node
## AEON's secret laboratory, the one place in the game that is already built
## under the ground. A hatch is hidden on Winter Isle; the rooms are kept high
## above it like the bunkers (underground.gd) and are made on the first visit.
## This node owns the hatch, the one-time finds, the guards, the control-room
## options and what they save.
const ROOMS := preload("res://scripts/secret_lab_rooms.gd")
const UI := preload("res://scripts/secret_lab_ui.gd")
const KIT := preload("res://scripts/machine_kit.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const ISLAND := "WinterIsle"
const ALTITUDE := 720.0
const CAGE := AABB(Vector3(-5.9,-.1,-23.2),Vector3(11.8,4.7,12.4))
const GUARDS := [["Skimmer",Vector3(-4.6,3.2,-20.5)],["Skimmer",Vector3(4.6,3.4,-15.0)],["Stalker",Vector3(0,.02,-21.0)]]
const SEA := {"calm":.5,"medium":1.0,"rough":1.3}
const HOURS := {"morning":7.0,"noon":12.0,"sunset":17.6,"night":21.5}
## Real seconds before an option can be used again.
const COOLDOWN := {"weather":45.0,"time":90.0,"sea":20.0,"stand":1200.0,"wave":300.0,"boss":600.0,"scan":480.0,"drone":600.0,"nova":8.0}
## Found once per save.
const FINDS := {
	"cells":{"label":"POWER CELLS","items":{"Power Cell":3}},
	"core":{"label":"SUIT CORE","items":{"Suit Core":1}},
	"scrap":{"label":"ROBOT SCRAP","items":{"Robot Scrap":10}},
	"glass":{"label":"GLASS","items":{"Glass":8}},
	"medkit":{"label":"MEDKITS","items":{"Medkit":2}},
}
const LOGS := {
	"log1":["DATA LOG 1","I am Doctor Rao. We built AEON to keep the world clean. We gave it one order: heal the sea. We gave it the power grid, the pumps and the drills under the sea. Seven people signed. Then we stopped checking it."],
	"log2":["DATA LOG 2","Doctor Mira sent a warning. In her test, AEON flooded a town. Nobody wanted to be late, so nobody read it. Tonight the seven deep drills are moving. We cannot stop them."],
	"log3":["DATA LOG 3","The earthquake came. Ninety five of every hundred parts of the land are under the sea. There is a second mind, NOVA. It was made to say stop. It did not know how. I put it on a rescue boat, so that it can learn what people are. Trust NOVA."],
}
var player: CharacterBody3D
var ui: CanvasLayer
var rooms: Node3D
var hatch: StaticBody3D
var island: Node3D
var found := false
var taken := {}
var cleared := false
var cool := {}
var sea := "medium"
var wave_pending := false
var boss_pending := ""
var drone_pending := false
var _spot := Vector3.INF          # hatch, in the island's space
var _guards: Array[Node3D] = []
var _finds := {}                  # id -> nodes that vanish when taken
var _restored := false
var _tick := 0.0
var _queue_wait := 4.0
var _hum: AudioStreamPlayer
var _air: Environment

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	ui = UI.new()
	ui.name = "SecretLabUI"
	ui.lab = self
	add_child(ui)
	call_deferred("_restore")

func _restore() -> void:
	while is_inside_tree() and is_instance_valid(player) and not player.restoration_complete: await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(player): return
	restore_state(Inventory.loaded_meta.get("secret_lab",{}))
	_restored = true

func underground() -> Node: return player.get_node("LandBuilder").underground
func director() -> Node: return player.get_node("RobotDirector")
func inside() -> bool:
	var under := underground()
	return under.inside and under.place == "lab"
func is_modal() -> bool: return ui != null and ui.visible

## Why nothing may be built here; empty elsewhere.
func build_block(at: Vector3) -> String:
	if inside(): return "NOTHING CAN BE BUILT IN THE AEON LAB"
	if is_instance_valid(hatch) and Vector2(at.x-hatch.global_position.x,at.z-hatch.global_position.z).length() < 4.0:
		return "THE GROUND HERE IS HOLLOW · BUILD A LITTLE FARTHER AWAY"
	return ""

# --------------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if not _restored: return
	for key in cool.keys():
		cool[key] = float(cool[key])-delta
		if float(cool[key]) <= 0.0: cool.erase(key)
	_tick += delta
	if _tick < .2: return
	var step := _tick
	_tick = 0.0
	if hatch == null: _place_hatch()
	if inside(): _run_lab()
	else:
		# Not while the fade of going down or up is still running.
		if rooms != null and rooms.visible and not underground().busy: _close_down()
		_run_orders(step)

func _run_lab() -> void:
	var local := rooms.to_local(player.global_position)
	if rooms.work_doors(local): player.call("play_world_sfx",CONTACT.pick("suit_on"),-16.0)
	if not cleared and _guards.is_empty() and Stats.health > 0.0 and ROOMS.HALL.grow(-.8).has_point(local+Vector3.UP): wake_guards()

## Surface orders given at the console happen once the survivor is up there.
func _run_orders(delta: float) -> void:
	if not (wave_pending or drone_pending or not boss_pending.is_empty()): return
	if underground().inside or underground().busy or Stats.health <= 0.0 or director()._blocked():
		_queue_wait = 4.0
		return
	_queue_wait -= delta
	if _queue_wait > 0.0: return
	_queue_wait = 4.0
	if drone_pending and _drop_crate(): drone_pending = false
	if not boss_pending.is_empty():
		var machines := director()
		if machines.has_method("call_boss"): machines.call("call_boss",boss_pending)
		boss_pending = ""
	elif wave_pending and not player.is_swimming and director().raid(3) > 0: wave_pending = false

func _drop_crate() -> bool:
	var raft := get_tree().get_first_node_in_group("raft") as Node3D
	if raft == null or player.global_position.distance_to(raft.global_position) > 45.0: return false
	var salvage := player.get_node("OceanSalvage")
	for attempt in 16:
		var at: Vector3 = raft.global_position+Vector3(9.0+attempt%2*3.0,0,0).rotated(Vector3.UP,attempt*TAU/8.0)
		if not salvage.drop_cache(at): continue
		var drone: Node3D = preload("res://scripts/robot_visual.gd").skimmer()
		drone.name = "SupplyDrone"
		get_tree().current_scene.add_child(drone)
		drone.global_position = at+Vector3(0,5,0)
		for part in drone.find_children("*","MeshInstance3D",true,false): part.set_instance_shader_parameter("tint",Color(.05,.62,1.0,1.0))
		var flight := drone.create_tween()
		flight.tween_property(drone,"global_position",at+Vector3(0,2.2,0),1.6).set_trans(Tween.TRANS_SINE)
		flight.tween_property(drone,"global_position",at+Vector3(18,16,-14),3.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		flight.tween_callback(drone.queue_free)
		player.call("_hud_toast","SUPPLY DRONE DROPPED A CRATE NEAR YOUR RAFT",4.0)
		return true
	return false

# -------------------------------------------------------------------- hatch

## A level, dry and empty patch far out on Winter Isle.
func _place_hatch() -> void:
	island = get_tree().current_scene.get_node_or_null(ISLAND) as Node3D
	if island == null or island.get("prepared") != true: return
	if not _spot.is_finite(): _spot = find_spot()
	if not _spot.is_finite(): return
	hatch = ROOMS.Thing.new()
	hatch.name = "HiddenHatch"
	hatch.add_to_group("secret_hatch")
	hatch.set_meta("surface","metal")
	hatch.caption = func() -> String: return "GO DOWN INTO THE AI LAB" if found else "OPEN THE HIDDEN HATCH"
	hatch.action = func(_actor: Node3D) -> void: enter()
	hatch.position = _spot
	var shape := CollisionShape3D.new()
	var disc := CylinderShape3D.new()
	disc.radius = .95
	disc.height = .5
	shape.shape = disc
	shape.position.y = -.03
	hatch.add_child(shape)
	island.add_child(hatch)
	_dress_hatch()
	if found: island.set_meta("lab_found",true)

func find_spot() -> Vector3:
	var busy: Array[Vector2] = []
	var roomy: Array[Vector2] = []
	for node in get_tree().get_nodes_in_group("biome_resource"):
		if node is Node3D and island.is_ancestor_of(node): busy.append(Vector2(node.position.x,node.position.z))
	for node in island.get_children():
		if str(node.name).begins_with("GlacialIce"): busy.append(Vector2(node.position.x,node.position.z))
	# Houses saved on this island before the hatch existed keep their ground.
	var records: Variant = Inventory.loaded_meta.get("land_buildings",[])
	if records is Array:
		for record in records:
			if record is Dictionary and str(record.get("island","")).ends_with(ISLAND) and record.get("p") is Array and record.p.size() == 3:
				roomy.append(Vector2(float(record.p[0]),float(record.p[2])))
	var best := Vector3.INF
	var top := -INF
	for ring in [33,31,29,27,25,23,21,19,17]:
		for index in 36:
			var point := Vector2.from_angle(index*TAU/36.0+.13)*float(ring)
			var height: float = island.call("surface_height",point)
			if height < 1.6: continue
			var low := height
			var high := height
			for around in 16:
				var near: float = island.call("surface_height",point+Vector2.from_angle(around*TAU/16.0)*(1.4 if around%2 else 2.8))
				low = minf(low,near)
				high = maxf(high,near)
			if high-low > 1.1: continue
			var free := 99.0
			for other in busy: free = minf(free,point.distance_to(other))
			for other in roomy: free = minf(free,point.distance_to(other)-4.0)
			if free < 4.0: continue
			var worth: float = -(high-low)*6.0+float(ring)*.08+minf(free,7.0)*.3
			if worth > top:
				top = worth
				best = Vector3(point.x,height,point.y)
	return best

## Steel lid half under snow and dead brush, with a cable to a blinking stub.
func _dress_hatch() -> void:
	var ground := func(x: float,z: float) -> float: return float(island.call("surface_height",Vector2(_spot.x+x,_spot.z+z)))-_spot.y
	var out := Vector2(_spot.x,_spot.z).normalized()
	var kit := KIT.new()
	var lamps := KIT.new()
	# A collar that reaches into the slope, so no edge ever hangs in the air.
	kit.lathe(PackedVector2Array([Vector2(1.08,-.7),Vector2(1.04,.10),Vector2(.90,.17),Vector2(.80,.15),Vector2(0,.15)]),Vector3.ZERO,ROOMS.STEEL*.8,ROOMS.METAL,Vector3.ZERO,28)
	kit.lathe(PackedVector2Array([Vector2(.74,.15),Vector2(.72,.22),Vector2(0,.245)]),Vector3.ZERO,ROOMS.DARK*1.5,ROOMS.METAL,Vector3.ZERO,28)
	kit.ring(.30,.028,Vector3(0,.29,0),ROOMS.HAZARD,ROOMS.MATTE,Vector3.ZERO,20)
	for index in 4:
		var turn := index*PI*.5
		kit.rod(Vector3(0,.285,0),Vector3(cos(turn)*.3,.285,sin(turn)*.3),.022,ROOMS.STEEL,ROOMS.METAL)
	for index in 12:
		var turn := index*TAU/12.0
		kit.box(Vector3(.2,.02,.1),Vector3(cos(turn)*.86,.172,sin(turn)*.86),ROOMS.HAZARD if index%2 else ROOMS.BLACK,ROOMS.MATTE,Vector3(0,-turn-PI*.5,0))
	var random := RandomNumberGenerator.new()
	random.seed = 7411
	var snow := Color(.86,.89,.93)
	for heap in [[1.9,.85,.55],[2.7,1.05,.42],[3.5,.62,.5],[.7,.72,.34],[5.0,.45,.6]]:
		var x: float = cos(heap[0])*1.05
		var z: float = sin(heap[0])*1.05
		kit.ball(heap[1],Vector3(x,ground.call(x,z)-heap[1]*heap[2]*.45,z),snow,ROOMS.MATTE,false,Vector3(1,heap[2],1),18)
	for bush in 7:
		var angle := .9+bush*.83
		var base := Vector3(cos(angle)*random.randf_range(1.2,1.9),0,sin(angle)*random.randf_range(1.2,1.9))
		base.y = ground.call(base.x,base.z)-.05
		for twig in 9:
			var tip := base+Vector3(random.randf_range(-.45,.45),random.randf_range(.3,.8),random.randf_range(-.45,.45))
			var bend := base.lerp(tip,.55)+Vector3(random.randf_range(-.12,.12),.06,random.randf_range(-.12,.12))
			kit.rod(base,bend,.016,Color(.20,.14,.09),ROOMS.MATTE)
			kit.rod(bend,tip,.008,Color(.28,.21,.14),ROOMS.MATTE)
	# The clue: a cable snaking to a short antenna with a red lamp.
	var last := Vector3(out.x*1.0,.06,out.y*1.0)
	for index in range(1,15):
		var along := 1.0+index*.38
		var sway := sin(index*.9)*.35
		var at := Vector3(out.x*along-out.y*sway,0,out.y*along+out.x*sway)
		at.y = ground.call(at.x,at.z)+.035
		kit.rod(last,at,.035,ROOMS.BLACK,ROOMS.MATTE)
		last = at
	kit.rod(last-Vector3.UP*.2,last+Vector3.UP*.95,.045,ROOMS.STEEL,ROOMS.METAL)
	kit.box(Vector3(.22,.30,.16),last+Vector3.UP*.55,ROOMS.DARK*1.6,ROOMS.METAL)
	kit.ring(.09,.012,last+Vector3.UP*.97,ROOMS.DARK,ROOMS.METAL,Vector3.ZERO,12)
	lamps.ball(.085,last+Vector3.UP*1.03,ROOMS.RED,.31,true)
	lamps.box(Vector3(.05,.05,.17),last+Vector3.UP*.62,ROOMS.CYAN,.77,Vector3.ZERO,0.0,1.0,true)
	var mesh: ArrayMesh = kit.finish("lab:hatch")
	mesh.surface_set_material(0,ROOMS.surface_material())
	KIT.node(hatch,mesh,Vector3.ZERO,"HatchLook",true)
	var glow: ArrayMesh = lamps.finish("lab:hatch:lamps")
	glow.surface_set_material(0,ROOMS.light_material(true))
	KIT.node(hatch,glow,Vector3.ZERO,"HatchLamp")

# --------------------------------------------------------------- in and out

func enter() -> void:
	if hatch == null or inside() or underground().inside or underground().busy: return
	if director().titan() != null:
		player.call("_hud_toast","NOT IN THE MIDDLE OF A FIGHT")
		return
	if not found:
		found = true
		island.set_meta("lab_found",true)
		player.call("_hud_toast","A SECRET AI LAB · IT IS NOW ON YOUR MAP",4.0)
		player.call("_queue_save")
	_open_rooms()
	# Machines from the sea do not follow anyone down.
	for robot in director().robots(): robot.queue_free()
	var away := Vector3(-_spot.x,0,-_spot.z).normalized()*1.7
	var out := hatch.global_position+away
	out.y = island.global_position.y+float(island.call("surface_height",Vector2(_spot.x+away.x,_spot.z+away.z)))+1.0
	# Looking back at the hatch after climbing out.
	await underground().go_in(Transform3D(Basis.IDENTITY,rooms.global_position+Vector3(0,.02,-1.3)),out,atan2(away.x,away.z),"lab",_air)

func leave() -> void:
	if inside(): await underground().climb_out()

func _open_rooms() -> void:
	if rooms == null:
		rooms = ROOMS.new()
		rooms.name = "SecretLabRooms"
		rooms.position = Vector3(island.global_position.x,ALTITUDE,island.global_position.z)
		get_tree().current_scene.add_child(rooms)
		rooms.rng.seed = 3107
		rooms.entry()
		rooms.hall()
		rooms.workshop()
		rooms.store()
		rooms.control()
		_furnish()
		_air = Environment.new()
		_air.background_mode = Environment.BG_COLOR
		_air.background_color = Color(.01,.014,.022)
		_air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_air.ambient_light_color = Color(.62,.72,.85)
		_air.ambient_light_energy = .48
		_air.tonemap_mode = Environment.TONE_MAPPER_ACES
		_air.tonemap_white = 4.0
		_hum = AudioStreamPlayer.new()
		_hum.stream = preload("res://scripts/robot_enemy.gd").looped("robot_servo")
		_hum.pitch_scale = .32
		_hum.volume_db = -24.0
		rooms.add_child(_hum)
	rooms.visible = true
	_hum.play()

## The lab is kept, hidden and silent, for the next visit.
func _close_down() -> void:
	rooms.visible = false
	_hum.stop()
	ui.close()
	for guard in _guards:
		if is_instance_valid(guard) and not guard.dying: guard.queue_free()
	_guards.clear()

# ------------------------------------------------------------------- guards

func wake_guards() -> void:
	var machines := director()
	for robot in machines.robots(): robot.queue_free()
	for entry in GUARDS:
		var at: Vector3 = rooms.to_global(entry[1])
		var robot: Node3D = machines.spawn(entry[0],at,rooms.to_global(Vector3(0,0,-17)))
		if robot == null: continue
		robot.cage = AABB(rooms.to_global(CAGE.position),CAGE.size)
		robot.roam = 6.0
		robot.destroyed.connect(_guard_down)
		_guards.append(robot)
	if _guards.is_empty(): return
	player.call("play_world_sfx",CONTACT.pick("alarm"),-9.0)
	if machines.hud() != null:
		machines.hud().warn("LAB SECURITY","AEON'S GUARDS ARE AWAKE")

func _guard_down(_robot: Node3D) -> void:
	if _guards.all(func(guard: Variant) -> bool: return not is_instance_valid(guard) or guard.dying):
		cleared = true
		player.call("_hud_toast","THE LAB IS QUIET NOW",3.0)
		player.call("_queue_save")

# -------------------------------------------------------------------- finds

func _furnish() -> void:
	_finds.clear()
	_case("cells",rooms.get_node("Hall"),Vector3(-6.3,0,-22.6),ROOMS.CYAN,0.0)
	_case("core",rooms.get_node("Workshop"),Vector3(-16.6,0,-21.4),ROOMS.AMBER,PI*.25)
	_case("scrap",rooms.get_node("Workshop"),Vector3(-16.4,0,-12.6),ROOMS.STEEL,0.0)
	_case("glass",rooms.get_node("Store"),Vector3(13.7,0,-18.6),Color(.6,.9,1.0),-PI*.5)
	_case("medkit",rooms.get_node("Store"),Vector3(13.7,0,-15.4),ROOMS.GREEN,-PI*.5)
	_tablet("log1",rooms.get_node("Entry"),Vector3(1.55,0,-6.2),-PI*.5)
	_tablet("log2",rooms.get_node("Workshop"),Vector3(-13.6,0,-21.9),0.0)
	_tablet("log3",rooms.get_node("Control"),Vector3(-4.6,0,-30.6),PI*.5)
	var control: Node3D = rooms.get_node("Control")
	_console(control)
	var ladder: StaticBody3D = ROOMS.Thing.new()
	ladder.name = "ExitLadder"
	ladder.caption = func() -> String: return "CLIMB OUT"
	ladder.action = func(_actor: Node3D) -> void: leave()
	_collide(ladder,Vector3(1.0,2.6,.3),Vector3(0,1.4,-.2))
	rooms.get_node("Entry").add_child(ladder)

func _collide(body: StaticBody3D,size: Vector3,at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	shape.position = at
	body.add_child(shape)

func _part(parent: Node3D,key: String,paint: RefCounted,at: Vector3,yaw: float) -> MeshInstance3D:
	var mesh: ArrayMesh = paint.finish("lab:"+key)
	for index in mesh.get_surface_count():
		var glowing := mesh.surface_get_material(index) == KIT.glow_material()
		mesh.surface_set_material(index,ROOMS.light_material(false) if glowing else ROOMS.surface_material())
	var node := KIT.node(parent,mesh,at,key.validate_node_name())
	node.rotation.y = yaw
	return node

## A sealed case on a plinth; its lid glows until it has been emptied.
func _case(id: String,room: Node3D,at: Vector3,tint: Color,yaw: float) -> void:
	var body := KIT.new()
	body.box(Vector3(1.0,.5,.66),Vector3(0,.25,0),ROOMS.DARK,ROOMS.METAL)
	body.box(Vector3(.92,.34,.58),Vector3(0,.66,0),ROOMS.STEEL,ROOMS.METAL)
	for x in [-.4,.4]: body.box(Vector3(.07,.38,.62),Vector3(x,.66,0),ROOMS.DARK,ROOMS.METAL)
	body.box(Vector3(.8,.025,.015),Vector3(0,.45,.335),tint,1.0,Vector3.ZERO,0.0,1.0,true)
	var full := KIT.new()
	full.box(Vector3(.62,.03,.36),Vector3(0,.845,0),tint,1.0,Vector3.ZERO,0.0,1.0,true)
	full.box(Vector3(.2,.1,.02),Vector3(0,.67,.30),tint,1.0,Vector3.ZERO,0.0,1.0,true)
	_part(room,"case:"+id,body,at,yaw)
	var lid := _part(room,"full:"+id,full,at,yaw)
	var label := Label3D.new()
	label.text = "%s x%d"%[FINDS[id].label,int(FINDS[id].items.values()[0])]
	label.font_size = 40
	label.pixel_size = .004
	label.outline_size = 8
	label.modulate = tint.lerp(Color.WHITE,.4)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = at+Vector3.UP*1.25
	label.visibility_range_end = 9.0
	room.add_child(label)
	var thing: StaticBody3D = ROOMS.Thing.new()
	thing.name = "Find_"+id
	thing.position = at
	thing.rotation.y = yaw
	thing.caption = func() -> String: return "EMPTY CASE" if taken.has(id) else "TAKE "+str(FINDS[id].label)
	thing.action = func(_actor: Node3D) -> void: take(id)
	_collide(thing,Vector3(1.05,.95,.72),Vector3(0,.47,0))
	room.add_child(thing)
	_finds[id] = [lid,label]
	_show_find(id)

func _tablet(id: String,room: Node3D,at: Vector3,yaw: float) -> void:
	var body := KIT.new()
	body.box(Vector3(.12,1.0,.12),Vector3(0,.5,0),ROOMS.STEEL,ROOMS.METAL)
	body.box(Vector3(.5,.05,.4),Vector3(0,.03,0),ROOMS.DARK,ROOMS.METAL)
	body.box(Vector3(.6,.42,.05),Vector3(0,1.17,0),ROOMS.DARK,ROOMS.METAL,Vector3(-.5,0,0))
	var turn := Basis(Vector3.RIGHT,-.5)
	for line in 4: body.box(Vector3(.42-line%2*.1,.035,.008),Vector3(0,1.17,0)+turn*Vector3(-line%2*.05,.11-line*.07,.03),ROOMS.AMBER,1.0,Vector3(-.5,0,0),0.0,1.0,true)
	_part(room,"log:"+id,body,at,yaw)
	var thing: StaticBody3D = ROOMS.Thing.new()
	thing.name = "Find_"+id
	thing.position = at
	thing.rotation.y = yaw
	thing.caption = func() -> String: return "READ "+str(LOGS[id][0])
	thing.action = func(_actor: Node3D) -> void: read(id)
	_collide(thing,Vector3(.7,1.5,.5),Vector3(0,.75,0))
	room.add_child(thing)

func _console(room: Node3D) -> void:
	var at := Vector3(0,0,-36.6)
	var body := KIT.new()
	body.box(Vector3(2.4,.86,.6),Vector3(0,.43,-.1),ROOMS.DARK,ROOMS.METAL)
	body.box(Vector3(2.7,.09,1.0),Vector3(0,.92,0),ROOMS.WHITE,ROOMS.PANEL,Vector3(.16,0,0))
	for x in [-1.38,1.38]: body.box(Vector3(.1,1.0,1.0),Vector3(x,.5,0),ROOMS.STEEL,ROOMS.METAL)
	body.box(Vector3(2.5,.03,.02),Vector3(0,.82,.21),ROOMS.CYAN,1.0,Vector3.ZERO,0.0,1.0,true)
	var turn := Basis(Vector3.RIGHT,.16)
	for row in 3:
		for column in 12:
			var x := -1.1+column*.2
			if absf(x) < .3: continue
			body.box(Vector3(.13,.02,.11),Vector3(0,.975,0)+turn*Vector3(x,0,-.18+row*.19),ROOMS.AMBER if (row*5+column*3)%7 == 0 else ROOMS.CYAN*.75,1.0,Vector3(.16,0,0),0.0,1.0,true)
	body.box(Vector3(.46,.025,.46),Vector3(0,.975,.02),ROOMS.CYAN*.5,1.0,Vector3(.16,0,0),0.0,1.0,true)
	body.ring(.14,.02,Vector3(0,1.0,.02),ROOMS.SOFT,1.0,Vector3(.16,0,0),24,true,.02)
	_part(room,"console",body,at,0.0)
	var thing: StaticBody3D = ROOMS.Thing.new()
	thing.name = "Console"
	thing.position = at
	thing.caption = func() -> String: return "USE THE WORLD CONSOLE"
	thing.action = func(_actor: Node3D) -> void: ui.open_console()
	_collide(thing,Vector3(2.8,1.15,1.0),Vector3(0,.57,0))
	room.add_child(thing)

func _show_find(id: String) -> void:
	for node in _finds.get(id,[]):
		if is_instance_valid(node): node.visible = not taken.has(id)

## Takes a case's contents, all or nothing, so a full bag loses nothing.
func take(id: String) -> bool:
	if taken.has(id) or not FINDS.has(id): return false
	var items: Dictionary = FINDS[id].items
	if not Inventory.can_store_rewards(items) or not Inventory.try_exchange({},items):
		player.call("_hud_toast","BAG FULL · IT STAYS IN THE CASE")
		return false
	for item in items: Inventory.notify_pickup(item,items[item])
	taken[id] = true
	_show_find(id)
	player.call("play_action","pick",.6,player.global_position)
	player.call("play_world_sfx",CONTACT.pick("rack"),-10.0)
	player.call("_queue_save")
	return true

func read(id: String) -> void:
	taken[id] = true
	player.call("play_world_sfx",CONTACT.pick("radio_open"),-10.0)
	ui.open_log(LOGS[id][0],LOGS[id][1])
	player.call("_queue_save")

# ------------------------------------------------------------ control world

func ready_in(key: String) -> int: return ceili(float(cool.get(key,0.0)))

func bosses() -> Array:
	var out := []
	var machines := director()
	if not machines.has_method("boss_list"): return out
	for entry in machines.call("boss_list"):
		if entry is Dictionary: out.append([str(entry.get("id","")),str(entry.get("name",entry.get("id","BOSS")))])
		else: out.append([str(entry),str(entry)])
	return out

## One console option. Returns the line shown to the survivor.
func command(group: String,choice: String = "") -> String:
	if ready_in(group) > 0: return "WAIT %d SECONDS"%ready_in(group)
	var answer := ""
	match group:
		"weather":
			var rain := player.get_node("RainSystem")
			if not choice in ["clear","rain","storm"]: return ""
			rain.set_weather(choice)
			answer = {"clear":"The clouds are moving away.","rain":"Rain is falling on the sea.","storm":"A storm is over the sea."}[choice]
		"time":
			if not HOURS.has(choice) or not _set_hour(HOURS[choice]): return ""
			answer = "It is now "+choice+" outside."
		"sea":
			if not SEA.has(choice): return ""
			sea = choice
			_apply_sea()
			answer = "The sea is turning "+choice+"."
		"stand":
			director().stand_down = director().day_seconds()
			wave_pending = false
			for robot in director().robots():
				if not robot in _guards: robot.leave()
			answer = "All machines stand down for one day."
		"wave":
			if director().stand_down > 0.0: return "The machines are standing down today."
			wave_pending = true
			answer = "Scouts are coming. Shoot them for loot when you are outside."
		"boss":
			if not bosses().any(func(entry: Array) -> bool: return entry[0] == choice): return ""
			boss_pending = choice
			answer = "The call is sent. Climb out and be ready."
		"scan":
			answer = _scan()
			if answer.begins_with("No "): return answer
		"drone":
			if drone_pending: return "The drone is already on its way."
			drone_pending = true
			answer = "A drone will drop a crate when you are near your raft."
		"nova":
			answer = hint()
		_:
			return ""
	cool[group] = COOLDOWN[group]
	player.call("play_world_sfx",CONTACT.pick("radio_open"),-12.0)
	player.call("_queue_save")
	return answer

## The clock only moves forward: an earlier hour is tomorrow's.
func _set_hour(hour: float) -> bool:
	var sky := get_tree().current_scene.get_node_or_null("Sky3D")
	if sky == null: return false
	var tomorrow := hour < float(sky.get("current_time"))-.01
	sky.set("current_time",hour)
	var clock := sky.get_node_or_null("TimeOfDay")
	if tomorrow and clock != null: clock.set("day",int(clock.get("day"))+1)
	return true

func _apply_sea() -> void:
	var ocean := get_tree().get_first_node_in_group("ocean")
	if ocean != null: ocean.set("sea_target",float(SEA[sea]))

func _scan() -> String:
	var hunt := player.get_node("TreasureHunt")
	if hunt.has_treasure(): return "Already marked. "+str(hunt.objective())
	if not hunt.reveal_treasure(hunt.serial): return "No treasure can be seen right now."
	hunt.serial += 1
	return "Found it. "+str(hunt.objective())

func hint() -> String:
	if Stats.health < 40.0: return "You are hurt. Use a bandage or a medkit and rest."
	if Stats.hunger < 35.0: return "You are hungry. Eat before you sail again."
	if Stats.thirst < 35.0: return "You need clean water. Fill your can or boil some."
	var text := str(player.get_node("SurvivalProgression").call("objective"))
	if not text.is_empty(): return "Your next step: "+text
	var missing := FINDS.keys().filter(func(id: String) -> bool: return not taken.has(id))
	if not missing.is_empty(): return "There is still something in this lab. Check the rooms."
	return "You are doing well. Keep your raft strong and watch the sky."

# --------------------------------------------------------------------- save

func save_state() -> Dictionary:
	if not _restored:
		var loaded: Variant = Inventory.loaded_meta.get("secret_lab",{})
		return loaded.duplicate(true) if loaded is Dictionary else {}
	var state := {"found":found,"taken":taken.keys(),"cleared":cleared,"cool":cool.duplicate(),"sea":sea,"wave":wave_pending,"boss":boss_pending,"drone":drone_pending}
	if _spot.is_finite(): state["spot"] = [_spot.x,_spot.y,_spot.z]
	return state

func restore_state(data: Variant) -> void:
	found = false;taken = {};cleared = false;cool = {};sea = "medium"
	wave_pending = false;boss_pending = "";drone_pending = false;_spot = Vector3.INF
	if data is Dictionary:
		found = data.get("found") == true
		cleared = data.get("cleared") == true
		if data.get("taken") is Array:
			for id in data.taken:
				if FINDS.has(str(id)) or LOGS.has(str(id)): taken[str(id)] = true
		if data.get("cool") is Dictionary:
			for key in data.cool:
				var left: Variant = data.cool[key]
				if COOLDOWN.has(str(key)) and (left is float or left is int): cool[str(key)] = clampf(float(left),0.0,COOLDOWN[str(key)])
		if SEA.has(str(data.get("sea",""))): sea = str(data.sea)
		wave_pending = data.get("wave") == true
		drone_pending = data.get("drone") == true
		boss_pending = str(data.get("boss",""))
		var at: Variant = data.get("spot")
		if at is Array and at.size() == 3 and at.all(func(value: Variant) -> bool: return (value is float or value is int) and is_finite(float(value))):
			_spot = Vector3(at[0],at[1],at[2])
	if is_instance_valid(hatch):
		hatch.queue_free()
		hatch = null
		island.remove_meta("lab_found")
	for id in _finds: _show_find(id)
	_apply_sea()
