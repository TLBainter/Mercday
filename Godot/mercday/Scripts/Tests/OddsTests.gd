class_name OddsTests

#OddsEstimator: the formula mean, the battle model, the mishap product, the clamp and the band.
#Run: godot --headless --path . -- --odds-tests

const FORMULA_EVENT := "Identify the Killer"
const BATTLE_EVENT := "Battle"
const BATTLE_MISHAP := "Tavern Brawl"
const COMPETITION_EVENT := "Competition"
const LORE := "Odds Test Lore"
const LORE_PCT := 20.0
const CHECK_CONTRACT := "Cat Stuck in Tree!"
const BANDIT_EVENT := "Fight Bandits"
const CHASE_EVENT := "Chase"
const TIMELINE_TWO_FAILS := "a=check:Get Cat from Tree fail ; b=check:Get Cat from Tree fail"
const TIMELINE_BRANCH := "a=check:Get Cat from Tree ; b=check:Get Cat from Tree if a.success fail ; c=check:Get Cat from Tree if a.failure fail ; d=check:Get Cat from Tree fail"
const TIMELINE_LEADER := "a=check:Get Cat from Tree role=Leader fail ; b=check:Get Cat from Tree fail"
const TIMELINE_DRIVER := "a=check:Get Cat from Tree role=Driver fail ; b=check:Get Cat from Tree fail"
const TIMELINE_BROKEN := "a=event:Fight Bandits"
const SEED_EXTEND := 7717
const SEED_BATTLE := 31


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	ContractResourceBuilder.build_all()
	_case_formula_primary(res)
	_case_battle_strength(res)
	_case_mishap_product(res)
	_case_mishap_pool(res)
	_case_clamp(res)
	_case_for_contract(res)
	_case_no_mutation(res)
	_case_band(res)
	_case_competition(res)
	_case_competition_stacking(res)
	_case_formula_over_hundred(res)
	_case_majority(res)
	_case_from_scratch(res)
	_case_net_moves(res)
	_case_no_ceiling(res)
	_case_flagged_mishap(res)
	_case_check_math(res)
	_case_check_contract(res)
	_case_check_difficulty(res)
	_case_check_area(res)
	_case_monster_dice(res)
	_case_counter_factor(res)
	_case_chase(res)
	_case_timeline(res)
	_case_extend(res)
	_case_rng(res)
	_case_enemy_unit(res)
	_case_contract_seed(res)
	_case_respite_triggers(res)
	CampaignClock.reset()
	return TestFixtures.summarize(res, "ODDS")


static func _team(size: int, level: int) -> Array[MercenaryData]:
	var team: Array[MercenaryData] = TestFixtures.generated_team(size, level)
	GuildRoster.set_roster(team)
	return team


#A team drawn from the battle seed, so a weak and a strong team compare the same way on every run.
static func _seeded_team(size: int, level: int) -> Array[MercenaryData]:
	TestFixtures.reset_generator_rolls()
	seed(SEED_BATTLE)
	return _team(size, level)


static func _uids(team: Array[MercenaryData]) -> Array[int]:
	var out: Array[int] = []
	for merc: MercenaryData in team:
		out.append(merc.merc_uid)
	return out


static func _contract(type_name: String, primary: String, mishaps: Array[String], level: int,
		difficulty: float, max_mercs: int) -> ContractData:
	var contract: ContractData = ContractLibrary.contract_type(type_name)
	if contract == null:
		return null
	contract.assigned_primary_event = primary
	contract.rolled_mishaps.assign(mishaps)
	#These cases price only the rolled mishaps; the unrolled pool has its own case.
	contract.mishap_pool.clear()
	contract.contract_level = level
	contract.difficulty = difficulty
	contract.max_mercs = max_mercs
	contract.reward_notes = 100
	contract.status = "Draft"
	return contract


#The mean of the team's raw event values, exactly as FormulaEventResolver builds its target.
static func _expected_formula(contract: ContractData, team: Array[MercenaryData]) -> float:
	var event: EventData = ContractLibrary.event(contract.assigned_primary_event)
	var record: Dictionary = ContractModifiers.apply(contract, team)
	var total: float = 0.0
	for merc: MercenaryData in team:
		var value: float = float(OverallSuccess.for_merc(contract, team, merc, event)["value"])
		value += FormulaEventResolver.evaluate(event.success_formula, merc)
		total += value
	ContractModifiers.revert(record)
	return total / float(team.size())


static func _case_formula_primary(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3, 8)
	for merc: MercenaryData in team:
		merc.stats["base_success_chance"] = 40.0
		merc.stats["investigate"] = 25.0
	var contract: ContractData = _contract("Investigate", FORMULA_EVENT, [], 8, 2.0, 3)
	if contract == null:
		TestFixtures.check(res, "formula_primary", false, "Investigate contract did not load")
		return
	var model: OddsModel = OddsEstimator.prepare(contract, team)
	var got: int = OddsEstimator.odds(model, _uids(team))
	var mean: float = _expected_formula(contract, team)
	var want: int = clampi(int(roundf(clampf(mean / 100.0, 0.0, 1.0)
		* OddsEstimator.band_factor(model, _uids(team)) * 100.0)),
		OddsEstimator.MIN_ODDS, OddsEstimator.MAX_ODDS)
	TestFixtures.check(res, "formula_mean", got == want, "odds %d expected %d from mean %.2f" % [got, want, mean])
	TestFixtures.check(res, "formula_mean_not_zero", mean > 0.0, "mean %.2f" % mean)
	TestFixtures.check(res, "formula_kind", model.events.size() == 1
		and String(model.events[0]["kind"]) == OddsModel.KIND_FORMULA,
		"events %d" % model.events.size())


static func _case_battle_strength(res: Dictionary) -> void:
	var names: Array[Dictionary] = NameGenerator.take_recent()
	var weak: Array[MercenaryData] = _seeded_team(3, 2)
	var contract_a: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 3.0, 3)
	var low: int = OddsEstimator.for_contract(contract_a, weak)
	var strong: Array[MercenaryData] = _seeded_team(3, 25)
	NameGenerator.put_recent(names)
	var contract_b: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 3.0, 3)
	var high: int = OddsEstimator.for_contract(contract_b, strong)
	TestFixtures.check(res, "battle_stronger_team_wins_more", high > low,
		"level 25 team %d, level 2 team %d" % [high, low])
	var model: OddsModel = OddsEstimator.prepare(contract_b, strong)
	TestFixtures.check(res, "battle_kind", model.events.size() == 1
		and String(model.events[0]["kind"]) == OddsModel.KIND_BATTLE, "events %d" % model.events.size())
	var power: Dictionary = model.events[0]["enemy_power"] as Dictionary
	TestFixtures.check(res, "battle_power_per_size", power.size() == 3 and float(power[3]) > float(power[1]),
		"sizes %d" % power.size())
	TestFixtures.check(res, "battle_power_null_is_zero", OddsEstimator.battle_power(null) == 0.0, "not zero")
	OddsEstimator.clear_unit_cache()
	var frail: float = _crew_chance(_fixed_team("Odds Weak", 3,
		{"dexterity": 2.0, "vigor": 2.0, "maximum_hit_points": 12.0}, true))
	var crew: Array[MercenaryData] = _fixed_team("Odds Power", 3,
		{"dexterity": 4.0, "vigor": 4.0, "maximum_hit_points": 30.0}, true)
	var at_ten: float = _crew_chance(crew)
	TestFixtures.check(res, "battle_stronger_stats_win_more", at_ten > frail,
		"strong %.4f, weak %.4f" % [at_ten, frail])
	crew = _fixed_team("Odds Level", 3, {"dexterity": 4.0, "vigor": 4.0, "maximum_hit_points": 30.0, "level": 10.0}, true)
	at_ten = _crew_chance(crew)
	for merc: MercenaryData in crew:
		merc.stats["level"] = 20.0
	var at_twenty: float = _crew_chance(crew)
	TestFixtures.check(res, "battle_level_is_a_light_touch", at_twenty >= at_ten and at_twenty <= at_ten * 1.5,
		"level 20 %.4f, level 10 %.4f" % [at_twenty, at_ten])
	var hitter: float = OddsEstimator.battle_power(TestFixtures.fixed_merc("Hitter", {}, true))
	var floor_power: float = OddsEstimator.battle_power(TestFixtures.fixed_merc("Floor"))
	TestFixtures.check(res, "fixed_combat_merc_hits", hitter > floor_power
		and absf(floor_power - OddsEstimator.POWER_MIN * (1.0 + 0.02 * 5.0)) < 0.0001,
		"hitter %.4f, floor %.4f" % [hitter, floor_power])
	var merc: MercenaryData = TestFixtures.generated_team(1, 10)[0]
	merc.equipped_weapon = null
	merc.inventory.clear()
	var bare: float = OddsEstimator.battle_power(merc)
	var armed: WeaponData = _dice_weapon()
	merc.equipped_weapon = armed
	var held: float = OddsEstimator.battle_power(merc)
	TestFixtures.check(res, "battle_power_reads_the_weapon", armed != null and bare < held,
		"unarmed %.3f, armed %.3f" % [bare, held])


#Battle chance of this team on a fresh level 10 contract; the cached enemy unit keeps the enemy fixed between calls.
static func _crew_chance(team: Array[MercenaryData]) -> float:
	var model: OddsModel = OddsEstimator.prepare(_contract("Military", BATTLE_EVENT, [], 10, 3.0, 3), team)
	return OddsEstimator.chance(model, _uids(team))


#Adds amount to the attack stats and maximum hit points battle_power reads; accuracy stays as it was.
static func _boost(merc: MercenaryData, amount: int) -> void:
	for key: String in ["dexterity", "vigor", "maximum_hit_points"]:
		merc.stats[key] = int(merc.stats.get(key, 0)) + amount


#The loaded weapon with the most damage dice.
static func _dice_weapon() -> WeaponData:
	var best: WeaponData = null
	var most: int = 0
	for item: Variant in DataManager.weapons.values():
		var weapon: WeaponData = item as WeaponData
		if weapon == null:
			continue
		var parsed: Dictionary = AttackSystem.parse_damage_formula(weapon.damage_formula_1)
		if not bool(parsed["is_todo"]) and int(parsed["num_dice"]) > most:
			best = weapon
			most = int(parsed["num_dice"])
	return best


static func _case_mishap_product(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3, 10)
	var plain: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 3.0, 3)
	var base: int = OddsEstimator.for_contract(plain, team)
	var fights: ContractData = _contract("Military", BATTLE_EVENT, [BATTLE_MISHAP], 10, 3.0, 3)
	var after: int = OddsEstimator.for_contract(fights, team)
	TestFixtures.check(res, "mishap_battle_lowers_odds", after < base,
		"with a battle mishap %d, without %d" % [after, base])
	var quiet: ContractData = _contract("Military", BATTLE_EVENT, [FORMULA_EVENT], 10, 3.0, 3)
	var same: int = OddsEstimator.for_contract(quiet, team)
	TestFixtures.check(res, "mishap_non_battle_ignored", same == base,
		"with a formula mishap %d, without %d" % [same, base])


#Nothing rolled yet: the pool prices as (1 - c) * no mishap + c * one pool mishap, c the team's global chance.
static func _case_mishap_pool(res: Dictionary) -> void:
	MishapTally.reset()
	var team: Array[MercenaryData] = _team(3, 10)
	for merc: MercenaryData in team:
		merc.stats["luck"] = 0.0
	var uids: Array[int] = _uids(team)
	var none: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 3.0, 3)
	var p_none: float = OddsEstimator.chance(OddsEstimator.prepare(none, team), uids)
	var rolled: ContractData = _contract("Military", BATTLE_EVENT, [BATTLE_MISHAP], 10, 3.0, 3)
	var p_rolled: float = OddsEstimator.chance(OddsEstimator.prepare(rolled, team), uids)
	var pooled: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 3.0, 3)
	pooled.mishap_pool.assign([BATTLE_MISHAP])
	var model: OddsModel = OddsEstimator.prepare(pooled, team)
	var p_pool: float = OddsEstimator.chance(model, uids)
	var c: float = MishapTally.chance_of(3, 0.0) / 100.0
	TestFixtures.check(res, "mishap_pool_between", p_rolled < p_pool and p_pool < p_none
		and _near(p_pool, (1.0 - c) * p_none + c * p_rolled),
		"rolled %.6f pool %.6f none %.6f c %.3f" % [p_rolled, p_pool, p_none, c])
	MishapTally.accrued = 100.0
	var p_capped: float = OddsEstimator.chance(model, uids)
	TestFixtures.check(res, "mishap_pool_capped", _near(p_capped, 0.6 * p_none + 0.4 * p_rolled),
		"capped %.6f want %.6f" % [p_capped, 0.6 * p_none + 0.4 * p_rolled])
	MishapTally.reset()


static func _case_clamp(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(1, 1)
	var hopeless: ContractData = _contract("Military", BATTLE_EVENT, [BATTLE_MISHAP, BATTLE_MISHAP], 40, 5.0, 1)
	var low: int = OddsEstimator.for_contract(hopeless, team)
	TestFixtures.check(res, "clamp_low", low >= OddsEstimator.MIN_ODDS and low <= OddsEstimator.MAX_ODDS,
		"odds %d" % low)
	var elite: Array[MercenaryData] = _team(4, 40)
	var easy: ContractData = _contract("Military", BATTLE_EVENT, [], 1, 0.5, 4)
	var high: int = OddsEstimator.for_contract(easy, elite)
	TestFixtures.check(res, "clamp_high", high <= OddsEstimator.MAX_ODDS and high > low,
		"elite %d hopeless %d" % [high, low])
	var model: OddsModel = OddsEstimator.prepare(easy, elite)
	var none: Array[int] = []
	TestFixtures.check(res, "clamp_empty_team", OddsEstimator.odds(model, none) == OddsEstimator.MIN_ODDS,
		"odds %d" % OddsEstimator.odds(model, none))


static func _case_for_contract(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3, 12)
	var contract: ContractData = _contract("Military", BATTLE_EVENT, [BATTLE_MISHAP], 12, 2.5, 3)
	var model: OddsModel = OddsEstimator.prepare(contract, team)
	var split: int = OddsEstimator.odds(model, _uids(team))
	var whole: int = OddsEstimator.for_contract(contract, team)
	TestFixtures.check(res, "prepare_matches_for_contract", split == whole,
		"prepare %d for_contract %d" % [split, whole])
	var ranked: Array[MercenaryData] = team.duplicate()
	ranked.sort_custom(func(a: MercenaryData, b: MercenaryData) -> bool:
		return OddsEstimator.battle_power(a) < OddsEstimator.battle_power(b))
	var pair: Array[int] = [ranked[0].merc_uid, ranked[1].merc_uid]
	var two: int = OddsEstimator.odds(model, pair)
	TestFixtures.check(res, "smaller_team_lower_odds", two <= split, "two %d three %d" % [two, split])


static func _case_no_mutation(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3, 9)
	var before: Array[Dictionary] = []
	for merc: MercenaryData in team:
		before.append(merc.stats.duplicate(true))
	var contract: ContractData = _contract("Military", BATTLE_EVENT, [BATTLE_MISHAP], 9, 3.0, 3)
	OddsEstimator.for_contract(contract, team)
	var drift: Array[String] = []
	for index: int in range(team.size()):
		var merc: MercenaryData = team[index]
		var was: Dictionary = before[index]
		for key: Variant in was:
			if typeof(was[key]) != TYPE_FLOAT and typeof(was[key]) != TYPE_INT:
				continue
			if absf(float(merc.stats.get(key, 0.0)) - float(was[key])) >= 0.0001:
				drift.append("%s %s" % [merc.merc_name, str(key)])
	TestFixtures.check(res, "no_stat_changed", drift.is_empty(), TestFixtures.detail(drift, team.size(), "merc"))
	var flags: bool = true
	for merc: MercenaryData in team:
		if merc.on_contract:
			flags = false
	TestFixtures.check(res, "no_contract_flag_set", flags, "a merc was marked on contract")


static func _case_band(res: Dictionary) -> void:
	var contract: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 0.5, 4)
	TestFixtures.check(res, "band_floor_low_difficulty", absf(OddsEstimator.band_floor(contract) - 7.5) < 0.001,
		"floor %.3f" % OddsEstimator.band_floor(contract))
	contract.difficulty = 5.0
	TestFixtures.check(res, "band_floor_high_difficulty", absf(OddsEstimator.band_floor(contract) - 10.0) < 0.001,
		"floor %.3f" % OddsEstimator.band_floor(contract))
	contract.contract_level = 0
	TestFixtures.check(res, "band_floor_unlevelled", OddsEstimator.band_floor(contract) == 0.0,
		"floor %.3f" % OddsEstimator.band_floor(contract))
	var under: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 5.0, 3)
	var team: Array[MercenaryData] = _team(3, 5)
	var model: OddsModel = OddsEstimator.prepare(under, team)
	var factor: float = OddsEstimator.band_factor(model, _uids(team))
	TestFixtures.check(res, "band_factor_under", absf(factor - OddsEstimator.BAND_FLOOR) < 0.001, "factor %.4f" % factor)
	var one_under: Array[MercenaryData] = _team(3, 9)
	var one: float = OddsEstimator.band_factor(OddsEstimator.prepare(under, one_under), _uids(one_under))
	TestFixtures.check(res, "band_factor_one_under", absf(one - 0.81) < 0.001, "factor %.4f" % one)
	var far_under: Array[MercenaryData] = _team(3, 1)
	var far: float = OddsEstimator.band_factor(OddsEstimator.prepare(under, far_under), _uids(far_under))
	TestFixtures.check(res, "band_factor_capped", far == OddsEstimator.BAND_FLOOR, "factor %.4f" % far)
	var at_band: Array[MercenaryData] = _team(3, 10)
	var model_b: OddsModel = OddsEstimator.prepare(under, at_band)
	TestFixtures.check(res, "band_factor_at", OddsEstimator.band_factor(model_b, _uids(at_band)) == 1.0,
		"factor %.4f" % OddsEstimator.band_factor(model_b, _uids(at_band)))


static func _case_competition(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3, 10)
	var contract: ContractData = _contract("Entertain", COMPETITION_EVENT, [], 10, 2.0, 3)
	if contract == null:
		TestFixtures.check(res, "competition_odds", false, "Entertain contract did not load")
		return
	var model: OddsModel = OddsEstimator.prepare(contract, team)
	TestFixtures.check(res, "competition_kind", model.events.size() == 1
		and String(model.events[0]["kind"]) == OddsModel.KIND_COMPETITION,
		"kind %s" % String(model.events[0]["kind"]) if not model.events.is_empty() else "no events")
	var got: int = OddsEstimator.odds(model, _uids(team))
	TestFixtures.check(res, "competition_odds", got >= OddsEstimator.MIN_ODDS and got <= OddsEstimator.MAX_ODDS,
		"odds %d" % got)
	var rows: int = 0
	for kind: String in CompetitionResolver.CHECK_KINDS:
		if ContractLibrary.event(CompetitionResolver.ROW_PREFIX + kind) != null:
			rows += 1
	var defs: Array[Dictionary] = OddsEstimator.competition_defs(
		ContractLibrary.event(COMPETITION_EVENT))
	TestFixtures.check(res, "competition_defs_count", defs.size() == rows,
		"defs %d for %d rows" % [defs.size(), rows])
	var marked: int = 0
	for check_def: Dictionary in defs:
		if String(check_def.get("formula", "")).strip_edges() == COMPETITION_EVENT:
			marked += 1
	TestFixtures.check(res, "competition_defs_formula", marked == 0,
		"%d defs still carry the marker formula" % marked)
	var primary: EventData = ContractLibrary.event(COMPETITION_EVENT)
	var lead: String = primary.knowledges[0] if not primary.knowledges.is_empty() else ""
	var first_ok: int = 0
	for check_def: Dictionary in defs:
		var known: Array = check_def.get("knowledges", [])
		if lead == "" or (not known.is_empty() and String(known[0]) == lead):
			first_ok += 1
	TestFixtures.check(res, "competition_defs_knowledges", first_ok == defs.size(),
		"%d of %d defs lead with the primary knowledge" % [first_ok, defs.size()])
	var entry: Dictionary = model.events[0]
	var expected: Dictionary = entry.get("expected", {})
	var positive: int = 0
	for uid: int in _uids(team):
		if float(expected.get(uid, 0.0)) > 0.0:
			positive += 1
	TestFixtures.check(res, "competition_expected_positive", positive == team.size(),
		"%d of %d mercs expect successes" % [positive, team.size()])


#A merc matching two knowledges of the first competition check: the odds and the resolver stack both, to equal values.
static func _case_competition_stacking(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(1, 10)
	var contract: ContractData = _contract("Entertain", COMPETITION_EVENT, [], 10, 2.0, 1)
	var primary: EventData = ContractLibrary.event(COMPETITION_EVENT)
	var row: EventData = null
	for kind: String in CompetitionResolver.CHECK_KINDS:
		var loaded: EventData = ContractLibrary.event(CompetitionResolver.ROW_PREFIX + kind)
		if loaded != null:
			row = loaded.duplicate() as EventData
			break
	if contract == null or primary == null or row == null:
		TestFixtures.check(res, "competition_stacking", false, "Competition rows did not load")
		return
	row.knowledges = CompetitionResolver.merged_knowledges(primary, row)
	var merc: MercenaryData = team[0]
	merc.knowledges.clear()
	for index: int in range(mini(2, row.knowledges.size())):
		merc.knowledges.append(ContractFixtures.utility(row.knowledges[index]))
	var model: OddsModel = OddsEstimator.prepare(contract, team)
	var per_def: Array = []
	if not model.events.is_empty():
		per_def = (model.events[0].get("def_relevance", {}) as Dictionary).get(merc.merc_uid, [])
	var odds_value: float = float(per_def[0]) if not per_def.is_empty() else -1.0
	var resolve_value: float = float(OverallSuccess.for_merc(contract, team, merc, row)["relevance_percent"])
	var want: float = ContractLibrary.config().mishap_relevance_bonus_percent * 2.0
	TestFixtures.check(res, "competition_stacking", row.knowledges.size() >= 2
		and is_equal_approx(odds_value, want) and is_equal_approx(resolve_value, odds_value),
		"odds %.1f resolve %.1f want %.1f names %s" % [odds_value, resolve_value, want, str(row.knowledges)])


#A merc valued above 100 still lifts the team mean; only the mean is clamped, as the resolver does it.
static func _case_formula_over_hundred(res: Dictionary) -> void:
	var stub: Dictionary = {1: 150.0, 2: 50.0}
	var stub_uids: Array[int] = [1, 2]
	var chance: float = OddsEstimator._formula_chance(stub, stub_uids)
	TestFixtures.check(res, "formula_mean_clamped_once", absf(chance - 1.0) < 0.0001,
		"150 and 50 read %.4f, expected 1.0000" % chance)
	var team: Array[MercenaryData] = _team(2, 8)
	team[0].stats["base_success_chance"] = 120.0
	team[0].stats["investigate"] = 40.0
	team[1].stats["base_success_chance"] = 20.0
	team[1].stats["investigate"] = 10.0
	var contract: ContractData = _contract("Investigate", FORMULA_EVENT, [], 8, 2.0, 2)
	if contract == null:
		TestFixtures.check(res, "formula_value_unclamped", false, "Investigate contract did not load")
		return
	var model: OddsModel = OddsEstimator.prepare(contract, team)
	var values: Dictionary = OddsEstimator.formula_values(model, model.events[0], _uids(team), -1)
	var top: float = float(values.get(team[0].merc_uid, 0.0))
	TestFixtures.check(res, "formula_value_unclamped", top > 100.0, "top merc value %.2f" % top)


static func _lore(contract: ContractData, merc: MercenaryData) -> void:
	contract.knowledge_boosts = contract.knowledge_boosts.duplicate()
	contract.knowledge_boosts[LORE] = LORE_PCT
	if merc != null:
		merc.knowledges.append(ContractFixtures.utility(LORE))


static func _case_majority(res: Dictionary) -> void:
	var three: float = OddsMath.majority(0.5, 3)
	var four: float = OddsMath.majority(0.5, 4)
	var mean: float = OddsMath.rounds_chance(0.5)
	TestFixtures.check(res, "estimate: majority(3) at w 0.5 is 0.5", absf(three - 0.5) < 0.000001, "%.6f" % three)
	TestFixtures.check(res, "estimate: majority(4) at w 0.5 is 0.3125", absf(four - 0.3125) < 0.000001,
		"%.6f" % four)
	TestFixtures.check(res, "estimate: rounds average at w 0.5", absf(mean - (0.5 + 0.3125 + 0.5) / 3.0) < 0.000001,
		"%.6f" % mean)


#The formula chance rebuilt from MatchScore.merc_net and a team apply, without the model's caches.
static func _scratch_formula(contract: ContractData, model: OddsModel, team: Array[MercenaryData],
		leader: MercenaryData) -> float:
	var event: EventData = ContractLibrary.event(contract.assigned_primary_event)
	var nets: Array[float] = []
	for merc: MercenaryData in team:
		nets.append(MatchScore.merc_net(contract, team, merc, leader))
	var record: Dictionary = ContractModifiers.apply(contract, team)
	var total: float = 0.0
	for index: int in range(team.size()):
		var merc: MercenaryData = team[index]
		total += maxf(0.0, OverallSuccess.base(merc) * (1.0 + nets[index] / 100.0))
		total += FormulaEventResolver.evaluate(event.success_formula, merc)
	ContractModifiers.revert(record)
	var uids: Array[int] = _uids(team)
	return clampf(clampf(total / float(team.size()) / 100.0, 0.0, 1.0) * OddsEstimator.band_factor(model, uids),
		0.0, 1.0)


static func _case_from_scratch(res: Dictionary) -> void:
	var roster: Array[MercenaryData] = _team(5, 8)
	for index: int in range(roster.size()):
		roster[index].stats["base_success_chance"] = 30.0 + 5.0 * float(index)
		roster[index].stats["investigate"] = 20.0
	var contract: ContractData = _contract("Investigate", FORMULA_EVENT, [], 8, 2.0, 3)
	if contract == null:
		TestFixtures.check(res, "estimate: chance matches a from-scratch build for three teams", false,
			"Investigate contract did not load")
		return
	_lore(contract, roster[2])
	var model: OddsModel = OddsEstimator.prepare(contract, roster)
	var teams: Array = [[roster[0], roster[2]], [roster[1], roster[3], roster[4]], [roster[0], roster[1], roster[2]]]
	var leaders: Array = [roster[2], roster[3], roster[2]]
	var bad: Array[String] = []
	for index: int in range(teams.size()):
		var team: Array[MercenaryData] = []
		team.assign(teams[index])
		var leader: MercenaryData = leaders[index]
		var got: float = OddsEstimator.chance(model, _uids(team), leader.merc_uid)
		var want: float = _scratch_formula(contract, model, team, leader)
		if absf(got - want) >= 0.000001:
			bad.append("team %d got %.6f want %.6f" % [index, got, want])
	TestFixtures.check(res, "estimate: chance matches a from-scratch build for three teams", bad.is_empty(),
		", ".join(bad))


#A lent leader row raises the other member's net inside one model, so the rolled rival and enemy stay fixed.
static func _case_net_moves(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(2, 10)
	for merc: MercenaryData in team:
		_boost(merc, 3)
	var battle: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 2.0, 2)
	_lore(battle, team[1])
	var model: OddsModel = OddsEstimator.prepare(battle, team)
	var plain: float = OddsEstimator.chance(model, _uids(team), -1)
	var shared: float = OddsEstimator.chance(model, _uids(team), team[1].merc_uid)
	TestFixtures.check(res, "estimate: battle p rises when a member gains a matching row", shared > plain,
		"with the row %.6f, without %.6f" % [shared, plain])
	var pair: Array[MercenaryData] = _team(2, 10)
	var show: ContractData = _contract("Entertain", COMPETITION_EVENT, [], 10, 2.0, 2)
	if show == null:
		TestFixtures.check(res, "estimate: competition p moves with the champion's delta", false,
			"Entertain contract did not load")
		return
	var first: OddsModel = OddsEstimator.prepare(show, pair)
	var expected: Dictionary = first.events[0].get("expected", {})
	var champ: int = 0 if float(expected.get(pair[0].merc_uid, 0.0)) >= float(expected.get(pair[1].merc_uid, 0.0)) else 1
	var other: MercenaryData = pair[1 - champ]
	_lore(show, other)
	var second: OddsModel = OddsEstimator.prepare(show, pair)
	var alone: float = OddsEstimator.chance(second, _uids(pair), -1)
	var lifted: float = OddsEstimator.chance(second, _uids(pair), other.merc_uid)
	TestFixtures.check(res, "estimate: competition p moves with the champion's delta", lifted > alone,
		"with the lent row %.6f, without %.6f" % [lifted, alone])


static func _case_no_ceiling(res: Dictionary) -> void:
	OddsEstimator.clear_unit_cache()
	var good: Array[MercenaryData] = _team(1, 40)
	_boost(good[0], 20)
	var easy: ContractData = _contract("Military", BATTLE_EVENT, [], 1, 0.5, 1)
	var low_model: OddsModel = OddsEstimator.prepare(easy, good)
	var low_odds: int = OddsEstimator.odds(low_model, _uids(good))
	var low: float = OddsEstimator.chance(low_model, _uids(good))
	good[0].stats["level"] = 60.0
	var high_model: OddsModel = OddsEstimator.prepare(easy, good)
	var high: float = OddsEstimator.chance(high_model, _uids(good))
	TestFixtures.check(res, "estimate: a team shown at 99 can be beaten by a higher chance",
		low_odds == OddsEstimator.MAX_ODDS and high > low and high <= 1.0,
		"odds %d, chance %.6f against %.6f" % [low_odds, low, high])


static func _case_flagged_mishap(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3, 10)
	for merc: MercenaryData in team:
		merc.stats["base_success_chance"] = 40.0
		merc.stats["investigate"] = 25.0
	var plain: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 3.0, 3)
	var base: float = OddsEstimator.chance(OddsEstimator.prepare(plain, team), _uids(team))
	var flagged: ContractData = _contract("Military", BATTLE_EVENT, [FORMULA_EVENT], 10, 3.0, 3)
	var model: OddsModel = OddsEstimator.prepare(flagged, team)
	var unflagged: float = OddsEstimator.chance(model, _uids(team))
	#ContractLibrary hands out a fresh copy per call and no event row is flagged yet, so the flag goes on the entry.
	model.events[0]["fail_ends"] = true
	var after: float = OddsEstimator.chance(model, _uids(team))
	TestFixtures.check(res, "estimate: a flagged non-battle mishap multiplies the chance",
		after < base and absf(unflagged - base) < 0.000001,
		"flagged %.6f, unflagged %.6f, plain %.6f" % [after, unflagged, base])


static func _dist(dice: int, crit: float, pmf: Array[float]) -> Dictionary:
	return {"dice": dice, "threshold": 50.0, "crit": crit, "pmf": pmf}


static func _near(got: float, want: float) -> bool:
	return absf(got - want) < 0.000001


static func _reset_checks() -> void:
	CheckStore.reset()
	CheckSystem.forced_rolls.clear()


static func _last_event(model: OddsModel) -> Dictionary:
	return model.events.back() if not model.events.is_empty() else {}


static func _case_check_math(res: Dictionary) -> void:
	_reset_checks()
	var tail: Dictionary = _dist(2, 0.1, [0.25, 0.5, 0.25])
	var k1: float = OddsMath.check_pass(tail, 1)
	var k2: float = OddsMath.check_pass(tail, 2)
	var k3: float = OddsMath.check_pass(tail, 3)
	TestFixtures.check(res, "check_pass_tail", _near(k1, 0.75) and _near(k2, 0.25) and _near(k3, 0.1),
		"k1 %.6f, k2 %.6f, k3 %.6f" % [k1, k2, k3])
	var full: Dictionary = _dist(2, 0.0, [0.75, 0.0, 0.25])
	var half: Dictionary = _dist(2, 0.0, [0.9, 0.0, 0.1])
	var unopposed: Array[float] = []
	var retry: float = OddsMath.check_chance(full, half, 1, 1.0, unopposed)
	TestFixtures.check(res, "check_chance_retry", _near(retry, 0.325), "chance %.6f, want 0.325" % retry)
	var rival: Array[float] = [0.5, 0.5]
	var opposed: float = OddsMath.check_chance(full, half, 0, 1.0, rival)
	TestFixtures.check(res, "check_chance_opposed", _near(opposed, 0.25), "chance %.6f, want 0.25" % opposed)
	var falling: Dictionary = _dist(2, 0.05, [0.5, 0.4, 0.1])
	var low: float = OddsMath.check_chance(tail, falling, 0, 0.5, unopposed)
	var mid: float = OddsMath.check_chance(tail, falling, 0, 1.0, unopposed)
	var high: float = OddsMath.check_chance(tail, falling, 0, 2.0, unopposed)
	TestFixtures.check(res, "check_monotone", _near(low, 0.75) and _near(mid, 0.25) and _near(high, 0.1)
		and low > mid and mid > high, "x0.5 %.6f, x1 %.6f, x2 %.6f" % [low, mid, high])
	_reset_checks()


static func _case_check_contract(res: Dictionary) -> void:
	_reset_checks()
	var cat: ContractData = ContractGenerator.generate_named(CHECK_CONTRACT)
	if cat == null:
		for label: String in ["check_prepare_kind", "check_in_range", "check_cache"]:
			TestFixtures.check(res, label, false, "%s did not generate" % CHECK_CONTRACT)
		return
	cat.rolled_mishaps.clear()
	var team: Array[MercenaryData] = [TestFixtures.fixed_merc("Odds Check A", {"base_success_chance": 50.0}),
		TestFixtures.fixed_merc("Odds Check B", {"base_success_chance": 50.0})]
	var model: OddsModel = OddsEstimator.prepare(cat, team)
	var entry: Dictionary = _last_event(model)
	TestFixtures.check(res, "check_prepare_kind", String(entry.get("kind", "")) == OddsModel.KIND_CHECK,
		"primary %s kind %s" % [cat.assigned_primary_event, String(entry.get("kind", ""))])
	var uids: Array[int] = _uids(team)
	var first: float = OddsEstimator.chance(model, uids)
	TestFixtures.check(res, "check_in_range", first > 0.0 and first < 1.0, "chance %.6f" % first)
	var cache: Dictionary = entry.get("check_cache", {}) as Dictionary
	var size: int = cache.size()
	var second: float = OddsEstimator.chance(model, uids)
	TestFixtures.check(res, "check_cache", size >= 1 and cache.size() == size and _near(second, first),
		"cache %d then %d, chance %.6f then %.6f" % [size, cache.size(), first, second])
	_reset_checks()


#The same team on the same Checks.tsv primary gets better odds at fewer stars.
static func _case_check_difficulty(res: Dictionary) -> void:
	_reset_checks()
	var label: String = "check odds rise as the difficulty falls"
	var cat: ContractData = ContractGenerator.generate_named(CHECK_CONTRACT)
	if cat == null:
		TestFixtures.check(res, label, false, "%s did not generate" % CHECK_CONTRACT)
		return
	cat.rolled_mishaps.clear()
	var chances: Array[float] = []
	for stars: float in [5.0, 3.0, 0.5]:
		cat.difficulty = stars
		var team: Array[MercenaryData] = [TestFixtures.fixed_merc("Odds Grade A", {"base_success_chance": 10.0}),
			TestFixtures.fixed_merc("Odds Grade B", {"base_success_chance": 10.0})]
		chances.append(OddsEstimator.chance(OddsEstimator.prepare(cat, team), _uids(team)))
	TestFixtures.check(res, label, chances[0] < chances[1] and chances[1] < chances[2],
		"5.0 / 3.0 / 0.5 stars: %.6f / %.6f / %.6f" % [chances[0], chances[1], chances[2]])
	_reset_checks()


#A team knowing the location's area Knowledges (none of them on the check row) gets better check odds.
static func _case_check_area(res: Dictionary) -> void:
	_reset_checks()
	var label: String = "check_odds_area"
	var cat: ContractData = ContractGenerator.generate_named(CHECK_CONTRACT)
	if cat == null:
		TestFixtures.check(res, label, false, "%s did not generate" % CHECK_CONTRACT)
		return
	cat.rolled_mishaps.clear()
	var probe: Array[MercenaryData] = [TestFixtures.fixed_merc("Odds Area Probe", {"base_success_chance": 10.0})]
	var probe_model: OddsModel = OddsEstimator.prepare(cat, probe)
	var entry: Dictionary = _last_event(probe_model)
	var row_names: Array[String] = []
	for row: Dictionary in (entry.get("parsed", {}) as Dictionary).get("knowledges", []):
		row_names.append(String(row.get("name", "")))
	var places: Array = DataManager.locations.keys()
	places.sort()
	var area: Array[String] = []
	for place: Variant in places:
		area.clear()
		for knowledge: String in ContractTerrain.area_knowledges(DataManager.locations[place] as LocationData):
			if not row_names.has(knowledge):
				area.append(knowledge)
		if not area.is_empty():
			cat.location_a = String(place)
			break
	var chances: Array[float] = []
	for knows: bool in [false, true]:
		var team: Array[MercenaryData] = [TestFixtures.fixed_merc("Odds Area A", {"base_success_chance": 10.0}),
			TestFixtures.fixed_merc("Odds Area B", {"base_success_chance": 10.0})]
		if knows:
			for merc: MercenaryData in team:
				for knowledge: String in area:
					merc.knowledges.append(ContractFixtures.utility(knowledge))
		chances.append(OddsEstimator.chance(OddsEstimator.prepare(cat, team), _uids(team)))
	TestFixtures.check(res, label, not area.is_empty() and chances[1] > chances[0],
		"%s at %s: %.6f without, %.6f with" % [",".join(PackedStringArray(area)), cat.location_a, chances[0], chances[1]])
	_reset_checks()


#An event style contract built in code: level 5, difficulty 2.0, so level 5 mercs sit above the band floor.
static func _event_contract(primary: String, cell: String, max_mercs: int) -> ContractData:
	var contract := ContractData.new()
	contract.style = "event"
	contract.completion = "event:" + primary
	contract.assigned_primary_event = primary
	contract.event_config = cell
	contract.contract_level = 5
	contract.difficulty = 2.0
	contract.max_mercs = max_mercs
	contract.status = "Draft"
	return contract


static func _fixed_team(prefix: String, count: int, extras: Dictionary, combat: bool = false) -> Array[MercenaryData]:
	var team: Array[MercenaryData] = []
	for index: int in range(count):
		team.append(TestFixtures.fixed_merc("%s %d" % [prefix, index + 1], extras, combat))
	return team


#The enemy count _enemy_power prices: its power divided by one enemy's power at the band centre level.
static func _priced_count(contract: ContractData, team: Array[MercenaryData], event: EventData) -> float:
	var model := OddsModel.new()
	model.contract = contract
	return OddsEstimator._enemy_power(model, team, event) / OddsEstimator.enemy_unit_for(model, team, event)


static func _case_counter_factor(res: Dictionary) -> void:
	var labels: Array[String] = ["odds: counter factor fight bandits 2", "odds: counter factor blank",
		"odds: counter parity with builder"]
	var event: EventData = ContractLibrary.event(BANDIT_EVENT)
	if event == null:
		for label: String in labels:
			TestFixtures.check(res, label, false, "%s did not load" % BANDIT_EVENT)
		return
	var team: Array[MercenaryData] = _fixed_team("Odds Bandit", 3, {})
	var doubled: ContractData = _event_contract(BANDIT_EVENT, "bandits=2", 3)
	var plain: ContractData = _event_contract(BANDIT_EVENT, "", 3)
	var twice: float = _priced_count(doubled, team, event)
	var once: float = _priced_count(plain, team, event)
	TestFixtures.check(res, labels[0], _near(twice, 6.0), "count %.3f, want 6" % twice)
	TestFixtures.check(res, labels[1], _near(once, 3.0), "count %.3f, want 3" % once)
	var contract_run: ContractRun = ContractRun.make(doubled, team, Callable())
	var built: Array[Battler] = EnemyTeamBuilder.build(event, contract_run, 0)
	TestFixtures.check(res, labels[2], _near(twice, 6.0) and built.size() == 6,
		"odds count %.3f, builder size %d" % [twice, built.size()])


#Every chase case on the level 5 fixture; target speeds come from generated mercs.
static func _chase_odds(cell: String, team: Array[MercenaryData]) -> float:
	var model: OddsModel = OddsEstimator.prepare(_event_contract(CHASE_EVENT, cell, team.size()), team)
	return OddsEstimator.chance(model, _uids(team))


static func _case_chase(res: Dictionary) -> void:
	var labels: Array[String] = ["odds: chase kind", "odds: chase in range", "odds: chase stable", "odds: chase flip",
		"odds: chase no push_error path"]
	if ContractLibrary.event(CHASE_EVENT) == null:
		for label: String in labels:
			TestFixtures.check(res, label, false, "%s did not load" % CHASE_EVENT)
		return
	var team: Array[MercenaryData] = _fixed_team("Odds Chase", 2, {})
	var model: OddsModel = OddsEstimator.prepare(_event_contract(CHASE_EVENT, "", 2), team)
	var entry: Dictionary = _last_event(model)
	var samples: int = (entry.get("target_speeds", []) as Array).size()
	TestFixtures.check(res, labels[0], String(entry.get("kind", "")) == OddsModel.KIND_CHASE
		and samples == OddsEstimator.CHASE_SAMPLES, "kind %s, samples %d" % [String(entry.get("kind", "")), samples])
	var uids: Array[int] = _uids(team)
	var first: float = OddsEstimator.chance(model, uids)
	TestFixtures.check(res, labels[1], first > 0.0 and first < 1.0, "chance %.6f" % first)
	var second: float = OddsEstimator.chance(model, uids)
	TestFixtures.check(res, labels[2], _near(first, second), "chance %.6f then %.6f" % [first, second])
	var fast: Array[MercenaryData] = _fixed_team("Odds Fast", 2, {"speed": 40.0, "pace": 0})
	var slow: Array[MercenaryData] = _fixed_team("Odds Slow", 2, {"speed": -40.0, "pace": 0})
	var top: float = 1.0 - OddsEstimator.P_FLOOR
	var caught: float = _chase_odds("", fast)
	var escaped: float = _chase_odds("chasing=target", fast)
	var lost: float = _chase_odds("", slow)
	TestFixtures.check(res, labels[3], _near(caught, top) and _near(escaped, top)
		and _near(lost, OddsEstimator.P_FLOOR), "chase %.6f, flee %.6f, slow %.6f" % [caught, escaped, lost])
	TestFixtures.check(res, labels[4], not entry.has("eval") and entry.has("target_speeds"),
		"keys %s" % str(entry.keys()))


static func _case_timeline(res: Dictionary) -> void:
	_reset_checks()
	var team: Array[MercenaryData] = _team(3, 5)
	var uids: Array[int] = _uids(team)
	var model: OddsModel = OddsEstimator.prepare(ContractFixtures.timeline_contract(TIMELINE_TWO_FAILS), team)
	var entry: Dictionary = _last_event(model)
	var size: int = clampi(uids.size(), 1, model.max_team)
	var subs: Array = entry.get("steps", []) as Array
	var p0: float = OddsEstimator._chance(model, subs[0], uids, size, -1) if subs.size() == 2 else -1.0
	var p1: float = OddsEstimator._chance(model, subs[1], uids, size, -1) if subs.size() == 2 else -1.0
	var tl: float = OddsEstimator._chance(model, entry, uids, size, -1)
	TestFixtures.check(res, "odds_timeline_product", String(entry.get("kind", "")) == OddsModel.KIND_TIMELINE
		and p0 > 0.0 and p0 < 1.0 and _near(tl, p0 * p1), "kind %s, p0 %.6f, p1 %.6f, timeline %.6f"
		% [String(entry.get("kind", "")), p0, p1, tl])
	var again: float = OddsEstimator._chance(model, entry, uids, size, -1)
	var cached: int = (entry.get("timeline_cache", {}) as Dictionary).size()
	TestFixtures.check(res, "odds_timeline_cache", again == tl and cached == 1,
		"chance %.6f then %.6f, cache %d" % [tl, again, cached])
	var branch: OddsModel = OddsEstimator.prepare(ContractFixtures.timeline_contract(TIMELINE_BRANCH), team)
	var top: Dictionary = _last_event(branch)
	var steps: Array = top.get("steps", []) as Array
	var p: Array[float] = []
	for sub: Dictionary in steps:
		p.append(OddsEstimator._chance(branch, sub, uids, size, -1))
	var whole: float = OddsEstimator._chance(branch, top, uids, size, -1)
	var want: float = p[0] * p[1] * p[3] + (1.0 - p[0]) * p[2] * p[3] if p.size() == 4 else -1.0
	TestFixtures.check(res, "odds_timeline_branch", p.size() == 4 and p[0] > 0.0 and p[0] < 1.0
		and _near(whole, want), "steps %d, timeline %.6f, want %.6f" % [p.size(), whole, want])
	var probs: Array[float] = [0.9, 0.5, 0.3, 0.7]
	var walked: float = OddsEstimator._walk(TimelineGrammar.parse(TIMELINE_BRANCH), probs, 0, {})
	TestFixtures.check(res, "odds_timeline_walk_branch", _near(walked, 0.336), "walk %.6f, want 0.336" % walked)
	var pair: Array[float] = [0.6, 0.8]
	var stopped: float = OddsEstimator._walk(TimelineGrammar.parse(TIMELINE_TWO_FAILS), pair, 0, {})
	TestFixtures.check(res, "odds_timeline_walk_stop", _near(stopped, 0.48), "walk %.6f, want 0.48" % stopped)
	_case_timeline_leader(res)
	_case_timeline_role(res)
	_case_timeline_mishap(res)
	_case_timeline_reward(res)
	var broken: OddsModel = OddsEstimator.prepare(ContractFixtures.timeline_contract(TIMELINE_BROKEN), team)
	var bad: Dictionary = _last_event(broken)
	var zero: float = OddsEstimator.chance(broken, uids)
	TestFixtures.check(res, "odds_timeline_broken", String(bad.get("kind", "")) == OddsModel.KIND_MISSING
		and zero == 0.0, "kind %s, chance %.6f" % [String(bad.get("kind", "")), zero])
	_reset_checks()


static func _timeline_odds(cell: String, team: Array[MercenaryData]) -> float:
	return OddsEstimator.chance(OddsEstimator.prepare(ContractFixtures.timeline_contract(cell), team), _uids(team))


#A passed check step's reward raises the later check steps' odds on its success path only; an event step's reward
#is never priced.
static func _case_timeline_reward(res: Dictionary) -> void:
	var team: Array[MercenaryData] = []
	for i: int in range(3):
		team.append(TestFixtures.fixed_merc("OR %d" % (i + 1), {"dexterity": 5, "wile": 5, "base_success_chance": 50.0}))
	var cat: String = "Get Cat from Tree"
	var two: String = "a=check:%s%s ; b=check:%s fail"
	var none2: float = _timeline_odds(two % [cat, "", cat], team)
	var fwd2: float = _timeline_odds(two % [cat, " reward=forward", cat], team)
	TestFixtures.check(res, "odds_timeline_reward_raises", fwd2 > none2, "none %.6f forward %.6f" % [none2, fwd2])
	var three: String = "a=check:%s%s ; b=check:%s ; c=check:%s fail"
	var none3: float = _timeline_odds(three % [cat, "", cat, cat], team)
	var next3: float = _timeline_odds(three % [cat, " reward=next", cat, cat], team)
	var fwd3: float = _timeline_odds(three % [cat, " reward=forward", cat, cat], team)
	TestFixtures.check(res, "odds_timeline_reward_order", fwd3 >= next3 and next3 >= none3 and fwd3 > none3,
		"none %.6f next %.6f forward %.6f" % [none3, next3, fwd3])
	var weak: Array[MercenaryData] = []
	for i: int in range(3):
		weak.append(TestFixtures.fixed_merc("OW %d" % (i + 1), {"dexterity": 1, "wile": 1, "base_success_chance": 10.0}))
	var after_fail: String = "a=check:%s%s ; b=check:%s if a.failure fail ; c=event:Chase fail"
	var plain_fail: float = _timeline_odds(after_fail % [cat, "", cat], weak)
	var next_fail: float = _timeline_odds(after_fail % [cat, " reward=next", cat], weak)
	TestFixtures.check(res, "odds_timeline_reward_success_only", plain_fail > 0.05 and _near(next_fail, plain_fail),
		"plain %.6f rewarded %.6f" % [plain_fail, next_fail])
	_case_timeline_reward_fraction(res, weak, cat)
	var model: OddsModel = OddsEstimator.prepare(ContractFixtures.timeline_contract("a=event:Chase ; b=check:%s fail" % cat), team)
	var entry: Dictionary = _last_event(model)
	var uids: Array[int] = _uids(team)
	var plain: float = OddsEstimator.chance(model, uids)
	var timeline: Array = entry.get("timeline", []) as Array
	if not timeline.is_empty():
		(timeline[0] as TimelineGrammar.Step).reward = "forward"
	(entry.get("timeline_cache", {}) as Dictionary).clear()
	var rewarded: float = OddsEstimator.chance(model, uids)
	TestFixtures.check(res, "odds_timeline_event_reward_unpriced", timeline.size() == 2 and _near(plain, rewarded),
		"plain %.6f rewarded %.6f" % [plain, rewarded])


#A rewarding check carries its expected successes given a pass unrounded: the next check prices between the two
#whole dice counts around that gain.
static func _case_timeline_reward_fraction(res: Dictionary, team: Array[MercenaryData], cat: String) -> void:
	var model: OddsModel = OddsEstimator.prepare(
		ContractFixtures.timeline_contract("a=check:%s reward=next ; b=check:%s fail" % [cat, cat]), team)
	var entry: Dictionary = _last_event(model)
	var uids: Array[int] = _uids(team)
	var size: int = clampi(uids.size(), 1, model.max_team)
	var subs: Array = entry.get("steps", []) as Array
	if subs.size() != 2:
		TestFixtures.check(res, "odds_timeline_reward_fraction", false, "steps %d" % subs.size())
		return
	var means: Dictionary = {}
	var p_a: float = OddsEstimator._check_chance(model, subs[0], uids, size, -1, -1, 0, means)
	var gain: float = float(means.get("mean", 0.0)) / p_a if p_a > 0.0 else 0.0
	var low: int = floori(gain)
	var b_low: float = OddsEstimator._check_chance(model, subs[1], uids, size, -1, -1, low)
	var b_high: float = OddsEstimator._check_chance(model, subs[1], uids, size, -1, -1, low + 1)
	var b_plain: float = OddsEstimator._check_chance(model, subs[1], uids, size, -1)
	var want: float = p_a * lerpf(b_low, b_high, gain - low) + (1.0 - p_a) * b_plain
	var got: float = OddsEstimator._chance(model, entry, uids, size, -1)
	var frac: float = gain - low
	TestFixtures.check(res, "odds_timeline_reward_fraction", frac > 0.2 and frac < 0.8 and b_high - b_low > 0.01
		and _near(got, want), "a %.6f gain %.3f b %.6f..%.6f (plain %.6f) timeline %.6f want %.6f"
		% [p_a, gain, b_low, b_high, b_plain, got, want])


#A mishap step prices as (1 - c) + c * the event chance; chance 100 prices as the plain event step.
static func _case_timeline_mishap(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3, 5)
	var uids: Array[int] = _uids(team)
	var cat: String = "Get Cat from Tree"
	var cell: String = "a=check:%s fail ; b=%s:%s%s fail"
	var plain_cell: String = cell % [cat, "event", BATTLE_MISHAP, ""]
	var half_cell: String = cell % [cat, "mishap", BATTLE_MISHAP, " chance=50"]
	var full_cell: String = cell % [cat, "mishap", BATTLE_MISHAP, " chance=100"]
	var model: OddsModel = OddsEstimator.prepare(ContractFixtures.timeline_contract(half_cell), team)
	var entry: Dictionary = _last_event(model)
	var subs: Array = entry.get("steps", []) as Array
	if subs.size() != 2:
		TestFixtures.check(res, "odds_timeline_mishap_blend", false, "steps %d, kind %s"
			% [subs.size(), String(entry.get("kind", ""))])
		return
	var size: int = clampi(uids.size(), 1, model.max_team)
	var p_a: float = OddsEstimator._chance(model, subs[0], uids, size, -1)
	var p_event: float = OddsEstimator._chance(model, subs[1], uids, size, -1)
	var blend: float = 0.5 + 0.5 * p_event
	var whole: float = OddsEstimator._chance(model, entry, uids, size, -1)
	TestFixtures.check(res, "odds_timeline_mishap_blend", int(subs[1].get("chance", 0)) == 50
		and p_event > 0.0 and p_event < 1.0 and _near(whole, p_a * blend),
		"chance %d, step b %.6f, step a %.6f, timeline %.6f" % [int(subs[1].get("chance", 0)), p_event, p_a, whole])
	var plain: float = _timeline_odds(plain_cell, team)
	var half: float = _timeline_odds(half_cell, team)
	var full: float = _timeline_odds(full_cell, team)
	var p_plain_b: float = 0.0
	var plain_model: OddsModel = OddsEstimator.prepare(ContractFixtures.timeline_contract(plain_cell), team)
	var plain_entry: Dictionary = _last_event(plain_model)
	var plain_subs: Array = plain_entry.get("steps", []) as Array
	if plain_subs.size() == 2:
		p_plain_b = OddsEstimator._chance(plain_model, plain_subs[1], uids, size, -1)
	var p_a_plain: float = OddsEstimator._chance(plain_model, plain_subs[0], uids, size, -1) if plain_subs.size() == 2 else 0.0
	var want_half: float = p_a_plain * (0.5 + 0.5 * p_plain_b)
	TestFixtures.check(res, "odds_timeline_mishap_full_is_event", p_plain_b > 0.0 and p_plain_b < 1.0 and _near(full, plain),
		"event step %.6f, plain %.6f, chance 100 %.6f" % [p_plain_b, plain, full])
	TestFixtures.check(res, "odds_timeline_mishap_half", _near(half, want_half) and half > plain,
		"half %.6f, want %.6f, plain %.6f" % [half, want_half, plain])


#The OT 1-3 team on a two-step timeline; {} after failing the label when the timeline does not give two steps.
static func _timeline_team(res: Dictionary, timeline: String, label: String) -> Dictionary:
	var team: Array[MercenaryData] = [
		TestFixtures.fixed_merc("OT 1", {"dexterity": 6, "wile": 6, "base_success_chance": 50.0}),
		TestFixtures.fixed_merc("OT 2", {"dexterity": 4, "wile": 4, "base_success_chance": 50.0}),
		TestFixtures.fixed_merc("OT 3", {"base_success_chance": 50.0})]
	GuildRoster.set_roster(team)
	var model: OddsModel = OddsEstimator.prepare(ContractFixtures.timeline_contract(timeline), team)
	var entry: Dictionary = _last_event(model)
	var subs: Array = entry.get("steps", []) as Array
	if subs.size() != 2:
		TestFixtures.check(res, label, false, "steps %d, kind %s" % [subs.size(), String(entry.get("kind", ""))])
		return {}
	return {"team": team, "uids": _uids(team), "model": model, "entry": entry, "subs": subs}


#A Driver step rolls on the Driver's holder when on the team; with no holder there it rolls on the leader, else best suited.
static func _case_timeline_role(res: Dictionary) -> void:
	var setup: Dictionary = _timeline_team(res, TIMELINE_DRIVER, "odds_timeline_role")
	if setup.is_empty():
		return
	var team: Array[MercenaryData] = setup.team
	var uids: Array[int] = setup.uids
	var model: OddsModel = setup.model
	var entry: Dictionary = setup.entry
	var subs: Array = setup.subs
	var size: int = clampi(uids.size(), 1, model.max_team)
	var holder: int = team[2].merc_uid
	var plain: float = OddsEstimator.chance(model, uids)
	var roles: Dictionary = {holder: "Driver"}
	var held: float = OddsEstimator.chance(model, uids, -1, roles)
	var p_forced: float = OddsEstimator._check_chance(model, subs[0], uids, size, -1, holder)
	var p1: float = OddsEstimator._chance(model, subs[1], uids, size, -1)
	var tl: float = OddsEstimator._chance(model, entry, uids, size, -1, roles)
	var band: float = OddsEstimator.band_factor(model, uids)
	TestFixtures.check(res, "odds_timeline_role_holder", not is_equal_approx(held, plain) and _near(tl, p_forced * p1)
		and _near(held, clampf(tl * band, 0.0, 1.0)), "plain %.6f, held %.6f, forced %.6f, step b %.6f, timeline %.6f"
		% [plain, held, p_forced, p1, tl])
	var again: float = OddsEstimator.chance(model, uids)
	var outside: Dictionary = {holder + 100000: "Driver"}
	var off_team: float = OddsEstimator.chance(model, uids, -1, outside)
	TestFixtures.check(res, "odds_timeline_role_none", again == plain and off_team == plain,
		"plain %.6f, again %.6f, holder off team %.6f" % [plain, again, off_team])
	var leader: int = team[2].merc_uid
	var p_lead: float = OddsEstimator._check_chance(model, subs[0], uids, size, leader, leader)
	var p1_lead: float = OddsEstimator._chance(model, subs[1], uids, size, leader)
	var led: float = OddsEstimator._chance(model, entry, uids, size, leader, {})
	var leaderless: float = OddsEstimator._chance(model, entry, uids, size, -1, {})
	TestFixtures.check(res, "odds_timeline_role_leader", _near(led, p_lead * p1_lead) and not is_equal_approx(led, leaderless),
		"leader %.6f, forced %.6f, step b %.6f, no leader %.6f" % [led, p_lead, p1_lead, leaderless])
	var led_off: float = OddsEstimator._chance(model, entry, uids, size, leader, outside)
	TestFixtures.check(res, "odds_timeline_role_off_team_leader", _near(led_off, led),
		"holder off team %.6f, leader %.6f" % [led_off, led])


#A Leader step rolls on the leader even when a better suited member stands beside them.
static func _case_timeline_leader(res: Dictionary) -> void:
	var setup: Dictionary = _timeline_team(res, TIMELINE_LEADER, "odds_timeline_leader")
	if setup.is_empty():
		return
	var team: Array[MercenaryData] = setup.team
	var uids: Array[int] = setup.uids
	var model: OddsModel = setup.model
	var entry: Dictionary = setup.entry
	var subs: Array = setup.subs
	var size: int = clampi(uids.size(), 1, model.max_team)
	var expected: Dictionary = (subs[0] as Dictionary).get("expected", {}) as Dictionary
	var low: int = uids[0]
	for uid: int in uids:
		if float(expected.get(uid, 0.0)) < float(expected.get(low, 0.0)):
			low = uid
	var only: Array[int] = [low]
	var p_low: float = OddsEstimator._check_chance(model, subs[0], only, size, low)
	var p_best: float = OddsEstimator._check_chance(model, subs[0], uids, size, -1)
	var p1: float = OddsEstimator._chance(model, subs[1], uids, size, low)
	var tl: float = OddsEstimator._chance(model, entry, uids, size, low)
	TestFixtures.check(res, "odds_timeline_leader", low == team[2].merc_uid and not is_equal_approx(p_low, p_best)
		and _near(tl, p_low * p1), "leader %d, low %.6f, best %.6f, step b %.6f, timeline %.6f"
		% [low, p_low, p_best, p1, tl])


#extend(prepare(A), m) prices every team like prepare(A + [m]) when the rolled field repeats: one level, one seed,
#a forced rival and a cap at the size of A.
static func _case_extend(res: Dictionary) -> void:
	_reset_checks()
	CheckMath.forced_rival = TestFixtures.fixed_merc("Odds Extend Rival", {"dexterity": 3, "wile": 3})
	var field: Array[MercenaryData] = _team(3, 5)
	var added: MercenaryData = TestFixtures.generated_team(1, 5)[0]
	var cat: ContractData = ContractGenerator.generate_named(CHECK_CONTRACT)
	var battle: ContractData = _contract("Military", BATTLE_EVENT, [], 5, 2.0, 3)
	var timeline: ContractData = ContractFixtures.timeline_contract(TIMELINE_LEADER)
	timeline.max_mercs = 3
	if cat == null or battle == null:
		TestFixtures.check(res, "odds_extend_fixtures", false, "check %s battle %s" % [cat != null, battle != null])
		return
	cat.rolled_mishaps.clear()
	cat.max_mercs = 3
	var whole: Array[MercenaryData] = field.duplicate()
	whole.append(added)
	var teams: Array = [[added.merc_uid], [field[0].merc_uid, added.merc_uid],
		[field[0].merc_uid, field[1].merc_uid, added.merc_uid], [field[1].merc_uid, field[2].merc_uid]]
	var contracts: Array[ContractData] = [cat, battle, timeline]
	var labels: Array[String] = ["check", "battle", "timeline"]
	for index: int in range(contracts.size()):
		var c: ContractData = contracts[index]
		seed(SEED_EXTEND)
		var grown: OddsModel = OddsEstimator.prepare(c, field)
		OddsEstimator.extend(grown, added)
		seed(SEED_EXTEND)
		var fresh: OddsModel = OddsEstimator.prepare(c, whole)
		var same: bool = grown.uids == fresh.uids
		var detail: String = ""
		for item: Array in teams:
			var team: Array[int] = []
			team.assign(item)
			var a: float = OddsEstimator.chance(grown, team, team[0])
			var b: float = OddsEstimator.chance(fresh, team, team[0])
			same = same and _near(a, b)
			detail += "%s %.6f/%.6f " % [str(team), a, b]
		TestFixtures.check(res, "odds_extend_matches_prepare " + labels[index], same, detail)
	var solo: Array[int] = [added.merc_uid]
	var other: MercenaryData = TestFixtures.fixed_merc("Odds Extend Swap", {"dexterity": 8, "wile": 8,
		"base_success_chance": 90.0})
	other.merc_uid = added.merc_uid
	var swapped: Array[MercenaryData] = field.duplicate()
	swapped.append(other)
	seed(SEED_EXTEND)
	var model: OddsModel = OddsEstimator.prepare(timeline, field)
	OddsEstimator.extend(model, added)
	var before: float = OddsEstimator.chance(model, solo)
	OddsEstimator.extend(model, other)
	var after: float = OddsEstimator.chance(model, solo)
	seed(SEED_EXTEND)
	var want: float = OddsEstimator.chance(OddsEstimator.prepare(timeline, swapped), solo)
	TestFixtures.check(res, "odds_extend_same_uid_replaces", model.uids.size() == 4 and _near(after, want)
		and not _near(after, before), "uids %d, before %.6f, after %.6f, want %.6f" % [model.uids.size(), before,
		after, want])
	OddsEstimator.extend(model, null)
	var held: float = OddsEstimator.chance(model, solo)
	TestFixtures.check(res, "odds_extend_null_noop", model.uids.size() == 4 and held == after,
		"uids %d, chance %.6f then %.6f" % [model.uids.size(), after, held])
	_reset_checks()


static func _case_rng(res: Dictionary) -> void:
	var pushed := RandomNumberGenerator.new()
	pushed.seed = 11
	var plain := RandomNumberGenerator.new()
	plain.seed = 11
	Rng.push(pushed)
	var got: Array = [Rng.rand_float(), Rng.rand_int(), Rng.rand_range_i(1, 6)]
	Rng.pop()
	var want: Array = [plain.randf(), plain.randi(), plain.randi_range(1, 6)]
	TestFixtures.check(res, "rng_wrappers_follow_the_pushed_rng", got == want, "%s vs %s" % [str(got), str(want)])
	var deck: Array = [1, 2, 3, 4, 5, 6, 7, 8]
	Rng.push(pushed)
	Rng.shuffle(deck)
	Rng.pop()
	var sorted: Array = deck.duplicate()
	sorted.sort()
	TestFixtures.check(res, "rng_shuffle_is_a_permutation", sorted == [1, 2, 3, 4, 5, 6, 7, 8], str(deck))
	Rng.push(pushed)
	Rng.push(plain)
	Rng.pop()
	var outer: bool = Rng.current() == pushed
	Rng.pop()
	TestFixtures.check(res, "rng_pop_restores_the_outer_rng", outer and Rng.current() == null,
		"outer %s, empty %s" % [outer, Rng.current() == null])
	seed(5)
	var a: float = randf()
	seed(5)
	var b: float = Rng.rand_float()
	TestFixtures.check(res, "rng_fallback_draws_the_global", a == b, "%f vs %f" % [a, b])


#Two prepares of one posting on one roster draw one field, so every screen shows one number; another posting draws
#its own.
static func _case_contract_seed(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(2, 3)
	var contract: ContractData = _contract("Military", BATTLE_EVENT, [], 3, 3.0, 2)
	var other: ContractData = _contract("Military", BATTLE_EVENT, [], 4, 2.0, 2)
	if contract == null or other == null:
		TestFixtures.check(res, "contract_seed_loads", false, "Military contract did not load")
		return
	seed(3)
	var first: OddsModel = OddsEstimator.prepare(contract, team)
	seed(9)
	var again: OddsModel = OddsEstimator.prepare(contract, team)
	TestFixtures.check(res, "contract_seed_one_field_per_posting", first.rng.seed == again.rng.seed
		and first.rng.seed == OddsEstimator.contract_seed(contract)
		and OddsEstimator.odds(first, _uids(team)) == OddsEstimator.odds(again, _uids(team)),
		"seeds %d %d, odds %d %d" % [first.rng.seed, again.rng.seed, OddsEstimator.odds(first, _uids(team)),
		OddsEstimator.odds(again, _uids(team))])
	TestFixtures.check(res, "contract_seed_differs_per_posting",
		OddsEstimator.contract_seed(contract) != OddsEstimator.contract_seed(other), "same seed")


#A run away from home at a wilderness place risks the respite triggers after its primary, which a run of one cannot
#come through when it is a kidnapping; a local run rests at home.
static func _case_respite_triggers(res: Dictionary) -> void:
	var contract: ContractData = _contract("Escort", BATTLE_EVENT, [], 3, 1.0, 2)
	var wild: String = ""
	for name: String in DataManager.locations:
		if EventTrigger.is_wilderness(DataManager.locations[name] as LocationData):
			wild = name
			break
	if contract == null or wild == "":
		TestFixtures.check(res, "respite_triggers_fixtures", false, "contract %s, place %s" % [contract != null, wild])
		return
	contract.location_a = wild
	var team: Array[MercenaryData] = _team(1, 3)
	var config: ContractConfig = ContractLibrary.config()
	var kept: Array[float] = [config.ambush_base_chance, config.ambush_chance_floor]
	var streak: int = EventTrigger.missed_respites
	EventTrigger.missed_respites = 0
	var sprung: Array[String] = OddsEstimator.respite_triggers(contract)
	var risked: float = OddsEstimator.chance(OddsEstimator.prepare(contract, team), _uids(team))
	config.ambush_base_chance = 0.0
	config.ambush_chance_floor = 0.0
	var quiet: float = OddsEstimator.chance(OddsEstimator.prepare(contract, team), _uids(team))
	config.ambush_base_chance = kept[0]
	config.ambush_chance_floor = kept[1]
	EventTrigger.missed_respites = streak
	contract.local = true
	var home: Array[String] = OddsEstimator.respite_triggers(contract)
	TestFixtures.check(res, "respite_triggers_listed_at_wilderness", sprung.has("Kidnapping"), str(sprung))
	TestFixtures.check(res, "respite_triggers_cost_a_solo_run", quiet > 0.0 and risked < quiet,
		"with triggers %.3f, without %.3f" % [risked, quiet])
	TestFixtures.check(res, "respite_triggers_none_at_home", home.is_empty(), str(home))


static func _case_enemy_unit(res: Dictionary) -> void:
	var event: EventData = ContractLibrary.event(BATTLE_EVENT)
	var contract: ContractData = _contract("Military", BATTLE_EVENT, [], 10, 3.0, 3)
	if event == null or contract == null:
		TestFixtures.check(res, "enemy_unit_fixtures", false, "event %s contract %s" % [event != null, contract != null])
		return
	var team: Array[MercenaryData] = _team(3, 10)
	var model := OddsModel.new()
	model.contract = contract
	OddsEstimator.clear_unit_cache()
	var u1: float = OddsEstimator.enemy_unit_for(model, team, event)
	OddsEstimator.clear_unit_cache()
	var u2: float = OddsEstimator.enemy_unit_for(model, team, event)
	TestFixtures.check(res, "enemy_unit_is_the_same_every_time", u1 == u2, "%.6f vs %.6f" % [u1, u2])
	seed(7)
	OddsEstimator.clear_unit_cache()
	OddsEstimator.enemy_unit_for(model, team, event)
	var y: int = randi()
	seed(7)
	var x: int = randi()
	TestFixtures.check(res, "enemy_unit_draws_no_global", x == y, "%d vs %d" % [x, y])
	OddsEstimator.clear_unit_cache()
	for label: String in ["prepare_draws_no_global", "prepare_draws_no_global_warm"]:
		seed(7)
		OddsEstimator.prepare(contract, team)
		var after: int = randi()
		seed(7)
		var second: int = randi()
		TestFixtures.check(res, label, after == second, "%d vs %d" % [after, second])
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var samples: Array[MercenaryData] = OddsEstimator.enemy_unit_samples(model, team, event, rng)
	var config: ContractConfig = ContractLibrary.config()
	var traditions: Dictionary = {}
	var levels: Array[int] = []
	for merc: MercenaryData in samples:
		if merc.tradition != null:
			traditions[merc.tradition.tradition_name] = true
		levels.append(int(merc.stats.get("level", 0)))
	TestFixtures.check(res, "enemy_unit_samples_both_traditions", traditions.has(config.enemy_tradition)
		and traditions.has(config.enemy_odd_tradition), str(traditions.keys()))
	var low: int = 9999 if levels.is_empty() else levels.min()
	var high: int = 0 if levels.is_empty() else levels.max()
	TestFixtures.check(res, "enemy_unit_levels_follow_the_band", low != high and low < 13 and high >= 10,
		"%d samples, levels %d to %d" % [levels.size(), low, high])
	var crew_event: EventData = ContractLibrary.event(BANDIT_EVENT)
	if crew_event == null or not crew_event.enemy.contains(","):
		TestFixtures.check(res, "enemy_unit_prices_a_crew", false, "%s missing or has a single enemy" % BANDIT_EVENT)
		return
	var req: OpponentRequest = EnemyTeamBuilder.request_for(crew_event, team, contract, contract.difficulty,
		model.event_config(), 0)
	var per_call: int = OpponentFormula.eval_count(req.count_formula, OpponentGenerator.context(req), "Odds")
	var crew: Array[MercenaryData] = OddsEstimator.enemy_unit_samples(model, team, crew_event, rng)
	var calls: int = ceili(float(OddsEstimator.ENEMY_SAMPLES) / float(maxi(1, per_call)))
	TestFixtures.check(res, "enemy_unit_prices_a_crew", per_call > 1 and crew.size() == calls * per_call,
		"%s: %d per call, %d samples" % [crew_event.event_name, per_call, crew.size()])


static func _case_monster_dice(res: Dictionary) -> void:
	var merc: MercenaryData = TestFixtures.generated_team(1, 30)[0]
	var plain: float = OddsEstimator.battle_power(merc)
	TestFixtures.check(res, "monster_dice_no_marker_adds_nothing", OddsEstimator.monster_dice_bonus(merc, 0.6) == 0.0)
	merc.set_meta(OddsEstimator.MONSTER_MARK, 0)
	var want: float = MonsterDice.expected(30, 60.0, 0)
	TestFixtures.check(res, "monster_dice_marker_reads_the_mean_bonus",
		is_equal_approx(OddsEstimator.monster_dice_bonus(merc, 0.6), want) and want > 0.0, "%.4f" % want)
	merc.set_meta(OddsEstimator.MONSTER_MARK, 2)
	TestFixtures.check(res, "monster_dice_shift_adds_dice",
		OddsEstimator.monster_dice_bonus(merc, 0.6) > want, "%.4f" % OddsEstimator.monster_dice_bonus(merc, 0.6))
	var marked: float = OddsEstimator.battle_power(merc)
	TestFixtures.check(res, "monster_dice_raise_battle_power", marked > plain, "%.4f vs %.4f" % [marked, plain])
	MonsterDice.enabled = false
	TestFixtures.check(res, "monster_dice_off_prices_nothing", OddsEstimator.monster_dice_bonus(merc, 0.6) == 0.0
		and is_equal_approx(OddsEstimator.battle_power(merc), plain))
	MonsterDice.enabled = true
	merc.remove_meta(OddsEstimator.MONSTER_MARK)
