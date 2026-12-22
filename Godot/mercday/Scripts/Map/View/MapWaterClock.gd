class_name MapWaterClock extends Node
#Integrates the water band phase, the drift offset and the tide cycle each frame and writes their uniforms.
#The drift only ever adds velocity times delta, so a wind turn bends it and never moves it; every value wraps on
#a period the shader lattice repeats on. The drift adds up in 64-bit floats and becomes a Vector2 only when read, so small
#steps never round away near the period. Runs only between start() and stop().

#Wind source; null leaves the heading at Vector2.RIGHT and the strength at 0.
var wind: MapWind = null
var phase: float = 0.0
#Tide cycle 0..1, one cycle every MapConst.WATER_TIDE_S seconds.
var tide: float = 0.0
var drift: Vector2:
	get:
		return Vector2(_drift_x, _drift_y)
	set(v):
		_drift_x = v.x
		_drift_y = v.y
var _drift_x: float = 0.0
var _drift_y: float = 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _ready() -> void:
	_write()


func start() -> void:
	set_process(true)


func stop() -> void:
	set_process(false)


func is_running() -> bool:
	return is_processing()


#Drift noise cells per second at wind strength w.
static func speed_at(w: float) -> float:
	return MapConst.WATER_DRIFT_MIN + clampf(w, 0.0, 1.0) * MapConst.WATER_DRIFT_WIND


#Steps the state as one frame of seconds under the current wind.
func advance(seconds: float) -> void:
	step(seconds, _dir(), wind.wind() if wind != null else 0.0)


func reset() -> void:
	phase = 0.0
	tide = 0.0
	drift = Vector2.ZERO
	_write()


#One integration step of dt seconds along the unit heading dir at wind strength w.
func step(dt: float, dir: Vector2, w: float) -> void:
	var move: float = speed_at(w) * dt
	_drift_x = _wrap(_drift_x + dir.x * move)
	_drift_y = _wrap(_drift_y + dir.y * move)
	phase = fposmod(phase + MapConst.WATER_WAVE_SPEED * dt, 2.0 * MapConst.WATER_WAVE_LEN)
	tide = fposmod(tide + dt / MapConst.WATER_TIDE_S, 1.0)
	_write()


func _process(delta: float) -> void:
	advance(delta)


func _dir() -> Vector2:
	return wind.direction() if wind != null else Vector2.RIGHT


func _write() -> void:
	MapUniforms.set_water_phase(phase)
	MapUniforms.set_water_drift(drift)
	MapUniforms.set_water_tide(tide)


static func _wrap(v: float) -> float:
	return fposmod(v, MapConst.WATER_NOISE_PERIOD)
