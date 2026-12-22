class_name MapCloudLightning extends Node
#Lightning inside the masses of distant systems: a one shot Timer draws strikes at the summed flash rate of the systems
#it is given, picks one by its share and lights a spot of its mass through MapWeatherMasses.set_bolt. The screen stays
#unlit; the system over the camera flashes through MapLightning. Only MapLightning.envelope runs per frame, holding
#the token.

const TOKEN: StringName = &"cloud_flash"
#The spot centre lies within SPOT_REACH radii of the system centre, drawn uniformly over that disc and kept with
#chance profile^3 (MapWeatherSim.profile) within SPOT_TRIES draws, else at the centre; it lights SPOT_RADIUS radii.
const SPOT_REACH: float = 0.6
const SPOT_TRIES: int = 16
const SPOT_RADIUS: float = 0.6
const RATE_SHIFT: float = 0.25

var color: Vector3 = MapLightning.COLOR
var rate: float = 0.0
var masses: MapWeatherMasses = null
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sources: Array[Dictionary] = []
var _spot: Vector3 = Vector3.ZERO
var _t: float = 0.0
var _level: float = 0.0
var _color: Vector3 = MapLightning.COLOR
var _shown: bool = false
var _holding: bool = false
var _gate: MapRenderGate = null
var _timer: Timer = null


func _init() -> void:
	name = "CloudLightning"
	set_process(false)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_timer)
	add_child(_timer)


func setup(gate: MapRenderGate, mass_pool: MapWeatherMasses) -> void:
	_gate = gate
	masses = mass_pool


func _exit_tree() -> void:
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)


#sources: {pos Vector2 img px, r px, rate flashes per real minute, color Vector3 optional}; systems with no rate are left out.
#A summed rate that moves more than RATE_SHIFT of itself scales the pending wait by the rate ratio, never past
#MapLightning.MIN_GAP_S below a longer wait; smaller moves keep the wait.
func set_sources(sources: Array[Dictionary]) -> void:
	_sources = sources.filter(func(s: Dictionary) -> bool: return float(s["rate"]) > 0.0)
	var was: float = rate
	rate = 0.0
	for s: Dictionary in _sources:
		rate += float(s["rate"])
	if not _timer.is_stopped() and rate > 0.0 and was > 0.0 and absf(rate - was) > was * RATE_SHIFT:
		var left: float = _timer.time_left
		var scaled: float = maxf(left * was / rate, minf(left, MapLightning.MIN_GAP_S))
		if scaled > 0.0:
			_timer.start(scaled)
	_schedule()


func set_shown(on: bool) -> void:
	_shown = on
	if not on:
		_finish()
	_schedule()


func strike() -> void:
	if _sources.is_empty():
		return
	var at: float = rng.randf() * rate
	var pick: Dictionary = _sources[-1]
	for s: Dictionary in _sources:
		at -= float(s["rate"])
		if at <= 0.0:
			pick = s
			break
	var r: float = float(pick["r"])
	var c: Vector2 = Vector2(pick["pos"]) + spot_offset(rng) * r
	_spot = Vector3(c.x, c.y, r * SPOT_RADIUS)
	_color = pick.get("color", color)
	_t = 0.0
	_level = MapLightning.envelope(0.0)
	_write()
	set_process(true)
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, true)


#Spot offset in radii from the system centre: a uniform point in the SPOT_REACH disc kept by profile^3.
static func spot_offset(gen: RandomNumberGenerator) -> Vector2:
	for n: int in SPOT_TRIES:
		var d: float = sqrt(gen.randf()) * SPOT_REACH
		var at: Vector2 = Vector2.from_angle(gen.randf() * TAU) * d
		if gen.randf() < pow(MapWeatherSim.profile(d), 3.0):
			return at
	return Vector2.ZERO


func level() -> float:
	return _level


func spot() -> Vector3:
	return _spot


func strike_color() -> Vector3:
	return _color


func is_holding() -> bool:
	return _holding


func source_count() -> int:
	return _sources.size()


func is_scheduled() -> bool:
	return not _timer.is_stopped()


func _process(delta: float) -> void:
	_t += delta
	_level = MapLightning.envelope(_t)
	if _t >= MapLightning.LENGTH_S:
		_finish()
		return
	_write()


func _finish() -> void:
	_t = MapLightning.LENGTH_S
	_level = 0.0
	_write()
	set_process(false)
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)


func _write() -> void:
	if masses != null:
		masses.set_bolt(Vector4(_spot.x, _spot.y, _spot.z, _level), _color)


func _schedule() -> void:
	if not _shown or rate <= 0.0:
		_timer.stop()
		return
	if not _timer.is_stopped():
		return
	_timer.start(maxf(MapLightning.MIN_GAP_S, -log(1.0 - rng.randf() * 0.999) * 60.0 / rate))


func _on_timer() -> void:
	if _shown and rate > 0.0:
		strike()
	_schedule()
