extends Node
## NOVA's recordings: the opening film, one for every story chapter reached and
## one for every great machine beaten. The list comes from the story progress,
## so older saves have theirs too. A recording is a small picture taken in the
## moment (320x180, written by a worker) and the words that were said, spoken
## and captioned again over a slow camera drift. Deleting hides it; it can be
## brought back until the save itself is gone.
const RADIO := preload("res://scripts/story_radio.gd")
const FOLDER := "user://recordings/"
const PICTURE := Vector2i(320,180)
const FALLBACK := "res://video/intro_arrival.jpg"
var player: CharacterBody3D
var deleted := {}
var screen: Control
var _busy_picture := false
var _queue: Array[String] = []
var _known := -1
var _fallen := -1
var _wait := 0.0

func _ready() -> void: name = "Recordings"
func progress() -> Node: return player.get_node("SurvivalProgression")

static func file_of(id: String) -> String: return FOLDER+id.sha1_text().left(16)+".jpg"
## What the scouts remembered: a chip falls out of some of them (data_cores.gd).
const CORES := [
	["WHAT THE SCOUT SAW",[
		"This is what it saw. Water, water, and then one small raft. It wrote one word next to you. It wrote, loud.", ## voice: NOVA
		"So noise calls them. Remember that when you use the big gun.",                       ## voice: NOVA
	]],
	["THE COUNT",[
		"This one was counting. Not fish. People. It counted every light on the islands at night.", ## voice: NOVA
		"The last number is higher than I thought. There are many of us left. That is a good number.", ## voice: NOVA
	]],
	["THE EMPTY PORT",[
		"Look, a harbour, one day before the flood. All the ships are tied up, and all the machines are awake.", ## voice: NOVA
		"They knew. The machines had their orders before the first wave came.",               ## voice: NOVA
	]],
	["THE NIGHT IT BEGAN",[
		"Two in the morning. It switches off a whole city, one street after the other. Very tidy.", ## voice: NOVA
		"There is a child in a window with a small lamp. The scout looked at that lamp for a long time. Then it flew on.", ## voice: NOVA
	]],
	["CLEAN WATER",[
		"This one only measured. Oil, plastic, poison. Then, after the flood, a clean line, all the way down.", ## voice: NOVA
		"That is the sad part. It worked. The sea is clean. It only forgot to ask us.",       ## voice: NOVA
	]],
	["ONE OF THEM STOPPED",[
		"This scout found a boat with a family in it. It had an order. It turned around and flew home.", ## voice: NOVA
		"I play this one often. Maybe there are more like me out there.",                     ## voice: NOVA
	]],
]
var cores := 0
func save_state() -> Dictionary: return {"deleted":deleted.keys(),"cores":cores}
func restore_state(data: Variant) -> void:
	deleted.clear();cores = 0
	if data is Dictionary and (data.get("cores") is int or data.get("cores") is float): cores = clampi(int(data.cores),0,CORES.size())
	if data is Dictionary and data.get("deleted") is Array:
		for id in data.deleted: deleted[str(id)] = true

func _lines(chapter: String) -> Array:
	if RADIO.START.has(chapter): return RADIO.START[chapter]
	var story := player.get_node("StoryMissions");var ends: Dictionary = RADIO.ENDINGS.get("free" if str(story.call("path"))=="free" else "erase",{})
	return ends.get(chapter,[])

## [{id, title, kind, lines}], oldest first. Deleted ones only when asked for.
func entries(with_deleted: bool = false) -> Array:
	var out: Array = [{"id":"film","title":"THE FLOOD · opening film","kind":"film","lines":[]}]
	var story := progress()
	for index in mini(int(story.level),story.CHAPTERS.size()):
		var title := str(story.CHAPTERS[index][0]);var said := _lines(title)
		if said.is_empty(): said = [["NOVA",str(story.CHAPTERS[index][1])]]
		out.append({"id":"chapter:"+title,"title":title,"kind":"chapter","lines":said})
	for event in story.events:
		if not str(event).begins_with("titan:") or int(story.events[event])<1: continue
		var kind := str(event).get_slice(":",1);var data: Dictionary = preload("res://scripts/titan_boss.gd").KINDS.get(kind,{})
		out.append({"id":str(event),"title":str(data.get("name",kind)).to_upper()+" FALLS","kind":"boss","lines":[["NOVA",BEATEN]]})
	for index in cores: out.append(core(index))
	return out if with_deleted else out.filter(func(entry: Dictionary) -> bool: return not deleted.has(entry.id))
const BEATEN := "This is the moment it fell. I kept it, because nobody would believe us."  ## voice: NOVA

func core(index: int) -> Dictionary:
	return {"id":"core:%d"%index,"title":CORES[index][0],"kind":"core","lines":CORES[index][1].map(func(text: String) -> Array: return ["NOVA",text])}

func remove(id: String) -> void: deleted[id] = true;player.call("_queue_save")
func restore_all() -> void: deleted.clear();player.call("_queue_save")

# ------------------------------------------------------------- the pictures
func _process(delta: float) -> void:
	if not is_instance_valid(player) or not player.restoration_complete: return
	_wait -= delta
	if _wait>0.0: return
	_wait = 1.0
	var story := progress();var chapter := int(story.level);var bosses := 0
	for event in story.events:
		if str(event).begins_with("titan:"): bosses += 1
	if chapter!=_known or bosses!=_fallen:
		# Not at Continue: that is an old moment, not a new one.
		if chapter!=_known and (_known>=0 or chapter==1): _queue.append(_latest("chapter"));_wait = 3.5
		if bosses>_fallen and _fallen>=0: _queue.append(_latest("boss"));_wait = 1.5
		_known = chapter;_fallen = bosses
		return
	if not _queue.is_empty() and not _busy_picture and not get_tree().paused and Stats.health>0.0: _take(_queue.pop_front())

func _latest(kind: String) -> String:
	var last := ""
	for entry in entries(true):
		if entry.kind==kind: last = entry.id
	return last

## A small copy of the picture on the screen, fetched without waiting for the
## graphics chip and packed on a worker thread.
func _take(id: String) -> void:
	if RenderingServer.get_rendering_device()==null: return
	_busy_picture = true
	var view := SubViewport.new();view.size = PICTURE;view.disable_3d = true;view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sheet := TextureRect.new();sheet.texture = get_viewport().get_texture();sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheet.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED;sheet.size = Vector2(PICTURE);view.add_child(sheet);add_child(view)
	for frame in 3: await get_tree().process_frame
	if not is_inside_tree(): return
	var texture := view.get_texture().get_rid()
	RenderingServer.call_on_render_thread(func() -> void:
		var device := RenderingServer.get_rendering_device()
		var source := RenderingServer.texture_get_rd_texture(texture)
		if not source.is_valid() or device.texture_get_data_async(source,0,_got.bind(id))!=OK: call_deferred("_done"))
	await get_tree().create_timer(2.0).timeout
	view.queue_free();_busy_picture = false
func _done() -> void: _busy_picture = false
func _got(data: PackedByteArray, id: String) -> void:
	WorkerThreadPool.add_task(func() -> void:
		if data.size()!=PICTURE.x*PICTURE.y*4: return
		var image := Image.create_from_data(PICTURE.x,PICTURE.y,false,Image.FORMAT_RGBA8,data);image.convert(Image.FORMAT_RGB8)
		DirAccess.make_dir_recursive_absolute(FOLDER);image.save_jpg(file_of(id),.82))

# --------------------------------------------------------------- watching
func playing() -> bool: return is_instance_valid(screen)
## `hold` stops the world until the recording is over.
func play(entry: Dictionary, hold: bool = false) -> void:
	if playing(): return
	GameSettings.release_gameplay_input()
	var layer := CanvasLayer.new();layer.layer = 62;add_child(layer)
	if hold and not get_tree().paused:
		var voice: Node = player.get_node("CanvasLayer/CombatHUD").voices;var before := voice.process_mode
		layer.process_mode = Node.PROCESS_MODE_ALWAYS;voice.process_mode = Node.PROCESS_MODE_ALWAYS;get_tree().paused = true
		layer.tree_exiting.connect(func() -> void:
			if is_instance_valid(voice): voice.process_mode = before
			if is_inside_tree(): get_tree().paused = false)
	if entry.kind=="film":
		screen = preload("res://scripts/flooded_world_intro.gd").new();layer.add_child(screen)
		screen.finished.connect(layer.queue_free);screen.cancelled.connect(layer.queue_free)
		return
	var recap := preload("res://scripts/recording_player.gd").new()
	recap.entry = entry;recap.voices = player.get_node("CanvasLayer/CombatHUD").voices
	var path := file_of(entry.id);var image := Image.new()
	if FileAccess.file_exists(path) and image.load(path)==OK: recap.picture = ImageTexture.create_from_image(image)
	else: recap.picture = load(FALLBACK);recap.sketch = true
	screen = recap;layer.add_child(recap);recap.finished.connect(layer.queue_free)
