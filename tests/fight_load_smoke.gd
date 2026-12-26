extends SceneTree
# In a fight Auto quality holds still and the effects give way instead.
const LOAD := preload("res://scripts/fight_load.gd")
var checks := 0
var failures := 0
func check(ok: bool, text: String) -> void:
	checks += 1
	if ok: print("PASS: ",text)
	else: failures += 1;push_error("FAIL: "+text)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	Engine.max_fps = 30
	for step in 60: LOAD.tick(1.0/30.0)
	check(not LOAD.lean(),"Frames on time keep every effect")
	for step in 6: LOAD.tick(.075)
	check(LOAD.lean(),"Late frames take the extras away within a few frames")
	LOAD.tick(1.0/30.0)
	check(LOAD.lean(),"They do not flicker back after one good frame")
	for step in 90: LOAD.tick(1.0/30.0)
	check(not LOAD.lean(),"With room they return")
	var governor: Node = load("res://scripts/mobile_performance.gd").new()
	root.add_child(governor);await process_frame
	root.get_node("GameSettings").quality = 0;root.get_node("GameSettings").target_fps = 30
	governor._hold = 0.0;governor._can_scale_3d = true;governor._render_scale = .8
	LOAD.mark();check(LOAD.on(),"A shot starts the fight")
	for step in 80: governor._process(.045)
	check(is_equal_approx(governor._render_scale,.8),"The picture is not resized during a fight")
	LOAD._until = 0;governor._hold = 0.0
	for step in 80: governor._process(.045)
	check(governor._render_scale<.8,"After it Auto may lower the picture size")
	print("FIGHT LOAD SMOKE: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
