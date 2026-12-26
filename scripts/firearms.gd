extends Node
## Guns. Holding USE (E, or the left mouse button) fires the selected gun until
## it is empty; it then reloads by itself. RELOAD (R) tops it up early. Shots
## are instant rays from the reticle, with a little aim assist on touch screens.
const CONTACT := preload("res://scripts/contact_audio.gd")
const VISUAL := preload("res://scripts/weapon_visual.gd")
const HARM := preload("res://scripts/blast_harm.gd")
const GUNS := {
	"Salvage Pistol":{"damage":18.0,"wait":.24,"mag":12,"ammo":"Ammo Clip","reload":1.6,"hip":.016,"aim":.004,"kick":.55,"sound":"pistol","range":80.0,"mass":.008,"calibre":.0045,"speed":360.0},
	"Scrap Rifle":{"damage":19.0,"wait":.115,"mag":30,"ammo":"Ammo Clip","reload":2.2,"hip":.026,"aim":.007,"kick":.36,"sound":"rifle","range":110.0,"mass":.0079,"calibre":.0039,"speed":715.0},
	"Arc Cannon":{"damage":125.0,"wait":.95,"mag":5,"ammo":"Power Cell","reload":2.1,"hip":.008,"aim":.0,"kick":1.35,"sound":"arc","range":120.0,"splash":6.0},
}
const GRIP := {"Salvage Pistol":Vector3(.0,.005,-.045),"Scrap Rifle":Vector3(.0,.0,-.045),"Arc Cannon":Vector3(.0,.0,-.045)}
var player: CharacterBody3D
var loaded: Dictionary = {}
var spare: Dictionary = {}
var trigger := false
var cooldown := 0.0
var reload_left := 0.0
var reload_item := ""
var kick := 0.0
var bloom := 0.0
var shots := 0
var _reload_step := 0
var _aim_blend := 0.0
var _mouse_fire := false
var _wall := 0.0
var _voices: Array[AudioStreamPlayer] = []

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	for index in 3:
		var voice := AudioStreamPlayer.new()
		voice.volume_db = -7.0
		add_child(voice)
		_voices.append(voice)
	restore_state(Inventory.loaded_meta.get("firearms",{}))

func gun() -> String:
	var item := str(player.get("active_item"))
	return item if GUNS.has(item) and Inventory.has(item,1) else ""

func rounds(item: String) -> int: return int(loaded.get(item,0))
func magazine(item: String) -> int: return int(GUNS[item].mag) if GUNS.has(item) else 0
func reserve(item: String) -> int:
	return int(spare.get(item,0))+Inventory.total(str(GUNS[item].ammo))*magazine(item) if GUNS.has(item) else 0
func reloading() -> bool: return reload_left>0.0
func reload_fraction() -> float:
	return 1.0-reload_left/float(GUNS[reload_item].reload) if reloading() and GUNS.has(reload_item) else 0.0
func aiming() -> bool:
	var equipment := player.get_node_or_null("SurvivalEquipment")
	return equipment!=null and bool(equipment.aiming)

func blocked() -> bool:
	var army := player.get_node_or_null("RobotArmy")
	if army!=null and army.remote.driving!=null: return true
	var dodge := player.get_node_or_null("Dodge")
	if dodge!=null and dodge.rolling() and not str(player.get("active_item"))=="Power Sword": return true
	if get_tree().paused or GameSettings.is_open or Stats.health<=0.0 or not bool(player.restoration_complete): return true
	if player.build_mode or is_instance_valid(player.get("_editing")) or is_instance_valid(player.boat_vehicle) or player.is_swimming: return true
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud!=null and bool(hud.call("gameplay_input_blocked")): return true
	for busy in ["SurvivalServices","OceanSalvage","HuntingCargo","TreasureHunt","RaftDefense"]:
		var node := player.get_node_or_null(busy)
		if node!=null and node.has_method("busy") and bool(node.call("busy")): return true
	return is_instance_valid(player.get_node("HuntingCargo").held)

func caption() -> String:
	var item := gun()
	if item.is_empty(): return ""
	if player.is_swimming: return "NO FIRE"
	if reloading(): return "RELOADING"
	if rounds(item)<=0: return "RELOAD" if reserve(item)>0 else "NO AMMO"
	return "FIRE"

## Called for the USE press itself, so a press that opened a crate never fires.
func pull_trigger() -> void:
	var item := gun()
	if not item.is_empty() and player.is_swimming and not get_tree().paused:
		_play("dry",-12.0)
		player.call("_hud_toast","GUNS DO NOT FIRE IN WATER · USE THE HARPOON GUN",2.5)
		return
	if item.is_empty() or blocked(): return
	trigger = true
	if rounds(item)<=0 and not reloading(): _empty(item)

func _empty(item: String) -> void:
	if reserve(item)>0: start_reload()
	else:
		trigger = false
		_play("dry",-12.0)
		player.call("_hud_toast","NO AMMO · CRAFT %s"%("AMMO CLIPS FROM METAL" if str(GUNS[item].ammo)=="Ammo Clip" else "POWER CELLS"),2.5)

func can_reload() -> bool:
	var item := gun()
	return not item.is_empty() and not reloading() and rounds(item)<magazine(item) and reserve(item)>0 and not blocked()

func start_reload() -> bool:
	if not can_reload(): return false
	reload_item = gun()
	reload_left = float(GUNS[reload_item].reload)
	_reload_step = 0
	return true

func _finish_reload() -> void:
	var item := reload_item
	var pool := rounds(item)+int(spare.get(item,0))
	if pool<magazine(item) and Inventory.try_exchange({str(GUNS[item].ammo):1},{}): pool += magazine(item)
	loaded[item] = mini(magazine(item),pool)
	spare[item] = maxi(0,pool-int(loaded[item]))
	reload_left = 0.0
	player.call("_queue_save")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_R and not gun().is_empty(): start_reload()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.device!=-1:
		_mouse_fire = event.pressed and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED
		if _mouse_fire: pull_trigger()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		trigger = false;_mouse_fire = false

func _physics_process(delta: float) -> void:
	cooldown = maxf(0.0,cooldown-delta)
	kick = lerpf(kick,0.0,1.0-exp(-13.0*delta))
	bloom = maxf(0.0,bloom-delta*2.6)
	var item := gun()
	_aim_blend = move_toward(_aim_blend,1.0 if aiming() and not item.is_empty() else 0.0,delta*7.0)
	var near_wall := 0.0
	if not item.is_empty():
		var length := .75 if item=="Salvage Pistol" else 1.20
		var eye: Vector3 = player.cam_pivot.global_position
		var ahead: Vector3 = -(player.camera as Camera3D).global_basis.z
		var probe := PhysicsRayQueryParameters3D.create(eye,eye+ahead*length,1,[player.get_rid()])
		var stop := player.get_world_3d().direct_space_state.intersect_ray(probe)
		if not stop.is_empty(): near_wall = clampf(1.25-eye.distance_to(stop.position)/length,0,1)
	_wall = lerpf(_wall,near_wall,1.0-exp(-14.0*delta))
	if reloading():
		if item!=reload_item or blocked(): reload_left = 0.0
		else:
			reload_left -= delta
			var t := reload_fraction()
			for step in [[.12,"reload_out"],[.62,"reload_in"],[.84,"rack"]]:
				var index := [.12,.62,.84].find(step[0])
				if _reload_step==index and t>=float(step[0]): _reload_step += 1;_play(step[1],-10.0)
			if reload_left<=0.0: _finish_reload()
	if not (Input.is_action_pressed("interact") or _mouse_fire): trigger = false
	if trigger and not item.is_empty() and not blocked() and cooldown<=0.0 and not reloading():
		if rounds(item)>0: fire()
		else: _empty(item)
	if _spent and cooldown<=0.0:
		_spent = false
		if not item.is_empty() and rounds(item)<=0 and reserve(item)>0: start_reload()
	_pose_parts(item)

func _play(bank: String, level: float) -> void:
	# A free voice, or the one nearest its end: echoes ring on over quick fire.
	var voice: Node = _voices[0]
	for one in _voices:
		if not one.playing: voice = one;break
		if one.get_playback_position()>voice.get_playback_position(): voice = one
	voice.stream = CONTACT.pick(bank)
	voice.volume_db = level
	voice.pitch_scale = randf_range(.96,1.04)
	voice.play()

# -------------------------------------------------------------------- shot
func aim_ray(spread: float = 0.0) -> Dictionary:
	var camera := player.camera as Camera3D
	var screen := camera.get_viewport().get_visible_rect().size*.5
	var reticle := player.get_node_or_null("CanvasLayer/Crosshair")
	if reticle!=null: screen.y += float(reticle.get("aim_vertical_offset"))
	var from := camera.project_ray_origin(screen)
	var forward := camera.project_ray_normal(screen)
	var best := .05 if bool(player.call("_mobile_ui_active")) else .022
	var assisted := forward
	# Far animals and birds are a few pixels wide on a phone: a little help too.
	var gentle := best*.55
	for beast in prey():
		var off: Vector3 = beast[1]-from
		if off.length()<3.0 or off.length()>220.0: continue
		var miss := forward.angle_to(off)-atan(float(beast[2])/off.length())
		if miss<gentle and miss>0.0:
			gentle = miss
			assisted = forward.slerp(off.normalized(),clampf(miss/maxf(forward.angle_to(off),.001)+.35,0,1))
	for robot in get_tree().get_nodes_in_group("robot"):
		if robot.dying: continue
		var to: Vector3 = robot.chest()-from
		if to.length()<1.0 or to.length()>75.0: continue
		var angle := forward.angle_to(to)-atan(.45/to.length())
		if angle<best and angle>0.0:
			best = angle
			# Bend only as far as the edge of the machine, so aiming still matters.
			assisted = forward.slerp(to.normalized(),clampf(angle/maxf(forward.angle_to(to),.001)+.20,0,1))
	forward = assisted
	if spread>0.0:
		forward = (forward+camera.global_basis.x*randfn(0,spread)+camera.global_basis.y*randfn(0,spread)).normalized()
	return {"from":from,"direction":forward}

## Living targets on land and in the air: [node, middle, half width].
func prey() -> Array:
	var found := []
	for beast in get_tree().get_nodes_in_group("huntable_animal"):
		if beast is CollisionObject3D and beast.collision_layer!=0 and beast.is_visible_in_tree(): found.append([beast,beast.global_position+Vector3.UP*.38,.35])
	for bird in get_tree().get_nodes_in_group("huntable_bird"):
		if bird is CollisionObject3D and bird.collision_layer!=0 and bird.is_visible_in_tree(): found.append([bird,bird.global_position,.38])
	return found

## Areas that only mark a place (pickups, zones) never stop a shot.
static func solid(collider: Object) -> bool:
	if not collider is Area3D: return true
	var node := collider as Node
	while node!=null:
		if node.is_in_group("huntable_bird") or node.has_method("take_hit") or node.has_method("take_power") or node.has_method("take_damage") \
			or node.has_method("take_projectile_damage") or node.has_method("shake_tree") or node.has_method("take_blast"): return true
		if node.is_in_group("island") or node.is_in_group("raft"): return false
		node = node.get_parent()
	return false

func muzzle() -> Node3D:
	var holder: Node = player.get("_hand_item")
	if int(player.cam_mode)!=0: holder = player.get_node("SurvivalAction").get("_held")
	return holder.find_child("Muzzle",true,false) as Node3D if is_instance_valid(holder) else null

## Follows an aim ray to what it really meets: range, bodies and walls. The
## suit's powers use the same rule.
func trace(ray: Dictionary, reach: float) -> Dictionary:
	var from: Vector3 = ray.from
	var direction: Vector3 = ray.direction
	# In third person start past the survivor, so nothing behind them is hit.
	if int(player.cam_mode)!=0: from += direction*maxf(0.0,(player.global_position-from).dot(direction))
	var query := PhysicsRayQueryParameters3D.create(from,from+direction*reach,3,[player.get_rid()])
	query.collide_with_areas = true
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	for unused in 6:
		if hit.is_empty() or solid(hit.collider): break
		query.exclude = query.exclude+[hit.rid]
		hit = player.get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = hit.position if not hit.is_empty() else from+direction*reach
	# The reticle can see past a corner the barrel is behind. Test the bullet's
	# own path too, from the survivor's chest, so nothing is shot through walls.
	var chest := player.global_position+Vector3.UP*.45
	var path := PhysicsRayQueryParameters3D.create(chest,chest.lerp(end,.985),1,[player.get_rid()])
	var wall := player.get_world_3d().direct_space_state.intersect_ray(path)
	if not wall.is_empty(): hit = wall;end = wall.position
	return {"hit":hit,"end":end,"chest":chest}

## A bullet slows in the air: full strength near, weaker toward its range.
static func reach_left(distance: float, reach: float) -> float:
	return lerpf(1.0,.42,smoothstep(reach*.25,reach,distance))

var _spent := false      # the last round has just gone: a fresh magazine follows by itself
func fire() -> bool:
	var item := gun()
	if item.is_empty() or rounds(item)<=0 or cooldown>0.0: return false
	var data: Dictionary = GUNS[item]
	loaded[item] = rounds(item)-1
	cooldown = float(data.wait)
	shots += 1
	_spent = rounds(item)<=0
	kick = minf(1.6,kick+float(data.kick))
	bloom = minf(1.0,bloom+.16)
	# A steady first shot goes exactly where the reticle is; only fast fire strays.
	var spread := lerpf(float(data.hip),float(data.aim),_aim_blend)*maxf(0.0,bloom-.17)*1.4
	var ray := aim_ray(spread)
	var shot := trace(ray,float(data.range))
	var hit: Dictionary = shot.hit
	var end: Vector3 = shot.end
	var chest: Vector3 = shot.chest
	var director := player.get_node_or_null("RobotDirector")
	var effects: Node = director.effects if director!=null else null
	var damage := float(data.damage)
	if data.has("mass"): damage *= reach_left(chest.distance_to(end),float(data.range))
	# A plasma ball that just misses a body goes off beside it.
	var beside := Vector3.INF
	if data.has("splash"):
		beside = HARM.passes(player,chest,end,hit.get("collider") as Node if not hit.is_empty() else null)
		if beside.is_finite(): hit = {};end = beside
	var in_water := false
	# Water between the gun and the target: drag eats the bullet's energy.
	var surfaces: Node = effects.surfaces if is_instance_valid(effects) else null
	if surfaces!=null:
		var wet: Dictionary = surfaces.water_entry(chest,end)
		if not wet.is_empty():
			var travel := (end-chest).normalized()
			if data.has("mass"):
				var deep: float = surfaces.bullet(wet.position,travel,data.mass,data.calibre,data.speed)
				var swum: float = wet.position.distance_to(end)
				var left: float = surfaces.speed_left(swum,surfaces.drag_length(data.mass,data.calibre))
				damage *= left*left      # damage follows kinetic energy
				if swum>deep: hit = {};end = wet.position+travel*deep
			else:
				# The arc earths itself at the surface.
				effects.plasma().burst("water",{},wet.position,2.0)
				hit = {};end = wet.position;in_water = true
	var sight := (player.camera as Camera3D).global_position
	preload("res://scripts/fruit_crown.gd").strike(get_tree(),sight,end,(end-sight).normalized()*1.8,.045)
	var tip := muzzle()
	var barrel := tip.global_position if tip!=null else player.global_position+Vector3.UP*.4
	var blue := item=="Arc Cannon"
	if is_instance_valid(effects):
		if tip!=null: effects.muzzle(tip,Color(.4,.85,1,.95) if blue else Color(1,.88,.66,1),1.7 if blue else (1.0 if item=="Salvage Pistol" else 1.25))
		if blue:
			effects.tracer(barrel,end,Color(.35,.85,1,.95),.10,.20)
			effects.tracer(barrel,end,Color(1,1,1,.95),.035,.12)
			if tip!=null: effects.flare_light(tip.global_position,Color(.4,.8,1),3.0,.16)
		elif shots%2==0 or item=="Salvage Pistol": effects.tracer(barrel,end,Color(1,.86,.5,.7),.028,.05)
	if is_instance_valid(effects) and tip!=null and not blue:
		var port := (tip.get_parent() as Node3D).global_transform
		effects.eject(Transform3D(port.basis,port*Vector3(.02,.08,-.05)),player.velocity)
	_play(str(data.sound),-6.0 if not blue else -3.0)
	if not hit.is_empty(): _strike(hit,damage,effects,(end-chest).normalized(),data)
	if beside.is_finite() and not in_water and is_instance_valid(effects): effects.plasma().burst("flesh",{},end,1.6);effects.explosion(end,.8)
	if data.has("splash") and not in_water: _splash(end,float(data.splash),float(data.damage),hit.get("collider") as Node if not hit.is_empty() else null,effects)
	player.cam_pivot.rotation.x = clampf(player.cam_pivot.rotation.x+float(data.kick)*lerpf(.012,.007,_aim_blend),-float(player.call("_look_pitch_limit")),1.4)
	player.rotation.y += randf_range(-1,1)*float(data.kick)*.004
	if director!=null and director.has_method("noise"): director.noise()
	return true

func _strike(hit: Dictionary, damage: float, effects: Node, travel: Vector3, data: Dictionary) -> void:
	var target := hit.collider as Node
	var at: Vector3 = hit.position
	if not data.has("mass") and is_instance_valid(effects) and effects.surfaces!=null:
		var blast: Node = effects.plasma()
		blast.burst(blast.surface(hit,self),hit,at,2.0)
		await get_tree().create_timer(.07,false,true).timeout      # the blast is seen first
		if not is_inside_tree() or not is_instance_valid(target): return
	var metal := target!=null and target.has_method("take_hit")
	if metal: target.call("take_hit",damage,at,player)
	elif target!=null and target.is_in_group("huntable_bird"):
		target.get_meta("flock").call("hit_bird",int(target.get_meta("bird_index")))
	elif target!=null:
		while target!=null and not target.has_method("take_damage") and not target.has_method("take_projectile_damage"): target = target.get_parent()
		if target!=null: target.call("take_projectile_damage" if target.has_method("take_projectile_damage") else "take_damage",damage,player)
	var trunk := hit.collider as Node
	while trunk!=null and not trunk.has_method("shake_tree"): trunk = trunk.get_parent()
	if trunk!=null and trunk.call("shake_tree",damage,player.global_position,at,"bullet" if data.has("mass") else "plasma"):
		if is_instance_valid(effects):
			effects.surfaces.wood(at,hit.normal,.5*float(data.get("mass",.05))*pow(float(data.get("speed",300.0)),2.0))
			if not data.has("mass"): effects.scorch(at,hit.normal,hit.collider,clampf(damage/16.0,.5,1.4))
			if trunk.has_method("crown_point"): effects.surfaces.leaves(trunk.call("crown_point"),clampi(roundi(damage*.35),1,8),Color(.22,.38,.14),1.1)
		return
	var stone := breakable(hit.collider)
	if stone!=null and is_instance_valid(effects):
		if data.has("mass"): effects.sparks(at,hit.normal,4,Color(1,.8,.5))
		stone.call("take_blast",damage*(.30 if data.has("mass") else 1.6),at,player.global_position,effects)
		return
	if is_instance_valid(effects) and effects.surfaces!=null and _is_sand(hit):
		if not data.has("mass"):
			return   # plasma_blast.gd has dug the crater; a bullet only leaves a mark
		effects.surfaces.sand(at,(hit.normal as Vector3-travel*.25).normalized(),.5*float(data.get("mass",.05))*pow(float(data.get("speed",300.0)),2.0))
		return
	if is_instance_valid(effects): effects.sparks(at,hit.normal,10 if metal else 5,Color.WHITE if metal else Color(.8,.7,.55))
	if is_instance_valid(effects) and not metal: effects.scorch(at,hit.normal,hit.collider)

static func breakable(collider: Object) -> Node:
	var node := collider as Node
	while node!=null and not node.has_method("take_blast"): node = node.get_parent()
	return node

## Open island ground that faces up: beach, soil and dunes. Never the sky, a
## bird, a stone or anything that merely belongs to an island.
func _is_sand(hit: Dictionary) -> bool:
	if hit.is_empty() or (hit.normal as Vector3).y<.72 or not hit.collider is StaticBody3D: return false
	var node := hit.collider as Node
	if node.has_method("take_blast") or node.name=="MountainCollision" or str(node.get_meta("surface",""))=="stone": return false
	while node!=null:
		if node.is_in_group("wild_plant") or node.is_in_group("biome_resource") or node.name.begins_with("Palm") \
			or node.is_in_group("homestead") or node.is_in_group("build_surface") or node.is_in_group("plant") or node.is_in_group("huntable_animal"): return false
		if node.is_in_group("island"): return true
		node = node.get_parent()
	return false

func _splash(at: Vector3, radius: float, damage: float, direct: Node, effects: Node) -> void:
	if is_instance_valid(effects): effects.ring(at,.2,radius,.3,Color(.3,.8,1,.8))
	await get_tree().create_timer(.07,false,true).timeout      # the blast is seen first
	if is_inside_tree(): HARM.apply(player,at,radius,damage,direct if is_instance_valid(direct) else null)

# -------------------------------------------------------------------- pose
## Extra motion for the held gun: recoil, aiming down the sights, reload tilt.
func view_position() -> Vector3:
	var item := gun()
	if item.is_empty(): return Vector3.ZERO
	var hold := reload_hold()
	var sight: Vector3 = {"Salvage Pistol":Vector3(-.18,.170,.02),"Scrap Rifle":Vector3(-.18,.125,.10),"Arc Cannon":Vector3(-.13,.100,.06)}.get(item,Vector3.ZERO)
	var lift: Vector3 = {"Salvage Pistol":Vector3(-.10,.13,-.06),"Scrap Rifle":Vector3(-.10,.12,-.10),"Arc Cannon":Vector3(-.08,.12,-.12)}.get(item,Vector3.ZERO)
	return sight*smoothstep(0,1,_aim_blend)*(1.0-hold)*(1.0-_wall)+Vector3(-.02,-.05,.16)*_wall+lift*hold+Vector3(0,.022,0)*_beat(SEAT,.07)+Vector3(0,0,.030)*_beat(RACK,.08)+Vector3(0,.012,.055)*kick

func view_rotation() -> Vector3:
	var hold := reload_hold()
	# Close to a wall the barrel swings up instead of poking through it.
	return Vector3(kick*.10+hold*.42+_beat(SEAT,.07)*.10+_beat(RACK,.08)*.12+_wall*.95*(1.0-hold),hold*.22,-hold*.42)

# ------------------------------------------------------------------ reload
## The whole change in one time line, 0 to 1: the hand takes the empty magazine,
## pulls it out and lets it fall, brings a full one from the belt, pushes it
## home and works the slide.
const TAKE := .10
const FALLS := .22
const FRESH := .42
const SEAT := .62
const RACK := .82
const BELT := Vector3(-.17,-.36,.20)
var _dropped := false
func reload_hold() -> float:
	var t := reload_fraction()
	return smoothstep(0.0,.12,t)*(1.0-smoothstep(.89,1.0,t)) if reloading() else 0.0
func _beat(when: float, wide: float) -> float:
	return maxf(0.0,1.0-absf(reload_fraction()-when)/wide) if reloading() else 0.0
## How far the magazine is from its place in the gun.
func magazine_off() -> Vector3:
	var t := reload_fraction()
	if not reloading() or t<TAKE or t>=SEAT: return Vector3.ZERO
	if t<FALLS: return Vector3(-.01,-.20,.02)*pow((t-TAKE)/(FALLS-TAKE),2.0)
	if t<FRESH: return BELT
	var s := (t-FRESH)/(SEAT-FRESH)
	return BELT.lerp(Vector3(-.01,-.16,.02),smoothstep(0,.62,s)) if s<.62 else Vector3(-.01,-.16,.02)*(1.0-smoothstep(.62,1.0,s))
## Where the left hand works, in the space of the gun model; INF: on its grip.
func reload_hand(model: Node3D) -> Vector3:
	if not reloading(): return Vector3.INF
	var t := reload_fraction();var well: Vector3 = (model.get_node("Magazine") as Node3D).get_meta("rest",Vector3.ZERO)
	if t<FALLS: return well+magazine_off()
	if t<FRESH: return well+Vector3(-.01,-.20,.02).lerp(BELT,smoothstep(FALLS,FRESH-.03,t))
	if t<SEAT+.05: return well+magazine_off()
	var slide: Vector3 = (model.get_node("Slide") as Node3D).get_meta("rest",Vector3.ZERO)+Vector3(-.02,.0,.02)
	return (well.lerp(slide,smoothstep(SEAT+.05,RACK-.05,t)))+Vector3(0,0,.05)*_beat(RACK,.07)

func model_in(holder: Node) -> Node3D:
	return holder.find_child(str(player.get("active_item")).replace(" ","")+"Model",true,false) as Node3D if is_instance_valid(holder) else null

## First person: the supporting hand leaves the gun for the magazine. The pistol
## has no second hand at rest, so one comes up for the change.
func pose_hand(holder: Node3D) -> void:
	var item := gun();var hand := holder.get_node_or_null("SupportHand") as Node3D
	if item.is_empty(): return
	if hand==null:
		if not reloading(): return
		hand = preload("res://scripts/hand_hold.gd").support(holder,item)
	if not hand.has_meta("home"): hand.set_meta("home",hand.transform)
	var home: Transform3D = hand.get_meta("home");var model := model_in(holder);var pistol := item=="Salvage Pistol"
	if not reloading() or model==null:
		hand.transform = home;hand.visible = not pistol;return
	var spot := holder.to_local(model.to_global(reload_hand(model)))
	var grip := home*Vector3(0,-.050,-.180)      # the hollow of the palm
	var t := reload_fraction();var blend := smoothstep(0.0,TAKE,t)*(1.0-smoothstep(RACK+.05,1.0,t))
	hand.visible = true
	hand.transform = Transform3D(home.basis,home.origin+(spot+Vector3(0,-.03,0)-grip)*blend+(Vector3(-.20,-.34,.16)*(1.0-blend) if pistol else Vector3.ZERO))

## The empty one falls beside the survivor and stays a moment.
func _drop_magazine(part: Node3D) -> void:
	var fallen := part.duplicate() as Node3D
	player.get_parent().add_child(fallen);fallen.global_transform = part.global_transform;fallen.visible = true
	var from := fallen.global_position;var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*4.0,1,[player.get_rid()]))
	var ground: Vector3 = hit.position+Vector3.UP*.03 if not hit.is_empty() else from+Vector3.DOWN*4.0
	var time := sqrt(2.0*maxf(.05,from.y-ground.y)/9.8);var turn := Vector3(randf_range(-3,3),randf_range(-3,3),PI*.5)
	var fall := fallen.create_tween();fall.tween_method(func(t: float) -> void:
		fallen.global_position = from.lerp(ground,t*t)+(player.global_basis.x*-.10)*t;fallen.rotation += turn*get_process_delta_time(),0.0,1.0,time)
	fall.tween_callback(func() -> void: if not hit.is_empty(): player.call("play_world_sfx",CONTACT.pick("casing"),-16.0,ground))
	fall.tween_interval(2.5);fall.tween_callback(fallen.queue_free)

func _pose_parts(item: String) -> void:
	if item.is_empty(): return
	var t := reload_fraction()
	if not reloading(): _dropped = false
	var away := reloading() and t>=FALLS and t<FRESH
	var action := player.get_node_or_null("SurvivalAction")
	for holder in [player.get("_hand_item"),action.get("_held") if action!=null else null]:
		var model := model_in(holder)
		if model==null: continue
		var slide := model.get_node("Slide") as Node3D
		var magazine_part := model.get_node("Magazine") as Node3D
		for part in [slide,magazine_part]:
			if not part.has_meta("rest"): part.set_meta("rest",part.position)
		var open := .045 if rounds(item)==0 and (not reloading() or t<RACK) else clampf(kick*1.6,0,1)*.045
		if item=="Arc Cannon": slide.rotation.z += get_physics_process_delta_time()*(1.5+kick*30.0+14.0*_beat(RACK,.10))
		else: slide.position = slide.get_meta("rest")+Vector3(0,0,maxf(open,.060*_beat(RACK,.07)))
		magazine_part.position = magazine_part.get_meta("rest")+magazine_off()
		if away and not _dropped and model.is_visible_in_tree(): _dropped = true;magazine_part.position = magazine_part.get_meta("rest")+Vector3(-.01,-.20,.02);_drop_magazine(magazine_part)
		magazine_part.visible = not away

# -------------------------------------------------------------------- save
func save_state() -> Dictionary: return {"loaded":loaded.duplicate(),"spare":spare.duplicate()}
func restore_state(data: Variant) -> void:
	loaded.clear();spare.clear()
	for item in GUNS:
		var full := int(GUNS[item].mag)
		for pair in [["loaded",loaded],["spare",spare]]:
			var saved: Variant = data.get(pair[0],{}) if data is Dictionary else {}
			var value: Variant = saved.get(item,0) if saved is Dictionary else 0
			pair[1][item] = clampi(int(value),0,full) if (value is int or value is float) and is_finite(float(value)) else 0
