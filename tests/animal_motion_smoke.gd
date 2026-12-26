extends SceneTree
## Animal movement: turn rate, gait matched to ground speed, planted feet on a
## slope, chase leash, titan rule, suit power hits and rare shark attacks.
const ANIMAL:="res://scripts/survival_animal.gd"
var checks:=0
var failures:=0
var stats: Node
var player: Node3D
const DT:=1.0/60.0

class Survivor extends Node3D:
	var is_swimming:=false
	var boat_vehicle: Node3D=null
	var sea_attacks:=0
	func get_rid() -> RID:return RID()
	func _hud_toast(_text: String,_time: float=2.0) -> void:pass
	func _queue_save() -> void:pass
	func on_sea_attack(_attacker: Node) -> void:sea_attacks+=1
	func take_shark_damage(amount: float) -> void:root_stats.change_health(-amount)
	var root_stats: Node

func check(ok: bool,text: String) -> void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL: "+text)

func _initialize() -> void:
	create_timer(400).timeout.connect(func():quit(1));call_deferred("run")

func frames(count: int) -> void:
	for i in count:await physics_frame

func ground(at: Vector3,size: Vector3,tilt: float=0.0) -> StaticBody3D:
	var body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=size;shape.shape=box;body.add_child(shape)
	current_scene.add_child(body);body.global_position=at;body.rotation.x=tilt
	return body

func animal(species: String,at: Vector3,id: String) -> CharacterBody3D:
	var beast: CharacterBody3D=load(ANIMAL).new();beast.species=species;beast.every_step=true;beast.animal_id=id
	current_scene.add_child(beast);beast.global_position=at;beast.home=at
	return beast

func height(at: Vector3) -> float:
	var hit: Dictionary=current_scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*3,at+Vector3.DOWN*3,1))
	return -INF if hit.is_empty() else Vector3(hit.position).y

## World position of the sole of one leg.
func foot(leg: Dictionary) -> Vector3:
	return (leg.node as Node3D).global_transform*((leg.rest as Transform3D).affine_inverse()*(leg.tip as Vector3))

## Walks one animal for a while and measures turning, gait, sliding and gap.
func gait(species: String,slope: float) -> void:
	var origin:=Vector3(400,8,0)
	var floor_body:=ground(origin-Vector3(0,.5,0),Vector3(40,1,40),slope)
	await frames(3)
	var beast:=animal(species,Vector3(origin.x,height(origin)+.05,origin.z),"gait:"+species)
	player.global_position=origin+Vector3(0,0,15)   # near enough to be moved in every frame
	await frames(30)
	var row: Dictionary=load("res://scripts/animal_data.gd").TABLE[species]
	beast.set_physics_process(false);beast.set_physics_process(true)
	var turn:=0.0;var gap:=0.0;var slid:=0.0;var walked:=0.0;var cycles:=0.0;var surge:=0.0
	var last_yaw: float=beast.rotation.y;var last_phase: float=beast._stride_phase;var last_at:=beast.global_position;var last_speed: float=beast._speed
	var planted: Dictionary={};var samples:=0;var slips:=0.0;var steps:=0
	for i in 900:
		if i%240==0:
			# Head somewhere new, sometimes right behind it.
			var angle:=float(i/240)*2.6+.4
			beast._goal=beast.home+Vector3(cos(angle),0,sin(angle))*4.0;beast.state="wander";beast._left=4.0
		player.global_position=beast.global_position+Vector3(0,0,15);await physics_frame
		turn=maxf(turn,absf(angle_difference(last_yaw,beast.rotation.y))/DT);last_yaw=beast.rotation.y
		surge=maxf(surge,(beast._speed-last_speed)/DT);last_speed=beast._speed
		var moved:=Vector2(beast.global_position.x-last_at.x,beast.global_position.z-last_at.z);last_at=beast.global_position
		var steady: bool=moved.length()>.6*float(row.walk)*DT and absf(beast._yaw_rate)<.35 and beast._move_blend>.99
		var step_phase:=fposmod(beast._stride_phase-last_phase,1.0);last_phase=beast._stride_phase
		if steady:walked+=moved.length();cycles+=step_phase
		for index in beast._legs.size():
			var leg: Dictionary=beast._legs[index]
			var cycle:=fposmod(beast._stride_phase+float(leg.offset),1.0)
			var now:=foot(leg)
			if cycle>.08 and cycle<.42 and beast._move_blend>.99:
				samples+=1
				gap=maxf(gap,absf(now.y-height(now)))
				if steady and planted.has(index):slips+=Vector2(now.x-planted[index].x,now.z-planted[index].z).length()/moved.length();steps+=1
				planted[index]=now
			else:planted.erase(index)
	var limit:=float(row.turn)
	slid=slips/maxi(steps,1)
	print("%s slope %.2f: turn %.2f/%.2f rad/s, stride %.3f m (table %.2f), foot slide %.0f%% of body travel, foot gap %.1f cm, %d planted samples"%[species,slope,turn,limit,walked/maxf(cycles,.001),row.stride,slid*100,gap*100,samples])
	check(turn<=limit*1.02,species+" never turns faster than its limit")
	check(surge<=float(row.accel)*1.02,species+" builds up speed gradually")
	check(samples>100 and walked>.5,species+" actually walked")
	check(walked/maxf(cycles,.001)>float(row.stride)*.7 and walked/maxf(cycles,.001)<float(row.run_stride)*1.25,species+" steps at a rate matched to its ground speed")
	check(steps>50 and slid<.2,species+" planted feet barely slide")
	check(gap<.03,species+" feet stay within 3 cm of the slope")
	beast.queue_free();floor_body.queue_free();await frames(3)

func leash() -> void:
	var floor_body:=ground(Vector3(600,.5,0),Vector3(120,1,120))
	await frames(3)
	var boar:=animal("Boar",Vector3(600,1.02,0),"leash")
	await frames(10)
	player.global_position=boar.global_position+Vector3(0,.9,-8)
	var far:=0.0;var began:=-1;var ended:=-1;var alerted:=-1
	for i in 1500:
		await physics_frame
		if alerted<0 and boar.state=="alert":alerted=i
		if began<0 and boar.state=="charge":began=i
		if began>=0 and ended<0 and boar.state!="charge":ended=i
		# The survivor keeps just ahead of it, leading it away from home.
		if ended<0 and began>=0:player.global_position=boar.global_position+Vector3(0,.9,-6)
		far=maxf(far,Vector2(boar.global_position.x-600,boar.global_position.z).length())
	print("leash: stare %d frames, chase %.1f s, furthest %.1f m"%[began-alerted,(ended-began)*DT,far])
	check(alerted>=0 and began-alerted>20,"A boar stares before it charges")
	check(began>=0 and ended>began and (ended-began)*DT<=15.3,"A chase ends within fifteen seconds")
	check(far<24.0,"A boar gives up near 22 m from home")
	player.global_position=Vector3(600,2,45)
	boar.global_position=Vector3(600,1.02,-14);boar.state="return"
	await frames(1400)
	check(Vector2(boar.global_position.x-600,boar.global_position.z).length()<12.0,"It walks back to its home ground")
	# Out of sight: it loses interest.
	boar.global_position=Vector3(600,1.02,0);boar._rest();boar.rotation.y=0;boar._heading=0
	player.global_position=Vector3(600,1.9,-8)
	for i in 200:
		await physics_frame
		if boar.state=="charge":break
	check(boar.state=="charge","The boar charges again once it is home")
	var wall:=ground((boar.global_position+player.global_position)*.5+Vector3.UP,Vector3(20,5,.3))
	await frames(230)
	check(boar.state!="charge","A boar that cannot see the survivor gives up")
	wall.queue_free()
	# A giant wakes: no charging, everything runs away from it.
	var titan:=Node3D.new();titan.add_to_group("titan");current_scene.add_child(titan);titan.global_position=Vector3(600,1,20)
	load("res://scripts/animal_data.gd").forget()
	boar.global_position=Vector3(600,1.02,0);boar._rest();player.global_position=Vector3(600,1.9,-6)
	var before: float=boar.global_position.distance_to(titan.global_position)
	await frames(150)
	check(boar.state=="flee" and boar.global_position.distance_to(titan.global_position)>before+2.0,"Near an awake titan hunters flee instead of charging")
	titan.free();load("res://scripts/animal_data.gd").forget()
	boar.queue_free();floor_body.queue_free();await frames(3)

func power() -> void:
	var boar:=animal("Boar",Vector3(700,5,0),"power:boar");boar.set_physics_process(false)
	var crab:=animal("Crab",Vector3(703,5,0),"power:crab");crab.set_physics_process(false)
	crab.take_power(100.0,crab.global_position+Vector3.RIGHT)
	check(crab.respawn>0,"One strong power hit kills an ordinary animal")
	boar.take_power(100.0,boar.global_position+Vector3.RIGHT)
	check(boar.respawn==0 and boar.health==30.0 and boar._knock.x<0,"A big animal survives the first hit and is knocked back")
	boar.take_power(20.0,boar.global_position+Vector3.RIGHT)
	check(boar.respawn>0,"The second strong hit kills it")
	boar.queue_free();crab.queue_free()

func sharks() -> void:
	var spawner: Node3D=load("res://scripts/shark_spawner.gd").new();current_scene.add_child(spawner)
	spawner.set_process(false)
	for shark in spawner.get_children():shark.set_physics_process(false)
	await frames(2)
	player.global_position=Vector3(0,-1,0);player.is_swimming=true;stats.enabled=false
	var step:=.1;var attacks: Array[float]=[];var active:=0;var first_visit:=false;var worst_turn:=0.0
	# 45 minutes of nothing but swimming.
	for i in 27000:
		spawner._cooldown=maxf(0,spawner._cooldown-step)
		var now:=0
		for shark in spawner.get_children():
			var yaw: float=shark.rotation.y
			shark._physics_process(step)
			if i>0:worst_turn=maxf(worst_turn,absf(angle_difference(yaw,shark.rotation.y))/step)
			if shark._encounter>0:now+=1
			if shark._visit>0:first_visit=true
		if now>0 and active==0:attacks.append(i*step)
		check_quiet(now)
		active=now
	print("sharks: attacks at ",attacks," s, worst turn %.2f rad/s"%worst_turn)
	check(first_visit,"Sharks circle a swimmer and leave")
	check(attacks.is_empty() or attacks[0]>=420.0,"No attack in the first minutes")
	var spaced:=true
	for i in range(1,attacks.size()):spaced=spaced and attacks[i]-attacks[i-1]>=599.0
	check(spaced and attacks.size()<=4,"At least ten minutes between attacks")
	check(doubles==0,"Two sharks never attack together")
	check(worst_turn<=3.3,"Sharks turn at a limited rate")
	var shark: Node3D=spawner.get_child(0)
	shark._encounter=30.0;shark._warning_time=0.0;shark.take_damage(5,player)
	check(shark._encounter==0 and shark._flee>0 and shark._encounter_cooldown>=60,"A hit breaks off the attack and the shark flees")
	shark.take_power(100.0,player.global_position);shark.take_power(100.0,player.global_position)
	check(shark._dying>0 or shark.is_queued_for_deletion(),"Two strong power hits kill a shark")
	stats.enabled=true;player.is_swimming=false
	spawner.queue_free()

var doubles:=0
func check_quiet(now: int) -> void:
	if now>1:doubles+=1

func run() -> void:
	if not OS.get_user_data_dir().contains("MobileTests"):quit(2);return
	stats=root.get_node("Stats");stats.reset()
	var scene:=Node3D.new();root.add_child(scene);current_scene=scene
	var survivor:=Survivor.new();survivor.root_stats=stats;survivor.add_to_group("player");scene.add_child(survivor);player=survivor
	root.get_node("GameSettings").is_open=false
	await frames(3)
	for species in ["Boar","Crab","Crocodile"]:
		await gait(species,0.0)
		await gait(species,.28)
	await leash()
	power()
	await sharks()
	await frames(5)
	print("ANIMAL MOTION SMOKE: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
