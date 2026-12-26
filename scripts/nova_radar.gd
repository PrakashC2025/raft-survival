extends Control
## NOVA's radar: a small dial right of her button. Up is where the survivor
## looks. Red: something that attacks. Green: an animal. Yellow: something she
## does not know. Blue: our own robots. It wakes with THE DROWNED ISLANDS.
const REACH := 90.0
const FROM := "THE DROWNED ISLANDS"
const RED := Color(1.0,.34,.26)
const GREEN := Color(.48,.92,.52)
const YELLOW := Color(1.0,.84,.36)
const BLUE := Color(.45,.80,1.0)
const FOUND := [
	"Something is on my radar, and I do not know what it is. Look at the yellow point.",      ## voice: NOVA
	"Oh. A yellow point. Something lies there that nobody has touched since the flood.",      ## voice: NOVA
	"My radar found a thing. It does not move and it does not growl. My favourite kind of thing.", ## voice: NOVA
]
const QUIET := 150.0                 # seconds between two finds she speaks of
var player: CharacterBody3D
var dial := Rect2()
var blips: Array = []                # {at: Vector3, tint, size, still}
var _scan := 0.0
var _sweep := 0.0
var _told := {}
var _wait := 25.0
var _turn := 0

func _ready() -> void:
	name = "NovaRadar";mouse_filter = Control.MOUSE_FILTER_IGNORE;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player = get_parent().get_parent() as CharacterBody3D

## Marks at the left edge step aside for NOVA's button and the radar.
static func clear(owner_: Node, spot: Vector2) -> Vector2:
	var layer := owner_.get_node_or_null("CanvasLayer") if is_instance_valid(owner_) else null
	var panel := layer.get_node_or_null("NovaPanel") if layer!=null else null
	if panel==null or not panel.button.has_area(): return spot
	var taken: Rect2 = panel.button;var radar := layer.get_node_or_null("NovaRadar")
	if radar!=null and radar.dial.has_area(): taken = taken.merge(radar.dial)
	return Vector2(taken.end.x+62.0,spot.y) if taken.grow(38.0).has_point(spot) else spot

func awake() -> bool:
	var panel := player.get_node_or_null("CanvasLayer/NovaPanel");var director := player.get_node_or_null("RobotDirector")
	return panel!=null and director!=null and panel.button.has_area() and director._reached(FROM)

func scan() -> void:
	blips.clear()
	var here := player.global_position;var director := player.get_node("RobotDirector")
	var add := func(node: Node, tint: Color, size_: float, still: bool) -> void:
		if node is Node3D and (node as Node3D).is_visible_in_tree() and here.distance_to((node as Node3D).global_position)<REACH: blips.append({"node":node,"tint":tint,"size":size_,"still":still})
	for robot in director.robots(): add.call(robot,RED,1.0,false)
	for node in get_tree().get_nodes_in_group("titan"): add.call(node,RED,2.0,false)
	for node in get_tree().get_nodes_in_group("shark"): add.call(node,RED,1.0,false)
	for node in get_tree().get_nodes_in_group("huntable_animal"): add.call(node,GREEN,.8,false)
	for node in get_tree().get_nodes_in_group("own_robot"): add.call(node,BLUE,1.0,false)
	for group in ["data_core","story_glint","message_bottle","underwater_loot"]:
		for node in get_tree().get_nodes_in_group(group):
			if absf((node as Node3D).global_position.y-here.y)<14.0 if node is Node3D else false: add.call(node,YELLOW,1.0,true)

func _process(delta: float) -> void:
	var before := dial;dial = Rect2()
	if awake():
		var button: Rect2 = player.get_node("CanvasLayer/NovaPanel").button;var side := button.size.x*1.75
		dial = Rect2(Vector2(button.end.x+button.size.x*.22,button.get_center().y-side*.5),Vector2(side,side))
	if dial.has_area():
		_scan -= delta;_sweep += delta;_wait -= delta
		if _scan<=0.0: _scan = .5;scan();_tell()
		if fmod(_sweep,.066)<delta: queue_redraw()
	elif before.has_area(): queue_redraw()

## She speaks of something unknown that is new, now and then, in a quiet moment.
func _tell() -> void:
	if _wait>0.0 or player.is_swimming: return
	var hud := player.get_node("CanvasLayer/CombatHUD");var mic := player.get_node_or_null("CanvasLayer/NovaMic")
	if hud.talking() or player.get_node("RobotDirector").fighting() or mic!=null and mic.on and (mic.near_talk() or mic.ears.voice): return
	for blip in blips:
		if not blip.still or _told.has(blip.node.get_instance_id()): continue
		_told[blip.node.get_instance_id()] = true;_wait = QUIET
		hud.say("NOVA",FOUND[_turn%FOUND.size()]);_turn += 1;return

func _draw() -> void:
	if not dial.has_area(): return
	var at := dial.get_center();var r := dial.size.x*.5
	draw_circle(at,r,Color(.03,.08,.10,.62))
	draw_arc(at,r*.52,0,TAU,28,Color(.42,.82,1.0,.18),1.0,true);draw_arc(at,r-1,0,TAU,40,Color(.42,.82,1.0,.65),1.6,true)
	var turn := fmod(_sweep*1.5,TAU)
	for step in 5: draw_line(at,at+Vector2.from_angle(turn-step*.09)*(r-3),Color(.42,.88,1.0,.30-.055*step),1.5,true)
	draw_colored_polygon(PackedVector2Array([at+Vector2(0,-5),at+Vector2(4,4),at+Vector2(-4,4)]),Color(.92,.97,1.0,.95))
	var camera := player.get("camera") as Camera3D;var look := -camera.global_basis.z;var heading := atan2(look.x,-look.z)
	for blip in blips:
		if not is_instance_valid(blip.node): continue
		var away: Vector3 = blip.node.global_position-player.global_position
		var spot := Vector2(away.x,away.z).rotated(-heading)/REACH*(r-6)
		if spot.length()>r-6: continue
		# A point flares when the beam passes it and then fades, never fully.
		var lit := .45+.55*exp(-fposmod(turn-spot.angle(),TAU)*.7);var big: float = r*.055*blip.size
		draw_circle(at+spot,big*2.0,Color(blip.tint,.22*lit));draw_circle(at+spot,big,Color(blip.tint,lit))
