class_name GroundCacheTests extends RefCounted
#The ground value cache of WalkGround: searches with the cache equal searches with none, first reads stay cheap, and a
#new walk ground starts with an empty cache.
#Run: godot --headless --path . -- --ground-cache-tests

#Target points (map image px) of the Miliim hall and of the default hall whose entry walks the equality check compares.
const MILIIM_TARGETS: Array[Vector2] = [Vector2(1731, 957), Vector2(1637, 1075), Vector2(1439, 939),
	Vector2(1655, 893), Vector2(1329, 1419), Vector2(1009, 967), Vector2(1821, 1253), Vector2(1340, 972),
	Vector2(1783, 1094), Vector2(1291, 1409), Vector2(1656, 1202), Vector2(2017, 1005)]
const DEFAULT_TARGETS: Array[Vector2] = [Vector2(3281, 1453), Vector2(2995, 1117), Vector2(3231, 1557),
	Vector2(2897, 1119), Vector2(3193, 1321), Vector2(3461, 1573), Vector2(3039, 1027), Vector2(3303, 1228),
	Vector2(3197, 1549), Vector2(3185, 1293), Vector2(3211, 1299), Vector2(2911, 1125)]
const READS: int = 10000
const READ_STRIDE: int = 409
const READ_BOUND_MS: float = 20.0
const READ_TRIALS: int = 10
#Test ground of the gate case: a wall across x GATE_WALL_X with its gate block at y GATE_Y.
const GATE_SIDE: int = 40
const GATE_WALL_X: int = 20
const GATE_Y: int = 30
const GATE_A: Vector2i = Vector2i(5, 5)
const GATE_B: Vector2i = Vector2i(35, 5)
const FLAT_CODE: int = 6


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_gate_ground(res)
	var net: RouteNetwork = MapData.routes()
	if not MapData.has_bake() or net == null or RouteMeasure.walk_ground() == null:
		TestFixtures.skip(res, "ground cache on the baked map", "no bake, network or walk ground")
		return TestFixtures.summarize(res, "GROUND CACHE")
	_case_equal(res)
	_case_reads(res)
	_case_fresh(res)
	RouteMeasure.reset()
	return TestFixtures.summarize(res, "GROUND CACHE")


#A wall with one gate block, the gate shut and then open on one cached ground, against a search with no cache.
static func _case_gate_ground(res: Dictionary) -> void:
	var g: Dictionary = {}
	var n: int = GATE_SIDE * GATE_SIDE
	var level: PackedByteArray = PackedByteArray()
	level.resize(n)
	level.fill(FLAT_CODE)
	g["block_level"] = level
	var wall: PackedByteArray = PackedByteArray()
	wall.resize(n)
	wall.fill(0)
	for y: int in GATE_SIDE:
		wall[y * GATE_SIDE + GATE_WALL_X] = WalkGround.WALL_CELL
	g["wall_occ"] = wall
	var ground: WalkGround = WalkGround.new(g, GATE_SIDE, GATE_SIDE)
	var gate: int = GATE_Y * GATE_SIDE + GATE_WALL_X
	var open: Array[bool] = [false]
	ground.gate_hook = func(j: int) -> bool: return open[0] and j == gate
	var cached: GridWalkSearch = ground.search()
	var bare: GridWalkSearch = ground.search()
	bare.cells = null
	var same: int = 0
	var shapes: PackedStringArray = []
	for state: bool in [false, true, false]:
		open[0] = state
		var a: Dictionary = cached.find(GATE_A, GATE_B)
		var b: Dictionary = bare.find(GATE_A, GATE_B)
		same += 1 if a == b else 0
		shapes.append("%s %s" % ["open" if state else "shut", "walk" if bool(a["ok"]) else "miss"])
	var held: bool = ground.cells().held(GATE_A.y * GATE_SIDE + GATE_A.x) and not ground.cells().held(gate)
	TestFixtures.check(res, "ground cache: a gate block is read live on every search and the walk equals the walk with "
		+ "no cache, shut, open and shut again", same == 3 and shapes == PackedStringArray(["shut miss", "open walk",
		"shut miss"]) and held, "%d of 3 equal, %s, held %s" % [same, ", ".join(shapes), held])


#Entry walks of every target, both directions, both classes, gates shut and open, with the cache and with none.
static func _case_equal(res: Dictionary) -> void:
	var targets: Array[Vector2] = []
	targets.append_array(MILIIM_TARGETS)
	targets.append_array(DEFAULT_TARGETS)
	var open: int = (1 << MapWallGates.count()) - 1
	RouteMeasure.use_trip_access(false)
	RouteMeasure.reset()
	RouteMeasure.walk_ground()
	RouteMeasure._search.cells = null
	var bare: Array = _lists(targets, open)
	var bare_none: bool = RouteMeasure._search.cells == null
	var bare_ground: WalkGround = RouteMeasure.walk_ground()
	var bare_held: int = 0
	for p: Vector2 in targets:
		var bb: Vector2i = RouteMeasure.snap_block(p)
		bare_held += 1 if bare_ground.cells().held(bb.y * bare_ground.w + bb.x) else 0
	RouteMeasure.reset()
	var ground: WalkGround = RouteMeasure.walk_ground()
	var t0: int = Time.get_ticks_usec()
	var cached: Array = _lists(targets, open)
	var cached_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	RouteMeasure.use_trip_access(true)
	var equal: int = 0
	var first: String = ""
	var walks: int = 0
	for i: int in mini(bare.size(), cached.size()):
		var why: String = TripAccessCases._same_walks(cached[i], bare[i])
		equal += 1 if why == "" else 0
		walks += (cached[i] as Array).size()
		if why != "" and first == "":
			first = "list %d %s" % [i, why]
	var held: int = 0
	for p: Vector2 in targets:
		var b: Vector2i = RouteMeasure.snap_block(p)
		held += 1 if ground.cells().held(b.y * ground.w + b.x) else 0
	var want: int = targets.size() * 8
	TestFixtures.check(res, "ground cache: every search result with the cache equals the result on a new ground with no "
		+ "cache", equal == want and bare.size() == want and walks > 0 and held == targets.size() and bare_none
		and bare_held == 0, ("%d of %d lists, %d walks, %d of %d target blocks held, %.0f ms cached %s, reference "
		+ "search uncached %s, %d target blocks held after it") % [equal, want, walks, held, targets.size(), cached_ms,
		first, bare_none, bare_held])


static func _lists(targets: Array[Vector2], open: int) -> Array:
	var out: Array = []
	for p: Vector2 in targets:
		for outward: bool in [true, false]:
			for exempt: bool in [false, true]:
				for gates: int in [0, open]:
					out.append(RouteMeasure.entry_walks(p, outward, exempt, TripPlanner.ROAD_MASK, -1, {}, gates))
	return out


#READS first reads of distinct blocks of the map ground on a new cache, timed apart from the allocation.
static func _case_reads(res: Dictionary) -> void:
	var ground: WalkGround = RouteMeasure.build_ground()
	var n: int = ground.w * ground.h
	var best_ms: float = INF
	var alloc_ms: float = INF
	var bytes: int = 0
	var wrong: int = 0
	for trial: int in READ_TRIALS:
		var t0: int = Time.get_ticks_usec()
		var cells: WalkGround.Cells = WalkGround.Cells.new(n)
		var t1: int = Time.get_ticks_usec()
		for k: int in READS:
			cells.value(ground, (k * READ_STRIDE) % n)
		var t2: int = Time.get_ticks_usec()
		alloc_ms = minf(alloc_ms, float(t1 - t0) / 1000.0)
		best_ms = minf(best_ms, float(t2 - t1) / 1000.0)
		bytes = cells.bytes()
		if trial == 0:
			wrong = _wrong_values(ground, cells, n)
	TestFixtures.check(res, "ground cache: 10,000 first reads take under 20 ms", best_ms < READ_BOUND_MS and wrong == 0,
		"%.2f ms best of %d, %d wrong values, %d bytes for %d blocks, allocation %.2f ms" % [best_ms, READ_TRIALS, wrong,
		bytes, n, alloc_ms])


#Blocks of the read set whose cached value differs from the live ground; a gate block must read as CELL_GATE.
static func _wrong_values(ground: WalkGround, cells: WalkGround.Cells, n: int) -> int:
	var wrong: int = 0
	for k: int in READS:
		var j: int = (k * READ_STRIDE) % n
		var v: int = cells.value(ground, j)
		var want: int = WalkGround.CELL_CLOSED
		if ground.walkable(j):
			want = WalkGround.CELL_OPEN | ground.step_flags(j) | (ground.terrace(j) << WalkGround.CELL_TERRACE_SHIFT)
		if ground.kind(j) == WalkGround.CELL_GATE:
			want = WalkGround.CELL_GATE
		wrong += 0 if v == want else 1
	return wrong


#A new walk ground after a reset and after a patch revision move holds an empty cache, handed to each of its searches.
static func _case_fresh(res: Dictionary) -> void:
	RouteMeasure.reset()
	var first: WalkGround = RouteMeasure.walk_ground()
	var p: Vector2 = MILIIM_TARGETS[0]
	var b: Vector2i = RouteMeasure.snap_block(p)
	var j: int = b.y * first.w + b.x
	RouteMeasure._search.find(b, b + Vector2i(4, 0))
	var filled: bool = first.cells().held(j)
	var shared: bool = RouteMeasure._search.cells == first.cells() and first.search().cells == first.cells()
	RouteMeasure.reset()
	var after_reset: WalkGround = RouteMeasure.walk_ground()
	var reset_empty: bool = after_reset != first and not after_reset.cells().held(j) \
		and RouteMeasure._search.cells == after_reset.cells()
	RouteMeasure._search.find(b, b + Vector2i(4, 0))
	RouteMeasure._rev = Vector2i(-2, -2)
	RouteMeasure._sync_revisions()
	var after_move: WalkGround = RouteMeasure.walk_ground()
	var move_empty: bool = after_move != after_reset and not after_move.cells().held(j) \
		and RouteMeasure._search.cells == after_move.cells()
	TestFixtures.check(res, "ground cache: a new ground after a patch revision move or a reset starts empty",
		filled and shared and reset_empty and move_empty, "filled %s, shared %s, after reset %s, after move %s"
		% [filled, shared, reset_empty, move_empty])
