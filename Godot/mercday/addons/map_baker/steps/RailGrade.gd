@tool
class_name RailGrade extends MapBakeStep

#Vertical profile of each aligned rail line (MC prepRail) in world Y: terrace ground, box smoothed, decks
#over water, grade clamped. rail_profile: {version, lines: [{id, from, to, pts, y, wet, wt, br, floor_short}]}.

const STAGE := 6
const MIN_TERRACE: int = 8
const SMOOTH_R: int = 10
const SMOOTH_PASSES: int = 3
const DECK_CLEAR: float = 16.1
const MAX_GRADE: float = 0.35
const GRADE_PASSES: int = 8
const MAX_GAP_PX: int = 8
const ABUT_PX: int = 3
const T_W: float = MapConst.TERRACE * MapConst.HEIGHT_SCALE
const WATER_Y: float = MapConst.WATER_H * MapConst.HEIGHT_SCALE


func _init() -> void:
	inputs = PackedStringArray(["rail_aligned", "block_raw", "sea_frac", "river_mask"])
	outputs = PackedStringArray(["rail_profile"])


func run(ctx: MapBakeContext) -> bool:
	var aligned: Variant = ctx.get_value("rail_aligned")
	var raw: Image = ctx.get_image("block_raw")
	var sea: Image = ctx.get_image("sea_frac")
	var river: Image = ctx.get_image("river_mask")
	if not (aligned is Array) or raw == null or sea == null or river == null:
		return ctx.fail("RailGrade: rail_aligned, block_raw, sea_frac or river_mask missing")
	var codes: PackedByteArray = raw.get_data()
	var sea_b: PackedByteArray = sea.get_data()
	var river_b: PackedByteArray = river.get_data()
	var out: Array = []
	var wet_all: PackedByteArray = PackedByteArray()
	var br_all: PackedByteArray = PackedByteArray()
	var raised: int = 0
	var low: int = 0
	var max_grade: float = 0.0
	var by_id: Dictionary = {}
	for line: Dictionary in aligned:
		if line.has("junction"):
			out.append(junction(line, by_id.get(line["from"], {}), by_id.get(line["to"], {})))
			if (out.back() as Dictionary).is_empty():
				return ctx.fail("RailGrade: junction %s has no trunk sample %s/%s" % [line["id"], line["from"], line["to"]])
			continue
		var src_pts: Array = line["pts"]
		var pts: PackedFloat32Array = PackedFloat32Array(src_pts)
		var n: int = pts.size() >> 1
		if n < 2:
			return ctx.fail("RailGrade: line %s has %d samples" % [line["id"], n])
		var p: Dictionary = profile(pts, codes, sea_b, river_b, raw.get_width(), raw.get_height())
		var y: PackedFloat32Array = p["y"]
		wet_all.append_array(p["wet"])
		wet_all.append(0)
		br_all.append_array(p["br"])
		br_all.append(0)
		raised += int(p["raised"])
		low += int(p["floor_short"])
		for i: int in range(2, n - 1):
			max_grade = maxf(max_grade, absf(y[i] - y[i - 1]))
		out.append({"id": line["id"], "from": line["from"], "to": line["to"], "pts": src_pts.duplicate(), "y": Array(y),
			"wet": Array(p["wet"]), "wt": Array(p["wt"]), "br": Array(p["br"]), "floor_short": p["floor_short"]})
		by_id[line["id"]] = out.back()
	ctx.put_json("rail_profile", {"version": 1, "lines": out})
	var wet_runs: Vector2i = _runs(wet_all)
	var br_runs: Vector2i = _runs(br_all)
	ctx.log("RailGrade: lines %d samples %d wet %d runs %d br_runs %d longest %d raised %d short %d max_grade %.4f" % [
		by_id.size(), wet_all.size() - by_id.size(), wet_all.size() - wet_all.count(0), wet_runs.x, br_runs.x, br_runs.y,
		raised, low, max_grade] + " junctions %d" % (out.size() - by_id.size()))
	return not ctx.failed


#Junction: y lerps trunk "from" y at ia to "to" y at ib; wet, wt, br copy ia then ib by half; {} if one is missing.
static func junction(line: Dictionary, a: Dictionary, b: Dictionary) -> Dictionary:
	var n: int = (line["pts"] as Array).size() >> 1
	var ia: int = int(line.get("ia", -1))
	var ib: int = int(line.get("ib", -1))
	if n < 2 or ia < 0 or ib < 0 or ia >= (a.get("y", []) as Array).size() or ib >= (b.get("y", []) as Array).size():
		return {}
	var rec: Dictionary = {"id": line["id"], "from": line["from"], "to": line["to"], "pts": (line["pts"] as Array).duplicate(),
		"y": [], "wet": [], "wt": [], "br": [], "floor_short": 0, "junction": true, "ia": ia, "ib": ib}
	for i: int in n:
		var s: Array = [a, ia] if 2 * i < n else [b, ib]
		var y: float = lerpf(float(a["y"][ia]), float(b["y"][ib]), float(i) / float(n - 1))
		for key: String in ["y", "wet", "wt", "br"]:
			(rec[key] as Array).append(y if key == "y" else s[0][key][s[1]])
		rec["floor_short"] += int(int(rec["wet"][i]) != 0 and y < float(rec["wt"][i]) + DECK_CLEAR - 1e-3)
	return rec


#Profile of one line from its 1 px samples: {"y", "wet", "wt", "br", "floor_short", "raised"}.
static func profile(pts: PackedFloat32Array, codes: PackedByteArray, sea: PackedByteArray, river: PackedByteArray,
		rw: int, rh: int) -> Dictionary:
	var n: int = pts.size() >> 1
	var wet: PackedByteArray = PackedByteArray()
	wet.resize(n)
	var terr: PackedInt32Array = PackedInt32Array()
	terr.resize(n)
	for i: int in n:
		var cx: int = clampi(int(MapRng.jround(pts[2 * i])) >> 1, 0, rw - 1)
		var cz: int = clampi(int(MapRng.jround(pts[2 * i + 1])) >> 1, 0, rh - 1)
		wet[i] = water_kind(sea, river, cz * rw + cx)
		terr[i] = RouteGrid.terrace_of(codes[cz * rw + cx])
	var g: PackedFloat32Array = base(terr, wet)
	var wt: PackedFloat32Array = water_top(wet, g)
	var y: PackedFloat32Array = smooth(g, SMOOTH_R, SMOOTH_PASSES)
	for i: int in n:
		if wet[i] != 0:
			y[i] = maxf(y[i], wt[i] + DECK_CLEAR)
	clamp_grade(y, MAX_GRADE, GRADE_PASSES)
	var raised: int = deck_floor(y, wet, wt, MAX_GRADE)
	var low: int = 0
	for i: int in n:
		low += int(wet[i] != 0 and y[i] < wt[i] + DECK_CLEAR - 1e-3)
	return {"y": y, "wet": wet, "wt": wt, "br": spans(wet, MAX_GAP_PX, ABUT_PX), "floor_short": low, "raised": raised}


#0 dry, 1 sea, 2 lake or pond, 3 river.
static func water_kind(sea: PackedByteArray, river: PackedByteArray, j: int) -> int:
	return 1 if sea[j] >= MapConst.SEA_BYTE else (2 if river[j] == 2 else (3 if river[j] == 1 else 0))


#Dry samples sit at max(MIN_TERRACE, terrace) terraces; wet samples blend the nearest dry sample on each side by index.
static func base(terr: PackedInt32Array, wet: PackedByteArray) -> PackedFloat32Array:
	var n: int = terr.size()
	var g: PackedFloat32Array = PackedFloat32Array()
	g.resize(n)
	g.fill(MIN_TERRACE * T_W)
	var last: int = -1
	for i: int in n:
		if wet[i] != 0:
			continue
		g[i] = maxi(MIN_TERRACE, terr[i]) * T_W
		for k: int in range(last + 1, i):
			g[k] = g[i] if last < 0 else g[last] + (g[i] - g[last]) * float(k - last) / float(i - last)
		last = i
	if last >= 0:
		for k: int in range(last + 1, n):
			g[k] = g[last]
	return g


#World water top per sample: -1 dry, WATER_Y on sea and lake, one terrace under the blended bank on a river.
static func water_top(wet: PackedByteArray, g: PackedFloat32Array) -> PackedFloat32Array:
	var wt: PackedFloat32Array = PackedFloat32Array()
	wt.resize(wet.size())
	for i: int in wet.size():
		wt[i] = -1.0 if wet[i] == 0 else (maxf(WATER_Y, g[i] - T_W) if wet[i] == 3 else WATER_Y)
	return wt


#Box mean over [i - r, i + r] clipped to the line, Jacobi, passes times; with pin_ends both ends are then pinned back to g.
static func smooth(g: PackedFloat32Array, r: int, passes: int, pin_ends: bool = true) -> PackedFloat32Array:
	var x: PackedFloat32Array = g.duplicate()
	var n: int = x.size()
	for _pass: int in passes:
		var y: PackedFloat32Array = PackedFloat32Array()
		y.resize(n)
		for i: int in n:
			var sum: float = 0.0
			var lo: int = maxi(0, i - r)
			var hi: int = mini(n - 1, i + r)
			for k: int in range(lo, hi + 1):
				sum += x[k]
			y[i] = sum / (hi - lo + 1)
		x = y
	if pin_ends and n > 0:
		x[0] = g[0]
		x[n - 1] = g[n - 1]
	return x


#Forward then backward, passes times: each interior sample is clamped to g_max of the neighbour just visited.
static func clamp_grade(y: PackedFloat32Array, g_max: float, passes: int) -> void:
	var n: int = y.size()
	for _pass: int in passes:
		for i: int in range(1, n - 1):
			y[i] = clampf(y[i], y[i - 1] - g_max, y[i - 1] + g_max)
		for i: int in range(n - 2, 0, -1):
			y[i] = clampf(y[i], y[i + 1] - g_max, y[i + 1] + g_max)


#Raises interior samples to max over wet j of wt[j] + DECK_CLEAR - g_max * |i - j|; returns the samples raised.
static func deck_floor(y: PackedFloat32Array, wet: PackedByteArray, wt: PackedFloat32Array, g_max: float) -> int:
	var n: int = y.size()
	var env: PackedFloat64Array = PackedFloat64Array()
	env.resize(n)
	var cone: float = -INF
	for i: int in n:
		cone = maxf(cone - g_max, wt[i] + DECK_CLEAR if wet[i] != 0 else -INF)
		env[i] = cone
	cone = -INF
	var raised: int = 0
	for i: int in range(n - 1, 0, -1):
		cone = maxf(cone - g_max, wt[i] + DECK_CLEAR if wet[i] != 0 else -INF)
		var old: float = y[i]
		if i < n - 1 and maxf(env[i], cone) > old:
			y[i] = maxf(env[i], cone)
			raised += int(y[i] > old)
	return raised


#Bridge mask: wet samples, dry gaps of index distance 2..max_gap between wet samples, then abut samples both ways.
static func spans(wet: PackedByteArray, max_gap: int, abut: int) -> PackedByteArray:
	var n: int = wet.size()
	var br: PackedByteArray = PackedByteArray()
	br.resize(n)
	br.fill(0)
	var last: int = -1
	for i: int in n:
		if wet[i] == 0:
			continue
		br[i] = 1
		if last >= 0 and i - last <= max_gap:
			for k: int in range(last + 1, i):
				br[k] = 1
		last = i
	var out: PackedByteArray = br.duplicate()
	for i: int in n:
		if br[i] != 0:
			for k: int in range(maxi(0, i - abut), mini(n - 1, i + abut) + 1):
				out[k] = 1
	return out


#(maximal runs of nonzero samples, longest run in samples).
static func _runs(mask: PackedByteArray) -> Vector2i:
	var count: int = 0
	var longest: int = 0
	var cur: int = 0
	for v: int in mask:
		cur = cur + 1 if v != 0 else 0
		count += int(cur == 1)
		longest = maxi(longest, cur)
	return Vector2i(count, longest)
