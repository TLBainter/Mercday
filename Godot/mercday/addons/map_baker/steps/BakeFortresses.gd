@tool
class_name BakeFortresses extends MapBakeStep

#Pre-town structures in MC:552-568 order: temples, landmarks, the citadel mound and its bridge, the five castles.
#Their cells are reserved in fort_occ before any town grows (D2, D5, D25); mound terraces go to mound_level.

const STAGE := 4
const SS_KEY := "src/settlement-sites.json"
const RING_MAX := 90
const RING_STEP := 2
const SPAN_MAX := 2
const BRIDGE_D := 4.0
const NONE := Vector2i(-1, -1)

func _init() -> void:
	step_name = &"BakeFortresses"
	stage = STAGE
	inputs = PackedStringArray([SS_KEY, "block_level", "block_nation", "river_mask", "rail_mask", "rail_aligned"])
	optional = PackedStringArray(["bridge_occ"])
	outputs = PackedStringArray(["fort_layout", "fort_occ", "mound_level", "structure_footprints"])

func run(ctx: MapBakeContext) -> bool:
	var ss_v: Variant = ctx.get_value(SS_KEY)
	if not (ss_v is Dictionary):
		return ctx.fail("BakeFortresses: %s missing" % SS_KEY)
	var ss: Dictionary = ss_v
	var imgs: Array[Image] = []
	for key: String in ["block_level", "block_nation", "river_mask", "rail_mask"]:
		imgs.append(ctx.get_image(key))
	if imgs.has(null):
		return ctx.fail("BakeFortresses: block_level, block_nation, river_mask or rail_mask missing")
	var grid: SettlementGrid = SettlementGrid.from_images(imgs[0], imgs[1], imgs[2], imgs[3], null, null)
	var lines: Variant = ctx.get_value("rail_aligned")
	if lines is Array:
		grid.gap = SettlementGrid.rail_gap(lines as Array)
	var bo: Image = ctx.get_image("bridge_occ")
	if bo != null:
		grid.bridge = SettlementGrid.bytes_of(bo)
	var base_lvl: PackedByteArray = grid.lvl.duplicate()
	var mounds: Array[Dictionary] = []
	var raised: int = 0
	for m_v: Variant in ss.get("mounds", []):
		mounds.append((m_v as Dictionary).duplicate())
		raised += mound_levels(grid, mounds.back())
	var els: Array[Dictionary] = []
	var counts: Dictionary = {"temple": 0, "landmark": 0, "castle": 0}
	for kind: String in ["temple", "landmark", "castle"]:
		if kind == "castle":
			for m: Dictionary in mounds:
				_mound_rows(grid, ss, m, els)
		for row: Variant in ss.get(kind + "s", []):
			_place(ctx, grid, ss, row as Dictionary, kind, els, counts)
	var mound_bytes: PackedByteArray = SettlementGrid.bytes_of(null)
	for j: int in grid.lvl.size():
		if grid.lvl[j] != base_lvl[j]:
			mound_bytes[j] = grid.lvl[j] + 1
	for pair: Array in [["fort_occ", grid.occ], ["mound_level", mound_bytes]]:
		var img: Image = Image.create_from_data(SettlementGrid.RW, SettlementGrid.RH, false, Image.FORMAT_R8, pair[1])
		ctx.put_image(String(pair[0]), img, true)
	var rows: Array[Dictionary] = []
	for e: Dictionary in els:
		if counts.has(e["kind"]):
			rows.append({"id": e["id"], "kind": e["kind"], "kit": e["kit"], "x": e["x"], "z": e["z"], "w": e["w"],
				"d": e["d"], "level": e["level"], "nation": e["nation"], "settlement": -1, "dir": ""})
		e.erase("level")
	ctx.put_json("fort_layout", {"version": 1, "elements": els})
	ctx.put_json("structure_footprints", {"version": 1, "rows": rows})
	ctx.log("forts %d temples %d landmarks %d mound %d" % [counts["castle"], counts["temple"], counts["landmark"], raised])
	return not ctx.failed

#MC:525-531 level codes: top = base + raise, rings down 1 per step px, east cut at base - 1; sets m.base; returns changes.
static func mound_levels(grid: SettlementGrid, m: Dictionary) -> int:
	var mx: int = int(m.get("x", 0))
	var mz: int = int(m.get("z", 0))
	var rr: float = float(m.get("r", 30))
	var step_px: float = float(m.get("step", 3))
	var ring: float = float(m.get("raise", 4)) * step_px
	var cw: float = float(m.get("cw", 10))
	var cut: float = deg_to_rad(float(m.get("cut_deg", 16)))
	var rw: int = SettlementGrid.RW
	var lv0: Array[int] = []
	for z: int in range((mz - int(rr)) >> 1, ((mz + int(rr)) >> 1) + 1):
		for x: int in range((mx - int(rr)) >> 1, ((mx + int(rr)) >> 1) + 1):
			var j: int = z * rw + x
			if (j >= 0 and j < grid.lvl.size() and grid.lvl[j] >= MapConst.LEVEL_SHORE
					and Vector2(x * 2 + 1 - mx, z * 2 + 1 - mz).length() <= rr):
				lv0.append(grid.lvl[j])
	if lv0.is_empty():
		return 0
	lv0.sort()
	var base: int = lv0[lv0.size() >> 1]
	var top: int = base + int(m.get("raise", 4))
	m["base"] = base
	var n: int = 0
	for z: int in range(int(mz - rr - ring) >> 1, (int(mz + rr + ring) >> 1) + 1):
		for x: int in range(int(mx - rr - ring) >> 1, (int(mx + rr + ring + cw) >> 1) + 1):
			var j: int = z * rw + x
			if x < 0 or z < 0 or x >= rw or z >= SettlementGrid.RH or grid.dry0[j] == 0:
				continue
			var dx: float = x * 2 + 1 - mx
			var dz: float = z * 2 + 1 - mz
			var r: float = Vector2(dx, dz).length()
			var cur: int = grid.lvl[j]
			var lv: int = -1
			if r <= rr:
				lv = top
			elif absf(atan2(dz, dx)) <= cut and r <= rr + cw:
				lv = base - 1
			elif r <= rr + ring:
				lv = maxi(cur, top - ceili((r - rr) / step_px))
			lv = clampi(lv, SettlementGrid.LVL_MIN, MapConst.LEVEL_COUNT - 1) if lv >= 0 else cur
			if lv != cur:
				grid.lvl[j] = lv
				n += 1
	return n

#MS:97-103 search with integer footprint px; returns the footprint top-left, or (-1, -1) when nothing fits.
static func ring_place(grid: SettlementGrid, x: int, z: int, w: int, d: int, _rng: MapRng) -> Vector2i:
	return _ring(grid, x, z, float(w), float(d))

#Rings d = 0..RING_MAX step 2 in JS order; footprint plus 1 cell dry, free, one nation, off rail_hard, span <= 2.
static func _ring(grid: SettlementGrid, x: int, z: int, fw: float, fd: float) -> Vector2i:
	for dd: int in range(0, RING_MAX + 1, RING_STEP):
		for dz: int in range(-dd, dd + 1, RING_STEP):
			var edge: bool = absi(dz) == dd
			for dx: int in range(-dd, dd + 1, RING_STEP if edge else maxi(2 * dd, 1)):
				var x0: int = ev(x + dx - fw / 2.0)
				var z0: int = ev(z + dz - fd / 2.0)
				if grid.rect_ok(x0 - 2, z0 - 2, x0 + ceili(fw) + 2, z0 + ceili(fd) + 2, -1, SPAN_MAX, 0):
					return Vector2i(x0, z0)
	return NONE

#MS:60 ev(): JS Math.round, then down to even.
static func ev(v: float) -> int:
	return (int(MapRng.jround(v)) >> 1) << 1

#Footprint px: the row's unrounded fw, fd, else w, d, else kits W, D times TEXEL_K (doubled for an exact landmark, MC:557).
static func dims(ss: Dictionary, row: Dictionary, kit: String, exact: bool) -> Vector2:
	if float(row.get("fw", 0)) > 0.0 and float(row.get("fd", 0)) > 0.0:
		return Vector2(float(row["fw"]), float(row["fd"]))
	if float(row.get("w", 0)) > 0.0 and float(row.get("d", 0)) > 0.0:
		return Vector2(float(row["w"]), float(row["d"]))
	var k: Dictionary = (ss.get("kits", {}) as Dictionary).get(kit, {})
	var s: float = MapConst.TEXEL_K * (2.0 if exact else 1.0)
	return Vector2(float(k.get("W", 0)) * s, float(k.get("D", 0)) * s)

static func _place(ctx: MapBakeContext, grid: SettlementGrid, ss: Dictionary, row: Dictionary, kind: String,
		els: Array[Dictionary], counts: Dictionary) -> void:
	var name: String = String(row.get("name", ""))
	var kit: String = String(row.get("kit", row.get("id", "")))
	var exact: bool = kind == "landmark" and bool(row.get("nf", false))
	var fp: Vector2 = dims(ss, row, kit, exact)
	var x: int = int(row.get("sx", row.get("x", 0)))
	var z: int = int(row.get("sz", row.get("z", 0)))
	if fp.x <= 0.0 or fp.y <= 0.0:
		ctx.log("BakeFortresses: no kit size for %s %s" % [kind, kit])
		return
	var x0: float = x - fp.x / 2.0
	var z0: float = z - fp.y / 2.0
	var level: int = 0
	if exact:
		level = _exact(grid, x, z, x0, z0, fp)
	else:
		var p: Vector2i = _ring(grid, x, z, fp.x, fp.y)
		if p == NONE:
			ctx.log("BakeFortresses: no spot for %s %s" % [kind, name])
			return
		x0 = p.x
		z0 = p.y
		var v: Array[int] = _claim(grid, p.x >> 1, p.y >> 1, ((p.x + ceili(fp.x) + 1) >> 1) - 1,
			((p.y + ceili(fp.y) + 1) >> 1) - 1, SettlementGrid.OCC_BLD)
		level = maxi(SettlementGrid.LVL_MIN, v[v.size() >> 1] if not v.is_empty() else 0)
	counts[kind] = int(counts[kind]) + 1
	_add(grid, els, String(row.get("id", kit)), kind, kit, name, x0 + fp.x / 2.0, z0 + fp.y, fp, exact, level)
	if kind != "castle":
		els.back()["keep"] = [floori(x0 / 2.0), floori(z0 / 2.0), ceili((x0 + fp.x) / 2.0) - 1, ceili((z0 + fp.y) / 2.0) - 1]

#MC:556-559: placed as given; base level at the 35% quantile; footprint and the 7 x 7 cell pit reserved.
static func _exact(grid: SettlementGrid, x: int, z: int, x0: float, z0: float, fp: Vector2) -> int:
	var v: Array[int] = _claim(grid, floori(x0 / 2.0), floori(z0 / 2.0), ceili((x0 + fp.x) / 2.0) - 1,
		ceili((z0 + fp.y) / 2.0) - 1, SettlementGrid.OCC_BLD)
	for dz: int in range(-3, 4):
		for dx: int in range(-3, 4):
			var j: int = grid.idx(x + dx * 2, z + 7 + dz * 2)
			if j >= 0 and grid.occ[j] == 0 and not grid.blocked(j):
				grid.occ[j] = SettlementGrid.OCC_RES
	return maxi(SettlementGrid.LVL_MIN, v[int(v.size() * 0.35)] if not v.is_empty() else 0)

#Cells a..b x c..d inclusive, clipped: free cells take code; returns the sorted level codes of every cell.
static func _claim(grid: SettlementGrid, a: int, c: int, b: int, d: int, code: int) -> Array[int]:
	var v: Array[int] = []
	for cz: int in range(maxi(0, c), mini(SettlementGrid.RH - 1, d) + 1):
		for cx: int in range(maxi(0, a), mini(SettlementGrid.RW - 1, b) + 1):
			var j: int = cz * SettlementGrid.RW + cx
			v.append(grid.lvl[j])
			if grid.occ[j] == 0 and not grid.blocked(j):
				grid.occ[j] = code
	v.sort()
	return v

#MC:562-565: bridge over the east cut, footprint plus 1 cell reserved; the mound itself is one element.
static func _mound_rows(grid: SettlementGrid, ss: Dictionary, m: Dictionary, els: Array[Dictionary]) -> void:
	if not m.has("base"):
		return
	var mx: int = int(m.get("x", 0))
	var mz: int = int(m.get("z", 0))
	var rr: int = int(m.get("r", 30))
	var name: String = String(m.get("name", ""))
	_add(grid, els, "mound_" + name, "mound", "", name, mx, mz + rr, Vector2(rr * 2, rr * 2), true, int(m["base"]))
	var kit: String = String(m.get("bridge", ""))
	if kit.is_empty():
		return
	var fw: float = float(m.get("cw", 10)) + 6.0
	var kd: float = float(((ss.get("kits", {}) as Dictionary).get(kit, {}) as Dictionary).get("D", BRIDGE_D))
	var fd: float = kd * MapConst.TEXEL_K
	var x0: int = mx + rr - 3
	var z0: float = mz - fd / 2.0
	_claim(grid, (x0 >> 1) - 1, floori(z0 / 2.0) - 1, ceili((x0 + fw) / 2.0), ceili((z0 + fd) / 2.0),
		SettlementGrid.OCC_BLD)
	var low: int = maxi(SettlementGrid.LVL_MIN, int(m["base"]) - 1)
	_add(grid, els, "mb_" + name, "bridge", kit, name, x0 + fw / 2.0, z0 + fd, Vector2(fw, fd), true, low)

static func _add(grid: SettlementGrid, els: Array[Dictionary], id: String, kind: String, kit: String, name: String,
		cx: float, sz: float, fp: Vector2, nf: bool, level: int) -> void:
	var x: int = int(MapRng.jround(cx))
	var z: int = int(MapRng.jround(sz))
	var j: int = grid.idx(x, z - maxi(1, int(fp.y / 2.0)))
	els.append({"id": id, "kind": kind, "kit": kit, "name": name, "x": x, "z": z, "w": ev(fp.x), "d": ev(fp.y),
		"nation": int(grid.nat[j]) if j >= 0 else 0, "nf": nf, "level": level})
