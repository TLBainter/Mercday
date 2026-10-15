extends RefCounted
#Probe: runs the GUI clock path at VERY_FAST with no player actions and prints the life of every generated posting.

const LOOP_CAP: int = 200000
const SHORT_LIFE: int = CampaignClock.MINUTES_PER_HOUR * 12

static var _rows: Dictionary = {}


static func run(host: Node, days: int, seed_value: int) -> bool:
	_rows.clear()
	GameState.clock.set_process(false)
	GameState.start_new_game()
	GameState.seed_round(seed_value)
	GameState.contracts_posted.connect(_on_posted)
	GameState.set_speed(ClockRunner.Speed.VERY_FAST)
	var start_day: int = GameState.day()
	var calls: int = 0
	while true:
		var now: int = CampaignClock.now()
		if GameState.day() >= start_day + days and TrynnCalendar.minute_of_day(now) >= ClockRunner.DAY_START:
			break
		GameState.clock._process(1.0)
		calls += 1
		await host.get_tree().process_frame
		while GameState.clock.busy:
			await host.get_tree().process_frame
		if calls > LOOP_CAP:
			print("EXPROBE abort: call cap")
			break
	GameState.contracts_posted.disconnect(_on_posted)
	print("EXP\tid\tlocal\tkm\tcomp_h\tgen_mode\tbest\tposted_mod\tslack_m\tdl_minus_post\texp_post\tclosed\tlife")
	var lives: Array[int] = []
	for entry: BoardEntry in GameState.board.entries:
		if not _rows.has(entry.id):
			continue
		var row: Dictionary = _rows[entry.id]
		var end: int = entry.closed_minute if entry.closed_minute >= 0 else entry.expires_minute
		var life: int = end - entry.posted_minute
		lives.append(life)
		print("EXP\t%d\t%s\t%d\t%d\t%s\t%s\t%d\t%d\t%d\t%d\t%d\t%d" % [entry.id, str(row["local"]), entry.distance_km,
			entry.completion_hours, row["gen_mode"], entry.best_mode, TrynnCalendar.minute_of_day(entry.posted_minute),
			row["slack"], entry.deadline_minute - entry.posted_minute, int(row["exp_post"]) - entry.posted_minute,
			entry.closed_minute - entry.posted_minute if entry.closed_minute >= 0 else -1, life])
	lives.sort()
	var posted_days: Array[int] = []
	for entry: BoardEntry in GameState.board.entries:
		posted_days.append(TrynnCalendar.day_index(entry.posted_minute))
	var empty_days: int = 0
	for day: int in range(start_day, start_day + days):
		empty_days += 0 if posted_days.has(day) else 1
	print("EXPROBE empty_days=%d of %d" % [empty_days, days])
	var under12: int = lives.filter(func(v: int) -> bool: return v < SHORT_LIFE).size()
	var under24: int = lives.filter(func(v: int) -> bool: return v < CampaignClock.MINUTES_PER_DAY).size()
	print("EXPROBE seed=%d days=%d postings=%d under12h=%d under24h=%d min=%d median=%d max=%d" % [seed_value, days,
		lives.size(), under12, under24, lives[0] if not lives.is_empty() else -1,
		lives[lives.size() / 2] if not lives.is_empty() else -1, lives[-1] if not lives.is_empty() else -1])
	return true


static func _on_posted(_count: int) -> void:
	var now: int = CampaignClock.now()
	var centre: float = float(DailyContractRound.context(GameState.board, now)["level_centre"])
	for entry: BoardEntry in GameState.board.entries:
		if entry.posted_minute != now or _rows.has(entry.id):
			continue
		_rows[entry.id] = {"local": entry.contract != null and entry.contract.local,
			"gen_mode": GenExpense.mode_for(centre, entry.distance_km),
			"slack": GenPosting.slack_left(entry, now, centre), "exp_post": entry.expires_minute}
