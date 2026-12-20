extends StaticBody3D
## A corked glass bottle with a rolled note, drifting on the debris current.
## TreasureHunt owns the note; this node only floats and accepts USE.
var service: Node
var available := true
var visual: Node3D
var _sea: Node3D
var _current := Vector3(0, 0, .32)
var _drift_tick := 0.0
var _time := 0.0

func _ready() -> void:
	add_to_group("message_bottle")
	collision_layer = 2
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.7, .45, .7)
	shape.shape = box
	shape.position.y = .05
	add_child(shape)
	visual = Node3D.new()
	visual.name = "BottleVisual"
	visual.scale = Vector3.ONE*1.5
	add_child(visual)
	var lying := Node3D.new()
	lying.name = "LyingBottle"
	lying.rotation = Vector3(0, 0, PI*.5)
	visual.add_child(lying)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(.36, .62, .46, .5)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = .06
	glass.metallic_specular = .9
	var cork := StandardMaterial3D.new()
	cork.albedo_color = Color(.55, .38, .2)
	cork.roughness = .95
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(.93, .86, .66)
	paper.roughness = .9
	_cylinder(lying, .075, .075, .26, Vector3.ZERO, glass)
	_cylinder(lying, .032, .07, .07, Vector3(0, .165, 0), glass)
	_cylinder(lying, .03, .03, .08, Vector3(0, .23, 0), glass)
	_cylinder(lying, .034, .032, .05, Vector3(0, .285, 0), cork)
	_cylinder(lying, .036, .036, .19, Vector3(0, -.01, 0), paper)
	var ribbon := StandardMaterial3D.new()
	ribbon.albedo_color = Color(.72, .14, .12)
	_cylinder(lying, .038, .038, .025, Vector3(0, .02, 0), ribbon)
	var caption := Label3D.new()
	caption.name = "BottleCaption"
	caption.text = "MESSAGE IN A BOTTLE · USE TO OPEN"
	caption.font_size = 24
	caption.pixel_size = .003
	caption.position.y = .75
	caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	caption.visibility_range_end = 14
	add_child(caption)
	_sea = get_tree().get_first_node_in_group("ocean") as Node3D
	var stream := get_tree().current_scene.get_node_or_null("DebrisSpawner") if get_tree().current_scene != null else null
	if stream != null:
		var direction: Vector3 = stream.current_direction
		direction.y = 0
		if direction.length_squared() > .01:
			_current = direction.normalized()*clampf(float(stream.current_speed), .1, .45)
	if is_instance_valid(_sea):global_position.y = float(_sea.call("get_height", global_position))

func _cylinder(parent: Node3D, top: float, bottom: float, height: float, at: Vector3, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

func interaction_caption() -> String:
	return "OPEN BOTTLE" if available else ""

func interact_survival(actor: Node3D) -> void:
	if available and is_instance_valid(service) and actor == service.player:service.start_open(self)

func _physics_process(delta: float) -> void:
	if not available or not is_instance_valid(_sea):return
	_time += delta
	var height := float(_sea.call("get_height", global_position))
	global_position.y = lerpf(global_position.y, height-.02, 1.0-exp(-delta*6.0))
	# A light bottle rolls and bobs more than heavy cargo.
	visual.rotation.x = sin(_time*1.7)*.18
	visual.rotation.y += delta*.15
	_drift_tick += delta
	if _drift_tick < .25:return
	var step := minf(_drift_tick, .5)
	_drift_tick = 0.0
	var next := global_position+_current*step
	if service != null and service.call("water_clear", next):
		global_position.x = next.x
		global_position.z = next.z
