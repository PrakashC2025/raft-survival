extends RefCounted
const MAT := preload("res://scripts/object_materials.gd")
const MESH := preload("res://scripts/prop_meshes.gd")
static var _pan_meshes: Dictionary={}
static var _metals: Dictionary={}
static func create(item: String) -> Node3D:
	if item == "Banana Leaf":return preload("res://scripts/banana_visual.gd").plate()
	if item.begins_with("Leaf Plate "):
		var plate := preload("res://scripts/banana_visual.gd").plate()
		var holder := Node3D.new()
		holder.name = "MealOnBananaLeaf"
		holder.add_child(plate)
		var meal := preload("res://scripts/meal_visual.gd").create(item.trim_prefix("Leaf Plate "),0.13)
		meal.position.y = 0.015
		holder.add_child(meal)
		return holder
	if item == "Banana Stem":
		var core := Node3D.new()
		preload("res://scripts/banana_visual.gd").segment(core,Vector3(0,-0.12,0),Vector3(0,0.12,0),0.055)
		return core
	if item=="Cooking Foil" or item.begins_with("Wrapped "):return foil(item)
	if preload("res://scripts/garden_items.gd").icon_cell(item).y>=0 and item!="Tomato" or not preload("res://scripts/garden_items.gd").box_crop(item).is_empty():return preload("res://scripts/garden_visual.gd").produce(item)
	if item=="Repair Kit":return preload("res://scripts/electronics_visual.gd").repair_kit()
	if item.ends_with("Tumbler"):return _tumbler(item)
	if item in ["Banana","Green Banana","Partly Ripe Banana","Tomato","Potato","Baked Potato"]:
		return preload("res://scripts/produce_visual.gd").create(item)
	if item=="Carrot":return carrot()
	if item=="Fish":
		var catch:=preload("res://scripts/fish_visual.gd").create(.36)
		catch.name="FishFood"
		return catch
	var models: Dictionary={"Coconut":"res://models/kenney_coconut.glb","Onion":"res://models/onion_bulb.glb","Fish":"res://models/coastal_fish.glb","Raw Meat":"res://models/raw_meat.glb","Raw Bird":"res://models/raw_meat.glb","Raw Crab":"res://models/shore_crab.glb"}
	if models.has(item) and ResourceLoader.exists(models[item]):
		var produce: Node3D=load(models[item]).instantiate()
		var bounds:=AABB();var found:=false
		for child in produce.find_children("*","MeshInstance3D",true,false):
			var part:=child as MeshInstance3D
			var transform:=part.transform;var ancestor:=part.get_parent()
			while ancestor!=produce:transform=(ancestor as Node3D).transform*transform;ancestor=ancestor.get_parent()
			var box:=transform*part.get_aabb()
			bounds=bounds.merge(box) if found else box;found=true
		var largest:=maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
		var fit:=(.30 if item=="Coconut" else (.36 if item=="Fish" else .23))/maxf(largest,.001)
		var container:=Node3D.new();container.name=item+"Food"
		produce.scale=Vector3.ONE*fit;produce.position=-bounds.get_center()*fit;container.add_child(produce)
		return container
	if item=="Water":item="Clean Water Can"
	var root:=Node3D.new();root.name="SurvivalItem"
	if item=="Medkit":
		_medkit(root)
	elif item.ends_with("Can"):
		_tin(root,item)
	else:
		# A turned wooden bowl with a thick rim, a foot ring and a hollow.
		var bowl:=MESH.lathe("item_wooden_bowl",PackedVector2Array([Vector2(0,-.040),Vector2(.060,-.040),Vector2(.064,-.034),Vector2(.072,-.031),Vector2(.098,-.010),Vector2(.114,.016),Vector2(.121,.036),Vector2(.118,.042),Vector2(.110,.041),Vector2(.104,.020),Vector2(.086,-.006),Vector2(.055,-.022),Vector2(0,-.026)]),24)
		MESH.part(root,bowl,MAT.make(MAT.Kind.WOOD,Color(.45,.28,.15),.62),Vector3.ZERO,"WoodenBowl")
		if preload("res://scripts/food_rules.gd").RECIPES.has(item):
			var food:=preload("res://scripts/meal_visual.gd").create(item);food.position.y=.012;root.add_child(food)
		else:
			_liquid(root,item,.096,.012)
	return root

## A food tin with rolled rims, pressed ribs and a paper label, open at the top.
static func _tin(root: Node3D, item: String) -> void:
	var tin:=MESH.lathe("item_tin_can",PackedVector2Array([Vector2(0,-.090),Vector2(.066,-.090),Vector2(.072,-.094),Vector2(.076,-.089),Vector2(.073,-.083),Vector2(.073,-.064),Vector2(.0755,-.060),Vector2(.073,-.056),Vector2(.073,.056),Vector2(.0755,.060),Vector2(.073,.064),Vector2(.073,.083),Vector2(.076,.089),Vector2(.072,.094),Vector2(.068,.091),Vector2(.068,-.084),Vector2(0,-.084)]),24)
	MESH.part(root,tin,_clean_metal(Color(.78,.79,.78),.32),Vector3.ZERO,"TinCan")
	var label_colour:=Color(.58,.18,.12) if item=="Can" else (Color(.20,.38,.52) if item=="Clean Water Can" else Color(.42,.36,.20))
	var label:=MESH.lathe("item_tin_label",PackedVector2Array([Vector2(.0738,-.052),Vector2(.0738,.052)]),24)
	MESH.part(root,label,MAT.make(MAT.Kind.CLOTH,label_colour,.75),Vector3.ZERO,"PaperLabel")
	if item!="Can":_liquid(root,item,.066,.07)

## Bright, unrusted sheet metal (tin plate, foil). The salvage metal shader
## adds rust and grime, which these new items don't have.
static func _clean_metal(colour: Color, roughness: float) -> StandardMaterial3D:
	var key:="%s:%.2f"%[colour.to_html(),roughness]
	if not _metals.has(key):
		var material:=StandardMaterial3D.new();material.albedo_color=colour;material.metallic=.72;material.roughness=roughness
		_metals[key]=material
	return _metals[key]

static func _liquid(root: Node3D, item: String, radius: float, height: float) -> void:
	var top:=MeshInstance3D.new();top.name="Contents"
	var disc:=CylinderMesh.new();disc.top_radius=radius;disc.bottom_radius=radius;disc.height=.004;disc.radial_segments=20
	top.mesh=disc;top.position.y=height
	var fill:=StandardMaterial3D.new();fill.roughness=.12
	fill.albedo_color=Color(.24,.44,.55) if item=="Clean Water Can" else (Color(.29,.25,.12) if item=="Dirty Water Can" else Color(.62,.34,.13))
	top.material_override=fill;root.add_child(top)

## A first-aid case: moulded shell with a lid seam, two latches, a carry handle
## and a raised red cross.
static func _medkit(root: Node3D) -> void:
	var shell:=MAT.make(MAT.Kind.PLASTIC,Color(.90,.90,.85),.45)
	MESH.part(root,MESH.rounded_box("medkit_shell",Vector3(.23,.15,.08),.018,2),shell,Vector3.ZERO,"MedkitCase")
	var dark:=MAT.make(MAT.Kind.PLASTIC,Color(.30,.30,.28),.6)
	MESH.part(root,MESH.rounded_box("medkit_seam",Vector3(.232,.006,.082),.003,1),dark,Vector3(0,.02,0),"LidSeam")
	for x in [-.075,.075]:
		MESH.part(root,MESH.rounded_box("medkit_latch",Vector3(.026,.03,.012),.004,1),dark,Vector3(x,.02,.042),"Latch")
	var grip:=PackedVector3Array()
	for index in 9:
		var a:=PI*float(index)/8.0
		grip.append(Vector3(-cos(a)*.05,.075+sin(a)*.028,0))
	MESH.part(root,MESH.tube("medkit_handle",grip,.008,8),dark,Vector3.ZERO,"CarryHandle")
	var red:=MAT.make(MAT.Kind.PLASTIC,Color(.74,.11,.10),.5)
	MESH.part(root,MESH.rounded_box("medkit_cross_a",Vector3(.085,.026,.006),.003,1),red,Vector3(0,-.012,.041),"RedCross")
	MESH.part(root,MESH.rounded_box("medkit_cross_b",Vector3(.026,.085,.006),.003,1),red,Vector3(0,-.012,.041),"RedCross")

## A real carrot: tapered root with growth rings, a rounded shoulder and a
## few green stems.
static func carrot() -> Node3D:
	var root:=Node3D.new();root.name="CarrotFood"
	var profile:=PackedVector2Array([Vector2(0,-.115)])
	for index in 14:
		var t:=float(index+1)/14.0
		var r:=lerpf(.004,.034,pow(t,.8))*(1.0-.06*float(index%3==1))
		profile.append(Vector2(r,-.115+t*.205))
	profile.append_array(PackedVector2Array([Vector2(.032,.096),Vector2(.024,.104),Vector2(.010,.107),Vector2(0,.107)]))
	MESH.part(root,MESH.lathe("item_carrot",profile,16),MAT.make(MAT.Kind.FOOD,Color(.86,.38,.08),.7),Vector3.ZERO,"CarrotRoot")
	var green:=MAT.make(MAT.Kind.FOOD,Color(.24,.48,.15),.75)
	for index in 4:
		var a:=index*1.9
		var stem:=PackedVector3Array([Vector3(0,.104,0),Vector3(cos(a)*.012,.14,sin(a)*.012),Vector3(cos(a)*.035,.19,sin(a)*.035)])
		MESH.part(root,MESH.tube("item_carrot_stem_%d"%index,stem,.0035,5),green,Vector3.ZERO,"CarrotTop")
	return root

static func foil(item: String) -> Node3D:
	var wrapped:=item.begins_with("Wrapped ")
	var root:=Node3D.new();root.name="SilverFoilMeal" if wrapped else "CookingFoil"
	var silver:=_clean_metal(Color(.88,.90,.92),.26)
	if wrapped:
		# A crumpled foil parcel with a crimped seam along the top.
		var parcel:=MESH.part(root,MESH.rock("foil_parcel",.13,false),silver,Vector3.ZERO,"FoilParcel")
		parcel.scale=Vector3(1.05,.42,.75)
		var seam:=PackedVector3Array()
		for index in 9:seam.append(Vector3(-.11+index*.0275,.042+sin(index*2.3)*.004,sin(index*1.7)*.006))
		MESH.part(root,MESH.tube("foil_crimp",seam,.007,5,40.0,2),silver,Vector3.ZERO,"CrimpedSeam")
	else:
		# A loose sheet torn off a roll, slightly crinkled.
		MESH.part(root,MESH.corrugated_sheet("foil_sheet",.27,.19,7.0,.004,.6),silver,Vector3.ZERO,"FoilSheet")
	return root

static func _tumbler(item: String) -> Node3D:
	var root:=Node3D.new();root.name="MetalTumbler"
	var metal:=StandardMaterial3D.new();metal.albedo_color=Color(.51,.55,.57);metal.metallic=.92;metal.roughness=.26;metal.cull_mode=BaseMaterial3D.CULL_DISABLED
	var cup:=CylinderMesh.new();cup.top_radius=.070;cup.bottom_radius=.054;cup.height=.19;cup.radial_segments=32;cup.cap_top=false
	var shell:=MeshInstance3D.new();shell.mesh=cup;shell.material_override=metal;root.add_child(shell)
	var rim:=TorusMesh.new();rim.inner_radius=.066;rim.outer_radius=.072;rim.rings=32;rim.ring_segments=8
	var lip:=MeshInstance3D.new();lip.name="RolledRim";lip.mesh=rim;lip.material_override=metal;lip.position.y=.095;root.add_child(lip)
	if item!="Tumbler":
		var liquid:=MeshInstance3D.new();liquid.name="DrinkingWater";var disc:=CylinderMesh.new();disc.top_radius=.063;disc.bottom_radius=.063;disc.height=.003;disc.radial_segments=32
		liquid.mesh=disc;liquid.position.y=.065
		var water:=StandardMaterial3D.new();water.albedo_color=Color(.15,.36,.43) if item=="Ocean Water Tumbler" else Color(.32,.56,.64);water.roughness=.16;liquid.material_override=water;root.add_child(liquid)
	return root

static func create_pan() -> Node3D:
	var root:=Node3D.new();root.name="CookingPan"
	var steel:=preload("res://scripts/object_materials.gd").make(3,Color(.18,.20,.19),.53,.65)
	if _pan_meshes.is_empty():
		var shell_mesh:=CylinderMesh.new();shell_mesh.top_radius=.27;shell_mesh.bottom_radius=.23;shell_mesh.height=.15;shell_mesh.radial_segments=24;shell_mesh.cap_top=false
		var bottom_mesh:=CylinderMesh.new();bottom_mesh.top_radius=.237;bottom_mesh.bottom_radius=.237;bottom_mesh.height=.012;bottom_mesh.radial_segments=24
		var rim_mesh:=TorusMesh.new();rim_mesh.inner_radius=.255;rim_mesh.outer_radius=.277;rim_mesh.rings=24;rim_mesh.ring_segments=8
		var handle_mesh:=TorusMesh.new();handle_mesh.inner_radius=.045;handle_mesh.outer_radius=.06;handle_mesh.rings=12;handle_mesh.ring_segments=6
		_pan_meshes={"shell":shell_mesh,"bottom":bottom_mesh,"rim":rim_mesh,"handle":handle_mesh}
	var shell: CylinderMesh=_pan_meshes.shell
	var pan:=MeshInstance3D.new();pan.mesh=shell;pan.material_override=steel;root.add_child(pan)
	var inner:=MeshInstance3D.new();var bottom: CylinderMesh=_pan_meshes.bottom
	inner.mesh=bottom;inner.position.y=-.055;inner.material_override=steel;root.add_child(inner)
	var rim: TorusMesh=_pan_meshes.rim
	var lip:=MeshInstance3D.new();lip.mesh=rim;lip.position.y=.075;lip.material_override=steel;root.add_child(lip)
	for side in [-1,1]:
		var handle:=MeshInstance3D.new();var grip: TorusMesh=_pan_meshes.handle
		handle.mesh=grip;handle.position=Vector3(side*.28,.025,0);handle.rotation.z=PI/2;handle.material_override=steel;root.add_child(handle)
	return root
