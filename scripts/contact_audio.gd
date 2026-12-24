extends RefCounted
## Preloaded CC0 recordings; no decoding or sound generation at contact time.
const BANK := {
	"boss_beam": [preload("res://audio/combat/boss_beam.wav")],
	"boss_beep": [preload("res://audio/combat/boss_beep.wav")],
	"boss_blade": [preload("res://audio/combat/boss_blade.wav")],
	"boss_cannon": [preload("res://audio/combat/boss_cannon.wav")],
	"boss_clang": [preload("res://audio/combat/boss_clang1.wav"),preload("res://audio/combat/boss_clang2.wav"),preload("res://audio/combat/boss_clang3.wav")],
	"boss_drill": [preload("res://audio/combat/boss_drill.wav")],
	"boss_flame": [preload("res://audio/combat/boss_flame.wav")],
	"boss_frost": [preload("res://audio/combat/boss_frost.wav")],
	"boss_glitch": [preload("res://audio/combat/boss_glitch.wav")],
	"boss_hydraulic": [preload("res://audio/combat/boss_hydraulic.wav")],
	"boss_launch": [preload("res://audio/combat/boss_launch.wav")],
	"boss_power_up": [preload("res://audio/combat/boss_power_up.wav")],
	"boss_roar": [preload("res://audio/combat/boss_roar.wav")],
	"boss_saw": [preload("res://audio/combat/boss_saw.wav")],
	"boss_steam": [preload("res://audio/combat/boss_steam.wav")],
	"boss_step": [preload("res://audio/combat/boss_step1.wav"),preload("res://audio/combat/boss_step2.wav")],
	"boss_water": [preload("res://audio/combat/boss_water.wav")],
	"swing_big": [preload("res://audio/combat/swing_big.wav")],
	"wood": [preload("res://audio/contact/wood1.wav"),preload("res://audio/contact/wood2.wav"),preload("res://audio/contact/wood3.wav")],
	"sand": [preload("res://audio/contact/sand1.wav"),preload("res://audio/contact/sand2.wav")],
	"grass": [preload("res://audio/contact/grass1.wav"),preload("res://audio/contact/grass2.wav"),preload("res://audio/contact/grass3.wav")],
	"snow": [preload("res://audio/contact/snow1.wav"),preload("res://audio/contact/snow2.wav"),preload("res://audio/contact/snow3.wav")],
	"stone": [preload("res://audio/contact/stone1.wav"),preload("res://audio/contact/stone2.wav"),preload("res://audio/contact/stone3.wav")],
	"metal": [preload("res://audio/contact/metal1.wav"),preload("res://audio/contact/metal2.wav"),preload("res://audio/contact/metal3.wav")],
	"casing": [preload("res://audio/contact/casing1.wav"),preload("res://audio/contact/casing2.wav"),preload("res://audio/contact/casing3.wav")],
	"cloth": [preload("res://audio/contact/cloth.wav")],
	"hammer": [preload("res://audio/contact/hammer.wav")],
	# Robots, guns and the exo suit: tools/generate_combat_audio.py
	"pistol": [preload("res://audio/combat/pistol1.wav"),preload("res://audio/combat/pistol2.wav"),preload("res://audio/combat/pistol3.wav")],
	"rifle": [preload("res://audio/combat/rifle1.wav"),preload("res://audio/combat/rifle2.wav"),preload("res://audio/combat/rifle3.wav")],
	"arc": [preload("res://audio/combat/arc.wav")],
	"reload_out": [preload("res://audio/combat/reload_out.wav")],
	"reload_in": [preload("res://audio/combat/reload_in.wav")],
	"rack": [preload("res://audio/combat/rack.wav")],
	"dry": [preload("res://audio/combat/dry.wav")],
	"critical": [preload("res://audio/combat/critical.wav")],
	"robot_charge": [preload("res://audio/combat/robot_charge.wav")],
	"explosion": [preload("res://audio/combat/explosion.wav")],
	"bolt_whiz": [preload("res://audio/combat/bolt_whiz.wav")],
	"robot_rotor": [preload("res://audio/combat/robot_rotor.wav")],
	"robot_servo": [preload("res://audio/combat/robot_servo.wav")],
	"suit_on": [preload("res://audio/combat/suit_on.wav")],
	"thruster": [preload("res://audio/combat/thruster.wav")],
	"blast": [preload("res://audio/combat/blast.wav")],
	"armor_hit": [preload("res://audio/combat/armor_hit.wav")],
	"radio_open": [preload("res://audio/combat/radio_open.wav")],
	"alarm": [preload("res://audio/combat/alarm.wav")],
	"dive": [preload("res://audio/combat/dive1.wav"),preload("res://audio/combat/dive2.wav")],
	"bullet_water": [preload("res://audio/combat/bullet_water1.wav"),preload("res://audio/combat/bullet_water2.wav"),preload("res://audio/combat/bullet_water3.wav")],
	"robot_hit": [preload("res://audio/combat/robot_hit1.wav"),preload("res://audio/combat/robot_hit2.wav")],
	"robot_shot": [preload("res://audio/combat/robot_shot1.wav"),preload("res://audio/combat/robot_shot2.wav")]
}
## Short CC0 recordings for action contacts; kept separate from footsteps so
## existing terrain selection and its surface variation remain unchanged.
const ACTION := {
	"body_impact": [preload("res://audio/contact/body_impact.wav")],
	"animal_snap": [preload("res://audio/contact/animal_snap.wav")],
	"bite": [preload("res://audio/contact/bite1.wav"),preload("res://audio/contact/bite2.wav"),preload("res://audio/contact/bite3.wav")],
	"water": [preload("res://audio/contact/water1.wav"),preload("res://audio/contact/water2.wav"),preload("res://audio/contact/water3.wav")],
	# Owner (2026-12-22): new swimming, underwater, fishing and eating sounds,
	# made by tools/generate_water_audio.py (audio/water). Each swim stroke
	# starts on the hand entering the water so it can be played on that frame.
	"entry": [preload("res://audio/water/water_entry.wav")],
	"swim": [preload("res://audio/water/swim_stroke1.wav"),preload("res://audio/water/swim_stroke2.wav"),preload("res://audio/water/swim_stroke3.wav")],
	"swim_under": [preload("res://audio/water/under_stroke1.wav"),preload("res://audio/water/under_stroke2.wav")],
	"tread": [preload("res://audio/water/tread1.wav"),preload("res://audio/water/tread2.wav")],
	"line_whiz": [preload("res://audio/water/line_whiz.wav")], "lure_plop": [preload("res://audio/water/lure_plop.wav")],
	"nibble": [preload("res://audio/water/nibble1.wav"),preload("res://audio/water/nibble2.wav")],
	"fish_splash": [preload("res://audio/water/fish_splash1.wav"),preload("res://audio/water/fish_splash2.wav")],
	"reel_crank": [preload("res://audio/water/reel_crank.wav")],
	"chew": [preload("res://audio/water/chew1.wav"),preload("res://audio/water/chew2.wav"),preload("res://audio/water/chew3.wav")],
	"swallow": [preload("res://audio/water/swallow.wav")],
	"bubble": [preload("res://audio/contact/bubbles.wav")],
	"cut_food": [preload("res://audio/contact/cut_food.wav")],
	"stir": [preload("res://audio/contact/stir1.wav"),preload("res://audio/contact/stir2.wav"),preload("res://audio/contact/stir3.wav")],
	"cloth": [preload("res://audio/contact/handle1.wav"),preload("res://audio/contact/handle2.wav")],
	"bandage": [preload("res://audio/contact/bandage.wav")], "unpack": [preload("res://audio/contact/unpack.wav")],
	"switch": [preload("res://audio/contact/switch.wav")], "battery": [preload("res://audio/contact/battery.wav")],
	"reel": [preload("res://audio/contact/reel.wav")], "anchor": [preload("res://audio/contact/anchor.wav")],
	"draw_tool": [preload("res://audio/contact/draw_tool.wav")],
	"door_open": [preload("res://audio/contact/door_open.wav")], "door_close": [preload("res://audio/contact/door_close.wav")],
	"swing": [preload("res://audio/contact/swing1.wav"),preload("res://audio/contact/swing2.wav")],
	"fire_loop": [preload("res://audio/contact/fire_loop.wav")],
	"fire_catch": [preload("res://audio/contact/fire_catch.wav")], "fire_snuff": [preload("res://audio/contact/fire_snuff.wav")],
	"boil_loop": [preload("res://audio/contact/boil_loop.wav")], "cook_loop": [preload("res://audio/contact/cook_loop.wav")],
	"rain_loop": [preload("res://audio/contact/rain_loop.wav")],
	"radio_send": [preload("res://audio/contact/radio_send.wav")], "radio_receive": [preload("res://audio/contact/radio_receive.wav")]
}
static var _last: Dictionary = {}
static var _action_last: Dictionary = {}
static func pick(surface: String) -> AudioStream:
	var options: Array=BANK.get(surface,BANK.wood)
	var previous: int=int(_last.get(surface,-1))
	var index:=randi_range(0,options.size()-1)
	if index==previous and options.size()>1:index=(index+randi_range(1,options.size()-1))%options.size()
	_last[surface]=index
	return options[index]

static func pick_action(action: String) -> AudioStream:
	var options: Array=ACTION.get(action,[])
	if options.is_empty():return pick("cloth")
	var previous: int=int(_action_last.get(action,-1))
	var index:=randi_range(0,options.size()-1)
	if index==previous and options.size()>1:index=(index+randi_range(1,options.size()-1))%options.size()
	_action_last[action]=index
	return options[index]
