@tool
class_name WallPath extends RefCounted

#Great wall sampling, band flags, ground, walkway, towers and band cells. Static and pure.

const STEP: float = 2.4
const PAL_STEP: float = 1.3
const EXT_STEP: float = 2.0
const SNAP: float = 0.3
const BAND_A: PackedFloat32Array = [-1.2, -0.2, 0.8]
const BAND_B: int = 5
const HEIGHT: float = 44.0
const TOWER_UP: float = 28.0
const WALK_MIN: float = 16.0
const LEVEL_PCT: float = 0.7
const TOWER_EVERY: float = 46.0
const TOWER_LAST_MIN: float = 18.4
const HU_MIN: float = 8.0
const TOWER_HU_ADD: float = 14.0
const RIV_GAP_TOWER: int = 3
const WATER_Y: float = 48.31
const NAT_PT: Vector2 = Vector2(1495, 1569)

static func cell(x: float, z: float) -> int:
	var cz: int = clampi(floori(z + 0.5) >> 1, 0, SettlementGrid.RH - 1)
	return cz * SettlementGrid.RW + clampi(floori(x + 0.5) >> 1, 0, SettlementGrid.RW - 1)

static func resample(pts: PackedFloat32Array, every: float) -> PackedFloat32Array:
	var n: int = pts.size() >> 1
	if n < 2: return pts.duplicate()
	var out: PackedFloat32Array = pts.slice(0, 2)
	var s: float = every
	for k: int in range(1, n):
		var ln: float = _pt(pts, k - 1).distance_to(_pt(pts, k))
		while s <= ln:
			var q: Vector2 = _pt(pts, k - 1).lerp(_pt(pts, k), s / ln)
			out.append_array(PackedFloat32Array([q.x, q.y]))
			s += every
		s -= ln
	out.resize(out.size() - (0 if _pt(pts, n - 1).distance_to(Vector2(out[out.size() - 2], out[out.size() - 1])) > SNAP else 2))
	return out + pts.slice(2 * n - 2, 2 * n)

static func extend(pts: PackedFloat32Array, ext_a: float, ext_b: float, sea: PackedByteArray,
		river: PackedByteArray) -> PackedFloat32Array:
	var n: int = pts.size() >> 1
	var out: PackedFloat32Array = pts.duplicate()
	for side: int in (2 if n >= 2 else 0):
		var d: Vector2 = (_pt(pts, 0 if side == 0 else n - 1) - _pt(pts, 1 if side == 0 else n - 2)).normalized()
		for k: int in range(1, floori((ext_a if side == 0 else ext_b) / EXT_STEP) + 1):
			var q: Vector2 = _pt(pts, 0 if side == 0 else n - 1) + d * (EXT_STEP * float(k))
			out = PackedFloat32Array([q.x, q.y]) + out if side == 0 else out + PackedFloat32Array([q.x, q.y])
			if side == 0 and sea[cell(q.x, q.y)] >= 128 and river[cell(q.x, q.y)] == 0: break
	return out

static func normals(pts: PackedFloat32Array, out_side: String) -> PackedFloat32Array:
	var want: Vector2 = {"s": Vector2(0, 1), "e": Vector2(1, 0), "w": Vector2(-1, 0)}.get(out_side, Vector2(0, -1))
	var out: PackedFloat32Array = PackedFloat32Array()
	for i: int in pts.size() >> 1:
		var t: Vector2 = (_pt(pts, mini((pts.size() >> 1) - 1, i + 2)) - _pt(pts, maxi(0, i - 2))).normalized()
		out.append_array(PackedFloat32Array([-t.y, t.x] if Vector2(-t.y, t.x).dot(want) >= 0.0 else [t.y, -t.x]))
	return out

static func band_raw(pts: PackedFloat32Array, sea: PackedByteArray,
		river: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	for i: int in pts.size() >> 1:
		var t: Vector2 = (_pt(pts, mini((pts.size() >> 1) - 1, i + 1)) - _pt(pts, maxi(0, i - 1))).normalized()
		out.append(0)
		for a: float in BAND_A:
			for b: int in range(-BAND_B, BAND_B + 1):
				var q: Vector2 = _pt(pts, i) + t * a + Vector2(-t.y, t.x) * float(b)
				out[i] |= 3 if river[cell(q.x, q.y)] != 0 else (1 if sea[cell(q.x, q.y)] >= 128 else 0)
	return out

static func flags(raw: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	for i: int in raw.size():
		var nb: int = (raw[i - 1] if i > 0 else 0) | (raw[i + 1] if i < raw.size() - 1 else 0)
		out.append((1 if (raw[i] & 1) != 0 or (nb & 2) != 0 else 0) | (2 if ((nb | raw[i]) & 2) != 0 else 0))
	return out

static func ground(pts: PackedFloat32Array, lvl: PackedByteArray, flg: PackedByteArray) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for i: int in pts.size() >> 1:
		var c: int = lvl[cell(pts[2 * i], pts[2 * i + 1])]
		out.append(WATER_Y if (flg[i] & 1) != 0 else MapSpace.level_height(maxi(c & 63, 3)) * MapConst.HEIGHT_SCALE)
	return out

static func walkway(gy: PackedFloat32Array, flg: PackedByteArray) -> float:
	var dry: Array[float] = []
	for i: int in gy.size():
		if (flg[i] & 1) == 0: dry.append(gy[i])
	dry.sort()
	return WATER_Y if dry.is_empty() else dry[floori(float(dry.size() - 1) * LEVEL_PCT)]

static func towers(raw: PackedByteArray) -> PackedInt32Array:
	var flg: PackedByteArray = flags(raw)
	var out: PackedInt32Array = PackedInt32Array()
	var last: float = -1e9
	for i: int in raw.size():
		if not riv_near(flg, i, RIV_GAP_TOWER) and STEP * i - last >= (TOWER_LAST_MIN if i == raw.size() - 1 else TOWER_EVERY):
			out.append(i)
			last = STEP * i
	return out

static func riv_near(flg: PackedByteArray, i: int, r: int) -> bool:
	return Array(flg.slice(maxi(0, i - r), i + r + 1)).any(func(f: int) -> bool: return (f & 2) != 0)

static func band_cells(pts: PackedFloat32Array) -> PackedInt32Array:
	var seen: Dictionary = {}
	for i: int in pts.size() >> 1:
		for dz: int in range(-BAND_B, BAND_B + 1, 2):
			for dx: int in range(-BAND_B, BAND_B + 1, 2):
				seen[cell(pts[2 * i] + float(dx), pts[2 * i + 1] + float(dz))] = true
	var out: PackedInt32Array = PackedInt32Array(seen.keys())
	out.sort()
	return out

#One row per entry of the wall's "gates" list: centre is the sample nearest pt, the span is clamped to the run.
#An entry whose span is not a whole number or whose pt is not two numbers gives a row with the reason in "bad" and no samples.
static func gate_spans(w: Dictionary, pts: PackedFloat32Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n: int = pts.size() >> 1
	if not (w.get("gates", []) is Array):
		return out
	for e: Variant in w.get("gates", []):
		var gd: Dictionary = e if e is Dictionary else {}
		var bad: String = gate_type_error(gd)
		if not bad.is_empty():
			out.append({"centre": 0, "first": 0, "last": -1, "dist": INF, "bad": bad})
			continue
		var pa: Array = gd["pt"]
		var at: Vector2 = Vector2(float(pa[0]), float(pa[1]))
		var c: int = 0
		for i: int in n:
			if _pt(pts, i).distance_squared_to(at) < _pt(pts, c).distance_squared_to(at): c = i
		var half: int = int(gd.get("span", 3)) >> 1
		out.append({"centre": c, "first": maxi(0, c - half), "last": mini(n - 1, c + half),
			"dist": _pt(pts, c).distance_to(at) if n > 0 else INF, "bad": ""})
	return out

#Empty when a gate entry's span (if present) is a whole number and its pt is two numbers; otherwise the reason.
static func gate_type_error(gd: Dictionary) -> String:
	var span: Variant = gd.get("span", 3)
	if not (span is int or (span is float and float(span) == floorf(float(span)))):
		return "span %s is not a whole number" % str(span)
	var pa: Variant = gd.get("pt", null)
	if not (pa is Array) or (pa as Array).size() != 2 \
			or not (pa as Array).all(func(v: Variant) -> bool: return v is int or v is float):
		return "pt %s is not two numbers" % str(pa)
	return ""

static func trace(w: Dictionary, lvl: PackedByteArray, sea: PackedByteArray, river: PackedByteArray) -> Dictionary:
	var src: PackedFloat32Array = PackedFloat32Array()
	for v: Variant in w.get("pts", []):
		src.append_array(PackedFloat32Array(v if v is Array else [v]))
	var ea: float = float(w.get("extendA", 0.0))
	var pts: PackedFloat32Array = resample(extend(src, ea, float(w.get("extendB", 0.0)), sea, river), STEP)
	var nrm: PackedFloat32Array = normals(pts, String(w.get("out", "n")))
	var raw: PackedByteArray = band_raw(pts, sea, river)
	var flg: PackedByteArray = flags(raw)
	for g: Dictionary in gate_spans(w, pts):
		for s: int in range(g["first"], g["last"] + 1):
			flg[s] |= 4
	var gy: PackedFloat32Array = ground(pts, lvl, flg)
	var lv: float = walkway(gy, flg)
	var top: PackedFloat32Array = PackedFloat32Array()
	var hu: PackedFloat32Array = PackedFloat32Array()
	for i: int in gy.size():
		top.append(maxf(lv + HEIGHT, gy[i] + WALK_MIN))
		hu.append(maxf(HU_MIN, (top[i] - gy[i]) / MapConst.TEXEL_KY))
	return {"id": String(w.get("id", "")), "out": String(w.get("out", "n")),
		"doors": not (w.get("doors") is bool and not w.get("doors")), "no_lift": w.get("noLift") is bool and w.get("noLift"),
		"nation": 0, "lvl": lv, "pts": pts, "nrm": nrm, "gy": gy, "top": top, "hU": hu, "flags": flg, "towers": towers(raw)}

static func _pt(pts: PackedFloat32Array, i: int) -> Vector2:
	return Vector2(pts[2 * i], pts[2 * i + 1])
