extends CharacterBody3D
## One machine of AEON's war fleet, reused after it falls. Shrikes dive in
## strafing runs, Bastions carry a shield wall, Lancers draw a red line and
## shoot along it, the Hive repairs and launches others. Everything they do is
## seen before it hurts. Numbers live in army_kinds.gd.
const KINDS := preload("res://scripts/army_kinds.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
var species := "Shrike"          # director and HUD ask for this name
var army: Node
var war: Node
var player: CharacterBody3D
var health := 46.0
var max_health := 46.0
var dying := false
var stunned := 0.0
var watching := false
var cage := AABB(Vector3.ONE*-9000,Vector3.ONE*18000)   # the director leaves it alone
var state := "come"
var open := 0.0                  # seconds the weak side stays open
var target: Node3D               # an ally, or null for the survivor
var at_body := false             # shoots at the body he left behind
var _model: Node3D
var _hull: MeshInstance3D
var _age := 0.0
var _clock := 0.0
var _rest := 2.0
var _shots := 0
var _flash := 0.0
var _orbit := 0.0
var _way := 1.0
var _step := 0.0
var _broke := 0
var _smoke := 0.0
var _goal := Vector3.ZERO
var _lock := Vector3.ZERO
var _feel := 0
var _low := -1000.0
var _line: MeshInstance3D
var _shape: CollisionShape3D
var _call := 6.0
var _spin := Vector3.ZERO

func spec() -> Dictionary: return KINDS.ENEMIES[species]
func chest() -> Vector3: return global_position
func core_point() -> Vector3: return to_global(Vector3(spec().core)*float(spec().scale))
func charging() -> bool: return state=="charge"
func bar_at() -> Vector3: return global_position+Vector3.UP*float(spec().top)*float(spec().scale)
func reach() -> float: return maxf(spec().size.x,spec().size.y)*.42*float(spec().scale)
func leave() -> void: _retire()

func _ready() -> void:
	name = species;collision_layer = 0;collision_mask = 0;top_level = true;visible = false
	_shape = CollisionShape3D.new();var box := BoxShape3D.new();box.size = Vector3(spec().size)*float(spec().scale);_shape.shape = box;_shape.disabled = true;add_child(_shape)
	_model = KINDS.create(species);_model.scale = Vector3.ONE*float(spec().scale);add_child(_model)
	_hull = _model.get_node("Hull")
	if species=="Lancer":
		_line = MeshInstance3D.new();_line.mesh = army.line_mesh();_line.top_level = true;_line.visible = false;_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(_line)
	set_physics_process(false)

func rise(at: Vector3, tougher: float) -> void:
	max_health = float(spec().health)*tougher;health = max_health
	global_position = at;velocity = Vector3.ZERO;dying = false;state = "come";open = 0.0;_clock = 0.0;_age = randf()*5.0;_broke = 0;_flash = 0.0
	_rest = randf_range(1.0,3.0);_orbit = randf()*TAU;_way = 1.0 if randf()<.5 else -1.0;_call = 5.0;_model.rotation = Vector3.ZERO;_low = -1000.0
	collision_layer = 2;_shape.disabled = false;visible = true
	add_to_group("robot");add_to_group("huntable_animal");set_physics_process(true)

func _retire() -> void:
	remove_from_group("robot");remove_from_group("huntable_animal")
	collision_layer = 0;_shape.disabled = true;visible = false;set_physics_process(false);dying = false;state = "gone"
	if _line!=null: _line.visible = false
	war.free_seat(self)

# ----------------------------------------------------------------- damage
func take_projectile_damage(amount: float, source: Node = null) -> void: take_hit(amount,chest(),source)
func take_damage(amount: float, source: Node = null) -> void: take_hit(amount,chest(),source)
func take_hit(amount: float, at: Vector3, source: Node = null) -> bool:
	if dying or state=="gone" or amount<=0.0 or not is_finite(amount): return false
	var critical := at!=chest() and at.distance_to(core_point())<=float(spec().core_reach)*float(spec().scale)
	if species=="Hive" and open>0.0: amount *= 1.6
	if critical: amount *= 2.0
	if species=="Bastion" and open<=0.0:
		var from: Vector3 = source.global_position if source is Node3D else at
		if (-global_basis.z).angle_to(from-global_position)<1.15:         # the wall takes it
			amount *= .14;critical = false
			army.effects().sparks(at if at!=chest() else global_position-global_basis.z*.5,-global_basis.z,8,Color(1,.6,.35))
	health = maxf(0.0,health-amount);_flash = 1.0
	if source is Node3D: velocity += (global_position-source.global_position).normalized()*minf(amount*.09,4.0)/(4.0 if species=="Hive" else 1.0)
	# A hard hit breaks a Shrike's dive and shakes a Lancer off its aim.
	if state=="charge" and species in ["Shrike","Lancer"] and amount>=max_health*.30: state = "come";_clock = 0.0;_drop_line()
	if source==player:
		army.director().robot_hit(self,amount,critical,at);war.focus = self
	else: army.number(chest(),amount)
	var share := health/max_health
	if _broke==0 and share<.62 or _broke==1 and share<.30:
		_broke += 1;army.chunks(at,velocity,3 if species!="Shrike" else 2,true);army.effects().explosion(at,.45,false)
		army.player.call("play_world_sfx",CONTACT.pick("armor_hit"),-6.0,at)
	if health<=0.0: _fall()
	return critical
func mend(amount: float) -> void: health = minf(max_health,health+amount)

func _fall() -> void:
	dying = true;_clock = 0.0;collision_layer = 0;_drop_line()
	remove_from_group("huntable_animal");remove_from_group("robot")
	_spin = Vector3(randf_range(-3,3),randf_range(-6,6),randf_range(-5,5))/(3.0 if species=="Hive" else 1.0)
	army.effects().explosion(global_position,.8 if species!="Hive" else 1.6);army.chunks(global_position,velocity,4,true)
	army.player.call("play_world_sfx",CONTACT.pick("explosion"),-5.0,global_position)
	war.fallen(self)

func _drop_line() -> void:
	if _line!=null: _line.visible = false

# ----------------------------------------------------------------- update
func aim_point() -> Vector3:
	if is_instance_valid(target) and target.alive(): return target.chest()
	target = null
	return army.remote.home_point()+Vector3.UP*.1 if at_body and army.remote.on else player.global_position+Vector3.UP*.15

func _physics_process(delta: float) -> void:
	delta = minf(delta,.1);_age += delta;_clock += delta;_flash = maxf(0.0,_flash-delta*7.0);open = maxf(0.0,open-delta)
	if dying: _tumble(delta);return
	var foe := aim_point()
	_step -= delta
	if _step<=0.0: _step = .22+randf()*.06;_think(foe)
	var fast := float(spec().speed)
	if state=="dive": fast *= 1.75
	var to := _goal-global_position
	var wish := to.limit_length(1.0)*minf(fast*(2.0 if to.length()>45.0 else 1.0),to.length()*2.0)
	velocity = velocity.lerp(wish,1.0-exp(-(3.6 if species=="Shrike" else 2.0)*delta))
	_glide(delta)
	_face(foe,delta)
	_fight(foe,delta)
	_show(delta)

func _think(foe: Vector3) -> void:
	if war.halted(): _goal = global_position+Vector3.UP*.1;_clock = 0.0;return
	if target==null or not is_instance_valid(target) or not target.alive() or randf()<.05:
		var pick: Array = war.pick_target(self);target = pick[0];at_body = pick[1]
	_orbit += .22*_way*{"Shrike":.62,"Bastion":.22,"Lancer":.16,"Hive":.10}[species]
	if randf()<.03: _way = -_way
	var far := Vector3(cos(_orbit),0,sin(_orbit))
	match species:
		"Shrike":
			if state=="dive": return
			_goal = foe+far*(13.0+3.0*sin(_age*.7))+Vector3.UP*(4.0+1.8*sin(_age*1.1+_orbit))
		"Bastion":
			# Holds itself between his guns and what stands behind it.
			var side: Vector3 = (global_position-foe)*Vector3(1,0,1);side = side.normalized() if side.length()>.5 else far
			_goal = foe+side.rotated(Vector3.UP,.10*_way)*11.0+Vector3.UP*1.6
		"Lancer": _goal = foe+far*33.0+Vector3.UP*8.0
		"Hive": _goal = war.centre+far*9.0+Vector3.UP*(11.0+sin(_age*.4)*2.0)
	for other in war.alive():
		if other==self: continue
		var gap: Vector3 = global_position-other.global_position
		if gap.length()<3.2+reach() and gap.length()>.01: _goal += gap.normalized()*3.5
	if state in ["charge","burst"] and species!="Shrike": _goal = global_position.lerp(_goal,.15)

func _glide(delta: float) -> void:
	_feel += 1
	if _feel%5==get_index()%5:
		var space := get_world_3d().direct_space_state
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*1.5,global_position+Vector3.DOWN*5.0,1,[player.get_rid()]))
		_low = maxf(army.sea(global_position),under.position.y if not under.is_empty() else -1000.0)+1.1+reach()
		if velocity.length()>1.0:
			var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position,global_position+velocity*.4,1,[player.get_rid()]))
			if not wall.is_empty(): velocity = velocity.slide(wall.normal)+Vector3.UP*5.0+Vector3(wall.normal)*2.0;if state=="dive": state = "come";_clock = 0.0
	global_position += velocity*delta
	if global_position.y<_low: global_position.y = lerpf(global_position.y,_low,1.0-exp(-9.0*delta));velocity.y = maxf(0.0,velocity.y)

func _face(foe: Vector3, delta: float) -> void:
	var to := (velocity if state=="dive" else (_lock if state=="hold" else foe)-global_position)
	if Vector2(to.x,to.z).length()<.1: return
	rotation.y = lerp_angle(rotation.y,atan2(-to.x,-to.z),1.0-exp(-{"Shrike":7.0,"Bastion":2.2,"Lancer":6.0,"Hive":1.4}[species]*delta))
	var local := global_basis.inverse()*velocity
	var weak := clampf((.38-health/max_health)*2.6,0,1)
	var pitch := clampf(atan2(to.y,Vector2(to.x,to.z).length()),-.7,.6) if species in ["Shrike","Lancer"] else 0.0
	_model.rotation.x = lerpf(_model.rotation.x,pitch+clampf(local.z*.03,-.3,.3),1.0-exp(-5.0*delta))
	_model.rotation.z = lerpf(_model.rotation.z,clampf(-local.x*.06,-.9,.9)+weak*(.32+.12*sin(_age*8.0)),1.0-exp(-5.0*delta))
	_model.position.y = sin(_age*2.0)*.08-weak*.14*absf(sin(_age*6.3))

func _begin(what: String) -> void: state = what;_clock = 0.0;_shots = 0

func _fight(foe: Vector3, delta: float) -> void:
	if war.halted(): return
	var gap := global_position.distance_to(foe)
	if species=="Hive": _lead(delta)
	match state:
		"come","rest":
			if _clock<_rest or gap>{"Shrike":24.0,"Bastion":22.0,"Lancer":48.0,"Hive":46.0}[species]: return
			if not war.may_attack(self) or not army.clear_view(global_position,foe): _clock = _rest-.5;return
			_begin("charge")
			army.player.call("play_world_sfx",CONTACT.pick("robot_charge"),-7.0 if species=="Shrike" else -2.0,global_position)
		"charge":
			match species:
				"Shrike": if _clock>.62: _begin("dive");var by: Vector3 = (foe-global_position)*Vector3(1,0,1);_goal = foe+by.normalized()*13.0+by.normalized().cross(Vector3.UP)*3.0*_way+Vector3.UP*3.0
				"Bastion":
					open = 1.9 if _clock>.75 else open
					if _clock>1.0: _begin("burst")
				"Lancer":
					# The line follows him, then stands still for a moment before the shot.
					if _clock<1.35: _lock = foe
					elif state=="charge" and _clock<1.40: state = "hold"
					_draw_line(clampf(_clock/1.7,0,1))
				"Hive": if _clock>1.1: _begin("burst")
		"hold":
			_draw_line(1.0)
			if _clock>1.72: _lance()
		"dive":
			if _clock>.12*(_shots+1) and _shots<4: _shots += 1;_bolt(foe,.035,Vector3(0,-.05,-.7))
			if _clock>1.5 or global_position.distance_to(_goal)<2.5: _done()
		"burst":
			var gap_time := .22 if species=="Bastion" else .10
			if _clock>gap_time*(_shots+1):
				_shots += 1
				if species=="Bastion": _bolt(foe,.03,Vector3(0,.44,-.1))
				else:
					var spread := (_shots-5)*.11
					var way := (foe-core_point()).normalized().rotated(Vector3.UP,spread)
					army.shots.fire(core_point()+way*.4,way,float(spec().bolt),float(spec().damage),true,self)
				if _shots>=(4 if species=="Bastion" else 9): _done()

func _done() -> void:
	_begin("rest");var rest: Array = spec().rest;_rest = randf_range(rest[0],rest[1]);war.rested(self)

func _bolt(foe: Vector3, wide: float, muzzle: Vector3) -> void:
	var from := _model.to_global(muzzle);var speed := float(spec().bolt)
	var lead := Vector3.ZERO
	if target!=null and is_instance_valid(target): lead = target.velocity
	elif not at_body: lead = player.velocity
	var way := foe+lead*clampf(from.distance_to(foe)/speed,0,1.2)*.62-from
	way = way.normalized()+Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1))*wide
	army.shots.fire(from,way,speed,float(spec().damage),true,self)
	army.effects().flare_light(from,Color(1,.25,.08),1.4,.07)
	army.player.call("play_world_sfx",CONTACT.pick("robot_shot"),-8.0,from)

func _muzzle() -> Vector3: return _model.to_global(Vector3(0,-.12,-1.2))
func _draw_line(share: float) -> void:
	var from := _muzzle();var way := (_lock-from).normalized();var to := from+way*(from.distance_to(_lock)+6.0)
	_line.visible = true
	var wide := lerpf(.008,.030,share) if state!="hold" else .055+.02*sin(_clock*70.0)
	_line.global_transform = Transform3D(Basis.looking_at(way,Vector3.UP if absf(way.y)<.98 else Vector3.RIGHT)*Basis.from_scale(Vector3(wide,wide,from.distance_to(to))),(from+to)*.5)
	_line.set_instance_shader_parameter("strength",1.0 if state=="hold" else .35+.4*share)
func _lance() -> void:
	_drop_line()
	var from := _muzzle();var way := (_lock-from).normalized();var end := from+way*70.0
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,end,1,[player.get_rid()]))
	if not wall.is_empty(): end = wall.position
	end = army.lance(from,end,float(spec().damage),self)
	var fx: Node = army.effects()
	fx.tracer(from,end,Color(1,.30,.10,.9),.16,.22);fx.tracer(from,end,Color(1,.92,.8,.95),.05,.18);fx.sparks(end,-way,14,Color(1,.7,.4));fx.flare_light(from,Color(1,.4,.15),3.0,.12)
	army.player.call("play_world_sfx",CONTACT.pick("arc"),-1.0,from)
	velocity -= way*7.0;open = 1.2;_done()

## The Hive: mends its fleet, calls Shrikes, and lies open while it does.
func _lead(delta: float) -> void:
	_call -= delta
	for other in war.alive():
		if other!=self and other.health<other.max_health and other.global_position.distance_to(global_position)<16.0: other.mend(5.0*delta)
	if _call<=0.0:
		_call = 15.0;open = 5.0
		army.effects().ring(global_position,.6,5.0,.6,Color(1,.25,.08,.8));army.player.call("play_world_sfx",CONTACT.pick("alarm"),-8.0,global_position)
		war.launch(global_position+Vector3.DOWN*1.2);army.hud().warn("THE HIVE OPENS","HIT THE RED CORE NOW",1.8)

func _show(delta: float) -> void:
	_hull.set_instance_shader_parameter("hit_flash",_flash)
	var burn := 1.0+.15*sin(_age*4.0)
	if state in ["charge","hold"]: burn = 2.0+1.6*absf(sin(_clock*16.0))
	elif open>0.0: burn = 2.6
	if health<max_health*.35 and fmod(_age,.6)<.1: burn = .2
	_hull.set_instance_shader_parameter("power",burn)
	if health<max_health*.45:
		_smoke -= delta
		if _smoke<=0.0: _smoke = .15 if species!="Hive" else .08;army.smoke(global_position,.7 if species!="Hive" else 1.5)

func _tumble(delta: float) -> void:
	velocity += Vector3.DOWN*(12.0 if species!="Hive" else 5.0)*delta;velocity *= 1.0-.4*delta
	global_position += velocity*delta;_model.rotation += _spin*delta
	_hull.set_instance_shader_parameter("power",absf(sin(_age*31.0)));_hull.set_instance_shader_parameter("hit_flash",0.0)
	_smoke -= delta
	if _smoke<=0.0: _smoke = .07;army.smoke(global_position,.9)
	if species=="Hive" and fmod(_clock,.36)<delta: army.effects().explosion(global_position+Vector3(randf_range(-1.6,1.6),randf_range(-.4,.4),randf_range(-1,1)),.8)
	var sea: float = army.sea(global_position)
	if global_position.y<sea+.2 or _clock>(1.6 if species!="Hive" else 3.4) or (_low>sea+1.5 and global_position.y<_low-.7):
		if global_position.y<sea+1.0 and army.effects().surfaces!=null: army.effects().surfaces.splash(global_position,velocity,.40 if species!="Hive" else .8)
		army.director().explosion(global_position,1.0 if species!="Hive" else 2.6);army.chunks(global_position,velocity*.3,4,true)
		_retire()
