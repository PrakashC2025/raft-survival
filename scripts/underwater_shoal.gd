extends Node3D
## Fixed instanced fish pool: 10 Hz school steering, smooth nearby transforms.
const TERRAIN:=preload("res://scripts/underwater_terrain.gd")
const COUNT:=32
const FISH:=preload("res://scripts/fish_visual.gd")
var _phase:Array[float]=[]
@export var follow_diver:=false
var _parts:Array[MultiMeshInstance3D]=[]
var _base:Array[Transform3D]=[]
var _player:Node3D
var _time:=0.0
var _tick:=0.0
var _centre:=Vector3(0,0,9)
var _target:=Vector3(0,0,9)
var _forward:=Vector3.RIGHT
var _desired:=Vector3.RIGHT
var _flee:=false
var _light_tick:=1.0
## Fish taken by a net: index to the school time when it has swum back.
var _taken: Dictionary={}
func _ready() -> void:
	add_to_group("underwater_shoal")
	_player=get_tree().get_first_node_in_group("player") as Node3D
	var species:=4 if str(name).contains("DeepCity") else (1 if str(name).contains("SunkenHarbour") else 0)
	var colours:=[Color(1.0,1.0,1.0),Color(1.0,.80,.42),Color(.70,.98,1.0),Color(.70,.82,1.0),Color(.80,.84,.86)]
	# One draw batch of the shared realistic fish mesh (body and fins).
	var draw:=MultiMeshInstance3D.new();var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.use_colors=true
	batch.mesh=FISH.mesh();batch.instance_count=COUNT
	for fish in COUNT:
		var pigment: int = posmod(species+1+fish%3,5) if fish%5==0 else species
		batch.set_instance_color(fish,colours[pigment].lerp(Color.WHITE,float(fish%4)*.045))
		_phase.append(randf()*TAU)
	var material:=ShaderMaterial.new();material.shader=preload("res://shaders/underwater_fish.gdshader")
	draw.multimesh=batch;draw.material_override=material;draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;draw.visibility_range_end=110;add_child(draw);_parts.append(draw);_base.append(Transform3D.IDENTITY)
	_draw_fish()
func _process(delta:float) -> void:
	_time+=delta;_tick+=delta;_light_tick+=delta
	if follow_diver and is_instance_valid(_player):
		var camera:=_player.get("camera") as Camera3D
		var forward: Vector3=-camera.global_basis.z if camera!=null else Vector3.FORWARD
		forward.y=0;forward=forward.normalized()
		var nearby:=_player.global_position+forward*10.0
		var bed:=TERRAIN.surface_height(Vector2(nearby.x,nearby.z))+3.0
		# Shallows and islands have no room for a school: it waits in deep water.
		if bed<-2.5:
			nearby.y=clampf(_player.global_position.y-1.5,bed,-2.5)
			global_position=global_position.move_toward(nearby,delta*1.4)
		global_position.y=minf(global_position.y,-2.5)
	visible=is_instance_valid(_player) and _player.global_position.distance_squared_to(global_position)<12100
	if not visible:return
	if _light_tick>=1.0:
		_light_tick=0
		var ocean:=get_tree().get_first_node_in_group("ocean")
		var daylight:=1.0-float(ocean.get("_last_night")) if ocean!=null else 1.0
		for part in _parts:
			(part.material_override as ShaderMaterial).set_shader_parameter("daylight",daylight)
			# Low profile and low-memory phones draw a smaller school.
			part.multimesh.visible_instance_count = 20 if GameSettings.profile_index()==1 else COUNT
	if _tick>=.1:
		_tick=0
		var phase:=_time*.12
		var wanted:=Vector3(sin(phase)*9,sin(_time*.17)*.6,cos(phase)*9)
		var actor:=_player.global_position-global_position
		_flee=actor.distance_squared_to(_centre)<64
		if _flee:wanted+=(_centre-actor).normalized()*5.0
		var world_point:=global_position+wanted
		var ceiling:= -1.5 if follow_diver else TERRAIN.MARINE_CEILING-1.5
		wanted.y=clampf(wanted.y,TERRAIN.surface_height(Vector2(world_point.x,world_point.z))+1.4-global_position.y,ceiling-global_position.y)
		var direction:=(_target.direction_to(wanted))
		if direction.length_squared()>.1:
			var query:=PhysicsRayQueryParameters3D.create(global_position+_centre,global_position+_centre+direction*4.5,1)
			var hit:=get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty():wanted=_centre+Vector3(hit.normal).slide(Vector3.UP)*3.0+Vector3.UP*.8
			_desired=(_centre.direction_to(wanted))
		wanted.y=minf(wanted.y,ceiling-global_position.y)
		_target=wanted
	_centre=_centre.move_toward(_target,delta*(2.0 if _flee else 1.1))
	_forward=_forward.lerp(_desired,1.0-exp(-delta*1.8)).normalized()
	_draw_fish()
func _draw_fish() -> void:
	for fish in COUNT:
		var tf:=fish_transform(fish)
		if not _taken.is_empty() and float(_taken.get(fish,0.0))>_time:tf=tf.scaled_local(Vector3.ONE*.001)
		for part in _parts.size():_parts[part].multimesh.set_instance_transform(fish,tf*_base[part])

## A net takes one fish from inside `radius` of a point.
func take_nearby(at: Vector3, radius: float) -> bool:
	if not visible:return false
	var local:=to_local(at)
	if local.distance_to(_centre)>radius+6.0:return false
	for fish in COUNT:
		if float(_taken.get(fish,0.0))<=_time and fish_transform(fish).origin.distance_squared_to(local)<=radius*radius:
			_taken[fish]=_time+90.0;return true
	return false

## Where one fish is and which way it faces. A loose oval school (sunflower
## spread); each fish weaves around its own place and faces the way it is
## actually moving (the school's heading plus its own weave), so fish turn
## and bank one by one instead of the school turning as one block.
func fish_transform(fish: int) -> Transform3D:
	var orientation:=Basis.looking_at(_forward,Vector3.UP)
	var school_speed:=2.0 if _flee else 1.1
	var spread:=sqrt((fish+.5)/COUNT);var turn:=fish*2.39996
	var slot:=Vector3(cos(turn)*spread*2.6,sin(fish*1.7)*.9,sin(turn)*spread*3.4)
	var p:=_phase[fish] if fish<_phase.size() else 0.0
	var a:=_time*.55+p;var b:=_time*.8+p*1.3;var c:=_time*.47+p*.7
	var weave:=Vector3(sin(a)*.45,sin(b)*.16,cos(c)*.40)
	var weave_speed:=Vector3(cos(a)*.55*.45,cos(b)*.8*.16,-sin(c)*.47*.40)
	var heading:=_forward*school_speed+orientation*weave_speed*1.6
	var look:=Basis.looking_at(heading.normalized(),Vector3.UP)
	# Bank into the turn a little.
	var sideways:=(orientation*weave_speed).dot(orientation.x)
	look=look*Basis(Vector3.FORWARD,clampf(-sideways*.9,-.35,.35))
	return Transform3D(look.scaled(Vector3.ONE*(.90+float(fish%5)*.09)),_centre+orientation*(slot+weave))
