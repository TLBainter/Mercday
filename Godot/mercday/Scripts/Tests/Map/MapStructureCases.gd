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
	var ready: bool = MapStructureTests.need(res, d, WALL_KEYS)
	ready = MapStructureTests.need(res, d, MASKS) and ready
	if not ready or not (d["mw"] is Dictionary):
		return
	for f: Callable in [_runs_match_walls, _piece_counts_and_kits, _ground_and_top, _culverts_and_grates,
			_towers_match_trace, _run_nations, _doors_and_trail_bands, _brazier_fires, _note_overlaps]:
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
	var tr: Dictionary = _traced(d)
	var bad: Array[String] = []
	for r: Dictionary in d["runs"]:
		var t: Dictionary = tr.get(String(r["id"]), {})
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
			var wet: bool = (int(r["flags"][s]) & 1) != 0
			var u: float = float(r["hU"][s])
			var fy: float = maxf(0.05, (u - WallMesh.ARCH) / WallMesh.SEG_H) if wet else u / WallMesh.SEG_H
			if not TestFixtures.near(float(p["fy"]), fy, EPS) \
					or not TestFixtures.near(float(p["lift"]), WallMesh.ARCH if wet else 0.0, EPS):
				bad.append("seg %s %d" % [p["wall"], s])
	TestFixtures.check(res, "piece y is run gy; gw_seg fy and lift follow hU; top is max(lvl + 44, gy + 16)",
		bad.is_empty(),
		TestFixtures.detail(bad, (d["pieces"] as Array).size(), "pieces"))
static func _culverts_and_grates(res: Dictionary, d: Dictionary) -> void:
	var wet: int = 0
	var riv: int = 0
	for r: Dictionary in d["runs"]:
		for f: Variant in r["flags"]:
			wet += int(f) & 1
			riv += (int(f) >> 1) & 1
	var culv: int = _count(d["pieces"], "gw_seg", true)
	var grates: int = _count(d["pieces"], "gw_grate")
	TestFixtures.check(res, "wet samples equal lifted gw_seg rows; gw_grate rows are 2 x river samples",
		culv == wet and grates == 2 * riv,
		"wet %d culverts %d riv %d grates %d" % [wet, culv, riv, grates])
static func _towers_match_trace(res: Dictionary, d: Dictionary) -> void:
	var tr: Dictionary = _traced(d)
	var bad: Array[String] = []
	var n: int = 0
	for r: Dictionary in d["runs"]:
		var id: String = String(r["id"])
		var t: Dictionary = tr.get(id, {})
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
