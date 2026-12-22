class_name GuiPromoApplicantTests

#PromotionsManager applicants: an empty reset, arrivals through job ads, the Hiring filters and sorts,
#View Applicants, hiring, counter-offers, what a new day brings and the merc a hire signs on. Days pass
#through TestFixtures.pass_days, so every arrival and answer lands on the real day tick.


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	await host.get_tree().process_frame
	_case_arrivals(res)
	_case_filters(res)
	_case_view_applicants(res)
	_case_hire(res)
	_case_counter(res)
	_case_day_tick(res)
	_case_hired_merc(res)
	_case_counter_hire(res)
	_case_pinned_pool(res)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	SubscriptionManager.max_out()
	CampaignClock.reset()
	return TestFixtures.summarize(res, "GUI PROMO APPLICANT")


#Where the salary range is cut: the ask of the applicant this many places up from the cheapest.
const CHEAP_RANK := 2
const AGE_LOW := 16
const AGE_HIGH := 30
#The placeholder name prefix; no rolled merc name may start with it.
const PLACEHOLDER_NAME := "FirstName"
#Two pool seeds: one rolled twice must match itself, the other must differ.
const PIN_SEED := 41
const PIN_OTHER_SEED := 42


#True when the applicant carries a rolled merc and takes its name from it.
static func _named_for_merc(a: ApplicantData) -> bool:
	var merc: MercenaryData = PromotionsManager.merc_of(a)
	return merc != null and a.name != "" and a.name == merc.merc_name \
		and not a.name.begins_with(PLACEHOLDER_NAME)


#True when the level is the merc's, inside the draw band, and the ask is what the salary system asks.
static func _priced_by_merc(a: ApplicantData) -> bool:
	var merc: MercenaryData = PromotionsManager.merc_of(a)
	return merc != null and a.level == ExperienceSystem.current_level(merc) \
		and a.level >= 1 and a.level <= GenConstants.LEVEL_CAP \
		and a.ask == SalarySystem.asking_salary(merc, GameState.mercs)


#True when the applicant carries its rolled merc's dominant ancestry, a name the data sheet lists.
static func _ancestry_of_merc(a: ApplicantData) -> bool:
	var merc: MercenaryData = PromotionsManager.merc_of(a)
	if merc == null or merc.ancestry == null or a.ancestry == "":
		return false
	return a.ancestry == merc.ancestry.ancestry_name and TraitFilterDefs.ancestry_names().has(a.ancestry)


#The first real ancestry no applicant carries, or an empty string when every one is carried.
static func _uncarried_ancestry() -> String:
	var carried: Dictionary = {}
	for row: ApplicantData in PromotionsManager.applicants:
		carried[row.ancestry] = true
	for ancestry_name: String in TraitFilterDefs.ancestry_names():
		if not carried.has(ancestry_name):
			return ancestry_name
	return ""


#The ask of the applicant at that rank from the cheapest.
static func _ask_at_rank(rank: int) -> int:
	var asks: Array[int] = []
	for row: ApplicantData in PromotionsManager.applicants:
		asks.append(row.ask)
	asks.sort()
	return asks[mini(rank, asks.size() - 1)]


#The sorted ids of the applicants the test passes.
static func _ids_matching(test: Callable) -> Array[int]:
	var out: Array[int] = []
	for row: ApplicantData in PromotionsManager.applicants:
		if bool(test.call(row)):
			out.append(row.id)
	out.sort()
	return out


#The id a Hiring sort should open on: the highest or lowest value, a tie going to the lower id.
static func _lead_id(value: Callable, descending: bool) -> int:
	var best: ApplicantData = null
	for row: ApplicantData in PromotionsManager.applicants:
		if best == null:
			best = row
			continue
		var have: float = float(value.call(row))
		var top: float = float(value.call(best))
		var better: bool = have > top if descending else have < top
		if better or (have == top and row.id < best.id):
			best = row
	return -1 if best == null else best.id


#True when the whole list under that sort never steps the wrong way on level or ask.
static func _ordered(sort: StringName, descending: bool) -> bool:
	var empty: Array[int] = []
	var rows: Array[ApplicantData] = PromotionsManager.applicants_filtered({}, empty, sort, descending)
	for i: int in range(1, rows.size()):
		var before: int = rows[i - 1].level if sort == &"level" else rows[i - 1].ask
		var after: int = rows[i].level if sort == &"level" else rows[i].ask
		if (descending and after > before) or (not descending and after < before):
			return false
	return rows.size() == PromotionsManager.applicants.size()


static func _ids(rows: Array[ApplicantData]) -> Array[int]:
	var out: Array[int] = []
	for row: ApplicantData in rows:
		out.append(row.id)
	return out


#The filtered ids in plain id order, so a membership case does not depend on the sort.
static func _sorted_ids(rows: Array[ApplicantData]) -> Array[int]:
	var out: Array[int] = _ids(rows)
	out.sort()
	return out


#A reset lays nothing down, and the applicants two job ads pull in read off their rolled mercs.
static func _case_arrivals(res: Dictionary) -> void:
	GuiFixtures.fresh_promo()
	var today: int = GameState.day()
	TestFixtures.check(res, "a fresh guild opens on the first day of play",
		today == TrynnCalendar.day_index(TrynnCalendar.START_MINUTE) and today == 122, "day %d" % today)
	PromotionsManager.reset()
	TestFixtures.check(res, "a reset runs no campaign and lists no applicant",
		PromotionsManager.campaigns.is_empty() and PromotionsManager.applicants.is_empty()
		and PromotionsManager.next_campaign_id == 1
		and PromotionsManager.next_applicant_id == PromotionsManager.FIRST_APPLICANT_ID
		and PromotionsManager.next_campaign_name() == "Campaign 1" and not PromotionsManager.has_unseen(),
		"%d campaigns, %d applicants" % [PromotionsManager.campaigns.size(),
		PromotionsManager.applicants.size()])
	var ads: Array[CampaignData] = GuiPromoTests._arrivals(4, 2)
	var rows: Array[ApplicantData] = PromotionsManager.applicants
	var c1_ids: Array[int] = _ids_matching(func(a: ApplicantData) -> bool: return a.campaign_id == 1)
	var c2_ids: Array[int] = _ids_matching(func(a: ApplicantData) -> bool: return a.campaign_id == 2)
	TestFixtures.check(res, "two job ads take turns, each pulling one applicant every three days",
		ads.size() == 2 and c1_ids == [20, 22, 24, 26] and c2_ids == [21, 23, 25, 27],
		"%s and %s" % [c1_ids, c2_ids])
	var bad: Array[String] = []
	for row: ApplicantData in rows:
		if row.name == "" or row.tradition == "" or row.ancestry == "" or row.bloodline == "":
			bad.append("%d names" % row.id)
		if row.heritage == "" or row.criminality == "" or row.age <= 0:
			bad.append("%d traits" % row.id)
		if row.stats.size() != ApplicantData.STAT_KEYS.size() or row.tools.size() != 1:
			bad.append("%d stats" % row.id)
		if row.knowledges.size() != 1 or not ApplicantData.RARITIES.has(row.rarity):
			bad.append("%d rarity" % row.id)
		if not row.is_open():
			bad.append("%d status" % row.id)
	TestFixtures.check(res, "every arrival has every field filled",
		rows.size() == 8 and bad.is_empty(), TestFixtures.detail(bad, rows.size(), "applicants"))
	var unpriced: Array[int] = []
	var misnamed: Array[int] = []
	var foreign: Array[int] = []
	for row: ApplicantData in rows:
		if not _priced_by_merc(row):
			unpriced.append(row.id)
		if not _named_for_merc(row):
			misnamed.append(row.id)
		if not _ancestry_of_merc(row):
			foreign.append(row.id)
	TestFixtures.check(res, "each applicant's level and rate are its rolled merc's",
		unpriced.is_empty(), "off %s" % [unpriced])
	TestFixtures.check(res, "every applicant is named for its rolled merc",
		misnamed.is_empty(), "%s and %s, off %s" % [rows[0].name, rows[7].name, misnamed])
	TestFixtures.check(res, "every applicant carries its rolled merc's real ancestry",
		foreign.is_empty(), "%s and %s, off %s" % [rows[0].ancestry, rows[7].ancestry, foreign])
	TestFixtures.check(res, "the next campaign is named after the id it will take",
		PromotionsManager.next_campaign_name() == "Campaign 3"
		and PromotionsManager.next_campaign_id == 3,
		"%s" % [PromotionsManager.next_campaign_name()])
	TestFixtures.check(res, "a campaign name answers by id, and a walk-in names itself",
		PromotionsManager.campaign_name(1) == "Campaign 1"
		and PromotionsManager.campaign_name(2) == "Campaign 2"
		and PromotionsManager.campaign_name(ApplicantData.WALK_IN) == "Walk-In"
		and PromotionsManager.campaign_name(99) == "",
		"%s" % [PromotionsManager.campaign_name(2)])
	var dotted: Array[int] = _ids_matching(func(a: ApplicantData) -> bool: return a.unseen)
	TestFixtures.check(res, "every arrival is unseen until the player looks",
		PromotionsManager.has_unseen() and dotted.size() == rows.size(), "%s carry the dot" % [dotted])
	PromotionsManager.mark_seen()
	TestFixtures.check(res, "marking the page seen clears every dot",
		not PromotionsManager.has_unseen() and not PromotionsManager.applicant_of(23).unseen
		and _ids_matching(func(a: ApplicantData) -> bool: return a.unseen).is_empty(),
		"has_unseen %s" % [PromotionsManager.has_unseen()])
	TestFixtures.check(res, "an unknown id finds no campaign and no applicant",
		PromotionsManager.campaign_of(99) == null and PromotionsManager.applicant_of(99) == null,
		"both come back null")


#The Hiring filters, the Applied Via chips and the four sorts.
static func _case_filters(res: Dictionary) -> void:
	GuiFixtures.fresh_promo()
	GuiPromoTests._arrivals(4, 2)
	TestFixtures.check(res, "an untouched filter set leaves every applicant standing",
		PromotionsManager.applicants_filtered().size() == 8,
		"%d rows" % [PromotionsManager.applicants_filtered().size()])
	var cut: int = _ask_at_rank(CHEAP_RANK)
	var cheap: Dictionary = {&"salary": [0.0, float(cut)]}
	var cheap_ids: Array[int] = _ids_matching(func(a: ApplicantData) -> bool:
		return a.ask <= cut and a.age >= int(TraitFilterDefs.AGE_MIN) and a.age <= int(TraitFilterDefs.AGE_MAX))
	TestFixtures.check(res, "the salary slider keeps the applicants inside its range",
		_sorted_ids(PromotionsManager.applicants_filtered(cheap)) == cheap_ids
		and cheap_ids.size() > CHEAP_RANK,
		"%s against %s" % [_sorted_ids(PromotionsManager.applicants_filtered(cheap)), cheap_ids])
	var strong: Dictionary = {&"vigor": 5}
	TestFixtures.check(res, "a locked stat row filters nothing until its test is held",
		PromotionsManager.applicants_filtered(strong).size() == 8,
		"%d rows" % [PromotionsManager.applicants_filtered(strong).size()])
	SubscriptionManager.set_entitlements({"vigor": true})
	var vigorous: Array[int] = _ids_matching(func(a: ApplicantData) -> bool: return a.stat("vigor") >= 5)
	TestFixtures.check(res, "Min Vigor keeps the applicants at or above it once unlocked",
		_sorted_ids(PromotionsManager.applicants_filtered(strong)) == vigorous,
		"%s against %s" % [_sorted_ids(PromotionsManager.applicants_filtered(strong)), vigorous])
	var picked_tradition: String = PromotionsManager.applicant_of(20).tradition
	var one_tradition: Dictionary = {&"tradition": [picked_tradition]}
	var same_tradition: Array[int] = _ids_matching(func(a: ApplicantData) -> bool:
		return a.tradition == picked_tradition)
	TestFixtures.check(res, "a tradition chip keeps that tradition alone",
		same_tradition.has(20)
		and _sorted_ids(PromotionsManager.applicants_filtered(one_tradition)) == same_tradition,
		"%s keeps %s" % [picked_tradition,
		_sorted_ids(PromotionsManager.applicants_filtered(one_tradition))])
	var seeded: Array[ApplicantData] = PromotionsManager.applicants
	var carried: Array[String] = [seeded[0].ancestry]
	var either: Array[String] = [seeded[0].ancestry, seeded[seeded.size() - 1].ancestry]
	var carriers: Array[int] = _ids_matching(func(a: ApplicantData) -> bool: return carried.has(a.ancestry))
	var either_ids: Array[int] = _ids_matching(func(a: ApplicantData) -> bool: return either.has(a.ancestry))
	var ancestry: Dictionary = {&"ancestry": carried}
	TestFixtures.check(res, "an Ancestry chip needs Hiring Discrimination before it bites",
		PromotionsManager.applicants_filtered(ancestry).size() == 8, "still eight rows")
	SubscriptionManager.set_entitlements({"hiringDiscrim": true})
	TestFixtures.check(res, "the Ancestry chip then keeps exactly the applicants who carry it",
		not carriers.is_empty()
		and _sorted_ids(PromotionsManager.applicants_filtered(ancestry)) == carriers,
		"%s against %s" % [_sorted_ids(PromotionsManager.applicants_filtered(ancestry)), carriers])
	var uncarried: Array[String] = [_uncarried_ancestry()]
	TestFixtures.check(res, "a real ancestry no applicant carries keeps nobody",
		uncarried[0] != "" and PromotionsManager.applicants_filtered({&"ancestry": uncarried}).is_empty(),
		"%s keeps %d" % [uncarried, PromotionsManager.applicants_filtered({&"ancestry": uncarried}).size()])
	TestFixtures.check(res, "two Ancestry chips keep the applicants who carry either one",
		_sorted_ids(PromotionsManager.applicants_filtered({&"ancestry": either}))
		== either_ids,
		"%s against %s" % [_sorted_ids(PromotionsManager.applicants_filtered({&"ancestry": either})),
		either_ids])
	var young: Dictionary = {&"age": [float(AGE_LOW), float(AGE_HIGH)]}
	var young_ids: Array[int] = _ids_matching(func(a: ApplicantData) -> bool:
		return a.age >= AGE_LOW and a.age <= AGE_HIGH)
	TestFixtures.check(res, "the age range keeps the applicants inside it",
		_sorted_ids(PromotionsManager.applicants_filtered(young)) == young_ids,
		"%s against %s" % [_sorted_ids(PromotionsManager.applicants_filtered(young)), young_ids])
	var picked_tool: String = ""
	for row: ApplicantData in PromotionsManager.applicants:
		if picked_tool == "" and not row.tools.is_empty():
			picked_tool = row.tools[0]
	var tools: Dictionary = {&"tools": [picked_tool]}
	var tool_ids: Array[int] = _ids_matching(func(a: ApplicantData) -> bool:
		return a.tools.has(picked_tool))
	SubscriptionManager.set_entitlements({"tools": true})
	TestFixtures.check(res, "a tools chip matches an applicant's own list",
		not tool_ids.is_empty() and _sorted_ids(PromotionsManager.applicants_filtered(tools)) == tool_ids,
		"%s keeps %s" % [picked_tool, _sorted_ids(PromotionsManager.applicants_filtered(tools))])
	var two: Dictionary = {&"salary": [0.0, float(cut)], &"age": [float(AGE_LOW), float(AGE_HIGH)]}
	var both_ids: Array[int] = _ids_matching(func(a: ApplicantData) -> bool:
		return a.ask <= cut and a.age >= AGE_LOW and a.age <= AGE_HIGH)
	TestFixtures.check(res, "two filters narrow together",
		_sorted_ids(PromotionsManager.applicants_filtered(two)) == both_ids,
		"%s against %s" % [_sorted_ids(PromotionsManager.applicants_filtered(two)), both_ids])
	var walk: Array[int] = [ApplicantData.WALK_IN]
	var via_one: Array[int] = [1]
	var both: Array[int] = [1, ApplicantData.WALK_IN]
	TestFixtures.check(res, "the Applied Via chips read the campaign an applicant came through",
		PromotionsManager.applicants_filtered({}, walk).is_empty()
		and _sorted_ids(PromotionsManager.applicants_filtered({}, via_one)) == [20, 22, 24, 26]
		and PromotionsManager.applicants_filtered({}, both).size() == 4,
		"campaign 1 %s" % [_sorted_ids(PromotionsManager.applicants_filtered({}, via_one))])
	var empty: Array[int] = []
	var fit_of: Callable = func(a: ApplicantData) -> float: return a.fit
	TestFixtures.check(res, "Fit descending is the list's opening order",
		_ids(PromotionsManager.applicants_filtered())[0] == _lead_id(fit_of, true)
		and _ids(PromotionsManager.applicants_filtered({}, empty, &"fit", false))[0]
			== _lead_id(fit_of, false),
		"%s" % [_ids(PromotionsManager.applicants_filtered())])
	TestFixtures.check(res, "Level sorts both ways",
		_ordered(&"level", true) and _ordered(&"level", false),
		"%s" % [_ids(PromotionsManager.applicants_filtered({}, empty, &"level", true))])
	TestFixtures.check(res, "Salary sorts both ways",
		_ordered(&"salary", true) and _ordered(&"salary", false),
		"%s" % [_ids(PromotionsManager.applicants_filtered({}, empty, &"salary", false))])
	var uniq_of: Callable = func(a: ApplicantData) -> float:
		return a.uniq * 10.0 + float(a.rarity_rank())
	TestFixtures.check(res, "Uniqueness sorts on the rarity behind it and ties on the id",
		_ids(PromotionsManager.applicants_filtered({}, empty, &"uniqueness", true))[0]
			== _lead_id(uniq_of, true)
		and _ids(PromotionsManager.applicants_filtered({}, empty, &"uniqueness", false))[0]
			== _lead_id(uniq_of, false),
		"%s" % [_ids(PromotionsManager.applicants_filtered({}, empty, &"uniqueness", true))])
	TestFixtures.check(res, "the sort dropdown reads its four labels off the table",
		PromotionsManager.sort_label(&"uniqueness") == "Uniqueness"
		and PromotionsManager.sort_label(&"fit") == "Fit"
		and PromotionsManager.sort_label(&"level") == "Level"
		and PromotionsManager.sort_label(&"salary") == "Salary"
		and PromotionsManager.sort_label(&"nope") == "", "four sorts, no fifth")


#The View Applicants button of a job ad card.
static func _case_view_applicants(res: Dictionary) -> void:
	GuiFixtures.fresh_promo()
	GuiPromoTests._arrivals(1, 2)
	var seen: Array[int] = []
	var watcher: Callable = func(id: int) -> void:
		seen.append(id)
	GameState.open_hiring_requested.connect(watcher)
	PromotionsManager.view_applicants(2)
	GameState.open_hiring_requested.disconnect(watcher)
	var want: Array = [2]
	TestFixtures.check(res, "View Applicants opens Hiring filtered to that campaign",
		seen == [2] and GameState.hire_filter.size() == 1
		and (GameState.hire_filter.get("from", []) as Array) == want,
		"%s" % [GameState.hire_filter])
	var taken: Dictionary = GameState.take_hire_filter()
	TestFixtures.check(res, "the screen takes the filter once and leaves nothing behind",
		(taken.get("from", []) as Array) == want and GameState.hire_filter.is_empty(),
		"%s then %s" % [taken, GameState.hire_filter])
	var via: Array[int] = [2]
	TestFixtures.check(res, "that filter names the one applicant the campaign sent",
		_sorted_ids(PromotionsManager.applicants_filtered({}, via)) == [21],
		"%s" % [_sorted_ids(PromotionsManager.applicants_filtered({}, via))])


#The Guild Opinion a hire carries and the two reasons hiring refuses.
static func _case_hire(res: Dictionary) -> void:
	GuiPromoTests._fresh_priced()
	GameState.bank_notes = 10000
	TestFixtures.check(res, "the asking rate is worth one step of Guild Opinion",
		PromotionsManager.opinion_delta(320, 320) == 1
		and PromotionsManager.opinion_delta(320, 300) == 0, "asking +1, under it nothing")
	TestFixtures.check(res, "each margin over the asking rate is worth another step",
		PromotionsManager.opinion_delta(320, 352) == 2
		and PromotionsManager.opinion_delta(320, 400) == 3
		and PromotionsManager.opinion_delta(320, 480) == 4
		and PromotionsManager.opinion_delta(320, 640) == 5,
		"+10 gives 2, +25 gives 3, +50 gives 4, +100 gives 5")
	TestFixtures.check(res, "the steps hold for any asking rate",
		PromotionsManager.opinion_delta(260, 286) == 2
		and PromotionsManager.opinion_delta(960, 1200) == 3
		and PromotionsManager.opinion_delta(0, 500) == 0, "260, 960 and a rate of nothing")
	var seen: Array[Dictionary] = []
	var watcher: Callable = func(a: ApplicantData, salary: int, delta: int) -> void:
		seen.append({"id": a.id, "salary": salary, "delta": delta})
	PromotionsManager.applicant_hired.connect(watcher)
	var before: int = GameState.bank_notes
	var counted: int = PromotionsManager.results_of(PromotionsManager.campaign_of(1))
	var doubled: int = PromotionsManager.applicant_of(20).ask * 2
	var first_pay: int = PromotionsManager.hire_charge_for(doubled)
	TestFixtures.check(res, "a hire reports the applicant, the salary and the opinion it earns",
		counted == 3 and PromotionsManager.hire(20, doubled) and seen.size() == 1
		and int(seen[0]["id"]) == 20 and int(seen[0]["salary"]) == doubled and int(seen[0]["delta"]) == 5,
		"%s" % [seen])
	PromotionsManager.applicant_hired.disconnect(watcher)
	TestFixtures.check(res, "hiring takes the pro-rated first pay and drops the applicant off the list",
		first_pay > 0 and GameState.bank_notes == before - first_pay and PromotionsManager.applicant_of(20) == null
		and PromotionsManager.applicants_filtered().size() == 2,
		"bank %d of %d less %d, %d rows" % [GameState.bank_notes, before, first_pay,
		PromotionsManager.applicants_filtered().size()])
	TestFixtures.check(res, "the campaign still counts the merc it brought in",
		PromotionsManager.results_of(PromotionsManager.campaign_of(1)) == counted,
		"%d results" % [PromotionsManager.results_of(PromotionsManager.campaign_of(1))])
	TestFixtures.check(res, "rejecting an applicant drops them too",
		PromotionsManager.reject(21) and PromotionsManager.applicant_of(21) == null
		and PromotionsManager.applicants_filtered().size() == 1
		and not PromotionsManager.reject(21),
		"%d rows left" % [PromotionsManager.applicants_filtered().size()])
	TestFixtures.check(res, "an applicant who is gone cannot be hired",
		GuiPromoTests._reason(PromotionsManager.can_hire(20, 320)) == "No such applicant.",
		GuiPromoTests._reason(PromotionsManager.can_hire(20, 320)))
	TestFixtures.check(res, "the plan roster cap sets how many mercs may still be signed",
		PromotionsManager.max_mercs() == UpgradeDefs.ENTERPRISE_MERCS
		and PromotionsManager.free_slots()
			== UpgradeDefs.ENTERPRISE_MERCS - GameState.mercs.size(),
		"cap %d, %d free" % [PromotionsManager.max_mercs(), PromotionsManager.free_slots()])
	var seat_tier: bool = SubscriptionManager.set_tier("seats", 1)
	TestFixtures.check(res, "a Seats tier adds its mercs to the roster cap",
		seat_tier and PromotionsManager.max_mercs()
			== UpgradeDefs.ENTERPRISE_MERCS + UpgradeDefs.MERCS_PER_SEAT
		and PromotionsManager.free_slots() == UpgradeDefs.ENTERPRISE_MERCS
			+ UpgradeDefs.MERCS_PER_SEAT - GameState.mercs.size(),
		"set_tier %s, cap %d" % [seat_tier, PromotionsManager.max_mercs()])
	TestFixtures.add_mercs(maxi(0, int(UpgradeDefs.PLANS["free"]["max_mercs"]) - GameState.mercs.size()))
	SubscriptionManager.set_plan(SubscriptionManager.Plan.FREE)
	TestFixtures.check(res, "a full roster refuses the hire",
		PromotionsManager.max_mercs() == int(UpgradeDefs.PLANS["free"]["max_mercs"])
		and PromotionsManager.free_slots() == 0
		and GuiPromoTests._reason(PromotionsManager.can_hire(22, 260)) == "No free merc slots.",
		"cap %d, %s" % [PromotionsManager.max_mercs(),
		GuiPromoTests._reason(PromotionsManager.can_hire(22, 260))])
	SubscriptionManager.set_state(SubscriptionManager.Plan.ENTERPRISE, {})
	GameState.bank_notes = 10
	TestFixtures.check(res, "a bank that cannot cover the first month refuses the hire",
		GuiPromoTests._reason(PromotionsManager.can_hire(22, 260))
		== "Not enough notes for their first month." and not PromotionsManager.hire(22, 260),
		GuiPromoTests._reason(PromotionsManager.can_hire(22, 260)))


#Counter-offer odds, what the offer costs and the answer on the third day.
static func _case_counter(res: Dictionary) -> void:
	GuiPromoTests._fresh_priced({"oddJobs": 3})
	var today: int = GameState.day()
	GameState.bank_notes = 1000
	var uid: int = GuiPromoTests._free_uids(res, 1, "one free merc for the counter-offer crew")[0]
	var fit: float = PromotionsManager.merc_fit(uid)
	var team: Array[int] = [uid]
	var ask: int = PromotionsManager.applicant_of(20).ask
	var low: int = roundi(float(ask) * 0.75)
	var base: float = 100.0 - (1.0 - float(low) / float(ask)) * 200.0
	TestFixtures.check(res, "a merc's Odd Job fit is the placeholder draw off their id",
		is_equal_approx(fit, clampf(float(absi(uid * PromotionsManager.FIT_STEP
		+ PromotionsManager.FIT_SEED) % 10) / 2.0 + 0.5, 0.5, 5.0))
		and fit >= 0.5 and fit <= 5.0, "uid %d fit %.1f" % [uid, fit])
	TestFixtures.check(res, "the odds clamp at ninety-five and at five",
		ask > 0 and PromotionsManager.counter_odds(20, ask) == 95
		and PromotionsManager.counter_odds(20, ask * 2) == 95
		and PromotionsManager.counter_odds(20, int(float(ask) * 0.5)) == 5
		and PromotionsManager.counter_odds(20, 0) == 5,
		"at the asking rate %d" % [PromotionsManager.counter_odds(20, ask)])
	TestFixtures.check(res, "a quarter under the asking rate halves the odds",
		PromotionsManager.counter_odds(20, low) == roundi(clampf(base, 5.0, 95.0))
		and absf(float(PromotionsManager.counter_odds(20, low)) - 50.0) <= 1.0 + 100.0 / float(ask),
		"%d at %d of %d" % [PromotionsManager.counter_odds(20, low), low, ask])
	TestFixtures.check(res, "every merc sent lifts the odds by three per fit star",
		PromotionsManager.counter_odds(20, low, team)
		== roundi(clampf(base + fit * PromotionsManager.ODDS_PER_FIT, 5.0, 95.0)),
		"%d with one merc" % [PromotionsManager.counter_odds(20, low, team)])
	TestFixtures.check(res, "an unknown applicant has no odds at all",
		PromotionsManager.counter_odds(99, 100) == 0, "no applicant, no odds")
	TestFixtures.check(res, "an offer at or over the asking rate is no counter-offer",
		GuiPromoTests._reason(PromotionsManager.can_counter(20, ask)) == "That is their asking rate or better.",
		GuiPromoTests._reason(PromotionsManager.can_counter(20, ask)))
	var crowd: Array[int] = [1, 2, 3, 4]
	TestFixtures.check(res, "the Odd Job crew cannot outrun the slots the guild holds",
		GuiPromoTests._reason(PromotionsManager.can_counter(20, low, crowd)) == "Odd Jobs holds 3 mercs.",
		GuiPromoTests._reason(PromotionsManager.can_counter(20, low, crowd)))
	GameState.bank_notes = 10
	TestFixtures.check(res, "the Odd Job pay has to be there before the offer goes out",
		GuiPromoTests._reason(PromotionsManager.can_counter(20, low, team, 25))
		== "Not enough notes for Odd Job pay.",
		GuiPromoTests._reason(PromotionsManager.can_counter(20, low, team, 25)))
	GameState.bank_notes = 1000
	var applicant: ApplicantData = PromotionsManager.applicant_of(20)
	TestFixtures.check(res, "sending the offer pays the crew and marks the applicant countered",
		PromotionsManager.counter(20, low, team, 25) and GameState.bank_notes == 975
		and applicant.status == ApplicantData.STATUS_COUNTERED
		and applicant.counter_offer == low and applicant.counter_day == today
		and applicant.counter_odds > 0, "bank %d, odds %d" % [GameState.bank_notes,
		applicant.counter_odds])
	TestFixtures.check(res, "an applicant waiting on an answer cannot be hired or rejected",
		GuiPromoTests._reason(PromotionsManager.can_hire(20, low)) == "Waiting for their answer."
		and not PromotionsManager.reject(20)
		and GuiPromoTests._reason(PromotionsManager.can_counter(20, low)) == "Waiting for their answer.",
		GuiPromoTests._reason(PromotionsManager.can_hire(20, low)))
	TestFixtures.pass_days(PromotionsManager.COUNTER_DAYS - 1)
	TestFixtures.check(res, "the answer does not come early",
		applicant.status == ApplicantData.STATUS_COUNTERED, "status %s" % [applicant.status])
	var seen: Array[Dictionary] = []
	var watcher: Callable = func(id: int, accepted: bool) -> void:
		seen.append({"id": id, "accepted": accepted})
	PromotionsManager.counter_resolved.connect(watcher)
	TestFixtures.pass_days(1)
	PromotionsManager.counter_resolved.disconnect(watcher)
	var signed_on: bool = applicant.status == ApplicantData.STATUS_HIRED
	TestFixtures.check(res, "the answer lands three days out and settles the applicant",
		seen.size() == 1 and int(seen[0]["id"]) == 20 and (applicant.is_open() or signed_on)
		and applicant.accepted_counter != applicant.refused_counter,
		"%s, hired %s" % [seen, signed_on])
	TestFixtures.check(res, "an accepted offer becomes their rate and a refusal leaves it alone",
		applicant.ask == (low if applicant.accepted_counter else ask)
		and signed_on == applicant.accepted_counter,
		"accepted %s, rate %d" % [applicant.accepted_counter, applicant.ask])


#Arrivals, a campaign running out and the dots a new day leaves behind.
static func _case_day_tick(res: Dictionary) -> void:
	GuiFixtures.fresh_promo(GuiPromoTests.launch_ent())
	GameState.bank_notes = 200000
	var job: CampaignData = TestFixtures.launch_campaign({"type": &"flyers", "days": 30})
	var promo: CampaignData = TestFixtures.launch_campaign({"type": &"flyers",
		"mode": CampaignData.MODE_PROMO, "days": 30})
	var short_run: CampaignData = TestFixtures.launch_campaign({"type": &"flyers", "days": 4})
	var today: int = GameState.day()
	TestFixtures.check(res, "a new job ad arms no arrival day; the 8:00 hire round rolls it",
		job != null and promo != null and short_run != null
		and job.next_arrival_day == -1,
		"due %d, today %d" % [job.next_arrival_day if job != null else -1, today])
	if job == null or promo == null or short_run == null:
		return
	var seen: Array[int] = []
	var watcher: Callable = func(a: ApplicantData) -> void:
		seen.append(a.id)
	PromotionsManager.applicant_arrived.connect(watcher)
	TestFixtures.pass_days(PromotionsManager.ARRIVAL_DAYS - 1)
	TestFixtures.check(res, "no applicant arrives before the ads are due",
		PromotionsManager.applicants.is_empty() and seen.is_empty(), "%s" % [seen])
	TestFixtures.pass_days(1)
	TestFixtures.check(res, "a day tick lands no job applicant", seen.is_empty(), "%s" % [seen])
	PromotionsManager.land_applicant(job)
	PromotionsManager.land_applicant(short_run)
	TestFixtures.check(res, "the two job ads due today each bring one merc in",
		seen == [20, 21] and PromotionsManager.applicants.size() == 2
		and PromotionsManager.applicant_of(21).campaign_id == short_run.id,
		"%s" % [seen])
	var fresh_one: ApplicantData = PromotionsManager.applicant_of(20)
	TestFixtures.check(res, "an arrival comes in filled out, unseen and credited to its ad",
		fresh_one != null and fresh_one.campaign_id == job.id
		and _named_for_merc(fresh_one) and _priced_by_merc(fresh_one) and fresh_one.tradition != ""
		and fresh_one.stats.size() == ApplicantData.STAT_KEYS.size()
		and fresh_one.tools.size() == 1 and fresh_one.knowledges.size() == 1
		and fresh_one.ask >= 1
		and fresh_one.fit >= 0.0 and fresh_one.fit <= 5.0
		and ApplicantData.RARITIES.has(fresh_one.rarity) and fresh_one.unseen
		and PromotionsManager.has_unseen(),
		"%s asking %d" % [fresh_one.name, fresh_one.ask])
	TestFixtures.check(res, "an arrival carries its rolled merc's real ancestry",
		_ancestry_of_merc(fresh_one), "ancestry %s" % [fresh_one.ancestry])
	TestFixtures.check(res, "the campaign counts the arrival among its results",
		PromotionsManager.results_of(job) == 1, "%d results" % [PromotionsManager.results_of(job)])
	TestFixtures.check(res, "clearing one card's dot leaves the rest of the page alone",
		PromotionsManager.mark_applicant_seen(20) and not fresh_one.unseen
		and not PromotionsManager.mark_applicant_seen(20)
		and PromotionsManager.has_unseen(), "one dot of two cleared")
	var via_promo: int = 0
	for row: ApplicantData in PromotionsManager.applicants:
		if row.campaign_id == promo.id:
			via_promo += 1
	TestFixtures.check(res, "a guild promo brings no applicants in and its arrival day posts no contract",
		promo.next_arrival_day == today + 2 * PromotionsManager.ARRIVAL_DAYS
		and PromotionsManager.results_of(promo) == 0 and via_promo == 0,
		"due %d, %d results, %d applicants" % [promo.next_arrival_day,
		PromotionsManager.results_of(promo), via_promo])
	TestFixtures.pass_days(1)
	TestFixtures.check(res, "the ad that ran out stops pulling",
		short_run.is_concluded(GameState.day()) and short_run.next_arrival_day == -1,
		"due %d" % [short_run.next_arrival_day])
	TestFixtures.pass_days(8)
	var via: Array[int] = [job.id]
	var ticked: int = PromotionsManager.applicants_filtered({}, via).size()
	var seen_ticked: int = seen.size()
	for day: int in range(today + 1, GameState.day() + 1):
		PromotionsManager.hire_round(day * TrynnCalendar.MINUTES_PER_DAY + 8 * TrynnCalendar.MINUTES_PER_HOUR)
	PromotionsManager.applicant_arrived.disconnect(watcher)
	var via_job: Array[int] = _sorted_ids(PromotionsManager.applicants_filtered({}, via))
	var walk_ins: int = 0
	for row: ApplicantData in PromotionsManager.applicants:
		if row.pool:
			walk_ins += 1
	TestFixtures.check(res, "day ticks land nothing; the seeded hire rounds land only from the ad still running",
		ticked == 1 and seen_ticked == 2 and seen.size() - seen_ticked == via_job.size() - 1 + walk_ins,
		"%s, seen %s, walk-ins %d" % [via_job, seen, walk_ins])
	TestFixtures.check(res, "an ad that had already run out brings nothing in",
		PromotionsManager.results_of(short_run) == 1,
		"%d results" % [PromotionsManager.results_of(short_run)])
	TestFixtures.check(res, "the guild promo's arrival days posted no contract; the 8:00 round posts them",
		PromotionsManager.results_of(promo) == 0 and GameState.campaign_contracts(promo.id).size() == 0,
		"%d results, %d posted" % [PromotionsManager.results_of(promo),
		GameState.campaign_contracts(promo.id).size()])
	TestFixtures.check(res, "a fixed ad that reaches its last day stays on the list",
		PromotionsManager.campaign_of(short_run.id) != null and short_run.is_concluded(GameState.day()),
		"campaign %d is concluded, not gone" % [short_run.id])


#The merc a hire signs on.
static func _case_hired_merc(res: Dictionary) -> void:
	GuiPromoTests._fresh_priced()
	GameState.bank_notes = 10000
	var before: int = GameState.mercs.size()
	var applicant: ApplicantData = PromotionsManager.applicant_of(20)
	var want_name: String = applicant.name
	var want_level: int = applicant.level
	var want_tradition: String = applicant.tradition
	var salary: int = applicant.ask * 2
	var delta: int = PromotionsManager.opinion_delta(applicant.ask, salary)
	var beats: Array[int] = []
	var beat_watcher: Callable = func() -> void:
		beats.append(1)
	GameState.roster_changed.connect(beat_watcher)
	TestFixtures.check(res, "a hire signs one merc on and says which uid it was",
		PromotionsManager.hire(20, salary) and GameState.mercs.size() == before + 1
		and PromotionsManager.last_hired_uid > 0
		and GameState.merc_by_uid(PromotionsManager.last_hired_uid) != null,
		"roster %d, uid %d" % [GameState.mercs.size(), PromotionsManager.last_hired_uid])
	GameState.roster_changed.disconnect(beat_watcher)
	TestFixtures.check(res, "the hire says the roster changed again once the wage was written",
		beats.size() >= 2, "%d roster signals" % [beats.size()])
	var merc: MercenaryData = GameState.merc_by_uid(PromotionsManager.last_hired_uid)
	TestFixtures.check(res, "the new merc carries the applicant's name and level",
		merc.merc_name == want_name and int(merc.stats.get("level", 0)) == want_level,
		"%s at level %d" % [merc.merc_name, int(merc.stats.get("level", 0))])
	TestFixtures.check(res, "the new merc keeps the tradition the applicant applied with",
		merc.tradition != null and merc.tradition.tradition_name == want_tradition,
		"%s wanted %s" % [merc.tradition.tradition_name if merc.tradition != null else "none",
		want_tradition])
	TestFixtures.check(res, "the agreed salary is the wage the merc signs on at",
		merc.monthly_salary == salary and delta == 5,
		"%d notes, delta %d" % [merc.monthly_salary, delta])
	var wile: int = roundi(float(merc.stats.get("wile", 0.0)))
	TestFixtures.check(res, "the opinion the hire earned sits on top of their opening opinion",
		merc.guild_opinion == clampi(SalarySystem.OPINION_BASE + wile + delta,
			SalarySystem.OPINION_MIN, SalarySystem.OPINION_MAX),
		"opinion %d, wile %d" % [merc.guild_opinion, wile])
	var view: MercView = null
	for row: MercView in GameState.roster:
		if row.uid == PromotionsManager.last_hired_uid:
			view = row
	TestFixtures.check(res, "the roster view of the new merc holds the agreed wage and opinion",
		view != null and delta != 0 and view.monthly_salary == salary
		and view.guild_opinion == merc.guild_opinion,
		"none" if view == null else "%d notes, opinion %d against %d" % [view.monthly_salary,
		view.guild_opinion, merc.guild_opinion])
	TestFixtures.check(res, "hiring takes the pro-rated first pay and leaves the applicant list shorter",
		GameState.bank_notes == 10000 - PromotionsManager.hire_charge_for(salary)
		and PromotionsManager.applicant_of(20) == null,
		"bank %d, charge %d" % [GameState.bank_notes, PromotionsManager.hire_charge_for(salary)])


#What an accepted counter-offer does, with a free merc slot and without one.
static func _case_counter_hire(res: Dictionary) -> void:
	GuiPromoTests._fresh_priced({"oddJobs": 2})
	GameState.bank_notes = 200000
	var hires: Array[Dictionary] = []
	var hire_watcher: Callable = func(a: ApplicantData, salary: int, delta: int) -> void:
		hires.append({"id": a.id, "salary": salary, "delta": delta})
	var answers: Array[Dictionary] = []
	var answer_watcher: Callable = func(id: int, accepted: bool) -> void:
		answers.append({"id": id, "accepted": accepted})
	PromotionsManager.applicant_hired.connect(hire_watcher)
	PromotionsManager.counter_resolved.connect(answer_watcher)
	var first: ApplicantData = PromotionsManager.applicant_of(20)
	var first_offer: int = roundi(float(first.ask) * 0.75)
	PromotionsManager.counter(20, first_offer)
	first.counter_odds = 100
	var before: int = GameState.mercs.size()
	TestFixtures.pass_days(PromotionsManager.COUNTER_DAYS)
	TestFixtures.check(res, "an accepted counter-offer signs the merc on at the offer",
		answers.size() == 1 and bool(answers[0]["accepted"]) and hires.size() == 1
		and int(hires[0]["salary"]) == first_offer and GameState.mercs.size() == before + 1,
		"%s and %s" % [answers, hires])
	TestFixtures.check(res, "a counter-offer hire earns no step of Guild Opinion",
		int(hires[0]["delta"]) == 0
		and GameState.merc_by_uid(PromotionsManager.last_hired_uid).monthly_salary == first_offer,
		"delta %d" % [int(hires[0]["delta"])])
	TestFixtures.check(res, "the applicant who accepted is hired and off the list",
		first.status == ApplicantData.STATUS_HIRED and first.accepted_counter
		and PromotionsManager.applicant_of(20) == null, "status %s" % [first.status])
	var second: ApplicantData = PromotionsManager.applicant_of(21)
	var third: ApplicantData = PromotionsManager.applicant_of(22)
	var second_offer: int = roundi(float(second.ask) * 0.75)
	var third_ask: int = third.ask
	PromotionsManager.counter(21, second_offer)
	PromotionsManager.counter(22, roundi(float(third_ask) * 0.6))
	second.counter_odds = 100
	third.counter_odds = 0
	TestFixtures.add_mercs(maxi(0, int(UpgradeDefs.PLANS["free"]["max_mercs"]) - GameState.mercs.size()))
	SubscriptionManager.set_plan(SubscriptionManager.Plan.FREE)
	var roster: int = GameState.mercs.size()
	TestFixtures.pass_days(PromotionsManager.COUNTER_DAYS)
	PromotionsManager.applicant_hired.disconnect(hire_watcher)
	PromotionsManager.counter_resolved.disconnect(answer_watcher)
	TestFixtures.check(res, "an accepted offer with no free slot leaves them open at the offer",
		second.is_open() and second.accepted_counter and second.ask == second_offer
		and PromotionsManager.free_slots() == 0 and GameState.mercs.size() == roster
		and hires.size() == 1, "status %s at %d" % [second.status, second.ask])
	TestFixtures.check(res, "a refused offer leaves their asking rate where it was",
		third.is_open() and third.refused_counter and not third.accepted_counter
		and third.ask == third_ask
		and PromotionsManager.applicant_of(22) != null, "rate %d" % [third.ask])
	TestFixtures.check(res, "each answer was reported once, accepted or refused",
		answers.size() == 3 and int(answers[1]["id"]) == 21 and bool(answers[1]["accepted"])
		and int(answers[2]["id"]) == 22 and not bool(answers[2]["accepted"]),
		"%s" % [answers])
	SubscriptionManager.set_state(SubscriptionManager.Plan.ENTERPRISE, {})


#The start pool after a reset under seed (below zero rolls fresh), read as names, levels, stats and asks.
static func _pool_under(seed_value: int) -> Array:
	var held: int = PromotionsManager.fixed_seed
	var recent: Array[Dictionary] = NameGenerator.take_recent()
	TestFixtures.reset_generator_rolls()
	PromotionsManager.fixed_seed = seed_value
	PromotionsManager.reset()
	PromotionsManager.fill_start_pool()
	NameGenerator.put_recent(recent)
	PromotionsManager.fixed_seed = held
	var out: Array = []
	for a: ApplicantData in PromotionsManager.applicants:
		out.append([a.name, a.level, a.stats.duplicate(), a.ask])
	return out


#One seed gives one start pool on every reset; another seed, or no seed, gives another.
static func _case_pinned_pool(res: Dictionary) -> void:
	var first: Array = _pool_under(PIN_SEED)
	var again: Array = _pool_under(PIN_SEED)
	var other: Array = _pool_under(PIN_OTHER_SEED)
	var loose: Array = _pool_under(-1)
	var loose_again: Array = _pool_under(-1)
	TestFixtures.check(res, "pinned pool: one seed gives one pool", not first.is_empty() and first == again,
		"%d cards, first %s, again %s" % [first.size(), str(first.slice(0, 1)), str(again.slice(0, 1))])
	TestFixtures.check(res, "pinned pool: another seed gives another pool", first != other, str(other.slice(0, 1)))
	TestFixtures.check(res, "pinned pool: an unpinned reset rolls fresh", loose != loose_again,
		str(loose.slice(0, 1)))
	PromotionsManager.reset()
