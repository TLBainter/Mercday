class_name MapRailJunctions extends RefCounted
#Rail junction curves of Baked/rail_junctions.json (img px) and the splice that runs a rail polyline through them
#instead of over the station node corner.

const NODE_PX: float = 1.0
const TANGENT_PX: float = 2.0

static var _curves: Array = []  #[curves Array] once read

#Curve records of the baked file as written ({id, a, b, node, node_pt, ta, tb, trim_a, trim_b, radius, defl, pts});
#read once, empty when the file is absent or unreadable.
static func load() -> Array:
	if _curves.is_empty():
		var path: String = MapData.BAKED_DIR + "rail_junctions.json"
		var data: Variant = MapData.read_json(path)
		_curves = [(data as Dictionary).get("curves", []) if data is Dictionary else []]
	return _curves[0]


#Curves in poly space (img px minus offset): {id, a, b, node (station name), at, ta, tb, trim_a, trim_b, pts}.
static func parse(curves: Array, offset: Vector2 = Vector2.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v: Variant in curves:
		var c: Dictionary = v if v is Dictionary else {}
		var pts: PackedVector2Array = MapSpace.pairs(PackedFloat32Array(Array(c.get("pts", []))), offset)
		if pts.size() >= 2:
			out.append({"id": str(c.get("id", "")), "a": str(c.get("a", "")), "b": str(c.get("b", "")),
				"node": str(c.get("node", "")), "at": _xz(c.get("node_pt")) - offset, "ta": _xz(c.get("ta")) - offset,
				"tb": _xz(c.get("tb")) - offset, "trim_a": float(c.get("trim_a", 0.0)),
				"trim_b": float(c.get("trim_b", 0.0)), "pts": pts})
	return out


#poly with the corner at each vertex within NODE_PX of a curve node_pt (poly + offset in img px) replaced by ta, the
#curve pts and tb when walks of trim_a back and trim_b forward (or swapped, pts reversed) land within TANGENT_PX of
#them; folds and unmatched corners stay. flags (one per segment, size fits) is rewritten in place, OR of replaced.
static func splice(poly: PackedVector2Array, curves: Array, offset: Vector2 = Vector2.ZERO,
		flags: PackedByteArray = PackedByteArray()) -> PackedVector2Array:
	var cs: Array[Dictionary] = parse(curves, offset)
	if cs.is_empty() or poly.size() < 3: return poly
	var fl: bool = flags.size() == poly.size() - 1
	var out: PackedVector2Array = PackedVector2Array()
	var nf: PackedByteArray = PackedByteArray()
	var keep: int = 0
	var k: int = 1
	while k < poly.size() - 1:
		var hit: Dictionary = _match(poly, cs, k, keep)
		if hit.is_empty():
			k += 1
			continue
		var g: int = 0
		for i: int in range(keep, int(hit["j"]) + 1):
			_push(out, nf, poly[i], flags[i - 1] if fl and i > 0 else 0)
		for i: int in (range(int(hit["j"]), int(hit["m"])) if fl else []): g |= flags[i]
		for p: Vector2 in hit["pts"]: _push(out, nf, p, g)
		keep = int(hit["m"])
		k = keep
	if keep == 0: return poly
	for i: int in range(keep, poly.size()):
		_push(out, nf, poly[i], flags[i - 1] if fl else 0)
	if fl:
		flags.resize(nf.size())
		for i: int in nf.size(): flags[i] = nf[i]
	return out


#{j, m, pts}: kept vertex j before the curve, first kept vertex m after it, inserted points; empty when no curve fits.
static func _match(poly: PackedVector2Array, cs: Array[Dictionary], k: int, keep: int) -> Dictionary:
	for c: Dictionary in cs:
		if poly[k].distance_to(c["at"]) > NODE_PX:
			continue
		for rev: bool in [false, true]:
			var pb: Vector2 = c["tb"] if rev else c["ta"]
			var pf: Vector2 = c["ta"] if rev else c["tb"]
			var b: Vector3 = _walk(poly, k, -1, float(c["trim_b"] if rev else c["trim_a"]))
			var f: Vector3 = _walk(poly, k, 1, float(c["trim_a"] if rev else c["trim_b"]))
			if (b.z < keep or f.z < 0.0 or Vector2(b.x, b.y).distance_to(pb) > TANGENT_PX
					or Vector2(f.x, f.y).distance_to(pf) > TANGENT_PX):
				continue
			var j: int = int(b.z)
			var m: int = int(f.z)
			while j > keep and (poly[j] - pb).dot(poly[j] - poly[j - 1]) >= 0.0: j -= 1
			while m < poly.size() - 1 and (poly[m] - pf).dot(poly[m + 1] - poly[m]) <= 0.0: m += 1
			var pts: PackedVector2Array = (c["pts"] as PackedVector2Array).duplicate()
			if rev: pts.reverse()
			return {"j": j, "m": m, "pts": PackedVector2Array([pb]) + pts + PackedVector2Array([pf])}
	return {}


#Point at path length s from vertex k stepping dir, and the index of the vertex at or past it (z -1 when it runs out).
static func _walk(poly: PackedVector2Array, k: int, dir: int, s: float) -> Vector3:
	var run: float = 0.0
	var i: int = k
	while i + dir >= 0 and i + dir < poly.size():
		var d: float = poly[i].distance_to(poly[i + dir])
		if run + d >= s:
			var p: Vector2 = poly[i].lerp(poly[i + dir], clampf((s - run) / maxf(d, 0.000001), 0.0, 1.0))
			return Vector3(p.x, p.y, i + dir)
		run += d
		i += dir
	return Vector3(0.0, 0.0, -1.0)


static func _push(out: PackedVector2Array, nf: PackedByteArray, p: Vector2, g: int) -> void:
	if not out.is_empty() and out[out.size() - 1].distance_squared_to(p) < 0.000001:
		if not nf.is_empty(): nf[nf.size() - 1] |= g
		return
	out.append(p)
	if out.size() > 1: nf.append(g)


static func _xz(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	if typeof(v) in [TYPE_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY] and v.size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2.INF
