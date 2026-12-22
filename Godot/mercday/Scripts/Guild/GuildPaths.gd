class_name GuildPaths
extends RefCounted

#The guild hall's walking paths, laid once the Stables stand: one ring just outside the fence and exits from the ring
#onto the road and trail network. plan() is pure, build() stores the plan in GuildHallState and the terrain patch paints
#and grades it. Each ring side (N, E, S, W) takes at most one exit: the nearest road or trail join in its sector that
#routes, or, when its sector has none, the nearest in a neighbouring diagonal sector. The nearest exit sets the distance
#and an exit farther than EXTRA_KM past it is dropped. Exit ends keep MIN_SEP_PX from each other and from the rail gate,
#and each opens a fence gate where it meets the ring.

const EXTRA_KM: float = 25.0
#Farthest road or trail the nearest exit may join.
const SEARCH_KM: float = 80.0
#Ring centre line distance outside the reserve edge, and its corner radius.
const RING_PX: float = 4.0
const RING_CORNER_PX: float = 3.0
const ARC_STEPS: int = 6
#Exit ends keep GATE_MARGIN_PX from the ring rect corners and MIN_SEP_PX from each other and from the rail gate.
const GATE_MARGIN_PX: float = 10.0
const MIN_SEP_PX: float = 20.0
const SIDE_NORMALS: Array[Vector2] = [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
#Eight 45 degree sectors by angle from the reserve centre, 0 east and clockwise in image space: the side a cardinal
#sector serves (-1 for a diagonal), and the sides a diagonal sector may serve.
const SECTOR_SIDE: Array[int] = [1, -1, 2, -1, 3, -1, 0, -1]
const DIAGONAL_SIDES: Dictionary = {1: [1, 2], 3: [2, 3], 5: [3, 0], 7: [0, 1]}
#Blocks of search window around the two path ends.
const WINDOW_BLOCKS: int = 24
#A path longer than DETOUR times the straight run plus DETOUR_PX is a detour round water and is dropped.
const DETOUR: float = 2.0
const DETOUR_PX: float = 24.0
#Grading: one level of step between neighbouring samples at most, at most CUT_MAX levels cut below the ground.
const MAX_STEP: int = 1
const CUT_MAX: int = 2
#A ring stretch that fails CUT_MAX tries again at RING_CUT_MAX. Failing samples fewer than RING_STUB_PX apart, and an
#open stretch end that close to them, are left out together. An exit end within JOIN_PX of a laid ring sample is joined.
const RING_CUT_MAX: int = CUT_MAX * 2
const RING_STUB_PX: int = 12
const JOIN_PX: float = 1.0
#A level crossing covers at most CROSS_PX samples of track; a longer run is a path along the rail.
const CROSS_PX: int = 9
#Search costs per block: per level of relief to a neighbour, and on rail track.
const STEP_W: float = 3.0
const CLIFF_W: float = 40.0
const RAIL_W: float = 12.0
const SMOOTH_PASSES: int = 2
#Rail track cells: within RAIL_HARD_R2 blocks squared of a track point, like the baked rail mask code 2.
const RAIL_HARD: int = 2
const RAIL_HARD_R2: int = 4
#A footbridge spans at most BRIDGE_MAX_PX samples of river or pond; the search pays BRIDGE_W per bridged block.
const BRIDGE_MAX_PX: int = 20
const BRIDGE_W: float = 6.0
#Ring sample states.
const RING_OK: int = 0
const RING_WET: int = 1
const RING_SEA: int = 2
const RING_RAIL: int = 3
const LINES_FILE: String = "route_lines.json"

static var _lines: Array = []
static var _loaded: bool = false
static var _plans: Dictionary = {}


#Levelled reserve of a reserve origin in image px.
static func reserve_rect(origin: Vector2i) -> Rect2:
	return Rect2(Vector2(origin), Vector2(MapTerrainPatch.RESERVE_PX))


#Fence centre line rect in image px.
static func fence_rect(origin: Vector2i) -> Rect2:
	return reserve_rect(origin).grow(-GuildKitCommon.INSET * GuildKitCommon.SX / MapConst.WORLD_PER_PX)


#Ring centre line rect in image px: the reserve grown RING_PX.
static func ring_rect(origin: Vector2i) -> Rect2:
	return reserve_rect(origin).grow(RING_PX)


static func extra_px() -> float:
	return MapConst.px_of_km(EXTRA_KM)


#Paths plan for a reserve and its rail link record (track cells of a planned branch count as rail). Cached.
#{ok, reason, built: false, origin, level, links, ring, ring_dropped, gates, rejected: [{line, sector, reason}]}.
#A link is {line, dist_px, angle, sector, side, gate, pts, crossings, cells, cut, bridges}; ring lists the ring pieces
#in the same {pts, crossings, cells, cut, bridges} form (one closed piece unless water, rail or a failed grade breaks
#it); ring_dropped lists the ring stretches that fail to lay, as _ring gives them; an exit whose end meets no laid ring
#piece is rejected with reason ring; gates lists the link gates {side, at} (at in image px from the reserve origin along
#the side). cells are flat [bx, by, trail code], cut flat [bx, by, level], bridges are GuildFootbridge span records.
static func plan(site: Variant, link: Dictionary = {}) -> Dictionary:
	var s: Dictionary = GuildRailLink._site(site)
	var origin: Vector2i = s["origin"]
	var g: int = maxi(MapTerrainPatch.MIN_LEVEL, (int(s["lo"]) + int(s["hi"]) + 1) >> 1)
	var track: Array = link.get("pts", []) as Array if bool(link.get("ok", false)) else []
	var key: String = "%d,%d,%d,%d" % [origin.x, origin.y, g, hash(track)]
	if not _plans.has(key):
		_plans[key] = _make_plan(origin, g, track)
	return (_plans[key] as Dictionary).duplicate(true)


#Lays the paths of the placed hall; true when at least one exit stands.
static func build() -> bool:
	if not GuildHallState.is_placed():
		return false
	var p: Dictionary = plan(GuildRailLink._state_site(), GuildHallState.link())
	if not bool(p["ok"]):
		return false
	p["built"] = true
	GuildHallState.set_paths(p)
	return true


static func remove() -> void:
	if not GuildHallState.paths().is_empty():
		GuildHallState.set_paths({})


static func is_built() -> bool:
	var p: Dictionary = GuildHallState.paths()
	return GuildHallState.is_placed() and bool(p.get("built", false)) and bool(p.get("ok", false))


#Exits of the built paths; empty while none stand.
static func links() -> Array:
	return GuildHallState.paths().get("links", []) as Array if is_built() else []


#Ring pieces and exits of the built paths, the pieces the terrain patch lays; empty while none stand.
static func laid() -> Array:
	return pieces(GuildHallState.paths()) if GuildHallState.is_placed() else []


#Ring pieces then exits of a built paths record; empty for a plan not built.
static func pieces(record: Dictionary) -> Array:
	if not bool(record.get("built", false)) or not bool(record.get("ok", false)):
		return []
	return (record.get("ring", []) as Array) + (record.get("links", []) as Array)


#Fence gates of a paths record and a rail link record: the exit gates while the paths are built, and the rail gate
#while the branch is laid.
static func fence_gates(paths_record: Dictionary, link: Dictionary) -> Array:
	var out: Array = []
	if bool(paths_record.get("built", false)) and bool(paths_record.get("ok", false)):
		out.append_array(paths_record.get("gates", []) as Array)
	if bool(link.get("built", false)) and bool(link.get("ok", false)):
		var o: Array = link.get("origin", [0, 0]) as Array
		var rail: Dictionary = rail_gate(Vector2i(int(o[0]), int(o[1])), link.get("pts", []) as Array)
		if not rail.is_empty():
			out.append(rail)
	return out


#Gate {side, at} where the rail track (flat image px) first leaves the fence rect of origin; {} when it never does.
static func rail_gate(origin: Vector2i, track: Array) -> Dictionary:
	var fence: Rect2 = fence_rect(origin)
	for k: int in range(0, track.size() - 3, 2):
		var a: Vector2 = Vector2(float(track[k]), float(track[k + 1]))
		var b: Vector2 = Vector2(float(track[k + 2]), float(track[k + 3]))
		if not fence.has_point(a) or fence.has_point(b):
			continue
		var t0: float = 0.0
		var t1: float = 1.0
		for _i: int in 24:
			var tm: float = (t0 + t1) * 0.5
			if fence.has_point(a.lerp(b, tm)):
				t0 = tm
			else:
				t1 = tm
		return gate_of(origin, fence, a.lerp(b, t1))
	return {}


#Gate {side, at} of point p on or near the edge of rect r: the nearest side, at along it from the reserve origin.
static func gate_of(origin: Vector2i, r: Rect2, p: Vector2) -> Dictionary:
	var side: int = side_of(r, p)
	var along: float = p.x - float(origin.x) if side == 0 or side == 2 else p.y - float(origin.y)
	return {"side": GuildKitCommon.FENCE_SIDES[side], "at": along}


#Side index of rect r whose edge lies nearest p.
static func side_of(r: Rect2, p: Vector2) -> int:
	var d: Array[float] = [absf(p.y - r.position.y), absf(p.x - r.end.x), absf(p.y - r.end.y), absf(p.x - r.position.x)]
	var best: int = 0
	for i: int in range(1, 4):
		if d[i] < d[best]:
			best = i
	return best


#Point on side of rect r at along (absolute image x for north and south, y for east and west).
static func side_point(r: Rect2, side: int, along: float) -> Vector2:
	match side:
		0:
			return Vector2(along, r.position.y)
		1:
			return Vector2(r.end.x, along)
		2:
			return Vector2(along, r.end.y)
	return Vector2(r.position.x, along)


#Ring point of a gate record.
static func gate_point(origin: Vector2i, gate: Dictionary) -> Vector2:
	var side: int = GuildKitCommon.FENCE_SIDES.find(String(gate.get("side", "")))
	var base: float = float(origin.x) if side == 0 or side == 2 else float(origin.y)
	return side_point(ring_rect(origin), maxi(side, 0), base + float(gate.get("at", 0.0)))


#Sector index 0..7 of an angle (0 east, clockwise in image space).
static func sector_of(angle: float) -> int:
	return posmod(roundi(angle / (PI * 0.25)), 8)


#Exit end on side of ring for a join: the join's projection onto the side kept GATE_MARGIN_PX from the corners, moved
#along the side to the nearest place MIN_SEP_PX from every point of avoid; empty when the side has no such place.
static func exit_end(ring: Rect2, join: Vector2, side: int, avoid: PackedVector2Array) -> PackedVector2Array:
	var across: bool = side == 0 or side == 2
	var lo: float = (ring.position.x if across else ring.position.y) + GATE_MARGIN_PX
	var hi: float = (ring.end.x if across else ring.end.y) - GATE_MARGIN_PX
	var want: float = clampf(join.x if across else join.y, lo, hi)
	for i: int in range(0, 2 * ceili(hi - lo) + 1):
		var t: float = want + float((i + 1) / 2) * (1.0 if i % 2 == 1 else -1.0)
		if t < lo - 1e-4 or t > hi + 1e-4:
			continue
		var p: Vector2 = side_point(ring, side, t)
		if _clear(p, avoid):
			return PackedVector2Array([p])
	return PackedVector2Array()


static func _clear(p: Vector2, avoid: PackedVector2Array) -> bool:
	for q: Vector2 in avoid:
		if p.distance_to(q) < MIN_SEP_PX - 1e-4:
			return false
	return true


static func reset() -> void:
	_lines = []
	_loaded = false
	_plans = {}


#Candidate joins by distance from the ring rect, the nearest point of each road or trail in each sector:
#[[dist_px, line index, join px, angle, sector], ...] nearest first.
static func candidates(origin: Vector2i) -> Array:
	_load()
	var ring: Rect2 = ring_rect(origin)
	var centre: Vector2 = ring.get_center()
	var reach: float = MapConst.px_of_km(SEARCH_KM) + extra_px()
	var out: Array = []
	for li: int in _lines.size():
		var p: Array = (_lines[li] as Dictionary)["pts"]
		var best: Array = []
		best.resize(8)
		for k: int in range(0, p.size() - 1, 2):
			var q: Vector2 = Vector2(float(p[k]), float(p[k + 1]))
			var d: float = _rect_dist(ring, q)
			if d <= 0.0 or d > reach:
				continue
			var a: float = (q - centre).angle()
			var s: int = sector_of(a)
			if best[s] == null or d < float((best[s] as Array)[0]):
				best[s] = [d, li, q, a, s]
		for cd: Variant in best:
			if cd != null:
				out.append(cd)
	out.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and a[4] < b[4]))))
	return out


#Exits from candidates (candidates() form) with route(join, end) -> {ok, reason, ...}: first each cardinal side takes
#the nearest join of its own sector that routes, then each side still bare the nearest of its diagonal sectors. The
#first exit found sets the distance and joins past it plus extra_px() are dropped. avoid holds ring points exit ends
#keep MIN_SEP_PX from. {links: [route result + line, dist_px, angle, sector, side], rejected: [{line, sector, reason}]}.
static func select(cands: Array, ring: Rect2, route: Callable, avoid: PackedVector2Array = PackedVector2Array()) -> Dictionary:
	var links_out: Array = []
	var rejected: Array = []
	var ends: PackedVector2Array = avoid.duplicate()
	var taken: Array[bool] = [false, false, false, false]
	var base: float = -1.0
	for diagonal: bool in [false, true]:
		for cd: Array in cands:
			var d: float = cd[0]
			if base < 0.0 and d > MapConst.px_of_km(SEARCH_KM):
				break
			if base >= 0.0 and d > base + extra_px():
				break
			var sector: int = cd[4]
			var sides: Array = DIAGONAL_SIDES.get(sector, []) as Array if diagonal else []
			if not diagonal and SECTOR_SIDE[sector] >= 0:
				sides = [SECTOR_SIDE[sector]]
			for side: int in sides:
				if taken[side]:
					continue
				var end: PackedVector2Array = exit_end(ring, cd[2] as Vector2, side, ends)
				if end.is_empty():
					rejected.append({"line": cd[1], "sector": sector, "reason": "spacing"})
					continue
				var r: Dictionary = route.call(cd[2] as Vector2, end[0])
				if not bool(r.get("ok", false)):
					rejected.append({"line": cd[1], "sector": sector, "reason": String(r.get("reason", "no_route"))})
					continue
				if base < 0.0:
					base = d
				r.erase("ok")
				r["line"] = cd[1]
				r["dist_px"] = d
				r["angle"] = cd[3]
				r["sector"] = sector
				r["side"] = GuildKitCommon.FENCE_SIDES[side]
				links_out.append(r)
				ends.append(end[0])
				taken[side] = true
				break
	return {"links": links_out, "rejected": rejected}


static func _fail(reason: String, origin: Vector2i, g: int) -> Dictionary:
	return {"ok": false, "reason": reason, "built": false, "origin": [origin.x, origin.y], "level": g, "links": [],
		"ring": [], "ring_dropped": [], "gates": [], "rejected": []}


#level_of(block) -> int, when valid, stands in for the levelled baked ground.
static func _make_plan(origin: Vector2i, g: int, track: Array, level_of: Callable = Callable()) -> Dictionary:
	var grid: Dictionary = _grid()
	if grid.is_empty():
		return _fail("no_bake", origin, g)
	if level_of.is_valid():
		grid["level_of"] = level_of
	grid["origin"] = origin
	grid["g"] = g
	grid["spur"] = _spur_cells(track, int(grid["w"]))
	var avoid: PackedVector2Array = PackedVector2Array()
	var rail: Dictionary = rail_gate(origin, track)
	if not rail.is_empty():
		avoid.append(gate_point(origin, rail))
	var ring: Dictionary = _ring(grid)
	var gapped: bool = not (ring["dropped"] as Array).is_empty()
	var picked: Dictionary = select(candidates(origin), ring_rect(origin), func(join: Vector2, end: Vector2) -> Dictionary:
		if gapped and not _joined(ring["pieces"], end):
			return {"ok": false, "reason": "ring"}
		return _route(grid, join, end), avoid)
	var links_out: Array = picked["links"]
	var rejected: Array = picked["rejected"]
	if links_out.is_empty():
		var out: Dictionary = _fail("no_route" if rejected.is_empty() else String(rejected[0]["reason"]), origin, g)
		out["rejected"] = rejected
		return out
	var gates: Array = []
	for lk: Dictionary in links_out:
		lk["gate"] = gate_of(origin, ring_rect(origin), _end_of(lk))
		gates.append((lk["gate"] as Dictionary).duplicate())
	return {"ok": true, "reason": "", "built": false, "origin": [origin.x, origin.y], "level": g, "links": links_out,
		"ring": ring["pieces"], "ring_dropped": ring["dropped"], "gates": gates, "rejected": rejected}


static func _end_of(lk: Dictionary) -> Vector2:
	var pts: Array = lk["pts"]
	return Vector2(float(pts[pts.size() - 2]), float(pts[pts.size() - 1]))


#True when p lies within JOIN_PX of a sample of one of the ring pieces.
static func _joined(pieces: Array, p: Vector2) -> bool:
	for pc: Dictionary in pieces:
		var pts: Array = pc["pts"]
		for k: int in range(0, pts.size(), 2):
			if p.distance_to(Vector2(float(pts[k]), float(pts[k + 1]))) <= JOIN_PX:
				return true
	return false


#Closed ring centre line around the reserve of origin, 1 px samples from the middle of the north side clockwise,
#rounded corners; the last sample repeats the first.
static func ring_line(origin: Vector2i) -> PackedVector2Array:
	var r: Rect2 = ring_rect(origin)
	var c: float = RING_CORNER_PX
	var raw: PackedVector2Array = PackedVector2Array([Vector2(r.get_center().x, r.position.y)])
	var corners: Array[Vector2] = [Vector2(r.end.x - c, r.position.y + c), Vector2(r.end.x - c, r.end.y - c),
		Vector2(r.position.x + c, r.end.y - c), Vector2(r.position.x + c, r.position.y + c)]
	for i: int in 4:
		var a0: float = -PI * 0.5 + PI * 0.5 * i
		for k: int in ARC_STEPS + 1:
			raw.append(corners[i] + Vector2.from_angle(a0 + PI * 0.5 * k / ARC_STEPS) * c)
	raw.append(raw[0])
	return _resample(raw)


#Ring pieces of the plan grid: the ring line split where water or rail runs past what a footbridge or a level crossing
#takes, each piece running from one break to the next; every piece graded and painted as _lay_ring lays it. {pieces,
#dropped} where dropped lists the stretches left out as {from, to, reason}, from and to the end samples in image px.
static func _ring(grid: Dictionary) -> Dictionary:
	var origin: Vector2i = grid["origin"]
	var loop: PackedVector2Array = ring_line(origin)
	var n: int = loop.size() - 1
	var state: PackedByteArray = PackedByteArray()
	state.resize(n)
	var first: int = -1
	for i: int in n:
		var b: Vector2i = MapSpace.img_to_block(loop[i])
		var j: int = b.y * int(grid["w"]) + b.x
		if _wet(grid, j):
			state[i] = RING_WET if _bridgeable(grid, j) else RING_SEA
		elif _rail(grid, j):
			state[i] = RING_RAIL
		elif first < 0:
			first = i
	if first < 0:
		return {"pieces": [], "dropped": []}
	var keep: Array[bool] = []
	keep.resize(n + 1)
	var i0: int = 0
	while i0 <= n:
		var s: int = state[(first + i0) % n]
		if s == RING_OK:
			keep[i0] = true
			i0 += 1
			continue
		var i1: int = i0
		while i1 <= n and state[(first + i1) % n] == s:
			i1 += 1
		var fits: bool = (s == RING_WET and i1 - i0 <= BRIDGE_MAX_PX) or (s == RING_RAIL and i1 - i0 <= CROSS_PX)
		for k: int in range(i0, i1):
			keep[k] = fits
		i0 = i1
	var start: int = 0
	for k: int in n:
		if keep[k] and not keep[(k + n - 1) % n]:
			start = k
			break
	var out: Array = []
	var dropped: Array = []
	var run: PackedVector2Array = PackedVector2Array()
	for k: int in n + 1:
		var kept: bool = keep[(start + k) % n]
		if kept:
			run.append(loop[(first + start + k) % n])
		if (not kept or k == n) and run.size() >= 2:
			_lay_ring(grid, run, out, dropped)
		if not kept or k == n:
			run = PackedVector2Array()
	return {"pieces": out, "dropped": dropped}


#Lays a ring stretch at CUT_MAX, else at RING_CUT_MAX. One that still fails its grade leaves a gap at each run of
#failing samples (as _grade_gaps groups them), reported in dropped, and the rest is laid the same way as open pieces;
#a closed stretch opens into one piece round a single gap.
static func _lay_ring(grid: Dictionary, run: PackedVector2Array, out: Array, dropped: Array) -> void:
	var piece: Dictionary = _lay(grid, run)
	if not bool(piece["ok"]) and String(piece["reason"]) == "grade":
		piece = _lay(grid, run, RING_CUT_MAX)
	if bool(piece["ok"]):
		piece.erase("ok")
		piece.erase("reason")
		out.append(piece)
		return
	var n: int = run.size()
	if String(piece["reason"]) != "grade":
		dropped.append(_stretch(run[0], run[n - 1], String(piece["reason"])))
		return
	var closed: bool = n > 2 and run[0].is_equal_approx(run[n - 1])
	var m: int = n - 1 if closed else n
	var gaps: Array[Vector2i] = _grade_gaps(piece["fail"] as PackedInt32Array, n, closed)
	for gp: Vector2i in gaps:
		dropped.append(_stretch(run[gp.x % m], run[gp.y % m], "grade"))
	var spans: Array[Vector2i] = []
	if closed:
		for i: int in gaps.size():
			var next: int = gaps[i + 1].x if i + 1 < gaps.size() else gaps[0].x + m
			spans.append(Vector2i(gaps[i].y + 1, next - 1))
	else:
		var from: int = 0
		for gp: Vector2i in gaps:
			spans.append(Vector2i(from, gp.x - 1))
			from = gp.y + 1
		spans.append(Vector2i(from, n - 1))
	var w: int = grid["w"]
	for sp: Vector2i in spans:
		var part: PackedVector2Array = PackedVector2Array()
		for k: int in range(sp.x, sp.y + 1):
			part.append(run[k % m])
		while part.size() > 0 and not _dry(grid, part[0], w):
			part.remove_at(0)
		while part.size() > 0 and not _dry(grid, part[part.size() - 1], w):
			part.remove_at(part.size() - 1)
		if part.size() >= 2:
			_lay_ring(grid, part, out, dropped)


#Gaps of a stretch of n samples round its failing samples: runs of them RING_STUB_PX apart or closer merge, an open
#stretch end that close joins its gap, and a closed stretch (n - 1 distinct samples) merges across its seam, where the
#last gap may end past n - 1.
static func _grade_gaps(fail: PackedInt32Array, n: int, closed: bool) -> Array[Vector2i]:
	var gaps: Array[Vector2i] = []
	for i: int in fail:
		if not gaps.is_empty() and i - gaps[gaps.size() - 1].y <= RING_STUB_PX:
			gaps[gaps.size() - 1].y = i
		else:
			gaps.append(Vector2i(i, i))
	var last: int = gaps.size() - 1
	if closed:
		if last > 0 and gaps[0].x + n - 1 - gaps[last].y <= RING_STUB_PX:
			gaps[last].y = gaps[0].y + n - 1
			gaps.remove_at(0)
	else:
		if gaps[0].x <= RING_STUB_PX:
			gaps[0].x = 0
		if n - 1 - gaps[last].y <= RING_STUB_PX:
			gaps[last].y = n - 1
	return gaps


static func _stretch(a: Vector2, b: Vector2, reason: String) -> Dictionary:
	return {"from": [a.x, a.y], "to": [b.x, b.y], "reason": reason}


#True when the block under p is neither water nor rail.
static func _dry(grid: Dictionary, p: Vector2, w: int) -> bool:
	var b: Vector2i = MapSpace.img_to_block(p)
	var j: int = b.y * w + b.x
	return not _wet(grid, j) and not _rail(grid, j)


#Path from the join point to end on the ring, staying outside the ring rect: {ok, reason, pts, crossings, cells, cut,
#bridges}.
static func _route(grid: Dictionary, join: Vector2, end: Vector2) -> Dictionary:
	var origin: Vector2i = grid["origin"]
	var ring: Rect2 = ring_rect(origin)
	var start: Vector2i = MapSpace.img_to_block(join)
	var goal: Vector2i = MapSpace.img_to_block(end + SIDE_NORMALS[side_of(ring, end)] * 1.5)
	var w: int = grid["w"]
	var h: int = grid["h"]
	var region: Rect2i = Rect2i(start.min(goal), (start - goal).abs() + Vector2i.ONE).grow(WINDOW_BLOCKS)
	region = region.intersection(Rect2i(0, 0, w, h))
	var astar: AStarGrid2D = AStarGrid2D.new()
	astar.region = region
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for by: int in range(region.position.y, region.end.y):
		for bx: int in range(region.position.x, region.end.x):
			var b: Vector2i = Vector2i(bx, by)
			var j: int = by * w + bx
			if _inside(ring, b) and b != goal:
				astar.set_point_solid(b, true)
				continue
			if _wet(grid, j):
				if _bridgeable(grid, j):
					astar.set_point_weight_scale(b, BRIDGE_W)
				else:
					astar.set_point_solid(b, true)
				continue
			var lv: int = _level(grid, b)
			var relief: int = 0
			for nb4: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nb: Vector2i = b + nb4
				if region.has_point(nb) and not _wet(grid, nb.y * w + nb.x):
					relief = maxi(relief, absi(_level(grid, nb) - lv))
			var cost: float = 1.0 + STEP_W * minf(float(relief), float(MAX_STEP)) + (CLIFF_W if relief > MAX_STEP else 0.0)
			astar.set_point_weight_scale(b, cost + (RAIL_W if _rail(grid, j) else 0.0))
	if not region.has_point(start) or not region.has_point(goal) or astar.is_point_solid(start) \
			or astar.is_point_solid(goal):
		return {"ok": false, "reason": "water"}
	var ids: Array[Vector2i] = astar.get_id_path(start, goal)
	if ids.is_empty():
		return {"ok": false, "reason": "water"}
	var raw: PackedVector2Array = PackedVector2Array([join])
	for k: int in range(1, ids.size()):
		raw.append(Vector2(ids[k] * MapConst.BLOCK_PX) + Vector2.ONE)
	raw.append(end)
	var pts: PackedVector2Array = _resample(_smooth(raw))
	if float(pts.size() - 1) > join.distance_to(end) * DETOUR + DETOUR_PX:
		return {"ok": false, "reason": "water"}
	return _lay(grid, pts)


#Crossings, grade, paint and footbridges of a sampled path whose ends lie on dry ground off the track:
#{ok, reason, pts, crossings, cells, cut, bridges}, graded to cut_max; a grade failure carries fail as _grade gives it.
static func _lay(grid: Dictionary, pts: PackedVector2Array, cut_max: int = CUT_MAX) -> Dictionary:
	var w: int = grid["w"]
	var crossings: Array = []
	var spans: Array[Vector2i] = []
	var run: int = 0
	for i: int in pts.size():
		var b: Vector2i = MapSpace.img_to_block(pts[i])
		var j: int = b.y * w + b.x
		if _wet(grid, j):
			if not _bridgeable(grid, j) or i == 0 or i == pts.size() - 1:
				return {"ok": false, "reason": "water"}
			if spans.is_empty() or spans[spans.size() - 1].y != i - 1:
				spans.append(Vector2i(i, i))
			else:
				spans[spans.size() - 1].y = i
			continue
		if _rail(grid, j):
			run += 1
			if run > CROSS_PX or i == 0 or i == pts.size() - 1:
				return {"ok": false, "reason": "rail"}
		elif run > 0:
			var mid: Vector2 = pts[i - 1 - run / 2]
			crossings.append([mid.x, mid.y])
			run = 0
	for sp: Vector2i in spans:
		if sp.y - sp.x + 1 > BRIDGE_MAX_PX:
			return {"ok": false, "reason": "water"}
	var grade: Dictionary = _grade(grid, pts, spans, cut_max)
	if not bool(grade["ok"]):
		return {"ok": false, "reason": "grade", "fail": grade["fail"]}
	var flat: Array = []
	for p: Vector2 in pts:
		flat.append_array([p.x, p.y])
	return {"ok": true, "reason": "", "pts": flat, "crossings": crossings,
		"cells": _paint(grid, flat, fence_rect(grid["origin"] as Vector2i)), "cut": grade["cut"],
		"bridges": _bridges(grid, pts, spans, grade["deck"])}


#Target level per sample, lower only, steps of MAX_STEP at most; a bridged span starts at the lower bank level and its deck
#is the highest target on it. {ok, cut, deck} where cut lists the blocks it lowers and deck the deck level per span; a
#target more than cut_max below the ground fails, {ok: false, fail} listing those samples in order.
static func _grade(grid: Dictionary, pts: PackedVector2Array, spans: Array[Vector2i], cut_max: int = CUT_MAX) -> Dictionary:
	var n: int = pts.size()
	var w: int = grid["w"]
	var ground: PackedInt32Array = PackedInt32Array()
	ground.resize(n)
	for i: int in n:
		ground[i] = _level(grid, MapSpace.img_to_block(pts[i]))
	for sp: Vector2i in spans:
		var bank: int = mini(ground[sp.x - 1], ground[sp.y + 1])
		for i: int in range(sp.x, sp.y + 1):
			ground[i] = bank
	var y: PackedInt32Array = ground.duplicate()
	for i: int in range(1, n):
		y[i] = mini(y[i], y[i - 1] + MAX_STEP)
	for i: int in range(n - 2, -1, -1):
		y[i] = mini(y[i], y[i + 1] + MAX_STEP)
	var fail: PackedInt32Array = PackedInt32Array()
	for i: int in n:
		if ground[i] - y[i] > cut_max:
			fail.append(i)
	if not fail.is_empty():
		return {"ok": false, "fail": fail}
	var low: Dictionary = {}
	for i: int in n:
		var b0: Vector2i = MapSpace.img_to_block(pts[i])
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var b: Vector2i = b0 + Vector2i(dx, dy)
				var j: int = b.y * w + b.x
				if _wet(grid, j) or _rail(grid, j) or MapTerrainPatch.kept_at(j):
					continue
				var cur: int = _level(grid, b)
				if y[i] < cur and cur - y[i] <= cut_max + 1:
					low[b] = mini(int(low.get(b, cur)), y[i])
	var cut: Array = []
	var keys: Array = low.keys()
	keys.sort()
	for b: Vector2i in keys:
		cut.append_array([b.x, b.y, int(low[b])])
	var deck: Array = []
	for sp: Vector2i in spans:
		var top: int = y[sp.x]
		for i: int in range(sp.x, sp.y + 1):
			top = maxi(top, y[i])
		deck.append(top)
	return {"ok": true, "cut": cut, "deck": deck}


#Span records of the wet runs of a path, deck levels as _grade gives them.
static func _bridges(grid: Dictionary, pts: PackedVector2Array, spans: Array[Vector2i], deck: Array) -> Array:
	var out: Array = []
	for k: int in spans.size():
		var sp: Vector2i = spans[k]
		out.append(GuildFootbridge.record("fb%d" % k, pts[sp.x - 1], pts[sp.y + 1], int(deck[k]),
			grid["level"] as PackedByteArray, int(grid["w"]), int(grid["h"])))
	return out


#Trail cells of one path in the RoutePaint trail codes of the baked trails; blocks that overlap the fence rect stay bare,
#so every painted block lies wholly outside the fence.
static func _paint(grid: Dictionary, flat: Array, fence: Rect2) -> Array:
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = -lo
	for k: int in range(0, flat.size(), 2):
		lo = lo.min(Vector2(flat[k], flat[k + 1]))
		hi = hi.max(Vector2(flat[k], flat[k + 1]))
	var b0: Vector2i = MapSpace.img_to_block(lo) - Vector2i(3, 3)
	var b1: Vector2i = MapSpace.img_to_block(hi) + Vector2i(3, 3)
	var w: int = grid["w"]
	b0 = b0.max(Vector2i.ZERO)
	b1 = b1.min(Vector2i(w - 1, int(grid["h"]) - 1))
	var bw: int = b1.x - b0.x + 1
	var bh: int = b1.y - b0.y + 1
	var ok: PackedByteArray = PackedByteArray()
	ok.resize(bw * bh)
	for by: int in bh:
		for bx: int in bw:
			var b: Vector2i = b0 + Vector2i(bx, by)
			var j: int = b.y * w + b.x
			var whole: Rect2 = Rect2(Vector2(b * MapConst.BLOCK_PX), Vector2(MapConst.BLOCK_PX, MapConst.BLOCK_PX))
			if not _paintable(grid, j) or fence.intersects(whole):
				continue
			ok[by * bw + bx] = 1
	var shift: Vector2 = Vector2(b0 * MapConst.BLOCK_PX)
	var local: Array = []
	for k: int in range(0, flat.size(), 2):
		local.append_array([float(flat[k]) - shift.x, float(flat[k + 1]) - shift.y])
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(bw * bh)
	RoutePaint.paint_line(mask, {"pts": local, "rw": bw}, ok, 0.0)
	var cells: Array = []
	for i: int in mask.size():
		if mask[i] != RoutePaint.NONE:
			cells.append_array([b0.x + i % bw, b0.y + i / bw, mask[i]])
	return cells


static func _smooth(p: PackedVector2Array) -> PackedVector2Array:
	var cur: PackedVector2Array = p
	for _pass: int in SMOOTH_PASSES:
		if cur.size() < 3:
			return cur
		var nx: PackedVector2Array = PackedVector2Array([cur[0]])
		for i: int in cur.size() - 1:
			nx.append(cur[i].lerp(cur[i + 1], 0.25))
			nx.append(cur[i].lerp(cur[i + 1], 0.75))
		nx.append(cur[cur.size() - 1])
		cur = nx
	return cur


#Points 1 px apart along p, both ends kept exactly.
static func _resample(p: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([p[0]])
	var carry: float = 0.0
	for i: int in p.size() - 1:
		var a: Vector2 = p[i]
		var seg: float = a.distance_to(p[i + 1])
		var t: float = 1.0 - carry
		while t <= seg:
			out.append(a.lerp(p[i + 1], t / seg))
			t += 1.0
		carry = seg - (t - 1.0)
	if out[out.size() - 1].distance_to(p[p.size() - 1]) > 0.25:
		out.append(p[p.size() - 1])
	else:
		out[out.size() - 1] = p[p.size() - 1]
	return out


#Baked bytes the plan reads, or {} when one is missing or of another size.
static func _grid() -> Dictionary:
	var level: Image = MapData.block_level()
	if level == null:
		return {}
	var out: Dictionary = {"w": level.get_width(), "h": level.get_height(), "level": level.get_data()}
	for key: StringName in [&"sea_frac", &"river_mask", &"pond_mask", &"rail_mask", &"occupancy", &"bridge_occ",
			&"paint"]:
		var img: Image = MapData.baked_image(key)
		if img == null or img.get_size() != level.get_size():
			if key == &"sea_frac" or key == &"river_mask" or key == &"rail_mask":
				return {}
			out[key] = PackedByteArray()
			continue
		out[key] = img.get_data()
	return out


#Track cells of a planned hall branch, by block index.
static func _spur_cells(track: Array, w: int) -> Dictionary:
	var out: Dictionary = {}
	for k: int in range(0, track.size() - 1, 2):
		var b: Vector2i = MapSpace.img_to_block(Vector2(float(track[k]), float(track[k + 1])))
		for dy: int in range(-2, 3):
			for dx: int in range(-2, 3):
				if dx * dx + dy * dy <= RAIL_HARD_R2:
					out[(b.y + dy) * w + b.x + dx] = true
	return out


static func _wet(grid: Dictionary, j: int) -> bool:
	var pond: PackedByteArray = grid[&"pond_mask"]
	var level: PackedByteArray = grid["level"]
	return j < 0 or j >= level.size() or (grid[&"sea_frac"] as PackedByteArray)[j] >= MapConst.SEA_BYTE \
		or (grid[&"river_mask"] as PackedByteArray)[j] != 0 or (not pond.is_empty() and pond[j] != 0) \
		or level[j] < MapConst.LEVEL_SHORE


#Wet blocks a footbridge may cross: river or pond water off the sea, rail and existing bridge decks.
static func _bridgeable(grid: Dictionary, j: int) -> bool:
	var deck: PackedByteArray = grid[&"bridge_occ"]
	return j >= 0 and (grid[&"sea_frac"] as PackedByteArray)[j] < MapConst.SEA_BYTE and (deck.is_empty() or deck[j] == 0) \
		and not _rail(grid, j) and ((grid[&"river_mask"] as PackedByteArray)[j] != 0
		or (not (grid[&"pond_mask"] as PackedByteArray).is_empty() and (grid[&"pond_mask"] as PackedByteArray)[j] != 0))


static func _rail(grid: Dictionary, j: int) -> bool:
	return (grid[&"rail_mask"] as PackedByteArray)[j] == RAIL_HARD or (grid["spur"] as Dictionary).has(j)


#RoutePaint's paint rule: dry land off rail track, bridge decks, buildings and settlement paint.
static func _paintable(grid: Dictionary, j: int) -> bool:
	if _wet(grid, j) or _rail(grid, j):
		return false
	var occ: PackedByteArray = grid[&"occupancy"]
	var deck: PackedByteArray = grid[&"bridge_occ"]
	var paint: PackedByteArray = grid[&"paint"]
	return (occ.is_empty() or (occ[j] != 1 and occ[j] != 3)) and (deck.is_empty() or deck[j] != 1) \
		and (paint.is_empty() or paint[j] == 0)


#Ground level of block b once the reserve is levelled, or the grid's level_of lookup when it has one.
static func _level(grid: Dictionary, b: Vector2i) -> int:
	if grid.has("level_of"):
		return int((grid["level_of"] as Callable).call(b))
	return MapTerrainPatch.levelled_at(b, grid["origin"], int(grid["g"]), grid["level"] as PackedByteArray,
		int(grid["w"]))


static func _inside(r: Rect2, b: Vector2i) -> bool:
	return r.has_point(Vector2(b * MapConst.BLOCK_PX) + Vector2.ONE)

static func _rect_dist(r: Rect2, p: Vector2) -> float:
	var dx: float = maxf(0.0, maxf(r.position.x - p.x, p.x - r.end.x))
	var dy: float = maxf(0.0, maxf(r.position.y - p.y, p.y - r.end.y))
	return sqrt(dx * dx + dy * dy)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var data: Variant = MapData.read_json(MapData.BAKED_DIR + LINES_FILE)
	_lines = (data as Dictionary).get("lines", []) as Array if data is Dictionary else []
