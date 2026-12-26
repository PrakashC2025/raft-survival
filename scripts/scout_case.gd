extends Control
## AEON's hunt for the survivor, as one story that goes round. A lone scout comes
## to look. It carries a picture of him home, unless somebody stops it:
##  - caught with the rope gun, it never calls. NOVA reads it and throws a map
##    into the air: where it came from, what stands there and what comes next.
##    Its relay on that island can be hacked; then the sky stays empty for long.
##  - shot, or left alone until its picture is whole, it fights, and AEON knows.
##    The alarm goes up one step and a hunt is planned; three steps are the most.
const SCAN := 17.0                   # seconds in sight of it until the picture is whole
const NEAR := 24.0
const QUIET := 720.0                 # peace after its relay is gone
const SHOWN := 26.0                  # the map stays this long, or until it is tapped away
const RED := Color(1.0,.36,.25)
const ICE := Color(.45,.88,1.0)
const COMES := [
	"One scout, all alone. It only looks. If its picture gets home, the others will follow.",       ## voice: NOVA
	"There is a scout again. It wants a picture of you, and I do not think it is for a frame.",     ## voice: NOVA
]
const CHOOSE := "Catch it with the rope gun and I can read its memory. Or shoot it, and they will know." ## voice: NOVA
const CAUGHT := [
	"You caught it! It never called home. Look, this is where it came from.",                        ## voice: NOVA
	"Got it, and it is still warm. I am inside its memory. Here is its home, and here is their plan.", ## voice: NOVA
]
const RELAY := "There is a relay on that island. Switch it off, and nobody will look for us for a long time." ## voice: NOVA
const SHOT := "It is down, but it called out first. They know that someone is here. Get ready."      ## voice: NOVA
const SEEN := "It has your picture. Now it wants the rest of you. Shoot it!"                         ## voice: NOVA
const PLANS := [                     # what AEON answers, by the height of the alarm
	"One of my eyes has closed. Somebody closed it. I will send two more.",                          ## voice: AEON
	"You break my eyes, and you stay alive. That is not noise any more. That is a habit. I will end it.", ## voice: AEON
	"I have studied how you move. This time I send all that is near you. Please stand still.",       ## voice: AEON
]
const BEATEN := [
	"They are gone, and they did not learn much. Good. Take their parts.",                           ## voice: NOVA
	"Again! I think it is getting nervous. I did not know that it could.",                           ## voice: NOVA
	"That was its best plan, and we are still here. It has lost our trail. Breathe.",                ## voice: NOVA
]
const FREE := "The relay is dark. Nobody up there knows where we are. Enjoy the quiet."              ## voice: NOVA
var player: CharacterBody3D
var alert := 0                       # 0..3
var plan := {}                       # {"left","count","knows"}: the hunt on its way
var origin := ""                     # island the caught scout came from
var peace := 0.0
var cases := 0
var scan := 0.0
var panel := Rect2()
var way := Rect2()
var _spy: Node3D
var _beam: MeshInstance3D
var _fight := false
var _shown := 0.0
var _clock := 0.0
var _cool := 0.0

func _ready() -> void:
	name = "ScoutCase";mouse_filter = Control.MOUSE_FILTER_IGNORE;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player = get_parent().get_parent() as CharacterBody3D
	_beam = MeshInstance3D.new();_beam.name = "ScanBeam";_beam.top_level = true;_beam.visible = false
	var cone := CylinderMesh.new();cone.height = 1.0;cone.top_radius = .03;cone.bottom_radius = 1.0;cone.radial_segments = 20;cone.rings = 1;cone.cap_top = false;cone.cap_bottom = false;_beam.mesh = cone
	var light := StandardMaterial3D.new();light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light.cull_mode = BaseMaterial3D.CULL_DISABLED;light.albedo_color = Color(.30,.75,1.0,.16);_beam.material_override = light;_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player.add_child.call_deferred(_beam)
	restore_state(Inventory.loaded_meta.get("scout_case",{}))

func director() -> Node: return player.get_node("RobotDirector")
func _hud() -> Node: return player.get_node("CanvasLayer/CombatHUD")
func _say(text: String, who: String = "NOVA") -> void: _hud().say(who,text)
func spying() -> bool: return is_instance_valid(_spy) and _spy.watching and not _spy.dying

func save_state() -> Dictionary: return {"alert":alert,"origin":origin,"peace":peace,"cases":cases,"plan":plan.duplicate()}
func restore_state(data: Variant) -> void:
	if not data is Dictionary: return
	var number := func(value: Variant, top: float) -> float: return clampf(float(value),0.0,top) if (value is int or value is float) and is_finite(float(value)) else 0.0
	alert = int(number.call(data.get("alert"),3));peace = number.call(data.get("peace"),QUIET);cases = int(number.call(data.get("cases"),100000));origin = str(data.get("origin",""))
	if not preload("res://scripts/island_missions.gd").ISLANDS.has(origin): origin = ""
	plan = {}
	var old: Variant = data.get("plan")
	if old is Dictionary and old.has("left"): plan = {"left":maxf(20.0,number.call(old.get("left"),600)),"count":clampi(int(number.call(old.get("count"),4)),1,4),"knows":old.get("knows")==true}

# --------------------------------------------------------------- the scout
## Instead of a raid out of nowhere: first one scout comes to look.
func send() -> bool:
	if spying() or not plan.is_empty() or peace>0.0: return false
	var side := randf()*TAU
	var scout: Node3D = director().spawn("Skimmer",player.global_position+Vector3(cos(side)*58.0,16.0,sin(side)*58.0))
	if scout==null: return false
	begin(scout);return true

func begin(scout: Node3D) -> void:
	_spy = scout;scout.watching = true;scout.add_to_group("spy_scout");scan = 0.0
	player.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick("alarm"),-14.0)
	_say(COMES[mini(cases,1)]);_say(CHOOSE);cases += 1

func _watch(delta: float) -> void:
	if _spy==null: return
	if not is_instance_valid(_spy) or _spy.is_queued_for_deletion(): _spy = null;_beam.visible = false;return
	if _spy.dying or not _spy.watching: _broken();return
	var at: Vector3 = _spy.optic();var to := player.global_position+Vector3.UP*.2;var far := at.distance_to(to)
	var held: bool = _spy.has_meta("on_rope")
	var sees: bool = far<NEAR and not held and _spy._sees_player()
	_beam.visible = sees
	if sees:
		var down := (to-at)/far;var side := down.cross(Vector3.RIGHT if absf(down.x)<.9 else Vector3.UP).normalized();var wide := .55+.14*sin(_clock*5.0)
		_beam.global_transform = Transform3D(Basis(side*wide,-down*far,side.cross(-down)*wide),(at+to)*.5)
		scan += delta/SCAN
		if scan>=1.0: scan = 0.0;_spy.watching = false;_leave_group();_say(SEEN);_alarm(false)
	elif not held: scan = maxf(0.0,scan-delta*.02)

func _leave_group() -> void:
	if is_instance_valid(_spy) and _spy.is_in_group("spy_scout"): _spy.remove_from_group("spy_scout")
	_spy = null;_beam.visible = false

func _broken() -> void: _leave_group();_say(SHOT);_alarm(true)

func _alarm(_shot: bool) -> void:
	alert = mini(3,alert+1)
	plan = {"left":[46.0,40.0,34.0][alert-1],"count":mini(4,alert+1),"knows":false}
	_say(PLANS[alert-1],"AEON");_hud().warn("AEON KNOWS","A HUNT IS COMING · ALARM %d OF 3"%alert)
	player.call("_queue_save")

## The rope gun has brought it to his hand.
func caught(scout: Node3D) -> void:
	_leave_group();scout.remove_from_group("robot");scout.queue_free()
	var loot := {"Robot Scrap":4,"Power Cell":1,"Wire":2};director()._give(loot)
	player.get_node("SurvivalProgression").call("record","scout_caught")
	player.get_node("SurvivalProgression").call("record","robot:Skimmer")
	origin = _home();alert = maxi(0,alert-1)
	plan = {"left":150.0,"count":clampi(alert+1,1,2),"knows":true}
	player.get_node("IslandMissions").want(origin,"relay")
	_say(CAUGHT[mini(cases-1,1)%2]);_say(RELAY);open()
	_hud().card("SCOUT CAUGHT","It never called home. NOVA is reading its memory.")
	player.call("_queue_save")

## An island he can really reach: not the one he stands on.
func _home() -> String:
	var jobs := player.get_node("IslandMissions");var known: Dictionary = jobs.islands();var here := player.global_position
	var names: Array = known.keys().filter(func(label: String) -> bool: return jobs.ISLANDS.has(label) and label!="Home Isle" and here.distance_to(known[label].global_position)>70.0)
	if names.is_empty(): return "Reef Isle"
	names.sort_custom(func(a: String, b: String) -> bool: return here.distance_to(known[a].global_position)<here.distance_to(known[b].global_position))
	return names[cases%mini(3,names.size())]

func place() -> Vector3:
	var known: Dictionary = player.get_node("IslandMissions").islands()
	return known[origin].global_position if known.has(origin) else Vector3.INF

func relay_down(island: String) -> void:
	if origin.is_empty() or island!=origin: return
	origin = "";plan = {};alert = 0;peace = QUIET;_say(FREE);_hud().card("RELAY DARK","No hunts for a long time.");player.call("_queue_save")

# ---------------------------------------------------------------- the hunt
func threat() -> Dictionary:
	if spying():
		if _spy.has_meta("on_rope"): return {"title":"PULL IT IN","line":"NOVA WILL READ ITS MEMORY"}
		return {"title":"A SCOUT IS LOOKING AT YOU · %d%%"%roundi(scan*100.0),"line":"CATCH IT: ROPE GUN = ITS SECRETS     SHOOT IT = ALARM"}
	if not plan.is_empty(): return {"title":"%s IN %d s"%["THEIR PLAN: %d MACHINES"%plan.count if plan.knows else "THE HUNT COMES: %d MACHINES"%plan.count,ceili(plan.left)],"line":director().READY[director()._best_weapon()]}
	return {}

func _hunt(delta: float) -> void:
	var out: Array = director().robots()
	if _fight:
		if not out.is_empty(): return
		_fight = false;_cool = 240.0
		_say(BEATEN[clampi(alert-1,0,2)])
		if alert>=3: alert = 0;director().next_raid = 600.0;director()._give({"Medkit":1,"Power Cell":2,"Ammo Clip":3})
		else: director().next_raid = randf_range(170.0,260.0)
		player.call("_queue_save");return
	if plan.is_empty(): return
	if not out.is_empty() or director().titan()!=null or director().stand_down>0.0 or director()._under_ground() or director()._hidden(): return
	plan.left -= delta
	if plan.left>0.0 or player.is_swimming: return
	# Machines that got no picture of him shoot wide.
	if director().raid(int(plan.count),1.7 if plan.knows else 1.0)>0: _fight = true
	plan = {}

func _process(delta: float) -> void:
	_clock += delta
	if not player.restoration_complete: return
	if not director()._blocked():
		peace = maxf(0.0,peace-delta);_watch(delta);_hunt(delta)
		if alert>0 and plan.is_empty() and not _fight and not spying():
			_cool -= delta
			if _cool<=0.0: alert -= 1;_cool = 240.0
	var before := _shown
	_shown = maxf(0.0,_shown-delta)
	if _shown>0.0 or before>0.0 or alert>0 or spying(): queue_redraw()

# ----------------------------------------------------------------- the map
func open() -> void: _shown = SHOWN;_clock = 0.0
func close() -> void: _shown = 0.0;panel = Rect2();way = Rect2();queue_redraw()

func _input(event: InputEvent) -> void:
	if not panel.has_area() or _shown<=0.0: return
	var at := Vector2.INF
	if event is InputEventScreenTouch and event.pressed: at = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE: at = event.position
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ENTER: at = way.get_center()
	if at==Vector2.INF or not panel.has_point(at): return
	get_viewport().set_input_as_handled()
	if way.has_point(at) and place().is_finite(): player.get_node("CanvasLayer/NovaPointer").put_mark(place())
	close()

func _word(text: String, at: Vector2, px: int, tint: Color, middle: bool = false) -> void:
	var font := ThemeDB.fallback_font
	if middle: at.x -= font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

func _draw() -> void:
	panel = Rect2();way = Rect2()
	if director()._blocked(): return
	var unit := clampf(size.y/720.0,.8,1.5)
	if alert>0 and _shown<=0.0:
		# How awake AEON is: three small eyes under the top edge.
		for index in 3:
			var at := Vector2(size.x*.5+(index-1)*20.0*unit,92.0*unit);var lit := index<alert
			draw_circle(at,5.5*unit,Color(RED,.55+.45*sin(_clock*4.0+index) if lit else .0));draw_arc(at,6.5*unit,0,TAU,18,Color(RED,.8 if lit else .35),1.5*unit,true)
	if spying() and scan>0.0:
		var bar := Rect2(size.x*.5-120*unit,164*unit,240*unit,6*unit);draw_rect(bar,Color(0,.05,.08,.7));draw_rect(Rect2(bar.position,Vector2(bar.size.x*scan,bar.size.y)),ICE.lerp(RED,scan))
	if _shown<=0.0: return
	var on := clampf(minf((SHOWN-_shown)*2.5,_shown*2.0),0.0,1.0);var wide := minf(size.x*.62,820*unit);var box := Rect2((size.x-wide)*.5,size.y*.16,wide,size.y*.60)
	box = box.grow_individual(0,-(1.0-on)*box.size.y*.48,0,-(1.0-on)*box.size.y*.48);panel = box
	draw_rect(box,Color(.01,.07,.11,.86*on));draw_rect(box,Color(ICE,.75*on),false,2*unit)
	if on<.95: return
	var chart := Rect2(box.position+Vector2(14,44)*unit,Vector2(box.size.x*.56,box.size.y-60*unit))
	_word("NOVA · WHAT THE SCOUT KNEW",box.position+Vector2(16,28)*unit,roundi(17*unit),ICE)
	for step in 9:
		draw_line(chart.position+Vector2(chart.size.x*step/8.0,0),chart.position+Vector2(chart.size.x*step/8.0,chart.size.y),Color(ICE,.12),1)
		draw_line(chart.position+Vector2(0,chart.size.y*step/8.0),chart.position+Vector2(chart.size.x,chart.size.y*step/8.0),Color(ICE,.12),1)
	var known: Dictionary = player.get_node("IslandMissions").islands();var here := player.global_position;var reach := 60.0
	for label in known: reach = maxf(reach,maxf(absf(known[label].global_position.x-here.x),absf(known[label].global_position.z-here.z)))
	var scale_ := minf(chart.size.x,chart.size.y)*.44/reach
	var spot := func(at: Vector3) -> Vector2: return chart.get_center()+Vector2(at.x-here.x,at.z-here.z)*scale_
	for label in known:
		var at: Vector2 = spot.call(known[label].global_position);var bad: bool = label==origin
		draw_circle(at,(8.0 if bad else 6.0)*unit,Color(RED if bad else Color(.55,.80,.60),.9));_word(label,at+Vector2(0,22)*unit,roundi(12*unit),RED if bad else Color(.75,.92,.95,.85),true)
		if bad: draw_arc(at,(12+fmod(_clock*16.0,22.0))*unit,0,TAU,28,Color(RED,1.0-fmod(_clock*16.0,22.0)/22.0),2*unit,true)
	var me := chart.get_center();draw_circle(me,6*unit,Color(.45,1,.6));_word("YOU",me+Vector2(0,-11)*unit,roundi(12*unit),Color(.6,1,.7),true)
	if place().is_finite():
		# Its way here, dash by dash, and the scout itself flying along it.
		var from: Vector2 = spot.call(place())
		for dash in 16: draw_line(from.lerp(me,dash/16.0),from.lerp(me,(dash+.55)/16.0),Color(1,.7,.3,.75),2*unit,true)
		var eye := from.lerp(me,fmod(_clock*.22,1.0));draw_circle(eye,4.5*unit,Color(1,.85,.4));draw_arc(eye,8*unit,0,TAU,14,Color(1,.7,.3,.8),1.5*unit,true)
	var left := Vector2(chart.end.x+18*unit,chart.position.y+18*unit);var px := roundi(14*unit)
	var rows := [["CAME FROM",origin.to_upper(),RED],["WHAT IS THERE","1 relay · %d scouts · %d walkers"%[2+alert,1+int(alert>1)],Color.WHITE],
		["THEIR PLAN","%d machines in %d s"%[plan.count,ceili(plan.left)] if not plan.is_empty() else "They are here!",Color(1,.75,.4)],
		["WHAT YOU CAN DO","Hack the relay there:",Color(.6,1,.7)],["","no hunts for a long time.",Color(.6,1,.7)]]
	for row in rows:
		if row[0]!="": _word(row[0],left,roundi(11*unit),Color(ICE,.8));left.y += 18*unit
		_word(row[1],left,px,row[2]);left.y += (22 if row[0]=="WHAT YOU CAN DO" else 30)*unit
	way = Rect2(Vector2(chart.end.x+14*unit,box.end.y-58*unit),Vector2(box.end.x-chart.end.x-28*unit,44*unit))
	draw_rect(way,Color(.08,.42,.50,.95));draw_rect(way,ICE,false,1.5*unit);_word("SHOW ME THE WAY",way.get_center()+Vector2(0,5)*unit,px,Color.WHITE,true)
	_word("tap to close",Vector2(box.end.x-74*unit,box.position.y+26*unit),roundi(11*unit),Color(ICE,.7))
