extends Node
## The armour the survivor builds from AEON's own machines. While worn it takes
## most of a hit out of its battery. Holding JUMP in the air starts the jets in
## the boots and palms; the suit then hovers by itself, JUMP climbs, DIVE sinks
## and touching the ground ends the flight. Held in the water, JUMP lifts the
## suit straight out of the sea. RUN switches the fast flight on and off. Its weapons are in suit_powers.gd.
const CONTACT := preload("res://scripts/contact_audio.gd")
const ARMOURY := preload("res://scripts/armoury.gd")
const KIT := preload("res://scripts/machine_kit.gd")
const ITEM := "Exo Suit"
const ABSORB := .90
const BLAST_COST := 35.0
const BLAST_REACH := 9.0
const CEILING := 26.0                # medium height above the sea
const FLY_SPEED := 13.0
const RUSH_SPEED := 26.0
const SONIC_SPEED := 46.0
const CAPACITY := 200.0              # battery; the HUD shows it as a percentage
const FLOOR := 90.0                  # endless testing supplies never go below
var player: CharacterBody3D
var worn := false
var energy := CAPACITY
var chest_off := Vector3.UP*.4        # the chest seen from the survivor, never a frame behind
var _pulled := 0.0                   # seconds the stick is pulled back
var _ahead := false                  # flies straight on without the stick
var boosting := false                # fast flight; RUN goes cruise, fast, sonic, cruise
var sonic := false
var _still := 0.0
var _wet_hold := 0.0
var _leaving := 0.0                  # seconds left of a take-off from the sea
var jetting := false                 # jets pushing hard (climbing)
var flying := false                  # airborne on the jets, hovering or not
var clock := 0.0
var lift := 0.0                      # 0..1 blend into the flying pose
var rush := 0.0                      # 0 hovering .. 1 full speed
var lean := 0.0
var bank := 0.0
var blast_wait := 0.0
var _quiet := 0.0
var _air := 0.0
var _rig: Skeleton3D
var _body: MeshInstance3D            # the skinned suit on the survivor's rig
var _back: Node3D                    # jet flames under the boots and palms
var _covered: Array[MeshInstance3D] = []
var _gauntlet: MeshInstance3D
var _jet: AudioStreamPlayer
var _dressed := false
var _press := 0.0
var push := 0.0                      # 0 hovering .. 1 sonic: length and heat of the jets
var wake: Node3D
var _flames: Array[MeshInstance3D] = []
var _shed: Array[CPUParticles3D] = []   # embers and low smoke under each boot

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	process_physics_priority = -1   # jets change velocity before the survivor moves
	_jet = AudioStreamPlayer.new()
	_jet.stream = preload("res://scripts/robot_enemy.gd").looped("thruster")
	_jet.volume_db = -14.0
	add_child(_jet)
	restore_state(Inventory.loaded_meta.get("exo_suit",{}))
	if worn: _build()

func active() -> bool: return worn and Inventory.has(ITEM,1)

## Anything but a weapon is put away while the hands fly or fire.
const WEAPONS := ["Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword","Bow","Spear","Harpoon Gun","Net Gun"]
func hands_free() -> bool:
	# What is carried stays in both hands; then only the boots push.
	if is_instance_valid(player.get_node("HuntingCargo").held) or player.get_node("SurvivorMoves").carrying(): return false
	return str(player.get("active_item")) not in WEAPONS

## The hands alone also fire (palms and wrists); armour and flight need it all.
func armed() -> bool: return active() or (Inventory.has(ITEM,1) and pieces.hands_on())

## With no screen to show it on, the suit is simply on or off.
var staged := DisplayServer.get_name()!="headless"
var pieces := preload("res://scripts/suit_pieces.gd").new()

## The suit button. On or off, the suit does the moving and never he.
func toggle() -> void:
	if not Inventory.has(ITEM,1) or pieces.busy(): return
	_build()
	if worn: _take_off()
	else: call_suit()

func call_suit() -> void:
	if worn or not Inventory.has(ITEM,1) or pieces.busy(): return
	_build()
	if pieces.rig==null or not staged: pieces.snap(true);locked();return
	if pieces.out and pieces.far()>CLOSE:
		# From far away it flies here first, whole, and waits for him to take it.
		player.call("_hud_toast","THE SUIT IS ON ITS WAY · %d m"%roundi(pieces.far()),2.4)
		pieces.come_home(pieces.place(),Vector3.ZERO,player.is_swimming or not player.is_on_floor());return
	player.call("_hud_toast","THE SUIT COMES TO YOU",1.6)
	pieces.send(pieces.ORDER,true)

const CLOSE := 14.0

## Only the two hands: palm blast and wrist guns without the armour.
func hands_only() -> void:
	if not Inventory.has(ITEM,1) or pieces.busy(): return
	_build()
	if pieces.rig==null: return
	var on: bool = pieces.hands_on() and not worn
	if worn:
		worn = false;flying = false;_dress(false);pieces.snap(true)
		if staged: pieces.send(pieces.ORDER.filter(func(piece: String) -> bool: return piece not in pieces.HANDS),false)
		else: pieces.snap(false,true);settled()
	elif staged: pieces.send(pieces.HANDS,not on)
	else: pieces.snap(false,not on);settled()
	var powers := player.get_node("SuitPowers")
	if not on and powers.chosen not in powers.HAND_POWERS: powers.choose("Palm Blast")

func _take_off() -> void:
	worn = false;flying = false;jetting = false
	var land: bool = player.is_on_floor() and not player.is_swimming
	_dress(false)
	if pieces.rig==null: settled();return
	pieces.snap(true)
	if land and pieces.stand_aside():
		if not staged: pieces.snap(false);pieces._solid(true);stepped_out()
	elif staged: pieces.send(pieces.ORDER,false)
	else: pieces.snap(false);settled()

## Called by the pieces when the last one has closed.
func locked() -> void:
	worn = true;_dress(true)
	if pieces.rig!=null: pieces.snap(true)
	player.call("play_world_sfx",CONTACT.pick("suit_on"),-4.0)
	player.call("_hud_toast","EXO SUIT ONLINE · HOLD JUMP TO FLY · RUN FOR FULL SPEED · POWER FIRES FROM YOUR HANDS",4.0)
	player.call("_queue_save")
func stepped_out() -> void:
	player.call("_hud_toast","THE SUIT WAITS HERE · CALL IT FROM ANYWHERE",2.6);player.call("_queue_save")
func arrived() -> void:
	player.call("_hud_toast","THE SUIT IS HERE · LOOK AT IT AND TAKE IT",3.0);player.call("_queue_save")
func settled() -> void:
	player.call("_hud_toast","SUIT HANDS ON · PALM BLAST AND WRIST GUNS" if pieces.hands_on() else "EXO SUIT OFF",2.0);player.call("_queue_save")

func caption() -> String:
	if pieces.busy(): return ""
	if worn: return "TAKE OFF"
	return "CALL SUIT" if pieces.out else "SUIT UP"
func aimed() -> bool:
	return pieces.out and not pieces.busy() and is_instance_valid(player.aim_collider) and player.aim_collider==pieces.solid and pieces.near()

## Bites hardly get through the armour, even with a flat battery.
func bite(damage: float) -> float:
	if not active(): return damage
	player.call("play_world_sfx",CONTACT.pick("armor_hit"),-6.0)
	return damage*.08

## Takes a hit and returns the part that still reaches the survivor.
func absorb(damage: float) -> float:
	_quiet = 0.0
	if not active(): return damage
	if energy<=0.0: return damage*.45
	var taken := minf(damage*ABSORB,energy/1.2)
	energy = maxf(0.0,energy-taken*1.2)
	player.call("play_world_sfx",CONTACT.pick("armor_hit"),-6.0)
	return damage-taken

func can_blast() -> bool: return active() and energy>=BLAST_COST and blast_wait<=0.0 and not _blocked()

func _blocked() -> bool:
	if get_tree().paused or GameSettings.is_open or Stats.health<=0.0 or is_instance_valid(player.boat_vehicle): return true
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return hud!=null and bool(hud.call("gameplay_input_blocked"))

## The wave runs outwards and shakes one tree a tick: all of them in one frame
## would be felt as a jolt on a phone.
var _wave: Array[Array] = []
var _wave_at := Vector3.ZERO
func _run_wave(delta: float) -> void:
	for entry in _wave: entry[0] -= delta
	if _wave.is_empty() or _wave[0][0]>0.0: return
	var entry: Array = _wave.pop_front()
	if not is_instance_valid(entry[1]): return
	var tree: Node3D = entry[1];var at := _wave_at
	tree.shake_tree(80.0,at)

func blast() -> bool:
	if not can_blast(): return false
	energy -= BLAST_COST
	blast_wait = 1.2
	_quiet = 0.0
	var at := player.global_position
	player.call("play_world_sfx",CONTACT.pick("blast"),0.0)
	var director := player.get_node_or_null("RobotDirector")
	if director!=null:
		director.effects.ring(at,.4,BLAST_REACH,.50,Color(1,.42,.10,.9))
		director.effects.ground_glow(at+Vector3.DOWN*.8,BLAST_REACH*.8,.6)
		director.effects.flare_light(at,Color(1,.6,.28),7.0,.3)
		director.effects.ring(at+Vector3.UP*.4,.2,BLAST_REACH*.7,.35,Color(.55,.8,1,.5))
		director.effects.clear_bolts(at,BLAST_REACH)
		if player.get_node("SuitPowers")._fx()!=null: player.get_node("SuitPowers")._fx().bubble(at,BLAST_REACH,.55)
		director.shake(.5)
	for robot in get_tree().get_nodes_in_group("robot"):
		if robot.dying: continue
		var to: Vector3 = robot.chest()-at
		if to.length()>BLAST_REACH: continue
		robot.take_hit(80.0,robot.chest(),player)
		if robot.species!="Warden": robot.velocity += to.normalized()*16.0
	# The wave also breaks trees and kills animals, and craters the ground below.
	var powers := player.get_node("SuitPowers")
	for group in ["huntable_animal","shark"]:
		for beast in get_tree().get_nodes_in_group(group):
			if beast is Node3D and beast.has_method("take_power") and beast.global_position.distance_to(at)<BLAST_REACH: beast.take_power(80.0,at)
	for group in ["wild_plant","biome_resource","plant"]:
		for tree in get_tree().get_nodes_in_group(group):
			if tree is Node3D and tree.has_method("shake_tree") and (group!="plant" or tree.get_parent().name=="CoastalGrove") and tree.global_position.distance_to(at)<BLAST_REACH: _wave.append([tree.global_position.distance_to(at)/26.0,tree])
	_wave_at = at
	_wave.sort_custom(func(a: Array, b: Array) -> bool: return a[0]<b[0])
	powers._plasma_down(player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at,at+Vector3.DOWN*3.0,1,[player.get_rid()])))
	return true

## Power used by a weapon or the jets. With endless testing supplies the
## battery never falls so low that the suit stops.
func spend(amount: float) -> void:
	_quiet = 0.0
	_use(amount)

func _use(amount: float) -> void:
	energy = maxf(FLOOR if Inventory.unlimited and energy>=FLOOR else 0.0,energy-amount)

func _physics_process(delta: float) -> void:
	if not _wave.is_empty(): _run_wave(delta)
	blast_wait = maxf(0.0,blast_wait-delta)
	_quiet += delta
	var on := active()
	if worn and not on and bool(player.restoration_complete): worn = false
	if pieces.rig!=null and not Inventory.has(ITEM,1) and (pieces.out or pieces.hands_on()): pieces.snap(false);pieces.put_away()
	if on and not is_instance_valid(_body) and ARMOURY.has("suit"): _build()
	if on!=_dressed: _dress(on)
	clock += delta
	var was := flying
	jetting = false
	_air = 0.0 if player.is_on_floor() else _air+delta
	_leave_water(on,delta)
	if not on or _blocked() or player.is_swimming or player.is_on_floor() or energy<=1.0 or player.get_node("TreeClimber").active or player.get_node("TitanRider").active: flying = false
	elif _air>.24 and Input.is_action_pressed("jump"): flying = true
	if flying: _steer(delta);_press_water(delta)
	else:
		boosting = false;sonic = false
		rush = move_toward(rush,0.0,delta*3.0);lean = lerpf(lean,0.0,1.0-exp(-7.0*delta));bank = lerpf(bank,0.0,1.0-exp(-7.0*delta))
	lift = move_toward(lift,1.0 if flying else 0.0,delta*(4.5 if flying else 6.5))
	if flying!=was:
		if flying: _jet.play();player.call("play_world_sfx",CONTACT.pick("blast"),-12.0)
		else: _jet.stop()
	push = lerpf(push,clampf(player.velocity.length()/SONIC_SPEED,0,1)*.94+(.16 if jetting else 0.0) if flying else 0.0,1.0-exp(-5.0*delta))
	if flying: _jet.volume_db = lerpf(-20.0,-7.0,push);_jet.pitch_scale = .82+.62*push
	if (on or armed()) and _quiet>2.5: energy = minf(CAPACITY,energy+40.0*delta)
	if on and flying and _quiet>1.2: energy = minf(CAPACITY,energy+.12*delta)

## Swimming used to switch the jets off for good: the survivor floats just under
## the height that counts as "in the water", so no jump ever got clear of it.
## Holding JUMP at the surface now fires the jets until the suit is out.
func _leave_water(on: bool, delta: float) -> void:
	_leaving = maxf(0.0,_leaving-delta)
	if not on or not player.is_swimming or _blocked() or energy<=1.0 or not Input.is_action_pressed("jump") or is_instance_valid(player.get_node("HuntingCargo").held):
		_wet_hold = 0.0
		return
	if _depth()>.75: return
	_wet_hold += delta
	if _wet_hold<.18: return
	_wet_hold = 0.0
	_leaving = 1.2
	_air = 1.0
	player.is_swimming = false
	player.velocity.y = 8.0
	flying = true
	var effects: Node = player.get_node("RobotDirector").effects
	if is_instance_valid(effects) and effects.surfaces!=null: effects.surfaces.splash(player.global_position,Vector3.DOWN*7.0,.34)

## Low over the sea the jets press a dent into the water and throw up spray.
func _press_water(delta: float) -> void:
	_press -= delta
	if _press>0.0: return
	var high := -_depth()
	if high<=0.0 or high>5.0: return
	var effects: Node = player.get_node("RobotDirector").effects
	if not is_instance_valid(effects) or effects.surfaces==null: return
	var from: Vector3 = player.global_position
	if not player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*(high+.4),1,[player.get_rid()])).is_empty(): return
	var near := 1.0-high/5.0
	_press = .16
	# At speed suit_wake.gd draws the furrow and its spray instead.
	if is_instance_valid(wake) and wake.strength>.1: return
	effects.surfaces.ring(from,.30+.35*(1.0-near),.35+.75*near)
	if near>.35: effects.surfaces.splash(from,Vector3(player.velocity.x,0,player.velocity.z)*.2+Vector3.DOWN*(1.6+2.4*near),.22,false,.7)

## RUN in the air: slow, fast, sonic, slow. With the stick at rest it flies
## straight ahead, so the button alone is enough.
func next_speed() -> void:
	if not flying: return
	if sonic: boosting = false;sonic = false
	elif boosting: sonic = true
	else: boosting = true
	_ahead = boosting and Input.get_vector("move_left","move_right","move_back","move_forward").length()<.15
	if boosting:
		player.call("play_world_sfx",CONTACT.pick("explosion" if sonic else "blast"),-6.0)
		var effects: Node = player.get_node("RobotDirector").effects
		if is_instance_valid(effects): effects.ring(player.global_position,.4,6.0 if sonic else 3.0,.4,Color(1,.62,.28,.7))
		if sonic: player.get_node("RobotDirector").shake(.4)
	player.call("_hud_toast","SONIC · PRESS AGAIN FOR SLOW" if sonic else ("FAST · PRESS AGAIN FOR SONIC" if boosting else "SLOW FLIGHT"),1.0)
## What the stick asks for in the air. At speed a half pushed stick is full speed.
func stick(given: Vector2) -> Vector2:
	if not flying or not boosting: return given
	if given.length()<.15: return Vector2(0,1) if _ahead else given
	return given.normalized()

func pace() -> float: return SONIC_SPEED if sonic else (RUSH_SPEED if boosting else FLY_SPEED)

func _depth() -> float:
	var sea := get_tree().get_first_node_in_group("ocean")
	return float(sea.call("get_height",player.global_position))-player.global_position.y if sea!=null else -INF

## player.gd asks this before it counts the survivor as swimming.
func leaving_water() -> bool:
	if _leaving>0.0 and _depth()<-1.0: _leaving = 0.0
	return _leaving>0.0 and flying

func _steer(delta: float) -> void:
	# Back to slow: RUN once more, or the stick pulled back for a moment. How long
	# RUN is held never matters: a thumb rests on it.
	var stick := Input.get_vector("move_left","move_right","move_back","move_forward")
	_pulled = _pulled+delta if stick.y<-.6 else 0.0
	if (sonic or boosting) and _pulled>.25:
		sonic = false;boosting = false;player.call("_hud_toast","SLOW FLIGHT",1.0)
	if Input.is_action_just_pressed("sprint"): next_speed()
	if stick.length()>=.15: _still = 0.0;_ahead = false
	else: _still += delta
	if not boosting: _ahead = false
	elif _still>.6 and not _ahead: boosting = false;sonic = false
	var sea := get_tree().get_first_node_in_group("ocean")
	var water := float(sea.call("get_height",player.global_position)) if sea!=null else 0.0
	var climb := Input.is_action_pressed("jump")
	var sink := Input.is_action_pressed("move_down")
	var goal := 0.0
	if climb: goal = 7.5
	elif sink: goal = -7.0
	var high := player.global_position.y-water-CEILING
	if high>-3.0: goal = minf(goal,-high*1.4)
	jetting = climb and high<0.0
	# player.gd takes gravity off afterwards: hold against it here.
	player.velocity.y = move_toward(player.velocity.y,goal,26.0*delta)+float(player.GRAVITY)*delta
	# Two minutes of ordinary flight, about one of full speed.
	_use(((.36 if jetting else .18)+.30*rush)*delta)   # a full battery flies for about five minutes at full speed
	var local := player.global_basis.inverse()*player.velocity
	var flat := Vector2(local.x,local.z)
	rush = lerpf(rush,smoothstep(5.0,RUSH_SPEED*.85,flat.length()),1.0-exp(-4.0*delta))
	lean = lerpf(lean,clampf(-local.z/RUSH_SPEED,-.35,1.0)*1.12+.05,1.0-exp(-4.5*delta))
	bank = lerpf(bank,clampf(local.x/RUSH_SPEED,-1,1)*.75,1.0-exp(-4.5*delta))

# ------------------------------------------------------------------ visual
func _build() -> void:
	if is_instance_valid(_body): return
	for candidate in player.get_node("Body").find_children("*","Skeleton3D",true,false):
		if (candidate as Skeleton3D).find_bone("Chest")>=0: _rig = candidate;break
	if _rig==null: return
	_covered.clear()
	for candidate in _rig.find_children("*","MeshInstance3D",true,false):
		if (candidate as MeshInstance3D).skin!=null: _covered.append(candidate)
	_body = ARMOURY.wear(_rig)
	if _body==null: return
	_body.visible = false
	add_child(pieces);pieces.build(self,_rig)
	if worn: pieces.snap(true)
	if wake==null: wake = preload("res://scripts/suit_wake.gd").new();wake.suit = self;wake.player = player;player.add_child.call_deferred(wake)
	var flame := _cone()
	_back = Node3D.new()
	_back.name = "SuitJets"
	_back.top_level = true
	player.add_child(_back)
	_flames.clear()
	for label in ["FootR","FootL","PalmR","PalmL"]:
		var made: MeshInstance3D = KIT.node(_back,flame,Vector3.ZERO,label)
		made.material_override = _fire();made.set_instance_shader_parameter("seed",_flames.size()*11.0)
		made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var halo := MeshInstance3D.new();var quad := QuadMesh.new();quad.size = Vector2.ONE*.34
		halo.mesh = quad;halo.material_override = _halo();halo.position.y = -.05;halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		made.add_child(halo);_flames.append(made)
	_make_shed()
	_glow = OmniLight3D.new();_glow.light_color = Color(1.0,.60,.26);_glow.omni_range = 5.0;_glow.shadow_enabled = false;_glow.visible = false
	_back.add_child(_glow)
	_rig.skeleton_updated.connect(_follow)
	preload("res://scripts/rope_hand_grip.gd").ensure_pose(_rig,player)

## Embers fall out of the boot jets and a little smoke hangs where they burned.
## The faster the flight, the longer the stretch each frame's share is laid over.
func _make_shed() -> void:
	var director := player.get_node_or_null("RobotDirector")
	var effects: Node = director.effects if director!=null else null
	if not is_instance_valid(effects) or not _shed.is_empty(): return
	for side in 2:
		var embers := CPUParticles3D.new()
		embers.mesh = effects._ember_mesh();embers.amount = maxi(5,roundi(16*float(effects.budget().puffs)));embers.lifetime = .8
		embers.local_coords = false;embers.particle_flag_align_y = true;embers.gravity = Vector3(0,-6.0,0);embers.spread = 22.0
		embers.scale_amount_min = .30;embers.scale_amount_max = .75;embers.emitting = false
		embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(embers)
		var haze: CPUParticles3D = effects._cloud(effects.SMOKE,false,.34,12,1.0,[Color(.42,.40,.39,.4),Color(.42,.41,.40,.34),Color(.5,.5,.5,.2),Color(.6,.6,.6,.1)],Vector2(.6,2.4),effects.fire_paint(0.0,1.0,1.4))
		haze.one_shot = false;haze.explosiveness = 0.0;haze.spread = 16.0
		_shed.append(embers);_shed.append(haze)

func _run_shed(on: bool) -> void:
	for index in _shed.size():
		var cloud := _shed[index];var smoke := index%2==1
		# At speed the smoke would only smear across the picture.
		var live := on and (not smoke or push<.55)
		if cloud.emitting!=live: cloud.emitting = live
		if not live: continue
		var flame := _flames[index/2]
		var way := -flame.global_basis.y.normalized()
		var step: Vector3 = player.velocity*minf(get_physics_process_delta_time(),.05)
		var at := flame.global_position+way*flame.global_basis.y.length()*(.5 if smoke else .1)-step*.5
		var along := step.normalized() if step.length()>.05 else Vector3.UP
		cloud.global_transform = Transform3D(Basis.looking_at(along,Vector3.UP if absf(along.y)<.98 else Vector3.RIGHT),at)
		cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX;cloud.emission_box_extents = Vector3(.02,.02,maxf(.02,step.length()*.5))
		cloud.direction = cloud.global_basis.inverse()*way
		cloud.initial_velocity_min = 1.4+3.0*push;cloud.initial_velocity_max = 3.2+6.0*push

static var _cone_mesh: CylinderMesh
static func _cone() -> CylinderMesh:
	if _cone_mesh==null:
		_cone_mesh = CylinderMesh.new();_cone_mesh.height = 1.0;_cone_mesh.top_radius = 1.0;_cone_mesh.bottom_radius = .10
		_cone_mesh.radial_segments = 14;_cone_mesh.rings = 7;_cone_mesh.cap_top = false;_cone_mesh.cap_bottom = false
	return _cone_mesh
static var _fire_paint: ShaderMaterial
static func _fire() -> ShaderMaterial:
	if _fire_paint==null: _fire_paint = ShaderMaterial.new();_fire_paint.shader = preload("res://shaders/jet_flame.gdshader")
	return _fire_paint

var _glow: OmniLight3D
static var _halo_paint: StandardMaterial3D
static func _halo() -> StandardMaterial3D:
	if _halo_paint==null:
		_halo_paint = preload("res://scripts/combat_effects.gd")._halo_material().duplicate()
		_halo_paint.albedo_color = Color(1.0,.42,.10,.50)
	return _halo_paint

## The suit is a complete body, so everything under it is simply not drawn.
func _dress(on: bool) -> void:
	if not is_instance_valid(_body): return
	_dressed = on
	_body.visible = on
	for part in _covered:
		if is_instance_valid(part): part.visible = not on

func covered() -> bool:
	return is_instance_valid(_body) and _body.visible and _covered.all(func(part: MeshInstance3D) -> bool: return not part.visible)

## Runs after animation and posing, so the flames sit on the final boots and
## palms and point where each one really faces.
## The final pose exists only during this call, so what others need is kept.
var palm_at := {1.0:Vector3.INF,-1.0:Vector3.INF}
var palm_way := {1.0:Vector3.DOWN,-1.0:Vector3.DOWN}
var boot_at := {1.0:Vector3.INF,-1.0:Vector3.INF}
var chest_at := Vector3.INF
var head_way := Vector3.UP
func _follow() -> void:
	if not is_instance_valid(_back): return
	if not worn and not armed():
		if _back.visible: _back.visible = false;_run_shed(false)
		return
	for side in [1.0,-1.0]:
		var mark := "R" if side>0 else "L"
		var wrist := _rig.find_bone("Wrist."+mark)
		palm_at[side] = preload("res://scripts/rope_hand_grip.gd").palm_point(_rig,wrist,_rig.find_bone("Middle1."+mark))
		palm_way[side] = (_rig.global_transform*_rig.get_bone_global_pose(wrist)).basis.z.normalized()
		boot_at[side] = (_rig.global_transform*_rig.get_bone_global_pose(_rig.find_bone("Foot."+mark))).origin
	chest_at = (_rig.global_transform*_rig.get_bone_global_pose(_rig.find_bone("Chest"))).origin
	chest_off = chest_at-player.global_position
	head_way = ((_rig.global_transform*_rig.get_bone_global_pose(_rig.find_bone("Head"))).origin-(_rig.global_transform*_rig.get_bone_global_pose(_rig.find_bone("Hips"))).origin).normalized()
	_back.visible = lift>.05 and int(player.cam_mode)>=1
	_run_shed(_back.visible)
	if not _back.visible: return
	var hold := not hands_free()
	var powers := player.get_node_or_null("SuitPowers")
	for index in 4:
		var side := 1.0 if index%2==0 else -1.0
		var mark := "R" if side>0 else "L"
		var flame := _flames[index]
		var at: Vector3
		var way: Vector3
		var size := lift
		if index<2:
			var knee := (_rig.global_transform*_rig.get_bone_global_pose(_rig.find_bone("LowerLeg."+mark))).origin
			var foot: Vector3 = boot_at[side]
			way = (foot-knee).normalized();at = foot+way*.085
		else:
			at = palm_at[side];way = palm_way[side]
			at += way*.018
			size *= .60
			var firing: float = powers.arm_weight(side) if powers!=null else 0.0
			size *= 1.0-firing
			if hold: size = 0.0
		flame.visible = size>.03
		if not flame.visible: continue
		var y := -way
		var x := y.cross(Vector3.FORWARD if absf(y.z)<.9 else Vector3.RIGHT).normalized()
		# Slow flight burns short and soft, fast flight long, narrow and white.
		var long := size*lerpf(.46,1.90,push)
		var wide := size*lerpf(.072,.105,push)
		at += y*.02
		flame.global_transform = Transform3D(Basis(x*wide,y*long,x.cross(y)*wide),at-y*long*.5)
		flame.set_instance_shader_parameter("push",push)
		var halo := flame.get_child(0) as Node3D
		halo.global_transform = Transform3D(Basis.from_scale(Vector3.ONE*size*lerpf(.7,1.5,push)),at)
	_glow.visible = true
	_glow.global_position = _flames[0].global_position.lerp(_flames[1].global_position,.5)
	_glow.light_energy = lift*(.9+1.6*push)*(1.0+.07*sin(clock*31.0)+.05*sin(clock*19.0+1.0))

func _process(_delta: float) -> void:
	# First person: the gauntlet rides on the player's own forearm.
	var hand: Node3D = player.get("_hand_item")
	if not is_instance_valid(hand): return
	var spare := hand.get_node_or_null("HeldSuit") as Node3D
	if spare!=null: spare.visible = not worn and not pieces.busy() and not pieces.out and not pieces.hands_on()
	_left_palm()
	var holder := hand.get_node_or_null("HumanHand") as Node3D
	if holder==null: return
	if not is_instance_valid(_gauntlet) or _gauntlet.get_parent()!=holder:
		if not armed(): return
		_gauntlet = ARMOURY.node(holder,"gauntlet","Gauntlet",Vector3(0,0,.05),"Gauntlet")
		_gauntlet.set_meta("first_person_hand",true)
		_gloved = false
	_gauntlet.visible = armed()
	if _gloved!=armed():
		_gloved = armed()
		_glove(holder,_gloved)

var _gloved := false
var _left: Node3D
static var _glove_paint: StandardMaterial3D
static func _glove(hand: Node3D, on: bool) -> void:
	if _glove_paint==null:
		_glove_paint = StandardMaterial3D.new()
		_glove_paint.albedo_color = Color(.045,.062,.115);_glove_paint.metallic = .55;_glove_paint.roughness = .34
		_glove_paint.rim_enabled = true;_glove_paint.rim = .5;_glove_paint.rim_tint = .2
	for part in hand.find_children("*","MeshInstance3D",true,false):
		if not part.name in ["Gauntlet","UpperArm"]: (part as MeshInstance3D).material_override = _glove_paint if on else null

## First person: the free left hand comes up to fire.
func _left_palm() -> void:
	var weight: float = player.get_node("SuitPowers").arm_weight(-1.0) if armed() and int(player.cam_mode)==0 else 0.0
	if weight<=0.0:
		if is_instance_valid(_left): _left.visible = false
		return
	if not is_instance_valid(_left):
		_left = Node3D.new();_left.name = "SuitLeftHand";player.camera.add_child(_left)
		var hand: Node3D = player.HUMAN_HAND.instantiate();_left.add_child(hand);hand.scale.x *= -1.0
		_glove(hand,true)
		ARMOURY.node(_left,"gauntlet","Gauntlet",Vector3(0,0,.05),"Gauntlet")
		var disc := MeshInstance3D.new();var quad := QuadMesh.new();quad.size = Vector2.ONE*.20;disc.mesh = quad;disc.material_override = _halo();disc.position = Vector3(0,0,-.13);_left.add_child(disc)
		for part in _left.find_children("*","MeshInstance3D",true,false): part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_left.visible = true
	var kick: float = player.get_node("SuitPowers").recoil(-1.0)
	_left.position = Vector3(-.36,-.62,-.40).lerp(Vector3(-.24,-.21,-.60+.07*kick),smoothstep(0,1,weight))
	_left.rotation = Vector3(.18+.25*kick,-.12,.10)

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and is_instance_valid(pieces) and not pieces.is_inside_tree(): pieces.free()

func save_state() -> Dictionary: return {"worn":worn,"energy":energy}
func restore_state(data: Variant) -> void:
	if not data is Dictionary: return
	worn = data.get("worn",false)==true and Inventory.has(ITEM,1)
	var value: Variant = data.get("energy",CAPACITY)
	energy = clampf(float(value),0,CAPACITY) if (value is int or value is float) and is_finite(float(value)) else CAPACITY
