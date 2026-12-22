class_name GridWalkSearch extends RefCounted
#Exact cheapest 8-neighbour walk between two cells of a grid_w x grid_h grid, inside a window around the two ends,
#over the cells and step prices of ground: walkable cells, FootCost weights by terrace rise and path bits, and
#ground.step_part to sum step lengths per key into "parts". A diagonal step needs both orthogonal cells walkable.
#heuristic_rate is a lower bound on cost per unit of step length; 0 searches without one.
#find returns {ok, pts, w, parts, limited}: pts are cell centres times cell_px, w the summed step cost. With a bound,
#the search stops as soon as the least f in the open list passes it and returns ok false with limited true; the
#heuristic never overestimates, so no walk of cost bound or less exists then. limited is false on every other miss.
#begin, advance and result run the same search in pieces; closed counts the cells closed since begin.

const PAD: float = 0.8
const WIDE_PAD: float = 1.5
const MIN_PAD: int = 30
const DX: PackedInt32Array = [1, -1, 0, 0, 1, 1, -1, -1]
const DY: PackedInt32Array = [0, 0, 1, -1, 1, -1, 1, -1]
const RUNNING: int = 0
const FOUND: int = 1
const MISS: int = 2
const LIMITED: int = 3
const CLOCK_POPS: int = 64

var grid_w: int = 0
var grid_h: int = 0
var ground: WalkGround = null
#Ground cache of ground, null to read every block from ground live.
var cells: WalkGround.Cells = null
var unit: float = 1.0
var cell_px: float = 1.0
var heuristic_rate: float = 0.0
var closed: int = 0

var _stamp: int = 0
var _seen: PackedInt32Array = PackedInt32Array()
var _done: PackedInt32Array = PackedInt32Array()
var _pass_seen: PackedInt32Array = PackedInt32Array()
var _pass_ok: PackedByteArray = PackedByteArray()
var _ter: PackedByteArray = PackedByteArray()
var _flag: PackedByteArray = PackedByteArray()
var _g: PackedFloat64Array = PackedFloat64Array()
var _par: PackedInt32Array = PackedInt32Array()
var _hk: PackedFloat64Array = PackedFloat64Array()
var _hv: PackedInt32Array = PackedInt32Array()
var _hn: int = 0
var _win: Rect2i = Rect2i()
var _to: Vector2i = Vector2i.ZERO
var _goal: int = -1
var _bound: float = INF
var _state: int = MISS


func _init(width: int = 0, height: int = 0) -> void:
	grid_w = width
	grid_h = height


#Bounding box of the two ends padded on every side by pad times its longer side (at least MIN_PAD), clipped to the grid.
static func window(from: Vector2i, to: Vector2i, pad: float, width: int, height: int) -> Rect2i:
	var lo: Vector2i = Vector2i(mini(from.x, to.x), mini(from.y, to.y))
	var hi: Vector2i = Vector2i(maxi(from.x, to.x), maxi(from.y, to.y))
	var m: int = maxi(MIN_PAD, ceili(pad * float(maxi(hi.x - lo.x, hi.y - lo.y))))
	var x0: int = maxi(0, lo.x - m)
	var y0: int = maxi(0, lo.y - m)
	return Rect2i(x0, y0, mini(width - 1, hi.x + m) - x0 + 1, mini(height - 1, hi.y + m) - y0 + 1)


func find(from: Vector2i, to: Vector2i, pad: float = PAD, bound: float = INF) -> Dictionary:
	if begin(from, to, pad, bound):
		advance()
	return result()


#Starts a search; false when an end lies outside the grid or is not walkable (advance then reports MISS).
func begin(from: Vector2i, to: Vector2i, pad: float = PAD, bound: float = INF) -> bool:
	closed = 0
	_hn = 0
	_state = MISS
	var inside: Rect2i = Rect2i(0, 0, grid_w, grid_h)
	if not inside.has_point(from) or not inside.has_point(to):
		return false
	_win = window(from, to, pad, grid_w, grid_h)
	_to = to
	_bound = bound
	_open(_win.size.x * _win.size.y)
	var ww: int = _win.size.x
	var ls: int = (from.y - _win.position.y) * ww + from.x - _win.position.x
	_goal = (to.y - _win.position.y) * ww + to.x - _win.position.x
	if not _ok(ls, from.y * grid_w + from.x) or not _ok(_goal, to.y * grid_w + to.x):
		return false
	_seen[ls] = _stamp
	_g[ls] = 0.0
	_par[ls] = -1
	_push(_h(from, to), ls)
	_state = RUNNING
	return true


#Runs the search until it ends, pops cells have left the open list (-1: no count) or the clock passes until_usec
#(-1: no clock, read once per CLOCK_POPS pops); returns RUNNING, FOUND, MISS or LIMITED.
func advance(until_usec: int = -1, pops: int = -1) -> int:
	if _state != RUNNING:
		return _state
	var ww: int = _win.size.x
	var wh: int = _win.size.y
	var ox: int = _win.position.x
	var oy: int = _win.position.y
	var stamp: int = _stamp
	var exempt: bool = ground.exempt
	var km_orth: float = unit * 1.0
	var km_diag: float = unit * sqrt(2.0)
	var root2: float = sqrt(2.0)
	var hu: float = heuristic_rate * unit
	var use_h: bool = heuristic_rate > 0.0
	var m_flat: float = FootCost.step_mult(false, 0, exempt)
	var m_up: float = FootCost.step_mult(false, 1, exempt)
	var m_down: float = FootCost.step_mult(false, -1, exempt)
	var max_rise: int = FootCost.MAX_RISE
	var taken: int = 0
	while _hn > 0:
		if pops >= 0 and taken >= pops:
			return RUNNING
		if until_usec >= 0 and taken > 0 and taken % CLOCK_POPS == 0 and Time.get_ticks_usec() >= until_usec:
			return RUNNING
		taken += 1
		var key: float = _hk[0]
		var li: int = _pop()
		if _done[li] == stamp:
			continue
		if key > _bound:
			_state = LIMITED
			return _state
		_done[li] = stamp
		closed += 1
		if li == _goal:
			_state = FOUND
			return _state
		var lx: int = li % ww
		@warning_ignore("integer_division")
		var ly: int = li / ww
		var gj: float = _g[li]
		var ta: int = _ter[li]
		var fa: int = _flag[li]
		for k: int in 8:
			var nx: int = lx + DX[k]
			var ny: int = ly + DY[k]
			if nx < 0 or ny < 0 or nx >= ww or ny >= wh:
				continue
			var ln: int = ny * ww + nx
			if _done[ln] == stamp:
				continue
			if _pass_seen[ln] != stamp:
				_fill(ln, (oy + ny) * grid_w + ox + nx)
			if _pass_ok[ln] == 0:
				continue
			var km: float = km_orth
			if k >= 4:
				var c1: int = li + DX[k]
				var c2: int = ln - DX[k]
				if _pass_seen[c1] != stamp:
					_fill(c1, (oy + ly) * grid_w + ox + nx)
				if _pass_seen[c2] != stamp:
					_fill(c2, (oy + ny) * grid_w + ox + lx)
				if _pass_ok[c1] == 0 or _pass_ok[c2] == 0:
					continue
				km = km_diag
			var rise: int = _ter[ln] - ta
			var bits: int = fa & _flag[ln]
			var on: bool = (bits & WalkGround.STEP_ON_PATH) != 0 if rise == 0 else (bits & WalkGround.STEP_RAMPED) != 0
			var mult: float = 1.0
			if not on:
				if rise == 0:
					mult = m_flat
				elif rise > max_rise or rise < -max_rise:
					continue
				elif rise > 0:
					mult = m_up
				else:
					mult = m_down
			var gn: float = gj + km * mult
			if _seen[ln] == stamp and _g[ln] <= gn:
				continue
			_seen[ln] = stamp
			_g[ln] = gn
			_par[ln] = li
			var f: float = gn
			if use_h:
				var dx: int = absi(nx - (_to.x - ox))
				var dy: int = absi(ny - (_to.y - oy))
				f = gn + hu * (float(maxi(dx, dy) - mini(dx, dy)) + root2 * float(mini(dx, dy)))
			_push(f, ln)
	_state = MISS
	return _state


#The walk of a FOUND search, else ok false with limited true after LIMITED.
func result() -> Dictionary:
	if _state == FOUND:
		return _result(_win, _goal)
	return {"ok": false, "pts": PackedVector2Array(), "w": INF, "parts": {}, "limited": _state == LIMITED}


func _result(win: Rect2i, lg: int) -> Dictionary:
	var ww: int = win.size.x
	var chain: PackedInt32Array = PackedInt32Array()
	var li: int = lg
	while li >= 0:
		chain.append(li)
		li = _par[li]
	chain.reverse()
	var pts: PackedVector2Array = PackedVector2Array()
	var parts: Dictionary = {}
	var prev: int = -1
	for c: int in chain:
		var cell: Vector2i = win.position + Vector2i(c % ww, _div(c, ww))
		pts.append((Vector2(cell) + Vector2(0.5, 0.5)) * cell_px)
		var j: int = cell.y * grid_w + cell.x
		if prev >= 0 and ground != null:
			var key: String = ground.step_part(prev, j)
			var diag: bool = (prev % grid_w) != cell.x and _div(prev, grid_w) != cell.y
			parts[key] = float(parts.get(key, 0.0)) + unit * (sqrt(2.0) if diag else 1.0)
		prev = j
	return {"ok": true, "pts": pts, "w": _g[lg], "parts": parts, "limited": false}


func _h(a: Vector2i, b: Vector2i) -> float:
	if heuristic_rate <= 0.0:
		return 0.0
	var dx: int = absi(a.x - b.x)
	var dy: int = absi(a.y - b.y)
	return heuristic_rate * unit * (float(maxi(dx, dy) - mini(dx, dy)) + sqrt(2.0) * float(mini(dx, dy)))


#Walkable test of window cell li (grid cell j), reading the ground on first touch in this search.
func _ok(li: int, j: int) -> bool:
	if _pass_seen[li] != _stamp:
		_fill(li, j)
	return _pass_ok[li] == 1


#Walkable, terrace and path bits of grid cell j, held at window index li under the current stamp; read from cells
#when set, except a gate block, which is read from ground.
func _fill(li: int, j: int) -> void:
	_pass_seen[li] = _stamp
	if cells != null:
		var v: int = cells.value(ground, j)
		if v == WalkGround.CELL_CLOSED:
			_pass_ok[li] = 0
			return
		if v != WalkGround.CELL_GATE:
			_pass_ok[li] = 1
			_ter[li] = v >> WalkGround.CELL_TERRACE_SHIFT
			_flag[li] = v & (WalkGround.STEP_RAMPED | WalkGround.STEP_ON_PATH)
			return
	if ground.walkable(j):
		_pass_ok[li] = 1
		_ter[li] = ground.terrace(j)
		_flag[li] = ground.step_flags(j)
	else:
		_pass_ok[li] = 0


func _open(count: int) -> void:
	if _seen.size() < count:
		_seen = _zeros(count)
		_done = _zeros(count)
		_pass_seen = _zeros(count)
		_par = _zeros(count)
		_pass_ok.resize(count)
		_ter.resize(count)
		_flag.resize(count)
		_g.resize(count)
		_stamp = 0
	_stamp += 1
	_hn = 0


static func _zeros(count: int) -> PackedInt32Array:
	var a: PackedInt32Array = PackedInt32Array()
	a.resize(count)
	a.fill(0)
	return a


static func _div(a: int, b: int) -> int:
	@warning_ignore("integer_division")
	var q: int = a / b
	return q


func _push(key: float, v: int) -> void:
	if _hn == _hk.size():
		_hk.resize(maxi(64, _hn * 2))
		_hv.resize(_hk.size())
	var i: int = _hn
	_hn += 1
	while i > 0:
		var p: int = (i - 1) >> 1
		if _hk[p] <= key:
			break
		_hk[i] = _hk[p]
		_hv[i] = _hv[p]
		i = p
	_hk[i] = key
	_hv[i] = v


func _pop() -> int:
	var top: int = _hv[0]
	_hn -= 1
	var key: float = _hk[_hn]
	var v: int = _hv[_hn]
	var i: int = 0
	while true:
		var c: int = 2 * i + 1
		if c >= _hn:
			break
		if c + 1 < _hn and _hk[c + 1] < _hk[c]:
			c += 1
		if _hk[c] >= key:
			break
		_hk[i] = _hk[c]
		_hv[i] = _hv[c]
		i = c
	if _hn > 0:
		_hk[i] = key
		_hv[i] = v
	return top
