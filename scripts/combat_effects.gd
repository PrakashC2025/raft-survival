extends Node3D
## Pooled combat visuals: energy bolts, tracers, muzzle flash, gun smoke, sparks,
## fire and smoke explosions, scorch marks, spent cases and shock rings. Every
## node is made once and reused, so a fight allocates nothing. Lights are drawn
## as sprites because phones have glow switched off; one real light is shared.
const KIT := preload("res://scripts/machine_kit.gd")
const BOLTS := 18
const TRACERS := 8
const BURSTS := 6
const MARKS := 32
const CASES := 10
var player: CharacterBody3D
var bolts: Array[Dictionary] = []
var _tracers: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _flash: MeshInstance3D
var _puffs: Array[CPUParticles3D] = []
var _next_puff := 0
var _marks: Array[MeshInstance3D] = []
var _next_mark := 0
var _cases: Array[Dictionary] = []
var _next_case := 0
var _light: OmniLight3D
var _light_left := 0.0
var _light_time := 1.0
var _light_energy := 0.0
var _flash_left := 0.0
const SMOKE := preload("res://textures/fx/smoke.png")
const FIRE := preload("res://textures/fx/fire.png")
const FLASH := preload("res://textures/fx/flash.png")
var surfaces: Node3D
const GLOW := preload("res://textures/fx/glow.png")
const SCORCH := preload("res://textures/fx/scorch.png")
var _blasts: Array[Dictionary] = []
var _next_blast := 0
signal player_struck(from: Vector3, damage: float, zone: String)
signal missile_burst(at: Vector3)
const MISSILES := 4
const MISSILE_SPEED := 10.5
const MISSILE_TURN := 1.15       # radians a second: side-stepping late beats it
## Where on the survivor a shot lands decides how much it hurts.
const ZONES := {"head":1.6,"body":1.0,"shoulder":.8,"leg":.6}
var missiles: Array[Dictionary] = []
var _dusts: Array[CPUParticles3D] = []
var _next_dust := 0

## `up` is metres above the middle of the body, `side` metres off its centre line.
static func zone_at(up: float, side: float) -> String:
	if up>.56: return "head"
	if up<-.12: return "leg"
	return "shoulder" if up>.22 and absf(side)>.15 else "body"

static func glow(color: Color, additive: bool = true) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	return material

## Camera-facing sprite material. `sheet` 2 picks one of four pictures.
static func sprite(texture: Texture2D, additive: bool, sheet: int = 1, particles: bool = true) -> StandardMaterial3D:
	var material := glow(Color.WHITE,additive)
	material.albedo_texture = texture
	material.vertex_color_use_as_albedo = particles
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if particles else BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	if sheet>1:
		material.particles_anim_h_frames = sheet
		material.particles_anim_v_frames = sheet
		material.particles_anim_loop = false
	return material

func _cloud(texture: Texture2D, additive: bool, size: float, count: int, life: float, colors: Array, grow: Vector2) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*size
	quad.material = sprite(texture,additive,2)
	particles.mesh = quad
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = .92
	particles.local_coords = false
	particles.amount = count
	particles.lifetime = life
	particles.spread = 180.0
	particles.angle_min = -180.0;particles.angle_max = 180.0
	particles.angular_velocity_min = -28.0;particles.angular_velocity_max = 28.0
	particles.anim_offset_min = 0.0;particles.anim_offset_max = 1.0
	particles.damping_min = 2.0;particles.damping_max = 4.0
	var curve := Curve.new()
	curve.add_point(Vector2(0,grow.x),0,3.0)
	curve.add_point(Vector2(1,grow.y))
	particles.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0,.18,.55,1])
	ramp.colors = PackedColorArray(colors)
	particles.color_ramp = ramp
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	return particles

func _mesh(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node

static func _spindle(radius: float, length: float) -> ArrayMesh:
	var key := "spindle%.3f_%.2f"%[radius,length]
	var done := KIT.cached(key)
	if done!=null: return done
	var kit := KIT.new()
	kit.lathe(PackedVector2Array([Vector2(0,-length*.5),Vector2(radius,-length*.12),Vector2(radius,length*.22),Vector2(0,length*.5)]),Vector3.ZERO,Color.WHITE,0,Vector3(-PI/2,0,0),8)
	return kit.finish(key)

func _ready() -> void:
	top_level = true
	for index in BOLTS:
		var shell := _mesh(_spindle(.11,1.15),glow(Color(1.0,.16,.04,.75)))
		var heart := MeshInstance3D.new()
		heart.mesh = _spindle(.045,.85)
		heart.material_override = glow(Color(1,.92,.75),false)
		heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.add_child(heart)
		var halo := MeshInstance3D.new()
		var halo_quad := QuadMesh.new()
		halo_quad.size = Vector2.ONE*1.25
		halo.mesh = halo_quad
		halo.material_override = _halo_material()
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.add_child(halo)
		bolts.append({"node":shell,"live":false})
	for index in TRACERS:
		_tracers.append({"node":_mesh(_spindle(.5,1.0),glow(Color(1,.85,.45,.9))),"left":0.0,"time":.06})
	for index in BURSTS:
		var particles := CPUParticles3D.new()
		var chip := BoxMesh.new()
		chip.size = Vector3(.05,.05,.12)
		chip.material = glow(Color(1,1,1,1),false)
		(chip.material as StandardMaterial3D).vertex_color_use_as_albedo = true
		particles.mesh = chip
		particles.emitting = false
		particles.one_shot = true
		particles.explosiveness = .95
		particles.local_coords = false
		particles.spread = 180.0
		particles.gravity = Vector3(0,-9.0,0)
		particles.particle_flag_align_y = true
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0,.35,1])
		ramp.colors = PackedColorArray([Color(1,.95,.7),Color(1,.42,.08),Color(.25,.05,.02,0)])
		particles.color_ramp = ramp
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(particles)
		_bursts.append({"node":particles,"left":0.0,"time":.6})
	for index in 3:
		_blasts.append({
			"fire":_cloud(FIRE,true,1.5,12,.55,[Color(1,1,1,1),Color(1,.86,.62,1),Color(.95,.40,.16,.7),Color(.3,.06,.02,0)],Vector2(.35,1.25)),
			"smoke":_cloud(SMOKE,false,2.0,14,2.6,[Color(.10,.09,.085,0),Color(.16,.145,.135,.85),Color(.30,.29,.285,.55),Color(.52,.52,.53,0)],Vector2(.35,1.7))})
	for index in 4:
		_puffs.append(_cloud(SMOKE,false,.26,3,.55,[Color(.9,.88,.84,.0),Color(.85,.84,.82,.26),Color(.8,.8,.8,.12),Color(.8,.8,.8,0)],Vector2(.4,1.8)))
	for index in 3:
		_dusts.append(_cloud(SMOKE,false,1.1,9,1.5,[Color(.72,.69,.63,0),Color(.70,.67,.61,.62),Color(.74,.71,.66,.30),Color(.78,.76,.72,0)],Vector2(.35,1.5)))
	for index in MISSILES:
		var body := _mesh(_missile_mesh(),null)
		var fire := MeshInstance3D.new()
		var fire_quad := QuadMesh.new()
		fire_quad.size = Vector2.ONE*.75
		fire.mesh = fire_quad
		fire.material_override = _halo_material()
		fire.position.z = .34
		fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(fire)
		var trail := _cloud(SMOKE,false,.42,26,1.3,[Color(.95,.9,.85,.0),Color(.80,.79,.78,.50),Color(.72,.72,.72,.24),Color(.7,.7,.7,0)],Vector2(.4,1.7))
		trail.one_shot = false;trail.explosiveness = 0.0;trail.gravity = Vector3(0,.35,0)
		trail.initial_velocity_max = .25
		missiles.append({"node":body,"trail":trail,"live":false})
	var mark := QuadMesh.new()
	mark.size = Vector2(.13,.13)
	for index in MARKS:
		var material := glow(Color.WHITE,false)
		material.albedo_texture = SCORCH
		material.render_priority = 1
		_marks.append(_mesh(mark,material))
	for index in CASES:
		var shell := _mesh(_case_mesh(),null)
		_cases.append({"node":shell,"left":0.0})
	_light = OmniLight3D.new()
	_light.shadow_enabled = false
	_light.omni_range = 9.0
	_light.visible = false
	add_child(_light)
	for index in 3:
		var torus := TorusMesh.new()
		torus.inner_radius = .90;torus.outer_radius = 1.0;torus.rings = 40;torus.ring_segments = 6
		_rings.append({"node":_mesh(torus,glow(Color(1,.3,.1,.8))),"left":0.0,"time":1.0,"from":0.0,"to":1.0})
	var flare := QuadMesh.new()
	flare.size = Vector2.ONE*.42
	_flash = _mesh(flare,sprite(FLASH,true,1,false))

static var _halo: StandardMaterial3D
static func _halo_material() -> StandardMaterial3D:
	if _halo==null:
		_halo = sprite(GLOW,true,1,false)
		_halo.albedo_color = Color(1,.20,.05,.60)
	return _halo

static func _missile_mesh() -> ArrayMesh:
	var done := KIT.cached("missile")
	if done!=null: return done
	var kit := KIT.new()
	kit.lathe(PackedVector2Array([Vector2(.030,-.30),Vector2(.050,-.26),Vector2(.052,.12),Vector2(.036,.22),Vector2(0,.30)]),Vector3.ZERO,Color(.40,.42,.43),.6,Vector3(-PI/2,0,0),14)
	kit.ring(.052,.006,Vector3(0,0,-.08),Color(.65,.18,.03),.2,Vector3(PI/2,0,0),14,false,.05)
	for fin in 4: kit.box(Vector3(.006,.10,.12),Vector3(sin(fin*PI/2)*.07,cos(fin*PI/2)*.07,.22),Color(.16,.17,.18),.5,Vector3(0,0,-fin*PI/2),.002)
	return kit.finish("missile")

static func _case_mesh() -> ArrayMesh:
	var done := KIT.cached("spent_case")
	if done!=null: return done
	var kit := KIT.new()
	kit.lathe(PackedVector2Array([Vector2(0,-.012),Vector2(.0055,-.012),Vector2(.0055,.012),Vector2(.0045,.012)]),Vector3.ZERO,Color(.62,.44,.16),.9,Vector3.ZERO,8)
	return kit.finish("spent_case")

# ------------------------------------------------------------------- spawn
func bolt(from: Vector3, motion: Vector3, damage: float, scale_by: float = 1.0) -> void:
	for entry in bolts:
		if entry.live: continue
		entry.live = true;entry.velocity = motion;entry.damage = damage;entry.left = 4.0;entry.origin = from;entry.passed = false
		var node := entry.node as MeshInstance3D
		node.global_position = from
		_point(node,motion,scale_by)
		node.visible = true
		return

## A slow guided missile. It turns only so fast, and it bursts on whatever it
## meets first, so a wall between you and it takes the blast.
func missile(from: Vector3, motion: Vector3) -> bool:
	for entry in missiles:
		if entry.live: continue
		entry.live = true;entry.velocity = motion.normalized()*MISSILE_SPEED*.55;entry.left = 6.5
		var node := entry.node as Node3D
		node.global_position = from
		_point(node,motion,1.0)
		node.visible = true
		var trail := entry.trail as CPUParticles3D
		trail.global_position = from
		trail.emitting = true
		return true
	return false

func _fly_missiles(delta: float) -> void:
	for entry in missiles:
		if not entry.live: continue
		var node := entry.node as Node3D
		var from := node.global_position
		entry.left -= delta
		var way: Vector3 = entry.velocity.normalized()
		var speed := minf(MISSILE_SPEED,entry.velocity.length()+9.0*delta)
		var close := false
		if is_instance_valid(player):
			var goal := player.global_position+Vector3.UP*.1
			var to := (goal-from).normalized()
			var angle := way.angle_to(to)
			if angle>.001 and entry.left<6.1: way = way.slerp(to,minf(1.0,MISSILE_TURN*delta/angle)).normalized()
			close = from.distance_to(goal)<.75
		entry.velocity = way*speed
		var to_at: Vector3 = from+entry.velocity*delta
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to_at,1,[player.get_rid()] if is_instance_valid(player) else []))
		var wet: Dictionary = surfaces.water_entry(from,to_at) if surfaces!=null and to_at.y<1.2 else {}
		if close or not hit.is_empty() or not wet.is_empty() or entry.left<=0.0:
			_stop_missile(entry)
			var at: Vector3 = hit.position if not hit.is_empty() else (wet.position if not wet.is_empty() else from)
			if not wet.is_empty(): surfaces.splash(at,Vector3.DOWN*11.0,.42)
			missile_burst.emit(at)
			continue
		node.global_position = to_at
		_point(node,way,1.0)
		(entry.trail as Node3D).global_position = to_at-way*.35

func _stop_missile(entry: Dictionary) -> void:
	entry.live = false
	(entry.node as Node3D).visible = false
	(entry.trail as CPUParticles3D).emitting = false

func dust(at: Vector3, size: float) -> void:
	var cloud := _dusts[_next_dust]
	_next_dust = (_next_dust+1)%_dusts.size()
	cloud.global_position = at
	cloud.scale_amount_min = .5*size;cloud.scale_amount_max = 1.1*size
	cloud.initial_velocity_min = .4;cloud.initial_velocity_max = 1.6*size
	cloud.gravity = Vector3(0,-.4,0)
	cloud.restart()

func _point(node: Node3D, along: Vector3, scale_by: float) -> void:
	var up := Vector3.UP if absf(along.normalized().y)<.98 else Vector3.RIGHT
	node.global_basis = Basis.looking_at(along,up).scaled(Vector3.ONE*scale_by)

func tracer(from: Vector3, to: Vector3, color: Color, width: float = .035, seconds: float = .06) -> void:
	var pick: Dictionary = _tracers[0]
	for entry in _tracers:
		if float(entry.left)<float(pick.left): pick = entry
	var node := pick.node as MeshInstance3D
	var length := from.distance_to(to)
	if length<.2: return
	node.global_position = (from+to)*.5
	var up := Vector3.UP if absf((to-from).normalized().y)<.98 else Vector3.RIGHT
	node.global_basis = Basis.looking_at(to-from,up)*Basis.from_scale(Vector3(width,width,length))
	(node.material_override as StandardMaterial3D).albedo_color = color
	node.visible = true
	pick.left = seconds;pick.time = seconds;pick.color = color

func muzzle(parent: Node3D, color: Color = Color(1,.86,.62,1), size: float = 1.0) -> void:
	if not is_instance_valid(parent): return
	var basis_now := parent.global_basis.orthonormalized()
	_flash.global_transform = Transform3D(Basis.from_scale(Vector3.ONE*size*randf_range(.8,1.25)),parent.global_position-basis_now.z*.05)
	(_flash.material_override as StandardMaterial3D).albedo_color = color
	_flash.visible = true
	_flash_left = .04
	flare_light(parent.global_position-basis_now.z*.3,color,1.6*size,.07)
	var puff := _puffs[_next_puff]
	_next_puff = (_next_puff+1)%_puffs.size()
	puff.global_position = parent.global_position-basis_now.z*.08
	puff.direction = -basis_now.z
	puff.spread = 16.0
	puff.initial_velocity_min = .7;puff.initial_velocity_max = 1.9
	puff.gravity = Vector3(0,.5,0)
	puff.restart()

func flare_light(at: Vector3, color: Color, energy: float, seconds: float) -> void:
	if _light_left>0.0 and _light_energy>energy: return
	_light.global_position = at
	_light.light_color = color
	_light_energy = energy;_light_left = seconds;_light_time = seconds
	_light.light_energy = energy
	_light.visible = true

## Brass thrown out to the right of the gun.
func eject(from: Transform3D, carried: Vector3) -> void:
	var entry := _cases[_next_case]
	_next_case = (_next_case+1)%_cases.size()
	var side := from.basis.orthonormalized()
	entry.left = 1.3
	entry.velocity = carried+side.x*randf_range(1.6,2.4)+side.y*randf_range(1.2,2.0)+side.z*randf_range(.1,.5)
	entry.spin = Vector3(randf_range(-20,20),randf_range(-20,20),randf_range(-20,20))
	var node := entry.node as Node3D
	node.global_transform = Transform3D(side,from.origin)
	node.visible = true

## Bullet hole on a solid surface; the oldest mark is reused.
func scorch(at: Vector3, normal: Vector3, owner_node: Node, size: float = 1.0) -> void:
	# Marks do not follow moving machines or the floating raft, so skip those.
	if owner_node==null or normal.length_squared()<.5: return
	var node := owner_node
	while node!=null:
		if node.is_in_group("raft") or node.is_in_group("robot") or node.is_in_group("breakable_cover") or node.is_in_group("huntable_animal") or node.is_in_group("shark") or node is RigidBody3D: return
		node = node.get_parent()
	var mark := _marks[_next_mark]
	_next_mark = (_next_mark+1)%_marks.size()
	var up := Vector3.UP if absf(normal.y)<.95 else Vector3.RIGHT
	mark.global_transform = Transform3D(Basis.looking_at(-normal,up)*Basis.from_scale(Vector3.ONE*size*randf_range(.8,1.2)),at+normal*.012)
	mark.visible = true

## Takes the marks off a trunk that has gone down.
func clear_marks(base: Vector3, wide: float, high: float) -> int:
	var gone := 0
	for mark in _marks:
		if not mark.visible: continue
		var off := mark.global_position-base
		if off.y>.15 and off.y<high and Vector2(off.x,off.z).length()<wide: mark.visible = false;gone += 1
	return gone

func _take_burst() -> Dictionary:
	var pick: Dictionary = _bursts[0]
	for entry in _bursts:
		if float(entry.left)<float(pick.left): pick = entry
	return pick

func sparks(at: Vector3, normal: Vector3, count: int = 8, color: Color = Color.WHITE) -> void:
	var entry := _take_burst()
	var node := entry.node as CPUParticles3D
	node.global_position = at
	node.amount = count
	node.lifetime = .35
	node.direction = normal if normal.length_squared()>.1 else Vector3.UP
	node.spread = 50.0
	node.initial_velocity_min = 2.0;node.initial_velocity_max = 6.0
	node.scale_amount_min = .25;node.scale_amount_max = .6
	node.color = color
	node.restart()
	entry.left = .35;entry.time = .35

func explosion(at: Vector3, size: float = 1.0, smoke := true) -> void:
	var entry := _take_burst()
	var node := entry.node as CPUParticles3D
	node.global_position = at
	node.amount = 26
	node.lifetime = .9
	node.direction = Vector3.UP
	node.spread = 180.0
	node.initial_velocity_min = 3.0*size;node.initial_velocity_max = 9.0*sqrt(size)
	node.scale_amount_min = .7;node.scale_amount_max = 1.8
	node.color = Color.WHITE
	node.restart()
	entry.left = .8;entry.time = .8
	var blast := _blasts[_next_blast]
	_next_blast = (_next_blast+1)%_blasts.size()
	for part in ["fire","smoke"] if smoke else ["fire"]:
		var cloud := blast[part] as CPUParticles3D
		cloud.global_position = at
		cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		cloud.emission_sphere_radius = .28*size
		cloud.scale_amount_min = .7*size;cloud.scale_amount_max = 1.3*size
		cloud.initial_velocity_min = .8*size;cloud.initial_velocity_max = (3.4 if part=="fire" else 2.4)*size
		cloud.gravity = Vector3(0,1.6 if part=="fire" else .9,0)
		cloud.restart()
	flare_light(at,Color(1,.62,.28),5.0,.35)
	ring(at,.3,2.6*size,.35,Color(1,.7,.3,.7))

## Plasma against ground, water, stone, wood and flesh (plasma_blast.gd).
var _plasma: Node3D
func plasma() -> Node3D:
	if _plasma==null:
		_plasma = preload("res://scripts/plasma_blast.gd").new()
		_plasma.effects = self
		add_child(_plasma)
	return _plasma

## Furrows and scratches of a blade (blade_marks.gd).
var _cuts: Node3D
func cuts() -> Node3D:
	if _cuts==null:
		_cuts = preload("res://scripts/blade_marks.gd").new()
		add_child(_cuts)
	return _cuts

## Pieces of broken stone (rubble.gd).
var _rubble: Node3D
func rubble() -> Node3D:
	if _rubble==null:
		_rubble = preload("res://scripts/rubble.gd").new()
		_rubble.effects = self
		add_child(_rubble)
	return _rubble

func ring(at: Vector3, from: float, to: float, seconds: float, color: Color) -> void:
	var pick: Dictionary = _rings[0]
	for entry in _rings:
		if float(entry.left)<float(pick.left): pick = entry
	pick.left = seconds;pick.time = seconds;pick.from = from;pick.to = to;pick.color = color
	var node := pick.node as MeshInstance3D
	node.global_position = at
	node.scale = Vector3(from,maxf(.05,from*.12),from)
	node.visible = true

## Suit blast: wipes out energy bolts near a point.
func clear_bolts(at: Vector3, radius: float) -> int:
	var cleared := 0
	for entry in bolts:
		if entry.live and (entry.node as Node3D).global_position.distance_to(at)<radius:
			_stop(entry);cleared += 1
	for entry in missiles:
		if entry.live and (entry.node as Node3D).global_position.distance_to(at)<radius: _stop_missile(entry);cleared += 1
	return cleared

func _stop(entry: Dictionary) -> void:
	entry.live = false
	(entry.node as Node3D).visible = false

# ------------------------------------------------------------------ update
func _physics_process(delta: float) -> void:
	_fly_missiles(delta)
	for entry in bolts:
		if not entry.live: continue
		var node := entry.node as MeshInstance3D
		var from := node.global_position
		var to: Vector3 = from+entry.velocity*delta
		entry.left = float(entry.left)-delta
		if is_instance_valid(player):
			var body := player.global_position+Vector3.UP*.05
			var near := Geometry3D.get_closest_point_to_segment(body,from,to)
			var flat := Vector2(near.x-body.x,near.z-body.z).length()
			if flat<.42 and absf(near.y-body.y)<.95:
				_stop(entry)
				var side := player.global_basis.x.normalized().dot(near-body)
				var zone := zone_at(near.y-body.y,side)
				player_struck.emit(entry.origin,float(entry.damage)*float(ZONES[zone]),zone)
				sparks(near,(from-body).normalized(),5,Color(1,.5,.35))
				continue
			if not entry.passed and near.distance_to(body)<1.7:
				entry.passed = true
				player.call("play_world_sfx",preload("res://scripts/contact_audio.gd").pick("bolt_whiz"),-6.0,near)
		var query := PhysicsRayQueryParameters3D.create(from,to,1,[player.get_rid()] if is_instance_valid(player) else [])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			if (hit.collider as Node).is_in_group("breakable_cover"): (hit.collider as Node).call("shatter",hit.position,float(entry.damage)*1.4,entry.origin)
			_stop(entry);sparks(hit.position,hit.normal,7);scorch(hit.position,hit.normal,hit.collider,1.8);continue
		if surfaces!=null and to.y<1.2:
			var wet: Dictionary = surfaces.water_entry(from,to)
			if not wet.is_empty(): surfaces.splash(wet.position,entry.velocity*.16,.07);_stop(entry);continue
		if float(entry.left)<=0.0 or to.y<-1.5: _stop(entry);continue
		node.global_position = to

func _process(delta: float) -> void:
	if _flash_left>0.0:
		_flash_left -= delta
		if _flash_left<=0.0: _flash.visible = false
	for entry in _tracers:
		if float(entry.left)<=0.0: continue
		entry.left = float(entry.left)-delta
		var node := entry.node as MeshInstance3D
		if float(entry.left)<=0.0: node.visible = false;continue
		var fade: Color = entry.color
		fade.a *= float(entry.left)/float(entry.time)
		(node.material_override as StandardMaterial3D).albedo_color = fade
	for entry in _bursts:
		if float(entry.left)<=0.0: continue
		entry.left = float(entry.left)-delta
	if _light_left>0.0:
		_light_left -= delta
		_light.light_energy = _light_energy*clampf(_light_left/_light_time,0,1)
		if _light_left<=0.0: _light.visible = false
	for entry in _cases:
		if float(entry.left)<=0.0: continue
		entry.left = float(entry.left)-delta
		var shell := entry.node as Node3D
		entry.velocity += Vector3.DOWN*9.8*delta
		shell.global_position += entry.velocity*delta
		if surfaces!=null and shell.global_position.y<surfaces.height(shell.global_position):
			surfaces.ring(shell.global_position,.03,.05);entry.left = 0.0;shell.visible = false;continue
		shell.global_rotation += entry.spin*delta
		if float(entry.left)<=0.0: shell.visible = false
	for entry in _rings:
		if float(entry.left)<=0.0: continue
		entry.left = float(entry.left)-delta
		var node := entry.node as MeshInstance3D
		var t := 1.0-maxf(0.0,float(entry.left))/float(entry.time)
		var radius := lerpf(float(entry.from),float(entry.to),1.0-pow(1.0-t,2.0))
		node.scale = Vector3(radius,maxf(.08,radius*.10),radius)
		var color: Color = entry.color
		color.a *= 1.0-t
		(node.material_override as StandardMaterial3D).albedo_color = color
		if float(entry.left)<=0.0: node.visible = false
