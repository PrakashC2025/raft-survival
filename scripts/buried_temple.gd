extends Node3D
## The temple under the sand on Temple Isle. Its gate is choked with roots, one
## lamp is overgrown and one is buried; once all four lamps burn, a light comes.
## Nobody says what it is. It heals the survivor and stays with them: the next
## time they would die, it lifts them up again (see robot_director.gd).
const SCALE := 1.25
const SAND := 7.0*SCALE            # how deep the tower stands in the sand
const WALL := 19.0
const LAMPS := [Vector2(-9.5,11.0),Vector2(9.5,11.0),Vector2(-12.0,-9.0),Vector2(12.0,-9.0)]
const SPLIT := preload("res://scripts/wood_split.gd")
const FLAME := preload("res://scripts/torch_visual.gd")
var island: Node3D
var player: Node3D
var lamps: Array[StaticBody3D] = []
var gate: StaticBody3D
var _light: Node3D
var _age := -1.0
var _stone: ShaderMaterial

class Lamp extends StaticBody3D:
	## An oil lamp on a stone post. `cover` is what must be cleared off it first.
	var temple: Node3D
	var index := 0
	var cover := ""                  # "", "Axe" (creepers) or "Shovel" (sand)
	var left := 3
	var hidden_by: Node3D
	var burning := false
	var required_tool: String: get = _tool
	func _tool() -> String: return cover
	var health: int: get = _health
	func _health() -> int: return left if not cover.is_empty() else 0
	func interaction_caption() -> String:
		if burning: return "LAMP IS BURNING"
		return {"Axe":"CUT THE CREEPERS","Shovel":"DIG OUT THE LAMP"}.get(cover,"LIGHT THE LAMP")
	## Blades and fire clear creepers; nothing but a shovel moves the sand.
	func shake_tree(damage: float, _from: Vector3, _at: Vector3 = Vector3.INF, kind: String = "blow") -> bool:
		var actor := temple.player as Node3D
		if cover!="Axe":
			if cover=="Shovel" and damage>10.0: actor.call("_hud_toast","THE LAMP IS UNDER SAND · DIG WITH A SHOVEL")
			return cover=="Shovel"
		if kind in ["blade","plasma"] and Time.get_ticks_msec()>=_next: _next = Time.get_ticks_msec()+350;tool_hit(actor,"Axe")
		return true
	var _next := 0
	func tool_hit(actor: Node3D, item: String) -> bool:
		if cover.is_empty() or not SPLIT.cuts(item,cover): return false
		left -= 1
		actor.call("play_world_sfx",temple.sound("sand" if cover=="Shovel" else "grass"),-6.0,global_position+Vector3.UP*.6)
		var director := actor.get_node_or_null("RobotDirector")
		if director!=null:
			if cover=="Shovel": director.effects.surfaces.sand(global_position+Vector3.UP*.7,Vector3.UP,900.0)
			else: director.effects.surfaces.leaves(global_position+Vector3.UP*1.2,18,Color(.16,.30,.09),.5)
		if is_instance_valid(hidden_by):
			if cover=="Shovel": create_tween().tween_property(hidden_by,"position:y",-.38*(3-left),.3)
			else: hidden_by.scale = Vector3.ONE*(.4+.2*left)
		if left<=0:
			if is_instance_valid(hidden_by): hidden_by.queue_free()
			cover = "";temple.note("temple:clear%d"%index)
		return true
	func interact_survival(actor: Node3D) -> void:
		if burning: return
		if not cover.is_empty():
			if cover=="Axe" and SPLIT.chop_with(actor): return
			if actor.get("active_item")==cover: actor.get_node("SurvivalTools").call("use")
			else: actor.call("_hud_toast","EQUIP "+cover.to_upper())
			return
		if not actor.get_node("SurvivalProgression").is_held_lit(): actor.call("_hud_toast","HOLD A BURNING TORCH TO LIGHT THE LAMP",3.0);return
		actor.call("play_action","pick",.8,global_position+Vector3.UP*1.2)
		light();temple.note("temple:lamp%d"%index);temple.lamp_lit()
	func light() -> void:
		burning = true;remove_from_group("story_glint")
		var flame := FLAME.new();add_child(flame);flame.position = Vector3(0,1.36,0);flame.scale = Vector3.ONE*1.5;flame.call("set_burning",true)

class Gate extends StaticBody3D:
	## Living roots over the gate. The Root King feeds them, so before his
	## chapter is over every cut and burn closes again at once. In the chapter
	## that belongs to this gate they give way to a blade, to plasma or to enough
	## bullets. The gate always says which of the two it is.
	const CHAPTER := "THE BURIED TEMPLE"
	const TOLD_AT := 9.0
	var temple: Node3D
	var required_tool := "Axe"
	var left := 5
	var health: int: get = _health
	func _health() -> int: return left
	var roots: Array[Node3D] = []
	var _burn := 0.0
	var _tick := 0.0
	var _near := false
	var _next_word := 0
	var _shiver: Tween
	func level_needed() -> int:
		var chapters: Array = temple.progress().CHAPTERS
		for index in chapters.size():
			if chapters[index][0]==CHAPTER: return index+1
		return 1
	func is_awake() -> bool:                 # may it be opened now?
		return temple.progress()==null or int(temple.progress().level)>=level_needed()
	func interaction_caption() -> String:
		return "CUT THE ROOTS %d/5"%(5-left) if is_awake() else "SEALED · DEFEAT THE ROOT KING"
	func instruction() -> String:
		if is_awake(): return "ROOTS OVER THE GATE %d/5 · CUT WITH AXE OR SWORD, OR BURN WITH PLASMA"%(5-left)
		return "SEALED BY LIVING ROOTS · THEY DIE WITH THE ROOT KING OF SPRING ISLE · FOLLOW YOUR MISSION: %s"%str(temple.progress().CHAPTERS[int(temple.progress().level)-1][0])
	func tell(force := false) -> void:
		if not force and Time.get_ticks_msec()<_next_word: return
		_next_word = Time.get_ticks_msec()+3500
		temple.player.call("_hud_toast",instruction(),5.0)
	func _process(delta: float) -> void:
		_tick -= delta
		if _tick>0.0 or left<=0 or not is_instance_valid(temple.player): return
		_tick = .5
		var near: bool = temple.player.global_position.distance_to(global_position)<TOLD_AT
		if near and not _near:
			tell(true)
			var hud: Node = temple.player.get_node_or_null("CanvasLayer/CombatHUD")
			if hud!=null and not is_awake():
				hud.say("NOVA","Those roots are alive. The Root King of Spring Isle feeds them, so every cut closes again.")
				hud.say("NOVA","Follow the story. Once he falls, an axe, your sword or plasma will open this gate.")
			elif hud!=null: hud.say("NOVA","The Root King is gone and the roots are only wood now. Cut them, or burn them with plasma.")
		_near = near
	func interact_survival(actor: Node3D) -> void:
		if not is_awake(): tell(true);_shudder(.05);return
		if SPLIT.chop_with(actor): return
		if not actor.get_node("SurvivorMoves").take_tool("Axe"): tell(true);return
		actor.get_node("SurvivalTools").call("use")
	## Bullets, plasma, the sword and stones all arrive here.
	func shake_tree(damage: float, _from: Vector3, at: Vector3 = Vector3.INF, kind: String = "blow") -> bool:
		if left<=0: return false
		var place := at if at.is_finite() else global_position+Vector3.UP*1.4
		_shudder(clampf(damage/500.0,.02,.16))
		if kind=="plasma": _scorch(place,damage)
		if not is_awake(): tell();return true
		if kind=="blade": _give_way(temple.player,place)
		else:
			_burn += damage*(1.0 if kind=="plasma" else .5)
			if _burn>=45.0: _burn = 0.0;_give_way(temple.player,place)
		if left>0: tell()
		return true
	func tool_hit(actor: Node3D, item: String) -> bool:
		if not SPLIT.CUTTERS.has(item) or left<=0: return false
		_shudder(.07)
		if not is_awake():
			actor.call("play_world_sfx",preload("res://audio/chop.ogg"),-7.0,global_position+Vector3.UP)
			tell();return false
		_give_way(actor,actor.aim_point)
		return true
	func _give_way(actor: Node3D, at: Vector3) -> void:
		left -= 1
		actor.call("play_world_sfx",preload("res://audio/chop.ogg"),-7.0,global_position+Vector3.UP)
		var director := actor.get_node_or_null("RobotDirector")
		if director!=null: director.effects.surfaces.wood(at,actor.aim_normal,900.0)
		for unused in 3:
			if roots.is_empty(): break
			var root: Node3D = roots.pop_back()
			var fall := create_tween().set_parallel()
			fall.tween_property(root,"position:y",root.position.y-1.6,.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fall.tween_property(root,"rotation:x",.8,.45)
			fall.chain().tween_callback(root.queue_free)
		if left<=0:
			temple.note("temple:gate");collision_layer = 0
			if director!=null: director.effects.clear_marks(global_position-Vector3.UP*.4,2.2,4.5)
			for root in roots: root.queue_free()
			roots.clear();remove_from_group("story_glint")
			actor.call("_hud_toast","THE OLD GATE IS OPEN · LIGHT THE FOUR LAMPS")
	func _shudder(far: float) -> void:
		if _shiver!=null: _shiver.kill()
		_shiver = create_tween()
		for step in 5:
			_shiver.tween_callback(func() -> void:
				for index in roots.size(): roots[index].position.x = far*(1.0-step*.25)*sin(index*2.3+step*2.6))
			_shiver.tween_interval(.05)
	## Burnt bark glows, then blackens. Fed roots turn green again in seconds.
	func _scorch(at: Vector3, damage: float) -> void:
		for root in roots:
			var mesh := root as MeshInstance3D
			if absf(root.get_meta("x",0.0)-to_local(at).x)>1.1: continue
			var ember := mesh.material_overlay as ShaderMaterial
			if ember==null: ember = ShaderMaterial.new();ember.shader = preload("res://shaders/root_ember.gdshader");mesh.material_overlay = ember
			var burnt := minf(1.0,float(ember.get_meta("burnt",0.0))+.45*clampf(damage/40.0,.4,1.4));ember.set_meta("burnt",burnt)
			ember.set_shader_parameter("hit",at);ember.set_shader_parameter("heat",1.0);ember.set_shader_parameter("spread",.45+.55*burnt);ember.set_shader_parameter("burnt",burnt);ember.set_shader_parameter("healing",0.0)
			if ember.has_meta("cool") and (ember.get_meta("cool") as Tween).is_valid(): (ember.get_meta("cool") as Tween).kill()
			var cool := mesh.create_tween();ember.set_meta("cool",cool)
			cool.tween_property(ember,"shader_parameter/heat",0.0,2.4)
			if not is_awake():
				cool.tween_property(ember,"shader_parameter/healing",1.0,.5)
				cool.tween_property(ember,"shader_parameter/burnt",0.0,1.6)
				cool.parallel().tween_property(ember,"shader_parameter/healing",0.0,1.8)
				cool.tween_callback(func() -> void: mesh.material_overlay = null)

func sound(bank: String) -> AudioStream: return preload("res://scripts/contact_audio.gd").pick(bank)
func progress() -> Node: return player.get_node_or_null("SurvivalProgression") if is_instance_valid(player) else null
func done(key: String) -> bool: return progress()!=null and int(progress().events.get(key,0))>0
func note(key: String) -> void:
	if progress()!=null: progress().events[key] = 1
	if is_instance_valid(player): player.call("_queue_save")

## Smooth random values, 32 cells across at 4 points a cell, that tile.
static func _noise_picture() -> ImageTexture:
	var random := RandomNumberGenerator.new();random.seed = 4711
	var cells := PackedFloat32Array();cells.resize(1024)
	for index in 1024: cells[index] = random.randf()
	var bytes := PackedByteArray();bytes.resize(128*128)
	for y in 128:
		for x in 128:
			var fx := smoothstep(0.0,1.0,(x%4)*.25)
			var fy := smoothstep(0.0,1.0,(y%4)*.25)
			var left := x>>2;var right := (left+1)%32
			var top := (y>>2)*32;var low := (((y>>2)+1)%32)*32
			bytes[y*128+x] = int(255.0*lerpf(lerpf(cells[top+left],cells[top+right],fx),lerpf(cells[low+left],cells[low+right],fx),fy))
	return ImageTexture.create_from_image(Image.create_from_data(128,128,false,Image.FORMAT_L8,bytes))

func stone() -> ShaderMaterial:
	if _stone==null:
		_stone = ShaderMaterial.new();_stone.shader = preload("res://shaders/temple_stone.gdshader")
		_stone.set_shader_parameter("rock_albedo",preload("res://textures/island/rock_diff.jpg"))
		_stone.set_shader_parameter("rock_normal",preload("res://textures/island/rock_nor_gl.jpg"))
		_stone.set_shader_parameter("noise_map",_noise_picture())
		_stone.set_shader_parameter("sand_albedo",preload("res://textures/island/sand_diff.jpg"))
	return _stone

func floor_at(point: Vector2) -> float: return float(island.call("surface_height",point))

## Built in pieces, a frame apart, so arriving never stalls the game.
func build() -> void:
	name = "BuriedTemple";add_to_group("buried_temple")
	island = get_parent() as Node3D
	player = get_tree().get_first_node_in_group("player") as Node3D
	var level := floor_at(Vector2(0,9))
	stone().set_shader_parameter("ground",island.global_position.y+level)
	var tower := Node3D.new();tower.name = "Tower";tower.position.y = level-SAND;tower.scale = Vector3.ONE*SCALE;add_child(tower)
	for far in 2:
		var scene := (load("res://models/temple/buried_temple%s.glb"%("_far" if far==1 else "")) as PackedScene).instantiate()
		var source := scene.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		var mesh := MeshInstance3D.new();mesh.name = "TowerFar" if far==1 else "TowerNear"
		var source_mesh := source.mesh;mesh.mesh = source_mesh;mesh.material_override = stone();scene.free()
		if far==1: mesh.visibility_range_begin = 75.0
		else: mesh.visibility_range_end = 75.0
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tower.add_child(mesh)
		if far==1:
			# The light copy throws the shadow for both, at a third of the cost.
			var shade := MeshInstance3D.new();shade.name = "TowerShadow";shade.mesh = source_mesh;shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY;tower.add_child(shade)
		await get_tree().process_frame
		if not is_inside_tree(): return
	_solids(tower)
	_walls()
	await get_tree().process_frame
	if not is_inside_tree(): return
	for index in LAMPS.size(): _lamp(index)
	var hangs := []
	var rng := RandomNumberGenerator.new();rng.seed = 90125
	for index in 46:       # from the eaves of the tower
		var side := index%4;var along := rng.randf_range(-6.6,6.6)
		var out: Vector2 = [Vector2(along,7.15),Vector2(7.15,along),Vector2(along,-7.15),Vector2(-7.15,along)][side]
		if side==0 and absf(along)<5.2: continue
		hangs.append([Vector3(out.x,level+3.0+rng.randf_range(-.1,.1),out.y),rng.randf_range(.7,2.5)])
	for index in 20:       # from the porch roof
		hangs.append([Vector3(rng.randf_range(-5.4,5.4),level+5.1,rng.randf_range(11.8,12.3)),rng.randf_range(.5,2.0)])
	for index in 14:       # curtain over the gate
		hangs.append([Vector3(rng.randf_range(-1.6,1.6),floor_at(Vector2(0,WALL))+3.05,WALL+rng.randf_range(-.4,.4)),rng.randf_range(.5,1.3)])
	preload("res://scripts/hanging_vines.gd").hang(self,hangs,"TempleVines")
	if done("story:temple_light"): _age = 99.0

func _solid(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new();body.position = at;body.set_meta("surface","stone");parent.add_child(body)
	var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size = size;shape.shape = box;body.add_child(shape)

func _solids(tower: Node3D) -> void:
	# In model metres: walls, five steps for the thirteen storeys, porch pieces.
	_solid(tower,Vector3(0,4.7,0),Vector3(11.4,9.6,11.4))
	for step in 5: _solid(tower,Vector3(0,10.4+step*2.0,0),Vector3.ONE*Vector3(10.2-step*1.45,2.0,10.2-step*1.45))
	_solid(tower,Vector3(0,21.0,0),Vector3(3.2,3.4,3.2))
	for x in [-3.0,-1.1,1.1,3.0]:
		for z in [7.4,9.6,11.8]: _solid(tower,Vector3(x,8.8,z),Vector3(.56,3.8,.56))
	_solid(tower,Vector3(0,11.38,8.3),Vector3(8.6,.4,2.8))
	_solid(tower,Vector3(-2.5,11.3,11.0),Vector3(3.6,.4,2.3))

func _walls() -> void:
	# A square court wall, half buried and broken, with a pillared gate south.
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new();rng.seed = 1010
	var block := BoxMesh.new();var body := StaticBody3D.new();body.name = "CourtWall";body.set_meta("surface","stone");add_child(body)
	for side in 4:
		var turn := Basis(Vector3.UP,side*PI*.5)
		for index in 16:
			var along := (index-7.5)*WALL*2.0/16.0
			if side==0 and absf(along)<2.6: continue
			var place := turn*Vector3(along,0,WALL)
			var ground := floor_at(Vector2(place.x,place.z))
			var tall := 2.9+rng.randf_range(-.25,.35)
			for course in 5:
				if course==4 and rng.randf()<.35: break
				block.size = Vector3(WALL*2.0/16.0-.05-rng.randf()*.05,.675,1.05-course*.05-rng.randf()*.07)
				var lean := turn*Basis(Vector3.FORWARD,rng.randf_range(-.02,.02))
				st.append_from(block,0,Transform3D(lean,place+Vector3(0,ground-.55+course*.72,0)))
			var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size = Vector3(WALL*2.0/16.0,tall+1.6,1.0);shape.shape = box
			shape.transform = Transform3D(turn,place+Vector3(0,ground+tall*.5-.8,0));body.add_child(shape)
	var ground := floor_at(Vector2(0,WALL))
	for x in [-2.1,2.1]:
		for part in [[Vector3(1.15,1.2,1.4),.2],[Vector3(.85,2.2,1.1),1.7],[Vector3(1.3,.4,1.5),2.9]]:
			block.size = part[0];st.append_from(block,0,Transform3D(Basis.IDENTITY,Vector3(x,ground+part[1],WALL)))
		var shape := CollisionShape3D.new();var box := BoxShape3D.new();box.size = Vector3(1.15,3.6,1.4);shape.shape = box;shape.position = Vector3(x,ground+1.4,WALL);body.add_child(shape)
	block.size = Vector3(5.9,.55,1.35);st.append_from(block,0,Transform3D(Basis(Vector3.FORWARD,.02),Vector3(0,ground+3.35,WALL)))
	block.size = Vector3(4.2,.45,1.1);st.append_from(block,0,Transform3D(Basis(Vector3.FORWARD,-.01),Vector3(.1,ground+3.85,WALL)))
	var lintel := CollisionShape3D.new();var beam := BoxShape3D.new();beam.size = Vector3(5.9,1.0,1.35);lintel.shape = beam;lintel.position = Vector3(0,ground+3.6,WALL);body.add_child(lintel)
	var made := MeshInstance3D.new();made.name = "CourtWallStone";made.mesh = st.commit();made.material_override = plain_stone();made.visibility_range_end = 260.0;add_child(made)
	if done("temple:gate"): return
	gate = Gate.new();gate.name = "RootGate";gate.temple = self;gate.set_meta("lens","Root Gate");gate.add_to_group("story_glint")
	var stop := CollisionShape3D.new();var slab := BoxShape3D.new();slab.size = Vector3(3.2,3.2,.7);stop.shape = slab;stop.position.y = 1.5
	gate.add_child(stop);gate.position = Vector3(0,ground,WALL);add_child(gate)
	var bark := preload("res://scripts/tree_species_visual.gd")
	for index in 15:
		var tube := SurfaceTool.new();tube.begin(Mesh.PRIMITIVE_TRIANGLES)
		var from := rng.randf_range(-1.6,1.6);var to := rng.randf_range(-1.6,1.6);var z := rng.randf_range(-.3,.3)
		bark._tube(tube,[Vector3(from,3.1,z),Vector3(lerpf(from,to,.4)+rng.randf_range(-.4,.4),2.0,z+rng.randf_range(-.2,.2)),Vector3(lerpf(from,to,.7)+rng.randf_range(-.4,.4),.9,z+rng.randf_range(-.2,.2)),Vector3(to,-.2,z)],[.05,.08,.10,.13],7,Color.WHITE*rng.randf_range(.8,1.05))
		tube.generate_normals();tube.generate_tangents()
		var root := MeshInstance3D.new();root.mesh = tube.commit();root.material_override = bark._bark_material("Root");root.set_meta("x",(from+to)*.5);gate.add_child(root);gate.roots.append(root)

func plain_stone() -> ShaderMaterial:
	var plain := stone().duplicate() as ShaderMaterial;plain.set_shader_parameter("baked_ao",0.0);return plain

func _lamp(index: int) -> void:
	var at: Vector2 = LAMPS[index]
	var lamp := Lamp.new();lamp.name = "Lamp%d"%index;lamp.temple = self;lamp.index = index
	lamp.position = Vector3(at.x,floor_at(at),at.y);lamp.set_meta("lens","Temple Lamp");lamp.add_to_group("temple_lamp");lamp.add_to_group("story_glint")
	var shape := CollisionShape3D.new();var pole := CylinderShape3D.new();pole.radius = .42;pole.height = 1.7;shape.shape = pole;shape.position.y = .75;lamp.add_child(shape)
	# Post, lotus and bowl turned as one piece.
	var st := SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_smooth_group(-1)
	var line := [Vector2(.40,-.4),Vector2(.40,.10),Vector2(.33,.16),Vector2(.33,.26),Vector2(.20,.34),Vector2(.17,.62),Vector2(.23,.70),Vector2(.16,.78),Vector2(.15,1.02),Vector2(.24,1.10),Vector2(.36,1.20),Vector2(.40,1.32),Vector2(.35,1.32),Vector2(.30,1.24),Vector2(0,1.22)]
	for row in line.size()-1:
		for side in 12:
			var pts := []
			for corner in [[row,side],[row+1,side],[row+1,side+1],[row,side+1]]:
				var a: float = TAU*corner[1]/12.0;pts.append(Vector3(cos(a)*line[corner[0]].x,line[corner[0]].y,sin(a)*line[corner[0]].x))
			for k in [0,1,2,0,2,3]: st.add_vertex(pts[k])
	st.generate_normals()
	var post := MeshInstance3D.new();post.name = "Post";post.mesh = st.commit();post.material_override = plain_stone();lamp.add_child(post)
	add_child(lamp);lamps.append(lamp)
	if done("temple:lamp%d"%index): lamp.light();return
	if done("temple:clear%d"%index): return
	if index==2:
		lamp.cover = "Axe"
		var tangle := Node3D.new();lamp.add_child(tangle);lamp.hidden_by = tangle
		var hangs := []
		for vine in 26: hangs.append([Vector3(cos(vine*2.4)*.36,1.45-fmod(vine*.13,.3),sin(vine*2.4)*.36),1.35])
		preload("res://scripts/hanging_vines.gd").hang(tangle,hangs,"Creepers")
	elif index==3:
		lamp.cover = "Shovel"
		var heap := MeshInstance3D.new();var mound := SphereMesh.new();mound.radius = 1.0;mound.height = 1.9;mound.radial_segments = 24;mound.rings = 10
		heap.mesh = mound;heap.material_override = sand();heap.position.y = .10;heap.scale = Vector3(1,.95,1);lamp.add_child(heap);lamp.hidden_by = heap

func sand() -> StandardMaterial3D:
	var grains := StandardMaterial3D.new();grains.albedo_texture = preload("res://textures/island/sand_diff.jpg");grains.normal_enabled = true;grains.normal_texture = preload("res://textures/island/sand_nor_gl.jpg")
	grains.uv1_triplanar = true;grains.uv1_world_triplanar = true;grains.uv1_scale = Vector3.ONE*.33;grains.roughness = .95;return grains

# ------------------------------------------------------------------ the light
func lamp_lit() -> void:
	var left := lamps.filter(func(lamp: Lamp) -> bool: return not lamp.burning).size()
	if left>0: player.call("_hud_toast","%d LAMP%s LEFT"%[left,"" if left==1 else "S"]);return
	appear()

func light_point() -> Vector3: return to_global(Vector3(0,floor_at(Vector2(0,9.0))+1.75,8.4))

func appear() -> void:
	if done("story:temple_light") or _age>=0.0: return
	_age = 0.0
	_light = preload("res://scripts/holy_light.gd").new();add_child(_light);_light.global_position = light_point()
	var cinema := player.get_node_or_null("Cinematics")
	if cinema!=null: cinema.play("TEMPLE LIGHT",[{"on":"light","from":Vector3(2.6,.2,8.5),"to":Vector3(.6,.0,5.2),"look":.2,"time":7.0}],_light)
	var hud := player.get_node_or_null("CanvasLayer/CombatHUD")
	if hud!=null:
		for line in preload("res://scripts/story_radio.gd").TEMPLE: hud.say(line[0],line[1])

func _process(delta: float) -> void:
	if _age<0.0 or _age>90.0: return
	_age += delta
	if _age>4.0 and not done("story:temple_light"):
		Stats.change_health(100.0);Stats.eat(100.0);Stats.drink(100.0)
		var suit := player.get_node_or_null("ExoSuit")
		if suit!=null: suit.energy = 100.0
		progress().events["light_ward"] = 1
		progress().record("story:temple_light")
		player.call("_hud_toast","THE LIGHT GOES WITH YOU · IT WILL LIFT YOU UP ONCE IN EVERY FIGHT",6.0)
		player.call("_queue_save")
	if _age>16.0 and is_instance_valid(_light): _light.fade_out();_age = 91.0
