class_name XpTests

#Deterministic experience and level up cases. Run: godot --headless --path . -- --xp-tests
#Every test merc starts at level 5 with 500 xp so a tier change is easy to read.


static func run() -> bool:
	seed(4242)
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_enemy_xp(res)
	_case_level_math(res)
	_case_award(res)
	_case_level_ups(res)
	_case_more_level_ups(res)
	_case_set_level_from_xp(res)
	_case_encounter(res)
	_case_encounter_alive(res)
	_case_contract(res)
	_case_contract_failed(res)
	_case_set_level_sync(res)
	_case_crit_reward(res)
	_case_generated_merc(res)
	_case_battle_state_total(res)
	_case_random_difficulty(res)
	_case_dot_credit(res)
	_case_mvp_checks(res)
	_case_mvp_fights(res)
	_case_mvp_credit(res)
	_case_mvp_tie_break(res)
	_case_mvp_fallback(res)
	_case_mvp_round_bonus(res)
	_case_mvp_took_part(res)
	_case_mvp_war_bout(res)
	_case_kill_tally(res)
	_case_war_bout_xp(res)
	return TestFixtures.summarize(res, "XP")


static func _merc(name: String) -> MercenaryData:
	return TestFixtures.level_merc(name, true, true)


static func _case_enemy_xp(res: Dictionary) -> void:
	var cases: Array = [
		[5, 5, 10], [5, 4, 5], [5, 2, 1], [5, 1, 1], [5, 6, 11], [5, 10, 25], [5, 12, 25],
		[0, 0, 10], [0, 1, 25], [1, 0, 1], [10, 5, 1], [10, 6, 5], [3, 1, 1], [2, 1, 1],
	]
	for c: Array in cases:
		var got: int = ExperienceSystem.enemy_xp(int(c[0]), int(c[1]))
		TestFixtures.check(res, "enemy_xp L%d E%d" % [int(c[0]), int(c[1])], got == int(c[2]),
			"expected %d, got %d" % [int(c[2]), got])


static func _case_level_math(res: Dictionary) -> void:
	var pairs: Array = [[0, 0], [99, 0], [100, 1], [250, 2], [-5, 0]]
	for p: Array in pairs:
		var got: int = ExperienceSystem.level_for(int(p[0]))
		TestFixtures.check(res, "level_for %d" % int(p[0]), got == int(p[1]),
			"expected %d, got %d" % [int(p[1]), got])
	var xp7: int = ExperienceSystem.xp_for_level(7)
	TestFixtures.check(res, "xp_for_level 7", xp7 == 700, "expected 700, got %d" % xp7)


static func _case_award(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var m := _merc("Ada")
	var lines: Array[String] = ExperienceSystem.award(m, 100, "test")
	TestFixtures.check(res, "award adds xp", lines.size() == 1 and lines[0].contains("XP AWARD") and m.xp == 600,
		"%d lines, xp %d" % [lines.size(), m.xp])
	var none: Array[String] = ExperienceSystem.award(m, 0, "test")
	TestFixtures.check(res, "award zero ignored", none.is_empty() and m.xp == 600,
		"%d lines, xp %d" % [none.size(), m.xp])
	var ghost := _merc("Ghost")
	ghost.merc_uid = 0
	var ghost_lines: Array[String] = ExperienceSystem.award(ghost, 50, "test")
	TestFixtures.check(res, "award needs uid", ghost_lines.is_empty() and ghost.xp == 500,
		"%d lines, xp %d" % [ghost_lines.size(), ghost.xp])


static func _case_level_ups(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var m := _merc("Bran")
	m.stat_bonuses["dexterity"] = 4.0
	TestFixtures.recalc(m)
	ExperienceSystem.award(m, 100, "test")
	var speed_before: float = float(m.stats.get("speed", 0))
	var bsc_before: float = float(m.stats.get("base_success_chance", 0))
	var lines: Array[String] = ExperienceSystem.resolve_level_ups(m)
	var speed_after: float = float(m.stats.get("speed", 0))
	var bsc_after: float = float(m.stats.get("base_success_chance", 0))
	TestFixtures.check(res, "level up level", ExperienceSystem.current_level(m) == 6,
		"expected 6, got %d" % ExperienceSystem.current_level(m))
	TestFixtures.check(res, "level up stats", is_equal_approx(speed_after - speed_before, 1.0)
		and is_equal_approx(bsc_after - bsc_before, 1.0),
		"speed %.1f to %.1f, base_success_chance %.1f to %.1f"
		% [speed_before, speed_after, bsc_before, bsc_after])
	TestFixtures.check(res, "level up line", TestFixtures.count_lines(lines, "LEVEL UP:") == 1,
		"%d LEVEL UP lines of %d" % [TestFixtures.count_lines(lines, "LEVEL UP:"), lines.size()])
	TestFixtures.check(res, "level up roll step", m.lifepath_roll_step == 1,
		"expected 1, got %d" % m.lifepath_roll_step)
	var again: Array[String] = ExperienceSystem.resolve_level_ups(m)
	TestFixtures.check(res, "no level without xp", again.is_empty() and ExperienceSystem.current_level(m) == 6,
		"%d lines, level %d" % [again.size(), ExperienceSystem.current_level(m)])


static func _case_more_level_ups(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var m := _merc("Cass")
	ExperienceSystem.award(m, 100, "test")
	ExperienceSystem.resolve_level_ups(m)
	ExperienceSystem.award(m, 250, "test")
	var lines: Array[String] = ExperienceSystem.resolve_level_ups(m)
	TestFixtures.check(res, "two levels lines", TestFixtures.count_lines(lines, "LEVEL UP:") == 2,
		"%d LEVEL UP lines of %d at %d xp" % [TestFixtures.count_lines(lines, "LEVEL UP:"), lines.size(), m.xp])
	TestFixtures.check(res, "two levels level", ExperienceSystem.current_level(m) == 8,
		"expected 8, got %d" % ExperienceSystem.current_level(m))


static func _case_set_level_from_xp(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var m := _merc("Dree")
	var step_before: int = m.lifepath_roll_step
	m.xp = 350
	var got: int = ExperienceSystem.set_level_from_xp(m)
	TestFixtures.check(res, "set_level_from_xp down", got == 3 and ExperienceSystem.current_level(m) == 3,
		"returned %d, level %d" % [got, ExperienceSystem.current_level(m)])
	TestFixtures.check(res, "set_level_from_xp no roll", m.lifepath_roll_step == step_before,
		"step %d to %d" % [step_before, m.lifepath_roll_step])
	m.xp = 500
	var back: int = ExperienceSystem.set_level_from_xp(m)
	TestFixtures.check(res, "set_level_from_xp up", back == 5 and ExperienceSystem.current_level(m) == 5,
		"returned %d, level %d" % [back, ExperienceSystem.current_level(m)])


static func _case_encounter(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var c := _merc("Cass")
	var e1 := _merc("Foe One")
	var e2 := _merc("Foe Two")
	var e3 := _merc("Foe Three")
	for e: MercenaryData in [e1, e2, e3]:
		e.merc_uid = 0
	e1.stats["level"] = 5
	e1.is_dead = true
	e2.stats["level"] = 5
	e2.current_hp = 3
	e3.stats["level"] = 10
	e3.current_hp = 0
	c.is_dead = true
	var team: Array[MercenaryData] = [a, b, c]
	var foes: Array[MercenaryData] = [e1, e2, e3]
	var dealt: Dictionary = {a: {e1: 3, e3: 2}, b: {e1: 1}}
	var lines: Array[String] = ExperienceSystem.award_encounter(team, foes, dealt, "Skirmish")
	TestFixtures.check(res, "encounter dealer xp", a.xp == 535, "expected 535, got %d" % a.xp)
	TestFixtures.check(res, "encounter assist xp", b.xp == 522, "expected 522, got %d" % b.xp)
	TestFixtures.check(res, "encounter dead merc", c.xp == 500, "expected 500, got %d" % c.xp)
	TestFixtures.check(res, "encounter line count", lines.size() == 2, "%d lines" % lines.size())
	TestFixtures.check(res, "encounter names event", TestFixtures.count_lines(lines, "Skirmish") == lines.size(),
		"%d of %d lines name the event" % [TestFixtures.count_lines(lines, "Skirmish"), lines.size()])
	c.is_dead = false


static func _case_encounter_alive(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var e1 := _merc("Foe One")
	e1.merc_uid = 0
	e1.current_hp = 4
	var team: Array[MercenaryData] = [a]
	var foes: Array[MercenaryData] = [e1]
	var dealt: Dictionary = {a: {e1: 3}}
	var lines: Array[String] = ExperienceSystem.award_encounter(team, foes, dealt, "Skirmish")
	TestFixtures.check(res, "living enemy no xp", lines.is_empty() and a.xp == 500,
		"%d lines, xp %d" % [lines.size(), a.xp])


#A run over team on a Rescue contract of the given difficulty.
static func _rescue_run(team: Array[MercenaryData], difficulty: float, verdict: String) -> ContractRun:
	var contract := ContractData.new()
	contract.contract_type = "Rescue"
	contract.difficulty = difficulty
	return TestFixtures.run_for(team, contract, verdict)


static func _case_contract(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var contract_run := _rescue_run([a, b], 2.5, "Succeeded")
	var lines: Array[String] = ExperienceSystem.award_contract(contract_run)
	TestFixtures.check(res, "contract award", lines.size() == 2 and a.xp == 550 and b.xp == 525,
		"%d lines, a %d b %d" % [lines.size(), a.xp, b.xp])
	contract_run.verdict = "Pending"
	var unsettled: Array[String] = ExperienceSystem.award_contract(contract_run)
	TestFixtures.check(res, "contract unsettled", unsettled.is_empty() and a.xp == 550,
		"%d lines, a %d" % [unsettled.size(), a.xp])
	contract_run.verdict = "Succeeded"
	contract_run.contract.difficulty = 1.0
	ExperienceSystem.award_contract(contract_run)
	TestFixtures.check(res, "contract difficulty one", a.xp == 570 and b.xp == 535,
		"expected 570 and 535, got %d and %d" % [a.xp, b.xp])
	contract_run.contract = null
	var none: Array[String] = ExperienceSystem.award_contract(contract_run)
	TestFixtures.check(res, "contract null", none.is_empty() and a.xp == 570,
		"%d lines, a %d" % [none.size(), a.xp])


static func _case_contract_failed(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var scenario_run := _rescue_run([a, b], 1.0, "Failed")
	var lines: Array[String] = ExperienceSystem.award_contract(scenario_run)
	TestFixtures.check(res, "failed contract quarter share", a.xp == 504 and b.xp == 502,
		"a %d b %d" % [a.xp, b.xp])
	TestFixtures.check(res, "failed contract label", lines.size() == 2 and lines[0].contains("(failed)"),
		"%d lines" % lines.size())
	TestFixtures.check(res, "failed contract names one mvp", scenario_run.mvp_uid == a.merc_uid,
		"mvp %d, a %d" % [scenario_run.mvp_uid, a.merc_uid])
	scenario_run.contract.difficulty = 0.3
	ExperienceSystem.award_contract(scenario_run)
	TestFixtures.check(res, "failed contract minimum one", a.xp == 506 and b.xp == 503,
		"a %d b %d" % [a.xp, b.xp])
	scenario_run.verdict = "Succeeded"
	scenario_run.contract.difficulty = 2.0
	ExperienceSystem.award_contract(scenario_run)
	TestFixtures.check(res, "success doubles the mvp", a.xp == 546 and b.xp == 523,
		"a %d b %d" % [a.xp, b.xp])
	var mvps: int = 0
	for merc: MercenaryData in scenario_run.team:
		if merc.merc_uid == scenario_run.mvp_uid:
			mvps += 1
	TestFixtures.check(res, "exactly one mvp per run", mvps == 1, "%d mvps" % mvps)
	scenario_run.outcomes.append({"success": true, "roller": b.merc_uid, "needed": 1, "successes": 1})
	ExperienceSystem.award_contract(scenario_run)
	TestFixtures.check(res, "credited outcome picks the mvp", scenario_run.mvp_uid == b.merc_uid,
		"mvp %d, b %d" % [scenario_run.mvp_uid, b.merc_uid])
	b.is_dead = true
	ExperienceSystem.award_contract(scenario_run)
	TestFixtures.check(res, "mvp is always a living member", scenario_run.mvp_uid == a.merc_uid,
		"mvp %d, a %d" % [scenario_run.mvp_uid, a.merc_uid])
	a.is_dead = true
	var before: int = a.xp + b.xp
	var empty: Array[String] = ExperienceSystem.award_contract(scenario_run)
	TestFixtures.check(res, "no living members no xp and no mvp",
		empty.is_empty() and scenario_run.mvp_uid == -1 and a.xp + b.xp == before,
		"%d lines, mvp %d" % [empty.size(), scenario_run.mvp_uid])


static func _case_set_level_sync(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var m := _merc("Dree")
	TestFixtures.set_level(m, 7)
	TestFixtures.check(res, "set_level syncs xp", m.xp == 700 and ExperienceSystem.current_level(m) == 7,
		"xp %d, level %d" % [m.xp, ExperienceSystem.current_level(m)])


static func _case_crit_reward(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var m := _merc("Ada")
	var note: String = CriticalSuccessSystem._apply_entry_effect(m,
		{"effect_dsl": "level_up", "frequency": ""})
	TestFixtures.check(res, "crit level_up", m.xp == 600 and ExperienceSystem.current_level(m) == 6
		and note.contains("LEVEL UP"),
		"xp %d, level %d, note %s" % [m.xp, ExperienceSystem.current_level(m), note])


static func _case_generated_merc(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	MercGenerator.forced_level = 4
	var merc: MercenaryData = MercGenerator.generate(0)
	MercGenerator.forced_level = -1
	var level: int = int(merc.stats.get("level", 0))
	TestFixtures.check(res, "generated xp matches level",
		ExperienceSystem.level_for(merc.xp) == level and merc.xp > 0,
		"xp %d, level %d" % [merc.xp, level])


static func _case_battle_state_total(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a: Array[MercenaryData] = [_merc("A1"), _merc("A2")]
	var b: Array[MercenaryData] = [_merc("B1"), _merc("B2")]
	var state: BattleState = BattleState.create(a, b, null)
	state.record_damage_dealt(a[0], b[0], 3)
	state.record_damage_dealt(a[0], b[0], 2)
	state.record_damage_dealt(a[0], a[1], 4)
	state.record_damage_dealt(a[0], a[0], 1)
	state.record_damage_dealt(a[0], b[1], 0)
	var by_target: Dictionary = state.damage_dealt_total.get(a[0], {})
	TestFixtures.check(res, "total map sums enemy damage", int(by_target.get(b[0], 0)) == 5,
		"expected 5, got %d" % int(by_target.get(b[0], 0)))
	TestFixtures.check(res, "total map skips ally", not by_target.has(a[1]),
		"ally entry present: %s" % str(by_target.has(a[1])))
	TestFixtures.check(res, "total map skips self", not by_target.has(a[0]),
		"self entry present: %s" % str(by_target.has(a[0])))
	TestFixtures.check(res, "total map skips zero", not by_target.has(b[1]),
		"zero entry present: %s" % str(by_target.has(b[1])))
	state.rotate_round_damage()
	var after: Dictionary = state.damage_dealt_total.get(a[0], {})
	TestFixtures.check(res, "total map survives rotate", int(after.get(b[0], 0)) == 5,
		"expected 5, got %d" % int(after.get(b[0], 0)))


static func _case_random_difficulty(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var seen: Dictionary = {}
	var bad: int = 0
	for _i: int in range(200):
		var d: float = ContractGenerator.roll_difficulty()
		var steps: float = d * 2.0
		if steps != floor(steps) or steps < 1.0 or steps > 10.0:
			bad += 1
		seen[d] = true
	TestFixtures.check(res, "roll_difficulty steps", bad == 0, "%d of 200 outside 0.5 to 5 in halves" % bad)
	TestFixtures.check(res, "roll_difficulty spread", seen.size() >= 5, "%d distinct values of 10" % seen.size())
	if not ContractLibrary.contract_type_names().is_empty():
		#The case builds no team, so the roster is left empty and generate() draws at the level 1 fallback.
		GuildRoster.reset()
		var off: int = 0
		var no_level: int = 0
		for _i: int in range(20):
			var c: ContractData = ContractGenerator.generate()
			if c == null:
				off += 1
				continue
			if c.contract_level < 1:
				no_level += 1
			var c_steps: float = c.difficulty * 2.0
			if c_steps != floor(c_steps) or c_steps < 1.0 or c_steps > 10.0:
				off += 1
		TestFixtures.check(res, "generated difficulty steps", off == 0, "%d of 20 outside 0.5 to 5 in halves" % off)
		TestFixtures.check(res, "generated contract level", no_level == 0, "%d of 20 under level 1" % no_level)
	var fresh := ContractData.new()
	TestFixtures.check(res, "new contract difficulty unset", fresh.difficulty == 0.0,
		"expected 0.0, got %s" % str(fresh.difficulty))


static func _case_dot_credit(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var e := _merc("Foe")
	var ta: Array[MercenaryData] = [a]
	var te: Array[MercenaryData] = [e]
	var state: BattleState = BattleState.create(ta, te, null)
	var hp_before: int = e.current_hp
	StateCascade.apply_state(e, ConstStates.BURNING, a)
	BattleStateUpdater.apply_dot_effects(e, state)
	var by_target: Dictionary = state.damage_dealt_total.get(a, {})
	TestFixtures.check(res, "dot credits its source", int(by_target.get(e, 0)) == 1,
		"expected 1, got %d" % int(by_target.get(e, 0)))
	TestFixtures.check(res, "dot burns the target", e.current_hp == hp_before - 1,
		"hp %d to %d" % [hp_before, e.current_hp])
	e.current_hp = 0
	var lines: Array[String] = ExperienceSystem.award_encounter(ta, te, state.damage_dealt_total, "Skirmish")
	TestFixtures.check(res, "dot kill pays the full tier", a.xp == 510 and lines.size() == 1,
		"%d lines, xp %d" % [lines.size(), a.xp])
	var f := _merc("Foe Two")
	var tf: Array[MercenaryData] = [f]
	var state_two: BattleState = BattleState.create(ta, tf, null)
	StateCascade.apply_state(f, ConstStates.BURNING)
	BattleStateUpdater.apply_dot_effects(f, state_two)
	TestFixtures.check(res, "sourceless dot credits nobody", state_two.damage_dealt_total.is_empty(),
		"%d attackers recorded" % state_two.damage_dealt_total.size())


#A check outcome as CheckEventResolver writes it.
static func _check(roller: MercenaryData, passed: bool, needed: int, successes: int, critical: bool = false,
		opposed: bool = false) -> Dictionary:
	return {"event": "check:Test", "success": passed, "roller": roller.merc_uid, "needed": needed,
		"successes": successes, "critical": critical, "opposed": opposed}


#A battle outcome; the fight tallies come from LifepathTally.
static func _fight() -> Dictionary:
	var abandoned: Array[MercenaryData] = []
	return {"event": "Skirmish", "event_type": "Battle", "success": true, "foes_abandoned": abandoned}


static func _case_mvp_checks(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var c := _merc("Cass")
	var scenario_run := _rescue_run([a, b, c], 1.0, "Succeeded")
	scenario_run.outcomes.append(_check(a, true, 1, 1))
	scenario_run.outcomes.append(_check(b, true, 2, 3))
	scenario_run.outcomes.append(_check(c, false, 3, 2))
	scenario_run.outcomes.append({"event": "timeline:Test", "event_type": "Primary", "success": true})
	LifepathTally.record_damage_dealt_total(a, 40)
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp check only contract picks the best roller", scenario_run.mvp_uid == b.merc_uid,
		"mvp %d, b %d" % [scenario_run.mvp_uid, b.merc_uid])
	b.is_dead = true
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp dead top scorer skipped", scenario_run.mvp_uid == a.merc_uid,
		"mvp %d, a %d" % [scenario_run.mvp_uid, a.merc_uid])
	b.is_dead = false
	var duel := _rescue_run([a, b, c], 1.0, "Succeeded")
	var champions: Array[Dictionary] = [{"uid": a.merc_uid, "needed": 2, "successes": 2, "critical": false,
		"won": false}, {"uid": c.merc_uid, "needed": 2, "successes": 3, "critical": false, "won": true}]
	duel.outcomes.append({"event": "Competition", "success": true, "champions": champions})
	ExperienceSystem.pick_mvp(duel)
	TestFixtures.check(res, "mvp competition round champion credited", duel.mvp_uid == c.merc_uid,
		"mvp %d, c %d" % [duel.mvp_uid, c.merc_uid])


#Two check units against 3 per fight: one fight leaves the roller ahead, a second shifts it to the bigger damage share.
static func _case_mvp_fights(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var scenario_run := _rescue_run([a, b], 1.0, "Succeeded")
	scenario_run.outcomes.append(_fight())
	LifepathTally.record_damage_dealt_total(a, 10)
	LifepathTally.record_damage_dealt_total(b, 5)
	LifepathTally.record_kill(b)
	LifepathTally.record_kill(b)
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp fight only contract", scenario_run.mvp_uid == b.merc_uid,
		"mvp %d, b %d" % [scenario_run.mvp_uid, b.merc_uid])
	LifepathTally.clear()
	var mixed := _rescue_run([a, b], 1.0, "Succeeded")
	mixed.outcomes.append(_check(a, true, 1, 1))
	mixed.outcomes.append(_check(a, true, 1, 1))
	mixed.outcomes.append(_fight())
	LifepathTally.record_damage_dealt_total(a, 10)
	LifepathTally.record_damage_dealt_total(b, 10)
	ExperienceSystem.pick_mvp(mixed)
	var one_fight: int = mixed.mvp_uid
	mixed.outcomes.append(_fight())
	LifepathTally.record_damage_dealt_total(b, 20)
	ExperienceSystem.pick_mvp(mixed)
	TestFixtures.check(res, "mvp two fights sum their tallies",
		one_fight == a.merc_uid and mixed.mvp_uid == b.merc_uid and LifepathTally.damage_dealt_total(b) == 30,
		"one fight %d, two fights %d, a %d b %d, b damage %d" % [one_fight, mixed.mvp_uid, a.merc_uid,
			b.merc_uid, LifepathTally.damage_dealt_total(b)])


static func _case_mvp_credit(res: Dictionary) -> void:
	var cases: Array = [
		[2, 2, false, false, 2.0], [2, 3, false, false, 2.5], [2, 3, true, false, 3.5], [2, 2, false, true, 3.0],
		[2, 1, true, false, 3.0], [3, 5, true, true, 6.5],
	]
	for c: Array in cases:
		var got: float = MvpScore.check_credit(int(c[0]), int(c[1]), bool(c[2]), bool(c[3]))
		TestFixtures.check(res, "mvp credit needed %d successes %d critical %s opposed %s" % [int(c[0]),
			int(c[1]), str(c[2]), str(c[3])], is_equal_approx(got, float(c[4])),
			"expected %.1f, got %.1f" % [float(c[4]), got])
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var scenario_run := _rescue_run([a, b], 1.0, "Succeeded")
	scenario_run.outcomes.append(_check(a, true, 2, 2))
	scenario_run.outcomes.append(_check(b, true, 1, 1, true, true))
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp critical and opposed outscore a plain pass", scenario_run.mvp_uid == b.merc_uid,
		"mvp %d, b %d" % [scenario_run.mvp_uid, b.merc_uid])


#Equal scores fall to raw credit, then damage, then kills, then the leader, then team order.
static func _case_mvp_tie_break(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var scenario_run := _rescue_run([a, b], 1.0, "Succeeded")
	scenario_run.outcomes.append(_check(a, true, 1, 1))
	scenario_run.outcomes.append(_check(b, true, 1, 1))
	LifepathTally.record_damage_dealt_total(b, 3)
	ExperienceSystem.pick_mvp(scenario_run)
	var by_damage: int = scenario_run.mvp_uid
	LifepathTally.record_damage_dealt_total(a, 3)
	LifepathTally.record_kill(a)
	ExperienceSystem.pick_mvp(scenario_run)
	var by_kills: int = scenario_run.mvp_uid
	LifepathTally.record_kill(b)
	scenario_run.leader_uid = b.merc_uid
	ExperienceSystem.pick_mvp(scenario_run)
	var by_leader: int = scenario_run.mvp_uid
	scenario_run.leader_uid = -1
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp tie break damage kills leader order",
		by_damage == b.merc_uid and by_kills == a.merc_uid and by_leader == b.merc_uid and scenario_run.mvp_uid == a.merc_uid,
		"damage %d, kills %d, leader %d, order %d (a %d b %d)" % [by_damage, by_kills, by_leader, scenario_run.mvp_uid,
			a.merc_uid, b.merc_uid])


static func _case_mvp_fallback(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var c := _merc("Cass")
	var scenario_run := _rescue_run([a, b, c], 1.0, "Failed")
	scenario_run.outcomes.append(_check(a, false, 2, 1))
	scenario_run.outcomes.append(_check(b, false, 2, 0))
	scenario_run.leader_uid = c.merc_uid
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp all zero falls back to the leader", scenario_run.mvp_uid == c.merc_uid,
		"mvp %d, c %d" % [scenario_run.mvp_uid, c.merc_uid])
	c.is_dead = true
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp all zero without a leader takes the first", scenario_run.mvp_uid == a.merc_uid,
		"mvp %d, a %d" % [scenario_run.mvp_uid, a.merc_uid])
	c.is_dead = false


#A won round of 2 on 2 is opposed (3) and beats a plain 3 on 4 (3.5) only with its critical (4).
static func _case_mvp_round_bonus(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var c := _merc("Cass")
	var scenario_run := _rescue_run([a, b], 1.0, "Succeeded")
	var plain: Array[Dictionary] = [{"uid": a.merc_uid, "needed": 2, "successes": 2, "critical": false, "won": true}]
	scenario_run.outcomes.append({"event": "Competition", "success": true, "champions": plain})
	scenario_run.outcomes.append(_check(b, true, 2, 3))
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp competition won round gets the opposed bonus", scenario_run.mvp_uid == a.merc_uid,
		"mvp %d, a %d" % [scenario_run.mvp_uid, a.merc_uid])
	var crit := _rescue_run([a, c], 1.0, "Succeeded")
	var champions: Array[Dictionary] = [{"uid": a.merc_uid, "needed": 2, "successes": 2, "critical": false,
		"won": true}]
	crit.outcomes.append({"event": "Competition", "success": true, "champions": champions})
	crit.outcomes.append(_check(c, true, 3, 4))
	ExperienceSystem.pick_mvp(crit)
	var without: int = crit.mvp_uid
	champions[0]["critical"] = true
	ExperienceSystem.pick_mvp(crit)
	TestFixtures.check(res, "mvp competition won round critical gets +1",
		without == c.merc_uid and crit.mvp_uid == a.merc_uid,
		"without %d, with %d (a %d c %d)" % [without, crit.mvp_uid, a.merc_uid, c.merc_uid])


#Ada's two passes weigh 0.4 against one fight's 0.6; the lost member's damage cuts Bran to 0.12, below that member.
static func _case_mvp_took_part(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var c := _merc("Cass")
	var scenario_run := _rescue_run([a, b, c], 1.0, "Succeeded")
	scenario_run.outcomes.append(_check(a, true, 1, 1))
	scenario_run.outcomes.append(_check(a, true, 1, 1))
	scenario_run.outcomes.append(_fight())
	LifepathTally.record_damage_dealt_total(b, 10)
	c.is_dead = true
	var dead: Array[MercenaryData] = [c]
	scenario_run.remove_dead(dead)
	ExperienceSystem.pick_mvp(scenario_run)
	var before: int = scenario_run.mvp_uid
	LifepathTally.record_damage_dealt_total(c, 40)
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp dead member damage counts in team totals",
		before == b.merc_uid and scenario_run.mvp_uid == a.merc_uid,
		"before %d, after %d (a %d b %d)" % [before, scenario_run.mvp_uid, a.merc_uid, b.merc_uid])
	c.is_dead = false
	for gone: String in ["departed", "kidnapped"]:
		LifepathTally.clear()
		var away := _rescue_run([a, b, c], 1.0, "Succeeded")
		away.outcomes.append(_check(a, true, 1, 1))
		away.outcomes.append(_check(a, true, 1, 1))
		away.outcomes.append(_fight())
		LifepathTally.record_damage_dealt_total(b, 10)
		var left: Array[MercenaryData] = [c]
		if gone == "departed":
			away.remove_departed(left)
		else:
			away.remove_kidnapped(left)
		ExperienceSystem.pick_mvp(away)
		var away_before: int = away.mvp_uid
		LifepathTally.record_damage_dealt_total(c, 40)
		ExperienceSystem.pick_mvp(away)
		TestFixtures.check(res, "mvp %s member counts in team totals and is not picked" % gone,
			away_before == b.merc_uid and away.mvp_uid == a.merc_uid and away.took_part().has(c),
			"before %d, after %d (a %d b %d c %d), took part %d" % [away_before, away.mvp_uid, a.merc_uid,
			b.merc_uid, c.merc_uid, away.took_part().size()])
	LifepathTally.clear()


#A Competition's War bout weighs 3 units like a battle, so Bran's damage outweighs Ada's two passes.
static func _case_mvp_war_bout(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var b := _merc("Bran")
	var scenario_run := _rescue_run([a, b], 1.0, "Succeeded")
	var champions: Array[Dictionary] = []
	var competition: Dictionary = {"event": "Competition", "success": true, "champions": champions}
	scenario_run.outcomes.append(_check(a, true, 1, 1))
	scenario_run.outcomes.append(_check(a, true, 1, 1))
	scenario_run.outcomes.append(competition)
	LifepathTally.record_damage_dealt_total(b, 10)
	ExperienceSystem.pick_mvp(scenario_run)
	var no_bout: int = scenario_run.mvp_uid
	competition["war_bouts"] = 1
	ExperienceSystem.pick_mvp(scenario_run)
	TestFixtures.check(res, "mvp war bout adds 3 fight units", no_bout == a.merc_uid and scenario_run.mvp_uid == b.merc_uid,
		"no bout %d, one bout %d (a %d b %d)" % [no_bout, scenario_run.mvp_uid, a.merc_uid, b.merc_uid])


#A kill counts for a campaign merc on the other side; an encounter award adds its xp to the tally.
static func _case_kill_tally(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var ally := _merc("Bran")
	var e := _merc("Foe")
	e.merc_uid = 0
	var ta: Array[MercenaryData] = [a, ally]
	var te: Array[MercenaryData] = [e]
	var state: BattleState = BattleState.create(ta, te, null)
	var lines: Array[String] = []
	BattleStateUpdater.kill(e, a, state, lines, "dies", "dies", false)
	BattleStateUpdater.kill(ally, a, state, lines, "dies", "dies", false)
	BattleStateUpdater.kill(a, e, state, lines, "dies", "dies", false)
	TestFixtures.check(res, "kill tally counts enemies only", LifepathTally.kill_count(a) == 1,
		"kills %d" % LifepathTally.kill_count(a))
	a.is_dead = false
	ally.is_dead = false
	var dealt: Dictionary = {a: {e: 3}}
	ExperienceSystem.award_encounter(ta, te, dealt, "Skirmish")
	TestFixtures.check(res, "battle xp tally", LifepathTally.battle_xp(a) == 10 and LifepathTally.battle_xp(ally) == 5,
		"a %d, ally %d" % [LifepathTally.battle_xp(a), LifepathTally.battle_xp(ally)])


#A War bout pays half the normal award, rounded down the way an assist halves: hit 10 to 5, assist 5 to 2.
static func _case_war_bout_xp(res: Dictionary) -> void:
	TestFixtures.reset_campaign()
	var a := _merc("Ada")
	var ally := _merc("Bran")
	var e := _merc("Foe")
	e.merc_uid = 0
	e.is_dead = true
	var ta: Array[MercenaryData] = [a, ally]
	var te: Array[MercenaryData] = [e]
	var dealt: Dictionary = {a: {e: 3}}
	var lines: Array[String] = ExperienceSystem.award_encounter(ta, te, dealt, "Competition of War", true)
	TestFixtures.check(res, "war bout xp is half the normal award",
		a.xp == 505 and ally.xp == 502 and LifepathTally.battle_xp(a) == 5 and LifepathTally.battle_xp(ally) == 2
		and lines.size() == 2,
		"xp a %d ally %d, tally a %d ally %d, %d lines" % [a.xp, ally.xp, LifepathTally.battle_xp(a),
			LifepathTally.battle_xp(ally), lines.size()])
