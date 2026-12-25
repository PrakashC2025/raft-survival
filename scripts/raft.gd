extends AnimatableBody3D
const ROWBOAT_ART := preload("res://scripts/rowboat_visual.gd")
const OBJECT_MATERIALS := preload("res://scripts/object_materials.gd")
const COURSE_SKIP := preload("res://scripts/course_skip.gd")

@export var float_height: float = 0.045
@export var follow_speed: float = 9.0
## Share of the swell height the deck follows (1 = every wave, 0 = flat).
@export var heave_follow: float = 0.6

var ocean: Ocean = null
var _markers: Array = []
var _extra_sample_points: Array[Node3D] = []
var _deck_samples := PackedVector3Array()
var _deck_sample_timer := 0.0
var _deck_sample_dirty := true
var _deck_center := Vector3.ZERO
var _deck_radius := 1.0
var _sample_wave_time := -INF
var _sample_wave_settings := Vector3.ZERO
var _sample_origin := Vector3.ZERO
var _sample_basis := Basis.IDENTITY
var _sample_crest := 0.0
var _motion_frame := -1
var _motion_wave_time := -INF
var _motion_level := false
var _pending_motion_delta := 0.0
var upgrade_tier := 0
var rowboat_built := false
var _course_active := false
var _course_target := Vector3.ZERO
var _arrival_radius := 14.0
var anchored := false
var _paddle_velocity := Vector3.ZERO
var _anchor_rig: Node3D
var _anchor_tween: Tween
var _skip_settle_frames:=0


func _ready() -> void:
	add_to_group("build_surface")
	add_to_group("raft")
	_markers = [
		get_node_or_null("F1"),
		get_node_or_null("F2"),
		get_node_or_null("F3"),
		get_node_or_null("F4"),
	]
	rotation = Vector3.ZERO
	var starter := preload("res://scripts/starter_raft_visual.gd").create()
	add_child(starter)
	for visual in starter.find_children("*","GeometryInstance3D",true,false):
		visual.ignore_occlusion_culling = true
	var old_deck := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if old_deck != null: old_deck.hide()
	set_anchored(bool(Inventory.loaded_meta.get("raft_anchored",false)),false)

func _get_ocean() -> Ocean:
	if ocean == null or not is_instance_valid(ocean):
		ocean = get_tree().get_first_node_in_group("ocean") as Ocean
	return ocean

func set_upgrade_tier(tier: int) -> void:
	upgrade_tier = clampi(maxi(upgrade_tier, tier), 0, 2)
	_refresh_upgrade_visuals()

## Shark-bitten foundations drag in the water: RaftDefense lowers this to as
## little as 0.55 until the bites are patched. 1.0 means an intact hull.
var hull_condition := 1.0

func get_navigation_speed() -> float:
	var condition := clampf(hull_condition, 0.5, 1.0)
	match upgrade_tier:
		1:
			return 2.7 * condition # canvas sail
		2:
			return 4.8 * condition # small outboard motor
	return 1.8 * condition if rowboat_built else 0.0

func set_rowboat_built(value: bool) -> void:
	rowboat_built=value
	var old:=get_node_or_null("RowboatVisual")
	if old!=null:old.queue_free()

func _build_rowboat_visual() -> void:
	if get_node_or_null("RowboatVisual")!=null:return
	var rig:=Node3D.new();rig.name="RowboatVisual";rig.position=Vector3(0,.42,.72);add_child(rig)
	var wood:=OBJECT_MATERIALS.make(OBJECT_MATERIALS.Kind.WOOD,Color(.30,.16,.075),.94)
	var hull_shape:=CapsuleMesh.new();hull_shape.radius=.58;hull_shape.height=2.3;hull_shape.radial_segments=12;hull_shape.rings=5
	var hull:=MeshInstance3D.new();hull.name="RoundedBoatHull";hull.mesh=hull_shape;hull.material_override=wood;hull.rotation.x=PI/2;hull.position.y=-.05;rig.add_child(hull)
	for i in 5:
		var plank:=BoxMesh.new();plank.size=Vector3(2.1,.12,.18)
		var mesh:=MeshInstance3D.new();mesh.mesh=plank;mesh.material_override=wood
		mesh.position=Vector3(0,.05,-.56+float(i)*.28);rig.add_child(mesh)
	for x in [-1.0,1.0]:
		var side:=BoxMesh.new();side.size=Vector3(.14,.36,1.45)
		var wall:=MeshInstance3D.new();wall.mesh=side;wall.material_override=wood;wall.position=Vector3(x,.20,0);rig.add_child(wall)
	var seat:=BoxMesh.new();seat.size=Vector3(1.5,.12,.22)
	var seat_mesh:=MeshInstance3D.new();seat_mesh.mesh=seat;seat_mesh.material_override=wood;seat_mesh.position=Vector3(0,.36,0);rig.add_child(seat_mesh)

func set_course(target: Vector3,arrival: float=14.0) -> bool:
	if anchored or get_navigation_speed() <= 0.0:
		return false
	_arrival_radius=clampf(arrival,4,80)
	_paddle_velocity=Vector3.ZERO
	_course_target = Vector3(target.x, global_position.y, target.z)
	_course_active = Vector2(_course_target.x - global_position.x,
			_course_target.z - global_position.z).length() > _arrival_radius + 1.0
	return true

func clear_course() -> void:
	_course_active = false

func skip_course() -> bool:
	if anchored or not can_skip_course():return false
	var destination:=COURSE_SKIP.landing(self,_course_target,_arrival_radius)
	if not destination.is_finite():return false
	var actor:=get_tree().get_first_node_in_group("player") as CharacterBody3D
	var movement:=destination-global_position
	var was_synced:=sync_to_physics
	sync_to_physics=false;global_position=destination;force_update_transform()
	PhysicsServer3D.body_set_state(get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,global_transform)
	reset_physics_interpolation();sync_to_physics=was_synced;_skip_settle_frames=2
	if actor != null:
		actor.global_position+=movement;actor.reset_physics_interpolation()
	_motion_frame=-1;_sample_wave_time=-INF;_pending_motion_delta=0
	return true

func can_skip_course() -> bool:
	return not anchored and COURSE_SKIP.can_skip(self,_arrival_radius)

func has_active_course() -> bool:
	return _course_active

func get_course_distance() -> float:
	if not _course_active:
		return 0.0
	return Vector2(_course_target.x - global_position.x,
			_course_target.z - global_position.z).length()

func register_sample_point(marker: Node3D) -> void:
	_deck_sample_dirty=true
	if marker != null and not _extra_sample_points.has(marker):
		_extra_sample_points.append(marker)

func unregister_sample_point(marker: Node3D) -> void:
	_deck_sample_dirty=true
	_extra_sample_points.erase(marker)

func _physics_process(delta: float) -> void:
	_pending_motion_delta+=delta
	if _skip_settle_frames>0:_skip_settle_frames-=1;return
	var oc := _get_ocean()
	var frame := Engine.get_process_frames()
	var wave_time := oc._time if oc != null else 0.0
	var actor := get_tree().get_first_node_in_group("player")
	var level_deck := actor != null and (bool(actor.get("build_mode")) or is_instance_valid(actor.get("_editing")))
	if frame == _motion_frame and wave_time == _motion_wave_time and level_deck == _motion_level and not _deck_sample_dirty:
		return
	_motion_frame=frame
	_motion_wave_time=wave_time
	_motion_level=level_deck
	delta=_pending_motion_delta
	_pending_motion_delta=0.0
	var before_move := global_position
	var next_position := navigation_position(delta)
	var horizontal_delta := next_position-before_move
	if horizontal_delta.length_squared() > 0.000001:
		_carry_passenger(before_move, horizontal_delta)
	_update_motor_audio(horizontal_delta, delta)

	if oc == null:
		global_position=next_position
		return
	_deck_sample_timer+=delta
	if _deck_sample_dirty or _deck_sample_timer>=0.5:
		_refresh_deck_samples()
	var next_rotation := _swell_rotation(oc,delta,next_position)
	var next_basis := (get_parent() as Node3D).global_basis*Basis.from_euler(next_rotation)
	var crest := _deck_crest(oc,next_position,next_basis)
	var time := float(oc.get("_time"))
	var bob := sin(time*0.84)*0.003+sin(time*1.19+1.3)*0.002
	# A loaded log raft is heavy: it rides only part of each swell, so the deck
	# and the camera on it rise and fall gently instead of copying every wave.
	var calm_crest := lerpf(oc.global_position.y,crest,heave_follow)
	var target_y := calm_crest+clampf(float_height,0.035,0.07)+bob
	var smooth_y := lerpf(global_position.y,target_y,1.0-exp(-follow_speed*delta))
	next_position.y=clampf(smooth_y,calm_crest+0.035,calm_crest+0.085)
	global_transform=Transform3D(next_basis,next_position)

## The outboard motor is heard only while it is actually pushing the raft:
## it starts low, rises in pitch with speed and fades out when the raft stops.
var _motor_audio: AudioStreamPlayer3D
var _motor_level := 0.0
func _update_motor_audio(moved: Vector3, delta: float) -> void:
	if upgrade_tier < 2 and _motor_audio == null: return
	var speed := Vector2(moved.x, moved.z).length()/maxf(delta, .001)
	var running := upgrade_tier >= 2 and _course_active and speed > .4
	_motor_level = move_toward(_motor_level, 1.0 if running else 0.0, delta*(1.5 if running else .8))
	if _motor_level <= .001:
		if _motor_audio != null and _motor_audio.playing: _motor_audio.stop()
		return
	if _motor_audio == null:
		var stream := (preload("res://audio/contact/motor_loop.wav") as AudioStreamWAV).duplicate() as AudioStreamWAV
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = floori(float(stream.data.size())/2.0)
		_motor_audio = AudioStreamPlayer3D.new()
		_motor_audio.name = "MotorAudio"
		_motor_audio.stream = stream
		_motor_audio.unit_size = 10
		_motor_audio.max_distance = 60
		_motor_audio.position = Vector3(0, .3, 1.1)
		add_child(_motor_audio)
	if not _motor_audio.playing: _motor_audio.play()
	_motor_audio.volume_db = linear_to_db(maxf(_motor_level, .001))-10.0
	_motor_audio.pitch_scale = lerpf(.75, 1.05, clampf(speed/get_navigation_speed() if get_navigation_speed() > 0 else 0.0, 0.0, 1.0))*lerpf(.85, 1.0, _motor_level)

func _deck_crest(oc: Ocean, origin: Vector3, deck_basis: Basis) -> float:
	var settings := Vector3(oc.wave_height*oc.sea_scale,oc.wave_speed,oc.global_position.y)
	var motion := origin-_sample_origin
	var dx := deck_basis.x-_sample_basis.x
	var dz := deck_basis.z-_sample_basis.z
	var horizontal := absf(motion.x)+absf(motion.z) \
			+_deck_radius*(absf(dx.x)+absf(dx.z)+absf(dz.x)+absf(dz.z))
	var vertical := _deck_radius*(absf(dx.y)+absf(dz.y))
	if _sample_wave_time == oc._time and _sample_wave_settings == settings \
			and horizontal <= 0.12 and vertical <= 0.025:
		return _sample_crest+oc.get_wave_slope_bound()*horizontal+vertical
	_sample_crest=oc.get_deck_crest(origin,deck_basis,_deck_samples)
	_sample_wave_time=oc._time
	_sample_wave_settings=settings
	_sample_origin=origin
	_sample_basis=deck_basis
	return _sample_crest

func _swell_rotation(oc: Ocean,delta: float,next_position: Vector3) -> Vector3:
	var player := get_tree().get_first_node_in_group("player")
	if player!=null and (bool(player.get("build_mode")) or is_instance_valid(player.get("_editing"))):
		return Vector3(0,rotation.y,0)
	var yaw_basis := Basis(Vector3.UP,rotation.y)
	var center := next_position+yaw_basis*_deck_center
	var span := clampf(_deck_radius*0.5,1.0,4.0)
	var dx := yaw_basis.x*span
	var dz := yaw_basis.z*span
	var pitch := atan((oc.get_height(center-dz)-oc.get_height(center+dz))/(2.0*span))*0.30
	var roll := atan((oc.get_height(center+dx)-oc.get_height(center-dx))/(2.0*span))*0.30
	var limit := minf(0.016,0.06/maxf(_deck_radius,1.0))
	var follow := 1.0-exp(-1.6*delta)
	return Vector3(lerp_angle(rotation.x,clampf(pitch,-limit,limit),follow),rotation.y,
			lerp_angle(rotation.z,clampf(roll,-limit,limit),follow))

var _deck_half := Vector2.ONE
## Things that drift against the raft go round it: never under it, never held at
## its edge. Returns the speed that takes them clear, zero when they are clear.
func way_round(at: Vector3, room: float = .55) -> Vector3:
	if absf(at.x-global_position.x)+absf(at.z-global_position.z)>_deck_radius*2.0+4.0: return Vector3.ZERO
	var local := global_transform.affine_inverse()*at-_deck_center
	var over := Vector2(_deck_half.x+room-absf(local.x),_deck_half.y+room-absf(local.z))
	if over.x<=0.0 or over.y<=0.0: return Vector3.ZERO
	var sx := 1.0 if local.x>=0.0 else -1.0
	var sz := 1.0 if local.z>=0.0 else -1.0
	# Out over the near side and along it to the nearer corner.
	var out := Vector3(sx*1.5*clampf(over.x*3.0,.2,1.0),0,sz*.7) if over.x<over.y else Vector3(sx*.7,0,sz*1.5*clampf(over.y*3.0,.2,1.0))
	return global_basis*out

func _refresh_deck_samples() -> void:
	_deck_sample_dirty=false;_deck_sample_timer=0.0
	_sample_wave_time=-INF
	var origins: Array[Vector3]=[Vector3.ZERO]
	var built := get_node_or_null("BuiltPieces")
	if built!=null:
		for child in built.get_children():
			if child is Node3D and str(child.name).begins_with("Foundation") and absf(child.position.y)<0.2:
				origins.append(child.position)
	var unique := {}
	for center in origins:
		for x in [-1.0,0.0,1.0]:
			for z in [-1.0,0.0,1.0]:
				unique[Vector3(center.x+x,0,center.z+z)]=true
	_deck_samples=PackedVector3Array(unique.keys())
	var low := Vector3.ZERO
	var high := Vector3.ZERO
	_deck_radius=1.0
	for at in _deck_samples:
		low=low.min(at);high=high.max(at)
		_deck_radius=maxf(_deck_radius,maxf(absf(at.x),absf(at.z)))
	_deck_center=(low+high)*0.5
	_deck_half=Vector2(high.x-low.x,high.z-low.z)*0.5

func _course_position(delta: float) -> Vector3:
	if anchored or not _course_active:
		return global_position
	var to_target := Vector2(_course_target.x - global_position.x,
			_course_target.z - global_position.z)
	var distance := to_target.length()
	if distance <= _arrival_radius:
		_course_active = false
		return global_position
	var travel := minf(distance - _arrival_radius, get_navigation_speed() * delta)
	var direction := to_target / maxf(distance, 0.001)
	if distance - travel <= _arrival_radius:
		_course_active = false
	return global_position+Vector3(direction.x*travel,0,direction.y*travel)

func paddle_stroke(direction: Vector3) -> bool:
	if anchored or not direction.is_finite():return false
	direction.y=0
	if direction.length_squared()<0.01:return false
	clear_course()
	_paddle_velocity=(_paddle_velocity+direction.normalized()*1.35).limit_length(2.3)
	return true

func navigation_position(delta: float) -> Vector3:
	if anchored:return global_position
	var next := _course_position(delta)
	if not _course_active and _paddle_velocity.length_squared()>.0001:
		var drag := exp(-.9*delta)
		next+=_paddle_velocity*(1.0-drag)/.9
		_paddle_velocity*=drag
	for island in get_tree().get_nodes_in_group("biome_island"):
		var local: Vector3=island.to_local(next)
		if Vector2(local.x,local.z).length()>50:continue
		if island.call("height_at",Vector2(local.x,local.z)) > -1.6:
			_paddle_velocity=Vector3.ZERO;clear_course();return global_position
	return next

func set_anchored(enabled: bool,animate: bool=true) -> void:
	anchored=enabled
	if enabled:clear_course();_paddle_velocity=Vector3.ZERO
	if _anchor_rig==null and enabled:
		_anchor_rig=Node3D.new();_anchor_rig.name="AnchorRig";_anchor_rig.position=Vector3(.85,0,.7);add_child(_anchor_rig)
		var anchor:=preload("res://scripts/survival_tool_visual.gd").create("Anchor");anchor.name="Anchor";_anchor_rig.add_child(anchor)
		var rope_mat:=OBJECT_MATERIALS.make(OBJECT_MATERIALS.Kind.CLOTH,Color(.35,.25,.13),.98)
		var new_rope:=preload("res://scripts/machine_visual.gd").cylinder(_anchor_rig,Vector3(0,-2,0),.012,4,rope_mat);new_rope.name="AnchorRope"
	if _anchor_rig==null:return
	if _anchor_tween!=null and _anchor_tween.is_valid():_anchor_tween.kill()
	var iron:=_anchor_rig.get_node_or_null("IronAnchor") as Node3D
	if iron == null:
		iron = _anchor_rig.find_child("IronAnchor", true, false) as Node3D
	if iron == null:
		iron = _anchor_rig.get_node_or_null("Anchor") as Node3D
	var rope:=_anchor_rig.get_node_or_null("AnchorRope") as Node3D
	if iron == null or rope == null: return
	rope.show()
	_anchor_rig.show()
	if animate:
		_anchor_tween=create_tween().set_parallel(true)
		_anchor_tween.tween_property(iron,"position:y",-4.0 if enabled else .02,.8)
		_anchor_tween.tween_property(rope,"scale:y",1.0 if enabled else .01,.8)
		_anchor_tween.tween_property(rope,"position:y",-2.0 if enabled else .0,.8)
		if not enabled:_anchor_tween.chain().tween_callback(_anchor_rig.hide)
	else:
		iron.position.y=-4.0 if enabled else .02;rope.visible=enabled;_anchor_rig.visible=enabled

func _carry_passenger(raft_before_move: Vector3, movement: Vector3) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or player.get("is_swimming") == true:
		return
	var relative := player.global_position - raft_before_move
	var horizontal_distance := Vector2(relative.x, relative.z).length()
	if horizontal_distance > 15.0 or relative.y < -0.3 or relative.y > 7.0:
		return
	player.global_position += movement

func _refresh_upgrade_visuals() -> void:
	var decoration := get_node_or_null("StarterRaftVisual/DecorativeRig") as Node3D
	if decoration != null: decoration.visible = upgrade_tier == 0
	if upgrade_tier >= 1 and get_node_or_null("SailUpgradeVisual") == null:
		_build_sail_visual()
	if upgrade_tier >= 2 and get_node_or_null("MotorUpgradeVisual") == null:
		_build_motor_visual()

func _build_sail_visual() -> void:
	var rig := Node3D.new()
	rig.name = "SailUpgradeVisual"
	rig.position = Vector3(0.0, 0.16, -0.15)
	add_child(rig)
	# Spars and rigging share the rowboat's timber and rope material.
	var spars := ROWBOAT_ART._begin()
	ROWBOAT_ART._sweep(spars, [Vector3.ZERO, Vector3(0, 1.9, 0), Vector3(0, 3.8, 0)], ROWBOAT_ART._round(0.062, 8), ROWBOAT_ART.OAK, 0.3, true, 1.0, Vector3.BACK)
	_spar(rig, spars, "Mast")
	for spar in [["Boom", 1.18], ["Yard", 3.55]]:
		spars = ROWBOAT_ART._begin()
		ROWBOAT_ART._sweep(spars, [Vector3(-1.14, spar[1], -0.06), Vector3(0, spar[1], -0.06), Vector3(1.14, spar[1], -0.06)], ROWBOAT_ART._round(0.038, 7), ROWBOAT_ART.OAK, 0.8, true)
		_spar(rig, spars, spar[0])
	spars = ROWBOAT_ART._begin()
	for side in [-1.0, 1.0]:
		ROWBOAT_ART._sweep(spars, [Vector3(0, 3.72, 0), Vector3(side * 0.82, 0.02, 0.55)], ROWBOAT_ART._round(0.012, 4), ROWBOAT_ART.ROPE, 0.2, true)
		ROWBOAT_ART._sweep(spars, [Vector3(side * 1.1, 1.18, -0.06), Vector3(side * 0.82, 0.02, 0.55)], ROWBOAT_ART._round(0.01, 4), ROWBOAT_ART.ROPE, 0.6, true)
	_spar(rig, spars, "Rigging")
	var sail := MeshInstance3D.new()
	sail.name = "Canvas"
	sail.mesh = _sail_mesh()
	var canvas := StandardMaterial3D.new()
	canvas.albedo_texture = preload("res://textures/construction/survivalist_weave.png")
	canvas.vertex_color_use_as_albedo = true
	canvas.vertex_color_is_srgb = true
	canvas.uv1_scale = Vector3(5, 5, 1)
	canvas.roughness = 0.95
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	sail.material_override = canvas
	sail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(sail)

func _spar(parent: Node3D, surface: SurfaceTool, node_name: String) -> void:
	surface.generate_tangents()
	_add_mesh(parent, node_name, surface.commit(), ROWBOAT_ART.material(), Vector3.ZERO)

## A bellied canvas laced between the two spars: sewn panels and a patch.
static func _sail_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ACROSS := 18
	const DOWN := 10
	for row in DOWN:
		for column in ACROSS:
			# Every third column is a doubled seam.
			var tint := Color(0.70, 0.63, 0.47) if column % 3 == 0 else Color(0.86, 0.80, 0.64)
			if column % 6 >= 3: tint = tint.darkened(0.05)
			if row >= 6 and row <= 7 and column >= 11 and column <= 13: tint = Color(0.62, 0.45, 0.32)
			for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u := float(column + corner.x) / ACROSS
				var v := float(row + corner.y) / DOWN
				var belly := sin(u * PI) * sin(v * PI * 0.9 + 0.1)
				surface.set_color(tint.darkened(0.12 * (1.0 - sin(v * PI))))
				surface.set_uv(Vector2(u, v))
				surface.add_vertex(Vector3((u - 0.5) * 2.16, 3.53 - v * 2.33, -0.07 - belly * 0.26))
	surface.generate_normals()
	return surface.commit()

func _build_motor_visual() -> void:
	var rig := Node3D.new()
	rig.name = "MotorUpgradeVisual"
	rig.position = Vector3(0.0, 0.05, 1.02)
	add_child(rig)

	var atlas_tex: Texture2D = null
	if ResourceLoader.exists("res://textures/salvage/motor_machinery_atlas.jpg"):
		atlas_tex = load("res://textures/salvage/motor_machinery_atlas.jpg")

	var cowl_mat := OBJECT_MATERIALS.make(OBJECT_MATERIALS.Kind.PLASTIC, Color(0.46, 0.10, 0.06), 0.34)

	var prop_mat := StandardMaterial3D.new()
	prop_mat.albedo_color = Color(0.86, 0.90, 0.94)
	prop_mat.roughness = 0.20
	prop_mat.metallic = 0.92
	if atlas_tex != null:
		prop_mat.albedo_texture = atlas_tex

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.22, 0.24, 0.26)
	iron_mat.roughness = 0.65
	iron_mat.metallic = 0.70
	if atlas_tex != null:
		iron_mat.albedo_texture = atlas_tex

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.84, 0.72, 0.40)
	brass_mat.roughness = 0.30
	brass_mat.metallic = 0.85

	var rubber_mat := StandardMaterial3D.new()
	rubber_mat.albedo_color = Color(0.08, 0.08, 0.08)
	rubber_mat.roughness = 0.88

	var case_mesh := CylinderMesh.new()
	case_mesh.top_radius = 0.19
	case_mesh.bottom_radius = 0.24
	case_mesh.height = 0.34
	case_mesh.radial_segments = 10
	_add_mesh(rig, "EngineCase", case_mesh, cowl_mat, Vector3(0.0, 0.21, 0.0))
	var trim_mesh := CylinderMesh.new()
	trim_mesh.top_radius = 0.245
	trim_mesh.bottom_radius = 0.245
	trim_mesh.height = 0.04
	trim_mesh.radial_segments = 10
	_add_mesh(rig, "CowlTrim", trim_mesh, OBJECT_MATERIALS.make(OBJECT_MATERIALS.Kind.PLASTIC, Color(0.66, 0.60, 0.44), 0.42), Vector3(0.0, 0.06, 0.0))

	var head_mesh := CylinderMesh.new()
	head_mesh.top_radius = 0.18
	head_mesh.bottom_radius = 0.20
	head_mesh.height = 0.10
	head_mesh.radial_segments = 14
	_add_mesh(rig, "FuelCap", head_mesh, cowl_mat, Vector3(0.0, 0.42, -0.02))

	var starter_mesh := CylinderMesh.new()
	starter_mesh.top_radius = 0.05
	starter_mesh.bottom_radius = 0.05
	starter_mesh.height = 0.035
	_add_mesh(rig, "StarterPull", starter_mesh, iron_mat, Vector3(0.0, 0.48, -0.05))

	for vent_i in range(2):
		var vent := BoxMesh.new()
		vent.size = Vector3(0.24, 0.015, 0.008)
		_add_mesh(rig, "AirVent%d" % vent_i, vent, iron_mat, Vector3(0.0, 0.22 - vent_i * 0.04, -0.215))

	var clamp_mesh := BoxMesh.new()
	clamp_mesh.size = Vector3(0.34, 0.22, 0.18)
	_add_mesh(rig, "TransomBracket", clamp_mesh, iron_mat, Vector3(0.0, 0.02, -0.16))

	for screw_side in [-0.11, 0.11]:
		var screw := CylinderMesh.new()
		screw.top_radius = 0.018
		screw.bottom_radius = 0.018
		screw.height = 0.12
		_add_mesh(rig, "ClampScrew", screw, brass_mat, Vector3(screw_side, 0.04, -0.24), Vector3(PI * 0.5, 0, 0))

	var tiller := CylinderMesh.new()
	tiller.top_radius = 0.016
	tiller.bottom_radius = 0.016
	tiller.height = 0.46
	_add_mesh(rig, "TillerArm", tiller, prop_mat, Vector3(-0.16, 0.20, -0.26), Vector3(-0.25, 0.15, 0))
	var grip := CylinderMesh.new()
	grip.top_radius = 0.024
	grip.bottom_radius = 0.024
	grip.height = 0.14
	_add_mesh(rig, "ThrottleGrip", grip, rubber_mat, Vector3(-0.19, 0.23, -0.46), Vector3(-0.25, 0.15, 0))

	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.065
	shaft.bottom_radius = 0.052
	shaft.height = 0.65
	shaft.radial_segments = 12
	_add_mesh(rig, "Shaft", shaft, iron_mat, Vector3(0.0, -0.32, 0.08))

	var anti_plate := BoxMesh.new()
	anti_plate.size = Vector3(0.30, 0.022, 0.36)
	_add_mesh(rig, "CavitationPlate", anti_plate, iron_mat, Vector3(0.0, -0.58, 0.14))

	var torpedo := CylinderMesh.new()
	torpedo.top_radius = 0.062
	torpedo.bottom_radius = 0.062
	torpedo.height = 0.42
	torpedo.radial_segments = 12
	_add_mesh(rig, "TorpedoGearcase", torpedo, iron_mat, Vector3(0.0, -0.72, 0.14), Vector3(PI * 0.5, 0, 0))

	var skeg := BoxMesh.new()
	skeg.size = Vector3(0.022, 0.22, 0.28)
	_add_mesh(rig, "SkegFin", skeg, iron_mat, Vector3(0.0, -0.83, 0.12))

	var prop_hub := CylinderMesh.new()
	prop_hub.top_radius = 0.046
	prop_hub.bottom_radius = 0.046
	prop_hub.height = 0.09
	_add_mesh(rig, "PropellerHub", prop_hub, prop_mat, Vector3(0.0, -0.72, 0.33), Vector3(PI * 0.5, 0, 0))

	var prop := BoxMesh.new()
	prop.size = Vector3(0.50, 0.045, 0.09)
	_add_mesh(rig, "PropellerA", prop, prop_mat, Vector3(0.0, -0.72, 0.33), Vector3(0, 0, 0.35))
	var prop_cross := BoxMesh.new()
	prop_cross.size = Vector3(0.09, 0.045, 0.50)
	_add_mesh(rig, "PropellerB", prop_cross, prop_mat, Vector3(0.0, -0.72, 0.33), Vector3(0, 0, -0.35))

func _add_mesh(parent: Node3D, node_name: String, mesh: Mesh, material: Material,
		at: Vector3, euler: Vector3 = Vector3.ZERO) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.rotation = euler
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

func _mat(color: Color, roughness: float, metallic: float = 0.0) -> Material:
	var kind := OBJECT_MATERIALS.Kind.METAL if metallic > 0.5 else OBJECT_MATERIALS.Kind.WOOD
	return OBJECT_MATERIALS.make(kind, color, roughness, metallic)
