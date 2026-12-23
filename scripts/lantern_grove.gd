extends Node3D
## The Lantern Grove: living light in one corner of Temple Isle. Nova's maker
## grew these trees from glowing fungus before the flood. By day the grove is
## pale and quiet; at night cords, bark, mushrooms and the ground itself shine,
## and every step lights the plants around it. There is no electricity here, so
## AEON's machines cannot see it: raids do not start and wounds slowly close.
const TREES := preload("res://scripts/tree_species_visual.gd")
const RADIUS := 13.0
var player: Node3D
var _tick := 0.0
var _motes: GPUParticles3D
static var _cap: ArrayMesh
static var _shroom: ShaderMaterial

static var _night := false

func inside(at: Vector3) -> bool: return Vector2(at.x-global_position.x,at.z-global_position.z).length()<RADIUS and absf(at.y-global_position.y)<14.0

func build(island: Node3D, rng: RandomNumberGenerator) -> void:
	name = "LanternGrove";add_to_group("lantern_grove")
	# Mushrooms in rings and up the trunks.
	var spots: Array[Transform3D] = []
	for ring in 26:
		var a := rng.randf()*TAU;var middle := Vector2(cos(a),sin(a))*sqrt(rng.randf())*RADIUS
		for index in rng.randi_range(4,9):
			var point := middle+Vector2(rng.randf_range(-.45,.45),rng.randf_range(-.45,.45))
			var ground := float(island.call("surface_height",Vector2(position.x,position.z)+point))-position.y
			spots.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).rotated(Vector3.RIGHT,rng.randf_range(-.25,.25)).scaled(Vector3.ONE*rng.randf_range(.6,1.9)),Vector3(point.x,ground-.01,point.y)))
	var batch := MultiMesh.new();batch.transform_format = MultiMesh.TRANSFORM_3D;batch.use_custom_data = true
	batch.mesh = cap_mesh();batch.instance_count = spots.size()
	for index in spots.size():
		batch.set_instance_transform(index,spots[index]);batch.set_instance_custom_data(index,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	var caps := MultiMeshInstance3D.new();caps.name = "Mushrooms";caps.multimesh = batch;caps.material_override = shroom_material()
	caps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;caps.visibility_range_end = 60.0;add_child(caps)
	_motes = preload("res://scripts/ocean_atmosphere.gd").particles(46,Vector3(RADIUS,2.6,RADIUS),Color(.45,1.0,.78,.85),Vector2(.035,.035),true)
	_motes.name = "Motes";_motes.position.y = 2.6;_motes.visible = false
	(_motes.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_texture = _soft_dot()
	add_child(_motes)

static func _soft_dot() -> GradientTexture2D:
	var made := GradientTexture2D.new();made.width = 32;made.height = 32;made.fill = GradientTexture2D.FILL_RADIAL
	made.fill_from = Vector2(.5,.5);made.fill_to = Vector2(.5,0)
	made.gradient = Gradient.new();made.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)]);return made

static func shroom_material() -> ShaderMaterial:
	if _shroom==null: _shroom = ShaderMaterial.new();_shroom.shader = preload("res://shaders/glow_mushroom.gdshader")
	return _shroom

## A thin stem and a bell cap with gills, after the glowing Mycena mushrooms.
static func cap_mesh() -> ArrayMesh:
	if _cap!=null: return _cap
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# [radius, height, 0 stem .. 1 cap rim]
	var line := [[.007,0.0,0.0],[.005,.05,0.0],[.0045,.105,.1],[.030,.098,.55],[.041,.092,1.0],[.036,.112,.8],[.022,.130,.6],[.0,.137,.5]]
	for index in line.size()-1:
		for side in 10:
			var a0 := TAU*side/10.0;var a1 := TAU*(side+1)/10.0
			var p: Array = line[index];var q: Array = line[index+1]
			var tilt := Vector2(float(q[1])-float(p[1]),-(float(q[0])-float(p[0]))).normalized()
			for corner in [[p,a0],[q,a0],[q,a1],[p,a0],[q,a1],[p,a1]]:
				var d := Vector3(cos(corner[1]),0,sin(corner[1]))
				st.set_normal((d*tilt.x+Vector3.UP*tilt.y).normalized());st.set_uv(Vector2(corner[1]/TAU,corner[0][2]));st.add_vertex(d*float(corner[0][0])+Vector3.UP*float(corner[0][1]))
	_cap = st.commit();return _cap

func _process(delta: float) -> void:
	_tick += delta
	if _tick<.5: return
	_tick = 0.0
	if not is_instance_valid(player): player = get_tree().get_first_node_in_group("player") as Node3D
	var moon := preload("res://scripts/moon_calendar.gd")
	var sky := get_tree().current_scene.get_node_or_null("Sky3D") if get_tree().current_scene!=null else null
	var hour := float(sky.get("current_time")) if sky!=null else 0.0
	_night = hour>18.6 or hour<5.6 or moon.eclipse>.8
	var camera := get_viewport().get_camera_3d()
	var near := camera!=null and camera.global_position.distance_to(global_position)<55.0
	_motes.visible = _night and near;_motes.emitting = _motes.visible
	if player==null or not inside(player.global_position): return
	if _night and Stats.health>0.0 and Stats.health<100.0: Stats.health = minf(100.0,Stats.health+.6)
	var progress := player.get_node_or_null("SurvivalProgression")
	if progress!=null and _night and int(progress.events.get("grove:seen",0))<1:
		progress.record("grove:seen")
		var overlay := player.get_node_or_null("CanvasLayer/CombatHUD")
		if overlay!=null:
			for entry in preload("res://scripts/story_radio.gd").GROVE[0 if progress.reached("THE DROWNED ISLANDS") else 1]: overlay.say(entry[0],entry[1])
