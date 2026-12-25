extends Control
## The small dive checklist. Never modal and never pauses: a tap on TAKE moves
## the item to a quick slot, a tap elsewhere on the card closes it.
var kit: Node
var rows: Array = []      # [label, detail, state "ok"|"take"|"none", action]
var card := Rect2()
var buttons: Array[Rect2] = []
var _swallow := -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

func layout() -> void:
	var view := get_viewport_rect().size
	var unit := clampf(view.y / 720.0, 0.75, 2.0)
	var width := 390.0 * unit
	var row := 54.0 * unit
	card = Rect2(Vector2((view.x - width) * 0.5, view.y * 0.09), Vector2(width, 40.0 * unit + rows.size() * row + 6.0 * unit))
	buttons.clear()
	for index in rows.size():
		buttons.append(Rect2(card.position + Vector2(width - 92.0 * unit, 40.0 * unit + index * row + 6.0 * unit), Vector2(82.0 * unit, row - 12.0 * unit)))
	queue_redraw()

func _draw() -> void:
	var unit := card.size.x / 390.0
	var font := ThemeDB.fallback_font
	var ticked := rows.filter(func(row: Array) -> bool: return row[2] == "ok").size()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(.025, .10, .15, .90)
	box.border_color = Color(.38, .78, .78, .7)
	box.set_border_width_all(1)
	box.set_corner_radius_all(int(12 * unit))
	draw_style_box(box, card)
	draw_string(font, card.position + Vector2(16, 27) * unit, "DIVE CHECK · ALL READY" if ticked == rows.size() else "DIVE CHECK · %d OF %d" % [ticked, rows.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * unit), Color(1, .9, .62))
	draw_string(font, card.position + Vector2(0, 26) * unit, "TAP TO CLOSE", HORIZONTAL_ALIGNMENT_RIGHT, card.size.x - 14 * unit, int(12 * unit), Color(.6, .78, .82))
	for index in rows.size():
		var at := card.position + Vector2(16 * unit, 40 * unit + index * 54 * unit)
		draw_line(at, at + Vector2(card.size.x - 32 * unit, 0), Color(1, 1, 1, .10), 1.0)
		draw_string(font, at + Vector2(0, 22) * unit, rows[index][0], HORIZONTAL_ALIGNMENT_LEFT, 280 * unit, int(17 * unit), Color(.95, .98, 1))
		draw_string(font, at + Vector2(0, 43) * unit, rows[index][1], HORIZONTAL_ALIGNMENT_LEFT, 280 * unit, int(14 * unit), Color(.66, .84, .88))
		var button := buttons[index]
		match rows[index][2]:
			"ok":
				var middle := button.get_center()
				draw_polyline(PackedVector2Array([middle + Vector2(-11, 0) * unit, middle + Vector2(-3, 9) * unit, middle + Vector2(13, -9) * unit]), Color(.45, .95, .55), 4.0 * unit, true)
			"take":
				box.bg_color = Color(.72, .42, .06)
				box.border_color = Color(1, .86, .5)
				box.set_corner_radius_all(int(8 * unit))
				draw_style_box(box, button)
				draw_string(font, button.position + Vector2(0, button.size.y * .5 + 6 * unit), "TAKE", HORIZONTAL_ALIGNMENT_CENTER, button.size.x, int(17 * unit), Color.WHITE)
			"none" when not (rows[index][3] as Array).is_empty():
				box.bg_color = Color(.05, .34, .62)
				box.border_color = Color(.5, .86, 1)
				box.set_corner_radius_all(int(8 * unit))
				draw_style_box(box, button)
				draw_string(font, button.position + Vector2(0, button.size.y * .5 + 6 * unit), "MAKE", HORIZONTAL_ALIGNMENT_CENTER, button.size.x, int(17 * unit), Color.WHITE)
			_:
				draw_string(font, button.position + Vector2(0, button.size.y * .5 + 5 * unit), "—", HORIZONTAL_ALIGNMENT_CENTER, button.size.x, int(20 * unit), Color(.6, .65, .68))

func _input(event: InputEvent) -> void:
	var at: Vector2
	var index := 0
	if event is InputEventScreenTouch:
		at = event.position
		index = event.index
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != -1 and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		at = event.position
	else:
		return
	if not event.pressed:
		if index == _swallow:
			_swallow = -1
			get_viewport().set_input_as_handled()
		return
	if not is_visible_in_tree() or not card.has_point(at):
		return
	_swallow = index
	get_viewport().set_input_as_handled()
	press(at)

func press(at: Vector2) -> void:
	for index in buttons.size():
		if buttons[index].has_point(at) and rows[index][2] == "take":
			kit.call("take", rows[index][3])
			return
		if buttons[index].has_point(at) and rows[index][2] == "none" and not (rows[index][3] as Array).is_empty():
			kit.call("make", rows[index][3][0])
			return
	kit.call("close")
