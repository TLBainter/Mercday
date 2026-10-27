@tool
class_name BakePalisades extends MapBakeStep
#Palisade stakes, gate posts, leaves and lintels per palisade.
const STAGE := 7
const HELPER_REV := 1
const WALLS_KEY := "src/map-walls.json"
const PAL_DIR := "structures/palisades"
const TOP: float = 46.0
const MIN_H: float = 5.0
const LEAN: float = 0.07
const CROOKED: float = 0.12
const CROOK_LEAN: float = 0.24
const PITCH: float = 0.05
const H_JIT: float = 0.07
const STAKE_H: float = 10.4
const GATE_RUN: int = 7
const BR_STRETCH: float = 4.0
const BR_NEAR: float = 3.5
const BR_DROP: float = 16.0
const GATE_HALF: float = 5.0
const SIDESTEP: PackedInt32Array = [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5]
const POST_K: float = 1.18 / 11.0
const LEAF_H: float = 0.85 / 8.5
const LINTEL_K: float = 1.12
const SEED: int = 901
var _walls: Dictionary = {}
var _paint: PackedByteArray = PackedByteArray()
var _occ: PackedByteArray = PackedByteArray()
var _trail: PackedByteArray = PackedByteArray()
var _river: PackedByteArray = PackedByteArray()
var _nation: PackedByteArray = PackedByteArray()
var _lv: PackedByteArray = PackedByteArray()
var _br: Array = []
var _pocc: PackedByteArray = PackedByteArray()
var _points: int = 0
var _stakes: int = 0
var _gates: int = 0
var _skipped: int = 0
var _sidestepped: int = 0
var _leaves: int = 0
var _posts: int = 0
var _max_surface: int = 0
func _init() -> void:
	inputs = PackedStringArray([WALLS_KEY, "paint", "occupancy", "trail_mask", "block_level", "settle_level", "river_mask",
		"bridge_list", "block_nation"])
	outputs = PackedStringArray(["palisade_placements", "palisade_occ", "palisade_meshes", "structures/palisades/*"])
func run(ctx: MapBakeContext) -> bool:
	for key: String in inputs:
		var v: Variant = ctx.get_value(key)
		if not (v is Dictionary or v is Image): return ctx.fail("BakePalisades: %s missing" % key)
	_walls = ctx.get_value(WALLS_KEY)
	_paint = SettlementGrid.bytes_of(ctx.get_image("paint"))
	_occ = SettlementGrid.bytes_of(ctx.get_image("occupancy"))
	_trail = SettlementGrid.bytes_of(ctx.get_image("trail_mask"))
	_river = SettlementGrid.bytes_of(ctx.get_image("river_mask"))
	_nation = SettlementGrid.bytes_of(ctx.get_image("block_nation"))
	_lv = RouteLand.levels(ctx, false)
	_pocc = Image.create(SettlementGrid.RW, SettlementGrid.RH, false, Image.FORMAT_R8).get_data()
	if _lv.size() != _pocc.size(): return ctx.fail("BakePalisades: block_level size")
	_br = (ctx.get_value("bridge_list") as Dictionary).get("bridges", [])
	_points = 0
	_stakes = 0
	_gates = 0
	_skipped = 0
	_sidestepped = 0
	_leaves = 0
	_posts = 0
	_max_surface = 0
	WallMesh.clear(PAL_DIR)
	var pals: Array = _walls.get("walls", []).filter(
		func(w: Dictionary) -> bool: return w.get("style", "") != "stone")
	var walls: Array = []
	var mrows: Array = []
	for pw: int in pals.size():
		var pal: Dictionary = _wall(ctx, pals[pw], pw, mrows)
		if ctx.failed: return false
		if not pal.is_empty(): walls.append(pal)
	ctx.put_json("palisade_placements", {"version": 1, "walls": walls})
	ctx.put_image("palisade_occ", Image.create_from_data(SettlementGrid.RW, SettlementGrid.RH, false, Image.FORMAT_R8, _pocc),
		true)
	ctx.put_json("palisade_meshes", {"version": 1, "meshes": mrows})
	var fmt: String = "palisades %d points %d stakes %d gates %d leaves %d posts %d lintels %d skipped %d sidestepped %d "
	ctx.log((fmt + "meshes %d max_surface %d") % [walls.size(), _points, _stakes, _gates, _leaves, _posts, _gates, _skipped,
		_sidestepped, mrows.size(), _max_surface])
	return not ctx.failed
func _wall(ctx: MapBakeContext, w: Dictionary, pw: int, mrows: Array) -> Dictionary:
	var raw: PackedFloat32Array = PackedFloat32Array()
	for v: Variant in w.get("pts", []): raw.append_array(PackedFloat32Array(v if v is Array else [v]))
	var pts: PackedFloat32Array = WallPath.resample(raw, WallPath.PAL_STEP)
	var n: int = pts.size() >> 1
	if n < 2: return {}
	var lo: float = INF
	var pnt: Array[bool] = []
	for i: int in n:
		var j: int = _cj(pts, i)
		lo = minf(lo, _gy(j)) if _dry(j) else lo
		pnt.append(_trail[j] != 0 or _paint[j] != 0)
	var top_w: float = (lo if lo < INF else MapSpace.level_to_y(MapConst.LEVEL_SHORE)) + TOP
	var hits: Array = _bridge_hits(pts)
	var runs: Array = hits.map(func(h: Array) -> Array: return [float(h[0]), [h[1], h[2]]])
	for r: Array in _runs(pnt):
		var mid: float = (int(r[0]) + int(r[1])) / 2.0
		if r[1] - r[0] < GATE_RUN and hits.all(func(h: Array) -> bool: return absf(mid - h[0]) * WallPath.PAL_STEP >= BR_DROP):
			runs.append([mid, [NAN, ""]])
	var gyg: Dictionary = {}
	var go: float = GATE_HALF / WallPath.PAL_STEP
	for r: Array in runs:
		for k: int in range(maxi(0, ceili(r[0] - go)), mini(n - 1, floori(r[0] + go)) + 1): gyg[k] = r[1]
	var stakes: Array = []
	var skipped: int = 0
	var side: int = 0
	for i: int in n:
		if gyg.has(i): continue
		var nd: Vector2 = _pt(pts, mini(n - 1, i + 1)) - _pt(pts, maxi(0, i - 1))
		var nrm: Vector2 = Vector2(-nd.y, nd.x).normalized()
		var k: int = 0
		while k < SIDESTEP.size() and not _free(_pt(pts, i) + nrm * float(SIDESTEP[k])): k += 1
		if k == SIDESTEP.size():
			skipped += 1
			continue
		side += 1 if k > 0 else 0
		var q: Vector2 = _pt(pts, i) + nrm * float(SIDESTEP[k])
		_pocc[WallPath.cell(q.x, q.y)] = 3
		stakes.append(_stake(i, pw, q, _gy(WallPath.cell(q.x, q.y)), top_w))
	var rows: Array = stakes.map(func(s: Dictionary) -> Dictionary: return s.merged({"lift": 0.0}))
	var gates: Array = []
	for r: Array in _runs(range(n).map(func(i: int) -> bool: return gyg.has(i))):
		gates.append(_gate(pts, r[0], r[1], gyg[r[0]], top_w, rows))
	_points += n
	_stakes += stakes.size()
	_gates += gates.size()
	_skipped += skipped
	_sidestepped += side
	var id: String = String(w.get("id", ""))
	var nation: int = int(_nation[_cj(pts, n >> 1)]) & MapData.NATION_MASK
	_max_surface = maxi(_max_surface, WallMesh.save_all(ctx, PAL_DIR, id, WallMesh.build_chunks(rows), nation, mrows))
	return {"id": id, "nation": nation, "top": top_w, "pts": Array(pts), "gates": gates, "stakes": stakes,
		"skipped": skipped, "sidestepped": side}
static func _runs(f: Array) -> Array:
	var out: Array = []
	for i: int in f.size():
		if f[i] and (i == 0 or not f[i - 1]): out.append([i, i])
		elif f[i]: out[-1][1] = i
	return out
func _bridge_hits(pts: PackedFloat32Array) -> Array:
	var out: Array = []
	for b: Dictionary in _br:
		var a: Vector2 = Vector2(float(b["a"][0]), float(b["a"][1]))
		var e: Vector2 = Vector2(float(b["b"][0]), float(b["b"][1]))
		var u: Vector2 = (e - a).normalized() * BR_STRETCH
		var ds: Array = range(pts.size() >> 1).map(func(k: int) -> float:
			return _pt(pts, k).distance_to(Geometry2D.get_closest_point_to_segment(_pt(pts, k), a - u, e + u)))
		var best: int = ds.find(ds.min())
		if ds[best] < BR_NEAR: out.append([best, MapSpace.level_to_y(int(b.get("walk_level", 0))), String(b.get("id", ""))])
	return out
func _stake(i: int, pw: int, q: Vector2, gy: float, top_w: float) -> Dictionary:
	var hu: float = maxf(MIN_H, (top_w - gy) / MapConst.TEXEL_KY) * (1.0 + (MapRng.hh(i, SEED + 1 + pw) - 0.5) * 2.0 * H_JIT)
	var amp: float = CROOK_LEAN if MapRng.hh(i, SEED + 2 + pw) < CROOKED else LEAN
	return {"i": i, "kit": "pal_%d" % (1 + floori(MapRng.hh(i, SEED + pw) * 5.0)), "x": q.x, "z": q.y, "y": gy, "fy": hu / STAKE_H,
		"tilt": amp * (MapRng.hh(i, SEED + 3 + pw) * 2.0 - 1.0), "pitch": PITCH * (MapRng.hh(i, SEED + 4 + pw) * 2.0 - 1.0)}
func _gate(pts: PackedFloat32Array, a: int, b: int, info: Array, top_w: float, rows: Array) -> Dictionary:
	var ends: Array[Vector2] = [_pt(pts, maxi(0, a - 1)), _pt(pts, mini((pts.size() >> 1) - 1, b + 1))]
	var g: Vector2 = ends[1] - ends[0]
	var nrm: Vector2 = Vector2(-g.y, g.x).normalized()
	var ax: bool = absf(nrm.x) >= absf(nrm.y)
	var lp: float = maxf(3.5, g.length() / 2.0 - 0.4)
	var off: Vector2 = (Vector2.RIGHT if ax else Vector2.DOWN) * (-1.0 if (nrm.x if ax else nrm.y) < 0.0 else 1.0) * lp / 2.0
	var br: bool = not is_nan(info[0])
	var gmin: float = info[0] if br else range(a, b + 1).map(func(k: int) -> float: return _gy(_cj(pts, k))).min()
	var yy: Array[float] = []
	var lr: Array = []
	for s: int in 2:
		var j: int = WallPath.cell(ends[s].x, ends[s].y)
		yy.append(info[0] if br else _gy(j))
		var hu: float = maxf(MIN_H, (top_w - yy[s]) / MapConst.TEXEL_KY)
		if not br and not _dry(j): continue
		rows.append(_row("pal_gpost", ends[s], yy[s], hu * POST_K))
		lr.append(_row("pal_gate_" + ("x" if ax else "z") + ("R" if s == 1 else ""), ends[s] + off, yy[s], hu * LEAF_H)
			.merged({"fx": lp / (4.0 * MapConst.TEXEL_K)}))
	rows.append_array(lr if lr.size() == 2 else [])
	var gy: float = info[0] if br else minf(yy[0], yy[1])
	var hl: float = maxf(MIN_H, (top_w - gy) / MapConst.TEXEL_KY) * LINTEL_K
	var wx: bool = absf(g.x) >= absf(g.y)
	var span: float = maxf(2.0, absf(g.x) if wx else absf(g.y)) + 1.6
	var mid: Vector2 = (ends[0] + ends[1]) / 2.0
	for p: Array in [["lintel_beam", 1.2, 1.4, hl, "4e3820"], ["lintel_bar", 1.3, 0.6, hl - 3.2, "2e2620"]]:
		var sz: Vector3 = Vector3(span, float(p[2]) * MapConst.TEXEL_KY, float(p[1]) * MapConst.TEXEL_K)
		rows.append(_row(String(p[0]), mid, gy, 1.0).merged({"lift": float(p[3]), "tex": "bark_g", "tint": Color(String(p[4])),
			"size": sz if wx else Vector3(sz.z, sz.y, sz.x),
			"centre": MapSpace.img_to_world(mid, gy + (float(p[3]) + float(p[2]) / 2.0) * MapConst.TEXEL_KY)}, true))
	_leaves += 2 if lr.size() == 2 else 0
	_posts += lr.size()
	return {"a": a, "b": b, "mid": [floorf(mid.x + 0.5), floorf(mid.y + 0.5)], "kind": "bridge" if br else "trail",
		"bridge": info[1], "y": gmin, "posts": lr.size(), "leaves": 2 if lr.size() == 2 else 0, "lintel": true}
static func _row(kit: String, at: Vector2, y: float, fy: float) -> Dictionary:
	return {"kit": kit, "x": at.x, "z": at.y, "y": y, "fy": fy, "lift": 0.0}
static func _pt(pts: PackedFloat32Array, i: int) -> Vector2:
	return Vector2(pts[2 * i], pts[2 * i + 1])
static func _cj(pts: PackedFloat32Array, i: int) -> int:
	return WallPath.cell(pts[2 * i], pts[2 * i + 1])
func _dry(j: int) -> bool:
	return int(_lv[j]) >= MapConst.LEVEL_SHORE and _river[j] == 0
func _free(q: Vector2) -> bool:
	var j: int = WallPath.cell(q.x, q.y)
	var ok: bool = j >= 0 and _dry(j) and _occ[j] not in [1, 2]
	return ok and _trail[j] == 0 and _paint[j] == 0
func _gy(j: int) -> float:
	return MapSpace.level_to_y(maxi(int(_lv[j]) & 63, MapConst.LEVEL_SHORE))
