extends Node3D
## NOVA, at the survivor's side from the first minute. Keeps to the edge of the
## view, looks at what matters, talks with face and body, cheers, hides behind
## the survivor in a fight, closes a clear shell to dive, and folds into the bag
## when asked. Shooting comes back with its story chapter; the rest is always on.
const VISUAL := preload("res://scripts/nova_visual.gd")
const ITEM := "Nova"
const CHEERS := ["Well done!","We did it!","That was brave."]           ## voice: NOVA
const HOPS := ["Out again. The air is nice.","Hello. What did I miss?"] ## voice: NOVA
const STOWED := "I will be quiet in here. Call me when you need me."     ## voice: NOVA
var player: CharacterBody3D
var director: Node
var carried := false           # folded up in the bag; the bag holds one "Nova"
var visual: Node3D
var _age := 0.0
var _wait := 0.0               # until the next shot
var _blink := 2.0
var _cheer := 0.0
var _won := -1
var _said := 0.0               # rest between spontaneous words
var _size := 0.0               # 0 folded, 1 full
var _dive := 0.0
var _alarm := 0.0
var _speed := Vector3.ZERO
var _tick := 0.0
var _focus: Node3D
var _wall := false
var _light: OmniLight3D
var _health := 100.0
var _look := Vector2.ZERO
var _mouth := 0.0

func _ready() -> void:
	name = "Nova";top_level = true
	visual = VISUAL.new();add_child(visual)
	_light = OmniLight3D.new();_light.name = "NovaLight";_light.light_color = Color(.55,.82,1.0);_light.omni_range = 4.2;_light.omni_attenuation = 1.4
	_light.shadow_enabled = false;_light.light_specular = .2;_light.position = Vector3(0,-.18,0);_light.visible = false;add_child(_light)
	Inventory.pickup_received.connect(func(_item: String,_amount: int): _cheer = maxf(_cheer,.7))
	_health = Stats.health
	global_position = player.global_position+Vector3(-.9,1.5,-.6)

# ------------------------------------------------------ battery and damage
## The sun keeps her full: without any light she lasts for thirty days of the
## game. Only hits in a fight break her voice, and only after a lot of them. He
## mends her with parts that every beaten robot and the sea give.
const DARK_DAYS := 30.0
const PARTS := {"Metal":2,"Wire":1,"Robot Scrap":2}
const HIT_SHARE := .30               # how often a blow at him reaches her too
var charge := 1.0
var strain := 0.0                    # 1 = broken, she cannot speak
var _spark := 0.0
var _low_told := false
func mute() -> bool: return strain>=1.0 or charge<=.0
func care() -> Dictionary: return {"charge":charge,"strain":strain}
func need() -> String:
	if strain<1.0: return "NOVA IS EMPTY · tap CHARGE NOVA (1 Battery) or wait for the sun"
	var parts := PackedStringArray();for item in PARTS: parts.append("%s %d/%d"%[item,mini(Inventory.total(item),PARTS[item]),PARTS[item]])
	return "NOVA IS DAMAGED · "+", ".join(parts)+" · tap REPAIR NOVA. Beaten robots leave scrap; Wire is made in CRAFT."
## A blow of a machine landed near her.
func struck(damage: float) -> void:
	if not present() or strain>=1.0 or randf()>HIT_SHARE: return
	strain = minf(1.0,strain+clampf(damage,2.0,40.0)*.012)
	_alarm = 1.0
	if strain>=1.0: _broke()
func _broke() -> void:
	_spark = 0.0;_cheer = 0.0
	if hud()!=null and hud().voices.who=="NOVA": hud().voices.stop()
	player.call("_hud_toast","NOVA IS DAMAGED · SHE CANNOT SPEAK",4.0);player.call("_queue_save")
## He mends or charges her. Returns what to show.
func mend() -> String:
	if strain>=1.0:
		for item in PARTS: if not Inventory.has(item,PARTS[item]): return need()
		for item in PARTS: Inventory.remove(item,PARTS[item])
		strain = 0.0;charge = maxf(charge,.5);player.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick("metal"),-4.0,global_position)
		_welcome();return "NOVA IS REPAIRED"
	if not Inventory.has("Battery",1): return need()
	Inventory.remove("Battery",1);charge = 1.0;_low_told = false;_welcome();return "NOVA · BATTERY 100%"
func _welcome() -> void:
	_cheer = 2.0;player.call("_queue_save")
	if hud()!=null: hud().say("NOVA","என் குரல் திரும்ப வந்துடுச்சு! தேங்க்ஸ் கேப்டன்." if preload("res://scripts/nova_tamil.gd").lately else "My voice is back! Thank you, captain.",0.0,true)
func _live_on(delta: float) -> void:
	var day: float = maxf(120.0,float(GameSettings.day_minutes)*60.0)
	if _sunny(): charge = minf(1.0,charge+delta/90.0)
	else: charge = maxf(0.0,charge-delta/(day*DARK_DAYS))
	if strain<1.0: strain = maxf(0.0,strain-delta/900.0)    # small dents she mends herself
	if charge<.10 and not _low_told: _low_told = true;_nova("My battery is low. A little sun, and I am fine.")
	elif charge>.3: _low_told = false
func _sunny() -> bool: return not carried and not player.is_swimming and not _dark() and player.global_position.y>-2.0

func present() -> bool: return visible and _size>.5
func hud() -> Node: return player.get_node_or_null("CanvasLayer/CombatHUD")
func _nova(text: String) -> void:
	if hud()!=null and _said<=0.0 and not hud().talking(): hud().say("NOVA",text);_said = 40.0

## Loud joy: a boss is down, a chapter is done.
func celebrate(seconds: float = 3.0) -> void:
	if _cheer<1.5 and seconds>2.0: _nova(CHEERS[randi()%CHEERS.size()])
	_cheer = maxf(_cheer,seconds)

# ---------------------------------------------------------------- the bag
## Returns why not, or "" when it worked.
func stow() -> String:
	if carried: return ""
	if not Inventory.can_store(ITEM,1): return "Your bag is full. Free one place and I fold up."
	Inventory.add(ITEM,1);carried = true;player.call("_queue_save");return ""
func let_out() -> void:
	if not carried and not Inventory.has(ITEM,1): return
	if Inventory.has(ITEM,1): Inventory.remove(ITEM,Inventory.carried(ITEM))
	carried = false;global_position = player.global_position+Vector3.UP*1.1-player.global_basis.z*.5
	_said = 0.0;_cheer = 1.2;_nova(HOPS[randi()%HOPS.size()]);player.call("_queue_save")

## One robot, one place: whatever happened to the item, NOVA is never lost or doubled.
func _settle() -> void:
	if carried and not Inventory.has(ITEM,1): carried = false
	elif not carried and Inventory.has(ITEM,1): Inventory.remove(ITEM,Inventory.carried(ITEM))

func save_state() -> Dictionary: return {"carried":carried,"charge":charge,"strain":strain}
func restore_state(data: Variant) -> void:
	carried = data is Dictionary and data.get("carried",false)==true and Inventory.has(ITEM,1)
	if data is Dictionary:
		for key in ["charge","strain"]: if (data.get(key) is float or data.get(key) is int) and is_finite(float(data[key])): set(key,clampf(float(data[key]),0.0,1.0))
	_size = 0.0 if carried else 1.0
	_settle()

# ----------------------------------------------------------------- flying
func _process(delta: float) -> void:
	if not is_instance_valid(player): return
	_age += delta;_said = maxf(0.0,_said-delta);_cheer = maxf(0.0,_cheer-delta)
	_tick -= delta
	if _tick<=0.0: _tick = .25;_think();_live_on(.25)
	_size = move_toward(_size,0.0 if carried or is_instance_valid(player.boat_vehicle) and player.is_swimming else 1.0,delta*2.4)
	visible = _size>.02 and Stats.health>0.0
	if not visible: _light.visible = false;return
	visual.scale = Vector3.ONE*lerpf(.05,.92,smoothstep(0,1,_size))
	var goal := _place()
	var far := global_position.distance_to(goal)
	if far>14.0: global_position = goal;_speed = Vector3.ZERO
	var before := global_position
	global_position = global_position.lerp(goal,1.0-exp(-(5.0 if far<4.0 else 8.0)*delta))
	_speed = _speed.lerp((global_position-before)/maxf(delta,.001),1.0-exp(-8.0*delta))
	_pose(delta)
	_face(delta)
	_shoot(delta)
	if strain>=1.0:
		_spark -= delta
		if _spark<=0.0:
			_spark = randf_range(.7,2.4)
			if director.effects!=null: director.effects.sparks(global_position+Vector3(randf_range(-.08,.08),.05,0),Vector3.UP,5,Color(.6,.85,1))

## Four times a second: what to look at, is there danger, does a wall stand between.
func _think() -> void:
	_settle()
	var story := player.get_node("SurvivalProgression");var won := int(story.level)
	for event in story.events:
		if str(event).begins_with("titan:"): won += 100
	# A finished chapter or a fallen giant: dance, but let the story do the talking.
	if won>_won and _won>=0: _cheer = maxf(_cheer,2.4 if won-_won<100 else 4.0)
	if player.restoration_complete: _won = won
	_focus = null;var best := 26.0
	for robot in director.robots():
		var away: float = robot.global_position.distance_to(player.global_position)
		if away<best: best = away;_focus = robot
	if _focus==null and player.get("aim_valid")==true and is_instance_valid(player.get("aim_collider")) and float(player.get("aim_distance"))<6.0:
		_focus = player.get("aim_collider") as Node3D
		if _focus!=null and not (_focus.has_meta("lens") or _focus.is_in_group("huntable_animal") or _focus.is_in_group("story_prop")): _focus = null
	var ray := PhysicsRayQueryParameters3D.create(player.cam_pivot.global_position,_goal(),1,[player.get_rid()])
	_wall = not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	_light.visible = GameSettings.profile_index() in [0,2,3,4] and not GameSettings.low_memory_device() and visible and _dark()

func _dark() -> bool:
	if player.is_swimming: return true
	var sky := get_tree().current_scene.get_node_or_null("Sky3D") if get_tree().current_scene!=null else null
	if sky==null: return false
	var hour := float(sky.get("current_time"));return hour>18.6 or hour<5.6
func _danger() -> bool: return director.fighting()

## Left of the view, clear of the aim, the hands and the right-hand buttons.
func _goal() -> Vector3:
	var first: bool = int(player.cam_mode)==0
	var spot := Vector3(-1.18,1.78,-1.95) if first else Vector3(-.95,1.72,-.25)
	if _alarm>.5: spot = Vector3(-.80,1.72,-1.15) if first else Vector3(-.42,1.45,.62)
	elif hud()!=null and hud().mouth("NOVA")>0.0 and first: spot = Vector3(-.92,1.70,-1.75)
	elif not first and Vector2(player.velocity.x,player.velocity.z).length()>3.0: spot = Vector3(-1.0,1.65,.35)
	if player.get_node("SurvivalEquipment").aiming: spot = Vector3(-1.25,1.55,-.4) if first else Vector3(-.95,1.5,.3)
	if player.is_swimming: spot += Vector3(0,-.55,0)
	return player.global_position+player.global_basis*spot
func _place() -> Vector3:
	var goal := _goal()
	if _wall: goal = player.cam_pivot.global_position.lerp(goal,.38)
	if mute(): goal += Vector3(sin(_age*5.0)*.03,-.38,0)   # hurt: she hangs low
	return goal+Vector3(sin(_age*.9)*.035,sin(_age*1.8)*.045+maxf(0.0,sin(_age*9.0))*.10*minf(1.0,_cheer),cos(_age*.7)*.03)

func _pose(delta: float) -> void:
	var camera := player.camera as Camera3D
	var talk: float = hud().mouth("NOVA") if hud()!=null else 0.0
	_mouth = lerpf(_mouth,talk,1.0-exp(-22.0*delta))
	# Talks to the survivor, otherwise watches what they watch.
	var at: Vector3 = global_position-player.global_basis.z*4.0
	var chatting: bool = hud()!=null and hud().talking()
	if is_instance_valid(_focus): at = _focus.chest() if _focus.has_method("chest") else _focus.global_position+Vector3.UP*.4
	elif chatting or _cheer>.3 or fmod(_age,19.0)<3.2:
		at = camera.global_position if int(player.cam_mode)==0 else player.global_position+Vector3.UP*1.6
	var to := at-global_position
	if to.length()>.05:
		var yaw := atan2(-to.x,-to.z);var pitch := clampf(atan2(to.y,Vector2(to.x,to.z).length()),-.6,.6)
		var off := angle_difference(rotation.y,yaw)
		_look = _look.lerp(Vector2(clampf(-off*1.6,-1,1),clampf((pitch-visual.rotation.x)*1.5,-1,1)),1.0-exp(-9.0*delta))
		rotation.y += off*(1.0-exp(-5.5*delta))
		visual.rotation.x = lerpf(visual.rotation.x,pitch-.10*_mouth,1.0-exp(-6.0*delta))
	var local := global_basis.inverse()*_speed
	var lean := clampf(-local.x*.10,-.45,.45)+sin(_age*7.0)*.10*_mouth
	if _cheer>1.5: visual.rotation.y = wrapf(visual.rotation.y+delta*7.0,-PI,PI)
	else: visual.rotation.y = lerp_angle(visual.rotation.y,0.0,1.0-exp(-7.0*delta))
	visual.rotation.z = lerpf(visual.rotation.z,lean,1.0-exp(-7.0*delta))
	for index in 2:
		var side := -1.0 if index==0 else 1.0
		visual.fans[index].rotation.y += delta*side*(26.0 if _dive>.5 else 44.0)
		var up := minf(1.0,_cheer);var rest := Vector3(side*.120,-.118+sin(_age*2.1+index)*.006,-.070)
		var wave := Vector3(side*(.150+.02*_mouth),-.085+.055*_mouth*sin(_age*8.0+index*2.0),-.105)
		var raised := Vector3(side*.165,.045+sin(_age*13.0+index*PI)*.03,-.09)
		var covering := Vector3(side*.062,.055,-.165)      # hands before the eyes
		var pose := rest.lerp(wave,clampf(_mouth*2.0,0,1)).lerp(raised,up).lerp(covering,clampf(_alarm*1.2-.2,0,1)*(0.0 if _armed() else .75))
		visual.hands[index].position = visual.hands[index].position.lerp(pose,1.0-exp(-10.0*delta))
		visual.hands[index].rotation = Vector3(-.5+up*2.4,0,side*(.35+up*.5))
	_dive = move_toward(_dive,1.0 if player.is_swimming else 0.0,delta*2.2);visual.dive(smoothstep(0,1,_dive))
	if _light.visible: _light.light_energy = .55+.18*_mouth

func _face(delta: float) -> void:
	_alarm = move_toward(_alarm,1.0 if _danger() and _cheer<=0.0 else 0.0,delta*2.5)
	_blink -= delta
	if _blink<-.14: _blink = randf_range(1.6,5.2)
	if Stats.health<_health-6.0: _alarm = 1.0
	_health = Stats.health
	visual.mood("blink",sin(clampf(-_blink/.14,0,1)*PI))
	visual.mood("look",_look)
	visual.mood("talk",_mouth)
	visual.mood("alarm",_alarm)
	visual.mood("happy",1.0 if _cheer>.05 and _alarm<.5 else 0.0)
	visual.mood("sad",1.0 if (Stats.health<30.0 or mute()) and _alarm<.5 else 0.0)

# ---------------------------------------------------------------- fighting
## Its beam works again only after the repair chapter; it never needs care.
func _armed() -> bool: return director._reached("THE DROWNED ISLANDS")
func _shoot(delta: float) -> void:
	_wait -= delta
	if _wait>0.0 or carried or mute() or not is_instance_valid(_focus) or not _focus.is_in_group("robot") or _focus.get("watching")==true or not _armed() or player.is_swimming or director._blocked(): return
	_wait = 1.5
	var from: Vector3 = visual.body.global_transform*Vector3(0,-.09,-.15);var to: Vector3 = _focus.chest()
	if not player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1,[player.get_rid()])).is_empty(): return
	director.effects.tracer(from,to,Color(.25,.75,1,.9),.03,.09)
	_focus.take_hit(5.0,to,self)
