class_name FootprintTests

#Multi-cell creature bodies: cells, occupancy, fit, pathing, reach, sight, area hits, spawns and 1-pace parity.
#Run: godot --headless --path . -- --footprint-tests

const DIM: int = 24
const WALL_X: int = 8
const TALL: float = 40.0


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_cells(res)
	_case_occupancy(res)
	_case_fit(res)
	_case_fit_refusals(res)
	_case_doors(res)
	_case_path_around(res)
	_case_floors(res)
	_case_reach(res)
	_case_los(res)
	_case_area(res)
	_case_spawn(res)
	_case_spawn_zone(res)
	_case_spawn_low_lair(res)
	_case_spawn_full_lair(res)
	_case_spawn_narrow(res)
	_case_approach(res)
	_case_path_distance(res)
	_case_cave_in(res)
	_case_shove(res)
	_case_parity(res)
	MoverRouting.set_door_penalty(0)
	return TestFixtures.summarize(res, "FOOTPRINT")


static func _monster(size: int) -> Monster:
	var def := MonsterDef.new()
	def.kind = "Footprint Beast"
	def.display_name = "Beast"
	def.creature_types.append("Beast")
	def.stat_weights = {"cognition": 1, "dexterity": 1, "vigor": 2, "wile": 1}
	def.size = size
	def.level_max = 20
	def.movement = {"walk": true, "swim": false, "fly": false, "climb": false, "burrow": false}
	return MonsterGenerator.generate(def, 6)


static func _state(field: BattlefieldArea, mercs: Array[MercenaryData], mons: Array[Monster]) -> BattleState:
	var st := BattleState.create(mercs, mons, null)
	st.battlefield = field
	return st


static func _wall(f: BattlefieldArea, cell: Vector3i) -> void:
	TestFixtures.put(f, cell, {"cell_type": "wall", "height": TALL})


static func _bump(f: BattlefieldArea) -> void:
	f.los_version += 1
	f.bump_path_version()


#A full wall line at WALL_X with the listed gap rows left open, or filled with open doors.
static func _gate_field(gap: Array[int], doors: bool) -> BattlefieldArea:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for y: int in range(DIM):
		var cell := Vector3i(WALL_X, y, 0)
		if not gap.has(y):
			_wall(f, cell)
		elif doors:
			TestFixtures.put(f, cell, {"cell_type": "door", OpenCloseState.KEY: true, "height": TALL})
	_bump(f)
	return f


static func _path(f: BattlefieldArea, paces: int, from: Vector3i, to: Vector3i) -> Array[Vector3i]:
	MoverRouting.set_door_penalty(0)
	MoverRouting.footprint = paces
	var path: Array[Vector3i] = Pathfinder.find_path(from, to, f)
	MoverRouting.set_door_penalty(0)
	return path


static func _case_cells(res: Dictionary) -> void:
	var counts: Array[int] = []
	for d: int in [1, 2, 3, 4, 6, 8, 10]:
		counts.append(BattleFootprint.offsets(d).size())
	TestFixtures.check(res, "circle cell counts per diameter", counts == ([1, 4, 9, 12, 32, 52, 80] as Array[int]),
		str(counts))
	TestFixtures.check(res, "the anchor is the first offset", BattleFootprint.offsets(6)[0] == Vector2i.ZERO)
	var merc: MercenaryData = TestFixtures.generated_team(1, 5)[0]
	var sizes: Array[int] = []
	for size: int in [0, 6, 7, 12, 13, 16, 25, 30]:
		sizes.append(_monster(size).footprint_paces())
	TestFixtures.check(res, "a merc is one cell", merc.footprint_paces() == 1)
	TestFixtures.check(res, "monster footprint follows the Size table", sizes == ([1, 1, 2, 3, 4, 6, 8, 10] as Array[int]),
		str(sizes))


static func _case_occupancy(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var big := _monster(12)
	var other := _monster(12)
	var st := _state(f, mercs, [big, other] as Array[Monster])
	var merc: Battler = mercs[0]
	st.set_pos3(big, Vector3i(10, 10, 0))
	st.set_pos3(other, Vector3i(20, 20, 0))
	st.set_pos3(merc, Vector3i(2, 2, 0))
	TestFixtures.check(res, "an edge cell of a 3-pace body is occupied", st.is_position_occupied(Vector2i(11, 11), merc, 0))
	TestFixtures.check(res, "a cell past the edge is free", not st.is_position_occupied(Vector2i(12, 12), merc, 0))
	TestFixtures.check(res, "another floor is free", not st.is_position_occupied(Vector2i(10, 10), merc, 1))
	TestFixtures.check(res, "a body anchored two cells over would overlap",
		st.is_position_occupied(Vector2i(12, 10), other, 0))
	TestFixtures.check(res, "a body anchored three cells over fits beside it",
		not st.is_position_occupied(Vector2i(13, 10), other, 0))
	TestFixtures.check(res, "a wide mover cannot end over a merc", st.is_position_occupied(Vector2i(3, 3), big, 0))


static func _case_fit(res: Dictionary) -> void:
	var one: BattlefieldArea = _gate_field([5] as Array[int], false)
	var from := Vector3i(3, 5, 0)
	var to := Vector3i(14, 5, 0)
	TestFixtures.check(res, "a 1-pace body passes a 1-cell gap", not _path(one, 1, from, to).is_empty())
	TestFixtures.check(res, "a 2-pace body cannot pass a 1-cell gap", _path(one, 2, from, to).is_empty())
	var two: BattlefieldArea = _gate_field([5, 6] as Array[int], false)
	TestFixtures.check(res, "a 2-pace body passes a 2-cell gap", not _path(two, 2, from, to).is_empty())
	TestFixtures.check(res, "a 3-pace body cannot pass a 2-cell gap", _path(two, 3, from, to).is_empty())
	TestFixtures.check(res, "a wall cell under the body refuses the fit",
		not PathCost.body_fits(Vector3i(WALL_X - 1, 10, 0), two, 1, 3, false)
		and PathCost.body_fits(Vector3i(WALL_X - 2, 10, 0), two, 1, 3, false))


static func _case_doors(res: Dictionary) -> void:
	var from := Vector3i(3, 5, 0)
	var to := Vector3i(14, 5, 0)
	var single: BattlefieldArea = _gate_field([5] as Array[int], true)
	TestFixtures.check(res, "a 1-pace body walks through an open door", not _path(single, 1, from, to).is_empty())
	TestFixtures.check(res, "a 2-pace body cannot fit a single door", _path(single, 2, from, to).is_empty())
	var double: BattlefieldArea = _gate_field([5, 6] as Array[int], true)
	TestFixtures.check(res, "a 2-pace body fits a double door", not _path(double, 2, from, to).is_empty())
	OpenCloseState.set_open(double.get_obs(Vector2i(WALL_X, 6), 0), false)
	double.bump_door_version()
	TestFixtures.check(res, "a shut leaf blocks the 2-pace body", _path(double, 2, from, to).is_empty())


static func _case_path_around(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for x: int in range(10, 14):
		for y: int in range(6, 18):
			_wall(f, Vector3i(x, y, 0))
	_bump(f)
	var from := Vector3i(4, 12, 0)
	var to := Vector3i(19, 12, 0)
	var path: Array[Vector3i] = _path(f, 4, from, to)
	var clear: bool = not path.is_empty()
	for node: Vector3i in path:
		for c: Vector2i in BattleFootprint.cells_at(Vector2i(node.x, node.y), 4):
			if c.x >= 10 and c.x < 14 and c.y >= 6 and c.y < 18:
				clear = false
	TestFixtures.check(res, "a 4-pace body paths around a block with no cell on it", clear, str(path))
	var narrow: Array[Vector3i] = _path(f, 1, from, to)
	TestFixtures.check(res, "the wide path is no shorter than the 1-pace path",
		not narrow.is_empty() and path.size() >= narrow.size(), "%d vs %d" % [path.size(), narrow.size()])


static func _case_floors(res: Dictionary) -> void:
	var house: BattlefieldArea = TestFixtures.interior_field({0: 0, 1: 3})
	var low := Vector3i(4, 4, 0)
	var high := Vector3i(4, 5, 1)
	house.stair_links[low] = [high]
	_bump(house)
	MoverRouting.set_door_penalty(0)
	var narrow_cross := PathCost.cell_pace_cost(low, high, house)
	MoverRouting.footprint = 2
	var cross := PathCost.cell_pace_cost(low, high, house)
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a 1-pace body takes the stair link", narrow_cross >= 0, str(narrow_cross))
	TestFixtures.check(res, "a wide body never changes floor", cross == -1, str(cross))
	var big := _monster(16)
	MoverRouting.set_mover_doors(big, null, true)
	var routed := MoverRouting.footprint == 6 and not MoverRouting.link_climbs
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a wide mover routes with its footprint and no climbs", routed)
	_case_no_climb_jump(res, big)


static func _case_reach(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	var big := _monster(13)
	var st := _state(f, mercs, [big] as Array[Monster])
	st.set_pos3(big, Vector3i(10, 10, 0))
	st.set_pos3(mercs[0], Vector3i(14, 10, 0))
	st.set_pos3(mercs[1], Vector3i(3, 3, 0))
	TestFixtures.check(res, "reach is measured from the nearest body edge", st.distance_to(big, mercs[0]) == 2
		and st.distance_to(mercs[0], big) == 2, str(st.distance_to(big, mercs[0])))
	TestFixtures.check(res, "flat distance uses the nearest edge too", st.distance_2d(big, mercs[0]) == 2)
	TestFixtures.check(res, "distance from a cell uses the nearest edge",
		st.distance_from(Vector3i(14, 10, 0), 0, big) == 2)
	st.set_pos3(mercs[0], Vector3i(13, 10, 0))
	TestFixtures.check(res, "a merc touching the edge is in 1-pace reach", st.distance_to(big, mercs[0]) == 1)
	TestFixtures.check(res, "merc to merc distance is the plain grid distance",
		st.distance_to(mercs[0], mercs[1]) == 10)
	var spec: Dictionary = {"pick": "point", "range": 30, "area": {"diameter": 1.0}}
	var best: Dictionary = TargetSpec.best_point(mercs[1], spec, st)
	TestFixtures.check(res, "a point pick aims at the body cell nearest the actor",
		not best.is_empty() and best["cell"] == Vector3i(10, 9, 0), str(best.get("cell")))


static func _case_los(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for y: int in range(9, 12):
		_wall(f, Vector3i(9, y, 0))
	_bump(f)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var big := _monster(16)
	var st := _state(f, mercs, [big] as Array[Monster])
	var anchor := Vector3i(12, 10, 0)
	st.set_pos3(big, anchor)
	st.set_pos3(mercs[0], Vector3i(2, 10, 0))
	var at_anchor: bool = LineOfSight.check_cell(st, mercs[0], anchor, big.unit_size())["visible"]
	TestFixtures.check(res, "the anchor alone is hidden behind the wall", not at_anchor)
	TestFixtures.check(res, "a merc sees a wide body by any cell", LineOfSight.check(st, mercs[0], big)["visible"])
	TestFixtures.check(res, "a wide body sees out from any cell", LineOfSight.check(st, big, mercs[0])["visible"])
	var small := _monster(4)
	var st2 := _state(f, mercs, [small] as Array[Monster])
	st2.set_pos3(small, anchor)
	st2.set_pos3(mercs[0], Vector3i(2, 10, 0))
	TestFixtures.check(res, "a 1-pace body at that anchor stays hidden",
		not LineOfSight.check(st2, mercs[0], small)["visible"])


static func _case_area(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var big := _monster(16)
	var small := _monster(3)
	var st := _state(f, mercs, [big, small] as Array[Monster])
	st.set_pos3(mercs[0], Vector3i(1, 1, 0))
	st.set_pos3(big, Vector3i(10, 10, 0))
	st.set_pos3(small, Vector3i(10, 20, 0))
	var spec: Dictionary = {"area": {"diameter": 2.0}, "allies_hit": false}
	var hit_big: Array[Battler] = TargetSpec.area_members(mercs[0], spec, st, Vector3(14, 10, 0))
	TestFixtures.check(res, "an area touching only an edge cell hits the wide body", hit_big.has(big), str(hit_big.size()))
	var hit_small: Array[Battler] = TargetSpec.area_members(mercs[0], spec, st, Vector3(14, 20, 0))
	TestFixtures.check(res, "an area as far from a 1-pace body misses it", not hit_small.has(small))


static func _case_spawn(res: Dictionary) -> void:
	var f: BattlefieldArea = _gate_field([5] as Array[int], false)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var big := _monster(16)
	var st := _state(f, mercs, [big] as Array[Monster])
	var taken: Dictionary = {Vector3i(14, 12, 0): true}
	seed(3)
	var pos: Vector3i = SpawnPlacer._place_one(st, f, {}, big, Vector3i(WALL_X + 1, 12, 0), 0, {}, taken)
	var ok: bool = PathCost.body_fits(pos, f, big.unit_size(), 6, false)
	var cells: Array[Vector2i] = BattleFootprint.cells_at(Vector2i(pos.x, pos.y), 6)
	TestFixtures.check(res, "a wide spawn fits its body", ok, str(pos))
	TestFixtures.check(res, "a wide spawn keeps off taken cells", not cells.has(Vector2i(14, 12)))
	var marked: bool = true
	for c: Vector2i in cells:
		marked = marked and taken.has(Vector3i(c.x, c.y, 0))
	TestFixtures.check(res, "every body cell is marked taken", marked)


static func _case_parity(res: Dictionary) -> void:
	var f: BattlefieldArea = _gate_field([5] as Array[int], false)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	var small := _monster(6)
	var st := _state(f, mercs, [small] as Array[Monster])
	st.set_pos3(mercs[0], Vector3i(3, 3, 0))
	st.set_pos3(mercs[1], Vector3i(4, 9, 0))
	st.set_pos3(small, Vector3i(5, 3, 0))
	TestFixtures.check(res, "a size-6 monster is one cell", small.footprint_paces() == 1)
	TestFixtures.check(res, "occupancy is the anchor cell alone", st.is_position_occupied(Vector2i(5, 3), mercs[0], 0)
		and not st.is_position_occupied(Vector2i(6, 3), mercs[0], 0)
		and not st.is_position_occupied(Vector2i(5, 3), small, 0))
	TestFixtures.check(res, "distance is the anchor grid distance", st.distance_to(mercs[0], small) == 2
		and st.distance_to(mercs[0], mercs[1]) == 6)
	MoverRouting.set_mover_doors(small, null, true)
	var mon_fp: int = MoverRouting.footprint
	MoverRouting.set_mover_doors(mercs[0], null, true)
	var merc_fp: int = MoverRouting.footprint
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "1-pace movers route with footprint 1", mon_fp == 1 and merc_fp == 1)
	var from := Vector3i(3, 5, 0)
	var to := Vector3i(14, 5, 0)
	MoverRouting.set_mover_doors(mercs[0], null, true)
	var merc_path: Array[Vector3i] = Pathfinder.find_path(from, to, f)
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a merc crosses the gate in eleven steps through the gap",
		merc_path.size() == 12 and merc_path.has(Vector3i(WALL_X, 5, 0)) and merc_path.back() == to, str(merc_path))
	var near: Vector2i = BattleFootprint.nearest_cell(st, small, Vector2i(0, 0))
	TestFixtures.check(res, "the nearest cell of a 1-pace body is its anchor", near == Vector2i(5, 3))


#One edge cell of a 3-pace body anchored at (10, 10) under each refusing condition in turn.
static func _case_fit_refusals(res: Dictionary) -> void:
	var anchor := Vector3i(10, 10, 0)
	var edge := Vector2i(11, 10)
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	_bump(f)
	TestFixtures.check(res, "an open field fits a 3-pace body", PathCost.body_fits(anchor, f, 1, 3, false))
	f.stair_run_cells[Vector3i(edge.x, edge.y, 0)] = true
	_bump(f)
	var stair_walk := PathCost.body_fits(anchor, f, 1, 3, false)
	var stair_fly := PathCost.body_fits(anchor, f, 1, 3, true)
	f.stair_run_cells.clear()
	TestFixtures.check(res, "a stair cell under the body refuses walker and flyer", not stair_walk and not stair_fly)
	f.jagged_cells[edge] = true
	_bump(f)
	var jag_walk := PathCost.body_fits(anchor, f, 1, 3, false)
	var jag_fly := PathCost.body_fits(anchor, f, 1, 3, true)
	f.jagged_cells.clear()
	TestFixtures.check(res, "a jagged cell refuses a walker, never a flyer", not jag_walk and jag_fly)
	var post := TestFixtures.put(f, Vector3i(edge.x, edge.y, 0), {"cell_type": "obstacle", "height": TALL})
	_bump(f)
	var vault_walk := PathCost.body_fits(anchor, f, 1, 3, false)
	TestFixtures.detach(f, post)
	TestFixtures.check(res, "an unvaultable obstacle under the body refuses the fit", not vault_walk)
	f.terrain_heights[edge] = 2.0
	_bump(f)
	var step_two := PathCost.body_fits(anchor, f, 1, 3, false)
	var step_fly := PathCost.body_fits(anchor, f, 1, 3, true)
	f.terrain_heights[edge] = 1.0
	_bump(f)
	var step_one := PathCost.body_fits(anchor, f, 1, 3, false)
	f.terrain_heights.clear()
	TestFixtures.check(res, "a two-pace step under the body refuses a walker, one pace does not",
		not step_two and step_one and step_fly)
	var wall := TestFixtures.put(f, Vector3i(edge.x, edge.y, 0), {"cell_type": "wall", "height": TALL})
	_bump(f)
	TestFixtures.check(res, "a wall under the body refuses a flyer too", not PathCost.body_fits(anchor, f, 1, 3, true))
	TestFixtures.detach(f, wall)
	TestFixtures.put(f, Vector3i(edge.x, edge.y, 0), {"rubble": true, "height": TALL})
	_bump(f)
	var rubble_walk := PathCost.body_fits(anchor, f, 1, 3, false)
	MoverRouting.set_door_penalty(0)
	MoverRouting.burrow_pace = MoverRouting.BURROW_PACE
	var rubble_dig := PathCost.body_fits(anchor, f, 1, 3, false)
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a digger fits its body into ground a walker cannot", not rubble_walk and rubble_dig)


#A 1-pace body at the same cell climbs the ledge and leaps the jagged strip; the wide body does neither.
static func _case_no_climb_jump(res: Dictionary, big: Monster) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	f.terrain_heights[Vector2i(11, 10)] = 2.0
	for y: int in range(DIM):
		f.jagged_cells[Vector2i(13, y)] = true
	_bump(f)
	var small := _monster(4)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var st := _state(f, mercs, [big, small] as Array[Monster])
	st.set_pos3(mercs[0], Vector3i(16, 10, 0))
	var spot := Vector3i(10, 10, 0)
	var away := Vector3i(3, 20, 0)
	for m: Monster in [big, small]:
		m.stats["jump"] = 4
		m.current_ap = 20
	var ctx: Dictionary = {"state": st, "enemies": [mercs[0]] as Array}
	st.set_pos3(big, away)
	st.set_pos3(small, spot)
	MoverRouting.set_door_penalty(0)
	var small_climb := ClimbAction.new().can_execute(small, ctx)
	var small_jump := JumpAction.new().can_execute(small, ctx)
	st.set_pos3(small, away)
	st.set_pos3(big, spot)
	var big_climb := ClimbAction.new().can_execute(big, ctx)
	var big_jump := JumpAction.new().can_execute(big, ctx)
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a 1-pace body at the spot can climb and jump", small_climb and small_jump,
		"climb %s jump %s" % [str(small_climb), str(small_jump)])
	TestFixtures.check(res, "a wide body starts no climb or jump", not big_climb and not big_jump)


#The start fits the body but lies outside the zone; a wall stands between it and the zone.
static func _case_spawn_zone(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for y: int in range(6, 19):
		_wall(f, Vector3i(14, y, 0))
	_bump(f)
	var zone: Dictionary = {}
	for x: int in range(16, DIM):
		for y: int in range(DIM):
			zone[Vector2i(x, y)] = true
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var big := _monster(16)
	var st := _state(f, mercs, [big] as Array[Monster])
	var taken: Dictionary = {}
	seed(5)
	var pos: Vector3i = SpawnPlacer._place_one(st, f, {}, big, Vector3i(11, 12, 0), 0, {}, taken, zone)
	TestFixtures.check(res, "a wide spawn anchors inside its zone", zone.has(Vector2i(pos.x, pos.y)), str(pos))
	TestFixtures.check(res, "the zoned wide spawn fits its body", PathCost.body_fits(pos, f, big.unit_size(), 6, false))
	var noted := false
	for line: String in f.generation_log:
		noted = noted or line.contains("spawn zone full")
	TestFixtures.check(res, "a zone with room logs no dropped rule", not noted)


#A Size 6 body in a cavern lair chamber roofed at 4, beside a tall hall outside the lair: it spawns in the lair and the
#log names the low roof.
static func _case_spawn_low_lair(res: Dictionary) -> void:
	var ceilings: Dictionary = {}
	var zone: Dictionary = {}
	for y: int in range(2, 9):
		for x: int in range(2, 21):
			ceilings[Vector2i(x, y)] = 4.0 if x <= 8 else 10.0
			if x <= 8:
				zone[Vector2i(x, y)] = true
	var f: BattlefieldArea = TestFixtures.cavern_field(DIM, DIM, ceilings)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var beast := _monster(6)
	var st := _state(f, mercs, [beast] as Array[Monster])
	var taken: Dictionary = {}
	seed(7)
	var pos: Vector3i = SpawnPlacer._place_one(st, f, {}, beast, Vector3i(5, 5, 0), 0, {}, taken, zone)
	TestFixtures.check(res, "a body under a lair roof lower than its Size spawns inside the lair",
		zone.has(Vector2i(pos.x, pos.y)), "%s size %d paces %d" % [str(pos), beast.unit_size(), beast.footprint_paces()])
	var full := false
	var roof := false
	for line: String in f.generation_log:
		full = full or line.contains("spawn zone full")
		roof = roof or line.contains("spawns under a roof lower than its Size")
	TestFixtures.check(res, "the low-roof lair spawn logs the low roof and no full zone", roof and not full,
		str(f.generation_log))


#Every cell of a low cavern lair is taken: the body spawns outside and the full zone is logged once.
static func _case_spawn_full_lair(res: Dictionary) -> void:
	var ceilings: Dictionary = {}
	var zone: Dictionary = {}
	var taken: Dictionary = {}
	for y: int in range(2, 9):
		for x: int in range(2, 21):
			ceilings[Vector2i(x, y)] = 4.0 if x <= 8 else 10.0
			if x <= 8:
				zone[Vector2i(x, y)] = true
				taken[Vector3i(x, y, 0)] = true
	var f: BattlefieldArea = TestFixtures.cavern_field(DIM, DIM, ceilings)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var beast := _monster(6)
	var st := _state(f, mercs, [beast] as Array[Monster])
	seed(7)
	var pos: Vector3i = SpawnPlacer._place_one(st, f, {}, beast, Vector3i(5, 5, 0), 0, {}, taken, zone)
	var full := 0
	for line: String in f.generation_log:
		if line.contains("spawn zone full"):
			full += 1
	TestFixtures.check(res, "a body facing a full lair spawns outside it", not zone.has(Vector2i(pos.x, pos.y)), str(pos))
	TestFixtures.check(res, "a full lair logs its full zone once", full == 1, str(f.generation_log))


#Walls everywhere outside a three-row strip: no 6-pace anchor fits, so the nearest free cell is used and logged.
static func _case_spawn_narrow(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for y: int in range(DIM):
		if y >= 10 and y <= 12:
			continue
		for x: int in range(DIM):
			_wall(f, Vector3i(x, y, 0))
	_bump(f)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var big := _monster(16)
	var st := _state(f, mercs, [big] as Array[Monster])
	var taken: Dictionary = {}
	seed(3)
	var pos: Vector3i = SpawnPlacer._place_one(st, f, {}, big, Vector3i(12, 11, 0), 0, {}, taken)
	TestFixtures.check(res, "a body too wide for the map takes a spawnable cell",
		SpawnPlacer._spawnable(f, {}, pos) and pos.y >= 10 and pos.y <= 12, str(pos))
	TestFixtures.check(res, "its anchor is marked taken", taken.has(pos))
	var logged := false
	for line: String in f.generation_log:
		logged = logged or line.contains("no anchor fits a 6-pace body")
	TestFixtures.check(res, "the missing fit is logged", logged)


#Approach rings stand the mover's body exactly the stop distance from the target body's nearest edge.
static func _case_approach(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var mid := _monster(12)
	var big := _monster(26)
	var st := _state(f, mercs, [mid, big] as Array[Monster])
	var merc: Battler = mercs[0]
	st.set_pos3(mid, Vector3i(6, 6, 0))
	st.set_pos3(merc, Vector3i(14, 14, 0))
	st.set_pos3(big, Vector3i(4, 19, 0))
	var ring: Array[Vector3i] = PathTargeter.approach_candidates(st.pos3(mid), 1, f, false, st, merc, 1, null, 0,
		false, mid.footprint_paces())
	var exact := not ring.is_empty()
	for c: Vector3i in ring:
		exact = exact and st.distance_from(c, 0, mid) == 1
	TestFixtures.check(res, "a merc's ring around a 3-pace body sits one pace off its edge", exact, str(ring.size()))
	var wide_ring: Array[Vector3i] = PathTargeter.approach_candidates(st.pos3(merc), 1, f, false, st, big,
		big.unit_size(), null, 0, false, 1)
	var touching := not wide_ring.is_empty()
	for c: Vector3i in wide_ring:
		var gap := BattleFootprint.edge_gap(Vector2i(c.x, c.y), big.footprint_paces(), st.get_position(merc), 1)
		touching = touching and gap == 1 and not st.is_position_occupied(Vector2i(c.x, c.y), big, 0)
	TestFixtures.check(res, "a 10-pace body's ring around a merc touches it from open anchors", touching,
		str(wide_ring.size()))
	MoverRouting.set_mover_doors(merc, st)
	var goal: Vector3i = PathTargeter.best_approach_cell(merc, mid, st, null, 1)
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a merc approaching a 3-pace body stops one pace off its edge",
		goal != PathTargeter.NO_CELL and st.distance_from(goal, 0, mid) == 1, str(goal))
	_case_perch_ring(res)


#A merc on a tall pillar: a flyer's melee ring rises to the merc's elevation, a walker's stays on the ground.
static func _case_perch_ring(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var beast := _monster(1)
	var st := _state(f, mercs, [beast] as Array[Monster])
	var merc: Battler = mercs[0]
	var perch := Vector2i(12, 12)
	f.terrain_heights[perch] = 18.0
	_bump(f)
	st.set_pos3(merc, Vector3i(perch.x, perch.y, 0))
	st.set_pos3(beast, Vector3i(4, 4, 0))
	var fly_ring: Array[Vector3i] = PathTargeter.approach_candidates(st.pos3(merc), 1, f, true, st, beast,
		beast.unit_size(), merc, 0, true, 1)
	var walk_ring: Array[Vector3i] = PathTargeter.approach_candidates(st.pos3(merc), 1, f, false, st, beast,
		beast.unit_size(), merc, 0, true, 1)
	f.terrain_heights.erase(perch)
	_bump(f)
	TestFixtures.check(res, "a flyer finds a melee cell beside a perched merc", not fly_ring.is_empty(),
		str(fly_ring.size()))
	TestFixtures.check(res, "a walker finds no melee cell beside a perched merc", walk_ring.is_empty(),
		str(walk_ring.size()))


#A merc's path distance across a stair stays finite after a wide mover set the routing.
static func _case_path_distance(res: Dictionary) -> void:
	var house: BattlefieldArea = TestFixtures.interior_field({0: 0, 1: 3})
	var low := Vector3i(4, 4, 0)
	var high := Vector3i(4, 5, 1)
	house.stair_links[low] = [high]
	house.stair_links[high] = [low]
	_bump(house)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	var big := _monster(16)
	var st := _state(house, mercs, [big] as Array[Monster])
	st.set_pos3(mercs[0], Vector3i(2, 4, 0))
	st.set_pos3(mercs[1], Vector3i(4, 7, 1))
	st.set_pos3(big, Vector3i(7, 3, 0))
	MoverRouting.set_door_penalty(0)
	var plain := st.path_distance_to(mercs[0], mercs[1])
	st.turn_path_dist.clear()
	MoverRouting.set_mover_doors(big, null, true)
	var after := st.path_distance_to(mercs[0], mercs[1])
	var kept := MoverRouting.footprint
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a merc's stair route is priced as its own body", plain < 9999 and after == plain,
		"%d vs %d" % [plain, after])
	TestFixtures.check(res, "the caller's routing is handed back", kept == 6)


#Rubble over body cells catches a wide body whose anchor is clear; a dodger never lands on a body cell.
static func _case_cave_in(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.cavern_room(16, 12, 6.0)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var mon := _monster(13)
	var st := _state(f, mercs, [mon] as Array[Monster])
	var rubble: Dictionary = {}
	for x: int in range(4, 7):
		for y: int in range(4, 7):
			rubble[Vector2i(x, y)] = true
	st.set_pos3(mon, Vector3i(7, 5, 0))
	st.set_pos3(mercs[0], Vector3i(5, 5, 0))
	TestFixtures.check(res, "the wide body's anchor is clear of the rubble", not rubble.has(st.get_position(mon)))
	TestFixtures.check(res, "a body cell under the rubble is the hit cell",
		rubble.has(CaveInSystem._hit_cell(st, mon, rubble)))
	var clear := true
	for i: int in range(24):
		seed(40 + i)
		var dest: Vector2i = CaveInSystem._nearest_safe_cell(st, mercs[0], Vector2i(5, 5), rubble)
		var on_body := BattleFootprint.covers_at(st.get_position(mon), mon.footprint_paces(), dest)
		clear = clear and dest != CaveInSystem.OFF_MAP and not rubble.has(dest) and not on_body
	TestFixtures.check(res, "a dodging merc never lands on the wide body", clear)
	var lines: Array[String] = []
	CaveInSystem._crush_all(st, rubble, lines)
	var caught := false
	for line: String in lines:
		caught = caught or ((line.contains("CRUSH") or line.contains("DODGED")) and line.contains(mon.merc_name))
	TestFixtures.check(res, "the wide body is caught by rubble over its body cells", caught, str(lines.size()))


#A push stops at the edge of a wide body, and a pushed wide body stops before a side cell enters a wall.
static func _case_shove(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field(DIM)
	for x: int in range(DIM):
		_wall(f, Vector3i(x, 15, 0))
	_bump(f)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var big := _monster(16)
	var st := _state(f, mercs, [big] as Array[Monster])
	st.set_pos3(big, Vector3i(10, 10, 0))
	st.set_pos3(mercs[0], Vector3i(3, 10, 0))
	var merc_push: Dictionary = ShoveResolver.walk_push(st, Vector2i(3, 10), Vector2i(1, 0), 6, 0, mercs[0])
	var merc_end: Vector2i = merc_push["cell"]
	TestFixtures.check(res, "a merc shoved at a 6-pace body stops outside it",
		merc_end == Vector2i(7, 10) and bool(merc_push["blocked"]), str(merc_end))
	var big_push: Dictionary = ShoveResolver.walk_push(st, Vector2i(10, 10), Vector2i(0, 1), 6, 0, big)
	var big_end: Vector2i = big_push["cell"]
	var in_wall := false
	for c: Vector2i in BattleFootprint.cells_at(big_end, big.footprint_paces()):
		in_wall = in_wall or f.is_obstacle(c, 0)
	TestFixtures.check(res, "a 6-pace body shoved at a wall stops before any side cell enters it",
		big_end == Vector2i(10, 11) and not in_wall, str(big_end))
