extends CharacterBody3D

# ============================================================
# CONSTANTS
# ============================================================
const ROPE_VISUAL := preload("res://scripts/rope_launcher_visual.gd")
const SAND_FOOTPRINTS_SCRIPT := preload("res://scripts/sand_footprints.gd")
const SAND_SURFACE_SHADER: Shader = preload("res://shaders/sand_surface.gdshader")
const OBJECT_MATERIALS := preload("res://scripts/object_materials.gd")
const CONTACT_AUDIO := preload("res://scripts/contact_audio.gd")
const WALK_SPEED := 3.0
const SPRINT_SPEED := 5.0
## Ground feel: reach walking speed in about 0.13 s, stop in about 0.1 s.
const GROUND_ACCEL := 24.0
const GROUND_DECEL := 30.0
const AIR_ACCEL := 9.0
const GROUND_SPEED := {"sand": 0.9, "water": 0.78, "stone": 0.96}
# Measured Quaternius men's gait cycle strides, scaled for this near-1x model.
const SURVIVOR_WALK_STRIDE_M := 1.84
const SURVIVOR_WALK_CYCLE_SECONDS := 1.33
const SURVIVOR_RUN_STRIDE_M := 2.37
const SURVIVOR_RUN_CYCLE_SECONDS := 0.79
const SWIM_SPEED := 2.0
const SWIM_SPRINT_SPEED := 3.5
const JUMP_VELOCITY := 4.9 # about 0.67 m; a small increase from the 0.56 m jump
const WATER_JUMP_VELOCITY := 2.8
const GRAVITY := 18.0
const MOUSE_SENSITIVITY := 0.00225
# Max riser height the player can auto-step onto while walking (stairs/curbs).
# Must stay below wall height (2.5) so full walls still block.
const MAX_STEP_HEIGHT := 0.30
const STEP_PROBE_FORWARD := 0.03

# Swimming
const SWIM_UP_CONTINUOUS := 2.0
const SWIM_DOWN_SPEED := 3.0
const SWIM_ACCELERATION := 12.0
const SWIM_DECELERATION := 6.0
const FLOAT_FORCE := 8.0
const WATER_ENTER_OFFSET := 0.08
const WATER_EXIT_OFFSET := 0.28
const SURFACE_SWIM_OFFSET := -0.12
const SURFACE_TREAD_OFFSET := -0.34
const MAX_SWIM_DEPTH := 90.0

# Aim
const AIM_DISTANCE := 60.0
const PICKUP_RANGE := 5.0
const NEARBY_PICKUP_RANGE := 3.0
const PICKUP_SOUND: AudioStream = preload("res://audio/contact/cloth.wav")
const ITEM_PICKUP_SCENE: PackedScene = preload("res://scenes/food_pickup.tscn")
# Climb out of the ocean: horizontal reach to the deck edge + how far onto
# the deck the player lands (kept small so the board feels natural).
const CLIMB_OUT_RANGE := 2.2
const CLIMB_LAND_INSET := 0.45

# Build
## How far from the player an aimed wall spot can take a torch or lamp.
const WALL_MOUNT_REACH := 3.6
const BUILD_RECIPE_NAMES := ["Foundation", "Wall", "Roof", "Stairs", "Door", "Window", "PlanterPot", "PlanterBox", "TreePot", "Bonfire", "RainCollector", "WaterPurifier", "WindGenerator", "ElectricLamp", "ElectricPurifier", "RescueRadio", "HalfWall", "CargoCrate", "WallTorch", "SandFilter","StorageBox","CookingSetup","FishingNet","SeedDryingTray","BoatWorkshop","ModernFloor","ModernWall","GlassWall","ModernDoor","ModernRoof","ModernStairs","BunkerHatch","BunkerRoom","WaterTank"]
const BUILD_SCENES := [
	"res://scenes/foundation.tscn",
	"res://scenes/wall.tscn",
	"res://scenes/roof.tscn",
	"res://scenes/stairs.tscn",
	"res://scenes/door.tscn",
	"res://scenes/window.tscn",
	"res://scenes/planter_pot.tscn",
	"res://scenes/planter_box.tscn",
	"res://scenes/tree_pot.tscn",
	"res://scenes/bonfire.tscn",
	"res://scenes/rain_collector.tscn",
	"res://scenes/water_purifier.tscn",
	"res://scenes/wind_generator.tscn",
	"res://scenes/electric_lamp.tscn",
	"res://scenes/electric_purifier.tscn",
	"res://scenes/rescue_radio.tscn",
	"res://scenes/half_wall.tscn",
	"res://scenes/cargo_crate.tscn",
	"res://scenes/wall_torch.tscn",
	"res://scenes/sand_filter.tscn",
	"res://scenes/storage_box.tscn",
	"res://scenes/cooking_setup.tscn",
	"res://scenes/fishing_net.tscn",
	"res://scenes/seed_drying_tray.tscn",
	"res://scenes/boat_workshop.tscn",
	"res://scenes/modern_floor.tscn",
	"res://scenes/modern_wall.tscn",
	"res://scenes/glass_wall.tscn",
	"res://scenes/modern_door.tscn",
	"res://scenes/modern_roof.tscn",
	"res://scenes/modern_stairs.tscn",
	"res://scenes/bunker_hatch.tscn",
	"res://scenes/bunker_room.tscn",
	"res://scenes/water_tank.tscn",
]
const RESOURCE_VISUAL := preload("res://scripts/resource_visual.gd")
const HUMAN_HAND: PackedScene = preload("res://models/first_person_arm_grip.scn")
const SURVIVAL_EQUIPMENT := preload("res://scripts/survival_equipment.gd")
const FOOD_RULES := preload("res://scripts/food_rules.gd")
var _equipment: Node
var _action: Node
var _pending_build: Dictionary = {}
var _timed_build_commit := false
const SOCKET_SNAP_RADIUS: float = 2.5
const WALL_SURFACE_SNAP_RANGE: float = 4.0  # wall ghost snaps to a surface within this 2D distance
const WALL_STACK_AIM_TOLERANCE: float = 0.6  # aiming this close to a wall's top stacks a 2nd floor wall
const BUILD_ROTATION_STEP := PI / 2.0    # R / Y rotate 90°
const BUILD_ROTATION_FINE_STEP := PI / 12.0  # hold Shift for 15° fine steps (center walls)

# Grid & Foundation dimensions — single source of truth
const CELL_SIZE: float = 2.0  # kept for backward compat; prefer FOUNDATION_WIDTH/DEPTH
const FOUNDATION_WIDTH: float = 2.0
const FOUNDATION_DEPTH: float = 2.0
const FOUNDATION_THICKNESS: float = 0.30
const FOUNDATION_HALF_WIDTH: float = FOUNDATION_WIDTH * 0.5
const FOUNDATION_HALF_DEPTH: float = FOUNDATION_DEPTH * 0.5
const FOUNDATION_HALF_HEIGHT: float = FOUNDATION_THICKNESS * 0.5

var _roof_last_support: Node3D = null  # last support wall for roof hysteresis

# ============================================================
# NODE REFERENCES
# ============================================================
@onready var cam_pivot: Node3D = $CamPivot
@onready var spring_arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var camera: Camera3D = $CamPivot/SpringArm3D/Camera3D
@onready var crosshair: Control = $CanvasLayer/Crosshair
@onready var rope_system: RopeSystem = $RopeSystem
@onready var _body_visual: Node3D = $Body

# Camera mode: 0 = FPS, 1 = TPS Close (Over-shoulder), 2 = TPS Medium (Adventure), 3 = TPS Far (Panoramic).
# Capsule height is 1.8 (full height incl. caps in Godot 4.7), so the origin
# sits at the capsule CENTRE (feet 0.9 below). The CamPivot sits at the eye
# (origin + 0.9) so pitch rotates around the eyes, never through the deck.
var cam_mode := CAM_FPS
const CAM_FPS := 0
const CAM_TPS_CLOSE := 1
const CAM_TPS_MEDIUM := 2
const CAM_TPS_FAR := 3
const CAM_MODE_COUNT := 4
const CAM_TPS := 1            # Preserved for compatibility with existing tests
const TPS_DIST := 4.8         # Standard adventure follow distance

var ocean: Ocean = null

@export var build_pieces: Array[PackedScene] = []
var selected_piece_index: int = 0
var build_mode: bool = false

# Active inventory selection (hotbar slot 0..5 -> item name). The hotbar is
# inventory slots 0..5; tapping a slot in normal mode selects its item here.
var active_slot_index: int = 0
var active_item: String = "Rope"
var rope_gun_selected := true  # Permanent equipment, outside inventory stacks.

# Auto-save (debounced): writes the inventory + state to user:// after the
# last change, and on quit/pause so closing the game never loses progress.
var _save_pending := false
var _save_timer := 0.0
const SAVE_DELAY := 1.0
var _hand_item: Node3D = null
var _held_visual_item := ""
var _default_fist_mesh: Mesh = null
var _rope_launcher: Node3D = null
var _third_person_launcher: Node3D = null
var _hand_time := 0.0       # accumulated seconds, drives held-item sway
var _fist_node: Node3D = null
var _footstep_audio: AudioStreamPlayer3D = null
var _interaction_audio: AudioStreamPlayer3D = null
var _motion_audio: AudioStreamPlayer3D = null
var _entry_audio: AudioStreamPlayer3D = null
var _ears_audio: AudioStreamPlayer = null
var _ears_under:=false
var _ears_rest:=0.0
var _fall_into_water:=0.0
var _damage_audio: AudioStreamPlayer = null
var _swim_audio_clock := 0.0
var _tread_audio_clock := 0.0
var _stroke_last: Array[float] = [NAN, NAN]
var _stroke_rising: Array[bool] = [false, false]
var _footprint_manager: Node3D = null
var _gait_phase := 0.0
var _gait_active := false
var _gait_speed := 0.0
var _footfall_count := 0
var _footstep_surface := "wood"
var _sand_gather_cooldown := 0.0
var _fishing_time_remaining := 0.0
var _fishing_cast_target := Vector3.ZERO
var _fishing_cooldown := 0.0
var _fishing_catch := false
var survival_day := 1
var raft_upgrade_tier := 0
var raft_boat_built := false
var boat_vehicle: CharacterBody3D
var life_vest_equipped := false
var _life_vest_visual: MeshInstance3D = null
var _survivor_animator: AnimationPlayer = null
var _survivor_animation: String = ""
var _survivor_motion: RefCounted = null
var ghost: Node3D = null
var build_rotation: float = 0.0
var build_rotation_x: float = 0.0
var build_valid: bool = false
var _mobile_build_preview := false
var _build_preview_timer := 0.0
const MOBILE_BUILD_PREVIEW_INTERVAL := 1.0 / 30.0
var _ghost_valid_mat: StandardMaterial3D = null
var _ghost_invalid_mat: StandardMaterial3D = null

# Diagnostics
@export var debug_building: bool = false
# Build overlay: toggleable on-screen footprint samples + support ratio (F3)
var build_overlay: bool = false
var _f3_held: bool = false
@export_range(0.0, 1.0) var minimum_support_ratio: float = 0.50
@export var placement_surface_tolerance: float = 0.30
var _diag: Dictionary = {}

# Edit system state machine
var _editing: Node3D = null              # currently selected building (null = IDLE)
var _edit_original_transform: Transform3D = Transform3D()
var _edit_original_cell: Vector2i = Vector2i(999999, 999999)
var _edit_valid: bool = false
var _edit_candidate_transform: Transform3D = Transform3D()
var _edit_candidate_cell: Vector2i = Vector2i(999999, 999999)
var _edit_original_local_transform := Transform3D()
var _edit_socket_snapshot: Array[Dictionary] = []
var _edit_target_socket: BuildSocket = null
# Double-click detection
var _last_click_time: float = 0.0
var _last_clicked_piece: Node3D = null
const DOUBLE_CLICK_TIME: float = 0.30

# Aim
var aim_point: Vector3 = Vector3.ZERO
var aim_normal: Vector3 = Vector3.FORWARD
var aim_collider: Node3D = null
var aim_distance: float = 0.0
var aim_valid: bool = false

# State
var is_swimming: bool = false
var was_swimming: bool = false
var _climber: Node = null
var _rider: Node = null            # on the back of a titan (titan_rider.gd)

# HUD
var _hud_label: Label = null
var _last_hud_text := ""
const FRAME_WORK_BUDGET := preload("res://scripts/frame_work_budget.gd")
var restoration_complete := false
var _restore_in_progress := false

# Grid occupancy — maps raft-relative Vector2i → Node3D
var _grid_occupancy: Dictionary = {}
var _fresh_starter := false
var _starter_extended := false
var _raft_node: Node3D = null  # cached reference to root raft
var _last_debug_key: String = ""  # prevents output flooding

# ============================================================
# OCEAN
# ============================================================
func _get_ocean() -> Ocean:
	if ocean == null or not is_instance_valid(ocean):
		ocean = get_tree().get_first_node_in_group("ocean")
		if ocean == null:
			ocean = get_node_or_null("%Ocean")
	return ocean

# ============================================================
# INIT
# ============================================================
func _ready() -> void:
	var smoother := preload("res://scripts/camera_smoother.gd").new()
	smoother.name = "CameraSmoother"
	add_child(smoother)
	smoother.setup(self, cam_pivot)
	var services := preload("res://scripts/survival_services.gd").new()
	services.name="SurvivalServices"
	add_child(services)
	var progress := preload("res://scripts/survival_progression.gd").new()
	progress.name = "SurvivalProgression"
	add_child(progress)
	var electronics := preload("res://scripts/portable_electronics.gd").new()
	electronics.name="PortableElectronics"
	add_child(electronics)
	var repairs:=preload("res://scripts/equipment_repairs.gd").new()
	repairs.name="EquipmentRepairs";add_child(repairs)
	var wildlife := preload("res://scripts/island_wildlife.gd").new()
	wildlife.name = "IslandWildlife"
	add_child(wildlife)
	_equipment = SURVIVAL_EQUIPMENT.new()
	_equipment.name = "SurvivalEquipment"
	add_child(_equipment)
	_climber=preload("res://scripts/tree_climber.gd").new();add_child(_climber)
	_rider=preload("res://scripts/titan_rider.gd").new();add_child(_rider)
	var boat_building:=preload("res://scripts/boat_building.gd").new();boat_building.name="BoatBuilding";add_child(boat_building)
	var tools := preload("res://scripts/survival_tools.gd").new()
	tools.name="SurvivalTools"
	add_child(tools)
	_mobile_build_preview = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	add_to_group("player")
	_setup_audio()
	_setup_footprint_manager()
	_setup_survivor_materials()
	_action=preload("res://scripts/survival_action.gd").new()
	_action.name="SurvivalAction"
	add_child(_action)
	var cargo:=preload("res://scripts/hunting_cargo.gd").new();cargo.name="HuntingCargo";add_child(cargo)
	add_child(preload("res://scripts/survivor_moves.gd").new())
	add_child(preload("res://scripts/sky_watch.gd").new())
	var salvage:=preload("res://scripts/ocean_salvage.gd").new();salvage.name="OceanSalvage";add_child(salvage)
	var defense:=preload("res://scripts/raft_defense.gd").new();defense.name="RaftDefense";add_child(defense)
	var hunt:=preload("res://scripts/treasure_hunt.gd").new();hunt.name="TreasureHunt";add_child(hunt)
	var land:=preload("res://scripts/land_builder.gd").new();land.name="LandBuilder";add_child(land)
	var story:=preload("res://scripts/story_missions.gd").new();story.name="StoryMissions";add_child(story)
	var suit:=preload("res://scripts/exo_suit.gd").new();suit.name="ExoSuit";add_child(suit)
	for part in [["dodge","Dodge"],["power_sword","PowerSword"],["suit_powers","SuitPowers"],["near_grass","NearGrass"]]:
		var power: Node=load("res://scripts/%s.gd"%part[0]).new();power.name=part[1];add_child(power)
	var guns:=preload("res://scripts/firearms.gd").new();guns.name="Firearms";add_child(guns)
	var sea_weapons:=preload("res://scripts/sea_weapons.gd").new();sea_weapons.name="SeaWeapons";add_child(sea_weapons)
	var dive_kit:=preload("res://scripts/dive_kit.gd").new();dive_kit.name="DiveKit";add_child(dive_kit)
	var combat_hud:=preload("res://scripts/combat_hud.gd").new();combat_hud.name="CombatHUD";$CanvasLayer.add_child(preload("res://scripts/weapon_wheel.gd").new());$CanvasLayer.add_child(combat_hud);$CanvasLayer.move_child(combat_hud,0)
	var lens:=preload("res://scripts/nova_lens.gd").new();lens.name="NovaLens";$CanvasLayer.add_child(lens);$CanvasLayer.move_child(lens,0)
	var assist:=preload("res://scripts/aim_assist.gd").new();assist.player=self;add_child(assist)
	var task:=preload("res://scripts/main_task.gd").new();task.player=self;$CanvasLayer.add_child(task);$CanvasLayer.move_child(task,0)
	var pointer:=preload("res://scripts/nova_pointer.gd").new();pointer.player=self;pointer.name="NovaPointer";$CanvasLayer.add_child(pointer);$CanvasLayer.move_child(pointer,0)
	var own_mark:=preload("res://scripts/nova_pointer.gd").new();own_mark.player=self;own_mark.own=true;$CanvasLayer.add_child(own_mark);own_mark.name="OwnMark";$CanvasLayer.move_child(own_mark,0);own_mark.load_mark(Inventory.loaded_meta.get("own_mark"))
	var director:=preload("res://scripts/robot_director.gd").new();director.name="RobotDirector";add_child(director)
	var tapes:=preload("res://scripts/recordings.gd").new();tapes.name="Recordings";tapes.player=self;add_child(tapes);tapes.restore_state(Inventory.loaded_meta.get("recordings",{}))
	$CanvasLayer.add_child(preload("res://scripts/nova_panel.gd").new())
	$CanvasLayer.add_child(preload("res://scripts/nova_mic.gd").new())
	$CanvasLayer.add_child(preload("res://scripts/nova_radar.gd").new());$CanvasLayer.add_child(preload("res://scripts/data_cores.gd").new());$CanvasLayer.add_child(preload("res://scripts/scout_case.gd").new());add_child(preload("res://scripts/quiet_music.gd").new())
	add_child(preload("res://scripts/robot_workshop.gd").new())
	var robot_army:=preload("res://scripts/robot_army.gd").new();robot_army.name="RobotArmy";add_child(robot_army)
	var army_bar:=preload("res://scripts/army_bar.gd").new();army_bar.player=self;$CanvasLayer.add_child(army_bar);$CanvasLayer.move_child(army_bar,0)
	var cinema:=preload("res://scripts/cinematics.gd").new();cinema.name="Cinematics";add_child(cinema)
	var sea_tasks:=preload("res://scripts/sea_tasks.gd").new();sea_tasks.name="SeaTasks";add_child(sea_tasks)
	var side:=preload("res://scripts/island_missions.gd").new();side.name="IslandMissions";add_child(side)
	var side_card:=preload("res://scripts/mission_card.gd").new();side_card.name="MissionCard";side_card.player=self;$CanvasLayer.add_child(side_card);$CanvasLayer.move_child(side_card,0)
	var secret_lab:=preload("res://scripts/secret_lab.gd").new();secret_lab.name="SecretLab";add_child(secret_lab)
	rope_system.player = self
	rope_system.camera = camera
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.current = true
	_apply_camera_mode(true)
	cam_mode = GameSettings.camera_view
	var entry_handoff := get_tree().root.get_node_or_null("WakeHandoff")
	if entry_handoff != null and entry_handoff.get("resuming") != true:
		cam_mode = CAM_FPS
	_apply_camera_mode(true)
	if build_pieces.is_empty():
		for scene_path in BUILD_SCENES:
			var scene = load(scene_path) as PackedScene
			if scene:
				build_pieces.append(scene)
	# Real progression now uses gathered materials; infinite mode remains a
	# manual Inventory debug toggle and is never enabled by a normal game.
	Inventory.infinite = false
	_fresh_starter=Inventory.loaded_meta.is_empty()
	if Inventory.loaded_meta.is_empty():
		Stats.reset()
	else:
		Stats.load_state(Inventory.loaded_meta)
		# Heal legacy saves that recorded a death before the death-screen recovery
		# path existed; continuing should never strand the player at zero health.
		if Stats.health <= 0.0:
			Stats.reset()
	if not Stats.player_died.is_connected(_on_player_died):
		Stats.player_died.connect(_on_player_died)
	raft_upgrade_tier = clampi(int(Inventory.loaded_meta.get("raft_upgrade_tier", 0)), 0, 2)
	raft_boat_built = bool(Inventory.loaded_meta.get("raft_boat_built",false))
	life_vest_equipped = bool(Inventory.loaded_meta.get("life_vest_equipped", false))
	_fishing_catch = bool(Inventory.loaded_meta.get("fishing_catch",false))
	# The raft is a sibling and may not have joined its group yet during this
	# node's _ready(); defer until the whole scene has entered the tree.
	call_deferred("_restore_raft_upgrade_state")
	if life_vest_equipped:
		_apply_life_vest_visual()
	# New Game starts with Rope and starter seeds; Continue preserves inventory.
	_ensure_starter_seeds()
	Inventory.grant_testing_resources()
	_create_hud()
	active_slot_index = int(Inventory.loaded_meta.get("active_slot", 0))
	active_slot_index = clampi(active_slot_index, 0, Inventory.HOTBAR_COUNT - 1)
	active_item = Inventory.slot_item(active_slot_index)
	rope_gun_selected = bool(Inventory.loaded_meta.get("rope_gun_selected", active_item == "Rope"))
	if rope_gun_selected:
		active_item = "Rope"
	Inventory.changed.connect(_refresh_active_item)
	Inventory.changed.connect(_queue_save)
	Inventory.save_failed.connect(_hud_toast)
	floor_snap_length = 0.32
	floor_constant_speed = true
	# Restore the clock, calendar date, and monotonic survival day. A fresh
	# game starts on Day 1 instead of inheriting the scene's editor test date.
	var sky3d: Node = get_parent().get_node_or_null("Sky3D")
	if sky3d != null:
		var wake := get_tree().root.get_node_or_null("WakeHandoff")
		if wake != null and wake.get("resuming") != true:
			sky3d.set("current_time",6.25)
		if Inventory.loaded_meta.has("game_time"):
			sky3d.set("current_time", float(Inventory.loaded_meta["game_time"]))
		var time_of_day := sky3d.get_node_or_null("TimeOfDay")
		if time_of_day != null:
			if Inventory.loaded_meta.has("calendar_year"):
				time_of_day.set("year", int(Inventory.loaded_meta["calendar_year"]))
			if Inventory.loaded_meta.has("calendar_month"):
				time_of_day.set("month", int(Inventory.loaded_meta["calendar_month"]))
			if Inventory.loaded_meta.has("calendar_day"):
				time_of_day.set("day", int(Inventory.loaded_meta["calendar_day"]))
			else:
				time_of_day.set("year", int(Inventory.loaded_meta.get("calendar_year", 2025)))
				time_of_day.set("month", int(Inventory.loaded_meta.get("calendar_month", 1)))
				time_of_day.set("day", int(Inventory.loaded_meta.get("game_day", 1)))
			survival_day = maxi(1, int(Inventory.loaded_meta.get("game_day", 1)))
			var day_changed_callback := Callable(self, "_on_sky_day_changed")
			if time_of_day.has_signal("day_changed") \
					and not time_of_day.is_connected("day_changed", day_changed_callback):
				time_of_day.connect("day_changed", day_changed_callback)
	_update_hand_item()
	# Rebuild the saved structure after a Continue (New Game has an empty
	# meta so this is a no-op). Deferred so the raft is fully in the tree.
	call_deferred("_restore_built_pieces")
	_queue_save()
	if debug_building:
		for i in BUILD_SCENES.size():
			var scene: PackedScene = load(BUILD_SCENES[i]) as PackedScene
			if scene:
				_validate_build_scene(scene, BUILD_RECIPE_NAMES[i])

func get_survival_day() -> int:
	return maxi(1, survival_day)


func _on_sky_day_changed(_calendar_day: int) -> void:
	survival_day += 1
	_queue_save()


func _restore_raft_upgrade_state() -> void:
	await get_tree().process_frame
	var saved_raft := _get_raft_node()
	if saved_raft != null and saved_raft.has_method("set_upgrade_tier"):
		saved_raft.call("set_upgrade_tier", raft_upgrade_tier)
	if saved_raft != null and saved_raft.has_method("set_rowboat_built"):
		saved_raft.call("set_rowboat_built",raft_boat_built)
	get_node("BoatBuilding").call("restore")


func _setup_audio() -> void:
	_footstep_audio = AudioStreamPlayer3D.new()
	_footstep_audio.name = "FootstepAudio"
	_footstep_audio.volume_db = -8.0
	_footstep_audio.unit_size = 5.0
	_footstep_audio.max_distance = 28.0
	add_child(_footstep_audio)

	_interaction_audio = AudioStreamPlayer3D.new()
	_interaction_audio.name = "InteractionAudio"
	_interaction_audio.volume_db = -7.0
	_interaction_audio.unit_size = 5.0
	_interaction_audio.max_distance = 28.0
	add_child(_interaction_audio)
	_interaction_audio.max_polyphony=4
	_interaction_audio.top_level=true
	_motion_audio=AudioStreamPlayer3D.new()
	_motion_audio.name="MovementActionAudio"
	_motion_audio.volume_db=-13.0
	_motion_audio.unit_size=10.0
	_motion_audio.max_distance=40.0
	add_child(_motion_audio)
	# The splash going in and the rush round the ears have voices of their own,
	# so the first swimming stroke no longer cuts them short.
	_entry_audio=AudioStreamPlayer3D.new();_entry_audio.name="WaterEntryAudio";_entry_audio.unit_size=10.0;_entry_audio.max_distance=60.0;add_child(_entry_audio)
	_ears_audio=AudioStreamPlayer.new();_ears_audio.name="UnderwaterEarsAudio";add_child(_ears_audio)
	_damage_audio=AudioStreamPlayer.new();_damage_audio.name="InjuryAudio";_damage_audio.max_polyphony=2;add_child(_damage_audio)
	Stats.stat_delta.connect(_on_stat_audio)

func _on_stat_audio(stat_name: String, amount: float) -> void:
	if stat_name!="health" or amount>=0 or _damage_audio==null:return
	_damage_audio.stream=CONTACT_AUDIO.pick_action("body_impact");_damage_audio.volume_db=-4;_damage_audio.pitch_scale=.85;_damage_audio.play()


func _setup_footprint_manager() -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		scene_root = get_parent() as Node3D
	if scene_root == null:
		return
	_footprint_manager = SAND_FOOTPRINTS_SCRIPT.new() as Node3D
	_footprint_manager.name = "SandFootprints"
	# Player._ready runs while its parent is still attaching scene children.
	scene_root.add_child.call_deferred(_footprint_manager)


## beach_survivor.glb imports with a blank white base material and carries the
## survivor's whole look in glTF COLOR_0 (tanned skin, dark hair, weathered
## shorts). The vertex paint therefore has to multiply the albedo, otherwise the
## third-person survivor renders as a colourless white mannequin. The check is
## per-mesh so a model without vertex colours still gets a real skin tone.
func _setup_survivor_materials() -> void:
	var survivor := _body_visual.get_node_or_null("BeachSurvivor") as Node3D
	if survivor == null:
		return
	# Imported model faces +Z; gameplay/camera forward is -Z.
	survivor.rotation.y = PI
	if survivor.scene_file_path=="res://models/mixamo_survivor.glb":
		# Keep the new human's authored skin, clothing, eyes and normal maps.
		for visual in survivor.find_children("*","GeometryInstance3D",true,false):
			visual.ignore_occlusion_culling=true;visual.extra_cull_margin=.8
		_survivor_motion=preload("res://scripts/survivor_motion.gd").new()
		var gait_data:=preload("res://scripts/mixamo_motion_data.gd")
		_survivor_motion.call("configure",gait_data.WALK_STRIDE_M,gait_data.RUN_STRIDE_M)
		_setup_survivor_animations(survivor)
		return
	for candidate in survivor.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var painted := _mesh_has_vertex_colors(mesh_instance.mesh)
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var material: BaseMaterial3D = null
			var source := mesh_instance.get_active_material(surface) as BaseMaterial3D
			if source != null:
				material = source.duplicate() as BaseMaterial3D
			if material == null:
				material = StandardMaterial3D.new()
			if not painted:
				material.albedo_color = Color(0.74, 0.56, 0.43)
			# glTF vertex colours are LINEAR — reading them as sRGB turns the
			# survivor pale and washed out.
			material.vertex_color_use_as_albedo = painted
			material.vertex_color_is_srgb = false
			material.metallic = 0.0
			material.roughness = 0.85
			mesh_instance.set_surface_override_material(surface, material)
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://shaders/survivalist.gdshader")
	cloth.set_shader_parameter("weave", preload("res://textures/construction/survivalist_weave.png"))
	for mesh_node in survivor.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh_node as MeshInstance3D
		for surface in instance.mesh.get_surface_count():
			instance.set_surface_override_material(surface, cloth)
	_setup_survivor_animations(survivor)


## True when the mesh really ships a COLOR_0 array (only the first surface is
## sampled — the survivor is a single-surface skinned mesh).
func _mesh_has_vertex_colors(mesh: Mesh) -> bool:
	if not (mesh is ArrayMesh):
		return false
	for surface in range(mini(1, mesh.get_surface_count())):
		var arrays: Array = (mesh as ArrayMesh).surface_get_arrays(surface)
		var colors: Variant = arrays[Mesh.ARRAY_COLOR]
		if colors is PackedColorArray and not (colors as PackedColorArray).is_empty():
			return true
	return false


func _setup_survivor_animations(survivor: Node3D) -> void:
	for candidate in survivor.find_children("*", "AnimationPlayer", true, false):
		var animator := candidate as AnimationPlayer
		if animator == null:
			continue
		var idle_clip := _find_survivor_clip(animator, "Idle")
		var walk_clip := _find_survivor_clip(animator, "Walk")
		var run_clip := _find_survivor_clip(animator, "Run")
		if idle_clip.is_empty() or walk_clip.is_empty() or run_clip.is_empty():
			continue
		_survivor_animator = animator
		if _survivor_motion != null:
			animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if _find_survivor_clip(animator,"Swim").is_empty():_add_swim_animation(animator,idle_clip,survivor)
		if _find_survivor_clip(animator,"Jump").is_empty():_add_jump_animation(animator,idle_clip)
		var loop_clips: Array[String]=[idle_clip,walk_clip,run_clip]
		for loop_name in ["WalkLeft","WalkRight","RunLeft","RunRight","WalkBack","Swim","TreadWater","Fall","Work","Hold","Carry"]:
			var loop_clip:=_find_survivor_clip(animator,loop_name)
			if not loop_clip.is_empty():loop_clips.append(loop_clip)
		for clip_name in loop_clips:
			var animation := animator.get_animation(clip_name)
			if animation != null:
				animation.loop_mode = Animation.LOOP_LINEAR
		_play_survivor_animation("Idle")
		return


func _find_survivor_clip(animator: AnimationPlayer, requested_name: String) -> String:
	for animation_name in animator.get_animation_list():
		var clip_name := str(animation_name)
		if clip_name.get_file().to_lower() == requested_name.to_lower():
			return clip_name
	return ""


func _play_survivor_animation(requested_name: String) -> void:
	if _survivor_animator == null:
		return
	var clip_name := _find_survivor_clip(_survivor_animator, requested_name)
	if clip_name.is_empty() or clip_name == _survivor_animation:
		return
	_survivor_animator.play(clip_name, 0.06 if requested_name=="Jump" else 0.15)
	_survivor_animation = clip_name


func _update_survivor_animation(sprinting: bool) -> void:
	if _survivor_animator == null or _body_visual == null:
		return
	if _survivor_motion!=null:
		_body_visual.rotation.x=lerp_angle(_body_visual.rotation.x,0.0,clampf(get_physics_process_delta_time()*5.0,0,1))
		var motion_pose: Dictionary=_survivor_motion.call("sample",self,sprinting,get_physics_process_delta_time())
		_play_survivor_animation(str(motion_pose.clip))
		_survivor_animator.speed_scale=float(motion_pose.speed)
		if float(motion_pose.phase)>=0:
			var motion_clip:=_survivor_animator.get_animation(_survivor_animation)
			# One physical clock advances clips and blend weights. Do not also
			# advance them in the render loop after seeking a ballistic pose.
			var sample_time := float(motion_pose.phase)*motion_clip.length
			_survivor_animator.seek(maxf(0.0,sample_time-get_physics_process_delta_time()),false)
		_survivor_animator.advance(get_physics_process_delta_time())
		return
	var real_velocity := get_real_velocity()
	var horizontal_speed := _gait_speed if not is_swimming else Vector2(real_velocity.x, real_velocity.z).length()
	# The capsule stays upright; only the visible swimmer leans into the stroke.
	var swimming_pitch := -1.12 if is_swimming and horizontal_speed>0.6 else 0.0
	_body_visual.rotation.x=lerp_angle(_body_visual.rotation.x,swimming_pitch,clampf(get_physics_process_delta_time()*5.0,0,1))
	var animation_name := "Idle"
	if is_swimming:
		animation_name = "Swim"
	elif not is_on_floor():
		animation_name = "Jump"
	if is_on_floor() and not is_swimming and horizontal_speed >= 0.65:
		animation_name = "Run" if sprinting else "Walk"
		var stride_m := SURVIVOR_RUN_STRIDE_M if sprinting else SURVIVOR_WALK_STRIDE_M
		var cycle_seconds := SURVIVOR_RUN_CYCLE_SECONDS if sprinting else SURVIVOR_WALK_CYCLE_SECONDS
		var cycle_speed := horizontal_speed / (stride_m / cycle_seconds)
		# Pace the source gait to the player's actual movement so the feet don't
		# slide at the game's 3 m/s walk and 5 m/s sprint speeds.
		_survivor_animator.speed_scale = clampf(cycle_speed, 0.6, 2.5)
	else:
		_survivor_animator.speed_scale = clampf(horizontal_speed/2.0,.65,1.35) if is_swimming else 1.0
	_play_survivor_animation(animation_name)
	if animation_name=="Jump":
		# Follow the real ballistic arc; keep the falling pose if a drop is longer.
		var jump_clip:=_survivor_animator.get_animation(_survivor_animation)
		var jump_phase:=clampf((JUMP_VELOCITY-velocity.y)/(2.0*JUMP_VELOCITY),0.0,.98)
		_survivor_animator.seek(jump_phase*jump_clip.length,true)
	elif _gait_active and animation_name in ["Walk","Run"]:
		# The contact clock also drives the displayed feet in both camera modes.
		var clip:=_survivor_animator.get_animation(_survivor_animation)
		_survivor_animator.seek(_gait_phase*clip.length,true)


## Reusable one-shot for nearby interactions (pickup, chopping, harvest).
func play_action(kind: String, seconds: float=0.6, at: Vector3=Vector3.ZERO, item: String="") -> void:
	if _action!=null: _action.call("play",kind,seconds,at,item)

func play_world_sfx(sound: AudioStream, level_db: float = -7.0, at: Vector3 = Vector3.INF) -> void:
	if sound == null or _interaction_audio == null:
		return
	# Every sound keeps its own place: right is right, behind is behind. One
	# shared player used to drag a far sound along with the next footstep.
	var voice := _interaction_audio
	if voice.playing:
		voice = null
		for one in _more_audio:
			if not one.playing: voice = one;break
		if voice==null and _more_audio.size()<9:
			voice = _interaction_audio.duplicate() as AudioStreamPlayer3D;voice.stream = null
			voice.top_level = true;add_child(voice);_more_audio.append(voice)
		if voice==null: _next_audio = (_next_audio+1)%_more_audio.size();voice = _more_audio[_next_audio]
	var where := global_position if not at.is_finite() else at
	voice.global_position = where
	voice.stream = sound
	voice.volume_db = level_db
	voice.attenuation_filter_cutoff_hz = 5000.0
	# Behind the head everything is a little softer and duller.
	if camera!=null and where.distance_to(global_position)>2.0:
		var back := clampf((where-camera.global_position).normalized().dot(camera.global_basis.z),0.0,1.0)
		voice.volume_db -= 4.0*back;voice.attenuation_filter_cutoff_hz = lerpf(5000.0,1500.0,back)
	voice.pitch_scale = randf_range(0.96, 1.04)
	voice.play()
var _more_audio: Array[AudioStreamPlayer3D] = []
var _next_audio := 0


func _find_island_ancestor(node: Node) -> Node3D:
	var current := node
	while current != null:
		if current is Node3D and current.is_in_group("island"):
			return current as Node3D
		current = current.get_parent()
	return null


func _is_sand_surface_hit() -> bool:
	if not is_instance_valid(aim_collider):aim_collider=null;aim_valid=false
	if not aim_valid or aim_collider == null or aim_distance > PICKUP_RANGE \
			or aim_normal.dot(Vector3.UP) < 0.58:
		return false
	var current: Node = aim_collider
	while current != null:
		if current.is_in_group("wild_plant"): return false
		if current.is_in_group("biome_resource"):return false
		# A fire, a machine or a box built on the island is not the sand under it.
		if current.has_method("interact_survival") and not current.is_in_group("seabed"): return false
		if current.name.begins_with("Palm") or current.name.begins_with("IslandGrass") \
				or current.name.begins_with("IslandBeacon"):
			return false
		if current.is_in_group("island"):
			return true
		current = current.get_parent()
	return false


func _island_underfoot() -> bool:
	# A short ground probe is more reliable than slide contacts while walking
	# over the nearly-flat beach; it also keeps wood decks on their own sound.
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.12,
		global_position + Vector3.DOWN * 1.25,
		1,
		[get_rid()]
	)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
		if hit_normal.dot(Vector3.UP) >= 0.55 \
				and _find_island_ancestor(hit.get("collider") as Node) != null:
			return true
	for collision_index in range(get_slide_collision_count()):
		var collision := get_slide_collision(collision_index)
		if collision.get_normal().dot(Vector3.UP) < 0.55:
			continue
		var collider := collision.get_collider() as Node
		while collider != null:
			if collider.is_in_group("island"):
				return true
			collider = collider.get_parent()
	return false


func _update_footsteps(delta: float, sprinting: bool) -> void:
	var relative:=get_real_velocity()-get_platform_velocity()
	var speed:=Vector2(relative.x,relative.z).length()
	# A bobbing/drifting raft and pushing against a wall are not walking.
	if Vector2(velocity.x,velocity.z).length()<.1:speed=0.0
	_advance_gait(delta,speed,sprinting,is_on_floor() and not is_swimming)

func _advance_gait(delta: float, speed: float, sprinting: bool, grounded: bool) -> void:
	_gait_speed=speed if grounded else 0.0
	if not grounded or speed<.65:
		_gait_active=false;_gait_phase=0.0
		return
	_gait_active=true
	var stride:=SURVIVOR_RUN_STRIDE_M if sprinting else SURVIVOR_WALK_STRIDE_M
	if _survivor_motion!=null:stride=float(_survivor_motion.get("run_stride" if sprinting else "walk_stride"))
	var previous:=_gait_phase
	# Discard missed contact time after a stalled frame; never replay a burst.
	var next:=previous+speed*clampf(delta,0,.10)/stride
	_gait_phase=fposmod(next,1.0)
	if floori(previous*2)!=floori(next*2):_play_footfall(sprinting)

func _ground_surface() -> String:
	var query:=PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.12,global_position+Vector3.DOWN*1.25,1,[get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():return "wood"
	var island:=_find_island_ancestor(hit.get("collider") as Node)
	if island==null:return "wood"
	# Wading: feet in the sea sound like water, wherever the ground is.
	var sea:=get_tree().get_first_node_in_group("ocean")
	if sea!=null and float(sea.call("get_height",global_position))>Vector3(hit.position).y+0.08:return "water"
	var node:=hit.get("collider") as Node
	while node!=null and node!=island:
		if node.name in ["MountainCollision","ShoreRockCollision"] or str(node.get_meta("surface",""))=="stone":return "stone"
		node=node.get_parent()
	var biome:=str(island.get_meta("biome",""))
	if biome=="winter":return "snow"
	if biome=="volcano":return "stone"
	if biome=="temple":
		var place:=island.to_local(global_position)
		return "grass" if maxf(absf(place.x),absf(place.z))>21.0 and place.y>2.2 else "sand"
	if biome=="spring" and global_position.y-island.global_position.y>1.3:return "grass"
	# The four small islands turn from beach to turf where the ground levels out.
	if biome.is_empty() and Vector3(hit.position).y-island.global_position.y>1.55:return "grass"
	return "sand"

func _play_footfall(sprinting: bool) -> void:
	if _footstep_audio==null:return
	_footstep_surface=_ground_surface()
	_footstep_audio.stream=CONTACT_AUDIO.pick("step_"+_footstep_surface)
	# A run comes down harder and shorter than a walk, and no two steps match.
	# Steps lie under the sea, the wind and the voices (owner, 2026-12-25: far too
	# loud). The timber and suit recordings are louder than the others by nature.
	var level:=-15.5 if sprinting else -20.0
	var in_suit: bool=_footstep_surface!="water" and get_node("ExoSuit").active()
	if in_suit:_footstep_audio.stream=CONTACT_AUDIO.pick("step_suit")
	if in_suit or _footstep_surface=="wood":level-=4.0
	elif _footstep_surface in ["grass","leaves","soil"]:level-=5.0      # plants only whisper
	_footstep_audio.volume_db=level+randf_range(-2.5,0.0)
	_footstep_audio.pitch_scale=randf_range(.96,1.06) if sprinting else randf_range(.86,.97)
	_footstep_audio.play()
	_footfall_count+=1
	if _footstep_surface=="sand":
		_stamp_sand_footprint()
		_kick_sand(sprinting)
	elif _footstep_surface=="water":
		_kick_sand(sprinting,true)

var _sand_puffs: Array[CPUParticles3D] = []
var _sand_puff_index := 0

## A small puff of sand grains (or a splash when wading) at each footfall.
func _kick_sand(sprinting: bool, splash: bool = false) -> void:
	_make_sand_puffs()
	var puff := _sand_puffs[_sand_puff_index]
	_sand_puff_index = (_sand_puff_index + 1) % _sand_puffs.size()
	puff.color = Color(0.86, 0.95, 1.0) if splash else Color(0.80, 0.70, 0.52)
	puff.amount = 14 if (sprinting or splash) else 8
	puff.initial_velocity_max = 1.3 if (sprinting or splash) else 0.9
	# At the shoe that has just come down, not at the waist.
	var shoes := _footing()
	puff.global_position = (shoes[0] if not shoes.is_empty() else global_position + Vector3.DOWN * 0.95) + Vector3.UP * 0.03
	if splash and is_instance_valid(ocean): puff.global_position.y = maxf(puff.global_position.y, float(ocean.call("get_height", global_position)))
	puff.restart()

func _make_sand_puffs() -> void:
	if _sand_puffs.is_empty():
		for index in 3:
			var emitter := CPUParticles3D.new()
			emitter.name = "SandPuff%d" % index
			emitter.top_level = true
			emitter.emitting = false
			emitter.one_shot = true
			emitter.amount = 10
			emitter.lifetime = 0.55
			emitter.explosiveness = 0.9
			emitter.direction = Vector3(0, 1, 0)
			emitter.spread = 55.0
			emitter.initial_velocity_min = 0.35
			emitter.initial_velocity_max = 0.9
			emitter.gravity = Vector3(0, -6.0, 0)
			emitter.scale_amount_min = 0.25
			emitter.scale_amount_max = 1.0
			var grain := QuadMesh.new()
			grain.size = Vector2(0.05, 0.05)
			var material := StandardMaterial3D.new()
			# Lit like the ground: unshaded flecks glowed at every step at night.
			material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			material.roughness = 1.0
			material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.vertex_color_use_as_albedo = true
			# A soft round fleck of sand or water, never a square card.
			var soft := GradientTexture2D.new()
			soft.width = 16; soft.height = 16
			soft.fill = GradientTexture2D.FILL_RADIAL
			soft.fill_from = Vector2(.5,.5); soft.fill_to = Vector2(.5,.02)
			soft.gradient = Gradient.new()
			soft.gradient.set_color(0, Color.WHITE); soft.gradient.set_color(1, Color(1,1,1,0))
			material.albedo_texture = soft
			grain.material = material
			emitter.mesh = grain
			var fade := Gradient.new()
			fade.set_color(0, Color(1, 1, 1, 0.9)); fade.set_color(1, Color(1, 1, 1, 0.0))
			emitter.color_ramp = fade
			add_child(emitter)
			_sand_puffs.append(emitter)

func _stamp_sand_footprint() -> void:
	if _footprint_manager == null or not is_instance_valid(_footprint_manager):
		return
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.14
	var to := global_position + Vector3.DOWN * 1.15
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
	var hit := space.intersect_ray(query)
	if hit.is_empty() or _find_island_ancestor(hit.get("collider") as Node) == null:
		return
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	if normal.dot(Vector3.UP) < 0.55:
		return
	var travel := Vector3(velocity.x, 0.0, velocity.z)
	if travel.length_squared() < 0.05:
		travel = -global_transform.basis.z
	# The print lies exactly under the shoe that has just come down.
	var shoes := _footing()
	if shoes.is_empty() or (shoes[0] as Vector3).distance_to(hit["position"]) > 0.9:
		_footprint_manager.call("stamp", hit["position"], hit["normal"], travel)
	else:
		_footprint_manager.call("stamp", shoes[0], hit["normal"], shoes[1], false)

func _footing() -> Array:
	var rig := _survivor_animator.get_parent().find_child("Skeleton3D",true,false) as Skeleton3D if _survivor_animator != null else null
	var pose := rig.get_node_or_null("HeldArmPose") if rig != null else null
	return pose.feet.planted() if pose != null else []


# ============================================================
# MOUSE LOOK
# ============================================================
func _handle_camera_and_hotbar_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:return
		var relative := (event as InputEventMouseMotion).screen_relative
		if GameSettings.invert_look:relative.y=-relative.y
		add_look_input(relative,MOUSE_SENSITIVITY*GameSettings.look_speed)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Keys V and C cycle camera mode (FPS, Over-Shoulder, Adventure, Panoramic).
	# Number-row keys 1..6 select a hotbar slot (slot 1 = Potato Seed etc.
	# on a fresh game) — same thing as clicking/tapping the hotbar item.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_U:
			use_second()
			return
		if event.keycode == KEY_V or event.keycode == KEY_C:
			cycle_camera_mode()
			return
		if event.keycode >= KEY_1 and event.keycode <= KEY_6:
			select_hotbar_slot(int(event.keycode - KEY_1))

# ============================================================
# LOOK INPUT — shared by the mouse and the mobile touch controls.
# ============================================================
var _look_remaining := Vector2.ZERO

func add_look_input(rel: Vector2, sens: float = MOUSE_SENSITIVITY) -> void:
	if cam_pivot == null:
		return
	if _equipment != null and _equipment.get("aiming"):
		sens *= 0.55
	if get_node("PortableElectronics").zoomed:sens*=clampf(camera.fov/75.0,.04,1.0)
	var turned := rel*sens
	var assist := get_node_or_null("AimAssist")
	_look_remaining += -turned*(float(assist.pace(turned.length())) if assist!=null else 1.0)
	if not GameSettings.smooth_look:_advance_look(0.0)

func reset_look_input() -> void:
	_look_remaining=Vector2.ZERO

## Looking round without turning the body: always with the LOOK button, and
## while flying in third person unless the setting is off.
var orbit := 0.0
var look_around := false
var _swing_back := false
func orbiting() -> bool: return look_around or (GameSettings.fly_look and is_third_person() and get_node("ExoSuit").flying)

func toggle_look_around() -> void:
	look_around = not look_around
	_swing_back = not look_around
	_hud_toast("LOOK AROUND · YOU KEEP YOUR HEADING" if look_around else "VIEW BEHIND YOU AGAIN",1.6)

func _settle_orbit(delta: float) -> void:
	if orbit==0.0: _swing_back = false
	elif not look_around:
		var share := 1.0-exp(-6.0*delta)
		if _swing_back and not orbiting(): orbit = lerpf(orbit,0.0,share)
		else:
			# In flight the suit turns to where you look once it moves or fires.
			var powers := get_node("SuitPowers")
			var moves := Input.get_vector("move_left","move_right","move_back","move_forward").length()>.15
			if moves or powers.trigger or powers.beam_left>0.0 or powers.arm_weight(1.0)+powers.arm_weight(-1.0)>0.0 or not orbiting():
				rotate_y(orbit*share);orbit -= orbit*share
		if absf(orbit)<.002: orbit = 0.0
	if cam_pivot!=null and cam_pivot.rotation.y!=orbit: cam_pivot.rotation.y = orbit

func _advance_look(delta: float) -> void:
	if cam_pivot==null or _look_remaining.is_zero_approx():return
	# Drain event batches once per rendered frame. Exponential response has the
	# same angular travel at 30/60 FPS and never builds a backlog after a hitch.
	var step := _look_remaining*(1.0-exp(-60.0*delta)) if GameSettings.smooth_look else _look_remaining
	_look_remaining-=step
	if _look_remaining.length_squared()<0.00000001:step+=_look_remaining;_look_remaining=Vector2.ZERO
	if orbiting(): orbit = wrapf(orbit+step.x,-PI,PI)
	else: rotate_y(step.x)
	cam_pivot.rotation.x=clampf(cam_pivot.rotation.x+step.y,-_look_pitch_limit(),1.4)
	if cam_pivot.rotation.x<=-_look_pitch_limit() or cam_pivot.rotation.x>=1.4:_look_remaining.y=0

# ============================================================
# CAMERA MODES — first person (FPS) / third person (close, medium, far)
# ============================================================
func is_third_person() -> bool:
	return cam_mode != CAM_FPS

## Resting length of the follow arm for the chosen view.
func camera_distance() -> float: return [0.0,2.3,4.8,7.5][cam_mode]

func cycle_camera_mode() -> void:
	cam_mode = (cam_mode + 1) % CAM_MODE_COUNT
	_apply_camera_mode()
	var names := [
		"FIRST PERSON",
		"THIRD PERSON · OVER-SHOULDER",
		"THIRD PERSON · ADVENTURE",
		"THIRD PERSON · PANORAMIC"
	]
	_hud_toast(names[cam_mode])

## Switch mode and sync all rig state. `initial` skips the toast (called from
## _ready before the HUD is fully laid out).
func _apply_camera_mode(_initial: bool = false) -> void:
	# FPS: only the viewmodel hands are drawn (hide the full body so the
	# player never sees their own back/head while looking around).
	# TPS: the spring arm pulls the camera behind/above; draw the body.
	var is_third := cam_mode != CAM_FPS
	if _body_visual != null:
		# In the boat the seated body stays visible: legs and hands on the oars.
		_body_visual.visible = is_third or is_instance_valid(boat_vehicle)
	_set_viewmodel_visible(not is_third)
	if _third_person_launcher != null and is_instance_valid(_third_person_launcher):
		_third_person_launcher.visible = is_third and active_item == "Rope" and not is_instance_valid(boat_vehicle) and not is_instance_valid(get_node("HuntingCargo").held)
	if spring_arm != null:
		match cam_mode:
			CAM_FPS:
				spring_arm.spring_length = 0.0
				spring_arm.position = Vector3.ZERO
			CAM_TPS_CLOSE:
				# Over the right shoulder at head height: the survivor fills the
				# left third of the screen and the way ahead stays in view.
				spring_arm.spring_length = 2.3
				spring_arm.position = Vector3(0.48, 0.08, 0.0)
			CAM_TPS_MEDIUM:
				spring_arm.spring_length = 4.8
				spring_arm.position = Vector3(0.0, 0.28, 0.0)
			CAM_TPS_FAR:
				spring_arm.spring_length = 7.5
				spring_arm.position = Vector3(0.0, 0.72, 0.0)
			_:
				spring_arm.spring_length = 4.8
				spring_arm.position = Vector3.ZERO
	if is_third and cam_pivot != null and cam_pivot.rotation.x > -0.08:
		# A gentle downward look keeps the horizon in the top third instead
		# of staring down at the deck.
		cam_pivot.rotation.x = -0.16
	# A slightly narrower lens in third person keeps the body from looking
	# small and stretched at the screen edges; first person keeps 75.
	if camera != null and is_instance_valid(camera) and absf(camera.fov - (75.0 if is_third else 68.0)) < .5:
		camera.fov = 68.0 if is_third else 75.0
	# In TPS the eye camera looks back at the player, so restrict how far the
	# view can pitch (the aim ray still uses the camera transform).

func _set_viewmodel_visible(v: bool) -> void:
	v=v and (not is_instance_valid(boat_vehicle) or boat_consumption_active())
	var cargo:=get_node_or_null("HuntingCargo")
	if cargo!=null and is_instance_valid(cargo.held):v=false
	var moves:=get_node_or_null("SurvivorMoves")
	if moves!=null and moves.carrying():v=false
	if camera == null or not is_instance_valid(camera):
		return
	var hand := camera.get_node_or_null("HandPivot") as Node3D
	if hand != null:
		hand.visible = v

## Look down range differs per mode: FPS can look to the deck; TPS stops
## before the follow camera would bury into it.
func _look_pitch_limit() -> float:
	return 1.2 if cam_mode == CAM_FPS else 0.45

# ============================================================
# CENTRAL AIM SYSTEM
# ============================================================
## An unlit temple lamp within reach, so a torch in the hand lights it.
func _aimed_lamp() -> Node3D:
	if not aim_valid or not is_instance_valid(aim_collider) or aim_distance>PICKUP_RANGE: return null
	return aim_collider if aim_collider.is_in_group("temple_lamp") and not aim_collider.get("burning") else null

func _update_aim() -> void:
	var space_state := get_world_3d().direct_space_state
	var ray_origin := camera.global_position
	var ray_dir := -camera.global_transform.basis.z
	var ray_end := ray_origin + ray_dir * AIM_DISTANCE
	var third := is_third_person()
	# Reach is measured from the survivor, not from the camera behind them, so
	# every action works the same in every view. What stands between the camera
	# and the survivor is not aimed at either.
	var eye := cam_pivot.global_position if third else ray_origin
	var start := ray_origin + ray_dir * maxf(0.0, (global_position - ray_origin).dot(ray_dir) - 0.35) if third else ray_origin
	var query := PhysicsRayQueryParameters3D.create(start, ray_end)
	query.collision_mask = 3
	query.exclude = [get_rid()]
	var result := space_state.intersect_ray(query)
	if result:
		aim_valid = true
		aim_point = result.position
		aim_normal = result.normal
		aim_collider = result.collider as Node3D
		aim_distance = eye.distance_to(result.position)
	else:
		aim_valid = false
		aim_point = ray_end
		aim_normal = -ray_dir
		aim_collider = null
		aim_distance = AIM_DISTANCE
	if third: _reach_for_near(space_state, eye)

## In third person the crosshair often passes over what stands at the
## survivor's feet. When it rests on nothing usable, the nearest usable thing
## in front of them is taken instead.
var _near_thing: Node3D
var _near_wait := 0
func _reach_for_near(space: PhysicsDirectSpaceState3D, eye: Vector3) -> void:
	if build_mode or _editing != null or is_swimming or is_instance_valid(boat_vehicle) or (get_node("ExoSuit").flying) or get_node("RobotArmy").remote.on:
		_near_thing = null; return
	if aim_valid and aim_distance <= PICKUP_RANGE and _usable_with(aim_collider, active_item): _near_thing = null; return
	_near_wait -= 1
	if _near_wait <= 0:
		_near_wait = 6
		_near_thing = _find_near_thing(space)
	if not is_instance_valid(_near_thing) or not _near_thing.is_inside_tree(): return
	var middle := _middle_of(_near_thing)
	var query := PhysicsRayQueryParameters3D.create(eye, eye + (middle - eye) * 1.25, 3, [get_rid()])
	var hit := space.intersect_ray(query)
	if hit.is_empty() or hit.collider != _near_thing: return
	aim_valid = true
	aim_point = hit.position
	aim_normal = hit.normal
	aim_collider = _near_thing
	aim_distance = eye.distance_to(aim_point)

func _middle_of(body: Node3D) -> Vector3:
	for child in body.get_children():
		if child is CollisionShape3D and not child.disabled: return child.global_position
	return body.global_position

func _find_near_thing(space: PhysicsDirectSpaceState3D) -> Node3D:
	var look := -camera.global_basis.z
	look.y = 0.0
	look = look.normalized()
	var ball := SphereShape3D.new()
	ball.radius = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 3
	query.exclude = [get_rid()]
	query.transform = Transform3D(Basis.IDENTITY, global_position + look * 1.2)
	var best: Node3D = null
	var least := INF
	for found in space.intersect_shape(query, 24):
		var body := found.collider as Node3D
		if body == null or not _usable_with(body, active_item): continue
		var to := _middle_of(body) - global_position
		to.y = 0.0
		var ahead := to.normalized().dot(look)
		if to.length() > .5 and ahead < .35: continue
		var score := to.length() * (1.6 - ahead * .6)
		if score < least: least = score; best = body
	return best

## Does USE do something with this body for the item in the hand?
func _usable_with(body: Node, item: String) -> bool:
	var tool := item in ["Pickaxe", "Axe", "Shovel", "Spear"]
	if tool or item in ["Paddle", "Anchor", "Bow", "Power Sword", "Wire"] or item in preload("res://scripts/weapon_visual.gd").GUNS:
		if not tool: return body != null and body.is_in_group("animal_carcass")
	var step := 0
	while body != null and step < 7:
		if body.is_in_group("animal_carcass") or body.is_in_group("interactable_boat") or body.is_in_group("boat_workshop") \
				or body.is_in_group("drift_cache") or body.is_in_group("message_bottle") or body.is_in_group("story_prop"): return true
		if body.has_method("tool_hit") and preload("res://scripts/wood_split.gd").cuts(item, str(body.get("required_tool"))): return true
		if not tool or item == "Shovel":
			if body is PlantInstance: return int(body.get("_stage")) >= PlantInstance.Stage.MATURE
		if not tool:
			if body.is_in_group("seabed"): return false
			if body.has_method("interact_survival") or "toggle" in body or body is Planter: return true
			if body.is_in_group("debris"): return body.get("collected") != true
		body = body.get_parent()
		step += 1
	return false

# ============================================================
# PHYSICS PROCESS
# ============================================================
func _physics_process(delta: float) -> void:
	_sand_gather_cooldown = maxf(0.0, _sand_gather_cooldown - delta)
	_update_aim()
	if get_node("RobotArmy").remote.drive(delta):return
	if is_instance_valid(boat_vehicle):
		boat_vehicle.call("sync_driver");_gait_speed=0;_update_survivor_animation(false);return
	if _rider.active:
		_rider.advance(delta)
		is_swimming=false;_gait_speed=_rider.speed
		_advance_gait(delta,_rider.speed,false,true)
		if not _rider.active: move_and_slide();_climber.watch(delta)
		_update_survivor_animation(false);_hand_time+=delta;_update_hand_sway(delta);return
	if _climber.active:
		_climber.advance(delta)
		if not _climber.active:
			# Off the tree: this step already belongs to the leap, not to walking.
			move_and_slide();_climber.watch(delta);_update_survivor_animation(false);return
		if _climber.active:
			is_swimming=false;_gait_speed=0;_update_survivor_animation(false)
			_hand_time+=delta;_update_hand_sway(delta);return
	var oc := _get_ocean()
	var water_y: float = 0.0
	var has_ocean: bool = false
	if oc != null:
		water_y = oc.get_height(global_position)
		has_ocean = true
	var input_dir := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var hud := get_node_or_null("CanvasLayer/SurvivalHUD")
	if GameSettings.is_open or (hud != null and hud.gameplay_input_blocked()):
		input_dir = Vector2.ZERO
	input_dir = get_node("ExoSuit").stick(input_dir)
	var direction := _get_movement_direction(input_dir)
	var sprinting := Input.is_action_pressed("sprint")
	var swimming_before:=is_swimming
	_fall_into_water=velocity.y
	var grounded_before:=is_on_floor()
	var pits: Node3D = _pits();if pits!=null: water_y = pits.water_at(global_position,water_y)
	_update_swimming_state(water_y,has_ocean)
	if is_swimming:
		_update_swimming(delta, direction, water_y, sprinting)
	else:
		_update_land(delta, direction, sprinting)
		_try_step_up()
	move_and_slide()
	_climber.watch(delta)
	if has_ocean: water_y = oc.get_height(global_position)
	if pits!=null: water_y = pits.water_at(global_position,water_y)
	_update_swimming_state(water_y, has_ocean)
	_update_movement_audio(delta,swimming_before,grounded_before)
	_update_footsteps(delta, sprinting)
	_update_survivor_animation(sprinting)
	# Held-item sway: accumulate time and pose the hand visual (idle + walk).
	_hand_time += delta
	_update_hand_sway(delta)

## The dug pits of the islands, once there are any (blast_craters.gd).
func _pits() -> Node3D:
	var effects: Node = get_node("RobotDirector").effects
	return effects.surfaces.pits if effects!=null and effects.surfaces!=null and effects.surfaces.pits!=null else null

func _update_swimming_state(water_y: float, has_ocean: bool) -> void:
	was_swimming = is_swimming
	if get_node("ExoSuit").leaving_water():
		is_swimming = false
		return
	if has_ocean and not (is_on_floor() and global_position.y > water_y-0.35):
		if is_swimming:
			is_swimming = global_position.y < water_y + WATER_EXIT_OFFSET
		else:
			is_swimming = global_position.y < water_y + WATER_ENTER_OFFSET
	else:
		is_swimming = false
	# Leaving water keeps the real vertical momentum; land gravity handles it.
	# Follow-camera position cannot put a dry grounded body back into swimming.

func _play_motion_audio(action: String, level_db: float, at: Vector3=Vector3.INF) -> void:
	if _motion_audio==null:return
	_motion_audio.global_position=global_position if not at.is_finite() else at
	_motion_audio.stream=CONTACT_AUDIO.pick_action(action) if CONTACT_AUDIO.ACTION.has(action) else CONTACT_AUDIO.pick(action) if CONTACT_AUDIO.BANK.has(action) else CONTACT_AUDIO.pick_action("cloth")
	_motion_audio.volume_db=level_db
	_motion_audio.pitch_scale=randf_range(.96,1.04)
	_motion_audio.play()

func _update_movement_audio(delta: float, swimming_before: bool, grounded_before: bool) -> void:
	if is_swimming and not swimming_before:
		_swim_audio_clock=0.8
		# A step off the beach only ruffles the water; a jump opens it.
		var fall:=clampf(absf(_fall_into_water),0.0,14.0)
		if _entry_audio!=null:
			_entry_audio.stream=CONTACT_AUDIO.pick_action("entry" if fall>1.6 else "tread");_entry_audio.global_position=global_position
			_entry_audio.volume_db=lerpf(-13.0,-2.0,fall/14.0);_entry_audio.pitch_scale=randf_range(.96,1.04)*lerpf(1.08,.92,fall/14.0);_entry_audio.play()
	elif swimming_before and not is_swimming:
		_swim_audio_clock=0.0;_ears_under=false
	if is_swimming:
		var swim_speed:=Vector2(velocity.x,velocity.z).length()
		var moving:=swim_speed>.48 or absf(velocity.y)>.85
		var under:=_head_under_water()
		_ears_rest=maxf(0.0,_ears_rest-delta)
		if under!=_ears_under:
			_ears_under=under
			if _ears_rest<=0.0:
				_ears_rest=1.2;_ears_audio.stream=CONTACT_AUDIO.pick_action("plunge" if under else "surface")
				_ears_audio.volume_db=-9.0 if under else -14.0;_ears_audio.play()
		# Owner (2026-12-22): strokes sound on the frame each visible hand
		# reaches forward and enters the water, in first and third person.
		var stroke:=_stroke_reached()
		if moving:
			_tread_audio_clock=.6
			if stroke>=0:
				_play_motion_audio("swim_under" if under else "swim",-10.0 if under else -8.0)
				_swim_audio_clock=1.4
			else:
				# No hands to follow (for example while carrying): keep a steady stroke beat.
				_swim_audio_clock-=delta
				if _swim_audio_clock<=0.0:
					_play_motion_audio("swim_under" if under else "swim",-10.0 if under else -8.0)
					_swim_audio_clock=.82 if swim_speed>2.5 else 1.12
		else:
			_swim_audio_clock=maxf(0.0,_swim_audio_clock-delta)
			# Treading water at the surface: a small lap against the chest.
			_tread_audio_clock-=delta
			if not under and _tread_audio_clock<=0.0:
				_play_motion_audio("tread",-19.0)
				_tread_audio_clock=randf_range(1.4,2.2)
	elif not grounded_before and is_on_floor():
		_play_motion_audio(_ground_surface(),-18.0,global_position)

func _head_under_water() -> bool:
	var sea_surface:=get_tree().current_scene.get_node_or_null("Ocean") if get_tree().current_scene!=null else null
	if sea_surface==null or camera==null:return false
	return float(sea_surface.call("get_height",camera.global_position))-camera.global_position.y>.12

## Returns which hand (0 left, 1 right) just reached its furthest point
## forward, the moment a swimming hand enters the water, or -1. Follows the
## first-person swimming hands, or the body's wrists in third person.
func _stroke_reached() -> int:
	var reaches:=[NAN,NAN]
	var sea:=get_tree().get_first_node_in_group("underwater_world")
	var hands: Node3D=sea.get("_hands") if sea!=null else null
	if cam_mode==CAM_FPS and is_instance_valid(hands) and hands.visible and hands.get_child_count()>=2:
		for index in 2:
			var hand:=hands.get_child(index) as Node3D
			if hand.visible:reaches[index]=-hand.position.z
	elif cam_mode!=CAM_FPS:
		var rig:=get_node_or_null("Body/BeachSurvivor/Rig/Skeleton3D") as Skeleton3D
		var body:=get_node_or_null("Body") as Node3D
		if rig!=null and body!=null:
			var forward:=-body.global_basis.z.normalized()
			for index in 2:
				var bone:=rig.find_bone("Wrist.L" if index==0 else "Wrist.R")
				if bone>=0:
					var at:=rig.global_transform*rig.get_bone_global_pose(bone).origin
					reaches[index]=(at-body.global_position).dot(forward)
	var reached:=-1
	for index in 2:
		var reach: float=reaches[index]
		if is_nan(reach):_stroke_rising[index]=false;_stroke_last[index]=NAN;continue
		var last: float=_stroke_last[index]
		if not is_nan(last):
			if reach>last+.0015:_stroke_rising[index]=true
			elif reach<last-.0015:
				if _stroke_rising[index]:reached=index
				_stroke_rising[index]=false
		_stroke_last[index]=reach
	return reached

## A shark or other sea animal starts an attack.
func on_sea_attack(attacker: Node3D) -> void:
	get_node("DiveKit").call("warn",attacker)

func movement_owns_hands() -> bool:
	if _climber!=null and _climber.active:return true
	var cargo:=get_node_or_null("HuntingCargo")
	if cargo!=null and is_instance_valid(cargo.held):return true
	if get_node("SurvivorMoves").carrying():return true
	if is_instance_valid(boat_vehicle):return not boat_consumption_active()
	var suit:=get_node("ExoSuit")
	if suit.active() and (suit.flying or get_node("SuitPowers").arm_weight(1.0)>0.0): return suit.hands_free()
	if not is_swimming and is_on_floor(): return false
	if active_item in ["Harpoon Gun","Net Gun","Spear","Axe","Solar Torch"]: return false     # sea weapons and the light stay in the hand
	if build_mode or is_instance_valid(_editing): return false
	if _action != null and not str(_action.get("kind")).is_empty(): return false
	return rope_system == null or not rope_system.is_active()

func _get_movement_direction(input_dir: Vector2) -> Vector3:
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	return (right * input_dir.x + forward * input_dir.y).limit_length(1.0)

func _update_land(delta: float, direction: Vector3, sprinting: bool) -> void:
	var dodge:=get_node("Dodge");var suit:=get_node("ExoSuit")
	if dodge.rolling():
		velocity.x=dodge.way.x*dodge.speed();velocity.z=dodge.way.z*dodge.speed();velocity.y-=GRAVITY*delta
		return
	if suit.flying:
		var pace: float=suit.pace()
		var drift:=Vector2(velocity.x,velocity.z).move_toward(Vector2(direction.x,direction.z)*pace,(46.0 if direction.length_squared()>.02 else 34.0)*delta)
		velocity=Vector3(drift.x,velocity.y-GRAVITY*delta,drift.y)
		return
	if is_instance_valid(get_node("HuntingCargo").held) or get_node("SurvivorMoves").carrying():sprinting=false;direction*=.65
	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	if get_node("SurvivalProgression").stamina < 10:
		speed = WALK_SPEED * 0.8
	speed *= _climber.leg_factor()*_rider.drag()
	# Soft dry sand and wading water cost a little speed.
	if is_on_floor(): speed *= float(GROUND_SPEED.get(_footstep_surface, 1.0))
	# Feet take a moment to get going and to stop instead of snapping to speed.
	var target := Vector2(direction.x, direction.z) * speed
	var current := Vector2(velocity.x, velocity.z)
	var rate := (GROUND_ACCEL if target.length() >= current.length() else GROUND_DECEL) if is_on_floor() else AIR_ACCEL
	if not _climber.leaping or target.length_squared()>.1: current = current.move_toward(target, rate * delta)
	velocity.x = current.x
	velocity.z = current.y
	velocity.y -= GRAVITY * delta
	if is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY
		_play_motion_audio("swing",-25.0)

func _update_swimming(delta: float, direction: Vector3, water_y: float, sprinting: bool) -> void:
	var spd := SWIM_SPRINT_SPEED if sprinting else SWIM_SPEED
	if get_node("SurvivalProgression").stamina < 10:
		spd = SWIM_SPEED * 0.65
	var input_axis := Input.get_vector("move_left","move_right","move_back","move_forward")
	# The follow camera normally looks downward at the avatar, not where a
	# swimmer wants to dive. Third person uses the explicit Dive/Up controls.
	var vertical_aim := (-camera.global_basis.z).y * input_axis.y if cam_mode==CAM_FPS else 0.0
	var steering := Vector3(direction.x,vertical_aim,direction.z).limit_length(1.0)
	var depth := water_y - global_position.y
	var near_surface := depth > -WATER_EXIT_OFFSET and depth < 1.4
	velocity.x = move_toward(velocity.x,steering.x*spd,SWIM_ACCELERATION*delta)
	velocity.z = move_toward(velocity.z,steering.z*spd,SWIM_ACCELERATION*delta)
	if Input.is_action_just_pressed("jump"):
		velocity.y = WATER_JUMP_VELOCITY
	elif Input.is_action_pressed("jump"):
		velocity.y = move_toward(velocity.y, SWIM_UP_CONTINUOUS, SWIM_ACCELERATION * delta)
	elif Input.is_action_pressed("move_down"):
		velocity.y = move_toward(velocity.y, -SWIM_DOWN_SPEED, SWIM_ACCELERATION * delta)
	elif absf(vertical_aim)>.15 or not near_surface:
		velocity.y = move_toward(velocity.y, steering.y*spd, SWIM_ACCELERATION * delta)
	var surface_target := water_y + (SURFACE_SWIM_OFFSET if Vector2(velocity.x,velocity.z).length()>.35 else SURFACE_TREAD_OFFSET)
	if near_surface:
		if not Input.is_action_pressed("jump") and not Input.is_action_pressed("move_down") and absf(vertical_aim)<.15:
			var surface_velocity := clampf((surface_target-global_position.y)*4.0,-1.3,1.3)
			velocity.y=lerpf(velocity.y,surface_velocity,1.0-exp(-FLOAT_FORCE*delta))
		# Holding swim-up/aiming upward must not propel strokes into clear air.
		elif global_position.y>=surface_target+.05 and not Input.is_action_just_pressed("jump"):
			velocity.y=minf(velocity.y,0.0)
	if depth > MAX_SWIM_DEPTH:
		velocity.y = move_toward(velocity.y, 0.0, SWIM_DECELERATION * delta)

# Walk up small steps (stairs / curbs) without jumping — mobile friendly.
# Runs right before move_and_slide: if walking into an obstacle that is lower
# than MAX_STEP_HEIGHT, lift the body onto it so the slide can carry it over.
func _try_step_up() -> void:
	# The compact timber flight alone may exceed the ordinary ground limit.
	floor_max_angle = PI/4.0
	for collision_index in get_slide_collision_count():
		var floor_body := get_slide_collision(collision_index).get_collider() as Node3D
		if floor_body != null and _find_piece_name(floor_body)=="Stairs":
			floor_max_angle=deg_to_rad(50.0)
		elif floor_body != null and floor_body.is_in_group("island_ground"):
			# Loose earth gives under the boots: no pit may hold him.
			var dug := floor_body.get_parent().get_node_or_null("DugGround")
			if dug!=null and dug.bare(global_position): floor_max_angle=deg_to_rad(58.0)
	if is_swimming or not is_on_floor() or velocity.y > 0.1:
		return
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var speed := horiz.length()
	if speed < 0.5:
		return
	var motion := horiz.normalized() * (speed * get_physics_process_delta_time() + STEP_PROBE_FORWARD)
	var params := PhysicsTestMotionParameters3D.new()
	var result := PhysicsTestMotionResult3D.new()
	params.from = global_transform
	params.motion = motion
	# Free to move at current height — normal walking, nothing to step over.
	if not PhysicsServer3D.body_test_motion(get_rid(), params, result):
		return
	var next_body := instance_from_id(result.get_collider_id()) as Node3D
	if next_body != null and _find_piece_name(next_body)=="Stairs":
		floor_max_angle=deg_to_rad(50.0)
	# Blocked ahead: find how much lift clears the obstacle (stairs risers up to
	# MAX_STEP_HEIGHT). Tall walls (2.5 m) stay blocked at every probe height.
	# Probe only within the allowed curb height, then verify a supported landing.
	var needed := -1.0
	for h in [0.06, 0.12, 0.18, 0.24, MAX_STEP_HEIGHT]:
		var tf := global_transform.translated(Vector3(0.0, h, 0.0))
		params.from = tf
		params.motion = motion
		if not PhysicsServer3D.body_test_motion(get_rid(), params, result):
			needed = h
			break
	if needed < 0.0:
		return
	# Verify overhead clearance and a real walkable landing. Partial 5 cm lifts
	# were cancelled by gravity before the body ever cleared a stair riser.
	params.from = global_transform
	params.motion = Vector3.UP * needed
	if PhysicsServer3D.body_test_motion(get_rid(), params, result):
		return
	params.from = global_transform.translated(Vector3.UP * needed + motion)
	params.motion = Vector3.DOWN * (needed + 0.08)
	if not PhysicsServer3D.body_test_motion(get_rid(), params, result) or result.get_collision_normal().y < cos(floor_max_angle):
		return
	var rise := needed + result.get_travel().y
	if rise <= 0.01 or rise > MAX_STEP_HEIGHT:
		return
	global_position.y += rise
	velocity.y = 0.0
const FIRES := ["Bow","Spear","Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword","Harpoon Gun","Net Gun","Exo Suit"]
const FLOATING := preload("res://scripts/floating_things.gd")
func near_debris() -> Node3D:
	if build_mode or is_instance_valid(boat_vehicle):return null
	# In the water a hunted body, a bag or a log goes straight into the bag.
	if is_swimming:
		var body:=FLOATING.near(self,NEARBY_PICKUP_RANGE)
		if body!=null:return body
	if aim_valid and is_instance_valid(aim_collider) and aim_distance<=PICKUP_RANGE and aim_collider.is_in_group("debris"):return aim_collider
	# What the hand points at goes first; only free hands reach for the rest.
	if not is_swimming and aim_valid and is_instance_valid(aim_collider) and aim_distance<=PICKUP_RANGE and _usable_with(aim_collider,active_item):return null
	var best: Node3D=null;var least:=NEARBY_PICKUP_RANGE
	for piece in get_tree().get_nodes_in_group("debris"):
		if not piece is Node3D or piece.is_queued_for_deletion() or piece.get("collected")==true:continue
		var apart:=global_position.distance_to(piece.global_position)
		if apart<least:least=apart;best=piece
	if best==null:best=FLOATING.near(self,NEARBY_PICKUP_RANGE)
	return best

## Flying in the suit he collects what he looks at, unless he is in a fight.
func _suit_catch() -> Node3D:
	var bag: Node = get_node("RobotArmy").remote.bag
	return null if not bag.own_flight() or get_node("RobotDirector").fighting() else bag.target()

func _handle_pickup() -> void:
	if not Input.is_action_just_pressed("interact"):
		return
	if is_instance_valid(get_node("HuntingCargo").held):get_node("HuntingCargo").place();return
	if get_node("SurvivorMoves").carrying():get_node("SurvivorMoves").put_down();return
	if get_node("RobotDirector").finish():return
	if not _rider.caption().is_empty() or _rider.active:_rider.use();return
	if get_node("ExoSuit").aimed():get_node("ExoSuit").toggle();return
	if _suit_catch()!=null:get_node("RobotArmy").remote.bag.collect();return
	if cup.use_fire():return
	if unlit_fire()!=null:unlit_fire().call("interact_survival",self);return
	if _climber.active or not _climber.in_reach().is_empty():_climber.use();return
	if get_node("IslandMissions").use():return
	var salvage_target:=get_node("OceanSalvage").aimed_cache() as StaticBody3D
	if salvage_target!=null:get_node("OceanSalvage").start_recovery(salvage_target);return
	var bottle_target:=get_node("TreasureHunt").aimed_bottle() as StaticBody3D
	if bottle_target!=null:get_node("TreasureHunt").start_open(bottle_target);return
	if get_node("StoryMissions").aimed_prop()!=null:get_node("StoryMissions").use_prop();return
	if is_instance_valid(boat_vehicle):_handle_boat_interaction();return
	if is_swimming and near_debris()!=null:_collect_debris(near_debris());return
	var bitten_deck:=get_node("RaftDefense").aimed_repair() as Node3D
	if bitten_deck!=null:get_node("RaftDefense").start_repair(bitten_deck);return
	if aim_valid and is_instance_valid(aim_collider) and aim_distance<=PICKUP_RANGE and aim_collider.is_in_group("animal_carcass"):
		_equipment.cancel_draw();get_node("HuntingCargo").open(aim_collider);return
	if aim_valid and is_instance_valid(aim_collider) and aim_distance<=PICKUP_RANGE and (aim_collider.is_in_group("interactable_boat") or aim_collider.is_in_group("boat_workshop")):
		_equipment.cancel_draw();aim_collider.call("interact_survival",self);return
	if active_item.begins_with("Guard "):get_node("RobotWorkshop").install(active_item);return
	if active_item=="Nova":get_node("RobotDirector").nova().let_out();return
	if active_item.ends_with(" Robot"):get_node("RobotArmy").wake(active_item.trim_suffix(" Robot"));return
	if active_item=="Fishing Rod" and _fishing_catch:
		_handle_selected_item_use()
		return
	if active_item in ["Pickaxe","Shovel","Paddle","Anchor"] and not (active_item=="Shovel" and aim_collider is PlantInstance):
		get_node("SurvivalTools").call("use")
		return
	if _aimed_lamp()!=null and active_item in ["Torch","Burning Torch"]:
		_aimed_lamp().call("interact_survival",self);return
	# Anything floating within arm's reach is simply taken, above or below the
	# raft; farther things are for the rope gun.
	var close_by:=near_debris()
	if close_by!=null and (is_swimming or active_item not in FIRES):_collect_debris(close_by);return
	# SHOOT is dedicated to the selected bow; CLIMB has its own touch button.
	if active_item in ["Bow","Spear","Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword","Harpoon Gun","Net Gun","Exo Suit","Bandage", "Diving Tank", "Torch","Burning Torch","Medkit","Can","Tumbler","Solar Torch","Binoculars","Walkie Talkie","WindGenerator","ElectricLamp","Wire"] and (active_item!="ElectricLamp" or _held_led_target()==null):
		_handle_selected_item_use()
		return
	# Boarding the raft from the water takes priority over pickups: when the
	# player is swimming right next to the raft/foundation, E climbs them out
	# (the mobile CLIMB button calls climb_out() directly — same result).
	if is_swimming and can_climb_out():
		climb_out()
		return
	if not preload("res://scripts/garden_items.gd").box_crop(active_item).is_empty():
		_handle_selected_item_use()
		return
	# --- Planting: use a seed item on an aimed, empty planter ---
	if aim_valid and aim_collider != null:
		if aim_distance <= PICKUP_RANGE:
			var survival_target: Node = aim_collider
			while survival_target != null:
				if survival_target.has_method("interact_survival"):
					survival_target.call("interact_survival", self)
					return
				survival_target = survival_target.get_parent()
		var planter := _find_planter_ancestor(aim_collider)
		if planter != null:
			if aim_distance > PICKUP_RANGE:
				return
			if active_item == "Water":
				if Inventory.has("Water", 1) and planter.water_soil():
					Inventory.remove("Water", 1)
					_queue_save()
					play_action("water",0.9,aim_point)
					_hud_toast("SOIL WATERED")
				return
			if active_item == "Sand":
				if Inventory.has("Sand", 1) and planter.add_sand():
					Inventory.remove("Sand", 1)
					play_world_sfx(PICKUP_SOUND, -9.0)
					_hud_toast("SAND ADDED TO SOIL")
				return
			if not planter.has_plant():
				var seed_name: String = ""
				if PlantDB.crop_for_item(active_item)!="" and Inventory.has(active_item, 1):
					seed_name = active_item
				else:
					seed_name = _find_fitting_seed(planter)
				if seed_name != "" and planter.plant_seed(PlantDB.crop_for_item(seed_name)):
					Inventory.remove(seed_name, 1)
					play_action("plant",0.75,aim_point)
					_queue_save()
					_hud_toast("PLANTED "+PlantDB.crop_for_item(seed_name).to_upper()+" · WATER TO KEEP SOIL MOIST")
				else:_hud_toast("SELECT A CROP THAT FITS THIS POT · TREES NEED A TREE POT")
			return
	if aim_valid and aim_collider != null:
		if aim_collider.is_in_group("debris") and aim_distance <= PICKUP_RANGE:
			_collect_debris(aim_collider)
			return
		# The Door's swinging leaf is its own StaticBody3D, so walk up the
		# tree to find the piece root that owns the togglable script (Door).
		var toggler: Node = aim_collider
		while toggler != null and not ("toggle" in toggler):
			toggler = toggler.get_parent()
		if toggler != null:
			play_action("door_close" if bool(toggler.get("is_open")) else "door",0.55,aim_point)
			# The leaf starts moving when the hand reaches it, not on the button press.
			if toggler is Door: toggler.toggle(0.2)
			else: toggler.toggle()
			return
	if _is_sand_surface_hit():
		if PlantDB.crop_for_item(active_item)!="":
			_plant_on_ground()
			return
		if _sand_gather_cooldown > 0.0:
			return
		var gathered := "Soil" if aim_point.y > 1.0 else "Sand"
		var overflow := Inventory.add(gathered, 1)
		if overflow == 0:
			get_node("SurvivorMoves").dig(aim_point,aim_normal)
			_sand_gather_cooldown = 1.15
			Inventory.notify_pickup(gathered,1)
			play_action("scoop",1.15,aim_point)
			_hud_toast(gathered.to_upper()+"  +1")
		else:
			_hud_toast("BAG FULL")
		return
	if active_item == "Bow":
		_handle_selected_item_use()
		return
	if aim_collider == null or not aim_collider.is_in_group("debris"):
		for d in get_tree().get_nodes_in_group("debris"):
			if d is Node3D and is_instance_valid(d):
				if global_position.distance_to(d.global_position) <= NEARBY_PICKUP_RANGE:
					_collect_debris(d)
					return

	_handle_selected_item_use()


func _handle_selected_item_use() -> void:
	if preload("res://scripts/garden_items.gd").CROPS.has(active_item) or not preload("res://scripts/garden_items.gd").box_crop(active_item).is_empty() or not preload("res://scripts/garden_items.gd").seed_crop(active_item,true).is_empty():_garden_prep().use(active_item);return
	if active_item=="Wire":_power_wiring().use();return
	if active_item.is_empty() and get_node("SurvivalProgression").call("can_refill_air"):
		get_node("SurvivalProgression").call("refill_air");return
	if active_item in preload("res://scripts/survival_tool_visual.gd").ITEMS:
		get_node("SurvivalTools").call("use")
		return
	if active_item == "WindGenerator" and Inventory.has(active_item,1):
		select_piece_for_build(BUILD_RECIPE_NAMES.find(active_item))
		return
	if active_item=="Nova":get_node("RobotDirector").nova().let_out();return
	if active_item.ends_with(" Robot"):get_node("RobotArmy").wake(active_item.trim_suffix(" Robot"));return
	if active_item in ["Medkit","Can","Tumbler"] or FOOD_RULES.edible(active_item):
		get_node("SurvivalServices").call("use_item",active_item)
		return
	match active_item:
		"Salvage Pistol","Scrap Rifle","Arc Cannon":
			get_node("Firearms").call("pull_trigger")
			return
		"Power Sword":
			get_node("PowerSword").call("swing")
			return
		"Harpoon Gun","Net Gun":
			get_node("SeaWeapons").call("trigger")
			return
		"Stone":
			_climber.throw_stone()
			return
		"Exo Suit":
			get_node("ExoSuit").call("toggle")
			return
		"Solar Torch","Binoculars","Walkie Talkie","ElectricLamp":
			get_node("PortableElectronics").call("use")
			return
		"Torch","Burning Torch":
			get_node("SurvivalProgression").call("use_torch")
		"Bandage":
			if Stats.health < 100 and Inventory.has("Bandage", 1):
				Inventory.remove("Bandage", 1)
				play_action("bandage",1.2)
				Stats.change_health(25)
				_hud_toast("BANDAGED · +25 HEALTH")
			return
		"Diving Tank":
			if get_node("SurvivalProgression").call("toggle_tank"):
				_update_hand_item()
			return
		"Bow":
			_equipment.call("begin_draw")
			return
		"Spear":
			_equipment.call("begin_draw")
			return
		"Fishing Rod":
			if _fishing_catch:
				if _action.kind=="take_fish":return
				if not Inventory.can_store_rewards({"Fish":1}):
					_hud_toast("BAG FULL · FISH STAYS ON THE LINE")
					return
				play_action("take_fish",0.85,_equipment.call("catch_position"),"Fish")
				return
			if _fishing_time_remaining > 0.0:
				return
			if _fishing_cooldown > 0.0:
				_hud_toast("FISHING LINE IS RESTING")
				return
			if is_swimming:
				_hud_toast("CAST FROM THE RAFT OR SHORE")
				return
			if not _valid_fishing_cast():
				_hud_toast("AIM DOWN AT OPEN WATER TO CAST")
				return
			_fishing_time_remaining = randf_range(4.0, 6.5)
			play_action("cast",0.8,_fishing_cast_target)
			_equipment.call("show_cast", _fishing_cast_target)
			_fishing_cooldown = 7.5
			_hud_toast("LINE IN THE WATER...")
			return
		"Sail Kit":
			_install_raft_upgrade(1)
			return
		"Motor Kit":
			_install_raft_upgrade(2)
			return
		"Rowboat Kit":
			_install_rowboat()
			return
		"Life Vest":
			if life_vest_equipped:
				_hud_toast("LIFE VEST ALREADY EQUIPPED")
				return
			if Inventory.has("Life Vest", 1):
				Inventory.remove("Life Vest", 1)
				life_vest_equipped = true
				_apply_life_vest_visual()
				_queue_save()
				_hud_toast("LIFE VEST EQUIPPED  •  DAMAGE REDUCED")
			return


func _install_raft_upgrade(tier: int) -> void:
	var raft := _get_raft_node()
	if raft == null or global_position.distance_to(raft.global_position) > 9.0:
		_hud_toast("STAND ON YOUR RAFT TO INSTALL")
		return
	if tier <= raft_upgrade_tier:
		_hud_toast("THAT RAFT UPGRADE IS ALREADY INSTALLED")
		return
	var item_name := "Sail Kit" if tier == 1 else "Motor Kit"
	if not Inventory.has(item_name, 1):
		return
	Inventory.remove(item_name, 1)
	raft_upgrade_tier = maxi(raft_upgrade_tier, tier)
	if raft.has_method("set_upgrade_tier"):
		raft.call("set_upgrade_tier", raft_upgrade_tier)
	play_action("install",1.0,raft.global_position)
	_queue_save()
	_hud_toast("SAIL INSTALLED  •  MAP TO PLOT A COURSE" if tier == 1 else "OUTBOARD MOTOR INSTALLED  •  SPEED UPGRADED")

func _install_rowboat() -> void:
	var workshop:=get_node("BoatBuilding")
	if workshop.ready_to_launch:workshop.launch();return
	if not workshop.start_build():_hud_toast("USE A ROWBOAT KIT ON YOUR RAFT, OR BUILD AT A BOAT WORKSHOP")


func _tick_fishing(delta: float) -> void:
	_fishing_cooldown = maxf(0.0, _fishing_cooldown - delta)
	if _fishing_time_remaining <= 0.0:
		return
	if active_item != "Fishing Rod" or is_swimming:
		_fishing_time_remaining = 0.0
		return
	var before := _fishing_time_remaining
	_fishing_time_remaining = maxf(0.0, _fishing_time_remaining - delta)
	# Owner (2026-12-22): a longer reel with four handle turns.
	var reel_time: float=preload("res://scripts/survival_equipment.gd").FISH_REEL_DURATION
	if before>reel_time and _fishing_time_remaining<=reel_time:play_action("reel",reel_time,_fishing_cast_target)
	if _fishing_time_remaining <= 0.0:
		_fishing_catch = true
		_hud_toast("FISH ON THE LINE · TAP THE HAND TO TAKE IT")
		_queue_save()

func take_fishing_catch() -> bool:
	# One atomic transfer at the visible unhook contact, including late overflow.
	if not _fishing_catch or active_item!="Fishing Rod" or is_swimming or build_mode or get_tree().paused or GameSettings.is_open:return false
	var hud:=get_node("CanvasLayer/SurvivalHUD")
	if hud.call("gameplay_input_blocked") or not Inventory.try_exchange({}, {"Fish":1}):return false
	_fishing_catch=false
	_equipment.call("_update_cast")
	Inventory.notify_pickup("Fish",1)
	var progress:=get_node_or_null("SurvivalProgression")
	if progress!=null:progress.call("record","catch_fish")
	_queue_save()
	return true

func _valid_fishing_cast() -> bool:
	if camera == null or is_swimming:
		return false
	var fishing_ocean := get_parent().get_node_or_null("Ocean")
	if fishing_ocean == null:
		return false
	var start := camera.global_position
	var direction := -camera.global_basis.z
	if direction.y >= -0.03:
		return false
	var distance: float = (float(fishing_ocean.call("get_height", start)) - start.y) / direction.y
	if distance < 2.0 or distance > 28.0:
		return false
	var end := start + direction * distance
	var query := PhysicsRayQueryParameters3D.create(start, end, 1, [get_rid()])
	var clear := get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	if clear:
		_fishing_cast_target = end
	return clear


## Sets a pile from the bag down a step ahead, on whatever is there.
func drop_on_ground(item: String, amount: int) -> void:
	var ahead := global_position - global_basis.z * 1.3
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * .4, ahead + Vector3.UP * .4, 1, [get_rid()])
	var space := get_world_3d().direct_space_state
	if not space.intersect_ray(ray).is_empty(): ahead = global_position
	# It leaves the hands and falls, looking like what it is.
	var made := _spawn_item_pickup(item, amount, ahead.lerp(global_position, .35) + Vector3.UP * .45)
	if made != null: made.call("lie_down");made.set("falling", true);made.set("fall_exclude", [get_rid()] as Array[RID])
	play_world_sfx(preload("res://scripts/contact_audio.gd").pick_action("cloth"), -14.0)

func _spawn_item_pickup(item_name: String, amount: int, at: Vector3) -> Node3D:
	if amount <= 0:
		return null
	var pickup := ITEM_PICKUP_SCENE.instantiate()
	if pickup == null or not (pickup is Node3D):
		if pickup != null:
			pickup.free()
		return null
	pickup.set("item_name", item_name)
	pickup.set("amount", amount)
	var scene_root := get_tree().current_scene
	if scene_root == null:
		scene_root = get_parent()
	if scene_root == null:
		pickup.free()
		return null
	scene_root.add_child(pickup)
	(pickup as Node3D).global_position = at
	return pickup as Node3D


func _get_aimed_shark() -> Node3D:
	if not aim_valid or aim_collider == null:
		return null
	var current: Node = aim_collider
	for _step in range(5):
		if current == null:
			break
		if current.is_in_group("shark") or current.is_in_group("huntable_animal"):
			return current as Node3D
		current = current.get_parent()
	return null


func _apply_life_vest_visual() -> void:
	if not life_vest_equipped or _body_visual == null:
		return
	if _life_vest_visual != null and is_instance_valid(_life_vest_visual):
		return
	var vest_mesh := BoxMesh.new()
	vest_mesh.size = Vector3(0.48, 0.34, 0.3)
	_life_vest_visual = MeshInstance3D.new()
	_life_vest_visual.name = "LifeVestVisual"
	_life_vest_visual.mesh = vest_mesh
	_life_vest_visual.position = Vector3(0.0, 0.08, -0.015)
	var vest_material := StandardMaterial3D.new()
	vest_material.albedo_color = Color(0.95, 0.34, 0.12)
	vest_material.roughness = 0.8
	_life_vest_visual.material_override = vest_material
	_life_vest_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_visual.add_child(_life_vest_visual)


func take_shark_damage(amount: float) -> void:
	play_world_sfx(CONTACT_AUDIO.pick_action("water"),-4.0,global_position)
	var reduction := 0.38 if life_vest_equipped else 1.0
	Stats.change_health(-amount * reduction)
	_hud_toast("SHARK BITE  •  LIFE VEST ABSORBED IMPACT" if life_vest_equipped else "SHARK BITE  •  GET TO THE RAFT")


func _on_player_died() -> void:
	if is_instance_valid(boat_vehicle):boat_vehicle.call("_release_driver")
	set_physics_process(false)
	get_node("SurvivalServices").call("on_death")
	var hud: Node = get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud != null and hud.has_method("show_death"):
		hud.call("show_death")
	else:
		_hud_toast("YOU DIED")


func respawn_from_death() -> void:
	var raft := _get_raft_node()
	if raft != null:
		global_position = raft.global_position + Vector3(0.0, 1.4, 0.0)
	velocity = Vector3.ZERO
	is_swimming = false
	Stats.reset()
	set_physics_process(true)
	_queue_save()
	var boats:=get_node("BoatBuilding")
	_hud_toast("BACK ON THE RAFT · ALL ITEMS KEPT"+(" · BOAT READY TO RELAUNCH" if boats.ready_to_launch else (" · BOAT BESIDE RAFT" if is_instance_valid(boats.boat) else "")),4.0)

func boat_consumption_active() -> bool:
	return (_action!=null and _action.kind in ["eat","drink","bandage","board_boat","leave_boat"]) or get_node("OceanSalvage").busy()

func can_use_item_in_boat() -> bool:
	return Inventory.has(active_item,1) and (FOOD_RULES.edible(active_item) or active_item in ["Medkit","Bandage"] or active_item in ["Can","Tumbler"])

func _handle_boat_interaction() -> void:
	if not is_instance_valid(boat_vehicle):return
	if not boat_vehicle.transition_kind.is_empty():return
	var salvage_target:=get_node("OceanSalvage").aimed_cache() as StaticBody3D
	if salvage_target!=null:get_node("OceanSalvage").start_recovery(salvage_target);return
	var bottle_target:=get_node("TreasureHunt").aimed_bottle() as StaticBody3D
	if bottle_target!=null:get_node("TreasureHunt").start_open(bottle_target);return
	if can_use_item_in_boat():
		if boat_consumption_active():return
		boat_vehicle.clear_course()
		if active_item=="Bandage":_handle_selected_item_use()
		else:get_node("SurvivalServices").use_item(active_item)
	else:boat_vehicle.disembark()


func request_course_to(island: Node3D) -> bool:
	if island == null or not is_instance_valid(island):
		_hud_toast("ISLAND NOT AVAILABLE")
		return false
	var raft := navigation_vehicle()
	if raft == null or not raft.has_method("set_course"):
		_hud_toast("NO SAILING RAFT FOUND")
		return false
	if raft.get("anchored")==true:
		_hud_toast("RAISE YOUR ANCHOR BEFORE SAILING")
		return false
	if float(raft.call("get_navigation_speed"))<=0.0:
		_hud_toast("BUILD A ROWBOAT OR INSTALL A SAIL KIT FIRST")
		return false
	if bool(raft.call("set_course", island.global_position,float(island.get_meta("arrival_radius",14.0)))):
		raft.set_meta("course_label",str(island.get_meta("map_label",island.name)))
		_queue_save()
		_hud_toast("ROWBOAT COURSE SET · JOYSTICK OVERRIDES STEERING" if raft.is_in_group("player_boat") else "COURSE SET  •  HOLD ON WHILE THE RAFT SAILS")
		return true
	_hud_toast("ISLAND IS ALREADY WITHIN REACH")
	return false

func navigation_vehicle() -> Node3D:
	return boat_vehicle if is_instance_valid(boat_vehicle) else _get_raft_node()


func _find_planter_ancestor(n: Node3D) -> Planter:
	var cur: Node = n
	for _i in range(4):
		if cur == null:
			break
		if cur is Planter:
			return cur as Planter
		cur = cur.get_parent()
	return null


## Plant the held crop directly on reachable, dry island ground.
func _plant_on_ground() -> bool:
	var crop:String=PlantDB.crop_for_item(active_item)
	if crop=="" or not Inventory.has(active_item,1) or not _is_sand_surface_hit():return false
	var island:=_find_island_ancestor(aim_collider)
	if island==null or aim_point.y<0.4 or aim_normal.y<0.82:
		_hud_toast("PLANT ON DRY, FLAT ISLAND GROUND")
		return false
	if get_tree().get_nodes_in_group("ground_plot").size()>=64:
		_hud_toast("HARVEST AN EXISTING GROUND CROP FIRST");return false
	for wild in get_tree().get_nodes_in_group("island_wild_plants"):
		if wild.blocks_crop(aim_point):
			_hud_toast("GATHER PLANTS OR CHOP THE TREE TO CLEAR THIS GROUND");return false
	for tree in get_tree().get_nodes_in_group("biome_resource"):
		if tree.required_tool!="Axe" or tree.health<=0 or tree.growth<1:continue
		if Vector2(tree.global_position.x-aim_point.x,tree.global_position.z-aim_point.z).length()<2:
			_hud_toast("CHOP THIS TREE TO CLEAR THE GROUND FIRST");return false
	for plot in get_tree().get_nodes_in_group("ground_plot"):
		if plot.global_position.distance_to(aim_point)<1.1:
			_hud_toast("LEAVE SPACE BETWEEN CROPS");return false
	var query:=PhysicsShapeQueryParameters3D.new()
	var space:=SphereShape3D.new();space.radius=0.45
	query.shape=space;query.transform.origin=aim_point+Vector3.UP*0.5
	query.collision_mask=1;query.exclude=[get_rid(),aim_collider.get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
		_hud_toast("CLEAR SOME SPACE FOR THIS CROP");return false
	var bed:=preload("res://scripts/ground_plot.gd").new()
	bed.position=island.to_local(aim_point)
	island.add_child(bed)
	if not bed.plant_seed(crop):bed.queue_free();return false
	Inventory.remove(active_item,1)
	for wild in get_tree().get_nodes_in_group("island_wild_plants"):
		wild.advance(0.01)
	play_action("plant",0.75,aim_point);_queue_save()
	_hud_toast("PLANTED "+crop.to_upper()+" · GROWING ON ISLAND SOIL")
	return true

func _serialize_ground_crops() -> Array:
	var crops:Array=[]
	for plot in get_tree().get_nodes_in_group("ground_plot"):
		if plot.is_queued_for_deletion() or not plot.has_plant():continue
		crops.append({"island":str(plot.get_parent().get_path()),"p":[plot.position.x,plot.position.y,plot.position.z],"plant":plot.save_plant_state(),"moisture":plot.moisture})
	return crops

func _restore_ground_crops(sliced: bool = false) -> void:
	var saved:Variant=Inventory.loaded_meta.get("ground_crops",[])
	if not saved is Array:return
	for entry in saved.slice(0,64):
		if not entry is Dictionary or not entry.get("plant") is Dictionary:continue
		var values:Variant=entry.get("p",[])
		if not values is Array or values.size()!=3:continue
		var at:=Vector3(float(values[0]),float(values[1]),float(values[2]))
		if not at.is_finite() or at.length()>3000:continue
		var island:=get_node_or_null(str(entry.get("island",""))) as Node3D
		if island==null or not island.is_in_group("island"):continue
		var bed:=preload("res://scripts/ground_plot.gd").new()
		bed.position=at;island.add_child(bed)
		bed.moisture=clampf(float(entry.get("moisture",0.75)),0,1)
		bed.restore_plant_state(entry.plant)
		if not bed.has_plant():bed.queue_free()
		if sliced and FRAME_WORK_BUDGET.exhausted(8):
			await get_tree().process_frame
			if not is_inside_tree(): return

func _find_fitting_seed(planter: Planter) -> String:
	var cat: String = planter.category_name()
	var db: Node = get_node_or_null("/root/PlantDB")
	if db == null:
		return ""
	var order: Array = range(Inventory.HOTBAR_COUNT) + range(Inventory.BAG_START, Inventory.SLOT_COUNT)
	for i in order:
		var it: String = Inventory.slot_item(i)
		if PlantDB.crop_for_item(it) == "" or Inventory.slot_count(i) <= 0:
			continue
		var def: Dictionary = db.get_def(PlantDB.crop_for_item(it))
		if def.is_empty():
			continue
		if def.get("planter_categories", []).has(cat):
			return it
	return ""

func _collect_debris(debris: Node3D) -> void:
	if debris == null or not is_instance_valid(debris) or debris.get("collected") == true:
		return
	if not debris.is_in_group("debris"):
		FLOATING.take(self,debris);return
	var item_name: String = str(debris.get("item_name"))
	if item_name.is_empty() or item_name == "null":
		return
	# Keep the pickup in the world when the bag is full; a failed pickup must
	# never delete resources or permanently consume a one-time island item.
	var pickup_amount := 1
	if "amount" in debris:
		pickup_amount = maxi(1, int(debris.get("amount")))
	var overflow := Inventory.add(item_name, pickup_amount)
	if pickup_amount>overflow:Inventory.notify_pickup(Inventory.canonical_item(item_name),pickup_amount-overflow)
	if overflow > 0:
		if overflow < pickup_amount and debris.has_method("set_pickup_amount"):
			debris.call("set_pickup_amount", overflow)
		return
	play_action("grab",.85,debris.global_position,Inventory.canonical_item(item_name))
	debris.set("collected", true)
	get_node("SurvivalProgression").call("record","collect_debris")
	if debris.has_method("get_pickup_id"):
		Inventory.mark_island_pickup_collected(str(debris.call("get_pickup_id")))
	play_world_sfx(PICKUP_SOUND,-8.0,debris.global_position)
	debris.queue_free()

# ============================================================
# BUILD SYSTEM — PROCESS & INPUT
# ============================================================
func _process(delta: float) -> void:
	_advance_look(delta)
	_settle_orbit(delta)
	_tick_save(delta)
	_tick_fishing(delta)
	_tick_build_action(delta)
	_update_hud()
	_poll_gameplay_actions()
	# Quick-save (F5) works in every mode — snapshots slot "quick".
	if Input.is_action_just_pressed("quick_save"):
		quick_save()
	# Keep the placement ghost current even when the player is not generating
	# input events. Mobile previews are throttled to 30 Hz to limit physics work.
	if build_mode and ghost != null and is_instance_valid(ghost) and _editing == null:
		if _mobile_build_preview:
			_build_preview_timer += delta
			if _build_preview_timer >= MOBILE_BUILD_PREVIEW_INTERVAL:
				_build_preview_timer = 0.0
				_update_build_preview()
		else:
			_update_build_preview()
	else:
		_build_preview_timer = 0.0


## Poll edge-triggered gameplay actions here rather than relying on input-event
## delivery. Mobile controls emulate actions with Input.action_press(), which
## updates action state but does not send an unhandled InputEvent to this node.
func _poll_gameplay_actions() -> void:
	if get_node("RobotArmy").remote.on:              # the machine's own hand
		if Input.is_action_just_pressed("interact") and get_node("RobotArmy").awake():get_node("RobotArmy").remote.bag.collect()
		return
	if get_node("SurvivalServices").busy():return
	var hud: Node = get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud != null and hud.has_method("gameplay_input_blocked") \
			and bool(hud.call("gameplay_input_blocked")):
		return
	if get_node("SurvivorMoves").carrying():
		if Input.is_action_just_pressed("interact"):get_node("SurvivorMoves").put_down()
		return
	if is_instance_valid(get_node("HuntingCargo").held):
		if Input.is_action_just_pressed("interact"):get_node("HuntingCargo").place()
		return
	if is_instance_valid(boat_vehicle):
		if Input.is_action_just_pressed("interact"):_handle_boat_interaction()
		if Input.is_action_just_pressed("jump"):boat_vehicle.disembark()
		return
	if _editing != null:
		_poll_edit_actions()
		return
	# E double-click: pickup a piece for editing (works in and out of build mode).
	if Input.is_action_just_pressed("interact") and active_item not in ["Bow","Spear","Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword"]:
		_handle_double_click_edit()
		if _editing != null:
			_update_edit_follow()
			crosshair.set_state(crosshair.State.BUILD)
			return
	if Input.is_action_just_pressed("build"):
		_toggle_build()
	if Input.is_action_just_pressed("cycle_build") and build_mode:
		_cycle_build_piece()
	if build_mode:
		_poll_build_mode_actions()
		return
	_f3_held = false
	if not get_node("RobotArmy").remote.on:_handle_pickup()
	var aimed_pickup := aim_valid and aim_collider != null \
			and aim_collider.is_in_group("debris") and aim_distance <= PICKUP_RANGE
	if aimed_pickup:
		crosshair.set_state(crosshair.State.ITEM)
	elif aim_valid and aim_collider != null and "toggle" in aim_collider:
		crosshair.set_state(crosshair.State.ITEM)
	elif _is_sand_surface_hit():
		crosshair.set_state(crosshair.State.ITEM)
	else:
		crosshair.set_state(crosshair.State.NONE)


func _poll_edit_actions() -> void:
	if Input.is_action_just_pressed("place_build"):
		_update_edit_follow()
		_confirm_edit()
		return
	if Input.is_action_just_pressed("remove_build"):
		_remove_editing()
		return
	if Input.is_action_just_pressed("build"):
		_cancel_edit()
		return
	if Input.is_action_just_pressed("rotate_build"):
		_rotate_build()
	if Input.is_action_just_pressed("rotate_build_x"):
		_rotate_build_x()
	_update_edit_follow()
	crosshair.set_state(crosshair.State.BUILD)


func _poll_build_mode_actions() -> void:
	if not _pending_build.is_empty(): return
	if Input.is_action_just_pressed("rotate_build"):
		_rotate_build()
	if Input.is_action_just_pressed("rotate_build_x"):
		_rotate_build_x()
	var f3_down := Input.is_key_pressed(KEY_F3)
	if f3_down and not _f3_held:
		build_overlay = not build_overlay
		if not build_overlay:
			_clear_overlay_markers()
	_f3_held = f3_down
	crosshair.set_state(crosshair.State.BUILD)
	# Validate on the exact placement action so a stale preview cannot be used.
	if Input.is_action_just_pressed("place_build"):
		_update_build_preview()
		_begin_build_action()
		_build_preview_timer = 0.0


func _unhandled_input(event: InputEvent) -> void:
	_handle_camera_and_hotbar_input(event)
	# The HUD normally handles map/crafting keys first; keep this fallback for
	# scenes where the HUD is hidden or replaced.
	var hud: Node = get_node_or_null("CanvasLayer/SurvivalHUD")
	if event.is_action_pressed("toggle_map"):
		if hud != null and hud.has_method("toggle_map"):
			hud.call("toggle_map")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_crafting"):
		if hud != null and hud.has_method("toggle_crafting"):
			hud.call("toggle_crafting")
		get_viewport().set_input_as_handled()

func _toggle_build() -> void:
	if is_instance_valid(boat_vehicle):return
	if _editing != null:
		_cancel_edit()
		return
	if build_pieces.is_empty():
		return
	build_mode = !build_mode
	if _action != null: _action.call("_process",0.0)
	if build_mode:
		_hud_toast("BUILD MODE · CHOOSE A PIECE, THEN PLACE THE GREEN PREVIEW")
		build_rotation = 0.0
		build_rotation_x = 0.0
		_spawn_ghost()
	elif ghost:
		if is_instance_valid(_build_grid): _build_grid.visible = false
		if is_instance_valid(_room_preview): _room_preview.visible = false
		ghost.queue_free()
		ghost = null
		if _debug_markers_root != null and is_instance_valid(_debug_markers_root):
			_debug_markers_root.queue_free()
			_debug_markers_root = null
			_debug_target_marker = null
			_debug_actual_marker = null
		_clear_overlay_markers()

var _build_preview_root: Node3D = null
## Answer of the land solver behind the present ghost; empty on the raft.
var _ghost_land := {}
var _edit_land := {}
var _edit_on_land := false

func _get_build_preview_root() -> Node3D:
	if _build_preview_root != null and is_instance_valid(_build_preview_root):
		return _build_preview_root
	var root: Node = get_tree().current_scene
	if root == null:
		root = get_tree().root
	_build_preview_root = Node3D.new()
	_build_preview_root.name = "BuildPreviewRoot"
	root.add_child(_build_preview_root)
	return _build_preview_root

func _spawn_ghost() -> void:
	if ghost:
		ghost.queue_free()
	ghost = build_pieces[selected_piece_index].instantiate()
	ghost.scale = Vector3.ONE
	ghost.visible = false
	_get_build_preview_root().add_child(ghost)
	ghost.global_position = aim_point
	# Disable ALL collision shapes (some pieces have several, e.g. stairs steps)
	for col in ghost.find_children("*", "CollisionShape3D", true, false):
		(col as CollisionShape3D).disabled = true
	if _ghost_valid_mat == null:
		_ghost_valid_mat = StandardMaterial3D.new()
		_ghost_valid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_valid_mat.albedo_color = Color(0.35, 0.95, 1.0, 0.46)
		_ghost_valid_mat.no_depth_test = true
	if _ghost_invalid_mat == null:
		_ghost_invalid_mat = StandardMaterial3D.new()
		_ghost_invalid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_invalid_mat.albedo_color = Color(0.9, 0.2, 0.2, 0.5)
		_ghost_invalid_mat.no_depth_test = true

func _cycle_build_piece() -> void:
	if build_pieces.is_empty():
		return
	selected_piece_index = (selected_piece_index + 1) % build_pieces.size()
	# Reset hysteresis when switching pieces
	_roof_last_support = null
	if build_mode:
		_spawn_ghost()

## Mobile hotbar quick-select: pick a build piece directly and enter build
## mode (or switch the current piece if already building).
func select_piece_for_build(index: int) -> void:
	if build_pieces.is_empty() or _editing != null:
		return
	if not build_mode:
		_toggle_build()
		if not build_mode:
			return
	selected_piece_index = posmod(index, build_pieces.size())
	_roof_last_support = null
	_spawn_ghost()

## Mobile normal-mode hotbar tap: select inventory slot 0..5 as the active
## item (building pieces live in Build Mode and go through
## select_piece_for_build instead). Empty taps clear the selection.
## New Game grants the starter Rope and seeds exactly once. Continue never
## replenishes spent seeds; it only moves seeds the player already owns from
## the bag to an empty hotbar slot for convenient planting.
func _ensure_starter_seeds() -> void:
	if Inventory.loaded_meta.is_empty() and Inventory.is_empty():
		Inventory.place_at(0, "Rope", 1)
		Inventory.place_at(1, "Potato Seed", 5)
		Inventory.place_at(2, "Coconut Seed", 3)
		Inventory.place_at(3, "Banana Seed", 3)
		Inventory.add("Carrot Seed", 4)
		Inventory.add("Tomato Seed", 4)
		Inventory.add("Onion", 4)
		return
	for seed_item in ["Potato", "Coconut", "Banana", "Carrot", "Tomato", "Onion"]:
		var already_in_hotbar := false
		for i in range(Inventory.HOTBAR_COUNT):
			if Inventory.slot_item(i) == seed_item:
				already_in_hotbar = true
				break
		if already_in_hotbar:
			continue
		var seed_in_bag := -1
		for b in range(Inventory.BAG_START, Inventory.SLOT_COUNT):
			if Inventory.slot_item(b) == seed_item:
				seed_in_bag = b
				break
		if seed_in_bag < 0:
			continue
		for hotbar_slot in range(Inventory.HOTBAR_COUNT):
			if Inventory.slot_empty(hotbar_slot):
				Inventory.drop_into(seed_in_bag, hotbar_slot)
				break


func select_hotbar_slot(index: int) -> void:
	if _editing != null:
		return
	active_slot_index = clampi(index, 0, Inventory.HOTBAR_COUNT - 1)
	active_item = Inventory.slot_item(active_slot_index) if not _bare_hands() else ""
	rope_gun_selected = active_item == "Rope"
	_update_hand_item()
	show_equipment_hint()
	_queue_save()


## The empty suit he flies from the remote has nothing in its hands.
func _bare_hands() -> bool:
	var remote: Node = get_node("RobotArmy").remote if has_node("RobotArmy") else null
	return remote!=null and remote.on and remote.driving==null
func _hold_again() -> void:
	_equipment.call("cancel_draw");_equipment.call("set_aiming",false)
	active_item = "" if _bare_hands() else "Rope" if rope_gun_selected else Inventory.slot_item(clampi(active_slot_index,0,Inventory.HOTBAR_COUNT-1))
	_update_hand_item()


func equip_rope_gun() -> bool:
	if _bare_hands():return false
	var hud := get_node_or_null("CanvasLayer/SurvivalHUD")
	if build_mode or _editing != null or get_tree().paused or GameSettings.is_open \
			or (hud != null and bool(hud.call("gameplay_input_blocked"))):
		return false
	rope_gun_selected = true
	active_item = "Rope"
	if _equipment != null:
		_equipment.call("cancel_draw")
		_equipment.call("set_aiming", false)
	_update_hand_item()
	show_equipment_hint()
	_queue_save()
	return true


func show_equipment_hint() -> void:
	if build_mode or _editing != null:return
	var tip := preload("res://scripts/equipment_hints.gd").for_item(active_item)
	var hud := get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud != null and not tip.is_empty():hud.call("show_toast",tip,4.0)


func _refresh_active_item() -> void:
	active_item = "" if _bare_hands() else "Rope" if rope_gun_selected else Inventory.slot_item(clampi(active_slot_index, 0, Inventory.HOTBAR_COUNT - 1))
	_update_hand_item()


# ============================================================
# AUTO-SAVE — debounced write on change + save on quit/background
# ============================================================
func _queue_save() -> void:
	_save_pending = true
	_save_timer = SAVE_DELAY


## Build the state meta (selected slot + time of day + the built structure)
## and write it to the given slot ("main" autosave or "quick" quick-save).
func _write_save(slot: String, later := false) -> bool:
	# Never replace a complete Continue save with a half-restored structure.
	if not restoration_complete: return false
	var meta := {"active_slot": active_slot_index, "rope_gun_selected": rope_gun_selected}
	meta["island_layout"] = preload("res://scripts/island_layout.gd").version(Inventory.loaded_meta)
	meta["raft_anchored"] = bool(_get_raft_node().get("anchored")) if _get_raft_node()!=null else false
	meta["biome_resources"] = Inventory.loaded_meta.get("biome_resources",{}).duplicate(true)
	meta["biome_tree_growth"] = Inventory.loaded_meta.get("biome_tree_growth",{}).duplicate(true)
	for deposit in get_tree().get_nodes_in_group("biome_resource"):
		meta["biome_resources"][deposit.resource_id]=deposit.health
		if deposit.required_tool=="Axe":meta["biome_tree_growth"][deposit.resource_id]=deposit.call("tree_growth_state")
	for biome_island in get_tree().get_nodes_in_group("biome_island"):
		if biome_island.biome=="winter":meta["winter_exposure"]=biome_island.winter_exposure
	meta["island_groves"] = Inventory.loaded_meta.get("island_groves",{}).duplicate(true)
	for grove in get_tree().get_nodes_in_group("island_grove"):
		var key := str(grove.get_parent().name)
		var tree_states: Dictionary = meta["island_groves"].get(key,{})
		tree_states.merge(grove.call("save_state"),true)
		meta["island_groves"][key] = tree_states
	meta["wild_plants"] = Inventory.loaded_meta.get("wild_plants",{}).duplicate(true)
	for wild in get_tree().get_nodes_in_group("island_wild_plants"):
		if wild.prepared: meta["wild_plants"][str(wild.island_node().name)] = wild.save_state()
	meta["progression"] = get_node("SurvivalProgression").call("save_state")
	var undersea:=get_tree().get_first_node_in_group("underwater_world")
	if undersea!=null:
		meta["underwater_creatures"]=undersea.call("save_state")
		meta["underwater_resources"]=undersea.call("save_resources")
	meta["electronics"] = get_node("PortableElectronics").call("save_state")
	meta["survival_services"] = get_node("SurvivalServices").call("save_state")
	meta["ocean_salvage"] = get_node("OceanSalvage").call("save_state")
	meta["raft_defense"] = get_node("RaftDefense").call("save_state")
	meta["treasure_hunt"] = get_node("TreasureHunt").call("save_state")
	meta["own_mark"] = get_node("CanvasLayer/OwnMark").call("save_mark")
	meta["firearms"] = get_node("Firearms").call("save_state")
	meta["exo_suit"] = get_node("ExoSuit").call("save_state")
	meta["robot_army"] = get_node("RobotArmy").call("save_state")
	if get_node("RobotArmy").remote.on: meta["exo_suit"]["worn"] = get_node("RobotArmy").remote._wore
	meta["suit_power"] = get_node("SuitPowers").chosen
	meta["sea_tasks"] = get_node("SeaTasks").call("save_state")
	meta["robots"] = get_node("RobotDirector").call("save_state")
	meta["recordings"] = get_node("Recordings").save_state()
	meta["scout_case"] = get_node("CanvasLayer/ScoutCase").save_state()
	meta["nova_tasks"] = get_node("CanvasLayer/NovaMic/Tasks").save_state()
	meta["island_missions"] = get_node("IslandMissions").call("save_state")
	meta["secret_lab"] = get_node("SecretLab").save_state()
	meta["guard"] = get_node("RobotWorkshop").call("save_state")
	var supply:=get_tree().current_scene.get_node_or_null("DebrisSpawner")
	if supply!=null:meta["garden_supply"]=supply.call("save_garden_supply")
	meta["wildlife"] = get_node("IslandWildlife").call("save_state")
	var stat_state: Dictionary = Stats.save_state()
	# Quitting from the death screen must not write a zero-health Continue save.
	if float(stat_state.get("health", 100.0)) <= 0.0:
		stat_state["health"] = 60.0
		stat_state["hunger"] = 60.0
		stat_state["thirst"] = 60.0
		stat_state["buffs"] = {}
	for stat_name in stat_state:
		meta[stat_name] = stat_state[stat_name]
	meta["build_menu"] = get_node("CanvasLayer/SurvivalHUD").build_memory.duplicate(true)
	meta["raft_upgrade_tier"] = raft_upgrade_tier
	meta["raft_boat_built"] = raft_boat_built
	meta["rowboat"] = get_node("BoatBuilding").call("save_state")
	meta["thrown_spears"] = _equipment.call("save_spears")
	meta["life_vest_equipped"] = life_vest_equipped
	meta["fishing_catch"] = _fishing_catch
	var rain := get_tree().get_first_node_in_group("rain_system")
	if rain != null:
		meta["weather"] = rain.call("save_weather_state")
	var sky3d: Node = get_parent().get_node_or_null("Sky3D")
	if sky3d != null and sky3d.get("current_time") != null:
		meta["game_time"] = float(sky3d.get("current_time"))
		var time_of_day := sky3d.get_node_or_null("TimeOfDay")
		if time_of_day != null:
			meta["game_day"] = survival_day
			meta["calendar_day"] = int(time_of_day.get("day"))
			meta["calendar_month"] = int(time_of_day.get("month"))
			meta["calendar_year"] = int(time_of_day.get("year"))
	# The built structure lives under the raft's BuiltPieces — without this the
	# save file holds only inventory and Continue returns an empty raft.
	meta["built"] = _serialize_built_pieces()
	meta["ground_crops"] = _serialize_ground_crops()
	# Until everything saved is standing again, keep the record it came from.
	meta["land_buildings"] = Inventory.loaded_meta.get("land_buildings",[]) if get_node("LandBuilder").restoring else get_node("LandBuilder").save_state()
	if later:
		Inventory.save_game_later(meta,slot)
		return true
	if not Inventory.save_game(meta, slot): return false        # save_failed shows why
	return true


func _flush_save() -> void:
	_write_save("main")


## Manual quick-save (desktop F5 / mobile SAVE chip in the bag panel).
## Writes a second snapshot slot that the main menu offers under "QUICK SAVE".
func quick_save() -> bool:
	if not _write_save("quick"): return false
	_hud_toast("QUICK-SAVED")
	return true


## Written by itself when a chapter advances and before the Warden: the "main"
## save that Continue opens. The quick-save slot stays the player's own.
func checkpoint(label: String) -> bool:
	if Stats.health<=0.0 or not _write_save("main"): return false
	_save_pending = false
	_hud_toast("CHECKPOINT SAVED · "+label,3.0)
	return true


func _hud_toast(text: String,seconds: float=2.2) -> void:
	var hud: Node = get_node_or_null("CanvasLayer/SurvivalHUD")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", text,seconds)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_flush_save()


# ============================================================
# BUILT STRUCTURE PERSISTENCE — the placed pieces are saved with the game
# ============================================================
## Serialize every piece under the raft's BuiltPieces into a compact array:
## each entry is the piece TYPE ("Foundation", "Wall", ...) plus its 12-float
## raft-local Transform3D (basis 9 + origin 3). Local transforms are stable
## through bobbing/rocking. Construction holds the raft level for exact sockets.
func _serialize_built_pieces() -> Array:
	var raft: Node3D = _get_raft_node()
	if raft == null:
		return []
	var container: Node = raft.get_node_or_null("BuiltPieces")
	if container == null:
		return []
	var out: Array = []
	for piece in container.get_children():
		if not (piece is Node3D) or not is_instance_valid(piece): continue
		var entry := piece_record(piece)
		if not entry.is_empty(): out.append(entry)
	return out

## One placed piece as saved data, in the local space of what it stands on.
func piece_record(piece: Node3D) -> Dictionary:
	var pname := _piece_name_from_node(piece)
	if pname == "" or pname == "Raft": return {}
	var t := _edit_original_local_transform if piece == _editing else piece.transform
	var b := t.basis
	var entry := {"t":pname,"x":[b.x.x,b.x.y,b.x.z,b.y.x,b.y.y,b.y.z,b.z.x,b.z.y,b.z.z,t.origin.x,t.origin.y,t.origin.z]}
	if piece.has_meta("construction_cost"): entry["cost"]=piece.get_meta("construction_cost")
	if piece is Planter:
		entry["sand"] = (piece as Planter).has_sand()
		entry["moisture"] = (piece as Planter).moisture
		var plant_state: Dictionary = (piece as Planter).save_plant_state()
		if not plant_state.is_empty(): entry["plant"] = plant_state
	if piece.has_method("save_survival_state"): entry["survival"] = piece.call("save_survival_state")
	if pname == "Foundation" and not get_node("LandBuilder").owns(piece):
		entry.merge(get_node("RaftDefense").call("piece_record", piece))
	var station_job := piece.get_node_or_null("StationJob")
	if station_job!=null and not station_job.job.is_empty(): entry["station_job"]=station_job.save_job()
	return entry

## The saved piece, named and in place but not yet in the world.
func piece_from_record(entry: Variant) -> Node3D:
	if not entry is Dictionary: return null
	var pname := str(entry.get("t",""))
	var index := BUILD_RECIPE_NAMES.find(pname)
	var scene: PackedScene = build_pieces[index] if index>=0 else preload("res://scenes/beach_well.tscn") if pname=="BeachWell" else null
	var values: Variant = entry.get("x",[])
	if scene == null or not _valid_saved_transform(values): return null
	var piece: Node3D = scene.instantiate()
	piece.name = "%s_%d" % [pname, piece.get_instance_id()]
	if entry.get("cost") is Dictionary:
		var restored_cost := {}
		for material in entry.cost:
			if material in ["Wood","Rope","Plastic","Metal","Stone","Barrel","Soil","Sand","Sponge","Screw","Wire","Motor","Battery"]:
				restored_cost[material]=clampi(int(entry.cost[material]),0,100)
			elif material==pname and pname in ["WindGenerator","ElectricLamp"]:
				restored_cost[material]=clampi(int(entry.cost[material]),0,1)
		piece.set_meta("construction_cost",restored_cost)
	piece.transform = Transform3D(Basis(Vector3(values[0],values[1],values[2]),Vector3(values[3],values[4],values[5]),Vector3(values[6],values[7],values[8])),Vector3(values[9],values[10],values[11]))
	return piece

## What a piece held when it was saved: plants, water, contents, running jobs.
func restore_piece_state(piece: Node3D, entry: Dictionary) -> void:
	if piece is Planter:
		(piece as Planter).moisture = clampf(float(entry.get("moisture", 0.75)), 0.0, 1.0)
		if bool(entry.get("sand", false)): (piece as Planter).restore_sand_state(true)
		if entry.get("plant") is Dictionary: (piece as Planter).restore_plant_state(entry["plant"])
	if piece.has_method("restore_survival_state") and entry.get("survival") is Dictionary:
		piece.call("restore_survival_state", entry["survival"])
	elif piece.name.begins_with("Stairs"): piece.call("restore_survival_state", {})
	if entry.get("station_job") is Dictionary and (piece.is_in_group("campfire") or str(piece.get("machine_type")) in ["SandFilter","WaterPurifier","ElectricPurifier"]):
		get_node("SurvivalServices").ensure_job(piece).restore_job(entry.station_job)


## Rebuild the saved structure after a Continue. Runs deferred so the whole
## scene (raft included) is ready; each piece is instantiated from its scene,
## given the saved raft-local transform, collisions enabled, registered in the
## occupancy grid + buoyancy samples, and sockets re-linked best-effort.
func _restore_built_pieces() -> void:
	if _restore_in_progress: return
	_restore_in_progress = true
	restoration_complete = false
	await _restore_ground_crops(true)
	if not is_inside_tree(): return
	await get_node("LandBuilder").restore(Inventory.loaded_meta.get("land_buildings",[]))
	if not is_inside_tree(): return
	var built: Array = Inventory.loaded_meta.get("built", [])
	# One extra real grid tile doubles the starting deck to 2 x 4 metres.
	# Old saved structures keep their footprint; removing this tile stays removed.
	if built.is_empty() and _fresh_starter and not _starter_extended:
		_starter_extended=true
		built=[{"t":"Foundation","x":[1,0,0,0,1,0,0,0,1,0,0,2],"cost":Inventory.RECIPES["Foundation"].duplicate()}]
	if built.is_empty():
		restoration_complete = true
		_restore_in_progress = false
		return
	var raft: Node3D = _get_raft_node()
	if raft == null:
		_restore_in_progress = false
		return
	var container: Node = raft.get_node_or_null("BuiltPieces")
	if container == null:
		container = Node3D.new()
		container.name = "BuiltPieces"
		raft.add_child(container)
	container.set_meta("restoring", true)
	var restored: Array = []
	for entry in built:
		var piece := piece_from_record(entry)
		if piece == null: continue
		var pname: String = str(entry.t)
		# Disable collision before adding (same as _try_build) so the body
		# never pushes the player on load.
		var cols: Array[Node] = piece.find_children("*", "CollisionShape3D", true, false)
		for c in cols:
			(c as CollisionShape3D).disabled = true
		container.add_child(piece)
		for c in cols:
			(c as CollisionShape3D).set_deferred("disabled", false)
		restore_piece_state(piece, entry)
		piece.add_to_group("build_surface")
		if pname == "Foundation" and entry.has("dmg"):
			get_node("RaftDefense").call("restore_piece", piece, entry)
		restored.append(piece)
		# Grid occupancy (foundations are grid-registered; walls/doors/etc are
		# edge attachments and do not occupy a grid cell).
		if pname == "Foundation":
			_grid_register(_world_to_grid(piece.global_position), piece)
		# Buoyancy sample so the raft's float height covers the rebuilt deck.
		var sample: Node = piece.get_node_or_null("SampleMarker")
		if sample == null:
			sample = piece.get_node_or_null("F1")
		if sample != null and raft.has_method("register_sample_point"):
			raft.register_sample_point(sample)
		if FRAME_WORK_BUDGET.exhausted(8):
			await get_tree().process_frame
			if not is_inside_tree(): return
	# Best-effort socket re-link: every socket occupies the piece sitting at
	# its horizontal position (covers raft edge->Foundation, Foundation
	# Socket_Top->Wall/Door/Window, Stairs sockets, ...).
	await _relink_restored_sockets(raft, restored, true)
	if not is_inside_tree(): return
	container.set_meta("restoring", false)
	restoration_complete = true
	_restore_in_progress = false
	print("[SAVE] Restored %d built piece(s) from %s" % [restored.size(), str(Inventory.loaded_meta.get("loaded_slot", "main"))])


func _relink_restored_sockets(raft: Node3D, restored: Array, sliced: bool = false) -> void:
	# Nine nearby bins replace comparing every socket with every saved piece.
	# Retain the legacy horizontal-distance rule and original order for ties.
	var bins := {}
	for index in restored.size():
		var piece := restored[index] as Node3D
		if not is_instance_valid(piece): continue
		var cell := Vector2i(floori(piece.global_position.x / 0.45), floori(piece.global_position.z / 0.45))
		if not bins.has(cell): bins[cell] = []
		bins[cell].append({"piece":piece,"index":index})
	for s in _get_all_sockets(raft):
		var parent: Node3D = s.get_parent_piece()
		if parent == null:
			parent = raft
		var flat: Transform3D = _get_flat_support_transform(parent)
		var ws: Vector3 = flat * s.position
		var best: Node3D = null
		var best_d: float = 0.45
		var best_index := restored.size()
		var cell := Vector2i(floori(ws.x / 0.45), floori(ws.z / 0.45))
		for x in range(-1,2):
			for z in range(-1,2):
				for candidate in bins.get(cell + Vector2i(x,z), []):
					var p := candidate.piece as Node3D
					if p == parent: continue
					var d := Vector2(p.global_position.x - ws.x, p.global_position.z - ws.z).length()
					if d < best_d or (best != null and d == best_d and int(candidate.index) < best_index):
						best_d = d
						best = p
						best_index = int(candidate.index)
		if best != null:
			s.occupy(best)
		if sliced and FRAME_WORK_BUDGET.exhausted():
			await get_tree().process_frame
			if not is_inside_tree(): return


# In _process (exists below): when _save_pending, count down and flush.
func _tick_save(delta: float) -> void:
	if not restoration_complete: return
	if not _save_pending:
		return
	_save_timer -= delta
	if _save_timer <= 0.0:
		if Inventory.saving(): return        # the last one is still being written
		_save_pending = false
		_write_save("main",true)


# ============================================================
# HELD ITEM VISUAL — the selected hotbar item appears in the fist
# ============================================================
const HAND_HOLD := preload("res://scripts/hand_hold.gd")
func _update_hand_item() -> void:
	var before := _held_visual_item
	var had := is_instance_valid(_hand_item)
	_build_hand_item()
	if _held_visual_item!=before or not had:
		var arm := _hand_item.get_node_or_null("HumanHand") if is_instance_valid(_hand_item) else null
		if arm!=null and active_item!="Power Sword": HAND_HOLD.take(active_item,_hand_item,arm)

func _build_hand_item() -> void:
	if _hand_item != null and is_instance_valid(_hand_item) and _held_visual_item == active_item:
		return
	if _fist_node == null or not is_instance_valid(_fist_node):
		_fist_node = get_node_or_null("CamPivot/SpringArm3D/Camera3D/HandPivot/Fist") as Node3D
		if _fist_node == null:
			return
	if _hand_item == null or not is_instance_valid(_hand_item):
		_hand_item = Node3D.new()
		_hand_item.name = "HandItem"
		_fist_node.add_child(_hand_item)
	_held_visual_item = active_item
	if _default_fist_mesh == null:
		_default_fist_mesh = (_fist_node as MeshInstance3D).mesh
	(_fist_node as MeshInstance3D).mesh = null
	var arm := camera.get_node_or_null("HandPivot/Arm") as Node3D
	if arm != null:
		arm.visible = false
	_rope_launcher = null
	if _third_person_launcher != null and is_instance_valid(_third_person_launcher):
		_third_person_launcher.visible = false
		_third_person_launcher.queue_free()
		_third_person_launcher = null
	# Remove any old visuals
	for c in _hand_item.get_children():
		(c as Node3D).visible = false
		c.name = "Dropped"            # frees the name: the next hand must be found as HumanHand
		c.queue_free()
	_hand_item.position = Vector3.ZERO
	_hand_item.rotation = Vector3.ZERO
	if active_item != "Rope":
		var human_hand := HUMAN_HAND.instantiate() as Node3D
		OBJECT_MATERIALS.apply_model(human_hand, OBJECT_MATERIALS.Kind.SKIN)
		human_hand.name = "HumanHand"
		human_hand.set_meta("first_person_hand",true)
		human_hand.position = Vector3(0.01, -0.045, -0.02)
		_hand_item.add_child(human_hand)
	if active_item == "":
		return
	# Each item is composed from primitives placed in a NATURAL HAND POSE around
	# the fist (offsets below are fist-local: +X right, +Y up, -Z forward).
	var along_forward := Basis(Vector3.RIGHT, PI / 2.0)
	if preload("res://scripts/garden_items.gd").icon_cell(active_item).y>=0 and active_item!="Tomato" or not preload("res://scripts/garden_items.gd").box_crop(active_item).is_empty():
		var garden_item:=preload("res://scripts/garden_visual.gd").produce(active_item)
		garden_item.position=Vector3(0,-.035,-.20);_hand_item.add_child(garden_item);return
	if active_item in preload("res://scripts/survival_tool_visual.gd").ITEMS:
		var tool:=preload("res://scripts/survival_tool_visual.gd").create(active_item)
		tool.position=Vector3(0,-.04,-.13);tool.rotation.x=-.18
		_hand_item.add_child(tool);return
	if active_item in preload("res://scripts/weapon_visual.gd").ITEMS:
		var weapon:=preload("res://scripts/weapon_visual.gd").create(active_item)
		var gun:=active_item in preload("res://scripts/weapon_visual.gd").GUNS
		var sea:=active_item in preload("res://scripts/weapon_visual.gd").SEA
		weapon.position=preload("res://scripts/firearms.gd").GRIP[active_item] if gun else (Vector3(0,-.012,-.06) if sea else Vector3(0,-.02,-.24))
		if active_item=="Exo Suit": weapon.name="HeldSuit"
		if active_item=="Power Sword":        # the handle passes through the closed hand
			weapon.position=Vector3(0,-.03,-.13);weapon.rotation=Vector3(.55,.22,0)
		_hand_item.add_child(weapon);return
	if active_item in ["WindGenerator","ElectricLamp"]:
		var recovered:=preload("res://scripts/resource_visual.gd").create(active_item)
		recovered.scale=Vector3.ONE*.45;recovered.position=Vector3(0,-.05,-.25);_hand_item.add_child(recovered);return
	if active_item in ["Banana Leaf","Banana Stem","Green Banana","Partly Ripe Banana","Medkit","Repair Kit","Can","Dirty Water Can","Clean Water Can","Cooking Foil"] or active_item.begins_with("Leaf Plate ") or active_item.begins_with("Wrapped ") or active_item.ends_with("Tumbler") or FOOD_RULES.RECIPES.has(active_item):
		var survival_item := preload("res://scripts/survival_item_visual.gd").create(active_item)
		survival_item.position=Vector3(0,-.02,-.24);_hand_item.add_child(survival_item);return
	match active_item:
		"Solar Torch","Binoculars","Walkie Talkie":
			var tool := preload("res://scripts/electronics_visual.gd").create(active_item)
			tool.position=Vector3(0,-0.015,-0.25)
			_hand_item.add_child(tool)
			return
		"Torch","Burning Torch":
			var torch := preload("res://scripts/torch_visual.gd").new()
			torch.name = "Torch"
			torch.position = Vector3(0,-0.02,-0.20)
			torch.set_burning(get_node("SurvivalProgression").is_held_lit() and Stats.health > 0)
			_hand_item.add_child(torch)
			return
		"Rope":
			_rope_launcher = ROPE_VISUAL.create_launcher()
			_hand_item.add_child(_rope_launcher)
			_third_person_launcher = ROPE_VISUAL.create_launcher(false)
			_third_person_launcher.name = "ThirdPersonLauncher"
			add_child(_third_person_launcher)
			preload("res://scripts/rope_hand_grip.gd").attach(_third_person_launcher,_body_visual)
			_third_person_launcher.visible = cam_mode != CAM_FPS
		"Wood":
			var wood := _hand_mat(Color(0.62, 0.43, 0.22))
			var log_cyl := CylinderMesh.new()
			log_cyl.top_radius = 0.05
			log_cyl.bottom_radius = 0.07
			log_cyl.height = 0.55
			var along_z := Basis(Vector3(1, 0, 0), PI / 2.0)  # cylinder Y axis -> Z
			_hand_part(log_cyl, wood, Transform3D(along_z, Vector3(0, -0.01, -0.24)))
			var bark := _hand_mat(Color(0.42, 0.28, 0.14))
			var cap := CylinderMesh.new()
			cap.top_radius = 0.06
			cap.bottom_radius = 0.06
			cap.height = 0.02
			_hand_part(cap, bark, Transform3D(along_z, Vector3(0, -0.01, 0.045)))
			_hand_part(cap, bark, Transform3D(along_z, Vector3(0, -0.01, -0.525)))
		"Plastic":
			var body := _hand_mat(Color(0.42, 0.78, 0.92), 0.35)
			var bot := CapsuleMesh.new()
			bot.radius = 0.055
			bot.height = 0.3
			_hand_part(bot, body, Transform3D(Basis.IDENTITY, Vector3(0.02, -0.16, -0.25)))
			var neck := _hand_mat(Color(0.25, 0.45, 0.55), 0.4)
			var nk := CylinderMesh.new()
			nk.top_radius = 0.028
			nk.bottom_radius = 0.028
			nk.height = 0.08
			_hand_part(nk, neck, Transform3D(Basis.IDENTITY, Vector3(0.02, 0.07, -0.25)))
		"Metal":
			var steel := _hand_mat(Color(0.74, 0.76, 0.8), 0.3, 0.9)
			var rod := CylinderMesh.new()
			rod.top_radius = 0.035
			rod.bottom_radius = 0.035
			rod.height = 0.5
			var along_z2 := Basis(Vector3(1, 0, 0), PI / 2.0)
			_hand_part(rod, steel, Transform3D(along_z2, Vector3(0, 0.0, -0.22)))
			var tip := _hand_mat(Color(0.5, 0.52, 0.56), 0.3, 0.9)
			var tc := CylinderMesh.new()
			tc.top_radius = 0.036
			tc.bottom_radius = 0.036
			tc.height = 0.02
			_hand_part(tc, tip, Transform3D(along_z2, Vector3(0, 0.0, 0.035)))
			_hand_part(tc, tip, Transform3D(along_z2, Vector3(0, 0.0, -0.475)))
		"Stone":
			var rock := _hand_mat(Color(0.55, 0.55, 0.58), 1.0)
			var s1 := SphereMesh.new()
			s1.radius = 0.105
			s1.height = 0.21
			_hand_part(s1, rock, Transform3D(Basis.IDENTITY, Vector3(0, -0.02, -0.19)))
			var s2 := SphereMesh.new()
			s2.radius = 0.075
			s2.height = 0.15
			_hand_part(s2, rock, Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.08, -0.07, -0.15)))
		"Sand", "Soil":
			var sand_scoop := SphereMesh.new()
			sand_scoop.radius = 0.14
			sand_scoop.height = 0.25
			sand_scoop.radial_segments = 14
			sand_scoop.rings = 7
			var sand_material := ShaderMaterial.new()
			sand_material.shader = SAND_SURFACE_SHADER
			sand_material.set_shader_parameter("sand_color", Color(0.28,0.19,0.10) if active_item=="Soil" else Color(0.78, 0.62, 0.40, 1.0))
			sand_material.set_shader_parameter("grain_scale", 38.0)
			_hand_part_shader(sand_scoop, sand_material,
					Transform3D(Basis.IDENTITY.scaled(Vector3(1.25, 0.52, 0.88)), Vector3(0.0, -0.04, -0.22)))
			var grain := SphereMesh.new()
			grain.radius = 0.035
			grain.height = 0.07
			grain.radial_segments = 8
			grain.rings = 4
			_hand_part_shader(grain, sand_material, Transform3D(Basis.IDENTITY, Vector3(-0.08, 0.01, -0.17)))
			_hand_part_shader(grain, sand_material, Transform3D(Basis.IDENTITY, Vector3(0.06, 0.02, -0.20)))
		"Barrel":
			var wood2 := _hand_mat(Color(0.55, 0.28, 0.2))
			var bar := CylinderMesh.new()
			bar.top_radius = 0.1
			bar.bottom_radius = 0.1
			bar.height = 0.17
			_hand_part(bar, wood2, Transform3D(Basis.IDENTITY, Vector3(0, -0.14, -0.22)))
			var band := _hand_mat(Color(0.18, 0.11, 0.08), 0.7)
			var bw := CylinderMesh.new()
			bw.top_radius = 0.108
			bw.bottom_radius = 0.108
			bw.height = 0.03
			_hand_part(bw, band, Transform3D(Basis.IDENTITY, Vector3(0, -0.2, -0.22)))
			_hand_part(bw, band, Transform3D(Basis.IDENTITY, Vector3(0, -0.08, -0.22)))
		"Spear":
			var spear_wood := _hand_mat(Color(0.55, 0.36, 0.18), 0.84)
			var spear_haft := CylinderMesh.new()
			spear_haft.top_radius = 0.025
			spear_haft.bottom_radius = 0.032
			spear_haft.height = 0.78
			_hand_part(spear_haft, spear_wood, Transform3D(along_forward, Vector3(0.0, -0.02, -0.35)))
			var spear_tip := CylinderMesh.new()
			spear_tip.top_radius = 0.0
			spear_tip.bottom_radius = 0.08
			spear_tip.height = 0.22
			spear_tip.radial_segments = 5
			_hand_part(spear_tip, _hand_mat(Color(0.7, 0.73, 0.76), 0.3, 0.72),
					Transform3D(along_forward, Vector3(0.0, 0.0, -0.82)))
		"Fishing Rod":
			var rod := preload("res://scripts/fishing_rod_visual.gd").new()
			rod.name="FishingRod"
			_hand_item.add_child(rod)
		"Sail Kit":
			var kit_pole := CylinderMesh.new()
			kit_pole.top_radius = 0.025
			kit_pole.bottom_radius = 0.025
			kit_pole.height = 0.58
			_hand_part(kit_pole, _hand_mat(Color(0.5, 0.32, 0.17)), Transform3D(along_forward, Vector3(0.0, 0.02, -0.3)))
			var cloth := QuadMesh.new()
			cloth.size = Vector2(0.32, 0.36)
			_hand_part(cloth, _hand_mat(Color(0.87, 0.78, 0.6)), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.12, -0.3)))
		"Motor Kit":
			var motor_rig := Node3D.new()
			var atlas_tex: Texture2D = load("res://textures/salvage/motor_machinery_atlas.jpg") if ResourceLoader.exists("res://textures/salvage/motor_machinery_atlas.jpg") else null
			var cowl_mat := StandardMaterial3D.new()
			cowl_mat.albedo_color = Color(0.24, 0.35, 0.44)
			cowl_mat.roughness = 0.38
			cowl_mat.metallic = 0.75
			if atlas_tex != null: cowl_mat.albedo_texture = atlas_tex
			var iron_mat := StandardMaterial3D.new()
			iron_mat.albedo_color = Color(0.22, 0.24, 0.26)
			iron_mat.roughness = 0.65
			iron_mat.metallic = 0.70
			if atlas_tex != null: iron_mat.albedo_texture = atlas_tex
			var prop_mat := StandardMaterial3D.new()
			prop_mat.albedo_color = Color(0.86, 0.90, 0.94)
			prop_mat.roughness = 0.20
			prop_mat.metallic = 0.92
			if atlas_tex != null: prop_mat.albedo_texture = atlas_tex

			var cowl := BoxMesh.new(); cowl.size = Vector3(0.20, 0.22, 0.18)
			var m_cowl := MeshInstance3D.new(); m_cowl.mesh = cowl; m_cowl.material_override = cowl_mat
			m_cowl.position = Vector3(0.0, 0.04, -0.26); motor_rig.add_child(m_cowl)

			var cap := CylinderMesh.new(); cap.top_radius = 0.08; cap.bottom_radius = 0.09; cap.height = 0.05
			var m_cap := MeshInstance3D.new(); m_cap.mesh = cap; m_cap.material_override = cowl_mat
			m_cap.position = Vector3(0.0, 0.16, -0.27); motor_rig.add_child(m_cap)

			var m_shaft := CylinderMesh.new(); m_shaft.top_radius = 0.03; m_shaft.bottom_radius = 0.025; m_shaft.height = 0.28
			var mi_shaft := MeshInstance3D.new(); mi_shaft.mesh = m_shaft; mi_shaft.material_override = iron_mat
			mi_shaft.position = Vector3(0.0, -0.16, -0.22); motor_rig.add_child(mi_shaft)

			var prop_mesh := BoxMesh.new(); prop_mesh.size = Vector3(0.22, 0.025, 0.045)
			var m_prop := MeshInstance3D.new(); m_prop.mesh = prop_mesh; m_prop.material_override = prop_mat
			m_prop.position = Vector3(0.0, -0.30, -0.16); m_prop.rotation = Vector3(0, 0, 0.35); motor_rig.add_child(m_prop)
			_hand_item.add_child(motor_rig)
		"Life Vest":
			var vest_mini := BoxMesh.new()
			vest_mini.size = Vector3(0.36, 0.28, 0.2)
			_hand_part(vest_mini, _hand_mat(Color(0.95, 0.35, 0.13)), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.03, -0.26)))
		"Coconut":
			_add_hand_asset("res://models/kenney_coconut.glb", 0.19)
		"Banana", "Tomato", "Potato", "Baked Potato":
			var produce := preload("res://scripts/produce_visual.gd").create(active_item)
			produce.position=Vector3(0,-0.01,-0.22)
			_hand_item.add_child(produce)
		"Onion":
			_add_hand_asset("res://models/onion_bulb.glb", 0.23)
		"Fish":
			var held_fish := preload("res://scripts/fish_visual.gd").create(0.42)
			held_fish.position=Vector3(0,-0.02,-0.27);_hand_item.add_child(held_fish)
		"Cooked Fish":
			_add_hand_asset("res://models/coastal_fish.glb", 0.42)
		"Raw Bird", "Roast Bird":
			_add_hand_asset("res://models/coastal_gull.glb", 0.38)
		"Bow":
			_add_hand_asset("res://models/survival_bow.glb", 0.70)
			if Inventory.has("Arrow", 1):
				var nocked_arrow:=preload("res://scripts/survival_arrow_visual.gd").create(.62)
				nocked_arrow.name="NockedArrow";nocked_arrow.position=Vector3(-.035,.02,-.38);_hand_item.add_child(nocked_arrow)
		"Arrow":
			var held_arrow:=preload("res://scripts/survival_arrow_visual.gd").create(.70)
			held_arrow.position=Vector3(0,0,-.26);held_arrow.rotation_degrees=Vector3(25,0,10);_hand_item.add_child(held_arrow)

		"Carrot":
			var carrot := preload("res://scripts/survival_item_visual.gd").carrot()
			carrot.rotation.x=-1.15;carrot.position=Vector3(0,0,-0.2);_hand_item.add_child(carrot)
		"Water":
			var water_can := RESOURCE_VISUAL.create("Plastic")
			# Its raised handle sits at the fingers; the can hangs below the palm.
			water_can.position=Vector3(0,-0.22,-0.20)
			_hand_item.add_child(water_can)
		"Diving Tank":
			if get_node("SurvivalProgression").diving_tank:return     # it is on the back, not in the hand
			var tank:=preload("res://scripts/dive_visual.gd").tank();tank.scale=Vector3.ONE*.65;_hand_item.add_child(tank)
		"Bandage":
			var roll := CylinderMesh.new()
			roll.top_radius = 0.07
			roll.bottom_radius = 0.07
			roll.height = 0.12
			_hand_part(roll, OBJECT_MATERIALS.make(OBJECT_MATERIALS.Kind.CLOTH,Color(0.70,0.69,0.55)),Transform3D(Basis.IDENTITY,Vector3(0,0,-0.2)))
		"Raw Meat", "Cooked Meat", "Raw Crab", "Cooked Crab":
			_add_hand_asset("res://models/shore_crab.glb" if active_item.ends_with("Crab") else ("res://models/raw_meat.glb" if active_item == "Raw Meat" else "res://models/cooked_meat.glb"),0.25)
		_:
			return


func _add_hand_asset(path: String, target_size: float) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var model := packed.instantiate() as Node3D
	if model == null:
		return
	var found := false
	var low := Vector3.ZERO
	var high := Vector3.ZERO
	for candidate in model.find_children("*", "MeshInstance3D", true, false):
		var mi := candidate as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box := mi.transform * mi.get_aabb()
		if not found:
			low = box.position
			high = box.position + box.size
			found = true
		else:
			low = low.min(box.position)
			high = high.max(box.position + box.size)
	if not found:
		model.queue_free()
		return
	var bounds := AABB(low, high - low)
	var largest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	var fit := target_size / maxf(largest, 0.001)
	model.scale = Vector3.ONE * fit
	model.position = Vector3(0.0, -0.02, -0.27) - bounds.get_center() * fit
	OBJECT_MATERIALS.apply_model(model, OBJECT_MATERIALS.kind_for_item(active_item))
	_hand_item.add_child(model)


func get_fishing_rod_tip() -> Vector3:
	var held: Node3D=_hand_item
	if cam_mode != CAM_FPS and _action!=null and is_instance_valid(_action.get("_held")):
		held=_action.get("_held")
	if is_instance_valid(held):
		var tip := held.find_child("FishingTip",true,false) as Node3D
		if tip!=null:return tip.global_position
	return camera.to_global(Vector3(0.18,-0.25,-1.3))

func get_rope_launch_origin() -> Vector3:
	var launcher: Node3D = _third_person_launcher if cam_mode != CAM_FPS else _rope_launcher
	if launcher != null and is_instance_valid(launcher):
		return (launcher.get_node("LaunchMuzzle") as Node3D).global_position
	# Non-rope hotbar items retain hook access without spawning from the head.
	if cam_mode != CAM_FPS:
		return global_transform * Vector3(0.32, 0.28, -0.62)
	return camera.global_transform * Vector3(0.18, -0.22, -0.95)

func _hand_mat(color: Color, rough: float = 0.6, metal: float = 0.0) -> Material:
	var kind := OBJECT_MATERIALS.Kind.METAL if metal > 0.5 else OBJECT_MATERIALS.kind_for_item(active_item)
	return OBJECT_MATERIALS.make(kind, color, rough, metal)


func _hand_part(mesh: Mesh, mat: Material, xform: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xform
	_hand_item.add_child(mi)


func _hand_part_shader(mesh: Mesh, mat: ShaderMaterial, xform: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xform
	_hand_item.add_child(mi)


## Subtle idle + walk sway for the held item (mobile juice, no camera shake).
func _update_hand_sway(_delta: float) -> void:
	_update_head_bob(_delta)
	if _hand_item == null or not is_instance_valid(_hand_item):
		return
	if _hand_item.get_child_count() == 0:
		return
	var speed_h := _gait_speed
	var amp: float = clampf(speed_h / maxf(WALK_SPEED, 0.01), 0.0, 1.3)
	var kick: float = rope_system.get_launcher_kick() if active_item == "Rope" else 0.0
	var bob := -cos(_gait_phase*TAU*2) * 0.016 * amp + sin(_hand_time * 1.6) * 0.006
	var sway := sin(_hand_time * 1.3) * 0.02 + sin(_gait_phase*TAU) * 0.012 * amp
	var roll := sin(_hand_time * 0.9) * 0.012 + cos(_gait_phase*TAU) * 0.01 * amp
	if active_item in ["Bow","Spear"] and _equipment!=null and _equipment.aiming:bob=0;sway=0;roll=0
	_hand_item.position = Vector3(0.0, bob, kick * 0.055)
	_hand_item.rotation = Vector3(-kick * 0.12, sway, roll)
	var guns := get_node_or_null("Firearms")
	if guns != null and not str(guns.call("gun")).is_empty():
		_hand_item.position = _hand_item.position*(1.0-.85*float(guns.get("_aim_blend"))) + guns.call("view_position")
		_hand_item.rotation = _hand_item.rotation*(1.0-.85*float(guns.get("_aim_blend"))) + guns.call("view_rotation")
	if active_item == "Fishing Rod" and _fishing_time_remaining > 0.0:
		_hand_item.rotation.x += sin(_hand_time * 5.0) * 0.035
	if active_item == "Bow" and _equipment != null:
		var draw_fraction: float = float(_equipment.call("get_draw_fraction"))
		_hand_item.position += Vector3(-0.025, 0.02, 0.10) * draw_fraction
		_hand_item.rotation.x -= draw_fraction * 0.12
		var nocked:=_hand_item.get_node_or_null("NockedArrow") as Node3D
		if nocked!=null:nocked.position.z=-.38+.18*draw_fraction;nocked.visible=Inventory.has("Arrow",1)
	if _action!=null:
		var action_pose: Dictionary=_action.call("sample_pose")
		if active_item=="Fishing Rod" and _action.kind=="take_fish":
			# The left-hand reach must not drag the right-hand rod across the view.
			_hand_item.position+=Vector3(0,.08,0)
			_hand_item.rotation.x+=.60
		else:
			_hand_item.position+=action_pose.view_pos
			_hand_item.rotation+=action_pose.view_rot
	if active_item=="Power Sword": get_node("PowerSword").call("place_arm",_hand_item)
	elif cam_mode==CAM_FPS: HAND_HOLD.live(_hand_item,_delta,_hand_time,maxf(kick,float(guns.get("kick")) if guns!=null else 0.0),camera);if guns!=null: guns.call("pose_hand",_hand_item)
	if _rope_launcher != null and is_instance_valid(_rope_launcher):
		_rope_launcher.get_node("LoadedHook").visible = not rope_system.is_active()
	if _third_person_launcher != null and is_instance_valid(_third_person_launcher):
		_third_person_launcher.get_node("LoadedHook").visible = not rope_system.is_active()


## Mirror of the E-key interaction test, so the mobile HAND button lights up
## exactly when pressing it would actually do something (same as _handle_pickup):
##   - aimed at debris within the pickup range, or
##   - aimed at a togglable (door), or
##   - any debris within the nearby pickup range (the "reach out and grab it"
##     case — in real life you only take debris that is within your pickable
##     range, and the E key collects those even without precise aiming).
## The unlit bonfire looked at, or the one right in front of the feet. It can be
## lit whatever the hands hold: sword, gun or nothing, with the suit or without.
func unlit_fire() -> Node3D:return fire_ahead(true)
## The bonfire or stove looked at, or in front of the feet; `cold`: only one that is out.
func fire_ahead(cold: bool) -> Node3D:
	if build_mode or is_swimming or _climber.active or is_instance_valid(boat_vehicle):return null
	if cold and active_item=="Burning Torch" and get_node("SurvivalProgression").is_held_lit():return null
	if aim_valid and is_instance_valid(aim_collider) and aim_distance<=PICKUP_RANGE:
		if aim_collider.is_in_group("campfire"):return aim_collider as Node3D if not cold or _fire_is_out(aim_collider) else null
		if not _is_sand_surface_hit():return null
	# A weapon in the hand keeps its own button; aim at the fire itself to light it.
	if active_item in ["Bow","Spear","Salvage Pistol","Scrap Rifle","Arc Cannon","Power Sword","Harpoon Gun","Net Gun"]:return null
	var look:=-(camera as Camera3D).global_basis.z
	for fire in get_tree().get_nodes_in_group("campfire"):
		if not fire is Node3D or (cold and not _fire_is_out(fire)) or global_position.distance_to(fire.global_position)>2.9:continue
		if look.dot(camera.global_position.direction_to(fire.global_position+Vector3.UP*.15))>.9:return fire
	return null
## The glass or can in his hand, and its second button.
var cup:=preload("res://scripts/water_cup.gd").new(self)
func second_caption() -> String:
	if get_node("RobotArmy").remote.on or get_node("SurvivorMoves").carrying() or is_instance_valid(get_node("HuntingCargo").held):return ""
	return cup.second(interaction_caption())
func use_second() -> void:
	if not second_caption().is_empty():cup.use_second()
func _fire_is_out(fire: Node) -> bool:return not bool(fire.get("burning")) or float(fire.get("fuel"))<=0.0


func interaction_caption() -> String:
	var machine: Node = get_node("RobotArmy").remote
	if machine.on:return machine.bag.caption()
	if get_node("ExoSuit").aimed():return "TAKE SUIT"
	var machines := get_node_or_null("RobotDirector")
	if machines != null and machines.call("finishable") != null:
		return "FINISH"
	if not _rider.caption().is_empty():return _rider.caption()
	if _suit_catch()!=null:return machine.bag.caption()
	if is_instance_valid(get_node("HuntingCargo").held):return "PLACE / LOAD"
	if get_node("SurvivorMoves").carrying():return "PUT LOG DOWN"
	var at_fire: String=cup.at_fire()
	if not at_fire.is_empty():return at_fire
	if unlit_fire()!=null:return "LIGHT FIRE"
	if is_swimming or active_item not in FIRES:
		var close_by:=near_debris()
		if close_by!=null:return "COLLECT "+FLOATING.label(close_by).to_upper()
	if _climber.active or not _climber.in_reach().is_empty():return _climber.caption()
	var side_caption:=str(get_node("IslandMissions").caption())
	if not side_caption.is_empty():return side_caption
	if get_node("OceanSalvage").aimed_cache()!=null:return "RECOVER CARGO"
	if get_node("TreasureHunt").aimed_bottle()!=null:return "OPEN BOTTLE"
	if get_node("StoryMissions").aimed_prop()!=null:return get_node("StoryMissions").caption()
	if is_instance_valid(boat_vehicle):
		if can_use_item_in_boat():return "TAKE WATER" if active_item in ["Can","Tumbler"] else "DRINK" if FOOD_RULES.is_drink(active_item) else ("EAT" if FOOD_RULES.edible(active_item) else "HEAL")
		return "LEAVE BOAT"
	if active_item in ["Harpoon Gun","Net Gun"]:return str(get_node("SeaWeapons").call("caption"))
	if get_node("RaftDefense").aimed_repair()!=null:return "REPAIR RAFT"
	if aim_valid and is_instance_valid(aim_collider) and aim_distance<=PICKUP_RANGE and aim_collider.is_in_group("animal_carcass"):return "CARRY / CUT"
	if aim_valid and is_instance_valid(aim_collider) and aim_distance<=PICKUP_RANGE and (aim_collider.is_in_group("interactable_boat") or aim_collider.is_in_group("boat_workshop")):return aim_collider.call("interaction_caption")
	if active_item=="Fishing Rod" and _fishing_catch:return "TAKING FISH" if _action.kind=="take_fish" else "TAKE FISH"
	if not preload("res://scripts/garden_items.gd").box_crop(active_item).is_empty():return "OPEN BOX"
	if active_item=="Wire":return _power_wiring().caption()
	if active_item=="ElectricLamp":
		var target:=_held_led_target()
		if target!=null:return "COLLECT" if target.is_in_group("debris") else str(target.call("interaction_caption")) if target.has_method("interaction_caption") else "USE"
	if active_item.is_empty() and get_node("SurvivalProgression").call("can_refill_air"):return "REFILL AIR"
	if active_item=="Shovel" and aim_collider is PlantInstance:return "HARVEST"
	if active_item in ["Pickaxe","Shovel","Paddle","Anchor"] or (active_item=="Axe" and get_node("SurvivalTools").call("target")!=null):
		return get_node("SurvivalTools").call("caption")
	if active_item=="WindGenerator":return "PLACE"
	if active_item=="Nova":return "LET NOVA OUT"
	if active_item=="Medkit":return "USE MEDKIT"
	if active_item in ["Can","Tumbler"]:return "TAKE WATER"
	if active_item.ends_with("Water Can") and aim_valid and is_instance_valid(aim_collider) and get_node("SurvivalServices").is_filter(aim_collider):return "FILTER WATER"
	if not is_instance_valid(aim_collider):aim_collider=null;aim_valid=false
	if active_item=="Binoculars":return get_node("PortableElectronics").look_caption()
	if active_item in ["Solar Torch","Walkie Talkie","ElectricLamp"] and not get_node("PortableElectronics").fault_for(active_item).is_empty():return "SHAKE" if get_node("PortableElectronics").fault_for(active_item)=="contact" else "REPAIR"
	if active_item in ["Solar Torch","Walkie Talkie","ElectricLamp"]:
		var tools:=get_node("PortableElectronics")
		if tools.cover_open or tools.battery_animation>0:return ""
	if active_item in ["Solar Torch","ElectricLamp"]:return "LIGHT OFF" if get_node("PortableElectronics").enabled[active_item] else "LIGHT ON"
	if active_item=="Walkie Talkie":return "SEND SIGNAL" if get_node("PortableElectronics").enabled[active_item] else "POWER ON"
	if active_item in ["Torch","Burning Torch"]:
		if _aimed_lamp()!=null:return str(_aimed_lamp().call("interaction_caption"))
		return get_node("SurvivalProgression").held_torch_caption()
	if active_item in ["Diving Tank", "Bandage"]:
		if active_item=="Bandage":return "HEAL"
		return "TAKE OFF" if get_node("SurvivalProgression").diving_tank else "EQUIP"
	if active_item == "Bow":
		return "SHOOT"
	if active_item in preload("res://scripts/weapon_visual.gd").GUNS:
		return str(get_node("Firearms").call("caption"))
	if active_item.begins_with("Guard "):return get_node("RobotWorkshop").caption(active_item)
	if active_item == "Power Sword": return "" if is_swimming else "SWING"
	if active_item == "Exo Suit":
		return get_node("ExoSuit").caption()
	if _is_sand_surface_hit():
		if PlantDB.crop_for_item(active_item)!="":return "PLANT"
		return "DIG BY HAND"
	if aim_valid and aim_collider != null and aim_distance <= PICKUP_RANGE:
		var target: Node = aim_collider
		while target != null:
			if target is Planter:
				if active_item == "Water":return "WATER"
				if target.has_plant():return "GROWING" if target._plant._stage<PlantInstance.Stage.MATURE else "READY"
				return "PLANT"
			if target.is_in_group("debris"):return "COLLECT"
			if "toggle" in target:
				return "CLOSE" if bool(target.get("is_open")) else "OPEN"
			if target is PlantInstance:
				return "GROWING" if target._stage<PlantInstance.Stage.MATURE else ("CUT LEAF" if target.plant_id == "Banana" and target._nearest_banana_leaf() >= 0 else "HARVEST")
			if target.has_method("interact_survival"):
				if target.has_method("interaction_caption"): return str(target.call("interaction_caption"))
				return "USE"
			target = target.get_parent()
	if active_item == "Fishing Rod":
		return "FISH"
	for debris in get_tree().get_nodes_in_group("debris"):
		if debris is Node3D and is_instance_valid(debris) and debris.get("collected") != true and global_position.distance_squared_to(debris.global_position)<=NEARBY_PICKUP_RANGE*NEARBY_PICKUP_RANGE:
			return "COLLECT"
	if active_item in ["Sail Kit","Motor Kit","Rowboat Kit"]:return "BUILD BOAT" if active_item=="Rowboat Kit" else "INSTALL"
	if active_item == "Life Vest":return "EQUIP"
	if _climber.can_throw():return "THROW STONE"
	if active_item == "Spear":return get_node("SurvivalTools").call("caption") if get_node("SurvivalTools").target()!=null else "THROW SPEAR"
	if FOOD_RULES.edible(active_item):return "DRINK" if FOOD_RULES.is_drink(active_item) else "EAT"
	if active_item == "Water":
		return "DRINK"
	if active_item in ["Coconut", "Banana", "Fish", "Cooked Fish", "Roast Bird", "Baked Potato", "Potato", "Carrot", "Tomato", "Onion", "Cooked Meat", "Cooked Crab"]:
		return "EAT"
	return "USE"


func can_interact_now() -> bool:
	if get_node("RobotArmy").remote.on or _suit_catch()!=null:return get_node("RobotArmy").remote.bag.target()!=null
	var machines := get_node_or_null("RobotDirector")
	if machines != null and machines.call("finishable") != null:
		return true
	if not _rider.caption().is_empty():return true
	if is_instance_valid(get_node("HuntingCargo").held) or get_node("SurvivorMoves").carrying():return true
	if get_node("ExoSuit").aimed():return true
	if unlit_fire()!=null or not cup.at_fire().is_empty():return true
	if (is_swimming or active_item not in FIRES) and near_debris()!=null:return true
	if _climber.active:return _climber.caption()!=""
	if not _climber.in_reach().is_empty() or _climber.can_throw():return true
	if not str(get_node("IslandMissions").caption()).is_empty():return true
	if get_node("OceanSalvage").aimed_cache()!=null:return true
	if get_node("TreasureHunt").aimed_bottle()!=null:return not get_node("TreasureHunt").busy()
	if get_node("StoryMissions").aimed_prop()!=null:return true
	if is_instance_valid(boat_vehicle):return true
	if active_item in ["Harpoon Gun","Net Gun"]:return Inventory.has(active_item,1)
	if get_node("RaftDefense").aimed_repair()!=null:return not get_node("RaftDefense").busy()
	if aim_valid and is_instance_valid(aim_collider) and aim_distance<=PICKUP_RANGE and aim_collider.is_in_group("animal_carcass"):return true
	if aim_valid and is_instance_valid(aim_collider) and aim_distance<=PICKUP_RANGE and (aim_collider.is_in_group("interactable_boat") or aim_collider.is_in_group("boat_workshop")):return true
	if active_item=="Fishing Rod" and _fishing_catch:return not is_swimming and not build_mode and _action.kind!="take_fish"
	if not preload("res://scripts/garden_items.gd").box_crop(active_item).is_empty():return Inventory.has(active_item,1)
	if active_item=="Wire":return Inventory.has("Wire",1) and _power_wiring().target()!=null
	if active_item.is_empty() and get_node("SurvivalProgression").call("can_refill_air"): return true
	if active_item=="Shovel" and aim_collider is PlantInstance:return aim_distance<=PICKUP_RANGE and aim_collider._stage>=3
	if active_item in ["Pickaxe","Shovel","Paddle","Anchor"] or (active_item=="Axe" and get_node("SurvivalTools").call("target")!=null):
		return get_node("SurvivalTools").call("can_use")
	if active_item in ["WindGenerator","ElectricLamp","Nova"]:return Inventory.has(active_item,1)
	if active_item=="Medkit":return Stats.health<Stats.MAX_VALUE and Inventory.has(active_item,1)
	if active_item in ["Can","Tumbler"]:return Inventory.has(active_item,1) and cup.water()
	if FOOD_RULES.edible(active_item) and Inventory.has(active_item,1):return true
	if not is_instance_valid(aim_collider):aim_collider=null;aim_valid=false
	if active_item in ["Solar Torch","Binoculars","Walkie Talkie"]:return Inventory.has(active_item,1)
	if active_item in ["Torch","Burning Torch"]:return not get_node("SurvivalProgression").held_torch_caption().is_empty()
	if active_item in ["Cooked Meat", "Cooked Crab"] and Inventory.has(active_item,1):
		return true
	if active_item == "Bandage" and Stats.health < 100 and Inventory.has("Bandage", 1):
		return true
	if active_item == "Diving Tank" and Inventory.has("Diving Tank", 1):
		return true
	if active_item in ["Coconut", "Banana", "Fish", "Cooked Fish", "Roast Bird", "Baked Potato", "Potato", "Carrot", "Tomato", "Onion", "Water"] and Inventory.has(active_item, 1):
		return true
	if active_item.begins_with("Guard "):return Inventory.has(active_item,1)
	if active_item == "Bow" or active_item == "Exo Suit":
		return true
	if active_item == "Power Sword":
		return not is_swimming
	if active_item in preload("res://scripts/weapon_visual.gd").GUNS:
		return true     # in the water it explains why it will not fire
	if active_item == "Life Vest" and Inventory.has("Life Vest", 1) and not life_vest_equipped:
		return true
	if active_item == "Fishing Rod" and _valid_fishing_cast() and _fishing_time_remaining <= 0.0:
		return true
	if active_item == "Spear": return Inventory.has("Spear",1) and _equipment.cooldown<=0 and not get_node("SurvivalTools").blocked()
	if active_item in ["Sail Kit", "Motor Kit","Rowboat Kit"] and Inventory.has(active_item, 1):
		var raft := _get_raft_node()
		if raft != null and global_position.distance_to(raft.global_position) <= 9.0:
			return true
	if aim_valid and aim_collider != null:
		var c := aim_collider
		if c.is_in_group("debris") and aim_distance <= PICKUP_RANGE:
			return true
		var n: Node = c
		while n != null:
			if n.has_method("interact_survival") and aim_distance <= PICKUP_RANGE:
				return true
			if "toggle" in n and aim_distance <= PICKUP_RANGE:
				return true
			# Farming: the hand/use button must appear when the crosshair points
			# at an empty planter while a seed is equipped (plant), or at a
			# grown plant (pick fruit / chop / dig / remove stump).
			if n is Planter:
				if aim_distance > PICKUP_RANGE:
					return false
				if active_item == "Water" and Inventory.has("Water", 1) and float(n.get("moisture")) < 0.95:
					return true
				if active_item == "Sand" and Inventory.has("Sand", 1) \
						and not (n as Planter).has_sand():
					return true
				if not (n as Planter).has_plant() \
					and PlantDB.crop_for_item(active_item)!="" and Inventory.has(active_item, 1):
					return true
				break  # a planter with a plant already in it is not hand-usable
			if n is PlantInstance:
				return aim_distance <= PICKUP_RANGE and int(n.get("_stage")) >= 3  # MATURE / FALLING / STUMP
			n = n.get_parent()
	if _sand_gather_cooldown <= 0.0 and _is_sand_surface_hit():
		return true
	# Nearby debris the E key would collect without aiming.
	var here := global_position
	for d in get_tree().get_nodes_in_group("debris"):
		if d is Node3D and is_instance_valid(d) and d.get("collected") != true:
			if here.distance_squared_to(d.global_position) <= NEARBY_PICKUP_RANGE*NEARBY_PICKUP_RANGE:
				return true
	return false

# ============================================================
# CLIMB OUT OF THE OCEAN — board the raft / foundation from the water
# ============================================================
## Nearest build surface (raft or any foundation) whose deck edge is within
## CLIMB_OUT_RANGE horizontally and whose deck sits above the water line —
## i.e. a real ledge the swimmer can pull themselves onto. Returns null when
## no climbable surface is near.
func _nearest_climb_surface() -> Node3D:
	var best: Node3D = null
	var best_d: float = CLIMB_OUT_RANGE
	var here := global_position
	var nearby_limit := (CLIMB_OUT_RANGE+1.5)*(CLIMB_OUT_RANGE+1.5)
	var oc := _get_ocean()
	var water_y: float = oc.get_height(here) if oc != null else -INF
	for s in get_tree().get_nodes_in_group("build_surface"):
		if s == null or not is_instance_valid(s) or not (s is Node3D):
			continue
		# Only the raft itself and Foundations are deck ledges you can pull
		# yourself onto from the water (walls/roofs are not climb targets).
		if not (s.name.begins_with("Raft") or s.name.begins_with("Foundation")):
			continue
		# A foundation's 2x2 footprint fits inside this conservative circle.
		# Reject distant decks before inverting their support transforms.
		var center: Vector3 = s.global_position
		var separation := Vector2(center.x-here.x,center.z-here.z)
		if separation.length_squared() > nearby_limit:
			continue
		# Deck top = flat origin + half thickness (raft and foundations are
		# both 0.3 thick boxes; this matches how the player walks on them).
		var flat: Transform3D = _get_flat_support_transform(s)
		var deck_top: float = flat.origin.y + FOUNDATION_HALF_HEIGHT
		if deck_top < water_y - 0.05:
			continue  # submerged — nothing to climb onto
		# Horizontal distance from the player to the deck footprint.
		var local: Vector3 = flat.affine_inverse() * global_position
		var hx := clampf(local.x, -FOUNDATION_HALF_WIDTH, FOUNDATION_HALF_WIDTH)
		var hz := clampf(local.z, -FOUNDATION_HALF_DEPTH, FOUNDATION_HALF_DEPTH)
		var d: float = Vector2(local.x - hx, local.z - hz).length()
		if d < best_d:
			best_d = d
			best = s
	return best

## True while swimming AND next to a climbable deck — the mobile CLIMB button
## only appears then (never on land, never in open water).
func can_climb_out() -> bool:
	return is_swimming and _nearest_climb_surface() != null

## Pull the player out of the water onto the nearest deck edge. Used by the
## mobile CLIMB button and by E while swimming. Lands the capsule a small
## step onto the deck (not teetering on the exact edge) and zeroes the swim
## velocity so the player immediately walks normally.
func climb_out() -> void:
	var surface := _nearest_climb_surface()
	if surface == null:
		return
	var flat: Transform3D = _get_flat_support_transform(surface)
	var deck_top: float = flat.origin.y + FOUNDATION_HALF_HEIGHT
	var local: Vector3 = flat.affine_inverse() * global_position
	# Land inside the edge so the player stands on the deck, not at the lip.
	var land_x := clampf(local.x, -(FOUNDATION_HALF_WIDTH - CLIMB_LAND_INSET),
		FOUNDATION_HALF_WIDTH - CLIMB_LAND_INSET)
	var land_z := clampf(local.z, -(FOUNDATION_HALF_DEPTH - CLIMB_LAND_INSET),
		FOUNDATION_HALF_DEPTH - CLIMB_LAND_INSET)
	var target: Vector3 = flat * Vector3(land_x, 0.0, land_z)
	# Capsule centre sits just above the deck top (human-sized capsule: total
	# height 1.8m = radius 0.3 + height 1.2, centred on the body origin, so the
	# standing centre is 0.9m above the surface) — gravity settles the last cm.
	target.y = deck_top + 0.95
	global_position = target
	velocity = Vector3.ZERO
	is_swimming = false
	was_swimming = false

func _rotate_build() -> void:
	# Hold Shift for 15° fine steps (e.g. angling a center wall), otherwise 90°.
	var step: float = BUILD_ROTATION_FINE_STEP if Input.is_key_pressed(KEY_SHIFT) else BUILD_ROTATION_STEP
	build_rotation += step
	if build_rotation >= TAU:
		build_rotation -= TAU

func _rotate_build_x() -> void:
	build_rotation_x += PI / 2.0
	if build_rotation_x >= TAU:
		build_rotation_x -= TAU

# ============================================================
# BUILD SYSTEM — GRID & OCCUPANCY
# ============================================================
func _get_raft_node() -> Node3D:
	if _raft_node != null and is_instance_valid(_raft_node):
		return _raft_node
	_raft_node = get_tree().get_first_node_in_group("build_surface") as Node3D
	if _raft_node != null:
		_grid_register(Vector2i.ZERO, _raft_node)
	return _raft_node

# Canonical structural deck height: top surface of the Foundation floor.
# Every Foundation uses this same height — no cumulative calculation.
func _get_structural_deck_y() -> float:
	var raft: Node3D = _get_raft_node()
	if raft == null:
		return 0.0
	var flat_xf: Transform3D = _get_flat_support_transform(raft)
	return flat_xf.origin.y + FOUNDATION_HALF_HEIGHT

# Convert world position to grid cell relative to the raft.
func _world_to_grid(world_pos: Vector3) -> Vector2i:
	var raft := _get_raft_node()
	if raft == null:
		return Vector2i.ZERO
	# Use flat transform (no wave tilt) for consistent grid mapping
	var flat_xform: Transform3D = _get_flat_support_transform(raft)
	var local: Vector3 = flat_xform.affine_inverse() * world_pos
	var cx: int = int(roundf(local.x / FOUNDATION_WIDTH))
	var cz: int = int(roundf(local.z / FOUNDATION_DEPTH))
	return Vector2i(cx, cz)

# Get the world-space center of a grid cell relative to the raft.
func _grid_to_world(cell: Vector2i) -> Vector3:
	var raft := _get_raft_node()
	if raft == null:
		return Vector3.ZERO
	var local: Vector3 = Vector3(cell.x * FOUNDATION_WIDTH, 0.0, cell.y * FOUNDATION_DEPTH)
	# Use flat transform (no wave tilt) so grid positions are always level
	return _get_flat_support_transform(raft) * local

# Register a piece in the occupancy grid.
func _grid_register(cell: Vector2i, piece: Node3D) -> void:
	_grid_occupancy[cell] = piece

# Unregister a piece from the grid.
func _grid_unregister(cell: Vector2i) -> void:
	_grid_occupancy.erase(cell)

# Check if a cell is occupied.
func _grid_is_occupied(cell: Vector2i) -> bool:
	return _grid_occupancy.has(cell)

# A cell is blocked when it holds a REAL placed piece, or when it is the
# raft's own cell. The raft itself is registered at (0,0) as a structural
# anchor; the FIRST Foundation must be placed in a NEIGHBOR cell, because a
# Foundation on the raft's own cell would be buried INSIDE the raft box
# (identical 2x0.3x2 volume -> z-fighting, raft color bleed, blocked deck).
func _grid_is_blocked(cell: Vector2i) -> bool:
	var raft_node: Node3D = _get_raft_node()
	if raft_node != null and _world_to_grid(raft_node.global_position) == cell:
		return true
	if not _grid_occupancy.has(cell):
		return false
	var occ: Node3D = _grid_occupancy[cell] as Node3D
	if occ == null or not is_instance_valid(occ):
		return false
	return occ != raft_node

# Get the cell that a support piece occupies.
func _get_piece_cell(piece: Node3D) -> Vector2i:
	return _world_to_grid(piece.global_position)

# Find the support piece's cell, then determine which adjacent cell
# the player's aim is targeting.
func _aim_to_candidate_cell(support: Node3D) -> Vector2i:
	var support_cell: Vector2i = _get_piece_cell(support)
	# Convert aim point to support-local space
	var raft := _get_raft_node()
	if raft == null:
		return support_cell
	# Use flat transform (no wave tilt) for consistent aim-to-cell mapping
	var flat_xform: Transform3D = _get_flat_support_transform(raft)
	var local_aim: Vector3 = flat_xform.affine_inverse() * aim_point
	# Determine direction from support center to aim point
	var dx: float = local_aim.x - support_cell.x * FOUNDATION_WIDTH
	var dz: float = local_aim.z - support_cell.y * FOUNDATION_DEPTH
	# Map to grid offset
	var ox: int = 0
	var oz: int = 0
	# Determine which edge/corner the aim is closest to
	var abs_dx: float = absf(dx)
	var abs_dz: float = absf(dz)
	if abs_dx < 0.01 and abs_dz < 0.01:
		# Aim at center — use hit normal instead
		var normal_local: Vector3 = flat_xform.basis.inverse() * aim_normal
		normal_local.y = 0.0
		if normal_local.length() > 0.001:
			normal_local = normal_local.normalized()
			ox = int(roundf(normal_local.x))
			oz = int(roundf(normal_local.z))
		else:
			return support_cell
	elif abs_dx > abs_dz:
		# Primarily X direction
		ox = 1 if dx > 0 else -1
		# Check if also at Z edge for corner
		if abs_dz > FOUNDATION_HALF_WIDTH * 0.7:
			oz = 1 if dz > 0 else -1
	else:
		# Primarily Z direction
		oz = 1 if dz > 0 else -1
		if abs_dx > FOUNDATION_HALF_WIDTH * 0.7:
			ox = 1 if dx > 0 else -1
	return support_cell + Vector2i(ox, oz)

# ============================================================
# BUILD SYSTEM — STRUCTURAL SUPPORT
# ============================================================
func _is_structurally_supported(piece: Node3D) -> bool:
	# Raft is always supported
	if piece.name.begins_with("Raft"):
		return true
	# A piece sitting ON the raft (or in a cardinal neighbor cell) is supported
	# directly — the raft is located from the scene node, NOT _grid_occupancy,
	# which is overwritten when the first Foundation is placed on the raft's
	# cell (without this, that Foundation fails its own structural check and
	# every later build returns NO STRUCTURAL SUPPORT).
	var raft_sn: Node3D = _get_raft_node()
	if raft_sn != null:
		var raft_cell_sn: Vector2i = _world_to_grid(raft_sn.global_position)
		var piece_cell_sn: Vector2i = _get_piece_cell(piece)
		if piece_cell_sn == raft_cell_sn:
			return true
		if absi(piece_cell_sn.x - raft_cell_sn.x) + absi(piece_cell_sn.y - raft_cell_sn.y) == 1:
			return true
	# BFS from piece to find a path back to the raft — avoids infinite recursion
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = []
	var start_cell: Vector2i = _get_piece_cell(piece)
	visited[start_cell] = true
	queue.append(start_cell)
	while not queue.is_empty():
		var current_cell: Vector2i = queue.pop_front()
		# Cardinal neighbors (full edge connection)
		var cardinal: Array[Vector2i] = [
			current_cell + Vector2i(0, -1), current_cell + Vector2i(0, 1),
			current_cell + Vector2i(-1, 0), current_cell + Vector2i(1, 0),
		]
		for n in cardinal:
			if visited.has(n):
				continue
			if _grid_occupancy.has(n):
				var neighbor: Node3D = _grid_occupancy[n] as Node3D
				if neighbor != null and is_instance_valid(neighbor):
					if neighbor.name.begins_with("Raft"):
						return true
					visited[n] = true
					queue.append(n)
		# Diagonal neighbors — only count when connecting to raft root
		var diagonal: Array[Vector2i] = [
			current_cell + Vector2i(-1, -1), current_cell + Vector2i(1, -1),
			current_cell + Vector2i(-1, 1), current_cell + Vector2i(1, 1),
		]
		for n in diagonal:
			if visited.has(n):
				continue
			if _grid_occupancy.has(n):
				var neighbor: Node3D = _grid_occupancy[n] as Node3D
				if neighbor != null and is_instance_valid(neighbor):
					if neighbor.name.begins_with("Raft"):
						return true
	return false

func _get_support_path(piece: Node3D) -> Array[String]:
	var path: Array[String] = []
	var current: Node3D = piece
	var visited: Dictionary = {}
	while current != null:
		if visited.has(current):
			break
		visited[current] = true
		path.append(current.name)
		if current.name.begins_with("Raft"):
			break
		var sockets_node := current.get_node_or_null("BuildSockets")
		if sockets_node == null:
			break
		var parent_piece: Node3D = null
		for socket in sockets_node.get_children():
			if socket is BuildSocket and socket.occupying_piece != null \
				and is_instance_valid(socket.occupying_piece):
				parent_piece = socket.occupying_piece
				break
		current = parent_piece
	return path

# ============================================================
# BUILD SYSTEM — SOCKET HELPERS
# ============================================================
func _get_all_sockets(root: Node) -> Array[BuildSocket]:
	var result: Array[BuildSocket] = []
	if root == null:
		return result
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is BuildSocket:
			result.append(n)
		for c in n.get_children():
			stack.append(c)
	return result

## True when the crosshair is aimed at (or above) a roof's TOP face — i.e. the
## player is standing on it / looking down at it, so walls may mount it.
func _is_roof_top_aim(roof: Node3D, aim_world: Vector3) -> bool:
	if roof == null or _find_piece_name(roof) != "Roof":
		return false
	var flat: Transform3D = _get_flat_support_transform(roof)
	var local: Vector3 = flat.affine_inverse() * aim_world
	return local.y >= 0.03

func _find_support_piece(collider: Node3D) -> Node3D:
	if collider == null:
		return null
	if _editing != null and (collider == _editing or _editing.is_ancestor_of(collider)):
		return null
	if collider.name.begins_with("Foundation") or collider.name.begins_with("Wall") \
		or collider.name.begins_with("Roof") or collider.name.begins_with("Stairs") \
		or collider.name.begins_with("Door") or collider.name.begins_with("Window") \
		or collider.name.begins_with("Raft"):
		if collider.get_node_or_null("BuildSockets") != null:
			return collider
	var current: Node = collider
	for _i in range(5):
		if current == null:
			break
		if current is Node3D and current.get_node_or_null("BuildSockets") != null:
			return current as Node3D
		current = current.get_parent()
	return null

func _find_piece_name(node: Node3D) -> String:
	if node == null:
		return ""
	if node.name.begins_with("WallTorch"): return "WallTorch"
	# Half walls share wall attachments, but save their distinct scene.
	if node.name.begins_with("HalfWall"): return "Wall"
	for n in BUILD_RECIPE_NAMES:
		if node.name.begins_with(n):
			return n
	if node.name.begins_with("BeachWell"): return "BeachWell"
	if node.name.begins_with("Raft"):
		return "Raft"
	return ""

func _piece_name_from_node(node: Node3D) -> String:
	if node != null and node.name.begins_with("HalfWall"): return "HalfWall"
	return _find_piece_name(node)

func _placement_children(container: Node) -> Array[Node]:
	var pieces: Array[Node] = []
	for child in container.get_children():
		if child != _editing and not child.is_queued_for_deletion(): pieces.append(child)
	return pieces

func _get_socket_world_direction(socket: BuildSocket) -> Vector3:
	var parent_piece: Node3D = socket.get_parent_piece()
	if parent_piece == null:
		return Vector3.FORWARD
	# Use flat transform (no wave tilt) for consistent direction scoring
	var parent_basis: Basis = _get_flat_support_transform(parent_piece).basis
	var local_pos: Vector3 = socket.position
	if absf(local_pos.y) < 0.01:
		local_pos.y = 0.0
	if local_pos.length() < 0.001:
		return Vector3.UP
	return (parent_basis * local_pos.normalized()).normalized()

func _is_corner_socket(socket: BuildSocket) -> bool:
	var sname: String = socket.name
	return sname.contains("NorthEast") or sname.contains("NorthWest") \
		or sname.contains("SouthEast") or sname.contains("SouthWest")

# ============================================================
# BUILD SYSTEM — TRANSFORM SOLVERS
# Get the support's flat transform (position + Y-rotation only, no wave tilt).
# This ensures placed buildings are always level, not tilted with waves.
func _get_flat_support_transform(support: Node3D) -> Transform3D:
	var pos: Vector3 = support.global_position
	var yaw: float = support.global_rotation.y
	return Transform3D(Basis(Vector3.UP, yaw), pos)

# Edge/face placement: new piece socket coincides with target socket.
# Always flat — ignores wave tilt.
func _solve_socket_transform(
	target_socket: BuildSocket,
	new_piece_socket_local_pos: Vector3,
	support: Node3D,
) -> Transform3D:
	# Use flat support transform (no wave tilt)
	var flat_xform: Transform3D = _get_flat_support_transform(support)
	var socket_local: Vector3 = target_socket.position
	var target_flat_pos: Vector3 = flat_xform * socket_local
	var rotated_offset: Vector3 = new_piece_socket_local_pos.rotated(Vector3.UP, build_rotation)
	var piece_center: Vector3 = target_flat_pos - rotated_offset
	var piece_basis: Basis = flat_xform.basis.rotated(Vector3.UP, build_rotation)
	return Transform3D(piece_basis, piece_center)

# Determine which cardinal edge of a foundation the crosshair targets.
# Returns the foundation edge socket name (e.g. "Socket_North").
func _select_wall_edge(foundation: Node3D, aim_world: Vector3) -> String:
	var flat_xf: Transform3D = _get_flat_support_transform(foundation)
	var local_aim: Vector3 = flat_xf.affine_inverse() * aim_world
	var half_w: float = FOUNDATION_HALF_WIDTH
	# Perpendicular distance from aim to each edge line in local space.
	var dist_n: float = absf(local_aim.z - half_w)
	var dist_s: float = absf(local_aim.z + half_w)
	var dist_e: float = absf(local_aim.x - half_w)
	var dist_w: float = absf(local_aim.x + half_w)
	var edges: Array = [
		{"name": "Socket_North", "dist": dist_n, "out": Vector3(0, 0, 1)},
		{"name": "Socket_South", "dist": dist_s, "out": Vector3(0, 0, -1)},
		{"name": "Socket_East",  "dist": dist_e, "out": Vector3(1, 0, 0)},
		{"name": "Socket_West",  "dist": dist_w, "out": Vector3(-1, 0, 0)},
	]
	edges.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["dist"] < b["dist"])
	var best_name: String = edges[0]["name"]
	var best_dist: float = edges[0]["dist"]
	# Corner tolerance — when two edges are close, use camera direction to break tie.
	const CORNER_TOL: float = 0.25
	var candidates: Array = []
	for e in edges:
		if e["dist"] <= best_dist + CORNER_TOL:
			candidates.append(e)
	if candidates.size() == 1:
		return candidates[0]["name"]
	var cam_fwd: Vector3 = -camera.global_transform.basis.z
	var cam_flat: Vector3 = Vector3(cam_fwd.x, 0.0, cam_fwd.z).normalized()
	var best_score: float = -INF
	for e in candidates:
		var score: float = cam_flat.dot(e["out"])
		if score > best_score:
			best_score = score
			best_name = e["name"]
	return best_name

# Edge-snapping wall placement: wall snaps to the foundation edge the crosshair targets.
# The wall's width runs along the edge; the wall also SLIDES along the edge to follow
# the crosshair, so corners and any point along the edge work. Edge rotation is
# computed from the socket position.
func _compute_wall_transform(foundation: Node3D, aim_world: Vector3) -> Transform3D:
	var edge_name: String = _select_wall_edge(foundation, aim_world)
	var sockets_node: Node3D = foundation.get_node_or_null("BuildSockets")
	if sockets_node == null:
		return Transform3D()
	var edge_socket: Node3D = sockets_node.get_node_or_null(edge_name)
	if edge_socket == null:
		return Transform3D()
	# Flat transform of the foundation (no wave tilt).
	var flat_xf: Transform3D = _get_flat_support_transform(foundation)
	# Edge socket local position — e.g. (0, 0.15, 1) for North, (1, 0.15, 0) for East.
	var socket_local: Vector3 = edge_socket.position
	# Edge-specific rotation: wall width must run ALONG the edge.
	#   North/South edges (socket offset along Z): wall along X → no rotation.
	#   East/West  edges (socket offset along X): wall along Z → rotate 90°.
	# The slide axis is the direction the wall runs along.
	var edge_angle: float = 0.0
	if absf(socket_local.x) > absf(socket_local.z):
		edge_angle = PI * 0.5
	# Combined rotation = edge rotation + player build_rotation.
	var total_rot: float = edge_angle + roundf(build_rotation / PI) * PI
	# One complete wall per deck edge; never slide halfway into a neighbour.
	var target_local: Vector3 = socket_local
	var target_flat_pos: Vector3 = flat_xf * target_local
	# Wall Socket_Base local position (bottom center of the wall).
	var wall_base_local: Vector3 = Vector3(0, -1.25, 0)
	var rotated_offset: Vector3 = wall_base_local.rotated(Vector3.UP, total_rot)
	# Wall center = slid edge socket world pos − rotated base offset.
	var piece_center: Vector3 = target_flat_pos - rotated_offset
	# Wall basis = foundation basis rotated by combined angle.
	var piece_basis: Basis = flat_xf.basis.rotated(Vector3.UP, total_rot)
	return Transform3D(piece_basis, piece_center)

# Tile-slot edge placement for Wall/Door/Window on a deck edge (Foundation or
# Raft). Walls are exactly one deck cell wide (2.0m), so each cell's edge can
# hold ONE wall, centered on that cell — aiming anywhere along an edge snaps to
# the slot under the crosshair. If that slot already holds a wall, the ghost
# auto-shifts to the nearest free slot along the same edge line (±1 cell) so
# two walls TILE FLUSH side-by-side instead of overlapping or leaving a gap.
# When nothing nearby is free, returns the aimed slot's transform so the ghost
# still shows RED at the blocked spot (overlap validation runs downstream).
func _solve_wall_edge_tile(deck: Node3D, aim_world: Vector3, edge_name: String) -> Transform3D:
	var sockets_node: Node3D = deck.get_node_or_null("BuildSockets")
	if sockets_node == null:
		return Transform3D()
	var edge_socket: Node3D = sockets_node.get_node_or_null(edge_name)
	if edge_socket == null:
		return Transform3D()
	var flat_xf: Transform3D = _get_flat_support_transform(deck)
	var socket_local: Vector3 = edge_socket.position
	# Edge rotation + slide axis (mirrors _compute_wall_transform).
	var edge_angle: float = 0.0
	var edge_axis: Vector3 = Vector3(1, 0, 0)
	if absf(socket_local.x) > absf(socket_local.z):
		edge_angle = PI * 0.5
		edge_axis = Vector3(0, 0, 1)
	var total_rot: float = edge_angle + roundf(build_rotation / PI) * PI
	var local_aim: Vector3 = flat_xf.affine_inverse() * aim_world
	var raw_along: float = local_aim.dot(edge_axis) - socket_local.dot(edge_axis)
	# Slot index under the crosshair: deck cells are 2.0m, so slots repeat every
	# 2.0m along the edge, starting at the aimed deck cell's edge midpoint.
	var k0: int = int(roundf(raw_along / 2.0))
	var dir: int = 1 if raw_along >= float(k0) * 2.0 else -1
	var wall_base_local: Vector3 = Vector3(0, -1.25, 0)
	var rotated_offset: Vector3 = wall_base_local.rotated(Vector3.UP, total_rot)
	var piece_basis: Basis = flat_xf.basis.rotated(Vector3.UP, total_rot)
	var fallback: Transform3D = Transform3D()
	# Try the aimed slot first, then walk outward in the aim direction so the
	# ghost continues the wall line naturally: k0, k0±1, k0±2.
	var order: Array[int] = [k0, k0 + dir, k0 - dir, k0 + dir * 2, k0 - dir * 2]
	for k in order:
		var target_local: Vector3 = socket_local + edge_axis * (2.0 * float(k))
		var target_flat_pos: Vector3 = flat_xf * target_local
		var cand: Transform3D = Transform3D(piece_basis, target_flat_pos - rotated_offset)
		if k == k0:
			fallback = cand
		if _wall_edge_slot_taken(cand, edge_axis, deck):
			continue
		if not _validate_wall_footprint(cand).get("valid", false):
			continue
		_diag["wall_tile_k"] = k
		return cand
	return fallback

# True when a placed Wall/Door/Window already occupies the same deck-edge slot
# as the candidate wall (same edge LINE, not merely nearby — corner walls on
# perpendicular edges must stay allowed).
func _wall_edge_slot_taken(cand: Transform3D, edge_axis: Vector3, deck: Node3D) -> bool:
	var ax: Vector2 = Vector2(edge_axis.x, edge_axis.z).normalized()
	var raft: Node3D = _get_raft_node()
	if raft == null:
		return false
	var bp: Node3D = raft.get_node_or_null("BuiltPieces")
	if bp == null:
		return false
	for w in bp.get_children():
		if not (w is Node3D) or w == deck or not is_instance_valid(w):
			continue
		var wn: String = _find_piece_name(w)
		if wn != "Wall" and wn != "Door" and wn != "Window":
			continue
		var d: Vector2 = Vector2(cand.origin.x - w.global_position.x, cand.origin.z - w.global_position.z)
		var along: float = d.dot(ax)
		var perp: Vector2 = d - ax * along
		# Only walls on the SAME floor level conflict — a second-floor wall above
		# a first-floor wall (separated by a roof) may share x/z harmlessly.
		if absf(along) < 1.9 and perp.length() < 0.5 and absf(cand.origin.y - w.global_position.y) < 1.7:
			return true
	return false

# Corner placement: foundation corner touches support corner.
# Always flat — ignores wave tilt.
func _solve_corner_transform(
	corner_socket: BuildSocket,
	_piece_name: String,
	support: Node3D,
) -> Transform3D:
	var flat_xform: Transform3D = _get_flat_support_transform(support)
	var support_pos: Vector3 = flat_xform.origin
	var local_dir: Vector3 = corner_socket.position
	local_dir.y = 0.0
	var sign_x: float = signf(local_dir.x)
	var sign_z: float = signf(local_dir.z)
	if absf(sign_x) < 0.5:
		sign_x = 0.0
	if absf(sign_z) < 0.5:
		sign_z = 0.0
	var half_ext: float = FOUNDATION_HALF_WIDTH
	var cell_half: float = FOUNDATION_HALF_WIDTH
	var corner_offset_local: Vector3 = Vector3(
		sign_x * (cell_half + half_ext),
		0.0,
		sign_z * (cell_half + half_ext)
	)
	var rotated_offset: Vector3 = corner_offset_local.rotated(Vector3.UP, build_rotation)
	var piece_center: Vector3 = support_pos + flat_xform.basis * rotated_offset
	var piece_basis: Basis = flat_xform.basis.rotated(Vector3.UP, build_rotation)
	return Transform3D(piece_basis, piece_center)

# ============================================================
# BUILD SYSTEM — CANDIDATE SELECTION
# ============================================================
# Find the best socket on the support for the given piece type and aim.
func _find_best_socket(
	support_piece: Node3D,
	piece_name: String,
	aim_world_pos: Vector3,
	target_aim_normal: Vector3,
) -> BuildSocket:
	var best_socket: BuildSocket = null
	var best_score: float = -1.0e10
	var aim_dir: Vector3 = target_aim_normal.normalized()
	var sockets_node := support_piece.get_node_or_null("BuildSockets")
	if sockets_node == null:
		return null
	# Use flat transform for consistent distance scoring (no wave tilt)
	var flat_xf: Transform3D = _get_flat_support_transform(support_piece)
	for socket in sockets_node.get_children():
		if socket == null or not is_instance_valid(socket):
			continue
		if socket.is_occupied:
			continue
		if not socket.is_compatible(piece_name):
			continue
		var socket_flat_pos: Vector3 = flat_xf * socket.position
		var dist: float = aim_world_pos.distance_to(socket_flat_pos)
		if dist > SOCKET_SNAP_RADIUS:
			continue
		var socket_dir: Vector3 = _get_socket_world_direction(socket)
		var alignment: float = socket_dir.dot(aim_dir)
		var score: float = alignment * 10.0 - dist
		if score > best_score:
			best_score = score
			best_socket = socket
	if best_socket == null and debug_building:
		var count: int = 0
		var occ_count: int = 0
		var detail: String = ""
		if sockets_node != null:
			count = sockets_node.get_child_count()
			for s in sockets_node.get_children():
				if s is BuildSocket:
					if s.is_occupied:
						occ_count += 1
						detail += "  [OCC] %s\n" % s.name
					elif not s.is_compatible(piece_name):
						detail += "  [INCOMPAT] %s\n" % s.name
					else:
						var sflat: Vector3 = flat_xf * s.position
						var sd: float = aim_world_pos.distance_to(sflat)
						detail += "  [DIST %.2fm] %s\n" % [sd, s.name]
		push_warning("[BUILD] No socket found! Total: %d, Occ: %d, Piece: %s\n%s" % [count, occ_count, piece_name, detail])
	return best_socket

# Find the best reciprocal socket on the new piece.
# The reciprocal must face OPPOSITE to the support socket.
func _find_reciprocal_socket(
	support_socket: BuildSocket,
	new_piece_temp: Node3D,
	effective_support_name: String,
) -> BuildSocket:
	var new_piece_sockets: Array[BuildSocket] = _get_all_sockets(new_piece_temp)
	var best: BuildSocket = null
	var best_score: float = -1.0e10
	# Get support socket direction in its parent piece's local space.
	# Use full 3D direction (do NOT zero Y) so vertical sockets like
	# Wall.Socket_Top (0, 1.25, 0) and Roof.Socket_Base (0, -0.075, 0)
	# are correctly identified as opposite-facing.
	var support_local_dir: Vector3 = support_socket.position
	if support_local_dir.length() > 0.001:
		support_local_dir = support_local_dir.normalized()
	else:
		support_local_dir = Vector3.FORWARD
	# STAIRS STACKING: the reciprocal for a stair is always its Socket_Base — the
	# diagonal sockets defeat the generic opposite-facing scoring, so pick it
	# directly when the support is a stair.
	if effective_support_name == "Stairs":
		for s in new_piece_sockets:
			if s != null and s.name == "Socket_Base" and s.is_compatible("Stairs"):
				return s
	for s in new_piece_sockets:
		if s == null or not is_instance_valid(s):
			continue
		if not s.is_compatible(effective_support_name):
			continue
		var score: float = 0.0
		# Type compatibility score
		if support_socket.socket_type == BuildSocket.SocketType.FOUNDATION_EDGE \
			and s.socket_type == BuildSocket.SocketType.FOUNDATION_EDGE:
			score = 10.0
		elif support_socket.socket_type == BuildSocket.SocketType.FOUNDATION_TOP \
			and s.socket_type == BuildSocket.SocketType.WALL_BASE:
			score = 10.0
		elif support_socket.socket_type == BuildSocket.SocketType.WALL_TOP \
			and s.socket_type == BuildSocket.SocketType.WALL_BASE:
			score = 10.0
		elif support_socket.socket_type == BuildSocket.SocketType.WALL_SIDE \
			and s.socket_type == BuildSocket.SocketType.WALL_SIDE:
			score = 10.0
		elif support_socket.socket_type == BuildSocket.SocketType.FOUNDATION_TOP \
			and (s.socket_type == BuildSocket.SocketType.DOOR_SLOT \
				or s.socket_type == BuildSocket.SocketType.WINDOW_SLOT):
			score = 10.0
		elif support_socket.socket_type == BuildSocket.SocketType.WALL_TOP \
			and s.socket_type == BuildSocket.SocketType.WALL_TOP:
			score = 10.0
		else:
			score = 1.0
		# Direction-opposite bonus: reciprocal must face opposite direction.
		# Use full 3D direction so vertical sockets are handled correctly.
		var new_local_dir: Vector3 = s.position
		if new_local_dir.length() > 0.001:
			new_local_dir = new_local_dir.normalized()
		else:
			new_local_dir = Vector3.FORWARD
		var dot: float = support_local_dir.dot(new_local_dir)
		# dot < 0 means opposite facing = correct reciprocal
		# dot ≈ 0 means perpendicular = acceptable for some types
		# dot > 0 means same direction = WRONG
		if dot < -0.5:
			score += 50.0  # Strong bonus for opposite-facing
		elif dot > 0.5:
			score -= 100.0  # Strong penalty for same-direction
		if score > best_score:
			best_score = score
			best = s
	return best

# ============================================================
# BUILD SYSTEM — VALIDATION HELPERS
# ============================================================
var _shape_cache: Dictionary = {}
var _ghost_target_socket: BuildSocket = null
var _ghost_transform: Transform3D
var _ghost_cell: Vector2i = Vector2i(999999, 999999)
var _ghost_support: Node3D = null

func _get_validation_shape(piece_scene: PackedScene) -> Shape3D:
	if _shape_cache.has(piece_scene):
		return _shape_cache[piece_scene]
	var temp: Node3D = _solver_template(piece_scene)
	var col := temp.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var shape: Shape3D
	if col != null and col.shape != null:
		shape = col.shape.duplicate()
	else:
		# Door has no directly-named full panel (its colliders are frame posts +
		# a swing leaf under LeafBody) — use its largest descendant box, which
		# for a closed door is the 1.4x2.15x0.06 leaf.
		shape = _largest_descendant_box(temp)
		if shape == null:
			var bs := BoxShape3D.new()
			bs.size = Vector3(1, 1, 1)
			shape = bs
	if piece_scene.resource_path.ends_with("window.tscn"):
		var window_box := BoxShape3D.new()
		window_box.size = Vector3(2.0, 2.5, 0.2)
		shape = window_box
	_shape_cache[piece_scene] = shape
	return shape

# Largest-volume BoxShape3D anywhere under the piece (covers split-collider
# pieces like the Door whose shapes live under child bodies/pivots).
func _largest_descendant_box(piece: Node3D) -> BoxShape3D:
	var best: BoxShape3D = null
	var best_v: float = 0.0
	for c: Node in piece.find_children("*", "CollisionShape3D", true, false):
		var cs := c as CollisionShape3D
		if cs == null or not (cs.shape is BoxShape3D):
			continue
		var b := cs.shape as BoxShape3D
		var v: float = b.size.x * b.size.y * b.size.z
		if v > best_v:
			best_v = v
			best = b
	return best

# ============================================================
# BUILD SYSTEM — FOOTPRINT VALIDATION
# ============================================================
# Check if a node is a valid build surface (Foundation, Raft, or
# a building piece that itself sits on a valid surface).
func _is_build_surface(node: Node3D) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var n: Node3D = node
	for _i in range(5):
		if n == null:
			break
		if n.is_in_group("build_surface"):
			return true
		var nm: String = n.name
		if nm.begins_with("Foundation") or nm.begins_with("Raft"):
			return true
		n = n.get_parent() as Node3D
	return false

# RIDs to exclude from wall-footprint support rays: the player, the preview
# ghost, and the piece being edited must never block detection of the buildable
# surface underneath the wall.
func _support_ray_excludes() -> Array[RID]:
	var ex: Array[RID] = [get_rid()]
	if ghost != null and is_instance_valid(ghost):
		ex.append(ghost.get_rid())
	if _editing != null and is_instance_valid(_editing):
		ex.append(_editing.get_rid())
	return ex

# Validate that a wall's bottom footprint is supported by build surfaces.
# Uses center-point priority: if the center ray hits a valid surface, the wall
# is valid. This prevents edge-floating-point misses from causing false INVALID.
func _validate_wall_footprint(wall_xform: Transform3D) -> Dictionary:
	var space_state := get_world_3d().direct_space_state
	var bottom_center: Vector3 = wall_xform.origin + wall_xform.basis * Vector3(0, -1.25, 0)
	var w_basis: Basis = wall_xform.basis
	var supported_count: int = 0
	var total_count: int = 0
	var foundation_height_sum: float = 0.0
	var foundation_hit_count: int = 0
	# --- Center-point check (highest priority) ---
	var center_supported: bool = false
	var center_ray_o: Vector3 = bottom_center + Vector3.UP * 1.0
	var center_ray_e: Vector3 = bottom_center + Vector3.DOWN * 3.0
	var center_q := PhysicsRayQueryParameters3D.create(center_ray_o, center_ray_e)
	center_q.collision_mask = 1
	center_q.exclude = _support_ray_excludes()
	var center_hit := space_state.intersect_ray(center_q)
	if center_hit:
		var ch_body: Node3D = center_hit.collider as Node3D
		if _is_build_surface(ch_body):
			var ch_diff: float = absf(bottom_center.y - center_hit.position.y)
			if ch_diff <= placement_surface_tolerance:
				center_supported = true
				foundation_height_sum += center_hit.position.y
				foundation_hit_count += 1
	# --- 3x3 grid sampling, counted per width-column ---
	# A wall is centered ON the deck edge: half its thickness hangs off into the
	# water, so only the inner half must rest on the surface. Counting each
	# width-column as supported when ANY of its depth samples hit prevents the
	# over-water half from wrongly invalidating edge placements (raft edges,
	# foundation edges, and walls slid to corners).
	var sample_count: int = 3
	var _sample_positions: Array[Vector3] = []
	var _sample_supported: Array[bool] = []
	for ix in range(sample_count):
		var tx: float = (float(ix) / float(sample_count - 1)) * 2.0 - 1.0 if sample_count > 1 else 0.0
		var column_supported: bool = false
		for iz in range(sample_count):
			var tz: float = (float(iz) / float(sample_count - 1)) * 2.0 - 1.0 if sample_count > 1 else 0.0
			# 40% inset from width edges to avoid floating-point boundary misses
			var local_off: Vector3 = w_basis * Vector3(tx * 0.6, 0.0, tz * 0.06)
			var sample_pos: Vector3 = bottom_center + local_off
			_sample_positions.append(sample_pos)
			var ray_o: Vector3 = sample_pos + Vector3.UP * 1.0
			var ray_e: Vector3 = sample_pos + Vector3.DOWN * 3.0
			var q := PhysicsRayQueryParameters3D.create(ray_o, ray_e)
			q.collision_mask = 1
			q.exclude = _support_ray_excludes()
			var hit := space_state.intersect_ray(q)
			if hit:
				var hb: Node3D = hit.collider as Node3D
				if _is_build_surface(hb):
					var hd: float = absf(bottom_center.y - hit.position.y)
					if hd <= placement_surface_tolerance:
						column_supported = true
						foundation_height_sum += hit.position.y
						foundation_hit_count += 1
			_sample_supported.append(column_supported)
		if column_supported:
			supported_count += 1
		total_count += 1
	# Center support overrides grid result (prevents edge false-negatives)
	if center_supported and supported_count == 0:
		supported_count = 1
	if total_count == 0:
		total_count = 1
	var support_ratio: float = float(supported_count) / float(total_count)
	var valid: bool = center_supported or support_ratio >= minimum_support_ratio
	var foundation_height: float = foundation_height_sum / float(foundation_hit_count) if foundation_hit_count > 0 else 0.0
	_diag["footprint_total"] = total_count
	_diag["footprint_supported"] = supported_count
	_diag["footprint_ratio"] = support_ratio
	_diag["foundation_height"] = foundation_height
	_diag["bottom_height"] = bottom_center.y
	_diag["center_supported"] = center_supported
	_diag["sample_positions"] = _sample_positions
	_diag["sample_supported"] = _sample_supported
	_diag["footprint_cell_size"] = FOUNDATION_WIDTH * 0.5
	return {"valid": valid, "support_ratio": support_ratio, "supported_count": supported_count, "total_count": total_count, "foundation_height": foundation_height}

# Validate that a foundation's bottom footprint is supported.
func _validate_foundation_footprint(found_xform: Transform3D) -> Dictionary:
	var space_state := get_world_3d().direct_space_state
	var half_w: float = FOUNDATION_HALF_WIDTH
	var sample_count: int = 3
	var supported_count: int = 0
	var total_count: int = 0
	var _sample_positions: Array[Vector3] = []
	var _sample_supported: Array[bool] = []
	for ix in range(sample_count):
		for iz in range(sample_count):
			var tx: float = (float(ix) / float(sample_count - 1)) * 2.0 - 1.0 if sample_count > 1 else 0.0
			var tz: float = (float(iz) / float(sample_count - 1)) * 2.0 - 1.0 if sample_count > 1 else 0.0
			var local_off: Vector3 = Vector3(tx * half_w * 0.8, -FOUNDATION_HALF_HEIGHT, tz * half_w * 0.8)
			var sample_pos: Vector3 = found_xform * local_off
			var ray_origin: Vector3 = sample_pos + Vector3.UP * 1.0
			var ray_end: Vector3 = sample_pos + Vector3.DOWN * 3.0
			var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
			query.collision_mask = 1
			if ghost != null and is_instance_valid(ghost):
				query.exclude = [ghost.get_rid()]
			var result := space_state.intersect_ray(query)
			total_count += 1
			var sample_ok: bool = false
			if result:
				var hit_body: Node3D = result.collider as Node3D
				if _is_build_surface(hit_body):
					sample_ok = true
					supported_count += 1
			_sample_positions.append(sample_pos)
			_sample_supported.append(sample_ok)
	var support_ratio: float = float(supported_count) / float(total_count) if total_count > 0 else 0.0
	var valid: bool = support_ratio >= minimum_support_ratio
	_diag["footprint_total"] = total_count
	_diag["footprint_supported"] = supported_count
	_diag["footprint_ratio"] = support_ratio
	_diag["sample_positions"] = _sample_positions
	_diag["sample_supported"] = _sample_supported
	_diag["footprint_cell_size"] = FOUNDATION_WIDTH * 0.5
	return {"valid": valid, "support_ratio": support_ratio, "supported_count": supported_count, "total_count": total_count}

# Validate that a roof's bottom corners are supported by build surfaces
# (wall tops, other roofs, foundations). Samples a 3x3 grid on the roof's
# bottom plane and records per-sample results for the build overlay.
func _validate_roof_footprint(roof_xform: Transform3D) -> Dictionary:
	var space_state := get_world_3d().direct_space_state
	var sample_count: int = 3
	var supported_count: int = 0
	var total_count: int = 0
	var _sample_positions: Array[Vector3] = []
	var _sample_supported: Array[bool] = []
	for ix in range(sample_count):
		for iz in range(sample_count):
			var tx: float = (float(ix) / float(sample_count - 1)) * 2.0 - 1.0 if sample_count > 1 else 0.0
			var tz: float = (float(iz) / float(sample_count - 1)) * 2.0 - 1.0 if sample_count > 1 else 0.0
			# Bottom plane of the roof (0.15 thick): sample at half thickness below
			# center, inset 40% like the other footprint validators.
			var local_off: Vector3 = Vector3(tx * 0.6, -0.075, tz * 0.6)
			var sample_pos: Vector3 = roof_xform * local_off
			var ray_origin: Vector3 = sample_pos + Vector3.UP * 1.0
			var ray_end: Vector3 = sample_pos + Vector3.DOWN * 3.0
			var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
			query.collision_mask = 1
			if ghost != null and is_instance_valid(ghost):
				query.exclude = [ghost.get_rid()]
			var result := space_state.intersect_ray(query)
			total_count += 1
			var sample_ok: bool = false
			if result:
				var hit_body: Node3D = result.collider as Node3D
				if _is_build_surface(hit_body):
					sample_ok = true
					supported_count += 1
			_sample_positions.append(sample_pos)
			_sample_supported.append(sample_ok)
	# Support ratio from the actual per-cell measurements (matches the overlay
	# grid labels) rather than a raw hit count — the roof overhangs its wall
	# support, so outer cells honestly show partial/0% support.
	var percents: Array = _overlay_sample_percents(_sample_positions, _sample_supported)
	var pct_sum: float = 0.0
	for p in percents:
		pct_sum += p
	var support_ratio: float = pct_sum / (percents.size() * 100.0) if percents.size() > 0 else 0.0
	_diag["footprint_total"] = total_count
	_diag["footprint_supported"] = supported_count
	_diag["footprint_ratio"] = support_ratio
	_diag["sample_positions"] = _sample_positions
	_diag["sample_supported"] = _sample_supported
	_diag["footprint_cell_size"] = 1.0
	return {"valid": support_ratio >= minimum_support_ratio, "support_ratio": support_ratio, "supported_count": supported_count, "total_count": total_count}

func _check_overlap(shape: Shape3D, xform: Transform3D, support: Node3D, extra_skip: Array[Node3D] = []) -> Array[Dictionary]:
	var space_state := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = xform
	query.collision_mask = 1
	# Exclude the player and ghost via RID
	var excluded: Array[RID] = [get_rid()]
	if ghost != null and is_instance_valid(ghost):
		excluded.append(ghost.get_rid())
	if _editing != null and is_instance_valid(_editing):
		excluded.append(_editing.get_rid())
	query.exclude = excluded
	# Build set of support + all ancestors to filter out manually
	var skip_bodies: Array = []
	var excl_node: Node3D = support
	while excl_node != null and is_instance_valid(excl_node):
		skip_bodies.append(excl_node)
		excl_node = excl_node.get_parent() as Node3D
	# Also skip extra bodies (e.g. foundation under a wall)
	for extra in extra_skip:
		if extra != null and is_instance_valid(extra) and not skip_bodies.has(extra):
			skip_bodies.append(extra)
	# Also skip the editing piece and all its children
	if _editing != null and is_instance_valid(_editing):
		skip_bodies.append(_editing)
		for c in _editing.get_children():
			if c is Node3D:
				skip_bodies.append(c)
	var results: Array[Dictionary] = []
	var hits := space_state.intersect_shape(query, 8)
	for h in hits:
		var hit_body: Node3D = h.get("collider") as Node3D
		# Skip the support, its ancestors (raft, etc.), and the player
		if hit_body != null and skip_bodies.has(hit_body):
			continue
		var hit_dict: Dictionary = {}
		for key in h.keys():
			hit_dict[key] = h[key]
		results.append(hit_dict)
	return results

# Measure edge gap between two pieces along the connection direction.
# Returns the signed gap: negative = penetration, positive = gap, zero = flush.
# Uses flat support transform to match the flat solver.
func _measure_edge_gap(
	support: Node3D,
	support_socket: BuildSocket,
	new_xform: Transform3D,
	_new_piece_temp: Node3D,
	new_socket: BuildSocket,
) -> float:
	# Use flat support transform for consistent comparison
	var flat_xform: Transform3D = _get_flat_support_transform(support)
	var support_edge: Vector3 = flat_xform * support_socket.position
	var new_socket_world: Vector3 = (new_xform * new_socket.transform).origin
	var gap: float = support_edge.distance_to(new_socket_world)
	# Check if the new piece is on the correct side
	var conn_local: Vector3 = support_socket.position
	conn_local.y = 0.0
	var conn_dir: Vector3 = (flat_xform.basis * conn_local.normalized()).normalized() if conn_local.length() > 0.001 else Vector3.FORWARD
	var to_new: Vector3 = (new_xform.origin - flat_xform.origin).normalized()
	var side_check: float = to_new.dot(conn_dir)
	if side_check < 0.0:
		return -gap
	return gap

# ============================================================
# BUILD SYSTEM — GRID CELL FOUNDATION PLACEMENT
# ============================================================
# Determine which side of the support the player is aiming toward.
# Returns a Vector2i direction: (±1, 0) or (0, ±1) for edges,
# (±1, ±1) for corners, (0, 0) for center.
func _determine_aim_side(support: Node3D, aim_pos: Vector3) -> Vector2i:
	var flat_xf: Transform3D = _get_flat_support_transform(support)
	var inv_xf: Transform3D = flat_xf.affine_inverse()
	var local_aim: Vector3 = inv_xf * aim_pos
	var half_cell: float = FOUNDATION_HALF_WIDTH
	var dx: float = local_aim.x
	var dz: float = local_aim.z
	var side_x: int = 0
	var side_z: int = 0
	# Determine primary direction from local aim offset
	if dx > half_cell * 0.25:
		side_x = 1
	elif dx < -half_cell * 0.25:
		side_x = -1
	if dz > half_cell * 0.25:
		side_z = 1
	elif dz < -half_cell * 0.25:
		side_z = -1
	# If aim is near center, use camera forward projected onto build plane
	if side_x == 0 and side_z == 0:
		var cam_forward: Vector3 = -camera.global_transform.basis.z
		var local_forward: Vector3 = inv_xf.basis * cam_forward
		local_forward.y = 0.0
		if local_forward.length() > 0.01:
			local_forward = local_forward.normalized()
			side_x = int(roundf(local_forward.x))
			side_z = int(roundf(local_forward.z))
	return Vector2i(side_x, side_z)

# Check if a grid cell is structurally supported (has a supported neighbor
# connected via cardinal edge to the raft).
func _is_cell_structurally_supported(cell: Vector2i) -> bool:
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = []
	# The raft anchors the grid: the cell it occupies and every cardinal
	# neighbor is directly supported by it (this lets the FIRST Foundation
	# be placed on or against the raft itself). The raft is located from the
	# scene node — NOT _grid_occupancy, which gets overwritten when the first
	# Foundation is placed on the raft's cell.
	var raft_node: Node3D = _get_raft_node()
	if raft_node != null:
		var raft_cell: Vector2i = _world_to_grid(raft_node.global_position)
		if cell == raft_cell:
			return true
		if absi(cell.x - raft_cell.x) + absi(cell.y - raft_cell.y) == 1:
			return true
	# Start BFS from all occupied cardinal neighbors
	var cardinal: Array[Vector2i] = [
		cell + Vector2i(0, -1), cell + Vector2i(0, 1),
		cell + Vector2i(-1, 0), cell + Vector2i(1, 0),
	]
	for n in cardinal:
		if visited.has(n):
			continue
		if _grid_occupancy.has(n):
			var piece: Node3D = _grid_occupancy[n] as Node3D
			if piece != null and is_instance_valid(piece):
				if piece.name.begins_with("Raft"):
					return true
				visited[n] = true
				queue.append(n)
	# Diagonal neighbors — only count raft
	var diagonal: Array[Vector2i] = [
		cell + Vector2i(-1, -1), cell + Vector2i(1, -1),
		cell + Vector2i(-1, 1), cell + Vector2i(1, 1),
	]
	for n in diagonal:
		if _grid_occupancy.has(n):
			var piece: Node3D = _grid_occupancy[n] as Node3D
			if piece != null and is_instance_valid(piece):
				if piece.name.begins_with("Raft"):
					return true
	# BFS through connected foundations to find raft
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		var c_card: Array[Vector2i] = [
			current + Vector2i(0, -1), current + Vector2i(0, 1),
			current + Vector2i(-1, 0), current + Vector2i(1, 0),
		]
		for n in c_card:
			if visited.has(n):
				continue
			if _grid_occupancy.has(n):
				var piece: Node3D = _grid_occupancy[n] as Node3D
				if piece != null and is_instance_valid(piece):
					if piece.name.begins_with("Raft"):
						return true
					visited[n] = true
					queue.append(n)
	return false

# Count how many occupied neighbors a cell has (for scoring).
func _count_supporting_neighbors(cell: Vector2i) -> int:
	var count: int = 0
	var offsets: Array[Vector2i] = [
		Vector2i(0, -1), Vector2i(0, 1),
		Vector2i(-1, 0), Vector2i(1, 0),
	]
	for o in offsets:
		if _grid_occupancy.has(cell + o):
			count += 1
	return count

# Compute the world-space Transform3D for a Foundation at a grid cell.
# This is the SINGLE AUTHORITATIVE cell-to-position formula.
# Every Foundation must be placed using only this function.
func _compute_foundation_transform(cell: Vector2i) -> Transform3D:
	var raft: Node3D = _get_raft_node()
	var flat_xf: Transform3D = _get_flat_support_transform(raft) if raft else Transform3D()
	# Canonical grid formula: local_pos = cell * FOUNDATION_WIDTH/DEPTH
	var local_pos: Vector3 = Vector3(cell.x * FOUNDATION_WIDTH, 0.0, cell.y * FOUNDATION_DEPTH)
	var world_pos: Vector3 = flat_xf * local_pos
	var world_basis: Basis = flat_xf.basis * Basis(Vector3.UP, snappedf(build_rotation, PI / 2.0))
	return Transform3D(world_basis, world_pos)

# Find the socket on the support that faces a given candidate cell direction.
# Used by _try_build to know which socket to mark occupied.
func _find_connecting_socket(support: Node3D, candidate_cell: Vector2i) -> BuildSocket:
	var support_cell: Vector2i = _get_piece_cell(support)
	var diff: Vector2i = candidate_cell - support_cell
	var support_sockets: Array[BuildSocket] = _get_all_sockets(support)
	var best: BuildSocket = null
	var best_dot: float = -1.0
	for s in support_sockets:
		if s.socket_type != BuildSocket.SocketType.FOUNDATION_EDGE:
			continue
		var sdir: Vector3 = s.position
		sdir.y = 0.0
		if sdir.length() < 0.001:
			continue
		sdir = sdir.normalized()
		var target_dir: Vector3 = Vector3(float(diff.x), 0.0, float(diff.y)).normalized()
		var dot: float = sdir.dot(target_dir)
		if dot > best_dot:
			best_dot = dot
			best = s
	return best

# Find and verify the socket connection between support and candidate cell.
# Returns the socket position error (0 = perfect alignment).
func _verify_foundation_connection(
	support: Node3D,
	candidate_cell: Vector2i,
	solved: Transform3D,
	temp_piece: Node3D,
) -> float:
	var support_cell: Vector2i = _get_piece_cell(support)
	var diff: Vector2i = candidate_cell - support_cell
	var flat_sf: Transform3D = _get_flat_support_transform(support)
	# Find support socket facing the candidate direction
	var support_sockets: Array[BuildSocket] = _get_all_sockets(support)
	var best_support_socket: BuildSocket = null
	var best_dot: float = -1.0
	for s in support_sockets:
		if s.socket_type != BuildSocket.SocketType.FOUNDATION_EDGE:
			continue
		var sdir: Vector3 = s.position
		sdir.y = 0.0
		if sdir.length() < 0.001:
			continue
		sdir = sdir.normalized()
		var target_dir: Vector3 = Vector3(float(diff.x), 0.0, float(diff.y)).normalized()
		var dot: float = sdir.dot(target_dir)
		if dot > best_dot:
			best_dot = dot
			best_support_socket = s
	if best_support_socket == null:
		return 10.0
	_diag["target_socket_name"] = best_support_socket.name
	_diag["target_socket_pos"] = best_support_socket.global_position
	# Find reciprocal socket on new piece
	var effective_support_name: String = "Foundation"
	if support.name.begins_with("Raft"):
		effective_support_name = "Foundation"
	var reciprocal: BuildSocket = _find_reciprocal_socket(best_support_socket, temp_piece, effective_support_name)
	if reciprocal == null:
		return 10.0
	_diag["new_socket_name"] = reciprocal.name
	# Verify: ghost reciprocal socket position vs support socket position
	var ghost_sockets: Array[BuildSocket] = _get_all_sockets(temp_piece)
	for gs in ghost_sockets:
		if gs.name == reciprocal.name:
			var actual_pos: Vector3 = (solved * gs.transform).origin
			var flat_target: Vector3 = flat_sf * best_support_socket.position
			var err: float = actual_pos.distance_to(flat_target)
			_diag["actual_socket_pos"] = actual_pos
			_diag["socket_position_error"] = err
			return err
	return 10.0


# ============================================================
# ROOF PLANE TILE — foundation-style continuous roof tiling
# ============================================================
# If a roof chain exists near the crosshair, return a placement for the roof
# in the adjacent free cell at that same height (any of the 4 directions).
# Returns an EMPTY dict when no chain/cell applies (caller falls through to
# the wall-top search); otherwise a final resolved placement dict (valid or
# red-blocked) like the other roof branches.
func _resolve_roof_plane_tile(aim_pos: Vector3, _gh: Node3D) -> Dictionary:
	var raft_node: Node3D = _get_raft_node()
	if raft_node == null:
		return {}
	var bp: Node3D = raft_node.get_node_or_null("BuiltPieces")
	if bp == null:
		return {}
	var roofs: Array = []
	for child in _placement_children(bp):
		if child is Node3D and _find_piece_name(child) == "Roof":
			roofs.append(child)
	if roofs.is_empty():
		return {}
	# Choose only the active storey's chain before comparing horizontal reach.
	var anchor: Node3D = null
	var best_d := INF
	var desired_height:=_smart_roof_height(aim_pos)
	for r in roofs:
		var rp: Node3D = r as Node3D
		if absf(raft_node.to_local(rp.global_position).y-desired_height)>.35:continue
		var d := Vector2(aim_pos.x - rp.global_position.x, aim_pos.z - rp.global_position.z).length()
		if d < best_d:
			best_d = d
			anchor = rp
	if anchor == null or best_d > 6.0:
		return {}
	var plane_y: float = anchor.global_position.y
	# Follow the actual roof plane, including the raft's gentle tilt, so an
	# extension does not acquire a different local height at its outer edge.
	var anchor_flat: Transform3D = anchor.global_transform.orthonormalized()
	var inv_basis: Basis = anchor_flat.basis.inverse()
	var aim_local: Vector3 = inv_basis * (aim_pos - anchor.global_position)
	var lx := aim_local.x
	var lz := aim_local.z
	# Aiming basically over the anchor roof's own centre — the roof-to-roof /
	# wall-top branches decide that cell (stack top, RED, etc.) when hit.
	if absf(lx) < 0.55 and absf(lz) < 0.55:
		return {}
	var cell_tol: float = 1.05  # half tile (1.0) + small tolerance
	# Aim over an ALREADY roofed cell at this level -> RED, exactly like
	# foundations never extend from an occupied cell the crosshair is on.
	# (The anchor itself is covered: aim on its surface beyond the 0.55 zone.)
	for r in roofs:
		var rp: Node3D = r as Node3D
		if absf(rp.global_position.y - plane_y) > 0.6:
			continue
		var ro: Vector3 = inv_basis * (rp.global_position - anchor.global_position)
		if absf(ro.x - lx) <= cell_tol and absf(ro.z - lz) <= cell_tol:
			_diag["invalid_reason"] = "ROOF SLOT OCCUPIED"
			_diag["error_category"] = "COLLISION_ERROR"
			_diag["solved_pos"] = rp.global_position
			_diag["wall_foundation"] = rp.name
			var occ_tf := Transform3D(Basis(Vector3.UP, anchor.global_rotation.y), rp.global_position)
			return {"valid": false, "socket": null, "transform": occ_tf, "support": anchor}
	# New cell: one tile (2m) beyond the anchor along the dominant LOCAL axis,
	# at the same height — foundation-style extension in all 4 directions.
	var local_step := Vector3.ZERO
	if absf(lx) >= absf(lz):
		local_step = Vector3(2.0 if lx >= 0.0 else -2.0, 0.0, 0.0)
	else:
		local_step = Vector3(0.0, 0.0, 2.0 if lz >= 0.0 else -2.0)
	var new_center: Vector3 = anchor.global_position + (anchor_flat.basis * local_step)
	var fail_transform := Transform3D(anchor_flat.basis, new_center)
	# Target cell occupied by another roof at this level already?
	for r in roofs:
		var rp: Node3D = r as Node3D
		if absf(rp.global_position.y - plane_y) > 0.6:
			continue
		var ro: Vector3 = inv_basis * (rp.global_position - anchor.global_position)
		if absf(ro.x - local_step.x) <= cell_tol and absf(ro.z - local_step.z) <= cell_tol:
			_diag["invalid_reason"] = "ROOF SLOT OCCUPIED"
			_diag["error_category"] = "COLLISION_ERROR"
			_diag["solved_pos"] = new_center
			_diag["wall_foundation"] = anchor.name
			return {"valid": false, "socket": null, "transform": fail_transform, "support": anchor}
	# Find the anchor's side socket facing the new cell (free + compatible).
	var side_socket: BuildSocket = null
	var snode: Node3D = anchor.get_node_or_null("BuildSockets")
	if snode != null:
		var face_dir := (new_center - anchor.global_position).normalized()
		var best_side := -1.0
		for s in snode.get_children():
			if not (s is BuildSocket):
				continue
			var bs: BuildSocket = s as BuildSocket
			if bs.is_occupied or not bs.is_compatible("Roof"):
				continue
			if bs.name != "Socket_North" and bs.name != "Socket_South" \
				and bs.name != "Socket_East" and bs.name != "Socket_West":
				continue
			var ws: Vector3 = anchor_flat * bs.position
			var dot := Vector3(ws.x - anchor.global_position.x, 0.0, ws.z - anchor.global_position.z).normalized().dot(face_dir)
			if dot > best_side:
				best_side = dot
				side_socket = bs
	if side_socket == null:
		return {}
	var new_piece_idx_r: int = BUILD_RECIPE_NAMES.find("Roof")
	var temp_r: Node3D = _solver_template(build_pieces[new_piece_idx_r])
	var recip_r: BuildSocket = _find_reciprocal_socket(side_socket, temp_r, "Roof")
	var solved_r := Transform3D()
	if recip_r != null:
		var roof_basis:=anchor_flat.basis*Basis(Vector3.UP,build_rotation)
		solved_r = Transform3D(roof_basis,anchor_flat*side_socket.position-roof_basis*recip_r.position)
	else:
		solved_r = Transform3D(anchor_flat.basis, new_center)
	# temp_r belongs to the reusable solver cache.
	_diag["solved_pos"] = solved_r.origin
	_diag["wall_foundation"] = anchor.name
	_diag["target_socket_name"] = side_socket.name
	_diag["roof_plane_tile"] = true
	# Physics overlap sanity: ignore build bodies and the edge-touching anchor;
	# anything else genuinely inside the cell makes this RED.
	var shape_r: Shape3D = _get_validation_shape(build_pieces[new_piece_idx_r])
	var overlap_r := _check_overlap(shape_r, solved_r, anchor)
	var bad_hit := false
	for hit in overlap_r:
		var hb: Node3D = hit.get("collider") as Node3D
		if hb == null or not is_instance_valid(hb):
			continue
		var is_build := false
		var wn: Node = hb
		while wn != null:
			if wn.is_in_group("build_surface"):
				is_build = true
				break
			wn = wn.get_parent()
		if is_build:
			# Only other roofs matter — and only if they truly overlap (the
			# anchor and neighbours only touch edge-to-edge at 2m).
			if _find_piece_name(hb) == "Roof":
				var od := Vector2(solved_r.origin.x - hb.global_position.x, solved_r.origin.z - hb.global_position.z).length()
				if od < 1.5:
					bad_hit = true
					break
			continue
		bad_hit = true
		break
	if bad_hit:
		_diag["invalid_reason"] = "ROOF SLOT OCCUPIED"
		_diag["error_category"] = "COLLISION_ERROR"
		return {"valid": false, "socket": side_socket, "transform": solved_r, "support": anchor}
	_diag["final"] = "VALID"
	return {"valid": true, "socket": side_socket, "transform": solved_r, "support": anchor}


func _resolve_wall_torch(mount_kind: String="WallTorch") -> Dictionary:
	var invalid := {"valid":false, "socket":null, "reason":"AIM AT A WALL, WINDOW SILL OR DOOR FRAME"}
	if not aim_valid or aim_collider == null or not is_instance_valid(aim_collider): return invalid
	var wall := aim_collider as Node3D
	# A closed door leaf belongs to its frame; mount on the frame post beside it.
	if wall.name == "LeafBody" and wall.get_parent() != null and wall.get_parent().get_parent() is Node3D:
		wall = wall.get_parent().get_parent() as Node3D
	var kind := _find_piece_name(wall)
	if kind not in ["Wall","Window","Door","ModernWall"]: return invalid
	if global_position.distance_to(aim_point) > WALL_MOUNT_REACH: return {"valid":false, "socket":null, "reason":"MOVE CLOSER TO THE WALL"}
	var local := wall.to_local(aim_point)
	var side := 1.0 if wall.global_basis.z.dot(aim_normal) >= 0.0 else -1.0
	if kind == "Door" and wall != aim_collider:
		side = 1.0 if wall.global_basis.z.dot(global_position-wall.global_position) >= 0.0 else -1.0
	if absf(aim_normal.y) > 0.45 and wall == aim_collider: return {"valid":false, "socket":null, "reason":"AIM AT THE SIDE OF THE WALL"}
	# Window openings are empty: mount only on its solid lower timber.
	if kind == "Window" and local.y > -0.25: return {"valid":false, "socket":null, "reason":"AIM BELOW THE WINDOW OPENING"}
	# Offset clear of rounded timber, clamp away from corners and the ceiling.
	local = Vector3(clampf(local.x,-0.78,0.78),clampf(local.y,-0.65,0.45),side*0.31)
	if kind == "Door":
		local.x = 0.85*(1.0 if local.x >= 0.0 else -1.0)
		local.z = side*0.21
	if wall.name.begins_with("HalfWall"): local.y = clampf(local.y,-0.32,0.01)
	var pos := wall.to_global(local)
	var normal := wall.global_basis.z.normalized()*side
	var up := wall.global_basis.y.normalized()
	var orientation := Basis(up.cross(normal).normalized(),up,normal)
	var raft := _get_raft_node()
	if raft == null: return invalid
	var land_home := get_node("LandBuilder").owner_of(wall) as Node3D
	var container: Node = raft.get_node_or_null("BuiltPieces") if land_home == null else land_home.pieces
	if container != null:
		var count := 0
		for mounted in _placement_children(container):
			if _find_piece_name(mounted as Node3D) not in ["WallTorch","ElectricLamp"]: continue
			count += 1
			if (mounted as Node3D).global_position.distance_to(pos) < 0.65: return {"valid":false, "socket":null, "reason":"TOO CLOSE TO ANOTHER LIGHT"}
		if count >= 16: return {"valid":false, "socket":null, "reason":"16 WALL LIGHTS ARE ENOUGH HERE"}
	var sphere := SphereShape3D.new()
	sphere.radius = 0.075
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = pos+up*0.46
	query.collision_mask = 1
	query.exclude = [get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return {"valid":false, "socket":null, "reason":"NO ROOM FOR THE FLAME HERE"}
	if mount_kind=="ElectricLamp":orientation=orientation.rotated(up,PI)
	return {"valid":true,"socket":null,"transform":Transform3D(orientation,pos),"support":wall}

func mount_held_torch(locked: Dictionary={}) -> bool:
	var selected:=active_item
	var progress := get_node("SurvivalProgression")
	if selected not in ["Torch","Burning Torch"] or not Inventory.has(selected,1):return false
	var raft := _get_raft_node()
	if not is_instance_valid(raft):return false
	var placement: Dictionary = _resolve_wall_torch() if locked.is_empty() else locked.duplicate()
	if not bool(placement.get("valid",false)): return false
	if not locked.is_empty():
		var wall:=locked.get("support") as Node3D
		if not is_instance_valid(wall) or not wall.is_inside_tree() or wall.is_queued_for_deletion(): return false
		placement.transform=wall.global_transform*(locked.local_transform as Transform3D)
		var spot: Vector3=placement.transform.origin
		if global_position.distance_to(spot)>WALL_MOUNT_REACH+.4: return false
		var sphere:=SphereShape3D.new();sphere.radius=.075
		var query:=PhysicsShapeQueryParameters3D.new();query.shape=sphere;query.collision_mask=1;query.exclude=[get_rid()]
		query.transform.origin=spot+wall.global_basis.y.normalized()*.46
		if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return false
		var existing:=raft.get_node_or_null("BuiltPieces")
		if existing!=null:
			for mounted in _placement_children(existing):
				if _find_piece_name(mounted as Node3D) in ["WallTorch","ElectricLamp"] and mounted.global_position.distance_to(spot)<.65: return false
	var container := raft.get_node_or_null("BuiltPieces")
	if container == null:
		container = Node3D.new()
		container.name = "BuiltPieces"
		raft.add_child(container)
	var torch := build_pieces[BUILD_RECIPE_NAMES.find("WallTorch")].instantiate() as Node3D
	torch.name = "WallTorch_%d" % torch.get_instance_id()
	torch.transform = raft.global_transform.affine_inverse() * (placement.transform as Transform3D)
	var was_lit: bool=progress.is_held_lit()
	torch.set("fuel",float(progress.get("torch_fuel")) if was_lit else 0.0)
	torch.set("end_time",float(progress.get("torch_end_time")) if was_lit else 0.0)
	torch.set("burning",was_lit)
	var costs: Dictionary={selected:1}
	var next_item:="Burning Torch" if was_lit else "Torch"
	var remaining_lit:=Inventory.total("Burning Torch")-(1 if selected=="Burning Torch" else 0)
	var remaining_unlit:=Inventory.total("Torch")-(1 if selected=="Torch" else 0)
	var relay:=was_lit and remaining_lit<=0 and remaining_unlit>0
	if relay:costs["Torch"]=int(costs.get("Torch",0))+1
	if not Inventory.try_exchange(costs,{"Burning Torch":1} if relay else {}):
		torch.free()
		return false
	if not Inventory.has("Burning Torch",1):
		progress.set("torch_fuel",0.0)
		progress.set("torch_end_time",0.0)
		progress.set("legacy_torch",false)
	if was_lit:progress.set("legacy_torch",false)
	container.add_child(torch)
	if Inventory.has(next_item,1):get_node("SurvivalServices").equip_owned(next_item)
	else:select_hotbar_slot(active_slot_index)
	_hud_toast("TORCH MOUNTED · USE TO TAKE · STONES TO LIGHT / PUT OUT")
	_queue_save()
	return true

var _placement_ray_override: Dictionary = {}

func _placement_ray_origin() -> Vector3:
	return _placement_ray_override.get("origin",camera.global_position)

func _placement_ray_direction() -> Vector3:
	return _placement_ray_override.get("direction",-camera.global_basis.z)

func _resolve_placement(piece_name: String, _hit_point: Vector3) -> Dictionary:
	var on_land: Dictionary=get_node("LandBuilder").resolve(piece_name)
	if not on_land.is_empty():
		_diag={"piece":piece_name,"invalid_reason":str(on_land.get("reason",""))}
		return on_land
	if piece_name=="FishingNet":return _resolve_fishing_net()
	if piece_name=="ElectricLamp" and aim_valid and is_instance_valid(aim_collider) and _find_piece_name(aim_collider) in ["Wall","Window"]:
		return _resolve_wall_torch("ElectricLamp")
	if piece_name == "WallTorch":
		return _resolve_wall_torch()
	if piece_name in ["PlanterPot","PlanterBox","TreePot"]:
		# Pots use the actual top hit. Never project an ocean/land hit onto
		# a nearby foundation, or clamp an unsupported pot back onto its edge.
		_diag = {}
		if not aim_point.is_finite():return {"valid":false}
		var planter_support: Node3D = _find_support_piece(aim_collider) if aim_valid and is_instance_valid(aim_collider) else null
		if planter_support == null or not _is_structurally_supported(planter_support):
			_diag["invalid_reason"] = "PLACE ON TOP OF A FOUNDATION OR ROOF"
			return {"valid":false,"transform":Transform3D(Basis(Vector3.UP,build_rotation),aim_point+Vector3.UP*0.25)}
		return _resolve_deck_prop(piece_name,planter_support,aim_point)
	if piece_name == "HalfWall":
		var half := _resolve_placement("Wall", _hit_point)
		if half.has("transform"):
			var half_transform: Transform3D = half.transform
			half_transform.origin.y -= 0.625
			half.transform = half_transform
		return half
	_diag = {}
	_diag["piece"] = piece_name
	if not aim_point.is_finite():
		return {"valid": false}
	if piece_name == "Roof" and _get_raft_node() != null:
		var roof_aim := aim_point
		if not aim_valid or _find_support_piece(aim_collider)==null:
			var roof_ray := _placement_ray_direction()
			var roof_eye := _placement_ray_origin()
			if absf(roof_ray.y)>0.001:
				var roof_plane := _get_raft_node().to_global(Vector3(0,_smart_roof_height(roof_aim),0)).y
				var roof_t := (roof_plane-roof_eye.y)/roof_ray.y
				if roof_t>0.0 and roof_t<AIM_DISTANCE: roof_aim=roof_eye+roof_ray*roof_t
		var room := _resolve_smart_roof(roof_aim)
		if not room.is_empty(): return room


	# Shared variables declared before branches to avoid CONFUSABLE_LOCAL_DECLARATION
	var solved: Transform3D = Transform3D()
	var new_piece_idx: int = BUILD_RECIPE_NAMES.find(piece_name)
	var shape: Shape3D = _get_validation_shape(build_pieces[new_piece_idx]) if new_piece_idx >= 0 else null
	var overlap_hits: Array[Dictionary] = []

	# Step 1: Aim — with build plane fallback for empty gaps
	var effective_aim_point: Vector3 = aim_point
	var effective_aim_normal: Vector3 = aim_normal
	var effective_collider: Node3D = aim_collider
	var foundation_projection_valid := false
	# For Foundation: use structural build plane for targeting.
	# For Wall: use ACTUAL ray hit — the player's crosshair determines which edge.
	if piece_name == "Foundation":
		var deck_y_bp: float = _get_structural_deck_y()
		var ray_o: Vector3 = _placement_ray_origin()
		var ray_d: Vector3 = _placement_ray_direction()
		if absf(ray_d.y) > 0.001:
			var t_bp: float = (deck_y_bp - ray_o.y) / ray_d.y
			if t_bp > 0.0 and t_bp < AIM_DISTANCE:
				effective_aim_point = ray_o + ray_d * t_bp
				effective_aim_normal = Vector3.UP
				foundation_projection_valid=true
	# Fallback: when ray misses OR hits a non-building object.
	# The crosshair determines the target — NOT nearest Foundation.
	# 1. Intersect the structural build plane to get exact aim position.
	# 2. Convert to grid cell.
	# 3. Look up the Foundation at that cell (or adjacent).
	var _hit_is_build: bool = aim_valid and aim_collider != null \
		and _find_support_piece(aim_collider) != null
	if not _hit_is_build:
		var raft: Node3D = _get_raft_node()
		if raft != null and (build_mode or _editing != null):
			var deck_y: float = _get_structural_deck_y()
			var ray_origin: Vector3 = _placement_ray_origin()
			var ray_dir: Vector3 = _placement_ray_direction()
			# Calculate build plane intersection (works even for horizontal camera)
			var _bp_t: float = -1.0
			if absf(ray_dir.y) > 0.001:
				_bp_t = (deck_y - ray_origin.y) / ray_dir.y
			else:
				# Horizontal camera: project 10m forward onto build plane
				_bp_t = 10.0
			if _bp_t > 0.0 and _bp_t < AIM_DISTANCE:
				effective_aim_point = ray_origin + ray_dir * _bp_t
				effective_aim_normal = Vector3.UP
				# Direct grid cell lookup — check aim cell + all neighbors
				var _aim_cell_fb: Vector2i = _world_to_grid(effective_aim_point)
				var _fb_foundation: Node3D = null
				var _fb_offsets: Array[Vector2i] = [
					Vector2i(0,0), Vector2i(1,0), Vector2i(-1,0),
					Vector2i(0,1), Vector2i(0,-1),
					Vector2i(1,1), Vector2i(1,-1),
					Vector2i(-1,1), Vector2i(-1,-1),
				]
				for _off in _fb_offsets:
					var _cc: Vector2i = _aim_cell_fb + _off
					if _grid_occupancy.has(_cc):
						var _occ: Node3D = _grid_occupancy[_cc] as Node3D
						if _occ != null and is_instance_valid(_occ):
							var _fb_pn: String = _find_piece_name(_occ)
							if _fb_pn == "Foundation" or _fb_pn == "Raft":
								_fb_foundation = _occ
								break
				if _fb_foundation != null:
					effective_collider = _fb_foundation
					aim_valid = true
					aim_point = effective_aim_point
					aim_normal = effective_aim_normal
					aim_collider = _fb_foundation
					aim_distance = _bp_t
					# else: no Foundation under crosshair — stay invalid (RED)
	if piece_name == "Foundation":
		# Select the actual connected deck neighbour for the projected cell,
		# even if the sight ray hits a stair, wall, debris or empty water.
		var target_cell := _world_to_grid(effective_aim_point)
		for offset: Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
			var deck: Node3D = _grid_occupancy.get(target_cell+offset) as Node3D
			if is_instance_valid(deck) and deck!=_editing and _find_piece_name(deck) in ["Raft","Foundation"]:
				effective_collider=deck
				break
	if ((not aim_valid and not foundation_projection_valid) or effective_collider == null) and piece_name != "Wall" \
		and piece_name != "Roof" and piece_name != "Door" and piece_name != "Window":
		# Walls, Roofs, Doors and Windows handle the aim-less case themselves
		# (deck-plane projection + auto-snap), so they must not bail out here.
		_diag["has_aim"] = false
		_diag["invalid_reason"] = "NO AIM"
		_diag["error_category"] = "AIM_ERROR"
		return {"valid": false}
	_diag["has_aim"] = true
	_diag["aim_pos"] = effective_aim_point
	_diag["aim_norm"] = effective_aim_normal
	if effective_collider != null:
		_diag["aim_collider_name"] = effective_collider.name
	else:
		_diag["aim_collider_name"] = "NONE"

	# Step 2: Support
	# Wall and Roof resolve their own support in their specific sections below.
	# For them, skip the generic support check and let them handle it.
	var support: Node3D = _find_support_piece(effective_collider)
	if support == null and piece_name != "Wall" and piece_name != "Roof" \
		and piece_name != "Door" and piece_name != "Window":
		_diag["invalid_reason"] = "INVALID SUPPORT"
		_diag["error_category"] = "SUPPORT_ERROR"
		return {"valid": false}
	if support != null:
		_diag["support_name"] = support.name
	else:
		_diag["support_name"] = "PENDING"

	# Step 3: Structural support (skip for Wall/Roof/Door/Window — they check
	# their own support in their placement sections below)
	if support != null and piece_name != "Wall" and piece_name != "Roof" \
		and piece_name != "Door" and piece_name != "Window":
		var supported: bool = _is_structurally_supported(support)
		_diag["support_valid"] = supported
		_diag["support_path"] = _get_support_path(support)
		if not supported:
			_diag["invalid_reason"] = "NO STRUCTURAL SUPPORT"
			_diag["error_category"] = "SUPPORT_ERROR"
			return {"valid": false}

	# ============================================================
	# FOUNDATION: Grid-cell-driven placement
	# ============================================================
	if piece_name == "Foundation":
		var found_idx: int = BUILD_RECIPE_NAMES.find("Foundation")
		var found_scene: PackedScene = build_pieces[found_idx]

		# Step 4a: Get support grid cell
		var support_cell: Vector2i = _get_piece_cell(support)
		_diag["support_cell"] = support_cell

		# Step 4b: Determine which side the player is aiming toward
		var aim_side: Vector2i = _determine_aim_side(support, effective_aim_point)
		_diag["aim_side"] = aim_side
		var debug_key: String = "%s_%s_%s_%s" % [support.name, str(support_cell), str(aim_side), piece_name]
		if debug_building and debug_key != _last_debug_key:
			_last_debug_key = debug_key
			print("[FOUNDATION] Support=%s cell=%s aim_side=%s" % [support.name, str(support_cell), str(aim_side)])

		# Step 4c: Generate candidate cells
		# Priority 1: The cell that the aim point directly maps to (gap filling)
		# Priority 2: Support's neighbor cells (edge expansion)
		var candidates: Array[Vector2i] = []
		# Direct aim cell — this is the cell the player is pointing at
		var aim_cell: Vector2i = _world_to_grid(effective_aim_point)
		var exact_target := _compute_foundation_transform(aim_cell)
		var target_offset := exact_target.affine_inverse()*effective_aim_point
		if _grid_is_blocked(aim_cell) and maxf(absf(target_offset.x),absf(target_offset.z)) < 0.78:
			_diag["invalid_reason"] = "FOUNDATION CELL OCCUPIED · AIM AT AN EDGE OR GAP"
			return {"valid":false,"transform":exact_target}
		if not candidates.has(aim_cell):
			candidates.append(aim_cell)
		# Aim side neighbor of the direct aim cell (in case aim hits edge)
		if aim_side != Vector2i.ZERO:
			var aim_side_cell: Vector2i = aim_cell + aim_side
			if not candidates.has(aim_side_cell):
				candidates.append(aim_side_cell)
		# Support's neighbor cells (edge expansion) — always generate,
		# dedup handles overlap with aim_cell.
		if aim_side != Vector2i.ZERO:
			var support_aim: Vector2i = support_cell + aim_side
			if not candidates.has(support_aim):
				candidates.append(support_aim)
		for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c: Vector2i = support_cell + offset
			if not candidates.has(c):
				candidates.append(c)
		for offset in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var c: Vector2i = support_cell + offset
			if not candidates.has(c):
				candidates.append(c)
		# Also check neighbors of ALL occupied cells (for gap filling between foundations)
		for occ_cell in _grid_occupancy:
			for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var c: Vector2i = Vector2i(occ_cell) + offset
				if not candidates.has(c):
					candidates.append(c)

		# Step 4d: Score and pick best candidate
		var best_cell: Vector2i = Vector2i(999999, 999999)
		var best_score: float = -1.0e10
		if debug_building and debug_key != _last_debug_key:
			print("=== FOUNDATION CANDIDATES (support=%s cell=%s) ===" % [str(_diag.get("support_name", "?")), str(support_cell)])
		for c in candidates:
			if _grid_is_blocked(c):
				if debug_building and debug_key != _last_debug_key:
					print("  [%s] REJECTED: OCCUPIED" % str(c))
				continue
			if not _is_cell_structurally_supported(c):
				if debug_building and debug_key != _last_debug_key:
					print("  [%s] REJECTED: NO SUPPORT" % str(c))
				continue
			var world_pos: Vector3 = _grid_to_world(c)
			var dist: float = effective_aim_point.distance_to(world_pos)
			if dist > 6.0:
				if debug_building and debug_key != _last_debug_key:
					print("  [%s] REJECTED: TOO FAR (%.1fm)" % [str(c), dist])
				continue
			var score: float = -dist
			# Priority: exact aim cell gets highest score to prevent preview jumping
			if c == aim_cell:
				score += 100.0
			# Bonus for aimed direction
			if c == support_cell + aim_side:
				score += 5.0
			# Bonus for more supporting neighbors
			var neighbor_count: int = _count_supporting_neighbors(c)
			score += float(neighbor_count) * 2.0
			# Penalty for diagonal-only support
			var is_diagonal: bool = (c.x != support_cell.x and c.y != support_cell.y)
			if is_diagonal and neighbor_count == 0:
				score -= 3.0
			if debug_building and debug_key != _last_debug_key:
				print("  [%s] dist=%.1f neighbors=%d score=%.1f" % [str(c), dist, neighbor_count, score])
			if score > best_score:
				best_score = score
				best_cell = c

		if debug_building and debug_key != _last_debug_key:
			print("  Selected: %s" % str(best_cell))

		if best_cell == Vector2i(999999, 999999):
			_diag["invalid_reason"] = "NO VALID NEIGHBOR CELL"
			_diag["error_category"] = "GRID_ERROR"
			return {"valid": false}

		_diag["target_cell"] = best_cell

		# Step 4e: Compute transform from grid cell
		var found_solved: Transform3D = _compute_foundation_transform(best_cell)
		_diag["solved_pos"] = found_solved.origin

		# Step 4f: Apply to ghost
		if ghost != null and _editing == null:
			ghost.global_transform = found_solved
			ghost.visible = true

		# Step 4f1: Size validation — collision and mesh must match canonical tile
		if ghost != null and _editing == null:
			var col_check: CollisionShape3D = ghost.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if col_check != null and col_check.shape != null and col_check.shape is BoxShape3D:
				var box: BoxShape3D = col_check.shape as BoxShape3D
				_diag["collision_size"] = box.size
				var sz_err_x: float = absf(box.size.x - FOUNDATION_WIDTH)
				var sz_err_z: float = absf(box.size.z - FOUNDATION_DEPTH)
				var sz_err_y: float = absf(box.size.y - FOUNDATION_THICKNESS)
				if sz_err_x > 0.01 or sz_err_z > 0.01 or sz_err_y > 0.01:
					_diag["final"] = "INVALID"
					_diag["invalid_reason"] = "FOUNDATION SIZE MISMATCH: coll=(%.2f,%.2f,%.2f) expected=(%.2f,%.2f,%.2f)" % [box.size.x, box.size.y, box.size.z, FOUNDATION_WIDTH, FOUNDATION_THICKNESS, FOUNDATION_DEPTH]
					_diag["error_category"] = "SIZE_ERROR"
					return {"valid": false}
			# Also verify mesh AABB matches canonical tile
			# The original structural mesh defines grid dimensions. Decorative
			# beveled boards may be thinner and must not change physical validity.
			var proxy_mesh := ghost.get_node_or_null("MeshInstance3D")
			var stack_check: Array[Node] = []
			if proxy_mesh != null: stack_check.append(proxy_mesh)
			else: stack_check.assign(ghost.get_children())
			while not stack_check.is_empty():
				var cn: Node = stack_check.pop_back()
				if cn is MeshInstance3D:
					var aabb: AABB = (cn as MeshInstance3D).get_aabb()
					_diag["mesh_size"] = aabb.size
					var msz_x: float = absf(aabb.size.x - FOUNDATION_WIDTH)
					var msz_z: float = absf(aabb.size.z - FOUNDATION_DEPTH)
					var msz_y: float = absf(aabb.size.y - FOUNDATION_THICKNESS)
					if msz_x > 0.01 or msz_z > 0.01 or msz_y > 0.01:
						_diag["final"] = "INVALID"
						_diag["invalid_reason"] = "FOUNDATION MESH SIZE MISMATCH: mesh=(%.2f,%.2f,%.2f) expected=(%.2f,%.2f,%.2f)" % [aabb.size.x, aabb.size.y, aabb.size.z, FOUNDATION_WIDTH, FOUNDATION_THICKNESS, FOUNDATION_DEPTH]
						_diag["error_category"] = "SIZE_ERROR"
						return {"valid": false}
					break  # only check first MeshInstance3D
				for cc in cn.get_children():
					stack_check.append(cc)

		# Step 4f2: Height validation — canonical deck height is the single source of truth
		var structural_deck_y: float = _get_structural_deck_y()
		var foundation_top_y: float = found_solved.origin.y + FOUNDATION_HALF_HEIGHT
		var height_error: float = absf(foundation_top_y - structural_deck_y)
		_diag["foundation_top_y"] = foundation_top_y
		_diag["raft_deck_y"] = structural_deck_y
		_diag["height_error"] = height_error
		if height_error > 0.01:
			_diag["invalid_reason"] = "HEIGHT MISMATCH: %.3fm" % height_error
			_diag["error_category"] = "HEIGHT_ERROR"
			return {"valid": false}

		# Step 4g: Verify socket connection
		var found_piece_temp: Node3D = _solver_template(found_scene)
		var socket_err: float = _verify_foundation_connection(support, best_cell, found_solved, found_piece_temp)
		# found_piece_temp belongs to the reusable solver cache.
		_diag["socket_position_valid"] = socket_err <= 0.1

		# Step 4h: Overlap check
		var found_shape: Shape3D = _get_validation_shape(found_scene)
		var found_overlap: Array[Dictionary] = []
		for hit in _check_overlap(found_shape, found_solved, support):
			var obstacle := _find_support_piece(hit.get("collider") as Node3D)
			# The thin deck is allowed beneath a flight. Its upper face must stay
			# below the stair foot, so this cannot hide a deck through the ramp.
			if obstacle != null and _find_piece_name(obstacle) == "Stairs":
				var top := obstacle.to_local(found_solved * Vector3(0,FOUNDATION_HALF_HEIGHT,0))
				if top.y <= -0.075: continue
			found_overlap.append(hit)
		_diag["overlap_valid"] = found_overlap.size() == 0
		_diag["overlap_count"] = found_overlap.size()
		if found_overlap.size() > 0:
			var hit_obj: PhysicsBody3D = found_overlap[0].get("collider") as PhysicsBody3D
			if hit_obj != null and is_instance_valid(hit_obj):
				_diag["overlap_object"] = hit_obj.name
			else:
				_diag["overlap_object"] = "?"
			_diag["invalid_reason"] = "OVERLAP: " + str(_diag.get("overlap_object", "?"))
			_diag["error_category"] = "COLLISION_ERROR"
			return {"valid": false}

		# All checks passed
		_diag["final"] = "VALID"
		# Hard validation: ghost cell must match candidate cell
		var ghost_grid_cell: Vector2i = _world_to_grid(found_solved.origin)
		_diag["ghost_grid_cell"] = ghost_grid_cell
		_diag["cell_match"] = ghost_grid_cell == best_cell
		if ghost_grid_cell != best_cell:
			_diag["final"] = "INVALID"
			_diag["invalid_reason"] = "GHOST CELL MISMATCH: ghost=%s candidate=%s" % [str(ghost_grid_cell), str(best_cell)]
			_diag["error_category"] = "GRID_ERROR"
			return {"valid": false}
		# Hard validation: ghost must be horizontal (not vertical)
		var ghost_x_rot: float = found_solved.basis.get_euler().x
		var ghost_z_rot: float = found_solved.basis.get_euler().z
		_diag["ghost_rot_x"] = rad_to_deg(ghost_x_rot)
		_diag["ghost_rot_z"] = rad_to_deg(ghost_z_rot)
		if absf(ghost_x_rot) > 0.1 or absf(ghost_z_rot) > 0.1:
			_diag["final"] = "INVALID"
			_diag["invalid_reason"] = "FOUNDATION ROTATION INVALID: X=%.1f Z=%.1f" % [rad_to_deg(ghost_x_rot), rad_to_deg(ghost_z_rot)]
			_diag["error_category"] = "ROTATION_ERROR"
			return {"valid": false}
		# Hard validation: Foundation footprint must not overlap any occupied cell.
		# Use the RAFT transform (not support) for consistent grid mapping.
		# Shrink corners slightly to avoid false positives at exact cell boundaries.
		# A 2m Foundation at a 2m cell fills exactly that cell; edge contact with
		# neighbors is valid (touching ≠ overlap).
		var raft_ft: Node3D = _get_raft_node()
		var flat_xf: Transform3D = _get_flat_support_transform(raft_ft) if raft_ft else Transform3D()
		var inv_xf: Transform3D = flat_xf.affine_inverse()
		var half_ext: float = FOUNDATION_HALF_WIDTH
		var grid_eps: float = 0.0001
		var footprint_corners: Array[Vector2i] = []
		var corner_offsets: Array[Vector2] = [
			Vector2(-half_ext + grid_eps, -half_ext + grid_eps),
			Vector2(half_ext - grid_eps, -half_ext + grid_eps),
			Vector2(half_ext - grid_eps, half_ext - grid_eps),
			Vector2(-half_ext + grid_eps, half_ext - grid_eps),
		]
		for co in corner_offsets:
			var world_c: Vector3 = found_solved * Vector3(co.x, 0.0, co.y)
			var local_c: Vector3 = inv_xf * world_c
			var fc: Vector2i = Vector2i(int(roundf(local_c.x / FOUNDATION_WIDTH)), int(roundf(local_c.z / FOUNDATION_DEPTH)))
			if not footprint_corners.has(fc):
				footprint_corners.append(fc)
		_diag["footprint_cells"] = footprint_corners
		var footprint_valid: bool = true
		var overlap_cell: Vector2i = Vector2i.ZERO
		for fc in footprint_corners:
			if fc != best_cell:
				# Footprint extends outside target cell — check if it overlaps an occupied cell
				if _grid_occupancy.has(fc):
					footprint_valid = false
					overlap_cell = fc
					break
		_diag["footprint_valid"] = footprint_valid
		if not footprint_valid:
			_diag["final"] = "INVALID"
			_diag["invalid_reason"] = "FOOTPRINT OVERLAP: cell %s occupied" % str(overlap_cell)
			_diag["error_category"] = "FOOTPRINT_ERROR"
			return {"valid": false}
		if debug_building and ghost != null:
			var mesh_aabb: AABB = AABB()
			var collision_aabb: AABB = AABB()
			var mesh_off: Vector3 = Vector3.ZERO
			# Recursively find MeshInstance3D (may be under MeshPivot)
			var stack: Array[Node] = ghost.get_children()
			while not stack.is_empty():
				var cn: Node = stack.pop_back()
				if cn is MeshInstance3D:
					mesh_aabb = (cn as MeshInstance3D).get_aabb()
					mesh_off = cn.position
				if cn is CollisionShape3D:
					var dbg_col: CollisionShape3D = cn as CollisionShape3D
					if dbg_col.shape is BoxShape3D:
						var box: BoxShape3D = dbg_col.shape as BoxShape3D
						collision_aabb = AABB(-box.size * 0.5, box.size)
						mesh_off = cn.position
				for cc in cn.get_children():
					stack.append(cc)
			_diag["mesh_offset"] = mesh_off
			_diag["mesh_aabb_min"] = ghost.global_transform * mesh_aabb.position
			_diag["mesh_aabb_max"] = ghost.global_transform * (mesh_aabb.position + mesh_aabb.size)
			_diag["collision_size"] = collision_aabb.size
			_diag["ghost_global_pos"] = ghost.global_position
			_diag["ghost_grid_cell"] = ghost_grid_cell
		if debug_building and debug_key != _last_debug_key:
			print("=== FOUNDATION GRID BUILD ===")
			print("  Support: %s cell %s" % [str(_diag.get("support_name", "?")), str(_diag.get("support_cell", Vector2i.ZERO))])
			print("  Target cell: %s" % str(_diag.get("target_cell", Vector2i.ZERO)))
			print("  Solved pos: %s" % str(_diag.get("solved_pos", Vector3.ZERO)))
			print("  Socket err: %s" % str(_diag.get("socket_position_error", -1.0)))
			print("  Overlap: %s" % str(_diag.get("overlap_valid", true)))
			print("  Footprint: %s cells=%s" % [str(_diag.get("footprint_valid", true)), str(_diag.get("footprint_cells", []))])
			print("  Ghost cell: %s match=%s" % [str(_diag.get("ghost_grid_cell", Vector2i.ZERO)), str(_diag.get("cell_match", false))])
			print("  Height: raft=%.3f found=%.3f err=%.3fm" % [_diag.get("raft_deck_y", 0.0), _diag.get("foundation_top_y", 0.0), _diag.get("height_error", 0.0)])
			print("============================")
		# Footprint sampling for the build overlay (visual only — foundation
		# validity itself is decided by the grid/occupancy checks above).
		_validate_foundation_footprint(found_solved)
		# Grid support determines validity; a socket is optional connection metadata.
		var connect_socket: BuildSocket = _find_connecting_socket(support, best_cell)
		return {"valid": true, "socket": connect_socket, "transform": found_solved, "cell": best_cell, "support": support}

	# ============================================================
	# WALL: The ghost follows the crosshair EVERYWHERE.
	#   - Aiming at a Foundation/Raft surface -> edge snapping, wall slides along the edge.
	#   - Aiming at a Wall/Door/Window       -> socket placement (wall-to-wall).
	#   - Aiming at open water / no surface  -> RED ghost at the crosshair (deck height).
	# ============================================================
	# Door and Window are wall-sized pieces with wall sockets — they share the
	# Wall solver so they join walls flush (collision touch = join, overlap =
	# red) instead of embedding into a wall's Socket_Middle.
	if piece_name == "Wall" or piece_name == "Door" or piece_name == "Window":
		# ==== Aim: when the ray misses or hits a non-build object, project the
		# crosshair onto the structural deck plane so the ghost follows the aim
		# point instead of jumping to the raft. ====
		var wall_aim: Vector3 = aim_point
		var wall_aim_normal: Vector3 = aim_normal
		var _hit_is_build_wall: bool = aim_valid and aim_collider != null \
			and _find_support_piece(aim_collider) != null
		if not _hit_is_build_wall:
			var _deck_y_wall: float = _get_structural_deck_y()
			var _ro_wall: Vector3 = _placement_ray_origin()
			var _rd_wall: Vector3 = _placement_ray_direction()
			var _bp_t_wall: float = -1.0
			if absf(_rd_wall.y) > 0.001:
				_bp_t_wall = (_deck_y_wall - _ro_wall.y) / _rd_wall.y
			else:
				_bp_t_wall = 10.0
			# Clamp: aiming up at the sky (t < 0) or far off the deck plane should
			# NOT send the ghost to the horizon — keep the aim near the structure
			# so the vertical drop can find the surface under the crosshair.
			if _bp_t_wall <= 0.0 or _bp_t_wall >= AIM_DISTANCE:
				_bp_t_wall = 10.0
			wall_aim = _ro_wall + _rd_wall * _bp_t_wall
			wall_aim_normal = Vector3.UP

		var wall_foundation: Node3D = null
		# P1: raycast hit — what the crosshair actually points at. A Roof counts
		# as a wall host ONLY when aimed at its top face (standing on it) — a
		# roof seen from below is a ceiling, not a floor to build on.
		if support != null:
			var _sn: String = _find_piece_name(support)
			if _sn == "Foundation" or _sn == "Raft" or _sn == "Wall" \
				or _sn == "Door" or _sn == "Window" or _is_roof_top_aim(support, wall_aim):
				wall_foundation = support
		# P2a: vertical drop at the (projected) aim — whatever build surface sits
		# directly under the crosshair becomes the support. This covers grazing
		# angles where the main aim ray passes just over the far edge of the deck.
		if wall_foundation == null:
			var _drop_deck_y: float = _get_structural_deck_y()
			var _drop_q := PhysicsRayQueryParameters3D.create(
				Vector3(wall_aim.x, _drop_deck_y + 4.0, wall_aim.z),
				Vector3(wall_aim.x, _drop_deck_y - 4.0, wall_aim.z))
			_drop_q.collision_mask = 1
			var _drop_hit := get_world_3d().direct_space_state.intersect_ray(_drop_q)
			if _drop_hit:
				var _drop_piece: Node3D = _find_support_piece(_drop_hit.get("collider") as Node3D)
				if _drop_piece != null:
					var _dpn: String = _find_piece_name(_drop_piece)
					if _dpn == "Foundation" or _dpn == "Raft" or _dpn == "Wall" \
						or _dpn == "Door" or _dpn == "Window" or _is_roof_top_aim(_drop_piece, wall_aim):
						wall_foundation = _drop_piece
		# P2: nearest surface to the (projected) aim — only when the crosshair is
		#     close enough to snap (otherwise the ghost stays at the aim point).
		if wall_foundation == null:
			var _raft: Node3D = _get_raft_node()
			if _raft != null:
				var _best_d: float = Vector2(wall_aim.x - _raft.global_position.x, wall_aim.z - _raft.global_position.z).length()
				var _best_wall_d: float = INF
				var _best_wall: Node3D = null
				wall_foundation = _raft
				var bp: Node3D = _raft.get_node_or_null("BuiltPieces")
				if bp != null:
					for child in _placement_children(bp):
						if child is Node3D:
							var _cn: String = _find_piece_name(child)
							if _cn == "Foundation" or _cn == "Raft" or _cn == "Wall" \
								or _cn == "Door" or _cn == "Window":
								var _fd: float = Vector2(wall_aim.x - child.global_position.x, wall_aim.z - child.global_position.z).length()
								if _cn == "Wall" or _cn == "Door" or _cn == "Window":
									if _fd < _best_wall_d:
										_best_wall_d = _fd
										_best_wall = child
								elif _fd < _best_d:
									_best_d = _fd
									wall_foundation = child
				# Prefer a Wall/Door/Window surface over a deck when the wall is
				# within snap range AND not meaningfully farther than the deck —
				# this is what makes the wall ghost auto-snap flush to a
				# neighboring wall (foundation-style preview) instead of falling
				# back to the deck edge and hanging off it.
				if _best_wall != null and _best_wall_d <= WALL_SURFACE_SNAP_RANGE \
					and _best_wall_d <= _best_d + 0.5:
					wall_foundation = _best_wall
				elif _best_d > WALL_SURFACE_SNAP_RANGE:
					wall_foundation = null
		# No surface found near the aim: DO NOT reject yet — the wall's actual
		# bottom FOOTPRINT may still rest on a foundation directly under the
		# crosshair (e.g. the aim ray grazing over the deck edge). The shared
		# footprint validation below samples the wall's real bottom; genuinely
		# unsupported spots (open water, floating above) still come out INVALID
		# there with NO SUPPORT SURFACE / INSUFFICIENT SUPPORT.
		# WALL PREFERENCE: when the current surface resolved to a deck
		# (Foundation/Raft), but a Wall/Door/Window is near the aim and NOT
		# meaningfully farther than the deck, snap to the WALL instead — the
		# ghost auto-joins the wall's side (foundation-style preview near
		# walls) rather than snapping to the deck edge and hanging off it.
		# Exception: when the crosshair sits over a DECK surface (vertical drop
		# hits Foundation/Raft), the player is aiming AT the deck to tile
		# another wall onto the deck's edge slots — the deck path must win so
		# walls tile side-by-side instead of joining/stacking onto the wall
		# that already occupies the aimed slot.
		var _wsn: String = _find_piece_name(wall_foundation)
		if wall_foundation != null and (_wsn == "Foundation" or _wsn == "Raft"):
			var _aim_over_deck0: bool = false
			var _drop_y0: float = _get_structural_deck_y()
			var _dq0 := PhysicsRayQueryParameters3D.create(
				Vector3(wall_aim.x, _drop_y0 + 4.0, wall_aim.z),
				Vector3(wall_aim.x, _drop_y0 - 4.0, wall_aim.z))
			_dq0.collision_mask = 1
			var _dh0 := get_world_3d().direct_space_state.intersect_ray(_dq0)
			if _dh0:
				var _dp0: Node3D = _find_support_piece(_dh0.get("collider") as Node3D)
				if _dp0 != null:
					var _dpn0: String = _find_piece_name(_dp0)
					if _dpn0 == "Foundation" or _dpn0 == "Raft":
						_aim_over_deck0 = true
			if not _aim_over_deck0:
				var _deck_d0: float = Vector2(wall_aim.x - wall_foundation.global_position.x, wall_aim.z - wall_foundation.global_position.z).length()
				var _near_wall0: Node3D = null
				var _near_wall_d0: float = INF
				var _raft0: Node3D = _get_raft_node()
				if _raft0 != null:
					var _bp0: Node3D = _raft0.get_node_or_null("BuiltPieces")
					if _bp0 != null:
						for _ch0 in _placement_children(_bp0):
							if _ch0 is Node3D:
								var _cn0: String = _find_piece_name(_ch0)
								if _cn0 == "Wall" or _cn0 == "Door" or _cn0 == "Window":
									var _fd0: float = Vector2(wall_aim.x - _ch0.global_position.x, wall_aim.z - _ch0.global_position.z).length()
									if _fd0 < _near_wall_d0:
										_near_wall_d0 = _fd0
										_near_wall0 = _ch0
				if _near_wall0 != null and _near_wall_d0 <= WALL_SURFACE_SNAP_RANGE \
					and _near_wall_d0 <= _deck_d0 + 0.5:
					wall_foundation = _near_wall0
					_wsn = "Wall"
		if _wsn == "Wall" or _wsn == "Door" or _wsn == "Window":
			# SECOND-FLOOR STACKING: aiming at the upper part of a wall's face
			# (top ~40%) places the new wall directly ON TOP (Socket_Top ->
			# Socket_Base) instead of attaching to its side. The old trigger
			# required aiming within 0.6m of the top edge, which is unreachable
			# from standing eye height — so every stack attempt silently fell
			# back to a SIDE attach that nested the new wall into the old one.
			var _w2w_socket: BuildSocket = null
			if _wsn == "Wall" or _wsn == "Door" or _wsn == "Window":
				var _wall_sockets: Node3D = wall_foundation.get_node_or_null("BuildSockets")
				if _wall_sockets != null:
					var _wall_top: BuildSocket = _wall_sockets.get_node_or_null("Socket_Top") as BuildSocket
					if _wall_top != null and _wall_top.is_compatible(piece_name):
						var _wall_top_y: float = (_get_flat_support_transform(wall_foundation) * _wall_top.position).y
						# Aim must be in the upper part of this wall's face: above the
						# wall's mid-height AND within the stack tolerance of the top.
						# Wall bottom from its own Socket_Base (the top socket's
						# counterpart) — robust for stacked walls on any floor.
						var _wall_base_s: BuildSocket = _wall_sockets.get_node_or_null("Socket_Base") as BuildSocket
						var _wall_base_y: float = _wall_top_y
						if _wall_base_s != null:
							_wall_base_y = (_get_flat_support_transform(wall_foundation) * _wall_base_s.position).y
						var _mid_y: float = (_wall_base_y + _wall_top_y) * 0.5
						if wall_aim.y >= _mid_y and wall_aim.y >= _wall_top_y - 1.0 \
							and not _wall_top.is_occupied:
							_w2w_socket = _wall_top
						elif wall_aim.y >= _mid_y and wall_aim.y >= _wall_top_y - 1.0 \
							and _wall_top.is_occupied:
							# Top already stacked — show RED instead of silently
							# side-attaching into the wall below.
							_diag["invalid_reason"] = "STACK OCCUPIED"
							_diag["error_category"] = "COLLISION_ERROR"
							return {"valid": false, "socket": null, "transform": Transform3D(), "support": wall_foundation}
			if _w2w_socket == null:
				# Ground floor walls continue on the foundation grid. Thin front/
				# back wall sockets otherwise put panels 20cm apart through a room.
				var ground_raft := _get_raft_node()
				if ground_raft == null or ground_raft.to_local(wall_foundation.global_position).y > 2.0:
					_w2w_socket = _find_best_socket(wall_foundation, piece_name, wall_aim, wall_aim_normal)
			if _w2w_socket != null:
				var _wall_idx: int = BUILD_RECIPE_NAMES.find(piece_name)
				var _w2w_temp: Node3D = _solver_template(build_pieces[_wall_idx])
				var new_socket: BuildSocket = _find_reciprocal_socket(_w2w_socket, _w2w_temp, _wsn)
				if new_socket != null:
					solved = _solve_socket_transform(_w2w_socket, new_socket.position, wall_foundation)
					_diag["solved_pos"] = solved.origin
					_diag["wall_foundation"] = wall_foundation.name
					_diag["wall_edge"] = _w2w_socket.name
					var wall_shape: Shape3D = _get_validation_shape(build_pieces[_wall_idx])
					# Also skip the foundation under this wall for overlap check
					var _extra_skip_wf: Array[Node3D] = []
					var _raft_wf: Node3D = _get_raft_node()
					if _raft_wf != null:
						var _bp_wf: Node3D = _raft_wf.get_node_or_null("BuiltPieces")
						if _bp_wf != null:
							var _best_wf_d: float = INF
							for _wf_child in _placement_children(_bp_wf):
								if _wf_child is Node3D and _find_piece_name(_wf_child) == "Foundation":
									var _wf_dist: float = Vector2(wall_foundation.global_position.x - _wf_child.global_position.x, wall_foundation.global_position.z - _wf_child.global_position.z).length()
									if _wf_dist < _best_wf_d:
										_best_wf_d = _wf_dist
										_extra_skip_wf.append(_wf_child)
					var wall_overlap := _check_overlap(wall_shape, solved, wall_foundation, _extra_skip_wf)
					# _w2w_temp belongs to the reusable solver cache.
					if wall_overlap.size() > 0:
						_diag["invalid_reason"] = "OVERLAPPING WALL"
						_diag["error_category"] = "COLLISION_ERROR"
						return {"valid": false, "socket": _w2w_socket, "transform": solved, "support": wall_foundation}
					_diag["final"] = "VALID"
					return {"valid": true, "socket": _w2w_socket, "transform": solved, "support": wall_foundation}
				else:
					pass
					# _w2w_temp belongs to the reusable solver cache.
			# Socket-based failed — find nearest Foundation for edge-snapping
			var _wf_fb_target: Node3D = null
			if wall_foundation != null:
				var _raft_wfb: Node3D = _get_raft_node()
				if _raft_wfb != null:
					var _best_wfb_d: float = INF
					var _bp_wfb: Node3D = _raft_wfb.get_node_or_null("BuiltPieces")
					if _bp_wfb != null:
						for _wfb_child in _placement_children(_bp_wfb):
							if _wfb_child is Node3D and (_find_piece_name(_wfb_child) == "Foundation" or _find_piece_name(_wfb_child) == "Raft"):
								var _wfb_d: float = Vector2(wall_foundation.global_position.x - _wfb_child.global_position.x, wall_foundation.global_position.z - _wfb_child.global_position.z).length()
								if _wfb_d < _best_wfb_d:
									_best_wfb_d = _wfb_d
									_wf_fb_target = _wfb_child
			if _wf_fb_target != null:
				wall_foundation = _wf_fb_target
		var _f_sn: String = _find_piece_name(wall_foundation)
		if _f_sn == "Roof" and _is_roof_top_aim(wall_foundation, wall_aim):
			var roof_edge: String = _select_wall_edge(wall_foundation, wall_aim)
			solved = _solve_wall_edge_tile(wall_foundation, wall_aim, roof_edge)
			solved.origin.y += 0.075
			_diag["wall_edge"] = roof_edge
		elif _f_sn == "Foundation" or _f_sn == "Raft":
			var edge_name: String = _select_wall_edge(wall_foundation, wall_aim)
			solved = _solve_wall_edge_tile(wall_foundation, wall_aim, edge_name)
			_diag["wall_edge"] = edge_name
		else:
			# Support is not Foundation/Raft (or none found) — project to deck
			# height at the aim point; the footprint check decides validity.
			var deck_y_f: float = _get_structural_deck_y()
			var _f_pos: Vector3 = Vector3(wall_aim.x, deck_y_f + 1.25, wall_aim.z)
			solved = Transform3D(Basis(Vector3.UP, build_rotation), _f_pos)
			_diag["solved_pos"] = solved.origin
			if wall_foundation != null:
				_diag["wall_foundation"] = wall_foundation.name
			else:
				_diag["wall_foundation"] = "NONE"
		# FOOTPRINT VALIDATION: sample 3x3 grid on wall bottom to check support
		var fp_result := _validate_wall_footprint(solved)
		_diag["footprint_total"] = fp_result["total_count"]
		_diag["footprint_supported"] = fp_result["supported_count"]
		_diag["footprint_ratio"] = fp_result["support_ratio"]
		if not fp_result["valid"]:
			if fp_result["supported_count"] <= 0:
				_diag["invalid_reason"] = "NO SUPPORT SURFACE"
				_diag["error_category"] = "SUPPORT_ERROR"
			else:
				_diag["invalid_reason"] = "INSUFFICIENT SUPPORT: %d/%d (%.0f%%)" % [fp_result["supported_count"], fp_result["total_count"], fp_result["support_ratio"] * 100.0]
				_diag["error_category"] = "FOOTPRINT_ERROR"
			return {"valid": false, "socket": null, "transform": solved, "support": wall_foundation}
		# OVERLAP CHECK: reject if a wall already exists at this position
		var _wall_overlap: bool = false
		var _raft_w: Node3D = _get_raft_node()
		if _raft_w != null:
			var _bp_w: Node3D = _raft_w.get_node_or_null("BuiltPieces")
			if _bp_w != null:
				for _w in _placement_children(_bp_w):
					if _w is Node3D and is_instance_valid(_w) and _w != wall_foundation:
						var _wn: String = _find_piece_name(_w)
						if _wn == "Wall" or _wn == "Door" or _wn == "Window":
							var _wd: float = Vector3(solved.origin.x - _w.global_position.x, 0.0, solved.origin.z - _w.global_position.z).length()
							# Vertical guard: walls on different floors (e.g. above/below
							# a roof) share x/z but are never a conflict.
							if _wd < 0.5 and absf(solved.origin.y - _w.global_position.y) < 1.7:
								_wall_overlap = true
								break
		if _wall_overlap:
			_diag["invalid_reason"] = "OVERLAPPING WALL"
			_diag["error_category"] = "COLLISION_ERROR"
			return {"valid": false, "socket": null, "transform": solved, "support": wall_foundation}
		_diag["final"] = "VALID"
		if wall_foundation != null:
			_diag["support_name"] = wall_foundation.name
		else:
			_diag["support_name"] = "NONE"
		return {"valid": true, "socket": null, "transform": solved, "support": wall_foundation}

	# ============================================================
	# ROOF: TOP_ATTACHMENT — snap to Wall/structural top
	# ============================================================
	if piece_name == "Roof":
		# ROOF AIM FALLBACK: when the aim ray misses (e.g. aiming just over the
		# wall top into the sky, or at a gap), project the crosshair onto the
		# structural deck plane so the wall-top auto-snap below can still find
		# the nearest free Wall top. The roof is a 2x2 slab — the player should
		# never need a pixel-perfect ray hit to place it.
		if not aim_valid or effective_collider == null:
			var _deck_y_r: float = _get_structural_deck_y()
			var _ro_r: Vector3 = _placement_ray_origin()
			var _rd_r: Vector3 = _placement_ray_direction()
			var _t_r: float = -1.0
			if absf(_rd_r.y) > 0.001:
				_t_r = (_deck_y_r - _ro_r.y) / _rd_r.y
			else:
				_t_r = 10.0
			if _t_r <= 0.0 or _t_r >= AIM_DISTANCE:
				_t_r = 10.0
			effective_aim_point = _ro_r + _rd_r * _t_r
			effective_aim_normal = Vector3.UP
			effective_collider = null

		# Find the wall or structural support the player is aiming at.
		# The ray hit collider determines the support. Walk up hierarchy.
		var roof_support: Node3D = null
		var roof_target_socket: BuildSocket = null

		# ROOF-TO-ROOF: ray hit an existing Roof — attach the new roof to it
		# (side-by-side expansion via the side sockets, or stacking on top via
		# Socket_Top). This must run FIRST so aiming at a roof never falls
		# through to the "search all walls" fallback and snaps to the wrong
		# wall's top.
		if support != null and _find_piece_name(support) == "Roof":
			# Edge-aware socket choice: the roof is 2x2, so the aim point in the
			# roof's flat space decides the intent. Aim near the CENTER -> stack
			# on top (Socket_Top). Aim near an EDGE -> expand sideways through
			# that edge's side socket. This matches how walls behave (upper face
			# = stack, side = attach) and avoids requiring the player to hit the
			# roof's 0.15m-thin side face.
			var rr_socket: BuildSocket = null
			var rr_flat: Transform3D = _get_flat_support_transform(support)
			var rr_local: Vector3 = rr_flat.affine_inverse() * aim_point
			var rr_sockets_node: Node3D = support.get_node_or_null("BuildSockets")
			var rr_center_zone: float = 0.45  # fraction of half-width
			if rr_sockets_node != null:
				if absf(rr_local.x) <= rr_center_zone and absf(rr_local.z) <= rr_center_zone:
					var rr_top: BuildSocket = rr_sockets_node.get_node_or_null("Socket_Top") as BuildSocket
					if rr_top != null and not rr_top.is_occupied and rr_top.is_compatible("Roof"):
						rr_socket = rr_top
				else:
					var rr_side_name: String = ""
					if absf(rr_local.x) >= absf(rr_local.z):
						rr_side_name = "Socket_East" if rr_local.x >= 0.0 else "Socket_West"
					else:
						rr_side_name = "Socket_North" if rr_local.z >= 0.0 else "Socket_South"
					var rr_side: BuildSocket = rr_sockets_node.get_node_or_null(rr_side_name) as BuildSocket
					if rr_side != null and not rr_side.is_occupied and rr_side.is_compatible("Roof"):
						rr_socket = rr_side
			if rr_socket == null:
				# Aimed roof has no free socket for another roof — show RED
				# instead of silently jumping to a different wall.
				_diag["invalid_reason"] = "ROOF SLOT OCCUPIED"
				_diag["error_category"] = "COLLISION_ERROR"
				return {"valid": false, "socket": null, "transform": Transform3D(), "support": support}
			var rr_idx: int = BUILD_RECIPE_NAMES.find("Roof")
			var rr_temp: Node3D = _solver_template(build_pieces[rr_idx])
			var rr_new_socket: BuildSocket = _find_reciprocal_socket(rr_socket, rr_temp, "Roof")
			if rr_new_socket == null:
				# rr_temp belongs to the reusable solver cache.
				_diag["invalid_reason"] = "MISSING ROOF SOCKET"
				_diag["error_category"] = "TRANSFORM_ERROR"
				return {"valid": false, "socket": rr_socket, "transform": Transform3D(), "support": support}
			solved = _solve_socket_transform(rr_socket, rr_new_socket.position, support)
			_diag["solved_pos"] = solved.origin
			_diag["wall_foundation"] = support.name
			_diag["target_socket_name"] = rr_socket.name
			var rr_shape: Shape3D = _get_validation_shape(build_pieces[rr_idx])
			var rr_overlap := _check_overlap(rr_shape, solved, support)
			# rr_temp belongs to the reusable solver cache.
			# Allow contact with walls/foundations (build surface). Roofs tile
			# flush edge-to-edge exactly like walls (2m grid, 2m roof), so a
			# neighbour roof that only touches the footprint is VALID — only a
			# roof whose centre is actually inside this cell (true overlap,
			# incl. epsilon overlaps from socket float error) is RED.
			var rr_filtered: Array[Dictionary] = []
			for hit in rr_overlap:
				var hit_body: Node3D = hit.get("collider") as Node3D
				if hit_body == null or not is_instance_valid(hit_body):
					continue
				if _find_piece_name(hit_body) == "Roof":
					var od_rr := Vector2(solved.origin.x - hit_body.global_position.x, solved.origin.z - hit_body.global_position.z).length()
					if od_rr < 1.5:
						rr_filtered.append(hit)
					continue
				var _is_build_rr: bool = false
				var _wn_rr: Node = hit_body
				while _wn_rr != null:
					if _wn_rr.is_in_group("build_surface"):
						_is_build_rr = true
						break
					_wn_rr = _wn_rr.get_parent()
				if not _is_build_rr:
					rr_filtered.append(hit)
			if rr_filtered.size() > 0:
				var hit_obj_rr: Node3D = rr_filtered[0].get("collider") as Node3D
				var rr_obj_name: String = "?"
				if hit_obj_rr != null and is_instance_valid(hit_obj_rr):
					rr_obj_name = hit_obj_rr.name
				_diag["invalid_reason"] = "OVERLAP: " + rr_obj_name
				_diag["error_category"] = "COLLISION_ERROR"
				_validate_roof_footprint(solved)
				return {"valid": false, "socket": rr_socket, "transform": solved, "support": support}
			_validate_roof_footprint(solved)
			_diag["final"] = "VALID"
			return {"valid": true, "socket": rr_socket, "transform": solved, "support": support}

		# Method 1: Ray hit a Wall/Door/Window directly — use ITS Socket_Top
		# (doors and windows tile like walls, so a roof must rest on their tops
		# too — a doorway in the wall ring can't leave a hole). If the top is
		# already occupied (e.g. a 2nd-floor wall), still target this wall so the
		# placement goes RED instead of silently snapping the roof to a DIFFERENT
		# wall the player wasn't aiming at.
		var _spn1: String = _find_piece_name(support) if support != null else ""
		if support != null and (_spn1 == "Wall" or _spn1 == "Door" or _spn1 == "Window"):
			var sockets_node := support.get_node_or_null("BuildSockets")
			if sockets_node != null:
				for s in sockets_node.get_children():
					if s is BuildSocket and s.name == "Socket_Top" and s.is_compatible("Roof"):
						roof_target_socket = s
						roof_support = support
						break

		# Method 2: Ray hit something on top of a wall (e.g. another roof)
		# Walk up to find a Wall/Door/Window ancestor with Socket_Top
		if roof_support == null and support != null:
			var walk: Node3D = support
			for _i in range(5):
				if walk == null:
					break
				var wpn: String = _find_piece_name(walk)
				if wpn == "Wall" or wpn == "Door" or wpn == "Window":
					var sn := walk.get_node_or_null("BuildSockets")
					if sn != null:
						for s in sn.get_children():
							if s is BuildSocket and s.name == "Socket_Top" \
								and not s.is_occupied and s.is_compatible("Roof"):
								roof_target_socket = s
								roof_support = walk
								break
				if roof_support != null:
					break
				walk = walk.get_parent() as Node3D

		# PLANE-FILL (foundation-style continuous tiling): if no wall top was
		# targeted directly but a roof chain exists near the crosshair, fill the
		# adjacent free 2x2 cell at that roof's height — in ANY of the 4
		# directions, exactly like foundations tile out across the water. This
		# lets the player roof a whole area from one wall-top anchor without
		# pixel-perfectly hitting each wall's top.
		if roof_support == null:
			var _pf_res := _resolve_roof_plane_tile(effective_aim_point, ghost)
			if not _pf_res.is_empty():
				return _pf_res

		# Method 3: Ray didn't hit a Wall directly — search ALL built
		# pieces, but FIRST honor the wall the crosshair is actually over
		# (its horizontal footprint contains the aim point). Roofs must go on
		# the wall the player is aiming at — never silently jump to another.
		# Walls are NOT in _grid_occupancy (only Foundations are), so
		# we must search the BuiltPieces container where they live.
		if roof_support == null:
			var raft_node: Node3D = _get_raft_node()
			if raft_node != null:
				var bp: Node3D = raft_node.get_node_or_null("BuiltPieces")
				if bp != null:
					var aim_over_wall: Node3D = null
					var aim_over_socket: BuildSocket = null
					for child in _placement_children(bp):
						if not (child is Node3D):
							continue
						var cpn: String = _find_piece_name(child)
						if cpn != "Wall" and cpn != "Door" and cpn != "Window":
							continue
						var sn: Node3D = child.get_node_or_null("BuildSockets")
						if sn == null:
							continue
						var wall_flat: Transform3D = _get_flat_support_transform(child)
						var wall_local_aim: Vector3 = wall_flat.affine_inverse() * effective_aim_point
						# Aim inside the wall's 2.0 x 0.2 footprint -> this is the aimed wall
						if absf(wall_local_aim.x) <= 1.0 and absf(wall_local_aim.z) <= 0.15:
							for s in sn.get_children():
								if s is BuildSocket and s.name == "Socket_Top" and s.is_compatible("Roof"):
									aim_over_socket = s
									aim_over_wall = child
									break
						if aim_over_wall != null:
							break
					if aim_over_wall != null:
						roof_target_socket = aim_over_socket
						roof_support = aim_over_wall
					else:
						var best_horiz_d: float = 4.0  # generous horizontal search
						for child in _placement_children(bp):
							if not (child is Node3D):
								continue
							var cpn2: String = _find_piece_name(child)
							if cpn2 != "Wall" and cpn2 != "Door" and cpn2 != "Window":
								continue
							var sn: Node3D = child.get_node_or_null("BuildSockets")
							if sn == null:
								continue
							for s in sn.get_children():
								if s is BuildSocket and s.name == "Socket_Top" \
									and not s.is_occupied and s.is_compatible("Roof"):
									var flat_sp: Vector3 = _get_flat_support_transform(child) * s.position
									# Use horizontal distance (ignore Y) since the aim
									# point may be on the Foundation surface far below
									# the Wall top.
									var dx: float = effective_aim_point.x - flat_sp.x
									var dz: float = effective_aim_point.z - flat_sp.z
									var horiz_d: float = sqrt(dx * dx + dz * dz)
									if horiz_d < best_horiz_d:
										best_horiz_d = horiz_d
										roof_target_socket = s
										roof_support = child

		if roof_support == null or roof_target_socket == null:
			_diag["invalid_reason"] = "NO VALID ROOF TARGET"
			_diag["error_category"] = "SUPPORT_ERROR"
			return {"valid": false}
		# A roof needs the TOP of the piece it lands on. When the aimed top is
		# taken by a STACKED WALL (a wall-over-wall column), CLIMB to the
		# topmost wall and target ITS top — the roof belongs on the highest
		# wall surface. A roof already sitting on the top means this cell is
		# roofed: stop here so the check below goes RED (a roof never stacks
		# onto the roof that already covers the same cell — that was how
		# double roofs ended up overlapping in the same spot).
		var roof_climb: int = 0
		while roof_target_socket.is_occupied and roof_climb < 8:
			var above: Node3D = roof_target_socket.occupying_piece as Node3D
			roof_climb += 1
			if above == null or not is_instance_valid(above):
				break
			var above_pn: String = _find_piece_name(above)
			if above_pn == "Roof":
				break
			if above_pn != "Wall" and above_pn != "Door" and above_pn != "Window":
				break
			var sn_above: Node3D = above.get_node_or_null("BuildSockets")
			if sn_above == null:
				break
			var top_above: BuildSocket = sn_above.get_node_or_null("Socket_Top") as BuildSocket
			if top_above == null or not top_above.is_compatible("Roof"):
				break
			roof_target_socket = top_above
			roof_support = above
		# The aimed top is still occupied (e.g. an existing roof already covers
		# that cell, or the climb chain ended on a taken top) — show RED at the
		# aimed spot instead of silently moving the roof somewhere else.
		if roof_target_socket.is_occupied:
			_diag["invalid_reason"] = "ROOF SLOT OCCUPIED"
			_diag["error_category"] = "COLLISION_ERROR"
			return {"valid": false, "socket": roof_target_socket, "transform": Transform3D(), "support": roof_support}

		# Update roof hysteresis
		_roof_last_support = roof_support
		_diag["wall_foundation"] = roof_support.name
		_diag["target_socket_name"] = roof_target_socket.name
		_diag["target_socket_pos"] = roof_target_socket.global_position

		# Find the reciprocal socket on the Roof: Socket_Base
		if new_piece_idx == -1:
			_diag["invalid_reason"] = "INVALID BUILD SCENE"
			return {"valid": false}
		var roof_scene: PackedScene = build_pieces[new_piece_idx]
		var roof_temp: Node3D = _solver_template(roof_scene)
		var roof_base_socket: BuildSocket = null
		for s in _get_all_sockets(roof_temp):
			if s.name == "Socket_Base" and s.is_compatible(_find_piece_name(roof_support)):
				roof_base_socket = s
				break
		if roof_base_socket == null:
			# Fallback: any compatible socket
			for s in _get_all_sockets(roof_temp):
				if s.is_compatible(_find_piece_name(roof_support)):
					roof_base_socket = s
					break
		if roof_base_socket == null:
			_diag["invalid_reason"] = "MISSING ROOF SOCKET"
			# roof_temp belongs to the reusable solver cache.
			return {"valid": false}

		_diag["new_socket_name"] = roof_base_socket.name

		# Solve: RoofRoot * RoofSocketLocal = TargetSocket
		# RoofRoot = TargetSocket * inverse(RoofSocketLocal)
		solved = _solve_socket_transform(roof_target_socket, roof_base_socket.position, roof_support)

		# CELL-CENTRED ROOF TILES (foundation behaviour): a roof is a 2x2 slab
		# that covers one whole deck CELL and rests flush on the wall ring around
		# it — exactly like a Foundation covers its grid cell. The plain
		# socket solve centres the tile ON the wall line (the cell boundary), so
		# every roof ended up straddling its wall: half over the room and half
		# over the neighbouring cell or open water, and side-by-side tiles
		# overlapped it. When the roof lands on a Wall/Door/Window top, shift
		# the solved tile 1.0m (half a tile) off the wall line onto the deck
		# cell the crosshair is aiming at. The Y stays flush on the wall tops
		# and further tiles chain cell-to-cell (2.0m) like foundations instead
		# of overlapping.
		var roof_support_pn: String = _find_piece_name(roof_support)
		var roof_centered: bool = false
		if roof_support_pn == "Wall" or roof_support_pn == "Door" or roof_support_pn == "Window":
			var rs_flat: Transform3D = _get_flat_support_transform(roof_support)
			var thick := Vector3(rs_flat.basis.z.x, 0.0, rs_flat.basis.z.z)
			if thick.length() > 0.05:
				thick = thick.normalized()
				var top_world: Vector3 = rs_flat * roof_target_socket.position
				var cand_a := Vector2(top_world.x + thick.x, top_world.z + thick.z)
				var cand_b := Vector2(top_world.x - thick.x, top_world.z - thick.z)
				var aim_xz := Vector2(effective_aim_point.x, effective_aim_point.z)
				if aim_xz.distance_to(cand_a) <= aim_xz.distance_to(cand_b):
					solved.origin.x = cand_a.x
					solved.origin.z = cand_a.y
				else:
					solved.origin.x = cand_b.x
					solved.origin.z = cand_b.y
				roof_centered = true
				_diag["roof_cell_centered"] = true
				_diag["wall_top_world"] = top_world
		_diag["solved_pos"] = solved.origin

		# Apply to ghost and verify socket alignment
		if ghost != null:
			ghost.global_transform = solved
			ghost.visible = true

		var roof_flat_target: Vector3 = _get_flat_support_transform(roof_support) * roof_target_socket.position
		var actual_pos: Vector3 = solved * roof_base_socket.position
		var socket_err: float = actual_pos.distance_to(roof_flat_target)
		_diag["actual_socket_pos"] = actual_pos
		_diag["socket_position_error"] = socket_err
		if roof_centered:
			# A cell-centred roof deliberately sits 1.0m off the wall line, so its
			# Socket_Base no longer coincides with the wall top socket. What must
			# match is the HEIGHT: the tile's bottom face rests flush on the wall
			# tops around the cell (the socket solve already puts it there — this
			# check keeps a bad solve from sneaking through).
			var flush_err: float = absf((solved.origin.y - 0.075) - roof_flat_target.y)
			_diag["socket_position_valid"] = flush_err <= 0.05
			if flush_err > 0.05:
				_diag["invalid_reason"] = "ROOF HEIGHT MISMATCH: %.3fm" % flush_err
				_diag["error_category"] = "TRANSFORM_ERROR"
				_validate_roof_footprint(solved)
				# roof_temp belongs to the reusable solver cache.
				return {"valid": false}
		else:
			# Verify socket alignment from the SOLVED transform — the live ghost's
			# sockets read stale for AnimatableBody3D in the frame the transform is
			# set (Jolt sync), which produced false SOCKET MISMATCH errors.
			_diag["socket_position_valid"] = socket_err <= 0.1
			if socket_err > 0.1:
				_diag["invalid_reason"] = "SOCKET MISMATCH: " + str(snappedf(socket_err, 0.001)) + "m"
				_diag["error_category"] = "TRANSFORM_ERROR"
				# Footprint sampling for the build overlay (samples the intended spot)
				_validate_roof_footprint(solved)
				# roof_temp belongs to the reusable solver cache.
				return {"valid": false}

		# Overlap check: the roof may TOUCH any build piece (the wall ring it
		# rests on and the deck below are allowed contact), but another ROOF
		# genuinely occupying the same cell — or any non-build body — makes the
		# placement RED. This is what stops two roof tiles from landing in the
		# same spot (the old filter skipped every build body, so doubled roofs
		# z-fighting over one room passed as valid).
		var roof_overlap := _check_overlap(shape, solved, roof_support)
		var roof_filtered: Array[Dictionary] = []
		for hit in roof_overlap:
			var hit_body: Node3D = hit.get("collider") as Node3D
			if hit_body == null or not is_instance_valid(hit_body):
				continue
			var _is_build_roof: bool = false
			var _wn_r: Node = hit_body
			while _wn_r != null:
				if _wn_r.is_in_group("build_surface"):
					_is_build_roof = true
					break
				_wn_r = _wn_r.get_parent()
			if _is_build_roof:
				# Other roofs conflict only when they truly overlap the tile;
				# edge-to-edge neighbours 2.0m apart merely touch.
				if _find_piece_name(hit_body) == "Roof":
					var _od: float = Vector2(solved.origin.x - hit_body.global_position.x, solved.origin.z - hit_body.global_position.z).length()
					if _od < 1.5:
						roof_filtered.append(hit)
				continue
			roof_filtered.append(hit)
		_diag["overlap_valid"] = roof_filtered.size() == 0
		if roof_filtered.size() > 0:
			var hit_obj: PhysicsBody3D = roof_filtered[0].get("collider") as PhysicsBody3D
			if hit_obj != null and is_instance_valid(hit_obj):
				_diag["overlap_object"] = hit_obj.name
			else:
				_diag["overlap_object"] = "?"
			_diag["invalid_reason"] = "OVERLAP: " + str(_diag.get("overlap_object", "?"))
			_diag["error_category"] = "COLLISION_ERROR"
			_validate_roof_footprint(solved)
			# roof_temp belongs to the reusable solver cache.
			return {"valid": false}

		# roof_temp belongs to the reusable solver cache.
		# Footprint sampling for the build overlay (visual only — the roof's
		# validity is determined by the socket/overlap checks above).
		_validate_roof_footprint(solved)
		_diag["final"] = "VALID"
		return {"valid": true, "socket": roof_target_socket, "transform": solved, "support": roof_support}

	# ============================================================
	if piece_name == "Stairs":
		return _resolve_stairs(support, effective_aim_point)
	if piece_name in ["PlanterPot","PlanterBox","TreePot","Bonfire","RainCollector","SandFilter","WaterPurifier","WindGenerator","ElectricLamp","ElectricPurifier","RescueRadio","CargoCrate","StorageBox","CookingSetup","SeedDryingTray","BoatWorkshop"]:
		return _resolve_deck_prop(piece_name,support,effective_aim_point)

	# OTHER NON-FOUNDATION: Socket-based placement
	# ============================================================
	# Step 4: Find target socket on the support
	var socket: BuildSocket = null
	# STAIRS STACKING: stairs attach to the TOP of the stair below, so a
	# staircase can climb up to a second floor (or higher).
	if piece_name == "Stairs" and support != null and _find_piece_name(support) == "Stairs":
		var _s_sk: Node3D = support.get_node_or_null("BuildSockets")
		if _s_sk != null:
			var _s_top: BuildSocket = _s_sk.get_node_or_null("Socket_Top") as BuildSocket
			if _s_top != null and not _s_top.is_occupied and _s_top.is_compatible("Stairs"):
				socket = _s_top
	if socket == null:
		socket = _find_best_socket(support, piece_name, effective_aim_point, effective_aim_normal)
	if socket == null:
		_diag["invalid_reason"] = "NO SOCKET"
		_diag["error_category"] = "SOCKET_ERROR"
		return {"valid": false}
	_diag["target_socket_name"] = socket.name
	_diag["target_socket_pos"] = socket.global_position
	if socket.is_occupied:
		_diag["invalid_reason"] = "SOCKET OCCUPIED"
		_diag["error_category"] = "SOCKET_ERROR"
		return {"valid": false}

	# Step 5: Find reciprocal socket on new piece
	if new_piece_idx == -1:
		_diag["invalid_reason"] = "INVALID BUILD SCENE"
		return {"valid": false}
	var new_piece_scene: PackedScene = build_pieces[new_piece_idx]
	var new_piece_temp: Node3D = _solver_template(new_piece_scene)
	var support_piece_name: String = _find_piece_name(support)
	var effective_support_name: String = support_piece_name
	if support_piece_name == "Raft":
		effective_support_name = "Foundation"
	var new_piece_socket: BuildSocket = _find_reciprocal_socket(socket, new_piece_temp, effective_support_name)
	if new_piece_socket == null:
		var all_sockets: Array[BuildSocket] = _get_all_sockets(new_piece_temp)
		if not all_sockets.is_empty():
			new_piece_socket = all_sockets[0]
	if new_piece_socket == null:
		_diag["invalid_reason"] = "MISSING SOCKET"
		# new_piece_temp belongs to the reusable solver cache.
		return {"valid": false}
	_diag["new_socket_name"] = new_piece_socket.name

	# Step 6: Solve transform
	solved = _solve_socket_transform(socket, new_piece_socket.position, support)
	_diag["solved_pos"] = solved.origin

	# Step 7: Apply to ghost and verify socket alignment
	if ghost != null:
		ghost.global_transform = solved
		ghost.visible = true

	var flat_target_pos: Vector3 = _get_flat_support_transform(support) * socket.position
	if ghost != null:
		var ghost_sockets: Array[BuildSocket] = _get_all_sockets(ghost)
		for gs in ghost_sockets:
			if gs.name == new_piece_socket.name:
				# Compute from the solved transform instead of reading the live ghost:
				# a freshly-spawned AnimatableBody3D ghost doesn't reflect its new
				# transform in global reads until the physics sync, which would
				# falsely fail the alignment check on the first preview frame.
				var actual_pos: Vector3 = (solved * gs.transform).origin
				var socket_err: float = actual_pos.distance_to(flat_target_pos)
				_diag["actual_socket_pos"] = actual_pos
				_diag["socket_position_error"] = socket_err
				_diag["socket_position_valid"] = socket_err <= 0.05
				if socket_err > 0.05:
					_diag["invalid_reason"] = "SOCKET MISMATCH: " + str(snappedf(socket_err, 0.001)) + "m"
					_diag["error_category"] = "TRANSFORM_ERROR"
					# new_piece_temp belongs to the reusable solver cache.
					return {"valid": false}
				break

	# Step 8: Gap / penetration measurement
	var gap: float = _measure_edge_gap(support, socket, solved, new_piece_temp, new_piece_socket)
	_diag["edge_gap"] = gap
	_diag["gap_valid"] = absf(gap) < 0.05
	if absf(gap) >= 0.05:
		if gap < 0.0:
			_diag["invalid_reason"] = "PENETRATION: " + str(snappedf(gap, 0.001)) + "m"
		else:
			_diag["invalid_reason"] = "GAP: " + str(snappedf(gap, 0.001)) + "m"
		_diag["error_category"] = "GEOMETRY_ERROR"
		# new_piece_temp belongs to the reusable solver cache.
		return {"valid": false}

	# Step 9: Overlap check
	overlap_hits = _check_overlap(shape, solved, support)
	# Filter out build-system bodies (same as Wall/Roof overlap checks)
	var generic_filtered: Array[Dictionary] = []
	for hit in overlap_hits:
		var hit_body: Node3D = hit.get("collider") as Node3D
		if hit_body == null or not is_instance_valid(hit_body):
			continue
		var _is_gen_build: bool = false
		var _wn_g: Node = hit_body
		while _wn_g != null:
			if _wn_g.is_in_group("build_surface"):
				_is_gen_build = true
				break
			_wn_g = _wn_g.get_parent()
		if _is_gen_build:
			continue
		if hit_body.global_position.y < solved.origin.y - 1.0:
			continue
		generic_filtered.append(hit)
	_diag["overlap_valid"] = generic_filtered.size() == 0
	_diag["overlap_count"] = generic_filtered.size()
	if generic_filtered.size() > 0:
		var hit_obj: PhysicsBody3D = generic_filtered[0].get("collider") as PhysicsBody3D
		if hit_obj != null and is_instance_valid(hit_obj):
			_diag["overlap_object"] = hit_obj.name
		else:
			_diag["overlap_object"] = "?"
		_diag["invalid_reason"] = "OVERLAP: " + str(_diag.get("overlap_object", "?"))
		_diag["error_category"] = "COLLISION_ERROR"
		# new_piece_temp belongs to the reusable solver cache.
		return {"valid": false}

	# new_piece_temp belongs to the reusable solver cache.

	# All checks passed
	_diag["final"] = "VALID"
	if debug_building and ghost != null:
		var mesh_aabb: AABB = AABB()
		var collision_aabb: AABB = AABB()
		var mesh_off: Vector3 = Vector3.ZERO
		for c in ghost.get_children():
			if c is MeshInstance3D:
				mesh_aabb = c.get_aabb()
				mesh_off = c.position
			if c is CollisionShape3D:
				var dbg_col2: CollisionShape3D = c as CollisionShape3D
				if dbg_col2.shape is BoxShape3D:
					var box: BoxShape3D = dbg_col2.shape as BoxShape3D
					collision_aabb = AABB(-box.size * 0.5, box.size)
					mesh_off = c.position
		_diag["mesh_offset"] = mesh_off
		_diag["mesh_aabb_min"] = ghost.global_transform * mesh_aabb.position
		_diag["mesh_aabb_max"] = ghost.global_transform * (mesh_aabb.position + mesh_aabb.size)
		_diag["collision_size"] = collision_aabb.size
		_diag["ghost_global_pos"] = ghost.global_position
	if debug_building and _diag.get("final", "") == "VALID":
		print("=== BUILD VERIFY ===")
		print("  Solved pos: %s" % str(_diag.get("solved_pos", Vector3.ZERO)))
		print("  Ghost pos:  %s" % str(_diag.get("ghost_global_pos", Vector3.ZERO)))
		print("  Socket err: %s" % str(_diag.get("socket_position_error", -1.0)))
		print("  Mesh AABB:  %s -> %s" % [str(_diag.get("mesh_aabb_min", Vector3.ZERO)), str(_diag.get("mesh_aabb_max", Vector3.ZERO))])
		print("  Mesh off:   %s" % str(_diag.get("mesh_offset", Vector3.ZERO)))
		print("  Coll size:  %s" % str(_diag.get("collision_size", Vector3.ZERO)))
		print("  Support:    %s" % str(_diag.get("support_name", "?")))
		print("  Target:     %s at %s" % [str(_diag.get("target_socket_name", "?")), str(_diag.get("target_socket_pos", Vector3.ZERO))])
		print("  Actual:     %s at %s" % [str(_diag.get("new_socket_name", "?")), str(_diag.get("actual_socket_pos", Vector3.ZERO))])
		print("====================")
	return {"valid": true, "socket": socket, "transform": solved}


# ============================================================
# BUILD SYSTEM — GHOST PREVIEW
# ============================================================
func _update_build_preview() -> void:
	if not _pending_build.is_empty():
		if is_instance_valid(ghost):
			_ghost_transform=_build_frame(bool(_pending_build.land))*_pending_build.local_transform
			ghost.global_transform=_ghost_transform
		return
	_update_build_grid()
	if ghost == null:
		return
	var piece_name: String = BUILD_RECIPE_NAMES[selected_piece_index]
	_ensure_ghost_materials()
	var resolved := _resolve_placement(piece_name, aim_point)
	_smart_roof_plan = resolved.get("roof_plan", {})
	_ghost_land = resolved if resolved.get("land",false) else {}
	_update_room_preview()
	var is_valid: bool = bool(resolved.get("valid", false)) and Inventory.recipe_unlocked(piece_name)
	if not Inventory.recipe_unlocked(piece_name):
		_diag["invalid_reason"] = "COMPLETE MISSION TO UNLOCK"
	# Apply material FIRST — before ghost becomes visible — so it never
	# flashes with the wrong color.
	_apply_ghost_material(is_valid)
	_light_ghost(is_valid)
	if is_valid:
		var xform: Transform3D = resolved["transform"]
		_ghost_target_socket = resolved["socket"]
		_ghost_cell = resolved.get("cell", Vector2i(999999, 999999))
		_ghost_support = resolved.get("support", null)
		# Only update ghost transform if it actually changed (prevents jitter)
		var pos_delta: float = (xform.origin - _ghost_transform.origin).length()
		var rot_delta: float = xform.basis.get_euler().distance_to(_ghost_transform.basis.get_euler())
		if pos_delta > 0.001 or rot_delta > 0.001 or not build_valid:
			ghost.global_transform = xform
			_ghost_transform = xform
		ghost.visible = true
		build_valid = true
	else:
		# Still show ghost at aim position in RED so player sees where they're aiming
		_ghost_target_socket = null
		_ghost_cell = Vector2i(999999, 999999)
		_ghost_support = null
		build_valid = false
		# Use the transform from resolved result if available
		var fallback_xform: Transform3D = ghost.global_transform
		if resolved.has("transform"):
			fallback_xform = resolved["transform"]
		elif not _ghost_land.is_empty():
			fallback_xform = Transform3D(Basis(Vector3.UP,build_rotation),aim_point)
		elif piece_name == "Foundation":
			var raft_fb: Node3D = _get_raft_node()
			if raft_fb != null:
				var aim_cell_fb: Vector2i = _world_to_grid(aim_point)
				fallback_xform = _compute_foundation_transform(aim_cell_fb)
		elif piece_name == "Wall" or piece_name == "Door" or piece_name == "Window":
			# Find nearest Foundation/Raft/Wall and snap wall to its edge
			var _wf_fb: Node3D = null
			var _raft_fb: Node3D = _get_raft_node()
			if _raft_fb != null:
				var _best_fb_d: float = Vector2(aim_point.x - _raft_fb.global_position.x, aim_point.z - _raft_fb.global_position.z).length()
				_wf_fb = _raft_fb
				var bp_fb: Node3D = _raft_fb.get_node_or_null("BuiltPieces")
				if bp_fb != null:
					for child in bp_fb.get_children():
						if child is Node3D:
							var _cn_fb: String = _find_piece_name(child)
							if _cn_fb == "Foundation" or _cn_fb == "Wall" \
								or _cn_fb == "Door" or _cn_fb == "Window":
								var _fd_fb: float = Vector2(aim_point.x - child.global_position.x, aim_point.z - child.global_position.z).length()
								if _fd_fb < _best_fb_d:
									_best_fb_d = _fd_fb
									_wf_fb = child
			if _wf_fb != null:
				var _wf_sn: String = _find_piece_name(_wf_fb)
				if _wf_sn == "Foundation" or _wf_sn == "Raft":
					fallback_xform = _compute_wall_transform(_wf_fb, aim_point)
				else:
					# Wall/Door/Window support — snap to nearest edge at deck height
					var deck_y_wfb: float = _get_structural_deck_y()
					var _wfb_pos: Vector3 = Vector3(aim_point.x, deck_y_wfb + 1.25, aim_point.z)
					fallback_xform = Transform3D(Basis(Vector3.UP, build_rotation), _wfb_pos)
		elif piece_name == "Roof":
			# Show roof ghost near the closest Wall top even when invalid
			# Search BuiltPieces (Walls are NOT in _grid_occupancy)
			var roof_fb_wall: Node3D = null
			var roof_fb_dist: float = 4.0  # horizontal search radius
			var raft_fb: Node3D = _get_raft_node()
			if raft_fb != null:
				var bp_fb: Node3D = raft_fb.get_node_or_null("BuiltPieces")
				if bp_fb != null:
					for child in bp_fb.get_children():
						if not (child is Node3D):
							continue
						if _find_piece_name(child) != "Wall":
							continue
						var sn := child.get_node_or_null("BuildSockets")
						if sn == null:
							continue
						for s in sn.get_children():
							if s is BuildSocket and s.name == "Socket_Top" \
								and not s.is_occupied and s.is_compatible("Roof"):
								var flat_sp: Vector3 = _get_flat_support_transform(child) * s.position
								var dx: float = aim_point.x - flat_sp.x
								var dz: float = aim_point.z - flat_sp.z
								var horiz_d: float = sqrt(dx * dx + dz * dz)
								if horiz_d < roof_fb_dist:
									roof_fb_dist = horiz_d
									roof_fb_wall = child
			if roof_fb_wall != null:
				# Compute roof transform at the nearest wall top
				var fb_sn := roof_fb_wall.get_node_or_null("BuildSockets")
				if fb_sn != null:
					for s in fb_sn.get_children():
						if s is BuildSocket and s.name == "Socket_Top" \
							and not s.is_occupied and s.is_compatible("Roof"):
							var roof_scene_fb: PackedScene = build_pieces[selected_piece_index]
							var roof_temp_fb: Node3D = _solver_template(roof_scene_fb)
							var roof_base_fb: BuildSocket = null
							for rs in _get_all_sockets(roof_temp_fb):
								if rs.name == "Socket_Base":
									roof_base_fb = rs
									break
							if roof_base_fb != null:
								fallback_xform = _solve_socket_transform(s, roof_base_fb.position, roof_fb_wall)
							# roof_temp_fb belongs to the reusable solver cache.
							break
		ghost.global_transform = fallback_xform
		ghost.visible = true
	# Material already applied at the top of this function
	if debug_building:
		_update_debug_markers()
	if build_overlay:
		_update_overlay_markers()

func _ensure_ghost_materials() -> void:
	if _ghost_valid_mat == null:
		_ghost_valid_mat = StandardMaterial3D.new()
		_ghost_valid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_valid_mat.albedo_color = Color(0.35, 0.95, 1.0, 0.46)
		_ghost_valid_mat.no_depth_test = true
		_ghost_valid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _ghost_invalid_mat == null:
		_ghost_invalid_mat = StandardMaterial3D.new()
		_ghost_invalid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_invalid_mat.albedo_color = Color(1.0, 0.1, 0.1, 0.85)
		_ghost_invalid_mat.no_depth_test = true
		_ghost_invalid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

## At night the plan glows and lights the place where the piece will go.
var _ghost_lamp: OmniLight3D
func _light_ghost(valid: bool) -> void:
	if not is_instance_valid(_ghost_lamp):
		_ghost_lamp=OmniLight3D.new();_ghost_lamp.name="BuildLamp";_ghost_lamp.omni_range=7.0;_ghost_lamp.shadow_enabled=false;_ghost_lamp.top_level=true;add_child(_ghost_lamp)
	var ocean:=get_tree().get_first_node_in_group("ocean")
	var dark:=float(ocean.get("_last_night")) if ocean!=null else 0.0
	_ghost_lamp.visible=build_mode and dark>.15
	_ghost_lamp.light_energy=1.7*dark
	_ghost_lamp.light_color=Color(.75,.95,1.0) if valid else Color(1.0,.5,.4)
	_ghost_lamp.global_position=ghost.global_position.lerp(camera.global_position,.45)+Vector3.UP*.4

func _apply_ghost_material(valid: bool) -> void:
	if ghost == null:
		return
	var mat: StandardMaterial3D = _ghost_valid_mat if valid else _ghost_invalid_mat
	# Recursively find all MeshInstance3D (may be under MeshPivot)
	var stack: Array[Node] = ghost.get_children()
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			(n as MeshInstance3D).material_override = mat
		elif n is MultiMeshInstance3D:
			(n as MultiMeshInstance3D).material_override = mat
		for c in n.get_children():
			stack.append(c)

# Debug markers: show target socket (blue) and actual ghost socket (yellow)
var _debug_markers_root: Node3D = null
var _debug_target_marker: MeshInstance3D = null
var _debug_actual_marker: MeshInstance3D = null

func _update_debug_markers() -> void:
	if _debug_markers_root == null:
		_debug_markers_root = Node3D.new()
		_debug_markers_root.name = "BuildDebugMarkers"
		get_tree().current_scene.add_child(_debug_markers_root)
		var sphere: SphereMesh = SphereMesh.new()
		sphere.radius = 0.05
		var blue_mat: StandardMaterial3D = StandardMaterial3D.new()
		blue_mat.albedo_color = Color(0.2, 0.4, 1.0)
		blue_mat.no_depth_test = true
		_debug_target_marker = MeshInstance3D.new()
		_debug_target_marker.mesh = sphere
		_debug_target_marker.set_surface_override_material(0, blue_mat)
		_debug_markers_root.add_child(_debug_target_marker)
		var yellow_mat: StandardMaterial3D = StandardMaterial3D.new()
		yellow_mat.albedo_color = Color(1.0, 1.0, 0.0)
		yellow_mat.no_depth_test = true
		_debug_actual_marker = MeshInstance3D.new()
		_debug_actual_marker.mesh = sphere
		_debug_actual_marker.set_surface_override_material(0, yellow_mat)
		_debug_markers_root.add_child(_debug_actual_marker)
	if _ghost_target_socket != null and _debug_target_marker != null:
		var flat_sf: Transform3D = _get_flat_support_transform(_ghost_target_socket.get_parent_piece())
		var tpos: Vector3 = flat_sf * _ghost_target_socket.position
		_debug_target_marker.global_position = tpos
		_debug_target_marker.visible = true
	else:
		if _debug_target_marker != null:
			_debug_target_marker.visible = false
	if ghost != null and ghost.visible and _debug_actual_marker != null:
		var new_socket_name: String = str(_diag.get("new_socket_name", ""))
		var sockets: Array[BuildSocket] = _get_all_sockets(ghost)
		for gs in sockets:
			if gs.name == new_socket_name:
				_debug_actual_marker.global_position = gs.global_position
				_debug_actual_marker.visible = true
				return
			_debug_actual_marker.visible = false
	else:
		if _debug_actual_marker != null:
			_debug_actual_marker.visible = false

# ============================================================
# BUILD OVERLAY — footprint samples + support ratio (F3)
# ============================================================
var _overlay_markers_root: Node3D = null
var _overlay_cells: Array[MeshInstance3D] = []
var _overlay_labels: Array[Label3D] = []
var _overlay_mat_green: StandardMaterial3D = null
var _overlay_mat_orange: StandardMaterial3D = null
var _overlay_mat_red: StandardMaterial3D = null

func _ensure_overlay_markers(count: int) -> void:
	if _overlay_markers_root == null or not is_instance_valid(_overlay_markers_root):
		_overlay_markers_root = Node3D.new()
		_overlay_markers_root.name = "BuildOverlayMarkers"
		get_tree().current_scene.add_child(_overlay_markers_root)
		_overlay_cells.clear()
		_overlay_labels.clear()
	if _overlay_mat_green == null:
		_overlay_mat_green = StandardMaterial3D.new()
		_overlay_mat_green.albedo_color = Color(0.1, 1.0, 0.1, 0.65)
		_overlay_mat_green.no_depth_test = true
		_overlay_mat_green.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _overlay_mat_orange == null:
		_overlay_mat_orange = StandardMaterial3D.new()
		_overlay_mat_orange.albedo_color = Color(1.0, 0.65, 0.1, 0.65)
		_overlay_mat_orange.no_depth_test = true
		_overlay_mat_orange.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _overlay_mat_red == null:
		_overlay_mat_red = StandardMaterial3D.new()
		_overlay_mat_red.albedo_color = Color(1.0, 0.1, 0.1, 0.65)
		_overlay_mat_red.no_depth_test = true
		_overlay_mat_red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	while _overlay_cells.size() < count:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 0.04, 1.0)
		m.mesh = box
		# Cell box sits ON the sample point (bottom face at the sample height)
		m.position = Vector3(0, 0.02, 0)
		_overlay_markers_root.add_child(m)
		_overlay_cells.append(m)
		var lab := Label3D.new()
		lab.font_size = 48
		lab.outline_size = 10
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.no_depth_test = true
		lab.pixel_size = 0.004
		lab.position = Vector3(0, 0.18, 0)
		lab.modulate = Color(1, 1, 1)
		_overlay_markers_root.add_child(lab)
		_overlay_labels.append(lab)

func _clear_overlay_markers() -> void:
	if _overlay_markers_root != null and is_instance_valid(_overlay_markers_root):
		_overlay_markers_root.queue_free()
	_overlay_markers_root = null
	_overlay_cells.clear()
	_overlay_labels.clear()

# Support percentage for one sample point: measure the gap between the sample
# height and the build surface directly below it (0% when nothing is found).
func _overlay_sample_percent(pos: Vector3, fallback: float) -> float:
	var space_state := get_world_3d().direct_space_state
	var ray_origin: Vector3 = pos + Vector3.UP * 1.0
	var ray_end: Vector3 = pos + Vector3.DOWN * 3.0
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collision_mask = 1
	query.exclude = _support_ray_excludes()
	var hit := space_state.intersect_ray(query)
	if hit:
		var hb: Node3D = hit.collider as Node3D
		if _is_build_surface(hb):
			var gap: float = pos.y - hit.position.y
			# Sample sits right on the surface -> 100%; gap up to 0.3m scales down.
			var pct: float = clampf(1.0 - (gap - 0.02) / 0.3, 0.0, 1.0)
			if pct >= 0.99:
				return 100.0
			return pct * 100.0
	return 0.0 if fallback < 0.5 else 100.0

# Per-cell support percentage for every recorded sample position. Used by both
# the overlay grid labels and the HUD ratio so they always agree.
func _overlay_sample_percents(positions: Array, supported: Array) -> Array:
	var out: Array = []
	for i in positions.size():
		var is_sup: bool = bool(supported[i]) if i < supported.size() else false
		out.append(_overlay_sample_percent(positions[i], 100.0 if is_sup else 0.0))
	return out

func _update_overlay_markers() -> void:
	if _overlay_markers_root != null and is_instance_valid(_overlay_markers_root):
		for m in _overlay_cells:
			m.visible = false
		for l in _overlay_labels:
			l.visible = false
	if not build_mode or not build_overlay:
		return
	var positions: Array = _diag.get("sample_positions", [])
	var supported: Array = _diag.get("sample_supported", [])
	if positions.is_empty():
		return
	# INVALID resolves leave the ghost at its fallback spot (e.g. deck height)
	# while the recorded samples came from a different solve — recenter the
	# grid on the ghost's VISIBLE position so the overlay always shows where
	# the player actually sees the preview. Valid resolves already sample the
	# correct solve position, so no offset (the ghost may report a stale
	# transform for AnimatableBody3D in the same frame).
	var offset: Vector3 = Vector3.ZERO
	if not build_valid and ghost != null and is_instance_valid(ghost) and positions.size() > 0:
		var sample_origin: Vector3 = positions[0]
		var first_in_ghost_local: Vector3 = ghost.global_transform.affine_inverse() * sample_origin
		if first_in_ghost_local.length() < 3.0:
			offset = ghost.global_position - sample_origin
	var _overlay_percents: Array = _overlay_sample_percents(positions, supported)
	_ensure_overlay_markers(positions.size())
	var cell_size: float = float(_diag.get("footprint_cell_size", FOUNDATION_WIDTH * 0.5))
	for i in positions.size():
		var m: MeshInstance3D = _overlay_cells[i]
		var lab: Label3D = _overlay_labels[i]
		m.global_position = positions[i] + offset
		# Reorient the cell box so it lies flat on the surface (axis-aligned
		# on X/Z, no pitch/roll — grid stays level even over waves)
		m.global_basis = Basis(Vector3.UP, 0.0)
		(m.mesh as BoxMesh).size = Vector3(cell_size, 0.04, cell_size)
		var percents: Array = _overlay_percents
		var pct: float = 0.0
		if i < percents.size():
			pct = percents[i]
		# Cell COLOR follows the placement verdict (green = will build, red =
		# won't), so the overlay never contradicts the build system. The % label
		# still shows the actual surface coverage under that cell.
		if build_valid:
			m.set_surface_override_material(0, _overlay_mat_green)
		else:
			m.set_surface_override_material(0, _overlay_mat_red)
		m.visible = true
		lab.global_position = positions[i] + Vector3.UP * 0.22
		lab.text = "%d%%" % int(roundf(pct))
		lab.visible = true

func _overlay_hud_text() -> String:
	if not build_mode or not build_overlay:
		return ""
	var d: String = ""
	var positions: Array = _diag.get("sample_positions", [])
	var supported: Array = _diag.get("sample_supported", [])
	var tot: int = positions.size()
	var force_red: bool = not build_valid and str(_diag.get("invalid_reason", "")) not in ["", "NO SUPPORT SURFACE", "INSUFFICIENT SUPPORT"]
	d += "\n--- BUILD OVERLAY ---"
	if tot > 0:
		if force_red:
			var sup: int = int(_diag.get("footprint_supported", 0))
			d += "\nSamples: %d/%d supported (%.0f%%)  [placement %s]" % [sup, tot, float(_diag.get("footprint_ratio", 0.0)) * 100.0, str(_diag.get("invalid_reason", "?"))]
		else:
			var percents: Array = _overlay_sample_percents(positions, supported)
			var sum: float = 0.0
			for p in percents:
				sum += p
			var avg: float = sum / percents.size() if percents.size() > 0 else 0.0
			d += "\nCoverage: %.0f%%  (%d cells, 100%% = fully on surface)" % [avg, tot]
	else:
		d += "\nNo footprint samples for this piece"
	if _diag.has("center_supported"):
		d += "\nCenter ray: " + _yn(_diag.get("center_supported", false))
	if _diag.has("bottom_height") and _diag.has("foundation_height"):
		d += "\nBottom: %.3f  Surface: %.3f" % [_diag.get("bottom_height", 0.0), _diag.get("foundation_height", 0.0)]
	if _diag.has("wall_edge") and str(_diag.get("wall_edge", "")) != "":
		d += "\nEdge/Socket: " + str(_diag.get("wall_edge", "?"))
	if _diag.has("wall_foundation"):
		d += "\nSurface piece: " + str(_diag.get("wall_foundation", "?"))
	return d

# ============================================================
# BUILD SYSTEM — TRY BUILD (CONFIRM)
# ============================================================
## Lock the visible candidate while hands assemble it, then revalidate and
## spend once. Cancelling, leaving reach or changing selection costs nothing.
func _begin_build_action() -> void:
	if not _pending_build.is_empty():return
	var name2: String=BUILD_RECIPE_NAMES[selected_piece_index]
	if not build_valid or not Inventory.can_afford(name2):
		_try_build()
		return
	var raft := _get_raft_node()
	if raft==null:return
	var on_land := not _ghost_land.is_empty()
	var frame := _build_frame(on_land)
	var tiles: int = _ghost_land.get("tiles",[0]).size() if on_land else _smart_roof_plan.get("transforms",[]).size() if name2=="Roof" else 1
	if tiles>1 and not Inventory.infinite:
		var costs := {}
		for item in Inventory.recipe_cost(name2):costs[item]=int(Inventory.recipe_cost(name2)[item])*tiles
		if not Inventory.has_cost(costs):
			_hud_toast("NEED MATERIALS FOR %d ROOF TILES"%tiles);return
	var locked_support: Node3D = _ghost_support if is_instance_valid(_ghost_support) else aim_collider
	var seconds:=6.0 if name2 in ["WindGenerator","ElectricPurifier","RescueRadio"] else .75
	_pending_build={"time":0.0,"index":selected_piece_index,"collider":locked_support,
		"seconds":seconds,
		"land":on_land,
		"point":frame.affine_inverse()*aim_point,"normal":aim_normal,"distance":aim_distance,
		"ray_origin":frame.affine_inverse()*camera.global_position,"ray_direction":frame.basis.inverse()*-camera.global_basis.z,
		"rotation":build_rotation,"pitch":build_rotation_x,
		"local_transform":frame.affine_inverse()*_ghost_transform}
	play_action("assemble_electronics" if seconds>1.0 else "build",seconds,_ghost_transform.origin,name2)
	_action.get("_label").text="ASSEMBLING "+name2.to_upper()+ (" · %d TILES"%tiles if tiles>1 else "")

## Pieces on the raft ride with it; pieces on land stay where the world is.
func _build_frame(on_land: bool) -> Transform3D:
	if on_land: return Transform3D.IDENTITY
	var raft := _get_raft_node()
	return raft.global_transform if raft!=null else Transform3D.IDENTITY

func _tick_build_action(delta: float) -> void:
	if _pending_build.is_empty():return
	var hud := get_node_or_null("CanvasLayer/SurvivalHUD")
	var cancelled := not build_mode or selected_piece_index!=int(_pending_build.index)
	if hud!=null and bool(hud.call("gameplay_input_blocked")):cancelled=true
	var raft := _get_raft_node()
	if raft==null or not is_instance_valid(_pending_build.collider):cancelled=true
	if cancelled:
		_pending_build.clear();_action.call("stop");_hud_toast("BUILD CANCELLED · MATERIALS KEPT");return
	_pending_build.time=float(_pending_build.time)+delta
	if float(_pending_build.time)<float(_pending_build.get("seconds",.75)):return
	var saved := _pending_build.duplicate();_pending_build.clear()
	var frame := _build_frame(bool(saved.land))
	var placement: Vector3=frame*(saved.point as Vector3)
	# A sky ray can end hundreds of metres away while its fitted ceiling is
	# directly overhead. Reach belongs to the locked, visible building piece.
	var fitted: Vector3=frame*(saved.local_transform as Transform3D).origin
	if not fitted.is_finite() or global_position.distance_to(fitted)>PICKUP_RANGE+4.0:
		_hud_toast("BUILD CANCELLED · OUT OF REACH");return
	var old_aim := [aim_point,aim_normal,aim_collider,aim_distance,aim_valid]
	var old_rotation:=Vector2(build_rotation,build_rotation_x)
	build_rotation=float(saved.rotation);build_rotation_x=float(saved.pitch)
	aim_point=fitted if BUILD_RECIPE_NAMES[selected_piece_index]=="Roof" and not saved.land else placement
	aim_normal=saved.normal
	aim_collider=saved.collider
	aim_distance=float(saved.distance)
	aim_valid=true
	_placement_ray_override = {"origin":frame*(saved.ray_origin as Vector3),"direction":frame.basis*(saved.ray_direction as Vector3)}
	_update_build_preview()
	_timed_build_commit=true
	_try_build()
	_timed_build_commit=false
	_placement_ray_override.clear()
	build_rotation=old_rotation.x;build_rotation_x=old_rotation.y
	aim_point=old_aim[0]
	aim_normal=old_aim[1]
	aim_collider=old_aim[2]
	aim_distance=old_aim[3]
	aim_valid=old_aim[4]

func _try_build() -> void:
	if not build_valid:
		_hud_toast("CAN'T PLACE HERE: " + str(_diag.get("invalid_reason", "AIM AT A SUPPORTED SPACE")))
		return
	var piece_name: String = BUILD_RECIPE_NAMES[selected_piece_index]
	if not _ghost_land.is_empty():
		_build_on_land(piece_name)
		return
	if piece_name in ["PlanterPot","PlanterBox","TreePot"]:
		var final_planter_spot := _resolve_placement(piece_name,aim_point)
		if not final_planter_spot.get("valid",false):
			build_valid = false
			_hud_toast("CAN'T PLACE HERE: "+str(_diag.get("invalid_reason","AIM AT A FOUNDATION OR ROOF TOP")))
			return
		_ghost_transform = final_planter_spot.transform
		_ghost_support = final_planter_spot.support
	if piece_name == "Roof" and not _smart_roof_plan.is_empty():
		_build_smart_roof()
		return
	if not _ghost_transform.origin.is_finite() or not _ghost_transform.basis.is_finite():
		_hud_toast("INVALID BUILD POSITION")
		return
	# The placement solver owns grid, support and overlap validation. Some
	# supported pieces intentionally use a deck point instead of a socket.
	if not Inventory.recipe_unlocked(piece_name):
		_hud_toast("LOCKED · FINISH YOUR CURRENT MISSION FIRST")
		return
	if not Inventory.can_afford(piece_name):
		var needed: PackedStringArray = []
		for material in Inventory.recipe_cost(piece_name):
			var missing: int = int(Inventory.recipe_cost(piece_name)[material]) - Inventory.total(material)
			if missing > 0:
				needed.append("%d %s" % [missing, material])
		_hud_toast("NEED " + ", ".join(needed))
		return
	var raft: Node3D = _get_raft_node()
	if raft == null:
		return
	var scene: PackedScene = build_pieces[selected_piece_index]
	if scene == null:
		return
	var piece := scene.instantiate() as Node3D
	if piece == null:
		return
	var spent_cost := Inventory.recipe_cost(piece_name)
	if piece_name=="ElectricLamp" and spent_cost.has("ElectricLamp"):
		var electronics:=get_node("PortableElectronics")
		piece.set("led_battery",float(electronics.charge.ElectricLamp));piece.set("led_cell",bool(electronics.installed.ElectricLamp))
		piece.set("enabled",bool(electronics.enabled.ElectricLamp));piece.set("automatic_night",false)
		piece.set("fault",str(electronics.faults.ElectricLamp));piece.set("fault_after",float(electronics.fault_after.ElectricLamp))
	if not Inventory.craft(piece_name):
		piece.free()
		return
	# Give every placed piece a unique name — Godot auto-renames duplicate
	# children to "@AnimatableBody3D@n" (class name based), which breaks the
	# name-based piece detection (_find_piece_name etc.) for every piece after
	# the first of its type.
	piece.name = "%s_%d" % [piece_name, piece.get_instance_id()]
	piece.set_meta("construction_cost",spent_cost)
	# ALWAYS parent under the actual raft — NOT the socket's parent_raft.
	# When building from a Foundation, get_parent_raft() returns the Foundation
	# (it is in build_surface group). Parenting there causes the piece local
	# transform to be relative to the Foundation, not the raft, shifting the
	# final world position by the Foundation's offset.
	var container: Node = raft.get_node_or_null("BuiltPieces")
	if container == null:
		container = Node3D.new()
		container.name = "BuiltPieces"
		raft.add_child(container)
	# Disable ALL collision shapes BEFORE adding to tree to prevent pushing the
	# player (some pieces have several, e.g. stairs steps)
	var piece_cols: Array[Node] = piece.find_children("*", "CollisionShape3D", true, false)
	for _pc in piece_cols:
		(_pc as CollisionShape3D).disabled = true
	# Set the piece's transform BEFORE add_child so the physics body enters the
	# space already placed. Setting global_transform right after add would be
	# overwritten by the physics sync for script-animated bodies (e.g. the
	# Door's _physics_process), snapping the piece back to the raft origin.
	# Use the EXACT candidate cell from preview — never recompute from
	# world position, which can drift between preview and E press frames.
	var cell: Vector2i = _ghost_cell
	if cell == Vector2i(999999, 999999):
		# Fallback: recompute from ghost world transform
		var flat_xf: Transform3D = _get_flat_support_transform(raft)
		var inv_xf: Transform3D = flat_xf.affine_inverse()
		var local_pos: Vector3 = inv_xf * _ghost_transform.origin
		cell = Vector2i(int(roundf(local_pos.x / FOUNDATION_WIDTH)), int(roundf(local_pos.z / FOUNDATION_DEPTH)))
	# Place piece — use ghost transform for non-foundations (walls etc.)
	if piece_name == "Foundation":
		# Grid-based: exact formula from cell coordinates
		var raft_local_pos: Vector3 = Vector3(cell.x * FOUNDATION_WIDTH, 0.0, cell.y * FOUNDATION_DEPTH)
		var raft_local_basis: Basis = Basis(Vector3.UP, snappedf(build_rotation, PI / 2.0))
		piece.transform = Transform3D(raft_local_basis, raft_local_pos)
	else:
		# Wall/other: use the ghost's preview transform, converted to raft-local
		piece.transform = raft.global_transform.affine_inverse() * _ghost_transform
	container.add_child(piece)
	if piece_name=="ElectricLamp":piece.call("advance",0.0)
	# Re-enable collision after physics frame settles (prevents pushing player)
	for _pc in piece_cols:
		(_pc as CollisionShape3D).set_deferred("disabled", false)
	piece.add_to_group("build_surface")
	get_node("SurvivalProgression").call("record", "build:" + piece_name)
	# Link sockets if available (walls use direct transform, no socket)
	if _ghost_target_socket != null:
		_ghost_target_socket.occupy(piece)
		_link_reciprocal_socket(piece, _ghost_target_socket)
	# Register in grid (only foundations — walls/other are edge attachments)
	if piece_name == "Foundation":
		_grid_register(cell, piece)
	# Register buoyancy sample
	var sample: Node = piece.get_node_or_null("SampleMarker")
	if sample == null:
		sample = piece.get_node_or_null("F1")
	if sample != null and raft.has_method("register_sample_point"):
		raft.register_sample_point(sample)
	# Persist the new structure (with infinite resources, craft() never emits
	# `changed`, so the autosave would otherwise never fire for buildings).
	_queue_save()
	if debug_building:
		print("[BUILD] === PRE-BUILD SNAPSHOT ===")
		print("  Preview cell: %s" % str(_ghost_cell))
		print("  Preview world: %s" % str(_ghost_transform.origin))
		print("  Preview socket: %s" % str(_ghost_target_socket.name) if _ghost_target_socket != null else "NULL")
		print("[BUILD] === POST-BUILD SNAPSHOT ===")
		print("  Built cell: %s" % str(cell))
		print("  Piece world: %s" % str(piece.global_position))
		print("  Piece local: %s" % str(piece.position))
		print("  Cell match: %s" % str(_ghost_cell == cell))
		var pos_err: float = piece.global_position.distance_to(_ghost_transform.origin)
		print("  Position error: %.4fm" % pos_err)
		print("[BUILD] Placed %s at cell %s" % [piece_name, str(cell)])
		print("[BUILD] Grid occupancy: %d pieces" % _grid_occupancy.size())
		for key in _grid_occupancy:
			var p: Node3D = _grid_occupancy[key] as Node3D
			var pname: String
			if p != null and is_instance_valid(p):
				pname = p.name
			else:
				pname = "NULL"
			print("  %s -> %s" % [str(key), pname])
	_hud_toast(("FISHING NET" if piece_name=="FishingNet" else "SALVAGED LED" if piece_name=="ElectricLamp" else piece_name.to_upper()) + " BUILT · PLACED")
	if not _timed_build_commit:play_world_sfx(CONTACT_AUDIO.pick("hammer"))
	_update_build_preview()

## Pays for and places what the land solver fitted (one roof action may fill a
## whole room). Nothing is spent for a tile that cannot be made.
func _build_on_land(piece_name: String) -> void:
	var answer := _ghost_land
	if not Inventory.recipe_unlocked(piece_name):
		_hud_toast("LOCKED · FINISH YOUR CURRENT MISSION FIRST");return
	var spots: Array = answer.get("tiles",[_ghost_transform])
	var scene: PackedScene = build_pieces[BUILD_RECIPE_NAMES.find(piece_name)]
	var land := get_node("LandBuilder")
	var placed := 0
	for spot: Transform3D in spots:
		var cost: Dictionary = Inventory.recipe_cost(piece_name)
		if not Inventory.can_afford(piece_name):
			var needed: PackedStringArray = []
			for material in cost:
				var missing: int = int(cost[material])-Inventory.total(material)
				if missing>0: needed.append("%d %s"%[missing,material])
			_hud_toast("NEED "+", ".join(needed))
			break
		var piece := scene.instantiate() as Node3D
		if piece_name=="ElectricLamp" and cost.has("ElectricLamp"):
			var electronics:=get_node("PortableElectronics")
			piece.set("led_battery",float(electronics.charge.ElectricLamp));piece.set("led_cell",bool(electronics.installed.ElectricLamp))
			piece.set("enabled",bool(electronics.enabled.ElectricLamp));piece.set("automatic_night",false)
			piece.set("fault",str(electronics.faults.ElectricLamp));piece.set("fault_after",float(electronics.fault_after.ElectricLamp))
		if not Inventory.craft(piece_name):
			piece.free();break
		piece.name = "%s_%d" % [piece_name, piece.get_instance_id()]
		piece.set_meta("construction_cost",cost)
		if piece_name=="BunkerRoom":land.underground.dig(answer.home,piece,spot)
		else:answer.home=land.place(piece,spot,answer)
		get_node("SurvivalProgression").call("record","build:"+piece_name)
		placed += 1
	if placed==0:return
	_queue_save()
	_hud_toast(piece_name.capitalize().to_upper()+(" BUILT · %d TILES"%placed if placed>1 else " BUILT"))
	if not _timed_build_commit:play_world_sfx(CONTACT_AUDIO.pick("hammer"))
	_update_build_preview()

func _link_reciprocal_socket(new_piece: Node3D, parent_socket: BuildSocket) -> void:
	var best: BuildSocket = null
	var best_dist: float = 0.35
	var pp: Node3D = parent_socket.get_parent_piece()
	var fp: Transform3D = _get_flat_support_transform(pp) if pp != null else Transform3D()
	var pfp: Vector3 = fp * parent_socket.position
	for s in _get_all_sockets(new_piece):
		var d: float = s.global_position.distance_to(pfp)
		if d < best_dist:
			best_dist = d
			best = s
	if best != null:
		var parent_piece_of_socket := parent_socket.get_parent_piece()
		best.occupy(parent_piece_of_socket if parent_piece_of_socket != null else new_piece)# ============================================================
# BUILD SYSTEM — EDIT SYSTEM
# ============================================================
const RECIPE_REFUND := {
	"SeedDryingTray":{"Wood":3,"Rope":1},
	"StorageBox": {"Wood":8,"Screw":4},
	"BoatWorkshop":{"Wood":8,"Rope":2},
	"CookingSetup": {"Wood":8,"Stone":4,"Metal":2},
	"WallTorch": {"Wood":2,"Rope":1},
	"SandFilter": {"Wood":6,"Sand":4,"Sponge":2,"Plastic":2},
	"CargoCrate": {"Wood": 6, "Rope": 2, "Metal": 1},
	"HalfWall": {"Wood": 4, "Rope": 1},
	"Foundation": {"Wood": 5},
	"Wall": {"Wood": 8, "Rope": 1},
	"Roof": {"Wood": 8, "Rope": 1},
	"Stairs": {"Wood": 6, "Rope": 1},
	"Door": {"Wood": 4, "Rope": 1},
	"Window": {"Wood": 3, "Plastic": 1},
	"PlanterPot": {"Wood": 4},
	"PlanterBox": {"Wood": 6},
	"TreePot": {"Wood": 8, "Rope": 1},
	"Bonfire": {"Wood": 8, "Stone": 4},
	"RainCollector": {"Wood": 6, "Barrel": 1, "Rope": 2},
	"WaterPurifier": {"Metal": 4, "Stone": 3, "Plastic": 2},
	"WindGenerator": {"Wood":8,"Metal":4,"Screw":4,"Wire":2,"Motor":1,"Battery":1},
	"ElectricLamp": {"Metal": 2, "Plastic": 2},
	"ElectricPurifier": {"Metal": 8, "Plastic": 5, "Rope": 2},
	"RescueRadio": {"Metal": 10, "Plastic": 6, "Rope": 2},
	"ModernFloor": {"Stone":4,"Sand":2},
	"ModernWall": {"Stone":4,"Sand":2,"Wood":2},
	"GlassWall": {"Sand":4,"Metal":2},
	"ModernDoor": {"Sand":3,"Metal":2},
	"ModernRoof": {"Stone":4,"Sand":2},
	"ModernStairs": {"Wood":5,"Metal":2},
	"BunkerHatch": {"Stone":6,"Metal":4},
	"BunkerRoom": {"Stone":8,"Wood":4},
	"WaterTank": {"Plastic":6,"Metal":2},
}



# Walk up the node hierarchy to find a node with BuildSockets (a building piece).
func _find_editable_target(collider: Node3D) -> Node3D:
	var current: Node = collider
	for _i in range(5):
		if current == null:
			break
		if current is Node3D and current.get_node_or_null("BuildSockets") != null:
			if current.name == "Raft" or current.is_in_group("raft"):
				return null
			if current == ghost or current.name.begins_with("BunkerRoom") and current.position.is_zero_approx():
				return null
			return current as Node3D
		current = current.get_parent()
	return null

# Handle double-click detection for edit mode pickup.
func _handle_double_click_edit() -> void:
	if not aim_valid or aim_collider == null:
		return
	var target := _find_editable_target(aim_collider)
	var now := Time.get_ticks_msec() / 1000.0
	if target != null and _last_clicked_piece == target and (now - _last_click_time) <= DOUBLE_CLICK_TIME:
		# Same piece clicked twice within time — PICK UP
		_start_edit(target)
		_last_clicked_piece = null
		_last_click_time = 0.0
	else:
		# First click or different piece — store and wait
		_last_clicked_piece = target
		_last_click_time = now

# Start editing a building piece.
func _start_edit(target: Node3D) -> void:
	if not is_instance_valid(target) or _editing != null: return
	_ensure_ghost_materials()
	_editing = target
	_edit_original_transform = target.global_transform
	_edit_original_local_transform = target.transform
	_edit_socket_snapshot.clear()
	_edit_target_socket = null
	var raft_for_rotation := _get_raft_node()
	build_rotation = target.rotation.y if raft_for_rotation != null and not get_node("LandBuilder").owns(target) else target.global_rotation.y
	build_rotation_x = 0.0
	_edit_on_land = get_node("LandBuilder").owns(target)
	_edit_original_cell = Vector2i(999999,999999) if _edit_on_land else _world_to_grid(target.global_position)
	_edit_valid = false
	_edit_candidate_transform = target.global_transform
	_edit_candidate_cell = _edit_original_cell
	# Disable ALL collision shapes so the piece doesn't block itself while it is
	# dragged (a Door's leaf collider lives on its own child body).
	for c: Node in target.find_children("*", "CollisionShape3D", true, false):
		c.set_meta("edit_collision_disabled",(c as CollisionShape3D).disabled)
		(c as CollisionShape3D).disabled = true
	# Unregister from grid — its cell is now free for candidate evaluation
	if _piece_name_from_node(target) == "Foundation" and not _edit_on_land:
		_grid_unregister(_edit_original_cell)
	# Free sockets this piece occupies
	for s in _get_all_sockets(target):
		if s.is_occupied:
			_edit_socket_snapshot.append({"socket":s,"piece":s.occupying_piece})
			s.free_socket()
	# Free support sockets that reference this piece (siblings in BuiltPieces)
	var raft: Node3D = _get_raft_node()
	if raft != null:
		var bp: Node3D = raft.get_node_or_null("BuiltPieces")
		if bp != null:
			for sibling in bp.get_children():
				if sibling == target or not (sibling is Node3D):
					continue
				if sibling.get_node_or_null("BuildSockets") == null:
					continue
				for s in _get_all_sockets(sibling):
					if s.is_occupied and s.occupying_piece == target:
						_edit_socket_snapshot.append({"socket":s,"piece":target})
						s.free_socket()
	# Apply transparent preview material
	_set_edit_color(_ghost_valid_mat)
	if ghost:
		ghost.visible = false

# Called every frame while editing — update the preview position.
func _update_edit_follow() -> void:
	if not is_instance_valid(_editing):
		_editing = null
		return
	var resolved := _resolve_placement(_piece_name_from_node(_editing), aim_point)
	_edit_valid = bool(resolved.get("valid", false))
	_edit_land = resolved
	# A piece belongs to the raft or to the land; it is not carried across.
	if _edit_on_land != bool(resolved.get("land",false)):
		_edit_valid = false
		_diag["invalid_reason"] = "KEEP IT ON THE LAND" if _edit_on_land else "KEEP IT ON THE RAFT"
	_edit_target_socket = resolved.get("socket", null) if _edit_valid else null
	_edit_candidate_cell = resolved.get("cell", Vector2i(999999,999999))
	if resolved.has("transform"):
		_edit_candidate_transform = resolved.transform
		_editing.global_transform = _edit_candidate_transform
	_set_edit_color(_ghost_valid_mat if _edit_valid else _ghost_invalid_mat)
	if is_instance_valid(ghost): ghost.visible = false

# Confirm edit: place the building at the preview position.
func _confirm_edit() -> void:
	if not is_instance_valid(_editing):
		_editing = null
		return
	# Recheck the exact aim on PLACE; a stale green preview cannot be committed.
	_update_edit_follow()
	if not _edit_valid:
		_hud_toast(str(_diag.get("invalid_reason", "AIM AT A CLEAR SUPPORTED PLACE")))
		return
	var piece := _editing
	if _edit_on_land or _edit_land.get("land",false):
		_confirm_land_edit(piece);return
	piece.global_transform = _edit_candidate_transform
	if _piece_name_from_node(piece) == "Foundation":
		_grid_register(_edit_candidate_cell, piece)
	if is_instance_valid(_edit_target_socket):
		_edit_target_socket.occupy(piece)
		_link_reciprocal_socket(piece, _edit_target_socket)
	_finish_edit()
	_hud_toast("PIECE MOVED")

# Cancel uses the raft-local snapshot, even if the raft sailed while editing.
func _cancel_edit() -> void:
	if not is_instance_valid(_editing):
		_editing = null
		return
	_editing.transform = _edit_original_local_transform
	if _piece_name_from_node(_editing) == "Foundation" and not _edit_on_land:
		_grid_register(_edit_original_cell, _editing)
	for link in _edit_socket_snapshot:
		if is_instance_valid(link.socket) and is_instance_valid(link.piece):
			link.socket.occupy(link.piece)
	_finish_edit()

func _confirm_land_edit(piece: Node3D) -> void:
	var land := get_node("LandBuilder")
	var before := land.owner_of(piece) as Node3D
	var from: Vector3 = before.global_transform*_edit_original_local_transform.origin
	var answer := _edit_land
	_finish_edit()
	if answer.get("home") != before:
		piece.get_parent().remove_child(piece)
		land.place(piece,_edit_candidate_transform,answer)
		land.tidy(before)
	else:
		piece.global_transform = _edit_candidate_transform
		land.settle(piece)
	if piece.name.begins_with("BunkerHatch"): land.underground.hatch_moved(from,piece.global_position)
	_queue_save()
	_hud_toast("PIECE MOVED")

func _finish_edit() -> void:
	var piece := _editing
	for c: CollisionShape3D in piece.find_children("*", "CollisionShape3D", true, false):
		c.set_deferred("disabled", bool(c.get_meta("edit_collision_disabled", false)))
		c.remove_meta("edit_collision_disabled")
	_apply_building_color(piece)
	_editing = null
	_edit_valid = false
	_edit_target_socket = null
	_edit_socket_snapshot.clear()
	if piece.has_method("refresh"): piece.call("refresh")
	_queue_save()
	if build_mode and is_instance_valid(ghost):
		ghost.visible = true
		_update_build_preview()

# Remove the edited building and refund resources.
func _remove_editing() -> void:
	if _editing == null or not is_instance_valid(_editing):
		_editing = null
		return
	if _editing.has_method("empty") and not _editing.empty():
		var contents_hint:="COLLECT THE FISH BEFORE REMOVING THE NET" if _piece_name_from_node(_editing)=="FishingNet" else "COLLECT THE DRY SEEDS BEFORE REMOVING THE TRAY" if _piece_name_from_node(_editing)=="SeedDryingTray" else "EMPTY THE STORAGE BOX BEFORE REMOVING IT"
		_hud_toast(contents_hint);return
	var running_job := _editing.get_node_or_null("StationJob")
	if running_job!=null and not running_job.job.is_empty():
		_hud_toast("LET THE STATION FINISH BEFORE REMOVING IT");return
	var land := get_node("LandBuilder")
	var land_home := land.owner_of(_editing) as Node3D
	if land_home != null:
		if _editing.name.begins_with("BunkerHatch"):
			_editing.transform = _edit_original_local_transform
			if land.underground.hatch_in_use(_editing):
				_hud_toast("EMPTY THE BUNKER BEFORE CLOSING IT");return
			land.underground.fill_in(_editing)
		var moved := _editing.transform
		_editing.transform = _edit_original_local_transform
		if land.depends_on(_editing):
			_editing.transform = moved
			_hud_toast("SOMETHING STANDS ON THIS · REMOVE THAT FIRST");return
	var building_name := _editing.name
	var refund: Dictionary = {}
	for recipe_name in RECIPE_REFUND:
		if building_name.begins_with(recipe_name):
			refund = RECIPE_REFUND[recipe_name]
			break
	if _editing.has_meta("construction_cost"):
		refund=_editing.get_meta("construction_cost").duplicate()
	if not Inventory.can_store_rewards(refund):
		_hud_toast("BAG FULL  •  CLEAR SPACE BEFORE REMOVING")
		return
	# The original cell was freed on pickup. The red preview may now be over
	# another foundation, so removal must never unregister that target cell.
	# Free support sockets that reference this piece
	var raft: Node3D = _get_raft_node()
	if raft != null:
		var bp: Node3D = raft.get_node_or_null("BuiltPieces")
		if bp != null:
			for sibling in bp.get_children():
				if sibling == _editing or not (sibling is Node3D):
					continue
				if sibling.get_node_or_null("BuildSockets") == null:
					continue
				for s in _get_all_sockets(sibling):
					if s.is_occupied and s.occupying_piece == _editing:
						s.free_socket()
	# Refund the exact recipe cost after confirming the inventory can hold it.
	if _piece_name_from_node(_editing)=="ElectricLamp" and refund.has("ElectricLamp"):
		get_node("PortableElectronics").store_led(_editing)
	for item in refund:
		Inventory.add(str(item), int(refund[item]))
	_editing.queue_free()
	_editing = null
	_edit_valid = false
	if land_home != null:
		if land_home.kind == "bunker": land.underground.rebuild(land_home)
		land.tidy(land_home)
	_queue_save()
	# If still in build mode, restore ghost visibility
	if build_mode and ghost != null:
		ghost.visible = true
		_update_build_preview()

func _set_edit_color(mat: StandardMaterial3D) -> void:
	if _editing == null:
		return
	var stack: Array[Node] = _editing.get_children()
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			if not n.has_meta("edit_original_override"):n.set_meta("edit_original_override",{"material":n.material_override})
			(n as MeshInstance3D).material_override = mat
		elif n is MultiMeshInstance3D:
			if not n.has_meta("edit_original_override"):n.set_meta("edit_original_override",{"material":n.material_override})
			(n as MultiMeshInstance3D).material_override = mat
		for c in n.get_children():
			stack.append(c)

func _apply_building_color(obj: Node3D) -> void:
	for node in obj.find_children("*", "GeometryInstance3D", true, false):
		if node.has_meta("edit_original_override"):
			node.material_override = node.get_meta("edit_original_override").material
			node.remove_meta("edit_original_override")

# ============================================================
# BUILD SYSTEM — SCENE VALIDATION
# ============================================================
func _validate_build_scene(scene: PackedScene, scene_name: String) -> void:
	var inst: Node3D = scene.instantiate()
	var errors: Array[String] = []
	if not (inst is Node3D):
		errors.append("Root is not Node3D")
	var has_mesh: bool = false
	for child in inst.get_children():
		if child is MeshInstance3D:
			has_mesh = true
			break
	if not has_mesh:
		errors.append("No MeshInstance3D found")
	var col := inst.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null:
		# The Door's colliders live under ColFrame* / LeafBody (no directly-named
		# full panel) — any descendant CollisionShape3D satisfies the check.
		var desc: Array = inst.find_children("*", "CollisionShape3D", true, false)
		if desc.size() > 0:
			col = desc[0] as CollisionShape3D
	if col == null:
		errors.append("No CollisionShape3D found")
	elif col.shape == null:
		errors.append("CollisionShape3D has no shape")
	var sockets_node := inst.get_node_or_null("BuildSockets")
	if sockets_node == null:
		errors.append("No BuildSockets node")
	else:
		var socket_names: Dictionary = {}
		for c in sockets_node.get_children():
			if c is BuildSocket:
				if socket_names.has(c.name):
					errors.append("Duplicate socket: " + c.name)
				socket_names[c.name] = true
	if errors.size() > 0:
		print("[BUILD ERROR] " + scene_name + ":")
		for e in errors:
			print("  - " + e)
	else:
		print("[BUILD OK] " + scene_name + " validated")
	inst.queue_free()

# ============================================================
# HUD
# ============================================================
func _create_hud() -> void:
	_hud_label = Label.new()
	_hud_label.name = "InventoryHUD"
	_hud_label.add_theme_font_size_override("font_size", 18)
	_hud_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_hud_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_hud_label.add_theme_constant_override("shadow_offset_x", 1)
	_hud_label.add_theme_constant_override("shadow_offset_y", 1)
	_hud_label.position = Vector2(15, 15)
	_hud_label.size = Vector2(400, 400)
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$CanvasLayer.add_child(_hud_label)
	_hud_label.visible = debug_building and not _mobile_ui_active()

## True when the mobile touch UI is active (Android/iOS/web-mobile or the
## desktop F10 preview). The desktop dev label is replaced by the graphical
## mobile HUD then, so it must not stack on top of it.
func _mobile_ui_active() -> bool:
	if OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile"):
		return true
	var mc: Node = get_node_or_null("CanvasLayer/MobileControls")
	return mc != null and bool(mc.get("force_show")) == true

func _update_hud() -> void:
	if _hud_label == null:
		return
	var want_label: bool = debug_building and not _mobile_ui_active()
	if _hud_label.visible != want_label:
		_hud_label.visible = want_label
	if not want_label:
		return
	var text := ""
	for item_name in Inventory.items:
		var count: int = Inventory.items[item_name]
		if count > 0 or item_name in ["Wood", "Rope", "Plastic", "Metal"]:
			text += item_name + ": " + str(count) + "\n"
	if _editing != null:
		var piece_name: String = _piece_name_from_node(_editing)
		var status := "[VALID]" if _edit_valid else "[INVALID]"
		text += "\n--- EDIT MODE ---"
		text += "\nPiece: " + piece_name
		text += "\nStatus: " + status
		if not _edit_valid and _editing != null:
			text += "\nReason: Aim at empty supported cell"
		text += "\nP=Place  R/Y=Turn  X=Pitch  Del=Remove  B=Cancel"
	elif build_mode:
		var recipe_name: String = BUILD_RECIPE_NAMES[selected_piece_index]
		var status := "[INVALID]" if not build_valid else "[VALID]"
		text += "\n--- BUILD MODE ---"
		text += "\nPiece: " + recipe_name
		text += "\nStatus: " + status
		if Inventory.can_afford(recipe_name):
			text += "\nCost: OK"
		else:
			text += "\nCost: NEED MORE"
		text += "\nR/Y=Rotate(90°)  Shift+R=15°  Tab=Switch  P=Place  B=Exit"
		text += "\nF3=Overlay " + ("ON" if build_overlay else "OFF")
		if build_overlay:
			text += _overlay_hud_text()
		elif debug_building and _diag.size() > 0:
			text += _format_debug_hud()
		else:
			# Always show footprint info and reason when available
			if _diag.has("footprint_ratio"):
				var _fp_r: float = _diag["footprint_ratio"]
				var _fp_s: int = int(_diag.get("footprint_supported", 0))
				var _fp_t: int = int(_diag.get("footprint_total", 0))
				text += "\nSupport: %d/%d (%.0f%%)" % [_fp_s, _fp_t, _fp_r * 100.0]
			if _diag.has("wall_foundation"):
				text += "\nSurface: " + str(_diag["wall_foundation"])
			if not build_valid and _diag.size() > 0:
				var reason: String = str(_diag.get("invalid_reason", ""))
				if reason == "":
					reason = str(_diag.get("final", "UNKNOWN"))
				if reason != "":
					text += "\nReason: " + reason
	# Only re-set the label when the text actually changed — re-assigning an
	# identical string forces a full text re-layout every frame on the UI
	# thread (expensive on low-end mobile), even when nothing changed.
	if text != _last_hud_text:
		_last_hud_text = text
		_hud_label.text = text

func _format_debug_hud() -> String:
	var d: String = ""
	d += "\n--- BUILD DEBUG ---"
	d += "\nPiece: " + str(_diag.get("piece", "?"))
	d += "\nAim: " + _yn(_diag.get("has_aim", false))
	if bool(_diag.get("has_aim", false)):
		d += "\n  Pos: " + str(_diag.get("aim_pos", Vector3.ZERO))
		d += "\n  Normal: " + str(_diag.get("aim_norm", Vector3.FORWARD))
		d += "\n  Collider: " + str(_diag.get("aim_collider_name", "?"))
	d += "\nSupport: " + str(_diag.get("support_name", "NONE"))
	if _diag.has("support_cell"):
		d += "\n  Cell: " + str(_diag.get("support_cell", Vector2i.ZERO))
	d += "\n  Path: " + _fmt_path(_diag.get("support_path", []))
	d += "\n  Valid: " + _yn(_diag.get("support_valid", false))
	if _diag.has("aim_side"):
		d += "\nAim Side: " + str(_diag.get("aim_side", Vector2i.ZERO))
	if _diag.has("target_cell"):
		d += "\nTarget Cell: " + str(_diag.get("target_cell", Vector2i.ZERO))
	d += "\nTarget Socket: " + str(_diag.get("target_socket_name", "NONE"))
	if _diag.has("target_socket_pos"):
		d += "\n  Pos: " + str(_diag.get("target_socket_pos", Vector3.ZERO))
	d += "\nNew Socket: " + str(_diag.get("new_socket_name", "NONE"))
	d += "\nSolved Pos: " + str(_diag.get("solved_pos", Vector3.ZERO))
	d += "\nSocket Error: " + str(_diag.get("socket_position_error", -1.0)) + "m"
	d += "\nEdge Gap: " + str(_diag.get("edge_gap", 0.0)) + "m"
	d += "\nOverlap: " + _yn(not bool(_diag.get("overlap_valid", true)))
	if int(_diag.get("overlap_count", 0)) > 0:
		d += "\n  Blocked by: " + str(_diag.get("overlap_object", "?"))
	d += "\nCorner: " + _yn(_diag.get("is_corner", false))
	var final_val: String = str(_diag.get("final", "INVALID"))
	var reason: String = str(_diag.get("invalid_reason", ""))
	d += "\nFinal: " + final_val
	if reason != "":
		d += "\nReason: " + reason
	var cat: String = str(_diag.get("error_category", ""))
	if cat != "":
		d += "\nCategory: " + cat
	# Tile dimension diagnostics
	d += "\n--- TILE DIMENSIONS ---"
	d += "\nTile: %.2f x %.2f x %.2f" % [FOUNDATION_WIDTH, FOUNDATION_DEPTH, FOUNDATION_THICKNESS]
	if _diag.has("collision_size"):
		var csz: Vector3 = _diag["collision_size"]
		d += "\nColl: %.2f x %.2f x %.2f" % [csz.x, csz.z, csz.y]
		var cx: float = absf(csz.x - FOUNDATION_WIDTH)
		var cz: float = absf(csz.z - FOUNDATION_DEPTH)
		var cy: float = absf(csz.y - FOUNDATION_THICKNESS)
		if cx > 0.01 or cz > 0.01 or cy > 0.01:
			d += "\n  ** SIZE MISMATCH **"
	if _diag.has("mesh_size"):
		var msz: Vector3 = _diag["mesh_size"]
		d += "\nMesh: %.2f x %.2f x %.2f" % [msz.x, msz.z, msz.y]
	# Geometry diagnostics
	if _diag.has("ghost_global_pos"):
		d += "\nGhost Pos: " + str(_diag.get("ghost_global_pos", Vector3.ZERO))
	if _diag.has("ghost_grid_cell"):
		d += "\nGhost Cell: " + str(_diag.get("ghost_grid_cell", Vector2i.ZERO))
	if _diag.has("cell_match"):
		d += "\nCell Match: " + _yn(_diag.get("cell_match", false))
	if _diag.has("footprint_valid"):
		d += "\nFootprint: " + _yn(_diag.get("footprint_valid", false))
	if _diag.has("footprint_cells"):
		d += "\n  Cells: " + str(_diag.get("footprint_cells", []))
	if _diag.has("ghost_rot_x"):
		d += "\nGhost Rot X: " + str(_diag.get("ghost_rot_x", 0.0)) + " deg"
		d += "\nGhost Rot Z: " + str(_diag.get("ghost_rot_z", 0.0)) + " deg"
	if _diag.has("mesh_aabb_min"):
		d += "\nMesh AABB: " + str(_diag.get("mesh_aabb_min", Vector3.ZERO)) + " -> " + str(_diag.get("mesh_aabb_max", Vector3.ZERO))
	if _diag.has("actual_socket_pos"):
		d += "\nActual Socket: " + str(_diag.get("actual_socket_pos", Vector3.ZERO))
	if _diag.has("foundation_top_y"):
		d += "\nFoundation Top: %.3f" % _diag.get("foundation_top_y", 0.0)
		d += "\nDeck Height: %.3f" % _diag.get("raft_deck_y", 0.0)
		d += "\nHeight Error: %.3fm" % _diag.get("height_error", 0.0)
	return d

static func _yn(val: Variant) -> String:
	return "YES" if val else "NO"

static func _fmt_path(path_arr: Variant) -> String:
	if path_arr is Array:
		var arr: Array = path_arr as Array
		if arr.is_empty():
			return "NONE"
		return " -> ".join(arr)
	return "NONE"

# Original shared visual/build helpers. Solver templates never enter the tree;
# live structures keep independent interaction state and physics ownership.
const SMART_ROOF := preload("res://scripts/smart_roof.gd")
const CONSTRUCTION_AUDIO := preload("res://scripts/construction_audio.gd")
var _solver_templates: Dictionary = {}
var _smart_roof_plan: Dictionary = {}
var _build_grid: MeshInstance3D
var _room_preview: MultiMeshInstance3D
var _head_bob_phase := 0.0
var _head_bob_offset := Vector3.ZERO
var _swim_splash: GPUParticles3D

func _solver_template(scene: PackedScene) -> Node3D:
	if not _solver_templates.has(scene):
		_solver_templates[scene] = scene.instantiate()
	return _solver_templates[scene]

func _exit_tree() -> void:
	for template in _solver_templates.values():
		if is_instance_valid(template): template.free()
	_solver_templates.clear()

static func _valid_saved_transform(values: Variant) -> bool:
	if not values is Array or values.size() != 12:
		return false
	for value in values:
		if not (value is float or value is int) or not is_finite(float(value)) or absf(float(value)) > 100000.0:
			return false
	var placement_basis := Basis(Vector3(values[0],values[1],values[2]), Vector3(values[3],values[4],values[5]), Vector3(values[6],values[7],values[8]))
	return absf(placement_basis.determinant()) > 0.01 and absf(placement_basis.determinant()) < 100.0

func _smart_roof_height(_world_aim: Vector3) -> float:
	var raft := _get_raft_node()
	if raft == null:return SMART_ROOF.HEIGHT
	if is_instance_valid(_editing) and _find_piece_name(_editing)=="Roof":return raft.to_local(_editing.global_position).y
	var support := _find_support_piece(aim_collider) if aim_valid and is_instance_valid(aim_collider) else null
	if support != null:
		var height := raft.to_local(support.global_position).y
		match _find_piece_name(support):
			"Wall","Window","Door":return height+1.325
			"Roof":return height+2.65 if _is_roof_top_aim(support,aim_point) else height
			"Stairs":return height+2.475
	var actor := raft.to_local(global_position)
	var floor_height := .15
	for piece in raft.get_node("BuiltPieces").get_children():
		if not piece is Node3D or piece.is_queued_for_deletion():continue
		var kind_name := _find_piece_name(piece)
		if kind_name not in ["Roof","Foundation"]:continue
		var top: float=piece.position.y+(.075 if kind_name=="Roof" else .15)
		if top<=actor.y+.15 and absf(piece.position.x-actor.x)<=1.1 and absf(piece.position.z-actor.z)<=1.1:floor_height=maxf(floor_height,top)
	return floor_height+2.575

func _resolve_smart_roof(world_aim: Vector3, ceiling_height: float=NAN) -> Dictionary:
	var height := _smart_roof_height(world_aim) if is_nan(ceiling_height) else ceiling_height
	var plan := SMART_ROOF.plan(_get_raft_node(), world_aim, _editing, _editing != null,height)
	if plan.get("stair_opening",false) and not plan.has("transforms"):
		_diag["invalid_reason"] = "KEEP STAIRWELL OPEN · ROOF BESIDE THE LANDING"
		return {"valid":false}
	if plan.is_empty(): return {}
	if plan.get("occupied", false):
		_diag["invalid_reason"] = "ROOM ALREADY ROOFED"
		return {"valid": false}
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.96,0.13,1.96)
	for xform: Transform3D in plan.transforms:
		for hit in _check_overlap(shape, xform, plan.support):
			var body := hit.get("collider") as Node3D
			if body != null and _find_piece_name(_find_support_piece(body)) not in ["Raft","Foundation","Wall","Door","Window","Stairs"]:
				_diag["invalid_reason"] = "CEILING SPACE BLOCKED"
				return {"valid": false, "transform": xform}
	_diag["final"] = "VALID"
	_diag["room_tiles"] = plan.transforms.size()
	return {"valid": true, "socket": null, "transform": plan.transforms[0], "support": plan.support, "roof_plan": plan}

func _build_smart_roof() -> void:
	# Revalidate immediately before spending; no stale green preview can charge
	# resources after a wall was removed or an obstacle appeared.
	var fresh := _resolve_smart_roof(_smart_roof_plan.transforms[0].origin,float(_smart_roof_plan.get("height",SMART_ROOF.HEIGHT)))
	if not fresh.get("valid", false) or not Inventory.recipe_unlocked("Roof"):
		_hud_toast("ROOM SUPPORT CHANGED · AIM AGAIN")
		return
	var plan: Dictionary = fresh.roof_plan
	var cost := {}
	for item in Inventory.RECIPES.Roof:
		cost[item] = int(Inventory.RECIPES.Roof[item]) * plan.transforms.size()
	if not Inventory.infinite and not Inventory.has_cost(cost):
		_hud_toast("ROOF %d TILES · NEED %d WOOD + %d ROPE" % [plan.transforms.size(),cost.Wood,cost.Rope])
		return
	var scene: PackedScene = build_pieces[BUILD_RECIPE_NAMES.find("Roof")]
	var pending: Array[Node3D] = []
	for unused in plan.transforms.size(): pending.append(scene.instantiate())
	if not Inventory.infinite and not Inventory.try_exchange(cost, {}):
		for piece in pending: piece.free()
		return
	var raft := _get_raft_node()
	var container := raft.get_node("BuiltPieces")
	for index in pending.size():
		var piece := pending[index]
		piece.name = "Roof_%d" % piece.get_instance_id()
		var colliders := piece.find_children("*", "CollisionShape3D", true, false)
		for col in colliders: col.disabled = true
		piece.transform = raft.global_transform.affine_inverse() * plan.transforms[index]
		container.add_child(piece)
		for col in colliders: col.set_deferred("disabled", false)
		piece.add_to_group("build_surface")
		get_node("SurvivalProgression").call("record", "build:Roof")
		var sample := piece.get_node_or_null("SampleMarker")
		if sample != null and raft.has_method("register_sample_point"): raft.register_sample_point(sample)
	_queue_save()
	if not _timed_build_commit:play_world_sfx(CONTACT_AUDIO.pick("hammer"))
	_hud_toast("ROOF COMPLETE · %d TILES" % pending.size())
	_update_build_preview()

func _update_build_grid() -> void:
	var raft := _get_raft_node()
	if raft == null: return
	if _build_grid == null:
		_build_grid = MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(16,16)
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/build_grid.gdshader")
		mesh.material = material
		_build_grid.mesh = mesh
		_build_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_get_build_preview_root().add_child(_build_grid)
	var cell := _world_to_grid(aim_point)
	_build_grid.global_transform = raft.global_transform * Transform3D(Basis.IDENTITY, Vector3(cell.x*2.0,0.158,cell.y*2.0))
	_build_grid.visible = build_mode

func _update_room_preview() -> void:
	if _smart_roof_plan.is_empty():
		if is_instance_valid(_room_preview): _room_preview.visible = false
		return
	if _room_preview == null:
		_room_preview = MultiMeshInstance3D.new()
		_room_preview.multimesh = MultiMesh.new()
		_room_preview.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.96,0.15,1.96)
		_room_preview.multimesh.mesh = mesh
		_room_preview.material_override = _ghost_valid_mat
		_room_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_get_build_preview_root().add_child(_room_preview)
	_room_preview.multimesh.instance_count = _smart_roof_plan.transforms.size()
	for index in _smart_roof_plan.transforms.size():
		_room_preview.multimesh.set_instance_transform(index, _smart_roof_plan.transforms[index])
	_room_preview.visible = build_mode

func _update_head_bob(delta: float) -> void:
	if camera == null: return
	_update_swim_splash()
	# The camera settles down on the same contact as the feet and held item.
	var speed := _gait_speed
	var weight := clampf(speed / WALK_SPEED,0,1) if is_on_floor() and not is_swimming and cam_mode == CAM_FPS and GameSettings.head_bob else 0.0
	_head_bob_phase = _gait_phase*TAU
	var target := Vector3(sin(_head_bob_phase)*0.007,-cos(_head_bob_phase*2)*0.012,0)*weight
	_head_bob_offset = _head_bob_offset.lerp(target,1.0-exp(-delta*12.0))
	camera.position = _head_bob_offset
	# First person ducks through a dodge instead of spinning the view.
	var dodge := get_node("Dodge")
	if cam_mode == CAM_FPS and dodge.rolling() and not dodge.flying: camera.position.y -= sin(dodge.progress()*PI)*.55

## Made while the game loads (first_look.gd), so the first strokes cost nothing.
func _make_swim_splash() -> void:
	if _swim_splash != null: return
	_swim_splash = GPUParticles3D.new()
	_swim_splash.amount = 16
	_swim_splash.lifetime = 0.45
	_swim_splash.visibility_aabb = AABB(Vector3(-2,-2,-2),Vector3(4,4,4))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.22
	process.direction = Vector3.UP
	process.spread = 60
	process.initial_velocity_min = 0.8
	process.initial_velocity_max = 1.6
	process.gravity = Vector3(0,-4,0)
	process.scale_min = 0.4
	process.scale_max = 1.0
	_swim_splash.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.028,0.06)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72,0.86,0.93,0.5)
	mat.albedo_texture=preload("res://textures/underwater/swim_droplet.svg")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.roughness = 0.2
	quad.material = mat
	_swim_splash.draw_pass_1 = quad
	_swim_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_swim_splash)

func _update_swim_splash() -> void:
	var sea := _get_ocean()
	var water_y := sea.get_height(global_position) if sea!=null else 0.0
	var active := is_swimming and sea!=null and absf(global_position.y-water_y)<.55 and Vector2(velocity.x,velocity.z).length() > 0.5 and GameSettings.quality != 1
	if _swim_splash == null and active: _make_swim_splash()
	if _swim_splash != null:
		_swim_splash.emitting=active;_swim_splash.visible=active
		if active:_swim_splash.global_position=Vector3(global_position.x,water_y+.02,global_position.z)

func _add_jump_animation(animator: AnimationPlayer,idle_name: String) -> void:
	var animation:=animator.get_animation(idle_name).duplicate() as Animation
	animation.length=1.0
	animation.loop_mode=Animation.LOOP_NONE
	for track in animation.get_track_count():
		if animation.track_get_type(track)!=Animation.TYPE_ROTATION_3D or animation.track_get_key_count(track)==0:continue
		var path:=str(animation.track_get_path(track))
		var bend:=0.0
		if path.contains("UpperLeg"):bend=-.45
		elif path.contains("LowerLeg"):bend=.85
		elif path.contains("UpperArm"):bend=-.40
		elif path.contains("LowerArm"):bend=-.55
		elif path.ends_with(":Chest"):bend=.10
		if is_zero_approx(bend):continue
		var resting: Quaternion=animation.track_get_key_value(track,0)
		while animation.track_get_key_count(track)>0:animation.track_remove_key(track,0)
		var times: Array[float]=[0.0,.18,.50,.82,1.0]
		var weights: Array[float]=[.20,.80,1.0,.25,0.0]
		for index in times.size():
			animation.rotation_track_insert_key(track,times[index],resting*Quaternion(Vector3.RIGHT,bend*weights[index]))
	if not animator.has_animation_library("Survival"):animator.add_animation_library("Survival",AnimationLibrary.new())
	animator.get_animation_library("Survival").add_animation("Jump",animation)

func _add_swim_animation(animator: AnimationPlayer, idle_name: String, _survivor: Node3D) -> void:
	var animation := animator.get_animation(idle_name).duplicate() as Animation
	animation.length = 1.6
	animation.loop_mode = Animation.LOOP_LINEAR
	for track in animation.get_track_count():
		if animation.track_get_type(track) != Animation.TYPE_ROTATION_3D: continue
		var path := str(animation.track_get_path(track))
		if not (path.contains("UpperArm") or path.contains("UpperLeg") or path.contains("LowerArm") or path.contains("LowerLeg")): continue
		if animation.track_get_key_count(track) == 0: continue
		var resting: Quaternion = animation.track_get_key_value(track,0)
		while animation.track_get_key_count(track) > 0: animation.track_remove_key(track,0)
		for index in range(17):
			var phase := float(index)/16.0*TAU + (PI if path.ends_with(".R") else 0.0)
			var pose:=Quaternion.IDENTITY
			if path.contains("UpperArm"):
				pose=Quaternion(Vector3.RIGHT,sin(phase)*1.15)*Quaternion(Vector3.FORWARD,cos(phase)*.30)
			elif path.contains("LowerArm"):
				pose=Quaternion(Vector3.RIGHT,-.20-maxf(0,cos(phase))*.85)
			elif path.contains("UpperLeg"):
				pose=Quaternion(Vector3.RIGHT,sin(phase*2)*.27)
			else:pose=Quaternion(Vector3.RIGHT,maxf(0,-sin(phase*2))*.38)
			animation.rotation_track_insert_key(track,index*.1,resting*pose)
	var library := AnimationLibrary.new()
	library.add_animation("Swim",animation)
	animator.add_animation_library("Survival",library)

func _resolve_deck_prop(kind: String, support: Node3D, point: Vector3) -> Dictionary:
	var is_planter := kind in ["PlanterPot","PlanterBox","TreePot"]
	var support_kind := _find_piece_name(support)
	if support_kind not in (["Foundation","Roof"] if is_planter else ["Raft","Foundation","Roof"]):
		_diag["invalid_reason"]="PLACE ON TOP OF A FOUNDATION OR ROOF" if is_planter else "AIM AT A CLEAR DECK SURFACE"
		return {"valid":false,"transform":Transform3D(Basis(Vector3.UP,build_rotation),point+Vector3.UP*0.25)}
	var template:=_solver_template(build_pieces[BUILD_RECIPE_NAMES.find(kind)])
	var col:=template.find_child("CollisionShape3D",true,false) as CollisionShape3D
	if col==null or not col.shape is BoxShape3D:return {"valid":false}
	var flat:=_get_flat_support_transform(support)
	var local:=flat.affine_inverse()*point
	var half:Vector3=col.shape.size*0.5
	var rotation_basis:=Basis(Vector3.UP,snappedf(build_rotation,PI/2))
	var extent:=rotation_basis.x.abs()*half.x+rotation_basis.z.abs()*half.z
	var top_y := 0.075 if support_kind=="Roof" else 0.15
	var aimed_height := local.y
	if not is_planter:
		local.x=clampf(local.x,-1.0+extent.x,1.0-extent.x)
		local.z=clampf(local.z,-1.0+extent.z,1.0-extent.z)
	local.y=top_y+half.y-col.position.y
	var solved:=Transform3D(flat.basis*rotation_basis,flat*local)
	if is_planter:
		if not point.is_finite() or aim_normal.dot(flat.basis.y)<0.8 or absf(aimed_height-top_y)>0.12:
			_diag["invalid_reason"]="AIM AT THE TOP OF A FOUNDATION OR ROOF"
			return {"valid":false,"transform":solved}
		# Test the whole base, including its centre. Roof collision panels
		# contain real stair openings; a roof's rectangular bounds are not enough.
		for px in [-1.0,0.0,1.0]:
			for pz in [-1.0,0.0,1.0]:
				var base_point := solved * (col.position+Vector3(px*half.x,-half.y,pz*half.z))
				var probe := PhysicsRayQueryParameters3D.create(base_point+Vector3.UP*0.08,base_point-Vector3.UP*0.08,1)
				probe.exclude = _support_ray_excludes()
				var base_hit := get_world_3d().direct_space_state.intersect_ray(probe)
				var base_support: Node3D = _find_support_piece(base_hit.get("collider")) if not base_hit.is_empty() else null
				if base_support==null or _find_piece_name(base_support) not in ["Foundation","Roof"] or Vector3(base_hit.normal).dot(Vector3.UP)<0.8:
					_diag["invalid_reason"]="THE WHOLE POT NEEDS A FOUNDATION OR ROOF BELOW"
					return {"valid":false,"transform":solved}
	var shape:=BoxShape3D.new();shape.size=col.shape.size-Vector3.ONE*0.035
	var hits:=_check_overlap(shape,solved*col.transform,support)
	if kind=="WindGenerator":
		for extra: CollisionShape3D in template.find_children("*","CollisionShape3D",true,false):
			if extra!=col: hits.append_array(_check_overlap(extra.shape,solved*extra.transform,support))
	if not hits.is_empty():
		_diag["invalid_reason"]="SPACE BLOCKED · AIM AT A CLEAR PART OF THE DECK"
		return {"valid":false,"transform":solved}
	_diag["final"]="VALID"
	return {"valid":true,"transform":solved,"support":support,"socket":null}

func _resolve_fishing_net() -> Dictionary:
	var support:=_find_support_piece(aim_collider) if aim_valid and is_instance_valid(aim_collider) else null
	if support==null or _find_piece_name(support) not in ["Raft","Foundation"] or not _is_structurally_supported(support):
		_diag["invalid_reason"]="AIM AT A FOUNDATION EDGE OVER THE SEA"
		return {"valid":false}
	var flat:=_get_flat_support_transform(support)
	var local:=flat.affine_inverse()*aim_point
	var direction:=Vector3(signf(local.x),0,0) if absf(local.x)>absf(local.z) else Vector3(0,0,signf(local.z))
	if direction.length_squared()<.5:direction=Vector3.FORWARD
	var yaw:=atan2(direction.x,direction.z)
	var solved:=Transform3D(flat.basis*Basis(Vector3.UP,yaw),flat*(direction*1.53+Vector3.UP*.20))
	var body:=BoxShape3D.new();body.size=Vector3(1.08,1.05,.98)
	var probe:=solved;probe.origin=solved*Vector3(0,-.42,0)
	if not _check_overlap(body,probe,support).is_empty():
		_diag["invalid_reason"]="NET NEEDS A FREE OUTER EDGE · CLEAR THE WATER BELOW"
		return {"valid":false,"transform":solved}
	var net_ocean:=get_tree().get_first_node_in_group("ocean")
	if net_ocean==null or absf(solved.origin.y-float(net_ocean.call("get_height",solved.origin)))>.85:
		_diag["invalid_reason"]="HANG THE NET AT THE WATER LINE"
		return {"valid":false,"transform":solved}
	return {"valid":true,"transform":solved,"support":support,"socket":null}

func _power_wiring() -> Node:
	var wiring:=get_node_or_null("PowerWiring")
	if wiring==null:
		wiring=preload("res://scripts/power_wiring.gd").new();wiring.name="PowerWiring";add_child(wiring)
	return wiring

func _held_led_target() -> Node:
	if not aim_valid or not is_instance_valid(aim_collider) or aim_distance>PICKUP_RANGE:return null
	var target: Node=aim_collider
	while target!=null:
		if target.is_in_group("debris") or target.has_method("interact_survival"):return target
		target=target.get_parent()
	return null

func _garden_prep() -> Node:
	var prep:=get_node_or_null("GardenPrep")
	if prep==null:prep=preload("res://scripts/garden_prep.gd").new();prep.name="GardenPrep";add_child(prep)
	return prep

func _resolve_stairs(support: Node3D, _world_aim: Vector3) -> Dictionary:
	var kind := _find_piece_name(support)
	if kind not in ["Raft","Foundation","Roof","Stairs"]:
		_diag["invalid_reason"] = "AIM AT A DECK OR STAIR LANDING"
		return {"valid": false}
	var flat := _get_flat_support_transform(support)
	var placement_basis := flat.basis.rotated(Vector3.UP, snappedf(build_rotation, PI/2.0))
	var base := flat.origin
	if kind == "Stairs":
		base = flat * support.get_node("BuildSockets/Socket_Top").position
	else:
		base += placement_basis * Vector3(0,0,-1.0)
		base.y += 0.075 if kind == "Roof" else 0.15
	var solved := Transform3D(placement_basis,base+Vector3.UP*0.1)
	var scene: PackedScene = build_pieces[BUILD_RECIPE_NAMES.find("Stairs")]
	var template := _editing if _editing!=null and _find_piece_name(_editing)=="Stairs" else _solver_template(scene)
	var stair_run: float = template.run
	# Check every real collision shape, including the sloping walkable ramp.
	# Existing decks below the ramp are support; walls and machines are not.
	var probe_excludes := _support_ray_excludes()
	probe_excludes.append(support.get_rid())
	for collider: CollisionShape3D in template.find_children("*","CollisionShape3D",true,false):
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = collider.shape
		query.transform = solved * collider.transform
		query.collision_mask = 1
		query.exclude = probe_excludes
		query.margin = -0.025
		for hit in get_world_3d().direct_space_state.intersect_shape(query,16):
			var body := _find_support_piece(hit.collider)
			if body!=null and _find_piece_name(body)=="Roof" and absf((solved.affine_inverse()*body.global_position).y-2.475)<0.3:continue
			if body != null and _find_piece_name(body) in ["Raft","Foundation","Roof"]:
				var point := solved.affine_inverse()*body.global_position
				# A deck at the foot or the upper landing may touch the stairs.
				if point.y < 0.05 or (point.z > stair_run-0.05 and point.y >= 2.45): continue
			_diag["invalid_reason"] = "STAIRS BLOCKED · ROTATE OR CLEAR THE LANDING"
			return {"valid": false,"transform": solved,"support": support}
	# Leave character clearance above the ramp, including roofs that do not
	# intersect the stair geometry but would prevent walking up the flight.
	var clearance := BoxShape3D.new()
	clearance.size = Vector3(1.20,1.65,0.28)
	for fraction in [0.14,0.4,0.65,0.9]:
		var distance: float = fraction*stair_run
		var floor_y: float = -0.1+fraction*2.65
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = clearance
		query.transform = solved*Transform3D(Basis.IDENTITY,Vector3(0,floor_y+0.92,distance))
		query.collision_mask = 1
		query.exclude = probe_excludes
		query.margin = -0.025
		for hit in get_world_3d().direct_space_state.intersect_shape(query,16):
			var ceiling:=_find_support_piece(hit.collider)
			if ceiling!=null and _find_piece_name(ceiling)=="Roof" and absf((solved.affine_inverse()*ceiling.global_position).y-2.475)<0.3:continue
			_diag["invalid_reason"] = "STAIR HEADROOM BLOCKED · CLEAR THE FLIGHT"
			return {"valid":false,"transform":solved,"support":support}
	_diag["final"] = "VALID"
	_diag["stair_grid"] = true
	return {"valid": true,"transform": solved,"support": support,"socket": null}
