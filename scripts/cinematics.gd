extends Node
## The fight camera and the story shots.
##  - Story scenes: short in-engine shots with black bars and subtitles, played
##    when a chapter opens. Any tap skips them; nothing can hurt the survivor.
##  - Boss framing: near a walker the third-person camera pulls back to fit all
##    of it and eases round to it, but only while the player is not looking
##    around by hand. Settings > Controls > Fight camera turns this off.
##  - Slow motion: core breaks, finishers and boss deaths, in real seconds.
signal finished(scene: String)
const SCENES := {
	"MAKE CAMP":[{"on":"raft","from":Vector3(34,19,38),"to":Vector3(9,3.4,10),"look":.8,"time":6.5}],
	"THE DROWNED ISLANDS":[{"on":"nova","from":Vector3(.9,.10,-.9),"to":Vector3(.55,.18,-1.2),"look":0.0,"time":4.2},{"on":"player","from":Vector3(2.6,1.0,-3.2),"to":Vector3(3.6,1.5,-3.8),"look":.5,"time":4.0}],
	"HOLD THE LINE":[{"on":"prop","from":Vector3(3.4,1.2,3.8),"to":Vector3(13,9,16),"look":1.4,"time":5.5}],
	"IRON AND SALT":[{"on":"player","from":Vector3(-1.1,.75,-2.0),"to":Vector3(-.7,.80,-1.35),"look":.62,"time":6.0}],
	"THE BURIED TEMPLE":[{"on":"temple","from":Vector3(-46,30,74),"to":Vector3(-16,13,38),"look":10.0,"time":8.0}],
	"TWO MINDS":[{"on":"nova","from":Vector3(.8,.12,-1.0),"to":Vector3(.45,.10,-.9),"look":0.0,"time":7.0}],
	"THE LAST TIDE":[{"on":"prop","from":Vector3(2.2,.8,3.0),"to":Vector3(7,5,9),"look":1.0,"time":5.0}],
	"LEGEND OF THE DROWNED SEA":[{"on":"player","from":Vector3(-1.4,.7,-2.2),"to":Vector3(-3.4,1.9,-4.6),"look":.5,"time":5.5},{"on":"player","from":Vector3(5,3,8),"to":Vector3(30,24,44),"look":.5,"time":8.0}],
}
const BOSS_SHOTS := [
	{"on":"robot","from":Vector3(1.9,.45,-4.0),"to":Vector3(1.1,.75,-3.4),"look":1.0,"time":2.0},
	{"on":"robot","from":Vector3(-3.4,3.2,-5.2),"to":Vector3(-1.2,2.6,-3.6),"look":2.65,"time":2.6}]
const TITAN_SHOTS := [
	{"on":"robot","from":Vector3(6.5,1.2,-19.0),"to":Vector3(3.4,.9,-14.5),"look":5.2,"time":3.0},
	{"on":"robot","from":Vector3(-6.5,9.5,-9.5),"to":Vector3(-3.0,8.6,-7.0),"look":7.2,"time":2.6}]
const RISEN := {"on":"robot","from":Vector3(5.0,1.0,-17.0),"to":Vector3(-3.0,1.4,-13.5),"look":5.0,"time":2.6}
## "home" is the spot it arrives at; "track" keeps the arriving thing in view.
const ARRIVAL_SHOTS := {
	"crate":[{"on":"arrival","from":Vector3(-34,-9,-40),"to":Vector3(-24,-11,-34),"look":0.0,"time":1.7},{"on":"home","from":Vector3(8,1.5,-19),"to":Vector3(5,1.5,-17),"look":1.5,"track":true,"time":3.4},RISEN],
	"sky":[{"on":"home","from":Vector3(-7,1.4,-19),"to":Vector3(-6,1.4,-18),"look":1.5,"track":true,"time":2.5},RISEN],
	"ground":[{"on":"home","from":Vector3(5,1.3,-16),"to":Vector3(3,2.2,-15),"look":2.8,"time":4.2},RISEN],
	"sea":[{"on":"home","from":Vector3(4,2.6,-9),"to":Vector3(6,2.2,-12),"look":2.5,"track":true,"time":4.6},RISEN]}
const SCOUT_SHOT := [{"on":"robot","from":Vector3(1.6,-.5,-3.2),"to":Vector3(.8,-.2,-2.2),"look":0.0,"time":2.2}]
var player: CharacterBody3D
var allow := true            # turned off for headless tests unless they ask
var playing := ""
var _queue: Array[Dictionary] = []
var _shots: Array = []
var _shot := 0
var _t := 0.0
var _subject: Node3D
var _camera: Camera3D
var _angle := Vector2(1,0)
var _angle_for := -1
var _screen: Control
var _bars := 0.0
var _slow_left := 0.0
var _slow := 1.0
var _last_us := 0
var _hands_off := 0.0
var _last_yaw := 0.0
var _last_pitch := 0.0
var _pull := 0.0
var _lift := 0.0             # extra tilt of the lens, looking up at a boss
var _wide := 0.0

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	allow = DisplayServer.get_name()!="headless"
	process_priority = 20;process_physics_priority = 20
	_camera = Camera3D.new()
	_camera.top_level = true
	_camera.fov = 52.0
	_camera.near = .06
	add_child(_camera)
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_screen = Control.new()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.draw.connect(_draw_screen)
	_screen.visible = false
	layer.add_child(_screen)
	_last_us = Time.get_ticks_usec()

func _exit_tree() -> void: Engine.time_scale = 1.0
func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]: _end_slow()

func busy() -> bool: return not playing.is_empty()

# ------------------------------------------------------------ story choice
var _panel: Control
func choosing() -> bool: return is_instance_valid(_panel) and not _panel.is_queued_for_deletion()

## Two big buttons; the game waits for an answer. `chosen` gets 0 or 1.
func ask(title: String, options: Array, chosen: Callable) -> void:
	if choosing(): return
	GameSettings.release_gameplay_input()
	var layer := CanvasLayer.new()
	layer.layer = 61
	add_child(layer)
	_panel = ColorRect.new()
	(_panel as ColorRect).color = Color(0,.02,.03,.72)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_panel)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(middle)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",18)
	middle.add_child(column)
	var head := Label.new()
	head.text = title;head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size",28)
	column.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",20)
	column.add_child(row)
	var mouse := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for index in options.size():
		var button := Button.new()
		button.name = "Choice%d"%index
		button.text = "%s\n\n%s"%options[index]
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size = Vector2(300,190)
		button.add_theme_font_size_override("font_size",18)
		var tint := Color(.08,.32,.40,.96) if index==0 else Color(.36,.10,.07,.96)
		for state in ["normal","hover","pressed","focus"]:
			button.add_theme_stylebox_override(state,preload("res://scripts/ocean_ui.gd").box(tint.lightened(.12 if state in ["hover","focus"] else 0.0),tint.lightened(.4),16))
		button.pressed.connect(func():
			layer.queue_free();_panel = null
			Input.mouse_mode = mouse
			chosen.call(index))
		row.add_child(button)

# ------------------------------------------------------------- slow motion
func slow_motion(scale: float, seconds: float) -> void:
	if not GameSettings.fight_camera or not allow: return
	_slow = clampf(scale,.1,1.0)
	_slow_left = maxf(_slow_left,clampf(seconds,0.0,2.5))
	Engine.time_scale = _slow

## The short stop of a heavy hit. Slow motion that already runs keeps its pace,
## and stops cannot be chained into a stutter.
var _hold_left := 0.0
var _hold_rest := 0.0
func hold(seconds: float) -> void:
	if not GameSettings.fight_camera or not allow or busy() or _slow_left>0.0 or _hold_rest>0.0 or not is_equal_approx(Engine.time_scale,1.0): return
	_hold_left = clampf(seconds,0.0,.10);_hold_rest = _hold_left+.16
	Engine.time_scale = .06

func _end_slow() -> void:
	_slow_left = 0.0
	Engine.time_scale = 1.0

# ------------------------------------------------------------------ scenes
func chapter(label: String) -> void:
	if SCENES.has(label): play(label,SCENES[label])

func play(label: String, shots: Array, subject: Node3D = null) -> void:
	if not allow: return
	_queue.append({"label":label,"shots":shots,"subject":subject})

func _begin() -> void:
	var next: Dictionary = _queue.pop_front()
	_shots = next.shots.filter(func(shot: Dictionary) -> bool: return _find(shot.on,next.subject)!=null)
	if _shots.is_empty(): return
	playing = next.label
	_subject = next.subject if is_instance_valid(next.subject) else null
	_shot = 0;_t = 0.0
	GameSettings.release_gameplay_input()
	_show_player(true)
	_camera.global_transform = player.camera.global_transform
	_camera.current = true;_angle_for = -1
	_screen.visible = true
	player.get_node("CanvasLayer").visible = false
	for controls in get_tree().get_nodes_in_group("mobile_controls"):
		if controls is CanvasLayer or controls is CanvasItem: controls.visible = false
	_place(0.0)

func skip() -> void:
	if busy(): _finish()

func _finish() -> void:
	var done := playing
	playing = ""
	_subject = null
	player.camera.current = true
	_show_player(false)
	player.get_node("CanvasLayer").visible = true
	for controls in get_tree().get_nodes_in_group("mobile_controls"):
		if controls is CanvasLayer or controls is CanvasItem: controls.visible = true
	GameSettings.release_gameplay_input()
	finished.emit(done)

## First person hides the body; a story shot needs to see it.
func _show_player(on: bool) -> void:
	if on: player.get_node("Body").visible = true;player.call("_set_viewmodel_visible",false)
	else: player.call("_apply_camera_mode")

func _find(kind: String, subject: Node3D) -> Node3D:
	match kind:
		"player": return player
		"raft": return get_tree().get_first_node_in_group("raft") as Node3D
		"nova":
			var nova: Variant = player.get_node("RobotDirector").get("_nova")
			return nova as Node3D if is_instance_valid(nova) else player
		"prop":
			var prop: Variant = player.get_node("StoryMissions").get("prop")
			return prop as Node3D if is_instance_valid(prop) else player
	if kind in ["arrival","home"]:
		var way: Variant = subject.get("arrival") if is_instance_valid(subject) else null
		if not is_instance_valid(way): return subject if is_instance_valid(subject) else null
		var seen: Node3D = way.focus if kind=="arrival" else way.home
		return seen if is_instance_valid(seen) else subject
	if kind=="temple": return get_tree().get_first_node_in_group("buried_temple") as Node3D
	return subject if is_instance_valid(subject) else null

## A titan's islands have hills and trees: each shot is taken from the side, or
## the height, that shows it. x mirrors the shot, y lifts it.
func _clear_angle(shot: Dictionary, target: Node3D, turn: Basis) -> Vector2:
	var look := target.global_position+Vector3.UP*maxf(3.0,float(shot.look))
	var skip: Array[RID] = [player.get_rid()];skip.append_array(_subject.stone_bodies())
	var best := Vector2(1,0);var least := INF
	for lift in [0.0,3.0,6.0]:
		for side in [1.0,-1.0]:
			var cost: float = lift*.25+(.1 if side<0.0 else 0.0)
			for from: Vector3 in [shot.from,shot.to]:
				var at: Vector3 = target.global_position+turn*Vector3(from.x*side,from.y+lift,from.z)
				if not player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(look,at,1,skip)).is_empty(): cost += 4.0
				for tree in get_tree().get_nodes_in_group("biome_resource"):
					if not tree is Node3D or not tree.visible: continue
					var crown: Vector3 = (tree as Node3D).global_position+Vector3.UP*2.5
					if crown.distance_to(Geometry3D.get_closest_point_to_segment(crown,look,at))<2.4: cost += 1.0
			if cost<least: least = cost;best = Vector2(side,lift)
	return best

func _place(t: float) -> void:
	var shot: Dictionary = _shots[_shot]
	var target := _find(shot.on,_subject)
	if target==null: _finish();return
	var turn := Basis(Vector3.UP,target.global_rotation.y)
	# Shots of a boss are written for one seven metres tall.
	var grow: float = clampf(target.visual.tall*target.size/6.9,.70,1.7) if target.has_method("is_titan") else 1.0
	var look := target.global_position+Vector3.UP*float(shot.look)*grow
	if shot.has("track"):
		var moving := _find("arrival",_subject)
		if moving!=null: look = moving.global_position+Vector3.UP*float(shot.look)
	var spot := (shot.from as Vector3).lerp(shot.to,smoothstep(0,1,t))
	if is_instance_valid(_subject) and _subject.has_method("is_titan") and shot.on!="arrival":
		if _angle_for!=_shot: _angle_for = _shot;_angle = _clear_angle(shot,target,turn)
		spot = Vector3(spot.x*_angle.x,spot.y+_angle.y,spot.z)
	var at := target.global_position+turn*(spot*Vector3(grow,1.0 if spot.y<2.0 else grow,grow))
	var sea := get_tree().get_first_node_in_group("ocean")
	if sea!=null: at.y = maxf(at.y,float(sea.call("get_height",at))+.45)
	# Never look through a wall, a hill or the deck.
	var skip_bodies: Array[RID] = [player.get_rid()]
	if target is CollisionObject3D: skip_bodies.append((target as CollisionObject3D).get_rid())
	if target.has_method("is_titan"): skip_bodies.append_array(target.stone_bodies())   # its own legs are not a wall
	var ray := PhysicsRayQueryParameters3D.create(look,at,1,skip_bodies)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and look.distance_to(hit.position)>.8: at = Vector3(hit.position).lerp(look,.08)
	if at.distance_to(look)>.05: _camera.global_transform = Transform3D(Basis.looking_at(look-at,Vector3.UP),at)

func _input(event: InputEvent) -> void:
	if not busy(): return
	var press: bool = (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed()
	if press and (_t>.7 or _shot>0): _finish()
	if not event is InputEventMouseMotion or press: get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ update
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real := clampf((now-_last_us)*.000001,0.0,.1)
	_last_us = now
	if not is_instance_valid(player): return
	_hold_rest = maxf(0.0,_hold_rest-real)
	if _hold_left>0.0:
		_hold_left -= real
		if _hold_left<=0.0 and _slow_left<=0.0 and Engine.time_scale<.07: Engine.time_scale = 1.0
	if _slow_left>0.0:
		_slow_left -= real
		if _slow_left<=0.0: _end_slow()
		# Ease back to full speed instead of snapping.
		else: Engine.time_scale = lerpf(1.0,_slow,clampf(_slow_left/.25,0,1))
	_bars = move_toward(_bars,1.0 if busy() else 0.0,real*3.0)
	if _bars<=0.0: _screen.visible = false
	else: _screen.queue_redraw()
	if busy():
		_t += real
		if Stats.health<=0.0: _finish();return
		if _t>=float(_shots[_shot].time):
			_shot += 1;_t = 0.0
			if _shot>=_shots.size(): _finish();return
		_place(_t/float(_shots[_shot].time))
	elif not _queue.is_empty() and _free_to_start(): _begin()
	else: _frame_fight(real)

func _free_to_start() -> bool:
	if not bool(player.restoration_complete) or get_tree().paused or Stats.health<=0.0 or player.is_swimming: return false
	if not player.camera.current or is_instance_valid(player.boat_vehicle) or player.build_mode: return false
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return hud==null or not bool(hud.call("gameplay_input_blocked"))

# ------------------------------------------------------------ boss framing
## The walker being fought, if it is close enough to matter.
func foe() -> Node3D:
	var best: Node3D = null
	var reach := 44.0
	for robot in player.get_node("RobotDirector").robots():
		if robot.species=="Skimmer": continue
		var far: float = robot.global_position.distance_to(player.global_position)
		if far<reach and (far<26.0 or robot.has_method("is_titan")): reach = far;best = robot
	return best

func _frame_fight(delta: float) -> void:
	var yaw := player.rotation.y
	var pitch: float = player.cam_pivot.rotation.x
	# Any turn this node did not make itself is the player looking around.
	if absf(angle_difference(_last_yaw,yaw))>.0006 or absf(pitch-_last_pitch)>.0006: _hands_off = 0.0
	else: _hands_off += delta
	var riding: bool = player.get_node("TitanRider").active
	if riding and GameSettings.fight_camera and not player.get_node("TitanRider").held: _lens(delta,0.0,0.0);_frame_ride(delta);return
	var enemy := foe() if GameSettings.fight_camera and _free_to_start() else null
	var third: bool = int(player.cam_mode)!=0
	var goal := 0.0;var wide := 0.0;var lift := 0.0 if _hands_off>.9 or enemy==null or not third else _lift
	if enemy!=null:
		var far := enemy.global_position.distance_to(player.global_position)
		var giant: bool = enemy.has_method("is_titan")
		if giant: goal = clampf((26.0-far)*.20,0.0,2.6) if third else 0.0;wide = 1.0
		elif third: goal = clampf((14.0-far)*.22,0.0,2.2) if enemy.species=="Warden" else clampf((9.0-far)*.16,0.0,1.1)
		if _hands_off>.9 and not player.get_node("SurvivalEquipment").aiming:
			var to: Vector3 = (enemy.core_point() if enemy.species=="Warden" else enemy.chest())-player.cam_pivot.global_position
			var rate := 1.0-exp(-1.9*smoothstep(.9,1.6,_hands_off)*delta)
			player.rotation.y = lerp_angle(yaw,atan2(-to.x,-to.z),rate)
			var tilt := atan2(to.y,Vector2(to.x,to.z).length())*(.55 if third else .9)-(.08 if third else 0.0)
			# Low behind him and looking up: the arm lies nearly level at hip height
			# and the lens itself is tipped until the giant's crown is in the picture.
			if giant and third:
				var eye: Vector3 = player.camera.global_position
				var top: Vector3 = enemy.head_at()+Vector3.UP*1.3*enemy.size
				var rise := atan2(top.y-eye.y,maxf(2.0,Vector2(top.x-eye.x,top.z-eye.z).length()))
				tilt = .035;lift = clampf(maxf(rise*.32,rise-deg_to_rad(player.camera.fov*.5-9.0)-tilt),0.0,.55)
			player.cam_pivot.rotation.x = lerpf(pitch,clampf(tilt,-.40,.75),rate)
	# Flying: farther back, so the boots and their flames are in the picture.
	var suit := player.get_node_or_null("ExoSuit")
	if third and suit!=null and suit.lift>0.0: goal = maxf(goal,suit.lift*(3.4-float(player.call("camera_distance"))*.35+1.1*suit.push))
	if third and suit!=null and suit.lift>0.0 and enemy==null: wide = suit.lift*suit.push*1.35
	_lens(delta,lift,wide)
	_last_yaw = player.rotation.y
	_last_pitch = player.cam_pivot.rotation.x
	var before := _pull
	_pull = lerpf(_pull,goal,1.0-exp(-3.0*delta))
	if _pull<.01 and goal==0.0: _pull = 0.0
	if third and _pull!=before: player.spring_arm.spring_length = float(player.call("camera_distance"))+_pull

## The extra tilt and the wider lens of a boss fight, eased in and out. The tilt
## stays where it is while the player looks around by hand, and first person,
## scopes and binoculars keep their own lens.
func _lens(delta: float, lift: float, wide: float) -> void:
	var camera: Camera3D = player.camera
	if camera==null: return
	if _lift!=lift:
		_lift = lerpf(_lift,lift,1.0-exp(-1.7*delta))
		if absf(_lift-lift)<.0005: _lift = lift
		camera.rotation.x = _lift
	if _wide==0.0 and wide==0.0: return
	_wide = lerpf(_wide,wide,1.0-exp(-1.6*delta))
	if absf(_wide-wide)<.002: _wide = wide
	var lens := lerpf(68.0,76.0,_wide) if int(player.cam_mode)!=0 else 75.0
	if camera.fov>60.0 and camera.fov!=lens: camera.fov = lens

## The spring arm lays its camera flat again on every physics step, so the tilt
## is put back after it: what the survivor aims at stays what the picture shows.
func _physics_process(_delta: float) -> void:
	if _lift!=0.0 and is_instance_valid(player) and player.camera!=null: player.camera.rotation.x = _lift

## On a titan's back: from high above, looking along the spine to the goal.
func _frame_ride(delta: float) -> void:
	var beast: Node3D = player.get_node("TitanRider").titan
	if not is_instance_valid(beast): return
	if _hands_off>.6:
		var rate := 1.0-exp(-2.4*delta)
		var up: Vector3 = beast.visual.torso.global_basis.y
		player.rotation.y = lerp_angle(player.rotation.y,atan2(-up.x,-up.z),rate)
		player.cam_pivot.rotation.x = lerpf(player.cam_pivot.rotation.x,-.80,rate)
	_last_yaw = player.rotation.y;_last_pitch = player.cam_pivot.rotation.x
	_pull = lerpf(_pull,.8,1.0-exp(-3.0*delta))
	player.spring_arm.spring_length = float(player.call("camera_distance"))+_pull

# ---------------------------------------------------------------- subtitles
func _draw_screen() -> void:
	var size := _screen.get_viewport_rect().size
	var tall := size.y*.105*smoothstep(0,1,_bars)
	_screen.draw_rect(Rect2(0,0,size.x,tall),Color.BLACK)
	_screen.draw_rect(Rect2(0,size.y-tall,size.x,tall),Color.BLACK)
	if not busy(): return
	var unit := clampf(size.y/720.0,.8,1.5)
	var font := ThemeDB.fallback_font
	_screen.draw_string(font,Vector2(0,tall*.62),"TAP TO SKIP",HORIZONTAL_ALIGNMENT_RIGHT,size.x-24*unit,int(12*unit),Color(1,1,1,.55))
	var hud := player.get_node("CanvasLayer/CombatHUD")
	if hud._lines.is_empty(): return
	var line: Dictionary = hud._lines[0]
	var px := int(19*unit)
	var wide := size.x*.66
	var high := font.get_multiline_string_size(line.text,HORIZONTAL_ALIGNMENT_CENTER,wide,px).y
	var at := Vector2(size.x*.5-wide*.5,size.y-tall-high-10*unit)
	_screen.draw_string(font,at-Vector2(0,6*unit),line.who,HORIZONTAL_ALIGNMENT_CENTER,wide,int(13*unit),hud.VOICES.get(line.who,Color.WHITE))
	_screen.draw_multiline_string_outline(font,at+Vector2(0,px),line.text,HORIZONTAL_ALIGNMENT_CENTER,wide,px,-1,int(6*unit),Color(0,0,0,.75))
	_screen.draw_multiline_string(font,at+Vector2(0,px),line.text,HORIZONTAL_ALIGNMENT_CENTER,wide,px)
