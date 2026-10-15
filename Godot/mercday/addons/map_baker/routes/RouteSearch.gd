@tool
class_name RouteSearch extends RefCounted

#8-neighbour A* (Dijkstra when goal < 0) on the route cost grid with the reuse discount, terrace step penalties and
#bridge jump edges (MC:668-684). Buffers live for the whole trace; a stamp id per search replaces clearing them.

const BLOCKED: float = 1e30
const MAX_EXPANSIONS: int = 1500000
const LINK_EXPANSIONS: int = 500000
const PROBE_EXPANSIONS: int = 900
const REUSE: float = 0.5
const SLOPE1: float = 10.0
const CLIFF: float = 60.0
const H_WEIGHT: float = 1.3
const OCT: float = 0.4142
const DIAG: float = 1.4142135623730951
const STALE_EPS: float = 1e-3
const HEAP_START: int = 65536
const DX: Array[int] = [1, -1, 0, 0, 1, 1, -1, -1]
const DZ: Array[int] = [0, 0, 1, -1, 1, -1, 1, -1]

var max_expansions: int = MAX_EXPANSIONS
var expansions: int = 0
var last_bridges: PackedInt32Array = PackedInt32Array()
var _cost: PackedFloat32Array
var _terr: PackedByteArray
var _rw: int = 0
var _rh: int = 0
var _g: PackedFloat64Array = PackedFloat64Array()
var _par: PackedInt32Array = PackedInt32Array()
var _stamp: PackedInt32Array = PackedInt32Array()
var _via_bridge: PackedInt32Array = PackedInt32Array()
var _sid: int = 0
var _hf: PackedFloat64Array = PackedFloat64Array()
var _hj: PackedInt32Array = PackedInt32Array()
var _hn: int = 0
var _jumps: Dictionary = {}


func _init(cost: PackedFloat32Array, terr: PackedByteArray, rw: int, rh: int) -> void:
	_cost = cost
	_terr = terr
	_rw = rw
	_rh = rh
	_g.resize(rw * rh)
	_par.resize(rw * rh)
	_stamp.resize(rw * rh)
	_via_bridge.resize(rw * rh)
	_hf.resize(HEAP_START)
	_hj.resize(HEAP_START)


#quads [cell_a, cell_b, cost_milli, bridge_index], each an edge both ways; _jumps maps cell -> [to, milli, index] triples.
func set_bridges(edges: PackedInt32Array) -> void:
	_jumps.clear()
	for i: int in range(0, edges.size() - 3, 4):
		_add_jump(edges[i], edges[i + 1], edges[i + 2], edges[i + 3])
		_add_jump(edges[i + 1], edges[i], edges[i + 2], edges[i + 3])


#Source-to-goal cells or empty. A sized goal_mask makes every nonzero cell a goal; goal >= 0 still steers A*.
func find(srcs: PackedInt32Array, goal: int, goal_mask: PackedByteArray, used: PackedByteArray,
		skip_bridge: int = -1, corridor: PackedByteArray = PackedByteArray()) -> PackedInt32Array:
	last_bridges = PackedInt32Array()
	expansions = 0
	var n: int = _rw * _rh
	var masked: bool = goal_mask.size() == n
	var has_used: bool = used.size() == n
	var fenced: bool = corridor.size() == n
	if not masked and goal < 0:
		return PackedInt32Array()
	_sid += 1
	var sid: int = _sid
	_hn = 0
	var gx: int = goal % _rw if goal >= 0 else 0
	var gz: int = floori(float(goal) / float(_rw)) if goal >= 0 else 0
	for s: int in srcs:
		_stamp[s] = sid
		_g[s] = 0.0
		_par[s] = -1
		_push(_h(s, goal, gx, gz), s)
	while _hn > 0:
		var ft: float = _hf[0]
		var j: int = _pop()
		var gj: float = _g[j]
		if ft > gj + _h(j, goal, gx, gz) + STALE_EPS:
			continue
		if (goal_mask[j] != 0 if masked else j == goal):
			return _trace(j)
		expansions += 1
		if expansions > max_expansions:
			return PackedInt32Array()
		var x: int = j % _rw
		var z: int = floori(float(j) / float(_rw))
		var lj: int = _terr[j]
		for q: int in 8:
			var xx: int = x + DX[q]
			var zz: int = z + DZ[q]
			if xx < 0 or zz < 0 or xx >= _rw or zz >= _rh:
				continue
			var nb: int = zz * _rw + xx
			var c: float = _cost[nb]
			if c >= BLOCKED or (fenced and corridor[nb] == 0):
				continue
			if q > 3 and (_blocked(j + DX[q], fenced, corridor) or _blocked(j + DZ[q] * _rw, fenced, corridor)):
				continue
			var dl: int = absi(_terr[nb] - lj)
			var step: float = (c * REUSE if has_used and used[nb] != 0 else c) * (DIAG if q > 3 else 1.0)
			var ng: float = gj + step + (SLOPE1 if dl == 1 else (CLIFF * CLIFF * float(dl) if dl >= 2 else 0.0))
			if _stamp[nb] == sid and _g[nb] <= ng:
				continue
			_stamp[nb] = sid
			_g[nb] = ng
			_par[nb] = j
			_via_bridge[nb] = -1
			_push(ng + _h(nb, goal, gx, gz), nb)
		if _jumps.has(j):
			var jp: PackedInt32Array = _jumps[j]
			for k: int in range(0, jp.size(), 3):
				var to: int = jp[k]
				var ng: float = gj + float(jp[k + 1]) / 1000.0
				if jp[k + 2] != skip_bridge and not (fenced and corridor[to] == 0) and (_stamp[to] != sid or _g[to] > ng):
					_stamp[to] = sid
					_g[to] = ng
					_par[to] = j
					_via_bridge[to] = jp[k + 2]
					_push(ng + _h(to, goal, gx, gz), to)
	return PackedInt32Array()


func _add_jump(a: int, b: int, cost_milli: int, index: int) -> void:
	var jp: PackedInt32Array = _jumps.get(a, PackedInt32Array())
	jp.append_array(PackedInt32Array([b, cost_milli, index]))
	_jumps[a] = jp


func _blocked(j: int, fenced: bool, corridor: PackedByteArray) -> bool:
	return _cost[j] >= BLOCKED or (fenced and corridor[j] == 0)


func _h(j: int, goal: int, gx: int, gz: int) -> float:
	if goal < 0:
		return 0.0
	var dx: int = absi(j % _rw - gx)
	var dz: int = absi(floori(float(j) / float(_rw)) - gz)
	return (float(maxi(dx, dz)) + OCT * float(mini(dx, dz))) * H_WEIGHT


#Walks PAR back from the goal; a cell reached by the relaxed jump edge records that edge's bridge index.
func _trace(goal: int) -> PackedInt32Array:
	var rev: PackedInt32Array = PackedInt32Array()
	var k: int = goal
	while k >= 0:
		rev.append(k)
		k = _par[k]
	rev.reverse()
	for i: int in range(1, rev.size()):
		if _via_bridge[rev[i]] >= 0:
			last_bridges.append(_via_bridge[rev[i]])
	return rev


func _push(f: float, j: int) -> void:
	if _hn >= _hf.size():
		_hf.resize(_hn * 2)
		_hj.resize(_hn * 2)
	var i: int = _hn
	_hn += 1
	while i > 0:
		var p: int = (i - 1) >> 1
		if _hf[p] <= f:
			break
		_hf[i] = _hf[p]
		_hj[i] = _hj[p]
		i = p
	_hf[i] = f
	_hj[i] = j


func _pop() -> int:
	var top: int = _hj[0]
	_hn -= 1
	var n: int = _hn
	var lf: float = _hf[n]
	var lj: int = _hj[n]
	var i: int = 0
	while true:
		var c: int = 2 * i + 1
		if c >= n:
			break
		if c + 1 < n and _hf[c + 1] < _hf[c]:
			c += 1
		if _hf[c] >= lf:
			break
		_hf[i] = _hf[c]
		_hj[i] = _hj[c]
		i = c
	_hf[i] = lf
	_hj[i] = lj
	return top
