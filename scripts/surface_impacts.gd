extends Node3D
## What happens when something meets water or sand. Everything is worked out
## from the object's own speed, size and weight; nodes are pooled and reused.
##
## Water: crown height comes from the Froude number, drops leave at the speed
## that reaches exactly that height under gravity, and the ring on the surface
## travels at the deep-water group speed for its wavelength. The rings are drawn
## by the ocean shader itself, so they bend the real sun and sky reflections.
## Bullets: quadratic drag stops them within a couple of metres of water.
const CONTACT := preload("res://scripts/contact_audio.gd")
const SMOKE := preload("res://textures/fx/smoke.png")
const LEAF := preload("res://textures/fx/leaf.png")
const DROP := preload("res://textures/underwater/swim_droplet.svg")
const CRATER := preload("res://textures/fx/sand_crater.png")
const G := 9.81
const SPRAY := Color(.90,.95,.98,.60)
const WATER := 1000.0
const RINGS := 8
const POOL := 5
var player: CharacterBody3D
var _rings: Array[Dictionary] = []
var _crowns: Array[CPUParticles3D] = []
var _mists: Array[CPUParticles3D] = []
var _trails: Array[CPUParticles3D] = []
var _grains: Array[CPUParticles3D] = []
var _craters: Array[MeshInstance3D] = []
var _leaves: Array[CPUParticles3D] = []
var _next := {"leaf":0,"crown":0,"trail":0,"grain":0,"crater":0}
var _was_swimming := false
var _fall_speed := 0.0
var _stroke := 0.0
var _sounds: Array[AudioStreamPlayer3D] = []
var _next_sound := 0

# ----------------------------------------------------------------- formulas
## Height of the thrown-up crown for a body of this radius hitting at `speed`.
static func crown_height(speed: float, radius: float) -> float:
	var froude := speed*speed/(G*maxf(radius,.001))
	return clampf(.85*radius*sqrt(froude),.02,3.2)

## Speed a drop needs to rise exactly that high, and how long it stays up.
static func launch_speed(height: float) -> float: return sqrt(2.0*G*height)
static func air_time(height: float) -> float: return 2.0*launch_speed(height)/G

static func wavelength(radius: float) -> float: return clampf(4.2*radius,.16,3.2)
## Deep water: crests move at sqrt(g L / 2 pi); the ring as a whole at half that.
static func crest_speed(length: float) -> float: return sqrt(G*length/TAU)
static func ring_speed(length: float) -> float: return crest_speed(length)*.5

## Drag length of a bullet in water: it keeps exp(-distance/length) of its speed.
static func drag_length(mass: float, radius: float, drag: float = .30) -> float:
	return 2.0*mass/(WATER*drag*PI*radius*radius)
static func speed_left(distance: float, length: float) -> float: return exp(-distance/maxf(length,.001))

# -------------------------------------------------------------------- setup
func _ready() -> void:
	name = "SurfaceImpacts"
	top_level = true
	for index in POOL:
		_crowns.append(_emitter(DROP,.045,46,Color(.86,.94,.98,.9)))
		_mists.append(_emitter(SMOKE,.42,10,SPRAY,2))
		var trail := _emitter(DROP,.024,26,Color(.80,.95,1.0,.65))
		trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		trail.gravity = Vector3(0,.35,0)
		trail.direction = Vector3.UP;trail.spread = 40.0
		trail.initial_velocity_min = .05;trail.initial_velocity_max = .30
		trail.lifetime = 1.5
		_trails.append(trail)
		_grains.append(_emitter(null,.020,34,Color(.78,.66,.46,1)))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*.34
	for index in 16:
		var material := StandardMaterial3D.new()
		material.albedo_texture = CRATER
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.roughness = 1.0
		material.render_priority = 1
		var mark := MeshInstance3D.new()
		mark.mesh = quad;mark.material_override = material;mark.visible = false
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mark);_craters.append(mark)
	for index in 3:
		var fall := _emitter(LEAF,.13,20,Color.WHITE)
		fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		fall.explosiveness = .55
		fall.gravity = Vector3(.35,-1.6,.15)
		fall.damping_min = .9;fall.damping_max = 1.6
		fall.direction = Vector3.DOWN;fall.spread = 70.0
		fall.initial_velocity_min = .2;fall.initial_velocity_max = 1.0
		fall.angle_min = -180.0;fall.angle_max = 180.0
		fall.angular_velocity_min = -160.0;fall.angular_velocity_max = 160.0
		fall.tangential_accel_min = -.9;fall.tangential_accel_max = .9
		_leaves.append(fall)
	for index in 3:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = 7.0;voice.max_distance = 90.0
		voice.attenuation_filter_cutoff_hz = 4200.0
		add_child(voice);_sounds.append(voice)

func _emitter(texture: Texture2D, size: float, amount: int, color: Color, sheet: int = 1) -> CPUParticles3D:
	var node := CPUParticles3D.new()
	node.emitting = false;node.one_shot = true;node.amount = amount;node.explosiveness = 1.0
	node.local_coords = false
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if texture==null else BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = texture
	if sheet>1: material.particles_anim_h_frames = sheet;material.particles_anim_v_frames = sheet
	var quad := QuadMesh.new();quad.size = Vector2.ONE*size;quad.material = mist_material(color.r-color.b>.12) if sheet>1 else (streak_material() if texture==DROP else material)
	if texture==DROP: node.particle_flag_align_y = true
	node.mesh = quad
	node.color = color
	var fade := Gradient.new()
	fade.set_color(0,Color.WHITE);fade.set_color(1,Color(1,1,1,0));fade.add_point(.65,Color(1,1,1,.85))
	node.color_ramp = fade
	node.gravity = Vector3(0,-G,0)
	if sheet>1: node.anim_offset_max = 1.0
	add_child(node)
	return node

## Lit droplets and dust (spray_mist.gdshader) instead of flat white pictures.
static var _mist_paint := {}
static func mist_material(dusty: bool = false) -> ShaderMaterial:
	if not _mist_paint.has(dusty):
		var paint := ShaderMaterial.new();paint.shader = preload("res://shaders/spray_mist.gdshader")
		paint.set_shader_parameter("puff",SMOKE);paint.set_shader_parameter("dusty",dusty);_mist_paint[dusty] = paint
	return _mist_paint[dusty]

static var _streak: ShaderMaterial
static func streak_material() -> ShaderMaterial:
	if _streak==null: _streak = ShaderMaterial.new();_streak.shader = preload("res://shaders/spray_streak.gdshader");_streak.set_shader_parameter("drop",DROP)
	return _streak

func _ocean() -> Node: return get_tree().get_first_node_in_group("ocean")
func height(at: Vector3) -> float:
	var sea := _ocean()
	return float(sea.call("get_height",at)) if sea!=null else -INF

func _take(pool: String, size: int) -> int:
	var index: int = _next[pool]
	_next[pool] = (index+1)%size
	return index

func _sound(bank: String, at: Vector3, level: float, pitch: float) -> void:
	var voice := _sounds[_next_sound]
	_next_sound = (_next_sound+1)%_sounds.size()
	voice.stream = CONTACT.pick_action(bank) if CONTACT.ACTION.has(bank) else CONTACT.pick(bank)
	voice.global_position = at;voice.volume_db = level;voice.pitch_scale = pitch
	voice.play()

# -------------------------------------------------------------------- water
## A body of `radius` metres enters the sea at `at` with this velocity.
func splash(at: Vector3, velocity: Vector3, radius: float, sound: bool = true, crown_limit: float = 3.2) -> float:
	var speed := maxf(absf(velocity.y),velocity.length()*.45)
	at.y = height(at)
	if not is_finite(at.y): return 0.0
	var high := minf(crown_height(speed,radius),crown_limit)
	var up := launch_speed(high)
	var index := _take("crown",POOL)
	var crown := _crowns[index]
	# The crown leans the way the body was travelling.
	var lean := Vector3(velocity.x,0,velocity.z)*.10/maxf(speed,.1)
	crown.global_position = at+Vector3.UP*.03
	crown.direction = (Vector3.UP+lean).normalized()
	crown.spread = clampf(16.0+34.0*radius/maxf(high,.05),14.0,46.0)
	crown.initial_velocity_min = up*.35;crown.initial_velocity_max = up
	crown.lifetime = maxf(.25,air_time(high))
	crown.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	crown.emission_sphere_radius = radius*.8
	crown.scale_amount_min = clampf(radius*2.0,.35,1.0);crown.scale_amount_max = clampf(radius*7.0,.9,2.8)
	crown.restart()
	var mist := _mists[index]
	mist.global_position = at+Vector3.UP*high*.10
	mist.direction = crown.direction
	mist.spread = 24.0
	mist.color = SPRAY
	mist.initial_velocity_min = up*.15;mist.initial_velocity_max = up*.62
	mist.lifetime = maxf(.3,air_time(high)*.8)
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = radius*.5
	mist.scale_amount_min = clampf(high*.35,.12,1.1);mist.scale_amount_max = clampf(high*.85,.25,2.2)
	mist.restart()
	ring(at,radius,high)
	if sound: _sound("fish_splash" if radius<.12 else "dive",at,clampf(-16.0+high*13.0,-16.0,2.0),clampf(1.2-radius*.6,.78,1.2)*randf_range(.96,1.04))
	return high

## Adds a travelling ring to the real water surface.
func ring(at: Vector3, radius: float, strength: float) -> void:
	var length := wavelength(radius)
	var entry := {"x":at.x,"z":at.z,"age":0.0,"length":length,"height":clampf(strength*.11,.004,.13),"life":clampf(1.6+length*2.2,1.6,6.5),"radius":radius}
	if _rings.size()>=RINGS: _rings.pop_front()
	_rings.append(entry)

## A shot from `from` toward `to`. Returns where it meets the sea (or nothing).
func water_entry(from: Vector3, to: Vector3) -> Dictionary:
	var sea := _ocean()
	if sea==null or from.y<height(from): return {}
	var length := from.distance_to(to)
	var steps := clampi(int(length/2.0),6,40)
	var last := from
	for index in range(1,steps+1):
		var at := from.lerp(to,float(index)/steps)
		if at.y<=float(sea.call("get_height",at)):
			for unused in 7:
				var middle := last.lerp(at,.5)
				if middle.y<=float(sea.call("get_height",middle)): at = middle
				else: last = middle
			return {"position":at,"angle":asin(clampf(-(to-from).normalized().y,0,1))}
		last = at
	return {}

## Bullet meeting water: a tall thin plume, and a bubble track as long as the
## bullet really travels before the water stops it. Returns that distance.
func bullet(at: Vector3, direction: Vector3, mass: float, radius: float, speed: float) -> float:
	var length := drag_length(mass,radius)
	var reach := length*log(1.0/.18)
	# Momentum decides how much water is lifted: kg m/s over the plume's column.
	splash(at,Vector3.DOWN*speed,radius*2.2,false,clampf(mass*speed*.30,.35,1.7))
	_sound("bullet_water",at,-3.0,randf_range(.94,1.06))
	var trail := _trails[_take("trail",POOL)]
	trail.global_transform = Transform3D(Basis.looking_at(direction,Vector3.UP if absf(direction.y)<.95 else Vector3.RIGHT),at+direction*reach*.5)
	trail.emission_box_extents = Vector3(.018,.018,reach*.5)
	trail.restart()
	return reach

# --------------------------------------------------------------------- sand
## Sand thrown out of a crater: grains leave as a cone around the surface normal
## and fall back under gravity. `energy` is in joules.
func sand(at: Vector3, normal: Vector3, energy: float, tint: Color = Color(.78,.66,.46), marked := true) -> void:
	var size := clampf(pow(energy/500.0,1.0/3.0),.35,2.6)       # crater size grows with the cube root of energy
	var high := .55*size
	var up := launch_speed(high)
	var index := _take("grain",POOL)
	var grains := _grains[index]
	grains.global_position = at+normal*.02
	grains.direction = normal;grains.spread = 32.0
	grains.initial_velocity_min = up*.25;grains.initial_velocity_max = up
	grains.lifetime = air_time(high)
	grains.scale_amount_min = .5;grains.scale_amount_max = 1.7*sqrt(size)
	grains.color = tint
	grains.restart()
	var dust := _mists[index]
	dust.global_position = at+normal*.05
	dust.direction = normal;dust.spread = 30.0
	dust.initial_velocity_min = .3;dust.initial_velocity_max = up*.45
	dust.lifetime = .9
	dust.scale_amount_min = .30*size;dust.scale_amount_max = .8*size
	dust.color = Color(tint.r,tint.g,tint.b,.42)
	dust.restart()
	_sound("sand",at,-4.0,randf_range(.72,.85))
	if not marked: return
	var mark := _craters[_take("crater",_craters.size())]
	var side := Vector3.RIGHT if absf(normal.y)>.9 else Vector3.UP
	mark.global_transform = Transform3D((Basis.looking_at(-normal,side)*Basis(Vector3.BACK,randf()*TAU)).scaled_local(Vector3.ONE*size*randf_range(.85,1.15)),at+normal*.008)
	mark.visible = true

## A real pit with a rim that stays a while and then closes by itself.
var pits: Node3D
## Digging by hand or shovel: a small hole that grows and stays.
func scoop(at: Vector3, normal: Vector3, step: float) -> Dictionary:
	if pits==null:
		pits = preload("res://scripts/blast_craters.gd").new()
		add_child(pits)
	var hole: Dictionary = pits.dig_on(at,normal,step)
	for garden in get_tree().get_nodes_in_group("island_wild_plants"): garden.mow(at,.7+float(hole.get("size",.3)))
	sand(at,normal,500.0,pits.SAND if at.y<1.7 else pits.EARTH,false)
	return hole

## All pits are made while the game loads, not at the first blast.
func prepare_pits() -> void:
	if pits!=null: return
	pits = preload("res://scripts/blast_craters.gd").new()
	add_child(pits)

## A bush or tree that still stands holds its ground: no pit opens under it.
func rooted(at: Vector3, size: float) -> bool:
	for group in ["wild_plant","biome_resource","plant","wild_fruit"]:
		for plant in get_tree().get_nodes_in_group(group):
			if not plant is Node3D or not (plant as Node3D).is_visible_in_tree() or plant is CollisionObject3D and plant.collision_layer==0: continue
			var off: Vector3 = plant.global_position-at
			if absf(off.y)<2.5 and Vector2(off.x,off.z).length()<size*.8+.25: return true
	return false

func plop(at: Vector3, size: float) -> void:
	for step in 3: ring(at+Vector3(cos(step*2.1),0,sin(step*2.1))*.25*size,.2,.7*size)
	sand(at+Vector3.UP*.05,Vector3.UP,900.0*size*size,Color(.72,.84,.86),false)

func pit(at: Vector3, normal: Vector3, size: float) -> void:
	prepare_pits()
	for pool in get_tree().get_nodes_in_group("still_water"):
		if pool.wet(at):                             # water closes again
			plop(at,size);return
	if rooted(at,size): sand(at,normal,1500.0*size*size,pits.SAND if at.y<1.7 else pits.EARTH,false);return
	pits.dig(at,normal,size)
	for garden in get_tree().get_nodes_in_group("low_plants"): garden.clear_plants(at,size*1.05+.15)
	sand(at,normal,4200.0*size*size,pits.SAND if at.y<1.7 else pits.EARTH,false)

# --------------------------------------------------------------------- wood
## A bullet in a trunk: pale splinters fly back out of the hole, bark dust
## hangs for a moment. `energy` is in joules.
func wood(at: Vector3, normal: Vector3, energy: float) -> void:
	var size := clampf(pow(energy/500.0,1.0/3.0),.4,2.0)
	var up := launch_speed(.7*size)
	var index := _take("grain",POOL)
	var chips := _grains[index]
	chips.global_position = at+normal*.02
	chips.direction = (normal+Vector3.UP*.35).normalized();chips.spread = 38.0
	chips.initial_velocity_min = up*.4;chips.initial_velocity_max = up*1.3
	chips.lifetime = air_time(.7*size)*1.4
	chips.scale_amount_min = .7;chips.scale_amount_max = 2.6*sqrt(size)
	chips.color = Color(.80,.64,.42)
	chips.restart()
	var dust := _mists[index]
	dust.global_position = at+normal*.05
	dust.direction = normal;dust.spread = 25.0
	dust.initial_velocity_min = .2;dust.initial_velocity_max = 1.1
	dust.lifetime = .8
	dust.scale_amount_min = .20*size;dust.scale_amount_max = .5*size
	dust.color = Color(.46,.36,.26,.32)
	dust.restart()
	_sound("wood",at,-3.0,randf_range(1.05,1.25))

## Leaves shaken loose: they reach falling speed at once (about 1 m/s) and rock
## from side to side on the way down.
func leaves(at: Vector3, amount: int, tint: Color, spread: float = 1.0) -> void:
	var index := _take("leaf",_leaves.size())
	var fall := _leaves[index]
	fall.global_position = at
	fall.amount = clampi(amount,4,40)
	fall.emission_sphere_radius = spread
	fall.color = tint.lightened(.12)
	fall.lifetime = clampf(at.y/1.1,1.6,6.0)
	fall.restart()

# ------------------------------------------------------------------- update
func _physics_process(delta: float) -> void:
	if not is_instance_valid(player): return
	var swimming: bool = player.is_swimming
	if swimming and not _was_swimming and bool(player.restoration_complete):
		# 75 kg survivor, about 0.24 m across the body.
		if _fall_speed>1.2: splash(player.global_position,Vector3(player.velocity.x,-_fall_speed,player.velocity.z),.24)
	_was_swimming = swimming
	_fall_speed = maxf(0.0,-player.velocity.y) if not swimming else 0.0
	# Swimming at the surface pushes a small ring out with every stroke.
	var flat := Vector2(player.velocity.x,player.velocity.z).length()
	if swimming and flat>.6 and absf(player.global_position.y-height(player.global_position))<.6:
		_stroke += delta*clampf(flat/1.8,.6,2.0)
		if _stroke>.8:
			_stroke = 0.0
			ring(player.global_position-player.global_basis.z*.35,.16,.10+flat*.05)

func _process(delta: float) -> void:
	if _rings.is_empty(): return
	var a := PackedVector4Array();var b := PackedVector4Array()
	for index in range(_rings.size()-1,-1,-1):
		var entry := _rings[index]
		entry.age += delta
		if entry.age>=entry.life: _rings.remove_at(index);continue
		a.append(Vector4(entry.x,entry.z,entry.age,entry.height*pow(1.0-entry.age/entry.life,1.5)))
		b.append(Vector4(entry.length,crest_speed(entry.length),entry.radius,entry.life))
	var count := a.size()
	a.resize(RINGS);b.resize(RINGS)
	var sea := _ocean()
	var material := sea.get("_mat") as ShaderMaterial if sea!=null else null
	if material==null: return
	material.set_shader_parameter("impact_count",count)
	material.set_shader_parameter("impact_a",a)
	material.set_shader_parameter("impact_b",b)
