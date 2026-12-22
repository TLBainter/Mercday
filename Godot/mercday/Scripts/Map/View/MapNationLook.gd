class_name MapNationLook extends Node

#Nation look under the camera: each MapWeather 2 Hz sample names the nation at the camera target, and its MapNationLook
#row becomes the target of the frame wide look: the grade (Day Grade and Night Grade mixed by map_night, plus Desaturate)
#the sky, haze and precipitation take, and the fog and flash tints. Nation 0 (sea, no land) targets the plain look. A new
#nation must hold for CONFIRM_SAMPLES samples in a row, and the sea for SEA_CONFIRM_SAMPLES, so a coastline or border
#graze does not flicker. A new target eases in from the look on screen with MapEase.smooth_damp over SMOOTH_S, so a
#crossing reaches 95% in about 3.8 s; a nation whose look matches the one on screen takes no ease. _process runs and the
#"grade" token is held only while easing. The day grade goes through MapAtmosphere and the night grade to
#map_weather_grade_night, and the shaders mix them by map_night. While the weather field is on, ground, water, cloud and
#mist read the per point nation grade fields of MapNationLookTable instead. A hidden or locked map ends any ease.

const TOKEN: StringName = &"grade"
const SMOOTH_S: float = 1.6
const CONFIRM_SAMPLES: int = 2
const SEA_CONFIRM_SAMPLES: int = 4
#Remaining share of the ease below which it snaps to the target and stops.
const SETTLE_EPS: float = 0.002
const KEYS: Array[String] = ["day", "night", "fog", "flash"]
const TINTS: Array[String] = ["fog", "flash"]

var nation: int = 0
var _view: Control = null
var _gate: MapRenderGate = null
var _atm: MapAtmosphere = null
var _weather: MapWeather = null
var _holding: bool = false
var _from: Dictionary = {}
var _to: Dictionary = {}
var _t: float = 1.0
var _vel: float = 0.0
var _snap_next: bool = true
var _pending: int = 0
var _pending_n: int = 0


func _init() -> void:
	name = "NationLook"
	set_process(false)


func setup(view: Control, gate: MapRenderGate, atmosphere: MapAtmosphere, weather: MapWeather) -> void:
	_view = view
	_gate = gate
	_atm = atmosphere
	_weather = weather
	_to = parts_of(MapNationLookTable.plain())
	weather.sampled.connect(on_sampled)
	view.visibility_changed.connect(_on_shown)
	if view is MapView:
		(view as MapView).lock_changed.connect(_on_shown.unbind(1))
	if not weather.last_sample().is_empty():
		on_sampled(weather.last_sample())


func _exit_tree() -> void:
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)


static func parts_of(look: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: String in KEYS:
		out[k] = look[k]
	return out


#Tints of a with weight 0 take the rgb of the same tint in b, so an ease between them moves only the weight and no
#colour swings through.
static func _fill(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = a.duplicate()
	for k: String in TINTS:
		var x: Vector4 = out[k]
		var y: Vector4 = b[k]
		if x.w <= 0.0 and y.w > 0.0:
			out[k] = Vector4(y.x, y.y, y.z, 0.0)
	return out


#True when a and b put the same look on screen; tints of weight 0 match whatever their rgb.
static func same_look(a: Dictionary, b: Dictionary) -> bool:
	for k: String in KEYS:
		var x: Vector4 = a[k]
		var y: Vector4 = b[k]
		if TINTS.has(k) and x.w <= 0.0 and y.w <= 0.0:
			continue
		if not x.is_equal_approx(y):
			return false
	return true


func on_sampled(sample: Dictionary) -> void:
	var id: int = int(sample.get("nation", 0))
	if _snap_next:
		_snap_next = false
		_pending_n = 0
		var first: Dictionary = parts_of(MapNationLookTable.shared().look_of(id))
		nation = id
		_to = first
		_finish()
		return
	if id == nation:
		_pending_n = 0
		write()
		return
	_pending_n = _pending_n + 1 if id == _pending else 1
	_pending = id
	if _pending_n < confirm_samples(id):
		write()
		return
	_pending_n = 0
	nation = id
	var target: Dictionary = parts_of(MapNationLookTable.shared().look_of(id))
	var now: Dictionary = current()
	if same_look(now, target):
		_to = target
		_finish()
		return
	_from = _fill(now, target)
	_to = _fill(target, now)
	_t = 0.0
	_vel = 0.0
	set_process(true)
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, true)
	write()


#Samples in a row a change to nation id needs before its look eases in.
static func confirm_samples(id: int) -> int:
	return SEA_CONFIRM_SAMPLES if id == 0 else CONFIRM_SAMPLES


#Ends any ease on the look of the last weather sample; MapShot calls it so a capture shows the settled grade.
func snap() -> void:
	_snap_next = true
	if _weather != null and not _weather.last_sample().is_empty():
		on_sampled(_weather.last_sample())


func _process(delta: float) -> void:
	step(delta)


#Advances the ease by dt seconds and writes; returns the eased share 0..1.
func step(dt: float) -> float:
	var r: Vector2 = MapEase.smooth_damp(_t, 1.0, _vel, SMOOTH_S, dt)
	_t = clampf(r.x, 0.0, 1.0)
	_vel = r.y
	if 1.0 - _t < SETTLE_EPS:
		_finish()
	else:
		write()
	return _t


func progress() -> float:
	return _t


func is_easing() -> bool:
	return _t < 1.0


func is_holding() -> bool:
	return _holding


func current() -> Dictionary:
	if _t >= 1.0 or _from.is_empty():
		return _to
	var out: Dictionary = {}
	for k: String in KEYS:
		out[k] = (_from[k] as Vector4).lerp(_to[k], _t)
	return out


#The grade for the night share n: Day Grade and Night Grade mixed, with the desaturation in alpha.
static func grade_at(parts: Dictionary, n: float) -> Vector4:
	return (parts["day"] as Vector4).lerp(parts["night"], clampf(n, 0.0, 1.0))


func write() -> void:
	if _atm == null:
		return
	var parts: Dictionary = current()
	var g: Array[Vector4] = grades()
	_atm.set_nation_look(g[0], parts["fog"], parts["flash"])
	var look: Vector4 = _atm.current_look().get("grade", MapAtmosphere.IDENTITY_GRADE)
	MapUniforms.set_weather_grade_night(MapNationLookTable.combine_grade(look, g[1]))


#Day and night nation grades on screen now; the shaders mix them by map_night.
func grades() -> Array[Vector4]:
	var parts: Dictionary = current()
	return [grade_at(parts, 0.0), grade_at(parts, 1.0)]


func _finish() -> void:
	_t = 1.0
	_vel = 0.0
	_from = {}
	set_process(false)
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)
	write()


func _on_shown() -> void:
	if not MapWeather.view_shown(_view):
		_snap_next = true
		_finish()
