class_name GuiPromoHoldTests

#The Odd Job away rows PromotionsManager writes: both crews held away, the rows put back when something
#else clears them, a crew held once on the tick a counter-offer is hired, and a busy merc refused a seat.


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	await host.get_tree().process_frame
	_case_away_rows(res)
	_case_restore_holds(res)
	_case_tick_restore(res)
	_case_busy_crew(res)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	SubscriptionManager.max_out()
	CampaignClock.reset()
	return TestFixtures.summarize(res, "GUI PROMO HOLD")


#The away rows a Word of Mouth crew and a counter-offer crew leave in GameState.
static func _case_away_rows(res: Dictionary) -> void:
	GuiPromoTests._fresh_priced(GuiPromoTests.launch_ent())
	var today: int = GameState.day()
	GameState.bank_notes = 200000
	var pair: Array[int] = GuiPromoTests._free_uids(res, 2, "two free mercs for the away row crews")
	var one: int = pair[0]
	var two: int = pair[1]
	var wom: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO, 4)
	wom.crew.assign([one, two])
	var day: int = CampaignClock.MINUTES_PER_DAY
	TestFixtures.check(res, "a Word of Mouth crew goes out on the Odd Job status until it ends",
		PromotionsManager.launch(wom) and GameState.is_away(one) and GameState.is_away(two)
		and GameState.away_status(one) == GuiTypes.MercStatus.ODD_JOB
		and GameState.away_until(one) == wom.end_day() * day
		and GameState.away_until(two) == wom.end_day() * day,
		"status %d until %d" % [GameState.away_status(one), GameState.away_until(one)])
	TestFixtures.check(res, "ending the campaign brings that crew home",
		PromotionsManager.end(wom.id) and not GameState.is_away(one)
		and not GameState.is_away(two), "%s and %s" % [GameState.is_away(one),
		GameState.is_away(two)])
	var short_run: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO, 2)
	short_run.crew.assign([one])
	PromotionsManager.launch(short_run)
	TestFixtures.pass_days(2)
	TestFixtures.check(res, "a crew comes home on its own when the campaign runs out",
		GameState.day() == today + 2 and short_run.is_concluded(GameState.day()) and not GameState.is_away(one),
		"concluded %s, away %s" % [short_run.is_concluded(GameState.day()), GameState.is_away(one)])
	var team: Array[int] = [one]
	PromotionsManager.counter(20, roundi(float(PromotionsManager.applicant_of(20).ask) * 0.75), team, 25)
	var applicant: ApplicantData = PromotionsManager.applicant_of(20)
	TestFixtures.check(res, "the crew of a counter-offer is away until the answer day",
		GameState.is_away(one) and applicant.counter_team == team
		and GameState.away_until(one) == (applicant.counter_day
			+ PromotionsManager.COUNTER_DAYS) * day,
		"until %d" % [GameState.away_until(one)])
	applicant.counter_odds = 0
	TestFixtures.pass_days(PromotionsManager.COUNTER_DAYS)
	TestFixtures.check(res, "the answer brings that crew home and clears the row",
		not GameState.is_away(one) and applicant.counter_team.is_empty()
		and applicant.refused_counter, "away %s" % [GameState.is_away(one)])
	SubscriptionManager.set_entitlements(
		{"maxPromoDays": SubscriptionManager.PROMO_DAYS_INFINITE})
	var forever: CampaignData = GuiPromoTests._forever(&"wom", CampaignData.MODE_PROMO)
	forever.crew.assign([two])
	TestFixtures.check(res, "an Infinite Word of Mouth crew has no return day at all",
		PromotionsManager.launch(forever) and GameState.is_away(two)
		and GameState.away_until(two) == -1, "until %d" % [GameState.away_until(two)])
	PromotionsManager.end(forever.id)
	var ghost: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO, 3)
	var nobody: int = 99999
	ghost.crew.assign([nobody])
	TestFixtures.check(res, "a crew uid the roster does not hold never reaches the registry",
		PromotionsManager.launch(ghost) and not GameState.is_away(nobody)
		and GameState.merc_by_uid(nobody) == null, "away %s" % [GameState.is_away(nobody)])
	var last: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO, 3)
	last.crew.assign([one, two])
	PromotionsManager.launch(last)
	var both_out: bool = GameState.is_away(one) and GameState.is_away(two)
	PromotionsManager.reset()
	TestFixtures.check(res, "a reset takes back every away row this manager put up",
		both_out and not GameState.is_away(one) and not GameState.is_away(two),
		"out %s, back %s" % [both_out, not GameState.is_away(one)])


#The Odd Job rows this manager owns go back up when something else clears them, and stay
#down once the campaign that wrote them is over.
static func _case_restore_holds(res: Dictionary) -> void:
	GuiPromoTests._fresh_priced(GuiPromoTests.launch_ent())
	var today: int = GameState.day()
	GameState.bank_notes = 200000
	var pair: Array[int] = GuiPromoTests._free_uids(res, 2, "two free mercs for the restored rows")
	var one: int = pair[0]
	var two: int = pair[1]
	var day: int = CampaignClock.MINUTES_PER_DAY
	var wom: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO, 4)
	wom.crew.assign([one])
	var sent: bool = PromotionsManager.launch(wom)
	GameState.clear_away(one)
	TestFixtures.check(res, "a cleared row of a running campaign crew goes back up",
		sent and GameState.away_status(one) == GuiTypes.MercStatus.ODD_JOB
		and GameState.busy_uids().has(one)
		and GameState.away_until(one) == wom.end_day() * day,
		"status %d until %d" % [GameState.away_status(one), GameState.away_until(one)])
	var team: Array[int] = [two]
	var offered: bool = PromotionsManager.counter(20, roundi(float(PromotionsManager.applicant_of(20).ask) * 0.75), team, 25)
	var applicant: ApplicantData = PromotionsManager.applicant_of(20)
	GameState.clear_away(two)
	TestFixtures.check(res, "a cleared row of a counter-offer crew goes back up to the answer day",
		offered and GameState.away_status(two) == GuiTypes.MercStatus.ODD_JOB
		and GameState.away_until(two) == (applicant.counter_day
			+ PromotionsManager.COUNTER_DAYS) * day,
		"status %d until %d" % [GameState.away_status(two), GameState.away_until(two)])
	var moved: Array[int] = []
	var watcher: Callable = func(who: int) -> void:
		moved.append(who)
	GameState.away_changed.connect(watcher)
	GameState.roster_changed.emit()
	GameState.away_changed.disconnect(watcher)
	TestFixtures.check(res, "a roster signal with every row standing moves nothing",
		moved.is_empty(), "%s" % [moved])
	var ended: bool = PromotionsManager.end(wom.id)
	GameState.roster_changed.emit()
	TestFixtures.check(res, "the crew of an ended campaign is never held again",
		ended and GameState.away_status(one) == -1 and not GameState.busy_uids().has(one),
		"status %d" % [GameState.away_status(one)])
	var short_run: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO, 2)
	short_run.crew.assign([one])
	PromotionsManager.launch(short_run)
	TestFixtures.pass_days(2)
	GameState.roster_changed.emit()
	TestFixtures.check(res, "the crew of a run that ran out is never held again",
		GameState.day() == today + 2 and short_run.is_concluded(GameState.day()) and GameState.away_status(one) == -1,
		"status %d" % [GameState.away_status(one)])


#A campaign that ends on the same day tick a counter-offer is accepted must not have
#its crew held again by the roster signal the hire fires from inside that same tick.
static func _case_tick_restore(res: Dictionary) -> void:
	GuiPromoTests._fresh_priced(GuiPromoTests.launch_ent())
	var today: int = GameState.day()
	GameState.bank_notes = 200000
	var pair: Array[int] = GuiPromoTests._free_uids(res, 2, "two free mercs for the tick restore case")
	var ended_uid: int = pair[0]
	var running_uid: int = pair[1]
	var ended: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO,
		PromotionsManager.COUNTER_DAYS)
	ended.crew.assign([ended_uid])
	var running: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO,
		PromotionsManager.COUNTER_DAYS * 4)
	running.crew.assign([running_uid])
	var launched_ended: bool = PromotionsManager.launch(ended)
	var launched_running: bool = PromotionsManager.launch(running)
	var applicant: ApplicantData = PromotionsManager.applicant_of(20)
	applicant.ask = maxi(applicant.ask, 20) #a rolled ask of 2 or less leaves no offer under it, so counter refuses
	var offered: bool = PromotionsManager.counter(20, roundi(float(applicant.ask) * 0.75))
	applicant.counter_odds = 100
	var target_day: int = today + PromotionsManager.COUNTER_DAYS
	TestFixtures.check(res, "the tick restore fixture closes the campaign the day the offer lands",
		launched_ended and launched_running and offered and ended.end_day() == target_day
		and not running.is_concluded(target_day)
		and applicant.counter_day + PromotionsManager.COUNTER_DAYS == target_day,
		"end %d, target %d" % [ended.end_day(), target_day])
	var before: int = GameState.mercs.size()
	TestFixtures.pass_days(target_day - GameState.day())
	TestFixtures.check(res, "the counter-offer hire still lands from inside the day tick",
		GameState.mercs.size() == before + 1 and applicant.status == ApplicantData.STATUS_HIRED,
		"roster %d, status %s" % [GameState.mercs.size(), applicant.status])
	TestFixtures.check(res, "the crew of the campaign that ended this tick is never held again",
		GameState.away_status(ended_uid) == -1,
		"status %d" % [GameState.away_status(ended_uid)])
	TestFixtures.check(res, "the crew of the campaign still running stays held",
		GameState.away_status(running_uid) == GuiTypes.MercStatus.ODD_JOB,
		"status %d" % [GameState.away_status(running_uid)])


#A merc the guild cannot send out is refused a crew seat, and a hold another manager
#wrote over an Odd Job row is left where it is.
static func _case_busy_crew(res: Dictionary) -> void:
	GuiPromoTests._fresh_priced(GuiPromoTests.launch_ent())
	TestFixtures.add_mercs(1)
	GameState.bank_notes = 200000
	var bank: int = GameState.bank_notes
	var free: Array[int] = GuiPromoTests._free_uids(res, 3, "three free mercs for the busy crew case")
	var held: int = free[0]
	GameState.set_away(held, GuiTypes.MercStatus.CAPTURED, -1)
	var wom: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO, 4)
	wom.crew.assign([held])
	TestFixtures.check(res, "a campaign crew the guild cannot send refuses the launch",
		GuiPromoTests._reason(PromotionsManager.can_launch(wom)) == PromotionsManager.CREW_BUSY_TEXT
		and not PromotionsManager.launch(wom)
		and GameState.away_status(held) == GuiTypes.MercStatus.CAPTURED
		and GameState.bank_notes == bank,
		"%s at %d" % [GuiPromoTests._reason(PromotionsManager.can_launch(wom)),
		GameState.away_status(held)])
	var team: Array[int] = [held]
	var low: int = roundi(float(PromotionsManager.applicant_of(20).ask) * 0.75)
	TestFixtures.check(res, "a counter-offer crew the guild cannot send refuses the offer",
		GuiPromoTests._reason(PromotionsManager.can_counter(20, low, team, 25))
		== PromotionsManager.CREW_BUSY_TEXT
		and not PromotionsManager.counter(20, low, team, 25)
		and GameState.bank_notes == bank,
		GuiPromoTests._reason(PromotionsManager.can_counter(20, low, team, 25)))
	GameState.clear_away(held)
	var taken: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO, 4)
	taken.crew.assign([free[1]])
	var sent: bool = PromotionsManager.launch(taken)
	GameState.set_away(free[1], GuiTypes.MercStatus.CAPTURED, -1)
	TestFixtures.check(res, "an Odd Job row another manager wrote over is left where it is",
		sent and PromotionsManager.end(taken.id)
		and GameState.away_status(free[1]) == GuiTypes.MercStatus.CAPTURED,
		"status %d" % [GameState.away_status(free[1])])
	GameState.clear_away(free[1])
	var merc: MercenaryData = GameState.merc_by_uid(free[2])
	merc.on_contract = true
	var busy: CampaignData = GuiPromoTests._campaign(&"wom", CampaignData.MODE_PROMO, 4)
	busy.crew.assign([free[2]])
	var refused: String = GuiPromoTests._reason(PromotionsManager.can_launch(busy))
	var no_launch: bool = not PromotionsManager.launch(busy)
	merc.on_contract = false
	TestFixtures.check(res, "a merc out on a contract is refused a crew seat the same way",
		refused == PromotionsManager.CREW_BUSY_TEXT and no_launch, refused)
