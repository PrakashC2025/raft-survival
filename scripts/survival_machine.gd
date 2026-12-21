extends StaticBody3D
## Bounded active-time machine simulation; no background timers or physics loops.
const ART := preload("res://scripts/machine_visual.gd")
@export_enum("WaterPurifier", "WindGenerator", "ElectricLamp", "ElectricPurifier", "RescueRadio", "SandFilter") var machine_type := "WaterPurifier"
var fuel := 0.0
var water := 0
var seconds := 0.0
var charge := 0.0
var led_battery:=100.0
var led_cell:=true
var machine_id:=""
var wired_source:=""
var _cable: MeshInstance3D
var _cable_end:=Vector3.INF
var enabled := true
var automatic_night := true
var transmissions := 0
var _preview := false
var _sample := 0.0
var _light: OmniLight3D
var _rotor: Node3D
var _wind_head: Node3D
var _brake: Node3D
var _charge_bars: Array[Node3D] = []
var _rotor_speed := 0.0
var _wind_time := 0.0
var _wind_exposed := false
var _label: Label3D
var _power_reported := false
var _drip: Node3D
var _stored_water: Node3D
var _bulb_material: StandardMaterial3D
var fault := ""
var fault_after := 540.0
var _flicker := 0.0
const ELECTRICAL := ["WindGenerator","ElectricPurifier","RescueRadio","ElectricLamp"]

func _ready() -> void:
	if machine_id.is_empty():machine_id=machine_type+"_"+str(get_instance_id())
	_preview = get_parent() != null and get_parent().name == "BuildPreviewRoot"
	add_to_group("build_surface")
	if not _preview and machine_type == "WindGenerator":
		add_to_group("power_source")
	var cost: Dictionary=get_meta("construction_cost",{})
	var visual: Node3D = preload("res://scripts/sand_filter_visual.gd").create(cost.has("Metal")) if machine_type=="SandFilter" else ART.create(machine_type)
	add_child(visual)
	if machine_type=="SandFilter":
		_drip=visual.get_node("FilterDrip");_stored_water=visual.get_node("CollectedWater")
		_drip.hide();_stored_water.hide()
	_rotor = visual.get_node_or_null("Rotor")
	_wind_head = visual.get_node_or_null("Head")
	_brake = visual.get_node_or_null("BrakeHandle")
	for child in visual.find_children("ChargeBar*"):
		if child is Node3D: _charge_bars.append(child)
	_charge_bars.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.name < b.name)
	_label = Label3D.new()
	_label.position = Vector3(0, 0.42, 0) if machine_type in ["WaterPurifier","SandFilter"] else Vector3(0, 1.3, 0) if machine_type == "ElectricLamp" else Vector3(0, 0.9, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 20
	_label.pixel_size = 0.0028
	_label.visibility_range_end = 4
	add_child(_label)
	if machine_type in ["ElectricLamp", "WaterPurifier", "ElectricPurifier"]:
		_light = OmniLight3D.new()
		_light.omni_range = 10.0 if machine_type == "ElectricLamp" else 3.5
		_light.omni_attenuation = 1.2
		_light.light_color = Color(1.0,0.92,0.72) if machine_type == "ElectricLamp" else Color(1.0, 0.65, 0.28)
		_light.light_energy = 0.0
		_light.shadow_enabled = machine_type == "ElectricLamp"
		_light.position = Vector3(0, 1.15, 0) if machine_type == "ElectricLamp" else Vector3(0, 0.35, 0)
		add_child(_light)
		if machine_type=="ElectricLamp":
			var bulb: MeshInstance3D = visual.get_node_or_null("Bulb") as MeshInstance3D
			if bulb and bulb.material_override is StandardMaterial3D:
				_bulb_material = bulb.material_override.duplicate() as StandardMaterial3D
				bulb.material_override = _bulb_material
	_refresh_label()

func _process(delta: float) -> void:
	if _preview:
		return
	if machine_type == "WindGenerator":
		_rotor_speed = move_toward(_rotor_speed, 1.0 if enabled and _wind_exposed and fault.is_empty() else 0.0, delta * 0.8)
		if _rotor != null:
			_rotor.rotate_y(delta * _rotor_speed * 7.5)
		if _wind_head != null:
			_wind_time += delta
			_wind_head.rotation.y = sin(_wind_time * 0.15) * 0.18
	elif machine_type == "ElectricLamp":
		_flicker = maxf(0.0, _flicker - delta)
		var lamp_on: bool = enabled and led_cell and led_battery > 0.0 and fault.is_empty() and (_flicker <= 0.0 or sin(_flicker * 55.0) > 0.25)
		if automatic_night:
			var day_night := get_tree().get_first_node_in_group("day_night_cycle")
			if day_night != null and day_night.has_method("is_night") and not bool(day_night.call("is_night")):
				lamp_on = false
		if _light != null:
			_light.light_energy = 3.2 if lamp_on else 0.0
		if _bulb_material != null:
			_bulb_material.emission_enabled = lamp_on
			_bulb_material.emission = Color(1.0, 0.94, 0.8) if lamp_on else Color.BLACK
			_bulb_material.emission_energy_multiplier = 2.4 if lamp_on else 0.0
	_sample += delta
	if _sample < 1.0:
		return
	var step := minf(_sample, 3.0)
	_sample = 0.0
	advance(step)

func advance(step: float) -> void:
	if _preview:
		return
	if machine_type in ELECTRICAL:
		_check_wire_connection()
	match machine_type:
		"SandFilter":
			_advance_sand_filter(step)
		"WaterPurifier":
			_advance_fuel_purifier(step)
		"ElectricPurifier":
			_advance_electric_purifier(step)
		"WindGenerator":
			_advance_generator(step)
		"ElectricLamp":
			_advance_lamp(step)
		"RescueRadio":
			_advance_radio(step)
	_refresh_label()

## Power only flows through a cable the player laid with Wire (power_wiring.gd).
## Nearby generators never connect on their own; this only keeps the saved
## cable's end attached to its generator, and hides it while that generator is
## missing (not loaded yet, or removed).
func _check_wire_connection() -> void:
	var prev_end:=_cable_end
	_cable_end=Vector3.INF
	if machine_type=="WindGenerator":
		_update_cable()
		return
	var src:=wire_source_node()
	if src!=null:
		_cable_end=src.global_position+Vector3(0,0.8,0)
	if prev_end!=_cable_end:
		_update_cable()

## A laid cable is at most 12 m (power_wiring.gd); if its ends end up farther
## apart than that, the cable can't reach and carries nothing.
const CABLE_REACH := 12.5

func wire_source_node() -> Node3D:
	if wired_source.is_empty() or not is_inside_tree(): return null
	for src in get_tree().get_nodes_in_group("power_source"):
		if src != self and is_instance_valid(src) and not src.is_queued_for_deletion() and str(src.get("machine_id")) == wired_source:
			if (src as Node3D).global_position.distance_to(global_position) > CABLE_REACH: return null
			return src as Node3D
	return null

## True when this equipment already has a cable to a generator that exists.
func has_live_wire() -> bool:
	return wire_source_node()!=null

func _refresh_cable() -> void:
	_check_wire_connection()
	_update_cable()

func _update_cable() -> void:
	if _cable_end==Vector3.INF or wired_source.is_empty():
		if _cable: _cable.hide()
		return
	if _cable == null:
		_cable = MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.12,0.12,0.14)
		mat.roughness = 0.8
		_cable.material_override = mat
		add_child(_cable)
	_cable.show()
	var start := Vector3(0,0.4,0)
	var target := to_local(_cable_end)
	var dir := target - start
	var length := dir.length()
	if length < 0.01:
		_cable.hide()
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.015
	cyl.bottom_radius = 0.015
	cyl.height = length
	cyl.radial_segments = 6
	_cable.mesh = cyl
	_cable.position = start + dir * 0.5
	if dir.normalized().cross(Vector3.UP).length() > 0.001:
		_cable.look_at(_cable.position + dir, Vector3.UP)
		_cable.rotate_object_local(Vector3.RIGHT, deg_to_rad(90))

func request_power(amount: float) -> bool:
	if amount <= 0.0: return false
	var src := wire_source_node()
	if src == null: return false
	if float(src.get("charge")) >= amount and str(src.get("fault")).is_empty():
		src.set("charge", float(src.get("charge")) - amount)
		return true
	return false

func _advance_sand_filter(step: float) -> void:
	if water >= 5: return
	seconds += step
	if seconds >= 20.0:
		var rain := get_tree().get_first_node_in_group("rain_system")
		if rain != null and bool(rain.call("is_raining")) and exposed():
			water = mini(5, water + 1)
		seconds = 0.0

func _advance_fuel_purifier(step: float) -> void:
	if fuel <= 0.0 or water >= 5:
		if _light != null: _light.light_energy = 0.0
		return
	fuel = maxf(0.0, fuel - step)
	seconds += step
	if _light != null: _light.light_energy = 1.4 if fuel > 0.0 else 0.0
	if seconds >= 25.0:
		var batch := mini(5 - water, int(seconds / 25.0))
		water += batch
		seconds = fmod(seconds, 25.0)

func _advance_electric_purifier(step: float) -> void:
	if water >= 5: return
	if request_power(step * 0.45):
		seconds += step
		if seconds >= 12.0:
			water = mini(5, water + 1)
			seconds -= 12.0

func _advance_generator(step: float) -> void:
	_wind_exposed = exposed()
	if not enabled or not _wind_exposed: return
	if fault_after > 0.0:
		fault_after -= step
		if fault_after <= 0.0 and fault.is_empty():
			var options := ["contact", "wiring", "motor"]
			fault = options[randi() % options.size()]
	if fault.is_empty():
		charge = minf(120.0, charge + step * 1.1)
		if charge >= 5.0 and not _power_reported:
			_power_reported = true
			_record("power")

func _advance_lamp(step: float) -> void:
	if not led_cell: return
	var is_night := true
	var day_night := get_tree().get_first_node_in_group("day_night_cycle")
	if day_night != null and day_night.has_method("is_night"):
		is_night = bool(day_night.call("is_night"))
	var lit := enabled and led_battery > 0.0 and (is_night or not automatic_night)
	# A cabled LED tops its installed cell up from the generator, even while
	# switched off or empty; unwired, a lit LED runs down its own cell.
	var powered := (lit or led_battery < 100.0) and request_power(step * 0.1)
	if powered:
		led_battery = minf(100.0, led_battery + step * 2.0)
	elif lit:
		led_battery = maxf(0.0, led_battery - step * 0.05)

func _advance_radio(_step: float) -> void:
	pass

func exposed() -> bool:
	var from := global_position + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 8.0, 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func interaction_caption() -> String:
	match machine_type:
		"SandFilter": return "COLLECT RAIN WATER" if water > 0 else "INSPECT RAIN FILTER"
		"WaterPurifier": return "TAKE PURIFIED WATER" if water > 0 else "ADD WOOD FUEL"
		"ElectricPurifier": return "COLLECT PURIFIED WATER" if water > 0 else "CHECK ELECTRIC PURIFIER"
		"WindGenerator": return "REPAIR TURBINE" if not fault.is_empty() else "TOGGLE BRAKE"
		"ElectricLamp": return "INSERT / RECHARGE LED"
		"RescueRadio": return "TRANSMIT RESCUE SIGNAL"
	return "USE MACHINE"

func interact_survival(player: Node) -> void:
	match machine_type:
		"SandFilter":
			if water <= 0:
				player.call("_hud_toast", "FILTER EMPTY · COLLECTS WATER AUTOMATICALLY WHILE RAINING")
			elif Inventory.add("Water", 1) == 0:
				water -= 1
				player.call("play_action","grab",0.65,global_position)
				player.call("_hud_toast", "COLLECTED 1 WATER · %d STORED" % water)
				_record("purify")
				_record("water")
		"WaterPurifier":
			if water > 0:
				if Inventory.add("Water", 1) == 0:
					water -= 1
					player.call("play_action","grab",0.65,global_position)
					player.call("_hud_toast", "COLLECTED 1 PURIFIED WATER · %d REMAIN" % water)
					_record("purify")
					_record("water")
			else:
				var wood_count: int = Inventory.total("Wood")
				if wood_count <= 0:
					player.call("_hud_toast", "NO WOOD FUEL IN INVENTORY")
				else:
					var added := mini(wood_count, 3)
					Inventory.remove("Wood", added)
					fuel += added * 60.0
					player.call("play_action","grab",0.65,global_position)
					player.call("_hud_toast", "ADDED %d WOOD · PURIFIER FIRED UP" % added)
		"ElectricPurifier":
			if water > 0:
				if Inventory.add("Water", 1) == 0:
					water -= 1
					player.call("play_action","grab",0.65,global_position)
					player.call("_hud_toast", "COLLECTED 1 PURIFIED WATER · %d REMAIN" % water)
					_record("electric_purify")
					_record("purify")
					_record("water")
			else:
				player.call("_hud_toast", "PURIFIER AUTOMATIC · NEEDS POWER WIRE FROM WIND TURBINE")
		"WindGenerator":
			if not fault.is_empty():
				_try_repair_generator(player)
			else:
				enabled = not enabled
				player.call("play_action","interact",0.5,global_position)
				player.call("_hud_toast", "TURBINE BRAKE RELEASED" if enabled else "TURBINE BRAKED")
		"ElectricLamp":
			_interact_lamp(player)
		"RescueRadio":
			_interact_radio(player)
	_refresh_label()
	player.call("_queue_save")

func _try_repair_generator(player: Node) -> void:
	var primary_req := "Wire" if fault == "wiring" else "Metal"
	var alt_req := "CopperWire" if fault == "wiring" else "ScrapMetal"
	if Inventory.total(primary_req) > 0:
		Inventory.remove(primary_req, 1)
		fault = ""
		fault_after = randf_range(360.0, 720.0)
		player.call("play_action","repair",1.0,global_position)
		player.call("_hud_toast", "TURBINE REPAIRED · GENERATING POWER AGAIN")
	elif Inventory.total(alt_req) > 0:
		Inventory.remove(alt_req, 1)
		fault = ""
		fault_after = randf_range(360.0, 720.0)
		player.call("play_action","repair",1.0,global_position)
		player.call("_hud_toast", "TURBINE REPAIRED · GENERATING POWER AGAIN")
	else:
		player.call("_hud_toast", "REPAIR REQUIRES 1 " + primary_req.to_upper())

func _interact_lamp(player: Node) -> void:
	if not led_cell:
		if Inventory.total("Battery") > 0:
			Inventory.remove("Battery", 1)
			led_cell = true
			led_battery = 100.0
			player.call("play_action","grab",0.65,global_position)
			player.call("_hud_toast", "INSTALLED FRESH BATTERY IN LED LAMP")
		else:
			player.call("_hud_toast", "NO BATTERY IN INVENTORY TO INSTALL")
	else:
		enabled = not enabled
		player.call("play_action","interact",0.5,global_position)
		player.call("_hud_toast", "LED LAMP TURNED ON" if enabled else "LED LAMP TURNED OFF")

func _interact_radio(player: Node) -> void:
	if request_power(20):
		transmissions += 1
		_record("signal")
		player.call("_hud_toast", "SOS TRANSMITTED · RESCUE BEACON ACTIVE")
	else:
		player.call("_hud_toast", "WIRE THE RADIO TO A GENERATOR WITH 20 BATTERY CHARGE")
	_refresh_label()
	player.call("_queue_save")

func _record(event: String) -> void:
	var progress := get_tree().get_first_node_in_group("survival_progression")
	if progress != null:
		progress.call("record", event)

func _refresh_label() -> void:
	if _preview:
		_label.visible = false
		return
	match machine_type:
		"SandFilter":
			_label.text="RAIN FILTER · %d/5 WATER · %d%%" % [water,int(seconds/20.0*100)]
			_stored_water.visible=water>0
			_stored_water.position.y=-0.68+float(water)*0.060
			var rain := get_tree().get_first_node_in_group("rain_system")
			_drip.visible=water<5 and seconds>0 and rain!=null and bool(rain.call("is_raining")) and exposed()
		"WaterPurifier": _label.text = "STILL · %d/5 WATER · %ds FUEL" % [water, int(fuel)]
		"ElectricPurifier": _label.text = "POWERED WATER · %d/5" % water
		"WindGenerator":
			_label.text = "BATTERY %d%% · %s" % [roundi(charge/120.0*100.0),"NO AIRFLOW · MOVE OUTSIDE" if not _wind_exposed else "BRAKED" if not enabled else "FULL" if charge>=120.0 else "CHARGING"]
			if _brake != null: _brake.rotation.x=0.45 if enabled else -0.45
			for index in _charge_bars.size(): _charge_bars[index].visible=charge>float(index)*30.0 and (fault.is_empty() or (_flicker>0 and sin(_flicker*55)>0.25))
		"ElectricLamp": _label.text = "LED · %d%% · "%roundi(led_battery) + ("NO BATTERY" if not led_cell else "EMPTY · REPLACE / CHARGE" if led_battery<=0 else "ON" if enabled else "OFF")
		"RescueRadio": _label.text = "SOS SENT" if transmissions > 0 else "RADIO · NEEDS 20 CHARGE"
	if not fault.is_empty():_label.text=("LOOSE CONTACT" if fault=="contact" else "SEIZED MOTOR" if fault=="motor" else "DAMAGED WIRING")+" · USE TO REPAIR"

func save_survival_state() -> Dictionary:
	return {"fuel": fuel, "water": water, "seconds": seconds, "charge": charge,
		"enabled": enabled, "automatic_night": automatic_night, "transmissions": transmissions, "power_reported": _power_reported,"fault":fault,"fault_after":fault_after,"led_battery":led_battery,"led_cell":led_cell,"machine_id":machine_id,"wired_source":wired_source}

func restore_survival_state(data: Dictionary) -> void:
	machine_id=str(data.get("machine_id",machine_id)).left(96)
	wired_source=str(data.get("wired_source","")).left(96)
	fuel = clampf(float(data.get("fuel", 0)), 0, 200)
	water = clampi(int(data.get("water", 0)), 0, 5)
	seconds = clampf(float(data.get("seconds", 0)), 0, 20)
	charge = clampf(float(data.get("charge", 0)), 0, 120)
	var cell: Variant=data.get("led_battery",100.0)
	led_battery=clampf(float(cell),0,100) if (cell is int or cell is float) and is_finite(float(cell)) else 0.0
	led_cell=bool(data.get("led_cell",true))
	enabled = bool(data.get("enabled", true))
	automatic_night = bool(data.get("automatic_night", true))
	transmissions = clampi(int(data.get("transmissions", 0)), 0, 10000)
	_power_reported = bool(data.get("power_reported", false))
	fault=str(data.get("fault","")) if str(data.get("fault","")) in ["contact","wiring","motor"] else ""
	var clock: Variant=data.get("fault_after",540.0)
	fault_after=clampf(float(clock),30.0,900.0) if (clock is float or clock is int) and is_finite(float(clock)) else 540.0
	_refresh_label()
