extends Node3D
## Skinned gulls with a jointed wing stroke, and a bounded huntable population.
const IN_VIEW := preload("res://scripts/in_view.gd")
const RIG := preload("res://scripts/animal_rig.gd")
const PICKUP: PackedScene = preload("res://scenes/food_pickup.tscn")
@export_range(1, 8, 1) var bird_count := 4
@export var orbit_radius := 10.0
@export var flight_height := 8.5
@export var follow_raft := false
@export var migrating := false
const MIGRATION_PERIOD := 75.0
const MIGRATION_PASS := 44.0
var _migration_anchor := Vector3.ZERO
var _migration_cycle := -1
var _raft: Node3D
var _time := 0.0
var _birds: Array[Dictionary] = []
var _destinations: Array[Vector3] = []
var FADE_START_DISTANCE := 80.0
var FADE_END_DISTANCE := 120.0
const GULL_CALLS: Array[AudioStream] = [preload("res://audio/gull_call1.wav"), preload("res://audio/gull_call2.wav")]
var _call_audio: AudioStreamPlayer3D
var _call_timer := 0.0

func _ready() -> void:
	_raft=get_tree().get_first_node_in_group("raft") as Node3D
	_migration_anchor=_raft.global_position if follow_raft and is_instance_valid(_raft) else global_position
	for island in get_tree().get_nodes_in_group("island"):
		if island is Node3D and (island as Node3D).global_position.distance_to(global_position) > 30:
			_destinations.append((island as Node3D).global_position)
	if _destinations.is_empty(): _destinations.append(global_position+Vector3(180,0,-130))
	_call_audio = AudioStreamPlayer3D.new()
	_call_audio.name = "GullCall"
	_call_audio.unit_size = 4.0
	_call_audio.attenuation_filter_cutoff_hz = 4000.0;_call_audio.attenuation_filter_db = -30.0
	_call_audio.max_distance = 60.0
	_call_audio.volume_db = -14.0
	_call_timer = randf_range(12.0, 40.0)
	for i in range(bird_count):
		var bird := Node3D.new()
		bird.name = "IslandBird_%02d" % i
		bird.add_to_group("no_collision")
		add_child(bird)
		var model := RIG.create("Bird")
		bird.add_child(model)
		for candidate in model.find_children("*", "MeshInstance3D", true, false):
			(candidate as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# A far gull is a few dark pixels, which read as a speck stuck in the sky.
			(candidate as MeshInstance3D).visibility_range_end = 135.0
		var target := Area3D.new()
		target.collision_layer = 2
		target.collision_mask = 0
		target.add_to_group("huntable_bird")
		target.set_meta("flock", self)
		target.set_meta("bird_index", i)
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.38
		shape.shape = sphere
		target.add_child(shape)
		bird.add_child(target)
		_birds.append({"root": bird, "target": target, "rig": RIG.new(model, "Bird"), "phase": TAU * float(i) / float(maxi(bird_count, 1)),
			"radius": orbit_radius + i % 2 * 2.0, "speed": 0.10 + i % 3 * 0.018,
			"height": flight_height + i % 2 * 1.2, "state": "flying", "cooldown": 0.0, "fall_speed": 0.0,
			"off": Vector3.ZERO, "push": Vector3.ZERO, "way": Vector3.ZERO, "scare": 0.0, "late": 0.0, "wait": 0.0,
			"origin": global_position, "travel": 0.0, "bank": 0.0, "flap": randf()*TAU})
		model.scale *= randf_range(.9,1.12)

	# Keep the flock's own children to the birds; the call player rides on the first bird.
	if not _birds.is_empty():
		(_birds[0]["root"] as Node3D).add_child(_call_audio)

func hit_bird(index: int) -> bool:
	if index < 0 or index >= _birds.size() or _birds[index]["state"] != "flying" or not (_birds[index].root as Node3D).visible:
		return false
	_birds[index]["state"] = "falling"
	_startle((_birds[index].root as Node3D).global_position,(_birds[index].root as Node3D).global_position+Vector3.DOWN)
	var actor:=get_tree().get_first_node_in_group("player")
	if actor!=null:actor.play_world_sfx(preload("res://scripts/contact_audio.gd").pick_action("body_impact"),-8.0,_birds[index].root.global_position)
	(_birds[index]["target"] as Area3D).set_deferred("collision_layer", 0)
	return true

func _physics_process(delta: float) -> void:
	_time += delta
	_update_calls(delta)
	_pass_age+=delta
	if migrating and (_migration_cycle<0 or _pass_age>MIGRATION_PERIOD and not _watched()):
		_pass_age=12.0 if _migration_cycle<0 else 0.0
		_migration_cycle+=1
		_migration_anchor=_raft.global_position if follow_raft and is_instance_valid(_raft) else global_position
	if migrating and _passing and _pass_age>=MIGRATION_PASS:_passing=_watched()   # followed, they fly on
	elif migrating and _pass_age<MIGRATION_PASS:_passing=true
	_watch_out()
	var eye := get_viewport().get_camera_3d()
	var tick := Engine.get_physics_frames()
	for data in _birds:
		var bird := data["root"] as Node3D
		if data["state"] == "resting":
			data["cooldown"] = float(data["cooldown"]) - delta
			if float(data["cooldown"]) <= 0.0:
				data["state"] = "flying"
				bird.visible = true
				(data["target"] as Area3D).collision_layer = 2
				for wing in ["neck","head","tail","wing_l1","wing_l2","wing_l3","wing_r1","wing_r2","wing_r3"]:(data.rig as RefCounted).turn(wing,0.0)
			continue
		if data["state"] == "falling":
			data["fall_speed"] = float(data["fall_speed"]) + 9.8 * delta
			var before := bird.global_position
			var after := before + Vector3.DOWN * float(data["fall_speed"]) * delta
			var ray := PhysicsRayQueryParameters3D.create(before, after + Vector3.DOWN * 0.12, 1)
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			bird.global_position = after
			bird.rotation.z += delta * 5.0
			bird.rotation.x = move_toward(bird.rotation.x, -.9, delta * 2.0)
			(data.rig as RefCounted).limp(.8)
			if not hit.is_empty() or after.y <= 0.1:
				var at: Vector3 = hit["position"] if not hit.is_empty() else Vector3(after.x, 0.15, after.z)
				var actor:=get_tree().get_first_node_in_group("player")
				if actor!=null and actor.has_node("SurvivalServices"):
					actor.get_node("SurvivalServices").drop_items([{"item":"Raw Bird","count":1}],at+Vector3.UP*.15,"Bird");actor._queue_save()
				else:
					var pickup := PICKUP.instantiate() as Node3D;pickup.set("item_name", "Raw Bird");pickup.set("amount", 1);get_tree().current_scene.add_child(pickup);pickup.global_position=at+Vector3.UP*.15
				bird.visible = false
				data["state"] = "resting"
				data["cooldown"] = randf_range(100.0, 180.0)
				data["fall_speed"] = 0.0
			continue
		# A bird beyond 60 m is a few pixels: it flies in every third step.
		data.wait = float(data.wait)+delta
		# Behind the player's back it does so from 25 m on.
		if eye != null and (tick+int(float(data["phase"])*7.0))%3 != 0:
			var apart := eye.global_position.distance_squared_to(bird.global_position)
			if apart>3600.0 or apart>625.0 and not IN_VIEW.seen(self,bird.global_position,6.0): continue
		var phase := _time * float(data["speed"]) + float(data["phase"])
		var step: float = data.wait;data.wait = 0.0
		_flee(data,step)
		var pos: Vector3 = flight_position(data,_time)+data.off;pos.y = maxf(pos.y,2.2)
		# A 3D node has no modulate property. Distance culling belongs on meshes;
		# flying birds must reappear when their route returns to the island.
		bird.visible=not migrating or _passing
		(data.target as Area3D).collision_layer=2 if bird.visible else 0
		bird.global_position = pos
		var ahead: Vector3 = flight_position(data,_time+0.25)+data.off+data.push*.25
		var tangent := (ahead-pos).normalized()
		var later: Vector3 = (flight_position(data,_time+0.75)+data.off+data.push*.75-ahead).normalized()
		var yaw := atan2(-tangent.x, -tangent.z)
		# Banks into the turn it is flying and pitches with its climb.
		var bank := clampf(angle_difference(yaw,atan2(-later.x,-later.z))*1.6,-.55,.55)
		data.bank = lerpf(float(data.bank),bank,1.0-exp(-delta*3.0))
		bird.rotation = Vector3(asin(clampf(tangent.y,-.6,.6))*.6, yaw, float(data.bank)+sin(phase * 2.0) * 0.04)
		# Wing beats come in bursts with glides between, faster when climbing.
		var burst := smoothstep(-.25,.35,sin(_time*.9+float(data["phase"])*3.0)+tangent.y*3.0)
		var panic := clampf((data.push as Vector3).length()/9.0,0.0,1.0);burst = maxf(burst,panic)
		data.flap = fposmod(float(data.flap)+step*(15.0+maxf(0.0,tangent.y)*14.0+13.0*panic),TAU)
		# Far birds are a few pixels: pose them every third frame.
		if eye == null or eye.global_position.distance_squared_to(pos) < 2500.0 or tick%3 == 0:
			(data.rig as RefCounted).flap(float(data.flap), burst)

func flight_position(data: Dictionary, at_time: float) -> Vector3:
	if migrating:
		var flight_cycle:=_migration_cycle
		var age:=_pass_age+at_time-_time
		var heading:=Vector3(cos(.4+flight_cycle*1.13),0,sin(.4+flight_cycle*1.13))
		var side:=Vector3(-heading.z,0,heading.x)
		var index:=_birds.find(data)
		var rank:=ceilf(float(index)/2.0)
		var wing:=(-1.0 if index%2 else 1.0)*rank*1.6
		return _migration_anchor+heading*(-140.0+280.0*age/MIGRATION_PASS-rank*1.4)+side*wing+Vector3.UP*(flight_height+sin(at_time*.6+float(data.phase))*.35)
	# Feed near shore, travel across water, then return; each bird has its own phase.
	if follow_raft and is_instance_valid(_raft):
		var sea_angle:=at_time*.14+float(data.phase)
		var centre:=_raft.global_position
		return centre+Vector3(cos(sea_angle)*float(data.radius),float(data.height)+sin(sea_angle*1.4)*1.2,sin(sea_angle)*float(data.radius))
	var cycle := fposmod(at_time/180.0+float(data["phase"])/TAU,1.0)
	var destination := _destinations[int(float(data["phase"])/TAU*bird_count)%_destinations.size()]
	var origin := global_position
	var center := origin
	var radius := float(data["radius"])
	var angle := at_time*0.10+float(data["phase"])
	if cycle >= 0.2 and cycle < 0.55:
		center = origin.lerp(destination,smoothstep(0.2,0.55,cycle))
	elif cycle >= 0.55 and cycle < 0.75:
		center = destination
	elif cycle >= 0.75:
		center = destination.lerp(origin,smoothstep(0.75,1.0,cycle))
	return Vector3(center.x+cos(angle)*radius,maxf(center.y,0)+float(data["height"])+sin(angle*2)*0.48,center.z+sin(angle)*radius)

func bird_velocity(index: int) -> Vector3:
	if index<0 or index>=_birds.size():return Vector3.ZERO
	return (flight_position(_birds[index],_time+.05)-flight_position(_birds[index],_time))/.05+_birds[index].push

var _pass_age:=0.0
var _passing:=true
var _watch:=0.0
## Somebody is near enough to see them go: nothing vanishes in front of an eye.
func _watched() -> bool:
	var eye:=get_viewport().get_camera_3d()
	if eye==null:return false
	for data in _birds:
		if data.state=="flying" and (data.root as Node3D).visible and eye.global_position.distance_to((data.root as Node3D).global_position)<150.0:return true
	return false

## Come close and the flock breaks up: most go to one side, each its own way.
func _watch_out() -> void:
	if Engine.get_physics_frames()%4!=0:return
	var actor:=get_tree().get_first_node_in_group("player") as Node3D
	if actor==null:return
	var suit:=actor.get_node_or_null("ExoSuit");var reach:=22.0 if suit!=null and suit.flying else 7.0
	for data in _birds:
		if data.state!="flying" or float(data.scare)>.4 or not (data.root as Node3D).visible:continue
		var at:=(data.root as Node3D).global_position
		if at.distance_to(actor.global_position)<reach:_startle(at,actor.global_position);return

func _startle(at: Vector3, threat: Vector3) -> void:
	var side:=1.0 if randf()<.5 else -1.0
	for data in _birds:
		var here:=(data.root as Node3D).global_position
		if data.state!="flying" or here.distance_to(at)>30.0:continue
		var away:=(here-threat)*Vector3(1,0,1);away=away.normalized() if away.length()>.3 else Vector3.RIGHT.rotated(Vector3.UP,randf()*TAU)
		var turn:=(side if randf()<.75 else -side)*randf_range(.25,1.35)
		data.way=(away.rotated(Vector3.UP,turn)+Vector3.UP*randf_range(-.12,.55)).normalized()*randf_range(12.0,20.0)
		data.scare=randf_range(2.2,4.2);data.late=here.distance_to(at)*.018+randf()*.14
	if _call_audio!=null and _call_audio.is_inside_tree() and not _call_audio.playing:
		_call_audio.global_position=at;_call_audio.stream=GULL_CALLS.pick_random();_call_audio.pitch_scale=randf_range(1.05,1.2);_call_audio.play()

func _flee(data: Dictionary, step: float) -> void:
	if float(data.scare)<=0.0 and (data.off as Vector3)==Vector3.ZERO:return
	if float(data.late)>0.0:data.late-=step
	elif float(data.scare)>0.0:
		data.scare-=step;data.push=(data.push as Vector3).lerp(data.way,1.0-exp(-step*3.2))
	else:
		data.push=(data.push as Vector3).lerp(-(data.off as Vector3).limit_length(4.0),1.0-exp(-step*.7))   # back to the others, unhurried
		if (data.off as Vector3).length()<.4 and (data.push as Vector3).length()<.5:data.off=Vector3.ZERO;data.push=Vector3.ZERO
	data.off+=(data.push as Vector3)*step


## Gulls call now and then from a random flying bird, so islands sound alive.
func _update_calls(delta: float) -> void:
	_call_timer -= delta
	if _call_timer > 0.0 or _call_audio == null or not _call_audio.is_inside_tree():
		return
	_call_timer = randf_range(28.0, 70.0)
	var flying: Array[Node3D] = []
	for data in _birds:
		var bird := data["root"] as Node3D
		if data["state"] == "flying" and bird.visible:
			flying.append(bird)
	if flying.is_empty():
		return
	_call_audio.global_position = flying.pick_random().global_position
	_call_audio.stream = GULL_CALLS.pick_random()
	_call_audio.pitch_scale = randf_range(0.9, 1.12)
	_call_audio.play()
