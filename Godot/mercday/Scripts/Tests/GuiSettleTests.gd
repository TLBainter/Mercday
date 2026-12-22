class_name GuiSettleTests
extends RefCounted

#The contract results GameState records when a posting settles: the bonus split and who is owed a
#share, the seeded preview, one real contract driven to its end and the merc bonus a settlement pays.


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	GuiNoticeTests._fresh()
	await host.get_tree().process_frame
	await _case_result_split(res, host)
	await _case_bonus_owed(res, host)
	await _case_preview(res, host)
	await _case_settle_record(res, host)
	await _case_settle_bonus(res, host)
	await _case_settle_owed(res, host)
	await _case_owed_chip(res, host)
	await _case_bail_return(res, host)
	SubscriptionManager.max_out()
	NotificationCenter.reset()
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	TestFixtures.reset_campaign()
	CampaignClock.reset()
	return TestFixtures.summarize(res, "GUI SETTLE")


const SHIFT: int = 480
const DAY_CAP: int = 170 #map scale: the one opening posting sits 1300 km out, 155.5 days on foot there and back
const MONTH_CAP: int = 45
const TRAVEL_COST: int = 10
const BONUS_PCT: int = 10
const SETTLE_REWARD: int = 1234
#BONUS_PCT of SETTLE_REWARD, rounded down.
const SETTLE_BONUS: int = 123
#SETTLE_BONUS over one present and one departed merc, rounded down; the present merc also takes the remainder.
#The bank debits the whole SETTLE_BONUS either way.
const SETTLE_SHARE: int = 61
#The settle case sends the first merc, has the second depart and the third defect.
const SETTLE_ROSTER: int = 3
const BAIL_BACKPAY: int = 14
const BAIL_FEE: int = 40
const BAIL_BANK: int = 1000
const CHIP_SALARY: int = 7
const CHIP_BANK: int = 500
const SALARY_CHIP: String = "res://Scenes/GUI/Mercs/SalaryModule.tscn"


static func _open_entry() -> BoardEntry:
	var open: Array[BoardEntry] = GameState.board.available()
	return null if open.is_empty() else open[0]


static func _listed_ids() -> Array[int]:
	var out: Array[int] = []
	for view: ContractView in GameState.contracts:
		out.append(view.entry_id)
	return out


static func _member(uid: int, role: String, level: int, xp: int, fate: int) -> ResultMemberData:
	var member := ResultMemberData.new()
	member.uid = uid
	member.name = "M%d" % uid
	member.role = role
	member.level_before = level
	member.level_after = level
	member.xp_gained = xp
	member.fate = fate
	return member


static func _result(reward: int, expenses: int, pct: int, failed: bool) -> ContractResultData:
	var result := ContractResultData.new()
	result.entry_id = 1
	result.reward = reward
	result.listed_reward = reward
	result.expenses = expenses
	result.bonus_pct = pct
	result.failed = failed
	return result


static func _pays(result: ContractResultData) -> Array[int]:
	var out: Array[int] = []
	for member: ResultMemberData in result.members:
		out.append(member.pay)
	return out


static func _owed(result: ContractResultData) -> Array[int]:
	var out: Array[int] = []
	for member: ResultMemberData in result.members:
		out.append(member.owed)
	return out


#Every pay and owed share on a result; together they make the pool.
static func _handed(result: ContractResultData) -> int:
	var total: int = 0
	for member: ResultMemberData in result.members:
		total += member.pay + member.owed
	return total


#The money a result pays out and who the remainder goes to.
static func _case_result_split(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	var alive: int = ResultMemberData.Fate.ALIVE
	var dead: int = ResultMemberData.Fate.DEAD
	var held: int = ResultMemberData.Fate.CAPTURED
	var even: ContractResultData = _result(1000, 0, 10, false)
	even.members = [_member(1, "Leader", 2, 10, alive), _member(2, "Guide", 2, 20, alive),
		_member(3, "Escort", 2, 30, alive), _member(4, "Driver", 2, 40, alive)]
	even.pick_mvp()
	even.assign_pay()
	TestFixtures.check(res, "a bonus that divides evenly pays every living member the same",
		even.net() == 1000 and even.bonus() == 100 and _pays(even) == [25, 25, 25, 25]
			and even.mvp_member() == even.members[3],
		"net %d, bonus %d, pays %s" % [even.net(), even.bonus(), str(_pays(even))])
	var odd: ContractResultData = _result(1000, 120, 10, false)
	odd.members = [_member(1, "Leader", 2, 10, alive), _member(2, "Guide", 2, 50, alive),
		_member(3, "Escort", 2, 30, alive), _member(4, "Driver", 2, 5, dead)]
	odd.pick_mvp()
	odd.assign_pay()
	TestFixtures.check(res, "the remainder of a split goes to the MVP",
		odd.bonus() == 100 and _pays(odd) == [33, 34, 33, 0],
		"bonus %d, pays %s" % [odd.bonus(), str(_pays(odd))])
	TestFixtures.check(res, "the bonus comes off the reward and the fly leaves the expenses out",
		odd.net() == 880 and odd.guild_share() == 780 and odd.outcome_amount() == 780
			and odd.fly_amount() == 900,
		"net %d, share %d, fly %d" % [odd.net(), odd.guild_share(), odd.fly_amount()])
	var lost_mvp: ContractResultData = _result(1000, 120, 10, false)
	lost_mvp.members = [_member(1, "Leader", 2, 10, alive), _member(2, "Guide", 7, 20, alive),
		_member(3, "Escort", 3, 30, alive), _member(4, "Driver", 9, 99, dead)]
	lost_mvp.members[3].mvp = true
	lost_mvp.assign_pay()
	TestFixtures.check(res, "with the MVP dead the remainder goes to the highest level living",
		_pays(lost_mvp) == [33, 34, 33, 0],
		"pays %s" % str(_pays(lost_mvp)))
	#A 1010 reward pays a bonus of 101; the captured member counts, so a three-way split leaves 2 to place.
	var tie_leader: ContractResultData = _result(1010, 130, 10, false)
	tie_leader.members = [_member(1, "Guide", 7, 10, alive), _member(2, "Leader", 7, 20, alive),
		_member(3, "Escort", 3, 30, held)]
	tie_leader.assign_pay()
	TestFixtures.check(res, "a tie at the top level pays the remainder to the Leader",
		_pays(tie_leader) == [33, 35, 0],
		"pays %s" % str(_pays(tie_leader)))
	TestFixtures.check(res, "a captured member is owed its share and the bonus is the whole pool",
		_owed(tie_leader) == [0, 0, 33] and _handed(tie_leader) == 101 and tie_leader.bonus() == 101,
		"owed %s, handed %d, bonus %d" % [str(_owed(tie_leader)), _handed(tie_leader),
			tie_leader.bonus()])
	var tie_order: ContractResultData = _result(1010, 130, 10, false)
	tie_order.members = [_member(1, "Guide", 7, 10, alive), _member(2, "Escort", 7, 20, alive),
		_member(3, "Leader", 7, 30, dead)]
	tie_order.assign_pay()
	TestFixtures.check(res, "a tie with no living Leader pays the first tied member in the list",
		_pays(tie_order) == [51, 50, 0],
		"pays %s" % str(_pays(tie_order)))
	var ties_xp: ContractResultData = _result(1000, 0, 10, false)
	ties_xp.members = [_member(1, "Leader", 2, 40, alive), _member(2, "Guide", 2, 40, alive)]
	ties_xp.pick_mvp()
	TestFixtures.check(res, "an experience tie names the earlier member MVP",
		ties_xp.mvp_member() == ties_xp.members[0],
		"mvp %s" % str(ties_xp.mvp_member() == null))
	var failure: ContractResultData = _result(0, 150, 20, true)
	failure.members = [_member(1, "Leader", 2, 10, alive), _member(2, "Guide", 2, 20, dead),
		_member(3, "Escort", 2, 0, held)]
	failure.pick_mvp()
	failure.assign_pay()
	TestFixtures.check(res, "a failure pays no bonus and names its first living member MVP",
		failure.bonus() == 0 and failure.mvp_member() == failure.members[0] and _pays(failure) == [0, 0, 0]
			and failure.net() == -150 and failure.guild_share() == -150,
		"bonus %d, net %d" % [failure.bonus(), failure.net()])
	TestFixtures.check(res, "a failure flies nothing and still owes its expenses",
		failure.fly_amount() == 0 and failure.outcome_amount() == -150,
		"fly %d, outcome %d" % [failure.fly_amount(), failure.outcome_amount()])


#The captured and departed count in the split and are owed their share; the dead and defectors do not.
static func _case_bonus_owed(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	var alive: int = ResultMemberData.Fate.ALIVE
	var gone: int = ResultMemberData.Fate.DEPARTED
	var turned: int = ResultMemberData.Fate.DEFECTED
	var dead: int = ResultMemberData.Fate.DEAD
	var held: int = ResultMemberData.Fate.CAPTURED
	#A 1030 reward pays a bonus of 103 over three counted members: a share of 34 and a remainder of 1.
	var mixed: ContractResultData = _result(1030, 0, 10, false)
	mixed.members = [_member(1, "Leader", 2, 10, alive), _member(2, "Guide", 2, 20, gone),
		_member(3, "Escort", 2, 30, turned), _member(4, "Driver", 2, 40, dead),
		_member(5, "Scout", 2, 50, held)]
	mixed.pick_mvp()
	mixed.assign_pay()
	var names: Array[String] = []
	var away: Array[bool] = []
	for member: ResultMemberData in mixed.members:
		names.append(member.fate_name())
		away.append(member.away())
	TestFixtures.check(res, "the departed and the defected read their own fates and count as away",
		names == ["Alive", "Departed", "Defected", "Deceased", "Captured"]
			and away == [false, true, true, false, true],
		"fates %s, away %s" % [str(names), str(away)])
	var earns: Array[bool] = []
	var forfeits: Array[bool] = []
	for member: ResultMemberData in mixed.members:
		earns.append(member.earns())
		forfeits.append(member.forfeits())
	TestFixtures.check(res, "only the defector forfeits; the living, departed and captured earn a share",
		earns == [true, true, false, false, true] and forfeits == [false, false, true, false, false],
		"earns %s, forfeits %s" % [str(earns), str(forfeits)])
	TestFixtures.check(res, "the dead and the defector are not counted; the departed and captured are owed a share",
		mixed.pool() == 103 and mixed.counted().size() == 3 and mixed.share() == 34
			and _owed(mixed) == [0, 34, 0, 0, 34],
		"pool %d, counted %d, share %d, owed %s" % [mixed.pool(), mixed.counted().size(),
			mixed.share(), str(_owed(mixed))])
	TestFixtures.check(res, "the living member takes a share and the remainder; the bonus is the whole pool",
		_pays(mixed) == [35, 0, 0, 0, 0] and mixed.owed_total() == 68 and mixed.bonus() == 103
			and _handed(mixed) == mixed.pool(),
		"pays %s, owed %d, bonus %d" % [str(_pays(mixed)), mixed.owed_total(), mixed.bonus()])
	TestFixtures.check(res, "the fly and the guild share take off the whole pool",
		mixed.fly_amount() == 1030 - 103 and mixed.guild_share() == 1030 - 103,
		"fly %d, guild %d" % [mixed.fly_amount(), mixed.guild_share()])
	var first_pays: Array[int] = _pays(mixed)
	var first_owed: Array[int] = _owed(mixed)
	mixed.assign_pay()
	TestFixtures.check(res, "a second split gives the same pays and owed shares",
		_pays(mixed) == first_pays and _owed(mixed) == first_owed and _handed(mixed) == 103,
		"pays %s, owed %s" % [str(_pays(mixed)), str(_owed(mixed))])
	var all_away: ContractResultData = _result(1030, 0, 10, false)
	all_away.members = [_member(1, "Leader", 2, 10, held), _member(2, "Guide", 2, 20, gone)]
	all_away.pick_mvp()
	all_away.assign_pay()
	TestFixtures.check(res, "a success with nobody alive and free pays and owes nothing",
		all_away.pool() == 0 and all_away.bonus() == 0 and all_away.owed_total() == 0
			and _pays(all_away) == [0, 0] and _owed(all_away) == [0, 0],
		"pool %d, bonus %d, owed %s" % [all_away.pool(), all_away.bonus(), str(_owed(all_away))])
	var lost: ContractResultData = _result(0, 150, 10, true)
	lost.members = [_member(1, "Leader", 2, 10, alive), _member(2, "Guide", 2, 20, gone),
		_member(3, "Escort", 2, 30, turned)]
	lost.pick_mvp()
	lost.assign_pay()
	TestFixtures.check(res, "a failure owes the away nothing",
		lost.pool() == 0 and lost.bonus() == 0 and _owed(lost) == [0, 0, 0] and _pays(lost) == [0, 0, 0],
		"pool %d, owed %s" % [lost.pool(), str(_owed(lost))])
	var off: Array[String] = []
	var t: float = ResultsTimeline.TOLD
	for fate: int in [gone, turned]:
		var row: ResultMemberData = _member(9, "Guide", 2, 0, fate)
		if ResultsTimeline.status_color(row, t) != ResultsTimeline.CAPTURED:
			off.append("%s status" % row.fate_name())
		if ResultsTimeline.ring_color(row, t, false) != ResultsTimeline.RING_CAPTURED:
			off.append("%s ring" % row.fate_name())
		if (ResultsTimeline.portrait_gray(row, t) != ResultsTimeline.GRAY_CAPTURED
				or ResultsTimeline.portrait_brightness(row, t) != ResultsTimeline.BRIGHT_CAPTURED):
			off.append("%s filter" % row.fate_name())
		var bars: Texture2D = ResultsGlyphs.overlay_for(ResultMemberData.Fate.CAPTURED)
		var want: Texture2D = Icons.baked("missing" if fate == gone else "bandit", ResultsGlyphs.OVERLAY_SCALE,
			Icons.MODE_PLAIN, true)
		if ResultsGlyphs.overlay_for(fate) != want or want == bars:
			off.append("%s overlay" % row.fate_name())
	TestFixtures.check(res, "the results screen tints the departed and the defected like the captured, the departed wear the missing icon, the defected the bandit",
		off.is_empty(), "off %s" % str(off))


#The two sample results the click-through starts from.
static func _case_preview(res: Dictionary, host: Node) -> void:
	GuiNoticeTests._fresh()
	await host.get_tree().process_frame
	var bank: int = GameState.bank_notes
	var roster: int = GameState.roster.size()
	var unread: int = NotificationCenter.unread_count()
	var seen: Array[int] = []
	var watcher: Callable = func(id: int) -> void: seen.append(id)
	GameState.results_seen.connect(watcher)
	var ids: Array[int] = ResultsPreview.seed_results()
	TestFixtures.check(res, "the preview seeds two unclaimed results",
		ids.size() == 2 and GameState.has_result(ids[0]) and GameState.has_result(ids[1])
			and GameState.is_unclaimed(ids[0]) and GameState.is_unclaimed(ids[1])
			and GameState.unclaimed_ids().size() == 2,
		"ids %s" % str(ids))
	if ids.size() < 2:
		GameState.results_seen.disconnect(watcher)
		return
	var dead: Array[String] = []
	for merc: MercenaryData in GameState.mercs:
		if merc.is_dead:
			dead.append(merc.merc_name)
	TestFixtures.check(res, "the preview costs nothing and hurts nobody",
		GameState.bank_notes == bank and GameState.roster.size() == roster and dead.is_empty(),
		"bank %d, roster %d, dead %s" % [GameState.bank_notes, GameState.roster.size(),
			str(dead)])
	var rows: Array[NotificationData] = NotificationCenter.listed(true,
		NotificationCenter.SORT_RECENCY, "Contract")
	TestFixtures.check(res, "each sample result rings the bell once",
		rows.size() == 2 and NotificationCenter.unread_count() == unread + 2,
		"rows %d, unread %d of %d" % [rows.size(), NotificationCenter.unread_count(), unread])
	var win: ContractResultData = GameState.result_of(ids[0])
	var loss: ContractResultData = GameState.result_of(ids[1])
	var expenses: int = int(round(float(win.listed_reward)
		* float(ResultsPreview.EXPENSE_PCT) / 100.0))
	TestFixtures.check(res, "the success sample pays its listed reward less the expenses",
		not win.failed and win.preview and win.reward == win.listed_reward
			and win.expenses == expenses and win.net() == win.reward - expenses
			and win.members.size() == mini(4, roster),
		"reward %d, expenses %d of %d" % [win.reward, win.expenses, win.listed_reward])
	var leader: ResultMemberData = win.members[0]
	TestFixtures.check(res, "the first sample member leads the team and levels up",
		leader.role == ContractResultData.ROLE_LEADER and leader.levelled()
			and leader.xp_before + leader.xp_gained >= leader.xp_need,
		"role %s, %d to %d" % [leader.role, leader.level_before, leader.level_after])
	var fates: Array[int] = []
	for member: ResultMemberData in loss.members:
		fates.append(member.fate)
	var want: Array[int] = [ResultMemberData.Fate.ALIVE, ResultMemberData.Fate.DEAD,
		ResultMemberData.Fate.CAPTURED, ResultMemberData.Fate.ALIVE]
	TestFixtures.check(res, "the failure sample loses one merc and has one taken",
		loss.failed and loss.reward == 0 and loss.bonus() == 0 and loss.mvp_member() != null
			and loss.mvp_member().alive() and fates == want.slice(0, loss.members.size())
			and loss.members[1].hp.x == 0 and loss.fly_amount() == 0
			and loss.outcome_amount() == -loss.expenses,
		"fates %s, hp %d, fly %d" % [str(fates), loss.members[1].hp.x, loss.fly_amount()])
	var bars: Array[String] = []
	for member: ResultMemberData in win.members:
		if member.hp_before < member.hp.x or member.ep_before < member.ep.x:
			bars.append(member.name)
	TestFixtures.check(res, "every sample bar stood higher at departure", bars.is_empty(),
		TestFixtures.detail(bars, win.members.size(), "member"))
	var listed: Array[int] = _listed_ids()
	TestFixtures.check(res, "both sample postings stay on the contract list",
		listed.has(ids[0]) and listed.has(ids[1]), "listed %s of %s" % [str(ids), str(listed)])
	var first: bool = GameState.mark_seen(ids[0])
	var again: bool = GameState.mark_seen(ids[0])
	TestFixtures.check(res, "opening a result claims it once and reads its row",
		first and not again and seen == [ids[0]] and not GameState.is_unclaimed(ids[0])
			and NotificationCenter.unread_count() == unread + 1,
		"first %s, again %s, seen %s" % [str(first), str(again), str(seen)])
	GameState.results_seen.disconnect(watcher)


#A Local posting sorts first; otherwise the walking minutes out plus on site, an unwalkable posting last.
static func _settle_minutes(e: BoardEntry) -> int:
	if e.contract != null and e.contract.local:
		return -1
	var walk: int = Reachability.entry_minutes(e, Reachability.FOOT)
	return (1 << 40) if walk < 0 else walk + Reachability.completion_minutes(e)


#One real contract driven to its end, from the departure snapshot to the claimed result.
static func _case_settle_record(res: Dictionary, host: Node) -> void:
	GuiNoticeTests._fresh()
	await host.get_tree().process_frame
	var open: Array[BoardEntry] = GameState.board.available()
	open.sort_custom(func(a: BoardEntry, b: BoardEntry) -> bool: return _settle_minutes(a) < _settle_minutes(b))
	if open.is_empty():
		TestFixtures.check(res, "the board opened a posting to drive", false, "no open posting")
		return
	var entry: BoardEntry = open.pop_front() as BoardEntry
	var uids: Array[int] = [GameState.mercs[0].merc_uid, GameState.mercs[1].merc_uid]
	var recorded: Array[int] = []
	var track: Dictionary = {"last": GameState.bank_notes, "gains": []}
	var on_result: Callable = func(id: int) -> void: recorded.append(id)
	var on_money: Callable = func(notes: int) -> void:
		(track["gains"] as Array).append(notes - int(track["last"]))
		track["last"] = notes
	GameState.results_recorded.connect(on_result)
	GameState.money_changed.connect(on_money)
	var sent: bool = GameState.dispatch(entry.id, GuiFixtures.run_for(uids, TRAVEL_COST))
	while not sent and not open.is_empty():
		entry = open.pop_front() as BoardEntry
		sent = GameState.dispatch(entry.id, GuiFixtures.run_for(uids, TRAVEL_COST))
	var cap: int = int(float(DAY_CAP * CampaignClock.MINUTES_PER_DAY) / float(SHIFT))
	var steps: int = 0
	while entry.status == BoardEntry.STATUS_ACTIVE and steps < cap:
		await GameState.process_until(CampaignClock.now() + SHIFT)
		#A frame per shift drains the deferred redraws a long walk queues; 510 shifts unbroken overflow the queue.
		await host.get_tree().process_frame
		steps += 1
	GameState.results_recorded.disconnect(on_result)
	GameState.money_changed.disconnect(on_money)
	TestFixtures.check(res, "the team went out and the run finished",
		sent and steps < cap and entry.status in [BoardEntry.STATUS_SUCCEEDED, BoardEntry.STATUS_FAILED],
		"sent %s, status %s, steps %d" % [str(sent), entry.status, steps])
	var success: bool = entry.status == BoardEntry.STATUS_SUCCEEDED
	var result: ContractResultData = GameState.result_of(entry.id)
	TestFixtures.check(res, "a settled posting records one result",
		result != null and recorded == [entry.id] and GameState.is_unclaimed(entry.id),
		"recorded %s" % str(recorded))
	if result == null: return
	var order: Array[int] = []
	for member: ResultMemberData in result.members:
		order.append(member.uid)
	TestFixtures.check(res, "the result holds the dispatched team in the order it was sent",
		order == uids and result.members[0].role == ContractResultData.ROLE_LEADER,
		"order %s of %s" % [str(order), str(uids)])
	var reward: int = entry.contract.reward_notes if success else 0
	TestFixtures.check(res, "the result carries the reward paid and the travel cost",
		result.reward == reward and result.expenses == TRAVEL_COST
			and result.listed_reward == entry.contract.reward_notes
			and result.failed == (not success) and not result.preview,
		"reward %d of %d, expenses %d" % [result.reward, reward, result.expenses])
	var gains: Array = track["gains"]
	TestFixtures.check(res, "the bank took the reward as it settled",
		gains.has(reward) if success else not gains.has(reward),
		"gains %s, reward %d" % [str(gains), reward])
	var notice_type: StringName = NotificationData.TYPE_CONTRACT_COMPLETED if success else NotificationData.TYPE_CONTRACT_FAILED
	var row: NotificationData = NotificationCenter.latest(notice_type, entry.id)
	TestFixtures.check(res, "one unread row names the posting that settled",
		row != null and not row.read and row.kind == "Contract"
			and String(row.snap["name"]) == result.name
			and int(row.snap["reward"]) == result.listed_reward,
		"row %s" % str(row == null))
	var bad: Array[String] = []
	for member: ResultMemberData in result.members:
		if member.xp_need != ExperienceSystem.XP_PER_LEVEL or member.xp_gained < 0:
			bad.append("%s xp %d of %d" % [member.name, member.xp_gained, member.xp_need])
		if member.hp.y <= 0 or member.level_after < member.level_before:
			bad.append("%s hp %s level %d" % [member.name, str(member.hp), member.level_after])
	TestFixtures.check(res, "every member reads a level, an experience need and a full bar",
		bad.is_empty(), TestFixtures.detail(bad, result.members.size(), "member"))
	var month: int = int(TrynnCalendar.date_of(CampaignClock.now())["month"])
	var days: int = 0
	while int(TrynnCalendar.date_of(CampaignClock.now())["month"]) == month and days < MONTH_CAP:
		await GameState.process_until(CampaignClock.now() + CampaignClock.MINUTES_PER_DAY)
		days += 1
	TestFixtures.check(res, "an unclaimed result keeps its posting listed past the month end",
		days < MONTH_CAP and _listed_ids().has(entry.id) and GameState.is_unclaimed(entry.id),
		"days %d, listed %s" % [days, str(_listed_ids().has(entry.id))])
	var claimed: bool = GameState.mark_seen(entry.id)
	GameState.refresh_views()
	TestFixtures.check(res, "claiming the result drops the posting off the list",
		claimed and not GameState.is_unclaimed(entry.id) and not _listed_ids().has(entry.id)
			and row.read,
		"claimed %s, listed %s" % [str(claimed), str(_listed_ids().has(entry.id))])


#Sends the first merc to the first open posting and marks the run finished with the verdict.
static func _forced_done(verdict: String) -> BoardEntry:
	var entry: BoardEntry = _open_entry()
	if entry == null or GameState.mercs.is_empty():
		return null
	var team: Array[MercenaryData] = [GameState.mercs[0]]
	var scheduler: ContractScheduler = GameState.board.activate(entry.id, team, 0,
		CampaignClock.now(), Callable())
	if scheduler == null:
		return null
	scheduler.phase = ContractScheduler.Phase.DONE
	scheduler.run.verdict = verdict
	scheduler.run.reward_paid = SETTLE_REWARD if verdict == BoardEntry.STATUS_SUCCEEDED else 0
	return entry


#Settles a finished run the way process_until does, then brings the merc home.
static func _settle_now(entry: BoardEntry) -> void:
	ContractFixtures.settle_entry(entry)
	GameState.mercs[0].on_contract = false


static func _ledger_since(count: int) -> Array[TransactionData]:
	var out: Array[TransactionData] = []
	for i: int in range(count, FinanceLedger.transactions.size()):
		out.append(FinanceLedger.transactions[i])
	return out


static func _bonus_rows(since: int) -> Array[TransactionData]:
	var out: Array[TransactionData] = []
	for row: TransactionData in _ledger_since(since):
		if row.reason == GameState.REASON_BONUS:
			out.append(row)
	return out


#A settled success banks the reward, then pays the merc bonus out of it on a ledger line
#of its own; a failure, or a success with no member alive and free, pays nothing.
static func _case_settle_bonus(res: Dictionary, host: Node) -> void:
	GuiNoticeTests._fresh()
	GuiFixtures.fill_board()
	await host.get_tree().process_frame
	BenefitsManager.set_benefit("contract", BONUS_PCT)
	var won: BoardEntry = _forced_done(BoardEntry.STATUS_SUCCEEDED)
	if won == null:
		TestFixtures.check(res, "the board opened a posting to settle", false, "no open posting")
		BenefitsManager.reset()
		return
	var bank: int = GameState.bank_notes
	var ledger: int = FinanceLedger.transactions.size()
	_settle_now(won)
	TestFixtures.check(res, "a settled success banks the reward less the merc bonus",
		won.status == BoardEntry.STATUS_SUCCEEDED
			and GameState.bank_notes == bank + SETTLE_REWARD - SETTLE_BONUS,
		"status %s, bank %d from %d" % [won.status, GameState.bank_notes, bank])
	var rows: Array[TransactionData] = _ledger_since(ledger)
	var reward_at: int = -1
	var bonus_at: int = -1
	for i: int in rows.size():
		if rows[i].reason == GameState.REASON_CONTRACT and rows[i].amount == SETTLE_REWARD:
			reward_at = i
		if rows[i].reason == GameState.REASON_BONUS:
			bonus_at = i
	var line: TransactionData = rows[bonus_at] if bonus_at >= 0 else null
	var shown: String = "none" if line == null else "%s %d" % [line.label, line.amount]
	TestFixtures.check(res, "the merc bonus leaves after the reward on a ledger line of its own",
		reward_at >= 0 and bonus_at > reward_at and line.amount == -SETTLE_BONUS
			and line.label.ends_with("Merc Bonus")
			and line.label == GameState.LABEL_BONUS % GameState.entry_name(won),
		"reward at %d, bonus at %d, line %s" % [reward_at, bonus_at, shown])
	TestFixtures.check(res, "the merc bonus ledger row files under Benefit",
		line != null and FinanceLedger.category_of(line.reason) == "Benefit",
		"category %s" % ("none" if line == null else FinanceLedger.category_of(line.reason)))
	var result: ContractResultData = GameState.result_of(won.id)
	TestFixtures.check(res, "the recorded result splits the same bonus the bank paid out",
		result != null and result.bonus_pct == BONUS_PCT and result.bonus() == SETTLE_BONUS
			and result.fly_amount() == SETTLE_REWARD - SETTLE_BONUS,
		"recorded %s" % str(result != null))
	var lost: BoardEntry = _forced_done(BoardEntry.STATUS_FAILED)
	if lost == null:
		TestFixtures.check(res, "the board opened a second posting to settle", false,
			"no open posting")
		BenefitsManager.reset()
		return
	var bank_lost: int = GameState.bank_notes
	var ledger_lost: int = FinanceLedger.transactions.size()
	_settle_now(lost)
	var bonus_lines: Array[String] = []
	for row: TransactionData in _bonus_rows(ledger_lost):
		bonus_lines.append("%s %d" % [row.label, row.amount])
	TestFixtures.check(res, "a settled failure debits no bonus and logs no bonus line",
		lost.status == BoardEntry.STATUS_FAILED and GameState.bank_notes == bank_lost
			and bonus_lines.is_empty(),
		"status %s, bank %d from %d, lines %s" % [lost.status, GameState.bank_notes, bank_lost,
			str(bonus_lines)])
	var taken: BoardEntry = _forced_done(BoardEntry.STATUS_SUCCEEDED)
	if taken == null:
		TestFixtures.check(res, "the board opened a third posting to settle", false, "no open posting")
		BenefitsManager.reset()
		return
	taken.scheduler.run.kidnapped.append(GameState.mercs[0])
	var bank_taken: int = GameState.bank_notes
	var ledger_taken: int = FinanceLedger.transactions.size()
	_settle_now(taken)
	var unpaid: ContractResultData = GameState.result_of(taken.id)
	var taken_lines: int = _bonus_rows(ledger_taken).size()
	TestFixtures.check(res, "a success whose whole crew was taken banks the reward and debits no bonus",
		GameState.bank_notes == bank_taken + SETTLE_REWARD and taken_lines == 0 and unpaid != null
			and unpaid.living().is_empty() and unpaid.bonus() == 0
			and unpaid.fly_amount() == SETTLE_REWARD,
		"bank %d from %d, lines %d, bonus %d" % [GameState.bank_notes, bank_taken, taken_lines,
			-1 if unpaid == null else unpaid.bonus()])
	BenefitsManager.reset()


#A merc who departed mid-contract is owed a share on the merc at settlement; the bank debits the
#whole pool, a failure owes nothing, and a defector forfeits the share and leaves the roster.
static func _case_settle_owed(res: Dictionary, host: Node) -> void:
	GuiNoticeTests._fresh()
	GuiFixtures.fill_board()
	TestFixtures.add_mercs(SETTLE_ROSTER - GameState.mercs.size())
	await host.get_tree().process_frame
	BenefitsManager.set_benefit("contract", BONUS_PCT)
	var won: BoardEntry = _forced_done(BoardEntry.STATUS_SUCCEEDED)
	if won == null or GameState.mercs.size() < 3:
		TestFixtures.check(res, "the board opened a posting to settle with a departed merc", false,
			"no open posting or fewer than three mercs")
		BenefitsManager.reset()
		return
	var gone: MercenaryData = GameState.mercs[1]
	var owed_before: int = gone.bonus_owed
	var paid: int = SETTLE_BONUS - SETTLE_SHARE
	won.scheduler.run.departed.append(gone)
	var bank: int = GameState.bank_notes
	var ledger: int = FinanceLedger.transactions.size()
	_settle_now(won)
	var debits: Array[int] = []
	for row: TransactionData in _bonus_rows(ledger):
		debits.append(row.amount)
	TestFixtures.check(res, "a success with a departed merc debits the whole pool",
		GameState.bank_notes == bank + SETTLE_REWARD - SETTLE_BONUS and debits == [-SETTLE_BONUS],
		"bank %d from %d, bonus rows %s" % [GameState.bank_notes, bank, str(debits)])
	var result: ContractResultData = GameState.result_of(won.id)
	var away: ResultMemberData = null if result == null else result.member_of(gone.merc_uid)
	var home: ResultMemberData = null if result == null else result.member_of(GameState.mercs[0].merc_uid)
	TestFixtures.check(res, "the departed merc reads Departed and its share is owed on the merc, not paid",
		away != null and home != null and away.fate == ResultMemberData.Fate.DEPARTED and away.pay == 0
			and away.owed == SETTLE_SHARE and home.pay == paid
			and gone.bonus_owed == owed_before + SETTLE_SHARE
			and gone.back_owed() == gone.backpay + gone.bonus_owed,
		"fate %s, owed %d, merc owes %d" % ["none" if away == null else away.fate_name(),
			-1 if away == null else away.owed, gone.bonus_owed])
	TestFixtures.check(res, "the departed merc stays on the roster holding its owed share",
		GameState.merc_by_uid(gone.merc_uid) == gone and gone.bonus_owed - owed_before == SETTLE_SHARE
			and GameState.removed_by_uid(gone.merc_uid) == null,
		"on roster %s, owes %d" % [str(GameState.merc_by_uid(gone.merc_uid) != null), gone.bonus_owed])
	var again: BoardEntry = _forced_done(BoardEntry.STATUS_SUCCEEDED)
	if again == null:
		TestFixtures.check(res, "the board opened a second posting with a departed merc", false, "no open posting")
		BenefitsManager.reset()
		return
	again.scheduler.run.departed.append(gone)
	_settle_now(again)
	TestFixtures.check(res, "a second departure adds a second owed share",
		gone.bonus_owed == owed_before + 2 * SETTLE_SHARE,
		"owes %d from %d" % [gone.bonus_owed, owed_before])
	var sources: Array[String] = []
	for item: Dictionary in gone.owed_items:
		if String(item.get("kind", "")) == ReturnPay.KIND_BONUS:
			sources.append(String(item.get("source", "")))
	TestFixtures.check(res, "each owed share is listed with the contract it came from",
		sources.size() == 2 and sources[0] == GameState.entry_name(won) and sources[1] == GameState.entry_name(again),
		"sources %s" % str(sources))
	var lost: BoardEntry = _forced_done(BoardEntry.STATUS_FAILED)
	if lost == null:
		TestFixtures.check(res, "the board opened a third posting with a departed merc", false, "no open posting")
		BenefitsManager.reset()
		return
	lost.scheduler.run.departed.append(gone)
	var bank_lost: int = GameState.bank_notes
	_settle_now(lost)
	var unpaid: ContractResultData = GameState.result_of(lost.id)
	var left: ResultMemberData = null if unpaid == null else unpaid.member_of(gone.merc_uid)
	TestFixtures.check(res, "a failure with a departed merc owes nothing more and moves no money",
		gone.bonus_owed == owed_before + 2 * SETTLE_SHARE and GameState.bank_notes == bank_lost
			and left != null and left.fate == ResultMemberData.Fate.DEPARTED and left.owed == 0,
		"owes %d, bank %d from %d" % [gone.bonus_owed, GameState.bank_notes, bank_lost])
	_settle_defector(res)
	BenefitsManager.reset()


#The wage chip reads the owed total while anything is owed and hides it at zero.
static func _case_owed_chip(res: Dictionary, host: Node) -> void:
	var chip: SalaryModule = (load(SALARY_CHIP) as PackedScene).instantiate() as SalaryModule
	host.add_child(chip)
	await host.get_tree().process_frame
	var merc: MercenaryData = MercenaryData.new()
	merc.backpay = BAIL_BACKPAY
	merc.bonus_owed = SETTLE_SHARE
	chip.set_salary(CHIP_SALARY, CHIP_BANK, merc.back_owed())
	var owed: Label = chip.owed_label
	TestFixtures.check(res, "wage chip shows the owed total it is given",
		owed != null and owed.visible and owed.text == SalaryModule.OWED_TEXT % (BAIL_BACKPAY + SETTLE_SHARE),
		"label %s" % ("none" if owed == null else "%s visible %s" % [owed.text, str(owed.visible)]))
	merc.backpay = 0
	merc.bonus_owed = 0
	chip.set_salary(CHIP_SALARY, CHIP_BANK, merc.back_owed())
	TestFixtures.check(res, "wage chip hides the owed total once nothing is owed",
		owed != null and not owed.visible, "visible %s" % ("none" if owed == null else str(owed.visible)))
	chip.queue_free()
	await host.get_tree().process_frame


#Bail hands a held merc back once: the backpay leaves the bank on one payroll row, both owed amounts
#clear, one line per owed item reaches return_paid, and a second release pays nothing.
static func _case_bail_return(res: Dictionary, host: Node) -> void:
	GuiNoticeTests._fresh()
	LegalManager.reset()
	TestFixtures.add_mercs(1 - GameState.mercs.size())
	await host.get_tree().process_frame
	if GameState.mercs.is_empty():
		TestFixtures.check(res, "the roster holds a merc to jail", false, "no merc")
		return
	var held: MercenaryData = GameState.mercs[0]
	ReturnPay.clear(held)
	ReturnPay.owe(held, "the March wage", ReturnPay.KIND_BACKPAY, BAIL_BACKPAY)
	ReturnPay.owe(held, "Mill Raid", ReturnPay.KIND_BONUS, SETTLE_SHARE)
	var c: CaptureData = LegalManager.add_capture(held.merc_uid, 0, "Brawling", -1, 30, BAIL_FEE)
	var heard: Array[String] = []
	var hear: Callable = func(_uid: int, _name: String, lines: Array[String]) -> void: heard.append_array(lines)
	LegalManager.return_paid.connect(hear)
	GameState.bank_notes = maxi(GameState.bank_notes, BAIL_BANK)
	var bank: int = GameState.bank_notes
	var due: int = LegalManager.bail_due(c)
	var ledger: int = FinanceLedger.transactions.size()
	var freed: bool = LegalManager.pay_bail(c.id)
	var payroll: Array[int] = []
	for row: TransactionData in _ledger_since(ledger):
		if row.reason == GameState.REASON_PAYROLL:
			payroll.append(row.amount)
	TestFixtures.check(res, "bail pays the held merc's backpay on one payroll row",
		freed and payroll == [-BAIL_BACKPAY] and GameState.bank_notes == bank - due - BAIL_BACKPAY,
		"freed %s payroll %s bank %d from %d due %d" % [str(freed), str(payroll), GameState.bank_notes, bank, due])
	TestFixtures.check(res, "bail clears what the merc was owed",
		held.backpay == 0 and held.bonus_owed == 0 and held.owed_items.is_empty(),
		"backpay %d bonus %d items %d" % [held.backpay, held.bonus_owed, held.owed_items.size()])
	TestFixtures.check(res, "bail prints one return line per owed item",
		heard.size() == 2 and heard[0].contains("%d notes backpay" % BAIL_BACKPAY)
			and heard[1].contains("%d notes bonus share from Mill Raid" % SETTLE_SHARE), str(heard))
	heard.clear()
	var again: CaptureData = LegalManager.add_capture(held.merc_uid, 0, "Brawling", -1, 30, BAIL_FEE)
	bank = GameState.bank_notes
	due = LegalManager.bail_due(again)
	ledger = FinanceLedger.transactions.size()
	LegalManager.pay_bail(again.id)
	var repeat: int = 0
	for row: TransactionData in _ledger_since(ledger):
		if row.reason == GameState.REASON_PAYROLL:
			repeat += 1
	TestFixtures.check(res, "a second release pays the merc nothing more",
		repeat == 0 and heard.is_empty() and GameState.bank_notes == bank - due,
		"payroll rows %d lines %d bank %d from %d" % [repeat, heard.size(), GameState.bank_notes, bank])
	LegalManager.return_paid.disconnect(hear)
	LegalManager.reset()


#A defector is paid and owed nothing, the bank still debits the whole pool and the merc leaves
#the roster for the defector pool.
static func _settle_defector(res: Dictionary) -> void:
	var turned: BoardEntry = _forced_done(BoardEntry.STATUS_SUCCEEDED)
	if turned == null:
		TestFixtures.check(res, "the board opened a posting with a defector", false, "no open posting")
		return
	var rat: MercenaryData = GameState.mercs[2]
	var uid: int = rat.merc_uid
	var owed_before: int = rat.bonus_owed
	turned.scheduler.run.defectors.append(rat)
	var bank: int = GameState.bank_notes
	var ledger: int = FinanceLedger.transactions.size()
	_settle_now(turned)
	var debits: Array[int] = []
	for line: TransactionData in _bonus_rows(ledger):
		debits.append(line.amount)
	var result: ContractResultData = GameState.result_of(turned.id)
	var row: ResultMemberData = null if result == null else result.member_of(uid)
	var home: ResultMemberData = null if result == null else result.member_of(GameState.mercs[0].merc_uid)
	TestFixtures.check(res, "a defector forfeits its share and the living merc takes the whole pool",
		row != null and home != null and row.fate == ResultMemberData.Fate.DEFECTED and row.pay == 0
			and row.owed == 0 and home.pay == SETTLE_BONUS and result.counted().size() == 1
			and rat.bonus_owed == owed_before,
		"fate %s, pay %d, owed %d, home %d" % ["none" if row == null else row.fate_name(),
			-1 if row == null else row.pay, -1 if row == null else row.owed,
			-1 if home == null else home.pay])
	TestFixtures.check(res, "a success with a defector debits the whole pool",
		GameState.bank_notes == bank + SETTLE_REWARD - SETTLE_BONUS and debits == [-SETTLE_BONUS],
		"bank %d from %d, bonus rows %s" % [GameState.bank_notes, bank, str(debits)])
	TestFixtures.check(res, "a settled defector leaves the roster and the payroll",
		GameState.merc_by_uid(uid) == null and not GameState.mercs.has(rat)
			and not GameState.payroll_mercs().has(rat),
		"on roster %s, on payroll %s" % [str(GameState.mercs.has(rat)),
			str(GameState.payroll_mercs().has(rat))])
	TestFixtures.check(res, "a settled defector row still has a portrait view",
		row != null and row.merc_view() != null, "view missing")
	var pool_uids: Array[int] = []
	for filed: RemovedMercRecord in GameState.defectors():
		pool_uids.append(filed.uid)
	var record: RemovedMercRecord = GameState.removed_by_uid(uid)
	TestFixtures.check(res, "the defector is filed in the defector pool under the defected reason",
		record != null and record.reason == GameState.REMOVED_DEFECTED and record.merc == rat
			and pool_uids == [uid],
		"reason %s, pool %s" % ["none" if record == null else record.reason, str(pool_uids)])
