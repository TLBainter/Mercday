@tool
class_name RailSpur extends RefCounted
#Places each "spur": true rail line as a smooth Bezier from its station track onto a trunk that ends at its "to" station.

const SEARCH_R: float = 120.0  #px (75.5 km) from the station to a candidate join J
const ANGLES: Array[int] = [0, 5, 10, 15, 20, 25, 30, 35, 40, 45]  #junction angle a, deg; > 45 never built
const ANG_PREF: float = 20.0  #deg; above it W_ANG2 also applies
const W_ANG: float = 0.2
const W_ANG2: float = 2.0
const R_MIN: float = 30.0  #px; reject a curve with any 3-point radius below it
const R_PREF: float = 40.0
const W_R: float = 10.0
const R_SPAN: int = 3
const K_H: float = 0.45  #Bezier handle length / chord
const BEZ_STEPS: int = 200
const CLEAR_PX: float = 6.0  #min gap to any other line sample (PixelKitRail.BALLAST_HALF is 5 px)
const MERGE_PX: float = 20.0  #arc length before J where the joined trunk is exempt from CLEAR_PX
const NODE_CLEAR: float = 15.0
const FOOT_R: Dictionary = {"capital": 80.0, "city": 50.0}
const FOOT_COST: float = 2.0
const CELL: int = 8


static func footprints(points: Variant) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for p: Dictionary in ((points as Dictionary).get("points", []) if points is Dictionary else []):
		if FOOT_R.has(String(p.get("type", ""))):
			out.append(Vector3(float(p["x"]), float(p["y"]), float(FOOT_R[String(p["type"])])))
	return out


static func place_all(src: Dictionary, out: Array, lvl: Callable, foot: PackedVector3Array) -> Dictionary:
	var stations: Dictionary = {}
	for st: Dictionary in src.get("stations", []):
		stations[String(st["name"])] = Vector2(float(st["x"]), float(st["y"]))
	var notes: PackedStringArray = PackedStringArray()
	var lines: Array = src.get("lines", [])
	for k: int in lines.size():
		var line: Dictionary = lines[k]
		var two: bool = (line.get("points", []) as Array).size() >= 2
		var got: Dictionary = place(line, stations, out, lvl, foot) if two and bool(line.get("spur", false)) else {}
		if bool(line.get("spur", false)) and got.is_empty():
			var why: String = "spur %s has no join within %d px" % [str(line["id"]), int(SEARCH_R)]
			return {"error": why if two else "spur %s needs 2 points" % str(line["id"]), "log": notes}
		if not got.is_empty():
			out.insert(k, got["rec"])
			notes.append(String(got["text"]))
	return {"error": "", "log": notes}


#{"rec": aligned record with "join": {"line", "i"}, "text": log text} for the best passing candidate, or {}.
static func place(line: Dictionary, stations: Dictionary, trunks: Array, lvl: Callable, foot: PackedVector3Array) -> Dictionary:
	var src: Array = line["points"]
	var p0: Vector2 = Vector2(float(src[0][0]), float(src[0][1]))
	var s: Vector2 = stations.get(String(line.get("from", "")), p0)
	var u0: Vector2 = (Vector2(float(src[1][0]), float(src[1][1])) - p0).normalized()
	var nodes: Array = stations.values()
	var cands: Array = []
	for ti: int in trunks.size():
		var tr: Dictionary = trunks[ti]
		var d: int = 1 if tr["to"] == line["to"] else (-1 if tr["from"] == line["to"] else 0)
		var p: PackedVector2Array = RouteRail.flat_pts(tr["pts"]) if d != 0 and not tr.has("join") else PackedVector2Array()
		for j: int in range(1, p.size() - 1):
			if s.distance_to(p[j]) > SEARCH_R or nodes.any(func(v: Vector2) -> bool: return v.distance_to(p[j]) < NODE_CLEAR):
				continue
			var t: Vector2 = (p[j + 1] - p[j - 1]).normalized()
			var side: float = 1.0 if t.cross(s - p[j]) >= 0.0 else -1.0
			var h: float = K_H * s.distance_to(p[j])
			for a: int in ANGLES:
				var v: Vector2 = (t * d).rotated(deg_to_rad(-side * d * a))
				var c: PackedVector2Array = bezier(s, s + u0 * h, p[j] - v * h, p[j], false)
				var r: Vector3 = radius(c)
				var geo: float = (c.size() - 1) + W_ANG * a + W_ANG2 * maxf(0.0, a - ANG_PREF) \
					+ W_R * (R_PREF / r.y + R_PREF / r.z)
				if r.x >= R_MIN:
					cands.append([geo, cands.size(), ti, j, a, c, side, t, r.x, p[j]])
	cands.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	var grid: Dictionary = _grid(trunks)
	var best: Array = []
	var best_sc: float = INF
	for cd: Array in cands:
		if float(cd[0]) > best_sc:
			break
		var sc: float = float(cd[0]) + _terrain(cd[5], lvl, foot)
		var wins: bool = sc < best_sc or (sc == best_sc and int(cd[1]) < int(best[1]))
		if wins and _clear(cd[5], grid, int(cd[2]), int(cd[3]), cd[9], float(cd[6]), cd[7]):
			best_sc = sc
			best = cd
	if best.is_empty():
		return {}
	var flat: Array = []
	for q: Vector2 in (best[5] as PackedVector2Array):
		flat.append_array([q.x, q.y])
	var offs: Array = range(flat.size() >> 1).map(func(_k: int) -> float: return 0.0)
	var jid: String = String((trunks[int(best[2])] as Dictionary)["id"])
	var text: String = "spur %s join %s i %d (%.1f,%.1f) angle %d len %.1f px chord %.1f rmin %.1f score %.1f" % [
		str(line["id"]), jid, int(best[3]), best[9].x, best[9].y, int(best[4]), float(offs.size() - 1),
		s.distance_to(best[9]), float(best[8]), best_sc]
	return {"rec": {"id": line["id"], "from": line["from"], "to": line["to"], "pts": flat, "off": offs,
		"join": {"line": jid, "i": int(best[3])}}, "text": text}


#exact_step resamples at L / round(L), so every gap is within 5% of 1 px; otherwise at 1 px.
static func bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, exact_step: bool) -> PackedVector2Array:
	var raw: PackedVector2Array = PackedVector2Array()
	var length: float = 0.0
	for k: int in BEZ_STEPS + 1:
		raw.append(p0.bezier_interpolate(p1, p2, p3, float(k) / float(BEZ_STEPS)))
		length += 0.0 if k == 0 else raw[k].distance_to(raw[k - 1])
	var out: PackedVector2Array = RailAlign.resample(raw, length / maxf(1.0, roundf(length)) if exact_step else 1.0)
	if exact_step:
		out[0] = p0
	out[out.size() - 1] = p3
	return out


static func radius(c: PackedVector2Array) -> Vector3:
	var n: int = c.size()
	var q: int = maxi(R_SPAN, n >> 2)
	var r: Vector3 = Vector3(INF, INF, INF)
	for i: int in range(R_SPAN, n - R_SPAN):
		var a: Vector2 = c[i - R_SPAN]
		var b: Vector2 = c[i + R_SPAN]
		var cr: float = absf((c[i] - a).cross(b - a))
		var ri: float = INF if cr < 1e-9 else a.distance_to(c[i]) * c[i].distance_to(b) * a.distance_to(b) / (2.0 * cr)
		r = Vector3(minf(r.x, ri), minf(r.y, ri) if i < q else r.y, minf(r.z, ri) if i >= n - q else r.z)
	return r


static func _grid(aligned: Array) -> Dictionary:
	var grid: Dictionary = {}
	for li: int in aligned.size():
		var f: PackedFloat64Array = PackedFloat64Array((aligned[li] as Dictionary)["pts"])
		for k: int in range(0, f.size() - 1, 2):
			var cell: Vector2i = Vector2i(floori(f[k] / CELL), floori(f[k + 1] / CELL))
			grid[cell] = grid.get(cell, PackedVector4Array()) + PackedVector4Array([Vector4(f[k], f[k + 1], li, k >> 1)])
	return grid


#The joined trunk ti is exempt from CLEAR_PX only at samples within MERGE_PX of its join sample ji.
static func _clear(c: PackedVector2Array, grid: Dictionary, ti: int, ji: int, jp: Vector2, side: float, t: Vector2) -> bool:
	var n: int = c.size()
	for i: int in n - 1:
		var x: float = t.cross(c[i] - jp)
		if n - 1 - i > 2 and absf(x) > 0.5 and signf(x) != side:
			return false
		var cell: Vector2i = Vector2i(floori(c[i].x / CELL), floori(c[i].y / CELL))
		for k: int in 9:
			for o: Vector4 in grid.get(cell + Vector2i(k % 3, floori(k / 3.0)) - Vector2i.ONE, PackedVector4Array()):
				if (int(o.z) != ti or absi(int(o.w) - ji) > MERGE_PX) and Vector2(o.x, o.y).distance_to(c[i]) < CLEAR_PX:
					return false
	return true


static func _terrain(c: PackedVector2Array, lvl: Callable, foot: PackedVector3Array) -> float:
	var cost: float = 0.0
	var prev: int = int(lvl.call(c[0].x, c[0].y))
	for q: Vector2 in c:
		var l: int = int(lvl.call(q.x, q.y))
		var dl: int = absi(l - prev) if l >= 0 and prev >= 0 else 0
		var cost_step: float = 0.0 if dl == 0 else (RailAlign.D1_COST if dl == 1 else RailAlign.DN_COST * dl)
		cost += cost_step + (RailAlign.WATER_COST if l < 0 else 0.0)
		cost += FOOT_COST if Array(foot).any(func(f: Vector3) -> bool: return Vector2(f.x, f.y).distance_to(q) < f.z) else 0.0
		prev = l
	return cost
