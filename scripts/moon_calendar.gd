extends RefCounted
## The sky's own calendar: an eight-day month. New moon, crescents, half moons
## and full moon all come round, and every second new moon the disc crosses the
## sun at noon. Machines run on sunlight, so an eclipse is the time to hit them;
## on a moonless night AEON's scouts cannot find the raft.
const MONTH := 8.0
const FIRST := 20093               # 5 January 2025, the first morning of a new game
const START := .36                 # that morning's phase: the moon is filling
const NOON := 12.2
const HALF := 1.05                 # hours from first contact to totality
static var eclipse := 0.0          # 0 clear sky .. 1 total
static var phase_now := .5

static func date_of(clock: Node) -> int:
	return floori(Time.get_unix_time_from_datetime_dict({"year":int(clock.get("year")),"month":maxi(1,int(clock.get("month"))),"day":maxi(1,int(clock.get("day"))),"hour":0,"minute":0,"second":0})/86400.0)
static func _months(date: int, hour: float) -> float: return (float(date-FIRST)+hour/24.0)/MONTH+START
## 0 new, .25 first half, .5 full, .75 last half.
static func phase(date: int, hour: float) -> float: return fposmod(_months(date,hour),1.0)
static func lit(value: float) -> float: return .5-.5*cos(value*TAU)
static func is_new(date: int) -> bool: return lit(phase(date,24.0))<.10
static func is_full(date: int) -> bool: return lit(phase(date,24.0))>.90
## Is this the day when the new moon meets the sun?
static func eclipse_day(date: int) -> bool:
	var turn := _months(date,NOON)
	var nearest := roundi(turn)
	return absf(turn-nearest)<=.5/MONTH and posmod(nearest,2)==1
## -1 first contact, 0 middle, 1 last contact; beyond that no eclipse.
static func crossing(date: int, hour: float) -> float: return (hour-NOON)/HALF if eclipse_day(date) else 9.0
static func depth(across: float) -> float: return clampf(1.12*(1.0-absf(across)),0.0,1.0)
