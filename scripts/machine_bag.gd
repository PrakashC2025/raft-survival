extends Node
## What a machine he flies can pick up, and the bag it keeps it in. Aim at a
## hunted bird, wood or anything loose and COLLECT: it is pulled in on a thin
## line. The machine empties its bag into his when it is beside his body.
const FLOATING := preload("res://scripts/floating_things.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const PLACES := {"Sparrow":4,"Kite":6,"Shell":8,"Mender":6,"Ram":12,"Suit":10}
const STACK := 20
const REACH := 18.0                  # metres from the machine
const CLOSE := 3.5                   # as near as this it need not be aimed at
const HOME := 8.0                    # here it hands over
## Finds of the story go straight to him: they are read, not carried.
const SENT := ["drift_cache","message_bottle","data_core","spy_scout"]
var remote: Node
var player: CharacterBody3D
var suit_hold: Array = []            # [{"item","count"}], as in every robot's `hold`
var _seen: Node3D
var _seen_at := -99
var _tick := 0.0
var _told := {}
var _line: MeshInstance3D

## In his own suit, in the air: the same reach, into his own bag.
func own_flight() -> bool:
	var suit := player.get_node("ExoSuit")
	return not remote.on and bool(suit.active()) and bool(suit.flying)
func working() -> bool: return remote._flying<0.0 if remote.on else own_flight()
func hold_of(robot: Node3D) -> Array: return suit_hold if robot==null else robot.hold
func places(robot: Node3D) -> int: return int(PLACES.Suit if robot==null else PLACES.get(robot.kind,6))

## The loose thing nearest to where he looks, or lying right beside the machine.
func target() -> Node3D:
	if not working(): return null
	var now := Engine.get_physics_frames()
	if now-_seen_at<6 and now>=_seen_at: return _seen if is_instance_valid(_seen) and FLOATING.loose(_seen) else null
	_seen_at = now;_seen = null
	var eye: Vector3 = player.camera.global_position;var look: Vector3 = -player.camera.global_basis.z;var from := player.global_position;var least := INF
	var found: Array = []
	for thing in FLOATING.all(get_tree()):
		var at := thing.global_position;var far := from.distance_to(at)
		if far>REACH: continue
		var angle := look.angle_to(at-eye);var wide := .10+.5/maxf(eye.distance_to(at),1.0)
		if angle>wide and far>CLOSE: continue
		found.append([angle+(0.0 if angle<=wide else 1.0+far),thing])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0]<b[0])
	for entry in found.slice(0,4):
		if _clear(from,entry[1]): _seen = entry[1];break
	return _seen
func _clear(from: Vector3, thing: Node3D) -> bool:
	var to := thing.global_position+Vector3.UP*.25
	var ray := PhysicsRayQueryParameters3D.create(from,to,1,[player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider==thing or Vector3(hit.position).distance_to(to)<.6

func caption() -> String:
	var thing := target()
	return "" if thing==null else "COLLECT "+FLOATING.label(thing).to_upper()

## What is inside a thing, as [item, count].
static func inside(thing: Node) -> Array:
	if thing.is_in_group("debris"): return [[str(thing.get("item_name")),maxi(1,int(thing.get("amount")) if "amount" in thing else 1)]]
	if thing.is_in_group("tree_log"): return [["Wood",int(thing.call("firewood"))]]
	var out := []
	if "contents" in thing:
		for entry in thing.contents: if not entry.is_empty(): out.append([str(entry.item),int(entry.count)])
	return out
## How much of it does not fit; `really` puts the rest in.
static func put(hold: Array, room: int, item: String, count: int, really: bool = true) -> int:
	item = Inventory.canonical_item(item)
	for entry in hold:
		if entry.item!=item: continue
		var take := mini(count,STACK-int(entry.count));count -= take
		if really: entry.count += take
	var free := room-hold.size()
	while count>0 and free>0:
		var take := mini(count,STACK);count -= take;free -= 1
		if really: hold.append({"item":item,"count":take})
	return count

func collect() -> bool:
	var thing := target()
	if thing==null: return false
	var own := own_flight();var robot: Node3D = remote.driving
	if not own and not SENT.any(func(group: String) -> bool: return thing.is_in_group(group)):
		var fits := false
		for part in inside(thing): fits = fits or put(hold_of(robot),places(robot),part[0],part[1],false)<int(part[1])
		if not fits: _say("%s BAG IS FULL · FLY IT BACK TO YOUR BODY"%remote.name_of(robot));return false
	_pull(thing,robot,own);return true

## Out of the water and to the machine in a third of a second.
func _pull(thing: Node3D, robot: Node3D, own: bool) -> void:
	
	_seen = null;thing.set_meta("on_rope",true)
	var mode := thing.process_mode;var start := thing.global_position;thing.process_mode = Node.PROCESS_MODE_DISABLED
	player.call("play_world_sfx",CONTACT.pick("rope_bite"),-12.0,start)
	remote.army.effects().surfaces.ring(start,.25,.6)
	var line := _rope();var left := 0.0
	while left<1.0:
		await get_tree().process_frame
		if not is_instance_valid(thing): line.visible = false;return
		left += get_process_delta_time()/.34
		var to := player.global_position+Vector3.DOWN*.15
		if left<1.0 and not own and (not remote.on or remote.driving!=robot): break       # he left it: the thing drops back
		thing.global_position = start.lerp(to,smoothstep(0.0,1.0,minf(left,1.0)))+Vector3.UP*sin(minf(left,1.0)*PI)*.35
		_draw_line(line,to,thing.global_position)
	line.visible = false;
	thing.remove_meta("on_rope");thing.process_mode = mode
	if left<1.0: thing.global_position = start;return
	_receive(thing,robot,own)
	if is_instance_valid(thing) and not thing.is_queued_for_deletion(): thing.global_position = start

func _receive(thing: Node3D, robot: Node3D, own: bool) -> void:
	if own or SENT.any(func(group: String) -> bool: return thing.is_in_group(group)):
		FLOATING.take(player,thing);return
	var hold := hold_of(robot);var got: Array[String] = [];var left := false;
	for part in inside(thing):
		var over := put(hold,places(robot),part[0],part[1]);var count := int(part[1])-over
		if count>0: got.append("%d %s"%[count,Inventory.canonical_item(part[0]).to_upper()])
		if over>0: left = true
		if thing.is_in_group("debris"):
			if over>0:
				if thing.has_method("set_pickup_amount"): thing.call("set_pickup_amount",over)
			else:
				thing.set("collected",true);player.get_node("SurvivalProgression").call("record","collect_debris")
				if thing.has_method("get_pickup_id"): Inventory.mark_island_pickup_collected(str(thing.call("get_pickup_id")))
		elif "contents" in thing:
			var rest := over
			for entry in thing.contents:
				if entry.is_empty() or str(entry.item)!=str(part[0]) or int(entry.count)!=int(part[1]): continue
				if rest>0: entry.count = rest
				else: entry.clear()
				break
	if "contents" in thing: thing.emit_signal("contents_changed")
	# A log is one piece: what does not fit of it is lost as chips, never the log for nothing.
	if not left or thing.is_in_group("tree_log"): thing.queue_free()
	player.call("play_world_sfx",player.PICKUP_SOUND,-9.0)
	if not got.is_empty(): _say("+%s · %s BAG %d/%d"%[", ".join(got),remote.name_of(robot),hold.size(),places(robot)])
	player.call("_queue_save")

# ------------------------------------------------------------------ handing over
func _process(delta: float) -> void:
	_tick += delta
	if _tick<.5 or not remote.army.awake() or Stats.health<=0.0: return
	_tick = 0.0
	var body: Vector3 = remote.home_point()
	for robot in remote.army.robots:
		if not robot.hold.is_empty(): _unload(robot,robot.alive() and robot.global_position.distance_to(body)<HOME)
	if not suit_hold.is_empty():
		var pieces: Node = player.get_node("ExoSuit").pieces;var near: bool
		if remote.on and remote.driving==null: near = player.global_position.distance_to(body)<HOME
		else: near = not pieces.out or pieces.place().origin.distance_to(body)<HOME
		_unload(null,near)
func _unload(robot: Node3D, near: bool) -> void:
	var hold := hold_of(robot);var key := 0 if robot==null else robot.get_instance_id()
	if not near: _told.erase(key);return
	var got: Array[String] = []
	for entry in hold.duplicate():
		if _told.has(key) and not Inventory.try_exchange({},{str(entry.item):1}): continue      # still no room
		var had := 1 if _told.has(key) else 0
		var over := Inventory.add(str(entry.item),int(entry.count)-had) if int(entry.count)>had else 0
		var count := int(entry.count)-over
		if count>0: Inventory.notify_pickup(str(entry.item),count);got.append("%d %s"%[count,str(entry.item).to_upper()])
		if over>0: entry.count = over
		else: hold.erase(entry)
	if not got.is_empty(): _say("%s GIVES YOU "%remote.name_of(robot)+", ".join(got));player.call("_queue_save")
	if hold.is_empty(): _told.erase(key)
	elif not _told.has(key): _told[key] = true;_say("YOUR BAG IS FULL · %s KEEPS THE REST"%remote.name_of(robot))

func _say(text: String) -> void: remote.army.toast(text,2.4)

# --------------------------------------------------------------------- the line
func prepare() -> void: _rope().visible = false
func _rope() -> MeshInstance3D:
	if _line==null:
		_line = MeshInstance3D.new();_line.name = "PullLine";_line.top_level = true;_line.mesh = remote.army.beam_mesh();_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_line.visible = false;add_child(_line)
	return _line
func _draw_line(line: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var way := b-a;line.visible = way.length()>.3
	if not line.visible: return
	line.global_transform = Transform3D(Basis.looking_at(way.normalized(),Vector3.UP if absf(way.normalized().y)<.98 else Vector3.RIGHT)*Basis.from_scale(Vector3(.018,.018,way.length())),(a+b)*.5)

# --------------------------------------------------------------------- the save
static func clean(data: Variant) -> Array:
	var out := []
	if data is Array:
		for entry in data:
			if out.size()>=16 or not entry is Dictionary or not entry.get("item") is String or not (entry.get("count") is float or entry.get("count") is int) or not is_finite(float(entry.count)): continue
			if str(entry.item).is_empty() or int(entry.count)<1: continue
			out.append({"item":Inventory.canonical_item(str(entry.item)),"count":clampi(int(entry.count),1,STACK)})
	return out
