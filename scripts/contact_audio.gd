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
	"step_wood": [preload("res://audio/real/step_wood1.wav"),preload("res://audio/real/step_wood2.wav"),preload("res://audio/real/step_wood3.wav"),preload("res://audio/real/step_wood4.wav"),preload("res://audio/real/step_wood5.wav")],
	"sand": [preload("res://audio/contact/sand1.wav"),preload("res://audio/contact/sand2.wav")],
	"step_sand": [preload("res://audio/real/step_sand1.wav"),preload("res://audio/real/step_sand2.wav"),preload("res://audio/real/step_sand3.wav"),preload("res://audio/real/step_sand4.wav"),preload("res://audio/real/step_sand5.wav")],
	"grass": [preload("res://audio/contact/grass1.wav"),preload("res://audio/contact/grass2.wav"),preload("res://audio/contact/grass3.wav")],
	"step_grass": [preload("res://audio/real/step_grass1.wav"),preload("res://audio/real/step_grass2.wav"),preload("res://audio/real/step_grass3.wav"),preload("res://audio/real/step_grass4.wav"),preload("res://audio/real/step_grass5.wav")],
	"snow": [preload("res://audio/contact/snow1.wav"),preload("res://audio/contact/snow2.wav"),preload("res://audio/contact/snow3.wav")],
	"step_snow": [preload("res://audio/real/step_snow1.wav"),preload("res://audio/real/step_snow2.wav"),preload("res://audio/real/step_snow3.wav"),preload("res://audio/real/step_snow4.wav"),preload("res://audio/real/step_snow5.wav")],
	"stone": [preload("res://audio/contact/stone1.wav"),preload("res://audio/contact/stone2.wav"),preload("res://audio/contact/stone3.wav")],
	"step_stone": [preload("res://audio/real/step_stone1.wav"),preload("res://audio/real/step_stone2.wav"),preload("res://audio/real/step_stone3.wav"),preload("res://audio/real/step_stone4.wav"),preload("res://audio/real/step_stone5.wav")],
	"metal": [preload("res://audio/contact/metal1.wav"),preload("res://audio/contact/metal2.wav"),preload("res://audio/contact/metal3.wav")],
	"casing": [preload("res://audio/contact/casing1.wav"),preload("res://audio/contact/casing2.wav"),preload("res://audio/contact/casing3.wav")],
	"step_water": [preload("res://audio/real/step_water1.wav"),preload("res://audio/real/step_water2.wav"),preload("res://audio/real/step_water3.wav"),preload("res://audio/real/step_water4.wav"),preload("res://audio/real/step_water5.wav")],
	"step_suit": [preload("res://audio/real/step_suit1.wav"),preload("res://audio/real/step_suit2.wav"),preload("res://audio/real/step_suit3.wav"),preload("res://audio/real/step_suit4.wav"),preload("res://audio/real/step_suit5.wav")],
	"rope_fire": [preload("res://audio/real/rope_fire1.wav"),preload("res://audio/real/rope_fire2.wav"),preload("res://audio/real/rope_fire3.wav")],
	"rope_bite": [preload("res://audio/real/rope_bite1.wav"),preload("res://audio/real/rope_bite2.wav"),preload("res://audio/real/rope_bite3.wav")],
	"rope_reel": [preload("res://audio/real/rope_reel1.wav"),preload("res://audio/real/rope_reel2.wav"),preload("res://audio/real/rope_reel3.wav")],
	"cloth": [preload("res://audio/contact/cloth.wav")],
	"hammer": [preload("res://audio/contact/hammer.wav")],
	# Robots, guns and the exo suit: tools/generate_combat_audio.py
	"pistol": [preload("res://audio/real/pistol1.wav"),preload("res://audio/real/pistol2.wav"),preload("res://audio/real/pistol3.wav"),preload("res://audio/real/pistol4.wav")],
	"rifle": [preload("res://audio/real/rifle1.wav"),preload("res://audio/real/rifle2.wav"),preload("res://audio/real/rifle3.wav"),preload("res://audio/real/rifle4.wav")],
	"arc": [preload("res://audio/combat/arc.wav")],
	"reload_out": [preload("res://audio/real/mag_out.wav")],
	"reload_in": [preload("res://audio/real/mag_in.wav")],
	"rack": [preload("res://audio/real/bolt.wav")],
	"dry": [preload("res://audio/real/hammer_dry.wav")],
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
	"dive": [preload("res://audio/water/water_entry.wav"),preload("res://audio/water/water_entry2.wav"),preload("res://audio/water/water_entry3.wav")],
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
	# made by tools/generate_water_audio.py and, from real recordings,
	# generate_recorded_water_audio.py (audio/water). Each swim stroke
	# starts on the hand entering the water so it can be played on that frame.
	"entry": [preload("res://audio/water/water_entry.wav"),preload("res://audio/water/water_entry2.wav"),preload("res://audio/water/water_entry3.wav")], "plunge": [preload("res://audio/water/plunge.wav")], "surface": [preload("res://audio/water/surface.wav")],
	"fish_dart": [preload("res://audio/water/fish_dart1.wav"),preload("res://audio/water/fish_dart2.wav")],
	"swim": [preload("res://audio/water/swim_stroke1.wav"),preload("res://audio/water/swim_stroke2.wav"),preload("res://audio/water/swim_stroke3.wav")],
	"swim_under": [preload("res://audio/water/under_stroke1.wav"),preload("res://audio/water/under_stroke2.wav"),preload("res://audio/water/under_stroke3.wav")],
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
