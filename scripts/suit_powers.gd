extends Node
## The Exo Suit's weapons. One POWER button (G) fires the chosen one; the weapon
## wheel changes it. Everything leaves from the suit itself: palms, wrists,
## shoulders or chest, and stops at walls and at the sea like any other shot.
const CONTACT := preload("res://scripts/contact_audio.gd")
const HARM := preload("res://scripts/blast_harm.gd")
const HAND_POWERS := ["Palm Blast","Wrist Guns","Twin Beams","Flame"]    # work with only the suit's hands on
const ORDER := ["Palm Blast","Wrist Guns","Twin Beams","Flame","Missiles","Chest Beam","Shockwave"]
const POWERS := {
	"Palm Blast":{"damage":65.0,"cost":5.0,"wait":.40,"range":220.0,"splash":5.0,"note":"65 damage from each palm, less to all within 5 m"},
	"Wrist Guns":{"damage":20.0,"cost":.8,"wait":.095,"range":180.0,"note":"20 a round, both hands"},
	"Twin Beams":{"damage":17.0,"cost":1.3,"wait":.1,"range":160.0,"note":"Hold: 170 a second, burns a line where it goes"},
	"Flame":{"damage":11.0,"cost":.9,"wait":.1,"range":11.0,"note":"Hold: 110 a second to all in front, 11 m"},
	"Missiles":{"damage":75.0,"cost":24.0,"wait":2.8,"range":220.0,"splash":6.0,"note":"4 homing, 75 each, less to all within 6 m"},
	"Chest Beam":{"damage":32.0,"cost":34.0,"wait":4.0,"range":140.0,"note":"320 over one second"},
	"Shockwave":{"damage":80.0,"cost":35.0,"wait":1.2,"range":9.0,"note":"80 to all within 9 m"},
}
const COLOR := Color(.35,.80,1.0)      # the keel beam and the wrists
const HOT := Color(1.0,.60,.26)        # palms, missiles, jets
const BEAM_TIME := 1.0
const BOLT_SPEED := 150.0             # a far shot is seen to travel
const BLOOM := .07                    # the fireball is at its brightest this long after the hit
const AT_ONCE := 3.5                 # nearer than this it lands in the same instant
const WET_REACH := 16.0              # the sea soaks plasma up
var player: CharacterBody3D
var suit: Node
var chosen := "Palm Blast"
var trigger := false
var wait := 0.0
var shots := 0
var beam_left := 0.0
var _side := 1.0
var _arm := {1.0:0.0,-1.0:0.0}
var _kick := {1.0:0.0,-1.0:0.0}
var _beam_step := 0.0
var _beam: MeshInstance3D
var _key := false
var _missiles: Array[Dictionary] = []
var _salvo: Array = []
var bolts: Array[Dictionary] = []

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	suit = player.get_node("ExoSuit")
	var saved: Variant = Inventory.loaded_meta.get("suit_power","")
	if saved is String and POWERS.has(saved): chosen = saved

## Everything the powers draw, made while the game loads (first_look.gd).
func prepare() -> void:
	if _effects()==null: return
	_effects().plasma();_effects().rubble();_effects().cuts()
	if _effects().surfaces!=null: _effects().surfaces.prepare_pits()
	preload("res://scripts/blood_mark.gd").prepare(_effects())
	_fx()
	while bolts.size()<4: bolts.append(_new_bolt())
	_show_beam(Vector3.ZERO,Vector3.UP);_beam.visible = false
	while _missiles.size()<4:
		_missiles.append(_new_missile())
		_missiles[-1].node.visible = false

var _show_fx: Node3D
func _fx() -> Node3D:
	if _show_fx==null and _effects()!=null:
		_show_fx = preload("res://scripts/power_fx.gd").new();add_child(_show_fx);_show_fx.build(self,_effects())
	return _show_fx

func _effects() -> Node:
	var director := player.get_node_or_null("RobotDirector")
	return director.effects if director!=null else null

func choose(power: String) -> void:
	if not POWERS.has(power) or power==chosen: return
	chosen = power;trigger = false
	wait = maxf(wait,.15)
	player.call("play_world_sfx",CONTACT.pick("switch"),-10.0)
	player.call("_queue_save")

func can_fire() -> bool:
	return suit.armed() and not suit._blocked() and hindrance().is_empty() and wait<=0.0 and beam_left<=0.0 and _charging<=0.0 and suit.energy>=float(POWERS[chosen].cost) \
		and suit.energy>0.0

## Why the weapon cannot fire now, in words the survivor can act on.
func hindrance() -> String:
	if not suit.active() and chosen not in HAND_POWERS: return "THIS NEEDS THE WHOLE SUIT"
	if player.build_mode: return "PUT THE BUILD PLAN AWAY TO FIRE"
	if is_instance_valid(player.get_node("HuntingCargo").held): return "HANDS FULL · PUT DOWN WHAT YOU CARRY"
	if chosen=="Missiles" and _under(): return "MISSILES ONLY START ABOVE THE WATER"
	if chosen=="Flame" and _under(): return "FIRE DOES NOT BURN UNDER WATER"
	return ""

func _under() -> bool: return player.is_swimming and suit._depth()>.9

func press() -> void:
	if not suit.armed(): return
	trigger = true
	if not hindrance().is_empty(): player.call("_hud_toast",hindrance(),1.8);trigger = false;return
	if chosen=="Shockwave": suit.blast();trigger = false
	elif suit.energy<float(POWERS[chosen].cost) and wait<=0.0: player.call("_hud_toast","SUIT POWER LOW · IT REFILLS BY ITSELF",1.4)
func release() -> void: trigger = false

func arm_weight(side: float) -> float:
	return clampf(float(_arm[side])*5.0,0.0,1.0)
## The left palm held out for a moment (lighting a fire), and its hot flash.
func raise_palm(seconds: float) -> void: _arm[-1.0] = seconds+.25
func spark(at: Vector3) -> void:
	_kick[-1.0] = 1.0
	var effects := _effects()
	if effects==null: return
	var from := palm(-1.0)
	effects.tracer(from,at,Color(1.0,.34,.05,.85),.10,.16)
	effects.flash_at(from,Color(1,.72,.38),.7);effects.sparks(at,Vector3.UP,12,Color(1,.8,.5));effects.flare_light(at,HOT,4.0,.25)
	player.call("play_world_sfx",CONTACT.pick("blast"),-14.0,at)
func recoil(side: float) -> float: return float(_kick[side])
func charge() -> float:
	var full := float(POWERS[chosen].wait)
	return 1.0-clampf((suit.blast_wait if chosen=="Shockwave" else wait)/full,0,1)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo and event.physical_keycode==KEY_G:
		_key = event.pressed
		if event.pressed: press()
		else: release()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]: trigger = false

func _physics_process(delta: float) -> void:
	wait = maxf(0.0,wait-delta)
	for side in [1.0,-1.0]:
		_arm[side] = maxf(0.0,float(_arm[side])-delta)
		_kick[side] = lerpf(float(_kick[side]),0.0,1.0-exp(-9.0*delta))
	_fly_missiles(delta)
	_fly_bolts(delta)
	_launch(delta)
	if _charging>0.0:
		_charging -= delta
		if not suit.armed() or suit._blocked(): _charging = 0.0
		elif _charging<=0.0: _loose_beam()
	if beam_left>0.0: _run_beam(delta)
	if trigger and can_fire(): fire()

## A held weapon keeps its hands; then only the free left palm fires.
func _next_side() -> float:
	if not suit.hands_free(): _side = -1.0
	else: _side = -_side
	return _side

func fire() -> bool:
	if not can_fire(): return false
	var data: Dictionary = POWERS[chosen]
	if chosen=="Shockwave": return suit.blast()
	suit.spend(float(data.cost))
	wait = float(data.wait)
	shots += 1
	match chosen:
		"Palm Blast": _palm(data)
		"Wrist Guns": _wrist(data)
		"Twin Beams": _twin(data)
		"Flame": _flame(data)
		"Missiles": _salvo = [0.0,.09,.18,.27]
		"Chest Beam":
			# First it draws breath, then the beam leaves with a pressure wave.
			_charging = CHARGE
			if _fx()!=null: _fx().gather(CHARGE)
			player.call("play_world_sfx",CONTACT.pick("robot_charge"),-6.0)
	var director := player.get_node_or_null("RobotDirector")
	if director!=null: director.noise()
	return true

# ------------------------------------------------------------------- places
func palm(side: float) -> Vector3:
	var aim: Vector3 = -(player.camera as Camera3D).global_basis.z
	if int(player.cam_mode)==0:
		return (player.camera as Camera3D).to_global(Vector3(.27*side,-.20,-.62))
	var at: Vector3 = suit.palm_at[side]
	if at.is_finite() and at.distance_to(player.global_position)<2.0: return at+aim*.05
	return player.global_position+Vector3.UP*.4+player.global_basis.x*side*.3+aim*.5

func _chest() -> Vector3:
	if int(player.cam_mode)==0: return (player.camera as Camera3D).to_global(Vector3(0,-.34,-.30))
	var aim := -(player.get_node("Body") as Node3D).global_basis.z.normalized()
	return suit.chest_at+aim*.17 if suit.chest_at.is_finite() else player.global_position+Vector3.UP*.35

func _shoulder(side: float) -> Vector3:
	return player.global_position+Vector3.UP*.55+player.global_basis.x*side*.24+player.global_basis.z*.12

## Where the reticle's shot really ends, seen from `from`.
func _trace(reach: float, spread: float = 0.0) -> Dictionary:
	var guns := player.get_node("Firearms")
	var shot: Dictionary = guns.trace(guns.aim_ray(spread),reach if not _under() else minf(reach,WET_REACH))
	var effects := _effects()
	if effects!=null and effects.surfaces!=null:
		var wet: Dictionary = effects.surfaces.water_entry(shot.chest,shot.end)
		if not wet.is_empty():
			return {"end":wet.position,"hit":{},"chest":shot.chest,"wet":true}
	return shot

## One rule for everything a power can touch.
func strike(target: Node, amount: float, at: Vector3, normal: Vector3) -> bool:
	var node := target
	while node!=null and not (node.has_method("take_hit") or node.has_method("take_power") or node.has_method("shake_tree") or node.has_method("take_blast") or node.is_in_group("breakable_cover") or node.is_in_group("huntable_bird")): node = node.get_parent()
	if node==null: return false
	if node.has_method("take_hit"): node.call("take_hit",amount,at,player)
	elif node.has_method("take_power"):
		node.call("take_power",amount,player.global_position)
		var director := player.get_node_or_null("RobotDirector")
		if director!=null: director.show_damage(at,amount)
	elif node.is_in_group("huntable_bird"): node.get_meta("flock").call("hit_bird",int(node.get_meta("bird_index")))
	elif node.has_method("take_blast") and str(node.get("required_tool"))!="Axe":
		if node.call("take_blast",amount*(.45 if chosen=="Wrist Guns" else 1.0),at,player.global_position,_effects()): player.call("play_world_sfx",CONTACT.pick("stone"),0.0,at)
	elif node.has_method("shake_tree"):
		node.call("shake_tree",amount,player.global_position,at,"bullet" if chosen=="Wrist Guns" else "plasma")
		var effects := _effects()
		if effects!=null and effects.surfaces!=null:
			effects.surfaces.wood(at,normal,60.0*amount)
			if node.has_method("crown_point"): effects.surfaces.leaves(node.call("crown_point"),clampi(roundi(amount*.3),2,14),Color(.22,.38,.14),1.4)
	else: node.call("shatter",at,amount,player.global_position)
	return node.has_method("take_hit")

func _burst(at: Vector3, radius: float, damage: float, direct: Node) -> void:
	HARM.apply(player,at,radius,damage,direct)

## The full plasma reaction for whatever the shot met.
func _plasma(shot: Dictionary, size: float) -> void:
	var effects := _effects()
	if effects==null or effects.surfaces==null: return
	var blast: Node = effects.plasma()
	var kind := "water" if shot.get("wet",false) else str(blast.surface(shot.hit,player.get_node("Firearms")))
	if kind!="air": blast.burst(kind,shot.hit,shot.end,size)

func _plasma_down(hit: Dictionary) -> void:
	# The wave throws earth and dust, not fire: fire here would only blind him.
	if hit.is_empty() or not _dig(hit,3.0): return
	var effects := _effects()
	effects.rubble().clods(hit.position,hit.normal,14,8.0,hit.position.y<1.7)
	for step in 1 if preload("res://scripts/fight_load.gd").lean() else 3: effects.dust(hit.position+Vector3(cos(step*2.1),.1,sin(step*2.1))*2.6,1.2)

## Blows a pit in open ground; it fills itself in again (blast_craters.gd).
func _dig(hit: Dictionary, size: float) -> bool:
	var effects := _effects()
	if hit.is_empty() or effects==null or effects.surfaces==null or not player.get_node("Firearms")._is_sand(hit): return false
	effects.surfaces.pit(hit.position,hit.normal,size)
	return true

# ------------------------------------------------------------------- powers
func _palm(data: Dictionary) -> void:
	var side := _next_side()
	_arm[side] = .62;_kick[side] = 1.0
	var shot := _trace(float(data.range))
	var beside := HARM.passes(player,shot.chest,shot.end,shot.hit.get("collider") as Node if not shot.hit.is_empty() else null)
	if beside.is_finite(): shot = {"end":beside,"hit":{},"chest":shot.chest,"beside":true}
	var from := palm(side)
	var end: Vector3 = shot.end
	var effects := _effects()
	if effects!=null:
		effects.flare_light(from,HOT,4.6,.16)
		effects.sparks(from+(end-from).normalized()*.15,(end-from).normalized(),10,Color(1,.85,.6))
		effects.flash_at(from+(end-from).normalized()*.12,Color(1,.72,.38),1.15)
		player.get_node("RobotDirector").shake(.26)
	player.call("play_world_sfx",CONTACT.pick("blast"),-4.0)
	_tremble(28)
	if from.distance_to(end)<AT_ONCE or effects==null:
		if effects!=null:
			effects.tracer(from,end,Color(1.0,.34,.05,.85),.22,.17)
			effects.tracer(from,end,Color(1.0,.86,.60,.95),.07,.13)
		_land(shot,data)
	else:
		effects.tracer(from,end,Color(1.0,.55,.18,.6),.06,.16)
		_loose_bolt(from,shot,data)
	if suit.flying: player.velocity -= (end-from).normalized()*.8

## What a palm shot does where it ends. In open sky it simply fades out.
func _land(shot: Dictionary, data: Dictionary) -> void:
	var end: Vector3 = shot.end
	var effects := _effects()
	if effects!=null:
		if shot.get("wet",false) or not shot.hit.is_empty(): effects.sparks(end,shot.hit.get("normal",Vector3.UP),14,Color(1,.85,.6))
		if shot.get("beside",false): effects.plasma().burst("flesh",{},end,1.15);effects.explosion(end,.7)
		_plasma(shot,1.15)
		var near := player.global_position.distance_to(end)
		if near<30.0 and not (shot.hit.is_empty() and not shot.get("wet",false)): player.get_node("RobotDirector").shake(.34*(1.0-near/40.0))
	if shot.get("wet",false) or shot.get("beside",false) or not shot.hit.is_empty(): player.call("play_world_sfx",CONTACT.pick("explosion"),-5.0,end)
	if shot.get("beside",false):
		await get_tree().create_timer(BLOOM,false,true).timeout
		if is_inside_tree(): _burst(end,float(data.splash),float(data.damage),null)
		return
	if not shot.hit.is_empty() and is_instance_valid(shot.hit.collider):
		# First the blast is seen, then what it hit falls.
		var struck := shot.hit.collider as Node;var normal: Vector3 = shot.hit.normal
		await get_tree().create_timer(BLOOM,false,true).timeout
		if not is_inside_tree(): return
		if is_instance_valid(struck): strike(struck,float(data.damage),end,normal)
		_burst(end,float(data.splash),float(data.damage),struck if is_instance_valid(struck) else null)

## A very slight buzz in the hands that hold the phone.
func _tremble(milliseconds: int) -> void:
	if OS.has_feature("mobile"): Input.vibrate_handheld(milliseconds,.25)

# ------------------------------------------------------- plasma on its way
func _new_bolt() -> Dictionary:
	var kit := preload("res://scripts/combat_effects.gd")
	var node := MeshInstance3D.new();node.mesh = kit._spindle(.11,1.15);node.material_override = kit.glow(Color(1.0,.32,.05,.8))
	var heart := MeshInstance3D.new();heart.mesh = kit._spindle(.045,.85);heart.material_override = kit.glow(Color(1.0,.92,.74),false);node.add_child(heart)
	var halo := MeshInstance3D.new();var quad := QuadMesh.new();quad.size = Vector2.ONE*1.5;halo.mesh = quad;halo.material_override = suit._halo();node.add_child(halo)
	for part in [node,heart,halo]: part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.top_level = true;node.visible = false;add_child(node)
	return {"node":node,"live":false}

func _loose_bolt(from: Vector3, shot: Dictionary, data: Dictionary) -> void:
	var pick := {}
	for entry in bolts:
		if not entry.live: pick = entry;break
	if pick.is_empty(): pick = _new_bolt();bolts.append(pick)
	pick.live = true;pick.shot = shot;pick.data = data;pick.at = from
	pick.target = shot.hit.collider if not shot.hit.is_empty() and (shot.hit.collider is CharacterBody3D or shot.hit.collider is Area3D) else null
	pick.offset = shot.end-(pick.target as Node3D).global_position if pick.target!=null else Vector3.ZERO
	pick.moving = pick.target!=null
	pick.gone = 0.0
	_show_bolt(pick,(shot.end-from).normalized())

func _show_bolt(entry: Dictionary, way: Vector3) -> void:
	var node := entry.node as Node3D
	node.global_transform = Transform3D(Basis.looking_at(way,Vector3.UP if absf(way.y)<.98 else Vector3.RIGHT)*Basis.from_scale(Vector3(2.4,2.4,clampf(entry.gone*.8,4.0,14.0))),entry.at-way*clampf(entry.gone*.4,0.0,7.0))
	node.visible = true

func _fly_bolts(delta: float) -> void:
	for entry in bolts:
		if not entry.live: continue
		if entry.moving and is_instance_valid(entry.target): entry.shot.end = entry.target.global_position+entry.offset
		var to: Vector3 = entry.shot.end-entry.at
		var step := BOLT_SPEED*delta
		if to.length()>step:
			entry.at += to.normalized()*step;entry.gone += step
			_show_bolt(entry,to.normalized())
			continue
		entry.live = false;entry.node.visible = false
		if entry.moving and not is_instance_valid(entry.target): entry.shot.hit = {}
		_land(entry.shot,entry.data)

func _wrist(data: Dictionary) -> void:
	var side := _next_side()
	_arm[side] = .45;_kick[side] = .35
	var shot := _trace(float(data.range),.011)
	var from := palm(side)-Vector3.UP*.03
	var effects := _effects()
	if effects!=null and shot.get("wet",false): effects.surfaces.splash(shot.end,Vector3.DOWN*8.0,.12)
	if effects!=null:
		effects.tracer(from,shot.end,Color(.65,.90,1.0,.85),.032,.06)
		if shots%2==0: effects.flare_light(from,Color(.7,.9,1),1.7,.05)
	player.call("play_world_sfx",CONTACT.pick("rifle"),-12.0)
	if not shot.hit.is_empty():
		var far: float = (shot.chest as Vector3).distance_to(shot.end)
		var metal := strike(shot.hit.collider,float(data.damage)*lerpf(1.0,.55,smoothstep(30.0,float(data.range),far)),shot.end,shot.hit.normal)
		if effects!=null:
			effects.sparks(shot.end,shot.hit.normal,7 if metal else 4,Color.WHITE)
			if not metal and not _dig(shot.hit,.34) and not shot.hit.collider.has_method("take_blast"): effects.scorch(shot.end,shot.hit.normal,shot.hit.collider)

const CHARGE := .38
var _charging := 0.0
func _loose_beam() -> void:
	beam_left = BEAM_TIME;_beam_step = 0.0
	player.call("play_world_sfx",CONTACT.pick("arc"),0.0);_tremble(50)
	var director := player.get_node_or_null("RobotDirector")
	if director!=null: director.shake(.5)
	if _fx()!=null: _fx().bubble(_chest(),3.4,.42)
	if suit.flying: player.velocity += (player.camera as Camera3D).global_basis.z*3.0

## Both palms held out: two steady beams that dig and burn a line.
var _ticks := 0
func _twin(data: Dictionary) -> void:
	_ticks += 1
	_arm[1.0] = .4
	if suit.hands_free(): _arm[-1.0] = .4
	var shot := _trace(float(data.range));var effects := _effects()
	if _fx()!=null: _fx().beams([shot.end,shot.end])
	if _ticks%3==1: player.call("play_world_sfx",CONTACT.pick("arc"),-13.0)
	if effects!=null and (shot.get("wet",false) or not shot.hit.is_empty()):
		var out: Vector3 = shot.hit.get("normal",Vector3.UP)
		effects.sparks(shot.end,out,10,Color(.8,.93,1))
		if _ticks%2==0: effects.flare_light(shot.end,COLOR,3.6,.16)
		if shot.get("wet",false): effects.surfaces.splash(shot.end,Vector3.DOWN*8.0,.22,false)
		elif _dig(shot.hit,.55):
			if _ticks%3==0: effects.dust(shot.end,.9);effects.plasma().ignite(shot.end,.55)
		elif not shot.hit.collider.has_method("take_blast"):
			effects.scorch(shot.end,out,shot.hit.collider,1.1)
			if _ticks%4==0: effects.explosion(shot.end+out*.1,.34)
	if not shot.hit.is_empty(): strike(shot.hit.collider,float(data.damage),shot.end,shot.hit.normal)

## A jet of fire from the palm. It catches everything in front, grass too.
func _flame(data: Dictionary) -> void:
	_ticks += 1
	var side := -1.0 if not suit.hands_free() else 1.0
	_arm[side] = .4
	var from := palm(side);var reach := float(data.range)
	var shot := _trace(reach);var way: Vector3 = (shot.end-from).normalized();var effects := _effects()
	if _fx()!=null: _fx().flame(from,way)
	if _ticks%3==1: player.call("play_world_sfx",CONTACT.pick("thruster"),-9.0)
	if effects!=null:
		if _ticks%2==0: effects.flare_light(from+way*2.5,HOT,5.0,.2)
		if _ticks%4==0 and not shot.hit.is_empty() and not shot.get("wet",false):
			if shot.hit.normal.y>.6: effects.plasma().ignite(shot.end,.8);effects.plasma().burn_grass(shot.end,1.4)
			effects.plasma()._set_alight(shot.end,1.3)
	var burnt := {}
	if not shot.hit.is_empty(): strike(shot.hit.collider,float(data.damage),shot.end,shot.hit.normal);burnt[shot.hit.collider] = true
	for group in ["robot","huntable_animal"]:
		for node in get_tree().get_nodes_in_group(group):
			if burnt.has(node) or not node is Node3D: continue
			var at := _middle(node) if node.has_method("chest") else (node as Node3D).global_position+Vector3.UP*.3
			var off := at-from
			if off.length()<reach and way.angle_to(off)<.26 and player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,at,1,[player.get_rid()])).is_empty(): strike(node,float(data.damage),at,-way)

func _run_beam(delta: float) -> void:
	beam_left -= delta
	if beam_left<=0.0 or not suit.armed() or suit._blocked():
		beam_left = 0.0
		if is_instance_valid(_beam): _beam.visible = false
		return
	var data: Dictionary = POWERS["Chest Beam"]
	var shot := _trace(float(data.range))
	var from := _chest()
	_show_beam(from,shot.end)
	if beam_left<=delta*1.5: _plasma(shot,1.9);_tremble(60)
	_beam_step -= delta
	if _beam_step>0.0: return
	_beam_step += .1
	var effects := _effects()
	if effects!=null:
		effects.flare_light(shot.end,COLOR,4.2,.14)
		effects.sparks(shot.end,shot.hit.get("normal",Vector3.UP),12,Color(1,.85,.62))
		if shot.get("wet",false): effects.surfaces.splash(shot.end,Vector3.DOWN*9.0,.3,false)
		if not shot.hit.is_empty() and not _dig(shot.hit,.75) and not shot.hit.collider.has_method("take_blast"): effects.scorch(shot.end,shot.hit.normal,shot.hit.collider,1.6)
	var director := player.get_node_or_null("RobotDirector")
	if director!=null: director.shake(.24)
	if not shot.hit.is_empty(): strike(shot.hit.collider,float(data.damage),shot.end,shot.hit.normal)

func _show_beam(from: Vector3, to: Vector3) -> void:
	if not is_instance_valid(_beam):
		_beam = MeshInstance3D.new();_beam.mesh = _tube_mesh()
		_beam.material_override = preload("res://scripts/combat_effects.gd").paint("fx_beam")
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam.top_level = true;add_child(_beam)
	_lay_tube(_beam,from,to,.27*(1.0+.16*sin(beam_left*31.0))*smoothstep(0.0,.10,beam_left)*smoothstep(0.0,.08,BEAM_TIME-beam_left))

static var _tube: CylinderMesh
static func _tube_mesh() -> CylinderMesh:
	if _tube==null:
		_tube = CylinderMesh.new()
		_tube.top_radius = 1.0;_tube.bottom_radius = 1.0;_tube.height = 1.0;_tube.radial_segments = 12;_tube.rings = 1;_tube.cap_top = false;_tube.cap_bottom = false
	return _tube

static func _lay_tube(tube: MeshInstance3D, from: Vector3, to: Vector3, wide: float) -> void:
	var length := from.distance_to(to)
	tube.visible = length>.3
	if not tube.visible: return
	var up := (to-from)/length
	var side := up.cross(Vector3.UP if absf(up.y)<.97 else Vector3.RIGHT).normalized()
	tube.set_instance_shader_parameter("far",length)
	tube.global_transform = Transform3D(Basis(side*maxf(wide,.002),up*length,side.cross(up)*maxf(wide,.002)),(from+to)*.5)

# ----------------------------------------------------------------- missiles
func _targets() -> Array:
	var camera := player.camera as Camera3D
	var found := []
	for robot in get_tree().get_nodes_in_group("robot"):
		if robot.dying: continue
		var to: Vector3 = robot.chest()-camera.global_position
		if to.length()<float(POWERS.Missiles.range) and (-camera.global_basis.z).angle_to(to)<.62: found.append([to.length(),robot])
	if found.is_empty():
		for beast in player.get_node("Firearms").prey():
			var off: Vector3 = beast[1]-camera.global_position
			if off.length()<float(POWERS.Missiles.range) and (-camera.global_basis.z).angle_to(off)<.16: found.append([off.length(),beast[0]])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0]<b[0])
	return found.map(func(entry: Array) -> Node: return entry[1])

static func _gone(target: Node3D) -> bool: return target.dying if target.has_method("take_hit") else (target as CollisionObject3D).collision_layer==0
static func _middle(target: Node3D) -> Vector3: return target.chest() if target.has_method("chest") else target.global_position+Vector3.UP*(.38 if target is CharacterBody3D else 0.0)

func _launch(delta: float) -> void:
	if _salvo.is_empty(): return
	for index in range(_salvo.size()-1,-1,-1):
		_salvo[index] -= delta
		if _salvo[index]>0.0: continue
		_salvo.remove_at(index)
		if not suit.armed(): continue
		var targets := _targets()
		var number := 3-_salvo.size()
		var side := 1.0 if number%2==0 else -1.0
		var aim := -(player.camera as Camera3D).global_basis.z.normalized()
		var guns := player.get_node("Firearms")
		var entry := _take_missile()
		entry.target = targets[number%targets.size()] if not targets.is_empty() else null
		entry.goal = guns.trace(guns.aim_ray(0.0),float(POWERS.Missiles.range)).end
		entry.velocity = (Vector3.UP*.75+player.global_basis.x*side*.40+aim*.75).normalized()*9.0
		entry.left = 4.0;entry.live = true
		entry.node.global_position = _shoulder(side)
		entry.node.visible = true;entry.trail.global_position = entry.node.global_position;entry.trail.emitting = false
		player.call("play_world_sfx",CONTACT.pick("thruster"),-5.0)
		var effects := _effects()
		if effects!=null: effects.flare_light(entry.node.global_position,Color(1,.7,.4),2.4,.12)

func _take_missile() -> Dictionary:
	for entry in _missiles:
		if not entry.live: return entry
	var entry := _new_missile()
	_missiles.append(entry)
	return entry

func _new_missile() -> Dictionary:
	var kit := preload("res://scripts/combat_effects.gd")
	var node := MeshInstance3D.new()
	node.mesh = kit._missile_mesh();node.top_level = true;node.scale = Vector3.ONE*.7
	var fire := MeshInstance3D.new();var quad := QuadMesh.new();quad.size = Vector2.ONE*.62
	fire.mesh = quad;fire.material_override = kit._halo_material();fire.position.z = .34;node.add_child(fire);kit._tail_fire(node,1.0)
	add_child(node)
	var trail: CPUParticles3D = _effects()._cloud(kit.SMOKE,false,.22,24,.80,[Color(.55,.52,.50,.7),Color(.55,.54,.53,.5),Color(.60,.60,.60,.3),Color(.7,.7,.7,.2)],Vector2(.5,2.6),kit.fire_paint(0.0,1.0,1.4))
	trail.one_shot = false;trail.explosiveness = 0.0;trail.emitting = false
	return {"node":node,"trail":trail,"live":false}

func _fly_missiles(delta: float) -> void:
	for entry in _missiles:
		if not entry.live: continue
		var node := entry.node as Node3D
		var from := node.global_position
		entry.left -= delta
		var goal: Vector3 = entry.goal
		if is_instance_valid(entry.target) and not _gone(entry.target): goal = _middle(entry.target)
		var way: Vector3 = entry.velocity.normalized()
		var to := (goal-from).normalized()
		var angle := way.angle_to(to)
		if angle>.001: way = way.slerp(to,minf(1.0,(2.2+maxf(0.0,4.0-float(entry.left))*5.0)*delta/angle)).normalized()
		entry.velocity = way*minf(34.0,entry.velocity.length()+42.0*delta)
		var next: Vector3 = from+entry.velocity*delta
		var query := PhysicsRayQueryParameters3D.create(from,next,3,[player.get_rid()])
		query.collide_with_areas = true
		var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
		var effects := _effects()
		var wet: Dictionary = effects.surfaces.water_entry(from,next) if effects!=null and effects.surfaces!=null and next.y<1.2 else {}
		if hit.is_empty() and wet.is_empty() and entry.left>0.0 and from.distance_to(goal)>.7:
			node.global_position = next
			node.global_basis = Basis.looking_at(way,Vector3.UP if absf(way.y)<.98 else Vector3.RIGHT).scaled(Vector3.ONE*.7)
			entry.trail.global_position = next-way*.25
			entry.trail.emitting = entry.left<3.88   # clear of the shoulders first
			continue
		entry.live = false
		node.visible = false;entry.trail.emitting = false
		var at: Vector3 = hit.position if not hit.is_empty() else (wet.position if not wet.is_empty() else from)
		if effects!=null:
			_plasma({"end":at,"hit":hit if wet.is_empty() else {},"wet":not wet.is_empty()},1.35)
			effects.explosion(at,.75)
		player.call("play_world_sfx",CONTACT.pick("explosion"),-3.0,at)
		var struck: Node = hit.get("collider") as Node if not hit.is_empty() else null
		if struck==null and is_instance_valid(entry.target) and not _gone(entry.target) and _middle(entry.target).distance_to(at)<1.5: struck = entry.target
		var data: Dictionary = POWERS.Missiles
		if struck!=null: strike(struck,float(data.damage),at,hit.get("normal",Vector3.UP))
		if wet.is_empty(): _burst(at,float(data.splash),float(data.damage),struck)
