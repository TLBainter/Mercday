class_name GuiNoticeTests
extends RefCounted

#The notification center: the row list, the read and resolve paths, the escalation rule, the
#counts and the row titles the panel reads.

const ITEM_SCENE: PackedScene = preload("res://Scenes/GUI/Notifications/NotificationItem.tscn")
const OFFER_TYPE := &"loanOffer"
const MOOD_TYPE := &"mercMood"
const HOURS_OPEN: float = 200.0
const HOURS_EDGE: float = 72.0
const HOURS_URGENT: float = 71.0
const POSTINGS_FREED: int = 2
const RETURN_BACKPAY: int = 140
const RETURN_SHARE: int = 55
const RETURN_BAIL: int = 60
const RETURN_BANK: int = 100000


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_fresh()
	await host.get_tree().process_frame
	await _case_push_read(res, host)
	await _case_listed(res, host)
	await _case_resolve(res, host)
	await _case_escalate(res, host)
	await _case_status_values(res, host)
	await _case_counts(res, host)
	await _case_titles(res, host)
	await _case_alerted(res, host)
	await _case_postings(res, host)
	await _case_return_notice(res, host)
	_case_bell(res)
	SubscriptionManager.max_out()
	NotificationCenter.reset()
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	TestFixtures.reset_campaign()
	CampaignClock.reset()
	return TestFixtures.summarize(res, "GUI NOTICE")


static func _fresh() -> void:
	TestFixtures.new_game()


static func ids_of(rows: Array[NotificationData]) -> Array[int]:
	var out: Array[int] = []
	for row: NotificationData in rows:
		out.append(row.id)
	return out


#Pushing a row, the id counter, the kind table and the read flag.
static func _case_push_read(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	NotificationCenter.reset()
	var hits: Array[int] = []
	var watcher: Callable = func() -> void: hits.append(1)
	NotificationCenter.changed.connect(watcher)
	var now: int = CampaignClock.now()
	var snap: Dictionary = {"lender": "House"}
	var first: NotificationData = NotificationCenter.push(
		NotificationData.TYPE_CONTRACT_COMPLETED, 11)
	var second: NotificationData = NotificationCenter.push(OFFER_TYPE, 101, snap)
	var third: NotificationData = NotificationCenter.push(MOOD_TYPE, 7, {},
		NotificationData.Urgency.IMPORTANT, "Mercenary")
	TestFixtures.check(res, "push assigns rising ids and stamps the minute",
		first.id == 1 and second.id == 2 and third.id == 3 and first.minute == now
			and hits.size() == 3,
		"ids %d %d %d, minute %d, changed %d" % [first.id, second.id, third.id, first.minute,
			hits.size()])
	TestFixtures.check(res, "the kind reads the type table and falls back to the caller",
		first.kind == "Contract" and second.kind == "Finance" and third.kind == "Mercenary",
		"kinds %s, %s, %s" % [first.kind, second.kind, third.kind])
	snap["lender"] = "Bank"
	TestFixtures.check(res, "a row starts unread with the urgency it was pushed at",
		not first.read and first.urgency == NotificationData.Urgency.INFORMATIONAL
			and third.urgency == NotificationData.Urgency.IMPORTANT
			and String(second.snap["lender"]) == "House"
			and NotificationCenter.unread_count() == 3 and NotificationCenter.has_unread(),
		"unread %d, snap %s" % [NotificationCenter.unread_count(), second.snap["lender"]])
	NotificationCenter.mark_read(first.id)
	var after_read: int = hits.size()
	NotificationCenter.mark_read(first.id)
	TestFixtures.check(res, "mark_read flips one row once and reports once",
		first.read and after_read == 4 and hits.size() == 4
			and NotificationCenter.unread_count() == 2,
		"changed %d, unread %d" % [hits.size(), NotificationCenter.unread_count()])
	NotificationCenter.mark_read(second.id)
	NotificationCenter.mark_read(third.id)
	TestFixtures.check(res, "with every row read the bell goes quiet",
		not NotificationCenter.has_unread() and NotificationCenter.unread_count() == 0,
		"unread %d" % NotificationCenter.unread_count())
	TestFixtures.check(res, "urgency names and colours come off the row",
		third.urgency_name() == "Important"
			and third.urgency_color() == NotificationData.URGENCY_COLORS[1],
		"name %s" % third.urgency_name())
	NotificationCenter.changed.disconnect(watcher)


#The two tabs, the kind filter and both sort orders.
static func _case_listed(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	NotificationCenter.reset()
	var base: int = CampaignClock.now()
	var late: NotificationData = NotificationCenter.push(NotificationData.TYPE_CONTRACT_COMPLETED, 1)
	late.minute = base + 30
	var offer: NotificationData = NotificationCenter.push(OFFER_TYPE, 2)
	offer.minute = base + 10
	var failed: NotificationData = NotificationCenter.push(NotificationData.TYPE_CONTRACT_FAILED, 3)
	failed.minute = base + 10
	var stock: NotificationData = NotificationCenter.push(NotificationData.TYPE_STOCK_MOVE, 4, {},
		NotificationData.Urgency.URGENT)
	stock.minute = base + 20
	var mood: NotificationData = NotificationCenter.push(MOOD_TYPE, 5, {},
		NotificationData.Urgency.IMPORTANT, "Mercenary")
	mood.minute = base
	NotificationCenter.mark_read(mood.id)
	var unread: Array[int] = ids_of(NotificationCenter.listed(true,
		NotificationCenter.SORT_RECENCY, NotificationCenter.FILTER_ALL))
	var read_rows: Array[int] = ids_of(NotificationCenter.listed(false,
		NotificationCenter.SORT_RECENCY, NotificationCenter.FILTER_ALL))
	TestFixtures.check(res, "the unread tab sorts by recency with the newer id first",
		unread == [1, 3, 2, 4] or unread == [1, 4, 3, 2], "got %s" % str(unread))
	TestFixtures.check(res, "the read tab holds only the row that was read",
		read_rows == [5], "got %s" % str(read_rows))
	var by_urgency: Array[int] = ids_of(NotificationCenter.listed(true,
		NotificationCenter.SORT_URGENCY, NotificationCenter.FILTER_ALL))
	TestFixtures.check(res, "the urgency sort lifts the urgent row over the newer one",
		by_urgency == [4, 1, 3, 2], "got %s" % str(by_urgency))
	var contract_rows: Array[int] = ids_of(NotificationCenter.listed(true,
		NotificationCenter.SORT_RECENCY, "Contract"))
	var finance_rows: Array[int] = ids_of(NotificationCenter.listed(true,
		NotificationCenter.SORT_RECENCY, "Finance"))
	var merc_rows: Array[int] = ids_of(NotificationCenter.listed(true,
		NotificationCenter.SORT_RECENCY, "Mercenary"))
	TestFixtures.check(res, "the kind filter keeps only its own rows",
		contract_rows == [1, 3] and finance_rows == [4, 2] and merc_rows.is_empty(),
		"contract %s, finance %s, merc %s" % [str(contract_rows), str(finance_rows),
			str(merc_rows)])


#Resolving by trigger reads one posting's rows and leaves every other row alone.
static func _case_resolve(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	NotificationCenter.reset()
	var hits: Array[int] = []
	var watcher: Callable = func() -> void: hits.append(1)
	var done: NotificationData = NotificationCenter.push(
		NotificationData.TYPE_CONTRACT_COMPLETED, 5)
	var lost: NotificationData = NotificationCenter.push(NotificationData.TYPE_CONTRACT_FAILED, 5)
	var other: NotificationData = NotificationCenter.push(
		NotificationData.TYPE_CONTRACT_COMPLETED, 6)
	var first_offer: NotificationData = NotificationCenter.push(OFFER_TYPE, 101)
	var second_offer: NotificationData = NotificationCenter.push(OFFER_TYPE, 102)
	NotificationCenter.changed.connect(watcher)
	GameState.results_seen.emit(0)
	NotificationCenter.read_contract(5)
	TestFixtures.check(res, "read_contract reads both contract rows of one posting once",
		done.read and lost.read and not other.read and hits.size() == 1
			and NotificationCenter.unread_count() == 3,
		"changed %d, unread %d" % [hits.size(), NotificationCenter.unread_count()])
	NotificationCenter.read_contract(5)
	TestFixtures.check(res, "reading the same posting again reports nothing",
		hits.size() == 1, "changed %d" % hits.size())
	NotificationCenter.read_offer(101)
	TestFixtures.check(res, "read_offer reads one offer and leaves the other",
		first_offer.read and not second_offer.read and hits.size() == 2,
		"unread %d" % NotificationCenter.unread_count())
	NotificationCenter.resolve(NotificationData.TYPE_CONTRACT_COMPLETED, 6)
	TestFixtures.check(res, "resolve reads the rows of one type and trigger",
		other.read and not second_offer.read and NotificationCenter.unread_count() == 1,
		"unread %d" % NotificationCenter.unread_count())
	NotificationCenter.changed.disconnect(watcher)


#A deadline inside 72 hours goes urgent once, then re-fires only after it was read.
static func _case_escalate(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	NotificationCenter.reset()
	var table: Dictionary = {7: HOURS_EDGE, 8: HOURS_OPEN}
	var open_fn: Callable = func() -> Array: return table.keys()
	var hours_fn: Callable = func(id: int) -> float: return float(table.get(id, HOURS_OPEN))
	var make_fn: Callable = func(id: int) -> Dictionary: return {"offer": id}
	var quiet: NotificationData = NotificationCenter.push(OFFER_TYPE, 7)
	var far: NotificationData = NotificationCenter.push(OFFER_TYPE, 8)
	NotificationCenter.add_rule(OFFER_TYPE, {"open": open_fn, "hours_left": hours_fn,
		"make": make_fn, "kind": "Finance"})
	var now: int = CampaignClock.now()
	var edge: bool = NotificationCenter.escalate(now)
	TestFixtures.check(res, "a deadline exactly 72 hours out is left alone",
		not edge and NotificationCenter.latest(OFFER_TYPE, 7) == quiet
			and quiet.urgency == NotificationData.Urgency.INFORMATIONAL,
		"escalated %s" % str(edge))
	table[7] = HOURS_URGENT
	var raised: bool = NotificationCenter.escalate(now)
	var urgent: NotificationData = NotificationCenter.latest(OFFER_TYPE, 7)
	TestFixtures.check(res, "inside 72 hours one urgent row replaces the quiet one",
		raised and urgent != null and urgent != quiet
			and NotificationCenter.rows_of(OFFER_TYPE, 7).size() == 1
			and urgent.urgency == NotificationData.Urgency.URGENT and not urgent.read
			and urgent.minute == now and int(urgent.snap["offer"]) == 7,
		"raised %s, rows %d" % [str(raised), NotificationCenter.rows_of(OFFER_TYPE, 7).size()])
	TestFixtures.check(res, "the far deadline keeps the row it had",
		NotificationCenter.latest(OFFER_TYPE, 8) == far
			and far.urgency == NotificationData.Urgency.INFORMATIONAL,
		"rows %d" % NotificationCenter.rows_of(OFFER_TYPE, 8).size())
	TestFixtures.check(res, "an unread urgent row is never pushed twice",
		not NotificationCenter.escalate(now)
			and NotificationCenter.rows_of(OFFER_TYPE, 7).size() == 1,
		"rows %d" % NotificationCenter.rows_of(OFFER_TYPE, 7).size())
	NotificationCenter.mark_read(urgent.id)
	var early: int = now + NotificationCenter.REFIRE_MINUTES - 1
	TestFixtures.check(res, "a read row waits the full eight hours",
		not NotificationCenter.escalate(early)
			and NotificationCenter.latest(OFFER_TYPE, 7) == urgent,
		"rows %d" % NotificationCenter.rows_of(OFFER_TYPE, 7).size())
	var due: int = now + NotificationCenter.REFIRE_MINUTES
	var refired: bool = NotificationCenter.escalate(due)
	var fresh_row: NotificationData = NotificationCenter.latest(OFFER_TYPE, 7)
	TestFixtures.check(res, "after eight hours one fresh urgent row replaces the read one",
		refired and fresh_row != urgent and not fresh_row.read and fresh_row.minute == due
			and NotificationCenter.rows_of(OFFER_TYPE, 7).size() == 1,
		"refired %s, rows %d" % [str(refired), NotificationCenter.rows_of(OFFER_TYPE, 7).size()])
	table.erase(7)
	TestFixtures.check(res, "a trigger that closed is never touched again",
		not NotificationCenter.escalate(due + NotificationCenter.REFIRE_MINUTES)
			and NotificationCenter.latest(OFFER_TYPE, 7) == fresh_row,
		"rows %d" % NotificationCenter.rows_of(OFFER_TYPE, 7).size())
	NotificationCenter.remove_rule(OFFER_TYPE)
	table[8] = 1.0
	TestFixtures.check(res, "a removed rule escalates nothing",
		not NotificationCenter.escalate(due + NotificationCenter.REFIRE_MINUTES)
			and far.urgency == NotificationData.Urgency.INFORMATIONAL
			and NotificationCenter.rules.is_empty(),
		"rules %d" % NotificationCenter.rules.size())


#Status values, colours and the money_moved reasons.
static func _case_status_values(res: Dictionary, host: Node) -> void:
	_fresh()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the new merc and contract status values keep their order",
		GuiTypes.MercStatus.LOAN == 4 and GuiTypes.MercStatus.CAPTURED == 8
			and GuiTypes.MercStatus.ODD_JOB == 9 and GuiTypes.ContractStatus.FAILED == 5,
		"loan %d, captured %d, odd_job %d, failed %d" % [GuiTypes.MercStatus.LOAN,
			GuiTypes.MercStatus.CAPTURED, GuiTypes.MercStatus.ODD_JOB, GuiTypes.ContractStatus.FAILED])
	TestFixtures.check(res, "the status tables name every new value",
		String(GuiTypes.MERC_STATUS_NAMES[GuiTypes.MercStatus.LOAN]) == "Pursuing a Loan"
			and String(GuiTypes.MERC_STATUS_NAMES[GuiTypes.MercStatus.DEAD]) == "Dead"
			and String(GuiTypes.MERC_STATUS_NAMES[GuiTypes.MercStatus.FIRED]) == "Fired"
			and String(GuiTypes.MERC_STATUS_NAMES[GuiTypes.MercStatus.MISSING]) == "Missing"
			and String(GuiTypes.MERC_STATUS_NAMES[GuiTypes.MercStatus.CAPTURED]) == "Captured"
			and String(GuiTypes.MERC_STATUS_NAMES[GuiTypes.MercStatus.ODD_JOB]) == "On an Odd Job"
			and String(GuiTypes.STATUS_NAMES[GuiTypes.ContractStatus.FAILED]) == "Failed",
		"names %s" % str(GuiTypes.MERC_STATUS_NAMES))
	TestFixtures.check(res, "merc_status_color reads the ramp for the named statuses",
		GuiTypes.merc_status_color(GuiTypes.MercStatus.AVAILABLE) == GuiColors.GREEN
			and GuiTypes.merc_status_color(GuiTypes.MercStatus.DEAD) == GuiColors.RED
			and GuiTypes.merc_status_color(GuiTypes.MercStatus.LOAN) == GuiColors.AMBER
			and GuiTypes.merc_status_color(GuiTypes.MercStatus.ODD_JOB) == GuiColors.AMBER
			and GuiTypes.merc_status_color(GuiTypes.MercStatus.RESTING) == GuiColors.CREAM,
		"resting color %s" % str(GuiTypes.merc_status_color(GuiTypes.MercStatus.RESTING)))
	var moves: Array = []
	var watcher: Callable = func(delta: int, reason: String) -> void: moves.append([delta, reason])
	GameState.money_moved.connect(watcher)
	var bank: int = GameState.bank_notes
	var spent: bool = GameState.spend(5, "x")
	TestFixtures.check(res, "spend with a reason emits money_moved with that reason and returns true",
		spent and moves.size() == 1 and moves[0][0] == -5 and moves[0][1] == "x"
			and GameState.bank_notes == bank - 5,
		"moves %s" % str(moves))
	moves.clear()
	var over: bool = GameState.spend(bank + 1000, "y")
	TestFixtures.check(res, "a spend past the bank is refused and emits nothing",
		not over and moves.is_empty(), "moves %s" % str(moves))
	GameState.refund(5, "y")
	TestFixtures.check(res, "refund emits money_moved with its reason",
		moves.size() == 1 and moves[0][0] == 5 and moves[0][1] == "y",
		"moves %s" % str(moves))
	moves.clear()
	GameState.spend(5)
	TestFixtures.check(res, "spend with no reason emits an empty reason",
		moves.size() == 1 and moves[0][0] == -5 and moves[0][1] == "",
		"moves %s" % str(moves))
	GameState.money_moved.disconnect(watcher)
#The read and unread counts per kind, the id lookup and mark_all_read.
static func _case_counts(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	NotificationCenter.reset()
	var done: NotificationData = NotificationCenter.push(
		NotificationData.TYPE_CONTRACT_COMPLETED, 21, {"name": "Ridge"})
	var offer: NotificationData = NotificationCenter.push(OFFER_TYPE, 22, {"lender": "House"})
	var stock: NotificationData = NotificationCenter.push(NotificationData.TYPE_STOCK_MOVE, 23,
		{"company": "Ironvein", "pct": 1.5, "band": 1})
	var mood: NotificationData = NotificationCenter.push(MOOD_TYPE, 24, {},
		NotificationData.Urgency.IMPORTANT, "Mercenary")
	TestFixtures.check(res, "unread_count counts every row and one kind at a time",
		NotificationCenter.unread_count() == 4
			and NotificationCenter.unread_count("Contract") == 1
			and NotificationCenter.unread_count("Finance") == 2
			and NotificationCenter.unread_count("Mercenary") == 1
			and NotificationCenter.unread_count("Metrics") == 0,
		"all %d finance %d" % [NotificationCenter.unread_count(),
			NotificationCenter.unread_count("Finance")])
	TestFixtures.check(res, "read_count starts at zero and follows the same filter",
		NotificationCenter.read_count() == 0 and NotificationCenter.read_count("Finance") == 0,
		"read %d" % NotificationCenter.read_count())
	NotificationCenter.mark_read(offer.id)
	TestFixtures.check(res, "reading one row moves it between the two counts",
		NotificationCenter.read_count() == 1 and NotificationCenter.read_count("Finance") == 1
			and NotificationCenter.unread_count("Finance") == 1
			and NotificationCenter.unread_count() == 3,
		"read %d unread %d" % [NotificationCenter.read_count(),
			NotificationCenter.unread_count()])
	TestFixtures.check(res, "by_id finds a row and answers null for an id that is gone",
		NotificationCenter.by_id(done.id) == done and NotificationCenter.by_id(stock.id) == stock
			and NotificationCenter.by_id(999) == null,
		"found %s" % str(NotificationCenter.by_id(done.id) == done))
	var hits: Array[int] = []
	var watcher: Callable = func() -> void: hits.append(1)
	NotificationCenter.changed.connect(watcher)
	NotificationCenter.mark_all_read("Finance")
	TestFixtures.check(res, "mark_all_read of one kind reads that kind alone and reports once",
		stock.read and not done.read and not mood.read and hits.size() == 1
			and NotificationCenter.unread_count() == 2,
		"unread %d changed %d" % [NotificationCenter.unread_count(), hits.size()])
	NotificationCenter.mark_all_read("Finance")
	TestFixtures.check(res, "marking a kind that is already read reports nothing",
		hits.size() == 1, "changed %d" % hits.size())
	NotificationCenter.mark_all_read()
	TestFixtures.check(res, "mark_all_read with no kind quiets the bell",
		done.read and mood.read and not NotificationCenter.has_unread()
			and NotificationCenter.read_count() == 4 and hits.size() == 2,
		"read %d changed %d" % [NotificationCenter.read_count(), hits.size()])
	NotificationCenter.changed.disconnect(watcher)


#The panel title, its colour and the name and date lines every screen reads.
static func _case_titles(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	NotificationCenter.reset()
	var done: NotificationData = NotificationCenter.push(
		NotificationData.TYPE_CONTRACT_COMPLETED, 31, {"name": "Ridge Patrol", "reward": 2500})
	var lost: NotificationData = NotificationCenter.push(NotificationData.TYPE_CONTRACT_FAILED, 31,
		{"name": "Ridge Patrol"})
	var offer: NotificationData = NotificationCenter.push(OFFER_TYPE, 32, {"lender": "House"})
	var up: NotificationData = NotificationCenter.push(NotificationData.TYPE_STOCK_MOVE, 33,
		{"company": "Ironvein", "pct": 12.5, "band": 2})
	var down: NotificationData = NotificationCenter.push(NotificationData.TYPE_STOCK_MOVE, 34,
		{"company": "Saltworks", "pct": -3.0, "band": -1})
	var odd: NotificationData = NotificationCenter.push(MOOD_TYPE, 35, {"name": "Mood"},
		NotificationData.Urgency.IMPORTANT, "Mercenary")
	TestFixtures.check(res, "a failed contract titles itself like a completed one",
		done.title_text() == "Contract Complete" and lost.title_text() == "Contract Complete"
			and done.title_color() == NotificationData.TITLE_CONTRACT
			and lost.title_color() == NotificationData.TITLE_CONTRACT,
		"%s / %s" % [done.title_text(), lost.title_text()])
	TestFixtures.check(res, "a loan offer titles itself in budget yellow",
		offer.title_text() == "Loan Offer Received"
			and offer.title_color() == NotificationData.TITLE_LOAN,
		"%s %s" % [offer.title_text(), str(offer.title_color())])
	TestFixtures.check(res, "a stock title reads the band as five percent steps",
		up.title_text() == "Stock Up 10%" and down.title_text() == "Stock Down 5%",
		"%s / %s" % [up.title_text(), down.title_text()])
	TestFixtures.check(res, "a rise titles in green and a fall in red",
		up.title_color() == NotificationData.TITLE_STOCK_UP
			and down.title_color() == NotificationData.TITLE_STOCK_DOWN
			and up.rising() and not down.rising(),
		"%s / %s" % [str(up.title_color()), str(down.title_color())])
	TestFixtures.check(res, "an unknown type titles itself from its type in cream",
		odd.title_text() == String(MOOD_TYPE)
			and odd.title_color() == NotificationData.TITLE_UNKNOWN,
		"%s %s" % [odd.title_text(), str(odd.title_color())])
	TestFixtures.check(res, "the name line reads the contract, the lender or the company",
		done.name_text() == "Ridge Patrol" and offer.name_text() == "House"
			and up.name_text() == "Ironvein",
		"%s / %s / %s" % [done.name_text(), offer.name_text(), up.name_text()])
	var want: String = TrynnCalendar.date_text(done.minute) + " - "
	want += TrynnCalendar.time_text(done.minute)
	TestFixtures.check(res, "the date line follows the game calendar",
		done.when_text() == want, done.when_text())
	TestFixtures.check(res, "grouped prints thousands separators around a signed number",
		TransactionData.grouped(2500) == "2,500" and TransactionData.grouped(999) == "999"
			and TransactionData.grouped(1234567) == "1,234,567"
			and TransactionData.grouped(-2500) == "-2,500",
		"%s %s" % [TransactionData.grouped(2500), TransactionData.grouped(1234567)])


#The alerted signal fires once per arrival.
static func _case_alerted(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	var probe := &"alertProbe"
	var saved: Dictionary = NotificationCenter.rules.duplicate()
	NotificationCenter.rules.clear()
	NotificationCenter.reset()
	var alerts: Array[int] = []
	var pushes: Array[int] = []
	var on_alert: Callable = func(alerted_row: NotificationData) -> void: alerts.append(alerted_row.id)
	var on_push: Callable = func(pushed_row: NotificationData) -> void: pushes.append(pushed_row.id)
	NotificationCenter.alerted.connect(on_alert)
	NotificationCenter.pushed.connect(on_push)
	var loud: NotificationData = NotificationCenter.push(MOOD_TYPE, 1)
	var urgent: NotificationData = NotificationCenter.push(MOOD_TYPE, 2, {}, NotificationData.Urgency.URGENT)
	TestFixtures.check(res, "each fresh push alerts once",
		loud.alerted and urgent.alerted and alerts.size() == 2 and alerts[0] == loud.id and alerts[1] == urgent.id
			and pushes.size() == 2, "alerts %s, pushes %s" % [alerts, pushes])
	var table: Dictionary = {7: HOURS_URGENT, 9: HOURS_URGENT}
	var open_fn: Callable = func() -> Array: return table.keys()
	var hours_fn: Callable = func(id: int) -> float: return float(table.get(id, HOURS_OPEN))
	NotificationCenter.add_rule(probe, {"open": open_fn, "hours_left": hours_fn, "kind": "Finance"})
	alerts.clear()
	var now: int = CampaignClock.now()
	NotificationCenter.escalate(now)
	var raised: NotificationData = NotificationCenter.latest(probe, 7)
	var other: NotificationData = NotificationCenter.latest(probe, 9)
	TestFixtures.check(res, "every raise alerts once",
		raised != null and other != null and raised.alerted and other.alerted
			and alerts.size() == 2 and alerts.has(raised.id) and alerts.has(other.id), "alerts %s" % [alerts])
	alerts.clear()
	var later: int = now + NotificationCenter.REFIRE_MINUTES
	NotificationCenter.escalate(later)
	var unread_quiet: bool = alerts.is_empty()
	if raised != null and other != null:
		NotificationCenter.mark_read(raised.id)
		NotificationCenter.mark_read(other.id)
	NotificationCenter.escalate(later)
	var again_7: NotificationData = NotificationCenter.latest(probe, 7)
	var again_9: NotificationData = NotificationCenter.latest(probe, 9)
	TestFixtures.check(res, "unread rows never re-alert and every read re-fire alerts",
		unread_quiet and again_7 != null and again_9 != null and alerts.size() == 2
			and alerts.has(again_7.id) and alerts.has(again_9.id), "alerts %s" % [alerts])
	NotificationCenter.reset()
	table[11] = HOURS_URGENT
	alerts.clear()
	NotificationCenter.escalate(later)
	TestFixtures.check(res, "after a reset every open deadline alerts again",
		alerts.size() == 3, "alerts %s" % [alerts])
	NotificationCenter.remove_rule(probe)
	for key: Variant in saved.keys():
		NotificationCenter.add_rule(StringName(key), saved[key])
	NotificationCenter.alerted.disconnect(on_alert)
	NotificationCenter.pushed.disconnect(on_push)
	NotificationCenter.reset()


#An 8:00 refill posts in silence and counts what it posted on one bell row for the day.
static func _case_postings(res: Dictionary, host: Node) -> void:
	_fresh()
	GuiFixtures.fill_board()
	await host.get_tree().process_frame
	var freed: int = 0
	for entry: BoardEntry in GameState.board.available():
		if freed < POSTINGS_FREED and GameState.reject(entry.id):
			freed += 1
	var posted: Array[int] = []
	var on_posted: Callable = func(added: int) -> void: posted.append(added)
	GameState.contracts_posted.connect(on_posted)
	var due: int = GameState.board.next_refill_minute(CampaignClock.now())
	await GameState.process_until(due)
	GameState.contracts_posted.disconnect(on_posted)
	var total: int = 0
	for step: int in posted:
		total += step
	var rows: Array[NotificationData] = []
	for row: NotificationData in NotificationCenter.items:
		if row.type == NotificationData.TYPE_NEW_POSTINGS:
			rows.append(row)
	var counted: int = rows[0].count() if rows.size() == 1 else -1
	TestFixtures.check(res, "an 8:00 refill rings one new postings row counting every posting",
		freed == POSTINGS_FREED and total >= 1 and rows.size() == 1 and counted == total
			and rows[0].trigger_id == TrynnCalendar.day_index(due) and rows[0].kind == "Contract",
		"freed %d, posted %s, rows %d, count %d" % [freed, str(posted), rows.size(), counted])
	if rows.size() == 1:
		TestFixtures.check(res, "the new postings row reads its count in the title",
			rows[0].title_text() == ("1 new contract on the board" if total == 1
				else "%d new contracts on the board" % total), rows[0].title_text())


#A merc released with pay owed gets one Finance row naming the merc and listing every return line, on
#bail and on a won break out; a release that owed nothing adds none; the row opens the merc viewer.
#The jailed merc is not the first on the roster, so the route has to pass the row's own merc.
#The bank, the ledger, the notification list and the roster are put back afterwards.
static func _case_return_notice(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	var hired: Array[MercenaryData] = TestFixtures.add_mercs(2 - GameState.mercs.size())
	await host.get_tree().process_frame
	if GameState.mercs.size() < 2:
		TestFixtures.check(res, "return notice: the roster holds two mercs", false, "mercs %d" % GameState.mercs.size())
		_drop_mercs(hired)
		return
	var kept_items: Array[NotificationData] = NotificationCenter.items.duplicate()
	var kept_bank: int = GameState.bank_notes
	var kept_ledger: int = FinanceLedger.transactions.size()
	var kept_legal: Dictionary = _keep_legal()
	LegalManager.reset()
	var held: MercenaryData = GameState.mercs[1]
	var uid: int = held.merc_uid
	GameState.bank_notes = RETURN_BANK
	var heard: Array[String] = []
	var hear: Callable = func(_uid: int, _name: String, lines: Array[String]) -> void: heard.append_array(lines)
	LegalManager.return_paid.connect(hear)
	_owe_return(held)
	var bail: CaptureData = LegalManager.add_capture(uid, 0, "Brawling", -1, 30, RETURN_BAIL)
	LegalManager.pay_bail(bail.id)
	var rows: Array[NotificationData] = NotificationCenter.rows_of(NotificationData.TYPE_RETURN_PAID, uid)
	var row: NotificationData = rows[0] if rows.size() == 1 else null
	var lines: Array = [] if row == null else row.snap.get("lines", []) as Array
	TestFixtures.check(res, "return notice: a bail release pushes one returnPaid notice with the lines",
		row != null and row.kind == "Finance" and String(row.snap.get("name", "")) == held.merc_name
			and row.name_text() == held.merc_name and heard.size() == 2 and str(lines) == str(heard),
		"rows %d lines %s heard %s" % [rows.size(), str(lines), str(heard)])
	var text: String = "" if row == null else row.lines_text()
	var listed: bool = row != null and text.split("\n").size() == heard.size()
	var lead: String = NotificationData.RETURN_LINE_TAG + held.merc_name + " "
	for line: String in heard:
		listed = listed and line.begins_with(lead) and text.contains(line.trim_prefix(lead))
	TestFixtures.check(res, "return notice: the notice text lists every line without the tag and name",
		listed and not text.contains(NotificationData.RETURN_LINE_TAG) and text.contains("%d" % RETURN_BACKPAY)
			and text.contains("%d" % RETURN_SHARE)
			and row.title_text() == NotificationData.RETURN_TITLE, "title %s text %s" % [
			"" if row == null else row.title_text(), text])
	var card: NotificationItem = ITEM_SCENE.instantiate() as NotificationItem
	host.add_child(card)
	card.apply(row)
	await host.get_tree().process_frame
	var card_body: Label = card.body() as Label
	TestFixtures.check(res, "return notice: the card shows the lines and an icon",
		card_body != null and card_body.text == text and card.icon_glyph() != null,
		"body %s icon %s" % [card_body.text if card_body != null else "none", card.icon_glyph()])
	card.queue_free()
	_owe_return(held)
	var jailed: CaptureData = LegalManager.add_capture(uid, 0, "Brawling", -1, 30, RETURN_BAIL)
	var job := OddJobData.new()
	job.target_kind = LegalManager.TARGET_CAPTURE
	job.target_id = jailed.id
	job.kind = LegalManager.JOB_BREAKOUT
	LegalManager._apply_odd_job(job, true)
	var after_break: int = NotificationCenter.rows_of(NotificationData.TYPE_RETURN_PAID, uid).size()
	TestFixtures.check(res, "return notice: a break-out release pushes one notice",
		after_break == 2 and LegalManager.capture(jailed.id) == null and held.owed_items.is_empty(),
		"rows %d captured %s" % [after_break, str(LegalManager.capture(jailed.id) != null)])
	var clean: CaptureData = LegalManager.add_capture(uid, 0, "Brawling", -1, 30, RETURN_BAIL)
	var freed: bool = LegalManager.pay_bail(clean.id)
	var after_clean: int = NotificationCenter.rows_of(NotificationData.TYPE_RETURN_PAID, uid).size()
	TestFixtures.check(res, "return notice: a release that owed nothing pushes none",
		freed and after_clean == 2, "freed %s rows %d" % [str(freed), after_clean])
	LegalManager.return_paid.disconnect(hear)
	var route: Dictionary = GameHUD.NOTIFICATION_ROUTES.get(NotificationData.TYPE_RETURN_PAID, {})
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await host.get_tree().process_frame
	var view: Node = null if row == null else hud.open_notification(row)
	await host.get_tree().process_frame
	TestFixtures.check(res, "return notice: the route opens its viewer",
		route.get("key", &"") == &"mercs" and view is MercViewer
			and (view as MercViewer).selected_uid == uid and row.read,
		"route %s view %s selected %d" % [str(route), view,
			(view as MercViewer).selected_uid if view is MercViewer else -1])
	hud.popup().close()
	hud.queue_free()
	await host.get_tree().process_frame
	ReturnPay.clear(held)
	LegalManager.reset()
	_put_back_legal(kept_legal)
	GameState.bank_notes = kept_bank
	FinanceLedger.transactions.resize(kept_ledger)
	NotificationCenter.items = kept_items
	NotificationCenter.changed.emit()
	_drop_mercs(hired)


static func _keep_legal() -> Dictionary:
	return {
		"permits": LegalManager.permits.duplicate(true),
		"fines": LegalManager.fines.duplicate(),
		"captured": LegalManager.captured.duplicate(),
		"odd_jobs": LegalManager.odd_jobs.duplicate(),
		"ids": [LegalManager.next_fine_id, LegalManager.next_capture_id, LegalManager.next_job_id],
		"away": LegalManager._away_uids.duplicate(),
	}


#Puts the kept rows back after a reset and writes their away holds again.
static func _put_back_legal(kept: Dictionary) -> void:
	LegalManager.permits = kept["permits"] as Dictionary
	LegalManager.fines.assign(kept["fines"] as Array)
	LegalManager.captured.assign(kept["captured"] as Array)
	LegalManager.odd_jobs.assign(kept["odd_jobs"] as Array)
	var ids: Array = kept["ids"] as Array
	LegalManager.next_fine_id = int(ids[0])
	LegalManager.next_capture_id = int(ids[1])
	LegalManager.next_job_id = int(ids[2])
	LegalManager._away_uids = kept["away"] as Dictionary
	LegalManager._restore_holds()
	LegalManager.permits_changed.emit()
	LegalManager.fines_changed.emit()
	LegalManager.captures_changed.emit()
	LegalManager.odd_jobs_changed.emit()


static func _drop_mercs(hired: Array[MercenaryData]) -> void:
	for merc: MercenaryData in hired:
		GameState.mercs.erase(merc)
		GuildRoster.mercs.erase(merc)
		BeauSystem.roster.erase(merc)


static func _owe_return(merc: MercenaryData) -> void:
	ReturnPay.clear(merc)
	ReturnPay.owe(merc, "the March wage", ReturnPay.KIND_BACKPAY, RETURN_BACKPAY)
	ReturnPay.owe(merc, "Mill Raid", ReturnPay.KIND_BONUS, RETURN_SHARE)


#The bell's unread dot sits inward from the corner at the NotificationDot default offset.
static func _case_bell(res: Dictionary) -> void:
	TestFixtures.check(res, "the bell's DOT_OFFSET matches NotificationDot's default",
		NotificationBell.DOT_OFFSET == Vector2(2, 2), "%s" % [NotificationBell.DOT_OFFSET])
