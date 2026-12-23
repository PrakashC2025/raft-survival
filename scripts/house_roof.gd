extends "res://scripts/roof_opening.gd"
## Flat modern roof slab; stair openings are cut by the shared roof code.
const HOUSE := preload("res://scripts/house_piece.gd")

func _ready() -> void:
	add_to_group("build_surface")
	var boxes := [[Vector3(2.0,.10,2.0),Vector3(0,.02,0),HOUSE.CONCRETE*1.1,HOUSE.CONCRETE_FINISH],
		[Vector3(2.0,.05,2.0),Vector3(0,-.05,0),HOUSE.WHITE,HOUSE.PLASTER_FINISH]]
	HOUSE.show_mesh(self,HOUSE.merged("ModernRoof",boxes),Vector3.ZERO,true)
	super._ready()

func panel_mesh(dimensions: Vector3) -> Mesh:
	return HOUSE.merged("roof"+str(dimensions),[[dimensions,Vector3.ZERO,HOUSE.WHITE,HOUSE.PLASTER_FINISH]])
