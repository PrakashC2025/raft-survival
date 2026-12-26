extends Control
## Fight overlay: ammunition ring round the reticle, hit markers, damage
## numbers, machine health, off-screen threats, damage direction, suit power,
## boss bar and the radio panel that carries the story. It never takes input
## and redraws only while something on it is moving.
const TAMIL := preload("res://scripts/nova_tamil.gd")
const LETTERS := preload("res://scripts/nova_letters.gd")
const UI := preload("res://scripts/ui_surface.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const CYAN := Color(.36,.88,1.0)
const WARM := Color(1.0,.80,.40)
const HOT := Color(1.0,.27,.16)
const VOICES := {"NOVA":CYAN,"KAVAL":Color(.45,.72,1.0),"MIRA":Color(1.0,.76,.42),"AEON":HOT,"YOU":Color(.85,.90,.88)}
var voices: Node               # scripts/voice_box.gd
var player: CharacterBody3D
var _marker := 0.0
var _marker_kill := false
var _marker_crit := false
var _numbers: Array[Dictionary] = []
var _hurts: Array[Dictionary] = []
var _sting := 0.0            # red edge after any sharp loss of health: a bite, a fall, fire
var _health_was := -1.0
var _seen: Dictionary = {}
var _banner := ""
var _banner_sub := ""
var _banner_left := 0.0
var _banner_time := 1.0
var _feed: Array[Dictionary] = []
var _lines: Array[Dictionary] = []
var _line_age := 0.0
var _boss_shown := 0.0
var _boss_trail := 1.0
var _pulse := 0.0
var _was_live := false
var _card := ""                 # big serif title of a boss act
var _card_sub := ""
var _card_left := 0.0
var _hint := ""
var _hint_sub := ""
var _hint_left := 0.0
var _foes: Array[Node3D] = []
var _bars: Array[Dictionary] = []
var _quiet := false
var _look_wait := 0.0
var _look_at := 0
var _ray := PhysicsRayQueryParameters3D.new()
static var _serif: FontVariation
const GOLD := Color(.86,.70,.40)

## Spaced capitals for titles, from the phone's own serif.
static func serif() -> Font:
	if _serif==null:
		var base := SystemFont.new();base.font_names = PackedStringArray(["Noto Serif","DejaVu Serif","Liberation Serif","Georgia","serif"]);base.font_weight = 500
		_serif = FontVariation.new();_serif.base_font = base;_serif.spacing_glyph = 4
	return _serif

func card(title: String, sub: String = "", seconds: float = 3.4) -> void:
	_card = title;_card_sub = "";_card_left = seconds
	_hint = title;_hint_sub = sub;_hint_left = seconds+9.0
var _suit_shown := 0.0

func _ready() -> void:
	name = "CombatHUD"
	voices = preload("res://scripts/voice_box.gd").new();add_child(voices)
	for index in 10: _bars.append({"id":0,"shown":0.0,"trail":1.0,"clear":false})
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player = get_parent().get_parent() as CharacterBody3D

# ------------------------------------------------------------------ events
func hit(robot: Node3D, amount: float, critical: bool, killed: bool) -> void:
	_marker = 1.0;_marker_kill = killed;_marker_crit = critical
	_seen[robot.get_instance_id()] = 4.0
	if _numbers.size()>14: _numbers.pop_front()
	_numbers.append({"at":robot.chest()+Vector3(randf_range(-.3,.3),.45,0),"text":str(roundi(amount)),"crit":critical,"age":0.0,"side":randf_range(-1,1)})

## The same small number for an animal, a tree or a bare hit point.
func number(at: Vector3, amount: float) -> void:
	_marker = maxf(_marker,.7);_marker_kill = false;_marker_crit = false
	if _numbers.size()>14: _numbers.pop_front()
	_numbers.append({"at":at+Vector3(randf_range(-.2,.2),.35,0),"text":str(roundi(amount)),"crit":false,"age":0.0,"side":randf_range(-1,1)})

func hurt(from: Vector3, amount: float, zone: String = "body") -> void:
	if zone=="head": warn("HEAD HIT","KEEP MOVING",.8)
	_hurts.append({"from":from,"left":1.1,"force":clampf(amount/10.0,.4,1.0)})
	if _hurts.size()>5: _hurts.pop_front()

func downed(kind: String, loot: Dictionary) -> void:
	var parts: PackedStringArray = []
	for item in loot: parts.append("+%d %s"%[int(loot[item]),str(item).to_upper()])
	_feed.append({"text":kind+" DESTROYED","sub":"  ".join(parts),"left":3.6})
	if _feed.size()>3: _feed.pop_front()

func warn(title: String, sub: String = "", seconds: float = 3.0) -> void:
	_banner = title;_banner_sub = sub;_banner_left = seconds;_banner_time = seconds

## `answer`: she was asked. It goes before what still waits, and also in a boss fight.
var _told := {}
func say(who: String, text: String, seconds: float = 0.0, answer: bool = false) -> void:
	if _lines.size()>9 and not answer: return
	if not answer:
		# Whoever keeps hitting the same gate has heard it. It is said again only
		# after he has let it be for a while.
		var now := Time.get_ticks_msec()*.001;var before: float = _told.get(text,-1e9);_told[text] = now
		if now-before<20.0: return
		if _told.size()>40: _told = {text:now}
	# Tamil letters are only for the phone's voice; he reads English ones.
	var aloud := text;text = LETTERS.latin(text)
	# A spoken line lasts as long as its clips, which are loaded ahead of its turn.
	var clips: PackedStringArray = voices.parts(who,aloud) if voices.on() and not _dumb(who) else PackedStringArray()
	var clip: String = "" if clips.is_empty() else clips[0]
	var read := 1.9+text.length()*.056
	if not clip.is_empty():
		voices.prepare(clip)
		read = voices.long(clips)+.45
		if answer or TAMIL.script(aloud): read += voices.left(who,aloud).length()*.08
	var at := _lines.size()
	if answer:
		at = 0
		while at<_lines.size() and (bool(_lines[at].spoken) or bool(_lines[at].answer)): at += 1
	_lines.insert(at,{"answer":answer,"clips":clips,"who":who,"text":text,"time":maxf(seconds,read) if not clip.is_empty() else (seconds if seconds>0.0 else read),"clip":clip,"aloud":aloud,"spoken":false})
	if _lines.size()==1: _line_age = 0.0;_chirp()

## Speech starts with the first moment its line is really on the screen.
func _speak_line() -> void:
	if _lines[0].get("spoken",true): return
	_lines[0].spoken = true
	var aloud := str(_lines[0].get("aloud",""))
	if _dumb(_lines[0].who): return
	if _lines[0].clips.is_empty() and (TAMIL.script(aloud) or bool(_lines[0].get("answer",false))): voices.read(_lines[0].who,aloud)
	else:
		voices.speak_all(_lines[0].who,_lines[0].clips)
		if not _lines[0].clips.is_empty() and (bool(_lines[0].get("answer",false)) or TAMIL.script(aloud)): voices.after = voices.left(_lines[0].who,aloud)
## NOVA was hit too hard, or is empty: her words are only written until he helps her.
func _dumb(who: String) -> bool:
	if who=="NOVA" and not GameSettings.nova_sound: return true      # the speaker button beside the microphone
	if who!="NOVA" or not is_instance_valid(player): return false
	var director := player.get_node_or_null("RobotDirector");var nova: Node = director.nova() if director!=null else null
	return is_instance_valid(nova) and nova.mute()
func mouth(who: String) -> float: return voices.mouth_of(who)

## The machines about, looked up ten times a second, and whether each can be seen:
## one ray at a time, so the bars over their heads cost the phone nothing.
func _watch(director: Node, delta: float) -> void:
	_look_wait -= delta
	if director!=null and _look_wait<=0.0:
		_look_wait = .10;_foes = director.robots();_quiet = director.titan()!=null
		var camera := player.camera as Camera3D
		if not _foes.is_empty() and camera!=null and camera.is_inside_tree():
			_look_at = (_look_at+1)%_foes.size();var foe: Node3D = _foes[_look_at];var bar := _bar_for(foe)
			if not bar.is_empty():
				_ray.from = camera.global_position;_ray.to = _over(foe);_ray.collision_mask = 1
				_ray.exclude = foe.blind_rids() if foe.has_method("is_titan") else [player.get_rid(),foe.get_rid()]
				bar.clear = _ray.from.distance_to(_ray.to)>.1 and player.get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()
	for bar in _bars:
		if bar.id==0: continue
		var foe: Node3D = null
		for found in _foes:
			if is_instance_valid(found) and found.get_instance_id()==bar.id: foe = found
		var want := 0.0
		if foe!=null and not foe.dying:
			var far: float = foe.global_position.distance_to(player.global_position)
			want = 1.0 if bar.clear and far<(60.0 if foe.has_method("is_titan") else 34.0) else 0.0
			bar.trail = maxf(_life(foe),bar.trail-delta*.22)
		bar.shown = move_toward(bar.shown,want,delta*4.0)
		if foe==null and bar.shown<=0.0: bar.id = 0

func _bar_for(foe: Node3D) -> Dictionary:
	var free: Dictionary = {}
	for bar in _bars:
		if bar.id==foe.get_instance_id(): return bar
		if bar.id==0: free = bar
	if not free.is_empty(): free.id = foe.get_instance_id();free.shown = 0.0;free.trail = _life(foe);free.clear = false
	return free
static func _life(foe: Node3D) -> float: return clampf(foe.vigour() if foe.has_method("is_titan") else foe.health/foe.max_health,0,1)
static func _over(foe: Node3D) -> Vector3:
	if foe.has_method("is_titan"): return foe.head_at()+Vector3.UP*1.9*foe.size
	if foe.has_method("bar_at"): return foe.bar_at()
	return foe.chest()+Vector3.UP*{"Skimmer":.62,"Stalker":.95}.get(foe.species,1.75)

## An eye that fills: how sure a machine is that somebody is there.
func _draw_doubt(senses: RefCounted, at: Vector2, unit: float) -> void:
	var tint := HOT if senses.mind in ["sure","search"] else Color(1,.62,.18) if senses.mind=="check" else Color(1,.92,.45)
	var round := 11.0*unit
	draw_circle(at,round,Color(0,.03,.05,.55))
	draw_arc(at,round,0,TAU,20,Color(1,1,1,.22),1.6*unit,true)
	if senses.doubt>.02: draw_arc(at,round,-PI*.5,-PI*.5+TAU*senses.doubt,20,tint,3.0*unit,true)
	var font := get_theme_default_font();var px := int(15*unit)
	var sign := "!" if senses.mind=="sure" else "?" if senses.doubt>.1 else "–"
	draw_string(font,at+Vector2(-font.get_string_size(sign,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5,px*.36),sign,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)
	if senses.line_left<=0.0: return
	px = int(13*unit)
	var span := font.get_string_size(senses.line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var from := at+Vector2(-span*.5,-round-6*unit);var shown := minf(1.0,senses.line_left*2.5)
	draw_string_outline(font,from,senses.line,HORIZONTAL_ALIGNMENT_LEFT,-1,px,int(4*unit),Color(0,0,0,.6*shown))
	draw_string(font,from,senses.line,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(tint,shown))

## A thin bar over a machine's head; the bosses carry their name as well.
func _draw_over(foe: Node3D, camera: Camera3D, unit: float) -> void:
	for bar in _bars:
		if bar.id!=foe.get_instance_id() or bar.shown<=.01: continue
		var at := _over(foe)
		if camera.is_position_behind(at): return
		var spot := camera.unproject_position(at);var giant: bool = foe.has_method("is_titan");var big: bool = giant or foe.species=="Warden"
		if big: spot.y = maxf(spot.y,96.0*unit)       # a tall one stays under the bar at the top
		if not Rect2(Vector2.ZERO,size).grow(-14*unit).has_point(spot): return
		var far: float = foe.global_position.distance_to(player.global_position)
		var wide := lerpf(150.0 if big else 70.0,96.0 if big else 42.0,clampf(far/40.0,0,1))*unit;var high := (6.0 if big else 4.5)*unit
		var box := Rect2(spot-Vector2(wide*.5,high),Vector2(wide,high));var value := _life(foe)
		draw_rect(box.grow(1.5*unit),Color(0,.01,.02,.66*bar.shown))
		if bar.trail>value: draw_rect(Rect2(box.position,Vector2(wide*bar.trail,high)),Color(1,1,1,.6*bar.shown))
		draw_rect(Rect2(box.position,Vector2(wide*value,high)),Color(HOT if value>.3 else WARM,bar.shown))
		draw_rect(Rect2(box.position,Vector2(wide*value,high*.35)),Color(1,1,1,.25*bar.shown))
		if big: _text(str(foe.spec().name) if giant else "THE WARDEN",spot-Vector2(0,high+6*unit),int(13*unit),Color(1,.95,.88,.95*bar.shown),.5)
		return

## A new question makes the rest of the old answer worthless.
func hush_answers() -> void:
	if not _lines.is_empty() and bool(_lines[0].answer): voices.stop();_line_age = 0.0
	_lines = _lines.filter(func(line: Dictionary) -> bool: return not bool(line.answer))

## Somebody spoke into her words. An answer is over; a line of the story waits
## and is said again afterwards.
var hold := false
func interrupt() -> void:
	if _lines.is_empty(): voices.stop();return
	if bool(_lines[0].answer): hush_answers();return
	voices.stop();_lines[0].spoken = false;_line_age = 0.0
func _held() -> bool: return (_quiet or hold) and not bool(_lines[0].answer)
func talking() -> bool: return not _lines.is_empty()
func _chirp() -> void:
	if is_instance_valid(player): player.call("play_world_sfx",CONTACT.pick("radio_open"),-16.0)

func _blocked() -> bool:
	var overlay := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return GameSettings.is_open or (overlay!=null and bool(overlay.call("gameplay_input_blocked")))

func _process(delta: float) -> void:
	if not is_instance_valid(player): return
	if size!=get_viewport_rect().size: size = get_viewport_rect().size
	_pulse += delta
	_marker = maxf(0.0,_marker-delta*3.6)
	_banner_left = maxf(0.0,_banner_left-delta)
	if not player.get_node("Cinematics").busy(): _card_left = maxf(0.0,_card_left-delta);_hint_left = maxf(0.0,_hint_left-delta)
	if _health_was-Stats.health>=3.0: _sting = clampf((_health_was-Stats.health)/14.0,.35,1.0)
	_health_was = Stats.health
	_sting = maxf(0.0,_sting-delta*1.3)
	_feel_health(delta)
	for list in [_numbers]:
		for index in range(list.size()-1,-1,-1):
			list[index].age += delta
			if list[index].age>.85: list.remove_at(index)
	for list in [_hurts,_feed]:
		for index in range(list.size()-1,-1,-1):
			list[index].left -= delta
			if list[index].left<=0.0: list.remove_at(index)
	for key in _seen.keys():
		_seen[key] -= delta
		if _seen[key]<=0.0: _seen.erase(key)
	var director := player.get_node_or_null("RobotDirector")
	_watch(director,delta)
	# The radio keeps quiet in a boss fight; what was not said yet comes after it.
	if not _lines.is_empty() and not _held() and not get_tree().root.has_node("WakeHandoff") and (not _blocked() or player.get_node("Cinematics").busy() or (bool(_lines[0].get("spoken",false)) and voices.speaking() and not get_tree().paused)):
		_speak_line()
		# The text comes with the voice, never before it, and never ends before it.
		if not (voices.waiting() and _line_age>.05): _line_age += delta
		if _line_age>float(_lines[0].time) and not (voices.speaking() and _line_age<float(_lines[0].time)+4.0):
			_lines.pop_front();_line_age = 0.0
			if not _lines.is_empty(): _chirp()
	var suit := player.get_node_or_null("ExoSuit")
	_suit_shown = move_toward(_suit_shown,1.0 if suit!=null and suit.active() else 0.0,delta*2.2)
	var guns := player.get_node_or_null("Firearms")
	_watch_beasts(delta)
	_wind = move_toward(_wind,(1.0 if suit!=null and suit.sonic else .45)*(suit.rush if suit!=null and suit.flying and suit.boosting else 0.0),delta*2.0) if suit!=null else 0.0
	var live: bool = _loss>0.0 or _gain>.01 or _wind>.02 or _sting>0.0 or not _beasts.is_empty() or _marker>0 or _banner_left>0 or _hint_left>0 or not _numbers.is_empty() or not _hurts.is_empty() or not _feed.is_empty() or not _lines.is_empty() \
		or _suit_shown>0 or (guns!=null and not guns.gun().is_empty()) or not _foes.is_empty()
	if live or _was_live: queue_redraw()
	_was_live = live

# ----------------------------------------------------------------- drawing
func _text(value: String, at: Vector2, px: int, color: Color, align: float = 0.0) -> void:
	var font := ThemeDB.fallback_font
	at.x -= font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*align
	draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,maxi(3,px/5),Color(0,.02,.03,color.a*.7))
	draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _draw() -> void:
	if not is_instance_valid(player) or _blocked() or Stats.health<=0.0: return
	var unit := clampf(size.y/720.0,.8,1.5)
	var centre := size*.5
	var reticle := player.get_node_or_null("CanvasLayer/Crosshair")
	if reticle!=null: centre.y += float(reticle.get("aim_vertical_offset"))
	var remote: Node = player.get_node("RobotArmy").remote
	if remote.on_screen: draw_set_transform_matrix(remote.screen.fit(size))
	if _wind>.02: _draw_wind(centre)
	_draw_hurts(centre,unit)
	_draw_suit(centre,unit)
	_draw_beasts(unit)
	_draw_robots(centre,unit)
	_draw_gun(centre,unit)
	_draw_marker(centre,unit)
	_draw_numbers(unit)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if _card_left<=0.0: _draw_banner(unit)
	_draw_card(unit)
	_draw_feed(unit)
	_draw_radio(unit)

func _draw_gun(centre: Vector2, unit: float) -> void:
	var guns := player.get_node_or_null("Firearms")
	if guns==null: return
	var item: String = guns.gun()
	if item.is_empty(): return
	var left: int = guns.rounds(item)
	var full: int = guns.magazine(item)
	var blue := item=="Arc Cannon"
	var tint := CYAN if blue else WARM
	var gap: float = lerpf(9.0,4.0,guns._aim_blend)*unit+(guns.bloom*13.0+guns.kick*4.0)*unit
	var ink := HOT if _aim_on_robot() else Color(1,1,1,.92)
	for way in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		draw_line(centre+way*gap,centre+way*(gap+8.0*unit),Color(0,0,0,.45),3.6*unit,true)
		draw_line(centre+way*gap,centre+way*(gap+8.0*unit),ink,1.8*unit,true)
	draw_circle(centre,1.5*unit,ink)
	# Magazine arc on the lower right of the reticle: one tick per round.
	var radius := 44.0*unit
	var from := deg_to_rad(-6.0)
	var to := deg_to_rad(66.0)
	if guns.reloading():
		draw_arc(centre,radius,from,to,30,Color(1,1,1,.14),4.0*unit,true)
		draw_arc(centre,radius,from,lerpf(from,to,guns.reload_fraction()),30,Color(1,1,1,.9),4.0*unit,true)
	else:
		var step := (to-from)/full
		for index in full:
			var on := index<left
			draw_arc(centre,radius,from+step*(index+.14),from+step*(index+.86),4,(HOT if left<=ceili(full*.25) else tint) if on else Color(1,1,1,.13),4.0*unit,true)
	var spot := centre+Vector2(58,30)*unit
	_text(str(left) if not guns.reloading() else "··",spot,int(25*unit),HOT if left==0 else Color.WHITE)
	var wide := ThemeDB.fallback_font.get_string_size(str(left),HORIZONTAL_ALIGNMENT_LEFT,-1,int(25*unit)).x
	_text("/ %d"%guns.reserve(item),spot+Vector2(wide+6*unit,0),int(14*unit),Color(.82,.88,.88,.85))
	if left==0 and not guns.reloading() and guns.reserve(item)==0: _text("NO AMMO",spot+Vector2(0,18)*unit,int(12*unit),HOT)

func _aim_on_robot() -> bool:
	var target: Variant = player.get("aim_collider")
	return bool(player.get("aim_valid")) and is_instance_valid(target) and target.is_in_group("robot")

func _draw_marker(centre: Vector2, unit: float) -> void:
	if _marker<=0.0: return
	var tint := HOT if _marker_kill else (WARM if _marker_crit else Color.WHITE)
	tint.a = minf(1.0,_marker*1.6)
	var reach := (9.0+(1.0-_marker)*5.0+(5.0 if _marker_kill else 0.0))*unit
	for way in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
		draw_line(centre+way*reach*.55,centre+way*reach*1.15,tint,(3.4 if _marker_kill else 2.4)*unit,true)

func _draw_numbers(unit: float) -> void:
	var camera := player.camera as Camera3D
	for entry in _numbers:
		if camera.is_position_behind(entry.at): continue
		var t: float = entry.age/.85
		var at := camera.unproject_position(entry.at)+Vector2(entry.side*24.0*t,-46.0*sqrt(t))*unit
		var tint := WARM if entry.crit else Color(1,1,1)
		tint.a = clampf((1.0-t)*2.2,0,1)
		var px := int((20 if entry.crit else 15)*unit*(1.0+.45*maxf(0.0,1.0-t*9.0)))
		_text(entry.text+("!" if entry.crit else ""),at,px,tint,.5)

func _bar(rect: Rect2, value: float, tint: Color, trail: float = -1.0) -> void:
	draw_rect(rect.grow(1.5),Color(0,.02,.03,.62))
	if trail>value: draw_rect(Rect2(rect.position,Vector2(rect.size.x*clampf(trail,0,1),rect.size.y)),Color(1,1,1,.55))
	draw_rect(Rect2(rect.position,Vector2(rect.size.x*clampf(value,0,1),rect.size.y)),tint)

## Air tearing past at full speed: streaks that run outwards from the middle.
var _wind := 0.0
func _draw_wind(centre: Vector2) -> void:
	var reach := size.length()*.56
	for index in roundi(lerpf(14.0,44.0,_wind)):
		var seed_of := fposmod(sin(index*91.7)*4375.5,1.0)
		var run := fposmod(_pulse*(1.6+1.8*_wind)+seed_of*7.0,1.0)
		var way := Vector2.from_angle(TAU*fposmod(index*.618+floorf(_pulse*(1.6+1.8*_wind)+seed_of*7.0)*.37,1.0))
		var from := lerpf(.42,1.0,run*run)
		draw_line(centre+way*reach*from,centre+way*reach*(from+.05+.16*_wind*run),Color(.92,.97,1.0,.42*_wind*smoothstep(0.0,.3,run)),1.0+2.2*run)

## Animals that can hurt the survivor carry a red health bar, day and night.
## Harmless ones (fish, crabs, turtles, birds) can be hunted but show none.
const BEAST_REACH := 26.0
const BEAST_TOP := {"Boar":1.05,"Crocodile":.85,"Shark":1.0}
var _beasts: Array = []              # [node, name]
var _beast_wait := 0.0
func _watch_beasts(delta: float) -> void:
	_beast_wait -= delta
	if _beast_wait>0.0: return
	_beast_wait = .3
	_beasts.clear()
	if not is_inside_tree() or player.camera==null: return
	var eye: Vector3 = (player.camera as Camera3D).global_position
	var sea := get_tree().get_first_node_in_group("ocean")
	var under: bool = sea!=null and float(sea.call("get_height",eye))>eye.y
	var near := []
	for group in ["huntable_animal","shark"]:
		for beast in get_tree().get_nodes_in_group(group):
			if not beast is Node3D or beast.is_in_group("robot") or not (beast as Node3D).is_visible_in_tree(): continue
			var kind := "Shark" if group=="shark" else str(beast.get("species"))
			if not BEAST_TOP.has(kind) or float(beast.health)<=0.0: continue
			var at := (beast as Node3D).global_position
			var far := at.distance_to(eye)
			if far>BEAST_REACH: continue
			# The sea surface hides what swims below it from someone above.
			if sea!=null and under!=(float(sea.call("get_height",at))-.35>at.y): continue
			near.append([far,beast,kind])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0]<b[0])
	var space := player.get_world_3d().direct_space_state
	for entry in near.slice(0,16):
		var top: Vector3 = entry[1].global_position+Vector3.UP*float(BEAST_TOP.get(entry[2],.6))
		var query := PhysicsRayQueryParameters3D.create(eye,top,1,[player.get_rid()])
		if space.intersect_ray(query).is_empty(): _beasts.append([entry[1],entry[2]])

func _draw_beasts(unit: float) -> void:
	var camera := player.camera as Camera3D
	for entry in _beasts:
		if not is_instance_valid(entry[0]) or not (entry[0] as Node3D).is_visible_in_tree(): continue
		var beast := entry[0] as Node3D
		var at := beast.global_position+Vector3.UP*float(BEAST_TOP.get(entry[1],.6))
		if camera.is_position_behind(at): continue
		var part: float = beast.health/(beast.max_health if entry[1]=="Shark" else beast.maximum_health())
		if part<=0.0: continue
		var near := 1.0-clampf(camera.global_position.distance_to(at)/BEAST_REACH,0,1)
		var wide := lerpf(26.0,60.0,near)*unit
		_bar(Rect2(camera.unproject_position(at)-Vector2(wide*.5,0),Vector2(wide,lerpf(3.0,5.0,near)*unit)),part,Color(.93,.10,.08))

func _draw_robots(centre: Vector2, unit: float) -> void:
	var director := player.get_node_or_null("RobotDirector")
	if director==null: return
	var camera := player.camera as Camera3D
	var boss: Node3D = null
	for robot in _foes:
		if not is_instance_valid(robot) or robot.dying: continue
		_draw_over(robot,camera,unit)
		if robot.species=="Warden" or robot.has_method("is_titan"): boss = robot
		if robot.has_method("is_titan"): continue
		var at: Vector3 = robot.chest()+Vector3.UP*(.62 if robot.species=="Skimmer" else .95)
		var spot := camera.unproject_position(at)
		var behind := camera.is_position_behind(at)
		var inside := not behind and Rect2(Vector2.ZERO,size).grow(-30*unit).has_point(spot)
		var senses: RefCounted = robot.get("senses")
		if senses!=null and not robot.watching and (senses.unaware() or senses.line_left>0.0):
			if inside: _draw_doubt(senses,spot-Vector2(0,20*unit),unit)
			if senses.unaware(): continue
		if inside:
			if robot.species=="Warden": continue
			var alert: bool = robot.charging()
			var mark := spot-Vector2(0,13*unit)
			var tint := Color(1,.92,.3) if alert and fmod(_pulse,.2)<.12 else HOT
			var s := (6.0 if alert else 4.2)*unit
			draw_colored_polygon(PackedVector2Array([mark+Vector2(-s,-s),mark+Vector2(s,-s),mark+Vector2(0,s*.7)]),tint)
		else:
			# Off screen: a chevron on a ring round the reticle, brighter while it charges.
			var local := camera.global_transform.affine_inverse()*at
			var way := Vector2(local.x,-local.y if not behind else absf(local.y)+absf(local.z)*.35).normalized()
			var ring := centre+way*minf(size.x,size.y)*.36
			var tip := way*11.0*unit
			var side := way.orthogonal()*9.0*unit
			var tint := Color(1,.92,.3) if robot.charging() and fmod(_pulse,.2)<.12 else Color(HOT,.9)
			draw_colored_polygon(PackedVector2Array([ring+tip,ring-tip*.5+side,ring-tip*.05,ring-tip*.5-side]),tint)
	_boss_shown = move_toward(_boss_shown,1.0 if boss!=null else 0.0,.05)
	# The weak point: a closing bracket on the core while a walker is in view.
	for robot in _foes:
		if not is_instance_valid(robot) or robot.dying: continue
		if robot.has_method("is_titan"):
			_draw_weak(robot,camera,unit);continue
		if robot.species=="Skimmer" or robot.global_position.distance_to(player.global_position)>30.0 or camera.is_position_behind(robot.core_point()): continue
		var core := camera.unproject_position(robot.core_point())
		var reach := clampf(230.0/maxf(3.0,robot.global_position.distance_to(player.global_position)),9.0,34.0)*unit*(1.0+.10*sin(_pulse*5.0))
		for quarter in 4: draw_arc(core,reach,quarter*PI/2+.35,quarter*PI/2+1.22,8,Color(WARM,.80),2.2*unit,true)
	if boss!=null:
		var value: float = boss.health/boss.max_health
		_boss_trail = maxf(value,_boss_trail-.0035)
		var wide := minf(size.x*.36,460*unit)
		var rect := Rect2(size.x*.5-wide*.5,46*unit,wide,9*unit)
		var giant: bool = boss.has_method("is_titan")
		var parts: Array = boss.bar() if giant else [clampf(value*4.0,0,1),clampf(value*4.0-1.0,0,1),clampf(value*4.0-2.0,0,1),clampf(value*4.0-3.0,0,1)]
		var molten: bool = not giant or boss.phase=="core"
		_boss_bar(rect.position.y,wide,str(boss.spec().name) if giant else "THE WARDEN",parts,Color(1.0,.42,.10) if molten else GOLD,
			str(boss.PHASES[boss.phase][0]) if giant else "RED CORE",boss.state_text() if giant else "",unit)
	else: _boss_trail = 1.0

## A thin segmented bar under the name; what must be broken stands on the
## left, how it stands on the right.
func _boss_bar(y: float, wide: float, title: String, parts: Array, tint: Color, left: String, right: String, unit: float) -> void:
	var font := serif()
	var shown := _boss_shown
	var px := int(19*unit)
	var span := font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var x := size.x*.5-wide*.5
	draw_string_outline(font,Vector2(size.x*.5-span*.5,y-9*unit),title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,int(4*unit),Color(0,0,0,.55*shown))
	draw_string(font,Vector2(size.x*.5-span*.5,y-9*unit),title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(.96,.90,.78,shown))
	var gap := 4.0*unit
	var each := (wide-gap*(parts.size()-1))/parts.size()
	var low := 5.0*unit
	for index in parts.size():
		var box := Rect2(x+index*(each+gap),y,each,low)
		draw_rect(box.grow(1.2*unit),Color(0,0,0,.60*shown))
		draw_rect(box,Color(.30,.27,.22,.65*shown))
		var full := each*clampf(float(parts[index]),0,1)
		draw_rect(Rect2(box.position,Vector2(full,low)),Color(tint,shown))
		draw_rect(Rect2(box.position,Vector2(full,low*.38)),Color(1,1,1,.22*shown))
	for side in [-1.0,1.0]:
		var tip := Vector2(size.x*.5+side*(wide*.5+11*unit),y+low*.5);var d := 4.5*unit
		draw_colored_polygon(PackedVector2Array([tip+Vector2(-d,0),tip+Vector2(0,-d),tip+Vector2(d,0),tip+Vector2(0,d)]),Color(GOLD,shown))
	_text(left,Vector2(x,y+20*unit),int(12*unit),Color(GOLD,shown))
	_text(right,Vector2(x+wide,y+20*unit),int(12*unit),Color(1,.62,.32,shown) if right in ["HATCH OPEN","OPEN","MALFUNCTION","STAGGERED"] else Color(.62,.80,1.0,shown) if right=="GUARD UP" else Color(.90,.88,.82,.9*shown),1.0)

## Round marks on what can be broken now, as if drawn on the stone.
func _draw_weak(beast: Node3D, camera: Camera3D, unit: float) -> void:
	if beast.act=="wake": return
	for at in beast.weak_points():
		if camera.is_position_behind(at): continue
		var far: float = maxf(2.0,at.distance_to(camera.global_position))
		var reach := clampf(330.0/far,13.0,54.0)*unit
		var spot := camera.unproject_position(at)
		draw_arc(spot,reach,0,TAU,48,Color(1,.93,.78,.85),1.8*unit,true)
		draw_arc(spot,reach*(1.16+.05*sin(_pulse*4.0)),_pulse*.8,_pulse*.8+1.5,16,Color(GOLD,.95),2.6*unit,true)
		draw_arc(spot,reach*(1.16+.05*sin(_pulse*4.0)),_pulse*.8+PI,_pulse*.8+PI+1.5,16,Color(GOLD,.95),2.6*unit,true)
		draw_circle(spot,2.2*unit,Color(1,.93,.78,.9))

func _draw_card(unit: float) -> void:
	var font := serif()
	if _card_left>0.0:
		var t := 3.4-_card_left
		var shown := smoothstep(0,.6,t)*smoothstep(0,.7,_card_left)
		var px := int(46*unit)
		var span := font.get_string_size(_card,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
		if span>size.x*.8: px = int(px*size.x*.8/span);span = size.x*.8
		var at := Vector2(size.x*.5-span*.5,size.y*.33)
		draw_string_outline(font,at,_card,HORIZONTAL_ALIGNMENT_LEFT,-1,px,int(8*unit),Color(0,0,0,.45*shown))
		draw_string(font,at,_card,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(.98,.92,.80,shown))
		var y := at.y+20*unit
		var arm := span*.42*shown
		for side in [-1.0,1.0]: draw_line(Vector2(size.x*.5+side*14*unit,y),Vector2(size.x*.5+side*(14*unit+arm),y),Color(GOLD,.8*shown),1.6*unit,true)
		var d := 6.0*unit
		draw_colored_polygon(PackedVector2Array([Vector2(size.x*.5-d,y),Vector2(size.x*.5,y-d),Vector2(size.x*.5+d,y),Vector2(size.x*.5,y+d)]),Color(GOLD,shown))
	if _hint_left<=0.0 or _card_left>0.0 or _hint_sub.is_empty(): return
	var fade := smoothstep(0,.5,_hint_left)*smoothstep(9.0,8.5,_hint_left)
	var wide := 292.0*unit
	var body := ThemeDB.fallback_font
	var small := int(14*unit)
	var high := body.get_multiline_string_size(_hint_sub,HORIZONTAL_ALIGNMENT_LEFT,wide-28*unit,small).y+48*unit
	var place := Rect2(18*unit,size.y*.30,wide,high)
	draw_rect(place,Color(.03,.028,.025,.62*fade))
	draw_line(place.position,place.position+Vector2(0,high),Color(GOLD,.9*fade),2.4*unit)
	draw_string(font,place.position+Vector2(14,23)*unit,_hint,HORIZONTAL_ALIGNMENT_LEFT,-1,int(15*unit),Color(GOLD,fade))
	draw_multiline_string(body,place.position+Vector2(14,44)*unit,_hint_sub,HORIZONTAL_ALIGNMENT_LEFT,wide-28*unit,small,-1,Color(.93,.91,.86,fade))

func _draw_hurts(centre: Vector2, unit: float) -> void:
	for entry in _hurts:
		var local: Vector3 = (player.camera as Camera3D).global_transform.affine_inverse()*Vector3(entry.from)
		var angle := atan2(local.z,local.x)
		var fade: float = clampf(entry.left/1.1,0,1)
		var radius := minf(size.x,size.y)*.27
		for ring in 5:
			draw_arc(centre,radius+ring*4.0*unit,angle-.34+ring*.045,angle+.34-ring*.045,22,Color(1,.12,.06,fade*entry.force*(.75-ring*.14)),4.4*unit,true)
	# Edges redden when health is low; a slow heartbeat, not a flash.
	var low := clampf((38.0-Stats.health)/38.0,0,1)
	var strength := low*(.30+.10*sin(_pulse*4.4))
	for entry in _hurts: strength = maxf(strength,minf(1.0,entry.left)*.62*entry.force)
	strength = maxf(strength,maxf(_sting*.55,smoothstep(0,1,_loss)*.62))
	if _gain>.01 and strength<=.05: _vignette(Color(.06,.62,.22,smoothstep(0,1,_gain)*.42),.15)
	if strength>.01: _vignette(Color(.58,.010,.0,strength),.17+.06*strength)

## Every loss of health reddens the edges with a light tremble, whatever caused
## it; every gain breathes in as soft green.
var _loss := 0.0
var _gain := 0.0
var _seen_health := -1.0
var _healed := 0.0
func _feel_health(delta: float) -> void:
	var now: float = Stats.health
	if _seen_health<0.0 or player.get("restoration_complete")!=true or now<=0.0: _seen_health = now;_loss = 0.0;_gain = 0.0;return
	var change := now-_seen_health;_seen_health = now
	_loss = maxf(0.0,_loss-delta*.95);_healed = maxf(0.0,_healed-delta)
	if change<-.001:
		var force := clampf(.42-change*.055,.42,1.0);_healed = 0.0
		if force>_loss+.12: player.get_node("RobotDirector").shake(clampf(.26-change*.02,.26,.62))
		_loss = maxf(_loss,force)
	elif change>.001: _healed = maxf(_healed,.7 if change<1.0 else 1.5);_glow = maxf(_glow,clampf(.34+change*.03,.34,1.0))
	if _healed<=0.0: _glow = 0.0
	_gain = lerpf(_gain,_glow*(.86+.14*sin(_pulse*2.6)) if _healed>0.0 else 0.0,1.0-exp(-delta*(3.2 if _healed>0.0 else 1.6)))
var _glow := 0.0

func _vignette(tint: Color, share: float) -> void:
	var clear := Color(tint,0.0)
	var d := Vector2(size.x*share,size.y*share*1.3)
	for quad in [[Vector2.ZERO,Vector2(size.x,0),size-Vector2(d.x,size.y-d.y),d],[Vector2(size.x,0),size,size-d,Vector2(size.x-d.x,d.y)],
			[size,Vector2(0,size.y),Vector2(d.x,size.y-d.y),size-d],[Vector2(0,size.y),Vector2.ZERO,d,Vector2(d.x,size.y-d.y)]]:
		draw_polygon(PackedVector2Array(quad),PackedColorArray([tint,tint,clear,clear]))

func _draw_suit(centre: Vector2, unit: float) -> void:
	if _suit_shown<=.01: return
	var suit := player.get_node("ExoSuit")
	var ease_in := smoothstep(0,1,_suit_shown)
	var tint: Color = CYAN if suit.energy>suit.CAPACITY*.2 else HOT
	# Power arc on the left of the reticle mirrors the magazine arc.
	var radius := 44.0*unit
	var from := deg_to_rad(186.0)
	var to := deg_to_rad(114.0)
	draw_arc(centre,radius,to,from,26,Color(1,1,1,.13*ease_in),4*unit,true)
	if suit.energy>1.0: draw_arc(centre,radius,lerpf(from,to,suit.energy/suit.CAPACITY),from,26,Color(tint,.95*ease_in),4*unit,true)
	_text("%d%%"%roundi(suit.energy/suit.CAPACITY*100.0),centre+Vector2(-58,30)*unit,int(14*unit),Color(tint,ease_in),1.0)
	if player.get_node("Firearms").gun().is_empty():
		# The suit can always fire, so its aim mark is always there.
		var ink := HOT if _aim_on_robot() else Color(CYAN,.95*ease_in)
		draw_circle(centre,2.6*unit,ink)
		for way in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]: draw_line(centre+way*8*unit,centre+way*17*unit,ink,2.4*unit,true)
	if int(player.cam_mode)!=0: return
	# First person looks out through the helmet: corner frame lines only.
	var edge := Color(CYAN,.42*ease_in)
	var inset := 14.0*unit+(1.0-ease_in)*60.0
	for corner in [Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]:
		var at := Vector2(lerpf(inset,size.x-inset,corner.x),lerpf(inset,size.y-inset,corner.y))
		var way := Vector2(1-2*corner.x,1-2*corner.y)
		draw_polyline(PackedVector2Array([at+Vector2(way.x*96*unit,0),at+Vector2(way.x*22*unit,0),at+Vector2(0,way.y*22*unit),at+Vector2(0,way.y*64*unit)]),edge,2*unit,true)

func _draw_banner(unit: float) -> void:
	if _banner_left<=0.0: return
	var t := _banner_time-_banner_left
	var shown := smoothstep(0,.18,t)*smoothstep(0,.35,_banner_left)
	var y := size.y*.255
	var wide := 330.0*unit*shown
	var middle := size.x*.5
	for band in [[-1.0,0.0],[0.0,1.0]]:
		draw_polygon(PackedVector2Array([Vector2(middle+wide*band[0],y-24*unit),Vector2(middle+wide*band[1],y-24*unit),Vector2(middle+wide*band[1],y+24*unit),Vector2(middle+wide*band[0],y+24*unit)]),
			PackedColorArray([Color(.35,.02,.0,0 if band[0]<0 else .62),Color(.35,.02,.0,.62 if band[0]<0 else 0.0),Color(.35,.02,.0,.62 if band[0]<0 else 0.0),Color(.35,.02,.0,0 if band[0]<0 else .62)]))
	_text(_banner,Vector2(middle,y+(1 if not _banner_sub.is_empty() else 7)*unit),int(22*unit),Color(1,.86,.78,shown),.5)
	if not _banner_sub.is_empty(): _text(_banner_sub,Vector2(middle,y+17*unit),int(12*unit),Color(1,.66,.52,shown),.5)

func _draw_feed(unit: float) -> void:
	var y := size.y*.5+92*unit
	for index in _feed.size():
		var entry := _feed[_feed.size()-1-index]
		var fade := clampf(float(entry.left),0,1)*(1.0-index*.32)
		_text(entry.text,Vector2(size.x*.5,y),int(15*unit),Color(1,.9,.72,fade),.5)
		_text(entry.sub,Vector2(size.x*.5,y+16*unit),int(12*unit),Color(.62,.95,.84,fade),.5)
		y += 38*unit

func _draw_radio(unit: float) -> void:
	if _lines.is_empty() or _held(): return
	var line := _lines[0]
	var tint: Color = VOICES.get(line.who,Color.WHITE)
	var shown := smoothstep(0,.22,_line_age)*smoothstep(0,.25,float(line.time)-_line_age)
	var wide := minf(size.x*.42,520*unit)
	var font := ThemeDB.fallback_font
	var px := int(15*unit)
	var text_wide := wide-92*unit
	var tall := maxf(70*unit,font.get_multiline_string_size(line.text,HORIZONTAL_ALIGNMENT_LEFT,text_wide,px).y+38*unit)
	var top := (66.0 if _boss_shown>0 else 16.0)*unit
	var rect := Rect2(size.x*.5-wide*.5,top-(1.0-shown)*18*unit,wide,tall)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(.018,.045,.055,.86*shown)
	box.set_corner_radius_all(int(12*unit))
	box.border_color = Color(tint,.55*shown)
	box.border_width_left = int(4*unit)
	box.corner_detail = 6
	var old_set: bool = str(line.who)=="STATIC"
	if old_set:
		# A far, broken signal comes in on a battered handset: paint, screws, static.
		box.bg_color = Color(.105,.088,.060,.93*shown);box.border_color = Color(.42,.33,.20,shown);box.set_border_width_all(int(2*unit));box.set_corner_radius_all(int(6*unit))
	draw_style_box(box,rect)
	if old_set:
		for corner in [Vector2(8,8),Vector2(wide/unit-8,8),Vector2(8,tall/unit-8),Vector2(wide/unit-8,tall/unit-8)]: draw_circle(rect.position+corner*unit,2.2*unit,Color(.55,.46,.32,shown))
		var needle := PackedVector2Array()
		for step in 27: needle.append(rect.position+Vector2(wide-(96-step*3)*unit,17*unit+sin(step*1.9+_pulse*31.0)*(5.0 if _line_age*46.0<line.text.length() else 1.0)*unit*sin(step*.12)))
		draw_polyline(needle,Color(1.0,.66,.24,.8*shown),1.4*unit,true)
	_portrait(rect.position+Vector2(42,tall/unit*.5)*unit,25*unit,str(line.who),tint,shown)
	_text(line.who,rect.position+Vector2(80,21)*unit,int(12*unit),Color(tint,shown))
	# With a voice the letters keep pace with the words.
	var pace := 46.0 if str(line.get("clip","")).is_empty() else maxf(18.0,line.text.length()/maxf(.5,float(line.time)-.9))
	var letters := mini(line.text.length(),int(_line_age*pace))
	_paragraph(line.text,letters,rect.position+Vector2(80,40)*unit,text_wide,px,Color(.94,.97,.96,shown))

## Word-wrapped text typed out letter by letter without re-flowing.
func _paragraph(text: String, letters: int, at: Vector2, wide: float, px: int, tint: Color) -> void:
	var font := ThemeDB.fallback_font
	var row := ""
	var used := 0
	for word in text.split(" "):
		var trial := word if row.is_empty() else row+" "+word
		if font.get_string_size(trial,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>wide and not row.is_empty():
			draw_string(font,at,row.left(maxi(0,letters-used)),HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)
			used += row.length()+1
			at.y += px*1.32
			row = word
		else: row = trial
	draw_string(font,at,row.left(maxi(0,letters-used)),HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

func _portrait(at: Vector2, radius: float, who: String, tint: Color, shown: float) -> void:
	draw_circle(at,radius,Color(tint.r*.13,tint.g*.13,tint.b*.13,shown))
	draw_arc(at,radius,0,TAU,40,Color(tint,.85*shown),1.8,true)
	var heard: bool = not str(_lines[0].get("clip","")).is_empty()
	var speak: float = voices.mouth() if heard else .5+.5*sin(_line_age*17.0)*sin(_line_age*6.3)
	var ink := Color(tint,shown)
	match who:
		"AEON":
			draw_arc(at,radius*.62,_line_age,_line_age+4.6,30,Color(ink,.5*shown),1.6,true)
			draw_circle(at,radius*(.24+.10*speak),ink)
			draw_circle(at,radius*.10,Color(1,1,1,shown))
		"NOVA":
			for side in [-1.0,1.0]:
				draw_arc(at+Vector2(side*radius*.52,-radius*.08),radius*.24,0,TAU,18,ink,1.8,true)
			draw_circle(at,radius*.36,ink)
			draw_circle(at,radius*.30,Color(.02,.05,.07,shown))
			for side in [-1.0,1.0]: draw_circle(at+Vector2(side*radius*.13,-radius*.05),radius*.065,ink)
			draw_line(at+Vector2(-radius*.10,radius*.13),at+Vector2(radius*.10,radius*.13),ink,maxf(1.2,radius*.16*speak))
		"MIRA":
			draw_circle(at+Vector2(0,-radius*.14),radius*.27,ink)
			draw_circle(at+Vector2(0,-radius*.02),radius*(.03+.07*speak),Color(.35,.08,.06,shown))
			draw_arc(at+Vector2(0,-radius*.16),radius*.33,PI*.95,TAU*1.03,20,Color(.35,.17,.08,shown),radius*.16,true)
			draw_colored_polygon(PackedVector2Array([at+Vector2(-radius*.46,radius*.58),at+Vector2(-radius*.26,radius*.18),at+Vector2(radius*.26,radius*.18),at+Vector2(radius*.46,radius*.58)]),ink)
		_:
			for bar in 5:
				var tall := radius*(.12+(.62*speak*(.55+.45*absf(sin(_line_age*9.0+bar*1.7))) if heard else .5*absf(sin(_line_age*9.0+bar*1.7))))
				draw_line(at+Vector2((bar-2)*radius*.24,-tall),at+Vector2((bar-2)*radius*.24,tall),ink,2.6,true)
