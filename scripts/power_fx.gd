extends Node3D
## What the suit's strong powers look like: streaks drawn into the chest before
## the beam, a pressure bubble when it leaves, two steady palm beams and a jet
## of fire. A fixed set of nodes, made while the game loads; nothing is created
## in a fight.
const BUBBLES := 3
var powers: Node
var effects: Node
var _bubbles: Array[Dictionary] = []
var _streaks: MultiMeshInstance3D
var _seeds := PackedVector3Array()
var _gather := 0.0
var _gather_time := .4
var _pair: Array[MeshInstance3D] = []
var _pair_left := 0.0
var _ends: Array = [Vector3.ZERO,Vector3.ZERO]
var _jet: CPUParticles3D
var _jet_left := 0.0

func build(owner_powers: Node, owner_effects: Node) -> void:
	powers = owner_powers;effects = owner_effects;top_level = true;name = "PowerFx"
	var ball := SphereMesh.new();ball.radius = 1.0;ball.height = 2.0;ball.radial_segments = 24;ball.rings = 12
	var glass := ShaderMaterial.new();glass.shader = preload("res://shaders/fx_bubble.gdshader")
	for unused in BUBBLES:
		var node := MeshInstance3D.new();node.mesh = ball;node.material_override = glass;node.visible = false;_plain(node);add_child(node)
		_bubbles.append({"node":node,"age":1.0,"time":1.0,"size":1.0})
	var many := MultiMesh.new();many.transform_format = MultiMesh.TRANSFORM_3D;many.mesh = effects._spindle(.012,.5);many.instance_count = 22
	_streaks = MultiMeshInstance3D.new();_streaks.multimesh = many;_streaks.material_override = effects.glow(Color(.55,.88,1,.9));_streaks.visible = false;_plain(_streaks)
	_streaks.custom_aabb = AABB(Vector3.ONE*-3,Vector3.ONE*6);add_child(_streaks)
	for index in many.instance_count:
		var way := Vector3(randfn(0,1),randfn(0,1),randfn(0,1)).normalized();_seeds.append(way*randf_range(.75,1.0))
	for unused in 2:
		var tube := MeshInstance3D.new();tube.mesh = powers._tube_mesh();tube.material_override = effects.paint("fx_beam");tube.visible = false;_plain(tube);add_child(tube);_pair.append(tube)
	_jet = effects._cloud(effects.FIRE,true,.62,38,.42,[Color(1,.92,.7,.0),Color(1,.72,.32,.85),Color(.95,.38,.10,.7),Color(.25,.20,.18,0)],Vector2(.22,2.3))
	_jet.one_shot = false;_jet.explosiveness = 0.0;_jet.spread = 7.0;_jet.gravity = Vector3.UP*1.6
	_jet.initial_velocity_min = 24.0;_jet.initial_velocity_max = 32.0;_jet.damping_min = 14.0;_jet.damping_max = 26.0
	set_process(false)

static func _plain(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.top_level = true

func bubble(at: Vector3, size: float, seconds: float, tint: Color = Color(.35,.85,1)) -> void:
	var pick := _bubbles[0]
	for entry in _bubbles: if entry.age/entry.time>pick.age/pick.time: pick = entry
	pick.age = 0.0;pick.time = seconds;pick.size = size
	var node := pick.node as MeshInstance3D
	node.global_position = at;node.scale = Vector3.ONE*.1;node.visible = true
	node.set_instance_shader_parameter("tint",Vector3(tint.r,tint.g,tint.b));node.set_instance_shader_parameter("life",0.0)
	set_process(true)

func gather(seconds: float) -> void:
	_gather = seconds;_gather_time = seconds;set_process(true)

func beams(ends: Array) -> void:
	_ends = ends;_pair_left = .16;set_process(true)

func flame(from: Vector3, way: Vector3) -> void:
	_jet.global_position = from;_jet.direction = way
	if _jet_left<=0.0: _jet.emitting = true
	_jet_left = .16;set_process(true)

func stop() -> void:
	_gather = 0.0;_pair_left = 0.0;_jet_left = 0.0

func _process(delta: float) -> void:
	var any := false
	for entry in _bubbles:
		if not entry.node.visible: continue
		entry.age += delta
		var life := clampf(entry.age/entry.time,0,1)
		if life>=1.0: entry.node.visible = false;continue
		any = true
		entry.node.scale = Vector3.ONE*entry.size*(.12+.88*(1.0-pow(1.0-life,2.4)));entry.node.set_instance_shader_parameter("life",life)
	_gather -= delta
	_streaks.visible = _gather>0.0
	if _gather>0.0:
		any = true
		var core: Vector3 = powers._chest();var run := 1.0-_gather/_gather_time
		_streaks.global_transform = Transform3D(Basis.IDENTITY,core)
		for index in _seeds.size():
			# Each streak falls inwards and starts again, faster and faster.
			var part := fposmod(run*(1.6+run)+float(index)*.37,1.0)
			var way := _seeds[index].normalized();var side := way.cross(Vector3.UP if absf(way.y)<.9 else Vector3.RIGHT).normalized()
			var thin := sin(PI*part)
			_streaks.multimesh.set_instance_transform(index,Transform3D(Basis(side*maxf(.05,thin),way.cross(side)*maxf(.05,thin),way*maxf(.05,thin)),_seeds[index]*lerpf(1.25,.12,part*part)))
	_pair_left -= delta
	for index in 2:
		var on := _pair_left>0.0
		if on: any = true;powers._lay_tube(_pair[index],powers.palm(1.0 if index==0 else -1.0),_ends[index],.055*(1.0+.2*sin(Time.get_ticks_msec()*.05+index)))
		else: _pair[index].visible = false
	if _jet_left>0.0:
		_jet_left -= delta;any = true
		if _jet_left<=0.0: _jet.emitting = false
	if not any: set_process(false)
