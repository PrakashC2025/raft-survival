extends Node3D
const RULES := preload("res://scripts/food_rules.gd")
const WATERS := ["Boiled Water Tumbler","Clean Water Can"]
var job: Dictionary = {}
var _label: Label3D
var _can: Node3D
var _drops: Array[MeshInstance3D] = []
var _visual_tick := 0.0
var _insert := 0.0
var _insert_from := Vector3.ZERO
var _pan: Node3D
var _meal: Node3D
var _bubbles: Array[MeshInstance3D]=[]
var _food_material: StandardMaterial3D
var _sizzle: AudioStreamPlayer3D
var _cooking_active := false
var _steam: Node3D
var _smoke: CPUParticles3D
var _glow: OmniLight3D
var _whole: Array[StandardMaterial3D]=[]
static var _puff: ImageTexture
var _meal_item := ""
var _slice_material: ShaderMaterial
var _sizzle_kind := ""
static var _boil_audio: AudioStreamWAV
static var _cook_audio: AudioStreamWAV
func _ready() -> void:
	_label=Label3D.new();_label.position.y=1.1;_label.font_size=24;_label.pixel_size=.003;_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;_label.visibility_range_end=8;add_child(_label)
	_can=preload("res://scripts/survival_item_visual.gd").create("Can")
	_can.position=Vector3(.25,.2,0);_can.rotation.z=-0.35;add_child(_can)
	var material:=StandardMaterial3D.new();material.albedo_color=Color(.25,.65,.9);material.roughness=.25
	var mesh:=SphereMesh.new();mesh.radius=.014;mesh.height=.04;mesh.radial_segments=6;mesh.rings=3
	for unused in 4:
		var drop:=MeshInstance3D.new();drop.mesh=mesh;drop.material_override=material;drop.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(drop);_drops.append(drop)
	_sync_visual()
func _process(delta: float) -> void:
	advance(delta)
func advance(delta: float) -> void:
	if job.is_empty() or job.kind=="ready":return
	if _insert>0:
		_insert=maxf(0.0,_insert-delta)
		_can.position=_insert_from.lerp(Vector3(.25,.2,0),smoothstep(0,1,1.0-_insert/.65))
	var station:=get_parent()
	var can_run:=true
	if job.kind in ["cook","boil"]:can_run=station.get("burning")==true and float(station.get("fuel"))>0.0
	if can_run:job.remaining=maxf(0.0,float(job.remaining)-delta)
	_visual_tick+=delta
	if _visual_tick>=0.1:_visual_tick=0;_sync_visual()
	if float(job.remaining)<=0.0:
		var actor:=get_tree().get_first_node_in_group("player")
		if actor!=null:actor.get_node("SurvivalServices").call("finish_station_job",self)
func _sync_visual() -> void:
	var active:=not job.is_empty()
	_label.visible=active
	_can.visible=active and job.kind=="filter"
	if active:_label.text="READY · TAKE IT" if job.kind=="ready" else ("FILTERING" if job.kind=="filter" else ("BOILING WATER" if job.kind=="boil" else str(job.item).to_upper()))+" · %ds"%ceili(float(job.remaining))
	for index in _drops.size():
		var drop:=_drops[index];drop.visible=active and job.kind=="filter"
		if drop.visible:drop.position=Vector3(.18,.45-fmod(Time.get_ticks_msec()/1000.0*.6+index*.12,.48),0)
	_sync_cooking(active and job.kind in ["cook","boil","ready"])

func _make_cooking_visual() -> void:
	_pan=preload("res://scripts/survival_item_visual.gd").create_pan();_pan.position.y=.55;add_child(_pan)
	var existing:=get_parent().get_node_or_null("CookingPan") as Node3D
	if existing!=null:_pan.position=existing.position;_pan.hide()
	_meal=Node3D.new();_meal.name="SimmeringFood";_meal.position=_pan.position;add_child(_meal)
	_food_material=StandardMaterial3D.new();_food_material.roughness=.35
	_steam=Node3D.new();_steam.name="PotSteam";_steam.position=_pan.position+Vector3.UP*.24;add_child(_steam)
	var steam_mesh:=QuadMesh.new();steam_mesh.size=Vector2(.18,.40)
	var steam_skin:=ShaderMaterial.new();steam_skin.shader=preload("res://shaders/cooking_steam.gdshader")
	for index in 3:
		var ribbon:=MeshInstance3D.new();ribbon.mesh=steam_mesh;ribbon.material_override=steam_skin;ribbon.rotation.y=index*TAU/3;ribbon.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_steam.add_child(ribbon)
	var bubble_mesh:=SphereMesh.new();bubble_mesh.radius=.018;bubble_mesh.height=.023;bubble_mesh.radial_segments=6;bubble_mesh.rings=3
	for index in 5:
		var bubble:=MeshInstance3D.new();bubble.mesh=bubble_mesh;bubble.material_override=_food_material;bubble.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_meal.add_child(bubble);_bubbles.append(bubble)
	# Frying smoke: thin at first, thicker as the food browns.
	_smoke=CPUParticles3D.new();_smoke.name="FryingSmoke";_smoke.position=_pan.position+Vector3.UP*.10;_smoke.emitting=false
	_smoke.amount=14;_smoke.lifetime=2.6;_smoke.preprocess=2.7;_smoke.direction=Vector3.UP;_smoke.spread=9;_smoke.gravity=Vector3(.10,.16,0)
	_smoke.initial_velocity_min=.22;_smoke.initial_velocity_max=.38;_smoke.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE;_smoke.emission_sphere_radius=.09
	var puff:=QuadMesh.new();puff.size=Vector2(.22,.22);_smoke.mesh=puff
	var haze:=StandardMaterial3D.new();haze.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;haze.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES;haze.vertex_color_use_as_albedo=true;haze.albedo_texture=_soft_puff();haze.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke.material_override=haze;_smoke.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var grow:=Curve.new();grow.max_value=3.0;grow.add_point(Vector2(0,.5));grow.add_point(Vector2(1,2.6));_smoke.scale_amount_curve=grow
	var fade:=Gradient.new();fade.offsets=PackedFloat32Array([0,.18,1]);fade.colors=PackedColorArray([Color(.86,.85,.82,0),Color(.82,.81,.79,.13),Color(.75,.75,.75,0)]);_smoke.color_ramp=fade
	add_child(_smoke)
	# Fire light thrown back onto the food, so it can be watched at night.
	_glow=OmniLight3D.new();_glow.name="PanGlow";_glow.light_color=Color(1,.70,.38);_glow.omni_range=2.4;_glow.light_energy=3.2;_glow.shadow_enabled=false
	_glow.position=_pan.position+Vector3(0,.75,.25);add_child(_glow)
	_sizzle=AudioStreamPlayer3D.new();_sizzle.name="CookingSizzle";_sizzle.max_distance=12;_sizzle.unit_size=2;_sizzle.volume_db=-20
	_sizzle.stream=_loop_audio("cook");_sizzle_kind="cook";add_child(_sizzle)

static func _soft_puff() -> Texture2D:
	if _puff==null:
		var blot:=Image.create(32,32,true,Image.FORMAT_RGBA8)
		for y in 32:
			for x in 32:
				var out:=Vector2(x-15.5,y-15.5).length()/15.5
				blot.set_pixel(x,y,Color(1,1,1,pow(clampf(1.0-out,0.0,1.0),1.6)))
		blot.generate_mipmaps();_puff=ImageTexture.create_from_image(blot)
	return _puff

static func _loop_audio(kind: String) -> AudioStreamWAV:
	var stream:=_boil_audio if kind=="boil" else _cook_audio
	if stream==null:
		var source: AudioStreamWAV=preload("res://audio/contact/boil_loop.wav") if kind=="boil" else preload("res://audio/contact/cook_loop.wav")
		stream=source.duplicate() as AudioStreamWAV
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD;stream.loop_begin=0;stream.loop_end=floori(float(stream.data.size())/2.0)
		if kind=="boil":_boil_audio=stream
		else:_cook_audio=stream
	return stream

func _sync_cooking(cooking: bool) -> void:
	var wet: bool=cooking and str(job.item) in WATERS
	if _pan==null:
		if not cooking:return
		_make_cooking_visual()
	if cooking and _meal_item!=str(job.item):
		var old:=_meal.get_node_or_null("SlicedMeal")
		if old!=null:_meal.remove_child(old);old.queue_free()
		var contents: Node3D=preload("res://scripts/survival_item_visual.gd").create("Ocean Water Tumbler" if str(job.item)=="Boiled Water Tumbler" else "Dirty Water Can") if wet else preload("res://scripts/meal_visual.gd").create(str(job.item),.247,0,true)
		_whole.clear()
		if str(job.item)=="Cooked Fish":
			# Fish is fried whole, lying on its side in the pan.
			contents.free();contents=Node3D.new()
			var fish:=preload("res://scripts/survival_item_visual.gd").create("Fish");fish.scale=Vector3.ONE*.85;fish.position.y=.075;fish.rotation=Vector3(PI*.44,.5,0);contents.add_child(fish)
			for part in fish.find_children("*","MeshInstance3D",true,false):
				var body:=part as MeshInstance3D
				var skin:=body.get_active_material(0)
				if skin is StandardMaterial3D:
					skin=skin.duplicate();body.material_override=skin;_whole.append(skin)
		contents.name="SlicedMeal";contents.position.y=.05 if wet else .026;_meal.add_child(contents);_meal_item=str(job.item)
		var slices:=contents.get_node_or_null("SlicedIngredients") as MeshInstance3D
		_slice_material=slices.material_override if slices!=null else null
		_food_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA if wet else BaseMaterial3D.TRANSPARENCY_DISABLED
	if cooking and job.kind!="ready" and _sizzle_kind!=str(job.kind):
		_sizzle.stop();_sizzle.stream=_loop_audio(str(job.kind));_sizzle_kind=str(job.kind)
	_pan.visible=cooking and get_parent().get_node_or_null("CookingPan")==null
	_meal.visible=cooking
	_cooking_active=cooking and job.kind!="ready" and get_parent().get("burning")==true and float(get_parent().get("fuel"))>0
	var camera:=get_viewport().get_camera_3d()
	var near:=camera!=null and camera.global_position.distance_squared_to(global_position)<144
	_steam.visible=_cooking_active and near
	if _cooking_active and near:
		if not _sizzle.playing:_sizzle.play()
	elif _sizzle.playing:_sizzle.stop()
	_glow.visible=_cooking_active and near
	_smoke.emitting=_cooking_active and near and job.kind=="cook"
	if not cooking:return
	var progress:=1.0-float(job.remaining)/float(job.duration)
	_food_material.albedo_color=Color(.56,.72,.78,.40) if wet else Color(.68,.39,.16).lerp(Color(.34,.16,.055),progress)
	_smoke.color=Color(1,1,1,lerpf(.45,1.0,progress))
	# Half-way the food is tossed over so both sides brown.
	var toss:=clampf((progress-.48)/.05,0.0,1.0) if job.kind=="cook" and _cooking_active else 0.0
	_meal.position=_pan.position+Vector3.UP*sin(toss*PI)*.16
	_meal.rotation.x=toss*TAU if toss<1.0 else 0.0
	for skin in _whole:skin.albedo_color=Color(1.05,1.0,.95).lerp(Color(.62,.36,.14),smoothstep(.1,1.0,progress))
	if _slice_material!=null:_slice_material.set_shader_parameter("cooked",progress)
	if not _cooking_active and job.kind!="ready":_label.text="LIGHT THE FIRE TO BOIL IT" if job.kind=="boil" else "LIGHT THE FIRE TO COOK IT"
	for index in _bubbles.size():
		var bubble:=_bubbles[index];bubble.visible=_cooking_active and near
		if not bubble.visible:continue
		var phase:=fposmod((float(job.duration)-float(job.remaining))*1.3+index*.21,1.0)
		var angle:=index*2.4
		var spread:=.045 if wet else .13
		bubble.position=Vector3(cos(angle)*spread,(.117 if wet else .033)+sin(phase*PI)*.012,sin(angle)*spread)
		bubble.scale=Vector3.ONE*(.3+sin(phase*PI)*.7)
func save_job() -> Dictionary:return job.duplicate(true)
func begin_insertion(from: Vector3) -> void:
	_insert_from=to_local(from);_insert=.65;_can.position=_insert_from
func restore_job(data: Dictionary) -> void:
	var kind:=str(data.get("kind",""));var item:=str(data.get("item",""))
	var seconds: Variant=data.get("remaining",0)
	if kind not in ["cook","filter","boil","ready"] or (kind=="cook" and not RULES.RECIPES.has(item)) or (kind=="filter" and item!="Clean Water Can") or (kind=="boil" and item not in WATERS) or (kind=="ready" and item not in WATERS and not RULES.RECIPES.has(item)):return
	if not (seconds is int or seconds is float) or not is_finite(float(seconds)):return
	var duration:=5.0 if kind=="filter" else (8.0 if kind in ["boil","ready"] else float(RULES.RECIPES[item].seconds))
	job={"kind":kind,"item":item,"remaining":clampf(float(seconds),0,duration),"duration":duration}
	_sync_visual()
