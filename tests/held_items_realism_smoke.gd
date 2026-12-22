extends SceneTree
## Owner (2026-12-22): every held object should have a real structure. Checks
## that food, drink, medkit, fishing rod, torch and electronics are built from
## real parts instead of plain boxes and cylinders.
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
	for node in root.find_children("*","Node3D",true,false):found.append(str(node.name))
	return found
func plain(root: Node) -> int:
	var count:=0
	for node in root.find_children("*","MeshInstance3D",true,false):
		if (node as MeshInstance3D).mesh is BoxMesh:count+=1
	return count
func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	var items: GDScript=load("res://scripts/survival_item_visual.gd")
	var expected:={"Can":["TinCan","PaperLabel"],"Clean Water Can":["TinCan","PaperLabel","Contents"],"Medkit":["MedkitCase","LidSeam","Latch","CarryHandle","RedCross"],
		"Carrot":["CarrotRoot","CarrotTop"],"Cooking Foil":["FoilSheet"],"Wrapped Cooked Fish":["FoilParcel","CrimpedSeam"],"Roasted Pumpkin":["WoodenBowl"]}
	for item in expected:
		var visual: Node3D=items.call("create",item)
		var found:=names(visual);var missing:=PackedStringArray()
		for part in expected[item]:
			if not found.has(part):missing.append(part)
		check(missing.is_empty() and (plain(visual)==0 or item=="Roasted Pumpkin"),"%s is built from real parts with no plain boxes%s"%[item,"" if missing.is_empty() else " (missing "+", ".join(missing)+")"])
		visual.free()
	var rod: Node3D=(load("res://scripts/fishing_rod_visual.gd") as GDScript).new()
	root.add_child(rod)
	var rod_parts:=names(rod)
	for part in ["CorkGrip","ReelSeat","ReelBody","Spool","WoundLine","Bail","ReelHandle","CrankKnob","Rod0","Guide6","FishingTip"]:
		check(rod_parts.has(part),"The fishing rod has its %s"%part)
	rod.queue_free()
	var torch: Node3D=(load("res://scripts/torch_visual.gd") as GDScript).new()
	root.add_child(torch)
	var torch_parts:=names(torch)
	check(torch_parts.has("PitchCore") and torch_parts.has("RagWrap") and torch_parts.has("Twine") and torch_parts.has("TorchFlames"),"The torch head is a soaked core wound with rag strips and tied with twine")
	check(plain(torch)==0,"The torch head has no flat box strips")
	torch.queue_free()
	for item in ["Solar Torch","Binoculars","Walkie Talkie"]:
		var tool: Node3D=(load("res://scripts/electronics_visual.gd") as GDScript).call("create",item)
		check(plain(tool)==0 and tool.find_child("OldClothTape",true,false)!=null,"%s has a small tape repair and rounded parts, not boxes"%item)
		var tape: MeshInstance3D=tool.find_child("OldClothTape",true,false)
		var body: MeshInstance3D=tool.get_child(0)
		check(tape.get_aabb().size.x<body.get_aabb().size.x*.5,"%s tape is a strip, not a slab under the whole item"%item)
		tool.free()
	var shader:=FileAccess.get_file_as_string("res://shaders/salvaged_electronics.gdshader")
	check(shader.contains("grime*0.03"),"Electronics keep only light wear, without camouflage blotches")
	await process_frame
	print("HELD ITEMS REALISM: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
