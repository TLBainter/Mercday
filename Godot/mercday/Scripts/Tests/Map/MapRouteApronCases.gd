class_name MapRouteApronCases extends RefCounted
#Padstep and cap cases on synthetic level grids, then the baked final levels around both ends of every bridge.

const RW: int = MapConst.BLOCKS_X
const MASK: int = 63
const END_B: Vector2i = Vector2i(1622, 507)
const RADIUS: int = 10
const KEYS: Array[String] = ["block_level", "settle_level", "route_level", "sea_frac", "river_mask", "bridge_list"]

static func run(res: Dictionary) -> void:
	_padstep_case(res)
	_cap_case(res)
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
	TestFixtures.check(res, "padstep drops 2+ line cells near a pad", n == 1 and lv[a] == l,
		"padstep %d, cell A at %d" % [n, lv[a]])
	TestFixtures.check(res, "padstep keeps a 1-step line cell in reach and a 2-step one beyond it as seeds",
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
	TestFixtures.check(res, "pad_reach gives the pad terrace + 1 out to APRON_REACH cells and 0 beyond", rl[a] == t
		and rd[a] == 2 and rl[b] == t and rl[edge] == t and rd[edge] == RouteApron.APRON_REACH and rl[edge + 1] == 0
		and rl[c] == 0, "A %d/%d, edge %d/%d, beyond %d" % [rl[a], rd[a], rl[edge], rd[edge], rl[edge + 1]])

#30x20 cells at code 10, a trail line at 12 on row 10, wet cells on row 6 (row 7 near wet), a blocked rail bed run on
#row 12 and a settle-held run on row 13. After apron, despike and unstep no raised cell stands 2+ terraces above a dry
#8-neighbour that ended at or below its own level.
static func _cap_case(res: Dictionary) -> void:
	var w: int = 30
	var h: int = 20
	var lv: PackedByteArray = PackedByteArray()
	lv.resize(w * h)
	lv.fill(10)
	var block: PackedByteArray = PackedByteArray()
	block.resize(w * h)
	var zero: PackedByteArray = block.duplicate()
	var settle: PackedByteArray = block.duplicate()
	var pts: Array = []
	for x: int in range(2, 28):
		lv[10 * w + x] = 12
		pts.append_array([float(x * 2), 20.0])
	for x: int in range(3, 9):
		lv[6 * w + x] = 1
		block[6 * w + x] = 1
	for x: int in range(12, 18):
		block[12 * w + x] = 1
	for x: int in range(21, 26):
		settle[13 * w + x] = 11
	var before: PackedByteArray = lv.duplicate()
	var lines: Array = [{"pts": pts}]
	RouteApron.apply(lv, lines, block, settle, zero, [], w, h)
	RouteRamp._unstep(lv, lines, block, settle, [], w, h)
	var raised: int = 0
	var bad: Array[String] = []
	for j: int in w * h:
		if lv[j] <= before[j]:
			continue
		raised += 1
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var x: int = j % w + dx
				var z: int = floori(float(j) / float(w)) + dz
				var nb: int = z * w + x
				if x < 0 or z < 0 or x >= w or z >= h or lv[nb] > before[nb] or lv[nb] < MapConst.LEVEL_SHORE:
					continue
				if RouteGrid.terrace_of(lv[j]) - RouteGrid.terrace_of(lv[nb]) >= 2:
					bad.append("(%d,%d) %d over %d" % [j % w, floori(float(j) / float(w)), lv[j], lv[nb]])
	TestFixtures.check(res, "no raised cell stands 2+ terraces above a near-wet, blocked or held neighbour",
		raised > 0 and bad.is_empty() and lv[7 * w + 5] == 10 and lv[8 * w + 5] == 11 and lv[11 * w + 14] == 11
		and lv[12 * w + 23] == 11 and lv[9 * w + 5] == 12, "%d raised, near wet %d/%d, rail %d, held %d, bad %s"
		% [raised, lv[7 * w + 5], lv[8 * w + 5], lv[11 * w + 14], lv[12 * w + 23], bad.slice(0, 6)])

#Inside the 21x21 window at each end of every bridge no cell the route overlay raised, outside the pad footprint, stands
#2+ terraces above a dry 8-neighbour left at or below its own level (shore cells skipped: the next dry code is 2 up).
#Every 8-neighbour pair of dry cells inside the window at br_s1_4 end b differs by under 2 terraces.
static func _end_case(res: Dictionary) -> void:
	var settle: PackedByteArray = MapTestFixtures.baked_bytes("settle_level")
	var base: PackedByteArray = MapData.merge_levels(MapTestFixtures.baked_bytes("block_level"), settle)
	var lv: PackedByteArray = MapData.merge_levels(base, MapTestFixtures.baked_bytes("route_level"))
	var sea: PackedByteArray = MapTestFixtures.baked_bytes("sea_frac")
	var river: PackedByteArray = MapTestFixtures.baked_bytes("river_mask")
	var bridges: Array = MapTestFixtures.baked_json("bridge_list").get("bridges", [])
	var free: PackedByteArray = PackedByteArray()
	free.resize(lv.size())
	var pads: PackedInt32Array = PackedInt32Array()
	RouteApron.pad(base.duplicate(), free, settle, bridges, pads, RW, MapConst.BLOCKS_Y)
	var held: Dictionary = {}
	for j: int in pads:
		held[j] = true
	var ends: int = 0
	var steps: Dictionary = {}
	for rec_v: Variant in bridges:
		for key: String in ["a", "b"]:
			var p: Array = (rec_v as Dictionary)[key]
			var c: int = BridgeFit.cell(float(p[0]), float(p[1]), RW, MapConst.BLOCKS_Y)
			if c < 0:
				continue
			ends += 1
			for dz: int in range(-RADIUS, RADIUS + 1):
				for dx: int in range(-RADIUS, RADIUS + 1):
					var j: int = c + dz * RW + dx
					var t: int = _dry_terrace(lv, sea, river, j)
					if t < 0 or held.has(j) or t <= RouteGrid.terrace_of(base[j] & MASK):
						continue
					for q: int in [-RW - 1, -RW, -RW + 1, -1, 1, RW - 1, RW, RW + 1]:
						var u: int = _dry_terrace(lv, sea, river, j + q)
						if (lv[j + q] & MASK) > MapConst.LEVEL_SHORE and u >= 0 and t - u >= 2 \
								and u <= RouteGrid.terrace_of(base[j + q] & MASK):
							steps["(%d,%d) %d over %d" % [j % RW, floori(float(j) / float(RW)), t, u]] = true
	TestFixtures.check(res, "no route-raised cell stands 2+ terraces above an unraised dry neighbour at any bridge end",
		ends > 0 and ends == 2 * bridges.size() and steps.is_empty(), "%d ends, steps %s" % [ends, steps.keys().slice(0, 6)])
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
	TestFixtures.check(res, "no cliff at br_s1_4 end b", pairs > 0 and bad.is_empty(),
		"%d dry pairs, cliffs %s" % [pairs, bad.slice(0, 6)])

#Terrace of cell j, or -1 when it is not dry (sea_frac byte >= 128, river_mask set or below LEVEL_SHORE).
static func _dry_terrace(lv: PackedByteArray, sea: PackedByteArray, river: PackedByteArray, j: int) -> int:
	var code: int = lv[j] & MASK
	return -1 if sea[j] >= 128 or river[j] != 0 or code < MapConst.LEVEL_SHORE else RouteGrid.terrace_of(code)
