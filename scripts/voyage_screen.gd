extends Control
## What is seen while the game loads, from the tap on the menu until the world
## fades in: the raft's picture drifting slowly, rolling waves, a turning
## compass, how far it is, what is being made ready and a tip that changes.
## Something always moves, and it is the same picture before and after the scene
## changes, so it reads as one short trip and never as a hang.
const PICTURE: Texture2D = preload("res://video/intro_arrival.jpg")
const TIPS := [
	"Hold the rope gun on floating wood and let go. NOVA pulls the near things in.",
	"A scout with a blue light only looks. Catch it with the rope gun and see where it came from.",
	"Ask NOVA anything, in English or in Tamil. She listens all the time.",
	"The red light on a machine shines before it shoots. Step aside, then hit it.",
	"Your suit can come to you in pieces. Call it from anywhere.",
	"Mark an island on the map. The arrow on your screen shows the way.",
	"Boil sea water on a fire before you drink it.",
	"Behind a wall no machine can see you. Rest there and heal.",
	"Every great machine sits on a gate in the sea floor. Open all seven.",
	"Rope round the leg, then pull. Even a giant falls.",
]
var progress := 0.0
var title := "PREPARING YOUR VOYAGE"
var stage := ""
var _shown := 0.0
var _picture: TextureRect
static var clock := 0.0              # goes on across the change of scene
static var tip := -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE;clip_contents = true;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture = TextureRect.new();_picture.texture = PICTURE;_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE;_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.show_behind_parent = true;_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE;add_child(_picture)
	if tip<0: tip = randi()%TIPS.size()
	_shown = progress;_move()

func _move() -> void:
	# A slow drift and a gentle roll, as if the picture was taken from a boat.
	var grown := 1.10+.04*sin(clock*.23);_picture.size = size;_picture.pivot_offset = size*.5
	_picture.scale = Vector2.ONE*grown;_picture.rotation = sin(clock*.55)*.009
	_picture.position = Vector2(sin(clock*.31)*size.x*.018,sin(clock*.72)*size.y*.012)

func _process(delta: float) -> void:
	delta = minf(delta,.1);var before := int(clock/5.0);clock += delta
	if int(clock/5.0)!=before: tip = (tip+1)%TIPS.size()
	# It creeps on between two steps: a bar that stands reads as a frozen phone.
	_shown = minf(.99,maxf(_shown+delta*.004,move_toward(_shown,progress,delta*.6)))
	_move();queue_redraw()

func _draw() -> void:
	var unit := clampf(size.y/720.0,.7,1.8);var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO,size),Color(0,.03,.06,.22))
	for band in 3:
		# Three rolling swells along the bottom edge.
		var line := PackedVector2Array();var base := size.y-(118.0-band*34.0)*unit
		for step in 33:
			var x := size.x*step/32.0
			line.append(Vector2(x,base+sin(x/(150.0+band*46.0)/unit+clock*(1.1+band*.35)+band*2.1)*(9.0+band*3.0)*unit+sin(x/(61.0*unit)-clock*1.7)*2.5*unit))
		line.append(Vector2(size.x,size.y+4));line.append(Vector2(0,size.y+4))
		draw_colored_polygon(line,Color(.015+.01*band,.10-.02*band,.16-.03*band,.62))
	var middle := size.x*.5;var y := size.y-78*unit;var wide := minf(size.x*.56,620*unit)
	var bar := Rect2(middle-wide*.5,y,wide,8*unit)
	draw_rect(bar,Color(.6,.85,.9,.20));draw_rect(Rect2(bar.position,Vector2(wide*_shown,bar.size.y)),Color("64e3d5"))
	var glint := fmod(clock*.45,1.0);draw_rect(Rect2(bar.position+Vector2(wide*_shown*glint*.92,0),Vector2(wide*_shown*.08,bar.size.y)),Color(1,1,1,.55*sin(glint*PI)))
	var raft := Vector2(bar.position.x+wide*_shown,y-6*unit+sin(clock*2.4)*2.0*unit)
	draw_set_transform(raft,sin(clock*1.9)*.10,Vector2.ONE*unit)
	draw_rect(Rect2(-15,-4,30,5),Color("b98a55"));draw_line(Vector2(0,-4),Vector2(0,-27),Color("8a6238"),2.5);draw_colored_polygon(PackedVector2Array([Vector2(2,-26),Vector2(2,-8),Vector2(16+sin(clock*3.0)*1.5,-10)]),Color("eef6f4"))
	draw_set_transform(Vector2.ZERO)
	var rose := Vector2(size.x-62*unit,62*unit);var swing := sin(clock*.8)*.5+sin(clock*2.1)*.12
	draw_arc(rose,30*unit,0,TAU,40,Color(.8,.97,.95,.6),2*unit,true);draw_arc(rose,36*unit,clock*1.8,clock*1.8+1.5,16,Color("64e3d5"),3*unit,true)
	draw_set_transform(rose,swing,Vector2.ONE*unit);draw_colored_polygon(PackedVector2Array([Vector2(0,-23),Vector2(6,0),Vector2(-6,0)]),Color(1,.42,.32));draw_colored_polygon(PackedVector2Array([Vector2(0,23),Vector2(6,0),Vector2(-6,0)]),Color(.92,.98,1));draw_set_transform(Vector2.ZERO)
	var put := func(text: String, at: float, px: int, tint: Color) -> void:
		var x := middle-font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5
		draw_string_outline(font,Vector2(x,at),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,maxi(3,px/5),Color(0,.03,.05,.75*tint.a));draw_string(font,Vector2(x,at),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)
	put.call("%s   %d%%"%[title,int(_shown*100)],y-46*unit,roundi(20*unit),Color("f0fafb"))
	if not stage.is_empty(): put.call(stage+".".repeat(1+int(clock*2.0)%3),y+30*unit,roundi(14*unit),Color("a9dfe0"))
	var turn := fmod(clock,5.0);put.call(TIPS[tip],y+56*unit,roundi(15*unit),Color(1,.95,.82,clampf(minf(turn*2.5,(5.0-turn)*2.5),0.0,1.0)))
