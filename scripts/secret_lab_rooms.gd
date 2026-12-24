extends Node3D
## The rooms of AEON's laboratory: entry corridor, server hall, workshop, store
## room and a round control room. Floor at y 0, the hatch ladder at z 0, the
## lab runs toward -Z. Each room is one merged mesh (painted surfaces and light
## strips) plus one mesh of blinking lamps, so the whole lab is a few draw
## calls. Walls are solid boxes; nothing here can be built on or broken.
const KIT := preload("res://scripts/machine_kit.gd")
const HOUSE := preload("res://scripts/house_piece.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
# Finishes of shaders/lab_surface.gdshader.
const PANEL := .1
const METAL := .3
const GRATE := .5
const MATTE := .7
const TILE := .9
const WHITE := Color(.70,.73,.76)
const STEEL := Color(.42,.45,.49)
const DARK := Color(.10,.115,.135)
const BLACK := Color(.035,.04,.048)
const HAZARD := Color(.85,.60,.08)
const CYAN := Color(.22,.90,1.0)
const AMBER := Color(1.0,.62,.14)
const SOFT := Color(.80,.90,.95)
const GREEN := Color(.25,1.0,.45)
const RED := Color(1.0,.18,.10)
const HALL := AABB(Vector3(-7,0,-24),Vector3(14,5.4,14))
const CONTROL := Vector3(0,0,-32.2)
const RADIUS := 8.0
const DOOR_WIDE := 3.0
const DOOR_HIGH := 3.0

class Thing extends StaticBody3D:
	## Something in the lab to look at and use.
	var caption := Callable()
	var action := Callable()
	func interaction_caption() -> String: return str(caption.call())
	func interact_survival(actor: Node3D) -> void: action.call(actor)

var doors: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var _kit: RefCounted
var _lamps: RefCounted
var _room: Node3D
var _solid: StaticBody3D

static var _surface: ShaderMaterial
static var _light: ShaderMaterial
static var _blink: ShaderMaterial

static func surface_material() -> ShaderMaterial:
	if _surface == null:
		_surface = ShaderMaterial.new()
		_surface.shader = preload("res://shaders/lab_surface.gdshader")
	return _surface
static func light_material(blinking: bool) -> ShaderMaterial:
	var made := _blink if blinking else _light
	if made == null:
		made = ShaderMaterial.new()
		made.shader = preload("res://shaders/lab_lights.gdshader")
		made.set_shader_parameter("blink",1.0 if blinking else 0.0)
		if blinking: _blink = made
		else: _light = made
	return made

# ------------------------------------------------------------------- building

func begin(label: String) -> Node3D:
	_room = Node3D.new()
	_room.name = label
	add_child(_room)
	_kit = KIT.new()
	_lamps = KIT.new()
	_solid = StaticBody3D.new()
	_solid.name = "Solid"
	_solid.set_meta("surface","metal")
	_room.add_child(_solid)
	return _room

func end() -> void:
	var mesh: ArrayMesh = _kit.finish("lab:"+str(_room.name))
	for index in mesh.get_surface_count():
		# Surface order follows what was added: painted first, lights second.
		var glowing := mesh.surface_get_material(index) == KIT.glow_material()
		mesh.surface_set_material(index,light_material(false) if glowing else surface_material())
	KIT.node(_room,mesh,Vector3.ZERO,"Shell")
	var lamps: ArrayMesh = _lamps.finish("lab:"+str(_room.name)+":lamps")
	if lamps.get_surface_count() > 0:
		lamps.surface_set_material(0,light_material(true))
		KIT.node(_room,lamps,Vector3.ZERO,"Lamps")

func box(size: Vector3,at: Vector3,color: Color,finish: float,turn := Vector3.ZERO,solid := false) -> void:
	_kit.box(size,at,color,finish,turn,.012)
	if solid: block(size,at,turn)

func block(size: Vector3,at: Vector3,turn := Vector3.ZERO) -> void:
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	shape.position = at
	shape.rotation = turn
	_solid.add_child(shape)

func strip(size: Vector3,at: Vector3,color: Color,turn := Vector3.ZERO) -> void:
	_kit.box(size,at,color,1.0,turn,0.0,1.0,true)

func lamp(size: Vector3,at: Vector3,color: Color,turn := Vector3.ZERO) -> void:
	_lamps.box(size,at,color,rng.randf(),turn,0.0,1.0,true)

func rod(from: Vector3,to: Vector3,radius: float,color: Color,finish := METAL) -> void:
	_kit.rod(from,to,radius,color,finish,-1.0,8)

func omni(at: Vector3,color: Color,energy: float,reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = .8
	light.distance_fade_enabled = true
	light.distance_fade_begin = 30.0
	light.distance_fade_length = 8.0
	_room.add_child(light)
	return light

## A thing that answers USE. `size` is its collider; the looks are the room's.
func thing(label: String,at: Vector3,size: Vector3,caption: Callable,action: Callable) -> Thing:
	var body := Thing.new()
	body.name = label
	body.position = at
	body.caption = caption
	body.action = action
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	body.add_child(shape)
	_room.add_child(body)
	return body

func sign_text(text: String,at: Vector3,yaw: float,size := 44,tint := CYAN) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = .004
	label.modulate = tint
	label.outline_size = 6
	label.position = at
	label.rotation.y = yaw
	label.visibility_range_end = 30.0
	_room.add_child(label)
	return label

## Floor and ceiling of a rectangular room.
func slabs(x0: float,x1: float,z0: float,z1: float,high: float,finish: float,color: Color) -> void:
	var wide := x1-x0
	var deep := z1-z0
	var mid := Vector3((x0+x1)*.5,0,(z0+z1)*.5)
	box(Vector3(wide,.3,deep),mid+Vector3.DOWN*.15,color,finish,Vector3.ZERO,true)
	box(Vector3(wide,.3,deep),mid+Vector3.UP*(high+.15),Color(.30,.33,.37),PANEL,Vector3.ZERO,true)

## A wall along X or Z. `gaps` are doorway centres along that axis; `inward`
## names the sides (+1/-1) that are seen, so only those get trim and lights.
func wall(from: Vector2,to: Vector2,high: float,inward: Array,glow: Color,gaps: Array = []) -> void:
	var along_x := absf(to.x-from.x) > absf(to.y-from.y)
	var start := from.x if along_x else from.y
	var stop := to.x if along_x else to.y
	var side := from.y if along_x else from.x
	if start > stop:
		var held := start
		start = stop
		stop = held
	var cuts := gaps.duplicate()
	cuts.sort()
	var edge := start
	for gap in cuts+[stop+DOOR_WIDE*.5]:
		var finish: float = minf(stop,float(gap)-DOOR_WIDE*.5)
		if finish > edge+.01: _run(along_x,edge,finish,side,0.0,high,inward,glow,true)
		edge = float(gap)+DOOR_WIDE*.5
	for gap in cuts:
		if high > DOOR_HIGH: _run(along_x,float(gap)-DOOR_WIDE*.5,float(gap)+DOOR_WIDE*.5,side,DOOR_HIGH,high,inward,glow,false)

func _run(along_x: bool,a: float,b: float,side: float,low: float,high: float,inward: Array,glow: Color,trim: bool) -> void:
	var length := b-a
	var mid := (a+b)*.5
	var place := func(u: float,y: float,v: float) -> Vector3: return Vector3(u,y,side+v) if along_x else Vector3(side+v,y,u)
	var size := func(u: float,y: float,v: float) -> Vector3: return Vector3(u,y,v) if along_x else Vector3(v,y,u)
	box(size.call(length,high-low,.4),place.call(mid,(low+high)*.5,0),WHITE,PANEL,Vector3.ZERO,true)
	for way: float in inward:
		if trim:
			box(size.call(length,.22,.05),place.call(mid,.11,way*.215),DARK,METAL)
			box(size.call(length,.10,.06),place.call(mid,1.0,way*.215),STEEL,METAL)
			strip(size.call(length-.1,.025,.02),place.call(mid,.24,way*.235),glow*.75)
		if high >= 3.2:
			box(size.call(length,.16,.09),place.call(mid,2.98 if not trim else 2.72,way*.23),DARK,METAL)
			strip(size.call(length-.1,.055,.03),place.call(mid,2.90 if not trim else 2.64,way*.245),glow)
		box(size.call(length,.24,.10),place.call(mid,high-.12,way*.23),STEEL,METAL)
		# Ribs every couple of metres break up the long faces.
		var ribs := int(length/2.4)
		for index in ribs+1:
			var u := lerpf(a+.12,b-.12,float(index)/maxf(1.0,ribs))
			box(size.call(.16,high-low-.02,.07),place.call(u,(low+high)*.5,way*.225),STEEL,METAL)

## A doorway frame with two leaves that slide into the wall.
func door(at: Vector3,yaw: float,front: String,back: String) -> void:
	var frame := Basis(Vector3.UP,yaw)
	var turn := Vector3(0,yaw,0)
	for way in [-1.0,1.0]:
		box(Vector3(.18,DOOR_HIGH,.56),at+frame*Vector3(way*(DOOR_WIDE*.5+.06),DOOR_HIGH*.5,0),DARK,METAL,turn)
		for face in [-1.0,1.0]:
			strip(Vector3(.035,DOOR_HIGH-.3,.02),at+frame*Vector3(way*(DOOR_WIDE*.5+.06),DOOR_HIGH*.5,face*.29),CYAN,turn)
	box(Vector3(DOOR_WIDE+.3,.2,.56),at+Vector3.UP*(DOOR_HIGH+.02),DARK,METAL,turn)
	for face in [-1.0,1.0]: sign_text(front if face>0 else back,at+frame*Vector3(0,DOOR_HIGH+.02,face*.30),yaw+(0.0 if face>0 else PI),34)
	var body := StaticBody3D.new()
	body.name = "Door%d"%doors.size()
	body.position = at
	body.rotation.y = yaw
	body.set_meta("surface","metal")
	_room.add_child(body)
	var leaves: Array[Node3D] = []
	var made: Array = []
	for part in [[Vector3(DOOR_WIDE*.5,DOOR_HIGH,.12),Vector3.ZERO,STEEL,METAL],[Vector3(DOOR_WIDE*.5-.3,.5,.14),Vector3(0,.35,0),DARK,METAL],
			[Vector3(.10,DOOR_HIGH-.4,.135),Vector3(0,0,0),DARK,MATTE],[Vector3(DOOR_WIDE*.5-.34,.05,.15),Vector3(0,-.15,0),HAZARD,MATTE]]:
		made.append([part[0],part[1],part[2],part[3]])
	var mesh := HOUSE.merged("lab_door",made).duplicate() as ArrayMesh
	for index in mesh.get_surface_count(): mesh.surface_set_material(index,surface_material())
	for way in [-1.0,1.0]:
		var leaf := Node3D.new()
		leaf.position = Vector3(way*DOOR_WIDE*.25,DOOR_HIGH*.5,0)
		body.add_child(leaf)
		KIT.node(leaf,mesh,Vector3.ZERO,"Leaf")
		leaves.append(leaf)
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = Vector3(DOOR_WIDE,DOOR_HIGH,.14)
	shape.shape = form
	shape.position.y = DOOR_HIGH*.5
	body.add_child(shape)
	doors.append({"at":at,"shape":shape,"leaves":leaves,"open":false})

## Slides the doors for someone standing near. Returns true if one just opened.
func work_doors(local: Vector3) -> bool:
	var opened := false
	for door_entry in doors:
		var near := Vector2(local.x-door_entry.at.x,local.z-door_entry.at.z).length() < 3.2
		if near == door_entry.open: continue
		door_entry.open = near
		opened = opened or near
		(door_entry.shape as CollisionShape3D).set_deferred("disabled",near)
		for index in 2:
			var way := -1.0 if index == 0 else 1.0
			create_tween().tween_property(door_entry.leaves[index],"position:x",way*DOOR_WIDE*(.74 if near else .25),.45).set_trans(Tween.TRANS_SINE)
	return opened

# ---------------------------------------------------------------------- rooms

func entry() -> void:
	begin("Entry")
	slabs(-2,2,-10,0,3.4,GRATE,STEEL)
	wall(Vector2(-2,0),Vector2(-2,-9.8),3.4,[1.0],CYAN)
	wall(Vector2(2,0),Vector2(2,-9.8),3.4,[-1.0],CYAN)
	wall(Vector2(-2.2,.2),Vector2(2.2,.2),3.4,[-1.0],AMBER)
	# The ladder up to the hatch.
	for side in [-.32,.32]: rod(Vector3(side,0,-.22),Vector3(side,3.4,-.22),.035,HAZARD)
	for rung in 11: rod(Vector3(-.32,.25+rung*.29,-.22),Vector3(.32,.25+rung*.29,-.22),.022,STEEL)
	box(Vector3(1.2,.05,1.0),Vector3(0,3.38,-.55),BLACK,MATTE)
	for z in [-2.5,-5.0,-7.5]:
		box(Vector3(3.6,.16,.22),Vector3(0,3.30,z),DARK,METAL)
		strip(Vector3(1.4,.03,.10),Vector3(0,3.21,z),SOFT)
	for x in [-1.75,-1.55]: rod(Vector3(x,3.05,-.2),Vector3(x,3.05,-9.8),.045,BLACK,MATTE)
	rod(Vector3(1.7,3.08,-.2),Vector3(1.7,3.08,-9.8),.09,STEEL)
	sign_text("AEON SYSTEMS\nSITE 7",Vector3(-1.72,1.9,-4.2),PI*.5,56)
	omni(Vector3(0,2.7,-2.6),SOFT,1.3,6.0)
	omni(Vector3(0,2.7,-7.4),CYAN,1.1,6.0)
	end()

func hall() -> void:
	begin("Hall")
	var high: float = HALL.size.y
	slabs(-7,7,-24,-10,high,TILE,Color(.16,.185,.215))
	# A grated walkway down the middle.
	box(Vector3(2.6,.02,13.6),Vector3(0,.008,-17),STEEL,GRATE)
	for x in [-1.34,1.34]: strip(Vector3(.05,.012,13.4),Vector3(x,.018,-17),CYAN*.8)
	wall(Vector2(-7,-10),Vector2(7,-10),high,[-1.0,1.0],CYAN,[0.0])
	wall(Vector2(-7,-24),Vector2(7,-24),high,[1.0],CYAN,[0.0])
	wall(Vector2(-7,-10.2),Vector2(-7,-23.8),high,[1.0,-1.0],CYAN,[-17.0])
	wall(Vector2(7,-10.2),Vector2(7,-23.8),high,[-1.0,1.0],CYAN,[-17.0])
	# Two rows of server racks with a gap in front of the side doors.
	for side: float in [-1.0,1.0]:
		for z: float in [-12.6,-13.95,-20.05,-21.4]:
			_rack(Vector3(side*3.5,0,z),-side)
		# Cable tray over each row and drops into the racks.
		box(Vector3(.6,.07,13.6),Vector3(side*3.5,3.75,-17),DARK,METAL)
		for z in [-11.0,-13.4,-15.8,-18.2,-20.6,-23.0]: rod(Vector3(side*3.5,3.78,z),Vector3(side*3.5,high,z),.02,STEEL)
		for x in [-.18,.0,.17]: rod(Vector3(side*3.5+x,3.84,-10.2),Vector3(side*3.5+x,3.84,-23.8),.04,BLACK,MATTE)
		for z in [-12.6,-13.95,-20.05,-21.4]:
			rod(Vector3(side*3.55,2.3,z),Vector3(side*3.55,3.75,z),.04,BLACK,MATTE)
		rod(Vector3(side*6.6,4.4,-10.2),Vector3(side*6.6,4.4,-23.8),.16,STEEL)
		rod(Vector3(side*6.65,3.9,-10.2),Vector3(side*6.65,3.9,-23.8),.07,AMBER*.6)
	for z in [-12.5,-17.0,-21.5]:
		box(Vector3(13.6,.28,.35),Vector3(0,high-.14,z),DARK,METAL)
		for x in [-4.6,0.0,4.6]: strip(Vector3(1.7,.03,.20),Vector3(x,high-.29,z),SOFT)
	sign_text("CONTROL ROOM",Vector3(0,4.2,-23.75),0.0,72)
	omni(Vector3(0,3.6,-12.6),SOFT,1.3,8.5)
	omni(Vector3(0,3.6,-21.4),SOFT,1.2,8.5)
	omni(Vector3(-5.2,2.6,-17),CYAN,1.0,7.0)
	omni(Vector3(5.2,2.6,-17),CYAN,1.0,7.0)
	door(Vector3(0,0,-10),0.0,"SERVER HALL","EXIT")
	door(Vector3(-7,0,-17),PI*.5,"WORKSHOP","SERVER HALL")
	door(Vector3(7,0,-17),PI*.5,"SERVER HALL","STORE")
	door(Vector3(0,0,-24),0.0,"CONTROL","SERVER HALL")
	end()

## One server rack; `face` is the X side its front looks to.
func _rack(at: Vector3,face: float) -> void:
	box(Vector3(1.0,2.3,1.2),at+Vector3(0,1.15,0),DARK,METAL,Vector3.ZERO,true)
	box(Vector3(.04,2.12,1.06),at+Vector3(face*.505,1.16,0),BLACK,MATTE)
	for unit in 9:
		var y := .28+unit*.22
		box(Vector3(.03,.17,.96),at+Vector3(face*.525,y,0),Color(.16,.18,.21),METAL)
		for led in 4:
			lamp(Vector3(.02,.028,.05),at+Vector3(face*.546,y+.03,-.38+led*.085),GREEN if rng.randf()<.55 else CYAN if rng.randf()<.75 else AMBER)
		lamp(Vector3(.02,.022,.30),at+Vector3(face*.546,y-.035,.24),CYAN*.8)
	for z in [-.57,.57]: strip(Vector3(.02,2.1,.02),at+Vector3(face*.53,1.16,z),CYAN*.7)
	box(Vector3(1.06,.06,1.26),at+Vector3(0,2.33,0),STEEL,METAL)

func workshop() -> void:
	begin("Workshop")
	var high := 4.6
	slabs(-18,-7,-23,-11,high,TILE,Color(.20,.20,.21))
	wall(Vector2(-18,-10.8),Vector2(-18,-23.2),high,[1.0],AMBER)
	wall(Vector2(-18,-23),Vector2(-7.2,-23),high,[1.0],AMBER)
	wall(Vector2(-18,-11),Vector2(-7.2,-11),high,[-1.0],AMBER)
	# Gantry: two posts, a beam, chains that hold the half-built machine.
	var work := Vector3(-13,0,-17)
	box(Vector3(3.4,.14,3.4),work+Vector3(0,.07,0),DARK,METAL,Vector3.ZERO,true)
	for side in [-1.0,1.0]:
		for edge in [-1.0,1.0]: strip(Vector3(.45,.012,.14),work+Vector3(side*1.15+edge*.3,.146,side*edge*1.5),AMBER)
		box(Vector3(.26,3.8,.26),work+Vector3(0,1.9,side*1.9),HAZARD,MATTE,Vector3.ZERO,true)
		box(Vector3(.6,.1,.6),work+Vector3(0,.05,side*1.9),DARK,METAL)
	box(Vector3(.3,.3,4.2),work+Vector3(0,3.75,0),HAZARD,MATTE)
	box(Vector3(.45,.22,.4),work+Vector3(0,3.5,0),DARK,METAL)
	for z in [-.45,.45]: rod(work+Vector3(0,3.45,z*.4),work+Vector3(0,2.0,z),.022,STEEL)
	block(Vector3(1.6,2.4,1.6),work+Vector3(0,1.2,0))
	# A welding arm reaching toward it.
	var base := work+Vector3(1.7,.1,1.0)
	_kit.ball(.22,base+Vector3(0,.55,0),DARK,METAL)
	rod(base,base+Vector3(0,.55,0),.13,STEEL)
	rod(base+Vector3(0,.55,0),base+Vector3(-.35,1.75,-.15),.08,HAZARD,MATTE)
	_kit.ball(.12,base+Vector3(-.35,1.75,-.15),DARK,METAL)
	rod(base+Vector3(-.35,1.75,-.15),work+Vector3(.55,1.45,.45),.05,HAZARD,MATTE)
	lamp(Vector3(.09,.09,.09),work+Vector3(.52,1.44,.43),Color(.8,.95,1.0))
	var frame: Node3D = preload("res://scripts/robot_visual.gd").create("Stalker")
	frame.name = "HalfBuiltRobot"
	frame.position = work+Vector3(0,.55,0)
	frame.rotation.y = -PI*.5
	_room.add_child(frame)
	for index in [1,2]:
		var leg := frame.get_node_or_null("Body/Leg%d"%index)
		if leg != null: leg.visible = false
	# Legs waiting on the floor, a bench, tools and shelves.
	for leg in 3:
		var at := Vector3(-10.0+leg*.5,.09,-21.8)
		rod(at,at+Vector3(-.2,.0,.9),.07,STEEL)
		_kit.ball(.11,at,DARK,METAL)
	_bench(Vector3(-15.2,0,-22.3),2.6,0.0)
	_bench(Vector3(-17.3,0,-17.0),3.2,PI*.5)
	for index in 6:
		box(Vector3(.05,.45+rng.randf()*.3,.10),Vector3(-17.76,1.75,-18.2+index*.42),STEEL if index%2 else AMBER*.5,METAL)
	box(Vector3(.06,1.0,3.0),Vector3(-17.79,1.75,-17.2),DARK,MATTE)
	for index in 3:
		box(Vector3(.9,.62,.7),Vector3(-8.0,.31,-12.0-index*.85),STEEL,METAL,Vector3.ZERO,true)
		strip(Vector3(.015,.05,.5),Vector3(-8.46,.45,-12.0-index*.85),AMBER)
	for z in [-13.5,-17.0,-20.5]:
		box(Vector3(10.6,.22,.3),Vector3(-12.6,high-.11,z),DARK,METAL)
		for x in [-15.3,-10.0]: strip(Vector3(1.6,.03,.18),Vector3(x,high-.23,z),Color(1.0,.88,.66))
	sign_text("ASSEMBLY BAY 2",Vector3(-17.75,3.5,-17),PI*.5,64,AMBER)
	omni(Vector3(-11.6,3.3,-15.0),Color(1.0,.86,.62),1.5,8.0)
	omni(Vector3(-15.2,3.0,-20.2),Color(1.0,.78,.48),1.2,7.0)
	omni(Vector3(-13.2,1.9,-15.0),SOFT,.7,4.0)
	end()

func _bench(at: Vector3,length: float,yaw: float) -> void:
	var turn := Basis(Vector3.UP,yaw)
	var angle := Vector3(0,yaw,0)
	box(Vector3(length,.08,.8),at+Vector3(0,.9,0),STEEL,METAL,angle)
	block(Vector3(length,.94,.8),at+Vector3(0,.47,0),angle)
	box(Vector3(length-.15,.05,.7),at+Vector3(0,.3,0),DARK,METAL,angle)
	for x in [-1.0,1.0]:
		for z in [-.32,.32]: box(Vector3(.07,.9,.07),at+turn*Vector3(x*(length*.5-.08),.45,z),DARK,METAL,angle)
	for index in 5:
		var spot := at+turn*Vector3((index-2)*length*.17,.99,rng.randf_range(-.2,.2))
		box(Vector3(.16+rng.randf()*.14,.10,.14),spot,DARK if index%2 else STEEL,METAL,Vector3(0,yaw+rng.randf(),0))

func store() -> void:
	begin("Store")
	var high := 3.6
	slabs(7,15,-21,-13,high,TILE,Color(.19,.21,.23))
	wall(Vector2(15,-12.8),Vector2(15,-21.2),high,[-1.0],CYAN)
	wall(Vector2(7.2,-21),Vector2(15,-21),high,[1.0],CYAN)
	wall(Vector2(7.2,-13),Vector2(15,-13),high,[-1.0],CYAN)
	for side: float in [-20.5,-13.5]:
		for level in 3:
			box(Vector3(6.6,.05,.6),Vector3(10.9,.45+level*.75,side),STEEL,METAL)
			for index in 7:
				if rng.randf()<.25: continue
				var width := rng.randf_range(.4,.7)
				var tall := rng.randf_range(.25,.5)
				var colour: Color = [WHITE*.8,STEEL,DARK*1.6,Color(.32,.42,.36)][rng.randi()%4]
				box(Vector3(width,tall,.45),Vector3(8.2+index*.9,.48+level*.75+tall*.5,side),colour,MATTE)
				lamp(Vector3(.05,.03,.012),Vector3(8.2+index*.9,.55+level*.75,side+(.232 if side < -17 else -.232)),GREEN)
		for x in [7.65,9.85,12.05,14.15]: box(Vector3(.08,2.3,.62),Vector3(x,1.15,side),DARK,METAL)
		block(Vector3(6.6,2.3,.62),Vector3(10.9,1.15,side))
	for x in [9.4,12.8]:
		box(Vector3(.25,.14,7.6),Vector3(x,high-.07,-17),DARK,METAL)
		strip(Vector3(.14,.03,4.6),Vector3(x,high-.15,-17),SOFT)
	sign_text("STORES",Vector3(14.75,3.15,-17),-PI*.5,64)
	omni(Vector3(11.4,2.6,-17),SOFT,1.6,7.5)
	end()

func control() -> void:
	begin("Control")
	var high := 5.0
	var centre := CONTROL
	# Round floor and ceiling; a square collider under them is enough.
	_kit.lathe(PackedVector2Array([Vector2(0,-.02),Vector2(RADIUS+.2,-.02),Vector2(RADIUS+.2,.0),Vector2(0,.0)]),centre,Color(.15,.175,.21),TILE,Vector3.ZERO,48)
	_kit.lathe(PackedVector2Array([Vector2(0,high),Vector2(RADIUS+.2,high),Vector2(RADIUS+.2,high+.3),Vector2(0,high+.3)]),centre,Color(.22,.25,.29),PANEL,Vector3.ZERO,48)
	block(Vector3(16.4,.3,16.4),centre+Vector3(0,-.15,0))
	block(Vector3(16.4,.3,16.4),centre+Vector3(0,high+.15,0))
	# The short neck from the hall door into the round wall.
	box(Vector3(3.4,.3,.6),Vector3(0,-.156,-24.4),DARK,METAL,Vector3.ZERO,true)
	for side in [-1.0,1.0]: box(Vector3(.4,DOOR_HIGH+.2,.7),Vector3(side*1.72,DOOR_HIGH*.5,-24.45),WHITE,PANEL,Vector3.ZERO,true)
	box(Vector3(3.6,.4,.7),Vector3(0,DOOR_HIGH+.3,-24.45),WHITE,PANEL,Vector3.ZERO,true)
	var parts := 36
	var wide := TAU*RADIUS/parts+.08
	for index in parts:
		var angle := (index+.5)*TAU/parts
		var out := Vector3(sin(angle),0,cos(angle))
		var at := centre+out*(RADIUS+.2)
		var turn := Vector3(0,angle,0)
		var doorway := out.z > 0.0 and absf(out.x*RADIUS) < 1.7
		if doorway:
			box(Vector3(wide,high-DOOR_HIGH-.2,.4),at+Vector3(0,(high+DOOR_HIGH+.2)*.5,0),WHITE,PANEL,turn,true)
			continue
		box(Vector3(wide,high,.4),at+Vector3(0,high*.5,0),WHITE*.72,PANEL,turn,true)
		var near := centre+out*(RADIUS-.03)
		box(Vector3(wide,.3,.06),near+Vector3(0,.15,0),DARK,METAL,turn)
		strip(Vector3(wide-.05,.035,.02),centre+out*(RADIUS-.08)+Vector3(0,.33,0),CYAN,turn)
		box(Vector3(wide,.2,.14),near+Vector3(0,high-.6,0),DARK,METAL,turn)
		strip(Vector3(wide-.05,.07,.03),centre+out*(RADIUS-.12)+Vector3(0,high-.68,0),AMBER if out.z > -.3 else CYAN,turn)
		if index%3==0: box(Vector3(.14,high,.12),near+Vector3(0,high*.5,0),STEEL,METAL,turn)
	# Ring light over the globe.
	_kit.ring(2.4,.16,centre+Vector3(0,high-.12,0),DARK,METAL,Vector3.ZERO,40)
	_kit.ring(2.4,.07,centre+Vector3(0,high-.27,0),CYAN,1.0,Vector3.ZERO,40,true,.05)
	_kit.ring(5.6,.06,centre+Vector3(0,high-.05,0),SOFT,1.0,Vector3.ZERO,48,true,.08)
	# Globe pedestal.
	_kit.lathe(PackedVector2Array([Vector2(0,0),Vector2(1.15,0),Vector2(1.1,.12),Vector2(.62,.2),Vector2(.52,.72),Vector2(.95,.86),Vector2(.95,.95),Vector2(0,.95)]),centre,STEEL,METAL,Vector3.ZERO,32)
	_kit.ring(.8,.05,centre+Vector3(0,.965,0),CYAN,1.0,Vector3.ZERO,32,true,.03)
	_kit.ring(1.22,.035,centre+Vector3(0,.02,0),CYAN,1.0,Vector3.ZERO,32,true,.02)
	block(Vector3(1.7,1.0,1.7),centre+Vector3(0,.5,0))
	var globe := MeshInstance3D.new()
	globe.name = "HoloGlobe"
	var ball := SphereMesh.new()
	ball.radius = .85
	ball.height = 1.7
	ball.radial_segments = 48
	ball.rings = 24
	globe.mesh = ball
	var holo := ShaderMaterial.new()
	holo.shader = preload("res://shaders/lab_globe.gdshader")
	globe.material_override = holo
	globe.position = centre+Vector3(0,2.05,0)
	globe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_room.add_child(globe)
	_screen(centre)
	# Operator desks either side of the main console.
	for side in [-1.0,1.0]:
		for step in [0,1]:
			var angle: float = PI+side*(.62+step*.40)
			var out := Vector3(sin(angle),0,cos(angle))
			var at := centre+out*5.3
			var turn := Vector3(0,angle,0)
			box(Vector3(1.7,.08,.8),at+Vector3(0,.9,0),WHITE,PANEL,turn)
			box(Vector3(1.5,.86,.12),at+out*.2+Vector3(0,.45,0),DARK,METAL,turn)
			block(Vector3(1.7,.95,.8),at+Vector3(0,.47,0),turn)
			strip(Vector3(1.4,.025,.02),at-out*.41+Vector3(0,.9,0),CYAN,turn)
			for key in 7: lamp(Vector3(.10,.015,.07),at-out*.15+Basis(Vector3.UP,angle)*Vector3(-.55+key*.18,.95,0),CYAN if key%3 else AMBER,turn)
			box(Vector3(.9,.5,.05),at+out*.28+Vector3(0,1.3,0),BLACK,MATTE,turn)
			for line in 4: strip(Vector3(.3+rng.randf()*.45,.035,.01),at+out*.245+Vector3(0,1.14+line*.1,0),CYAN*.65,turn)
	for x in [-.9,.9]: rod(Vector3(x,.03,-33.4),Vector3(x*2.6,.03,-38.5),.05,BLACK,MATTE)
	sign_text("CONTROL",centre+Vector3(0,4.55,-7.5),0.0,80)
	omni(centre+Vector3(0,3.6,2.6),SOFT,1.2,9.0)
	omni(centre+Vector3(0,3.4,-4.4),CYAN,1.3,8.0)
	omni(centre+Vector3(-5,2.8,0),Color(1.0,.82,.6),.7,6.0)
	omni(centre+Vector3(5,2.8,0),Color(1.0,.82,.6),.7,6.0)
	end()

## The curved screen wall behind the console.
func _screen(centre: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := 28
	var spread := 1.25
	var reach := RADIUS-.22
	for index in parts:
		var corners := []
		for step in [index,index+1]:
			var angle := PI+lerpf(-spread,spread,float(step)/parts)
			var out := Vector3(sin(angle),0,cos(angle))
			var u := float(step)/parts
			corners.append([centre+out*reach+Vector3.UP*3.85,Vector2(1.0-u,0),-out])
			corners.append([centre+out*reach+Vector3.UP*1.15,Vector2(1.0-u,1),-out])
		for pick in [0,2,1,1,2,3]:
			st.set_uv(corners[pick][1])
			st.set_normal(corners[pick][2])
			st.add_vertex(corners[pick][0])
		for side in [0,1]:
			var a: Vector3 = corners[side][0]
			var b: Vector3 = corners[2+side][0]
			_kit.rod(a.lerp(centre+Vector3(0,a.y,0),.008),b.lerp(centre+Vector3(0,b.y,0),.008),.07,DARK,METAL,-1.0,6)
	var screen := MeshInstance3D.new()
	screen.name = "ScreenWall"
	screen.mesh = st.commit()
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/lab_screen.gdshader")
	screen.material_override = look
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_room.add_child(screen)
