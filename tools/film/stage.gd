extends SceneTree
## Films the opening inside the real game world: same sea, sky, hero and machines.
## Each shot is written as numbered JPEG frames, later joined by tools/film/cut.py.
##   godot --fixed-fps 24 --script tools/film/<shots>.gd -- <out folder> [shot …] [still]
## `still` keeps only three frames of every shot, for looking before filming.
const FPS := 24
var out := ""
var wanted: Array = []
var still := false
var player: CharacterBody3D
var cam: Camera3D
var sky: Node
var sea: Node

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0];still = "still" in args
	for a in args.slice(1): if a!="still": wanted.append(a)
	call_deferred("start")

func start() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"): quit(2);return
	root.size = Vector2i(960,540);Engine.max_fps = 0
	root.get_node("Inventory").new_game_reset(true);root.get_node("Stats").enabled = false
	root.get_node("GameSettings").quality = 2
	change_scene_to_file("res://scenes/main.tscn");await scene_changed
	player = get_first_node_in_group("player")
	for i in 3000:
		await process_frame
		if player.restoration_complete and player.get_node("SurvivalAction").hands_prepared: break
	player.get_node("RobotDirector").set_process(false);player.get_node("Cinematics").allow = false
	player.get_node("CanvasLayer").hide()
	sky = current_scene.get_node("Sky3D");sea = get_first_node_in_group("ocean")
	cam = Camera3D.new();cam.far = 6000;current_scene.add_child(cam);cam.make_current()
	await shots()
	print("FILM DONE");OS.kill(OS.get_process_id())

## No buttons, captions or markers in the picture, whoever opens them again.
func clear_screen() -> void:
	for layer in root.find_children("*","CanvasLayer",true,false): layer.visible = false
	for mark in root.find_children("*","Control",true,false):
		if not mark.get_parent() is Control: mark.visible = false
	for text in root.find_children("*","Label3D",true,false): text.visible = false

func shots() -> void: pass

## Runs `step(t 0..1, seconds)` for every frame of a shot and stores the picture.
func film(name: String,seconds: float,step: Callable) -> void:
	if not wanted.is_empty() and name not in wanted: return
	DirAccess.make_dir_recursive_absolute(out+"/"+name)
	var frames := int(seconds*FPS)
	for i in frames:
		step.call(float(i)/maxf(frames-1,1),float(i)/FPS)
		if not cam.current: cam.make_current()
		clear_screen()
		var keep: bool = not still or i in [int(frames*.15),frames/2,int(frames*.9)]
		if still and not keep and i%3!=0: continue
		await process_frame
		if not keep: continue
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s/%04d.jpg"%[out,name,i],.95)
	print("SHOT ",name," ",frames)

func glide(t: float) -> float: return smoothstep(0.0,1.0,t)
func aim(from: Vector3,to: Vector3,fov := 50.0) -> void:
	cam.fov = fov;cam.global_position = from;cam.look_at(to,Vector3.UP)
func shake(power: float,s: float) -> void:
	cam.rotation += Vector3(sin(s*37.0)+sin(s*61.0+1.0),sin(s*43.0+2.0)+sin(s*71.0),sin(s*29.0)*.6)*power
