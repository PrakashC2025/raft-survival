extends RefCounted
## Keeps a fight fluid. Blasts and shots call `mark()`; until a few seconds after
## the last one Auto quality neither resizes the picture nor changes the frame
## rate, because each of those is itself a hitch. When frames run late in that
## time the effects lose their extras (second clouds, small fires, far splashes)
## at once, and get them back as soon as there is room.
const AFTER := 3500                   # ms of calm before a fight counts as over
static var _until := 0
static var _late := 0.0               # 0 easy .. 1 badly late, smoothed

static func mark() -> void: _until = Time.get_ticks_msec()+AFTER
static func on() -> bool: return Time.get_ticks_msec()<_until

## Every frame, with the real time it took.
static func tick(delta: float) -> void:
	var wanted := 1.0/float(Engine.max_fps if Engine.max_fps>0 else 60)
	var over := clampf((delta/wanted-1.15)*2.2,0.0,1.0)
	_late = lerpf(_late,over,.30 if over>_late else .04)

## True while the extras must stay away.
static func lean() -> bool: return _late>.45
## Shots that follow each other closely share the extras of the first.
static var _last := {}
static func again(what: String, gap: int) -> bool:
	var now := Time.get_ticks_msec()
	if now-int(_last.get(what,-100000))<(gap*3 if lean() else gap): return false
	_last[what] = now
	return true
