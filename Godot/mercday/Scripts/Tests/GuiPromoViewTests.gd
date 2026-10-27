class_name GuiPromoViewTests

#The Promotions screens over PromotionsManager: View Contracts, a guild promo posting from its picks,
#the picks reset once My Promotions or View Applicants fully closes, and the builder holding time.


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	await host.get_tree().process_frame
	await _case_view_contracts(res)
	await _case_promo_contracts(res)
	await _case_reopen_promotions(res, host)
	await _case_reopen_applicants(res, host)
	await _case_builder_time_hold(res, host)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	SubscriptionManager.max_out()
	CampaignClock.reset()
	return TestFixtures.summarize(res, "GUI PROMO VIEW")


const ROUND_SEED := 9
const PROMOTIONS_VIEWER := "res://Scenes/GUI/Promotions/PromotionsViewer.tscn"


#The New Campaign builder holds campaign time while it is open: paused on open, the prior speed back on close and on free.
static func _case_builder_time_hold(res: Dictionary, host: Node) -> void:
	GuiFixtures.fresh_promo(GuiPromoTests.launch_ent())
	var viewer: PromotionsViewer = (load(PROMOTIONS_VIEWER) as PackedScene).instantiate() as PromotionsViewer
	host.add_child(viewer)
	await host.get_tree().process_frame
	var ticking: bool = TestFixtures.hold_clock()
	TestFixtures.check_time_held(res, "the closed campaign builder holds no time", false)
	viewer.open_tab(PromotionsViewer.JOB_KEY)
	viewer.press_new()
	var builder: CampaignBuilder = viewer.builder()
	TestFixtures.check(res, "the open campaign builder pauses time",
		builder.is_open() and GameState.is_time_held() and GameState.clock.speed == ClockRunner.Speed.PAUSE,
		"open %s held %s speed %d" % [builder.is_open(), GameState.is_time_held(), GameState.clock.speed])
	builder.close()
	TestFixtures.check_time_held(res, "closing the campaign builder brings back the old speed", false, not builder.is_open())
	viewer.press_new()
	var reopened: bool = GameState.is_time_held()
	viewer.queue_free()
	await host.get_tree().process_frame
	TestFixtures.check(res, "freeing the viewer with the builder open brings back the old speed",
		reopened and not GameState.is_time_held() and GameState.clock.speed == ClockRunner.Speed.PLAY,
		"reopened %s held %s speed %d" % [reopened, GameState.is_time_held(), GameState.clock.speed])
	GuiFrameStack.clear()
	TestFixtures.release_clock(ticking)


#Whole days through GameState.process_until so the 8:00 contract round runs, then the day tick pass_days sends.
static func _round_days(count: int) -> void:
	for _i: int in count:
		var next: int = GameState.day() + 1
		await GameState.process_until(next * TrynnCalendar.MINUTES_PER_DAY + 8 * TrynnCalendar.MINUTES_PER_HOUR)
		GameState.day_changed.emit(next)


#The flyers hit chance is 2% a round, so the roll is forced to the cap for the posting rows.
static func _force_posting_rolls() -> void:
	GameState.seed_round(ROUND_SEED)
	GenTune.set_value("PROMO_CHANCE_SCALE", 50.0)


#The My Promotions window the way the HUD opens it, on the Job Postings tab.
static func _open_promotions(host: Node, hud: GameHUD) -> PromotionsViewer:
	var promo: PromotionsViewer = hud.open_viewer(&"promotions") as PromotionsViewer
	await host.get_tree().process_frame
	if promo != null:
		promo.open_tab(PromotionsViewer.JOB_KEY)
	await host.get_tree().process_frame
	return promo


#The four picks of the My Promotions toolbar, as the viewer and its toolbar both hold them.
static func _promo_picks(promo: PromotionsViewer) -> Dictionary:
	var bar: AdsToolbar = promo.toolbar()
	return {"concluded": promo.show_concluded, "infinite": promo.show_infinite, "key": promo.sort_key,
		"ascending": promo.ascending, "bar_concluded": bar.show_concluded(),
		"bar_infinite": bar.show_infinite(), "bar_key": bar.sort_key(), "bar_ascending": bar.ascending(),
		"sort_index": bar.sort_button.selected, "dir_descending": bar.dir_toggle.descending}


#The picks reset once the My Promotions window is fully closed.
static func _case_reopen_promotions(res: Dictionary, host: Node) -> void:
	GuiFixtures.fresh_promotions(true)
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await host.get_tree().process_frame
	var promo: PromotionsViewer = await _open_promotions(host, hud)
	TestFixtures.check(res, "the HUD opens My Promotions with the job ads of the board",
		promo != null and promo.card_count() > 1, "cards %d" % (promo.card_count() if promo != null else -1))
	if promo == null:
		await GuiFixtures.close(host, hud)
		GuiFixtures.fresh_promo()
		return
	var first: Dictionary = _promo_picks(promo)
	var first_ids: Array[int] = GuiFixtures.shown_ids(promo)
	var first_rows: int = promo.card_count()
	promo.toolbar().press_row(true)
	promo.toolbar().press_row(false)
	promo.pick_sort(&"cost")
	promo.toggle_direction()
	await host.get_tree().process_frame
	var moved: Dictionary = _promo_picks(promo)
	var moved_ids: Array[int] = GuiFixtures.shown_ids(promo)
	var all_moved: bool = true
	for key: String in first.keys():
		if moved[key] == first[key]:
			all_moved = false
	TestFixtures.check(res, "the My Promotions picks under test moved",
		all_moved and moved_ids != first_ids, "picks %s ids %s of %s" % [str(moved), str(moved_ids),
		str(first_ids)])
	hud.popup().close()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	TestFixtures.check(res, "closing My Promotions frees its content", not is_instance_valid(promo),
		"valid %s" % is_instance_valid(promo))
	var again: PromotionsViewer = await _open_promotions(host, hud)
	var picks: Dictionary = {} if again == null else _promo_picks(again)
	TestFixtures.check(res, "a fully closed My Promotions opens again with its filter and sort reset",
		again != null and picks == first and not bool(first["concluded"]) and bool(first["infinite"])
		and first["key"] == PromotionsManager.CAMPAIGN_SORT_DEFAULT,
		"picks %s" % str(picks))
	TestFixtures.check(res, "a fully closed My Promotions opens again with its first list",
		again != null and again.card_count() == first_rows and GuiFixtures.shown_ids(again) == first_ids,
		"cards %d of %d" % [again.card_count() if again != null else -1, first_rows])
	await GuiFixtures.close(host, hud)
	GuiFixtures.fresh_promo()


#The picks reset once View Applicants is fully closed; the lead card outranks the last on level.
static func _case_reopen_applicants(res: Dictionary, host: Node) -> void:
	GuiFixtures.fresh_promotions(true)
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await host.get_tree().process_frame
	var promo: PromotionsViewer = await _open_promotions(host, hud)
	if promo == null:
		TestFixtures.check(res, "the HUD opens My Promotions for the View Applicants case", false, "null")
		await GuiFixtures.close(host, hud)
		GuiFixtures.fresh_promo()
		return
	promo.toolbar().press_row(true)
	promo.pick_sort(&"cost")
	promo.toggle_direction()
	await host.get_tree().process_frame
	var held: Dictionary = _promo_picks(promo)
	var hiring: HiringTab = await _open_applicants(host, promo)
	TestFixtures.check(res, "View Applicants opens its nested window over My Promotions",
		hiring != null and hiring.card_ids().size() > 1,
		"cards %d" % (hiring.card_ids().size() if hiring != null else -1))
	if hiring == null:
		await GuiFixtures.close(host, hud)
		GuiFixtures.fresh_promo()
		return
	var first_key: StringName = hiring.sort_key()
	var first_descending: bool = hiring.descending()
	var first_ids: Array[int] = hiring.card_ids()
	PromotionsManager.applicant_of(first_ids[0]).level = PromotionsManager.applicant_of(first_ids[-1]).level + 1
	hiring.sort_dropdown().select(&"level", true)
	hiring.sort_toggle().toggle()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the View Applicants picks under test moved",
		hiring.sort_key() != first_key and hiring.descending() != first_descending
		and hiring.sort_dropdown().selected != first_key and hiring.card_ids() != first_ids,
		"key %s descending %s ids %s of %s" % [hiring.sort_key(), hiring.descending(),
		str(hiring.card_ids()), str(first_ids)])
	var window: ViewerPopup = promo.popup()
	window.close()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	TestFixtures.check(res, "closing View Applicants frees its page while My Promotions stays open",
		not is_instance_valid(hiring) and promo.popup() == null and hud.popup().current() == promo,
		"page valid %s current %s" % [is_instance_valid(hiring), str(hud.popup().current())])
	var again: HiringTab = await _open_applicants(host, promo)
	TestFixtures.check(res, "a fully closed View Applicants opens again with its sort reset",
		again != null and again.sort_key() == first_key and again.descending() == first_descending
		and first_key == &"fit" and first_descending and again.sort_dropdown().selected == first_key
		and again.sort_toggle().descending and again.card_ids() == first_ids,
		"key %s descending %s ids %s of %s" % [again.sort_key() if again != null else &"",
		again != null and again.descending(), str(again.card_ids() if again != null else []), str(first_ids)])
	TestFixtures.check(res, "the My Promotions picks hold while View Applicants closes and opens again",
		_promo_picks(promo) == held, "picks %s of %s" % [str(_promo_picks(promo)), str(held)])
	await GuiFixtures.close(host, hud)
	GuiFixtures.fresh_promo()


#Presses View Applicants on the board's two applicant ad and hands back the Hiring page it opens.
static func _open_applicants(host: Node, promo: PromotionsViewer) -> HiringTab:
	promo.press_view(GuiClickJBTests.VIA_ID)
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var window: ViewerPopup = promo.popup()
	var finance: FinanceViewer = null if window == null else window.current() as FinanceViewer
	if finance == null:
		return null
	await host.get_tree().process_frame
	return finance.page(FinanceViewer.HIRING_KEY) as HiringTab


#The View Contracts button of a guild promo card and the first posting it opens on.
static func _case_view_contracts(res: Dictionary) -> void:
	var ent: Dictionary = GuiPromoTests.launch_ent()
	ent.merge({"gpContractType": true}, true)
	GuiFixtures.fresh_promo(ent)
	GameState.bank_notes = 5000
	var promo: CampaignData = TestFixtures.launch_campaign({"type": &"flyers",
		"mode": CampaignData.MODE_PROMO, "days": 30, "ctypes": [1], "locs": [0]})
	_force_posting_rolls()
	await _round_days(PromotionsManager.ARRIVAL_DAYS)
	GenTune.reset()
	var id: int = promo.id if promo != null else -1
	var posted: Array[ContractView] = GameState.campaign_contracts(id)
	var off: int = 0
	for view: ContractView in posted:
		off += 0 if view.campaign_id == id and (view.type == ContractLibrary.contract_type_names()[1] \
			or view.location == CampaignTypeDefs.location_name(0)) else 1
	TestFixtures.check(res, "the promo's results are on the board under its id, each meeting a pick",
		id > 0 and posted.size() >= 1 and posted.size() <= PromotionsManager.results_of(promo) and off == 0,
		"%d posted, %d off" % [posted.size(), off])
	var seen: Array[int] = []
	var watcher: Callable = func(seen_id: int) -> void:
		seen.append(seen_id)
	GameState.open_contracts_requested.connect(watcher)
	PromotionsManager.view_contracts(id)
	GameState.open_contracts_requested.disconnect(watcher)
	TestFixtures.check(res, "View Contracts opens the board filtered to that campaign",
		seen == [id] and GameState.contract_filter.size() == 1
		and int(GameState.contract_filter.get("campaign", 0)) == id,
		"%s" % [GameState.contract_filter])
	var taken: Dictionary = GameState.take_contract_filter()
	TestFixtures.check(res, "the board takes the contract filter once and leaves nothing behind",
		int(taken.get("campaign", 0)) == id and GameState.contract_filter.is_empty(),
		"%s then %s" % [taken, GameState.contract_filter])


#A guild promo posts one contract from its picks every three days and stops on its last day.
static func _case_promo_contracts(res: Dictionary) -> void:
	var ent: Dictionary = GuiPromoTests.launch_ent()
	ent.merge({"gpMinDifficulty": true, "gpMaxDifficulty": true, "gpContractType": true}, true)
	GuiFixtures.fresh_promo(ent)
	var today: int = GameState.day()
	GameState.bank_notes = 5000
	var known: Array[String] = ContractLibrary.contract_type_names()
	var promo: CampaignData = GuiPromoTests._campaign(&"flyers", CampaignData.MODE_PROMO, 7)
	var kinds: Array[String] = [known[1], known[4]]
	var places: Array[int] = [0, 2]
	promo.contract_types = kinds
	promo.locations = places
	promo.difficulty_lo = 1.5
	promo.difficulty_hi = 3.0
	var verdict: String = GuiPromoTests._reason(PromotionsManager.can_launch(promo))
	TestFixtures.check(res, "a launched guild promo is due its first contract in three days",
		PromotionsManager.launch(promo) and promo.next_arrival_day == today + PromotionsManager.ARRIVAL_DAYS
		and PromotionsManager.results_of(promo) == 0 and GameState.campaign_contracts(promo.id).is_empty(),
		"%s, due %d" % [verdict, promo.next_arrival_day])
	_force_posting_rolls()
	await _round_days(2)
	var early: int = PromotionsManager.results_of(promo)
	TestFixtures.check(res, "the first two days post no more than they credit",
		GameState.campaign_contracts(promo.id).size() <= early,
		"%d posted, %d results" % [GameState.campaign_contracts(promo.id).size(), early])
	await _round_days(1)
	var posted: Array[ContractView] = GameState.campaign_contracts(promo.id)
	var first: ContractView = null
	if not posted.is_empty():
		first = posted[0]
	TestFixtures.check(res, "by the third day a contract is tagged with the campaign and counted",
		first != null and first.campaign_id == promo.id and PromotionsManager.results_of(promo) >= posted.size(),
		"%d posted, %d results" % [posted.size(), PromotionsManager.results_of(promo)])
	var types: Array[String] = [known[1], known[4]]
	var towns: Array[String] = [CampaignTypeDefs.location_name(0), CampaignTypeDefs.location_name(2)]
	var drawn: Array[String] = []
	for view: ContractView in posted:
		if not types.has(view.type) and not towns.has(view.location) \
				and (view.difficulty < 1.5 or view.difficulty > 3.0):
			drawn.append("%s in %s at %.1f" % [view.type, view.location, view.difficulty])
	TestFixtures.check(res, "the posting meets a picked type, a picked place or the difficulty band",
		first != null and drawn.is_empty(), "%d posted, off %s" % [posted.size(), drawn])
	var at_three: int = PromotionsManager.results_of(promo)
	await _round_days(4)
	var at_end: int = PromotionsManager.results_of(promo)
	TestFixtures.check(res, "the days to its last keep counting, never dropping a result",
		at_end >= at_three and at_three >= 1, "%d then %d results" % [at_three, at_end])
	await _round_days(5)
	GenTune.reset()
	TestFixtures.check(res, "a seven day promo posts nothing after its last day",
		PromotionsManager.results_of(promo) == at_end
		and promo.next_arrival_day == -1 and GameState.day() == today + 12 and promo.is_concluded(GameState.day()),
		"%d then %d results, due %d" % [at_end, PromotionsManager.results_of(promo), promo.next_arrival_day])
	GameState.bank_notes = 5000
	var odd: CampaignData = GuiPromoTests._campaign(&"flyers", CampaignData.MODE_PROMO, 7)
	var odd_types: Array[String] = [known[1], "TEST Gone"]
	odd.contract_types = odd_types
	var launched: bool = PromotionsManager.launch(odd)
	var odd_entry: Dictionary = {}
	for entry: Dictionary in PromotionsManager.contract_campaigns():
		if int(entry["id"]) == odd.id:
			odd_entry = entry
	var only_known: Array[String] = [known[1]]
	TestFixtures.check(res, "a campaign holding an unknown type name posts only known types",
		launched and not odd_entry.is_empty() and odd_entry["types"] == only_known,
		"%s, %s" % [launched, odd_entry])
