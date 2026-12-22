class_name MapSettlementTests extends RefCounted
#Settlement cases. Unit cases run on in-memory fixtures; cases that read Baked/ SKIP when a file is absent.
#Run: godot --headless --path . -- --map-settlement-tests
const ORACLE: String = "res://Scripts/Tests/Map/Fixtures/settlement_oracle.json"
const BAKED: String = MapData.BAKED_DIR
const SS_KEY: String = "src/settlement-sites.json"
const SR_KEY: String = "src/settlement-rules.json"
const LAYOUT_STEP: String = "res://addons/map_baker/steps/BakeSettlementLayout.gd"
const FW: int = 400
const FH: int = 300
const RW: int = SettlementGrid.RW
const SETTLE: int = MapGroupState.Kind.SETTLEMENT

static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var before: Dictionary = MapTestFixtures.baked_listing()
	var ctx: MapTestFixtures.MemoryCtx = MapTestFixtures.MemoryCtx.new()
	var ss: Dictionary = ctx.get_value(SS_KEY); var sr: Dictionary = ctx.get_value(SR_KEY)
	var orc: Dictionary = MapTestFixtures.json(ORACLE)
	var lay: Variant = MapTestFixtures.json(BAKED + "settle_layout.json")
	_site_oracle(res, ctx, orc)
	var g: SettlementGrid = _fixture(ss)
	_grid_cells_and_rects(res, g)
	_castles_and_footprints(res, ss)
	_grown_tier_scale(res, sr)
	_gen_cases(res, g, ss, sr)
	_station_and_infill(res, g, ss, sr)
	_layout_oracle(res, lay, orc)
	_placement_tags(res, lay)
	_paint_slots(res)
	_plot_levels(res, lay, ss)
	_fort_owners(res, lay)
	_settlement_pick(res, lay)
	_temple_landmark_station_rows(res, lay)
	_dock_water_levels(res, lay)
	_dock_level_limits(res)
	_settlement_hover(res)
	_merge_tag_and_slots(res)
	_copy_tag_nation(res)
	_temple_landmark_forts(res)
	MapSettlementDockCases.run(res)
	var after: Dictionary = MapTestFixtures.baked_listing()
	TestFixtures.check(res, "Baked/ file list and mtimes unchanged", before == after,
		"%d entries before" % before.size())
	return TestFixtures.summarize(res, "MAP SETTLEMENT")
static func _eq(a: Variant, b: Variant) -> bool:
	var num: bool = (a is float or a is int) and (b is float or b is int)
	return absf(float(a) - float(b)) <= 1e-6 * maxf(1.0, absf(float(b))) if num else a == b
static func _r8(data: PackedByteArray) -> Image:
	return Image.create_from_data(FW, FH, false, Image.FORMAT_R8, data)
static func _flat(v: int) -> Image:
	var d: PackedByteArray = PackedByteArray(); d.resize(FW * FH)
	d.fill(v)
	return _r8(d)
static func _bimg(key: String) -> Image:
	return MapTestFixtures.MemoryCtx.new().get_image(key)
static func _site_by(lay: Dictionary, nm: String) -> Dictionary:
	for s: Dictionary in lay["sites"]:
		if s["name"] == nm:
			return s
	return {}
static func _fld(x: int, z: int) -> Dictionary:
	return {"ox": x, "oz": z, "dir": Vector2.ZERO, "as": 0.0, "nbrs": PackedVector2Array()}
static func _site(id: String, kind: String, x: int, z: int) -> Dictionary:
	return {"id": id, "seed_id": id, "name": id, "kind": kind, "style": "buern", "nation": 1, "x": x, "z": z,
		"parent": "", "sub": false, "site": {}}
static func _fixture(ss: Dictionary) -> SettlementGrid:
	var lv: PackedByteArray = PackedByteArray(); lv.resize(FW * FH)
	var nt: PackedByteArray = lv.duplicate(); var rv: PackedByteArray = lv.duplicate()
	var rl: PackedByteArray = lv.duplicate()
	for z: int in FH:
		for x: int in FW:
			var j: int = z * FW + x
			lv[j] = 0 if x < 60 else (9 if x >= 140 and x <= 160 and z >= 230 and z <= 260 else 5)
			nt[j] = 2 if x >= 340 and z >= 230 else 1
			rv[j] = 255 if x >= 100 and x <= 103 and z >= 230 else 0
			if x >= 150 and x <= 350 and z >= 249 and z <= 251:
				rl[j] = 2 if z == 250 else 1
	var g: SettlementGrid = SettlementGrid.from_images(_r8(lv), _r8(nt), _r8(rv), _r8(rl), null, null)
	g.pals = ss["pals"]
	for x: int in range(300, 701, 2):
		g.track.append_array(PackedFloat32Array([x, 500, 1, 0]))
	return g

static func _site_oracle(res: Dictionary, ctx: MapBakeContext, orc: Dictionary) -> void:
	var labels: Array = (ctx.get_value("src/map-label-points.json") as Dictionary).get("points", [])
	var sites: Array[Dictionary] = SettlementSites.build(ctx.get_value(SS_KEY), ctx.get_value("src/map-elements.json"), labels,
		ctx.get_value(SR_KEY), ctx.get_image("src/map-nations.png"))
	var cy: int = -1
	var names: Dictionary = SettlementSites._nations()["name"]
	for id: Variant in names:
		cy = int(id) if String(names[id]).contains("Cyfrolaef") else cy
	var ids: Array[String] = []; var in_cy: int = 0
	for s: Dictionary in sites:
		in_cy += 1 if int(s["nation"]) == cy else 0
		if not bool(s["sub"]):
			ids.append(String(s["id"]))
	var want: int = int(orc["count"])
	TestFixtures.check(res, "site count 100-104 equals the oracle, none in Cyfrolaef",
		ids.size() >= 100 and ids.size() <= 104
		and ids.size() == want and cy >= 0 and in_cy == 0, "got %d want %d, nation %d, %d in it" % [ids.size(), want, cy, in_cy])
	TestFixtures.check(res, "first 10 site ids equal the oracle order", ids.slice(0, 10) == orc["order"],
		str(ids.slice(0, 10)))
	for p: Dictionary in orc["rng"]:
		var sid: String = String(p["seed_id"])
		var r: MapRng = SettlementGenerator.rng_for(sid, float(p["grow"]))
		var got: Array = []
		for i: int in 8:
			got.append(r.next_u32())
		var f: int = MapRng.hstr(sid)
		var seed_value: int = (f + int(MapRng.jround(float(p["grow"]) * SettlementGenerator.MULT))) & 0xFFFFFFFF
		var pins: bool = f == int(p["fnv1a"]) and seed_value == int(p["seed"])
		TestFixtures.check(res, "rng pin " + sid, pins and got == p["first8"].map(func(v: Variant) -> int: return int(v)))

static func _grid_cells_and_rects(res: Dictionary, g: SettlementGrid) -> void:
	var sea: int = g.idx(20, 200); var land: int = g.idx(400, 200)
	var riv: int = g.idx(204, 480); var out: int = g.idx(2000, 400)
	TestFixtures.check(res, "cell classes: sea, land, river, terrace, outside",
		g.wet[sea] == 1 and g.dry0[sea] == 0 and g.dry(land)
		and g.lvl[land] == 5 and g.dry0[riv] == 0 and g.wet[riv] == 0 and g.lvl[g.idx(300, 480)] == 9
		and g.wet[out] == 1 and g.nat[out] == 0)
	var snap: Dictionary = g.snapshot()
	TestFixtures.check(res, "level span 4 fails at max_lv 3 and passes at 4",
		not g.rect_ok(290, 470, 330, 490, 1, 3, 0) and g.rect_ok(290, 470, 330, 490, 1, 4, 0))
	TestFixtures.check(res, "rail_hard, foreign nation, river and sea rects are rejected",
		not g.rect_ok(500, 498, 520, 504, 1, 99, 0)
		and g.rect_ok(500, 470, 520, 490, 1, 99, 0) and not g.rect_ok(670, 470, 700, 490, -1, 99, 0)
		and g.rect_ok(600, 470, 630, 490, -1, 99, 0) and not g.rect_ok(196, 470, 214, 490, 1, 99, 0)
		and not g.rect_ok(40, 200, 60, 220, 1, 99, 0))
	g.mark(500, 200, 540, 240, SettlementGrid.OCC_STREET)
	g.set_paint(500, 200, 540, 240, 4)
	var changed: bool = g.occ[g.idx(510, 210)] == SettlementGrid.OCC_STREET and g.paint[g.idx(510, 210)] == 4
	g.restore(snap)
	TestFixtures.check(res, "snapshot and restore round trip", changed and g.occ == snap["occ"] and g.paint == snap["paint"])
	var keep: PackedByteArray = g.occ.duplicate(); keep.fill(0)
	for cz: int in range(100, 104):
		for cx: int in range(300, 304):
			keep[cz * RW + cx] = 1
	g.mark(600, 200, 639, 239, SettlementGrid.OCC_BLD)
	var first: int = g.claim_diff(snap, Rect2i(600, 200, 40, 40), 5, keep)
	var again: int = g.claim_diff(snap, Rect2i(600, 200, 40, 40), 5, keep)
	TestFixtures.check(res, "claim_diff claims new cells once and skips keep_out",
		first == 384 and again == 0 and g.owner[100 * RW + 300] == 0
		and g.owner[110 * RW + 310] == 5, "claimed %d then %d" % [first, again])
	g.owner.fill(0)
	g.restore(snap)
static func _row(id: String, kit: String, w: int, d: int, x: int, nf: bool) -> Dictionary:
	return {"id": id, "kit": kit, "name": id, "nf": nf, "w": w, "d": d, "x": x, "z": 420}

static func _castles_and_footprints(res: Dictionary, ss: Dictionary) -> void:
	var fx: MapTestFixtures.MemoryCtx = MapTestFixtures.MemoryCtx.new()
	var s2: Dictionary = ss.duplicate(true)
	for i: int in 5:
		(s2["castles"][i] as Dictionary).merge({"x": [200, 320, 440, 560, 200][i], "z": 220 if i == 4 else 100}, true)
	s2["temples"] = [_row("tpl_a", "t_stars", 16, 16, 100, false), _row("tpl_b", "t_war", 16, 16, 700, false)]
	s2["landmarks"] = [_row("lm_a", "lm_cave", 14, 10, 300, true), _row("lm_b", "lm_college", 36, 30, 520, false)]
	s2["mounds"] = [{"bridge": "ml_bridge", "cut_deg": 16, "cw": 10, "name": "Makaliim",
		"r": 30, "raise": 4, "step": 3, "x": 400, "z": 320}]
	fx.put_value(SS_KEY, s2)
	for key: String in ["block_level", "block_nation", "river_mask", "rail_mask"]:
		fx.put_image(key, _flat({"block_level": 5, "block_nation": 1}.get(key, 0)), false)
	var ran: bool = BakeFortresses.new().run(fx)
	var els: Array = (fx.get_value("fort_layout") as Dictionary)["elements"]
	var kinds: Dictionary = {}; var tp: Dictionary = {}
	var occ_img: Image = fx.get_image("fort_occ")
	var ob: PackedByteArray = occ_img.get_data(); var res_ok: bool = true; var pit_ok: bool = false
	for e: Dictionary in els:
		kinds[e["kind"]] = int(kinds.get(e["kind"], 0)) + 1
		tp = e if e["id"] == "tpl_a" else tp
		if e["kind"] == "temple" or e["kind"] == "landmark":
			res_ok = res_ok and ob[((int(e["z"]) - (int(e["d"]) >> 1)) >> 1) * RW + (int(e["x"]) >> 1)] == SettlementGrid.OCC_BLD
		if e["id"] == "lm_a":
			pit_ok = ob[((int(e["z"]) + 7) >> 1) * RW + (int(e["x"]) >> 1)] == SettlementGrid.OCC_RES
	var mb: PackedByteArray = (fx.get_value("mound_level") as Image).get_data()
	var seen: Dictionary = {}
	for cz: int in range(130, 191):
		for cx: int in range(170, 236):
			seen[mb[cz * RW + cx]] = mb[cz * RW + cx] >= 7
	TestFixtures.check(res, "five castles, one mound with top byte 10 and four terraces",
		ran and int(kinds.get("castle", 0)) == 5
		and int(kinds.get("mound", 0)) == 1 and mb[160 * RW + 200] == 10 and seen.values().count(true) == 4, str(kinds))
	var g2: SettlementGrid = SettlementGrid.from_images(_flat(5), _flat(1), _flat(0), _flat(0), null, occ_img)
	var keep: PackedByteArray = load(LAYOUT_STEP).call(&"_keep_out", fx.get_value("fort_layout"))
	var mj: int = ((int(tp["z"]) - (int(tp["d"]) >> 1)) >> 1) * RW + (int(tp["x"]) >> 1)
	while g2.occ[mj] == SettlementGrid.OCC_BLD:
		mj += 1
	var free_mj: bool = g2.occ[mj] == 0
	var snap: Dictionary = g2.snapshot()
	var box: Rect2i = Rect2i(int(tp["x"]) - 40, int(tp["z"]) - 56, 80, 80)
	g2.mark(box.position.x, box.position.y, box.end.x, box.end.y, SettlementGrid.OCC_BLD)
	g2.claim_diff(snap, box, 9, keep)
	TestFixtures.check(res, "temple and landmark centres are BLD, cave pit is RES, margin is keep_out, claim_diff skips it",
		res_ok and pit_ok and free_mj
		and keep[mj] == 1 and keep[mj + 1] == 0 and g2.owner[mj] == 0 and g2.owner[mj + 1] == 9 and g2.owner[mj - 4] == 0)
	var rows: Array = (fx.get_value("structure_footprints") as Dictionary)["rows"]
	var fields_ok: bool = true
	for r: Dictionary in rows:
		fields_ok = fields_ok and r.size() == 11 and int(r["settlement"]) == -1 and r["dir"] == ""
		fields_ok = fields_ok and not ["mound", "bridge"].has(r["kind"])
	TestFixtures.check(res, "nine footprint rows with 11 fields, no mound or bridge", rows.size() == 9 and fields_ok,
		"rows %d" % rows.size())
static func _grown_tier_scale(res: Dictionary, sr: Dictionary) -> void:
	var t: Dictionary = (sr["TIERS"] as Dictionary)["city"]
	var gt: Dictionary = SettlementGenerator.grown_tier(t, 1.5)
	var bl: Array = gt["branchLen"]; var bp: Array = gt["branchP"]
	var bl_ok: bool = true
	for i: int in 2:
		var w: float = float((t["branchLen"] as Array)[i]) * sqrt(1.5)
		bl_ok = bl_ok and (_eq(bl[i], w) or _eq(bl[i], roundf(w)))
	TestFixtures.check(res, "grown_tier 1.5 scales radius, roadLen, roads, branchLen, branchP, buildings, infill",
		_eq(gt["radius"], 69)
		and _eq(gt["roadLen"][0], 30) and _eq(gt["roadLen"][1], 66) and gt["roads"] == [3, 4] and bl_ok
		and _eq(bp[0], 0.85) and _eq(bp[1], 0.70)
		and _eq(gt["buildings"][0], 34) and _eq(gt["buildings"][1], 48) and _eq(gt["infill"], 45))
static func _expect_attempt(g: SettlementGrid, gen: SettlementGenerator, sr: Dictionary,
		site: Dictionary, pre: Dictionary) -> int:
	var s: Dictionary = site.duplicate()
	s.merge({"nbrs_all": PackedVector2Array(), "cut": {}}, true)
	var best: Vector2i = Vector2i(-1, 0)
	for a: int in SettlementGenerator.GROW.size():
		g.restore(pre)
		var n: int = ((gen._attempt(s, sr["TIERS"][site["kind"]], SettlementGenerator.GROW[a], {}, a))["buildings"] as Array).size()
		if n >= SettlementGenerator.MIN_BUILD:
			return a
		best = Vector2i(n, a) if n > best.x else best
	return best.y

static func _gen_cases(res: Dictionary, g: SettlementGrid, ss: Dictionary, sr: Dictionary) -> void:
	var base: Dictionary = g.snapshot()
	var sites: Array[Dictionary] = [_site("t_cap", "capital", 600, 200), _site("t_dock", "city", 150, 300),
		_site("t_c3", "city", 260, 120)]
	var runs: Array[String] = []; var recs: Array[Dictionary] = []
	var pre: Array[Dictionary] = []
	for _pass: int in 2:
		g.restore(base); g.owner.fill(0)
		var gen: SettlementGenerator = SettlementGenerator.new(g, sr, ss)
		recs = []; pre = []
		for s: Dictionary in sites:
			s["site"] = {"station": false}
			pre.append(g.snapshot())
			recs.append(gen.generate(s.duplicate(true), PackedVector2Array()))
		runs.append(JSON.stringify(recs.map(func(r: Dictionary) -> Array: return [r["buildings"], r["streets"]])))
	TestFixtures.check(res, "two generator runs give identical buildings and streets",
		runs[0] == runs[1] and runs[0].length() > 100)
	var widths: Dictionary = {}; var ring: bool = false
	for st: Dictionary in recs[0]["streets"]:
		widths[int(st["w"])] = true
		ring = ring or (bool(st["ring"]) and not (st["pts"] as Array).is_empty())
	var sts: Array[Dictionary] = [SettlementStreets.street(true, 4, false, -1, -1),
		SettlementStreets.street(false, 2, false, 0, 3), SettlementStreets.street(true, 4, true, -1, -1),
		SettlementStreets.street(false, 2, false, 0, 1)]
	var kept: Array[Dictionary] = SettlementStreets.prune(sts, PackedInt32Array([5, 4, -1, -1]))
	TestFixtures.check(res, "capital streets: mains 4, alleys 2, a ring; prune keeps used streets and raises parent need",
		widths.has(4) and widths.has(2) and ring and kept.size() == 3 and sts[0]["keep"] == 6 and sts[1]["keep"] == 5
		and sts[2]["keep"] == SettlementStreets.KEEP_RING and sts[3]["keep"] == -1, str(widths.keys()))
	var gens: Array[String] = []
	for b: Dictionary in recs[1]["buildings"]:
		gens.append(String(b["gen"]))
	TestFixtures.check(res, "docks precede lots", gens.has("dock")
		and gens.rfind("dock") < maxi(gens.find("lot"), gens.rfind("dock") + 1), str(gens.slice(0, 6)))
	var gen2: SettlementGenerator = SettlementGenerator.new(g, sr, ss)
	var a0: int = _expect_attempt(g, gen2, sr, sites[0], pre[0])
	var a1: int = _expect_attempt(g, gen2, sr, sites[1], pre[1])
	TestFixtures.check(res, "attempt is the first with 9 buildings, else the best",
		a0 == int(recs[0]["attempt"]) and a1 == int(recs[1]["attempt"]),
		"got %d,%d want %d,%d" % [recs[0]["attempt"], recs[1]["attempt"], a0, a1])
	g.restore(base)
	g.mark(520, 400, 623, 403, SettlementGrid.OCC_STREET)
	var sr2: Dictionary = sr.duplicate(true)
	sr2["STYLES"]["buern"] = {"kits": {"hammam": 1}, "landmarks": [], "small": ["hammam"]}
	var pk: Array[Dictionary] = SettlementPack.pack(g, _site("t15", "city", 560, 400), _fld(560, 400), {}, sr2, ss,
		MapRng.mulberry32(15))
	var ham: int = pk.filter(func(b: Dictionary) -> bool: return b["kit"] == "hammam").size()
	TestFixtures.check(res, "pack never caps a kit", not pk.is_empty() and ham == pk.size(),
		"%d placed, %d hammam" % [pk.size(), ham])
	g.restore(base)
	var stn: Dictionary = SettlementStation.standalone(g, ss, "Halt", 500, 500)
	var lv: Array[int] = []; var cells_ok: bool = true
	for z: int in range(int(stn["z"]) - int(stn["d"]), int(stn["z"]) + 1, 2):
		for x: int in range(int(stn["x"]) - (int(stn["w"]) >> 1), int(stn["x"]) + (int(stn["w"]) >> 1) + 1, 2):
			var j: int = g.idx(x, z)
			cells_ok = cells_ok and j >= 0 and g.dry0[j] == 1 and g.rail[j] != 2
			lv.append(g.lvl[j] if j >= 0 else 0)
	TestFixtures.check(res, "standalone station sits on dry rail-free cells within span 3",
		cells_ok and lv.max() - lv.min() <= 3, "span %d" % (lv.max() - lv.min()))
	g.restore(base); g.owner.fill(0)
static func _lots(g: SettlementGrid, site: Dictionary, tier: Dictionary, fld: Dictionary, sr: Dictionary, ss: Dictionary,
		sts: Array[Dictionary], mode: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []; var r: MapRng = MapRng.mulberry32(27)
	SettlementLots.begin(g, site, tier, fld, sr, ss, r, false)
	if mode == 0:
		out.append_array(SettlementLots.infill(g, site, tier, sts, [] as Array[Dictionary], sr, ss, r))
		out.append_array(SettlementLots.gap_fill(g, site, sts, sr, ss, r))
	elif mode == 1:
		out = SettlementLots.gap_fill(g, site, sts, sr, ss, r)
	else:
		for k: int in 3:
			for rd: Dictionary in sts:
				SettlementLots._walk(g, rd, false, true, k > 0, out)
	return out

static func _station_and_infill(res: Dictionary, g: SettlementGrid, ss: Dictionary, sr: Dictionary) -> void:
	var base: Dictionary = g.snapshot()
	var stn: Dictionary = SettlementStation.standalone(g, ss, "Halt Two", 640, 500)
	TestFixtures.check(res, "standalone station id and owner",
		stn.get("id", "") == "stn_Halt_Two" and int(stn.get("owner", -1)) == 0)
	g.restore(base)
	var rd: Dictionary = SettlementStreets.street(true, 4, false, -1, -1)
	var pts: Array[int] = rd["pts"]; var dirs: Array[int] = rd["dirs"]
	for x: int in range(520, 621, 2):
		pts.append(x); pts.append(400); dirs.append(1)
	rd["used"] = 0
	var sts: Array[Dictionary] = [rd]
	g.mark(520, 400, 623, 403, SettlementGrid.OCC_STREET)
	var mid: Dictionary = g.snapshot(); var site: Dictionary = _site("t27", "city", 560, 400)
	var tier: Dictionary = (sr["TIERS"] as Dictionary)["city"]
	var all: Array[Dictionary] = _lots(g, site, tier, _fld(560, 400), sr, ss, sts, 0)
	g.restore(mid)
	var ok: bool = not all.is_empty()
	for b: Dictionary in all:
		var px: int = int(b["px"]); var pb: int = int(b["pb"])
		ok = ok and g.rect_ok(int(b["x"]) - px + 1, int(b["z"]) - pb + 1, int(b["x"]) + px - 1, int(b["z"]) - 1, 1, 99, 0)
		g.mark(int(b["x"]) - px, int(b["z"]) - pb, int(b["x"]) + px, int(b["z"]), SettlementGrid.OCC_BLD)
	TestFixtures.check(res, "infill and gap_fill records replay without overlap", ok, "%d records" % all.size())
	var outs: Array[String] = []
	for mode: int in [1, 2]:
		g.restore(mid)
		outs.append(JSON.stringify(_lots(g, site, tier, _fld(560, 400), sr, ss, sts, mode)))
	TestFixtures.check(res, "gap_fill equals three walk passes, relax from pass 2",
		outs[0] == outs[1] and outs[0].length() > 2)
	g.restore(base); g.owner.fill(0)
static func _need(res: Dictionary, label: String, keys: Array, lay: Variant = {}) -> bool:
	var miss: Array = keys.filter(func(k: String) -> bool: return not MapTestFixtures.has_baked(k))
	if not (lay is Dictionary):
		miss.append("settle_layout")
	if not miss.is_empty():
		TestFixtures.skip(res, label, "no %s under Baked/" % str(miss))
	return miss.is_empty()
static func _layout_oracle(res: Dictionary, lay: Variant, orc: Dictionary) -> void:
	if not _need(res, "layout matches oracle", [], lay):
		return
	var byid: Dictionary = {}
	for s: Dictionary in lay["sites"]:
		byid[s["id"]] = s
	for o: Dictionary in orc["layouts"]:
		var s: Dictionary = byid.get(o["id"], {}); var bl: Array = s.get("buildings", [])
		var f: Dictionary = o["first_bld"]; var same: bool = not bl.is_empty()
		for k: String in f:
			if k != "variant":
				same = same and _eq((bl[0] as Dictionary).get(k), f[k])
		var kits: Array = bl.slice(0, 12).map(func(b: Dictionary) -> Variant: return b["kit"])
		TestFixtures.check(res, "%s buildings, streets, attempt, first 12 kits, first building" % o["id"],
			bl.size() == int(o["buildings"])
			and (s.get("streets", []) as Array).size() == int(o["streets"]) and int(s.get("attempt", -1)) == int(o["attempt"])
			and kits == o["kits"] and same, "b %d/%d st %d/%d at %s kits %s first %s" % [bl.size(), int(o["buildings"]),
			(s.get("streets", []) as Array).size(), int(o["streets"]), s.get("attempt"), kits == o["kits"], same])
	if not _need(res, "building total", ["settlements"], lay):
		return
	var total: int = 0
	for r: Dictionary in (MapTestFixtures.json(BAKED + "settlements.json") as Dictionary)["settlements"]:
		total += int(r["buildings"])
	TestFixtures.check(res, "building total 5500 to 7000", total >= 5500 and total <= 7000, "total %d" % total)
static func _placement_tags(res: Dictionary, lay: Variant) -> void:
	if not _need(res, "settlement placements and tags", ["place_settlement"], lay):
		return
	var place_set: MapPlacementSet = load(BAKED + "place_settlement.res")
	var ok: bool = place_set.count() > 0
	for i: int in place_set.count():
		ok = ok and ((place_set.tag[i * 4 + 1] == SETTLE) == (place_set.tag[i * 4 + 2] > 0))
	var site0: Dictionary = (lay["sites"] as Array)[0]; var hit: int = 0
	for b: Dictionary in (site0["buildings"] as Array).slice(0, 3):
		for i: int in place_set.count():
			var p: Vector3 = place_set.pos(i)
			if absf(p.x - float(b["x"])) <= 0.5 and absf(p.z - float(b["z"])) <= 0.5 and place_set.tag[i * 4 + 2] == int(site0["owner"]):
				hit += 1
				break
	TestFixtures.check(res, "tag y is SETTLEMENT exactly when z is an owner; site 0 buildings placed with its owner",
		ok and hit >= 3,
		"%d hits" % hit)
static func _paint_slots(res: Dictionary) -> void:
	var keys: Array = ["paint", "settle_paint", "palette_table", "cell_color", "block_level", "river_mask"]
	if not _need(res, "settlement paint slots and cell colours", keys):
		return
	var tbl: Dictionary = MapTestFixtures.json(BAKED + "palette_table.json")
	var codes: Array = (MapTestFixtures.json(BAKED + "settle_paint.json") as Dictionary)["codes"]
	var slots: bool = not codes.is_empty()
	for k: int in codes.size():
		slots = slots and int(tbl.get("settle:%d" % (k + 1), -1)) == BakePalette.SETTLE_TOP - k
	TestFixtures.check(res, "settle:k slots count down from 125", slots, "%d codes" % codes.size())
	var pd: PackedByteArray = _bimg("paint").get_data()
	var lv: PackedByteArray = _bimg("block_level").get_data()
	var rv: PackedByteArray = _bimg("river_mask").get_data()
	var cc: PackedByteArray = _bimg("cell_color").get_data(); var n: int = 0
	var ok: bool = true
	for j: int in range(0, pd.size(), 7):
		if pd[j] != 0 and lv[j] >= MapConst.LEVEL_SHORE and rv[j] == 0 and n < 10:
			n += 1
			ok = ok and cc[j] == int(tbl.get("settle:%d" % pd[j], -1))
	TestFixtures.check(res, "painted land blocks take the settle slot colour", n > 0 and ok, "%d sampled" % n)

static func _plot_levels(res: Dictionary, lay: Variant, ss: Dictionary) -> void:
	if not _need(res, "plot flatten and mound levels", ["settle_level", "mound_level", "block_level"], lay):
		return
	var sl: PackedByteArray = _bimg("settle_level").get_data()
	var ml: PackedByteArray = _bimg("mound_level").get_data()
	var lv: PackedByteArray = MapData.merge_levels(_bimg("block_level").get_data(), ml)
	var sites: Array = lay["sites"]; var n: int = 0
	var ok: bool = true
	for i: int in 10:
		var bl: Array = (sites[(i * 11) % sites.size()] as Dictionary)["buildings"]
		if bl.is_empty() or bool((bl[bl.size() >> 1] as Dictionary)["nf"]):
			continue
		var b: Dictionary = bl[bl.size() >> 1]; var x: int = int(b["x"])
		var z: int = int(b["z"]); var cells: PackedInt32Array = PackedInt32Array()
		for cz: int in range(floori((z - int(b["pb"])) / 2.0), ceili(z / 2.0)):
			for cx: int in range(floori((x - int(b["px"])) / 2.0), ceili((x + int(b["px"])) / 2.0)):
				if lv[cz * RW + cx] >= MapConst.LEVEL_SHORE:
					cells.append(lv[cz * RW + cx])
		cells.sort()
		var pl: int = BakeSettlementFlatten.plot_level(cells, bool(b["low"]))
		var sj: int = ((z - (int(b["pb"]) >> 1)) >> 1) * RW + (x >> 1)
		if pl >= 0 and lv[sj] > MapConst.LEVEL_WATER:
			n += 1
			ok = ok and sl[sj] == maxi(SettlementGrid.LVL_MIN, pl) + 1
	TestFixtures.check(res, "plot cells hold plot level + 1", n > 0 and ok, "%d plots checked" % n)
	var m: Dictionary = (ss["mounds"] as Array)[0]; var hits: int = 0
	var match_ok: bool = true
	for b: Dictionary in _site_by(lay, "Makaliim").get("buildings", []):
		if Vector2(b["x"], b["z"]).distance_to(Vector2(m["x"], m["z"])) <= float(m["r"]):
			var j: int = ((int(b["z"]) - (int(b["pb"]) >> 1)) >> 1) * RW + (int(b["x"]) >> 1)
			hits += 1
			match_ok = match_ok and sl[j] == ml[j]
	TestFixtures.check(res, "Makaliim buildings on the mound keep the mound level", hits >= 1 and match_ok,
		"%d on the mound" % hits)
static func _dock_water_levels(res: Dictionary, lay: Variant) -> void:
	if not _need(res, "dock plots leave water cells at sea level", ["settle_level", "mound_level", "block_level"], lay):
		return
	var sl: PackedByteArray = _bimg("settle_level").get_data()
	var lv: PackedByteArray = MapData.merge_levels(_bimg("block_level").get_data(), _bimg("mound_level").get_data())
	var docks: int = 0
	var wet: int = 0
	var raised: int = 0
	var levels: Dictionary = {}
	var top: PackedByteArray = MapData.merge_levels(lv, sl)
	for s: Dictionary in lay["sites"]:
		for b: Dictionary in s.get("buildings", []):
			if not PixelKitCivic.DOCKS.has(String(b["kit"])):
				continue
			docks += 1
			var g: int = BakeSettlementKits.plot_ground(top, b)
			levels[g] = int(levels.get(g, 0)) + 1
			var x: float = float(b["x"])
			var z: float = float(b["z"])
			var r: Rect2i = BakeSettlementFlatten._cells(x - float(b["px"]), z - float(b["pb"]), x + float(b["px"]), z)
			for cz: int in range(r.position.y, r.end.y):
				for cx: int in range(r.position.x, r.end.x):
					if lv[cz * RW + cx] <= MapConst.LEVEL_WATER:
						wet += 1
						raised += 1 if sl[cz * RW + cx] != 0 else 0
	TestFixtures.check(res, "dock plot water cells keep settle_level 0", docks > 0 and raised == 0,
		"%d docks, %d wet cells, %d raised" % [docks, wet, raised])
	var spare: bool = true
	for k: int in levels:
		spare = spare and (k == MapConst.LEVEL_WATER or (k >= PixelKitCivic.DOCK_LEVEL_MIN and k <= PixelKitCivic.DOCK_LEVEL_MAX))
	TestFixtures.check(res, "every dock plot level has an _l copy", docks > 0 and spare, "levels %s" % str(levels))

static func _dock_level_limits(res: Dictionary) -> void:
	var top: int = PixelKitCivic.DOCK_LEVEL_MAX
	var msg: String = BakeSettlementKits.dock_level_error(12, 34, top + 1)
	TestFixtures.check(res, "a dock plot above DOCK_LEVEL_MAX is a bake error and DOCK_LEVEL_MAX is not",
		msg == "BakeSettlementKits: dock plot at (12, 34) level %d above DOCK_LEVEL_MAX %d" % [top + 1, top]
		and BakeSettlementKits.dock_level_error(12, 34, top).is_empty(), msg)
	var path: String = BAKED + "place_settlement.res"
	if not ResourceLoader.exists(path):
		TestFixtures.skip(res, "dock placements use a kit copy that exists", "no place_settlement.res")
		return
	var ps: MapPlacementSet = load(path) as MapPlacementSet
	var re: RegEx = RegEx.create_from_string("^(dock|harbor|shipyard)_[snew](?:_l(\\d+))?")
	var levels: Dictionary = {}
	var bad: PackedStringArray = PackedStringArray()
	for id: String in ps.models:
		var m: RegExMatch = re.search(id)
		if m == null:
			continue
		var lv: int = int(m.get_string(2)) if m.get_string(2) != "" else 0
		levels[lv] = int(levels.get(lv, 0)) + ps.model_idx.count(ps.models.find(id))
		if (lv != 0 and (lv < PixelKitCivic.DOCK_LEVEL_MIN or lv > top)) or not ResourceLoader.exists(BAKED + "kits/%s.res" % id):
			bad.append(id)
	TestFixtures.check(res, "dock placements sit on _l levels inside DOCK_LEVEL_MIN..DOCK_LEVEL_MAX with a kit mesh",
		not levels.is_empty() and bad.is_empty(), "placements per level (0 = no _l) %s, bad %s" % [levels, bad])

static func _fort_owners(res: Dictionary, lay: Variant) -> void:
	if not _need(res, "fort owners", [], lay):
		return
	var mk: int = int(_site_by(lay, "Makaliim").get("owner", -1))
	var own: Dictionary = {}
	for f: Dictionary in lay["forts"]:
		own[f["id"]] = int(f["owner"])
	TestFixtures.check(res, "ml_citadel belongs to Makaliim, not Rebnok", mk > 0 and own.get("ml_citadel", -2) == mk
		and mk != int(_site_by(lay, "Rebnok").get("owner", -1)))
	if not _need(res, "every placed model has a kit", ["place_settlement"], lay):
		return
	var miss: PackedStringArray = PackedStringArray()
	for m: String in (load(BAKED + "place_settlement.res") as MapPlacementSet).models:
		if not FileAccess.file_exists(BAKED + "kits/" + m + ".res"):
			miss.append(m)
	TestFixtures.check(res, "every placed model has a kit", miss.is_empty(), str(miss))
static func _settlement_pick(res: Dictionary, lay: Variant) -> void:
	if not _need(res, "settlement pick", ["settle_hit", "settlements"], lay):
		return
	var pk: MapPicker = MapPicker.new(); var ok: bool = MapSettlements.register(pk)
	var sites: Array = lay["sites"]
	for i: int in [0, 14, 31, 50, 80]:
		var s: Dictionary = sites[mini(i, sites.size() - 1)]
		var b: Dictionary = (s["buildings"] as Array)[0]
		var got: Dictionary = pk.pick_img(Vector2(float(b["x"]), float(b["z"]) - float(b["d"]) / 2.0))
		ok = ok and int(got.get("kind", -1)) == SETTLE and int(got.get("id", -1)) == int(s["owner"])
	pk.free()
	TestFixtures.check(res, "picking a building returns its settlement", ok)
static func _temple_landmark_station_rows(res: Dictionary, lay: Variant) -> void:
	var keys: Array = ["settlements", "settle_hit", "place_settlement", "fort_layout"]
	if not _need(res, "temple, landmark and station rows", keys, lay):
		return
	var rows: Array = (MapTestFixtures.json(BAKED + "settlements.json") as Dictionary)["settlements"]
	var ns: int = (lay["sites"] as Array).size()
	var fort: Variant = MapTestFixtures.json(BAKED + "fort_layout.json")
	var want: Array = (fort["elements"] as Array).filter(func(e: Dictionary) -> bool:
		return ["temple", "landmark"].has(e["kind"])).map(func(e: Dictionary) -> String: return e["id"])
	want.append_array((lay["stations"] as Array).map(func(b: Dictionary) -> String: return b["id"]))
	var ok: bool = rows.size() == mini(255, ns + want.size())
	for i: int in rows.size():
		ok = ok and int(rows[i]["index"]) == i and (i < ns or (int(rows[i]["owner"]) == i + 1 and rows[i]["id"] == want[i - ns]))
	TestFixtures.check(res, "settlements.json rows per temple, landmark and station after the sites, owners contiguous", ok,
		"%d rows, %d sites, %d extra" % [rows.size(), ns, want.size()])
	var hit: PackedByteArray = _bimg("settle_hit").get_data()
	var place_set: MapPlacementSet = load(BAKED + "place_settlement.res")
	var n: int = 0
	var good: int = 0
	for r: Dictionary in rows.slice(ns).filter(func(q: Dictionary) -> bool: return q["kind"] == "station"):
		var x: int = int(r["x"]) >> 1
		var z: int = (int(r["z"]) - 1) >> 1
		var own: int = int(r["owner"])
		var tagged: bool = false
		for i: int in place_set.count():
			var p: Vector3 = place_set.pos(i)
			tagged = tagged or (absf(p.x - float(r["x"])) <= 0.5 and absf(p.z - float(r["z"])) <= 0.5 and place_set.tag[i * 4 + 2] == own)
		n += 1
		if hit[z * RW + x] == own and hit[maxi(0, z - 8) * RW + x] == own and tagged:
			good += 1
	TestFixtures.check(res, "station footprint and 8 rows north carry its owner; placement tag z is its owner",
		n > 0 and good == n,
		"%d of %d" % [good, n])
static func _settlement_hover(res: Dictionary) -> void:
	var rig: MapHighlightTests.Rig = MapHighlightTests.Rig.new()
	var ms: MapSettlements = MapSettlements.new()
	ms._rows = [{"nation": 1}, {"nation": 1}, {"nation": 1}, {"nation": 1}, {"nation": 2}]
	rig.hl.settlements = ms
	rig.hl.set_hover(SETTLE, 5)
	rig.tick(0.5)
	var c: Callable = func(k: int, id: int, ch: int) -> float: return MapGroupState.get_channel(k, id, ch)
	var nat: int = MapGroupState.Kind.NATION
	TestFixtures.check(res, "settlement hover highlights it and lifts its nation, dimming the rest",
		_eq(c.call(SETTLE, 5, 0), 1.0) and _eq(c.call(nat, 2, 1), 1.0) and _eq(c.call(nat, 2, 0), 0.0)
		and _eq(c.call(nat, 2, 2), 0.0) and _eq(c.call(nat, 1, 2), 1.0) and _eq(c.call(nat, 3, 2), 1.0))
	rig.free_all()
static func _kit() -> ArrayMesh:
	var arr: Array = []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(1, 0, 0), Vector3(0, 0, 1)])
	var am: ArrayMesh = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am
static func _merge_tag_and_slots(res: Dictionary) -> void:
	var mg: PackedByteArray = MapData.merge_levels(PackedByteArray([3, 5, 7, 9]), PackedByteArray([0, 6, 0, 2]))
	TestFixtures.check(res, "merge_levels takes over - 1 where set", mg == PackedByteArray([3, 5, 7, 1])
		and MapData.merge_levels(PackedByteArray([3, 5]), PackedByteArray([1])) == PackedByteArray([3, 5]))
	var place_set: MapPlacementSet = MapPlacementSet.new()
	place_set.add(&"tiny", Vector3(100, 0, 100), 0.0, 1.0, Vector4i(3, SETTLE, 15, 0))
	place_set.add(&"tiny", Vector3(140, 0, 90), 0.0, 1.0, Vector4i(3, SETTLE, 15, 0))
	place_set.sort_by_chunk()
	var kits: Dictionary = {"tiny": _kit()}
	var a: Array = BakeChunkMerge.merge(place_set, Vector2i.ZERO, kits, null).surface_get_arrays(0)
	var b: Array = BakeChunkMerge.merge(place_set, Vector2i.ZERO, kits, null, false, MapConst.PROPS_CHUNK_VERTS).surface_get_arrays(0)
	var t: Array = BakeChunkMerge.merge(place_set, Vector2i.ZERO, kits, null, true).surface_get_arrays(0)
	var ca: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
	var ct: PackedByteArray = t[Mesh.ARRAY_CUSTOM0]
	var tag_ok: bool = ct.size() >= 4 and ct.size() == ca.size()
	for j: int in ct.size() / 4:
		tag_ok = tag_ok and ct[j * 4] == 3 and ca[j * 4] == 0 and ct[j * 4 + 3] == ca[j * 4 + 3]
		tag_ok = tag_ok and ct[j * 4 + 1] == SETTLE and ct[j * 4 + 2] == 15 and ca[j * 4 + 1] == 0 and ca[j * 4 + 2] == 0
	TestFixtures.check(res, "copy_tag and cap defaults leave existing output unchanged",
		a[Mesh.ARRAY_VERTEX] == b[Mesh.ARRAY_VERTEX]
		and ca == (b[Mesh.ARRAY_CUSTOM0] as PackedByteArray))
	TestFixtures.check(res, "copy_tag writes tag x, y and z into CUSTOM0 bytes 0 to 2", tag_ok)
	var img: Image = Image.create(128, 1, false, Image.FORMAT_RGBA8)
	var codes: Array = []
	for i: int in 10:
		codes.append({"rgb": "#aabbcc"})
	var tbl: Dictionary = {"pond": {"1": [120, 121]}}
	var msg: String = BakePalette.settle_slots(img, tbl, codes)
	var ok3: String = BakePalette.settle_slots(img, tbl, codes.slice(0, 3))
	TestFixtures.check(res, "settle slots reject a clash with pond slots", msg.contains("settle paint meets pond slots"),
		msg)
	TestFixtures.check(res, "three codes take slots 125 to 123",
		ok3 == "" and int(tbl["settle:1"]) == 125 and int(tbl["settle:3"]) == 123)
#Dock on a water block: CUSTOM0.x takes the placement nation, keeps the block islet bit; tag nation 0 keeps the block.
static func _copy_tag_nation(res: Dictionary) -> void:
	var img: Image = Image.create(128, 128, false, Image.FORMAT_R8)
	img.set_pixel(50, 50, Color8(0, 0, 0))
	img.set_pixel(60, 40, Color8(0x85, 0, 0))
	img.set_pixel(30, 30, Color8(0x80, 0, 0))
	var water: PackedByteArray = _merged_nation(img, Vector3(100, 0, 100), 3, true)
	var islet: PackedByteArray = _merged_nation(img, Vector3(120, 0, 80), 3, true)
	var islet_water: PackedByteArray = _merged_nation(img, Vector3(60, 0, 60), 4, true)
	var keep: PackedByteArray = _merged_nation(img, Vector3(120, 0, 80), 0, true)
	var off: PackedByteArray = _merged_nation(img, Vector3(100, 0, 100), 3, false)
	TestFixtures.check(res, "copy_tag on a water block writes the placement nation", water == PackedByteArray([3, 3, 3]),
		str(water))
	TestFixtures.check(res, "copy_tag keeps the block islet bit under the placement nation",
		islet == PackedByteArray([0x83, 0x83, 0x83]) and islet_water == PackedByteArray([0x84, 0x84, 0x84]),
		"%s %s" % [islet, islet_water])
	TestFixtures.check(res, "tag nation 0 keeps the block nation byte", keep == PackedByteArray([0x85, 0x85, 0x85]),
		str(keep))
	TestFixtures.check(res, "without copy_tag the block nation byte stays", off == PackedByteArray([0, 0, 0]), str(off))
#Temples and landmarks reach place_fort: kit stubs in memory, the baked fort_layout.
static func _temple_landmark_forts(res: Dictionary) -> void:
	var fl: Variant = MapTestFixtures.json(BAKED + "fort_layout.json")
	var sf: Variant = MapTestFixtures.json(BAKED + "structure_footprints.json")
	if not (fl is Dictionary) or not (sf is Dictionary):
		TestFixtures.skip(res, "temples and landmarks placed in place_fort", "fort_layout.json or structure_footprints.json absent")
		return
	var fx: MapTestFixtures.MemoryCtx = MapTestFixtures.MemoryCtx.new()
	fx.put_value("settle_layout", {"sites": [], "stations": [], "forts": []})
	fx.put_value("fort_layout", fl)
	fx.put_value("structure_footprints", sf)
	for key: String in ["block_level", "settle_level", "block_nation"]:
		fx.put_image(key, _flat(1 if key == "block_nation" else 5), false)
	var want: PackedStringArray = PackedStringArray()
	var on_disk: int = 0
	for e: Variant in (fl as Dictionary).get("elements", []):
		var el: Dictionary = e
		var id: String = String(BakeSettlementKits.model_id(String(el.get("kit", "")), &"", 0, ""))
		fx.put_value("kits/%s.res" % id, ArrayMesh.new())
		if ["temple", "landmark"].has(String(el.get("kind", ""))):
			want.append(id)
			on_disk += 1 if FileAccess.file_exists("%skits/%s.res" % [BAKED, id]) else 0
	var ran: bool = BakeSettlementKits.new().run(fx)
	var ps: MapPlacementSet = fx.get_value("place_fort") as MapPlacementSet
	var got: PackedStringArray = PackedStringArray()
	for i: int in (ps.count() if ps != null else 0):
		got.append(ps.model_of(i))
	var lost: PackedStringArray = PackedStringArray()
	for id: String in want:
		if not got.has(id) or PixelKitBuilder.build(StringName(id.get_slice("#", 0)), &"buern", 0.4, 0) == null:
			lost.append(id)
	TestFixtures.check(res, "every temple and landmark kit builds and is placed in place_fort", ran and want.size() == 15
		and lost.is_empty(), "%d kits, missing %s" % [want.size(), ", ".join(lost)])
	var bad_y: PackedStringArray = _fort_level_errors(fl, sf, ps)
	TestFixtures.check(res, "an exact landmark sits at its structure_footprints level",
		bad_y.is_empty(), "wrong y: %s" % ", ".join(bad_y))
	print("NOTE baked t_* and lm_* kits | %d of %d on disk" % [on_disk, want.size()])
	_sky_city_at_yrspholahs(res, fl)
#The lm_sky_city landmark is an exact landmark whose footprint centre lies in the Yrspholahs region.
static func _sky_city_at_yrspholahs(res: Dictionary, fl: Dictionary) -> void:
	var reg: MapRegion = MapRegion.load_default()
	if reg == null:
		TestFixtures.skip(res, "the sky city stands in Yrspholahs", "no region_id.res or regions.json")
		return
	var found: Array[String] = []
	for e: Variant in fl.get("elements", []):
		var el: Dictionary = e
		if String(el.get("kit", "")) == "lm_sky_city" and String(el.get("kind", "")) == "landmark":
			var c: Vector2 = Vector2(float(el["x"]), float(el["z"]) - float(el["d"]) / 2.0)
			found.append("%s nf %s at %s" % [reg.name_of(reg.id_at(c)), el.get("nf"), c])
	var m: PixelModel = PixelKitBuilder.build(&"lm_sky_city", &"buern", 0.4, 0)
	TestFixtures.check(res, "the sky city stands in Yrspholahs as an exact landmark with a built kit",
		found.size() == 1 and found[0].begins_with("Yrspholahs nf true") and m != null and m.parts.size() > 100,
		"%s; kit parts %d" % [found, m.parts.size() if m != null else 0])
	_sky_city_ambience(res, fl)
#The sky city record is a landmark, so ambience at the crater centre takes the region land class, not a settlement.
static func _sky_city_ambience(res: Dictionary, fl: Dictionary) -> void:
	var ms: MapSettlements = MapSettlements.load_default()
	var kind: String = ""
	for i: int in (ms.count() if ms != null else 0):
		if String(ms.record(i).get("id", "")) == "lm_3":
			kind = String(ms.record(i).get("kind", ""))
	var at: Vector2 = Vector2(-1.0, -1.0)
	for e: Variant in fl.get("elements", []):
		var el: Dictionary = e
		if String(el.get("kit", "")) == "lm_sky_city":
			at = Vector2(float(el["x"]), float(el["z"]) - float(el["d"]) / 2.0)
	if at.x < 0.0:
		TestFixtures.skip(res, "the sky city plays region ambience", "no lm_sky_city element")
		return
	var amb: MapAmbienceClassifier = MapAmbienceClassifier.load_default()
	var got: Dictionary = amb.classify(at)
	var land: Dictionary = amb.classify(at, false)
	TestFixtures.check(res, "the sky city record is a landmark and its crater plays the region land class",
		kind == "landmark" and amb.settlement_at(at) < 0 and String(got["class"]) == String(land["class"])
		and not MapAmbienceClassifier.SETTLE_KIND.values().has(String(got["class"]))
		and not (got["places"] as PackedStringArray).has("lm_3"),
		"kind %s settle %d class %s land %s places %s" % [kind, amb.settlement_at(at), got["class"], land["class"],
		got["places"]])
#Each exact (nf) landmark must sit at its structure_footprints level, not the level of its front cell.
static func _fort_level_errors(fl: Dictionary, sf: Dictionary, ps: MapPlacementSet) -> PackedStringArray:
	var lvl: Dictionary = {}
	for r: Variant in sf.get("rows", []):
		lvl[String(r["id"])] = int(r["level"])
	var bad: PackedStringArray = PackedStringArray()
	var nf_n: int = 0
	for e: Variant in fl.get("elements", []):
		var el: Dictionary = e
		if String(el.get("kind", "")) != "landmark" or not bool(el.get("nf", false)):
			continue
		nf_n += 1
		var want: float = MapSpace.level_to_y(int(lvl.get(String(el["id"]), -1)))
		var hit: bool = false
		for i: int in (ps.count() if ps != null else 0):
			var p: Vector3 = ps.pos(i)
			if int(p.x) == int(el["x"]) and int(p.z) == int(el["z"]) and is_equal_approx(p.y, want):
				hit = true
		if not hit:
			bad.append(String(el["id"]))
	if nf_n == 0:
		bad.append("no exact landmark")
	return bad
static func _merged_nation(img: Image, p: Vector3, nat: int, copy_tag: bool) -> PackedByteArray:
	var place_set: MapPlacementSet = MapPlacementSet.new()
	place_set.add(&"tiny", p, 0.0, 1.0, Vector4i(nat, SETTLE, 7, 0))
	place_set.sort_by_chunk()
	var mesh: ArrayMesh = BakeChunkMerge.merge(place_set, Vector2i.ZERO, {"tiny": _kit()}, img, copy_tag)
	var out: PackedByteArray = PackedByteArray()
	if mesh == null or mesh.get_surface_count() == 0: return out
	var c0: PackedByteArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	for j: int in c0.size() / 4:
		out.append(c0[j * 4])
	return out
