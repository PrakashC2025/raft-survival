extends Node
## Ignition/mounting commit at hand contact, with no cost on interruption.
var player: CharacterBody3D
var pending: Dictionary = {}
func _ready() -> void:
	player=get_parent() as CharacterBody3D
	process_mode=Node.PROCESS_MODE_ALWAYS
## The suit's hot palm lights a fire at once: no stones, and rain does not matter.
func _suited() -> bool:return player.get_node("ExoSuit").armed()
func busy() -> bool:return not pending.is_empty()
func start(kind: String,target: Node3D=null) -> bool:
	var service:=player.get_node("SurvivalServices")
	if busy() or service._blocked() or service.is_modal() or service.busy():return false
	if player.is_swimming:player.call("_hud_toast","GET OUT OF THE WATER FIRST");return false
	if kind not in ["ignite_fire","snuff_fire","torch_light","torch_off","torch_mount","torch_kindle"]:return false
	# A mount spot is checked against its own reach; a wide wall's centre can sit further away.
	var reach:=4.2 if kind=="torch_mount" else 3.5
	if target!=null and (not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion() or player.global_position.distance_to(target.global_position)>reach):
		if is_instance_valid(target):player.call("_hud_toast","STEP A LITTLE CLOSER")
		return false
	if kind in ["ignite_fire","snuff_fire"] and (target==null or not (target.is_in_group("campfire") or target.is_in_group("wall_torch"))):return false
	if kind.begins_with("torch_") and (str(player.active_item) not in ["Torch","Burning Torch"] or not Inventory.has(str(player.active_item),1)):return false
	if kind=="torch_off" and not player.get_node("SurvivalProgression").is_held_lit():return false
	var mount: Dictionary={}
	if kind=="torch_mount":
		mount=player.call("_resolve_wall_torch")
		if not mount.get("valid",false):
			player.call("_hud_toast",str(mount.get("reason","AIM AT CLEAR SOLID TIMBER"))+" · TORCH KEPT IN HAND")
			return false
		# Lock to the wall, not the camera or the moving raft's world position.
		mount.local_transform=mount.support.global_transform.affine_inverse()*mount.transform
		target=mount.support
	if kind=="ignite_fire":
		if not _suited() and not Inventory.has("Stone",2):player.call("_hud_toast","LIGHT FIRE · NEED 2 STONES (REUSABLE)");return false
		if target==null or not target.has_method("exposed_to_rain"):return false
		if target.call("in_water"):player.call("_hud_toast",preload("res://scripts/fire_place.gd").ON_WATER);return false
		if not _suited() and target.call("exposed_to_rain"):player.call("_hud_toast","FIRE IS WET · SHELTER IT FIRST");return false
		if float(target.get("fuel"))<=0 and not Inventory.has("Wood",1):player.call("_hud_toast","LIGHT FIRE · NEED 1 WOOD FOR FUEL");return false
	if kind=="torch_kindle":
		var progress:=player.get_node("SurvivalProgression")
		if not progress.is_held_lit() or not progress.kindle_target_ready(target):player.call("_hud_toast","AIM AT AN UNLIT BONFIRE, COOKING FIRE OR WALL TORCH");return false
		if target.is_in_group("campfire") and float(target.get("fuel"))<=0 and not Inventory.has("Wood",1):player.call("_hud_toast","LIGHT FIRE · NEED 1 WOOD FOR FUEL");return false
	if kind=="torch_light" and not player.get_node("SurvivalProgression").fire_source_ready(target):player.call("_hud_toast","AIM AT A LIT TORCH, BONFIRE OR COOKING SETUP");return false
	var seconds:=(.9 if _suited() else 2.2) if kind=="ignite_fire" else (1.6 if kind=="torch_kindle" else (1.3 if kind in ["torch_light","torch_mount"] else 1.0))
	pending={"kind":kind,"target":target,"item":str(player.active_item),"elapsed":0.0,"seconds":seconds,"committed":false,
		"damage":Stats.damage_revision,"start":player.global_position,"raft":player.call("_get_raft_node")}
	if not mount.is_empty(): pending.mount=mount
	var raft:=pending.raft as Node3D
	if raft!=null and player.global_position.distance_to(raft.global_position)>15:pending.raft=null;raft=null
	if raft!=null:pending.start=raft.to_local(player.global_position)
	if kind=="ignite_fire" and _suited():player.get_node("SuitPowers").raise_palm(seconds)
	player.call("play_action",kind,seconds,target.global_position if is_instance_valid(target) else player.global_position)
	return true
func cancel() -> void:
	if not busy():return
	var action:=player.get_node("SurvivalAction")
	if action.kind==pending.kind:action.stop()
	pending.clear()
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:cancel()
func _process(delta: float) -> void:
	if not busy():return
	var action:=player.get_node("SurvivalAction")
	var service:=player.get_node("SurvivalServices")
	if service._blocked() or service.is_modal() or Stats.damage_revision!=pending.damage or player.is_swimming:
		if Stats.damage_revision!=pending.damage:player.call("_hud_toast","INTERRUPTED · YOU WERE HIT · TRY AGAIN")
		cancel();return
	if not pending.committed:
		var raft:=pending.raft as Node3D
		var at: Vector3=raft.to_local(player.global_position) if is_instance_valid(raft) else player.global_position
		if at.distance_squared_to(pending.start)>1:player.call("_hud_toast","STOPPED · STAND STILL WHILE YOU DO THIS");cancel();return
		if str(player.active_item)!=pending.item or action.kind!=pending.kind:
			cancel();return
		var target: Variant=pending.target
		if target!=null and (not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_inside_tree() or player.global_position.distance_to(target.global_position)>(4.2 if pending.kind=="torch_mount" else 3.5)):
			cancel();return
		if pending.kind in ["ignite_fire","torch_light","torch_kindle"] and (target==null or (target.call("exposed_to_rain") and not (pending.kind=="ignite_fire" and _suited()))):
			cancel();return
	pending.elapsed+=delta
	if not pending.committed and pending.elapsed>=pending.seconds*.70:
		if not _commit():cancel();return
		pending.committed=true
		player.call("_queue_save")
	if pending.elapsed>=pending.seconds:pending.clear()
func _commit() -> bool:
	var target:=pending.target as Node3D
	var progress:=player.get_node("SurvivalProgression")
	match str(pending.kind):
		"ignite_fire":
			if target==null or target.call("in_water") or (not _suited() and (not Inventory.has("Stone",2) or target.call("exposed_to_rain"))):return false
			if float(target.get("fuel"))<=0:
				if not Inventory.try_exchange({"Wood":1},{}):return false
				target.set("fuel",90.0)
			target.set("burning",true)
			if _suited():
				if target.has_method("light_up"):target.call("light_up")
				player.get_node("SuitPowers").spark(target.global_position+Vector3.UP*.2)
			if target.is_in_group("wall_torch"):
				target.set("end_time",preload("res://scripts/torch_cycle.gd").next_dawn(player))
				target.set("fuel",preload("res://scripts/torch_cycle.gd").seconds_left(player,target.end_time))
			player.call("_hud_toast","FIRE LIT WITH YOUR SUIT" if _suited() else "FIRE LIT · STONES KEPT")
		"torch_kindle":
			# A burning stick lights the fire it is held to, like real kindling: no stones.
			if target==null or not progress.is_held_lit() or not progress.kindle_target_ready(target):return false
			if target.is_in_group("wall_torch"):
				target.set("end_time",preload("res://scripts/torch_cycle.gd").next_dawn(player))
				target.set("fuel",preload("res://scripts/torch_cycle.gd").seconds_left(player,target.end_time))
				target.set("burning",true)
				if target.has_method("_update_flame"):target.call("_update_flame")
				player.call("_hud_toast","WALL TORCH LIT · LASTS UNTIL DAWN")
			else:
				if float(target.get("fuel"))<=0:
					if not Inventory.try_exchange({"Wood":1},{}):return false
					target.set("fuel",90.0)
				target.set("burning",true)
				player.call("_hud_toast","FIRE LIT FROM YOUR TORCH")
		"snuff_fire":
			if target==null:return false
			target.call("extinguish");player.call("_hud_toast","FIRE OFF · UNUSED FUEL SAVED")
		"torch_light":
			if not progress.fire_source_ready(target) or not Inventory.try_exchange({"Torch":1},{"Burning Torch":1}):return false
			progress.legacy_torch=false;progress.torch_end_time=preload("res://scripts/torch_cycle.gd").next_dawn(player)
			progress.torch_fuel=preload("res://scripts/torch_cycle.gd").seconds_left(player,progress.torch_end_time)
			player.get_node("SurvivalServices").equip_owned("Burning Torch")
			player.call("_hud_toast","TORCH LIT · LASTS UNTIL DAWN")
		"torch_off":
			progress.extinguish_torch();player.get_node("SurvivalServices").equip_owned("Torch")
			player.call("_hud_toast","TORCH PUT OUT")
		"torch_mount":
			if not player.call("mount_held_torch",pending.get("mount",{})):
				player.call("_hud_toast","MOUNTING SPACE BLOCKED · TORCH KEPT IN HAND")
				return false
	progress.sync_torch_effects()
	return true
