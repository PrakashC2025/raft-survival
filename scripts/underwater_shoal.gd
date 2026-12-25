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
	batch.use_custom_data=true;batch.mesh=FISH.mesh();batch.instance_count=COUNT
	# Slim runners in the open, deep-bodied reef fish round the garden.
	_shape=[Vector3(.95,1.55,.80),Vector3(1.0,1.18,.95),Vector3.ONE,Vector3.ONE,Vector3(.9,1.0,1.18)][species] if not follow_diver else Vector3.ONE
	for fish in COUNT:
		var pigment: int = posmod(species+1+fish%3,5) if fish%5==0 else species
		batch.set_instance_color(fish,colours[pigment].lerp(Color.WHITE,float(fish%4)*.045))
		_phase.append(randf()*TAU)
	var material:=ShaderMaterial.new();material.shader=preload("res://shaders/underwater_fish.gdshader")
	material.set_shader_parameter("schooling",true)
	draw.multimesh=batch;draw.material_override=material;draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;draw.visibility_range_end=110;add_child(draw);_parts.append(draw);_base.append(Transform3D.IDENTITY)
	_settle();_draw_fish()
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
		var calm:=not _flee
		_flee=actor.distance_squared_to(_centre)<64
		if _flee and calm:_rush()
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
	_swim(delta)
	_draw_fish()
func _draw_fish() -> void:
	for fish in COUNT:
		var tf:=fish_transform(fish)
		if not _taken.is_empty() and float(_taken.get(fish,0.0))>_time:tf=tf.scaled_local(Vector3.ONE*.001)
		for part in _parts.size():
			_parts[part].multimesh.set_instance_transform(fish,tf*_base[part])
			if fish<_beat.size():_parts[part].multimesh.set_instance_custom_data(fish,Color(_beat[fish],_effort[fish],0,0))

## A net takes one fish from inside `radius` of a point.
func take_nearby(at: Vector3, radius: float) -> bool:
	if not visible:return false
	var local:=to_local(at)
	if local.distance_to(_centre)>radius+6.0:return false
	for fish in COUNT:
		if float(_taken.get(fish,0.0))<=_time and fish_transform(fish).origin.distance_squared_to(local)<=radius*radius:
			_taken[fish]=_time+90.0;return true
	return false

## Every fish swims for itself, by the rules real schools follow: keep near the
## others, take their heading, never touch, and break away from a hunter. It
## beats its tail in bursts and glides between them.
var _at: PackedVector3Array=[]
var _vel: PackedVector3Array=[]
var _beat: PackedFloat32Array=[]
var _effort: PackedFloat32Array=[]
var _fright: PackedFloat32Array=[]
var _shape:=Vector3.ONE
var _turn:=0
## How closely the school packs: 1 loose, below that a tight ball.
var pack:=1.0

## The soft rush of many tails as the school breaks away.
var _voice: AudioStreamPlayer3D
func _rush() -> void:
	if _time<3.0:return
	if _voice==null:
		_voice=AudioStreamPlayer3D.new();_voice.unit_size=6.0;_voice.max_distance=24.0;_voice.volume_db=-7.0;add_child(_voice)
	if _voice.playing:return
	_voice.stream=preload("res://scripts/contact_audio.gd").pick_action("fish_dart");_voice.position=_centre;_voice.pitch_scale=randf_range(.92,1.08);_voice.play()

## Something shook the sea: every fish bolts at once.
func alarm() -> void:
	_rush()
	for fish in _fright.size():_fright[fish]=1.0

func _settle() -> void:
	_at.resize(COUNT);_vel.resize(COUNT);_beat.resize(COUNT);_effort.resize(COUNT);_fright.resize(COUNT)
	var frame:=Basis.looking_at(_forward,Vector3.UP)
	for fish in COUNT:
		_at[fish]=_centre+frame*_slot(fish)
		_vel[fish]=(_forward+frame*Vector3(randf_range(-.4,.4),randf_range(-.12,.12),0)).normalized()*1.1
		_beat[fish]=randf()*TAU;_effort[fish]=.5;_fright[fish]=0.0

func _slot(fish: int) -> Vector3:
	var spread:=sqrt((fish+.5)/COUNT)*pack;var turn:=fish*2.39996
	return Vector3(cos(turn)*spread*2.6,sin(fish*1.7)*.9*pack,sin(turn)*spread*3.4)

func _swim(delta: float) -> void:
	delta=minf(delta,.1)
	var frame:=Basis.looking_at(_forward,Vector3.UP)
	var hunter:=to_local(_player.global_position) if is_instance_valid(_player) else Vector3.INF
	var ceiling:=(-1.0 if follow_diver else TERRAIN.MARINE_CEILING)-global_position.y
	_turn=(_turn+1)%3
	for fish in COUNT:
		var at:=_at[fish];var velocity:=_vel[fish]
		# A third of the school thinks each frame; all of it moves every frame.
		if fish%3==_turn:
			var step:=delta*3.0
			var home:=_centre+frame*_slot(fish)+Vector3(sin(_time*.55+_phase[fish]),sin(_time*.8+_phase[fish]*1.3)*.35,cos(_time*.47+_phase[fish]*.7))*.55
			var pull:=(home-at)*.85+(_forward*1.1-velocity)*.6
			for near in 3:
				var other:=(fish*7+near*11+_turn*5+int(_time*4.0))%COUNT
				if other==fish:continue
				var gap:=at-_at[other];var distance:=gap.length()
				if distance<.62 and distance>.001:pull+=gap/distance*(.62-distance)*9.0
				elif distance<2.2:pull+=(_vel[other]-velocity)*.25
				# Fear runs through a school from fish to fish.
				if _fright[other]>.55 and distance<2.4:_fright[fish]=maxf(_fright[fish],_fright[other]*.86)
			var from:=at-hunter;var reach:=from.length()
			if reach<3.4:_fright[fish]=1.0
			if _fright[fish]>.05 and reach<9.0:pull+=(from/maxf(reach,.1)+Vector3(0,.15,0))*_fright[fish]*9.0
			_fright[fish]=maxf(0.0,_fright[fish]-step*.7)
			velocity+=pull.limit_length(3.2+_fright[fish]*12.0)*step
			velocity.y*=.94
			velocity=velocity.limit_length(1.7+_fright[fish]*3.0)
			if velocity.length()<.35:velocity=velocity.normalized()*.35 if velocity.length()>.01 else _forward*.35
			_vel[fish]=velocity
		at+=velocity*delta;at.y=minf(at.y,ceiling)
		_at[fish]=at
		var pace:=velocity.length()
		var burst:=smoothstep(-.2,.5,sin(_time*1.7+_phase[fish]*3.0))
		_effort[fish]=lerpf(_effort[fish],clampf(pace*.35*burst+_fright[fish]*.9+.10,.1,1.3),1.0-exp(-delta*6.0))
		_beat[fish]=fposmod(_beat[fish]+delta*(5.0+pace*5.5)*(.35+_effort[fish]),TAU*64.0)

## Where one fish is and which way it faces: along its own course, banking.
func fish_transform(fish: int) -> Transform3D:
	var velocity:=_vel[fish] if fish<_vel.size() else _forward
	var heading:=velocity.normalized()
	if absf(heading.y)>.8:heading=(heading*Vector3(1,.5,1)).normalized()
	var look:=Basis.looking_at(heading,Vector3.UP)
	var lean:=clampf((velocity-_forward*1.1).dot(look.x)*.25,-.4,.4)
	look=look*Basis(Vector3.FORWARD,lean)
	return Transform3D(look*Basis.from_scale(_shape*(.86+float(fish*7%11)*.035)),_at[fish] if fish<_at.size() else _centre)
