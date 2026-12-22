class_name TimelineContractTests

#Timeline style contracts: the TimelineRunner walk, steps, roles, minutes, consequences, hours and odds hooks.
#Run: godot --headless --path . -- --timelinecontract-tests

const CAT := "Get Cat from Tree"
const TWO_CHECKS := "a=check:Get Cat from Tree ; b=check:Get Cat from Tree fail"
const FLAGGED := "a=check:Get Cat from Tree fail ; b=check:Get Cat from Tree fail"
const CHECK_BATTLE := "a=check:Get Cat from Tree ; b=event:Fight Bandits fail"
const BRANCH := "a=check:Get Cat from Tree ; b=check:Get Cat from Tree ; c=check:Get Cat from Tree if a.failure ; d=check:Get Cat from Tree fail"
const ROLE := "a=check:Get Cat from Tree role=Driver ; b=check:Get Cat from Tree fail"
const LEADER := "a=check:Get Cat from Tree role=Leader ; b=check:Get Cat from Tree fail"
const SHADY := "a=check:Get Cat from Tree unsavory=40 ; b=check:Get Cat from Tree fail"
const CFG := "a=event:Chase cfg=chase=vehicle ; b=check:Get Cat from Tree fail"
const TIMED := "a=event:Fight Bandits time=150 ; b=check:Get Cat from Tree fail"
const CONS := "a=event:Fight Bandits role=Driver cons=hp -2, guild -1 ; b=check:Get Cat from Tree fail"
const RETRY := "a=event:Fight Bandits cons=retry -1 ; b=check:Get Cat from Tree fail"
const HOURS := "a=check:Get Cat from Tree ; c=check:Get Cat from Tree if a.failure ; b=event:Fight Bandits time=150 fail"
const MISS_CHECK := "a=check:No Such Check ; b=check:Get Cat from Tree fail"
const MISS_EVENT := "a=event:No Such Event ; b=check:Get Cat from Tree fail"
const MISHAP_STEP := "a=check:Get Cat from Tree ; b=mishap:Tavern Brawl chance=50 if a.success fail ; c=check:Get Cat from Tree fail"
const BROKEN := "a=event:Fight Bandits"
const STRAY := "a=event:Fight Bandits role=Driver ; b=event:Fight Bandits fail"
const PASS_ROLL := 1
const FAIL_ROLL := 99
const RETRY_LINE := "STEP CONSEQUENCE: retry has no meaning for an event, ignored"
#A contract site and the town a night rests in, with different area knowledges and terrain environments.
const HALT_SITE := "Zukei"
const HALT_TOWN := "Cathistii"
const HALT_SEED := 4242
const HALT_SEED_TRIES := 64


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	ContractResourceBuilder.build_all()
	var saved_logs: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	_case_library(res)
	await _case_router(res)
	var held: Verdicts = await _case_verdicts(res)
	await _case_missing(res)
	await _case_minutes(res)
	_case_summary(res, held)
	await _case_consequence(res)
	await _case_reward(res)
	await _case_roles(res)
	_case_board_roles(res)
	await _case_config(res)
	await _case_battle(res)
	await _case_halt_terrain(res)
	_case_board(res)
	_case_harness_run(res, held.ten)
	await _case_contract_cc(res)
	await _case_mishaps(res)
	await _case_mishap_step(res)
	_case_run_roles(res)
	_case_harness_generate(res)
	TimelineRunner.forced_results.clear()
	TimelineRunner.forced_mishap_rolls.clear()
	ChaseResolver.reset()
	CheckStore.reset()
	CheckSystem.forced_rolls.clear()
	CampaignClock.reset()
	EncounterLogger.suppressed = saved_logs
	return TestFixtures.summarize(res, "TIMELINECONTRACT")


static func _contract(tag: String, cell: String, roles: Array[String] = []) -> ContractData:
	var contract := ContractData.new()
	contract.contract_name = "TL " + tag
	contract.style = "timeline"
	contract.completion = cell
	contract.assigned_primary_event = TimelineRunner.PRIMARY_PREFIX + contract.contract_name
	contract.roles.assign(roles)
	contract.contract_level = 5
	contract.difficulty = 2.0
	contract.time_minutes = 0
	contract.event_config = ""
	return contract


static func _team(n: int, prefix: String = "TL", extras: Dictionary = {}) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	for i: int in range(n):
		out.append(TestFixtures.fixed_merc("%s %d" % [prefix, i + 1], extras))
	return out


#The contract's primary run through the manager with the forced step results held for the walk only.
#roll_count forced check rolls of roll are held for the walk the same way.
static func _walk(contract: ContractData, team: Array[MercenaryData], leader_uid: int = -1,
		roles: Dictionary = {}, forced: Dictionary = {}, roll: int = 0, roll_count: int = 0) -> ContractRun:
	TimelineRunner.forced_results = forced.duplicate()
	CheckSystem.forced_rolls.clear()
	for _i: int in range(roll_count):
		CheckSystem.forced_rolls.append(roll)
	var contract_run: ContractRun = ContractRun.make(contract, team, Callable(), leader_uid)
	contract_run.roles = roles
	await ContractManager.run_one_event(contract_run, ContractLibrary.event(contract.assigned_primary_event),
		contract.assigned_primary_event, true)
	TimelineRunner.forced_results.clear()
	CheckSystem.forced_rolls.clear()
	return contract_run


#Fixed mercs carry no action set; a real battle turn needs the default one.
static func _armed(team: Array[MercenaryData]) -> Array[MercenaryData]:
	var actions: MercActionSet = ActionSheet.default_set()
	for merc: MercenaryData in team:
		merc.action_set = actions
	return team


static func _summary(contract_run: ContractRun) -> Dictionary:
	return contract_run.outcomes.back() if not contract_run.outcomes.is_empty() else {}


static func _outcome(contract_run: ContractRun, index: int) -> Dictionary:
	return contract_run.outcomes[index] if index < contract_run.outcomes.size() else {}


static func _starts(lines: Array[String], head: String) -> bool:
	return TestFixtures.count_lines(lines, head, true) > 0


static func _hp(team: Array[MercenaryData]) -> Array[int]:
	var out: Array[int] = []
	for merc: MercenaryData in team:
		out.append(merc.current_hp)
	return out


static func _case_library(res: Dictionary) -> void:
	var made: ContractData = ContractGenerator.generate_row(_contract("gen", TWO_CHECKS), 5, 2.0, "")
	var assigned: String = made.assigned_primary_event if made != null else "<null>"
	TestFixtures.check(res, "timeline: sentinel primary", assigned == "timeline:TL gen", "assigned '%s'" % assigned)

	var stand: EventData = ContractLibrary.event("timeline:TL x")
	var bandits: EventData = ContractLibrary.event("Fight Bandits")
	var fields_ok: bool = stand != null and stand.event_name == "timeline:TL x" and stand.event_type == "Primary" \
		and stand.success_formula == "Timeline" and not stand.fail_ends_contract and stand.is_timeline()
	TestFixtures.check(res, "timeline: stand-in fields",
		fields_ok and bandits != null and not bandits.is_timeline(),
		"stand %s bandits %s" % ["null" if stand == null else "%s %s %s %s" % [stand.event_name, stand.event_type,
			stand.success_formula, str(stand.fail_ends_contract)], "null" if bandits == null else str(bandits.is_timeline())])

	TestFixtures.check(res, "timeline: has_event true",
		ContractLibrary.has_event("Fight Bandits") and ContractLibrary.has_event("Chase"),
		"bandits %s chase %s" % [str(ContractLibrary.has_event("Fight Bandits")), str(ContractLibrary.has_event("Chase"))])

	var wrong: Array[String] = []
	for name: String in ["", "No Such Event", "check:Get Cat from Tree", "timeline:Fight Bandits"]:
		if ContractLibrary.has_event(name):
			wrong.append("'%s'" % name)
	TestFixtures.check(res, "timeline: has_event false", wrong.is_empty(), "true for %s" % str(wrong))


static func _case_router(res: Dictionary) -> void:
	var contract: ContractData = _contract("route", TWO_CHECKS)
	var contract_run: ContractRun = ContractRun.make(contract, _team(3), Callable())
	TimelineRunner.forced_results = {"a": true, "b": true}
	var out: Dictionary = await EventRunner.run(ContractLibrary.event(contract.assigned_primary_event), contract_run)
	TimelineRunner.forced_results.clear()
	TestFixtures.check(res, "timeline: event runner routes",
		bool(out.get("clocked", false)) and int(out.get("steps", 0)) == 2
		and _starts(contract_run.log_lines, "EVENT START: timeline:"),
		"clocked %s steps %d" % [str(out.get("clocked", false)), int(out.get("steps", 0))])


#The walks later cases read back: six with its outcome count before arrive_home, and ten.
class Verdicts:
	var six: ContractRun
	var six_size: int
	var ten: ContractRun


static func _case_verdicts(res: Dictionary) -> Verdicts:
	var held := Verdicts.new()
	var six: ContractRun = await _walk(_contract("six", TWO_CHECKS), _team(3), -1, {}, {"a": true, "b": true})
	held.six_size = six.outcomes.size()
	held.six = six
	ContractManager.arrive_home(six)
	TestFixtures.check(res, "timeline: all success verdict", six.verdict == BoardEntry.STATUS_SUCCEEDED,
		"verdict %s" % six.verdict)

	var flagged: ContractRun = await _walk(_contract("flag", FLAGGED), _team(3), -1, {}, {"a": false, "b": true})
	var flagged_out: Dictionary = _summary(flagged)
	TestFixtures.check(res, "timeline: flagged failure ends",
		not bool(flagged_out.get("success", true)) and String(flagged_out.get("failed_step", "")) == "a " + CAT
		and flagged.failed_event == "a " + CAT,
		"success %s failed_step '%s' failed_event '%s'" % [str(flagged_out.get("success", true)),
			String(flagged_out.get("failed_step", "")), flagged.failed_event])
	TestFixtures.check(res, "timeline: later steps skipped",
		_starts(flagged.log_lines, "TIMELINE SKIP: b " + CAT) and not _starts(flagged.log_lines, "TIMELINE STEP b ")
		and int(flagged_out.get("steps", -1)) == 1
		and _starts(flagged.log_lines, "TIMELINE RESULT: FAILED, 1 of 2 steps ran"),
		"steps %d" % int(flagged_out.get("steps", -1)))
	ContractManager.arrive_home(flagged)
	TestFixtures.check(res, "timeline: flagged failure verdict", flagged.verdict == BoardEntry.STATUS_FAILED,
		"verdict %s" % flagged.verdict)

	var ten: ContractRun = await _walk(_contract("ten", TWO_CHECKS), _team(3), -1, {}, {"a": false, "b": true})
	held.ten = ten
	var ten_out: Dictionary = _summary(ten)
	TestFixtures.check(res, "timeline: unflagged failure continues",
		bool(ten_out.get("success", false)) and int(ten_out.get("steps", 0)) == 2 and ten.failed_event == "",
		"success %s steps %d failed_event '%s'" % [str(ten_out.get("success", false)), int(ten_out.get("steps", 0)),
			ten.failed_event])

	var order: ContractRun = await _walk(_contract("order", BRANCH), _team(3), -1, {},
		{"a": false, "b": true, "c": true, "d": true})
	var at: Array[int] = []
	for id: String in ["a", "b", "c", "d"]:
		at.append(ContractFixtures.index_of_prefix(order.log_lines, "TIMELINE STEP %s " % id))
	var rising: bool = at[0] >= 0
	for i: int in range(1, at.size()):
		rising = rising and at[i] > at[i - 1]
	TestFixtures.check(res, "timeline: branch on failure order", rising, "indexes %s" % str(at))

	var skip: ContractRun = await _walk(_contract("skip", BRANCH), _team(3), -1, {},
		{"a": true, "b": true, "c": true, "d": true})
	TestFixtures.check(res, "timeline: branch skipped on success",
		_starts(skip.log_lines, "TIMELINE SKIP: c " + CAT) and int(_summary(skip).get("steps", 0)) == 3,
		"steps %d" % int(_summary(skip).get("steps", 0)))

	TestFixtures.check(res, "timeline: forced results hook",
		not _starts(ten.log_lines, "CHECK:") and String(_outcome(ten, 0).get("step", "")) == "a"
		and String(_outcome(ten, 1).get("step", "")) == "b",
		"steps '%s' '%s'" % [String(_outcome(ten, 0).get("step", "")), String(_outcome(ten, 1).get("step", ""))])
	return held


static func _case_missing(res: Dictionary) -> void:
	var check: ContractRun = await _walk(_contract("misscheck", MISS_CHECK), _team(3), -1, {}, {"b": true})
	TestFixtures.check(res, "timeline: missing check",
		_starts(check.log_lines, "EVENT MISSING: check:No Such Check")
		and _starts(check.log_lines, "TIMELINE STEP a No Such Check: failure (60 min)")
		and bool(_summary(check).get("success", false)),
		"success %s" % str(_summary(check).get("success", false)))

	var event: ContractRun = await _walk(_contract("missevent", MISS_EVENT), _team(3), -1, {}, {"b": true})
	TestFixtures.check(res, "timeline: missing event",
		_starts(event.log_lines, "EVENT MISSING: No Such Event")
		and not _starts(event.log_lines, "EVENT START: No Such Event"),
		"missing line %s" % str(_starts(event.log_lines, "EVENT MISSING: No Such Event")))

	var broken: ContractRun = await _walk(_contract("broken", BROKEN), _team(3))
	var broken_out: Dictionary = _summary(broken)
	TestFixtures.check(res, "timeline: broken cell",
		_starts(broken.log_lines, "TIMELINE BROKEN: Timeline needs at least 2 steps, has 1")
		and not bool(broken_out.get("success", true)) and int(broken_out.get("steps", -1)) == 0
		and broken.failed_event == "timeline" and broken.outcomes.size() == 1,
		"success %s steps %d failed_event '%s' outcomes %d" % [str(broken_out.get("success", true)),
			int(broken_out.get("steps", -1)), broken.failed_event, broken.outcomes.size()])


static func _case_minutes(res: Dictionary) -> void:
	CampaignClock.reset()
	var timed: ContractRun = await _walk(_contract("timed", TIMED), _team(3), -1, {}, {"a": true, "b": true})
	var first: int = int(_outcome(timed, 0).get("minutes", 0))
	TestFixtures.check(res, "timeline: step time minutes",
		first == 150 and _starts(timed.log_lines, "TIMELINE STEP a Fight Bandits: success (150 min)"),
		"minutes %d" % first)
	var second: int = int(_outcome(timed, 1).get("minutes", 0))
	TestFixtures.check(res, "timeline: default minutes", second == CampaignClock.EVENT_MINUTES, "minutes %d" % second)
	TestFixtures.check(res, "timeline: clock sum", CampaignClock.now() == 150 + CampaignClock.EVENT_MINUTES,
		"clock %d" % CampaignClock.now())
	CampaignClock.reset()

	var real: ContractRun = await _walk(_contract("real", TWO_CHECKS), _team(3), -1, {}, {"b": true}, PASS_ROLL, 10)
	var step: Dictionary = _outcome(real, 0)
	var product: int = int(CheckStore.parse(CheckStore.find(CAT))["minutes"]) * int(step.get("attempts", 0))
	var want: int = product if product > 0 else CampaignClock.EVENT_MINUTES
	TestFixtures.check(res, "timeline: resolver minutes", int(step.get("minutes", 0)) == want,
		"minutes %d want %d" % [int(step.get("minutes", 0)), want])
	TestFixtures.check(res, "timeline: real check step",
		String(step.get("check", "")) == CAT and _starts(real.log_lines, "CHECK: %s roller " % CAT),
		"check '%s'" % String(step.get("check", "")))
	CampaignClock.reset()


static func _case_summary(res: Dictionary, held: Verdicts) -> void:
	var ten: ContractRun = held.ten
	var out: Dictionary = _summary(ten)
	var missing: Array[String] = []
	for key: String in ["success", "steps", "failed_step", "consequences"]:
		if not out.has(key):
			missing.append(key)
	TestFixtures.check(res, "timeline: summary keys",
		String(out.get("event", "")) == "timeline:TL ten" and String(out.get("event_type", "")) == "Primary"
		and int(out.get("minutes", -1)) == 0 and bool(out.get("clocked", false)) and missing.is_empty(),
		"event '%s' type '%s' minutes %d missing %s" % [String(out.get("event", "")), String(out.get("event_type", "")),
			int(out.get("minutes", -1)), str(missing)])

	var six: ContractRun = held.six
	TestFixtures.check(res, "timeline: outcomes hold steps and summary",
		held.six_size == 3 and String(_outcome(six, 0).get("step", "")) == "a"
		and String(_outcome(six, 1).get("step", "")) == "b"
		and String(_outcome(six, 2).get("event", "")) == six.contract.assigned_primary_event,
		"size %d" % held.six_size)


static func _case_consequence(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3)
	var lost: ContractRun = await _walk(_contract("cons", CONS), team, team[0].merc_uid,
		{team[1].merc_uid: "Driver"}, {"a": false, "b": true})
	var step_lines: Array[String] = ContractFixtures.strings(_outcome(lost, 0).get("consequences", []))
	var summary_lines: Array[String] = ContractFixtures.strings(_summary(lost).get("consequences", []))
	var joined: bool = not step_lines.is_empty()
	for line: String in step_lines:
		joined = joined and summary_lines.has(line)
	TestFixtures.check(res, "timeline: step consequence fires",
		team[1].current_hp == 16 and team[0].current_hp == 20 and _starts(lost.log_lines, "STEP CONSEQUENCE: TL 2 loses")
		and _starts(lost.log_lines, "STEP CONSEQUENCE: guild opinion -1 for 3 mercs") and joined,
		"hp %s step %s summary %s" % [str(_hp(team)), str(step_lines), str(summary_lines)])

	var retry: ContractRun = await _walk(_contract("retry", RETRY), _team(3), -1, {}, {"a": false, "b": true})
	var retry_count: int = 0
	for line: String in retry.log_lines:
		if line == RETRY_LINE:
			retry_count += 1
	TestFixtures.check(res, "timeline: retry ignored", retry_count == 1, "lines %d" % retry_count)

	var calm_team: Array[MercenaryData] = _team(3)
	var calm: ContractRun = await _walk(_contract("calm", CONS), calm_team, calm_team[0].merc_uid,
		{calm_team[1].merc_uid: "Driver"}, {"a": true, "b": true})
	var whole: bool = true
	for merc: MercenaryData in calm_team:
		whole = whole and merc.current_hp == 20
	TestFixtures.check(res, "timeline: no consequence on success",
		not TestFixtures.has_line(calm.log_lines, "STEP CONSEQUENCE") and whole, "hp %s" % str(_hp(calm_team)))


static func _carry(contract_run: ContractRun, index: int) -> int:
	return int(_outcome(contract_run, index).get("carry", -99))


static func _case_reward(res: Dictionary) -> void:
	var three: String = "a=check:%s reward=%s ; b=check:%s ; c=check:%s fail"
	var forward: ContractRun = await _walk(_contract("fwd", three % [CAT, "forward", CAT, CAT]), _team(3), -1,
		{}, {"a": 3}, PASS_ROLL, 200)
	TestFixtures.check(res, "timeline: reward forward carries", _carry(forward, 1) == 3 and _carry(forward, 2) == 3
		and forward.log_lines.has("TIMELINE REWARD a: +3 dice going forward") and _starts(forward.log_lines, "CARRIED DICE: +3"),
		"carry %d %d" % [_carry(forward, 1), _carry(forward, 2)])
	var next: ContractRun = await _walk(_contract("next", three % [CAT, "next", CAT, CAT]), _team(3), -1,
		{}, {"a": 3}, PASS_ROLL, 200)
	TestFixtures.check(res, "timeline: reward next once", _carry(next, 1) == 3 and _carry(next, 2) == 0
		and next.log_lines.has("TIMELINE REWARD a: +3 dice next step"),
		"carry %d %d" % [_carry(next, 1), _carry(next, 2)])
	var lost: ContractRun = await _walk(_contract("lost", three % [CAT, "forward", CAT, CAT]), _team(3), -1,
		{}, {"a": false}, PASS_ROLL, 200)
	TestFixtures.check(res, "timeline: failed step grants nothing", _carry(lost, 1) == 0 and _carry(lost, 2) == 0
		and not _starts(lost.log_lines, "TIMELINE REWARD"), "carry %d %d" % [_carry(lost, 1), _carry(lost, 2)])
	var capped: ContractRun = await _walk(_contract("cap", three % [CAT, "forward", CAT, CAT]), _team(3), -1,
		{}, {"a": 9}, PASS_ROLL, 200)
	TestFixtures.check(res, "timeline: reward capped", _carry(capped, 1) == TimelineRunner.REWARD_CAP,
		"carry %d" % _carry(capped, 1))

	var row: Dictionary = CheckStore.find(CAT).duplicate()
	row["Consequence"] = "flaws 2"
	var rows: Array[Dictionary] = [row]
	CheckStore.test_rows.assign(rows)
	var flawed: ContractRun = await _walk(_contract("flaws", "a=check:%s ; b=check:%s ; c=check:%s fail" % [CAT, CAT, CAT]),
		_team(3), -1, {}, {"b": true}, FAIL_ROLL, 200)
	TestFixtures.check(res, "timeline: check flaws carry", _carry(flawed, 0) == 0 and _carry(flawed, 2) == -2
		and flawed.log_lines.has("CHECK CONSEQUENCE: +2 flaws going forward") and _starts(flawed.log_lines, "CARRIED DICE: -2"),
		"carry %d %d" % [_carry(flawed, 0), _carry(flawed, 2)])
	CheckStore.reset()

	var hurt: ContractRun = await _walk(_contract("evflaws", "a=event:Fight Bandits cons=flaws 1 ; b=check:%s fail" % CAT),
		_team(3), -1, {}, {"a": false}, PASS_ROLL, 200)
	TestFixtures.check(res, "timeline: event flaws carry", _carry(hurt, 1) == -1
		and hurt.log_lines.has("STEP CONSEQUENCE: +1 flaws going forward"), "carry %d" % _carry(hurt, 1))

	var scoped: String = "a=event:Fight Bandits cons=hp -2 all, ep -1 ; b=check:%s fail" % CAT
	var scoped_back: String = TimelineGrammar.format(TimelineGrammar.parse(scoped))
	var scoped_cons: String = (TimelineGrammar.parse(scoped)[0] as TimelineGrammar.Step).cons
	TestFixtures.check(res, "timeline: cons scope survives", TimelineGrammar.error(scoped) == "" and scoped_back == scoped
		and scoped_cons == "hp -2 all, ep -1", "%s | %s" % [scoped_back, scoped_cons])


#Three mercs where TL 1 is the best suited roller for CAT.
static func _strong_first_team() -> Array[MercenaryData]:
	var team: Array[MercenaryData] = _team(3)
	team[0].stats["dexterity"] = 6
	team[0].stats["wile"] = 6
	return team


static func _case_roles(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3)
	var driver: ContractRun = await _walk(_contract("role", ROLE), team, team[2].merc_uid,
		{team[1].merc_uid: "Driver"}, {"b": true}, PASS_ROLL, 10)
	TestFixtures.check(res, "timeline: role holder rolls", _starts(driver.log_lines, "CHECK: %s roller TL 2 (" % CAT),
		"roller line %d" % ContractFixtures.index_of_prefix(driver.log_lines, "CHECK: %s roller " % CAT))

	var lead_team: Array[MercenaryData] = _strong_first_team()
	var lead: ContractRun = await _walk(_contract("leader", LEADER), lead_team, lead_team[2].merc_uid,
		{}, {"b": true}, PASS_ROLL, 10)
	var holders: Array[MercenaryData] = lead.holders("Leader")
	TestFixtures.check(res, "timeline: leader role rolls",
		_starts(lead.log_lines, "CHECK: %s roller TL 3 (" % CAT) and holders.size() == 1 and holders[0] == lead_team[2],
		"holders %s" % str(lead.merc_names(holders)))

	var fallback_line: String = "CHECK: no living Driver for %s, best suited rolls" % CAT
	var nobody: ContractRun = await _walk(_contract("nobody", ROLE), _team(3), -1, {}, {"b": true})
	var dead_team: Array[MercenaryData] = _team(3)
	dead_team[1].is_dead = true
	var dead: ContractRun = await _walk(_contract("dead", ROLE), dead_team, -1, {dead_team[1].merc_uid: "Driver"},
		{"b": true})
	var shown: Array[bool] = []
	for fall: ContractRun in [nobody, dead]:
		var at: int = ContractFixtures.index_of_prefix(fall.log_lines, fallback_line)
		shown.append(at >= 0 and ContractFixtures.index_of_prefix(fall.log_lines, "CHECK: %s roller " % CAT, at + 1) > at)
	TestFixtures.check(res, "timeline: role fallback", shown.size() == 2 and shown[0] and shown[1],
		"runs %s" % str(shown))

	var leader_line: String = "CHECK: no living Driver for %s, leader rolls" % CAT
	var weak_lead: Array[MercenaryData] = _strong_first_team()
	var led: ContractRun = await _walk(_contract("led", ROLE), weak_lead, weak_lead[2].merc_uid, {}, {"b": true}, PASS_ROLL, 10)
	TestFixtures.check(res, "timeline: no holder leader rolls", ContractFixtures.index_of_prefix(led.log_lines, leader_line) >= 0
		and _starts(led.log_lines, "CHECK: %s roller TL 3 (" % CAT),
		"line %d" % ContractFixtures.index_of_prefix(led.log_lines, leader_line))

	var dead_driver: Array[MercenaryData] = _strong_first_team()
	dead_driver[1].is_dead = true
	var gone: ContractRun = await _walk(_contract("gone", ROLE), dead_driver, dead_driver[2].merc_uid,
		{dead_driver[1].merc_uid: "Driver"}, {"b": true}, PASS_ROLL, 10)
	TestFixtures.check(res, "timeline: dead holder leader rolls",
		ContractFixtures.index_of_prefix(gone.log_lines, leader_line) >= 0
		and _starts(gone.log_lines, "CHECK: %s roller TL 3 (" % CAT),
		"line %d" % ContractFixtures.index_of_prefix(gone.log_lines, leader_line))

	var both_dead: Array[MercenaryData] = _strong_first_team()
	both_dead[1].is_dead = true
	both_dead[2].is_dead = true
	var best: ContractRun = await _walk(_contract("best", ROLE), both_dead, both_dead[2].merc_uid,
		{both_dead[1].merc_uid: "Driver"}, {"b": true}, PASS_ROLL, 10)
	TestFixtures.check(res, "timeline: leader dead best suited rolls",
		ContractFixtures.index_of_prefix(best.log_lines, fallback_line) >= 0
		and ContractFixtures.index_of_prefix(best.log_lines, leader_line) < 0
		and _starts(best.log_lines, "CHECK: %s roller TL 1 (" % CAT),
		"line %d" % ContractFixtures.index_of_prefix(best.log_lines, fallback_line))



static func _case_board_roles(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3)
	var board := ContractBoard.new()
	var entry: BoardEntry = board.post(_contract("board", TWO_CHECKS), 0)
	var roles: Dictionary = {team[1].merc_uid: "Driver"}
	var scheduler: ContractScheduler = board.activate(entry.id, team, 240, 0, Callable(), team[0].merc_uid, "foot",
		roles)
	roles.clear()
	var stored: Dictionary = {}
	var drivers: Array[MercenaryData] = []
	if scheduler != null and scheduler.run != null:
		stored = scheduler.run.roles
		drivers = scheduler.run.holders("Driver")
	TestFixtures.check(res, "timeline: roles reach the run",
		stored.size() == 1 and String(stored.get(team[1].merc_uid, "")) == "Driver" and drivers.size() == 1
		and drivers[0] == team[1],
		"roles %s drivers %d" % [str(stored), drivers.size()])
	for merc: MercenaryData in team:
		merc.on_contract = false


static func _case_config(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(2, "TL", {"speed": 10.0, "pace": 0})
	var contract: ContractData = _contract("cfg", CFG)
	ChaseResolver.forced_target.assign([TestFixtures.fixed_merc("Quarry", {"speed": 4.0, "pace": 0})])
	var chase: ContractRun = await _walk(contract, team, team[0].merc_uid, {}, {"b": true})
	ChaseResolver.reset()
	TestFixtures.check(res, "timeline: step config during step",
		_starts(chase.log_lines, "CHASE START: Chase mode vehicle"),
		"chase line %d" % ContractFixtures.index_of_prefix(chase.log_lines, "CHASE START: "))
	TestFixtures.check(res, "timeline: step config cleared",
		chase.step_config == "" and chase.event_config() == "",
		"step_config '%s' event_config '%s'" % [chase.step_config, chase.event_config()])
	TestFixtures.check(res, "timeline: board contract untouched",
		contract.event_config == "" and contract.completion == CFG,
		"event_config '%s' completion '%s'" % [contract.event_config, contract.completion])

	var own: ContractData = _contract("own", TWO_CHECKS)
	own.event_config = "chase=foot; chasing=mercs"
	var own_run: ContractRun = ContractRun.make(own, _team(1), Callable())
	var before: String = own_run.event_config()
	own_run.step_config = "chase=vehicle; chasing=mercs"
	var after: String = own_run.event_config()
	TestFixtures.check(res, "timeline: event_config fallback",
		before == "chase=foot; chasing=mercs" and after == "chase=vehicle; chasing=mercs",
		"before '%s' after '%s'" % [before, after])

	var shady_team: Array[MercenaryData] = _team(2)
	var shady: ContractRun = await _walk(_contract("shady", SHADY), shady_team, shady_team[0].merc_uid,
		{}, {"b": true}, PASS_ROLL, 10)
	TestFixtures.check(res, "timeline: step unsavory during step",
		TestFixtures.count_lines(shady.log_lines, "CHECK UNSAVORY: 40%", true) == 1 and shady.step_unsavory == 0,
		"line %d step_unsavory %d" % [ContractFixtures.index_of_prefix(shady.log_lines, "CHECK UNSAVORY: "), shady.step_unsavory])
	var plain: ContractRun = await _walk(_contract("plain", TWO_CHECKS), _team(2), -1, {}, {"b": true}, PASS_ROLL, 10)
	TestFixtures.check(res, "timeline: no step unsavory no line",
		ContractFixtures.index_of_prefix(plain.log_lines, "CHECK UNSAVORY: ") < 0,
		"line %d" % ContractFixtures.index_of_prefix(plain.log_lines, "CHECK UNSAVORY: "))


static func _case_battle(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _armed(_team(3))
	var battle: ContractRun = await _walk(_contract("battle", CHECK_BATTLE), team, team[0].merc_uid, {}, {"a": true})
	TestFixtures.check(res, "timeline: real battle step",
		String(_outcome(battle, 1).get("event", "")) == "Fight Bandits"
		and _starts(battle.log_lines, "TIMELINE STEP b Fight Bandits: ") and not battle.target_record.is_empty(),
		"event '%s' target %s" % [String(_outcome(battle, 1).get("event", "")), str(not battle.target_record.is_empty())])

	var dead: Array[MercenaryData] = _team(3)
	for merc: MercenaryData in dead:
		merc.is_dead = true
	var wipe: ContractRun = await _walk(_contract("wipe", TWO_CHECKS), dead, -1, {}, {"a": true, "b": true})
	var wipe_out: Dictionary = _summary(wipe)
	TestFixtures.check(res, "timeline: wipe ends failed",
		not bool(wipe_out.get("success", true)) and String(wipe_out.get("failed_step", "")) == "a " + CAT
		and wipe.failed_event == "a " + CAT and not _starts(wipe.log_lines, "TIMELINE STEP b "),
		"success %s failed_step '%s' failed_event '%s'" % [str(wipe_out.get("success", true)),
			String(wipe_out.get("failed_step", "")), wipe.failed_event])


#Event terrain on a night spent in a town reads the town through here(): the check names the town's area knowledges,
#the battle draws its field from the town's environments and a chase starts at the town's gap.
static func _case_halt_terrain(res: Dictionary) -> void:
	var site: LocationData = ContractFixtures.location(HALT_SITE)
	var town: LocationData = ContractFixtures.location(HALT_TOWN)
	var team: Array[MercenaryData] = _armed(_team(3))
	var contract: ContractData = _contract("halt", CHECK_BATTLE)
	CheckSystem.forced_rolls.clear()
	for _i: int in range(20):
		CheckSystem.forced_rolls.append(PASS_ROLL)
	var contract_run: ContractRun = ContractRun.make(contract, team, Callable(), team[0].merc_uid)
	contract_run.location = site
	contract_run.halt_place = town
	await ContractManager.run_one_event(contract_run, ContractLibrary.event(contract.assigned_primary_event),
		contract.assigned_primary_event, true)
	CheckSystem.forced_rolls.clear()
	var town_area: Array[String] = ContractTerrain.area_knowledges(town)
	var area_line: String = "CHECK AREA KNOWLEDGES: " + ", ".join(PackedStringArray(town_area))
	TestFixtures.check(res, "timeline: a check on a town night reads the town's area knowledges",
		site != null and town != null and town_area != ContractTerrain.area_knowledges(site)
		and contract_run.log_lines.has(area_line), "want '%s' site %s" % [area_line,
			str(ContractTerrain.area_knowledges(site))])
	var terrain: String = ""
	for line: String in contract_run.log_lines:
		if line.begins_with("TERRAIN: "):
			terrain = line
	var town_env: String = ContractTerrain.env_text(town)
	TestFixtures.check(res, "timeline: a battle on a town night draws its field from the town's environments",
		town_env != "" and town_env != ContractTerrain.env_text(site) and terrain.contains(" via %s (" % town_env),
		"line '%s' town '%s' site '%s'" % [terrain, town_env, ContractTerrain.env_text(site)])
	var at_town: ContractRun = ContractRun.make(contract, team, Callable(), team[0].merc_uid)
	at_town.location = town
	var at_site: ContractRun = ContractRun.make(contract, team, Callable(), team[0].merc_uid)
	at_site.location = site
	var halted_gap: float = 0.0
	var town_gap: float = 0.0
	var site_gap: float = 0.0
	for draw_seed: int in range(HALT_SEED, HALT_SEED + HALT_SEED_TRIES):
		seed(draw_seed)
		town_gap = ChaseResolver.start_gap(at_town, contract)
		seed(draw_seed)
		site_gap = ChaseResolver.start_gap(at_site, contract)
		if is_equal_approx(site_gap, town_gap):
			continue
		seed(draw_seed)
		halted_gap = ChaseResolver.start_gap(contract_run, contract)
		break
	TestFixtures.check(res, "timeline: a chase on a town night starts at the gap drawn for the town",
		not is_equal_approx(site_gap, town_gap) and is_equal_approx(halted_gap, town_gap),
		"halted %.1f town %.1f site %.1f" % [halted_gap, town_gap, site_gap])
	randomize()


static func _case_board(res: Dictionary) -> void:
	var want: int = CheckMath.hours(CheckStore.parse(CheckStore.find(CAT))) + 3
	var keyed: int = ContractBoard.completion_hours(_contract("hours", HOURS))
	var bare: ContractData = _contract("hours", HOURS)
	bare.assigned_primary_event = ""
	var unkeyed: int = ContractBoard.completion_hours(bare)
	TestFixtures.check(res, "timeline: completion hours sum", keyed == want and unkeyed == want,
		"hours %d and %d want %d" % [keyed, unkeyed, want])
	var broken: int = ContractBoard.completion_hours(_contract("broken", BROKEN))
	TestFixtures.check(res, "timeline: completion hours broken", broken == 1, "hours %d" % broken)

	var stray: String = ContractDataValidator._timeline_reason(STRAY, [])
	var listed: String = ContractDataValidator._timeline_reason(STRAY, ["Driver"] as Array[String])
	var leader: String = ContractDataValidator._timeline_reason(LEADER, [])
	TestFixtures.check(res, "timeline: validator stray role",
		stray == "step a role Driver is not a contract role" and listed == "" and leader == "",
		"stray '%s' listed '%s' leader '%s'" % [stray, listed, leader])


static func _case_harness_run(res: Dictionary, ten: ContractRun) -> void:
	var result: Dictionary = {"anomalies": []}
	var levels: Array[int] = []
	for merc: MercenaryData in ten.team:
		levels.append(ExperienceSystem.current_level(merc))
	HarnessPlays._note_run(result, ten, ten.team, levels)
	var anomalies: Array = result["anomalies"]
	TestFixtures.check(res, "timeline: harness plays no anomaly", not anomalies.has("no check outcome"),
		"anomalies %s" % str(anomalies))


static func _case_contract_cc(res: Dictionary) -> void:
	var contract: ContractData = _contract("cc", TWO_CHECKS)
	contract.consequence = "guild -1"
	var failed: ContractRun = await _walk(contract, _team(3), -1, {}, {"b": true}, FAIL_ROLL, 20)
	TestFixtures.check(res, "timeline: no contract consequence",
		_starts(failed.log_lines, "CHECK RESULT: %s FAILED" % CAT)
		and not _starts(failed.log_lines, "CONTRACT CONSEQUENCE:"),
		"result line %d contract lines %d" % [ContractFixtures.index_of_prefix(failed.log_lines, "CHECK RESULT: "),
			TestFixtures.count_lines(failed.log_lines, "CONTRACT CONSEQUENCE:", true)])


static func _case_mishaps(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _armed(_team(3))
	var brawl_run: ContractRun = ContractRun.make(_contract("mb", TWO_CHECKS), team, Callable())
	await EventRunner.run(ContractLibrary.event("Tavern Brawl"), brawl_run)
	TestFixtures.check(res, "timeline: mishap battle no target", brawl_run.target_record.is_empty(),
		"target %s" % str(brawl_run.target_record))

	var contract: ContractData = _contract("mishap", TWO_CHECKS)
	contract.rolled_mishaps.assign(["Tavern Brawl"])
	var contract_run: ContractRun = ContractRun.make(contract, _team(3), Callable())
	var first: Dictionary = ContractManager.next_event(contract_run, 0)
	var second: Dictionary = ContractManager.next_event(contract_run, 1)
	var event: EventData = second["event"]
	TestFixtures.check(res, "timeline: mishaps first",
		String(first["name"]) == "Tavern Brawl" and not bool(first["is_primary"]) and bool(second["is_primary"])
		and String(second["name"]) == contract.assigned_primary_event and event != null and event.is_timeline(),
		"first %s/%s second %s/%s" % [String(first["name"]), str(first["is_primary"]), String(second["name"]),
			str(second["is_primary"])])

	var scored: ContractData = _contract("score", TWO_CHECKS)
	var primary: EventData = MatchScore.primary_event(scored)
	var net: float = MatchScore.team_net(scored, team)
	TestFixtures.check(res, "timeline: match score",
		primary != null and primary.event_name == scored.assigned_primary_event and is_finite(net),
		"primary %s net %s" % ["null" if primary == null else primary.event_name, str(net)])


#A timeline mishap step: a miss counts as a success with no event, a hit runs the event and sets mishap_fired.
static func _case_mishap_step(res: Dictionary) -> void:
	var skipped: ContractRun = await _walk_mishap(80, {"a": true, "c": true}, _armed(_team(3)))
	TestFixtures.check(res, "timeline: mishap step skipped",
		_starts(skipped.log_lines, "MISHAP ROLL: step b d100 80 vs 50% (skipped)") and not skipped.mishap_fired
		and bool(_summary(skipped).get("success", false)) and int(_summary(skipped).get("steps", -1)) == 3
		and not _starts(skipped.log_lines, "EVENT START: Tavern Brawl")
		and not _starts(skipped.log_lines, "TIMELINE STEP b ") and skipped.outcomes.size() == 3,
		"fired %s success %s outcomes %d" % [str(skipped.mishap_fired), str(_summary(skipped).get("success", false)),
			skipped.outcomes.size()])

	var hit: ContractRun = await _walk_mishap(10, {"a": true, "b": true, "c": true}, _armed(_team(3)))
	TestFixtures.check(res, "timeline: mishap step occurs",
		_starts(hit.log_lines, "MISHAP ROLL: step b d100 10 vs 50% (occurs)") and hit.mishap_fired
		and String(_outcome(hit, 1).get("event_type", "")) == "Mishap" and bool(_summary(hit).get("success", false))
		and _starts(hit.log_lines, "TIMELINE STEP b Tavern Brawl: success"),
		"fired %s type '%s'" % [str(hit.mishap_fired), String(_outcome(hit, 1).get("event_type", ""))])

	var edge: ContractRun = await _walk_mishap(50, {"a": true, "c": true}, _armed(_team(3)))
	var past: ContractRun = await _walk_mishap(51, {"a": true, "c": true}, _armed(_team(3)))
	TestFixtures.check(res, "timeline: mishap step boundary",
		edge.mishap_fired and _starts(edge.log_lines, "MISHAP ROLL: step b d100 50 vs 50% (occurs)")
		and not past.mishap_fired and _starts(past.log_lines, "MISHAP ROLL: step b d100 51 vs 50% (skipped)"),
		"d100 50 fired %s, d100 51 fired %s" % [str(edge.mishap_fired), str(past.mishap_fired)])

	var lost: ContractRun = await _walk_mishap(10, {"a": true, "b": false}, _armed(_team(3)))
	TestFixtures.check(res, "timeline: mishap step failure ends contract",
		lost.mishap_fired and not bool(_summary(lost).get("success", true))
		and String(_summary(lost).get("failed_step", "")) == "b Tavern Brawl" and not _starts(lost.log_lines, "TIMELINE STEP c "),
		"failed_step '%s'" % String(_summary(lost).get("failed_step", "")))

	var team: Array[MercenaryData] = _armed(_team(3))
	var fought: ContractRun = await _walk_mishap(10, {"a": true, "c": true}, team, team[0].merc_uid)
	TestFixtures.check(res, "timeline: mishap step runs the event",
		fought.mishap_fired and String(_outcome(fought, 1).get("event", "")) == "Tavern Brawl"
		and _starts(fought.log_lines, "TIMELINE STEP b Tavern Brawl: "),
		"event '%s'" % String(_outcome(fought, 1).get("event", "")))
	TimelineRunner.forced_mishap_rolls.clear()


static func _walk_mishap(d100: int, forced: Dictionary, team: Array[MercenaryData], leader_uid: int = -1) -> ContractRun:
	TimelineRunner.forced_mishap_rolls = {"b": d100}
	var contract_run: ContractRun = await _walk(_contract("mishapstep", MISHAP_STEP), team, leader_uid, {}, forced)
	TimelineRunner.forced_mishap_rolls.clear()
	return contract_run


static func _case_run_roles(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(2)
	var active := ActiveRun.new()
	for pair: Array in [[0, "Driver"], [team[0].merc_uid, ""], [team[1].merc_uid, "Driver"]]:
		var member := TeamMember.new()
		member.merc_uid = int(pair[0])
		member.role = String(pair[1])
		active.team.append(member)
	var got: Dictionary = GameState.run_roles(active)
	TestFixtures.check(res, "timeline: run_roles",
		got.size() == 1 and String(got.get(team[1].merc_uid, "")) == "Driver", "roles %s" % str(got))


static func _case_harness_generate(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team(3)
	var result: Dictionary = {"anomalies": []}
	HarnessPlays._note_generate(result, ContractBoard.new().post(_contract("hg", TWO_CHECKS), 0),
		{"level_centre": 5.0}, 0, team)
	var hits: Array[String] = []
	for anomaly: Variant in result["anomalies"]:
		if str(anomaly).begins_with("non-check primary"):
			hits.append(str(anomaly))
	TestFixtures.check(res, "timeline: harness generate no anomaly", hits.is_empty(), "anomalies %s" % str(hits))
