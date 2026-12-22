class_name TimeEase extends RefCounted

#Eases one value toward targets that arrive in discrete steps from a sped up clock. Each new target starts a linear
#walk from the shown value that lasts the real time since the previous target, so the value moves at a steady rate
#whatever the step size and arrives as the next target comes. A pause or hold lets the walk finish and rest.
#Works with float, Vector2, Vector3, Vector4 and Color; a float with wrap > 0 takes the shortest way round the period.

#Walk length in seconds; 0 measures the gap between targets, clamped to min_s..max_s.
var window_s: float = 0.0
var min_s: float = 0.25
var max_s: float = 2.0
#Walk length for the first target after a reset or a speed change, when no gap is known.
var default_s: float = 1.0
#A target farther than this from the previous one is shown at once; 0 never snaps.
var snap_dist: float = 0.0
#Period of a float value such as an angle; 0 for none.
var wrap: float = 0.0

var _cur: Variant = null
var _from: Variant = null
var _to: Variant = null
var _t: float = 0.0
var _dur: float = 1.0
var _last_ms: int = -1
var _measured: bool = false


func _init(start: Variant = null) -> void:
	if start != null:
		snap(start)


#Shows value at once and ends any walk.
func snap(value: Variant) -> void:
	_cur = _norm(value)
	_from = _cur
	_to = _cur
	_t = 1.0
	_dur = 1.0
	_last_ms = -1
	_measured = false


#Starts a walk toward value; now_ms is the real time of this target. The same target again changes nothing.
func set_target(value: Variant, now_ms: int) -> void:
	if _cur == null:
		snap(value)
		_last_ms = now_ms
		return
	if _same(value, _to):
		return
	var gap: float = -1.0 if _last_ms < 0 else float(now_ms - _last_ms) / 1000.0
	var jump: bool = snap_dist > 0.0 and _dist(value, _to) > snap_dist
	_last_ms = now_ms
	if jump:
		var keep: int = _last_ms
		snap(value)
		_last_ms = keep
		return
	if window_s > 0.0:
		_dur = window_s
	elif _measured and gap >= 0.0:
		_dur = clampf(gap, min_s, max_s)
	else:
		_dur = default_s
	_measured = true
	_from = _cur
	_to = _toward(_cur, value)
	_t = 0.0


#Advances by real seconds and returns the shown value.
func step(delta: float) -> Variant:
	if _t >= _dur or _cur == null:
		return _cur
	_t = minf(_t + delta, _dur)
	var k: float = _t / _dur
	_cur = _norm(lerp(_from, _to, k)) if _t < _dur else _norm(_to)
	return _cur


func value() -> Variant:
	return _cur


func target() -> Variant:
	return null if _to == null else _norm(_to)


func is_settled() -> bool:
	return _cur == null or _t >= _dur


#Forgets the measured gap; the next walk lasts default_s. Call when the clock speed changes.
func on_speed_changed() -> void:
	_measured = false
	_last_ms = -1


func _norm(v: Variant) -> Variant:
	if wrap > 0.0 and v is float:
		return fposmod(float(v), wrap)
	return v


#The target as a point on the line the walk follows; a wrapped float goes the short way round.
func _toward(cur: Variant, value: Variant) -> Variant:
	if wrap > 0.0 and value is float:
		var d: float = fposmod(float(value) - float(cur), wrap)
		if d > wrap * 0.5:
			d -= wrap
		return float(cur) + d
	return value


func _same(a: Variant, b: Variant) -> bool:
	if wrap > 0.0 and a is float and b is float:
		return is_zero_approx(fposmod(float(a) - float(b) + wrap * 0.5, wrap) - wrap * 0.5)
	return a == b


func _dist(a: Variant, b: Variant) -> float:
	if a is float:
		var d: float = absf(float(a) - float(b))
		if wrap > 0.0:
			d = fposmod(d, wrap)
			d = minf(d, wrap - d)
		return d
	if a is Color:
		var ca: Color = a
		var cb: Color = b
		return Vector4(ca.r - cb.r, ca.g - cb.g, ca.b - cb.b, ca.a - cb.a).length()
	return (a - b).length()
