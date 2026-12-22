class_name GuildPathCases

#Hall walking paths: sector selection on fixture candidates (one exit per side, diagonal fallback, the extra-distance
#rule, unreachable joins, exit spacing), laid only once the Stables stand, the default game ring and exits (closed ring
#outside the fence, a north exit, fence gates on every exit end, no cell over the fence, trail colours), the ring open
#only at the rail gate, a failed ring grade laid open round a reported gap, a looser ring grade keeping the ring whole,
#exits ending in a ring gap rejected (the plan failing when none is left), rail met only at crossings, footbridges over
#water, and the record through to_dict and a JSON save.

const EDGE_EPS: float = 0.01
const FIXTURES: Dictionary = {"Kathaya": Vector2i(3144, 1404), "Suorr": Vector2i(1982, 832), "Aerdis": Vector2i(3154, 1758)}
const FIXTURE_SITES: int = 12
const JOIN_EPS: float = 1.5
const SYNTH_MIN_PTS: int = 16
const SYNTH_BAND_PX: float = 4.0
#Fixture ring rect for the select cases; its centre sits at (50, 50).
const RING: Rect2 = Rect2(0, 0, 100, 100)
#Blocks round a join whose path and baked trail colours are compared.
const COLOUR_R: int = 6
#Levels a test ring gap is raised, and its half length in ring samples round an exit end.
const GAP_RISE: int = 60
const GAP_HALF: int = 12


static func run(res: Dictionary) -> void:
	GuildHallState.clear()
	GuildPaths.reset()
	_case_select_side(res)
	_case_select_diagonal(res)
	_case_select_extra(res)
	_case_select_spacing(res)
	if MapData.block_level() == null or MapData.baked_image(&"rail_mask") == null:
		TestFixtures.check(res, "the hall paths have baked levels and rail to work on", false, "no bake")
		return
	_case_stables_gate(res)
	_case_default(res)
	_case_north(res)
	_case_sides(res)
	_case_ring(res)
	_case_gates(res)
	_case_outside(res)
	_case_paint_fence(res)
	_case_ring_grade(res)
	_case_ring_gap_exit(res)
	_case_ring_all_gaps(res)
	_case_ring_gate(res)
	_case_colour(res)
	_case_rail(res)
	_case_round_trip(res)
	_case_fixtures(res)
	_case_bridge_fixture(res)
	GuildHallState.clear()
	MapTerrainPatch.clear()


static func _always(_join: Vector2, end: Vector2) -> Dictionary:
	return {"ok": true, "reason": "", "end": end}


static func _lines_of(picked: Dictionary) -> Array:
	return (picked["links"] as Array).map(func(l: Dictionary) -> int: return int(l["line"]))


static func _sides_of(picked: Dictionary) -> Array:
	return (picked["links"] as Array).map(func(l: Dictionary) -> String: return String(l["side"]))


static func _why(picked: Dictionary) -> Array:
	return (picked["rejected"] as Array).map(func(r: Dictionary) -> String: return "%d:%s" % [r["line"], r["reason"]])


#A fixture candidate in candidates() form for a join point around RING.
static func _cand(d: float, line: int, join: Vector2) -> Array:
	var a: float = (join - RING.get_center()).angle()
	return [d, line, join, a, GuildPaths.sector_of(a)]


static func _case_select_side(res: Dictionary) -> void:
	var cands: Array = [_cand(5.0, 4, Vector2(150, -50)), _cand(10.0, 1, Vector2(160, 50)), _cand(12.0, 2, Vector2(160, 40)),
		_cand(14.0, 3, Vector2(50, -60))]
	var picked: Dictionary = GuildPaths.select(cands, RING, _always)
	TestFixtures.check(res, "each side takes the nearest join of its own sector once, and a diagonal join waits while both of "
		+ "its sides have one", _lines_of(picked) == [1, 3] and _sides_of(picked) == ["e", "n"],
		"%s %s" % [str(_lines_of(picked)), str(_sides_of(picked))])


static func _case_select_diagonal(res: Dictionary) -> void:
	var cands: Array = [_cand(5.0, 4, Vector2(150, -50)), _cand(10.0, 1, Vector2(160, 50))]
	var picked: Dictionary = GuildPaths.select(cands, RING, _always)
	var empty: Dictionary = GuildPaths.select([_cand(10.0, 1, Vector2(160, 50))], RING, _always)
	TestFixtures.check(res, "a diagonal join serves a side whose own sector has no join; a sector with none gets no exit",
		_lines_of(picked) == [1, 4] and _sides_of(picked) == ["e", "n"] and _sides_of(empty) == ["e"],
		"%s %s %s" % [str(_lines_of(picked)), str(_sides_of(picked)), str(_sides_of(empty))])


static func _case_select_extra(res: Dictionary) -> void:
	var extra: float = GuildPaths.extra_px()
	var cands: Array = [_cand(10.0, 1, Vector2(160, 50)), _cand(10.0 + extra - 1.0, 2, Vector2(-60, 50)),
		_cand(10.0 + extra + 1.0, 3, Vector2(50, 160))]
	var picked: Dictionary = GuildPaths.select(cands, RING, _always)
	TestFixtures.check(res, "a join within nearest + %.1f px (25 km) gets an exit; one past it does not" % extra,
		_lines_of(picked) == [1, 2], str(_lines_of(picked)))
	var skip: Array = [_cand(10.0, 1, Vector2(160, 50)), _cand(20.0, 2, Vector2(160, 60))]
	var blocked: Dictionary = GuildPaths.select(skip, RING, func(join: Vector2, end: Vector2) -> Dictionary:
		return {"ok": false, "reason": "water"} if join == Vector2(160, 50) else _always(join, end))
	TestFixtures.check(res, "an unreachable join is skipped and the next one of the sector takes the side",
		_lines_of(blocked) == [2] and _why(blocked) == ["1:water"], "%s %s" % [str(_lines_of(blocked)), str(_why(blocked))])


static func _case_select_spacing(res: Dictionary) -> void:
	var corner: Dictionary = GuildPaths.select([_cand(10.0, 1, Vector2(95, -60)), _cand(12.0, 2, Vector2(160, 5))], RING,
		_always)
	var ends: Array = (corner["links"] as Array).map(func(l: Dictionary) -> Vector2: return l["end"] as Vector2)
	var sep: float = (ends[0] as Vector2).distance_to(ends[1] as Vector2) if ends.size() == 2 else 0.0
	var walled: PackedVector2Array = PackedVector2Array([Vector2(100, 25), Vector2(100, 55), Vector2(100, 85)])
	var full: Dictionary = GuildPaths.select([_cand(10.0, 1, Vector2(160, 50))], RING, _always, walled)
	TestFixtures.check(res, "exit ends keep %.0f px apart and a side with no such place left rejects its join"
		% GuildPaths.MIN_SEP_PX, ends.size() == 2 and sep >= GuildPaths.MIN_SEP_PX - EDGE_EPS
		and _lines_of(full).is_empty() and _why(full) == ["1:spacing"], "sep %.2f %s" % [sep, str(_why(full))])


static func _found(loadout: Dictionary) -> void:
	GuildHallState.clear()
	GuildHallSetup.found(GuildHallSetup.default_site(), loadout)


static func _case_stables_gate(res: Dictionary) -> void:
	_found({})
	var before: bool = GuildPaths.is_built() or not GuildHallState.paths().is_empty()
	var closed: bool = GuildPaths.fence_gates(GuildHallState.paths(), {}).is_empty()
	GuildHallSetup.on_stables_completed(1)
	TestFixtures.check(res, "paths are laid only when the Stables reach level 1, and the fence has no exit gate before",
		not before and closed and GuildPaths.is_built(), "before %s after %s" % [before, GuildPaths.is_built()])


static func _ends(lk: Dictionary) -> Array[Vector2]:
	var pts: Array = lk["pts"]
	return [Vector2(float(pts[0]), float(pts[1])), Vector2(float(pts[pts.size() - 2]), float(pts[pts.size() - 1]))]


static func _case_default(res: Dictionary) -> void:
	_found(GuildHallSetup.LOADOUT_DEFAULT)
	var laid: Array = GuildPaths.laid()
	MapTerrainPatch.apply_state()
	var painted: int = 0
	for lk: Dictionary in laid:
		var cells: Array = lk["cells"]
		for k: int in range(0, cells.size(), 3):
			if MapTrailPatch.trail_at(Vector2i(int(cells[k]), int(cells[k + 1]))) != RoutePaint.NONE:
				painted += 1
	TestFixtures.check(res, "the default game hall has a ring and exits, painted as trails",
		GuildPaths.is_built() and not GuildPaths.links().is_empty() and laid.size() > GuildPaths.links().size()
		and painted > 0 and MapTrailPatch.active(), "pieces %d painted %d" % [laid.size(), painted])


static func _case_north(res: Dictionary) -> void:
	var sides: Array = GuildPaths.links().map(func(l: Dictionary) -> String: return String(l["side"]))
	TestFixtures.check(res, "the default site at %s has a north exit" % str(GuildHallState.origin()), sides.has("n"),
		str(sides))


#Default site: one exit per side and every exit end MIN_SEP_PX from the others and from the rail gate.
static func _case_sides(res: Dictionary) -> void:
	var origin: Vector2i = GuildHallState.origin()
	var points: Array[Vector2] = []
	var sides: Array = []
	for lk: Dictionary in GuildPaths.links():
		sides.append(String(lk["side"]))
		points.append(_ends(lk)[1])
	var rail: Dictionary = GuildPaths.rail_gate(origin, GuildHallState.link().get("pts", []) as Array)
	if not rail.is_empty():
		points.append(GuildPaths.gate_point(origin, rail))
	var bad: PackedStringArray = PackedStringArray()
	for i: int in points.size():
		for j: int in range(i + 1, points.size()):
			if points[i].distance_to(points[j]) < GuildPaths.MIN_SEP_PX - EDGE_EPS:
				bad.append("%s-%s %.1f" % [str(points[i]), str(points[j]), points[i].distance_to(points[j])])
	var unique: bool = true
	for s: String in sides:
		unique = unique and sides.count(s) == 1
	TestFixtures.check(res, "the default exits take distinct sides and their ends and the rail gate keep %.0f px apart"
		% GuildPaths.MIN_SEP_PX, unique and bad.is_empty() and not rail.is_empty(),
		"%s rail %s %s" % [str(sides), str(rail), ", ".join(bad)])


#Without a rail branch the ring is one closed piece round the fence; with the branch every ring sample left out lies
#on rail or water.
static func _case_ring(res: Dictionary) -> void:
	var origin: Vector2i = GuildHallState.origin()
	var bare: Dictionary = GuildPaths.plan(GuildRailLink._state_site())
	var ring: Array = bare["ring"]
	var closed: bool = ring.size() == 1
	var box: Rect2 = Rect2()
	if closed:
		var e: Array[Vector2] = _ends(ring[0])
		closed = e[0].distance_to(e[1]) < EDGE_EPS
		var pts: Array = (ring[0] as Dictionary)["pts"]
		box = Rect2(e[0], Vector2.ZERO)
		for k: int in range(0, pts.size(), 2):
			box = box.expand(Vector2(float(pts[k]), float(pts[k + 1])))
	var fence: Rect2 = GuildPaths.fence_rect(origin)
	TestFixtures.check(res, "with no rail branch the ring is one closed loop round the fence rect",
		closed and box.encloses(fence) and not box.grow(-GuildPaths.RING_PX - 1.0).encloses(fence),
		"pieces %d box %s fence %s" % [ring.size(), str(box), str(fence)])
	var grid: Dictionary = GuildPaths._grid()
	grid["origin"] = origin
	grid["spur"] = GuildPaths._spur_cells(GuildHallState.link().get("pts", []) as Array, int(grid["w"]))
	var kept: Dictionary = {}
	for pc: Dictionary in GuildHallState.paths()["ring"]:
		var pts: Array = pc["pts"]
		for k: int in range(0, pts.size(), 2):
			kept[Vector2i(roundi(float(pts[k]) * 64.0), roundi(float(pts[k + 1]) * 64.0))] = true
	var stray: int = 0
	var gaps: int = 0
	for p: Vector2 in GuildPaths.ring_line(origin):
		if kept.has(Vector2i(roundi(p.x * 64.0), roundi(p.y * 64.0))):
			continue
		gaps += 1
		var b: Vector2i = MapSpace.img_to_block(p)
		var j: int = b.y * int(grid["w"]) + b.x
		if not GuildPaths._wet(grid, j) and not GuildPaths._rail(grid, j):
			stray += 1
	TestFixtures.check(res, "the built ring leaves out only samples on rail or water", stray == 0,
		"gaps %d stray %d" % [gaps, stray])


#Every exit ends on the ring at its gate, every fence gate but the rail gate has an exit end, and the grounds gaps
#count one per gate.
static func _case_gates(res: Dictionary) -> void:
	var origin: Vector2i = GuildHallState.origin()
	var link: Dictionary = GuildHallState.link()
	var gates: Array = GuildPaths.fence_gates(GuildHallState.paths(), link)
	var rail: Dictionary = GuildPaths.rail_gate(origin, link.get("pts", []) as Array)
	var ring: Rect2 = GuildPaths.ring_rect(origin)
	var bad: PackedStringArray = PackedStringArray()
	var ends: Array[Vector2] = []
	for lk: Dictionary in GuildPaths.links():
		var e: Vector2 = _ends(lk)[1]
		ends.append(e)
		if not ring.grow(EDGE_EPS).has_point(e) or ring.grow(-EDGE_EPS).has_point(e):
			bad.append("end %s off the ring" % str(e))
		if GuildPaths.gate_point(origin, lk["gate"]).distance_to(e) > EDGE_EPS:
			bad.append("end %s gate %s" % [str(e), str(lk["gate"])])
	for gt: Dictionary in gates:
		if gt == rail:
			continue
		var hit: bool = false
		for e: Vector2 in ends:
			hit = hit or GuildPaths.gate_point(origin, gt).distance_to(e) < EDGE_EPS
		if not hit:
			bad.append("gate %s has no path" % str(gt))
	var gaps: Dictionary = GuildKitCommon.fence_gaps(gates)
	var count: int = 0
	for s: String in GuildKitCommon.FENCE_SIDES:
		count += (gaps.get(s, []) as Array).size()
	TestFixtures.check(res, "every exit ends on a fence gate and every gate but the rail gate has an exit",
		bad.is_empty() and gates.size() == ends.size() + (0 if rail.is_empty() else 1) and count == gates.size(),
		"gates %d ends %d gaps %d %s" % [gates.size(), ends.size(), count, ", ".join(bad)])


static func _case_outside(res: Dictionary) -> void:
	var fence: Rect2 = GuildPaths.fence_rect(GuildHallState.origin())
	var bad: int = 0
	var cells_n: int = 0
	for pc: Dictionary in GuildPaths.laid():
		var cells: Array = pc["cells"]
		for k: int in range(0, cells.size(), 3):
			cells_n += 1
			if fence.intersects(_block_rect(int(cells[k]), int(cells[k + 1]))):
				bad += 1
		var pts: Array = pc["pts"]
		for k: int in range(0, pts.size(), 2):
			if fence.has_point(Vector2(float(pts[k]), float(pts[k + 1]))):
				bad += 1
	TestFixtures.check(res, "no path cell overlaps the fence and no sample lies inside it", bad == 0 and cells_n > 0,
		"cells %d inside %d" % [cells_n, bad])


static func _block_rect(bx: int, by: int) -> Rect2:
	return Rect2(Vector2(Vector2i(bx, by) * MapConst.BLOCK_PX), Vector2.ONE * MapConst.BLOCK_PX)


#Plan grid of the placed hall with no rail branch.
static func _site_grid() -> Dictionary:
	var grid: Dictionary = GuildPaths._grid()
	grid["origin"] = GuildHallState.origin()
	grid["g"] = int(GuildHallState.paths().get("level", MapTerrainPatch.MIN_LEVEL))
	grid["spur"] = {}
	return grid


#A line painted just outside the east fence edge paints only blocks wholly outside the fence, though the fence edge
#falls inside a block there.
static func _case_paint_fence(res: Dictionary) -> void:
	var grid: Dictionary = _site_grid()
	var fence: Rect2 = GuildPaths.fence_rect(grid["origin"] as Vector2i)
	var flat: Array = []
	for y: int in range(ceili(fence.position.y) + 10, floori(fence.end.y) - 10):
		flat.append_array([fence.end.x + 1.0, float(y)])
	var cells: Array = GuildPaths._paint(grid, flat, fence)
	var edge: int = MapSpace.img_to_block(Vector2(fence.end.x, fence.position.y)).x
	var over: int = 0
	var outside: int = 0
	for k: int in range(0, cells.size(), 3):
		if fence.intersects(_block_rect(int(cells[k]), int(cells[k + 1]))):
			over += 1
		elif int(cells[k]) == edge + 1:
			outside += 1
	TestFixtures.check(res, "path paint along the fence keeps every block wholly outside the fence",
		over == 0 and outside > 0 and fence.intersects(_block_rect(edge, MapSpace.img_to_block(fence.get_center()).y)),
		"cells %d over %d next to the edge block %d" % [cells.size() / 3, over, outside])


#Ring of the site grid with a short stretch raised rise levels over the ground beside it: {ring, hump, grid, ground,
#loop, at} where hump holds the raised blocks, ground is the level beside them and loop[at] is the middle raised sample.
static func _hump_ring(rise: int) -> Dictionary:
	var grid: Dictionary = _site_grid()
	var loop: PackedVector2Array = GuildPaths.ring_line(grid["origin"] as Vector2i)
	var at: int = loop.size() / 4
	var ground: int = GuildPaths._level(grid, MapSpace.img_to_block(loop[at - 6]))
	var lv: PackedByteArray = (grid["level"] as PackedByteArray).duplicate()
	var hump: Dictionary = {}
	for i: int in range(at - 2, at + 3):
		var b: Vector2i = MapSpace.img_to_block(loop[i])
		lv[b.y * int(grid["w"]) + b.x] = ground + rise
		hump[b] = true
	grid["level"] = lv
	return {"ring": GuildPaths._ring(grid), "hump": hump, "grid": grid, "ground": ground, "loop": loop, "at": at}


#Ring samples of pieces that lie on the given blocks.
static func _on_blocks(pieces: Array, blocks: Dictionary) -> int:
	var hits: int = 0
	for pc: Dictionary in pieces:
		var pts: Array = pc["pts"]
		for k: int in range(0, pts.size(), 2):
			if blocks.has(MapSpace.img_to_block(Vector2(float(pts[k]), float(pts[k + 1])))):
				hits += 1
	return hits


#A ring stretch raised past RING_CUT_MAX fails even the looser ring grade: the ring opens into one piece round a gap
#there, reported once in ring_dropped. A stretch raised CUT_MAX + 2 levels fails CUT_MAX, lays at RING_CUT_MAX and the
#ring stays whole.
static func _case_ring_grade(res: Dictionary) -> void:
	var high: Dictionary = _hump_ring(GuildPaths.RING_CUT_MAX + 2)
	var pieces: Array = high["ring"]["pieces"]
	var dropped: Array = high["ring"]["dropped"]
	var stray: int = _on_blocks(pieces, high["hump"])
	var open: bool = pieces.size() == 1 and _ends(pieces[0])[0].distance_to(_ends(pieces[0])[1]) > EDGE_EPS
	var recorded: bool = GuildHallState.paths().has("ring_dropped") \
		and (GuildHallState.paths()["ring_dropped"] as Array).is_empty()
	TestFixtures.check(res, "a ring stretch that fails its grade is reported in ring_dropped and the rest is laid open",
		dropped.size() == 1 and stray == 0 and recorded and open
		and String((dropped[0] as Dictionary).get("reason", "")) == "grade",
		"ground %d pieces %d open %s dropped %s stray %d default record %s"
		% [high["ground"], pieces.size(), open, str(dropped), stray, recorded])
	var loop: PackedVector2Array = high["loop"]
	var at: int = high["at"]
	var far: Vector2 = loop[(at + loop.size() / 2) % loop.size()]
	TestFixtures.check(res, "an exit end in a ring gap is not joined and one on a laid piece is",
		not GuildPaths._joined(pieces, loop[at]) and GuildPaths._joined(pieces, far),
		"gap %s far %s" % [str(loop[at]), str(far)])
	var low: Dictionary = _hump_ring(GuildPaths.CUT_MAX + 2)
	var kept: Array = low["ring"]["pieces"]
	var closed: bool = kept.size() == 1 and _ends(kept[0])[0].distance_to(_ends(kept[0])[1]) < EDGE_EPS
	var strict: String = ""
	if kept.size() == 1:
		var pts: Array = (kept[0] as Dictionary)["pts"]
		var line: PackedVector2Array = PackedVector2Array()
		for k: int in range(0, pts.size(), 2):
			line.append(Vector2(float(pts[k]), float(pts[k + 1])))
		strict = String(GuildPaths._lay(low["grid"], line).get("reason", ""))
	TestFixtures.check(res, "a ring stretch past CUT_MAX lays at RING_CUT_MAX and the ring stays one closed loop",
		(low["ring"]["dropped"] as Array).is_empty() and closed and _on_blocks(kept, low["hump"]) > 0 and strict == "grade",
		"ground %d pieces %d closed %s dropped %s at CUT_MAX %s"
		% [low["ground"], kept.size(), closed, str(low["ring"]["dropped"]), strict])


static func _key(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x * 64.0), roundi(p.y * 64.0))


#Index of the loop sample nearest p, the repeated last sample left out.
static func _nearest(loop: PackedVector2Array, p: Vector2) -> int:
	var best: int = 0
	for i: int in loop.size() - 1:
		if loop[i].distance_to(p) < loop[best].distance_to(p):
			best = i
	return best


#Keys of the loop samples from the one at a forward to the one at b, round the seam when b comes first.
static func _loop_span(loop: PackedVector2Array, a: Array, b: Array) -> Dictionary:
	var n: int = loop.size() - 1
	var k: int = _nearest(loop, Vector2(float(a[0]), float(a[1])))
	var i1: int = _nearest(loop, Vector2(float(b[0]), float(b[1])))
	var out: Dictionary = {}
	while true:
		out[_key(loop[k])] = true
		if k == i1:
			break
		k = (k + 1) % n
	return out


static func _on_samples(pieces: Array, keys: Dictionary) -> int:
	var hits: int = 0
	for pc: Dictionary in pieces:
		var pts: Array = pc["pts"]
		for k: int in range(0, pts.size(), 2):
			if keys.has(_key(Vector2(float(pts[k]), float(pts[k + 1])))):
				hits += 1
	return hits


#Plan of the placed hall with no rail branch, its ground raised by rise(block) levels.
static func _raised_plan(grid: Dictionary, rise: Callable) -> Dictionary:
	return GuildPaths._make_plan(grid["origin"] as Vector2i, int(grid["g"]), [], func(b: Vector2i) -> int:
		return GuildPaths._level(grid, b) + int(rise.call(b)))


#The ring stretch under the last exit end of the bare plan raised GAP_RISE levels fails even RING_CUT_MAX: one gap
#reported in ring_dropped with no laid sample on it, the ring one open piece round it, and that exit rejected with
#reason ring and given no gate.
static func _case_ring_gap_exit(res: Dictionary) -> void:
	var grid: Dictionary = _site_grid()
	var origin: Vector2i = grid["origin"]
	var bare: Array = GuildPaths._make_plan(origin, int(grid["g"]), [])["links"]
	if bare.is_empty():
		TestFixtures.check(res, "the bare hall plan has an exit to put a ring gap under", false, "no exit")
		return
	var target: Dictionary = bare[bare.size() - 1]
	var e: Vector2 = _ends(target)[1]
	var loop: PackedVector2Array = GuildPaths.ring_line(origin)
	var at: int = _nearest(loop, e)
	var hump: Dictionary = {}
	for i: int in range(at - GAP_HALF, at + GAP_HALF + 1):
		hump[MapSpace.img_to_block(loop[posmod(i, loop.size() - 1)])] = true
	var p: Dictionary = _raised_plan(grid, func(b: Vector2i) -> int: return GAP_RISE if hump.has(b) else 0)
	var pieces: Array = p["ring"]
	var dropped: Array = p["ring_dropped"]
	var on_gap: int = -1
	var centred: bool = false
	if dropped.size() == 1:
		var gap: Dictionary = _loop_span(loop, dropped[0]["from"], dropped[0]["to"])
		on_gap = _on_samples(pieces, gap)
		centred = gap.has(_key(loop[at]))
	var open: bool = pieces.size() == 1 and _ends(pieces[0])[0].distance_to(_ends(pieces[0])[1]) > EDGE_EPS
	TestFixtures.check(res, "a ring stretch that fails RING_CUT_MAX leaves one grade gap in ring_dropped, no laid sample "
		+ "on it, and one open ring piece", bool(p["ok"]) and open and dropped.size() == 1 and on_gap == 0 and centred
		and String((dropped[0] as Dictionary).get("reason", "")) == "grade",
		"ok %s pieces %d open %s dropped %s on gap %d centred %s" % [p["ok"], pieces.size(), open, str(dropped), on_gap,
		centred])
	var rejected: bool = false
	for r: Dictionary in p["rejected"]:
		rejected = rejected or (int(r["line"]) == int(target["line"]) and String(r["reason"]) == "ring")
	var gated: bool = false
	for gt: Dictionary in p["gates"]:
		gated = gated or GuildPaths.gate_point(origin, gt).distance_to(e) <= GuildPaths.JOIN_PX + EDGE_EPS
	var unjoined: int = 0
	for lk: Dictionary in p["links"]:
		if not GuildPaths._joined(pieces, _ends(lk)[1]):
			unjoined += 1
	TestFixtures.check(res, "an exit ending in a ring gap is rejected with reason ring and gets no gate",
		rejected and not gated and unjoined == 0, "end %s rejected %s gated %s unjoined %d %s"
		% [str(e), rejected, gated, unjoined, str(p["rejected"])])


#Every other block raised GAP_RISE levels fails the whole ring: no piece is laid, every exit is rejected with reason
#ring and the plan fails with reason ring.
static func _case_ring_all_gaps(res: Dictionary) -> void:
	var grid: Dictionary = _site_grid()
	var b0: Vector2i = MapSpace.img_to_block(GuildPaths.ring_line(grid["origin"] as Vector2i)[0])
	var hi: int = posmod(b0.x + b0.y, 2)
	var p: Dictionary = _raised_plan(grid, func(b: Vector2i) -> int:
		return GAP_RISE if posmod(b.x + b.y, 2) == hi else 0)
	var reasons: Dictionary = {}
	for r: Dictionary in p["rejected"]:
		reasons[String(r["reason"])] = true
	TestFixtures.check(res, "with every exit end in a ring gap the plan fails with reason ring",
		not bool(p["ok"]) and String(p["reason"]) == "ring" and (p["links"] as Array).is_empty()
		and (p["gates"] as Array).is_empty() and reasons.keys() == ["ring"],
		"ok %s reason %s rejected %d reasons %s" % [p["ok"], p["reason"], (p["rejected"] as Array).size(),
		str(reasons.keys())])


#With the rail branch the ring is one open piece whose two ends flank the rail gate on its side, each at the track
#edge: the next ring sample past either end lies on rail.
static func _case_ring_gate(res: Dictionary) -> void:
	var origin: Vector2i = GuildHallState.origin()
	var rail: Dictionary = GuildPaths.rail_gate(origin, GuildHallState.link().get("pts", []) as Array)
	var ring: Array = GuildHallState.paths()["ring"]
	var grid: Dictionary = _site_grid()
	grid["spur"] = GuildPaths._spur_cells(GuildHallState.link().get("pts", []) as Array, int(grid["w"]))
	var ok: bool = not rail.is_empty() and ring.size() == 1
	var info: PackedStringArray = PackedStringArray()
	if ok:
		var gate: Vector2 = GuildPaths.gate_point(origin, rail)
		var e: Array[Vector2] = _ends(ring[0])
		var side: int = GuildKitCommon.FENCE_SIDES.find(String(rail["side"]))
		ok = (e[0] - gate).dot(e[1] - gate) < 0.0
		for p: Vector2 in e:
			var past: Vector2i = MapSpace.img_to_block(p + (gate - p).normalized())
			var on_rail: bool = GuildPaths._rail(grid, past.y * int(grid["w"]) + past.x)
			ok = ok and on_rail and GuildPaths.side_of(GuildPaths.ring_rect(origin), p) == side \
				and p.distance_to(gate) < GuildPaths.MIN_SEP_PX
			info.append("%s %.1f rail %s" % [str(p), p.distance_to(gate), on_rail])
	TestFixtures.check(res, "the ring opens only at the rail gate and both its ends meet the track edge there", ok,
		"pieces %d rail %s %s" % [ring.size(), str(rail), ", ".join(info)])


#Trail colour group of a palette index, -1 for an index off the trail slots.
static func _group_of(slots: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in slots:
		var parts: PackedStringArray = String(key).split(":")
		if parts.size() == 3 and parts[0] == "trail" and parts[1].is_valid_int():
			out[int(slots[key])] = int(parts[1])
	return out


static func _top(counts: Dictionary) -> int:
	var best: int = -1
	for g: int in counts:
		if best < 0 or int(counts[g]) > int(counts[best]):
			best = g
	return best


#Near each exit join the painted path cells take the colour group of the baked trail cells round them.
static func _case_colour(res: Dictionary) -> void:
	MapTerrainPatch.apply_state()
	var group: Dictionary = _group_of(MapTrailPatch._slot_table())
	var base_trail: Image = MapData.baked_image(&"trail_mask")
	var base_cells: Image = MapData.cell_color()
	var compared: int = 0
	var bad: PackedStringArray = PackedStringArray()
	for lk: Dictionary in GuildPaths.links():
		var join: Vector2i = MapSpace.img_to_block(_ends(lk)[0])
		var baked: Dictionary = {}
		for dy: int in range(-COLOUR_R, COLOUR_R + 1):
			for dx: int in range(-COLOUR_R, COLOUR_R + 1):
				var b: Vector2i = join + Vector2i(dx, dy)
				if base_trail.get_pixel(b.x, b.y).r8 != RoutePaint.NONE and group.has(base_cells.get_pixel(b.x, b.y).r8):
					var g: int = group[base_cells.get_pixel(b.x, b.y).r8]
					baked[g] = int(baked.get(g, 0)) + 1
		var laid: Dictionary = {}
		var cells: Array = lk["cells"]
		for k: int in range(0, cells.size(), 3):
			var b: Vector2i = Vector2i(int(cells[k]), int(cells[k + 1]))
			if (b - join).abs().x <= COLOUR_R and (b - join).abs().y <= COLOUR_R and group.has(MapTrailPatch.cell_at(b)) \
					and base_trail.get_pixel(b.x, b.y).r8 == RoutePaint.NONE:
				var g: int = group[MapTrailPatch.cell_at(b)]
				laid[g] = int(laid.get(g, 0)) + 1
		if baked.is_empty() or laid.is_empty():
			continue
		compared += 1
		if _top(baked) != _top(laid):
			bad.append("line %d baked %s laid %s" % [int(lk["line"]), str(baked), str(laid)])
	TestFixtures.check(res, "path cells near each join take the colour group of the baked trail they meet",
		compared > 0 and bad.is_empty(), "compared %d %s" % [compared, ", ".join(bad)])


static func _case_rail(res: Dictionary, where: String = "") -> void:
	var rail_img: Image = MapData.baked_image(&"rail_mask")
	var rail: PackedByteArray = rail_img.get_data()
	var w: int = rail_img.get_width()
	var spur: Dictionary = GuildPaths._spur_cells(GuildHallState.link().get("pts", []) as Array, w)
	var on_rail: Callable = func(b: Vector2i) -> bool:
		var j: int = b.y * w + b.x
		return rail[j] == GuildPaths.RAIL_HARD or spur.has(j)
	var bad: PackedStringArray = PackedStringArray()
	var runs: int = 0
	for lk: Dictionary in GuildPaths.laid():
		var cells: Array = lk["cells"]
		for k: int in range(0, cells.size(), 3):
			if on_rail.call(Vector2i(int(cells[k]), int(cells[k + 1]))):
				bad.append("paint on track %d,%d" % [int(cells[k]), int(cells[k + 1])])
		var pts: Array = lk["pts"]
		var run: int = 0
		for k: int in range(0, pts.size() + 2, 2):
			var hit: bool = k < pts.size() and on_rail.call(MapSpace.img_to_block(Vector2(float(pts[k]), float(pts[k + 1]))))
			if hit:
				run += 1
				continue
			if run > 0:
				runs += 1
				if run > GuildPaths.CROSS_PX or not _has_crossing(lk["crossings"] as Array, pts, k / 2 - run, k / 2 - 1):
					bad.append("line %d run %d at %d" % [int(lk.get("line", -1)), run, k / 2 - run])
			run = 0
	TestFixtures.check(res, "no path runs on rail; every track it meets is a recorded crossing" + where, bad.is_empty(),
		"runs %d %s" % [runs, ", ".join(bad)])


static func _has_crossing(crossings: Array, pts: Array, i0: int, i1: int) -> bool:
	for c: Variant in crossings:
		var cp: Vector2 = Vector2(float((c as Array)[0]), float((c as Array)[1]))
		for i: int in range(i0, i1 + 1):
			if cp.distance_to(Vector2(float(pts[i * 2]), float(pts[i * 2 + 1]))) < 0.01:
				return true
	return false


static func _case_round_trip(res: Dictionary) -> void:
	var before: Dictionary = GuildHallState.paths().duplicate(true)
	var saved: Dictionary = GuildHallState.to_dict()
	GuildHallState.clear()
	GuildHallState.from_dict(saved)
	var same: bool = GuildHallState.paths() == before and GuildPaths.is_built()
	var parsed: Variant = JSON.parse_string(JSON.stringify(saved))
	GuildHallState.clear()
	GuildHallState.from_dict(parsed as Dictionary)
	var laid: Array = GuildPaths.laid()
	var was: Array = GuildPaths.pieces(before)
	var json_ok: bool = GuildPaths.is_built() and laid.size() == was.size() \
		and (GuildHallState.paths()["gates"] as Array).size() == (before["gates"] as Array).size()
	for i: int in laid.size():
		var a: Array = was[i]["pts"]
		var b: Array = laid[i]["pts"]
		json_ok = json_ok and a.size() == b.size() and is_equal_approx(float(a[-1]), float(b[-1])) \
			and (laid[i]["cells"] as Array).size() == (was[i]["cells"] as Array).size()
	TestFixtures.check(res, "paths survive to_dict/from_dict and a JSON save", same and json_ok,
		"same %s json %s" % [same, json_ok])


static func _sites(near: Vector2i, nation: int) -> Array[Vector2i]:
	var origins: Array[Vector2i] = [near]
	for a: Dictionary in GuildSites.areas(nation):
		origins.append_array(a["origins"])
	origins.sort_custom(func(x: Vector2i, y: Vector2i) -> bool:
		return x.distance_squared_to(near) < y.distance_squared_to(near))
	return origins.slice(0, FIXTURE_SITES)


static func _site_of(origin: Vector2i, nation: int) -> Dictionary:
	var mid: Vector2 = Vector2(origin) + Vector2(MapTerrainPatch.RESERVE_PX) * 0.5
	var lv: int = MapData.level_at_img(mid)
	return {"origin": origin, "img": mid, "lo": lv, "hi": lv, "nation": nation}


#Line index and distance of the road or trail point nearest p.
static func _nearest_line(p: Vector2) -> Vector2:
	var best: Vector2 = Vector2(-1.0, INF)
	GuildPaths.candidates(Vector2i.ZERO)
	for li: int in GuildPaths._lines.size():
		var pts: Array = (GuildPaths._lines[li] as Dictionary)["pts"]
		for k: int in range(0, pts.size() - 1, 2):
			var d: float = p.distance_to(Vector2(float(pts[k]), float(pts[k + 1])))
			if d < best.y:
				best = Vector2(float(li), d)
	return best


#Every planned exit at fixture sites in three nations starts on a road or trail point and ends on the ring; bridged
#spans stay within BRIDGE_MAX_PX.
static func _case_fixtures(res: Dictionary) -> void:
	var planned: int = 0
	var bad: PackedStringArray = PackedStringArray()
	for short_name: String in FIXTURES:
		var nation: int = GuildSites.nation_id(short_name)
		for origin: Vector2i in _sites(FIXTURES[short_name], nation):
			var p: Dictionary = GuildPaths.plan(_site_of(origin, nation))
			if not bool(p["ok"]):
				continue
			planned += 1
			var ring: Rect2 = GuildPaths.ring_rect(origin)
			if (p["ring"] as Array).is_empty():
				bad.append("%s %s no ring" % [short_name, str(origin)])
			for lk: Dictionary in p["links"]:
				var e: Array[Vector2] = _ends(lk)
				var near: Vector2 = _nearest_line(e[0])
				if int(near.x) != int(lk["line"]) and near.y > JOIN_EPS:
					bad.append("%s %s start %.1f px from a line" % [short_name, str(origin), near.y])
				if not ring.grow(EDGE_EPS).has_point(e[1]) or ring.grow(-EDGE_EPS).has_point(e[1]):
					bad.append("%s %s end off the ring" % [short_name, str(origin)])
			for lk: Dictionary in GuildPaths.pieces(_built(p)):
				for br: Dictionary in lk.get("bridges", []) as Array:
					if float(br["len"]) > GuildPaths.BRIDGE_MAX_PX + 2:
						bad.append("%s %s span %.0f" % [short_name, str(origin), float(br["len"])])
	TestFixtures.check(res, "fixture sites in Kathaya, Suorr and Aerdis plan a ring and exits that join a road or trail",
		planned > 0 and bad.is_empty(), "planned %d %s" % [planned, ", ".join(bad)])


static func _built(p: Dictionary) -> Dictionary:
	var out: Dictionary = p.duplicate()
	out["built"] = true
	return out


#A fixture site whose plan holds a footbridge: deck level within the limits of both banks, the mesh builds and the rail and
#grade checks hold on the built paths.
static func _case_bridge_fixture(res: Dictionary) -> void:
	var found: Dictionary = {}
	for short_name: String in FIXTURES:
		var nation: int = GuildSites.nation_id(short_name)
		for origin: Vector2i in _sites(FIXTURES[short_name], nation):
			var site: Dictionary = _site_of(origin, nation)
			var p: Dictionary = GuildPaths.plan(site)
			if not bool(p["ok"]):
				continue
			for lk: Dictionary in GuildPaths.pieces(_built(p)):
				if not (lk.get("bridges", []) as Array).is_empty() and found.is_empty():
					found = site
	if found.is_empty():
		_case_bridge_synthetic(res)
		return
	GuildHallState.clear()
	GuildHallState.place(found)
	var built: bool = GuildPaths.build()
	var recs: Array = GuildFootbridge.records(GuildPaths.laid())
	var meshes: Array[ArrayMesh] = GuildFootbridge.chunk_meshes(recs)
	var bad: PackedStringArray = _deck_faults(recs)
	TestFixtures.check(res, "a bridged path has span records within the deck limits and builds a bridge mesh",
		built and not recs.is_empty() and not meshes.is_empty() and bad.is_empty(),
		"recs %d meshes %d %s" % [recs.size(), meshes.size(), ", ".join(bad)])
	_case_rail(res, " (bridged site)")


#A fixture exit routed again with a river band laid across its middle must cross it on a footbridge whose deck sits
#within the bank limits and whose mesh builds.
static func _case_bridge_synthetic(res: Dictionary) -> void:
	var recs: Array = []
	var tried: int = 0
	for short_name: String in FIXTURES:
		var nation: int = GuildSites.nation_id(short_name)
		for origin: Vector2i in _sites(FIXTURES[short_name], nation):
			if not recs.is_empty():
				break
			var site: Dictionary = _site_of(origin, nation)
			var p: Dictionary = GuildPaths.plan(site)
			if not bool(p["ok"]):
				continue
			for lk: Dictionary in p["links"]:
				var pts: Array = lk["pts"]
				if pts.size() < 2 * SYNTH_MIN_PTS:
					continue
				tried += 1
				var e: Array[Vector2] = _ends(lk)
				var r: Dictionary = GuildPaths._route(_banded_grid(site, pts), e[0], e[1])
				if bool(r.get("ok", false)) and not (r["bridges"] as Array).is_empty():
					recs = r["bridges"]
					break
	var meshes: Array[ArrayMesh] = GuildFootbridge.chunk_meshes(recs)
	var bad: PackedStringArray = _deck_faults(recs)
	TestFixtures.check(res, "a path across a laid river band bridges it within the deck limits and builds a bridge mesh",
		not recs.is_empty() and not meshes.is_empty() and bad.is_empty(),
		"tried %d recs %d meshes %d %s" % [tried, recs.size(), meshes.size(), ", ".join(bad)])


#Plan grid for site with river blocks in a band SYNTH_BAND_PX wide across the middle sample of the flat path pts.
static func _banded_grid(site: Dictionary, pts: Array) -> Dictionary:
	var s: Dictionary = GuildRailLink._site(site)
	var grid: Dictionary = GuildPaths._grid()
	grid["origin"] = s["origin"]
	grid["g"] = maxi(MapTerrainPatch.MIN_LEVEL, (int(s["lo"]) + int(s["hi"]) + 1) >> 1)
	grid["spur"] = {}
	var n: int = pts.size() >> 1
	var m: int = n >> 1
	var mid: Vector2 = Vector2(float(pts[2 * m]), float(pts[2 * m + 1]))
	var ahead: Vector2 = Vector2(float(pts[2 * m + 2]), float(pts[2 * m + 3]))
	var behind: Vector2 = Vector2(float(pts[2 * m - 2]), float(pts[2 * m - 1]))
	var dir: Vector2 = (ahead - behind).normalized()
	var w: int = grid["w"]
	var h: int = grid["h"]
	var river: PackedByteArray = (grid[&"river_mask"] as PackedByteArray).duplicate()
	var c: Vector2i = MapSpace.img_to_block(mid)
	var first: Vector2 = Vector2(float(pts[0]), float(pts[1]))
	var last: Vector2 = Vector2(float(pts[pts.size() - 2]), float(pts[pts.size() - 1]))
	var reach: int = ceili(first.distance_to(last) / float(MapConst.BLOCK_PX)) + GuildPaths.WINDOW_BLOCKS + 1
	for by: int in range(maxi(0, c.y - reach), mini(h, c.y + reach)):
		for bx: int in range(maxi(0, c.x - reach), mini(w, c.x + reach)):
			var q: Vector2 = Vector2(Vector2i(bx, by) * MapConst.BLOCK_PX) + Vector2.ONE
			if absf((q - mid).dot(dir)) <= SYNTH_BAND_PX * 0.5:
				river[by * w + bx] = 255
	grid[&"river_mask"] = river
	return grid


#Deck faults of span records: a deck further from a bank level than one step plus the deepest cut.
static func _deck_faults(recs: Array) -> PackedStringArray:
	var level: PackedByteArray = MapData.block_level().get_data()
	var w: int = MapData.block_level().get_width()
	var h: int = MapData.block_level().get_height()
	var bad: PackedStringArray = PackedStringArray()
	for r: Dictionary in recs:
		for end: String in ["a", "b"]:
			var q: Array = r[end]
			var bank: int = int(level[BridgeFit.cell(float(q[0]), float(q[1]), w, h)]) & 127
			if absi(int(r["walk_level"]) - bank) > GuildPaths.MAX_STEP + GuildPaths.RING_CUT_MAX:
				bad.append("deck %d bank %d" % [int(r["walk_level"]), bank])
	return bad
