extends Control
## A small ring over the floating item the rope launcher will catch.
var rope: Node3D
var _shown := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	name = "RopeMarker"

func _process(_delta: float) -> void:
	var camera := rope.get("camera") as Camera3D
	var target: Variant = rope.get("aim_target")
	var show_it: bool = camera != null and is_instance_valid(target) and not camera.is_position_behind((target as Node3D).global_position)
	if show_it:
		position = camera.unproject_position((target as Node3D).global_position)
		queue_redraw()
	elif _shown:
		queue_redraw()
	_shown = show_it

func _draw() -> void:
	if not _shown:
		return
	var unit := clampf(get_viewport_rect().size.y / 720.0, 0.8, 1.5)
	var radius := 17.0 * unit
	for quarter in 4:
		var from := PI * 0.25 + quarter * PI * 0.5 - 0.45
		draw_arc(Vector2.ZERO, radius, from, from + 0.9, 8, Color(0, 0, 0, 0.55), 5.0 * unit, true)
		draw_arc(Vector2.ZERO, radius, from, from + 0.9, 8, Color(1.0, 0.86, 0.35), 2.6 * unit, true)
