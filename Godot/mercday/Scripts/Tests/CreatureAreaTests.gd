class_name CreatureAreaTests

#Covers creature area effects: Target area tokens, Size bands, cone rings, cell blocks and the cover filter.
#Run: godot --headless --path . -- --creature-area-tests

const SUITE: String = "CREATURE_AREA"
const LEVEL: int = 5
const TALL: float = 10.0
const SLASH: String = "enemy:1|seen|reach:weapon|area:rect:1x2:size:5:9|area:cube:2:size:10"
const TAIL_WHIP: String = "enemy:1|seen|reach:weapon|area:rect:1x2:size:0:4|area:cone:3:size:5:9|area:cone:4:size:10|area_from:self"
const DIVE_BOMB: String = "point|seen|area:square:2:size:5:9|area:square:3:size:10"
const BREATH_ELEMENTAL: String = "point|seen|area:cone:3:size:0:4|area:cone:5:size:5:9|area:cone:9:size:10:14|area:cone:10:size:15|area_from:self"
const BREATH_ESOTERIC: String = "point|seen|area:cone:2:size:0:4|area:cone:4:size:5:9|area:cone:6:size:10:14|area:cone:9:size:15|area_from:self"
#The Slash bands with a fixed reach of 1 Pace, so block reach does not hang on the actor's weapon.
const SLASH_REACH_1: String = "enemy:1|seen|reach:1|area:rect:1x2:size:5:9|area:cube:2:size:10"
const CONE_4: String = "point|area:cone:4|area_from:self"
const SINGLE: String = "enemy:1|seen|reach:weapon"
const FAR: Vector2i = Vector2i(22, 22)


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	TestFixtures.check(res, "flag is registered with its file",
		HarnessEntry.suite_registered("--creature-area-tests", "res://Scripts/Tests/CreatureAreaTests.gd"), "--creature-area-tests")
	_case_parse(res)
	_case_parse_errors(res)
	_case_writer(res)
	_case_pace_ring(res)
	_case_bands(res)
	_case_cone_rings(res)
	_case_cone_sides(res)
	_case_wide_cone(res)
	_case_flyer_cone(res)
	_case_placements(res)
	_case_block_reach(res)
	_case_best_block(res)
	_case_block_height(res)
	_case_row_bands(res)
	_case_sheet_shapes(res)
	_case_roar_reach(res)
	_case_sphere_corners(res)
	_case_sphere_height(res)
	_case_roar_diagonal(res)
	_case_burst_raised_corner(res)
	_case_large_body_payoff(res)
	_case_resolve_aim(res)
	_case_area_active(res)
	_case_snapshot_keys(res)
	_case_cover_cone(res)
	_case_cover_sphere(res)
	_case_cover_door(res)
	_case_cover_windows(res)
	_case_cover_wide(res)
	_case_cover_partial(res)
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, SUITE)


#A monster actor of this Size facing a set of mercs on an open field; extra monsters are its allies.
static func _field(size: int, merc_count: int, ally_count: int = 0) -> Dictionary:
	var actor: Monster = TestFixtures.monster("Area Actor", LEVEL)
	actor.stats["size"] = size
	var monsters: Array[Monster] = [actor]
	for i: int in range(ally_count):
		monsters.append(TestFixtures.monster("Area Ally %d" % i, LEVEL))
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(merc_count, LEVEL)
	var state: BattleState = BattleState.create(mercs, monsters, TestFixtures.exterior_field())
	var spot: int = 0
	for b: Battler in monsters + mercs:
		TestFixtures.place(state, b, FAR - Vector2i(spot * 2, 0))
		spot += 1
	return {"state": state, "actor": actor, "mercs": mercs, "allies": monsters.slice(1)}


static func _wall(f: BattlefieldArea, cells: Array[Vector2i], kind: String = "wall", height: float = TALL) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Vector2i in cells:
		out.append(TestFixtures.put(f, Vector3i(c.x, c.y, 0), {"cell_type": kind, "height": height, "size": int(height)}))
	f.los_version += 1
	return out


static func _parse(cell: String) -> Dictionary:
	return ActionTokens.parse_target(cell)


static func _case_parse(res: Dictionary) -> void:
	var t: Dictionary = _parse("point|area:sphere:4")
	var area: Dictionary = t["area"]
	TestFixtures.check(res, "area:sphere:4 keeps the area entry with its diameter",
		String(area.get("shape", "")) == "sphere" and is_equal_approx(float(area.get("diameter", 0.0)), 4.0)
		and (t["errors"] as Array).is_empty(), str(t))
	TestFixtures.check(res, "area:sphere:4 stores one areas entry", (t["areas"] as Array).size() == 1, str(t["areas"]))
	TestFixtures.check(res, "area_through is false by default", not bool(t["area_through"]))
	var shapes: Dictionary = {
		"point|area:cone:3|area_from:self": ["cone", {"length": 3}],
		"enemy:1|area:rect:1x2": ["rect", {"a": 1, "b": 2}],
		"point|area:square:2": ["square", {"side": 2}],
		"point|area:cube:3": ["cube", {"side": 3}],
	}
	for cell: String in shapes:
		var p: Dictionary = _parse(cell)
		var entry: Dictionary = p["area"]
		var want: Dictionary = shapes[cell][1]
		var dims_ok: bool = (p["errors"] as Array).is_empty()
		for key: String in want:
			dims_ok = dims_ok and int(entry.get(key, -1)) == int(want[key])
		TestFixtures.check(res, "%s stores its shape" % cell, String(entry.get("shape", "")) == shapes[cell][0], str(p))
		TestFixtures.check(res, "%s stores its dims" % cell, dims_ok, str(entry))
	var open: Dictionary = (_parse("point|area:square:3:size:10")["areas"] as Array)[0]
	TestFixtures.check(res, "a band with no upper end stores hi -1",
		String(open["stat"]) == "size" and int(open["lo"]) == 10 and int(open["hi"]) == -1, str(open))
	var closed: Dictionary = (_parse("point|area:square:2:size:5:9")["areas"] as Array)[0]
	TestFixtures.check(res, "a closed band stores lo and hi", int(closed["lo"]) == 5 and int(closed["hi"]) == 9, str(closed))
	var lv: Dictionary = _parse("point|area:square:2:level:1:4|area:square:3:level:5")
	TestFixtures.check(res, "a level band parses clean", (lv["errors"] as Array).is_empty()
		and String((lv["areas"] as Array)[1]["stat"]) == "level", str(lv["errors"]))
	TestFixtures.check(res, "banded entries leave the plain area entry empty", (lv["area"] as Dictionary).is_empty())
	var through: Dictionary = _parse("point|area:sphere:4|area_through:yes")
	TestFixtures.check(res, "area_through:yes sets the flag", bool(through["area_through"])
		and (through["errors"] as Array).is_empty(), str(through))


static func _case_parse_errors(res: Dictionary) -> void:
	var cases: Dictionary = {
		"point|area:hex:3": "unknown Target area shape 'hex'",
		"point|area:square:2:size:5:9|area:square:3:size:9": "Target area bands overlap",
		"point|area:square:2|area:square:3:size:10": "Target mixes banded and unbanded areas",
		"point|area:cone:3": "Target cone needs area_from:self",
		"point|area:rect:1y2": "unreadable Target token 'area:rect:1y2'",
		"point|area_through:yes": "Target area_through needs an area",
	}
	for cell: String in cases:
		var errors: Array = _parse(cell)["errors"]
		TestFixtures.check(res, "refused: " + cell, errors.has(cases[cell]), str(errors))


static func _case_writer(res: Dictionary) -> void:
	for cell: String in [SLASH, TAIL_WHIP, DIVE_BOMB, BREATH_ELEMENTAL, BREATH_ESOTERIC]:
		var p: Dictionary = _parse(cell)
		var back: String = ActionTokenWriter.target_cell(p)
		TestFixtures.check(res, "row string writes back byte-identical: " + cell.get_slice("|", 0) + " " + str(cell.length()),
			(p["errors"] as Array).is_empty() and back == cell, back)
	var through: String = "point|area:sphere:4|area_through:yes"
	TestFixtures.check(res, "area_through:yes writes back", ActionTokenWriter.target_cell(_parse(through)) == through)


#range:pace:<n> reaches n times the actor's Pace stat.
static func _case_pace_ring(res: Dictionary) -> void:
	var cell: String = "enemy:1|seen|range:pace:2"
	var p: Dictionary = _parse(cell)
	TestFixtures.check(res, "range:pace:2 stores the ring and no plain range",
		int(p["range_pace"]) == 2 and int(p["range"]) == -1 and (p["errors"] as Array).is_empty(), str(p))
	TestFixtures.check(res, "range:pace:2 writes back", ActionTokenWriter.target_cell(p) == cell,
		ActionTokenWriter.target_cell(p))
	var bad: Array = _parse("enemy:1|range:pace:0")["errors"]
	TestFixtures.check(res, "range:pace:0 is refused", not bad.is_empty())
	var f: Dictionary = _field(3, 1)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	actor.stats["pace"] = 3
	TestFixtures.check(res, "a Pace ring of 2 at Pace 3 reaches 6", TargetSpec.limit_of(actor, p) == 6,
		str(TargetSpec.limit_of(actor, p)))
	TestFixtures.check(res, "a Pace ring row is a ranged attack", TargetSpec.attack_kind(p) == "ranged")
	TestFixtures.place(state, actor, Vector2i(4, 4))
	TestFixtures.place(state, merc, Vector2i(10, 4))
	var inside: bool = TargetSpec.can_target(actor, merc, p, state)
	TestFixtures.place(state, merc, Vector2i(11, 4))
	TestFixtures.check(res, "a creature 6 Paces off is in the ring, 7 is out",
		inside and not TargetSpec.can_target(actor, merc, p, state))


static func _case_bands(res: Dictionary) -> void:
	var melee: Array = [[0, 0], [4, 0], [5, 1], [9, 1], [10, 2]]
	for pair: Array in melee:
		TestFixtures.check(res, "MELEE_BANDS index at %d" % pair[0],
			AreaShape.band_index(pair[0], AreaShape.MELEE_BANDS) == pair[1])
	TestFixtures.check(res, "BREATH_BANDS index at 14 is 2", AreaShape.band_index(14, AreaShape.BREATH_BANDS) == 2)
	TestFixtures.check(res, "BREATH_BANDS index at 15 is 3", AreaShape.band_index(15, AreaShape.BREATH_BANDS) == 3)
	var spec: Dictionary = _parse(SLASH)
	var actor: Monster = TestFixtures.monster("Band Actor", LEVEL)
	var want: Dictionary = {0: "", 4: "", 5: "rect", 9: "rect", 10: "cube"}
	for size: int in want:
		actor.stats["size"] = size
		TestFixtures.check(res, "Slash row at Size %d gives %s" % [size, want[size] if want[size] != "" else "no area"],
			String(AreaShape.active(actor, spec).get("shape", "")) == want[size], str(AreaShape.active(actor, spec)))


static func _ring_sizes(cells: Array[Dictionary], length: int) -> Array[int]:
	var out: Array[int] = []
	out.resize(length + 1)
	for e: Dictionary in cells:
		out[int(e["ring"])] += 1
	return out


static func _has_cell(cells: Array[Dictionary], cell: Vector2i) -> bool:
	return cells.any(func(e: Dictionary) -> bool: return e["cell"] == cell)


static func _case_cone_rings(res: Dictionary) -> void:
	var apex := Vector3(10, 10, 0)
	var axis: Array[Dictionary] = AreaShape.cone_cells(apex, Vector3(1, 0, 0), 4, 1)
	var diag: Array[Dictionary] = AreaShape.cone_cells(apex, Vector3(1, 1, 0), 4, 1)
	var sizes: Array[int] = _ring_sizes(axis, 4)
	TestFixtures.check(res, "cone ring d holds d cells", str(sizes) == str([0, 1, 2, 3, 4]), str(sizes))
	TestFixtures.check(res, "a cone of 4 holds 10 cells on an axis and on a diagonal aim",
		axis.size() == 10 and diag.size() == 10, "%d %d" % [axis.size(), diag.size()])
	TestFixtures.check(res, "the aim cell is inside on both aims",
		_has_cell(axis, Vector2i(13, 10)) and _has_cell(diag, Vector2i(12, 12)))
	var beyond: bool = axis.any(func(e: Dictionary) -> bool:
		var c: Vector2i = e["cell"]
		return maxi(absi(c.x - 10), absi(c.y - 10)) > 4)
	TestFixtures.check(res, "no cell lies beyond the cone length", not beyond)
	var behind: bool = axis.any(func(e: Dictionary) -> bool: return (e["cell"] as Vector2i).x <= 10)
	TestFixtures.check(res, "no cell lies at or behind the apex", not behind)
	var heights_ok: bool = axis.all(func(e: Dictionary) -> bool:
		return is_equal_approx(float(e["z_hi"]) - float(e["z_lo"]), float(e["ring"])))
	TestFixtures.check(res, "ring d is d Paces high", heights_ok)
	var plus: Array[Dictionary] = AreaShape.cone_cells(apex, Vector3(1, 0, 0), 2, 1)
	var minus: Array[Dictionary] = AreaShape.cone_cells(apex, Vector3(1, 0, 0), 2, -1)
	TestFixtures.check(res, "the extra cell of an even ring goes to the named side",
		_has_cell(plus, Vector2i(12, 11)) and _has_cell(minus, Vector2i(12, 9)) and not _has_cell(plus, Vector2i(12, 9)))
	TestFixtures.check(res, "cone cells repeat on a second call",
		str(AreaShape.cone_cells(apex, Vector3(1, 0, 0), 4, 1)) == str(axis))


#The even-ring cell goes to the side that holds more enemies; with nothing to tell them apart the fixed side wins.
static func _case_cone_sides(res: Dictionary) -> void:
	var f: Dictionary = _field(5, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	var spec: Dictionary = _parse("point|area:cone:2|area_from:self")
	TestFixtures.place(state, actor, Vector2i(5, 5))
	TestFixtures.place(state, mercs[0], Vector2i(7, 5))
	TestFixtures.place(state, mercs[1], Vector2i(7, 4))
	var best: Dictionary = TargetSpec.best_aim(actor, spec, state)
	TestFixtures.check(res, "the extra ring cell goes to the side that holds the second enemy",
		int(best.get("score", 0)) == 2 and (best["members"] as Array).has(mercs[1]), str(best.get("aim", {})))
	TestFixtures.place(state, mercs[1], FAR)
	var one: Dictionary = TargetSpec.best_aim(actor, spec, state)
	TestFixtures.check(res, "a tie between the sides takes the fixed side",
		int((one.get("aim", {}) as Dictionary).get("side", 0)) == 1, str(one.get("aim", {})))


static func _case_wide_cone(res: Dictionary) -> void:
	var f: Dictionary = _field(7, 1)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	TestFixtures.place(state, actor, Vector2i(10, 10))
	var body: Array[Vector2i] = BattleFootprint.cells(state, actor)
	var right: Vector2i = body[0]
	for c: Vector2i in body:
		if c.x > right.x or (c.x == right.x and c.y < right.y):
			right = c
	TestFixtures.place(state, merc, right + Vector2i(3, 0))
	var best: Dictionary = TargetSpec.best_aim(actor, _parse("point|area:cone:3|area_from:self"), state)
	TestFixtures.check(res, "a cone from a 2 by 2 body starts at the body cell nearest the aim",
		body.size() == 4 and not best.is_empty() and (best["members"] as Array).has(merc), "%s %s" % [str(body), str(best)])


#A flyer's cone slopes down to a ground target; a cone from the ground keeps its level rings.
static func _case_flyer_cone(res: Dictionary) -> void:
	var f: Dictionary = _field(5, 1)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	var spec: Dictionary = _parse("point|area:cone:5|area_from:self")
	merc.stats["size"] = 1
	TestFixtures.place(state, actor, Vector2i(5, 5))
	TestFixtures.place(state, merc, Vector2i(7, 5))
	for h: int in [2, 5]:
		state.heights[actor] = h
		var flat: Array[Dictionary] = AreaShape.cone_cells(TargetSpec.body_point(state, actor), Vector3(1, 0, 0), 5, 1)
		var best: Dictionary = TargetSpec.best_aim(actor, spec, state)
		TestFixtures.check(res, "a flyer at height %d catches a ground target in its cone" % h,
			not best.is_empty() and (best["members"] as Array).has(merc), str(best.get("score", 0)))
		TestFixtures.check(res, "a level cone from height %d misses the ground target" % h,
			not AreaShape.in_cone(state, merc, flat))
	state.heights[actor] = 0
	var ground: Dictionary = TargetSpec.best_aim(actor, spec, state)
	var aim: Dictionary = ground.get("aim", {})
	var level: Array[Dictionary] = AreaShape.cone_cells(TargetSpec.body_point(state, actor), Vector3(1, 0, 0), 5,
		int(aim.get("side", 1)))
	TestFixtures.check(res, "a ground cone keeps level rings",
		not ground.is_empty() and str(aim.get("cells", [])) == str(level), str(aim))


static func _case_placements(res: Dictionary) -> void:
	var rect: Dictionary = {"shape": "rect", "a": 1, "b": 2}
	var none: Array[Vector2i] = []
	TestFixtures.check(res, "a 1x2 block on one cell has 4 placements",
		AreaShape.placements(rect, Vector2i(5, 5), none).size() == 4)
	var avoid: Array[Vector2i] = [Vector2i(5, 4)]
	var kept: Array[Rect2i] = AreaShape.placements(rect, Vector2i(5, 5), avoid)
	TestFixtures.check(res, "a placement holding an actor cell is dropped",
		kept.size() == 3 and not kept.has(Rect2i(5, 4, 1, 2)), str(kept))
	TestFixtures.check(res, "a 2 by 2 square on one cell has 4 placements",
		AreaShape.placements({"shape": "square", "side": 2}, Vector2i(5, 5), none).size() == 4)
	TestFixtures.check(res, "an even block around a cell puts it upper-left of the centre",
		AreaShape.block_around(Vector2i(5, 5), 2) == Rect2i(5, 5, 2, 2)
		and AreaShape.block_around(Vector2i(5, 5), 3) == Rect2i(4, 4, 3, 3))


#Both cells of a 1x2 block must lie within the user's reach; with no such block that scores, only the picked creature is hit.
static func _case_block_reach(res: Dictionary) -> void:
	var f: Dictionary = _field(5, 2, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	var allies: Array = f["allies"]
	var spec: Dictionary = _parse(SLASH_REACH_1)
	TestFixtures.place(state, actor, Vector2i(5, 5))
	TestFixtures.place(state, mercs[0], Vector2i(6, 5))
	TestFixtures.place(state, mercs[1], Vector2i(7, 5))
	var hits: Array = TargetSpec.resolve(actor, spec, state, mercs[0])["hits"]
	TestFixtures.check(res, "a block whose second cell is out of reach is dropped",
		hits.has(mercs[0]) and not hits.has(mercs[1]), str(hits.size()))
	TestFixtures.place(state, mercs[1], Vector2i(6, 6))
	hits = TargetSpec.resolve(actor, spec, state, mercs[0])["hits"]
	TestFixtures.check(res, "a block with both cells in reach is kept", hits.has(mercs[0]) and hits.has(mercs[1]),
		str(hits.size()))
	TestFixtures.place(state, mercs[1], Vector2i(7, 5))
	TestFixtures.place(state, allies[0], Vector2i(6, 4))
	TestFixtures.place(state, allies[1], Vector2i(6, 6))
	hits = TargetSpec.resolve(actor, spec, state, mercs[0])["hits"]
	TestFixtures.check(res, "with no scoring block in reach the row hits the picked creature only",
		hits.size() == 1 and hits.has(mercs[0]), str(hits.size()))
	var small: Dictionary = _field(2, 2)
	var s_state: BattleState = small["state"]
	var s_mercs: Array = small["mercs"]
	TestFixtures.place(s_state, small["actor"], Vector2i(5, 5))
	TestFixtures.place(s_state, s_mercs[0], Vector2i(6, 5))
	TestFixtures.place(s_state, s_mercs[1], Vector2i(6, 4))
	var plain: Dictionary = TargetSpec.resolve(small["actor"], spec, s_state, s_mercs[0])
	TestFixtures.check(res, "a Size 2 actor on the Slash row hits the picked creature only",
		not bool(plain["has_area"]) and (plain["hits"] as Array).size() == 1 and (plain["hits"] as Array).has(s_mercs[0]),
		str((plain["hits"] as Array).size()))


static func _case_best_block(res: Dictionary) -> void:
	var f: Dictionary = _field(5, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	var spec: Dictionary = _parse(SLASH_REACH_1)
	TestFixtures.place(state, actor, Vector2i(5, 5))
	TestFixtures.place(state, mercs[0], Vector2i(6, 5))
	TestFixtures.place(state, mercs[1], Vector2i(6, 4))
	var hits: Array = TargetSpec.resolve(actor, spec, state, mercs[0])["hits"]
	TestFixtures.check(res, "the best block takes the neighbour holding an enemy", hits.has(mercs[0]) and hits.has(mercs[1]))
	TestFixtures.place(state, mercs[1], FAR)
	var a: Dictionary = TargetSpec.best_aim(actor, spec, state, mercs[0])
	var b: Dictionary = TargetSpec.best_aim(actor, spec, state, mercs[0])
	TestFixtures.check(res, "an even field gives the same block on two runs",
		not a.is_empty() and str(a["aim"].get("rect")) == str(b["aim"].get("rect")), str(a.get("aim", {})))


#A square is 1 Pace high, a cube as high as its side.
static func _case_block_height(res: Dictionary) -> void:
	var f: Dictionary = _field(10, 1)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var merc: MercenaryData = (f["mercs"] as Array)[0]
	TestFixtures.place(state, actor, Vector2i(2, 2))
	TestFixtures.place(state, merc, Vector2i(8, 8))
	state.heights[merc] = 1
	var aim: Dictionary = {"rect": Rect2i(8, 8, 2, 2), "cell": Vector3i(8, 8, 0)}
	var square: Array[Battler] = TargetSpec.area_members(actor, _parse("point|area:square:2"), state, Vector3(8, 8, 0), aim)
	var cube: Array[Battler] = TargetSpec.area_members(actor, _parse("point|area:cube:2"), state, Vector3(8, 8, 0), aim)
	TestFixtures.check(res, "a flyer 1 Pace above the surface is missed by a square", not square.has(merc))
	TestFixtures.check(res, "a flyer 1 Pace above the surface is hit by a cube", cube.has(merc))
	state.heights[merc] = 0
	square = TargetSpec.area_members(actor, _parse("point|area:square:2"), state, Vector3(8, 8, 0), aim)
	TestFixtures.check(res, "a creature standing in a square is hit", square.has(merc))


static func _case_row_bands(res: Dictionary) -> void:
	var actor: Monster = TestFixtures.monster("Row Actor", LEVEL)
	var whip: Dictionary = _parse(TAIL_WHIP)
	var want: Array = [[3, "rect", "a", 1], [6, "cone", "length", 3], [12, "cone", "length", 4]]
	for w: Array in want:
		actor.stats["size"] = w[0]
		var shape: Dictionary = AreaShape.active(actor, whip)
		TestFixtures.check(res, "Tail Whip at Size %d is %s" % [w[0], w[1]],
			String(shape.get("shape", "")) == w[1] and int(shape.get(w[2], 0)) == w[3], str(shape))
	var dive: Dictionary = _parse(DIVE_BOMB)
	for pair: Array in [[6, 2], [10, 3]]:
		actor.stats["size"] = pair[0]
		var shape: Dictionary = AreaShape.active(actor, dive)
		TestFixtures.check(res, "Dive Bomb at Size %d is a block of %d" % pair,
			String(shape.get("shape", "")) == "square" and int(shape.get("side", 0)) == pair[1], str(shape))
	var f: Dictionary = _field(4, 2)
	var state: BattleState = f["state"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, f["actor"], Vector2i(5, 5))
	TestFixtures.place(state, mercs[0], Vector2i(8, 5))
	TestFixtures.place(state, mercs[1], Vector2i(8, 6))
	var single: Dictionary = TargetSpec.resolve(f["actor"], dive, state)
	TestFixtures.check(res, "Dive Bomb at Size 4 hits a single target", (single["hits"] as Array).size() == 1,
		str((single["hits"] as Array).size()))
	var breath: Dictionary = _parse(BREATH_ELEMENTAL)
	actor.stats["size"] = 6
	TestFixtures.check(res, "limit_of on a breath row is the cone length of the actor's band",
		TargetSpec.limit_of(actor, breath) == 5, str(TargetSpec.limit_of(actor, breath)))


static func _payoff_of(row: EffectAction) -> AreaPayoffFacet:
	for facet: DecisionFacet in row.decision.facets:
		if facet is AreaPayoffFacet:
			return facet as AreaPayoffFacet
	return null


#The payoff of row for a creature of this Size with one merc at gap cells east of its body edge.
static func _edge_payoff(row: EffectAction, size: int, gap: int) -> float:
	var f: Dictionary = _field(size, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var anchor := Vector2i(10, 10)
	TestFixtures.place(state, actor, anchor)
	TestFixtures.place(state, (f["mercs"] as Array)[0], anchor + Vector2i(actor.footprint_paces() / 2 + gap, 0))
	return _payoff_of(row).evaluate(actor, {"state": state})


#A melee area row scores its area against an adjacent enemy at every Size and nothing against one out of reach.
static func _case_large_body_payoff(res: Dictionary) -> void:
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	var rows: Array[EffectAction] = []
	for key: String in ["Gnash", "Crush", "Pulverize", "Brute Force"]:
		var row: EffectAction = ActionSheet.action(key) as EffectAction
		if row != null and _payoff_of(row) != null:
			rows.append(row)
	ActionSheet.reset()
	TestFixtures.check(res, "the melee area rows load with an area payoff", rows.size() == 4, str(rows.size()))
	for row: EffectAction in rows:
		var big: float = _edge_payoff(row, 20, 1)
		TestFixtures.check(res, "%s at Size 20 scores an adjacent merc" % row.action_name, big > 0.0, str(big))
		var small: float = _edge_payoff(row, 4, 1)
		TestFixtures.check(res, "%s at Size 4 keeps its single target score" % row.action_name,
			is_equal_approx(small, 1.0), str(small))
		var out_of_reach: float = _edge_payoff(row, 20, 2)
		TestFixtures.check(res, "%s at Size 20 scores nothing for a merc out of reach" % row.action_name,
			is_equal_approx(out_of_reach, 0.0), str(out_of_reach))
	if rows.is_empty():
		return
	for size: int in [8, 12, 16, 24, 30]:
		var near: float = _edge_payoff(rows[0], size, 1)
		TestFixtures.check(res, "%s at Size %d scores an adjacent merc" % [rows[0].action_name, size], near > 0.0, str(near))
	for row: EffectAction in rows:
		_check_current_target(res, row)


#A Size 20 actor with its current target pushed far off and a second merc at near_gap cells east of its body edge.
static func _target_payoff(row: EffectAction, near_gap: int, target_near: bool) -> Dictionary:
	var f: Dictionary = _field(20, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	var anchor := Vector2i(10, 10)
	TestFixtures.place(state, actor, anchor)
	TestFixtures.place(state, mercs[0], Vector2i(1, 22))
	TestFixtures.place(state, mercs[1], anchor + Vector2i(actor.footprint_paces() / 2 + near_gap, 0))
	var target: Battler = mercs[1] if target_near else mercs[0]
	var payoff: AreaPayoffFacet = _payoff_of(row)
	return {"value": payoff.evaluate(actor, {"state": state, "current_target": target}),
		"aim": TargetSpec.best_aim(actor, payoff.spec(), state, target), "near": mercs[1]}


static func _check_current_target(res: Dictionary, row: EffectAction) -> void:
	var label: String = row.action_name
	var away: Dictionary = _target_payoff(row, 1, false)
	TestFixtures.check(res, "%s scores an adjacent merc when its current target is out of reach" % label,
		float(away["value"]) > 0.0 and (away["aim"].get("members", []) as Array).has(away["near"]), str(away["value"]))
	var held: Dictionary = _target_payoff(row, 1, true)
	TestFixtures.check(res, "%s keeps a current target in reach in its aim" % label,
		float(held["value"]) > 0.0 and (held["aim"].get("aim", {}) as Dictionary).get("keep") == held["near"]
		and (held["aim"].get("members", []) as Array).has(held["near"]), str(held["value"]))
	var none: Dictionary = _target_payoff(row, 6, false)
	TestFixtures.check(res, "%s scores nothing when no enemy is in reach" % label,
		is_equal_approx(float(none["value"]), 0.0) and (none["aim"] as Dictionary).is_empty(), str(none["value"]))


static func _case_resolve_aim(res: Dictionary) -> void:
	var f: Dictionary = _field(6, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, actor, Vector2i(5, 5))
	TestFixtures.place(state, mercs[0], Vector2i(8, 5))
	TestFixtures.place(state, mercs[1], Vector2i(9, 5))
	var out: Dictionary = TargetSpec.resolve(actor, _parse(CONE_4), state)
	TestFixtures.check(res, "resolve carries the aim of a cone", (out["aim"] as Dictionary).has("cells")
		and (out["hits"] as Array).size() == 2, str(out["aim"].keys()))
	var row := EffectAction.new()
	row.action_name = "Area Probe"
	row.target_spec = _parse(DIVE_BOMB)
	var dict: Dictionary = row.to_decision_dict(actor, {"state": state})
	TestFixtures.check(res, "the decision dict carries point and aim",
		dict.get("point") != null and (dict.get("aim", {}) as Dictionary).has("rect"), str(dict.get("point")))


#An effect row counts as an area row only when a band of its Target cell fits the actor's Size.
static func _case_area_active(res: Dictionary) -> void:
	var actor: Monster = TestFixtures.monster("Active Actor", LEVEL)
	var row := EffectAction.new()
	row.action_name = "Area Probe"
	row.target_spec = _parse(DIVE_BOMB)
	actor.stats["size"] = 6
	TestFixtures.check(res, "a Size 6 actor has an area on Dive Bomb", EffectExecutor.area_active(actor, row),
		str(AreaShape.active(actor, row.target_spec)))
	actor.stats["size"] = 4
	TestFixtures.check(res, "a Size 4 actor has no area on Dive Bomb", not EffectExecutor.area_active(actor, row),
		str(AreaShape.active(actor, row.target_spec)))
	row.target_spec = _parse(SINGLE)
	TestFixtures.check(res, "a single target row has no area", not EffectExecutor.area_active(actor, row),
		str(row.target_spec.get("areas")))


#The decision snapshot carries the airborne and alternate form keys a Require cell tests.
static func _case_snapshot_keys(res: Dictionary) -> void:
	var f: Dictionary = _field(6, 1)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var foes: Array[Battler] = []
	for m: MercenaryData in f["mercs"]:
		foes.append(m)
	actor.stats["fly"] = 0
	var ground: Dictionary = ActionDispatcher.build_decision_snapshot(actor, foes, [], state, {})
	actor.stats["fly"] = 6
	var flying: Dictionary = ActionDispatcher.build_decision_snapshot(actor, foes, [], state, {})
	TestFixtures.check(res, "snapshot airborne follows the fly stat",
		ground.get("airborne") == false and flying.get("airborne") == true, "%s %s" % [ground.get("airborne"), flying.get("airborne")])
	TestFixtures.check(res, "snapshot carries has_form_alt", flying.has("has_form_alt"), str(flying.keys()))
	for key: String in ["airborne", "has_form_alt"]:
		TestFixtures.check(res, "Require help lists %s" % key, ActionBuilderData.REQUIRE_KEYS.has(key), key)


#Three enemies in a cone; a wall hides one, a low wall hides none, area_through passes the wall.
static func _case_cover_cone(res: Dictionary) -> void:
	var f: Dictionary = _field(5, 3)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	var spec: Dictionary = _parse(CONE_4)
	TestFixtures.place(state, actor, Vector2i(5, 5))
	TestFixtures.place(state, mercs[0], Vector2i(9, 5))
	TestFixtures.place(state, mercs[1], Vector2i(8, 4))
	TestFixtures.place(state, mercs[2], Vector2i(8, 6))
	var hits: Array = TargetSpec.resolve(actor, spec, state)["hits"]
	TestFixtures.check(res, "cone on an open field holds all three enemies", hits.size() == 3, str(hits.size()))
	TestFixtures.check(res, "cone members are the three enemies",
		hits.has(mercs[0]) and hits.has(mercs[1]) and hits.has(mercs[2]))
	var field: BattlefieldArea = state.battlefield
	var low: Array[Dictionary] = _wall(field, [Vector2i(8, 5)] as Array[Vector2i], "obstacle", 1.0)
	TestFixtures.check(res, "a low wall leaves the enemy in sight", bool(LineOfSight.check(state, actor, mercs[0])["visible"]))
	hits = TargetSpec.resolve(actor, spec, state)["hits"]
	TestFixtures.check(res, "cone behind a low wall keeps the enemy", hits.has(mercs[0]))
	TestFixtures.detach(field, low[0])
	_wall(field, [Vector2i(8, 5)] as Array[Vector2i])
	TestFixtures.check(res, "a tall wall hides the enemy behind it", not bool(LineOfSight.check(state, actor, mercs[0])["visible"]))
	var aim: Dictionary = {"cells": AreaShape.cone_cells(TargetSpec.body_point(state, actor), Vector3(1, 0, 0), 4, 1)}
	hits = TargetSpec.area_members(actor, spec, state, TargetSpec.body_point(state, actor), aim)
	TestFixtures.check(res, "cone with a wall drops the enemy behind it", not hits.has(mercs[0]))
	TestFixtures.check(res, "cone with a wall keeps the others", hits.has(mercs[1]) and hits.has(mercs[2]), str(hits.size()))
	var through: Dictionary = _parse(CONE_4 + "|area_through:yes")
	hits = TargetSpec.area_members(actor, through, state, TargetSpec.body_point(state, actor), aim)
	TestFixtures.check(res, "area_through:yes keeps the enemy behind the wall", hits.has(mercs[0]))
	TestFixtures.check(res, "area_through:yes keeps every member", hits.size() == 3, str(hits.size()))


static func _case_cover_sphere(res: Dictionary) -> void:
	var f: Dictionary = _field(5, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, actor, Vector2i(12, 3))
	TestFixtures.place(state, mercs[0], Vector2i(12, 10))
	TestFixtures.place(state, mercs[1], Vector2i(8, 10))
	_wall(state.battlefield, [Vector2i(11, 8), Vector2i(11, 9), Vector2i(11, 10), Vector2i(11, 11), Vector2i(11, 12)] as Array[Vector2i])
	var spec: Dictionary = _parse("point|area:sphere:6")
	var hits: Array[Battler] = TargetSpec.area_members(actor, spec, state, Vector3(10, 10, 0), {"cell": Vector3i(10, 10, 0)})
	TestFixtures.check(res, "the actor sees the enemy past the wall", bool(LineOfSight.check(state, actor, mercs[0])["visible"]))
	TestFixtures.check(res, "a point sphere drops an enemy behind a wall from its centre",
		not hits.has(mercs[0]) and hits.has(mercs[1]), str(hits.size()))
	var bare: BattleState = BattleState.create(TestFixtures.generated_team(1, LEVEL), [actor] as Array[Monster], null)
	var list: Array[Battler] = [actor, mercs[0]]
	TestFixtures.check(res, "with no battlefield the filter returns the input list",
		AreaCover.filter(bare, actor, list, {"kind": "actor"}, false, false) == list)


#A melee cube keeps the picked creature; a neighbour behind a closed door drops until the door opens.
static func _case_cover_door(res: Dictionary) -> void:
	var f: Dictionary = _field(10, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	actor.stats["size"] = 5
	var spec: Dictionary = _parse("enemy:1|reach:2|area:cube:2")
	TestFixtures.place(state, actor, Vector2i(5, 5))
	TestFixtures.place(state, mercs[0], Vector2i(7, 5))
	TestFixtures.place(state, mercs[1], Vector2i(7, 6))
	var doors: Array[Dictionary] = []
	for c: Vector2i in [Vector2i(6, 5), Vector2i(6, 6)]:
		doors.append(TestFixtures.put(state.battlefield, Vector3i(c.x, c.y, 0),
			{"cell_type": "door", "height": TALL, "size": int(TALL), OpenCloseState.KEY: false}))
	state.battlefield.los_version += 1
	var hits: Array = TargetSpec.resolve(actor, spec, state, mercs[0])["hits"]
	TestFixtures.check(res, "a melee cube drops the neighbour behind a closed door", not hits.has(mercs[1]), str(hits.size()))
	TestFixtures.check(res, "the picked creature stays a member", hits.has(mercs[0]))
	for d: Dictionary in doors:
		OpenCloseState.set_open(d, true)
	state.battlefield.los_version += 1
	hits = TargetSpec.resolve(actor, spec, state, mercs[0])["hits"]
	TestFixtures.check(res, "with the door open the neighbour stays", hits.has(mercs[1]) and hits.has(mercs[0]))


static func _case_cover_windows(res: Dictionary) -> void:
	var f: Dictionary = _field(5, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	var field: BattlefieldArea = state.battlefield
	TestFixtures.place(state, actor, Vector2i(5, 5))
	TestFixtures.place(state, mercs[0], Vector2i(8, 5))
	TestFixtures.place(state, mercs[1], Vector2i(9, 5))
	var window: Dictionary = _wall(field, [Vector2i(7, 5)] as Array[Vector2i], "window")[0]
	var spec: Dictionary = _parse(CONE_4)
	var best: Dictionary = TargetSpec.best_aim(actor, spec, state)
	TestFixtures.check(res, "a planning call on a window line leaves the window whole",
		not bool(window.get("broken", false)) and not best.is_empty())
	var members: Array[Battler] = []
	members.assign(best.get("members", []))
	TestFixtures.check(res, "members behind an unbroken window stay in an attack area",
		members.has(mercs[0]) and members.has(mercs[1]), str(members.size()))
	var origin: Dictionary = {"kind": "actor"}
	var crossed: Array[Vector3i] = AreaCover.windows_crossed(state, actor, members, origin)
	TestFixtures.check(res, "two members behind one window list it once",
		crossed.size() == 1 and crossed[0] == Vector3i(7, 5, 0), str(crossed))
	TestFixtures.check(res, "a zone does not reach through an unbroken window",
		not AreaCover.reached(state, actor, mercs[0], origin, false, true))
	var version: int = field.los_version
	var broke: bool = field.break_window(Vector2i(7, 5), 0)
	TestFixtures.check(res, "the window breaks once", broke and not field.break_window(Vector2i(7, 5), 0))
	TestFixtures.check(res, "breaking the window raises los_version", field.los_version > version)
	TestFixtures.check(res, "a zone reaches through the broken window",
		AreaCover.reached(state, actor, mercs[0], origin, false, true))


#A 2 by 2 member with one body row hidden is still reached through the other.
static func _case_cover_wide(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, LEVEL)
	var big: Monster = TestFixtures.monster("Wide Member", LEVEL)
	big.stats["size"] = 7
	var state: BattleState = BattleState.create(mercs, [big] as Array[Monster], TestFixtures.exterior_field())
	TestFixtures.place(state, big, Vector2i(12, 10))
	var body: Array[Vector2i] = BattleFootprint.cells(state, big)
	var top: int = body[0].y
	var left: int = body[0].x
	for c: Vector2i in body:
		top = mini(top, c.y)
		left = mini(left, c.x)
	TestFixtures.place(state, mercs[0], Vector2i(left - 5, top))
	var wall: Array[Vector2i] = []
	for y: int in range(top - 3, top + 1):
		wall.append(Vector2i(left - 1, y))
	_wall(state.battlefield, wall)
	TestFixtures.check(res, "a wide member half hidden is reached",
		AreaCover.reached(state, mercs[0], big, {"kind": "actor"}, false, false), str(body))


#HP and excess HP the member loses to one area packet, every defence die failed.
static func _area_loss(actor: Monster, member: Battler, state: BattleState, damage: String) -> int:
	var row := EffectAction.new()
	row.action_name = "Area Probe"
	row.damage_packets = ActionTokens.parse_damage(damage)["packets"]
	member.current_hp = 40
	member.excess_hp = 0
	CheckSystem.forced_rolls.clear()
	TestFixtures.force_rolls(100, 200)
	EffectExecutor.apply_damage(actor, row, member, {}, true, state)
	CheckSystem.forced_rolls.clear()
	return 40 - (member.current_hp + member.excess_hp)


#A fence gives partial cover: a direct packet halves, a reducible one does not.
static func _case_cover_partial(res: Dictionary) -> void:
	var f: Dictionary = _field(1, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	var covered: Battler = mercs[0]
	TestFixtures.place(state, actor, Vector2i(5, 5))
	TestFixtures.place(state, covered, Vector2i(9, 5))
	TestFixtures.place(state, mercs[1], Vector2i(8, 8))
	var origin: Dictionary = {"kind": "actor"}
	var low: Array[Dictionary] = _wall(state.battlefield, [Vector2i(8, 5)] as Array[Vector2i], "fence", 1.3)
	TestFixtures.check(res, "a member behind a fence has partial cover",
		AreaCover.cover_of(state, actor, covered, origin, false) == "partial")
	TestFixtures.check(res, "a member in the open has no cover", AreaCover.cover_of(state, actor, mercs[1], origin, false) == "none")
	TestFixtures.check(res, "area_through ignores partial cover", AreaCover.cover_of(state, actor, covered, origin, true) == "none")
	var sonic_covered: int = _area_loss(actor, covered, state, "dmg:6:Sonic")
	var fire_covered: int = _area_loss(actor, covered, state, "dmg:6:Strike")
	TestFixtures.detach(state.battlefield, low[0])
	state.battlefield.los_version += 1
	var sonic_half: int = _area_loss(actor, covered, state, "dmg:3:Sonic")
	var fire_open: int = _area_loss(actor, covered, state, "dmg:6:Strike")
	TestFixtures.check(res, "a direct packet behind partial cover halves, rounded down",
		sonic_covered > 0 and sonic_covered == sonic_half, "covered=%d half=%d" % [sonic_covered, sonic_half])
	TestFixtures.check(res, "a reducible packet behind partial cover is not halved",
		fire_covered > 0 and fire_covered == fire_open, "covered=%d open=%d" % [fire_covered, fire_open])



#The Paces the Roar description states at Size 0, 12 and 16 match the sphere reach and who it catches from the body edge.
static func _case_roar_reach(res: Dictionary) -> void:
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	var roar: EffectAction = ActionSheet.action("Roar") as EffectAction
	var notes: String = String(ActionSheet.row("Roar").get("notes", ""))
	ActionSheet.reset()
	var stated: Array[int] = []
	var rx := RegEx.create_from_string("(\\d+) Paces")
	for m: RegExMatch in rx.search_all(notes):
		stated.append(int(m.get_string(1)))
	TestFixtures.check(res, "the Roar description states a reach in Paces for each Size band",
		roar != null and stated.size() == 3, notes)
	if roar == null or stated.size() != 3:
		return
	var sizes: Array[int] = [0, 12, 16]
	for i: int in range(sizes.size()):
		var f: Dictionary = _field(sizes[i], 2)
		var state: BattleState = f["state"]
		var actor: Monster = f["actor"]
		var mercs: Array = f["mercs"]
		TestFixtures.place(state, actor, Vector2i(10, 10))
		var edge: Vector2i = Vector2i(-1, -1)
		for c: Vector2i in BattleFootprint.cells(state, actor):
			if c.x > edge.x or (c.x == edge.x and c.y == 10):
				edge = c
		TestFixtures.place(state, mercs[0], edge + Vector2i(stated[i], 0))
		TestFixtures.place(state, mercs[1], edge + Vector2i(stated[i] + 1, 0))
		var reach: float = AreaShape.reach_of(AreaShape.active(actor, roar.target_spec))
		var hits: Array[Battler] = TargetSpec.area_members(actor, roar.target_spec, state, TargetSpec.body_point(state, actor))
		TestFixtures.check(res, "Roar at Size %d reaches the %d Paces its description states" % [sizes[i], stated[i]],
			is_equal_approx(reach, float(stated[i])) and hits.has(mercs[0]) and not hits.has(mercs[1]),
			"reach %.1f hits %d edge %s" % [reach, hits.size(), str(edge)])


static func _case_sheet_shapes(res: Dictionary) -> void:
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	var whip: EffectAction = ActionSheet.action("Tail Whip") as EffectAction
	var roar: EffectAction = ActionSheet.action("Roar") as EffectAction
	ActionSheet.reset()
	TestFixtures.check(res, "the Tail Whip and Roar rows load", whip != null and roar != null)
	if whip == null or roar == null:
		return
	var actor: Monster = TestFixtures.monster("Row Actor", LEVEL)
	for w: Array in [[3, "rect", "a", 1], [6, "cone", "length", 3], [12, "cone", "length", 4]]:
		actor.stats["size"] = w[0]
		var shape: Dictionary = AreaShape.active(actor, whip.target_spec)
		TestFixtures.check(res, "the sheet Tail Whip at Size %d is %s" % [w[0], w[1]],
			String(shape.get("shape", "")) == w[1] and int(shape.get(w[2], 0)) == w[3], str(shape))
	for pair: Array in [[1, 4.0], [11, 4.0], [12, 6.0], [15, 6.0], [16, 8.0], [20, 8.0]]:
		actor.stats["size"] = pair[0]
		var shape: Dictionary = AreaShape.active(actor, roar.target_spec)
		TestFixtures.check(res, "Roar at Size %d is a sphere %d across" % [pair[0], int(pair[1])],
			String(shape.get("shape", "")) == "sphere" and is_equal_approx(float(shape.get("diameter", 0.0)), pair[1]),
			str(shape))
	var f: Dictionary = _field(3, 2, 1)
	var state: BattleState = f["state"]
	var mercs: Array = f["mercs"]
	var ally: Monster = (f["allies"] as Array)[0]
	TestFixtures.place(state, f["actor"], Vector2i(8, 8))
	TestFixtures.place(state, mercs[0], Vector2i(9, 8))
	TestFixtures.place(state, mercs[1], Vector2i(12, 8))
	TestFixtures.place(state, ally, Vector2i(7, 8))
	var hits: Array[Battler] = TargetSpec.area_members(f["actor"], roar.target_spec, state, Vector3(8, 8, 0))
	TestFixtures.check(res, "Roar reaches a near enemy, not a far one or an ally",
		hits.has(mercs[0]) and not hits.has(mercs[1]) and not hits.has(ally), str(hits.size()))
	TestFixtures.check(res, "Roar inflicts Terrified with a Wile resist for 1 Round", roar.inflicts.size() == 1
		and String(roar.inflicts[0]["state"]) == "Terrified"
		and String(EffectExecutor.inflict_plan(roar.inflicts[0], 1)["resist"]).to_lower().contains("wile")
		and String(EffectExecutor.inflict_plan(roar.inflicts[0], 1)["duration"]).to_lower().contains("round"),
		str(roar.inflicts))
	var mark: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var calm: BattleState = BattleState.create([mark] as Array[MercenaryData], [f["actor"]] as Array[Monster],
		TestFixtures.exterior_field())
	TestFixtures.place(calm, f["actor"], Vector2i(8, 8))
	TestFixtures.place(calm, mark, Vector2i(9, 8))
	CheckSystem.forced_rolls.clear()
	TestFixtures.force_rolls(100, 200)
	EffectExecutor.apply_to(f["actor"], roar, mark, {"successes": 0, "weapon": 0}, true, true, calm)
	CheckSystem.forced_rolls.clear()
	TestFixtures.check(res, "a failed Wile resist leaves the enemy Terrified", ConstStates.has_state(mark, "Terrified"),
		str(mark.active_states.keys()))
	mark.active_states.clear()
	mark.stats["wile"] = 8
	TestFixtures.force_rolls(1, 200)
	EffectExecutor.apply_to(f["actor"], roar, mark, {"successes": 0, "weapon": 0}, true, true, calm)
	CheckSystem.forced_rolls.clear()
	TestFixtures.check(res, "a won Wile resist keeps the enemy free of Terror", not ConstStates.has_state(mark, "Terrified"))


#A radius 2 point sphere centred on (10,10) at the mercs' body height.
static func _sphere_hits(state: BattleState, actor: Monster, mercs: Array) -> Array[Battler]:
	var z: float = TargetSpec.body_point(state, mercs[0]).z
	return TargetSpec.area_members(actor, _parse("point|area:sphere:4"), state, Vector3(10, 10, z),
		{"cell": Vector3i(10, 10, 0)})


static func _case_sphere_corners(res: Dictionary) -> void:
	var f: Dictionary = _field(5, 2)
	var state: BattleState = f["state"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, mercs[0], Vector2i(12, 12))
	TestFixtures.place(state, mercs[1], Vector2i(13, 10))
	var hits: Array[Battler] = _sphere_hits(state, f["actor"], mercs)
	TestFixtures.check(res, "a radius 2 sphere holds the diagonal cell 2 Paces out on both axes", hits.has(mercs[0]),
		str(hits.size()))
	TestFixtures.check(res, "a radius 2 sphere leaves out the cell 3 Paces out on one axis", not hits.has(mercs[1]),
		str(hits.size()))


static func _case_sphere_height(res: Dictionary) -> void:
	var f: Dictionary = _field(5, 2)
	var state: BattleState = f["state"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, mercs[0], Vector2i(11, 10))
	TestFixtures.place(state, mercs[1], Vector2i(10, 10))
	var z: float = TargetSpec.body_point(state, mercs[0]).z
	state.heights[mercs[0]] = state.get_height(mercs[0]) + 2
	state.heights[mercs[1]] = state.get_height(mercs[1]) + 3
	var hits: Array[Battler] = TargetSpec.area_members(f["actor"], _parse("point|area:sphere:4"), state,
		Vector3(10, 10, z), {"cell": Vector3i(10, 10, 0)})
	TestFixtures.check(res, "a sphere holds a creature 1 Pace across and 2 Paces up within radius 2", hits.has(mercs[0]),
		str(state.heights.values()))
	TestFixtures.check(res, "a sphere leaves out a creature 3 Paces straight up from a radius 2 centre",
		not hits.has(mercs[1]), str(state.heights.values()))


static func _case_roar_diagonal(res: Dictionary) -> void:
	ActionSheet.load_sheet(ActionSheet.PATH, false)
	var roar: EffectAction = ActionSheet.action("Roar") as EffectAction
	ActionSheet.reset()
	if roar == null:
		TestFixtures.check(res, "the Roar row loads", false)
		return
	for tier: Array in [[0, 2], [12, 3], [16, 4]]:
		var f: Dictionary = _field(tier[0], 2)
		var state: BattleState = f["state"]
		var actor: Monster = f["actor"]
		var mercs: Array = f["mercs"]
		TestFixtures.place(state, actor, Vector2i(10, 10))
		var edge: Vector2i = Vector2i(-1, -1)
		for c: Vector2i in BattleFootprint.cells(state, actor):
			if c.x > edge.x or (c.x == edge.x and c.y > edge.y):
				edge = c
		var r: int = tier[1]
		TestFixtures.place(state, mercs[0], edge + Vector2i(r, r))
		TestFixtures.place(state, mercs[1], edge + Vector2i(r + 1, r))
		var hits: Array[Battler] = TargetSpec.area_members(actor, roar.target_spec, state, TargetSpec.body_point(state, actor))
		TestFixtures.check(res, "Roar at Size %d holds the enemy %d Paces out on both axes, not one a Pace beyond" % [tier[0], r],
			hits.has(mercs[0]) and not hits.has(mercs[1]), "hits %d edge %s" % [hits.size(), str(edge)])


static func _case_burst_raised_corner(res: Dictionary) -> void:
	var f: Dictionary = _field(3, 2)
	var state: BattleState = f["state"]
	var actor: Monster = f["actor"]
	var mercs: Array = f["mercs"]
	TestFixtures.place(state, actor, Vector2i(10, 10))
	TestFixtures.place(state, mercs[0], Vector2i(11, 11))
	TestFixtures.place(state, mercs[1], Vector2i(12, 10))
	state.heights[mercs[0]] = state.get_height(actor) + 1
	var hits: Array[Battler] = TraitRuntime.burst_members(actor, state, true)
	TestFixtures.check(res, "a death burst holds a corner neighbour one Pace higher, not a creature 2 Paces off",
		hits.has(mercs[0]) and not hits.has(mercs[1]), str(hits.size()))
