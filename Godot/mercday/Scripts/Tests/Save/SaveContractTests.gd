extends RefCounted

const PART := "res://Scripts/Save/Parts/ContractParts.gd"
const SEED := 7
const TWIN_SEED := 9157
const SHIFT := 30
const DAY_CAP := 40
const TRAVEL_COST := 10
const BUDGET := 1350
const RUNS := 3
const RETRIES := 40
const POSTINGS := 12
const CREW := 3
const STEP_CAP := 5000
const MID_PHASES: Array[int] = [ContractScheduler.Phase.EVENT, ContractScheduler.Phase.GAP,
	ContractScheduler.Phase.CLOSING_REST]

#What the dispatches and stages saw, for the failure line.
static var _tried := PackedStringArray()


#The twin and the restored campaign both run the three schedulers from the save point with the same seed; the clock,
#the bank, the departure snapshots, the generator rolls and the recent names go back to the save point by hand, since
#their sections are not in this suite.
static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "contract_parts_resolves", load(PART) is GDScript, PART)
	SaveParts.clear()
	SaveParts.ensure()
	_census(res)
	var files: Array[StringName] = SaveParts.files()
	TestFixtures.check(res, "contract_files_listed", files.has(&"contracts") and files.has(&"history"), str(files))
	var ticking: bool = TestFixtures.hold_clock()
	var sliced: bool = FrameSlicer.enabled
	FrameSlicer.enabled = false
	var promo_seed: int = PromotionsManager.fixed_seed
	var ids: Array[int] = []
	var phases: Array = []
	var attempt: int = 0
	for k: int in RETRIES + 1:
		attempt = k
		ids = await _to_save_point(host, SEED + k)
		phases = _phases(ids)
		if _spread(phases):
			break
	TestFixtures.check(res, "dispatched_three", ids.size() >= RUNS, "%s; %s" % [str(ids), ", ".join(_tried)])
	TestFixtures.check(res, "nothing_queued", GameState.queued.is_empty())
	TestFixtures.check(res, "save_point_spread", _spread(phases),
		"attempt %d, phases %s; %s" % [attempt, str(phases), ", ".join(_tried)])
	_set_statics()
	var open: BoardEntry = null
	if not GameState.board.available().is_empty():
		open = GameState.board.available()[0]
	var saved: Dictionary = {"minute": CampaignClock.now(), "bank": GameState.bank_notes,
		"departure": GameState._departure.duplicate(true), "away": GameState._away.duplicate(true),
		"rolls": RollingPenalties.snapshot(), "names": _recent_names(),
		"entries": GameState.board.entries.size(), "statics": _statics(),
		"active": phases.filter(func(p: Variant) -> bool: return int(p) >= 0).size()}
	var ctx: SaveContext = _ctx()
	saved["held"] = _pack_held(ctx)
	saved["day_contracts"] = GameState._day_contracts.duplicate(true)
	var snap: Dictionary = _pack_all(ctx)
	TestFixtures.check(res, "save_problems_none", ctx.problems.is_empty(), ", ".join(ctx.problems))
	var twin: Dictionary = await _drive(ids)
	var old_board: ContractBoard = GameState.board
	_rewind(saved)
	_restore_checks(res, snap, saved, old_board, ids, open)
	var back: Dictionary = await _drive(ids)
	_rewind(saved)
	_restore_state(snap, saved)
	var again: Dictionary = await _drive(ids)
	PromotionsManager.fixed_seed = promo_seed
	TestFixtures.release_clock(ticking)
	FrameSlicer.enabled = sliced
	_compare(res, twin, back, again)
	_history(res)
	_clear_statics()
	return TestFixtures.summarize(res, "SAVE CONTRACT")


static func _census(res: Dictionary) -> void:
	var problems := PackedStringArray()
	for script: Script in [BoardEntry, ContractBoard, ContractScheduler, ContractRun, ActiveRun]:
		problems.append_array(SaveWalk.census(script))
	TestFixtures.check(res, "census_contract_classes", problems.is_empty(), ", ".join(problems))
	problems.clear()
	for script: Script in [ContractData, OddsModel, ResolvedLocation, ContractPool, ContractResultData,
			ResultMemberData, TeamMember, RemovedMercRecord, MishapTally, BetrayalSystem, EventTrigger,
			RescueContractBuilder, ContractLibrary]:
		problems.append_array(SaveWalk.census(script))
	TestFixtures.check(res, "census_other_classes", problems.is_empty(), ", ".join(problems))


#Three long walks sent one after another, so at the save point one is out, one in its events and one coming back.
static func _to_save_point(host: Node, seed_i: int) -> Array[int]:
	_clear_statics()
	seed(seed_i)
	PromotionsManager.fixed_seed = seed_i
	TestFixtures.new_game(seed_i)
	MailCenter.rolls.seed = seed_i
	GameState.seed_round(seed_i)
	TestFixtures.fund_budget(BUDGET)
	TestFixtures.add_mercs(9)
	seed(seed_i)
	GameState.board.launch(CampaignClock.now(), POSTINGS)
	_tried.clear()
	var ids: Array[int] = []
	var first: int = await _send_next(host, ids)
	if first < 0:
		return ids
	await _advance(host, func() -> bool: return MID_PHASES.has(_phase(first)) or _phase(first) < 0)
	var second: int = -1
	for attempt: int in RUNS:
		second = await _send_next(host, ids)
		if second < 0:
			return ids
		await _advance(host, func() -> bool: return MID_PHASES.has(_phase(second)) or _phase(second) < 0 or _phase(first) < 0)
		if MID_PHASES.has(_phase(second)) or _phase(first) < 0:
			break
	_tried.append("second in %s" % str(_phases(ids)))
	var third: int = await _send_next(host, ids, false)
	if third < 0:
		return ids
	await _advance(host, _spread_or_settled.bind(ids))
	return ids


#The save point is reached, or it cannot come since a run settled; a walk of several stops travels out again between
#its events, so the runs can still spread after one of them changes phase.
static func _spread_or_settled(ids: Array[int]) -> bool:
	var phases: Array = _phases(ids)
	return _spread(phases) or phases.has(-1)


#Sends the longest walk still open with free mercs, after dawn when asked; -1 when nothing could go.
static func _send_next(host: Node, ids: Array[int], by_day: bool = true) -> int:
	if by_day:
		await _advance(host, func() -> bool: return not ContractScheduler.is_night_minute(CampaignClock.now()))
	var open: Array[BoardEntry] = []
	for entry: BoardEntry in GameState.board.available():
		if (entry.contract == null or not entry.contract.local) and Reachability.entry_minutes(entry, Reachability.FOOT) > 0:
			open.append(entry)
	open.sort_custom(func(a: BoardEntry, b: BoardEntry) -> bool:
		return Reachability.entry_minutes(a, Reachability.FOOT) > Reachability.entry_minutes(b, Reachability.FOOT))
	for entry: BoardEntry in open:
		var busy: Array[int] = GameState.busy_uids()
		var cap: int = entry.contract.max_mercs if entry.contract != null and entry.contract.max_mercs > 0 else CREW
		var need: int = maxi(mini(CREW, cap), maxi(entry.merc_min, 1))
		var uids: Array[int] = []
		for merc: MercenaryData in GameState.mercs:
			if not busy.has(merc.merc_uid) and uids.size() < need:
				uids.append(merc.merc_uid)
		var sent: bool = uids.size() == need and GameState.dispatch(entry.id, GuiFixtures.run_for(uids, TRAVEL_COST))
		_tried.append("%d need %d %s" % [entry.id, need, str(sent)])
		if sent:
			ids.append(entry.id)
			return entry.id
	return -1


#Moves the clock a shift at a time until done says so or the day cap runs out; each shift draws from a generator seeded
#by the minute, so the frames between shifts change nothing.
static func _advance(host: Node, done: Callable) -> void:
	var cap: int = int(float(DAY_CAP * CampaignClock.MINUTES_PER_DAY) / float(SHIFT))
	for step: int in cap:
		if done.call():
			return
		seed(CampaignClock.now())
		await GameState.process_until(CampaignClock.now() + SHIFT)
		await host.get_tree().process_frame


#Steps the schedulers of ids alone, earliest due first, and settles each run that ends; each step draws from a
#generator seeded by its run and minute.
static func _drive(ids: Array[int]) -> Dictionary:
	seed(TWIN_SEED)
	for step: int in STEP_CAP:
		var next: BoardEntry = null
		for id: int in ids:
			var entry: BoardEntry = GameState.board.entry(id)
			if entry != null and entry.is_active() and entry.scheduler != null \
					and (next == null or entry.scheduler.next_due() < next.scheduler.next_due()):
				next = entry
		if next == null:
			break
		CampaignClock.advance_to(maxi(next.scheduler.next_due(), CampaignClock.now()))
		#Queued sound cues pick a sound from the generator; play them now, before a battle frame does.
		AudioManager.flush()
		seed(hash([next.id, CampaignClock.now()]))
		await next.scheduler.step()
		if next.scheduler.is_done():
			GameState._settle(next)
	var logs: Dictionary = {}
	var verdicts: Dictionary = {}
	var fates: Dictionary = {}
	var done: bool = true
	for id: int in ids:
		var entry: BoardEntry = GameState.board.entry(id)
		done = done and entry != null and not entry.is_active()
		logs[id] = entry.log_lines.duplicate() if entry != null else []
		verdicts[id] = entry.verdict if entry != null else ""
		var result: ContractResultData = GameState.result_of(id)
		var rows: Array = []
		if result != null:
			for member: ResultMemberData in result.members:
				rows.append([member.uid, member.fate])
		fates[id] = rows
	return {"done": done, "logs": logs, "verdicts": verdicts, "fates": fates, "bank": GameState.bank_notes}


static func _phase(id: int) -> int:
	var entry: BoardEntry = GameState.board.entry(id)
	return entry.scheduler.phase if entry != null and entry.is_active() and entry.scheduler != null else -1


static func _phases(ids: Array[int]) -> Array:
	var out: Array = []
	for id: int in ids:
		out.append(_phase(id))
	return out


static func _spread(phases: Array) -> bool:
	return phases.has(ContractScheduler.Phase.TRAVEL_OUT) and phases.has(ContractScheduler.Phase.TRAVEL_BACK) \
		and phases.any(func(p: Variant) -> bool: return MID_PHASES.has(int(p)))


static func _set_statics() -> void:
	MishapTally.accrued = 1.5
	MishapTally.clean_streak = 2
	BetrayalSystem.gate_percent = 12.5
	EventTrigger.missed_respites = 1


static func _ctx() -> SaveContext:
	var ctx := SaveContext.new()
	for merc: MercenaryData in MercParts.all_mercs():
		ctx.mercs_by_uid[merc.merc_uid] = merc
	return ctx


#File name to round-tripped file data: merc files, world, contracts and history.
static func _pack_all(ctx: SaveContext) -> Dictionary:
	var out: Dictionary = {}
	for file: StringName in _files():
		out[file] = SaveKit.round_trip(SaveParts.write_file(file, ctx))
	return out


static func _files() -> Array[StringName]:
	var out: Array[StringName] = []
	for file: StringName in SaveParts.files():
		if String(file).begins_with("merc_"):
			out.append(file)
	out.append_array([&"world", &"contracts", &"history"] as Array[StringName])
	return out


#Merc files first, so every other section finds its mercs listed.
static func _restore_all(snap: Dictionary) -> SaveContext:
	var ctx := SaveContext.new()
	for file: Variant in snap:
		if String(file).begins_with("merc_"):
			SaveParts.read_file(StringName(file), snap[file], ctx)
	for file: StringName in [&"world", &"contracts", &"history"] as Array[StringName]:
		if snap.has(file):
			SaveParts.read_file(file, snap[file], ctx)
	return ctx


static func _wipe() -> void:
	GameState.board = null
	GameState.active_contracts = {}
	GameState.mercs.clear()
	GameState.results = {}
	GameState.removed.clear()
	_clear_statics()


static func _rewind(saved: Dictionary) -> void:
	_wipe()
	CampaignClock.minutes = int(saved["minute"])
	GameState.bank_notes = int(saved["bank"])
	GameState._departure = (saved["departure"] as Dictionary).duplicate(true)
	GameState._away = (saved["away"] as Dictionary).duplicate(true)
	RollingPenalties.restore((saved["rolls"] as Dictionary).duplicate(true))
	GameState._day_contracts = (saved["day_contracts"] as Dictionary).duplicate(true)
	BattleEventResolver.last_state = null
	BattleEventResolver.last_enemies.clear()
	var names: Array[Dictionary] = []
	for memory: Dictionary in saved["names"]:
		names.append(memory.duplicate(true))
	NameGenerator.put_recent(names)


#Statics outside the sections of this suite that the drives read: issuer seats, the contract tally and the merc
#lists of the roster, bond and lifepath systems.
static func _held() -> Array[Script]:
	return [IssuerOpinion, LifepathTally, GuildRoster, BeauSystem, LifepathProgression]


static func _pack_held(ctx: SaveContext) -> Dictionary:
	var out: Dictionary = {}
	for script: Script in _held():
		out[script.get_global_name()] = SaveKit.round_trip(SaveWalk.pack_statics(script, ctx))
	return out


static func _restore_held(held: Dictionary, ctx: SaveContext) -> void:
	for script: Script in _held():
		SaveWalk.restore_statics(script, held[script.get_global_name()], ctx)


#A copy of the recent-name memory, which steers the names the drives roll.
static func _recent_names() -> Array[Dictionary]:
	var held: Array[Dictionary] = NameGenerator.take_recent()
	NameGenerator.put_recent(held)
	var out: Array[Dictionary] = []
	for memory: Dictionary in held:
		out.append(memory.duplicate(true))
	return out


static func _clear_statics() -> void:
	MishapTally.reset()
	BetrayalSystem.reset()
	EventTrigger.missed_respites = 0
	EventTrigger.last_line = ""
	RescueContractBuilder.pending_records.clear()
	ContractLibrary.pinned_names.clear()


static func _restore_state(snap: Dictionary, saved: Dictionary) -> SaveContext:
	var ctx: SaveContext = _restore_all(snap)
	_restore_held(saved["held"], ctx)
	return ctx


static func _restore_checks(res: Dictionary, snap: Dictionary, saved: Dictionary, old_board: ContractBoard,
		ids: Array[int], open: BoardEntry) -> void:
	var ctx: SaveContext = _restore_state(snap, saved)
	TestFixtures.check(res, "restore_problems_none", ctx.problems.is_empty(), ", ".join(ctx.problems))
	TestFixtures.check(res, "board_rebuilt", GameState.board != null and not is_same(GameState.board, old_board)
		and GameState.board.entries.size() == int(saved["entries"]))
	if GameState.board == null:
		return
	var again: Dictionary = _pack_all(_ctx())
	for file: StringName in [&"world", &"contracts", &"history"] as Array[StringName]:
		var gaps: PackedStringArray = SaveKit.diff(snap.get(file), again.get(file))
		TestFixtures.check(res, "%s_repack_equal" % file, gaps.is_empty(), ", ".join(gaps.slice(0, 3)))
	var merc_gaps := PackedStringArray()
	for merc: MercenaryData in GameState.mercs:
		var file: StringName = StringName("merc_%d" % merc.merc_uid)
		merc_gaps.append_array(SaveKit.diff(snap.get(file), again.get(file), String(file)))
	TestFixtures.check(res, "merc_files_repack_equal", merc_gaps.is_empty(), ", ".join(merc_gaps.slice(0, 3)))
	TestFixtures.check(res, "statics_equal", _statics() == saved["statics"], str(_statics()))
	_check_runs(res, ctx, ids, int(saved["active"]))
	if open == null:
		TestFixtures.check(res, "open_posting_round_trips", false, "no open posting at the save point")
		return
	var copy: BoardEntry = GameState.board.entry(open.id)
	TestFixtures.check(res, "open_posting_round_trips", copy != null and not is_same(copy, open) and copy.is_open()
		and copy.contract != null and copy.contract.contract_name == open.contract.contract_name
		and copy.expires_minute == open.expires_minute)


static func _check_runs(res: Dictionary, ctx: SaveContext, ids: Array[int], expected: int) -> void:
	var shared: bool = true
	var listed: bool = true
	var bound: bool = true
	var active: int = 0
	for id: int in ids:
		var entry: BoardEntry = GameState.board.entry(id)
		if entry == null or not entry.is_active() or entry.scheduler == null or entry.scheduler.run == null:
			continue
		active += 1
		var run: ContractRun = entry.scheduler.run
		shared = shared and is_same(run.contract, entry.contract)
		for merc: MercenaryData in run.team:
			listed = listed and is_same(ctx.mercs_by_uid.get(merc.merc_uid), merc)
		var before: int = entry.log_lines.size()
		if run.line_fn.is_valid():
			run.line_fn.call("probe line")
		bound = bound and entry.log_lines.size() == before + 1
		if entry.log_lines.size() > before:
			entry.log_lines.resize(before)
	TestFixtures.check(res, "active_runs_restored", active == expected and active > 0, "%d of %d" % [active, expected])
	TestFixtures.check(res, "run_shares_entry_contract", shared)
	TestFixtures.check(res, "run_team_listed_mercs", listed)
	TestFixtures.check(res, "run_log_sink_rebound", bound)
	var actives: bool = GameState.active_contracts.size() == expected
	for value: Variant in GameState.active_contracts.values():
		actives = actives and value is ActiveRun
	TestFixtures.check(res, "active_contracts_restored", actives, str(GameState.active_contracts.keys()))


static func _statics() -> Dictionary:
	var out: Dictionary = {}
	for script: Script in ContractParts.statics():
		out[script.get_global_name()] = SaveKit.round_trip(SaveWalk.pack_statics(script, SaveContext.new()))
	return out


static func _compare(res: Dictionary, twin: Dictionary, back: Dictionary, again: Dictionary) -> void:
	TestFixtures.check(res, "restored_drives_repeat", again == back, "%s; bank %d and %d"
		% [_log_gaps(back, again), back["bank"], again["bank"]])
	TestFixtures.check(res, "twin_both_finished", twin["done"] and back["done"],
		"%s and %s" % [str(twin["verdicts"]), str(back["verdicts"])])
	var gaps: String = _log_gaps(twin, back)
	TestFixtures.check(res, "twin_log_lines_equal", gaps == "", gaps)
	TestFixtures.check(res, "twin_verdicts_equal", twin["verdicts"] == back["verdicts"],
		"%s and %s" % [str(twin["verdicts"]), str(back["verdicts"])])
	TestFixtures.check(res, "twin_casualties_equal", twin["fates"] == back["fates"],
		"%s and %s" % [str(twin["fates"]), str(back["fates"])])
	TestFixtures.check(res, "twin_bank_equal", twin["bank"] == back["bank"], "%d and %d" % [twin["bank"], back["bank"]])


#The first differing log line of each run, "" when every log is equal.
static func _log_gaps(one: Dictionary, two: Dictionary) -> String:
	var lines: Array = []
	for id: Variant in one["logs"]:
		var a: Array = one["logs"][id]
		var b: Array = two["logs"].get(id, [])
		for i: int in maxi(a.size(), b.size()):
			if i >= a.size() or i >= b.size() or a[i] != b[i]:
				lines.append("%s line %d: %s | %s" % [str(id), i, a[i] if i < a.size() else "", b[i] if i < b.size() else ""])
				break
	return "; ".join(lines)


#Settled results and a removed merc round trip through the history file.
static func _history(res: Dictionary) -> void:
	var merc: MercenaryData = GameState.mercs[-1] if not GameState.mercs.is_empty() else null
	var record: RemovedMercRecord = GameState.remove_merc(merc.merc_uid, "Fired") if merc != null else null
	TestFixtures.check(res, "merc_removed", record != null)
	if record == null:
		return
	var ctx: SaveContext = _ctx()
	var packed: Dictionary = SaveKit.round_trip(SaveParts.write_file(&"history", ctx))
	var results: int = GameState.results.size()
	var removed: int = GameState.removed.size()
	GameState.results = {}
	GameState.removed.clear()
	var back := SaveContext.new()
	back.mercs_by_uid = ctx.mercs_by_uid
	SaveParts.read_file(&"history", packed, back)
	TestFixtures.check(res, "history_restore_problems_none", back.problems.is_empty(), ", ".join(back.problems))
	TestFixtures.check(res, "results_round_trip", results > 0 and GameState.results.size() == results,
		"%d of %d" % [GameState.results.size(), results])
	TestFixtures.check(res, "removed_round_trip", removed > 0 and GameState.removed.size() == removed
		and GameState.removed[-1].uid == record.uid and GameState.removed[-1].reason == record.reason)
	var gaps: PackedStringArray = SaveKit.diff(packed, SaveKit.round_trip(SaveParts.write_file(&"history", _ctx())))
	TestFixtures.check(res, "history_repack_equal", gaps.is_empty(), ", ".join(gaps.slice(0, 3)))
