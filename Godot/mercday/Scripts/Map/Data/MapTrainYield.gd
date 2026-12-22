class_name MapTrainYield extends RefCounted
#Per train row a monotone piecewise linear warp tau(m) from campaign minute m to timetable minute (knots with m and t
#non-decreasing, identity outside them), planned from merc party windows on crossing points so an ambient train is off
#a crossing while a party holds it. The train slows or speeds ahead of the cover, stands on the open line when no stand
#lies behind it, and returns to its timetable at later stands within one cycle. A window no shape clears is listed in
#fallbacks(). The warp is a pure function of the window list; nothing here reads the clock.

enum Kind { DWELL, FOLD, TERMINAL, LONG }

const SLOW: int = 0
const FAST: int = 1
const REASON_CAP: String = "shift over cap"
const REASON_RECOVERY: String = "no recovery in one cycle"
const REASON_CLEAR: String = "does not clear"
const REASON_LIMIT: String = "planning step limit"

#Set by the test runner: fallback warnings are counted but not pushed.
static var mute_warnings: bool = false

var _table: MapVehicleTimetable = null
var _cross: MapTrainCrossings = null
var _rows: PackedInt32Array = PackedInt32Array()
var _stands: Dictionary = {}  #row -> PackedFloat64Array of (t_in, t_out, kind) in local minutes, sorted
var _off: Dictionary = {}
var _cyc: Dictionary = {}
var _km: Dictionary = {}  #row -> PackedFloat64Array of knot minutes m
var _kt: Dictionary = {}  #row -> PackedFloat64Array of knot timetable minutes t
var _open: Dictionary = {}  #row -> PackedFloat64Array of [m0, m1) pairs the train stands on the open line
var _rel: Dictionary = {}  #row -> PackedFloat64Array of release minutes of the kept episodes, ascending
var _fallbacks: Array[Dictionary] = []
var _fell: Dictionary = {}  #pair key -> true
var _listed: Dictionary = {}  #window key -> true, for the last build
var _warned: Dictionary = {}  #window key -> true, kept over builds
#Counts of the last build: episodes, slow, fast, open (open-line stops), fallback, skipped (stops), lingered and cut
#(minutes), shift (largest absolute shift), slope_min and slope_max (run slopes of the kept shapes), warnings.
var counts: Dictionary = {}

func _init(table: MapVehicleTimetable = null, crossings: MapTrainCrossings = null) -> void:
	_table = table
	_cross = crossings
	_reset_counts()
	if table == null or crossings == null:
		return
	_rows = crossings.rows()
	for i: int in _rows:
		var r: Dictionary = table.row(i)
		_off[i] = int(r.get("offset_min", 0))
		_cyc[i] = table.cycle_of(i)
		_stands[i] = _stand_list(PackedFloat32Array(r.get("seg", []) as Array))

func _reset_counts() -> void:
	counts = {"episodes": 0, "slow": 0, "fast": 0, "open": 0, "fallback": 0, "skipped": 0, "lingered": 0.0, "cut": 0.0,
		"shift": 0.0, "slope_min": 1.0, "slope_max": 1.0, "warnings": int(counts.get("warnings", 0))}

#The timetable minute of row i at campaign minute m.
func eff(i: int, m: float) -> float:
	return _eff_in(_km.get(i, PackedFloat64Array()), _kt.get(i, PackedFloat64Array()), m)

#The smallest campaign minute at which eff(i, m) reaches t.
func real_at(i: int, t: float) -> float:
	return _real_in(_km.get(i, PackedFloat64Array()), _kt.get(i, PackedFloat64Array()), t)

func has_knots(i: int) -> bool:
	return not (_km.get(i, PackedFloat64Array()) as PackedFloat64Array).is_empty()

#True while m lies inside the knot span of row i.
func in_span(i: int, m: float) -> bool:
	var km: PackedFloat64Array = _km.get(i, PackedFloat64Array())
	return not km.is_empty() and m >= km[0] and m < km[km.size() - 1]

#Knots of row i as (m, t) pairs.
func knots(i: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var km: PackedFloat64Array = _km.get(i, PackedFloat64Array())
	var kt: PackedFloat64Array = _kt.get(i, PackedFloat64Array())
	for j: int in km.size():
		out.append(Vector2(km[j], kt[j]))
	return out

#Replaces the warp of row i with the (m, t) knots of ms and ts and the open-line stands of opens ([m0, m1) pairs).
func set_knots(i: int, ms: PackedFloat64Array, ts: PackedFloat64Array,
		opens: PackedFloat64Array = PackedFloat64Array()) -> void:
	_km[i] = ms.duplicate()
	_kt[i] = ts.duplicate()
	_open[i] = opens.duplicate()
	_rel.erase(i)

#True while row i stands on the open line at m: a run of slope 0 between two knots.
func standing(i: int, m: float) -> bool:
	return standing_until(i, m) > m

#End of the open-line stand of row i that holds m, else m.
func standing_until(i: int, m: float) -> float:
	var op: PackedFloat64Array = _open.get(i, PackedFloat64Array())
	for j: int in range(0, op.size(), 2):
		if m >= op[j] and m < op[j + 1]:
			return op[j + 1]
	return m

#True when a train row covers the crossing point zone at m under its warp, a standing consist counted.
func held_at(zone: int, m: int) -> bool:
	if _cross == null:
		return false
	for i: int in _cross.rows_on(zone):
		if _cross.covers_at(i, floori(eff(i, float(m))), zone, standing(i, float(m))):
			return true
	return false

#Windows of the last build that no shape cleared: {row, zone, enter, leave, entry_id, lead, reason, cover_len}.
func fallbacks() -> Array[Dictionary]:
	return _fallbacks.duplicate(true)

#Plans every train row from the crossing windows ({zone, enter, leave, entry_id, known_from, retired_at}); minute is
#the rebuild minute and does not change the result. For each known_from or retired_at stamp k in order, the windows
#live at k (known_from <= k < retired_at) are cleared by episodes that place no knot before k.
func build(windows: Array[Dictionary], _minute: int = 0) -> void:
	_km.clear()
	_kt.clear()
	_open.clear()
	_rel.clear()
	_fallbacks.clear()
	_fell.clear()
	_listed.clear()
	_reset_counts()
	if _cross == null:
		return
	var by_row: Dictionary = {}
	var stamps: Dictionary = {}
	for p: Dictionary in _pairs(windows):
		var list: Array[Dictionary] = by_row.get(p["i"], [] as Array[Dictionary])
		list.append(p)
		by_row[p["i"]] = list
		stamps[int(p["kf"])] = true
		if int(p["ret"]) < MapVehicleConst.NEVER_MIN:
			stamps[int(p["ret"])] = true
	var ks: Array = stamps.keys()
	ks.sort()
	for k: int in ks:
		for i: int in _rows:
			var live: Array[Dictionary] = []
			for p: Dictionary in by_row.get(i, [] as Array[Dictionary]):
				if int(p["kf"]) <= k and k < int(p["ret"]):
					live.append(p)
			if not live.is_empty():
				_plan_row(i, k, live)

#(cover, window) pairs: each window against every cover of a row on its zone that a shift up to the cap can reach.
func _pairs(windows: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var reach: float = float(MapVehicleConst.TRAIN_YIELD_SHIFT_MAX + MapVehicleConst.TRAIN_YIELD_MARGIN_MIN)
	for w: Dictionary in windows:
		var z: int = int(w.get("zone", -1))
		var w0: float = float(w.get("enter", 0))
		var w1: float = float(w.get("leave", 0))
		for i: int in _cross.rows_on(z):
			var cyc: float = float(_cyc[i])
			if cyc <= 0.0:
				continue
			for c: Vector3 in _cross.cover_intervals(i):
				if int(c.x) != z:
					continue
				var length: float = c.z - c.y
				var base: float = float(_off[i]) + c.y
				for n: int in range(ceili((w0 - reach - length - base) / cyc), floori((w1 + reach - base) / cyc) + 1):
					var a: float = base + n * cyc
					out.append({"i": i, "a": a, "b": a + length, "w0": w0, "w1": w1, "z": z, "w": w,
						"kf": int(w.get("known_from", 0)), "ret": int(w.get("retired_at", MapVehicleConst.NEVER_MIN)),
						"key": "%d:%d:%d:%d:%d" % [i, int(w.get("entry_id", -1)), z, int(w0), int(a)]})
	return out

func _plan_row(i: int, k: int, live: Array[Dictionary]) -> void:
	var prev_end: float = float(k)
	for _n: int in live.size() * 4 + 8:
		var first: Dictionary = _first_unclear(i, live)
		if first.is_empty():
			return
		var first_ra: float = real_at(i, first["a"])
		for r: float in _rel.get(i, PackedFloat64Array()):
			if r <= first_ra:
				prev_end = maxf(prev_end, r)
		prev_end = _episode(i, first, live, k, prev_end)
	var left: Array[Dictionary] = []
	var p_left: Dictionary = _first_unclear(i, live)
	while not p_left.is_empty():
		left.append(p_left)
		_fell[p_left["key"]] = true
		p_left = _first_unclear(i, live)
	for q: Dictionary in left:
		_fell.erase(q["key"])
	if not left.is_empty():
		_fall(i, left, REASON_LIMIT)

#The live pair of row i that is neither cleared nor fallen and meets its cover first under the warp; empty when none.
func _first_unclear(i: int, live: Array[Dictionary]) -> Dictionary:
	var km: PackedFloat64Array = _km.get(i, PackedFloat64Array())
	var kt: PackedFloat64Array = _kt.get(i, PackedFloat64Array())
	var first: Dictionary = {}
	var first_ra: float = INF
	for p: Dictionary in live:
		if _fell.has(p["key"]) or _clear(p, km, kt):
			continue
		var ra: float = _real_in(km, kt, p["a"])
		if ra < first_ra:
			first = p
			first_ra = ra
	return first

#Clears the cluster of pair p from the warp so far; returns the release minute, or prev_end after a fallback.
func _episode(i: int, p: Dictionary, live: Array[Dictionary], k: int, prev_end: float) -> float:
	var km: PackedFloat64Array = _km.get(i, PackedFloat64Array())
	var kt: PackedFloat64Array = _kt.get(i, PackedFloat64Array())
	var cl: Array[Dictionary] = _cluster(i, p, live)
	var a_first: float = INF
	var b_last: float = -INF
	for q: Dictionary in cl:
		a_first = minf(a_first, q["a"])
		b_last = maxf(b_last, q["b"])
	var ahead: float = float(MapVehicleConst.TRAIN_YIELD_AHEAD_MIN)
	var s: float = maxf(maxf(_real_in(km, kt, a_first) - ahead, float(k)), prev_end)
	var ts: float = _eff_in(km, kt, s)
	var d0: float = s - ts
	var margin: float = float(MapVehicleConst.TRAIN_YIELD_MARGIN_MIN)
	var best: Dictionary = {}
	var any_in_cap: bool = false
	var no_recovery: bool = false
	var recovered: bool = false
	for q: Dictionary in cl:
		for d: float in [float(q["w1"]) + margin - float(q["a"]), float(q["w0"]) - margin - float(q["b"])]:
			if absf(d) > MapVehicleConst.TRAIN_YIELD_SHIFT_MAX:
				continue
			any_in_cap = true
			var kind: int = SLOW if d >= d0 else FAST
			var shape: Dictionary = _slow(i, s, ts, d, a_first) if kind == SLOW else _fast(i, s, ts, d, a_first, b_last)
			if shape.is_empty():
				continue
			var stats: Dictionary = {"skipped": 0, "cut": 0.0, "lingered": 0.0}
			var rec: PackedFloat64Array = _recover(i, shape["m_end"], shape["t_end"], stats)
			if rec.is_empty():
				no_recovery = true
				continue
			recovered = true
			var seg: PackedFloat64Array = shape["knots"]
			seg.append_array(rec)
			var nk: Array[PackedFloat64Array] = _splice(km, kt, s, seg)
			if not _clears(cl, live, nk[0], nk[1], ts, shape["t_end"]):
				continue
			if best.is_empty() or absf(d) < float(best["d"]) or (absf(d) == float(best["d"]) and kind == SLOW
					and int(best["kind"]) == FAST):
				best = {"d": absf(d), "kind": kind, "km": nk[0], "kt": nk[1], "shape": shape, "stats": stats}
	if best.is_empty():
		var why: String = REASON_CLEAR if recovered or (any_in_cap and not no_recovery) else REASON_RECOVERY
		_fall(i, cl, why if any_in_cap else REASON_CAP)
		return prev_end
	_km[i] = best["km"]
	_kt[i] = best["kt"]
	var rel: PackedFloat64Array = PackedFloat64Array()
	for r: float in _rel.get(i, PackedFloat64Array()):
		if r <= s:
			rel.append(r)
	rel.append(float((best["shape"] as Dictionary)["m_end"]))
	_rel[i] = rel
	var op: PackedFloat64Array = PackedFloat64Array()
	var old: PackedFloat64Array = _open.get(i, PackedFloat64Array())
	for j: int in range(0, old.size(), 2):
		if old[j] < s:
			op.append_array([old[j], minf(old[j + 1], s)])
	var shape_kept: Dictionary = best["shape"]
	op.append_array(shape_kept["open"])
	_open[i] = op
	var stats_kept: Dictionary = best["stats"]
	counts["episodes"] += 1
	counts["slow" if int(best["kind"]) == SLOW else "fast"] += 1
	counts["open"] += 1 if not (shape_kept["open"] as PackedFloat64Array).is_empty() else 0
	counts["skipped"] += int(stats_kept["skipped"])
	counts["cut"] += float(stats_kept["cut"]) + float(shape_kept["cut"])
	counts["lingered"] += float(stats_kept["lingered"]) + float(shape_kept["linger"])
	counts["shift"] = maxf(float(counts["shift"]), float(best["d"]))
	counts["slope_min"] = minf(float(counts["slope_min"]), float(shape_kept["rho"]))
	counts["slope_max"] = maxf(float(counts["slope_max"]), float(shape_kept["rho"]))
	return float(shape_kept["m_end"])

#Pair p and the live pairs of row i on covers that overlap p's span or follow it with no stand between.
func _cluster(i: int, p: Dictionary, live: Array[Dictionary]) -> Array[Dictionary]:
	var lo: float = p["a"]
	var hi: float = p["b"]
	var grew: bool = true
	while grew:
		grew = false
		for q: Dictionary in live:
			if _fell.has(q["key"]) or float(q["b"]) <= hi and float(q["a"]) >= lo:
				continue
			var overlap: bool = float(q["a"]) <= hi and float(q["b"]) >= lo
			if overlap or (float(q["a"]) > hi and not _stand_between(i, hi, q["a"])):
				lo = minf(lo, q["a"])
				hi = maxf(hi, q["b"])
				grew = true
	var out: Array[Dictionary] = []
	for q: Dictionary in live:
		if not _fell.has(q["key"]) and float(q["a"]) >= lo and float(q["b"]) <= hi:
			out.append(q)
	return out

func _stand_between(i: int, x: float, y: float) -> bool:
	var st: PackedFloat64Array = _stand_from(i, x)
	return not st.is_empty() and st[0] < y

#Every cluster pair, and every live pair whose cover starts between ts and t_rel, clears under (km, kt).
func _clears(cl: Array[Dictionary], live: Array[Dictionary], km: PackedFloat64Array, kt: PackedFloat64Array, ts: float,
		t_rel: float) -> bool:
	for q: Dictionary in live:
		if _fell.has(q["key"]):
			continue
		if (cl.has(q) or (float(q["a"]) >= ts and float(q["a"]) <= t_rel)) and not _clear(q, km, kt):
			return false
	return true

static func _clear(p: Dictionary, km: PackedFloat64Array, kt: PackedFloat64Array) -> bool:
	var margin: float = float(MapVehicleConst.TRAIN_YIELD_MARGIN_MIN)
	return _real_in(km, kt, p["a"]) >= float(p["w1"]) + margin or _real_in(km, kt, p["b"]) <= float(p["w0"]) - margin

#The knots of (km, kt) up to s, then seg (which starts at (s, eff(s))).
static func _splice(km: PackedFloat64Array, kt: PackedFloat64Array, s: float,
		seg: PackedFloat64Array) -> Array[PackedFloat64Array]:
	var nm: PackedFloat64Array = PackedFloat64Array()
	var nt: PackedFloat64Array = PackedFloat64Array()
	for j: int in km.size():
		if km[j] > s:
			break
		nm.append(km[j])
		nt.append(kt[j])
	for j: int in range(0, seg.size(), 2):
		if not nm.is_empty() and nm[nm.size() - 1] == seg[j] and nt[nt.size() - 1] == seg[j + 1]:
			continue
		nm.append(seg[j])
		nt.append(seg[j + 1])
	return [nm, nt]

#Slow shape to a shift d at a: every run from ts to a at one slope not below TRAIN_YIELD_SLOW, the rest a linger at
#the last stand before a, else a stand on the open line at the latest minute no crossing of the row is covered.
func _slow(i: int, s: float, ts: float, d: float, a: float) -> Dictionary:
	var extra: float = d - (s - ts)
	if ts > a or extra < 0.0:
		return {}
	var sts: Array[PackedFloat64Array] = _stands_in(i, ts, a)
	var lens: PackedFloat64Array = PackedFloat64Array()
	var runs: float = a - ts
	for st: PackedFloat64Array in sts:
		lens.append(st[1] - st[0])
		runs -= st[1] - st[0]
	var on_runs: float = minf(extra, runs * (1.0 / MapVehicleConst.TRAIN_YIELD_SLOW - 1.0))
	var rho: float = runs / (runs + on_runs) if runs > 0.0 else 1.0
	var rest: float = extra - on_runs
	var out: PackedFloat64Array = PackedFloat64Array([s, ts])
	var shape: Dictionary = {"knots": out, "t_end": a, "rho": rho, "linger": maxf(rest, 0.0), "cut": 0.0,
		"open": PackedFloat64Array()}
	if rest <= 0.0 or not sts.is_empty():
		if rest > 0.0:
			lens[lens.size() - 1] += rest
		shape["m_end"] = _walk(s, ts, a, rho, sts, lens, out)
		return shape
	var t_stop: int = _open_stop(i, ts, a)
	if t_stop < 0:
		return {}
	var none: Array[PackedFloat64Array] = []
	var m1: float = _walk(s, ts, float(t_stop), rho, none, PackedFloat64Array(), out)
	out.append_array([m1 + rest, float(t_stop)])
	shape["m_end"] = _walk(m1 + rest, float(t_stop), a, rho, none, PackedFloat64Array(), out)
	shape["open"] = PackedFloat64Array([m1, m1 + rest])
	return shape

#Latest whole timetable minute in [ts, a) at which the standing consist of row i covers no crossing; -1 when none.
func _open_stop(i: int, ts: float, a: float) -> int:
	var t: int = ceili(a) - 1
	var low: int = maxi(ceili(ts), t - MapVehicleConst.TRAIN_YIELD_AHEAD_MIN)
	while t >= low:
		if _cross.covered(i, t, true).is_empty() and _cross.covered(i, t, false).is_empty():
			return t
		t -= 1
	return -1

#Fast shape to a shift d at b: every run from ts to b at one slope not above TRAIN_YIELD_FAST; the rest cut from plain
#dwells between ts and a, each down to TRAIN_DWELL_FLOOR_MIN.
func _fast(i: int, s: float, ts: float, d: float, a: float, b: float) -> Dictionary:
	var gain: float = (s - ts) - d
	if ts > a or gain < 0.0:
		return {}
	var sts: Array[PackedFloat64Array] = _stands_in(i, ts, b)
	var lens: PackedFloat64Array = PackedFloat64Array()
	var runs: float = b - ts
	for st: PackedFloat64Array in sts:
		lens.append(st[1] - st[0])
		runs -= st[1] - st[0]
	var run_gain: float = runs * (1.0 - 1.0 / MapVehicleConst.TRAIN_YIELD_FAST) if runs > 0.0 else 0.0
	var rho: float = 1.0
	var left: float = 0.0
	if gain <= run_gain:
		rho = runs / (runs - gain) if gain > 0.0 else 1.0
	else:
		rho = MapVehicleConst.TRAIN_YIELD_FAST
		left = gain - run_gain
	var cut: float = 0.0
	var j: int = sts.size() - 1
	while j >= 0 and left > 0.0:
		var st: PackedFloat64Array = sts[j]
		if int(st[2]) == Kind.DWELL and st[0] == st[3] and st[1] == st[4] and st[1] <= a:
			var c: float = minf(left, lens[j] - MapVehicleConst.TRAIN_DWELL_FLOOR_MIN)
			if c > 0.0:
				lens[j] -= c
				left -= c
				cut += c
		j -= 1
	if left > 0.001:
		return {}
	var out: PackedFloat64Array = PackedFloat64Array([s, ts])
	var m_end: float = _walk(s, ts, b, rho, sts, lens, out)
	return {"knots": out, "m_end": m_end, "t_end": b, "rho": rho, "linger": 0.0, "cut": cut, "open": PackedFloat64Array()}

#Appends the knots from (m, t) to tr: runs at slope rho, stand j of sts over lens[j] real minutes (a linger stands at
#its first minute, a cut or skip passes it faster). Returns the real minute at tr.
static func _walk(m: float, t: float, tr: float, rho: float, sts: Array[PackedFloat64Array], lens: PackedFloat64Array,
		out: PackedFloat64Array) -> float:
	for j: int in sts.size():
		var st: PackedFloat64Array = sts[j]
		if st[0] > t:
			m += (st[0] - t) / rho
			t = st[0]
			out.append_array([m, t])
		var length: float = st[1] - st[0]
		if lens[j] > length:
			out.append_array([m + lens[j] - length, t])
		m += lens[j]
		t = st[1]
		out.append_array([m, t])
	if tr > t:
		m += (tr - t) / rho
		out.append_array([m, tr])
	return m

#Knots that bring row i from (m, t) back to tau == m within one cycle; empty when it cannot. Ahead, it lingers at the
#next stand to its scheduled departure; behind, a plain dwell is skipped when the deficit covers it and every other
#stand is shortened down to TRAIN_DWELL_FLOOR_MIN.
func _recover(i: int, m: float, t: float, stats: Dictionary) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array()
	var limit: float = t + float(_cyc.get(i, 0))
	var floor_min: float = float(MapVehicleConst.TRAIN_DWELL_FLOOR_MIN)
	var guard: int = 0
	while absf(m - t) >= 0.5:
		guard += 1
		var st: PackedFloat64Array = _stand_from(i, t)
		if guard > 1024 or st.is_empty() or st[0] > limit:
			return PackedFloat64Array()
		if st[0] > t:
			m += st[0] - t
			t = st[0]
			out.append_array([m, t])
		var late: float = m - t
		var length: float = st[1] - st[0]
		if late < 0.0:
			stats["lingered"] += -late
			m = st[1]
		elif int(st[2]) == Kind.DWELL and st[0] == st[3] and late >= length:
			stats["skipped"] += 1
			stats["cut"] += length
		else:
			var keep: float = clampf(length - late, minf(floor_min, length), length)
			stats["cut"] += length - keep
			m += keep
		t = st[1]
		out.append_array([m, t])
	var x: float = maxf(m, t)
	if out.is_empty():
		out.append_array([x, x])
	else:
		out[out.size() - 2] = x
		out[out.size() - 1] = x
	return out

#Lists every window of the cluster as a fallback and warns once per window.
func _fall(i: int, cl: Array[Dictionary], reason: String) -> void:
	for q: Dictionary in cl:
		_fell[q["key"]] = true
		var w: Dictionary = q["w"]
		var key: String = "%d:%d:%d" % [int(w.get("entry_id", -1)), int(q["z"]), int(q["w0"])]
		if _listed.has(key):
			continue
		_listed[key] = true
		var row: Dictionary = {"row": i, "zone": int(q["z"]), "enter": int(q["w0"]), "leave": int(q["w1"]),
			"entry_id": int(w.get("entry_id", -1)), "lead": int(q["w0"]) - int(q["kf"]), "reason": reason,
			"cover_len": float(q["b"]) - float(q["a"])}
		_fallbacks.append(row)
		counts["fallback"] += 1
		if _warned.has(key):
			continue
		_warned[key] = true
		counts["warnings"] += 1
		if not mute_warnings:
			push_warning("Ambient train row %d passes a party on crossing %d, window %d-%d, lead %d min (%s), cover %.0f min"
				% [i, row["zone"], row["enter"], row["leave"], row["lead"], reason, row["cover_len"]])

#The stand of row i that holds timetable minute t, else the first after it: (start, t_out, kind, t_in, t_out) with
#start t itself inside the stand. Empty when the row has none.
func _stand_from(i: int, t: float) -> PackedFloat64Array:
	var st: PackedFloat64Array = _stands.get(i, PackedFloat64Array())
	var cyc: float = float(_cyc.get(i, 0))
	if st.is_empty() or cyc <= 0.0:
		return PackedFloat64Array()
	var g: float = t - fposmod(t - float(_off[i]), cyc)
	for n: int in range(-1, 3):
		for j: int in range(0, st.size(), 3):
			var t_in: float = g + n * cyc + st[j]
			var t_out: float = g + n * cyc + st[j + 1]
			if t_out > t:
				return PackedFloat64Array([maxf(t_in, t), t_out, st[j + 2], t_in, t_out])
	return PackedFloat64Array()

#Stands of row i between t0 and t1, clipped to them, as _stand_from gives them.
func _stands_in(i: int, t0: float, t1: float) -> Array[PackedFloat64Array]:
	var out: Array[PackedFloat64Array] = []
	var t: float = t0
	while t < t1:
		var st: PackedFloat64Array = _stand_from(i, t)
		if st.is_empty() or st[0] >= t1:
			break
		var clip: PackedFloat64Array = st.duplicate()
		clip[1] = minf(st[1], t1)
		out.append(clip)
		t = st[1]
	return out

#Stands of a seg list (t0, t1, km0, km1 quads in local minutes): adjacent stop quads merged, a stand over the cycle
#wrap joined past the cycle end, each with its Kind.
static func _stand_list(seg: PackedFloat32Array) -> PackedFloat64Array:
	var n: int = seg.size() >> 2
	var lo: float = INF
	var hi: float = -INF
	for q: int in n:
		lo = minf(lo, minf(seg[q * 4 + 2], seg[q * 4 + 3]))
		hi = maxf(hi, maxf(seg[q * 4 + 2], seg[q * 4 + 3]))
	var raw: Array[PackedFloat64Array] = []
	var q: int = 0
	while q < n:
		if not _is_stop(seg, q):
			q += 1
			continue
		var km: float = seg[q * 4 + 2]
		var e: int = q
		while e + 1 < n and _is_stop(seg, e + 1) and seg[(e + 1) * 4 + 2] == km:
			e += 1
		var fold: bool = _is_jump(seg, (q + n - 1) % n) or _is_jump(seg, (e + 1) % n)
		raw.append(PackedFloat64Array([seg[q * 4], seg[e * 4 + 1], km, 1.0 if fold else 0.0]))
		q = e + 1
	if raw.size() > 1 and raw[0][0] <= seg[0] and raw[raw.size() - 1][1] >= seg[(n - 1) * 4 + 1] \
			and raw[0][2] == raw[raw.size() - 1][2]:
		var last: PackedFloat64Array = raw[raw.size() - 1]
		last[1] += raw[0][1] - raw[0][0]
		last[3] = maxf(last[3], raw[0][3])
		raw[raw.size() - 1] = last
		raw.remove_at(0)
	var out: PackedFloat64Array = PackedFloat64Array()
	for r: PackedFloat64Array in raw:
		var kind: int = Kind.LONG
		if r[3] > 0.0:
			kind = Kind.FOLD
		elif absf(r[2] - lo) < 0.001 or absf(r[2] - hi) < 0.001:
			kind = Kind.TERMINAL
		elif absf(r[1] - r[0] - MapVehicleConst.DWELL_TRAIN_MIN) < 0.001:
			kind = Kind.DWELL
		out.append_array([r[0], r[1], float(kind)])
	return out

static func _is_stop(seg: PackedFloat32Array, q: int) -> bool:
	return seg[q * 4 + 3] == seg[q * 4 + 2] and seg[q * 4 + 1] > seg[q * 4]

static func _is_jump(seg: PackedFloat32Array, q: int) -> bool:
	return seg[q * 4 + 1] == seg[q * 4] and seg[q * 4 + 3] != seg[q * 4 + 2]

static func _eff_in(km: PackedFloat64Array, kt: PackedFloat64Array, m: float) -> float:
	var n: int = km.size()
	if n == 0 or m < km[0] or m >= km[n - 1]:
		return m
	var j: int = km.bsearch(m, false) - 1
	if j >= n - 1 or km[j + 1] <= km[j]:
		return m if j >= n - 1 else kt[j + 1]
	return kt[j] + (kt[j + 1] - kt[j]) * (m - km[j]) / (km[j + 1] - km[j])

static func _real_in(km: PackedFloat64Array, kt: PackedFloat64Array, t: float) -> float:
	var n: int = kt.size()
	if n == 0 or t <= kt[0] or t > kt[n - 1]:
		return t
	var j: int = kt.bsearch(t, true)
	return km[j - 1] + (km[j] - km[j - 1]) * (t - kt[j - 1]) / (kt[j] - kt[j - 1])
