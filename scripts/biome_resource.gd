extends StaticBody3D
const LOG:=preload("res://scripts/tree_log.gd")
const SPLIT:=preload("res://scripts/wood_split.gd")
const CONTACT_AUDIO:=preload("res://scripts/contact_audio.gd")
## Finite deposits and regrowing winter trees with stable saved IDs.
var required_tool := "Pickaxe"
var health := 4
var resource_id := ""
var rewards := {"Stone":4,"Metal":2}
var visual: Node3D
var _cooldown := 0.0
var regrow_wait := 360.0
var growth := 1.0
var _fall: Node
var fruit := ""                 # what hangs on it (see fruit_crown.gd)
var climb := {}                 # radius, fork and top in metres, if it can be climbed
var _wounds := 0.0
var _holes := []                 # [[height, damage], ...] from bullets and plasma
var _break_at := -1.0
var _blade_at := -1.0            # where a sword went through the trunk
var tree_height := 4.6          # metres, for the fall
var leaf_tint := Color(.20,.36,.14)

func _ready() -> void:
	add_to_group("biome_resource")
	var saved: Dictionary = Inventory.loaded_meta.get("biome_resources",{})
	health=clampi(int(saved.get(resource_id,4)),0,4)
	if health==0:hide();collision_layer=0
	if required_tool=="Axe":
		var forest:Dictionary=Inventory.loaded_meta.get("biome_tree_growth",{}).get(resource_id,{})
		regrow_wait=clampf(float(forest.get("wait",360)),0,360)
		growth=clampf(float(forest.get("growth",0.0 if health==0 else 1.0)),0,1)
		if health>0 and growth<1:
			if visual!=null:visual.scale=Vector3.ONE*growth
			collision_layer=0
	set_process(false)

func climb_shape() -> Dictionary:return climb if health>0 and growth>=1 else {}
func _crown() -> Node3D:return visual.find_child("TreeFruit",true,false) as Node3D if is_instance_valid(visual) else null

func interaction_caption() -> String:
	return ("CHOP TREE" if required_tool=="Axe" else "MINE DEPOSIT")+" %d/4"%(4-health)

func interact_survival(actor: Node3D) -> void:
	if required_tool=="Axe" and SPLIT.chop_with(actor):return
	if actor.get("active_item")!=required_tool:
		if not actor.get_node("SurvivorMoves").take_tool(required_tool):actor.call("_hud_toast","EQUIP "+required_tool.to_upper());return
	actor.get_node("SurvivalTools").call("use")

func tool_hit(actor: Node3D,item: String) -> bool:
	if health<=0 or growth<1 or not SPLIT.cuts(item,required_tool) or not Inventory.has(item,1) or actor.global_position.distance_to(global_position)>4.5 \
		or Time.get_ticks_msec()<int(_cooldown):return false
	var tree:=required_tool=="Axe"
	var damage:int = SPLIT.CUTTERS[item] if tree else 1
	if health<=damage and not Inventory.can_store_rewards(rewards):
		actor.call("_hud_toast","BAG FULL - CLEAR SPACE TO COLLECT");return false
	if health<=damage and not Inventory.try_exchange({},rewards):return false
	_cooldown=float(Time.get_ticks_msec()+500)
	health=maxi(0,health-damage)
	actor.call("play_world_sfx",preload("res://audio/chop.ogg") if tree else CONTACT_AUDIO.pick("stone"),-9.0,global_position)
	if health==0:
		if tree:regrow_wait=360;growth=0
		for reward in rewards:Inventory.notify_pickup(reward,int(rewards[reward]))
		collision_layer=0
		if tree and is_instance_valid(visual):
			topple(global_position-actor.global_position)
		else:hide()
	elif is_instance_valid(visual):
		visual.position.x=.035
		create_tween().tween_property(visual,"position:x",0.0,.15)
	actor.call("_queue_save")
	return true

## Comes down away from the blow and stays there, whole, until somebody cuts it.
func topple(away: Vector3) -> void:
	_clear_stump()
	_break_at=_blade_at if _blade_at>0.0 else SPLIT.worst(_holes);_blade_at=-1.0;_holes.clear();SPLIT.clear_cracks(self)
	var player := get_tree().get_first_node_in_group("player")
	if player!=null and player.has_node("RobotDirector") and is_instance_valid(player.get_node("RobotDirector").effects):player.get_node("RobotDirector").effects.clear_marks(global_position,1.0,tree_height+1.0)
	if player!=null:player.call("play_world_sfx",CONTACT_AUDIO.pick("wood"),-4.0,global_position+Vector3.UP)
	# Roots and stump stay in the ground; what stood above the break falls.
	var fruits:=_crown();var copy:=_copy();get_parent().add_child(copy);copy.global_transform=visual.global_transform;visual.hide();preload("res://scripts/leaf_cut.gd").whole(visual)
	_fall=BREAK.snap(get_parent(),copy,global_position,tree_height,trunk_radius(),away,_break_at)
	if fruits!=null:_fruit=fruits.go_with(_fall.top)
	VINES.let_go(get_tree(),global_position,VINE_REACH,tree_height)
	_fall.connect("struck",_landed)
	_fall.connect("finished",_lie_down)

func _landed(speed: float, at: Vector3) -> void:
	if is_instance_valid(_fruit):_fruit.settle()
	var player := get_tree().get_first_node_in_group("player")
	if player==null:return
	player.call("play_world_sfx",CONTACT_AUDIO.pick_action("body_impact"),clampf(-10.0+speed*.9,-8.0,3.0),at)
	var director := player.get_node_or_null("RobotDirector")
	if director!=null:
		director.effects.dust(at,1.6)
		director.effects.surfaces.leaves(at+Vector3.UP*.4,26,leaf_tint,1.8)

func trunk_radius() -> float:return float(climb.get("radius",.16))

func _lie_down() -> void:
	if not is_instance_valid(_fall):return
	var down: Node3D=_fall.top
	var piece:=LOG.lie(down,tree_height-_fall.at_height,trunk_radius(),-1.0)
	if piece!=null:piece.root_at=global_position
	if piece!=null and is_instance_valid(_fruit):_fruit.reparent(piece)

const BREAK:=preload("res://scripts/tree_break.gd")
const VINES:=preload("res://scripts/hanging_vines.gd")
const VINE_REACH:=4.3
var _fruit: Node3D
func _clear_stump() -> void:
	if is_instance_valid(_fall):_fall.queue_free()
	_fall=null

func _copy() -> Node3D:
	var copy := visual.duplicate(0) as Node3D
	var hung := copy.find_child("TreeFruit",true,false)
	if hung!=null: hung.get_parent().remove_child(hung);hung.free()
	return copy

## Pulled out by a titan: hands over a copy of the tree and grows again later.
func uproot() -> Node3D:
	var copy:=_copy()
	health=0;regrow_wait=360;growth=0;collision_layer=0;hide()
	VINES.let_go(get_tree(),global_position,VINE_REACH,tree_height)
	return copy

func crown_point() -> Vector3:return global_position+Vector3.UP*tree_height*.8

func shake_tree(damage: float, from: Vector3, at: Vector3=Vector3.INF, kind: String="blow") -> bool:
	if required_tool!="Axe" or health<=0 or growth<1:return false
	if is_instance_valid(visual):
		visual.rotation.z=.02
		create_tween().tween_property(visual,"rotation:z",0.0,.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_wounds+=damage
	SPLIT.wound_tree(self,_holes,at,from,damage,kind,trunk_radius(),visual)
	if _wounds<130.0:return true
	_wounds=0.0;_blade_at=at.y-global_position.y if kind=="blade" and at.is_finite() else -1.0
	health=0;regrow_wait=360;growth=0;collision_layer=0
	var actor:=get_tree().get_first_node_in_group("player")
	preload("res://scripts/island_wild_plants.gd").give_or_drop(actor,rewards,global_position)
	actor.call("_queue_save")
	topple(global_position-from)
	return true

## Plasma, missiles and bullets on a stone deposit. A tree takes shake_tree.
func take_blast(amount: float, at: Vector3, from: Vector3, effects: Node) -> bool:
	if required_tool=="Axe" or health<=0: return false
	_wounds += amount
	if _wounds<34.0*health:
		if is_instance_valid(effects): effects.rubble().chip(at,(at-global_position-Vector3.UP*.5).normalized(),clampi(int(amount/9.0),1,8),2.0+amount*.03)
		return false
	_wounds = 0.0;health = 0;collision_layer = 0;hide()
	if is_instance_valid(effects): effects.rubble().shatter(global_position+Vector3.UP*.5,.85,from,2.6+minf(amount,130.0)*.022,20)
	var actor := get_tree().get_first_node_in_group("player")
	preload("res://scripts/island_wild_plants.gd").give_or_drop(actor,rewards,global_position)
	actor.call("_queue_save")
	return true

func tree_growth_state() -> Dictionary:return {"wait":regrow_wait,"growth":growth}

func advance_tree(seconds: float) -> void:
	if required_tool!="Axe" or (health>0 and growth>=1):return
	if health==0:
		regrow_wait=maxf(0,regrow_wait-seconds)
		if regrow_wait>0:return
	var actor:=get_tree().get_first_node_in_group("player") as Node3D
	if actor!=null and actor.global_position.distance_squared_to(global_position+Vector3.UP)<.8*.8:return
	# A planted crop owns this clearing until it is harvested/removed.
	for plot in get_tree().get_nodes_in_group("ground_plot"):
		if plot.is_queued_for_deletion() or not plot.has_plant():continue
		var distance_value:=Vector2(plot.global_position.x-global_position.x,plot.global_position.z-global_position.z).length()
		if distance_value<2.0:
			if health>0:health=0;growth=0;collision_layer=0;hide()
			return
	if health==0:
		if not LOG.clear_for(get_tree(),global_position):return
		_clear_stump()
		health=4;growth=.02;show()
		if visual!=null:visual.show();visual.rotation=Vector3.ZERO;visual.position=Vector3.ZERO
	growth=minf(1.0,growth+maxf(0,seconds)/30.0)
	if visual!=null:visual.scale=Vector3.ONE*growth
	if growth>=1:collision_layer=1;VINES.grow_back(get_tree(),global_position,VINE_REACH)
