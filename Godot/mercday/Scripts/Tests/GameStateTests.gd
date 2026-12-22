class_name GameStateTests

#GameState launch, the ordered clock processing, the salary debit, dispatch, reject, the night
#dispatch queue, the metrics record, the money log, the away registry and the manager tick, with the
#verdict standing, the reach sweep, the late arrival and the one start.
#The script is loaded by path so the suite never depends on the autoload registration; only the start check
#runs on the autoload, whose game_started signal resets the managers.

const STATE_PATH := "res://Scripts/GUI/Autoloads/GameState.gd"
const START_SEED := 7
const SHIFT := 480
const DAY_CAP := 60
#Kusarra, the first month to start after the 3rd of Erta launch; its 2nd is the first payday.
const SALARY_MINUTE_MONTH := 5
const REST_MINUTES := 120
#Minutes from the start minute to 23:00 of the same day, and the hours that wait leaves.
const NIGHT_SHIFT := 900
const QUEUE_HOURS := 7.0
#The seat moves a win and a loss make, and seats a standing check starts from (80 rejects to 60).
const SEAT_WIN := 10
const SEAT_LOSS := 15
const MID_SAT := 50
const REJECT_SAT := 80
const REJECTED_SAT := 60
#A deadline no venture makes, a bank in the red, a run's fare, an expiry inside the last day and a far deadline.
const TIGHT_MINUTES := 60
const RED_BANK := -5
const FARE := 10
const LAST_DAY_HOURS := 23
const FAR_DAYS := 30
#Days added to the Flykst deadline so a foot trip there and back fits.
const FOOT_FAR_DAYS := 60
#The one start: two mercs and one posting at difficulty 1.0 and quality 0.9; the guild bills 30 a month, travel from the offers.
const START_ROSTER := 2
const OPENING_POSTINGS := 1
const OPENING_DIFFICULTY := 1.0
const OPENING_QUALITY := 0.9
const GUILD_RATE := 30
#A bank in the red before a win's reward lands, and the reward that lifts it out.
const SETTLE_BANK := -20
const SETTLE_REWARD := 50
#A walk that arrives the same day, so no night camp rolls a respite trigger on the way out.
const LATE_KM := 5
#A posting far enough out to ride by horse.
const SPLIT_KM := 100
#Foot minutes out and home for a posting whose two legs differ.
const LEG_OUT := 600
const LEG_BACK := 400
#Foot minutes out for a posting whose walk camps at least one night.
const LEG_NIGHT := LEG_OUT + CampaignClock.MINUTES_PER_DAY

const FLYKST := Vector2(4509.0, 791.0)
#Searched chain minutes of a caravan and a horse trip from the trip start of each mode to the Flykst outskirts.
const ROAD_SETTLED: Dictionary = {"caravan": 34345, "horse": 17798}
const TRAIN := "train"
const CARAVAN := "caravan"
#The fare a run with no legs home leaves for its home side.
const REST_FARE := 7
#A caravan trip over TEAM_KM bills TEAM_BASE notes; a quarter off leaves TEAM_PAID.
const TEAM_KM := 2000
const TEAM_BASE := 140
const TEAM_PAID := 105
const TEAM_CUT := -25.0
const TEAM_BANK := 1000
#The Flykst run by train with a caravan home bills SPLIT_BARE notes over both chains; the team's discount leaves SPLIT_PAID.
const SPLIT_BARE := 440
const SPLIT_PAID := 423
#The sliced clock run: busy runs, minutes settled, wall usec per busy step and the most one frame may hold.
const SLICE_ENTRIES := 40
const SLICE_MINUTES := 840
const STEP_USEC := 1000
const SLICE_FRAME_USEC := 8000
const WALL_RUNS := 5
#Longest frame and slice count of the counted run, where only the busy steps move the clock.
const COUNTED_LONGEST := 5000
const COUNTED_SLICES := 112
#The sliced battle run: the battle row, its forced map and the party seed; the timed setup and log calls, of which the
#fastest counts.
const BATTLE_EVENT := "Military Battle"
const BATTLE_MAP := "Interior:City Block"
const BATTLE_SEED := 31
const SETUP_CALLS := 3
const LOG_CALLS := 50
#Frames waited before the battle runs, so work the earlier cases left for later frames is done.
const SETTLE_FRAMES := 4
const START_UID := 9000

#Slicer clock usec the busy steps have spent in a counted run; -1 while the slicer reads wall time.
static var _counted_usec: int = -1


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	ContractResourceBuilder.build_all()
	await Engine.get_main_loop().process_frame
	_case_launch(res)
	_case_launch_posting(res)
	await _case_daily_refill(res)
	await _case_frame_slices(res)
	await _case_battle_slices(res)
	await _case_salary_debit(res)
	await _case_relays(res)
	await _case_dispatch(res)
	_case_dispatch_roles(res)
	await _case_reject(res)
	_case_standing(res)
	_case_red_settle(res)
	await _case_mishap_settle(res)
	_case_discard(res)
	await _case_night_queue(res)
	await _case_night_cancel(res)
	await _case_night_departs(res)
	await _case_night_refusal(res)
	await _case_sweep_expired(res)
	await _case_sweep_warning(res)
	_case_campaign_sweep(res)
	_case_odds_drop(res)
	await _case_late_arrival(res)
	await _case_foot_back(res)
	_case_red_dispatch(res)
	_case_split_fares(res)
	_case_horse_legs(res)
	_case_train_settle(res)
	_case_train_unpaid(res)
	_case_train_broke(res)
	_case_chain_fare(res)
	_case_home_fare(res)
	await _case_home_refund(res)
	_case_team_fare(res)
	await _case_split_fare(res)
	_case_road_settle(res, "caravan")
	_case_road_settle(res, "horse")
	_case_foot_edge_start(res)
	_case_caravan_carries_none(res)
	_case_mixed_home(res)
	_case_train_nations(res)
	_case_airship_legs(res)
	await _case_night_settle(res)
	_case_rest_status(res)
	await _case_metrics(res)
	_case_money_log(res)
	_case_income_expenses(res)
	await _case_away(res)
	_case_removed(res)
	await _case_next_payday(res)
	await _case_tick_order(res)
	_case_time_hold(res)
	_case_start(res)
	_case_start_signal_order(res)
	await _case_driven_start(res)
	await _case_sliced_handler(res)
	_case_opening_fallback(res)
	_case_dispatch_gate(res)
	CampaignClock.reset()
	return TestFixtures.summarize(res, "GAMESTATE")


static func _hear_signal(name: String, heard: Array[String]) -> void:
	heard.append(name)


#The campaign a new game leaves: roster, levels, bank, postings, applicants and campaign knowledge.
static func _start_snapshot() -> Dictionary:
	var mercs: Array[String] = []
	for merc: MercenaryData in GameState.mercs:
		mercs.append("%d %s L%d" % [merc.merc_uid, merc.merc_name, ExperienceSystem.current_level(merc)])
	var postings: Array[String] = []
	for entry: BoardEntry in GameState.board.entries:
		postings.append("%d %s q%.2f d%.2f" % [entry.id, entry.status, entry.quality, entry.contract.difficulty])
	var applicants: Array[String] = []
	for row: ApplicantData in PromotionsManager.applicants:
		applicants.append("%d %s L%d fit %.1f" % [row.id, row.name, row.level, row.fit])
	return {"mercs": mercs, "roster": GameState.roster.size(), "bank": GameState.bank_notes, "postings": postings,
		"contracts": GameState.contracts.size(), "applicants": applicants,
		"knowledge": [CampaignKnowledge._next_uid, str(CampaignKnowledge._known), CampaignKnowledge.relation_count()]}


static func _seed_start() -> void:
	TestFixtures.reset_generator_rolls()
	NameGenerator.take_recent()
	CampaignKnowledge._next_uid = START_UID
	seed(START_SEED)
	PromotionsManager.fixed_seed = START_SEED


#An inline start emits game_started once, right after the views are built and before the opening board is swept.
static func _case_start_signal_order(res: Dictionary) -> void:
	var heard: Array[String] = []
	var calls: Dictionary = {}
	for name: String in ["roster_changed", "views_refreshed", "game_started", "contracts_changed"]:
		calls[name] = _hear_signal.bind(name, heard)
		GameState.connect(name, calls[name])
	GameState.start_new_game()
	for name: String in calls:
		GameState.disconnect(name, calls[name])
	var at: int = heard.find("game_started")
	var after_hires: int = heard.rfind("roster_changed") + 2
	TestFixtures.check(res, "an inline start emits game_started once, after the hires and the views it builds",
		heard.count("game_started") == 1 and at == after_hires and heard[at - 1] == "views_refreshed", str(heard))


#A start driven a frame per step ends in the campaign an inline start on the same seeds builds, with the clock held
#and auto-save off throughout and every game_started handler in a slice of its own.
static func _case_driven_start(res: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_seed_start()
	GameState.start_new_game()
	var inline: Dictionary = _start_snapshot()
	var autosave: bool = SaveGame.enabled
	SaveGame.enabled = true
	_seed_start()
	CampaignClock.advance_to(CampaignClock.now() + 60)
	var seen: Array[Dictionary] = []
	var note := func(_index: int, _count: int, row: StringName) -> void:
		seen.append({"frame": Engine.get_process_frames(), "row": row, "held": GameState.is_time_held(),
			"autosave": SaveGame.enabled, "started": GameState.started, "minute": CampaignClock.now(),
			"mercs": GameState.mercs.size()})
	var pace := LoadPace.new(tree)
	pace.step_started.connect(note)
	var steps: Array[LoadStep] = GameState.new_game_steps()
	var announce: int = -1
	var views: int = -1
	var first_hire: int = -1
	for i: int in steps.size():
		if steps[i].work.get_method() == &"announce_start":
			announce = i
		elif steps[i].work.get_method() == &"_start_views":
			views = i
		elif steps[i].work.get_method() == &"_start_hire" and first_hire < 0:
			first_hire = i
	await pace.run(steps)
	var driven: Dictionary = _start_snapshot()
	PromotionsManager.fixed_seed = -1
	var faults: Array[String] = []
	for i: int in seen.size():
		if StringName(seen[i]["row"]) == &"":
			faults.append("step %d has no row" % i)
		if i > 0 and int(seen[i]["frame"]) <= int(seen[i - 1]["frame"]):
			faults.append("step %d shares a frame with step %d" % [i, i - 1])
		if i > 0 and (not bool(seen[i]["held"]) or bool(seen[i]["autosave"])):
			faults.append("step %d runs with the clock free or auto-save on" % i)
	TestFixtures.check(res, "a driven start ends in the campaign an inline start builds on the same seeds",
		driven == inline, "inline %s driven %s" % [inline, driven])
	TestFixtures.check(res, "a driven start puts a frame between steps, names a row and holds clock and auto-save",
		faults.is_empty() and seen.size() == steps.size(), TestFixtures.detail(faults, seen.size(), "step"))
	var early: Array[String] = []
	var split_reset: bool = false
	var start_minute: int = MapStormShowcase.launch_minute(TrynnCalendar.START_MINUTE)
	for i: int in range(1, mini(views + 1, seen.size())):
		if bool(seen[i]["started"]):
			early.append("step %d" % i)
		if i < first_hire:
			split_reset = split_reset or (int(seen[i]["minute"]) == start_minute and int(seen[i]["mercs"]) > 0)
	TestFixtures.check(res, "a driven start reads as not started from its first step until it builds the views",
		views > 0 and early.is_empty(), TestFixtures.detail(early, views, "step"))
	TestFixtures.check(res, "a driven start resets the clock and the campaign lists in separate slices", split_reset)
	TestFixtures.check(res, "a driven start frees the clock and puts auto-save back once it ends",
		not GameState.is_time_held() and SaveGame.enabled)
	var handlers: int = GameState.game_started.get_connections().size()
	var spread: int = int(seen[announce + 1]["frame"]) - int(seen[announce]["frame"]) if announce >= 0 else 0
	TestFixtures.check(res, "a driven start runs each game_started handler in a slice of its own",
		spread >= handlers, "%d frames for %d handlers" % [spread, handlers])
	SaveGame.enabled = autosave


#A driven announcement runs start_sliced only for the handler its object names, and runs a handler with no object.
static func _case_sliced_handler(res: Dictionary) -> void:
	var pace := LoadPace.new(Engine.get_main_loop() as SceneTree)
	var named := SlicedProbe.new()
	named.ping.connect(named._on_game_started)
	await GameState._run_connections(named.ping, pace)
	var other := SlicedProbe.new()
	var heard: Array[String] = []
	other.ping.connect(other.other)
	other.ping.connect(func() -> void: heard.append("lambda"))
	await GameState._run_connections(other.ping, pace)
	TestFixtures.check(res, "the handler start_sliced stands for runs as start_sliced",
		named.trail == ["sliced"], str(named.trail))
	TestFixtures.check(res, "another handler of the same object runs itself, and a handler with no object runs",
		other.trail == ["other"] and heard == ["lambda"], "%s %s" % [other.trail, heard])


#A fresh campaign on a fixed seed with no recent-name memory, since a name reroll draws from the seeded stream; in the
#tree so the autoload wiring of _ready runs.
static func _state() -> Variant:
	TestFixtures.reset_generator_rolls()
	NameGenerator.take_recent()
	seed(START_SEED)
	var state: Variant = load(STATE_PATH).new()
	(Engine.get_main_loop() as SceneTree).root.add_child(state)
	state.start_new_game()
	state.seed_round(START_SEED)
	return state


static func _drop(state: Variant) -> void:
	state.set_speed(ClockRunner.Speed.PAUSE)
	(Engine.get_main_loop() as SceneTree).root.remove_child(state)
	state.free()


static func _open_entry(state: Variant) -> BoardEntry:
	var open: Array[BoardEntry] = state.board.available()
	return null if open.is_empty() else open[0]


#The open posting with the fewest foot minutes; a posting with no foot minutes ranks last, ties go to the lowest id.
static func _nearest_foot_entry(state: Variant) -> BoardEntry:
	var best: BoardEntry = null
	var best_key: Vector2i = Vector2i.ZERO
	for open: BoardEntry in (state.board.available() as Array[BoardEntry]):
		var minutes: int = Reachability.entry_minutes(open, Reachability.FOOT)
		var key := Vector2i(minutes if minutes >= 0 else 1 << 30, open.id)
		if best == null or key < best_key:
			best = open
			best_key = key
	return best


#Tops the board up to count open postings the way the 8:00 refill does; the start posts only one.
static func _top_up(state: Variant, count: int) -> void:
	state.board.refill(CampaignClock.now(), count)
	state._expire_postings(CampaignClock.now())
	state.refresh_views()


#The most open postings the daily round leaves: the plan's roster cap.
static func _board_cap() -> int:
	return SubscriptionManager.max_contracts()


#An ActiveRun the GUI would hand to dispatch: a walking team and the cost already priced.
static func _active_run(uids: Array[int], cost: int) -> ActiveRun:
	var contract_run := ActiveRun.new()
	contract_run.travel_mode = "foot"
	contract_run.travel_cost = cost
	for uid: int in uids:
		var member := TeamMember.new()
		member.merc_uid = uid
		contract_run.team.append(member)
	return contract_run


#The merc_uids of the first count mercs on the state's roster.
static func _uids(state: Variant, count: int) -> Array[int]:
	var out: Array[int] = []
	for merc: MercenaryData in (state.mercs as Array[MercenaryData]).slice(0, count):
		out.append(merc.merc_uid)
	return out


#The listed view of this board entry, or null when it is not listed.
static func _view(state: Variant, entry_id: int) -> ContractView:
	var found: ContractView = null
	for row: ContractView in (state.contracts as Array[ContractView]):
		if row.entry_id == entry_id:
			found = row
	return found


static func _settle_cap() -> int:
	return int(float(DAY_CAP * CampaignClock.MINUTES_PER_DAY) / float(SHIFT))


#Steps the clock a shift at a time until the entry stops being active; the steps taken, at most the cap.
static func _settle(state: Variant, entry: BoardEntry) -> int:
	var steps: int = 0
	while entry.status == BoardEntry.STATUS_ACTIVE and steps < _settle_cap():
		await state.process_until(CampaignClock.now() + SHIFT)
		steps += 1
	return steps


#Names of the mercs still marked on contract; skip_dead leaves the dead out.
static func _still_out(state: Variant, uids: Array[int], skip_dead: bool) -> Array[String]:
	var out: Array[String] = []
	for uid: int in uids:
		var merc: MercenaryData = state.merc_by_uid(uid)
		if merc != null and merc.on_contract and not (skip_dead and merc.is_dead):
			out.append(merc.merc_name)
	return out


static func _case_launch(res: Dictionary) -> void:
	var state: Variant = _state()
	var mercs: Array[MercenaryData] = state.mercs
	TestFixtures.check(res, "launch_merc_count", mercs.size() == 2, "mercs %d" % mercs.size())
	var levels: Array[String] = []
	var order: Array[String] = []
	var wages: Array[String] = []
	for i: int in range(mercs.size()):
		var merc: MercenaryData = mercs[i]
		if ExperienceSystem.current_level(merc) != 1:
			levels.append(merc.merc_name)
		if merc.hire_index != i or merc.hired_minute != TrynnCalendar.START_MINUTE:
			order.append("%s %d@%d" % [merc.merc_name, merc.hire_index, merc.hired_minute])
		if merc.monthly_salary < 1 or merc.guild_opinion < -5 or merc.guild_opinion > 5:
			wages.append("%s %d op %d" % [merc.merc_name, merc.monthly_salary, merc.guild_opinion])
	TestFixtures.check(res, "launch_levels", levels.is_empty(), TestFixtures.detail(levels, 10, "merc"))
	TestFixtures.check(res, "launch_hire_order", order.is_empty(), TestFixtures.detail(order, 10, "merc"))
	TestFixtures.check(res, "launch_wages", wages.is_empty(), TestFixtures.detail(wages, 10, "merc"))
	TestFixtures.check(res, "launch_bank", int(state.bank_notes) == 100, "bank %d" % int(state.bank_notes))
	var entries: int = (state.board.entries as Array[BoardEntry]).size()
	TestFixtures.check(res, "launch_board", entries == OPENING_POSTINGS, "entries %d" % entries)
	var views: int = (state.contracts as Array[ContractView]).size()
	TestFixtures.check(res, "launch_contract_views", views == OPENING_POSTINGS, "views %d" % views)
	var roster: int = (state.roster as Array[MercView]).size()
	TestFixtures.check(res, "launch_roster_views", roster == 2, "roster %d" % roster)
	TestFixtures.check(res, "launch_started", bool(state.started), "started %s" % str(state.started))
	TestFixtures.check(res, "launch_paused", int(state.clock.speed) == ClockRunner.Speed.PAUSE,
		"speed %d" % int(state.clock.speed))
	TestFixtures.check(res, "launch_minute", CampaignClock.now() == TrynnCalendar.START_MINUTE,
		"now %d" % CampaignClock.now())
	var bad: Array[String] = []
	for view: MercView in (state.roster as Array[MercView]):
		if view.status != GuiTypes.MercStatus.AVAILABLE or view.status_time_left_hours != 0.0:
			bad.append("%s %d %.1f" % [view.name, view.status, view.status_time_left_hours])
		if view.employment_months != 0:
			bad.append("%s months %d" % [view.name, view.employment_months])
	TestFixtures.check(res, "launch_views_available", bad.is_empty(), TestFixtures.detail(bad, 10, "merc"))
	_drop(state)


#The one start: the Free plan, one open posting issued from a seat under its name with a deadline past its expiry.
static func _case_launch_posting(res: Dictionary) -> void:
	var state: Variant = _state()
	TestFixtures.check(res, "the harness launches on the Free plan",
		SubscriptionManager.plan() == SubscriptionManager.Plan.FREE, "plan %d" % SubscriptionManager.plan())
	var entries: Array[BoardEntry] = state.board.entries
	var open: Array[BoardEntry] = state.board.available()
	TestFixtures.check(res, "the launch opens one posting",
		entries.size() == OPENING_POSTINGS and open.size() == OPENING_POSTINGS,
		"entries %d open %d" % [entries.size(), open.size()])
	var seats: int = ContractIssuer.ORGS + ContractIssuer.PEOPLE + ContractIssuer.PLACES
	var off_seat: Array[String] = []
	var early: Array[String] = []
	for entry: BoardEntry in entries:
		if entry.issuer_id < 0 or entry.issuer_id >= seats or entry.issuer.is_empty() \
				or entry.issuer != IssuerOpinion.name_of(entry.issuer_id):
			off_seat.append("%d seat %d %s" % [entry.id, entry.issuer_id, entry.issuer])
		if entry.deadline_minute <= entry.expires_minute:
			early.append("%d deadline %d expires %d" % [entry.id, entry.deadline_minute, entry.expires_minute])
	TestFixtures.check(res, "every launch posting is issued from a seat under that seat's name", off_seat.is_empty(),
		TestFixtures.detail(off_seat, entries.size(), "posting"))
	TestFixtures.check(res, "every launch deadline falls after the posting's expiry", early.is_empty(),
		TestFixtures.detail(early, entries.size(), "posting"))
	_drop(state)


static func _case_daily_refill(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _open_entry(state)
	state.reject(entry.id)
	var before: int = int(state.bank_notes)
	var open_after_reject: int = (state.board.available() as Array[BoardEntry]).size()
	await state.process_until(TrynnCalendar.START_MINUTE + CampaignClock.MINUTES_PER_DAY)
	var open_now: int = (state.board.available() as Array[BoardEntry]).size()
	TestFixtures.check(res, "refill_rejected", open_after_reject == OPENING_POSTINGS - 1,
		"open %d" % open_after_reject)
	TestFixtures.check(res, "refill_topped_up", open_now >= 1 and open_now <= _board_cap(), "open %d" % open_now)
	TestFixtures.check(res, "refill_no_debit", int(state.bank_notes) == before,
		"bank %d was %d" % [int(state.bank_notes), before])
	_drop(state)


#A stand-in run due every hour that spends STEP_USEC per step and never finishes: wall time, or slicer clock time while
#the sliced run reads the counted clock.
class BusyScheduler extends ContractScheduler:
	func next_due() -> int:
		return next_minute

	func step() -> void:
		if GameStateTests._counted_usec >= 0:
			GameStateTests._counted_usec += GameStateTests.STEP_USEC
		else:
			var until: int = Time.get_ticks_usec() + GameStateTests.STEP_USEC
			while Time.get_ticks_usec() < until:
				pass
		next_minute += CampaignClock.MINUTES_PER_HOUR

	func is_done() -> bool:
		return false


#SLICE_ENTRIES busy runs plus the 8:00 round over SLICE_MINUTES: sliced, no frame holds more than SLICE_FRAME_USEC
#of clock work, and the board, the applicants and the bank end where the same run without slicing leaves them. The
#counted run times the slicer on a clock only the busy steps move, so it checks how the slicer splits counted steps;
#the round and applicant work cost nothing there and count in the wall time runs, of which the fastest counts.
static func _case_frame_slices(res: Dictionary) -> void:
	var was_enabled: bool = FrameSlicer.enabled
	var was_seed: int = PromotionsManager.fixed_seed
	var names: Array[Dictionary] = NameGenerator.take_recent()
	var counted: Dictionary = await _slice_run(true, true)
	var walls: Array[Dictionary] = []
	for _run: int in WALL_RUNS:
		walls.append(await _slice_run(true))
	var straight: Dictionary = await _slice_run(false)
	NameGenerator.put_recent(names)
	FrameSlicer.enabled = was_enabled
	PromotionsManager.fixed_seed = was_seed
	PromotionsManager.reset()
	TestFixtures.check(res, "slice_frame_budget_counted_steps",
		int(counted["longest"]) == COUNTED_LONGEST and int(counted["slices"]) == COUNTED_SLICES,
		"longest %d usec of counted busy steps over %d slices" % [int(counted["longest"]), int(counted["slices"])])
	var fastest: int = int(walls[0]["longest"])
	var readings: Array[String] = []
	var all_sliced: bool = true
	for wall: Dictionary in walls:
		fastest = mini(fastest, int(wall["longest"]))
		readings.append("%d/%d" % [int(wall["longest"]), int(wall["slices"])])
		all_sliced = all_sliced and int(wall["slices"]) > 0
	TestFixtures.check(res, "slice_frame_budget_wall", fastest <= SLICE_FRAME_USEC and all_sliced,
		"fastest %d usec; longest/slices per run %s" % [fastest, ", ".join(readings)])
	TestFixtures.check(res, "slice_off_one_frame", int(straight["slices"]) == 0 and int(straight["longest"]) > SLICE_FRAME_USEC,
		"longest %d usec over %d slices" % [int(straight["longest"]), int(straight["slices"])])
	var sliced: Dictionary = walls[0]
	TestFixtures.check(res, "slice_round_posted", int(sliced["posted"]) > 0 and int(counted["posted"]) > 0,
		"posted %d, counted run %d" % [int(sliced["posted"]), int(counted["posted"])])
	for key: String in ["opening", "board", "applicants", "bank", "now"]:
		TestFixtures.check(res, "slice_same_" + key,
			str(sliced[key]) == str(straight[key]) and str(counted[key]) == str(straight[key]),
			"sliced %s counted %s straight %s" % [str(sliced[key]), str(counted[key]), str(straight[key])])


#A city block battle run by a scheduler step under the slicer: the enemy build, the field, the battle state and the setup
#each end in an earlier frame than the next part starts, and the run log matches the unsliced one. With no log open the
#setup builds no map text and the logger strips no markup.
static func _case_battle_slices(res: Dictionary) -> void:
	var was_enabled: bool = FrameSlicer.enabled
	var names: Array[Dictionary] = NameGenerator.take_recent()
	var held: Dictionary = _hold_root()
	await TestFixtures.frames((Engine.get_main_loop() as SceneTree).root, SETTLE_FRAMES)
	var sliced: Dictionary = await _battle_run(true)
	var straight: Dictionary = await _battle_run(false)
	for node: Variant in held:
		if is_instance_valid(node):
			(node as Node).process_mode = held[node]
	NameGenerator.put_recent(names)
	FrameSlicer.enabled = was_enabled
	TestFixtures.check(res, "slice_battle_city_map", String(sliced["map"]).begins_with("MAP: City Block"),
		"map line '%s'" % String(sliced["map"]))
	var parts: Dictionary = sliced["parts"]
	var rising: bool = parts.size() == PartFrames.ORDER.size()
	for i: int in range(1, PartFrames.ORDER.size()):
		rising = rising and int(parts.get(PartFrames.ORDER[i], -1)) > int(parts.get(PartFrames.ORDER[i - 1], -1))
	TestFixtures.check(res, "slice_battle_parts_split", rising and int(sliced["slices"]) > 0,
		"part frames %s over %d slices" % [str(parts), int(sliced["slices"])])
	TestFixtures.check(res, "slice_battle_same_log", sliced["log"] == straight["log"] and not sliced["log"].is_empty(),
		"sliced %d lines, unsliced %d lines, first differing %s" % [sliced["log"].size(), straight["log"].size(),
			_first_difference(sliced["log"], straight["log"])])
	var state: BattleState = sliced["state"]
	TestFixtures.check(res, "slice_battle_logger_closed", not EncounterLogger.is_active(), "")
	var text: String = BattlefieldRender.to_visual_string(state.battlefield)
	var mark: int = Time.get_ticks_usec()
	text = BattlefieldRender.to_visual_string(state.battlefield)
	var visual_usec: int = Time.get_ticks_usec() - mark
	var banking: bool = CriticalSuccessSystem.banking
	var setup_usec: int = visual_usec
	for _i: int in SETUP_CALLS:
		mark = Time.get_ticks_usec()
		AutoBattle.setup(state)
		setup_usec = mini(setup_usec, Time.get_ticks_usec() - mark)
		TraitRuntime.end_encounter(state)
		CriticalSuccessSystem.banking = banking
	TestFixtures.check(res, "slice_battle_setup_no_map_text", setup_usec * 2 < visual_usec,
		"setup %d usec, map text %d usec" % [setup_usec, visual_usec])
	var strip_usec: int = visual_usec
	var line_usec: int = visual_usec
	for _i: int in LOG_CALLS:
		mark = Time.get_ticks_usec()
		EncounterLogger._strip_bbcode(text)
		strip_usec = mini(strip_usec, Time.get_ticks_usec() - mark)
		mark = Time.get_ticks_usec()
		EncounterLogger.log_line(text)
		EncounterLogger.log_verbose(text)
		line_usec = mini(line_usec, Time.get_ticks_usec() - mark)
	TestFixtures.check(res, "slice_battle_logger_no_markup", line_usec * 4 < strip_usec,
		"log calls %d usec, one strip %d usec" % [line_usec, strip_usec])


#Stops the processing of every node under the root, so nothing the scene animates draws from the global random stream
#between the frames a sliced run spreads over; returns each node's process mode.
static func _hold_root() -> Dictionary:
	var held: Dictionary = {}
	for node: Node in (Engine.get_main_loop() as SceneTree).root.get_children():
		held[node] = node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED
	return held


#The first line two logs disagree on, as "index: a | b".
static func _first_difference(a: Array, b: Array) -> String:
	for i: int in maxi(a.size(), b.size()):
		var left: String = String(a[i]) if i < a.size() else "<end>"
		var right: String = String(b[i]) if i < b.size() else "<end>"
		if left != right:
			return "%d: %s | %s" % [i, left, right]
	return "none"


#One BATTLE_EVENT on BATTLE_MAP stepped by GameState.process_until with the slicer on or off: the frame each part of
#the step starts in, the slices of the run, its log, its map line and the battle state.
static func _battle_run(enabled: bool) -> Dictionary:
	NameGenerator.take_recent()
	var state: Variant = _state()
	var model: BoardEntry = state.board.entries[0]
	var event: EventData = (ContractLibrary.event(BATTLE_EVENT) as EventData).duplicate() as EventData
	event.map_rule = BATTLE_MAP
	TestFixtures.reset_generator_rolls()
	seed(BATTLE_SEED)
	var party: Array[MercenaryData] = []
	var previous_level: int = MercGenerator.forced_level
	MercGenerator.forced_level = 5
	for i: int in 3:
		party.append(MercGenerator.generate(60 + i))
	MercGenerator.forced_level = previous_level
	var due: int = CampaignClock.now() + CampaignClock.MINUTES_PER_HOUR
	var parts := PartFrames.new()
	var battle := BattleScheduler.new()
	battle.next_minute = due
	battle.event = event
	battle.parts = parts
	battle.battle_run = ContractRun.make(model.contract, party, parts.line)
	var entry := BoardEntry.new()
	entry.id = state.board.next_id
	state.board.next_id += 1
	entry.contract = model.contract
	entry.issuer_id = model.issuer_id
	entry.issuer = model.issuer
	entry.status = BoardEntry.STATUS_ACTIVE
	entry.scheduler = battle
	state.board.entries.append(entry)
	FrameSlicer.enabled = enabled
	FrameSlicer.reset_stats()
	await state.process_until(due)
	var out: Dictionary = {"parts": parts.frames, "slices": FrameSlicer.slices}
	FrameSlicer.enabled = true
	state.board.entries.erase(entry)
	var map_line: String = ""
	for line: String in battle.battle_run.log_lines:
		if line.begins_with("MAP: "):
			map_line = line
	out["log"] = battle.battle_run.log_lines.duplicate()
	out["map"] = map_line
	out["state"] = BattleEventResolver.last_state
	_drop(state)
	return out


#A stand-in run due once that resolves its battle event in its step.
class BattleScheduler extends ContractScheduler:
	var event: EventData = null
	var battle_run: ContractRun = null
	var parts: PartFrames = null
	var resolved: bool = false

	func next_due() -> int:
		return -1 if resolved else next_minute

	func step() -> void:
		resolved = true
		parts.start()
		await BattleEventResolver.resolve(event, battle_run)

	func is_done() -> bool:
		return false


#The process frame each part of a battle step starts in, read from the lines the run narrates: the step, the map line
#after the enemy build, the first line after the field, the battlefield header after the battle state and the first
#round after the setup. The step start and the header line each hold the frame for one slicer budget, so the
#checkpoint after each finds its budget spent.
class PartFrames extends RefCounted:
	const ORDER: Array[String] = ["step", "map", "after field", "header", "round"]
	var frames: Dictionary = {}
	var _map_seen: bool = false

	func start() -> void:
		_mark("step")
		_hold()

	func line(text: String) -> void:
		if _map_seen:
			_mark("after field")
		if text.begins_with("MAP: "):
			_map_seen = true
			_mark("map")
		elif text.begins_with("[color=gray]Battlefield: "):
			_mark("header")
			_hold()
		elif text.begins_with("[color=gray]=== Round 1 ==="):
			_mark("round")

	func _mark(part: String) -> void:
		if not frames.has(part):
			frames[part] = Engine.get_process_frames()

	func _hold() -> void:
		var end: int = Time.get_ticks_usec() + FrameSlicer.BUDGET_USEC
		while Time.get_ticks_usec() < end:
			pass


static func _slice_run(enabled: bool, counted: bool = false) -> Dictionary:
	NameGenerator.take_recent()
	PromotionsManager.fixed_seed = START_SEED
	PromotionsManager.reset()
	var state: Variant = _state()
	PromotionsManager.reset()
	PromotionsManager.fill_start_pool()
	var start: int = TrynnCalendar.START_MINUTE + CampaignClock.MINUTES_PER_DAY - SLICE_MINUTES / 2
	var opening: Array[String] = []
	for entry: BoardEntry in state.board.entries:
		opening.append("%d:%s:%s:%d" % [entry.id, entry.status, entry.contract_type(), entry.issuer_id])
	await state.process_until(start)
	for entry: BoardEntry in state.board.entries:
		opening.append("%d:%s:%s:%d" % [entry.id, entry.status, entry.contract_type(), entry.issuer_id])
	var posted_before: int = state.board.entries.size()
	var model: BoardEntry = state.board.entries[0]
	var stubs: Array[BoardEntry] = []
	for i: int in SLICE_ENTRIES:
		var entry := BoardEntry.new()
		entry.id = state.board.next_id
		state.board.next_id += 1
		entry.contract = model.contract
		entry.issuer_id = model.issuer_id
		entry.issuer = model.issuer
		entry.status = BoardEntry.STATUS_ACTIVE
		var busy := BusyScheduler.new()
		busy.next_minute = start + CampaignClock.MINUTES_PER_HOUR
		entry.scheduler = busy
		state.board.entries.append(entry)
		stubs.append(entry)
	var was_clock: Callable = FrameSlicer.clock
	if counted:
		_counted_usec = 0
		FrameSlicer.clock = func() -> int: return GameStateTests._counted_usec
	FrameSlicer.enabled = enabled
	FrameSlicer.reset_stats()
	await state.process_until(start + SLICE_MINUTES)
	var out: Dictionary = {"longest": FrameSlicer.longest_usec, "slices": FrameSlicer.slices}
	FrameSlicer.clock = was_clock
	_counted_usec = -1
	FrameSlicer.enabled = true
	for entry: BoardEntry in stubs:
		state.board.entries.erase(entry)
	var rows: Array[String] = []
	for entry: BoardEntry in state.board.entries:
		rows.append("%d:%s:%s:%d" % [entry.id, entry.status, entry.contract_type(), entry.issuer_id])
	var cards: Array[String] = []
	for applicant: ApplicantData in PromotionsManager.applicants:
		cards.append("%d:%d" % [applicant.id, applicant.ask])
	out["opening"] = ",".join(opening)
	out["posted"] = state.board.entries.size() - posted_before
	out["board"] = ",".join(rows)
	out["applicants"] = ",".join(cards)
	out["bank"] = "%d/%d" % [int(state.bank_notes), int(state._day_expenses)]
	out["now"] = CampaignClock.now()
	_drop(state)
	return out


static func _case_salary_debit(res: Dictionary) -> void:
	var state: Variant = _state()
	var debit_minute: int = TrynnCalendar.first_weekday_minute(TrynnCalendar.START_YEAR,
		SALARY_MINUTE_MONTH, 8)
	await state.process_until(debit_minute - 1)
	TestFixtures.check(res, "debit_none_before", int(state.bank_notes) == 100,
		"bank %d at %d" % [int(state.bank_notes), CampaignClock.now()])
	var entry: BoardEntry = _open_entry(state)
	if entry != null:
		state.reject(entry.id)
	var open_at_debit: Array[int] = []
	var watcher: Callable = func(_notes: int) -> void:
		open_at_debit.append((state.board.available() as Array[BoardEntry]).size())
	state.money_changed.connect(watcher)
	var expected: int = SalarySystem.month_expenses(state.mercs)
	var before: int = int(state.bank_notes)
	var open_before: int = (state.board.available() as Array[BoardEntry]).size()
	await state.process_until(debit_minute)
	state.money_changed.disconnect(watcher)
	TestFixtures.check(res, "debit_amount", int(state.bank_notes) == before - expected,
		"bank %d expected %d" % [int(state.bank_notes), before - expected])
	TestFixtures.check(res, "debit_once", open_at_debit.size() == 1, "money_changed %d" % open_at_debit.size())
	var open_now: int = (state.board.available() as Array[BoardEntry]).size()
	var ordered: bool = not open_at_debit.is_empty() and open_at_debit[0] == open_before \
		and open_now <= _board_cap()
	TestFixtures.check(res, "debit_before_refill", ordered,
		"open %d, at debit %s, after %d" % [open_before, str(open_at_debit), open_now])
	var held: int = int(state.bank_notes)
	await state.process_until(debit_minute + CampaignClock.MINUTES_PER_HOUR)
	TestFixtures.check(res, "debit_not_twice", int(state.bank_notes) == held,
		"bank %d was %d" % [int(state.bank_notes), held])
	_drop(state)


static func _case_relays(res: Dictionary) -> void:
	var state: Variant = _state()
	var days: Array[int] = []
	var months: Array[String] = []
	state.day_changed.connect(func(day_index: int) -> void: days.append(day_index))
	state.month_changed.connect(func(year: int, month: int) -> void: months.append("%d/%d" % [year, month]))
	state.set_speed(ClockRunner.Speed.PLAY)
	var step: int = ClockRunner.AFTER_HOURS_STEPS[ClockRunner.Speed.PLAY]
	var next_day: int = (TrynnCalendar.day_index(CampaignClock.now()) + 1) * CampaignClock.MINUTES_PER_DAY
	await state.process_until(next_day - 2 * step)
	await state.clock.tick()
	TestFixtures.check(res, "relay_no_day_yet", days.is_empty(), "days %s" % str(days))
	await state.clock.tick()
	var today: int = TrynnCalendar.day_index(CampaignClock.now())
	TestFixtures.check(res, "relay_day", days.size() == 1 and days[0] == today, "days %s" % str(days))
	var month_start: int = TrynnCalendar.month_start_minute(TrynnCalendar.START_YEAR, SALARY_MINUTE_MONTH)
	await state.process_until(month_start - step)
	await state.clock.tick()
	var month_day: int = int(month_start / float(CampaignClock.MINUTES_PER_DAY))
	TestFixtures.check(res, "relay_month_day", days.size() == 2 and days[1] == month_day,
		"days %s" % str(days))
	TestFixtures.check(res, "relay_month", months.size() == 1 and months[0] == "212/%d" % SALARY_MINUTE_MONTH,
		"months %s" % str(months))
	_drop(state)


#hold_time and release_time reach the clock and relay its hold and returning speed signals; with no clock they do nothing.
static func _case_time_hold(res: Dictionary) -> void:
	var state: Variant = _state()
	var holds: Array[bool] = []
	state.time_hold_changed.connect(func(held: bool) -> void: holds.append(held))
	var resumes: Array[int] = []
	state.resume_speed_changed.connect(func(level: int) -> void: resumes.append(level))
	var screen := RefCounted.new()
	state.set_speed(ClockRunner.Speed.PLAY)
	state.hold_time(screen)
	TestFixtures.check(res, "time_hold_resume_speed", resumes == [ClockRunner.Speed.PLAY]
		and int(state.resume_speed()) == ClockRunner.Speed.PLAY,
		"resumes %s resume %d" % [str(resumes), int(state.resume_speed())])
	TestFixtures.check(res, "time_hold_pauses", bool(state.is_time_held())
		and int(state.clock.speed) == ClockRunner.Speed.PAUSE and holds == [true],
		"held %s speed %d holds %s" % [str(state.is_time_held()), int(state.clock.speed), str(holds)])
	state.release_time(screen)
	TestFixtures.check(res, "time_hold_restores", not bool(state.is_time_held())
		and int(state.clock.speed) == ClockRunner.Speed.PLAY and holds == [true, false],
		"held %s speed %d holds %s" % [str(state.is_time_held()), int(state.clock.speed), str(holds)])
	_drop(state)
	var bare: Variant = load(STATE_PATH).new()
	bare.hold_time(screen)
	TestFixtures.check(res, "time_hold_no_clock", not bool(bare.is_time_held()), "held with no clock")
	TestFixtures.check(res, "time_hold_no_clock_resume_speed", int(bare.resume_speed()) == ClockRunner.Speed.PAUSE,
		"resume %d" % int(bare.resume_speed()))
	bare.release_time(screen)
	bare.free()


static func _case_dispatch(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 2)
	TestFixtures.add_mercs(1, 1, state)
	var entry: BoardEntry = _nearest_foot_entry(state)
	var seat: int = entry.issuer_id
	IssuerOpinion._set_satisfaction(seat, MID_SAT)
	var mercs: Array[MercenaryData] = state.mercs
	var uids: Array[int] = _uids(state, 2)
	var contract_run: ActiveRun = _active_run(uids, 10)
	var before: int = int(state.bank_notes)
	var sent: bool = state.dispatch(entry.id, contract_run)
	TestFixtures.check(res, "dispatch_sent", sent, "dispatch returned %s" % str(sent))
	TestFixtures.check(res, "dispatch_cost", int(state.bank_notes) == before - 10,
		"bank %d was %d" % [int(state.bank_notes), before])
	TestFixtures.check(res, "dispatch_active", entry.status == BoardEntry.STATUS_ACTIVE,
		"status %s" % entry.status)
	var busy: Array[int] = state.busy_uids()
	TestFixtures.check(res, "dispatch_busy", busy.has(uids[0]) and busy.has(uids[1]), "busy %s" % str(busy))
	var status: Dictionary = state.merc_status(mercs[0])
	TestFixtures.check(res, "dispatch_status", int(status["status"]) == GuiTypes.MercStatus.CONTRACT,
		"status %d hours %.1f" % [int(status["status"]), float(status["hours_left"])])
	TestFixtures.check(res, "dispatch_twice", not state.dispatch(entry.id, _active_run(uids, 10)),
		"the same posting took a second team")
	var other: BoardEntry = _open_entry(state)
	var mixed: Array[int] = [uids[0], mercs[2].merc_uid]
	TestFixtures.check(res, "dispatch_busy_blocked", not state.dispatch(other.id, _active_run(mixed, 10)),
		"a busy merc was sent out again")
	var banked: int = int(state.bank_notes)
	var payroll: Array[int] = [0]
	var on_move: Callable = func(delta: int, reason: String) -> void:
		if reason == GameState.REASON_PAYROLL:
			payroll[0] += delta
	state.money_moved.connect(on_move)
	var cap: int = _settle_cap()
	var steps: int = await _settle(state, entry)
	state.money_moved.disconnect(on_move)
	var settled: bool = entry.status == BoardEntry.STATUS_SUCCEEDED \
		or entry.status == BoardEntry.STATUS_FAILED or entry.verdict == BoardEntry.STATUS_FAILED
	TestFixtures.check(res, "run_settled", settled and steps < cap,
		"status %s verdict %s steps %d" % [entry.status, entry.verdict, steps])
	TestFixtures.check(res, "run_dropped", (state.active_contracts as Dictionary).is_empty(),
		"active %d" % (state.active_contracts as Dictionary).size())
	var still_out: Array[String] = _still_out(state, uids, false)
	TestFixtures.check(res, "run_home", still_out.is_empty(), TestFixtures.detail(still_out, 2, "merc"))
	var reward: int = entry.contract.reward_notes if entry.verdict == BoardEntry.STATUS_SUCCEEDED else 0
	var expected: int = banked + reward + payroll[0]
	TestFixtures.check(res, "run_reward", int(state.bank_notes) == expected,
		"bank %d expected %d payroll %d verdict %s" % [int(state.bank_notes), expected, payroll[0], entry.verdict])
	var won: int = 1 if entry.verdict == BoardEntry.STATUS_SUCCEEDED else 0
	var lost: int = 1 if entry.verdict == BoardEntry.STATUS_FAILED else 0
	var want_sat: int = MID_SAT + won * SEAT_WIN - lost * SEAT_LOSS
	TestFixtures.check(res, "the settled verdict is written to the guild record and the issuer seat",
		GuildRecord.guild.successes == won and GuildRecord.guild.failures == lost
		and IssuerOpinion.satisfaction(seat) == want_sat,
		"verdict %s guild %d/%d seat %d want %d" % [entry.verdict, GuildRecord.guild.successes,
		GuildRecord.guild.failures, IssuerOpinion.satisfaction(seat), want_sat])
	_drop(state)


#A posting with a required Guide refuses an all Support team and takes one whose second member is the Guide.
static func _case_dispatch_roles(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 2)
	var entry: BoardEntry = _open_entry(state)
	entry.contract = entry.contract.duplicate() as ContractData
	var guide: Array[String] = ["Guide"]
	entry.contract.required_roles = guide
	var uids: Array[int] = _uids(state, 2)
	var plain: ActiveRun = _active_run(uids, 10)
	plain.team[0].role = ContractResultData.ROLE_LEADER
	plain.team[1].role = "Support"
	TestFixtures.check(res, "dispatch_required_refused", not state.dispatch(entry.id, plain),
		"an all Support team left without the Guide")
	var guided: ActiveRun = _active_run(uids, 10)
	guided.team[0].role = ContractResultData.ROLE_LEADER
	guided.team[1].role = "Guide"
	var sent: bool = state.dispatch(entry.id, guided)
	TestFixtures.check(res, "dispatch_required_met", sent, "dispatch returned %s" % str(sent))
	_drop(state)


#A merc's dispatch rule refuses a send under its odds before any money moves.
static func _case_dispatch_gate(res: Dictionary) -> void:
	DispatchGateCases.run(res)
	var state: Variant = _state()
	_top_up(state, 2)
	DispatchGateCases.run_state(res, state, _nearest_foot_entry(state), _uids(state, 2), FARE)
	_drop(state)


#A rejected posting leaves the board and cools its type; a story posting stays listed as Rejected until the calendar
#month it closed in ends and goes back to the pool dearer.
static func _case_reject(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 2)
	var entry: BoardEntry = _open_entry(state)
	var pool_before: int = state.board.pool.entries.size()
	var type_name: String = entry.contract_type()
	var dropped: bool = state.reject(entry.id)
	TestFixtures.check(res, "reject_returns", dropped, "reject returned %s" % str(dropped))
	TestFixtures.check(res, "reject_removes", _view(state, entry.id) == null and state.board.entry(entry.id) == null,
		"the rejected posting is still listed")
	TestFixtures.check(res, "reject_pool_untouched", state.board.pool.entries.size() == pool_before,
		"pool %d to %d" % [pool_before, state.board.pool.entries.size()])
	TestFixtures.check(res, "reject_cools_type", is_equal_approx(state.board.cooldown_of(type_name), 1.0),
		"cooldown %f" % state.board.cooldown_of(type_name))
	TestFixtures.check(res, "reject_twice", not state.reject(entry.id),
		"a posting was rejected twice")
	var story: BoardEntry = _open_entry(state)
	story.story = true
	pool_before = state.board.pool.entries.size()
	state.reject(story.id)
	var view: ContractView = _view(state, story.id)
	TestFixtures.check(res, "reject_story_listed",
		view != null and view.status == GuiTypes.ContractStatus.REJECTED,
		"the rejected story posting left the list")
	TestFixtures.check(res, "reject_story_stamps_closed",
		story.closed_minute >= 0 and view != null and view.closed_minute == story.closed_minute,
		"closed %d" % story.closed_minute)
	var back: BoardEntry = state.board.pool.entries.back() if not state.board.pool.entries.is_empty() else null
	TestFixtures.check(res, "reject_story_repooled",
		state.board.pool.entries.size() == pool_before + 1 and back != null and back.reject_count == 1 and back.story,
		"pool %d to %d" % [pool_before, state.board.pool.entries.size()])
	await state.process_until(TrynnCalendar.next_month_start(CampaignClock.now()))
	TestFixtures.check(res, "reject_story_drops_next_month", _view(state, story.id) == null,
		"the rejected story posting outlived its month")
	_drop(state)


#A win adds 10 to the issuer seat (none in the red) and a loss takes 15, each counted on the guild and group
#records; a reject leaves three quarters of the seat and records nothing.
static func _case_standing(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _open_entry(state)
	var seat: int = entry.issuer_id
	var now: int = CampaignClock.now()
	var bank: int = int(state.bank_notes)
	IssuerOpinion._set_satisfaction(seat, MID_SAT)
	state._record_standing(entry, BoardEntry.STATUS_SUCCEEDED, now)
	TestFixtures.check(res, "a win adds a guild and a group success and 10 to the issuer seat",
		_tally(seat) == [1, 0, 1, 0] and IssuerOpinion.satisfaction(seat) == MID_SAT + SEAT_WIN, _standing(seat))
	state.bank_notes = RED_BANK
	state._record_standing(entry, BoardEntry.STATUS_SUCCEEDED, now)
	state.bank_notes = bank
	TestFixtures.check(res, "a win in the red counts on both records but leaves the issuer seat",
		_tally(seat) == [2, 0, 2, 0] and IssuerOpinion.satisfaction(seat) == MID_SAT + SEAT_WIN, _standing(seat))
	state._record_standing(entry, BoardEntry.STATUS_FAILED, now)
	TestFixtures.check(res, "a loss adds a guild and a group failure and takes 15 from the issuer seat",
		_tally(seat) == [2, 1, 2, 1] and IssuerOpinion.satisfaction(seat) == MID_SAT + SEAT_WIN - SEAT_LOSS,
		_standing(seat))
	state._record_standing(entry, BoardEntry.STATUS_EXPIRED, now)
	TestFixtures.check(res, "a verdict that is neither a win nor a loss records nothing",
		_tally(seat) == [2, 1, 2, 1] and IssuerOpinion.satisfaction(seat) == MID_SAT + SEAT_WIN - SEAT_LOSS,
		_standing(seat))
	IssuerOpinion._set_satisfaction(seat, REJECT_SAT)
	var dropped: bool = state.reject(entry.id)
	TestFixtures.check(res, "a reject leaves three quarters of the issuer seat and records nothing",
		dropped and _tally(seat) == [2, 1, 2, 1] and IssuerOpinion.satisfaction(seat) == REJECTED_SAT,
		_standing(seat))
	_drop(state)


#Standing is judged after the reward lands: a win paying 50 settled from a bank of -20 is no win in the red.
static func _case_red_settle(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _open_entry(state)
	var seat: int = entry.issuer_id
	IssuerOpinion._set_satisfaction(seat, MID_SAT)
	var team: Array[MercenaryData] = [(state.mercs as Array[MercenaryData])[0]]
	var scheduler: ContractScheduler = state.board.activate(entry.id, team, 0, CampaignClock.now(), Callable())
	scheduler.phase = ContractScheduler.Phase.DONE
	scheduler.run.verdict = BoardEntry.STATUS_SUCCEEDED
	scheduler.run.reward_paid = SETTLE_REWARD
	state.bank_notes = SETTLE_BANK
	state._clock_depth += 1
	state._settle(entry)
	state._clock_depth -= 1
	TestFixtures.check(res, "a win whose reward lifts the bank out of the red adds 10 to the issuer seat",
		entry.verdict == BoardEntry.STATUS_SUCCEEDED and _tally(seat) == [1, 0, 1, 0]
		and IssuerOpinion.satisfaction(seat) == MID_SAT + SEAT_WIN,
		"%s verdict %s bank %d" % [_standing(seat), entry.verdict, int(state.bank_notes)])
	_drop(state)


#A settled run feeds the global mishap tally: a clean win grows it, a run whose mishap fired zeroes it.
static func _case_mishap_settle(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _open_entry(state)
	var team: Array[MercenaryData] = [(state.mercs as Array[MercenaryData])[0]]
	var scheduler: ContractScheduler = state.board.activate(entry.id, team, 0, CampaignClock.now(), Callable())
	var scenario_run: ContractRun = scheduler.run
	scheduler.phase = ContractScheduler.Phase.DONE
	scenario_run.verdict = BoardEntry.STATUS_SUCCEEDED
	scenario_run.mishap_fired = false
	team[0].stats["luck"] = 0.0
	state._clock_depth += 1
	state._settle(entry)
	state._clock_depth -= 1
	TestFixtures.check(res, "a clean win grows the mishap tally by the step and the streak",
		MishapTally.clean_streak == 1 and absf(MishapTally.accrued - 3.3) < 0.001
		and scenario_run.log_lines.has("MISHAP TALLY: clean -> accrued 3.3, streak 1"),
		"accrued %.2f streak %d" % [MishapTally.accrued, MishapTally.clean_streak])
	_drop(state)
	state = _state()
	_top_up(state, 4)
	var fired: BoardEntry = _pool_entry(state)
	var uids: Array[int] = _uids(state, 2)
	MishapTally.accrued = 50.0
	MishapTally.clean_streak = 3
	MishapRoller.forced_d100 = 1
	if fired != null:
		fired.mode_minutes = {} #Measured minutes win over distance_km
		fired.distance_km = LATE_KM
	var sent: bool = fired != null and state.dispatch(fired.id, _active_run(uids, 10))
	MishapRoller.forced_d100 = -1
	var fired_run: ContractRun = fired.scheduler.run if sent and fired.scheduler != null else null
	if fired_run != null:
		await _settle(state, fired)
	TestFixtures.check(res, "a run whose mishap fired zeroes the mishap tally",
		fired_run != null and fired_run.mishap_fired and MishapTally.accrued == 0.0 and MishapTally.clean_streak == 0,
		"sent %s mishaps %s verdict %s accrued %.2f streak %d" % [str(sent),
		"none" if fired == null else str(fired.contract.rolled_mishaps), "none" if fired == null else fired.verdict,
		MishapTally.accrued, MishapTally.clean_streak])
	_drop(state)
	MishapTally.reset()


#An open travelling posting whose mishap pool holds Tavern Brawl; the first travelling one is given it if none does.
static func _pool_entry(state: Variant) -> BoardEntry:
	var open: Array[BoardEntry] = state.board.available()
	var fallback: BoardEntry = null
	for item: BoardEntry in open:
		if item.contract == null or item.contract.local:
			continue
		if item.contract.mishap_pool.has("Tavern Brawl"):
			return item
		if fallback == null:
			fallback = item
	if fallback != null:
		fallback.contract.mishap_pool.assign(["Tavern Brawl"])
	return fallback


#Guild successes and failures, then those of the seat's issuer group.
static func _tally(seat: int) -> Array:
	var group: GuildRecord = IssuerOpinion.group_record(IssuerOpinion.group_of(seat))
	return [GuildRecord.guild.successes, GuildRecord.guild.failures, group.successes, group.failures]


static func _standing(seat: int) -> String:
	return "guild and group %s seat %d" % [str(_tally(seat)), IssuerOpinion.satisfaction(seat)]


#A posting a dispatch could not take is struck off; an active one is never discarded.
static func _case_discard(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 3)
	var entry: BoardEntry = _open_entry(state)
	var before: int = (state.board.entries as Array[BoardEntry]).size()
	var gone: bool = state.discard(entry.id)
	TestFixtures.check(res, "discard_removes",
		gone and (state.board.entries as Array[BoardEntry]).size() == before - 1
		and state.board.entry(entry.id) == null,
		"entries %d of %d" % [(state.board.entries as Array[BoardEntry]).size(), before - 1])
	var listed: bool = _view(state, entry.id) != null
	TestFixtures.check(res, "discard_unlists", not listed,
		"the discarded posting is still listed")
	TestFixtures.check(res, "discard_unknown", not state.discard(entry.id),
		"a missing posting was discarded")
	var second: BoardEntry = _open_entry(state)
	var uids: Array[int] = _uids(state, 2)
	var sent: bool = state.dispatch(second.id, _active_run(uids, 0))
	TestFixtures.check(res, "discard_setup_dispatch", sent, "the test dispatch failed")
	TestFixtures.check(res, "discard_refuses_active", not state.discard(second.id),
		"an active posting was discarded")
	var third: BoardEntry = _open_entry(state)
	third.status = BoardEntry.STATUS_SUCCEEDED
	third.closed_minute = -1
	state.refresh_views()
	var unstamped: bool = _view(state, third.id) != null
	TestFixtures.check(res, "discard_unstamped_unlisted", not unstamped,
		"a closed posting with no closed_minute stayed listed")
	TestFixtures.check(res, "discard_refuses_settled", not state.discard(third.id),
		"a settled posting was discarded")
	_drop(state)


#A dispatch at 23:00 waits in the tavern: the money and the crew are committed, nobody leaves.
static func _case_night_queue(res: Dictionary) -> void:
	var state: Variant = _state()
	await state.process_until(TrynnCalendar.START_MINUTE + NIGHT_SHIFT)
	var entry: BoardEntry = _open_entry(state)
	var mercs: Array[MercenaryData] = state.mercs
	var uids: Array[int] = _uids(state, 2)
	var before: int = int(state.bank_notes)
	var contract_run: ActiveRun = _active_run(uids, 20)
	var sent: bool = state.dispatch(entry.id, contract_run)
	TestFixtures.check(res, "night_queued", sent, "dispatch returned %s" % str(sent))
	TestFixtures.check(res, "night_cost", int(state.bank_notes) == before - 20,
		"bank %d was %d" % [int(state.bank_notes), before])
	TestFixtures.check(res, "night_entry_active", entry.status == BoardEntry.STATUS_ACTIVE
		and entry.scheduler == null, "status %s" % entry.status)
	var queued: Dictionary = state.queued
	var active: Dictionary = state.active_contracts
	TestFixtures.check(res, "night_tracked", queued.has(entry.id) and active.has(entry.id),
		"queued %d active %d" % [queued.size(), active.size()])
	var wake: int = ContractScheduler.next_wake_minute(CampaignClock.now())
	TestFixtures.check(res, "night_depart_minute", contract_run.depart_minute == wake,
		"depart %d wake %d" % [contract_run.depart_minute, wake])
	var busy: Array[int] = state.busy_uids()
	TestFixtures.check(res, "night_busy", busy.has(uids[0]) and busy.has(uids[1]),
		"busy %s" % str(busy))
	TestFixtures.check(res, "night_not_on_contract",
		not mercs[0].on_contract and not mercs[1].on_contract, "the queued team left early")
	var waiting: Array[String] = []
	for uid: int in uids:
		var status: Dictionary = state.merc_status(state.merc_by_uid(uid))
		if int(status["status"]) != GuiTypes.MercStatus.PREPARING:
			waiting.append("%d status %d" % [uid, int(status["status"])])
		if not is_equal_approx(float(status["hours_left"]), QUEUE_HOURS):
			waiting.append("%d hours %.2f" % [uid, float(status["hours_left"])])
	TestFixtures.check(res, "night_status", waiting.is_empty(),
		TestFixtures.detail(waiting, 4, "merc"))
	var views: Array[String] = []
	for view: MercView in (state.roster as Array[MercView]):
		if uids.has(view.uid) and view.status != GuiTypes.MercStatus.PREPARING:
			views.append("%s %d" % [view.name, view.status])
	TestFixtures.check(res, "night_views", views.is_empty(), TestFixtures.detail(views, 4, "merc"))
	TestFixtures.check(res, "night_twice", not state.dispatch(entry.id, _active_run(uids, 20)),
		"a queued posting took a second team")
	TestFixtures.check(res, "night_reject", not state.reject(entry.id),
		"a queued posting was rejected")
	_drop(state)


#The queue is called off before 6:00; a team already on the road is not.
static func _case_night_cancel(res: Dictionary) -> void:
	var state: Variant = _state()
	await state.process_until(TrynnCalendar.START_MINUTE + NIGHT_SHIFT)
	var entry: BoardEntry = _open_entry(state)
	var uids: Array[int] = _uids(state, 2)
	var before: int = int(state.bank_notes)
	state.dispatch(entry.id, _active_run(uids, 20))
	var cancelled: bool = state.cancel_dispatch(entry.id)
	TestFixtures.check(res, "cancel_returns", cancelled, "cancel returned %s" % str(cancelled))
	TestFixtures.check(res, "cancel_refund", int(state.bank_notes) == before,
		"bank %d was %d" % [int(state.bank_notes), before])
	TestFixtures.check(res, "cancel_reopens", entry.is_open(), "status %s" % entry.status)
	var queued: Dictionary = state.queued
	var active: Dictionary = state.active_contracts
	TestFixtures.check(res, "cancel_clears", queued.is_empty() and active.is_empty(),
		"queued %d active %d" % [queued.size(), active.size()])
	var stuck: Array[String] = []
	for uid: int in uids:
		var status: Dictionary = state.merc_status(state.merc_by_uid(uid))
		if int(status["status"]) != GuiTypes.MercStatus.AVAILABLE:
			stuck.append("%d status %d" % [uid, int(status["status"])])
	TestFixtures.check(res, "cancel_frees", stuck.is_empty(), TestFixtures.detail(stuck, 4, "merc"))
	TestFixtures.check(res, "cancel_twice", not state.cancel_dispatch(entry.id),
		"a posting was called off twice")
	_drop(state)
	var day: Variant = _state()
	var day_entry: BoardEntry = _open_entry(day)
	var day_uid: int = (day.mercs as Array[MercenaryData])[0].merc_uid
	var road: bool = day.dispatch(day_entry.id, _active_run([day_uid], 10))
	TestFixtures.check(res, "cancel_on_the_road", road and not day.cancel_dispatch(day_entry.id)
		and day_entry.status == BoardEntry.STATUS_ACTIVE,
		"sent %s status %s" % [str(road), day_entry.status])
	_drop(day)


#6:00: the queued team leaves, the posting never expires overnight and the run settles as usual.
static func _case_night_departs(res: Dictionary) -> void:
	var state: Variant = _state()
	await state.process_until(TrynnCalendar.START_MINUTE + NIGHT_SHIFT)
	var entry: BoardEntry = _open_entry(state)
	entry.expires_minute = CampaignClock.now() + 3 * CampaignClock.MINUTES_PER_HOUR
	var mercs: Array[MercenaryData] = state.mercs
	var uids: Array[int] = _uids(state, 2)
	var contract_run: ActiveRun = _active_run(uids, 20)
	state.dispatch(entry.id, contract_run)
	var queued_line: String = entry.log_lines[0] if not entry.log_lines.is_empty() else ""
	await state.process_until(TrynnCalendar.START_MINUTE + CampaignClock.MINUTES_PER_DAY)
	TestFixtures.check(res, "depart_active", entry.status == BoardEntry.STATUS_ACTIVE
		and entry.scheduler != null, "status %s" % entry.status)
	TestFixtures.check(res, "depart_queue_empty", (state.queued as Dictionary).is_empty(),
		"queued %d" % (state.queued as Dictionary).size())
	TestFixtures.check(res, "depart_on_contract", mercs[0].on_contract and mercs[1].on_contract,
		"the team never left")
	var travel: int = int(Reachability.base_minutes("foot", entry.distance_km))
	var due: int = contract_run.depart_minute + travel
	var moved: bool = entry.scheduler != null and (entry.scheduler.next_minute == due
		or (entry.scheduler.phase != ContractScheduler.Phase.DONE
		and not entry.log_lines.is_empty() and entry.log_lines[0] == queued_line))
	TestFixtures.check(res, "depart_travel", moved, "next %d expected %d" %
		[entry.scheduler.next_minute if entry.scheduler != null else -1, due])
	TestFixtures.check(res, "depart_keeps_line", not entry.log_lines.is_empty()
		and entry.log_lines[0] == queued_line,
		"first line %s" % (entry.log_lines[0] if not entry.log_lines.is_empty() else "none"))
	var cap: int = _settle_cap()
	var steps: int = await _settle(state, entry)
	TestFixtures.check(res, "depart_settled", steps < cap
		and (state.active_contracts as Dictionary).is_empty(),
		"status %s steps %d active %d" % [entry.status, steps,
		(state.active_contracts as Dictionary).size()])
	var still_out: Array[String] = _still_out(state, uids, true)
	TestFixtures.check(res, "depart_home", still_out.is_empty(),
		TestFixtures.detail(still_out, 2, "merc"))
	_drop(state)


#At 23:00 a dispatch waits for the 6:00 departure: one whose deadline that departure misses is refused and spends
#nothing, one it still makes queues as before.
static func _case_night_refusal(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 2)
	await state.process_until(TrynnCalendar.START_MINUTE + NIGHT_SHIFT)
	var open: Array[BoardEntry] = state.board.available()
	TestFixtures.check(res, "two postings are open at 23:00 for the night refusal", open.size() >= 2,
		"open %d" % open.size())
	if open.size() < 2:
		_drop(state)
		return
	var missed: BoardEntry = open[0]
	var met: BoardEntry = open[1]
	var wake: int = ContractScheduler.next_wake_minute(CampaignClock.now())
	for item: BoardEntry in [missed, met]: item.mode_minutes = {} #_foot_deadline reads base_minutes: km fallback
	missed.deadline_minute = _foot_deadline(missed, wake) - 1
	met.deadline_minute = _foot_deadline(met, wake)
	var uids: Array[int] = _uids(state, 1)
	var before: int = int(state.bank_notes)
	var refused: bool = not state.dispatch(missed.id, _active_run(uids, FARE))
	TestFixtures.check(res, "a night dispatch whose 6:00 departure misses the deadline is refused",
		refused and missed.is_open() and not (state.queued as Dictionary).has(missed.id),
		"refused %s status %s" % [str(refused), missed.status])
	var busy: Array[int] = state.busy_uids()
	TestFixtures.check(res, "the refused night dispatch spends nothing and holds nobody",
		int(state.bank_notes) == before and busy.is_empty() and (state.active_contracts as Dictionary).is_empty(),
		"bank %d was %d busy %s" % [int(state.bank_notes), before, str(busy)])
	var queued: bool = state.dispatch(met.id, _active_run(uids, FARE))
	TestFixtures.check(res, "a night dispatch the 6:00 departure still brings in on time queues as before",
		queued and (state.queued as Dictionary).has(met.id) and int(state.bank_notes) == before - FARE,
		"queued %s bank %d was %d" % [str(queued), int(state.bank_notes), before])
	_drop(state)


#The last deadline a walking party that leaves at depart still makes.
static func _foot_deadline(entry: BoardEntry, depart: int) -> int:
	var walk: int = Reachability.base_minutes(Reachability.FOOT, entry.distance_km)
	return Reachability.arrival_minute(depart, walk) + Reachability.completion_minutes(entry)


#A posting no venture brings in by its deadline leaves the board at the next sweep with one expired notice.
static func _case_sweep_expired(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _open_entry(state)
	var now: int = CampaignClock.now()
	var warned_before: int = NotificationCenter.rows_of(NotificationData.TYPE_EXPIRY_WARNING, entry.id).size()
	entry.deadline_minute = now + TIGHT_MINUTES
	#A clock pass sweeps only when something is due; an expiry a day and a minute out puts its warning at now + 1.
	entry.expires_minute = now + 1 + Reachability.WARNING_MINUTES
	await state.process_until(now + 1)
	TestFixtures.check(res, "a posting no venture brings in by its deadline expires at the next sweep",
		entry.status == BoardEntry.STATUS_EXPIRED and entry.expires_minute == now + 1
		and entry.closed_minute == now + 1,
		"status %s expires %d closed %d now %d" % [entry.status, entry.expires_minute, entry.closed_minute, now])
	var gone: Array[NotificationData] = NotificationCenter.rows_of(NotificationData.TYPE_EXPIRED, entry.id)
	var row: NotificationData = gone[0] if gone.size() == 1 else null
	TestFixtures.check(res, "its expiry pushes one posting expired notice with its name, difficulty and reward",
		_snap_of(row, state, entry) and row.kind == state.POSTING_NOTICE_KIND
		and row.urgency == NotificationData.Urgency.INFORMATIONAL,
		"rows %d %s" % [gone.size(), _row_text(row)])
	var warned: int = NotificationCenter.rows_of(NotificationData.TYPE_EXPIRY_WARNING, entry.id).size()
	TestFixtures.check(res, "a posting that goes out of reach at the sweep is never warned",
		warned_before == 0 and warned == 0, "warnings %d before %d" % [warned, warned_before])
	_drop(state)


#A departure re-price five points or more under the shown odds raises one Odds Dropped notice.
static func _case_odds_drop(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _open_entry(state)
	if entry == null:
		TestFixtures.check(res, "a departure drop raises one Odds Dropped notice", false, "no open posting")
		_drop(state)
		return
	var before: int = NotificationCenter.rows_of(NotificationData.TYPE_ODDS_DROPPED, entry.id).size()
	var scenario_run := ContractRun.new()
	scenario_run.shown_odds = 80
	scenario_run.depart_odds = 60
	state._push_odds_drop(entry, scenario_run)
	var dropped: int = NotificationCenter.rows_of(NotificationData.TYPE_ODDS_DROPPED, entry.id).size()
	scenario_run.depart_odds = 78
	state._push_odds_drop(entry, scenario_run)
	var small: int = NotificationCenter.rows_of(NotificationData.TYPE_ODDS_DROPPED, entry.id).size()
	TestFixtures.check(res, "a departure drop raises one Odds Dropped notice",
		dropped == before + 1 and small == dropped, "rows %d -> %d -> %d" % [before, dropped, small])
	_drop(state)


#A posting inside its last day is warned once across two sweeps, then expires on its minute.
static func _case_sweep_warning(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _open_entry(state)
	var now: int = CampaignClock.now()
	var warned_before: int = NotificationCenter.rows_of(NotificationData.TYPE_EXPIRY_WARNING, entry.id).size()
	var expires: int = now + LAST_DAY_HOURS * CampaignClock.MINUTES_PER_HOUR
	entry.deadline_minute += FAR_DAYS * CampaignClock.MINUTES_PER_DAY
	entry.expires_minute = expires
	state._expire_postings(now)
	state._expire_postings(now)
	var warned: Array[NotificationData] = NotificationCenter.rows_of(NotificationData.TYPE_EXPIRY_WARNING, entry.id)
	var row: NotificationData = warned[0] if warned.size() == 1 else null
	TestFixtures.check(res, "a posting 23 hours from expiry is warned once across two sweeps",
		warned_before == 0 and warned.size() == 1 and entry.reach_warned and entry.is_open()
		and entry.expires_minute == expires,
		"rows %d before %d status %s expires %d want %d" % [warned.size(), warned_before, entry.status,
		entry.expires_minute, expires])
	TestFixtures.check(res, "the warning names the posting and carries its difficulty and reward",
		_snap_of(row, state, entry) and row.kind == state.POSTING_NOTICE_KIND
		and row.urgency == NotificationData.Urgency.IMPORTANT, _row_text(row))
	await state.process_until(expires)
	var gone: Array[NotificationData] = NotificationCenter.rows_of(NotificationData.TYPE_EXPIRED, entry.id)
	var later: int = NotificationCenter.rows_of(NotificationData.TYPE_EXPIRY_WARNING, entry.id).size()
	TestFixtures.check(res, "it expires on its minute with one expired notice and no second warning",
		entry.status == BoardEntry.STATUS_EXPIRED and entry.closed_minute == expires and gone.size() == 1
		and later == 1 and _snap_of(gone[0], state, entry),
		"status %s closed %d expired rows %d warnings %d" % [entry.status, entry.closed_minute, gone.size(), later])
	_drop(state)


#A campaign posting rolled inside its last day is swept as it posts: it stays open with one warning already pushed.
static func _case_campaign_sweep(res: Dictionary) -> void:
	var cfg: ContractConfig = ContractLibrary.config()
	var min_hours: int = cfg.board_expiry_min_hours
	var max_hours: int = cfg.board_expiry_max_hours
	var state: Variant = _state()
	cfg.board_expiry_min_hours = LAST_DAY_HOURS
	cfg.board_expiry_max_hours = LAST_DAY_HOURS
	var military: Array[String] = ["Military"]
	var anywhere: Array[String] = []
	var contract: ContractData = ContractGenerator.generate_for(military, anywhere, 0.5, 5.0)
	var entry: BoardEntry = state.post_campaign_contract(contract, 1, true)
	var warned: Array[NotificationData] = []
	if entry != null:
		warned = NotificationCenter.rows_of(NotificationData.TYPE_EXPIRY_WARNING, entry.id)
	var row: NotificationData = warned[0] if warned.size() == 1 else null
	TestFixtures.check(res, "a campaign posting inside its last day stays open and is warned once as it posts",
		entry != null and entry.is_open() and entry.reach_warned and warned.size() == 1,
		"status %s warned %s rows %d hours left %.1f" % [entry.status if entry != null else "none",
		str(entry.reach_warned if entry != null else false), warned.size(),
		entry.hours_left(CampaignClock.now()) if entry != null else -1.0])
	TestFixtures.check(res, "the campaign posting's warning names it and carries the posting kind",
		entry != null and _snap_of(row, state, entry) and row.kind == state.POSTING_NOTICE_KIND, _row_text(row))
	cfg.board_expiry_min_hours = min_hours
	cfg.board_expiry_max_hours = max_hours
	_drop(state)


#True when the notice row carries the posting's name, difficulty and reward.
static func _snap_of(row: NotificationData, state: Variant, entry: BoardEntry) -> bool:
	if row == null or entry.contract == null:
		return false
	return row.name_text() == String(state.entry_name(entry)) \
		and is_equal_approx(float(row.snap.get("difficulty", -1.0)), entry.contract.difficulty) \
		and int(row.snap.get("reward", -1)) == entry.contract.reward_notes


static func _row_text(row: NotificationData) -> String:
	if row == null:
		return "no row"
	return "%s | %s | %s | urgency %d" % [row.name_text(), str(row.snap), row.kind, row.urgency]


#A team that reaches the job after its deadline fails there before any event: nothing is paid, the log says
#LATE and the loss is written to the guild record and the issuer seat.
static func _case_late_arrival(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _open_entry(state)
	var seat: int = entry.issuer_id
	IssuerOpinion._set_satisfaction(seat, MID_SAT)
	entry.deadline_minute += FAR_DAYS * CampaignClock.MINUTES_PER_DAY
	entry.mode_minutes = {} #Measured minutes win over distance_km
	entry.distance_km = LATE_KM
	var uids: Array[int] = _uids(state, 1)
	var sent: bool = state.dispatch(entry.id, _active_run(uids, FARE))
	var contract_run: ContractRun = entry.scheduler.run if sent and entry.scheduler != null else null
	if contract_run != null:
		contract_run.deadline_minute = CampaignClock.now() + 1
	var banked: int = int(state.bank_notes)
	var steps: int = await _settle(state, entry)
	TestFixtures.check(res, "a run that arrives after its deadline settles Failed",
		contract_run != null and entry.status == BoardEntry.STATUS_FAILED
		and entry.verdict == BoardEntry.STATUS_FAILED and steps < _settle_cap(),
		"sent %s status %s verdict %s steps %d" % [str(sent), entry.status, entry.verdict, steps])
	TestFixtures.check(res, "the late run fails on arrival before any event",
		contract_run != null and contract_run.outcomes.is_empty()
		and contract_run.failed_event == ContractManager.LATE_EVENT,
		"outcomes %d failed %s" % [contract_run.outcomes.size() if contract_run != null else -1,
		contract_run.failed_event if contract_run != null else "no run"])
	var late_lines: int = TestFixtures.count_lines(entry.log_lines, "LATE:")
	TestFixtures.check(res, "the late run pays nothing and its log carries one LATE line",
		contract_run != null and contract_run.reward_paid == 0 and int(state.bank_notes) == banked
		and late_lines == 1,
		"reward %d bank %d was %d late lines %d" % [contract_run.reward_paid if contract_run != null else -1,
		int(state.bank_notes), banked, late_lines])
	TestFixtures.check(res, "the late loss adds a guild failure and takes 15 from the issuer seat",
		GuildRecord.guild.successes == 0 and GuildRecord.guild.failures == 1
		and IssuerOpinion.satisfaction(seat) == MID_SAT - SEAT_LOSS, _standing(seat))
	_drop(state)
	state = _state()
	_top_up(state, 4)
	for item: BoardEntry in state.board.available(): item.deadline_minute += FAR_DAYS * CampaignClock.MINUTES_PER_DAY
	for item: BoardEntry in state.board.available(): item.mode_minutes = {"caravan": 777}
	for item: BoardEntry in state.board.available(): item.resolved_location = null
	entry = _pool_entry(state)
	var trip: ActiveRun = _active_run(_uids(state, 1), FARE)
	trip.travel_mode = "caravan"
	sent = entry != null and state.dispatch(entry.id, trip)
	var minutes: int = entry.scheduler.travel_minutes if sent and entry.scheduler != null else -1
	TestFixtures.check(res, "a travelling posting's measured caravan minutes reach the scheduler",
		minutes == 777, "sent %s travel_minutes %d" % [str(sent), minutes])
	_drop(state)


#One caravan dispatch of a two merc team over TEAM_KM, the first merc holding a land travel modifier of discount, with
#bank notes in hand; a run with home set also comes home by caravan on a second side of fare, else it walks home on the
#walking fare. The run holds the fare the team bills at, as the dispatch window builds it, or the bare fare when billed is
#false. Then the run is called off. Returns the bare and built fare of one caravan side, the walking fare, what the run
#paid, the ledger label, the fare left on the run and the refund.
static func _caravan_sale(discount: float, bank: int, home: bool = false, billed: bool = true) -> Dictionary:
	var state: Variant = _state()
	_top_up(state, 4)
	for item: BoardEntry in state.board.available():
		item.deadline_minute += FAR_DAYS * CampaignClock.MINUTES_PER_DAY
		item.mode_minutes = {"caravan": 777}
		item.resolved_location = null
	var entry: BoardEntry = _pool_entry(state)
	entry.distance_km = TEAM_KM
	var uids: Array[int] = _uids(state, START_ROSTER)
	var team: Array[MercenaryData] = []
	for uid: int in uids:
		team.append(state.merc_by_uid(uid) as MercenaryData)
	if discount != 0.0:
		team[0].cost_modifiers["land_travel"] = discount
	var mode: Dictionary = GuiTypes.travel_mode(CARAVAN)
	var merc_min: int = maxi(1, entry.merc_min)
	var bare: int = DispatchLogic.travel_cost(mode, uids.size(), merc_min, TEAM_KM)
	var built: int = DispatchLogic.travel_cost(mode, uids.size(), merc_min, TEAM_KM, -1, team) if billed else bare
	var walk: int = DispatchLogic.travel_cost(GuiTypes.travel_mode(Reachability.FOOT), uids.size(), merc_min, TEAM_KM)
	var trip: ActiveRun = _active_run(uids, built + (built if home else walk))
	trip.travel_mode = CARAVAN
	if home:
		trip.return_mode = CARAVAN
	var rec: MoneyLog = MoneyLog.new()
	state.money_logged.connect(rec.on_money)
	state.bank_notes = bank
	var sent: bool = state.dispatch(entry.id, trip)
	var out: Dictionary = {"sent": sent, "bare": bare, "built": built, "walk": walk, "spent": bank - int(state.bank_notes),
		"fare": trip.travel_cost, "label": "", "refund": 0, "rows": rec.rows.size()}
	if sent:
		out["label"] = String(rec.rows[0]["label"])
		state._travel_money(trip, entry.distance_km, true)
		out["refund"] = int(rec.rows[rec.rows.size() - 1]["delta"])
	_drop(state)
	return out


#A team holding a land travel discount pays the fare it is built at, once: the bank must cover that fare, the ledger row
#names the saving, and calling the run off hands back what was paid. A team without a discount, or a run built at the
#bare fare, pays the fare the run holds and names no saving.
static func _case_team_fare(res: Dictionary) -> void:
	var plain: Dictionary = _caravan_sale(0.0, TEAM_BANK)
	var cut: Dictionary = _caravan_sale(TEAM_CUT, TEAM_BANK)
	var exact: Dictionary = _caravan_sale(TEAM_CUT, TEAM_PAID)
	var short: Dictionary = _caravan_sale(TEAM_CUT, TEAM_PAID - 1)
	var label: String = "Travel - Caravan (x%d)" % START_ROSTER
	var walk: int = int(plain["walk"])
	TestFixtures.check(res, "a team without a price modifier pays the fare the run was built with",
		bool(plain["sent"]) and int(plain["spent"]) == TEAM_BASE + walk and int(plain["fare"]) == TEAM_BASE + walk
		and String(plain["label"]) == label and int(plain["refund"]) == TEAM_BASE + walk, str(plain))
	TestFixtures.check(res, "the caravan fare over the pinned km is billed bare and at a land travel discount",
		int(cut["bare"]) == TEAM_BASE and int(cut["built"]) == TEAM_PAID,
		"bare %d want %d, built %d want %d" % [int(cut["bare"]), TEAM_BASE, int(cut["built"]), TEAM_PAID])
	TestFixtures.check(res, "a team holding a land travel discount pays the fare it is built at, taken off once",
		bool(cut["sent"]) and int(cut["spent"]) == TEAM_PAID + walk and int(cut["fare"]) == TEAM_PAID + walk, str(cut))
	TestFixtures.check(res, "the ledger row of a discounted fare names the saving",
		String(cut["label"]) == label + " (fare -%d)" % (TEAM_BASE - TEAM_PAID), str(cut["label"]))
	TestFixtures.check(res, "calling a discounted run off hands back what it paid",
		int(cut["refund"]) == TEAM_PAID + walk, "refund %d" % int(cut["refund"]))
	TestFixtures.check(res, "the discounted fare is the one the bank must cover",
		bool(exact["sent"]) and int(exact["spent"]) == TEAM_PAID + walk and not bool(short["sent"])
		and int(short["fare"]) == TEAM_PAID + walk and int(short["spent"]) == 0 and int(short["rows"]) == 0,
		"exact %s short %s fare %d" % [str(exact["sent"]), str(short["sent"]), int(short["fare"])])
	var bare_run: Dictionary = _caravan_sale(TEAM_CUT, TEAM_BANK, false, false)
	TestFixtures.check(res, "a run built at the bare fare pays the bare fare and names no saving",
		bool(bare_run["sent"]) and int(bare_run["spent"]) == TEAM_BASE + walk and String(bare_run["label"]) == label,
		str(bare_run))
	var round_trip: Dictionary = _caravan_sale(TEAM_CUT, TEAM_BANK, true)
	var saved: int = 2 * (TEAM_BASE - TEAM_PAID)
	TestFixtures.check(res, "a caravan run home with no legs pays both sides at the team's discount",
		bool(round_trip["sent"]) and int(round_trip["spent"]) == 2 * TEAM_PAID and int(round_trip["fare"]) == 2 * TEAM_PAID
		and String(round_trip["label"]) == label + " (fare -%d)" % saved and int(round_trip["refund"]) == 2 * TEAM_PAID,
		str(round_trip))


#One dispatch of a train run to Flykst home by caravan whose first merc holds a land travel discount, by day or at a
#night minute, built at the fare the team bills at and with only that fare in the bank; then the run is called off.
#Returns what the run paid, the ledger label, the refund, and the fare of both sides without and with the discount.
static func _split_sale(night: bool) -> Dictionary:
	var state: Variant = _state()
	if night:
		await state.process_until(TrynnCalendar.START_MINUTE + NIGHT_SHIFT)
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	if entry == null:
		_drop(state)
		return {"found": false}
	var probe: ActiveRun = _split_run(state, entry)
	var crew: int = probe.uids().size()
	var merc_min: int = maxi(1, entry.merc_min)
	var team: Array[MercenaryData] = []
	for uid: int in probe.uids():
		team.append(state.merc_by_uid(uid) as MercenaryData)
	team[0].cost_modifiers["land_travel"] = TEAM_CUT
	var bare: Vector2i = _side_fares(probe, entry)
	var paid: int = DispatchLogic.chain_fare(probe.out_legs, crew, merc_min, team) \
		+ DispatchLogic.chain_fare(probe.back_legs, crew, merc_min, team)
	var trip: ActiveRun = _active_run(probe.uids(), paid)
	trip.travel_mode = TRAIN
	trip.return_mode = CARAVAN
	var rec: MoneyLog = MoneyLog.new()
	state.money_logged.connect(rec.on_money)
	state.bank_notes = paid
	var sent: bool = state.dispatch(entry.id, trip)
	var out: Dictionary = {"found": true, "sent": sent, "queued": state.queued.has(entry.id), "bare": bare.x + bare.y,
		"paid": paid, "spent": paid - int(state.bank_notes), "fare": trip.travel_cost, "label": "", "refund": 0,
		"crew": crew}
	if sent:
		out["label"] = String(rec.rows[0]["label"])
		var held: int = int(state.bank_notes)
		if night:
			state.cancel_dispatch(entry.id)
		else:
			state._travel_money(trip, entry.distance_km, true)
		out["refund"] = int(state.bank_notes) - held
	_drop(state)
	return out


#A split run's ledger label for a discounted fare that took saving notes off.
static func _split_label(sale: Dictionary) -> String:
	var mode: String = String(GuiTypes.travel_mode(TRAIN).get("label", TRAIN))
	return "Travel - %s (x%d) (fare -%d)" % [mode, int(sale["crew"]), int(sale["bare"]) - int(sale["paid"])]


#A run with legs home built at the team's discounted chain fares is sent by a bank holding only that fare, by day and
#queued at night, and is charged the fare it holds once: the ledger row names the saving, and calling the run off hands
#back what was paid.
static func _case_split_fare(res: Dictionary) -> void:
	var day: Dictionary = await _split_sale(false)
	var night: Dictionary = await _split_sale(true)
	for sale: Dictionary in [day, night]:
		if not bool(sale["found"]):
			TestFixtures.check(res, "a run with legs home takes the team's discount on its chain fares", false,
				"no open posting")
			return
	TestFixtures.check(res, "the Flykst run with legs home bills the pinned fares bare and at the team's discount",
		int(day["bare"]) == SPLIT_BARE and int(day["paid"]) == SPLIT_PAID,
		"bare %d want %d, paid %d want %d" % [int(day["bare"]), SPLIT_BARE, int(day["paid"]), SPLIT_PAID])
	TestFixtures.check(res, "a run with legs home pays its chain fares at the team's discount",
		bool(day["sent"]) and int(day["paid"]) < int(day["bare"]) and int(day["spent"]) == int(day["paid"])
		and int(day["fare"]) == int(day["paid"]) and not bool(day["queued"]), str(day))
	TestFixtures.check(res, "the ledger row of a discounted run with legs home names the saving",
		bool(day["sent"]) and String(day["label"]) == _split_label(day), "%s want %s" % [day["label"], _split_label(day)])
	TestFixtures.check(res, "calling off a discounted run with legs home hands back what it paid",
		int(day["refund"]) == int(day["paid"]), "refund %d paid %d" % [int(day["refund"]), int(day["paid"])])
	TestFixtures.check(res, "a discounted run queued at night pays the discounted fare and names the saving",
		bool(night["sent"]) and bool(night["queued"]) and int(night["spent"]) == int(night["paid"])
		and String(night["label"]) == _split_label(night), "%s spent %d want %d" % [night["label"], int(night["spent"]),
		int(night["paid"])])
	TestFixtures.check(res, "calling off a queued discounted run hands back what it paid",
		int(night["refund"]) == int(night["paid"]), "refund %d paid %d" % [int(night["refund"]), int(night["paid"])])


#A foot dispatch hands the stored legs out and home to the scheduler and the run, direct and queued overnight.
static func _case_foot_back(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	_set_legs(state, LEG_NIGHT)
	var entry: BoardEntry = _pool_entry(state)
	var trip: ActiveRun = _active_run(_uids(state, 1), FARE)
	var sent: bool = entry != null and state.dispatch(entry.id, trip)
	TestFixtures.check(res, "a foot dispatch gives the scheduler and the run the stored legs out and home",
		sent and _has_legs(entry.scheduler, trip, LEG_NIGHT), _legs_text(sent, entry, trip))
	TestFixtures.check(res, "a foot dispatch gives the scheduler the map trip inputs and builds no halt list in its frame",
		sent and _has_trip(entry.scheduler, trip) and entry.scheduler.out_halts.is_empty() and entry.scheduler.halts_built == 0,
		_halts_text(entry))
	if sent:
		await state.process_until(CampaignClock.now() + CampaignClock.MINUTES_PER_DAY)
	TestFixtures.check(res, "the first night of a foot dispatch builds the halt list of the leg out before it settles",
		sent and _has_halts(entry.scheduler, trip), _halts_text(entry))
	_drop(state)
	state = _state()
	await state.process_until(TrynnCalendar.START_MINUTE + NIGHT_SHIFT)
	_top_up(state, 4)
	_set_legs(state, LEG_NIGHT)
	var night: BoardEntry = _pool_entry(state)
	var night_trip: ActiveRun = _active_run(_uids(state, 1), FARE)
	var queued: bool = night != null and state.dispatch(night.id, night_trip)
	await state.process_until(TrynnCalendar.START_MINUTE + CampaignClock.MINUTES_PER_DAY)
	TestFixtures.check(res, "a night-queued foot dispatch gives the scheduler and the run the stored legs at 6:00",
		queued and _has_legs(night.scheduler, night_trip, LEG_NIGHT), _legs_text(queued, night, night_trip))
	TestFixtures.check(res, "a night-queued foot dispatch builds the map trip inputs at 6:00",
		queued and _has_trip(night.scheduler, night_trip), _halts_text(night))
	if queued:
		await state.process_until(CampaignClock.now() + CampaignClock.MINUTES_PER_DAY)
	TestFixtures.check(res, "a night-queued foot dispatch builds the halt list out at its first night",
		queued and _has_halts(night.scheduler, night_trip), _halts_text(night))
	_drop(state)


#The scheduler holds the map trip inputs of the run, departing at its depart minute.
static func _has_trip(scheduler: ContractScheduler, trip: ActiveRun) -> bool:
	if scheduler == null or scheduler.trip_in.is_empty():
		return false
	return int(scheduler.trip_in["depart"]) == trip.depart_minute and scheduler.trip_in["travel_mode"] == trip.travel_mode


#The scheduler holds the map trip inputs of the run and the built, non-empty halt list out they give.
static func _has_halts(scheduler: ContractScheduler, trip: ActiveRun) -> bool:
	return _has_trip(scheduler, trip) and (scheduler.halts_built & 1) != 0 and not scheduler.out_halts.is_empty() \
		and scheduler.out_halts == HaltPlan.trip_halts(scheduler.trip_in, 0)


static func _halts_text(entry: BoardEntry) -> String:
	var scheduler: ContractScheduler = null if entry == null else entry.scheduler
	return "no scheduler" if scheduler == null else "trip %s halts %s" % [scheduler.trip_in.get("depart", "none"),
		scheduler.out_halts]


static func _set_legs(state: Variant, out: int = LEG_OUT) -> void:
	for item: BoardEntry in state.board.available():
		item.deadline_minute += FAR_DAYS * CampaignClock.MINUTES_PER_DAY
		item.mode_minutes = {Reachability.FOOT: out, Reachability.FOOT_BACK: LEG_BACK}


static func _has_legs(scheduler: ContractScheduler, trip: ActiveRun, out: int = LEG_OUT) -> bool:
	return scheduler != null and scheduler.travel_out_minutes == out and scheduler.travel_back_minutes == LEG_BACK \
		and trip.out_minutes == out and trip.back_minutes == LEG_BACK


static func _legs_text(sent: bool, entry: BoardEntry, trip: ActiveRun) -> String:
	var scheduler: ContractScheduler = null if entry == null else entry.scheduler
	return "sent %s scheduler %s run %d / %d" % [str(sent), "none" if scheduler == null else "%d / %d" % [
		scheduler.travel_out_minutes, scheduler.travel_back_minutes], trip.out_minutes, trip.back_minutes]


#In the red only foot leaves: a horse dispatch the deadline and the fare would allow is refused, and a foot
#dispatch goes with its fare sinking the bank further.
static func _case_red_dispatch(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _open_entry(state)
	entry.deadline_minute += FAR_DAYS * CampaignClock.MINUTES_PER_DAY
	var uids: Array[int] = _uids(state, 1)
	var horse_run: ActiveRun = _active_run(uids, FARE)
	horse_run.travel_mode = "horse"
	_horse_by_km(entry)
	var allowed: bool = state._dispatch_allowed(entry, horse_run, CampaignClock.now())
	state.bank_notes = RED_BANK
	var refused: bool = not state.dispatch(entry.id, horse_run)
	TestFixtures.check(res, "in the red a horse dispatch the deadline and fare allow outside it is refused",
		allowed and refused and entry.is_open() and int(state.bank_notes) == RED_BANK,
		"allowed %s refused %s bank %d" % [str(allowed), str(refused), int(state.bank_notes)])
	var home_run: ActiveRun = _active_run(uids, FARE)
	home_run.return_mode = "horse"
	state.bank_notes = RED_BANK
	var home_refused: bool = not state.dispatch(entry.id, home_run)
	TestFixtures.check(res, "in the red a foot venture with a horse return is refused",
		home_refused and entry.is_open() and int(state.bank_notes) == RED_BANK,
		"refused %s status %s bank %d" % [str(home_refused), entry.status, int(state.bank_notes)])
	var sent: bool = state.dispatch(entry.id, _active_run(uids, FARE))
	TestFixtures.check(res, "in the red a foot dispatch still goes and its fare sinks the bank further",
		sent and entry.status == BoardEntry.STATUS_ACTIVE and int(state.bank_notes) == RED_BANK - FARE,
		"sent %s status %s bank %d" % [str(sent), entry.status, int(state.bank_notes)])
	_drop(state)


#Each leg is paid from what the bank holds when it comes due: a horse venture may take the whole bank while the
#return walks, and a horse return must fit what the walking venture leaves.
static func _case_split_fares(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _split_entry(state)
	var uids: Array[int] = _uids(state, 1)
	var horse_leg: int = _leg(entry, "horse", uids.size())
	var foot_leg: int = _leg(entry, "foot", uids.size())
	var ride: ActiveRun = _active_run(uids, horse_leg + foot_leg)
	ride.travel_mode = "horse"
	state.bank_notes = horse_leg
	var rode: bool = state.dispatch(entry.id, ride)
	TestFixtures.check(res, "a horse venture whose fare is the whole bank dispatches while the return walks",
		horse_leg > 0 and rode and entry.status == BoardEntry.STATUS_ACTIVE and int(state.bank_notes) == -foot_leg,
		"horse %d foot %d sent %s status %s bank %d" % [horse_leg, foot_leg, str(rode), entry.status,
		int(state.bank_notes)])
	_drop(state)
	state = _state()
	entry = _split_entry(state)
	uids = _uids(state, 1)
	var short_run: ActiveRun = _active_run(uids, foot_leg + horse_leg)
	short_run.return_mode = "horse"
	state.bank_notes = foot_leg + horse_leg - 1
	var refused: bool = not state.dispatch(entry.id, short_run)
	TestFixtures.check(res, "a foot venture whose horse return is one note over what the walk leaves is refused",
		horse_leg > 0 and refused and entry.is_open() and int(state.bank_notes) == foot_leg + horse_leg - 1,
		"horse %d foot %d refused %s status %s bank %d" % [horse_leg, foot_leg, str(refused), entry.status,
		int(state.bank_notes)])
	_drop(state)
	state = _state()
	entry = _split_entry(state)
	uids = _uids(state, 1)
	var home_run: ActiveRun = _active_run(uids, foot_leg + horse_leg)
	home_run.return_mode = "horse"
	state.bank_notes = foot_leg + horse_leg
	var sent: bool = state.dispatch(entry.id, home_run)
	TestFixtures.check(res, "the same horse return at exactly what the walk leaves dispatches",
		horse_leg > 0 and sent and entry.status == BoardEntry.STATUS_ACTIVE and int(state.bank_notes) == 0,
		"horse %d foot %d sent %s status %s bank %d" % [horse_leg, foot_leg, str(sent), entry.status,
		int(state.bank_notes)])
	_drop(state)


#A horse dispatch hands the stored horse trip out and its trip home to the scheduler and the run.
static func _case_horse_legs(res: Dictionary) -> void:
	var state: Variant = _state()
	var entry: BoardEntry = _split_entry(state)
	entry.mode_minutes["horse"] = LEG_OUT
	entry.mode_minutes[Reachability.back_key("horse")] = LEG_BACK
	var uids: Array[int] = _uids(state, 1)
	var fare: int = _leg(entry, "horse", uids.size()) + _leg(entry, "foot", uids.size())
	var ride: ActiveRun = _active_run(uids, fare)
	ride.travel_mode = "horse"
	state.bank_notes = fare
	var sent: bool = state.dispatch(entry.id, ride)
	TestFixtures.check(res, "a horse dispatch gives the scheduler and the run the stored horse legs out and home",
		sent and _has_legs(entry.scheduler, ride), _legs_text(sent, entry, ride))
	_drop(state)


#An open posting moved to the Flykst outskirts with a far deadline and the minutes the board stores for that point.
static func _flykst_entry(state: Variant) -> BoardEntry:
	var entry: BoardEntry = _pool_entry(state)
	if entry == null:
		return null
	var point := ResolvedLocation.new()
	point.img_px = FLYKST
	entry.resolved_location = point
	entry.distance_km = SPLIT_KM
	entry.deadline_minute += FAR_DAYS * CampaignClock.MINUTES_PER_DAY
	entry.mode_minutes = GenPosting.mode_minutes_of(point)
	return entry


static func _train_run(state: Variant) -> ActiveRun:
	var trip: ActiveRun = _active_run(_uids(state, 1), FARE)
	trip.travel_mode = TRAIN
	return trip


#The searched train trip to Flykst and its trip home: [out, back].
static func _flykst_trip(exempt: bool) -> Array[Dictionary]:
	var out: Dictionary = RouteMeasure.trip(TRAIN, LocationPoint.home().img_px, FLYKST, exempt)
	return [out, TripPlanner.back(out, exempt)]


#A train dispatch replaces the stored estimate with the searched chain and hands its legs to the run.
static func _case_train_settle(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	var estimate: int = int(entry.mode_minutes.get(TRAIN, -1)) if entry != null else -1
	var trip: ActiveRun = _train_run(state)
	var sent: bool = entry != null and state.dispatch(entry.id, trip)
	var legs: Array[Dictionary] = _flykst_trip(trip.foot_exempt)
	var exact: int = int(legs[0]["minutes"])
	var back: int = int(legs[1]["minutes"]) if bool(legs[1]["ok"]) else exact
	var stored: int = int(entry.mode_minutes.get(TRAIN, -1)) if entry != null else -1
	var home: int = int(entry.mode_minutes.get(Reachability.back_key(TRAIN), -1)) if entry != null else -1
	var out_minutes: int = entry.scheduler.travel_out_minutes if sent and entry.scheduler != null else -1
	TestFixtures.check(res, "a train dispatch stores the searched chain minutes out and home in place of the estimate",
		sent and bool(legs[0]["ok"]) and stored == exact and home == back and out_minutes == exact
		and not trip.out_legs.is_empty(),
		"sent %s estimate %d stored %d exact %d home %d back %d scheduler %d legs %d" % [str(sent), estimate, stored,
		exact, home, back, out_minutes, trip.out_legs.size()])
	_drop(state)


#A posting whose train is stored -1 is refused by train and keeps the -1.
static func _case_train_unpaid(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	if entry != null:
		entry.mode_minutes[TRAIN] = -1
	var trip: ActiveRun = _train_run(state)
	var refused: bool = entry != null and not state.dispatch(entry.id, trip)
	var stored: int = int(entry.mode_minutes.get(TRAIN, 0)) if entry != null else 0
	TestFixtures.check(res, "a posting whose train is stored -1 is refused by train and still reads -1",
		refused and stored == -1 and trip.out_legs.is_empty(), "refused %s stored %d" % [str(refused), stored])
	_drop(state)


#A train dispatch refused after the chain is searched (no money for the fare) puts back the stored minutes and legs.
static func _case_train_broke(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	var held: Dictionary = entry.mode_minutes.duplicate() if entry != null else {}
	var trip: ActiveRun = _train_run(state)
	state.bank_notes = 0
	var refused: bool = entry != null and not state.dispatch(entry.id, trip)
	var kept: bool = entry != null and entry.mode_minutes == held
	TestFixtures.check(res, "a train dispatch refused for its fare keeps the stored minutes and hands over no legs",
		refused and kept and trip.out_legs.is_empty() and trip.back_legs.is_empty(),
		"refused %s kept %s before %s after %s legs %d" % [str(refused), str(kept), str(held),
		str(entry.mode_minutes if entry != null else {}), trip.out_legs.size()])
	_drop(state)


#The venture fare of a run with legs is the chain fare: a bank between it and the top-mode fare decides by the chain.
static func _case_chain_fare(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	if entry == null:
		TestFixtures.check(res, "a bank between the chain fare and the top-mode fare decides by the chain fare", false,
			"no open posting")
		_drop(state)
		return
	var trip: ActiveRun = _train_run(state)
	state._settle_trip(entry, trip)
	var crew: int = trip.uids().size()
	var merc_min: int = maxi(1, entry.merc_min)
	var chain: int = DispatchLogic.chain_fare(trip.out_legs, crew, merc_min)
	var top: int = DispatchLogic.travel_cost(GuiTypes.travel_mode(TRAIN), crew, merc_min, entry.distance_km,
		Reachability.foot_route_minutes(entry))
	trip.travel_cost = maxi(chain, top)
	state.bank_notes = mini(chain, top)
	var allowed: bool = state._dispatch_allowed(entry, trip, CampaignClock.now())
	TestFixtures.check(res, "a bank between the chain fare and the top-mode fare decides by the chain fare",
		not trip.out_legs.is_empty() and chain != top and allowed == (chain < top),
		"chain %d top %d allowed %s legs %d" % [chain, top, str(allowed), trip.out_legs.size()])
	_drop(state)


#A train run to Flykst home by caravan, settled with both sides' legs.
static func _split_run(state: Variant, entry: BoardEntry) -> ActiveRun:
	var trip: ActiveRun = _active_run(_uids(state, 4), 0)
	trip.travel_mode = TRAIN
	trip.return_mode = CARAVAN
	state._settle_trip(entry, trip)
	return trip


#The run's fares [out, back], each side by chain_fare over its own legs.
static func _side_fares(trip: ActiveRun, entry: BoardEntry) -> Vector2i:
	var crew: int = trip.uids().size()
	var merc_min: int = maxi(1, entry.merc_min)
	return Vector2i(DispatchLogic.chain_fare(trip.out_legs, crew, merc_min),
		DispatchLogic.chain_fare(trip.back_legs, crew, merc_min))


#The home side of a run with legs home bills its own chain fare: a bank one note short of both chain fares refuses
#the run even when the run's fare leaves nothing for the home side, a fare above both chain fares needs the whole fare,
#and a run without legs home bills the rest of its fare.
static func _case_home_fare(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	if entry == null:
		TestFixtures.check(res, "the home side of a run with legs home bills its own chain fare", false, "no open posting")
		_drop(state)
		return
	var trip: ActiveRun = _split_run(state, entry)
	var fares: Vector2i = _side_fares(trip, entry)
	var now: int = CampaignClock.now()
	trip.travel_cost = fares.x
	state.bank_notes = fares.x + fares.y - 1
	var short: bool = state._dispatch_allowed(entry, trip, now)
	trip.travel_cost = fares.x + fares.y
	state.bank_notes = fares.x + fares.y
	var paid: bool = state._dispatch_allowed(entry, trip, now)
	TestFixtures.check(res, "the home side of a run with legs home bills its own chain fare",
		not trip.out_legs.is_empty() and not trip.back_legs.is_empty() and fares.y > 0 and not short and paid,
		"out %d back %d short %s paid %s legs %d/%d" % [fares.x, fares.y, str(short), str(paid), trip.out_legs.size(),
		trip.back_legs.size()])
	trip.travel_cost = fares.x + fares.y + REST_FARE
	state.bank_notes = fares.x + fares.y
	var over: bool = state._dispatch_allowed(entry, trip, now)
	state.bank_notes = fares.x + fares.y + REST_FARE
	var over_paid: bool = state._dispatch_allowed(entry, trip, now)
	TestFixtures.check(res, "a run whose fare tops both chain fares needs its whole fare in the bank",
		not over and over_paid, "out %d back %d over %s paid %s" % [fares.x, fares.y, str(over), str(over_paid)])
	trip.back_legs.clear()
	trip.travel_cost = fares.x + REST_FARE
	state.bank_notes = fares.x + REST_FARE
	var rest: bool = state._dispatch_allowed(entry, trip, now)
	state.bank_notes = fares.x + REST_FARE - 1
	var rest_short: bool = state._dispatch_allowed(entry, trip, now)
	TestFixtures.check(res, "a run with legs out only bills the rest of its fare on the home side",
		rest and not rest_short, "out %d rest %s short %s" % [fares.x, str(rest), str(rest_short)])
	_drop(state)


#A night dispatch by train home by caravan charges the run's fare, the sum of both sides' chain fares, and calling it
#off hands the same sum back.
static func _case_home_refund(res: Dictionary) -> void:
	var state: Variant = _state()
	await state.process_until(TrynnCalendar.START_MINUTE + NIGHT_SHIFT)
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	if entry == null:
		TestFixtures.check(res, "a called-off split chain run hands back the fare it was billed", false, "no open posting")
		_drop(state)
		return
	var fares: Vector2i = _side_fares(_split_run(state, entry), entry)
	var trip: ActiveRun = _active_run(_uids(state, 4), fares.x + fares.y)
	trip.travel_mode = TRAIN
	trip.return_mode = CARAVAN
	state.bank_notes = fares.x + fares.y
	var before: int = int(state.bank_notes)
	var sent: bool = state.dispatch(entry.id, trip)
	var billed: int = before - int(state.bank_notes)
	var cancelled: bool = state.cancel_dispatch(entry.id)
	var refunded: int = int(state.bank_notes) - before + billed
	TestFixtures.check(res, "a called-off split chain run hands back the fare it was billed",
		sent and cancelled and billed == fares.x + fares.y and refunded == billed,
		"sent %s cancelled %s out %d back %d billed %d refunded %d" % [str(sent), str(cancelled), fares.x, fares.y,
		billed, refunded])
	_drop(state)


#A caravan or horse dispatch to a resolved point stores the searched chain minutes and hands them to the scheduler.
static func _case_road_settle(res: Dictionary, mode: String) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	var trip: ActiveRun = _active_run(_uids(state, 1), FARE)
	trip.travel_mode = mode
	var estimate: int = int(entry.mode_minutes.get(mode, -1)) if entry != null else -1
	var sent: bool = entry != null and state.dispatch(entry.id, trip)
	var exact: int = int(RouteMeasure.trip(mode, LocationPoint.trip_start(FLYKST, mode), FLYKST, trip.foot_exempt)["minutes"])
	var stored: int = int(entry.mode_minutes.get(mode, -1)) if entry != null else -1
	var out_minutes: int = entry.scheduler.travel_out_minutes if sent and entry.scheduler != null else -1
	TestFixtures.check(res, "a %s dispatch to a resolved point stores its searched chain minutes" % mode,
		sent and stored == exact and out_minutes == exact and stored == int(ROAD_SETTLED.get(mode, -2))
		and not trip.out_legs.is_empty(),
		"sent %s estimate %d stored %d exact %d scheduler %d" % [str(sent), estimate, stored, exact, out_minutes])
	_drop(state)


#A foot dispatch to the Flykst outskirts stores its trip start on the home zone edge, away from the hall, and the map
#party link of the run carries that start, both from the stored trip inputs and from the trip start of its target.
static func _case_foot_edge_start(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	if entry != null:
		entry.deadline_minute += FOOT_FAR_DAYS * CampaignClock.MINUTES_PER_DAY
	var trip: ActiveRun = _active_run(_uids(state, 1), FARE)
	var sent: bool = entry != null and state.dispatch(entry.id, trip)
	var hall: Vector2 = LocationPoint.home().img_px
	var start: Vector2 = LocationPoint.trip_start(FLYKST, "foot")
	var trip_in: Dictionary = entry.scheduler.trip_in if sent and entry.scheduler != null else {}
	var stored: Variant = trip_in.get("start_img")
	var linked: Variant = null
	var fresh: Variant = null
	if not trip_in.is_empty():
		linked = MapPartyLinks.new().sync([trip], state.board)[0].get("start_img")
		trip_in.erase("start_img")
		fresh = MapPartyLinks.new().sync([trip], state.board)[0].get("start_img")
		trip_in["start_img"] = stored
	TestFixtures.check(res, "a foot dispatch stores its zone edge trip start and its map party link starts there",
		sent and start != hall and stored == start and linked == start and fresh == start,
		"sent %s foot %d exempt %d hall %s start %s stored %s linked %s fresh %s" % [str(sent),
		Reachability.entry_minutes(entry, "foot", false) if entry != null else -2,
		Reachability.entry_minutes(entry, "foot", true) if entry != null else -2, hall, start, stored, linked, fresh])
	var stamp: Variant = trip_in.get("route_stamp")
	var routes: bool = (trip_in.get("out_route", {}) as Dictionary).has("legs") \
		and (trip_in.get("back_route", {}) as Dictionary).has("legs")
	TestFixtures.check(res, "dispatch: the trip_in of a foot run holds out_route, back_route and route_stamp",
		sent and routes and stamp is Array and MapMercVehicles.route_fresh(stamp),
		"sent %s keys %s" % [str(sent), trip_in.keys()])
	_drop(state)


#A caravan dispatch with a caravan leg home holds chain legs both ways, so its trip_in carries no route.
static func _case_caravan_carries_none(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	var trip: ActiveRun = _active_run(_uids(state, 1), FARE)
	trip.travel_mode = CARAVAN
	trip.return_mode = CARAVAN
	var sent: bool = entry != null and state.dispatch(entry.id, trip)
	var trip_in: Dictionary = entry.scheduler.trip_in if sent and entry.scheduler != null else {}
	var carried: bool = false
	for key: String in MapMercVehicles.ROUTE_KEYS:
		carried = carried or trip_in.has(key)
	TestFixtures.check(res, "dispatch: the trip_in of a caravan run holds no carried route",
		sent and not trip_in.is_empty() and not trip.out_legs.is_empty() and not trip.back_legs.is_empty() and not carried,
		"sent %s legs %d/%d keys %s" % [str(sent), trip.out_legs.size(), trip.back_legs.size(), trip_in.keys()])
	_drop(state)


#The map trip inputs of a run to the Flykst outskirts keep the trip start of the mode out as the start point and the
#trip start of the return mode as the home point: a train out with a foot leg home ends at the foot edge start, and
#one mode both ways stores that start twice.
static func _case_mixed_home(res: Dictionary) -> void:
	var board: ContractBoard = ContractBoard.new()
	var entry: BoardEntry = BoardEntry.new()
	entry.id = 41
	var point := ResolvedLocation.new()
	point.img_px = FLYKST
	entry.resolved_location = point
	board.entries.append(entry)
	var script: Variant = load(STATE_PATH)
	var got: Array[Dictionary] = []
	for modes: Array in [["train", "foot"], ["foot", "foot"]]:
		var run: ActiveRun = ActiveRun.new()
		run.entry_id = entry.id
		run.travel_mode = String(modes[0])
		run.return_mode = String(modes[1])
		run.depart_minute = TrynnCalendar.START_MINUTE
		got.append(script.trip_in_of(run, board))
	var edge: Vector2 = LocationPoint.trip_start(FLYKST, "foot")
	var hall: Vector2 = LocationPoint.trip_start(FLYKST, "train")
	var mixed: Dictionary = got[0]
	var equal: Dictionary = got[1]
	TestFixtures.check(res, "trip in: a train out, foot home run stores the foot edge start as its home point",
		edge != hall and mixed.get("start_img") == hall and mixed.get("home_img") == edge,
		"hall %s edge %s start %s home %s" % [hall, edge, mixed.get("start_img"), mixed.get("home_img")])
	TestFixtures.check(res, "trip in: equal modes store one point twice",
		equal.get("start_img") == edge and equal.get("home_img") == edge,
		"edge %s start %s home %s" % [edge, equal.get("start_img"), equal.get("home_img")])


static func _rail_run(entry: BoardEntry, station: Vector2) -> ActiveRun:
	var trip := ActiveRun.new()
	trip.entry_id = entry.id
	trip.travel_mode = "caravan"
	var leg: Dictionary = {"mode": "rail", "rate_key": TRAIN, "from_img": LocationPoint.home().img_px,
		"to_img": station}
	trip.out_legs.append(leg)
	return trip


#Rail legs name the train nation: two arriving in different nations pass, two in one nation share one slot.
static func _case_train_nations(res: Dictionary) -> void:
	var state: Variant = _state()
	_top_up(state, 4)
	var open: Array[BoardEntry] = state.board.available()
	var home: Vector2 = LocationPoint.home().img_px
	var near: String = MapNations.short_name_of(RouteMeasure.train_nation(home))
	var far: String = MapNations.short_name_of(RouteMeasure.train_nation(FLYKST))
	var ok: bool = open.size() >= 3 and near != far and TrainSlots.NATIONS.has(near) and TrainSlots.NATIONS.has(far)
	var split: bool = false
	var shared: bool = true
	var plain: bool = true
	if ok:
		for item: BoardEntry in open.slice(0, 3):
			var point := ResolvedLocation.new()
			point.img_px = FLYKST
			item.resolved_location = point
		var first: ActiveRun = _rail_run(open[0], home)
		var second: ActiveRun = _rail_run(open[1], FLYKST)
		var third: ActiveRun = _rail_run(open[2], FLYKST)
		split = TrainSlots.open(open[1], [first], state.board, second)
		shared = TrainSlots.open(open[2], [second], state.board, third)
		var walker := ActiveRun.new()
		walker.entry_id = open[0].id
		walker.travel_mode = TRAIN
		plain = TrainSlots.open(open[1], [walker], state.board)
	TestFixtures.check(res, "rail legs into different nations both pass and two into one nation share one slot",
		ok and split and not shared and not plain,
		"near %s far %s split %s shared %s plain %s" % [near, far, str(split), str(shared), str(plain)])
	_drop(state)


static func _case_airship_legs(res: Dictionary) -> void:
	var state: Variant = _state()
	var trip := ActiveRun.new()
	trip.travel_mode = "caravan"
	var bare: bool = state._uses_airship(trip)
	trip.out_legs.append({"mode": "air", "rate_key": String(GuildBuild.FEATURE_AIRSHIP), "from_node": -1,
		"to_node": -1, "from_img": LocationPoint.home().img_px, "to_img": FLYKST})
	var flies: bool = state._uses_airship(trip)
	TestFixtures.check(res, "one airship leg under a caravan top mode uses the airship",
		not bare and flies, "bare %s flies %s" % [str(bare), str(flies)])
	_drop(state)


#A train dispatch queued overnight searches its chain again when it leaves at 6:00.
static func _case_night_settle(res: Dictionary) -> void:
	var state: Variant = _state()
	await state.process_until(TrynnCalendar.START_MINUTE + NIGHT_SHIFT)
	_top_up(state, 4)
	var entry: BoardEntry = _flykst_entry(state)
	var trip: ActiveRun = _train_run(state)
	var queued: bool = entry != null and state.dispatch(entry.id, trip)
	var estimate: int = -1
	if queued:
		entry.mode_minutes = GenPosting.mode_minutes_of(entry.resolved_location)
		estimate = int(entry.mode_minutes.get(TRAIN, -1))
		trip.out_legs.clear()
	await state.process_until(TrynnCalendar.START_MINUTE + CampaignClock.MINUTES_PER_DAY)
	var exact: int = int(_flykst_trip(trip.foot_exempt)[0]["minutes"])
	var stored: int = int(entry.mode_minutes.get(TRAIN, -1)) if entry != null else -1
	var out_minutes: int = entry.scheduler.travel_out_minutes if queued and entry.scheduler != null else -1
	TestFixtures.check(res, "a train dispatch queued overnight settles its chain when it leaves at 6:00",
		queued and stored == exact and out_minutes == exact and not trip.out_legs.is_empty(),
		"queued %s estimate %d stored %d exact %d scheduler %d legs %d" % [str(queued), estimate, stored, exact,
		out_minutes, trip.out_legs.size()])
	_drop(state)


#The first open posting pushed out to a horse distance with a far deadline.
static func _split_entry(state: Variant) -> BoardEntry:
	var entry: BoardEntry = _open_entry(state)
	entry.deadline_minute += FAR_DAYS * CampaignClock.MINUTES_PER_DAY
	entry.distance_km = SPLIT_KM
	entry.resolved_location = null
	_horse_by_km(entry)
	return entry


#The horse leg of entry read from its km, so the case prices the horse by the km table whatever the posting stored.
static func _horse_by_km(entry: BoardEntry) -> void:
	entry.mode_minutes.erase("horse")
	entry.mode_minutes.erase(Reachability.back_key("horse"))


#One leg's fare the way the dispatch window prices it.
static func _leg(entry: BoardEntry, key: String, crew: int) -> int:
	return ContractPreview.leg_cost(ContractView.from_entry(entry, CampaignClock.now()), GuiTypes.travel_mode(key), crew)


static func _case_rest_status(res: Dictionary) -> void:
	var state: Variant = _state()
	var merc: MercenaryData = (state.mercs as Array[MercenaryData])[0]
	merc.rest_lockout_start = CampaignClock.now()
	merc.rest_lockout_until = CampaignClock.now() + REST_MINUTES
	merc.rest_lockout_kind = RestSystem.KIND_RESPITE
	var resting: Dictionary = state.merc_status(merc)
	TestFixtures.check(res, "rest_status", int(resting["status"]) == GuiTypes.MercStatus.RESTING,
		"status %d" % int(resting["status"]))
	TestFixtures.check(res, "rest_fraction", is_equal_approx(float(resting["fraction"]), 1.0),
		"fraction %.2f" % float(resting["fraction"]))
	TestFixtures.check(res, "rest_hours", is_equal_approx(float(resting["hours_left"]), 2.0),
		"hours %.2f" % float(resting["hours_left"]))
	merc.rest_lockout_kind = RestSystem.KIND_FURLOUGH
	var away: Dictionary = state.merc_status(merc)
	TestFixtures.check(res, "rest_vacation", int(away["status"]) == GuiTypes.MercStatus.VACATION,
		"status %d" % int(away["status"]))
	TestFixtures.check(res, "rest_vacation_hours", is_equal_approx(float(away["hours_left"]), 2.0),
		"hours %.2f" % float(away["hours_left"]))
	merc.rest_lockout_until = 0
	merc.rest_lockout_start = -1
	merc.rest_lockout_kind = ""
	_drop(state)


static func _case_metrics(res: Dictionary) -> void:
	var state: Variant = _state()
	MetricsHistory.clear()
	state.set_speed(ClockRunner.Speed.VERY_FAST)
	var crossed: int = 0
	while crossed < 2 and CampaignClock.now() < TrynnCalendar.START_MINUTE + 3 * CampaignClock.MINUTES_PER_DAY:
		var before: int = TrynnCalendar.day_index(CampaignClock.now())
		await state.clock.tick()
		crossed += TrynnCalendar.day_index(CampaignClock.now()) - before
	TestFixtures.check(res, "metrics_days", MetricsHistory.days() >= 2, "days %d" % MetricsHistory.days())
	var bank: Array[Dictionary] = MetricsHistory.series("Guild", "bank", 0, 1)
	TestFixtures.check(res, "metrics_bank", not bank.is_empty() and float(bank[0]["value"]) == 100.0,
		"points %d" % bank.size())
	_drop(state)
	MetricsHistory.clear()


#Every move of money carries a reason and a label the ledger can print.
static func _case_money_log(res: Dictionary) -> void:
	var state: Variant = _state()
	var rec: MoneyLog = MoneyLog.new()
	state.money_logged.connect(rec.on_money)
	var bank: int = state.bank_notes
	state.charge(0, "x", "nothing")
	state.charge(-40, "x", "nothing")
	TestFixtures.check(res, "a charge of nothing or less is not a move of money",
		rec.rows.is_empty() and state.bank_notes == bank,
		"%d rows, %d notes" % [rec.rows.size(), state.bank_notes])
	state.charge(40, state.REASON_LOAN_PAYMENT, "Lender 1 - Payment")
	TestFixtures.check(res, "a charge always goes through and is logged with its label",
		state.bank_notes == bank - 40 and rec.rows.size() == 1
		and int(rec.rows[0]["delta"]) == -40
		and String(rec.rows[0]["reason"]) == state.REASON_LOAN_PAYMENT
		and String(rec.rows[0]["label"]) == "Lender 1 - Payment", "%s" % [rec.rows])
	TestFixtures.check(res, "spending what the guild has is logged the same way",
		state.spend(10, state.REASON_ODD_JOB, "Odd Job - Loan Request (Lender 5)")
		and rec.rows.size() == 2 and int(rec.rows[1]["delta"]) == -10
		and String(rec.rows[1]["label"]) == "Odd Job - Loan Request (Lender 5)",
		"%s" % [rec.rows[rec.rows.size() - 1]])
	TestFixtures.check(res, "spending more than the guild has moves and logs nothing",
		not state.spend(state.bank_notes + 1, state.REASON_LOAN_PAYOFF, "Lender 1 - Payoff")
		and rec.rows.size() == 2, "%d rows" % rec.rows.size())
	state.refund(500, state.REASON_LOAN, "Lender 2 - Loan")
	TestFixtures.check(res, "notes coming in are logged as a credit with their label",
		state.bank_notes == bank - 50 + 500 and rec.rows.size() == 3
		and int(rec.rows[2]["delta"]) == 500
		and String(rec.rows[2]["label"]) == "Lender 2 - Loan", "%s" % [rec.rows[2]])
	TestFixtures.check(res, "a charge that carries no label still logs its reason",
		state.spend(5, state.REASON_STOCK) and String(rec.rows[3]["label"]) == ""
		and String(rec.rows[3]["reason"]) == state.REASON_STOCK, "%s" % [rec.rows[3]])
	_drop(state)


#Income raises the bank without ever lowering the day's expenses.
static func _case_income_expenses(res: Dictionary) -> void:
	var state: Variant = _state()
	state.charge(300, state.REASON_LOAN_PAYMENT, "Lender 1 - Payment")
	state.refund(100, state.REASON_LOAN, "Lender 1 - Loan")
	state.refund(60, state.REASON_DIVIDEND, "Dividend")
	var income_exp: int = int(float(state._guild_metrics(0)["exp"]))
	TestFixtures.check(res, "a loan and a dividend leave the day's expenses where they were",
		income_exp == 300, "%d spent" % income_exp)
	state.charge(300, state.REASON_TRAVEL, "Travel - On Foot (x2)")
	state.refund(100, state.REASON_TRAVEL_REFUND, "Travel - On Foot (x2)")
	var travel_exp: int = int(float(state._guild_metrics(0)["exp"]))
	TestFixtures.check(res, "a travel refund comes off the day's expenses",
		travel_exp == 200, "%d spent" % travel_exp)
	TestFixtures.check(res, "every income reason is listed once",
		state.INCOME_REASONS.size() == 4 and state.INCOME_REASONS.has(state.REASON_LOAN)
		and state.INCOME_REASONS.has(state.REASON_STOCK)
		and state.INCOME_REASONS.has(state.REASON_DIVIDEND)
		and state.INCOME_REASONS.has(state.REASON_MAIL), "%s" % [state.INCOME_REASONS])
	_drop(state)


#The away registry every manager writes into.
static func _case_away(res: Dictionary) -> void:
	var state: Variant = _state()
	TestFixtures.add_mercs(2, 1, state)
	var uids: Array[int] = []
	for merc: MercenaryData in state.mercs:
		if uids.size() < 4:
			uids.append(merc.merc_uid)
	var payroll_full: int = state.month_expenses()
	var refused: bool = not state.set_away(uids[0], GuiTypes.MercStatus.AVAILABLE) \
		and not state.set_away(uids[0], GuiTypes.MercStatus.RESTING) \
		and not state.set_away(uids[0], GuiTypes.MercStatus.CONTRACT) \
		and not state.set_away(uids[0], GuiTypes.MercStatus.VACATION)
	TestFixtures.check(res, "a status the guild is at home for cannot send a merc away",
		refused and not state.is_away(uids[0]), "away %d" % state.away_status(uids[0]))
	var back: int = CampaignClock.now() + 120
	TestFixtures.check(res, "a merc can be sent away on loan business until a minute",
		state.set_away(uids[0], GuiTypes.MercStatus.LOAN, back)
		and state.away_status(uids[0]) == GuiTypes.MercStatus.LOAN
		and state.is_away(uids[0]) and state.away_until(uids[0]) == back,
		"%d until %d" % [state.away_status(uids[0]), state.away_until(uids[0])])
	var row: Dictionary = state.merc_status(state.merc_by_uid(uids[0]))
	TestFixtures.check(res, "the roster reads the away status and the hours left of it",
		int(row["status"]) == GuiTypes.MercStatus.LOAN and float(row["hours_left"]) == 2.0,
		"%s" % [row])
	TestFixtures.check(res, "an away merc counts as busy",
		state.busy_uids().has(uids[0]), "%s" % [state.busy_uids()])
	TestFixtures.check(res, "a merc can be away with no end in sight",
		state.set_away(uids[1], GuiTypes.MercStatus.FIRED)
		and state.away_until(uids[1]) == -1
		and float(state.merc_status(state.merc_by_uid(uids[1]))["hours_left"]) == 0.0,
		"until %d" % state.away_until(uids[1]))
	TestFixtures.check(res, "a fired merc is off the payroll and everyone else is on it",
		state.payroll_mercs().size() == state.mercs.size() - 1,
		"%d of %d" % [state.payroll_mercs().size(), state.mercs.size()])
	var fired_cost: int = state.month_expenses()
	TestFixtures.check(res, "the month of salaries drops by what the fired merc cost",
		fired_cost == payroll_full - state.merc_by_uid(uids[1]).monthly_salary,
		"%d of %d" % [fired_cost, payroll_full])
	TestFixtures.check(res, "a captive is away too",
		state.set_away(uids[2], GuiTypes.MercStatus.CAPTURED)
		and state.away_status(uids[2]) == GuiTypes.MercStatus.CAPTURED,
		"away %d" % state.away_status(uids[2]))
	TestFixtures.check(res, "a status past ODD_JOB is refused",
		not state.set_away(uids[3], GuiTypes.MercStatus.ODD_JOB + 1) and not state.is_away(uids[3]),
		"away %d" % state.away_status(uids[3]))
	var odd_job_full: int = state.month_expenses()
	TestFixtures.check(res, "a merc can be sent on an odd job until a minute",
		state.set_away(uids[3], GuiTypes.MercStatus.ODD_JOB, back)
		and state.away_status(uids[3]) == GuiTypes.MercStatus.ODD_JOB
		and state.busy_uids().has(uids[3]),
		"away %d" % state.away_status(uids[3]))
	TestFixtures.check(res, "a merc on an odd job stays on the payroll",
		state.payroll_mercs().has(state.merc_by_uid(uids[3]))
		and state.month_expenses() == odd_job_full,
		"%d of %d" % [state.payroll_mercs().size(), state.mercs.size()])
	await state.process_until(back + 60)
	TestFixtures.check(res, "the minute they are due back the guild has them again",
		not state.is_away(uids[0]) and state.is_away(uids[1]) and state.is_away(uids[2])
		and not state.is_away(uids[3]),
		"%d, %d, %d, %d" % [state.away_status(uids[0]), state.away_status(uids[1]),
		state.away_status(uids[2]), state.away_status(uids[3])])
	state.clear_away(uids[1])
	state.clear_away(uids[0])
	TestFixtures.check(res, "clearing a row brings a merc back and clearing nothing is quiet",
		not state.is_away(uids[1]) and state.payroll_mercs().size() == state.mercs.size()
		and state.month_expenses() == payroll_full,
		"%d of %d, %d a month" % [state.payroll_mercs().size(), state.mercs.size(),
		state.month_expenses()])
	state.start_new_game()
	TestFixtures.check(res, "a new campaign starts with nobody away",
		not state.is_away(uids[2]) and state.away_status(uids[2]) == -1,
		"away %d" % state.away_status(uids[2]))
	_drop(state)


#The queue of removed mercs. A merc taken off the roster leaves the guild whole, and
#nothing keyed on the uid stays behind.
static func _case_removed(res: Dictionary) -> void:
	var state: Variant = _state()
	var seen := TestFixtures.count_signal(state.roster_changed)
	var merc: MercenaryData = state.mercs[0]
	var uid: int = merc.merc_uid
	var full: int = state.mercs.size()
	var wage: int = state.month_expenses()
	TestFixtures.check(res, "a uid nobody holds removes nobody",
		state.remove_merc(-1, "fired") == null and state.mercs.size() == full
		and state.removed_count() == 0 and seen.count == 0,
		"%d of %d, %d removed" % [state.mercs.size(), full, state.removed_count()])
	var record: RemovedMercRecord = state.remove_merc(uid, "fired", GuiTypes.MercStatus.FIRED)
	TestFixtures.check(res, "a removal files the merc itself and what it was worth",
		record != null and record.uid == uid and record.merc == merc
		and record.reason == "fired" and record.status == GuiTypes.MercStatus.FIRED
		and record.name == merc.merc_name and record.salary == merc.monthly_salary
		and record.guild_opinion == merc.guild_opinion,
		"%s" % [record.to_dict() if record != null else {}])
	TestFixtures.check(res, "the removed merc is off the roster, the payroll and the uid keys",
		state.mercs.size() == full - 1 and state.merc_by_uid(uid) == null
		and state.roster.size() == full - 1 and not state.merc_extras.has(uid)
		and not state.pip_modes.has(uid) and not state.is_away(uid)
		and state.month_expenses() == wage - merc.monthly_salary,
		"%d of %d, %d a month" % [state.mercs.size(), full, state.month_expenses()])
	TestFixtures.check(res, "a removal tells the roster once", seen.count == 1, str(seen.count))
	TestFixtures.check(res, "the queue answers by uid and by count",
		state.removed_by_uid(uid) == record and state.removed_count() == 1
		and state.removed_by_uid(-1) == null, str(state.removed_count()))
	var second: MercenaryData = state.mercs[0]
	var want_status: int = int(state.merc_status(second)["status"])
	var day: int = TrynnCalendar.day_index(CampaignClock.now())
	var quit_record: RemovedMercRecord = state.remove_merc(second.merc_uid, "left")
	TestFixtures.check(res, "a removal with no status reads the status the merc stood at",
		quit_record != null and quit_record.reason == "left"
		and quit_record.status == want_status and quit_record.day_index == day
		and quit_record.minute == CampaignClock.now() and state.removed_count() == 2
		and seen.count == 2,
		"%s" % [quit_record.to_dict() if quit_record != null else {}])
	seen.stop()
	state.start_new_game()
	TestFixtures.check(res, "a new campaign starts with an empty queue",
		state.removed_count() == 0 and state.removed_by_uid(uid) == null,
		str(state.removed_count()))
	_drop(state)


#Next_payday_minute names the next salary tick, and the campaign clock lands on it.
static func _case_next_payday(res: Dictionary) -> void:
	var state: Variant = _state()
	var at: int = state.next_payday_minute()
	TestFixtures.check(res, "next_payday_minute is ahead of the clock",
		at > CampaignClock.now(), "%d vs %d" % [at, CampaignClock.now()])
	var expected: int = SalarySystem.month_expenses(state.mercs)
	var before: int = int(state.bank_notes)
	await state.process_until(at)
	TestFixtures.check(res, "next_payday_minute lands on the payroll debit",
		int(state.bank_notes) == before - expected,
		"bank %d expected %d" % [int(state.bank_notes), before - expected])
	_drop(state)


#The clock hands every manager the new minute, in the order the ledger needs.
#The probes carry the real autoload names, so they hang under a parent of their own and the state
#looks them up there: add_child renames a node that clashes with a sibling, and a probe under the
#root would be renamed while the lookup found the live autoload instead.
static func _case_tick_order(res: Dictionary) -> void:
	var state: Variant = _state()
	var trail: Array = []
	var probes: Array[Node] = []
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var parent: Node = Node.new()
	parent.name = "TickProbeRoot"
	root.add_child(parent)
	state.tick_root = "%s/" % String(parent.get_path())
	var order: Array = state.TICK_ORDER
	var expected: Array = []
	for manager: String in order:
		var probe: TickProbe = TickProbe.new()
		probe.name = manager
		probe.trail = trail
		parent.add_child(probe)
		probes.append(probe)
		expected.append(manager)
	TestFixtures.check(res, "five managers are ticked and finance goes first",
		order.size() == 5 and String(order[0]) == "FinanceManager"
		and String(order[1]) == "FinanceLedger", "%s" % [order])
	TestFixtures.check(res, "every probe keeps the name its manager is looked up by",
		_probe_names(probes) == expected, "%s" % [_probe_names(probes)])
	var target: int = CampaignClock.now() + 60
	await state.process_until(target)
	TestFixtures.check(res, "the managers in the tree are ticked in the listed order",
		trail == expected, "%s" % [trail])
	var first: TickProbe = probes[0] as TickProbe
	var last: TickProbe = probes[probes.size() - 1] as TickProbe
	TestFixtures.check(res, "each one is told the minute the campaign reached, once",
		first.ticks.size() == 1 and first.ticks[0] == target and last.ticks.size() == 1
		and last.ticks[0] == target, "%s" % [first.ticks])
	await state.process_until(target + 60)
	TestFixtures.check(res, "the next jump ticks them all again",
		trail.size() == order.size() * 2 and (probes[1] as TickProbe).ticks.size() == 2,
		"%d calls" % trail.size())
	var dropped: Node = probes.pop_back()
	parent.remove_child(dropped)
	dropped.free()
	var short_order: Array = expected.duplicate()
	short_order.pop_back()
	trail.clear()
	await state.process_until(target + 120)
	TestFixtures.check(res, "a manager the tree does not hold is skipped without a word",
		trail == short_order, "%s" % [trail])
	for probe: Node in probes:
		parent.remove_child(probe)
		probe.free()
	root.remove_child(parent)
	parent.free()
	_drop(state)


#The one start on the autoload, whose game_started clears the managers: the Free plan, two mercs, one posting a walk
#reaches at difficulty 1.0 and quality 0.9, no seeded rows, the guild at 30 and travel from the offers; a max-out never carries.
static func _case_start(res: Dictionary) -> void:
	GameState.start_new_game()
	var now: int = CampaignClock.now()
	var entries: Array[BoardEntry] = GameState.board.entries
	var roster: int = (GameState.roster as Array[MercView]).size()
	TestFixtures.check(res, "a new game starts on the Free plan with two mercs and one posting",
		SubscriptionManager.plan() == SubscriptionManager.Plan.FREE and GameState.mercs.size() == START_ROSTER
		and roster == START_ROSTER and entries.size() == OPENING_POSTINGS,
		"plan %d mercs %d roster %d postings %d" % [SubscriptionManager.plan(), GameState.mercs.size(), roster,
		entries.size()])
	var entry: BoardEntry = entries[0] if not entries.is_empty() else null
	var contract: ContractData = entry.contract if entry != null else null
	var walks: bool = entry != null and Reachability.can_reach(entry, Reachability.FOOT, now)
	TestFixtures.check(res, "the opening posting is difficulty 1.0 at quality 0.9 and a walk reaches it in time",
		contract != null and is_equal_approx(contract.difficulty, OPENING_DIFFICULTY)
		and is_equal_approx(entry.quality, OPENING_QUALITY) and walks,
		"difficulty %.2f quality %.2f foot %s" % [contract.difficulty if contract != null else -1.0,
		entry.quality if entry != null else -1.0, str(walks)])
	TestFixtures.check(res, "the guild home key is kahfald and 30 km on foot reads 1440 minutes", GameState.guild_home_key == &"kahfald"
		and Reachability.base_minutes("foot", 30) == 1440, "key %s" % str(GameState.guild_home_key))
	var seeded: Dictionary = {"ledger rows": FinanceLedger.transactions.size(), "loans": FinanceManager.loans.size(),
		"offers": FinanceManager.offers.size(), "campaigns": PromotionsManager.campaigns.size(),
		"fines": LegalManager.fines.size(),
		"captures": LegalManager.captured.size(), "holdings": StockMarket.holdings().size()}
	var rows: Array[String] = []
	for key: String in seeded:
		if int(seeded[key]) != 0:
			rows.append("%s %d" % [key, int(seeded[key])])
	TestFixtures.check(res, "a new game seeds no ledger row, loan, offer, campaign, fine, capture or holding",
		rows.is_empty(), TestFixtures.detail(rows, seeded.size(), "list"))
	var walk_ins: int = 0
	for row: ApplicantData in PromotionsManager.applicants:
		if row.pool and row.campaign_id == -1:
			walk_ins += 1
	TestFixtures.check(res, "a new game seeds the start pool of walk-in applicants and nothing else",
		walk_ins == HirePool.POOL_START and PromotionsManager.applicants.size() == HirePool.POOL_START,
		"%d walk-ins of %d" % [walk_ins, PromotionsManager.applicants.size()])
	TestFixtures.check(res, "a new game bills the guild 30 a month", FinanceLedger.GUILD_RATE == GUILD_RATE,
		"guild %d" % FinanceLedger.GUILD_RATE)
	var travel: Dictionary = FinanceLedger.travel_forecast()
	var guess: Dictionary = TravelForecaster.new().fallback(GameState.day())
	TestFixtures.check(res, "a new game estimates travel from the opening offers",
		bool(travel["estimate"]) and FinanceLedger.travel_rate() > 0
		and FinanceLedger.travel_rate() == int(guess.get("total", 0)),
		"travel %d, estimate %s, guess %s" % [FinanceLedger.travel_rate(), travel["estimate"], guess])
	SubscriptionManager.max_out()
	GameState.start_new_game()
	TestFixtures.check(res, "a new game after an Enterprise max-out is the Free start again",
		SubscriptionManager.plan() == SubscriptionManager.Plan.FREE and GameState.board.entries.size() == OPENING_POSTINGS,
		"plan %d postings %d" % [SubscriptionManager.plan(), GameState.board.entries.size()])


#An empty opening board gets the floor posting while a merc is available and room is left; none otherwise.
static func _case_opening_fallback(res: Dictionary) -> void:
	GameState.start_new_game()
	var now: int = CampaignClock.now()
	var hired: Array[MercenaryData] = GameState.mercs.duplicate()
	var one: Array[MercenaryData] = [hired[0]]
	var none: Array[MercenaryData] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = START_SEED
	GameState.mercs = one
	var board := ContractBoard.new()
	var posted: int = DailyContractRound.opening_fallback(board, now, rng)
	var open: int = board.available().size()
	GameState.mercs = none
	var idle_board := ContractBoard.new()
	var idle: int = DailyContractRound.opening_fallback(idle_board, now, rng)
	GameState.mercs = one
	var full := ContractBoard.new()
	for i: int in range(SubscriptionManager.max_contracts()):
		var filler := BoardEntry.new()
		filler.contract = ContractData.new()
		filler.distance_km = 10
		filler.completion_hours = 8
		filler.deadline_minute = now + FAR_DAYS * CampaignClock.MINUTES_PER_DAY
		full.post_pooled(filler, now)
	var before_full: int = full.entries.size()
	var crowded: int = DailyContractRound.opening_fallback(full, now, rng)
	GameState.mercs = hired
	TestFixtures.check(res, "opening floor: an empty board with one available merc gets one posting",
		posted == 1 and open == 1, "posted %d open %d" % [posted, open])
	TestFixtures.check(res, "opening floor: no available merc posts nothing", idle == 0
		and idle_board.entries.is_empty() and idle_board.pool.entries.is_empty(),
		"posted %d entries %d" % [idle, idle_board.entries.size()])
	TestFixtures.check(res, "opening floor: a board with no room posts nothing", crowded == 0
		and full.entries.size() == before_full and full.pool.entries.is_empty(),
		"posted %d entries %d of %d" % [crowded, full.entries.size(), before_full])


#The names the probes answer to, so a rename by the tree shows up as a failed check.
static func _probe_names(probes: Array[Node]) -> Array:
	var out: Array = []
	for probe: Node in probes:
		out.append(String(probe.name))
	return out


#Records every move of money the way a ledger screen would.
class MoneyLog extends RefCounted:
	var rows: Array[Dictionary] = []

	func on_money(delta: int, reason: String, label: String) -> void:
		rows.append({"delta": delta, "reason": reason, "label": label})


#A game_started receiver that names one handler for start_sliced and records which ran.
class SlicedProbe extends RefCounted:
	signal ping
	var trail: Array[String] = []

	func _on_game_started() -> void:
		trail.append("plain")

	func other() -> void:
		trail.append("other")

	func start_sliced_for() -> StringName:
		return &"_on_game_started"

	func start_sliced(_pace: LoadPace) -> void:
		trail.append("sliced")


#A tick receiver that records the minute and its own name.
class TickProbe extends Node:
	var ticks: Array[int] = []
	var trail: Array = []

	func tick(now: int) -> void:
		ticks.append(now)
		trail.append(String(name))
