extends Node
## Records what is on the screen, with the game's sound, when he asks NOVA for it.
## The picture is made small on the graphics chip and fetched without waiting for
## it; tools/nova_voice (Film.java) writes the MP4 with the phone's own video
## chip and puts it into the gallery, Movies/Ocean Survival. Only on Android.
signal told(what: String, name: String)
const LIST := "user://nova_films.json"
const LONGEST := 600.0               # seconds; then it is saved by itself
var films: Array = []                # {"name","uri","seconds"}
var title := ""
var seconds := 0.0
var _maker: Variant = null
var _state := ""                     # "", "on", "saving"
var _view: SubViewport
var _ear: AudioEffectCapture
var _next := 0.0
var _rate := 15
var _flying := 0                     # pictures on their way back from the chip

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	var there: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST)) if FileAccess.file_exists(LIST) else null
	if there is Array: for one in there: if one is Dictionary and one.get("name") is String and one.get("uri") is String: films.append(one)

func on() -> bool: return _state=="on"
func _keep() -> void:
	while films.size()>60: films.pop_front()
	var to := FileAccess.open(LIST,FileAccess.WRITE);if to!=null: to.store_string(JSON.stringify(films))
static func clean(name: String) -> String:
	var out := "";for letter in name.strip_edges().left(48): out += "" if letter in "\\/:*?\"<>|\n\r\t" else letter
	return out.strip_edges()
## A name no other film has.
func _free(name: String) -> String:
	name = clean(name)
	if name.is_empty(): name = "Ocean Survival %d"%(films.size()+1)
	var out := name;var turn := 2
	while films.any(func(one: Dictionary) -> bool: return str(one.name).to_lower()==out.to_lower()): out = "%s %d"%[name,turn];turn += 1
	return out

## "" when it runs, or why not: "on", "space", "phone".
func start(name: String) -> String:
	if _state=="on": return "on"
	if _state=="saving": return "on"
	if not OS.has_feature("android") or not Engine.has_singleton("JavaClassWrapper"): return "phone"
	if _maker==null: _maker = Engine.get_singleton("JavaClassWrapper").wrap("nova.ears.Film")
	if _maker==null: return "phone"
	title = _free(name)
	var small := GameSettings.low_memory_device();var screen := Vector2(get_viewport().get_visible_rect().size)
	var high := 360 if small else 540;var wide := clampi(roundi(high*screen.x/maxf(screen.y,1.0)/16.0)*16,480,1280)
	high = high/8*8;_rate = 12 if small else 18
	if not bool(_maker.start(title,wide,high,_rate,1600000 if small else 3500000,int(AudioServer.get_mix_rate()))):
		return "space" if str(_maker.told())=="?space" else "phone"
	_view = SubViewport.new();_view.size = Vector2i(wide,high);_view.disable_3d = true;_view.render_target_update_mode = SubViewport.UPDATE_DISABLED;_view.transparent_bg = false
	var sheet := TextureRect.new();sheet.texture = get_tree().root.get_texture();sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE;sheet.stretch_mode = TextureRect.STRETCH_SCALE;sheet.size = Vector2(wide,high)
	sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR;_view.add_child(sheet);add_child(_view)
	_ear = AudioEffectCapture.new();_ear.buffer_length = .6;AudioServer.add_bus_effect(0,_ear)
	_state = "on";seconds = 0.0;_next = 0.0;_flying = 0;set_process(true)
	return ""

func stop() -> void:
	if _state!="on": return
	_state = "saving";_maker.stop();_close()
func _close() -> void:
	if _view!=null: _view.queue_free();_view = null
	for at in range(AudioServer.get_bus_effect_count(0)-1,-1,-1): if AudioServer.get_bus_effect(0,at)==_ear: AudioServer.remove_bus_effect(0,at)
	_ear = null

func rename(name: String) -> bool:
	name = clean(name)
	if name.is_empty(): return false
	if _state!="": title = _free(name);_maker.name(title);return true
	if films.is_empty(): return false
	films[-1].name = "";title = _free(name);films[-1].name = title;_keep();return true

func search(name: String) -> Dictionary:
	if films.is_empty(): return {}
	if name.strip_edges().is_empty(): return films[-1] if films.size()==1 else {}
	for at in range(films.size()-1,-1,-1): if name.to_lower() in str(films[at].name).to_lower() or str(films[at].name).to_lower() in name.to_lower(): return films[at]
	return {}
func show_film(one: Dictionary) -> bool:
	if _maker==null and OS.has_feature("android") and Engine.has_singleton("JavaClassWrapper"): _maker = Engine.get_singleton("JavaClassWrapper").wrap("nova.ears.Film")
	return _maker!=null and bool(_maker.show(str(one.uri)))

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_GO_BACK_REQUEST,NOTIFICATION_EXIT_TREE] and _state=="on": stop()

func _process(delta: float) -> void:
	if _state=="saving":
		var end := str(_maker.told())
		if end=="saving" or end=="on": return
		_state = "";set_process(false)
		if end.begins_with("done|"):
			films.append({"name":title,"uri":end.get_slice("|",2),"seconds":int(seconds)});_keep();told.emit("done",title)
		else: told.emit("full" if "ENOSPC" in end or "space" in end.to_lower() else "lost",title)
		return
	if _state!="on": return
	seconds += delta
	if seconds>LONGEST or str(_maker.told())!="on": stop();return
	var there := _ear.get_frames_available()
	if there>=2048: _maker.sound(_ear.get_buffer(there).to_byte_array())
	_next -= delta
	if _next>0.0 or _flying>1: return
	_next = maxf(_next+1.0/_rate,-.05)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_fetch.call_deferred(int(seconds*1000.0))

func _fetch(at: int) -> void:
	await RenderingServer.frame_post_draw
	if _state!="on" or _view==null: return
	var device := RenderingServer.get_rendering_device()
	if device==null: _maker.frame(_view.get_texture().get_image().get_data(),at);return
	var chip := RenderingServer.texture_get_rd_texture(_view.get_texture().get_rid())
	if not chip.is_valid(): return
	_flying += 1
	if device.texture_get_data_async(chip,0,func(data: PackedByteArray) -> void: _landed.call_deferred(data,at))!=OK: _flying -= 1
func _landed(data: PackedByteArray, at: int) -> void:
	_flying = maxi(0,_flying-1)
	if _state=="on": _maker.frame(data,at)
