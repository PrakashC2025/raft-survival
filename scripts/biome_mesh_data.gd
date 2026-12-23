extends RefCounted
## Pure CPU data; rendering, colliders and nodes stay on the main thread.
var arrays: Array=[]
var shore_bytes:=PackedByteArray()
static func height_at(point: Vector2,biome: String,radius: float) -> float:
	var angle:=atan2(point.y,point.x)
	var irregular:=1.0+sin(angle*3.0+.4)*.045+sin(angle*7.0)*.025
	var r:=point.length()/(radius*irregular)
	if r>=1.0:return -4.0
	var shore:=-4.0+smoothstep(1.0,.69,r)*5.6
	var relief:=(sin(point.x*.38+sin(point.y*.23))*sin(point.y*.29))*.34*smoothstep(.98,.55,r)
	if biome=="volcano":
		var cone:=maxf(0.0,1.0-absf(r-.285)/.48)*16.8
		var crater:=smoothstep(.18,.285,r)*4.0
		if r<.285:cone=12.8+crater
		cone+=(sin(angle*5.0+.6)*.75+sin(angle*9.0)*.45)*smoothstep(.65,.28,r)*smoothstep(.16,.25,r)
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
	var hill:=smoothstep(.80,.18,r)*8.0
	var ridge:=exp(-pow((point.x+5.0)/12.0,2)-pow((point.y-2.0)/22.0,2))*9.0
	return shore+hill+ridge+relief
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
	result[Mesh.ARRAY_TEX_UV]=uv;result[Mesh.ARRAY_INDEX]=indices;arrays=result
	var shore:=PackedFloat32Array()
	for z in 32:
		for x in 32:shore.append(height_at(Vector2(((float(x)+.5)/32*2-1)*radius,((float(z)+.5)/32*2-1)*radius),biome,radius))
	shore_bytes=shore.to_byte_array()
