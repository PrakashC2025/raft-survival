extends RefCounted
## Open clinker rowboat: two skins of planking, painted rail, ribs, floorboards,
## benches, rope, iron oarlocks and cleats, and two working oars.
## The sea is cut away inside the hull by shaders/main.gdshader, which repeats
## hull_half_width(): keep HULL_* and both formulas in step.
const ART:=preload("res://scripts/machine_visual.gd")
const MAT:=preload("res://scripts/object_materials.gd")
const DETAIL:=preload("res://scripts/hunting_visual.gd")
const PLANKS:=preload("res://shaders/rowboat_planks.gdshader")
static var _scene: PackedScene
const ASSEMBLY_PARTS := ["Hull","Interior","Seats","Oars"]
const ASSEMBLY_TASKS := ["Shape and seal the hull","Fit floorboards and ribs","Fasten the seats","Fit oars and launch fittings"]

const HULL_LENGTH:=3.6
const HULL_BOTTOM:=-.23
const HULL_DEPTH:=.66
const HULL_BEAM:=.74
const SKIN:=.035          # planking thickness between the outer and inner faces
const FLOOR_Y:=-.10       # top of the floorboards
const SEAT_Y:=.33         # top of the benches
const OAR_X:=.732
const OAR_Y:=.53
const OAR_Z:=.16
const GRIP:=.45           # handle end, inboard of each oarlock
const BLADE:=Vector3(1.36,-.42,.30)

const PLANK:=0.0
const PAINT:=.25
const RAIL:=.5
const OAK:=.75
const ROPE:=1.0

static func assemble(root: Node3D, progress: float) -> void:
	for index in ASSEMBLY_PARTS.size():
		var part := root.get_node_or_null(ASSEMBLY_PARTS[index]) as Node3D
		if part == null:continue
		if not part.has_meta("assembly_rest"):part.set_meta("assembly_rest",part.position)
		var phase := clampf(progress*4.0-float(index),0.0,1.0)
		part.visible = progress*4.0 >= float(index)
		var rest: Vector3 = part.get_meta("assembly_rest")
		part.position = rest + Vector3(0,0.42,0)*(1.0-smoothstep(0.0,0.85,phase))

static func keel_lift(t: float) -> float:return pow(absf(t-.5)*2,3)*.14

## Half width of the outer planking at length fraction t (0 bow) and height 0..1.
static func hull_half_width(t: float,height: float) -> float:
	return maxf(.025,pow(maxf(0,sin(t*PI)),.65)*HULL_BEAM)*lerpf(.45,1,pow(clampf(height,0,1),.75))

static func _point(t: float,height: float,side: int,offset: float=0.0) -> Vector3:
	return Vector3(side*maxf(.004,hull_half_width(t,height)+offset),HULL_BOTTOM+HULL_DEPTH*height+keel_lift(t),(t-.5)*HULL_LENGTH)

static func _inner_half(z: float,y: float) -> float:
	var t:=z/HULL_LENGTH+.5
	return maxf(0,hull_half_width(t,(y-HULL_BOTTOM-keel_lift(t))/HULL_DEPTH)-SKIN)

static func material() -> ShaderMaterial:
	if _wood==null:
		_wood=ShaderMaterial.new();_wood.shader=PLANKS
		_wood.set_shader_parameter("timber",preload("res://textures/construction/timber_photographic_atlas.png"))
		_wood.set_shader_parameter("grain_normal",preload("res://textures/boat/wood_normal.jpg"))
		_wood.set_shader_parameter("grain_rough",preload("res://textures/boat/wood_roughness.jpg"))
	return _wood
static var _wood: ShaderMaterial

# ---------------------------------------------------------------- mesh building
static func _begin() -> SurfaceTool:
	var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES);return surface

## One corner: [position, normal, uv metres, plank count, shade]
static func _triangle(surface: SurfaceTool,kind: float,seed_value: float,corners: Array) -> void:
	var a: Vector3=corners[0][0];var b: Vector3=corners[1][0];var c: Vector3=corners[2][0]
	var face:=(b-a).cross(c-a)
	if face.length_squared()<1e-12:return
	# Front faces wind clockwise, so their cross product points into the hull.
	var order:=[0,1,2] if face.dot(corners[0][1]+corners[1][1]+corners[2][1])<0 else [0,2,1]
	for index in order:
		var corner: Array=corners[index]
		surface.set_color(Color(kind,seed_value,corner[4]))
		surface.set_normal((corner[1] as Vector3).normalized());surface.set_uv(corner[2]);surface.set_uv2(Vector2(corner[3],0))
		surface.add_vertex(corner[0])

static func _quad(surface: SurfaceTool,kind: float,seed_value: float,a: Array,b: Array,c: Array,d: Array) -> void:
	_triangle(surface,kind,seed_value,[a,b,c]);_triangle(surface,kind,seed_value,[a,c,d])

static func _finish(group: Node3D,surface: SurfaceTool,label: String) -> void:
	surface.generate_tangents()
	ART.part(group,surface.commit(),Vector3.ZERO,material(),label)

## Sweeps a closed profile (right, up offsets) along a path. `smooth` rounds it.
static func _sweep(surface: SurfaceTool,path: Array,profile: PackedVector2Array,kind: float,seed_value: float,smooth: bool=false,shade: float=1.0,up_hint: Vector3=Vector3.UP) -> void:
	var rings: Array=[];var distance:=0.0
	for index in path.size():
		var tangent: Vector3=(path[mini(index+1,path.size()-1)]-path[maxi(0,index-1)]).normalized()
		var hint:=up_hint if absf(tangent.dot(up_hint))<.95 else Vector3.BACK
		var right:=tangent.cross(hint).normalized();var up:=right.cross(tangent).normalized()
		if index>0:distance+=(path[index]-path[index-1] as Vector3).length()
		var ring: Array=[]
		for corner in profile:ring.append(path[index]+right*corner.x+up*corner.y)
		rings.append({"points":ring,"at":distance,"right":right,"up":up,"tangent":tangent,"centre":path[index]})
	var around:=0.0
	var sides:=profile.size()
	for side in sides:
		var next:=(side+1)%sides
		var length:=profile[side].distance_to(profile[next])
		for index in path.size()-1:
			var one: Dictionary=rings[index];var two: Dictionary=rings[index+1]
			var corners: Array=[]
			for pair in [[one,side,around],[two,side,around],[two,next,around+length],[one,next,around+length]]:
				var ring: Dictionary=pair[0];var at: Vector3=ring.points[pair[1]]
				var normal: Vector3
				if smooth:normal=at-ring.centre
				else:
					var middle:=(profile[side]+profile[next])*.5
					var edge:=(profile[next]-profile[side]).orthogonal()
					if edge.dot(middle)<0:edge=-edge
					normal=ring.right*edge.x+ring.up*edge.y
				corners.append([at,normal,Vector2(ring.at,pair[2]),0.0,shade])
			_quad(surface,kind,seed_value,corners[0],corners[1],corners[2],corners[3])
		around+=length
	for end in [0,path.size()-1]:
		var ring: Dictionary=rings[end]
		var normal: Vector3=ring.tangent*(-1.0 if end==0 else 1.0)
		for side in range(1,sides-1):
			var corners: Array=[]
			for index in [0,side,side+1]:corners.append([ring.points[index],normal,profile[index],0.0,shade])
			_triangle(surface,kind,seed_value,corners)

static func _rect(width: float,height: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-width,-height)*.5,Vector2(width,-height)*.5,Vector2(width,height)*.5,Vector2(-width,height)*.5])

static func _round(radius: float,sides: int) -> PackedVector2Array:
	var result:=PackedVector2Array()
	for side in sides:result.append(Vector2.from_angle(side*TAU/sides)*radius)
	return result

# ------------------------------------------------------------------------ parts
static func _hull(group: Node3D) -> void:
	var surface:=_begin();const SECTIONS:=20;const STRAKES:=6;const LAP:=.013
	for section in SECTIONS:
		var a:=float(section)/SECTIONS;var b:=float(section+1)/SECTIONS
		var along_a:=a*3.9;var along_b:=b*3.9
		for side in [-1,1]:
			var outward:=Vector3(side,-.45,0)
			for strake in STRAKES:
				var low:=float(strake)/STRAKES;var high:=float(strake+1)/STRAKES
				var seed_value:=fposmod(strake*.37+(0.19 if side>0 else 0.0),1.0)
				# Outer clinker plank: its lower edge stands proud of the one below.
				var p:=_point(a,low,side,LAP);var q:=_point(b,low,side,LAP);var r:=_point(b,high,side);var s:=_point(a,high,side)
				var normal:=(q-p).cross(s-p)
				if normal.dot(outward)<0:normal=-normal
				_quad(surface,PAINT,seed_value,[p,normal,Vector2(along_a,0),strake+.02,1.0],[q,normal,Vector2(along_b,0),strake+.02,1.0],
					[r,normal,Vector2(along_b,.125),strake+.98,1.0],[s,normal,Vector2(along_a,.125),strake+.98,1.0])
				# The ledge under that edge casts the shadow line between planks.
				var under:=_point(a,low,side);var under_next:=_point(b,low,side)
				_quad(surface,PAINT,seed_value,[under,Vector3.DOWN,Vector2(along_a,0),0.0,.45],[under_next,Vector3.DOWN,Vector2(along_b,0),0.0,.45],
					[q,Vector3.DOWN,Vector2(along_b,LAP),0.0,.45],[p,Vector3.DOWN,Vector2(along_a,LAP),0.0,.45])
				# Inner face: bare planking, darker toward the bilge.
				var inner:=[_point(a,low,side,-SKIN),_point(b,low,side,-SKIN),_point(b,high,side,-SKIN),_point(a,high,side,-SKIN)]
				var inward: Vector3=(inner[1]-inner[0]).cross(inner[3]-inner[0])
				if inward.dot(-outward)<0:inward=-inward
				var dim:=.55+.45*low;var bright:=.55+.45*high
				_quad(surface,PLANK,fposmod(seed_value+.43,1.0),[inner[0],inward,Vector2(along_a,strake*.125),strake+.02,dim],[inner[1],inward,Vector2(along_b,strake*.125),strake+.02,dim],
					[inner[2],inward,Vector2(along_b,strake*.125+.125),strake+.98,bright],[inner[3],inward,Vector2(along_a,strake*.125+.125),strake+.98,bright])
		# Flat bottom, outside and inside.
		for face in [[0.0,Vector3.DOWN,PAINT,0.0],[SKIN*.6,Vector3.UP,PLANK,SKIN]]:
			var lift: float=face[0];var inset: float=face[3]
			var p:=_point(a,0,-1,-inset)+Vector3.UP*lift;var q:=_point(b,0,-1,-inset)+Vector3.UP*lift
			var r:=_point(b,0,1,-inset)+Vector3.UP*lift;var s:=_point(a,0,1,-inset)+Vector3.UP*lift
			var shade:=1.0 if face[2]==PAINT else .5
			_quad(surface,face[2],.21,[p,face[1],Vector2(along_a,p.x),0.0,shade],[q,face[1],Vector2(along_b,q.x),0.0,shade],[r,face[1],Vector2(along_b,r.x),0.0,shade],[s,face[1],Vector2(along_a,s.x),0.0,shade])
	# Painted rail capping both skins, and the two posts and keel.
	for side in [-1,1]:
		var rail: Array=[]
		for section in SECTIONS+1:
			var t:=float(section)/SECTIONS
			rail.append(_point(t,1,side,-SKIN*.45)+Vector3.UP*.006)
		_sweep(surface,rail,PackedVector2Array([Vector2(-.038,-.022),Vector2(.038,-.022),Vector2(.042,.008),Vector2(.026,.022),Vector2(-.026,.022),Vector2(-.042,.008)]),RAIL,.3 if side<0 else .8)
		var rubbing: Array=[]
		for section in 11:rubbing.append(_point(section/10.0,.66,side,.016))
		_sweep(surface,rubbing,_rect(.022,.034),OAK,.5)
	for end in [0.0,1.0]:
		var sign_value: float=-1.0 if end==0.0 else 1.0
		var post: Array=[]
		for height in [0.0,.35,.7,1.0,1.16]:
			post.append(Vector3(0,HULL_BOTTOM+HULL_DEPTH*height+keel_lift(end),sign_value*HULL_LENGTH*.5+sign_value*.015*height))
		_sweep(surface,post,_rect(.075,.085),OAK,.15,false,1.0,Vector3.BACK)
	var keel: Array=[]
	for section in SECTIONS+1:
		var t:=float(section)/SECTIONS
		keel.append(Vector3(0,HULL_BOTTOM-.018+keel_lift(t),(t-.5)*HULL_LENGTH))
	_sweep(surface,keel,_rect(.06,.042),OAK,.62)
	_finish(group,surface,"ClinkerHull")

static func _interior(group: Node3D) -> void:
	var surface:=_begin()
	for board in range(-2,3):
		var x:=board*.128
		# Each board ends where the planking closes in around it.
		var z_low:=0.0;var z_high:=0.0
		while z_low>-1.45 and _inner_half(z_low-.05,FLOOR_Y)>absf(x)+.04:z_low-=.05
		while z_high<1.45 and _inner_half(z_high+.05,FLOOR_Y)>absf(x)+.04:z_high+=.05
		if z_high-z_low<.3:continue
		var path: Array=[]
		for step in 5:path.append(Vector3(x,FLOOR_Y-.016,lerpf(z_low,z_high,step/4.0)))
		_sweep(surface,path,_rect(.116,.032),PLANK,fposmod(board*.31+.5,1.0),false,.82)
	for index in 7:
		var z:=-1.35+index*.45
		for side in [-1,1]:
			var rib: Array=[]
			for step in 6:
				var t: float=z/HULL_LENGTH+.5
				rib.append(_point(t,float(step)/5.0,side,-SKIN-.016))
			_sweep(surface,rib,_rect(.04,.03),OAK,fposmod(index*.23,1.0),false,.85,Vector3.BACK)
	# Small decked triangles at both ends.
	for end in [-1.0,1.0]:
		var near: float=end*1.38;var far: float=end*1.74
		var corners: Array=[]
		for z in [near,far]:
			var t: float=z/HULL_LENGTH+.5;var half:=hull_half_width(t,1)-SKIN
			var y:=HULL_BOTTOM+HULL_DEPTH+keel_lift(t)-.012
			corners.append([Vector3(-half,y,z),Vector3.UP,Vector2(z,-half),0.0 ,1.0])
			corners.append([Vector3(half,y,z),Vector3.UP,Vector2(z,half),0.0,1.0])
		for corner in corners:corner[3]=corner[0].x*8.0+8.0
		_quad(surface,OAK,.7,corners[0],corners[1],corners[3],corners[2])
	# Coiled painter in the bow and a fender line lashed along each side.
	var coil: Array=[]
	for step in 25:
		var angle:=step*TAU/8.0;var radius:=.135-step*.0032
		coil.append(Vector3(cos(angle)*radius,FLOOR_Y+.018+step*.0013,-1.08+sin(angle)*radius))
	_sweep(surface,coil,_round(.017,5),ROPE,.4,true)
	_sweep(surface,[coil[-1],Vector3(.06,.12,-1.34),Vector3(.02,.45,-1.55),Vector3(.0,.52,-1.66)],_round(.015,5),ROPE,.4,true)
	for side in [-1,1]:
		var line: Array=[]
		for section in 25:
			var t:=.06+.88*section/24.0
			var sag:=sin(fmod(section,6.0)*PI/6.0)
			line.append(_point(t,.94-sag*.08,side,.03))
		_sweep(surface,line,_round(.014,4),ROPE,.1 if side<0 else .65,true)
	_finish(group,surface,"Floorboards")

static func _seats(group: Node3D,iron: Material) -> void:
	var surface:=_begin()
	for bench in [[-.74,.27],[.48,.27],[1.22,.30]]:
		var z: float=bench[0];var width: float=bench[1]
		for plank in 2:
			var at: float=z+(plank-.5)*width*.51
			var half:=minf(_inner_half(at-width*.25,SEAT_Y-.03),_inner_half(at+width*.25,SEAT_Y-.03))
			_sweep(surface,[Vector3(-half,SEAT_Y-.024,at),Vector3(0,SEAT_Y-.024,at),Vector3(half,SEAT_Y-.024,at)],_rect(width*.485,.048),PLANK,fposmod(z*.7+plank*.41,1.0),false,1.0)
		for side in [-1,1]:
			var x: float=side*(_inner_half(z,SEAT_Y-.08)-.03)
			# Riser and knee carry the bench into the frames.
			_sweep(surface,[Vector3(x,SEAT_Y-.075,z-width*.6),Vector3(x,SEAT_Y-.075,z+width*.6)],_rect(.055,.055),OAK,.33)
			_sweep(surface,[Vector3(x,SEAT_Y-.16,z),Vector3(x-side*.11,SEAT_Y-.06,z)],_rect(.05,.05),OAK,.9)
			for offset in [-.06,.06]:ART.box(group,Vector3(x-side*.02,SEAT_Y+.002,z+offset),Vector3(.018,.006,.018),iron)
	_finish(group,surface,"Benches")

## Oarlock pins and horns, and horn cleats on the end decks.
static func _fittings(group: Node3D,iron: Material) -> void:
	var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal: Array[Array]=[]
	for side in [-1,1]:
		var x: float=side*OAR_X
		metal.append([Vector3(x,.425,OAR_Z),Vector3(x,OAR_Y-.045,OAR_Z),.018])
		ART.box(group,Vector3(x-side*.004,.458,OAR_Z),Vector3(.07,.014,.14),iron)
		var horns:=[Vector3(x,OAR_Y+.045,OAR_Z-.052),Vector3(x,OAR_Y-.02,OAR_Z-.04),Vector3(x,OAR_Y-.048,OAR_Z),Vector3(x,OAR_Y-.02,OAR_Z+.04),Vector3(x,OAR_Y+.045,OAR_Z+.052)]
		for index in horns.size()-1:metal.append([horns[index],horns[index+1],.012])
	for end in [-1.0,1.0]:
		var z: float=end*1.5;var y:=HULL_BOTTOM+HULL_DEPTH+keel_lift(z/HULL_LENGTH+.5)
		for offset in [-.035,.035]:metal.append([Vector3(0,y-.02,z+offset),Vector3(0,y+.04,z+offset),.012])
		metal.append([Vector3(0,y+.042,z-.09),Vector3(0,y+.042,z+.09),.013])
	for rod in metal:
		var a: Vector3=rod[0];var b: Vector3=rod[1];var tangent:=(b-a).normalized()
		var right:=tangent.cross(Vector3.BACK if absf(tangent.z)<.9 else Vector3.UP).normalized();var up:=right.cross(tangent)
		for side in 6:
			var one:=(right*cos(side*TAU/6)+up*sin(side*TAU/6))*float(rod[2]);var two:=(right*cos((side+1)*TAU/6)+up*sin((side+1)*TAU/6))*float(rod[2])
			for corner in [[a,one],[b,one],[b,two],[a,one],[b,two],[a,two]]:
				surface.set_normal((corner[1] as Vector3).normalized());surface.set_uv(Vector2.ZERO);surface.add_vertex(corner[0]+corner[1])
	ART.part(group,surface.commit(),Vector3.ZERO,iron,"Oarlock")

static func _oar(oar: Node3D,side: int,iron: Material) -> void:
	var surface:=_begin()
	var shaft:=Vector3(side*1.0,-.31,.22)
	_sweep(surface,[Vector3(-side*GRIP,0,0),Vector3(-side*(GRIP-.15),0,0)],_round(.02,7),PLANK,.2,true)
	_sweep(surface,[Vector3(-side*(GRIP-.15),0,0),Vector3.ZERO,shaft*.55,shaft],_round(.028,7),PLANK,.75,true)
	# Leather sleeve where the loom rides in the oarlock.
	_sweep(surface,[Vector3(-side*.09,0,0),Vector3.ZERO,shaft.normalized()*.09],_round(.036,7),OAK,.55,true,.6)
	var tip:=Vector3(side*1.5,-.465,.33)
	for part in [[shaft,shaft.lerp(tip,.3),.03,.07],[shaft.lerp(tip,.3),shaft.lerp(tip,.85),.07,.09],[shaft.lerp(tip,.85),tip,.09,.065]]:
		var a: Vector3=part[0];var b: Vector3=part[1];var across:=(b-a).cross(Vector3.UP).normalized()
		# A flat blade standing nearly upright so it bites the water.
		var face:=across.cross(b-a).normalized()
		if face.y<0:face=-face
		var corners:=[a+face*part[2],b+face*part[3],b-face*part[3],a-face*part[2]]
		var length:=a.distance_to(b)
		for skin in [1.0,-1.0]:
			var list: Array=[]
			for index in 4:
				var at: Vector3=corners[index]+across*.008*skin
				list.append([at,across*skin,Vector2(length if index in [1,2] else 0.0,.09 if index<2 else -.09),0.0,1.0])
			_quad(surface,RAIL if part[3]>part[2] and part[2]>.05 else PLANK,.45,list[0],list[1],list[2],list[3])
		for edge in [[0,1,face],[3,2,-face]]:
			var one: Vector3=corners[edge[0]];var two: Vector3=corners[edge[1]]
			_quad(surface,OAK,.3,[one+across*.008,edge[2],Vector2(0,0),0.0,1.0],[two+across*.008,edge[2],Vector2(length,0),0.0,1.0],[two-across*.008,edge[2],Vector2(length,.016),0.0,1.0],[one-across*.008,edge[2],Vector2(0,.016),0.0,1.0])
	var end:=[tip+(tip-shaft).normalized()*.008,tip]
	_sweep(surface,end,_rect(.02,.135),OAK,.9)
	_finish(oar,surface,"TimberOar")

static func create() -> Node3D:
	if _scene!=null:return _scene.instantiate() as Node3D
	var root:=Node3D.new();root.name="OpenWoodenRowboat"
	var iron:=MAT.make(MAT.Kind.METAL,Color(.30,.27,.21),.5,.7)
	var groups: Array[Node3D]=[]
	for label in ASSEMBLY_PARTS:
		var group:=Node3D.new();group.name=label;root.add_child(group);groups.append(group)
	_hull(groups[0]);_interior(groups[1]);_seats(groups[2],iron);_fittings(groups[3],iron)
	for side in [-1,1]:
		var oar:=Node3D.new();oar.name="OarLeft" if side<0 else "OarRight";oar.position=Vector3(side*OAR_X,OAR_Y,OAR_Z);groups[3].add_child(oar)
		_oar(oar,side,iron)
	for group in groups:DETAIL.merge_parts(group)
	for node in root.find_children("*","MeshInstance3D",true,false):
		var mesh:=node as MeshInstance3D
		mesh.visibility_range_end=170.0 if mesh.get_parent()!=groups[0] else 0.0
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for node in root.find_children("*","Node",true,false):node.owner=root
	_scene=PackedScene.new();_scene.pack(root);root.free();return _scene.instantiate() as Node3D
