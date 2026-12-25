extends Node
## The white trail behind whatever moves through the sea near the camera: raft,
## rowboat, swimmer. Points are dropped along the path and grow old; the ocean
## shader turns them into churned foam, two spreading crests and small ripples
## (main.gdshader, wake_mark). Nothing is drawn on top, so it costs no overdraw.
const POINTS := 14
const LIFE := 9.0
var sea: MeshInstance3D
var _trail: Array[Dictionary] = []     # newest first
var _last := {}
var _who: Node3D
var _sent := 0

func _ready() -> void: name = "SeaWakes"

func _movers() -> Array:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var list := [[get_tree().get_first_node_in_group("player_boat"),.62,1.7],[get_tree().get_first_node_in_group("raft"),float(sea.get("_raft_reach"))*.72,float(sea.get("_raft_reach"))]]
	if player!=null and bool(player.get("is_swimming")): list.append([player,.24,.3])
	return list

func _process(delta: float) -> void:
	var paint: ShaderMaterial = sea.get("_mat")
	var camera := get_viewport().get_camera_3d()
	if paint==null or camera==null or delta<=0.0: return
	for entry in _trail: entry.age += delta
	while not _trail.is_empty() and _trail[-1].age>LIFE: _trail.pop_back()
	var pick: Array = [];var pace := 0.0
	for row in _movers():
		var body := row[0] as Node3D
		if body==null or not body.is_inside_tree(): continue
		var at := Vector2(body.global_position.x,body.global_position.z)
		var before: Array = _last.get(body.get_instance_id(),[at,0.0])
		var speed := lerpf(before[1],at.distance_to(before[0])/delta,1.0-exp(-delta*6.0))
		_last[body.get_instance_id()] = [at,speed]
		if speed>.35 and speed<40.0 and absf(body.global_position.y-float(sea.call("get_height",body.global_position)))<1.3 and body.global_position.distance_to(camera.global_position)<70.0 and speed>pace: pick = row;pace = speed
	if _last.size()>8: _last.clear()
	if not pick.is_empty():
		var body := pick[0] as Node3D
		if body!=_who: _who = body;_trail.clear()
		var at := Vector2(body.global_position.x,body.global_position.z)
		if not _trail.is_empty() and at.distance_to(_trail[0].at)>30.0: _trail.clear()     # moved by a story step
		if _trail.is_empty() or at.distance_to(_trail[0].at)>maxf(.5,pace*LIFE/float(POINTS)):
			_trail.push_front({"at":at,"age":0.0,"wide":float(pick[1]),"pace":clampf(pace/3.0,.25,1.0)})
			if _trail.size()>POINTS-1: _trail.pop_back()
	var count := 0
	if not _trail.is_empty():
		var marks := PackedVector4Array();var more := PackedVector4Array()
		if is_instance_valid(_who) and pick.size()>0: marks.append(Vector4(_who.global_position.x,_who.global_position.z,0.0,pick[1]));more.append(Vector4(clampf(pace/3.0,.25,1.0),0,0,0))
		for entry in _trail: marks.append(Vector4(entry.at.x,entry.at.y,entry.age,entry.wide));more.append(Vector4(entry.pace,0,0,0))
		count = mini(marks.size(),POINTS)
		var low := Vector2.INF;var high := -Vector2.INF
		for index in count: low = low.min(Vector2(marks[index].x,marks[index].y));high = high.max(Vector2(marks[index].x,marks[index].y))
		marks.resize(POINTS);more.resize(POINTS)
		paint.set_shader_parameter("wake_mark",marks);paint.set_shader_parameter("wake_more",more)
		var middle := (low+high)*.5
		paint.set_shader_parameter("wake_zone",Vector3(middle.x,middle.y,(high-low).length()*.5+7.0))
	if count!=_sent: _sent = count;paint.set_shader_parameter("wake_count",count)
