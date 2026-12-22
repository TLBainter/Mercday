class_name GuiFixtures
extends RefCounted

#Game starts, HUD and viewer steps and small readers the GUI suites share.

const MERC_VIEWER := preload("res://Scenes/GUI/Mercs/MercViewer.tscn")
#Everything the builder needs except the trait viewers, so the locked traits stay locked.
const FULL_ENT: Dictionary = {"promotions": true, "oddJobs": 2, "adDirect": true, "adRadio": true,
	"adSponsor": true, "maxPromoDays": 30, "jobPostings": true, "guildPromo": true}
const PROMO_BANK: int = 20000
#The monthly budget the suites fund before a buy.
const BUDGET: int = 1350


static func fresh_game() -> void:
	TestFixtures.new_game()
	SubscriptionManager.max_out()


#A new game with no campaigns and a bank no price gate can trip; board true launches GuiAdsTests.lay_board.
static func fresh_promotions(board: bool = false) -> void:
	fresh_promo(FULL_ENT)
	if board:
		GuiAdsTests.lay_board()
	NotificationCenter.reset()
	BenefitsManager.reset()
	GameState.bank_notes = PROMO_BANK


#The start posts one contract, too few to sort or to give two clients a history, so the board is topped
#up to its target on Enterprise the way the 8:00 refill does.
static func fill_board() -> void:
	SubscriptionManager.max_out()
	GameState.board.refill(CampaignClock.now(), SubscriptionManager.max_contracts())
	GameState.refresh_views()


#Lays applicants on the board without a campaign: the arrival roll keyed to one posted id.
static func seed_applicants(count: int) -> void:
	var campaign := CampaignData.new()
	campaign.id = 1
	for i: int in count:
		PromotionsManager.land_applicant(campaign)
	PromotionsManager.applicants_changed.emit()


#An ActiveRun the Dispatch Window would hand over: a walking team and the cost already priced.
static func run_for(uids: Array[int], cost: int) -> ActiveRun:
	var sent := ActiveRun.new()
	sent.travel_mode = "foot"
	sent.travel_cost = cost
	for i: int in uids.size():
		var member := TeamMember.new()
		member.merc_uid = uids[i]
		member.role = ContractResultData.ROLE_LEADER if i == 0 else "Guide"
		sent.team.append(member)
	return sent


static func open_mercs(host: Node, extra: int = 0) -> MercViewer:
	fresh_game()
	TestFixtures.add_mercs(extra)
	var screen: MercViewer = MERC_VIEWER.instantiate()
	host.add_child(screen)
	await host.get_tree().process_frame
	return screen


static func open_contracts(host: Node, hud: GameHUD) -> ContractViewer:
	var viewer: ContractViewer = hud.open_viewer(&"contracts") as ContractViewer
	await TestFixtures.frames(host, 2)
	return viewer


#Opens one HUD tile the way the player does, by pressing its button.
static func press_tile(host: Node, hud: GameHUD, key: StringName) -> Node:
	var button: GridMenuButton = hud.button_of(key)
	if button == null:
		return null
	button.press()
	await TestFixtures.frames(host, 2)
	return hud.popup().current()


static func close(host: Node, node: Node) -> void:
	GuiFrameStack.clear()
	node.queue_free()
	await host.get_tree().process_frame


static func drop_hud(host: Node, hud: GameHUD) -> void:
	hud.popup().close()
	await host.get_tree().process_frame
	hud.queue_free()
	await host.get_tree().process_frame


static func shown_ids(viewer: PromotionsViewer) -> Array[int]:
	var out: Array[int] = []
	var list_node: CampaignList = viewer.campaign_list()
	for i: int in list_node.card_count():
		var card: CampaignCard = list_node.card_at(i)
		if card != null:
			out.append(card.campaign_id())
	return out


#Only the digits of text, plus the minus sign when keep_sign is set, so a case never copies a money format.
static func digits(text: String, keep_sign: bool = false) -> String:
	var out: String = ""
	for c: String in text:
		if c.is_valid_int() or (keep_sign and c == "-"):
			out += c
	return out


#True when node is a BevelButton of kind, and its text is text when text is given.
static func is_bevel(node: Variant, kind: StringName, text: String = "") -> bool:
	var bevel: BevelButton = node as BevelButton
	return bevel != null and bevel.kind == kind and (text == "" or bevel.text == text)


#The "key" of every Dictionary row in list.
static func keys_of(list: Array) -> Array[String]:
	var out: Array[String] = []
	for row: Variant in list:
		if row is Dictionary:
			out.append(str((row as Dictionary)["key"]))
	return out


#True when both lists hold the same applicant ids, in any order.
static func same_set(left: Array[int], right: Array[int]) -> bool:
	for id: int in left:
		if not right.has(id):
			return false
	return left.size() == right.size()


#Opens the scene on a fresh game, then checks each tab key leaves the window report clean in the band.
#A valid prepare runs on the fresh game before the scene opens.
static func check_tabs_fit(res: Dictionary, host: Node, scene: PackedScene, label_fmt: String,
		key_reader: Callable, open_tab: Callable, prepare: Callable = Callable()) -> void:
	fresh_game()
	if prepare.is_valid():
		prepare.call()
	var screen: Control = scene.instantiate() as Control
	host.add_child(screen)
	await host.get_tree().process_frame
	screen.position = Vector2.ZERO
	screen.size = GuiAcceptTests.BAND_SIZE
	for key: Variant in key_reader.call(screen):
		open_tab.call(screen, key)
		await TestFixtures.frames(host, 2)
		var bad: PackedStringArray = GuiAcceptTests.window_report(screen)
		TestFixtures.check(res, label_fmt % key, bad.is_empty(), "; ".join(bad))
	screen.queue_free()
	await host.get_tree().process_frame


#The mood a merc left the guild with: the record holds it, since the payroll drops a removed merc.
static func left_opinion(uid: int) -> int:
	var record: RemovedMercRecord = GameState.removed_by_uid(uid)
	return record.guild_opinion if record != null else 0


#The picks a full close resets, less the merc on show, which a re-lock moves on purpose.
static func picks(viewer: MetricsViewer) -> Dictionary:
	return {"source": viewer.source(), "period": int(viewer.period), "scale": viewer.wanted_scale(),
		"guild": viewer.metric_list.active_keys("Guild"),
		"contract": viewer.metric_list.active_keys("Contract"),
		"merc": viewer.metric_list.active_keys("Merc"), "types": viewer.type_selector.selected_types(),
		"comparing": viewer.comparing(), "averages": viewer.averages_on()}


#The name of every Control at or below root that still takes the pointer.
static func pointer_takers(root: Node) -> Array[String]:
	var out: Array[String] = []
	var control: Control = root as Control
	if control != null and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		out.append(String(root.name))
	for child: Node in root.get_children():
		out.append_array(pointer_takers(child))
	return out


#Every case starts bare: Enterprise with no upgrade tier and no override, plus the home permit,
#a permit at location 0, a second permit at SECOND_PERMIT and an empty campaign board.
static func fresh_promo(ent: Dictionary = {}) -> void:
	TestFixtures.reset_generator_rolls()
	seed(7)
	TestFixtures.fix_applicant_seed()
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	GameState.start_new_game()
	SubscriptionManager.max_out()
	SubscriptionManager.set_state(SubscriptionManager.Plan.ENTERPRISE, {})
	if not ent.is_empty():
		SubscriptionManager.set_entitlements(ent)
	LegalManager.reset()
	#The start permit sits at Kathaya (4), outside the nine campaign places; picks still use location 0
	LegalManager.permits[0] = {"ops": true, "tele": false}
	LegalManager.permits[GuiPromoTests.SECOND_PERMIT] = {"ops": true, "tele": true}
	LegalManager.permits_changed.emit()
	PromotionsManager.reset()


#A new game with no campaigns and one entitlement table laid over a bare Enterprise plan.
static func fresh_ads(ent: Dictionary = {}) -> void:
	fresh_promo(ent)
	GameState.bank_notes = GuiAdsTests.BANK


static func open_hiring(host: Node, ent: Dictionary = {}, fixed: int = HiringTab.NO_FIXED) -> HiringTab:
	GuiHiringTests.fresh(ent)
	var page: HiringTab = GuiHiringTests.PAGE.instantiate() as HiringTab
	page.custom_minimum_size = GuiHiringTests.PAGE_SIZE
	page.fixed_campaign = fixed
	host.add_child(page)
	page.set_anchors_preset(Control.PRESET_TOP_LEFT)
	page.size = GuiHiringTests.PAGE_SIZE
	await TestFixtures.frames(host, 3)
	return page


#Opens the page with a full bank and the first applicant's offer dialog; returns [page, applicant, dialog].
static func open_offer(host: Node, ent: Dictionary = {}) -> Array:
	var page: HiringTab = await open_hiring(host, ent)
	GameState.bank_notes = GuiHiringTests.RICH
	var one: ApplicantData = priced_applicant(0)
	page.press_offer(one.id)
	await TestFixtures.frames(host, 1)
	return [page, one, page.offer_dialog()]


#An applicant re-priced at DIALOG_ASK for the cases that test the offer arithmetic.
static func priced_applicant(index: int) -> ApplicantData:
	var a: ApplicantData = PromotionsManager.applicant_of(PromotionsManager.FIRST_APPLICANT_ID + index)
	if a != null:
		a.ask = GuiHiringTests.DIALOG_ASK
	return a


static func shut_page(host: Node, page: HiringTab) -> void:
	page.queue_free()
	await TestFixtures.frames(host, 2)


#Fills every free merc slot by seating the first merc again; emit also sends roster_changed.
static func fill_roster(emit: bool) -> void:
	while PromotionsManager.free_slots() > 0 and not GameState.mercs.is_empty():
		GameState.mercs.append(GameState.mercs[0])
	if emit:
		GameState.roster_changed.emit()


static func open_bell(host: Node, parent: Node = null) -> NotificationBell:
	NotificationCenter.reset()
	var scene: PackedScene = load(GuiNotifyTests.BELL_SCENE) as PackedScene
	var bell: NotificationBell = scene.instantiate() as NotificationBell
	(parent if parent != null else host).add_child(bell)
	await host.get_tree().process_frame
	return bell


#Every node at or under the root that is an instance of the kind, in tree order.
static func collect(root: Node, kind: Variant) -> Array[Node]:
	var out: Array[Node] = []
	if is_instance_of(root, kind):
		out.append(root)
	for child: Node in root.get_children():
		out.append_array(collect(child, kind))
	return out


#A dispatch window over a posting, added to the host and given a frame to build.
static func spawn_window(view: ContractView, host: Node) -> DispatchWindow:
	var node: DispatchWindow = GuiContractTests.WINDOW.instantiate()
	node.contract = view
	host.add_child(node)
	await host.get_tree().process_frame
	return node


#A dispatch window over a posting widened to five slots, two of them required, so the slot
#cases never depend on the band the board happened to roll.
static func wide_window(view: ContractView, host: Node) -> DispatchWindow:
	view.merc_min = 2
	view.merc_max = 5
	return await spawn_window(view, host)


#The roster row for one merc, or null when the merc is not listed.
static func roster_row(panel: DispatchRoster, uid: int) -> DispatchRosterItem:
	for i: int in panel.row_count():
		var row: DispatchRosterItem = panel.row_at(i)
		if row != null and row.merc_uid() == uid:
			return row
	return null


#Fills slot 0 and every required slot from the top of the roster; returns the uids placed.
static func fill_team(window: DispatchWindow) -> Array[int]:
	var placed: Array[int] = []
	var wanted: int = mini(window.contract.merc_min, window.slot_count())
	wanted = maxi(1, wanted)
	for slot: int in wanted:
		var row: DispatchRosterItem = window.roster_panel().first_free_row()
		if row == null:
			break
		window.place(row.merc_uid(), slot)
		placed.append(row.merc_uid())
	return placed


#Seats a legal team: fills the slots, picks foot both ways and lets a frame pass; returns the uids placed.
static func ready_team(window: DispatchWindow, host: Node) -> Array[int]:
	var placed: Array[int] = fill_team(window)
	window.pick_travel(0, "foot")
	window.pick_travel(1, "foot")
	await host.get_tree().process_frame
	return placed


#Files the LAY rows through add_fine and add_capture, then sets each to its row on the public fields, since
#the builders file today, unread and after the whoKnows cut. Both SOON_LOC permits go straight into permits.
static func lay_legal() -> void:
	var today: int = GameState.day()
	for row: Dictionary in GuiLegalTests.LAY_FINES:
		var mercs: Array[int] = []
		mercs.assign(row["mercs"] as Array)
		var span: int = int(row["due"]) - int(row["issued"])
		var made: FineData = LegalManager.add_fine(int(row["loc"]), str(row["crime"]), mercs,
			int(row["contract"]), int(row["amount"]), span)
		made.day_issued = today - (GuiLegalTests.LAY_TODAY - int(row["issued"]))
		made.day_due = made.day_issued + span
		made.amount = int(row["amount"])
		made.previous_amount = 0
		made.note = ""
		made.paid = int(row.get("paid", 0))
		made.day_paid = today - (GuiLegalTests.LAY_TODAY - int(row["paid_day"])) if row.has("paid_day") else -1
		made.unread = bool(row["unread"])
	for row: Dictionary in GuiLegalTests.LAY_CAPTURES:
		var held: CaptureData = LegalManager.add_capture(int(row["merc"]), int(row["loc"]),
			str(row["crime"]), int(row["contract"]), int(row["sentence"]), int(row["bail"]))
		held.day_captured = today - (GuiLegalTests.LAY_TODAY - int(row["since"]))
		held.sentence_days = int(row["sentence"])
		held.bail = int(row["bail"])
		held.previous_bail = 0
		held.note = ""
		held.unread = bool(row["unread"])
	LegalManager.permits[GuiLegalTests.SOON_LOC] = {"ops": true, "tele": true}
	LegalManager.permits_changed.emit()
	LegalManager.fines_changed.emit()
	LegalManager.captures_changed.emit()


static func fresh_flee() -> void:
	FleeSystem.reset()
	FleeSystem.forced.clear()
	CheckSystem.forced_rolls.clear()


static func flee_merc(merc_name: String, flee: float) -> MercenaryData:
	return TestFixtures.fixed_merc(merc_name, {"luck": 5.0, "flee": flee})


static func flee_on(m: MercenaryData) -> void:
	m.flee_intent = true
	var rm: Array[String] = ["interact"]
	StateCascade.apply_state(m, ConstStates.TERRIFIED, null, "", "engine:flee", rm)


#Settles a battle in which runner fled the field, over a roster of the party.
static func fled_settle(party: Array[MercenaryData], foe: MercenaryData, runner: MercenaryData,
		abandons: bool) -> Dictionary:
	var b: Array[MercenaryData] = [foe]
	var st := TestFixtures.battle_state(party, b)
	var lines: Array[String] = []
	flee_on(runner)
	runner.flee_abandons = abandons
	st.remove_from_field(runner, "fled", lines)
	var cr := ContractRun.new()
	cr.team.assign(party)
	var roster: Array[MercenaryData] = []
	roster.assign(party)
	return {"run": cr, "out": FleeSettlement.settle(cr, st, roster)}


#Every contract row a launched game draws: the full row library without the harness stock rows.
static func shipped_rows() -> Array[String]:
	var held: Array[String] = ContractLibrary.pinned_names.duplicate()
	ContractLibrary.pinned_names.clear()
	var out: Array[String] = []
	for name: String in ContractLibrary.row_names():
		if not HarnessEntry.STOCK_CONTRACTS.has(name):
			out.append(name)
	ContractLibrary.pinned_names.assign(held)
	return out


#The row names of the shipped contract sheet, read from the loaded rows outside the harness-only sheet, sorted.
static func sheet_rows() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in DataManager.contract_rows:
		var name: String = ContractResourceBuilder.row_name(row)
		if not row.has("_old") and name != "" and not out.has(name):
			out.append(name)
	out.sort()
	return out
