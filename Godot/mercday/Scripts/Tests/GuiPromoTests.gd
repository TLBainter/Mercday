class_name GuiPromoTests

#PromotionsManager, CampaignTypeDefs and TraitFilterDefs: the campaign table and its gates, the
#effect and duration rules, the filter rows and their locks, the card stats, the campaign list,
#launching, monthly billing, ending with a refund, the ledger row of every charge and the permit
#gate. Campaigns go out through the real launch and days pass through TestFixtures.pass_days, so
#every bill lands on the real day tick.


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	await host.get_tree().process_frame
	_case_types(res)
	_case_effect(res)
	_case_fit_locations(res)
	_case_duration(res)
	_case_merc_defs(res)
	_case_contract_defs(res)
	_case_card_stats(res)
	_case_list(res)
	_case_launch(res)
	_case_launch_rules(res)
	_case_end_refund(res)
	_case_infinite_billing(res)
	_case_finance(res)
	_case_ledger(res)
	_case_permit_gate(res)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	SubscriptionManager.max_out()
	CampaignClock.reset()
	return TestFixtures.summarize(res, "GUI PROMO")


#The merc filter rows the campaign builder offers, in order, and the six only applicant review adds.
const BUILDER_ROWS: Array[String] = ["salary", "tradition", "ancestry", "vigor", "speed", "dexterity",
	"cognition", "wile"]
const REVIEW_ONLY_ROWS: Array[String] = ["bloodline", "heritage", "criminality", "age", "knowledges",
	"tools"]
#The place whose operations and tele permits GuiFixtures.fresh_promo grants beside the starting one.
const SECOND_PERMIT := 2


#A bare start plus one thirty day Flyers job ad that has pulled in applicants 20, 21 and 22.
static func _fresh_priced(ent: Dictionary = {}) -> void:
	GuiFixtures.fresh_promo(ent)
	_arrivals(3)


#Launches ads thirty day Flyers job ads and passes rounds arrival steps, so rounds x ads applicants
#land, the ads taking turns in launch order.
static func _arrivals(rounds: int, ads: int = 1) -> Array[CampaignData]:
	var cap: int = maxi(30, int(SubscriptionManager.entitlements().get("maxPromoDays", 0)))
	SubscriptionManager.set_entitlements({"promotions": true, "jobPostings": true, "maxPromoDays": cap})
	GameState.bank_notes = maxi(GameState.bank_notes, 1000)
	var out: Array[CampaignData] = []
	for _i: int in ads:
		var launched: CampaignData = TestFixtures.launch_campaign({"type": &"flyers", "days": 30})
		if launched != null:
			out.append(launched)
	TestFixtures.pass_days(rounds * 3)
	for _round: int in rounds:
		for ad: CampaignData in out:
			PromotionsManager.land_applicant(ad)
	return out


#The board the card, list, refund and finance cases read: six campaigns launched in two waves, then
#five more days. On day 134 it holds c1 Flyers job 30d, c2 Word of Mouth promo 14d, c3 Radio job
#Infinite, c4 Flyers job 5d (ran out), all from day 122, and c5 Sponsorship job Infinite and c6 Flyers
#job 20d from day 129.
static func _board(res: Dictionary) -> Array[CampaignData]:
	GuiFixtures.fresh_promo(promo_ent())
	GameState.bank_notes = 100000
	var crew: Array[int] = _free_uids(res, 2, "two free mercs for the board crew")
	var out: Array[CampaignData] = []
	out.append(TestFixtures.launch_campaign({"type": &"flyers", "days": 30}))
	out.append(TestFixtures.launch_campaign({"type": &"wom", "mode": CampaignData.MODE_PROMO,
		"days": 14, "crew": crew}))
	out.append(TestFixtures.launch_campaign({"type": &"radio", "infinite": true}))
	out.append(TestFixtures.launch_campaign({"type": &"flyers", "days": 5}))
	TestFixtures.pass_days(7)
	_land(out, [0, 2, 3, 0, 2])
	out.append(TestFixtures.launch_campaign({"type": &"sponsor", "infinite": true, "target": 0}))
	out.append(TestFixtures.launch_campaign({"type": &"flyers", "days": 20}))
	TestFixtures.pass_days(5)
	_land(out, [0, 2, 4, 5, 0, 2])
	var missing: Array[int] = []
	for i: int in out.size():
		if out[i] == null or out[i].id != i + 1:
			missing.append(i + 1)
	TestFixtures.check(res, "the board launches its six campaigns and reaches day 134",
		missing.is_empty() and GameState.day() == 134, "missing %s, day %d" % [missing, GameState.day()])
	return out


#Lands one job applicant per listed board index, in order.
static func _land(board: Array[CampaignData], picks: Array[int]) -> void:
	for i: int in picks:
		if i < board.size() and board[i] != null:
			PromotionsManager.land_applicant(board[i])


#The entitlements a launch case needs: the cheap types, two Odd Job slots, a thirty day cap and
#both tabs open.
static func launch_ent() -> Dictionary:
	return {"promotions": true, "oddJobs": 2, "adDirect": true, "adSponsor": true,
		"maxPromoDays": 30, "jobPostings": true, "guildPromo": true}


#Launch rights for radio and runs of any length on top of the launch set.
static func promo_ent() -> Dictionary:
	var ent: Dictionary = launch_ent()
	ent.merge({"adRadio": true, "maxPromoDays": SubscriptionManager.PROMO_DAYS_INFINITE}, true)
	return ent


static func _campaign(type_key: StringName, mode: String, days: int) -> CampaignData:
	var out := CampaignData.new()
	out.type_key = type_key
	out.mode = mode
	out.days = days
	return out


static func _forever(type_key: StringName, mode: String) -> CampaignData:
	var out: CampaignData = _campaign(type_key, mode, 0)
	out.infinite = true
	out.unit_key = CampaignTypeDefs.UNIT_INFINITE
	return out


static func _reason(verdict: Dictionary) -> String:
	return String(verdict["reason"])


#Reads the launch reason of the campaign once and checks it against the wanted text.
static func _expect_reason(res: Dictionary, label: String, campaign: CampaignData,
		want: String) -> void:
	var reason: String = _reason(PromotionsManager.can_launch(campaign))
	TestFixtures.check(res, label, reason == want, reason)


#The first uids of the roster the guild can still send somewhere. A case that has to launch or
#counter picks its crew here, since earlier crews and the Legal seed may already hold mercs of
#a fresh roster. A roster with too few free mercs fails the case that asked.
static func _free_uids(res: Dictionary, count: int, label: String) -> Array[int]:
	var out: Array[int] = []
	var busy: Array[int] = GameState.busy_uids()
	for merc: MercenaryData in GameState.mercs:
		if out.size() >= count:
			break
		if merc != null and not busy.has(merc.merc_uid):
			out.append(merc.merc_uid)
	if out.size() < count:
		TestFixtures.check(res, label, false, "%d free of %d wanted" % [out.size(), count])
		for merc: MercenaryData in GameState.mercs:
			if out.size() >= count:
				break
			if merc != null and not out.has(merc.merc_uid):
				out.append(merc.merc_uid)
	return out


static func _cids(rows: Array[CampaignData]) -> Array[int]:
	var out: Array[int] = []
	for row: CampaignData in rows:
		out.append(row.id)
	return out


#One campaign list sorted one way, as plain ids.
static func _order(mode: String, key: StringName, ascending: bool, today: int,
		concluded: bool = false, infinite: bool = true) -> Array[int]:
	var list: Array[CampaignData] = PromotionsManager.campaigns_filtered(mode, concluded,
		infinite, today)
	return _cids(PromotionsManager.campaigns_sorted(list, key, ascending, today))


#The entries of want, in the order they appear in have.
static func _kept(have: Array[int], want: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for id: int in have:
		if want.has(id):
			out.append(id)
	return out


#The five campaign types, their gates and what each one costs up front.
static func _case_types(res: Dictionary) -> void:
	var keys: Array[String] = []
	var stars: Array[int] = []
	for row: Dictionary in CampaignTypeDefs.TYPES:
		keys.append(String(row["key"]))
		stars.append(int(row["stars"]))
	TestFixtures.check(res, "the campaign table holds the five campaign types in order",
		keys == ["wom", "flyers", "direct", "radio", "sponsor"], "keys %s" % [keys])
	TestFixtures.check(res, "campaign quality runs one star to five",
		stars == [1, 2, 3, 4, 5], "stars %s" % [stars])
	TestFixtures.check(res, "an unknown type key finds nothing",
		CampaignTypeDefs.find(&"nope").is_empty(), "row %s" % [CampaignTypeDefs.find(&"nope")])
	TestFixtures.check(res, "Word of Mouth needs one Odd Job slot, Flyers the Promotions key",
		not CampaignTypeDefs.unlocked(&"wom", {"oddJobs": 0})
		and CampaignTypeDefs.unlocked(&"wom", {"oddJobs": 1})
		and not CampaignTypeDefs.unlocked(&"flyers", {})
		and CampaignTypeDefs.unlocked(&"flyers", {"promotions": true}),
		"wom on oddJobs, flyers on promotions")
	TestFixtures.check(res, "an unheld ad key keeps Direct Sale, Radio and Sponsorship locked",
		not CampaignTypeDefs.unlocked(&"direct", {})
		and not CampaignTypeDefs.unlocked(&"radio", {})
		and not CampaignTypeDefs.unlocked(&"sponsor", {"adSponsor": false}),
		"adDirect, adRadio and adSponsor all start false")
	TestFixtures.check(res, "a daily type costs its price over its days",
		CampaignTypeDefs.cost(&"flyers", 30) == 150 and CampaignTypeDefs.cost(&"direct", 1) == 40
		and CampaignTypeDefs.cost(&"radio", 7) == 560
		and CampaignTypeDefs.cost(&"sponsor", 2) == 500,
		"flyers 150, direct 40, radio 560, sponsor 500")
	TestFixtures.check(res, "Word of Mouth costs its crew's Odd Job pay and ignores the days",
		CampaignTypeDefs.cost(&"wom", 30, 3, 25) == 75
		and CampaignTypeDefs.cost(&"wom", 1, 3, 25) == 75
		and CampaignTypeDefs.cost(&"wom", 30, 0, 25) == 0,
		"3 mercs at 25 is 75")
	TestFixtures.check(res, "a month of an Infinite campaign is thirty days of its price",
		CampaignTypeDefs.BILL_DAYS == 30 and CampaignTypeDefs.monthly_cost(&"radio") == 2400
		and CampaignTypeDefs.monthly_cost(&"sponsor") == 7500
		and CampaignTypeDefs.monthly_cost(&"wom") == 0,
		"radio 2400, sponsor 7500, wom nothing")
	TestFixtures.check(res, "only Word of Mouth is paid as a crew",
		CampaignTypeDefs.is_crew_paid(&"wom") and not CampaignTypeDefs.is_crew_paid(&"flyers")
		and not CampaignTypeDefs.is_crew_paid(&"sponsor"), "per_day 0 marks the crew types")
	TestFixtures.check(res, "every type but Word of Mouth hands notes back when it ends",
		not bool(CampaignTypeDefs.find(&"wom")["refund"])
		and bool(CampaignTypeDefs.find(&"flyers")["refund"])
		and bool(CampaignTypeDefs.find(&"radio")["refund"]), "the crew was already paid")
	TestFixtures.check(res, "Direct Sale is the only guild-only type and the picks match",
		bool(CampaignTypeDefs.find(&"direct")["guild_only"])
		and not bool(CampaignTypeDefs.find(&"sponsor")["guild_only"])
		and String(CampaignTypeDefs.find(&"direct")["picks"]) == CampaignTypeDefs.PICK_COMPANY
		and String(CampaignTypeDefs.find(&"sponsor")["picks"])
			== CampaignTypeDefs.PICK_COMPANY_OR_EVENT
		and String(CampaignTypeDefs.find(&"flyers")["picks"]) == "",
		"direct picks a company, sponsor a company or event")
	TestFixtures.check(res, "each type names the upgrade tier that unlocks it",
		String(CampaignTypeDefs.find(&"wom")["upgrade_id"]) == "oddjobs"
		and String(CampaignTypeDefs.find(&"flyers")["upgrade_id"]) == "promotions"
		and String(CampaignTypeDefs.find(&"radio")["upgrade_id"]) == "promomethods"
		and int(CampaignTypeDefs.find(&"radio")["upgrade_tier"]) == 2
		and int(CampaignTypeDefs.find(&"sponsor")["upgrade_tier"]) == 3
		and UpgradeDefs.display_tiers(String(CampaignTypeDefs.find(&"sponsor")["upgrade_id"])) == 3,
		"radio is tier 2 of Promo Methods")
	TestFixtures.check(res, "a fixed campaign runs from one day to thirty",
		CampaignTypeDefs.MIN_DAYS == 1 and CampaignTypeDefs.MAX_DAYS == 30,
		"%d to %d" % [CampaignTypeDefs.MIN_DAYS, CampaignTypeDefs.MAX_DAYS])


#How effective each type reads, with and without the Marketing Agency boost.
static func _case_effect(res: Dictionary) -> void:
	var plain: Dictionary = {}
	TestFixtures.check(res, "Word of Mouth varies with the crew and carries no percentage",
		CampaignTypeDefs.effect_text(&"wom", plain) == "Varies"
		and is_equal_approx(CampaignTypeDefs.effect_value(&"wom", plain),
			CampaignTypeDefs.VARIES), "%s" % [CampaignTypeDefs.effect_text(&"wom", plain)])
	TestFixtures.check(res, "an unboosted type reads its own effect as a whole percentage",
		CampaignTypeDefs.effect_text(&"flyers", plain) == "2%"
		and CampaignTypeDefs.effect_text(&"direct", plain) == "9%"
		and CampaignTypeDefs.effect_text(&"radio", plain) == "12%"
		and CampaignTypeDefs.effect_text(&"sponsor", plain) == "15%",
		"2, 9, 12 and 15 per cent")
	var boost: Dictionary = {"adBoost": 25}
	TestFixtures.check(res, "a quarter of Marketing Agency boost lifts every percentage",
		CampaignTypeDefs.effect_text(&"flyers", boost) == "2.5%"
		and CampaignTypeDefs.effect_text(&"direct", boost) == "11.3%"
		and CampaignTypeDefs.effect_text(&"radio", boost) == "15%"
		and CampaignTypeDefs.effect_text(&"sponsor", boost) == "18.8%",
		"9 x 1.25 reads %s" % [CampaignTypeDefs.effect_text(&"direct", boost)])
	TestFixtures.check(res, "the boost rounds to one decimal and Word of Mouth stays Varies",
		CampaignTypeDefs.effect_text(&"flyers", {"adBoost": 7}) == "2.1%"
		and CampaignTypeDefs.effect_text(&"wom", boost) == "Varies",
		"%s" % [CampaignTypeDefs.effect_text(&"flyers", {"adBoost": 7})])
	TestFixtures.check(res, "an unknown type has no effect to read",
		CampaignTypeDefs.effect_text(&"nope", plain) == "Varies", "unknown reads as Varies")


#The places each type can reach.
static func _case_fit_locations(res: Dictionary) -> void:
	TestFixtures.check(res, "the eight campaign locations are named, not numbered",
		CampaignTypeDefs.locations().size() == 8
		and CampaignTypeDefs.location_name(0) == "Aerdis"
		and CampaignTypeDefs.location_name(5) == "Rossade"
		and CampaignTypeDefs.location_name(7) == "Vaernebo"
		and CampaignTypeDefs.location_name(8) == "", "%s" % [CampaignTypeDefs.locations()])
	var wide: Array[int] = [0, 1, 4, 5, 7]
	TestFixtures.check(res, "Radio cannot reach three of the eight locations",
		CampaignTypeDefs.fit_locations(&"radio", wide) == [0, 1, 4]
		and not CampaignTypeDefs.location_allowed(&"radio", 5)
		and not CampaignTypeDefs.location_allowed(&"radio", 6)
		and not CampaignTypeDefs.location_allowed(&"radio", 7)
		and CampaignTypeDefs.location_allowed(&"radio", 1),
		"%s" % [CampaignTypeDefs.fit_locations(&"radio", wide)])
	var two: Array[int] = [3, 5]
	TestFixtures.check(res, "Sponsorship keeps the first location and drops the rest",
		CampaignTypeDefs.fit_locations(&"sponsor", two) == [3]
		and bool(CampaignTypeDefs.find(&"sponsor")["one_loc"])
		and not bool(CampaignTypeDefs.find(&"flyers")["one_loc"]),
		"%s" % [CampaignTypeDefs.fit_locations(&"sponsor", two)])
	TestFixtures.check(res, "Flyers reach everywhere and an off-list index is refused",
		CampaignTypeDefs.fit_locations(&"flyers", wide) == wide
		and not CampaignTypeDefs.location_allowed(&"flyers", -1)
		and not CampaignTypeDefs.location_allowed(&"flyers", 8),
		"%s" % [CampaignTypeDefs.fit_locations(&"flyers", wide)])
	TestFixtures.check(res, "the picker shows the place names the Legal autoload holds",
		TraitFilterDefs.location_names() == CampaignTypeDefs.locations()
		and LegalManager.location(0).name == CampaignTypeDefs.locations()[0],
		"%s" % [TraitFilterDefs.location_names()])


#The duration units, the cap that opens each one and what a unit adds up to.
static func _case_duration(res: Dictionary) -> void:
	TestFixtures.check(res, "the four duration units run days, weeks, months and Infinite",
		CampaignTypeDefs.unit_keys() == [CampaignTypeDefs.UNIT_DAYS,
		CampaignTypeDefs.UNIT_WEEKS, CampaignTypeDefs.UNIT_MONTHS,
		CampaignTypeDefs.UNIT_INFINITE], "%s" % [CampaignTypeDefs.unit_keys()])
	TestFixtures.check(res, "the Infinite cap is the one SubscriptionManager hands out",
		CampaignTypeDefs.INFINITE_CAP == SubscriptionManager.PROMO_DAYS_INFINITE,
		"%d against %d" % [CampaignTypeDefs.INFINITE_CAP,
		SubscriptionManager.PROMO_DAYS_INFINITE])
	var caps: Array[int] = [5, 10, 17, 25, 30, CampaignTypeDefs.INFINITE_CAP]
	var weeks: Array[int] = []
	var months: Array[int] = []
	for cap: int in caps:
		weeks.append(CampaignTypeDefs.unit_qty_max(CampaignTypeDefs.UNIT_WEEKS,
			{"maxPromoDays": cap}))
		months.append(CampaignTypeDefs.unit_qty_max(CampaignTypeDefs.UNIT_MONTHS,
			{"maxPromoDays": cap}))
	TestFixtures.check(res, "the weeks a cap allows never pass the thirty day ceiling",
		weeks == [0, 1, 2, 3, 4, 4], "weeks %s" % [weeks])
	TestFixtures.check(res, "a month only fits once the cap reaches thirty days",
		months == [0, 0, 0, 0, 1, 1], "months %s" % [months])
	TestFixtures.check(res, "no duration at all is offered without the Long Promos cap",
		not CampaignTypeDefs.unit_unlocked(CampaignTypeDefs.UNIT_DAYS, {})
		and not CampaignTypeDefs.unit_unlocked(CampaignTypeDefs.UNIT_DAYS,
			{"maxPromoDays": 0})
		and CampaignTypeDefs.unit_qty_max(CampaignTypeDefs.UNIT_DAYS, {}) == 0,
		"cap 0 allows nothing")
	TestFixtures.check(res, "each unit opens at its own cap",
		CampaignTypeDefs.unit_unlocked(CampaignTypeDefs.UNIT_DAYS, {"maxPromoDays": 5})
		and not CampaignTypeDefs.unit_unlocked(CampaignTypeDefs.UNIT_WEEKS,
			{"maxPromoDays": 5})
		and CampaignTypeDefs.unit_unlocked(CampaignTypeDefs.UNIT_WEEKS, {"maxPromoDays": 10})
		and not CampaignTypeDefs.unit_unlocked(CampaignTypeDefs.UNIT_MONTHS,
			{"maxPromoDays": 25})
		and CampaignTypeDefs.unit_unlocked(CampaignTypeDefs.UNIT_MONTHS, {"maxPromoDays": 30}),
		"weeks at 10, months at 30")
	TestFixtures.check(res, "Infinite waits on the top tier of Long Promos",
		not CampaignTypeDefs.unit_unlocked(CampaignTypeDefs.UNIT_INFINITE,
			{"maxPromoDays": 30})
		and CampaignTypeDefs.unit_unlocked(CampaignTypeDefs.UNIT_INFINITE,
			{"maxPromoDays": CampaignTypeDefs.INFINITE_CAP}), "only the sentinel cap opens it")
	TestFixtures.check(res, "a unit and a quantity add up to plain days",
		CampaignTypeDefs.days_of(CampaignTypeDefs.UNIT_WEEKS, 2) == 14
		and CampaignTypeDefs.days_of(CampaignTypeDefs.UNIT_DAYS, 5) == 5
		and CampaignTypeDefs.days_of(CampaignTypeDefs.UNIT_MONTHS, 1) == 30
		and CampaignTypeDefs.days_of(CampaignTypeDefs.UNIT_INFINITE, 3) == 0
		and CampaignTypeDefs.days_of(&"nope", 3) == 0,
		"2 weeks is %d days" % [CampaignTypeDefs.days_of(CampaignTypeDefs.UNIT_WEEKS, 2)])


#The merc filter rows, their groups, their locks and what counts as narrowing.
static func _case_merc_defs(res: Dictionary) -> void:
	GuiFixtures.fresh_promo(launch_ent())
	var defs: Array[Dictionary] = TraitFilterDefs.merc_defs()
	var hiring: Array[Dictionary] = PromotionsManager.hiring_defs()
	var builder_keys: Array[String] = GuiFixtures.keys_of(defs)
	TestFixtures.check(res, "the builder has the eight design rows and Hiring adds the review rows and Applied Via",
		builder_keys == BUILDER_ROWS
		and hiring.size() == BUILDER_ROWS.size() + REVIEW_ONLY_ROWS.size() + 1
		and TraitFilterDefs.find(defs, &"from").is_empty(),
		"builder %s, hiring %d" % [builder_keys, hiring.size()])
	var leaked: Array[String] = []
	var dropped: Array[String] = []
	for key: String in REVIEW_ONLY_ROWS:
		if not TraitFilterDefs.find(defs, StringName(key)).is_empty():
			leaked.append(key)
		if TraitFilterDefs.find(hiring, StringName(key)).is_empty():
			dropped.append(key)
	TestFixtures.check(res, "bloodline, heritage, criminality, age, knowledges and tools are review only",
		leaked.is_empty() and dropped.is_empty(),
		"the builder carries %s, Hiring lacks %s" % [leaked, dropped])
	TestFixtures.check(res, "the builder fills its four groups with the rows the design lists",
		GuiFixtures.keys_of(TraitFilterDefs.in_group(defs, "Value")) == ["salary"]
		and GuiFixtures.keys_of(TraitFilterDefs.in_group(defs, "Identity"))
		== ["tradition", "ancestry"]
		and GuiFixtures.keys_of(TraitFilterDefs.in_group(defs, "Physical"))
		== ["vigor", "speed", "dexterity"]
		and GuiFixtures.keys_of(TraitFilterDefs.in_group(defs, "Mental"))
		== ["cognition", "wile"], "%s" % [builder_keys])
	GameState.bank_notes = 1000
	var launched: bool = TestFixtures.launch_campaign({"type": &"flyers", "days": 5}) != null \
		and TestFixtures.launch_campaign({"type": &"flyers", "mode": CampaignData.MODE_PROMO,
			"days": 5}) != null \
		and TestFixtures.launch_campaign({"type": &"flyers", "days": 5}) != null
	var from: Dictionary = TraitFilterDefs.find(PromotionsManager.hiring_defs(), &"from")
	var options: Array = from.get("options", [])
	var values: Array = from.get("values", [])
	TestFixtures.check(res, "Applied Via lists the job campaigns, skips the promo and ends with Walk-In",
		launched and options == ["Campaign 1", "Campaign 3", "Walk-In"]
		and values == [1, 3, TraitFilterDefs.WALK_IN], "options %s values %s" % [options, values])
	var bad_group: Array[String] = []
	for def: Dictionary in hiring:
		if not TraitFilterDefs.GROUPS.has(String(def["group"])):
			bad_group.append(String(def["key"]))
	TestFixtures.check(res, "every merc filter sits in one of the four groups",
		bad_group.is_empty(), "off-group rows %s" % [bad_group])
	TestFixtures.check(res, "the Identity group holds tradition and the four trait rows",
		GuiFixtures.keys_of(TraitFilterDefs.in_group(hiring, "Identity"))
		== ["tradition", "ancestry", "bloodline", "heritage", "criminality"],
		"%s" % [GuiFixtures.keys_of(TraitFilterDefs.in_group(hiring, "Identity"))])
	TestFixtures.check(res, "the Mental group holds the two stats, knowledges and tools",
		GuiFixtures.keys_of(TraitFilterDefs.in_group(hiring, "Mental"))
		== ["cognition", "wile", "knowledges", "tools"],
		"%s" % [GuiFixtures.keys_of(TraitFilterDefs.in_group(hiring, "Mental"))])
	TestFixtures.check(res, "the Physical group holds age and the three stats",
		GuiFixtures.keys_of(TraitFilterDefs.in_group(hiring, "Physical"))
		== ["age", "vigor", "speed", "dexterity"],
		"%s" % [GuiFixtures.keys_of(TraitFilterDefs.in_group(hiring, "Physical"))])
	var ancestry: Dictionary = TraitFilterDefs.find(hiring, &"ancestry")
	TestFixtures.check(res, "Ancestry is locked until Hiring Discrimination is held",
		TraitFilterDefs.locked(ancestry, {})
		and TraitFilterDefs.locked(ancestry, {"hiringDiscrim": false})
		and not TraitFilterDefs.locked(ancestry, {"hiringDiscrim": true}),
		"lock key %s" % [ancestry.get("lock", "")])
	var real_names: Array[String] = TraitFilterDefs.ancestry_names()
	var builder_ancestry: Dictionary = TraitFilterDefs.find(defs, &"ancestry")
	TestFixtures.check(res, "the builder and Hiring both list the real ancestries the data sheet holds",
		not real_names.is_empty() and real_names == DataManager.ancestries.keys()
		and builder_ancestry.get("options", []) == real_names
		and builder_ancestry.get("values", []) == real_names
		and ancestry.get("options", []) == real_names and ancestry.get("values", []) == real_names,
		"names %s" % [real_names])
	TestFixtures.check(res, "Bloodline and Age lock on the same key as Ancestry",
		TraitFilterDefs.locked(TraitFilterDefs.find(hiring, &"bloodline"), {})
		and TraitFilterDefs.locked(TraitFilterDefs.find(hiring, &"age"), {})
		and not TraitFilterDefs.locked(TraitFilterDefs.find(hiring, &"age"),
			{"hiringDiscrim": true}), "both name hiringDiscrim")
	TestFixtures.check(res, "Heritage waits on a Background Check, Criminality on a Criminal one",
		TraitFilterDefs.locked(TraitFilterDefs.find(hiring, &"heritage"), {"background": 0})
		and not TraitFilterDefs.locked(TraitFilterDefs.find(hiring, &"heritage"),
			{"background": 1})
		and TraitFilterDefs.locked(TraitFilterDefs.find(hiring, &"criminality"), {})
		and not TraitFilterDefs.locked(TraitFilterDefs.find(hiring, &"criminality"),
			{"criminality": true}), "background tier 1 and criminality")
	var speed: Dictionary = TraitFilterDefs.find(hiring, &"speed")
	TestFixtures.check(res, "Min Speed opens at Mercday Pro and stays open above it",
		TraitFilterDefs.locked(speed, {"plan": "free"})
		and not TraitFilterDefs.locked(speed, {"plan": "pro"})
		and not TraitFilterDefs.locked(speed, {"plan": "enterprise"}),
		"plan tier %d on free" % [TraitFilterDefs.tier_of({"plan": "free"}, "plan")])
	TestFixtures.check(res, "Salary Request, Applied Via and Tradition are never locked",
		not TraitFilterDefs.locked(TraitFilterDefs.find(hiring, &"salary"), {})
		and not TraitFilterDefs.locked(from, {})
		and not TraitFilterDefs.locked(TraitFilterDefs.find(hiring, &"tradition"), {}),
		"no lock key on the three open rows")
	var salary: Dictionary = TraitFilterDefs.find(hiring, &"salary")
	TestFixtures.check(res, "Salary Request is a two-handled slider over the asking rate",
		String(salary["kind"]) == TraitFilterDefs.KIND_SLIDER2
		and String(salary["field"]) == "ask" and float(salary["min"]) == 1.0
		and float(salary["max"]) == 999.0 and float(salary["step"]) == 1.0,
		"kind %s field %s" % [salary["kind"], salary["field"]])
	TestFixtures.check(res, "a stat row reads the applicant's stats dictionary",
		String(TraitFilterDefs.find(hiring, &"vigor")["field"]) == "stats/vigor"
		and String(TraitFilterDefs.find(hiring, &"vigor")["kind"]) == TraitFilterDefs.KIND_MIN,
		"field %s" % [TraitFilterDefs.find(hiring, &"vigor")["field"]])
	TestFixtures.check(res, "a row only narrows once it leaves its own bounds",
		not TraitFilterDefs.active(salary, null)
		and not TraitFilterDefs.active(salary, [1.0, 999.0])
		and TraitFilterDefs.active(salary, [50.0, 999.0])
		and TraitFilterDefs.active(salary, [1.0, 950.0])
		and not TraitFilterDefs.active(TraitFilterDefs.find(hiring, &"vigor"), 0)
		and TraitFilterDefs.active(TraitFilterDefs.find(hiring, &"vigor"), 1)
		and not TraitFilterDefs.active(ancestry, [])
		and TraitFilterDefs.active(ancestry, [real_names[0]]), "bounds mean no filter")
	var picked: Dictionary = {&"ancestry": [real_names[0]], &"tradition": ["Brave"]}
	TestFixtures.check(res, "a group's active count skips the rows the guild cannot read",
		TraitFilterDefs.active_count(hiring, "Identity", picked, {}) == 1
		and TraitFilterDefs.active_count(hiring, "Identity", picked,
			{"hiringDiscrim": true}) == 2,
		"1 without Hiring Discrimination, 2 with it")


#The contract filters a Guild Promo campaign targets, and their tier locks.
static func _case_contract_defs(res: Dictionary) -> void:
	GuiFixtures.fresh_promo()
	var flyers: Array[Dictionary] = TraitFilterDefs.contract_defs(&"flyers")
	var direct: Array[Dictionary] = TraitFilterDefs.contract_defs(&"direct")
	var sponsor: Array[Dictionary] = TraitFilterDefs.contract_defs(&"sponsor")
	TestFixtures.check(res, "a guild campaign targets difficulty, contract type and location",
		GuiFixtures.keys_of(flyers) == ["diff", "ctype", "loc"], "%s" % [GuiFixtures.keys_of(flyers)])
	TestFixtures.check(res, "only a type that names a sponsor leads with the pick",
		GuiFixtures.keys_of(direct) == ["target", "diff", "ctype", "loc"]
		and GuiFixtures.keys_of(sponsor) == ["target", "diff", "ctype", "loc"],
		"direct %s" % [GuiFixtures.keys_of(direct)])
	var target: Dictionary = TraitFilterDefs.find(direct, &"target")
	TestFixtures.check(res, "Direct Sale advertises to any number of the six companies",
		(target["options"] as Array).size() == 6 and String(target["short"]) == "Advertise To"
		and String(target["label"]) == "Advertise To"
		and String(target["kind"]) == TraitFilterDefs.KIND_CHIPS
		and (target["values"] as Array) == (target["options"] as Array)
		and bool(target["full_row"]),
		"kind %s, options %s" % [target["kind"], target["options"]])
	var sponsor_target: Dictionary = TraitFilterDefs.find(sponsor, &"target")
	var sponsor_options: Array = sponsor_target["options"]
	TestFixtures.check(res, "Sponsorship picks one company or one event",
		sponsor_options.size() == 9 and String(sponsor_options[5]) == "Company 6"
		and String(sponsor_options[6]) == "Event 1"
		and String(sponsor_target["label"]) == "Sponsor (Company or Event)"
		and String(sponsor_target["kind"]) == TraitFilterDefs.KIND_ONE,
		"options %s" % [sponsor_options])
	var diff: Dictionary = TraitFilterDefs.find(flyers, &"diff")
	TestFixtures.check(res, "the difficulty range only narrows inside half a star to five",
		not TraitFilterDefs.active(diff, [0.5, 5.0])
		and TraitFilterDefs.active(diff, [1.5, 5.0])
		and TraitFilterDefs.active(diff, [0.5, 4.0]), "stars2 bounds")
	var rows: Array = diff["row_locks"]
	var low: Dictionary = rows[0]
	var high: Dictionary = rows[1]
	TestFixtures.check(res, "the two difficulty handles are separate Guild Promo tiers",
		rows.size() == 2 and String(low["label"]) == "Min"
		and String(low["lock"]) == "gpMinDifficulty" and int(low["upgrade_tier"]) == 2
		and String(high["lock"]) == "gpMaxDifficulty" and int(high["upgrade_tier"]) == 3
		and UpgradeDefs.display_tiers(String(high["upgrade_id"])) == 4,
		"row locks %s" % [rows])
	TestFixtures.check(res, "a difficulty handle stays locked until its own tier is paid for",
		TraitFilterDefs.locked(low, {}) and not TraitFilterDefs.locked(low,
			{"gpMinDifficulty": true}) and TraitFilterDefs.locked(high,
			{"gpMinDifficulty": true}), "the Min tier does not open the Max handle")
	var ctype: Dictionary = TraitFilterDefs.find(flyers, &"ctype")
	TestFixtures.check(res, "the Contract Type section is the fourth Guild Promo tier",
		String(ctype["lock"]) == "gpContractType" and int(ctype["upgrade_tier"]) == 4
		and String(ctype["upgrade_id"]) == TraitFilterDefs.GUILD_PROMO_ID
		and TraitFilterDefs.locked(ctype, {})
		and not TraitFilterDefs.locked(ctype, {"gpContractType": true}),
		"lock %s tier %s" % [ctype["lock"], ctype["upgrade_tier"]])
	var ctype_mods: Array = ctype["mods"]
	var hist: Array[int] = TraitFilterDefs.history(0, TraitFilterDefs.CTYPE_HIST_SEED)
	TestFixtures.check(res, "each contract type module carries its placeholder history",
		ctype_mods.size() == TraitFilterDefs.contract_type_count()
		and int((ctype_mods[0] as Dictionary)["received"]) == hist[0]
		and int((ctype_mods[0] as Dictionary)["completed"]) == hist[1]
		and int((ctype_mods[0] as Dictionary)["failed"]) == hist[2],
		"mod 0 %s against %s" % [ctype_mods[0], hist])
	TestFixtures.check(res, "a contract type module hides the relationship row",
		not bool((ctype_mods[0] as Dictionary)["has_relationship"]),
		"has_relationship %s" % [(ctype_mods[0] as Dictionary)["has_relationship"]])
	var loc: Dictionary = TraitFilterDefs.find(flyers, &"loc")
	var loc_mods: Array = loc["mods"]
	TestFixtures.check(res, "the eight locations show a relationship and gate on a permit",
		loc_mods.size() == 8 and bool((loc_mods[0] as Dictionary)["has_relationship"])
		and int((loc_mods[3] as Dictionary)["relationship"]) == -1
		and String(loc["gate"]) == "opsPermits" and String(loc["short"]) == "Locations",
		"relationship 3 %s" % [(loc_mods[3] as Dictionary)["relationship"]])
	var open_at: int = -1
	var shut_at: int = -1
	for i: int in range(loc_mods.size()):
		if LegalManager.has_permit(i, LegalManager.PERMIT_OPS) and open_at < 0:
			open_at = i
		elif not LegalManager.has_permit(i, LegalManager.PERMIT_OPS) and shut_at < 0:
			shut_at = i
	TestFixtures.check(res, "a location with no operating permit is disabled with the permit note",
		open_at >= 0 and shut_at >= 0
		and not bool((loc_mods[open_at] as Dictionary)["disabled"])
		and bool((loc_mods[shut_at] as Dictionary)["disabled"])
		and String((loc_mods[shut_at] as Dictionary)["disabled_reason"])
			== TraitFilterDefs.NO_PERMIT_NOTE
		and String((loc_mods[7] as Dictionary)["name"]) == "Vaernebo",
		"open %d, shut %d" % [open_at, shut_at])


#The numbers one campaign card reads off itself.
static func _case_card_stats(res: Dictionary) -> void:
	_board(res)
	var t: int = GameState.day()
	var one: CampaignData = PromotionsManager.campaign_of(1)
	TestFixtures.check(res, "a fixed ad paid in full at launch spends by the day and holds the rest",
		one.used(t) == 12 and one.run_days(t) == 12 and one.spent_so_far(t) == 60
		and one.unused_days(t) == 18 and one.budget_remaining(t) == 90
		and one.total_committed(t) == 150 and one.total_cost == 150 and one.next_bill_day == -1
		and is_equal_approx(one.progress(t), 0.4),
		"spent %d, left %d" % [one.spent_so_far(t), one.budget_remaining(t)])
	var radio: CampaignData = PromotionsManager.campaign_of(3)
	TestFixtures.check(res, "an Infinite ad spends every day it has run and holds the days to its first bill",
		radio.used(t) == 12 and radio.spent_so_far(t) == 960 and radio.next_bill_day == 161
		and radio.total_cost == 3120 and radio.unused_days(t) == 27 and radio.budget_remaining(t) == 2160
		and radio.total_committed(t) == 3120
		and is_equal_approx(radio.progress(t), 1.0) and not radio.is_concluded(t),
		"spent %d, left %d" % [radio.spent_so_far(t), radio.budget_remaining(t)])
	var over: CampaignData = PromotionsManager.campaign_of(4)
	TestFixtures.check(res, "an ad that ran out spent its whole budget and no more",
		over.used(t) == 12 and over.run_days(t) == 5 and over.spent_so_far(t) == 25
		and over.total_cost == 25 and over.budget_remaining(t) == 0 and over.is_concluded(t),
		"spent %d over %d days" % [over.spent_so_far(t), over.run_days(t)])
	var crew: CampaignData = PromotionsManager.campaign_of(2)
	TestFixtures.check(res, "a Word of Mouth ad spent its crew pay and holds nothing back",
		crew.spent_so_far(t) == 50 and crew.budget_remaining(t) == 0 and crew.unused_days(t) == 0
		and crew.next_bill_day == -1 and crew.bill_day == -1,
		"crew %d, left %d" % [crew.spent_so_far(t), crew.budget_remaining(t)])
	var forever: CampaignData = PromotionsManager.campaign_of(5)
	TestFixtures.check(res, "a Sponsorship launched on the 10th paid 32 days and has spent five",
		forever.total_cost == 8000 and forever.spent_so_far(t) == 1250
		and forever.budget_remaining(t) == 6750 and forever.total_committed(t) == 8000
		and forever.next_bill_day == 161,
		"spent %d, left %d" % [forever.spent_so_far(t), forever.budget_remaining(t)])
	var late: CampaignData = PromotionsManager.campaign_of(6)
	TestFixtures.check(res, "a later fixed ad counts its own days left",
		late.days_left(t) == 15 and late.total_committed(t) == 100 and late.spent_so_far(t) == 25,
		"%d days left" % [late.days_left(t)])
	TestFixtures.check(res, "the results count every applicant the ad has pulled in",
		PromotionsManager.results_of(one) == 4 and PromotionsManager.results_of(radio) == 4
		and PromotionsManager.results_of(over) == 1 and PromotionsManager.results_of(forever) == 1,
		"%d, %d, %d, %d" % [PromotionsManager.results_of(one), PromotionsManager.results_of(radio),
		PromotionsManager.results_of(over), PromotionsManager.results_of(forever)])
	TestFixtures.check(res, "the success rate is the results a week so far",
		is_equal_approx(PromotionsManager.success_rate(one, t), 4.0 / 12.0 * 7.0)
		and is_equal_approx(PromotionsManager.success_rate(forever, t), 1.4)
		and is_equal_approx(PromotionsManager.success_rate(over, t), 1.4),
		"campaign 1 at %.2f a week" % [PromotionsManager.success_rate(one, t)])
	TestFixtures.check(res, "no campaign has no stats to read",
		PromotionsManager.results_of(null) == 0
		and is_equal_approx(PromotionsManager.success_rate(null, t), 0.0), "both read nothing")


#The My Promotions list: what the two toggles hide and how the five sorts order it.
static func _case_list(res: Dictionary) -> void:
	_board(res)
	var t: int = GameState.day()
	var job: String = CampaignData.MODE_JOB
	TestFixtures.check(res, "the tab count is every campaign of the tab",
		PromotionsManager.campaign_count(job) == 5
		and PromotionsManager.campaign_count(CampaignData.MODE_PROMO) == 1
		and PromotionsManager.campaigns_in(job).size() == 5,
		"%d job ads" % [PromotionsManager.campaign_count(job)])
	TestFixtures.check(res, "the list opens on the running ads and hides the one that ran out",
		_cids(PromotionsManager.campaigns_filtered(job, false, true, t)) == [1, 3, 5, 6],
		"%s" % [_cids(PromotionsManager.campaigns_filtered(job, false, true, t))])
	TestFixtures.check(res, "Show Concluded brings the finished ad back",
		PromotionsManager.campaigns_filtered(job, true, true, t).size() == 5
		and _cids(PromotionsManager.campaigns_filtered(job, true, true, t)).has(4),
		"%d rows" % [PromotionsManager.campaigns_filtered(job, true, true, t).size()])
	TestFixtures.check(res, "dropping the Infinite ads takes two more rows out",
		PromotionsManager.campaigns_filtered(job, false, false, t).size() == 2
		and PromotionsManager.campaigns_filtered(job, true, false, t).size() == 3,
		"%d and %d rows" % [PromotionsManager.campaigns_filtered(job, false, false, t).size(),
		PromotionsManager.campaigns_filtered(job, true, false, t).size()])
	TestFixtures.check(res, "Start Date reads newest first and turns right around",
		_order(job, &"start", false, t) == [6, 5, 3, 1] and _order(job, &"start", true, t)[0] == 3
		and PromotionsManager.CAMPAIGN_SORT_DEFAULT == &"start"
		and not PromotionsManager.CAMPAIGN_ASCENDING_DEFAULT,
		"%s" % [_order(job, &"start", false, t)])
	var left: Array[int] = _order(job, &"left", true, t)
	TestFixtures.check(res, "Time Remaining leads with the ad closest to its end",
		left == [6, 1, 5, 3], "%s" % [left])
	var method: Array[int] = _order(job, &"method", true, t)
	TestFixtures.check(res, "Campaign Method leads with the best method the guild bought",
		method == [5, 3, 6, 1] and PromotionsManager.campaign_of(method[0]).type_key == &"sponsor",
		"%s" % [method])
	var cost: Array[int] = _order(job, &"cost", true, t)
	TestFixtures.check(res, "Cost sorts on the notes the ad has committed",
		cost == [6, 1, 3, 5] and _order(job, &"cost", false, t)[0] == 5, "%s" % [cost])
	var best: Array[int] = _order(job, &"success", false, t)
	TestFixtures.check(res, "Success Rate leads with the ad pulling the most a week",
		best == [3, 1, 6, 5] and _order(job, &"success", true, t)[0] == 6, "%s" % [best])
	var tied: Array[int] = [1, 3]
	TestFixtures.check(res, "campaigns on the same rate hold the newest first, either way",
		_kept(best, tied) == [3, 1]
		and _kept(_order(job, &"success", true, t), tied) == [3, 1],
		"%s" % [_kept(best, tied)])
	TestFixtures.check(res, "the sort dropdown reads its five labels off the table",
		PromotionsManager.CAMPAIGN_SORTS.size() == 5
		and PromotionsManager.campaign_sort_label(&"start") == "Start Date"
		and PromotionsManager.campaign_sort_label(&"left") == "Time Remaining"
		and PromotionsManager.campaign_sort_label(&"success") == "Success Rate"
		and PromotionsManager.campaign_sort_label(&"method") == "Campaign Method"
		and PromotionsManager.campaign_sort_label(&"cost") == "Cost"
		and PromotionsManager.campaign_sort_label(&"nope") == "", "five sorts, no sixth")


#What stops a campaign going out, and what launching one costs.
static func _case_launch(res: Dictionary) -> void:
	GuiFixtures.fresh_promo(launch_ent())
	var today: int = GameState.day()
	PromotionsManager.mark_seen()
	GameState.bank_notes = 1000
	_expect_reason(res, "no campaign refuses with its own reason", null, "No campaign.")
	var radio: CampaignData = _campaign(&"radio", CampaignData.MODE_JOB, 30)
	_expect_reason(res, "a type whose key is not held names itself as locked", radio, "Radio is locked.")
	var direct_job: CampaignData = _campaign(&"direct", CampaignData.MODE_JOB, 30)
	_expect_reason(res, "Direct Sale refuses the Job Ads tab",
		direct_job, "Direct Sale is for Guild Promo only.")
	var direct: CampaignData = _campaign(&"direct", CampaignData.MODE_PROMO, 5)
	_expect_reason(res, "Direct Sale asks who it advertises to", direct, "Choose who to advertise to.")
	var sponsor: CampaignData = _campaign(&"sponsor", CampaignData.MODE_PROMO, 30)
	_expect_reason(res, "Sponsorship asks who it sponsors", sponsor, "Choose who to sponsor.")
	direct.sponsor_target = "Company 2"
	TestFixtures.check(res, "naming the company clears that reason",
		bool(PromotionsManager.can_launch(direct)["ok"]),
		_reason(PromotionsManager.can_launch(direct)))
	var three: CampaignData = _campaign(&"direct", CampaignData.MODE_PROMO, 5)
	var trio: Array[int] = [0, 2, 4]
	three.advertise_targets = trio
	TestFixtures.check(res, "three advertised companies clear the reason on the indices alone",
		bool(PromotionsManager.can_launch(three)["ok"]) and three.sponsor_target == "",
		_reason(PromotionsManager.can_launch(three)))
	var one_pick: CampaignData = _campaign(&"direct", CampaignData.MODE_PROMO, 5)
	var only: Array[int] = [3]
	one_pick.advertise_targets = only
	var no_pick: CampaignData = _campaign(&"direct", CampaignData.MODE_PROMO, 5)
	TestFixtures.check(res, "one company is enough and an empty pick list still refuses",
		bool(PromotionsManager.can_launch(one_pick)["ok"])
		and _reason(PromotionsManager.can_launch(no_pick)) == "Choose who to advertise to.",
		_reason(PromotionsManager.can_launch(one_pick)))
	var sponsor_pick: CampaignData = _campaign(&"sponsor", CampaignData.MODE_PROMO, 3)
	sponsor_pick.sponsor_index = 6
	TestFixtures.check(res, "a sponsored event index clears the sponsor reason",
		bool(PromotionsManager.can_launch(sponsor_pick)["ok"]),
		_reason(PromotionsManager.can_launch(sponsor_pick)))
	var short_run: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 0)
	var long_run: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 31)
	TestFixtures.check(res, "a run shorter than a day or longer than thirty refuses",
		_reason(PromotionsManager.can_launch(short_run)) == "A promo runs at least 1 day."
		and _reason(PromotionsManager.can_launch(long_run)) == "Promos run up to 30 days.",
		_reason(PromotionsManager.can_launch(short_run)))
	var wom: CampaignData = _campaign(&"wom", CampaignData.MODE_PROMO, 14)
	_expect_reason(res, "Word of Mouth needs a crew to send", wom, "Add at least one merc.")
	var crowd: Array[int] = [1, 2, 3]
	wom.crew = crowd
	_expect_reason(res, "the crew cannot outrun the Odd Job slots the guild holds",
		wom, "Odd Jobs holds 2 mercs.")
	var pair: Array[int] = _free_uids(res, 2, "two free mercs for the Word of Mouth crew")
	wom.crew = pair
	TestFixtures.check(res, "Word of Mouth costs its crew's pay and nothing by the day",
		PromotionsManager.launch_cost(wom) == 50 and PromotionsManager.pay_per_of(wom) == 25,
		"cost %d" % [PromotionsManager.launch_cost(wom)])
	GameState.bank_notes = 100
	var pricey: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 30)
	_expect_reason(res, "a campaign the bank cannot cover refuses", pricey, "Not enough notes.")
	GameState.bank_notes = 1000
	var flyers: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 30)
	TestFixtures.check(res, "a launch takes the whole price up front",
		PromotionsManager.launch(flyers) and GameState.bank_notes == 850,
		"bank %d" % GameState.bank_notes)
	TestFixtures.check(res, "the launched campaign is stamped and named after its id",
		flyers.id == 1 and flyers.name == "Campaign 1" and flyers.day_started == today
		and flyers.per_day == 5 and flyers.total_cost == 150 and flyers.next_bill_day == -1 and flyers.bill_day == 2
		and flyers.next_arrival_day == -1,
		"id %d, started %d" % [flyers.id, flyers.day_started])
	TestFixtures.check(res, "the new name is on the roll and the next id moves on",
		PromotionsManager.campaign_name(1) == "Campaign 1"
		and PromotionsManager.next_campaign_name() == "Campaign 2",
		PromotionsManager.next_campaign_name())
	TestFixtures.check(res, "a job campaign joins the Job Ads tab",
		PromotionsManager.campaign_count(CampaignData.MODE_JOB) == 1
		and _cids(PromotionsManager.campaigns_in(CampaignData.MODE_JOB)) == [1],
		"%d job campaigns" % [PromotionsManager.campaign_count(CampaignData.MODE_JOB)])
	TestFixtures.check(res, "ending a campaign that never ran hands the whole price back",
		PromotionsManager.end(1) and GameState.bank_notes == 1000
		and PromotionsManager.campaign_of(1) == null
		and PromotionsManager.campaign_count(CampaignData.MODE_JOB) == 0,
		"bank %d" % [GameState.bank_notes])
	TestFixtures.check(res, "a campaign cannot be ended twice and an unknown id does nothing",
		not PromotionsManager.end(1) and not PromotionsManager.end(99), "both refuse")
	TestFixtures.check(res, "a Word of Mouth promo launches on its crew pay alone",
		PromotionsManager.launch(wom) and GameState.bank_notes == 950 and wom.id == 2
		and wom.total_cost == 50 and wom.per_day == 0
		and wom.next_arrival_day == today + PromotionsManager.ARRIVAL_DAYS,
		"bank %d, cost %d" % [GameState.bank_notes, wom.total_cost])
	TestFixtures.check(res, "the guild promo tab holds the promo",
		PromotionsManager.campaign_count(CampaignData.MODE_PROMO) == 1
		and _cids(PromotionsManager.campaigns_in(CampaignData.MODE_PROMO)) == [2],
		"%s" % [_cids(PromotionsManager.campaigns_in(CampaignData.MODE_PROMO))])
	var far: CampaignData = _campaign(&"sponsor", CampaignData.MODE_JOB, 5)
	far.sponsor_target = "Company 1"
	var one_place: Array[int] = [2]
	far.locations = one_place
	GameState.bank_notes = 5000
	TestFixtures.check(res, "a sponsored job ad goes out on the one location it holds",
		PromotionsManager.launch(far) and far.locations == [2] and far.id == 3
		and far.total_cost == 1250, "%s at %d" % [far.locations, far.total_cost])
	var wide: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 5)
	var places: Array[int] = [0, 2]
	wide.locations = places
	wide.filters[&"loc"] = []
	TestFixtures.check(res, "a launch keeps every location the type reaches and syncs the filter",
		PromotionsManager.launch(wide) and wide.locations == places
		and (wide.filters[&"loc"] as Array) == places and wide.id == 4,
		"%s against %s" % [wide.locations, wide.filters[&"loc"]])
	var many: CampaignData = _campaign(&"direct", CampaignData.MODE_PROMO, 5)
	many.advertise_targets = trio
	many.sponsor_index = 0
	many.sponsor_target = "Company 1, Company 3, Company 5"
	many.advertise_to = CampaignData.TO_COMPANY
	var back: CampaignData = CampaignData.from_dict(many.to_dict())
	TestFixtures.check(res, "a campaign that advertises to three companies survives the save",
		back.advertise_targets == trio and back.sponsor_index == 0
		and back.sponsor_target == many.sponsor_target
		and back.advertise_to == CampaignData.TO_COMPANY,
		"%s" % [back.advertise_targets])
	var older: CampaignData = CampaignData.from_dict({"type_key": "direct", "days": 5,
		"mode": CampaignData.MODE_PROMO, "sponsor_index": 3, "sponsor_target": "Company 4"})
	TestFixtures.check(res, "a campaign saved before the multi pick loads and still launches",
		older.advertise_targets.is_empty() and older.sponsor_index == 3
		and bool(PromotionsManager.can_launch(older)["ok"]),
		_reason(PromotionsManager.can_launch(older)))
	var known: Array[String] = ContractLibrary.contract_type_names()
	var by_index: CampaignData = CampaignData.from_dict({"type_key": "direct", "days": 5,
		"mode": CampaignData.MODE_PROMO, "contract_types": [1, 4.0, 99, -1, 2.5, "", known[1]]})
	var mapped: Array[String] = [known[1], known[4]]
	TestFixtures.check(res, "a campaign saved with type indices loads them as type names, once each",
		by_index.contract_types == mapped, "%s" % [by_index.contract_types])
	var by_name: CampaignData = CampaignData.from_dict({"type_key": "direct", "days": 5,
		"mode": CampaignData.MODE_PROMO, "contract_types": ["Escort", "TEST Gone"]})
	var kept: Array[String] = ["Escort", "TEST Gone"]
	TestFixtures.check(res, "a campaign saved with type names keeps them, and none loads as none",
		by_name.contract_types == kept and CampaignData.from_dict({}).contract_types.is_empty(),
		"%s" % [by_name.contract_types])
	var saved: CampaignData = _campaign(&"flyers", CampaignData.MODE_PROMO, 5)
	saved.contract_types.assign([known[3]])
	var one_type: Array[String] = [known[3]]
	var reloaded: CampaignData = CampaignData.from_dict(saved.to_dict())
	TestFixtures.check(res, "type names survive the save",
		reloaded.contract_types == one_type, "%s" % [reloaded.contract_types])


#The tier gates a launch has to clear.
static func _case_launch_rules(res: Dictionary) -> void:
	GuiFixtures.fresh_promo({"promotions": true, "adRadio": true, "adDirect": true, "adSponsor": true,
		"maxPromoDays": 25, "jobPostings": true, "guildPromo": true})
	GameState.bank_notes = 100000
	var month: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 30)
	_expect_reason(res, "a run past the duration cap names the cap", month, "Promos run up to 25 days.")
	var forever: CampaignData = _forever(&"flyers", CampaignData.MODE_JOB)
	_expect_reason(res, "an Infinite run waits on the top tier of Long Promos",
		forever, "Infinite promos are locked.")
	SubscriptionManager.set_entitlements(
		{"maxPromoDays": SubscriptionManager.PROMO_DAYS_INFINITE})
	TestFixtures.check(res, "the sentinel cap opens both the Infinite run and the thirty day one",
		bool(PromotionsManager.can_launch(forever)["ok"])
		and bool(PromotionsManager.can_launch(month)["ok"]),
		_reason(PromotionsManager.can_launch(forever)))
	var radio: CampaignData = _campaign(&"radio", CampaignData.MODE_JOB, 10)
	var far: Array[int] = [5]
	radio.locations = far
	_expect_reason(res, "a type refuses a location it cannot reach, by name",
		radio, "Radio cannot reach Rossade.")
	var sponsor: CampaignData = _campaign(&"sponsor", CampaignData.MODE_JOB, 10)
	sponsor.sponsor_target = "Company 1"
	var two: Array[int] = [0, 2]
	sponsor.locations = two
	_expect_reason(res, "Sponsorship refuses a second location", sponsor, "Sponsorship takes one location.")
	var promo: CampaignData = _campaign(&"flyers", CampaignData.MODE_PROMO, 10)
	promo.difficulty_lo = 1.5
	_expect_reason(res, "a Guild Promo field the guild has not paid for has to stay put",
		promo, "Minimum Difficulty is locked.")
	promo.difficulty_lo = 0.5
	promo.difficulty_hi = 4.0
	_expect_reason(res, "the Max Difficulty handle is its own tier", promo, "Maximum Difficulty is locked.")
	promo.difficulty_hi = 5.0
	var types: Array[String] = [ContractLibrary.contract_type_names()[2]]
	promo.contract_types = types
	_expect_reason(res, "the Contract Type section is its own tier too", promo, "Contract Type is locked.")
	var open_types: Array[String] = []
	promo.contract_types = open_types
	SubscriptionManager.set_entitlements({"guildPromo": false})
	TestFixtures.check(res, "the Guild Ads tab itself is locked until Guild Promo is held",
		_reason(PromotionsManager.can_launch(promo)) == "Guild Promotion is locked."
		and not PromotionsManager.mode_unlocked(CampaignData.MODE_PROMO,
			SubscriptionManager.entitlements()),
		_reason(PromotionsManager.can_launch(promo)))
	SubscriptionManager.set_entitlements({"guildPromo": true, "jobPostings": false})
	var job: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 10)
	TestFixtures.check(res, "the Job Ads tab is locked until Job Postings are held",
		_reason(PromotionsManager.can_launch(job)) == "Job Postings are locked."
		and bool(PromotionsManager.can_launch(promo)["ok"]),
		_reason(PromotionsManager.can_launch(job)))
	var lock: Dictionary = PromotionsManager.mode_lock(CampaignData.MODE_PROMO)
	TestFixtures.check(res, "a locked tab names the upgrade tier behind it",
		String(lock["upgrade_id"]) == "guildpromo" and int(lock["tier"]) == 1
		and int(lock["tiers"]) == 4 and String(lock["name"]) == "Guild Promo"
		and String(PromotionsManager.mode_lock(CampaignData.MODE_JOB)["upgrade_id"])
			== "promotions" and PromotionsManager.mode_lock("nope").is_empty(),
		"%s" % [lock])
	GuiFixtures.fresh_promo({"promotions": true, "jobPostings": true})
	GameState.bank_notes = 100000
	TestFixtures.check(res, "without the Long Promos cap no campaign goes out at all",
		_reason(PromotionsManager.can_launch(_campaign(&"flyers", CampaignData.MODE_JOB, 5)))
		== "Promos are locked.",
		_reason(PromotionsManager.can_launch(_campaign(&"flyers", CampaignData.MODE_JOB, 5))))


#Ending a campaign early and what it hands back.
static func _case_end_refund(res: Dictionary) -> void:
	_board(res)
	var t: int = GameState.day()
	GameState.bank_notes = 1000
	var preview: Dictionary = PromotionsManager.end_preview(1)
	TestFixtures.check(res, "the confirm dialog reads the unused days and the notes back",
		bool(preview["ok"]) and int(preview["refund"]) == 90 and int(preview["unused"]) == 18
		and not bool(preview["infinite"]) and not bool(preview["crew_paid"]),
		"%s" % [preview])
	TestFixtures.check(res, "ending a fixed ad hands back the days it never used",
		PromotionsManager.end(1) and GameState.bank_notes == 1090
		and PromotionsManager.campaign_of(1) == null
		and PromotionsManager.campaign_count(CampaignData.MODE_JOB) == 4,
		"bank %d" % [GameState.bank_notes])
	TestFixtures.check(res, "an ended ad still answers to its name for the applicants it sent",
		PromotionsManager.campaign_name(1) == "Campaign 1"
		and PromotionsManager.applicant_of(20).campaign_id == 1,
		"%s" % [PromotionsManager.campaign_name(1)])
	var crew: Dictionary = PromotionsManager.end_preview(2)
	TestFixtures.check(res, "a Word of Mouth crew was already paid, so nothing comes back",
		bool(crew["ok"]) and int(crew["refund"]) == 0 and bool(crew["crew_paid"])
		and PromotionsManager.end(2) and GameState.bank_notes == 1090,
		"%s" % [crew])
	var forever: Dictionary = PromotionsManager.end_preview(3)
	TestFixtures.check(res, "ending an Infinite ad hands back the days to its next bill",
		bool(forever["infinite"]) and int(forever["refund"]) == 2160
		and int(forever["unused"]) == 27 and PromotionsManager.end(3)
		and GameState.bank_notes == 3250, "%s" % [forever])
	var over: Dictionary = PromotionsManager.end_preview(4)
	TestFixtures.check(res, "an ad that already ran out cannot be ended and gives nothing",
		not bool(over["ok"]) and int(over["refund"]) == 0 and not PromotionsManager.end(4)
		and PromotionsManager.campaign_of(4) != null, "%s" % [over])
	TestFixtures.check(res, "an unknown id previews nothing",
		not bool(PromotionsManager.end_preview(99)["ok"])
		and int(PromotionsManager.end_preview(99)["refund"]) == 0, "no such campaign")
	TestFixtures.check(res, "the day the ad ran out is still the day it was told to end",
		PromotionsManager.campaign_of(4).is_concluded(t), "concluded before today")


#The monthly charge an Infinite campaign brings on its calendar day, and what a short bank does to it.
static func _case_infinite_billing(res: Dictionary) -> void:
	var ent: Dictionary = {"promotions": true, "adRadio": true, "jobPostings": true,
		"maxPromoDays": SubscriptionManager.PROMO_DAYS_INFINITE}
	GuiFixtures.fresh_promo(ent)
	var today: int = GameState.day()
	TestFixtures.check(res, "the first period runs to the first bill date, capped at a fixed run's length",
		PromotionsManager.first_bill_days(122) == 39 and PromotionsManager.first_bill_days(122, 30) == 30
		and PromotionsManager.first_bill_days(122, 50) == 39 and PromotionsManager.first_bill_days(150) == 24
		and PromotionsManager.first_charge(&"flyers", 122, 30) == 150
		and PromotionsManager.first_charge(&"flyers", 122, 5) == 25,
		"%d days from the 3rd of Erta" % [PromotionsManager.first_bill_days(122)])
	GameState.bank_notes = 10000
	var radio: CampaignData = _forever(&"radio", CampaignData.MODE_JOB)
	var charge: int = PromotionsManager.launch_cost(radio)
	var went: bool = PromotionsManager.launch(radio)
	var after: int = GameState.bank_notes
	TestFixtures.check(res, "an Infinite launch on the 3rd of Erta pays 39 days of its month up front",
		charge == 3120 and charge == PromotionsManager.first_charge(&"radio", today) and went
		and GameState.bank_notes == 10000 - 3120 and radio.days == 0 and radio.total_cost == 3120,
		"charge %d bank %d" % [charge, GameState.bank_notes])
	var first: Dictionary = TrynnCalendar.date_of(radio.next_bill_day * TrynnCalendar.MINUTES_PER_DAY)
	TestFixtures.check(res, "a launch on the 3rd of Erta bills on the 2nd, first on the 2nd of Kusarra",
		today == 122 and radio.bill_day == 2 and radio.next_bill_day == 161
		and int(first["day"]) == 2 and String(first["month_name"]) == "Kusarra",
		"bill day %d, next bill %d" % [radio.bill_day, radio.next_bill_day])
	TestFixtures.check(res, "the first period of an Infinite ad counts its unused days to the first bill",
		radio.unused_days(today) == 39 and radio.budget_remaining(today) == 3120
		and radio.unused_days(150) == 11 and radio.unused_days(161) == 0,
		"%d days" % [radio.unused_days(today)])
	var paid: Array[int] = []
	var watcher: Callable = func(id: int, amount: int) -> void:
		if id == radio.id:
			paid.append(amount)
	PromotionsManager.campaign_billed.connect(watcher)
	TestFixtures.pass_days(160 - GameState.day())
	TestFixtures.check(res, "nothing more is charged before the bill day",
		went and paid.is_empty() and GameState.bank_notes == after, "%s, bank %d" % [paid, GameState.bank_notes])
	TestFixtures.pass_days(1)
	PromotionsManager.campaign_billed.disconnect(watcher)
	var second: Dictionary = TrynnCalendar.date_of(radio.next_bill_day * TrynnCalendar.MINUTES_PER_DAY)
	TestFixtures.check(res, "the bill day charges another month and moves the bill to the 2nd of Urbai",
		GameState.day() == 161 and paid == [2400] and GameState.bank_notes == after - 2400
		and radio.next_bill_day == 191 and int(second["day"]) == 2 and String(second["month_name"]) == "Urbai"
		and radio.next_bill_after(191) == 221,
		"bank %d, %s, next %d" % [GameState.bank_notes, paid, radio.next_bill_day])
	var failed: Array[Dictionary] = []
	var loss: Callable = func(id: int, name: String) -> void:
		failed.append({"id": id, "name": name})
	PromotionsManager.campaign_bill_failed.connect(loss)
	GameState.bank_notes = 100
	TestFixtures.pass_days(191 - GameState.day())
	PromotionsManager.campaign_bill_failed.disconnect(loss)
	TestFixtures.check(res, "a bill the bank cannot cover takes the campaign down",
		failed.size() == 1 and int(failed[0]["id"]) == radio.id
		and PromotionsManager.campaign_of(radio.id) == null and GameState.bank_notes <= 100,
		"%s" % [failed])
	var rows: Array[Dictionary] = PromotionsManager.billing_failures
	TestFixtures.check(res, "the missed charge is written down for the player to read",
		rows.size() == 1 and int(rows[0]["amount"]) == 2400 and int(rows[0]["day"]) == 191
		and String(rows[0]["name"]) == "Campaign 1", "%s" % [rows])
	GuiFixtures.fresh_promo(ent)
	TestFixtures.pass_days(150 - GameState.day())
	GameState.bank_notes = 100000
	var late: CampaignData = _forever(&"radio", CampaignData.MODE_JOB)
	var launched: bool = PromotionsManager.launch(late)
	var due: Array[int] = []
	for row: Dictionary in PromotionsManager.ad_bill_days(150, 90):
		if int(row["campaign_id"]) == late.id:
			due.append(int(row["day"]))
	TestFixtures.check(res, "a launch on the 31st of Erta bills on the 15th, then monthly on the 15th",
		launched and late.day_started == 150 and late.bill_day == 15 and late.next_bill_day == 174
		and due == [174, 204, 234] and late.unused_days(150) == 24,
		"bill day %d, due %s" % [late.bill_day, due])
	var fixed: CampaignData = TestFixtures.launch_campaign({"type": &"flyers", "days": 30})
	var fixed_rows: Array[Dictionary] = []
	if fixed != null:
		for row: Dictionary in PromotionsManager.ad_bill_days(150, 30):
			if int(row["campaign_id"]) == fixed.id:
				fixed_rows.append(row)
	TestFixtures.check(res, "a fixed run past the first bill date pays to it now and is billed the rest later",
		fixed != null and fixed.total_cost == 120 and fixed.next_bill_day == 174
		and PromotionsManager.next_bill_amount(fixed) == 30 and fixed_rows.size() == 1
		and int(fixed_rows[0]["day"]) == 174 and int(fixed_rows[0]["amount"]) == 30
		and PromotionsManager.monthly_ad_bill() == 2400 + 30 and PromotionsManager.billed_count() == 2,
		"%s, monthly %d" % [fixed_rows, PromotionsManager.monthly_ad_bill()])
	var billed: Array[int] = []
	var tally: Callable = func(id: int, amount: int) -> void:
		if fixed != null and id == fixed.id:
			billed.append(amount)
	PromotionsManager.campaign_billed.connect(tally)
	TestFixtures.pass_days(174 - GameState.day())
	PromotionsManager.campaign_billed.disconnect(tally)
	TestFixtures.check(res, "the fixed run's last bill pays through its end and stops billing",
		fixed != null and billed == [30] and fixed.next_bill_day == -1
		and PromotionsManager.next_bill_amount(fixed) == 0,
		"%s" % [billed])
	TestFixtures.pass_days(2)
	var tail: Dictionary = PromotionsManager.end_preview(fixed.id if fixed != null else -1)
	TestFixtures.check(res, "ending it after the last bill hands back the days left to its end",
		bool(tail["ok"]) and int(tail["refund"]) == 20 and int(tail["unused"]) == 4,
		"%s" % [tail])
	CampaignClock.reset()
	CampaignClock.advance_to(TrynnCalendar.START_MINUTE)


#What the Infinite campaigns add to the Finance screen.
static func _case_finance(res: Dictionary) -> void:
	_board(res)
	var t: int = GameState.day()
	TestFixtures.check(res, "the monthly ad bill is the sum of every campaign's next bill",
		PromotionsManager.monthly_ad_bill() == 9900
		and PromotionsManager.infinite_count() == 2 and PromotionsManager.billed_count() == 2,
		"%d notes a month" % [PromotionsManager.monthly_ad_bill()])
	var rows: Array[Dictionary] = PromotionsManager.ad_bill_days(t, 30)
	TestFixtures.check(res, "the next month of charges holds one row per billed campaign",
		rows.size() == 2 and int(rows[0]["day"]) == 161 and int(rows[0]["amount"]) == 2400
		and int(rows[0]["campaign_id"]) == 3 and int(rows[1]["day"]) == 161
		and int(rows[1]["amount"]) == 7500 and int(rows[1]["campaign_id"]) == 5,
		"%s" % [rows])
	TestFixtures.check(res, "a window that ends before the charge is empty",
		PromotionsManager.ad_bill_days(t, 27).is_empty()
		and PromotionsManager.ad_bill_days(t, 0).is_empty(),
		"%s" % [PromotionsManager.ad_bill_days(t, 27)])
	TestFixtures.check(res, "a longer window holds the charges that follow, a month on the same day",
		PromotionsManager.ad_bill_days(t, 60).size() == 4
		and int(PromotionsManager.ad_bill_days(t, 60)[3]["day"]) == 191,
		"%d rows" % [PromotionsManager.ad_bill_days(t, 60).size()])
	PromotionsManager.end(3)
	TestFixtures.check(res, "taking an Infinite ad down takes its charge off the calendar",
		PromotionsManager.monthly_ad_bill() == 7500
		and PromotionsManager.infinite_count() == 1
		and PromotionsManager.ad_bill_days(t, 30).size() == 1,
		"%d notes a month" % [PromotionsManager.monthly_ad_bill()])


#The ledger row every campaign charge and refund leaves behind.
static func _case_ledger(res: Dictionary) -> void:
	_fresh_priced(launch_ent())
	GameState.bank_notes = 200000
	var ledger: MoneyLog = MoneyLog.new()
	GameState.money_logged.connect(ledger.on_money)
	var flyers: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 5)
	PromotionsManager.launch(flyers)
	TestFixtures.check(res, "a launch charge names the campaign and the method it bought",
		_row_is(ledger, "Campaign 2 - Flyers", -25, "ads"), "%s" % [ledger.rows])
	var wom: CampaignData = _campaign(&"wom", CampaignData.MODE_PROMO, 7)
	wom.crew.assign(_free_uids(res, 2, "two free mercs for the ledger crew"))
	PromotionsManager.launch(wom)
	TestFixtures.check(res, "Word of Mouth pay rides the Odd Job reason, not the ads one",
		_row_is(ledger, "Campaign 3 - Word of Mouth", -50, GameState.REASON_ODD_JOB),
		"%s" % [_row(ledger, "Campaign 3 - Word of Mouth")])
	PromotionsManager.end(flyers.id)
	TestFixtures.check(res, "the refund of an ended ad reaches the ledger as a refund",
		_row_is(ledger, "Campaign 2 - Refund", 25, GameState.REASON_ADS),
		"%s" % [_row(ledger, "Campaign 2 - Refund")])
	SubscriptionManager.set_entitlements(
		{"maxPromoDays": SubscriptionManager.PROMO_DAYS_INFINITE})
	var forever: CampaignData = _forever(&"flyers", CampaignData.MODE_JOB)
	PromotionsManager.launch(forever)
	TestFixtures.check(res, "an Infinite launch pays its first period under the ad's name",
		_row_is(ledger, "Campaign 4 - Flyers", -150, GameState.REASON_ADS),
		"%s" % [_row(ledger, "Campaign 4 - Flyers")])
	TestFixtures.pass_days(maxi(0, forever.next_bill_day - GameState.day()))
	TestFixtures.check(res, "the monthly bill of an Infinite ad says which ad it is for",
		_row_is(ledger, "Campaign 4 - Monthly bill", -150, GameState.REASON_ADS),
		"%s" % [_row(ledger, "Campaign 4 - Monthly bill")])
	var team: Array[int] = _free_uids(res, 1, "one free merc for the counter-offer ledger row")
	var counter_row: String = "%s - Counter-offer" % PromotionsManager.applicant_of(20).name
	PromotionsManager.counter(20, roundi(float(PromotionsManager.applicant_of(20).ask) * 0.75), team, 25)
	TestFixtures.check(res, "the crew sent with a counter-offer is paid under the applicant's name",
		_row_is(ledger, counter_row, -25, GameState.REASON_ODD_JOB), "%s" % [_row(ledger, counter_row)])
	var bare: int = 0
	for row: Dictionary in ledger.rows:
		if String(row["reason"]) == "" or String(row["label"]) == "":
			bare += 1
	GameState.money_logged.disconnect(ledger.on_money)
	TestFixtures.check(res, "no campaign charge reaches the ledger without a reason and a label",
		bare == 0 and ledger.rows.size() >= 5, "%d bare of %d rows" % [bare, ledger.rows.size()])


#The operations permit a picked location needs before an ad goes out.
static func _case_permit_gate(res: Dictionary) -> void:
	GuiFixtures.fresh_promo(launch_ent())
	GameState.bank_notes = 100000
	var closed: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 5)
	var one: Array[int] = [1]
	closed.locations = one
	_expect_reason(res, "a place the guild holds no operations permit for refuses by name",
		closed, "No Operations Permit in Aldurstein.")
	var seeded: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 5)
	var pair: Array[int] = [0, 2]
	seeded.locations = pair
	TestFixtures.check(res, "the two held permits let an ad go out in both their places",
		bool(PromotionsManager.can_launch(seeded)["ok"]),
		_reason(PromotionsManager.can_launch(seeded)))
	SubscriptionManager.set_entitlements({"opsPermits": 1})
	var bought: bool = LegalManager.request_permit(1, LegalManager.PERMIT_OPS)
	TestFixtures.check(res, "buying the permit opens that place to the same ad",
		bought and bool(PromotionsManager.can_launch(closed)["ok"]),
		"bought %s, %s" % [bought, _reason(PromotionsManager.can_launch(closed))])
	var bare: CampaignData = _campaign(&"flyers", CampaignData.MODE_JOB, 5)
	TestFixtures.check(res, "an ad that picked no place at all needs no permit",
		bool(PromotionsManager.can_launch(bare)["ok"]),
		_reason(PromotionsManager.can_launch(bare)))
	SubscriptionManager.set_entitlements({"adRadio": true})
	var radio: CampaignData = _campaign(&"radio", CampaignData.MODE_JOB, 5)
	var buern: Array[int] = [6]
	radio.locations = buern
	_expect_reason(res, "a place the type cannot reach is refused before the permit is read",
		radio, "Radio cannot reach Buern.")


#The one money row that carries this label, or an empty dictionary when none does.
static func _row(ledger: MoneyLog, label: String) -> Dictionary:
	for row: Dictionary in ledger.rows:
		if String(row["label"]) == label:
			return row
	return {}


static func _row_is(ledger: MoneyLog, label: String, delta: int, reason: String) -> bool:
	var row: Dictionary = _row(ledger, label)
	if row.is_empty():
		return false
	return int(row["delta"]) == delta and String(row["reason"]) == reason


#Catches the ledger rows GameState hands out while a case runs.
class MoneyLog extends RefCounted:
	var rows: Array[Dictionary] = []

	func on_money(delta: int, reason: String, label: String) -> void:
		rows.append({"delta": delta, "reason": reason, "label": label})
