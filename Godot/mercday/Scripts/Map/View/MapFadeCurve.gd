class_name MapFadeCurve extends RefCounted
#A volume ramp of dur seconds on a shape (a Callable of seconds to linear volume) whose dB slope stays under rate dB a
#second above KNEE_LIN and under TAIL times rate below it. A fall follows its shape until the slope reaches rate or the
#rest of dur only just fits a bounded fall, then falls on a straight dB line to floor and ends on its goal. A rise from
#under floor, or steeper than rate, follows its shape from floor no faster than rate; total equals dur unless that
#follow needs longer.

const SCAN: int = 48
#Steepest slope of any shape over the mean slope between its ends, for the quick check that skips the scan.
const SHAPE_SLOPE: float = 6.0
const DB: float = 8.685889638
#-30 dB: under it a ramp may move TAIL times faster.
const KNEE_LIN: float = 0.031623
const TAIL: float = 4.0

var total: float = 0.0
var _shape: Callable
var _goal: float = 0.0
var _rate: float = 1.0
var _up: bool = false
#Seconds of the dB line, the shape time it starts (fall) or joins (rise) at, and the volumes it runs between.
var _line: float = 0.0
var _join: float = 0.0
var _from: float = 0.0
var _to: float = 0.0
#Volumes of a rise every _step seconds; empty when the ramp plays its shape as is.
var _table: PackedFloat32Array = PackedFloat32Array()
var _step: float = 0.0


func _init(shape: Callable, dur: float, goal: float, up: bool, floor_lin: float, rate: float) -> void:
	_shape = shape
	_goal = goal
	_up = up
	_rate = maxf(rate, 1.0)
	dur = maxf(dur, 0.001)
	total = dur
	var floor_v: float = maxf(floor_lin, 1.0e-5)
	var step: float = dur / SCAN
	var a: float = float(shape.call(0.0))
	var lo: float = minf(a, goal)
	if lo >= floor_v and DB * SHAPE_SLOPE * absf(goal - a) / (dur * lo) <= _rate:
		return
	if up:
		_rise(a, floor_v, step)
		return
	var end_v: float = maxf(goal, floor_v)
	for j: int in SCAN:
		var t: float = step * j
		var v: float = float(shape.call(t))
		if v <= end_v:
			return
		var late: bool = t + need(v, end_v, _rate) >= dur - step
		if late or _steep(v, float(shape.call(t + step)), step) > 1.0:
			_join = t
			_from = v
			_to = end_v
			_line = maxf(dur - t, need(v, end_v, _rate))
			total = t + _line
			return


#Fills the table with the shape followed from a, or from floor when a is under it, gaining no faster than rate in dB
#nor than the shape's largest step in linear volume, and holding goal once dur ends until it is reached.
func _rise(a: float, floor_v: float, step: float) -> void:
	var v: PackedFloat32Array = PackedFloat32Array()
	v.resize(SCAN + 1)
	v[0] = a
	var most: float = 0.0
	for j: int in range(1, SCAN + 1):
		v[j] = float(_shape.call(step * j))
		most = maxf(most, absf(v[j] - v[j - 1]))
	var cur: float = maxf(a, floor_v)
	_table.append(cur)
	var j: int = 1
	while j <= SCAN or cur < _goal:
		var want: float = v[j] if j <= SCAN else _goal
		if want <= cur:
			cur = want
		else:
			cur = minf(want, minf(cur + most, grow(cur, step, _rate)))
		_table.append(cur)
		j += 1
		if j > SCAN * 4:
			break
	_step = step
	total = step * (_table.size() - 1)


#Seconds a bounded straight dB line takes between volumes a and b at rate dB a second (TAIL times that under KNEE_LIN).
static func need(a: float, b: float, rate: float) -> float:
	var hi: float = maxf(a, b)
	var lo: float = maxf(minf(a, b), 1.0e-5)
	if hi <= lo:
		return 0.0
	var mid: float = clampf(KNEE_LIN, lo, hi)
	return (DB * log(hi / mid) + DB * log(mid / lo) / TAIL) / maxf(rate, 1.0)


#Volume a bounded straight dB rise reaches from v over t seconds at rate dB a second (TAIL times that under KNEE_LIN).
static func grow(v: float, t: float, rate: float) -> float:
	if v >= KNEE_LIN:
		return v * exp(rate * t / DB)
	var knee: float = DB * log(KNEE_LIN / maxf(v, 1.0e-5)) / (rate * TAIL)
	if knee >= t:
		return v * exp(rate * TAIL * t / DB)
	return KNEE_LIN * exp(rate * (t - knee) / DB)


#How far the move from a to b over step seconds runs past its allowed dB slope; over 1 is too steep.
func _steep(a: float, b: float, step: float) -> float:
	if a <= 0.0 or b <= 0.0:
		return INF if maxf(a, b) > 0.0 else 0.0
	return need(a, b, _rate) / step


#Volume at t seconds into the ramp.
func at(t: float) -> float:
	if t >= total:
		return _goal
	if _up:
		if _table.is_empty():
			return float(_shape.call(t))
		var u: float = t / _step
		var k: int = mini(int(u), _table.size() - 2)
		return between(_table[k], _table[k + 1], u - k)
	if t < _join or _line <= 0.0:
		return float(_shape.call(t))
	return _on_line((t - _join) / _line)


#Volume at share u of the line from _from to _to (between).
func _on_line(u: float) -> float:
	return between(_from, _to, u)


#Volume at share u of a straight dB line from a to b that spends time on each side of KNEE_LIN by its bounded share, so
#neither side moves faster than its bound when the whole line fits its time.
static func between(a: float, b: float, u: float) -> float:
	var hi: float = maxf(a, b)
	var lo: float = maxf(minf(a, b), 1.0e-5)
	if hi <= lo:
		return b
	var mid: float = clampf(KNEE_LIN, lo, hi)
	var whole: float = need(hi, lo, 1.0)
	var top: float = need(hi, mid, 1.0) / whole
	var w: float = u if a >= b else 1.0 - u
	if w <= top:
		return hi * pow(mid / hi, w / maxf(top, 1.0e-6))
	return mid * pow(lo / mid, (w - top) / maxf(1.0 - top, 1.0e-6))
