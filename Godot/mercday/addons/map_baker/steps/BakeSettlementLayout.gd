@tool
class_name BakeSettlementLayout extends MapBakeStep

#Every town in MC:572-593 order on one shared grid, then owners, castle claims, standalone stations, label recentre.

const STAGE := 4
const SR_KEY := "src/settlement-rules.json"
const SS_KEY := "src/settlement-sites.json"
const LP_KEY := "src/map-label-points.json"
const ME_KEY := "src/map-elements.json"
const RR_KEY := "src/map-paths-railroad.json"
const BOX_PX := 260
const SLOW_MS := 2000

func _init() -> void:
	step_name = &"BakeSettlementLayout"
	stage = STAGE
	inputs = PackedStringArray([SR_KEY, SS_KEY, LP_KEY, ME_KEY, "src/map-nations.png", "block_level", "block_nation",
		"river_mask", "rail_mask", "rail_aligned", "fort_occ", "fort_layout", "mound_level"])
	optional = PackedStringArray([RR_KEY, "bridge_occ"])
	outputs = PackedStringArray(["settle_layout", "occupancy", "settle_owner"])

func run(ctx: MapBakeContext) -> bool:
	var src: Array[Dictionary] = []
	for key: String in [SR_KEY, SS_KEY, LP_KEY, ME_KEY]:
		var v: Variant = ctx.get_value(key)
		if not (v is Dictionary):
			return ctx.fail("BakeSettlementLayout: %s missing" % key)
		src.append(v)
	var grid: SettlementGrid = SettlementGrid.from_ctx(ctx, true)
	if grid == null:
		return ctx.fail("BakeSettlementLayout: grid inputs missing")
	var labels: Array = src[2].get("points", [])
	var sites: Array[Dictionary] = SettlementSites.build(src[1], src[3], labels, src[0], ctx.get_image("src/map-nations.png"))
	if sites.size() > 255:
		return ctx.fail("BakeSettlementLayout: %d sites exceed the 255 owner ids" % sites.size())
	var keep_out: PackedByteArray = _keep_out(ctx.get_value("fort_layout"))
	var gen: SettlementGenerator = SettlementGenerator.new(grid, src[0], src[1])
	var rr: Variant = ctx.get_value(RR_KEY)
	for st: Variant in (rr as Dictionary).get("stations", []) if rr is Dictionary else []:
		gen.stations.append({"name": String(st["name"]), "x": int(st["x"]), "z": int(st["y"])})
	var t0: int = Time.get_ticks_msec()
	var recs: Array[Dictionary] = []
	var first_owner: Dictionary = {}
	var n_bld: int = 0
	var n_st: int = 0
	for i: int in sites.size():
		var s: Dictionary = sites[i]
		var own: int = mini(255, i + 1)
		if s["sub"] and first_owner.has(s["name"]):
			own = first_owner[s["name"]]
		elif not first_owner.has(s["name"]):
			first_owner[s["name"]] = own
		s["nbrs_last"] = SettlementSites.neighbours(sites, labels, i, 1e9, true)
		var before: Dictionary = grid.snapshot()
		var t1: int = Time.get_ticks_msec()
		var rec: Dictionary = gen.generate(s, SettlementSites.neighbours(sites, labels, i, 1e9, false))
		grid.claim_diff(before, Rect2i(int(s["x"]) - BOX_PX, int(s["z"]) - BOX_PX, BOX_PX * 2, BOX_PX * 2), own, keep_out)
		rec["owner"] = own
		_recentre(rec, s["sub"])
		recs.append(rec)
		n_bld += (rec["buildings"] as Array).size()
		n_st += (rec["streets"] as Array).size()
		if Time.get_ticks_msec() - t1 > SLOW_MS:
			ctx.log("BakeSettlementLayout: %s took %d ms" % [s["name"], Time.get_ticks_msec() - t1])
	var forts: Array[Dictionary] = _claim_forts(grid, ctx.get_value("fort_layout"), sites, first_owner, keep_out)
	var claimed: Dictionary = {}
	for rec: Dictionary in recs:
		claimed[String(rec.get("station_name", ""))] = true
		rec.erase("station_name")
	var stations: Array[Dictionary] = []
	for st: Dictionary in gen.stations:
		if not claimed.has(st["name"]):
			var b: Dictionary = SettlementStation.standalone(grid, src[1], st["name"], st["x"], st["z"])
			if not b.is_empty():
				stations.append(b)
	ctx.put_json("settle_layout", {"version": 1, "sites": recs, "forts": forts, "stations": stations})
	ctx.put_image("occupancy", Image.create_from_data(SettlementGrid.RW, SettlementGrid.RH, false, Image.FORMAT_R8,
		grid.occ), true)
	ctx.put_image("settle_owner", Image.create_from_data(SettlementGrid.RW, SettlementGrid.RH, false, Image.FORMAT_R8,
		grid.owner), true)
	ctx.log("sites %d buildings %d streets %d ms %d" % [recs.size(), n_bld, n_st, Time.get_ticks_msec() - t0])
	return not ctx.failed

#MC:569 LMK: temple and landmark footprints dilated by one cell; town claims and castle overwrites skip them.
static func _keep_out(fl: Variant) -> PackedByteArray:
	var k: PackedByteArray = PackedByteArray()
	k.resize(SettlementGrid.RW * SettlementGrid.RH)
	for e: Variant in (fl as Dictionary).get("elements", []) if fl is Dictionary else []:
		var r: Array = e.get("keep", [])
		if r.size() < 4:
			continue
		for z: int in range(maxi(0, int(r[1]) - 1), mini(SettlementGrid.RH - 1, int(r[3]) + 1) + 1):
			for x: int in range(maxi(0, int(r[0]) - 1), mini(SettlementGrid.RW - 1, int(r[2]) + 1) + 1):
				k[z * SettlementGrid.RW + x] = 1
	return k

#MC:577: castles and "mb_" bridges go to the first main site whose name starts their name.
static func _claim_forts(grid: SettlementGrid, fl: Variant, sites: Array[Dictionary], owners: Dictionary,
		keep_out: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Variant in (fl as Dictionary).get("elements", []) if fl is Dictionary else []:
		var id: String = String(e.get("id", ""))
		var nm: String = id.substr(3) if id.begins_with("mb_") else ""
		nm = String(e.get("name", "")) if e.get("kind", "") == "castle" else nm
		var own: int = 0
		for s: Dictionary in sites:
			if not nm.is_empty() and not s["sub"] and nm.begins_with(String(s["name"])):
				own = owners.get(s["name"], 0)
				break
		if own == 0:
			continue
		var x: float = float(e["x"])
		var z: float = float(e["z"])
		var hw: float = float(e["w"]) / 2.0
		for cz: int in range(maxi(0, floori((z - float(e["d"])) / 2.0)), mini(SettlementGrid.RH, ceili(z / 2.0))):
			for cx: int in range(maxi(0, floori((x - hw) / 2.0)), mini(SettlementGrid.RW, ceili((x + hw) / 2.0))):
				var j: int = cz * SettlementGrid.RW + cx
				if grid.owner[j] == 0 or keep_out[j] == 0:
					grid.owner[j] = own
		out.append({"id": id, "owner": own})
	return out

#MC:587-591: label at the midpoint of the 5% and 95% building centres (stations excluded), main sites with >= 3 only.
static func _recentre(rec: Dictionary, sub: bool) -> void:
	var xs: Array[float] = []
	var zs: Array[float] = []
	for b: Dictionary in rec["buildings"]:
		if b["gen"] != "station":
			xs.append(float(b["x"]))
			zs.append(float(b["z"]) - float(b["pb"]) / 2.0)
	if sub or xs.size() < 3:
		return
	xs.sort()
	zs.sort()
	var n: int = xs.size()
	rec["label_x"] = int(MapRng.jround((xs[mini(n - 1, floori(n * 0.05))] + xs[mini(n - 1, floori(n * 0.95))]) / 2.0))
	rec["label_z"] = int(MapRng.jround((zs[mini(n - 1, floori(n * 0.05))] + zs[mini(n - 1, floori(n * 0.95))]) / 2.0))
