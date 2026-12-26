extends StaticBody3D
const OBJECT_MATERIALS := preload("res://scripts/object_materials.gd")
const RESOURCE_VISUAL := preload("res://scripts/resource_visual.gd")
## Fixed world pickups share the debris group so the existing raycast and
## inventory flow can collect island items and overflow drops anywhere.

const MODEL_PATHS := {
	"Raw Meat": "res://models/raw_meat.glb",
	"Cooked Meat": "res://models/cooked_meat.glb",
	"Raw Crab": "res://models/shore_crab.glb",
	"Cooked Crab": "res://models/shore_crab.glb",
	"Fish": "res://models/coastal_fish.glb",
	"Cooked Fish": "res://models/coastal_fish.glb",
	"Raw Bird": "res://models/coastal_gull.glb",
	"Roast Bird": "res://models/coastal_gull.glb",
	"Coconut": "res://models/kenney_coconut.glb",
	"Banana": "res://models/kenney_banana.glb",
	"Onion": "res://models/onion_bulb.glb",
	"Stone": "res://models/kenney_rock_small.glb",
	"Wood": "res://models/kenney_log.glb",
}
const TARGET_SIZES := {"Coconut": 0.42, "Banana": 0.48, "Onion": 0.32, "Stone": 0.46, "Wood": 0.72}

@export var item_name := "Coconut"
@export var amount := 1
@export var pickup_id := ""

var falling := false
var fall_exclude: Array[RID]=[]
var _fall_speed := 0.0
var collected := false
var _visual: Node3D = null
var _amount_label: Label3D = null
var _bob_time := 0.0
var _base_y := 0.0


func _ready() -> void:
	item_name=Inventory.canonical_item(item_name)
	add_to_group("debris")
	collision_layer = 2
	collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.name = "PickupCollision"
	var sphere := SphereShape3D.new()
	sphere.radius = 0.5
	shape.shape = sphere
	shape.position.y = 0.28
	add_child(shape)
	amount = maxi(1, amount)
	_visual = _make_visual()
	if _visual != null:
		if item_name not in ["Banana Leaf","Banana Stem","Green Banana","Partly Ripe Banana"] and not item_name.begins_with("Leaf Plate ") and item_name!="Cooking Foil" and not item_name.begins_with("Wrapped "):OBJECT_MATERIALS.apply_model(_visual, OBJECT_MATERIALS.kind_for_item(item_name))
		add_child(_visual)
		_base_y = _visual.position.y
		# A coconut on another island is smaller than a dot, yet each was drawn.
		for part: GeometryInstance3D in _visual.find_children("*","GeometryInstance3D",true,false)+([_visual] if _visual is GeometryInstance3D else []):
			if part.visibility_range_end==0.0: part.visibility_range_end = 130.0
	_update_amount_label()


func set_pickup_amount(value: int) -> void:
	amount = maxi(1, value)
	_update_amount_label()


func _update_amount_label() -> void:
	if amount <= 1:
		if _amount_label != null and is_instance_valid(_amount_label):
			_amount_label.queue_free()
		_amount_label = null
		return
	if _amount_label == null or not is_instance_valid(_amount_label):
		_amount_label = Label3D.new()
		_amount_label.name = "AmountLabel"
		_amount_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_amount_label.position = Vector3(0.0, 0.62, 0.0)
		_amount_label.pixel_size = 0.005
		_amount_label.font_size = 42
		_amount_label.outline_size = 6
		_amount_label.modulate = Color(1.0, 0.96, 0.82)
		add_child(_amount_label)
	_amount_label.text = str(amount)


var _lies := false
## Dropped by hand: it lies on its flat side and stays still.
func lie_down() -> void:
	if _visual == null: return
	_lies = true
	var box := _whole_bounds(_visual)
	var size := box.size
	if size.y > minf(size.x, size.z) * 1.3:
		_visual.basis = (Basis(Vector3.BACK, PI * .5) if size.x < size.z else Basis(Vector3.RIGHT, PI * .5)) * _visual.basis
	_visual.rotate_y(randf() * TAU)
	box = _whole_bounds(_visual)
	_visual.position -= Vector3(box.get_center().x, box.position.y + .15, box.get_center().z)
	_base_y = _visual.position.y

func _whole_bounds(top: Node3D) -> AABB: return bounds_of(top)
static func bounds_of(top: Node3D) -> AABB:
	var out := AABB();var found := false
	for part in [top]+top.find_children("*", "MeshInstance3D", true, false):
		if not part is MeshInstance3D or part.mesh == null: continue
		var way: Transform3D = part.transform;var above: Node = part.get_parent()
		if part == top: way = top.transform
		else:
			while above != top: way = (above as Node3D).transform * way;above = above.get_parent()
			way = top.transform * way
		var box: AABB = way * (part as MeshInstance3D).mesh.get_aabb()
		out = out.merge(box) if found else box;found = true
	return out

var _look := 0
var _far := false
func _process(delta: float) -> void:
	if _visual == null or collected:
		return
	if falling:
		_fall_speed+=9.8*delta
		var after:=global_position+Vector3.DOWN*_fall_speed*delta
		var query:=PhysicsRayQueryParameters3D.create(global_position,after-Vector3.UP*.14,1,fall_exclude)
		var hit:=get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			global_position=hit.position+Vector3.UP*.16;falling=false
			var support:=hit.collider as Node
			while support!=null and not support.is_in_group("raft"):support=support.get_parent()
			if support!=null:reparent(support,true)
		elif after.y<=.15:
			global_position=Vector3(after.x,.15,after.z);falling=false
		else:global_position=after
	_bob_time += delta
	if not falling:
		# Out of reach of the eye nothing has to bob.
		_look -= 1
		if _look <= 0:
			_look = 20
			var eye := get_viewport().get_camera_3d()
			_far = eye != null and eye.global_position.distance_squared_to(global_position) > 900.0
		if _far: return
	if _lies: return
	_visual.position.y = _base_y + sin(_bob_time * 2.2) * 0.035
	_visual.rotation.y += delta * 0.45


func get_pickup_id() -> String:
	return pickup_id


func _make_visual() -> Node3D:
	if item_name in ["Banana Leaf","Banana Stem","Green Banana","Partly Ripe Banana"] or item_name.begins_with("Leaf Plate "):return preload("res://scripts/survival_item_visual.gd").create(item_name)
	if item_name=="Cooking Foil" or item_name.begins_with("Wrapped "):return preload("res://scripts/survival_item_visual.gd").foil(item_name)
	if item_name in ["Potato","Baked Potato","Tomato","Banana"]:
		var produce := preload("res://scripts/produce_visual.gd").create(item_name)
		produce.scale=Vector3.ONE*1.7
		return produce
	if item_name=="Medkit" or item_name.ends_with("Can") or preload("res://scripts/food_rules.gd").RECIPES.has(item_name):
		return preload("res://scripts/survival_item_visual.gd").create(item_name)
	if not MODEL_PATHS.has(item_name):
		return _make_generic_visual()
	var path: String = str(MODEL_PATHS[item_name])
	var packed := load(path) as PackedScene
	if packed == null:
		return _make_generic_visual()
	var model := packed.instantiate() as Node3D
	if model == null:
		return _make_generic_visual()
	model.name = "PickupModel"
	var bounds := _local_bounds(model)
	var largest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if largest <= 0.001:
		model.queue_free()
		return _make_generic_visual()
	var scale_to_fit := float(TARGET_SIZES.get(item_name, 0.45)) / largest
	model.scale = Vector3.ONE * scale_to_fit
	model.position = -bounds.get_center() * scale_to_fit
	return model


## The thing itself, the same model the hand holds.
static func real_look(item: String) -> Node3D:
	if item in preload("res://scripts/weapon_visual.gd").ITEMS: return preload("res://scripts/weapon_visual.gd").create(item)
	if item in preload("res://scripts/survival_tool_visual.gd").ITEMS: return preload("res://scripts/survival_tool_visual.gd").create(item)
	if item=="Bow":
		var bow := (load("res://models/survival_bow.glb") as PackedScene).instantiate() as Node3D
		var most := 0.0
		for part in bow.find_children("*", "MeshInstance3D", true, false): most = maxf(most, (part.mesh.get_aabb() as AABB).get_longest_axis_size())
		bow.scale = Vector3.ONE*(1.1/maxf(most,.01));return bow
	if item in ["Spear","Fishing Rod"]:
		var stick := Node3D.new();var wood := StandardMaterial3D.new();wood.albedo_color = Color(.45,.29,.15);wood.roughness = .85
		var shaft := MeshInstance3D.new();var pole := CylinderMesh.new();pole.top_radius = .012 if item=="Fishing Rod" else .022;pole.bottom_radius = .026;pole.height = 1.5
		shaft.mesh = pole;shaft.material_override = wood;stick.add_child(shaft)
		if item=="Spear":
			var tip := MeshInstance3D.new();var point := CylinderMesh.new();point.top_radius = 0.0;point.bottom_radius = .05;point.height = .24;point.radial_segments = 5
			var steel := StandardMaterial3D.new();steel.albedo_color = Color(.68,.71,.74);steel.metallic = .7;steel.roughness = .32
			tip.mesh = point;tip.material_override = steel;tip.position.y = .86;stick.add_child(tip)
		return stick
	if item in ["Solar Torch","Binoculars","Walkie Talkie"]: return preload("res://scripts/electronics_visual.gd").create(item)
	if item in ["Torch","Burning Torch"]: return preload("res://scripts/torch_visual.gd").new()
	for maker in [preload("res://scripts/survival_item_visual.gd"), preload("res://scripts/resource_visual.gd")]:
		var made: Node3D = maker.create(item)
		if made == null: continue
		if made is MeshInstance3D or not made.find_children("*", "MeshInstance3D", true, false).is_empty(): return made
		made.free()
	return null

func _make_generic_visual() -> Node3D:
	if item_name in ["Rope", "Plastic", "Metal"] or item_name.ends_with(" Seed"):
		return RESOURCE_VISUAL.create(item_name)
	var real := real_look(item_name)
	if real != null: return real
	var root := Node3D.new()
	root.name = "GenericPickupVisual"
	var mesh_instance := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.roughness = 0.78
	var mesh: Mesh
	var dimensions := Vector3.ONE
	match item_name:
		"Tomato", "Carrot", "Baked Potato", "Potato":
			var potato := SphereMesh.new()
			potato.radius = 0.19
			potato.height = 0.32
			potato.radial_segments = 10
			potato.rings = 5
			mesh = potato
			dimensions = Vector3(0.9, 0.7, 1.25)
			material.albedo_color = Color(0.48, 0.3, 0.16)
			if item_name == "Tomato":
				material.albedo_color = Color(0.67, 0.07, 0.025)
				dimensions = Vector3.ONE
			elif item_name == "Carrot":
				material.albedo_color = Color(0.8, 0.3, 0.04)
				dimensions = Vector3(0.35, 1.2, 0.35)
		"Rope":
			var rope := CylinderMesh.new()
			rope.top_radius = 0.12
			rope.bottom_radius = 0.12
			rope.height = 0.1
			rope.radial_segments = 10
			mesh = rope
			material.albedo_color = Color(0.68, 0.52, 0.3)
		"Plastic":
			var plastic := BoxMesh.new()
			plastic.size = Vector3(0.32, 0.38, 0.18)
			mesh = plastic
			material.albedo_color = Color(0.2, 0.56, 0.76)
		"Metal":
			var metal := BoxMesh.new()
			metal.size = Vector3(0.3, 0.26, 0.3)
			mesh = metal
			material.albedo_color = Color(0.65, 0.69, 0.72)
			material.metallic = 0.72
		_:
			var fallback := BoxMesh.new()
			fallback.size = Vector3(0.3, 0.22, 0.3)
			mesh = fallback
			material.albedo_color = Color(0.72, 0.56, 0.34)
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	mesh_instance.scale = dimensions
	mesh_instance.position.y = 0.14
	root.add_child(mesh_instance)
	return root


func _make_fish_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "FishVisual"
	var silver := StandardMaterial3D.new()
	silver.albedo_color = Color(0.55, 0.7, 0.77)
	silver.roughness = 0.38
	var belly_material := StandardMaterial3D.new()
	belly_material.albedo_color = Color(0.82, 0.85, 0.81)
	belly_material.roughness = 0.62
	var body_mesh := SphereMesh.new()
	body_mesh.radius = 0.15
	body_mesh.height = 0.32
	body_mesh.radial_segments = 8
	body_mesh.rings = 4
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = body_mesh
	body.scale = Vector3(0.76, 0.72, 1.35)
	body.position = Vector3(0.0, 0.11, 0.0)
	body.material_override = silver
	root.add_child(body)
	# Godot has no ConeMesh class — a cone is a CylinderMesh whose top radius
	# is (almost) zero. Keep the taper explicit so the tail reads as a fin.
	var tail_mesh := CylinderMesh.new()
	tail_mesh.top_radius = 0.01
	tail_mesh.bottom_radius = 0.105
	tail_mesh.height = 0.2
	tail_mesh.radial_segments = 4
	var tail := MeshInstance3D.new()
	tail.name = "Tail"
	tail.mesh = tail_mesh
	tail.position = Vector3(0.0, 0.11, 0.2)
	tail.rotation.x = PI * 0.5
	tail.material_override = silver
	root.add_child(tail)
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.018
	eye_mesh.height = 0.036
	eye_mesh.radial_segments = 6
	eye_mesh.rings = 3
	var eye_material := StandardMaterial3D.new()
	eye_material.albedo_color = Color(0.025, 0.04, 0.05)
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = eye_mesh
		eye.position = Vector3(side * 0.085, 0.13, -0.095)
		eye.material_override = eye_material
		root.add_child(eye)
	var belly := MeshInstance3D.new()
	belly.mesh = body_mesh
	belly.scale = Vector3(0.63, 0.34, 1.14)
	belly.position = Vector3(0.0, 0.045, 0.0)
	belly.material_override = belly_material
	root.add_child(belly)
	return root


func _local_bounds(root: Node3D) -> AABB:
	var found := false
	var low := Vector3.ZERO
	var high := Vector3.ZERO
	for candidate in root.find_children("*", "MeshInstance3D", true, false):
		var mi := candidate as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box := mi.transform * mi.get_aabb()
		if not found:
			low = box.position
			high = box.position + box.size
			found = true
		else:
			low = low.min(box.position)
			high = high.max(box.position + box.size)
	if not found:
		return AABB()
	return AABB(low, high - low)
