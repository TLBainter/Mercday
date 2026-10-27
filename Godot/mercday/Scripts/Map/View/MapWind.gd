class_name MapWind extends Node
#Wind strength 0..1 from two sines with phases drawn from WIND_SEED, sampled on a WIND_DT timer (at most 4 per second).
#MapUniforms.set_wind sees a value only when it moved 1/64 or more since the last write; each write marks the gate dirty.

const SLOW_S: float = 40.0
const FAST_S: float = 14.8
const WRITE_MIN: float = 1.0 / 64.0

var _a: float = 0.0
var _b: float = 0.0
var _t: float = 0.0
var _last: float = -1.0
var _writes: int = 0
var _timer: Timer = null
var _want: bool = false
var _clock: ClockRunner = null

func _init() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = MapVehicleConst.WIND_SEED
	_a = rng.randf_range(0.0, TAU)
	_b = rng.randf_range(0.0, TAU)

func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = MapVehicleConst.WIND_DT
	_timer.timeout.connect(advance.bind(MapVehicleConst.WIND_DT))
	add_child(_timer)
	_timer.start()
	_apply()

func at(t: float) -> float:
	return clampf(0.5 + 0.35 * sin(TAU * t / SLOW_S + _a) + 0.15 * sin(TAU * t / FAST_S + _b), 0.0, 1.0)

#The exact wind at the current time, for smoke drift.
func wind() -> float:
	return at(_t)

#Uniform writes so far (tests).
func writes() -> int: return _writes

#Steps the wind clock by dt; true when the uniform was written.
func advance(dt: float) -> bool:
	_t += dt
	return _write(at(_t))

#The timer ticks only while the map shows (on) and the followed clock (the rig sim's, else GameState.clock) runs.
func set_active(on: bool) -> void:
	_want = on
	_apply()

func _apply(_speed: int = 0) -> void:
	var rig: MapVehicleRig = get_parent() as MapVehicleRig
	var clock: ClockRunner = rig.sim().clock() if rig != null and rig.sim() != null else null
	clock = GameState.clock if clock == null else clock
	if clock != _clock and is_instance_valid(_clock) and _clock.speed_changed.is_connected(_apply):
		_clock.speed_changed.disconnect(_apply)
	if clock != _clock and clock != null:
		clock.speed_changed.connect(_apply)
	_clock = clock
	if _timer != null:
		_timer.paused = not (_want and (_clock == null or _clock.speed != ClockRunner.Speed.PAUSE))

func _write(w: float) -> bool:
	if _last >= 0.0 and absf(w - _last) < WRITE_MIN:
		return false
	_last = w
	_writes += 1
	MapUniforms.set_wind(w)
	return true
