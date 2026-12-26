extends Node3D
## One robot of the survivor's own squad. It thinks five times a second, each on
## its own beat, and steers by hand: no physics body, one draw (three for Ram).
## The survivor can fly it himself (remote_control.gd); otherwise it keeps
## formation, fights, steps out of shots, and falls back when badly hurt.
const KINDS := preload("res://scripts/army_kinds.gd")
const CONTACT := preload("res://scripts/contact_audio.gd")
const AMBER := Color(1.0,.72,.30)
const BLUE := Color(.35,.80,1.0)
var hold: Array = []                 # its bag (machine_bag.gd); with something in it, it comes to him
var kind := "Kite"
var army: Node
var health := 95.0
var broken := 0.0               # seconds until it is put together again
var driven := false
var velocity := Vector3.ZERO
var aim := Vector3.FORWARD
var target: Node3D
var power_left := 0.0           # seconds until the power is ready
var dome := 0.0
var slot := 0
var _model: Node3D
var _hull: MeshInstance3D
var _parts: Array[MeshInstance3D] = []
var _think := 0.0
var _goal := Vector3.ZERO
var _step := Vector3.ZERO
var _age := 0.0
var _wait := 0.0
var _side := 0
var _flash := 0.0
var _shield := 0.0              # glow of a blocked shot
var _orbit := 0.0
var _way := 1.0
var _run := 0.0                 # strafing run
var _slam := 0.0
var _broke := 0
var _smoke := 0.0
var _bubble: MeshInstance3D
var _beam: MeshInstance3D

func spec() -> Dictionary: return KINDS.ALLIES[kind]
func full() -> float: return float(spec().health)
func alive() -> bool: return broken<=0.0 and health>0.0
func chest() -> Vector3: return global_position+Vector3.UP*(.3 if kind=="Ram" else 0.0)

func _ready() -> void:
	name = kind+"Robot";top_level = true
	add_to_group("own_robot")
	_model = KINDS.create(kind);add_child(_model)
	for part in _model.find_children("*","MeshInstance3D",true,false): _parts.append(part)
	_hull = _parts[0]
	_think = randf()*.2;_orbit = randf()*TAU;_way = 1.0 if randf()<.5 else -1.0
	if kind=="Shell":
		_bubble = MeshInstance3D.new();_bubble.mesh = army.bubble_mesh();_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_bubble.visible = false;add_child(_bubble)
	if kind=="Mender":
		_beam = MeshInstance3D.new();_beam.mesh = army.beam_mesh();_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_beam.top_level = true;_beam.visible = false;add_child(_beam)

# ----------------------------------------------------------------- shields
func shield_reach() -> float:
	if dome>0.0: return 4.2
	return 1.25 if kind=="Shell" else 0.0
func shields(from: Vector3) -> bool:
	if dome>0.0: return true
	return (-global_basis.z).angle_to((from-global_position).normalized())<1.05
func shield_hit(at: Vector3, damage: float) -> void:
	_shield = 1.0
	army.effects().sparks(at,(at-global_position).normalized(),7,Color(.6,.88,1))
	army.player.call("play_world_sfx",CONTACT.pick("armor_hit"),-13.0,at)
	if dome<=0.0: hurt(damage*.18,at)

# ----------------------------------------------------------------- damage
func hurt(damage: float, from: Vector3) -> void:
	if not alive(): return
	health -= damage;_flash = 1.0
	velocity += (global_position-from).normalized()*minf(3.5,damage*.18)
	army.effects().sparks(global_position,(from-global_position).normalized(),7,AMBER)
	army.player.call("play_world_sfx",CONTACT.pick("robot_hit"),-14.0,global_position)
	if driven: army.director().shake(.25+damage*.015);army.hud().hurt(from,damage)
	var share := health/full()
	if _broke==0 and share<.60 or _broke==1 and share<.30:
		_broke += 1;army.chunks(global_position,velocity,2,false);army.effects().explosion(global_position,.35,false)
	if health<=0.0: _die()
func heal(amount: float) -> void:
	if not alive(): return
	health = minf(full(),health+amount)
	if health>full()*.65: _broke = 0
func _die() -> void:
	health = 0.0;broken = 40.0;dome = 0.0
	army.effects().explosion(global_position,1.1);army.chunks(global_position,velocity,5,false)
	army.player.call("play_world_sfx",CONTACT.pick("explosion"),-6.0,global_position)
	visible = false
	if driven: army.remote.lost()
	army.lost(self)
func rebuild(share: float, at: Vector3) -> void:
	broken = 0.0;health = full()*share;_broke = 0;velocity = Vector3.UP*2.0;global_position = at;visible = true
	army.effects().ring(at,.2,1.4,.4,Color(.4,.8,1,.7))

# ----------------------------------------------------------------- weapons
func can_power() -> bool: return power_left<=0.0 and alive()
func shoot(at: Vector3) -> void:
	if _wait>0.0 or not alive() or dome>0.0 and kind!="Shell": return
	_wait = float(spec().wait)*(1.0 if driven else 1.9)
	var spots: Array = spec().muzzles
	_side = (_side+1)%spots.size()
	var from := global_transform*(spots[_side] as Vector3)
	var way := (at-from).normalized()
	var spread := .008 if driven else .022
	way = (way+Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1))*spread).normalized()
	var hits := float(spec().damage)*(1.25 if driven else 1.0)
	if kind=="Ram": army.shots.fire(from,(way+Vector3.UP*.25).normalized(),13.0,hits*1.5,false,self,target if is_instance_valid(target) else army.aimed(from,way),Color(1.0,.72,.35))
	else: army.shots.fire(from,way,62.0,hits,false,self)
	if _side==0: army.effects().flare_light(from,BLUE if kind!="Ram" else AMBER,1.3,.06)
	velocity -= way*(.5 if kind!="Ram" else 1.4)
	army.player.call("play_world_sfx",CONTACT.pick("robot_shot" if kind!="Ram" else "thruster"),-15.0 if not driven else -9.0,from)

func use_power() -> bool:
	if not can_power(): return false
	power_left = float(spec().power_wait)
	var fx: Node = army.effects()
	match kind:
		"Sparrow":
			var foe: Node3D = target if is_instance_valid(target) and not driven else army.aimed(global_position,aim)
			if foe==null: foe = army.nearest(global_position,40.0)
			if foe==null: power_left = 1.0;return false
			army.mark(foe);fx.tracer(global_position,foe.chest(),Color(1,.75,.3,.9),.05,.35);fx.ring(foe.chest(),1.8,.5,.4,Color(1,.75,.3,.9))
			army.player.call("play_world_sfx",CONTACT.pick("critical"),-10.0,global_position)
		"Kite":
			_run = 1.1;army.player.call("play_world_sfx",CONTACT.pick("thruster"),-6.0,global_position)
		"Shell":
			dome = 5.0;fx.ring(global_position,.5,4.2,.4,Color(.4,.8,1,.8));army.player.call("play_world_sfx",CONTACT.pick("blast"),-8.0,global_position)
		"Mender":
			fx.ring(global_position,.4,8.0,.6,Color(.45,1,.75,.8))
			for ally in army.robots: if ally.alive() and ally.global_position.distance_to(global_position)<9.0: ally.heal(ally.full()*.35)
			army.remote.heal_near(global_position,9.0,28.0)
			army.player.call("play_world_sfx",CONTACT.pick("suit_on"),-8.0,global_position)
		"Ram": _slam = .55;army.player.call("play_world_sfx",CONTACT.pick("robot_charge"),-4.0,global_position)
	return true

func _land_slam() -> void:
	var at := global_position
	army.effects().ring(at,.5,6.5,.4,Color(1,.7,.3,.9));army.effects().ring(at,.3,4.5,.3,Color(.5,.85,1,.8))
	army.effects().explosion(at-Vector3.UP*.5,.7,false);army.director().shake(.5)
	army.player.call("play_world_sfx",CONTACT.pick("explosion"),-3.0,at)
	for foe in army.foes():
		var to: Vector3 = foe.chest()-at
		if to.length()<6.8: army.strike(foe,46.0,foe.chest(),self);if is_instance_valid(foe): foe.velocity += to.normalized()*11.0

# ----------------------------------------------------------------- thinking
func _choose() -> void:
	target = army.focus(global_position,float(spec().range)+14.0)
	_step = army.shots.threat(global_position)*(9.0 if kind!="Shell" else 0.0)
	var lead: Vector3 = army.leader();var turn: Basis = army.leader_basis()
	var wing := Vector3((2.6+1.3*floorf(slot/2.0))*(1.0 if slot%2==0 else -1.0),.9+.4*(slot%3),-2.2-1.1*floorf(slot/2.0))
	var post: Vector3 = army.hold_point+wing if army.order=="hold" and hold.is_empty() else lead+turn*wing
	if target==null: _goal = post;return
	var foe: Vector3 = target.chest();var gap := global_position.distance_to(foe);var away: Vector3 = (lead-foe)*Vector3(1,0,1);away = away.normalized() if away.length()>.5 else Vector3.BACK
	_orbit += .10*_way
	if randf()<.03: _way = -_way
	if health<full()*.32:                            # hurt: behind the shield bearer, or behind him
		var cover: Vector3 = army.cover_point()
		_goal = cover+away*2.4+Vector3.UP*.4;return
	match kind:
		"Shell": _goal = lead-away*2.6+Vector3.UP*.5                      # between him and them
		"Mender":
			var friend: Node3D = army.weakest(self)
			_goal = (friend.global_position if friend!=null else lead)+away*1.8+Vector3.UP*.9
		_:
			var side: Vector3 = away.rotated(Vector3.UP,sin(_orbit)*1.15+(slot-2)*.35)
			_goal = foe+side*float(spec().range)*.72+Vector3.UP*(1.5+sin(_orbit*1.7)*1.6)
	var leash := 11.0 if army.order=="hold" and hold.is_empty() else (46.0 if army.order=="attack" else 24.0)
	var root: Vector3 = army.hold_point if army.order=="hold" and hold.is_empty() else lead
	var off := _goal-root
	if off.length()>leash: _goal = root+off.normalized()*leash
	if gap>float(spec().range)*2.2 and army.order=="follow": _goal = post
	if can_power():
		if kind=="Sparrow" and not army.marked(target) and gap<34.0: use_power()
		elif kind=="Kite" and gap<20.0 and randf()<.25: use_power()
		elif kind=="Shell" and army.under_fire(): use_power()
		elif kind=="Mender" and army.needs_mending(): use_power()
		elif kind=="Ram" and gap<5.5: use_power()

func _physics_process(delta: float) -> void:
	if army==null or not is_instance_valid(army.player): return
	if broken>0.0: return
	_age += delta;_wait = maxf(0.0,_wait-delta);power_left = maxf(0.0,power_left-delta);dome = maxf(0.0,dome-delta);_run = maxf(0.0,_run-delta)
	if _slam>0.0:
		_slam -= delta
		if _slam<=.18 and _slam+delta>.18: _land_slam()
	if not driven: _fly(delta)
	_pose(delta)
	if kind=="Mender": _mend(delta)

func _fly(delta: float) -> void:
	if not army.awake(): velocity = velocity.lerp(Vector3.ZERO,1.0-exp(-3.0*delta));return
	_think -= delta
	if _think<=0.0: _think = .2;_choose()
	var lead: Vector3 = army.leader()
	if global_position.distance_to(lead)>140.0 and army.order!="hold": global_position = lead+Vector3(randf_range(-3,3),3.0,randf_range(2,5));velocity = Vector3.ZERO
	var to := _goal-global_position
	var fast := float(spec().speed)*(1.7 if _run>0.0 else 1.0)*(2.4 if to.length()>22.0 and target==null else 1.0)*(.75 if health<full()*.3 else 1.0)
	var wish := to.limit_length(1.0)*minf(fast,to.length()*2.2)+_step
	if _run>0.0 and target!=null and is_instance_valid(target): wish = ((target.chest()-global_position).normalized()+global_basis.x*.8*_way).normalized()*fast
	for other in army.robots:
		if other==self or not other.alive(): continue
		var gap: Vector3 = global_position-other.global_position
		if gap.length_squared()<2.9 and gap.length_squared()>.0001: wish += gap.normalized()*3.0
	velocity = velocity.lerp(wish,1.0-exp(-3.4*delta))
	_move(delta)
	var has: bool = target!=null and is_instance_valid(target) and not target.dying
	var look: Vector3 = target.chest()-global_position if has else (velocity if velocity.length()>2.0 else -army.leader_basis().z)
	aim = aim.lerp(look.normalized(),1.0-exp(-7.0*delta)).normalized()
	if has and (kind!="Mender" or not army.needs_mending()) and look.length()<float(spec().range)*1.5 and aim.angle_to(look)<.25:
		if _wait<=0.0:
			if army.clear_view(global_position,target.chest()): shoot(target.chest()+target.velocity*look.length()/62.0)
			else: _wait = .3;_orbit += .8

## Slides over ground and sea. A ray ahead only while moving, every third step.
var _feel := 0
var _low := -1000.0
func _move(delta: float) -> void:
	_feel += 1
	if _feel%4==slot%4:
		var space := get_world_3d().direct_space_state
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*1.2,global_position+Vector3.DOWN*4.0,1,[army.player.get_rid()]))
		_low = maxf(army.sea(global_position),under.position.y if not under.is_empty() else -1000.0)+.55+float(spec().size)*.6
		if velocity.length()>1.0:
			var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position,global_position+velocity*.35,1,[army.player.get_rid()]))
			if not wall.is_empty(): velocity = velocity.slide(wall.normal)+Vector3.UP*3.0+Vector3(wall.normal)*1.5
	global_position += velocity*delta
	if global_position.y<_low: global_position.y = lerpf(global_position.y,_low,1.0-exp(-9.0*delta));velocity.y = maxf(0.0,velocity.y)

func _mend(delta: float) -> void:
	var friend: Node3D = army.weakest(self) if not driven else army.weakest(self)
	var goal := Vector3.INF
	if friend!=null and friend.global_position.distance_to(global_position)<9.0: friend.heal(7.0*delta);goal = friend.global_position
	elif Stats.health<97.0 and army.remote.home_point().distance_to(global_position)<8.0: army.remote.mend(3.2*delta);goal = army.remote.home_point()+Vector3.UP*.2
	_beam.visible = goal.is_finite() and goal.distance_to(global_position)>.4
	if _beam.visible:
		var from := global_transform*Vector3(0,.05,-.30);var to := goal-from
		_beam.global_transform = Transform3D(Basis.looking_at(to,Vector3.UP if absf(to.normalized().y)<.98 else Vector3.RIGHT)*Basis.from_scale(Vector3(.035,.035,to.length())*Vector3(1.0+.3*sin(_age*20.0),1,1)),(from+goal)*.5)

func _pose(delta: float) -> void:
	_flash = maxf(0.0,_flash-delta*6.0);_shield = maxf(0.0,_shield-delta*3.0)
	var share := health/full();var weak := clampf((.4-share)*2.5,0,1)
	var flat := aim*Vector3(1,0,1)
	if flat.length()>.05: rotation.y = lerp_angle(rotation.y,atan2(-flat.x,-flat.z),1.0-exp(-8.0*delta))
	var local := global_basis.inverse()*velocity
	# Bank into the turn, lean into speed, and hang to one side when it is failing.
	var bank := clampf(-local.x*.055,-.75,.75)+weak*(.28+.10*sin(_age*9.0))
	var pitch := clampf(local.z*.040,-.55,.45)+clampf(asin(clampf(aim.y,-1,1)),-.6,.6)*.6
	_model.rotation.z = lerpf(_model.rotation.z,bank,1.0-exp(-5.0*delta))
	_model.rotation.x = lerpf(_model.rotation.x,pitch*(.45 if kind in ["Ram","Mender","Shell"] else 1.0),1.0-exp(-5.0*delta))
	_model.position = Vector3(sin(_age*1.3+slot)*.03,sin(_age*2.1+slot*1.7)*.06-weak*.12*absf(sin(_age*7.0)),0)
	if kind=="Ram":
		var raise := -2.4*smoothstep(.55,.25,_slam) if _slam>.18 else (.5*_slam/.18 if _slam>0.0 else sin(_age*1.6)*.07)
		for index in [1,2]: _parts[index].rotation.x = lerpf(_parts[index].rotation.x,raise,1.0-exp(-16.0*delta))
	for part in _parts:
		part.set_instance_shader_parameter("hit_flash",_flash)
		part.set_instance_shader_parameter("power",(1.0+.12*sin(_age*3.0))*(1.0 if weak<=0.0 or fmod(_age,.7)>.12*weak*4.0 else .25)+(1.4 if _wait>float(spec().wait)*.7 else 0.0))
	if _bubble!=null:
		_bubble.visible = dome>0.0 or _shield>0.01
		if _bubble.visible:
			var grow := 4.2*smoothstep(5.0,4.7,dome)*smoothstep(0.0,.3,dome) if dome>0.0 else 1.25
			_bubble.scale = Vector3.ONE*maxf(grow,.05)
			_bubble.set_instance_shader_parameter("strength",.45+.55*_shield if dome>0.0 else _shield*.8)
	if share<.45:
		_smoke -= delta
		if _smoke<=0.0: _smoke = .16+share*.5;army.smoke(global_position,.6)
