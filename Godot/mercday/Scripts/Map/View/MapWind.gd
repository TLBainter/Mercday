class_name MapWind extends Node
#Surface wind under the camera, sampled on a WIND_DT timer (at most 4 per second). set_goal gives the field wind (heading
#times strength) and the local storm strength; heading and strength ease toward it with a time constant of EASE_GAME_MIN
#game minutes, never faster than EASE_REAL_S real seconds, so they hold still while the clock is paused. Gusts scale the
#strength by 1 + GUST * k * n(t) and jitter the heading by JITTER_RAD * k, n a GUST_SLOW_S and GUST_FAST_S real second
#sine pair, k = clamp(K_CALM + (1 - K_CALM) * max(local, (W - CALM_W) / (1 - CALM_W)), 0, 1).
#MapUniforms.set_wind and set_wind_dir see a value only when it moved WRITE_MIN or more since the last write.
#The heading is written on entering the tree and on activation, so a paused clock still shows the right heading.
#A weather push (Windy and storm kinds) is a floor under the strength, clamped to 1.
#Each strength or heading write also rebases three moving offsets that shaders extrapolate from the write time with
#their velocity: the sway gust scroll (map_wind_scroll), the cloud and fog drift (map_weather_drift_vel, still while the
#wind clock is paused) and the precipitation side offset (map_precip_offset), so a write never moves them.

#Each wind clock step of dt seconds, after the uniform writes.
signal stepped(dt: float)

const WRITE_MIN: float = 1.0 / 64.0
const EASE_GAME_MIN: float = 30.0
const EASE_REAL_S: float = 4.0
const BASE_STRENGTH: float = 0.5
const GUST: float = 0.15
const JITTER_RAD: float = deg_to_rad(6.0)
const GUST_SLOW_S: float = 20.0
const GUST_FAST_S: float = 7.0
const K_CALM: float = 0.1
const CALM_W: float = 0.4
#Mirror map_prop.gdshader SWAY_GUST_SPEED and map_weather_precip PRECIP_DRIFT_MIN.
const SWAY_GUST_SPEED: float = 0.35
const PRECIP_DRIFT_MIN: float = 0.25

var _a: float = 0.0
var _b: float = 0.0
var _c: float = 0.0
var _d: float = 0.0
var _t: float = 0.0
var _last: float = -1.0
var _last_dir: Vector2 = Vector2.INF
var _writes: int = 0
var _timer: Timer = null
var _want: bool = false
var _clock: ClockRunner = null
var _push: float = 0.0
var _goal: Vector2 = Vector2.ZERO
var _heading: Vector2 = Vector2.ZERO
var _goal_strength: float = BASE_STRENGTH
var _strength: float = BASE_STRENGTH
var _goal_local: float = 0.0
var _local: float = 0.0
var _ease_m: int = 0
var _scroll: Vector2 = Vector2.ZERO
var _drift: Vector2 = Vector2.ZERO
var _precip: Vector2 = Vector2.ZERO
var _scroll_vel: Vector2 = Vector2.ZERO
var _drift_vel: Vector2 = Vector2.ZERO
var _precip_vel: Vector2 = Vector2.ZERO
var _motion_t: float = -1.0
var _running: bool = false

func _init() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = MapVehicleConst.WIND_SEED
	_a = rng.randf_range(0.0, TAU)
	_b = rng.randf_range(0.0, TAU)
	_c = rng.randf_range(0.0, TAU)
	_d = rng.randf_range(0.0, TAU)

func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = MapVehicleConst.WIND_DT
	_timer.timeout.connect(advance.bind(MapVehicleConst.WIND_DT))
	add_child(_timer)
	_timer.start()
	_apply()
	_write_dir(direction())

#Gust pair n(t) in -1..1 at wind clock t; phase_a and phase_b pick the pair.
static func gust_wave(t: float, phase_a: float, phase_b: float) -> float:
	return 0.6 * sin(TAU * t / GUST_SLOW_S + phase_a) + 0.4 * sin(TAU * t / GUST_FAST_S + phase_b)

#Gust depth k from the local storm strength and the eased wind strength.
static func gust_k(local: float, strength: float) -> float:
	return clampf(K_CALM + (1.0 - K_CALM) * maxf(local, (strength - CALM_W) / (1.0 - CALM_W)), 0.0, 1.0)

#The exact wind at the current time with gusts and the weather push, for smoke drift.
func wind() -> float:
	var k: float = gust_k(_local, _strength)
	return minf(1.0, maxf(_strength, _push) * (1.0 + GUST * k * gust_wave(_t, _a, _b)))

#Weather strength floor, 0..1; written at once.
func set_push(p: float) -> void:
	_push = clampf(p, 0.0, 1.0)
	_write(wind())

func push() -> float: return _push

#Field wind to ease toward (heading times strength) and the local storm strength 0..1. The first goal is taken at once;
#Vector2.ZERO returns to WIND_HEADING_BASE at BASE_STRENGTH.
func set_goal(v: Vector2, local: float = 0.0) -> void:
	_goal_local = clampf(local, 0.0, 1.0)
	if v.length_squared() <= 0.000001:
		_goal = Vector2.ZERO
		_heading = Vector2.ZERO
		_goal_strength = BASE_STRENGTH
		_strength = BASE_STRENGTH
		_local = _goal_local
		return
	_goal = v.normalized()
	_goal_strength = minf(v.length(), 1.0)
	if _heading == Vector2.ZERO:
		_heading = _goal
		_strength = _goal_strength
		_local = _goal_local
		_ease_m = CampaignClock.now()

func heading_goal() -> Vector2: return _goal

#Eased unit heading without gust jitter.
func heading() -> Vector2:
	return Vector2.from_angle(MapVehicleConst.WIND_HEADING_BASE) if _heading == Vector2.ZERO else _heading

#Eased strength without gusts or push.
func strength() -> float: return _strength

#Unit wind heading on the map plane (image x, image y) with gust jitter.
func direction() -> Vector2:
	return heading().rotated(JITTER_RAD * gust_k(_local, _strength) * gust_wave(_t, _c, _d))

#Ease share for a step of dt real seconds over dm game minutes.
static func ease_k(dt: float, dm: float) -> float:
	return 1.0 - exp(-minf(maxf(dm, 0.0) / EASE_GAME_MIN, maxf(dt, 0.0) / EASE_REAL_S))

#Uniform writes so far, strength and heading together (tests).
func writes() -> int: return _writes

#Steps the wind clock by dt; true when either uniform was written.
func advance(dt: float) -> bool:
	_t += dt
	var now: int = CampaignClock.now()
	var k: float = ease_k(dt, float(now - _ease_m))
	_ease_m = now
	if _goal != Vector2.ZERO and _heading != _goal:
		var turn: float = _heading.angle_to(_goal)
		_heading = _goal if absf(turn) < 0.002 else _heading.rotated(turn * k)
	_strength = lerpf(_strength, _goal_strength, k)
	_local = lerpf(_local, _goal_local, k)
	var wrote: bool = _write(wind())
	wrote = _write_dir(direction()) or wrote
	stepped.emit(dt)
	return wrote

#The timer ticks only while the map shows (on) and the followed clock (the rig sim's, else GameState.clock) runs.
func set_active(on: bool) -> void:
	_want = on
	_apply()
	if on:
		_write_dir(direction())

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
	var running: bool = _timer != null and not _timer.paused
	if running != _running:
		_rebase()
		_running = running
		_write_motion()

#Shader TIME estimated from the engine clock, wrapped at the project time rollover.
static func shader_time() -> float:
	return fposmod(float(Time.get_ticks_usec()) / 1000000.0, time_roll())

static func time_roll() -> float:
	return float(ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs", 3600.0))

#The offset a shader shows at time for a vec4 written as xy base, z write time, with velocity vel per second.
static func offset_at(base: Vector4, vel: Vector2, time: float) -> Vector2:
	return Vector2(base.x, base.y) + vel * (time - base.z)

func _written_dir() -> Vector2:
	return _last_dir if _last_dir.is_finite() else Vector2.ZERO

#Moves the three offsets to now along the velocities the shaders last saw.
func _rebase() -> void:
	var now: float = shader_time()
	if _motion_t >= 0.0:
		var dt: float = now - _motion_t if now >= _motion_t else now + time_roll() - _motion_t
		_scroll += _scroll_vel * dt
		_drift += _drift_vel * dt
		_precip += _precip_vel * dt
	_motion_t = now

func _write_motion() -> void:
	var d: Vector2 = _written_dir()
	_scroll_vel = d * SWAY_GUST_SPEED
	_drift_vel = d if _running else Vector2.ZERO
	_precip_vel = d * (PRECIP_DRIFT_MIN + maxf(_last, 0.0))
	MapUniforms.set_wind_scroll(Vector4(_scroll.x, _scroll.y, _motion_t, 0.0))
	MapUniforms.set_weather_drift_vel(Vector4(_drift.x, _drift.y, _drift_vel.x, _drift_vel.y))
	MapUniforms.set_precip_offset(Vector4(_precip.x, _precip.y, _precip_vel.x, _precip_vel.y))

func _write(w: float) -> bool:
	if _last >= 0.0 and absf(w - _last) < WRITE_MIN:
		return false
	_rebase()
	_last = w
	_writes += 1
	MapUniforms.set_wind(w)
	_write_motion()
	return true

func _write_dir(d: Vector2) -> bool:
	if absf(d.x - _last_dir.x) < WRITE_MIN and absf(d.y - _last_dir.y) < WRITE_MIN:
		return false
	_rebase()
	_last_dir = d
	_writes += 1
	MapUniforms.set_wind_dir(d)
	_write_motion()
	return true
