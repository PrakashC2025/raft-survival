extends RefCounted
## Small recognizable salvage props; meshes/materials are reused after creation.
const MATERIALS := preload("res://scripts/object_materials.gd")
const MESH := preload("res://scripts/prop_meshes.gd")
static var _meshes: Dictionary = {}
const WEATHER := preload("res://shaders/debris_weathered.gdshader")
const TIMBER_ATLAS := preload("res://textures/construction/timber_photographic_atlas.png")
static var _weather_materials: Dictionary = {}
static var _night_readability:=0.0

static func set_night_readability(value: float) -> void:
	var fill:=clampf(value,0.0,1.0)
	if is_equal_approx(fill,_night_readability):return
	_night_readability=fill
	for skin: ShaderMaterial in _weather_materials.values():skin.set_shader_parameter("night_readability",fill)

static func create(item: String) -> Node3D:
	if not preload("res://scripts/garden_items.gd").box_crop(item).is_empty():return preload("res://scripts/garden_visual.gd").produce(item)
	var root := Node3D.new()
	root.name = "Salvage" + item
	match item:
		"Solar Torch","Walkie Talkie","Binoculars":
			var equipment:=preload("res://scripts/electronics_visual.gd").create(item)
			equipment.name="RecoveredPortable";equipment.rotation.x=PI*.5;equipment.position.y=.06;root.add_child(equipment)
			_foam_float(root,Vector3(.36,.07,.29),Vector3(0,-.05,0))
		"Screw","Wire","Motor","Battery":
			root.add_child(preload("res://scripts/machine_visual.gd").component(item))
			# Small heavy electrical parts arrive on an actual scrap float.
			_foam_float(root,Vector3(.32,.06,.26),Vector3(0,-.10,0))
		"WindGenerator","ElectricLamp":
			var equipment:=preload("res://scripts/machine_visual.gd").create(item)
			equipment.name="RecoveredEquipment";equipment.scale=Vector3.ONE*(.27 if item=="WindGenerator" else .65)
			equipment.position.y=.12;root.add_child(equipment)
			var timber:=MATERIALS.make(MATERIALS.Kind.WOOD,Color(.34,.26,.16),.90)
			for offset in [-.17,0.0,.17]:
				_part(root,_box("salvage_pallet",Vector3(.12,.08,.52)),timber,Vector3(offset,0,0))
		"Wood", "Barrel":
			var is_log := item=="Wood"
			var key := "drift_log" if is_log else "stave_barrel"
			if not _meshes.has(key):_meshes[key]=_timber_body(is_log)
			_part(root,_meshes[key],MATERIALS.make(MATERIALS.Kind.WOOD,Color(0.44,0.30,0.17),0.85),Vector3.ZERO)
			if is_log:
				# A broken-off branch stub and a split end, as real driftwood has.
				var wood:=MATERIALS.make(MATERIALS.Kind.WOOD,Color(0.40,0.28,0.16),0.88)
				var stub:=MESH.part(root,MESH.lathe("log_stub",PackedVector2Array([Vector2(0,-.01),Vector2(.045,-.01),Vector2(.038,.07),Vector2(.03,.11),Vector2(0,.115)]),10),wood,Vector3(.02,.09,.12),"BranchStub")
				stub.rotation=Vector3(.35,0,-.25)
			else:
				var lid:=MATERIALS.make(MATERIALS.Kind.WOOD,Color(0.38,0.26,0.15),0.88)
				MESH.part(root,MESH.lathe("barrel_lid",PackedVector2Array([Vector2(0,.236),Vector2(.172,.236),Vector2(.172,.244),Vector2(0,.244)]),32),lid,Vector3.ZERO,"BarrelLid")
				MESH.part(root,MESH.lathe("barrel_bung",PackedVector2Array([Vector2(0,0),Vector2(.026,0),Vector2(.022,.022),Vector2(0,.024)]),12),lid,Vector3(.08,.24,.03),"Bung")
			if not is_log:
				if not _meshes.has("barrel_hoop"):
					_meshes["barrel_hoop"]=_barrel_hoop()
				for y in [-0.16,0.16]:
					var hoop:=_part(root,_meshes["barrel_hoop"],MATERIALS.make(MATERIALS.Kind.METAL,Color(0.16,0.18,0.17),0.5,0.7),Vector3(0,y,0))
					hoop.name="MetalBand"
		"Stone":
			# Floating stone is pumice: pale, light and full of pores.
			_part(root,MESH.rock("pumice",.2,true),MATERIALS.make(MATERIALS.Kind.STONE,Color(0.47,0.46,0.42),0.95),Vector3.ZERO)
		"Soil":
			# A wet burlap sack of earth, gathered and tied at the neck.
			var cloth:=MATERIALS.make(MATERIALS.Kind.CLOTH,Color(0.42,0.33,0.19),0.95)
			MESH.part(root,MESH.sack("soil_sack"),cloth,Vector3.ZERO,"BurlapSack")
			var tie:=PackedVector3Array()
			for i in 21:
				var a:=float(i)/20*TAU
				tie.append(Vector3(cos(a)*.052,.175+.005*sin(a*2.0),sin(a)*.047))
			MESH.part(root,MESH.tube("sack_tie",tie,.008,6,40.0,3),MATERIALS.make(MATERIALS.Kind.CLOTH,Color(0.20,0.15,0.08),0.95),Vector3.ZERO,"TieCord")
		"Sponge":
			var mesh := SphereMesh.new()
			mesh.radius=0.16;mesh.height=0.23;mesh.radial_segments=16;mesh.rings=8
			var sponge := ShaderMaterial.new()
			sponge.shader=preload("res://shaders/sponge_surface.gdshader")
			_part(root,mesh,sponge,Vector3.ZERO)
			_part(root,mesh,sponge,Vector3(0.07,-0.035,0.04))
		"Rope":
			# Three-strand rope coiled on itself with a loose tail.
			MESH.part(root,MESH.rope_coil("rope_coil",.07,.15,3.2,.017),MATERIALS.make(MATERIALS.Kind.CLOTH,Color(0.50,0.38,0.22),0.95),Vector3.ZERO,"RopeCoil")
		"Plastic":
			if randi()%2==0:_jerrycan(root)
			else:_bottle_bundle(root)
		"Metal":
			if randi()%2==0:_corrugated_scrap(root)
			else:_panel_scrap(root)
		_:
			if item.ends_with(" Seed"):
				_part(root, _box("seed_packet", Vector3(0.20, 0.26, 0.05)),
					MATERIALS.make(MATERIALS.Kind.CLOTH, Color(0.67, 0.60, 0.42), 0.93), Vector3.ZERO)
				_part(root, _box("seed_label", Vector3(0.14, 0.10, 0.008)),
					MATERIALS.make(MATERIALS.Kind.CLOTH, Color(0.27, 0.35, 0.16), 0.9), Vector3(0, 0.01, -0.029))
	return root

## Weathered moulded plastic jerrycan: rounded body, hollow carry handle,
## screw spout with cap and a recessed side panel.
static func _jerrycan(root: Node3D) -> void:
	var plastic:=MATERIALS.make(MATERIALS.Kind.PLASTIC,Color(0.16,0.36,0.44),0.5)
	MESH.part(root,MESH.rounded_box("jerrycan_body",Vector3(.30,.30,.17),.035,3),plastic,Vector3.ZERO,"CanBody")
	var grip:=PackedVector3Array()
	for i in 13:
		var t:=float(i)/12
		grip.append(Vector3(lerpf(-.075,.075,t),.15+sin(t*PI)*.055,0))
	MESH.part(root,MESH.tube("jerrycan_handle",grip,.014,8),plastic,Vector3(.02,0,0),"CarryHandle")
	MESH.part(root,MESH.lathe("jerrycan_spout",PackedVector2Array([Vector2(0,.14),Vector2(.026,.14),Vector2(.026,.185),Vector2(0,.185)]),14),plastic,Vector3(-.10,0,0),"Spout")
	MESH.part(root,MESH.lathe("jerrycan_cap",PackedVector2Array([Vector2(0,.18),Vector2(.031,.18),Vector2(.032,.205),Vector2(.026,.212),Vector2(0,.212)]),14),MATERIALS.make(MATERIALS.Kind.PLASTIC,Color(0.10,0.11,0.10),0.6),Vector3(-.10,0,0),"Cap")
	for side in [-1.0,1.0]:
		MESH.part(root,MESH.rounded_box("jerrycan_panel",Vector3(.20,.17,.012),.02,2),MATERIALS.make(MATERIALS.Kind.PLASTIC,Color(0.13,0.31,0.38),0.55),Vector3(0,-.02,side*.083),"SidePanel")

## Two or three empty bottles tied together, as fishermen use for floats.
static func _bottle_bundle(root: Node3D) -> void:
	# The tie cord comes first so every Plastic variant starts with a mesh.
	var cord:=PackedVector3Array()
	for i in 25:
		var a:=float(i)/24*TAU
		cord.append(Vector3(cos(a)*.16,sin(a)*.055-.02,0))
	MESH.part(root,MESH.tube("bottle_cord",cord,.006,6,40.0,3),MATERIALS.make(MATERIALS.Kind.CLOTH,Color(0.55,0.45,0.28),0.95),Vector3.ZERO,"TieCord")
	var bottle:=MESH.lathe("float_bottle",PackedVector2Array([Vector2(0,-.15),Vector2(.042,-.15),Vector2(.046,-.14),Vector2(.046,.06),Vector2(.034,.10),Vector2(.016,.125),Vector2(.014,.15),Vector2(0,.15)]),18)
	var clear:=MATERIALS.make(MATERIALS.Kind.PLASTIC,Color(0.50,0.58,0.55),0.3)
	var cap:=MESH.lathe("float_bottle_cap",PackedVector2Array([Vector2(0,.148),Vector2(.017,.148),Vector2(.017,.168),Vector2(0,.168)]),12)
	for index in 3:
		var holder:=Node3D.new();holder.name="Bottle%d"%index;root.add_child(holder)
		holder.position=Vector3((index-1)*.095,-.02+.01*(index%2),.01*index)
		holder.rotation=Vector3(PI/2,0,.08*(index-1))
		MESH.part(holder,bottle,clear,Vector3.ZERO,"BottleBody")
		MESH.part(holder,cap,MATERIALS.make(MATERIALS.Kind.PLASTIC,[Color(.62,.12,.08),Color(.08,.28,.55),Color(.85,.82,.72)][index],0.55),Vector3.ZERO,"BottleCap")

## Torn, bent piece of corrugated roofing with nail holes.
static func _corrugated_scrap(root: Node3D) -> void:
	var metal:=MATERIALS.make(MATERIALS.Kind.METAL,Color(0.46,0.48,0.47),0.5,0.75)
	var sheet:=MESH.part(root,MESH.corrugated_sheet("roof_scrap",.44,.34,6.0,.016,.35),metal,Vector3.ZERO,"CorrugatedSheet")
	sheet.rotation.y=.4
	for x in [-.15,.0,.15]:
		MESH.part(root,MESH.lathe("nail_head",PackedVector2Array([Vector2(0,0),Vector2(.008,0),Vector2(.007,.004),Vector2(0,.005)]),8),MATERIALS.make(MATERIALS.Kind.METAL,Color(.25,.16,.10),.8,.5),sheet.basis*Vector3(x,.016,-.15),"NailHead")

## A dented steel panel with a folded flange and bolts.
static func _panel_scrap(root: Node3D) -> void:
	var metal:=MATERIALS.make(MATERIALS.Kind.METAL,Color(0.40,0.43,0.42),0.48,0.78)
	MESH.part(root,MESH.rounded_box("steel_panel",Vector3(.38,.022,.29),.008,1),metal,Vector3.ZERO,"Panel")
	var flange:=MESH.part(root,MESH.rounded_box("steel_flange",Vector3(.38,.12,.02),.006,1),metal,Vector3(0,.05,.135),"FoldedFlange")
	flange.rotation.x=-.25
	MESH.part(root,MESH.rounded_box("steel_rib",Vector3(.03,.03,.25),.01,1),metal,Vector3(-.11,.02,0),"Stiffener")
	for at in [Vector3(.15,.014,-.11),Vector3(-.15,.014,-.11),Vector3(.15,.014,.09)]:
		MESH.part(root,MESH.lathe("panel_bolt",PackedVector2Array([Vector2(0,0),Vector2(.012,0),Vector2(.012,.006),Vector2(.008,.009),Vector2(0,.009)]),6),MATERIALS.make(MATERIALS.Kind.METAL,Color(.30,.22,.16),.7,.6),at,"Bolt")

## A chipped block of washed-up foam that small parts ride on.
static func _foam_float(root: Node3D, size: Vector3, at: Vector3) -> void:
	var foam:=MATERIALS.worn(MATERIALS.Kind.PLASTIC,Color(.74,.72,.64),.9)
	MESH.part(root,MESH.rounded_box("foam_%.2f_%.2f"%[size.x,size.z],size,.018,2),foam,at,"FoamFloat")

static func _timber_body(is_log: bool) -> ArrayMesh:
	# Smooth shared salvage silhouettes, irregular end grain and a bulged barrel
	# with recessed stave seams. No separate physics bodies for visual details.
	var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides:=64;var rings:=8
	for ring in range(rings+1):
		var t:=float(ring)/rings
		for side in range(sides+1):
			var u:=float(side)/sides;var a:=u*TAU
			var radius:float=0.12*(1.0+0.045*sin(a*3.0+t*2.0)+0.025*cos(a*7.0)) if is_log else 0.21*(0.84+0.16*sin(t*PI))*(1.0-0.025*pow(absf(cos(a*8.0)),24.0))
			var along:float=(t-0.5)*(0.86 if is_log else 0.5)
			if is_log:along+=cos(a*5.0)*0.009*pow(absf(t-0.5)*2.0,8.0)
			surface.set_uv(Vector2(u,t))
			surface.add_vertex(Vector3(cos(a)*radius,sin(a)*radius,along) if is_log else Vector3(cos(a)*radius,along,sin(a)*radius))
	for ring in rings:
		for side in sides:
			var a:=ring*(sides+1)+side;var b:=a+sides+1
			for index in ([a,b,a+1,a+1,b,b+1] if is_log else [a,a+1,b,a+1,b+1,b]):surface.add_index(index)
	for end in 2:
		var start:=end*rings*(sides+1)
		for side in range(1,sides-1):
			var flip:bool=(end==1)==is_log
			for index in ([start,start+side+1,start+side] if flip else [start,start+side,start+side+1]):surface.add_index(index)
	surface.generate_normals();return surface.commit()

static func _barrel_hoop() -> ArrayMesh:
	var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile: Array[Vector2]=[Vector2(0.190,0.0175),Vector2(0.205,0.0175),Vector2(0.205,-0.0175),Vector2(0.190,-0.0175)]
	for side in 33:
		var a:=float(side)/32.0*TAU
		for point in profile:
			surface.set_uv(Vector2(float(side)/32.0,point.y/0.035+0.5))
			surface.add_vertex(Vector3(cos(a)*point.x,point.y,sin(a)*point.x))
	for side in 32:
		for edge in 4:
			var a:=side*4+edge;var b:=side*4+(edge+1)%4;var c:=a+4;var d:=b+4
			for index in [a,b,c,b,d,c]:surface.add_index(index)
	surface.generate_normals();return surface.commit()

static func _torus() -> Mesh:
	if not _meshes.has("coil"):
		var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var path: Array[Vector3]=[]
		for index in 33:
			var angle:=TAU*float(index)/32.0
			path.append(Vector3(cos(angle)*0.13,0,sin(angle)*0.13))
		preload("res://scripts/construction_visual.gd")._add_braided_rope(surface,path,Vector3.UP)
		surface.generate_tangents();_meshes["coil"]=surface.commit()
	return _meshes["coil"]

static func _box(key: String, size: Vector3) -> Mesh:
	if not _meshes.has(key):
		var box:=BoxMesh.new();box.size=size
		box.subdivide_width=2;box.subdivide_height=2;box.subdivide_depth=2
		var arrays:=box.surface_get_arrays(0)
		var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var radius:=minf(size.x,minf(size.y,size.z))*0.16
		var inner:=size*0.5-Vector3.ONE*radius
		for index in vertices.size():
			var clamped:=vertices[index].clamp(-inner,inner)
			var normal:=(vertices[index]-clamped).normalized()
			vertices[index]=clamped+normal*radius;normals[index]=normal
			# Light dents and bowed sheet metal catch highlights without extra bodies.
			if key=="can":vertices[index].z-=sin(vertices[index].x*16.0)*sin(vertices[index].y*15.0)*.009
			if key=="plate":vertices[index].y+=sin(vertices[index].x*10.0)*cos(vertices[index].z*13.0)*.018
		arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
		var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		_meshes[key] = mesh
	return _meshes[key]

static func _part(root: Node3D, mesh: Mesh, material: Material, position: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = position
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(part)
	return part

static func weather(root: Node3D,item: String) -> void:
	if not preload("res://scripts/garden_items.gd").box_crop(item).is_empty():return
	if item in ["Solar Torch","Walkie Talkie","Binoculars"]:return # Preserved imported texture plus dedicated aged electronics skin.
	if item=="Sponge":return # Its existing porous surface already supplies detail.
	if item in ["Potato Seed","Tomato Seed","Banana Seed"]:return # Detailed produce skin.
	var kind:=MATERIALS.kind_for_item(item)
	if item=="Soil" or item.ends_with(" Seed"):kind=MATERIALS.Kind.CLOTH
	for part: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if part.name=="LEDLens":continue
		if part.mesh==null:continue
		for surface in part.mesh.get_surface_count():
			var original:=part.get_active_material(surface)
			var detail_scale:=part.global_basis.get_scale().length()/sqrt(3.0)
			var color:=Color(0.5,0.4,0.3)
			var texture: Texture2D
			var material_kind:=kind
			if original is BaseMaterial3D:
				color=original.albedo_color;texture=original.albedo_texture
				if original.metallic>0.3:material_kind=MATERIALS.Kind.METAL
			elif original is ShaderMaterial and original.shader==MATERIALS.SURFACE:
				color=original.get_shader_parameter("base_color")
				material_kind=int(original.get_shader_parameter("surface_kind"))
			var label:=(str(part.name)+str(original.resource_name if original!=null else "")).to_lower()
			if item=="Barrel" and (label.contains("metal") or label.contains("band")):material_kind=MATERIALS.Kind.METAL
			var key:="%d:%d:%s:%.4f"%[original.get_instance_id() if original!=null else 0,material_kind,color.to_html(),detail_scale]
			if not _weather_materials.has(key):
				var skin:=ShaderMaterial.new();skin.shader=WEATHER
				skin.set_shader_parameter("night_readability",_night_readability)
				skin.set_shader_parameter("base_color",color);skin.set_shader_parameter("surface_kind",material_kind)
				skin.set_shader_parameter("detail_scale",detail_scale)
				skin.set_shader_parameter("horizontal_wood",item=="Wood")
				skin.set_shader_parameter("barrel",item=="Barrel")
				if material_kind==MATERIALS.Kind.METAL:
					preload("res://scripts/salvage_surfaces.gd").apply(skin,true)
				if texture!=null:skin.set_shader_parameter("source_texture",texture);skin.set_shader_parameter("has_texture",true)
				if material_kind==MATERIALS.Kind.WOOD:
					skin.set_shader_parameter("timber_texture",TIMBER_ATLAS)
					skin.set_shader_parameter("timber_atlas",true)
				_weather_materials[key]=skin
			part.set_surface_override_material(surface,_weather_materials[key])
		# Godot's whole-mesh override wins over every surface override. Clear it
		# only after translating all source surfaces, otherwise custom salvage
		# keeps the plain object material and hides its weathered texture.
		part.material_override=null
