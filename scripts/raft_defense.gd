extends Node
## Shark raids on the raft. While the survivor is aboard or close by, one shark
## occasionally circles (a warning), then bites an outer deck foundation up to
## three times. Bites leave visible tooth marks and slow sailing until the
## foundation is patched: select Wood (or a Repair Kit), aim at the bitten
## foundation and press USE. A spear stab or arrow drives the shark away.
## Foundations are never destroyed, so supports, sockets and saves stay intact.
const CONTACT := preload("res://scripts/contact_audio.gd")
const MAX_DAMAGE := 3
const FIRST_ATTACK := 600.0
const REPAIR_SECONDS := 2.4
const SPEED_LOSS_PER_BITE := 0.06
const MIN_CONDITION := 0.55
const NEAR_RAFT := 26.0
const BITE_OFFSET := 1.85
const MARKS := "SharkBiteMarks"
var player: CharacterBody3D
var next_attack := FIRST_ATTACK
var attacker: Node3D
var target: Node3D
var target_edge := Vector3.BACK
var pending: Dictionary = {}
var attacks := 0
var repelled := 0
var _restored := false
var _dark: StandardMaterial3D
var _raw: StandardMaterial3D

func _ready() -> void:
	player = get_parent() as CharacterBody3D
	call_deferred("_restore")

func _restore() -> void:
	while is_inside_tree() and is_instance_valid(player) and not player.restoration_complete:await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(player):return
	restore_state(Inventory.loaded_meta.get("raft_defense",{}))
	_restored = true
	refresh_condition()

# ------------------------------------------------------------------ raft data
func raft() -> Node3D:
	return player.call("_get_raft_node") as Node3D

## Accepts any Variant so a freed piece can be tested without a type error.
func is_foundation(node: Variant) -> bool:
	return is_instance_valid(node) and node is Node3D and not node.is_queued_for_deletion() \
		and str(player.call("_piece_name_from_node",node))=="Foundation"

## Deck-level foundations; upper floors sit out of a shark's reach.
func deck_foundations() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var home := raft()
	if home == null:return out
	var container := home.get_node_or_null("BuiltPieces")
	if container == null:return out
	for piece in container.get_children():
		if is_foundation(piece) and piece != player.get("_editing") and absf((piece as Node3D).position.y)<0.8:
			out.append(piece as Node3D)
	return out

func damage_of(piece: Variant) -> int:
	if not is_instance_valid(piece):return 0
	return clampi(int(piece.get_meta("shark_damage",0)),0,MAX_DAMAGE)

func total_damage() -> int:
	var total := 0
	for piece in deck_foundations():total += damage_of(piece)
	return total

func condition() -> float:
	return clampf(1.0-SPEED_LOSS_PER_BITE*float(total_damage()),MIN_CONDITION,1.0)

func refresh_condition() -> void:
	var home := get_tree().get_first_node_in_group("raft")
	if home != null and "hull_condition" in home:home.set("hull_condition",condition())

## Raft-local outward axis for a foundation: the side facing open water.
func _outward_edge(piece: Node3D) -> Vector3:
	var local := Vector3(piece.position.x,0,piece.position.z)
	if local.length_squared()<0.04:return Vector3.BACK
	return Vector3(signf(local.x),0,0) if absf(local.x)>absf(local.z) else Vector3(0,0,signf(local.z))

func bite_point() -> Vector3:
	var home := raft()
	if not is_instance_valid(target) or home == null or not target.is_inside_tree():return Vector3.INF
	var at := home.global_transform*(target.position+target_edge*BITE_OFFSET)
	var sea := get_tree().get_first_node_in_group("ocean")
	at.y = float(sea.call("get_height",at)) if sea != null else 0.0
	return at

func _choose_target() -> bool:
	var best: Node3D = null
	var best_score := -1.0
	for piece in deck_foundations():
		if damage_of(piece)>=MAX_DAMAGE:continue
		var flat := Vector2(piece.position.x,piece.position.z).length()+randf()*0.6
		if flat>best_score:best_score = flat;best = piece
	if best == null:return false
	target = best
	target_edge = _outward_edge(best)
	return true

# ---------------------------------------------------------------- attack flow
func busy() -> bool:return not pending.is_empty()

func _blocked() -> bool:
	if not _restored or not is_instance_valid(player) or not player.restoration_complete:return true
	if Stats.health<=0 or GameSettings.is_open or get_tree().paused:return true
	if get_tree().get_first_node_in_group("titan")!=null:return true      # one fight at a time
	var hud := player.get_node_or_null("CanvasLayer/SurvivalHUD")
	return hud != null and bool(hud.call("gameplay_input_blocked"))

func eligible() -> bool:
	var home := raft()
	if home == null or player.is_swimming:return false
	var sailing := get_tree().get_first_node_in_group("raft")
	if sailing != null and sailing.has_method("has_active_course") and bool(sailing.call("has_active_course")):return false
	var offset := player.global_position-home.global_position
	return Vector2(offset.x,offset.z).length()<=NEAR_RAFT and not deck_foundations().is_empty()

func _pick_shark() -> Node3D:
	var home := raft()
	var spawner := get_tree().current_scene.get_node_or_null("SharkSpawner") if get_tree().current_scene != null else null
	if spawner == null or home == null:return null
	var best: Node3D = null
	var best_distance := INF
	for shark in spawner.get_children():
		if not shark is Node3D or shark.is_queued_for_deletion() or not shark.has_method("begin_raft_attack"):continue
		if float(shark.get("_encounter"))>0.0 or float(shark.get("health"))<=0.0:continue
		var distance := (shark as Node3D).global_position.distance_squared_to(home.global_position)
		if distance<best_distance:best_distance = distance;best = shark
	return best

func start_attack() -> bool:
	if is_instance_valid(attacker) or not eligible() or not _choose_target():return false
	var shark := _pick_shark()
	if shark == null or not bool(shark.call("begin_raft_attack",self)):
		target = null
		return false
	attacker = shark
	attacks += 1
	player.call("_hud_toast","SHARK HEADING FOR THE RAFT · STAND AT THE EDGE WITH A SPEAR",4.5)
	return true

func raft_bitten(shark: Node3D) -> void:
	if shark != attacker:return
	if (not is_foundation(target) or damage_of(target)>=MAX_DAMAGE) and not _choose_target():
		attack_finished(shark,"done")
		return
	var level := mini(MAX_DAMAGE,damage_of(target)+1)
	set_damage(target,level,target_edge)
	var at := bite_point()
	player.call("play_world_sfx",CONTACT.pick("wood"),-1.0,at)
	refresh_condition()
	var percent := roundi(condition()*100.0)
	if level>=MAX_DAMAGE:
		player.call("_hud_toast","FOUNDATION BROKEN · RAFT AT %d%% SPEED · PATCH IT WITH WOOD"%percent,4.0)
		if not _choose_target():attack_finished(shark,"done");shark.call("end_raft_attack")
	else:
		player.call("_hud_toast","SHARK BIT THE RAFT · DAMAGE %d/3 · STRIKE IT WITH A SPEAR"%level,3.5)
	player.call("_queue_save")

func attack_finished(shark: Node, reason: String) -> void:
	if shark != attacker:return
	attacker = null
	target = null
	if reason=="repelled":
		repelled += 1
		next_attack = randf_range(700.0,1000.0)
		player.call("_hud_toast","SHARK DRIVEN OFF · IT WILL STAY AWAY FOR A WHILE",3.5)
	else:
		next_attack = randf_range(600.0,900.0)
		if reason=="done" and total_damage()>0:
			player.call("_hud_toast","THE SHARK SWAM OFF · PATCH THE BITES WITH WOOD TO SAIL AT FULL SPEED",4.0)
	player.call("_queue_save")

func _process(delta: float) -> void:
	advance_repair(delta)
	if _blocked():return
	if is_instance_valid(attacker):return
	attacker = null
	if not eligible():return
	next_attack = maxf(0.0,next_attack-minf(delta,.5))
	if next_attack<=0.0 and not start_attack():next_attack = 30.0

# ------------------------------------------------------------------- repairs
func repair_cost(piece: Variant) -> Dictionary:
	var level := damage_of(piece)
	if level<=0:return {}
	return {"Wood":6,"Rope":1} if level>=MAX_DAMAGE else {"Wood":2*level}

func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for item in cost:parts.append("%d %s"%[int(cost[item]),str(item).to_upper()])
	return " + ".join(parts)

func aimed_repair() -> Node3D:
	if not _restored or player.is_swimming or str(player.active_item) not in ["Wood","Repair Kit"]:return null
	if not player.aim_valid or not is_instance_valid(player.aim_collider) or player.aim_distance>player.PICKUP_RANGE:return null
	var node: Node = player.aim_collider
	for unused in 3:
		if node == null:break
		if is_foundation(node) and damage_of(node)>0:return node as Node3D
		node = node.get_parent()
	return null

func caption() -> String:
	var piece := aimed_repair()
	return "REPAIR RAFT" if piece != null else ""

func start_repair(piece: Node3D) -> bool:
	if piece == null or busy() or _blocked():return false
	var services := player.get_node("SurvivalServices")
	if services.busy() or player.get_node("OceanSalvage").busy():return false
	var cost := repair_cost(piece)
	if cost.is_empty():return false
	if not Inventory.has_cost(cost):
		player.call("_hud_toast","NEED %s TO PATCH THE SHARK BITES"%cost_text(cost),3.5)
		return false
	player.rope_system._force_cancel()
	player.get_node("SurvivalEquipment").cancel_draw()
	GameSettings.release_gameplay_input()
	pending = {"piece":piece,"age":0.0,"damage":Stats.damage_revision,"at":player.global_position}
	player.call("play_action","build",REPAIR_SECONDS,piece.global_position+Vector3.UP*.15)
	return true

func cancel_repair() -> void:
	if pending.is_empty():return
	pending.clear()
	if is_instance_valid(player):
		player.get_node("SurvivalAction").stop()
		player.call("_hud_toast","REPAIR STOPPED · NO WOOD USED")

func advance_repair(delta: float) -> void:
	if pending.is_empty():return
	var piece: Variant = pending.piece
	if _blocked() or not is_foundation(piece) or damage_of(piece)<=0 or Stats.damage_revision!=int(pending.damage) \
			or player.global_position.distance_squared_to(pending.at)>1.44 or player.is_swimming:
		cancel_repair()
		return
	pending.age = float(pending.age)+maxf(0.0,delta)
	if float(pending.age)<REPAIR_SECONDS:return
	var cost := repair_cost(piece)
	pending.clear()
	player.get_node("SurvivalAction").stop()
	if not Inventory.try_exchange(cost,{}):
		player.call("_hud_toast","NEED %s TO PATCH THE SHARK BITES"%cost_text(cost),3.5)
		return
	set_damage(piece as Node3D,0,Vector3.ZERO)
	refresh_condition()
	player.get_node("SurvivalProgression").call("record","raft_patched")
	var left := total_damage()
	player.call("_hud_toast","RAFT PATCHED · FULL SAILING SPEED" if left==0 else "FOUNDATION PATCHED · %d MORE BITE%s TO FIX"%[left,"" if left==1 else "S"],3.0)
	player.call("_queue_save")

# ------------------------------------------------------------------- visuals
func set_damage(piece: Node3D, level: int, edge: Vector3) -> void:
	if not is_instance_valid(piece):return
	level = clampi(level,0,MAX_DAMAGE)
	var old := piece.get_node_or_null(MARKS)
	if old != null:
		piece.remove_child(old)
		old.queue_free()
	if level<=0:
		piece.remove_meta("shark_damage")
		piece.remove_meta("shark_edge")
		return
	if edge.length_squared()<0.5:edge = piece.get_meta("shark_edge",Vector3.BACK)
	edge = Vector3(signf(edge.x),0,0) if absf(edge.x)>absf(edge.z) else Vector3(0,0,signf(edge.z) if edge.z!=0.0 else 1.0)
	piece.set_meta("shark_damage",level)
	piece.set_meta("shark_edge",edge)
	_build_marks(piece,level,edge)

func _materials() -> void:
	if _dark != null:return
	_dark = StandardMaterial3D.new()
	_dark.albedo_color = Color(.11,.075,.045)
	_dark.roughness = .95
	_raw = StandardMaterial3D.new()
	_raw.albedo_color = Color(.78,.60,.38)
	_raw.roughness = .9

func _build_marks(piece: Node3D, level: int, edge: Vector3) -> void:
	_materials()
	var marks := Node3D.new()
	marks.name = MARKS
	# The edge is stored raft-locally; turn it into this foundation's frame.
	var local_edge := (piece.transform.basis.inverse()*edge).normalized()
	var side := Vector3(local_edge.z,0,-local_edge.x) # right-handed: side x up = edge
	marks.transform = Transform3D(Basis(side,Vector3.UP,local_edge),Vector3.ZERO)
	piece.add_child(marks)
	var bites := [[-.55,.10],[.42,-.05],[-.10,.04],[.78,.08],[-.82,-.02],[.15,-.07]]
	for index in mini(bites.size(),level*2):
		var lateral: float = bites[index][0]
		var tilt: float = bites[index][1]
		_shard(marks,Vector3(lateral,-.02,.93),Vector3(.20,.24,.22),_dark,Vector3(tilt,.6,0))
		_shard(marks,Vector3(lateral+.07,.10,.99),Vector3(.05,.10,.13),_raw,Vector3(.4,.2,tilt))
	if level>=MAX_DAMAGE:
		# A torn-out plank end leaves a dark gap at the deck edge.
		_shard(marks,Vector3(.05,.02,.78),Vector3(.52,.27,.46),_dark,Vector3.ZERO)
		for x in [-.22,.0,.24]:
			_shard(marks,Vector3(x,.13,.56),Vector3(.06,.05,.20),_raw,Vector3(.5,x,0))

func _shard(parent: Node3D, at: Vector3, size: Vector3, material: Material, turn: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	mesh.rotation = turn
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)

# ----------------------------------------------------------------- save data
## Built-piece record fields for a damaged foundation ({} when intact).
func piece_record(piece: Node) -> Dictionary:
	var level := damage_of(piece)
	if level<=0:return {}
	var edge: Vector3 = piece.get_meta("shark_edge",Vector3.BACK)
	return {"dmg":level,"edge":[edge.x,edge.z]}

func restore_piece(piece: Node3D, entry: Dictionary) -> void:
	var level: Variant = entry.get("dmg",0)
	if not (level is int or level is float) or not is_finite(float(level)):return
	var edge := Vector3.BACK
	var saved: Variant = entry.get("edge",[])
	if saved is Array and saved.size()==2 and (saved[0] is int or saved[0] is float) and (saved[1] is int or saved[1] is float) \
			and is_finite(float(saved[0])) and is_finite(float(saved[1])):
		edge = Vector3(float(saved[0]),0,float(saved[1]))
	set_damage(piece,clampi(int(level),0,MAX_DAMAGE),edge)

func save_state() -> Dictionary:
	if not _restored:
		var loaded: Variant = Inventory.loaded_meta.get("raft_defense",{})
		return loaded.duplicate(true) if loaded is Dictionary else {}
	return {"next_attack":next_attack,"attacks":attacks,"repelled":repelled}

static func _number(value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	return clampf(float(value),minimum,maximum) if (value is int or value is float) and is_finite(float(value)) else fallback

func restore_state(data: Variant) -> void:
	next_attack = FIRST_ATTACK;attacks = 0;repelled = 0
	if not data is Dictionary:return
	next_attack = _number(data.get("next_attack"),FIRST_ATTACK,0.0,1000.0)
	attacks = int(_number(data.get("attacks"),0,0,1000000))
	repelled = int(_number(data.get("repelled"),0,0,1000000))

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:cancel_repair()
