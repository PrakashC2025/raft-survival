extends RefCounted
## Original tools, in metres. Shared meshes/materials keep equips inexpensive.
const ART := preload("res://scripts/machine_visual.gd")
const MAT := preload("res://scripts/object_materials.gd")
const MESH := preload("res://scripts/prop_meshes.gd")
const ITEMS := ["Axe", "Pickaxe", "Shovel", "Paddle", "Anchor"]
static var _cache: Dictionary = {}
static var _materials: Dictionary = {}

static func material(kind: String) -> Material:
	if not _materials.has(kind):
		_materials[kind] = MAT.make(MAT.Kind.WOOD if kind == "wood" else MAT.Kind.METAL,
			Color(.38,.24,.11) if kind == "wood" else Color(.52,.55,.56), .82 if kind == "wood" else .34, 0.0 if kind == "wood" else .75)
	return _materials[kind]

static func create(item: String) -> Node3D:
	var root := Node3D.new()
	root.name = item.replace(" ", "") + "Tool"
	if item not in ITEMS: return root
	var wood := material("wood")
	var metal := material("metal")
	if item == "Anchor":
		# Small boat anchor: forged shank with a rope eye, a cross stock with
		# ball ends, and two curved arms ending in spade flukes.
		MESH.part(root,MESH.lathe("anchor_shank",PackedVector2Array([Vector2(0,-.12),Vector2(.026,-.12),Vector2(.020,-.08),Vector2(.017,.30),Vector2(.022,.34),Vector2(0,.345)]),10),metal,Vector3.ZERO,"Shank")
		var ring := TorusMesh.new();ring.inner_radius=.040;ring.outer_radius=.058;ring.rings=16;ring.ring_segments=8
		var eye := ART.part(root,ring,Vector3(0,.39,0),metal,"RopeEye");eye.rotation.x=PI/2
		MESH.part(root,MESH.tube("anchor_stock",PackedVector3Array([Vector3(0,.27,-.17),Vector3(0,.27,.17)]),.012,8),metal,Vector3.ZERO,"Stock")
		for end_z in [-.17,.17]:
			MESH.part(root,MESH.lathe("anchor_ball",PackedVector2Array([Vector2(0,-.02),Vector2(.014,-.017),Vector2(.02,0),Vector2(.014,.017),Vector2(0,.02)]),10),metal,Vector3(0,.27,end_z),"StockBall")
		var arm := PackedVector3Array()
		for index in 13:
			var a := lerpf(-.95,.95,float(index)/12.0)
			arm.append(Vector3(sin(a)*.17,-.12+(1.0-cos(a))*.17,0))
		MESH.part(root,MESH.tube("anchor_arms",arm,.017,8),metal,Vector3.ZERO,"Arms")
		for side in [-1.0,1.0]:
			_bevel_blade(root,"anchor_fluke",PackedVector2Array([Vector2(-.045,-.02),Vector2(.045,-.02),Vector2(.035,.05),Vector2(0,.10),Vector2(-.035,.05)]),.016,.004,.0,Vector3(side*.138,-.025,0),metal,true)
			(root.get_child(root.get_child_count()-1) as Node3D).rotation.z=-side*.95
		return root
	var length := 1.20 if item == "Paddle" else (.90 if item == "Shovel" else .58)
	# Hand-shaped ash handle: slight taper, a swelled end knob so it does not
	# slip from the hand, and a cord grip wrapped where the hand holds it.
	var bottom := -length*.30
	var handle := MESH.lathe("handle_%.2f"%length,PackedVector2Array([Vector2(0,bottom-.012),Vector2(.026,bottom-.01),Vector2(.029,bottom+.012),
		Vector2(.021,bottom+.05),Vector2(.020,bottom+length*.5),Vector2(.018,bottom+length*.92),Vector2(.017,bottom+length),Vector2(0,bottom+length+.004)]),12)
	MESH.part(root,handle,wood,Vector3.ZERO,"Handle")
	var cord := PackedVector3Array()
	for index in 61:
		var a := float(index)/60.0*TAU*7.0
		cord.append(Vector3(cos(a)*.0215,-.055+float(index)/60.0*.11,sin(a)*.0215))
	MESH.part(root,MESH.tube("grip_wrap",cord,.0035,5),MAT.make(MAT.Kind.CLOTH,Color(.20,.14,.08),.95),Vector3.ZERO,"GripWrap")
	var top := bottom+length
	match item:
		"Axe":
			# Forged head: thick at the eye, bevelled to a thin curved edge,
			# with a wooden wedge showing in the top of the eye.
			_bevel_blade(root,"axe",PackedVector2Array([Vector2(-.055,-.03),Vector2(.02,-.035),Vector2(.09,-.05),Vector2(.16,-.085),Vector2(.205,-.11),Vector2(.225,-.06),
				Vector2(.232,.0),Vector2(.225,.06),Vector2(.205,.10),Vector2(.16,.08),Vector2(.09,.05),Vector2(.02,.04),Vector2(-.055,.035)]),.048,.006,.10,Vector3(0,top-.05,0),metal)
			MESH.part(root,MESH.rounded_box("axe_poll",Vector3(.05,.075,.052),.008,1),metal,Vector3(-.055,top-.05,0),"Poll")
			MESH.part(root,MESH.rounded_box("axe_wedge",Vector3(.012,.004,.035),.002,1),material("wood"),Vector3(-.01,top-.012,0),"Wedge")
		"Pickaxe":
			var pick := PackedVector3Array()
			for index in 13:
				var u := float(index)/12.0*2.0-1.0
				pick.append(Vector3(u*.27,-absf(u)*absf(u)*.08+.02,0))
			MESH.part(root,MESH.tube("pick_head",pick,.022,8),metal,Vector3(0,top-.04,0),"ForgedBlade")
			for side in [-1.0,1.0]:
				var point := MESH.part(root,MESH.lathe("pick_point",PackedVector2Array([Vector2(.022,0),Vector2(.014,.05),Vector2(.004,.09),Vector2(0,.095)]),8),metal,Vector3(side*.26,top-.10,0),"PickPoint")
				point.rotation.z=-side*1.95
			MESH.part(root,MESH.rounded_box("pick_collar",Vector3(.06,.05,.05),.008,1),metal,Vector3(0,top-.035,0),"Collar")
		"Shovel":
			# Dished steel blade on a tapered socket, with a D-grip at the top.
			_dished_blade(root,Vector3(0,.67,0),metal)
			MESH.part(root,MESH.lathe("shovel_socket",PackedVector2Array([Vector2(.022,.0),Vector2(.026,.05),Vector2(.034,.15),Vector2(0,.152)]),12),metal,Vector3(0,.44,0),"Socket")
			var b := bottom
			var grip_path := PackedVector3Array([Vector3(0,b+.005,0),Vector3(.04,b-.02,0),Vector3(.06,b-.06,0),Vector3(.06,b-.115,0),Vector3(.03,b-.13,0),
				Vector3(-.03,b-.13,0),Vector3(-.06,b-.115,0),Vector3(-.06,b-.06,0),Vector3(-.04,b-.02,0),Vector3(0,b+.005,0)])
			MESH.part(root,MESH.tube("shovel_d_grip",grip_path,.016,8),wood,Vector3.ZERO,"DGrip")
		"Paddle":
			_bevel_blade(root,"paddle",PackedVector2Array([Vector2(-.025,0),Vector2(.06,.06),Vector2(.10,.15),Vector2(.12,.30),Vector2(.12,.45),Vector2(.07,.51),Vector2(0,.52),
				Vector2(-.07,.51),Vector2(-.12,.45),Vector2(-.12,.30),Vector2(-.10,.15),Vector2(-.06,.06)]),.028,.010,.0,Vector3(0,.70,0),wood,true)
			var t_grip := PackedVector3Array([Vector3(-.07,bottom-.01,0),Vector3(0,bottom-.02,0),Vector3(.07,bottom-.01,0)])
			MESH.part(root,MESH.tube("paddle_t_grip",t_grip,.017,8),wood,Vector3.ZERO,"TGrip")
	return root

## A forged or carved blade whose thickness thins from `thick` to `thin`
## past `edge_from` along x (or toward both sides of x=0 when `radial`), so
## edges catch light like a real ground bevel.
static func _bevel_blade(root: Node3D,key: String,outline: PackedVector2Array,thick: float,thin: float,edge_from: float,at: Vector3,mat: Material,radial: bool=false) -> void:
	if not _cache.has(key):
		var surface := SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var max_x := 0.0
		for point in outline:max_x=maxf(max_x,absf(point.x))
		var depth := func(p: Vector2) -> float:
			var k := (absf(p.x)/maxf(max_x,.001)) if radial else clampf((p.x-edge_from)/maxf(max_x-edge_from,.001),0.0,1.0)
			return lerpf(thick,thin,k*k)*.5
		var indices := Geometry2D.triangulate_polygon(outline)
		for face in [-1.0,1.0]:
			for triangle in range(0,indices.size(),3):
				for corner in ([0,1,2] if face < 0 else [2,1,0]):
					var point := outline[indices[triangle+corner]]
					surface.add_vertex(Vector3(point.x,point.y,face*depth.call(point)))
		for index in outline.size():
			var a := outline[index];var b := outline[(index+1)%outline.size()]
			var da: float=depth.call(a);var db: float=depth.call(b)
			for point in [Vector3(a.x,a.y,-da),Vector3(a.x,a.y,da),Vector3(b.x,b.y,db),Vector3(a.x,a.y,-da),Vector3(b.x,b.y,db),Vector3(b.x,b.y,-db)]:surface.add_vertex(point)
		surface.generate_normals();_cache[key]=surface.commit()
	MESH.part(root,_cache[key],mat,at,"ForgedBlade")

## Shovel blade curved across its width (dished), with a rolled top edge.
static func _dished_blade(root: Node3D,at: Vector3,mat: Material) -> void:
	if not _cache.has("shovel_dish"):
		var surface := SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var cols := 10;var rows := 10
		for face in 2:
			for r in rows+1:
				for c in cols+1:
					var v := float(r)/rows;var u := float(c)/cols*2.0-1.0
					var half := .105*(1.0-pow(maxf(0.0,.3-v)/.3,2.0)*.55) if v<.3 else .10
					var y := lerpf(.13,-.16,v)
					var x := u*half
					var z := -u*u*.035+(.003 if face==1 else 0.0)
					surface.set_uv(Vector2(float(c)/cols,v));surface.add_vertex(Vector3(x,y,z))
			var base := face*(rows+1)*(cols+1)
			for r in rows:
				for c in cols:
					var a := base+r*(cols+1)+c;var b := a+cols+1
					for index in ([a,b,a+1,a+1,b,b+1] if face==0 else [a,a+1,b,a+1,b+1,b]):surface.add_index(index)
		surface.generate_normals();_cache["shovel_dish"]=surface.commit()
	MESH.part(root,_cache["shovel_dish"],mat,at,"ForgedBlade")

static func _blade(root: Node3D,key: String,outline: PackedVector2Array,depth: float,at: Vector3,mat: Material) -> void:
	if not _cache.has(key):
		var surface := SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var indices := Geometry2D.triangulate_polygon(outline)
		for face in [-1.0,1.0]:
			for triangle in range(0,indices.size(),3):
				for corner in ([0,1,2] if face < 0 else [2,1,0]):
					var point := outline[indices[triangle+corner]]
					surface.add_vertex(Vector3(point.x,point.y,face*depth*.5))
		for index in outline.size():
			var a := outline[index];var b := outline[(index+1)%outline.size()]
			for point in [Vector3(a.x,a.y,-depth*.5),Vector3(a.x,a.y,depth*.5),Vector3(b.x,b.y,depth*.5),
					Vector3(a.x,a.y,-depth*.5),Vector3(b.x,b.y,depth*.5),Vector3(b.x,b.y,-depth*.5)]:surface.add_vertex(point)
		surface.generate_normals();_cache[key]=surface.commit()
	ART.part(root,_cache[key],at,mat,"ForgedBlade")
