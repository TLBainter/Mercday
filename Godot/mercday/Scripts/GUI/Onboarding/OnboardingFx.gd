class_name OnboardingFx extends RefCounted

#The fx, kind handlers and click checks of the new-game walkthrough script. Holds no state: every handler reads and
#writes the flow it is bound to. A handler that waits awaits one process frame at a time and gives up, returning ok,
#once the runner stops or the flow is freed.

const FX_NAMES: Array[StringName] = [&"intro", &"mapIn", &"tour", &"place", &"uxIn", &"quickLoan", &"startBuild",
	&"waitOffer", &"waitBuilt", &"waitReturn", &"settlePostings", &"odds", &"recap", &"team", &"firstSent", &"bothSent",
	&"undoContract", &"outcome", &"dismiss", &"free"]
const KIND_NAMES: Array[StringName] = [&"pick", &"paint"]
#The fx steps that keep the clock held while they wait.
const HELD_FX: Array[StringName] = [&"mapIn", &"tour", &"pick", &"dismiss"]
const TOUR: Array[int] = [1, 2, 4, 7, 8, 6, 5, 9, 11, 10]
#Cyfrolaef is never buildable; its own slow sweep line shows it, with no caption count.
const TOUR_SKIPPED: Dictionary = {3: "never buildable"}
const INTRO_COLOR: Color = Color("#0a0f1c")
const MAP_IN_S: float = 1.2
const LOGO_OUT_S: float = 0.4
const LIVE_WAIT_S: float = 3.0
const LOAN_ROW: StringName = &"ob_43a"
const CHROME_FADE_S: float = 0.8
const DISMISS_S: float = 0.9
const ODDS_GOOD: int = 50
const ODDS_MID: int = 25
const SKIP_HIRES: int = 2
const SITE_MARGIN: float = 64.0
const SPEED_OF: Dictionary = {
	&"speed_slow": ClockRunner.Speed.SLOW, &"speed_pause": ClockRunner.Speed.PAUSE,
	&"speed_play": ClockRunner.Speed.PLAY, &"speed_fast": ClockRunner.Speed.FAST,
	&"speed_faster": ClockRunner.Speed.VERY_FAST,
}
const OPEN_OF: Dictionary = {
	&"finance": &"FinanceViewer", &"contracts": &"ContractViewer",
	&"loans_tab": &"LoansTab", &"request_loan": &"LoanRequestWindow", &"review_offer": &"LoanOfferDialog",
	&"hiring_tab": &"HiringTab", &"bell": &"NotificationPanel", &"notif_result": &"ContractResults",
}
const CLOSED_OF: Dictionary = {&"close_finance": &"FinanceViewer", &"close_contracts": &"ContractViewer"}

const TOUR_STEP_S: float = 2.5
const CHAPTERS: Array[StringName] = [&"ch_intro", &"ch_name", &"ch_tour", &"ch_pick", &"ch_loan", &"ch_build", &"ch_hire",
	&"ch_contract", &"ch_return", &"ch_end"]


static func register(flow: OnboardingFlow, runner: DialogueRunner) -> void:
	for fx_name: StringName in FX_NAMES + KIND_NAMES:
		runner.register_fx(fx_name, Callable(OnboardingFx, "fx_" + String(fx_name)).bind(flow), HELD_FX.has(fx_name))
	runner.register_fx_target(&"paint", func(_node: EventNode) -> Array[Control]: return [flow.painter] as Array[Control])
	runner.register_fx_target(&"pick", pick_targets.bind(flow))
	for target: StringName in SPEED_OF:
		runner.register_until(target, _speed_is.bind(SPEED_OF[target]))
	for target: StringName in OPEN_OF:
		runner.register_until(target, _shown.bind(flow, OPEN_OF[target]))
	for target: StringName in CLOSED_OF:
		runner.register_until(target, _gone.bind(flow, CLOSED_OF[target]))
	runner.register_until(&"pending_tab", _pending_shown.bind(flow))
	runner.register_until(&"send_loan", func(_node: EventNode) -> bool:
		return not FinanceManager.requests.is_empty() or _loan_moved())
	runner.register_until(&"accept_offer", func(_node: EventNode) -> bool: return not FinanceManager.loans.is_empty())
	runner.register_until(&"hire_confirm", func(node: EventNode) -> bool:
		return GameState.mercs.size() >= (1 if node.id == &"ob_55a5" else SKIP_HIRES))
	runner.register_until(&"menu_open", _menu_is.bind(flow, true))
	runner.register_until(&"menu_close", _menu_is.bind(flow, false))
	runner.register_until(&"pick_contract2", _open_pick.bind(flow))
	runner.register_until(&"contract_accept", _shown.bind(flow, &"DispatchWindow"))
	runner.register_until(&"assign_merc", func(_node: EventNode) -> bool:
		var window: DispatchWindow = flow.dispatch_window()
		return window != null and window.filled_count() >= 1)
	runner.register_until(&"dispatch_btn", func(_node: EventNode) -> bool:
		var window: DispatchWindow = flow.dispatch_window()
		return window != null and window.recap_odds() >= 0)
	runner.register_until(&"dispatch_go", func(_node: EventNode) -> bool:
		var window: DispatchWindow = flow.dispatch_window()
		return window != null and window.sent())
	runner.register_until(&"dispatch_ok", _receipt_gone.bind(flow))
	for label: StringName in CHAPTERS:
		runner.register_done(label, _chapter_done.bind(flow, label))


#The goal of a chapter held in game state; a resumed save skips each chapter whose goal already holds.
static func _chapter_done(flow: OnboardingFlow, label: StringName) -> bool:
	match label:
		&"ch_tour":
			return flow.nation >= 0
		&"ch_pick":
			return flow.nation >= 0 and flow.site_id != ""
		&"ch_loan":
			return not FinanceManager.loans.is_empty()
		&"ch_build":
			return GuildBuild.level(GuildBuild.PART_MAIN) >= 1
		&"ch_hire":
			return GameState.mercs.size() >= SKIP_HIRES
		&"ch_contract":
			return not GameState.active_contracts.is_empty() or not GameState.results.is_empty()
	return false


static func fx_intro(_node: EventNode, flow: OnboardingFlow) -> StringName:
	flow.cover(INTRO_COLOR)
	if flow.view != null:
		flow.view.set_locked(true)
		flow.view.set_labels_shown(true)
	Onboarding.set_flag(&"map_locked", true)
	return &"ok"


#The continent reveal, in order: the logo fades out; the map goes live under the cover, held but shown, with the camera
#settled on the whole continent; weather and ambience start; one frame draws under the cover; the cover fades out. The
#next line shows only once the map is fully in view.
static func fx_mapIn(_node: EventNode, flow: OnboardingFlow) -> StringName:
	var fade: Tween = flow.hide_logo(LOGO_OUT_S)
	if fade != null:
		await fade.finished
	if flow.hints != null:
		flow.hints.clear()
	var view: MapView = flow.view
	if view != null:
		Onboarding.set_flag(&"map_live", true)
		view.set_locked(true, false)
		view.live_paused = true
		flow.frame(Rect2(MapConst.PLAY_RECT), false)
		var cam: MapCamera = view.camera()
		if cam != null:
			await _hold_for(flow, cam.is_settled, LIVE_WAIT_S)
		if not _live(flow):
			return &"ok"
		view.set_quiet(false)
		if not await _hold_for(flow, view.scene_live, LIVE_WAIT_S):
			push_warning("OnboardingFx: the map scene is not live after %.1f s" % LIVE_WAIT_S)
		if not _live(flow):
			return &"ok"
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	await tree.process_frame
	await tree.process_frame
	flow.uncover(MAP_IN_S)
	await _hold(flow, func() -> bool: return not flow.is_covered())
	return &"ok"


#The tour: each nation of TOUR in turn is framed and counted in the caption for one stop; no card opens.
static func fx_tour(_node: EventNode, flow: OnboardingFlow) -> StringName:
	for i: int in TOUR.size():
		var id: int = TOUR[i]
		flow.frame(MapNations.rect_of(id), false)
		if flow.caption != null:
			flow.caption.visible = true
			flow.caption.set_nation(id, i + 1, TOUR.size())
		if not await _wait_s(flow, flow.tour_step_s):
			return &"ok"
		flow.last_stop = id
	if flow.caption != null:
		flow.caption.visible = false
	return &"ok"


static func fx_pick(node: EventNode, flow: OnboardingFlow) -> StringName:
	var line: EventLine = EventBook.parse_line(EventBook.text(node.id), {})
	if line.pick == &"site":
		return await _pick_site(flow)
	return await _pick_nation(flow)


#The controls a pick waits on: the map and the open nation card while the map takes a nation pick, else the guild
#flags with their site chips.
static func pick_targets(_node: EventNode, flow: OnboardingFlow) -> Array[Control]:
	var out: Array[Control] = []
	if not _live(flow):
		return out
	if flow.view == null or not flow.view.nation_pick:
		var hud: GuildHud = flow.guild_hud()
		if hud != null:
			for flag: BuildSiteFlag in hud.flags():
				out.append(flag)
				out.append(flag.get_node(flag.label_path) as Control)
		return out
	out.append(flow.view)
	if flow.popup != null and flow.popup.is_open():
		out.append(flow.popup)
	return out


#The nation pick: only nation titles show, the camera roams the whole continent and the card cycles; Confirm on the
#card ends it. Once the pick waits a frame the hint strip asks for a drag, then for a wheel notch; any end clears it.
static func _pick_nation(flow: OnboardingFlow) -> StringName:
	flow.nation = -1
	var hud: GuildHud = flow.guild_hud()
	if hud != null:
		hud.clear_sites()
	Onboarding.set_flag(&"map_locked", false)
	Onboarding.set_flag(&"hide_labels", false)
	var view: MapView = flow.view
	if view != null:
		_nation_labels(view, true)
		view.set_locked(false)
		if view.camera() != null:
			view.camera().set_bounds(Rect2i())
		view.nation_pick = true
	if flow.popup != null:
		flow.popup.set_cycling(true)
	await (Engine.get_main_loop() as SceneTree).process_frame
	if _live(flow) and flow.nation < 0 and flow.hints != null:
		flow.hints.show_hint(MapHints.DRAG, MapHints.ZOOM)
	var done: bool = await _hold(flow, func() -> bool: return flow.nation >= 0)
	_clear_hints(flow)
	if flow.popup != null:
		flow.popup.set_cycling(false)
	if view != null:
		view.nation_pick = false
		_nation_labels(view, false)
	if done and flow.nation >= 0:
		flow.runner.set_var(&"nation", MapNations.name_of(flow.nation))
	return &"ok"


static func _nation_labels(view: MapView, on: bool) -> void:
	view.set_labels_shown(true)
	if view.labels() != null:
		view.labels().nations_only = on


#The control a click row lights: the first shown control of its first find id that shows any, else null.
static func lit_control(find: Array[StringName]) -> Control:
	for id: StringName in find:
		var lit: Control = EventTargets.find(id)
		if lit != null:
			return lit
	return null


static func _clear_hints(flow: OnboardingFlow) -> void:
	if is_instance_valid(flow) and is_instance_valid(flow.hints):
		flow.hints.clear()


static func _pick_site(flow: OnboardingFlow) -> StringName:
	_clear_hints(flow)
	flow.site_id = ""
	if not await _hold(flow, func() -> bool: return flow.site_id != ""):
		return &"ok"
	if flow.site_id != "":
		var site: Dictionary = GuildSites.site(flow.site_id)
		flow.runner.set_var(&"settlement_name", GuildSites.near_name(site.get("img", Vector2()), flow.nation))
	return &"ok"


#The painter opens on the blank colour of the row data. A grid other than the guild logo side would give a logo the
#guild cannot store, so it falls back to that side with a warning.
static func fx_paint(node: EventNode, flow: OnboardingFlow) -> StringName:
	if flow.painter == null:
		return &"ok"
	flow.painted = false
	flow.hide_logo(0.0)
	flow.painter.visible = true
	var data: Dictionary = EventBook.data(node.id) if node != null else {}
	var grid: int = int(data.get("grid", GuildIdentity.SIDE))
	if grid != GuildIdentity.SIDE:
		push_warning("OnboardingFx: paint grid %d is not the logo side %d; using %d" % [grid, GuildIdentity.SIDE, GuildIdentity.SIDE])
		grid = GuildIdentity.SIDE
	flow.painter.open(GuildIdentity.logo, grid, String(data.get("start", "")))
	if not await _hold(flow, func() -> bool: return flow.painted):
		return &"ok"
	flow.painter.visible = false
	flow.show_logo()
	return &"ok"


static func fx_place(_node: EventNode, flow: OnboardingFlow) -> StringName:
	if flow.nation < 0:
		return &"ok"
	var rect: Rect2 = MapNations.rect_of(flow.nation)
	var cam: MapCamera = flow.view.camera() if flow.view != null else null
	if cam != null:
		cam.set_bounds(Rect2i(rect))
	var sites: Rect2 = Rect2()
	for site: Dictionary in GuildSites.sites(flow.nation):
		var img: Vector2 = site.get("img", Vector2())
		sites = Rect2(img, Vector2.ZERO) if sites == Rect2() else sites.expand(img)
	flow.frame(sites.grow(SITE_MARGIN) if sites != Rect2() else rect, false)
	var hud: GuildHud = flow.guild_hud()
	if hud != null:
		hud.clear_sites()
		hud.start(flow.nation)
		for flag: BuildSiteFlag in hud.flags():
			if not flag.chosen.is_connected(flow.on_site_chosen):
				flag.chosen.connect(flow.on_site_chosen)
	return &"ok"


static func fx_uxIn(_node: EventNode, flow: OnboardingFlow) -> StringName:
	Onboarding.set_flag(&"hide_chrome", false)
	Onboarding.set_flag(&"map_live", false)
	if flow.view != null:
		flow.view.live_paused = false
	if flow.hud != null:
		flow.hud.set_chrome_shown(true, CHROME_FADE_S)
	return &"ok"


static func fx_quickLoan(_node: EventNode, flow: OnboardingFlow) -> StringName:
	var none: Array[int] = []
	if FinanceManager.request_loan(FinanceManager.fair_request(loan_lender(), loan_amount(), none, 0)):
		if not await _hold(flow, func() -> bool: return not FinanceManager.offers.is_empty()):
			return &"ok"
		if not FinanceManager.offers.is_empty():
			FinanceManager.accept_offer(int(FinanceManager.offers[0]["id"]))
	return &"ok"


#The loan of the walkthrough: the amount of the loan request row, else the loan_amount flag.
static func loan_amount() -> int:
	var fallback: int = int(Onboarding.flag(&"loan_amount", 500))
	return int(EventBook.data(LOAN_ROW).get("amount", fallback))


#The lender of the loan request row when the lender list holds it, else the first lender of the list.
static func loan_lender() -> String:
	var named: String = String(EventBook.data(LOAN_ROW).get("lender", ""))
	if named != "" and not FinanceManager.lender_row(named).is_empty():
		return named
	var lenders: Array = Onboarding.flag(&"lenders", []) as Array
	return String((lenders[0] as Dictionary).get("name", "")) if not lenders.is_empty() else ""


static func fx_waitOffer(_node: EventNode, flow: OnboardingFlow) -> StringName:
	await _hold(flow, _loan_moved)
	return &"ok"


static func _loan_moved() -> bool:
	return FinanceManager.has_offers() or not FinanceManager.loans.is_empty()


static func fx_startBuild(_node: EventNode, flow: OnboardingFlow) -> StringName:
	var skip: bool = flow.mode() == "skip"
	if skip:
		Onboarding.set_flag(&"hall_minutes", 0)
	var hud: GuildHud = flow.guild_hud()
	if hud != null and hud.is_placing() and hud.tool() != null:
		hud.tool().build()
	elif flow.site_id != "" and not GuildHallSetup.pick_site(flow.site_id):
		push_warning("OnboardingFx: the site %s could not be built; back to the site pick" % flow.site_id)
		return &"fail"
	if skip:
		_skip_hires()
	return &"ok"


#The skip path signs the first applicants on until the roster holds two mercs; these hires cost nothing.
static func _skip_hires() -> void:
	var wanted: int = SKIP_HIRES - GameState.mercs.size()
	var hired: int = 0
	for applicant: ApplicantData in PromotionsManager.applicants.duplicate():
		if hired >= wanted:
			break
		var merc: MercenaryData = PromotionsManager.merc_of(applicant)
		if merc == null:
			continue
		applicant.status = ApplicantData.STATUS_HIRED
		PromotionsManager.applicants.erase(applicant)
		GameState.hire(merc)
		merc.monthly_salary = maxi(1, applicant.ask)
		hired += 1
	PromotionsManager.applicants_changed.emit()
	if GameState.mercs.size() < SKIP_HIRES:
		push_warning("OnboardingFx: the skip roster holds %d of %d mercs" % [GameState.mercs.size(), SKIP_HIRES])


static func fx_waitBuilt(_node: EventNode, flow: OnboardingFlow) -> StringName:
	await _hold(flow, func() -> bool: return GuildBuild.level(GuildBuild.PART_MAIN) >= 1)
	return &"ok"


static func fx_waitReturn(_node: EventNode, flow: OnboardingFlow) -> StringName:
	await _hold(flow, func() -> bool: return not GameState.results.is_empty())
	keep_first(flow)
	return &"ok"


#Stores the first run to come back on the flow; later results never replace it.
static func keep_first(flow: OnboardingFlow) -> void:
	if flow == null or flow.first_result != null:
		return
	flow.first_result = _first_result()


static func _first_result() -> ContractResultData:
	for entry: Variant in GameState.results.values():
		var result: ContractResultData = entry as ContractResultData
		if result != null:
			return result
	return null


#The odds on the recap the player is looking at; fail when no recap shows.
static func fx_odds(_node: EventNode, flow: OnboardingFlow) -> StringName:
	var window: DispatchWindow = flow.dispatch_window()
	var value: int = window.recap_odds() if window != null else -1
	return odds_result(value)


#The odds fx result for a recap value: good, mid or low, and fail for no recap.
static func odds_result(value: int) -> StringName:
	if value < 0:
		return &"fail"
	return &"good" if value >= ODDS_GOOD else &"mid" if value >= ODDS_MID else &"low"


#Ok while the recap shows or the team is sent; fail when the recap was cancelled or the window is gone.
static func fx_recap(_node: EventNode, flow: OnboardingFlow) -> StringName:
	var window: DispatchWindow = flow.dispatch_window()
	return &"ok" if window != null and (window.recap_odds() >= 0 or window.sent()) else &"fail"


#Fail when the dispatch window is gone or holds fewer mercs than the contract needs.
static func fx_team(_node: EventNode, flow: OnboardingFlow) -> StringName:
	var window: DispatchWindow = flow.dispatch_window()
	if window == null or window.filled_count() < maxi(window.min_count(), 1):
		return &"fail"
	return &"ok"


#Settles the posting the contract chapter selects first, at good odds for a hired merc, then drafts the floor posting
#the second merc gets, for the hall and the mercs the contract chapter starts with.
static func fx_settlePostings(_node: EventNode, flow: OnboardingFlow) -> StringName:
	await GameState.settle_guide_first(ODDS_GOOD, _live.bind(flow))
	await GameState.draft_floor(_live.bind(flow))
	return &"ok"


#With the first run out, the second merc gets the drafted floor posting when nothing else is open. Without a flow
#nothing can hold the posting back.
static func fx_firstSent(_node: EventNode, flow: OnboardingFlow) -> StringName:
	if runs_sent() != 1:
		return &"fail"
	_post_floor_next(_live.bind(flow) if flow != null else Callable())
	return &"ok"


#The floor posts a frame after the receipt closes, so the close and the posting each keep a frame of their own. It is
#left out when the runs sent changed in that frame or live, when valid, turned false.
static func _post_floor_next(live: Callable) -> void:
	await GameState.get_tree().process_frame
	if runs_sent() != 1 or (live.is_valid() and not bool(live.call())):
		return
	GameState.post_floor()
	if not GameState.solo_open():
		push_warning("OnboardingFx: no open posting one merc can take on foot after the floor")


static func fx_bothSent(_node: EventNode, _flow: OnboardingFlow) -> StringName:
	return &"ok" if runs_sent() == 2 else &"fail"


#Runs sent out so far, counting the ones already back with a result.
static func runs_sent() -> int:
	return GameState.active_contracts.size() + GameState.results.size()


static func fx_undoContract(_node: EventNode, flow: OnboardingFlow) -> StringName:
	var window: DispatchWindow = flow.dispatch_window()
	if window != null:
		window.back_out()
	return &"ok"


#The first run to come back decides the lines: ok on success, fail on a failure.
static func fx_outcome(_node: EventNode, flow: OnboardingFlow) -> StringName:
	var result: ContractResultData = flow.first_result if flow != null else null
	if result == null:
		result = _first_result()
	return &"fail" if result != null and result.failed else &"ok"


static func fx_dismiss(_node: EventNode, flow: OnboardingFlow) -> StringName:
	Mercdave.close()
	var layer: MercdaveLayer = MercdaveLayer.live()
	if layer != null and layer.card != null:
		layer.card.visible = false
	await _wait_s(flow, DISMISS_S)
	if is_instance_valid(layer):
		layer.refresh()
	return &"ok"


static func fx_free(_node: EventNode, flow: OnboardingFlow) -> StringName:
	flow.release_flags()
	return &"ok"


static func _speed_is(_node: EventNode, level: int) -> bool:
	return GameState.clock != null and GameState.clock.speed == level


static func _shown(_node: EventNode, flow: OnboardingFlow, type_name: StringName) -> bool:
	for found: Node in _base(flow).find_children("*", type_name, true, false):
		if found is CanvasItem and (found as CanvasItem).is_visible_in_tree():
			return true
	return false


static func _gone(_node: EventNode, flow: OnboardingFlow, type_name: StringName) -> bool:
	return _base(flow).find_children("*", type_name, true, false).is_empty()


static func _pending_shown(_node: EventNode, flow: OnboardingFlow) -> bool:
	for found: Node in _base(flow).find_children("*", "LoansTab", true, false):
		var tab: LoansTab = found as LoansTab
		if tab.is_visible_in_tree() and tab.view() == LoanRows.VIEW_PENDING:
			return true
	return false


static func _base(flow: OnboardingFlow) -> Node:
	return flow.hud if flow.hud != null else flow.get_tree().root


#True when the contracts window shows an open posting selected.
static func _open_pick(_node: EventNode, flow: OnboardingFlow) -> bool:
	for found: Node in _base(flow).find_children("*", "ContractViewer", true, false):
		var viewer: ContractViewer = found as ContractViewer
		var view: ContractView = viewer.selected() if viewer.is_visible_in_tree() else null
		if view != null and view.status == GuiTypes.ContractStatus.AVAILABLE:
			return true
	return false


static func _receipt_gone(_node: EventNode, flow: OnboardingFlow) -> bool:
	var window: DispatchWindow = flow.dispatch_window()
	return window == null or not window.confirm().visible


#The main menu state a menu row ends on, never the press: true once the menu shows open when open is wanted.
static func _menu_is(_node: EventNode, flow: OnboardingFlow, open: bool) -> bool:
	var toggle: MainMenuToggle = flow.hud.main_menu() if flow.hud != null else null
	var shown: bool = toggle.is_menu_visible() if toggle != null else flow.view != null and flow.view.is_menu_open()
	return shown == open


#True once done holds within seconds; false when time runs out or the flow stops first.
static func _hold_for(flow: OnboardingFlow, done: Callable, seconds: float) -> bool:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while _live(flow):
		if bool(done.call()):
			return true
		if Time.get_ticks_msec() >= until:
			return false
		await (Engine.get_main_loop() as SceneTree).process_frame
	return false


#True once done holds; false when the flow is freed or its runner stops first.
static func _hold(flow: OnboardingFlow, done: Callable) -> bool:
	while _live(flow):
		if bool(done.call()):
			return true
		await (Engine.get_main_loop() as SceneTree).process_frame
	return false


static func _wait_s(flow: OnboardingFlow, seconds: float) -> bool:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while _live(flow):
		if Time.get_ticks_msec() >= until:
			return true
		await (Engine.get_main_loop() as SceneTree).process_frame
	return false


static func _live(flow: Variant) -> bool:
	return is_instance_valid(flow) and (flow as OnboardingFlow).alive()
