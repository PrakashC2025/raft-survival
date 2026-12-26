extends Node3D
## What a plasma hit does to the thing it lands on (suit powers, missiles and
## the Arc Cannon). Ground: crater, fireball, burning patches, scorched grass.
## Water: a tall column, steam and a flash under the surface. Stone: hot sparks
## and splinters. Wood and living things: flames that go on hurting.
const FIRE := preload("res://textures/fx/fire.png")
const PATCHES := 9
const BURNS := 6.5
const PLACE := preload("res://scripts/fire_place.gd")
const HOT := Color(1.0,.58,.24)
var effects: Node3D
var fires: Array[Dictionary] = []
var _steam: Array[CPUParticles3D] = []
var _next_steam := 0

func _ready() -> void:
	top_level = true
	for index in PATCHES:
		var flame: CPUParticles3D = effects._cloud(FIRE,true,.62,12,.95,[Color(.10,.09,.085,.5),Color(.12,.11,.10,.5),Color(.18,.17,.165,.45),Color(.28,.28,.28,.3)],Vector2(.75,1.55),effects.fire_paint(1.0,.75,.45))
		flame.one_shot = false;flame.explosiveness = 0.0
		flame.direction = Vector3.UP;flame.spread = 14.0
		flame.gravity = Vector3(0,1.6,0)
		flame.initial_velocity_min = .5;flame.initial_velocity_max = 1.5
		flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		var glow: OmniLight3D = null
		var pool := MeshInstance3D.new();var spot := QuadMesh.new();spot.size = Vector2.ONE*2.0;spot.orientation = PlaneMesh.FACE_Y
		pool.mesh = spot;pool.material_override = effects.paint("fx_glow_pool");pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;pool.visible = false;add_child(pool)
		if index%3==0 and index/3<int(effects.budget().lamps):
			glow = OmniLight3D.new();glow.light_color = Color(1,.55,.2);glow.omni_range = 6.0;glow.light_energy = 0.0;glow.shadow_enabled = false
			add_child(glow)
		fires.append({"flame":flame,"light":glow,"pool":pool,"left":0.0,"size":1.0,"tick":0.0,"at":Vector3.ZERO})
	for index in 3:
		var cloud: CPUParticles3D = effects._cloud(effects.SMOKE,false,1.1,16,1.8,[Color(.62,.66,.70,.2),Color(.62,.66,.70,.5),Color(.62,.66,.70,.3),Color(.62,.66,.70,.1)],Vector2(.6,2.2),effects.fire_paint(0.0,1.0,0.0))
		cloud.direction = Vector3.UP;cloud.spread = 40.0;cloud.gravity = Vector3(0,.8,0)
		cloud.initial_velocity_min = 1.5;cloud.initial_velocity_max = 5.0
		cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_steam.append(cloud)
	var ball := SphereMesh.new();ball.radius = 1.0;ball.height = 2.0;ball.radial_segments = 36;ball.rings = 18
	var sheet := QuadMesh.new();sheet.size = Vector2.ONE*2.0;sheet.orientation = PlaneMesh.FACE_Y
	for index in NOVAS:
		_novas.append({"ball":_part(ball,_paint("res://shaders/plasma_burst.gdshader")),"wave":_part(sheet,_paint("res://shaders/plasma_wave.gdshader")),"age":1.0,"time":1.0,"size":1.0})
	set_physics_process(false);set_process(false)

const NOVAS := 4
var _novas: Array[Dictionary] = []
static var _paints := {}
static func _paint(path: String) -> ShaderMaterial:
	if not _paints.has(path):
		var paint := ShaderMaterial.new();paint.shader = load(path);_paints[path] = paint
	return _paints[path]

func _part(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new();node.mesh = mesh;node.material_override = paint;node.visible = false
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node);return node

## The blast itself: a ball of light and a shock wave along the surface.
func nova(at: Vector3, normal: Vector3, size: float) -> void:
	var pick := _novas[0]
	for entry in _novas:
		if entry.age/entry.time>pick.age/pick.time: pick = entry
	pick.age = 0.0;pick.size = size;pick.time = .34+.12*size
	pick.ball.global_position = at+normal*.15*size
	var side := normal.cross(Vector3.FORWARD if absf(normal.z)<.9 else Vector3.RIGHT).normalized()
	pick.turn = Basis(side,normal,side.cross(normal))
	pick.wave.global_position = at+normal*.10
	pick.ball.set_instance_shader_parameter("seed",randf()*50.0)
	_grow(pick)
	pick.ball.visible = true;pick.wave.visible = normal.y>.86      # on a wall or a boulder it would hang in the air
	set_process(true)

func _grow(entry: Dictionary) -> void:
	var life: float = clampf(entry.age/entry.time,0,1)
	var wide: float = entry.size*(.35+1.35*(1.0-pow(1.0-life,3.0)))
	entry.ball.scale = Vector3.ONE*wide
	entry.wave.global_basis = (entry.turn as Basis).scaled(Vector3.ONE*4.2*entry.size)
	entry.ball.set_instance_shader_parameter("life",life);entry.wave.set_instance_shader_parameter("life",life)

func _process(delta: float) -> void:
	var any := false
	for entry in _novas:
		if not entry.ball.visible: continue
		entry.age += delta
		if entry.age>=entry.time: entry.ball.visible = false;entry.wave.visible = false;continue
		any = true;_grow(entry)
	if not any: set_process(false)

static func surface(hit: Dictionary, guns: Node) -> String:
	if hit.is_empty(): return "air"
	if guns._is_sand(hit): return "ground"
	if guns.breakable(hit.collider)!=null and str(hit.collider.get("required_tool"))!="Axe": return "stone"
	var node := hit.collider as Node
	while node!=null:
		if node.has_method("take_hit"): return "metal"
		if node.has_method("take_power") or node.is_in_group("huntable_bird"): return "flesh"
		if node.get("required_tool")=="Pickaxe": return "stone"
		if node.has_method("shake_tree"): return "wood"
		if "rock" in str(node.name).to_lower() or "stone" in str(node.name).to_lower(): return "stone"
		if node.is_in_group("island"): return "stone"      # steep or bare ground
		if node.is_in_group("raft") or node.is_in_group("build_surface") or node.is_in_group("homestead"): return "built"
		node = node.get_parent()
	return "built"

## `size` 1 is a palm blast; the Arc Cannon and the shockwave are about 2.
const LOAD := preload("res://scripts/fight_load.gd")
func burst(kind: String, hit: Dictionary, at: Vector3, size: float) -> void:
	var full := not LOAD.lean()
	var normal: Vector3 = hit.get("normal",Vector3.UP)
	effects.flare_light(at+normal*.5,HOT,11.0*size,.45)
	nova(at,normal,size*(1.25 if kind!="flesh" else .8))
	match kind:
		"water":
			effects.surfaces.splash(at,Vector3.DOWN*(12.0+5.0*size),.42*size,true,5.0*size)
			for step in 4 if full else 0: effects.surfaces.splash(at+Vector3(cos(step*1.6),0,sin(step*1.6))*.9*size,Vector3.DOWN*8.0,.22*size,false)
			var cloud := _steam[_next_steam];_next_steam = (_next_steam+1)%_steam.size()
			cloud.global_position = at+Vector3.UP*.4;cloud.emission_sphere_radius = .7*size;cloud.restart()
			effects.flare_light(at+Vector3.DOWN*.8,Color(.3,.85,1),9.0*size,.6)
			var by := get_tree().get_first_node_in_group("player") as Node3D
			if by!=null: preload("res://scripts/blast_harm.gd").apply(by,at+Vector3.DOWN*1.2,4.2*size,70.0*size)
			_stun_fish(at,2.6+1.6*size)
		"ground":
			effects.surfaces.pit(at,normal,2.3*size)
			effects.rubble().clods(at,normal,7+int(4.0*size) if full else 4,5.2*sqrt(size),at.y<1.7)
			effects.ring(at+normal*.12,.5,5.5*size,.42,Color(1,.72,.42,.55))
			effects.explosion(at+normal*.5,1.9*size)
			if full: effects.dust(at,2.0*size)
			var turn := randf()*TAU
			for step in 3+2*int(size>1.4) if full else 1:
				var side := Vector3(cos(turn+step*2.1),0,sin(turn+step*2.1))*size*1.7
				ignite(_ground(at+side),.9+.5*size)
			burn_grass(at,2.8*size)
		"wood":
			effects.explosion(at,.95*size)
			ignite(at+normal*.05,.6)
			_pit_below(hit,at,size)
			effects.scorch(at,normal,hit.collider,2.2*size)
		"stone":
			effects.sparks(at,normal,24,Color(1,.72,.35))
			effects.dust(at,1.3*size)
			effects.explosion(at+normal*.15,.95*size,false)
			if hit.has("collider") and not hit.collider.has_method("take_blast"): effects.scorch(at,normal,hit.collider,2.4*size)
			effects.surfaces.sand(at,normal,1300.0*size,Color(.42,.42,.44),false)
			effects.rubble().chip(at,normal,5+int(4.0*size),3.6*size)
		"flesh": effects.explosion(at,.4*size)
		"metal":
			effects.sparks(at,normal,26,Color(1,.84,.6))
			effects.explosion(at+normal*.2,.55*size)
		"built":
			effects.explosion(at+normal*.1,.6*size)
			effects.scorch(at,normal,hit.collider,1.8*size)
			_pit_below(hit,at,size)

	_set_alight(at,1.3+1.0*size)
	_singe_player(at,size)

## A hit on a thing that stands on open ground breaks the ground beside it too.
func _pit_below(hit: Dictionary, at: Vector3, size: float) -> void:
	var guns := get_tree().get_first_node_in_group("player").get_node("Firearms")
	var from := at+Vector3(hit.normal.x,0,hit.normal.z)*.25+Vector3.UP*.4
	var skip: Array[RID] = []
	var node := hit.get("collider") as Node
	if node is CollisionObject3D and not node.is_in_group("island"): skip.append(node.get_rid())
	var ground := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*1.9,1,skip))
	if ground.is_empty() or not guns._is_sand(ground): return
	if node!=null and node.is_in_group("campfire"):
		burn_grass(ground.position,2.0*size);effects.scorch(ground.position,ground.normal,ground.collider,3.0*size);return
	effects.surfaces.pit(ground.position,ground.normal,1.6*size)
	burn_grass(ground.position,2.2*size)

## Plasma is fire: bonfires and wall torches near the hit start to burn.
func _set_alight(at: Vector3, radius: float) -> void:
	for fire in get_tree().get_nodes_in_group("campfire"):
		if fire is Node3D and fire.has_method("light_up") and not fire.in_water() and fire.global_position.distance_to(at)<radius:
			if not fire.burning: _tell("FIRE LIT BY PLASMA")
			fire.light_up()
	var cycle := preload("res://scripts/torch_cycle.gd")
	for torch in get_tree().get_nodes_in_group("wall_torch"):
		if not torch is Node3D or torch.get("burning")==true or torch.in_water() or torch.global_position.distance_to(at)>radius: continue
		var player := get_tree().get_first_node_in_group("player")
		torch.set("end_time",cycle.next_dawn(player));torch.set("fuel",cycle.seconds_left(player,torch.end_time));torch.set("burning",true)
		if torch.has_method("_update_flame"): torch.call("_update_flame")

func _tell(text: String) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player!=null: player.call("_hud_toast",text,1.8)

## The blast reaches the survivor as well, a little, and never kills.
func _singe_player(at: Vector3, size: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player==null or not Stats.enabled: return
	var near := 1.0-player.global_position.distance_to(at)/(2.4+1.5*size)
	if near<=0.0: return
	var pain := minf((2.0+7.0*near)*size*(.55 if player.get_node("ExoSuit").active() else 1.0),Stats.health-3.0)
	if pain<.5: return
	Stats.change_health(-pain)
	_tell("TOO CLOSE TO THE BLAST")

## A shot into the sea kills the fish around it; they come up and float.
var _fish_wait := 0.0
func _stun_fish(at: Vector3, radius: float) -> void:
	var sea := get_tree().get_first_node_in_group("ocean")
	var player := get_tree().get_first_node_in_group("player")
	if sea==null or player==null or not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.3,at+Vector3.DOWN*1.0,1)).is_empty(): return
	var caught := 0
	for group in ["surface_fish_school","underwater_shoal"]:
		for school in get_tree().get_nodes_in_group(group):
			while caught<3 and school.take_nearby(at+Vector3.DOWN*(0.0 if group=="surface_fish_school" else 1.5),radius): caught += 1
	# Open water always has a fish somewhere under the hit, only not every second.
	var now := Time.get_ticks_msec()/1000.0
	if caught==0 and now>=_fish_wait: caught = 1
	if caught==0: return
	_fish_wait = now+3.0
	for index in caught:
		var way := Vector2.from_angle(randf()*TAU)*randf_range(.4,1.6)
		var spot := at+Vector3(way.x,0,way.y)
		get_tree().create_timer(.7+.35*index,false).timeout.connect(func() -> void:
			if is_instance_valid(player): player.get_node("SurvivalServices").drop_items([{"item":"Fish","count":1}],spot,"Fish"))

func _ground(at: Vector3) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.5,at+Vector3.DOWN*2.5,1))
	return hit.position if not hit.is_empty() else Vector3.INF      # nothing there to burn on

func ignite(at: Vector3, size: float) -> void:
	if not at.is_finite() or PLACE.under_water(get_tree(),at): return
	var pick: Dictionary = fires[0]
	for fire in fires:
		if fire.left<pick.left: pick = fire
	pick.left = BURNS*randf_range(.8,1.15);pick.size = size;pick.tick = 0.0;pick.at = at
	var flame := pick.flame as CPUParticles3D
	flame.global_position = at+Vector3.UP*.1
	flame.emission_sphere_radius = .35*size
	flame.scale_amount_min = .8*size;flame.scale_amount_max = 1.5*size
	flame.emitting = true
	pick.pool.global_transform = Transform3D(Basis.from_scale(Vector3(2.2,1,2.2)*size),at+Vector3.UP*.06);pick.pool.visible = true
	if pick.light!=null: (pick.light as OmniLight3D).global_position = at+Vector3.UP*.7
	set_physics_process(true)

func burning() -> int: return fires.filter(func(fire: Dictionary) -> bool: return fire.left>0.0).size()

func _physics_process(delta: float) -> void:
	var any := false
	for fire in fires:
		if fire.left<=0.0: continue
		fire.left -= delta;fire.tick -= delta
		if fire.light!=null: fire.light.light_energy = maxf(0.0,minf(1.0,fire.left))*(1.5+.4*sin(fire.left*23.0))
		fire.pool.set_instance_shader_parameter("power",clampf(fire.left,0.0,1.0)*(.62+.08*sin(fire.left*19.0)))
		if fire.left<=0.0: fire.flame.emitting = false;fire.pool.visible = false;continue
		any = true
		if fire.tick<=0.0:
			fire.tick = .5
			if PLACE.under_water(get_tree(),fire.at): fire.left = .01;continue      # a wave put it out
			_hurt(fire.at,.8+.6*fire.size,5.0)
	if not any: set_physics_process(false)

func _hurt(at: Vector3, radius: float, damage: float) -> void:
	for group in ["huntable_animal","shark"]:
		for beast in get_tree().get_nodes_in_group(group):
			if beast is Node3D and beast.has_method("take_power") and beast.global_position.distance_to(at)<radius: beast.take_power(damage,at)

func burn_grass(at: Vector3, radius: float) -> void:
	for garden in get_tree().get_nodes_in_group("island_wild_plants"): garden.mow(at,radius)
