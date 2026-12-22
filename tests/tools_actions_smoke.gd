extends SceneTree
## Owner (2026-12-22): better 3D items with real structure, and better action
## animation. Tools are built from real parts; chopping and mining wind up,
## accelerate into the blow and recoil; hammer blows land on their sounds.
var checks:=0
var failures:=0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if ok:print("PASS: "+label)
	else:failures+=1;push_error("FAIL: "+label)
func names(root: Node) -> PackedStringArray:
	var found:=PackedStringArray()
	for node in root.find_children("*","MeshInstance3D",true,false):found.append(str(node.name))
	return found
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var tools: GDScript=load("res://scripts/survival_tool_visual.gd")
	var expected:={"Axe":["Handle","GripWrap","ForgedBlade","Poll","Wedge"],"Pickaxe":["Handle","ForgedBlade","PickPoint","Collar"],
		"Shovel":["Handle","ForgedBlade","Socket","DGrip"],"Paddle":["Handle","ForgedBlade","TGrip"],"Anchor":["Shank","RopeEye","Stock","Arms","ForgedBlade"]}
	for item in expected:
		var tool: Node3D=tools.call("create",item)
		var found:=names(tool)
		var missing:=PackedStringArray()
		for part in expected[item]:
			if not found.has(part):missing.append(part)
		check(missing.is_empty(),"%s is built from its real parts%s"%[item,"" if missing.is_empty() else " (missing "+", ".join(missing)+")"])
		tool.free()
	var action: Node=(load("res://scripts/survival_action.gd") as GDScript).new()
	var at_contact: Vector2=action.call("_swing",.57,.36,.57)
	var early: Vector2=action.call("_swing",.42,.36,.57)
	var after: Vector2=action.call("_swing",.63,.36,.57)
	var wound: Vector2=action.call("_swing",.30,.36,.57)
	check(absf(at_contact.x-1.0)<.001,"The axe or pick lands exactly at 57% of the swing, where the hit sound plays")
	check(early.x<.05,"The strike starts slowly and accelerates into the blow")
	check(after.x<.95 and after.x>.8,"The tool recoils a little after the blow")
	check(wound.y>.3 and at_contact.y<.001,"The arm cocks back just before the strike and not after it")
	var cues: Array[float]=[.08,.23,.39,.55,.71,.87]
	var on_beat:=true;var lifted:=true
	for index in cues.size():
		on_beat=on_beat and float(action.call("_hammer_lift",cues[index],cues))<.02
		var start:=0.0 if index==0 else cues[index-1]
		lifted=lifted and float(action.call("_hammer_lift",start+(cues[index]-start)*.72,cues))>.95
	check(on_beat,"Each hammer blow lands on its hammer sound")
	check(lifted,"The hammer rises fully between blows")
	action.free()
	print("TOOLS ACTIONS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
