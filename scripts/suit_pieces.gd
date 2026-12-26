extends Node3D
## The Exo Suit as separate armour pieces. It always comes to him: he stays where
## he is and moves freely while the pieces fly to him, and when he takes it off
## they leave him and stand there as the empty suit. Each piece is skinned to the same bones as the survivor, so moving
## the piece itself is enough: it always lands exactly on the moving body.
const CONTACT := preload("res://scripts/contact_audio.gd")
const ARMOURY := preload("res://scripts/armoury.gd")
const FILE := "res://models/armoury/suit_pieces.res"
const HANDS := ["HandR","HandL"]
## The order they arrive in: hands and feet first, the helmet last.
const ORDER := ["HandR","HandL","BootR","BootL","ThighR","ThighRBack","ThighL","ThighLBack","Hips","HipsBackR","HipsBackL","Chest","ArmR","ArmL","ChestBackR","ChestBackL","HeadBack","Head"]
const NEAR := 2.7
const FLY := .85                      # seconds one piece is in the air
const GAP := .05                      # between one piece and the next
## Arrived, they hang open round him for a breath, and then the armour shuts from
## the feet to the helmet: every row clicks home after the one below it.
const HOVER := .62                    # `fit` while a piece hangs beside its place
const SHUT := .30
const ROW := .125
const ROWS := {"BootR":0,"BootL":0,"ThighR":1,"ThighL":1,"ThighRBack":1.4,"ThighLBack":1.4,"HandR":2,"HandL":2,"Hips":2.4,"HipsBackR":3,"HipsBackL":3,"ChestBackR":4,"ChestBackL":4,"Chest":4.6,"ArmR":5.4,"ArmL":5.4,"HeadBack":6.6,"Head":8}
## Which way each piece stands off, in his own directions (right, up, back).
const ASIDE := {"BootR":Vector3(.20,.02,-.10),"BootL":Vector3(-.20,.02,-.10),"ThighR":Vector3(.26,.05,-.16),"ThighL":Vector3(-.26,.05,-.16),"ThighRBack":Vector3(.16,.04,.24),"ThighLBack":Vector3(-.16,.04,.24),
	"HandR":Vector3(.26,.0,-.10),"HandL":Vector3(-.26,.0,-.10),"Hips":Vector3(0,.0,-.30),"HipsBackR":Vector3(.16,.0,.28),"HipsBackL":Vector3(-.16,.0,.28),"Chest":Vector3(0,.07,-.40),"ChestBackR":Vector3(.18,.05,.34),"ChestBackL":Vector3(-.18,.05,.34),
	"ArmR":Vector3(.30,.14,.02),"ArmL":Vector3(-.30,.14,.02),"HeadBack":Vector3(0,.10,.26),"Head":Vector3(0,.22,-.24)}
var _shut_at := {}
var suit: Node
var player: CharacterBody3D
var rig: Skeleton3D
var stand: Skeleton3D                 # a copy of the skeleton, frozen in his last pose
var solid: StaticBody3D
var out := false                      # the empty suit stands in the world
var stage := ""                       # "", fly (piece by piece) or home (the whole suit in the air)
var clock := 0.0
var fit := {}                         # piece -> 0 at the suit's place, 1 locked on the body
var goal := {}
var _hold := {}                       # seconds before a piece starts
var _from := {}
var _on := {}                         # MeshInstance3D on the survivor
var _off := {}                        # the same piece on the standing suit
var _whole: MeshInstance3D            # the closed standing suit is one single drawing
var _middle := {}
var _jets := {}
var _was := {}                         # where each flying piece was a frame ago
var _bone := {}
var _paint: BaseMaterial3D
var _anchor: Node3D
var _local := Transform3D.IDENTITY
var _arc: Node3D

static func ready_made() -> bool: return ResourceLoader.exists(FILE)

func build(owner_suit: Node, survivor_rig: Skeleton3D) -> void:
	if rig!=null or not ready_made(): return
	suit = owner_suit;player = suit.player;rig = survivor_rig;top_level = true;name = "SuitPieces"
	var meshes: Dictionary = load(FILE).get_meta("pieces")
	var scene: Node = (load(ARMOURY.FOLDER+"suit.glb") as PackedScene).instantiate()
	var source := scene.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	_paint = ARMOURY.material("suit").duplicate();_paint.cull_mode = BaseMaterial3D.CULL_DISABLED;_paint.emission_energy_multiplier = 0.0
	stand = Skeleton3D.new();stand.name = "EmptySuit";stand.top_level = true;add_child(stand)
	for bone in rig.get_bone_count():
		stand.add_bone(rig.get_bone_name(bone));stand.set_bone_rest(bone,rig.get_bone_rest(bone))
	for bone in rig.get_bone_count(): stand.set_bone_parent(bone,rig.get_bone_parent(bone))
	for piece in ORDER:
		var mesh: Mesh = meshes[piece]
		_on[piece] = _wear(rig,mesh,source.skin,piece);_off[piece] = _wear(stand,mesh,source.skin,piece)
		fit[piece] = 0.0;goal[piece] = 0.0;_hold[piece] = 0.0
		_middle[piece] = mesh.get_aabb().get_center()
		var name_of := _main_bone(piece)
		for bind in source.skin.get_bind_count():
			if str(source.skin.get_bind_name(bind))==name_of: _bone[piece] = [rig.find_bone(name_of),source.skin.get_bind_pose(bind)]
	_whole = _wear(stand,source.mesh,source.skin,"Whole")
	for piece in ORDER:
		# Every piece brings its own rocket.
		var jet := MeshInstance3D.new();jet.name = "Jet"+piece;jet.mesh = suit._cone();jet.material_override = suit._fire();jet.top_level = true;jet.visible = false
		jet.set_instance_shader_parameter("seed",_jets.size()*7.0);jet.set_instance_shader_parameter("push",.45);jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(jet)
		var halo := MeshInstance3D.new();var quad := QuadMesh.new();quad.size = Vector2.ONE*.55;halo.mesh = quad;halo.material_override = suit._halo();halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;halo.top_level = true;jet.add_child(halo)
		_jets[piece] = jet
	scene.free()
	solid = StaticBody3D.new();solid.name = "EmptySuitBody";solid.top_level = true;solid.add_to_group("empty_suit");solid.set_meta("surface","metal")
	var shape := CollisionShape3D.new();var tube := CapsuleShape3D.new();tube.radius = .27;tube.height = 1.65;shape.shape = tube;solid.add_child(shape);add_child(solid)
	_solid(false);_make_arc()

func _wear(on: Skeleton3D, mesh: Mesh, skin: Skin, label: String) -> MeshInstance3D:
	var made := MeshInstance3D.new();made.name = "Suit"+label;made.mesh = mesh;made.skin = skin;made.material_override = _paint
	made.extra_cull_margin = .8;made.ignore_occlusion_culling = true;made.visible = false
	on.add_child(made);made.skeleton = NodePath("..")
	return made

static func _main_bone(piece: String) -> String:
	if piece.begins_with("Chest"): return "Chest"
	if piece.begins_with("Hips"): return "Hips"
	if piece.begins_with("Head"): return "Head"
	var side := ".R" if piece.trim_suffix("Back").ends_with("R") else ".L"
	return {"Hand":"LowerArm","Arm":"UpperArm","Thig":"UpperLeg","Boot":"LowerLeg"}[piece.left(4) if not piece.begins_with("Arm") else "Arm"]+side

## The power source sits in his own chest. The armour only draws from it.
func _make_arc() -> void:
	var hook := BoneAttachment3D.new();hook.name = "ArcInChest";rig.add_child(hook);hook.bone_name = "Chest"
	_arc = Node3D.new();hook.add_child(_arc)
	var ring := MeshInstance3D.new();var torus := TorusMesh.new();torus.inner_radius = .030;torus.outer_radius = .043;torus.rings = 20;torus.ring_segments = 8;ring.mesh = torus
	var steel := StandardMaterial3D.new();steel.albedo_color = Color(.55,.58,.62);steel.metallic = .9;steel.roughness = .3;ring.material_override = steel;_arc.add_child(ring)
	var core := MeshInstance3D.new();var disc := CylinderMesh.new();disc.top_radius = .031;disc.bottom_radius = .031;disc.height = .010;disc.radial_segments = 20;disc.rings = 1;core.mesh = disc
	var glow := StandardMaterial3D.new();glow.albedo_color = Color(.35,.72,1);glow.emission_enabled = true;glow.emission = Color(.45,.85,1);glow.emission_energy_multiplier = 1.6;core.material_override = glow;_arc.add_child(core)
	_arc.transform = (_bone["Chest"][1] as Transform3D)*Transform3D(Basis(Vector3.RIGHT,PI*.5),Vector3(0,ARC.x,ARC.y))
const ARC := Vector2(1.30,.122)

func _solid(on: bool) -> void:
	if is_instance_valid(solid): solid.collision_layer = 1 if on else 0;solid.collision_mask = 0

func busy() -> bool: return stage!=""
func near() -> bool: return out and player.global_position.distance_to(place().origin)<NEAR
func hands_on() -> bool: return rig!=null and float(fit.HandR)>=1.0 and float(fit.HandL)>=1.0

func place() -> Transform3D: return solid.global_transform if is_instance_valid(solid) else Transform3D.IDENTITY

# ----------------------------------------------------------------- the orders
## Sends pieces to the body (on) or back to where the suit is.
func send(pieces: Array, on: bool) -> void:
	var slot := 0
	var list := ORDER.filter(func(piece: String) -> bool: return piece in pieces)
	if not on: list.reverse()
	for piece in list:
		if float(goal[piece])==float(on): continue
		goal[piece] = float(on);_hold[piece] = slot*GAP;_from[piece] = _home(piece);slot += 1
	if slot==0: return
	stage = "fly";clock = 0.0
	# A row waits until the last piece has come; single pieces go straight on.
	var there: float = FLY+(slot-1)*GAP+.05;var low := INF
	for piece in list: low = minf(low,float(ROWS[piece]))
	for piece in list: _shut_at[piece] = there+(float(ROWS[piece])-low)*ROW
	if on: _say("suit_on",-8.0)

## All at once, without a picture: a loaded save, a remote flight, a test.
func snap(full: bool, hands: bool = false) -> void:
	if rig==null: return
	stage = ""
	for piece in ORDER:
		fit[piece] = float(full or (hands and piece in HANDS));goal[piece] = fit[piece]
	if full: out = false;hover = false;_solid(false)
	if _sound!=null: _sound.stop()
	_show()

## Freezes the armour in his pose, on the ground under him.
func park(at: Transform3D) -> bool:
	if rig==null: return false
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at.origin+Vector3.UP*.3,at.origin+Vector3.DOWN*4.0,1,[player.get_rid(),solid.get_rid()]))
	if hit.is_empty(): return false
	for bone in rig.get_bone_count(): stand.set_bone_pose(bone,rig.get_bone_pose(bone))
	var feet := minf(at.origin.y-player.global_position.y,0.0)
	var drop := 0.0 if player.is_on_floor() and at.origin.distance_to(player.global_position)<.1 else float(hit.position.y)-(at.origin.y-.9)+feet
	var aside := at.origin-player.global_position;aside.y = 0.0
	stand.global_transform = Transform3D(rig.global_basis,rig.global_position+aside+Vector3.UP*drop)
	solid.global_transform = Transform3D(Basis(Vector3.UP,player.global_rotation.y),at.origin+Vector3.UP*drop)
	_anchor = hit.collider as Node3D;_local = _anchor.global_transform.affine_inverse()*solid.global_transform if _anchor!=null else solid.global_transform
	_rest = solid.global_transform.affine_inverse()*stand.global_transform
	out = true;_paint.emission_energy_multiplier = 0.0 if not suit.staged else 2.4
	return true
var _rest := Transform3D.IDENTITY

# ------------------------------------------------------------- the way home
## The empty suit flies all the way back by itself, however far that is, and
## stands beside him. It never puts itself on: that is his to ask (TAKE SUIT).
const CRUISE := 34.0
var hover := false                    # no ground beside him: it waits on its jets
var straight_on := false              # called while he swims or falls: it closes round him
var _speed := Vector3.ZERO
var _aloft := 0.0
var _spot := {}                       # where it will stand, carried by what is under it
var _stance: Array[Transform3D] = []
var _stance_rest := Transform3D.IDENTITY
var _sound: AudioStreamPlayer3D

## How he stands, so the suit he sends away comes back standing and not in mid air.
func remember() -> void:
	if rig==null: return
	_stance.clear()
	for bone in rig.get_bone_count(): _stance.append(rig.get_bone_pose(bone))
	_stance_rest = Transform3D(Basis(Vector3.UP,player.global_rotation.y),player.global_position).affine_inverse()*rig.global_transform

func come_home(from: Transform3D, speed: Vector3, wear: bool = false) -> void:
	if rig==null: return
	if not _stance.is_empty() and not out:
		for bone in _stance.size(): stand.set_bone_pose(bone,_stance[bone])
		_rest = _stance_rest
	snap(false);out = true;hover = false;straight_on = wear;stage = "home";_anchor = null;_spot = {};_aloft = 0.0
	_speed = speed.limit_length(CRUISE);_solid(false);suit.worn = false
	solid.global_transform = Transform3D(from.basis.orthonormalized(),from.origin)
	if _sound==null:
		_sound = AudioStreamPlayer3D.new();_sound.stream = preload("res://scripts/robot_enemy.gd").looped("thruster");_sound.volume_db = -8.0;_sound.max_distance = 90.0;_sound.unit_size = 7.0;solid.add_child(_sound)
	_sound.play();_ride();_show()

func far() -> float: return place().origin.distance_to(_him().origin)
## His own body, also while he flies a robot.
func _him() -> Transform3D:
	var remote: Node = player.get_node("RobotArmy").remote
	return remote.home_frame() if remote.on else Transform3D(Basis(Vector3.UP,player.global_rotation.y),player.global_position)

func _choose() -> void:
	var him := _him();var free := _free_place(him)
	hover = free.is_empty()
	if hover:
		var under := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(him.origin,him.origin+Vector3.DOWN*1.7,1,[player.get_rid(),solid.get_rid()]))
		free = {"at":him*Transform3D(Basis.IDENTITY,Vector3(0,.25,-1.6)),"floor":under.get("collider")}
	var ground := free.floor as Node3D
	_spot = {"floor":ground,"local":ground.global_transform.affine_inverse()*free.at if ground!=null else free.at}
func _goal() -> Transform3D:
	var ground: Variant = _spot.floor
	var at: Transform3D = ground.global_transform*_spot.local if is_instance_valid(ground) and ground.is_inside_tree() else _spot.local
	if hover: at.origin.y = maxf(at.origin.y,_sea(at.origin)+1.1)
	return at.orthonormalized()
func _sea(at: Vector3) -> float:
	var water := get_tree().get_first_node_in_group("ocean")
	return float(water.call("get_height",at)) if water!=null else -1000.0

func _travel(delta: float) -> void:
	var him := _him();var now := solid.global_transform
	if _spot.is_empty() or (_goal().origin-him.origin).length()>5.0 or now.origin.distance_to(_goal().origin)>14.0: _choose()
	var goal_at := _goal();var flat := goal_at.origin-now.origin;var rise := flat.y;flat.y = 0.0
	var wide := flat.length();_aloft += delta
	# High over trees and masts on the way, and down onto its feet at the end.
	var height := rise+minf(18.0,maxf(0.0,wide-1.2)*.55)
	var wish := flat.normalized()*minf(clampf(wide*1.15,.6,CRUISE),wide/maxf(delta,.001))+Vector3.UP*clampf(height*1.7,-8.0,14.0)
	if wide<.4 and absf(rise)<.4: wish.y = signf(rise)*minf(maxf(absf(rise)*1.7,.35),absf(rise)/maxf(delta,.001))
	_speed = _speed.lerp(wish,1.0-exp(-(2.6 if wide>12.0 else 6.0)*delta))
	now.origin += _speed*delta
	now.origin.y = maxf(now.origin.y,_sea(now.origin)+.9)
	var run := Vector3(_speed.x,0,_speed.z);var fast := clampf(run.length()/24.0,0.0,1.0)
	var way := atan2(-run.x,-run.z) if wide>4.0 and run.length()>1.0 else goal_at.basis.get_euler().y
	var turn := (Basis(Vector3.UP,way)*Basis(Vector3.RIGHT,-1.2*fast*smoothstep(1.0,14.0,wide))).get_rotation_quaternion()
	now.basis = Basis(now.basis.get_rotation_quaternion().slerp(turn,1.0-exp(-4.5*delta)))
	solid.global_transform = now;_ride()
	if (wide<.12 and absf(goal_at.origin.y-now.origin.y)<.10) or _aloft>60.0: _arrive()

func _arrive() -> void:
	stage = "";_sound.stop();solid.global_transform = _goal()
	_anchor = _spot.floor if is_instance_valid(_spot.floor) else null
	_local = _anchor.global_transform.affine_inverse()*solid.global_transform if _anchor!=null else solid.global_transform
	_solid(true);_ride();_say("armor_hit",-9.0,solid.global_position);_show()
	if straight_on: straight_on = false;send(ORDER,true)
	else: suit.arrived()

## The boots burn while the whole suit is in the air.
func _boots() -> void:
	var aloft := out and (stage=="home" or hover and stage=="")
	for piece in ["BootR","BootL"]:
		var jet: MeshInstance3D = _jets[piece]
		if not aloft:
			if stage=="": jet.visible = false
			continue
		jet.visible = true
		var up := solid.global_basis.y;var long := clampf(.45+_speed.length()*.035,.45,1.5) if stage=="home" else .4;var wide := .10
		var sole: Vector3 = stand.global_transform*_pose(stand,piece)*_middle[piece]-up*.24
		var x := solid.global_basis.x
		jet.global_transform = Transform3D(Basis(x*wide,up*long,x.cross(up)*wide),sole-up*(long*.5))
		(jet.get_child(0) as Node3D).global_transform = Transform3D(Basis.IDENTITY,sole)

## Off: the pieces leave him and stand up a step ahead, or beside or behind him.
func stand_aside() -> bool:
	if rig==null: return false
	var free := _free_place(Transform3D(player.global_basis,player.global_position));hover = false
	if free.is_empty() or not park(free.beside): return false
	send(ORDER,false);return true

## Free, level ground one step from him: ahead, at his side, or behind.
func _free_place(him: Transform3D) -> Dictionary:
	var space := get_world_3d().direct_space_state;var from := him.origin
	for way in [Vector3(0,0,-1.5),Vector3(1.4,0,-.5),Vector3(-1.4,0,-.5),Vector3(0,0,1.4)]:
		var at: Vector3 = from+him.basis*way
		var skip: Array[RID] = [player.get_rid(),solid.get_rid()]
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from+Vector3.UP*.3,at+(at-from).normalized()*.35+Vector3.UP*.3,1,skip)).is_empty(): continue
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.3,at+Vector3.DOWN*1.7,1,skip))
		if ground.is_empty() or absf(ground.position.y-(from.y-.9))>.5: continue
		return {"at":Transform3D(him.basis.orthonormalized(),Vector3(at.x,ground.position.y+.9,at.z)),"beside":Transform3D(him.basis,at),"floor":ground.collider}
	return {}

func put_away() -> void:
	out = false;hover = false;_solid(false)
	if stage!="fly": stage = ""
	if _sound!=null: _sound.stop()
	_show()

# ------------------------------------------------------------------ each step
func _physics_process(delta: float) -> void:
	if rig==null: return
	if stage=="home": _travel(delta)
	else: _ride()
## A drifting raft carries the empty suit along.
func _ride() -> void:
	if not out: return
	if is_instance_valid(_anchor) and _anchor.is_inside_tree(): solid.global_transform = (_anchor.global_transform*_local).orthonormalized()
	elif hover and stage=="": solid.global_position.y = lerpf(solid.global_position.y,maxf(_local.origin.y,_sea(solid.global_position)+1.1),.08)
	stand.global_transform = solid.global_transform*_rest

func _process(delta: float) -> void:
	if rig==null: return
	if stage=="fly": _fly(delta)
	_boots()
	if _arc!=null: _arc.visible = not suit.worn and rig.is_visible_in_tree()

## Where a piece waits: on the standing suit, or folded small on his back.
func _home(piece: String) -> Vector3:
	if out: return stand.global_transform*_pose(stand,piece)*_middle[piece]
	return player.global_position+player.global_basis.z*.28+Vector3.UP*.35
func _pose(on: Skeleton3D, piece: String) -> Transform3D: return on.get_bone_global_pose(_bone[piece][0])*_bone[piece][1]

func _fly(delta: float) -> void:
	var moving := false
	clock += delta
	for piece in ORDER:
		var want: float = goal[piece]
		if fit[piece]==want: continue
		moving = true
		_hold[piece] -= delta
		if _hold[piece]>0.0: continue
		if want>0.0 and fit[piece]==0.0: _say("switch",-17.0,_from[piece])
		if want<=0.0: fit[piece] = move_toward(float(fit[piece]),0.0,delta/FLY)
		elif fit[piece]<HOVER: fit[piece] = minf(HOVER,float(fit[piece])+delta*HOVER/FLY)
		elif clock>=float(_shut_at.get(piece,0.0)): fit[piece] = minf(1.0,float(fit[piece])+delta*(1.0-HOVER)/SHUT)
		if fit[piece]==want and want>0.0: _lock(rig.global_transform*_pose(rig,piece)*_middle[piece],-13.0)
	_paint.emission_energy_multiplier = move_toward(_paint.emission_energy_multiplier,2.4 if ORDER.any(func(piece: String) -> bool: return goal[piece]>0.0) else 0.0,delta*3.0)
	_show()
	if moving: return
	stage = ""
	if ORDER.all(func(piece: String) -> bool: return fit[piece]>=1.0): out = false;hover = false;_solid(false);suit.locked()
	elif out and ORDER.all(func(piece: String) -> bool: return fit[piece]<=0.0): _solid(true);suit.stepped_out()
	else: suit.settled()
	_show()

func _show() -> void:
	var whole: bool = suit.worn
	var shut: bool = ORDER.all(func(piece: String) -> bool: return fit[piece]==0.0)
	_whole.visible = out and shut and not whole
	for piece in ORDER:
		var k: float = fit[piece]
		var on: MeshInstance3D = _on[piece];var off: MeshInstance3D = _off[piece]
		var jet: MeshInstance3D = _jets[piece]
		jet.visible = k>0.0 and k<1.0 and not whole
		if not jet.visible: _was.erase(piece)
		off.visible = out and not shut and k<=0.0 and not whole
		on.visible = k>0.0 and not whole
		if off.visible: off.transform = Transform3D.IDENTITY
		if on.visible:
			if k>=1.0: on.transform = Transform3D.IDENTITY;continue
			var middle: Vector3 = _pose(rig,piece)*_middle[piece]
			var start: Vector3 = _start(piece)
			var land := rig.global_transform*middle
			var come := clampf(k/HOVER,0,1);var ease_in := come*come*(3.0-2.0*come)
			var gap := clampf((k-HOVER)/(1.0-HOVER),0,1);gap = 1.0-gap*gap*(2.6-1.6*gap)       # shuts with a small bounce of speed
			var away: Vector3 = player.global_basis*(ASIDE[piece] as Vector3)*gap
			land += away+Vector3.UP*sin(clock*5.0+hash(piece)%7)*.012*gap
			var side := Vector3(sin(hash(piece)*1.7),.9,cos(hash(piece)*2.3))*minf(1.6,.35+start.distance_to(land)*.12)
			var at := start.lerp(land,ease_in)+side*sin(PI*ease_in)*(1.0-ease_in*.5)
			var spin := Basis(Vector3(cos(hash(piece)),1,sin(hash(piece))).normalized(),(1.0-ease_in)*1.7)*Basis(Vector3.UP,.42*gap*signf((ASIDE[piece] as Vector3).x))
			if not out: spin = spin.scaled(Vector3.ONE*lerpf(.12,1.0,minf(1.0,k*3.2)))
			on.transform = Transform3D(spin,rig.global_transform.affine_inverse()*at-spin*middle)
			# It burns against the way it goes, and brakes with a short flame.
			var way: Vector3 = at-_was.get(piece,start-(land-start)*.01);_was[piece] = at
			if way.length()>.0005: jet.set_meta("way",(jet.get_meta("way",way.normalized()) as Vector3).lerp(way.normalized(),.35).normalized())
			var up: Vector3 = jet.get_meta("way",Vector3.UP);var x := up.cross(Vector3.FORWARD if absf(up.z)<.9 else Vector3.RIGHT).normalized()
			if k>=HOVER: jet.set_meta("way",Vector3.UP)              # hanging still it stands on its flame
			var burn := sin(PI*minf(1.0,come*1.15+.12)) if k<HOVER else .30*gap;var long := maxf(.05,1.15*burn);var wide := maxf(.01,.085*burn)
			jet.global_transform = Transform3D(Basis(x*wide,up*long,x.cross(up)*wide),at-up*(long*.5+.05))
			(jet.get_child(0) as Node3D).global_transform = Transform3D(Basis.from_scale(Vector3.ONE*maxf(.05,burn)),at-up*.05)

## A suit standing far away is already on its way when the first piece is seen.
func _start(piece: String) -> Vector3:
	var home: Vector3 = _home(piece)
	var way := home-player.global_position
	return home if way.length()<45.0 else player.global_position+way.normalized()*45.0+Vector3.UP*9.0

func _say(sound: String, level: float, at: Vector3 = Vector3.INF) -> void: player.call("play_world_sfx",CONTACT.pick(sound),level,at)
func _lock(at: Vector3, level: float) -> void:
	_say("armor_hit",level,at)
	var director := player.get_node_or_null("RobotDirector")
	if director==null or not is_instance_valid(director.effects): return
	if int(player.cam_mode)>=1: director.effects.sparks(at,Vector3.UP,4,Color(.7,.9,1))
	director.shake(.05)
