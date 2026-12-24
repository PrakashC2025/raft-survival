extends Node
## Harpoon gun and net gun. One shot is out at a time, on a line: the bolt flies,
## sticks and is pulled back with its catch; the net opens in flight, wraps fish
## inside its mouth and is drawn back to the hand, where they go into the bag.
const GEAR := preload("res://scripts/sea_gear.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const FISH := preload("res://scripts/fish_visual.gd")
const KIT := preload("res://scripts/machine_kit.gd")
const GUNS := ["Harpoon Gun","Net Gun"]
const HARPOON_RANGE := 22.0
const HARPOON_SPEED := 30.0
const HARPOON_DAMAGE := 45.0
const HARPOON_REEL := 11.0
const NET_SPEED := 15.0
const NET_RANGE := 10.0
const NET_RANGE_AIR := 14.0
const NET_MOUTH := 1.05
const NET_REEL := 7.0
const NET_LIMIT := 12
const NET_CLOSES := 2.2                # once a fish is in, the closing net gathers its group
const DRAG := {"Harpoon Gun":Vector2(.70,.03),"Net Gun":Vector2(1.1,.12)}     # water, air (1/s)
const PULL := {"Harpoon Gun":Vector2(1.2,9.8),"Net Gun":Vector2(.6,6.0)}      # sinking, falling (m/s2)
var player: CharacterBody3D
## "" while loaded, else the gun whose shot is out, in phase fly, stuck or reel.
var out := ""
var phase := ""
var shot: Node3D
var velocity := Vector3.ZERO
var travelled := 0.0
var catch: Array[Dictionary] = []
var _age := 0.0
var _wait := 0.0
var _stuck_in: Node3D
var _stuck_at := Vector3.ZERO
var _cooldown := 0.0
var _creatures: Array[Node] = []
var _surface: Array[Node] = []
var _schools: Array[Node] = []
var _line: MeshInstance3D
var _line_mesh := ImmediateMesh.new()
var _voice: AudioStreamPlayer3D
var _reel_clock := 0.0
var _holders: Array = [null,null]
var _loads: Array = [null,null]

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	_line = MeshInstance3D.new()
	_line.name = "SeaLine"
	_line.top_level = true
	_line.mesh = _line_mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(.78,.80,.72)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_line.material_override = material
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	_voice = AudioStreamPlayer3D.new()
	_voice.top_level = true
	_voice.unit_size = 5.0
	_voice.max_distance = 30.0
	add_child(_voice)
	# Build the meshes while loading, not at the first shot.
	GEAR.bolt_mesh()
	GEAR.open_net()

func gun() -> String:
	var item := str(player.get("active_item"))
	return item if item in GUNS and Inventory.has(item,1) else ""

func busy() -> bool: return not out.is_empty()

func blocked() -> bool:
	if get_tree().paused or GameSettings.is_open or Stats.health<=0.0: return true
	if player.build_mode or is_instance_valid(player.get("_editing")) or is_instance_valid(player.boat_vehicle): return true
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud!=null and bool(hud.call("gameplay_input_blocked")): return true
	return is_instance_valid(player.get_node("HuntingCargo").held)

func caption() -> String:
	if gun().is_empty(): return ""
	if not out.is_empty(): return "REELING" if phase=="reel" else "PULL"
	if gun()=="Net Gun": return "CAST NET"
	return "SHOOT" if Inventory.has("Harpoon",1) else "NO BOLTS"

## The USE press: fire when loaded, otherwise start pulling the line in.
func trigger() -> void:
	var item := gun()
	if item.is_empty() or blocked(): return
	if not out.is_empty():
		if phase!="reel": _start_reel()
		return
	fire()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT \
			and event.device!=-1 and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and not gun().is_empty(): trigger()

# -------------------------------------------------------------------- aiming
func _ocean_y(at: Vector3) -> float:
	var ocean: Node = player.get("ocean")
	return float(ocean.call("get_height",at)) if ocean!=null else 0.0

func wet(at: Vector3) -> bool: return at.y<_ocean_y(at)

func muzzle_point() -> Vector3:
	var tip: Node3D = player.get_node("Firearms").muzzle()
	if tip!=null and not gun().is_empty(): return tip.global_position
	var camera := player.camera as Camera3D
	if int(player.cam_mode)==0: return camera.to_global(Vector3(.16,-.16,-.6))
	return player.to_global(Vector3(.3,.35,-.6))

## Where the reticle looks, bent a little onto a nearby animal and led.
func _aim_point(start: Vector3, speed: float, reach: float) -> Vector3:
	var camera := player.camera as Camera3D
	var screen := camera.get_viewport().get_visible_rect().size*.5
	var reticle := player.get_node_or_null("CanvasLayer/Crosshair")
	if reticle!=null: screen.y += float(reticle.get("aim_vertical_offset"))
	var from := camera.project_ray_origin(screen)
	var forward := camera.project_ray_normal(screen)
	# Start past the survivor, so nothing between a third person camera and him counts.
	var skip := maxf(0.0,(player.global_position-from).dot(forward))
	var query := PhysicsRayQueryParameters3D.create(from+forward*skip,from+forward*(skip+reach),3,[player.get_rid()])
	query.collide_with_areas = true
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	var point: Vector3 = hit.position if not hit.is_empty() else from+forward*(skip+reach)
	var touch := bool(player.call("_mobile_ui_active"))
	var best := 1.0
	for group in ["huntable_animal","shark"]:
		for node in get_tree().get_nodes_in_group(group):
			var animal := node as Node3D
			if animal==null or not animal.is_visible_in_tree(): continue
			var to := animal.global_position-from
			var distance := to.length()
			if distance<1.0 or start.distance_to(animal.global_position)>reach: continue
			var score := forward.angle_to(to)/(deg_to_rad(5.0 if touch else 3.0)+atan(.3/distance))
			if score>=best: continue
			var clear := PhysicsRayQueryParameters3D.create(from+forward*skip,animal.global_position,1,[player.get_rid()])
			var wall := player.get_world_3d().direct_space_state.intersect_ray(clear)
			if not wall.is_empty() and wall.collider!=animal: continue
			best = score
			point = animal.global_position
			if animal is CharacterBody3D: point += (animal as CharacterBody3D).velocity*(start.distance_to(point)/speed)
	return point

## Launch velocity that drops the shot onto the point despite drag and sinking.
func _launch(item: String, start: Vector3, point: Vector3, speed: float) -> Vector3:
	var medium := 0 if wet(start) else 1
	var drag: float = DRAG[item][medium]
	var distance := start.distance_to(point)
	var seconds := -log(maxf(.15,1.0-drag*distance/speed))/drag
	point.y += .5*float(PULL[item][medium])*seconds*seconds
	return (point-start).normalized()*speed

# -------------------------------------------------------------------- firing
func fire() -> bool:
	var item := gun()
	if item.is_empty() or not out.is_empty() or _cooldown>0.0: return false
	if item=="Harpoon Gun" and not Inventory.has("Harpoon",1):
		_sound(CONTACT.pick("dry"),muzzle_point(),-10.0)
		player.call("_hud_toast","NO BOLTS · CRAFT A HARPOON")
		return false
	var start := muzzle_point()
	var speed := HARPOON_SPEED if item=="Harpoon Gun" else NET_SPEED
	var reach := HARPOON_RANGE if item=="Harpoon Gun" else (NET_RANGE if wet(start) else NET_RANGE_AIR)
	var point := _aim_point(start,speed,reach)
	# The muzzle may poke through a wall the survivor stands against.
	var chest := player.global_position+Vector3.UP*.45
	var path := PhysicsRayQueryParameters3D.create(chest,start,1,[player.get_rid()])
	var wall := player.get_world_3d().direct_space_state.intersect_ray(path)
	if not wall.is_empty(): start = wall.position.move_toward(chest,.1)
	out = item;phase = "fly";travelled = 0.0;_age = 0.0;_stuck_in = null;catch.clear()
	velocity = _launch(item,start,point,speed)
	shot = Node3D.new()
	shot.name = "HarpoonShot" if item=="Harpoon Gun" else "NetShot"
	shot.top_level = true
	add_child(shot)
	if item=="Harpoon Gun":
		KIT.node(shot,GEAR.bolt_mesh(),Vector3.ZERO,"Bolt")
	else:
		var net := KIT.node(shot,GEAR.open_net(),Vector3.ZERO,"Net")
		net.scale = Vector3.ONE*.12
		_creatures = get_tree().get_nodes_in_group("dive_creature")
	_surface = get_tree().get_nodes_in_group("surface_fish_school")
	_schools = _surface + get_tree().get_nodes_in_group("underwater_shoal")
	shot.global_position = start
	_face(velocity)
	_line.visible = true
	_sound(CONTACT.pick("reload_in"),start,-7.0)
	_voice_extra(CONTACT.pick_action("water" if wet(start) else "swing"),start)
	return true

func _face(direction: Vector3) -> void:
	if direction.length_squared()<.0001: return
	var forward := direction.normalized()
	shot.global_basis = Basis.looking_at(forward,Vector3.RIGHT if absf(forward.y)>.99 else Vector3.UP)

func _sound(stream: AudioStream, at: Vector3, level: float) -> void:
	if stream==null: return
	_voice.global_position = at
	_voice.stream = stream
	_voice.volume_db = level
	_voice.pitch_scale = randf_range(.94,1.06)
	_voice.play()

func _voice_extra(stream: AudioStream, at: Vector3) -> void:
	player.call("play_world_sfx",stream,-13.0,at)

# -------------------------------------------------------------------- flight
func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0,_cooldown-delta)
	_show_loads()
	if out.is_empty(): return
	if Stats.health<=0.0 or shot.global_position.distance_to(player.global_position)>45.0:
		lose()
		return
	advance(delta)

## One step of the shot that is out; tests drive it directly.
func advance(delta: float) -> void:
	if out.is_empty(): return
	_age += delta
	match phase:
		"fly": _fly(delta)
		"stuck": _hold(delta)
		"reel": _reel(delta)
	if out.is_empty(): return
	_place_catch()
	_draw_line()

func _fly(delta: float) -> void:
	var from := shot.global_position
	var under := wet(from)
	var medium := 0 if under else 1
	velocity *= exp(-float(DRAG[out][medium])*delta)
	velocity.y -= float(PULL[out][medium])*delta
	var to := from+velocity*delta
	if wet(to)!=under:
		if not under: velocity *= .8
		_voice_extra(CONTACT.pick("bullet_water"),Vector3(to.x,_ocean_y(to),to.z))
	travelled += from.distance_to(to)
	if out=="Harpoon Gun": _fly_bolt(from,to)
	else: _fly_net(from,to)

func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from,to,mask,[player.get_rid()])
	query.collide_with_areas = mask>1
	return player.get_world_3d().direct_space_state.intersect_ray(query)

func _fly_bolt(from: Vector3, to: Vector3) -> void:
	var hit := _ray(from,to,3)
	if not hit.is_empty():
		shot.global_position = hit.position
		_strike(hit.collider as Node,hit.position)
		return
	shot.global_position = to
	_face(velocity)
	# A small fish of a surface school has no body; the barbs take it in passing.
	if catch.is_empty() and _room("Fish",1):
		for school in _surface:
			if school.call("take_nearby",to,.45):
				_add_school_fish();_sound(CONTACT.pick_action("body_impact"),to,-9.0);_start_reel()
				return
	if travelled>=HARPOON_RANGE or velocity.length()<3.0:
		phase = "stuck";_wait = .3

func _strike(target: Node, at: Vector3) -> void:
	phase = "stuck"
	_wait = 5.0
	_sound(CONTACT.pick_action("body_impact"),at,-6.0)
	if target==null: return
	if target.has_method("take_harpoon"):
		var taken: Dictionary = target.call("take_harpoon",HARPOON_DAMAGE,player)
		if not taken.is_empty():
			catch.append(taken)
			_hang(taken)
			_start_reel()
			return
		_stick_to(target as Node3D,at)
		return
	if target.is_in_group("huntable_bird"):
		target.get_meta("flock").call("hit_bird",int(target.get_meta("bird_index")))
		_wait = .3
		return
	var node := target
	while node!=null and not node.has_method("take_projectile_damage") and not node.has_method("take_damage"): node = node.get_parent()
	if node==null:
		_sound(CONTACT.pick("metal"),at,-12.0)
		return
	node.call("take_projectile_damage" if node.has_method("take_projectile_damage") else "take_damage",HARPOON_DAMAGE,player)
	_stick_to(node as Node3D,at)

func _stick_to(target: Node3D, at: Vector3) -> void:
	if target==null: return
	_stuck_in = target
	_stuck_at = target.to_local(at)
	_wait = 1.4

func _hold(delta: float) -> void:
	if is_instance_valid(_stuck_in):
		shot.global_position = _stuck_in.to_global(_stuck_at)
		if not _stuck_in.is_visible_in_tree(): _stuck_in = null
	_wait -= delta
	# The barbs tear out, or the line comes taut as the swimmer moves off.
	if _wait<=0.0 or shot.global_position.distance_to(player.global_position)>HARPOON_RANGE+3.0: _start_reel()

# ---------------------------------------------------------------------- net
func net_radius() -> float: return lerpf(.12,NET_MOUTH,smoothstep(0.0,.3,_age))

func _fly_net(from: Vector3, to: Vector3) -> void:
	var wall := _ray(from,to,1)
	if not wall.is_empty(): to = wall.position
	shot.global_position = to
	_face(velocity)
	var radius := net_radius()
	var net := shot.get_node("Net") as Node3D
	net.scale = Vector3.ONE*radius
	net.rotation.z += .02
	_wrap(from,to,radius)
	if not catch.is_empty(): _wrap(from,to,NET_CLOSES)
	var reach := NET_RANGE if wet(to) else NET_RANGE_AIR
	if not wall.is_empty() or travelled>=reach or velocity.length()<1.5 or catch.size()>=NET_LIMIT:
		_start_reel()

## Everything small inside the mouth as it sweeps from one point to the next.
func _wrap(from: Vector3, to: Vector3, radius: float) -> void:
	for node in _creatures:
		if catch.size()>=NET_LIMIT: return
		if not is_instance_valid(node) or not node.is_visible_in_tree() or str(node.get("species"))=="Turtle": continue
		var at: Vector3 = (node as Node3D).global_position
		if Geometry3D.get_closest_point_to_segment(at,from,to).distance_to(at)>radius+.15: continue
		var loot: Dictionary = node.call("loot")
		if loot.is_empty() or not _room(str(loot.item),int(loot.count)): continue
		var taken: Dictionary = node.call("take_catch")
		if taken.is_empty(): continue
		catch.append(taken)
		_hang(taken)
		_sound(CONTACT.pick_action("fish_splash"),at,-12.0)
	for school in _schools:
		while catch.size()<NET_LIMIT and _room("Fish",1) and school.call("take_nearby",to,radius):
			_add_school_fish()

## True while the bag can take what is already on the line and this as well.
func _room(item: String, count: int) -> bool:
	var rewards := {item:count}
	for taken in catch: rewards[taken.item] = int(rewards.get(taken.item,0))+int(taken.count)
	if Inventory.can_store_rewards(rewards): return true
	player.call("_hud_toast","BAG FULL · THE REST SWIM FREE")
	return false

func _add_school_fish() -> void:
	var model := FISH.create(.445,true)
	model.scale = Vector3.ONE*.8
	var taken := {"item":"Fish","count":1,"species":"Fish","visual":model}
	catch.append(taken)
	_hang(taken)

func _hang(taken: Dictionary) -> void:
	var visual: Node3D = taken.get("visual")
	if visual!=null: shot.add_child(visual)

## The catch hangs behind the bolt, or tumbles inside the closing net.
func _place_catch() -> void:
	for index in catch.size():
		var visual: Node3D = catch[index].get("visual")
		if not is_instance_valid(visual): continue
		var wriggle := sin(_age*13.0+index*2.1)
		if out=="Harpoon Gun":
			visual.position = Vector3(0,0,.12+index*.16)
			visual.rotation = Vector3(0,PI*.5+wriggle*.35,wriggle*.15)
		else:
			var angle := index*2.4
			# Each fish has its own place in the mesh, so the group can be counted.
			var spread := (net_radius()*.62 if phase=="fly" else .27)*sqrt((index+.6)/maxf(catch.size(),1))
			visual.position = Vector3(cos(angle)*spread,sin(angle)*spread*.8,.16+(index%4)*.11)
			visual.rotation = Vector3(wriggle*.2,PI*.5+angle+wriggle*.4,wriggle*.25)

# --------------------------------------------------------------------- reel
func _start_reel() -> void:
	if out.is_empty() or phase=="reel": return
	phase = "reel"
	if out=="Net Gun" and not catch.is_empty(): player.call("_hud_toast","%d IN THE NET"%catch.reduce(func(sum: int, one: Dictionary) -> int: return sum+int(one.count),0))
	_stuck_in = null
	_reel_clock = 0.0

func _reel(delta: float) -> void:
	var home := muzzle_point()
	var from := shot.global_position
	var speed := HARPOON_REEL if out=="Harpoon Gun" else NET_REEL
	var to := from.move_toward(home,speed*delta)
	shot.global_position = to
	if out=="Harpoon Gun": _face(to-home)     # tail first, point trailing
	else:
		_face(to-home)
		var net := shot.get_node("Net") as Node3D
		net.scale = net.scale.lerp(Vector3(.36,.36,.62),1.0-exp(-delta*6.0))
	_reel_clock -= delta
	if _reel_clock<=0.0:
		_reel_clock = .45
		_sound(CONTACT.pick_action("reel_crank"),home,-14.0)
	if to.distance_to(home)<=.55: _land()

## Puts the catch in the bag; anything that no longer fits floats beside us.
func _land() -> void:
	var services := player.get_node("SurvivalServices")
	var progress := get_tree().get_first_node_in_group("survival_progression")
	var count := 0
	for taken in catch:
		if progress!=null: progress.call("record","hunt:"+str(taken.species))
		if Inventory.try_exchange({},{taken.item:int(taken.count)}):
			Inventory.notify_pickup(str(taken.item),int(taken.count))
			count += int(taken.count)
		else:
			services.call("drop_items",[{"item":taken.item,"count":int(taken.count)}],player.global_position,str(taken.species))
	if count>0:
		player.call("_hud_toast","CAUGHT %d · IN YOUR BAG"%count)
		player.call("play_action","grab",.45,muzzle_point(),str(catch[0].item))
	_clear()
	player.call("_queue_save")

## The line parts (death, or dragged far away): the bolt is gone.
func lose() -> void:
	if out=="Harpoon Gun": Inventory.remove("Harpoon",1)
	_clear()

func _clear() -> void:
	if is_instance_valid(shot): shot.queue_free()
	shot = null
	out = "";phase = "";catch.clear();_stuck_in = null
	_cooldown = .5
	_line_mesh.clear_surfaces()
	_line.visible = false

# -------------------------------------------------------------------- visuals
## Hides the bolt or folded net on the held gun while it is out.
func _show_loads() -> void:
	var item := gun()
	if item.is_empty(): return
	var action := player.get_node("SurvivalAction")
	var holders := [player.get("_hand_item"),action.get("_held")]
	for index in 2:
		var holder: Variant = holders[index]
		if not is_instance_valid(holder): continue
		if holder!=_holders[index] or not is_instance_valid(_loads[index]):
			_holders[index] = holder
			var model := (holder as Node).find_child(item.replace(" ","")+"Model",true,false)
			_loads[index] = model.get_node("Load") if model!=null else null
		var part: Variant = _loads[index]
		if is_instance_valid(part):
			(part as Node3D).visible = out!=item and (item!="Harpoon Gun" or Inventory.has("Harpoon",1))

func _draw_line() -> void:
	_line_mesh.clear_surfaces()
	var camera := player.camera as Camera3D
	var from := muzzle_point()
	var to := shot.to_global(Vector3(0,0,.61 if out=="Harpoon Gun" else .80*(shot.get_node("Net") as Node3D).scale.z))
	var length := from.distance_to(to)
	if length<.15: return
	var sag := 0.0 if phase=="reel" else minf(.35,length*(.012 if wet(to) else .03))
	var segments := 10
	_line_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in segments+1:
		var t := float(index)/segments
		var point := from.lerp(to,t)+Vector3.DOWN*sin(t*PI)*sag
		var side := (to-from).cross(camera.global_position-point).normalized()*(.0028 if out=="Harpoon Gun" else .006)
		_line_mesh.surface_add_vertex(point-side)
		_line_mesh.surface_add_vertex(point+side)
	_line_mesh.surface_end()
