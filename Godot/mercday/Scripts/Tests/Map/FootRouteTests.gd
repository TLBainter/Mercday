class_name FootRouteTests extends RefCounted
#FootCost prices, WalkGround terraces and blocks, and GridWalkSearch exactness, detours and walls on small grids, then
#search times and RouteMeasure foot legs on the baked map.
#Run: godot --headless --path . -- --foot-route-tests

const SIDE: int = 40
const FLAT_CODE: int = 6
const RAIL_NEAR: int = 1
const RANDOM_SIDE: int = 18
const RANDOM_WINDOWS: int = 20
const RANDOM_SEED: int = 4111
const MAP_SPANS: PackedInt32Array = [64, 128]
const MAP_BOUND_MS: float = 60000.0
const MAP_ORIGINS: Array[Vector2i] = [Vector2i(1424, 740), Vector2i(1100, 600), Vector2i(1800, 900),
	Vector2i(900, 1000), Vector2i(2100, 500)]
const EPS: float = 1.0e-6
const CATALOG_TARGETS: int = 24
#The nearest OFF_TARGETS catalog targets moved by OFF_OFFSET px give the off-network points of the ratio check.
const OFF_TARGETS: int = 8
const OFF_OFFSET: Vector2 = Vector2(9.0, -7.0)
#Relative tolerance between the search cost and w re-priced in single precision.
const COST_TOL: float = 1.0e-4
#Catalog target pairs searched with a bound just above and just below their optimum cost.
const BOUND_PAIRS: int = 20
const BOUND_ABOVE: float = 1.01
const BOUND_BELOW: float = 0.99
#Least minutes of the entry walk the limit cases use, so a limit of 0 surely cuts it.
const WALK_LIMIT_MIN: int = 2
const WESTVILLE: Vector2 = Vector2(1647, 1874)
const MARRIGWANI: Vector2 = Vector2(1247, 1317)
const GATE_ROAD_KM: float = 1706.0
const GATE_BOTH_KM: float = 1044.5
#End to end foot walk with every gate closed.
const GATE_VALLEY_KM: float = 1477.2
const GATE_BUERN_KM: float = 1571.1
const GATE_MILIIM_KM: float = 1606.4
#Caravan rate km of the caravan route between the same two points; the walk ground never enters it.
const CARAVAN_ROAD_KM: float = 1706.0
const SCAR: Vector2 = Vector2(1545, 1521)
const RIDGE_MPEVAN: Vector2 = Vector2(1035, 1403)
#Route passes: pops of a parked search per pass or advance, the call cap of one passed trip, the trip of the pass
#checks and the PARK_TRIPS trip table rows searched by passes on the frame budget.
const PARK_POPS: int = 250
#Pops of each advance in the pop limit check, small enough that one search stage takes several advances.
const PARK_STEP_POPS: int = 20
const PARK_CALLS: int = 1000000
const PARK_BUDGET_USEC: int = FrameSlicer.BUDGET_USEC
const PARK_MODE: String = "caravan"
const PARK_SCAR: String = "Effarswyd impact scar"
const PARK_RIDGE: String = "Ridge Mpevan mountains"
const PARK_OTHER: String = "Marrigwani city"
const PARK_TRIPS: int = 12
const DIVINE: Vector2 = Vector2(1899, 1573)
const GATE_TOL: float = 0.01
#Bare rail bed blocks outside the crossing points that the map rail case samples.
const MAP_BEDS: int = 400
const GATE_WINDOW: int = 40
const MIX_SIDE: int = 10
const MIX_SEED: int = 2203
const CLIFF_CODE: int = 30
const REF_SIDE: int = 48
const REF_PAIRS: int = 200
const REF_SEED: int = 5309
const PIECE_CASES: int = 60
const PIECE_POPS: PackedInt32Array = [1, 7, 250]
const SPLIT_W: int = 200
const SPLIT_H: int = 100
const SPLIT_GAP: int = 186
const GATE_BUERN: String = "wall_gate_buern"
const GATE_MILIIM: String = "wall_gate_miliim"
#Test ground of the narrow miss cases: a wall across x NARROW_WALL_X with one gap at y NARROW_GAP_Y, inside the wide
#window of the ends NARROW_A and NARROW_B and outside their narrow one.
const NARROW_SIDE: int = 160
const NARROW_WALL_X: int = 80
const NARROW_GAP_Y: int = 30
const NARROW_A: Vector2i = Vector2i(60, 80)
const NARROW_B: Vector2i = Vector2i(100, 80)
const NARROW_LIMIT: int = 1000000
const NARROW_BOUND_LIMIT: int = 1
const NARROW_SUBCASES: int = 3
const CHAIN_SIDE: int = 320
const CHAIN_P: Vector2i = Vector2i(60, 160)
const CHAIN_Q: Vector2i = Vector2i(260, 160)
const CHAIN_REACH: int = 30
const CHAIN_ROAD_SHARE: float = 0.5
const HALL_LISTS: int = 8
const HALL_MILIIM: String = "Miliim"
#Halls of the bounded list cases ("" is the default site, else the first site of the nation) and 12 targets of each.
const BOUND_HALLS: PackedStringArray = ["Miliim", "", "Vaernebo", "Zukei"]
const BOUND_TARGETS: Array = [
	[Vector2(1731.0, 957.0), Vector2(1637.0, 1075.0), Vector2(1439.0, 939.0), Vector2(1655.0, 893.0),
		Vector2(1329.0, 1419.0), Vector2(1009.0, 967.0), Vector2(1821.0, 1253.0), Vector2(1340.0, 972.0),
		Vector2(1821.0, 1253.0), Vector2(1291.0, 1409.0), Vector2(1656.0, 1202.0), Vector2(1009.0, 967.0)],
	[Vector2(3281.0, 1453.0), Vector2(2995.0, 1117.0), Vector2(3231.0, 1557.0), Vector2(2897.0, 1119.0),
		Vector2(3193.0, 1321.0), Vector2(3461.0, 1573.0), Vector2(3039.0, 1027.0), Vector2(3303.0, 1228.0),
		Vector2(3197.0, 1549.0), Vector2(3185.0, 1293.0), Vector2(3211.0, 1299.0), Vector2(2911.0, 1125.0)],
	[Vector2(1415.0, 877.0), Vector2(1399.0, 865.0), Vector2(1429.0, 881.0), Vector2(1395.0, 867.0),
		Vector2(1429.0, 881.0), Vector2(1775.0, 1003.0), Vector2(1294.0, 853.0), Vector2(1435.0, 871.0),
		Vector2(1435.0, 871.0), Vector2(1403.0, 861.0), Vector2(1401.0, 859.0), Vector2(1391.0, 869.0)],
	[Vector2(4207.0, 1899.0), Vector2(4273.0, 1435.0), Vector2(4775.0, 1015.0), Vector2(3965.0, 1915.0),
		Vector2(4459.0, 1761.0), Vector2(4405.0, 1459.0), Vector2(4383.0, 1791.0), Vector2(4167.0, 1269.0),
		Vector2(4323.0, 1329.0), Vector2(4397.0, 1649.0), Vector2(4389.0, 1683.0), Vector2(4789.0, 1031.0)],
]
#The two Miliim targets whose target side walks reach the farthest nodes, and the most cells one search may close.
const MILIIM_SLOW: Array[Vector2] = [Vector2(1329.0, 1419.0), Vector2(1291.0, 1409.0)]
const CLOSED_BAR: int = 5000
#Floors (km) under which a walk whose total equals the best must still be found.
const EQUAL_FLOORS: PackedFloat64Array = [0.0, 0.1, 123.456789, 98765.4321]
#Share of the unbounded search cost used as a low bound that stops a search after more than PARK_POPS pops.
const LOW_SHARE: float = 0.6


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_narrow_miss(res)
	_case_walk_bounds(res)
	_case_prices(res)
	_case_step_mult(res)
	_case_ground_steps(res)
	_case_reference_pairs(res)
	_case_pieces(res)
	_case_terraces(res)
	_case_blocks(res)
	_case_rail_bed(res)
	_case_cliff_step(res)
	_case_cliff_detour(res)
	_case_ridge(res)
	_case_brute_force(res)
	_case_one_way(res)
	_case_wall(res)
	_case_rerated_copies(res)
	_case_stub_barrier(res)
	_case_stub_terrace(res)
	_case_connector_filter(res)
	_case_crossing_discs(res)
	_case_map_crossings(res)
	_case_map_timing(res)
	_case_measure(res)
	_case_hall_warm(res)
	_case_bounded_lists(res)
	_case_gates(res)
	_case_parked(res)
	return TestFixtures.summarize(res, "FOOT ROUTE")


static func _grids(side: int, code: int) -> Dictionary:
	var out: Dictionary = {}
	for key: String in WalkGround.KEYS:
		var a: PackedByteArray = PackedByteArray()
		a.resize(side * side)
		a.fill(code if key == "block_level" else 0)
		out[key] = a
	return out


static func _put(g: Dictionary, key: String, x: int, y: int, v: int, side: int = SIDE) -> void:
	var a: PackedByteArray = g[key]
	a[y * side + x] = v
	g[key] = a


static func _case_prices(res: Dictionary) -> void:
	var on10: int = RouteMeasure.minutes_for(FootCost.price({FootCost.ON: 10.0}, false), "foot")
	TestFixtures.check(res, "10 km on path takes 480 minutes", on10 == 480, str(on10))
	var flat2: int = RouteMeasure.minutes_for(FootCost.price({FootCost.FLAT: 2.0}, false), "foot")
	TestFixtures.check(res, "2 km flat off path takes 192 minutes", flat2 == 192, str(flat2))
	TestFixtures.check(res, "an off path step up one terrace costs x8", is_equal_approx(FootCost.step_cost(1.0, false, 1,
		false), 8.0), str(FootCost.step_cost(1.0, false, 1, false)))
	TestFixtures.check(res, "an off path step down one terrace costs x4", is_equal_approx(FootCost.step_cost(1.0, false,
		-1, false), 4.0), str(FootCost.step_cost(1.0, false, -1, false)))
	TestFixtures.check(res, "an exempt party pays x2 up and down", is_equal_approx(FootCost.step_cost(1.0, false, 1, true),
		2.0) and is_equal_approx(FootCost.step_cost(1.0, false, -1, true), 2.0))
	TestFixtures.check(res, "an on path step costs x1 whatever the rise", is_equal_approx(FootCost.step_cost(1.0, true, 3,
		false), 1.0) and is_equal_approx(FootCost.step_cost(1.0, true, -4, true), 1.0))
	var parts: Dictionary = {FootCost.ON: 1.0, FootCost.FLAT: 1.0, FootCost.UP: 1.0, FootCost.DOWN: 1.0}
	TestFixtures.check(res, "one decomposition prices both party classes", is_equal_approx(FootCost.price(parts, false),
		15.0) and is_equal_approx(FootCost.price(parts, true), 7.0), "%.1f %.1f" % [FootCost.price(parts, false),
		FootCost.price(parts, true)])
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for y: int in SIDE:
		for x: int in range(SIDE >> 1, SIDE):
			_put(g, "block_nation", x, y, 3)
	var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
	var outside: float = ground.step_cost(5 * SIDE + 2, 5 * SIDE + 3)
	var inside: float = ground.step_cost(5 * SIDE + 30, 5 * SIDE + 31)
	TestFixtures.check(res, "a step inside nation 3 costs the same as outside", ground.nation_of(5 * SIDE + 30) == 3
		and is_equal_approx(outside, inside), "%.4f %.4f" % [outside, inside])


static func _case_terraces(res: Dictionary) -> void:
	var rising: bool = true
	for code: int in MapConst.LEVEL_COUNT:
		if code > 0 and WalkGround.terrace_of(code) < WalkGround.terrace_of(code - 1):
			rising = false
	TestFixtures.check(res, "terraces never fall as the level code rises", rising)
	TestFixtures.check(res, "a terrace level code n reads n + 5 terraces", WalkGround.terrace_of(4) == 9
		and WalkGround.terrace_of(12) == 17)
	TestFixtures.check(res, "shore and the first terrace are one terrace apart",
		WalkGround.terrace_of(MapConst.LEVEL_SHORE + 1) - WalkGround.terrace_of(MapConst.LEVEL_SHORE) == 1)
	TestFixtures.check(res, "pond and trail bits leave the terrace", WalkGround.terrace_of(7 | MapConst.TRAIL_BIT) == 12
		and WalkGround.terrace_of(7 | MapConst.POND_BIT) == 12)


static func _case_blocks(res: Dictionary) -> void:
	var rows: Array = [
		["water", "block_level", MapConst.LEVEL_WATER, false],
		["sea bed", "block_level", MapConst.LEVEL_SEA, false],
		["river", "river_mask", 1, false],
		["pond", "pond_mask", 1, false],
		["building", "occupancy", WalkGround.OCC_BUILDING, false],
		["reserved block", "occupancy", WalkGround.OCC_RESERVED, false],
		["wall", "wall_occ", WalkGround.WALL_CELL, false],
		["fort", "fort_occ", 1, false],
		["palisade", "palisade_occ", 3, false],
		["street", "occupancy", WalkGround.OCC_STREET, true],
	]
	for row: Array in rows:
		var g: Dictionary = _grids(SIDE, FLAT_CODE)
		_put(g, str(row[1]), 4, 4, int(row[2]))
		var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
		var want: bool = bool(row[3])
		TestFixtures.check(res, "%s %s" % [row[0], "accepted" if want else "rejected"],
			ground.walkable(4 * SIDE + 4) == want and ground.walkable(5 * SIDE + 5))
	var deck: Dictionary = _grids(SIDE, FLAT_CODE)
	_put(deck, "river_mask", 4, 4, 1)
	_put(deck, "block_level", 4, 4, MapConst.LEVEL_WATER)
	_put(deck, "bridge_occ", 4, 4, WalkGround.DECK)
	var dg: WalkGround = WalkGround.new(deck, SIDE, SIDE)
	TestFixtures.check(res, "a bridge deck over a river is accepted and on path", dg.walkable(4 * SIDE + 4)
		and dg.on_path(4 * SIDE + 4))
	var wall: Dictionary = _grids(SIDE, FLAT_CODE)
	_put(wall, "wall_occ", 4, 4, WalkGround.WALL_CELL)
	var wg: WalkGround = WalkGround.new(wall, SIDE, SIDE)
	var shut: bool = not wg.walkable(4 * SIDE + 4)
	wg.gate_hook = func(j: int) -> bool: return j == 4 * SIDE + 4
	TestFixtures.check(res, "a wall cell passes only through an open gate hook", shut and wg.walkable(4 * SIDE + 4))


#A rail bed block is walkable path ground: a step along it pays the on-path rate, a run along a bed costs half the
#same run off path, and a block beside the bed stays off path. Across a rise a bed pays the off-path climb.
static func _case_rail_bed(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for x: int in range(4, 25):
		_put(g, "rail_mask", x, 10, WalkGround.RAIL_BED)
		_put(g, "rail_mask", x, 11, RAIL_NEAR)
	var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
	var bed: int = 10 * SIDE + 8
	TestFixtures.check(res, "a rail bed block is walkable and on path, the block beside it is off path",
		ground.walkable(bed) and ground.on_path(bed) and ground.walkable(bed + SIDE) and not ground.on_path(bed + SIDE))
	var step: float = ground.step_cost(bed, bed + 1)
	TestFixtures.check(res, "a step along a rail bed prices at the on-path rate",
		is_equal_approx(step, ground.km_per_block) and ground.step_part(bed, bed + 1) == FootCost.ON,
		"%.4f per %.4f km" % [step, ground.km_per_block])
	var on_rail: Dictionary = ground.search().find(Vector2i(4, 10), Vector2i(24, 10))
	var bare: Dictionary = WalkGround.new(_grids(SIDE, FLAT_CODE), SIDE, SIDE).search().find(Vector2i(4, 10),
		Vector2i(24, 10))
	var ok: bool = bool(on_rail["ok"]) and bool(bare["ok"]) and float(bare["w"]) > 0.0
	var ratio: float = float(on_rail["w"]) / float(bare["w"]) if ok else 0.0
	TestFixtures.check(res, "a 20 block run along a rail bed costs half the same run off path",
		ok and absf(ratio - 0.5) <= 0.001, "%.2f%%" % (ratio * 100.0))
	_case_rail_bed_rise(res)


#Rail beds at x 4 to 7 of row 20 sit 0, 0, 1 and 3 terraces above the flat; a trail row 22 carries the same levels.
static func _case_rail_bed_rise(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	var rises: Array[int] = [0, 0, 1, 3]
	for i: int in rises.size():
		_put(g, "rail_mask", 4 + i, 20, WalkGround.RAIL_BED)
		_put(g, "block_level", 4 + i, 20, FLAT_CODE + rises[i])
		_put(g, "trail_mask", 4 + i, 22, 1)
		_put(g, "block_level", 4 + i, 22, FLAT_CODE + rises[i])
	var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
	var bed: int = 20 * SIDE + 4
	TestFixtures.check(res, "a rail bed step up one terrace pays the off-path climb",
		ground.step_part(bed + 1, bed + 2) == FootCost.UP and ground.step_part(bed + 2, bed + 1) == FootCost.DOWN
		and ground.step_part(bed, bed + 1) == FootCost.ON, ground.step_part(bed + 1, bed + 2))
	TestFixtures.check(res, "a rail bed step across two terraces is impassable",
		ground.step_part(bed + 2, bed + 3) == "" and ground.step_cost(bed + 2, bed + 3) == INF)
	var trail: int = 22 * SIDE + 4
	TestFixtures.check(res, "a trail step across two terraces stays on path",
		ground.step_part(trail + 2, trail + 3) == FootCost.ON)
	RouteMeasure.reset()
	var px: float = float(MapConst.BLOCK_PX)
	var rail_stub: int = RouteMeasure._stub_sample(ground, Vector2(5.5, 20.5) * px, Vector2(7.5, 20.5) * px)
	var trail_stub: int = RouteMeasure._stub_sample(ground, Vector2(5.5, 22.5) * px, Vector2(7.5, 22.5) * px)
	var flat_stub: int = RouteMeasure._stub_sample(ground, Vector2(4.5, 20.5) * px, Vector2(5.5, 20.5) * px)
	TestFixtures.check(res, "a stub along a rail bed is on path on the level and blocked across two terraces",
		flat_stub == 1 and rail_stub == -1 and trail_stub == 1, "%d %d %d" % [flat_stub, rail_stub, trail_stub])


static func _case_cliff_step(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	_put(g, "block_level", 5, 4, FLAT_CODE + 2)
	var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
	var a: int = 4 * SIDE + 4
	var b: int = 4 * SIDE + 5
	var normal: bool = is_inf(ground.step_cost(a, b)) and is_inf(ground.step_cost(b, a))
	ground.exempt = true
	TestFixtures.check(res, "a 2-terrace jump is rejected both ways, exempt or not", normal
		and is_inf(ground.step_cost(a, b)) and is_inf(ground.step_cost(b, a)))


static func _case_cliff_detour(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for y: int in 34:
		_put(g, "block_level", 20, y, FLAT_CODE + 2)
	for exempt: bool in [false, true]:
		var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
		ground.exempt = exempt
		var r: Dictionary = ground.search().find(Vector2i(10, 10), Vector2i(30, 10))
		var crossed: bool = false
		for p: Vector2 in r["pts"] as PackedVector2Array:
			var b: Vector2i = Vector2i(floori(p.x / float(MapConst.BLOCK_PX)), floori(p.y / float(MapConst.BLOCK_PX)))
			if b.x == 20 and b.y < 34:
				crossed = true
		TestFixtures.check(res, "the search goes round a 2-terrace cliff%s" % (" (exempt)" if exempt else ""),
			bool(r["ok"]) and not crossed and (r["pts"] as PackedVector2Array).size() > 40,
			"%d points" % (r["pts"] as PackedVector2Array).size())


static func _random_ground(rng: RandomNumberGenerator) -> WalkGround:
	var g: Dictionary = _grids(RANDOM_SIDE, FLAT_CODE)
	for y: int in RANDOM_SIDE:
		for x: int in RANDOM_SIDE:
			_put(g, "block_level", x, y, rng.randi_range(5, 7), RANDOM_SIDE)
			if rng.randf() < 0.3:
				_put(g, "trail_mask", x, y, 1, RANDOM_SIDE)
			if rng.randf() < 0.12:
				_put(g, "wall_occ", x, y, WalkGround.WALL_CELL, RANDOM_SIDE)
	return WalkGround.new(g, RANDOM_SIDE, RANDOM_SIDE)


#Plain Dijkstra over every cell of win by array scan, with the search's corner rule.
static func _brute(ground: WalkGround, win: Rect2i, from: Vector2i, to: Vector2i) -> float:
	var n: int = ground.w * ground.h
	var dist: PackedFloat64Array = PackedFloat64Array()
	dist.resize(n)
	dist.fill(INF)
	var done: PackedByteArray = PackedByteArray()
	done.resize(n)
	done.fill(0)
	if not ground.walkable(from.y * ground.w + from.x) or not ground.walkable(to.y * ground.w + to.x):
		return INF
	dist[from.y * ground.w + from.x] = 0.0
	while true:
		var best: int = -1
		for j: int in n:
			if done[j] == 0 and not is_inf(dist[j]) and (best < 0 or dist[j] < dist[best]):
				best = j
		if best < 0:
			return INF
		if best == to.y * ground.w + to.x:
			return dist[best]
		done[best] = 1
		var bx: int = best % ground.w
		var by: int = floori(float(best) / float(ground.w))
		for k: int in 8:
			var nx: int = bx + GridWalkSearch.DX[k]
			var ny: int = by + GridWalkSearch.DY[k]
			if not win.has_point(Vector2i(nx, ny)):
				continue
			var nj: int = ny * ground.w + nx
			if not ground.walkable(nj):
				continue
			if k >= 4 and (not ground.walkable(by * ground.w + nx) or not ground.walkable(ny * ground.w + bx)):
				continue
			var c: float = ground.step_cost(best, nj)
			if not is_inf(c) and dist[best] + c < dist[nj]:
				dist[nj] = dist[best] + c
	return INF


static func _case_brute_force(res: Dictionary) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = RANDOM_SEED
	var same: int = 0
	var priced: int = 0
	var found: int = 0
	var why: String = ""
	for i: int in RANDOM_WINDOWS:
		var ground: WalkGround = _random_ground(rng)
		ground.exempt = i % 2 == 1
		var from: Vector2i = Vector2i(rng.randi_range(0, RANDOM_SIDE - 1), rng.randi_range(0, RANDOM_SIDE - 1))
		var to: Vector2i = Vector2i(rng.randi_range(0, RANDOM_SIDE - 1), rng.randi_range(0, RANDOM_SIDE - 1))
		var s: GridWalkSearch = ground.search()
		var r: Dictionary = s.find(from, to)
		s.heuristic_rate = 0.0
		var plain: Dictionary = s.find(from, to)
		var want: float = _brute(ground, GridWalkSearch.window(from, to, GridWalkSearch.PAD, ground.w, ground.h), from, to)
		var got: float = float(r["w"])
		var match_w: bool = (is_inf(want) and not bool(r["ok"]) and not bool(plain["ok"])) \
			or (bool(r["ok"]) and absf(got - want) < EPS and absf(float(plain["w"]) - want) < EPS)
		same += 1 if match_w else 0
		if bool(r["ok"]):
			found += 1
			if absf(FootCost.price(r["parts"], ground.exempt) - got) < EPS * 10.0:
				priced += 1
		if not match_w and why.is_empty():
			why = "window %d: %s vs %s" % [i, str(got), str(want)]
	TestFixtures.check(res, "the search equals brute-force Dijkstra on %d random windows" % RANDOM_WINDOWS,
		same == RANDOM_WINDOWS and found > 0, "%d equal, %d found %s" % [same, found, why])
	TestFixtures.check(res, "the route parts reprice to the search weight", priced == found, "%d of %d" % [priced, found])


static func _case_one_way(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for y: int in SIDE:
		for x: int in 12:
			_put(g, "block_level", x, y, 4 + x)
	var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
	var s: GridWalkSearch = ground.search()
	var out: Dictionary = s.find(Vector2i(0, 20), Vector2i(11, 20))
	var back: Dictionary = s.find(Vector2i(11, 20), Vector2i(0, 20))
	var ratio: float = float(out["w"]) / maxf(float(back["w"]), EPS)
	TestFixtures.check(res, "out and back differ on a one-way climb", bool(out["ok"]) and bool(back["ok"])
		and is_equal_approx(ratio, 2.0), "out %.3f back %.3f" % [float(out["w"]), float(back["w"])])


static func _case_wall(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for k: int in SIDE:
		_put(g, "wall_occ", k, k, WalkGround.WALL_CELL)
	var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
	var shut: Dictionary = ground.search().find(Vector2i(30, 5), Vector2i(5, 30))
	TestFixtures.check(res, "the search never slips through a diagonal wall", not bool(shut["ok"]))
	var gate: int = 20 * SIDE + 20
	ground.gate_hook = func(j: int) -> bool: return j == gate
	var open: Dictionary = ground.search().find(Vector2i(30, 5), Vector2i(5, 30))
	var through: bool = false
	var on_wall: int = 0
	for p: Vector2 in open["pts"] as PackedVector2Array:
		var b: Vector2i = Vector2i(floori(p.x / float(MapConst.BLOCK_PX)), floori(p.y / float(MapConst.BLOCK_PX)))
		if b.x == b.y:
			on_wall += 1
			through = through or b.y * SIDE + b.x == gate
	TestFixtures.check(res, "an open gate cell is the only wall cell the route crosses", bool(open["ok"]) and through
		and on_wall == 1, "%d wall cells" % on_wall)


static func _walkable_near(ground: WalkGround, at: Vector2i) -> Vector2i:
	for r: int in 24:
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				var b: Vector2i = at + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and b.x >= 0 and b.y >= 0 and b.x < ground.w and b.y < ground.h \
						and ground.walkable(b.y * ground.w + b.x):
					return b
	return Vector2i(-1, -1)


static func _case_map_timing(res: Dictionary) -> void:
	if not MapData.has_bake():
		TestFixtures.skip(res, "search times on the baked map", "no bake")
		return
	var ground: WalkGround = WalkGround.from_map()
	if ground == null:
		TestFixtures.skip(res, "search times on the baked map", "no block_level")
		return
	var s: GridWalkSearch = ground.search()
	for span: int in MAP_SPANS:
		var runs: int = 0
		var found: int = 0
		var worst: float = 0.0
		for origin: Vector2i in MAP_ORIGINS:
			var a: Vector2i = _walkable_near(ground, origin)
			var b: Vector2i = _walkable_near(ground, origin + Vector2i(span, span >> 1))
			if a.x < 0 or b.x < 0:
				continue
			var t0: int = Time.get_ticks_usec()
			var r: Dictionary = s.find(a, b)
			var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
			runs += 1
			found += 1 if bool(r["ok"]) else 0
			worst = maxf(worst, ms)
		if runs == 0:
			TestFixtures.skip(res, "search time on a %d block window" % span, "no walkable ends")
			continue
		TestFixtures.check(res, "every search on a %d block window ends inside %.0f ms" % [span, MAP_BOUND_MS],
			worst < MAP_BOUND_MS and found > 0, "%d runs, %d found, worst %.1f ms" % [runs, found, worst])


#RouteMeasure foot legs from the guild home to the CATALOG_TARGETS settlements nearest it.
static func _case_measure(res: Dictionary) -> void:
	var home: Vector2 = LocationPointCases.home_px()
	var net: RouteNetwork = MapData.routes()
	if not MapData.has_bake() or net == null or home.x < 0.0:
		TestFixtures.skip(res, "foot measures on the baked map", "no bake, network or guild home")
		return
	var targets: Array[Vector2] = _catalog_targets(home)
	RouteMeasure.reset()
	var ground: WalkGround = RouteMeasure.walk_ground()
	_case_bound(res, ground, targets)
	var sums: Array[String] = []
	var shapes: Array[String] = []
	var crossed: Array[String] = []
	var memo: Array[String] = []
	var lost: Array[String] = []
	var off_leg: Dictionary = {}
	for t: Vector2 in targets:
		var m: Dictionary = RouteMeasure.measure(home, t, "foot")
		var again: Dictionary = RouteMeasure.measure(home, t, "foot")
		if not RouteMeasure.memoized(home, t, "foot") or again != m:
			memo.append(str(t))
		_compare_always(lost, "target", home, t, m)
		var leg_km: float = 0.0
		var leg_min: int = 0
		for leg: Dictionary in (m["legs"] as Array):
			leg_km += float(leg["km"])
			leg_min += int(leg["minutes"])
			if not leg.has("w"):
				continue
			if StringName(leg["mode"]) != &"cut":
				var why: String = _walk_leg_fault(leg)
				if why != "":
					shapes.append("%s %s" % [str(t), why])
			if _crosses_wall_or_water(ground, leg["pts"]):
				crossed.append(str(t))
			if off_leg.is_empty() and (leg["pts"] as PackedVector2Array).size() > 2:
				off_leg = leg
		if not bool(m["ok"]) or not is_equal_approx(leg_km, float(m["km"])) or leg_min != int(m["minutes"]):
			sums.append("%s ok %s %.3f/%.3f %d/%d" % [str(t), str(m["ok"]), leg_km, float(m["km"]), leg_min,
				int(m["minutes"])])
	for t: Vector2 in targets.slice(0, OFF_TARGETS):
		_compare_always(lost, "off-network", home, t + OFF_OFFSET, RouteMeasure.measure(home, t + OFF_OFFSET, "foot"))
	TestFixtures.check(res, "foot to %d catalog targets is ok and leg km and minutes sum to the result" % targets.size(),
		targets.size() == CATALOG_TARGETS and sums.is_empty(), str(sums))
	TestFixtures.check(res, "every walk leg has matching pts and w, w ends above 0 and equals the search cost",
		shapes.is_empty(), str(shapes))
	TestFixtures.check(res, "no walk leg samples a wall or water cell off a deck at 0.5 px",
		crossed.is_empty(), str(crossed))
	TestFixtures.check(res, "the second call of every target is the memoized result", memo.is_empty(), str(memo))
	TestFixtures.check(res, "the ratio rule loses no target or off-network point more than 1 percent", lost.is_empty(),
		str(lost))
	if not targets.is_empty():
		var held: Dictionary = RouteMeasure.measure(home, targets[0], "foot")
		var want: int = int(held["minutes"])
		held["minutes"] = want + 1
		(held["legs"] as Array).clear()
		var later: Dictionary = RouteMeasure.measure(home, targets[0], "foot")
		TestFixtures.check(res, "editing a returned foot result leaves the memoized result intact",
			int(later["minutes"]) == want and not (later["legs"] as Array).is_empty(), "%d min" % int(later["minutes"]))
	if off_leg.is_empty():
		off_leg = _probe_off_leg(home, targets)
	_check_off_leg(res, off_leg)
	_case_open_sea(res)
	_case_far_no_road(res, home)
	_case_network_pair(res, net, home)
	_case_revisions(res, home, targets[0] if not targets.is_empty() else home + Vector2(40.0, 0.0))
	_case_classes(res, home, targets)
	_case_exempt_fill(res, targets)
	_case_class_keys(res, home, targets)
	_case_baked_connectors(res, net)
	_case_connector_rebuild(res, net, home, targets)
	_case_walk_limit(res, targets)
	_case_cold_times(res, home, targets)


#Random catalog target pairs: a bound above the optimum gives the unbounded cost and path, one below it a limited miss,
#and a goal walled off gives a miss without the limited flag.
static func _case_bound(res: Dictionary, ground: WalkGround, targets: Array[Vector2]) -> void:
	var s: GridWalkSearch = ground.search()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = RANDOM_SEED
	var found: int = 0
	var above_bad: Array[String] = []
	var below_bad: Array[String] = []
	for _n: int in BOUND_PAIRS:
		if targets.size() < 2:
			break
		var i: int = rng.randi_range(0, targets.size() - 1)
		var j: int = (i + rng.randi_range(1, targets.size() - 1)) % targets.size()
		var a: Vector2i = RouteMeasure._snap(ground, targets[i])
		var b: Vector2i = RouteMeasure._snap(ground, targets[j])
		if a.x < 0 or b.x < 0:
			continue
		var free: Dictionary = s.find(a, b)
		if not bool(free["ok"]):
			continue
		found += 1
		var w: float = float(free["w"])
		var above: Dictionary = s.find(a, b, GridWalkSearch.PAD, w * BOUND_ABOVE)
		if not bool(above["ok"]) or bool(above["limited"]) or float(above["w"]) != w or above["pts"] != free["pts"]:
			above_bad.append("%d-%d" % [i, j])
		var below: Dictionary = s.find(a, b, GridWalkSearch.PAD, w * BOUND_BELOW)
		if bool(below["ok"]) or not bool(below["limited"]):
			below_bad.append("%d-%d" % [i, j])
	TestFixtures.check(res, "a bound above the optimum gives the unbounded cost and path on %d catalog pairs" % found,
		found > 0 and above_bad.is_empty(), str(above_bad))
	TestFixtures.check(res, "a bound below the optimum gives a limited miss on %d catalog pairs" % found,
		found > 0 and below_bad.is_empty(), str(below_bad))
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for k: int in SIDE:
		_put(g, "wall_occ", k, k, WalkGround.WALL_CELL)
	var shut: Dictionary = WalkGround.new(g, SIDE, SIDE).search().find(Vector2i(30, 5), Vector2i(5, 30),
		GridWalkSearch.PAD, 1.0e6)
	TestFixtures.check(res, "a goal no walk reaches gives a miss without the limited flag under a bound",
		not bool(shut["ok"]) and not bool(shut["limited"]))


#An entry list cut by a minute limit is not memoized, so the unlimited call after it gives the full list; a point walk
#under a limit below its minutes is empty, and under a limit equal to them it is the unlimited leg.
static func _case_walk_limit(res: Dictionary, targets: Array[Vector2]) -> void:
	if targets.is_empty():
		TestFixtures.skip(res, "minute limits on entry and point walks", "no catalog targets")
		return
	var t: Vector2 = targets[0]
	RouteMeasure.reset()
	var cut: Array[Dictionary] = RouteMeasure.entry_walks(t, false, false, RouteEdge.MODE_CARAVAN, 0)
	var after: Array[Dictionary] = RouteMeasure.entry_walks(t, false, false, RouteEdge.MODE_CARAVAN)
	RouteMeasure.reset()
	var full: Array[Dictionary] = RouteMeasure.entry_walks(t, false, false, RouteEdge.MODE_CARAVAN)
	var walked: Dictionary = {}
	for e: Dictionary in full:
		var leg: Dictionary = e["leg"]
		if not leg.is_empty() and int(leg["minutes"]) > WALK_LIMIT_MIN:
			walked = e
			break
	TestFixtures.check(res, "an entry list cut at limit 0 is left out of the memo; the unlimited call gives all %d entries"
		% full.size(), not walked.is_empty() and cut.size() < full.size() and var_to_str(after) == var_to_str(full),
		"cut %d after %d full %d" % [cut.size(), after.size(), full.size()])
	if walked.is_empty():
		return
	var node: int = int(walked["node"])
	var n_img: Vector2 = RouteMeasure.node_img(node)
	var minutes: int = int((walked["leg"] as Dictionary)["minutes"])
	var free: Dictionary = RouteMeasure.point_walk(n_img, t, node, -1, false)
	var under: Dictionary = RouteMeasure.point_walk(n_img, t, node, -1, false, minutes - 1)
	var at: Dictionary = RouteMeasure.point_walk(n_img, t, node, -1, false, minutes)
	TestFixtures.check(res, "a point walk of %d minutes is empty at a limit of one minute less and whole at its minutes"
		% minutes, not free.is_empty() and under.is_empty() and var_to_str(at) == var_to_str(free),
		"free %d under %d at %d min" % [int(free.get("minutes", -1)), int(under.get("minutes", -1)),
		int(at.get("minutes", -1))])


#Compares the minutes of m (ratio rule) with the walk always competing; adds to lost when m loses over 1 percent
#or neither rule reaches t. Pairs whose snapped ends lie more than DIRECT_BLOCKS blocks apart are skipped.
static func _compare_always(lost: Array[String], label: String, home: Vector2, t: Vector2, m: Dictionary) -> void:
	var ground: WalkGround = RouteMeasure.walk_ground()
	var hb: Vector2i = RouteMeasure._snap(ground, home)
	var tb: Vector2i = RouteMeasure._snap(ground, t)
	if hb.x < 0 or tb.x < 0 or Vector2(hb - tb).length() > RouteMeasure.DIRECT_BLOCKS:
		return
	var always: Dictionary = RouteMeasure.foot(home, t, true)
	if bool(always["ok"]) and (not bool(m["ok"]) or float(m["minutes"]) > 1.01 * float(always["minutes"])):
		lost.append("%s %s %d/%d" % [label, str(t), int(m["minutes"]), int(always["minutes"])])
	elif not bool(always["ok"]) and not bool(m["ok"]):
		lost.append("%s %s %s/%s" % [label, str(t), String(m["reason"]), String(always["reason"])])


#The CATALOG_TARGETS settlement labels nearest the guild home, nearest first; the home label itself is left out.
static func _catalog_targets(home: Vector2) -> Array[Vector2]:
	var ms: MapSettlements = MapSettlements.load_default()
	var all: Array = []
	for i: int in (ms.count() if ms != null else 0):
		var rec: Dictionary = ms.record(i)
		var p: Vector2 = Vector2(float(rec.get("label_x", -1)), float(rec.get("label_z", -1)))
		if p.x >= 0.0 and p.distance_to(home) > 1.0:
			all.append([p.distance_squared_to(home), i, p])
	all.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	var out: Array[Vector2] = []
	for row: Variant in all.slice(0, CATALOG_TARGETS):
		out.append((row as Array)[2] as Vector2)
	return out


static func _walk_leg_fault(leg: Dictionary) -> String:
	var pts: PackedVector2Array = leg["pts"]
	var w: PackedFloat32Array = leg["w"]
	if pts.size() < 2 or w.size() != pts.size() or w[w.size() - 1] <= 0.0:
		return "pts %d w %d" % [pts.size(), w.size()]
	if pts[0] != Vector2(leg["from_img"]) or pts[pts.size() - 1] != Vector2(leg["to_img"]):
		return "ends %s %s" % [str(pts[0]), str(pts[pts.size() - 1])]
	var cost: float = float(leg["cost"])
	if absf(w[w.size() - 1] - cost) > COST_TOL * maxf(1.0, cost):
		return "w %.4f cost %.4f" % [w[w.size() - 1], cost]
	if int(leg["minutes"]) != RouteMeasure.minutes_for(w[w.size() - 1], "foot"):
		return "minutes %d" % int(leg["minutes"])
	return ""


#True when a 0.5 px sample of the polyline falls on a wall cell, or on water off a bridge deck; the blocks holding the
#two end points are left out.
static func _crosses_wall_or_water(ground: WalkGround, pts: PackedVector2Array) -> bool:
	var wall: PackedByteArray = _grid(&"wall_occ")
	var river: PackedByteArray = _grid(&"river_mask")
	var pond: PackedByteArray = _grid(&"pond_mask")
	var deck: PackedByteArray = _grid(&"bridge_occ")
	var ends: Array[Vector2i] = [MapSpace.img_to_block(pts[0]), MapSpace.img_to_block(pts[pts.size() - 1])]
	for i: int in range(1, pts.size()):
		var steps: int = maxi(1, ceili(pts[i - 1].distance_to(pts[i]) / 0.5))
		for k: int in steps + 1:
			var b: Vector2i = MapSpace.img_to_block(pts[i - 1].lerp(pts[i], float(k) / float(steps)))
			var j: int = b.y * ground.w + b.x
			if b.x < 0 or b.y < 0 or b.x >= ground.w or b.y >= ground.h:
				return true
			if ends.has(b):
				continue
			if j < wall.size() and wall[j] == WalkGround.WALL_CELL:
				return true
			var on_deck: bool = j < deck.size() and deck[j] == WalkGround.DECK
			var wet: bool = (ground.level_of(j) & WalkGround.LEVEL_BITS) < MapConst.LEVEL_SHORE \
				or (j < river.size() and river[j] != 0) or (j < pond.size() and pond[j] != 0)
			if wet and not on_deck:
				return true
	return false


static func _grid(key: StringName) -> PackedByteArray:
	var img: Image = MapData.baked_image(key)
	return img.get_data() if img != null else PackedByteArray()


#First walk leg of more than 2 points from home to a point beside the midpoint of home and a target.
static func _probe_off_leg(home: Vector2, targets: Array[Vector2]) -> Dictionary:
	for t: Vector2 in targets:
		var probe: Vector2 = home.lerp(t, 0.5) + Vector2(5.0, 5.0)
		for leg: Dictionary in (RouteMeasure.measure(home, probe, "foot")["legs"] as Array):
			if leg.has("w") and (leg["pts"] as PackedVector2Array).size() > 2:
				return leg
	return {}


#An off-network walk: more than 2 points, and minutes at least on-path km plus OFF_FLAT times the rest of the
#straight km.
static func _check_off_leg(res: Dictionary, leg: Dictionary) -> void:
	if leg.is_empty():
		TestFixtures.check(res, "a catalog target has a walk leg with more than 2 points", false, "none found")
		return
	var parts: Dictionary = leg["parts"]
	var on_km: float = float(parts.get(FootCost.ON, 0.0))
	var straight: float = MapConst.km(Vector2(leg["from_img"]).distance_to(Vector2(leg["to_img"])))
	var floor_min: int = RouteMeasure.minutes_for(on_km + FootCost.OFF_FLAT * maxf(0.0, straight - on_km), "foot")
	var n: int = (leg["pts"] as PackedVector2Array).size()
	TestFixtures.check(res, "an off-network walk has more than 2 points and at least x2 the straight time off path",
		n > 2 and int(leg["minutes"]) >= floor_min - 1, "%d points, %d min, floor %d" % [n, int(leg["minutes"]), floor_min])


#Two foot nodes joined by one edge measure their network km to the minute.
static func _case_network_pair(res: Dictionary, net: RouteNetwork, home: Vector2) -> void:
	var a: int = net.nearest_node(MapSpace.img_to_map(home), RouteEdge.MODE_FOOT)
	var edges: Array[RouteEdge] = net.edges_of(a, RouteEdge.MODE_FOOT)
	if edges.is_empty():
		TestFixtures.check(res, "a network-only foot pair measures its network km", false, "no foot edge at home")
		return
	var b: int = edges[0].b if edges[0].a == a else edges[0].a
	var path: RoutePath = net.route(a, b, RouteEdge.MODE_FOOT)
	var want: int = RouteMeasure.minutes_for(path.length_km, "foot") if path != null else -1
	var m: Dictionary = RouteMeasure.measure(_node_img(net, a), _node_img(net, b), "foot")
	TestFixtures.check(res, "a network-only foot pair measures its network km to the minute",
		bool(m["ok"]) and int(m["minutes"]) == want, "%d min, want %d" % [int(m["minutes"]), want])


static func _node_img(net: RouteNetwork, id: int) -> Vector2:
	var n: RouteNode = net.node(id)
	return MapSpace.map_to_img(Vector2(n.pos.x, n.pos.z))


#A trail apply moves the trail revision alone and a terrain clear the terrain revision alone; each move drops the
#memoized foot result.
static func _case_revisions(res: Dictionary, home: Vector2, target: Vector2) -> void:
	var m1: Dictionary = RouteMeasure.measure(home, target, "foot")
	var held: Array[bool] = [RouteMeasure.memoized(home, target, "foot")]
	var trail0: int = MapTrailPatch.revision()
	var terrain0: int = MapTerrainPatch.revision()
	var link: Array = _trail_link(home, Vector2i(40, 0))
	MapTrailPatch.apply([{"cells": link}])
	var trail1: int = MapTrailPatch.revision()
	var terrain_after_trail: int = MapTerrainPatch.revision()
	held.append(RouteMeasure.memoized(home, target, "foot"))
	var far: int = _far_block(home, 300)
	var w: int = MapData.block_level().get_width()
	MapTerrainPatch.lay_paths([{"cut": [far % w, floori(float(far) / float(w)), MapTerrainPatch.MIN_LEVEL]}])
	var trail2: int = MapTrailPatch.revision()
	var terrain1: int = MapTerrainPatch.revision()
	var m2: Dictionary = RouteMeasure.measure(home, target, "foot")
	held.append(RouteMeasure.memoized(home, target, "foot"))
	MapTerrainPatch.clear()
	var trail_after_terrain: int = MapTrailPatch.revision()
	var terrain2: int = MapTerrainPatch.revision()
	held.append(RouteMeasure.memoized(home, target, "foot"))
	var m3: Dictionary = RouteMeasure.measure(home, target, "foot")
	MapTerrainPatch.clear()
	var idle: bool = MapTerrainPatch.revision() == terrain2 and RouteMeasure.memoized(home, target, "foot")
	var mins: Array[int] = [int(m1["minutes"]), int(m2["minutes"]), int(m3["minutes"])]
	TestFixtures.check(res, "a trail or terrain patch revision alone drops the memoized foot result; an idle clear keeps it",
		not link.is_empty() and far >= 0 and trail1 > trail0 and terrain_after_trail == terrain0
			and trail_after_terrain == trail2
		and terrain2 > terrain1 and held == [true, false, true, false] and idle and mins[0] == mins[1]
		and mins[1] == mins[2],
		"far %d trail %d/%d/%d/%d terrain %d/%d/%d/%d, held %s, idle %s, minutes %s" % [far, trail0, trail1, trail2,
		trail_after_terrain, terrain0, terrain_after_trail, terrain1, terrain2, str(held), str(idle), str(mins)])
	var list0: PackedInt32Array = MapTrailPatch.changed_blocks().duplicate()
	var trail3: int = MapTrailPatch.revision()
	var terrain3: int = MapTerrainPatch.revision()
	var memo0: bool = RouteMeasure.memoized(home, target, "foot")
	MapTrailPatch.clear()
	MapTrailPatch.apply([])
	var memo1: bool = RouteMeasure.memoized(home, target, "foot")
	var list1: PackedInt32Array = MapTrailPatch.changed_blocks()
	var kept: bool = MapTrailPatch.revision() == trail3 and MapTerrainPatch.revision() == terrain3 and memo1 \
		and list1 == list0
	TestFixtures.check(res, "an idle trail clear and an empty trail apply keep both revisions, the memo and the changed list",
		memo0 and not list0.is_empty() and kept, "trail %d/%d terrain %d/%d, memo %s/%s, list %d/%d" % [trail3,
		MapTrailPatch.revision(), terrain3, MapTerrainPatch.revision(), str(memo0), str(memo1), list0.size(),
		list1.size()])
	MapTerrainPatch.apply_state()
	_case_trail_changed(res, home)


#Paints a path, repaints another through a terrain patch clear and lay, and checks both block sets are changed.
static func _case_trail_changed(res: Dictionary, home: Vector2) -> void:
	var a: Array = _trail_link(home, Vector2i(40, 0))
	var b: Array = _trail_link(home, Vector2i(-40, 0))
	MapTerrainPatch.lay_paths([{"cells": a}])
	var first: PackedInt32Array = MapTrailPatch.changed_blocks().duplicate()
	MapTerrainPatch.clear()
	MapTerrainPatch.lay_paths([{"cells": b}])
	var second: PackedInt32Array = MapTrailPatch.changed_blocks().duplicate()
	MapTerrainPatch.clear()
	var lost: int = 0
	for j: int in first:
		if not second.has(j):
			lost += 1
	TestFixtures.check(res, "a repaint after a terrain patch clear lists the restored and the newly painted blocks, sorted",
		not a.is_empty() and not b.is_empty() and not first.is_empty() and second.size() > first.size() and lost == 0
		and _ascending(first) and _ascending(second), "cells %d/%d first %d second %d lost %d sorted %s/%s" % [
		floori(a.size() / 3.0), floori(b.size() / 3.0), first.size(), second.size(), lost, str(_ascending(first)),
		str(_ascending(second))])
	var w: int = MapData.block_level().get_width()
	var hi: Array = a
	var lo: Array = b
	if not a.is_empty() and not b.is_empty() and int(b[1]) * w + int(b[0]) > int(a[1]) * w + int(a[0]):
		hi = b
		lo = a
	MapTrailPatch.apply([{"cells": hi}, {"cells": lo}, {"cells": hi}])
	MapTrailPatch.clear()
	var twice: PackedInt32Array = MapTrailPatch.changed_blocks()
	var distinct: Dictionary = {}
	for link: Array in [a, b]:
		for k: int in range(0, link.size() - 2, 3):
			distinct[int(link[k + 1]) * w + int(link[k])] = true
	var union: bool = MapTrailPatch._union(PackedInt32Array([5, 3, 5]), PackedInt32Array([3, 1])) \
		== PackedInt32Array([1, 3, 5])
	TestFixtures.check(res, "links painted out of block order list each changed block once, in ascending order",
		not a.is_empty() and not b.is_empty() and twice.size() == distinct.size() and _ascending(twice) and union,
		"%d blocks, %d distinct, ascending %s, union %s" % [twice.size(), distinct.size(), str(_ascending(twice)),
		str(union)])
	MapTerrainPatch.apply_state()


#True when every value is greater than the one before it.
static func _ascending(list: PackedInt32Array) -> bool:
	for i: int in range(1, list.size()):
		if list[i] <= list[i - 1]:
			return false
	return true


#Two open-sea points with no walkable block within RouteMeasure.SNAP_BLOCKS count no snapped end.
static func _case_open_sea(res: Dictionary) -> void:
	var ground: WalkGround = RouteMeasure.walk_ground()
	var sea: Array[Vector2] = []
	var step: int = 4 * RouteMeasure.SNAP_BLOCKS
	var y: int = step
	while ground != null and y < ground.h and sea.size() < 2:
		var x: int = step
		while x < ground.w and sea.size() < 2:
			var p: Vector2 = _block_px(x, y)
			if RouteMeasure._snap(ground, p) == Vector2i(-1, -1):
				sea.append(p)
			x += step
		y += step
	var why: String = "%d open-sea points, step %d, ground %s" % [sea.size(), step,
		"none" if ground == null else "%dx%d" % [ground.w, ground.h]]
	if ground == null:
		TestFixtures.skip(res, "two open-sea points count no snapped end", why)
		return
	if sea.size() < 2:
		TestFixtures.check(res, "two open-sea points count no snapped end", false, why)
		return
	var m: Dictionary = RouteMeasure.foot(sea[0], sea[1])
	TestFixtures.check(res, "two open-sea points count no snapped end", int(m["snapped"]) == 0,
		"%s to %s snapped %d reason %s" % [str(sea[0]), str(sea[1]), int(m["snapped"]), String(m["reason"])])


#A point beside home and one more than RouteMeasure.DIRECT_BLOCKS blocks away on the baked ground, measured over a
#network with no nodes so no road joins them: no walk without always_walk, and the one end to end walk with it.
static func _case_far_no_road(res: Dictionary, home: Vector2) -> void:
	var label: String = "a far pair no road joins finds no walk, and one end to end walk with always_walk"
	var ground: WalkGround = RouteMeasure.walk_ground()
	if ground == null:
		TestFixtures.skip(res, label, "no walk ground")
		return
	var none: RouteNetwork = RouteNetwork.new()
	var step: int = RouteMeasure.DIRECT_BLOCKS
	var reach: int = step + (step >> 4)
	var p: Vector2 = home + Vector2(0.25, 0.25)
	var pb: Vector2i = RouteMeasure._snap(ground, p)
	var tried: int = 0
	var found: Array = []
	var m: Dictionary = {}
	for k: int in 8:
		var q: Vector2 = p + Vector2.from_angle(k * PI / 4.0) * float(reach * MapConst.BLOCK_PX)
		var qb: Vector2i = RouteMeasure._snap(ground, q)
		var d: float = Vector2(pb - qb).length()
		if pb.x < 0 or qb.x < 0 or d <= step:
			continue
		tried += 1
		var always: Dictionary = RouteMeasure._foot(none, p, q, true, false)
		if bool(always["ok"]):
			found = [p, q, d, always]
			m = RouteMeasure._foot(none, p, q, false, false)
			break
	RouteMeasure.reset()
	if found.is_empty():
		TestFixtures.check(res, label, false, "%d pairs tried, none walkable" % tried)
		return
	var walk: Dictionary = found[3]
	var legs: Array = walk["legs"]
	var one: bool = legs.size() == 1 and StringName((legs[0] as Dictionary)["mode"]) == &"off"
	TestFixtures.check(res, label, not bool(m["ok"]) and String(m["reason"]) == "no_walk" and one,
		"%s to %s, %.1f blocks apart over %d, ok %s reason %s, always %d legs %d min, %d tried" % [str(found[0]),
		str(found[1]), float(found[2]), step, str(m["ok"]), String(m["reason"]), legs.size(), int(walk["minutes"]), tried])


#Editing the pts, w and parts of a rerated leg leaves the base leg intact.
static func _case_rerated_copies(res: Dictionary) -> void:
	var leg: Dictionary = {"mode": &"walk", "km": 1.5, "from_node": -1, "to_node": -1, "from_img": Vector2(10.0, 10.0),
		"to_img": Vector2(14.0, 10.0), "pts": PackedVector2Array([Vector2(10.0, 10.0), Vector2(12.0, 10.0),
		Vector2(14.0, 10.0)]), "w": PackedFloat32Array([0.0, 1.0, 2.0]), "parts": {FootCost.ON: 1.5}}
	var base: Dictionary = {"ok": true, "reason": "", "legs": [leg]}
	var out: Dictionary = RouteMeasure.rerated(base, "foot")
	var legs: Array = out["legs"] as Array
	if legs.size() != 1 or not (legs[0] as Dictionary).has("w"):
		TestFixtures.check(res, "editing a rerated leg leaves the base leg intact", false, "%d legs" % legs.size())
		return
	var got: Dictionary = legs[0]
	var pts: PackedVector2Array = got["pts"]
	pts[0] = Vector2(-5.0, -5.0)
	got["pts"] = pts
	var w: PackedFloat32Array = got["w"]
	w[0] = 9.0
	got["w"] = w
	(got["parts"] as Dictionary)[FootCost.ON] = 99.0
	var bp: PackedVector2Array = leg["pts"]
	var bw: PackedFloat32Array = leg["w"]
	var bon: float = float((leg["parts"] as Dictionary)[FootCost.ON])
	TestFixtures.check(res, "editing a rerated leg leaves the base leg intact", bp[0] == Vector2(10.0, 10.0)
		and is_equal_approx(bw[0], 0.0) and is_equal_approx(bon, 1.5), "pts[0] %s w[0] %.1f on %.1f" % [str(bp[0]),
		bw[0], bon])


#Image px of the centre of block (x, y).
static func _block_px(x: int, y: int) -> Vector2:
	return (Vector2(x, y) + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX)


#Snap stubs across fort and palisade cells fail, under a deck too; a clear row passes, and a fort cell on the start
#block is no barrier.
static func _case_stub_barrier(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for x: int in SIDE:
		_put(g, "trail_mask", x, 22, 1)
	var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
	var n: int = SIDE * SIDE
	var grids: Array[PackedByteArray] = [(g["block_level"] as PackedByteArray).duplicate()]
	for i: int in 6:
		var zero: PackedByteArray = PackedByteArray()
		zero.resize(n)
		zero.fill(0)
		if i == 3:
			zero[30 * SIDE + 6] = WalkGround.DECK
		elif i == 4:
			zero[10 * SIDE + 6] = 1
			zero[26 * SIDE + 2] = 1
			zero[30 * SIDE + 6] = 1
		elif i == 5:
			zero[14 * SIDE + 6] = 3
		grids.append(zero)
	RouteMeasure._stub_grids = grids
	var got: Array[int] = []
	for row: int in [10, 14, 18, 22, 26, 30]:
		got.append(RouteMeasure._stub_sample(ground, _block_px(2, row), _block_px(12, row)))
	RouteMeasure.reset()
	TestFixtures.check(res, "a stub through a fort or palisade cell fails, a clear row passes, a fort start block does not",
		got == [-1, -1, 0, 1, 0, -1], "fort %d palisade %d clear %d path %d fort start %d fort deck %d" % [got[0], got[1],
		got[2], got[3], got[4], got[5]])


#A stub across a 3-terrace rise fails off path and when only the lower block is on a path, and passes when both blocks
#are on a path.
static func _case_stub_terrace(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for row: int in [10, 20, 30]:
		for x: int in range(6, SIDE):
			_put(g, "block_level", x, row, FLAT_CODE + 3)
	for x: int in SIDE:
		_put(g, "trail_mask", x, 20, 1)
	for x: int in 6:
		_put(g, "trail_mask", x, 30, 1)
	var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
	RouteMeasure.reset()
	var rise: int = ground.terrace(10 * SIDE + 6) - ground.terrace(10 * SIDE + 5)
	var off: int = RouteMeasure._stub_sample(ground, _block_px(2, 10), _block_px(10, 10))
	var on: int = RouteMeasure._stub_sample(ground, _block_px(2, 20), _block_px(10, 20))
	var half: int = RouteMeasure._stub_sample(ground, _block_px(2, 30), _block_px(10, 30))
	TestFixtures.check(res, "a stub across a 3-terrace rise fails off path and half on path, and passes on path",
		rise == 3 and off == -1 and on == 1 and half == -1, "rise %d off %d on %d half %d" % [rise, off, on, half])


#Five blocks in a row, as [bx, by, dirt] flat, on dry land with no baked trail near the home block moved by offset.
static func _trail_link(home: Vector2, offset: Vector2i) -> Array:
	var level: PackedByteArray = MapData.level_bytes()
	var trail: PackedByteArray = _grid(&"trail_mask")
	var w: int = MapData.block_level().get_width()
	var o: Vector2i = MapSpace.img_to_block(home) + offset
	for r: int in 30:
		for dy: int in range(-r, r + 1):
			var out: Array = []
			for k: int in 5:
				var c: Vector2i = o + Vector2i(r + k, dy)
				var j: int = c.y * w + c.x
				if c.x < 0 or c.y < 0 or c.x >= w or j >= level.size() or j >= trail.size() \
						or (level[j] & WalkGround.LEVEL_BITS) < MapTerrainPatch.MIN_LEVEL or trail[j] != RoutePaint.NONE:
					break
				out.append_array([c.x, c.y, RoutePaint.DIRT])
			if out.size() == 15:
				return out
	return []


#Index of the first block, in scan order, above MapTerrainPatch.MIN_LEVEL + 1 and min_blocks or more from home; -1 when none.
static func _far_block(home: Vector2, min_blocks: int) -> int:
	var level: PackedByteArray = MapData.level_bytes()
	var w: int = MapData.block_level().get_width()
	var hb: Vector2i = MapSpace.img_to_block(home)
	for j: int in level.size():
		if (level[j] & WalkGround.LEVEL_BITS) > MapTerrainPatch.MIN_LEVEL + 1 \
				and Vector2(Vector2i(j % w, floori(float(j) / float(w))) - hb).length() >= float(min_blocks):
			return j
	return -1



#A connector row with a point in the hall rect or on a changed block of either list is dropped; a clean row and a
#row that is not a Dictionary are told apart, and no hall with no changed blocks keeps every row.
static func _case_connector_filter(res: Dictionary) -> void:
	var w: int = MapConst.BLOCKS_X
	var moved: Vector2i = MapSpace.img_to_block(Vector2(300.0, 300.0))
	var rows: Array = [{"pts": [105.0, 105.0, 130.0, 130.0]}, {"pts": [290.0, 280.0, 300.0, 300.0]},
		{"pts": [500.0, 500.0, 510.0, 510.0]}, "row"]
	var hall: Rect2 = Rect2(Vector2(100.0, 100.0), Vector2(20.0, 20.0))
	var jb: PackedInt32Array = PackedInt32Array([moved.y * w + moved.x])
	var trail: PackedInt32Array = RouteMeasure.connector_rows_kept(rows, hall, [jb, PackedInt32Array()], w)
	var terrain: PackedInt32Array = RouteMeasure.connector_rows_kept(rows, hall, [PackedInt32Array(), jb], w)
	var none: PackedInt32Array = RouteMeasure.connector_rows_kept(rows, Rect2(), [PackedInt32Array(),
		PackedInt32Array()], w)
	TestFixtures.check(res, "a connector in the hall or on a trail changed block is dropped", trail == PackedInt32Array([2]),
		str(trail))
	TestFixtures.check(res, "a connector on a terrain changed block is dropped", terrain == PackedInt32Array([2]),
		str(terrain))
	TestFixtures.check(res, "no hall and no changed blocks keep every connector row", none == PackedInt32Array([0, 1, 2]),
		str(none))


#in_discs reads the block centre in map px; no zones give no discs.
static func _case_crossing_discs(res: Dictionary) -> void:
	var j: int = 5 * SIDE + 7
	var c: Vector2 = MapSpace.img_to_map(Vector2(7.5, 5.5) * float(MapConst.BLOCK_PX))
	var discs: PackedVector3Array = PackedVector3Array([Vector3(c.x, c.y, 0.5)])
	TestFixtures.check(res, "a block whose centre lies in a disc is inside, its neighbour off the disc is not",
		RouteMeasure.in_discs(discs, j, SIDE) and not RouteMeasure.in_discs(discs, j + 3, SIDE))
	TestFixtures.check(res, "no zones give no crossing discs", RouteMeasure.crossing_discs(null).is_empty())


#The walk ground of the map opens rail bed blocks outside every baked crossing point when nothing else bars them.
static func _case_map_crossings(res: Dictionary) -> void:
	var discs: PackedVector3Array = RouteMeasure.crossing_discs(MapVehicleZones.load_points())
	RouteMeasure.reset()
	var ground: WalkGround = RouteMeasure.walk_ground()
	if ground == null:
		TestFixtures.skip(res, "the map walk ground opens rail beds", "no walk ground")
		return
	var rail: PackedByteArray = _grid(&"rail_mask")
	var others: Array[PackedByteArray] = []
	for key: StringName in [&"river_mask", &"pond_mask", &"wall_occ", &"fort_occ", &"palisade_occ", &"occupancy"]:
		others.append(_grid(key))
	var beds: Array[int] = []
	for j: int in rail.size():
		if rail[j] != WalkGround.RAIL_BED or RouteMeasure.in_discs(discs, j, ground.w) \
				or (ground.level_of(j) & WalkGround.LEVEL_BITS) < MapConst.LEVEL_SHORE:
			continue
		var bare: bool = true
		for k: int in others.size():
			var g: PackedByteArray = others[k]
			bare = bare and (j >= g.size() or g[j] == 0 or (k == others.size() - 1 and g[j] == WalkGround.OCC_STREET))
		if not bare:
			continue
		beds.append(j)
	var outside: int = mini(beds.size(), MAP_BEDS)
	var shut: Array[int] = []
	for s: int in outside:
		var idx: int = beds[s * beds.size() / outside]
		if not ground.walkable(idx) and shut.size() < 8:
			shut.append(idx)
	TestFixtures.check(res, "%d bare rail bed blocks outside every crossing point are walkable" % outside,
		outside > 0 and shut.is_empty(), str(shut))
	var t: Vector2 = LocationPointCases.home_px() + Vector2(40.0, 0.0)
	var home: Vector2 = LocationPointCases.home_px()
	RouteMeasure.measure(home, t, "foot")
	var held: bool = RouteMeasure.memoized(home, t, "foot")
	RouteMeasure.reset()
	var rebuilt: WalkGround = RouteMeasure.walk_ground()
	TestFixtures.check(res, "a rebuilt walk ground clears the foot memo",
		held and not RouteMeasure.memoized(home, t, "foot") and rebuilt != ground)


#Both classes reach every catalog target, the exempt one never slower, and no slower than the normal route
#repriced for the exempt class.
static func _case_classes(res: Dictionary, home: Vector2, targets: Array[Vector2]) -> void:
	var slow: Array[String] = []
	for i: int in targets.size():
		var n: Dictionary = RouteMeasure.measure(home, targets[i], "foot")
		var x: Dictionary = RouteMeasure.measure(home, targets[i], "foot", true)
		var repriced: int = RouteMeasure.exempt_minutes(n)
		if not bool(x["ok"]) or int(x["minutes"]) > repriced or repriced > int(n["minutes"]):
			slow.append("%d %s %d/%d/%d" % [i, str(x["ok"]), int(x["minutes"]), repriced, int(n["minutes"])])
	TestFixtures.check(res, "the exempt class reaches all %d targets, exact <= repriced <= normal" % targets.size(),
		slow.is_empty(), str(slow))


#The foot memo keys on the class: a normal measure leaves the exempt key empty, each class reads back its own result.
static func _case_class_keys(res: Dictionary, home: Vector2, targets: Array[Vector2]) -> void:
	if targets.is_empty():
		TestFixtures.skip(res, "the foot memo keys on the party class", "no targets")
		return
	var t: Vector2 = targets[targets.size() - 1]
	RouteMeasure.reset()
	var n: Dictionary = RouteMeasure.measure(home, t, "foot")
	var cold: bool = not RouteMeasure.memoized(home, t, "foot", true)
	var x: Dictionary = RouteMeasure.measure(home, t, "foot", true)
	var both: bool = RouteMeasure.memoized(home, t, "foot") and RouteMeasure.memoized(home, t, "foot", true)
	var same: bool = RouteMeasure.measure(home, t, "foot") == n and RouteMeasure.measure(home, t, "foot", true) == x
	TestFixtures.check(res, "a normal measure leaves the exempt memo key empty and each class reads back its own result",
		cold and both and same, "cold %s both %s same %s" % [str(cold), str(both), str(same)])


#The baked connector rows: with no hall and no changed blocks every row is kept.
static func _case_baked_connectors(res: Dictionary, net: RouteNetwork) -> void:
	var data: Variant = MapData.read_json(MapData.BAKED_DIR + MapData.SHORTCUTS_FILE)
	var rows: Variant = (data as Dictionary).get("connectors", []) if data is Dictionary else []
	if net == null or not (rows is Array) or (rows as Array).is_empty():
		TestFixtures.skip(res, "baked connector rows", "no connectors")
		return
	var all: Array = rows
	var kept: PackedInt32Array = RouteMeasure.connector_rows_kept(all, Rect2(), [PackedInt32Array(),
		PackedInt32Array()], MapConst.BLOCKS_X)
	var hall: Rect2 = Rect2(Vector2(GuildHallState.origin()), Vector2(MapTerrainPatch.RESERVE_PX)) \
		if GuildHallState.is_placed() else Rect2()
	var live: PackedInt32Array = RouteMeasure.connector_rows_kept(all, hall, [MapTrailPatch.changed_blocks(),
		MapTerrainPatch.changed_blocks()], MapConst.BLOCKS_X)
	TestFixtures.check(res, "every one of %d baked connector rows is kept with no hall and no changed blocks" % all.size(),
		kept.size() == all.size(), "%d kept" % kept.size())
	RouteMeasure._sync_revisions()
	var applied: Variant = RouteMeasure._cut_kept
	var shown: String = "all" if applied == null else str((applied as PackedInt32Array).size())
	var same: bool = (applied == null and live.size() == all.size()) \
		or (applied is PackedInt32Array and (applied as PackedInt32Array) == live)
	TestFixtures.check(res, "the applied connector set equals the rows the live hall and patches keep", same,
		"%d of %d kept, applied %s" % [live.size(), all.size(), shown])
	var flat: Array = ((all[0] as Dictionary).get("pts", []) as Array) if all[0] is Dictionary else []
	if flat.size() < 2:
		return
	var p: Vector2 = Vector2(float(flat[0]), float(flat[1]))
	var b: Vector2i = MapSpace.img_to_block(p)
	var w: int = MapConst.BLOCKS_X
	var jb: PackedInt32Array = PackedInt32Array([b.y * w + b.x])
	var none: PackedInt32Array = PackedInt32Array()
	var by_trail: PackedInt32Array = RouteMeasure.connector_rows_kept(all, Rect2(), [jb, none], w)
	var by_terrain: PackedInt32Array = RouteMeasure.connector_rows_kept(all, Rect2(), [none, jb], w)
	var by_hall: PackedInt32Array = RouteMeasure.connector_rows_kept(all, Rect2(p - Vector2(4.0, 4.0), Vector2(8.0, 8.0)),
		[none, none], w)
	var cleared: PackedInt32Array = RouteMeasure.connector_rows_kept(all, Rect2(), [none, none], w)
	TestFixtures.check(res,
		"a changed trail or terrain block or the hall over a connector drops it and clearing brings it back",
		not by_trail.has(0) and not by_terrain.has(0) and not by_hall.has(0) and cleared.has(0)
		and cleared.size() == all.size(), "%d %d %d %d" % [by_trail.size(), by_terrain.size(), by_hall.size(),
			cleared.size()])


#A route over a connector reads the same minutes, km and connector points after the same set is applied again.
static func _case_connector_rebuild(res: Dictionary, net: RouteNetwork, home: Vector2, targets: Array[Vector2]) -> void:
	var data: Variant = MapData.read_json(MapData.BAKED_DIR + MapData.SHORTCUTS_FILE)
	var rows: Variant = (data as Dictionary).get("connectors", []) if data is Dictionary else []
	var t: Vector2 = Vector2(-1.0, -1.0)
	var before: Dictionary = {}
	var from: Vector2 = home
	for target: Vector2 in targets:
		var m: Dictionary = RouteMeasure.measure(home, target, "foot")
		if _uses_cut(m):
			t = target
			before = m
			break
	if t.x < 0.0 and rows is Array:
		for row: Variant in rows as Array:
			var flat: Array = (row as Dictionary).get("pts", []) as Array if row is Dictionary else []
			if flat.size() < 4:
				continue
			var a: Vector2 = Vector2(float(flat[0]), float(flat[1]))
			var b: Vector2 = Vector2(float(flat[flat.size() - 2]), float(flat[flat.size() - 1]))
			var m: Dictionary = RouteMeasure.measure(a, b, "foot")
			if _uses_cut(m):
				from = a
				t = b
				before = m
				break
	if net == null or t.x < 0.0 or not (rows is Array):
		TestFixtures.skip(res, "a route over a connector survives a rebuild", "no route uses a connector")
		return
	net.apply_shortcuts({"connectors": rows})
	RouteMeasure._cut_net = null
	RouteMeasure.reset()
	var after: Dictionary = RouteMeasure.measure(from, t, "foot")
	TestFixtures.check(res, "a route over a connector is the same after the connector set is applied again",
		int(after["minutes"]) == int(before["minutes"]) and is_equal_approx(float(after["km"]), float(before["km"]))
		and _cut_pts(after) == _cut_pts(before), "%d/%d min" % [int(after["minutes"]), int(before["minutes"])])


static func _cut_pts(m: Dictionary) -> Array:
	var out: Array = []
	for leg: Dictionary in m.get("legs", []):
		if StringName(leg.get("mode", &"")) == &"cut":
			out.append(leg["pts"])
	return out


#The first foot query of each catalog target for both classes, after a reset and a built walk ground, ends inside the
#search bound.
static func _case_cold_times(res: Dictionary, home: Vector2, targets: Array[Vector2]) -> void:
	var worst: float = 0.0
	var runs: int = 0
	for exempt: bool in [false, true]:
		RouteMeasure.reset()
		RouteMeasure.walk_ground()
		var times: Array[float] = []
		for t: Vector2 in targets:
			var t0: int = Time.get_ticks_usec()
			RouteMeasure.measure(home, t, "foot", exempt)
			times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		times.sort()
		if not times.is_empty():
			worst = maxf(worst, times[times.size() - 1])
		runs += times.size()
	TestFixtures.check(res, "every cold foot query of both classes ends inside %.0f ms" % MAP_BOUND_MS,
		runs > 0 and worst < MAP_BOUND_MS, "%d runs, worst %.1f ms" % [runs, worst])


#The first point on a ring of points around home whose normal foot route climbs, so the exempt class prices it
#lower; (-1, -1) when none does.
static func _climbing_point(home: Vector2) -> Vector2:
	for r: float in [40.0, 80.0, 160.0]:
		for k: int in 16:
			var p: Vector2 = home + Vector2.from_angle(TAU * float(k) / 16.0) * r
			var m: Dictionary = RouteMeasure.measure(home, p, "foot")
			if bool(m["ok"]) and RouteMeasure.exempt_minutes(m) < int(m["minutes"]):
				return p
	return Vector2(-1.0, -1.0)


static func _uses_cut(m: Dictionary) -> bool:
	for leg: Dictionary in m.get("legs", []):
		if StringName(leg.get("mode", &"")) == &"cut":
			return true
	return false


#An exempt party crosses a 1-terrace ridge it cannot go round at x2 a step up and down, below the normal price.
static func _case_ridge(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for y: int in SIDE:
		_put(g, "block_level", 20, y, FLAT_CODE + 1)
	var found: Array[Dictionary] = []
	for exempt: bool in [false, true]:
		var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
		ground.exempt = exempt
		found.append(ground.search().find(Vector2i(10, 10), Vector2i(30, 10)))
	var n: Dictionary = found[0]
	var x: Dictionary = found[1]
	var climbed: bool = float((n["parts"] as Dictionary).get(FootCost.UP, 0.0)) > 0.0 \
		and float((x["parts"] as Dictionary).get(FootCost.UP, 0.0)) > 0.0
	TestFixtures.check(res, "an exempt party crosses a 1-terrace ridge at x2 and pays less than the normal class",
		bool(n["ok"]) and bool(x["ok"]) and climbed and float(x["w"]) < float(n["w"])
		and is_equal_approx(float(x["w"]), FootCost.price(x["parts"], true))
		and is_equal_approx(float(n["w"]), FootCost.price(n["parts"], false)),
		"normal %.3f exempt %.3f" % [float(n["w"]), float(x["w"])])


#An exempt search with no up or down part fills the normal row too, equal to a normal search; a target whose route
#climbs shows fewer preview hours for the exempt class and the same hours for the normal class.
static func _case_exempt_fill(res: Dictionary, targets: Array[Vector2]) -> void:
	var home: Vector2 = LocationPoint.home().img_px
	RouteMeasure.reset()
	var filled: String = ""
	var climb: Vector2 = Vector2(-1.0, -1.0)
	for t: Vector2 in targets:
		var x: Dictionary = RouteMeasure.measure(home, t, "foot", true)
		if filled == "" and RouteMeasure._climb_free(x) and RouteMeasure.memoized(home, t, "foot"):
			var n: Dictionary = RouteMeasure.foot(home, t)
			filled = "same" if int(n["minutes"]) == int(x["minutes"]) else "%d/%d" % [int(n["minutes"]), int(x["minutes"])]
		if climb.x < 0.0 and not RouteMeasure._climb_free(x) and bool(x["ok"]):
			var plain: Dictionary = RouteMeasure.measure(home, t, "foot")
			if RouteMeasure.exempt_minutes(plain) < int(plain["minutes"]):
				climb = t
	if climb.x < 0.0:
		climb = _climbing_point(home)
	if filled == "":
		TestFixtures.skip(res, "an exempt route with no climb fills the normal row", "no climb-free target")
	else:
		TestFixtures.check(res, "an exempt route with no climb fills the normal row with the normal optimum",
			filled == "same", filled)
	if climb.x < 0.0:
		TestFixtures.skip(res, "an exempt party shows fewer preview hours to a climbing target", "no climbing target")
		return
	var out: Dictionary = RouteMeasure.measure(home, climb, "foot")
	var back: Dictionary = RouteMeasure.measure(climb, home, "foot")
	var entry: BoardEntry = BoardEntry.new()
	entry.resolved_location = ResolvedLocation.new()
	entry.resolved_location.img_px = climb
	entry.completion_hours = 2
	entry.mode_minutes = {Reachability.FOOT: int(out["minutes"]), Reachability.FOOT_BACK: int(back["minutes"])}
	var view: ContractView = ContractView.from_entry(entry, 0)
	var foot: Dictionary = GuiTypes.travel_mode(Reachability.FOOT)
	var x_out: int = Reachability.entry_minutes(entry, Reachability.FOOT, true)
	var x_back: int = Reachability.entry_back_minutes(entry, Reachability.FOOT, true)
	var hours_n: float = ContractPreview.total_hours(view, foot, foot)
	var hours_x: float = ContractPreview.total_hours(view, foot, foot, x_out, x_back)
	TestFixtures.check(res, "an exempt party shows fewer preview hours to a climbing target, the normal class the same",
		hours_x < hours_n and Reachability.entry_minutes(entry, Reachability.FOOT) == int(out["minutes"])
		and Reachability.entry_back_minutes(entry, Reachability.FOOT) == int(back["minutes"])
		and x_out == mini(int(out["minutes"]), RouteMeasure.exempt_minutes(out)),
		"hours %.2f/%.2f out %d/%d back %d/%d" % [hours_x, hours_n, x_out, int(out["minutes"]), x_back,
			int(back["minutes"])])


#The baked wall gate table, its open state sources and the routes through the gate corridors.
static func _case_gates(res: Dictionary) -> void:
	if MapWallGates.count() == 0:
		TestFixtures.skip(res, "wall gates", "no wall_gates.json baked")
		return
	_case_gate_table(res)
	_case_gate_refresh(res)
	_case_gate_nation_step(res)
	var net: RouteNetwork = MapData.routes()
	var ground: WalkGround = RouteMeasure.walk_ground()
	if net == null or ground == null:
		TestFixtures.skip(res, "routes through the wall gates", "no network or walk ground")
		return
	_case_gate_cells(res, ground)
	_case_gate_network(res, net)
	_case_gate_routes(res, ground)
	_case_gate_pairs(res)
	_case_gate_memo(res)


static func _gate_cells(gate_id: String) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var data: Variant = MapData.read_json(MapData.BAKED_DIR + MapWallGates.FILE)
	for row: Variant in (data as Dictionary).get("gates", []) as Array:
		if String((row as Dictionary).get("id", "")) != gate_id:
			continue
		for c: Variant in (row as Dictionary).get("cells", []) as Array:
			out.append(int((c as Array)[1]) * MapConst.BLOCKS_X + int((c as Array)[0]))
	return out


static func _case_gate_table(res: Dictionary) -> void:
	var prev: Callable = MapWallGates.reader()
	MapWallGates.set_reader(Callable())
	var ids: PackedStringArray = MapWallGates.ids()
	TestFixtures.check(res, "the gate table holds the Buern gate then the Miliim gate, numbered 1 and 2",
		MapWallGates.count() == 2 and ids == PackedStringArray([GATE_BUERN, GATE_MILIIM])
		and MapWallGates.number_of(GATE_BUERN) == 1 and MapWallGates.number_of(GATE_MILIIM) == 2
		and MapWallGates.number_of("none") == 0, "ids %s" % str(ids))
	var b: PackedInt32Array = _gate_cells(GATE_BUERN)
	var m: PackedInt32Array = _gate_cells(GATE_MILIIM)
	var on: bool = not b.is_empty() and not m.is_empty()
	for j: int in b:
		on = on and MapWallGates.gate_id_at(j) == GATE_BUERN
	for j: int in m:
		on = on and MapWallGates.gate_id_at(j) == GATE_MILIIM
	var off: bool = MapWallGates.gate_id_at(0) == "" and MapWallGates.gate_id_at(b[0] - GATE_WINDOW) == "" \
		and MapWallGates.gate_id_at(-1) == ""
	TestFixtures.check(res, "gate_id_at names the gate of each corridor cell and none off the corridors", on and off,
		"cells %d and %d" % [b.size(), m.size()])
	var closed: bool = MapWallGates.bits() == 0 and not MapWallGates.is_open(GATE_BUERN) \
		and not MapWallGates.is_open(GATE_MILIIM)
	TestFixtures.check(res, "with no reader every gate is closed", closed, "bits %d" % MapWallGates.bits())
	var forced: bool = MapWallGates.is_open(GATE_MILIIM, 2) and not MapWallGates.is_open(GATE_BUERN, 2) \
		and MapWallGates.is_open(GATE_BUERN, 1) and not MapWallGates.is_open(GATE_MILIIM, 1) \
		and not MapWallGates.is_open(GATE_BUERN, 0) and MapWallGates.is_open(GATE_MILIIM, 3)
	TestFixtures.check(res, "forced bits open each gate by its own bit in file order", forced, "")
	MapWallGates.set_reader(func(id: String) -> bool: return id == GATE_MILIIM)
	var one: int = MapWallGates.bits()
	var read: bool = MapWallGates.is_open(GATE_MILIIM) and not MapWallGates.is_open(GATE_BUERN)
	MapWallGates.set_reader(func(id: String) -> bool: return id == GATE_BUERN)
	var other: int = MapWallGates.bits()
	MapWallGates.set_reader(func(_id: String) -> bool: return true)
	var both: int = MapWallGates.bits()
	MapWallGates.set_reader(prev)
	TestFixtures.check(res, "the reader opens each gate alone and bits() sets bit 0 for the Buern gate",
		read and one == 2 and other == 1 and both == 3, "bits %d %d %d" % [one, other, both])


static func _case_gate_refresh(res: Dictionary) -> void:
	var prev: Callable = MapWallGates.reader()
	MapWallGates.set_reader(func(id: String) -> bool: return id == GATE_MILIIM)
	var k: int = MapGroupState.Kind.GATE
	var ch: int = MapGroupState.CH_LIFT
	var a: Vector2 = Vector2(MapGroupState.get_channel(k, 1, ch), MapGroupState.get_channel(k, 2, ch))
	MapWallGates.set_reader(Callable())
	var b: Vector2 = Vector2(MapGroupState.get_channel(k, 1, ch), MapGroupState.get_channel(k, 2, ch))
	MapWallGates.set_reader(prev)
	TestFixtures.check(res, "refresh writes 1 for an open gate and 0 for a closed one to the GATE row lift by number",
		a == Vector2(0.0, 1.0) and b == Vector2.ZERO, "open %s closed %s" % [str(a), str(b)])


static func _case_gate_nation_step(res: Dictionary) -> void:
	var g: Dictionary = _grids(SIDE, FLAT_CODE)
	for x: int in range(0, SIDE / 2):
		for y: int in SIDE:
			_put(g, "block_nation", x, y, 3)
	_put(g, "block_level", 5, 5, FLAT_CODE + 1)
	_put(g, "block_level", 25, 5, FLAT_CODE + 1)
	var ground: WalkGround = WalkGround.new(g, SIDE, SIDE)
	var pairs: Array[Vector2i] = [Vector2i(4 * SIDE + 4, 5 * SIDE + 5), Vector2i(4 * SIDE + 24, 5 * SIDE + 25),
		Vector2i(5 * SIDE + 4, 5 * SIDE + 5), Vector2i(5 * SIDE + 24, 5 * SIDE + 25),
		Vector2i(10 * SIDE + 4, 10 * SIDE + 5), Vector2i(10 * SIDE + 24, 10 * SIDE + 25)]
	var same: bool = ground.nation_of(pairs[0].x) == 3 and ground.nation_of(pairs[1].x) != 3
	for i: int in range(0, pairs.size(), 2):
		same = same and is_equal_approx(ground.step_cost(pairs[i].x, pairs[i].y),
			ground.step_cost(pairs[i + 1].x, pairs[i + 1].y))
	TestFixtures.check(res, "a step inside nation 3 costs the same as the same step outside", same, "")


#Walkable cells of list under the gate bits gates on a ground copy whose hook reads those bits.
static func _walkable_count(ground: WalkGround, list: PackedInt32Array, gates: int) -> int:
	var hook: Callable = ground.gate_hook
	ground.gate_hook = func(j: int) -> bool: return MapWallGates.passes(j, gates)
	var n: int = 0
	for j: int in list:
		n += int(ground.walkable(j))
	ground.gate_hook = hook
	return n


static func _case_gate_cells(res: Dictionary, ground: WalkGround) -> void:
	var b: PackedInt32Array = _gate_cells(GATE_BUERN)
	var m: PackedInt32Array = _gate_cells(GATE_MILIIM)
	var wall: PackedByteArray = _grid(&"wall_occ")
	var others: PackedInt32Array = PackedInt32Array()
	for list: PackedInt32Array in [b, m]:
		var c: int = list[list.size() / 2]
		for dy: int in range(-GATE_WINDOW, GATE_WINDOW + 1):
			for dx: int in range(-GATE_WINDOW, GATE_WINDOW + 1):
				var j: int = c + dy * ground.w + dx
				if j >= 0 and j < wall.size() and wall[j] == WalkGround.WALL_CELL and MapWallGates.gate_id_at(j) == "":
					others.append(j)
	var counts: Array[int] = []
	for gates: int in [0, 1, 2, 3]:
		counts.append_array([_walkable_count(ground, b, gates), _walkable_count(ground, m, gates),
			_walkable_count(ground, others, gates)])
	var closed: bool = not RouteMeasure.gate_open(b[0]) and not RouteMeasure.gate_open(m[0])
	TestFixtures.check(res, "one open gate opens only its own corridor; every other wall cell stays closed",
		closed and counts[3] > counts[0] and counts[4] == counts[1] and counts[7] > counts[1] and counts[6] == counts[0]
		and counts[9] == counts[3] and counts[10] == counts[7] and counts[2] + counts[5] + counts[8] + counts[11] == 0
		and others.size() > 0, "counts %s over %d other wall cells" % [str(counts), others.size()])


#True when a sampled point of a walk leg of m lies on a wall cell.
static func _samples_wall(ground: WalkGround, m: Dictionary, list: PackedInt32Array = PackedInt32Array()) -> bool:
	var wall: PackedByteArray = _grid(&"wall_occ")
	for leg: Dictionary in m.get("legs", []):
		var pts: PackedVector2Array = leg.get("pts", PackedVector2Array())
		for i: int in range(1, pts.size()):
			var steps: int = maxi(1, ceili(pts[i - 1].distance_to(pts[i]) / 0.5))
			for k: int in steps + 1:
				var c: Vector2i = MapSpace.img_to_block(pts[i - 1].lerp(pts[i], float(k) / float(steps)))
				var j: int = c.y * ground.w + c.x
				if j >= 0 and j < wall.size() and wall[j] == WalkGround.WALL_CELL and (list.is_empty() or list.has(j)):
					return true
	return false


static func _wkm(m: Dictionary) -> float:
	var rate: float = float(GuiTypes.travel_mode(Reachability.FOOT).get("km_per_day", 0))
	return float(m.get("minutes", 0)) * rate / 1440.0


static func _case_gate_routes(res: Dictionary, ground: WalkGround) -> void:
	var b: PackedInt32Array = _gate_cells(GATE_BUERN)
	var m: PackedInt32Array = _gate_cells(GATE_MILIIM)
	var routes: Array[Dictionary] = []
	for gates: int in [0, 1, 2, 3]:
		routes.append(RouteMeasure.measure(WESTVILLE, MARRIGWANI, Reachability.FOOT, false, gates))
	var closed: Dictionary = routes[0]
	var walk: Dictionary = RouteMeasure.foot(WESTVILLE, MARRIGWANI, true, false, 0)
	var caravan: Dictionary = RouteMeasure.measure(WESTVILLE, MARRIGWANI, "caravan")
	var road_km: float = 0.0
	for leg: Dictionary in caravan.get("legs", []):
		if String(leg.get("rate_key", "")) == "caravan":
			road_km += float(leg["km"])
	TestFixtures.check(res, "the caravan Westville to Marrigwani route keeps its %.1f km of caravan legs" % CARAVAN_ROAD_KM,
		bool(caravan["ok"]) and _near(road_km, CARAVAN_ROAD_KM), "%.1f km" % road_km)
	TestFixtures.check(res, "with the gates closed the Westville to Marrigwani route and walk sample no wall cell",
		bool(closed["ok"]) and not _samples_wall(ground, closed) and not _samples_wall(ground, walk),
		"ok %s" % str(closed["ok"]))
	var km: PackedFloat32Array = PackedFloat32Array()
	for r: Dictionary in routes:
		km.append(_wkm(r))
	var closed_walk: float = _wkm(walk)
	TestFixtures.check(res, "with the gates closed measure takes the 1706 km road chain and the end to end walk costs 1477 km",
		_near(km[0], GATE_ROAD_KM) and _near(closed_walk, GATE_VALLEY_KM),
		"road %.1f walk %.1f km" % [km[0], closed_walk])
	TestFixtures.check(res, "with both gates open the route passes both corridors at about 1044.5 km",
		_samples_wall(ground, routes[3], b) and _samples_wall(ground, routes[3], m) and _near(km[3], GATE_BOTH_KM),
		"%.1f km" % km[3])
	var own: bool = _samples_wall(ground, routes[1], b) and not _samples_wall(ground, routes[1], m) \
		and _samples_wall(ground, routes[2], m) and not _samples_wall(ground, routes[2], b)
	TestFixtures.check(res, "one gate alone routes through its own corridor only: 1571.1 km by Buern, 1606.4 km by Miliim",
		own and _near(km[1], GATE_BUERN_KM) and _near(km[2], GATE_MILIIM_KM),
		"Buern %.1f Miliim %.1f km" % [km[1], km[2]])
	TestFixtures.check(res, "opening a gate lowers the measured route: both < one gate < none",
		km[3] < km[1] and km[1] < km[0] and km[3] < km[2] and km[2] < km[0], "km %s" % str(km))
	var w1: float = _wkm(RouteMeasure.foot(WESTVILLE, MARRIGWANI, true, false, 1))
	var w2: float = _wkm(RouteMeasure.foot(WESTVILLE, MARRIGWANI, true, false, 2))
	var w3: float = _wkm(RouteMeasure.foot(WESTVILLE, MARRIGWANI, true, false, 3))
	TestFixtures.check(res, "one gate alone opens no shorter end to end walk; both gates match the measured route",
		_near(w1, closed_walk) and _near(w2, closed_walk) and _near(w3, km[3]),
		"walk %.1f %.1f %.1f km against closed %.1f and both %.1f km" % [w1, w2, w3, closed_walk, km[3]])


static func _near(got: float, want: float) -> bool:
	return absf(got - want) <= want * GATE_TOL


#Gated and closed foot minutes of four pairs: a route under any gate bits never takes longer than with every gate
#closed.
static func _case_gate_pairs(res: Dictionary) -> void:
	var home: Vector2 = LocationPointCases.home_px()
	var pairs: Array[Vector2] = [WESTVILLE, MARRIGWANI, home, SCAR, WESTVILLE, RIDGE_MPEVAN, MARRIGWANI, DIVINE]
	var kept: bool = true
	var rows: PackedStringArray = PackedStringArray()
	for i: int in range(0, pairs.size(), 2):
		var row: PackedInt32Array = PackedInt32Array()
		for gates: int in [0, 1, 2, 3]:
			row.append(int(RouteMeasure.measure(pairs[i], pairs[i + 1], Reachability.FOOT, false, gates)["minutes"]))
			kept = kept and row[gates] <= row[0]
		rows.append(str(row))
	TestFixtures.check(res, "foot minutes with gates open never exceed the minutes with every gate closed on 4 pairs",
		kept, "minutes per gate bits 0 to 3: %s" % ", ".join(rows))


static func _case_gate_memo(res: Dictionary) -> void:
	var home: Vector2 = LocationPointCases.home_px()
	var prev: Callable = MapWallGates.reader()
	MapWallGates.set_reader(Callable())
	RouteMeasure.reset()
	var rev: Vector2i = RouteMeasure.revisions()
	var closed: Dictionary = RouteMeasure.measure(home, SCAR, Reachability.FOOT)
	MapWallGates.set_reader(func(_id: String) -> bool: return true)
	var cold: bool = not RouteMeasure.memoized(home, SCAR, Reachability.FOOT)
	var open: Dictionary = RouteMeasure.measure(home, SCAR, Reachability.FOOT)
	var warm: bool = RouteMeasure.memoized(home, SCAR, Reachability.FOOT)
	MapWallGates.set_reader(Callable())
	var back: bool = RouteMeasure.memoized(home, SCAR, Reachability.FOOT) \
		and RouteMeasure.measure(home, SCAR, Reachability.FOOT) == closed
	MapWallGates.set_reader(prev)
	TestFixtures.check(res, "opening the gates moves the foot memo key and the result without a reset",
		cold and warm and back and int(open["minutes"]) < int(closed["minutes"]) and RouteMeasure.revisions() == rev,
		"cold %s warm %s back %s minutes %d to %d" % [str(cold), str(warm), str(back), int(closed["minutes"]),
		int(open["minutes"])])


#No foot edge or connector point of the network lies on a gate corridor, so the network weights need no gate bits.
static func _case_gate_network(res: Dictionary, net: RouteNetwork) -> void:
	var hits: int = 0
	var seen: int = 0
	for e: RouteEdge in net.edges:
		if (e.mode_mask & RouteMeasure.FOOT_MASK) == 0:
			continue
		var pts: PackedVector2Array = e.pts
		if pts.is_empty() and e.curve != null:
			for v: Vector3 in e.curve.get_baked_points():
				pts.append(MapSpace.map_to_img(Vector2(v.x, v.z)))
		for q: Vector2 in pts:
			var c: Vector2i = MapSpace.img_to_block(q)
			seen += 1
			if MapWallGates.gate_id_at(c.y * MapConst.BLOCKS_X + c.x) != "":
				hits += 1
	TestFixtures.check(res, "no foot edge or connector point lies on a gate corridor cell", hits == 0 and seen > 0,
		"%d of %d points" % [hits, seen])


static func _case_step_mult(res: Dictionary) -> void:
	var km: float = 0.37
	var same: int = 0
	var why: String = ""
	for on: bool in [true, false]:
		for rise: int in range(-2, 3):
			for exempt: bool in [false, true]:
				var kind: String = FootCost.kind_of(on, rise)
				var want: float = INF if kind == "" else km * FootCost.mult(kind, exempt)
				var m: float = FootCost.step_mult(on, rise, exempt)
				var got: float = INF if is_inf(m) else km * m
				var cost: float = FootCost.step_cost(km, on, rise, exempt)
				if got == want and cost == want:
					same += 1
				elif why.is_empty():
					why = " on %s rise %d exempt %s: %s %s %s" % [on, rise, exempt, got, cost, want]
	TestFixtures.check(res, "step price: step_mult times km equals step_cost for on and off path, rises -2 to 2, both"
		+ " classes", same == 20, "%d of 20%s" % [same, why])


#Trails, streets, decks over water, rail bed, three terrace codes and wall cells whose gate hook opens every even column.
static func _mixed_grids(rng: RandomNumberGenerator, side: int) -> Dictionary:
	var g: Dictionary = _grids(side, FLAT_CODE)
	for y: int in side:
		for x: int in side:
			_put(g, "block_level", x, y, rng.randi_range(FLAT_CODE, FLAT_CODE + 2), side)
			var roll: float = rng.randf()
			if roll < 0.15:
				_put(g, "trail_mask", x, y, 1, side)
			elif roll < 0.25:
				_put(g, "occupancy", x, y, WalkGround.OCC_STREET, side)
			elif roll < 0.3:
				_put(g, "bridge_occ", x, y, WalkGround.DECK, side)
				_put(g, "river_mask", x, y, 1, side)
			elif roll < 0.4:
				_put(g, "rail_mask", x, y, WalkGround.RAIL_BED, side)
			elif roll < 0.5:
				_put(g, "wall_occ", x, y, WalkGround.WALL_CELL, side)
	return g


static func _mixed_ground(g: Dictionary, side: int) -> WalkGround:
	var ground: WalkGround = WalkGround.new(g, side, side)
	ground.gate_hook = func(j: int) -> bool: return j % side % 2 == 0
	return ground


#Ground of the blocks src of g (side wide) laid out w by h; a block of -1 is a plain cliff CLIFF_CODE high.
static func _slice(g: Dictionary, side: int, src: PackedInt32Array, w: int, h: int, hook: Callable) -> WalkGround:
	var out: Dictionary = {}
	for key: String in WalkGround.KEYS:
		var a: PackedByteArray = PackedByteArray()
		a.resize(src.size())
		for i: int in src.size():
			if src[i] >= 0:
				a[i] = (g[key] as PackedByteArray)[src[i]]
			else:
				a[i] = CLIFF_CODE if key == "block_level" else 0
		out[key] = a
	var ground: WalkGround = WalkGround.new(out, w, h)
	ground.gate_hook = func(j: int) -> bool: return src[j] >= 0 and bool(hook.call(src[j] % side))
	return ground


static func _case_ground_steps(res: Dictionary) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = MIX_SEED
	var g: Dictionary = _mixed_grids(rng, MIX_SIDE)
	var ground: WalkGround = _mixed_ground(g, MIX_SIDE)
	var column_hook: Callable = func(x: int) -> bool: return x % 2 == 0
	var steps: int = 0
	var finite: int = 0
	var bad: int = 0
	var why: String = ""
	for exempt: bool in [false, true]:
		ground.exempt = exempt
		for y: int in MIX_SIDE:
			for x: int in MIX_SIDE:
				var a: int = y * MIX_SIDE + x
				if not ground.walkable(a):
					continue
				for k: int in 8:
					var nx: int = x + GridWalkSearch.DX[k]
					var ny: int = y + GridWalkSearch.DY[k]
					if nx < 0 or ny < 0 or nx >= MIX_SIDE or ny >= MIX_SIDE or not ground.walkable(ny * MIX_SIDE + nx):
						continue
					var b: int = ny * MIX_SIDE + nx
					var src: PackedInt32Array = PackedInt32Array([a, b] if k < 4 else [a, -1, -1, b])
					var pair_ground: WalkGround = _slice(g, MIX_SIDE, src, 2, 1 if k < 4 else 2, column_hook)
					pair_ground.exempt = exempt
					var r: Dictionary = pair_ground.search().find(Vector2i(0, 0), Vector2i(1, 0) if k < 4 else Vector2i(1, 1))
					var want: float = ground.step_cost(a, b)
					var got: float = float(r["w"]) if bool(r["ok"]) else INF
					steps += 1
					finite += 0 if is_inf(want) else 1
					if got != want:
						bad += 1
						if why.is_empty():
							why = " first %d to %d: %s vs %s" % [a, b, got, want]
	TestFixtures.check(res, "ground search: every neighbour step of a mixed test ground costs what WalkGround.step_cost"
		+ " gives", bad == 0 and finite > 0 and finite < steps, "%d mismatches over %d steps, %d finite%s" % [bad,
		steps, finite, why])


static func _case_reference_pairs(res: Dictionary) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = REF_SEED
	var ground: WalkGround = _mixed_ground(_mixed_grids(rng, REF_SIDE), REF_SIDE)
	var s: GridWalkSearch = ground.search()
	var ref: GridWalkSearch = ground.search()
	ref.heuristic_rate = 0.0
	var same: int = 0
	var found: int = 0
	var why: String = ""
	for i: int in REF_PAIRS:
		ground.exempt = i % 2 == 1
		var a: Vector2i = Vector2i(rng.randi_range(0, REF_SIDE - 1), rng.randi_range(0, REF_SIDE - 1))
		var b: Vector2i = Vector2i(rng.randi_range(0, REF_SIDE - 1), rng.randi_range(0, REF_SIDE - 1))
		var equal: bool = true
		for pad: float in [GridWalkSearch.PAD, GridWalkSearch.WIDE_PAD]:
			var r: Dictionary = s.find(a, b, pad)
			var want: Dictionary = ref.find(a, b, pad)
			var ok: bool = bool(r["ok"])
			equal = equal and ok == bool(want["ok"]) and (not ok or absf(float(r["w"]) - float(want["w"])) < EPS)
			found += 1 if ok else 0
		same += 1 if equal else 0
		if not equal and why.is_empty():
			why = " first pair %s to %s" % [a, b]
	TestFixtures.check(res, "ground search: %d seeded end pairs equal a reference search with no heuristic in ok and w"
		% REF_PAIRS, same == REF_PAIRS and found > 0, "%d of %d, %d found%s" % [same, REF_PAIRS, found, why])


#[ground, from, to, pad, bound] of PIECE_CASES searches: a bound limited miss, a walled off goal, a narrow miss the wide
#pad finds, and seeded pairs on the mixed ground with every fourth bound just under the found weight.
static func _piece_cases() -> Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = REF_SEED + 1
	var mixed: WalkGround = _mixed_ground(_mixed_grids(rng, REF_SIDE), REF_SIDE)
	var walled: Dictionary = _grids(REF_SIDE, FLAT_CODE)
	for k: int in 8:
		_put(walled, "wall_occ", 5 + GridWalkSearch.DX[k], 5 + GridWalkSearch.DY[k], WalkGround.WALL_CELL, REF_SIDE)
	var split: Dictionary = {}
	for key: String in WalkGround.KEYS:
		var a: PackedByteArray = PackedByteArray()
		a.resize(SPLIT_W * SPLIT_H)
		a.fill(FLAT_CODE if key == "block_level" else 0)
		split[key] = a
	for x: int in SPLIT_W:
		if x != SPLIT_GAP:
			var wall: PackedByteArray = split["wall_occ"]
			wall[(SPLIT_H >> 1) * SPLIT_W + x] = WalkGround.WALL_CELL
	var flat: WalkGround = WalkGround.new(_grids(REF_SIDE, FLAT_CODE), REF_SIDE, REF_SIDE)
	var half: float = float(flat.search().find(Vector2i(2, 2), Vector2i(40, 30))["w"]) * 0.5
	var cases: Array = [
		[flat, Vector2i(2, 2), Vector2i(40, 30), GridWalkSearch.PAD, half],
		[WalkGround.new(walled, REF_SIDE, REF_SIDE), Vector2i(30, 30), Vector2i(5, 5), GridWalkSearch.PAD, INF],
		[WalkGround.new(split, SPLIT_W, SPLIT_H), Vector2i(SPLIT_W >> 1, 10), Vector2i(SPLIT_W >> 1, SPLIT_H - 10),
			GridWalkSearch.WIDE_PAD, INF]]
	var s: GridWalkSearch = mixed.search()
	while cases.size() < PIECE_CASES:
		var a: Vector2i = Vector2i(rng.randi_range(0, REF_SIDE - 1), rng.randi_range(0, REF_SIDE - 1))
		var b: Vector2i = Vector2i(rng.randi_range(0, REF_SIDE - 1), rng.randi_range(0, REF_SIDE - 1))
		var pad: float = GridWalkSearch.PAD if cases.size() % 2 == 0 else GridWalkSearch.WIDE_PAD
		var bound: float = INF
		if cases.size() % 4 == 0:
			var w: float = float(s.find(a, b, pad)["w"])
			bound = w * BOUND_BELOW if not is_inf(w) else INF
		cases.append([mixed, a, b, pad, bound])
	return cases


static func _same_walk(a: Dictionary, b: Dictionary) -> bool:
	return bool(a["ok"]) == bool(b["ok"]) and bool(a["limited"]) == bool(b["limited"]) and float(a["w"]) == float(b["w"]) \
		and a["pts"] == b["pts"] and a["parts"] == b["parts"]


static func _case_pieces(res: Dictionary) -> void:
	var cases: Array = _piece_cases()
	var same: int = 0
	var calls: int = 0
	var why: String = ""
	var kinds: Array[String] = []
	for i: int in cases.size():
		var c: Array = cases[i]
		var s: GridWalkSearch = (c[0] as WalkGround).search()
		var want: Dictionary = s.find(c[1], c[2], c[3], c[4])
		if i < 3:
			var narrow: Dictionary = s.find(c[1], c[2], GridWalkSearch.PAD, c[4])
			kinds.append("%s/%s/%s" % [want["ok"], want["limited"], narrow["ok"]])
		var equal: bool = true
		for pops: int in PIECE_POPS:
			var got: Dictionary = _in_pieces(s, c, pops, -1)
			calls += int(got["calls"])
			equal = equal and _same_walk(got, want)
		var clocked: Dictionary = _in_pieces(s, c, -1, 0)
		equal = equal and _same_walk(clocked, want)
		same += 1 if equal else 0
		if not equal and why.is_empty():
			why = " first case %d" % i
	var shaped: bool = kinds == ["false/true/false", "false/false/false", "true/false/false"]
	TestFixtures.check(res, "ground search: advance in pieces of 1, 7 and 250 pops equals find", same == PIECE_CASES
		and shaped, "%d of %d, %d advance calls, special cases %s%s" % [same, PIECE_CASES, calls, str(kinds), why])


#The walk of case c searched by begin, advance in pieces of pops or until the clock passes until_usec, then result.
static func _in_pieces(s: GridWalkSearch, c: Array, pops: int, until_usec: int) -> Dictionary:
	var calls: int = 0
	if s.begin(c[1], c[2], c[3], c[4]):
		var state: int = GridWalkSearch.RUNNING
		while state == GridWalkSearch.RUNNING:
			state = s.advance(until_usec, pops)
			calls += 1
	else:
		calls += 1
		if s.advance(until_usec, pops) != GridWalkSearch.MISS:
			return {"ok": true, "limited": true, "w": NAN, "pts": PackedVector2Array(), "parts": {}, "calls": calls}
	var out: Dictionary = s.result()
	out["calls"] = calls
	return out


#A route pass, its parked walk search and the trips it gives on the baked map, with the trip access table off where a
#check needs cold entry walks.
static func _case_parked(res: Dictionary) -> void:
	var home: Vector2 = LocationPointCases.home_px()
	if not MapData.has_bake() or MapData.routes() == null or RouteMeasure.walk_ground() == null or home.x < 0.0:
		TestFixtures.skip(res, "route passes on the baked map", "no bake, network, walk ground or guild home")
		return
	var scar: Vector2 = _named_target(PARK_SCAR)
	var start: Vector2 = LocationPoint.trip_start(scar, PARK_MODE)
	RouteMeasure.use_trip_access(false)
	_case_park_memos(res, start, scar)
	_case_park_restores(res, start, scar)
	_case_park_drops(res, home, start, scar)
	_case_park_pops(res, start, scar)
	_case_park_sync(res, start, scar)
	_case_park_other(res, start, scar)
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	_case_park_table(res)
	RouteMeasure.reset()


static func _named_target(target_name: String) -> Vector2:
	for row: Array in TripPlanTests.NAMED_TARGETS:
		if String(row[0]) == target_name:
			return row[1]
	return Vector2(-1.0, -1.0)


#Trip, foot and entry memo sizes.
static func _memo_sizes() -> Vector3i:
	return Vector3i(RouteMeasure._trip_memo.size(), RouteMeasure._foot_memo.size(), RouteMeasure._entry_memo.size())


#One pass of the cold trip under the pop limit: true when it parked a walk and was dropped.
static func _park_pass(mode: String, from: Vector2, to: Vector2, exempt: bool = false, gates: int = -1) -> bool:
	RouteMeasure.defer_begin(-1, PARK_POPS)
	RouteMeasure.trip(mode, from, to, exempt, -1, gates)
	return RouteMeasure.defer_end() and RouteMeasure.parked()


#The trip of passes repeated until one is not dropped, the parked walk advanced between them by pops pops or until
#budget_usec passes: [trip, advances, passes, longest call usec]; an empty trip past PARK_CALLS calls.
static func _passed_trip(mode: String, from: Vector2, to: Vector2, budget_usec: int, pops: int) -> Array:
	var advances: int = 0
	var passes: int = 0
	var longest: int = 0
	while advances + passes < PARK_CALLS:
		var t0: int = Time.get_ticks_usec()
		if RouteMeasure.parked():
			RouteMeasure.defer_advance(budget_usec, pops)
			advances += 1
			longest = maxi(longest, Time.get_ticks_usec() - t0)
			continue
		RouteMeasure.defer_begin(budget_usec, pops)
		var trip: Dictionary = RouteMeasure.trip(mode, from, to)
		var dropped: bool = RouteMeasure.defer_end()
		passes += 1
		longest = maxi(longest, Time.get_ticks_usec() - t0)
		if not dropped:
			return [trip, advances, passes, longest]
	return [{}, advances, passes, longest]


static func _advance_all() -> int:
	var calls: int = 0
	while RouteMeasure.parked() and calls < PARK_CALLS:
		RouteMeasure.defer_advance(-1, PARK_POPS)
		calls += 1
	return calls


static func _case_park_memos(res: Dictionary, start: Vector2, scar: Vector2) -> void:
	RouteMeasure.reset()
	var before: Vector3i = _memo_sizes()
	var parked: bool = _park_pass(PARK_MODE, start, scar)
	var after: Vector3i = _memo_sizes()
	TestFixtures.check(res, "parked search: a pass that parks a walk writes no trip, foot or entry memo key",
		parked and before == after and not RouteMeasure.trip_memoized(PARK_MODE, start, scar),
		"parked %s sizes %s then %s" % [str(parked), str(before), str(after)])


static func _case_park_restores(res: Dictionary, start: Vector2, scar: Vector2) -> void:
	RouteMeasure.reset()
	var gates: int = 1
	var parked: bool = _park_pass(PARK_MODE, start, scar, true, gates)
	var key: Array = RouteMeasure._park.get("key", []) if parked else []
	var ground: WalkGround = RouteMeasure.walk_ground()
	var classes: Array[bool] = []
	var bits: Array[int] = []
	var calls: int = 0
	while RouteMeasure.parked() and calls < PARK_CALLS:
		RouteMeasure.defer_advance(-1, PARK_POPS)
		calls += 1
		classes.append(ground.exempt)
		bits.append(RouteMeasure._gates)
	var stored: bool = key.size() == 4 and bool(key[2]) and int(key[3]) == gates and RouteMeasure._walk_memo.has(key)
	TestFixtures.check(res, "parked search: the walk class is the caller's value after every advance",
		parked and calls > 0 and not classes.has(true) and stored,
		"parked %s, %d advances, exempt seen %s, key %s stored %s" % [str(parked), calls, str(classes.has(true)),
		str(key), str(stored)])
	TestFixtures.check(res, "parked search: the gate bits are the caller's values after every advance",
		parked and calls > 0 and bits.count(0) == bits.size() and stored,
		"parked %s, %d advances, bits other than 0 %d" % [str(parked), calls, bits.size() - bits.count(0)])


static func _case_park_drops(res: Dictionary, home: Vector2, start: Vector2, scar: Vector2) -> void:
	RouteMeasure.reset()
	var parked: bool = _park_pass(PARK_MODE, start, scar)
	RouteMeasure.reset()
	var dropped: bool = parked and not RouteMeasure.parked()
	var got: Array = _passed_trip(PARK_MODE, start, scar, -1, PARK_POPS)
	RouteMeasure.reset()
	var want: Dictionary = RouteMeasure.trip(PARK_MODE, start, scar)
	TestFixtures.check(res, "parked search: a reset drops the parked walk and the next passes equal a fresh synchronous trip",
		dropped and got[0] == want and bool(want["ok"]), "dropped %s, %d advances, %d passes, minutes %s against %s"
		% [str(dropped), got[1], got[2], str((got[0] as Dictionary).get("minutes")), str(want.get("minutes"))])
	RouteMeasure.reset()
	parked = _park_pass(PARK_MODE, start, scar)
	var link: Array = _trail_link(home, Vector2i(40, 0))
	var trail0: int = MapTrailPatch.revision()
	MapTrailPatch.apply([{"cells": link}])
	var moved: bool = MapTrailPatch.revision() > trail0
	var gone: bool = RouteMeasure.defer_advance(-1, PARK_POPS) and not RouteMeasure.parked()
	var patched: Array = _passed_trip(PARK_MODE, start, scar, -1, PARK_POPS)
	RouteMeasure.reset()
	var fresh: Dictionary = RouteMeasure.trip(PARK_MODE, start, scar)
	MapTrailPatch.clear()
	RouteMeasure.reset()
	TestFixtures.check(res, "parked search: a patch revision move drops the parked walk and the next passes equal a fresh trip",
		parked and not link.is_empty() and moved and gone and patched[0] == fresh and bool(fresh["ok"]),
		"parked %s link %d moved %s gone %s, minutes %s against %s" % [str(parked), link.size(), str(moved), str(gone),
		str((patched[0] as Dictionary).get("minutes")), str(fresh.get("minutes"))])


static func _case_park_pops(res: Dictionary, start: Vector2, scar: Vector2) -> void:
	RouteMeasure.reset()
	var parked: bool = _park_pass(PARK_MODE, start, scar)
	var steps: int = 0
	var most: int = 0
	var over: int = 0
	while RouteMeasure.parked() and steps < PARK_CALLS:
		var s: GridWalkSearch = RouteMeasure._park_search
		var stage: int = int(RouteMeasure._park["stage"])
		var before: int = s.closed
		RouteMeasure.defer_advance(-1, PARK_STEP_POPS)
		if RouteMeasure.parked() and int(RouteMeasure._park["stage"]) == stage:
			steps += 1
			most = maxi(most, s.closed - before)
			over += 1 if s.closed - before > PARK_STEP_POPS else 0
	TestFixtures.check(res, "parked search: an advance of %d pops closes at most %d cells"
		% [PARK_STEP_POPS, PARK_STEP_POPS], parked and steps >= 3 and most > 0 and over == 0,
		"parked %s, %d advances in one stage, most closed %d, over %d" % [str(parked), steps, most, over])


static func _case_park_sync(res: Dictionary, start: Vector2, scar: Vector2) -> void:
	RouteMeasure.reset()
	var parked: bool = _park_pass(PARK_MODE, start, scar)
	var key: Array = RouteMeasure._park.get("key", []) if parked else []
	var before: Vector3i = _memo_sizes()
	var trip: Dictionary = RouteMeasure.trip(PARK_MODE, start, scar)
	var foot: Dictionary = RouteMeasure.measure(start, scar, "foot")
	var after: Vector3i = _memo_sizes()
	var grew: int = int(after.x > before.x) + int(after.y > before.y) + int(after.z > before.z)
	var calls: int = _advance_all()
	var finished: bool = not RouteMeasure.parked() and RouteMeasure._walk_memo.has(key)
	RouteMeasure.reset()
	var fresh: Dictionary = RouteMeasure.trip(PARK_MODE, start, scar)
	TestFixtures.check(res, "parked search: a synchronous trip made while a walk is parked writes its trip, foot and entry "
		+ "memo keys and equals the trip of a fresh process state, and the parked walk still finishes",
		parked and grew == 3 and trip == fresh and bool(foot.get("ok", false)) and finished,
		"parked %s, %d of 3 memos, equal %s, finished %s after %d advances" % [str(parked), grew, str(trip == fresh),
		str(finished), calls])


static func _case_park_other(res: Dictionary, start: Vector2, scar: Vector2) -> void:
	RouteMeasure.reset()
	var parked: bool = _park_pass(PARK_MODE, start, scar)
	var key: Array = (RouteMeasure._park.get("key", []) as Array).duplicate()
	var other: Vector2 = _named_target(PARK_OTHER)
	RouteMeasure.defer_begin(-1, PARK_POPS)
	RouteMeasure.trip(PARK_MODE, LocationPoint.trip_start(other, PARK_MODE), other)
	var dropped: bool = RouteMeasure.defer_end()
	var kept: bool = RouteMeasure.parked() and RouteMeasure._park["key"] == key
	RouteMeasure.reset()
	TestFixtures.check(res, "parked search: a pass that meets a parked walk of another key leaves that walk parked and is "
		+ "dropped", parked and dropped and kept, "parked %s dropped %s kept %s" % [str(parked), str(dropped), str(kept)])


#PARK_TRIPS trips of the trip table targets, each searched cold by passes on the frame budget and again synchronously
#after a reset; the Ridge Mpevan and Effarswyd rows run with the table off.
static func _case_park_table(res: Dictionary) -> void:
	var modes: Array = TripPlanner.ROWS.keys()
	modes.sort()
	var trips: Array = [[PARK_RIDGE, "train", false], [PARK_SCAR, "caravan", false]]
	var k: int = 0
	for row: Array in TripPlanTests.NAMED_TARGETS:
		if trips.size() >= PARK_TRIPS:
			break
		if String(row[0]) == PARK_RIDGE or String(row[0]) == PARK_SCAR:
			continue
		trips.append([String(row[0]), String(modes[k % modes.size()]), true])
		k += 1
	var same: int = 0
	var parks: int = 0
	var longest: int = 0
	var first: String = ""
	var widest: Array[Vector2i] = []
	for t: Array in trips:
		var to: Vector2 = _named_target(String(t[0]))
		var from: Vector2 = LocationPoint.trip_start(to, String(t[1]))
		RouteMeasure.use_trip_access(bool(t[2]))
		RouteMeasure.reset()
		var got: Array = _passed_trip(String(t[1]), from, to, PARK_BUDGET_USEC, -1)
		widest = _widest_ends(widest)
		RouteMeasure.reset()
		var want: Dictionary = RouteMeasure.trip(String(t[1]), from, to)
		parks += int(got[1])
		longest = maxi(longest, int(got[3]))
		if got[0] == want:
			same += 1
		elif first.is_empty():
			first = " first miss %s %s" % [str(t[0]), str(t[1])]
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	var growth: String = ""
	if not widest.is_empty():
		var ground: WalkGround = RouteMeasure.walk_ground()
		var s: GridWalkSearch = ground.search()
		var t0: int = Time.get_ticks_usec()
		s.begin(widest[0], widest[1], GridWalkSearch.WIDE_PAD)
		var cells: int = GridWalkSearch.window(widest[0], widest[1], GridWalkSearch.WIDE_PAD, ground.w, ground.h).get_area()
		growth = "; first growth of the widest window %d cells %d us" % [cells, Time.get_ticks_usec() - t0]
	TestFixtures.check(res, "parked search: begin, advance until done and a second pass give the trip the synchronous "
		+ "call gives",
		same == trips.size() and trips.size() == PARK_TRIPS and parks > 0,
		"%d of %d, %d advances, longest pass or advance %d us on a %d us budget%s%s"
		% [same, trips.size(), parks, longest, PARK_BUDGET_USEC, first, growth])


#The ends of the widest wide-pad window among held and the walks the memo holds.
static func _widest_ends(held: Array[Vector2i]) -> Array[Vector2i]:
	var ground: WalkGround = RouteMeasure.walk_ground()
	var out: Array[Vector2i] = held
	var most: int = 0
	if not held.is_empty():
		most = GridWalkSearch.window(held[0], held[1], GridWalkSearch.WIDE_PAD, ground.w, ground.h).get_area()
	for key: Array in RouteMeasure._walk_memo.keys():
		var area: int = GridWalkSearch.window(key[0], key[1], GridWalkSearch.WIDE_PAD, ground.w, ground.h).get_area()
		if area > most:
			most = area
			out = [key[0], key[1]]
	return out


static func _narrow_ground() -> WalkGround:
	var g: Dictionary = _grids(NARROW_SIDE, FLAT_CODE)
	for y: int in NARROW_SIDE:
		if y != NARROW_GAP_Y:
			_put(g, "wall_occ", NARROW_WALL_X, y, WalkGround.WALL_CELL, NARROW_SIDE)
	return WalkGround.new(g, NARROW_SIDE, NARROW_SIDE)


#Makes ground the walk ground of RouteMeasure under the current revisions.
static func _use_ground(ground: WalkGround) -> void:
	RouteMeasure._sync_revisions()
	RouteMeasure._ground = ground
	RouteMeasure._search = ground.search()


static func _found_of(ground: WalkGround, pb: Vector2i, qb: Vector2i, limit: int, exempt: bool) -> Dictionary:
	ground.exempt = exempt
	var found: Dictionary = RouteMeasure._searched_walk(ground, pb, qb, RouteMeasure._limit_km(limit))
	ground.exempt = false
	return found


static func _found_km(ground: WalkGround, pb: Vector2i, qb: Vector2i, bound: float, exempt: bool = false) -> Dictionary:
	ground.exempt = exempt
	var found: Dictionary = RouteMeasure._searched_walk(ground, pb, qb, bound)
	ground.exempt = false
	return found


static func _same_found(a: Dictionary, b: Dictionary) -> bool:
	return bool(a["ok"]) == bool(b["ok"]) and a["w"] == b["w"] and a["pts"] == b["pts"] and a["parts"] == b["parts"]


static func _forget_walks() -> void:
	RouteMeasure._narrow_miss.clear()
	RouteMeasure._wide_miss.clear()
	RouteMeasure._walk_memo.clear()


static func _case_narrow_miss(res: Dictionary) -> void:
	var ground: WalkGround = _narrow_ground()
	RouteMeasure.reset()
	_use_ground(ground)
	var a: Vector2i = NARROW_A
	var b: Vector2i = NARROW_B
	var narrow: Dictionary = ground.search().find(a, b)
	var first: Dictionary = _found_of(ground, a, b, -1, false)
	var held: int = RouteMeasure._narrow_miss.size()
	var calls: Array = [[b, a, -1, false], [a, b, -1, true], [a, b, NARROW_LIMIT, false]]
	var skips0: int = RouteMeasure.narrow_skips()
	var got: Array[Dictionary] = []
	for c: Array in calls:
		if int(c[2]) >= 0:
			RouteMeasure._walk_memo.clear()
		got.append(_found_of(ground, c[0], c[1], c[2], c[3]))
	var skips: int = RouteMeasure.narrow_skips() - skips0
	var same: int = 0
	for i: int in calls.size():
		_forget_walks()
		var c: Array = calls[i]
		var ref: Dictionary = _found_of(ground, c[0], c[1], c[2], c[3])
		same += 1 if bool(ref["ok"]) and _same_found(got[i], ref) else 0
	TestFixtures.check(res, "narrow miss: the reversed ends, the other class and another limit of a walk whose narrow "
		+ "window missed start in the wide window, and each result equals the result with the record cleared",
		not bool(narrow["ok"]) and bool(first["ok"]) and held == 1 and skips == calls.size() and same == calls.size(),
		"narrow ok %s, first ok %s, %d held, %d skips, %d of %d equal" % [bool(narrow["ok"]), bool(first["ok"]), held,
		skips, same, calls.size()])
	_forget_walks()
	var cut: Dictionary = _found_of(ground, a, b, NARROW_BOUND_LIMIT, false)
	var cut_held: int = RouteMeasure._narrow_miss.size()
	skips0 = RouteMeasure.narrow_skips()
	_found_of(ground, a, b, -1, false)
	var cut_skips: int = RouteMeasure.narrow_skips() - skips0
	TestFixtures.check(res, "narrow miss: a bounded narrow search that stops at its bound records nothing",
		bool(cut["limited"]) and cut_held == 0 and cut_skips == 0, "limited %s, %d held, %d skips"
		% [bool(cut["limited"]), cut_held, cut_skips])
	_case_narrow_clears(res, ground)
	_case_narrow_parked(res, ground)
	RouteMeasure.reset()


static func _case_narrow_clears(res: Dictionary, ground: WalkGround) -> void:
	var searched: int = 0
	_forget_walks()
	_found_of(ground, NARROW_A, NARROW_B, -1, false)
	RouteMeasure.reset()
	_use_ground(ground)
	searched += 1 if _narrow_again(ground) else 0
	RouteMeasure._rev = Vector2i(-2, -2)
	RouteMeasure._sync_revisions()
	var cleared: bool = RouteMeasure._narrow_miss.is_empty()
	_use_ground(ground)
	searched += 1 if cleared and _narrow_again(ground) else 0
	var prev: int = RouteMeasure._gate_enter(1)
	RouteMeasure._walk_memo.clear()
	searched += 1 if _narrow_again(ground) else 0
	RouteMeasure._gate_leave(prev)
	TestFixtures.check(res, "narrow miss: reset, a patch revision move and other gate bits each search the narrow "
		+ "window again", searched == NARROW_SUBCASES, "%d of %d" % [searched, NARROW_SUBCASES])


#True when a walk of the pair began in the narrow window and recorded its miss.
static func _narrow_again(ground: WalkGround) -> bool:
	var skips0: int = RouteMeasure.narrow_skips()
	var held: int = RouteMeasure._narrow_miss.size()
	var found: Dictionary = _found_of(ground, NARROW_A, NARROW_B, -1, false)
	return bool(found["ok"]) and RouteMeasure.narrow_skips() == skips0 and RouteMeasure._narrow_miss.size() == held + 1


static func _case_narrow_parked(res: Dictionary, ground: WalkGround) -> void:
	_forget_walks()
	var sync: Dictionary = _found_of(ground, NARROW_A, NARROW_B, -1, false)
	RouteMeasure._walk_memo.clear()
	var skips0: int = RouteMeasure.narrow_skips()
	RouteMeasure.defer_begin(-1, PARK_POPS)
	_found_of(ground, NARROW_A, NARROW_B, -1, false)
	var dropped: bool = RouteMeasure.defer_end()
	var calls: int = _advance_all()
	var held: Variant = RouteMeasure._walk_memo.get([NARROW_A, NARROW_B, false, RouteMeasure._gates], null)
	var parked: Dictionary = (held as Array)[0] if held is Array else {}
	TestFixtures.check(res, "narrow miss: a parked walk of a known pair equals the synchronous walk",
		dropped and calls > 0 and not parked.is_empty() and _same_found(parked, sync)
		and RouteMeasure.narrow_skips() - skips0 == 1, "dropped %s, %d advances, held %s, %d skips" % [dropped, calls,
		not parked.is_empty(), RouteMeasure.narrow_skips() - skips0])


#Entry walk lists of p for both classes, masks and directions under gate bits 0.
static func _hall_lists(p: Vector2) -> Array:
	var out: Array = []
	for exempt: bool in [false, true]:
		for mask: int in [TripPlanner.ROAD_MASK, RouteEdge.MODE_FOOT]:
			for outward: bool in [true, false]:
				out.append(RouteMeasure.entry_walks(p, outward, exempt, mask, -1, {}, 0))
	return out


static func _place_hall(site: Dictionary) -> void:
	GuildHallState.clear()
	GuildHallSetup.found(site, GuildHallSetup.LOADOUT_DEFAULT)
	MapTerrainPatch.apply_state()
	MapTerrainPatch.wait()
	RouteMeasure.reset()


static func _clear_hall() -> void:
	GuildHallSetup.reset()
	GuildRailLink.sync(MapData.routes())
	MapTerrainPatch.clear()
	RouteMeasure.reset()


#The first settlement label point in record order whose entry rows on both masks, in both directions, all serve;
#Vector2(-1, -1) for none.
static func kept_target(net: RouteNetwork, home: Vector2) -> Vector2:
	var ms: MapSettlements = MapSettlements.load_default()
	if ms == null:
		return Vector2(-1.0, -1.0)
	var prev: int = RouteMeasure._gate_enter(0)
	var out: Vector2 = Vector2(-1.0, -1.0)
	for i: int in ms.count():
		var rec: Dictionary = ms.record(i)
		var q: Vector2 = Vector2(float(rec.get("label_x", -1)), float(rec.get("label_z", -1)))
		if q.x < 0.0 or q == home:
			continue
		var kept: bool = true
		for mask: int in [TripPlanner.ROAD_MASK, RouteEdge.MODE_FOOT]:
			for outward: bool in [true, false]:
				var rows: Array[Dictionary] = []
				kept = kept and RouteMeasure._baked_entries(net, q, outward, false, mask, -1, {}, rows)
		if kept:
			out = q
			break
	RouteMeasure._gate_leave(prev)
	return out


static func _case_hall_warm(res: Dictionary) -> void:
	var net: RouteNetwork = MapData.routes()
	if not MapData.has_bake() or net == null or RouteMeasure.walk_ground() == null or GuildHallState.is_placed():
		TestFixtures.skip(res, "hall warm on the baked map", "no bake, network or walk ground, or a hall is placed")
		return
	var miliim: Array[Dictionary] = GuildSites.sites(GuildSites.nation_id(HALL_MILIIM))
	var sites: Array[Dictionary] = [GuildHallSetup.default_site()]
	if not miliim.is_empty():
		sites.append(miliim[0])
	_place_hall(sites[0])
	var p: Vector2 = LocationPoint.home().img_px
	var fresh: Array = _hall_lists(p)
	RouteMeasure.reset()
	var gates0: int = RouteMeasure._gates
	var depth0: int = RouteMeasure._gate_depth
	RouteMeasure.warm_start(p, false, 0)
	RouteMeasure.warm_start(p, true, 0)
	var calm: bool = not RouteMeasure.walk_ground().exempt and RouteMeasure._gates == gates0 \
		and RouteMeasure._gate_depth == depth0
	var searched0: int = RouteMeasure.walk_searches()
	var warm: Array = _hall_lists(p)
	var searched: int = RouteMeasure.walk_searches() - searched0
	var equal: int = 0
	for i: int in mini(fresh.size(), warm.size()):
		equal += 1 if fresh[i] == warm[i] else 0
	TestFixtures.check(res, "hall warm: after reset and warm_start the entry walks of the hall point search no walk and "
		+ "equal the lists of a fresh state", searched == 0 and equal == HALL_LISTS, "%d searches, %d of %d lists"
		% [searched, equal, HALL_LISTS])
	TestFixtures.check(res, "hall warm: warm_start leaves ground.exempt false and the gate bits as they were", calm)
	var quiet: int = 0
	var notes: PackedStringArray = []
	for site: Dictionary in sites:
		_place_hall(site)
		var home: Vector2 = LocationPoint.home().img_px
		var t: Vector2 = kept_target(net, home)
		RouteMeasure.reset()
		RouteMeasure.warm_start(home, false, 0)
		var s0: int = RouteMeasure.walk_searches()
		var per: PackedInt32Array = []
		for mode: String in ["train", "caravan", "horse", "foot", "home"]:
			var c0: int = RouteMeasure.walk_searches()
			if mode == "foot":
				RouteMeasure.measure(home, t, mode, false, 0)
			elif mode == "home":
				RouteMeasure.measure(t, home, "foot", false, 0)
			else:
				RouteMeasure.trip(mode, home, t, false, -1, 0)
			per.append(RouteMeasure.walk_searches() - c0)
		var n: int = RouteMeasure.walk_searches() - s0
		quiet += 1 if t.x >= 0.0 and n == 0 else 0
		notes.append("%s to %s: %d searches %s" % [str(home), str(t), n, str(per)])
	_clear_hall()
	TestFixtures.check(res, "hall warm: after reset and warm_start a train, caravan, horse and foot trip and the foot "
		+ "measure home to an anchor target with kept rows search no walk", sites.size() == 2 and quiet == 2,
		"%d of 2 halls; %s" % [quiet, "; ".join(notes)])
	var anchor: Vector2 = LocationPoint.home().img_px
	var to: Vector2 = kept_target(net, anchor)
	RouteMeasure.reset()
	var cold: bool = not RouteMeasure.start_warm(anchor, false, 0)
	if cold:
		RouteMeasure.warm_start(anchor, false, 0)
	var held: bool = RouteMeasure.start_warm(anchor, false, 0)
	var t0: int = RouteMeasure.walk_searches()
	RouteMeasure.trip("train", anchor, to, false, -1, 0)
	var walked: int = RouteMeasure.walk_searches() - t0
	TestFixtures.check(res, "hall warm: with no hall placed the hall job warms the home anchor after reset, holds it "
		+ "after, and a train trip from it searches no walk", to.x >= 0.0 and cold and held and walked == 0,
		"cold %s, held %s, %d searches to %s" % [str(cold), str(held), walked, str(to)])


#The narrow test ground with the wall closed on every row: no walk joins its two sides.
static func _sealed_ground() -> WalkGround:
	var g: Dictionary = _grids(NARROW_SIDE, FLAT_CODE)
	for y: int in NARROW_SIDE:
		_put(g, "wall_occ", NARROW_WALL_X, y, WalkGround.WALL_CELL, NARROW_SIDE)
	return WalkGround.new(g, NARROW_SIDE, NARROW_SIDE)


#Walk searches the ask of pb to qb under bound adds: [searches, result].
static func _counted_km(ground: WalkGround, pb: Vector2i, qb: Vector2i, bound: float, exempt: bool = false) -> Array:
	var n0: int = RouteMeasure.walk_searches()
	var found: Dictionary = _found_km(ground, pb, qb, bound, exempt)
	return [RouteMeasure.walk_searches() - n0, found]


static func _case_walk_bounds(res: Dictionary) -> void:
	var ground: WalkGround = _narrow_ground()
	RouteMeasure.reset()
	_use_ground(ground)
	var a: Vector2i = NARROW_A
	var b: Vector2i = NARROW_B
	_forget_walks()
	var ref: Dictionary = _found_km(ground, a, b, INF)
	_forget_walks()
	var under: Array = _counted_km(ground, a, b, RouteMeasure._limit_km(NARROW_LIMIT))
	var open: Array = _counted_km(ground, a, b, INF)
	var lower: Array = _counted_km(ground, a, b, RouteMeasure._limit_km(NARROW_BOUND_LIMIT))
	TestFixtures.check(res, "walk memo: a walk found under a limit answers the unbounded ask and a lower limit with no "
		+ "search, and equals the unbounded search", int(under[0]) == 1 and int(open[0]) == 0 and int(lower[0]) == 0
		and bool(ref["ok"]) and _same_found(under[1], ref) and _same_found(open[1], ref) and _same_found(lower[1], ref),
		"searches %d, %d, %d; ok %s" % [under[0], open[0], lower[0], bool(ref["ok"])])
	_forget_walks()
	var low: float = float(ref["w"]) * LOW_SHARE
	var cut: Array = _counted_km(ground, a, b, low)
	var below: Array = _counted_km(ground, a, b, low * 0.5)
	var above: Array = _counted_km(ground, a, b, INF)
	TestFixtures.check(res, "walk memo: a walk stopped at a bound answers a lower bound with no search and is searched "
		+ "again at a higher one", int(cut[0]) == 1 and bool((cut[1] as Dictionary)["limited"]) and int(below[0]) == 0
		and bool((below[1] as Dictionary)["limited"]) and int(above[0]) == 1 and _same_found(above[1], ref),
		"searches %d, %d, %d" % [cut[0], below[0], above[0]])
	_case_equal_kept(res, ground, ref)
	_case_bound_units(res, ground)
	_case_park_bounds(res, ground, ref)
	_case_wide_miss(res)
	_case_equal_chains(res)
	RouteMeasure.reset()


#A walk whose total equals the best, its floor plus its cost, is found under the widened bound the bounded list asks
#with in km, and under the bound of its minutes when asked in minutes.
static func _case_equal_kept(res: Dictionary, ground: WalkGround, ref: Dictionary) -> void:
	var kept: int = 0
	for f: float in EQUAL_FLOORS:
		_forget_walks()
		var bound: float = RouteMeasure._widened(f + float(ref["w"])) - f
		kept += 1 if _same_found(_found_km(ground, NARROW_A, NARROW_B, bound), ref) else 0
	_forget_walks()
	var minutes: int = RouteMeasure.minutes_for(float(ref["w"]), RouteMeasure.FOOT_KEY)
	kept += 1 if _same_found(_found_of(ground, NARROW_A, NARROW_B, minutes, false), ref) else 0
	TestFixtures.check(res, "bounded list: a node whose total equals the best is kept", kept == EQUAL_FLOORS.size() + 1,
		"%d of %d" % [kept, EQUAL_FLOORS.size() + 1])


#Flat ground where the point P walks to two nodes at the same block distance, both joined by roads of the same km to
#the node E that sits on the far point Q: P to Q on foot with the Q list held asks the P list bounded, and the road
#ends at P asked in minutes are bounded by the floors of the starts at Q. The bounded lists keep both equal nodes, and
#the foot result and the _best_road pick equal those of the unbounded lists.
static func _case_equal_chains(res: Dictionary) -> void:
	var label: String = "bounded list: two equal chains keep both nodes and pick as the unbounded lists"
	if MapData.routes() == null:
		TestFixtures.skip(res, label, "no network")
		return
	var ground: WalkGround = WalkGround.new(_grids(CHAIN_SIDE, FLAT_CODE), CHAIN_SIDE, CHAIN_SIDE)
	var blocks: Array[Vector2i] = [CHAIN_P + Vector2i(0, -CHAIN_REACH), CHAIN_P + Vector2i(0, CHAIN_REACH), CHAIN_Q]
	var imgs: Array[Vector2] = []
	for b: Vector2i in blocks:
		imgs.append((Vector2(b) + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX))
	var p: Vector2 = (Vector2(CHAIN_P) + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX)
	var q: Vector2 = imgs[2]
	var road_km: float = MapConst.km(imgs[0].distance_to(q)) * CHAIN_ROAD_SHARE
	var net: RouteNetwork = RouteNetwork.new()
	for i: int in imgs.size():
		var n: RouteNode = RouteNode.new()
		n.id = i
		var m: Vector2 = MapSpace.img_to_map(imgs[i])
		n.pos = Vector3(m.x, 0.0, m.y)
		net.nodes.append(n)
	for i: int in 2:
		var e: RouteEdge = RouteEdge.new()
		e.id = i
		e.a = i
		e.b = 2
		e.mode_mask = RouteEdge.MODE_FOOT | TripPlanner.ROAD_MASK
		e.length_km = road_km
		e.curve = Curve3D.new()
		e.curve.add_point(net.nodes[i].pos)
		e.curve.add_point(net.nodes[2].pos)
		net.edges.append(e)
		net.nodes[i].edge_ids.append(i)
		net.nodes[2].edge_ids.append(i)
	var pb: Vector2i = CHAIN_P
	var qb: Vector2i = CHAIN_Q
	RouteMeasure.use_trip_access(false)
	_chain_state(ground)
	var free_foot: Dictionary = RouteMeasure._foot_on(ground, net, p, q, false, false)
	var free_list: Array[Dictionary] = RouteMeasure._entries(ground, net, p, pb, true, false)
	_chain_state(ground)
	var held: Array[Dictionary] = RouteMeasure._entries(ground, net, q, qb, false, false)
	var kept_list: Array[Dictionary] = RouteMeasure._foot_bounded(ground, net, p, pb, q, qb, true, held, false)
	var foot: Dictionary = RouteMeasure._foot_on(ground, net, p, q, false, false)
	var foot_ok: bool = _chain_kept(kept_list, free_list) and foot == free_foot and bool(foot["ok"])
	_chain_state(ground)
	var mask: int = TripPlanner.ROAD_MASK
	for pair: Vector2i in [Vector2i(0, 2), Vector2i(1, 2), Vector2i(0, 1)]:
		var w: float = road_km * (2.0 if pair == Vector2i(0, 1) else 1.0)
		for k: Vector2i in [pair, Vector2i(pair.y, pair.x)]:
			RouteMeasure._cache["%d:%d:%d:%d" % [k.x, k.y, mask, RouteGraph.COST_KM]] = w
	var starts: Array[Dictionary] = RouteMeasure._entries(ground, net, q, qb, true, false, mask)
	var floors: Dictionary = TripPlanner._road_floors(net, starts, p, TripPlanner.ROAD_KEY)
	var tight: Array[Dictionary] = RouteMeasure._entries(ground, net, p, pb, false, false, mask, -1, floors, true)
	RouteMeasure._entry_memo.clear()
	var whole: Array[Dictionary] = RouteMeasure._entries(ground, net, p, pb, false, false, mask)
	var pick: Dictionary = TripPlanner._best_road(starts, tight, TripPlanner.ROAD_KEY)
	var road_ok: bool = _chain_kept(tight, whole) and not pick.is_empty() \
		and pick == TripPlanner._best_road(starts, whole, TripPlanner.ROAD_KEY)
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	TestFixtures.check(res, label, foot_ok and road_ok, "foot %s (%d of %d kept), road %s (%d of %d kept)" % [foot_ok,
		kept_list.size(), free_list.size(), road_ok, tight.size(), whole.size()])


static func _chain_state(ground: WalkGround) -> void:
	RouteMeasure.reset()
	_use_ground(ground)
	_forget_walks()


#True when the two nodes nearest the point in whole have equal costs and kept holds both rows of whole equal to them.
static func _chain_kept(kept: Array[Dictionary], whole: Array[Dictionary]) -> bool:
	var rows: Dictionary = {}
	for e: Dictionary in whole:
		rows[int(e["node"])] = e
	if not rows.has(0) or not rows.has(1) or float(rows[0]["cost"]) != float(rows[1]["cost"]):
		return false
	var found: int = 0
	for e: Dictionary in kept:
		if int(e["node"]) <= 1 and e == rows[int(e["node"])]:
			found += 1
	return found == 2


static func _case_bound_units(res: Dictionary, ground: WalkGround) -> void:
	_forget_walks()
	var n0: int = RouteMeasure.walk_searches()
	var by_min: Dictionary = _found_of(ground, NARROW_A, NARROW_B, NARROW_BOUND_LIMIT, false)
	var n1: int = RouteMeasure.walk_searches()
	var by_km: Array = _counted_km(ground, NARROW_A, NARROW_B, RouteMeasure._limit_km(NARROW_BOUND_LIMIT))
	var n2: int = RouteMeasure.walk_searches()
	_found_of(ground, NARROW_A, NARROW_B, NARROW_BOUND_LIMIT + 1, false)
	var n3: int = RouteMeasure.walk_searches()
	TestFixtures.check(res, "walk memo: a minute limit and a km bound that name the same cost read one row, and a row "
		+ "stopped at a km bound does not answer a minute limit above it", bool(by_min["limited"]) and n1 - n0 == 1
		and int(by_km[0]) == 0 and bool((by_km[1] as Dictionary)["limited"]) and n3 - n2 == 1,
		"searches %d, %d, %d" % [n1 - n0, by_km[0], n3 - n2])


#True when found is not empty and equals ref.
static func _found_equal(found: Dictionary, ref: Dictionary) -> bool:
	return not found.is_empty() and _same_found(found, ref)


#Passes of the ask of NARROW_A to NARROW_B under bound with the parked walk advanced between them: [result, passes,
#advances], an empty result past PARK_CALLS calls.
static func _bound_passes(ground: WalkGround, bound: float) -> Array:
	var passes: int = 0
	var advances: int = 0
	while passes + advances < PARK_CALLS:
		if RouteMeasure.parked():
			RouteMeasure.defer_advance(-1, PARK_POPS)
			advances += 1
			continue
		RouteMeasure.defer_begin(-1, PARK_POPS)
		var found: Dictionary = _found_km(ground, NARROW_A, NARROW_B, bound)
		passes += 1
		if not RouteMeasure.defer_end():
			return [found, passes, advances]
	return [{}, passes, advances]


static func _case_park_bounds(res: Dictionary, ground: WalkGround, ref: Dictionary) -> void:
	var stores: int = 0
	var notes: PackedStringArray = []
	for sealed: bool in [false, true]:
		var g: WalkGround = _sealed_ground() if sealed else ground
		_use_ground(g)
		_forget_walks()
		var sync: Dictionary = _found_km(g, NARROW_A, NARROW_B, INF)
		var row: Array = RouteMeasure._walk_memo.get([NARROW_A, NARROW_B, false, RouteMeasure._gates], [])
		var counts: Vector2i = Vector2i(RouteMeasure._narrow_miss.size(), RouteMeasure._wide_miss.size())
		_forget_walks()
		RouteMeasure.defer_begin(-1, PARK_POPS)
		_found_km(g, NARROW_A, NARROW_B, INF)
		var dropped: bool = RouteMeasure.defer_end()
		_advance_all()
		var parked: Array = RouteMeasure._walk_memo.get([NARROW_A, NARROW_B, false, RouteMeasure._gates], [])
		var same: bool = row.size() == 3 and parked.size() == 3 and _same_found(row[0], parked[0]) \
			and row[1] == parked[1] and row[2] == parked[2] and bool((row[0] as Dictionary)["ok"]) != sealed
		var counted: Vector2i = Vector2i(RouteMeasure._narrow_miss.size(), RouteMeasure._wide_miss.size())
		stores += 1 if dropped and same and counts == counted and _same_found(sync, row[0]) else 0
		notes.append("sealed %s: dropped %s same %s misses %s and %s" % [sealed, dropped, same, counts, counted])
	_use_ground(ground)
	TestFixtures.check(res, "walk memo and miss records: a parked walk stores what the synchronous walk stores",
		stores == 2, "; ".join(notes))
	_forget_walks()
	var low: float = float(ref["w"]) * LOW_SHARE
	RouteMeasure.defer_begin(-1, PARK_POPS)
	_found_km(ground, NARROW_A, NARROW_B, low)
	var parked_low: bool = RouteMeasure.defer_end() and RouteMeasure.parked()
	RouteMeasure.defer_begin(-1, PARK_POPS)
	var asked: Dictionary = _found_km(ground, NARROW_A, NARROW_B, INF)
	var pending: bool = RouteMeasure.defer_end() and RouteMeasure.parked() \
		and float(RouteMeasure._park.get("bound", INF)) == low
	var done: Array = _bound_passes(ground, INF)
	TestFixtures.check(res, "walk memo: a walk parked under a bound does not answer a higher bound", parked_low
		and pending and not bool(asked["ok"]) and _found_equal(done[0], ref), "parked %s pending %s, %d passes %d advances"
		% [parked_low, pending, done[1], done[2]])
	_forget_walks()
	_found_km(ground, NARROW_A, NARROW_B, low)
	var held_low: bool = bool((RouteMeasure._walk_memo.get([NARROW_A, NARROW_B, false, RouteMeasure._gates],
		[{"limited": false}]) as Array)[0]["limited"])
	var across: Array = _bound_passes(ground, INF)
	var ended: bool = not (across[0] as Dictionary).is_empty() and not RouteMeasure.parked()
	TestFixtures.check(res, "walk memo: a pair held as stopped at a low bound still finishes a parked search at a "
		+ "higher bound across passes", held_low and ended and int(across[2]) > 0
		and _found_equal(across[0], ref),
		"held low %s, ended %s, %d passes %d advances" % [held_low, ended, across[1], across[2]])


static func _case_wide_miss(res: Dictionary) -> void:
	var ground: WalkGround = _sealed_ground()
	RouteMeasure.reset()
	_use_ground(ground)
	_forget_walks()
	var a: Vector2i = NARROW_A
	var b: Vector2i = NARROW_B
	var first: Array = _counted_km(ground, a, b, INF)
	var held: int = RouteMeasure._wide_miss.size()
	var asks: Array = []
	for ask: Array in [[b, a, INF, false], [a, b, INF, true], [a, b, RouteMeasure._limit_km(NARROW_LIMIT), false]]:
		RouteMeasure._walk_memo.clear()
		asks.append(_counted_km(ground, ask[0], ask[1], ask[2], ask[3]))
	var quiet: int = 0
	for r: Array in asks:
		var f: Dictionary = r[1]
		quiet += 1 if int(r[0]) == 0 and not bool(f["ok"]) and not bool(f["limited"]) else 0
	TestFixtures.check(res, "wide miss: the reversed ends, the other class and another limit of a pair with no walk "
		+ "search nothing", int(first[0]) == 1 and not bool((first[1] as Dictionary)["ok"]) and held == 1
		and quiet == asks.size(), "first %d searches, %d held, %d of %d quiet" % [first[0], held, quiet, asks.size()])
	_forget_walks()
	var cut: Array = _counted_km(ground, a, b, RouteMeasure._limit_km(NARROW_BOUND_LIMIT))
	var cut_held: int = RouteMeasure._wide_miss.size()
	var after: Array = _counted_km(ground, b, a, INF)
	TestFixtures.check(res, "wide miss: a walk stopped at a bound in the wide window records nothing",
		bool((cut[1] as Dictionary)["limited"]) and cut_held == 0 and int(after[0]) == 1,
		"limited %s, %d held, %d searches after" % [bool((cut[1] as Dictionary)["limited"]), cut_held, after[0]])
	var again: int = 0
	_forget_walks()
	_found_km(ground, a, b, INF)
	RouteMeasure.reset()
	_use_ground(ground)
	again += 1 if int(_counted_km(ground, a, b, INF)[0]) == 1 else 0
	RouteMeasure._rev = Vector2i(-2, -2)
	RouteMeasure._sync_revisions()
	var cleared: bool = RouteMeasure._wide_miss.is_empty()
	_use_ground(ground)
	again += 1 if cleared and int(_counted_km(ground, a, b, INF)[0]) == 1 else 0
	var prev: int = RouteMeasure._gate_enter(1)
	again += 1 if int(_counted_km(ground, a, b, INF)[0]) == 1 else 0
	RouteMeasure._gate_leave(prev)
	TestFixtures.check(res, "wide miss: reset, a patch revision move and other gate bits search again",
		again == NARROW_SUBCASES, "%d of %d" % [again, NARROW_SUBCASES])


static func _bound_site(nation_name: String) -> Dictionary:
	if nation_name == "":
		return GuildHallSetup.default_site()
	var list: Array[Dictionary] = GuildSites.sites(GuildSites.nation_id(nation_name))
	return list[0] if not list.is_empty() else {}


#Foot measures out to and back from the targets of each bound hall, both classes, gate bits 0 and every gate open:
#after the hall warm (the hall lists held, so the target lists are asked bounded) against measures in which neither
#list is held.
static func _case_bounded_lists(res: Dictionary) -> void:
	if not MapData.has_bake() or MapData.routes() == null or RouteMeasure.walk_ground() == null \
			or GuildHallState.is_placed():
		TestFixtures.skip(res, "bounded list on the baked map", "no bake, network or walk ground, or a hall is placed")
		return
	var open: int = (1 << MapWallGates.count()) - 1
	var total: int = 0
	var equal: int = 0
	var notes: PackedStringArray = []
	for h: int in BOUND_HALLS.size():
		var site: Dictionary = _bound_site(BOUND_HALLS[h])
		if site.is_empty():
			notes.append("no site for %s" % BOUND_HALLS[h])
			continue
		_place_hall(site)
		var home: Vector2 = LocationPoint.home().img_px
		var targets: Array = BOUND_TARGETS[h]
		var diff: int = 0
		for exempt: bool in [false, true]:
			for gates: int in [0, open]:
				RouteMeasure.reset()
				RouteMeasure.warm_start(home, exempt, gates)
				var got: Array[Dictionary] = []
				for t: Vector2 in targets:
					got.append(RouteMeasure.measure(home, t, "foot", exempt, gates))
					got.append(RouteMeasure.measure(t, home, "foot", exempt, gates))
				RouteMeasure.reset()
				var i: int = 0
				for t: Vector2 in targets:
					for back: bool in [false, true]:
						RouteMeasure._entry_memo.clear()
						RouteMeasure._foot_memo.clear()
						var want: Dictionary = RouteMeasure.measure(t if back else home, home if back else t, "foot",
							exempt, gates)
						total += 1
						equal += 1 if want == got[i] else 0
						diff += 0 if want == got[i] else 1
						i += 1
		notes.append("%s: %d differ" % [BOUND_HALLS[h] if BOUND_HALLS[h] != "" else "default", diff])
	_clear_hall()
	var want_total: int = 0
	for targets: Array in BOUND_TARGETS:
		want_total += targets.size() * 8
	TestFixtures.check(res, "bounded list: with one side held, the foot measure equals the foot measure of a fresh "
		+ "unbounded state", total == want_total and equal == total, "%d of %d; %s" % [equal, total,
		"; ".join(notes)])
