extends Control
class_name MobileControls

const Icons := preload("res://scripts/ui_icons.gd")
const UI_SURFACE := preload("res://scripts/ui_surface.gd")

## ============================================================
## MOBILE TOUCH CONTROLS — joystick = move, touch-screen = look
##   - The bottom-left joystick DOCK is the ONLY movement control: touch it
##     (within its grab zone) and drag to walk. It stays fixed at the dock.
##   - Touching ANYWHERE ELSE on the screen and dragging rotates the camera
##     (look). A second finger can look while the first holds the joystick.
##   - Action buttons are INVISIBLE Button nodes whose circular icon art is
##     painted by this overlay's _draw() (original vector glyphs, reference
##     style). They feed the SAME Input actions as the keyboard:
##       JUMP(jump) RUN(sprint,hold) USE(interact) DIVE(move_down)
##       ROPE(rope_throw, HOLD to charge, release to throw) RECALL(rope_cancel)
##       BUILD(build/exit/cancel) EDIT(pick up aimed piece) REMOVE(remove_build)
##       PLACE(place_build / confirm edit) ROT(rotate_build) NEXT(cycle_build)
##   Buttons swap per mode: normal / build / edit.
##   - The survival HUD (bag/hotbar) may claim touches: anything its
##     claims_touch() reports is never turned into camera look, and while its
##     bag panel is open all gameplay input is suspended.
## Shows on touch/mobile devices automatically; `force_show` previews on PC.
## ============================================================

@export var force_show: bool = false
## Grab zone around the joystick dock, as a multiple of the stick radius.
## Touches inside it start movement; touches outside it start camera look.
@export var dock_zone_scale: float = 1.6
## Look sensitivity per normalized touch-pixel (mouse is 0.00225).
@export var look_sensitivity: float = 0.003
## Movement dead zone (0..1 of joystick travel).
@export var joystick_deadzone: float = 0.18

var _player: Node = null
var _shown := false

# --- touch tracking ---
var _move_id := -1
var _look_id := -1
var _button_touches: Dictionary = {}
var _owned_actions: Dictionary = {}
var _base := Vector2.ZERO   # joystick base (screen)
var _knob := Vector2.ZERO   # joystick knob (screen)
var _stick := Vector2.ZERO  # joystick vector, y+ = forward
var _dock := Vector2.ZERO   # resting joystick position (bottom-left)

# --- buttons (invisible; icon art drawn by _draw) ---
var _btn_jump: Button
var _btn_run: Button
var _btn_use: Button
var _btn_aim: Button
var _btn_dive: Button
var _btn_rope: Button
var _btn_reload: Button
var _btn_blast: Button      # fires the suit power chosen on the wheel
var _btn_dodge: Button
var _btn_sit: Button        # RUN's place while standing still
var _btn_wheel: Button
var _btn_fire2: Button      # second trigger for the left thumb
var _fight_state: Array = []
var _btn_recall: Button
var _btn_edit: Button
var _btn_climb: Button
var _btn_build: Button
var _btn_place: Button
var _btn_rotate: Button
var _btn_next: Button
var _btn_remove: Button
var _btn_help: Button
var _btn_cam: Button
var _btn_look: Button
var _btn_leave: Button
var _btn_more: Button       # opens the three seldom used ones: LOOK, VIEW, HELP
var _more_left := 0.0
var _run_on := false        # RUN stays on until the stick is let go
var _run_push := 0.0
var _all_buttons: Array[Button] = []

# --- in-game help panel (the "?" button) ---
var _help_open := false
var _help_ui: Control = null
var _help_dim: Button = null
var _help_panel: ColorRect = null
var _help_text: RichTextLabel = null
var _help_close: Button = null
var _help_tabs: Array[Button] = []

# cached mode state
var _mode := "init"  # "normal" | "build" | "edit"
var _rope_busy := false
var _swimming := false
var _can_edit := false
var _can_interact := false  # center crosshair points at an interactable
var _was_blocked := false
var _use_caption := ""
var _btn_second: Button          # a second choice for what he holds (water_cup.gd)
var _second_caption := ""
var _moving := false
var _rope_equipped := false
var _bow_equipped := false
var _boating:=false
var _can_build := false
var _tree_climb := false    # at or on a tree
var _can_climb := false     # swimming next to the raft — CLIMB button available

# reference to the survival HUD overlay (bag/hotbar), lazy
var _hud: Control = null


func _ready() -> void:
	add_to_group("mobile_controls")
	process_mode = Node.PROCESS_MODE_ALWAYS
	# IMPORTANT: this full-screen Control must never swallow mouse events or it
	# blocks desktop mouse-look (e.g. after Esc shows the cursor). Buttons keep
	# their own mouse_filter = STOP; the overlay itself is IGNORE and receives
	# touches via _input() instead of the GUI.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# No Control parent (this hangs off a CanvasLayer), so anchors are useless.
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0
	_build_buttons()
	# Apply the correct initial visibility (scene default is `visible = true`,
	# which used to leave the touch UI on screen on desktop machines).
	_shown = _should_show()
	visible = _shown
	# Deferred: the overlay's _ready runs while the CanvasLayer is still being
	# built during scene load, so adding a sibling panel now would fail.
	call_deferred("_build_help_panel")
	var vp := get_viewport()
	vp.size_changed.connect(_apply_viewport_size)
	_apply_viewport_size()


func _apply_viewport_size() -> void:
	reset_input()
	size = get_viewport().get_visible_rect().size
	position = Vector2.ZERO
	_layout()
	_layout_help()


func _process(_delta: float) -> void:
	_update_visibility()
	if _input_blocked():
		if not _was_blocked:
			reset_input()
		_was_blocked = true
		return
	if _was_blocked:
		_was_blocked = false
		_mode = "init"
		queue_redraw()
	if not _shown:
		return
	# While the help panel is open, release every held action so nothing walks
	# behind the overlay, and skip movement/joystick syncing.
	if _help_open:
		_release_all_actions()
		return
	# While the bag panel is open the whole screen belongs to the HUD: drop the
	# joystick and any held action so nothing drifts behind the panel.
	if _hud_node() != null and _hud_node().is_blocking():
		if _move_id != -1 or Input.is_action_pressed("jump") or Input.is_action_pressed("sprint") \
				or Input.is_action_pressed("rope_throw") or Input.is_action_pressed("interact"):
			_move_id = -1
			_stick = Vector2.ZERO
			queue_redraw()
			_release_all_actions()
		return
	_more_left = maxf(0.0,_more_left-_delta)
	_keep_running(_delta)
	_update_movement_actions()
	_sync_mode()


# ============================================================
# VISIBILITY
# ============================================================
func _should_show() -> bool:
	# Mobile UI only on real mobile builds (Android/iOS/web-mobile) or when
	# force_show is enabled in the inspector for desktop preview. Never on a
	# plain PC — desktop keeps the keyboard + mouse and must not be covered by
	# touch controls (some desktops report a touchscreen and previously the UI
	# popped up there and got in the way).
	if force_show:
		return true
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		return true
	return false


func _update_visibility() -> void:
	var want := _should_show()
	if want == _shown:
		return
	_shown = want
	visible = want
	if not want:
		reset_input()
		if _help_open:
			_set_help(false)


func _hud_node() -> Control:
	if _hud == null or not _hud.is_inside_tree():
		var candidate: Node = get_tree().get_first_node_in_group("survival_hud")
		if candidate is Control:
			_hud = candidate
	return _hud


# ============================================================
# TOUCH ROUTING — via _input (mouse_filter is IGNORE so the mouse is never
# blocked). Touches claimed by the HUD (bag/hotbar/panel) or landing on an
# action button are left to those controls; the bottom-left joystick dock is
# the ONLY movement control; every other touch starts camera look.
# ============================================================
func _input(event: InputEvent) -> void:
	# F10 toggles the mobile UI on/off — handy for previewing it on a PC
	# (Android/iOS builds show it automatically).
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10:
		force_show = not force_show
		return
	if not visible:
		return
	# Gameplay buttons are routed by finger ID, independently of the single
	# emulated mouse pointer used by ordinary menu widgets.
	if event is InputEventMouse and event.device == -1:
		if not _input_blocked():
			get_viewport().set_input_as_handled()
		return
	# While the help panel is open the screen belongs to it: no joystick, no
	# camera look (the panel's own buttons still work via the GUI).
	if _input_blocked():
		reset_input()
		return
	var wheel := _wheel()
	if wheel != null and wheel.open and (event is InputEventScreenTouch or event is InputEventScreenDrag) and (event.index != _move_id or _move_id == -1):
		return  # the weapon wheel reads every finger but the walking one
	if event is InputEventScreenTouch:
		if event.pressed:
			if _hud_node() != null and _hud_node().claims_touch(event.position):
				return  # bag / hotbar / open panel
			var button := _button_at(event.position)
			if button != null:
				if _button_touches.values().has(button):
					get_viewport().set_input_as_handled()
					return
				_button_touches[event.index] = button
				button.set_pressed_no_signal(true)
				button.button_down.emit()
				queue_redraw()
				get_viewport().set_input_as_handled()
				return
			if _move_id == -1 and _in_dock_zone(event.position):
				_start_move(event.index,event.position)
				_update_move(event.position)
			elif _look_id == -1:
				_start_look(event.index, event.position)
		else:
			if _button_touches.has(event.index):
				_release_touch_button(event.index, not event.canceled)
				get_viewport().set_input_as_handled()
				return
			_end_touch(event.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _button_touches.has(event.index):
			var held: Button = _button_touches[event.index]
			var actor:=_get_player()
			if held.is_visible_in_tree() and actor!=null and (held==_btn_blast or held in [_btn_use,_btn_fire2] and _bow_equipped):
				# A held SHOOT finger can aim by dragging, then release to fire.
				_update_look(event.relative)
				get_viewport().set_input_as_handled()
				return
			if not held.is_visible_in_tree() or not held.get_global_rect().grow(38.0).has_point(event.position):
				_release_touch_button(event.index, false)
			get_viewport().set_input_as_handled()
			return
		if _move_id != -1 and event.index == _move_id and _hud_node() != null and _hud_node().is_blocking():
			_move_id = -1
			_stick = Vector2.ZERO
			queue_redraw()
			_release_all_actions()
		elif event.index == _move_id:
			_update_move(event.position)
		elif event.index == _look_id:
			_update_look(event.relative)
		get_viewport().set_input_as_handled()
	# Mouse events are deliberately ignored here — desktop keeps mouse + keys.


func _over_button(pos: Vector2) -> bool:
	return _button_at(pos) != null


func _button_at(pos: Vector2) -> Button:
	var actor:=_get_player()
	var tools:=actor.get_node_or_null("PortableElectronics") if actor!=null else null
	if tools!=null:
		var tool_button:=tools.call("touch_button_at",pos) as Button
		if tool_button!=null:return tool_button
		var squad:=actor.get_node_or_null("CanvasLayer/ArmyBar")
		var squad_button:=squad.touch_button_at(pos) as Button if squad!=null else null
		if squad_button!=null:return squad_button
	for b in _all_buttons:
		if b != null and b.visible and b.get_global_rect().has_point(pos):
			return b
	# A thumb that lands just beside a button means that button.
	var near: Button = null;var best := 16.0
	for b in _all_buttons:
		if b == null or not b.visible: continue
		var gap := b.get_global_rect().get_center().distance_to(pos)-b.size.x*.5
		if gap < best: best = gap;near = b
	return near


func _release_touch_button(index: int, activate: bool) -> void:
	var button: Button = _button_touches[index]
	_button_touches.erase(index)
	button.set_pressed_no_signal(false)
	button.button_up.emit()
	if not activate and button == _btn_use and _bow_equipped:
		var p := _get_player()
		if p != null and p.get_node_or_null("SurvivalEquipment") != null:
			p.get_node("SurvivalEquipment").call("cancel_draw")
	if activate and button.is_visible_in_tree() and not button.disabled:
		button.pressed.emit()
	queue_redraw()


func _input_blocked() -> bool:
	return _help_open or get_tree().paused or GameSettings.is_open \
			or (_hud_node() != null and _hud_node().is_blocking())


func reset_input() -> void:
	for index in _button_touches.keys():
		_release_touch_button(int(index), false)
	_move_id = -1
	_look_id = -1
	_stick = Vector2.ZERO
	_knob = _dock
	_release_all_actions()
	var p := _get_player()
	if p != null:
		p.call("reset_look_input")
		var equipment := p.get_node_or_null("SurvivalEquipment")
		if equipment != null:
			equipment.call("set_aiming", false)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		reset_input()


## True when the touch is inside the joystick dock's grab zone (the ONLY
## place movement can start — everywhere else on the screen looks around).
func _in_dock_zone(pos: Vector2) -> bool:
	if pos.distance_to(_dock) <= _joy_radius() * dock_zone_scale: return true
	# Anywhere low on the left: the stick comes to the thumb.
	return pos.x < size.x*.30 and pos.y > size.y*.55

## Pushing the stick well past its rim runs, and one tap on RUN keeps running;
## both end when the stick is let go or pulled back.
func _keep_running(delta: float) -> void:
	# In the air RUN picks the speed; nothing may hold or press it there.
	if _in_flight():
		_run_on = false;_run_push = 0.0;_release_action("sprint");return
	var ahead := _move_id != -1 and _stick.y > .35
	_run_push = _run_push+delta if ahead and _far_push else 0.0
	if _run_push > .18: _run_on = true
	if not ahead: _run_on = false
	if _run_on and not _swimming: _press_action("sprint")
	elif not _run_on and not _btn_run.button_pressed: _release_action("sprint")


var _far_push := false
func _start_move(index: int, at: Vector2 = Vector2.INF) -> void:
	_move_id = index
	_far_push = false
	# Near its dock the stick stays there; further away it opens under the thumb.
	_base = _dock
	if at.is_finite() and at.distance_to(_dock) > _joy_radius()*dock_zone_scale:
		var edge := _joy_radius()+8.0
		_base = at.clamp(Vector2(edge,edge),size-Vector2(edge,edge))
	_knob = _base
	_stick = Vector2.ZERO
	queue_redraw()


func _update_move(pos: Vector2) -> void:
	var radius := _joy_radius()*0.62
	var delta := pos - _base
	var dist := delta.length()
	_far_push = dist > radius*1.75
	if dist > radius:
		delta = delta / dist * radius
		_knob = _base + delta
	else:
		_knob = pos
	_stick = Vector2(delta.x / radius, -delta.y / radius)
	if _stick.length() > 1.0:
		_stick = _stick.normalized()
	queue_redraw()


func _end_touch(index: int) -> void:
	if index == _move_id:
		_move_id = -1
		_stick = Vector2.ZERO
		queue_redraw()
	if index == _look_id:
		_look_id = -1


func _start_look(index: int, _pos: Vector2) -> void:
	_look_id = index


func _update_look(rel: Vector2) -> void:
	var p := _get_player()
	if p != null and p.has_method("add_look_input"):
		var adjusted := rel * (720.0/maxf(size.y,1.0))
		if GameSettings.invert_look:
			adjusted.y = -adjusted.y
		p.add_look_input(adjusted, look_sensitivity * GameSettings.look_speed)


func _joy_radius() -> float:
	return clampf(minf(size.x,size.y) * 0.115, 60.0, 86.0)


# ============================================================
# MOVE ACTIONS — synthesized every frame from the joystick vector
# ============================================================
func _update_movement_actions() -> void:
	if not visible:
		return
	if _move_id == -1:
		for a in ["move_forward", "move_back", "move_left", "move_right"]:
			_release_action(a)
		return
	var v := _stick
	# One round dead zone for the whole stick. Each axis then keeps its true share,
	# so small angles off straight ahead steer smoothly instead of snapping to
	# eight directions. Input.get_vector applies the final radial rescale.
	if v.length() <= joystick_deadzone:
		for a in ["move_forward", "move_back", "move_left", "move_right"]:
			_release_action(a)
		return
	_set_move_action("move_forward", clampf(v.y, 0.0, 1.0))
	_set_move_action("move_back", clampf(-v.y, 0.0, 1.0))
	_set_move_action("move_left", clampf(-v.x, 0.0, 1.0))
	_set_move_action("move_right", clampf(v.x, 0.0, 1.0))


func _set_move_action(action: StringName, strength: float) -> void:
	if strength <= 0.001:
		_release_action(action)
	elif not Input.is_action_pressed(action) or not is_equal_approx(Input.get_action_strength(action), strength):
		Input.action_press(action, strength)
		_owned_actions[action] = true


func _release_all_actions() -> void:
	for action in _owned_actions.keys():
		_release_action(action)


# ============================================================
# BUTTONS (invisible, icon art drawn in _draw)
# ============================================================
func _build_buttons() -> void:
	_btn_jump = _make_button("jump")
	_btn_rope = _make_button("hook")
	_btn_recall = _make_button("back")
	_btn_run = _make_button("run")
	_btn_use = _make_button("hand")
	_btn_aim = _make_button("aim")
	_btn_reload = _make_button("reload")
	_btn_blast = _make_button("blast")
	_btn_dive = _make_button("down")
	_btn_dodge = _make_button("dodge")
	_btn_sit = _make_button("sit")
	_btn_wheel = _make_button("wheel")
	_btn_fire2 = _make_button("shoot")
	_btn_edit = _make_button("pencil")
	_btn_second = _make_button("second")
	_btn_climb = _make_button("climb")
	_btn_build = _make_button("hammer")
	_btn_place = _make_button("check")
	_btn_rotate = _make_button("rot")
	_btn_next = _make_button("next")
	_btn_remove = _make_button("trash")
	_btn_help = _make_button("help")
	_btn_cam = _make_button("cam")
	_btn_look = _make_button("look")
	_btn_leave = _make_button("back")
	_btn_more = _make_button("more")

	_all_buttons = [_btn_jump, _btn_rope, _btn_recall, _btn_run, _btn_use, _btn_aim, _btn_reload, _btn_blast, _btn_dodge, _btn_sit, _btn_wheel, _btn_fire2, _btn_second, _btn_dive,
			_btn_climb, _btn_edit, _btn_build, _btn_place, _btn_rotate, _btn_next,
			_btn_remove, _btn_help, _btn_cam, _btn_look, _btn_leave, _btn_more]

	# Hold-style buttons: press the action on touch-down, release on touch-up.
	_btn_jump.button_down.connect(_press_action.bind("jump"))
	_btn_jump.button_up.connect(_release_action.bind("jump"))
	_btn_rope.button_down.connect(_on_cast_down)
	_btn_rope.button_up.connect(_release_action.bind("rope_throw"))
	_btn_run.button_down.connect(func() -> void:
		if _in_flight(): _suit().next_speed()
		else: _press_action("sprint"))
	_btn_run.button_up.connect(func() -> void: if not _run_on: _release_action("sprint"))
	_btn_run.pressed.connect(func() -> void: if _move_id != -1 and not _swimming and not _in_flight(): _run_on = not _run_on)
	_btn_dive.button_down.connect(_press_action.bind("move_down"))
	_btn_dive.button_up.connect(_release_action.bind("move_down"))
	_btn_build.button_down.connect(_press_action.bind("build"))
	_btn_build.button_up.connect(_release_action.bind("build"))
	_btn_place.button_down.connect(_press_action.bind("place_build"))
	_btn_place.button_up.connect(_release_action.bind("place_build"))
	_btn_rotate.button_down.connect(_press_action.bind("rotate_build"))
	_btn_rotate.button_up.connect(_release_action.bind("rotate_build"))
	_btn_next.button_down.connect(_press_action.bind("cycle_build"))
	_btn_next.button_up.connect(_release_action.bind("cycle_build"))
	_btn_remove.button_down.connect(_press_action.bind("remove_build"))
	_btn_remove.button_up.connect(_release_action.bind("remove_build"))
	_btn_recall.button_down.connect(_request_rope_return)
	_btn_recall.button_up.connect(_release_action.bind("rope_cancel"))

	# Tap-style: USE is momentary (like pressing E), EDIT picks the aimed piece,
	# CLIMB boards the raft directly (same as E while swimming next to it).
	_btn_use.button_down.connect(_on_use_down)
	_btn_use.button_up.connect(_release_action.bind("interact"))
	_btn_aim.pressed.connect(_on_aim_pressed)
	_btn_reload.pressed.connect(func() -> void: _combat_call("Firearms","start_reload"))
	_btn_blast.button_down.connect(func() -> void:
		if _remote()!=null and _remote().driving!=null:
			if visible and not _input_blocked(): _remote().trigger(true)
		else: _combat_call("SuitPowers","press"))
	_btn_blast.button_up.connect(func() -> void:
		var p := _get_player()
		if p != null and p.has_node("RobotArmy"): p.get_node("RobotArmy").remote.trigger(false)
		if p != null: p.get_node("SuitPowers").call("release"))
	_btn_dodge.button_down.connect(func() -> void:
		if _remote()!=null and _remote().driving!=null:
			if visible and not _input_blocked(): _remote().power()
		else: _combat_call("Dodge","start"))
	_btn_sit.button_down.connect(func() -> void: _combat_call("SurvivorMoves","toggle_sit"))
	_btn_second.button_down.connect(func() -> void: if visible and not _input_blocked() and _get_player()!=null: _get_player().call("use_second"))
	_btn_fire2.button_down.connect(_on_use_down)
	_btn_fire2.button_up.connect(_release_action.bind("interact"))
	_btn_wheel.button_down.connect(_open_wheel)
	_btn_edit.pressed.connect(_on_edit_pressed)
	_btn_climb.pressed.connect(_on_climb_pressed)
	_btn_help.pressed.connect(_toggle_help)
	_btn_more.pressed.connect(func() -> void: _more_left = 0.0 if _more_left > 0.0 else 6.0)
	for seldom in [_btn_help,_btn_cam,_btn_look]: seldom.pressed.connect(func() -> void: _more_left = minf(_more_left,2.5))
	_btn_cam.pressed.connect(_on_cam_pressed)
	_btn_look.pressed.connect(func() -> void:
		var p := _get_player()
		if p!=null and not _input_blocked(): p.call("toggle_look_around"))
	_btn_leave.pressed.connect(func():
		var actor:=_get_player()
		if actor!=null and not _input_blocked() and is_instance_valid(actor.boat_vehicle):actor.boat_vehicle.disembark())

	for b in _all_buttons:
		add_child(b)
		b.pressed.connect(_queue_redraw)
		b.button_down.connect(_queue_redraw)
		b.button_up.connect(_queue_redraw)
	_sync_mode()


func _on_cam_pressed() -> void:
	if _remote()!=null and _remote().on_screen: _remote().swap();return
	var p := _get_player()
	if p != null and p.has_method("cycle_camera_mode"):
		p.call("cycle_camera_mode")


func _queue_redraw() -> void:
	queue_redraw()

func _on_cast_down() -> void:
	var p := _get_player()
	if visible and not _input_blocked() and p != null and p.get("rope_gun_selected") == true and p.get_node("RopeSystem").can_cast():
		_press_action("rope_throw")

func _on_use_down() -> void:
	_press_action("interact")
	var p := _get_player()
	if p != null and _bow_equipped and p.get("active_item") in ["Bow","Spear"] and not is_instance_valid(p.get("boat_vehicle")) and visible and not _input_blocked():
		# Start the dedicated mobile draw at touch-down, even between physics
		# ticks. begin_draw ignores the subsequent keyboard/action poll.
		p.get_node("SurvivalEquipment").call("begin_draw")


func _combat_call(node: String, method: String) -> void:
	var p := _get_player()
	if visible and p != null and not _input_blocked(): p.get_node(node).call(method)

## Somewhere else now (remote_control.gd), or null in his own body.
func _remote() -> Node:
	var p := _get_player()
	var army := p.get_node_or_null("RobotArmy") if p != null else null
	return army.remote if army != null and army.remote.on else null

func _wheel() -> Node:
	var p := _get_player()
	return p.get_node_or_null("CanvasLayer/WeaponWheel") if p != null else null

## The finger that opened the wheel now belongs to it; the other thumb keeps
## walking.
func _open_wheel() -> void:
	var wheel := _wheel()
	if wheel == null or not visible or _input_blocked(): return
	var finger := -1
	for index in _button_touches: if _button_touches[index] == _btn_wheel: finger = int(index)
	if not wheel.call("show_wheel",finger,_move_id): return
	for index in _button_touches.keys(): _release_touch_button(int(index),false)
	_look_id = -1

func _suit() -> Node: return get_tree().get_first_node_in_group("player").get_node_or_null("ExoSuit") if get_tree().get_first_node_in_group("player")!=null else null
func _in_flight() -> bool: return _suit()!=null and _suit().flying
func _press_action(action: StringName) -> void:
	if visible and not _input_blocked():
		Input.action_press(action)
		_owned_actions[action] = true


func _release_action(action: StringName) -> void:
	if _owned_actions.has(action):
		Input.action_release(action)
		_owned_actions.erase(action)

func _request_rope_return() -> void:
	if not visible or _input_blocked(): return
	_press_action(&"rope_cancel")
	var actor := _get_player()
	if actor != null and actor.get_node_or_null("RopeSystem") != null:
		actor.get_node("RopeSystem").call("request_return")


## One tap = the desktop "E, E" double-pickup of the piece under the crosshair.
func _on_edit_pressed() -> void:
	var p := _get_player()
	if p == null or not visible:
		return
	if p.has_method("_handle_double_click_edit"):
		p.call("_handle_double_click_edit")
		p.call("_handle_double_click_edit")


## Tap = pull the player out of the water onto the nearest deck edge. The
## button only appears while swimming next to the raft/foundation, so the
## press always succeeds (climb_out no-ops if the ledge moved away).
func _on_climb_pressed() -> void:
	var p := _get_player()
	if p == null or not visible:
		return
	if _tree_climb:
		p.get_node("TreeClimber").call("press")
		return
	if p.has_method("climb_out"):
		p.call("climb_out")


func _make_button(kind: String) -> Button:
	var b := Button.new()
	b.text = ""
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.set_meta("icon_kind", kind)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, empty)
	return b


# ============================================================
# MODE SYNC — which buttons are visible, and what BUILD does per mode.
# ============================================================
func _on_aim_pressed() -> void:
	var p := _get_player()
	if p != null and not _input_blocked():
		var equipment := p.get_node_or_null("SurvivalEquipment")
		if equipment != null:
			equipment.call("toggle_aim")
	queue_redraw()

var _more_open := false
## In the hand for one purpose: beside them nothing about building is offered.
const HAND_THINGS := ["Tumbler","Can","Water","Bandage","Medkit","Diving Tank","Life Vest","Cooking Foil","Banana Leaf","Battery"]
var _plain := false
func _sync_mode() -> void:
	var p := _get_player()
	var editing: bool = p != null and p.get("_editing") != null
	var building: bool = p != null and p.get("build_mode") == true
	var swimming: bool = p != null and p.get("is_swimming") == true
	var boating: bool=p!=null and is_instance_valid(p.get("boat_vehicle"))
	var carrying: bool=p!=null and p.has_node("HuntingCargo") and is_instance_valid(p.get_node("HuntingCargo").held)
	var cargo_busy: bool=p!=null and ((p.has_node("HuntingCargo") and p.get_node("HuntingCargo").busy()) or (p.has_node("OceanSalvage") and p.get_node("OceanSalvage").busy()) or (p.has_node("TreasureHunt") and p.get_node("TreasureHunt").busy()) or (p.has_node("RaftDefense") and p.get_node("RaftDefense").busy()))
	var rope: Node = null
	if p != null:
		rope = p.get_node_or_null("RopeSystem")
	var rope_busy: bool = rope != null and rope.has_method("is_active") and bool(rope.call("is_active"))
	var rope_can_recall: bool = rope != null and rope.has_method("is_active") and bool(rope.call("is_active")) and int(rope.get("_state")) < 4

	var mode := "edit" if editing else ("build" if building else "normal")
	var can_edit := false
	if mode == "normal" and p != null and p.get("aim_valid") == true:
		var c: Node = p.get("aim_collider") if is_instance_valid(p.get("aim_collider")) else null
		if c != null and p.has_method("_find_editable_target"):
			can_edit = p.call("_find_editable_target", c) != null
	var can_interact := false
	if mode == "normal" and p != null and p.has_method("can_interact_now"):
		can_interact = bool(p.call("can_interact_now"))
	if cargo_busy:can_interact=false
	var can_climb := false
	if mode == "normal" and swimming and p != null and p.has_method("can_climb_out"):
		can_climb = bool(p.call("can_climb_out"))
	# Beside a tree CLIMB sits left of USE; on it, each press is one step up.
	var climber: Node = p.get_node_or_null("TreeClimber") if p != null else null
	var tree_climb: bool = mode == "normal" and climber != null and not cargo_busy and (climber.active or climber.can_start())

	var use_caption := str(p.call("interaction_caption")) if p != null and p.has_method("interaction_caption") else "USE"
	var second := str(p.call("second_caption")) if can_interact and p.has_method("second_caption") else ""
	var second_new := second != _second_caption;_second_caption = second
	var moving := _move_id != -1
	var rope_equipped: bool = p != null and p.get("rope_gun_selected") == true and not carrying and not cargo_busy and rope != null and rope.can_cast()
	var bow_equipped: bool = p != null and p.get("active_item") in ["Bow","Spear","Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword","Harpoon Gun","Net Gun"] and not boating and not carrying and not cargo_busy and not (use_caption.begins_with("COLLECT ") and p._suit_catch()!=null) and use_caption not in ["CARRY / CUT","RECOVER CARGO","OPEN BOTTLE"] and str(p.get_node("TitanRider").call("caption")).is_empty()
	var can_build: bool = mode != "normal"
	if p != null:
		var raft := get_tree().get_first_node_in_group("raft") as Node3D
		can_build = can_build or (raft != null and (p as Node3D).global_position.distance_to(raft.global_position) <= 9.0)
		can_build = can_build or (can_edit and float(p.get("aim_distance")) <= 5.0)
	if boating or carrying or cargo_busy:can_build=false;can_climb=false;can_edit=false
	var can_reload: bool = p != null and bow_equipped and bool(p.get_node("Firearms").call("can_reload"))
	var can_blast: bool = p != null and not boating and not carrying and bool(p.get_node("ExoSuit").call("armed"))
	var flying: bool = can_blast and p.get_node("ExoSuit").flying
	var fists: bool = p != null and not boating and not carrying and not cargo_busy and not swimming and not (climber != null and climber.active)
	var fight: bool = fists and (can_blast or bow_equipped or bool(p.get_node("RobotDirector").call("fighting")))
	var wheel: bool = fists and _wheel() != null and (can_blast or bow_equipped or bool(p.get_node("RobotDirector").call("fighting")) or not _wheel().call("owned").is_empty())
	var trigger2: bool = bow_equipped and p.get("active_item") not in ["Bow","Spear"] and not swimming
	var away := _remote()
	if away != null:            # flying a robot, or the suit on its own
		can_interact=mode=="normal" and away.bag.target()!=null;can_edit=false;can_climb=false;tree_climb=false;can_build=false;rope_equipped=false;swimming=false
		if away.driving!=null: can_blast=true;flying=true;fight=true;bow_equipped=false;can_reload=false;wheel=false;trigger2=false
	var more := _more_left > 0.0 or bool(p.get("look_around")) if p != null else _more_left > 0.0
	if more != _more_open: _more_open = more;_fight_state = []
	# Only what belongs to the thing in his hand or the thing he looks at. The rest
	# (moving a built piece, the build menu) waits behind the three dots.
	var in_hand := str(p.get("active_item")) if p != null else ""
	var plain: bool = in_hand in HAND_THINGS or preload("res://scripts/food_rules.gd").edible(in_hand)
	var use_shown: bool = can_interact and use_caption not in ["GROWING","READY",""]
	if mode == "normal" and not more:
		if plain or use_shown or bow_equipped: can_edit = false
		if plain: can_build = false
	var fight_state := [flying,fight,wheel,trigger2,p.get_node("SuitPowers").chosen if can_blast else "",int(flying and p.get_node("ExoSuit").boosting)+int(flying and p.get_node("ExoSuit").sonic),p!=null and p.has_node("SurvivorMoves") and (p.get_node("SurvivorMoves").sitting or p.get_node("SurvivorMoves").seat_near()!=null),away!=null and away.driving!=null]
	var hand_new := plain != _plain;_plain = plain
	if not second_new and not hand_new and fight_state == _fight_state and can_reload == _btn_reload.visible and can_blast == _btn_blast.visible and mode == _mode and rope_busy == _rope_busy and swimming == _swimming \
			and can_edit == _can_edit and can_interact == _can_interact and can_climb == _can_climb and tree_climb == _tree_climb \
			and moving == _moving and rope_equipped == _rope_equipped and bow_equipped == _bow_equipped and can_build == _can_build and use_caption == _use_caption and boating==_boating:
		return
	_fight_state = fight_state
	_use_caption = use_caption
	_moving = moving
	_rope_equipped = rope_equipped
	_bow_equipped = bow_equipped
	_boating=boating
	_can_build = can_build
	_mode = mode
	_rope_busy = rope_busy
	_swimming = swimming
	_can_edit = can_edit
	_can_interact = can_interact
	_can_climb = can_climb
	_tree_climb = tree_climb

	var normal: bool = mode == "normal"
	_btn_reload.visible = normal and can_reload
	_btn_blast.visible = normal and can_blast and not swimming
	_btn_dodge.visible = normal and fight
	_btn_wheel.visible = normal and wheel
	_btn_fire2.visible = false
	_btn_second.visible = normal and can_interact and _second_caption!=""
	_btn_jump.visible = normal and not boating
	_btn_leave.visible = normal and boating and use_caption!="LEAVE BOAT"
	_btn_run.visible = normal and (moving or flying) and not boating
	_btn_sit.visible = normal and not _plain and not _btn_run.visible and not fight and bool(fight_state[6])
	# The HAND button only appears when the center crosshair is actually over
	# an interactable (debris / door / usable piece) — same logic as the E key.
	_btn_use.visible = normal and can_interact and not (can_climb and not tree_climb) and use_caption not in ["GROWING","READY",""]
	_btn_aim.visible = normal and bow_equipped
	_btn_dive.visible = normal and (swimming or flying)
	_place_dodge()
	# CLIMB appears ONLY while swimming right next to the raft/foundation
	# (same test as the E key) — never on land, never in open water.
	_btn_climb.visible = normal and (can_climb or tree_climb)
	_btn_climb.position = _btn_dive.position if tree_climb else _btn_use.position
	_btn_climb.size = _btn_dive.size if tree_climb else _btn_use.size
	_btn_rope.visible = normal and rope_equipped and not rope_busy
	_btn_recall.visible = normal and rope_can_recall
	_btn_edit.visible = normal and can_edit
	_btn_place.visible = mode != "normal"
	_btn_rotate.visible = mode != "normal"
	_btn_next.visible = mode == "build"
	_btn_remove.visible = mode == "edit"
	# Help and camera view mode are available in every mode.
	_btn_build.visible = can_build
	_btn_more.visible = true
	_btn_help.visible = _more_open
	_btn_cam.visible = _more_open
	_btn_look.visible = _more_open
	for index in _button_touches.keys():
		var held: Button = _button_touches[index]
		if not held.visible:
			_release_touch_button(int(index), false)

	# If a hold-style button vanished while held (e.g. the target moved away
	# from the crosshair mid-press), release its action so it never sticks.
	if not _btn_use.visible:
		_release_action("interact")
	if not _btn_rope.visible:
		_release_action("rope_throw")
	if not _btn_run.visible:
		_run_on = false
		_release_action("sprint")

	queue_redraw()


# ============================================================
# LAYOUT — right-edge cluster; everything scales with the viewport.
# ============================================================
func _layout() -> void:
	var vp := size
	if vp.x <= 0.0 or vp.y <= 0.0: return
	var scale_factor := clampf(vp.y / 720.0, 0.80, 1.35)
	var margin := 16.0 * scale_factor
	var gap := 12.0 * scale_factor
	var primary := 92.0 * scale_factor
	var secondary := 76.0 * scale_factor
	var utility := 60.0 * scale_factor
	var right := vp.x - margin
	var bottom := vp.y - margin
	var jr := _joy_radius()
	# Keep the complete stick inside the screen and above any overlapping bag dock.
	var slot := clampf(vp.y*0.083,48.0,74.0)
	var bar_width := slot*8.0+slot*0.14*7.0
	var dock_x := maxf(margin+jr+12.0,vp.x*0.105)
	var reserve := slot+90.0 if (vp.x-bar_width)*0.5 < dock_x+jr+12.0 else 24.0
	_dock = Vector2(dock_x,bottom-jr-reserve)
	# Right-thumb cluster in two columns, every button on its own spot:
	#   outer column (by the edge): JUMP at the bottom, RUN above it, CAST above
	#   that and RETURN on top; inner column: a large USE/COLLECT at the bottom,
	#   AIM above it and EDIT on top. DIVE sits left of USE at the bottom edge.
	var big := 124.0 * scale_factor
	var outer_x := right - primary
	var inner_left := outer_x - gap - big
	# On squarer screens (4:3 tablets) the centred inventory bar reaches under the
	# right-thumb cluster; lift the whole cluster above the bar and its held-item card.
	var bar_right := (vp.x + bar_width) * 0.5
	# Only the inner column and DIVE sit over the bar; the outer column stays put so
	# it keeps clear of the MAP/CRAFT shortcuts above it.
	var inner_bottom := bottom
	if bar_right + gap > inner_left - gap - utility:
		inner_bottom = bottom - (slot + 70.0 + gap * 0.5)
	_btn_jump.position = Vector2(outer_x, bottom - primary)
	_btn_jump.size = Vector2.ONE * primary
	_btn_leave.position=_btn_jump.position;_btn_leave.size=_btn_jump.size
	_btn_run.position = Vector2(right - (primary + utility) * 0.5, _btn_jump.position.y - gap - utility)
	_btn_run.size = Vector2.ONE * utility
	_btn_sit.position = _btn_run.position;_btn_sit.size = _btn_run.size
	_btn_rope.position = Vector2(outer_x, _btn_run.position.y - gap - primary)
	_btn_rope.size = Vector2.ONE * primary
	_btn_recall.size = Vector2.ONE * secondary
	_btn_use.position = Vector2(inner_left, inner_bottom - big)
	_btn_use.size = Vector2.ONE * big
	_btn_climb.position = Vector2(inner_left - gap - utility, inner_bottom - utility) if _tree_climb else _btn_use.position
	_btn_climb.size = Vector2.ONE * utility if _tree_climb else _btn_use.size
	_btn_aim.position = Vector2(inner_left + (big - secondary) * 0.5, _btn_use.position.y - gap - secondary)
	_btn_aim.size = Vector2.ONE * secondary
	_btn_edit.position = Vector2(inner_left + (big - utility) * 0.5, _btn_aim.position.y - gap - utility)
	_btn_edit.size = Vector2.ONE * utility
	# RETURN goes above CAST, but the HUD's MAP/CRAFT shortcut column (same
	# formula as survival_hud.gd) owns the right edge there, so keep RETURN left of
	# that column and above EDIT instead of overlapping CRAFT.
	var shortcut_x := vp.x - 76.0 * scale_factor
	_btn_recall.position = Vector2(
		minf(right - (primary + secondary) * 0.5, shortcut_x - gap - secondary),
		minf(_btn_rope.position.y - gap - secondary, _btn_edit.position.y - gap * 0.5 - secondary))
	_btn_dive.position = Vector2(inner_left - gap - utility, inner_bottom - utility)
	_btn_dive.size = Vector2.ONE * utility
	# Combat: RELOAD takes CAST's spot (a gun and the rope gun are never held
	# together); BLAST sits left of AIM, clear of USE and DIVE below it.
	_btn_reload.position = _btn_rope.position + Vector2.ONE * (primary - secondary) * 0.5
	_btn_reload.size = Vector2.ONE * secondary
	_btn_blast.position = Vector2(inner_left - gap - secondary, _btn_aim.position.y)
	_btn_blast.size = Vector2.ONE * secondary
	_btn_dodge.size = Vector2.ONE * utility
	_place_dodge()
	# The left hand has its own pair above the joystick: the weapon wheel by the
	# edge and a second trigger, so firing never means letting go of the view.
	_btn_wheel.size = Vector2.ONE * secondary
	_btn_wheel.position = Vector2(maxf(margin,_dock.x-jr-gap*.5),_dock.y-jr-gap-secondary)
	# Every firing and hitting button is on the right; the left has movement,
	# the weapon wheel and the scope (AIM).
	_btn_fire2.size = Vector2.ONE * secondary
	_btn_fire2.position = _btn_aim.position
	# The other choice stands right above the big button (AIM has moved left).
	_btn_second.size = _btn_fire2.size;_btn_second.position = _btn_fire2.position
	_btn_aim.position = _btn_wheel.position + Vector2(secondary+gap,0)
	# Build mode reuses the same thumb spots: PLACE where CAST is, ROT where USE is.
	_btn_place.position = _btn_rope.position
	_btn_place.size = _btn_rope.size
	_btn_rotate.position = Vector2(inner_left + (big - secondary) * 0.5, inner_bottom - secondary)
	_btn_rotate.size = Vector2.ONE * secondary
	_btn_next.position = Vector2(_btn_rotate.position.x, _btn_rotate.position.y - gap - secondary)
	_btn_next.size = Vector2.ONE * secondary
	_btn_remove.position = _btn_jump.position
	_btn_remove.size = _btn_jump.size
	# Small utility row hugs the upper-right, above the edge shortcuts.
	var utility_y := 152.0 * scale_factor
	var utility_x := right - utility
	_btn_build.position = Vector2(utility_x, utility_y)
	_btn_build.size = Vector2.ONE * utility
	_btn_more.position = Vector2(utility_x - utility - gap, utility_y)
	_btn_more.size = Vector2.ONE * utility
	_btn_cam.position = _btn_more.position - Vector2(utility + gap, 0)
	_btn_cam.size = Vector2.ONE * utility
	# Square screens have no room for a longer row: the rest hangs under it.
	var row: bool = vp.x > vp.y * 1.5
	_btn_look.position = _btn_cam.position - Vector2(utility + gap, 0) if row else _btn_more.position + Vector2(0, utility + gap)
	_btn_help.position = _btn_look.position - Vector2(utility + gap, 0)
	_btn_help.size = Vector2.ONE * utility
	_btn_look.size = Vector2.ONE * utility
	queue_redraw()


## DODGE has DIVE's corner beside USE, and moves up while DIVE is needed.
func _place_dodge() -> void:
	_btn_dodge.position = _btn_dive.position - Vector2(0,_btn_dodge.size.y+6.0 if _btn_dive.visible else 0.0)


# ============================================================
# ICON ART — every visible action button is painted here as a dark glassy
# circle with an original white vector glyph (reference-style).
# ============================================================
func _button_icon_kind(b: Button) -> String:
	var kind: String = str(b.get_meta("icon_kind", "?"))
	if b == _btn_run and _swimming:
		return "swim"
	if b == _btn_use and _bow_equipped:
		return "shoot"
	if b == _btn_use:
		if _use_caption in ["OPEN","CLOSE"]:return "door"
		if _use_caption in ["EAT","DRINK","TAKE WATER","COLLECT WATER","FILTER WATER","WATER"]:return "meal" if _use_caption=="EAT" else "water"
		if _use_caption in ["PLANT","HARVEST","CLEAR"] or _use_caption.begins_with("COLLECT"):return "hand"
		if _use_caption=="TAKE FOOD" or _use_caption.begins_with("COOK") or _use_caption.begins_with("BOILING"):return "cook"
		if _use_caption.begins_with("LIGHT"):return "light"
	if b == _btn_second:return "light" if _second_caption=="LIGHT FIRE" else ("meal" if _second_caption=="EAT" else "water")
	if _use_caption=="PUT ON FIRE" and b == _btn_use:return "cook"
	if b == _btn_build:
		# The build toggle morphs with its mode: hammer = enter, X = exit/cancel.
		kind = "x" if (_mode == "build" or _mode == "edit") else "hammer"
	return kind


func _draw() -> void:
	if not visible or _input_blocked():
		return
	var radius := _joy_radius()
	_draw_dpad(_base if _move_id != -1 else _dock, radius, _knob if _move_id != -1 else _dock)

	# Action buttons on top of the D-pad? No — buttons live bottom-right; draw
	# them after so nothing overlaps incorrectly.
	for b in _all_buttons:
		if b == null or not b.visible:
			continue
		_draw_action_button(b)


func _draw_action_button(b: Button) -> void:
	var rect := b.get_global_rect()
	var center := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	var pressed := b.is_pressed() or b.has_focus()
	var ring: Color = UI_SURFACE.BRASS
	var kind := _button_icon_kind(b)

	# Dynamic luminous halo for actionable / contextual buttons
	if b == _btn_use:
		var pulse := 0.25 + 0.15 * sin(Time.get_ticks_msec() * 0.006)
		draw_circle(center, r * 1.04, Color(1.0, 0.85, 0.40, pulse))
		ring = Color(1.0, 0.88, 0.45, 0.98)
	elif b == _btn_climb:
		var pulse := 0.28 + 0.16 * sin(Time.get_ticks_msec() * 0.007)
		draw_circle(center, r * 1.15, Color(0.35, 0.85, 0.95, pulse))
		ring = Color(0.40, 0.92, 1.0, 0.98)
	elif b == _btn_rope and _rope_equipped:
		draw_circle(center, r * 1.08, Color(0.30, 0.80, 0.85, 0.18))
		ring = Color(0.45, 0.90, 0.88, 0.95)
	elif kind == "hammer" and _mode == "normal":
		ring = Color(0.50, 0.88, 0.60, 0.85)
	elif kind == "x":
		ring = Color(0.95, 0.40, 0.35, 0.90)
	elif kind == "check":
		draw_circle(center, r * 1.10, Color(0.35, 0.92, 0.55, 0.22))
		ring = Color(0.38, 0.95, 0.60, 0.95)
	elif kind == "trash":
		ring = Color(0.95, 0.35, 0.30, 0.90)
	elif b == _btn_run:
		if pressed or (_fight_state.size() > 5 and _fight_state[5] > 0):
			draw_circle(center, r * 1.08, Color(0.95, 0.75, 0.35, 0.25))
			ring = Color(0.98, 0.82, 0.45, 0.98)
		else:
			ring = Color(0.70, 0.78, 0.70, 0.80)

	UI_SURFACE.dial(self, center, r * 0.92, ring, pressed)
	var col := Color(1, 1, 1, 0.94) if not pressed else Color(1, 1, 1, 1.0)
	_draw_icon_glyph(b, center - Vector2(0, r * 0.09), r * 0.48, col)
	var label := _button_caption(b)
	var font := ThemeDB.fallback_font
	var fs := int(clampf(r * 0.30, 11.0, 17.0))
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var text_pos := center + Vector2(-width * 0.5, r * 0.64)
	# Draw crisp text drop shadow for maximum outdoor readability
	draw_string(font, text_pos + Vector2(1, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
	draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _button_caption(b: Button) -> String:
	if b==_btn_leave:return "LEAVE BOAT"
	if b == _btn_run and _swimming:
		return "FAST SWIM"
	if b == _btn_aim:
		var p := _get_player()
		var equipment := p.get_node_or_null("SurvivalEquipment") if p != null else null
		return "UN-AIM" if equipment != null and equipment.get("aiming") else "AIM"
	if b == _btn_blast and _remote() != null and _remote().driving != null: return "FIRE"
	if b == _btn_dodge and _remote() != null and _remote().driving != null: return str(_remote().driving.spec().power)
	if b == _btn_blast: return {"Palm Blast":"PALM","Wrist Guns":"GUNS","Twin Beams":"BEAMS","Flame":"FLAME","Missiles":"MISSILES","Chest Beam":"BEAM","Shockwave":"SHOCK"}.get(str(_get_player().get_node("SuitPowers").chosen),"POWER") if _get_player() != null else "POWER"
	if b == _btn_fire2 and _get_player() != null and _get_player().get("active_item") == "Power Sword": return "SWING"
	if b == _btn_second: return _second_caption
	if b == _btn_use:
		var player := _get_player()
		if player != null and player.has_method("interaction_caption"):
			return str(player.call("interaction_caption"))
	var suited: bool = _fight_state.size() > 4 and _fight_state[4] != ""
	var captions := {"jump": "FLY" if suited else "JUMP", "run": ["FAST FLY","SONIC","SLOW"][_fight_state[5]] if suited and _fight_state[0] else "RUN", "hand": "USE", "down": "DOWN" if _fight_state.size() > 0 and _fight_state[0] else "DIVE", "dodge": "DODGE", "sit": "STAND" if _get_player() != null and _get_player().get_node("SurvivorMoves").sitting else "SIT", "wheel": "WEAPONS", "shoot": "FIRE", "reload": "RELOAD", "blast": "BLAST", "hook": "CAST", "back": "RETURN", "climb": "CLIMB", "hammer": "BUILD", "x": "CANCEL", "check": "PLACE", "rot": "ROTATE", "next": "NEXT", "pencil": "EDIT", "trash": "REMOVE", "help": "HELP", "cam": "VIEW", "more": "LESS" if _more_open else "MORE", "look": "BACK" if _get_player() != null and _get_player().look_around else "LOOK"}
	return str(captions.get(_button_icon_kind(b), "USE"))


func _draw_icon_glyph(b: Button, center: Vector2, r: float, col: Color) -> void:
	var w := clampf(r * 0.26, 3.0, 7.0)
	var kind := _button_icon_kind(b)
	match kind:
		"cam":
			draw_arc(center, r * 0.72, -PI * 0.35, PI * 0.35, 16, col, maxf(w * 0.45, 1.5), true)
			draw_arc(center, r * 0.72, PI * 0.65, PI * 1.35, 16, col, maxf(w * 0.45, 1.5), true)
			draw_circle(center, r * 0.34, col)
			draw_circle(center + Vector2(r * 0.1, -r * 0.1), r * 0.12, Color(0.08, 0.12, 0.18))
		"look":
			# An eye inside a turning arrow.
			draw_arc(center,r*.80,-PI*.05,PI*1.55,30,col,maxf(w*.45,1.5),true)
			var end := center+Vector2.from_angle(PI*1.55)*r*.80
			draw_colored_polygon(PackedVector2Array([end+Vector2(-r*.10,-r*.24),end+Vector2(r*.30,r*.04),end+Vector2(-r*.14,r*.24)]),col)
			draw_arc(center+Vector2(0,r*.30),r*.52,-PI*.82,-PI*.18,16,col,maxf(w*.5,1.6),true)
			draw_arc(center-Vector2(0,r*.30),r*.52,PI*.18,PI*.82,16,col,maxf(w*.5,1.6),true)
			draw_circle(center,r*.18,col)
		"sit":
			draw_circle(center+Vector2(-r*.22,-r*.58),r*.20,col)
			draw_polyline(PackedVector2Array([center+Vector2(-r*.26,-r*.28),center+Vector2(-r*.34,r*.42),center+Vector2(r*.16,r*.02),center+Vector2(r*.42,r*.52),center+Vector2(r*.70,r*.52)]),col,w*.9,true)
			draw_line(center+Vector2(-r*.7,r*.62),center+Vector2(r*.8,r*.62),col,maxf(w*.4,1.5),true)
		"aim":
			draw_arc(center, r * 0.65, 0.0, TAU, 24, col, maxf(w * 0.4, 1.0), true)
			for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(center + direction * r * 0.45, center + direction * r, col, maxf(w * 0.4, 1.0), true)
		"reload":
			draw_arc(center,r*.66,-PI*.35,PI*1.25,26,col,maxf(w*.5,2.0),true)
			var tip := center+Vector2.from_angle(-PI*.35)*r*.66
			draw_colored_polygon(PackedVector2Array([tip+Vector2(-r*.34,-r*.10),tip+Vector2(r*.16,-r*.30),tip+Vector2(r*.10,r*.24)]),col)
			for shell in 3:draw_line(center+Vector2((shell-1)*r*.22,-r*.20),center+Vector2((shell-1)*r*.22,r*.24),col,maxf(w*.5,2.0),true)
		"blast":
			var powers := _get_player().get_node("SuitPowers") if _get_player() != null else null
			if powers != null:
				preload("res://scripts/weapon_wheel.gd").power_icon(self,powers.chosen,center,r*.95,Color(.62,.92,1.0,col.a))
		"dodge":
			# A tumbling figure: a curled body and the arc it rolls along.
			draw_arc(center,r*.72,-PI*.92,PI*.12,26,col,maxf(w*.55,2.0),true)
			var nose := center+Vector2.from_angle(PI*.12)*r*.72
			draw_colored_polygon(PackedVector2Array([nose+Vector2(-r*.30,-r*.08),nose+Vector2(r*.22,-r*.12),nose+Vector2(-r*.02,r*.34)]),col)
			draw_circle(center+Vector2(-r*.10,-r*.06),r*.17,col)
			draw_arc(center+Vector2(0,r*.16),r*.30,-PI*.9,PI*.55,18,col,maxf(w*.8,3.0),true)
		"wheel":
			for part in 6: draw_arc(center,r*.72,part*TAU/6.0+.10,(part+1)*TAU/6.0-.10,8,col if part!=5 else Color(1,.82,.45,col.a),maxf(w*1.1,3.5),true)
			draw_circle(center,r*.20,col)
		"shoot":
			var armed := str(_player.get("active_item")) if is_instance_valid(_player) else "Bow"
			Icons.item_icon(self, armed if armed in ["Spear","Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword","Harpoon Gun","Net Gun"] else "Bow", center, r * 1.35)
		"jump":
			Icons.jump(self, center, r, w*0.65, col)
		"door":
			Icons.door(self,center,r,w,col)
		"meal","cook":
			Icons.meal(self,center,r,w,col)
		"water":
			Icons.status_icon(self,"thirst",center,r,col)
		"light":
			Icons.item_icon(self,"Torch",center,r)
		"down":
			Icons.arrow_down(self, center, r, w, col)
		"back":
			Icons.arrow_left(self, center, r, w, col)
		"next":
			Icons.chevrons(self, center, Vector2.RIGHT, r, w, col)
		"check":
			Icons.check(self, center, r, w, col)
		"x":
			Icons.cross(self, center, r, w, col)
		"run":
			Icons.run(self, center, r * 1.15, w * 0.9, col)
		"swim":
			Icons.swim(self, center, r, w * 0.7, col)
		"hand":
			Icons.hand(self, center, r, w * 0.7, col)
		"climb":
			# Arrow up out of a wave — "pull yourself onto the raft".
			Icons.arrow_up(self, center + Vector2(0, -r * 0.1), r * 0.6, w, col)
			var wy := center.y + r * 0.45
			var wpts := PackedVector2Array()
			for wi in range(5):
				var wt := float(wi) / 4.0
				wpts.append(Vector2(center.x - r * 0.6 + wt * r * 1.2, wy + sin(wt * PI) * r * 0.18))
			draw_polyline(wpts, col, maxf(w * 0.7, 1.5), true)
		"hook":
			Icons.item_icon(self, "Rope Gun", center, r * 1.65)
		"hammer":
			Icons.hammer(self, center, r, w, col)
		"pencil":
			Icons.pencil(self, center, r, w, col)
		"trash":
			Icons.trash(self, center, r, w, col)
		"rot":
			Icons.rotate(self, center, r, w, col)
		"more":
			for dot in 3: draw_circle(center + Vector2((dot-1)*r*.62,0),r*.17,col)
		"help":
			var font := ThemeDB.fallback_font
			var fs := int(r * 1.35)
			var sz := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, center + Vector2(-sz.x * 0.5, sz.y * 0.5), "?",
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		_:
			Icons.check(self, center, r, w, col)


# ============================================================
# D-PAD JOYSTICK — modern frosted glass base with subtle directional glow
# ============================================================
func _draw_dpad(center: Vector2, radius: float, knob_pos: Vector2) -> void:
	var active := _move_id != -1
	var accent := Color(0.56,0.85,0.80,0.85) if active else Color(0.78,0.84,0.80,0.44)
	draw_circle(center+Vector2(0,3),radius+2,Color(0,0,0,0.18))
	draw_circle(center,radius,Color(0.045,0.075,0.075,0.36))
	draw_arc(center,radius,0,TAU,64,accent,1.6,true)
	draw_arc(center,radius*0.62,0,TAU,48,Color(0.78,0.86,0.82,0.12),1,true)
	for direction in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
		var at: Vector2 = center+direction*radius*0.82
		var side: Vector2 = Vector2(-direction.y,direction.x)*radius*0.055
		draw_polyline(PackedVector2Array([at-direction*radius*.035+side,at+direction*radius*.025,at-direction*radius*.035-side]),accent,1.6,true)
	if active:draw_line(center,knob_pos,Color(0.55,0.83,0.76,0.24),radius*.22,true)
	var knob_radius := radius*0.32
	draw_circle(knob_pos+Vector2(0,2),knob_radius+1,Color(0,0,0,0.24))
	draw_circle(knob_pos,knob_radius,Color(0.19,0.27,0.25,0.88))
	draw_arc(knob_pos,knob_radius,0,TAU,48,accent,2,true)
	draw_arc(knob_pos,knob_radius*.78,PI,TAU,24,Color(0.92,0.96,0.90,0.18),1,true)


func _draw_inward_arrow(center: Vector2, dir: Vector2, radius: float, col: Color = Color(1, 1, 1, 0.34)) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var tip := center + dir * radius * 0.30
	var back := center + dir * radius * 0.82
	var half_w := radius * 0.16
	var pts := PackedVector2Array([
		tip,
		back + perp * half_w,
		back - perp * half_w,
	])
	draw_colored_polygon(pts, col)


func _get_player() -> Node:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	return _player


# Exposed for tests: where the resting joystick dock sits.
func _dock_center() -> Vector2:
	return _dock


# ============================================================
# HELP PANEL — the "?" button opens an in-game controls guide
# ============================================================
const GUIDE := preload("res://scripts/survival_guide.gd")
const HELP_CONTENT := "[center][b]GAME CONTROLS[/b][/center]\n\n" \
	+ "[b]BIRD HUNTING[/b]\nCraft a Bow and Arrows in BAG → CRAFT. Move the Bow to a hotbar slot and select it; Arrows can stay in the bag. Tap AIM to zoom, drag the view to line up a bird, then hold SHOOT to draw and release to fire. Lead moving birds and aim slightly above distant ones. Tap UN-AIM to return to normal view. Collect the bird where it lands and cook Raw Bird on a bonfire.\n\n" \
	+ "[b]MOVE[/b]\nJoystick (bottom-left) = walk. Action buttons are on the right. Big button = jump / swim up. Push the stick far forward, or tap RUN once, to keep running; let go to stop; in water it becomes FAST SWIM (3.5 m/s). Release to swim normally. Fast swimming uses stamina.\n\n" \
	+ "[b]DIVING[/b]\nCraft the Handmade Air Tank on the first CRAFT page, select it and tap EQUIP. It supplies 3 minutes of underwater air. Look up/down while moving forward to swim; hold DIVE to descend and JUMP to rise. Surface before breath runs out. With empty hands on dry ground or your raft, tap REFILL AIR and stay still for 6 seconds. Aim a spear at fish, crabs, turtles or rays and tap HUNT; the hit happens during the thrust. Aim at the seabed to collect sand, or use a shovel. Diving sites appear on MAP, where your cyan arrow shows your location and facing direction. Sharks sometimes circle swimmers before attacking. Return to your raft or use a spear to repel them.\n\n" \
	+ "[b]USE / HAND[/b] (tap or hold)\nCollect debris and open doors. Farming: hold a potato, tomato, carrot, coconut or banana; aim at a suitable empty pot or dry island soil and tap PLANT. Aim away and tap EAT to eat it. Tap a ripe fruit to pick it. Banana bunches can be picked green for cooking or yellow for eating; aim at a banana leaf to CUT LEAF. Hold on a potato to dig it, hold on a tree trunk to chop it, hold on a stump to remove it.\n\n" \
	+ "[b]BUILD[/b]\nHammer button (left) = enter/exit build mode. NEXT = choose piece (Wall, Roof, ... PlanterPot, PlanterBox, TreePot). Big PLACE button = put the green piece down. ROT = turn it.\n\n" \
	+ "[b]EDIT / REPAIR[/b]\nWhile aiming at your own piece, tap the pencil to lift it, then PLACE to set it down or the trash button to remove it (materials refunded).\n\n" \
	+ "[b]FARMING QUICK START[/b]\n1) BAG → CRAFT → select Plant Pot, Plant Bed or Tree Pot. Review HAVE / NEED, choose a spot, then PLACE. Gather Soil on higher island land if needed. 2) Exit build mode. Tap a crop in the bag, then HOLD TO PLANT, or select it in the hotbar. 3) Aim at the empty pot or dry island sand/soil and tap PLANT. Coconut and banana need a Tree Pot on the raft. 4) Water soil and wait for maturity. 5) Hold HARVEST on root crops; tap ripe tree fruit to pick it. Banana bunches can be picked at any visible stage: green must be cooked, yellow can be eaten. Cut leaves for plates; cut the soft stem for cookable cores. At a fire, SERVE ON BANANA LEAF puts a cooked solid meal on a leaf. The harvested produce can be eaten with USE / EAT or planted again.\n\n" \
	+ "[b]ROPE GUN[/b]\nStand on your raft and select the gun in the first quick slot. It cannot fire from islands, boats or the ocean. Hold CAST to charge and release to launch. RETURN appears while the hook is out and brings back its catch. Empty casts also return automatically. Selecting another quick slot hides CAST. Your gun cannot be dropped, spent or lost; Rope stacks in the bag are crafting materials.\n\n" \
	+ "[b]GUNS AND EXO SUIT[/b]\nSelect a gun: USE becomes FIRE. Hold it to keep shooting and drag it to aim. RELOAD appears when the magazine is not full. With the Exo Suit on, hold JUMP in the air to fly and tap BLAST. Next to a stunned machine USE becomes FINISH.\n\n" \
	+ "[b]BAG[/b]\nTap the BAG button to open your 30-slot inventory; drag items to move/swap/merge them. Tap a hotbar slot to select that item.\n\n" \
	+ "[b]KEYBOARD (PC)[/b]\nWASD move · Space jump · Ctrl dive · E use · C craft · M map · B build · Tab next piece · P place · R/Y rotate · Delete remove · Q rope · Left mouse or E fire · R reload · G blast · F3 build overlay · F5 quick-save"


func _toggle_help() -> void:
	_set_help(not _help_open)


func _set_help(open: bool) -> void:
	if open == _help_open:
		return
	_help_open = open
	if open:
		_layout_help()
		GameSettings.release_gameplay_input()
	get_tree().paused = open
	if _help_ui != null:
		_help_ui.visible = open


func _build_help_panel() -> void:
	if _help_ui != null:
		return
	_help_ui = Control.new()
	_help_ui.name = "HelpPanel"
	_help_ui.process_mode = Node.PROCESS_MODE_ALWAYS
	_help_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help_ui.visible = false
	# Sibling of this overlay on the same CanvasLayer, added LAST so the panel
	# draws above the survival HUD (clock/pills/bag).
	var canvas := get_parent()
	if canvas != null:
		canvas.add_child(_help_ui)

	_help_dim = Button.new()
	_help_dim.text = ""
	_help_dim.focus_mode = Control.FOCUS_NONE
	_help_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		_help_dim.add_theme_stylebox_override(state, empty)
	_help_dim.pressed.connect(_set_help.bind(false))
	_help_ui.add_child(_help_dim)

	_help_panel = ColorRect.new()
	_help_panel.color = Color(0.09, 0.11, 0.15, 0.97)
	_help_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_ui.add_child(_help_panel)

	_help_close = Button.new()
	_help_close.text = "✕"
	_help_close.focus_mode = Control.FOCUS_NONE
	_help_close.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_close.pressed.connect(_set_help.bind(false))
	_help_ui.add_child(_help_close)

	_help_text = RichTextLabel.new()
	_help_text.bbcode_enabled = true
	_help_text.text = GUIDE.page(GUIDE.PAGES[0],HELP_CONTENT)
	_help_text.scroll_active = true
	_help_text.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_ui.add_child(_help_text)
	for title in GUIDE.PAGES:
		var tab := Button.new()
		tab.text = title
		tab.toggle_mode = true
		tab.button_pressed = title==GUIDE.PAGES[0]
		tab.focus_mode = Control.FOCUS_NONE
		tab.pressed.connect(_show_help_page.bind(str(title)))
		_help_ui.add_child(tab)
		_help_tabs.append(tab)
	_help_ui.theme = UI_SURFACE.theme()

func _show_help_page(title: String) -> void:
	for tab in _help_tabs: tab.set_pressed_no_signal(tab.text==title)
	_help_text.text = GUIDE.page(title,HELP_CONTENT)
	_help_text.scroll_to_line(0)


func _layout_help() -> void:
	if _help_ui == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	_help_ui.position = Vector2.ZERO
	_help_ui.size = vp
	_help_dim.position = Vector2.ZERO
	_help_dim.size = vp
	var panel_w := minf(vp.x * 0.9, 720.0)
	var panel_h := minf(vp.y * 0.86, 780.0)
	_help_panel.position = Vector2((vp.x - panel_w) * 0.5, (vp.y - panel_h) * 0.5)
	_help_panel.size = Vector2(panel_w, panel_h)
	var pad_x := panel_w * 0.045
	var pad_y := panel_h * 0.028
	var fs := clampi(int(panel_h * 0.024), 14, 20)
	_help_text.add_theme_font_size_override("normal_font_size", fs)
	var close_s := fs * 2.6
	var tab_gap := 6.0
	var tab_w := (panel_w - pad_x * 2.0 - close_s - 10.0 - tab_gap * (_help_tabs.size()-1)) / maxi(1,_help_tabs.size())
	for index in _help_tabs.size():
		_help_tabs[index].add_theme_font_size_override("font_size", clampi(int(tab_w*.135),11,16))
		_help_tabs[index].position = _help_panel.position + Vector2(pad_x + index*(tab_w+tab_gap), pad_y)
		_help_tabs[index].size = Vector2(tab_w, maxf(close_s,40.0))
	var top_off := pad_y + close_s * 1.4
	_help_text.position = _help_panel.position + Vector2(pad_x, top_off)
	_help_text.size = Vector2(panel_w - pad_x * 2.0, panel_h - top_off - pad_y)
	_help_close.position = _help_panel.position + Vector2(panel_w - pad_x - close_s, pad_y)
	_help_close.size = Vector2(close_s, close_s)
	_help_close.add_theme_font_size_override("font_size", int(fs * 1.3))
