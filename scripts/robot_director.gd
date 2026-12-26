extends Node
## Decides when AEON's machines come, keeps their count low enough for phones,
## routes hits, damage and loot, and flies the friendly drone NOVA. Story
## chapters ask for exact machines; afterwards small raids come by themselves.
const ROBOT := preload("res://scripts/robot_enemy.gd")
const VISUAL := preload("res://scripts/robot_visual.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const MAX_ACTIVE := 4
const RAID_FIRST := 260.0
var player: CharacterBody3D
var effects: Node3D
var next_raid := RAID_FIRST
## Seconds the machines stay away after the lab console told them to.
var stand_down := 0.0
var kills := 0
var raids := 0
var _restored := false
var _tick := 0.0
var _story_wait := 0.0
var _story_name := ""
var _shake := 0.0
var _nova: Node3D
var _fight_quiet := 99.0
var _finishing: Node3D

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	effects = preload("res://scripts/combat_effects.gd").new()
	effects.name = "CombatEffects"
	effects.player = player
	add_child(effects)
	effects.surfaces = preload("res://scripts/surface_impacts.gd").new()
	effects.surfaces.player = player
	add_child(effects.surfaces)
	effects.player_struck.connect(hurt_player)
	effects.missile_burst.connect(_missile_landed)
	Stats.player_died.connect(_on_player_died)
	call_deferred("_restore")

func _restore() -> void:
	while is_inside_tree() and is_instance_valid(player) and not player.restoration_complete: await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(player): return
	restore_state(Inventory.loaded_meta.get("robots",{}))
	_restored = true

## Machines lose interest once the survivor falls, so waking up is never a trap.
func _on_player_died() -> void:
	for robot in robots():
		if robot.has_method("rise"): robot.leave()      # the war fleet is used again
		else: robot.queue_free()
	effects.clear_bolts(player.global_position,400.0)
	_story_wait = maxf(_story_wait,25.0)
	next_raid = maxf(next_raid,120.0)

func hud() -> Node: return player.get_node_or_null("CanvasLayer/CombatHUD")

func robots() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for robot in get_tree().get_nodes_in_group("robot"):
		if not robot.is_queued_for_deletion() and not robot.dying: out.append(robot)
	return out

func fighting() -> bool: return _fight_quiet<6.0 or not robots().is_empty()

func _blocked() -> bool:
	if not _restored or Stats.health<=0.0 or GameSettings.is_open or get_tree().paused: return true
	var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return overlay!=null and bool(overlay.call("gameplay_input_blocked"))

func noise() -> void: _fight_quiet = 0.0

# ----------------------------------------------------------------- spawning
func spawn(kind: String, at: Vector3, home: Vector3 = Vector3.INF) -> Node3D:
	if robots().size()>=MAX_ACTIVE or not at.is_finite(): return null
	var robot: CharacterBody3D = ROBOT.create(kind)
	robot.player = player
	robot.director = self
	robot.home = home if home.is_finite() else at
	robot.on_guard = home.is_finite()
	get_tree().current_scene.add_child(robot)
	robot.global_position = at
	robot.look_at(Vector3(player.global_position.x,at.y,player.global_position.z),Vector3.UP)
	return robot

## A flight of scouts comes in low over the sea from one direction.
func raid(count: int, wide: float = 1.0) -> int:
	var bearing := randf()*TAU
	var made := 0
	for index in count:
		var side := bearing+(index-(count-1)*.5)*.16
		var at := player.global_position+Vector3(cos(side)*62.0,17.0+index*2.0,sin(side)*62.0)
		var scout := spawn("Skimmer",at)
		if scout==null: break
		scout.accuracy = wide
		made += 1
	if made>0:
		raids += 1
		player.call("play_world_sfx",CONTACT.pick("alarm"),-9.0)
		var overlay := hud()
		if overlay!=null: overlay.warn("MACHINES INBOUND","%d SKIMMER%s"%[made,"" if made==1 else "S"])
	return made

func day_seconds() -> float:
	var sky := get_tree().current_scene.get_node_or_null("Sky3D")
	var minutes := absf(float(sky.get("minutes_per_day"))) if sky!=null else 0.0
	return minutes*60.0 if minutes>0.05 else 1200.0

## Down in a bunker or the lab nothing from the sea can find the survivor.
func _under_ground() -> bool:
	var land := player.get_node_or_null("LandBuilder")
	return land!=null and land.underground.inside

func warden_calls() -> void:
	if stand_down>0.0 or _under_ground(): return
	var overlay := hud()
	if overlay!=null: overlay.say("AEON","You are noise in a clean world. Scouts, finish this.")
	raid(2,1.2)

func _story() -> Dictionary:
	var story := player.get_node_or_null("StoryMissions")
	return story.call("step") if story!=null else {}

func _process(delta: float) -> void:
	_fight_quiet += delta
	if _fight_quiet>30.0: _ward_used = false
	_shake = maxf(0.0,_shake-delta*1.7)
	if is_instance_valid(player) and player.camera!=null:
		var strength := _shake*_shake
		# A damped tremble; a new random spot every frame read as flicker.
		var beat := Time.get_ticks_msec()*.001*TAU
		player.camera.h_offset = (sin(beat*8.3)+.5*sin(beat*13.1+1.7))*.036*strength
		player.camera.v_offset = (sin(beat*9.7+.9)+.5*sin(beat*12.3))*.036*strength
	_fly_nova(delta)
	_fly_health(delta)
	_tick += delta
	if _tick<.4: return
	var step := _tick
	_tick = 0.0
	if _blocked(): return
	stand_down = maxf(0.0,stand_down-step)
	for robot in robots():
		if robot.get("cage") is AABB and robot.cage.has_volume(): continue
		if robot.species=="Skimmer" and robot._age>170.0: robot.leave()
		elif robot.species!="Skimmer" and not (robot.has_method("is_titan") and player.get_node("TitanRider").active) and robot.global_position.distance_to(player.global_position)>_keeps(robot): robot.queue_free()
	if _under_ground(): return
	_run_story(step)
	_run_raids(step)

## A boss may arrive from the sky or the deep, and the suit crosses 95 m in two
## seconds: it stays far longer than an ordinary machine.
func _keeps(robot: Node3D) -> float:
	if not robot.has_method("is_titan"): return 95.0
	return INF if str(robot.get("act"))=="wake" else 260.0

func level() -> int: return int(player.get_node("SurvivalProgression").level)

func _reached(chapter: String) -> bool:
	return bool(player.get_node("SurvivalProgression").call("reached",chapter))

## Chapter machines: scouts fly in after a pause, walkers wait on their island.
func _run_story(delta: float) -> void:
	var current := _story()
	var kind := str(current.get("robot",""))
	var story := player.get_node("StoryMissions")
	var chapter := str(story.call("chapter_name"))
	if titan()!=null and not current.has("titan"): return      # nothing else comes during a boss fight
	if chapter!=_story_name:
		_story_name = chapter
		_story_wait = float(current.get("delay",14.0))
	if stand_down>0.0 and not current.has("titan"): return
	if current.has("wave"):
		_story_wait -= delta
		if _story_wait<=0.0 and robots().is_empty() and not player.is_swimming:
			raid(2);_story_wait = 6.0
		return
	if current.has("titan"): _run_titan(str(current.titan),story,delta);return
	if kind.is_empty(): return
	if current.has("requires") and not Inventory.has(str(current.requires),1): return
	_story_wait -= delta
	if _story_wait>0.0: return
	var alive := robots().filter(func(robot: Node3D) -> bool: return robot.species==kind).size()
	var progress := player.get_node("SurvivalProgression")
	var missing := int(current.need)-int(progress.events.get(current.event,0))
	if alive>0 or missing<=0: return
	if kind=="Skimmer":
		if player.is_swimming: _story_wait = 6.0;return
		raid(mini(2,missing),float(current.get("wide",1.0)))
		_story_wait = 30.0
		return
	var island := story.call("target_island") as Node3D
	if island==null or player.global_position.distance_to(island.global_position)>58.0: _story_wait = 1.0;return
	if bool(current.get("boss",false)):
		# The boss waits until the survivor could really win.
		var lacks := boss_lacks()
		if not lacks.is_empty():
			_story_wait = 14.0
			if hud()!=null: hud().say("NOVA","Not yet. The Warden will crush you like this. "+wishes(lacks))
			return
		if not player.get_node("SurvivalProgression").events.has("boss_supply"):
			var supply := {"Ammo Clip":6,"Medkit":1,"Power Cell":1}
			if Inventory.can_store_rewards(supply):
				player.get_node("SurvivalProgression").events["boss_supply"] = 1
				Inventory.try_exchange({},supply)
				for item in supply: Inventory.notify_pickup(item,supply[item])
				if hud()!=null: hud().say("NOVA","I saved these for today. Use the broken walls. It cannot see through stone.")
		player.call("checkpoint","BEFORE THE WARDEN")
	var hunt := player.get_node("TreasureHunt")
	for index in mini(2,missing):
		var at: Vector3 = hunt.call("find_spot",island,11+index*5)
		if not at.is_finite(): continue
		var walker := spawn(kind,at,Vector3(island.global_position.x,at.y,island.global_position.z))
		if walker==null: continue
		walker.roam = 15.0
		if kind=="Warden":
			_build_arena(island,at)
			if cinema()!=null: cinema().play("boss",cinema().BOSS_SHOTS,walker)
	_story_wait = 8.0
	if kind=="Warden" and not robots().is_empty():
		player.call("play_world_sfx",CONTACT.pick("alarm"),-5.0)
		if hud()!=null: hud().warn("THE WARDEN","AIM FOR THE RED CORE IN ITS CHEST")

# ------------------------------------------------------- the six boss machines
const TITAN := preload("res://scripts/titan_boss.gd")
func titan() -> Node3D:
	for found in get_tree().get_nodes_in_group("titan"):
		if not found.dying and not found.is_queued_for_deletion(): return found
	return null

## Each wish is a sentence of its own, so that NOVA has a voice for it.
const WISHES := ["Something big is asleep here. Not yet.","Not yet. The Warden will crush you like this.","Bring a weapon.","Bring a rope for the hook.","Heal first.","Build the exo suit.","Put the exo suit on.","Bring a rifle.","Bring ammunition."] ## voice: NOVA
static func wishes(lacks: PackedStringArray) -> String:
	return " ".join(Array(lacks).map(func(wish: String) -> String: return wish.left(1)+wish.substr(1).to_lower()+"."))
func titan_lacks() -> PackedStringArray:
	var out: PackedStringArray = []
	if not ["Spear","Bow","Axe","Salvage Pistol","Scrap Rifle","Power Sword","Arc Cannon"].any(func(item: String) -> bool: return Inventory.has(item,1)): out.append("BRING A WEAPON")
	if not Inventory.has("Rope",1): out.append("BRING A ROPE FOR THE HOOK")
	if Stats.health<55.0: out.append("HEAL FIRST")
	return out

## The island's machine wakes when the survivor is there and could win.
func _run_titan(kind: String, story: Node, delta: float) -> void:
	_story_wait -= delta
	if _story_wait>0.0 or titan()!=null: return
	var island := story.call("target_island") as Node3D
	if island==null or player.is_swimming or player.global_position.distance_to(island.global_position)>float(island.get_meta("arrival_radius",50.0))+8.0: _story_wait = 1.0;return
	if island.get("prepared")==false: _story_wait = 1.0;return
	var lacks := titan_lacks()
	if not lacks.is_empty():
		_story_wait = 14.0
		if hud()!=null: hud().say("NOVA","Something big is asleep here. Not yet. "+wishes(lacks))
		return
	var progress := player.get_node("SurvivalProgression")
	var supply := {"Medkit":1,"Bandage":2,"Ammo Clip":3}
	if not progress.events.has("supply:"+kind) and Inventory.can_store_rewards(supply):
		progress.events["supply:"+kind] = 1
		Inventory.try_exchange({},supply)
		for item in supply: Inventory.notify_pickup(item,supply[item])
	player.call("checkpoint","BEFORE "+str(TITAN.KINDS[kind].name))
	wake_titan(kind,island)
	_story_wait = 12.0

## For testing (the settings menu): every boss, and a fight with any of them on
## the island the survivor stands on. A called fight leaves the story alone.
func boss_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for kind in TITAN.KINDS: out.append({"id":kind,"name":str(TITAN.KINDS[kind].name),"place":str(TITAN.KINDS[kind].place)})
	return out

func call_boss(id: String) -> bool:
	if not Inventory.unlock_all or not TITAN.KINDS.has(id) or player.is_swimming or Stats.health<=0.0: return false
	var island: Node3D = null;var near := 1e9
	for found in get_tree().get_nodes_in_group("island"):
		if not found is Node3D: continue
		var far: float = found.global_position.distance_to(player.global_position)-float(found.get_meta("arrival_radius",20.0))
		if far<near: near = far;island = found
	if island==null or near>8.0:
		player.call("_hud_toast","STAND ON AN ISLAND FIRST",3.0);return false
	var before := titan()
	if before!=null: before.remove_from_group("titan");before.queue_free()
	var made := wake_titan(id,island)
	if made==null: player.call("_hud_toast","NO ROOM FOR IT HERE",3.0);return false
	made.set_meta("called",true)
	return true

func wake_titan(kind: String, island: Node3D) -> Node3D:
	var at := _titan_ground(island)
	if not at.is_finite(): return null
	for robot in robots(): robot.leave()
	var made: Node3D = TITAN.create(kind)
	made.player = player;made.director = self;made.home = at
	get_tree().current_scene.add_child(made)
	made.global_position = at
	made.look_at(Vector3(player.global_position.x,at.y,player.global_position.z),Vector3.UP)
	_build_arena(island,at,10.5)
	made.arrive()
	# The fight begins under a low golden sun, or under the stars if it is night.
	# Hours only ever move forward, inside the same day.
	var sky := get_tree().current_scene.get_node_or_null("Sky3D")
	if sky!=null and float(sky.get("current_time"))>=6.0 and float(sky.get("current_time"))<17.1: sky.set("current_time",17.1)
	var dust: GPUParticles3D = preload("res://scripts/ocean_atmosphere.gd").particles(36,Vector3(13,3.5,13),Color(1.0,.80,.50,.34),Vector2(.045,.045),false)
	dust.name = "FightDust";dust.position.y = 3.0;made.add_child(dust);dust.emitting = true
	player.call("play_world_sfx",CONTACT.pick("alarm"),-6.0)
	if cinema()!=null: cinema().play("titan",cinema().ARRIVAL_SHOTS.get(made.arrival.kind,cinema().TITAN_SHOTS),made)
	return made

## The most open, dry and level ground of the island, not right on top of
## anyone. Looks over the whole island: small ones offer only their middle.
func _titan_ground(island: Node3D) -> Vector3:
	var reach := float(island.get_meta("arrival_radius",20.0))*.58
	var best := Vector3.INF;var top := -INF
	var known := {}
	var trees: Array[Vector3] = []
	for tree in get_tree().get_nodes_in_group("biome_resource"):
		if tree is Node3D and island.is_ancestor_of(tree): trees.append(tree.global_position)
	for ring in 7:
		var count := 1 if ring==0 else 4+ring*2
		for step in count:
			var angle := step*TAU/count+ring*.6
			var at := _open_ground(island,island.global_position+Vector3(cos(angle),0,sin(angle))*reach*ring/6.0,known)
			if not at.is_finite(): continue
			var worth := 0.0
			for index in 12:
				var turn := index*TAU/6.0+(.5 if index>5 else 0.0)
				var near := _open_ground(island,at+Vector3(cos(turn),0,sin(turn))*(4.0 if index<6 else 8.0),known)
				worth += 1.0-minf(absf(near.y-at.y),4.0)*.40 if near.is_finite() else -1.0
			for hatch in get_tree().get_nodes_in_group("secret_hatch"):
				if Vector2(hatch.global_position.x-at.x,hatch.global_position.z-at.z).length()<14.0: worth -= 20.0   # keep off the lab door
			for tree in trees:
				if Vector2(tree.x-at.x,tree.z-at.z).length()<8.5: worth -= .9            # room to swing an arm
			for index in 12:                                                       # and no wall within its reach
				var side := PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.8,at+Vector3.UP*1.8+Vector3(cos(index*TAU/12.0),0,sin(index*TAU/12.0))*6.5,1,[player.get_rid()])
				var wall := player.get_world_3d().direct_space_state.intersect_ray(side)
				if not wall.is_empty() and absf(Vector3(wall.normal).y)<.5: worth -= 1.2
			var view := PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.8,player.global_position+Vector3.UP*1.2,1,[player.get_rid()])
			if not player.get_world_3d().direct_space_state.intersect_ray(view).is_empty(): worth -= 3.0   # same side of a wall
			worth -= maxf(0.0,at.y-island.global_position.y-7.0)*.25     # not on a peak
			var far := Vector2(at.x-player.global_position.x,at.z-player.global_position.z).length()
			worth -= 4.0 if far<7.0 else maxf(0.0,far-14.0)*.12           # in sight of the survivor
			if worth>top: top = worth;best = at
	return best

func _open_ground(island: Node3D, at: Vector3, known: Dictionary) -> Vector3:
	var cell := Vector2i(roundi(at.x),roundi(at.z))
	if known.has(cell): return known[cell]
	known[cell] = Vector3.INF
	var from := Vector3(cell.x,island.global_position.y+42.0,cell.y)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*46.0,1,[player.get_rid()]))
	if hit.is_empty() or Vector3(hit.normal).y<.76 or effects.surfaces.height(from)>Vector3(hit.position).y-.25: return Vector3.INF
	if player.call("_find_island_ancestor",hit.collider)!=island: return Vector3.INF
	if island.has_method("is_lava") and island.call("is_lava",island.to_local(hit.position)): return Vector3.INF
	known[cell] = hit.position
	return hit.position

func titan_down(fallen: Node3D) -> void:
	kills += 1
	_give(fallen.spec().loot)
	if hud()!=null: hud().downed(str(fallen.spec().name),fallen.spec().loot);hud().card(str(fallen.spec().name)+" FALLS","Its lights go out. It is only scrap now.")
	drop_health(fallen.core_point(),55.0,8)
	next_raid = maxf(next_raid,150.0)
	if not fallen.has_meta("called"): player.get_node("SurvivalProgression").call("record","titan:"+fallen.species)
	player.call("_queue_save")

func _give(loot: Dictionary) -> void:
	for item in loot:
		var amount := int(loot[item])
		if Inventory.can_store_rewards({item:amount}):
			Inventory.try_exchange({},{item:amount})
			Inventory.notify_pickup(item,amount)
		else: player.call("_spawn_item_pickup",item,amount,player.global_position+Vector3(0,.6,0)-player.global_basis.z)

const WARNING := 45.0
const READY := {"PLASMA":"GET READY: SUIT ON, PLASMA CHARGED","GUN":"GET READY: TAKE YOUR GUN, FIND COVER","SWORD":"GET READY: DRAW YOUR SWORD, FIND COVER","BOW":"GET READY: TAKE YOUR BOW OR SPEAR"}
var _warned := false
func _best_weapon() -> String:
	if Inventory.has("Exo Suit",1): return "PLASMA"
	for gun in ["Arc Cannon","Scrap Rifle","Salvage Pistol"]:
		if Inventory.has(gun,1): return "GUN"
	return "SWORD" if Inventory.has("Power Sword",1) else "BOW"

## What main_task.gd shows: machines on their way, or the fight; {} otherwise.
func threat() -> Dictionary:
	if not is_instance_valid(player) or not get_tree().get_nodes_in_group("titan").is_empty(): return {}
	var spy := player.get_node_or_null("CanvasLayer/ScoutCase")
	if spy!=null and (spy.spying() or robots().is_empty()):
		var news: Dictionary = spy.threat()
		if not news.is_empty(): return news
	var left := robots().size()
	if left>0: return {"title":"DESTROY THE MACHINES","line":"%d LEFT · SHOOT, DODGE, USE COVER"%left}
	if _warned and next_raid>0.0 and stand_down<=0.0: return {"title":"ARMED MACHINES IN %d s"%ceili(next_raid),"line":READY[_best_weapon()]}
	return {}

func _run_raids(delta: float) -> void:
	if not _reached("THE DROWNED ISLANDS") or not str(_story().get("robot","")).is_empty(): return
	if stand_down>0.0 or player.is_swimming or not robots().is_empty(): return
	var spy := player.get_node_or_null("CanvasLayer/ScoutCase")
	if spy!=null and (spy.peace>0.0 or not spy.plan.is_empty()): _warned = false;return
	next_raid = maxf(0.0,next_raid-delta)
	# NOVA hears them first: time to take a weapon.
	if next_raid<=WARNING and next_raid>0.0 and not _warned and not _moonless() and not _hidden():
		_warned = true
		next_raid = maxf(next_raid,30.0)
		if hud()!=null:
			for entry in preload("res://scripts/story_radio.gd").THREAT[_best_weapon()]: hud().say(entry[0],entry[1])
	if next_raid>0.0: return
	if _moonless() or _hidden(): next_raid = 60.0;_warned = false;return
	next_raid = randf_range(300.0,460.0);_warned = false
	# First somebody comes to look. What he does with it decides what follows.
	if spy!=null and raids%2==1 and spy.send(): raids += 1;return
	raid(3 if _reached("THE TRUTH") else 2 if _reached("REEF HUNTER") else 1)

# ------------------------------------------------------------------ combat
func fire_bolt(robot: Node3D, from: Vector3, motion: Vector3, damage: float) -> void:
	_fight_quiet = 0.0
	effects.bolt(from,motion,damage,1.5 if robot.species=="Warden" else 1.0)
	effects.flare_light(from,Color(1,.25,.08),1.4,.08)
	player.call("play_world_sfx",CONTACT.pick("robot_shot"),-5.0,from)

func hurt_player(from: Vector3, damage: float, zone: String = "body") -> void:
	if Stats.health<=0.0 or scene_playing(): return
	_fight_quiet = 0.0
	var dodge := player.get_node_or_null("Dodge")
	if dodge!=null and dodge.safe():
		dodge.evade()
		return
	var army := player.get_node_or_null("RobotArmy")
	if army!=null and army.remote.takes_hit(from,damage): return
	var sword := player.get_node_or_null("PowerSword")
	if sword!=null and sword.guarding():
		var to := (from-player.global_position)*Vector3(1,0,1)
		if to.length()<.3 or sword._facing().angle_to(to)<1.2:
			damage *= .25
			player.call("play_world_sfx",CONTACT.pick("armor_hit"),-1.0)
			effects.shield(player.global_position+Vector3.UP*.35+sword._facing()*.75,sword._facing())
			hit_stop(.05)
	if is_instance_valid(_nova): _nova.struck(damage)
	var suit := player.get_node_or_null("ExoSuit")
	var reaches: float = suit.call("absorb",damage) if suit!=null else damage
	if reaches>=Stats.health and _light_ward(): return
	Stats.change_health(-reaches)
	shake(.35+damage*.02)
	if hud()!=null: hud().hurt(from,reaches,zone)
	if reaches==damage: player.call("play_world_sfx",CONTACT.pick_action("body_impact"),-6.0)

## The temple's gift: once in every fight a deadly hit becomes light instead.
var _ward_used := false
func _light_ward() -> bool:
	var progress := player.get_node_or_null("SurvivalProgression")
	if _ward_used or progress==null or int(progress.events.get("light_ward",0))<1: return false
	_ward_used = true
	Stats.change_health(45.0-Stats.health)
	var halo := preload("res://scripts/holy_light.gd").new()
	get_tree().current_scene.add_child(halo)
	halo.global_position = player.global_position-player.global_basis.z*2.6+Vector3.UP*1.4
	get_tree().create_timer(2.6).timeout.connect(halo.fade_out)
	slow(.35,1.1)
	effects.clear_bolts(player.global_position,12.0)
	if hud()!=null: hud().warn("THE LIGHT LIFTS YOU UP","STAND AGAIN",2.0)
	return true

func warn_slam(robot: Node3D, radius: float, seconds: float) -> void:
	effects.ring(robot.global_position+Vector3.UP*.15,radius,radius*.98,seconds,Color(1,.12,.03,1))
	if hud()!=null: hud().warn("GROUND SLAM","JUMP OR BACK AWAY",1.0)

func ground_slam(robot: Node3D, radius: float, damage: float) -> void:
	var at := robot.global_position+Vector3.UP*.15
	effects.ring(at,.6,radius,.45,Color(1,.45,.15,.9))
	effects.sparks(at,Vector3.UP,18,Color(.8,.65,.45))
	player.call("play_world_sfx",CONTACT.pick("explosion"),-2.0,at)
	shake(.8)
	for wall in get_tree().get_nodes_in_group("breakable_cover"):
		if wall.global_position.distance_to(at)<radius: wall.shatter(wall.global_position+Vector3.UP*.4,30.0,at,.7,4.0)
	if player.is_on_floor() and player.global_position.distance_to(at)<radius+.8: hurt_player(at,damage)

func cinema() -> Node: return player.get_node_or_null("Cinematics")
func scene_playing() -> bool:
	var stage := cinema()
	return stage!=null and (stage.busy() or stage.choosing())
func slow(scale: float, seconds: float) -> void:
	if cinema()!=null: cinema().slow_motion(scale,seconds)

## A blow that lands holds the picture still for a few hundredths of a second.
func hit_stop(seconds: float) -> void:
	if cinema()!=null: cinema().hold(seconds)

## A number over anything that was hit but is not a machine.
func show_damage(at: Vector3, amount: float) -> void:
	if hud()!=null: hud().number(at,amount)

func launch_missiles(robot: Node3D) -> void:
	if hud()!=null: hud().warn("MISSILES","GET BEHIND COVER",1.8)
	player.call("play_world_sfx",CONTACT.pick("robot_charge"),2.0,robot.chest())
	for side in [-1.0,1.0]:
		effects.missile(robot.to_global(Vector3(side*.27,2.95,.35)),robot.global_basis*Vector3(side*.55,1.25,-.35))
	player.call("play_world_sfx",CONTACT.pick("thruster"),-4.0,robot.chest())

func _missile_landed(at: Vector3) -> void:
	explosion(at,1.7)
	var body := player.global_position
	var far := body.distance_to(at)
	if far>4.6 or player.is_swimming and body.y<at.y-1.2: return
	# Something solid in between takes the blast instead.
	var ray := PhysicsRayQueryParameters3D.create(at+(body-at).normalized()*.12,body+Vector3.UP*.1,1,[player.get_rid()])
	if far>1.0 and not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return
	hurt_player(at,22.0*(1.0-far/5.2))

# ------------------------------------------------------ ready for the boss?
## What the survivor still lacks for the Warden; empty when the fight is fair.
func boss_lacks() -> PackedStringArray:
	var out: PackedStringArray = []
	var suit := player.get_node("ExoSuit")
	if not Inventory.has("Exo Suit",1): out.append("BUILD THE EXO SUIT")
	elif not suit.active(): out.append("PUT THE EXO SUIT ON")
	var guns := player.get_node("Firearms")
	var armed := false
	for item in ["Scrap Rifle","Arc Cannon"]:
		if Inventory.has(item,1): armed = armed or guns.rounds(item)+guns.reserve(item)>0
	if not Inventory.has("Scrap Rifle",1) and not Inventory.has("Arc Cannon",1): out.append("BRING A RIFLE")
	elif not armed: out.append("BRING AMMUNITION")
	if Stats.health<55.0: out.append("HEAL FIRST")
	return out

## Broken walls round the arena, between open ground and the boss.
func _build_arena(island: Node3D, middle: Vector3, reach: float = 7.0) -> void:
	for old in get_tree().get_nodes_in_group("breakable_cover"): old.queue_free()
	var giant := reach>9.0
	for index in (9 if giant else 5):
		var angle := index*TAU/(9.0 if giant else 5.0)+.35
		var at := middle+Vector3(cos(angle),0,sin(angle))*(reach+1.2*(index%2))
		var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*9.0,at+Vector3.DOWN*9.0,1,[player.get_rid()]))
		if hit.is_empty() or Vector3(hit.normal).y<.80 or effects.surfaces.height(at)>Vector3(hit.position).y-.2: continue
		if player.call("_find_island_ancestor",hit.collider)!=island: continue
		if Vector3(hit.position).distance_to(player.global_position)<1.6: continue
		if get_tree().get_nodes_in_group("secret_hatch").any(func(hatch: Node3D) -> bool: return hatch.global_position.distance_to(hit.position)<4.0): continue
		var wall: StaticBody3D = preload("res://scripts/breakable_cover.gd").new()
		wall.player = player;wall.pillar = giant and index%2==1
		get_tree().current_scene.add_child(wall)
		wall.global_position = hit.position
		wall.look_at(Vector3(middle.x,hit.position.y,middle.z),Vector3.UP)

# ----------------------------------------------------------- health sparks
## Green sparks left by a fallen machine fly to the survivor and heal.
var _sparks_of_life: Array[Dictionary] = []
static var _life_mesh: SphereMesh
func drop_health(at: Vector3, amount: float, count: int) -> void:
	if _life_mesh==null:
		_life_mesh = SphereMesh.new()
		_life_mesh.radius = .055;_life_mesh.height = .11;_life_mesh.radial_segments = 8;_life_mesh.rings = 4
		_life_mesh.material = effects.glow(Color(.35,1.0,.55,.95))
	for index in count:
		var node := MeshInstance3D.new()
		node.mesh = _life_mesh
		node.top_level = true
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		node.global_position = at
		_sparks_of_life.append({"node":node,"heal":amount/count,"age":-.06*index,"velocity":Vector3(randf_range(-1,1)*2.4,randf_range(2.2,4.0),randf_range(-1,1)*2.4)})

func _fly_health(delta: float) -> void:
	for index in range(_sparks_of_life.size()-1,-1,-1):
		var entry := _sparks_of_life[index]
		var node := entry.node as Node3D
		entry.age += delta
		var to: Vector3 = player.global_position+Vector3.UP*.2-node.global_position
		if entry.age<.55: entry.velocity += Vector3.DOWN*7.0*delta
		else: entry.velocity = (entry.velocity as Vector3).lerp(to.normalized()*minf(22.0,5.0+entry.age*9.0),1.0-exp(-7.0*delta))
		node.global_position += entry.velocity*delta
		if (entry.age>.55 and to.length()<.55) or entry.age>6.0:
			if Stats.health>0.0: Stats.change_health(entry.heal)
			node.queue_free();_sparks_of_life.remove_at(index)

func explosion(at: Vector3, size: float) -> void:
	for wall in get_tree().get_nodes_in_group("breakable_cover"):
		if wall.global_position.distance_to(at)<size*1.6+1.6: wall.shatter(at,34.0*size,at+Vector3.DOWN*.4,size*.8,2.5+size*1.8)
	effects.explosion(at,size)
	player.call("play_world_sfx",CONTACT.pick("explosion"),-5.0+size,at)
	shake(clampf(size*7.0/maxf(4.0,at.distance_to(player.global_position)),0,.9))

func shake(amount: float) -> void: _shake = clampf(maxf(_shake,amount),0,1)

func robot_hit(robot: Node3D, amount: float, critical: bool, at: Vector3) -> void:
	_fight_quiet = 0.0
	player.call("play_world_sfx",CONTACT.pick("critical" if critical else "robot_hit"),-8.0,at if not critical else Vector3.INF)
	if hud()!=null: hud().hit(robot,amount,critical,robot.health<=0.0)
	if amount>=60.0 and not critical: hit_stop(.04)

func robot_stunned(robot: Node3D) -> void:
	player.call("play_world_sfx",CONTACT.pick("armor_hit"),0.0,robot.chest())
	shake(.45)
	slow(.35,.55)
	if hud()!=null: hud().warn("STUNNED","GET CLOSE · FINISH IT",2.4)

## The stunned machine within reach, if any.
func finishable() -> Node3D:
	if _finishing!=null or player.is_swimming: return null
	for robot in robots():
		if robot.stunned>0.0 and Vector2(robot.global_position.x-player.global_position.x,robot.global_position.z-player.global_position.z).length()<3.6: return robot
	return null

## Finishing move: face the machine, strike its core, and take its last charge.
func finish() -> bool:
	var robot := finishable()
	if robot==null or _blocked(): return false
	_finishing = robot
	robot.stunned = 3.0
	var to: Vector3 = robot.global_position-player.global_position
	player.rotation.y = atan2(-to.x,-to.z)
	player.call("play_action","strike",.9,robot.chest())
	get_tree().create_timer(.42,false).timeout.connect(_land_finish)
	return true

func _land_finish() -> void:
	var robot := _finishing
	_finishing = null
	if not is_instance_valid(robot) or robot.dying or Stats.health<=0.0: return
	effects.ring(robot.chest(),.2,3.4,.4,Color(1,.75,.35,.9))
	slow(.25,.8)
	shake(.9)
	Stats.change_health(20.0)
	robot.health = 1.0
	robot.take_hit(50.0,robot.chest(),player)

func robot_down(robot: Node3D) -> void:
	kills += 1
	var loot: Dictionary = robot.spec().loot.duplicate()
	if robot.species=="Skimmer" and randf()<.30: loot["Power Cell"] = 1
	if kills%3==0: loot["Bandage"] = 1
	_give(loot)
	if hud()!=null: hud().downed(robot.species.to_upper(),loot)
	explosion(robot.chest(),.8)
	var life: Array = {"Skimmer":[8.0,2],"Stalker":[20.0,4],"Warden":[60.0,8]}[robot.species]
	drop_health(robot.chest(),life[0],life[1])
	if robot.species=="Warden": slow(.22,1.6)
	elif robots().is_empty(): slow(.45,.35)
	if is_instance_valid(_nova) and robots().is_empty(): _nova.celebrate(3.0 if robot.species=="Warden" else 1.2)
	player.get_node("SurvivalProgression").call("record","robot:"+robot.species)
	if robot.species=="Skimmer": player.get_node("CanvasLayer/DataCores").scout_down(robot.chest())
	player.call("_queue_save")

# -------------------------------------------------------------------- NOVA
## The survivor's companion from the first minute (scripts/nova_robot.gd); its
## beam comes back with the chapter THE DROWNED ISLANDS.
func _fly_nova(_delta: float) -> void:
	if is_instance_valid(_nova): return      # built while the loading picture is up
	_nova = preload("res://scripts/nova_robot.gd").new()
	_nova.player = player;_nova.director = self
	add_child(_nova)
	var loaded: Variant = Inventory.loaded_meta.get("robots",{})
	_nova.restore_state(loaded.get("nova") if loaded is Dictionary else null)
func nova() -> Node3D: return _nova

# -------------------------------------------------------------------- save
func save_state() -> Dictionary:
	if not _restored:
		var loaded: Variant = Inventory.loaded_meta.get("robots",{})
		return loaded.duplicate(true) if loaded is Dictionary else {}
	return {"next_raid":next_raid,"kills":kills,"raids":raids,"stand_down":stand_down,"nova":_nova.save_state() if is_instance_valid(_nova) else {}}
static func _number(value: Variant, fallback: float, low: float, high: float) -> float:
	return clampf(float(value),low,high) if (value is int or value is float) and is_finite(float(value)) else fallback
func restore_state(data: Variant) -> void:
	if not data is Dictionary: return
	next_raid = maxf(40.0,_number(data.get("next_raid"),RAID_FIRST,0,900))
	kills = int(_number(data.get("kills"),0,0,1000000))
	raids = int(_number(data.get("raids"),0,0,1000000))
	stand_down = _number(data.get("stand_down"),0,0,7200)

## On a night without a moon the scouts have no light to search by.
func _moonless() -> bool:
	var moon := preload("res://scripts/moon_calendar.gd")
	var sky := get_tree().current_scene.get_node_or_null("Sky3D") if get_tree().current_scene!=null else null
	if sky==null: return false
	var hour := float(sky.get("current_time"))
	return (hour>20.0 or hour<4.5) and moon.lit(moon.phase_now)<.10
## Inside the Lantern Grove there is nothing for them to pick up.
func _hidden() -> bool:
	for grove in get_tree().get_nodes_in_group("lantern_grove"):
		if grove.inside(player.global_position): return true
	return false
