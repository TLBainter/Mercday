class_name ApproachSightTests

#Approach sight run: route and run measures on hand-built open sets, the cavern sight lane cut for a monster on the
#enemy side, and measure-only use on other maps.
#Run: godot --headless --path . -- --approach-sight-tests

const CAVERN_SEEDS := 40
const PLAIN_SEEDS := 20
const MONSTER_SIZE := 4
const LOS_SHARE := 0.9


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_straight_corridor_run(res)
	_case_mid_route_stretch(res)
	_case_no_route_empty(res)
	_case_kept_when_long(res)
	_case_carved_when_short(res)
	var caverns: Array[BattlefieldArea] = _caverns(CAVERN_SEEDS, MONSTER_SIZE)
	_case_seeded_caverns_run(res, caverns)
	_case_real_los_probe(res, caverns)
	_case_lane_standable(res, caverns)
	_case_lane_walkable(res, caverns)
	_case_no_monster_no_lane(res)
	_case_validate_clean(res, caverns)
	_case_measure_only_elsewhere(res)
	randomize()
	return TestFixtures.summarize(res, "APPROACH SIGHT")


static func _caverns(count: int, size: int) -> Array[BattlefieldArea]:
	var out: Array[BattlefieldArea] = []
	for i: int in range(count):
		seed(i + 1)
		var ctx := GenerationContext.new()
		ctx.team_size_a = 4
		ctx.team_size_b = 1
		ctx.max_size_b = size
		out.append(MapFactory.generate_random(null, ctx, "Cavern"))
	return out


static func _add_line(open: Dictionary, a: Vector2i, b: Vector2i) -> void:
	var step := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
	var at := a
	open[at] = true
	while at != b:
		at += step
		open[at] = true


#A 4-connected zigzag of `steps` runs of `run` cells, alternately +x and +y, from a; returns its last cell.
static func _add_stairs(open: Dictionary, a: Vector2i, steps: int, run: int = 3) -> Vector2i:
	var at := a
	open[at] = true
	for i: int in range(steps):
		var d := Vector2i(1, 0) if i % 2 == 0 else Vector2i(0, 1)
		for _k: int in range(run):
			at += d
			open[at] = true
	return at


#A cavern field of w x l whose cells outside open are rock.
static func _hand_field(w: int, l: int, open: Dictionary) -> BattlefieldArea:
	var ceilings: Dictionary = {}
	for cell: Vector2i in open.keys():
		ceilings[cell] = 4.0
	return TestFixtures.cavern_field(w, l, ceilings)


static func _lair_at(anchor: Vector2i) -> Array[Dictionary]:
	var chambers: Array[Dictionary] = [{"cells": {anchor: true}, "rect": Rect2i(anchor, Vector2i.ONE),
		"lair_anchor": anchor}]
	return chambers


static func _mouth(cell: Vector2i) -> Array[Dictionary]:
	var cells: Array[Vector2i] = [cell]
	var entrances: Array[Dictionary] = [{"cells": cells, "chamber": 0}]
	return entrances


static func _sight_tunnel(f: BattlefieldArea) -> Dictionary:
	var all: Array[Dictionary] = _sight_tunnels(f)
	return {} if all.is_empty() else all[0]


static func _sight_tunnels(f: BattlefieldArea) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in f.cavern_tunnels:
		if str(t.get("kind", "")) == "sight":
			out.append(t)
	return out


static func _standable_open(f: BattlefieldArea) -> Dictionary:
	var open: Dictionary = {}
	for y: int in range(f.length):
		for x: int in range(f.width):
			if PathHelper.is_standable(Vector3i(x, y, 0), f, 1):
				open[Vector2i(x, y)] = true
	return open


static func _route(f: BattlefieldArea, open: Dictionary) -> Array[Vector2i]:
	var from_cells: Array[Vector2i] = [f.spawn_center_a]
	return ApproachSight.route_path(open, from_cells, f.spawn_center_b)


static func _case_straight_corridor_run(res: Dictionary) -> void:
	var open: Dictionary = {}
	_add_line(open, Vector2i(2, 5), Vector2i(26, 5))
	var from_cells: Array[Vector2i] = [Vector2i(2, 5)]
	var path: Array[Vector2i] = ApproachSight.route_path(open, from_cells, Vector2i(26, 5))
	var run: int = ApproachSight.run_on(open, path)
	TestFixtures.check(res, "a 25-cell straight corridor gives a 24-pace run", run == 24,
		"run %d over %d cells" % [run, path.size()])


static func _case_mid_route_stretch(res: Dictionary) -> void:
	var open: Dictionary = {}
	var bend_end: Vector2i = _add_stairs(open, Vector2i(2, 2), 2)
	var straight_end := bend_end + Vector2i(22, 0)
	_add_line(open, bend_end, straight_end)
	var last: Vector2i = _add_stairs(open, straight_end, 2)
	var from_cells: Array[Vector2i] = [Vector2i(2, 2)]
	var path: Array[Vector2i] = ApproachSight.route_path(open, from_cells, last)
	var run: int = ApproachSight.run_on(open, path)
	TestFixtures.check(res, "a 22-pace straight middle between bent ends gives a run of at least 22", run >= 22,
		"run %d over %d cells" % [run, path.size()])


static func _case_no_route_empty(res: Dictionary) -> void:
	var open: Dictionary = {}
	_add_line(open, Vector2i(3, 3), Vector2i(10, 3))
	_add_line(open, Vector2i(3, 12), Vector2i(10, 12))
	var from_cells: Array[Vector2i] = [Vector2i(3, 3)]
	var path: Array[Vector2i] = ApproachSight.route_path(open, from_cells, Vector2i(10, 12))
	TestFixtures.check(res, "a route to an unreachable lair is empty", path.is_empty(), "%d cells" % path.size())
	var f: BattlefieldArea = _hand_field(16, 16, open)
	var before: Dictionary = open.duplicate()
	var rock: int = f.rock_cells.size()
	CavernGenerator._carve_sight_lane(f, open, {}, {}, _lair_at(Vector2i(10, 12)), _mouth(Vector2i(3, 3)), 0)
	TestFixtures.check(res, "no route leaves the open cells and rock as they were",
		open == before and f.rock_cells.size() == rock and _sight_tunnel(f).is_empty(),
		"open %d -> %d, rock %d -> %d" % [before.size(), open.size(), rock, f.rock_cells.size()])
	TestFixtures.check(res, "no route is logged", TestFixtures.has_line(f.generation_log, "approach sight run: no route"),
		str(f.generation_log))


static func _case_kept_when_long(res: Dictionary) -> void:
	var open: Dictionary = {}
	_add_line(open, Vector2i(3, 10), Vector2i(25, 10))
	_add_line(open, Vector2i(25, 10), Vector2i(25, 20))
	var f: BattlefieldArea = _hand_field(32, 32, open)
	var before: Dictionary = open.duplicate()
	var rock: Dictionary = f.rock_cells.duplicate()
	CavernGenerator._carve_sight_lane(f, open, {}, {}, _lair_at(Vector2i(25, 20)), _mouth(Vector2i(3, 10)), 0)
	TestFixtures.check(res, "a route with a 22-pace straight stretch keeps the map as it is",
		open == before and f.rock_cells == rock and (_sight_tunnel(f).get("cells", []) as Array).is_empty(),
		"open %d -> %d, rock %d -> %d" % [before.size(), open.size(), rock.size(), f.rock_cells.size()])
	TestFixtures.check(res, "a kept route logs kept", TestFixtures.has_line(f.generation_log, "paces, kept"),
		str(f.generation_log))


static func _case_carved_when_short(res: Dictionary) -> void:
	var open: Dictionary = {}
	var last: Vector2i = _add_stairs(open, Vector2i(3, 3), 20)
	var f: BattlefieldArea = _hand_field(40, 40, open)
	var mouth: Array[Dictionary] = _mouth(Vector2i(3, 3))
	var from_cells: Array[Vector2i] = [Vector2i(3, 3)]
	var was: int = ApproachSight.run_on(open, ApproachSight.route_path(open, from_cells, last))
	CavernGenerator._carve_sight_lane(f, open, {}, {}, _lair_at(last), mouth, 0)
	var now: int = ApproachSight.run_on(open, ApproachSight.route_path(open, from_cells, last))
	TestFixtures.check(res, "a staircase route gains a sight lane of at least SIGHT_RUN paces",
		was < ApproachSight.SIGHT_RUN and now >= ApproachSight.SIGHT_RUN and not _sight_tunnel(f).is_empty(),
		"run %d -> %d" % [was, now])


#Measured on the cells the generator leaves open, before scatter, from spawn A to spawn B. Obstacles can move the live
#shortest route off the lane, which the battle log line reports.
static func _case_seeded_caverns_run(res: Dictionary, caverns: Array[BattlefieldArea]) -> void:
	var bad: Array[String] = []
	for i: int in range(caverns.size()):
		var f: BattlefieldArea = caverns[i]
		var open: Dictionary = CavernGenerator.open_cells(f)
		var from_cells: Array[Vector2i] = [f.spawn_center_a]
		var path: Array[Vector2i] = ApproachSight.route_path(open, from_cells, f.spawn_center_b)
		var inner: Array[Vector2i] = []
		var inside := Rect2i(CavernGenerator.TUNNEL_MARGIN, CavernGenerator.TUNNEL_MARGIN,
				f.width - 2 * CavernGenerator.TUNNEL_MARGIN, f.length - 2 * CavernGenerator.TUNNEL_MARGIN)
		for cell: Vector2i in path:
			if inside.has_point(cell):
				inner.append(cell)
		var far: Vector2i = ApproachSight.farthest_pair(inner)
		var widest: int = 0 if far == ApproachSight.NO_PAIR else ApproachSight.paces(inner[far.x], inner[far.y])
		var run: int = ApproachSight.run_on(open, ApproachSight.route_cells(open, from_cells, f.spawn_center_b))
		if run < mini(ApproachSight.SIGHT_RUN, widest):
			bad.append("seed %d run %d widest %d" % [i + 1, run, widest])
	TestFixtures.check(res, "caverns with a monster hold a straight run of SIGHT_RUN paces or the widest route pair",
		bad.is_empty(), TestFixtures.detail(bad, caverns.size(), "caverns"))


#The two ends of the longest open run over the shortest routes from spawn A to spawn B.
static func _probe_ends(f: BattlefieldArea) -> Array[Vector2i]:
	var ends: Array[Vector2i] = []
	var open: Dictionary = _standable_open(f)
	var from_cells: Array[Vector2i] = [f.spawn_center_a]
	var path: Array[Vector2i] = ApproachSight.route_cells(open, from_cells, f.spawn_center_b)
	var pair: Vector2i = ApproachSight.run_pair(open, path)
	if pair != ApproachSight.NO_PAIR:
		ends.append(path[pair.x])
		ends.append(path[pair.y])
	return ends


static func _case_real_los_probe(res: Dictionary, caverns: Array[BattlefieldArea]) -> void:
	var seen: int = 0
	var bad: Array[String] = []
	for i: int in range(caverns.size()):
		var f: BattlefieldArea = caverns[i]
		var ends: Array[Vector2i] = _probe_ends(f)
		if ends.size() < 2:
			bad.append("seed %d no ends" % (i + 1))
			continue
		var eyes: MercenaryData = TestFixtures.flat_merc("Eyes", {"size": 1, "vigor": 3})
		var mark: MercenaryData = TestFixtures.flat_merc("Mark", {"size": 1, "vigor": 3})
		var crew: Array[MercenaryData] = [eyes, mark]
		var st: BattleState = TestFixtures.field_state(f, crew)
		TestFixtures.place(st, eyes, ends[0])
		TestFixtures.place(st, mark, ends[1])
		var r: Dictionary = LineOfSight.check(st, eyes, mark)
		if bool(r["visible"]):
			seen += 1
		else:
			bad.append("seed %d (%d,%d)->(%d,%d) blocker %s" % [i + 1, ends[0].x, ends[0].y, ends[1].x, ends[1].y,
				str(r.get("blocker", ""))])
	TestFixtures.check(res, "a merc on one end of the run sees a battler on the other end in 90% of caverns",
		float(seen) >= LOS_SHARE * float(caverns.size()),
		"%d/%d seen; %s" % [seen, caverns.size(), TestFixtures.detail(bad, caverns.size(), "caverns")])


static func _case_lane_standable(res: Dictionary, caverns: Array[BattlefieldArea]) -> void:
	var bad: Array[String] = []
	var lanes: int = 0
	for i: int in range(caverns.size()):
		var f: BattlefieldArea = caverns[i]
		var t: Dictionary = _sight_tunnel(f)
		if t.is_empty():
			continue
		lanes += 1
		for cell: Vector2i in (t["lane"] as Array):
			if not PathHelper.is_standable(Vector3i(cell.x, cell.y, 0), f, 1) or f.is_water(cell) \
					or f.is_obstacle(cell, 0):
				bad.append("seed %d (%d,%d)" % [i + 1, cell.x, cell.y])
	TestFixtures.check(res, "every sight lane cell is standable, dry and free of obstacles", bad.is_empty(),
		"%d lanes; %s" % [lanes, TestFixtures.detail(bad, lanes, "cells")])


#True when a Size 1 walk over cells joins a to b with no diagonal step that cuts a corner.
static func _lane_walk(cells: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var seen: Dictionary = {a: true}
	var queue: Array[Vector2i] = [a]
	var qi: int = 0
	while qi < queue.size():
		var curr: Vector2i = queue[qi]
		qi += 1
		if curr == b:
			return true
		for d: Vector2i in PathCost.DIRS8:
			var nb: Vector2i = curr + d
			if seen.has(nb) or not cells.has(nb):
				continue
			if d.x != 0 and d.y != 0 and not (cells.has(curr + Vector2i(d.x, 0)) and cells.has(curr + Vector2i(0, d.y))):
				continue
			seen[nb] = true
			queue.append(nb)
	return false


static func _case_lane_walkable(res: Dictionary, caverns: Array[BattlefieldArea]) -> void:
	var bad: Array[String] = []
	var lanes: int = 0
	for i: int in range(caverns.size()):
		for t: Dictionary in _sight_tunnels(caverns[i]):
			lanes += 1
			var cells: Dictionary = {}
			for cell: Vector2i in (t["lane"] as Array):
				cells[cell] = true
			var pts: Array = t["points"] as Array
			if not _lane_walk(cells, pts[0] as Vector2i, pts[1] as Vector2i):
				bad.append("seed %d" % (i + 1))
	TestFixtures.check(res, "a Size 1 body walks the sight lane end to end without cutting a corner",
		bad.is_empty(), "%d lanes; %s" % [lanes, TestFixtures.detail(bad, lanes, "lanes")])


static func _case_no_monster_no_lane(res: Dictionary) -> void:
	var bad: Array[String] = []
	var plain: Array[BattlefieldArea] = _caverns(PLAIN_SEEDS, 0)
	for i: int in range(plain.size()):
		if not _sight_tunnel(plain[i]).is_empty() or TestFixtures.has_line(plain[i].generation_log, "approach sight"):
			bad.append("seed %d" % (i + 1))
	TestFixtures.check(res, "a cavern with no monster on the enemy side gets no sight lane", bad.is_empty(),
		TestFixtures.detail(bad, plain.size(), "caverns"))


static func _case_validate_clean(res: Dictionary, caverns: Array[BattlefieldArea]) -> void:
	var bad: Array[String] = []
	for i: int in range(caverns.size()):
		var v: Array[String] = CavernGenerator.validate(caverns[i])
		if not v.is_empty():
			bad.append("seed %d %s" % [i + 1, v[0]])
	TestFixtures.check(res, "caverns with a sight lane pass every invariant, every open cell reachable", bad.is_empty(),
		TestFixtures.detail(bad, caverns.size(), "caverns"))


static func _case_measure_only_elsewhere(res: Dictionary) -> void:
	var f: BattlefieldArea = TestFixtures.exterior_field()
	f.spawn_center_a = Vector2i(2, 2)
	var merc: MercenaryData = TestFixtures.flat_merc("Scout", {"size": 1, "vigor": 3})
	var beast: Monster = TestFixtures.monster("Lair Beast", 5)
	var st: BattleState = BattleState.create([merc], [beast], null)
	st.battlefield = f
	TestFixtures.place(st, merc, Vector2i(2, 2))
	TestFixtures.place(st, beast, Vector2i(18, 18))
	var rock: int = f.rock_cells.size()
	var obstacles: int = f.obstacles.size()
	var run: int = ApproachSight.measure(st)
	TestFixtures.check(res, "an open field measures 16 paces from (2,2) to (18,18) and changes no cell",
		run == 16 and f.rock_cells.size() == rock and f.obstacles.size() == obstacles,
		"run %d rock %d -> %d obstacles %d -> %d" % [run, rock, f.rock_cells.size(), obstacles, f.obstacles.size()])
	seed(3)
	var ctx := GenerationContext.new()
	ctx.team_size_b = 1
	ctx.max_size_b = MONSTER_SIZE
	var d: BattlefieldArea = MapFactory.generate_random(null, ctx, "Dungeon")
	var dm: MercenaryData = TestFixtures.flat_merc("Delver", {"size": 1, "vigor": 3})
	var db: Monster = TestFixtures.monster("Deep Beast", 5)
	var ds: BattleState = BattleState.create([dm], [db], null)
	ds.battlefield = d
	TestFixtures.place(ds, dm, d.spawn_center_a)
	TestFixtures.place(ds, db, d.spawn_center_b)
	var obs_before: int = d.obstacles.size()
	var rock_before: int = d.rock_cells.size()
	var line: String = ApproachSight.log_line(ds)
	TestFixtures.check(res, "a dungeon logs the run and carves nothing",
		line.begins_with("SIGHT: approach sight run ") and _sight_tunnel(d).is_empty()
			and not TestFixtures.has_line(d.generation_log, "approach sight")
			and d.obstacles.size() == obs_before and d.rock_cells.size() == rock_before,
		"line '%s' obstacles %d -> %d" % [line, obs_before, d.obstacles.size()])
	randomize()
