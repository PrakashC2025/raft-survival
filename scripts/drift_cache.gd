extends StaticBody3D
## One sealed, buoyant cargo case. The expedition service owns its rewards.
var service: Node
var cargo_kind := 0
var available := true
var visual: Node3D
var _caption: Label3D
var _sea: Node3D
var _current := Vector3(0, 0, .32)
var _drift_tick := 0.0
var _pennant: Node3D
var _pennant_mesh: MeshInstance3D
var _strobe_material: StandardMaterial3D
var _flutter_tick := 0.0

func _ready() -> void:
	add_to_group("drift_cache")
	collision_layer = 2
	collision_mask = 0
	set_meta("map_label", service.cargo_name(cargo_kind))
	set_meta("arrival_radius", 4.0)
	set_meta("biome", "cargo")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.3, .8, 1.05)
	shape.shape = box
	shape.position.y = .24
	add_child(shape)
	visual = Node3D.new()
	visual.name = "SealedCargo"
	add_child(visual)
	_build_visual()
	_caption = Label3D.new()
	_caption.name = "CargoManifest"
	_caption.text = service.cargo_name(cargo_kind).to_upper()+" · RECOVER 3 s\n"+service.manifest(cargo_kind)
	_caption.font_size = 25
	_caption.pixel_size = .003
	_caption.position.y = 2.0
	_caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_caption.visibility_range_end = 11
	add_child(_caption)
	_sea = get_tree().get_first_node_in_group("ocean") as Node3D
	var stream := get_tree().current_scene.get_node_or_null("DebrisSpawner")
	if stream != null:
		var direction: Vector3 = stream.current_direction
		direction.y = 0
		if direction.length_squared() > .01:
			_current = direction.normalized()*clampf(float(stream.current_speed),.1,.45)
	if is_instance_valid(_sea):global_position.y = float(_sea.call("get_height",global_position))+.10

## A real-looking lost cargo: a slatted crate wrapped in a cargo net, lashed
## to an orange marker float with a thin whip pole, a cloth pennant in the
## cargo's colour that flutters in the wind, and a small strobe that blinks at
## night, like the marker buoys fishermen and ships use. The old version was a
## box with a flat painted board standing straight up out of the sea.
func _build_visual() -> void:
	# The crate rides low, about a third under water, like a real swamped case.
	var hull := Node3D.new();hull.name = "Hull";hull.position.y = -.22;visual.add_child(hull)
	var MAT := preload("res://scripts/object_materials.gd")
	var MESH := preload("res://scripts/prop_meshes.gd")
	var wood := MAT.make(MAT.Kind.WOOD, Color(.46, .34, .21), .88)
	var dark_wood := MAT.make(MAT.Kind.WOOD, Color(.31, .22, .13), .9)
	var signal_color: Color = [Color(.86,.49,.16),Color(.22,.53,.62),Color(.38,.57,.22),Color(.75,.26,.22)][cargo_kind]
	# Crate: horizontal slats with gaps over corner posts.
	for i in 5:
		for side in [-1.0, 1.0]:
			MESH.part(hull, MESH.rounded_box("crate_slat_long", Vector3(1.20, .095, .035), .008, 1), wood, Vector3(0, -.10+float(i)*.125, side*.47), "Slat")
			MESH.part(hull, MESH.rounded_box("crate_slat_short", Vector3(.035, .095, .90), .008, 1), wood, Vector3(side*.585, -.10+float(i)*.125, 0), "Slat")
	for corner in [Vector3(-.57,0,-.455),Vector3(.57,0,-.455),Vector3(-.57,0,.455),Vector3(.57,0,.455)]:
		MESH.part(hull, MESH.rounded_box("crate_post", Vector3(.07, .62, .07), .01, 1), dark_wood, corner+Vector3(0,.15,0), "CornerPost")
	for x in [-.4, 0.0, .4]:
		MESH.part(hull, MESH.rounded_box("crate_lid_board", Vector3(.38, .035, .96), .008, 1), wood, Vector3(x, .47, 0), "LidBoard")
	# Cargo net: rope lines over the lid and down the sides.
	var rope := MAT.make(MAT.Kind.CLOTH, Color(.55, .44, .27), .95)
	for x in [-.36, .0, .36]:
		var line := PackedVector3Array([Vector3(x,-.14,-.5),Vector3(x,.30,-.505),Vector3(x,.50,-.36),Vector3(x,.505,.0),Vector3(x,.50,.36),Vector3(x,.30,.505),Vector3(x,-.14,.5)])
		MESH.part(hull, MESH.tube("cargo_net_%.2f"%x, line, .014, 5, 30.0, 3), rope, Vector3.ZERO, "NetLine")
	var band := PackedVector3Array([Vector3(-.62,.2,-.5),Vector3(.62,.2,-.5),Vector3(.62,.2,.5),Vector3(-.62,.2,.5),Vector3(-.62,.2,-.5)])
	MESH.part(hull, MESH.tube("cargo_net_band", band, .014, 5, 30.0, 3), rope, Vector3.ZERO, "NetLine")
	# Marker float lashed to the crate, with its whip pole.
	var float_body := MESH.lathe("marker_float", PackedVector2Array([Vector2(0,-.20),Vector2(.10,-.19),Vector2(.17,-.12),Vector2(.19,0),Vector2(.17,.12),Vector2(.10,.19),Vector2(.035,.21),Vector2(.035,.25),Vector2(0,.25)]), 20)
	MESH.part(hull, float_body, MAT.worn(MAT.Kind.PLASTIC, Color(.88,.36,.08), .5), Vector3(.75, .15, -.30), "MarkerFloat")
	var tie := PackedVector3Array([Vector3(.60,.2,-.40),Vector3(.68,.2,-.36),Vector3(.75,.3,-.30)])
	MESH.part(hull, MESH.tube("marker_tie", tie, .012, 5, 30.0, 3), rope, Vector3.ZERO, "FloatTie")
	MESH.part(hull, MESH.lathe("whip_pole", PackedVector2Array([Vector2(0,0),Vector2(.016,0),Vector2(.011,1.0),Vector2(.006,1.45),Vector2(0,1.46)]), 8), MAT.make(MAT.Kind.PLASTIC, Color(.90,.88,.80), .5), Vector3(.75, .38, -.30), "WhipPole")
	_pennant = Node3D.new(); _pennant.name = "Pennant"; _pennant.position = Vector3(.75, 1.61, -.30); hull.add_child(_pennant)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = signal_color; cloth.roughness = .9; cloth.backlight_enabled = true; cloth.backlight = signal_color*.55; cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pennant_mesh = MeshInstance3D.new(); _pennant_mesh.name = "PennantCloth"; _pennant_mesh.material_override = cloth
	_pennant_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pennant.add_child(_pennant_mesh)
	_wave_pennant(0.0)
	var strobe := MeshInstance3D.new(); strobe.name = "Strobe"
	var bulb := SphereMesh.new(); bulb.radius = .028; bulb.height = .05; bulb.radial_segments = 10; bulb.rings = 5
	strobe.mesh = bulb
	_strobe_material = StandardMaterial3D.new(); _strobe_material.albedo_color = Color(1, .96, .85)
	_strobe_material.emission_enabled = true; _strobe_material.emission = Color(1, .95, .8); _strobe_material.emission_energy_multiplier = 0.0
	strobe.material_override = _strobe_material; strobe.position = Vector3(.75, 1.86, -.30); hull.add_child(strobe)

## A triangular pennant of 6 x 3 cells whose ripple runs from the pole to the
## free tip, rebuilt a few times a second (about 40 vertices).
func _wave_pennant(time: float) -> void:
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 6; var rows := 3
	for c in cols + 1:
		for r in rows + 1:
			var u := float(c) / cols
			var height := .20 * (1.0 - u * .85)
			var v := (float(r) / rows - .5) * height
			var ripple := sin(u * 5.0 - time * 7.0) * .045 * u
			s.set_uv(Vector2(u, float(r) / rows)); s.add_vertex(Vector3(u * .38, v - .10 * u * u * .3, ripple))
	for c in cols:
		for r in rows:
			var a := c * (rows + 1) + r; var b := a + rows + 1
			for index in [a, b, a + 1, a + 1, b, b + 1]: s.add_index(index)
	s.generate_normals()
	_pennant_mesh.mesh = s.commit()

func _part(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	visual.add_child(mesh)

func interaction_caption() -> String:
	return "RECOVER CARGO" if available else "RECOVERED"

func interact_survival(actor: Node3D) -> void:
	if available and is_instance_valid(service) and actor == service.player:service.start_recovery(self)

func _process(delta: float) -> void:
	if not is_instance_valid(_pennant_mesh):return
	# The pennant only flutters, and the strobe only blinks, when someone
	# could see them; ten updates a second is plenty at that size.
	_flutter_tick += delta
	if _flutter_tick < .1:return
	_flutter_tick = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_to(global_position) > 90.0:return
	var t := Time.get_ticks_msec() / 1000.0
	_wave_pennant(t)
	var rain := get_tree().get_first_node_in_group("rain_system")
	var wind := Vector2(1, 0)
	if rain != null and rain.get("wind_direction") is Vector2: wind = rain.get("wind_direction")
	var downwind := Vector3(wind.x, 0, wind.y)
	if downwind.length_squared() > .01:
		_pennant.global_rotation.y = atan2(-downwind.z, downwind.x)
	var night := 0.0
	var cycle := get_tree().get_first_node_in_group("day_night_cycle")
	if cycle != null and cycle.has_method("is_night") and bool(cycle.call("is_night")): night = 1.0
	_strobe_material.emission_energy_multiplier = night * (5.0 if fmod(t, 2.0) < .25 else 1.2)

func _physics_process(delta: float) -> void:
	if not available or not is_instance_valid(_sea):return
	# Sample the identical ocean surface as boats. Exponential response is frame-rate independent.
	var height := float(_sea.call("get_height",global_position))
	global_position.y = lerpf(global_position.y,height+.10,1.0-exp(-delta*5.0))
	var across := float(_sea.call("get_height",global_position+global_basis.x*.65))
	var ahead := float(_sea.call("get_height",global_position-global_basis.z*.55))
	visual.rotation.z = lerp_angle(visual.rotation.z,clampf(atan2(across-height,.65),-.12,.12),1.0-exp(-delta*3.0))
	visual.rotation.x = lerp_angle(visual.rotation.x,clampf(atan2(ahead-height,.55),-.12,.12),1.0-exp(-delta*3.0))
	_drift_tick += delta
	if _drift_tick < .25:return
	var step := minf(_drift_tick,.5)
	_drift_tick = 0.0
	# Stay in the water when the current meets a beach, hull or foundation.
	var home := get_tree().get_first_node_in_group("raft")
	var round_it: Vector3 = home.call("way_round",global_position,.9) if home!=null and home.has_method("way_round") else Vector3.ZERO
	if round_it!=Vector3.ZERO: global_position += round_it*step;return
	var next := global_position+_current*step
	if service.water_clear(next):
		global_position.x = next.x
		global_position.z = next.z

func save_state() -> Dictionary:
	return {"kind":cargo_kind,"p":[global_position.x,global_position.y,global_position.z],"yaw":rotation.y}
