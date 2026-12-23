extends StaticBody3D
## The steel ladder back up to the hatch.
const HOUSE := preload("res://scripts/house_piece.gd")

func _ready() -> void:
	var boxes := []
	for side in [-.24,.24]: boxes.append([Vector3(.05,2.9,.05),Vector3(side,1.45,0),Color(.62,.46,.12),HOUSE.METAL_FINISH])
	for rung in 10: boxes.append([Vector3(.46,.035,.035),Vector3(0,.22+rung*.29,0),Color(.62,.46,.12),HOUSE.METAL_FINISH])
	HOUSE.show_mesh(self,HOUSE.merged("ladder",boxes),Vector3.ZERO,true)
	# Daylight round the closed hatch above the ladder.
	HOUSE.show_mesh(self,HOUSE.strip(Vector3(.9,.02,.03)),Vector3(0,2.885,.75),false)
	var box := BoxShape3D.new()
	box.size = Vector3(.62,2.8,.16)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = 1.4
	add_child(shape)

func interaction_caption() -> String: return "CLIMB UP"
func interact_survival(actor: Node) -> void: actor.get_node("LandBuilder").underground.climb_out()
