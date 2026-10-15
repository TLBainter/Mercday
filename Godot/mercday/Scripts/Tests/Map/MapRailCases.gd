class_name MapRailCases extends RefCounted
#Case bodies of MapRailTests; RL1 reads only data "rj" (the RJ source), RL15 no data, the rest the baked data.

const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const T_W: float = MapConst.TERRACE * MapConst.HEIGHT_SCALE
const DECK: float = 16.1


static func _ck(res: Dictionary, label: String, ok: bool, why: String = "") -> void:
	TestFixtures.check(res, label, ok, why)

static func _near(a: float, b: float, eps: float = 1e-4) -> bool:
	return absf(a - b) <= eps

static func _lines(d: Dictionary) -> Array:
	return (d["profile"] as Dictionary)["lines"]


static func rl1(res: Dictionary, d: Dictionary) -> void:
	var src: Dictionary = d["rj"]
	var lines: Array = src["lines"]
	var copies: Array = [src.duplicate(true), src.duplicate(true), src.duplicate(true), src.duplicate(true)]
	(copies[0]["stations"] as Array).pop_back()
	copies[1]["lines"][0]["to"] = "Nowhere Station"
	(copies[2]["lines"] as Array).append({"id": "E15", "from": lines[0]["from"], "to": lines[13]["to"]})
	(copies[3]["lines"][13] as Dictionary).merge({"from": lines[0]["from"], "to": lines[0]["to"]}, true)
	var cases: Array = [["a 14-station copy", "stations 14"], ["a line with an unknown station", "unknown station"],
		["a copy with one extra line closing a cycle", "lines 15"], ["a 14-line copy with E14 moved onto E01", "not a tree"]]
	_ck(res, "RL1 check_graph accepts the RJ source", RailAlign.check_graph(src).is_empty(), RailAlign.check_graph(src))
	for k: int in cases.size():
		var why: String = RailAlign.check_graph(copies[k])
		_ck(res, "RL1 check_graph rejects " + str(cases[k][0]), why.contains(str(cases[k][1])), why)


static func rl2(res: Dictionary, d: Dictionary) -> void:
	var al: Array = d["aligned"]
	var pl: Array = _lines(d)
	var bad: int = 0
	for i: int in mini(al.size(), pl.size()):
		var a: Dictionary = al[i]
		var p: Dictionary = pl[i]
		var ok: bool = p["id"] == a["id"] and p["pts"] == a["pts"]
		for k: String in ["y", "wet", "wt", "br"]:
			ok = ok and (p[k] as Array).size() == (a["pts"] as Array).size() >> 1
		bad += int(not ok)
	_ck(res, "RL2 profile has 14 lines in aligned order, pts equal, per-sample arrays sized", al.size() == 14
		and pl.size() == 14 and bad == 0, "%d bad of %d" % [bad, pl.size()])


static func rl3(res: Dictionary, d: Dictionary) -> void:
	var worst: float = 0.0
	for a: Dictionary in d["aligned"]:
		for o: Variant in a["off"]:
			worst = maxf(worst, absf(float(o)))
	_ck(res, "RL3 aligned |off| <= 8 px on every sample", worst <= 8.0 + 1e-6, "max %.3f" % worst)


static func rl4(res: Dictionary, d: Dictionary) -> void:
	var deg: Dictionary = {}
	for a: Dictionary in d["aligned"]:
		for k: String in ["from", "to"]:
			deg[a[k]] = int(deg.get(a[k], 0)) + 1
	var hist: Dictionary = {}
	for s: Variant in deg:
		hist[deg[s]] = int(hist.get(deg[s], 0)) + 1
	_ck(res, "RL4 station degrees 1 x7, 2 x4, 3 x3, 4 x1 and rail_lines dead_ends 7", hist == {1: 7, 2: 4, 3: 3, 4: 1}
		and int((d["lines"] as Dictionary)["dead_ends"]) == 7, str(hist))


static func rl5(res: Dictionary, d: Dictionary) -> void:
	var worst: float = 0.0
	for p: Dictionary in _lines(d):
		var y: Array = p["y"]
		for i: int in range(2, y.size() - 1):
			worst = maxf(worst, absf(float(y[i]) - float(y[i - 1])))
	_ck(res, "RL5 interior grade <= 0.351 world per px", worst > 0.0 and worst <= 0.351, "max %.4f" % worst)


static func rl6(res: Dictionary, d: Dictionary) -> void:
	var raw: PackedByteArray = d["raw"]
	var bad: int = 0
	for p: Dictionary in _lines(d):
		var pts: Array = p["pts"]
		var y: Array = p["y"]
		for e: int in [0, y.size() - 1]:
			var cx: int = int(MapRng.jround(float(pts[2 * e]))) >> 1
			var cz: int = int(MapRng.jround(float(pts[2 * e + 1]))) >> 1
			var want: float = maxi(8, RouteGrid.terrace_of(raw[cz * RW + cx])) * T_W
			bad += int(absf(float(y[e]) - want) > 1e-3)
	_ck(res, "RL6 both line ends pinned to max(8, raw terrace) x T_W", bad == 0, "%d of 28 ends off" % bad)


static func rl7(res: Dictionary, d: Dictionary) -> void:
	var wet_n: int = 0
	var runs: int = 0
	var bad: int = 0
	for p: Dictionary in _lines(d):
		var wet: PackedByteArray = BakeRailBridges.bytes_of(p["wet"])
		runs += BakeRailBridges.runs(wet).size() >> 1
		wet_n += wet.size() - wet.count(0)
		bad += int(p["floor_short"])
		for i: int in wet.size():
			bad += int(wet[i] != 0 and float(p["y"][i]) < float(p["wt"][i]) + DECK - 1e-3)
	_ck(res, "RL7 290 wet samples in 10 runs; every deck at least wt + 16.1; floor_short 0", wet_n == 290 and runs == 10
		and bad == 0, "wet %d runs %d low or short %d" % [wet_n, runs, bad])


static func rl8(res: Dictionary, d: Dictionary) -> void:
	var near: PackedByteArray = PackedByteArray()
	near.resize(RW * RH)
	for p: Dictionary in _lines(d):
		var pts: Array = p["pts"]
		var br: Array = p["br"]
		for i: int in br.size():
			if int(br[i]) != 0:
				continue
			var at: Vector2 = Vector2(float(pts[2 * i]), float(pts[2 * i + 1]))
			var c: Vector2i = Vector2i(floori(at.x / 2.0), floori(at.y / 2.0))
			for cz: int in range(maxi(0, c.y - 5), mini(RH - 1, c.y + 5) + 1):
				for cx: int in range(maxi(0, c.x - 5), mini(RW - 1, c.x + 5) + 1):
					if Vector2(2.0 * cx + 1.0, 2.0 * cz + 1.0).distance_squared_to(at) <= 64.0:
						near[cz * RW + cx] = 1
	var bad: int = 0
	for j: int in d["changed"]:
		bad += int(near[j] == 0 or (d["level"] as PackedByteArray)[j] > (d["raw"] as PackedByteArray)[j])
	_ck(res, "RL8 block_level equals block_raw beyond 8 px of the track and is never above it", bad == 0, "%d bad" % bad)


static func rl9(res: Dictionary, d: Dictionary) -> void:
	var lv: PackedByteArray = d["level"]
	var sea: PackedByteArray = d["sea"]
	var bad: int = 0
	for j: int in d["changed"]:
		bad += int(lv[j] < MapConst.LEVEL_SHORE or sea[j] >= 128 or (d["river"] as PackedByteArray)[j] != 0)
	_ck(res, "RL9 no cut cell below LEVEL_SHORE, on sea or on river_mask", bad == 0, "%d bad" % bad)


static func rl10(res: Dictionary, d: Dictionary) -> void:
	var raw: PackedByteArray = d["raw"]
	var lv: PackedByteArray = d["level"]
	var sea: PackedByteArray = d["sea"]
	var river: PackedByteArray = d["river"]
	var offs: PackedInt32Array = RailCutFill.offsets()
	var seen: int = 0
	var bad: int = 0
	for p: Dictionary in _lines(d):
		var pts: Array = p["pts"]
		var y: Array = p["y"]
		var br: Array = p["br"]
		for i: int in y.size():
			if int(br[i]) != 0:
				continue
			var t: int = RailCutFill.target_code(float(y[i]))
			var x: int = int(MapRng.jround(float(pts[2 * i])))
			var z: int = int(MapRng.jround(float(pts[2 * i + 1])))
			for k: int in range(0, offs.size(), 2):
				var px: int = x + offs[k]
				var pz: int = z + offs[k + 1]
				if px < 0 or pz < 0 or (px >> 1) >= RW or (pz >> 1) >= RH:
					continue
				var j: int = (pz >> 1) * RW + (px >> 1)
				if sea[j] >= 128 or river[j] != 0 or raw[j] < MapConst.LEVEL_SHORE:
					continue
				seen += 1
				bad += int(lv[j] > t)
	var n: int = (d["changed"] as PackedInt32Array).size()
	_ck(res, "RL10 changed cells in 2800-4000 and every eligible bed cell at or under target_code", n >= 2800 and n <= 4000
		and seen > 0 and bad == 0, "changed %d, %d of %d bed cells above target" % [n, bad, seen])


static func rl11(res: Dictionary, d: Dictionary) -> void:
	var m: PackedByteArray = d["mask"]
	_ck(res, "RL11 rail_mask counts 1 = 32716 and 2 = 16075", m.count(1) == 32716 and m.count(2) == 16075,
		"1 = %d, 2 = %d" % [m.count(1), m.count(2)])


static func rl14(res: Dictionary, d: Dictionary) -> void:
	var spans: Array = (d["bridges"] as Dictionary)["spans"]
	var lines: Array = _lines(d)
	var wet_runs: int = 0
	var bad: int = 0
	var used: Dictionary = {}
	for s: Dictionary in spans:
		var wet: PackedByteArray = BakeRailBridges.bytes_of((lines[int(s["index"])] as Dictionary)["wet"])
		bad += int(int(s["n_mid"]) != BakeRailBridges.n_mid(float(s["len"])))
		for pier: Dictionary in s["piers"]:
			bad += int(wet[clampi(roundi(float(pier["s"])), 0, wet.size() - 1)] == 0)
	for li: int in lines.size():
		var runs: PackedInt32Array = BakeRailBridges.runs(BakeRailBridges.bytes_of((lines[li] as Dictionary)["wet"]))
		for r: int in range(0, runs.size(), 2):
			wet_runs += 1
			var hit: int = -1
			for si: int in spans.size():
				var s: Dictionary = spans[si]
				if int(s["index"]) == li and int(s["i0"]) <= runs[r] and int(s["i1"]) >= runs[r + 1]:
					hit = si
			if hit >= 0:
				used[hit] = true
			bad += int(hit < 0)
	var n: int = spans.size()
	_ck(res, "RL14 every wet run inside one span, n_mid by formula, piers wet, count >= 10 - merged", bad == 0
		and n >= 10 - (wet_runs - used.size()) and n == int((d["bridges"] as Dictionary)["count"]),
		"spans %d wet runs %d bad %d" % [n, wet_runs, bad])


static func _wet(n: int, at: Array) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(n)
	for i: Variant in at:
		out[int(i)] = 1
	return out


static func rl15(res: Dictionary, _d: Dictionary) -> void:
	var g: PackedFloat32Array = RailGrade.base(PackedInt32Array([10, 0, 0, 12, 5]), PackedByteArray([0, 1, 1, 0, 0]))
	var s: PackedFloat32Array = RailGrade.smooth(PackedFloat32Array([10, 0, 0, 0, 0, 0, 20]), 2, 3)
	var y: PackedFloat32Array = PackedFloat32Array([0, 10, 0, 10, 0])
	RailGrade.clamp_grade(y, 0.35, 8)
	var step: float = 0.0
	for i: int in range(1, y.size()):
		step = maxf(step, absf(y[i] - y[i - 1]))
	var yd: PackedFloat32Array = PackedFloat32Array([10, 10, 10, 10, 10, 10])
	var raised: int = RailGrade.deck_floor(yd, _wet(6, [2]), PackedFloat32Array([-1, -1, 50, -1, -1, -1]), 0.35)
	_ck(res, "RL15 base blends wet samples between dry ones and floors dry samples at terrace 8", _near(g[0], 10.0 * T_W)
		and _near(g[1], (10.0 + 2.0 / 3.0) * T_W) and _near(g[2], (10.0 + 4.0 / 3.0) * T_W) and _near(g[4], 8.0 * T_W))
	_ck(res, "RL15 smooth pins both ends, moves the interior; clamp_grade bounds steps and keeps ends",
		_near(s[0], 10.0) and _near(s[6], 20.0) and s[1] > 0.0 and step <= 0.35 + 1e-5 and y[0] == 0.0 and y[4] == 0.0)
	_ck(res, "RL15 deck_floor lifts the cone around a wet sample and skips the ends", raised == 4
		and _near(yd[2], 66.1, 1e-3) and _near(yd[1], 65.75, 1e-3) and yd[0] == 10.0 and yd[5] == 10.0, "raised %d" % raised)
	var abut: PackedByteArray = RailGrade.spans(_wet(30, [10]), 8, 3)
	_ck(res, "RL15 spans: gap 8 merged, gap 9 not, abutment 3", RailGrade.spans(_wet(30, [10, 18]), 8, 0).count(1) == 9
		and RailGrade.spans(_wet(30, [10, 19]), 8, 0).count(1) == 2 and abut.count(1) == 7 and abut[7] == 1 and abut[6] == 0)
	_ck(res, "RL15 BakeRailBridges runs are inclusive; n_mid is 0 at len 19.2 and 1 at len 33.6",
		BakeRailBridges.runs(PackedByteArray([0, 1, 1, 0, 0, 1])) == PackedInt32Array([1, 2, 5, 5])
		and BakeRailBridges.n_mid(19.2) == 0 and BakeRailBridges.n_mid(33.6) == 1)
	_ck(res, "RL15 target_code at terraces 8, 9, 12 is 3, 4, 7; offsets hold 29 pairs", RailCutFill.target_code(8.0 * T_W) == 3
		and RailCutFill.target_code(9.0 * T_W) == 4 and RailCutFill.target_code(12.0 * T_W) == 7
		and RailCutFill.offsets().size() == 58)
	var pcs: Array = BakeRail.pieces(6, PackedByteArray([0, 0, 1, 1, 1, 0]), func(i: int) -> int: return 1 if i < 3 else 2)
	var shared: bool = pcs.size() == 4 and int((pcs[0] as Dictionary)["i0"]) == 0 and int((pcs[3] as Dictionary)["i1"]) == 5
	for k: int in pcs.size() - 1:
		shared = shared and (pcs[k] as Dictionary)["i1"] == (pcs[k + 1] as Dictionary)["i0"]
	_ck(res, "RL15 BakeRail.pieces splits at nation and deck changes with shared boundaries", shared
		and bool((pcs[1] as Dictionary)["deck"]) and int((pcs[2] as Dictionary)["nation"]) == 2, str(pcs))


static func _rect_dist(px: float, pz: float, r: Array) -> float:
	var dx: float = maxf(maxf(float(r[0]) - px, 0.0), px - float(r[2]))
	var dz: float = maxf(maxf(float(r[1]) - pz, 0.0), pz - float(r[3]))
	return Vector2(dx, dz).length()


static func rl17(res: Dictionary, d: Dictionary) -> void:
	var sts: Array = (d["stations"] as Dictionary)["stations"]
	var rj: Array = (d["rj"] as Dictionary)["stations"]
	var by_line: Dictionary = {}
	for a: Dictionary in d["aligned"]:
		by_line[a["id"]] = a["pts"]
	var labels: PackedStringArray = PackedStringArray()
	var bad: int = 0
	var gap: float = 0.0
	for i: int in sts.size():
		var st: Dictionary = sts[i]
		bad += int(not (i < rj.size() and st["id"] == (rj[i] as Dictionary)["name"]))
		if st["source"] != "row":
			labels.append("%s %s %s" % [st["source"], st["name"], st["key"]])
		gap = maxf(gap, float(st["track_gap"]))
		var best: float = INF
		for lid: Variant in st["lines"]:
			var pts: Array = by_line[lid]
			for k: int in pts.size() >> 1:
				best = minf(best, _rect_dist(float(pts[2 * k]), float(pts[2 * k + 1]), st["rect"]))
		bad += int(best > 12.0)
	_ck(res, "RL17 15 stations in RJ order, 14 row and 1 label (Marida), rect within 12 px of track, max track_gap 42.7",
		sts.size() == 15 and labels == PackedStringArray(["label Marida Station " + BakeStations.MARIDA_KEY]) and bad == 0
		and absf(gap - 42.7) <= 0.1, "bad %d, labels %s, max gap %.2f" % [bad, labels, gap])


static func rl18(res: Dictionary, d: Dictionary) -> void:
	var rl: Array = (d["lines"] as Dictionary)["lines"]
	var pl: Array = _lines(d)
	var bad: int = 0
	for li: int in mini(rl.size(), pl.size()):
		var pcs: Array = (rl[li] as Dictionary)["pieces"]
		var br: Array = (pl[li] as Dictionary)["br"]
		var ok: bool = (rl[li] as Dictionary)["id"] == (pl[li] as Dictionary)["id"] and not pcs.is_empty()
		ok = ok and int((pcs[0] as Dictionary)["i0"]) == 0 and int((pcs[pcs.size() - 1] as Dictionary)["i1"]) == br.size() - 1
		for k: int in pcs.size():
			var c: Dictionary = pcs[k]
			ok = ok and int(c["i1"]) > int(c["i0"])
			if k > 0:
				ok = ok and int(pcs[k - 1]["i1"]) == int(c["i0"]) and (pcs[k - 1]["nation"] != c["nation"]
					or pcs[k - 1]["deck"] != c["deck"])
			for i: int in range(int(c["i0"]), int(c["i1"])):
				ok = ok and (not bool(c["deck"]) or (int(br[i]) != 0 and int(br[i + 1]) != 0))
		bad += int(not ok)
	_ck(res, "RL18 pieces cover each line with shared boundaries, break on nation or deck, deck only on bridge segments",
		rl.size() == 14 and bad == 0, "%d bad lines" % bad)
