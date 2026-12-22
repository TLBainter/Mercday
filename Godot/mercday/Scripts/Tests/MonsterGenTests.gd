class_name MonsterGenTests

#Monster stat spread, level helper, generator and burrow pathing. Run: godot --headless --path . -- --monster-gen-tests

const LEVEL_TOP: int = 40
const TIE_SEEDS: int = 40
const FIELD_DIM: int = 12
const LINE_X: int = 6


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_pool_check_at_load(res)
	_case_distribution(res)
	_case_ties(res)
	_case_examples(res)
	_case_levels(res)
	_case_star_table(res)
	_case_defend_reduction(res)
	_case_generator(res)
	_case_battle_ap(res)
	_case_burrow_routing(res)
	_case_burrow_paths(res)
	_case_flat_core(res)
	_case_burrow_costs(res)
	_case_burrow_vault(res)
	return TestFixtures.summarize(res, "MONSTER GEN")


static func _sum(points: Dictionary) -> int:
	var total: int = 0
	for key: String in MonsterDef.WEIGHT_KEYS:
		total += int(points.get(key, 0))
	return total


static func _top_keys(weights: Dictionary) -> Array[String]:
	var best: int = 0
	for key: String in MonsterDef.WEIGHT_KEYS:
		best = maxi(best, int(weights[key]))
	var out: Array[String] = []
	for key: String in MonsterDef.WEIGHT_KEYS:
		if int(weights[key]) == best:
			out.append(key)
	return out


#One spread against the rule, or "" when it holds.
static func _spread_fault(weights: Dictionary, level: int, got: Dictionary) -> String:
	var points: int = MonsterStats.points_for(level)
	if _sum(got) != points:
		return "sum %d of %d" % [_sum(got), points]
	var weight_total: int = 0
	var zero_share: int = floori(points / 10.0)
	var shared: int = points
	for key: String in MonsterDef.WEIGHT_KEYS:
		weight_total += int(weights[key])
		if int(weights[key]) == 0:
			shared -= zero_share
	var top: Array[String] = _top_keys(weights)
	for key: String in MonsterDef.WEIGHT_KEYS:
		var weight: int = int(weights[key])
		var base: int = zero_share if weight == 0 or weight_total == 0 else floori(shared * weight / float(weight_total))
		var value: int = int(got[key])
		if value < base or (value > base and not top.has(key)):
			return "%s=%d base %d" % [key, value, base]
	return ""


#Runs before any case reloads the monster sheet, so the live defs are the ones the data load checked.
static func _case_pool_check_at_load(res: Dictionary) -> void:
	TestFixtures.check(res, "the data load runs the monster pool check", DataValidator.monster_pools_checked, "")
	var want: Array[String] = DataValidator.monster_pool_warnings(MonsterSheet.defs())
	TestFixtures.check(res, "the data load reports every pool warning of the live sheet",
		DataValidator.monster_pool_report == want, "load %d sheet %d" % [DataValidator.monster_pool_report.size(), want.size()])


static func _case_distribution(res: Dictionary) -> void:
	seed(5)
	var faults: Array[String] = []
	var tried: int = 0
	for weights: Dictionary in TestFixtures.monster_weight_sets():
		for level: int in range(LEVEL_TOP + 1):
			tried += 1
			var fault: String = _spread_fault(weights, level, MonsterStats.distribute(weights, level))
			if fault != "" and faults.size() < 3:
				faults.append("%s L%d: %s" % [str(weights), level, fault])
	TestFixtures.check(res, "every weight set at levels 0-40 sums to its points, floors zero weights, tops up the top weight",
		faults.is_empty() and tried > 0, "; ".join(faults))
	TestFixtures.check(res, "points are 4 plus half the level, floored", MonsterStats.points_for(0) == 4
		and MonsterStats.points_for(1) == 4 and MonsterStats.points_for(9) == 8 and MonsterStats.points_for(40) == 24)


static func _case_ties(res: Dictionary) -> void:
	var weights: Dictionary = {"cognition": 0, "dexterity": 2, "vigor": 2, "wile": 0}
	var extra: Dictionary = {}
	for s: int in range(TIE_SEEDS):
		seed(s)
		var got: Dictionary = MonsterStats.distribute(weights, 3)
		for key: String in ["dexterity", "vigor"]:
			if int(got[key]) == 3:
				extra[key] = true
	TestFixtures.check(res, "a tied top weight takes the leftover at random", extra.size() == 2, str(extra.keys()))
	var flat: Dictionary = {"cognition": 0, "dexterity": 0, "vigor": 0, "wile": 0}
	seed(9)
	var all_zero: Dictionary = MonsterStats.distribute(flat, 20)
	TestFixtures.check(res, "all zero weights spread the whole total", _sum(all_zero) == 14, str(all_zero))


static func _case_examples(res: Dictionary) -> void:
	seed(3)
	var brute: Dictionary = MonsterStats.distribute({"cognition": 0, "dexterity": 1, "vigor": 4, "wile": 0}, 10)
	TestFixtures.check(res, "level 10 vigor 4 dexterity 1 spreads 0/1/8/0", int(brute["cognition"]) == 0
		and int(brute["dexterity"]) == 1 and int(brute["vigor"]) == 8 and int(brute["wile"]) == 0, str(brute))
	var lone: Dictionary = MonsterStats.distribute({"cognition": 0, "dexterity": 0, "vigor": 3, "wile": 0}, 20)
	TestFixtures.check(res, "level 20 vigor 3 alone spreads 1/1/11/1", int(lone["cognition"]) == 1
		and int(lone["dexterity"]) == 1 and int(lone["vigor"]) == 11 and int(lone["wile"]) == 1, str(lone))


static func _case_levels(res: Dictionary) -> void:
	TestFixtures.check(res, "5 stars score 6 per merc plus 3/8 of the party level", MonsterLevel.group_score(20, 4, 5) == 32)
	TestFixtures.check(res, "1 star is the merc count plus an eighth of the party level",
		MonsterLevel.group_score(20, 4, 1) == 7, str(MonsterLevel.group_score(20, 4, 1)))
	TestFixtures.check(res, "1 star never drops below 1", MonsterLevel.group_score(0, 0, 1) == 1)
	TestFixtures.check(res, "3 stars sit 3.9 levels per merc below 5 stars", MonsterLevel.group_score(20, 4, 3) == 16,
		str(MonsterLevel.group_score(20, 4, 3)))
	TestFixtures.check(res, "an unrolled difficulty reads as 2 stars", MonsterLevel.group_score(20, 4, 0) == 11,
		str(MonsterLevel.group_score(20, 4, 0)))
	TestFixtures.check(res, "1 star against one level 5 merc scores 2", MonsterLevel.group_score(5, 1, 1) == 2,
		str(MonsterLevel.group_score(5, 1, 1)))
	TestFixtures.check(res, "3 stars against one level 5 merc score 4", MonsterLevel.group_score(5, 1, 3) == 4,
		str(MonsterLevel.group_score(5, 1, 3)))
	TestFixtures.check(res, "a lone monster at score 1 is level 1", MonsterLevel.member_levels(1, 1) == [1],
		str(MonsterLevel.member_levels(1, 1)))
	TestFixtures.check(res, "stars clamp to 1..5 and below 0 read as 2", MonsterLevel.stars_of(0.5) == 1.0
		and MonsterLevel.stars_of(7.0) == 5.0 and MonsterLevel.stars_of(-1.0) == 2.0)
	TestFixtures.check(res, "a difficulty above 5 scores as 5 stars", MonsterLevel.group_score(20, 4, 7) == 32,
		str(MonsterLevel.group_score(20, 4, 7)))
	TestFixtures.check(res, "a difficulty below 1 scores as 1 star", MonsterLevel.group_score(20, 4, 0.5) == 7,
		str(MonsterLevel.group_score(20, 4, 0.5)))
	TestFixtures.check(res, "a difficulty below 0 scores as 2 stars", MonsterLevel.group_score(20, 4, -1) == 11,
		str(MonsterLevel.group_score(20, 4, -1)))
	TestFixtures.check(res, "a lone monster takes the score less one", MonsterLevel.member_levels(24, 1) == [23])
	TestFixtures.check(res, "a group splits the score less its count", MonsterLevel.member_levels(24, 4) == [5, 5, 5, 5])
	TestFixtures.check(res, "the first members take the remainder", MonsterLevel.member_levels(27, 4) == [6, 6, 6, 5],
		str(MonsterLevel.member_levels(27, 4)))
	TestFixtures.check(res, "a member level never drops below 1", MonsterLevel.member_levels(2, 4) == [1, 1, 1, 1])
	var exact: bool = true
	for score: int in range(2, 60):
		for n: int in range(1, 7):
			if score < 2 * n:
				continue
			var sum: int = 0
			for level: int in MonsterLevel.member_levels(score, n):
				sum += level
			exact = exact and sum + n == score
	TestFixtures.check(res, "group levels plus the count equal the score from 2 per member up", exact)
	var party: Array = [TestFixtures.monster("A", 10), TestFixtures.monster("B", 10), null]
	var def := MonsterDef.new()
	TestFixtures.check(res, "levels_for reads the party levels and count", MonsterLevel.levels_for(def, party, 5) == [19],
		str(MonsterLevel.levels_for(def, party, 5)))
	def.level_max = 3
	TestFixtures.check(res, "levels_for clamps to Level Max", MonsterLevel.levels_for(def, party, 5) == [3])
	def.level_max = -1
	def.level_min = 30
	TestFixtures.check(res, "levels_for clamps to Level Min", MonsterLevel.levels_for(def, party, 1, 3) == [30, 30, 30])
	var weak: Array = [TestFixtures.monster("C", 0)]
	def.level_min = 0
	TestFixtures.check(res, "a kind with Level Min 0 can draw level 0", MonsterLevel.levels_for(def, weak, 1, 3) == [0, 0, 0],
		str(MonsterLevel.levels_for(def, weak, 1, 3)))
	def.level_min = 1
	TestFixtures.check(res, "a kind with Level Min 1 never draws level 0",
		MonsterLevel.levels_for(def, weak, 1, 3) == [1, 1, 1], str(MonsterLevel.levels_for(def, weak, 1, 3)))
	var weights: Dictionary = {"cognition": 1, "dexterity": 1, "vigor": 2, "wile": 1}
	TestFixtures.check(res, "stat points at level 0 equal those at level 1",
		_sum(MonsterStats.distribute(weights, 0)) == _sum(MonsterStats.distribute(weights, 1)),
		"%d" % _sum(MonsterStats.distribute(weights, 0)))


#Group scores for four mercs of level 5, 20 and 40 at 1, 3 and 5 stars.
static func _case_star_table(res: Dictionary) -> void:
	var want: Dictionary = {5: [7, 16, 32], 20: [14, 38, 54], 40: [24, 68, 84]}
	for level: int in want:
		var got: Array[int] = []
		for star: int in [1, 3, 5]:
			got.append(MonsterLevel.group_score(level * 4, 4, float(star)))
		TestFixtures.check(res, "four level %d mercs score %s at 1/3/5 stars" % [level, str(want[level])],
			got == want[level], str(got))


static func _case_defend_reduction(res: Dictionary) -> void:
	var want: Dictionary = {10: [1, 6, 11], 26: [1, 14, 27]}
	for size: int in want:
		var got: Array[int] = []
		for star: int in [1, 3, 5]:
			got.append(MonsterStats.defend_reduction(float(size), float(star)))
		TestFixtures.check(res, "Size %d Defend Reduction is %s at 1/3/5 stars" % [size, str(want[size])],
			got == want[size], str(got))
	TestFixtures.check(res, "an unrolled difficulty reads as 2 stars for Defend Reduction",
		MonsterStats.defend_reduction(10.0, 0.0) == 3)
	var def := MonsterDef.new()
	def.kind = "Defend Beast"
	def.size = 10
	var got_stats: Array[int] = []
	for star: float in [1.0, 3.0, 5.0, 0.0]:
		got_stats.append(int(MonsterGenerator.generate(def, 10, star).stats.get("defend_reduction", -1)))
	TestFixtures.check(res, "the generator writes the star Defend Reduction into the monster stats",
		got_stats == [1, 6, 11, 3], str(got_stats))
	var merc: MercenaryData = TestFixtures.generated_team(1, 5)[0]
	TestFixtures.check(res, "a merc keeps Defend Reduction of size + 1",
		int(merc.stats.get("defend_reduction", -1)) == int(merc.stats.get("size", 0)) + 1,
		"dr=%s size=%s" % [merc.stats.get("defend_reduction"), merc.stats.get("size")])


static func _brute_def() -> MonsterDef:
	var def := MonsterDef.new()
	def.kind = "Cave Brute"
	def.display_name = "Brute"
	def.creature_types.append("Beast")
	def.description = "A hulking thing under the hills."
	def.trait_names.append("Tough")
	def.stat_weights = {"cognition": 0, "dexterity": 1, "vigor": 4, "wile": 0}
	def.size = 2
	def.level_max = 8
	def.movement = {"walk": false, "swim": false, "fly": true, "climb": false, "burrow": true}
	def.bonuses.append({"key": "max_vigor", "store": "max", "amount": 2})
	def.bonuses.append({"key": "maximum_hit_points", "store": "flat", "amount": 3})
	def.susceptibilities.append("state:Grappled")
	def.sleep = "nocturnal"
	def.circumstances.append(ConstCircumstances.NOTICE_COGNITION)
	return def


static func _case_generator(res: Dictionary) -> void:
	seed(4)
	var m: Monster = MonsterGenerator.generate(_brute_def(), 12)
	var s: Dictionary = m.stats
	TestFixtures.check(res, "the generator clamps the level", int(s.get("level", 0)) == 8, str(s.get("level")))
	TestFixtures.check(res, "core stats follow the spread through the stat sheet", int(s.get("vigor", -1)) == 7
		and int(s.get("dexterity", -1)) == 1 and int(s.get("cognition", -1)) == 0 and int(s.get("wile", -1)) == 0,
		"c=%s d=%s v=%s w=%s" % [s.get("cognition"), s.get("dexterity"), s.get("vigor"), s.get("wile")])
	TestFixtures.check(res, "a max bonus raises only the ceiling", int(m.max_stats.get("max_vigor", 0)) == 9,
		str(m.max_stats))
	TestFixtures.check(res, "Size seeds the size stat", int(s.get("size", 0)) == 2, str(s.get("size")))
	TestFixtures.check(res, "hit points read size, vigor and the flat bonus",
		int(s.get("maximum_hit_points", 0)) == 13 and m.current_hp == 13, "hp=%s" % s.get("maximum_hit_points"))
	TestFixtures.check(res, "pace reads size and vigor", int(s.get("pace", 0)) == 10, "pace=%s" % s.get("pace"))
	TestFixtures.check(res, "movement flags follow the def", int(s.get("fly", 0)) == 1 and int(s.get("walk", 1)) == 0
		and int(s.get("burrow", 0)) == 1 and int(s.get("swim", 1)) == 0 and m.is_flying(),
		"walk=%s fly=%s burrow=%s" % [s.get("walk"), s.get("fly"), s.get("burrow")])
	StatCalculator.refresh(m)
	TestFixtures.check(res, "movement flags survive a recalculation", int(m.stats.get("fly", 0)) == 1
		and int(m.stats.get("walk", 1)) == 0 and int(m.stats.get("burrow", 0)) == 1)
	TestFixtures.check(res, "kind, name, description and traits are stored", m.kind == "Cave Brute"
		and m.merc_name == "Brute" and m.description.begins_with("A hulking") and m.trait_names == ["Tough"]
		and m.creature_types == ["Beast"])
	TestFixtures.check(res, "resistances become passive tokens", m.passive_effects.has("susceptible:grappled"),
		str(m.passive_effects))
	TestFixtures.check(res, "sleep and circumstances are carried", m.sleep == "nocturnal"
		and bool(m.circumstance_flags.get(ConstCircumstances.NOTICE_COGNITION, false))
		and CheckSystem._circumstance_name_for_stat(m, "cognition", [ConstCircumstances.NOTICE_COGNITION] as Array[String])
		== ConstCircumstances.NOTICE_COGNITION, "%s %s" % [m.sleep, m.circumstance_flags])
	var names: Array[String] = []
	for a: ActionData in m.action_set.actions:
		names.append(a.action_name)
	TestFixtures.check(res, "the monster fights with the monster set", names.has("Monster Attack"), str(names))
	var plain := MonsterDef.new()
	plain.kind = "Plain Beast"
	var walker: Monster = MonsterGenerator.generate(plain, 0)
	TestFixtures.check(res, "a default def walks and names itself by kind", walker.merc_name == "Plain Beast"
		and int(walker.stats.get("walk", 0)) == 1 and int(walker.stats.get("fly", 1)) == 0
		and int(walker.stats.get("burrow", 1)) == 0, str(walker.stats.get("walk")))
	TestFixtures.check(res, "a default def never sleeps and holds no circumstance", walker.sleep == "none"
		and not walker.circumstance_flags.values().has(true), str(walker.circumstance_flags))


static func _case_battle_ap(res: Dictionary) -> void:
	var mon: Monster = MonsterGenerator.generate(_brute_def(), 5)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(3, 5)
	var state: BattleState = BattleState.create(mercs, [mon] as Array[Monster], TestFixtures.exterior_field())
	var merc: Battler = (state.teams[0] as Array)[0]
	TestFixtures.check(res, "a generated monster facing 3 mercs has 4 AP", mon.battle_ap == 4 and mon.max_ap() == 4,
		"ap=%d" % mon.battle_ap)
	var first: int = state.get_cost(mon, "Move Close", AutoBattle.MOVE_BASE_AP)
	state.record_action(mon, "Move Close")
	var second: int = state.get_cost(mon, "Move Close", AutoBattle.MOVE_BASE_AP)
	TestFixtures.check(res, "a generated monster move costs 1 then 2", first == 1 and second == 2,
		"first=%d second=%d" % [first, second])
	TestFixtures.check(res, "a merc keeps its stat AP and row cost", merc.max_ap() == int(merc.stats.get("action_points", 5))
		and state.get_cost(merc, "Move Close", AutoBattle.MOVE_BASE_AP) == AutoBattle.MOVE_BASE_AP)


static func _case_burrow_routing(res: Dictionary) -> void:
	var merc: MercenaryData = TestFixtures.generated_team(1, 5)[0]
	MoverRouting.set_mover_doors(merc, null, true)
	TestFixtures.check(res, "a merc never digs", MoverRouting.burrow_pace == 0)
	var digger: Monster = MonsterGenerator.generate(_brute_def(), 5)
	MoverRouting.set_burrow(digger)
	TestFixtures.check(res, "a burrowing monster digs at the burrow pace",
		MoverRouting.burrow_pace == MoverRouting.BURROW_PACE)
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a routing reset stops digging", MoverRouting.burrow_pace == 0)


#A field cut in two by a full line of rubble or of wall at LINE_X.
static func _cut_field(wall: bool) -> BattlefieldArea:
	var f: BattlefieldArea = TestFixtures.exterior_field(FIELD_DIM)
	var rubble: ObstacleData = DataManager.obstacles_by_name.get(CaveInTests.RUBBLE) as ObstacleData
	for y: int in range(FIELD_DIM):
		var cell := Vector3i(LINE_X, y, 0)
		if wall:
			TestFixtures.put(f, cell, {"cell_type": "wall", "height": 4.0})
		else:
			var cubes: Array[int] = [10, 10, 10, 10]
			TestFixtures.put(f, cell, {"size": 1, "data": rubble, "cell_type": "terrain", "rubble": true,
				"cubes": cubes, "current_hp": 10, "hp_max": 10, "height": 4.0})
	f.los_version += 1
	f.bump_path_version()
	return f


static func _path(f: BattlefieldArea, digging: bool) -> Array[Vector3i]:
	MoverRouting.set_door_penalty(0)
	if digging:
		MoverRouting.burrow_pace = MoverRouting.BURROW_PACE
	var path: Array[Vector3i] = Pathfinder.find_path(Vector3i(2, 5, 0), Vector3i(10, 5, 0), f)
	MoverRouting.set_door_penalty(0)
	return path


static func _case_burrow_paths(res: Dictionary) -> void:
	var rubble_field: BattlefieldArea = _cut_field(false)
	var walked: Array[Vector3i] = _path(rubble_field, false)
	var dug: Array[Vector3i] = _path(rubble_field, true)
	var through: bool = dug.any(func(c: Vector3i) -> bool: return c.x == LINE_X)
	TestFixtures.check(res, "a walker cannot cross a rubble line", walked.is_empty(), str(walked))
	TestFixtures.check(res, "a burrower digs through a rubble line", not dug.is_empty() and through
		and dug[dug.size() - 1] == Vector3i(10, 5, 0), str(dug))
	TestFixtures.check(res, "a walker path is the same before and after a dig", _path(rubble_field, false).is_empty())
	var wall_field: BattlefieldArea = _cut_field(true)
	TestFixtures.check(res, "a wall line stops a burrower", _path(wall_field, true).is_empty())
	TestFixtures.check(res, "rubble is ground and a wall is not", PathCost.is_burrow_cell(rubble_field,
		Vector3i(LINE_X, 0, 0)) and not PathCost.is_burrow_cell(wall_field, Vector3i(LINE_X, 0, 0))
		and not PathCost.is_burrow_cell(rubble_field, Vector3i(LINE_X, 0, 1))
		and not PathCost.is_burrow_cell(rubble_field, Vector3i(2, 0, 0)))
	var cave: BattlefieldArea = TestFixtures.cavern_room(10, 10, 3.0)
	TestFixtures.check(res, "cavern rock is ground", PathCost.is_burrow_cell(cave, Vector3i(0, 0, 0))
		and not PathCost.is_burrow_cell(cave, Vector3i(4, 4, 0)))
	MoverRouting.set_door_penalty(0)
	MoverRouting.burrow_pace = MoverRouting.BURROW_PACE
	var reach := ReachSearch.new(Vector3i(2, 5, 0), rubble_field, {}, 1.0, false, false)
	reach.ensure_all()
	MoverRouting.set_door_penalty(0)
	var ends_in_ground: bool = false
	var beyond: bool = false
	for cell: Variant in reach.result:
		var c: Vector3i = cell
		ends_in_ground = ends_in_ground or PathCost.is_burrow_cell(rubble_field, c)
		beyond = beyond or c.x > LINE_X
	TestFixtures.check(res, "a burrower reaches past the line but never stops in the ground", beyond
		and not ends_in_ground, "beyond=%s ground=%s" % [beyond, ends_in_ground])
	var walk_reach := ReachSearch.new(Vector3i(2, 5, 0), rubble_field, {}, 1.0, false, false)
	walk_reach.ensure_all()
	var walk_beyond: bool = false
	for cell: Variant in walk_reach.result:
		walk_beyond = walk_beyond or (cell as Vector3i).x > LINE_X
	TestFixtures.check(res, "a walker reach stays on its side", not walk_beyond)


#A flat bonus on a core stat moves the stat and its ceiling together, up or down.
static func _case_flat_core(res: Dictionary) -> void:
	var def := MonsterDef.new()
	def.kind = "Flat Brute"
	def.stat_weights = {"cognition": 0, "dexterity": 1, "vigor": 4, "wile": 0}
	def.bonuses.append({"key": "vigor", "store": "flat", "amount": 2})
	var up: Monster = MonsterGenerator.generate(def, 10)
	TestFixtures.check(res, "vigor 4 at level 10 with stat:vigor:+2 has vigor 10", int(up.stats.get("vigor", 0)) == 10,
		"vigor=%s max=%s" % [up.stats.get("vigor"), up.max_stats.get("max_vigor")])
	def.bonuses[0]["amount"] = -2
	var down: Monster = MonsterGenerator.generate(def, 10)
	TestFixtures.check(res, "vigor 4 at level 10 with stat:vigor:-2 has vigor 6", int(down.stats.get("vigor", 0)) == 6,
		"vigor=%s max=%s" % [down.stats.get("vigor"), down.max_stats.get("max_vigor")])


static func _case_burrow_costs(res: Dictionary) -> void:
	var f: BattlefieldArea = _cut_field(false)
	var wall_data: ObstacleData = DataManager.get_obstacle_by_name("Wall")
	var masonry := Vector3i(LINE_X + 1, 6, 0)
	TestFixtures.put(f, masonry, {"size": 4, "data": wall_data, "cell_type": "wall", "height": 3.0})
	f.los_version += 1
	f.bump_path_version()
	var open_cell := Vector3i(LINE_X - 1, 5, 0)
	var ground := Vector3i(LINE_X, 5, 0)
	MoverRouting.set_door_penalty(0)
	MoverRouting.burrow_pace = MoverRouting.BURROW_PACE
	var dig: int = PathCost.cell_pace_cost(open_cell, ground, f)
	var flown: int = PathCost.cell_pace_cost(open_cell, ground, f, {}, 1.0, true)
	var surfaced: int = PathCost.burrow_step_cost(ground, Vector3i(LINE_X + 1, 5, 0), f, 1)
	var onto_wall: int = PathCost.burrow_step_cost(Vector3i(LINE_X, 6, 0), masonry, f, 1)
	var level: int = PathCost.burrow_step_cost(open_cell, Vector3i(LINE_X - 2, 5, 0), f, 1)
	var dug: Array[Vector3i] = Pathfinder.find_path(Vector3i(2, 5, 0), Vector3i(10, 5, 0), f)
	var total: int = 0
	var ground_steps: int = 0
	for i: int in range(1, dug.size()):
		total += PathCost.cell_pace_cost(dug[i - 1], dug[i], f)
		if PathCost.is_burrow_cell(f, dug[i]):
			ground_steps += 1
	var cave: BattlefieldArea = TestFixtures.cavern_room(10, 10, 3.0)
	var rise: int = PathCost.burrow_step_cost(Vector3i(0, 4, 0), Vector3i(1, 4, 0), cave, 1)
	var cave_pace: int = PathCost.cavern_step_cost(cave, Vector3i(1, 4, 0), Vector3i(1, 4, 0), 1, 1)
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a dig into rubble costs the burrow pace", dig == MoverRouting.BURROW_PACE, str(dig))
	TestFixtures.check(res, "a flyer is not priced as a digger", flown != MoverRouting.BURROW_PACE, str(flown))
	TestFixtures.check(res, "surfacing onto open ground costs its base pace", surfaced == 1, str(surfaced))
	TestFixtures.check(res, "surfacing onto masonry is refused", onto_wall == -1, str(onto_wall))
	TestFixtures.check(res, "a step between open cells is no dig", level == PathCost.NO_DIG, str(level))
	TestFixtures.check(res, "a dungeon wall is not ground", not PathCost.is_burrow_cell(f, masonry))
	TestFixtures.check(res, "a dug path pays the burrow pace per ground cell", not dug.is_empty() and ground_steps > 0
		and total == dug.size() - 1 + ground_steps * (MoverRouting.BURROW_PACE - 1),
		"total=%d steps=%d ground=%d" % [total, dug.size() - 1, ground_steps])
	TestFixtures.check(res, "surfacing from cavern rock costs the cavern step", rise == cave_pace,
		"%d vs %d" % [rise, cave_pace])


#A size 2 burrower vaults a low Terrain obstacle at the vault cost instead of digging through it.
static func _case_burrow_vault(res: Dictionary) -> void:
	var low: ObstacleData = null
	for data: ObstacleData in DataManager.obstacles_by_name.values():
		if data != null and data.obstacle_type == "Terrain" and not data.passthrough and not data.ramp \
				and not data.is_building:
			low = data
			break
	if low == null:
		TestFixtures.check(res, "a solid Terrain obstacle exists", false)
		return
	var f: BattlefieldArea = TestFixtures.exterior_field(FIELD_DIM)
	var cell := Vector3i(6, 6, 0)
	TestFixtures.put(f, cell, {"size": 1, "data": low, "cell_type": "terrain", "height": 0.5})
	f.los_version += 1
	f.bump_path_version()
	MoverRouting.set_door_penalty(0)
	var walk: int = PathCost.cell_pace_cost(Vector3i(5, 6, 0), cell, f, {}, 1.0, false, false, 2)
	MoverRouting.burrow_pace = MoverRouting.BURROW_PACE
	var dig: int = PathCost.cell_pace_cost(Vector3i(5, 6, 0), cell, f, {}, 1.0, false, false, 2)
	MoverRouting.set_door_penalty(0)
	TestFixtures.check(res, "a low Terrain obstacle is ground", PathCost.is_burrow_cell(f, cell))
	TestFixtures.check(res, "a size 2 burrower vaults a low obstacle for 2", walk == PathCost.VAULT_COST
		and dig == PathCost.VAULT_COST, "walk=%d dig=%d" % [walk, dig])
