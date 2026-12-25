extends Control
## The memory chip of a shot down scout. It falls, glows and floats; close to it
## the survivor picks it up and NOVA throws its picture into the air. A tap on
## the picture shows it on the whole screen while the world waits.
const FOUND := "Its memory is still warm. Bring me that little light, and I will show you what it saw."  ## voice: NOVA
const READY := "Got it. Look here. Tap the picture and I will play it for you."                ## voice: NOVA
const NEEDED := [1,3,6,10,14,18]     # scouts shot down until the next chip
const HAND := 2.6
const FADE := 40.0
var player: CharacterBody3D
var downs := 0
var chip: MeshInstance3D
var card := Rect2()
var entry := {}
var _speed := 0.0
var _left := 0.0
var _clock := 0.0
var _picture: Texture2D
var _floor := -INF

func _ready() -> void:
	name = "DataCores";mouse_filter = Control.MOUSE_FILTER_IGNORE;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player = get_parent().get_parent() as CharacterBody3D
func tapes() -> Node: return player.get_node("Recordings")

func scout_down(at: Vector3) -> void:
	downs += 1
	var have: int = tapes().cores
	if have>=NEEDED.size() or is_instance_valid(chip): return
	# After Continue the count starts again; what is still missing keeps coming.
	if downs<(NEEDED[have]-(NEEDED[have-1] if have>0 else 0)): return
	downs = 0
	chip = MeshInstance3D.new();chip.name = "DataCore";chip.add_to_group("data_core")
	var box := BoxMesh.new();box.size = Vector3(.16,.05,.22);chip.mesh = box
	var skin := StandardMaterial3D.new();skin.albedo_color = Color(.10,.13,.15);skin.metallic = .7;skin.roughness = .35;skin.emission_enabled = true;skin.emission = Color(1.0,.72,.22);skin.emission_energy_multiplier = 2.2;chip.material_override = skin
	get_tree().current_scene.add_child(chip);chip.global_position = at;_speed = 1.5;_floor = -INF
	var ray := PhysicsRayQueryParameters3D.create(at,at+Vector3.DOWN*80.0,1,[player.get_rid()]);var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty(): _floor = hit.position.y
	player.get_node("CanvasLayer/CombatHUD").say("NOVA",FOUND)

func _process(delta: float) -> void:
	_clock += delta
	if is_instance_valid(chip): _fall(delta)
	var shown := _left>0.0
	if shown:
		_left -= delta;_place();queue_redraw()
		if _left<=0.0: card = Rect2();queue_redraw()

func _fall(delta: float) -> void:
	var at := chip.global_position;var sea := get_tree().get_first_node_in_group("ocean")
	var rest := maxf(_floor+.12,float(sea.call("get_height",at))+.03 if sea!=null else 0.0)
	if at.y>rest+.02: _speed -= 9.8*delta;at.y = maxf(rest,at.y+_speed*delta)
	else: at.y = lerpf(at.y,rest,minf(1.0,delta*6.0));_speed = 0.0
	chip.rotate_y(delta*1.4)
	var away := player.global_position+Vector3.UP*.2-at
	# It comes to the hand by itself, also from the water beside the raft.
	if away.length()<HAND*2.2 and _speed==0.0: at += away.normalized()*delta*3.5
	chip.global_position = at
	if away.length()<HAND*.5: take()

func take() -> void:
	if is_instance_valid(chip): chip.queue_free()
	chip = null
	var log_: Node = tapes()
	if log_.cores>=log_.CORES.size(): return
	entry = log_.core(log_.cores);log_.cores += 1;player.call("_queue_save")
	_picture = load(log_.FALLBACK);_left = FADE
	player.get_node("CanvasLayer/CombatHUD").say("NOVA",READY)

func _place() -> void:
	var unit := clampf(size.y/720.0,.8,1.35);var wide := Vector2(300,169)*unit
	card = Rect2(Vector2(size.x*.5-wide.x*.5,size.y*.27),wide)
	if tapes().playing() or Stats.health<=0.0: card = Rect2()

func open() -> void:
	_left = 0.0;card = Rect2();queue_redraw();player.get_node("CanvasLayer/CombatHUD").voices.stop();tapes().play(entry,true)

func _input(event: InputEvent) -> void:
	if not card.has_area(): return
	var at := Vector2.INF
	if event is InputEventScreenTouch and event.pressed: at = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE: at = event.position
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ENTER: at = card.get_center()
	if at==Vector2.INF or not card.has_point(at): return
	get_viewport().set_input_as_handled();open()

func _draw() -> void:
	if not card.has_area(): return
	var on := clampf(minf((FADE-_left)*2.5,_left),0.0,1.0)*(.90+.10*sin(_clock*31.0)*sin(_clock*7.0))
	var tint := Color(.45,.85,1.0)
	var nova: Node3D = player.get_node("RobotDirector").nova();var camera := player.camera as Camera3D
	if is_instance_valid(nova) and not camera.is_position_behind(nova.global_position):
		var eye := camera.unproject_position(nova.global_position)/get_viewport_rect().size*size
		var near_: Vector2 = card.position if absf(eye.x-card.position.x)<absf(eye.x-card.end.x) else Vector2(card.end.x,card.position.y)
		if not card.has_point(eye): draw_colored_polygon(PackedVector2Array([eye,near_,near_+Vector2(0,card.size.y)]),Color(tint,.13*on))
	draw_texture_rect(_picture,card,false,Color(.50,.88,1.0,.80*on))
	for row in 22: draw_rect(Rect2(card.position+Vector2(0,card.size.y*fposmod(row/22.0+_clock*.05,1.0)),Vector2(card.size.x,1)),Color(tint,.16*on))
	draw_rect(card,Color(tint,.85*on),false,1.6)
	var middle := card.get_center();var r := card.size.y*.17
	draw_circle(middle,r,Color(.02,.07,.10,.7*on));draw_colored_polygon(PackedVector2Array([middle+Vector2(-r*.35,-r*.5),middle+Vector2(r*.6,0),middle+Vector2(-r*.35,r*.5)]),Color(tint,on))
	var font := ThemeDB.fallback_font;var px := int(card.size.y*.095)
	for part in [[str(entry.title),card.position.y+px*1.3],["TAP TO WATCH",card.end.y-9]]:
		draw_string_outline(font,Vector2(card.position.x+8,part[1]),part[0],HORIZONTAL_ALIGNMENT_CENTER,card.size.x-16,px,5,Color(0,.04,.07,.85*on))
		draw_string(font,Vector2(card.position.x+8,part[1]),part[0],HORIZONTAL_ALIGNMENT_CENTER,card.size.x-16,px,Color(.85,.97,1.0,on))
