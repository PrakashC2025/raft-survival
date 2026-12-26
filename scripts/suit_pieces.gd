extends Node3D
## The Exo Suit as separate armour pieces. It stands where he stepped out of it,
## opens at the back to let him in and out, and flies to him piece by piece when
## he calls. Each piece is skinned to the same bones as the survivor, so moving
## the piece itself is enough: it always lands exactly on the moving body.
const CONTACT := preload("res://scripts/contact_audio.gd")
const ARMOURY := preload("res://scripts/armoury.gd")
const FILE := "res://models/armoury/suit_pieces.res"
const HANDS := ["HandR","HandL"]
## The order they arrive in: hands and feet first, the helmet last.
const ORDER := ["HandR","HandL","BootR","BootL","ThighR","ThighRBack","ThighL","ThighLBack","Hips","HipsBackR","HipsBackL","Chest","ArmR","ArmL","ChestBackR","ChestBackL","HeadBack","Head"]
## Panels that swing open: [point of the hinge, its axis, how far].
const HINGES := {
	"ChestBackR":[Vector3(-.20,1.2,-.02),Vector3.UP,1.75],"ChestBackL":[Vector3(.20,1.2,-.02),Vector3.UP,-1.75],
	"HipsBackR":[Vector3(-.17,.95,-.02),Vector3.UP,1.6],"HipsBackL":[Vector3(.17,.95,-.02),Vector3.UP,-1.6],
	"ThighRBack":[Vector3(-.18,.7,-.03),Vector3.UP,1.5],"ThighLBack":[Vector3(.18,.7,-.03),Vector3.UP,-1.5],
	"HeadBack":[Vector3(0,1.80,.0),Vector3.RIGHT,1.35]}
const NEAR := 2.7
const FLY := .85                      # seconds one piece is in the air
const GAP := .05                      # between one piece and the next
const OPEN := .55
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
const STEP_OUT := .95
var suit: Node
var player: CharacterBody3D
var rig: Skeleton3D
var stand: Skeleton3D                 # a copy of the skeleton, frozen in his last pose
var solid: StaticBody3D
var out := false                      # the empty suit stands in the world
var stage := ""                       # "", fly, open_out, step_out, close_out, open_in, step_in, close_in
var clock := 0.0
var open := 0.0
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
var _path: Array[Vector3] = []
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
## While he climbs in or out his feet follow the suit, not the stick.
func leads() -> bool: return stage in ["open_out","step_out","open_in","step_in","close_in"]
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
	stage = "";open = 0.0
	for piece in ORDER:
		fit[piece] = float(full or (hands and piece in HANDS));goal[piece] = fit[piece]
	if full: out = false;_solid(false)
	_show()

## Freezes the armour in his pose, on the ground under him.
func park(at: Transform3D) -> bool:
	if rig==null: return false
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at.origin+Vector3.UP*.3,at.origin+Vector3.DOWN*4.0,1,[player.get_rid(),solid.get_rid()]))
	if hit.is_empty(): return false
	for bone in rig.get_bone_count(): stand.set_bone_pose(bone,rig.get_bone_pose(bone))
	var feet := minf(at.origin.y-player.global_position.y,0.0)
	var drop := 0.0 if player.is_on_floor() and at.origin.distance_to(player.global_position)<.1 else float(hit.position.y)-(at.origin.y-.86)+feet
	stand.global_transform = Transform3D(rig.global_basis,rig.global_position+Vector3.UP*drop)
	solid.global_transform = Transform3D(Basis(Vector3.UP,player.global_rotation.y),at.origin+Vector3.UP*drop)
	_anchor = hit.collider as Node3D;_local = _anchor.global_transform.affine_inverse()*solid.global_transform if _anchor!=null else solid.global_transform
	_rest = solid.global_transform.affine_inverse()*stand.global_transform
	out = true;_paint.emission_energy_multiplier = 0.0 if not suit.staged else 2.4
	return true
var _rest := Transform3D.IDENTITY

## A remote flight ends: the suit stands down there, or folds away.
func leave(at: Transform3D) -> void:
	snap(false);out = false
	if park(at): _solid(true);_paint.emission_energy_multiplier = 0.0
	else: put_away()
	suit.worn = false;_show()

func step_out() -> void:
	for piece in ORDER: fit[piece] = 0.0;goal[piece] = 0.0
	stage = "open_out";clock = 0.0;open = 0.0;_solid(false);_show()
	_say("suit_on",-7.0)

func step_in() -> void:
	stage = "open_in";clock = 0.0;_solid(false);_path.clear()
	var home := place();var back := home.basis.z
	var here := player.global_position-home.origin
	if here.dot(back)<.35:
		var side := home.basis.x*(1.0 if here.dot(home.basis.x)>=0 else -1.0)
		_path.append(side*.95+back*.1)
	_path.append(back*1.0);_say("suit_on",-7.0)

func put_away() -> void:
	out = false;open = 0.0;_solid(false)
	if stage!="fly": stage = ""
	_show()

# ------------------------------------------------------------------ each step
func _physics_process(delta: float) -> void:
	if rig==null: return
	_ride()
	if stage in ["","fly"]: return
	clock += delta
	match stage:
		"open_out","open_in":
			_paint.emission_energy_multiplier = minf(_paint.emission_energy_multiplier,2.4*(1.0-minf(1.0,clock/OPEN)))
			open = smoothstep(0.0,1.0,clock/OPEN)
			if stage=="open_out": _stay(place())
			if clock>=OPEN: stage = "step_out" if stage=="open_out" else "step_in";clock = 0.0;_begin = player.global_position
		"step_out":
			player.rotation.y = lerp_angle(player.rotation.y,place().basis.get_euler().y,.3)
			player.velocity.x = 0;player.velocity.z = 0
			var step := place().basis.z*delta*1.15/STEP_OUT
			player.move_and_collide(step)
			if clock>=STEP_OUT: stage = "close_out";clock = 0.0
		"close_out":
			open = 1.0-smoothstep(0.0,1.0,clock/OPEN)
			if clock>=OPEN: stage = "";open = 0.0;_solid(true);_lock(place().origin,-5.0);suit.stepped_out()
		"step_in": _walk_in(delta)
		"close_in":
			_stay(place());open = 1.0-smoothstep(0.0,1.0,clock/OPEN)
			_paint.emission_energy_multiplier = 2.4*(1.0-open)
			if clock>=OPEN:
				stage = "";out = false;open = 0.0
				for piece in ORDER: fit[piece] = 1.0;goal[piece] = 1.0
				_lock(place().origin,-2.0);suit.locked()
	_show()

var _begin := Vector3.ZERO
func _walk_in(delta: float) -> void:
	var home := place()
	var to := home.origin+(_path[0] if not _path.is_empty() else Vector3.ZERO)
	var flat := Vector3(to.x-player.global_position.x,0,to.z-player.global_position.z)
	player.velocity = Vector3(0,player.velocity.y,0)
	var step := minf(flat.length(),2.6*delta)
	if flat.length()>.001: player.global_position += flat.normalized()*step
	player.rotation.y = lerp_angle(player.rotation.y,home.basis.get_euler().y if _path.size()<2 else atan2(-flat.x,-flat.z),1.0-exp(-9.0*delta))
	if flat.length()<=step+.02:
		if not _path.is_empty(): _path.remove_at(0)
		else: stage = "close_in";clock = 0.0
	elif clock>4.0: stage = "close_out";clock = 0.0

func _stay(at: Transform3D) -> void:
	player.global_position = Vector3(at.origin.x,player.global_position.y,at.origin.z);player.velocity.x = 0;player.velocity.z = 0
	player.rotation.y = lerp_angle(player.rotation.y,at.basis.get_euler().y,.4)

## A drifting raft carries the empty suit along.
func _ride() -> void:
	if not out: return
	if is_instance_valid(_anchor) and _anchor.is_inside_tree(): solid.global_transform = (_anchor.global_transform*_local).orthonormalized()
	stand.global_transform = solid.global_transform*_rest

func _process(delta: float) -> void:
	if rig==null: return
	if stage=="fly": _fly(delta)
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
	if ORDER.all(func(piece: String) -> bool: return fit[piece]>=1.0): out = false;_solid(false);suit.locked()
	else: suit.settled()
	_show()

func _show() -> void:
	var whole: bool = suit.worn
	var shut := open<=.001 and ORDER.all(func(piece: String) -> bool: return fit[piece]==0.0)
	_whole.visible = out and shut and not whole
	for piece in ORDER:
		var k: float = fit[piece]
		var on: MeshInstance3D = _on[piece];var off: MeshInstance3D = _off[piece]
		var jet: MeshInstance3D = _jets[piece]
		jet.visible = k>0.0 and k<1.0 and not whole
		if not jet.visible: _was.erase(piece)
		off.visible = out and not shut and k<=0.0 and not whole
		on.visible = k>0.0 and not whole
		if off.visible:
			off.transform = Transform3D.IDENTITY
			if open>0.0 and HINGES.has(piece):
				var hinge: Array = HINGES[piece];var pose := _pose(stand,piece)
				var turn := Basis(hinge[1],float(hinge[2])*open)
				off.transform = pose*Transform3D(turn,hinge[0]-turn*hinge[0])*pose.affine_inverse()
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
