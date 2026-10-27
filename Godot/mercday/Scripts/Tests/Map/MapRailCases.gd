class_name MapRailCases extends RefCounted
#Case bodies of MapRailTests; the check_graph case reads only data "rj" (the railroad source), the grade and bridge unit
#case and the spur placer case no data, the rest the baked data.

const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const T_W: float = RailGrade.T_W
const DECK: float = 16.1
const FROM_NAME: String = "Marida Station"
const TO_NAME: String = "Dukstalon Memorial Station"
const TRAIL_EDGES: int = 522  #edges other than the 15 TRAIN edges in the baked route graph
static func _lines(d: Dictionary) -> Array:
	return (d["profile"] as Dictionary)["lines"]

static func check_graph_validates_source(res: Dictionary, d: Dictionary) -> void:
	var src: Dictionary = d["rj"]
	var lines: Array = src["lines"]
	var copies: Array = [src.duplicate(true), src.duplicate(true), src.duplicate(true), src.duplicate(true)]
	(copies[0]["stations"] as Array).pop_back()
	copies[1]["lines"][0]["to"] = "Nowhere Station"
	(copies[2]["lines"] as Array).append({"id": "E16", "from": lines[0]["from"], "to": lines[13]["to"]})
	(copies[3]["lines"][13] as Dictionary).merge({"from": lines[0]["from"], "to": lines[0]["to"]}, true)
	var cases: Array = [["a 15-station copy", "stations 15"], ["a line with an unknown station", "unknown station"],
		["a copy with one extra line closing a cycle", "lines 16"], ["a 15-line copy with E14 moved onto E01", "not a tree"]]
	TestFixtures.check(res, "check_graph accepts the RJ source", RailAlign.check_graph(src).is_empty(),
		RailAlign.check_graph(src))
	for k: int in cases.size():
		var why: String = RailAlign.check_graph(copies[k])
		TestFixtures.check(res, "check_graph rejects " + str(cases[k][0]), why.contains(str(cases[k][1])), why)

static func profile_matches_aligned(res: Dictionary, d: Dictionary) -> void:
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
	TestFixtures.check(res,
		"profile has 15 trunk lines and the junctions in aligned order, pts equal, per-sample arrays sized",
		RailJunction.trunks(al).size() == 15 and pl.size() == al.size() and bad == 0, "%d bad of %d" % [bad, pl.size()])

static func aligned_offsets_within_limit(res: Dictionary, d: Dictionary) -> void:
	var worst: float = 0.0
	for a: Dictionary in d["aligned"]:
		for o: Variant in a["off"]:
			worst = maxf(worst, absf(float(o)))
	TestFixtures.check(res, "aligned |off| <= 8 px on every sample", worst <= 8.0 + 1e-6, "max %.3f" % worst)

static func station_degrees(res: Dictionary, d: Dictionary) -> void:
	var deg: Dictionary = {}
	for a: Dictionary in RailJunction.trunks(d["aligned"] as Array):
		for k: String in ["from", "to"]:
			deg[a[k]] = int(deg.get(a[k], 0)) + 1
	var hist: Dictionary = {}
	for s: Variant in deg:
		hist[deg[s]] = int(hist.get(deg[s], 0)) + 1
	TestFixtures.check(res, "station degrees 1 x8, 2 x4, 3 x3, 5 x1 and rail_lines dead_ends 8",
		hist == {1: 8, 2: 4, 3: 3, 5: 1}
		and int((d["lines"] as Dictionary)["dead_ends"]) == 8, str(hist))  #E15 Kahfald spur joins E13

static func interior_grade_bound(res: Dictionary, d: Dictionary) -> void:
	var worst: float = 0.0
	for p: Dictionary in _lines(d):
		var y: Array = p["y"]
		for i: int in range(2, y.size() - 1):
			worst = maxf(worst, absf(float(y[i]) - float(y[i - 1])))
	TestFixtures.check(res, "interior grade <= 0.351 world per px", worst > 0.0 and worst <= 0.351, "max %.4f" % worst)

static func line_ends_pinned(res: Dictionary, d: Dictionary) -> void:
	var raw: PackedByteArray = d["raw"]
	var bad: int = 0
	for p: Dictionary in RailJunction.trunks(_lines(d)):
		var pts: Array = p["pts"]
		var y: Array = p["y"]
		for e: int in [0, y.size() - 1]:
			var cx: int = int(MapRng.jround(float(pts[2 * e]))) >> 1
			var cz: int = int(MapRng.jround(float(pts[2 * e + 1]))) >> 1
			var want: float = maxi(8, RouteGrid.terrace_of(raw[cz * RW + cx])) * T_W
			bad += int(absf(float(y[e]) - want) > 1e-3)
	TestFixtures.check(res, "both line ends pinned to max(8, raw terrace) x T_W", bad == 0, "%d of 30 ends off" % bad)

static func wet_samples_and_deck_height(res: Dictionary, d: Dictionary) -> void:
	var wet_n: int = 0
	var runs: int = 0
	var bad: int = 0
	for p: Dictionary in RailJunction.trunks(_lines(d)):
		var wet: PackedByteArray = BakeRailBridges.bytes_of(p["wet"])
		runs += BakeRailBridges.runs(wet).size() >> 1
		wet_n += wet.size() - wet.count(0)
		bad += int(p["floor_short"])
		for i: int in wet.size():
			bad += int(wet[i] != 0 and float(p["y"][i]) < float(p["wt"][i]) + DECK - 1e-3)
	TestFixtures.check(res, "301 wet samples in 10 runs; every deck at least wt + 16.1; floor_short 0",
		wet_n == 301 and runs == 10
		and bad == 0, "wet %d runs %d low or short %d" % [wet_n, runs, bad])

static func cuts_stay_near_track(res: Dictionary, d: Dictionary) -> void:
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
	TestFixtures.check(res, "block_level equals block_raw beyond 8 px of the track and is never above it", bad == 0,
		"%d bad" % bad)

static func cuts_avoid_shore_sea_river(res: Dictionary, d: Dictionary) -> void:
	var lv: PackedByteArray = d["level"]
	var sea: PackedByteArray = d["sea"]
	var bad: int = 0
	for j: int in d["changed"]:
		bad += int(lv[j] < MapConst.LEVEL_SHORE or sea[j] >= 128 or (d["river"] as PackedByteArray)[j] != 0)
	TestFixtures.check(res, "no cut cell below LEVEL_SHORE, on sea or on river_mask", bad == 0, "%d bad" % bad)

static func bed_cells_at_target(res: Dictionary, d: Dictionary) -> void:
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
	TestFixtures.check(res, "changed cells in 2800-4000 and every eligible bed cell at or under target_code",
		n >= 2800 and n <= 4000
		and seen > 0 and bad == 0, "changed %d, %d of %d bed cells above target" % [n, bad, seen])

static func rail_mask_counts(res: Dictionary, d: Dictionary) -> void:
	var m: PackedByteArray = d["mask"]
	TestFixtures.check(res, "rail_mask counts 1 = 32737 and 2 = 16356", m.count(1) == 32737 and m.count(2) == 16356,
		"1 = %d, 2 = %d" % [m.count(1), m.count(2)])

static func train_edges_join_stations(res: Dictionary, d: Dictionary) -> void:
	var net: RouteNetwork = d["network"]
	var train: int = 0
	var bad: int = 0
	for e: RouteEdge in net.edges:
		if e.mode_mask != RouteEdge.MODE_TRAIN:
			continue
		train += 1
		bad += int(net.nodes[e.a].kind != RouteNode.Kind.STATION or net.nodes[e.b].kind != RouteNode.Kind.STATION
			or e.surface != -1 or e.bridge_id != -1)
	var rest: int = net.edges.size() - train
	TestFixtures.check(res, "15 TRAIN edges between STATION nodes, surface and bridge -1; %d other edges" % TRAIL_EDGES,
		train == 15 and bad == 0 and rest == TRAIL_EDGES, "train %d bad %d other %d" % [train, bad, rest])

static func _station_node(net: RouteNetwork, d: Dictionary, station: String) -> int:
	for st: Dictionary in (d["stations"] as Dictionary)["stations"]:
		if st["id"] == station:
			return net.node_for_settlement(StringName(str(st["key"])))
	return -1

static func train_route_length_and_days(res: Dictionary, d: Dictionary) -> void:
	var net: RouteNetwork = d["network"]
	var a: int = _station_node(net, d, FROM_NAME)
	var b: int = _station_node(net, d, TO_NAME)
	var path: RoutePath = net.route(a, b, RouteEdge.MODE_TRAIN)  #3431.6 px x 0.6293 = 2159.5 km; days = km / 250
	var days: float = path.days("train")
	TestFixtures.check(res, "train route Marida to Dukstalon is 2159.5 km +-1% and 8.638 +-0.2 days",
		a >= 0 and b >= 0 and not path.is_empty() and absf(path.length_km - 2159.5) <= 21.595 and absf(days - 8.638) <= 0.2,
		"%.1f km %.2f days" % [path.length_km, days])

static func bridge_spans_cover_wet_runs(res: Dictionary, d: Dictionary) -> void:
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
	TestFixtures.check(res, "every wet run inside one span, n_mid by formula, piers wet, count >= 10 - merged", bad == 0
		and n >= 10 - (wet_runs - used.size()) and n == int((d["bridges"] as Dictionary)["count"]),
		"spans %d wet runs %d bad %d" % [n, wet_runs, bad])

static func _wet(n: int, at: Array) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(n)
	for i: Variant in at:
		out[int(i)] = 1
	return out

static func grade_and_bridge_units(res: Dictionary, _d: Dictionary) -> void:
	var g: PackedFloat32Array = RailGrade.base(PackedInt32Array([10, 0, 0, 12, 5]), PackedByteArray([0, 1, 1, 0, 0]))
	var s: PackedFloat32Array = RailGrade.smooth(PackedFloat32Array([10, 0, 0, 0, 0, 0, 20]), 2, 3)
	var y: PackedFloat32Array = PackedFloat32Array([0, 10, 0, 10, 0])
	RailGrade.clamp_grade(y, 0.35, 8)
	var step: float = 0.0
	for i: int in range(1, y.size()):
		step = maxf(step, absf(y[i] - y[i - 1]))
	var yd: PackedFloat32Array = PackedFloat32Array([10, 10, 10, 10, 10, 10])
	var raised: int = RailGrade.deck_floor(yd, _wet(6, [2]), PackedFloat32Array([-1, -1, 50, -1, -1, -1]), 0.35)
	TestFixtures.check(res, "base blends wet samples between dry ones and floors dry samples at terrace 8",
		TestFixtures.near(g[0], 10.0 * T_W, 1e-4)
		and TestFixtures.near(g[1], (10.0 + 2.0 / 3.0) * T_W, 1e-4)
		and TestFixtures.near(g[2], (10.0 + 4.0 / 3.0) * T_W, 1e-4) and TestFixtures.near(g[4], 8.0 * T_W, 1e-4))
	TestFixtures.check(res, "smooth pins both ends, moves the interior; clamp_grade bounds steps and keeps ends",
		TestFixtures.near(s[0], 10.0, 1e-4) and TestFixtures.near(s[6], 20.0, 1e-4) and s[1] > 0.0 and step <= 0.35 + 1e-5
		and y[0] == 0.0 and y[4] == 0.0)
	TestFixtures.check(res, "deck_floor lifts the cone around a wet sample and skips the ends", raised == 4
		and TestFixtures.near(yd[2], 66.1, 1e-3) and TestFixtures.near(yd[1], 65.75, 1e-3) and yd[0] == 10.0
		and yd[5] == 10.0, "raised %d" % raised)
	var abut: PackedByteArray = RailGrade.spans(_wet(30, [10]), 8, 3)
	TestFixtures.check(res, "spans: gap 8 merged, gap 9 not, abutment 3",
		RailGrade.spans(_wet(30, [10, 18]), 8, 0).count(1) == 9
		and RailGrade.spans(_wet(30, [10, 19]), 8, 0).count(1) == 2 and abut.count(1) == 7 and abut[7] == 1 and abut[6] == 0)
	TestFixtures.check(res, "BakeRailBridges runs are inclusive; n_mid is 0 at len 19.2 and 1 at len 33.6",
		BakeRailBridges.runs(PackedByteArray([0, 1, 1, 0, 0, 1])) == PackedInt32Array([1, 2, 5, 5])
		and BakeRailBridges.n_mid(19.2) == 0 and BakeRailBridges.n_mid(33.6) == 1)
	TestFixtures.check(res, "target_code at terraces 8, 9, 12 is 3, 4, 7; offsets hold 29 pairs",
		RailCutFill.target_code(8.0 * T_W) == 3
		and RailCutFill.target_code(9.0 * T_W) == 4 and RailCutFill.target_code(12.0 * T_W) == 7
		and RailCutFill.offsets().size() == 58)
	var pcs: Array = BakeRail.pieces(6, PackedByteArray([0, 0, 1, 1, 1, 0]), func(i: int) -> int: return 1 if i < 3 else 2)
	var shared: bool = pcs.size() == 4 and int((pcs[0] as Dictionary)["i0"]) == 0 and int((pcs[3] as Dictionary)["i1"]) == 5
	for k: int in pcs.size() - 1:
		shared = shared and (pcs[k] as Dictionary)["i1"] == (pcs[k + 1] as Dictionary)["i0"]
	TestFixtures.check(res, "BakeRail.pieces splits at nation and deck changes with shared boundaries", shared
		and bool((pcs[1] as Dictionary)["deck"]) and int((pcs[2] as Dictionary)["nation"]) == 2, str(pcs))

static func rail_chunk_index(res: Dictionary, _d: Dictionary) -> void:
	var idx: MapChunkIndex = load(MapData.BAKED_DIR + "props/rail/index.tres") as MapChunkIndex
	var over: int = 0
	var bad: int = 0
	var n: int = idx.coords.size() if idx != null else 0
	for i: int in n:
		for v: int in idx.surfaces_of(i):
			over += int(v > MapConst.STRUCT_CHUNK_VERTS)
	var picks: Array = [0, n >> 1, n - 1] if n > 0 else []
	for i: int in picks:
		var mesh: ArrayMesh = load(idx.paths[i]) as ArrayMesh
		bad += int(mesh == null)
		for s: int in mesh.get_surface_count() if mesh != null else 0:
			var arr: Variant = mesh.surface_get_arrays(s)[Mesh.ARRAY_CUSTOM0]
			var tags: PackedByteArray = arr if arr is PackedByteArray else PackedByteArray()
			for k: int in range(0, tags.size(), 4):
				bad += int(tags[k] != tags[0])
			bad += int(tags.is_empty())
	TestFixtures.check(res, "rail index has layer rail, surfaces within the cap, one nation byte per sampled surface",
		idx != null and idx.layer == &"rail" and n > 0 and over == 0 and bad == 0,
		"%d chunks, %d over, %d mixed, empty or unloaded" % [n, over, bad])

static func _rect_dist(px: float, pz: float, r: Array) -> float:
	var dx: float = maxf(maxf(float(r[0]) - px, 0.0), px - float(r[2]))
	var dz: float = maxf(maxf(float(r[1]) - pz, 0.0), pz - float(r[3]))
	return Vector2(dx, dz).length()

static func stations_match_source(res: Dictionary, d: Dictionary) -> void:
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
	TestFixtures.check(res,
		"16 stations in RJ order, 15 rows and 1 label (Marida), rect within 12 px of track, max track_gap 42.7",
		sts.size() == 16 and labels == PackedStringArray(["label Marida Station " + BakeStations.MARIDA_KEY]) and bad == 0
		and absf(gap - 42.7) <= 0.1, "bad %d, labels %s, max gap %.2f" % [bad, labels, gap])

static func pieces_cover_lines(res: Dictionary, d: Dictionary) -> void:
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
	TestFixtures.check(res,
		"pieces cover each line with shared boundaries, break on nation or deck, deck only on bridge segments",
		RailJunction.trunks(pl).size() == 15 and rl.size() == pl.size() and bad == 0, "%d bad lines" % bad)

static func sample_gap_and_trunk_length(res: Dictionary, d: Dictionary) -> void:
	var worst: float = 0.0
	var total: float = 0.0
	for a: Dictionary in d["aligned"]:
		var f: Array = a["pts"]
		for k: int in range(2, f.size() - 1, 2):
			var g: float = Vector2(float(f[k - 2]), float(f[k - 1])).distance_to(Vector2(float(f[k]), float(f[k + 1])))
			worst = maxf(worst, g)
			total += 0.0 if a.has("junction") else g
	TestFixtures.check(res, "sample gap <= 1.5 px and trunk length 6714.5 px +-0.5%", worst <= 1.5
		and absf(total - 6714.5) <= 6714.5 * 0.005, "max gap %.3f, total %.1f" % [worst, total])

static func route_modes_separate(res: Dictionary, d: Dictionary) -> void:
	var net: RouteNetwork = d["network"]
	var a: int = _station_node(net, d, FROM_NAME)
	var b: int = _station_node(net, d, TO_NAME)
	var foot_train: int = 0
	var train_other: int = 0
	for eid: int in net.route(a, b, RouteEdge.MODE_FOOT).edge_ids:
		foot_train += int((net.edge(eid).mode_mask & RouteEdge.MODE_TRAIN) != 0)
	for eid: int in net.route(a, b, RouteEdge.MODE_TRAIN).edge_ids:
		train_other += int(net.edge(eid).mode_mask != RouteEdge.MODE_TRAIN)
	TestFixtures.check(res, "foot route uses no TRAIN edge; train route uses only TRAIN edges",
		a >= 0 and b >= 0 and foot_train == 0 and train_other == 0,
		"foot on train %d, train on other %d" % [foot_train, train_other])

#Spur placer: straight trunk T (0,0)-(300,0) ending at B, spur station A at (150,60) heading east.
static func spur_placer_unit(res: Dictionary) -> void:
	var flat: Array = range(602).map(func(k: int) -> float: return float(k >> 1) if k % 2 == 0 else 0.0)
	var tr: Array = [{"id": "T", "from": "C", "to": "B", "pts": flat, "off": []}]
	var st: Dictionary = {"A": Vector2(150, 60), "B": Vector2(300, 0), "C": Vector2.ZERO}
	var sp: Dictionary = {"id": "S", "from": "A", "to": "B", "points": [[150.0, 60.0], [160.0, 60.0]]}
	var got: Array = [0, -1].map(func(w: int) -> Dictionary: return RailSpur.place(sp, st, tr,
		func(_x: float, z: float) -> int: return w if z >= 20.0 and z <= 40.0 else 0, PackedVector3Array()))
	var c: PackedVector2Array = RouteRail.flat_pts((got[0] as Dictionary).get("rec", {}).get("pts", []))
	var n: int = c.size()
	var ok: bool = n > 4 and got[0]["rec"]["join"]["line"] == "T" and is_zero_approx(c[n - 1].y)
	ok = ok and (c[n - 1] - c[n - 4]).normalized().x >= cos(deg_to_rad(46.0)) and RailSpur.radius(c).x >= RailSpur.R_MIN
	ok = ok and (n - 1) / c[0].distance_to(c[n - 1]) < 1.3 and Array(c).all(func(q: Vector2) -> bool: return q.y >= -1e-3)
	var sc: Array = got.map(func(g: Dictionary) -> float: return String(g.get("text", "")).get_slice("score ", 1).to_float())
	TestFixtures.check(res, "unit spur joins T at <= 45 deg, rmin >= R_MIN, len/chord < 1.3, station side", ok,
		str(got[0].get("text", "")))
	st["A"] = Vector2(150, 130)
	TestFixtures.check(res, "a water band adds >= 80 to the score; a station 130 px off has no join", sc[1] - sc[0] >= 80.0
		and RailSpur.place(sp, st, tr, func(_x: float, _z: float) -> int: return 0, PackedVector3Array()).is_empty(), str(sc))

#Spur join limit 23 px: the spur rules put J 22.0 px from the foot at angle 20.
static func spurs_join_trunks(res: Dictionary, d: Dictionary) -> void:
	var al: Array = d["aligned"]
	var ids: Array = al.map(func(a: Dictionary) -> String: return str(a["id"]))
	var e: Array = [ids.find("E15"), ids.find("E13")]
	var pv: Array = al.map(func(a: Dictionary) -> PackedVector2Array: return RouteRail.flat_pts(a["pts"]))
	var c: PackedVector2Array = pv[e[0]] if e.min() >= 0 else PackedVector2Array([Vector2.ZERO])
	var s: Vector2 = Vector2(3045, 1398)
	var f: Vector2 = Array(pv[e[1]] if e.min() >= 0 else c).reduce(func(m: Vector2, q: Vector2) -> Vector2:
		return q if q.distance_to(s) < m.distance_to(s) else m, Vector2(INF, INF))
	var j: Vector2 = c[c.size() - 1]
	var ok: bool = c.size() > 1 and al[e[0]].get("join", {}).get("line", "") == "E13" and j.distance_to(f) <= 23.0
	TestFixtures.check(res, "E15 joins E13 within 23 px of the Kahfald foot, east of it, z <= 1402 for x 2948..3122",
		ok and j.x > 3045.0
		and Array(c).all(func(q: Vector2) -> bool: return q.y <= 1402.0 or q.x < 2948.0 or q.x > 3122.0),
		"J (%.1f,%.1f) %.1f px from the foot, %d samples" % [j.x, j.y, j.distance_to(f), c.size()])
	var spurs: Array = (d["rj"]["lines"] as Array).filter(func(l: Dictionary) -> bool: return bool(l.get("spur", 0)))
	var bad: int = 0
	for line: Dictionary in spurs:
		var li: int = ids.find(str(line["id"]))
		var jn: Dictionary = (al[li] as Dictionary).get("join", {}) if li >= 0 else {}
		var ti: int = ids.find(str(jn.get("line", "")))
		c = pv[li] if ti >= 0 else PackedVector2Array([Vector2.ZERO])
		var n: int = c.size()
		var ji: int = int(jn.get("i", 0)) if ti >= 0 else 0
		var good: bool = ti >= 0 and c[n - 1].distance_to(pv[ti][ji]) < 1e-3 and (n - 1) / c[0].distance_to(c[n - 1]) < 1.3
		var stops: Array = (d["lines"] as Dictionary)["lines"][li]["stops"] if good else []
		good = good and RailSpur.radius(c).x >= RailSpur.R_MIN and absf(float(_lines(d)[li]["y"][n - 1])
			- float(_lines(d)[ti]["y"][ji])) <= 0.5 and stops.size() == 1 and int(stops[0]) == 0
		for k: int in (al.size() if good else 0):
			for i: int in n - 1:
				for m: int in ((pv[k] as PackedVector2Array).size() if k != li and not al[k].has("junction") else 0):
					good = good and ((k == ti and absi(m - ji) <= RailSpur.MERGE_PX) or pv[k][m].distance_to(c[i]) >= RailSpur.CLEAR_PX)
		bad += int(not good)
	TestFixtures.check(res,
		"every spur ends on trunk sample join.i, len / chord < 1.3, rmin >= 30, clear of other lines, y matched,"
		+ " stops [0]", not spurs.is_empty() and bad == 0, "%d spurs, %d bad" % [spurs.size(), bad])

#Truss seam, truss-only chunks: one-run pin 1144 = E05 280 + E09 352 + E11 176 + E12 144 + E14 192;
#a multi-run span carries every run nation as a surface with vertices.
static func truss_seam_nations(res: Dictionary, d: Dictionary) -> void:
	var prof: Array = _lines(d)
	var one: int = 0
	var multi: int = 0
	var bad: int = 0
	for sp: Dictionary in (d["bridges"] as Dictionary)["spans"]:
		var runs: Array = sp.get("nations", [])
		if not str(sp["line"]).begins_with("E") or runs.is_empty():
			continue
		var c: Vector2i = PixelKitTruss.owner_chunk(sp, prof[int(sp["index"])])
		var mesh: ArrayMesh = PixelKitRail.build_chunk(c, prof, [], [sp])
		var got: Dictionary = {}
		for s: int in mesh.get_surface_count():
			got[int((mesh.surface_get_arrays(s)[Mesh.ARRAY_CUSTOM0] as PackedByteArray)[0])] = mesh.surface_get_array_len(s)
		if runs.size() == 1:
			one += int(got.get(int(runs[0]["nation"]), 0))
			bad += int(got.size() != 1)
		multi += int(runs.size() > 1)
		for r: Dictionary in runs:
			bad += int(int(got.get(int(r["nation"]), 0)) <= 0)
	TestFixtures.check(res, "truss seam: multi-run spans carry every run nation as a surface with vertices; one-run spans"
		+ " 1144 vertices", multi > 0 and bad == 0 and one == 1144,
		"%d multi-run, %d bad, one-run vertices %d" % [multi, bad, one])

#Junctions: N pin 11, no skips.
#rail_junctions.json curves equal the entries.
static func junction_curves(res: Dictionary, d: Dictionary) -> void:
	var al: Array = d["aligned"]
	var js: Array = al.filter(func(a: Dictionary) -> bool: return a.has("junction"))
	var cv: Array = (d["junctions"] as Dictionary).get("curves", []) if d.get("junctions") is Dictionary else []
	var bad: Array = [[], []]
	for k: int in js.size():
		var j: Dictionary = js[k]
		var c: PackedVector2Array = RouteRail.flat_pts(j["pts"])
		var t: Array = RailJunction.trunks(al).filter(func(l: Dictionary) -> bool: return l["id"] in [j["from"], j["to"]])
		var e: Array = t.map(func(l: Dictionary) -> PackedVector2Array: return RouteRail.flat_pts(l["pts"]))
		var ok: bool = c.size() > 8 and t.size() == 2
		ok = ok and t.all(func(l: Dictionary) -> bool: return j["node"] in [l["from"], l["to"]])
		ok = ok and c[0].distance_to(e[0][int(j["ia"])]) <= 0.01 and c[c.size() - 1].distance_to(e[1][int(j["ib"])]) <= 0.01
		ok = ok and RailSpur.radius(c).x >= 22.0 and float(j["defl"]) >= 30.0 and float(j["defl"]) <= 100.0
		for i: int in c.size():
			ok = ok and (i == 0 or absf(c[i].distance_to(c[i - 1]) - 1.0) <= 0.05) and (d["stations"]["stations"] as Array).all(
				func(s: Dictionary) -> bool: return _rect_dist(c[i].x, c[i].y, s["rect"]) >= 3.0)
		var cu: Dictionary = cv[k] if k < cv.size() else {"node_pt": [INF, INF]}
		var q: Vector2 = Vector2(float(cu["node_pt"][0]), float(cu["node_pt"][1]))
		var same: bool = cu.get("id") == j["id"] and cu.get("pts") == j["pts"] and t.size() == 2 and e.all(
			func(p: PackedVector2Array) -> bool: return minf(p[0].distance_to(q), p[p.size() - 1].distance_to(q)) <= 0.01)
		(bad[0] as Array).append_array([] if ok else [j["id"]])
		(bad[1] as Array).append_array([] if same else [j["id"]])
	TestFixtures.check(res,
		"11 junction curves: ends on trunk samples ia/ib, rmin >= 22, defl 30..100, step 1 +-0.05, 3 px off rects",
		js.size() == 11 and (bad[0] as Array).is_empty(), "%d curves, bad %s" % [js.size(), str(bad[0])])
	TestFixtures.check(res, "rail_junctions.json curves equal the junction entries, node_pt on both trunk end samples",
		cv.size() == js.size() and (bad[1] as Array).is_empty(), "%d curves, bad %s" % [cv.size(), str(bad[1])])
