class_name MapRouteApronCases extends RefCounted
#Padstep cases (#889, R6 D1): U23 on a synthetic level grid, B22 on the baked final levels at br_s1_4 end b.

const RW: int = MapConst.BLOCKS_X
const MASK: int = 63
const END_B: Vector2i = Vector2i(1622, 507)
const RADIUS: int = 10
const KEYS: Array[String] = ["block_level", "settle_level", "route_level", "sea_frac", "river_mask"]

static func run(res: Dictionary) -> void:
	_padstep_case(res)
	var ready: bool = true
	for key: String in KEYS:
		ready = MapTestFixtures.require_baked(res, key) and ready
	if ready:
		_end_case(res)

#40x20 cells at code L + 2 with one end pad at walk level L (end b is off the grid). One-sample lines put line cell A
#(L + 2) 2 cells past the pad, B (L + 1) 2 cells before it and C (L + 2) beyond APRON_REACH.
static func _padstep_case(res: Dictionary) -> void:
	var w: int = 40
	var h: int = 20
	var l: int = 8
	var ax: int = 24
	var az: int = 20
	var lv: PackedByteArray = PackedByteArray()
	lv.resize(w * h)
	lv.fill(l + 2)
	var zero: PackedByteArray = lv.duplicate()
	zero.fill(0)
	var x0: int = (ax - RouteApron.PAD_LEN) >> 1
	var x1: int = (ax + RouteApron.PAD_ONTO) >> 1
	var row: int = az >> 1
	var a: int = row * w + x1 + 2
	var b: int = row * w + x0 - 2
	var c: int = row * w + x1 + RouteApron.APRON_REACH + 8
	lv[b] = l + 1
	var lines: Array = []
	for j: int in [a, b, c]:
		lines.append({"pts": [float(j % w * 2), float(row * 2)]})
	var rec: Dictionary = {"a": [float(ax), float(az)], "b": [999.0, float(az)], "ux": 1.0, "uz": 0.0, "walk_level": l}
	var ap: PackedInt32Array = RouteApron.apply(lv, lines, zero, zero, zero, [rec], w, h)
	var n: int = ap[4] if ap.size() == 5 else -1
	TestFixtures.check(res, "U23 padstep drops 2+ line cells near a pad", n == 1 and lv[a] == l,
		"padstep %d, cell A at %d" % [n, lv[a]])
	TestFixtures.check(res, "U23 padstep keeps a 1-step line cell in reach and a 2-step one beyond it as seeds",
		lv[b] == l + 1 and lv[c] == l + 2, "B at %d, C at %d" % [lv[b], lv[c]])
	var pads: PackedInt32Array = PackedInt32Array()
	for z: int in range((az - RouteApron.PAD_HALF) >> 1, ((az + RouteApron.PAD_HALF) >> 1) + 1):
		for x: int in range(x0, x1 + 1):
			pads.append(z * w + x)
	var reach: Dictionary = RouteApron.pad_reach(lv, pads, w, h)
	var rl: PackedByteArray = reach["level"]
	var rd: PackedByteArray = reach["dist"]
	var t: int = RouteGrid.terrace_of(l) + 1
	var edge: int = row * w + x1 + RouteApron.APRON_REACH
	TestFixtures.check(res, "U23 pad_reach gives the pad terrace + 1 out to APRON_REACH cells and 0 beyond", rl[a] == t
		and rd[a] == 2 and rl[b] == t and rl[edge] == t and rd[edge] == RouteApron.APRON_REACH and rl[edge + 1] == 0
		and rl[c] == 0, "A %d/%d, edge %d/%d, beyond %d" % [rl[a], rd[a], rl[edge], rd[edge], rl[edge + 1]])

#Every 8-neighbour pair of dry cells inside the 21x21 window at br_s1_4 end b differs by under 2 terraces.
static func _end_case(res: Dictionary) -> void:
	var lv: PackedByteArray = MapData.merge_levels(MapData.merge_levels(_grid("block_level"), _grid("settle_level")),
		_grid("route_level"))
	var sea: PackedByteArray = _grid("sea_frac")
	var river: PackedByteArray = _grid("river_mask")
	var pairs: int = 0
	var bad: Array[String] = []
	for z: int in range(END_B.y - RADIUS, END_B.y + RADIUS + 1):
		for x: int in range(END_B.x - RADIUS, END_B.x + RADIUS + 1):
			for nb: Vector2i in [Vector2i(x + 1, z), Vector2i(x - 1, z + 1), Vector2i(x, z + 1), Vector2i(x + 1, z + 1)]:
				if absi(nb.x - END_B.x) > RADIUS or nb.y > END_B.y + RADIUS:
					continue
				var t: int = _dry_terrace(lv, sea, river, z * RW + x)
				var u: int = _dry_terrace(lv, sea, river, nb.y * RW + nb.x)
				if t >= 0 and u >= 0:
					pairs += 1
					if absi(t - u) >= 2:
						bad.append("(%d,%d)-(%d,%d) %d/%d" % [x, z, nb.x, nb.y, t, u])
	TestFixtures.check(res, "B22 no cliff at br_s1_4 end b", pairs > 0 and bad.is_empty(),
		"%d dry pairs, cliffs %s" % [pairs, bad.slice(0, 6)])

#Terrace of cell j, or -1 when it is not dry (sea_frac byte >= 128, river_mask set or below LEVEL_SHORE).
static func _dry_terrace(lv: PackedByteArray, sea: PackedByteArray, river: PackedByteArray, j: int) -> int:
	var code: int = lv[j] & MASK
	return -1 if sea[j] >= 128 or river[j] != 0 or code < MapConst.LEVEL_SHORE else RouteGrid.terrace_of(code)

static func _grid(key: String) -> PackedByteArray:
	return SettlementGrid.bytes_of(load(MapData.BAKED_DIR + key + ".res") as Image)
