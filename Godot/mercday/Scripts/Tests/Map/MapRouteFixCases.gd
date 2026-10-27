class_name MapRouteFixCases extends RefCounted

const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const MASK: int = 63
const STATION_PX: float = 60.0
const RAIL_RUN_MIN: int = 4
const RAIL_RUN_MAX: int = 10
const KEYS: Array[String] = ["route_lines", "route_pairs", "route_raw", "bridge_list", "bridge_occ", "block_level",
	"settle_level", "route_level", "occupancy", "settle_owner", "river_mask", "rail_mask", "trail_mask"]
const GRIDS: Array[String] = ["occupancy", "settle_owner", "settle_level", "bridge_occ", "river_mask", "rail_mask",
	"trail_mask"]

static func run(res: Dictionary) -> void:
	_spur_case(res)
	_pad_case(res)
	_apron_case(res)
	_despike_case(res)
	_contrast_case(res)
	var ready: bool = true
	for key: String in KEYS:
		ready = MapTestFixtures.require_baked(res, key) and ready
	if not ready:
		return
	var g: Dictionary = _load()
	_bridge_case(res, g)
	_cliff_case(res, g)
	_manual_case(res)
	_rail_case(res, g)
	_rebuild_case(res)
	_junction_case(res)
static func _bytes(n: int, v: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(n)
	out.fill(v)
	return out

static func _div(a: int, b: int) -> int:
	return floori(float(a) / float(b))
static func _spur_case(res: Dictionary) -> void:
	var occ: PackedByteArray = _bytes(RW * RH, 0)
	var near: Array = [200.0, 200.0, 240.0, 200.0, 280.0, 200.0]
	var far: Array = [600.0, 600.0, 640.0, 600.0, 680.0, 600.0]
	var manual: PackedInt32Array = RouteSpurs.dead([{"pts": near, "manual": true}, {"pts": far}], PackedVector2Array(), occ)
	var plain: PackedInt32Array = RouteSpurs.dead([{"pts": near}, {"pts": far}], PackedVector2Array(), occ)
	var alone: PackedInt32Array = RouteSpurs.dead([{"pts": near, "manual": true}], PackedVector2Array(), occ)
	TestFixtures.check(res, "dead() keeps a manual line with both ends dead and drops the same line without the flag",
		manual == PackedInt32Array([1]) and plain == PackedInt32Array([0, 1]) and alone.is_empty(), str(manual) + str(plain))

#Deck block 2 along x cells 10..30 at level 8 inside a level 10 bank; the bridge ends sit at px 20 and 60.
static func _pad_case(res: Dictionary) -> void:
	var w: int = 40
	var lv: PackedByteArray = _bytes(w * w, 10)
	var block: PackedByteArray = _bytes(w * w, 0)
	for x: int in range(10, 31):
		for z: int in range(18, 23):
			lv[z * w + x] = 8
			block[z * w + x] = 2
	var rec: Dictionary = {"a": [20.0, 40.0], "b": [60.0, 40.0], "ux": 1.0, "uz": 0.0, "walk_level": 8}
	var pads: PackedInt32Array = PackedInt32Array()
	var n_pad: int = RouteApron.pad(lv, block, _bytes(w * w, 0), [rec], pads, w, w)
	var flat: bool = true
	for k: int in range(1, 7):
		for dz: int in range(-2, 3):
			flat = flat and lv[(20 + dz) * w + 10 - k] == 8 and lv[(20 + dz) * w + 30 + k] == 8
	RouteApron.apron(lv, pads, block, _bytes(w * w, 0), _bytes(w * w, 0), _bytes(w * w, RouteApron.FAR), w, w)
	var graded: bool = true
	for j: int in w * w:
		if block[j] != 0:
			continue
		var d: int = 99
		for p: int in pads:
			d = mini(d, maxi(absi(p % w - j % w), absi(_div(p, w) - _div(j, w))))
		var cap: int = 8 + ceili(float(maxi(0, d - RouteApron.APRON_FLAT)) / float(RouteApron.APRON_GRADE))
		graded = graded and lv[j] >= 8 and (lv[j] == 10 if d > RouteApron.APRON_REACH else lv[j] <= cap)
	TestFixtures.check(res, "pad: end cells equal walk_level and the bank rises at most 1 per APRON_GRADE cells",
		n_pad > 0 and flat
		and graded, "%d pad cells" % n_pad)

static func _apron_case(res: Dictionary) -> void:
	var w: int = 30
	var h: int = 20
	var lv: PackedByteArray = _bytes(w * h, 10)
	var block: PackedByteArray = _bytes(w * h, 0)
	var seeds: PackedInt32Array = PackedInt32Array()
	for x: int in range(2, 28):
		seeds.append(10 * w + x)
	lv[11 * w + 10] = 11
	lv[11 * w + 14] = 7
	block[11 * w + 14] = 1
	lv[12 * w + 20] = 2
	block[12 * w + 20] = 1
	lv[11 * w + 20] = 8
	lv[11 * w + 24] = 8
	var first: int = RouteApron.apron(lv, seeds, block, _bytes(w * h, 0), _bytes(w * h, 0), _bytes(w * h, RouteApron.FAR), w, h)
	var again: int = RouteApron.apron(lv, seeds, block, _bytes(w * h, 0), _bytes(w * h, 0), _bytes(w * h, RouteApron.FAR), w, h)
	TestFixtures.check(res, "apron levels a shoulder bump within APRON_FLAT and raises a free cell", lv[11 * w + 10] == 10
		and lv[11 * w + 24] == 10, "%d cells" % first)
	TestFixtures.check(res, "apron never raises a blocked cell or a cell next to wet",
		lv[11 * w + 14] == 7 and lv[11 * w + 20] == 8
		and lv[12 * w + 20] == 2, "")
	TestFixtures.check(res, "a second apron run changes 0 cells", first > 0 and again == 0, str(again))

static func _despike_case(res: Dictionary) -> void:
	var w: int = 14
	var lv: PackedByteArray = _bytes(w * w, 10)
	var block: PackedByteArray = _bytes(w * w, 0)
	var dist: PackedByteArray = _bytes(w * w, RouteApron.FAR)
	lv[5 * w + 5] = 11
	lv[10 * w + 3] = 11
	block[10 * w + 3] = 1
	dist[3 * w + 11] = 1
	lv[3 * w + 11] = 11
	for z: int in range(9, 11):
		for x: int in range(8, 11):
			lv[z * w + x] = 11
	var r: Vector2i = RouteApron.despike(lv, block, _bytes(w * w, 0), _bytes(w * w, 0), dist, w, w)
	var ridge: bool = true
	for z: int in range(9, 11):
		for x: int in range(8, 11):
			ridge = ridge and lv[z * w + x] == 11
	TestFixtures.check(res, "despike lowers a lone 1-level pillar to the upper median", lv[5 * w + 5] == 10 and r.x == 1,
		str(r))
	TestFixtures.check(res, "despike keeps a 2x3 ridge, a blocked pillar and a pillar within APRON_FLAT", ridge
		and lv[10 * w + 3] == 11 and lv[3 * w + 11] == 11, "")
	var again: Vector2i = RouteApron.despike(lv, block, _bytes(w * w, 0), _bytes(w * w, 0), dist, w, w)
	TestFixtures.check(res, "despike is at a fixpoint within SPIKE_PASSES passes",
		r.y <= RouteApron.SPIKE_PASSES and again.x == 0,
		str(again))

static func _contrast_case(res: Dictionary) -> void:
	var idx: PackedByteArray = PackedByteArray([0, 3, 0, 0])
	var trail: PackedByteArray = PackedByteArray([0, RoutePaint.STONE, 0, 0])
	var slots: Dictionary = {"trail:3:base": 10, "trail:3:bright": 11}
	var out: Array[int] = []
	for hex: String in ["#c8beb4", "#3c3c3c", ""]:
		var pick: PackedByteArray = idx.duplicate()
		var table: Dictionary = slots.duplicate()
		if not hex.is_empty():
			table["hex"] = {hex: 3}
		RouteTrailColor.apply(pick, trail, idx, table, 4)
		out.append(pick[1])
	TestFixtures.check(res, "low-contrast bright pick returns the base slot; others keep bright",
		out[0] == 10 and out[1] == 11 and out[2] == 11 and RouteTrailColor.MIN_CONTRAST == 20.0, str(out))

static func _load() -> Dictionary:
	var g: Dictionary = {}
	for key: String in GRIDS + ["block_level", "route_level"]:
		g[key] = MapTestFixtures.baked_bytes(key)
	g["base"] = MapData.merge_levels(g["block_level"], g["settle_level"])
	g["final"] = MapData.merge_levels(g["base"], g["route_level"])
	var ter: PackedByteArray = PackedByteArray()
	for code: int in MASK + 1:
		ter.append(clampi(RouteGrid.terrace_of(code), 0, 255))
	g["ter"] = ter
	return g

static func _at(g: Dictionary, key: String, j: int) -> int:
	return (g[key] as PackedByteArray)[j]

#RouteRamp block rule plus settle_level; end pad cells (bridge_occ 2) count as free when pad_ok.
static func _blocked(g: Dictionary, j: int, pad_ok: bool) -> bool:
	var o: int = _at(g, "occupancy", j)
	var deck: int = _at(g, "bridge_occ", j)
	return (o >= 1 and o <= 3) or _at(g, "settle_owner", j) != 0 or _at(g, "settle_level", j) != 0 \
		or (_at(g, "base", j) & MASK) < MapConst.LEVEL_SHORE or _at(g, "river_mask", j) != 0 \
		or _at(g, "rail_mask", j) == 2 or deck == 1 or (deck == 2 and not pad_ok)

#Cell of the pad sample d px behind end e (0 = a, 1 = b) and w px across, as RouteApron.pad computes it.
static func _spot(rec: Dictionary, e: int, d: int, w: int) -> int:
	var p: Array = rec["a"] if e == 0 else rec["b"]
	var s: float = -1.0 if e == 0 else 1.0
	var ux: float = float(rec["ux"])
	var uz: float = float(rec["uz"])
	var cx: int = floori(float(p[0]) + s * ux * d - uz * w + 0.5) >> 1
	var cz: int = floori(float(p[1]) + s * uz * d + ux * w + 0.5) >> 1
	return -1 if cx < 0 or cz < 0 or cx >= RW or cz >= RH else cz * RW + cx

#Consecutive distinct cells along a line, -1 for off-grid points and a closing -1.
static func _cells(ln: Dictionary) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var pts: Array = ln["pts"]
	for k: int in range(0, pts.size() - 1, 2):
		var cx: int = int(MapRng.jround(float(pts[k]))) >> 1
		var cz: int = int(MapRng.jround(float(pts[k + 1]))) >> 1
		var j: int = -1 if cx < 0 or cz < 0 or cx >= RW or cz >= RH else cz * RW + cx
		if out.is_empty() or out[out.size() - 1] != j:
			out.append(j)
	out.append(-1)
	return out

static func _bridge_case(res: Dictionary, g: Dictionary) -> void:
	var list: Array = MapTestFixtures.baked_json("bridge_list")["bridges"]
	var want: Dictionary = {}
	for rec: Variant in list:
		var wl: int = int((rec as Dictionary)["walk_level"])
		for e: int in 2:
			for d: int in range(-RouteApron.PAD_ONTO, RouteApron.PAD_LEN + 1):
				for w: int in range(-RouteApron.PAD_HALF, RouteApron.PAD_HALF + 1):
					var j: int = _spot(rec, e, d, w)
					want[j] = maxi(int(want.get(j, -1)), wl)
	var checked: int = 0
	var bad: Array[String] = []
	for rec: Variant in list:
		for e: int in 2:
			for k: int in range(1, 7):
				for across: int in range(-2, 3):
					var j: int = _spot(rec, e, 2 * k, 2 * across)
					if j < 0 or _blocked(g, j, true):
						continue
					checked += 1
					if (_at(g, "final", j) & MASK) != int(want[j]):
						bad.append("%s %s k%d" % [(rec as Dictionary)["id"], "ab"[e], k])
	TestFixtures.check(res, "every bridge end: cells 1..6 behind, +-2 across, unblocked and equal walk_level",
		checked > list.size()
		and bad.is_empty(), "%d checked, bad %s" % [checked, bad.slice(0, 6)])

static func _cliff_case(res: Dictionary, g: Dictionary) -> void:
	var ter: PackedByteArray = g["ter"]
	var seen: Dictionary = {}
	var bad: int = 0
	for ln: Variant in MapTestFixtures.baked_json("route_lines")["lines"]:
		for j: int in _cells(ln):
			if j < 0 or seen.has(j) or _blocked(g, j, true):
				continue
			seen[j] = true
			var t: int = ter[_at(g, "final", j) & MASK]
			var x: int = j % RW
			var z: int = _div(j, RW)
			for k: int in 9:
				var nx: int = x + k % 3 - 1
				var nz: int = z + _div(k, 3) - 1
				if nx < 0 or nz < 0 or nx >= RW or nz >= RH or k == 4:
					continue
				var nb: int = nz * RW + nx
				if not _blocked(g, nb, true) and ter[_at(g, "final", nb) & MASK] - t >= 2:
					bad += 1
					break
	TestFixtures.check(res, "no unblocked trail centre cell has an unblocked 8-neighbour 2+ terraces higher",
		not seen.is_empty()
		and bad == 0, "%d centre cells, %d cliffs" % [seen.size(), bad])

static func _manual_case(res: Dictionary) -> void:
	var rp: Dictionary = MapTestFixtures.baked_json("route_pairs")
	var have: Dictionary = {}
	var on: Dictionary = {}
	for raw: Variant in MapTestFixtures.baked_json("route_raw")["runs"]:
		have[int((raw as Dictionary).get("pair", -1))] = true
		for c: Variant in (raw as Dictionary)["cells"]:
			on[int(c)] = true
	var manual: int = 0
	var unrun: int = 0
	for i: int in (rp["pairs"] as Array).size():
		var p: Dictionary = rp["pairs"][i]
		if bool(p.get("manual", false)):
			manual += 1
			unrun += 0 if have.has(i) or _on_net(on, rp["nodes"][int(p["a"])]) and _on_net(on, rp["nodes"][int(p["b"])]) else 1
	var kept: int = 0
	for ln: Variant in MapTestFixtures.baked_json("route_lines")["lines"]:
		kept += 1 if bool((ln as Dictionary).get("manual", false)) else 0
	TestFixtures.check(res, "every manual pair has a route_raw run or both ends on the net; manual lines >= manual pairs",
		manual > 0
		and unrun == 0 and kept >= manual, "%d manual pairs, %d without a run, %d manual lines" % [manual, unrun, kept])

#True when a route_raw cell lies within RouteTrace.MANUAL_SNAP_CELLS of node n: its pair then routes on earlier runs.
static func _on_net(on: Dictionary, n: Dictionary) -> bool:
	var r: int = RouteTrace.MANUAL_SNAP_CELLS
	for k: int in (2 * r + 1) * (2 * r + 1):
		if on.has(((int(n["z"]) >> 1) + _div(k, 2 * r + 1) - r) * RW + (int(n["x"]) >> 1) + k % (2 * r + 1) - r):
			return true
	return false

static func _rail_case(res: Dictionary, g: Dictionary) -> void:
	var stations: PackedVector2Array = PackedVector2Array()
	for n: Variant in MapTestFixtures.baked_json("route_pairs")["nodes"]:
		if String((n as Dictionary).get("kind", "")) == "station":
			stations.append(Vector2(float(n["x"]), float(n["z"])))
	var far: int = 0
	var total: int = 0
	for ln: Variant in MapTestFixtures.baked_json("route_lines")["lines"]:
		var gap: int = 0
		var bed: int = 0
		var at_station: bool = false
		for j: int in _cells(ln):
			if j >= 0 and _at(g, "trail_mask", j) == RoutePaint.NONE and _at(g, "rail_mask", j) == 2:
				bed = _bed(g, j) if gap == 0 else maxi(bed, _bed(g, j))
				gap += 1
				for s: Vector2 in stations:
					at_station = at_station or Vector2(2 * (j % RW), 2 * _div(j, RW)).distance_to(s) <= STATION_PX
				continue
			if gap - bed >= RAIL_RUN_MIN:
				total += 1
				far += 0 if at_station else 1
			gap = 0
			at_station = false
	TestFixtures.check(res, "rail gap runs 4+ cells longer than the bed crossing outside stations number at most 10",
		stations.size() > 0 and far <= RAIL_RUN_MAX, "%d outside, %d in all" % [far, total])

#Bed crossing width at j: the shortest run of rail_mask 2 cells through j along the grid and diagonal axes.
static func _bed(g: Dictionary, j: int) -> int:
	var best: int = RW
	for d: int in [1, RW, RW + 1, RW - 1]:
		var n: int = 1
		for s: int in [d, -d]:
			var k: int = j + s
			while k >= 0 and k < RW * RH and _at(g, "rail_mask", k) == 2:
				n += 1
				k += s
		best = mini(best, n)
	return best

static func _rebuild_case(res: Dictionary) -> void:
	var ctx: MapBakeContext = MapTestFixtures.MemoryCtx.new()
	var step: RouteRamp = RouteRamp.new()
	var ok1: bool = step.run(ctx)
	var first: PackedByteArray = (ctx.get_image("route_level") as Image).get_data()
	var ok2: bool = step.run(ctx)
	var second: PackedByteArray = (ctx.get_image("route_level") as Image).get_data()
	TestFixtures.check(res, "route_level rebuilt twice in one run gives identical bytes", ok1 and ok2 and not ctx.failed
		and first == second and first != _bytes(first.size(), 0), "%d bytes" % first.size())

static func _junction_case(res: Dictionary) -> void:
	var net: RouteNetwork = RouteNetwork.load_baked()
	var all: Array = net.nodes if net != null else []
	var bad: Array[String] = []
	var checked: int = 0
	var hi: float = 0.0
	var flat: Vector3 = Vector3(1.0, 0.0, 1.0)
	for n: RouteNode in all:
		if n.kind != RouteNode.Kind.JUNCTION: continue
		checked += 1
		var seen: Dictionary = {}
		for eid: int in n.edge_ids:
			var c: Curve3D = net.edge(eid).curve
			for side: int in 2:
				if n.id != (net.edge(eid).a if side == 0 else net.edge(eid).b): continue
				var p1: Vector3 = (c.get_point_position(clampi(side * (c.point_count - 3) + 1, 0, c.point_count - 1)) - n.pos) * flat
				var p0: Vector3 = (c.get_point_position(maxi(side * (c.point_count - 1), 0)) - n.pos) * flat
				var key: Vector2i = Vector2i(roundi(p1.x * 1000.0), roundi(p1.z * 1000.0))
				hi = maxf(hi, p1.length())
				if c.point_count < 2 or p0.length() > 1e-3 or p1.length() <= 1e-3 or seen.has(key): bad.append("n%d e%d" % [n.id, eid])
				seen[key] = true
	TestFixtures.check(res, "every JUNCTION edge end is the node point and no two incident edges share the next point",
		net != null and checked > 0 and bad.is_empty(), "%d nodes, adjacent max %.3f, bad %s" % [checked, hi, bad.slice(0, 6)])
