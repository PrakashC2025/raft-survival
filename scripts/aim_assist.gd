extends Node
## Touch aiming that feels sure, as in the well known phone shooters: near an
## enemy the view turns slower, and while firing or looking down the sights it
## leans softly to the chest and stays with a moving target. A thumb that pulls
## away always wins. Never used with a mouse. With "Auto aim" on in the settings
## it locks: while firing the reticle stays on the target it had and follows it;
## up and down stays free over the whole body, and a quick swipe lets go.
const REACH := 90.0
const CONE := .12                  # radians: how far off the reticle may be to be drawn in
const SLOW := .08                  # inside this the view turns slower
var player: CharacterBody3D
var target: Node3D
var off := INF                     # angle between the reticle and the target
var _tick := 0.0
var _drag := 0.0
var locked := false
const LOCK := .22                  # radians, while firing

func _ready() -> void: name = "AimAssist"

func _touch() -> bool: return bool(player.call("_mobile_ui_active"))
func armed() -> bool:
	return not player.get_node("Firearms").gun().is_empty() or player.get_node("ExoSuit").active()
func shooting() -> bool:
	var guns := player.get_node("Firearms");var powers := player.get_node("SuitPowers")
	return guns.trigger or (guns.aiming() and not guns.gun().is_empty()) or powers.trigger or powers.beam_left>0.0

static func middle(node: Node3D) -> Vector3: return node.chest() if node.has_method("chest") else node.global_position+Vector3.UP*.38

## How much of the thumb's movement turns the view.
func pace(moved: float) -> float:
	_drag = minf(1.0,_drag+moved*9.0)
	if not is_instance_valid(target): return 1.0
	if locked: return .55
	if off>SLOW: return 1.0
	return lerpf(.48,1.0,smoothstep(0.0,SLOW,off))

func _sight() -> Array:
	var camera := player.camera as Camera3D
	var screen := camera.get_viewport().get_visible_rect().size*.5
	var reticle := player.get_node_or_null("CanvasLayer/Crosshair")
	if reticle!=null: screen.y += float(reticle.get("aim_vertical_offset"))
	return [camera.project_ray_origin(screen),camera.project_ray_normal(screen)]

func half_height() -> float:
	return .9 if target.has_method("is_titan") else .55 if target.is_in_group("robot") else .12

func _find() -> void:
	var had := target if locked and is_instance_valid(target) else null
	target = null;off = INF
	if not GameSettings.aim_lock or not _touch() or not armed() or player.build_mode or GameSettings.is_open: return
	var sight := _sight();var from: Vector3 = sight[0];var forward: Vector3 = sight[1]
	var cone := LOCK if shooting() else CONE
	var best := cone;var picks: Array = []
	for robot in get_tree().get_nodes_in_group("robot"):
		if not robot.dying: picks.append([robot,1.0])
	# Animals only when the reticle is nearly on them, so nobody hunts by mistake.
	for beast in player.get_node("Firearms").prey():
		if not beast[0].is_in_group("robot"): picks.append([beast[0],.65 if shooting() else .4])
	for pick in picks:
		var to: Vector3 = middle(pick[0])-from
		if to.length()<1.5 or to.length()>REACH: continue
		var angle := forward.angle_to(to)
		if pick[0]==had and angle<LOCK*1.6: angle *= .2      # it keeps the one it has
		if angle<best*float(pick[1]) or (angle<cone*float(pick[1]) and angle<off):
			var ray := PhysicsRayQueryParameters3D.create(player.global_position+Vector3.UP*.6,middle(pick[0]),1,[player.get_rid()])
			var wall := player.get_world_3d().direct_space_state.intersect_ray(ray)
			if not wall.is_empty() and wall.collider!=pick[0] and (wall.position as Vector3).distance_to(middle(pick[0]))>1.6: continue
			target = pick[0];off = angle;best = angle

func _physics_process(delta: float) -> void:
	_drag = maxf(0.0,_drag-delta*4.0)
	_tick -= delta
	if _tick<=0.0: _tick = .1;_find()
	locked = is_instance_valid(target) and shooting() and _drag<.92
	if not is_instance_valid(target) or not shooting(): return
	if target.get("dying")==true: target = null;return
	var sight := _sight();var to: Vector3 = (middle(target)-(sight[0] as Vector3)).normalized();var forward: Vector3 = sight[1]
	off = forward.angle_to(to)
	if off>LOCK*1.6 or not locked: return
	var pull := 1.0-exp(-delta*13.0*(1.0-.80*_drag))
	var tall := atan(half_height()/maxf(1.0,(middle(target)-(sight[0] as Vector3)).length()))
	var climb := asin(clampf(to.y,-1,1))-asin(clampf(forward.y,-1,1));climb = signf(climb)*maxf(0.0,absf(climb)-tall)
	player._look_remaining += Vector2(wrapf(atan2(-to.x,-to.z)-atan2(-forward.x,-forward.z),-PI,PI),climb)*pull
