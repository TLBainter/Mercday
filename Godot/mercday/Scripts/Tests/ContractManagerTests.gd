class_name ContractManagerTests

#ContractManager run, departure, end of contract and the rests between events.
#Run: godot --headless --path . -- --contractmanager-tests


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	ContractResourceBuilder.build_all()
	await _case_manager_flow(res)
	_case_manager_end_rest(res)
	await _case_between_events(res)
	await _case_local_run(res)
	await _case_log_off(res)
	_case_departure_odds(res)
	return TestFixtures.summarize(res, "CONTRACTMANAGER")


#ContractManager.run on the Local Cat row has no travel or respite clock line and logs LOCAL CONTRACT once.
static func _case_local_run(res: Dictionary) -> void:
	CampaignClock.reset()
	CampaignClock.advance(8 * CampaignClock.MINUTES_PER_HOUR)
	CheckStore.reset()
	var cat: ContractData = ContractGenerator.generate_named("Cat Stuck in Tree!")
	if cat == null:
		TestFixtures.check(res, "local:run_cat", false, "Cat Stuck in Tree! did not generate")
		return
	cat.rolled_mishaps.clear()
	var team: Array[MercenaryData] = ContractFixtures.generated_team(1, 5)
	EventTrigger.missed_respites = 2
	EventTrigger.forced_d100 = 1
	var contract_run: ContractRun = await ContractManager.run(cat, team, Callable())
	EventTrigger.forced_d100 = -1
	var lines: Array[String] = contract_run.log_lines
	TestFixtures.check(res, "local:run_no_travel", not TestFixtures.has_line(lines, "CLOCK: travel out")
		and not TestFixtures.has_line(lines, "CLOCK: travel back"), "a travel clock line")
	TestFixtures.check(res, "local:run_no_respite_clock", ContractFixtures.index_of_prefix(lines, "CLOCK: respite") < 0,
		"a respite clock line")
	var local_lines: int = 0
	for line: String in lines:
		if line == ContractManager.LOCAL_LINE:
			local_lines += 1
	TestFixtures.check(res, "local:run_local_line", local_lines == 1, "LOCAL CONTRACT lines %d" % local_lines)
	TestFixtures.check(res, "local:run_no_roll", not TestFixtures.has_line(lines, "AMBUSH ROLL")
		and EventTrigger.missed_respites == 2 and contract_run.outcomes.size() == 1,
		"streak %d outcomes %d" % [EventTrigger.missed_respites, contract_run.outcomes.size()])
	EventTrigger.missed_respites = 0
	CheckStore.reset()


#With text_log off a finished contract writes no contract_log_ file and emits no CONTRACT LOG line.
static func _case_log_off(res: Dictionary) -> void:
	CampaignClock.reset()
	CampaignClock.advance(8 * CampaignClock.MINUTES_PER_HOUR)
	CheckStore.reset()
	var cat: ContractData = ContractGenerator.generate_named("Cat Stuck in Tree!")
	if cat == null:
		TestFixtures.check(res, "log_off:run_cat", false, "Cat Stuck in Tree! did not generate")
		return
	cat.rolled_mishaps.clear()
	var team: Array[MercenaryData] = ContractFixtures.generated_team(1, 5)
	var kept_text_log: bool = EncounterLogger.text_log
	EncounterLogger.text_log = false
	var files_before: int = TestFixtures.contract_log_files()
	var contract_run: ContractRun = await ContractManager.run(cat, team, Callable())
	EncounterLogger.text_log = kept_text_log
	var files_after: int = TestFixtures.contract_log_files()
	var printed: bool = false
	for line: String in contract_run.log_lines:
		if line.begins_with("CONTRACT LOG: "):
			printed = true
	TestFixtures.check(res, "log_off:no_file_no_line", files_after == files_before and not printed,
		"files %d then %d, line printed %s" % [files_before, files_after, str(printed)])
	CheckStore.reset()


static func _case_manager_flow(res: Dictionary) -> void:
	CampaignClock.reset()
	var team: Array[MercenaryData] = ContractFixtures.generated_team(3, 5)
	var combat_before: Dictionary = {}
	for merc: MercenaryData in team:
		combat_before[merc] = float(merc.stats.get("combat", 0.0))
	var contract: ContractData = ContractGenerator.generate("Military")
	contract.unsavory = 0
	contract.assigned_primary_event = "Assist with the Skirmish"
	#ContractManager.run skips the dispatch roll, so the mishap is set by hand.
	contract.rolled_mishaps.assign(["Tavern Brawl"])
	var prelude: Array[String] = ["PRELUDE TEST LINE"]
	var kept_logs: Array[bool] = [EncounterLogger.suppressed, EncounterLogger.text_log]
	EncounterLogger.suppressed = false
	EncounterLogger.text_log = true
	var contract_run: ContractRun = await ContractManager.run(contract, team, Callable(), prelude)
	EncounterLogger.suppressed = kept_logs[0]
	EncounterLogger.text_log = kept_logs[1]
	#A triggered event (an Ambush during a respite) adds its own outcome; the flow checks count the scheduled ones.
	var scheduled: Array[Dictionary] = []
	for outcome: Dictionary in contract_run.outcomes:
		if not contract_run.triggered_events.has(String(outcome.get("event", ""))):
			scheduled.append(outcome)
	_check_manager_outcome(res, contract_run, contract, scheduled)
	_check_manager_team(res, contract_run, team.size())
	_check_manager_rest(res, contract_run)
	_check_manager_clock(res, contract_run, scheduled.size())
	var record_empty: bool = (contract_run.modifier_record.get("stats", {}) as Dictionary).is_empty() and (contract_run.modifier_record.get("circ", {}) as Dictionary).is_empty()
	var combat_ok: bool = true
	for merc: MercenaryData in contract_run.living_team():
		if absf(float(merc.stats.get("combat", 0.0)) - float(combat_before.get(merc, 0.0))) >= 0.001:
			combat_ok = false
	TestFixtures.check(res, "manager_boosts_reverted", record_empty and combat_ok,
		"record empty %s combat restored %s" % [str(record_empty), str(combat_ok)])
	TestFixtures.check(res, "manager_penalties", contract_run.penalties_by_merc.size() == 3,
		"entries %d" % contract_run.penalties_by_merc.size())
	TestFixtures.check(res, "manager_team_uids", contract.team_uids.size() == 3, "uids %d" % contract.team_uids.size())
	#An event settled without a battle (a respite kidnapping) has an outcome and no encounter log.
	var fought: int = 0
	for outcome: Dictionary in contract_run.outcomes:
		if String(outcome.get("log_file", "")) != "":
			fought += 1
	TestFixtures.check(res, "manager_encounter_logs", fought > 0 and contract_run.encounter_logs.size() == fought,
		"logs %d fought %d outcomes %d" % [contract_run.encounter_logs.size(), fought, contract_run.outcomes.size()])
	var has_verdict_line: bool = false
	var log_path: String = ""
	for line: String in contract_run.log_lines:
		if line.begins_with("CONTRACT SUCCESS") or line.begins_with("CONTRACT FAILED"):
			has_verdict_line = true
		if line.begins_with("CONTRACT LOG: "):
			log_path = line.substr("CONTRACT LOG: ".length())
	TestFixtures.check(res, "manager_log_lines", has_verdict_line and log_path != "",
		"verdict line %s log %s" % [str(has_verdict_line), log_path])
	TestFixtures.check(res, "manager_log_file", log_path != "" and FileAccess.file_exists(log_path), "path %s" % log_path)


#Prelude, verdict, contract status, the scheduled events and the reward the verdict pays.
static func _check_manager_outcome(res: Dictionary, contract_run: ContractRun, contract: ContractData,
		scheduled: Array[Dictionary]) -> void:
	TestFixtures.check(res, "manager_prelude_logged",
		contract_run.log_lines.size() > 0 and contract_run.log_lines[0] == "PRELUDE TEST LINE",
		"first line %s" % (contract_run.log_lines[0] if not contract_run.log_lines.is_empty() else "none"))
	TestFixtures.check(res, "manager_verdict",
		contract_run.verdict == "Succeeded" or contract_run.verdict == "Failed",
		"verdict %s" % contract_run.verdict)
	TestFixtures.check(res, "manager_status", contract.status == contract_run.verdict, "status %s verdict %s" % [contract.status, contract_run.verdict])
	TestFixtures.check(res, "manager_first_event",
		contract_run.outcomes.size() >= 1 and String(contract_run.outcomes[0].get("event", "")) == "Tavern Brawl",
		"outcomes %d first %s" % [contract_run.outcomes.size(), "none" if contract_run.outcomes.is_empty() else String(contract_run.outcomes[0].get("event", ""))])
	var second_ok: bool = false
	if scheduled.size() == 2:
		second_ok = String(scheduled[1].get("event", "")) == "Assist with the Skirmish"
	else:
		second_ok = contract_run.failed_event == "Tavern Brawl" or contract_run.triggered_events.has(contract_run.failed_event)
	TestFixtures.check(res, "manager_primary_event", second_ok,
		"outcomes %d scheduled %d failed_event %s" % [contract_run.outcomes.size(), scheduled.size(), contract_run.failed_event])
	var primary_success: bool = false
	for outcome: Dictionary in contract_run.outcomes:
		if String(outcome.get("event", "")) == "Assist with the Skirmish" and bool(outcome.get("success", false)):
			primary_success = true
	TestFixtures.check(res, "manager_verdict_rule", (contract_run.verdict == "Succeeded") == primary_success,
		"verdict %s primary success %s" % [contract_run.verdict, str(primary_success)])
	var want_reward: int = 300 if contract_run.verdict == "Succeeded" else 0
	TestFixtures.check(res, "manager_reward", contract_run.reward_paid == want_reward,
		"reward %d want %d" % [contract_run.reward_paid, want_reward])


#The source team splits across survivors, casualties, departures, defectors and captives.
static func _check_manager_team(res: Dictionary, contract_run: ContractRun, source: int) -> void:
	TestFixtures.check(res, "manager_team_split",
		contract_run.team.size() + contract_run.casualties.size() + contract_run.departed.size() + contract_run.defectors.size()
		+ contract_run.kidnapped.size() == 3 and source == 3,
		"team %d casualties %d departed %d defectors %d kidnapped %d source %d" % [contract_run.team.size(),
		contract_run.casualties.size(), contract_run.departed.size(), contract_run.defectors.size(), contract_run.kidnapped.size(),
		source])
	var dead_ok: bool = true
	for merc: MercenaryData in contract_run.casualties:
		if not merc.is_dead:
			dead_ok = false
	TestFixtures.check(res, "manager_casualties_dead", dead_ok, "casualties %d" % contract_run.casualties.size())


#Every survivor comes back healed to its cap and locked out for the respite.
static func _check_manager_rest(res: Dictionary, contract_run: ContractRun) -> void:
	var rest_ok: bool = true
	var rest_detail: Array[String] = []
	for merc: MercenaryData in contract_run.living_team():
		var max_hp: int = int(merc.stats.get("maximum_hit_points", 0))
		var cap_hp: int = _hp_cap(merc)
		var full_ep: bool = merc.current_ep == int(merc.stats.get("maximum_endurance_points", 0))
		if merc.current_hp < cap_hp or merc.current_hp > max_hp or not full_ep:
			rest_ok = false
		rest_detail.append("%d/%d cap %d ep %d" % [merc.current_hp, max_hp, cap_hp, merc.current_ep])
	TestFixtures.check(res, "manager_rest_respite", rest_ok, "hp %s" % ", ".join(rest_detail))
	var lock_ok: bool = true
	for merc: MercenaryData in contract_run.living_team():
		if merc.rest_lockout_kind != "respite" or RestSystem.is_deployable(merc):
			lock_ok = false
		var want_until: int = CampaignClock.now() + RestSystem.rest_minutes(merc, RestSystem.RESPITE_MINUTES)
		if merc.rest_lockout_until != want_until:
			lock_ok = false
	TestFixtures.check(res, "manager_rest_lockout", lock_ok,
		"living %d clock %d" % [contract_run.living_team().size(), CampaignClock.now()])


#The CLOCK lines add up to the campaign clock and carry the gap and respite rests.
static func _check_manager_clock(res: Dictionary, contract_run: ContractRun, events_done: int) -> void:
	var spans: Dictionary = _manager_clock_spans(contract_run)
	var clock_sum: int = int(spans["sum"])
	var gap_lines: int = int(spans["gap_lines"])
	var gaps_moved: bool = bool(spans["gaps_moved"])
	var respite_lines: int = int(spans["respite_lines"])
	var respite_delta: int = int(spans["respite_delta"])
	var floor_minutes: int = 2 * CampaignClock.TRAVEL_MINUTES + CampaignClock.EVENT_MINUTES * events_done
	TestFixtures.check(res, "manager_clock",
		CampaignClock.now() == clock_sum and clock_sum >= floor_minutes,
		"clock %d sum %d floor %d after %d events" % [CampaignClock.now(), clock_sum, floor_minutes, events_done])
	TestFixtures.check(res, "manager_clock_gaps",
		gap_lines == maxi(0, events_done - 1) and gaps_moved,
		"gap lines %d events %d moved %s" % [gap_lines, events_done, str(gaps_moved)])
	var primary_ran: bool = false
	for outcome: Dictionary in contract_run.outcomes:
		if String(outcome.get("event_type", "")) == "Primary":
			primary_ran = true
	var want_respite: bool = primary_ran and not contract_run.living_team().is_empty()
	var rest_time_delta: int = int(spans["rest_time"])
	TestFixtures.check(res, "manager_clock_respite",
		respite_lines == (1 if want_respite else 0)
		and (not want_respite or (respite_delta >= 1 and respite_delta == rest_time_delta)),
		"lines %d delta %d rest time %d primary %s" % [respite_lines, respite_delta, rest_time_delta,
		str(primary_ran)])
	var gap_at: int = int(spans["gap_at"])
	TestFixtures.check(res, "manager_between_events_rest",
		(gap_at >= 0) == (events_done >= 2) and bool(spans["gap_rested"]) == bool(spans["gap_rests"]),
		"gap line %d rested %s events %d" % [gap_at, str(spans["gap_rested"]), events_done])
	var back_at: int = int(spans["back_at"])
	var first_respite: int = int(spans["first_respite"])
	var primary_rested: bool = contract_run.living_team().is_empty() \
		or (first_respite >= 0 and back_at >= 0 and first_respite < back_at)
	TestFixtures.check(res, "manager_primary_respite", primary_rested,
		"respite line %d travel back %d living %d" % [first_respite, back_at, contract_run.living_team().size()])


#Reads the log of a manager run into the clock sums and line positions the clock checks compare.
static func _manager_clock_spans(contract_run: ContractRun) -> Dictionary:
	var clock_sum: int = 0
	var gap_lines: int = 0
	var gaps_moved: bool = true
	var respite_lines: int = 0
	var respite_delta: int = 0
	for entry: String in contract_run.log_lines:
		if not entry.begins_with("CLOCK: "):
			continue
		var delta: int = _clock_delta(entry)
		clock_sum += delta
		if entry.begins_with("CLOCK: between events"):
			gap_lines += 1
			if delta < 1:
				gaps_moved = false
		elif entry.begins_with("CLOCK: respite "):
			respite_lines += 1
			respite_delta = delta
	#The Military Avoid boost moves rest_recovery until end() reverts it, so the REST TIME line is the witness.
	var rest_time_delta: int = 0
	var respite_at: int = ContractFixtures.index_of_prefix(contract_run.log_lines, "CLOCK: respite ")
	if respite_at >= 0:
		for i: int in range(respite_at + 1, contract_run.log_lines.size()):
			var line: String = contract_run.log_lines[i]
			if line.begins_with("REST TIME: "):
				rest_time_delta = _rest_time_minutes(line)
				break
			if line.begins_with("CLOCK: ") and not _triggered_clock(line, contract_run):
				break
	var gap_at: int = ContractFixtures.index_of_prefix(contract_run.log_lines, "CLOCK: between events")
	var gap_rested: bool = false
	if gap_at >= 0:
		for i: int in range(gap_at + 1, contract_run.log_lines.size()):
			var line: String = contract_run.log_lines[i]
			if line.begins_with("CLOCK: ") and not _triggered_clock(line, contract_run):
				break
			if line.begins_with("REST TIME: ") or line.begins_with("RESPITE: ") or line.begins_with("BREATHER: "):
				gap_rested = true
				break
	return {"sum": clock_sum, "gap_lines": gap_lines, "gaps_moved": gaps_moved,
		"respite_lines": respite_lines, "respite_delta": respite_delta, "rest_time": rest_time_delta,
		"gap_at": gap_at, "gap_rests": gap_at >= 0 and contract_run.log_lines[gap_at].contains("("),
		"gap_rested": gap_rested,
		"back_at": ContractFixtures.index_of_prefix(contract_run.log_lines, "CLOCK: travel back "),
		"first_respite": ContractFixtures.index_of_prefix(contract_run.log_lines, "RESPITE: ")}


#Departure re-prices the shown odds on the settled team and logs both; the boost stays applied once.
static func _case_departure_odds(res: Dictionary) -> void:
	var contract: ContractData = ContractGenerator.generate("Military")
	contract.assigned_primary_event = "Assist with the Skirmish"
	var team: Array[MercenaryData] = [MercGenerator.generate(0), MercGenerator.generate(1)]
	var priced: ContractRun = ContractRun.make(contract, team, Callable())
	priced.odds_model = OddsEstimator.prepare(contract, team)
	priced.shown_odds = 70
	ContractManager.depart(priced)
	TestFixtures.check(res, "departure odds are priced and logged",
		priced.depart_odds >= 1 and priced.depart_odds <= 99
		and ContractFixtures.index_of_prefix(priced.log_lines, "CONTRACT ODDS: shown 70%, at departure ") >= 0,
		"depart %d" % priced.depart_odds)
	_leave(priced)
	var plain_team: Array[MercenaryData] = [MercGenerator.generate(2)]
	var plain: ContractRun = ContractRun.make(ContractGenerator.generate("Military"), plain_team, Callable())
	ContractManager.depart(plain)
	TestFixtures.check(res, "no shown odds, no odds line",
		plain.depart_odds == -1 and ContractFixtures.index_of_prefix(plain.log_lines, "CONTRACT ODDS") < 0,
		"depart %d" % plain.depart_odds)
	_leave(plain)
	var boosted: ContractData = ContractGenerator.generate("Military")
	boosted.assigned_primary_event = "Assist with the Skirmish"
	boosted.stat_boosts = {"Combat": 15.0}
	boosted.circumstance_boosts = {}
	#A clean probe carries no trait multipliers, so the boosted value stays exact.
	var probe: MercenaryData = ContractTests._probe("DepartProbe")
	probe.merc_uid = 984401
	var before: float = float(probe.stats.get("combat", 0.0))
	var boost_team: Array[MercenaryData] = [MercGenerator.generate(3), probe]
	var boost_run: ContractRun = ContractRun.make(boosted, boost_team, Callable())
	boost_run.odds_model = OddsEstimator.prepare(boosted, boost_team)
	boost_run.shown_odds = 50
	ContractManager.depart(boost_run)
	var after: float = float(probe.stats.get("combat", 0.0))
	TestFixtures.check(res, "departure pricing leaves the boost applied once",
		boost_run.depart_odds >= 1 and absf(after - before * 1.15) < 0.001,
		"combat %.4f -> %.4f (expected %.4f)" % [before, after, before * 1.15])
	_leave(boost_run)


static func _leave(contract_run: ContractRun) -> void:
	ContractModifiers.revert(contract_run.modifier_record)
	for merc: MercenaryData in contract_run.team:
		merc.on_contract = false


static func _case_manager_end_rest(res: Dictionary) -> void:
	CampaignClock.reset()
	var merc: MercenaryData = MercGenerator.generate(0)
	var max_hp: int = int(merc.stats.get("maximum_hit_points", 0))
	var max_ep: int = int(merc.stats.get("maximum_endurance_points", 0))
	var max_mp: int = int(merc.stats.get("maximum_magic_points", 0))
	merc.current_hp = 1
	merc.current_ep = 0
	merc.current_mp = 0
	merc.excess_hp = 2
	merc.excess_ep = 1
	var r := ContractRun.new()
	GuildRoster.set_roster([merc] as Array[MercenaryData])
	r.contract = ContractGenerator.generate("Military")
	r.team.append(merc)
	ContractManager.end(r)
	var want_hp: int = maxi(1, _hp_cap(merc))
	TestFixtures.check(res, "manager_end_respite",
		max_hp > 0 and merc.current_hp == 1 and merc.current_ep == 0 and merc.current_mp == 0,
		"hp %d/%d, ep %d/%d, mp %d/%d" % [merc.current_hp, max_hp,
		merc.current_ep, max_ep, merc.current_mp, max_mp])
	TestFixtures.check(res, "manager_end_lockout",
		merc.rest_lockout_kind == "respite" and not RestSystem.is_deployable(merc)
		and merc.rest_lockout_until == CampaignClock.now()
		+ RestSystem.rest_minutes(merc, RestSystem.RESPITE_MINUTES),
		"kind %s until %d clock %d" % [merc.rest_lockout_kind, merc.rest_lockout_until, CampaignClock.now()])
	var lost_at: int = ContractFixtures.index_of_prefix(r.log_lines, "EXCESS LOST: ")
	var lost_line: String = r.log_lines[lost_at] if lost_at >= 0 else ""
	TestFixtures.check(res, "manager_end_excess_cleared",
		merc.excess_hp == 0 and lost_line.contains("2 ExHP, 1 ExEP") and lost_line.ends_with("(contract return)"),
		"excess hp %d line %s" % [merc.excess_hp, lost_line])
	TestFixtures.check(res, "manager_end_travel",
		CampaignClock.now() == CampaignClock.TRAVEL_MINUTES and not merc.on_contract,
		"clock %d on contract %s" % [CampaignClock.now(), str(merc.on_contract)])
	TestFixtures.check(res, "manager_end_no_events",
		r.verdict == "Failed" and r.reward_paid == 0 and r.contract.status == "Failed",
		"verdict %s reward %d status %s" % [r.verdict, r.reward_paid, r.contract.status])
	var solo: Array[MercenaryData] = [merc]
	CampaignClock.advance_to(merc.rest_lockout_until)
	var done: Array[String] = RestSystem.complete_due_rests(solo, CampaignClock.now())
	TestFixtures.check(res, "manager_end_respite_completes",
		merc.current_hp >= want_hp and merc.current_hp <= maxi(1, max_hp)
		and merc.current_ep == max_ep and merc.current_mp == max_mp
		and ContractFixtures.index_of_prefix(done, "RESPITE: ") >= 0,
		"hp %d want %d, ep %d/%d, mp %d/%d, lines %d" % [merc.current_hp, want_hp,
		merc.current_ep, max_ep, merc.current_mp, max_mp, done.size()])
	TestFixtures.check(res, "manager_end_lockout_cleared",
		merc.rest_lockout_kind == "" and merc.rest_lockout_until == 0
		and RestSystem.is_deployable(merc),
		"kind %s until %d" % [merc.rest_lockout_kind, merc.rest_lockout_until])


#The gap between two events: a wounded party takes a Respite, a tired one a Breather.
static func _case_between_events(res: Dictionary) -> void:
	CampaignClock.reset()
	var team: Array[MercenaryData] = []
	for i: int in range(2):
		var merc: MercenaryData = MercGenerator.generate(i)
		merc.current_hp = int(merc.stats.get("maximum_hit_points", 0))
		merc.current_ep = int(merc.stats.get("maximum_endurance_points", 0))
		team.append(merc)
	var config: ContractConfig = ContractLibrary.config()
	team[0].current_hp = 1
	var wounded := ContractRun.new()
	wounded.team.assign(team)
	await ContractManager.between_events(wounded)
	var want_gap: int = CampaignClock.EVENT_GAP_MINUTES
	if config.respite_between_events:
		want_gap = RestSystem.party_rest_minutes(team, RestSystem.RESPITE_MINUTES)
	TestFixtures.check(res, "between_events_clock", CampaignClock.now() == want_gap,
		"clock %d want %d" % [CampaignClock.now(), want_gap])
	var rest_time_at: int = ContractFixtures.index_of_prefix(wounded.log_lines, "REST TIME: respite ")
	TestFixtures.check(res, "between_events_rest_time",
		not config.respite_between_events or rest_time_at >= 0,
		"rest time line %d flag %s" % [rest_time_at, str(config.respite_between_events)])
	var got_respite: bool = ContractFixtures.index_of_prefix(wounded.log_lines, "RESPITE: ") >= 0
	TestFixtures.check(res, "between_events_respite", got_respite == config.respite_between_events,
		"respite line %s flag %s lines %d" % [str(got_respite), str(config.respite_between_events), wounded.log_lines.size()])
	TestFixtures.check(res, "between_events_hp_topped",
		not config.respite_between_events or team[0].current_hp >= maxi(1, _hp_cap(team[0])),
		"hp %d cap %d" % [team[0].current_hp, _hp_cap(team[0])])
	for merc: MercenaryData in team:
		merc.current_hp = int(merc.stats.get("maximum_hit_points", 0))
		merc.current_ep = 0
	var tired := ContractRun.new()
	tired.team.assign(team)
	var wants: bool = false
	for merc: MercenaryData in team:
		if RestSystem.wants_breather(merc, 0.0):
			wants = true
	var before: int = CampaignClock.now()
	await ContractManager.between_events(tired)
	var got_breather: bool = ContractFixtures.index_of_prefix(tired.log_lines, "BREATHER: ") >= 0
	TestFixtures.check(res, "between_events_breather",
		got_breather == (config.breather_between_events and wants)
		and ContractFixtures.index_of_prefix(tired.log_lines, "RESPITE: ") < 0,
		"breather line %s flag %s wants %s" % [str(got_breather), str(config.breather_between_events), str(wants)])
	var want_breather_gap: int = CampaignClock.EVENT_GAP_MINUTES
	if config.breather_between_events:
		want_breather_gap = RestSystem.party_rest_minutes(team, RestSystem.BREATHER_MINUTES)
	TestFixtures.check(res, "between_events_breather_clock",
		CampaignClock.now() - before == want_breather_gap,
		"delta %d want %d" % [CampaignClock.now() - before, want_breather_gap])
	for merc: MercenaryData in team:
		merc.current_hp = int(merc.stats.get("maximum_hit_points", 0))
		merc.current_ep = int(merc.stats.get("maximum_endurance_points", 0))
	var wet: MercenaryData = team[0]
	StateCascade.apply_state(wet, ConstStates.DRENCHED)
	wet.campaign_states[ConstStates.DRENCHED] = CampaignClock.now() + 1
	var soaked := ContractRun.new()
	soaked.team.assign(team)
	await ContractManager.between_events(soaked)
	TestFixtures.check(res, "between_events_expires_due_states",
		not ConstStates.has_state(wet, ConstStates.DRENCHED),
		"states %s" % str(wet.active_states.keys()))
	var dried: bool = false
	for line: String in soaked.log_lines:
		if line.ends_with("dried up."):
			dried = true
	TestFixtures.check(res, "between_events_logs_the_expiry", dried,
		"lines %d drenched %s" % [soaked.log_lines.size(), str(wet.campaign_states.has(ConstStates.DRENCHED))])


#The Respite hit-point ceiling for this merc: half of maximum.
static func _hp_cap(merc: MercenaryData) -> int:
	var max_hp: int = int(merc.stats.get("maximum_hit_points", 0))
	return int(floor(float(max_hp) * RestSystem.PARTIAL_CAP))


#A "CLOCK: <event> +1 h" line of a triggered event lands inside the rest it interrupted.
static func _triggered_clock(line: String, contract_run: ContractRun) -> bool:
	for event_name: String in contract_run.triggered_events:
		if line.begins_with("CLOCK: %s " % event_name):
			return true
	return false


#Minutes in a "CLOCK: tag +1 d 2 h -> stamp" line; 0 for a line that does not read as one.
static func _clock_delta(line: String) -> int:
	var arrow: int = line.find(" -> ")
	if arrow < 0:
		return 0
	var head: String = line.substr(0, arrow)
	var plus: int = head.rfind("+")
	if plus < 0:
		return 0
	return _sum_span(head.substr(plus + 1))


#Minutes on a "REST TIME: <kind> <span> (...)" line; 0 for a line that does not read as one.
static func _rest_time_minutes(line: String) -> int:
	if not line.begins_with("REST TIME: "):
		return 0
	var body: String = line.substr(11)
	var paren: int = body.find(" (")
	if paren >= 0:
		body = body.substr(0, paren)
	var space: int = body.find(" ")
	if space < 0:
		return 0
	return _sum_span(body.substr(space + 1))


#Every "<count> <unit>" pair of a compound span such as "8 d 8 h".
static func _sum_span(span: String) -> int:
	var parts: PackedStringArray = span.strip_edges().split(" ", false)
	var total: int = 0
	var i: int = 0
	while i + 1 < parts.size():
		total += _span_minutes(parts[i], parts[i + 1])
		i += 2
	return total


#Minutes for a CampaignClock.delta_text pair such as "4" and "h".
static func _span_minutes(count: String, unit: String) -> int:
	var scale: int = 0
	if unit == "d":
		scale = CampaignClock.MINUTES_PER_DAY
	elif unit == "h":
		scale = CampaignClock.MINUTES_PER_HOUR
	elif unit == "min":
		scale = 1
	return int(count) * scale
