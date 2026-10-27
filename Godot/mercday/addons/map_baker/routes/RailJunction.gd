@tool
class_name RailJunction extends RefCounted
#Junction curves: a cubic fillet between two trunk lines that meet at a station node.
#Entries {id, from, to (line ids), junction, node, ia, ib, pts, off, radius, defl, defl_fit} follow the spur; trunks()
#drops them. defl is the chord deflection CHORD_K samples out (the 30..100 filter), defl_fit the fitted angle d in deg.
#Station plots come from BakeSettlementLayout (downstream of rail_mask), so the RECT_CLEAR test runs in BakeStations
#and the rail tests, not in the radius loop here.

const MIN_DEFL: float = 30.0  #deg
const MAX_DEFL: float = 100.0
const CHORD_K: int = 32
const R_START: float = 30.0  #px
const R_STEP: float = 2.0
const R_MIN_J: float = 20.0
const R_FLOOR: float = 22.0  #min RailSpur.radius(c).x
const RECT_CLEAR: float = 3.0  #px from any station plot rect
const CROSS_PX: float = 3.0
const END_PX: float = 1.0
const TAN_SPAN: int = 6
const K_LO: int = 3
const K_HI: int = 80
const FIT_PX: float = 2.0  #max |s - T| + |t - T| of the chosen tangent sample pair
const D_MIN: float = 0.087  #rad


static func trunks(aligned: Array) -> Array:
	return aligned.filter(func(r: Dictionary) -> bool: return not r.has("junction"))


#{"entries", "curves", "log", "error"}; the station plot rects are not known at stage 3 (see header).
static func build(aligned: Array) -> Dictionary:
	var tr: Array = aligned.filter(func(r: Dictionary) -> bool: return not r.has("join") and not r.has("junction"))
	var entries: Array = []
	var curves: Array = []
	var notes: PackedStringArray = PackedStringArray()
	var stat: Array = [[], [], [], 0]  #radii, trims, apexes, crossings
	for i: int in tr.size():
		for j: int in range(i + 1, tr.size()):
			for e: int in 4:
				var got: Dictionary = _pair(tr[i], e >> 1, tr[j], e & 1, aligned, "J%02d" % (entries.size() + 1))
				if got.has("error"):
					return {"entries": [], "curves": [], "log": notes, "error": got["error"]}
				if got.has("entry"):
					var c: Dictionary = got["curve"]
					notes.append(String(got["text"]))
					entries.append(got["entry"])
					curves.append(c)
					(stat[0] as Array).append(float(c["radius"]))
					(stat[1] as Array).append_array([float(c["trim_a"]), float(c["trim_b"])])
					(stat[2] as Array).append(float(got["apex"]))
					stat[3] = int(stat[3]) + int(got["cross"])
	var v: Array = [0.0, 0.0, 0.0, 0.0, 0.0] if entries.is_empty() else [(stat[0] as Array).min(), (stat[0] as Array).max(),
		(stat[1] as Array).min(), (stat[1] as Array).max(), (stat[2] as Array).max()]
	notes.insert(0, "junctions %d radius %.0f/%.0f trim %.1f/%.1f apex max %.1f crossings %d" % [entries.size(), v[0],
		v[1], v[2], v[3], v[4], stat[3]])
	return {"entries": entries, "curves": curves, "log": notes, "error": ""}


#{} when a and b do not meet in range, {"error"} when no radius fits, else the curve.
static func _pair(a: Dictionary, ea: int, b: Dictionary, eb: int, aligned: Array, id: String) -> Dictionary:
	var node: String = String(a["to" if ea == 1 else "from"])
	if node != String(b["to" if eb == 1 else "from"]):
		return {}
	var la: PackedVector2Array = RouteRail.flat_pts(a["pts"])
	var lb: PackedVector2Array = RouteRail.flat_pts(b["pts"])
	if la.size() < 2 or lb.size() < 2:
		return {}
	if ea == 1: la.reverse()
	if eb == 1: lb.reverse()
	var defl: float = _defl(la, lb)
	if la[0].distance_to(lb[0]) > END_PX or defl < MIN_DEFL or defl > MAX_DEFL:
		return {}
	var pair: String = "%s/%s at %s defl %.1f" % [a["id"], b["id"], node, defl]
	var tan_a: PackedVector2Array = _tans(la)
	var tan_b: PackedVector2Array = _tans(lb)
	for k: int in int((R_START - R_MIN_J) / R_STEP) + 1:
		var r: float = R_START - R_STEP * k
		var f: Array = _fit(la, lb, tan_a, tan_b, r)
		if float(f[0]) > FIT_PX:
			continue
		var ka: int = int(f[1])
		var kb: int = int(f[2])
		var d: float = float(f[5])
		var hk: float = 4.0 / 3.0 * tan(d / 4.0) / tan(d / 2.0)
		var c: PackedVector2Array = RailSpur.bezier(la[ka], la[ka] - tan_a[ka] * hk * float(f[3]),
			lb[kb] - tan_b[kb] * hk * float(f[4]), lb[kb], true)
		var rmin: float = RailSpur.radius(c).x
		if rmin < R_FLOOR:
			continue
		var ia: int = la.size() - 1 - ka if ea == 1 else ka
		var ib: int = lb.size() - 1 - kb if eb == 1 else kb
		var apex: float = INF
		var flat: Array = []
		for q: Vector2 in c:
			flat.append_array([q.x, q.y])
			apex = minf(apex, q.distance_to(la[0]))
		var cross: PackedStringArray = _crossings(c, aligned, String(a["id"]), String(b["id"]))
		var trims: Array = [_arc(la, ka), _arc(lb, kb)]
		var fit: float = rad_to_deg(d)
		var text: String = "junction %s %s ia %d ib %d d %.1f R %.0f rmin %.1f trim %.1f/%.1f apex %.1f n %d" % [
			id, pair, ia, ib, fit, r, rmin, trims[0], trims[1], apex, c.size()]
		var entry: Dictionary = {"id": id, "from": a["id"], "to": b["id"], "junction": true, "node": node, "ia": ia,
			"ib": ib, "pts": flat, "off": range(c.size()).map(func(_i: int) -> float: return 0.0), "radius": r,
			"defl": defl, "defl_fit": fit}
		var curve: Dictionary = {"id": id, "a": a["id"], "b": b["id"], "node": node, "node_pt": [la[0].x, la[0].y],
			"ta": [c[0].x, c[0].y], "tb": [c[c.size() - 1].x, c[c.size() - 1].y], "trim_a": trims[0], "trim_b": trims[1],
			"radius": r, "defl": defl, "defl_fit": fit, "pts": flat}
		return {"entry": entry, "curve": curve, "apex": apex, "cross": cross.size(),
			"text": text + ("" if cross.is_empty() else " crosses " + ",".join(cross))}
	return {"error": "junction %s: no radius %.0f..%.0f fits" % [pair, R_START, R_MIN_J]}


static func _defl(la: PackedVector2Array, lb: PackedVector2Array) -> float:
	var u: Vector2 = (la[mini(CHORD_K, la.size() - 1)] - la[0]).normalized()
	var v: Vector2 = (lb[mini(CHORD_K, lb.size() - 1)] - lb[0]).normalized()
	return rad_to_deg(acos(clampf(-u.dot(v), -1.0, 1.0)))


#Along-leg length from the node (sample 0) to sample k, the walk length MapRailJunctions.splice measures.
static func _arc(leg: PackedVector2Array, k: int) -> float:
	var s: float = 0.0
	for i: int in k:
		s += leg[i].distance_to(leg[i + 1])
	return s


#Unit tangents away from the node for samples 0..K_HI, over TAN_SPAN samples each side.
static func _tans(leg: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in mini(K_HI, leg.size() - 1) + 1:
		out.append((leg[mini(leg.size() - 1, k + TAN_SPAN)] - leg[maxi(0, k - TAN_SPAN)]).normalized())
	return out


#[err, ka, kb, s, t, d]: the tangent sample pair whose tangent lines meet s and t px out, closest to R tan(d / 2) each.
static func _fit(la: PackedVector2Array, lb: PackedVector2Array, tan_a: PackedVector2Array, tan_b: PackedVector2Array,
		r: float) -> Array:
	var best: Array = [INF, 0, 0, 0.0, 0.0, 0.0]
	for ka: int in range(K_LO, tan_a.size()):
		var va: Vector2 = -tan_a[ka]
		for kb: int in range(K_LO, tan_b.size()):
			var vb: Vector2 = tan_b[kb]
			var det: float = va.cross(vb)
			if absf(det) < 1e-6:
				continue
			var w: Vector2 = lb[kb] - la[ka]
			var s: float = w.cross(vb) / det
			var t: float = va.cross(w) / det
			var d: float = acos(clampf(va.dot(vb), -1.0, 1.0))
			if s <= 0.0 or t <= 0.0 or d < D_MIN:
				continue
			var e: float = absf(s - r * tan(d / 2.0)) + absf(t - r * tan(d / 2.0))
			if e < float(best[0]):
				best = [e, ka, kb, s, t, d]
	return best


#Min distance of any junction curve sample in aligned to the plot rect [x0, z0, x1, z1]; INF when none.
static func rect_gap(aligned: Array, rect: Array) -> float:
	var lo: Vector2 = Vector2(float(rect[0]), float(rect[1]))
	var hi: Vector2 = Vector2(float(rect[2]), float(rect[3]))
	var g: float = INF
	for j: Dictionary in aligned.filter(func(r: Dictionary) -> bool: return r.has("junction")):
		for q: Vector2 in RouteRail.flat_pts(j["pts"]):
			g = minf(g, Vector2(maxf(maxf(lo.x - q.x, q.x - hi.x), 0.0), maxf(maxf(lo.y - q.y, q.y - hi.y), 0.0)).length())
	return g


#Ids of the other lines with a sample within CROSS_PX of the curve (logged, not an error).
static func _crossings(c: PackedVector2Array, aligned: Array, a_id: String, b_id: String) -> PackedStringArray:
	var box: Rect2 = Rect2(c[0], Vector2.ZERO)
	for q: Vector2 in c:
		box = box.expand(q)
	box = box.grow(CROSS_PX)
	var cs: Array = Array(c)
	var hit: PackedStringArray = PackedStringArray()
	for line: Dictionary in aligned:
		var lid: String = String(line["id"])
		var skip: bool = line.has("junction") or lid == a_id or lid == b_id
		for p: Vector2 in (PackedVector2Array() if skip else RouteRail.flat_pts(line["pts"])):
			if box.has_point(p) and cs.any(func(q: Vector2) -> bool: return q.distance_to(p) <= CROSS_PX):
				hit.append(lid)
				break
	return hit
