extends CharacterBody3D
const TERRAIN := preload("res://scripts/underwater_terrain.gd")
const DATA := preload("res://scripts/animal_data.gd")
const RIG := preload("res://scripts/animal_rig.gd")
const FISH := preload("res://scripts/fish_visual.gd")
var species := "Fish"
var creature_id := ""
var health := 20.0
var home := Vector3.ZERO
var school_centre := Vector3.ZERO
var school_offset := Vector3.ZERO
var respawn := 0.0
var _time := 0.0
var _alarm := 0.0
var _tick := 0.0
var _player: Node3D
var _model: Node3D
var _rig: RefCounted
var _body: MeshInstance3D
var _stride_phase:=0.0
var _turn_rate:=0.0
var _desired_velocity:=Vector3.ZERO
var _size:=1.0
var _phase:=0.0
var _beat:=0.0
var _pause:=0.0
var _next_pause:=4.0
var _knock:=Vector3.ZERO
var _rng:=RandomNumberGenerator.new()
var _lunge:=0.0
var _sated:=0.0
func maximum_health() -> float:return DATA.health(species)

func _ready() -> void:
	add_to_group("huntable_animal");add_to_group("dive_creature")
	collision_layer=2;collision_mask=1
	health=maximum_health()
	var collider:=CollisionShape3D.new();var sphere:=SphereShape3D.new();sphere.radius=.32 if species=="Fish" else (.60 if species in ["Ray","Angler"] else (.38 if species=="Turtle" else .24));collider.shape=sphere;add_child(collider)
	if species=="Fish":
		_model=FISH.create(.445,true);_model.scale=Vector3.ONE*1.3;add_child(_model)
		_body=_model.get_child(0) as MeshInstance3D
	else:
		# The model hangs in its own node so that size, lean and dive tilt stay
		# apart from the skeleton's own root.
		_model=Node3D.new();add_child(_model)
		var skinned:=RIG.create(species);_model.add_child(skinned)
		_rig=RIG.new(skinned,species)
		match species:
			# Walkers stand on the sea floor, under their collision ball.
			"Crab":skinned.position.y=-.2;skinned.rotation.y=PI*.5;_model.scale=Vector3.ONE*1.2
			"Octopus":skinned.position.y=-.2;_model.scale=Vector3.ONE
			"Turtle":skinned.position.y=-.11;_model.scale=Vector3.ONE*.95
			"Ray":_model.scale=Vector3.ONE*1.1
			"Eel":_model.scale=Vector3.ONE*.95
			"Angler":
				_model.scale=Vector3.ONE*1.5
				var lamp:=OmniLight3D.new();lamp.light_color=Color(.45,1.0,.82);lamp.omni_range=6.0;lamp.light_energy=1.6;lamp.position=Vector3(0,.26,-.64);lamp.distance_fade_enabled=true;lamp.distance_fade_begin=26.0;skinned.add_child(lamp)
	for part in _model.find_children("*","MeshInstance3D",true,false):
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;part.visibility_range_end=110
		part.material_overlay=preload("res://scripts/survival_animal.gd").night_outline()
	_player=get_tree().get_first_node_in_group("player") as Node3D
	# No two alike: size, beat and pauses differ.
	_rng.seed=hash(creature_id) if not creature_id.is_empty() else randi()
	_size=_rng.randf_range(.88,1.14);_model.scale*=_size
	_phase=_rng.randf()*TAU;_time=_rng.randf()*20.0;_beat=_phase;_next_pause=_rng.randf_range(2.0,9.0)

## Swimming and walking poses; the beat follows the speed.
func _pose(delta: float,pace: float,turned: float) -> void:
	if species=="Fish":
		if _body!=null:_body.set_instance_shader_parameter("beat_phase",_beat)
		return
	var bend:=clampf(-turned*.1,-.16,.16)
	match species:
		"Grouper":
			_rig.spine_wave(["spine1","spine2","fluke"],[.09,.17,.30],_beat,clampf(.3+pace*.7,.3,1.2),bend)
			_rig.turn("head",0,-sin(_beat+1.0)*.03-bend)
			# Gulping water through the big mouth.
			_rig.turn("jaw",-maxf(0.0,sin(_time*2.4+_phase))*.16-(.35 if _alarm>5.0 else 0.0))
			var scull:=sin(_time*5.0+_phase)*(1.0-clampf(pace,0.0,.8))
			_rig.turn("fin_l",0,.25+scull*.3,0);_rig.turn("fin_r",0,-.25+scull*.3,0)
		"Ray":
			var swell:=clampf(.55+pace*.5,.5,1.2)
			for side in [["l",-1.0],["r",1.0]]:
				for part in 3:
					_rig.turn("wing_%s%d"%[side[0],part+1],0,0,float(side[1])*sin(_beat*.55-part*.75)*(.13+part*.09)*swell-bend*.3)
			_rig.shift("hips",Vector3(0,-sin(_beat*.55)*.03*swell,0))
			_rig.spine_wave(["tail1","tail2","tail3"],[.05,.08,.1],_beat*.3,1.0,bend)
		"Eel":
			_rig.spine_wave(["spine1","spine2","spine3","spine4","fluke"],[.16,.24,.32,.38,.42],_beat*.6,clampf(.55+pace*.5,.5,1.2),bend)
			_rig.turn("head",0,-sin(_beat*.6+1.0)*.10-bend);_rig.turn("jaw",-.10-maxf(0.0,sin(_time*1.7+_phase))*.22)
		"Angler":
			_rig.spine_wave(["spine1","spine2","fluke"],[.08,.18,.34],_beat*.8,clampf(.35+pace*.7,.3,1.3),bend)
			var gape:=1.0 if _alarm>0 or _lunge>0 else 0.0
			_rig.turn("jaw",-.12-maxf(0.0,sin(_time*.9+_phase))*.10-gape*.5);_rig.turn("head",gape*.18,0)
			_rig.turn("lure_a",sin(_time*1.1)*.10,sin(_time*.8+_phase)*.18);_rig.turn("lure_b",sin(_time*1.7)*.16,sin(_time*1.3)*.24)
			for side in [["l",-1.0],["r",1.0]]:_rig.turn("fin_%s"%side[0],0,float(side[1])*sin(_time*4.0+float(side[1]))*.35)
		"Turtle":
			var stroke:=_beat*.5
			for index in 4:
				var side:=-1.0 if index%2==0 else 1.0
				if index<2:
					# Front flippers fly: down and back, then feathered forward and up.
					_rig.turn("leg%d_a"%index,cos(stroke)*.3,side*sin(stroke+1.2)*.25,side*sin(stroke)*.55)
					_rig.turn("leg%d_b"%index,cos(stroke-.8)*.25,0,side*sin(stroke-.9)*.35)
				else:
					_rig.turn("leg%d_a"%index,0,side*(-.35+bend*side*2.0),side*sin(stroke+2.0)*.15)
					_rig.turn("leg%d_b"%index,0,0,side*sin(stroke+1.2)*.12)
			_rig.turn("neck",sin(stroke+.5)*.05,-bend*2.0);_rig.turn("jaw",-maxf(0.0,sin(_time*1.3+_phase))*.08)
			_rig.shift("hips",Vector3(0,-sin(stroke)*.015,0))
		"Crab":
			var moving:=clampf(pace/.2,0.0,1.0)
			_stride_phase=fposmod(_stride_phase+pace*delta/maxf(.12*_model.scale.x,.05),1.0)
			_rig.walk(_stride_phase,.12,0.0,moving,Vector3.RIGHT,.03,delta)
			var up:=1.0 if _alarm>0 else 0.0
			for side in [["l",-1.0],["r",1.0]]:
				var s: float=side[1]
				var pick:=maxf(0.0,sin(_time*3.0+_phase+s*1.6))*(1.0-moving)*(1.0-up)
				_rig.turn("claw_%s_a"%side[0],up*.6-pick*.12,s*(up*.35-pick*.2))
				_rig.turn("claw_%s_b"%side[0],up*.25+pick*.2,-s*pick*.3)
				_rig.turn("claw_%s_d"%side[0],0,0,-s*(up*.45+pick*.25))
				_rig.turn("eye_%s"%side[0],0,s*sin(_time*1.1+_phase)*.12,0)
		"Octopus":
			var moving:=clampf(pace/.25,0.0,1.0)
			var breath:=sin(_time*1.8+_phase)
			_rig.swell("mantle",Vector3(1.0+breath*.05,1.0+breath*.03,1.0+breath*.05))
			_rig.turn("mantle",-.25*moving+breath*.03,sin(_time*.6)*.1,0)
			_rig.shift("hips",Vector3(0,absf(sin(_time*3.0+_phase))*.02*moving,0))
			for index in 8:
				# Each arm curls on its own, faster and deeper while crawling.
				var wave:=_time*(1.3+moving*2.4)-index*2.4
				var reach:=.6+moving*.6
				_rig.turn("arm%d_a"%index,maxf(0.0,sin(wave))*.10*moving,sin(wave)*.10*reach)
				_rig.turn("arm%d_b"%index,maxf(0.0,sin(wave-1.0))*.16*moving,sin(wave-1.1)*.22*reach)
				_rig.turn("arm%d_c"%index,maxf(0.0,sin(wave-2.0))*.25,sin(wave-2.2)*.45*reach)

## A suit power hit: one kills an ordinary creature, a big one takes two.
func take_power(amount: float,from: Vector3) -> void:
	if amount<=0 or respawn>0:return
	var push:=global_position-from
	_knock=(push.normalized() if push.length_squared()>.001 else Vector3.BACK)*4.0
	take_projectile_damage(DATA.power_damage(species,amount),get_tree().get_first_node_in_group("player"))

const IN_VIEW:=preload("res://scripts/in_view.gd")
var _turns:=0
var _frame:=0
var _held:=0.0
var _owed:=0.0
var _seen:=true
var _asleep:=0                      # steps to leave out while the player is far away
var _slept:=0.0
func _physics_process(delta: float) -> void:
	if _asleep>0:_asleep-=1;_slept+=delta;return
	if _slept>0.0:delta+=_slept;_slept=0.0
	_time+=delta;_alarm=maxf(0,_alarm-delta)
	if respawn>0:
		respawn=maxf(0,respawn-delta)
		if respawn<=0 and _player!=null and home.distance_to(_player.global_position)<90.0:respawn=5.0
		if respawn<=0:health=maximum_health();visible=true;collision_layer=2;global_position=home
		return
	if _player==null:return
	if global_position.distance_squared_to(_player.global_position)>10000:_asleep=6;return
	# Near ones in the picture move in every frame, the others take turns with longer steps.
	var distance:=global_position.distance_squared_to(_player.global_position)
	var seen:=IN_VIEW.seen(self,global_position);var fresh:=seen and not _seen;_seen=seen
	_turns+=1;_owed+=delta
	var every:=1 if fresh or _knock!=Vector3.ZERO or _lunge>0 else ((2 if distance<64.0 else 6) if not seen else (1 if distance<196.0 else (2 if distance<900.0 else 4)))
	if (_turns+get_instance_id())%every!=0:return
	delta=minf(_owed,.2);_owed=0.0
	_held+=delta;_frame+=1
	var pace:=velocity.length()
	# The beat follows the speed, so a fleeing fish really works its tail.
	_beat=fposmod(_beat+delta*(4.0+pace*5.0),TAU*64.0)
	var walker:=species in ["Crab","Octopus"]
	var turned:=_turn_rate
	_turn_rate=0.0
	# Beyond 25 m the pose only refreshes every third frame.
	if seen and distance<625.0 or _frame%3==0:_pose(_held,pace,turned);_held=0.0
	_tick+=delta
	if _tick>=.1:
		_steer();_tick=0
	# Steering stays bounded at 10 Hz, while real collision/motion runs every physics frame.
	# Speed builds up and the course bends at a limited rate: nothing snaps round.
	var wanted:=_desired_velocity.length()
	var speed:=move_toward(pace,wanted,delta*(3.0 if _alarm>0 else .9))
	var course:=velocity/pace if pace>.001 else (_desired_velocity/wanted if wanted>.001 else -global_basis.z)
	if wanted>.001:
		var aim:=_desired_velocity/wanted
		var angle:=course.angle_to(aim)
		if angle>.001:
			var axis:=course.cross(aim)
			axis=axis.normalized() if axis.length_squared()>.000001 else Vector3.UP
			course=course.rotated(axis,minf(angle,delta*(3.5 if _alarm>0 else 1.8)))
	velocity=course*speed+_knock
	# move_and_slide() knows one physics step only; a longer turn moves as far.
	var steps:=clampf(delta*Engine.physics_ticks_per_second,1.0,6.0)
	velocity*=steps;move_and_slide();velocity/=steps
	velocity-=_knock
	_knock=_knock.move_toward(Vector3.ZERO,delta*12.0)
	if not walker:
		# Never pressed into (or through) the ground where the sea is shallow.
		var bed:=TERRAIN.surface_height(Vector2(global_position.x,global_position.z))+.4
		if bed>TERRAIN.MARINE_CEILING:_desired_velocity=global_position.direction_to(home)*1.6
		global_position.y=minf(global_position.y,maxf(TERRAIN.MARINE_CEILING,minf(bed,-1.2)))
	if pace>.08:
		var before:=rotation.y
		rotation.y=lerp_angle(rotation.y,DATA.heading_of(velocity),1-exp(-delta*4))
		_turn_rate=angle_difference(before,rotation.y)/maxf(delta,.001)
		if not walker:
			var ease:=1-exp(-delta*3)
			# Lean into the turn and nose up or down with the climb.
			_model.rotation.z=lerpf(_model.rotation.z,clampf(angle_difference(before,rotation.y)/maxf(delta,.001)*speed*.25,-.45,.45),ease)
			if species in ["Fish","Grouper","Ray","Turtle","Eel","Angler"]:_model.rotation.x=lerp_angle(_model.rotation.x,asin(clampf(velocity.normalized().y,-.7,.7)),ease)

func _steer() -> void:
	var target:=home+Vector3(sin(_time*.18+home.x)*4.5,sin(_time*.37)*.9 if species!="Crab" else 0.0,cos(_time*.16+home.z)*4.5)
	if species=="Fish":
		var phase:=float(get_parent().get("_swim_time"))*.12
		target=school_centre+Vector3(sin(phase)*9,sin(phase*.7)*.6,cos(phase)*9)+Basis(Vector3.UP,phase-PI/2)*school_offset
	var titan:=DATA.titan_near(get_tree(),global_position)
	if _alarm>0:target=home+(_player.global_position.direction_to(global_position))*6
	if titan!=null:target=global_position+titan.global_position.direction_to(global_position)*8
	if species in ["Crab","Octopus"]:
		var world:=get_parent()
		target.y=float(world.call("surface_height",Vector2(target.x,target.z)))+.22
	else:
		# Hunting/fleeing must not pull diving fauna toward the air above waves.
		target.y=minf(target.y,TERRAIN.MARINE_CEILING)
	var direction:=global_position.direction_to(target)
	var speed:=.32 if species=="Octopus" else (1.1 if species!="Crab" else .4)
	# Now and then it stops to feed or hang in the current.
	_next_pause-=.1
	if _next_pause<=0:
		_pause=_rng.randf_range(.8,3.5 if species in ["Crab","Octopus"] else 1.6);_next_pause=_rng.randf_range(4.0,12.0)
	_pause=maxf(0,_pause-.1)
	if _pause>0 and _alarm<=0 and titan==null:speed*=0.0 if species in ["Crab","Octopus"] else .25
	if species=="Angler" and _hunt():return
	_desired_velocity=direction*speed*(1.65 if _alarm>0 or titan!=null else 1.0)

## The changed anglerfish lies still behind its light and strikes what comes
## near: one bite, then it sinks back and waits.
func _hunt() -> bool:
	_sated=maxf(0,_sated-.1);_lunge=maxf(0,_lunge-.1)
	if _player==null or not bool(_player.get("is_swimming")) or Stats.health<=0 or _sated>0:return false
	var apart:=global_position.distance_to(_player.global_position)
	if apart>(8.0 if _alarm<=0 else 14.0):return false
	_lunge=.5
	_desired_velocity=global_position.direction_to(_player.global_position)*(3.4 if apart<5.0 else 1.3)
	if apart<1.5:
		_sated=9.0;_lunge=0.0
		if _player.has_method("take_shark_damage"):_player.call("take_shark_damage",9.0)
	return true

func take_damage(amount: float, actor: Node=null) -> void:
	if amount<=0 or respawn>0:return
	if is_instance_valid(actor):actor.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick_action("water"),-5.0,global_position)
	if health<=amount:
		var item:="Fish" if species in ["Fish","Ray","Grouper","Eel","Angler"] else ("Raw Crab" if species=="Crab" else "Raw Meat")
		var service:=actor.get_node_or_null("SurvivalServices") if is_instance_valid(actor) else null
		if service!=null:
			service.drop_items([{"item":item,"count":2 if species=="Grouper" else 1}],global_position,species)
			health=0;respawn=600;visible=false;set_deferred("collision_layer",0);actor._queue_save()
			var progression:=get_tree().get_first_node_in_group("survival_progression")
			if progression!=null:progression.record("hunt:"+species)
			return
		if not Inventory.try_exchange({},{item:1}):
			if actor!=null:actor.call("_hud_toast","BAG FULL · CREATURE RETAINED")
			return
		Inventory.notify_pickup(item,1)
		if actor!=null:actor.call("play_action","grab",.6,global_position,item);actor.call("_queue_save")
		visible=false;collision_layer=0;respawn=600.0;health=0
		var progress:=get_tree().get_first_node_in_group("survival_progression")
		if progress!=null:progress.call("record","hunt:"+species)
	else:health-=amount;_alarm=6

func take_projectile_damage(amount: float,actor: Node=null) -> void:
	if amount<=0 or respawn>0:return
	if is_instance_valid(actor):actor.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick_action("water"),-5.0,global_position)
	if health>amount:health-=amount;_alarm=6;return
	var service:=actor.get_node_or_null("SurvivalServices") if is_instance_valid(actor) else null
	if service==null:take_damage(amount,actor);return
	var item:="Fish" if species in ["Fish","Ray","Grouper","Eel","Angler"] else ("Raw Crab" if species=="Crab" else "Raw Meat")
	service.call("drop_items",[{"item":item,"count":2 if species=="Grouper" else 1}],global_position,species)
	health=0;respawn=600;visible=false;set_deferred("collision_layer",0)
	actor.call("_hud_toast","HUNTED "+species.to_upper()+" · COLLECT FLOATING LOOT")
	actor.call("_queue_save")
	var progress:=get_tree().get_first_node_in_group("survival_progression")
	if progress!=null:progress.call("record","hunt:"+species)

## What this animal gives when taken whole (by harpoon or net).
func loot() -> Dictionary:
	if respawn>0:return {}
	return {"item":"Fish" if species in ["Fish","Ray","Grouper","Eel","Angler"] else ("Raw Crab" if species=="Crab" else "Raw Meat"),"count":2 if species=="Grouper" else 1}

## Taken off on a line or in a net: gone until it respawns. The caller hauls the
## returned model in and puts the item in the bag.
func take_catch() -> Dictionary:
	var taken:=loot()
	if taken.is_empty():return taken
	var visual:=_model.duplicate() as Node3D
	visual.position=Vector3.ZERO
	taken["visual"]=visual;taken["species"]=species
	health=0;respawn=600.0;visible=false;collision_layer=0
	return taken

## A harpoon bolt: {} while it lives through the hit, else the catch.
func take_harpoon(amount: float,actor: Node=null) -> Dictionary:
	if amount<=0 or respawn>0:return {}
	if is_instance_valid(actor):actor.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick_action("water"),-5.0,global_position)
	if health>amount:health-=amount;_alarm=6;return {}
	return take_catch()

## Passing visitors (SeaLife brings them) are not written to the save.
var visitor:=false
func save_state() -> Dictionary: return {"health":health,"respawn":respawn}
func restore_state(data: Dictionary) -> void:
	health=clampf(float(data.get("health",maximum_health())),0,maximum_health())
	respawn=clampf(float(data.get("respawn",0)),0,600)
	if health<=0:respawn=maxf(1,respawn)
	visible=respawn<=0;collision_layer=2 if visible else 0
