extends RefCounted
## Small isometric pictures for camp pieces that have no rendered item art.
## Coordinates: x right-front, y up, z left-front, each about -0.5 .. 0.5.
const WOOD := Color("c58b4a")
const DARK := Color("6e4522")
const WHITE := Color("e6e8ea")
const STEEL := Color("8d99a6")
const GLASS := Color(0.45,0.80,0.98,0.62)

static func _p(center: Vector2, r: float, x: float, y: float, z: float) -> Vector2:
	return center+Vector2((x-z)*0.866,(x+z)*0.5-y)*r

static func _quad(c: CanvasItem, o: Vector2, r: float, points: Array, color: Color) -> void:
	var screen := PackedVector2Array()
	for point: Vector3 in points:screen.append(_p(o,r,point.x,point.y,point.z))
	c.draw_colored_polygon(screen,color)
	screen.append(screen[0])
	c.draw_polyline(screen,Color(0.12,0.07,0.03,.55*color.a),maxf(1.0,r*.025),true)

static func _box(c: CanvasItem, o: Vector2, r: float, a: Vector3, b: Vector3, color: Color) -> void:
	_quad(c,o,r,[Vector3(a.x,b.y,a.z),Vector3(b.x,b.y,a.z),Vector3(b.x,b.y,b.z),Vector3(a.x,b.y,b.z)],color.lightened(.22))
	_quad(c,o,r,[Vector3(a.x,a.y,b.z),Vector3(b.x,a.y,b.z),Vector3(b.x,b.y,b.z),Vector3(a.x,b.y,b.z)],color)
	_quad(c,o,r,[Vector3(b.x,a.y,a.z),Vector3(b.x,a.y,b.z),Vector3(b.x,b.y,b.z),Vector3(b.x,b.y,a.z)],color.darkened(.28))

## A flat shape painted on the front (+z) face at depth z.
static func _front(c: CanvasItem, o: Vector2, r: float, x0: float, y0: float, x1: float, y1: float, z: float, color: Color) -> void:
	_quad(c,o,r,[Vector3(x0,y0,z),Vector3(x1,y0,z),Vector3(x1,y1,z),Vector3(x0,y1,z)],color)

static func _line(c: CanvasItem, o: Vector2, r: float, a: Vector3, b: Vector3, color: Color, width: float=.05) -> void:
	c.draw_line(_p(o,r,a.x,a.y,a.z),_p(o,r,b.x,b.y,b.z),color,maxf(1.0,r*width),true)

static func _drum(c: CanvasItem, o: Vector2, r: float, at: Vector3, radius: float, height: float, color: Color) -> void:
	var low := _p(o,r,at.x,at.y,at.z)
	var high := _p(o,r,at.x,at.y+height,at.z)
	var wide := radius*r*1.2
	var ring := func(centre: Vector2) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in 20:points.append(centre+Vector2(cos(TAU*i/20.0)*wide,sin(TAU*i/20.0)*wide*.55))
		return points
	c.draw_colored_polygon(ring.call(low),color.darkened(.3))
	c.draw_rect(Rect2(high.x-wide,high.y,wide*2.0,low.y-high.y),color)
	c.draw_rect(Rect2(high.x+wide*.35,high.y,wide*.65,low.y-high.y),color.darkened(.2))
	c.draw_colored_polygon(ring.call(high),color.lightened(.3))

## A small open boat seen from the side, drawn flat.
static func _hull(c: CanvasItem, o: Vector2, r: float, y: float) -> void:
	var at := o+Vector2(0,-y*r)
	var shape := func(points: Array, color: Color) -> void:
		var screen := PackedVector2Array()
		for point: Vector2 in points:screen.append(at+point*r*.66)
		c.draw_colored_polygon(screen,color)
	shape.call([Vector2(-1,-.25),Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(1,-.25),Vector2(.5,0),Vector2(-.5,0)],DARK)
	shape.call([Vector2(-1,-.25),Vector2(-.5,0),Vector2(.5,0),Vector2(1,-.25),Vector2(.6,.4),Vector2(-.6,.4)],WOOD)
	c.draw_line(at+Vector2(-.5,.18)*r*.66,at+Vector2(.55,.18)*r*.66,DARK,maxf(1.0,r*.05),true)

static func _stairs(c: CanvasItem, o: Vector2, r: float, color: Color) -> void:
	for step in 4:
		var front := -.25+step*.25
		_box(c,o,r,Vector3(-.4,-.5,front-.25),Vector3(.4,.5-step*.25,front),color)

## Draws the piece and returns true, or false when the item has its own art.
static func draw(c: CanvasItem, item: String, o: Vector2, r: float) -> bool:
	match item:
		"Foundation":
			_box(c,o,r,Vector3(-.55,-.22,-.55),Vector3(.55,.02,.55),WOOD)
			for i in 4:_line(c,o,r,Vector3(-.55+(i+1)*.22,.02,-.55),Vector3(-.55+(i+1)*.22,.02,.55),DARK,.035)
		"Wall","HalfWall":
			var top := .6 if item=="Wall" else .05
			_box(c,o,r,Vector3(-.55,-.55,-.08),Vector3(.55,top,.08),WOOD)
			var y := -.32
			while y<top-.05:
				_line(c,o,r,Vector3(-.55,y,.08),Vector3(.55,y,.08),DARK,.035);y+=.23
		"Door":
			_box(c,o,r,Vector3(-.55,-.55,-.08),Vector3(.55,.6,.08),WOOD)
			_front(c,o,r,-.25,-.55,.25,.35,.08,DARK)
			_front(c,o,r,-.18,-.47,.18,.27,.081,Color("8a5a2c"))
			c.draw_circle(_p(o,r,.11,-.08,.09),r*.055,Color("ffd66b"))
		"Window":
			_box(c,o,r,Vector3(-.55,-.55,-.08),Vector3(.55,.6,.08),WOOD)
			_front(c,o,r,-.3,-.18,.3,.34,.08,Color("7fd0f5"))
			_line(c,o,r,Vector3(0,-.18,.085),Vector3(0,.34,.085),DARK,.07)
			_line(c,o,r,Vector3(-.3,.08,.085),Vector3(.3,.08,.085),DARK,.07)
		"Roof":
			var red := Color("c4573d")
			_quad(c,o,r,[Vector3(.55,-.25,-.55),Vector3(.55,-.25,.55),Vector3(.55,.35,0)],red.darkened(.35))
			_quad(c,o,r,[Vector3(-.55,-.25,.55),Vector3(.55,-.25,.55),Vector3(.55,.35,0),Vector3(-.55,.35,0)],red)
			for i in 3:
				var t := (i+1)*.25
				_line(c,o,r,Vector3(-.55,-.25+.6*t,.55*(1.0-t)),Vector3(.55,-.25+.6*t,.55*(1.0-t)),red.darkened(.4),.035)
		"Stairs":_stairs(c,o,r,WOOD)
		"CargoCrate":
			_box(c,o,r,Vector3(-.4,-.45,-.4),Vector3(.4,.35,.4),WOOD)
			_line(c,o,r,Vector3(-.4,-.45,.4),Vector3(.4,.35,.4),DARK,.09)
			_line(c,o,r,Vector3(-.4,.35,.4),Vector3(.4,-.45,.4),DARK,.09)
			_line(c,o,r,Vector3(.4,-.45,.4),Vector3(.4,.35,-.4),DARK,.09)
		"StorageBox":
			_box(c,o,r,Vector3(-.5,-.4,-.3),Vector3(.5,.08,.3),Color("9a6331"))
			_box(c,o,r,Vector3(-.53,.08,-.33),Vector3(.53,.28,.33),WOOD)
			_front(c,o,r,-.09,-.06,.09,.16,.34,Color("ffd66b"))
		"WallTorch":
			_box(c,o,r,Vector3(-.4,-.55,-.2),Vector3(.4,.45,-.05),Color("8c6b48"))
			_line(c,o,r,Vector3(0,-.35,-.02),Vector3(0,.1,.28),DARK,.12)
			var tip := _p(o,r,0,.15,.3)
			c.draw_colored_polygon(PackedVector2Array([tip+Vector2(-r*.17,0),tip+Vector2(0,-r*.55),tip+Vector2(r*.17,0),tip+Vector2(0,r*.1)]),Color("ff8c1a"))
			c.draw_circle(tip-Vector2(0,r*.08),r*.09,Color("ffe36b"))
		"WaterPurifier","ElectricPurifier":
			_box(c,o,r,Vector3(-.5,-.5,-.35),Vector3(.5,-.3,.35),STEEL)
			_drum(c,o,r,Vector3(-.2,-.3,0),.22,.68,Color("3f9fe0"))
			_drum(c,o,r,Vector3(.25,-.3,0),.15,.4,STEEL)
			_line(c,o,r,Vector3(-.2,.38,0),Vector3(.25,.1,0),Color("cfd8e2"),.08)
			if item=="ElectricPurifier":
				var at := _p(o,r,-.2,.12,.2)
				c.draw_colored_polygon(PackedVector2Array([at+Vector2(.04,-.28)*r,at+Vector2(-.16,.05)*r,at+Vector2(0,.02)*r,at+Vector2(-.04,.3)*r,at+Vector2(.16,-.05)*r,at+Vector2(0,-.02)*r]),Color("ffe14a"))
		"RescueRadio":
			_line(c,o,r,Vector3(.3,.1,-.1),Vector3(.3,.8,-.1),Color("cfd8e2"),.05)
			c.draw_circle(_p(o,r,.3,.8,-.1),r*.07,Color("ff5a4a"))
			_box(c,o,r,Vector3(-.5,-.4,-.22),Vector3(.5,.14,.22),Color("e07b24"))
			_front(c,o,r,-.4,-.28,.02,.02,.221,Color("2a3038"))
			c.draw_circle(_p(o,r,.27,-.12,.23),r*.12,Color("2a3038"));c.draw_circle(_p(o,r,.27,-.12,.23),r*.05,Color("7dffa8"))
		"BoatWorkshop":
			_box(c,o,r,Vector3(-.6,-.45,-.35),Vector3(.6,-.3,.35),STEEL)
			for x in [-.3,.3]:_line(c,o,r,Vector3(x,-.3,0),Vector3(x,-.05,0),DARK,.1)
			_hull(c,o,r,-.08)
		"Rowboat Kit":
			_hull(c,o,r*1.15,-.3)
			_line(c,o,r,Vector3(-.3,.1,.5),Vector3(.25,.3,-.45),Color("e8c088"),.07)
		"ModernFloor":
			_box(c,o,r,Vector3(-.55,-.2,-.55),Vector3(.55,0,.55),WHITE)
			_line(c,o,r,Vector3(0,0,-.55),Vector3(0,0,.55),STEEL,.03);_line(c,o,r,Vector3(-.55,0,0),Vector3(.55,0,0),STEEL,.03)
		"ModernWall":
			_box(c,o,r,Vector3(-.55,-.55,-.08),Vector3(.55,.6,.08),WHITE)
			_front(c,o,r,-.55,-.55,.55,-.42,.081,Color("3a424c"))
		"GlassWall":
			_box(c,o,r,Vector3(-.55,-.55,-.05),Vector3(.55,-.45,.05),Color("3a424c"))
			_front(c,o,r,-.55,-.45,.55,.5,0,GLASS)
			for x in [-.55,0.0,.55]:_line(c,o,r,Vector3(x,-.45,0),Vector3(x,.5,0),Color("3a424c"),.07)
			_box(c,o,r,Vector3(-.55,.5,-.05),Vector3(.55,.6,.05),Color("3a424c"))
		"ModernDoor":
			_box(c,o,r,Vector3(-.55,-.55,-.08),Vector3(.55,.6,.08),WHITE)
			_front(c,o,r,-.24,-.55,.24,.36,.081,Color("3a424c"))
			_line(c,o,r,Vector3(.14,-.2,.09),Vector3(.14,.02,.09),Color("ffd66b"),.06)
		"ModernRoof":
			_box(c,o,r,Vector3(-.3,-.45,-.3),Vector3(.3,0,.3),GLASS)
			_box(c,o,r,Vector3(-.62,0,-.62),Vector3(.62,.14,.62),WHITE)
		"ModernStairs":
			_stairs(c,o,r,WHITE)
			_line(c,o,r,Vector3(.4,.0,.5),Vector3(.4,.72,-.5),Color("3a424c"),.06)
		"BunkerHatch":
			_box(c,o,r,Vector3(-.55,-.18,-.55),Vector3(.55,0,.55),Color("7b8187"))
			_drum(c,o,r,Vector3(0,0,0),.34,.1,STEEL)
			c.draw_arc(_p(o,r,0,.16,0),r*.2,0,TAU,18,Color("ffd66b"),maxf(1.0,r*.07),true)
		"BunkerRoom":
			_box(c,o,r,Vector3(-.55,-.45,-.45),Vector3(.55,.3,.45),Color("8d9298"))
			_front(c,o,r,-.2,-.45,.2,.1,.451,Color("333940"))
			_box(c,o,r,Vector3(-.6,.3,-.5),Vector3(.6,.45,.5),Color("6f757c"))
		_:return false
	return true
