class_name OpponentTests
#Run: godot --headless --path . -- --opponent-tests
#OpponentGenerator: formula tokens, count and level rolls, the Mercs, template and crew branches, and the skew.

const TAG := "OpponentTests"
const AMBUSH := "Ambush"
const SKIRMISH := "Assist with the Skirmish"
const BANDIT := "Bandit Melee"
const CORE: Array[String] = ["vigor", "cognition", "wile", "dexterity"]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	ContractResourceBuilder.build_all()
	_case_difficulty_factor(res)
	_case_level_band(res)
	_case_tokens(res)
	_case_randf(res)
	_case_bad_formula(res)
	_case_floors(res)
	_case_level_order(res)
	_case_mercs_levels(res)
	_case_traditions(res)
	_case_statics_restored(res)
	_case_weighted_multiplier(res)
	_case_tradition_odds(res)
	_case_skew(res)
	_case_outputs(res)
	_case_npc_fixed_level(res)
	_case_npc_own_store(res)
	_case_crew(res)
	_case_level_wrapper(res)
	_case_enemy_team(res)
	_case_pick_filters(res)
	_case_request_for(res)
	_case_monsters(res)
	_reset_statics()
	return TestFixtures.summarize(res, "OPPONENT")


static func _reset_statics() -> void:
	MercGenerator.forced_level = -1
	MercGenerator.forced_tradition = ""
	MercGenerator.tradition_odds = {}


static func _fresh() -> void:
	_reset_statics()
	seed(12345)


#Bare mercs with a set level; PartyStats reads nothing else.
static func _party(count: int, level: float) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	for i: int in range(count):
		var m := MercenaryData.new()
		m.merc_name = "Party %d" % i
		m.stats = {"level": level}
		out.append(m)
	return out


#True when the formula gives a nonzero value within 20 evaluations.
static func _draws_apart(formula: String, ctx: Dictionary) -> bool:
	for _i: int in range(20):
		var diff: Variant = OpponentFormula.eval_formula(formula, ctx)
		if diff != null and not is_zero_approx(float(diff)):
			return true
	return false


#A request for count opponents from source against a party of four at avg level.
static func _request(source: String, count: int, avg: float, difficulty: float = 0.0) -> OpponentRequest:
	var req := OpponentRequest.new()
	req.source = source
	req.count = count
	req.party = _party(4, avg)
	req.difficulty = difficulty
	req.tag = TAG
	return req


static func _trad_name(merc: MercenaryData) -> String:
	if merc == null or merc.tradition == null:
		return "null"
	return merc.tradition.tradition_name


static func _levels(mercs: Array[MercenaryData]) -> Array[int]:
	var out: Array[int] = []
	for merc: MercenaryData in mercs:
		out.append(int(merc.stats.get("level", -1)))
	return out


static func _statics_snapshot() -> String:
	return "%s|%s|%s|%s|%s|%d|%s|%s" % [str(RollingPenalties.tradition_batch_counts),
		str(RollingPenalties.rolling_penalties), str(RollingPenalties.rolling_penalty_age),
		str(RollingPenalties.rolling_stat_penalties), str(RollingPenalties.rolling_stat_penalty_age),
		MercGenerator.forced_level, MercGenerator.forced_tradition, str(MercGenerator.tradition_odds)]


static func _case_difficulty_factor(res: Dictionary) -> void:
	_reset_statics()
	var d0: float = OpponentFormula.difficulty_factor(0.0)
	var d1: float = OpponentFormula.difficulty_factor(1.0)
	var d3: float = OpponentFormula.difficulty_factor(3.0)
	var d5: float = OpponentFormula.difficulty_factor(5.0)
	TestFixtures.check(res, "difficulty_factor spans 0.5 to 2.0",
		is_equal_approx(d1, 0.5) and is_equal_approx(d3, 1.25) and is_equal_approx(d5, 2.0),
		"D1 %.4f D3 %.4f D5 %.4f" % [d1, d3, d5])
	TestFixtures.check(res, "an unrolled difficulty reads as 1.0", is_equal_approx(d0, 1.0), "D0 %.4f" % d0)


static func _bounds_match(got: Array[float], want: Array) -> bool:
	if got.size() != want.size():
		return false
	for i: int in range(got.size()):
		if absf(got[i] - float(want[i])) > 0.0005:
			return false
	return true


static func _bounds_text(bounds: Array[float]) -> String:
	return "%.4f / %.4f / %.4f" % [bounds[0], bounds[1], bounds[2]]


static func _case_level_band(res: Dictionary) -> void:
	_fresh()
	for d: float in [1.0, 2.0, 3.0, 4.0, 5.0]:
		var bounds: Array[float] = OpponentFormula.level_band_bounds(d)
		var want_mean: float = (bounds[0] + bounds[1] + bounds[2]) / 3.0
		var low: float = 9999.0
		var high: float = -9999.0
		var total: float = 0.0
		for _i: int in range(2000):
			var draw: float = OpponentFormula.level_band(d)
			low = minf(low, draw)
			high = maxf(high, draw)
			total += draw
		var mean: float = total / 2000.0
		TestFixtures.check(res, "difficulty %.0f draws stay in band around their mean" % d,
			low >= bounds[0] - 0.0005 and high <= bounds[2] + 0.0005 and absf(mean - want_mean) <= 0.05,
			"2000 draws, %.3f to %.3f, mean %.3f against %.3f in a band of %s"
			% [low, high, mean, want_mean, _bounds_text(bounds)])
	var half_low: Array[float] = OpponentFormula.level_band_bounds(2.5)
	var half_high: Array[float] = OpponentFormula.level_band_bounds(4.5)
	TestFixtures.check(res, "a half step interpolates between the two rows",
		_bounds_match(half_low, [0.5, 1.125, 1.5]) and _bounds_match(half_high, [0.75, 1.375, 2.0]),
		"2.5 gives %s, 4.5 gives %s" % [_bounds_text(half_low), _bounds_text(half_high)])
	var unrolled: Array[float] = OpponentFormula.level_band_bounds(0.0)
	var over: Array[float] = OpponentFormula.level_band_bounds(7.0)
	var under: Array[float] = OpponentFormula.level_band_bounds(0.5)
	TestFixtures.check(res, "an unrolled difficulty reads as the row for 2 and the ends clamp",
		_bounds_match(unrolled, [0.5, 1.0, 1.5]) and _bounds_match(over, [1.0, 1.5, 2.0])
		and _bounds_match(under, [0.5, 0.75, 1.25]),
		"0.0 gives %s, 7.0 gives %s, 0.5 gives %s"
		% [_bounds_text(unrolled), _bounds_text(over), _bounds_text(under)])
	var pinned: Variant = OpponentFormula.eval_formula("level_band", {"level_band": 1.3})
	TestFixtures.check(res, "a pinned level_band beats the draw",
		pinned != null and is_equal_approx(float(pinned), 1.3), "got %s" % str(pinned))
	var drawn: Variant = OpponentFormula.eval_formula("level_band", {"difficulty": 5.0})
	TestFixtures.check(res, "the level_band token draws inside its difficulty band",
		drawn != null and float(drawn) >= 1.0 and float(drawn) <= 2.0, "got %s against 1.0 to 2.0" % str(drawn))
	var differed := _draws_apart("level_band - level_band", {"difficulty": 5.0})
	TestFixtures.check(res, "two level_band tokens in one formula draw apart", differed,
		"a nonzero difference within 20 tries" if differed else "every try gave 0")
	var tall := OpponentRequest.new()
	tall.resolved_ctx = {"average_level": 20.0, "merc_count": 4, "difficulty": 5.0}
	tall.level_formula = "party.average_level * 3"
	var capped: int = OpponentGenerator.roll_level(tall)
	tall.level_max = 45
	var capped_max: int = OpponentGenerator.roll_level(tall)
	TestFixtures.check(res, "the level cap of 40 holds over the formula and a wider level_max",
		capped == 40 and capped_max == 40, "60 gives %d, 60 with a max of 45 gives %d" % [capped, capped_max])
	var crew_req: OpponentRequest = _request("Bandit Leader, Bandit Melee", 3, 6.0)
	crew_req.fixed_level = 39
	var crew: Array[int] = _levels(OpponentGenerator.generate(crew_req))
	TestFixtures.check(res, "the leader bump stops at the level cap",
		crew.size() == 3 and crew[0] == 40 and crew[1] == 39 and crew[2] == 39,
		"levels %s; the bump asked for 43" % str(crew))


static func _case_tokens(res: Dictionary) -> void:
	_reset_statics()
	var cases: Array = [
		["party.merc_count", {"merc_count": 4}, 4.0],
		["party.average_level", {"average_level": 6.5}, 6.5],
		["bad_luck_roll", {"bad_luck_roll": 3}, 3.0],
		["difficulty_factor", {"difficulty_factor": 1.7}, 1.7],
		["difficulty_factor", {"difficulty": 5.0}, 2.0],
		["contract.difficulty", {"difficulty": 3.5}, 3.5],
		["npc.level", {"npc_level": 9}, 9.0],
	]
	for entry: Array in cases:
		var formula: String = str(entry[0])
		var ctx: Dictionary = entry[1]
		var want: float = float(entry[2])
		var got: Variant = OpponentFormula.eval_formula(formula, ctx)
		TestFixtures.check(res, "token %s read from %s" % [formula, str(ctx.keys())],
			got != null and is_equal_approx(float(got), want), "got %s, want %s" % [str(got), str(want)])


static func _case_randf(res: Dictionary) -> void:
	_fresh()
	var two: Variant = OpponentFormula.eval_formula("randf(1, 1) + randf(1, 1)", {})
	TestFixtures.check(res, "two randf calls in one formula both resolve",
		two != null and is_equal_approx(float(two), 2.0), "got %s" % str(two))
	var differed := _draws_apart("randf(0, 1000) - randf(0, 1000)", {})
	TestFixtures.check(res, "identical randf calls roll apart", differed,
		"a nonzero difference within 20 tries" if differed else "every try gave 0")
	var six: Variant = OpponentFormula.eval_formula("randf(2 * 3, 2 * 3)", {})
	TestFixtures.check(res, "randf bounds are expressions",
		six != null and is_equal_approx(float(six), 6.0), "got %s" % str(six))


static func _case_bad_formula(res: Dictionary) -> void:
	_reset_statics()
	var broken: Variant = OpponentFormula.eval_formula("max(1,", {})
	TestFixtures.check(res, "a formula that does not parse gives null", broken == null, "got %s" % str(broken))
	var blank: Variant = OpponentFormula.eval_formula("", {})
	TestFixtures.check(res, "a blank formula gives null", blank == null, "got %s" % str(blank))


static func _case_floors(res: Dictionary) -> void:
	_reset_statics()
	var zero: int = OpponentFormula.eval_count("0", {})
	var negative: int = OpponentFormula.eval_count("-3", {})
	TestFixtures.check(res, "eval_count never drops below 1", zero == 1 and negative == 1,
		"0 gives %d, -3 gives %d" % [zero, negative])
	var level: int = OpponentFormula.eval_level("-5", {})
	TestFixtures.check(res, "eval_level never drops below 0", level == 0, "-5 gives %d" % level)


static func _case_level_order(res: Dictionary) -> void:
	_reset_statics()
	var req := OpponentRequest.new()
	req.resolved_ctx = {"average_level": 0.0, "merc_count": 4, "difficulty": 0.0, "difficulty_factor": 1.0}
	req.fixed_level = 9
	req.level_formula = "3"
	req.level_min = 1
	req.level_max = 5
	var fixed: int = OpponentGenerator.roll_level(req, "4")
	TestFixtures.check(res, "a fixed level beats every formula and clamp", fixed == 9, "level %d" % fixed)
	req.fixed_level = -1
	req.level_min = -1
	req.level_max = -1
	var request_first: int = OpponentGenerator.roll_level(req, "4")
	TestFixtures.check(res, "the request formula beats the template one", request_first == 3,
		"level %d" % request_first)
	req.level_formula = ""
	var template_next: int = OpponentGenerator.roll_level(req, "4")
	TestFixtures.check(res, "the template formula beats the config one", template_next == 4,
		"level %d" % template_next)
	var config_last: int = OpponentGenerator.roll_level(req, "")
	TestFixtures.check(res, "the config formula fills in when both are blank", config_last == 1,
		"an average of 0 gives %d; a blank formula would give 0" % config_last)
	req.level_formula = "3"
	req.level_min = 5
	var raised: int = OpponentGenerator.roll_level(req, "")
	req.level_formula = "30"
	req.level_min = -1
	req.level_max = 12
	var capped: int = OpponentGenerator.roll_level(req, "")
	TestFixtures.check(res, "level_min and level_max clamp the roll", raised == 5 and capped == 12,
		"3 with a min of 5 gives %d, 30 with a max of 12 gives %d" % [raised, capped])


static func _case_mercs_levels(res: Dictionary) -> void:
	_fresh()
	var avg: float = 6.0
	var lo: int = maxi(1, int(floorf(avg * 0.5)))
	var hi: int = maxi(1, int(floorf(avg * 1.5)))
	var req: OpponentRequest = _request("Mercs", 4, avg, 3.0)
	req.resolved_ctx = OpponentGenerator.context(req)
	var low: int = 9999
	var high: int = 0
	for _i: int in range(200):
		var lvl: int = OpponentGenerator.roll_level(req)
		low = mini(low, lvl)
		high = maxi(high, lvl)
	TestFixtures.check(res, "200 Mercs level rolls stay inside the difficulty 3 band", low >= lo and high <= hi,
		"%d to %d against a band of %d to %d" % [low, high, lo, hi])
	var mercs: Array[MercenaryData] = OpponentGenerator.generate(req)
	var levels: Array[int] = _levels(mercs)
	var inside: bool = mercs.size() == 4
	for lvl: int in levels:
		if lvl < lo or lvl > hi:
			inside = false
	TestFixtures.check(res, "generated Mercs keep a level inside the difficulty 3 band", inside,
		"levels %s against a band of %d to %d" % [str(levels), lo, hi])


static func _case_traditions(res: Dictionary) -> void:
	_fresh()
	var req: OpponentRequest = _request("Mercs", 4, 6.0, 3.0)
	req.fixed_level = 3
	req.traditions.assign(["Brave", "Warrior"])
	var mercs: Array[MercenaryData] = OpponentGenerator.generate(req)
	var names: Array[String] = []
	for merc: MercenaryData in mercs:
		names.append(_trad_name(merc))
	var joined: String = ", ".join(names)
	TestFixtures.check(res, "traditions force each index and the last one repeats",
		joined == "Brave, Warrior, Warrior, Warrior", joined)
	var free: OpponentRequest = _request("Mercs", 3, 6.0, 3.0)
	free.fixed_level = 3
	var rolled: Array[MercenaryData] = OpponentGenerator.generate(free)
	var all_named: bool = rolled.size() == 3
	var rolled_names: Array[String] = []
	for merc: MercenaryData in rolled:
		if merc.tradition == null:
			all_named = false
		rolled_names.append(_trad_name(merc))
	TestFixtures.check(res, "an empty traditions list leaves the roll free",
		all_named and MercGenerator.forced_tradition == "", ", ".join(rolled_names))


static func _case_statics_restored(res: Dictionary) -> void:
	_fresh()
	var warm_a: MercenaryData = MercGenerator.generate(0)
	var warm_b: MercenaryData = MercGenerator.generate(1)
	MercGenerator.forced_level = 4
	MercGenerator.forced_tradition = "Mage"
	MercGenerator.tradition_odds = {"Mage": 10.0}
	var before: String = _statics_snapshot()
	var req: OpponentRequest = _request("Mercs", 2, 6.0, 3.0)
	req.fixed_level = 3
	req.traditions.assign(["Brave"])
	req.tradition_odds = {"Performer": 50.0}
	req.independent_traditions = true
	var mercs: Array[MercenaryData] = OpponentGenerator.generate(req)
	var after: String = _statics_snapshot()
	TestFixtures.check(res, "generate leaves the eight MercGenerator statics as it found them",
		warm_a != null and warm_b != null and mercs.size() == 2 and before == after,
		"snapshots match" if before == after else "before %s | after %s" % [before, after])
	_reset_statics()


static func _case_weighted_multiplier(res: Dictionary) -> void:
	_fresh()
	var items: Array[Dictionary] = [
		{"name": "A", "rarity": "Common"},
		{"name": "B", "rarity": "Common"},
		{"name": "C", "rarity": "Common"},
	]
	var boost: Dictionary = {"B": 100.0}
	var table: Array[Dictionary] = WeightedTable._build_table(items, {}, boost, {})
	var total: float = 0.0
	var b_pct: float = 0.0
	for entry: Dictionary in table:
		total += float(entry.get("pct", 0.0))
		if str(entry.get("name", "")) == "B":
			b_pct = float(entry.get("pct", 0.0))
	TestFixtures.check(res, "a percent multiplier leaves the table summing to 100", is_equal_approx(total, 100.0),
		"total %.4f, B %.2f%%" % [total, b_pct])
	var hits: int = 0
	for _i: int in range(2000):
		if WeightedTable.roll(items, {}, boost) == "B":
			hits += 1
	TestFixtures.check(res, "a +100% multiplier lifts its item well above a third", hits > 1000,
		"B won %d of 2000 rolls, table share %.2f%%" % [hits, b_pct])


static func _case_tradition_odds(res: Dictionary) -> void:
	_fresh()
	var req: OpponentRequest = _request("Mercs", 100, 6.0, 3.0)
	req.fixed_level = 1
	#Flat tradition boosts can leave a sibling a working share in the hundreds, so the multiplier has to dwarf it.
	req.tradition_odds = {"Performer": 1.0e9}
	req.independent_traditions = true
	var mercs: Array[MercenaryData] = OpponentGenerator.generate(req)
	var performers: int = 0
	for merc: MercenaryData in mercs:
		if _trad_name(merc) == "Performer":
			performers += 1
	#Performer is unavailable to some ancestries, so a few rolls land elsewhere whatever the multiplier.
	TestFixtures.check(res, "a huge Performer multiplier wins at least 90 of 100 independent rolls",
		mercs.size() == 100 and performers >= 90, "%d of %d are Performer" % [performers, mercs.size()])
	TestFixtures.check(res, "tradition_odds is empty again after generate", MercGenerator.tradition_odds.is_empty(),
		"odds %s" % str(MercGenerator.tradition_odds))


static func _case_skew(res: Dictionary) -> void:
	_fresh()
	var req: OpponentRequest = _request("Mercs", 3, 6.0, 3.0)
	req.fixed_level = 6
	var mercs: Array[MercenaryData] = OpponentGenerator.generate(req)
	if mercs.size() != 3:
		TestFixtures.check(res, "skew fixtures", false, "generated %d of 3 opponents" % mercs.size())
		return
	var pool_merc: MercenaryData = mercs[2]
	var ep_max: int = int(pool_merc.stats.get("maximum_endurance_points", 0))
	var ep_gap: int = pool_merc.current_ep - ep_max
	var hp_gap: int = pool_merc.current_hp - int(pool_merc.stats.get("maximum_hit_points", 0))
	var amounts: Array[int] = [1, 2, 4]
	for k: int in range(amounts.size()):
		var merc: MercenaryData = mercs[k]
		var n: int = amounts[k]
		var skew: Dictionary = {}
		var before: Dictionary = {}
		for stat: String in CORE:
			skew[stat] = n
			before[stat] = int(merc.stats.get(stat, 0))
		OpponentGenerator.apply_skew(merc, skew, TAG)
		var ok: bool = true
		var detail: Array[String] = []
		for stat: String in CORE:
			var rise: int = int(merc.stats.get(stat, 0)) - int(before[stat])
			if rise != n:
				ok = false
			detail.append("%s %d" % [stat, rise])
		TestFixtures.check(res, "a skew of %d lifts each core stat by exactly %d" % [n, n], ok,
			"%s: %s" % [merc.merc_name, ", ".join(detail)])
	var ep_max_after: int = int(pool_merc.stats.get("maximum_endurance_points", 0))
	var ep_gap_after: int = pool_merc.current_ep - ep_max_after
	var hp_gap_after: int = pool_merc.current_hp - int(pool_merc.stats.get("maximum_hit_points", 0))
	TestFixtures.check(res, "a skew raises the current pools with their maxima",
		ep_max_after > ep_max and ep_gap_after == ep_gap and hp_gap_after == hp_gap,
		"max EP %d to %d, EP gap %d to %d, HP gap %d to %d" % [ep_max, ep_max_after, ep_gap, ep_gap_after,
		hp_gap, hp_gap_after])
	var capped: MercenaryData = mercs[0]
	var max_wile: int = int(capped.max_stats.get("max_wile", 0))
	capped.stat_bonuses["wile"] = float(max_wile) + 10.0
	StatCalculator.refresh(capped)
	var at_max: int = int(capped.stats.get("wile", 0))
	OpponentGenerator.apply_skew(capped, {"wile": 2}, TAG)
	var cap_rise: int = int(capped.stats.get("wile", 0)) - at_max
	TestFixtures.check(res, "a stat already at its max still rises by the skew", cap_rise == 2,
		"wile %d at max_wile %d rose %d" % [at_max, max_wile, cap_rise])
	var scaled: MercenaryData = mercs[1]
	scaled.stat_multipliers["cognition"] = 0.5
	scaled.max_stats["max_cognition"] = 100
	StatCalculator.refresh(scaled)
	var scaled_before: int = int(scaled.stats.get("cognition", 0))
	OpponentGenerator.apply_skew(scaled, {"cognition": 4}, TAG)
	var scaled_rise: int = int(scaled.stats.get("cognition", 0)) - scaled_before
	TestFixtures.check(res, "a +50% multiplier on the stat still takes the skew exactly", scaled_rise == 4,
		"cognition %d rose %d, bonus now %.2f" % [scaled_before, scaled_rise,
		float(scaled.stat_bonuses.get("cognition", 0.0))])


static func _case_outputs(res: Dictionary) -> void:
	_fresh()
	var req: OpponentRequest = _request(BANDIT, -1, 6.0, 5.0)
	req.count_formula = "party.merc_count - 1"
	req.extra_ctx = {"bad_luck_roll": 2, "marker": "x"}
	var out: Array[MercenaryData] = OpponentGenerator.generate(req)
	var ctx: Dictionary = req.resolved_ctx
	TestFixtures.check(res, "resolved_ctx carries difficulty_factor and the extra keys",
		is_equal_approx(float(ctx.get("difficulty_factor", 0.0)), 2.0) and int(ctx.get("bad_luck_roll", 0)) == 2
		and str(ctx.get("marker", "")) == "x" and int(ctx.get("merc_count", 0)) == 4, str(ctx))
	TestFixtures.check(res, "resolved_count matches the list", req.resolved_count == 3 and out.size() == 3,
		"resolved %d, list %d" % [req.resolved_count, out.size()])
	var levels: Array[int] = _levels(out)
	TestFixtures.check(res, "rolled_levels matches the final levels", levels == req.rolled_levels,
		"list %s, rolled %s" % [str(levels), str(req.rolled_levels)])


static func _case_npc_fixed_level(res: Dictionary) -> void:
	_fresh()
	var req: OpponentRequest = _request(BANDIT, 3, 6.0)
	req.fixed_level = 7
	var levels: Array[int] = _levels(OpponentGenerator.generate(req))
	var ok: bool = levels.size() == 3
	for lvl: int in levels:
		if lvl != 7:
			ok = false
	TestFixtures.check(res, "a fixed level of 7 holds for every template opponent", ok, "levels %s" % str(levels))


#NPC bloodline and Any tradition rolls read the NPC penalty store and leave the merc batch counts alone.
static func _case_npc_own_store(res: Dictionary) -> void:
	_fresh()
	var ancestry: AncestryData = null
	for a: Variant in DataManager.ancestries.values():
		var cand: AncestryData = a as AncestryData
		if cand.possible_bloodlines.any(func(n: String) -> bool: return DataManager.bloodlines.has(n)):
			ancestry = cand
			break
	if ancestry == null:
		TestFixtures.check(res, "an ancestry with bloodlines is loaded", false, "none")
		return
	var merc_saved: Dictionary = RollingPenalties.rolling_penalties["bloodline"]
	var npc_saved: Dictionary = RollingPenalties.npc_penalties["bloodline"]
	var heavy: Dictionary = {}
	for n: String in ancestry.possible_bloodlines:
		heavy[n] = 1000.0
	var counts: Array[int] = [0, 0]
	for pass_i: int in range(2):
		RollingPenalties.rolling_penalties["bloodline"] = heavy if pass_i == 0 else {}
		RollingPenalties.npc_penalties["bloodline"] = {} if pass_i == 0 else heavy
		for _i: int in range(20):
			if GenerationSteps.roll_bloodline(ancestry, null, true) != null:
				counts[pass_i] += 1
	RollingPenalties.rolling_penalties["bloodline"] = merc_saved
	RollingPenalties.npc_penalties["bloodline"] = npc_saved
	TestFixtures.check(res, "an NPC bloodline roll ignores the merc penalties and obeys the NPC penalties",
		counts[0] > 0 and counts[1] == 0, "%s of %s: %d bloodlines under merc penalties, %d under NPC penalties"
			% [ancestry.ancestry_name, ancestry.possible_bloodlines, counts[0], counts[1]])
	var merc: MercenaryData = MercGenerator.generate(0)
	var template := NPCTemplate.new()
	template.tradition_any = true
	merc.tradition = null
	var before: String = str(RollingPenalties.tradition_batch_counts)
	NPCGenerator._npc_step_tradition(merc, template)
	var after: String = str(RollingPenalties.tradition_batch_counts)
	TestFixtures.check(res, "an NPC with Tradition Any rolls a tradition and leaves the merc batch counts alone",
		merc.tradition != null and before == after, "%s | before %s after %s" % [_trad_name(merc), before, after])


static func _case_crew(res: Dictionary) -> void:
	_fresh()
	var ambush: EventData = ContractLibrary.event(AMBUSH)
	if ambush == null:
		TestFixtures.check(res, "crew leader", false, "Ambush event did not load")
		return
	var req: OpponentRequest = _request(ambush.enemy, 5, 6.0, 3.0)
	req.tag = AMBUSH
	var crew: Array[MercenaryData] = OpponentGenerator.generate(req)
	var prefix: String = ambush.enemy.split(",")[0].strip_edges() + " "
	var ok: bool = crew.size() == 5 and crew[0].merc_name.begins_with(prefix)
	var mean: float = 0.0
	var lead: int = -1
	if crew.size() > 1:
		for i: int in range(1, crew.size()):
			mean += float(crew[i].stats.get("level", 0.0))
		mean /= float(crew.size() - 1)
		lead = int(crew[0].stats.get("level", 0))
		if float(lead) < ceilf(mean * 1.1):
			ok = false
	TestFixtures.check(res, "the first crew member leads and outranks the rest by a tenth", ok,
		"%d members, first %s at L%d against a mean of %.2f" % [crew.size(),
		crew[0].merc_name if not crew.is_empty() else "none", lead, mean])


static func _case_level_wrapper(res: Dictionary) -> void:
	_reset_statics()
	var ctx: Dictionary = {"average_level": 6.5, "merc_count": 4}
	var direct: int = OpponentFormula.eval_level("party.average_level * 2", ctx)
	TestFixtures.check(res, "eval_level doubles the party average level", direct == 13, "got %d" % direct)


static func _case_enemy_team(res: Dictionary) -> void:
	_fresh()
	var skirmish: EventData = ContractLibrary.event(SKIRMISH)
	if skirmish == null:
		TestFixtures.check(res, "EnemyTeamBuilder Mercs event", false, "%s did not load" % SKIRMISH)
		return
	var contract_run := ContractRun.new()
	contract_run.contract = ContractLibrary.contract_type("Military")
	contract_run.team = _party(3, 5.0)
	var mercs: Array[MercenaryData] = EnemyTeamBuilder.build_mercs(skirmish, contract_run, 0)
	var names: Array[String] = []
	for merc: MercenaryData in mercs:
		names.append(_trad_name(merc))
	var joined: String = ", ".join(names)
	TestFixtures.check(res, "EnemyTeamBuilder gives a Mercs event Brave then Warrior",
		joined == "Brave, Warrior, Warrior, Warrior, Warrior", joined)
	TestFixtures.check(res, "EnemyTeamBuilder leaves the MercGenerator statics clear",
		MercGenerator.forced_level == -1 and MercGenerator.forced_tradition == ""
		and MercGenerator.tradition_odds.is_empty(),
		"forced_level %d forced_tradition '%s' odds %s"
		% [MercGenerator.forced_level, MercGenerator.forced_tradition, str(MercGenerator.tradition_odds)])


static func _case_request_for(res: Dictionary) -> void:
	var skirmish: EventData = ContractLibrary.event(SKIRMISH)
	if skirmish == null:
		TestFixtures.check(res, "request_for matches build", false, "%s did not load" % SKIRMISH)
		return
	var contract_run := ContractRun.new()
	contract_run.contract = ContractLibrary.contract_type("Military")
	contract_run.team = _party(3, 5.0)
	var req: OpponentRequest = EnemyTeamBuilder.request_for(skirmish, contract_run.living_team(),
		contract_run.contract, contract_run.difficulty(), contract_run.event_config(), 2)
	var config: ContractConfig = ContractLibrary.config()
	var want_traditions: Array[String] = [config.enemy_odd_tradition, config.enemy_tradition]
	var ok: bool = (req.source == skirmish.enemy and req.count_formula == skirmish.enemy_counter
		and req.difficulty == contract_run.difficulty() and req.contract_level == contract_run.contract.contract_level
		and req.tag == skirmish.event_name and req.traditions == want_traditions
		and int(req.extra_ctx.get("bad_luck_roll", -1)) == 2 and req.party.size() == contract_run.living_team().size())
	TestFixtures.check(res, "request_for matches build", ok, "source %s count %s level %d tag %s traditions %s"
		% [req.source, req.count_formula, req.contract_level, req.tag, str(req.traditions)])


#A monster kind through the request: count and count formula, def formula, the request clamp, then the def clamps.
static func _case_monsters(res: Dictionary) -> void:
	var def := MonsterDef.new()
	def.kind = "Test Wolf"
	def.display_name = "Wolf"
	def.creature_types.append("Beast")
	def.level_min = 3
	def.level_max = 6
	var req := OpponentRequest.new()
	req.party = _party(2, 5.0)
	req.count = 3
	req.fixed_level = 9
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pack: Array[Monster] = OpponentGenerator.generate_monsters(req, def, rng)
	var named: bool = true
	for m: Monster in pack:
		named = named and m.merc_name == "Wolf" and Array(m.creature_types) == ["Beast"]
	TestFixtures.check(res, "monster request builds its count", pack.size() == 3 and req.resolved_count == 3 and named,
		"size %d" % pack.size())
	TestFixtures.check(res, "monster level takes the def maximum", req.rolled_levels == [6, 6, 6]
		and int(pack[0].stats.get("level", 0)) == 6, str(req.rolled_levels))
	req.fixed_level = 1
	pack = OpponentGenerator.generate_monsters(req, def, rng)
	TestFixtures.check(res, "monster level takes the def minimum", req.rolled_levels == [3, 3, 3], str(req.rolled_levels))
	var full: bool = true
	for m: Monster in pack:
		full = full and m.current_hp > 0 and m.current_hp == int(m.stats.get("maximum_hit_points", 0))
	TestFixtures.check(res, "monsters start at full hit points", full)
	TestFixtures.check(res, "monsters carry their kind set", pack[0].action_set == def.action_set()
		and pack[0].action_set != ActionSheet.default_set())
	TestFixtures.check(res, "a missing def builds no monsters", OpponentGenerator.generate_monsters(req, null).is_empty())
	req.fixed_level = -1
	req.level_formula = "4"
	OpponentGenerator.generate_monsters(req, def, rng)
	TestFixtures.check(res, "the request formula sets the monster level", req.rolled_levels == [4, 4, 4],
		str(req.rolled_levels))
	req.level_formula = "9"
	req.level_min = 4
	req.level_max = 5
	OpponentGenerator.generate_monsters(req, def, rng)
	TestFixtures.check(res, "the request clamp applies to the request formula", req.rolled_levels == [5, 5, 5],
		str(req.rolled_levels))
	req.level_min = 1
	req.level_max = 2
	OpponentGenerator.generate_monsters(req, def, rng)
	TestFixtures.check(res, "the def clamp applies after the request clamp", req.rolled_levels == [3, 3, 3],
		str(req.rolled_levels))
	req.count = -1
	req.count_formula = "party.merc_count - 1"
	pack = OpponentGenerator.generate_monsters(req, def, rng)
	TestFixtures.check(res, "a monster count formula resolves on the party", req.resolved_count == 1 and pack.size() == 1,
		"resolved %d size %d" % [req.resolved_count, pack.size()])
	req.count = 0
	TestFixtures.check(res, "a zero count builds no monsters", OpponentGenerator.generate_monsters(req, def).is_empty())
	var open_def := MonsterDef.new()
	open_def.kind = "Test Bear"
	var star_req := OpponentRequest.new()
	star_req.party = _party(4, 5.0)
	star_req.count = 1
	star_req.difficulty = 5.0
	OpponentGenerator.generate_monsters(star_req, open_def, rng)
	TestFixtures.check(res, "5 stars against 4 mercs of combined level 20 give a lone monster level 31",
		star_req.rolled_levels == [31], str(star_req.rolled_levels))
	star_req.count = 4
	OpponentGenerator.generate_monsters(star_req, open_def, rng)
	TestFixtures.check(res, "a star group of 4 shares the score", star_req.rolled_levels == [7, 7, 7, 7],
		str(star_req.rolled_levels))
	star_req.level_max = 4
	OpponentGenerator.generate_monsters(star_req, open_def, rng)
	TestFixtures.check(res, "the request clamp applies to star levels", star_req.rolled_levels == [4, 4, 4, 4],
		str(star_req.rolled_levels))
	star_req.level_max = -1
	star_req.count = 1
	star_req.difficulty = 1.0
	OpponentGenerator.generate_monsters(star_req, open_def, rng)
	TestFixtures.check(res, "1 star against 4 mercs of combined level 20 gives a lone monster level 6",
		star_req.rolled_levels == [6], str(star_req.rolled_levels))
	var sized_def := MonsterDef.new()
	sized_def.kind = "Test Ox"
	sized_def.size = 26
	var dr: Array[int] = []
	for star: float in [1.0, 3.0, 5.0]:
		star_req.difficulty = star
		var built: Array[Monster] = OpponentGenerator.generate_monsters(star_req, sized_def, rng)
		dr.append(int(built[0].stats.get("defend_reduction", -1)) if built.size() == 1 else -1)
	TestFixtures.check(res, "the request stars reach the monster Defend Reduction", dr == [1, 14, 27], str(dr))
	var top_req := OpponentRequest.new()
	top_req.party = _party(4, 40.0)
	top_req.count = 1
	top_req.difficulty = 5.0
	TestFixtures.check(res, "5 stars against 4 level 40 mercs score 84 with no monster level cap",
		MonsterLevel.group_score(160, 4, 5.0) == 84 and OpponentGenerator.star_levels(top_req, open_def, 1) == [83],
		str(OpponentGenerator.star_levels(top_req, open_def, 1)))
	var top: Array[Monster] = OpponentGenerator.generate_monsters(top_req, open_def, rng)
	TestFixtures.check(res, "a monster built above level 40 keeps its level", top_req.rolled_levels == [83]
		and int(top[0].stats.get("level", 0)) == 83 and top[0].current_hp > 0, str(top_req.rolled_levels))
	top_req.level_formula = "party.average_level * 3"
	OpponentGenerator.generate_monsters(top_req, open_def, rng)
	TestFixtures.check(res, "a monster level formula is not capped at 40", top_req.rolled_levels == [120],
		str(top_req.rolled_levels))
	var merc_req: OpponentRequest = _request("Bandit Melee", 1, 40.0)
	merc_req.level_formula = "party.average_level * 3"
	var merc_levels: Array[int] = _levels(OpponentGenerator.generate(merc_req))
	TestFixtures.check(res, "merc-built opponents stay at the level cap",
		merc_levels == [OpponentGenerator.LEVEL_CAP], str(merc_levels))


#Sheet rows cloned from the live first row with the name, types, band and Habitat replaced.
static func _pick_rows() -> Array[Dictionary]:
	var base: Dictionary = TsvReader.load_header_rows(MonsterSheet.PATH)[0]
	var out: Array[Dictionary] = []
	for cells: Array in [["Low Beast", "Beast", "1", "5", ""], ["Mid Beast", "Beast", "10", "20", ""],
			["Low Plant", "Plant", "1", "5", "Forest"], ["High Beast", "Beast", "30", "40", "Desert"]]:
		var row: Dictionary = base.duplicate()
		row["Name"] = cells[0]
		row["Types"] = cells[1]
		row["Level Min"] = cells[2]
		row["Level Max"] = cells[3]
		row["Habitat"] = cells[4]
		row["Form"] = ""
		out.append(row)
	return out


static func _pool_names(req: OpponentRequest) -> String:
	var names: Array[String] = []
	for def: MonsterDef in OpponentGenerator.pick_pool(req):
		names.append(def.kind)
	return ", ".join(names)


static func _pick_req(type_name: String, level: int) -> OpponentRequest:
	var req := OpponentRequest.new()
	req.wants_monster = true
	req.monster_type = type_name
	req.fixed_level = level
	return req


static func _case_pick_filters(res: Dictionary) -> void:
	var loaded: bool = MonsterSheet.load_rows(MonsterSheet.COLUMNS, _pick_rows(), "pick rows", false)
	TestFixtures.check(res, "pick rows load", loaded and MonsterSheet.defs().size() == 4, str(MonsterSheet.errors()))
	TestFixtures.check(res, "the pick keeps the kinds whose band holds the level",
		_pool_names(_pick_req("Beast", 12)) == "Mid Beast", _pool_names(_pick_req("Beast", 12)))
	TestFixtures.check(res, "with no band holding the level the nearest kinds from either side form the pool",
		_pool_names(_pick_req("Beast", 25)) == "Mid Beast, High Beast", _pool_names(_pick_req("Beast", 25)))
	var forest: OpponentRequest = _pick_req("Beast", 35)
	forest.habitat_names.assign(["forest"])
	TestFixtures.check(res, "a Habitat naming no location name drops the kind; blank Habitat matches",
		_pool_names(forest) == "Mid Beast", _pool_names(forest))
	var indoor: OpponentRequest = _pick_req(ContractTarget.PICK_ALL, 3)
	TestFixtures.check(res, "an all request at a level draws every kind in band",
		_pool_names(indoor) == "Low Beast, Low Plant", _pool_names(indoor))
	indoor.exclude_types.assign(EnemyTeamBuilder.INDOOR_EXCLUDE)
	TestFixtures.check(res, "the exclude field drops Plant kinds", _pool_names(indoor) == "Low Beast", _pool_names(indoor))
	TestFixtures.check(res, "the empty-pool test is level-free",
		OpponentGenerator.monster_defs(_pick_req(ContractTarget.PICK_ALL, 99)).size() == 4)
	var named: OpponentRequest = _pick_req("", 3)
	named.monster_name = "High Beast"
	named.habitat_names.assign(["Forest"])
	TestFixtures.check(res, "a named kind skips the level and Habitat tests", _pool_names(named) == "High Beast",
		_pool_names(named))
	TestFixtures.check(res, "Dungeon and Interior maps are indoor, open maps are not",
		EnemyTeamBuilder.indoor_map("Dungeon") and EnemyTeamBuilder.indoor_map("Interior: Tavern")
		and not EnemyTeamBuilder.indoor_map("") and not EnemyTeamBuilder.indoor_map("Open"))
	TestFixtures.check(res, "no location gives no habitat names", EnemyTeamBuilder.habitat_names(null, null).is_empty())
	var pack: OpponentRequest = _pick_req("Beast", -1)
	pack.count = -1
	pack.count_formula = "3"
	var built: Array[Battler] = OpponentGenerator.generate_battlers(pack, TestFixtures.rng(7))
	TestFixtures.check(res, "the pack count is read before the pick and kept", built.size() == 3
		and pack.resolved_count == 3 and not pack.count_resolved, "%d built, resolved %d" % [built.size(), pack.resolved_count])
	var top: int = MonsterLevel.group_top_level(TestFixtures.generated_team(3, 10), 3.0, 2)
	var levels: Array[int] = MonsterLevel.member_levels(MonsterLevel.group_score(30, 3, 3.0), 2, 0)
	TestFixtures.check(res, "the group helper gives the top member level", top == levels.max() and top > 0,
		"%d vs %s" % [top, str(levels)])
	MonsterSheet.reset()
