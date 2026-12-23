extends Node
## The armour the survivor builds from AEON's own machines. While worn it takes
## most of a hit out of its battery, holding JUMP in the air fires the back
## jets, and BLAST (G) throws nearby robots back and wipes out their bolts.
const CONTACT := preload("res://scripts/contact_audio.gd")
const ARMOURY := preload("res://scripts/armoury.gd")
const KIT := preload("res://scripts/machine_kit.gd")
const ITEM := "Exo Suit"
const ABSORB := .65
const BLAST_COST := 35.0
const BLAST_REACH := 9.0
var player: CharacterBody3D
var worn := false
var energy := 100.0
var jetting := false
var blast_wait := 0.0
var _quiet := 0.0
var _air := 0.0
var _rig: Skeleton3D
var _body: MeshInstance3D            # the skinned suit on the survivor's rig
var _back: Node3D                    # jet flames, carried by the chest bone
var _covered: Array[MeshInstance3D] = []
var _gauntlet: MeshInstance3D
var _jet: AudioStreamPlayer
var _dressed := false
var _flames: Array[MeshInstance3D] = []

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

func toggle() -> void:
	if not Inventory.has(ITEM,1): return
	worn = not worn
	if worn:
		_build()
		player.call("play_world_sfx",CONTACT.pick("suit_on"),-4.0)
		player.call("play_action","install",1.1)
		player.call("_hud_toast","EXO SUIT ONLINE · HOLD JUMP TO FLY · BLAST HITS NEARBY ROBOTS",4.0)
	else: player.call("_hud_toast","EXO SUIT OFF",2.0)
	player.call("_queue_save")

## Takes a hit and returns the part that still reaches the survivor.
func absorb(damage: float) -> float:
	_quiet = 0.0
	if not active() or energy<=0.0: return damage
	var taken := minf(damage*ABSORB,energy/1.2)
	energy = maxf(0.0,energy-taken*1.2)
	player.call("play_world_sfx",CONTACT.pick("armor_hit"),-6.0)
	return damage-taken

func can_blast() -> bool: return active() and energy>=BLAST_COST and blast_wait<=0.0 and not _blocked()

func _blocked() -> bool:
	if get_tree().paused or GameSettings.is_open or Stats.health<=0.0 or is_instance_valid(player.boat_vehicle): return true
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return hud!=null and bool(hud.call("gameplay_input_blocked"))

func blast() -> bool:
	if not can_blast(): return false
	energy -= BLAST_COST
	blast_wait = 1.2
	_quiet = 0.0
	var at := player.global_position
	player.call("play_world_sfx",CONTACT.pick("blast"),0.0)
	var director := player.get_node_or_null("RobotDirector")
	if director!=null:
		director.effects.ring(at,.4,BLAST_REACH,.45,Color(.25,.8,1,.85))
		director.effects.ring(at+Vector3.UP*.4,.2,BLAST_REACH*.7,.35,Color(.8,1,1,.6))
		director.effects.clear_bolts(at,BLAST_REACH)
		director.shake(.5)
	for robot in get_tree().get_nodes_in_group("robot"):
		if robot.dying: continue
		var to: Vector3 = robot.chest()-at
		if to.length()>BLAST_REACH: continue
		robot.take_hit(60.0,robot.chest(),player)
		if robot.species!="Warden": robot.velocity += to.normalized()*16.0
	return true

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_G: blast()

func _physics_process(delta: float) -> void:
	blast_wait = maxf(0.0,blast_wait-delta)
	_quiet += delta
	var on := active()
	if worn and not on and bool(player.restoration_complete): worn = false
	if on and not is_instance_valid(_body) and ARMOURY.has("suit"): _build()
	if on!=_dressed: _dress(on)
	var was := jetting
	jetting = false
	if on and not _blocked() and not player.is_swimming:
		_air = 0.0 if player.is_on_floor() else _air+delta
		var sea := get_tree().get_first_node_in_group("ocean")
		var ceiling := (float(sea.call("get_height",player.global_position)) if sea!=null else 0.0)+16.0
		if _air>.24 and Input.is_action_pressed("jump") and energy>1.0:
			jetting = true
			_quiet = 0.0
			energy = maxf(0.0,energy-19.0*delta)
			player.velocity.y = move_toward(player.velocity.y,4.4 if player.global_position.y<ceiling else -.5,36.0*delta)
	if jetting!=was:
		if jetting: _jet.play()
		else: _jet.stop()
	if on and _quiet>2.5: energy = minf(100.0,energy+12.0*delta)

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
	var kit := KIT.new()
	kit.lathe(PackedVector2Array([Vector2(.020,0),Vector2(.027,.05),Vector2(.014,.24),Vector2(0,.36)]),Vector3.ZERO,Color(.25,.75,1),0,Vector3(PI,0,0),12,true)
	var flame := KIT.cached("jet_flame")
	if flame==null: flame = kit.finish("jet_flame")
	_back = Node3D.new()
	_back.name = "SuitJets"
	_back.top_level = true
	player.add_child(_back)
	for side in [-1.0,1.0]: _flames.append(KIT.node(_back,flame,Vector3(side*.088,.02,.150),"Flame%d"%int(side)))
	_rig.skeleton_updated.connect(_follow)

## The suit is a complete body, so everything under it is simply not drawn.
func _dress(on: bool) -> void:
	if not is_instance_valid(_body): return
	_dressed = on
	_body.visible = on
	for part in _covered:
		if is_instance_valid(part): part.visible = not on

func covered() -> bool:
	return is_instance_valid(_body) and _body.visible and _covered.all(func(part: MeshInstance3D) -> bool: return not part.visible)

## Runs after animation, so the jets sit on the final pose of the back.
func _follow() -> void:
	if not is_instance_valid(_back): return
	_back.visible = jetting and int(player.cam_mode)>=1
	if not _back.visible: return
	var facing := (player.get_node("Body") as Node3D).global_basis.orthonormalized()
	_back.global_transform = Transform3D(facing,(_rig.global_transform*_rig.get_bone_global_pose(_rig.find_bone("Chest"))).origin)
	for flame in _flames: flame.scale = Vector3(1,randf_range(.7,1.25),1)

func _process(_delta: float) -> void:
	# First person: the gauntlet rides on the player's own forearm.
	var hand: Node3D = player.get("_hand_item")
	if not is_instance_valid(hand): return
	var holder := hand.get_node_or_null("HumanHand") as Node3D
	if holder==null: return
	if not is_instance_valid(_gauntlet) or _gauntlet.get_parent()!=holder:
		if not active(): return
		_gauntlet = ARMOURY.node(holder,"gauntlet","Gauntlet",Vector3(0,0,.05),"Gauntlet")
		_gauntlet.set_meta("first_person_hand",true)
	_gauntlet.visible = active()

func save_state() -> Dictionary: return {"worn":worn,"energy":energy}
func restore_state(data: Variant) -> void:
	if not data is Dictionary: return
	worn = data.get("worn",false)==true and Inventory.has(ITEM,1)
	var value: Variant = data.get("energy",100.0)
	energy = clampf(float(value),0,100) if (value is int or value is float) and is_finite(float(value)) else 100.0
