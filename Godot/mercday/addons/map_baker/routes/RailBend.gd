@tool
class_name RailBend extends RefCounted
#Trunk bend relaxation on a 1 px resample with both endpoints fixed. A pass marks every
#sample whose bogie chord cut is over CUT_TARGET plus its neighbours within one chord of arc, and moves each marked
#interior sample W of the way to the mean of RADIUS samples each side. Only mid-line windows (centre over CHORD_PX of
#arc from both ends) must reach the target; windows nearer an endpoint are best effort.

const CHORD_PX: float = 14.56  #MapTrainConsist LEN engine 13.0 * KP 1.4 * BOGIE 0.8
const CUT_TARGET: float = 0.8  #px; the train and rail bend checks allow 1.0
const SHIFT_MAX_PX: float = 6.0
const LEN_TOL: float = 0.02
const MAX_PASSES: int = 400
const W: float = 0.5
const RADIUS: Vector3i = Vector3i(3, 5, 8)  #passes 1-100, 101-250, 251-400
const BAND: Vector2i = Vector2i(100, 250)


#{pts, off, passes, cut_before, cut_after, shift_max, len_before, len_after, error}; the cuts are mid-line maxima.
#No mid-line window over target returns pts and off unchanged with passes 0.
static func relax(pts: PackedVector2Array, off: PackedFloat32Array) -> Dictionary:
	var q: PackedVector2Array = RailAlign.resample(pts, 1.0)
	var cen: Array = _census(q, CHORD_PX * 0.5)
	var before: float = cen[2]
	var passes: int = 0
	while float(cen[2]) > CUT_TARGET and passes < MAX_PASSES:
		passes += 1
		var r: int = RADIUS.x if passes <= BAND.x else (RADIUS.y if passes <= BAND.y else RADIUS.z)
		q = RailAlign.resample(_pass(q, cen, r), 1.0)
		cen = _census(q, CHORD_PX * 0.5)
	var cut: float = cen[2]
	var len0: float = _cum(pts)[pts.size() - 1]
	var out: Dictionary = {"pts": pts, "off": off, "passes": passes, "cut_before": before, "cut_after": cut,
		"shift_max": 0.0, "len_before": len0, "len_after": len0, "error": ""}
	if passes == 0:
		return out
	var fol: Array = _follow(pts, off, q)
	out.merge({"pts": q, "off": fol[0], "shift_max": fol[1], "len_after": _cum(q)[q.size() - 1]}, true)
	var drift: float = absf(float(out["len_after"]) - len0)
	if cut > CUT_TARGET:
		out["error"] = "mid-line cut %.2f over %.2f after %d passes" % [cut, CUT_TARGET, passes]
	elif float(fol[1]) > SHIFT_MAX_PX:
		out["error"] = "shift %.2f over %.1f px" % [float(fol[1]), SHIFT_MAX_PX]
	elif drift > LEN_TOL * len0:
		out["error"] = "length drift %.2f over 2%% of %.1f" % [drift, len0]
	return out


#Chord cut |(a + b) / 2 - p[i]| per sample, -1 where the centre is within edge px of arc (>= CHORD_PX / 2) of an end.
static func cuts(p: PackedVector2Array, edge: float) -> PackedFloat32Array:
	return _census(p, edge)[0]


static func figures(r: Dictionary) -> String:
	return "passes %d cut %.2f -> %.2f shift %.2f len %.1f -> %.1f" % [int(r["passes"]), float(r["cut_before"]),
		float(r["cut_after"]), float(r["shift_max"]), float(r["len_before"]), float(r["len_after"])]


static func row(id: String, r: Dictionary) -> Dictionary:
	return {"id": id, "passes": r["passes"], "cut_before": r["cut_before"], "cut_after": r["cut_after"],
		"shift_max": r["shift_max"], "len_before": r["len_before"], "len_after": r["len_after"]}


static func summary(rows: Array) -> String:
	var v: Array = [0, 0.0, 0.0, 0.0, 0]  #trunks relaxed, cut before, cut after, shift, passes
	for r: Dictionary in rows:
		v = [int(v[0]) + int(int(r["passes"]) > 0), maxf(float(v[1]), float(r["cut_before"])),
			maxf(float(v[2]), float(r["cut_after"])), maxf(float(v[3]), float(r["shift_max"])),
			maxi(int(v[4]), int(r["passes"]))]
	return "bends %d trunks relaxed, cut max %.2f -> %.2f, shift max %.2f, passes max %d" % v


static func _cum(p: PackedVector2Array) -> PackedFloat64Array:
	var cum: PackedFloat64Array = PackedFloat64Array([0.0])
	for i: int in range(1, p.size()):
		cum.append(cum[i - 1] + p[i - 1].distance_to(p[i]))
	return cum


#[cuts, cum, max cut of the mid-line windows]
static func _census(p: PackedVector2Array, edge: float) -> Array:
	var n: int = p.size()
	var cum: PackedFloat64Array = _cum(p)
	var c: PackedFloat32Array = PackedFloat32Array()
	c.resize(n)
	c.fill(-1.0)
	var h: float = CHORD_PX * 0.5
	var mid: float = 0.0
	for i: int in n:
		if cum[i] > edge and cum[n - 1] - cum[i] > edge:
			c[i] = ((_at(p, cum, cum[i] - h) + _at(p, cum, cum[i] + h)) * 0.5).distance_to(p[i])
			if cum[i] > CHORD_PX and cum[n - 1] - cum[i] > CHORD_PX:
				mid = maxf(mid, c[i])
	return [c, cum, mid]


static func _at(p: PackedVector2Array, cum: PackedFloat64Array, s: float) -> Vector2:
	var k: int = clampi(cum.bsearch(s), 1, p.size() - 1)
	var seg: float = cum[k] - cum[k - 1]
	return p[k] if seg <= 0.0 else p[k - 1].lerp(p[k], clampf((s - cum[k - 1]) / seg, 0.0, 1.0))


static func _pass(p: PackedVector2Array, cen: Array, r: int) -> PackedVector2Array:
	var c: PackedFloat32Array = cen[0]
	var cum: PackedFloat64Array = cen[1]
	var n: int = p.size()
	var mark: PackedByteArray = PackedByteArray()
	mark.resize(n)
	for i: int in n:
		if c[i] <= CUT_TARGET:
			continue
		var j: int = i
		while j > 0 and cum[i] - cum[j - 1] <= CHORD_PX:
			j -= 1
		while j < n and cum[j] - cum[i] <= CHORD_PX:
			mark[j] = 1
			j += 1
	var out: PackedVector2Array = p.duplicate()
	for i: int in range(1, n - 1):
		if mark[i] == 0:
			continue
		var lo: int = maxi(0, i - r)
		var hi: int = mini(n - 1, i + r)
		var sum: Vector2 = Vector2.ZERO
		for k: int in range(lo, hi + 1):
			sum += p[k]
		out[i] = p[i] + W * (sum / float(hi - lo + 1) - p[i])
	return out


#[off of the old sample nearest each new one by arc-length fraction, shift_max over the whole old line]. A segment
#ending within arc reach of old[m - 1] cannot be nearer than best (triangle inequality), so the search skips it.
static func _follow(old: PackedVector2Array, off: PackedFloat32Array, q: PackedVector2Array) -> Array:
	var ca: PackedFloat64Array = _cum(old)
	var cb: PackedFloat64Array = _cum(q)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(q.size())
	var top: float = 0.0
	for j: int in q.size():
		var s: float = cb[j] / cb[cb.size() - 1] * ca[ca.size() - 1]
		var k: int = clampi(ca.bsearch(s), 0, old.size() - 1)
		out[j] = off[k - 1] if k > 0 and s - ca[k - 1] < ca[k] - s else off[k]
		var best: float = q[j].distance_to(old[k])
		var m: int = 1
		while m < old.size():
			var reach: float = ca[m - 1] + q[j].distance_to(old[m - 1]) - best
			if reach < ca[m]:
				best = minf(best, q[j].distance_to(Geometry2D.get_closest_point_to_segment(q[j], old[m - 1], old[m])))
			m = m + 1 if reach < ca[m] else ca.bsearch(reach, false)
		top = maxf(top, best)
	return [out, top]
