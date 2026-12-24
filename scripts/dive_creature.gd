extends CharacterBody3D
const TERRAIN := preload("res://scripts/underwater_terrain.gd")
const DATA := preload("res://scripts/animal_data.gd")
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
var _legs: Array[Node] = []
var _tail: Node3D
var _desired_velocity:=Vector3.ZERO
var _leg_rest: Array[Vector3]=[]
var _size:=1.0
var _phase:=0.0
var _beat:=0.0
var _pause:=0.0
var _next_pause:=4.0
var _knock:=Vector3.ZERO
var _rng:=RandomNumberGenerator.new()
func maximum_health() -> float:return DATA.health(species)

func _ready() -> void:
	add_to_group("huntable_animal");add_to_group("dive_creature")
	collision_layer=2;collision_mask=1
	health=maximum_health()
	var collider:=CollisionShape3D.new();var sphere:=SphereShape3D.new();sphere.radius=.32 if species=="Fish" else (.60 if species=="Ray" else (.38 if species=="Turtle" else .24));collider.shape=sphere;add_child(collider)
	_model=preload("res://scripts/fish_visual.gd").create(.445,true) if species=="Fish" else (preload("res://models/sea_turtle.glb") if species=="Turtle" else preload("res://models/shore_crab.glb")).instantiate() as Node3D
	if species=="Ray":_model.free();_model=preload("res://scripts/sea_fauna_visual.gd").ray()
	if species=="Grouper":_model.free();_model=preload("res://scripts/fish_visual.gd").create(.445,true)
	if species=="Octopus":_model.free();_model=preload("res://scripts/hunting_visual.gd").octopus()
	_model.scale=Vector3.ONE*(1.3 if species=="Fish" else 1.2);add_child(_model)
	if species=="Grouper":_model.scale=Vector3(2.4,2.8,2.8)
	_tail=_model.find_child("TailFin",true,false) as Node3D
	_legs=_model.find_children("Leg_*","Node3D",true,false)
	for leg in _legs:_leg_rest.append((leg as Node3D).rotation)
	for part in _model.find_children("*","MeshInstance3D",true,false):
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;part.visibility_range_end=110
		part.material_overlay=preload("res://scripts/survival_animal.gd").night_outline()
	_player=get_tree().get_first_node_in_group("player") as Node3D
	# No two alike: size, beat and pauses differ.
	_rng.seed=hash(creature_id) if not creature_id.is_empty() else randi()
	_size=_rng.randf_range(.88,1.14);_model.scale*=_size
	_phase=_rng.randf()*TAU;_time=_rng.randf()*20.0;_beat=_phase;_next_pause=_rng.randf_range(2.0,9.0)

## A suit power hit: one kills an ordinary creature, a big one takes two.
func take_power(amount: float,from: Vector3) -> void:
	if amount<=0 or respawn>0:return
	var push:=global_position-from
	_knock=(push.normalized() if push.length_squared()>.001 else Vector3.BACK)*4.0
	take_projectile_damage(DATA.power_damage(species,amount),get_tree().get_first_node_in_group("player"))

func _physics_process(delta: float) -> void:
	_time+=delta;_alarm=maxf(0,_alarm-delta)
	if respawn>0:
		respawn=maxf(0,respawn-delta)
		if respawn<=0 and _player!=null and home.distance_to(_player.global_position)<90.0:respawn=5.0
		if respawn<=0:health=maximum_health();visible=true;collision_layer=2;global_position=home
		return
	if _player==null or global_position.distance_squared_to(_player.global_position)>10000:return
	var pace:=velocity.length()
	# The beat follows the speed, so a fleeing fish really works its tail.
	_beat=fposmod(_beat+delta*(4.0+pace*5.0),TAU*64.0)
	if _tail!=null:_tail.rotation.y=sin(_beat)*(.14+minf(pace,2.0)*.05)
	var walker:=species in ["Crab","Octopus"]
	var moving:=clampf(pace/.25,0.0,1.0)
	for index in _legs.size():
		var leg:=_legs[index] as Node3D
		if species in ["Ray","Turtle"]:leg.rotation.z=sin(_beat*.45)*.28*(-1 if index%2==0 else 1)
		elif species=="Octopus":
			var phase:=_time*1.7-index*.8
			leg.rotation=_leg_rest[index]+Vector3(sin(phase)*.11,sin(phase*.8)*.09,cos(phase)*.045)
		else:leg.rotation.x=sin(_beat*1.6+index*PI)*.28*moving
	if species=="Octopus":_model.scale.y=1.2*_size*(1+sin(_time*1.8+_phase)*.03)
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
	move_and_slide()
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
		if not walker:
			var ease:=1-exp(-delta*3)
			# Lean into the turn and nose up or down with the climb.
			_model.rotation.z=lerpf(_model.rotation.z,clampf(angle_difference(before,rotation.y)/maxf(delta,.001)*speed*.25,-.45,.45),ease)
			if species in ["Fish","Grouper","Ray","Turtle"]:_model.rotation.x=lerp_angle(_model.rotation.x,asin(clampf(velocity.normalized().y,-.7,.7)),ease)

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
	_desired_velocity=direction*speed*(1.65 if _alarm>0 or titan!=null else 1.0)

func take_damage(amount: float, actor: Node=null) -> void:
	if amount<=0 or respawn>0:return
	if is_instance_valid(actor):actor.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick_action("water"),-5.0,global_position)
	if health<=amount:
		var item:="Fish" if species in ["Fish","Ray","Grouper"] else ("Raw Crab" if species=="Crab" else "Raw Meat")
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
	var item:="Fish" if species in ["Fish","Ray","Grouper"] else ("Raw Crab" if species=="Crab" else "Raw Meat")
	service.call("drop_items",[{"item":item,"count":2 if species=="Grouper" else 1}],global_position,species)
	health=0;respawn=600;visible=false;set_deferred("collision_layer",0)
	actor.call("_hud_toast","HUNTED "+species.to_upper()+" · COLLECT FLOATING LOOT")
	actor.call("_queue_save")
	var progress:=get_tree().get_first_node_in_group("survival_progression")
	if progress!=null:progress.call("record","hunt:"+species)

## What this animal gives when taken whole (by harpoon or net).
func loot() -> Dictionary:
	if respawn>0:return {}
	return {"item":"Fish" if species in ["Fish","Ray","Grouper"] else ("Raw Crab" if species=="Crab" else "Raw Meat"),"count":2 if species=="Grouper" else 1}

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

func save_state() -> Dictionary: return {"health":health,"respawn":respawn}
func restore_state(data: Dictionary) -> void:
	health=clampf(float(data.get("health",maximum_health())),0,maximum_health())
	respawn=clampf(float(data.get("respawn",0)),0,600)
	if health<=0:respawn=maxf(1,respawn)
	visible=respawn<=0;collision_layer=2 if visible else 0
