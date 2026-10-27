class_name SoundRejectTests

#The reject wiring on refused presses: dispatch, hiring, checkout, loans, trades, campaigns and plan
#switches. Run with the sound-reject-tests harness flag.

const CHECKOUT_SCENE: String = "res://Scenes/GUI/Bazaar/CheckoutDialog.tscn"
#The roster the refusal case hires up to: a sixth merc to press over a full five-slot team.
const REFUSAL_ROSTER: int = 6


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var heard := SoundTests.PlayLog.new()
	AudioManager.played.connect(heard.record)
	SoundTests._fresh()
	await SoundTests._drain(host, heard)
	await _case_dispatch_refusals(res, host, heard)
	await _case_hire_reject(res, host, heard)
	await _case_checkout_reject(res, host, heard)
	await _case_hire_confirm_reject(res, host, heard)
	await _case_payoff_reject(res, host, heard)
	await _case_launch_reject(res, host, heard)
	await _case_plan_switch_reject(res, host, heard)
	await _case_loan_accept_reject(res, host, heard)
	await _case_trade_reject(res, host, heard)
	AudioManager.stop_all()
	AudioManager.played.disconnect(heard.record)
	return TestFixtures.summarize(res, "SOUND REJECT")


#A reset files no offer, so the loan suite's four fixture offers are filed the way a landed offer is.
static func _lay_offers() -> void:
	var now: int = CampaignClock.now()
	for source: Dictionary in LoanFixtures.FIXTURE_OFFERS:
		FinanceManager.offers.append(FinanceManager._make_offer(int(source["id"]), source,
			now + int(source["hours"]) * CampaignClock.MINUTES_PER_HOUR))
	FinanceManager.offers_changed.emit()


#A press answered by the reject alone on the event bus, with no click from click.
static func _reject_only(heard: SoundTests.PlayLog, click: SoundLibrary) -> bool:
	var reject: SoundLibrary = UiSfx.config.reject
	return click != null and heard.hits(click) == 0 and heard.hits_on(reject, SoundTests.EVENT_BUS) == 1 and heard.hits(reject) == 1


#A roster press over a full team and a refused dispatch play reject; a press that lands and a dispatch that goes do not.
static func _case_dispatch_refusals(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var window: DispatchWindow = await SoundTests._slots_window(res, host, heard, REFUSAL_ROSTER,
		"a dispatch window opens with five slots and at least six mercs to pick from")
	if window == null:
		return
	for slot: int in window.slot_count():
		window.place(window.candidates[slot].uid, slot)
	await host.get_tree().process_frame
	heard.clear()
	var spare: DispatchRosterItem = window.roster_panel().first_free_row()
	if spare != null:
		spare.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a roster press over a full team plays reject on Sound Effects and no click",
		spare != null and window.filled_count() == 5 and heard.only(cfg.reject, SoundTests.EVENT_BUS), heard.text())
	window.remove_slot(4)
	await host.get_tree().process_frame
	heard.clear()
	var open_row: DispatchRosterItem = window.roster_panel().first_free_row()
	var open_found: bool = open_row != null
	if open_found:
		open_row.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a roster press with a free slot places the merc and plays equip, not reject",
		open_found and window.filled_count() == 5 and heard.hits(cfg.equip) == 1
		and heard.hits(cfg.reject) == 0, "filled %d, %s" % [window.filled_count(), heard.text()])
	window.clear_team()
	await host.get_tree().process_frame
	heard.clear()
	var refused: bool = not window.commit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a dispatch the board refuses plays reject once on Sound Effects",
		refused and heard.hits_on(cfg.reject, SoundTests.EVENT_BUS) > 0 and heard.hits(cfg.reject) == 1
		and window.confirm().title == "Dispatch failed", heard.text())
	window.queue_free()
	GuiFrameStack.clear()
	await host.get_tree().process_frame
	var sender: DispatchWindow = await SoundTests._dispatch_window(host)
	var went: bool = false
	if sender != null:
		await GuiFixtures.ready_team(sender, host)
		heard.clear()
		went = sender.commit()
		await host.get_tree().process_frame
	TestFixtures.check(res, "a dispatch the board takes plays no reject",
		sender != null and went and heard.hits(cfg.reject) == 0, heard.text())
	if sender != null:
		sender.queue_free()
	GuiFrameStack.clear()


#HireOfferDialog: the salary stepper at its ceiling and a blocked offer press each answer with the reject alone.
static func _case_hire_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	GuiFrameStack.clear()
	var parts: Array = await GuiFixtures.open_offer(host)
	var page: HiringTab = parts[0] as HiringTab
	var dialog: HireOfferDialog = parts[2] as HireOfferDialog
	var built: bool = page != null and dialog != null and dialog.is_open() and dialog.stepper() != null
	TestFixtures.check(res, "the hiring page opens an offer dialog with its salary stepper", built,
		"page %s, dialog %s" % [page != null, dialog != null])
	if not built:
		if page != null:
			await GuiFixtures.shut_page(host, page)
		await SoundTests._reset(host, heard)
		return
	var stepper: QuantityStepper = dialog.stepper()
	dialog.set_amount(stepper.max_value)
	await SoundTests._drain(host, heard)
	stepper.press_plus()
	var shaking: bool = stepper.is_rejecting() and stepper.rejected_side() == 1
	await host.get_tree().process_frame
	TestFixtures.check(res, "the offer stepper at its ceiling shakes and plays only the reject on the event bus",
		stepper.value == stepper.max_value and shaking and heard.only(cfg.reject, SoundTests.EVENT_BUS),
		"value %d of %d, shaking %s, heard %s" % [stepper.value, stepper.max_value, shaking, heard.text()])
	var sent: Array[int] = []
	dialog.hire_requested.connect(func(id: int, _salary: int) -> void: sent.append(id))
	dialog.counter_sent.connect(func(id: int, _offer: int) -> void: sent.append(id))
	GameState.bank_notes = 0
	await SoundTests._drain(host, heard)
	var reason: String = dialog.block_reason()
	dialog.action_button().pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a blocked offer press plays only the reject, sends nothing and keeps the dialog open",
		reason != "" and sent.is_empty() and dialog.is_open() and heard.only(cfg.reject, SoundTests.EVENT_BUS),
		"reason '%s', sent %s, open %s, heard %s" % [reason, sent, dialog.is_open(), heard.text()])
	await GuiFixtures.shut_page(host, page)
	await SoundTests._reset(host, heard)


static func _case_checkout_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	GuiFrameStack.clear()
	BazaarManager.reset()
	var stock: BazaarItemData = null
	for found: BazaarItemData in BazaarManager.catalog:
		if BazaarManager.available(found) and found.price > 0:
			stock = found
			break
	var dialog: CheckoutDialog = (load(CHECKOUT_SCENE) as PackedScene).instantiate() as CheckoutDialog
	host.add_child(dialog)
	await host.get_tree().process_frame
	var filled: bool = stock != null and BazaarManager.set_qty(stock.id, 1)
	GameState.bank_notes = BazaarManager.cart_total()
	dialog.open()
	var shown: bool = filled and dialog.is_open() and not dialog.confirm_button.disabled
	GameState.bank_notes = BazaarManager.cart_total() - 1
	await SoundTests._drain(host, heard)
	dialog.confirm_button.pressed.emit()
	await host.get_tree().process_frame
	var click: SoundLibrary = UiSfx.click_library(dialog.confirm_button)
	TestFixtures.check(res, "a Place Order press the bank stopped covering plays only the reject and keeps checkout open",
		shown and _reject_only(heard, click) and dialog.is_open() and BazaarManager.orders.is_empty()
		and dialog.confirm_button.disabled,
		"shown %s, open %s, %d orders, shut %s, heard %s" % [shown, dialog.is_open(),
		BazaarManager.orders.size(), dialog.confirm_button.disabled, heard.text()])
	dialog.close()
	dialog.queue_free()
	BazaarManager.reset()
	await SoundTests._reset(host, heard)


#LoanOfferDialog: an Accept press on an offer withdrawn after open plays the reject alone; Decline keeps click plus reject.
static func _case_loan_accept_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	GuiFrameStack.clear()
	FinanceManager.reset()
	_lay_offers()
	var standing: Array[Dictionary] = FinanceManager.open_offers()
	var target: int = int(standing[0]["id"]) if not standing.is_empty() else -1
	for row: Dictionary in standing:
		if int(row["id"]) != target:
			FinanceManager.reject_offer(int(row["id"]))
	var dialog: LoanOfferDialog = (load(LoanOfferDialog.SCENE_PATH) as PackedScene).instantiate() as LoanOfferDialog
	host.add_child(dialog)
	await host.get_tree().process_frame
	dialog.open_for(target)
	var lone: bool = target >= 0 and dialog.is_open() and not dialog.needs_confirm()
	FinanceManager.reject_offer(target)
	var loans_before: int = FinanceManager.loans.size()
	var taken: Array[int] = []
	dialog.accepted.connect(func(id: int) -> void: taken.append(id))
	var click: SoundLibrary = UiSfx.click_library(dialog.confirm_button)
	await SoundTests._drain(host, heard)
	dialog.confirm_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "an Accept press on an offer withdrawn after open plays only the reject and stays open",
		lone and _reject_only(heard, click) and dialog.is_open() and taken.is_empty()
		and FinanceManager.loans.size() == loans_before,
		"lone %s, open %s, taken %s, %d loans, heard %s" % [lone, dialog.is_open(), taken,
		FinanceManager.loans.size(), heard.text()])
	dialog.close()
	FinanceManager.reset()
	_lay_offers()
	var again: Array[Dictionary] = FinanceManager.open_offers()
	var other: int = int(again[0]["id"]) if not again.is_empty() else -1
	dialog.open_for(other)
	var reopened: bool = other >= 0 and dialog.is_open()
	var decline_click: SoundLibrary = UiSfx.click_library(dialog.cancel_button)
	await SoundTests._drain(host, heard)
	dialog.cancel_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a Decline press is a player choice, so it keeps its click beside the reject",
		reopened and decline_click != null and heard.hits(decline_click) == 1
		and heard.hits_on(cfg.reject, SoundTests.EVENT_BUS) == 1 and not dialog.is_open()
		and FinanceManager.offer(other).is_empty(),
		"reopened %s, open %s, heard %s" % [reopened, dialog.is_open(), heard.text()])
	dialog.queue_free()
	FinanceManager.reset()
	await SoundTests._reset(host, heard)


static func _case_trade_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	GuiFrameStack.clear()
	StockMarket.reset()
	var dialog: InvestTradeConfirm = InvestTab.CONFIRM_SCENE.instantiate() as InvestTradeConfirm
	host.add_child(dialog)
	await host.get_tree().process_frame
	var k: int = GuiInvestTests.FREE_K
	var saved_bank: int = GameState.bank_notes
	dialog.open_for(k, InvestTradePanel.SIDE_BUY, 1)
	var shown: bool = dialog.is_open() and dialog.side() == InvestTradePanel.SIDE_BUY
	GameState.bank_notes = 0
	var click: SoundLibrary = UiSfx.click_library(dialog.confirm_button)
	await SoundTests._drain(host, heard)
	dialog.confirm_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a trade Confirm press the bank cannot cover plays the reject and no click, then closes",
		shown and _reject_only(heard, click) and not dialog.last_result() and not dialog.is_open()
		and StockMarket.holding(k).is_empty(),
		"shown %s, result %s, open %s, heard %s" % [shown, dialog.last_result(), dialog.is_open(),
		heard.text()])
	GameState.bank_notes = saved_bank
	dialog.queue_free()
	StockMarket.reset()
	await SoundTests._reset(host, heard)


static func _case_hire_confirm_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	GuiFrameStack.clear()
	var parts: Array = await GuiFixtures.open_offer(host)
	var page: HiringTab = parts[0] as HiringTab
	var one: ApplicantData = parts[1] as ApplicantData
	var dialog: HireOfferDialog = parts[2] as HireOfferDialog
	if dialog != null and one != null:
		dialog.press_action()
	await host.get_tree().process_frame
	var ask: ConfirmDialog = page.confirm_dialog() if page != null else null
	var asked: bool = one != null and ask != null and ask.is_open() and ask.confirm_button != null
	var roster: int = GameState.mercs.size()
	GameState.bank_notes = 0
	var click: SoundLibrary = UiSfx.click_library(ask.confirm_button) if asked else null
	await SoundTests._drain(host, heard)
	if asked:
		ask.confirm_button.pressed.emit()
	await host.get_tree().process_frame
	var kept: bool = asked and PromotionsManager.applicant_of(one.id) != null and GameState.mercs.size() == roster
	var flashed: bool = asked and page.notice().showing() and page.notice().color().is_equal_approx(GuiColors.RAMP_RED)
	TestFixtures.check(res, "a Hire confirm press the bank stopped covering plays only the reject and hires nobody",
		asked and _reject_only(heard, click) and kept and flashed,
		"asked %s, kept %s, flashed %s, heard %s" % [asked, kept, flashed, heard.text()])
	if page != null:
		await GuiFixtures.shut_page(host, page)
	await SoundTests._reset(host, heard)


static func _case_payoff_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	GuiFrameStack.clear()
	LoanFixtures.fresh_seeded()
	var tab: LoansTab = (load(LoansTab.SCENE_PATH) as PackedScene).instantiate() as LoansTab
	host.add_child(tab)
	await host.get_tree().process_frame
	var loan_id: int = GuiLoanViewTests.LOAN_2
	tab.ask_payoff(loan_id)
	await host.get_tree().process_frame
	var ask: ConfirmDialog = tab.payoff_dialog()
	var asked: bool = ask != null and ask.is_open() and tab.payoff_id() == loan_id and ask.confirm_button != null
	var under: int = FinanceManager.payoff_amount(loan_id) - 1
	GameState.bank_notes = under
	var click: SoundLibrary = UiSfx.click_library(ask.confirm_button) if asked else null
	await SoundTests._drain(host, heard)
	if asked:
		ask.confirm_button.pressed.emit()
	await host.get_tree().process_frame
	var kept: bool = FinanceManager.loan_by_id(loan_id) != null and GameState.bank_notes == under
	TestFixtures.check(res, "a Pay Off press the bank stopped covering plays only the reject and keeps the loan",
		asked and _reject_only(heard, click) and kept and tab.payoff_id() == -1,
		"asked %s, kept %s, %d notes, asking %d, heard %s" % [asked, kept, GameState.bank_notes, tab.payoff_id(),
		heard.text()])
	tab.queue_free()
	FinanceManager.reset()
	await SoundTests._reset(host, heard)


static func _case_launch_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	GuiFrameStack.clear()
	GuiFixtures.fresh_ads(GuiFixtures.FULL_ENT)
	var viewer: PromotionsViewer = GuiAdsTests.VIEWER.instantiate() as PromotionsViewer
	host.add_child(viewer)
	await host.get_tree().process_frame
	viewer.open_tab(PromotionsViewer.JOB_KEY)
	viewer.press_new()
	var builder: CampaignBuilder = viewer.builder()
	var armed: bool = (builder != null and builder.is_open() and builder.launch_enabled()
		and builder.launch_button != null and not builder.launch_button.disabled)
	var before: int = PromotionsManager.campaigns.size()
	GameState.bank_notes = 0
	var click: SoundLibrary = UiSfx.click_library(builder.launch_button) if armed else null
	await SoundTests._drain(host, heard)
	if armed:
		builder.launch_button.pressed.emit()
	await host.get_tree().process_frame
	var held: bool = armed and builder.is_open() and PromotionsManager.campaigns.size() == before
	var why: String = builder.reason_text() if builder != null else ""
	TestFixtures.check(res, "a Launch press the bank stopped covering plays only the reject and keeps the builder open",
		armed and _reject_only(heard, click) and held,
		"armed %s, held %s, reason '%s', heard %s" % [armed, held, why, heard.text()])
	viewer.queue_free()
	await SoundTests._reset(host, heard)


static func _case_plan_switch_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	GuiFrameStack.clear()
	SubscriptionManager.set_state(SubscriptionManager.Plan.FREE, {})
	var first: int = SubscriptionManager.plan()
	var scene: PackedScene = load(GuiFrameTests.PLAN_SWITCH_SCENE) as PackedScene
	var dialog: PlanSwitchDialog = scene.instantiate() as PlanSwitchDialog
	host.add_child(dialog)
	await host.get_tree().process_frame
	var pro: int = SubscriptionManager.Plan.PRO
	GameState.bank_notes = SubscriptionManager.service_fee(pro)
	dialog.open_for(pro)
	var live: bool = (dialog.is_open() and dialog.can_afford() and dialog.fee() > 0
		and SubscriptionManager.can_switch(pro) and dialog.confirm_button != null)
	GameState.bank_notes = dialog.fee() - 1
	var switched: Array[int] = []
	dialog.confirmed.connect(func() -> void: switched.append(dialog.target_plan()))
	var click: SoundLibrary = UiSfx.click_library(dialog.confirm_button) if live else null
	await SoundTests._drain(host, heard)
	if live:
		dialog.confirm_button.pressed.emit()
	await host.get_tree().process_frame
	var held: bool = dialog.is_open() and switched.is_empty() and SubscriptionManager.plan() == first
	TestFixtures.check(res, "a plan switch press the bank stopped covering plays only the reject and keeps the dialog open",
		live and _reject_only(heard, click) and held,
		"live %s, held %s, plan %d, heard %s" % [live, held, SubscriptionManager.plan(), heard.text()])
	dialog.close()
	dialog.queue_free()
	await SoundTests._reset(host, heard)
