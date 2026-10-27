@tool
class_name BridgeFit extends RefCounted

const SPAN_DEG: float = 30.0
const SHIFT_PX: float = 20.0
const ALONG_PX: float = 8.0
const WIDE_SPAN_DEG: float = 60.0
const WIDE_SHIFT_PX: float = 48.0
const TIGHT_A: Vector2 = Vector2(10, 6)
const TIGHT_B: Vector2 = Vector2(20, 12)
const REACH_PX: int = 48
const RAIL_HARD_PX: float = 6.3
const DECK_PAD_PX: int = 5
const END_PAD_PX: int = 8
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const WATER_T: float = MapConst.WATER_H / MapConst.TERRACE
const END_W: float = 8.0
const MID_W: float = 12.0

static func cell(x: float, z: float, rw: int = RW, rh: int = RH) -> int:
	var cx: int = floori(x + 0.5) >> 1
	var cz: int = floori(z + 0.5) >> 1
	return -1 if cx < 0 or cz < 0 or cx >= rw or cz >= rh else cz * rw + cx

static func ground_t(code: int) -> float:
	if code <= MapConst.LEVEL_RIVER_FLOOR:
		return WATER_T
	return WATER_T + 1.0 if code == MapConst.LEVEL_SHORE else float(code + MapConst.LEVEL_TERRACE_OFFSET)

static func fit(b: Dictionary, lvl: PackedByteArray, rail_pts: PackedFloat32Array) -> Dictionary:
	var f: Fit = Fit.new()
	f.lv = lvl
	var pa: Array = b["a"]
	var pb: Array = b["b"]
	var dx0: float = float(pb[0]) - float(pa[0])
	var dz0: float = float(pb[1]) - float(pa[1])
	var l0: float = maxf(sqrt(dx0 * dx0 + dz0 * dz0), 1e-9)
	var c0: Vector2 = Vector2((float(pa[0]) + float(pb[0])) / 2.0, (float(pa[1]) + float(pb[1])) / 2.0)
	var max_run: int = floori(maxf(40.0, l0 * 1.6))
	f.load_rail(rail_pts, c0, float(max_run) + 120.0)
	var hist: Dictionary = {}
	for dz: int in range(-56, 57, 2):
		for dx: int in range(-56, 57, 2):
			var k: int = -1 if dx * dx + dz * dz > 3136 else f.lvk(c0.x + dx, c0.y + dz)
			if k >= 0:
				hist[k] = int(hist.get(k, 0)) + 1
	var mode: int = roundi(WATER_T + 1.0)
	var mc: int = 0
	for k: int in hist:
		if int(hist[k]) > mc:
			mc = int(hist[k])
			mode = k
	var rail_k: int = -1
	for i: int in rail_pts.size() >> 1:
		var rp: Vector2 = Vector2(rail_pts[2 * i], rail_pts[2 * i + 1])
		if (rp - c0).length() <= 64.0:
			rail_k = maxi(rail_k, f.lvk(rp.x, rp.y))
	var levels: Array[int] = [maxi(mode, rail_k)]
	var keys: Array = hist.keys()
	keys.sort()
	keys.reverse()
	for k: int in keys:
		if k < levels[0]:
			levels.append(k)
	var passes: Array = [Vector2(SPAN_DEG, SHIFT_PX), Vector2(WIDE_SPAN_DEG, WIDE_SHIFT_PX)]
	if bool(b.get("tight", false)):
		passes = [TIGHT_A, TIGHT_B]
	for wk: int in levels:
		for sp: Vector2 in passes:
			var best: Dictionary = f.try_at(wk, sp, c0, atan2(dz0, dx0), max_run)
			if not best.is_empty():
				return _record(String(b.get("id", "")), best, wk, f)
	return {}

static func score(cand: Dictionary) -> float:
	var s: float = float(cand["s"])
	var r: float = float(cand["r"])
	return float(cand["e1"]) + float(cand["e2"]) + 4.0 * float(cand["rl"]) + 0.35 * sqrt(s * s + r * r) \
		+ 0.08 * absf(float(cand["dth"]))

static func torch_pos(rec: Dictionary) -> PackedFloat32Array:
	var n: int = int(rec["n"])
	var arch: Array = rec["arch"]
	var lr: float = float(int(arch[1]) - int(arch[0]))
	if lr < 2.0:
		return PackedFloat32Array([float(mini(n - 1, 1)), float(maxi(0, n - 2))])
	var nm: int = maxi(0, floori((lr - 2.0 * END_W) / MID_W + 0.5))
	if nm == 0:
		return PackedFloat32Array([float(arch[0]), float(arch[1])])
	var out: PackedFloat32Array = PackedFloat32Array()
	for k: int in nm + 1:
		out.append(float(arch[0]) + END_W + float(k) * (lr - 2.0 * END_W) / float(nm))
	return out

static func torches(rec: Dictionary) -> int:
	return 0 if bool(rec.get("no_fire", false)) else 2 * torch_pos(rec).size()

#Deck corridor 1 (+-5 px of the deck line); end pads 2 (8 px before a, 9 past b, +-5 px wide); 1 is never lowered.
static func stamp_occ(occ: PackedByteArray, rec: Dictionary) -> void:
	var pts: PackedFloat32Array = PackedFloat32Array(rec["pts"])
	var n: int = pts.size() >> 1
	var ux: float = float(rec["ux"])
	var uz: float = float(rec["uz"])
	for d: int in range(-END_PAD_PX, n + END_PAD_PX + 1):
		var k: int = clampi(d, 0, n - 1)
		var ex: int = d if d < 0 else (d - n + 1 if d >= n else 0)
		for w: int in range(-DECK_PAD_PX, DECK_PAD_PX + 1):
			var j: int = cell(pts[2 * k] + ux * ex - uz * w, pts[2 * k + 1] + uz * ex + ux * w)
			if j >= 0 and (ex == 0 or occ[j] == 0):
				occ[j] = 1 if ex == 0 else 2

static func _off(i: int, step: int) -> int:
	return ((i + 1) >> 1) * step * (1 if (i & 1) == 1 else -1)

static func _record(id: String, best: Dictionary, wk: int, f: Fit) -> Dictionary:
	var e1: int = int(best["e1"])
	var e2: int = int(best["e2"])
	var ux: float = float(best["ux"])
	var uz: float = float(best["uz"])
	var n: int = maxi(2, e1 + e2 + 1)
	var pts: PackedFloat32Array = PackedFloat32Array()
	var gc: Array = []
	var on_b: Array[bool] = []
	for i: int in n:
		var d: float = -float(e2) + float(e1 + e2) * float(i) / float(n - 1)
		pts.append_array(PackedFloat32Array([float(best["cx"]) + ux * d, float(best["cz"]) + uz * d]))
		var j: int = cell(pts[2 * i], pts[2 * i + 1])
		gc.append(-1 if j < 0 else int(f.lv[j]) & 127)
		on_b.append(float(wk) - ground_t(int(gc[i])) >= 0.8)
	var s: int = on_b.find(true) if on_b.has(true) else n
	var e: int = n - 1
	while e > s and not on_b[e]:
		e -= 1
	return {"id": id, "a": [pts[0], pts[1]], "b": [pts[2 * n - 2], pts[2 * n - 1]], "ux": ux, "uz": uz,
		"cx": float(best["cx"]) + ux * float(e1 - e2) / 2.0, "cz": float(best["cz"]) + uz * float(e1 - e2) / 2.0,
		"yaw": atan2(-uz, ux), "len": float(e1 + e2), "n": n, "e1": e1, "e2": e2, "arch": [s, e], "gc": gc,
		"walk_level": wk - MapConst.LEVEL_TERRACE_OFFSET, "hump_max": minf(0.12 * float(n - 1), 6.0), "pts": Array(pts),
		"deck_y": MapSpace.level_to_y(wk - MapConst.LEVEL_TERRACE_OFFSET) + 0.6}

class Fit extends RefCounted:
	var lv: PackedByteArray = PackedByteArray()
	var on_rail: Dictionary = {}
	var hard: Dictionary = {}

	func lvk(x: float, z: float) -> int:
		var j: int = BridgeFit.cell(x, z)
		if j < 0 or (int(lv[j]) & 127) <= MapConst.LEVEL_RIVER_FLOOR:
			return -1
		return (int(lv[j]) & 127) + MapConst.LEVEL_TERRACE_OFFSET

	func load_rail(rp: PackedFloat32Array, c0: Vector2, rad: float) -> void:
		var r2: float = BridgeFit.RAIL_HARD_PX * BridgeFit.RAIL_HARD_PX + 0.5
		for i: int in rp.size() >> 1:
			if absf(rp[2 * i] - c0.x) > rad or absf(rp[2 * i + 1] - c0.y) > rad:
				continue
			for dz: int in range(-10, 11, 2):
				for dx: int in range(-10, 11, 2):
					var j: int = BridgeFit.cell(rp[2 * i] + dx, rp[2 * i + 1] + dz)
					if j >= 0: on_rail[j] = true
					if j >= 0 and absi(dx) <= 6 and absi(dz) <= 6 and float(dx * dx + dz * dz) <= r2:
						hard[j] = true

	func run_len(cx: float, cz: float, ux: float, uz: float, sg: float, max_run: int) -> int:
		var w1: bool = lvk(cx + ux * sg, cz + uz * sg) < 0
		for d: int in range(1, max_run + 1):
			var w2: bool = lvk(cx + ux * (sg * (d + 1)), cz + uz * (sg * (d + 1))) < 0
			if not w1 and not w2:
				return d
			w1 = w2
		return -1

	func solid(cx: float, cz: float, ux: float, uz: float, sg: float, d: int, wk: int) -> bool:
		for k: int in 3:
			for w: int in range(-2, 3):
				var l: int = lvk(cx + ux * (sg * (d + k)) - uz * w, cz + uz * (sg * (d + k)) + ux * w)
				if ((l != wk) if k == 0 else (l < wk)):
					return false
		return true

	func up(cx: float, cz: float, ux: float, uz: float, sg: float, d0: int, wk: int) -> int:
		if d0 < 1: return -1
		for d: int in range(d0, d0 + BridgeFit.REACH_PX + 1):
			var l: int = lvk(cx + ux * (sg * d), cz + uz * (sg * d))
			if l < 0 or l > wk:
				return -1
			if l == wk and solid(cx, cz, ux, uz, sg, d, wk):
				return d + 1 if lvk(cx + ux * (sg * (d + 1)), cz + uz * (sg * (d + 1))) == wk else d
		return -1

	func try_at(wk: int, sp: Vector2, c0: Vector2, th0: float, max_run: int) -> Dictionary:
		var best: Dictionary = {}
		var bs: float = INF
		for ia: int in 2 * int(sp.x / 5.0) + 1:
			var dth: int = BridgeFit._off(ia, 5)
			var ux: float = cos(th0 + float(dth) * PI / 180.0)
			var uz: float = sin(th0 + float(dth) * PI / 180.0)
			for ish: int in 2 * int(sp.y / 2.0) + 1:
				for ir: int in 2 * int(BridgeFit.ALONG_PX / 2.0) + 1:
					var s: int = BridgeFit._off(ish, 2)
					var r: int = BridgeFit._off(ir, 2)
					var cx: float = c0.x - uz * s + ux * r
					var cz: float = c0.y + ux * s + uz * r
					if lvk(cx, cz) >= 0:
						continue
					var e1: int = up(cx, cz, ux, uz, 1.0, run_len(cx, cz, ux, uz, 1.0, max_run), wk)
					var e2: int = up(cx, cz, ux, uz, -1.0, run_len(cx, cz, ux, uz, -1.0, max_run), wk)
					if e1 < 0 or e2 < 0:
						continue
					var rl: int = 0
					var near: int = 0
					for d: int in range(-e2, e1 + 1):
						var j: int = BridgeFit.cell(cx + ux * d, cz + uz * d)
						near += 1 if hard.has(j) else 0
						rl += 1 if on_rail.has(j) else 0
					var sc: float = BridgeFit.score({"e1": e1, "e2": e2, "rl": rl, "s": s, "r": r, "dth": dth})
					if near <= 2 and sc < bs:
						bs = sc
						best = {"cx": cx, "cz": cz, "ux": ux, "uz": uz, "e1": e1, "e2": e2}
		return best
