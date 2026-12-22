class_name MapStructureCases extends RefCounted
#Stone wall cases on the baked wall layers, and WallPath unit cases on small inputs.
const WALL_KEYS: Array[String] = ["wall_runs", "wall_placements", "wall_tower_placements", "fire_sources_walls", "wall_occ",
	"wall_meshes"]
const MASKS: Array[String] = ["block_level", "block_nation", "sea_frac", "river_mask", "trail_mask"]
const EPS: float = 1e-3
const FIRE_KEYS: Array = ["kind", "phase", "pos", "tower", "wall_id"]

static func run_all(res: Dictionary, d: Dictionary) -> void:
	_resample_ends(res)
	_flag_spread(res)
	_tower_samples(res)
	_walkway_index(res)
	_gate_span_unit(res)
	_gate_type_unit(res)
	var ready: bool = MapStructureTests.need(res, d, WALL_KEYS)
	ready = MapStructureTests.need(res, d, MASKS) and ready
	if not ready or not (d["mw"] is Dictionary):
		return
	for f: Callable in [_runs_match_walls, _piece_counts_and_kits, _ground_and_top, _culverts_and_grates,
			_towers_match_trace, _run_nations, _doors_and_trail_bands, _brazier_fires, _note_overlaps]:
		f.call(res, d)
	if MapStructureTests.need(res, d, ["wall_gates"]):
		for f: Callable in [_gate_rows, _gate_points, _gate_flags, _gate_pieces, _gate_corridors, _gate_walks]:
			f.call(res, d)
		if MapStructureTests.need(res, d, ["props/structures/index"]):
			for f: Callable in [_leaf_rows, _leaf_tags, _leaf_closed, _leaf_open]:
				f.call(res, d)
static func _ints(a: Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for v: Variant in a: out.append(int(v))
	return out
static func _by(rows: Array, key: String) -> Dictionary:
	var out: Dictionary = {}
	for r: Dictionary in rows: out[String(r[key])] = r
	return out
static func _count(rows: Array, kit: String, lifted: bool = false) -> int:
	return rows.filter(func(p: Dictionary) -> bool: return p["kit"] == kit and (not lifted or float(p["lift"]) > 0.0)).size()
static func _stone(d: Dictionary) -> Array:
	return ((d["mw"] as Dictionary).get("walls", []) as Array).filter(
		func(w: Variant) -> bool: return w is Dictionary and String((w as Dictionary).get("style", "")) == "stone")
static func _traced(d: Dictionary) -> Dictionary:
	if not d.has("traced"):
		var out: Dictionary = {}
		var lvl: PackedByteArray = MapStructureTests.bytes(d, "block_level")
		for w: Dictionary in _stone(d):
			var t: Dictionary = WallPath.trace(w, lvl, MapStructureTests.bytes(d, "sea_frac"),
				MapStructureTests.bytes(d, "river_mask"))
			out[String(t["id"])] = t
		d["traced"] = out
	return d["traced"]
static func _xs(p: PackedFloat32Array, want: Array) -> bool:
	var ok: bool = p.size() == 2 * want.size()
	for i: int in mini(want.size(), p.size() >> 1):
		ok = ok and TestFixtures.near(p[2 * i], float(want[i]), 1e-4) and TestFixtures.near(p[2 * i + 1], 0.0, 1e-4)
	return ok
static func _resample_ends(res: Dictionary) -> void:
	var a: PackedFloat32Array = WallPath.resample(PackedFloat32Array([0, 0, 10, 0]), 2.4)
	var b: PackedFloat32Array = WallPath.resample(PackedFloat32Array([0, 0, 9.8, 0]), 2.4)
	TestFixtures.check(res, "resample appends a 0.4 px end and replaces a 0.2 px end",
		_xs(a, [0, 2.4, 4.8, 7.2, 9.6, 10]) and _xs(b, [0, 2.4, 4.8, 7.2, 9.8]), "%s %s" % [a, b])
static func _flag_spread(res: Dictionary) -> void:
	var f: PackedByteArray = WallPath.flags(PackedByteArray([0, 3, 0, 0, 1]))
	TestFixtures.check(res, "flags: wet bits 1,1,1,0,1 and the river bit spread one sample 1,1,1,0,0",
		Array(f) == [3, 3, 3, 0, 1], str(f))
static func _tower_samples(res: Dictionary) -> void:
	var raw: PackedByteArray = PackedByteArray()
	raw.resize(40)
	var t: PackedInt32Array = WallPath.towers(raw)
	raw[18] = 3
	var t2: PackedInt32Array = WallPath.towers(raw)
	var near: bool = t2.is_empty() or t2[0] != 0 or Array(t2).any(func(v: int) -> bool: return v >= 15 and v <= 21)
	TestFixtures.check(res, "towers on 40 dry samples are 0, 20, 39; a river bit at 18 clears 15..21",
		Array(t) == [0, 20, 39] and not near,
		"%s %s" % [t, t2])
static func _walkway_index(res: Dictionary) -> void:
	var flg: PackedByteArray = PackedByteArray([0, 0, 0, 0, 0])
	var w: float = WallPath.walkway(PackedFloat32Array([10, 20, 30, 40, 50]), flg)
	TestFixtures.check(res, "walkway of 5 dry samples is index floor(4 x 0.7) = 2", TestFixtures.near(w, 30.0, 1e-4),
		str(w))
static func _gate_span_unit(res: Dictionary) -> void:
	var sea: PackedByteArray = PackedByteArray()
	sea.resize(SettlementGrid.RW * SettlementGrid.RH)
	var river: PackedByteArray = sea.duplicate()
	river[WallPath.cell(12.0, 100.0)] = 1
	var w: Dictionary = {"id": "t", "pts": [[0, 100], [60, 100]],
		"gates": [{"id": "wall_gate_t", "pt": [36.5, 100.5], "span": 3, "nation": "T"}]}
	var t: Dictionary = WallPath.trace(w, sea, sea, river)
	var pts: PackedFloat32Array = t["pts"]
	var base: PackedByteArray = WallPath.flags(WallPath.band_raw(pts, sea, river))
	var got: PackedByteArray = t["flags"]
	var ok: bool = got.size() == base.size() and Array(base).any(func(f: int) -> bool: return f != 0)
	for i: int in mini(got.size(), base.size()):
		ok = ok and (got[i] & 3) == base[i] and ((got[i] & 4) != 0) == (i >= 14 and i <= 16)
	TestFixtures.check(res, "a gate entry sets flag 4 on samples 14..16 only and keeps bits 1 and 2 of flags()", ok,
		"%s vs %s" % [got, base])
static func _gate_type_unit(res: Dictionary) -> void:
	var sea: PackedByteArray = PackedByteArray()
	sea.resize(SettlementGrid.RW * SettlementGrid.RH)
	var cases: Array = [["span", 2.5, "span 2.5 is not a whole number"], ["span", "3", "span 3 is not a whole number"],
		["span", [3], "span [3] is not a whole number"], ["pt", "x", "pt x is not two numbers"],
		["pt", [36.5], "pt [36.5] is not two numbers"], ["pt", ["a", 100.5], "pt [\"a\", 100.5] is not two numbers"]]
	for c: Array in cases:
		var e: Dictionary = {"id": "wall_gate_t", "pt": [36.5, 100.5], "span": 3, "nation": "T"}
		e[c[0]] = c[1]
		var w: Dictionary = {"id": "t", "pts": [[0, 100], [60, 100]], "gates": [e]}
		var wr: Dictionary = WallPath.trace(w, sea, sea, sea)
		var rows: Array[Dictionary] = WallPath.gate_spans(w, wr["pts"])
		var ctx: MapBakeContext = MapBakeContext.new()
		var ok: bool = BakeWalls.new()._gates(ctx, w, wr, WallPath.band_cells(wr["pts"]), [])
		var want: String = "FAIL BakeWalls: t gate wall_gate_t %s" % c[2]
		var got: String = ctx.lines[-1] if not ctx.lines.is_empty() else ""
		var flagged: bool = Array(wr["flags"] as PackedByteArray).any(func(f: int) -> bool: return (f & 4) != 0)
		TestFixtures.check(res, "a gate %s of %s fails the bake with a gate message and flags no sample" % [c[0], str(c[1])],
			not ok and ctx.failed and got == want and rows.size() == 1 and String(rows[0]["bad"]) == c[2] and not flagged,
			"%s; %s" % [got, rows])
static func _gate_points(res: Dictionary, d: Dictionary) -> void:
	var src: Dictionary = {}
	for w: Dictionary in _stone(d):
		for e: Variant in w.get("gates", []):
			if e is Dictionary:
				src[String((e as Dictionary).get("id", ""))] = e
	var traced: Dictionary = _traced(d)
	var bad: Array[String] = []
	var walls: Array[String] = []
	for g: Dictionary in _gates(d):
		var e: Dictionary = src.get(String(g["id"]), {})
		var pa: Array = e.get("pt", []) if e.get("pt", []) is Array else []
		var t: Dictionary = traced.get(String(g["wall"]), {})
		if pa.size() != 2 or t.is_empty() or not g.has("centre"):
			bad.append("%s has no authored pt, traced run or centre" % g["id"])
			continue
		walls.append(String(g["wall"]))
		var pts: PackedFloat32Array = t["pts"]
		var at: Vector2 = Vector2(float(pa[0]), float(pa[1]))
		var near: int = 0
		for i: int in pts.size() >> 1:
			if Vector2(pts[2 * i], pts[2 * i + 1]).distance_squared_to(at) < Vector2(pts[2 * near], pts[2 * near + 1]) \
					.distance_squared_to(at):
				near = i
		if g["pt"] != [float(pa[0]), float(pa[1])]:
			bad.append("%s pt %s authored %s" % [g["id"], g["pt"], pa])
		if int(g["centre"]) != near or (int(g["first"]) + int(g["last"])) >> 1 != near:
			bad.append("%s centre %d nearest %d" % [g["id"], int(g["centre"]), near])
	walls.sort()
	TestFixtures.check(res, "each gate row stores the authored pt exactly and a centre that is the sample nearest it",
		walls == ["gw_buern", "gw_miliim"] and bad.is_empty(), "%s; %s" % [walls, TestFixtures.detail(bad, walls.size(), "gates")])
static func _runs_match_walls(res: Dictionary, d: Dictionary) -> void:
	var want: Array = _stone(d).map(func(w: Dictionary) -> String: return String(w.get("id", "")))
	var got: Array = (d["runs"] as Array).map(func(r: Dictionary) -> String: return String(r["id"]))
	var bad: Array[String] = []
	for r: Dictionary in d["runs"]:
		var id: String = String(r["id"])
		var n: int = (r["pts"] as Array).size() >> 1
		for k: String in ["gy", "top", "hU", "flags"]:
			if (r[k] as Array).size() != n:
				bad.append("%s %s size" % [id, k])
		if (r["nrm"] as Array).size() != 2 * n:
			bad.append(id + " nrm size")
		var pts: PackedFloat32Array = PackedFloat32Array(r["pts"])
		for i: int in range(1, n):
			var gap: float = Vector2(pts[2 * i - 2], pts[2 * i - 1]).distance_to(Vector2(pts[2 * i], pts[2 * i + 1]))
			if gap > WallPath.STEP + EPS + (WallPath.SNAP if i == n - 1 else 0.0):
				bad.append("%s gap %.3f at %d" % [id, gap, i])
	TestFixtures.check(res, "runs are the stone walls in order; arrays sized; samples 2.4 px apart",
		want == got and bad.is_empty()
		and not want.is_empty(), "%s vs %s; %s" % [want, got, TestFixtures.detail(bad, got.size(), "runs")])
static func _piece_counts_and_kits(res: Dictionary, d: Dictionary) -> void:
	var kits: PackedStringArray = PixelKitWalls.ids()
	var bad: Array[String] = []
	var lim: Vector2 = Vector2(SettlementGrid.RW * 2.0, SettlementGrid.RH * 2.0)
	for grp: Array in [[d["pieces"], false], [d["towers"], true]]:
		for p: Dictionary in grp[0]:
			var kit: String = String(p["kit"])
			if not kits.has(kit) or BakeWalls.TOWER_KITS.has(kit) != grp[1]:
				bad.append("kit " + kit)
			if float(p["x"]) < 0.0 or float(p["x"]) > lim.x or float(p["z"]) < 0.0 or float(p["z"]) > lim.y:
				bad.append("off map %s" % p["wall"])
	TestFixtures.check(res, "counts match, kits known and split flat/tall, pieces on the map, fires is an Array",
		int(d["pcount"]) == (d["pieces"] as Array).size() and int(d["tcount"]) == (d["towers"] as Array).size()
		and bool(d["fires_ok"]) and bad.is_empty(), TestFixtures.detail(bad, (d["pieces"] as Array).size(), "pieces"))
static func _ground_and_top(res: Dictionary, d: Dictionary) -> void:
	var by: Dictionary = _by(d["runs"], "id")
	var traced_rows: Dictionary = _traced(d)
	var bad: Array[String] = []
	for r: Dictionary in d["runs"]:
		var t: Dictionary = traced_rows.get(String(r["id"]), {})
		var gy: PackedFloat32Array = PackedFloat32Array(r["gy"])
		if t.is_empty() or not TestFixtures.near(float(r["lvl"]), float(t["lvl"]), EPS) \
				or gy.size() != (t["gy"] as PackedFloat32Array).size():
			bad.append(String(r["id"]) + " differs from WallPath.trace")
			continue
		for i: int in gy.size():
			var top: float = maxf(float(r["lvl"]) + WallPath.HEIGHT, gy[i] + WallPath.WALK_MIN)
			if not TestFixtures.near(gy[i], (t["gy"] as PackedFloat32Array)[i], EPS) \
					or not TestFixtures.near(float(r["top"][i]), top, EPS):
				bad.append("%s ground or top %d" % [r["id"], i])
	for p: Dictionary in (d["pieces"] as Array) + (d["towers"] as Array):
		var r: Dictionary = by.get(String(p["wall"]), {})
		var s: int = int(p["s"])
		if r.is_empty() or not TestFixtures.near(float(p["y"]), float(r["gy"][s]), EPS):
			bad.append("y %s %d" % [p["wall"], s])
		elif p["kit"] == "gw_seg":
			var arch: bool = (int(r["flags"][s]) & 5) != 0
			var u: float = float(r["hU"][s])
			var fy: float = maxf(0.05, (u - WallMesh.ARCH) / WallMesh.SEG_H) if arch else u / WallMesh.SEG_H
			if not TestFixtures.near(float(p["fy"]), fy, EPS) \
					or not TestFixtures.near(float(p["lift"]), WallMesh.ARCH if arch else 0.0, EPS):
				bad.append("seg %s %d" % [p["wall"], s])
	TestFixtures.check(res, "piece y is run gy; gw_seg fy and lift follow hU and the arch of wet and gate samples; "
		+ "top is max(lvl + 44, gy + 16)",
		bad.is_empty(),
		TestFixtures.detail(bad, (d["pieces"] as Array).size(), "pieces"))
static func _culverts_and_grates(res: Dictionary, d: Dictionary) -> void:
	var arch: int = 0
	var riv: int = 0
	for r: Dictionary in d["runs"]:
		for f: Variant in r["flags"]:
			arch += int((int(f) & 5) != 0)
			riv += (int(f) >> 1) & 1
	var culv: int = _count(d["pieces"], "gw_seg", true)
	var grates: int = _count(d["pieces"], "gw_grate")
	TestFixtures.check(res, "wet and gate samples equal lifted gw_seg rows; gw_grate rows are 2 x river samples",
		culv == arch and grates == 2 * riv,
		"arch %d culverts %d riv %d grates %d" % [arch, culv, riv, grates])
static func _towers_match_trace(res: Dictionary, d: Dictionary) -> void:
	var traced_rows: Dictionary = _traced(d)
	var bad: Array[String] = []
	var n: int = 0
	for r: Dictionary in d["runs"]:
		var id: String = String(r["id"])
		var t: Dictionary = traced_rows.get(id, {})
		var tw: PackedInt32Array = _ints(r["towers"])
		n += tw.size()
		if t.is_empty() or tw != t["towers"] or _ints(r["flags"]) != _ints(Array(t["flags"])):
			bad.append(id + " towers or flags differ from WallPath.trace")
			continue
		var fb: PackedByteArray = t["flags"]
		for k: int in tw.size():
			if WallPath.riv_near(fb, tw[k], WallPath.RIV_GAP_TOWER):
				bad.append("%s tower %d near a river" % [id, tw[k]])
			if k == 0:
				continue
			var between: bool = false
			for i: int in range(tw[k - 1], tw[k] + 1):
				between = between or (fb[i] & 2) != 0
			if tw[k] - tw[k - 1] != 20 and not between and tw[k] != fb.size() - 1:
				bad.append("%s towers %d,%d gap" % [id, tw[k - 1], tw[k]])
	TestFixtures.check(res, "towers equal WallPath.towers on the baked masks; 20 apart; none within 3 of a river bit",
		bad.is_empty() and n > 0, TestFixtures.detail(bad, n, "towers"))
static func _run_nations(res: Dictionary, d: Dictionary) -> void:
	var by: Dictionary = _by(d["runs"], "id")
	var mw: Dictionary = _by(_stone(d), "id")
	var nat: PackedByteArray = MapStructureTests.bytes(d, "block_nation")
	var bad: Array[String] = []
	for id: String in by:
		var r: Dictionary = by[id]
		if mw.has(id) and int(r["nation"]) != BakeWalls.nation_of(mw[id], d["nations"], nat):
			bad.append(id + " nation")
		if bool(r["no_lift"]) != (id in ["gw_miliim", "gw_buern"]) or (bool(r["no_lift"]) and int(r["nation"]) != 0):
			bad.append(id + " no_lift or nation 0")
	for m: Dictionary in d["wall_meshes"]:
		if not by.has(String(m["wall_id"])) or int(m["nation"]) != int((by[String(m["wall_id"])] as Dictionary)["nation"]):
			bad.append("mesh row " + String(m["key"]))
	TestFixtures.check(res,
		"run nation follows nation_of; no_lift only on gw_miliim and gw_buern (nation 0); mesh rows carry it",
		bad.is_empty() and by.has("gw_miliim") and by.has("gw_buern"), TestFixtures.detail(bad, by.size(), "runs"))
static func _doors_and_trail_bands(res: Dictionary, d: Dictionary) -> void:
	var by: Dictionary = _by(d["runs"], "id")
	var tw_at: Dictionary = {}
	var doors: Dictionary = {}
	var bad: Array[String] = []
	for p: Dictionary in d["towers"]:
		if p["kit"] == "gw_tower":
			tw_at["%s/%d" % [p["wall"], int(p["tower"])]] = p
	for p: Dictionary in d["towers"]:
		if p["kit"] != "gw_door":
			continue
		doors[p["wall"]] = int(doors.get(p["wall"], 0)) + 1
		var t: Dictionary = tw_at.get("%s/%d" % [p["wall"], int(p["tower"])], {})
		var dz: float = WallMesh.DOOR_S if String((by[p["wall"]] as Dictionary)["out"]) == "n" else -WallMesh.DOOR_N
		if t.is_empty() or not TestFixtures.near(float(p["x"]), float(t["x"]), EPS) \
				or not TestFixtures.near(float(p["z"]) - float(t["z"]), dz, EPS):
			bad.append("door offset %s" % p["wall"])
	var trail: PackedByteArray = MapStructureTests.bytes(d, "trail_mask")
	var hits: int = 0
	for r: Dictionary in d["runs"]:
		var out_ns: bool = ["n", "s"].has(String(r["out"]))
		if int(doors.get(r["id"], 0)) != ((r["towers"] as Array).size() if bool(r["doors"]) and out_ns else 0):
			bad.append("door count " + String(r["id"]))
		for j: int in WallPath.band_cells(PackedFloat32Array(r["pts"])):
			hits += int(trail[j] != 0)
	TestFixtures.check(res, "doors only at towers of n or s walls with doors, offset +7.7 or -8.5; no trail cell in a band",
		bad.is_empty() and hits == 0, "%d trail cells; %s" % [hits, TestFixtures.detail(bad, by.size(), "runs")])
static func _brazier_fires(res: Dictionary, d: Dictionary) -> void:
	var fires: Array = d["fires"]
	var braz: Array = (d["towers"] as Array).filter(func(p: Dictionary) -> bool: return p["kit"] == "gw_brazier")
	var ntw: int = _count(d["towers"], "gw_tower")
	var wi: Dictionary = {}
	for i: int in (d["runs"] as Array).size():
		wi[String((d["runs"][i] as Dictionary)["id"])] = i
	var bad: Array[String] = []
	for k: int in mini(fires.size(), braz.size()):
		var f: Dictionary = fires[k]
		var b: Dictionary = braz[k]
		var ks: Array = f.keys()
		ks.sort()
		var pos: Array = f["pos"]
		var y: float = float(b["y"]) + (float(b["lift"]) + WallMesh.FLAME_UP) * WallMesh.KY
		if ks != FIRE_KEYS or f["kind"] != "BRAZIER" or f["wall_id"] != b["wall"] or int(f["tower"]) != int(b["tower"]):
			bad.append("row %d keys, kind or ids" % k)
		elif pos.size() != 3 or not TestFixtures.near(float(pos[1]), y, EPS) \
				or not TestFixtures.near(float(pos[0]), float(b["x"]), EPS) \
				or not TestFixtures.near(float(pos[2]), float(b["z"]), EPS) \
				or not TestFixtures.near(float(f["phase"]), MapRng.hh(int(wi.get(f["wall_id"], -1)), int(f["tower"])), 1e-9):
			bad.append("row %d pos or phase" % k)
	TestFixtures.check(res,
		"one BRAZIER fire row per brazier and tower, phase MapRng.hh, y = brazier y + (lift + 3.2) x 1.6",
		fires.size() == braz.size() and braz.size() == ntw and ntw > 0 and bad.is_empty(),
		"%d fires %d braziers %d towers; %s" % [fires.size(), braz.size(), ntw, TestFixtures.detail(bad, fires.size(), "rows")])
static func _note_overlaps(res: Dictionary, d: Dictionary) -> void:
	if not MapStructureTests.need(res, d, ["place_trail", "place_settlement", "place_fort", "bridge_occ"]):
		return
	var occ: PackedByteArray = d["wall_occ"]
	var n: int = 0
	for key: String in ["place_trail", "place_settlement", "place_fort"]:
		var ps: MapPlacementSet = (d["ctx"] as MapBakeContext).get_value(key) as MapPlacementSet
		for i: int in (ps.count() if ps != null else 0):
			var p: Vector3 = ps.pos(i)
			n += int(occ[WallPath.cell(p.x, p.z)] != 0)
	var deck: PackedByteArray = MapStructureTests.bytes(d, "bridge_occ")
	for j: int in MapStructureTests.nonzero(d, "wall_occ"):
		n += int(j < deck.size() and deck[j] == 1)
	print("NOTE structures | props under walls %d" % n)
	var all: Array = (d["pieces"] as Array) + (d["towers"] as Array)
	print("NOTE structures | towers %d culverts %d grates %d segments %d" % [_count(all, "gw_tower"),
		_count(all, "gw_seg", true), _count(all, "gw_grate"), _count(all, "gw_seg")])
static func _gates(d: Dictionary) -> Array:
	if not d.has("gates"):
		var doc: Variant = (d["ctx"] as MapBakeContext).get_value("wall_gates")
		var v: Variant = (doc as Dictionary).get("gates", []) if doc is Dictionary else []
		d["gates"] = (v as Array) if v is Array else []
		d["gcount"] = int((doc as Dictionary).get("count", -1)) if doc is Dictionary else -1
	return d["gates"]
static func _bytes(a: Array) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	for v: Variant in a: out.append(int(v))
	return out
static func _gate_rows(res: Dictionary, d: Dictionary) -> void:
	var rows: Array = _gates(d)
	var src: Array = []
	for w: Dictionary in _stone(d):
		for e: Variant in w.get("gates", []):
			src.append([String(w.get("id", "")), e])
	var places: Array[String] = CampaignTypeDefs.permit_places()
	var bad: Array[String] = []
	for k: int in mini(rows.size(), src.size()):
		var r: Dictionary = rows[k]
		var e: Dictionary = src[k][1] if src[k][1] is Dictionary else {}
		if int(r["number"]) != k + 1 or r["id"] != e.get("id") or r["nation"] != e.get("nation") or r["wall"] != src[k][0]:
			bad.append("row %d number, id, wall or nation" % k)
		if not places.has(String(r["nation"])):
			bad.append("%s nation %s sells no permit" % [r["id"], r["nation"]])
	TestFixtures.check(res, "one gate row per authored gate, numbered 1..N in file order; ids and nations match the source",
		rows.size() == src.size() and int(d["gcount"]) == rows.size() and not rows.is_empty() and bad.is_empty(),
		"%d rows %d authored count %d; %s" % [rows.size(), src.size(), int(d["gcount"]),
			TestFixtures.detail(bad, rows.size(), "rows")])
static func _gate_flags(res: Dictionary, d: Dictionary) -> void:
	var want: Dictionary = {"gw_buern": [147, 148, 149], "gw_miliim": [169, 170, 171]}
	var centre: Dictionary = {"wall_gate_buern": 148, "wall_gate_miliim": 170}
	var bad: Array[String] = []
	var n: int = 0
	var flagged: Dictionary = {}
	for r: Dictionary in d["runs"]:
		var fb: PackedByteArray = _bytes(r["flags"])
		var got: Array = []
		for i: int in fb.size():
			if (fb[i] & 4) == 0:
				continue
			got.append(i)
			if (fb[i] & 3) != 0 or WallPath.riv_near(fb, i, WallPath.RIV_GAP_TOWER) or _ints(r["towers"]).has(i):
				bad.append("%s %d wet, near a river or a tower" % [r["id"], i])
		n += got.size()
		flagged[String(r["id"])] = got
		if got != want.get(String(r["id"]), []):
			bad.append("%s flagged %s" % [r["id"], got])
	for g: Dictionary in _gates(d):
		var got: Array = flagged.get(String(g["wall"]), [])
		var span: Array = range(int(g["first"]), int(g["last"]) + 1)
		if got.filter(func(i: int) -> bool: return i >= int(g["first"]) - 1 and i <= int(g["last"]) + 1) != span \
				or (int(g["first"]) + int(g["last"])) >> 1 != int(centre.get(String(g["id"]), -1)):
			bad.append("%s first %d last %d" % [g["id"], int(g["first"]), int(g["last"])])
	TestFixtures.check(res, "six samples carry flag 4: gw_buern 147..149, gw_miliim 169..171; none wet, river near or tower",
		n == 6 and bad.is_empty(), "%d flagged; %s" % [n, TestFixtures.detail(bad, n, "samples")])
static func _gate_pieces(res: Dictionary, d: Dictionary) -> void:
	var by: Dictionary = _by(d["runs"], "id")
	var bad: Array[String] = []
	var segs: int = 0
	var want: int = 0
	for g: Dictionary in _gates(d):
		var r: Dictionary = by.get(String(g["wall"]), {})
		want += int(g["last"]) - int(g["first"]) + 1
		for p: Dictionary in d["pieces"]:
			var s: int = int(p["s"])
			if p["wall"] != g["wall"] or s < int(g["first"]) or s > int(g["last"]) or r.is_empty():
				continue
			if p["kit"] == "gw_butt":
				bad.append("%s butt at %d" % [g["id"], s])
			elif p["kit"] == "gw_seg":
				segs += 1
				var fy: float = maxf(0.05, (float(r["hU"][s]) - WallMesh.ARCH) / WallMesh.SEG_H)
				if not TestFixtures.near(float(p["lift"]), WallMesh.ARCH, EPS) or not TestFixtures.near(float(p["fy"]), fy, EPS):
					bad.append("%s seg %d" % [g["id"], s])
	TestFixtures.check(res, "gate span gw_seg rows lift by ARCH with the arch fy; no gw_butt in a span; placement count",
		segs == want and want > 0 and bad.is_empty() and int(d["pcount"]) == (d["pieces"] as Array).size(),
		"%d segs of %d; %s" % [segs, want, TestFixtures.detail(bad, want, "samples")])
static func _gate_corridors(res: Dictionary, d: Dictionary) -> void:
	var occ: PackedByteArray = d["wall_occ"]
	var trail: PackedByteArray = MapStructureTests.bytes(d, "trail_mask")
	var bad: Array[String] = []
	var counts: Array[String] = []
	for g: Dictionary in _gates(d):
		var cells: Array = g["cells"]
		var last: int = -1
		counts.append("%s %d" % [g["id"], cells.size()])
		if cells.size() < 27 or cells.size() > 31:
			bad.append("%s %d cells" % [g["id"], cells.size()])
		for c: Array in cells:
			var j: int = int(c[1]) * SettlementGrid.RW + int(c[0])
			if j <= last or j >= occ.size() or occ[j] != BakeWalls.OCC_WALL or trail[j] != 0:
				bad.append("%s cell %d,%d" % [g["id"], int(c[0]), int(c[1])])
			last = j
	TestFixtures.check(res, "gate corridors: 27 to 31 cells, sorted by z then x, each wall_occ 3 and no trail cell",
		bad.is_empty() and not counts.is_empty(), "%s; %s" % [counts, TestFixtures.detail(bad, counts.size(), "gates")])
static func _walk_block(ground: WalkGround, q: Vector2) -> Vector2i:
	var c: Vector2i = Vector2i(floori(q.x + 0.5) >> 1, floori(q.y + 0.5) >> 1)
	var best: Vector2i = Vector2i(-1, -1)
	for r: int in 9:
		for dz: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				var b: Vector2i = c + Vector2i(dx, dz)
				var far: bool = best.x >= 0 and Vector2(b - c).length() >= Vector2(best - c).length()
				if b.x >= 0 and b.y >= 0 and b.x < ground.w and b.y < ground.h and not far and ground.walkable(b.y * ground.w + b.x):
					best = b
		if best.x >= 0:
			return best
	return best
static func _gate_walks(res: Dictionary, d: Dictionary) -> void:
	var ground: WalkGround = WalkGround.from_map()
	var bad: Array[String] = []
	var n: int = 0
	for g: Dictionary in (_gates(d) if ground != null else []):
		var corridor: Dictionary = {}
		for c: Array in g["cells"]:
			corridor[int(c[1]) * ground.w + int(c[0])] = true
		ground.gate_hook = func(j: int) -> bool: return corridor.has(j)
		var at: Vector2 = Vector2(float(g["pt"][0]), float(g["pt"][1]))
		var nv: Vector2 = Vector2(float(g["normal"][0]), float(g["normal"][1]))
		var a: Vector2i = _walk_block(ground, at + nv * 12.0)
		var b: Vector2i = _walk_block(ground, at - nv * 12.0)
		var r: Dictionary = ground.search().find(a, b)
		var through: bool = false
		for q: Vector2 in r["pts"]:
			through = through or corridor.has(floori(q.y / MapConst.BLOCK_PX) * ground.w + floori(q.x / MapConst.BLOCK_PX))
		n += 1
		if not bool(r["ok"]) or not through:
			bad.append("%s ok %s through %s" % [g["id"], r["ok"], through])
	TestFixtures.check(res, "each gate corridor joins walkable ground 12 px out and 12 px in when its gate_hook opens it",
		ground != null and n > 0 and bad.is_empty(), TestFixtures.detail(bad, n, "gates"))
static func _leaf_meshes(d: Dictionary) -> Array:
	return (d["wall_meshes"] as Array).filter(
		func(m: Dictionary) -> bool: return int(m.get("kind", 0)) == MapGroupState.Kind.GATE)
#Merged structure vertices tagged with the gate kind: gate number -> PackedVector3Array; key -1 holds the vertices whose
#index is no gate number.
static func _leaf_verts(d: Dictionary) -> Dictionary:
	if d.has("leaf_verts"):
		return d["leaf_verts"]
	var nums: Dictionary = {}
	for g: Dictionary in _gates(d): nums[int(g["number"])] = true
	var out: Dictionary = {-1: PackedVector3Array()}
	var idx: MapChunkIndex = (d["ctx"] as MapBakeContext).get_value("props/structures/index") as MapChunkIndex
	for p: String in (idx.paths if idx != null else PackedStringArray()):
		var mesh: ArrayMesh = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
		for s: int in (mesh.get_surface_count() if mesh != null else 0):
			var a: Array = mesh.surface_get_arrays(s)
			var c0: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for v: int in vs.size():
				if c0[4 * v + 1] != MapGroupState.Kind.GATE:
					continue
				var k: int = int(c0[4 * v + 2]) if nums.has(int(c0[4 * v + 2])) else -1
				var got: PackedVector3Array = out.get(k, PackedVector3Array())
				got.append(vs[v])
				out[k] = got
	d["leaf_verts"] = out
	return out
static func _leaf_ground(d: Dictionary, g: Dictionary) -> float:
	var r: Dictionary = _by(d["runs"], "id").get(String(g["wall"]), {})
	return float(r["gy"][int(g["centre"])]) if not r.is_empty() else INF
static func _include_const(name: String) -> float:
	var text: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_common.gdshaderinc")
	var re: RegEx = RegEx.create_from_string("const (?:float|int) %s = ([0-9.]+);" % name)
	var m: RegExMatch = re.search(text)
	return float(m.get_string(1)) if m != null else NAN
static func _leaf_rows(res: Dictionary, d: Dictionary) -> void:
	var rows: Array = _leaf_meshes(d)
	var by: Dictionary = {}
	for g: Dictionary in _gates(d): by[int(g["number"])] = g
	var bad: Array[String] = []
	var nums: Array = []
	for m: Dictionary in rows:
		var g: Dictionary = by.get(int(m.get("group", 0)), {})
		nums.append(int(m.get("group", 0)))
		if g.is_empty() or String(m["wall_id"]) != String(g["wall"]) or not String(m["key"]).ends_with("/" + String(g["id"])) \
				or not ((d["ctx"] as MapBakeContext).get_value(String(m["key"])) is ArrayMesh):
			bad.append("leaf row %s group %d" % [m["key"], int(m.get("group", 0))])
	nums.sort()
	TestFixtures.check(res, "wall_meshes holds one gate leaf row per gate, its group the gate number 1..N, its mesh loads",
		not by.is_empty() and nums == range(1, by.size() + 1) and bad.is_empty(),
		"%s of %d gates; %s" % [nums, by.size(), TestFixtures.detail(bad, rows.size(), "rows")])
static func _leaf_tags(res: Dictionary, d: Dictionary) -> void:
	var lv: Dictionary = _leaf_verts(d)
	var bad: Array[String] = []
	var counts: Array[String] = []
	for g: Dictionary in _gates(d):
		var r: Dictionary = _by(d["runs"], "id").get(String(g["wall"]), {})
		var vs: PackedVector3Array = lv.get(int(g["number"]), PackedVector3Array())
		counts.append("%s %d" % [g["id"], vs.size()])
		if r.is_empty() or vs.is_empty():
			bad.append("%s has no leaf vertices" % g["id"])
			continue
		var i0: int = int(g["first"]) - 1
		var i1: int = int(g["last"]) + 1
		var a3: Vector3 = MapSpace.img_to_world(Vector2(float(r["pts"][2 * i0]), float(r["pts"][2 * i0 + 1])), 0.0)
		var b3: Vector3 = MapSpace.img_to_world(Vector2(float(r["pts"][2 * i1]), float(r["pts"][2 * i1 + 1])), 0.0)
		var a: Vector2 = Vector2(a3.x, a3.z)
		var u: Vector2 = (Vector2(b3.x, b3.z) - a).normalized()
		var span: float = Vector2(b3.x, b3.z).distance_to(a)
		for v: Vector3 in vs:
			var q: Vector2 = Vector2(v.x, v.z) - a
			if q.dot(u) < -EPS or q.dot(u) > span + EPS or absf(q.cross(u)) > WallMesh.SEG_BODY_W * PixelPrim.K * 0.5:
				bad.append("%s vertex %s outside its span" % [g["id"], v])
				break
	if not (lv[-1] as PackedVector3Array).is_empty():
		bad.append("%d gate kind vertices carry no gate number" % (lv[-1] as PackedVector3Array).size())
	TestFixtures.check(res, "gate kind structure vertices carry a gate number and lie in that gate's span; each gate has some",
		not counts.is_empty() and bad.is_empty(), "%s; %s" % [counts, TestFixtures.detail(bad, counts.size(), "gates")])
static func _leaf_closed(res: Dictionary, d: Dictionary) -> void:
	var lv: Dictionary = _leaf_verts(d)
	var h: float = _include_const("GATE_LEAF_H")
	var bad: Array[String] = []
	var n: int = 0
	for g: Dictionary in _gates(d):
		var vs: PackedVector3Array = lv.get(int(g["number"]), PackedVector3Array())
		var gy: float = _leaf_ground(d, g)
		if vs.is_empty():
			bad.append("%s no leaves" % g["id"])
			continue
		var lo: float = INF
		var hi: float = -INF
		for v: Vector3 in vs:
			lo = minf(lo, v.y)
			hi = maxf(hi, v.y)
		var arch: float = gy + WallMesh.ARCH * WallMesh.KY
		n += 1
		if hi > arch + EPS or not TestFixtures.near(lo, gy, EPS) or not TestFixtures.near(hi - lo, h, EPS):
			bad.append("%s bottom %.3f top %.3f height %.3f ground %.3f arch %.3f" % [g["id"], lo, hi, hi - lo, gy, arch])
	TestFixtures.check(res, "closed leaves stand on the span ground up to the arch top; their height is GATE_LEAF_H",
		n > 0 and bad.is_empty() and TestFixtures.near(h, WallMesh.LEAF_H * WallMesh.KY, EPS),
		"GATE_LEAF_H %s; %s" % [h, TestFixtures.detail(bad, n, "gates")])
#Drop per unit of lift in the gate branch of prop_lift: its multiplier times GATE_LEAF_H.
static func _include_drop() -> float:
	var text: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_common.gdshaderinc")
	var re: RegEx = RegEx.create_from_string("group_state\\(KIND_GATE, .*\\)\\.g \\* ([0-9.]+) \\* GATE_LEAF_H")
	var m: RegExMatch = re.search(text)
	return float(m.get_string(1)) * _include_const("GATE_LEAF_H") if m != null else NAN
static func _leaf_open(res: Dictionary, d: Dictionary) -> void:
	var lv: Dictionary = _leaf_verts(d)
	var drop: float = _include_drop()
	var kind: float = _include_const("KIND_GATE")
	var bad: Array[String] = []
	var n: int = 0
	for g: Dictionary in _gates(d):
		var vs: PackedVector3Array = lv.get(int(g["number"]), PackedVector3Array())
		var gy: float = _leaf_ground(d, g)
		n += 1
		for v: Vector3 in vs:
			if not (v.y - drop < gy):
				bad.append("%s vertex y %.3f ground %.3f" % [g["id"], v.y, gy])
				break
		if vs.is_empty():
			bad.append("%s no leaves" % g["id"])
	TestFixtures.check(res, "open gate (lift 1) drops every leaf vertex of the prop_lift gate branch under its ground",
		n > 0 and bad.is_empty() and int(kind) == MapGroupState.Kind.GATE,
		"kind %s drop %s; %s" % [kind, drop, TestFixtures.detail(bad, n, "gates")])
