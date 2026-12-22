extends RefCounted

#The onboarding walk with the team weakened before the first contract is picked, so the first
#Dispatch shows the odds question of a band under good: Go Back releases the contract and the question is asked again,
#and the second answer sends the team. A repeat of the first walk under its seed plays one contract roll twice.

const WalkCases: GDScript = preload("res://Scripts/Tests/Walk/WalkCases.gd")
const WEAK_ROW: StringName = &"ob_59a3"
const MID_ASK: StringName = &"ob_59om"
const LOW_ASK: StringName = &"ob_59ol"
const SENT_LINE: StringName = &"ob_59a7"
const SEARCH_STEPS: int = 12
#Ms of pricing tries one frame takes during the weakening.
const PRICE_MS: int = 50
#The level the band reads and the travel pace stay as drawn.
const KEEP_STATS: Array[String] = ["level", "pace"]

static var _priced_from: int = 0


static func run(host: Node, opts: Dictionary = {}) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var given: Dictionary = WalkCases.options() if opts.is_empty() else opts
	given.merge({"seed_a": WalkCases.SEED_A, "seed_b": WalkCases.SEED_B})
	if not await WalkCases.apply_mode(res, host, given):
		return TestFixtures.summarize(res, "ONBOARDING ODDS WALK")
	var shell: CanvasItem = WalkCases.hide_host(host)
	var seed_a: int = int(given["seed_a"])
	var mid: Vector2i = Vector2i(OnboardingFx.ODDS_MID, OnboardingFx.ODDS_GOOD)
	var low: Vector2i = Vector2i(0, OnboardingFx.ODDS_MID)
	var first: Dictionary = await _case_weak(res, host, given, seed_a, mid, MID_ASK, "mid odds")
	await _case_weak(res, host, given, int(given["seed_b"]), low, LOW_ASK, "low odds")
	var quiet: Dictionary = given.duplicate()
	quiet["shots"] = ""
	var again: Dictionary = await _case_weak(res, host, quiet, seed_a, mid, MID_ASK, "mid odds repeat")
	_check_repeat(res, first, again, seed_a)
	if shell != null:
		shell.visible = true
	Onboarding.end()
	return TestFixtures.summarize(res, "ONBOARDING ODDS WALK")


#One walk under seed_i weakened into band (low inclusive, high exclusive) and answered by WalkCases.NO_PATH.
static func _case_weak(res: Dictionary, host: Node, opts: Dictionary, seed_i: int, band: Vector2i, ask: StringName,
		tag: String) -> Dictionary:
	var state: Dictionary = {"weak": {}, "entry": -1, "back": {}}
	var boards: Array[String] = []
	var odds: Array[int] = []
	var started: int = Time.get_ticks_msec()
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, seed_i, WalkCases.NO_PATH, tag, boards, odds,
		{WEAK_ROW: _on_pick.bind(band, state)})
	var press: int = odds[0] if not odds.is_empty() else -1
	print("WALK WEAK %s seed %d band %d to %d press odds %d team %s in %d ms" % [tag, seed_i, band.x, band.y - 1, press,
		state["weak"], Time.get_ticks_msec() - started])
	TestFixtures.check(res, "%s (seed %d): the press shows odds %d inside %d to %d and %s shows" % [tag, seed_i, press,
		band.x, band.y - 1, ask], press >= band.x and press < band.y and driver.shown.has(ask), "team %s" % state["weak"])
	var back: Dictionary = state["back"]
	TestFixtures.check(res, "%s: Go Back returns to the contract pick with the contract released" % tag,
		not back.is_empty() and back["status"] == BoardEntry.STATUS_DRAFT and int(back["runs"]) == 0
		and not bool(back["active"]), str(back))
	var asks: int = driver.asked(ask)
	var last_ask: int = driver.shown.rfind(ask)
	var sent: int = driver.shown.rfind(SENT_LINE)
	TestFixtures.check(res, "%s: %s is asked again and its second answer sends the team to %s" % [tag, ask, SENT_LINE],
		asks == 2 and last_ask >= 0 and sent > last_ask, "asked %d, %s at %d, %s at %d" % [asks, ask, last_ask,
			SENT_LINE, sent])
	return {"driver": driver, "board": boards[0] if not boards.is_empty() else "", "odds": press}


#Same board, applicant list, step table, press odds and return line on both walks of one seed.
static func _check_repeat(res: Dictionary, first: Dictionary, again: Dictionary, seed_i: int) -> void:
	var one: WalkDriver = first["driver"]
	var two: WalkDriver = again["driver"]
	TestFixtures.check(res, "two weak walks under seed %d draw one board and one applicant list" % seed_i,
		first["board"] != "" and first["board"] == again["board"], "%s | %s" % [first["board"], again["board"]])
	var a: Array[String] = one.shape()
	var b: Array[String] = two.shape()
	var split: String = ""
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			split = ", step %d %s | %s" % [i, a[i], b[i]]
			break
	TestFixtures.check(res, "two weak walks under seed %d give one step table and one press odds" % seed_i,
		not one.steps.is_empty() and a == b and int(first["odds"]) == int(again["odds"]),
		"%d and %d steps, odds %d and %d%s" % [a.size(), b.size(), first["odds"], again["odds"], split])
	var line_one: bool = one.shown.has(WalkCases.WON_LINE)
	TestFixtures.check(res, "two weak walks under seed %d play one return line" % seed_i,
		line_one != one.shown.has(WalkCases.LOST_LINE) and line_one == two.shown.has(WalkCases.WON_LINE)
		and one.shown.has(WalkCases.LOST_LINE) == two.shown.has(WalkCases.LOST_LINE),
		"won %s and %s" % [line_one, two.shown.has(WalkCases.WON_LINE)])


#First visit: weakens every living merc into band on the posting the pick selects. A later visit, after Go Back,
#reads back the state of that posting.
static func _on_pick(driver: WalkDriver, band: Vector2i, state: Dictionary) -> void:
	if int(state["entry"]) >= 0:
		var id: int = int(state["entry"])
		var entry: BoardEntry = GameState.board.entry(id)
		state["back"] = {"status": entry.status if entry != null else "", "runs": OnboardingFx.runs_sent(),
			"active": GameState.active_contracts.has(id)}
		return
	var view: ContractView = GameState.contract_view(GameState.guide_first_id)
	if view == null:
		return
	state["entry"] = view.entry_id
	for merc: MercenaryData in GameState.mercs:
		if merc != null and not merc.is_dead:
			state["weak"][merc.merc_uid] = await _weaken(driver, view, merc, band)
	for uid: int in state["weak"]:
		state["weak"][uid]["odds"] = _lead_odds(view, uid)
	DispatchPricing.drop()


#Scales the stats of merc by the factor that puts its lead odds on view inside band, found by halving; a stat may
#reach 0. One stat point can carry the odds from over band to under it, so a merc that prices over band at full
#strength and misses band goes back to the lowest factor over band and sheds what lifts the threshold of a check
#one at a time. Still out of band, it drops all of it at full strength, takes a tradition and is searched again.
#Returns the factor and the odds of the last try.
static func _weaken(driver: WalkDriver, view: ContractView, merc: MercenaryData, band: Vector2i) -> Dictionary:
	var drawn: Dictionary = merc.stats.duplicate()
	var full: int = _lead_odds(view, merc.merc_uid)
	var found: Dictionary = await _search(driver, view, merc, band, drawn)
	if full < band.y or _inside(int(found["odds"]), band):
		return found
	_scale(merc, drawn, float(found["over"]))
	var shed: int = await _shed(driver, view, merc, band)
	if _inside(shed, band):
		return {"factor": found["over"], "odds": shed}
	merc.circumstance_flags.clear()
	merc.knowledges.clear()
	merc.tools.clear()
	_scale(merc, drawn, 1.0)
	_pick_tradition(view, merc, band)
	return await _search(driver, view, merc, band, drawn)


#Takes off each flagged circumstance, knowledge and tool of merc in turn and keeps it off while the lead odds stay at
#or over band.x, then picks a tradition; returns at the first odds inside band, else the odds of the last kept state.
static func _shed(driver: WalkDriver, view: ContractView, merc: MercenaryData, band: Vector2i) -> int:
	var odds: int = _lead_odds(view, merc.merc_uid)
	for flag: Variant in merc.circumstance_flags.keys():
		await _pace(driver)
		var value: Variant = merc.circumstance_flags[flag]
		merc.circumstance_flags.erase(flag)
		var tried: int = _lead_odds(view, merc.merc_uid)
		if _inside(tried, band):
			return tried
		if tried < band.x:
			merc.circumstance_flags[flag] = value
		else:
			odds = tried
	for items: Array[UtilityTraitData] in [merc.knowledges, merc.tools]:
		for item: UtilityTraitData in items.duplicate():
			await _pace(driver)
			var at: int = items.find(item)
			items.remove_at(at)
			var tried: int = _lead_odds(view, merc.merc_uid)
			if _inside(tried, band):
				return tried
			if tried < band.x:
				items.insert(at, item)
			else:
				odds = tried
	var picked: int = _pick_tradition(view, merc, band)
	return picked if _inside(picked, band) else odds


#Gives merc the first tradition that puts its lead odds inside band, else the one that prices lowest; returns its odds.
static func _pick_tradition(view: ContractView, merc: MercenaryData, band: Vector2i) -> int:
	var least: int = _lead_odds(view, merc.merc_uid)
	var kept: TraditionData = merc.tradition
	for tradition: TraditionData in DataManager.traditions.values():
		merc.tradition = tradition
		var odds: int = _lead_odds(view, merc.merc_uid)
		if _inside(odds, band):
			return odds
		if odds < least:
			least = odds
			kept = tradition
	merc.tradition = kept
	return least


static func _inside(odds: int, band: Vector2i) -> bool:
	return odds >= band.x and odds < band.y


#Halves the factor on drawn until the lead odds of merc fall inside band. Returns the factor and odds of the last try
#and over, the lowest factor tried that still priced over band.
static func _search(driver: WalkDriver, view: ContractView, merc: MercenaryData, band: Vector2i,
		drawn: Dictionary) -> Dictionary:
	var found: Dictionary = {"factor": 1.0, "odds": _lead_odds(view, merc.merc_uid), "over": 1.0}
	var lo: float = 0.0
	var hi: float = 1.0
	for _i: int in SEARCH_STEPS:
		if _inside(int(found["odds"]), band):
			break
		await _pace(driver)
		var factor: float = (lo + hi) * 0.5
		_scale(merc, drawn, factor)
		var odds: int = _lead_odds(view, merc.merc_uid)
		if odds >= band.y:
			hi = factor
		else:
			lo = factor
		found = {"factor": factor, "odds": odds, "over": hi}
	_scale(merc, drawn, float(found["factor"]))
	return found


#Waits a frame once the pricing since the last one has taken PRICE_MS, so the weakening keeps each frame short.
static func _pace(driver: WalkDriver) -> void:
	if Time.get_ticks_msec() - _priced_from < PRICE_MS:
		return
	await driver.frame()
	_priced_from = Time.get_ticks_msec()


static func _scale(merc: MercenaryData, drawn: Dictionary, factor: float) -> void:
	for key: Variant in drawn:
		var value: Variant = drawn[key]
		if KEEP_STATS.has(str(key)):
			merc.stats[key] = value
		elif value is int and int(value) > 0:
			merc.stats[key] = roundi(float(value) * factor)
		elif value is float and float(value) > 0.0:
			merc.stats[key] = float(value) * factor
		else:
			merc.stats[key] = value


#The odds of uid alone in the lead on view, priced as the dispatch window prices it when it opens.
static func _lead_odds(view: ContractView, uid: int) -> int:
	DispatchPricing.drop()
	return DispatchPricing.lead_odds(DispatchPricing.prepared_model(view), uid)
