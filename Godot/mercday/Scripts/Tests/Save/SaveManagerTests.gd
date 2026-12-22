extends RefCounted

#Save checks of the state managers: the census of every class they pack, the registry of the four parts, and one
#played game written, read into a fresh game and written again.

const AUTOLOADS := "res://Scripts/GUI/Autoloads/"
const DATA := "res://Scripts/GUI/Data/"
const DAYS: int = 20
const BANK: int = 4000000
const LOAN_BANK: int = 1000
const APPLICANT_UID: int = 9000
const DRAWS: int = 5
const PROBE: StringName = &"save_probe"
const VIEWED_ID: int = 4242
const SKIP_HOLDER := "OddJobHolds"
const BARE_HOLDER := "ApplicantGenerator"
const MANAGERS: Array[String] = ["BazaarManager", "BenefitsManager", "FinanceLedger", "FinanceManager",
	"LegalManager", "MailCenter", "Mercdave", "MetricsHistory", "NotificationCenter", "PromotionsManager",
	"StockMarket", "SubscriptionManager"]
const DATA_CLASSES: Array[String] = ["ApplicantData", "BazaarItemData", "Bill", "CampaignData", "CaptureData",
	"FineData", "LegalLocationData", "LoanData", "MailInstance", "MetricDef", "NotificationData", "OddJobData",
	"OrderData", "StockCompany", "StockHolding", "StockRng", "TransactionData", "VacationBook", "VacationDays",
	"VacationPolicy", "VacationRequest"]
const PAIR_CLASSES: Array[String] = ["ApplicantData", "BazaarItemData", "CampaignData", "CaptureData", "FineData",
	"LegalLocationData", "OddJobData", "OrderData", "VacationPolicy"]
const PARTS: Array[StringName] = [&"finance", &"services", &"inbox", &"metrics"]
const PART_KEYS: Dictionary = {
	&"finance": ["FinanceManager", "FinanceLedger", "StockMarket", "BenefitsManager"],
	&"services": ["SubscriptionManager", "PromotionsManager", "LegalManager", "BazaarManager", "Mercdave"],
	&"inbox": ["MailCenter", "NotificationCenter"],
	&"metrics": ["MetricsHistory"],
}
const DRAW_KEYS: Array[String] = ["stock", "promotions", "legal", "bazaar", "mail", "vacation"]
const CARD_CLOSED: Dictionary = {"card_open": false, "current": &"", "showing_more": false, "_card_scope": &"",
	"step": -1, "step_total": 0, "_next": -1}


#What the suite keeps between its steps.
class Rig:
	var mercs: Array[MercenaryData] = []
	var table: Dictionary = {}
	var requested: bool = false
	var campaign: CampaignData = null
	var fine: FineData = null
	var capture: CaptureData = null
	var job: OddJobData = null
	var order: OrderData = null
	var request: VacationRequest = null
	var bill_mail: MailInstance = null
	var read_ids: Array[StringName] = []
	var unread_ids: Array[StringName] = []
	var mark_ids: Array[StringName] = []
	var decoded: Dictionary = {}
	var first: Dictionary = {}
	var blank: Dictionary = {}
	var second: Dictionary = {}
	var draws: Dictionary = {}
	var book_before: VacationBook = null
	var generator_before: ApplicantGenerator = null
	var counts: Dictionary = {}


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var rig := Rig.new()
	_case_census(res)
	_build(res, rig)
	_case_registry(res)
	_case_files(res, rig)
	_case_pairs(res)
	_first_pass(res, rig)
	rig.draws = _draws()
	Mercdave.hints_suppressed = true
	_blank_game(res, rig)
	_open_card()
	#The pack was written with a contract open; the read runs with none open.
	NotificationCenter.open_contract_id = -1
	_read_all(res, rig)
	_rewrite(res, rig)
	_case_identity(res, rig)
	_case_mercdave(res, rig)
	_case_views(res, rig)
	_case_rng(res, rig)
	_case_untagged(res)
	_case_halt_lists(res)
	_finish()
	return TestFixtures.summarize(res, "SAVE MANAGER")


#A scheduler saved without the halt fields loads with empty lists and settles its night as open ground; a saved
#trip_in and halt lists come back equal through the save encoding.
static func _case_halt_lists(res: Dictionary) -> void:
	var fresh: ContractScheduler = ContractScheduler.new()
	var old: Dictionary = SaveWalk.pack_fields(fresh, _ctx({}))
	for key: String in ["trip_in", "out_halts", "back_halts", "halt_town", "halts_built"]:
		old.erase(key)
	var loaded: ContractScheduler = ContractScheduler.new()
	SaveWalk.restore_fields(loaded, bytes_to_var(var_to_bytes(old)), _ctx({}))
	loaded.run = ContractRun.new()
	loaded.resume_phase = ContractScheduler.Phase.TRAVEL_OUT
	loaded._halt_at(22 * CampaignClock.MINUTES_PER_HOUR)
	_ok(res, "an old save without halt fields loads empty lists and settles its night as open ground",
		loaded.trip_in.is_empty() and loaded.out_halts.is_empty() and loaded.back_halts.is_empty()
		and loaded.halt_town == "" and loaded.run.halt_place == null and loaded.halts_built == 0,
		"trip %d out %d back %d town %s" % [loaded.trip_in.size(), loaded.out_halts.size(), loaded.back_halts.size(),
		loaded.halt_town])
	var saved: ContractScheduler = ContractScheduler.new()
	saved.trip_in = {"depart": 480, "start_img": Vector2(10.5, 20.0), "target_img": Vector2(300.0, 40.25),
		"travel_mode": "foot", "return_mode": "horse", "placed": true, "foot_exempt": false,
		"out_legs": [{"mode": "foot", "minutes": 90}], "back_legs": [], "travel_min": 900, "back_min": 600}
	saved.out_halts.assign([{"night": 1320, "town": "set_probe", "w": 12.5}, {"night": 2760, "town": "", "w": 30.0}])
	saved.back_halts.assign([{"night": 4200, "town": "set_probe_two", "w": 4.0}])
	saved.halts_built = 3
	var back: ContractScheduler = ContractScheduler.new()
	SaveWalk.restore_fields(back, bytes_to_var(var_to_bytes(SaveWalk.pack_fields(saved, _ctx({})))), _ctx({}))
	_ok(res, "a saved trip_in and halt lists come back equal",
		back.trip_in == saved.trip_in and back.out_halts == saved.out_halts and back.back_halts == saved.back_halts
		and back.halts_built == saved.halts_built,
		"%s %s %s built %d" % [back.trip_in, back.out_halts, back.back_halts, back.halts_built])
	_case_carried_save(res)


#A foot trip_in with carried routes comes back equal through the save encoding and builds the same halt list; the
#detail gives the encoded size of the trip_in with and without the carried routes.
static func _case_carried_save(res: Dictionary) -> void:
	var t: Vector2 = HaltPlanCases.foot_target()
	var found: bool = t != Vector2.INF
	var bare: Dictionary = HaltPlanCases.foot_trip_in(t) if found else {}
	var saved: ContractScheduler = ContractScheduler.new()
	saved.trip_in = bare.duplicate()
	if found:
		saved.trip_in.merge(MapMercVehicles.measured_routes(HaltPlan._trip_link(bare, 0, -1)))
	var back: ContractScheduler = ContractScheduler.new()
	SaveWalk.restore_fields(back, SaveKit.round_trip(SaveWalk.pack_fields(saved, _ctx({}))), _ctx({}))
	var sizes: Vector2i = Vector2i(SaveCodec.pack({"trip_in": bare}).size(), SaveCodec.pack({"trip_in": saved.trip_in}).size())
	var want: Array[Dictionary] = []
	var got: Array[Dictionary] = []
	if found:
		want = HaltPlan.trip_halts(saved.trip_in, 0)
		got = HaltPlan.trip_halts(back.trip_in, 0)
	TestFixtures.check(res, "a saved trip_in with carried routes comes back equal and builds the same halt list",
		found and saved.trip_in.has("out_route") and sizes.y > sizes.x and SaveKit.diff(saved.trip_in, back.trip_in).is_empty()
		and not want.is_empty() and got == want and not MapMercVehicles.carried_route(back.trip_in, 0).is_empty(),
		"encoded trip_in bytes without routes %d with routes %d nights %d/%d diff %s" % [sizes.x, sizes.y, want.size(),
		got.size(), SaveKit.diff(saved.trip_in, back.trip_in).slice(0, 3)])


static func _ok(res: Dictionary, label: String, passed: bool, why: String = "") -> void:
	TestFixtures.check(res, label, passed, "" if passed else why)


static func _first(items: Array) -> Object:
	return null if items.is_empty() else items[0] as Object


static func _joined(lost: PackedStringArray) -> String:
	return "; ".join(lost.slice(0, 3))


static func _has_skip(path: String) -> bool:
	var script: GDScript = load(path) as GDScript
	return script != null and script.get_script_constant_map().has("SAVE_SKIP")


static func _case_census(res: Dictionary) -> void:
	var paths: Array[String] = []
	for cls: String in MANAGERS:
		paths.append(AUTOLOADS + cls + ".gd")
	paths.append(AUTOLOADS + SKIP_HOLDER + ".gd")
	paths.append(AUTOLOADS + BARE_HOLDER + ".gd")
	for cls: String in DATA_CLASSES:
		paths.append(DATA + cls + ".gd")
	for path: String in paths:
		var script: GDScript = load(path) as GDScript
		var found: String = "missing script" if script == null else _joined(SaveWalk.census(script))
		_ok(res, "census_" + path.get_file().get_basename().to_snake_case(), found == "", found)
	var bare: Array[String] = []
	for cls: String in MANAGERS:
		if not _has_skip(AUTOLOADS + cls + ".gd"):
			bare.append(cls)
	if not _has_skip(AUTOLOADS + SKIP_HOLDER + ".gd"):
		bare.append(SKIP_HOLDER)
	_ok(res, "census_skip_on_state_classes", bare.is_empty(),
		TestFixtures.detail(bare, MANAGERS.size() + 1, "state classes"))
	var marked: Array[String] = []
	for cls: String in DATA_CLASSES:
		if _has_skip(DATA + cls + ".gd"):
			marked.append(cls)
	if _has_skip(AUTOLOADS + BARE_HOLDER + ".gd"):
		marked.append(BARE_HOLDER)
	_ok(res, "census_no_skip_on_data_classes", marked.is_empty(),
		TestFixtures.detail(marked, DATA_CLASSES.size() + 1, "data classes"))


static func _case_registry(res: Dictionary) -> void:
	SaveParts.clear()
	SaveParts.ensure()
	var ids: Array[StringName] = SaveParts.ids()
	var files: Array[StringName] = SaveParts.files()
	var order: Array[StringName] = []
	for row: Array in SaveParts.ORDER:
		order.append(StringName(row[0]))
	var missing: Array[String] = []
	var moved: Array[String] = []
	for part: StringName in PARTS:
		if not ids.has(part):
			missing.append(String(part))
		elif ids.find(part) != order.find(part):
			moved.append(String(part))
	_ok(res, "registry_ids", missing.is_empty(), TestFixtures.detail(missing, PARTS.size(), "sections"))
	_ok(res, "registry_order", moved.is_empty(), TestFixtures.detail(moved, PARTS.size(), "sections"))
	var absent: Array[String] = []
	for file: StringName in [&"finance", &"mercday", &"inbox", &"history"]:
		if not files.has(file):
			absent.append(String(file))
	_ok(res, "registry_files", absent.is_empty(), TestFixtures.detail(absent, 4, "files"))


static func _case_files(res: Dictionary, rig: Rig) -> void:
	var cases: Array = [[&"finance", &"finance"], [&"mercday", &"services"], [&"inbox", &"inbox"]]
	for row: Array in cases:
		var file: StringName = row[0]
		var part: StringName = row[1]
		var filed: Dictionary = SaveParts.write_file(file, _ctx(rig.table))
		var direct: Dictionary = _write(part, _ctx(rig.table))
		var lost: PackedStringArray = SaveKit.diff(filed.get(part, {}), direct)
		_ok(res, "registry_file_" + String(file), lost.is_empty(), _joined(lost))


static func _case_pairs(res: Dictionary) -> void:
	var sources: Dictionary = {
		"ApplicantData": _first(PromotionsManager.applicants),
		"BazaarItemData": _first(BazaarManager.catalog),
		"CampaignData": _first(PromotionsManager.campaigns),
		"CaptureData": _first(LegalManager.captured),
		"FineData": _first(LegalManager.fines),
		"LegalLocationData": _first(LegalManager.locations()),
		"OddJobData": _first(LegalManager.odd_jobs),
		"OrderData": _first(BazaarManager.orders),
		"VacationPolicy": BenefitsManager._policy,
	}
	for cls: String in PAIR_CLASSES:
		var label: String = cls.to_snake_case()
		var inst: Object = sources[cls] as Object
		var script: GDScript = load(DATA + cls + ".gd") as GDScript
		if inst == null or script == null:
			_ok(res, "pair_%s_from_pair" % label, false, "no instance")
			_ok(res, "pair_%s_restore" % label, false, "no instance")
			continue
		var pair: Dictionary = inst.call("to_dict") as Dictionary
		var again: Object = SaveWalk.from_pair(script, pair)
		var lost: PackedStringArray = PackedStringArray(["no object"])
		if again != null:
			lost = SaveKit.diff(SaveWalk.pack_fields(inst, SaveContext.new()),
				SaveWalk.pack_fields(again, SaveContext.new()))
		_ok(res, "pair_%s_from_pair" % label, lost.is_empty(), _joined(lost))
		var through: Variant = SaveKit.round_trip({"o": SaveWalk.pack(inst, SaveContext.new())})["o"]
		var ctx := SaveContext.new()
		var back: Object = SaveWalk.restore(through, ctx) as Object
		var gone: PackedStringArray = PackedStringArray(["no object"])
		if back != null:
			gone = SaveKit.diff(pair, back.call("to_dict"))
		_ok(res, "pair_%s_restore" % label, gone.is_empty() and ctx.problems.is_empty(),
			_joined(gone) + "; ".join(ctx.problems))


static func _ctx(table: Dictionary) -> SaveContext:
	var ctx := SaveContext.new()
	ctx.mercs_by_uid = table.duplicate()
	return ctx


static func _table() -> Dictionary:
	var table: Dictionary = {}
	for held: MercenaryData in GameState.mercs:
		table[held.merc_uid] = held
	for value: Variant in PromotionsManager._applicant_mercs.values():
		var applicant: MercenaryData = value as MercenaryData
		if applicant != null:
			table[applicant.merc_uid] = applicant
	return table


static func _tag_applicants() -> void:
	for id: Variant in PromotionsManager._applicant_mercs:
		var applicant: MercenaryData = PromotionsManager._applicant_mercs[id] as MercenaryData
		if applicant != null:
			applicant.merc_uid = APPLICANT_UID + int(id)


static func _keys(part: StringName) -> Array[String]:
	var out: Array[String] = []
	out.assign(PART_KEYS[part])
	return out


static func _write(part: StringName, ctx: SaveContext) -> Dictionary:
	match part:
		&"finance":
			return FinanceParts.write(ctx)
		&"services":
			return ServiceParts.write(ctx)
		&"inbox":
			return InboxParts.write(ctx)
	return MetricsParts.write(ctx)


static func _read(part: StringName, data: Dictionary, ctx: SaveContext) -> void:
	match part:
		&"finance":
			FinanceParts.read(data, ctx)
		&"services":
			ServiceParts.read(data, ctx)
		&"inbox":
			InboxParts.read(data, ctx)
		_:
			MetricsParts.read(data, ctx)


static func _open_card() -> void:
	Mercdave.card_open = true
	Mercdave.current = PROBE
	Mercdave.showing_more = true
	Mercdave._card_scope = PROBE
	Mercdave.step = 2
	Mercdave.step_total = 5
	Mercdave._next = 1


static func _counts() -> Dictionary:
	return {
		"loans": FinanceManager.loans.size(), "closed": FinanceManager.closed_loans.size(),
		"offers": FinanceManager.offers.size(), "requests": FinanceManager.requests.size(),
		"ledger": FinanceLedger.transactions.size(), "companies": StockMarket.companies.size(),
		"holdings": StockMarket.holdings().size(), "rows": BenefitsManager.book.rows.size(),
		"mail": MailCenter._mail.size(), "bills": MailCenter._bills.size(), "due": MailCenter._due.size(),
		"notes": NotificationCenter.items.size(), "fines": LegalManager.fines.size(),
		"captured": LegalManager.captured.size(), "jobs": LegalManager.odd_jobs.size(),
		"permits": LegalManager.permits.size(), "campaigns": PromotionsManager.campaigns.size(),
		"applicants": PromotionsManager.applicants.size(), "applicant_mercs": PromotionsManager._applicant_mercs.size(),
		"cart": BazaarManager.cart.size(), "orders": BazaarManager.orders.size(), "days": MetricsHistory.days(),
		"read": Mercdave._read.size(),
	}


static func _build(res: Dictionary, rig: Rig) -> void:
	TestFixtures.fix_applicant_seed()
	TestFixtures.new_game(7)
	MailFixtures.boot_quiet([])
	Mercdave.reset_for_tests()
	rig.mercs = TestFixtures.add_mercs(5)
	LoanFixtures.set_money(BANK)
	TestFixtures.pass_days(DAYS)
	_build_finance(rig)
	_build_stock()
	_build_benefits(rig)
	_build_mail(rig)
	_build_notes()
	_build_legal(rig)
	_build_promotions(rig)
	_build_bazaar(rig)
	_build_plan()
	_build_mercdave(rig)
	rig.table = _table()
	rig.counts = _counts()
	rig.book_before = BenefitsManager.book
	rig.generator_before = PromotionsManager._generator
	_case_build(res, rig)


static func _build_finance(rig: Rig) -> void:
	LoanFixtures.seed_fixture()
	LoanFixtures.set_money(LOAN_BANK)
	var asked: Dictionary = LoanFixtures.request("Lender 5", LoanFixtures.uids(2), 25)
	rig.requested = FinanceManager.request_loan(asked)
	LoanFixtures.set_money(BANK)
	for i: int in 30:
		var reason: String = GameState.REASON_CONTRACT if i % 2 == 0 else GameState.REASON_GUILD
		FinanceLedger.record(100 + i, reason, "Row %d" % i)


static func _build_stock() -> void:
	StockMarket.buy(1, 3)
	StockMarket.buy(7, 2)
	StockMarket.buy(2, 4)
	for _i: int in 10:
		StockMarket.advance_day()


static func _build_benefits(rig: Rig) -> void:
	BenefitsManager.set_benefit("profit", 37)
	BenefitsManager.add_vacation_taken(GameState.mercs[0].merc_uid, 4)
	rig.request = MailFixtures.request()
	BenefitsManager.book.announce(rig.request)


static func _build_mail(rig: Rig) -> void:
	var asked: MailInstance = MailCenter.deliver(&"F1")
	MailCenter.choose(asked.id, 0)
	rig.bill_mail = MailCenter.deliver(&"B1")
	var note: MailInstance = MailCenter.deliver(&"I1")
	var merc_mail: MailInstance = MailCenter.deliver(&"M5")
	MailCenter.mark_read(note.id)
	MailCenter.archive(merc_mail.id)


static func _build_notes() -> void:
	var offer: NotificationData = NotificationCenter.push(NotificationData.TYPE_LOAN_OFFER, 901)
	NotificationCenter.push(NotificationData.TYPE_STOCK_MOVE, 3,
		{"company_id": 3, "company": "Company", "pct": 5.0, "band": 1})
	NotificationCenter.push(NotificationData.TYPE_GUILD_BUILT, 1)
	NotificationCenter.push(NotificationData.TYPE_CONTRACT_COMPLETED, 12)
	NotificationCenter.mark_read(offer.id)
	NotificationCenter.open_contract_id = VIEWED_ID


static func _build_legal(rig: Rig) -> void:
	var place: int = LegalManager.locations()[0].id
	var blamed: Array[int] = [rig.mercs[2].merc_uid]
	var crew: Array[int] = [rig.mercs[3].merc_uid]
	rig.fine = LegalManager.add_fine(place, "Smuggling", blamed, 5, 900, 12)
	rig.capture = LegalManager.add_capture(rig.mercs[4].merc_uid, place, "Brawling", 6, 8, 500)
	_settle_job(rig.fine.id, crew)
	rig.job = LegalManager.start_odd_job(LegalManager.TARGET_FINE, rig.fine.id, LegalManager.JOB_RENEGOTIATE, crew, 40)
	_buy_permit()


#Runs one job to its end so the legal draw leaves the state every game starts from.
static func _settle_job(fine_id: int, crew: Array[int]) -> void:
	var early: OddJobData = LegalManager.start_odd_job(LegalManager.TARGET_FINE, fine_id, LegalManager.JOB_RENEGOTIATE,
		crew, 40)
	if early == null:
		return
	early.day_started -= LegalManager.JOB_DAYS
	LegalManager._resolve_due_jobs()


static func _buy_permit() -> void:
	for place: LegalLocationData in LegalManager.locations():
		for kind: StringName in place.kinds:
			if bool(LegalManager.can_request(place.id, kind)["ok"]):
				LegalManager.request_permit(place.id, kind)
				return


static func _build_promotions(rig: Rig) -> void:
	if not LegalManager.permits.has(0):
		LegalManager.permits[0] = {"ops": true, "tele": false}
	rig.campaign = TestFixtures.launch_campaign({"type": &"flyers", "days": 30})
	if rig.campaign != null:
		PromotionsManager.land_applicant(rig.campaign)
		PromotionsManager.land_applicant(rig.campaign)
	_tag_applicants()


#The catalog draw is spent at every reset; one more draw moves it off the state a new game reaches.
static func _build_bazaar(rig: Rig) -> void:
	BazaarManager._rng.randf()
	var picks: Array[int] = []
	for entry: BazaarItemData in BazaarManager.catalog:
		if BazaarManager.available(entry):
			picks.append(entry.id)
			if picks.size() == 4:
				break
	if picks.size() < 4:
		return
	BazaarManager.add_to_cart(picks[0], 2)
	BazaarManager.add_to_cart(picks[1])
	rig.order = BazaarManager.place_order()
	BazaarManager.add_to_cart(picks[2], 3)
	BazaarManager.add_to_cart(picks[3])


static func _build_plan() -> void:
	SubscriptionManager._prepaid[UpgradeDefs.ORDER[0]] = 2
	SubscriptionManager._last_bill_day = GameState.day()
	SubscriptionManager.set_entitlements({String(PROBE): true})


static func _build_mercdave(rig: Rig) -> void:
	var hints: Array[StringName] = HintBook.ids()
	if hints.size() < 8:
		return
	for i: int in 3:
		Mercdave.show_hint(hints[i])
		Mercdave.close()
		rig.read_ids.append(hints[i])
	rig.unread_ids.assign([hints[3], hints[4]])
	rig.mark_ids.assign([hints[5], hints[6]])
	Mercdave.scope_key = PROBE
	Mercdave.unread.assign(rig.unread_ids)
	Mercdave.marks.assign(rig.mark_ids)
	Mercdave.show_hint(hints[7])
	rig.read_ids.append(hints[7])


static func _case_build(res: Dictionary, rig: Rig) -> void:
	var tagged: bool = not PromotionsManager._applicant_mercs.is_empty()
	for value: Variant in PromotionsManager._applicant_mercs.values():
		tagged = tagged and (value as MercenaryData).merc_uid >= APPLICANT_UID
	_ok(res, "build_days_recorded", MetricsHistory.days() >= DAYS, "%d days recorded" % MetricsHistory.days())
	_ok(res, "build_roster", GameState.mercs.size() >= 7, "%d mercs" % GameState.mercs.size())
	_ok(res, "build_loans", rig.requested and FinanceManager.requests.size() >= 1 and FinanceManager.loans.size() >= 2,
		"request %s, %d requests, %d loans" % [rig.requested, FinanceManager.requests.size(), FinanceManager.loans.size()])
	_ok(res, "build_loan_books", not FinanceManager.closed_loans.is_empty() and not FinanceManager.offers.is_empty(),
		"%d closed, %d offers" % [FinanceManager.closed_loans.size(), FinanceManager.offers.size()])
	_ok(res, "build_ledger", FinanceLedger.transactions.size() >= 30, "%d rows" % FinanceLedger.transactions.size())
	_ok(res, "build_stock", StockMarket.holdings().size() == 3, "%d holdings" % StockMarket.holdings().size())
	_ok(res, "build_benefits", BenefitsManager.benefit("profit") == 37 and not BenefitsManager.vacation_taken.is_empty(),
		"profit %d" % BenefitsManager.benefit("profit"))
	_ok(res, "build_vacation_mail", rig.request.mail_id != &"" and MailCenter.get_mail(rig.request.mail_id) != null,
		"the request has no mail")
	_ok(res, "build_mail", MailCenter._mail.size() >= 5 and not MailCenter._due.is_empty(),
		"%d mails, %d due" % [MailCenter._mail.size(), MailCenter._due.size()])
	_ok(res, "build_bill", rig.bill_mail != null and rig.bill_mail.bill != null and not MailCenter._bills.is_empty(),
		"no bill")
	_ok(res, "build_notes", NotificationCenter.items.size() >= 4 and NotificationCenter.open_contract_id == VIEWED_ID,
		"%d rows, contract %d open" % [NotificationCenter.items.size(), NotificationCenter.open_contract_id])
	_ok(res, "build_legal", rig.job != null and LegalManager.fines.size() == 1 and LegalManager.captured.size() == 1
		and LegalManager.odd_jobs.size() == 1, "%d fines, %d captures, %d jobs" % [LegalManager.fines.size(),
		LegalManager.captured.size(), LegalManager.odd_jobs.size()])
	_ok(res, "build_permit", not LegalManager.permits.is_empty(), "no permit")
	_ok(res, "build_promotions", rig.campaign != null and PromotionsManager.campaigns.size() >= 1
		and PromotionsManager.applicants.size() >= 2, "campaign %s, %d applicants" % [rig.campaign != null,
		PromotionsManager.applicants.size()])
	_ok(res, "build_applicant_mercs", tagged, "%d applicant mercs" % PromotionsManager._applicant_mercs.size())
	_ok(res, "build_bazaar", rig.order != null and BazaarManager.cart.size() == 2 and BazaarManager.orders.size() == 1,
		"%d cart lines, %d orders" % [BazaarManager.cart.size(), BazaarManager.orders.size()])
	_ok(res, "build_plan", SubscriptionManager.plan() == SubscriptionManager.Plan.ENTERPRISE
		and SubscriptionManager.entitlements().has(String(PROBE)), "plan %d" % SubscriptionManager.plan())
	_ok(res, "build_mercdave", Mercdave.card_open and Mercdave.marks.size() == 2 and Mercdave._read.size() == 4,
		"%d read, %d marks" % [Mercdave._read.size(), Mercdave.marks.size()])


static func _section(packs: Dictionary, part: StringName, key: String) -> Dictionary:
	return (packs[part] as Dictionary).get(key, {}) as Dictionary


static func _int_keys(table: Dictionary) -> bool:
	for key: Variant in table:
		if typeof(key) != TYPE_INT:
			return false
	return not table.is_empty()


static func _first_pass(res: Dictionary, rig: Rig) -> void:
	for part: StringName in PARTS:
		var ctx: SaveContext = _ctx(rig.table)
		var data: Dictionary = _write(part, ctx)
		var missing: Array[String] = []
		for key: String in _keys(part):
			if not data.has(key):
				missing.append(key)
		_ok(res, "pack_clean_" + String(part), ctx.problems.is_empty(), _joined(ctx.problems))
		_ok(res, "pack_keys_" + String(part), missing.is_empty(),
			TestFixtures.detail(missing, _keys(part).size(), "sections"))
		rig.first[part] = data.duplicate(true)
		rig.decoded[part] = SaveKit.round_trip(data)
	for part: StringName in PARTS:
		for key: String in _keys(part):
			var lost: PackedStringArray = SaveKit.diff(_section(rig.first, part, key), _section(rig.decoded, part, key))
			_ok(res, "key_round_trip_" + key.to_snake_case(), lost.is_empty(), _joined(lost))


static func _draws() -> Dictionary:
	var out: Dictionary = {}
	var stock: StockRng = StockMarket.companies[0].rng
	var drawn: Array[float] = []
	for _i: int in DRAWS:
		drawn.append(stock.next())
	out["stock"] = drawn
	var sources: Dictionary = {"promotions": PromotionsManager._rng, "legal": LegalManager._rng,
		"bazaar": BazaarManager._rng, "mail": MailCenter.rolls, "vacation": BenefitsManager.book.rng}
	for key: String in sources:
		var rng: RandomNumberGenerator = sources[key] as RandomNumberGenerator
		var values: Array[float] = []
		for _i: int in DRAWS:
			values.append(rng.randf())
		out[key] = values
	return out


static func _blank_game(res: Dictionary, rig: Rig) -> void:
	TestFixtures.new_game(8)
	_tag_applicants()
	var table: Dictionary = _table()
	var problems: PackedStringArray = PackedStringArray()
	for part: StringName in PARTS:
		var ctx: SaveContext = _ctx(table)
		rig.blank[part] = _write(part, ctx)
		problems.append_array(ctx.problems)
	_ok(res, "blank_pack_clean", problems.is_empty(), _joined(problems))
	for part: StringName in PARTS:
		for key: String in _keys(part):
			var lost: PackedStringArray = SaveKit.diff(_section(rig.first, part, key), _section(rig.blank, part, key))
			_ok(res, "key_blank_differs_" + key.to_snake_case(), not lost.is_empty(), "the second game packs the same")
	_ok(res, "new_game_forgets_hints", Mercdave._read.is_empty() and Mercdave.marks.is_empty()
		and not Mercdave.card_open, "%d hints still read" % Mercdave._read.size())
	_ok(res, "new_game_resets_mail_serial", MailCenter._serial == 0, "serial %d" % MailCenter._serial)
	var fresh: Dictionary = _draws()
	for key: String in DRAW_KEYS:
		var moved: PackedStringArray = SaveKit.diff(rig.draws.get(key, []), fresh.get(key, []))
		_ok(res, "rng_blank_differs_" + key, not moved.is_empty(), "the second game draws the same values")


static func _read_all(res: Dictionary, rig: Rig) -> void:
	for part: StringName in PARTS:
		var ctx: SaveContext = _ctx(rig.table)
		_read(part, rig.decoded[part] as Dictionary, ctx)
		_ok(res, "read_clean_" + String(part), ctx.problems.is_empty(), _joined(ctx.problems))


static func _rewrite(res: Dictionary, rig: Rig) -> void:
	var problems: PackedStringArray = PackedStringArray()
	for part: StringName in PARTS:
		var ctx: SaveContext = _ctx(rig.table)
		rig.second[part] = _write(part, ctx)
		problems.append_array(ctx.problems)
	_ok(res, "rewrite_pack_clean", problems.is_empty(), _joined(problems))
	for part: StringName in PARTS:
		for key: String in _keys(part):
			var lost: PackedStringArray = SaveKit.diff(_section(rig.first, part, key), _section(rig.second, part, key))
			_ok(res, "key_rewrite_equal_" + key.to_snake_case(), lost.is_empty(), _joined(lost))


static func _case_identity(res: Dictionary, rig: Rig) -> void:
	var book: VacationBook = BenefitsManager.book
	var mail: MailInstance = MailCenter.get_mail(rig.request.mail_id)
	var billed: MailInstance = MailCenter.get_mail(rig.bill_mail.id)
	var generator: ApplicantGenerator = PromotionsManager._generator
	_ok(res, "identity_book_kept", is_same(book, rig.book_before), "the book was replaced")
	_ok(res, "identity_vacation_mail_relinked", mail != null and mail.request != null and book.rows.has(mail.request),
		"the mail holds a request outside the book")
	_ok(res, "identity_bill_shared", billed != null and billed.bill != null
		and MailCenter._bills.values().has(billed.bill), "the mail holds a bill that is not filed")
	var strayed: Array[String] = []
	for id: Variant in PromotionsManager._applicant_mercs:
		var merc: MercenaryData = PromotionsManager._applicant_mercs[id] as MercenaryData
		if merc == null or not is_same(rig.table.get(APPLICANT_UID + int(id)), merc):
			strayed.append(str(id))
	_ok(res, "identity_applicant_mercs_kept", strayed.is_empty() and not PromotionsManager._applicant_mercs.is_empty(),
		TestFixtures.detail(strayed, PromotionsManager._applicant_mercs.size(), "applicant mercs"))
	_ok(res, "identity_generator_rebuilt", not is_same(generator, rig.generator_before), "the generator was kept")
	_ok(res, "identity_generator_draws", is_same(generator._rng, PromotionsManager._rng), "the generator draws elsewhere")
	_ok(res, "identity_generator_mercs", is_same(generator._mercs, PromotionsManager._applicant_mercs),
		"the generator holds another table")
	var untyped: Array[String] = []
	for source: Variant in MetricsHistory._rows:
		var rows: Array = MetricsHistory._rows[source] as Array
		if not rows.is_typed() or rows.get_typed_builtin() != TYPE_DICTIONARY:
			untyped.append(str(source))
	_ok(res, "identity_metrics_typed", untyped.is_empty() and not MetricsHistory._rows.is_empty(),
		TestFixtures.detail(untyped, MetricsHistory._rows.size(), "sources"))
	var lost: PackedStringArray = SaveKit.diff(rig.counts, _counts())
	_ok(res, "identity_counts_kept", lost.is_empty(), _joined(lost))
	var company: StockCompany = StockMarket.companies[0]
	_ok(res, "identity_stock_history_packed", typeof(company.history) == TYPE_PACKED_FLOAT32_ARRAY
		and not company.history.is_empty(), "%d prices" % company.history.size())
	_ok(res, "identity_holding_keys", _int_keys(StockMarket._holdings), "the holdings lost their number keys")
	_ok(res, "identity_permit_keys", _int_keys(LegalManager.permits), "the permits lost their number keys")
	_ok(res, "identity_cart_keys", _int_keys(BazaarManager.cart), "the cart lost its number keys")


static func _case_mercdave(res: Dictionary, rig: Rig) -> void:
	var forgotten: Array[String] = []
	for id: StringName in rig.read_ids:
		if not Mercdave.is_read(id):
			forgotten.append(String(id))
	var packed: Dictionary = _section(rig.first, &"services", "Mercdave")
	_ok(res, "mercdave_read_kept", forgotten.is_empty() and not rig.read_ids.is_empty(),
		TestFixtures.detail(forgotten, rig.read_ids.size(), "hints"))
	var open: Array[String] = []
	var kept: Array[String] = []
	for field: String in CARD_CLOSED:
		if Mercdave.get(field) != CARD_CLOSED[field]:
			open.append(field)
		if packed.has(field):
			kept.append(field)
	_ok(res, "mercdave_card_closed", open.is_empty(), "still open: " + ", ".join(open))
	_ok(res, "mercdave_card_not_packed", not packed.is_empty() and kept.is_empty(), "packed: " + ", ".join(kept))
	_ok(res, "mercdave_scope_kept", Mercdave.scope_key == PROBE and SaveKit.diff(rig.unread_ids, Mercdave.unread).is_empty()
		and SaveKit.diff(rig.mark_ids, Mercdave.marks).is_empty(), "the scope changed")
	_ok(res, "mercdave_suppression_not_packed", not packed.is_empty() and not packed.has("hints_suppressed"),
		"the flag is part of the pack")
	_ok(res, "mercdave_suppression_stays", Mercdave.hints_suppressed, "the flag was cleared")


#Screen and test-run fields stay out of the pack, and a read leaves the open contract as it finds it.
static func _case_views(res: Dictionary, rig: Rig) -> void:
	var notes: Dictionary = _section(rig.first, &"inbox", "NotificationCenter")
	_ok(res, "notify_view_not_packed", not notes.is_empty() and not notes.has("open_contract_id"),
		"the open contract is part of the pack")
	_ok(res, "notify_view_stays", NotificationCenter.open_contract_id == -1,
		"the read opened contract %d" % NotificationCenter.open_contract_id)
	var promo: Dictionary = _section(rig.first, &"services", "PromotionsManager")
	_ok(res, "promotions_pin_not_packed", not promo.is_empty() and not promo.has("fixed_seed"),
		"the seed pin is part of the pack")


static func _case_rng(res: Dictionary, rig: Rig) -> void:
	var again: Dictionary = _draws()
	for key: String in DRAW_KEYS:
		var lost: PackedStringArray = SaveKit.diff(rig.draws.get(key, []), again.get(key, []))
		_ok(res, "rng_continues_" + key, lost.is_empty(), _joined(lost))


#An applicant merc has no uid until it is hired, so the services section saves it inline and no table holds it.
static func _case_untagged(res: Dictionary) -> void:
	var roster: Dictionary = {}
	for held: MercenaryData in GameState.mercs:
		roster[held.merc_uid] = held
	var named: Dictionary = {}
	var before: Array[MercenaryData] = []
	for id: Variant in PromotionsManager._applicant_mercs:
		var merc: MercenaryData = PromotionsManager._applicant_mercs[id] as MercenaryData
		merc.merc_uid = 0
		named[id] = merc.merc_name
		before.append(merc)
	var packed_ctx: SaveContext = _ctx(roster)
	var first: Dictionary = _write(&"services", packed_ctx).duplicate(true)
	_ok(res, "untagged_pack_clean", not before.is_empty() and packed_ctx.problems.is_empty(), _joined(packed_ctx.problems))
	var decoded: Dictionary = SaveKit.round_trip(first)
	TestFixtures.new_game(9)
	var moved: PackedStringArray = SaveKit.diff(first, _write(&"services", _ctx(roster)))
	_ok(res, "untagged_blank_differs", not moved.is_empty(), "the second game packs the same")
	var read_ctx: SaveContext = _ctx(roster)
	_read(&"services", decoded, read_ctx)
	_ok(res, "untagged_read_clean", read_ctx.problems.is_empty(), _joined(read_ctx.problems))
	var again_ctx: SaveContext = _ctx(roster)
	var lost: PackedStringArray = SaveKit.diff(first, _write(&"services", again_ctx))
	_ok(res, "untagged_repack_equal", lost.is_empty() and again_ctx.problems.is_empty(),
		_joined(lost) + _joined(again_ctx.problems))
	var strayed: Array[String] = []
	for id: Variant in named:
		var merc: MercenaryData = PromotionsManager._applicant_mercs.get(id, null) as MercenaryData
		if merc == null or merc.merc_uid != 0 or merc.merc_name != named[id] or before.has(merc):
			strayed.append(str(id))
	_ok(res, "untagged_mercs_restored", strayed.is_empty() and PromotionsManager._applicant_mercs.size() == named.size(),
		TestFixtures.detail(strayed, named.size(), "applicant mercs"))
	var generator: ApplicantGenerator = PromotionsManager._generator
	_ok(res, "untagged_generator_shared", is_same(generator._mercs, PromotionsManager._applicant_mercs)
		and is_same(generator._rng, PromotionsManager._rng), "the generator holds another table or draw")


static func _finish() -> void:
	MailFixtures.sample_catalog()
	PromotionsManager.fixed_seed = -1
	Mercdave.hints_suppressed = false
	SaveParts.clear()
