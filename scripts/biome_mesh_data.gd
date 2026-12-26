extends RefCounted
## Pure CPU data; rendering, colliders and nodes stay on the main thread.
var arrays: Array=[]
var tall:=PackedFloat32Array()       # kept with the mesh, for digging (dug_ground.gd)
var shore_bytes:=PackedByteArray()
## Metres. The crater is small and its cone low, so a wide shelf stays level.
const CRATER := 7.0
const CONE_HEIGHT := 5.4
const CONE_REACH := 13.0
static func height_at(point: Vector2,biome: String,radius: float) -> float:
	var angle:=atan2(point.y,point.x)
	if biome.begins_with("home"):
		# Small, low islands: an uneven shore, a gentle beach and level ground.
		var phase:=float(biome.get_slice(":",1).to_int())*1.7
		var shape:=1.0+sin(angle*2.0+phase)*.07+sin(angle*3.0-phase*1.3)*.06+sin(angle*7.0+phase)*.018
		var out:=point.length()/(radius*.93*shape)
		if out>=1.0:return -4.0
		var beach:=lerpf(-.55,1.62,smoothstep(.84,.58,out)) if out<.84 else lerpf(-4.0,-.55,smoothstep(1.0,.84,out))
		return beach+.30*smoothstep(.60,.30,out)+sin(point.x*.21+phase)*sin(point.y*.18-phase)*.11*smoothstep(.75,.55,out)
	var irregular:=1.0+sin(angle*3.0+.4)*.045+sin(angle*7.0)*.025
	var r:=point.length()/(radius*irregular)
	if r>=1.0:return -4.0
	var shore:=-4.0+smoothstep(1.0,.69,r)*5.6
	var relief:=(sin(point.x*.38+sin(point.y*.23))*sin(point.y*.29))*.34*smoothstep(.98,.55,r)
	if biome=="volcano":
		var metres:=r*radius
		var cone:=CONE_HEIGHT*smoothstep(CRATER+CONE_REACH,CRATER,metres)
		if metres<CRATER:cone=CONE_HEIGHT-1.5+1.5*smoothstep(CRATER*.72,CRATER,metres)
		cone+=(sin(angle*5.0+.6)*.35+sin(angle*9.0)*.22)*smoothstep(CRATER+CONE_REACH,CRATER+2.0,metres)*smoothstep(CRATER*.75,CRATER,metres)
		return shore+cone+relief
	if biome=="temple":
		# Low jungle ground, flat around the temple, with wind-blown sand banked
		# high against its west and north walls.
		var land:=-4.0+smoothstep(1.0,.76,r)*5.7+smoothstep(.80,.40,r)*1.9
		var swell:=(sin(point.x*.16+sin(point.y*.11)*1.6)*sin(point.y*.14+1.2))*.75*smoothstep(.95,.7,r)*smoothstep(.36,.52,r)
		var drift:=2.7*exp(-pow((point.x+9.5)/5.5,2)-pow((point.y+1.0)/8.5,2))+1.9*exp(-pow((point.x-2.0)/9.0,2)-pow((point.y+10.5)/4.5,2))
		var ripple:=(sin(point.x*1.1+point.y*.35)+sin(point.y*.9-point.x*.2))*.035*smoothstep(.5,.3,r)
		return land+swell+drift+ripple+relief*.35
	if biome=="spring":return shore+smoothstep(.85,.25,r)*2.2+relief*.5
	# Winter Isle: a level snow field with one low drift along its north side.
	var drift:=exp(-pow((point.x+4.0)/15.0,2)-pow((point.y+24.0)/5.5,2))*2.4
	return shore+smoothstep(.80,.55,r)*.9+drift*smoothstep(.95,.7,r)+relief*.45
func build(biome: String,grid: int,radius: float) -> void:
	var vertices:=PackedVector3Array();var normals:=PackedVector3Array()
	var uv:=PackedVector2Array();var indices:=PackedInt32Array()
	var stride:=grid+1
	var heights:=PackedFloat32Array()
	heights.resize(stride*stride)
	for z in range(stride):
		for x in range(stride):
			var point:=Vector2((float(x)/grid*2-1)*radius,(float(z)/grid*2-1)*radius)
			heights[z*stride+x]=height_at(point,biome,radius)
	for z in range(stride):
		for x in range(stride):
			var point:=Vector2((float(x)/grid*2-1)*radius,(float(z)/grid*2-1)*radius)
			vertices.append(Vector3(point.x,heights[z*stride+x],point.y))
			var dx:=height_at(point+Vector2(.3,0),biome,radius)-height_at(point-Vector2(.3,0),biome,radius)
			var dz:=height_at(point+Vector2(0,.3),biome,radius)-height_at(point-Vector2(0,.3),biome,radius)
			normals.append(Vector3(-dx,.6,-dz).normalized());uv.append(point*.1)
			if x<grid and z<grid:
				var index:=z*stride+x
				indices.append_array(PackedInt32Array([index,index+1,index+stride,index+1,index+stride+1,index+stride]))
	var result=[];result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX]=vertices;result[Mesh.ARRAY_NORMAL]=normals
	result[Mesh.ARRAY_TEX_UV]=uv;result[Mesh.ARRAY_INDEX]=indices;arrays=result;tall=heights
	var shore:=PackedFloat32Array()
	for z in 32:
		for x in 32:shore.append(height_at(Vector2(((float(x)+.5)/32*2-1)*radius,((float(z)+.5)/32*2-1)*radius),biome,radius))
	shore_bytes=shore.to_byte_array()
