extends Node

#The live campaign: the bank, the roster, the contract board and the clock that moves them.
#_ready only builds the clock child and wires the metrics sources, so a harness run is untouched;
#start_new_game is called by the GUI once the harness has declined the launch.
#A dispatch made between 22:00 and 6:00 is queued: the team waits in the tavern and leaves at 6:00.

const START_BANK := 100
const START_MERCS := 2
const FLOOR_TRIES := 3
const GUIDE_TRIES := 40
const START_LEVEL := 1
const LAUNCH_POSTINGS := 1
const START_DIFFICULTY := 1.0
const START_QUALITY := 0.9
const START_FOOT_TRIES := 10
#Loading.tsv rows of the campaign step lists.
const ROW_CAMPAIGN: StringName = &"ld_campaign"
const ROW_RESTORE: StringName = &"ld_restore"
const POSTING_NOTICE_KIND := "Contract"
const SALARY_HOUR := 8
const WISH_HOUR := 8
#A departure re-price this many points under the shown odds raises an Odds Dropped notice.
const ODDS_DROP_POINTS := 5
const CLOCK_NAME := "ClockRunner"
const QUEUED_TAG := "queued in the tavern"
const DEFAULT_EXTRAS: Dictionary = {"level_mode": "Auto"}
#Board states the contract list always shows; the rest are closed.
const LISTED_STATUSES: Array[String] = [BoardEntry.STATUS_DRAFT, BoardEntry.STATUS_ACTIVE]
#Closed states; each one stays on the list until the calendar month its closed_minute falls in ends.
const CLOSED_STATUSES: Array[String] = [BoardEntry.STATUS_SUCCEEDED, BoardEntry.STATUS_FAILED,
	BoardEntry.STATUS_EXPIRED, BoardEntry.STATUS_REJECTED]
#Reasons money_moved carries; a finance ledger reads these to sort its transaction list.
const REASON_TRAVEL: String = "travel"
const REASON_PAYROLL: String = "payroll"
const REASON_CONTRACT: String = "contract"
const REASON_TRAVEL_REFUND: String = "travel_refund"
const REASON_LOAN: String = "loan"
const REASON_LOAN_PAYMENT: String = "loan_payment"
const REASON_LOAN_PAYOFF: String = "loan_payoff"
const REASON_ODD_JOB: String = "odd_job"
const REASON_STOCK: String = "stock"
const REASON_DIVIDEND: String = "dividend"
const REASON_GUILD: String = "guild"
const REASON_SUBSCRIPTION: String = "subscription"
const REASON_UPGRADE: String = "upgrade"
const REASON_ADS: String = "ads"
const REASON_BAZAAR: String = "bazaar"
const REASON_LEGAL: String = "legal"
const REASON_FINE: String = "fine"
const REASON_BAIL: String = "bail"
const REASON_PERMIT: String = "permit"
const REASON_HIRING: String = "hiring"
const REASON_HIRE: String = "hire"
const REASON_BENEFIT: String = "benefit"
const REASON_BONUS: String = "bonus"
const REASON_MAIL: String = "mail"
#A credit carrying one of these reasons is income, so it never lowers the day's expenses.
const INCOME_REASONS: Array[String] = [REASON_LOAN, REASON_STOCK, REASON_DIVIDEND, REASON_MAIL]
#Ledger texts GameState writes itself; every other label comes from the caller.
const LABEL_PAYROLL: String = "Payroll"
const LABEL_REWARD: String = "%s - Reward"
const LABEL_BONUS: String = "%s - Merc Bonus"
const LABEL_TRAVEL: String = "Travel - %s (x%d)"
const LABEL_FARE_CHANGE: String = " (fare %+d)"
#The removed queue reason for a merc who switched sides on a contract.
const REMOVED_DEFECTED: String = "defected"
#The autoloads that take a tick each time the clock moves, in the order they run.
const TICK_ORDER: Array[String] = ["FinanceManager", "FinanceLedger", "BenefitsManager",
	"StockMarket", "MailCenter"]
const TICK_METHOD: String = "tick"
#The away registry takes the statuses from LOAN to ODD_JOB and nothing else.
const AWAY_FIRST_STATUS: int = GuiTypes.MercStatus.LOAN
const AWAY_LAST_STATUS: int = GuiTypes.MercStatus.ODD_JOB
#Views, transient fields and the fields other save sections write; section campaign saves every other variable.
const SAVE_SKIP: Array[StringName] = [&"roster", &"captives", &"contracts", &"hire_filter", &"contract_filter",
	&"logged_mode", &"logged_km", &"clock", &"started", &"tick_root", &"_clock_depth", &"mercs", &"board",
	&"removed", &"active_contracts", &"results", &"strict_restore", &"load_problems",
	&"restored", &"trip_warmer", &"_floor_draft", &"_draft_serial", &"guide_routed"]

signal contracts_changed
signal roster_changed
signal money_changed(bank_notes: int)
#Every debit and credit the bank takes, with the reason it moved (finance ledger, HUD flyouts).
signal money_moved(delta: int, reason: String)
#The same move with the ledger text a finance row prints; it follows money_moved every time.
signal money_logged(delta: int, reason: String, label: String)
signal day_changed(day_index: int)
signal month_changed(year: int, month: int)
signal speed_changed(level: int)
signal time_hold_changed(held: bool)
signal resume_speed_changed(level: int)
#A lock or an upsell asking for the Plans screen; target names the page and the row to open on.
signal go_to_plans_requested(target: Dictionary)
signal pip_modes_changed
#Promotions handing one campaign's applicants to the Hiring tab.
signal open_hiring_requested(campaign_id: int)
#Promotions handing one campaign's contracts to the Contracts window.
signal open_contracts_requested(campaign_id: int)
#A View in Calendar link asking the calendar to open on that day index.
signal open_calendar_requested(day: int)
#The HUD money counter asked to fly a change the bank has already taken.
signal money_fly_requested(amount: int)
#The same fly when it should be heard; a result opened again flies in silence.
signal money_fly_cued(amount: int)
#One posting settled and its result is waiting to be opened.
signal results_recorded(entry_id: int)
signal results_seen(entry_id: int)
#A team was sent out, or queued at night to leave at 6:00.
signal dispatched(run: ActiveRun)
signal contracts_posted(count: int)
signal contract_rejected(entry_id: int)
#One posting left the unseen list by being viewed; only the HUD dot reads it, so the board does not rebuild.
signal postings_seen
#One merc left the guild or came back to it (the away registry).
signal away_changed(uid: int)
#A new campaign is fully set up; the per-campaign managers reset on it.
signal game_started
#A saved campaign was read back; views_refreshed follows.
signal game_loaded
#roster, captives and contracts were rebuilt; it fires on every clock step as well as on a change.
signal views_refreshed
#A merc on the run of entry_id lost HP in a contract event; once per merc per event.
signal merc_hurt(entry_id: int, uid: int)

var bank_notes: int = START_BANK
var guild_home_key: StringName:
	get:
		return StringName(GuildHallState.place_name().to_lower())
var mercs: Array[MercenaryData] = []
var roster: Array[MercView] = []
#The captives' views, kept off roster; only the roster list shows them, when its filter asks.
var captives: Array[MercView] = []
var board: ContractBoard = null
var contracts: Array[ContractView] = []
var active_contracts: Dictionary = {}
#Entry id to ActiveRun: the night dispatches that leave at 6:00, each one in active_contracts too.
var queued: Dictionary = {}
var merc_extras: Dictionary = {}
#Merc uid to the level-up mode it is coached on; a uid with no entry runs on Auto (PipDefs).
var pip_modes: Dictionary = {}
#The applicant filter the Hiring tab picks up once; {} while nothing has asked for one.
var hire_filter: Dictionary = {}
#The contract filter the Contracts window picks up once; {} while nothing has asked for one.
var contract_filter: Dictionary = {}
#Entry id to ContractResultData: what every settled posting paid, kept for the results screen.
var results: Dictionary = {}
#Entry id to true once the player has opened that result.
var seen_results: Dictionary = {}
#The result the Contracts window reopens after a trip to the Plans page; -1 while none waits.
var result_return_id: int = -1
#Entry id to true for open postings that landed since the player last viewed them.
var unseen_postings: Dictionary[int, bool] = {}
#Entry id to {merc uid: snapshot}: what each merc looked like when the team left.
var _departure: Dictionary = {}
#Merc uid to {status, until}: every merc the guild sent away (LOAN to CAPTURED).
var _away: Dictionary = {}
#Every merc the guild no longer has, oldest first, kept for the systems that bring them back.
var removed: Array[RemovedMercRecord] = []
var clock: ClockRunner = null
var started: bool = false
#Where the ticked managers are looked up; a suite points it at its own probe parent.
var tick_root: String = "/root/"

#Day counters for the metrics record; the guild source reads and clears them.
var _day_expenses: int = 0
#The travel mode and distance of the money movement being logged, for FinanceLedger to stamp on its
#row; empty outside a travel charge or refund.
var logged_mode: String = ""
var logged_km: int = 0
var _day_contracts: Dictionary = {}
var _dead_counted: int = 0

#Above zero while the clock settles time; money moved then is a clock deduction and plays no cue.
var _clock_depth: int = 0
#Every draw of the daily contract round; seed_round pins it for a test.
var _round_rng: RandomNumberGenerator = RandomNumberGenerator.new()
#The floor posting draft_floor generated ahead and post_floor posts, as {entry, basis}; kept off the board and out of
#the pool till then.
var _floor_draft: Dictionary = {}
var _draft_serial: int = 0
#The posting the guided contract chapter selects first; -1 for none.
var guide_first_id: int = -1
#The draws the last settle_guide_first routed.
var guide_routed: int = 0
#Searches the open postings' chained trips a frame at a time whenever the board changes.
var trip_warmer: TripWarmer = null
#The day a new game started on; its 8:00 round is skipped (the opening board stands in for it).
var _start_day: int = -1
#When true, a restore whose sections report a problem fails and leaves a fresh campaign.
var strict_restore: bool = false
#The problems the last restore reported.
var load_problems: PackedStringArray = PackedStringArray()
#True when the last restore put the campaign back.
var restored: bool = false


func _ready() -> void:
	clock = ClockRunner.new()
	clock.name = CLOCK_NAME
	clock.processor = process_until
	add_child(clock)
	clock.day_changed.connect(_on_clock_day)
	clock.month_changed.connect(_on_clock_month)
	clock.speed_changed.connect(speed_changed.emit)
	clock.hold_changed.connect(time_hold_changed.emit)
	clock.resume_speed_changed.connect(resume_speed_changed.emit)
	day_changed.connect(MetricsHistory.record_day)
	MetricsHistory.merc_source = _merc_metrics
	MetricsHistory.contract_source = _contract_metrics
	MetricsHistory.guild_source = _guild_metrics
	SubscriptionManager.changed.connect(prune_pip_modes)
	trip_warmer = TripWarmer.new(get_tree())
	contracts_changed.connect(_warm_trips)
	if not Onboarding.changed_hooks.has(_warm_trips):
		Onboarding.changed_hooks.append(_warm_trips)
	roster_changed.connect(DispatchPricing.drop)


func _exit_tree() -> void:
	Onboarding.changed_hooks.erase(_warm_trips)


#A fresh guild: START_MERCS level 1 mercs are hired in order with the opening board, both dated to the start minute
#(MapStormShowcase.launch_minute of START_MINUTE). opts may set mercs (count hired), bank (start notes) and board
#(false leaves the board empty); the hall stays unplaced here for every opts value.
func start_new_game(opts: Dictionary = {}) -> void:
	LoadPace.new().run_inline(new_game_steps(opts))


#start_new_game as steps a loading screen can drive one slice per frame. Driven, the clock is held and auto-save is
#off from the first step to the last.
func new_game_steps(opts: Dictionary = {}) -> Array[LoadStep]:
	var run: Dictionary = {"opts": opts, "fill_board": bool(opts.get("board", true)), "now": 0}
	var steps: Array[LoadStep] = [LoadStep.of(ROW_CAMPAIGN, _start_hold.bind(run))]
	steps.append_array(_reset_steps(ROW_CAMPAIGN, run))
	steps.append(LoadStep.of(ROW_CAMPAIGN, _start_bank.bind(run)))
	for i: int in range(int(opts.get("mercs", START_MERCS))):
		steps.append(LoadStep.of(ROW_CAMPAIGN, _start_hire.bind(i)))
	steps.append(LoadStep.of(ROW_CAMPAIGN, _start_rosters))
	steps.append(LoadStep.of(ROW_CAMPAIGN, _start_board.bind(run)))
	steps.append(LoadStep.of(ROW_CAMPAIGN, _start_views))
	steps.append(LoadStep.of(ROW_CAMPAIGN, announce_start))
	steps.append(LoadStep.of(ROW_CAMPAIGN, _start_after.bind(run)))
	steps.append(LoadStep.of(ROW_CAMPAIGN, _start_trips.bind(run)))
	return steps


#Driven, nothing reads the campaign as started until _start_views; the HUD quit and window close read started.
func _start_hold(pace: LoadPace, run: Dictionary) -> void:
	if pace.driven:
		await wait_clock_idle(pace)
		run["autosave"] = SaveGame.enabled
		SaveGame.enabled = false
		started = false
		hold_time(self)


#Driven: waits out a clock tick or a sliced settle still in flight, so no tick finishes on a campaign being reset.
func wait_clock_idle(pace: LoadPace) -> void:
	while pace.driven and ((clock != null and clock.busy) or FrameSlicer.is_armed()):
		await pace.frame()


func _start_bank(_pace: LoadPace, run: Dictionary) -> void:
	bank_notes = int(run["opts"].get("bank", START_BANK))


func _start_hire(_pace: LoadPace, index: int) -> void:
	var previous_level: int = MercGenerator.forced_level
	MercGenerator.forced_level = START_LEVEL
	var merc: MercenaryData = MercGenerator.generate(index)
	MercGenerator.forced_level = previous_level
	hire(merc)


func _start_rosters(_pace: LoadPace) -> void:
	GuildRoster.set_roster(mercs)
	BeauSystem.set_roster(mercs)
	SubscriptionManager.reset()
	SubscriptionManager.apply_harness_flag()


func _start_board(pace: LoadPace, run: Dictionary) -> void:
	board = ContractBoard.new()
	run["now"] = CampaignClock.now()
	if run["fill_board"]:
		await _launch_opening_board(int(run["now"]), pace)


func _start_views(_pace: LoadPace) -> void:
	NotificationCenter.reset()
	started = true
	refresh_views()


func _start_after(_pace: LoadPace, run: Dictionary) -> void:
	if run["fill_board"]:
		var now: int = int(run["now"])
		var expired: bool = _expire_postings(now)
		var floor_posted: bool = board.available().is_empty() \
			and DailyContractRound.opening_fallback(board, now, _round_rng) > 0
		if expired or floor_posted:
			refresh_views()
			contracts_changed.emit()


#Driven, the opening postings' trips are searched on the loading screen before the clock and auto-save return;
#inline, the warmer searches them a frame apart.
func _start_trips(pace: LoadPace, run: Dictionary) -> void:
	_warm_trips()
	if pace.driven:
		await trip_warmer.drain(pace)
		release_time(self)
		SaveGame.enabled = bool(run["autosave"])


func _warm_trips() -> void:
	if trip_warmer != null:
		trip_warmer.queue_board(board)


#game_started as a step: inline one emit; driven, every connection in connection order as a slice of its own. When a
#handler's object names that handler through start_sliced_for(), start_sliced(pace) runs in its place over several slices.
func announce_start(pace: LoadPace) -> void:
	if not pace.driven:
		game_started.emit()
		return
	await _run_connections(game_started, pace)


func _run_connections(sig: Signal, pace: LoadPace) -> void:
	var first: bool = true
	for connection: Dictionary in sig.get_connections():
		var handler: Callable = connection["callable"]
		if not handler.is_valid() or not sig.is_connected(handler):
			continue
		if not first:
			await pace.frame()
		first = false
		if int(connection["flags"]) & CONNECT_ONE_SHOT:
			sig.disconnect(handler)
		var target: Object = handler.get_object()
		if int(connection["flags"]) & CONNECT_DEFERRED:
			handler.call_deferred()
		elif target != null and target.has_method(&"start_sliced_for") \
				and StringName(target.call(&"start_sliced_for")) == handler.get_method():
			await target.call(&"start_sliced", pace)
		else:
			handler.call()


#Clears every campaign holder to the state a new campaign starts from: the metrics history, merc pool and
#campaign knowledge empty, the clock at the start minute, the bank at START_BANK. New games and loads both run it.
func reset_campaign_state() -> void:
	DispatchPricing.drop()
	for part: Callable in _reset_parts():
		part.call()


#reset_campaign_state in the order it runs, cut where a part costs on its own.
func _reset_parts() -> Array[Callable]:
	return [_reset_records, _reset_contract_resources, _reset_clock, _reset_lists, _reset_weather, _reset_opinion]


#One step per reset part; a step returns at once while job["failed"] is true.
func _reset_steps(row: StringName, job: Dictionary) -> Array[LoadStep]:
	var steps: Array[LoadStep] = []
	for part: Callable in _reset_parts():
		steps.append(LoadStep.of(row, _job_step.bind(job, part.unbind(2))))
	return steps


#Runs work(pace, job) unless the job has failed.
func _job_step(pace: LoadPace, job: Dictionary, work: Callable) -> void:
	if not job.get("failed", false):
		await work.call(pace, job)


func _reset_records() -> void:
	MetricsHistory.clear()
	MercPool.clear()
	CampaignKnowledge.clear()


func _reset_contract_resources() -> void:
	ContractResourceBuilder.build_all()


func _reset_clock() -> void:
	CampaignClock.reset()
	CampaignClock.advance_to(MapStormShowcase.launch_minute(TrynnCalendar.START_MINUTE))
	_round_rng.randomize()
	_start_day = day()


func _reset_lists() -> void:
	mercs.clear()
	roster.clear()
	captives.clear()
	contracts.clear()
	merc_extras.clear()
	pip_modes.clear()
	hire_filter.clear()
	contract_filter.clear()
	active_contracts.clear()
	queued.clear()
	results.clear()
	seen_results.clear()
	result_return_id = -1
	unseen_postings.clear()
	_departure.clear()
	_away.clear()
	removed.clear()
	_floor_draft = {}
	guide_first_id = -1
	bank_notes = START_BANK
	_day_expenses = 0
	_day_contracts.clear()
	_dead_counted = 0
	GuildRecord.reset()
	Onboarding.end()
	GuildHallSetup.reset()
	MishapTally.reset()


func _reset_weather() -> void:
	MapWeather.request_seed()


func _reset_opinion() -> void:
	IssuerOpinion.reset(ClientRegistry.market_companies(), ClientRegistry.lender_relationships())


#Puts a saved campaign back from {file: {section id: data}} with time held: a reset, game_started for the managers,
#every section in restore order, then game_loaded and views_refreshed. Auto-save turns on only when it returns true.
func restore_campaign(parts: Dictionary) -> bool:
	LoadPace.new().run_inline(restore_steps({"parts": parts}))
	return restored


#restore_campaign as steps. job["parts"] is read when the sections step runs, so an earlier step may fill it. A
#failed restore sets job["failed"] and leaves restored false; every step returns at once while job["failed"] is true.
func restore_steps(job: Dictionary) -> Array[LoadStep]:
	var steps: Array[LoadStep] = [LoadStep.of(ROW_RESTORE, _restore_begin.bind(job))]
	steps.append_array(_reset_steps(ROW_RESTORE, job))
	for work: Callable in [_reset_session.unbind(2), announce_start.unbind(1), _restore_sections,
			_restore_views.unbind(2), _restore_loaded.unbind(2), _restore_trips.unbind(1), _restore_end.unbind(2)]:
		steps.append(LoadStep.of(ROW_RESTORE, _job_step.bind(job, work)))
	return steps


func _restore_begin(pace: LoadPace, job: Dictionary) -> void:
	restored = false
	if job.get("failed", false):
		return
	await wait_clock_idle(pace)
	hold_time(self)
	SaveGame.enabled = false
	job["was_started"] = started
	if pace.driven:
		started = false


func _restore_sections(pace: LoadPace, job: Dictionary) -> void:
	var ctx := SaveContext.new()
	await _read_sections(job.get("parts", {}), ctx, pace)
	load_problems = ctx.problems
	if strict_restore and not ctx.problems.is_empty():
		_fresh_reset()
		await announce_start(pace)
		started = bool(job["was_started"])
		release_time(self)
		job["failed"] = true


func _restore_views() -> void:
	GuildRoster.set_roster(mercs)
	BeauSystem.set_roster(mercs)
	started = true
	_rebuild_views()


func _restore_loaded() -> void:
	game_loaded.emit()


#Driven, the restored postings' trips and the hall walks are searched on the loading screen while the clock is held;
#inline, the warmer searches them a frame apart.
func _restore_trips(pace: LoadPace) -> void:
	_warm_trips()
	if pace.driven and trip_warmer != null:
		await trip_warmer.drain(pace)


func _restore_end() -> void:
	views_refreshed.emit()
	SaveGame.enabled = true
	release_time(self)
	restored = true


#The reset campaign a restore starts from; game_started then resets every manager.
func _fresh_reset() -> void:
	reset_campaign_state()
	_reset_session()


func _reset_session() -> void:
	SubscriptionManager.reset()
	NotificationCenter.reset()
	board = ContractBoard.new()


#Reads one section at a time in SaveParts order, so a section that shares a file with a later one never reads first.
func _read_sections(parts: Dictionary, ctx: SaveContext, pace: LoadPace) -> void:
	SaveParts.ensure()
	var files_of: Dictionary = {}
	for row: Array in SaveParts.ORDER:
		files_of[row[0]] = row[1]
	for id: StringName in SaveParts.ids():
		var file: StringName = files_of.get(id, id)
		if file == &"":
			for key: Variant in parts:
				if String(key).begins_with(id):
					SaveParts.read_file(StringName(key), parts[key], ctx)
					if pace.due():
						await pace.frame()
		elif parts.has(file) and (parts[file] as Dictionary).has(id):
			SaveParts.read_file(file, {id: parts[file][id]}, ctx)
		if pace.due():
			await pace.frame()


#The weather and atmosphere state a campaign save writes; restore_weather loads it back with no opening storms.
func weather_state() -> Dictionary:
	return MapWeather.state()


func restore_weather(d: Dictionary) -> void:
	MapWeather.restore(d)


#The opening posting at START_DIFFICULTY and START_QUALITY, redrawn up to START_FOOT_TRIES times until foot reaches it.
func _launch_opening_board(now: int, pace: LoadPace) -> void:
	var previous: float = ContractGenerator.forced_difficulty
	ContractGenerator.forced_difficulty = START_DIFFICULTY
	for _try: int in range(START_FOOT_TRIES):
		board.launch(now, LAUNCH_POSTINGS)
		if board.entries.is_empty() or Reachability.can_reach(board.entries[0], Reachability.FOOT, now):
			break
		if pace.due():
			await pace.frame()
	ContractGenerator.forced_difficulty = previous
	for entry: BoardEntry in board.entries:
		entry.quality = START_QUALITY


#Signs one merc on at the current minute; their wage and opening opinion are fixed here.
func hire(merc: MercenaryData) -> void:
	if merc == null:
		return
	var earlier: Array[MercenaryData] = []
	earlier.assign(mercs)
	SalarySystem.hire(merc, earlier, CampaignClock.now())
	merc.idle_since_minute = CampaignClock.now()
	mercs.append(merc)
	merc_extras[merc.merc_uid] = DEFAULT_EXTRAS.duplicate(true)
	GuildRoster.set_roster(mercs)
	refresh_views()
	roster_changed.emit()


#Pins the daily contract round's draws.
func seed_round(seed_value: int) -> void:
	_round_rng.seed = seed_value


#True while the clock settles time: inside process_until and while the day and month signals run.
func clock_moving() -> bool:
	return _clock_depth > 0


#Moves the campaign to a minute, settling everything due on the way in order. A tick may
#jump over several due moments, so the earliest is fired one at a time until none is left.
#The clock depth covers each synchronous step and is never held across a scheduler await or a frame wait.
#FrameSlicer moves long work to later frames between due moments, round jobs, applicants and scheduler steps.
func process_until(target: int) -> void:
	var contracts_dirty: bool = false
	var roster_dirty: bool = false
	var start_month: Dictionary = TrynnCalendar.date_of(CampaignClock.now())
	FrameSlicer.arm()
	while true:
		await _slice_pause()
		var now: int = CampaignClock.now()
		var salary_at: int = _next_salary_minute(now)
		var expiry_at: int = board.next_expiry_minute() if board != null else -1
		var warn_at: int = _next_warning_minute(now)
		var refill_at: int = board.next_refill_minute(now) if board != null else -1
		var depart_at: int = _next_depart_minute(now)
		var wish_at: int = _next_wish_minute(now)
		var due: int = -1
		due = _earliest(due, salary_at, target)
		due = _earliest(due, expiry_at, target)
		due = _earliest(due, warn_at, target)
		due = _earliest(due, refill_at, target)
		due = _earliest(due, depart_at, target)
		due = _earliest(due, wish_at, target)
		for entry: BoardEntry in _active_entries():
			due = _earliest(due, entry.scheduler.next_due(), target)
		if due < 0:
			break
		_clock_depth += 1
		CampaignClock.advance_to(due)
		if salary_at == due:
			_debit_salaries()
		if wish_at == due:
			BenefitsManager.tick(due)
			BenefitsManager.book.roll_wishes(due)
		if _expire_postings(due):
			contracts_dirty = true
		if board != null and refill_at == due and day() != _start_day:
			await _slice_pause()
			var first_id: int = board.next_id
			MapTickTiming.enter(MapTickTiming.POSTING)
			var steps: DailyContractRound.Steps = DailyContractRound.begin(board, due, _round_rng)
			await _slice_pause()
			while steps.step():
				await _slice_pause()
			var posted: int = int(steps.out["provisioned"])
			if posted > 0:
				contracts_dirty = true
				contracts_posted.emit(posted)
				_note_postings(posted, due, first_id)
			MapTickTiming.leave(MapTickTiming.POSTING)
			MapTickTiming.enter(MapTickTiming.HIRE)
			await PromotionsManager.hire_round(due, _slice_pause)
			MapTickTiming.leave(MapTickTiming.HIRE)
		if depart_at == due:
			BenefitsManager.tick(due)
			_depart_queued(due)
			contracts_dirty = true
			roster_dirty = true
		if (refill_at == due or depart_at == due) and _expire_postings(due):
			contracts_dirty = true
		_clock_depth -= 1
		for entry: BoardEntry in _active_entries():
			if entry.scheduler.next_due() != due:
				continue
			await _slice_pause()
			if not entry.is_active() or entry.scheduler == null or entry.scheduler.next_due() != due:
				continue
			MapTickTiming.enter(MapTickTiming.SCHEDULER)
			await entry.scheduler.step()
			MapTickTiming.leave(MapTickTiming.SCHEDULER)
			emit_hurt(entry)
			contracts_dirty = true
			roster_dirty = true
			if entry.scheduler.is_done():
				_clock_depth += 1
				_settle(entry)
				_clock_depth -= 1
	_clock_depth += 1
	CampaignClock.advance_to(target)
	if _clear_returned_away(CampaignClock.now()):
		roster_dirty = true
	MapTickTiming.enter(MapTickTiming.MANAGERS)
	_tick_managers(CampaignClock.now())
	MapTickTiming.leave(MapTickTiming.MANAGERS)
	_tick_airships(CampaignClock.now())
	NotificationCenter.escalate(CampaignClock.now())
	if not RestSystem.complete_due_rests(mercs, target).is_empty():
		roster_dirty = true
	if not BenefitsManager.book.furlough_lines.is_empty():
		roster_dirty = true
	BenefitsManager.book.furlough_lines.clear()
	_clock_depth -= 1
	if _month_turned(start_month, CampaignClock.now()):
		contracts_dirty = true
	MapTickTiming.enter(MapTickTiming.VIEWS)
	refresh_views()
	if contracts_dirty:
		contracts_changed.emit()
	if roster_dirty:
		roster_changed.emit()
	MapTickTiming.leave(MapTickTiming.VIEWS)
	FrameSlicer.disarm()


#Waits a frame when this frame's clock work is past the slice budget; the clock depth drops and tick timing stops
#for the wait.
func _slice_pause() -> void:
	if not FrameSlicer.due():
		return
	var depth: int = _clock_depth
	_clock_depth = 0
	MapTickTiming.suspend()
	await FrameSlicer.pause()
	MapTickTiming.resume()
	_clock_depth = depth


#Every away merc whose return minute has passed is back on the roster; true when a row went.
func _clear_returned_away(now: int) -> bool:
	var back: Array[int] = []
	for uid: int in _away:
		var ends: int = int((_away[uid] as Dictionary)["until"])
		if ends >= 0 and ends <= now:
			back.append(uid)
	if back.is_empty():
		return false
	for uid: int in back:
		var returned: int = int((_away[uid] as Dictionary)["until"])
		_away.erase(uid)
		RestSystem.idle_restart(merc_by_uid(uid), returned)
		away_changed.emit(uid)
	return true


#Hands the new minute to every manager that keeps its own timed events, in TICK_ORDER; a manager
#without a tick and one this build does not carry are both skipped.
func _tick_managers(now: int) -> void:
	for manager: String in TICK_ORDER:
		var node: Node = get_node_or_null(tick_root + manager)
		if node != null and node.has_method(TICK_METHOD):
			node.call(TICK_METHOD, now)


#The clock's day and month signals reach their listeners inside clock_moving(): their bills are clock deductions.
func _on_clock_day(day_index: int) -> void:
	_clock_depth += 1
	day_changed.emit(day_index)
	_clock_depth -= 1


func _on_clock_month(year: int, month: int) -> void:
	_clock_depth += 1
	month_changed.emit(year, month)
	_clock_depth -= 1


#Calls on_day for each day after last_day up to the day of now and returns the new last day; under zero only records today.
func for_each_new_day(last_day: int, now: int, on_day: Callable) -> int:
	var today: int = TrynnCalendar.day_index(now)
	if last_day < 0:
		return today
	while last_day < today:
		last_day += 1
		on_day.call(last_day)
	return last_day


#Sends a team out: the travel cost leaves the bank at once and the scheduler takes over the run.
func dispatch(entry_id: int, run: ActiveRun) -> bool:
	if board == null or run == null:
		return false
	var entry: BoardEntry = board.entry(entry_id)
	if entry == null or not entry.is_open():
		return false
	var uids: Array[int] = run.uids()
	if uids.is_empty():
		return false
	var busy: Array[int] = busy_uids()
	var team: Array[MercenaryData] = []
	for uid: int in uids:
		var merc: MercenaryData = merc_by_uid(uid)
		if merc == null or busy.has(uid) or not RestSystem.is_deployable(merc):
			return false
		team.append(merc)
	if not _required_roles_met(entry, run):
		return false
	if not DispatchGate.refusals(entry, run, team).is_empty():
		return false
	run.foot_exempt = bool(PartyPace.exempt(team)["exempt"])
	var held: Dictionary = {"minutes": entry.mode_minutes.duplicate(), "out": run.out_legs.duplicate(),
		"back": run.back_legs.duplicate()}
	_settle_trip(entry, run)
	var now: int = CampaignClock.now()
	var saving: int = _fare_saving(entry, run, team)
	if not _dispatch_allowed(entry, run, now, team):
		return _unsettle(entry, run, held)
	if ContractScheduler.is_night_minute(now):
		return _queue_dispatch(entry, run, now, saving) or _unsettle(entry, run, held)
	var scheduler: ContractScheduler = board.activate(entry_id, team,
		Reachability.entry_minutes(entry, run.travel_mode, run.foot_exempt), now, line_sink(entry), run.leader_uid(),
		run.travel_mode, run_roles(run), run.odds, run.model,
		Reachability.entry_back_minutes(entry, run.travel_mode, run.foot_exempt), run.return_mode)
	if scheduler == null:
		return _unsettle(entry, run, held)
	run.dispatched_minute = now
	run.depart_minute = now
	run.entry_id = entry_id
	_stamp_legs(run, entry, scheduler)
	_push_odds_drop(entry, scheduler.run)
	_travel_money(run, entry.distance_km, false, saving)
	active_contracts[entry_id] = run
	_take_airship(run)
	unseen_postings.erase(entry_id)
	_sync_postings_row()
	_snap_departure(entry_id, team)
	refresh_views()
	contracts_changed.emit()
	dispatched.emit(run)
	return true


#The venture must make the deadline, a train leg needs its nation's guild train home, in the red both legs walk,
#and each paid leg must fit the bank left when it is paid. A home side with chain legs bills them by chain_fare, never
#below what the fare leaves after the out side; a home side without legs bills that remainder. Both sides bill at the
#modifiers of team.
func _dispatch_allowed(entry: BoardEntry, run: ActiveRun, now: int, team: Array = []) -> bool:
	if not Reachability.can_reach(entry, run.travel_mode, now):
		return false
	if TrainSlots.rides_train(run) and not TrainSlots.open(entry, active_contracts.values(), board, run):
		return false
	if _uses_airship(run) and GuildHallState.is_placed() and GuildBuild.docked() <= 0:
		return false
	if is_in_red() and (run.travel_mode != Reachability.FOOT or run.return_mode != Reachability.FOOT):
		return false
	var out_cost: int = _out_fare(entry, run, run.travel_cost, team)
	var back_cost: int = _home_fare(entry, run, run.travel_cost - out_cost, team)
	return Reachability.fare_ok(run.travel_mode, out_cost, bank_notes) \
		and Reachability.fare_ok(run.return_mode, back_cost, bank_notes - out_cost)


#The out side of a fare of total notes: its venture fare at the modifiers of team, held to total.
func _out_fare(entry: BoardEntry, run: ActiveRun, total: int, team: Array) -> int:
	var venture: int = DispatchLogic.side_fare(GuiTypes.travel_mode(run.travel_mode), run.out_legs, run.uids().size(),
		maxi(1, entry.merc_min), entry.distance_km, _foot_bill_minutes(entry, run), team)
	return clampi(venture, 0, total)


#The home side of a fare: the rest the fare leaves after the out side, or its chain fare at the modifiers of team when it
#has legs and that is more.
func _home_fare(entry: BoardEntry, run: ActiveRun, rest: int, team: Array) -> int:
	if run.back_legs.is_empty():
		return rest
	return maxi(DispatchLogic.chain_fare(run.back_legs, run.uids().size(), maxi(1, entry.merc_min), team), rest)


#The foot route minutes a foot fare of the run bills, out or home; -1 when the posting has no foot route. A missing way
#back bills the minutes out.
func _foot_bill_minutes(entry: BoardEntry, run: ActiveRun, back: bool = false) -> int:
	if Reachability.foot_route_minutes(entry) < 0:
		return -1
	var minutes: int = Reachability.entry_minutes(entry, Reachability.FOOT, run.foot_exempt)
	if not back:
		return minutes
	var home: int = Reachability.entry_back_minutes(entry, Reachability.FOOT, run.foot_exempt)
	return home if home >= 0 else minutes


#The notes the team's price modifiers took off a run whose fare is the one the team bills at (the dispatch window builds
#it so); a run holding any other fare names no saving.
func _fare_saving(entry: BoardEntry, run: ActiveRun, team: Array) -> int:
	if team.is_empty():
		return 0
	var billed: int = _run_fare(entry, run, team)
	return _run_fare(entry, run, []) - billed if billed == run.travel_cost else 0


#Both sides of a run's fare from its modes, legs and posting, billed at the price modifiers of team.
func _run_fare(entry: BoardEntry, run: ActiveRun, team: Array) -> int:
	var crew: int = run.uids().size()
	var merc_min: int = maxi(1, entry.merc_min)
	var out: int = DispatchLogic.side_fare(GuiTypes.travel_mode(run.travel_mode), run.out_legs, crew, merc_min,
		entry.distance_km, _foot_bill_minutes(entry, run), team)
	return out + DispatchLogic.side_fare(GuiTypes.travel_mode(run.return_mode), run.back_legs, crew, merc_min,
		entry.distance_km, _foot_bill_minutes(entry, run, true), team)


func _uses_airship(run: ActiveRun) -> bool:
	if run == null:
		return false
	var key: String = String(GuildBuild.FEATURE_AIRSHIP)
	if run.travel_mode == key or run.return_mode == key:
		return true
	for leg: Dictionary in run.out_legs + run.back_legs:
		if String(leg.get("rate_key", "")) == key:
			return true
	return false


#A run by airship takes one from the Sky-docks until it is settled or called off, or until the ferry home lands for a
#run with no return flight.
func _take_airship(run: ActiveRun) -> void:
	if _uses_airship(run) and GuildHallState.is_placed():
		run.airship_out = GuildBuild.take_airship(run.entry_id)
		if run.airship_out:
			_track_airship(run, CampaignClock.now())


func _return_airship(run: ActiveRun) -> void:
	if run != null and run.airship_out:
		run.airship_out = false
		run.air_state = AirshipTimeline.State.HOME
		run.air_dock = GuildBuild.NO_DOCK
		run.air_since = -1
		run.air_free_minute = -1
		GuildBuild.return_airship(run.entry_id)


#Moves every held airship along its run's AirshipTimeline and frees the one whose ferry home has landed; an airship
#loaded with an unknown run pairs with a run that holds one, and one no run claims is freed.
func _tick_airships(now: int) -> void:
	var ids: Array = active_contracts.keys()
	ids.sort()
	for id: Variant in ids:
		var run: ActiveRun = active_contracts[id] as ActiveRun
		if run == null or not run.airship_out:
			continue
		if run.air_free_minute >= 0 and now >= run.air_free_minute:
			_return_airship(run)
		else:
			_track_airship(run, now)
	GuildBuild.free_unknown()


func _track_airship(run: ActiveRun, now: int) -> void:
	var plan: Dictionary = air_plan(run, now)
	run.air_state = int(plan["state"])
	run.air_dock = plan["dock"]
	run.air_since = int(plan["since"])
	run.air_free_minute = int(plan["free"])
	GuildBuild.set_airship(run.entry_id, run.air_state, run.air_dock, run.air_since, run.air_free_minute)


#{state, dock, since, free} of the run's airship at minute, from AirshipTimeline: since is the minute that state began
#(the dispatch minute before the first flight) and free the minute the empty ferry lands home for a run with a flight
#out and none home, -1 otherwise. The ferry and the hover cost no fare.
func air_plan(run: ActiveRun, minute: int) -> Dictionary:
	var depart: int = run.depart_minute if run.depart_minute >= 0 else run.dispatched_minute
	var back_depart: int = depart + run.out_minutes + run.work_minutes
	var pose: Dictionary = AirshipTimeline.at(run.out_legs, run.back_legs, depart, back_depart, minute)
	var a: int = AirshipTimeline.air_index(run.out_legs)
	var b: int = AirshipTimeline.air_index(run.back_legs)
	var marks: Array[int] = []
	var free: int = -1
	if a >= 0:
		var t0: int = depart + _legs_minutes(run.out_legs, a)
		var span: int = int(run.out_legs[a].get("minutes", 0))
		marks.append_array([t0, t0 + span])
		if b < 0:
			free = t0 + 2 * span
			marks.append(free)
	if b >= 0:
		var r0: int = back_depart + _legs_minutes(run.back_legs, b)
		var r_span: int = int(run.back_legs[b].get("minutes", 0))
		marks.append_array([r0, r0 + r_span])
		if a < 0:
			marks.append(r0 - r_span)
	var since: int = run.dispatched_minute
	for mark: int in marks:
		if mark <= minute:
			since = maxi(since, mark)
	return {"state": int(pose["state"]), "dock": pose["dock"], "since": since, "free": free}


static func _legs_minutes(legs: Array[Dictionary], count: int) -> int:
	var total: int = 0
	for i: int in count:
		total += int(legs[i].get("minutes", 0))
	return total


#Calls a queued dispatch off before 6:00: the travel money comes back and the posting reopens.
#A team already on the road cannot be called back this way.
func cancel_dispatch(entry_id: int) -> bool:
	if not queued.has(entry_id):
		return false
	var entry: BoardEntry = board.entry(entry_id) if board != null else null
	_call_off_queued(entry_id, entry, queued[entry_id] as ActiveRun, -1)
	refresh_views()
	contracts_changed.emit()
	roster_changed.emit()
	return true


#A turned-down posting leaves the board for good and cools its type; a story posting stays listed as Rejected
#and goes back to the pool dearer.
func reject(entry_id: int) -> bool:
	if board == null:
		return false
	var entry: BoardEntry = board.entry(entry_id)
	if not board.reject(entry_id):
		return false
	unseen_postings.erase(entry_id)
	_sync_postings_row()
	if entry != null:
		var face: int = IssuerOpinion.face(entry.issuer_id) if entry.issuer_id >= 0 else 0
		if entry.issuer_id >= 0:
			IssuerOpinion.on_reject(entry.issuer_id)
		if entry.story:
			board.pool.return_rejected(entry, face, CampaignClock.now())
	refresh_views()
	contracts_changed.emit()
	contract_rejected.emit(entry_id)
	return true


#Erases a posting a dispatch could not take; nothing was charged, so nothing comes back.
func discard(entry_id: int) -> bool:
	if board == null or active_contracts.has(entry_id) or queued.has(entry_id):
		return false
	var entry: BoardEntry = board.entry(entry_id)
	if entry == null or entry.is_active() or _is_settled(entry):
		return false
	board.entries.erase(entry)
	refresh_views()
	contracts_changed.emit()
	return true


#A posting that already ran has a record; discard only strikes off one that never started.
func _is_settled(entry: BoardEntry) -> bool:
	return entry.status == BoardEntry.STATUS_SUCCEEDED \
		or entry.status == BoardEntry.STATUS_FAILED or entry.verdict != ""


const LEVEL_MODES: Array[String] = ["Auto", "Defensive", "Offensive", "Utility"]


#Writes a new wage through SalarySystem and returns the opinion the merc now holds.
func set_salary(uid: int, new_salary: int) -> int:
	var merc: MercenaryData = merc_by_uid(uid)
	if merc == null:
		return 0
	var opinion: int = SalarySystem.apply_salary_change(merc, new_salary)
	refresh_views()
	roster_changed.emit()
	return opinion


#Test hook: the level-up preference the Merc Viewer stores per merc; unknown modes are ignored.
func set_level_mode(uid: int, mode: String) -> bool:
	if not merc_extras.has(uid) or not LEVEL_MODES.has(mode):
		return false
	merc_extras[uid]["level_mode"] = mode
	refresh_views()
	roster_changed.emit()
	return true


func set_speed(level: int) -> void:
	if clock != null:
		clock.set_speed(level)


func hold_time(holder: Object) -> void:
	if clock != null:
		clock.hold(holder)


func release_time(holder: Object) -> void:
	if clock != null:
		clock.release(holder)


func is_time_held() -> bool:
	return clock != null and clock.is_held()


func resume_speed() -> int:
	return clock.resume_speed() if clock != null else ClockRunner.Speed.PAUSE


#merc_hurt once per uid the run of entry stamped since the last call, then the stamps clear.
func emit_hurt(entry: BoardEntry) -> void:
	var run: ContractRun = entry.scheduler.run if entry != null and entry.scheduler != null else null
	if run == null or run.hurt_uids.is_empty():
		return
	var uids: PackedInt32Array = run.hurt_uids
	run.hurt_uids = PackedInt32Array()
	for uid: int in uids:
		merc_hurt.emit(entry.id, uid)


#What the merc is doing, how long is left of it and the fraction of its span left (-1 = unknown), for
#the roster list (GuiTypes.MercStatus).
func merc_status(merc: MercenaryData) -> Dictionary:
	if merc == null:
		return _status_row(GuiTypes.MercStatus.AVAILABLE, 0.0, -1.0)
	var now: int = CampaignClock.now()
	if merc.is_dead:
		var gone: ActiveRun = departed_run_of(merc.merc_uid)
		if gone == null:
			return _status_row(GuiTypes.MercStatus.DEAD, 0.0, -1.0)
		return _contract_row(board.entry(gone.entry_id) if board != null else null, now)
	if SalarySystem.is_captive(merc):
		return _status_row(GuiTypes.MercStatus.CAPTURED, 0.0, -1.0)
	var sent: int = away_status(merc.merc_uid)
	if sent >= 0:
		var ends: int = away_until(merc.merc_uid)
		return _status_row(sent, _hours(ends - now) if ends >= 0 else 0.0, -1.0)
	if merc.missing_since >= 0:
		return _status_row(GuiTypes.MercStatus.MISSING, 0.0, _missing_fraction(merc, now))
	var waiting: ActiveRun = _queued_run_of(merc.merc_uid)
	if waiting != null:
		return _status_row(GuiTypes.MercStatus.PREPARING, _hours(waiting.depart_minute - now),
			_span_fraction(waiting.dispatched_minute, waiting.depart_minute, now))
	if merc.on_contract:
		return _contract_row(_entry_of(merc), now)
	if RestSystem.is_resting(merc):
		var kind: int = GuiTypes.MercStatus.RESTING
		if merc.rest_lockout_kind == RestSystem.KIND_FURLOUGH or merc.rest_lockout_kind == RestSystem.KIND_VACATION:
			kind = GuiTypes.MercStatus.VACATION
		return _status_row(kind, _hours(merc.rest_lockout_until - now),
			_span_fraction(merc.rest_lockout_start, merc.rest_lockout_until, now))
	return _status_row(GuiTypes.MercStatus.AVAILABLE, 0.0, -1.0)


func _status_row(status: int, hours_left: float, fraction: float) -> Dictionary:
	return {"status": status, "hours_left": hours_left, "fraction": fraction}


func _contract_row(entry: BoardEntry, now: int) -> Dictionary:
	var due: int = entry.scheduler.next_minute if entry != null and entry.scheduler != null else now
	return _status_row(GuiTypes.MercStatus.CONTRACT, _hours(due - now), _contract_fraction(entry, now))


#The run the merc left on alive and that has not settled, dead members included; null for none.
#Keys on the departure snapshot: a merc who dies while queued never left, so the 6:00 departure does not hide it.
func departed_run_of(uid: int) -> ActiveRun:
	for id: int in active_contracts:
		if queued.has(id) or not (_departure.get(id, {}) as Dictionary).has(uid):
			continue
		return active_contracts[id] as ActiveRun
	return null


#The merc as it was when its unsettled run left (hp, ep, mp and their maxima); empty when it is on no departed run.
func departure_snap(uid: int) -> Dictionary:
	for id: int in active_contracts:
		var rows: Dictionary = _departure.get(id, {})
		if not queued.has(id) and rows.has(uid):
			return rows[uid] as Dictionary
	return {}


#A dead merc on a run that has not settled still reads as on contract; the results screen tells the fate.
func hides_death(merc: MercenaryData) -> bool:
	return merc != null and merc.is_dead and departed_run_of(merc.merc_uid) != null


#The share of start..end still ahead of now, 0..1; -1 when the span is unknown or empty.
func _span_fraction(start: int, end: int, now: int) -> float:
	if start < 0 or end <= start:
		return -1.0
	return clampf(float(end - now) / float(end - start), 0.0, 1.0)


#The contract span runs from departure (else dispatch) to the run's return minute, as the payday reads it.
func _contract_fraction(entry: BoardEntry, now: int) -> float:
	if entry == null:
		return -1.0
	var run: ActiveRun = active_contracts.get(entry.id) as ActiveRun
	if run == null or run.hours <= 0.0:
		return -1.0
	var start: int = run.depart_minute if run.depart_minute >= 0 else run.dispatched_minute
	return _span_fraction(start, run.return_minute(), now)


#Missing runs out over as long again as the merc served before going missing, at least a day.
func _missing_fraction(merc: MercenaryData, now: int) -> float:
	if merc.hired_minute < 0:
		return -1.0
	var tenure: int = maxi(merc.missing_since - merc.hired_minute, CampaignClock.MINUTES_PER_DAY)
	return clampf(1.0 - float(now - merc.missing_since) / float(tenure), 0.0, 1.0)


#Everyone who cannot be sent anywhere right now.
func busy_uids() -> Array[int]:
	var out: Array[int] = []
	for merc: MercenaryData in mercs:
		if merc == null:
			continue
		if merc.on_contract or merc.missing_since >= 0 or not RestSystem.is_deployable(merc):
			out.append(merc.merc_uid)
	for uid: int in _away:
		if not out.has(uid):
			out.append(uid)
	for id: int in queued:
		var run: ActiveRun = queued[id] as ActiveRun
		if run == null:
			continue
		for uid: int in run.uids():
			if not out.has(uid):
				out.append(uid)
	return out


#Sends one merc away from the guild: a status from LOAN to ODD_JOB and the minute they come back
#(-1 = no end). Any other status is refused and the registry is left alone.
func set_away(uid: int, status: int, until_minute: int = -1) -> bool:
	if status < AWAY_FIRST_STATUS or status > AWAY_LAST_STATUS:
		return false
	_away[uid] = {"status": status, "until": until_minute}
	RestSystem.idle_break(merc_by_uid(uid))
	refresh_views()
	roster_changed.emit()
	away_changed.emit(uid)
	return true


func clear_away(uid: int) -> void:
	if not _away.has(uid):
		return
	_away.erase(uid)
	RestSystem.idle_restart(merc_by_uid(uid), CampaignClock.now())
	refresh_views()
	roster_changed.emit()
	away_changed.emit(uid)


#The away status of one merc, or -1 when the guild has them.
func away_status(uid: int) -> int:
	if not _away.has(uid):
		return -1
	return int((_away[uid] as Dictionary)["status"])


func is_away(uid: int) -> bool:
	return _away.has(uid)


#The minute an away merc comes back; -1 when the row has no end and when there is no row.
func away_until(uid: int) -> int:
	if not _away.has(uid):
		return -1
	return int((_away[uid] as Dictionary)["until"])


#Takes one merc out of the guild for good and files what they were in the removed queue. Returns
#the record, or null when no merc holds the uid. A status of -1 reads the merc's own payroll
#status. Everything keyed on the uid leaves with them; the run history stays.
func remove_merc(uid: int, reason: String, status: int = -1) -> RemovedMercRecord:
	var merc: MercenaryData = merc_by_uid(uid)
	if merc == null:
		return null
	var left_status: int = status
	if left_status < 0:
		left_status = int(merc_status(merc)["status"])
	var record: RemovedMercRecord = RemovedMercRecord.make(merc, reason, left_status,
		CampaignClock.now())
	mercs.erase(merc)
	GuildRoster.mercs.erase(merc)
	BeauSystem.roster.erase(merc)
	merc_extras.erase(uid)
	pip_modes.erase(uid)
	_away.erase(uid)
	for entry_id: int in _departure:
		(_departure[entry_id] as Dictionary).erase(uid)
	removed.append(record)
	refresh_views()
	roster_changed.emit()
	return record


#The mercs who switched sides on a contract, kept so a later system can bring them back.
func defectors() -> Array[RemovedMercRecord]:
	var out: Array[RemovedMercRecord] = []
	for record: RemovedMercRecord in removed:
		if record != null and record.reason == REMOVED_DEFECTED:
			out.append(record)
	return out


#Test hook: the record of one removed merc, or null when the guild never lost that uid.
func removed_by_uid(uid: int) -> RemovedMercRecord:
	for record: RemovedMercRecord in removed:
		if record != null and record.uid == uid:
			return record
	return null


#Test hook.
func removed_count() -> int:
	return removed.size()


#The mercs a payroll run pays for: a fired merc is off the books and everyone else is on them.
func payroll_mercs() -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	for merc: MercenaryData in mercs:
		if merc == null or away_status(merc.merc_uid) == GuiTypes.MercStatus.FIRED:
			continue
		out.append(merc)
	return out


func merc_by_uid(uid: int) -> MercenaryData:
	for merc: MercenaryData in mercs:
		if merc != null and merc.merc_uid == uid:
			return merc
	return null


#The roster view of a merc, or null when no roster view carries that uid.
func view_by_uid(uid: int) -> MercView:
	return MercView.by_uid(roster, uid)


#The uid of every merc on the roster, in roster order.
func roster_uids() -> Array[int]:
	var out: Array[int] = []
	for view: MercView in roster:
		if view != null:
			out.append(view.uid)
	return out


#Rebuilds the two view lists the screens read; the dead and the captive are hidden, except a death the
#results screen has not told yet.
func refresh_views() -> void:
	_rebuild_views()
	views_refreshed.emit()


func _rebuild_views() -> void:
	var now: int = CampaignClock.now()
	roster.clear()
	captives.clear()
	for merc: MercenaryData in mercs:
		if merc == null or (merc.is_dead and not hides_death(merc)):
			continue
		var view: MercView = view_for_merc(merc)
		if SalarySystem.is_captive(merc):
			captives.append(view)
		else:
			roster.append(view)
	contracts.clear()
	if board != null:
		for entry: BoardEntry in board.entries:
			if _is_listed(entry, now):
				contracts.append(ContractView.from_entry(entry, now))


#A fresh view of one merc with its status, as the roster builds it; null for no merc.
func view_for_merc(merc: MercenaryData) -> MercView:
	if merc == null:
		return null
	var state: Dictionary = merc_status(merc)
	var view: MercView = MercView.from_merc(merc, int(state["status"]), float(state["hours_left"]),
		employment_months(merc), _extras_for(merc))
	view.status_fraction_left = float(state["fraction"])
	return view


#Open and active postings always list; a closed one lists until its month ends.
#A closed entry with no close stamp drops out at once.
func _is_listed(entry: BoardEntry, now: int) -> bool:
	if entry == null:
		return false
	if LISTED_STATUSES.has(entry.status):
		return true
	if not CLOSED_STATUSES.has(entry.status):
		return false
	if is_unclaimed(entry.id):
		return true
	if entry.closed_minute < 0:
		return false
	return not _month_turned(TrynnCalendar.date_of(entry.closed_minute), now)


#True when the minute falls outside the calendar month the date dictionary names.
func _month_turned(start: Dictionary, now: int) -> bool:
	var at: Dictionary = TrynnCalendar.date_of(now)
	return int(at["year"]) != int(start["year"]) or int(at["month"]) != int(start["month"])


func month_expenses() -> int:
	return SalarySystem.month_expenses(payroll_mercs())


#The next minute payroll fires, for a screen that counts down to payday.
func next_payday_minute() -> int:
	return _next_salary_minute(CampaignClock.now())


func employment_months(merc: MercenaryData) -> int:
	if merc == null or merc.hired_minute < 0:
		return 0
	return TrynnCalendar.months_between(merc.hired_minute, CampaignClock.now())


#The run's dispatch roles, merc_uid to role; empty slots and blank roles are left out.
func run_roles(run: ActiveRun) -> Dictionary:
	var out: Dictionary = {}
	for member: TeamMember in run.team:
		if member == null or member.merc_uid == 0 or member.role == "":
			continue
		out[member.merc_uid] = member.role
	return out


#Each required role needs as many holders as the posting lists it; the Leader never counts.
func _required_roles_met(entry: BoardEntry, run: ActiveRun) -> bool:
	if entry.contract == null or entry.contract.required_roles.is_empty():
		return true
	var held: Dictionary = {}
	for role_name: Variant in run_roles(run).values():
		if String(role_name) != ContractResultData.ROLE_LEADER:
			held[role_name] = int(held.get(role_name, 0)) + 1
	for role_name: String in entry.contract.required_roles:
		if int(held.get(role_name, 0)) < entry.contract.required_roles.count(role_name):
			return false
	return true


#True when the contract's start location holds an active teleport permit; false for no contract or an unknown place.
func tele_permit_for(entry: BoardEntry) -> bool:
	if entry == null or entry.contract == null:
		return false
	var index: int = LegalManager.loc_id_of(entry.contract.location_a)
	if index < 0:
		index = LegalManager.loc_id_of(GenLocation.country_of(entry.contract.location_a))
	if index < 0:
		return false
	return LegalManager.permit_state(index, LegalManager.PERMIT_TELE) == LegalManager.STATE_ACTIVE


#Charges a run's fare, or hands it back, with its mode and distance stamped on the ledger row. saving is what the
#team's price modifiers took off the fare; the charge row names it.
func _travel_money(run: ActiveRun, km: int, back: bool, saving: int = 0) -> void:
	logged_mode = run.travel_mode
	logged_km = km
	if back:
		refund(run.travel_cost, REASON_TRAVEL_REFUND, _travel_label(run))
	else:
		_spend(run.travel_cost, REASON_TRAVEL, _travel_label(run, saving))
	logged_mode = ""
	logged_km = 0


#The ledger text of one travel charge: the mode and how many left on it, and the notes the price modifiers saved.
func _travel_label(run: ActiveRun, saving: int = 0) -> String:
	if run == null:
		return ""
	var mode: Dictionary = GuiTypes.travel_mode(run.travel_mode)
	var label: String = LABEL_TRAVEL % [String(mode.get("label", run.travel_mode)), run.uids().size()]
	return label if saving == 0 else label + LABEL_FARE_CHANGE % -saving


#The next salary minute strictly after this one: the 2nd of the month at SALARY_HOUR.
func _next_salary_minute(now: int) -> int:
	var date: Dictionary = TrynnCalendar.date_of(now)
	var at: int = TrynnCalendar.first_weekday_minute(int(date["year"]), int(date["month"]), SALARY_HOUR)
	if at > now:
		return at
	var next: Dictionary = TrynnCalendar.date_of(TrynnCalendar.next_month_start(now))
	return TrynnCalendar.first_weekday_minute(int(next["year"]), int(next["month"]), SALARY_HOUR)


#The daily vacation wish roll: the next WISH_HOUR strictly after this minute.
func _next_wish_minute(now: int) -> int:
	return ContractScheduler.next_hour_after(now, WISH_HOUR)


#The earlier of two due minutes, ignoring anything past the target or already behind.
func _earliest(best: int, candidate: int, target: int) -> int:
	if candidate < 0 or candidate > target:
		return best
	if best < 0 or candidate < best:
		return candidate
	return best


func _active_entries() -> Array[BoardEntry]:
	var out: Array[BoardEntry] = []
	if board == null:
		return out
	for entry: BoardEntry in board.active_entries():
		if entry.scheduler != null:
			out.append(entry)
	return out


func _entry_of(merc: MercenaryData) -> BoardEntry:
	for entry: BoardEntry in _active_entries():
		if entry.scheduler.run != null and entry.scheduler.run.team.has(merc):
			return entry
	return null


#The log sink an entry hands its scheduler; the queued departure reuses it.
func line_sink(entry: BoardEntry) -> Callable:
	return func(line: String) -> void:
		entry.log_lines.append(line)


#A dispatch made at night: the crew and the travel money are committed now, the team leaves at 6:00.
func _queue_dispatch(entry: BoardEntry, run: ActiveRun, now: int, saving: int = 0) -> bool:
	if not Reachability.can_reach(entry, run.travel_mode, now):
		return false
	run.dispatched_minute = now
	run.entry_id = entry.id
	run.depart_minute = ContractScheduler.next_wake_minute(now)
	entry.log_lines.clear()
	entry.log_lines.append(_queued_line(now, run.depart_minute))
	entry.verdict = ""
	set_entry_status(entry, BoardEntry.STATUS_ACTIVE)
	_travel_money(run, entry.distance_km, false, saving)
	active_contracts[entry.id] = run
	_take_airship(run)
	queued[entry.id] = run
	unseen_postings.erase(entry.id)
	_sync_postings_row()
	refresh_views()
	contracts_changed.emit()
	roster_changed.emit()
	dispatched.emit(run)
	return true


#The one line a queued posting carries, in the CampaignClock.line style, timed to the departure.
func _queued_line(now: int, depart: int) -> String:
	return "CLOCK: %s %s -> %s" % [QUEUED_TAG, CampaignClock.delta_text(depart - now),
		CampaignClock.stamp(depart)]


#The soonest queued departure strictly after this minute; -1 when nothing is waiting.
func _next_depart_minute(now: int) -> int:
	var soonest: int = -1
	for id: int in queued:
		var run: ActiveRun = queued[id] as ActiveRun
		if run == null or run.depart_minute <= now:
			continue
		if soonest < 0 or run.depart_minute < soonest:
			soonest = run.depart_minute
	return soonest


#The soonest minute after now that an unwarned bounded posting enters its last day; -1 when none is waiting.
func _next_warning_minute(now: int) -> int:
	if board == null:
		return -1
	var soonest: int = -1
	for entry: BoardEntry in board.entries:
		if not entry.is_open() or entry.reach_warned or entry.deadline_minute <= 0:
			continue
		var at: int = Reachability.warning_minute(entry.expires_minute)
		if at > now and (soonest < 0 or at < soonest):
			soonest = at
	return soonest


#Sweeps reach, then closes every posting whose time ran out with an expired notice; true when the board changed.
func _expire_postings(now: int) -> bool:
	if board == null:
		return false
	var moved: bool = _sweep_reach(now)
	var gone: Array[BoardEntry] = board.expire_due(now)
	for entry: BoardEntry in gone:
		NotificationCenter.push(NotificationData.TYPE_EXPIRED, entry.id, _posting_snap(entry),
			NotificationData.Urgency.INFORMATIONAL, POSTING_NOTICE_KIND)
	_prune_unseen()
	return moved or not gone.is_empty()


#Pulls each bounded open posting in to the last minute its best affordable mode makes the deadline, or to now
#when no mode does, and warns once inside the last day; true when an expiry moved.
func _sweep_reach(now: int) -> bool:
	var moved: bool = false
	for entry: BoardEntry in board.entries:
		if not entry.is_open() or entry.deadline_minute <= 0:
			continue
		var best: String = Reachability.best_mode(entry, now, bank_notes, tele_permit_for(entry),
			maxi(1, entry.merc_min))
		entry.best_mode = best
		var expires: int = now
		if best != "":
			var modes: Array[String] = [best]
			expires = mini(entry.expires_minute, Reachability.auto_reject_minute(entry, modes, now))
		if expires != entry.expires_minute:
			entry.expires_minute = expires
			moved = true
		if entry.reach_warned or entry.expires_minute <= now:
			continue
		if entry.expires_minute - now <= Reachability.WARNING_MINUTES:
			entry.reach_warned = true
			NotificationCenter.push(NotificationData.TYPE_EXPIRY_WARNING, entry.id, _posting_snap(entry),
				NotificationData.Urgency.IMPORTANT, POSTING_NOTICE_KIND)
	return moved


#The bell snap of a posting: the name, difficulty and reward keys a result notice carries.
func _posting_snap(entry: BoardEntry) -> Dictionary:
	var snap: Dictionary = {"name": entry_name(entry), "difficulty": 0.0, "reward": 0}
	if entry.contract != null:
		snap["difficulty"] = entry.contract.difficulty
		snap["reward"] = entry.contract.reward_notes
	return snap


#6:00: every queued team still standing leaves; one with nobody left has its dispatch called off.
func _depart_queued(due: int) -> void:
	var ids: Array[int] = []
	for id: int in queued:
		var run: ActiveRun = queued[id] as ActiveRun
		if run != null and run.depart_minute == due:
			ids.append(id)
	ids.sort()
	for id: int in ids:
		var run: ActiveRun = queued[id] as ActiveRun
		var entry: BoardEntry = board.entry(id) if board != null else null
		if entry == null:
			BenefitsManager.book.release_held(run.uids(), due)
			_return_airship(run)
			queued.erase(id)
			active_contracts.erase(id)
			continue
		var team: Array[MercenaryData] = []
		for uid: int in run.uids():
			var merc: MercenaryData = merc_by_uid(uid)
			if merc != null and not merc.is_dead:
				team.append(merc)
		if team.is_empty():
			_call_off_queued(id, entry, run, due)
			continue
		var held: String = entry.log_lines[0] if not entry.log_lines.is_empty() else ""
		entry.status = BoardEntry.STATUS_DRAFT
		run.foot_exempt = bool(PartyPace.exempt(team)["exempt"])
		_settle_trip(entry, run)
		var scheduler: ContractScheduler = board.activate(id, team,
			Reachability.entry_minutes(entry, run.travel_mode, run.foot_exempt), due, line_sink(entry), run.leader_uid(),
			run.travel_mode, run_roles(run), run.odds, run.model,
			Reachability.entry_back_minutes(entry, run.travel_mode, run.foot_exempt), run.return_mode)
		if scheduler == null:
			_call_off_queued(id, entry, run, due)
			continue
		_stamp_legs(run, entry, scheduler)
		_push_odds_drop(entry, scheduler.run)
		if held != "":
			entry.log_lines.insert(0, held)
		_snap_departure(id, team)
		queued.erase(id)


#The run keeps the scheduler's leg minutes and the posting's work hours, so its return minute matches the field. The
#scheduler keeps the map trip inputs its night halt lists are built from.
func _stamp_legs(run: ActiveRun, entry: BoardEntry, scheduler: ContractScheduler) -> void:
	run.out_minutes = scheduler.travel_out_minutes
	run.back_minutes = scheduler.travel_back_minutes
	run.work_minutes = entry.completion_hours * CampaignClock.MINUTES_PER_HOUR
	scheduler.trip_in = trip_in_of(run, board)


#Packable inputs of the map trip of a run with its entry id and depart minute set: its map party link fields and the
#depart minute; empty when the map does not place the trip. start_img records the trip start of the mode out at
#dispatch (LocationPoint.trip_start) and home_img that of the return mode, where the leg home ends; both halt lists are
#built from them. A side without legs carries its route measure (MapMercVehicles.measured_routes).
static func trip_in_of(run: ActiveRun, on_board: ContractBoard) -> Dictionary:
	if run == null or on_board == null or run.depart_minute < 0:
		return {}
	var links: Array[Dictionary] = MapPartyLinks.new().sync([run], on_board)
	if links.is_empty() or not bool(links[0].get("placed", false)):
		return {}
	var link: Dictionary = links[0]
	var trip_in: Dictionary = {"depart": run.depart_minute, "start_img": link["start_img"], "home_img": link["home_img"],
		"target_img": link["target_img"],
		"travel_mode": String(link["mode"]), "return_mode": String(link["return_mode"]), "placed": true,
		"foot_exempt": bool(link["foot_exempt"]), "out_legs": (link["out_legs"] as Array).duplicate(true),
		"back_legs": (link["back_legs"] as Array).duplicate(true), "travel_min": int(link["travel_min"]),
		"back_min": int(link["back_min"])}
	trip_in.merge(MapMercVehicles.measured_routes(link))
	return trip_in


#Replaces the estimated minutes of the run's chained modes with the searched chain and keeps its legs on the run.
#A mode stored as -1 is not searched; the side home takes the legs of the return mode's chain, none when it has none.
func _settle_trip(entry: BoardEntry, run: ActiveRun) -> void:
	var trip: Dictionary = _settled(entry, run.travel_mode, run.foot_exempt)
	var home: Dictionary = trip
	if run.return_mode != run.travel_mode:
		home = _settled(entry, run.return_mode, run.foot_exempt)
	run.out_legs = _chain_legs(trip.get("out", {}))
	run.back_legs = _chain_legs(home.get("back", {}))


#A refused dispatch puts back the posting's stored minutes and the run's legs from before the settle.
func _unsettle(entry: BoardEntry, run: ActiveRun, held: Dictionary) -> bool:
	entry.mode_minutes = held["minutes"]
	run.out_legs.assign(held["out"])
	run.back_legs.assign(held["back"])
	return false


func _settled(entry: BoardEntry, mode_key: String, exempt: bool) -> Dictionary:
	if not TripPlanner.has_mode(mode_key) or Reachability.entry_minutes(entry, mode_key, exempt) < 0:
		return {}
	return GenPosting.settle_trip(entry, mode_key, exempt)


func _chain_legs(result: Dictionary) -> Array[Dictionary]:
	var legs: Array[Dictionary] = _no_legs()
	if bool(result.get("ok", false)):
		legs.assign(result.get("legs", []))
	return legs


func _no_legs() -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	return legs


#Calls a queued dispatch off: the money comes back and the posting reopens; due -1 logs no called-off line.
func _call_off_queued(entry_id: int, entry: BoardEntry, run: ActiveRun, due: int) -> void:
	if run != null:
		_travel_money(run, entry.distance_km if entry != null else 0, true)
		BenefitsManager.book.release_held(run.uids(), CampaignClock.now() if due < 0 else due)
	if entry != null:
		set_entry_status(entry, BoardEntry.STATUS_DRAFT)
		entry.log_lines.clear()
		if due >= 0:
			entry.log_lines.append("%s CALLED OFF: nobody left to send" % CampaignClock.stamp(due))
	_return_airship(run)
	queued.erase(entry_id)
	active_contracts.erase(entry_id)
	_expire_postings(CampaignClock.now())


#The queue entry and its contract always carry the same status.
func set_entry_status(entry: BoardEntry, status: String) -> void:
	entry.status = status
	if entry.contract != null:
		entry.contract.status = status


#True while the merc waits in a queued dispatch that has not departed.
func is_queued(uid: int) -> bool:
	return _queued_run_of(uid) != null


#The queued run a merc is waiting on; null when they are not in one.
func _queued_run_of(uid: int) -> ActiveRun:
	for id: int in queued:
		var run: ActiveRun = queued[id] as ActiveRun
		if run != null and run.uids().has(uid):
			return run
	return null


#One month's wages leave the bank; a captive's share is recorded by SalarySystem, never paid.
func _debit_salaries() -> void:
	var result: Dictionary = SalarySystem.monthly_debit(payroll_mercs(), CampaignClock.stamp())
	_spend(int(result["total"]), REASON_PAYROLL, LABEL_PAYROLL)


#Closes a finished run: the board decides the posting's fate; a success banks the reward, then pays the merc bonus.
func _settle(entry: BoardEntry) -> void:
	var run: ContractRun = entry.scheduler.run
	var sent: ActiveRun = active_contracts.get(entry.id) as ActiveRun
	board.settle(entry, CampaignClock.now())
	if run != null:
		var type_name: String = entry.contract_type()
		_day_contracts[type_name] = int(_day_contracts.get(type_name, 0)) + 1
		if run.verdict == BoardEntry.STATUS_SUCCEEDED:
			bank_notes += run.reward_paid
			money_changed.emit(bank_notes)
			money_moved.emit(run.reward_paid, REASON_CONTRACT)
			money_logged.emit(run.reward_paid, REASON_CONTRACT, LABEL_REWARD % entry_name(entry))
		_record_standing(entry, run.verdict, CampaignClock.now(), run)
		_record_result(entry, run, sent, BenefitsManager.per_contract)
		_fail_stress(result_of(entry.id))
		_spend(result_of(entry.id).bonus(), REASON_BONUS, LABEL_BONUS % entry_name(entry))
		_accrue_bonus_owed(result_of(entry.id))
	_return_airship(sent)
	active_contracts.erase(entry.id)
	_departure.erase(entry.id)
	if run != null:
		_remove_defectors(result_of(entry.id))
		_roll_returned(result_of(entry.id))


#Each ALIVE member of a failed contract takes the failed-contract stress.
func _fail_stress(result: ContractResultData) -> void:
	if result == null or not result.failed:
		return
	for member: ResultMemberData in result.living():
		var merc: MercenaryData = merc_by_uid(member.uid)
		if merc != null:
			VacationDesire.on_failed_contract(merc)


#The returned team rolls its vacation wishes at once; an empty team would roll the whole guild, so it is skipped.
func _roll_returned(result: ContractResultData) -> void:
	if result == null:
		return
	var team: Array[MercenaryData] = []
	for member: ResultMemberData in result.living():
		if merc_by_uid(member.uid) != null:
			team.append(merc_by_uid(member.uid))
	if not team.is_empty():
		BenefitsManager.book.roll_wishes(CampaignClock.now(), team)


#A settled verdict feeds the guild record, the run's mishap tally and the issuer's opinion, judged on the bank after
#the reward lands.
func _record_standing(entry: BoardEntry, verdict: String, now: int, run: ContractRun = null) -> void:
	var won: bool = verdict == BoardEntry.STATUS_SUCCEEDED
	if not won and verdict != BoardEntry.STATUS_FAILED:
		return
	GuildRecord.guild.record(won, now)
	if run != null:
		run.emit(MishapTally.settle(run.mishap_fired, won, run.team))
	if entry.issuer_id < 0:
		return
	if won:
		IssuerOpinion.on_success(entry.issuer_id, now, is_in_red())
	else:
		IssuerOpinion.on_fail(entry.issuer_id, now)


#A defector leaves the roster once the result rows exist; their record joins the defector pool.
func _remove_defectors(result: ContractResultData) -> void:
	if result == null:
		return
	for member: ResultMemberData in result.members:
		if member != null and member.forfeits() and merc_by_uid(member.uid) != null:
			remove_merc(member.uid, REMOVED_DEFECTED, GuiTypes.MercStatus.FIRED)


#An away member's bonus share is held on the merc under the contract's name; the pool was debited at settlement,
#so it adds no ledger row.
func _accrue_bonus_owed(result: ContractResultData) -> void:
	for member: ResultMemberData in result.members:
		if member == null or member.owed <= 0:
			continue
		ReturnPay.owe(merc_by_uid(member.uid), result.name, ReturnPay.KIND_BONUS, member.owed)


func _spend(amount: int, reason: String = "", label: String = "") -> void:
	if amount == 0:
		return
	bank_notes -= amount
	_day_expenses += amount
	money_changed.emit(bank_notes)
	money_moved.emit(-amount, reason)
	money_logged.emit(-amount, reason, label)


#Notes back in the bank: the travel debit of a dispatch that never left comes off the day's
#expenses, while income (a loan, a share sale, a dividend) only raises the bank.
func refund(amount: int, reason: String = "", label: String = "") -> void:
	if amount == 0:
		return
	bank_notes += amount
	if not INCOME_REASONS.has(reason):
		_day_expenses -= amount
	money_changed.emit(bank_notes)
	money_moved.emit(amount, reason)
	money_logged.emit(amount, reason, label)


func _extras_for(merc: MercenaryData) -> Dictionary:
	if not merc_extras.has(merc.merc_uid):
		merc_extras[merc.merc_uid] = DEFAULT_EXTRAS.duplicate(true)
	return merc_extras[merc.merc_uid]


func _hours(minutes: int) -> float:
	return maxf(0.0, float(minutes) / float(CampaignClock.MINUTES_PER_HOUR))


#One day of per-merc samples; the dead drop out of the record once the results screen tells the death.
func _merc_metrics(_day_index: int) -> Dictionary:
	var row: Dictionary = {}
	for merc: MercenaryData in mercs:
		if merc == null or (merc.is_dead and not hides_death(merc)):
			continue
		var prefix: String = "%d/" % merc.merc_uid
		row[prefix + "salary"] = float(merc.monthly_salary)
		row[prefix + "level"] = float(ExperienceSystem.current_level(merc))
		row[prefix + "op"] = float(merc.guild_opinion)
		var status: int = int(merc_status(merc)["status"])
		row[prefix + "vac"] = 1.0 if status == GuiTypes.MercStatus.VACATION else 0.0
	return row


#One day of contract samples: what settled today, per type and in total.
func _contract_metrics(_day_index: int) -> Dictionary:
	var row: Dictionary = {}
	var total: float = 0.0
	for type_name: String in _day_contracts:
		var count: float = float(_day_contracts[type_name])
		row[type_name + "/count"] = count
		total += count
	row["count"] = total
	return row


#One day of guild samples. This source is recorded last, so the day counters reset here.
func _guild_metrics(_day_index: int) -> Dictionary:
	var living: int = 0
	var dead: int = 0
	for merc: MercenaryData in mercs:
		if merc == null:
			continue
		if merc.is_dead and not hides_death(merc):
			dead += 1
		else:
			living += 1
	var row: Dictionary = {
		"bank": float(bank_notes),
		"exp": float(_day_expenses),
		"count": float(living),
		"dead": float(maxi(0, dead - _dead_counted)),
		#The live portfolio metric does not read the StockMarket holdings, so it stays flat at 0.
		"port": 0.0,
	}
	_dead_counted = dead
	_day_expenses = 0
	_day_contracts.clear()
	return row


#The Plans screen the locks and the upsells jump to; target names the page and the row to open on.
func go_to_plans(target: Dictionary) -> void:
	go_to_plans_requested.emit(target)


#Opens Finance on its Hiring tab, filtered to the applicants one campaign brought in.
func open_hiring(campaign_id: int) -> void:
	hire_filter = {"from": [campaign_id]}
	open_hiring_requested.emit(campaign_id)


#Hands the stored filter over once; the next caller gets nothing.
func take_hire_filter() -> Dictionary:
	var filter: Dictionary = hire_filter
	hire_filter = {}
	return filter


#Opens the Contracts window filtered to the postings one Guild Ads campaign brought in.
func open_contracts(campaign_id: int) -> void:
	contract_filter = {"campaign": campaign_id}
	open_contracts_requested.emit(campaign_id)


#Opens the calendar on that day index (a View in Calendar link).
func open_calendar(on_day: int) -> void:
	open_calendar_requested.emit(on_day)


#Hands the stored contract filter over once; the next caller gets nothing.
func take_contract_filter() -> Dictionary:
	var filter: Dictionary = contract_filter
	contract_filter = {}
	return filter


#A locked row sent the player to the Plans page: the result goes back to unclaimed so the window
#can replay it, and its id waits here for the one reopen.
func hold_result_return(entry_id: int) -> void:
	result_return_id = -1
	if entry_id < 0 or not results.has(entry_id):
		return
	result_return_id = entry_id
	if seen_results.erase(entry_id):
		contracts_changed.emit()


#Hands the held result over once; the next caller gets -1.
func take_result_return() -> int:
	var entry_id: int = result_return_id
	result_return_id = -1
	return entry_id


#Every posting one Guild Ads campaign brought in, in board order, closed and past-month ones included.
func campaign_contracts(campaign_id: int) -> Array[ContractView]:
	var out: Array[ContractView] = []
	if board == null or campaign_id <= 0:
		return out
	var now: int = CampaignClock.now()
	for entry: BoardEntry in board.entries:
		if entry != null and entry.campaign_id == campaign_id:
			out.append(ContractView.from_entry(entry, now))
	return out


#Floor postings, up to FLOOR_TRIES, until one merc can take an open posting on foot; true when one was posted.
func post_floor() -> bool:
	if board == null or solo_open():
		return false
	var before: int = board.entries.size()
	_post_draft()
	var posted: bool = board.entries.size() > before
	for i: int in FLOOR_TRIES:
		if solo_open() or DailyContractRound.opening_fallback(board, CampaignClock.now(), _round_rng) <= 0:
			break
		posted = true
		refresh_views()
	if posted:
		contracts_changed.emit()
	return posted and solo_open()


#Generates the floor posting post_floor will need, up to FLOOR_TRIES drafts until one merc can take one on foot, and
#holds that one off the board with the basis it was made for. The context and each try take a frame of their own and
#no try stays in the pool across a frame. Gives up when live turns false, the board is replaced or a later draft starts.
func draft_floor(live: Callable = Callable()) -> void:
	_floor_draft = {}
	_draft_serial += 1
	var serial: int = _draft_serial
	var at: ContractBoard = board
	await get_tree().process_frame
	if not _drafting(serial, at, live):
		return
	var now: int = CampaignClock.now()
	var ctx: Dictionary = DailyContractRound.context(board, now)
	var basis: Array = _floor_basis()
	var tried: Array[BoardEntry] = []
	for i: int in FLOOR_TRIES:
		await get_tree().process_frame
		if not _drafting(serial, at, live):
			return
		var entry: BoardEntry = _draft_try(ctx, now, tried)
		if entry == null:
			return
		if is_solo(ContractView.from_entry(entry, now)):
			_floor_draft = {"entry": entry, "basis": basis}
			return
		tried.append(entry)


#Settles guide_first_id on the open solo posting a free merc has the best odds on. Under good it drafts floor postings
#at the generator's lowest difficulty, GUIDE_TRIES at the rolled level and GUIDE_TRIES more at level 1, then one at
#level 1 from each solo row in turn, and posts the first one a free merc alone reaches good on. A draw no free merc
#alone reaches good on is dropped before its route is measured, so only the posted draw is routed. The draws run on a
#copy of the round's stream, stepped once a try since add_fallback reads it without moving it, so the round's own draws
#stay as they were.
func settle_guide_first(good: int, live: Callable = Callable()) -> void:
	guide_first_id = -1
	guide_routed = 0
	_draft_serial += 1
	var serial: int = _draft_serial
	var at: ContractBoard = board
	var best: int = -1
	for view: ContractView in contracts.duplicate():
		if view.status != GuiTypes.ContractStatus.AVAILABLE or not is_solo(view):
			continue
		await get_tree().process_frame
		if not _drafting(serial, at, live):
			return
		var odds: int = best_solo_odds(view)
		if odds > best:
			best = odds
			guide_first_id = view.entry_id
	if best >= good:
		return
	var now: int = CampaignClock.now()
	var ctx: Dictionary = DailyContractRound.context(board, now)
	ctx["difficulty"] = GenConstants.DIFF_MIN
	ctx["keep"] = solo_beats.bind(good - 1)
	var tried: Array[BoardEntry] = []
	var draws := RandomNumberGenerator.new()
	draws.seed = _round_rng.state
	var sweep: Array[Dictionary] = _solo_rows(ctx["rows_by_type"])
	for i: int in GUIDE_TRIES * 2 + sweep.size():
		if i == GUIDE_TRIES:
			ctx["level"] = 1
		if i >= GUIDE_TRIES * 2:
			ctx["rows_by_type"] = sweep[i - GUIDE_TRIES * 2]
		await get_tree().process_frame
		if not _drafting(serial, at, live):
			return
		draws.randi()
		var entry: BoardEntry = _draft_try(ctx, now, tried, draws)
		if entry == null:
			continue
		guide_routed += 1
		tried.append(entry)
		var view: ContractView = ContractView.from_entry(entry, now)
		if not is_solo(view):
			continue
		await get_tree().process_frame
		if not _drafting(serial, at, live):
			return
		if best_solo_odds(view) < good:
			continue
		await get_tree().process_frame
		if _drafting(serial, at, live) and _post_entry(entry):
			guide_first_id = entry.id
			contracts_changed.emit()
		return


#Each row one merc may take, as a rows_by_type holding that row alone, in type then row order.
static func _solo_rows(rows_by_type: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var types: Array = rows_by_type.keys()
	types.sort()
	for type_name: String in types:
		for row: ContractData in rows_by_type[type_name]:
			if ContractBoard.merc_min_for(row) <= 1:
				var one: Array[ContractData] = [row]
				out.append({type_name: one})
	return out


#True when one merc may take contract and a free merc alone has better odds on it than above.
func solo_beats(contract: ContractData, above: int) -> bool:
	return ContractBoard.merc_min_for(contract) <= 1 and best_lead_odds(OddsEstimator.prepare(contract, mercs)) > above


#The best odds a free merc has alone on the posting, as the dispatch window prices it; -1 with no free merc.
func best_solo_odds(view: ContractView) -> int:
	return best_lead_odds(DispatchPricing.prepared_model(view))


#The best odds a free merc has alone in the lead slot on model; -1 with no free merc.
func best_lead_odds(model: OddsModel) -> int:
	var best: int = -1
	for merc: MercenaryData in mercs:
		if int(merc_status(merc)["status"]) == GuiTypes.MercStatus.AVAILABLE:
			best = maxi(best, DispatchPricing.lead_odds(model, merc.merc_uid))
	return best


#The floor posting draft_floor holds off the board, or null.
func floor_draft() -> BoardEntry:
	return _floor_draft.get("entry") as BoardEntry


func _drafting(serial: int, at: ContractBoard, live: Callable) -> bool:
	return serial == _draft_serial and board != null and board == at and (not live.is_valid() or bool(live.call()))


#One floor try with the earlier tries pooled beside it, so it draws another issuer; all of them leave the pool again.
func _draft_try(ctx: Dictionary, now: int, tried: Array[BoardEntry], rng: RandomNumberGenerator = null) -> BoardEntry:
	for entry: BoardEntry in tried:
		board.pool.add(entry, now)
	var pooled: int = board.pool.entries.size()
	var made: bool = (DailyContractRound.add_fallback(ctx, board, now, rng if rng != null else _round_rng)
		and board.pool.entries.size() > pooled)
	var out: BoardEntry = board.pool.entries.back() if made else null
	for entry: BoardEntry in tried:
		board.pool.remove(entry)
	if out != null:
		board.pool.remove(out)
	return out


#What a floor draft is made for: the hall point and the sorted ids of the living mercs.
func _floor_basis() -> Array:
	var ids: Array[int] = []
	for merc: MercenaryData in mercs:
		if int(merc_status(merc)["status"]) != GuiTypes.MercStatus.DEAD:
			ids.append(merc.merc_uid)
	ids.sort()
	return [LocationPoint.home().img_px, ids]


#Posts the floor draft the way the opening floor posts: back into the pool, then the round's room, busy issuer and
#deadline rules. False when there is none, the hall or the living mercs changed since the draft, or it did not reach
#the board; then it leaves the pool again.
func _post_draft() -> bool:
	var entry: BoardEntry = _floor_draft.get("entry") as BoardEntry
	var fits: bool = entry != null and _floor_draft.get("basis") == _floor_basis()
	_floor_draft = {}
	return fits and _post_entry(entry)


#Puts entry back into the pool and runs the round's room, busy issuer and deadline rules on it; false when it did
#not reach the board, and then it leaves the pool again.
func _post_entry(entry: BoardEntry) -> bool:
	var now: int = CampaignClock.now()
	board.pool.add(entry, now)
	var ctx: Dictionary = DailyContractRound.context(board, now)
	var posted: int = GenProvision.provision(ctx, board, now, GenRoom.room(board, int(ctx["roster_max"])))
	var placed: bool = board.entries.has(entry)
	if not placed:
		board.pool.remove(entry)
	if posted > 0:
		refresh_views()
	return placed


#True when an open posting is one one merc can take on foot.
func solo_open() -> bool:
	for view: ContractView in contracts:
		if view.status == GuiTypes.ContractStatus.AVAILABLE and is_solo(view):
			return true
	return false


#One merc can take the posting on foot.
static func is_solo(view: ContractView) -> bool:
	return view != null and view.merc_min <= 1 and not view.foot_failed


#Posts one contract a Guild Ads campaign brought in, tagged with its id and swept at once; quiet skips the new-postings notice.
#Null when the board does not post it (no route in any mode).
func post_campaign_contract(contract: ContractData, campaign_id: int, quiet: bool = false) -> BoardEntry:
	if board == null or contract == null:
		return null
	var entry: BoardEntry = board.post(contract, CampaignClock.now(), ApplicantGenerator.hire_level_centre())
	if entry == null:
		return null
	entry.campaign_id = campaign_id
	_expire_postings(CampaignClock.now())
	refresh_views()
	if not quiet:
		_note_postings(1, CampaignClock.now(), entry.id)
	contracts_changed.emit()
	if not quiet:
		contracts_posted.emit(1)
	return entry


#Counts new postings on the bell: one row per day, and the next day's row replaces the last one.
#Every open posting from first_id up also goes unseen until it is viewed; the row counts all still unviewed.
func _note_postings(count: int, minute: int, first_id: int) -> void:
	if count <= 0:
		return
	NotificationCenter.add_postings(TrynnCalendar.day_index(minute), count)
	for entry: BoardEntry in board.entries:
		if entry.is_open() and entry.id >= first_id:
			unseen_postings[entry.id] = true
	_sync_postings_row()


func unseen_posting_ids() -> Array[int]:
	var out: Array[int] = []
	out.assign(unseen_postings.keys())
	out.sort()
	return out


#One new posting was viewed; the HUD dot and the postings row follow.
func mark_posting_seen(entry_id: int) -> void:
	if not unseen_postings.erase(entry_id):
		return
	postings_seen.emit()
	_sync_postings_row()


func _sync_postings_row() -> void:
	NotificationCenter.sync_postings(unseen_postings.size())


func _prune_unseen() -> void:
	var erased: bool = false
	for id: int in unseen_postings.keys():
		var entry: BoardEntry = board.entry(id)
		if entry == null or not entry.is_open():
			unseen_postings.erase(id)
			erased = true
	if erased:
		_sync_postings_row()


#Asks the HUD to fly notes in or out of its counter; spend() or refund() moved them already.
#cue false flies them in silence.
func fly_money(amount: int, cue: bool = true) -> void:
	if amount == 0:
		return
	money_fly_requested.emit(amount)
	if cue:
		money_fly_cued.emit(amount)


func can_afford(amount: int) -> bool:
	return amount <= bank_notes


func is_in_red() -> bool:
	return bank_notes < 0


#Debits the bank when the notes are there; a refusal leaves it untouched.
func spend(amount: int, reason: String = "", label: String = "") -> bool:
	if amount < 0 or amount > bank_notes:
		return false
	_spend(amount, reason, label)
	return true


#The bill that always lands: payroll, a loan payment or a fine takes the notes whether they are
#there or not, so the bank can go below zero.
func charge(amount: int, reason: String = "", label: String = "") -> void:
	if amount <= 0:
		return
	_spend(amount, reason, label)


func day() -> int:
	return TrynnCalendar.day_index(CampaignClock.now())


#Coaches one merc onto a level-up mode. A mode the subscription does not hold is refused; the
#engine only knows the four LEVEL_MODES, so every other mode mirrors onto Auto.
func set_pip_mode(uid: int, mode: StringName) -> bool:
	if merc_by_uid(uid) == null or not PipDefs.has(mode):
		return false
	if not PipDefs.unlocked(mode, SubscriptionManager.entitlements()):
		return false
	pip_modes[uid] = mode
	_mirror_level_mode(uid, mode)
	refresh_views()
	pip_modes_changed.emit()
	return true


#The mode in force: the stored one while its gate holds, else Auto.
func pip_mode(uid: int) -> StringName:
	var mode: StringName = stored_pip_mode(uid)
	if PipDefs.unlocked(mode, SubscriptionManager.entitlements()):
		return mode
	return PipDefs.DEFAULT_MODE


func stored_pip_mode(uid: int) -> StringName:
	return StringName(pip_modes.get(uid, PipDefs.DEFAULT_MODE))


#A downgrade takes its modes with it: every stored mode whose gate is gone falls back to Auto.
func prune_pip_modes() -> void:
	var ent: Dictionary = SubscriptionManager.entitlements()
	var dropped: Array[int] = []
	for uid: int in pip_modes:
		if not PipDefs.unlocked(StringName(pip_modes[uid]), ent):
			dropped.append(uid)
	if dropped.is_empty():
		return
	for uid: int in dropped:
		pip_modes.erase(uid)
		_mirror_level_mode(uid, PipDefs.DEFAULT_MODE)
	refresh_views()
	pip_modes_changed.emit()


#The engine's own level_mode field, held in step with the part of the coached mode it can express.
func _mirror_level_mode(uid: int, mode: StringName) -> void:
	var merc: MercenaryData = merc_by_uid(uid)
	if merc == null:
		return
	var text: String = String(mode)
	_extras_for(merc)["level_mode"] = text if LEVEL_MODES.has(text) else "Auto"


#The posted contract with that board entry id; null when none matches.
func contract_view(entry_id: int) -> ContractView:
	if entry_id < 0:
		return null
	for view: ContractView in contracts:
		if view != null and view.entry_id == entry_id:
			return view
	return null


#The result of one settled posting; null while the posting has none.
func result_of(entry_id: int) -> ContractResultData:
	return results.get(entry_id) as ContractResultData


func has_result(entry_id: int) -> bool:
	return results.has(entry_id)


#A result nobody has opened yet: its posting stays on the list however old it is.
func is_unclaimed(entry_id: int) -> bool:
	return results.has(entry_id) and not seen_results.has(entry_id)


func unclaimed_ids() -> Array[int]:
	var out: Array[int] = []
	for id: int in results:
		if not seen_results.has(id):
			out.append(id)
	out.sort()
	return out


#The player opened a result: the posting stops being unclaimed and its notifications go read.
func mark_seen(entry_id: int) -> bool:
	if not results.has(entry_id) or seen_results.has(entry_id):
		return false
	seen_results[entry_id] = true
	NotificationCenter.read_contract(entry_id)
	results_seen.emit(entry_id)
	contracts_changed.emit()
	return true


#What each merc looked like when the team left, so the result can show the change.
func _snap_departure(entry_id: int, team: Array[MercenaryData]) -> void:
	var rows: Dictionary = {}
	for merc: MercenaryData in team:
		if merc == null:
			continue
		var top: Vector3i = _max_stats(merc)
		rows[merc.merc_uid] = {
			"hp": merc.current_hp,
			"ep": merc.current_ep,
			"mp": merc.current_mp,
			"hp_max": top.x,
			"ep_max": top.y,
			"mp_max": top.z,
			"xp": merc.xp,
			"level": ExperienceSystem.current_level(merc),
			"gains": merc.gain_records.size(),
		}
	_departure[entry_id] = rows


#Builds the result of a settled posting at the bonus percent settlement paid.
func _record_result(entry: BoardEntry, run: ContractRun, sent: ActiveRun, pct: int) -> void:
	var failed: bool = entry.status == BoardEntry.STATUS_FAILED
	var result := ContractResultData.from_entry(entry, entry_name(entry), failed, run.reward_paid,
		sent.travel_cost if sent != null else 0, _result_members(entry, run, sent), pct, run.mvp_uid)
	publish_result(result)


func _result_members(entry: BoardEntry, run: ContractRun,
		sent: ActiveRun) -> Array[ResultMemberData]:
	var snaps: Dictionary = _departure.get(entry.id, {})
	var order: Array[int] = []
	var roles: Dictionary = {}
	if sent != null:
		for spot: TeamMember in sent.team:
			if spot == null or order.has(spot.merc_uid):
				continue
			order.append(spot.merc_uid)
			roles[spot.merc_uid] = spot.role
	else:
		for group: Array[MercenaryData] in [run.team, run.casualties, run.kidnapped, run.defectors, run.departed]:
			for merc: MercenaryData in group:
				if merc != null and not order.has(merc.merc_uid):
					order.append(merc.merc_uid)
	var out: Array[ResultMemberData] = []
	for uid: int in order:
		var merc: MercenaryData = merc_by_uid(uid)
		if merc == null:
			continue
		out.append(_result_member(merc, String(roles.get(uid, "")), run,
			snaps.get(uid, {}) as Dictionary))
	return out


func _result_member(merc: MercenaryData, role: String, run: ContractRun,
		snap: Dictionary) -> ResultMemberData:
	var member := ResultMemberData.new()
	member.uid = merc.merc_uid
	member.name = merc.merc_name
	member.role = role
	member.tradition = merc.tradition.tradition_name if merc.tradition != null else ""
	member.fate = ResultMemberData.Fate.ALIVE
	if merc.is_dead or run.casualties.has(merc):
		member.fate = ResultMemberData.Fate.DEAD
	elif run.kidnapped.has(merc) or SalarySystem.is_captive(merc):
		member.fate = ResultMemberData.Fate.CAPTURED
	elif run.defectors.has(merc):
		member.fate = ResultMemberData.Fate.DEFECTED
	elif run.departed.has(merc):
		member.fate = ResultMemberData.Fate.DEPARTED
	member.level_after = ExperienceSystem.current_level(merc)
	member.level_before = int(snap.get("level", member.level_after))
	var before_total: int = int(snap.get("xp", merc.xp))
	member.xp_gained = maxi(0, merc.xp - before_total)
	member.xp_need = ExperienceSystem.xp_for_level(member.level_before + 1) - \
		ExperienceSystem.xp_for_level(member.level_before)
	member.xp_before = maxi(0, before_total - ExperienceSystem.xp_for_level(member.level_before))
	var top: Vector3i = _max_stats(merc)
	member.hp = Vector2i(merc.current_hp, top.x)
	member.ep = Vector2i(merc.current_ep, top.y)
	member.mp = Vector2i(merc.current_mp, top.z)
	var gains_before: int = int(snap.get("gains", merc.gain_records.size()))
	member.gains = merc.gain_records.slice(mini(gains_before, merc.gain_records.size()))
	member.hp_before = int(snap.get("hp", member.hp.x))
	member.ep_before = int(snap.get("ep", member.ep.x))
	member.mp_before = int(snap.get("mp", member.mp.x))
	return member


#The merc's HP, EP and MP maximums as x, y and z.
static func _max_stats(merc: MercenaryData) -> Vector3i:
	return Vector3i(int(merc.stats.get("maximum_hit_points", 0)),
		int(merc.stats.get("maximum_endurance_points", 0)),
		int(merc.stats.get("maximum_magic_points", 0)))


#Stores a result and rings the bell for it.
func publish_result(result: ContractResultData) -> void:
	_store_result(result)
	_push_result_notice(result)


func _store_result(result: ContractResultData) -> void:
	results[result.entry_id] = result
	seen_results.erase(result.entry_id)
	results_recorded.emit(result.entry_id)


#One row on the bell per settled posting. The snap never names the outcome, only the posting.
func _push_result_notice(result: ContractResultData) -> void:
	var notice_type: StringName = NotificationData.TYPE_CONTRACT_COMPLETED
	if result.failed:
		notice_type = NotificationData.TYPE_CONTRACT_FAILED
	var snap: Dictionary = {
		"name": result.name,
		"difficulty": result.difficulty,
		"reward": result.listed_reward,
	}
	NotificationCenter.push(notice_type, result.entry_id, snap,
		NotificationData.Urgency.INFORMATIONAL, "")


#One Contract notice when the odds re-priced at departure fell ODDS_DROP_POINTS or more under the shown odds.
func _push_odds_drop(entry: BoardEntry, run: ContractRun) -> void:
	if entry == null or run == null or run.shown_odds < 0 or run.depart_odds < 0:
		return
	if run.depart_odds > run.shown_odds - ODDS_DROP_POINTS:
		return
	var snap: Dictionary = {
		"name": entry_name(entry),
		"shown": run.shown_odds,
		"departure": run.depart_odds,
	}
	NotificationCenter.push(NotificationData.TYPE_ODDS_DROPPED, entry.id, snap,
		NotificationData.Urgency.IMPORTANT, "")


func entry_name(entry: BoardEntry) -> String:
	if entry.contract == null:
		return entry.contract_type()
	return ContractView.posting_title(entry.contract)
