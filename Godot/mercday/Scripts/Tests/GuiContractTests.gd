class_name GuiContractTests

#The contract screens: ContractList, ContractFilterPanel, ContractDetail, ContractViewer and
#DispatchWindow, all driven through the live GameState autoload.
#Run: the headless harness flag gui-contract-tests, after the bare argument separator.

const VIEWER: PackedScene = preload("res://Scenes/GUI/Contracts/ContractViewer.tscn")
const WINDOW: PackedScene = preload("res://Scenes/GUI/Contracts/DispatchWindow.tscn")
const OVERVIEW: PackedScene = preload("res://Scenes/GUI/Mercs/OverviewTab.tscn")
const FLOW_CASES: GDScript = preload("res://Scripts/Tests/OnboardingFlowCases.gd")
const OLD_DIR_TOGGLE_SCENE: String = "res://Scenes/GUI/Shared/DirToggle.tscn"
const SORT_DIR_TOGGLE_SCENE: String = "res://Scenes/GUI/Shared/SortDirToggle.tscn"
#How much lighter than its panel an empty match star must draw to read on it.
const STAR_LIFT: float = 0.12

const CLEAR_TEXT: String = "This will clear all changes to this dispatch."
const OPTIMIZE_TEXT: String = "Optimizing will clear your current configuration. Are you sure?"
const CANCEL_TEXT: String = "Canceling will discard any changes you have made to this dispatch."
const CAUTION_TEXT: String = "Chances of success are low! This team may fail the contract. Continue?"
const WARN_TEXT: String = "Chances of success are extremely low! This team is unlikely to succeed. Continue?"

const NIGHT_MINUTE: int = TrynnCalendar.START_MINUTE - 8 * 60 + 23 * 60
const AIR_KM: int = 240
const TEAM_PRICE_CUT: float = -50.0
const TRAIN_TIP_LEGS: int = 4
const FIXED_TEAM: int = 2
const FIXED_REWARD: int = 600
const FIXED_DAYS: int = 30
const FIXED_BANK: int = 3000
#ResultsPreview settles a posting with the first four of the roster; on its failure the second
#member dies and the third is taken.
const PREVIEW_CREW: int = 4
const PREVIEW_DEAD: int = 1
const PREVIEW_HELD: int = 2
#A merc uid no roster or record holds.
const MISSING_UID: int = -1
#Frames a fitted popup gets to follow its wrapped labels to their settled height.
const SETTLE_FRAMES: int = 4
#A per-contract bonus the preview and payout cases set in place of the 0 default.
const BONUS_PCT: int = 10
#Past the horse gate and short of the teleport gate, so no permit brings in a deadline an hour out.
const LATE_KM: int = 100
const LATE_MINUTES: int = 60
#The roster the dispatch rebuild budget is measured over.
const DISPATCH_FIT_ROSTER: int = 12
const ACCEPT_FRAMES: int = 6
const RECEIPT_FRAMES: int = 12
const TIMING_RUNS: int = 3
#A frame past this many ms reads as a freeze.
const FREEZE_CAP_MS: int = 50
#The map vehicle rig's relink and a roster portrait bake each run inside a dispatch frame; each is held to its own cap,
#1.25 times the most it took over the timing runs at both sizes, rounded up to 10 ms.
const RIG_RELINK_CAP_MS: int = 580
const PORTRAIT_BAKE_CAP_MS: int = 140
#The frames the posting trips may take to be searched after a new game.
const WARM_FRAMES: int = 600
#Frame cap of the route pass checks and the pops of every pass and parked search advance there.
const PASS_FRAMES: int = 20000
const PASS_POPS: int = 250
#A full board for the memo key count of both walk classes, gathered over at most BOARD_ROUNDS daily rounds.
const BOARD_POSTINGS: int = 24
const BOARD_ROUNDS: int = 48
const SAVE_CASES: GDScript = preload("res://Scripts/Tests/Save/SaveCampaignTests.gd")
#The far hall a restore drain is measured at besides the onboarding hall.
const FAR_HALL: String = "Miliim"
const TARGETS_PATH: String = "res://Resources/Mercdave/Events/targets.tres"
const ONBOARDING_EVENTS_PATH: String = "res://Resources/Mercdave/Events/onboarding.tres"


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_fresh()
	await host.get_tree().process_frame
	await _case_list(res, host)
	await _case_filter(res, host)
	await _case_filter_reopen(res, host)
	await _case_filter_caps_follow(res, host)
	await _case_filter_caps_grid(res, host)
	await _case_detail(res, host)
	await _case_reject(res, host)
	await _case_show_closed(res, host)
	await _case_pulse(res, host)
	await _case_row_extras(res, host)
	await _case_tooltip(res, host)
	await _case_payout(res, host)
	await _case_dispatch_window(res, host)
	await _case_dispatch_fit(res, host)
	await _case_dispatch_hire(res, host)
	await _case_dispatch_resting(res, host)
	await _case_rest_band_color(res, host)
	await _case_dispatch_time_hold(res, host)
	await _case_reopen_dispatch(res, host)
	await _case_preview_rows(res, host)
	await _case_summary_meta(res, host)
	await _case_team_controls(res, host)
	await _case_slots(res, host)
	await _case_picker(res, host)
	await _case_dialogs(res, host)
	await _case_travel_rows(res, host)
	await _case_whole_bank_venture(res, host)
	await _case_team_price(res, host)
	await _case_late_venture(res, host)
	await _case_action_bar(res, host)
	await _case_legibility(res, host, Vector2i(1280, 720))
	await _case_legibility(res, host, Vector2i(3840, 2160))
	await _case_dialog_kinds(res, host)
	await _case_commit(res, host)
	await _case_commit_return(res, host)
	await _case_failed(res, host)
	await _case_receipt_escape(res, host)
	await _case_next_available(res, host)
	await _case_night_queue(res, host)
	await _case_description_tokens(res, host)
	await _case_row_layout(res, host)
	await _case_detail_layout(res, host)
	await _case_decision_colors(res, host)
	await _case_drag_ghost(res, host)
	await _case_slot_roles(res, host)
	await _case_required_slots(res, host)
	await _case_trait_scroll(res, host)
	await _case_roster_rows(res, host)
	await _case_picker_overlay(res, host)
	await _case_window_fit(res, host)
	await _case_decision_palettes(res, host)
	await _case_shown_status(res, host)
	await _case_result_rows(res, host)
	await _case_result_tags(res, host)
	_case_hl_coverage(res)
	await _case_completed_option(res, host)
	await _case_pay_rows(res, host)
	await _case_filter_options(res, host)
	await _case_reveal(res, host)
	await _case_results_host(res, host)
	await _case_results_dismiss(res, host)
	await _case_sort_toggle(res, host)
	await _case_claim_keeps_selection(res, host)
	await _case_claim_no_scene_fallback(res, host)
	await _case_claim_selection_narrow(res, host)
	await _case_dispatch_reprice(res, host)
	await _case_icon_marks(res, host)
	_case_bonus_pct_live(res)
	await _case_viewer_fit(res, host)
	await _case_completed_summary(res, host)
	await _case_completed_popup(res, host)
	await _case_story_marks(res, host)
	await _case_unseen_postings(res, host)
	await _case_hire_fit_empty_roster(res, host)
	await _case_dead_on_contract(res, host)
	await _case_dead_while_queued(res, host)
	_fresh()
	_case_foot_agreement(res)
	_case_foot_fare(res)
	_case_foot_route_failed(res)
	_case_foot_class(res)
	await _case_foot_class_dispatch(res)
	await _case_trip_ui(res, host)
	await _case_script_solo_list(res, host)
	await _case_script_dispatch(res, host)
	await _case_script_back_out(res, host)
	await _case_script_second_send(res, host)
	await _case_script_floor(res, host)
	await _case_script_input(res, host, Vector2i(1280, 720))
	await _case_script_input(res, host, Vector2i(3840, 2160))
	await _case_accept_timing(res, host, Vector2i(1280, 720))
	await _case_accept_timing(res, host, Vector2i(3840, 2160))
	await _case_warm_frames(res, host)
	await _case_warm_passes(res, host)
	await _case_warm_exempt(res, host)
	await _case_warm_window(res, host)
	await _case_warm_board_keys(res, host)
	await _case_hall_jobs(res, host)
	await _case_restore_drain(res, host)
	_case_hall_hook_freed(res)
	await _case_floor_draft(res)
	await _case_floor_draft_unsaved(res)
	await _case_floor_after_flow(res, host)
	await _case_held_model(res, host)
	await _case_sure_first(res)
	await _case_refusing_merc(res, host)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	CampaignClock.reset()
	return TestFixtures.summarize(res, "GUI CONTRACT")


static func _fresh() -> void:
	TestFixtures.new_game()


#A guild started the way the onboarding starts one: its new game options, the Main Hall standing on the seeded site,
#the two hires of the skip path as the script roster and, when draft, the floor posting drafted for them.
static func _fresh_onboarding(draft: bool = true) -> void:
	TestFixtures.reset_generator_rolls()
	seed(7)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	GameState.start_new_game(OnboardingFlow.NEW_GAME_OPTS)
	GameState.bank_notes = FLOW_CASES.RESUME_BANK
	Onboarding.begin(false)
	_found_hall(GuildHallState.nation_id())
	OnboardingFx._skip_hires()
	FLOW_CASES._staff_roster()
	if draft:
		await GameState.draft_floor()


static func _found_hall(nation: int) -> bool:
	GuildHallSetup.reset()
	return GuildHallSetup.found(GuildAutoPlace.pick(nation, GuildHallState.hall_seed()), {GuildBuild.PART_MAIN: 1})


static func _end_onboarding() -> void:
	Onboarding.end()
	GuildHallSetup.reset()


static func _fresh_viewer(host: Node) -> ContractViewer:
	_fresh()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	return viewer


static func _viewer(host: Node) -> ContractViewer:
	var node: ContractViewer = VIEWER.instantiate()
	host.add_child(node)
	return node


static func _open_count() -> int:
	var total: int = 0
	for view: ContractView in GameState.contracts:
		if view.status != GuiTypes.ContractStatus.COMPLETED:
			total += 1
	return total


static func _ids(views: Array[ContractView]) -> Array[int]:
	var out: Array[int] = []
	for view: ContractView in views:
		out.append(view.entry_id)
	return out


#A sorted copy of GameState.busy_uids(), so two reads compare by value.
static func _busy_now() -> Array[int]:
	var out: Array[int] = GameState.busy_uids().duplicate()
	out.sort()
	return out


#True when the busy list has not moved since the case took its own snapshot.
static func _same_busy(before: Array[int]) -> bool:
	return _busy_now() == before


#True when the listed difficulties never rise (descending) or never fall (ascending).
static func _monotonic(views: Array[ContractView], descending: bool) -> bool:
	for i: int in range(1, views.size()):
		var back: float = views[i - 1].difficulty
		var front: float = views[i].difficulty
		if descending and front > back:
			return false
		if not descending and front < back:
			return false
	return true


static func _first_open(viewer: ContractViewer) -> ContractView:
	for view: ContractView in viewer.list().listed():
		if view.status == GuiTypes.ContractStatus.AVAILABLE:
			return view
	return null


#The listed row carrying one posting, or null when the filter hides it.
static func _row_of(panel: ContractList, entry_id: int) -> ContractListItem:
	for i: int in panel.row_count():
		var row: ContractListItem = panel.row_at(i)
		if row != null and row.entry_id() == entry_id:
			return row
	return null


static func _case_list(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var open_rows: int = _open_count()
	TestFixtures.check(res, "the list shows every open posting",
		viewer.list().row_count() == open_rows,
		"rows %d of %d" % [viewer.list().row_count(), open_rows])
	var listed: Array[ContractView] = viewer.list().listed()
	TestFixtures.check(res, "the first row starts selected",
		listed.size() > 0 and viewer.detail().name_text() == listed[0].name,
		"detail %s" % viewer.detail().name_text())
	var third: ContractView = listed[mini(2, listed.size() - 1)]
	viewer.select_entry(third.entry_id)
	await host.get_tree().process_frame
	TestFixtures.check(res, "select_entry moves the detail",
		viewer.detail().entry_id() == third.entry_id and viewer.detail().name_text() == third.name,
		"detail id %d wanted %d" % [viewer.detail().entry_id(), third.entry_id])
	var dearest: int = 0
	for view: ContractView in GameState.contracts:
		dearest = maxi(dearest, view.reward)
	var by_value: Array[ContractView] = ContractList.sorted(GameState.contracts,
		ContractList.Sort.VALUE, true)
	TestFixtures.check(res, "Value descending puts the richest posting first",
		by_value.size() > 0 and by_value[0].reward == dearest,
		"top %d of %d" % [by_value[0].reward, dearest])
	var by_urgency: Array[ContractView] = ContractList.sorted(GameState.contracts,
		ContractList.Sort.URGENCY, true)
	var urgent_first: bool = by_urgency.size() > 0
	for i: int in range(1, by_urgency.size()):
		var prev: ContractView = by_urgency[i - 1]
		var cur: ContractView = by_urgency[i]
		if cur.urgency > prev.urgency:
			urgent_first = false
		elif cur.urgency == prev.urgency and cur.expires_in_hours < prev.expires_in_hours:
			urgent_first = false
	TestFixtures.check(res, "sort by urgency puts the most urgent posting first", urgent_first,
		"%d rows" % by_urgency.size())
	var by_type: Array[ContractView] = ContractList.sorted(GameState.contracts,
		ContractList.Sort.TYPE, false)
	var alphabetical: bool = true
	for i: int in range(1, by_type.size()):
		if by_type[i].type < by_type[i - 1].type:
			alphabetical = false
	TestFixtures.check(res, "Type ascending is alphabetical", alphabetical,
		"%d rows" % by_type.size())
	var seven := ContractView.new()
	var three := ContractView.new()
	for twin: ContractView in [seven, three]:
		twin.type = "TEST Kind"
		twin.name = "TEST Kind"
		twin.reward = 5
	seven.entry_id = 7
	three.entry_id = 3
	var newer_first: Array[ContractView] = [seven, three]
	var older_first: Array[ContractView] = [three, seven]
	var once: Array[ContractView] = ContractList.sorted(newer_first, ContractList.Sort.TYPE, false)
	var again: Array[ContractView] = ContractList.sorted(older_first, ContractList.Sort.TYPE, false)
	TestFixtures.check(res, "equal postings keep their order by posting id",
		once == older_first and again == older_first,
		"%s then %s" % [once.map(func(v: ContractView) -> int: return v.entry_id),
			again.map(func(v: ContractView) -> int: return v.entry_id)])
	TestFixtures.check(res, "the board starts on descending difficulty",
		_monotonic(viewer.list().listed(), true), "%d rows" % viewer.list().row_count())
	viewer.list().dir_toggle.toggle()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the direction toggle flips the order",
		not viewer.list().dir_toggle.descending and _monotonic(viewer.list().listed(), false),
		"%d rows" % viewer.list().row_count())
	viewer.queue_free()


static func _case_filter(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var open_rows: int = viewer.list().row_count()
	var settled_rows: int = _shown_count(GuiTypes.ContractStatus.COMPLETED)
	var closed_id: int = viewer.list().listed()[0].entry_id
	var entry: BoardEntry = GameState.board.entry(closed_id)
	_close_entry(entry, BoardEntry.STATUS_SUCCEEDED)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a settled posting drops off the board",
		not viewer.list().has_id(closed_id) and viewer.list().row_count() == open_rows - 1,
		"rows %d of %d" % [viewer.list().row_count(), open_rows - 1])
	_set_rule(viewer, "show_completed", true)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the Completed option brings the settled posting back",
		viewer.list().has_id(closed_id) and viewer.list().row_count() == open_rows + settled_rows,
		"rows %d of %d" % [viewer.list().row_count(), open_rows + settled_rows])
	var nearest: int = ContractList.OPEN_DISTANCE
	for view: ContractView in viewer.list().listed():
		nearest = mini(nearest, view.distance_km)
	_set_rule(viewer, "max_distance", maxi(0, nearest - 1))
	await host.get_tree().process_frame
	TestFixtures.check(res, "a distance cap under the nearest posting empties the list",
		viewer.list().row_count() == 0 and viewer.list().empty_label.visible,
		"rows %d" % viewer.list().row_count())
	viewer.list().filter_panel.reset()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Reset puts the open count back",
		viewer.list().row_count() == open_rows - 1,
		"rows %d of %d" % [viewer.list().row_count(), open_rows - 1])
	viewer.queue_free()


#The picks hold while the Contract window is open and reset once it is fully closed.
static func _case_filter_reopen(res: Dictionary, host: Node) -> void:
	_fresh()
	GuiFixtures.fill_board()
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await host.get_tree().process_frame
	var viewer: ContractViewer = await GuiFixtures.open_contracts(host, hud)
	var shown: Array[ContractView] = []
	if viewer != null:
		shown = ContractList.filtered(GameState.contracts, viewer.list().filter_panel.flags())
	TestFixtures.check(res,
		"the Contract window opens with every posting of a shown status inside its range picks",
		viewer != null and shown.size() > 0 and viewer.list().row_count() == shown.size(),
		"rows %d of %d" % [viewer.list().row_count() if viewer != null else -1, shown.size()])
	if viewer == null:
		await GuiFixtures.close(host, hud)
		_fresh()
		return
	var list: ContractList = viewer.list()
	var first: Dictionary = list.filter_panel.filter()
	var first_key: int = list.sort_button.selected
	var first_descending: bool = list.dir_toggle.descending
	var first_rows: int = list.row_count()
	_set_rule(viewer, "show_completed", true)
	_set_rule(viewer, "reward_max", int(first["reward_max"]) - 1)
	_set_rule(viewer, "max_distance", int(first["max_distance"]) - 1)
	_set_rule(viewer, "difficulty_min", float(first["difficulty_min"]) + 0.5)
	list.sort_button.pick(ContractList.Sort.VALUE)
	list.dir_toggle.toggle()
	await host.get_tree().process_frame
	var moved: Dictionary = list.filter_panel.filter()
	TestFixtures.check(res, "the picks under test moved",
		moved["show_completed"] != first["show_completed"]
		and moved["reward_max"] != first["reward_max"] and moved["max_distance"] != first["max_distance"]
		and moved["difficulty_min"] != first["difficulty_min"]
		and list.sort_button.selected != first_key and list.dir_toggle.descending != first_descending
		and list.row_count() < first_rows,
		"rows %d of %d reward %d distance %d difficulty %.1f key %d descending %s" % [list.row_count(),
		first_rows, int(moved["reward_max"]), int(moved["max_distance"]),
		float(moved["difficulty_min"]), list.sort_button.selected, list.dir_toggle.descending])
	hud.popup().close()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	TestFixtures.check(res, "closing the Contract window frees its content",
		not is_instance_valid(viewer), "valid %s" % is_instance_valid(viewer))
	var again: ContractViewer = await GuiFixtures.open_contracts(host, hud)
	var picks: Dictionary = {} if again == null else again.list().filter_panel.filter()
	var again_key: int = -1 if again == null else again.list().sort_button.selected
	var again_descending: bool = again != null and again.list().dir_toggle.descending
	TestFixtures.check(res,
		"a fully closed Contract window opens again with its options and ranges reset",
		again != null and picks == first, "filter %s" % str(picks))
	TestFixtures.check(res, "a fully closed Contract window opens again with its sort reset",
		again != null and again_key == first_key and again_descending == first_descending
		and again_key == ContractList.Sort.DIFFICULTY,
		"key %d descending %s" % [again_key, again_descending])
	await GuiFixtures.close(host, hud)
	_fresh()


#A pick left on its cap follows a new posting past it; a pick the player moved holds.
static func _case_filter_caps_follow(res: Dictionary, host: Node) -> void:
	_fresh()
	GuiFixtures.fill_board()
	var held: ContractView = GameState.contracts.pop_back()
	for view: ContractView in GameState.contracts:
		view.reward = mini(view.reward, 300)
	GameState.contracts[0].reward = 300
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var panel: ContractFilterPanel = viewer.list().filter_panel
	var opened: int = int(panel.filter()["reward_max"])
	held.reward = 517
	held.status = GuiTypes.ContractStatus.AVAILABLE
	GameState.contracts.append(held)
	GameState.contracts_changed.emit()
	await host.get_tree().process_frame
	var after: int = int(panel.filter()["reward_max"])
	TestFixtures.check(res, "a 517 N posting past the 300 N reward cap is listed after the rebuild",
		opened == 300 and after == 517 and viewer.list().has_id(held.entry_id),
		"opened %d after %d listed %s" % [opened, after, viewer.list().has_id(held.entry_id)])
	_set_rule(viewer, "reward_max", 200)
	held.reward = 640
	GameState.contracts_changed.emit()
	await host.get_tree().process_frame
	var moved: int = int(panel.filter()["reward_max"])
	TestFixtures.check(res, "a reward pick moved to 200 N stays 200 N when the cap rises",
		moved == 200 and not viewer.list().has_id(held.entry_id), "reward max %d" % moved)
	viewer.queue_free()
	_fresh()


#Difficulty caps off the 0.5 grid, the difficulty floor and the distance cap follow new postings too.
static func _case_filter_caps_grid(res: Dictionary, host: Node) -> void:
	_fresh()
	GuiFixtures.fill_board()
	var high: ContractView = GameState.contracts.pop_back()
	var low: ContractView = GameState.contracts.pop_back()
	for view: ContractView in GameState.contracts:
		view.difficulty = clampf(view.difficulty, 1.2, 3.2)
		view.distance_km = mini(view.distance_km, 40)
	GameState.contracts[0].difficulty = 3.2
	GameState.contracts[0].distance_km = 40
	GameState.contracts[1].difficulty = 1.2
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var panel: ContractFilterPanel = viewer.list().filter_panel
	var opened: Dictionary = panel.filter()
	for view: ContractView in [high, low]:
		view.status = GuiTypes.ContractStatus.AVAILABLE
		view.reward = GameState.contracts[0].reward
	high.difficulty = 4.4
	high.distance_km = 90
	GameState.contracts.append(high)
	GameState.contracts_changed.emit()
	await host.get_tree().process_frame
	var raised: Dictionary = panel.filter()
	TestFixtures.check(res, "a difficulty max on the grid point of a 3.2 cap follows a 4.4 posting",
		float(raised["difficulty_max"]) >= 4.4 and viewer.list().has_id(high.entry_id),
		"opened %.2f after %.2f listed %s" % [float(opened["difficulty_max"]), float(raised["difficulty_max"]),
			viewer.list().has_id(high.entry_id)])
	TestFixtures.check(res, "a distance pick on its 40 km cap follows a 90 km posting",
		int(opened["max_distance"]) == 40 and int(raised["max_distance"]) == 90,
		"opened %d after %d" % [int(opened["max_distance"]), int(raised["max_distance"])])
	low.difficulty = 0.7
	GameState.contracts.append(low)
	GameState.contracts_changed.emit()
	await host.get_tree().process_frame
	var lowered: float = float(panel.filter()["difficulty_min"])
	TestFixtures.check(res, "a difficulty min on its 1.2 floor follows a 0.7 posting",
		lowered <= 0.7 and viewer.list().has_id(low.entry_id),
		"opened %.2f after %.2f listed %s" % [float(opened["difficulty_min"]), lowered,
			viewer.list().has_id(low.entry_id)])
	_set_rule(viewer, "difficulty_max", 2.0)
	high.difficulty = 4.9
	GameState.contracts_changed.emit()
	await host.get_tree().process_frame
	var moved: float = float(panel.filter()["difficulty_max"])
	TestFixtures.check(res, "a difficulty max moved to 2.0 stays 2.0 when the cap rises",
		is_equal_approx(moved, 2.0) and not viewer.list().has_id(high.entry_id), "difficulty max %.2f" % moved)
	viewer.queue_free()
	_fresh()


#The picks reset once the Dispatch window is fully closed.
static func _case_reopen_dispatch(res: Dictionary, host: Node) -> void:
	_fresh()
	GuiFixtures.fill_board()
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await host.get_tree().process_frame
	var viewer: ContractViewer = await GuiFixtures.open_contracts(host, hud)
	if viewer == null:
		TestFixtures.check(res, "the Contract window opens for the Dispatch reopen case", false, "viewer null")
		await GuiFixtures.close(host, hud)
		_fresh()
		return
	var list: ContractList = viewer.list()
	_set_rule(viewer, "show_completed", true)
	list.sort_button.pick(ContractList.Sort.VALUE)
	list.dir_toggle.toggle()
	await host.get_tree().process_frame
	var held_filter: Dictionary = list.filter_panel.filter()
	var held_key: int = list.sort_button.selected
	var held_descending: bool = list.dir_toggle.descending
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = null
	if view != null:
		window = await _open_window(viewer, view, host)
	TestFixtures.check(res, "Accept opens the Dispatch window inside the open Contract window",
		window != null and viewer.window().is_open() and window.roster_panel().row_count() > 1,
		"window %s rows %d" % [window != null, window.roster_panel().row_count() if window != null else -1])
	if window == null:
		await GuiFixtures.close(host, hud)
		_fresh()
		return
	var roster: DispatchRoster = window.roster_panel()
	var first_key: int = roster.sort_button.selected
	var first_descending: bool = roster.dir_toggle.descending
	var first_order: Array[int] = roster.shown_uids()
	var first_rows: int = roster.row_count()
	roster.sort_button.pick(DispatchRoster.Sort.NAME)
	roster.dir_toggle.toggle()
	await host.get_tree().process_frame
	var merc_names: Dictionary = {}
	for merc: MercenaryData in GameState.mercs:
		merc_names[merc.merc_uid] = merc.merc_name
	var expected_order: Array[int] = first_order.duplicate()
	var by_name_desc: bool = roster.dir_toggle.descending
	expected_order.sort_custom(func(a: int, b: int) -> bool:
		var left: String = String(merc_names.get(a, ""))
		var right: String = String(merc_names.get(b, ""))
		if left == right:
			return false
		return left > right if by_name_desc else left < right)
	TestFixtures.check(res, "the Dispatch roster picks under test moved",
		roster.sort_button.selected == DispatchRoster.Sort.NAME and roster.sort_button.selected != first_key
		and roster.dir_toggle.descending != first_descending and roster.shown_uids() == expected_order,
		"key %d descending %s got %s expected %s" % [roster.sort_button.selected, roster.dir_toggle.descending,
		str(roster.shown_uids()), str(expected_order)])
	viewer.window().close()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	TestFixtures.check(res, "closing the Dispatch window frees its content while the Contract window stays open",
		not is_instance_valid(window) and is_instance_valid(viewer) and hud.popup().current() == viewer,
		"window valid %s viewer valid %s" % [is_instance_valid(window), is_instance_valid(viewer)])
	var again: DispatchWindow = await _open_window(viewer, view, host)
	var again_roster: DispatchRoster = null if again == null else again.roster_panel()
	TestFixtures.check(res, "a fully closed Dispatch window opens again with its roster sort reset",
		again_roster != null and again_roster.sort_button.selected == first_key
		and again_roster.dir_toggle.descending == first_descending and first_key == DispatchRoster.Sort.BEST
		and first_descending and again_roster.row_count() == first_rows
		and again_roster.shown_uids() == first_order,
		"key %d descending %s rows %d of %d" % [again_roster.sort_button.selected if again_roster != null else -1,
		again_roster != null and again_roster.dir_toggle.descending,
		again_roster.row_count() if again_roster != null else -1, first_rows])
	TestFixtures.check(res, "the Contract window picks hold while its Dispatch window closes and opens again",
		list.filter_panel.filter() == held_filter and list.sort_button.selected == held_key
		and list.dir_toggle.descending == held_descending,
		"filter %s key %d descending %s" % [str(list.filter_panel.filter()), list.sort_button.selected,
		list.dir_toggle.descending])
	await GuiFixtures.close(host, hud)
	_fresh()


static func _case_detail(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	viewer.select_entry(view.entry_id)
	await host.get_tree().process_frame
	var buttons: DecisionButtons = viewer.detail().decisions()
	TestFixtures.check(res, "an open posting offers Accept and Reject only",
		buttons.accept_button.visible and buttons.reject_button.visible
		and not buttons.cancel_button.visible,
		"accept %s reject %s cancel %s" % [buttons.accept_button.visible,
		buttons.reject_button.visible, buttons.cancel_button.visible])
	var counter: MercCount = viewer.detail().counter()
	TestFixtures.check(res, "the merc count reads the posting band",
		counter.required == view.merc_min and counter.allowed == view.merc_max,
		"%d of %d wanted %d of %d" % [counter.required, counter.allowed, view.merc_min,
		view.merc_max])
	var wanted: Array[int] = [view.recommended_knowledges.size(), view.recommended_tools.size(),
		view.recommended_traditions.size()]
	var got: Array[int] = [viewer.detail().list(0).row_count(),
		viewer.detail().list(1).row_count(), viewer.detail().list(2).row_count()]
	TestFixtures.check(res, "the three recommended blocks list every entry", got == wanted,
		"got %s wanted %s" % [str(got), str(wanted)])
	var card: StatCard = viewer.detail().card(ContractDetail.CARD_URGENCY)
	TestFixtures.check(res, "the urgency card carries the urgency colour",
		card.accent_color() == GuiTypes.urgency_color(view.urgency),
		"urgency %d colour %s" % [view.urgency, str(card.accent_color())])
	TestFixtures.check(res, "the issuer block names the issuer type",
		viewer.detail().issuer_type_box.value_text() == ContractDetail.issuer_kind_text(view),
		"type %s" % viewer.detail().issuer_type_box.value_text())
	TestFixtures.check(res, "the detail panel level badge ignores mouse input",
		viewer.detail().badge().mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"filter %d" % viewer.detail().badge().mouse_filter)
	TestFixtures.check(res, "an open posting shows its expiry",
		viewer.detail().date_line().begins_with("Expires in"),
		"dates %s" % viewer.detail().date_line())
	viewer.queue_free()


static func _case_reject(res: Dictionary, host: Node) -> void:
	_fresh()
	GuiFixtures.fill_board()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	viewer.select_entry(view.entry_id)
	await host.get_tree().process_frame
	var before: int = viewer.list().row_count()
	viewer.detail().decisions().reject_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Reject asks in red before it removes the posting",
		viewer.confirm().visible and viewer.confirm().title == "Are you sure?"
		and viewer.confirm().severity() == ConfirmDialog.Severity.RED,
		"title %s severity %d" % [viewer.confirm().title, viewer.confirm().severity()])
	viewer.confirm().press(1)
	await host.get_tree().process_frame
	var kept: ContractView = _view_by_id(view.entry_id)
	TestFixtures.check(res, "a rejected posting leaves the board",
		kept == null and not viewer.list().has_id(view.entry_id),
		"status %d" % (kept.status if kept != null else -1))
	TestFixtures.check(res, "the board loses one row",
		viewer.list().row_count() == before - 1,
		"rows %d of %d" % [viewer.list().row_count(), before - 1])
	TestFixtures.check(res, "the selection moves to another row",
		viewer.selected() != null and viewer.selected().entry_id != view.entry_id,
		"selected %d" % viewer.selected_id)
	viewer.queue_free()


#Measured mode_minutes win over the hand-set distance_km, so they are cleared when the distance is pinned. The entry
#keeps no point, so no chained trip is settled and the window reads the km table.
static func _pin_distance(view: ContractView, km: int) -> void:
	var entry: BoardEntry = GameState.board.entry(view.entry_id)
	view.distance_km = km
	view.foot_minutes = -1
	view.foot_back_minutes = -1
	view.foot_failed = false
	entry.mode_minutes = {}
	entry.distance_km = km
	entry.resolved_location = null


#A posting the case builds itself on the open board: a copy of the first board contract with no required roles, a
#fixed team floor and reward, AIR_KM out with no point so every mode prices by the km table, and a deadline every
#mode meets. The bank is set to cover every fare the cases read.
static func _fixed_posting(host: Node) -> ContractView:
	var now: int = CampaignClock.now()
	var data: ContractData = GameState.board.entries[0].contract.duplicate()
	var no_roles: Array[String] = []
	data.required_roles = no_roles
	data.local = false
	data.min_mercs = FIXED_TEAM
	data.max_mercs = FIXED_TEAM
	data.reward_notes = FIXED_REWARD
	var entry: BoardEntry = GameState.board.post(data, now)
	entry.merc_min = FIXED_TEAM
	entry.value = FIXED_REWARD
	entry.deadline_minute = now + FIXED_DAYS * CampaignClock.MINUTES_PER_DAY
	entry.expires_minute = entry.deadline_minute
	entry.distance_km = AIR_KM
	entry.mode_minutes = {}
	entry.resolved_location = null
	GameState.bank_notes = FIXED_BANK
	GameState.refresh_views()
	GameState.contracts_changed.emit()
	await host.get_tree().process_frame
	return _view_by_id(entry.id)


static func _open_window(viewer: ContractViewer, view: ContractView, host: Node) -> DispatchWindow:
	viewer.select_entry(view.entry_id)
	await host.get_tree().process_frame
	viewer.detail().decisions().accept_button.pressed.emit()
	await host.get_tree().process_frame
	return viewer.window().current() as DispatchWindow


#True when the list is not empty and every uid is on a dispatch.
static func _all_busy(uids: Array[int]) -> bool:
	var busy: Array[int] = GameState.busy_uids()
	for uid: int in uids:
		if not busy.has(uid):
			return false
	return not uids.is_empty()


#True when none of the uids is on a dispatch.
static func _none_busy(uids: Array[int]) -> bool:
	var busy: Array[int] = GameState.busy_uids()
	for uid: int in uids:
		if busy.has(uid):
			return false
	return true


#Flips one rule of the list's filter panel and applies the result.
static func _set_rule(viewer: ContractViewer, key: String, value: Variant) -> void:
	var rules: Dictionary = viewer.list().filter_panel.filter()
	rules[key] = value
	viewer.list().filter_panel.set_filter(rules)


#Closes a posting the way the board does and tells the views.
static func _close_entry(entry: BoardEntry, status: String) -> void:
	entry.status = status
	entry.closed_minute = CampaignClock.now()
	if entry.contract != null:
		entry.contract.status = status
	GameState.refresh_views()
	GameState.contracts_changed.emit()


static func _left_button(down: bool) -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	return click


static func _leg_cost(window: DispatchWindow, key: String) -> int:
	return DispatchLogic.travel_cost(GuiTypes.travel_mode(key), window.team_size(),
		window.contract.merc_min, window.contract.distance_km, window.contract.foot_minutes)


#The dispatch window holds campaign time while it is open: paused on Accept, the previous speed restored on Cancel and on free.
static func _case_dispatch_time_hold(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var ticking: bool = TestFixtures.hold_clock()
	TestFixtures.check_time_held(res, "the board with no dispatch window holds no time", false)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await _open_window(viewer, view, host)
	TestFixtures.check_time_held(res, "the open dispatch window pauses time", true, window != null)
	if window != null:
		window.action_bar.cancel_pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "cancelling the dispatch window brings back the old speed",
		not viewer.window().is_open() and not GameState.is_time_held()
		and GameState.clock.speed == ClockRunner.Speed.PLAY,
		"open %s held %s speed %d" % [viewer.window().is_open(), GameState.is_time_held(),
		GameState.clock.speed])
	await _open_window(viewer, view, host)
	var reopened: bool = GameState.is_time_held()
	viewer.queue_free()
	await host.get_tree().process_frame
	TestFixtures.check(res, "freeing the board with the window open brings back the old speed",
		reopened and not GameState.is_time_held() and GameState.clock.speed == ClockRunner.Speed.PLAY,
		"reopened %s held %s speed %d" % [reopened, GameState.is_time_held(), GameState.clock.speed])
	TestFixtures.release_clock(ticking)


static func _case_dispatch_window(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = await _fixed_posting(host)
	var window: DispatchWindow = await _open_window(viewer, view, host)
	TestFixtures.check(res, "Accept opens the dispatch window on the posting",
		viewer.window().is_open() and window != null and window.contract == view,
		"open %s" % viewer.window().is_open())
	TestFixtures.check(res, "the roster lists every free merc",
		window.roster_panel().row_count() == GameState.roster.size(),
		"rows %d of %d" % [window.roster_panel().row_count(), GameState.roster.size()])
	var leader: int = window.roster_panel().row_at(0).merc_uid()
	var placed: bool = window.place(leader, 0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "place fills slot 0 as the leader",
		placed and window.slot_at(0).is_filled() and window.slot_at(0).role() == "Leader"
		and window.slot_at(0).merc_uid() == leader,
		"slot 0 uid %d role %s" % [window.slot_at(0).merc_uid(), window.slot_at(0).role()])
	TestFixtures.check(res, "the filled slot badge ignores mouse input",
		window.slot_at(0).badge().mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"filter %d" % window.slot_at(0).badge().mouse_filter)
	var assigned_row: DispatchRosterItem = GuiFixtures.roster_row(window.roster_panel(), leader)
	TestFixtures.check(res, "a placed merc keeps its roster row",
		window.roster_panel().row_count() == GameState.roster.size()
		and assigned_row != null and assigned_row.is_assigned(),
		"rows %d of %d" % [window.roster_panel().row_count(), GameState.roster.size()])
	TestFixtures.check(res, "an assigned row dims and tags itself",
		assigned_row != null and assigned_row.status_text() == DispatchRosterItem.ASSIGNED_TEXT
		and is_equal_approx(assigned_row.modulate.a, DispatchRosterItem.ASSIGNED_ALPHA),
		"alpha %.2f" % (assigned_row.modulate.a if assigned_row != null else 1.0))
	TestFixtures.check(res, "the roster row badge ignores mouse input",
		assigned_row != null and assigned_row.badge().mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"filter %d" % (assigned_row.badge().mouse_filter if assigned_row != null else -1))
	assigned_row.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "clicking an assigned row frees its slot",
		not window.slot_at(0).is_filled()
		and window.roster_panel().row_count() == GameState.roster.size(),
		"filled %s rows %d" % [window.slot_at(0).is_filled(),
		window.roster_panel().row_count()])
	window.place(leader, 0)
	await host.get_tree().process_frame
	var odds: int = window.current_odds()
	TestFixtures.check(res, "the odds sit inside the estimator band",
		odds >= 1 and odds <= 99, "odds %d" % odds)
	TestFixtures.check(res, "the meter reads the same odds",
		window.action_bar.meter.odds == odds,
		"meter %d of %d" % [window.action_bar.meter.odds, odds])
	await GuiFixtures.ready_team(window, host)
	var on_foot: int = _leg_cost(window, "foot") * 2
	TestFixtures.check(res, "two foot legs cost what DispatchLogic charges",
		window.travel_total() == on_foot,
		"total %d of %d" % [window.travel_total(), on_foot])
	var foot_in_time: bool = Reachability.can_reach(GameState.board.entry(view.entry_id), "foot",
		CampaignClock.now())
	TestFixtures.check(res, "a legal team on foot is ready to go when foot reaches in time",
		window.ready_to_dispatch() == foot_in_time and on_foot <= GameState.bank_notes,
		"ready %s in time %s cost %d bank %d" % [window.ready_to_dispatch(), foot_in_time, on_foot,
		GameState.bank_notes])
	window.pick_travel(0, "airship")
	await host.get_tree().process_frame
	var by_air: int = _leg_cost(window, "airship") + _leg_cost(window, "foot")
	TestFixtures.check(res, "an airship venture reprices the run",
		window.travel_total() == by_air and by_air >= on_foot,
		"total %d of %d" % [window.travel_total(), by_air])
	#The walk home passes at any bank, so readiness follows the airship fare alone.
	TestFixtures.check(res, "readiness follows the bank",
		window.ready_to_dispatch() == (_leg_cost(window, "airship") <= GameState.bank_notes),
		"ready %s cost %d bank %d" % [window.ready_to_dispatch(), _leg_cost(window, "airship"), GameState.bank_notes])
	window.pick_travel(0, "foot")
	window.clear_team()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Clear empties every slot", window.filled_count() == 0,
		"filled %d" % window.filled_count())
	var started: int = Time.get_ticks_msec()
	window.optimize()
	var spent: int = Time.get_ticks_msec() - started
	await host.get_tree().process_frame
	TestFixtures.check(res, "Optimize fills the required slots inside the budget",
		spent < 1500 and window.filled_count() >= view.merc_min,
		"%d ms filled %d of %d" % [spent, window.filled_count(), view.merc_min])
	var data: Dictionary = ContractPreview.preview(view, window.venture_mode,
		window.return_mode, window.team_size())
	var summed: float = float(data["travel_to_hours"]) + float(data["completion_hours"]) \
		+ float(data["return_hours"])
	TestFixtures.check(res, "the preview totals its three legs",
		is_equal_approx(float(data["total_hours"]), summed),
		"total %.2f of %.2f" % [float(data["total_hours"]), summed])
	TestFixtures.check(res, "the preview nets the travel costs off the reward",
		int(data["final_reward"]) == view.reward - int(data["travel_cost"]),
		"final %d reward %d cost %d" % [int(data["final_reward"]), view.reward,
		int(data["travel_cost"])])
	viewer.window().close()
	await host.get_tree().process_frame
	viewer.queue_free()


#The expected roster price: the chance of a lineup in slot order, slot 0 leading, each member on its slot's role.
static func _lineup_chance(window: DispatchWindow, lineup: Array[int]) -> float:
	var members: Array[int] = []
	var roles: Dictionary = {}
	for i: int in lineup.size():
		if lineup[i] != 0:
			members.append(lineup[i])
			roles[lineup[i]] = window.roles[i]
	return OddsEstimator.chance(window.model, members, lineup[0] if lineup[0] != 0 else -1, roles)


#Rows whose stars differ from the odds of the lineup the window prices them in.
static func _off_rows(window: DispatchWindow, slot: int) -> Array[int]:
	var off: Array[int] = []
	var roster: DispatchRoster = window.roster_panel()
	for i: int in roster.row_count():
		var row: DispatchRosterItem = roster.row_at(i)
		var lineup: Array[int] = []
		lineup.assign(window.team)
		if not lineup.has(row.merc_uid()):
			lineup[slot] = row.merc_uid()
		var want: float = MatchScore.odds_stars(_lineup_chance(window, lineup))
		if not is_equal_approx(row.stars_value(), want):
			off.append(row.merc_uid())
	return off


#A two slot posting whose first step rolls on the leader: a roster row is priced in the next open slot, so one merc
#reads differently as the leader than behind another leader, and a full team prices a free merc in the last slot.
static func _case_dispatch_fit(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	if view == null:
		TestFixtures.check(res, "the board lists an open posting for the fit case", false, "none")
		viewer.queue_free()
		return
	TestFixtures.add_mercs(3, 5)
	view.contract = ContractFixtures.timeline_contract(OddsTests.TIMELINE_LEADER)
	view.contract.contract_level = 1
	view.contract.difficulty = 1.0
	view.merc_min = 1
	view.merc_max = 2
	var window: DispatchWindow = await GuiFixtures.spawn_window(view, host)
	var roster: DispatchRoster = window.roster_panel()
	var uids: Array[int] = roster.shown_uids()
	var mover: int = 0
	var lead: int = 0
	var alone: float = 0.0
	var behind: float = 0.0
	for x: int in uids:
		var solo: Array[int] = [x, 0]
		var as_leader: float = MatchScore.odds_stars(_lineup_chance(window, solo))
		for y: int in uids:
			var pair: Array[int] = [y, x]
			var stars: float = MatchScore.odds_stars(_lineup_chance(window, pair))
			if y != x and absf(stars - as_leader) > absf(behind - alone) + 0.25:
				mover = x
				lead = y
				alone = as_leader
				behind = stars
	var open_row: DispatchRosterItem = GuiFixtures.roster_row(roster, mover)
	var open_stars: float = open_row.stars_value() if open_row != null else -1.0
	var open_tip: String = open_row.tooltip_text if open_row != null else ""
	var off_open: Array[int] = _off_rows(window, 0)
	window.place(lead, 0)
	await host.get_tree().process_frame
	var led_row: DispatchRosterItem = GuiFixtures.roster_row(roster, mover)
	var led_stars: float = led_row.stars_value() if led_row != null else -1.0
	var led_tip: String = led_row.tooltip_text if led_row != null else ""
	var off_led: Array[int] = _off_rows(window, 1)
	var led_pair: Array[int] = [lead, mover]
	var led_pct: int = roundi(_lineup_chance(window, led_pair) * 100.0)
	TestFixtures.check(res, "a roster star prices the merc as leader while slot 0 is open and as support behind a leader",
		mover != 0 and is_equal_approx(open_stars, alone) and is_equal_approx(led_stars, behind)
			and not is_equal_approx(open_stars, led_stars),
		"merc %d leader %d open %.1f of %.1f led %.1f of %.1f" % [mover, lead, open_stars, alone, led_stars, behind])
	TestFixtures.check(res, "every roster star is the odds of the team with the merc in the next open slot",
		off_open.is_empty() and off_led.is_empty() and roster.row_count() == uids.size(),
		"off open %s off led %s" % [off_open, off_led])
	TestFixtures.check(res, "the roster tooltip names the odds and the slot role priced",
		open_tip.ends_with("odds as %s" % ContractResultData.ROLE_LEADER)
			and led_tip.ends_with("%d%% odds as %s" % [led_pct, DispatchWindow.SUPPORT_ROLE]),
		"open '%s' led '%s' pct %d" % [open_tip.replace("\n", " | "), led_tip.replace("\n", " | "), led_pct])
	window.place(mover, 1)
	await host.get_tree().process_frame
	var off_full: Array[int] = _off_rows(window, 1)
	var team_stars: float = MatchScore.odds_stars(_lineup_chance(window, window.team))
	var placed_row: DispatchRosterItem = GuiFixtures.roster_row(roster, mover)
	TestFixtures.check(res, "a full team prices a free merc in place of the last slot's holder",
		off_full.is_empty() and window._first_empty_slot() == -1, "off %s" % [off_full])
	var free_row: DispatchRosterItem = roster.first_free_row()
	var before: Array = window.team.duplicate()
	window._on_roster_picked(free_row.merc_uid())
	var shake_a: TeamSlot = window.slot_at(0)
	var shake_b: TeamSlot = window.slot_at(1)
	TestFixtures.check(res, "a click on a free merc with every slot full shakes the filled slots red",
		shake_a.is_rejecting() and shake_b.is_rejecting()
		and shake_a.ring_state() == TeamSlot.Ring.REJECT and shake_b.ring_state() == TeamSlot.Ring.REJECT
		and shake_a.ring_color() == TeamSlot.REJECT_RING and shake_b.ring_color() == TeamSlot.REJECT_RING
		and shake_a.shake_offset() == QuantityStepper.SHAKE_STEPS[0] and window.team == before,
		"state %s %s offset %.1f" % [shake_a.ring_state(), shake_b.ring_state(), shake_a.shake_offset()])
	shake_a.step_reject(TeamSlot.REJECT_SECONDS)
	shake_b.step_reject(TeamSlot.REJECT_SECONDS)
	TestFixtures.check(res, "the slot ring and shake end with the reject",
		not shake_a.is_rejecting() and not shake_b.is_rejecting()
		and shake_a.ring_state() == TeamSlot.Ring.LEADER and shake_b.ring_state() == TeamSlot.Ring.FILLED
		and shake_a.shake_offset() == 0.0 and shake_b.shake_offset() == 0.0,
		"state %s %s" % [shake_a.ring_state(), shake_b.ring_state()])
	var bare := TeamSlot.new()
	bare.reject()
	TestFixtures.check(res, "an empty slot never shakes", not bare.is_rejecting(), "rejecting")
	bare.free()
	TestFixtures.check(res, "every filled slot shows the odds stars of the team, and a placed row reads the same",
		is_equal_approx(window.slot_at(0).stars_value(), team_stars)
			and is_equal_approx(window.slot_at(1).stars_value(), team_stars)
			and placed_row != null and is_equal_approx(placed_row.stars_value(), team_stars),
		"slots %.1f %.1f row %.1f team %.1f" % [window.slot_at(0).stars_value(), window.slot_at(1).stars_value(),
			placed_row.stars_value() if placed_row != null else -1.0, team_stars])
	window.queue_free()
	var driver_roles: Array[String] = ["Driver"]
	view.contract = ContractFixtures.timeline_contract(OddsTests.TIMELINE_DRIVER)
	view.contract.roles = driver_roles
	var driven: DispatchWindow = await GuiFixtures.spawn_window(view, host)
	var pool: Array[int] = driven.roster_panel().shown_uids()
	var tip: String = ""
	var off_roles: Array[int] = [-1]
	if pool.size() >= 2:
		driven.place(pool[0], 0)
		driven.place(pool[1], 1)
		driven.set_role(1, "Driver")
		await host.get_tree().process_frame
		off_roles = _off_rows(driven, 1)
		var held: DispatchRosterItem = GuiFixtures.roster_row(driven.roster_panel(), pool[1])
		tip = held.tooltip_text if held != null else ""
	TestFixtures.check(res, "a role change reprices the roster rows in that role",
		off_roles.is_empty() and tip.ends_with("odds as Driver"),
		"off %s tip '%s'" % [off_roles, tip.replace("\n", " | ")])
	driven.queue_free()
	await host.get_tree().process_frame
	viewer.queue_free()


#The Hire tile as the last module of the dispatch roster scroll, one hiring window at a time, and a hire lists at once.
static func _case_dispatch_hire(res: Dictionary, host: Node) -> void:
	_fresh()
	TestFixtures.add_mercs(DISPATCH_FIT_ROSTER - GameState.mercs.size())
	PromotionsManager.reset()
	GuiFixtures.seed_applicants(3)
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await _open_window(viewer, view, host)
	if window == null:
		TestFixtures.check(res, "Accept opens a dispatch window for the hire case", false, "none")
		viewer.queue_free()
		return
	var roster: DispatchRoster = window.roster_panel()
	var tile: HireButton = roster.hire_button()
	var column: Node = roster.items()
	TestFixtures.check(res, "the Hire tile is the last module inside the dispatch roster scroll",
		tile != null and tile.get_parent() == column and tile.get_index() == column.get_child_count() - 1
			and roster.row_count() == window.candidates.size()
			and roster.first_free_row() != null,
		"index %d of %d rows %d of %d" % [tile.get_index() if tile != null else -1, column.get_child_count(),
			roster.row_count(), window.candidates.size()])
	var started: int = Time.get_ticks_usec()
	roster.rebuild()
	var spent: int = Time.get_ticks_usec() - started
	TestFixtures.check(res, "a dispatch roster rebuild stays under 100 ms",
		spent < 100000, "%d us over %d rows" % [spent, roster.row_count()])
	tile.pressed.emit()
	await host.get_tree().process_frame
	var popup: ViewerPopup = window.popup()
	var finance: FinanceViewer = null
	if popup != null:
		finance = popup.current() as FinanceViewer
	TestFixtures.check(res, "a Hire press opens the hiring window over the dispatch window",
		finance != null and finance.hiring_only and GuiFrameStack.top() == popup,
		"finance %s top %s" % [str(finance != null), str(GuiFrameStack.top())])
	await host.get_tree().process_frame
	var page: HiringTab = null
	if finance != null:
		page = finance.page(FinanceViewer.HIRING_KEY) as HiringTab
	TestFixtures.check(res, "the dispatch hiring page rates applicants against the dispatch contract",
		page != null and page.has_fit_contract() and page.fit_contract_of() == view.contract,
		"page %s" % str(page))
	var ids: Array[int] = page.card_ids() if page != null else []
	var rows: Array[Dictionary] = ApplicantGenerator.standing_for(view.contract)
	var off: String = ""
	var differs: bool = false
	var wants: Dictionary = {}
	var shown: Dictionary = {}
	for id: int in ids:
		var applicant: ApplicantData = PromotionsManager.applicant_of(id)
		var card: ApplicantCard = page.card_of(id)
		if applicant == null or card == null:
			off = str(id)
			continue
		var want: float = PromotionsManager.fit_for(applicant, rows)
		wants[id] = want
		shown[id] = card.shown_fit()
		if absf(card.shown_fit() - want) > 0.01:
			off = str(id)
		differs = differs or absf(want - applicant.fit) > 0.01
	TestFixtures.check(res, "every dispatch hiring card shows the single-contract fit",
		not ids.is_empty() and off == "", "cards %d off '%s'" % [ids.size(), off])
	var again: Array[Dictionary] = ApplicantGenerator.standing_for(view.contract)
	var walk: String = ""
	for i: int in range(ids.size() - 1, -1, -1):
		if walk == "" and wants.has(ids[i]):
			var got: float = PromotionsManager.fit_for(PromotionsManager.applicant_of(ids[i]), again)
			if absf(got - float(wants[ids[i]])) > 0.01:
				walk = "id %d want %.1f got %.1f" % [ids[i], float(wants[ids[i]]), got]
	TestFixtures.check(res, "two single-contract standings on one contract rate every applicant alike", walk == "", walk)
	if page != null:
		page.refresh()
	await host.get_tree().process_frame
	var drifted: String = ""
	for id: int in shown:
		if drifted == "" and (page.card_of(id) == null or absf(page.card_of(id).shown_fit() - float(shown[id])) > 0.01):
			drifted = "id %d" % id
	TestFixtures.check(res, "a hiring page refresh keeps every card's fit", drifted == "", "moved '%s'" % drifted)
	if differs:
		TestFixtures.check(res, "the single-contract fit is computed, not the stored mean", true, "")
	else:
		var sample: ApplicantData = PromotionsManager.applicant_of(ids[0]) if not ids.is_empty() else null
		var empty: Array[Dictionary] = []
		TestFixtures.check(res, "the single-contract standing holds one row and falls back to the stored fit without rows",
			sample != null and rows.size() == 1 and is_equal_approx(PromotionsManager.fit_for(sample, empty),
				sample.fit), "rows %d sample %s" % [rows.size(), str(sample)])
	tile.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a second Hire press opens no second window",
		window.popup() == popup and GuiFrameStack.top() == popup, "popup %s" % str(window.popup()))
	if popup != null:
		popup.close()
		await host.get_tree().process_frame
	TestFixtures.check(res, "the dispatch window forgets the hiring window once it closes",
		window.popup() == null, "popup %s" % str(window.popup()))
	var leader: int = roster.row_at(0).merc_uid()
	window.place(leader, 0)
	await host.get_tree().process_frame
	var before: int = roster.row_count()
	var hired: Array[MercenaryData] = TestFixtures.add_mercs(1)
	await host.get_tree().process_frame
	var uid: int = hired[0].merc_uid if not hired.is_empty() else 0
	TestFixtures.check(res, "a merc hired while the window is open joins the roster and the picks stay",
		roster.row_count() == before + 1 and roster.shown_uids().has(uid) and window.team[0] == leader
			and tile.get_index() == column.get_child_count() - 1,
		"rows %d of %d uid %d slot 0 %d of %d" % [roster.row_count(), before + 1, uid, window.team[0], leader])
	PromotionsManager.reset()
	viewer.window().close()
	await host.get_tree().process_frame
	viewer.queue_free()


#A merc back from a contract and resting is listed after the candidates, tagged, and cannot be picked.
static func _case_dispatch_resting(res: Dictionary, host: Node) -> void:
	_fresh()
	TestFixtures.add_mercs(DISPATCH_FIT_ROSTER - GameState.mercs.size())
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	var resting_uid: int = GameState.roster[0].uid
	var merc: MercenaryData = GameState.merc_by_uid(resting_uid)
	merc.rest_lockout_kind = RestSystem.KIND_RESPITE
	merc.rest_lockout_start = CampaignClock.now()
	merc.rest_lockout_until = CampaignClock.now() + CampaignClock.MINUTES_PER_DAY
	GameState.refresh_views()
	var window: DispatchWindow = await _open_window(viewer, view, host)
	if window == null:
		TestFixtures.check(res, "Accept opens a dispatch window for the resting case", false, "none")
		viewer.queue_free()
		return
	var roster: DispatchRoster = window.roster_panel()
	var row: DispatchRosterItem = roster.resting_row_at(0)
	var column: VBoxContainer = roster.items()
	TestFixtures.check(res, "a resting merc is listed after the candidates and out of their count",
		row != null and roster.shown_resting_uids() == [resting_uid]
			and not roster.shown_uids().has(resting_uid) and roster.row_count() == window.candidates.size()
			and row.get_index() == roster.row_count() and roster.row_count() == GameState.roster.size() - 1,
		"resting %s rows %d candidates %d" % [str(roster.shown_resting_uids()), roster.row_count(),
		window.candidates.size()])
	TestFixtures.check(res, "a resting row reads RESTING, hides its stars and dims",
		row != null and row.status_text() == DispatchRosterItem.RESTING_TEXT and row.rest_text() != ""
			and row.rest_panel.visible and not row.stars.visible and row.modulate.a == 1.0
			and row.portrait.modulate.a < 1.0 and row.text_column.modulate.a < 1.0
			and row.rest_panel.modulate.a == 1.0,
		"text '%s' rest '%s'" % [row.status_text() if row != null else "", row.rest_text() if row != null else ""])
	await host.get_tree().process_frame
	TestFixtures.check(res, "the rest band sits under the state band",
		row != null and row.rest_panel.position.y >= row.status_panel.position.y + row.status_panel.size.y - 0.5,
		"rest %s state %s" % [str(row.rest_panel.position) if row != null else "",
		str(row.status_panel.position) if row != null else ""])
	var seated: int = window.team_uids().size()
	if row != null:
		row.pressed.emit()
		await host.get_tree().process_frame
	TestFixtures.check(res, "pressing a resting row seats nobody",
		window.team_uids().size() == seated and row != null and row._get_drag_data(Vector2.ZERO) == null,
		"team %d of %d" % [window.team_uids().size(), seated])
	TestFixtures.check(res, "the Hire tile stays the last child under the resting rows",
		roster.hire_button().get_parent() == column
			and roster.hire_button().get_index() == column.get_child_count() - 1,
		"index %d of %d" % [roster.hire_button().get_index(), column.get_child_count()])
	viewer.window().close()
	await host.get_tree().process_frame
	viewer.queue_free()


#The time-left band on a resting row follows the rest completed: red at 0 percent, green from 90 percent.
static func _case_rest_band_color(res: Dictionary, host: Node) -> void:
	_fresh()
	TestFixtures.add_mercs(1)
	GameState.refresh_views()
	var row: DispatchRosterItem = DispatchRoster.ROW_SCENE.instantiate()
	host.add_child(row)
	await host.get_tree().process_frame
	row.set_merc(GameState.roster[0], 0.0, false, "")
	var cases: Array = [[1.0, GuiColors.RAMP_RED], [0.55, GuiColors.RAMP_YELLOW], [0.1, GuiColors.RAMP_GREEN],
		[0.0, GuiColors.RAMP_GREEN], [-1.0, GuiColors.ramp_color(GuiTypes.BADGE_UNKNOWN_FRACTION)]]
	for entry: Array in cases:
		var fraction: float = entry[0]
		var want: Color = entry[1]
		row.set_resting(24.0, fraction)
		var shown: Color = row.rest_label.get_theme_color("font_color")
		TestFixtures.check(res, "rest band color at fraction left %s" % str(fraction),
			DispatchRosterItem.rest_color(fraction).is_equal_approx(want) and shown.is_equal_approx(want),
			"got %s want %s" % [str(shown), str(want)])
	row.set_resting(0.0, 0.5)
	TestFixtures.check(res, "a rest with no time left shows no time band",
		row.rest_text() == "" and not row.rest_panel.visible and row.status_text() == DispatchRosterItem.RESTING_TEXT,
		"text '%s' visible %s" % [row.rest_text(), str(row.rest_panel.visible)])
	row.queue_free()
	await host.get_tree().process_frame


#Part hours on both foot legs: each shown leg, the recap span and the total days agree.
static func _check_span_totals(res: Dictionary) -> void:
	var view: ContractView = ContractView.new()
	view.foot_minutes = 18876
	view.foot_back_minutes = 18876
	view.completion_hours = 1
	var foot: Dictionary = {"key": Reachability.FOOT}
	var data: Dictionary = ContractPreview.preview(view, foot, foot, 1)
	var legs: Array[String] = [ContractPreview.days_text(float(data["travel_to_hours"])),
		ContractPreview.days_text(float(data["completion_hours"])),
		ContractPreview.days_text(float(data["return_hours"]))]
	var span: String = ContractPreview.days_text(ContractPreview.shown_hours(view, foot, foot))
	TestFixtures.check(res, "part hour legs, the recap span and the total days agree",
		legs == ["13 Days, 3 Hours", "0 Days, 1 Hour", "13 Days, 3 Hours"] and span == "26 Days, 7 Hours"
		and int(data["total_days"]) == 27, "legs %s span %s days %s" % [legs, span, data["total_days"]])


#The eight preview rows off a standalone ContractPreview instance, not the live window, so
#the reward-below-cost and reward-above-cost scenarios stay exact and do not depend on the seed.
static func _case_preview_rows(res: Dictionary, host: Node) -> void:
	_fresh()
	TestFixtures.check(res, "days_text formats instant, hours and mixed spans",
		ContractPreview.days_text(0.0) == "Instant"
		and ContractPreview.days_text(10.0) == "0 Days, 10 Hours"
		and ContractPreview.days_text(48.0) == "2 Days, 0 Hours"
		and ContractPreview.days_text(38.4) == "1 Day, 15 Hours"
		and ContractPreview.days_text(25.0) == "1 Day, 1 Hour",
		"got %s / %s / %s / %s / %s" % [ContractPreview.days_text(0.0), ContractPreview.days_text(10.0),
		ContractPreview.days_text(48.0), ContractPreview.days_text(38.4), ContractPreview.days_text(25.0)])
	_check_span_totals(res)
	var preview_scene: PackedScene = preload("res://Scenes/GUI/Contracts/ContractPreview.tscn")
	var preview: ContractPreview = preview_scene.instantiate()
	host.add_child(preview)
	await host.get_tree().process_frame
	var order: Array[String] = ["TravelTo", "Completion", "Return", "TotalDays", "TravelCosts",
		"FinalReward", "MercBonus", "GuildCut"]
	var names: Array[String] = []
	for r: InfoField in preview.rows():
		names.append(String(r.name))
	TestFixtures.check(res, "eight preview rows exist in order",
		preview.row_count() == 8 and names == order, "names %s" % [names])
	var good_view: ContractView = ContractView.new()
	good_view.reward = 1000
	good_view.distance_km = 48
	good_view.merc_min = 1
	good_view.completion_hours = 10
	var foot: Dictionary = GuiTypes.travel_mode("foot")
	var good_data: Dictionary = ContractPreview.preview(good_view, foot, foot, 1)
	preview.set_preview(good_data)
	var cost_row: InfoField = preview.row("TravelCosts")
	TestFixtures.check(res, "the travel cost row reads a red negative with the glyph lit",
		cost_row.value_text() == "-%d" % int(good_data["travel_cost"])
		and cost_row.value_label.get_theme_color("font_color") == GuiColors.RED
		and cost_row.note_icon.visible,
		"value %s color %s glyph %s" % [cost_row.value_text(),
		cost_row.value_label.get_theme_color("font_color"), cost_row.note_icon.visible])
	var bonus_row: InfoField = preview.row("MercBonus")
	TestFixtures.check(res, "the bonus caption carries the live percent, 0 by default",
		bonus_row.caption == "Mercenary Bonus (0%)" and int(good_data["bonus_pct"]) == 0,
		"caption '%s'" % bonus_row.caption)
	TestFixtures.check(res, "a positive run tints reward green and the bonus blue at 0 percent",
		int(good_data["final_reward"]) > 0
		and preview.row("FinalReward").value_label.get_theme_color("font_color") == GuiColors.GREEN
		and bonus_row.value_label.get_theme_color("font_color") == GuiColors.SKY,
		"final %d reward_color %s bonus_color %s" % [int(good_data["final_reward"]),
		preview.row("FinalReward").value_label.get_theme_color("font_color"),
		bonus_row.value_label.get_theme_color("font_color")])
	var poor_view: ContractView = ContractView.new()
	poor_view.reward = 1
	poor_view.distance_km = 48
	poor_view.merc_min = 1
	poor_view.completion_hours = 0
	var teleport: Dictionary = GuiTypes.travel_mode("teleport")
	var poor_data: Dictionary = ContractPreview.preview(poor_view, teleport, teleport, 1)
	preview.set_preview(poor_data)
	TestFixtures.check(res, "a losing run hands the whole loss to the guild",
		int(poor_data["final_reward"]) < 0
		and int(poor_data["guild_cut"]) == int(poor_data["final_reward"])
		and int(poor_data["merc_bonus"]) == 0,
		"final %d bonus %d cut %d" % [int(poor_data["final_reward"]), int(poor_data["merc_bonus"]),
		int(poor_data["guild_cut"])])
	TestFixtures.check(res, "the losing run tints final reward and guild cut red",
		preview.row("FinalReward").value_label.get_theme_color("font_color") == GuiColors.RED
		and preview.row("GuildCut").value_label.get_theme_color("font_color") == GuiColors.RED,
		"reward %s cut %s" % [preview.row("FinalReward").value_label.get_theme_color("font_color"),
		preview.row("GuildCut").value_label.get_theme_color("font_color")])
	BenefitsManager.set_benefit("contract", BONUS_PCT)
	var paid_data: Dictionary = ContractPreview.preview(good_view, foot, foot, 1)
	preview.set_preview(paid_data)
	var paid_bonus: int = floori(good_view.reward * BONUS_PCT / 100.0)
	TestFixtures.check(res, "a live 10 percent bonus comes off the full reward, not the final one",
		int(paid_data["bonus_pct"]) == BONUS_PCT and int(paid_data["merc_bonus"]) == paid_bonus
		and int(paid_data["guild_cut"]) == int(paid_data["final_reward"]) - paid_bonus,
		"pct %d bonus %d of %d cut %d" % [int(paid_data["bonus_pct"]), int(paid_data["merc_bonus"]),
		paid_bonus, int(paid_data["guild_cut"])])
	TestFixtures.check(res, "a paid bonus names its percent and reads in yellow",
		bonus_row.caption == "Mercenary Bonus (%d%%)" % BONUS_PCT
		and bonus_row.value_label.get_theme_color("font_color") == GuiColors.RAMP_YELLOW,
		"caption '%s' color %s" % [bonus_row.caption,
		bonus_row.value_label.get_theme_color("font_color")])
	BenefitsManager.reset()
	preview.queue_free()


#The summary meta line for the first open contract, off a standalone ContractSummary.
static func _case_summary_meta(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var summary_scene: PackedScene = preload("res://Scenes/GUI/Contracts/ContractSummary.tscn")
	var summary: ContractSummary = summary_scene.instantiate()
	host.add_child(summary)
	summary.set_contract(view)
	await host.get_tree().process_frame
	var expected: Array[String] = [view.type, "%d km" % view.distance_km,
		"Deadline " + TrynnCalendar.date_text(view.expires_minute)]
	TestFixtures.check(res, "the summary meta line reads type, distance and deadline",
		summary.meta_parts() == expected,
		"got %s wanted %s" % [summary.meta_parts(), expected])
	var dot: ColorRect = summary.dot_one
	var dots: int = dot.get_parent().get_children().filter(func(n: Node) -> bool: return n is ColorRect).size()
	TestFixtures.check(res, "the summary badge takes the design tile size",
		summary.level_badge.size_mode == LevelBadge.SizeMode.TILE
		and summary.level_badge.plate_size == Vector2(44, 44)
		and summary.level_badge.custom_minimum_size == Vector2(44, 44),
		"mode %d plate %s min %s" % [summary.level_badge.size_mode,
		summary.level_badge.plate_size, summary.level_badge.custom_minimum_size])
	TestFixtures.check(res, "the meta dot is 3x3 and the deadline has no dot before it",
		dot.custom_minimum_size == Vector2(3, 3) and dots == 1
		and summary.deadline_label.get_parent() != dot.get_parent(),
		"dot %s dots %d" % [dot.custom_minimum_size, dots])
	var tint := GuiColors.SKY
	TestFixtures.check(res, "every meta label is tinted the same blue",
		summary.type_label.get_theme_color("font_color").is_equal_approx(tint)
		and summary.km_label.get_theme_color("font_color").is_equal_approx(tint)
		and summary.deadline_label.get_theme_color("font_color").is_equal_approx(tint),
		"colors %s %s %s" % [summary.type_label.get_theme_color("font_color"),
		summary.km_label.get_theme_color("font_color"),
		summary.deadline_label.get_theme_color("font_color")])
	summary.queue_free()
	viewer.queue_free()


#Walks the confirm ladder of a dispatch window, pressing the button that carries it on. It notes each
#title's severity in the dictionary and stops before pressing the dialog named stop_title.
static func _walk_dialogs(window: DispatchWindow, host: Node, severities: Dictionary = {},
		stop_title: String = "") -> Array[String]:
	var titles: Array[String] = []
	var guard: int = 0
	while guard < 6 and is_instance_valid(window) and window.confirm().visible \
			and (stop_title.is_empty() or window.confirm().title != stop_title):
		titles.append(window.confirm().title)
		severities[window.confirm().title] = window.confirm().severity()
		window.confirm().press(window.confirm().button_count() - 1)
		await host.get_tree().process_frame
		guard += 1
	return titles


static func _case_commit(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await _open_window(viewer, view, host)
	await GuiFixtures.ready_team(window, host)
	var team: Array[int] = window.team_uids()
	var runs: Array[ActiveRun] = []
	window.dispatched.connect(func(contract_run: ActiveRun) -> void: runs.append(contract_run))
	TestFixtures.check(res, "the team is legal before the press", window.ready_to_dispatch(),
		"hint %s" % window.action_bar.hint_text())
	var payload: Dictionary = ContractPreview.preview(view, window.venture_mode,
		window.return_mode, team.size())
	var want_hours: float = roundf(float(payload.get("total_hours", 0.0)))
	var want_return: String = str(window.return_mode.get("key", ""))
	window.action_bar.dispatch_button.pressed.emit()
	await host.get_tree().process_frame
	var severities: Dictionary = {}
	var titles: Array[String] = await _walk_dialogs(window, host, severities)
	var receipt: int = int(severities.get("Team Dispatched!", -1))
	TestFixtures.check(res, "the ladder ends on the recap and the receipt",
		titles.has("Dispatch This Team?") and titles.has("Team Dispatched!"),
		"titles %s" % str(titles))
	TestFixtures.check(res, "the receipt reads as a green one button dialog",
		receipt == ConfirmDialog.Severity.GREEN, "severity %d" % receipt)
	TestFixtures.check(res, "the run carries the rounded whole hours",
		runs.size() == 1 and is_equal_approx(runs[0].hours, want_hours)
		and is_equal_approx(runs[0].hours, floorf(runs[0].hours)),
		"hours %.4f wanted %.4f" % [runs[0].hours if not runs.is_empty() else -1.0, want_hours])
	TestFixtures.check(res, "dispatched carries the run of this posting",
		runs.size() == 1 and runs[0].entry_id == view.entry_id,
		"%d runs" % runs.size())
	TestFixtures.check(res, "the run carries the return leg the window picked, foot for a foot-only return",
		runs.size() == 1 and runs[0].return_mode == want_return and want_return == Reachability.FOOT,
		"return %s picked %s" % [runs[0].return_mode if not runs.is_empty() else "none", want_return])
	var after: ContractView = _view_by_id(view.entry_id)
	TestFixtures.check(res, "the posting turned active",
		after != null and after.status == GuiTypes.ContractStatus.ACTIVE,
		"status %d" % (after.status if after != null else -1))
	TestFixtures.check(res, "the team reads as busy", _all_busy(team), "team %s" % str(team))
	TestFixtures.check(res, "the dispatch window closed", not viewer.window().is_open(),
		"open %s" % viewer.window().is_open())
	TestFixtures.check(res, "the posting keeps its row",
		viewer.list().has_id(view.entry_id) and viewer.detail().entry_id() == view.entry_id,
		"detail %d" % viewer.detail().entry_id())
	TestFixtures.check(res, "the detail shows the crew and drops the decisions",
		viewer.detail().active_crew().portrait_count() == team.size()
		and not viewer.detail().decisions().accept_button.visible
		and not viewer.detail().decisions().reject_button.visible,
		"portraits %d of %d" % [viewer.detail().active_crew().portrait_count(), team.size()])
	var crew: ActiveCrew = viewer.detail().active_crew()
	var crew_box: PanelContainer = crew.portrait_box(0)
	var crew_style: StyleBoxFlat = null
	if crew_box != null:
		crew_style = crew_box.get_theme_stylebox("panel") as StyleBoxFlat
	TestFixtures.check(res, "a crew column boxes the portrait and drops the name",
		crew_box != null and crew_box.get_child_count() == 1
		and crew_box.get_child(0) is MercPortrait and crew.portrait_box(team.size()) == null
		and _crew_stack_count(crew) == 2 and not _crew_has_name(crew)
		and crew_style != null
		and crew_style.bg_color.to_html(false) == ActiveCrew.BOX_BG.to_html(false)
		and crew_style.border_color.to_html(false) == ActiveCrew.BOX_RING.to_html(false)
		and crew_style.border_width_top == ActiveCrew.BOX_RING_WIDTH,
		"box %s stack %d named %s" % [crew_box, _crew_stack_count(crew),
		_crew_has_name(crew)])
	viewer.queue_free()


#A return leg picked off foot rides on the run commit hands to GameState; the venture stays on foot.
static func _case_commit_return(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = await _fixed_posting(host)
	var window: DispatchWindow = await _open_window(viewer, view, host)
	var offered: Array[String] = window.return_keys()
	var back: String = Reachability.FOOT
	for key: String in offered:
		if key != Reachability.FOOT:
			back = key
	TestFixtures.check(res, "the fixed posting offers a return key other than foot", back != Reachability.FOOT,
		"offered %s" % str(offered))
	await GuiFixtures.ready_team(window, host)
	window.pick_travel(1, back)
	await host.get_tree().process_frame
	var picked: String = str(window.return_mode.get("key", ""))
	var cost: int = window.travel_total()
	var bank: int = cost + 1000
	var held: int = GameState.bank_notes
	GameState.bank_notes = bank
	var sent: bool = window.commit()
	var made: ActiveRun = window._last_run
	var entry: BoardEntry = GameState.board.entry(made.entry_id) if made != null else null
	var by_day: bool = entry != null and entry.scheduler != null and entry.scheduler.run != null
	TestFixtures.check(res, "commit carries the model",
		made != null and made.model != null and (not by_day or entry.scheduler.run.shown_odds == made.odds),
		"model %s by day %s shown %d odds %d" % [made != null and made.model != null, by_day,
		entry.scheduler.run.shown_odds if by_day else -1, made.odds if made != null else -1])
	await host.get_tree().process_frame
	await _walk_dialogs(window, host)
	TestFixtures.check(res, "a return picked off foot rides on the committed run beside a foot venture",
		sent and made != null and picked == back and made.return_mode == picked
		and made.travel_mode == Reachability.FOOT,
		"sent %s offered %s picked %s run %s out %s bank %d cost %d" % [sent, str(offered), picked,
		made.return_mode if made != null else "none", made.travel_mode if made != null else "none", bank, cost])
	GameState.bank_notes = held
	viewer.queue_free()


static func _case_night_queue(res: Dictionary, host: Node) -> void:
	_fresh()
	var busy_before: Array[int] = _busy_now()
	await GameState.process_until(NIGHT_MINUTE)
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await _open_window(viewer, view, host)
	var team: Array[int] = await GuiFixtures.ready_team(window, host)
	var sent: bool = window.commit()
	await host.get_tree().process_frame
	await _walk_dialogs(window, host)
	TestFixtures.check(res, "a night dispatch is taken and queued",
		sent and GameState.queued.has(view.entry_id),
		"sent %s queued %s" % [sent, GameState.queued.has(view.entry_id)])
	var after: ContractView = _view_by_id(view.entry_id)
	TestFixtures.check(res, "a queued posting still reads as active",
		after != null and after.status == GuiTypes.ContractStatus.ACTIVE,
		"status %d" % (after.status if after != null else -1))
	TestFixtures.check(res, "the status line names the 6:00 AM departure",
		viewer.detail().status_line().ends_with("Departs at 6:00 AM"),
		"status %s" % viewer.detail().status_line())
	TestFixtures.check(res, "a queued posting offers Cancel Dispatch",
		viewer.detail().decisions().cancel_button.visible, "cancel hidden")
	viewer.detail().decisions().cancel_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Cancel Dispatch asks first",
		viewer.confirm().visible and viewer.confirm().title == "Are you sure?",
		"title %s" % viewer.confirm().title)
	TestFixtures.check(res, "Cancel Dispatch asks in red",
		viewer.confirm().severity() == ConfirmDialog.Severity.RED,
		"severity %d" % viewer.confirm().severity())
	viewer.confirm().press(1)
	await host.get_tree().process_frame
	var back: ContractView = _view_by_id(view.entry_id)
	TestFixtures.check(res, "the posting reopens and the team is free",
		back != null and back.status == GuiTypes.ContractStatus.AVAILABLE
		and not GameState.queued.has(view.entry_id)
		and _same_busy(busy_before) and _none_busy(team),
		"status %d queued %s busy %s was %s" % [(back.status if back != null else -1),
		GameState.queued.has(view.entry_id), str(_busy_now()), str(busy_before)])
	TestFixtures.check(res, "Cancel Dispatch goes away with the queue",
		not viewer.detail().decisions().cancel_button.visible
		and viewer.detail().decisions().accept_button.visible,
		"cancel %s" % viewer.detail().decisions().cancel_button.visible)
	viewer.queue_free()


#A closed posting stays on the board for its month, behind its own filter option.
static func _case_show_closed(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var open_rows: int = viewer.list().row_count()
	var closed_id: int = _first_open(viewer).entry_id
	var entry: BoardEntry = GameState.board.entry(closed_id)
	_close_entry(entry, BoardEntry.STATUS_EXPIRED)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an expired posting hides while show_closed is off",
		not viewer.list().has_id(closed_id) and viewer.list().row_count() == open_rows - 1,
		"rows %d of %d" % [viewer.list().row_count(), open_rows - 1])
	_set_rule(viewer, "show_expired", true)
	await host.get_tree().process_frame
	var row: ContractListItem = _row_of(viewer.list(), closed_id)
	TestFixtures.check(res, "the Expired option lists it again under its status strip",
		row != null
		and row.strip_text() == GuiTypes.status_text(GuiTypes.ContractStatus.EXPIRED),
		"strip %s" % (row.strip_text() if row != null else ""))
	TestFixtures.check(res, "an expired posting row answers to no event id", _row_event(viewer, closed_id) == &"",
		"%s" % _row_event(viewer, closed_id))
	viewer.select_entry(closed_id)
	await host.get_tree().process_frame
	var buttons: DecisionButtons = viewer.detail().decisions()
	TestFixtures.check(res, "a closed posting offers no decisions",
		not buttons.accept_button.visible and not buttons.reject_button.visible,
		"accept %s reject %s" % [buttons.accept_button.visible, buttons.reject_button.visible])
	var kept: ContractView = _view_by_id(closed_id)
	TestFixtures.check(res, "the view carries the minute the posting closed",
		kept != null and kept.closed_minute == entry.closed_minute,
		"closed %d" % (kept.closed_minute if kept != null else -1))
	TestFixtures.check(res, "an expired posting still reads its deadline date",
		kept != null and kept.expires_minute >= 0 and viewer.detail().date_line()
			== "Deadline " + TrynnCalendar.date_text(kept.expires_minute),
		"dates %s expires %d" % [viewer.detail().date_line(),
		kept.expires_minute if kept != null else -1])
	viewer.queue_free()


#Only a posting still on offer and near its deadline flashes, and only over its image box.
static func _case_pulse(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var open_view: ContractView = _first_open(viewer)
	var row: ContractListItem = _row_of(viewer.list(), open_view.entry_id)
	TestFixtures.check(res, "only an open posting near its deadline counts as urgent",
		row != null
		and ContractListItem.pulses(_urgent(GuiTypes.ContractStatus.AVAILABLE,
			GuiTypes.Urgency.HIGH))
		and not ContractListItem.pulses(_urgent(GuiTypes.ContractStatus.EXPIRED,
			GuiTypes.Urgency.HIGH))
		and not ContractListItem.pulses(_urgent(GuiTypes.ContractStatus.COMPLETED,
			GuiTypes.Urgency.HIGH))
		and not ContractListItem.pulses(_urgent(GuiTypes.ContractStatus.REJECTED,
			GuiTypes.Urgency.HIGH))
		and not ContractListItem.pulses(_urgent(GuiTypes.ContractStatus.ACTIVE,
			GuiTypes.Urgency.HIGH))
		and ContractListItem.pulses(_urgent(GuiTypes.ContractStatus.AVAILABLE,
			GuiTypes.Urgency.EXTREME))
		and not ContractListItem.pulses(_urgent(GuiTypes.ContractStatus.AVAILABLE,
			GuiTypes.Urgency.MEDIUM))
		and not ContractListItem.pulses(_urgent(GuiTypes.ContractStatus.AVAILABLE,
			GuiTypes.Urgency.LOW))
		and not ContractListItem.pulses(null),
		"row %s" % row)
	row.set_view(_urgent(GuiTypes.ContractStatus.EXPIRED, GuiTypes.Urgency.HIGH))
	await host.get_tree().process_frame
	TestFixtures.check(res, "a settled posting stops flashing and stops processing",
		not row.pulse.active and not row.pulse.is_processing()
		and is_equal_approx(row.pulse.color.a, 0.0),
		"active %s processing %s alpha %.2f" % [row.pulse.active, row.pulse.is_processing(),
		row.pulse.color.a])
	row.set_view(_urgent(GuiTypes.ContractStatus.AVAILABLE, GuiTypes.Urgency.HIGH))
	await host.get_tree().process_frame
	TestFixtures.check(res, "an open posting running out of time flashes",
		row.pulse.active and row.pulse.is_processing(),
		"active %s processing %s" % [row.pulse.active, row.pulse.is_processing()])
	await host.get_tree().process_frame
	var kids: Array[Node] = row.image.get_children()
	TestFixtures.check(res, "the pulse covers the image box alone, over everything on it",
		row.pulse.get_parent() == row.image and kids[kids.size() - 1] == row.pulse
		and row.pulse.get_global_rect() == row.image.get_global_rect()
		and row.pulse.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"pulse %s image %s row %s" % [row.pulse.get_global_rect(), row.image.get_global_rect(),
		row.get_global_rect()])
	viewer.queue_free()


#A sample posting in one status at one urgency; the row reads no more than these for the pulse.
static func _urgent(status: int, urgency: int) -> ContractView:
	var out: ContractView = ContractView.new()
	out.entry_id = 9001
	out.name = "Urgency Sample"
	out.status = status
	out.urgency = urgency
	return out


#The status strip and the level badge on a row and on the dispatch summary.
static func _case_row_extras(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var row: ContractListItem = viewer.list().row_at(0)
	var view: ContractView = row.view
	TestFixtures.check(res, "every row carries a status strip in the status colour",
		row.strip_text() == view.shown_status_text()
		and row.strip_color() == view.shown_status_color(),
		"strip %s" % row.strip_text())
	TestFixtures.check(res, "every row carries the posting level",
		row.badge() != null and row.badge().level == view.contract_level,
		"badge %d of %d" % [row.badge().level, view.contract_level])
	var open_view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await _open_window(viewer, open_view, host)
	TestFixtures.check(res, "the dispatch summary repeats the level badge",
		window.summary.badge() != null
		and window.summary.badge().level == open_view.contract_level,
		"badge %d of %d" % [window.summary.badge().level, open_view.contract_level])
	TestFixtures.check(res, "the summary level badge ignores mouse input",
		window.summary.badge().mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"filter %d" % window.summary.badge().mouse_filter)
	viewer.window().close()
	await host.get_tree().process_frame
	viewer.queue_free()


#The shared hover tooltip the list opens over the row under the pointer.
static func _case_tooltip(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var tip: ContractTooltip = viewer.list().tooltip()
	TestFixtures.check(res, "the list owns one hover tooltip, hidden at rest",
		tip != null and not tip.visible, "tip %s" % (tip != null))
	var row: ContractListItem = viewer.list().row_at(0)
	var view: ContractView = row.view
	row.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hovering a row opens the tooltip on that posting",
		tip.visible and tip.view == view and tip.title_label.text == view.name,
		"title %s" % tip.title_label.text)
	TestFixtures.check(res, "the tooltip reads the posting at a glance",
		tip.body_label.text == ContractTooltip.body_text(view)
		and tip.difficulty_label.text == "Difficulty %s" % view.difficulty_name()
		and tip.issuer_label.text.begins_with("Issuer "),
		"difficulty %s" % tip.difficulty_label.text)
	TestFixtures.check(res, "the body leaves the difficulty to its own label",
		ContractTooltip.body_text(view).count("Difficulty") == 0,
		"body %s" % ContractTooltip.body_text(view).replace("\n", " | "))
	row.mouse_exited.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "leaving the row hides the tooltip", not tip.visible,
		"visible %s" % tip.visible)
	viewer.queue_free()


#The scroll on a story posting: on the card, in the tooltip body and as a chip in the detail meta.
static func _case_story_marks(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var row: ContractListItem = _row_of(viewer.list(), view.entry_id)
	view.story = true
	row.set_view(view)
	await host.get_tree().process_frame
	var icon: IconRect = row.story_icon
	TestFixtures.check(res, "a story posting shows the scroll before the reward",
		icon != null and icon.visible and icon.get_parent() == row.line and icon.get_index() == 0
		and icon.icon_id == ContractListItem.STORY_ICON
		and icon.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"icon %s index %d" % [icon != null, icon.get_index() if icon != null else -1])
	var kids: Array[Node] = row.image.get_children()
	TestFixtures.check(res, "the story mark leaves the pulse last on the image",
		kids.size() > 0 and kids[kids.size() - 1] == row.pulse,
		"last %s" % (kids[kids.size() - 1].name if kids.size() > 0 else "none"))
	var tip_story: String = ContractTooltip.body_text(view)
	view.story = false
	var tip_plain: String = ContractTooltip.body_text(view)
	TestFixtures.check(res, "the tooltip names a story contract",
		tip_story.ends_with("\n" + ContractTooltip.STORY_LINE)
		and tip_plain.count(ContractTooltip.STORY_LINE) == 0,
		"story %s plain %s" % [tip_story.replace("\n", " | "), tip_plain.replace("\n", " | ")])
	row.set_view(view)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a plain posting shows no story mark", not icon.visible,
		"visible %s" % icon.visible)
	var detail: ContractDetail = viewer.detail()
	view.story = true
	detail.set_view(view)
	await host.get_tree().process_frame
	var chip: HBoxContainer = detail.story_chip
	var shown: bool = chip != null and chip.visible and chip.get_parent() == detail.meta
	view.story = false
	detail.set_view(view)
	await host.get_tree().process_frame
	var ignored: bool = chip != null and chip.mouse_filter == Control.MOUSE_FILTER_IGNORE
	if chip != null:
		for child: Node in chip.get_children():
			ignored = ignored and (child as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE
	TestFixtures.check(res, "the detail meta carries a story chip",
		shown and not chip.visible and ignored and chip.get_child_count() == 2,
		"shown %s hidden %s ignored %s" % [shown, chip != null and not chip.visible, ignored])
	viewer.queue_free()


#A new posting stays unseen until the detail panel shows it; the postings row counts the ones still unviewed.
static func _case_unseen_postings(res: Dictionary, host: Node) -> void:
	_fresh()
	await _free_viewers(host)
	var source: ContractData = GameState.board.entries[0].contract
	var hidden: BoardEntry = GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	TestFixtures.check(res, "a posting made with the board closed goes unseen",
		GameState.unseen_posting_ids().size() == 1 and GameState.unseen_posting_ids()[0] == hidden.id,
		"unseen %s id %d" % [GameState.unseen_posting_ids(), hidden.id])
	GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	var row: NotificationData = _postings_row()
	TestFixtures.check(res, "the postings row counts the open postings still unviewed",
		row != null and GameState.unseen_posting_ids().size() == 2
		and row.count() == GameState.unseen_posting_ids().size(),
		"row %s unseen %s" % [row != null and row.count(), GameState.unseen_posting_ids()])
	var single: ContractViewer = VIEWER.instantiate()
	single.hide_list = true
	single.visible = false
	host.add_child(single)
	await host.get_tree().process_frame
	var beside: BoardEntry = GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	var before: int = GameState.unseen_posting_ids().size()
	single.select_entry(beside.id)
	var held: bool = GameState.unseen_posting_ids().has(beside.id)
	single.visible = true
	TestFixtures.check(res, "the one-posting view marks only the posting it shows",
		held and not GameState.unseen_posting_ids().has(beside.id) and GameState.unseen_posting_ids().has(hidden.id),
		"held %s unseen %s" % [held, GameState.unseen_posting_ids()])
	TestFixtures.check(res, "viewing one posting lowers the same row by one",
		_postings_row() == row and row.count() == before - 1,
		"count %d before %d" % [row.count(), before])
	single.queue_free()
	await host.get_tree().process_frame
	var left: Array[int] = GameState.unseen_posting_ids()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	left.erase(viewer.selected_id)
	TestFixtures.check(res, "showing the viewer marks only its selected posting seen",
		GameState.unseen_posting_ids() == left and not left.is_empty(),
		"unseen %s selected %d" % [GameState.unseen_posting_ids(), viewer.selected_id])
	var picked: int = left[0]
	viewer.select_entry(picked)
	TestFixtures.check(res, "selecting another posting on the board marks it seen",
		not GameState.unseen_posting_ids().has(picked), "unseen %s" % [GameState.unseen_posting_ids()])
	var landed: BoardEntry = GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	var waited: bool = GameState.unseen_posting_ids().has(landed.id)
	viewer.select_entry(landed.id)
	TestFixtures.check(res, "a posting landing while the viewer is open stays unseen until selected",
		waited and not GameState.unseen_posting_ids().has(landed.id),
		"waited %s unseen %s" % [waited, GameState.unseen_posting_ids()])
	viewer.visible = false
	var later: BoardEntry = GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	viewer.select_entry(later.id)
	held = GameState.unseen_posting_ids().has(later.id)
	viewer.visible = true
	TestFixtures.check(res, "a hidden viewer views nothing until it shows again",
		held and not GameState.unseen_posting_ids().has(later.id),
		"held %s unseen %s" % [held, GameState.unseen_posting_ids()])
	viewer.queue_free()
	await host.get_tree().process_frame
	GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	var turned: BoardEntry = GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	var counted: int = _postings_row().count()
	GameState.reject(turned.id)
	TestFixtures.check(res, "a posting turned down drops out of the unseen list and the row",
		not GameState.unseen_posting_ids().has(turned.id) and _postings_row() != null
		and _postings_row().count() == counted - 1,
		"unseen %s counted %d" % [GameState.unseen_posting_ids(), counted])
	var lapsed: BoardEntry = GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	await GameState.process_until(lapsed.expires_minute)
	TestFixtures.check(res, "an expired posting drops out of the unseen list",
		not lapsed.is_open() and not GameState.unseen_posting_ids().has(lapsed.id),
		"open %s unseen %s" % [lapsed.is_open(), GameState.unseen_posting_ids()])
	var last: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	for id: int in GameState.unseen_posting_ids():
		last.select_entry(id)
	TestFixtures.check(res, "viewing the last unviewed posting removes the postings row",
		GameState.unseen_posting_ids().is_empty() and _postings_row() == null,
		"unseen %s" % [GameState.unseen_posting_ids()])
	last.queue_free()
	await host.get_tree().process_frame
	_fresh()
	var taken: BoardEntry = GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	var was_unseen: bool = GameState.unseen_posting_ids().has(taken.id)
	var sent: bool = GameState.dispatch(taken.id, _unseen_run())
	TestFixtures.check(res, "a posting taken by day drops out of the unseen list",
		was_unseen and sent and GameState.active_contracts.has(taken.id)
		and not GameState.unseen_posting_ids().has(taken.id),
		"was %s sent %s unseen %s" % [was_unseen, sent, GameState.unseen_posting_ids()])
	_fresh()
	await GameState.process_until(NIGHT_MINUTE)
	var night: BoardEntry = GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	was_unseen = GameState.unseen_posting_ids().has(night.id)
	sent = GameState.dispatch(night.id, _unseen_run())
	TestFixtures.check(res, "a posting queued at night drops out of the unseen list",
		was_unseen and sent and GameState.queued.has(night.id)
		and not GameState.unseen_posting_ids().has(night.id),
		"was %s sent %s unseen %s" % [was_unseen, sent, GameState.unseen_posting_ids()])
	_fresh()


#Viewers earlier cases left in the tree would mark postings seen, so they go before the unseen checks.
static func _free_viewers(host: Node) -> void:
	for left: Node in host.get_tree().root.find_children("*", "ContractViewer", true, false):
		left.queue_free()
	await host.get_tree().process_frame


static func _postings_row() -> NotificationData:
	var found: NotificationData = null
	for row: NotificationData in NotificationCenter.items:
		if row.type == NotificationData.TYPE_NEW_POSTINGS:
			found = row
	return found


#The two starting mercs walking out, the run the Dispatch Window would hand over.
static func _unseen_run() -> ActiveRun:
	var uids: Array[int] = [GameState.mercs[0].merc_uid, GameState.mercs[1].merc_uid]
	return GuiFixtures.run_for(uids, GuiSettleTests.TRAVEL_COST)


#The payout tooltip says how far off the payday is.
static func _case_payout(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var tip: PayoutTooltip = viewer.detail().payout_tip
	tip.set_payout(100, 20, "Day 5", 3)
	TestFixtures.check(res, "the payout tip counts the days to the payday",
		tip.relative_text() == "3 Days From Now" and tip.expected_total() == "80 N",
		"relative %s total %s" % [tip.relative_text(), tip.expected_total()])
	tip.set_payout(100, 20, "Day 5", 1)
	TestFixtures.check(res, "a payday inside the day still reads one day out",
		tip.relative_text() == "1 Day From Now"
		and PayoutTooltip.days_text(0) == "1 Day From Now",
		"relative %s" % tip.relative_text())
	var window: DispatchWindow = await _open_window(viewer, view, host)
	await GuiFixtures.ready_team(window, host)
	window.commit()
	await host.get_tree().process_frame
	await _walk_dialogs(window, host)
	viewer.select_entry(view.entry_id)
	await host.get_tree().process_frame
	var contract_run: ActiveRun = viewer.detail().run_of_view()
	viewer.detail().reward_label.mouse_entered.emit()
	await host.get_tree().process_frame
	var start: int = contract_run.depart_minute if contract_run.depart_minute >= 0 else contract_run.dispatched_minute
	var payday: int = start + int(contract_run.hours * 60.0)
	if contract_run.out_minutes > 0:
		payday = start + contract_run.out_minutes + contract_run.work_minutes + contract_run.back_minutes
	var days: int = TrynnCalendar.day_index(payday) - TrynnCalendar.day_index(CampaignClock.now())
	TestFixtures.check(res, "a live posting counts its own payday off today",
		tip.visible and tip.relative_text() == PayoutTooltip.days_text(days),
		"relative %s wanted %s" % [tip.relative_text(), PayoutTooltip.days_text(days)])
	viewer.queue_free()


#Clear, Optimize and Cancel ask before they throw team work away.
static func _case_team_controls(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	TestFixtures.check(res, "Clear is dead while the team is empty",
		window.action_bar.clear_button.disabled and not window.confirm().visible,
		"disabled %s" % window.action_bar.clear_button.disabled)
	window.action_bar.clear_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Clear on an empty team asks nothing",
		not window.confirm().visible, "visible %s" % window.confirm().visible)
	window.action_bar.optimize_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Optimize on an empty team fills the required slots without asking",
		not window.confirm().visible and window.filled_count() >= view.merc_min,
		"filled %d of %d" % [window.filled_count(), view.merc_min])
	TestFixtures.check(res, "Optimize pins slot 0 to Leader",
		window.roles[0] == ContractResultData.ROLE_LEADER, "role %s" % window.roles[0])
	TestFixtures.check(res, "Optimize stays inside the required and the slot count",
		window.filled_count() >= view.merc_min and window.filled_count() <= window.slots,
		"filled %d min %d slots %d" % [window.filled_count(), view.merc_min, window.slots])
	var relabelled: int = 0
	for i: int in range(1, window.roles.size()):
		if window.roles[i] != DispatchWindow.SUPPORT_ROLE:
			relabelled += 1
	TestFixtures.check(res, "Optimize labels every slot past the leader Support",
		relabelled == 0, "%d slots carry another role" % relabelled)
	var members: Array[int] = window.team_uids()
	var lead_p: float = OddsEstimator.chance(window.model, members, window.team[0])
	var outdone: int = 0
	for uid: int in members:
		if OddsEstimator.chance(window.model, members, uid) > lead_p + DispatchLogic.P_EPSILON:
			outdone += 1
	TestFixtures.check(res, "optimize: slot 0 holds the member whose lead gives the highest p",
		window.team[0] == int(window.last_plan.get("leader_uid", -1)) and outdone == 0,
		"slot 0 %d leader %d, %d better" % [window.team[0], int(window.last_plan.get("leader_uid", -1)), outdone])
	var plan_p: float = float(window.last_plan.get("p", 0.0))
	TestFixtures.check(res, "optimize: the shown odds equal the rounded, clamped p",
		window.current_odds() == clampi(roundi(plan_p * 100.0), 1, 99),
		"shown %d p %.4f" % [window.current_odds(), plan_p])
	TestFixtures.check(res, "optimize: the venture tile shows the result mode",
		str(window.venture_mode.get("key", "")) == String(window.last_plan.get("mode", "")),
		"tile %s mode %s" % [window.venture_mode.get("key", ""), window.last_plan.get("mode", "")])
	var off_stars: int = 0
	var team_stars: float = MatchScore.odds_stars(_lineup_chance(window, window.team))
	for i: int in window.team.size():
		if window.team[i] == 0 or window.slot_at(i) == null:
			continue
		if not is_equal_approx(window.slot_at(i).stars_value(), team_stars):
			off_stars += 1
	TestFixtures.check(res, "optimize: every slot shows the odds stars of the team as it stands",
		off_stars == 0, "%d slots off %.1f" % [off_stars, team_stars])
	var entry: BoardEntry = GameState.board.entry(view.entry_id)
	var permit: bool = GameState.tele_permit_for(entry)
	var outs: Dictionary = DispatchTravel.sides(entry, window.trips, false)
	var backs: Dictionary = DispatchTravel.sides(entry, window.trips, true)
	var foot: Vector2i = window.foot_pair(window.team_uids())
	var trip: Dictionary = DispatchLogic.plan_travel(GuiTypes.TRAVEL_MODES, GameState.bank_notes,
		window.team_size(), window.contract.merc_min, window.contract.distance_km,
		Reachability.modes_in_time(entry, CampaignClock.now(), GameState.bank_notes, permit),
		Reachability.offered_modes(entry, GameState.bank_notes, permit), foot.x, foot.y, DispatchTravel.side_legs(outs),
		DispatchTravel.side_legs(backs), DispatchTravel.side_minutes(outs), DispatchTravel.side_minutes(backs))
	var want_venture: String = str((trip.get("venture", {}) as Dictionary).get("key", "foot"))
	var want_return: String = str((trip.get("ret", {}) as Dictionary).get("key", "foot"))
	TestFixtures.check(res, "Optimize books the travel plan_travel returns",
		str(window.venture_mode.get("key", "")) == want_venture
		and str(window.return_mode.get("key", "")) == want_return,
		"got %s %s wanted %s %s" % [window.venture_mode.get("key", ""),
		window.return_mode.get("key", ""), want_venture, want_return])
	var floor_request: Dictionary = window.optimize_request()
	floor_request["lo"] = mini(2, window.slots)
	var floored: Array[int] = DispatchLogic.optimize_plan(floor_request)["team"]
	TestFixtures.check(res, "the optimize floor never hands back a team under its size",
		window.candidates.size() < 2 or window.slots < 2 or floored.is_empty() or floored.size() >= 2,
		"%d uids from %d candidates" % [floored.size(), window.candidates.size()])
	var shown: int = 0
	var filled: int = 0
	for i: int in window.team.size():
		if window.team[i] == 0:
			continue
		filled += 1
		if window.slot_at(i).role() == window.roles[i]:
			shown += 1
	TestFixtures.check(res, "every filled slot shows the role Optimize assigned",
		shown == filled, "%d of %d slots read back" % [shown, filled])
	window.action_bar.clear_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Clear over a filled team warns in red",
		window.confirm().visible and window.confirm().message == CLEAR_TEXT
		and window.confirm().severity() == ConfirmDialog.Severity.RED,
		"message %s" % window.confirm().message)
	window.confirm().press(0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "backing out of Clear keeps the team",
		window.filled_count() > 0 and not window.confirm().visible,
		"filled %d" % window.filled_count())
	window.action_bar.optimize_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Optimize over a filled team warns in orange",
		window.confirm().visible and window.confirm().message == OPTIMIZE_TEXT
		and window.confirm().severity() == ConfirmDialog.Severity.ORANGE,
		"message %s" % window.confirm().message)
	window.confirm().press(0)
	await host.get_tree().process_frame
	window.action_bar.cancel_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Cancel warns before it drops the changes",
		window.confirm().visible and window.confirm().message == CANCEL_TEXT
		and window.confirm().severity() == ConfirmDialog.Severity.RED,
		"message %s" % window.confirm().message)
	window.confirm().press(0)
	await host.get_tree().process_frame
	window.queue_free()
	viewer.queue_free()


#The team head count, the slot rings and the slot to slot swap.
static func _case_slots(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var named: Array[String] = ["Driver"]
	view.contract = view.contract.duplicate() as ContractData
	view.contract.roles = named
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	TestFixtures.check(res, "the team head opens empty over the posting band",
		window.team_title.text == "Team" and window.team_count.text == "0 / 5, 2 required",
		"count %s" % window.team_count.text)
	TestFixtures.check(res, "slot 0 rings as the leader",
		window.slot_at(0).ring_state() == TeamSlot.Ring.LEADER
		and window.slot_at(0).ring_color() == TeamSlot.LEADER_COLOR,
		"state %s" % window.slot_at(0).ring_state())
	TestFixtures.check(res, "an empty required slot rings dark orange",
		window.slot_at(1).ring_state() == TeamSlot.Ring.REQUIRED
		and window.slot_at(1).ring_color() == TeamSlot.REQUIRED_COLOR,
		"state %s" % window.slot_at(1).ring_state())
	TestFixtures.check(res, "an empty optional slot takes the dashed ring",
		window.slot_at(2).ring_state() == TeamSlot.Ring.OPTIONAL
		and window.slot_at(2).ring_color() == TeamSlot.OPTIONAL_COLOR,
		"state %s" % window.slot_at(2).ring_state())
	TestFixtures.check(res, "the dashed ring fades, the optional slot does not",
		is_equal_approx(window.slot_at(2).modulate.a, 1.0),
		"alpha %.2f" % window.slot_at(2).modulate.a)
	var first: int = window.roster_panel().first_free_row().merc_uid()
	window.place(first, 0)
	var second: int = window.roster_panel().first_free_row().merc_uid()
	window.place(second, 2)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a filled slot rings blue",
		window.slot_at(2).ring_state() == TeamSlot.Ring.FILLED
		and window.slot_at(2).ring_color() == TeamSlot.FILLED_COLOR,
		"state %s" % window.slot_at(2).ring_state())
	window.slot_at(1).set_drag_over(true)
	TestFixtures.check(res, "a slot under a drag rings green",
		window.slot_at(1).ring_state() == TeamSlot.Ring.OVER
		and window.slot_at(1).ring_color() == TeamSlot.OVER_COLOR,
		"state %s" % window.slot_at(1).ring_state())
	window.slot_at(1).set_drag_over(false)
	TestFixtures.check(res, "the team count follows the filled slots",
		window.team_count.text == "2 / 5, 2 required", "count %s" % window.team_count.text)
	window.place(first, 1)
	var other_role: String = ""
	for role_name: String in window.offered_roles:
		if role_name != window.roles[2] and role_name != ContractResultData.ROLE_LEADER:
			other_role = role_name
			break
	window.set_role(2, other_role)
	await host.get_tree().process_frame
	var role_one: String = window.roles[1]
	var role_two: String = window.roles[2]
	window.swap_slots(1, 2)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a swap trades both the mercs and the roles",
		other_role != "" and role_one != role_two
		and window.team[1] == second and window.team[2] == first
		and window.roles[1] == role_two and window.roles[2] == role_one,
		"roles %s %s" % [window.roles[1], window.roles[2]])
	TestFixtures.check(res, "a slot takes a slot payload or a merc payload",
		TeamSlot.accepts({"slot": 1}) and TeamSlot.accepts({"uid": 4})
		and not TeamSlot.accepts({}), "payload gate")
	var swaps: Array[int] = []
	window.slot_at(2).swapped.connect(func(from_slot: int, _to_slot: int) -> void:
		swaps.append(from_slot))
	window.slot_at(2)._drop_data(Vector2.ZERO, {"slot": 1})
	await host.get_tree().process_frame
	TestFixtures.check(res, "dropping a slot on a slot swaps them back",
		swaps == [1] and window.team[1] == first and window.team[2] == second,
		"swaps %s" % str(swaps))
	var clicks: Array[int] = []
	var held: TeamSlot = window.slot_at(1)
	held.clicked.connect(func(index: int) -> void: clicks.append(index))
	held._gui_input(_left_button(true))
	TestFixtures.check(res, "a press on a filled slot leaves room for the drag",
		clicks.is_empty(), "clicks %s" % str(clicks))
	held._gui_input(_left_button(false))
	TestFixtures.check(res, "the release on a filled slot counts as the click",
		clicks == [1], "clicks %s" % str(clicks))
	held._get_drag_data(Vector2.ZERO)
	held.notification(Control.NOTIFICATION_DRAG_END)
	held._gui_input(_left_button(false))
	TestFixtures.check(res, "the release that ends a drag is no click",
		clicks == [1], "clicks %s" % str(clicks))
	window.queue_free()
	viewer.queue_free()


#Clicking a slot opens the merc picker, best fit first, with Remove on a full slot.
static func _case_picker(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	var picker: MercPicker = window.picker
	window.slot_at(1).clicked.emit(1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "clicking a slot opens the picker on it",
		picker.visible and picker.slot == 1
		and picker.row_count() == window.candidates.size(),
		"rows %d of %d" % [picker.row_count(), window.candidates.size()])
	var scores: Dictionary = window.scores_for(1)
	var best: float = -INF
	for uid: int in scores.keys():
		best = maxf(best, float(scores[uid]))
	var top: int = picker.row_uid(0)
	TestFixtures.check(res, "the picker lists the best fit for the role first",
		is_equal_approx(float(scores.get(top, -1.0)), best)
			and is_equal_approx(picker.row_fit(0), MatchScore.odds_stars(best)),
		"top %.3f of %.3f fit %.1f" % [float(scores.get(top, -1.0)), best, picker.row_fit(0)])
	picker.press_row(top)
	await host.get_tree().process_frame
	TestFixtures.check(res, "picking a row fills the slot and closes the picker",
		window.slot_at(1).merc_uid() == top and not picker.visible,
		"slot uid %d of %d" % [window.slot_at(1).merc_uid(), top])
	window.slot_at(2).clicked.emit(2)
	await host.get_tree().process_frame
	var at: int = -1
	for i: int in picker.row_count():
		if picker.row_uid(i) == top:
			at = i
	TestFixtures.check(res, "a merc already standing says which slot holds it",
		at >= 0 and picker.row_text(at).ends_with(", in slot 2"),
		"row %s" % (picker.row_text(at) if at >= 0 else ""))
	TestFixtures.check(res, "an empty slot offers no Remove", not picker.remove_button.visible,
		"remove shown")
	picker.hide()
	window.slot_at(1).clicked.emit(1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a filled slot offers Remove", picker.remove_button.visible,
		"remove hidden")
	picker.press_remove()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Remove empties the slot", not window.slot_at(1).is_filled(),
		"slot uid %d" % window.slot_at(1).merc_uid())
	window.queue_free()
	viewer.queue_free()


#The odds ladder and the recap the last dialog shows.
static func _case_dialogs(res: Dictionary, host: Node) -> void:
	_fresh()
	var busy_before: Array[int] = _busy_now()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	GuiFixtures.fill_team(window)
	await host.get_tree().process_frame
	window._ask_next_step(10, "")
	await host.get_tree().process_frame
	TestFixtures.check(res, "very low odds warn in red",
		window.confirm().title == "Warning" and window.confirm().message == WARN_TEXT
		and window.confirm().severity() == ConfirmDialog.Severity.RED,
		"title %s" % window.confirm().title)
	window.confirm().press(0)
	await host.get_tree().process_frame
	window._ask_next_step(30, "")
	await host.get_tree().process_frame
	TestFixtures.check(res, "low odds caution in orange",
		window.confirm().title == "Caution" and window.confirm().message == CAUTION_TEXT
		and window.confirm().severity() == ConfirmDialog.Severity.ORANGE,
		"title %s" % window.confirm().title)
	window.confirm().press(0)
	await host.get_tree().process_frame
	window._ask_next_step(80, "")
	await host.get_tree().process_frame
	var dialog: ConfirmDialog = window.confirm()
	TestFixtures.check(res, "the recap names the posting and lists the team",
		dialog.title == "Dispatch This Team?" and dialog.message == view.name
		and dialog.severity() == ConfirmDialog.Severity.GREEN
		and dialog.team_row_count() == window.filled_count(),
		"rows %d of %d" % [dialog.team_row_count(), window.filled_count()])
	TestFixtures.check(res, "the recap carries the three dispatch figures",
		dialog.stat_row_count() == 3 and dialog.stat_value_text(0) == "80%"
		and dialog.button_count() == 2,
		"stats %d first %s" % [dialog.stat_row_count(), dialog.stat_value_text(0)])
	dialog.press(0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "backing out of the recap dispatches nobody",
		not dialog.visible and _same_busy(busy_before),
		"busy %s was %s" % [str(_busy_now()), str(busy_before)])
	window.queue_free()
	viewer.queue_free()


#The travel rows, the caption column, the dead bands, the foot numbers and the hover tip.
static func _case_travel_rows(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	#The posting is pinned far enough out that the distance offers every travel mode a tile.
	_pin_distance(view, AIR_KM)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	await host.get_tree().process_frame
	var venture: TravelSelector = window.venture_selector
	var homeward: TravelSelector = window.return_selector
	TestFixtures.check(res, "both legs share one caption column no narrower than their text",
		absf(venture.caption_label.size.x - homeward.caption_label.size.x) <= 0.5
		and venture.caption_label.size.x >= venture.caption_label.get_minimum_size().x - 0.5
		and homeward.caption_label.size.x >= homeward.caption_label.get_minimum_size().x - 0.5,
		"venture %.1f of %.1f return %.1f of %.1f" % [venture.caption_label.size.x,
		venture.caption_label.get_minimum_size().x, homeward.caption_label.size.x,
		homeward.caption_label.get_minimum_size().x])
	var tiles: Array[TravelButton] = []
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		var tile: TravelButton = venture.button_for(String(mode["key"]))
		if tile != null:
			tiles.append(tile)
	var tall: bool = tiles.size() == 6
	var even: bool = tall
	var spaced: bool = tall
	for i: int in tiles.size():
		if absf(tiles[i].size.y - 32.0) > 1.0:
			tall = false
		if absf(tiles[i].size.x - tiles[0].size.x) > 1.0:
			even = false
		if i == 0:
			continue
		var gap: float = tiles[i].global_position.x - tiles[i - 1].global_position.x \
			- tiles[i - 1].size.x
		if absf(gap - 10.0) > 1.0:
			spaced = false
	TestFixtures.check(res, "six travel tiles stand 32 tall at even widths 10 apart",
		tall and even and spaced, "tiles %d tall %s even %s spaced %s"
		% [tiles.size(), tall, even, spaced])
	TestFixtures.check(res, "both legs open on foot with nothing to clear",
		window.venture_selector.selected_key() == "foot"
		and window.return_selector.selected_key() == "foot" and not window.is_dirty(),
		"venture %s return %s dirty %s" % [window.venture_selector.selected_key(),
		window.return_selector.selected_key(), window.is_dirty()])
	window.pick_travel(0, "foot")
	await host.get_tree().process_frame
	TestFixtures.check(res, "picking foot over foot leaves the form clean",
		not window.is_dirty(), "dirty %s" % window.is_dirty())
	window.pick_travel(0, "horse")
	await host.get_tree().process_frame
	TestFixtures.check(res, "a faster venture makes the form dirty",
		window.is_dirty() and window.venture_selector.selected_key() == "horse",
		"key %s dirty %s" % [window.venture_selector.selected_key(), window.is_dirty()])
	window.pick_travel(0, "foot")
	await host.get_tree().process_frame
	var foot_leg: int = _leg_cost(window, "foot")
	var air_leg: int = _leg_cost(window, "airship")
	var held: int = GameState.bank_notes
	GameState.bank_notes = foot_leg + air_leg - 1
	window._refresh()
	await host.get_tree().process_frame
	var air_tile: TravelButton = window.return_selector.button_for("airship")
	TestFixtures.check(res, "a mode the other leg leaves no room for goes dead",
		air_tile.disabled and air_leg > GameState.bank_notes - foot_leg
		and air_leg < GameState.bank_notes,
		"disabled %s air %d foot %d bank %d" % [air_tile.disabled, air_leg, foot_leg,
		GameState.bank_notes])
	#The tiles follow fares_ok: a walking return holds nothing back from the venture fare; a paid return holds its fare.
	GameState.bank_notes = held + 100000
	window._refresh()
	await host.get_tree().process_frame
	var paid: String = ""
	var back_key: String = ""
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		var key: String = String(mode["key"])
		if key == Reachability.FOOT or ContractPreview.leg_cost(window.contract, mode, window.team_size()) <= 0:
			continue
		if paid == "" and venture.button_for(key).visible and venture.button_for(key).is_open():
			paid = key
		if back_key == "" and homeward.button_for(key).visible and homeward.button_for(key).is_open():
			back_key = key
	var paid_fare: int = ContractPreview.leg_cost(window.contract, GuiTypes.travel_mode(paid), window.team_size())
	var back_fare: int = ContractPreview.leg_cost(window.contract, GuiTypes.travel_mode(back_key), window.team_size())
	var paid_tile: TravelButton = venture.button_for(paid)
	GameState.bank_notes = paid_fare
	window._refresh()
	await host.get_tree().process_frame
	var fits: bool = paid_tile != null and not paid_tile.disabled and paid_tile.reason_text() == ""
	window.pick_travel(0, paid)
	TestFixtures.check(res, "a paid venture whose fare is the whole bank stays open while the return walks",
		paid != "" and fits and window.fares_ok(),
		"mode %s fare %d bank %d open %s fares ok %s" % [paid, paid_fare, GameState.bank_notes, fits,
		window.fares_ok()])
	window.pick_travel(0, "foot")
	GameState.bank_notes = paid_fare - 1
	window._refresh()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a paid venture one note over the bank is barred for cost",
		paid_tile != null and paid_tile.disabled and paid_tile.reason_text() == TravelSelector.REASON_COST,
		"mode %s fare %d bank %d reason %s" % [paid, paid_fare, GameState.bank_notes,
		"missing" if paid_tile == null else paid_tile.reason_text()])
	window.pick_travel(1, back_key)
	GameState.bank_notes = paid_fare + back_fare - 1
	window._refresh()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a paid return holds its fare back from the venture tile",
		back_key != "" and window.return_selector.selected_key() == back_key and paid_tile != null
		and paid_tile.disabled and paid_tile.reason_text() == TravelSelector.REASON_COST,
		"venture %s fare %d return %s fare %d bank %d reason %s" % [paid, paid_fare, back_key, back_fare,
		GameState.bank_notes, "missing" if paid_tile == null else paid_tile.reason_text()])
	window.pick_travel(1, "foot")
	GameState.bank_notes = held
	window._refresh()
	await host.get_tree().process_frame
	var minutes: int = Reachability.base_minutes("foot", view.distance_km)
	var billed: int = maxi(window.team_size(), view.merc_min)
	var want: int = ceili(float(minutes) / 1440.0) * billed
	var foot_tile: TravelButton = venture.button_for("foot")
	TestFixtures.check(res, "foot bills one note per billed merc per travel day",
		foot_tile.cost_value() == want and foot_tile.minutes_value() == minutes,
		"cost %d of %d minutes %d of %d" % [foot_tile.cost_value(), want,
		foot_tile.minutes_value(), minutes])
	TestFixtures.check(res, "foot hours come off the campaign clock",
		is_equal_approx(foot_tile.hours_value(), float(minutes) / 60.0),
		"hours %.2f of %.2f" % [foot_tile.hours_value(), float(minutes) / 60.0])
	var horse: TravelButton = venture.button_for("horse")
	var tip: TravelTip = venture.tip()
	tip.show_for(horse)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a hovered tile raises the 200 wide tip above itself",
		tip.visible and absf(tip.size.x - float(TravelTip.WIDTH)) <= 1.0
		and tip.global_position.y + tip.size.y <= horse.global_position.y,
		"visible %s width %.1f bottom %.1f top %.1f" % [tip.visible, tip.size.x,
		tip.global_position.y + tip.size.y, horse.global_position.y])
	TestFixtures.check(res, "the tip names the mode it stands over and its bill",
		tip.mode_text() == "BY HORSE" and tip.cost_text() == "%d" % horse.cost_value(),
		"name %s cost %s" % [tip.mode_text(), tip.cost_text()])
	TestFixtures.check(res, "the tip spells a leg out in days and hours",
		tip.body_label.text == ContractPreview.days_text(horse.minutes_value() / 60.0)
		and tip.body_label.text.ends_with(" Hours"),
		"body %s minutes %d" % [tip.body_label.text, horse.minutes_value()])
	tip.hide_tip()
	window.queue_free()
	viewer.queue_free()


#A paid venture whose fare is the whole bank with the return on foot: the window is ready and the dispatch goes.
static func _case_whole_bank_venture(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var entry: BoardEntry = GameState.board.entry(view.entry_id)
	_pin_distance(view, AIR_KM)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	entry.merc_min = view.merc_min
	await GuiFixtures.ready_team(window, host)
	var paid: String = ""
	for key: String in window.venture_keys():
		if paid == "" and key != Reachability.FOOT and _leg_cost(window, key) > 0:
			paid = key
	var fare: int = _leg_cost(window, paid) if paid != "" else 0
	var held: int = GameState.bank_notes
	GameState.bank_notes = fare
	window._refresh()
	await host.get_tree().process_frame
	if paid != "":
		window.pick_travel(0, paid)
	await host.get_tree().process_frame
	var total: int = window.travel_total()
	var ready: bool = window.ready_to_dispatch()
	var sent: bool = window.commit()
	var made: ActiveRun = window._last_run
	await host.get_tree().process_frame
	await _walk_dialogs(window, host)
	TestFixtures.check(res, "a paid venture whose fare is the whole bank with a walking return is ready and dispatches",
		paid != "" and ready and sent and made != null and made.travel_mode == paid
		and made.return_mode == Reachability.FOOT and GameState.bank_notes == fare - total,
		"mode %s fare %d total %d ready %s sent %s bank %d" % [paid, fare, total, ready, sent, GameState.bank_notes])
	GameState.bank_notes = held
	if is_instance_valid(window):
		window.queue_free()
	viewer.queue_free()


#A team holding a price discount on a paid venture sees the discounted fare wherever the window reads one (the tile, the
#total, the preview row, the affordability test and the ranking) and is charged exactly that fare.
static func _case_team_price(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var entry: BoardEntry = GameState.board.entry(view.entry_id)
	_pin_distance(view, AIR_KM)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	entry.merc_min = view.merc_min
	var team: Array[int] = await GuiFixtures.ready_team(window, host)
	var paid: String = ""
	var bare_fare: int = 0
	for key: String in window.venture_keys():
		var fare: int = _leg_cost(window, key)
		if key != Reachability.FOOT and PriceLookup.category_of(key) != "" and fare > bare_fare:
			paid = key
			bare_fare = fare
	var merc: MercenaryData = GameState.merc_by_uid(team[0]) if not team.is_empty() else null
	if paid == "" or merc == null:
		TestFixtures.check(res, "a team price discount shows in the window's fares", false,
			"paid '%s' merc %s" % [paid, str(merc)])
		window.queue_free()
		viewer.queue_free()
		return
	var held: int = GameState.bank_notes
	var home_fare: int = _leg_cost(window, Reachability.FOOT)
	var party: Array = window.team_mercs(window.team_uids())
	var mode: Dictionary = GuiTypes.travel_mode(paid)
	merc.cost_modifiers[PriceLookup.category_of(paid)] = TEAM_PRICE_CUT
	var cut_fare: int = DispatchLogic.travel_cost(mode, window.team_size(), window.contract.merc_min,
		window.contract.distance_km, -1, party)
	GameState.bank_notes = bare_fare * 4
	window.pick_travel(0, paid)
	window._refresh()
	await host.get_tree().process_frame
	var tile: TravelButton = window.venture_selector.button_for(paid)
	var line: String = window.preview_panel.travel_costs_row.value_text()
	TestFixtures.check(res, "the pinned posting bills the paid venture less at the team's discount",
		cut_fare < bare_fare, "mode %s bare %d cut %d" % [paid, bare_fare, cut_fare])
	TestFixtures.check(res, "the total, the tile and the preview row read the discounted fare",
		window.travel_total() == cut_fare + home_fare and tile != null and tile.cost_value() == cut_fare
		and line == "-%d" % (cut_fare + home_fare),
		"total %d want %d, tile %d, line %s" % [window.travel_total(), cut_fare + home_fare,
		-1 if tile == null else tile.cost_value(), line])
	GameState.bank_notes = cut_fare
	window._refresh()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a bank holding only the discounted fare passes the affordability test",
		window.fares_ok() and window.ready_to_dispatch() and not tile.disabled,
		"fares ok %s ready %s disabled %s bank %d fare %d" % [window.fares_ok(), window.ready_to_dispatch(),
		tile.disabled, GameState.bank_notes, cut_fare])
	var only: Array[String] = [paid]
	var ranked: Dictionary = DispatchTravel.outbound_for(window.contract, window.team_size(), only, -1, {}, party)
	var unranked: Dictionary = DispatchTravel.outbound_for(window.contract, window.team_size(), only, -1, {})
	TestFixtures.check(res, "the ranking reads the discounted fare against the bank",
		ranked.get("mode", "") == paid and int(ranked.get("cost", -1)) == cut_fare and unranked.is_empty(),
		"ranked %s unranked %s" % [str(ranked), str(unranked)])
	GameState.bank_notes = cut_fare - 1
	window._refresh()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a bank one note under the discounted fare is barred for cost",
		not window.fares_ok() and tile.disabled and tile.reason_text() == TravelSelector.REASON_COST,
		"fares ok %s disabled %s reason %s" % [window.fares_ok(), tile.disabled, tile.reason_text()])
	GameState.bank_notes = cut_fare
	window._refresh()
	await host.get_tree().process_frame
	var total: int = window.travel_total()
	var labels: Array[String] = []
	var tap: Callable = func(_delta: int, reason: String, label: String) -> void:
		if reason == GameState.REASON_TRAVEL:
			labels.append(label)
	GameState.money_logged.connect(tap)
	var sent: bool = window.commit()
	GameState.money_logged.disconnect(tap)
	var made: ActiveRun = window._last_run
	await host.get_tree().process_frame
	await _walk_dialogs(window, host)
	TestFixtures.check(res, "the run is charged the fare the window showed, taken off once",
		sent and made != null and made.travel_cost == total and GameState.bank_notes == cut_fare - total,
		"sent %s fare %d total %d bank %d want %d" % [sent, -1 if made == null else made.travel_cost, total,
		GameState.bank_notes, cut_fare - total])
	TestFixtures.check(res, "the ledger row of the run names the saving the window showed",
		labels.size() == 1 and labels[0].ends_with(" (fare -%d)" % (bare_fare - cut_fare)),
		"labels %s want saving %d" % [str(labels), bare_fare - cut_fare])
	merc.cost_modifiers.erase(PriceLookup.category_of(paid))
	GameState.bank_notes = held
	if is_instance_valid(window):
		window.queue_free()
	viewer.queue_free()


#A posting an hour from its deadline: the horse tile goes dead as arriving too late and, with the team seated, the
#hint says no venture reaches in time.
static func _case_late_venture(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var entry: BoardEntry = GameState.board.entry(view.entry_id)
	_pin_distance(view, LATE_KM)
	entry.deadline_minute = CampaignClock.now() + LATE_MINUTES
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	var placed: Array[int] = await GuiFixtures.ready_team(window, host)
	var horse: TravelButton = window.venture_selector.button_for("horse")
	TestFixtures.check(res, "an hour from the deadline the horse tile is dead as arriving too late",
		horse != null and horse.visible and horse.disabled
		and horse.reason_text() == TravelSelector.REASON_LATE,
		"horse %s" % ("missing" if horse == null else "visible %s disabled %s reason %s"
		% [horse.visible, horse.disabled, horse.reason_text()]))
	var hint: String = window.action_bar.hint_text()
	TestFixtures.check(res, "with the team seated and no venture in time the hint says none reaches",
		placed.size() == view.merc_min and window.venture_keys().is_empty()
		and hint == "No venture reaches in time",
		"placed %d of %d in time %s hint %s" % [placed.size(), view.merc_min, str(window.venture_keys()), hint])
	window.queue_free()
	viewer.queue_free()


#The action bar reads the odds and gates Dispatch and Clear on the state of the form.
static func _case_action_bar(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	await host.get_tree().process_frame
	var bar: ActionBar = window.action_bar
	TestFixtures.check(res, "the dispatch window carries an action bar", bar is ActionBar,
		"bar %s" % bar)
	TestFixtures.check(res, "the three small actions measure 86 by 36",
		_is_size(bar.optimize_button, 86.0, 36.0) and _is_size(bar.clear_button, 86.0, 36.0)
		and _is_size(bar.cancel_button, 86.0, 36.0),
		"optimize %s clear %s cancel %s" % [bar.optimize_button.size, bar.clear_button.size,
		bar.cancel_button.size])
	TestFixtures.check(res, "the Dispatch tile measures 190 by 56",
		_is_size(bar.dispatch_button, 190.0, 56.0), "dispatch %s" % bar.dispatch_button.size)
	TestFixtures.check(res, "an empty team leaves Dispatch dead and Clear dim",
		bar.dispatch_button.disabled and bar.clear_button.disabled
		and is_equal_approx(bar.clear_button.modulate.a, ActionBar.CLEAR_DIM),
		"dispatch %s clear %s alpha %.2f" % [bar.dispatch_button.disabled,
		bar.clear_button.disabled, bar.clear_button.modulate.a])
	GuiFixtures.fill_team(window)
	await host.get_tree().process_frame
	var odds: int = window.current_odds()
	var band: Color = GuiTypes.odds_color(odds)
	TestFixtures.check(res, "the odds label reads the window odds in its band colour",
		bar.odds_label.text == "%d%%" % odds
		and bar.odds_label.get_theme_color(&"font_color").is_equal_approx(band),
		"label %s odds %d colour %s" % [bar.odds_label.text, odds,
		bar.odds_label.get_theme_color(&"font_color")])
	TestFixtures.check(res, "a legal team turns Dispatch green and Clear live",
		not bar.dispatch_button.disabled
		and bar.dispatch_button.kind == &"go"
		and not bar.clear_button.disabled
		and is_equal_approx(bar.clear_button.modulate.a, 1.0),
		"dispatch %s clear %s alpha %.2f" % [bar.dispatch_button.disabled,
		bar.clear_button.disabled, bar.clear_button.modulate.a])
	TestFixtures.check(res, "the four action bar buttons are the shared BevelButton scene",
		bar.optimize_button is BevelButton and bar.clear_button is BevelButton
		and bar.cancel_button is BevelButton and bar.dispatch_button is BevelButton
		and bar.optimize_button.kind == &"blue" and bar.cancel_button.kind == &"danger"
		and bar.optimize_button.text == "Optimize" and bar.clear_button.text == "Clear"
		and bar.cancel_button.text == "Cancel" and bar.dispatch_button.text == "Dispatch",
		"optimize %s clear %s cancel %s dispatch %s" % [bar.optimize_button, bar.clear_button,
		bar.cancel_button, bar.dispatch_button])
	window.queue_free()
	viewer.queue_free()


#A seated merc whose dispatch rule sits above the window odds keeps the slot, leaves Dispatch dead and names the
#refusal in the hint; at the window odds the team goes.
static func _case_refusing_merc(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	window.contract.contract = window.contract.contract.duplicate() as ContractData
	window.contract.contract.local = false
	GuiFixtures.fill_team(window)
	await host.get_tree().process_frame
	var bar: ActionBar = window.action_bar
	var odds: int = window.current_odds()
	var merc: MercenaryData = GameState.merc_by_uid(window.team[0])
	var ready: bool = window.ready_to_dispatch()
	TraitDSL.apply_dsl_to_merc(merc, "dispatch:min_odds:%d" % (odds + 1), "Gate Test Trait")
	window._refresh()
	await host.get_tree().process_frame
	var want: String = "%s refuses: odds under %d%%" % [merc.merc_name, odds + 1]
	TestFixtures.check(res, "a refusing merc keeps the slot, Dispatch goes dead and the hint names the refusal",
		ready and window.team[0] == merc.merc_uid and bar.dispatch_button.disabled and bar.hint_text() == want,
		"ready %s seated %s disabled %s hint '%s' want '%s'" % [ready, window.team[0] == merc.merc_uid,
		bar.dispatch_button.disabled, bar.hint_text(), want])
	merc.dispatch_min_odds = odds
	window._refresh()
	await host.get_tree().process_frame
	TestFixtures.check(res, "at the window odds the rule lets the team go",
		not bar.dispatch_button.disabled and bar.hint_text() == "",
		"disabled %s hint '%s'" % [bar.dispatch_button.disabled, bar.hint_text()])
	merc.dispatch_min_odds = 0
	window.queue_free()
	viewer.queue_free()


#Every dispatch dialog answers safely on the first button and carries on with the last.
static func _case_dialog_kinds(res: Dictionary, host: Node) -> void:
	_fresh()
	var busy_before: Array[int] = _busy_now()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	var quit: Array[bool] = [false]
	window.cancelled.connect(func() -> void: quit[0] = true)
	window.action_bar.cancel_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a clean form cancels with no dialog at all",
		quit[0] and not window.confirm().visible,
		"cancelled %s visible %s" % [quit[0], window.confirm().visible])
	GuiFixtures.fill_team(window)
	await host.get_tree().process_frame
	window.action_bar.optimize_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Optimize asks with Go Back beside an amber Continue",
		_dialog_reads(window.confirm(), ["Go Back", "Continue"],
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.WARN]),
		_dialog_text(window.confirm()))
	window.confirm().press(0)
	await host.get_tree().process_frame
	window.action_bar.clear_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Clear asks with Cancel beside a red Yes",
		_dialog_reads(window.confirm(), ["Cancel", "Yes"],
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.BAD]),
		_dialog_text(window.confirm()))
	window.confirm().press(0)
	await host.get_tree().process_frame
	window.action_bar.cancel_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Cancel over a filled team asks with Go Back beside a red Yes",
		_dialog_reads(window.confirm(), ["Go Back", "Yes"],
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.BAD]),
		_dialog_text(window.confirm()))
	window.confirm().press(0)
	await host.get_tree().process_frame
	window._ask_next_step(10, "")
	await host.get_tree().process_frame
	TestFixtures.check(res, "the warning asks with Go Back beside a red Continue Anyway",
		_dialog_reads(window.confirm(), ["Go Back", "Continue Anyway"],
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.BAD]),
		_dialog_text(window.confirm()))
	window.confirm().press(0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "backing out of the warning drops the ladder",
		not window.confirm().visible and _same_busy(busy_before),
		"visible %s busy %s was %s" % [window.confirm().visible, str(_busy_now()),
		str(busy_before)])
	window._ask_next_step(10, "")
	await host.get_tree().process_frame
	window.confirm().press(window.confirm().button_count() - 1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "carrying the warning on lands on the recap",
		window.confirm().visible and window.confirm().title == "Dispatch This Team?"
		and window.confirm().title != "Caution",
		"title %s visible %s" % [window.confirm().title, window.confirm().visible])
	window.confirm().press(0)
	await host.get_tree().process_frame
	window._ask_next_step(30, "")
	await host.get_tree().process_frame
	TestFixtures.check(res, "the caution asks with Go Back beside an amber Continue",
		_dialog_reads(window.confirm(), ["Go Back", "Continue"],
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.WARN]),
		_dialog_text(window.confirm()))
	window.confirm().press(window.confirm().button_count() - 1)
	await host.get_tree().process_frame
	var recap: ConfirmDialog = window.confirm()
	TestFixtures.check(res, "the caution carries on to the recap",
		recap.visible and recap.title == "Dispatch This Team?",
		"title %s visible %s" % [recap.title, recap.visible])
	TestFixtures.check(res, "the recap asks with Cancel beside a green Let's Go!",
		_dialog_reads(recap, ["Cancel", "Let's Go!"],
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.GO]), _dialog_text(recap))
	TestFixtures.check(res, "only the recap reward row draws a note glyph",
		recap.stat_has_glyph(2) and not recap.stat_has_glyph(0)
		and not recap.stat_has_glyph(1),
		"glyphs %s %s %s" % [recap.stat_has_glyph(0), recap.stat_has_glyph(1),
		recap.stat_has_glyph(2)])
	recap.press(0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "backing out of the recap dispatches nobody",
		not recap.visible and _same_busy(busy_before),
		"busy %s was %s" % [str(_busy_now()), str(busy_before)])
	window._ask_next_step(80, "final")
	await host.get_tree().process_frame
	window.confirm().press(window.confirm().button_count() - 1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the receipt stands on one green OK",
		_dialog_reads(window.confirm(), ["OK"], [ConfirmDialog.Kind.GO])
		and window.confirm().title == "Team Dispatched!",
		"title %s %s" % [window.confirm().title, _dialog_text(window.confirm())])
	window.confirm().press(0)
	await host.get_tree().process_frame
	if is_instance_valid(window):
		window.queue_free()
	viewer.queue_free()


#The dispatch window, its recap and its receipt keep every figure whole and readable.
static func _case_legibility(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var root: Window = host.get_tree().root
	var kept: Vector2i = root.size
	root.size = screen
	await TestFixtures.frames(host, 2)
	var tag: String = "legibility %dx%d" % [screen.x, screen.y]
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	GuiFixtures.fill_team(window)
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var bar: ActionBar = window.action_bar
	var odds_texts: Array[String] = []
	for node: Node in GuiFixtures.collect(bar, Label):
		var label: Label = node as Label
		if label.is_visible_in_tree() and label.text.contains("%"):
			odds_texts.append(label.text)
	TestFixtures.check(res, tag + ": the action bar shows the odds once",
		window.ready_to_dispatch() == (window._hint() == "") and odds_texts.size() == 1,
		"odds labels %s hint '%s'" % [odds_texts, window._hint()])
	TestFixtures.check(res, tag + ": odds above zero fill at least one meter cell",
		SuccessMeter.filled_cells(1) == 1 and SuccessMeter.filled_cells(0) == 0
		and SuccessMeter.filled_cells(100) == SuccessMeter.CELL_COUNT,
		"cells %d %d" % [SuccessMeter.filled_cells(1), SuccessMeter.filled_cells(0)])
	var dialog: ConfirmDialog = preload("res://Scenes/GUI/Shared/ConfirmDialog.tscn").instantiate()
	host.add_child(dialog)
	dialog.ask_recap("Recap", "", [], window.recap_stats(21), ["Back", "Go"])
	await host.get_tree().process_frame
	var odds_value: Label = dialog._stat_values[0]
	var time_value: Label = dialog._stat_values[1]
	TestFixtures.check(res, tag + ": the recap odds read larger than the time row in the pixel caps font",
		odds_value.text == "21%"
		and odds_value.get_theme_font_size(&"font_size") > time_value.get_theme_font_size(&"font_size")
		and odds_value.get_theme_font(&"font") == GuiStyle.SILK
		and time_value.get_theme_font(&"font") == GuiStyle.SILK,
		"odds %s %d time %d" % [odds_value.text, odds_value.get_theme_font_size(&"font_size"),
		time_value.get_theme_font_size(&"font_size")])
	TestFixtures.check(res, tag + ": the recap time is the run span",
		time_value.text == window.span_text(), "time %s span %s" % [time_value.text, window.span_text()])
	dialog.queue_free()
	TestFixtures.check(res, tag + ": the receipt names the run span on one line break",
		window._dispatched_text().count("\n") == 1 and not window._dispatched_text().contains("\r")
		and window._dispatched_text().ends_with("\nTime to complete: %s." % window.span_text()),
		window._dispatched_text())
	var deadline: Label = window.summary.deadline_label
	var stars_left: float = window.summary.stars.get_global_rect().position.x
	TestFixtures.check(res, tag + ": the deadline shows whole with a gap before the stars",
		not deadline.clip_text and deadline.size.x + 0.5 >= deadline.get_minimum_size().x
		and deadline.get_global_rect().end.x + 10.0 <= stars_left,
		"deadline %s end %.1f stars %.1f" % [deadline.text, deadline.get_global_rect().end.x, stars_left])
	var row: DispatchRosterItem = window.roster_panel().first_free_row()
	if row == null:
		row = GuiFixtures.collect(window.roster_panel(), DispatchRosterItem)[0] as DispatchRosterItem
	row.name_label.text = "Yasmaq Merginsworth Delacroix"
	await host.get_tree().process_frame
	TestFixtures.check(res, tag + ": a long roster name is trimmed to the shared trim character before the level box",
		row.name_label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
		and row.name_label.ellipsis_char == GuiStyle.TRIM_CHAR and row.tradition_label.ellipsis_char == GuiStyle.TRIM_CHAR
		and row.name_label.get_global_rect().end.x <= row.level_badge.get_global_rect().position.x,
		"name end %.1f level %.1f" % [row.name_label.get_global_rect().end.x,
		row.level_badge.get_global_rect().position.x])
	var roster_count: Label = window.roster_panel().head.count_label
	var name_size: int = row.name_label.get_theme_font_size(&"font_size")
	TestFixtures.check(res, tag + ": both counts draw at the list label size",
		roster_count.get_theme_font_size(&"font_size") >= name_size
		and window.team_count.get_theme_font_size(&"font_size") >= name_size,
		"roster %d team %d name %d" % [roster_count.get_theme_font_size(&"font_size"),
		window.team_count.get_theme_font_size(&"font_size"), name_size])
	var row_lift: float = row.stars.empty_color.get_luminance() - _fill_behind(row.stars).get_luminance()
	var slot_stars: Stars = window.slot_at(0).stars
	var slot_lift: float = slot_stars.empty_color.get_luminance() - _fill_behind(slot_stars).get_luminance()
	TestFixtures.check(res, tag + ": empty match stars stand out from the panel behind them",
		row_lift >= STAR_LIFT and slot_lift >= STAR_LIFT,
		"row lift %.3f slot lift %.3f" % [row_lift, slot_lift])
	var lead: TeamSlot = window.slot_at(0)
	var room: float = float(TeamSlot.SLOT_WIDTH - TeamSlot.RING_WIDTH * 2)
	var slot: TeamSlot = window.slot_at(window.slots - 1)
	slot.set_offered(TeamSlot.slot_roles())
	var role_ok: bool = true
	var widest: float = 0.0
	for role_name: String in TeamSlot.slot_roles():
		slot.set_role(role_name)
		var toggle: Button = slot.role_option.toggle
		var width: float = slot.role_text_width(toggle.get_theme_font_size(&"font_size"))
		widest = maxf(widest, width)
		var trimmed: bool = toggle.clip_text and toggle.text_overrun_behavior == TextServer.OVERRUN_TRIM_CHAR
		if width > room and not trimmed:
			role_ok = false
	TestFixtures.check(res, tag + ": every role name fits its slot header or is cut at a whole letter", role_ok,
		"room %.1f widest %.1f" % [room, widest])
	TestFixtures.check(res, tag + ": a slot with no trait rows hides the Top Traits caption",
		_caption_hides(lead), "caption %s" % lead.traits_caption.visible)
	window.queue_free()
	viewer.queue_free()
	await host.get_tree().process_frame
	root.size = kept


#The fill of the nearest panel under the control that paints one.
static func _fill_behind(control: Control) -> Color:
	var node: Node = control.get_parent()
	while node is Control:
		var box: StyleBoxFlat = (node as Control).get_theme_stylebox(&"panel") as StyleBoxFlat
		if (node is PanelContainer or node is Panel) and box != null and box.bg_color.a > 0.0:
			return box.bg_color
		node = node.get_parent()
	return Color.BLACK


static func _caption_hides(slot: TeamSlot) -> bool:
	var empty: Array[Dictionary] = []
	slot.set_member(slot.view, slot.match_stars, empty, empty)
	return not slot.traits_caption.visible


static func _is_size(node: Control, wide: float, high: float) -> bool:
	return absf(node.size.x - wide) <= 1.0 and absf(node.size.y - high) <= 1.0


static func _dialog_reads(dialog: ConfirmDialog, labels: Array, kinds: Array) -> bool:
	if dialog == null or not dialog.visible or dialog.button_count() != labels.size():
		return false
	if absf(dialog.box.size.x - dialog.box_width) > 0.5:
		return false
	var read: Array[String] = dialog.button_labels()
	for i: int in labels.size():
		if read[i] != String(labels[i]) or dialog.button_kind(i) != int(kinds[i]):
			return false
	return true


static func _dialog_text(dialog: ConfirmDialog) -> String:
	if dialog == null:
		return "no dialog"
	var kinds: Array[int] = []
	for i: int in dialog.button_count():
		kinds.append(dialog.button_kind(i))
	return "visible %s labels %s kinds %s width %.1f" % [dialog.visible,
		str(dialog.button_labels()), str(kinds), dialog.box.size.x]


#Readies a team on the posting, closes the posting behind the window and presses Dispatch.
#lost collects the ids the window reports failed; team receives the placed uids.
static func _dispatch_closed(viewer: ContractViewer, view: ContractView, host: Node, lost: Array[int],
		team: Array[int] = []) -> DispatchWindow:
	var window: DispatchWindow = await _open_window(viewer, view, host)
	team.assign(await GuiFixtures.ready_team(window, host))
	window.failed.connect(func(entry_id: int) -> void: lost.append(entry_id))
	GameState.reject(view.entry_id)
	await host.get_tree().process_frame
	window.action_bar.dispatch_button.pressed.emit()
	await host.get_tree().process_frame
	return window


#A posting that closed behind the window fails the dispatch and stays on the board.
static func _case_failed(res: Dictionary, host: Node) -> void:
	_fresh()
	var busy_before: Array[int] = _busy_now()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	var lost: Array[int] = []
	var team: Array[int] = []
	var window: DispatchWindow = await _dispatch_closed(viewer, view, host, lost, team)
	var severities: Dictionary = {}
	var titles: Array[String] = await _walk_dialogs(window, host, severities)
	var told: int = int(severities.get("Dispatch failed", -1))
	TestFixtures.check(res, "a closed posting fails the dispatch in blue",
		titles.size() > 0 and titles[titles.size() - 1] == "Dispatch failed"
		and told == ConfirmDialog.Severity.INFO,
		"titles %s severity %d" % [str(titles), told])
	TestFixtures.check(res, "the failure names the posting it could not take",
		lost == [view.entry_id], "lost %s" % str(lost))
	var still: bool = _view_by_id(view.entry_id) != null
	TestFixtures.check(res, "a failed posting is already off the board",
		not still and GameState.board.entry(view.entry_id) == null,
		"listed %s" % still)
	TestFixtures.check(res, "nobody left and no notes were charged",
		_same_busy(busy_before) and _none_busy(team),
		"busy %s was %s" % [str(_busy_now()), str(busy_before)])
	TestFixtures.check(res, "the window closes and the viewer moves on",
		not viewer.window().is_open() and viewer.selected_id != view.entry_id,
		"open %s selected %d" % [viewer.window().is_open(), viewer.selected_id])
	viewer.queue_free()


#Walks the ladder on its last button until the named receipt is the dialog on screen.
static func _walk_to(window: DispatchWindow, title: String, host: Node) -> bool:
	await _walk_dialogs(window, host, {}, title)
	return is_instance_valid(window) and window.confirm().visible \
		and window.confirm().title == title


#Esc on a receipt reports the dispatch the receipt already stands for.
static func _case_receipt_escape(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await _open_window(viewer, view, host)
	await GuiFixtures.ready_team(window, host)
	var runs: Array[ActiveRun] = []
	window.dispatched.connect(func(contract_run: ActiveRun) -> void: runs.append(contract_run))
	window.action_bar.dispatch_button.pressed.emit()
	await host.get_tree().process_frame
	var reached: bool = await _walk_to(window, "Team Dispatched!", host)
	var receipt: ConfirmDialog = window.confirm()
	TestFixtures.check(res, "the receipt stands above every other frame",
		reached and GuiFrameStack.top() == receipt, "reached %s" % reached)
	TestFixtures.push_cancel(host)
	await host.get_tree().process_frame
	TestFixtures.check(res, "Esc on the receipt still hands over the run",
		runs.size() == 1 and (not is_instance_valid(receipt) or not receipt.visible),
		"runs %d" % runs.size())
	viewer.queue_free()
	await host.get_tree().process_frame
	var second_viewer: ContractViewer = await _fresh_viewer(host)
	var lost_view: ContractView = _first_open(second_viewer)
	var lost: Array[int] = []
	var failed_window: DispatchWindow = await _dispatch_closed(second_viewer, lost_view, host, lost)
	var told: bool = await _walk_to(failed_window, "Dispatch failed", host)
	var notice: ConfirmDialog = failed_window.confirm()
	TestFixtures.check(res, "the failure notice stands above every other frame",
		told and GuiFrameStack.top() == notice, "told %s" % told)
	TestFixtures.push_cancel(host)
	await host.get_tree().process_frame
	TestFixtures.check(res, "Esc on the failure notice still names the lost posting",
		lost == [lost_view.entry_id]
		and (not is_instance_valid(notice) or not notice.visible),
		"lost %s" % str(lost))
	second_viewer.queue_free()


#The viewer walks the rows the player sees, not the board behind them.
static func _case_next_available(res: Dictionary, host: Node) -> void:
	_fresh()
	GuiFixtures.fill_board()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	_set_rule(viewer, "show_expired", true)
	await host.get_tree().process_frame
	var ids: Array[int] = viewer.list().listed_ids()
	TestFixtures.check(res, "listed_ids reads the rows in the order they are drawn",
		ids.size() >= 3 and ids == _ids(viewer.list().listed()),
		"ids %d rows %d" % [ids.size(), viewer.list().row_count()])
	var middle: BoardEntry = GameState.board.entry(ids[1])
	_close_entry(middle, BoardEntry.STATUS_EXPIRED)
	await host.get_tree().process_frame
	ids = viewer.list().listed_ids()
	TestFixtures.check(res, "a closed row keeps its place while its option is on",
		ids.size() >= 3 and ids[1] == middle.id, "ids %s" % str(ids))
	TestFixtures.check(res, "next_available steps over the closed row",
		viewer.next_available(ids[0]) == ids[2],
		"next %d wanted %d" % [viewer.next_available(ids[0]), ids[2]])
	viewer.queue_free()


#The description tokens name the place, not the demonym.
static func _case_description_tokens(res: Dictionary, host: Node) -> void:
	await host.get_tree().process_frame
	var place: LocationData = LocationData.new()
	place.location_name = "Harrow"
	var filled: String = ContractGenerator.fill_description(
		"Rescue [target.name] from [location_a.name]", place, null)
	TestFixtures.check(res, "the description fills the location name token",
		filled == "Rescue [target.name] from Harrow", "text %s" % filled)


#The roster row is the 68 px image card.
static func _case_row_layout(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	await host.get_tree().process_frame
	var row: ContractListItem = viewer.list().row_at(0)
	TestFixtures.check(res, "a roster row stands 68 px tall",
		row.custom_minimum_size.y >= 68.0, "height %.1f" % row.custom_minimum_size.y)
	var box: ContractImageBox = row.image_box()
	TestFixtures.check(res, "the row image box is 56 px square",
		box != null and box.size.x >= 56.0 and box.size.y >= 56.0,
		"size %s" % [box.size if box != null else Vector2.ZERO])
	TestFixtures.check(res, "the row status band sits on top of the image",
		absf(row.strip_label.get_parent().global_position.y - box.global_position.y) <= 1.0,
		"band %.1f image %.1f" % [row.strip_label.get_parent().global_position.y,
		box.global_position.y])
	TestFixtures.check(res, "the row reward reads the number alone",
		not row.reward_label.text.ends_with("N") and row.reward_label.text.is_valid_int(),
		"reward %s" % row.reward_label.text)
	var title: Label = row.name_label
	title.text = "Accompany me through the northern marshes and back again"
	await host.get_tree().process_frame
	var wide: float = title.get_theme_font(&"font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		title.get_theme_font_size(&"font_size")).x
	TestFixtures.check(res, "a long contract title is cut to the shared trim character inside the row",
		title.clip_text and title.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
		and title.ellipsis_char == GuiStyle.TRIM_CHAR and wide > title.size.x
		and title.get_global_rect().end.x <= row.get_global_rect().end.x,
		"text %.1f label %.1f" % [wide, title.size.x])
	row.selected = true
	await host.get_tree().process_frame
	TestFixtures.check(res, "a selected row rings in orange",
		row.fx_active() and row.hi == GuiColors.ORANGE and row.lo == GuiColors.ORANGE,
		"hi %s lo %s" % [row.hi, row.lo])
	viewer.queue_free()


#The detail page fits on one screen, with chips, flat cards and 54 px buttons.
static func _case_detail_layout(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	viewer.select_entry(view.entry_id)
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var detail: ContractDetail = viewer.detail()
	TestFixtures.check(res, "the detail page carries no scroll of its own",
		detail.get_node_or_null("Scroll") == null, "scroll found")
	var buttons: DecisionButtons = detail.decisions()
	var bottom: float = buttons.global_position.y + buttons.size.y
	var limit: float = viewer.global_position.y + viewer.size.y
	TestFixtures.check(res, "the decision row fits inside the viewer",
		bottom <= limit + 0.5, "bottom %.1f limit %.1f" % [bottom, limit])
	TestFixtures.check(res, "both decision buttons stand 54 px tall",
		buttons.accept_button.size.y >= 54.0 and buttons.reject_button.size.y >= 54.0,
		"accept %.1f reject %.1f" % [buttons.accept_button.size.y,
		buttons.reject_button.size.y])
	TestFixtures.check(res, "Reject stands left of Accept",
		buttons.reject_button.get_index() < buttons.accept_button.get_index()
		and buttons.reject_button.global_position.x + buttons.reject_button.size.x
		<= buttons.accept_button.global_position.x,
		"reject x %.1f accept x %.1f" % [buttons.reject_button.global_position.x,
		buttons.accept_button.global_position.x])
	TestFixtures.check(res, "the detail mark draws five pixels per art pixel in an 80 px box",
		detail.status_mark().mark_scale == ContractDetail.DETAIL_MARK_SCALE
		and ContractDetail.DETAIL_MARK_SCALE == 5
		and detail.status_mark().custom_minimum_size == Vector2(80, 80),
		"scale %d box %s" % [detail.status_mark().mark_scale,
		detail.status_mark().custom_minimum_size])
	var first: RecommendedList = detail.list(0)
	TestFixtures.check(res, "a recommended entry rides on a slot chip",
		first.row_count() == 0 or first.chip_at(0) is SlotChip,
		"rows %d chip %s" % [first.row_count(), first.chip_at(0)])
	TestFixtures.check(res, "each recommended block keeps a scroll well",
		detail.recommended.size.y > 0.0 and first.well() is ScrollContainer
		and detail.list(1).well() is ScrollContainer
		and detail.list(2).well() is ScrollContainer,
		"height %.1f" % detail.recommended.size.y)
	var traditions: RecommendedList = detail.list(2)
	var trad_rows: int = traditions.row_count()
	TestFixtures.check(res, "a recommended tradition rides the shared module",
		trad_rows == 0 or (traditions.module_at(0) is TraditionModule
			and traditions.chip_at(0) == null),
		"rows %d module %s chip %s" % [trad_rows, traditions.module_at(0),
			traditions.chip_at(0)])
	var wide: bool = true
	var laid_out: bool = true
	for i: int in trad_rows:
		var module: TraditionModule = traditions.module_at(i)
		if module == null:
			wide = false
			continue
		if absf(module.size.x - traditions.rows.size.x) > 1.0:
			wide = false
		var mod_rect: Rect2 = module.get_global_rect()
		var sig_rect: Rect2 = module.sigil().get_global_rect()
		if not mod_rect.encloses(sig_rect):
			laid_out = false
		if sig_rect.end.x > module.name_label().global_position.x:
			laid_out = false
	TestFixtures.check(res, "every tradition module fills the well row", wide,
		"rows %d well %.1f first %.1f" % [trad_rows, traditions.rows.size.x,
			traditions.module_at(0).size.x if trad_rows > 0 else 0.0])
	TestFixtures.check(res, "every tradition module keeps its sigil left of the name", laid_out,
		"rows %d" % trad_rows)
	buttons.set_state(GuiTypes.ContractStatus.AVAILABLE, true)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a queued posting leaves Cancel Dispatch alone on the row",
		not buttons.accept_button.visible and not buttons.reject_button.visible
		and buttons.cancel_button.visible
		and buttons.cancel_button.size.x >= 0.9 * buttons.size.x,
		"cancel %.1f row %.1f" % [buttons.cancel_button.size.x, buttons.size.x])
	TestFixtures.check(res, "an open posting names its deadline date",
		detail.deadline_text().begins_with("Deadline "),
		"deadline %s" % detail.deadline_text())
	TestFixtures.check(res, "the stars carry the difficulty word as a hover tip",
		detail.stars.tooltip_text == view.difficulty_name(),
		"tip %s" % detail.stars.tooltip_text)
	var card: StatCard = detail.card(ContractDetail.CARD_URGENCY)
	TestFixtures.check(res, "the urgency card never reads empty",
		GuiTypes.URGENCY_NAMES.values().has(card.value_text()), "value '%s'" % card.value_text())
	var completion: StatCard = detail.card(ContractDetail.CARD_COMPLETION)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the completion and urgency cards give their value a width",
		completion.value_label.size.x > 0.0
		and completion.value_label.text == StatCard.hours_text(view.completion_hours)
		and card.value_label.size.x > 0.0 and card.value_label.text == card.value_text(),
		"completion %.1f %s urgency %.1f %s" % [completion.value_label.size.x,
			completion.value_label.text, card.value_label.size.x, card.value_label.text])
	var distance: StatCard = detail.card(ContractDetail.CARD_DISTANCE)
	TestFixtures.check(res, "the distance card puts its location beside the value",
		distance.note_inline_label.visible and not distance.note_label.visible,
		"inline %s stacked %s" % [distance.note_inline_label.visible,
		distance.note_label.visible])
	var note_top: float = distance.note_inline_label.global_position.y
	var value_top: float = distance.value_label.global_position.y
	TestFixtures.check(res, "the location shares the value's line",
		absf(note_top - value_top) <= 8.0,
		"note %.1f value %.1f" % [note_top, value_top])
	view.local = true
	detail.set_view(view)
	var local_text: String = distance.value_text()
	var local_label: String = distance.value_label.text
	view.local = false
	detail.set_view(view)
	TestFixtures.check(res, "detail_local_distance",
		local_text == "Local" and local_label == "Local" and distance.value_text() == "%d km" % view.distance_km,
		"local %s label %s plain %s" % [local_text, local_label, distance.value_text()])
	viewer.queue_free()


#Each decision button carries its own fill and a solid white glyph.
static func _case_decision_colors(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	viewer.select_entry(view.entry_id)
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var buttons: DecisionButtons = viewer.detail().decisions()
	var fills: Array[Color] = [DecisionButtons.ACCEPT_FILL, DecisionButtons.REJECT_FILL,
		DecisionButtons.CANCEL_FILL]
	var names: Array[String] = ["accept", "reject", "cancel"]
	var faces: Array[BevelButton] = [buttons.accept_button, buttons.reject_button,
		buttons.cancel_button]
	for i: int in faces.size():
		TestFixtures.check(res, "the %s button wears its own fill" % names[i],
			faces[i] is BevelButton and faces[i].fill == fills[i],
			"fill %s" % [faces[i].fill])
	TestFixtures.check(res, "the bevels follow each button's fill",
		buttons.accept_button.hi != buttons.reject_button.hi,
		"accept %s reject %s" % [buttons.accept_button.hi, buttons.reject_button.hi])
	var glyph: TextureRect = buttons.accept_button.get_node_or_null(
		DecisionButtons.GLYPH_NODE) as TextureRect
	var img: Image = null
	if glyph != null and glyph.texture != null:
		img = glyph.texture.get_image()
	var fill: int = 0
	var ring: int = 0
	var stray: int = 0
	if img != null:
		for y: int in img.get_height():
			for x: int in img.get_width():
				var px: Color = img.get_pixel(x, y)
				if px.a < 0.5:
					continue
				if px.is_equal_approx(DecisionButtons.GLYPH_FILL):
					fill += 1
				elif px.is_equal_approx(DecisionButtons.SHADOW_COLOR):
					ring += 1
				else:
					stray += 1
	TestFixtures.check(res, "the accept glyph is solid white inside a one pixel ink ring",
		fill > 0 and ring > 0 and stray == 0,
		"fill %d ring %d stray %d" % [fill, ring, stray])
	TestFixtures.check(res, "the accept glyph is check_lg outlined at three px per art px",
		glyph != null and glyph.texture == Icons.solid_outlined("check_lg",
		DecisionButtons.GLYPH_FILL, DecisionButtons.SHADOW_COLOR,
		DecisionButtons.GLYPH_SCALE, true)
		and glyph.texture.get_size() == Vector2(45, 36),
		"texture %s" % [Vector2.ZERO if glyph == null or glyph.texture == null
		else glyph.texture.get_size()])
	var cross: TextureRect = buttons.reject_button.get_node_or_null(
		DecisionButtons.GLYPH_NODE) as TextureRect
	TestFixtures.check(res, "the reject glyph is x_lg outlined at the same scale",
		cross != null and cross.texture == Icons.solid_outlined("x_lg",
		DecisionButtons.GLYPH_FILL, DecisionButtons.SHADOW_COLOR,
		DecisionButtons.GLYPH_SCALE, true)
		and cross.texture.get_size() == Vector2(42, 42),
		"texture %s" % [Vector2.ZERO if cross == null or cross.texture == null
		else cross.texture.get_size()])
	viewer.queue_free()


#A drop lands anywhere on the slot and the drag carries the merc's full-body sprite.
static func _case_drag_ghost(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	var slot: TeamSlot = window.slot_at(1)
	var forwarded: Array[Control] = slot.forwarded_controls()
	TestFixtures.check(res, "the slot forwards drops from the controls that cover it",
		forwarded.has(slot.empty_button) and forwarded.has(slot.role_option.toggle)
		and forwarded.has(slot.remove_button),
		"forwarded %s" % [_names(forwarded)])
	var all_stop: bool = true
	for control: Control in forwarded:
		if control.mouse_filter != Control.MOUSE_FILTER_STOP:
			all_stop = false
	TestFixtures.check(res, "only the controls that would swallow a drop forward one",
		all_stop and not forwarded.is_empty(), "forwarded %s" % [_names(forwarded)])
	var missed: Array[Control] = []
	_stop_descendants(slot, forwarded, missed)
	TestFixtures.check(res, "no control under the slot is left to swallow a drop",
		missed.is_empty(), "missed %s" % [_names(missed)])
	var strips: Array[TraitRow] = _all_trait_rows(slot)
	var strips_pass: bool = strips.size() == 4
	var strip_modes: Array[int] = []
	for strip_row: TraitRow in strips:
		strip_modes.append(strip_row.stars.mouse_filter)
		if strip_row.stars.mouse_filter != Control.MOUSE_FILTER_PASS:
			strips_pass = false
	TestFixtures.check(res, "the trait star strips and the portrait pass the pointer on so the slot keeps its hover",
		strips_pass and slot.portrait.mouse_filter == Control.MOUSE_FILTER_PASS,
		"filters %s portrait %d" % [strip_modes, slot.portrait.mouse_filter])
	var row: DispatchRosterItem = window.roster_panel().first_free_row()
	var ghost: MercDragGhost = MercDragGhost.build(row.view)
	host.add_child(ghost)
	await host.get_tree().process_frame
	var carried: MercPortrait = ghost.portrait()
	TestFixtures.check(res, "the ghost carries the merc's full-body sprite",
		carried != null and carried.full_body and carried.pixel_size == MercDragGhost.GHOST_SIZE
		and carried.merc_uid == row.view.uid and not carried.show_badge,
		"portrait %s" % [carried])
	TestFixtures.check(res, "the sprite hangs centred under the cursor",
		carried.position == -Vector2(MercDragGhost.GHOST_SIZE, MercDragGhost.GHOST_SIZE) * 0.5
		and ghost.custom_minimum_size == Vector2(MercDragGhost.GHOST_SIZE, MercDragGhost.GHOST_SIZE),
		"position %s min %s" % [carried.position, ghost.custom_minimum_size])
	TestFixtures.check(res, "the held sprite is nearly opaque and takes no mouse",
		is_equal_approx(ghost.modulate.a, MercDragGhost.GHOST_ALPHA)
		and ghost.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and carried.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"alpha %.2f" % ghost.modulate.a)
	ghost.queue_free()
	row._get_drag_data(Vector2(10.0, 10.0))
	TestFixtures.check(res, "the dragged roster row dims while it is held",
		row.is_held() and is_equal_approx(row.modulate.a, DispatchRosterItem.HELD_ALPHA),
		"held %s alpha %.2f" % [row.is_held(), row.modulate.a])
	row.notification(Control.NOTIFICATION_DRAG_END)
	TestFixtures.check(res, "the roster row comes back when the drag ends",
		not row.is_held() and is_equal_approx(row.modulate.a, 1.0),
		"held %s alpha %.2f" % [row.is_held(), row.modulate.a])
	window.place(row.merc_uid(), 1)
	await host.get_tree().process_frame
	slot._get_drag_data(Vector2(20.0, 20.0))
	TestFixtures.check(res, "the dragged slot dims while it is held",
		slot.is_held() and is_equal_approx(slot.filled_box.modulate.a, TeamSlot.HELD_ALPHA),
		"held %s alpha %.2f" % [slot.is_held(), slot.filled_box.modulate.a])
	slot.notification(Control.NOTIFICATION_DRAG_END)
	TestFixtures.check(res, "the slot comes back when the drag ends",
		not slot.is_held() and is_equal_approx(slot.filled_box.modulate.a, 1.0),
		"held %s alpha %.2f" % [slot.is_held(), slot.filled_box.modulate.a])
	await _live_drag_checks(res, host, window.roster_panel().first_free_row(), "a roster row")
	await _live_drag_checks(res, host, slot if slot.merc_uid() != 0 else null, "a filled team slot")
	window.queue_free()
	viewer.queue_free()


#A drag driven through the viewport the way a mouse sends it: the ghost must be attached and drawn over every frame.
#A slot is pressed on its portrait, which passes the pointer up to the slot.
static func _live_drag_checks(res: Dictionary, host: Node, live: Control, from: String) -> void:
	MercDragGhost.clear_last_preview()
	if live == null:
		TestFixtures.check(res, "%s is there to drag" % from, false, "none")
		return
	var uid: int = int(live.call("merc_uid"))
	var vp: Viewport = host.get_viewport()
	var at: Vector2 = live.get_global_rect().get_center()
	if live is TeamSlot:
		at = (live as TeamSlot).portrait.get_global_rect().get_center()
	var press: InputEventMouseButton = _left_button(true)
	press.position = at
	press.global_position = at
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	vp.push_input(press, true)
	await host.get_tree().process_frame
	var step: Vector2 = Vector2(12.0, 0.0)
	for i: int in 4:
		var motion := InputEventMouseMotion.new()
		motion.position = at + step * float(i + 1)
		motion.global_position = motion.position
		motion.relative = step
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		vp.push_input(motion, true)
		await host.get_tree().process_frame
	var ghost: MercDragGhost = MercDragGhost.last_preview
	var carried: MercPortrait = ghost.portrait() if ghost != null else null
	TestFixtures.check(res, "a live drag from %s hands the viewport the merc's ghost" % from,
		vp.gui_is_dragging() and ghost != null and ghost.is_inside_tree()
		and carried != null and carried.merc_uid == uid,
		"dragging %s ghost %s" % [vp.gui_is_dragging(), ghost])
	TestFixtures.check(res, "the live ghost from %s is drawn over every open frame" % from,
		ghost != null and ghost.top_level and ghost.z_index > GuiFrameStack.MAX_Z,
		"z %d top %s" % [ghost.z_index if ghost != null else -1, ghost.top_level if ghost != null else false])
	var release: InputEventMouseButton = _left_button(false)
	release.position = at
	release.global_position = at
	vp.push_input(release, true)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the ghost leaves when the live drag from %s ends" % from,
		not vp.gui_is_dragging() and MercDragGhost.last_preview == null,
		"dragging %s ghost %s" % [vp.gui_is_dragging(), MercDragGhost.last_preview])
	MercDragGhost.clear_last_preview()


static func _names(controls: Array[Control]) -> Array[String]:
	var out: Array[String] = []
	for control: Control in controls:
		out.append(str(control.name))
	return out


#Every STOP Control under the slot that never took the forwarding, so none can eat a drop.
static func _stop_descendants(node: Node, known: Array[Control], missed: Array[Control]) -> void:
	for child: Node in node.get_children():
		var control: Control = child as Control
		if control == null:
			continue
		if control.mouse_filter == Control.MOUSE_FILTER_STOP and not known.has(control):
			missed.append(control)
		_stop_descendants(control, known, missed)


#The header band, the role dropdown, the empty prompt and the trait rows a slot carries.
static func _case_slot_roles(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	await host.get_tree().process_frame
	var lead: TeamSlot = window.slot_at(0)
	var band: StyleBoxFlat = lead.leader_band.get_theme_stylebox("panel") as StyleBoxFlat
	TestFixtures.check(res, "slot 0 wears the orange Leader band and carries no dropdown",
		lead.leader_band.visible and lead.leader_label.text == ContractResultData.ROLE_LEADER.to_upper()
		and band != null and band.bg_color.to_html(false) == TeamSlot.LEADER_COLOR.to_html(false)
		and not lead.role_option.visible and lead.role() == ContractResultData.ROLE_LEADER,
		"band %s" % lead.leader_label.text)
	TestFixtures.check(res, "the header band stands 24 px tall across the slot",
		is_equal_approx(lead.header.size.y, float(TeamSlot.HEADER_HEIGHT))
		and is_equal_approx(lead.header.size.x, lead.size.x - float(TeamSlot.RING_WIDTH) * 2.0),
		"head %s in %s" % [lead.header.size, lead.size])
	var below: TeamSlot = window.slot_at(1)
	var listed: Array[String] = []
	for option: Dictionary in below.role_option.options:
		listed.append(String(option.get("label", "")))
	TestFixtures.check(res, "a slot below the leader lists the offered roles with Support picked",
		not listed.is_empty() and listed[0] == DispatchWindow.SUPPORT_ROLE and listed == DispatchWindow.roles_for(view.contract)
		and below.role() == TeamSlot.DEFAULT_ROLE and not below.leader_band.visible
		and below.role_option.button_text() == TeamSlot.DEFAULT_ROLE,
		"roles %s" % str(listed))
	var role_toggle: Button = below.role_option.toggle
	var arrow: Texture2D = role_toggle.icon
	var hover: StyleBoxFlat = role_toggle.get_theme_stylebox("hover") as StyleBoxFlat
	var plain: StyleBoxFlat = role_toggle.get_theme_stylebox("normal") as StyleBoxFlat
	var margin: float = plain.content_margin_right if plain != null else 0.0
	TestFixtures.check(res, "the role dropdown wears a cream arrow clear of the X",
		arrow != null and role_toggle.icon_alignment == HORIZONTAL_ALIGNMENT_RIGHT
		and arrow.get_size() == Vector2(10, 6)
		and OptionDropdown.CARET_COLOR == GuiColors.CREAM
		and arrow == Icons.tinted("caret_down", OptionDropdown.CARET_COLOR, 2, true)
		and is_equal_approx(margin, float(TeamSlot.ARROW_MARGIN)) and margin >= 26.0,
		"arrow %s margin %.1f" % [arrow.get_size() if arrow != null else Vector2.ZERO, margin])
	TestFixtures.check(res, "a pickable role wears the raised bevel and lights up on hover",
		below.bevel.visible and not lead.bevel.visible
		and below.bevel.px == 2
		and below.bevel.sides == (BevelButton.BEVEL_TOP | BevelButton.BEVEL_BOTTOM)
		and below.bevel.hi.to_html(false) == GuiColors.BLUE_HI.to_html(false)
		and below.bevel.lo.to_html(false) == GuiColors.BLUE_LO.to_html(false)
		and hover != null and hover.bg_color.to_html(false) == "3b6fb6",
		"bevels %s %s hover %s" % [below.bevel.visible, lead.bevel.visible,
		hover.bg_color if hover != null else Color.BLACK])
	TestFixtures.check(res, "an empty slot shows the atlas plus over the prompt",
		below.empty_button.visible and below.plus_icon is IconRect
		and below.plus_icon.icon_id == "plus" and below.plus_icon.pixel_scale == 4
		and below.plus_icon.trimmed
		and below.plus_icon.tint.to_html(false) == TeamSlot.DASH_COLOR.to_html(false)
		and below.plus_icon.texture != null
		and below.plus_icon.texture.get_size() == Vector2(20, 20)
		and below.prompt_label.text == TeamSlot.EMPTY_TEXT,
		"plus %s" % below.plus_icon.icon_id)
	TestFixtures.check(res, "slot 0 reads Required and tags the Leader in orange",
		lead.caption_label.text == TeamSlot.REQUIRED_TEXT and lead.caption_dot.visible
		and lead.caption_tag.visible and lead.caption_tag.text == ContractResultData.ROLE_LEADER
		and lead.caption_label.get_theme_color("font_color") == TeamSlot.LEADER_COLOR
		and lead.caption_dot.color.to_html(false) == TeamSlot.LEADER_COLOR.to_html(false),
		"caption %s" % lead.caption_label.text)
	var spare: TeamSlot = window.slot_at(2)
	TestFixtures.check(res, "a slot under merc_min reads Required, the slots past it Optional",
		below.caption_label.text == TeamSlot.REQUIRED_TEXT and not below.caption_tag.visible
		and below.caption_label.get_theme_color("font_color") == TeamSlot.LEADER_COLOR
		and spare.caption_label.text == "Optional"
		and spare.caption_label.get_theme_color("font_color") == TeamSlot.OPTIONAL_TEXT_COLOR,
		"slot 2 %s" % spare.caption_label.text)
	var first: int = window.roster_panel().first_free_row().merc_uid()
	window.place(first, 0)
	var second: int = window.roster_panel().first_free_row().merc_uid()
	window.place(second, 1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a filled slot shows a 56 px portrait beside the badge",
		below.portrait.pixel_size == TeamSlot.PORTRAIT_SIZE and below.filled_box.visible
		and below.remove_button.visible and below.remove_button.text == ""
		and below.remove_button.icon == CloseX.icon(CloseX.SCALE_MINI)
		and below.remove_button.icon.get_size() == Vector2(12, 12)
		and below.remove_button.custom_minimum_size == Vector2(20, 20)
		and below.remove_button.size == Vector2(20, 20),
		"portrait %d" % below.portrait.pixel_size)
	var own_ok: bool = below.trait_rows().size() == TeamSlot.TRAIT_ROWS
	var shown_rows: int = 0
	for row: TraitRow in below.trait_rows():
		if not row.visible:
			continue
		shown_rows += 1
		if row.stars == null or row.is_shared():
			own_ok = false
		if row.name_label.has_theme_color_override("font_color"):
			own_ok = false
	TestFixtures.check(res, "a filled slot carries two trait rows, each with its stars",
		own_ok and below.traits_caption.visible == (shown_rows > 0 or below.divider.visible)
		and below.traits_caption.text == "Top Traits",
		"rows %d shown %d caption %s" % [below.trait_rows().size(), shown_rows, below.traits_caption.visible])
	var below_view: MercView = window._view_of(second)
	TestFixtures.check(res, "a filled slot reads the first name and keeps the rest for the tooltip",
		below.name_label.text == TeamSlot.first_name(below_view.name)
		and not below.name_label.text.contains(" ")
		and below.tooltip_text.begins_with(below_view.name)
		and below.tooltip_text.contains("Level %d" % below_view.level)
		and below.tooltip_text.contains(below_view.tradition)
		and TeamSlot.first_name("Denbir Bulirga") == "Denbir"
		and TeamSlot.first_name("Solo") == "Solo" and TeamSlot.first_name("") == "",
		"shown '%s' of '%s'" % [below.name_label.text, below_view.name])
	var leader_view: MercView = window._view_of(first)
	var wanted: Array[Dictionary] = []
	for lent: Dictionary in MatchScore.merc_rows(view.contract, below_view.merc, leader_view.merc):
		if bool(lent["shared"]):
			wanted.append(lent)
	var lent_ok: bool = below.divider.visible == (wanted.size() > 0)
	for i: int in below.shared_rows().size():
		var row: TraitRow = below.shared_rows()[i]
		if i >= wanted.size():
			if row.visible:
				lent_ok = false
			continue
		if not row.visible or row.trait_name() != TeamSlot.row_text(wanted[i]):
			lent_ok = false
		if not row.is_shared() or not row.tooltip_text.contains(TraitRow.SHARED_TIP):
			lent_ok = false
		if row.name_label.get_theme_color("font_color").to_html(false) != GuiColors.ORANGE.to_html(false):
			lent_ok = false
	TestFixtures.check(res, "the leader lends their top traits to the slot below, named orange",
		lent_ok, "wanted %d first %s" % [wanted.size(), below.shared_rows()[0].trait_name()])
	TestFixtures.check(res, "the leader slot borrows nothing",
		not lead.divider.visible and not lead.shared_rows()[0].visible
		and not lead.shared_rows()[1].visible, "divider %s" % lead.divider.visible)
	var shown: int = 0
	for i: int in window.slot_count():
		if window.slot_at(i).visible:
			shown += 1
	TestFixtures.check(res, "five slots each hold the fixed 120 px column",
		shown == 5 and absf(below.size.x - float(TeamSlot.SLOT_WIDTH)) <= 0.5
		and below.get_combined_minimum_size().x <= float(TeamSlot.SLOT_WIDTH) + 0.5,
		"shown %d width %.1f min %.1f" % [shown, below.size.x,
		below.get_combined_minimum_size().x])
	below.clear_member()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a cleared slot drops the tooltip with the merc",
		below.tooltip_text.is_empty() and lead.tooltip_text.begins_with(leader_view.name),
		"empty '%s'" % below.tooltip_text)
	window.queue_free()
	viewer.queue_free()


#Required roles lock slots 1 and 2 to their role; the team waits until both hold a merc.
static func _case_required_slots(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var named: Array[String] = ["Guide", "Driver"]
	view.contract = view.contract.duplicate() as ContractData
	view.contract.roles = named
	view.contract.required_roles = named.duplicate()
	TestFixtures.add_mercs(4 - GameState.mercs.size())
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	await host.get_tree().process_frame
	var guide: TeamSlot = window.slot_at(1)
	var driver: TeamSlot = window.slot_at(2)
	TestFixtures.check(res, "required roles lock slots 1 and 2 to their role",
		window.locked_count == 2 and window.is_locked(1) and window.is_locked(2) and not window.is_locked(3)
		and guide.role() == "Guide" and driver.role() == "Driver"
		and guide.role_option.disabled and driver.role_option.disabled and not window.slot_at(3).role_option.disabled,
		"locked %d roles %s %s" % [window.locked_count, guide.role(), driver.role()])
	TestFixtures.check(res, "a locked slot reads Required and tags its role",
		guide.caption_label.text == TeamSlot.REQUIRED_TEXT and guide.caption_tag.visible
		and guide.caption_tag.text == "Guide" and driver.caption_tag.text == "Driver"
		and not window.slot_at(3).caption_tag.visible,
		"caption %s tag %s" % [guide.caption_label.text, guide.caption_tag.text])
	window.set_role(1, DispatchWindow.SUPPORT_ROLE)
	TestFixtures.check(res, "a locked slot refuses a role change", window.roles[1] == "Guide",
		"role %s" % window.roles[1])
	var leader_uid: int = window.roster_panel().first_free_row().merc_uid()
	window.place(leader_uid, 0)
	var spare_uid: int = window.roster_panel().first_free_row().merc_uid()
	window.place(spare_uid, 3)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an empty locked slot keeps the team home and names the role",
		not window.ready_to_dispatch() and window._hint() == "Fill the Guide slot",
		"hint %s" % window._hint())
	var guide_uid: int = window.roster_panel().first_free_row().merc_uid()
	window.place(guide_uid, 1)
	var driver_uid: int = window.roster_panel().first_free_row().merc_uid()
	window.place(driver_uid, 2)
	await host.get_tree().process_frame
	var travel_ok: bool = window.venture_keys().has(str(window.venture_mode.get("key", ""))) and window.fares_ok()
	TestFixtures.check(res, "filled locked slots free the team",
		window.locked_filled() and window.ready_to_dispatch() == travel_ok
		and not window._hint().begins_with("Fill"), "hint %s" % window._hint())
	window.swap_slots(1, 3)
	TestFixtures.check(res, "a swap with a locked slot moves the mercs and keeps the role",
		window.roles[1] == "Guide" and window.roles[3] == DispatchWindow.SUPPORT_ROLE
		and window.team[1] == spare_uid and window.team[3] == guide_uid,
		"roles %s" % str(window.roles))
	window.swap_slots(1, 3)
	window.commit()
	var carried: Dictionary = {}
	if window._last_run != null:
		for member: TeamMember in window._last_run.team:
			carried[member.merc_uid] = member.role
	TestFixtures.check(res, "the committed members carry the locked roles",
		carried.get(guide_uid, "") == "Guide" and carried.get(driver_uid, "") == "Driver"
		and carried.get(leader_uid, "") == ContractResultData.ROLE_LEADER, "roles %s" % str(carried))
	window.clear_team()
	TestFixtures.check(res, "clearing keeps the locked roles and stays clean",
		window.roles[1] == "Guide" and window.roles[2] == "Driver" and not window.is_dirty(),
		"roles %s dirty %s" % [str(window.roles), window.is_dirty()])
	window.optimize()
	TestFixtures.check(res, "optimize keeps the locked roles",
		window.roles[1] == "Guide" and window.roles[2] == "Driver", "roles %s" % str(window.roles))
	window.queue_free()
	viewer.queue_free()


#The trait rows scroll inside the filled body, so a long list never pushes the slot open.
static func _case_trait_scroll(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	await host.get_tree().process_frame
	window.optimize()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var slot: TeamSlot = window.slot_at(1)
	var inside: bool = slot.traits_scroll.is_ancestor_of(slot.divider)
	for row: TraitRow in _all_trait_rows(slot):
		if not slot.traits_scroll.is_ancestor_of(row):
			inside = false
	TestFixtures.check(res, "the five trait rows and their divider live in the trait scroll",
		inside and slot.traits_scroll.mouse_filter == Control.MOUSE_FILTER_PASS
		and slot.traits_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO
		and slot.traits_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"inside %s filter %d" % [inside, slot.traits_scroll.mouse_filter])
	TestFixtures.check(res, "the trait scroll bar takes the slot's drop forwarding",
		slot.forwarded_controls().has(slot.traits_scroll.get_v_scroll_bar()),
		"forwarded %s" % str(_names(slot.forwarded_controls())))
	var fits: bool = true
	var worst: String = ""
	for i: int in window.slot_count():
		var each: TeamSlot = window.slot_at(i)
		if not each.is_filled():
			continue
		var body: Control = each.filled_box.get_parent() as Control
		var want: float = each.filled_box.get_combined_minimum_size().y
		worst += " %d %.1f of %.1f" % [i, want, body.size.y]
		if want > body.size.y + 0.5:
			fits = false
	TestFixtures.check(res, "the filled stack asks for no more height than the body gives",
		fits and not worst.is_empty(), "filled%s" % worst)
	var bar: VScrollBar = slot.traits_scroll.get_v_scroll_bar()
	TestFixtures.check(res, "every trait name fits its column at 8 px or trims to an ellipsis",
		_names_fit(slot), "bar %.1f rows%s" % [bar.size.x, _trait_report(slot)])
	window.queue_free()
	viewer.queue_free()


#Both own rows and both lent rows of one slot, in the order the list holds them.
static func _all_trait_rows(slot: TeamSlot) -> Array[TraitRow]:
	var out: Array[TraitRow] = []
	for row: TraitRow in slot.trait_rows():
		out.append(row)
	for row: TraitRow in slot.shared_rows():
		out.append(row)
	return out


static func _names_fit(slot: TeamSlot) -> bool:
	for row: TraitRow in _all_trait_rows(slot):
		if not row.visible:
			continue
		if row.name_font_px() > TraitRow.NAME_FONT_PX:
			return false
		if row.name_font_px() < TraitRow.NAME_MIN_FONT_PX:
			return false
		if row.shown_name() == row.trait_name():
			continue
		if row.name_font_px() != TraitRow.NAME_MIN_FONT_PX:
			return false
		if not row.shown_name().ends_with(TraitRow.ELLIPSIS):
			return false
	return true


#The fit of each visible trait name, for the log: the size it settled on and what it shows.
static func _trait_report(slot: TeamSlot) -> String:
	var out: String = ""
	for row: TraitRow in _all_trait_rows(slot):
		if not row.visible:
			continue
		out += " [%d px %.1f wide '%s' of '%s']" % [row.name_font_px(), row.name_label.size.x,
			row.shown_name(), row.trait_name()]
	return out


#The role caption and the portrait box are all one crew column keeps.
static func _crew_stack_count(crew: ActiveCrew) -> int:
	if crew.columns.get_child_count() == 0:
		return -1
	return crew.columns.get_child(0).get_child(0).get_child_count()


static func _crew_has_name(crew: ActiveCrew) -> bool:
	if crew.columns.get_child_count() == 0:
		return false
	for child: Node in crew.columns.get_child(0).get_child(0).get_children():
		var label: Label = child as Label
		if label != null and label.theme_type_variation == &"ListSecondaryLabel":
			return true
	return false


#The roster row grid, the marks an assigned row wears and the order the sort dropdown offers.
static func _case_roster_rows(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	await host.get_tree().process_frame
	var panel: DispatchRoster = window.roster_panel()
	var row: DispatchRosterItem = panel.row_at(0)
	TestFixtures.check(res, "a roster row carries a 48 px portrait beside a 40x48 badge",
		row.portrait.pixel_size == DispatchRosterItem.PORTRAIT_SIZE
		and row.badge().size_mode == LevelBadge.SizeMode.TILE
		and row.badge().plate_size == Vector2(40, 48) and row.badge().size == Vector2(40, 48),
		"portrait %d badge %s" % [row.portrait.pixel_size, row.badge().size])
	TestFixtures.check(res, "a roster row stands 56 tall",
		is_equal_approx(row.custom_minimum_size.y, 56.0) and is_equal_approx(row.size.y, 56.0),
		"min %.1f live %.1f" % [row.custom_minimum_size.y, row.size.y])
	var lone: Array[int] = [row.merc_uid()]
	var lone_stars: float = MatchScore.odds_stars(_lineup_chance(window, lone))
	TestFixtures.check(res, "the row stars read the merc's odds as the leader of an empty team",
		is_equal_approx(row.stars_value(), lone_stars), "stars %.2f of %.2f" % [row.stars_value(), lone_stars])
	TestFixtures.check(res, "the sort row stands 26 tall beside a 40 px toggle, descending first",
		is_equal_approx(panel.sort_button.custom_minimum_size.y, 26.0)
		and panel.dir_toggle.custom_minimum_size == Vector2(40, 26) and panel.dir_toggle.descending,
		"sort %s dir %s" % [panel.sort_button.custom_minimum_size, panel.dir_toggle.descending])
	TestFixtures.check(res, "the sort list reads Best, Name A-Z, Level, Tradition A-Z",
		DispatchRoster.SORT_OPTIONS == ["Best", "Name A-Z", "Level", "Tradition A-Z"]
		and panel.sort_button.options == DispatchRoster.SORT_OPTIONS
		and DispatchRoster.Sort.LEVEL == 2 and DispatchRoster.Sort.TRADITION == 3,
		"options %s" % str(DispatchRoster.SORT_OPTIONS))
	panel.sort_button.selected = DispatchRoster.Sort.LEVEL
	panel.rebuild()
	await host.get_tree().process_frame
	var level_ok: bool = panel.row_count() > 1
	for i: int in maxi(panel.row_count() - 1, 0):
		if panel.row_at(i).view.level < panel.row_at(i + 1).view.level:
			level_ok = false
	panel.sort_button.selected = DispatchRoster.Sort.TRADITION
	panel.rebuild()
	await host.get_tree().process_frame
	var trad_ok: bool = panel.row_count() > 1
	for i: int in maxi(panel.row_count() - 1, 0):
		if panel.row_at(i).view.tradition < panel.row_at(i + 1).view.tradition:
			trad_ok = false
	TestFixtures.check(res, "Level and Tradition sort by the enum the new order names",
		level_ok and trad_ok, "level %s tradition %s" % [level_ok, trad_ok])
	panel.sort_button.selected = DispatchRoster.Sort.BEST
	panel.rebuild()
	await host.get_tree().process_frame
	var uid: int = panel.row_at(0).merc_uid()
	window.place(uid, 0)
	await host.get_tree().process_frame
	var taken: DispatchRosterItem = GuiFixtures.roster_row(panel, uid)
	TestFixtures.check(res, "an assigned row dims to 0.6 and reads ASSIGNED in green",
		taken != null and taken.is_assigned()
		and is_equal_approx(DispatchRosterItem.ASSIGNED_ALPHA, 0.6)
		and is_equal_approx(taken.modulate.a, DispatchRosterItem.ASSIGNED_ALPHA)
		and taken.status_panel.visible
		and taken.status_text() == DispatchRosterItem.ASSIGNED_TEXT
		and taken.status_label.get_theme_color("font_color").to_html(false)
			== DispatchRosterItem.RING_COLOR.to_html(false),
		"alpha %.2f reads %s" % [taken.modulate.a if taken != null else -1.0,
		taken.status_text() if taken != null else "none"])
	var free_row: DispatchRosterItem = panel.first_free_row()
	TestFixtures.check(res, "a free row reads AVAILABLE in sky over its portrait",
		free_row != null and free_row.status_panel.visible
		and free_row.status_text() == DispatchRosterItem.AVAILABLE_TEXT
		and free_row.status_label.has_theme_color_override("font_color")
		and free_row.status_label.get_theme_color("font_color").to_html(false)
			== DispatchRosterItem.AVAILABLE_COLOR.to_html(false),
		"reads %s" % (free_row.status_text() if free_row != null else "none"))
	var strip: Rect2 = free_row.status_panel.get_global_rect()
	var face: Rect2 = free_row.portrait.get_global_rect()
	TestFixtures.check(res, "the band caps the portrait, full width and STATUS_HEIGHT tall",
		is_equal_approx(strip.position.x, face.position.x)
		and is_equal_approx(strip.position.y, face.position.y)
		and is_equal_approx(strip.size.x, face.size.x)
		and is_equal_approx(strip.size.y, float(DispatchRosterItem.STATUS_HEIGHT)),
		"band %s face %s" % [strip, face])
	var glyph: Font = free_row.status_label.get_theme_font("font")
	var reach: float = glyph.get_string_size(DispatchRosterItem.AVAILABLE_TEXT,
		HORIZONTAL_ALIGNMENT_LEFT, -1, DispatchRosterItem.STATUS_FONT_PX).x
	TestFixtures.check(res, "AVAILABLE fits the portrait at STATUS_FONT_PX",
		reach <= face.size.x + 0.5 and DispatchRosterItem.STATUS_FONT_PX
			== free_row.status_label.get_theme_font_size("font_size"),
		"text %.1f px of %.1f at %d px" % [reach, face.size.x,
		DispatchRosterItem.STATUS_FONT_PX])
	TestFixtures.check(res, "the assigned ring is 3 px of the same green",
		DispatchRosterItem.RING_COLOR == GuiColors.GREEN
		and is_equal_approx(DispatchRosterItem.RING_WIDTH, 3.0),
		"ring %s" % DispatchRosterItem.RING_COLOR)
	window.queue_free()
	viewer.queue_free()


#The picker is an overlay, dimming the window behind a centred box.
static func _case_picker_overlay(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	var picker: MercPicker = window.picker
	TestFixtures.check(res, "the picker stays hidden until a slot asks for it",
		not picker.visible, "visible %s" % picker.visible)
	window.open_picker(0)
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var dim: StyleBoxFlat = picker.backdrop.get_theme_stylebox("panel") as StyleBoxFlat
	TestFixtures.check(res, "the picker dims the window behind it",
		picker.visible and picker.backdrop.visible and dim != null
		and dim.bg_color.is_equal_approx(GuiColors.BACKDROP),
		"backdrop %s" % (dim.bg_color if dim != null else Color()))
	var ring: StyleBoxFlat = picker.box.get_theme_stylebox("panel") as StyleBoxFlat
	TestFixtures.check(res, "the box is 380 wide inside a 520 cap behind an orange ring",
		is_equal_approx(picker.box.size.x, picker.box_width)
		and picker.box.size.y <= picker.max_height and ring != null
		and ring.border_color.to_html(false) == TeamSlot.LEADER_COLOR.to_html(false)
		and ring.border_width_top == 3,
		"box %s" % picker.box.size)
	var rows_ok: bool = picker.row_count() > 0
	for i: int in picker.row_count():
		var portrait: MercPortrait = picker.row_portrait(i)
		if portrait == null or portrait.pixel_size != MercPicker.PORTRAIT_SIZE:
			rows_ok = false
		if not picker.row_text(i).begins_with("LVL "):
			rows_ok = false
		if not is_equal_approx(picker.row_button(i).custom_minimum_size.y,
				float(MercPicker.ROW_HEIGHT)):
			rows_ok = false
	TestFixtures.check(res, "every picker row carries a 40 px portrait over the level line",
		rows_ok, "rows %d first %s" % [picker.row_count(), picker.row_text(0)])
	picker.close_button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the X closes the picker", not picker.visible,
		"visible %s" % picker.visible)
	window.open_picker(0)
	await host.get_tree().process_frame
	picker._on_backdrop_input(_left_button(true))
	TestFixtures.check(res, "a click on the backdrop closes the picker", not picker.visible,
		"visible %s" % picker.visible)
	window.open_picker(0)
	await host.get_tree().process_frame
	var got: Array[int] = []
	picker.picked.connect(func(_uid: int, at: int) -> void: got.append(at))
	var top: int = picker.row_uid(0)
	picker.press_row(top)
	await host.get_tree().process_frame
	TestFixtures.check(res, "picking a row still reports the uid and the slot",
		got == [0] and window.slot_at(0).merc_uid() == top and not picker.visible,
		"got %s uid %d" % [str(got), window.slot_at(0).merc_uid()])
	window.queue_free()
	viewer.queue_free()
#The centre column and its four panels fit the 1280 x 720 test viewport inside a 14 px margin, and
#ask for no more than the 616 px the HUD band leaves, with a full team and with an empty one.
static func _case_window_fit(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await GuiFixtures.wide_window(view, host)
	window.optimize()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var centre: VBoxContainer = window.get_node("Margin/Columns/Centre") as VBoxContainer
	var travel: Control = window.get_node("Margin/Columns/Centre/TravelPanel") as Control
	var team: Control = window.get_node("Margin/Columns/Centre/TeamPanel") as Control
	TestFixtures.check(res, "the centre column asks for no more than the 616 px the HUD band leaves",
		centre.get_combined_minimum_size().y <= 616.0 and centre.size.y <= 692.0,
		"min %.1f live %.1f" % [centre.get_combined_minimum_size().y, centre.size.y])
	TestFixtures.check(res, "the dispatch root asks for the 644 px HUD band height",
		window.custom_minimum_size == Vector2(1280, 644),
		"min %s live %s" % [window.custom_minimum_size, window.size])
	var root_edge: float = window.get_global_rect().end.y - 14.0
	TestFixtures.check(res, "the action bar ends inside the window margin",
		window.action_bar.get_global_rect().end.y <= root_edge + 0.5,
		"bar %.1f limit %.1f" % [window.action_bar.get_global_rect().end.y, root_edge])
	var slots_in: bool = true
	var deepest: float = 0.0
	var filled: int = 0
	for i: int in window.slot_count():
		var slot: TeamSlot = window.slot_at(i)
		if not slot.is_filled():
			continue
		filled += 1
		deepest = maxf(deepest, slot.get_global_rect().end.y)
		if slot.get_global_rect().end.y > team.get_global_rect().end.y + 0.5:
			slots_in = false
	TestFixtures.check(res, "every filled slot ends inside the team panel",
		filled > 0 and slots_in,
		"filled %d slot %.1f panel %.1f" % [filled, deepest, team.get_global_rect().end.y])
	TestFixtures.check(res, "the four panels keep the design heights",
		window.summary.size.y <= 84.0 and travel.size.y <= 134.0
		and window.action_bar.size.y <= 91.0,
		"summary %.1f travel %.1f actions %.1f" % [window.summary.size.y, travel.size.y,
		window.action_bar.size.y])
	_check_widths(res, window, "full", true)
	window.clear_team()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	TestFixtures.check(res, "an empty team asks for no more than the same 616 px",
		centre.get_combined_minimum_size().y <= 616.0 and centre.size.y <= 692.0,
		"min %.1f live %.1f" % [centre.get_combined_minimum_size().y, centre.size.y])
	TestFixtures.check(res, "an empty team keeps the action bar inside the margin",
		window.action_bar.get_global_rect().end.y <= root_edge + 0.5,
		"bar %.1f limit %.1f" % [window.action_bar.get_global_rect().end.y, root_edge])
	_check_widths(res, window, "empty", false)
	window.queue_free()
	viewer.queue_free()


#The widths the window fit rests on: the three columns, the fixed slot columns, the shared leg caption,
#the summary badge on the left, the stretched odds meter and the filled slot's face row.
static func _check_widths(res: Dictionary, window: DispatchWindow, tag: String,
		filled: bool) -> void:
	var columns: HBoxContainer = window.get_node("Margin/Columns") as HBoxContainer
	var left: Control = window.get_node("Margin/Columns/Left") as Control
	var centre: Control = window.get_node("Margin/Columns/Centre") as Control
	var right: Control = window.get_node("Margin/Columns/Right") as Control
	TestFixtures.check(res, "%s: the columns row stays inside the 1252 px it is given" % tag,
		columns.size.x <= 1252.5 and columns.get_combined_minimum_size().x <= 1252.0,
		"size %.1f min %.1f" % [columns.size.x, columns.get_combined_minimum_size().x])
	var gaps: float = float(columns.get_theme_constant("separation")) * 2.0
	var spare: float = columns.size.x - left.size.x - right.size.x - gaps
	TestFixtures.check(res, "%s: the centre column takes every px the side columns leave" % tag,
		absf(centre.size.x - spare) <= 0.5 and centre.size.x >= 730.0
		and centre.get_combined_minimum_size().x <= centre.size.x + 0.5,
		"centre %.1f spare %.1f min %.1f" % [centre.size.x, spare,
		centre.get_combined_minimum_size().x])
	var frame_edge: float = window.get_global_rect().end.x - 14.0
	TestFixtures.check(res, "%s: the preview column ends inside the window margin" % tag,
		right.get_global_rect().end.x <= frame_edge + 0.5
		and right.size.x >= right.get_combined_minimum_size().x - 0.5
		and right == window.preview_of(),
		"right %.1f limit %.1f width %.1f min %.1f" % [right.get_global_rect().end.x,
		frame_edge, right.size.x, right.get_combined_minimum_size().x])
	var slots_ok: bool = window.slot_count() > 0
	var seen: String = ""
	for i: int in window.slot_count():
		var slot: TeamSlot = window.slot_at(i)
		if absf(slot.size.x - float(TeamSlot.SLOT_WIDTH)) > 0.5:
			slots_ok = false
		if absf(slot.position.x - float(i * (TeamSlot.SLOT_WIDTH + 10))) > 0.5:
			slots_ok = false
		seen += " %d:%.0fx%.0f" % [i, slot.position.x, slot.size.x]
	var last: TeamSlot = window.slot_at(window.slot_count() - 1)
	TestFixtures.check(res, "%s: the slots hold their 120 px columns 10 px apart, left first" % tag,
		slots_ok and last.position.x + last.size.x <= window.slot_row.size.x + 0.5,
		"row %.1f slots%s" % [window.slot_row.size.x, seen])
	var out: Label = window.venture_selector.caption_label
	var back: Label = window.return_selector.caption_label
	TestFixtures.check(res, "%s: both legs share one caption column wide enough for the text" % tag,
		absf(out.size.x - back.size.x) <= 0.5
		and out.size.x >= out.get_minimum_size().x - 0.5
		and back.size.x >= back.get_minimum_size().x - 0.5,
		"venture %.1f of %.1f return %.1f of %.1f" % [out.size.x, out.get_minimum_size().x,
		back.size.x, back.get_minimum_size().x])
	var text_box: Control = window.summary.get_node("Pad/Rows/Text") as Control
	TestFixtures.check(res, "%s: the summary level badge stands left of the text block" % tag,
		window.summary.level_badge.position.x < text_box.position.x
		and window.summary.level_badge.size == Vector2(44, 44),
		"badge %.1f text %.1f size %s" % [window.summary.level_badge.position.x,
		text_box.position.x, str(window.summary.level_badge.size)])
	var meter: SuccessMeter = window.action_bar.meter
	TestFixtures.check(res, "%s: the odds meter stretches into the width it is given" % tag,
		meter.stretch and meter.size.x >= 200.0 and meter.size.x <= 240.0,
		"stretch %s width %.1f" % [meter.stretch, meter.size.x])
	if not filled:
		return
	var first: TeamSlot = window.slot_at(0)
	var tradition: TraditionModule = first.tradition_module
	var name_text: Label = tradition.name_label()
	TestFixtures.check(res, "%s: the filled slot pairs a 56 px portrait with the 48 x 56 badge" % tag,
		first.is_filled() and first.portrait.size == Vector2(56, 56)
		and first.level_badge.size == Vector2(48, 56)
		and first.portrait.get_parent() == first.face_row
		and first.level_badge.get_parent() == first.face_row,
		"portrait %s badge %s" % [str(first.portrait.size), str(first.level_badge.size)])
	TestFixtures.check(res, "%s: the slot tradition line runs compact and unclipped" % tag,
		tradition.size_mode == TraditionModule.SizeMode.COMPACT and not name_text.clip_text
		and name_text.size.x >= name_text.get_minimum_size().x - 0.5,
		"mode %d name %.1f min %.1f" % [tradition.size_mode, name_text.size.x,
		name_text.get_minimum_size().x])


#The contract marks, star scale and 644 px root minimums, read once so a regression
#is loud. Both roots fill their parent, so this reads custom_minimum_size, not size.
static func _case_icon_marks(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var window: DispatchWindow = ContractViewer.DISPATCH_SCENE.instantiate()
	TestFixtures.check(res, "the contract roots ask for the 644 px band height",
		viewer.custom_minimum_size == Vector2(1280, 644)
		and window.custom_minimum_size == Vector2(1280, 644),
		"viewer %s window %s" % [viewer.custom_minimum_size,
		window.custom_minimum_size])
	window.queue_free()
	var want: Dictionary = {StatusMark.Mark.CHECK: "check_lg",
		StatusMark.Mark.EXPIRED: "prohibited",
		StatusMark.Mark.THUMBS_DOWN: "thumbs_down",
		StatusMark.Mark.BANG: "alert", StatusMark.Mark.FAILED: "x_lg"}
	var ids_ok: bool = true
	for kind: int in want:
		if StatusMark.id_of(kind) != want[kind]:
			ids_ok = false
	TestFixtures.check(res, "every contract status mark reads its atlas id",
		ids_ok and StatusMark.id_of(StatusMark.Mark.NONE) == "",
		"ids %s" % str(want))
	TestFixtures.check(res, "the detail header stars are x2 at 176 x 32",
		viewer.detail().stars.star_px == 2
		and viewer.detail().stars.custom_minimum_size == Vector2(176, 32),
		"detail %d" % viewer.detail().stars.star_px)
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	GameState.mark_seen(ids[0])
	viewer.detail().set_view(_view_by_id(ids[0]))
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var mark: StatusMark = viewer.detail().status_mark()
	var box: Control = viewer.detail().image
	TestFixtures.check(res, "a settled contract wears the check at eighty pixels",
		mark.kind == StatusMark.Mark.CHECK and mark.size == Vector2(80, 80)
		and mark.icon_rect.pixel_scale == ContractDetail.DETAIL_MARK_SCALE
		and mark.icon_rect.texture != null
		and mark.icon_rect.texture.get_size() == Vector2(80, 80),
		"kind %d box %s scale %d" % [mark.kind, mark.size, mark.icon_rect.pixel_scale])
	TestFixtures.check(res, "the eighty pixel mark sits centred in the portrait box",
		(mark.get_global_rect().get_center()
		- box.get_global_rect().get_center()).length() <= 0.5
		and box.size == Vector2(150, 150),
		"mark %s image %s" % [mark.get_global_rect().get_center(),
		box.get_global_rect().get_center()])
	viewer.queue_free()


#Both decision faces wear the pinned fills, bevels, hover and pressed shades.
static func _case_decision_palettes(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	viewer.select_entry(view.entry_id)
	await host.get_tree().process_frame
	var buttons: DecisionButtons = viewer.detail().decisions()
	var faces: Array[BevelButton] = [buttons.accept_button, buttons.reject_button]
	var names: Array[String] = ["Accept", "Reject"]
	var verbs: Array[String] = ["ACCEPT", "REJECT"]
	for i: int in faces.size():
		var row: Dictionary = DecisionButtons.PALETTES[i]
		TestFixtures.check(res, "%s wears its own hover and pressed shades" % names[i],
			faces[i].hover_fill == row["hover"] and faces[i].pressed_fill == row["pressed"],
			"hover %s pressed %s" % [faces[i].hover_fill, faces[i].pressed_fill])
		TestFixtures.check(res, "%s carries its bevel pair" % names[i],
			faces[i].hi == row["hi"] and faces[i].lo == row["lo"],
			"hi %s lo %s" % [faces[i].hi, faces[i].lo])
		var text: Label = buttons.label_of(faces[i])
		var face: HBoxContainer = faces[i].get_node_or_null(
			DecisionButtons.FACE_NODE) as HBoxContainer
		var glyph: TextureRect = faces[i].get_node_or_null(
			DecisionButtons.GLYPH_NODE) as TextureRect
		TestFixtures.check(res, "%s labels in cream with no text shadow" % names[i],
			text != null and text.get_theme_color("font_color") == DecisionButtons.LABEL_COLOR
			and GuiAcceptTests.text_effect_report(text).is_empty(),
			"label %s" % ("none" if text == null else str(text.get_theme_color("font_color"))))
		TestFixtures.check(res, "%s reads its verb off the face label" % names[i],
			faces[i].text == "" and faces[i].icon == null and text != null
			and text.text == verbs[i] and face != null
			and face.get_theme_constant("separation") == DecisionButtons.FACE_GAP,
			"button %s label %s" % [faces[i].text, "none" if text == null else text.text])
		TestFixtures.check(res, "%s hands the whole face through to the button" % names[i],
			face != null and face.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and glyph != null and glyph.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and text != null and text.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"face %d glyph %d text %d" % [face.mouse_filter if face != null else -1,
			glyph.mouse_filter if glyph != null else -1,
			text.mouse_filter if text != null else -1])
	var accept_row: Dictionary = DecisionButtons.PALETTES[DecisionButtons.ACCEPT]
	var reject_row: Dictionary = DecisionButtons.PALETTES[DecisionButtons.REJECT]
	TestFixtures.check(res, "the two palettes read the pinned design colours",
		accept_row["fill"] == GuiColors.GO_FILL and accept_row["hi"] == GuiColors.GREEN
		and accept_row["lo"] == GuiColors.GO_LO and accept_row["hover"] == Color("#4fb05a")
		and accept_row["pressed"] == GuiColors.GO_LO
		and reject_row["fill"] == GuiColors.DANGER_FILL and reject_row["hi"] == GuiColors.RED
		and reject_row["lo"] == GuiColors.DANGER_LO and reject_row["hover"] == Color("#cc4a36")
		and reject_row["pressed"] == GuiColors.DANGER_LO,
		"accept %s reject %s" % [accept_row["fill"], reject_row["fill"]])
	var accept_glyph: TextureRect = buttons.accept_button.get_node_or_null(
		DecisionButtons.GLYPH_NODE) as TextureRect
	var reject_glyph: TextureRect = buttons.reject_button.get_node_or_null(
		DecisionButtons.GLYPH_NODE) as TextureRect
	TestFixtures.check(res, "both glyphs are drawn and the focus ring is emptied",
		accept_glyph != null and accept_glyph.texture != null and accept_glyph.visible
		and reject_glyph != null and reject_glyph.texture != null and reject_glyph.visible
		and buttons.accept_button.get_theme_stylebox("focus") is StyleBoxEmpty,
		"accept %s reject %s" % [accept_glyph != null and accept_glyph.texture != null,
		reject_glyph != null and reject_glyph.texture != null])
	var cancel_text: Label = buttons.label_of(buttons.cancel_button)
	var cancel_glyph: TextureRect = buttons.cancel_button.get_node_or_null(
		DecisionButtons.GLYPH_NODE) as TextureRect
	TestFixtures.check(res, "Cancel Dispatch keeps its verb and shows no glyph",
		cancel_text != null and cancel_text.text == "CANCEL DISPATCH"
		and buttons.cancel_button.text == "" and cancel_glyph != null
		and cancel_glyph.texture == null and not cancel_glyph.visible,
		"label %s glyph %s" % ["none" if cancel_text == null else cancel_text.text,
		cancel_glyph.visible if cancel_glyph != null else true])
	TestFixtures.check(res, "all three decision buttons are the shared BevelButton scene",
		buttons.accept_button is BevelButton and buttons.reject_button is BevelButton
		and buttons.cancel_button is BevelButton
		and buttons.accept_button.edge == float(DecisionButtons.EDGE_PX)
		and buttons.reject_button.edge == float(DecisionButtons.EDGE_PX)
		and buttons.cancel_button.edge == float(DecisionButtons.EDGE_PX),
		"accept %s reject %s cancel %s" % [buttons.accept_button, buttons.reject_button,
		buttons.cancel_button])
	viewer.queue_free()


#The four ways a settled posting reads, claimed or not, succeeded or failed.
static func _case_shown_status(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	var won: ContractView = _view_by_id(ids[0])
	var lost: ContractView = _view_by_id(ids[1])
	TestFixtures.check(res, "the fixture settles one success and one failure",
		won != null and lost != null and won.outcome == "Succeeded" and lost.outcome == "Failed"
		and won.status == GuiTypes.ContractStatus.COMPLETED
		and lost.status == GuiTypes.ContractStatus.COMPLETED,
		"won %s lost %s" % [won.outcome if won != null else "",
		lost.outcome if lost != null else ""])
	TestFixtures.check(res, "an unclaimed posting reads Complete in orange whichever way it went",
		won.is_unclaimed() and lost.is_unclaimed()
		and won.shown_status() == GuiTypes.ContractStatus.COMPLETED
		and lost.shown_status() == GuiTypes.ContractStatus.COMPLETED
		and won.shown_status_text() == "Complete" and lost.shown_status_text() == "Complete"
		and won.shown_status_color() == GuiColors.ORANGE
		and lost.shown_status_color() == GuiColors.ORANGE,
		"won %s lost %s" % [won.shown_status_text(), lost.shown_status_text()])
	TestFixtures.check(res, "an unclaimed posting wears the bang mark",
		won.shown_mark() == StatusMark.Mark.BANG and lost.shown_mark() == StatusMark.Mark.BANG
		and StatusMark.id_of(StatusMark.Mark.BANG) == "alert"
		and StatusMark.icon_of(StatusMark.Mark.BANG) == Icons.tex("alert"),
		"won %d lost %d" % [won.shown_mark(), lost.shown_mark()])
	TestFixtures.check(res, "an unclaimed posting answers to the Unclaimed Results option",
		ContractList.filter_key(won) == ContractList.UNCLAIMED_KEY
		and ContractList.filter_key(lost) == ContractList.UNCLAIMED_KEY,
		"won %s lost %s" % [ContractList.filter_key(won), ContractList.filter_key(lost)])
	GameState.mark_seen(ids[0])
	GameState.mark_seen(ids[1])
	await host.get_tree().process_frame
	TestFixtures.check(res, "a claimed success stays Completed under the check mark",
		not won.is_unclaimed() and won.shown_status() == GuiTypes.ContractStatus.COMPLETED
		and won.shown_status_text() == GuiTypes.status_text(GuiTypes.ContractStatus.COMPLETED)
		and won.shown_status_color() == GuiTypes.status_color(GuiTypes.ContractStatus.COMPLETED)
		and won.shown_mark() == StatusMark.Mark.CHECK,
		"status %s mark %d" % [won.shown_status_text(), won.shown_mark()])
	TestFixtures.check(res, "a claimed failure turns Failed and red under the big X",
		not lost.is_unclaimed() and lost.shown_status() == GuiTypes.ContractStatus.FAILED
		and lost.shown_status_text() == "Failed"
		and lost.shown_status_color() == GuiColors.RED
		and lost.shown_mark() == StatusMark.Mark.FAILED
		and StatusMark.id_of(StatusMark.Mark.FAILED) == "x_lg"
		and StatusMark.icon_of(StatusMark.Mark.FAILED) == Icons.tex("x_lg"),
		"status %s mark %d" % [lost.shown_status_text(), lost.shown_mark()])
	TestFixtures.check(res, "the board never stores FAILED: only the display status turns",
		lost.status == GuiTypes.ContractStatus.COMPLETED
		and GameState.board.entry(ids[1]).status == BoardEntry.STATUS_FAILED,
		"view %d entry %s" % [lost.status, GameState.board.entry(ids[1]).status])
	TestFixtures.check(res, "a claimed posting answers to its own status option",
		ContractList.filter_key(won) == "show_completed"
		and ContractList.filter_key(lost) == "show_failed",
		"won %s lost %s" % [ContractList.filter_key(won), ContractList.filter_key(lost)])
	viewer.queue_free()


#An opened result answers to the ids its onboarding lines box: the first merc row and the notes earned.
static func _case_result_tags(res: Dictionary, host: Node) -> void:
	_fresh()
	GuiFixtures.fill_board()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	var opened: bool = viewer.open_results(ids[0])
	await host.get_tree().process_frame
	var panel: Control = viewer.results_panel()
	var row: Control = EventTargets.find(ContractViewer.RESULT_ROW_ID)
	var notes: Control = EventTargets.find(ContractViewer.NOTES_ID)
	TestFixtures.check(res, "an opened result tags its first merc row and its notes earned box",
		opened and panel != null and row is ResultRow and panel.is_ancestor_of(row) and row.get_index() == 0
		and notes is NotesEarned and panel.is_ancestor_of(notes),
		"opened %s row %s notes %s" % [opened, row, notes])
	viewer.close_results()
	viewer.queue_free()
	await host.get_tree().process_frame


#Each hl id of the onboarding sheet is an event id a scene node carries or a script tags, the ids EventTargets finds.
static func _case_hl_coverage(res: Dictionary) -> void:
	var text: String = ""
	var paths: Array[String] = _files_under("res://Scenes", ".tscn")
	paths.append_array(_files_under("res://Scripts/GUI", ".gd"))
	for path: String in paths:
		text += FileAccess.get_file_as_string(path)
	var missing: Array[String] = []
	var sheet: String = FileAccess.get_file_as_string("res://TSVs/Onboarding.tsv")
	for line: String in sheet.split("\n", false):
		var cols: PackedStringArray = line.split("\t")
		if cols.size() < 5:
			continue
		for part: String in cols[4].split(";", false):
			if not part.strip_edges().begins_with("hl="):
				continue
			for id: String in part.strip_edges().trim_prefix("hl=").split(",", false):
				var key: String = id.strip_edges()
				if not text.contains('&"%s"' % key) and not missing.has(key):
					missing.append(key)
	TestFixtures.check(res, "every hl id of the onboarding sheet has a control that can answer to it", missing.is_empty(),
		"missing %s" % [missing])
	var classes: Array[String] = []
	for info: Dictionary in ProjectSettings.get_global_class_list():
		classes.append(String(info["class"]))
	var unmet: Array[String] = []
	var listed: int = 0
	var used: String = sheet + FileAccess.get_file_as_string(ONBOARDING_EVENTS_PATH)
	var row_used: bool = false
	for line: String in FileAccess.get_file_as_string(TARGETS_PATH).split("\n", false):
		if line.begins_with("id = &\""):
			row_used = used.contains(line.get_slice("\"", 1))
		if not row_used or (not line.begins_with("find = ") and not line.begins_with("allow = ")):
			continue
		for part: String in line.split("&\"").slice(1):
			var key: String = part.get_slice("\"", 0)
			listed += 1
			if not _answered(key, text, classes) and not unmet.has(key):
				unmet.append(key)
	TestFixtures.check(res, "every find and allow id of the event targets has a control or a scene class that answers to it",
		listed > 0 and unmet.is_empty(), "ids %d, unmet %s" % [listed, unmet])


#A scene_<Class> id answers when the class exists; any other id when a scene or GUI script names it, whole or as a
#prefix it is built from ("loanview_%s").
static func _answered(key: String, text: String, classes: Array[String]) -> bool:
	if key.begins_with(EventTargets.SCENE_PREFIX):
		return classes.has(key.trim_prefix(EventTargets.SCENE_PREFIX))
	var stem: String = key.substr(0, key.rfind("_") + 1)
	return text.contains('&\"%s\"' % key) or (stem != "" and text.contains('\"%s%%s\"' % stem))


static func _files_under(dir: String, ext: String) -> Array[String]:
	var out: Array[String] = []
	for name: String in DirAccess.get_files_at(dir):
		if name.ends_with(ext):
			out.append(dir.path_join(name))
	for sub: String in DirAccess.get_directories_at(dir):
		out.append_array(_files_under(dir.path_join(sub), ext))
	return out


#The unclaimed row keeps its colour; a claimed failure greys out with the big X and the date.
static func _case_result_rows(res: Dictionary, host: Node) -> void:
	_fresh()
	#A full board first, so seed_results settles postings the viewer already lists inside its range picks.
	GuiFixtures.fill_board()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	var lost_id: int = ids[1]
	var view: ContractView = _view_by_id(lost_id)
	var row: ContractListItem = _row_of(viewer.list(), lost_id)
	TestFixtures.check(res, "an unclaimed posting lists at full colour under an orange Complete",
		row != null and row.strip_text() == "Complete"
		and row.strip_color() == GuiColors.ORANGE and row.mark.kind == StatusMark.Mark.BANG
		and row.modulate == Color.WHITE,
		"strip %s mark %d" % [row.strip_text() if row != null else "",
		row.mark.kind if row != null else -1])
	viewer.detail().set_view(view)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the unclaimed detail reads Complete over the bang and the date",
		viewer.detail().status_line() == "Complete"
		and viewer.detail().status_mark().kind == StatusMark.Mark.BANG
		and viewer.detail().date_line() == "Completed on %s"
			% TrynnCalendar.date_text(view.closed_minute),
		"status %s dates %s" % [viewer.detail().status_line(), viewer.detail().date_line()])
	GameState.mark_seen(lost_id)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a claimed failure leaves the board with the Failed option off",
		not viewer.list().has_id(lost_id) and not viewer.list().filter_panel.is_shown("show_failed"),
		"listed %s" % viewer.list().has_id(lost_id))
	_set_rule(viewer, "show_failed", true)
	await host.get_tree().process_frame
	row = _row_of(viewer.list(), lost_id)
	TestFixtures.check(res, "the Failed option greys the row under a red Failed and the big X",
		row != null and row.strip_text() == "Failed"
		and row.strip_color() == GuiColors.RED and row.mark.kind == StatusMark.Mark.FAILED
		and row.modulate == ContractListItem.CLOSED_TINT,
		"strip %s mark %d" % [row.strip_text() if row != null else "",
		row.mark.kind if row != null else -1])
	viewer.detail().set_view(_view_by_id(lost_id))
	await host.get_tree().process_frame
	TestFixtures.check(res, "the claimed failure detail reads Failed on its closing date",
		viewer.detail().status_line() == "Failed"
		and viewer.detail().status_mark().kind == StatusMark.Mark.FAILED
		and viewer.detail().date_line() == "Failed on %s"
			% TrynnCalendar.date_text(view.closed_minute)
		and not viewer.detail().decisions().accept_button.visible,
		"status %s dates %s" % [viewer.detail().status_line(), viewer.detail().date_line()])
	GameState.mark_seen(ids[0])
	_set_rule(viewer, "show_completed", true)
	await host.get_tree().process_frame
	var won_row: ContractListItem = _row_of(viewer.list(), ids[0])
	TestFixtures.check(res, "a claimed success greys out under Completed and the check",
		won_row != null
		and won_row.strip_text() == GuiTypes.status_text(GuiTypes.ContractStatus.COMPLETED)
		and won_row.mark.kind == StatusMark.Mark.CHECK
		and won_row.modulate == ContractListItem.CLOSED_TINT,
		"strip %s mark %d" % [won_row.strip_text() if won_row != null else "",
		won_row.mark.kind if won_row != null else -1])
	viewer.queue_free()


#Completed alone lists the settled postings nobody has opened; Failed alone gives nothing away.
static func _case_completed_option(res: Dictionary, host: Node) -> void:
	_fresh()
	GuiFixtures.fill_board()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	_set_rule(viewer, "show_unclaimed", false)
	await host.get_tree().process_frame
	TestFixtures.check(res, "unclaimed postings leave the board with their option off",
		not viewer.list().has_id(ids[0]) and not viewer.list().has_id(ids[1]),
		"listed %s %s" % [viewer.list().has_id(ids[0]), viewer.list().has_id(ids[1])])
	_set_rule(viewer, "show_completed", true)
	await host.get_tree().process_frame
	TestFixtures.check(res, "Completed alone lists both unclaimed postings",
		viewer.list().has_id(ids[0]) and viewer.list().has_id(ids[1]),
		"listed %s %s" % [viewer.list().has_id(ids[0]), viewer.list().has_id(ids[1])])
	_set_rule(viewer, "show_completed", false)
	_set_rule(viewer, "show_failed", true)
	await host.get_tree().process_frame
	TestFixtures.check(res, "Failed alone lists neither unclaimed posting",
		not viewer.list().has_id(ids[0]) and not viewer.list().has_id(ids[1]),
		"listed %s %s" % [viewer.list().has_id(ids[0]), viewer.list().has_id(ids[1])])
	viewer.queue_free()
	await host.get_tree().process_frame


#The pay tooltip gives nothing away before the results are claimed, then reads the final pay.
static func _case_pay_rows(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	var lost_id: int = ids[1]
	var tip: PayoutTooltip = viewer.detail().payout_tooltip()
	viewer.detail().set_view(_view_by_id(lost_id))
	await host.get_tree().process_frame
	viewer.detail().reward_label.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the pay tooltip stays shut while the results sit unopened",
		not tip.visible, "visible %s" % tip.visible)
	GameState.mark_seen(lost_id)
	await host.get_tree().process_frame
	viewer.detail().set_view(_view_by_id(lost_id))
	await host.get_tree().process_frame
	viewer.detail().reward_label.mouse_entered.emit()
	await host.get_tree().process_frame
	var result: ContractResultData = GameState.result_of(lost_id)
	TestFixtures.check(res, "a claimed posting opens the final pay results",
		tip.visible and tip.is_results() and tip.title_text() == PayoutTooltip.RESULT_TITLE,
		"visible %s title %s" % [tip.visible, tip.title_text()])
	var names: Array[String] = [tip.reward_name.text, tip.expenses_name.text,
		tip.total_name.text, tip.payday_name.text]
	TestFixtures.check(res, "the four rows are renamed for the results",
		names == PayoutTooltip.RESULT_NAMES and not tip.relative_label.visible,
		"names %s" % str(names))
	TestFixtures.check(res, "a failed posting forfeits the reward and still carries the cost",
		result != null and result.reward == 0
		and tip.reward_label.text == PayoutTooltip.notes_text(0)
		and tip.expenses_label.text == PayoutTooltip.notes_text(-result.expenses)
		and tip.expected_total() == PayoutTooltip.notes_text(-result.bonus())
		and tip.guild_income() == PayoutTooltip.notes_text(result.guild_share()),
		"reward %s expenses %s guild %s" % [tip.reward_label.text, tip.expenses_label.text,
		tip.guild_income()])
	GameState.mark_seen(ids[0])
	await host.get_tree().process_frame
	viewer.detail().set_view(_view_by_id(ids[0]))
	await host.get_tree().process_frame
	viewer.detail().reward_label.mouse_entered.emit()
	await host.get_tree().process_frame
	var won: ContractResultData = GameState.result_of(ids[0])
	TestFixtures.check(res, "a claimed success reads the pay it brought in",
		tip.visible and won != null and won.reward > 0
		and tip.reward_label.text == PayoutTooltip.notes_text(won.reward)
		and tip.guild_income() == PayoutTooltip.notes_text(won.guild_share()),
		"reward %s guild %s" % [tip.reward_label.text, tip.guild_income()])
	viewer.queue_free()


#The seven status options, their order, the Unclaimed Results seat and the defaults.
static func _case_filter_options(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var panel: ContractFilterPanel = viewer.list().filter_panel
	var wanted: Array[String] = ["Available", "Active", "Unclaimed Results", "Completed",
		"Failed", "Rejected", "Expired"]
	TestFixtures.check(res, "the filter lists the seven status options in order",
		panel.row_labels() == wanted, "labels %s" % str(panel.row_labels()))
	var seated: bool = panel.row_labels().size() > 2 and panel.row_labels()[2] == "Unclaimed Results"
	for option: Dictionary in ContractFilterPanel.OPTIONS:
		var row: FilterCheckRow = panel.row_of(str(option["key"]))
		if row == null or row.get_parent() != panel.statuses:
			seated = false
	TestFixtures.check(res, "Unclaimed Results sits third, under Active", seated,
		"labels %s" % str(panel.row_labels()))
	var starts: Dictionary = {"show_available": true, "show_active": false,
		"show_completed": false, "show_failed": false, "show_unclaimed": true,
		"show_rejected": false, "show_expired": false}
	var flags: Dictionary = panel.flags()
	var starts_ok: bool = flags.size() == starts.size()
	for key: String in starts:
		var want: bool = bool(starts[key])
		if bool(flags.get(key, not want)) != want:
			starts_ok = false
		if bool(ContractList.DEFAULT_SHOWN.get(key, not want)) != want:
			starts_ok = false
	TestFixtures.check(res, "only Available and Unclaimed Results start on", starts_ok,
		"flags %s" % str(flags))
	TestFixtures.check(res, "the old option Completed (Unclaimed) is gone",
		not panel.row_labels().has("Completed (Unclaimed)")
		and not panel.filter().has("show_closed")
		and ContractFilterPanel.OPTIONS.size() == starts.size(),
		"labels %s" % str(panel.row_labels()))
	TestFixtures.check(res, "each check row mirrors its own export",
		panel.row_of("show_available") != null and panel.row_of("show_available").on
		and panel.row_of("show_failed") != null and not panel.row_of("show_failed").on
		and panel.row_of("show_unclaimed").on,
		"available %s failed %s" % [panel.row_of("show_available").on,
		panel.row_of("show_failed").on])
	panel.row_of("show_failed").toggled.emit(true)
	await host.get_tree().process_frame
	TestFixtures.check(res, "pressing a row writes its export and the list follows",
		panel.is_shown("show_failed") and bool(viewer.list().filter.get("show_failed", false)),
		"export %s list %s" % [panel.is_shown("show_failed"),
		viewer.list().filter.get("show_failed", false)])
	panel.reset()
	await host.get_tree().process_frame
	TestFixtures.check(res, "Reset puts the seven options back to the defaults",
		not panel.is_shown("show_failed") and panel.is_shown("show_available") and not panel.is_shown("show_active")
		and panel.is_shown("show_unclaimed") and not panel.is_shown("show_completed") and not panel.is_shown("show_rejected")
		and not panel.is_shown("show_expired"),
		"failed %s completed %s" % [panel.is_shown("show_failed"), panel.is_shown("show_completed")])
	viewer.queue_free()


#select_entry shows a posting the filter hides, and hide_list drops the board column and narrows
#the viewer to the popup width.
static func _case_reveal(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var hidden_id: int = _first_open(viewer).entry_id
	var entry: BoardEntry = GameState.board.entry(hidden_id)
	_close_entry(entry, BoardEntry.STATUS_REJECTED)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a rejected posting starts hidden",
		not viewer.list().has_id(hidden_id) and not viewer.list().filter_panel.is_shown("show_rejected"),
		"listed %s" % viewer.list().has_id(hidden_id))
	var before: Array[int] = viewer.list().listed_ids()
	viewer.select_entry(hidden_id)
	await host.get_tree().process_frame
	TestFixtures.check(res, "select_entry turns that posting's own option on and selects it",
		viewer.list().has_id(hidden_id) and viewer.list().filter_panel.is_shown("show_rejected")
		and viewer.detail().entry_id() == hidden_id and viewer.selected_id == hidden_id,
		"listed %s detail %d" % [viewer.list().has_id(hidden_id), viewer.detail().entry_id()])
	var kept: bool = true
	for id: int in before:
		if not viewer.list().has_id(id):
			kept = false
	TestFixtures.check(res, "revealing one posting drops nothing else and opens no other option",
		kept and viewer.list().filter_panel.is_shown("show_available")
		and not viewer.list().filter_panel.is_shown("show_expired")
		and not viewer.list().filter_panel.is_shown("show_failed"),
		"rows %d of %d" % [viewer.list().row_count(), before.size() + 1])
	viewer.hide_list = true
	await host.get_tree().process_frame
	TestFixtures.check(res, "hide_list drops the board column and keeps the detail",
		not viewer.list().visible and viewer.detail().visible,
		"list %s detail %s" % [viewer.list().visible, viewer.detail().visible])
	var narrow: Vector2 = viewer.get_combined_minimum_size()
	TestFixtures.check(res, "without the board column the viewer asks for the popup width and its detail's height",
		viewer.custom_minimum_size.is_equal_approx(Vector2(ContractViewer.NO_LIST_WIDTH, 0.0))
		and narrow.x <= ContractViewer.NO_LIST_WIDTH + GuiAcceptTests.FIT_SLACK
		and is_equal_approx(narrow.y, viewer.margin_box.get_combined_minimum_size().y),
		"custom %s minimum %s" % [viewer.custom_minimum_size, narrow])
	viewer.hide_list = false
	await host.get_tree().process_frame
	TestFixtures.check(res, "the board column comes back", viewer.list().visible,
		"list %s" % viewer.list().visible)
	TestFixtures.check(res, "with the board column the viewer keeps the scene minimum",
		viewer.custom_minimum_size.is_equal_approx(GuiAcceptTests.BAND_SIZE)
		and viewer.get_combined_minimum_size().is_equal_approx(GuiAcceptTests.BAND_SIZE),
		"custom %s minimum %s" % [viewer.custom_minimum_size, viewer.get_combined_minimum_size()])
	viewer.queue_free()


#The results panel opens over the viewer, and without that scene the row is marked read.
static func _case_results_host(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	var has_scene: bool = ResourceLoader.exists(ContractViewer.RESULTS_SCENE)
	viewer.select_entry(ids[0])
	await host.get_tree().process_frame
	if has_scene:
		TestFixtures.check(res, "an unclaimed posting opens the results panel over the viewer",
			viewer.results_panel() != null,
			"open %s" % (viewer.results_panel() != null))
		viewer.close_results()
		await host.get_tree().process_frame
	else:
		TestFixtures.check(res, "with no results scene the posting is simply marked read",
			viewer.results_panel() == null and not GameState.is_unclaimed(ids[0])
			and GameState.has_result(ids[0]),
			"open %s unclaimed %s" % [viewer.results_panel() != null,
			GameState.is_unclaimed(ids[0])])
	viewer.results_scene = _stub_results_scene()
	viewer.select_entry(ids[1])
	await host.get_tree().process_frame
	var panel: Node = viewer.results_panel()
	TestFixtures.check(res, "the host hands the result to the panel it opens",
		viewer.results_panel() != null and panel != null and panel.has_method("show_result")
		and panel.get("shown") == GameState.result_of(ids[1]),
		"open %s panel %s" % [viewer.results_panel() != null, panel])
	TestFixtures.check(res, "the results panel is its own top frame with no window under it",
		panel != null and not viewer.window().is_open() and GuiFrameStack.top() == panel,
		"window open %s top %s" % [viewer.window().is_open(), GuiFrameStack.top()])
	TestFixtures.check(res, "the posting is claimed as soon as the panel opens",
		not GameState.is_unclaimed(ids[1]) and GameState.has_result(ids[1]),
		"unclaimed %s" % GameState.is_unclaimed(ids[1]))
	panel.call("finish")
	await host.get_tree().process_frame
	TestFixtures.check(res, "finished closes the panel and marks the result read",
		viewer.results_panel() == null and not GameState.is_unclaimed(ids[1])
		and GameState.has_result(ids[1]),
		"open %s unclaimed %s" % [viewer.results_panel() != null, GameState.is_unclaimed(ids[1])])
	TestFixtures.check(res, "the claim leaves the Failed option off and the claimed posting leaves the board",
		not viewer.list().filter_panel.is_shown("show_failed") and not viewer.list().has_id(ids[1])
		and viewer.selected_id == viewer.list().first_id(),
		"selected %d listed %s failed %s first %d" % [viewer.selected_id, viewer.list().has_id(ids[1]),
		viewer.list().filter_panel.is_shown("show_failed"), viewer.list().first_id()])
	_set_rule(viewer, "show_failed", true)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the Failed option brings the claimed posting back",
		viewer.list().has_id(ids[1]) and _row_of(viewer.list(), ids[1]) != null,
		"listed %s" % viewer.list().has_id(ids[1]))
	viewer.queue_free()


#A dismissed results panel still claims the posting, so no row is left that nobody can
#open again.
static func _case_results_dismiss(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	viewer.results_scene = _stub_results_scene()
	viewer.select_entry(ids[0])
	await host.get_tree().process_frame
	TestFixtures.check(res, "the panel opens over the viewer on an unclaimed posting",
		viewer.results_panel() != null,
		"open %s" % (viewer.results_panel() != null))
	viewer.close_results()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a dismissed panel leaves the posting claimed",
		not GameState.is_unclaimed(ids[0]) and GameState.has_result(ids[0])
		and viewer.results_panel() == null,
		"unclaimed %s open %s" % [GameState.is_unclaimed(ids[0]), viewer.results_panel() != null])
	_set_rule(viewer, "show_completed", true)
	await host.get_tree().process_frame
	var row: ContractListItem = _row_of(viewer.list(), ids[0])
	TestFixtures.check(res, "the dismissed row trades the bang for its own mark",
		row != null and row.mark.kind == StatusMark.Mark.CHECK,
		"mark %d" % (row.mark.kind if row != null else -1))
	viewer.select_entry(ids[1])
	await host.get_tree().process_frame
	var panel: Node = viewer.results_panel()
	if panel != null and panel.has_method("finish"):
		panel.call("finish")
	await host.get_tree().process_frame
	TestFixtures.check(res, "the finished path still closes the panel",
		viewer.results_panel() == null and not GameState.is_unclaimed(ids[1])
		and GameState.has_result(ids[1]),
		"open %s unclaimed %s" % [viewer.results_panel() != null, GameState.is_unclaimed(ids[1])])
	viewer.queue_free()


#The shared direction toggle wears its direction, and no DirToggle alias scene exists.
static func _case_sort_toggle(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var toggle: SortDirToggle = viewer.list().dir_toggle
	var down: Dictionary = SortDirToggle.LOOKS[true]
	var up: Dictionary = SortDirToggle.LOOKS[false]
	TestFixtures.check(res, "the list direction button is a SortDirToggle 40 x 26",
		toggle is SortDirToggle and toggle.custom_minimum_size == Vector2(40, 26)
		and SortDirToggle.TOGGLE_SIZE == Vector2(40, 26),
		"size %s" % str(toggle.custom_minimum_size))
	TestFixtures.check(res, "descending wears the orange fill and names itself",
		toggle.descending and toggle.fill_color() == GuiColors.ORANGE
		and down["hi"] == GuiColors.ORANGE_HI and down["lo"] == GuiColors.ORANGE_LO
		and down["lit"] == GuiColors.INK and down["dim"] == Color("#7a4a1a")
		and toggle.tooltip_text == "Highest to lowest",
		"fill %s tip %s" % [toggle.fill_color(), toggle.tooltip_text])
	var seen: Array[bool] = []
	toggle.direction_changed.connect(func(on: bool) -> void: seen.append(on))
	toggle.toggle()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the flip reports itself once and turns the button blue",
		seen.size() == 1 and not seen[0] and not toggle.descending
		and toggle.fill_color() == GuiColors.BLUE
		and up["hi"] == GuiColors.BLUE_HI and up["lo"] == GuiColors.BLUE_LO
		and up["lit"] == GuiColors.CREAM and up["dim"] == GuiColors.MUTED
		and toggle.tooltip_text == "Lowest to highest",
		"seen %s fill %s" % [str(seen), toggle.fill_color()])
	TestFixtures.check(res, "the toggle paints the blue direction palette on its bevel",
		toggle.fill == up["fill"] and toggle.hi == up["hi"] and toggle.lo == up["lo"]
		and toggle.text_color == up["lit"],
		"fill %s hi %s lo %s text %s" % [toggle.fill, toggle.hi, toggle.lo, toggle.text_color])
	TestFixtures.check(res, "the arrows are the atlas carets at 10 by 6",
		SortDirToggle.ARROW_SCALE == 2
		and Icons.size("caret_up") * SortDirToggle.ARROW_SCALE == Vector2i(10, 6)
		and Icons.size("caret_down") * SortDirToggle.ARROW_SCALE == Vector2i(10, 6),
		"up %s down %s" % [str(Icons.size("caret_up")), str(Icons.size("caret_down"))])
	toggle.toggle()
	await host.get_tree().process_frame
	TestFixtures.check(res, "flipping back reports descending and restores the orange",
		seen.size() == 2 and seen[1] and toggle.descending
		and toggle.fill_color() == down["fill"],
		"seen %s fill %s" % [str(seen), toggle.fill_color()])
	TestFixtures.check(res, "no DirToggle alias scene exists and the Contracts list hosts the shared scene",
		not ResourceLoader.exists(OLD_DIR_TOGGLE_SCENE)
		and toggle.scene_file_path == SORT_DIR_TOGGLE_SCENE,
		"alias exists %s scene %s" % [ResourceLoader.exists(OLD_DIR_TOGGLE_SCENE),
			toggle.scene_file_path])
	viewer.queue_free()


#select_entry on an unclaimed posting under the default filter claims it without touching the filter;
#the posting leaves the list and the selection falls to first_id(), for both outcomes.
static func _case_claim_keeps_selection(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	var won_id: int = ids[0]
	var lost_id: int = ids[1]
	viewer.results_scene = _stub_results_scene()
	viewer.select_entry(lost_id)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an unclaimed failed posting leaves the list once claimed and Failed stays off",
		viewer.selected_id == viewer.list().first_id() and not viewer.list().has_id(lost_id)
		and not viewer.list().filter_panel.is_shown("show_failed")
		and viewer.detail().entry_id() == viewer.selected_id
		and not GameState.is_unclaimed(lost_id),
		"selected %d listed %s failed %s detail %d" % [viewer.selected_id,
		viewer.list().has_id(lost_id), viewer.list().filter_panel.is_shown("show_failed"),
		viewer.detail().entry_id()])
	viewer.select_entry(won_id)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an unclaimed completed posting leaves the list once claimed and Completed stays off",
		viewer.selected_id == viewer.list().first_id() and not viewer.list().has_id(won_id)
		and not viewer.list().filter_panel.is_shown("show_completed")
		and viewer.detail().entry_id() == viewer.selected_id
		and not GameState.is_unclaimed(won_id),
		"selected %d listed %s completed %s detail %d" % [viewer.selected_id,
		viewer.list().has_id(won_id), viewer.list().filter_panel.is_shown("show_completed"),
		viewer.detail().entry_id()])
	viewer.queue_free()


#With no results scene at all, open_results takes its fallback branch (the posting is
#simply marked read); the same rule applies there.
static func _case_claim_no_scene_fallback(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	var lost_id: int = ids[1]
	viewer.results_scene = _blank_results_scene()
	viewer.select_entry(lost_id)
	await host.get_tree().process_frame
	TestFixtures.check(res,
		"the no-scene fallback still claims the posting and leaves the filter alone",
		viewer.results_panel() == null and not GameState.is_unclaimed(lost_id)
		and not viewer.list().has_id(lost_id)
		and not viewer.list().filter_panel.is_shown("show_failed")
		and viewer.selected_id == viewer.list().first_id(),
		"open %s selected %d listed %s" % [viewer.results_panel() != null, viewer.selected_id,
		viewer.list().has_id(lost_id)])
	viewer.queue_free()


#A roster or view refresh while the Dispatch window is open re-prices the prepared model in place.
static func _case_dispatch_reprice(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	var window: DispatchWindow = await _open_window(viewer, view, host) if view != null else null
	var row: DispatchRosterItem = window.roster_panel().first_free_row() if window != null else null
	if row == null:
		TestFixtures.check(res, "a roster change while open keeps the model and refreshes the odds", false,
			"no window or free merc")
		viewer.queue_free()
		return
	var uid: int = row.merc_uid()
	window.place(uid, 0)
	await host.get_tree().process_frame
	var held: OddsModel = window.model
	var noted: int = window.current_odds()
	var merc: MercenaryData = GameState.merc_by_uid(uid)
	TestFixtures.set_level(merc, ExperienceSystem.current_level(merc) + 10)
	GameState.roster_changed.emit()
	await host.get_tree().process_frame
	var raised: int = window.current_odds()
	TestFixtures.check(res, "a roster change while open keeps the model and refreshes the odds",
		window.model == held and raised >= noted, "same %s odds %d -> %d" % [window.model == held, noted, raised])
	GameState.views_refreshed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a views refresh while open keeps the model", window.model == held,
		"same %s" % (window.model == held))
	viewer.window().close()
	await host.get_tree().process_frame
	viewer.queue_free()


#A rebuild from roster_changed, like a claim, never switches a filter option back on, and falls back to first_id().
static func _case_claim_selection_narrow(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	var lost_id: int = ids[1]
	viewer.results_scene = _stub_results_scene()
	viewer.select_entry(lost_id)
	await host.get_tree().process_frame
	if viewer.list().filter_panel.is_shown("show_failed") or viewer.selected_id == lost_id:
		TestFixtures.check(res, "setup: the claim leaves the Failed option off", false,
			"selected %d failed %s" % [viewer.selected_id, viewer.list().filter_panel.is_shown("show_failed")])
		viewer.queue_free()
		return
	_set_rule(viewer, "show_failed", false)
	await host.get_tree().process_frame
	GameState.roster_changed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res,
		"a roster rebuild never switches a filter the player turned off back on",
		not viewer.list().filter_panel.is_shown("show_failed") and viewer.selected_id != lost_id
		and viewer.selected_id == viewer.list().first_id(),
		"failed %s selected %d first %d" % [viewer.list().filter_panel.is_shown("show_failed"),
		viewer.selected_id, viewer.list().first_id()])
	viewer.queue_free()


#bonus_pct() reads the live per-contract benefit, so a percent the player sets reaches the preview.
static func _case_bonus_pct_live(res: Dictionary) -> void:
	var before: int = BenefitsManager.per_contract
	BenefitsManager.set_benefit("contract", BONUS_PCT)
	var set_pct: int = ContractPreview.bonus_pct()
	BenefitsManager.set_benefit("contract", before)
	TestFixtures.check(res,
		"ContractPreview.bonus_pct reads the live per-contract benefit",
		set_pct == BONUS_PCT and ContractPreview.bonus_pct() == BenefitsManager.per_contract,
		"bonus_pct %d at %d, then %d at %d" % [set_pct, BONUS_PCT, ContractPreview.bonus_pct(),
		BenefitsManager.per_contract])


#True when the results fixture settled two postings; it reports and cleans up when it did not.
static func _seeded(res: Dictionary, ids: Array[int], viewer: ContractViewer,
		host: Node) -> bool:
	if ids.size() == 2:
		await host.get_tree().process_frame
		return true
	TestFixtures.check(res, "the results fixture settles two postings", false,
		"ids %s" % str(ids))
	if viewer != null:
		viewer.queue_free()
	return false


#How many board views draw as one status.
static func _shown_count(status: int) -> int:
	var out: int = 0
	for view: ContractView in GameState.contracts:
		if view.shown_status() == status:
			out += 1
	return out


#The live view of one posting, or null when the board never listed it.
static func _view_by_id(entry_id: int) -> ContractView:
	for view: ContractView in GameState.contracts:
		if view.entry_id == entry_id:
			return view
	return null


#A stand-in for the results panel: it answers show_result and reports finished on demand, so the
#host can be exercised without the Scenes/GUI/Results scene.
static func _stub_results_scene() -> PackedScene:
	var lines: Array[String] = [
		"extends Control",
		"",
		"signal finished(entry_id: int)",
		"",
		"var shown: ContractResultData = null",
		"",
		"func show_result(result: ContractResultData) -> void:",
		"\tshown = result",
		"",
		"func finish() -> void:",
		"\tfinished.emit(shown.entry_id if shown != null else -1)",
	]
	var script: GDScript = GDScript.new()
	script.source_code = "\n".join(lines)
	script.reload()
	var node: Control = Control.new()
	node.name = "ResultsStub"
	node.set_script(script)
	var scene: PackedScene = PackedScene.new()
	scene.pack(node)
	node.free()
	return scene


#A results-panel stand-in with no show_result method, so open_results takes its no-scene branch.
static func _blank_results_scene() -> PackedScene:
	var node: Control = Control.new()
	node.name = "BlankStub"
	var scene: PackedScene = PackedScene.new()
	scene.pack(node)
	node.free()
	return scene


#The Contract Viewer, on a row of every status the board holds, and
#the Dispatch window fit the 1280 x 644 band and keep their top row clear of the close X.
static func _case_viewer_fit(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	viewer.position = Vector2.ZERO
	viewer.size = GuiAcceptTests.BAND_SIZE
	var seen: Dictionary = {}
	for view: ContractView in viewer.list().listed():
		if seen.has(view.status):
			continue
		seen[view.status] = true
		viewer.list().select(view.entry_id)
		viewer.detail().set_view(view)
		await host.get_tree().process_frame
		await host.get_tree().process_frame
		var bad: PackedStringArray = GuiAcceptTests.window_report(viewer)
		TestFixtures.check(res, "the viewer on a status %d row fits and clears the close X" % view.status,
			bad.is_empty(), "; ".join(bad))
	TestFixtures.check(res, "the viewer fit case saw a listed row", not seen.is_empty(), "no rows")
	var first: ContractView = _first_open(viewer)
	viewer.queue_free()
	await host.get_tree().process_frame
	if first == null:
		return
	var window: DispatchWindow = await GuiFixtures.wide_window(first, host)
	window.position = Vector2.ZERO
	window.size = GuiAcceptTests.BAND_SIZE
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var win_bad: PackedStringArray = GuiAcceptTests.window_report(window)
	TestFixtures.check(res, "the dispatch window fits the window and clears the close X",
		win_bad.is_empty(), "; ".join(win_bad))
	window.queue_free()
	await host.get_tree().process_frame


#A claimed posting opens on its summary, the outcome over the pay cells, with its crew in the header
#strip, where a member answers the hover with a tooltip and the click with the Merc Viewer; the
#cards, the recommendations and the decision buttons are put away. An unclaimed one keeps the cards.
static func _case_completed_summary(res: Dictionary, host: Node) -> void:
	_fresh()
	TestFixtures.add_mercs(PREVIEW_CREW - GameState.mercs.size())
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, viewer, host):
		return
	viewer.detail().set_view(_view_by_id(ids[1]))
	await host.get_tree().process_frame
	var panel: CompletedSummary = viewer.detail().completed()
	TestFixtures.check(res, "an unclaimed posting keeps the cards and hides the summary",
		not panel.visible and viewer.detail().cards.visible,
		"summary %s cards %s" % [panel.visible, viewer.detail().cards.visible])
	GameState.mark_seen(ids[0])
	viewer.select_entry(ids[0])
	await host.get_tree().process_frame
	var won: ContractView = _view_by_id(ids[0])
	var won_result: ContractResultData = GameState.result_of(ids[0])
	TestFixtures.check(res, "a claimed success opens on the summary alone",
		panel.visible and not viewer.detail().cards.visible
		and not viewer.detail().recommended.visible and not viewer.detail().decisions().visible,
		"summary %s cards %s" % [panel.visible, viewer.detail().cards.visible])
	TestFixtures.check(res, "the summary names the success and its date",
		panel.outcome_text() == CompletedSummary.OUTCOME_WON
			% TrynnCalendar.date_text(won.closed_minute), panel.outcome_text())
	var crew: ActiveCrew = viewer.detail().active_crew()
	TestFixtures.check(res, "the header strip shows the four who went in place of the merc count",
		crew.is_visible_in_tree() and not viewer.detail().merc_count.visible
		and crew.portrait_count() == PREVIEW_CREW and won_result.members.size() == PREVIEW_CREW
		and crew.caption_label.text == ActiveCrew.SETTLED_CAPTION,
		"shown %s portraits %d members %d caption %s" % [crew.is_visible_in_tree(),
		crew.portrait_count(), won_result.members.size(), crew.caption_label.text])
	var column: Control = null
	if crew.portrait_count() > 0:
		column = crew.columns.get_child(0) as Control
	var box: PanelContainer = crew.portrait_box(0)
	var ring: StyleBoxFlat = null
	if box != null:
		ring = box.get_theme_stylebox("panel") as StyleBoxFlat
	TestFixtures.check(res, "a settled column boxes and rings its portrait as a running one does",
		column != null and is_equal_approx(column.custom_minimum_size.x, float(ActiveCrew.COLUMN_WIDTH))
		and ring != null and box.get_child_count() > 0 and box.get_child(0) is MercPortrait
		and ring.bg_color.is_equal_approx(ActiveCrew.BOX_BG)
		and ring.border_color.is_equal_approx(ActiveCrew.BOX_RING),
		"column %s box %s ring %s" % [column, box, ring])
	var mvp: ResultMemberData = won_result.mvp_member()
	var mvp_body: String = _hover_crew(crew, won_result.members.find(mvp))
	TestFixtures.check(res, "the MVP's tooltip reads the level reached and the MVP mark, with no fit stars",
		mvp != null and mvp.levelled()
		and mvp_body.contains(CrewTooltip.LEVEL_UP_TEXT % [mvp.level_before, mvp.level_after])
		and mvp_body.ends_with(CrewTooltip.MVP_TEXT) and not crew.tip().stars.visible,
		"body %s" % _one_line(mvp_body))
	crew.tip().hide_tip()
	var last: int = panel.pay_count() - 1
	TestFixtures.check(res, "the pay cells open on the reward and close on the notes earned",
		panel.pay_label(0) == ResultsTimeline.REWARD_LABEL
		and panel.pay_amount(0) == won_result.reward
		and panel.pay_label(last) == ResultsTimeline.NET_LABEL
		and panel.pay_amount(last) == won_result.outcome_amount()
		and won_result.outcome_amount() == won_result.guild_share()
		and panel.pay_count() == 3 + (1 if won_result.bonus() > 0 else 0),
		"%d cells, first %s %d" % [panel.pay_count(), panel.pay_label(0), panel.pay_amount(0)])
	var picked: Array[int] = []
	crew.merc_picked.connect(func(uid: int) -> void: picked.append(uid))
	var first: Button = column as Button
	if first != null:
		first.pressed.emit()
	await host.get_tree().process_frame
	var first_uid: int = MISSING_UID
	if not won_result.members.is_empty():
		first_uid = won_result.members[0].uid
	var merc_screen: MercViewer = viewer.window().current() as MercViewer
	var merc_shown: MercView = merc_screen.selected() if merc_screen != null else null
	TestFixtures.check(res, "a click on a living member opens the Merc Viewer on that merc",
		picked.size() == 1 and picked[0] == first_uid
		and merc_shown != null and merc_shown.uid == first_uid,
		"picked %s screen %s" % [str(picked), merc_screen])
	viewer.window().close()
	await host.get_tree().process_frame
	viewer.detail().merc_picked.emit(MISSING_UID)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a uid no roster view answers opens no Merc Viewer",
		not viewer.window().is_open(), "open %s" % viewer.window().is_open())
	GameState.mark_seen(ids[1])
	viewer.select_entry(ids[1])
	await host.get_tree().process_frame
	var lost: ContractView = _view_by_id(ids[1])
	var lost_result: ContractResultData = GameState.result_of(ids[1])
	TestFixtures.check(res, "a claimed failure reads Failed and forfeits the reward",
		panel.outcome_text() == CompletedSummary.OUTCOME_LOST
			% TrynnCalendar.date_text(lost.closed_minute)
		and panel.pay_label(0) == ResultsTimeline.REWARD_LOST_LABEL
		and panel.pay_amount(0) == lost_result.listed_reward,
		"%s, %s %d" % [panel.outcome_text(), panel.pay_label(0), panel.pay_amount(0)])
	var lost_last: int = panel.pay_count() - 1
	TestFixtures.check(res, "a claimed failure closes on the expenses it still owes",
		panel.pay_label(lost_last) == ResultsTimeline.NET_LABEL
		and panel.pay_amount(lost_last) == lost_result.outcome_amount()
		and lost_result.outcome_amount() == -lost_result.expenses and lost_result.fly_amount() == 0,
		"%s %d of %d" % [panel.pay_label(lost_last), panel.pay_amount(lost_last), -lost_result.expenses])
	var dead: ResultMemberData = null
	if lost_result.members.size() > PREVIEW_DEAD:
		dead = lost_result.members[PREVIEW_DEAD]
	var dead_body: String = _hover_crew(crew, PREVIEW_DEAD)
	TestFixtures.check(res, "the dead member's tooltip names the death and the pay, with no fit stars",
		dead != null and crew.tip().title_label.text == dead.name
		and dead_body.contains(ResultMemberData.FATE_NAMES[ResultMemberData.Fate.DEAD])
		and dead_body.contains(CrewTooltip.PAY_TEXT % PayoutTooltip.notes_text(dead.pay))
		and not crew.tip().stars.visible,
		"title %s body %s" % [crew.tip().title_label.text, _one_line(dead_body)])
	var held_body: String = _hover_crew(crew, PREVIEW_HELD)
	TestFixtures.check(res, "the captured member's tooltip names the capture",
		held_body.contains(ResultMemberData.FATE_NAMES[ResultMemberData.Fate.CAPTURED]),
		"body %s" % _one_line(held_body))
	crew.tip().hide_tip()
	viewer.position = Vector2.ZERO
	viewer.size = GuiAcceptTests.BAND_SIZE
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var bad: PackedStringArray = GuiAcceptTests.window_report(viewer)
	TestFixtures.check(res, "the viewer on a settled posting fits and clears the close X",
		bad.is_empty(), "; ".join(bad))
	viewer.queue_free()
	await host.get_tree().process_frame


#A claimed posting opens in a popup fitted to it: the viewer drops the board column for the contract
#width, the canvas takes the settled content's height inside the band, every pay cell sits inside
#the border and nothing lies under the close X. An open posting's popup keeps the band height.
static func _case_completed_popup(res: Dictionary, host: Node) -> void:
	_fresh()
	TestFixtures.add_mercs(PREVIEW_CREW - GameState.mercs.size())
	GuiFrameTests.reset_frames()
	var ids: Array[int] = ResultsPreview.seed_results()
	if not await _seeded(res, ids, null, host):
		return
	GameState.mark_seen(ids[0])
	var view_h: float = host.get_viewport().get_visible_rect().size.y
	GuiFrameStack.bottom_reserve = view_h - GuiAcceptTests.BAND_SIZE.y
	var popup: ViewerPopup = ViewerPopup.show_contract(host, ids[0])
	await _settle_fit(host)
	var viewer: ContractViewer = null
	if popup != null:
		viewer = popup.current() as ContractViewer
	TestFixtures.check(res, "a claimed posting opens in a popup fitted to it at the contract width",
		viewer != null and popup.is_fitted()
		and is_equal_approx(popup.content_width, ViewerPopup.CONTRACT_WIDTH)
		and viewer.hide_list and not viewer.list().visible,
		"popup %s viewer %s" % [popup, viewer])
	if viewer == null:
		if popup != null:
			popup.close()
		GuiFrameTests.reset_frames()
		return
	var holder: Control = popup.holder
	var want: Vector2 = viewer.get_combined_minimum_size()
	TestFixtures.check(res, "the settled viewer fits the contract width",
		want.x <= ViewerPopup.CONTRACT_WIDTH + GuiAcceptTests.FIT_SLACK
		and viewer.size.x <= holder.size.x + GuiAcceptTests.FIT_SLACK,
		"minimum %s viewer %s holder %s via %s" % [want, viewer.size, holder.size,
		GuiAcceptTests.widest_chain(viewer, true)])
	var fit_h: float = minf(maxf(want.y + 2.0 * SubWindow.BORDER, SubWindow.FIT_MIN_H), popup.band_cap())
	TestFixtures.check(res, "the canvas takes the settled content's height and clips none of it",
		absf(holder.size.y - fit_h) <= GuiAcceptTests.FIT_SLACK
		and viewer.size.y <= holder.size.y + GuiAcceptTests.FIT_SLACK,
		"holder %s fit %.0f viewer %s" % [holder.size, fit_h, viewer.size])
	TestFixtures.check(res, "the fitted popup stays inside the band",
		is_equal_approx(popup.band_cap(), GuiAcceptTests.BAND_SIZE.y)
		and holder.size.y <= GuiAcceptTests.BAND_SIZE.y + GuiAcceptTests.FIT_SLACK,
		"holder %s band %.0f" % [holder.size, popup.band_cap()])
	TestFixtures.check(res, "the fitted popup shows the four who went",
		viewer.detail().active_crew().portrait_count() == PREVIEW_CREW,
		"%d" % viewer.detail().active_crew().portrait_count())
	var summary: CompletedSummary = viewer.detail().completed()
	var inside: Rect2 = holder.get_global_rect().grow(GuiAcceptTests.FIT_SLACK - SubWindow.BORDER)
	var outside: PackedStringArray = PackedStringArray()
	for i: int in summary.pay_count():
		var cell: Control = summary.pay_cell(i)
		if cell == null:
			outside.append("cell %d missing" % i)
		elif not inside.encloses(cell.get_global_rect()):
			outside.append("cell %d at %s" % [i, cell.get_global_rect()])
	TestFixtures.check(res, "every pay cell, the notes earned too, sits inside the popup border",
		summary.visible and summary.pay_count() > 0 and outside.is_empty(),
		"inside %s; %s" % [inside, "; ".join(outside)])
	var under_x: PackedStringArray = GuiAcceptTests.close_clear_report(viewer,
		popup.close_x.get_global_rect())
	TestFixtures.check(res, "nothing of the settled viewer lies under the popup's close X",
		under_x.is_empty(), "; ".join(under_x))
	popup.close()
	await host.get_tree().process_frame
	var open_view: ContractView = _available_view()
	var plain: ViewerPopup = null
	if open_view != null:
		plain = ViewerPopup.show_contract(host, open_view.entry_id)
		await host.get_tree().process_frame
	var plain_h: float = plain.holder.size.y if plain != null else 0.0
	TestFixtures.check(res, "an open posting's popup keeps the band height",
		plain != null and not plain.is_fitted()
		and is_equal_approx(plain_h, GuiAcceptTests.BAND_SIZE.y),
		"view %s height %.0f" % [open_view, plain_h])
	if plain != null:
		plain.close()
	GuiFrameTests.reset_frames()
	await host.get_tree().process_frame


#An empty roster still rates an applicant, as a one-merc team: the stars Dispatch shows once they are hired.
#A strong applicant on an easy posting, so the odds clear the 15% floor and the stars carry the comparison.
static func _case_hire_fit_empty_roster(res: Dictionary, host: Node) -> void:
	const STRONG: float = 95.0
	_fresh()
	var open: Array[BoardEntry] = GameState.board.available()
	var entry: BoardEntry = open[0] if not open.is_empty() else null
	var easy: ContractData = ContractFixtures.fit_contract("Investigate", "Identify the Killer")
	if entry != null and easy != null:
		easy.contract_level = 1
		easy.difficulty = 1.0
		entry.contract = easy
	for uid: int in GameState.roster_uids():
		GameState.remove_merc(uid, "test")
	var applicant: ApplicantData = _rolled_applicant()
	if applicant == null:
		PromotionsManager.fill_start_pool()
		applicant = _rolled_applicant()
	var merc: MercenaryData = PromotionsManager.merc_of(applicant)
	if merc != null:
		merc.stats["investigate"] = STRONG
	GameState.refresh_views()
	var view: ContractView = _view_by_id(entry.id) if entry != null else null
	var rows: Array[Dictionary] = []
	if view != null and view.contract == easy:
		rows = ApplicantGenerator.standing_for(view.contract)
	TestFixtures.check(res, "an empty roster leaves one standing row with no merc to compare against",
		GameState.roster.is_empty() and merc != null and rows.size() == 1
		and (rows[0]["others"] as Array).is_empty(),
		"roster %d merc %s rows %d" % [GameState.roster.size(), merc, rows.size()])
	if merc == null or rows.size() != 1:
		return
	var pre: float = PromotionsManager.fit_for(applicant, rows)
	var solo_uids: Array[int] = [merc.merc_uid]
	var priced: OddsModel = HirePool.solo_model(easy, merc)
	var solo: int = OddsEstimator.odds(priced, solo_uids)
	TestFixtures.check(res, "with an empty roster a strong applicant's fit is their own odds as a one-merc team",
		not priced.events.is_empty() and solo >= 30 and pre > 0.5
		and is_equal_approx(pre, MatchScore.odds_stars(solo / 100.0)),
		"fit %.1f solo %d events %d" % [pre, solo, priced.events.size()])
	var window: DispatchWindow = await GuiFixtures.spawn_window(view, host)
	var blank: bool = window.model != null and window.model.events.is_empty()
	GameState.hire(merc)
	await host.get_tree().process_frame
	var row: DispatchRosterItem = GuiFixtures.roster_row(window.roster_panel(), merc.merc_uid)
	TestFixtures.check(res, "a merc hired while Dispatch is open is priced on the pair-seeded field the Hire page used",
		blank and window.model != null and not window.model.events.is_empty()
		and window.model.rng.seed == HirePool.pair_seed(easy, merc),
		"blank %s events %d" % [blank, window.model.events.size() if window.model != null else -1])
	TestFixtures.check(res, "the merc hired into the open window shows the fit the Hire page showed",
		row != null and is_equal_approx(row.stars_value(), pre),
		"dispatch %.1f hire %.1f" % [row.stars_value() if row != null else -1.0, pre])
	window.queue_free()
	await host.get_tree().process_frame
	var reopened: DispatchWindow = await GuiFixtures.spawn_window(view, host)
	var again: DispatchRosterItem = GuiFixtures.roster_row(reopened.roster_panel(), merc.merc_uid)
	TestFixtures.check(res, "a window opened after the hire shows the same stars",
		again != null and is_equal_approx(again.stars_value(), pre),
		"dispatch %.1f hire %.1f" % [again.stars_value() if again != null else -1.0, pre])
	reopened.queue_free()
	await host.get_tree().process_frame


#The first applicant with a rolled merc behind them, or null when none is listed.
static func _rolled_applicant() -> ApplicantData:
	for candidate: ApplicantData in PromotionsManager.applicants:
		if PromotionsManager.merc_of(candidate) != null:
			return candidate
	return null


#Sends the first two mercs on the first posting that takes them; uids receives the pair.
static func _dispatch_pair(uids: Array[int]) -> BoardEntry:
	if GameState.mercs.size() < 2:
		return null
	uids.assign([GameState.mercs[0].merc_uid, GameState.mercs[1].merc_uid])
	for open: BoardEntry in GameState.board.available():
		if GameState.dispatch(open.id, GuiFixtures.run_for(uids, GuiSettleTests.TRAVEL_COST)):
			return open
	return null


#A merc who dies on a running contract reads as on contract, named in the crew, until the run settles.
static func _case_dead_on_contract(res: Dictionary, host: Node) -> void:
	_fresh()
	var uids: Array[int] = []
	var entry: BoardEntry = _dispatch_pair(uids)
	var lead: MercenaryData = GameState.merc_by_uid(uids[0]) if not uids.is_empty() else null
	var sched_run: ContractRun = entry.scheduler.run if entry != null and entry.scheduler != null else null
	TestFixtures.check(res, "a two-merc team left at once with its leader on the run",
		sched_run != null and not GameState.queued.has(entry.id) and sched_run.team.has(lead),
		"entry %s run %s" % [entry, sched_run])
	if sched_run == null or not sched_run.team.has(lead):
		return
	var counted: Dictionary = GameState._guild_metrics(0)
	lead.is_dead = true
	lead.current_hp = 0
	sched_run.team.erase(lead)
	sched_run.casualties.append(lead)
	GameState.refresh_views()
	var shown: MercView = GameState.view_by_uid(lead.merc_uid)
	var state: int = int(GameState.merc_status(lead)["status"])
	var benefits: int = BenefitsManager.status_of(lead.merc_uid)
	TestFixtures.check(res, "a merc dead on a running contract stays on the roster as on contract",
		shown != null and shown.status == GuiTypes.MercStatus.CONTRACT and state == GuiTypes.MercStatus.CONTRACT
		and benefits == GuiTypes.MercStatus.CONTRACT,
		"view %s status %d benefits %d" % [shown, state, benefits])
	var lead_key: String = "%d/salary" % lead.merc_uid
	var day: Dictionary = GameState._merc_metrics(0)
	var guild: Dictionary = GameState._guild_metrics(0)
	TestFixtures.check(res, "the daily metrics keep a hidden death present and alive until the results tell it",
		day.has(lead_key) and int(guild["count"]) == int(counted["count"]) and int(guild["dead"]) == 0,
		"sampled %s count %d/%d dead %d" % [day.has(lead_key), int(guild["count"]), int(counted["count"]),
			int(guild["dead"])])
	var snap: Dictionary = GameState.departure_snap(lead.merc_uid)
	var tab: OverviewTab = OVERVIEW.instantiate()
	host.add_child(tab)
	await host.get_tree().process_frame
	tab.set_view(shown)
	TestFixtures.check(res, "the overview HP bar shows the hidden-dead merc's HP as the run left, not the 0 it holds",
		shown != null and tab.hp_bar.visible and int(snap.get("hp", 0)) > 0
		and tab.hp_bar.current == int(snap["hp"]) and tab.hp_bar.max_value == maxi(1, int(snap["hp_max"])),
		"visible %s bar %d/%d snap %s view hp %d" % [tab.hp_bar.visible, tab.hp_bar.current, tab.hp_bar.max_value,
			snap, shown.hp if shown != null else -1])
	tab.queue_free()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	viewer.select_entry(entry.id)
	await host.get_tree().process_frame
	var crew: ActiveCrew = viewer.detail().active_crew()
	var body: String = _hover_crew(crew, 0)
	var title: String = crew.tip().title_label.text
	var dead_word: String = ResultMemberData.FATE_NAMES[ResultMemberData.Fate.DEAD]
	TestFixtures.check(res, "the crew tile names the dead leader and tells no fate before the results",
		crew.portrait_count() == uids.size() and title == lead.merc_name and title != CrewTooltip.EMPTY_TITLE
		and not body.contains(dead_word),
		"columns %d title '%s' body '%s'" % [crew.portrait_count(), title, _one_line(body)])
	crew.tip().hide_tip()
	var held: MercenaryData = GameState.merc_by_uid(uids[1])
	MercPool.add_captive(held, "Escort", "Aerdis", "Day 1")
	GameState.refresh_views()
	crew.set_run(crew.run)
	await host.get_tree().process_frame
	var lead_face: MercPortrait = _crew_face(crew, 0)
	var held_face: MercPortrait = _crew_face(crew, 1)
	TestFixtures.check(res, "a crew member the roster does not list shows no status badge, so no CAPTURED mark",
		GameState.view_by_uid(held.merc_uid) == null and held_face != null and not held_face.show_badge
		and not held_face.badge_shown() and lead_face != null and lead_face.show_badge,
		"listed %s held %s badge '%s' lead %s" % [GameState.view_by_uid(held.merc_uid) != null, held_face,
			held_face.badge_id() if held_face != null else "", lead_face])
	MercPool.take_captive(held.merc_uid)
	GameState.refresh_views()
	entry.scheduler.phase = ContractScheduler.Phase.DONE
	sched_run.verdict = BoardEntry.STATUS_FAILED
	sched_run.reward_paid = 0
	ContractFixtures.settle_entry(entry)
	GameState.refresh_views()
	var result: ContractResultData = GameState.result_of(entry.id)
	var fate: int = -1
	if result != null:
		for member: ResultMemberData in result.members:
			if member.uid == lead.merc_uid:
				fate = member.fate
	var after: int = BenefitsManager.status_of(lead.merc_uid)
	TestFixtures.check(res, "once the run settles the dead merc leaves the roster and the result tells the death",
		GameState.view_by_uid(lead.merc_uid) == null and after == GuiTypes.MercStatus.DEAD
		and fate == ResultMemberData.Fate.DEAD,
		"listed %s status %d fate %d" % [GameState.view_by_uid(lead.merc_uid) != null, after, fate])
	var told: Dictionary = GameState._guild_metrics(0)
	TestFixtures.check(res, "once the results tell the death the daily metrics drop the merc and count it dead",
		not GameState._merc_metrics(0).has(lead_key) and int(told["count"]) == int(counted["count"]) - 1
		and int(told["dead"]) == 1,
		"count %d/%d dead %d" % [int(told["count"]), int(counted["count"]), int(told["dead"])])
	viewer.queue_free()
	await host.get_tree().process_frame


#A merc who dies while the team waits for 6:00 never left, so the departure does not hide that death.
static func _case_dead_while_queued(res: Dictionary, host: Node) -> void:
	_fresh()
	await GameState.process_until(NIGHT_MINUTE)
	var uids: Array[int] = []
	var entry: BoardEntry = _dispatch_pair(uids)
	var waiting: ActiveRun = null
	if entry != null and GameState.queued.has(entry.id):
		waiting = GameState.queued[entry.id] as ActiveRun
	TestFixtures.check(res, "a two-merc night dispatch waits for the 6:00 departure", waiting != null,
		"entry %s" % [entry])
	if waiting == null:
		return
	var lead: MercenaryData = GameState.merc_by_uid(uids[0])
	var gone: MercenaryData = GameState.merc_by_uid(uids[1])
	gone.is_dead = true
	var hid_waiting: bool = GameState.hides_death(gone)
	CampaignClock.advance_to(waiting.depart_minute)
	GameState._depart_queued(waiting.depart_minute)
	GameState.refresh_views()
	var trip: ContractRun = entry.scheduler.run if entry.scheduler != null else null
	TestFixtures.check(res, "the rest of the team leaves at 6:00 without the merc who died while queued",
		not GameState.queued.has(entry.id) and trip != null and trip.team.has(lead) and not trip.team.has(gone)
		and GameState.departed_run_of(lead.merc_uid) != null,
		"queued %s run %s" % [GameState.queued.has(entry.id), trip])
	TestFixtures.check(res, "a death while queued is not hidden before or after the 6:00 departure",
		not hid_waiting and not GameState.hides_death(gone) and GameState.departed_run_of(gone.merc_uid) == null
		and GameState.departure_snap(gone.merc_uid).is_empty() and GameState.view_by_uid(gone.merc_uid) == null,
		"before %s after %s listed %s" % [hid_waiting, GameState.hides_death(gone),
			GameState.view_by_uid(gone.merc_uid) != null])
	await host.get_tree().process_frame


#The portrait in one crew column; null when no column sits there.
static func _crew_face(crew: ActiveCrew, index: int) -> MercPortrait:
	var box: PanelContainer = crew.portrait_box(index)
	if box == null or box.get_child_count() == 0:
		return null
	return box.get_child(0) as MercPortrait


#Hovers one crew column and returns the tooltip body it shows; empty when no column sits there.
static func _hover_crew(crew: ActiveCrew, index: int) -> String:
	if index < 0 or index >= crew.portrait_count():
		return ""
	var column: Control = crew.columns.get_child(index) as Control
	column.mouse_entered.emit()
	return crew.tip().body_label.text


#A tooltip body on one line, for a failure message.
static func _one_line(text: String) -> String:
	return text.replace("\n", " | ")


#The first posting on the board still open to take, or null when none is left.
static func _available_view() -> ContractView:
	for view: ContractView in GameState.contracts:
		if view.status == GuiTypes.ContractStatus.AVAILABLE:
			return view
	return null


#Lets a fitted popup follow its wrapped labels to their settled height.
static func _settle_fit(host: Node) -> void:
	for _i: int in SETTLE_FRAMES:
		await host.get_tree().process_frame


#Foot legs read one set of route minutes: the preview hours, the run's return minute, the calendar day, the scheduler
#arrival and the map legs agree to the minute for an on-road, an off-road and a daytime-only route.
static func _case_foot_agreement(res: Dictionary) -> void:
	CampaignClock.reset()
	var start: int = Reachability.departure_minute(CampaignClock.MINUTES_PER_DAY + 6 * CampaignClock.MINUTES_PER_HOUR)
	CampaignClock.advance_to(start)
	var foot: Dictionary = GuiTypes.travel_mode(Reachability.FOOT)
	for legs: Vector2i in [Vector2i(300, 300), Vector2i(600, 400), Vector2i(420, 180)]:
		var entry: BoardEntry = BoardEntry.new()
		entry.id = legs.x
		entry.distance_km = 40
		entry.completion_hours = 1
		entry.mode_minutes = {Reachability.FOOT: legs.x, Reachability.FOOT_BACK: legs.y, "caravan": 200}
		var view: ContractView = ContractView.from_entry(entry, start)
		var shown: Dictionary = ContractPreview.preview(view, foot, foot, 3)
		var contract: ContractData = ContractGenerator.generate("Military")
		contract.local = false
		var scheduler: ContractScheduler = ContractScheduler.create(
			TestFixtures.run_for(TestFixtures.generated_team(2, 4), contract), Reachability.entry_minutes(entry, "foot"),
			start, Reachability.entry_back_minutes(entry, "foot"))
		entry.scheduler = scheduler
		var run: ActiveRun = ActiveRun.new()
		run.entry_id = entry.id
		run.travel_mode = Reachability.FOOT
		run.return_mode = Reachability.FOOT
		run.depart_minute = start
		run.hours = roundf(ContractPreview.total_hours(view, foot, foot))
		GameState._stamp_legs(run, entry, scheduler)
		var party: MapPartyLinks = MapPartyLinks.new()
		var back_start: int = start + legs.x + run.work_minutes
		var vehicles: MapMercVehicles = MapMercVehicles.new()
		vehicles.rebuild([{"entry_id": entry.id, "run": run, "target_img": MapPartyLinks.home_img() + Vector2(30.0, 0.0),
			"mode": Reachability.FOOT, "placed": false, "return_mode": Reachability.FOOT,
			"travel_min": party._travel_minutes(entry, Reachability.FOOT),
			"back_min": party._back_minutes(entry, Reachability.FOOT), "back_start": back_start}])
		var map_legs: Vector4i = vehicles._legs(entry.id)
		var out_min: int = roundi(float(shown["travel_to_hours"]) * 60.0)
		var back_min: int = roundi(float(shown["return_hours"]) * 60.0)
		var total_min: int = roundi(float(shown["total_hours"]) * 60.0)
		TestFixtures.check(res, "foot %d out: preview, scheduler, run and map agree" % legs.x,
			out_min == legs.x and scheduler.travel_out_minutes == legs.x and run.out_minutes == legs.x
			and scheduler.next_minute == start + legs.x and map_legs.y == scheduler.next_minute,
			"preview %d scheduler %d run %d map %d" % [out_min, scheduler.travel_out_minutes, run.out_minutes,
				map_legs.y - start])
		TestFixtures.check(res, "foot %d back: preview, scheduler, run and map agree" % legs.x,
			back_min == legs.y and scheduler.travel_back_minutes == legs.y and run.back_minutes == legs.y
			and map_legs.w == Reachability.arrival_minute(back_start, scheduler.travel_back_minutes),
			"preview %d scheduler %d run %d" % [back_min, scheduler.travel_back_minutes, run.back_minutes])
		GameState.active_contracts[entry.id] = run
		var day: int = TrynnCalendar.day_index(start + total_min)
		var due: Array[CalendarEvent] = ContractSource.new().events_between(day, day)
		GameState.active_contracts.erase(entry.id)
		var listed: bool = due.any(func(event: CalendarEvent) -> bool: return event.ref == run)
		TestFixtures.check(res, "foot %d return: preview total, return minute and calendar day agree" % legs.x,
			run.return_minute() - start == total_min and listed,
			"preview %d run %d listed %s" % [total_min, run.return_minute() - start, listed])
		if Reachability.arrival_minute(back_start, legs.y) == back_start + legs.y:
			TestFixtures.check(res, "foot %d: the map is home at the return minute" % legs.x,
				map_legs.w == run.return_minute(), "map %d run %d" % [map_legs.w - start, run.return_minute() - start])
		var caravan: Dictionary = GuiTypes.travel_mode("caravan")
		var by_cart: Dictionary = ContractPreview.preview(view, caravan, caravan, 3)
		TestFixtures.check(res, "foot %d: caravan keeps its km hours and fare" % legs.x,
			is_equal_approx(float(by_cart["travel_to_hours"]), DispatchLogic.travel_hours(caravan, 40))
			and int(by_cart["travel_cost"]) == 2 * DispatchLogic.travel_cost(caravan, 3, view.merc_min, 40),
			"hours %.2f fare %d" % [float(by_cart["travel_to_hours"]), int(by_cart["travel_cost"])])
		for merc: MercenaryData in scheduler.run.team:
			merc.on_contract = false
	CampaignClock.reset()


#Foot fares bill the route days: 2.4 days for 3 mercs with a minimum of 4 is 3 days at 4 notes.
static func _case_foot_fare(res: Dictionary) -> void:
	var foot: Dictionary = GuiTypes.travel_mode(Reachability.FOOT)
	var minutes: int = roundi(2.4 * float(CampaignClock.MINUTES_PER_DAY))
	var entry: BoardEntry = BoardEntry.new()
	entry.distance_km = 0
	entry.merc_min = 4
	entry.mode_minutes = {Reachability.FOOT: minutes, Reachability.FOOT_BACK: minutes}
	var view: ContractView = ContractView.from_entry(entry, 0)
	TestFixtures.check(res, "a 2.4 day foot route for 3 mercs with a minimum of 4 bills 12 notes",
		DispatchLogic.travel_cost(foot, 3, 4, 0, minutes) == 12 and ContractPreview.leg_cost(view, foot, 3) == 12
		and DispatchLogic.travel_cost(foot, 3, 4, 0) == 4,
		"fare %d view %d km %d" % [DispatchLogic.travel_cost(foot, 3, 4, 0, minutes),
			ContractPreview.leg_cost(view, foot, 3), DispatchLogic.travel_cost(foot, 3, 4, 0)])


#A posting whose foot route failed hides foot only; the other modes stay offered at their own minutes.
static func _case_foot_route_failed(res: Dictionary) -> void:
	var routes: Dictionary = {Reachability.FOOT: {"ok": false, "minutes": 0}, "caravan": {"ok": true, "minutes": 900},
		"horse": {"ok": true, "minutes": 600}, "train": {"ok": false, "minutes": 0},
		"airship": {"ok": true, "minutes": 300}, "teleport": {"ok": true, "minutes": 0}}
	var minutes: Dictionary = GenPosting.minutes_from(routes, {})
	TestFixtures.check(res, "a failed foot measure stores foot -1, keeps the other minutes and no foot leg home",
		int(minutes[Reachability.FOOT]) == -1 and int(minutes["caravan"]) == 900 and int(minutes["horse"]) == 600
		and int(minutes["train"]) == -1 and int(minutes["airship"]) == 300 and int(minutes["teleport"]) == 0
		and not minutes.has(Reachability.FOOT_BACK), str(minutes))
	routes[Reachability.FOOT] = {"ok": true, "minutes": 2000}
	var walked: Dictionary = GenPosting.minutes_from(routes, {"ok": false, "minutes": 0})
	TestFixtures.check(res, "a failed measure home stores the foot out minutes as the leg home",
		int(walked[Reachability.FOOT]) == 2000 and int(walked[Reachability.FOOT_BACK]) == 2000, str(walked))
	var entry: BoardEntry = BoardEntry.new()
	entry.distance_km = 120
	entry.mode_minutes = minutes
	var offered: Array[String] = Reachability.offered_modes(entry, 1000000, true)
	var view: ContractView = ContractView.from_entry(entry, 0)
	TestFixtures.check(res, "a failed foot route hides foot and keeps the other modes",
		not offered.has(Reachability.FOOT) and offered.has("caravan") and offered.has("horse")
		and view.foot_minutes == -1 and view.foot_back_minutes == -1,
		"offered %s foot %d back %d" % [offered, view.foot_minutes, view.foot_back_minutes])
	var stand_in: BoardEntry = DispatchTravel.gate_entry(view, null)
	var stand_offered: Array[String] = Reachability.offered_modes(stand_in, 1000000, true)
	TestFixtures.check(res, "a failed foot route is offered neither by the stand-in nor in the red",
		view.foot_failed and not stand_offered.has(Reachability.FOOT)
		and Reachability.offered_modes(entry, -1, true).is_empty()
		and Reachability.offered_modes(stand_in, -1, true).is_empty(),
		"failed %s stand-in %s red %s" % [view.foot_failed, stand_offered, Reachability.offered_modes(entry, -1, true)])
	var level: float = 5.0
	var mode: String = GenPosting.travel_mode(entry, level)
	var deadline_now: int = 600
	entry.completion_hours = 4
	entry.deadline_minute = GenPosting.deadline_for(entry, deadline_now, level, 0)
	TestFixtures.check(res, "a failed foot route prices the deadline on a mode the posting offers and can meet",
		GenExpense.mode_for(level, entry.distance_km, entry) == Reachability.FOOT and mode != Reachability.FOOT
		and offered.has(mode) and GenPosting.expected_minutes(entry, level) >= Reachability.completion_minutes(entry)
		and Reachability.can_reach(entry, mode, deadline_now),
		"mode %s deadline %d" % [mode, entry.deadline_minute])
	var routeless: BoardEntry = BoardEntry.new()
	routeless.distance_km = 120
	for key: String in Reachability.MODES:
		routeless.mode_minutes[key] = -1
	TestFixtures.check(res, "a posting with no route on any mode is dropped",
		not GenPosting.has_route(routeless) and GenPosting.has_route(entry), str(routeless.mode_minutes))
	routeless.mode_minutes[Reachability.TELEPORT] = 0
	TestFixtures.check(res, "a posting whose only route is teleport is dropped", not GenPosting.has_route(routeless),
		str(routeless.mode_minutes))
	var far: BoardEntry = BoardEntry.new()
	far.distance_km = 400
	far.mode_minutes = {Reachability.FOOT: -1, "caravan": -1, "horse": -1, "train": -1, "airship": 240,
		Reachability.TELEPORT: 0}
	far.completion_hours = 4
	far.deadline_minute = GenPosting.deadline_for(far, deadline_now, level, 0)
	var far_mode: String = GenPosting.travel_mode(far, level)
	TestFixtures.check(res, "a far failed foot route never picks teleport and its mode can be reached at now",
		Reachability.distance_ok("airship", far.distance_km) and far_mode == "airship" and far.deadline_minute > 0
		and Reachability.offered_modes(far, 0, false).has(far_mode)
		and Reachability.can_reach(far, far_mode, deadline_now)
		and GenPosting.expected_minutes(far, level) >= 240, "mode %s" % far_mode)
	routeless.completion_hours = 4
	var no_route_minutes: int = GenPosting.expected_minutes(routeless, level)
	TestFixtures.check(res, "a posting with no route prices no negative travel",
		no_route_minutes == Reachability.completion_minutes(routeless),
		"minutes %d work %d" % [no_route_minutes, Reachability.completion_minutes(routeless)])


#The class minutes out and back reach the preview, both fares, the outbound pick, the party links and the trip key;
#-1 keeps the view's minutes.
static func _case_foot_class(res: Dictionary) -> void:
	var foot: Dictionary = GuiTypes.travel_mode(Reachability.FOOT)
	var day: int = CampaignClock.MINUTES_PER_DAY
	var entry: BoardEntry = BoardEntry.new()
	entry.id = 9101
	entry.distance_km = 0
	entry.merc_min = 4
	entry.completion_hours = 2
	entry.mode_minutes = {Reachability.FOOT: 3 * day, Reachability.FOOT_BACK: 3 * day}
	var view: ContractView = ContractView.from_entry(entry, 0)
	var out_min: int = roundi(2.4 * float(day))
	var back_min: int = roundi(1.5 * float(day))
	var plain: Dictionary = ContractPreview.preview(view, foot, foot, 3)
	var paired: Dictionary = ContractPreview.preview(view, foot, foot, 3, out_min, back_min)
	TestFixtures.check(res, "the class pair sets the preview legs and fares, -1 keeps the view's",
		int(plain["travel_cost"]) == 24 and roundi(float(plain["travel_to_hours"]) * 60.0) == 3 * day
		and int(paired["travel_cost"]) == 20 and roundi(float(paired["travel_to_hours"]) * 60.0) == out_min
		and roundi(float(paired["return_hours"]) * 60.0) == back_min
		and is_equal_approx(float(paired["total_hours"]), ContractPreview.total_hours(view, foot, foot, out_min, back_min)),
		"plain %d, paired %d %.2f h %.2f h" % [int(plain["travel_cost"]), int(paired["travel_cost"]),
			float(paired["travel_to_hours"]), float(paired["return_hours"])])
	var legs: Vector2i = DispatchTravel.leg_costs(view, foot, foot, 3, out_min, back_min)
	var pick: Dictionary = DispatchTravel.outbound_for(view, 3, [Reachability.FOOT] as Array[String], out_min)
	TestFixtures.check(res, "the leg home bills its own class minutes and the outbound pick bills the class minutes out",
		legs == Vector2i(12, 8) and DispatchTravel.leg_costs(view, foot, foot, 3) == Vector2i(12, 12)
		and int(pick.get("cost", -1)) == 12, "legs %s pick %s" % [str(legs), str(pick)])
	var long_home: Vector2i = DispatchTravel.leg_costs(view, foot, foot, 3, back_min, out_min)
	var plan: Dictionary = DispatchLogic.plan_travel([foot], 100, 3, 4, 0, [Reachability.FOOT], [Reachability.FOOT],
		back_min, out_min)
	TestFixtures.check(res, "a leg home over 2 days bills more days than the shorter leg out",
		long_home == Vector2i(8, 12) and str((plan["ret"] as Dictionary).get("key", "")) == Reachability.FOOT,
		"legs %s plan %s" % [str(long_home), str(plan)])
	TestFixtures.check(res, "an entry with no posting point keeps its stored minutes for the exempt class",
		Reachability.entry_minutes(entry, Reachability.FOOT, true) == 3 * day
		and Reachability.entry_back_minutes(entry, Reachability.FOOT, true) == 3 * day)
	var run: ActiveRun = ActiveRun.new()
	run.entry_id = entry.id
	run.travel_mode = Reachability.FOOT
	run.return_mode = Reachability.FOOT
	var plain_links: Array[Dictionary] = MapPartyLinks.new().sync([run], null)
	run.foot_exempt = true
	var exempt_links: Array[Dictionary] = MapPartyLinks.new().sync([run], null)
	var vehicles: MapMercVehicles = MapMercVehicles.new()
	vehicles.rebuild(plain_links)
	var plain_key: String = str((vehicles._trips.get(entry.id, {}) as Dictionary).get("key", ""))
	vehicles.rebuild(exempt_links)
	var exempt_key: String = str((vehicles._trips.get(entry.id, {}) as Dictionary).get("key", ""))
	TestFixtures.check(res, "a run starts on the normal class, its party link carries the class and the trip key moves",
		not ActiveRun.new().foot_exempt and not bool(plain_links[0]["foot_exempt"]) and bool(exempt_links[0]["foot_exempt"])
		and plain_key != "" and plain_key != exempt_key, "%s / %s" % [plain_key, exempt_key])


#GameState sets the class of the dispatched team on its run, and a queued run takes the class of its living team at
#the 6:00 departure.
static func _case_foot_class_dispatch(res: Dictionary) -> void:
	_fresh()
	if GameState.mercs.size() < 2:
		TestFixtures.check(res, "the roster holds two mercs for the foot class dispatch", false)
		return
	var uids: Array[int] = [GameState.mercs[0].merc_uid, GameState.mercs[1].merc_uid]
	for uid: int in uids:
		GameState.merc_by_uid(uid).stats["climb"] = 1
	var day_run: ActiveRun = _sent_run(uids)
	TestFixtures.check(res, "a team of climbers leaves with the exempt class on its run",
		day_run != null and day_run.foot_exempt, "run %s" % [day_run])
	_fresh()
	await GameState.process_until(NIGHT_MINUTE)
	uids.assign([GameState.mercs[0].merc_uid, GameState.mercs[1].merc_uid])
	for uid: int in uids:
		GameState.merc_by_uid(uid).stats["climb"] = 0
		GameState.merc_by_uid(uid).stats["fly"] = 0
	var night_run: ActiveRun = _sent_run(uids)
	var queued: bool = night_run != null and GameState.queued.values().has(night_run)
	var at_queue: bool = night_run != null and night_run.foot_exempt
	if night_run == null or not queued:
		TestFixtures.check(res, "a night dispatch of two mercs waits for 6:00", false, "run %s" % [night_run])
		return
	for uid: int in uids:
		GameState.merc_by_uid(uid).stats["climb"] = 1
	CampaignClock.advance_to(night_run.depart_minute)
	GameState._depart_queued(night_run.depart_minute)
	TestFixtures.check(res, "a queued run takes the class of its team again at the 6:00 departure",
		not at_queue and night_run.foot_exempt, "at queue %s at departure %s" % [at_queue, night_run.foot_exempt])


#The run GameState took for the first open posting the mercs behind uids can take, or null when none took them.
static func _sent_run(uids: Array[int]) -> ActiveRun:
	for open: BoardEntry in GameState.board.available():
		var run: ActiveRun = GuiFixtures.run_for(uids, GuiSettleTests.TRAVEL_COST)
		if GameState.dispatch(open.id, run):
			return run
	return null


#The chained trips the dispatch settles: hours, fares, tips, hidden tiles and the legs a run keeps.
static func _case_trip_ui(res: Dictionary, host: Node) -> void:
	_case_travel_icons(res)
	_case_trip_side_fare(res)
	await _case_trip_legless(res, host)
	if not _trips_measurable(res):
		return
	_case_trip_settle(res)
	await _case_trip_tiles(res, host)
	await _case_trip_fare(res, host)
	await _case_trip_tip(res, host)
	await _case_trip_tip_icons(res, host)
	await _case_trip_tip_fit(res, host, Vector2i(1280, 720))
	await _case_trip_tip_fit(res, host, Vector2i(3840, 2160))
	_case_trip_hidden(res)
	await _case_trip_commit(res, host)
	await _case_trip_billed(res, host)
	_fresh()


#True when chained trips can be measured: a baked map with its network, the guild home and no placed hall.
static func _trips_measurable(res: Dictionary) -> bool:
	if not MapData.has_bake() or MapData.routes() == null or LocationPointCases.home_px().x < 0.0:
		TestFixtures.skip(res, "dispatch trips on the baked map", "no bake, network or guild home")
		return false
	if GuildHallState.is_placed():
		TestFixtures.skip(res, "dispatch trips on the baked map", "a guild hall is placed")
		return false
	return true


#The Flykst outskirts posting: its point, the estimated chained minutes, its measured km, 8 hours of work and a
#minimum of one merc.
static func _flykst_entry() -> BoardEntry:
	var point: ResolvedLocation = ResolvedLocation.new()
	point.img_px = TripPlanTests.FLYKST_OUTSKIRTS
	var entry: BoardEntry = BoardEntry.new()
	entry.resolved_location = point
	entry.mode_minutes = GenPosting.mode_minutes_of(point)
	entry.distance_km = GenPosting.measured_km(point)
	entry.completion_hours = 8
	entry.merc_min = 1
	return entry


#A dispatch window over the first open posting moved to the Flykst outskirts with a far deadline, or null when the
#board has no open posting.
static func _flykst_window(host: Node) -> DispatchWindow:
	_fresh()
	var open: Array[BoardEntry] = GameState.board.available()
	if open.is_empty():
		return null
	var entry: BoardEntry = open[0]
	var fixture: BoardEntry = _flykst_entry()
	entry.resolved_location = fixture.resolved_location
	entry.mode_minutes = fixture.mode_minutes
	entry.distance_km = fixture.distance_km
	entry.completion_hours = fixture.completion_hours
	entry.merc_min = fixture.merc_min
	entry.deadline_minute = CampaignClock.now() + 365 * CampaignClock.MINUTES_PER_DAY
	var view: ContractView = ContractView.from_entry(entry, CampaignClock.now())
	return await GuiFixtures.spawn_window(view, host)


#Settling stores the exact trip and trip home of each chained mode, and a mode stored -1 stays -1 with no leg home.
static func _case_trip_settle(res: Dictionary) -> void:
	var entry: BoardEntry = _flykst_entry()
	var trips: Dictionary = DispatchTravel.settle(entry)
	var bad: Array[String] = []
	for mode: String in TripPlanTests.MODES:
		var start: Vector2 = LocationPoint.trip_start(TripPlanTests.FLYKST_OUTSKIRTS, mode)
		var out: Dictionary = RouteMeasure.trip(mode, start, TripPlanTests.FLYKST_OUTSKIRTS)
		if not trips.has(mode):
			if int(entry.mode_minutes.get(mode, 0)) != -1 or entry.mode_minutes.has(Reachability.back_key(mode)):
				bad.append("%s unsettled %s" % [mode, str(entry.mode_minutes.get(mode, "none"))])
			continue
		var want: int = int(out["minutes"]) if bool(out["ok"]) else -1
		var want_back: int = want
		if bool(out["ok"]):
			var b: Dictionary = TripPlanner.back(out, false)
			want_back = int(b["minutes"]) if bool(b["ok"]) else want
		if Reachability.entry_minutes(entry, mode) != want or Reachability.entry_back_minutes(entry, mode) != want_back:
			bad.append("%s %d/%d back %d/%d" % [mode, Reachability.entry_minutes(entry, mode), want,
				Reachability.entry_back_minutes(entry, mode), want_back])
	TestFixtures.check(res, "settle stores the trip and the trip home of each chained mode it keeps",
		not trips.is_empty() and bad.is_empty(), "%s kept %s" % [str(bad), str(trips.keys())])
	var dropped: BoardEntry = _flykst_entry()
	dropped.mode_minutes["horse"] = -1
	var kept: Dictionary = DispatchTravel.settle(dropped)
	TestFixtures.check(res, "settle leaves a mode stored -1 at -1 with no leg home",
		not kept.has("horse") and int(dropped.mode_minutes["horse"]) == -1
		and not dropped.mode_minutes.has(Reachability.back_key("horse")), str(dropped.mode_minutes))


#For 4 mercs each chained venture tile shows the settled minutes out and bills the chain fare of the out legs, each
#return tile the minutes home and the legs home.
static func _case_trip_tiles(res: Dictionary, host: Node) -> void:
	var window: DispatchWindow = await _flykst_window(host)
	if window == null:
		TestFixtures.skip(res, "chained tiles", "no open posting")
		return
	var held: int = GameState.bank_notes
	GameState.bank_notes = 1000000
	var entry: BoardEntry = window.board_entry()
	var outs: Dictionary = DispatchTravel.sides(entry, window.trips, false)
	var backs: Dictionary = DispatchTravel.sides(entry, window.trips, true)
	var shown: Array[String] = DispatchTravel.shown_keys(entry)
	window.venture_selector.configure(4, 1, entry.distance_km, GameState.bank_notes, 0, shown, shown, {}, -1, -1, outs)
	window.return_selector.configure(4, 1, entry.distance_km, GameState.bank_notes, 0, shown, shown, {}, -1, -1, backs)
	var bad: Array[String] = []
	for key: String in window.trips:
		var out_side: Dictionary = outs.get(key, {})
		var back_side: Dictionary = backs.get(key, {})
		var out_tile: TravelButton = window.venture_selector.button_for(key)
		var back_tile: TravelButton = window.return_selector.button_for(key)
		var out_minutes: int = Reachability.entry_minutes(entry, key)
		var back_minutes: int = Reachability.entry_back_minutes(entry, key)
		var out_fare: int = DispatchLogic.chain_fare(out_side.get("legs", []), 4, 1)
		var back_fare: int = DispatchLogic.chain_fare(back_side.get("legs", []), 4, 1)
		if (out_side.get("legs", []) as Array).is_empty() or out_tile.minutes_value() != out_minutes \
				or out_tile.cost_value() != out_fare or back_tile.minutes_value() != back_minutes \
				or back_tile.cost_value() != back_fare:
			bad.append("%s out %d/%d fare %d/%d back %d/%d fare %d/%d" % [key, out_tile.minutes_value(), out_minutes,
				out_tile.cost_value(), out_fare, back_tile.minutes_value(), back_minutes, back_tile.cost_value(), back_fare])
	TestFixtures.check(res, "each chained tile shows its settled minutes and bills the chain fare of its legs",
		not window.trips.is_empty() and bad.is_empty(), "%s kept %s" % [str(bad), str(window.trips.keys())])
	GameState.bank_notes = held
	window.queue_free()


#The train fare out bills the caravan and the train parts at the road and rail fare of the Flykst chain.
static func _case_trip_fare(res: Dictionary, host: Node) -> void:
	var window: DispatchWindow = await _flykst_window(host)
	if window == null or not window.trips.has("train"):
		TestFixtures.skip(res, "the Flykst train fare", "no open posting or no train trip")
		if window != null:
			window.queue_free()
		return
	var legs: Array = DispatchTravel.side(window.board_entry(), window.trips, "train", false).get("legs", [])
	var parts: Dictionary = {}
	for leg: Dictionary in legs:
		var key: String = str(leg.get("rate_key", ""))
		if not parts.has(key):
			parts[key] = DispatchLogic.chain_fare(legs.filter(func(one: Dictionary) -> bool:
				return str(one.get("rate_key", "")) == key), 4, 1)
	var total: int = DispatchLogic.chain_fare(legs, 4, 1)
	TestFixtures.check(res, "the caravan and train parts of the Flykst train fare make the road and rail fare",
		int(parts.get("caravan", 0)) + int(parts.get("train", 0)) == TripPlanTests.FLYKST_ROAD_RAIL_FARE,
		"total %d parts %s" % [total, str(parts)])
	window.queue_free()


#The hovered train tile lists its chain legs in trip order with minutes that sum to the tile; foot and teleport list
#none.
static func _case_trip_tip(res: Dictionary, host: Node) -> void:
	var window: DispatchWindow = await _flykst_window(host)
	if window == null or not window.trips.has("train"):
		TestFixtures.skip(res, "the train tip legs", "no open posting or no train trip")
		if window != null:
			window.queue_free()
		return
	var selector: TravelSelector = window.venture_selector
	var train: TravelButton = selector.button_for("train")
	selector._on_button_entered(train)
	var lines: Array[String] = selector.tip().legs_text()
	var labels: Array[String] = []
	var expected: Array[String] = []
	var summed: int = 0
	for leg: Dictionary in selector.legs_for("train"):
		var minutes: int = int(leg.get("minutes", 0))
		var label: String = str(GuiTypes.travel_mode(String(leg.get("rate_key", ""))).get("label", ""))
		labels.append(label)
		expected.append("%s %d km %s" % [label, roundi(float(leg.get("km", 0.0))),
			ContractPreview.days_text(minutes / 60.0)])
		summed += minutes
	var want: Array[String] = ["Caravan", "Train", "Caravan", "Foot"]
	TestFixtures.check(res, "the train tip lists caravan, train, caravan and foot legs that sum to the tile minutes",
		labels == want and lines == expected and summed == train.minutes_value(),
		"lines %s want %s summed %d tile %d" % [str(lines), str(expected), summed, train.minutes_value()])
	selector._on_button_exited()
	var listed: Array[String] = []
	for key: String in [Reachability.FOOT, Reachability.TELEPORT]:
		selector._on_button_entered(selector.button_for(key))
		listed.append_array(selector.tip().legs_text())
		selector._on_button_exited()
	TestFixtures.check(res, "the foot and teleport tips list no legs", listed.is_empty(), str(listed))
	window.queue_free()


#Every travel mode names an icon the atlas holds.
static func _case_travel_icons(res: Dictionary) -> void:
	var missing: Array[String] = []
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		var id: String = str(mode.get("icon", ""))
		if id == "" or not Icons.has(id):
			missing.append("%s:%s" % [str(mode.get("key", "")), id])
	TestFixtures.check(res, "every travel mode names an icon the atlas holds", missing.is_empty(), str(missing))


#True when row index of the tip draws the atlas art of id in its icon slot.
static func _leg_row_art(tip: TravelTip, index: int, id: String) -> bool:
	if index < 0 or index >= tip.legs_box.get_child_count():
		return false
	var slot: TextureRect = tip.legs_box.get_child(index).get_node("Icon") as TextureRect
	var art: AtlasTexture = slot.texture as AtlasTexture if slot != null else null
	var want: AtlasTexture = Icons.tex(id)
	return art != null and want != null and art.atlas == want.atlas and art.region == want.region


#The km and duration of each leg row as "km|duration", in row order.
static func _leg_row_texts(tip: TravelTip) -> Array[String]:
	var out: Array[String] = []
	for row: Node in tip.legs_box.get_children():
		out.append("%s|%s" % [(row.get_node("Km") as Label).text, (row.get_node("Time") as Label).text])
	return out


#The hovered train tile shows its legs as rows of icon, km and duration in trip order, the foot leg with the foot
#stand-in icon; foot and teleport show no rows.
static func _case_trip_tip_icons(res: Dictionary, host: Node) -> void:
	var window: DispatchWindow = await _flykst_window(host)
	if window == null or not window.trips.has("train"):
		TestFixtures.skip(res, "the train tip leg icons", "no open posting or no train trip")
		if window != null:
			window.queue_free()
		return
	var selector: TravelSelector = window.venture_selector
	var legs: Array = selector.legs_for("train")
	var want: Array[String] = []
	var want_texts: Array[String] = []
	for leg: Dictionary in legs:
		want.append(str(GuiTypes.travel_mode(String(leg.get("rate_key", ""))).get("icon", "")))
		want_texts.append("%d km|%s" % [roundi(float(leg.get("km", 0.0))),
			ContractPreview.days_text(int(leg.get("minutes", 0)) / 60.0)])
	selector._on_button_entered(selector.button_for("train"))
	var tip: TravelTip = selector.tip()
	var drawn: Array[String] = []
	for index: int in want.size():
		if _leg_row_art(tip, index, want[index]):
			drawn.append(want[index])
	TestFixtures.check(res, "the train tip shows one icon per leg in trip order",
		want.size() == TRAIN_TIP_LEGS and tip.legs_icons() == want and drawn == want
		and tip.legs_box.get_child_count() == want.size() and _leg_row_texts(tip) == want_texts,
		"want %s icons %s drawn %s rows %d texts %s" % [str(want), str(tip.legs_icons()), str(drawn),
		tip.legs_box.get_child_count(), str(_leg_row_texts(tip))])
	var foot_icon: String = str(GuiTypes.travel_mode(Reachability.FOOT).get("icon", ""))
	var shared: Array[String] = []
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		if str(mode.get("key", "")) != Reachability.FOOT and str(mode.get("icon", "")) == foot_icon:
			shared.append(str(mode.get("key", "")))
	var last: int = want.size() - 1
	var last_key: String = String(legs[last].get("rate_key", "")) if last >= 0 else ""
	TestFixtures.check(res, "the foot leg shows the stand-in foot icon",
		foot_icon != "" and last_key == Reachability.FOOT and want[last] == foot_icon and shared.is_empty()
		and tip.legs_icons().size() > last and tip.legs_icons()[last] == foot_icon
		and _leg_row_art(tip, last, foot_icon),
		"last leg %s icon %s stand-in %s shared with %s" % [last_key, want[last] if last >= 0 else "none",
		foot_icon, str(shared)])
	selector._on_button_exited()
	var bare: Array[String] = []
	var hovered: int = 0
	for key: String in [Reachability.FOOT, Reachability.TELEPORT]:
		selector._on_button_entered(selector.button_for(key))
		hovered += 1 if tip.visible else 0
		if tip.legs_box.visible or tip.legs_box.get_child_count() > 0 or not tip.legs_icons().is_empty():
			bare.append("%s rows %d" % [key, tip.legs_box.get_child_count()])
		selector._on_button_exited()
	TestFixtures.check(res, "the foot and teleport tips show no leg rows", bare.is_empty() and hovered == 2,
		"%s hovered %d" % [str(bare), hovered])
	window.queue_free()


#The train tip with all its legs sits inside the viewport at one window size and clear of the tile it stands over.
static func _case_trip_tip_fit(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var root: Window = host.get_tree().root
	var kept: Vector2i = root.size
	root.size = screen
	await TestFixtures.frames(host, 2)
	var tag: String = "%dx%d" % [screen.x, screen.y]
	var window: DispatchWindow = await _flykst_window(host)
	if window == null or not window.trips.has("train"):
		TestFixtures.skip(res, "the train tip at %s" % tag, "no open posting or no train trip")
		if window != null:
			window.queue_free()
		root.size = kept
		return
	await TestFixtures.frames(host, 2)
	var selector: TravelSelector = window.venture_selector
	var tile: TravelButton = selector.button_for("train")
	selector._on_button_entered(tile)
	await TestFixtures.frames(host, 2)
	var tip: TravelTip = selector.tip()
	var box := Rect2(tip.global_position, tip.size * tip.scale)
	var bounds: Rect2 = tip.get_viewport().get_visible_rect().grow(0.5)
	var to_screen: Transform2D = root.get_final_transform()
	var factor: float = to_screen.x.x
	var screen_box: Rect2 = to_screen * box
	var screen_bounds := Rect2(Vector2.ZERO, Vector2(screen)).grow(0.5 * factor)
	var want_factor: float = float(screen.x) / float(ProjectSettings.get_setting("display/window/size/viewport_width"))
	TestFixtures.check(res, "the tip with four legs stays inside the viewport at %s" % tag,
		root.size == screen and is_equal_approx(factor, want_factor)
		and tip.scale.is_equal_approx(tile.get_global_transform().get_scale())
		and tip.visible and tip.legs_box.get_child_count() == TRAIN_TIP_LEGS and bounds.encloses(box)
		and screen_bounds.encloses(screen_box) and not box.intersects(tile.get_global_rect()),
		"window %s factor %s tip scale %s visible %s rows %d tip %s on screen %s tile %s bounds %s" % [root.size,
		factor, tip.scale, tip.visible, tip.legs_box.get_child_count(), box, screen_box, tile.get_global_rect(),
		bounds])
	var starts: Array[float] = []
	for row: Node in tip.legs_box.get_children():
		starts.append((row.get_node("Time") as Label).global_position.x)
	var aligned: bool = not starts.is_empty()
	for x: float in starts:
		aligned = aligned and is_equal_approx(x, starts[0])
	var widest: float = tip.legs_box.get_combined_minimum_size().x
	TestFixtures.check(res, "the leg durations start at one x and the reason wraps at the widest leg row at %s" % tag,
		aligned and tip.reason_label.custom_minimum_size.x >= widest - 0.5,
		"starts %s reason width %s widest row %s" % [str(starts), tip.reason_label.custom_minimum_size.x, widest])
	selector._on_button_exited()
	window.queue_free()
	root.size = kept
	await TestFixtures.frames(host, 2)


#A train stored -1 hides its tile and is not offered; a chained key stored -1 after settling is hidden too.
static func _case_trip_hidden(res: Dictionary) -> void:
	var slow: BoardEntry = _flykst_entry()
	slow.mode_minutes["train"] = -1
	TestFixtures.check(res, "a train stored -1 has no tile and is not offered",
		not DispatchTravel.shown_keys(slow).has("train")
		and not Reachability.offered_modes(slow, 1000000, true).has("train"), str(DispatchTravel.shown_keys(slow)))
	var settled: BoardEntry = _flykst_entry()
	var trips: Dictionary = DispatchTravel.settle(settled)
	var key: String = str(trips.keys()[0]) if not trips.is_empty() else ""
	var shown_before: bool = DispatchTravel.shown_keys(settled).has(key)
	if key != "":
		settled.mode_minutes[key] = -1
	TestFixtures.check(res, "a chained key stored -1 after settling is hidden and not settled again",
		key != "" and shown_before and not DispatchTravel.shown_keys(settled).has(key)
		and not DispatchTravel.settle(settled).has(key), "key %s" % key)


#An entry with no point settles nothing and keeps the km table tile hours and fares, preview and travel pick.
static func _case_trip_legless(res: Dictionary, host: Node) -> void:
	_fresh()
	var entry: BoardEntry = BoardEntry.new()
	entry.distance_km = AIR_KM
	entry.completion_hours = 8
	entry.merc_min = 1
	var trips: Dictionary = DispatchTravel.settle(entry)
	TestFixtures.check(res, "an entry with no point settles nothing", trips.is_empty() and entry.mode_minutes.is_empty(),
		str(entry.mode_minutes))
	var view: ContractView = ContractView.from_entry(entry, 0)
	var bad: Array[String] = []
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		var key: String = str(mode["key"])
		if str(ContractPreview.preview(view, mode, mode, 4)) != str(ContractPreview.preview(view, mode, mode, 4, -1, -1,
				DispatchTravel.side(entry, trips, key, false), DispatchTravel.side(entry, trips, key, true))):
			bad.append(key)
	var keys: Array[String] = ["caravan", "horse", "train"]
	var plan: Dictionary = DispatchLogic.plan_travel(GuiTypes.TRAVEL_MODES, 1000000, 4, 1, AIR_KM, keys, keys)
	var sided: Dictionary = DispatchLogic.plan_travel(GuiTypes.TRAVEL_MODES, 1000000, 4, 1, AIR_KM, keys, keys, -1, -1,
		DispatchTravel.side_legs(DispatchTravel.sides(entry, trips, false)),
		DispatchTravel.side_legs(DispatchTravel.sides(entry, trips, true)))
	var window: DispatchWindow = await GuiFixtures.spawn_window(view, host)
	window.venture_selector.configure(4, 1, AIR_KM, 1000000, 0, keys, keys, {}, -1, -1,
		DispatchTravel.sides(entry, window.trips, false))
	for key: String in keys:
		var mode: Dictionary = GuiTypes.travel_mode(key)
		var tile: TravelButton = window.venture_selector.button_for(key)
		if not is_equal_approx(tile.hours_value(), DispatchLogic.travel_hours(mode, AIR_KM)) \
				or tile.cost_value() != DispatchLogic.travel_cost(mode, 4, 1, AIR_KM) \
				or not window.venture_selector.legs_for(key).is_empty():
			bad.append("tile %s" % key)
	TestFixtures.check(res, "an entry with no point keeps its km tile hours and fares, preview and travel pick",
		bad.is_empty() and window.trips.is_empty() and str(plan) == str(sided), "%s plan %s" % [str(bad), str(sided)])
	window.queue_free()


#side_fare bills chain legs by chain_fare and else the km fare; legs steer the cheapest pick, none leave it as it is.
static func _case_trip_side_fare(res: Dictionary) -> void:
	var caravan: Dictionary = GuiTypes.travel_mode("caravan")
	var legs: Array = [{"rate_key": "caravan", "km": 100.0, "minutes": 600},
		{"rate_key": "train", "km": 300.0, "minutes": 200}]
	TestFixtures.check(res, "side_fare bills legs by chain_fare and no legs by the km fare",
		DispatchLogic.side_fare(caravan, legs, 4, 1, AIR_KM) == DispatchLogic.chain_fare(legs, 4, 1)
		and DispatchLogic.side_fare(caravan, [], 4, 1, AIR_KM) == DispatchLogic.travel_cost(caravan, 4, 1, AIR_KM),
		"%d %d" % [DispatchLogic.side_fare(caravan, legs, 4, 1, AIR_KM), DispatchLogic.chain_fare(legs, 4, 1)])
	var keys: Array[String] = ["caravan", "horse"]
	var plain: Dictionary = DispatchLogic.plan_travel(GuiTypes.TRAVEL_MODES, 1000000, 4, 1, AIR_KM, keys, keys)
	var cheap: String = str((plain["venture"] as Dictionary).get("key", ""))
	var other: String = "horse" if cheap == "caravan" else "caravan"
	var pricey: Dictionary = {cheap: [{"rate_key": cheap, "km": 100000.0, "minutes": 60}]}
	var chained: Dictionary = DispatchLogic.plan_travel(GuiTypes.TRAVEL_MODES, 1000000, 4, 1, AIR_KM, keys, keys, -1, -1,
		pricey, pricey)
	var empty: Dictionary = DispatchLogic.plan_travel(GuiTypes.TRAVEL_MODES, 1000000, 4, 1, AIR_KM, keys, keys, -1, -1,
		{}, {}, {}, {})
	TestFixtures.check(res, "chain legs steer the cheapest pick and no legs leave the pick as it is",
		str((chained["venture"] as Dictionary).get("key", "")) == other
		and str((chained["ret"] as Dictionary).get("key", "")) == other and str(empty) == str(plain),
		"plain %s chained %s" % [cheap, str((chained["venture"] as Dictionary).get("key", ""))])


#A committed train or caravan run keeps the settled legs out and home; a foot run keeps none.
static func _case_trip_commit(res: Dictionary, host: Node) -> void:
	var window: DispatchWindow = await _flykst_window(host)
	if window == null:
		TestFixtures.skip(res, "committed legs", "no open posting")
		return
	var key: String = "train" if window.trips.has("train") else "caravan"
	GameState.bank_notes = 1000000
	GuiFixtures.fill_team(window)
	window.pick_travel(0, key)
	window.pick_travel(1, key)
	await host.get_tree().process_frame
	var trip: Dictionary = window.trips.get(key, {})
	var out_legs: Array = (trip.get("out", {}) as Dictionary).get("legs", [])
	var back: Dictionary = trip.get("back", {})
	var back_legs: Array = back.get("legs", []) if bool(back.get("ok", false)) else []
	var entry: BoardEntry = window.board_entry()
	var tile_out: int = window.venture_selector.button_for(key).minutes_value()
	var tile_back: int = window.return_selector.button_for(key).minutes_value()
	window.commit()
	var run: ActiveRun = window._last_run
	await _walk_dialogs(window, host)
	TestFixtures.check(res, "a committed %s run keeps the settled legs out and home" % key,
		run != null and not out_legs.is_empty() and str(run.out_legs) == str(out_legs)
		and str(run.back_legs) == str(back_legs),
		"run %s out %d back %d" % [run != null, run.out_legs.size() if run != null else -1,
		run.back_legs.size() if run != null else -1])
	var scheduler: ContractScheduler = GameState.board.entry(entry.id).scheduler
	TestFixtures.check(res, "the dispatched %s scheduler travels the venture and return tile minutes" % key,
		scheduler != null and scheduler.travel_out_minutes == tile_out and scheduler.travel_back_minutes == tile_back,
		"scheduler %s tiles %d/%d" % [("%d/%d" % [scheduler.travel_out_minutes, scheduler.travel_back_minutes])
		if scheduler != null else "none", tile_out, tile_back])
	if is_instance_valid(window):
		window.queue_free()
	var walker: DispatchWindow = await _flykst_window(host)
	if walker == null:
		TestFixtures.skip(res, "committed foot legs", "no open posting")
		return
	GameState.bank_notes = 1000000
	await GuiFixtures.ready_team(walker, host)
	walker.commit()
	var walked: ActiveRun = walker._last_run
	await _walk_dialogs(walker, host)
	TestFixtures.check(res, "a committed foot run keeps no legs",
		walked != null and walked.travel_mode == Reachability.FOOT and walked.out_legs.is_empty()
		and walked.back_legs.is_empty(), "run %s" % (walked != null))
	if is_instance_valid(walker):
		walker.queue_free()


#A train run home by caravan: the window shows the chain fare of each side's legs and the bank pays that sum.
static func _case_trip_billed(res: Dictionary, host: Node) -> void:
	var window: DispatchWindow = await _flykst_window(host)
	if window == null or not window.trips.has("train") or not window.trips.has("caravan"):
		TestFixtures.skip(res, "split chain fare", "no open posting or no train and caravan trip")
		if window != null:
			window.queue_free()
		return
	GameState.bank_notes = 1000000
	GuiFixtures.fill_team(window)
	window.pick_travel(0, "train")
	window.pick_travel(1, "caravan")
	await host.get_tree().process_frame
	var crew: int = window.team_size()
	var merc_min: int = maxi(1, window.contract.merc_min)
	var out_fare: int = DispatchLogic.chain_fare(window.out_side().get("legs", []), crew, merc_min)
	var back_fare: int = DispatchLogic.chain_fare(window.back_side().get("legs", []), crew, merc_min)
	var shown: int = window.travel_total()
	var before: int = GameState.bank_notes
	window.commit()
	var run: ActiveRun = window._last_run
	await _walk_dialogs(window, host)
	var billed: int = before - GameState.bank_notes
	TestFixtures.check(res, "a train run home by caravan shows and bills the chain fare of each side",
		run != null and out_fare != back_fare and shown == out_fare + back_fare and run.travel_cost == shown
		and billed == shown, "out %d back %d shown %d billed %d run %s" % [out_fare, back_fare, shown, billed,
		str(run.travel_cost) if run != null else "none"])
	if is_instance_valid(window):
		window.queue_free()


#While the new-game script runs the list holds only postings one merc can take on foot.
static func _case_script_solo_list(res: Dictionary, host: Node) -> void:
	_fresh()
	Onboarding.begin(false)
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var crew := ContractView.new()
	crew.entry_id = -2
	crew.merc_min = 2
	var stranded := ContractView.new()
	stranded.entry_id = -3
	stranded.foot_failed = true
	var solo_view := ContractView.new()
	solo_view.entry_id = -4
	GameState.contracts.append_array([crew, stranded, solo_view])
	var listed: Array[ContractView] = viewer._source()
	TestFixtures.check(res, "the script list holds one-merc foot postings alone",
		listed.has(solo_view) and not listed.has(crew) and not listed.has(stranded) and listed.size() >= 1,
		"%d of %d listed" % [listed.size(), GameState.contracts.size()])
	viewer.queue_free()
	await host.get_tree().process_frame
	Onboarding.end()


#The script roster limits the dispatch list; Dispatch opens the recap with its odds, and its Go sends the team.
static func _case_script_dispatch(res: Dictionary, host: Node) -> void:
	_fresh()
	Onboarding.begin(false)
	var pick: int = GameState.roster[0].uid
	Onboarding.set_flag(&"roster", [pick])
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	TestFixtures.check(res, "the script list offers a posting to dispatch", view != null, "no posting")
	if view == null:
		await _drop_viewer(viewer, host)
		return
	var open_event: StringName = _row_event(viewer, view.entry_id)
	var window: DispatchWindow = await _open_window(viewer, view, host)
	TestFixtures.check(res, "the script dispatch lists its roster alone",
		window.roster_panel().shown_uids() == [pick], "%s" % [window.roster_panel().shown_uids()])
	await GuiFixtures.ready_team(window, host)
	var runs: Array[ActiveRun] = []
	window.dispatched.connect(func(contract_run: ActiveRun) -> void: runs.append(contract_run))
	FLOW_CASES.window_click(host, window.action_bar.dispatch_button)
	await host.get_tree().process_frame
	var go: BevelButton = window.confirm_dialog.go_button()
	TestFixtures.check(res, "a script dispatch opens the recap with its odds and the Go button tagged dispatch_go",
		window.recap_odds() == window.current_odds() and window.confirm_dialog.visible and not window.sent()
		and runs.is_empty() and EventTargets.find(&"dispatch_go") == go,
		"odds %d of %d, sent %s, %d runs" % [window.recap_odds(), window.current_odds(), window.sent(), runs.size()])
	FLOW_CASES.window_click(host, go)
	await host.get_tree().process_frame
	var after: ContractView = _view_by_id(view.entry_id)
	var ok: BevelButton = window.confirm_dialog.go_button()
	TestFixtures.check(res, "the recap Go sends the team once and shows the receipt with its OK tagged dispatch_ok",
		window.sent() and after != null and after.status == GuiTypes.ContractStatus.ACTIVE
		and window.confirm_dialog.visible and window.recap_odds() < 0 and EventTargets.find(&"dispatch_ok") == ok
		and EventTargets.find(&"dispatch_go") == null,
		"sent %s, status %d" % [window.sent(), after.status if after != null else -1])
	TestFixtures.check(res, "an open posting row answers to contract_available", open_event == ContractListItem.AVAILABLE_ID,
		"open %s" % open_event)
	TestFixtures.check(res, "the first script dispatch marks its posting sure",
		Onboarding.flag(&"sure_contract") is int and int(Onboarding.flag(&"sure_contract")) == view.entry_id
		and Onboarding.flag(&"sure_first") == false,
		"%s" % [Onboarding.flag(&"sure_contract")])
	await _drop_viewer(viewer, host)


#Backing out of the recap sends nobody and closes the window.
static func _case_script_back_out(res: Dictionary, host: Node) -> void:
	_fresh()
	Onboarding.begin(false)
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	if view == null:
		TestFixtures.check(res, "the script list offers a posting to back out of", false, "no posting")
		await _drop_viewer(viewer, host)
		return
	var window: DispatchWindow = await _open_window(viewer, view, host)
	await GuiFixtures.ready_team(window, host)
	var runs: Array[ActiveRun] = []
	var cancels: Array[int] = []
	window.dispatched.connect(func(contract_run: ActiveRun) -> void: runs.append(contract_run))
	window.cancelled.connect(func() -> void: cancels.append(1))
	FLOW_CASES.window_click(host, window.action_bar.dispatch_button)
	await host.get_tree().process_frame
	var shown: bool = window.recap_odds() >= 0
	window.back_out()
	await host.get_tree().process_frame
	var after: ContractView = _view_by_id(view.entry_id)
	TestFixtures.check(res, "backing out of the recap sends nobody and closes the window",
		shown and cancels.size() == 1 and runs.is_empty() and not viewer.window().is_open()
		and after != null and after.status == GuiTypes.ContractStatus.AVAILABLE,
		"recap %s, %d cancels, %d runs" % [shown, cancels.size(), runs.size()])
	await _drop_viewer(viewer, host)


#Once the first posting is sure, sending a second posting leaves the mark on the first.
static func _case_script_second_send(res: Dictionary, host: Node) -> void:
	_fresh()
	Onboarding.begin(false)
	var first_id: int = GameState.board.entries[0].id
	var second: BoardEntry = GameState.board.post(GameState.board.entries[0].contract.duplicate(), CampaignClock.now())
	GameState.refresh_views()
	Onboarding.set_flag(&"sure_contract", first_id)
	Onboarding.set_flag(&"sure_first", false)
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _view_by_id(second.id)
	TestFixtures.check(res, "the script list offers a second posting", view != null, "no second posting")
	if view == null:
		await _drop_viewer(viewer, host)
		return
	var window: DispatchWindow = await _open_window(viewer, view, host)
	await GuiFixtures.ready_team(window, host)
	FLOW_CASES.window_click(host, window.action_bar.dispatch_button)
	await host.get_tree().process_frame
	FLOW_CASES.window_click(host, window.confirm_dialog.go_button())
	await host.get_tree().process_frame
	TestFixtures.check(res, "a second sent posting leaves the first one sure",
		window.sent() and Onboarding.flag(&"sure_contract") is int and int(Onboarding.flag(&"sure_contract")) == first_id
		and Onboarding.flag(&"sure_first") == false,
		"sent %s, sure %s" % [window.sent(), Onboarding.flag(&"sure_contract")])
	await _drop_viewer(viewer, host)


#With the first merc out and no solo foot posting left, the floor posts one the second merc takes through the window.
static func _case_script_floor(res: Dictionary, host: Node) -> void:
	_fresh()
	Onboarding.begin(false)
	Onboarding.set_flag(&"solo_contracts", true)
	Onboarding.set_flag(&"foot_only", true)
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var first: ContractView = _first_open(viewer)
	if first == null:
		TestFixtures.check(res, "script floor: the script list offers a first posting", false, "no posting")
		await _drop_viewer(viewer, host)
		return
	var window: DispatchWindow = await _open_window(viewer, first, host)
	await GuiFixtures.ready_team(window, host)
	FLOW_CASES.window_click(host, window.action_bar.dispatch_button)
	await host.get_tree().process_frame
	FLOW_CASES.window_click(host, window.confirm_dialog.go_button())
	await TestFixtures.frames(host, 2)
	var first_sent: bool = window.sent()
	viewer.window().close()
	await TestFixtures.frames(host, 2)
	for entry: BoardEntry in GameState.board.available():
		GameState.board.reject(entry.id)
	GameState.refresh_views()
	var posted: bool = GameState.post_floor()
	await TestFixtures.frames(host, 2)
	var floor_view: ContractView = _first_open(viewer)
	TestFixtures.check(res, "script floor: the floor posts a posting one merc can take on foot",
		first_sent and posted and floor_view != null and GameState.is_solo(floor_view),
		"first sent %s, posted %s, listed %s" % [first_sent, posted, floor_view != null])
	if floor_view == null:
		await _drop_viewer(viewer, host)
		return
	var second: DispatchWindow = await _open_window(viewer, floor_view, host)
	await GuiFixtures.ready_team(second, host)
	FLOW_CASES.window_click(host, second.action_bar.dispatch_button)
	await host.get_tree().process_frame
	FLOW_CASES.window_click(host, second.confirm_dialog.go_button())
	await host.get_tree().process_frame
	var second_sent: bool = second.sent()
	TestFixtures.check(res, "script floor: the second merc is sent on the floor posting",
		second_sent and GameState.active_contracts.size() == 2 and GameState.active_contracts.has(floor_view.entry_id),
		"sent %s, %d runs" % [second_sent, GameState.active_contracts.size()])
	await _drop_viewer(viewer, host)


#Real mouse input on the script dispatch at one window size: Accept, a roster press with a small motion and a release,
#Dispatch, the recap Go and the receipt OK. A roster rebuild between the press and the release keeps the placement.
static func _case_script_input(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var root: Window = host.get_tree().root
	var kept: Vector2i = root.size
	root.size = screen
	await TestFixtures.frames(host, 2)
	var tag: String = "script input %dx%d" % [screen.x, screen.y]
	_fresh()
	Onboarding.begin(false)
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	if view == null:
		TestFixtures.check(res, "%s: the script list offers a posting" % tag, false, "no posting")
		await _drop_viewer(viewer, host)
		root.size = kept
		return
	viewer.select_entry(view.entry_id)
	await TestFixtures.frames(host, 2)
	FLOW_CASES.window_click(host, viewer.detail().decisions().accept_button)
	await TestFixtures.frames(host, 2)
	var window: DispatchWindow = viewer.window().current() as DispatchWindow
	TestFixtures.check(res, "%s: a pushed press on Accept opens the dispatch window" % tag, window != null, "")
	if window == null:
		await _drop_viewer(viewer, host)
		root.size = kept
		return
	await TestFixtures.frames(host, 2)
	var row: DispatchRosterItem = _first_roster_row(window)
	var had_row: bool = row != null
	var vp: Viewport = host.get_viewport()
	var at: Vector2 = vp.get_final_transform() * row.get_global_rect().get_center() if row != null else Vector2.ZERO
	vp.push_input(FLOW_CASES.mouse_button(at, true))
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at + Vector2(3.0, 0.0)
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	vp.push_input(motion)
	window.roster_panel().rebuild()
	var kept_row: bool = is_instance_valid(row) and not row.is_queued_for_deletion()
	vp.push_input(FLOW_CASES.mouse_button(at + Vector2(3.0, 0.0), false))
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "%s: press, a 3 px motion, a roster rebuild and a release place the merc" % tag,
		had_row and kept_row and window.filled_count() == 1, "row %s kept %s filled %d" % [had_row, kept_row,
		window.filled_count()])
	window.pick_travel(0, "foot")
	window.pick_travel(1, "foot")
	await TestFixtures.frames(host, 2)
	FLOW_CASES.window_click(host, window.action_bar.dispatch_button)
	var frames: int = 0
	while window.recap_odds() < 0 and frames < 2:
		await host.get_tree().process_frame
		frames += 1
	TestFixtures.check(res, "%s: a pushed Dispatch shows the recap with its odds within 2 frames" % tag,
		window.recap_odds() >= 0 and window.recap_odds() == window.current_odds(),
		"odds %d after %d frames" % [window.recap_odds(), frames])
	await TestFixtures.frames(host, 2)
	FLOW_CASES.window_click(host, window.confirm_dialog.go_button())
	await TestFixtures.frames(host, 2)
	var after: ContractView = _view_by_id(view.entry_id)
	TestFixtures.check(res, "%s: a pushed recap Go commits the run and shows the receipt" % tag,
		window.sent() and after != null and after.status == GuiTypes.ContractStatus.ACTIVE
		and window.confirm_dialog.visible, "sent %s" % window.sent())
	await TestFixtures.frames(host, 2)
	FLOW_CASES.window_click(host, window.confirm_dialog.go_button())
	await TestFixtures.frames(host, 2)
	var gone: bool = not is_instance_valid(window) or not window.confirm_dialog.visible
	TestFixtures.check(res, "%s: a pushed receipt OK closes the receipt" % tag, gone, "")
	await _drop_viewer(viewer, host)
	root.size = kept
	await TestFixtures.frames(host, 2)


static func _row_event(viewer: ContractViewer, entry_id: int) -> StringName:
	var row: ContractListItem = _row_of(viewer.list(), entry_id)
	var help: HelpTarget = row.help_target() if row != null else null
	return help.event_id if help != null else &"none"


static func _first_roster_row(window: DispatchWindow) -> DispatchRosterItem:
	for child: Node in window.roster_panel().items().get_children():
		var row: DispatchRosterItem = child as DispatchRosterItem
		if row != null and not row.is_resting() and row.is_visible_in_tree():
			return row
	return null


static func _drop_viewer(viewer: ContractViewer, host: Node) -> void:
	viewer.queue_free()
	await host.get_tree().process_frame
	Onboarding.end()


#On the onboarding's new game with the posting trips searched, a pushed Accept, a pushed recap Go and a pushed receipt
#OK with fx_firstSent in its frame each keep every frame up to ACCEPT_FRAMES (RECEIPT_FRAMES for the OK) later under
#FREEZE_CAP_MS, timed from the press. The sequence runs TIMING_RUNS times from a fresh onboarding and the best run is
#judged, so one loaded run cannot turn it red; the relink and bake caps hold over every run.
static func _case_accept_timing(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var root: Window = host.get_tree().root
	var kept: Vector2i = root.size
	root.size = screen
	var tag: String = "timing %dx%d" % [screen.x, screen.y]
	var runs: Array[Dictionary] = []
	for i: int in TIMING_RUNS:
		runs.append(await _timing_run(host))
	root.size = kept
	await TestFixtures.frames(host, 2)
	var faults: Array[String] = []
	var best: Dictionary = {}
	var relinks: Array[int] = []
	var baked: Array[int] = []
	var lines: Array[String] = []
	for run: Dictionary in runs:
		if String(run["fault"]) != "":
			faults.append(String(run["fault"]))
			continue
		relinks.append_array(run["relinks"])
		baked.append_array(run["baked"])
		lines.append("%s %.1f ms" % [run["stage"], int(run["longest"]) / 1000.0])
		if best.is_empty() or int(run["longest"]) < int(best["longest"]):
			best = run
	TestFixtures.check(res, ("%s: each run searches the posting trips, builds the window and posts the drafted floor"
		+ " posting at the receipt OK") % tag, faults.is_empty(), "; ".join(faults))
	if best.is_empty():
		return
	TestFixtures.check(res, ("%s: Accept, the recap Go and the receipt OK with the floor posting each keep every frame"
		+ " under %d ms beside the map vehicle relinks in the best of %d runs") % [tag, FREEZE_CAP_MS, TIMING_RUNS],
		int(best["longest"]) <= FREEZE_CAP_MS * 1000,
		"longest per run %s; best run frames %s" % [", ".join(lines), best["frames"]])
	TestFixtures.check(res, "%s: each map vehicle relink stays under %d ms and each roster portrait bake under %d ms" % [
		tag, RIG_RELINK_CAP_MS, PORTRAIT_BAKE_CAP_MS], not relinks.is_empty() and not baked.is_empty()
		and _most(relinks) <= RIG_RELINK_CAP_MS * 1000 and _most(baked) <= PORTRAIT_BAKE_CAP_MS * 1000,
		"relinks %s ms, bakes %s ms" % [_ms_list(relinks), _ms_list(baked)])


#One timed run of the onboarding dispatch: {fault, longest, stage, frames, relinks, baked}, longest the most owned
#microseconds of a frame, stage the name of that frame and frames every frame as stage owned/whole ms.
static func _timing_run(host: Node) -> Dictionary:
	var out: Dictionary = {"fault": "", "longest": 0, "stage": "", "frames": "", "relinks": [], "baked": []}
	await _fresh_onboarding()
	var drafted: BoardEntry = GameState.floor_draft()
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	var waited: int = 0
	while not GameState.trip_warmer.is_warm() and waited < WARM_FRAMES:
		await host.get_tree().process_frame
		waited += 1
	if view == null or not GameState.trip_warmer.is_warm():
		out["fault"] = "posting %s, trips searched in %d frames" % [view != null, waited]
		await _end_timing(viewer, host)
		return out
	var baked: Array[int] = []
	for merc: MercView in GameState.roster:
		var bake_start: int = Time.get_ticks_usec()
		CharacterBaker.texture(MercAppearance.of_view(merc), true)
		baked.append(Time.get_ticks_usec() - bake_start)
	viewer.select_entry(view.entry_id)
	await TestFixtures.frames(host, 2)
	var rig: Array[int] = []
	var links: Array[Dictionary] = _time_rig_links(rig)
	var accept: Array[int] = await _press_frames(host, viewer.detail().decisions().accept_button)
	var window: DispatchWindow = viewer.window().current() as DispatchWindow
	if window == null or not window.is_built():
		out["fault"] = "a pushed Accept built no dispatch window"
		_restore_rig_links(links)
		await _end_timing(viewer, host)
		return out
	await GuiFixtures.ready_team(window, host)
	FLOW_CASES.window_click(host, window.action_bar.dispatch_button)
	await TestFixtures.frames(host, 2)
	var go: Array[int] = await _press_frames(host, window.confirm_dialog.go_button())
	_clear_open()
	var sent: Array[StringName] = []
	var first_sent: Callable = func() -> void: sent.append(OnboardingFx.fx_firstSent(null, null))
	var ok: Array[int] = await _press_frames(host, window.confirm_dialog.go_button(), RECEIPT_FRAMES, first_sent)
	_restore_rig_links(links)
	if sent != [&"ok"] or not GameState.solo_open() or drafted == null or not GameState.board.available().has(drafted) \
			or not _draft_clean(drafted):
		out["fault"] = "fx %s, solo open %s, %s" % [sent, GameState.solo_open(), _draft_line(drafted)]
	var parts: Array[String] = []
	for press: Array in [["accept", accept], ["go", go], ["ok", ok]]:
		var starts: Array[int] = press[1]
		var owned: Array[int] = _owned(starts, rig)
		var whole: Array[int] = _costs(starts)
		for f: int in owned.size():
			var stage: String = "%s+%d" % [press[0], f]
			parts.append("%s %.1f/%.1f" % [stage, owned[f] / 1000.0, whole[f] / 1000.0])
			if owned[f] > int(out["longest"]):
				out["longest"] = owned[f]
				out["stage"] = stage
	out["frames"] = " ".join(parts)
	for i: int in range(1, rig.size(), 2):
		(out["relinks"] as Array).append(rig[i])
	out["baked"] = baked
	await _end_timing(viewer, host)
	return out


static func _end_timing(viewer: ContractViewer, host: Node) -> void:
	await _drop_viewer(viewer, host)
	GuildHallSetup.reset()
	await TestFixtures.frames(host, 2)


#While onboarding holds travel to foot, the drafted floor posting settles on foot alone: every frame from before
#post_floor until the warmer is warm, and RECEIPT_FRAMES at least, stays under FREEZE_CAP_MS. Released with the
#Stables and the Train Station standing, the warmer searches the chained trips a frame apart and settles the posting
#again; the posting filled the trip memo when it was built, so the warmer settles it from the memo a frame per posting
#and those costs are printed without a cap.
static func _case_warm_frames(res: Dictionary, host: Node) -> void:
	await _fresh_onboarding()
	await _warm_frames(host, 0)
	for entry: BoardEntry in GameState.board.available():
		GameState.board.reject(entry.id)
	GameState.refresh_views()
	var start: int = Time.get_ticks_usec()
	var posted: bool = GameState.post_floor()
	var floor_us: int = Time.get_ticks_usec() - start
	var held: Array[int] = await _warm_frames(host, RECEIPT_FRAMES, start)
	var fresh: Array[BoardEntry] = GameState.board.available()
	var held_keys: int = 0
	var held_trips: Array[Dictionary] = []
	for entry: BoardEntry in fresh:
		held_keys += DispatchTravel.chained_keys(entry).size()
		held_trips.append(GameState.trip_warmer.settled(entry))
	var longest: int = int(held.max()) if not held.is_empty() else 0
	TestFixtures.check(res, "warmer held to foot: no frame from before post_floor until warm passes %d ms" % FREEZE_CAP_MS,
		posted and GameState.trip_warmer.is_warm() and held_keys == 0 and longest <= FREEZE_CAP_MS * 1000
		and held_trips.all(func(trips: Dictionary) -> bool: return trips.is_empty()),
		"posted %s, chained keys %d, post_floor %.1f ms, frames %s ms" % [posted, held_keys, floor_us / 1000.0,
		_ms_list(held)])
	GuildBuild.apply_loadout({GuildBuild.PART_STABLES: 1, GuildBuild.PART_STATION: 1})
	Onboarding.set_flag(&"foot_only", false)
	var queued: bool = not GameState.trip_warmer.is_warm()
	var jobs: int = 0
	for entry: BoardEntry in fresh:
		jobs += DispatchTravel.chained_keys(entry).size() + 1
	var memoized: bool = not fresh.is_empty()
	for entry: BoardEntry in fresh:
		for key: String in DispatchTravel.chained_keys(entry):
			memoized = memoized and RouteMeasure.trip_memoized(key,
				LocationPoint.trip_start(entry.resolved_location.img_px, key), entry.resolved_location.img_px)
	var costs: Array[int] = await _normal_frames(host)
	var resettled: bool = not fresh.is_empty()
	for i: int in fresh.size():
		resettled = resettled and not is_same(GameState.trip_warmer.settled(fresh[i]), held_trips[i])
	TestFixtures.check(res, "warmer released: the floor posting's chained trips come from the memo and settle a frame apart",
		queued and not _queued_normal() and jobs > fresh.size() and memoized and costs.size() >= fresh.size()
		and costs.size() <= jobs and resettled,
		"queued %s, jobs %d, memoized %s, resettled %s, frames %d, costs %s ms" % [queued, jobs, memoized, resettled,
		costs.size(), _ms_list(costs)])
	_end_onboarding()


#The floor posting drafted after the hall and the two hires stays out of the pool and is the one the floor posts; a
#third hire, the hall moved to another nation, no draft or the draft's issuer busy each post a live floor posting.
static func _case_floor_draft(res: Dictionary) -> void:
	await _fresh_onboarding()
	var drafted: BoardEntry = GameState.floor_draft()
	var pooled: bool = drafted != null and GameState.board.pool.entries.has(drafted)
	_clear_open()
	var posted: bool = GameState.post_floor()
	TestFixtures.check(res, "floor draft: the draft stays out of the pool and the floor posts it for one merc on foot",
		not pooled and posted and drafted != null and GameState.board.available().has(drafted) and _draft_clean(drafted)
		and GameState.is_solo(ContractView.from_entry(drafted, CampaignClock.now())), _draft_line(drafted))
	for change: StringName in [&"hire", &"nation", &"none", &"busy"]:
		await _fresh_onboarding(change != &"none")
		drafted = GameState.floor_draft()
		_clear_open()
		var detail: String = _change_basis(change, drafted)
		posted = GameState.post_floor()
		var dropped: bool = drafted == null or not (GameState.board.entries.has(drafted)
			or GameState.board.pool.entries.has(drafted))
		TestFixtures.check(res, "floor draft, %s: the floor posts live for one merc on foot" % change,
			detail != "" and (drafted != null) == (change != &"none") and dropped and posted and GameState.solo_open()
			and GameState.floor_draft() == null, "%s; %s" % [detail, _draft_line(drafted)])
	_end_onboarding()


#A held draft and the draft counter are left out of the saved campaign section.
static func _case_floor_draft_unsaved(res: Dictionary) -> void:
	await _fresh_onboarding()
	var held: bool = GameState.floor_draft() != null
	SaveRefs.rebuild()
	var section: Dictionary = SaveParts.write_file(&"guild", SaveContext.new()).get(&"campaign", {})
	var saved: Array[String] = []
	for key: Variant in section:
		if String(key) in ["_floor_draft", "_draft_serial"]:
			saved.append(String(key))
	TestFixtures.check(res, "floor draft: a held draft and the draft counter are not saved",
		held and not section.is_empty() and saved.is_empty(), "held %s, %d saved fields, draft fields %s" % [held,
		section.size(), saved])
	_end_onboarding()


#The floor posting the first sent run starts waits a frame: a flow freed in that frame leaves the draft held and
#unposted, and a call with no flow posts it.
static func _case_floor_after_flow(res: Dictionary, host: Node) -> void:
	var lines: Array[String] = []
	var results: Array[bool] = []
	for gone: bool in [true, false]:
		await _fresh_onboarding()
		var drafted: BoardEntry = GameState.floor_draft()
		_clear_open()
		var parked: ActiveRun = ActiveRun.new()
		parked.entry_id = FLOW_CASES.RESULT_ID
		GameState.active_contracts = {FLOW_CASES.RESULT_ID: parked}
		var flow: OnboardingFlow = OnboardingFlow.new() if gone else null
		var said: StringName = OnboardingFx.fx_firstSent(null, flow)
		if flow != null:
			flow.free()
		await TestFixtures.frames(host, 2)
		var listed: bool = drafted != null and GameState.board.available().has(drafted)
		var held: bool = drafted != null and GameState.floor_draft() == drafted
		results.append(said == &"ok" and listed != gone and held == gone)
		lines.append("gone %s: %s, listed %s, held %s" % [gone, said, listed, held])
		GameState.active_contracts = {}
	TestFixtures.check(res, "floor draft: a flow freed before the floor frame posts nothing and no flow posts it",
		results == [true, true], "; ".join(lines))
	_end_onboarding()


static func _clear_open() -> void:
	for entry: BoardEntry in GameState.board.available():
		GameState.board.reject(entry.id)
	GameState.refresh_views()


#Changes what the floor draft was made for; returns what changed, empty when the change could not be made.
static func _change_basis(change: StringName, drafted: BoardEntry) -> String:
	match change:
		&"hire":
			if PromotionsManager.applicants.is_empty():
				return ""
			GameState.hire(PromotionsManager.merc_of(PromotionsManager.applicants[0]))
			return "%d mercs" % GameState.mercs.size()
		&"nation":
			var from: int = GuildHallState.nation_id()
			var to: int = GuildSites.nation_id("Buern")
			for id: int in GuildSites.legal_ids():
				if to == from:
					to = id
			if to == from or not _found_hall(to):
				return ""
			return "nation %d to %d" % [from, GuildHallState.nation_id()]
		&"busy":
			if drafted == null or drafted.issuer_id < 0:
				return ""
			var busy: BoardEntry = GameState.board.post(drafted.contract.duplicate(), CampaignClock.now())
			busy.issuer_id = drafted.issuer_id
			busy.merc_min = 2
			GameState.refresh_views()
			return "issuer %d busy" % drafted.issuer_id
	return "no draft"


#The drafted posting is out of the pool, no draft is held and its foot minutes match a fresh measure from the hall.
static func _draft_clean(drafted: BoardEntry) -> bool:
	return drafted != null and not GameState.board.pool.entries.has(drafted) and GameState.floor_draft() == null \
		and drafted.mode_minutes.get(Reachability.FOOT) == _foot_now(drafted)


static func _foot_now(entry: BoardEntry) -> Variant:
	return GenPosting.mode_minutes_of(entry.resolved_location).get(Reachability.FOOT)


static func _draft_line(drafted: BoardEntry) -> String:
	if drafted == null:
		return "no draft"
	return "draft %d, listed %s, pooled %s, held %s, foot %s of %s" % [drafted.id,
		GameState.board.available().has(drafted), GameState.board.pool.entries.has(drafted),
		GameState.floor_draft() != null, drafted.mode_minutes.get(Reachability.FOOT), _foot_now(drafted)]


#The cost of each frame until the warmer is warm and min_frames have passed, in microseconds, the first counted from
#start (now when 0).
static func _warm_frames(host: Node, min_frames: int, start: int = 0) -> Array[int]:
	var starts: Array[int] = [start if start > 0 else Time.get_ticks_usec()]
	while (not GameState.trip_warmer.is_warm() or starts.size() <= min_frames) and starts.size() <= WARM_FRAMES:
		await host.get_tree().process_frame
		starts.append(Time.get_ticks_usec())
	var out: Array[int] = []
	for i: int in range(1, starts.size()):
		out.append(starts[i] - starts[i - 1])
	return out


#The frame lengths in usec until the warmer queue holds no job of the normal class, the exempt jobs left queued.
static func _normal_frames(host: Node) -> Array[int]:
	var starts: Array[int] = [Time.get_ticks_usec()]
	while _queued_normal() and starts.size() <= WARM_FRAMES:
		await host.get_tree().process_frame
		starts.append(Time.get_ticks_usec())
	var out: Array[int] = []
	for i: int in range(1, starts.size()):
		out.append(starts[i] - starts[i - 1])
	return out


static func _queued_normal() -> bool:
	for job: Dictionary in GameState.trip_warmer._queue:
		if not bool(job["exempt"]) and not job.has("hall"):
			return true
	return false


#Two windows opened on one posting in one minute share the odds model; a merc change between them draws a new one.
static func _case_held_model(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _fresh_viewer(host)
	var view: ContractView = _first_open(viewer)
	if view == null:
		TestFixtures.check(res, "held model: the board offers a posting", false, "no posting")
		await _drop_viewer(viewer, host)
		return
	var models: Array[OddsModel] = []
	for i: int in 3:
		if i == 2:
			var merc: MercView = GameState.roster[0]
			GameState.set_level_mode(merc.uid, GameState.LEVEL_MODES[1])
		var window: DispatchWindow = await _open_window(viewer, view, host)
		models.append(window.model)
		viewer.window().close()
		await TestFixtures.frames(host, 2)
	var minute: int = CampaignClock.now()
	TestFixtures.check(res, "held model: a reopen in the same minute reads the held model, a merc change draws afresh",
		models[0] != null and is_same(models[0], models[1]) and not is_same(models[1], models[2]),
		"minute %d, first==second %s, second==third %s" % [minute, is_same(models[0], models[1]),
		is_same(models[1], models[2])])
	await _drop_viewer(viewer, host)


#The start of each of the count frames after a pushed click on control and the end of the last, in microseconds: the
#press frame starts at the press, and each later frame at the start of its process step, ahead of every await resumed
#in it. A valid then runs right after the click, inside the press frame.
static func _press_frames(host: Node, control: Control, count: int = ACCEPT_FRAMES,
		then: Callable = Callable()) -> Array[int]:
	var starts: Array[int] = [Time.get_ticks_usec()]
	var mark: Callable = func() -> void: starts.append(Time.get_ticks_usec())
	host.get_tree().process_frame.connect(mark)
	FLOW_CASES.window_click(host, control)
	if then.is_valid():
		then.call()
	await TestFixtures.frames(host, count + 1)
	host.get_tree().process_frame.disconnect(mark)
	return starts.slice(0, count + 1)


static func _costs(starts: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for i: int in range(1, starts.size()):
		out.append(starts[i] - starts[i - 1])
	return out


#Each frame's cost less the time spent holds for calls that started in it; spent is flat [start, cost] pairs.
static func _owned(starts: Array[int], spent: Array[int]) -> Array[int]:
	var out: Array[int] = _costs(starts)
	for i: int in range(0, spent.size(), 2):
		for f: int in out.size():
			if spent[i] >= starts[f] and spent[i] < starts[f + 1]:
				out[f] -= spent[i + 1]
	return out


static func _most(costs: Array[int]) -> int:
	return int(costs.max()) if not costs.is_empty() else 0


#Swaps the map vehicle rig's relinks on the dispatch signals for timed calls of the same handlers, each appending its
#start and cost to spent; returns the swapped links as {signal, callable, timed, flags} for _restore_rig_links.
static func _time_rig_links(spent: Array[int]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sig: Signal in [GameState.dispatched, GameState.contracts_changed]:
		for c: Dictionary in sig.get_connections():
			var cb: Callable = c["callable"]
			if cb.get_object() is MapVehicleRig:
				out.append({"signal": sig, "callable": cb, "flags": int(c["flags"])})
	for link: Dictionary in out:
		var sig: Signal = link["signal"]
		var cb: Callable = link["callable"]
		var timed: Callable = func() -> void: _timed_call(cb, [], spent)
		if sig == GameState.dispatched:
			timed = func(arg: Variant) -> void: _timed_call(cb, [arg], spent)
		link["timed"] = timed
		sig.disconnect(cb)
		sig.connect(link["timed"], int(link["flags"]))
	return out


static func _timed_call(cb: Callable, args: Array, spent: Array[int]) -> void:
	var start: int = Time.get_ticks_usec()
	cb.callv(args)
	spent.append_array([start, Time.get_ticks_usec() - start])


static func _restore_rig_links(links: Array[Dictionary]) -> void:
	for link: Dictionary in links:
		var sig: Signal = link["signal"]
		sig.disconnect(link["timed"])
		sig.connect(link["callable"], int(link["flags"]))


static func _ms_list(costs: Array[int]) -> String:
	var parts: PackedStringArray = []
	for cost: int in costs:
		parts.append("%.1f" % (cost / 1000.0))
	return "/".join(parts)


#The sure posting skips its mishaps and wins its primary event; any other posting runs as it is.
static func _case_sure_first(res: Dictionary) -> void:
	_fresh()
	Onboarding.begin(false)
	var entries: Array[BoardEntry] = GameState.board.entries
	if entries.is_empty():
		TestFixtures.check(res, "the board holds a posting for the sure cases", false, "no posting")
		Onboarding.end()
		return
	Onboarding.set_flag(&"sure_contract", entries[0].id)
	var team: Array[MercenaryData] = [GameState.mercs[0]]
	var sure_run: ContractRun = ContractFixtures.contract_run(entries[0].contract, team)
	var other_run: ContractRun = ContractFixtures.contract_run(ContractData.new(), team)
	TestFixtures.check(res, "only the marked posting reads sure",
		ContractManager.is_sure(sure_run) and not ContractManager.is_sure(other_run), "sure")
	Onboarding.set_flag(&"sure_contract", float(entries[0].id))
	TestFixtures.check(res, "a posting id restored as a float still reads sure",
		ContractManager.is_sure(sure_run) and not ContractManager.is_sure(other_run), "float flag")
	Onboarding.set_flag(&"sure_contract", entries[0].id)
	var contract: ContractData = entries[0].contract
	var kept_mishaps: Array[String] = contract.rolled_mishaps.duplicate()
	var kept_primary: String = contract.assigned_primary_event
	var mishap: String = ContractLibrary.event_names()[0]
	contract.rolled_mishaps.assign([mishap])
	other_run.contract.rolled_mishaps.assign([mishap])
	TestFixtures.check(res, "the sure posting steps straight to its primary",
		bool(ContractManager.next_event(sure_run, 0)["is_primary"])
		and not bool(ContractManager.next_event(other_run, 0)["is_primary"]), "steps")
	contract.assigned_primary_event = ""
	var exec_run: ContractRun = ContractFixtures.contract_run(contract, team)
	await ContractManager.execute(exec_run)
	var mishap_lines: int = 0
	for line: String in exec_run.log_lines:
		if line.contains(mishap):
			mishap_lines += 1
	TestFixtures.check(res, "running the sure posting skips its rolled mishap",
		mishap_lines == 0 and not exec_run.mishap_fired and exec_run.outcomes.is_empty(),
		"%d mishap lines, %d outcomes" % [mishap_lines, exec_run.outcomes.size()])
	contract.rolled_mishaps.assign(kept_mishaps)
	contract.assigned_primary_event = kept_primary
	await ContractManager.run_one_event(sure_run, null, "Script Primary", true)
	await ContractManager.run_one_event(other_run, null, "Other Primary", true)
	TestFixtures.check(res, "the sure primary succeeds and any other primary runs as rolled",
		sure_run.outcomes.size() == 1 and bool(sure_run.outcomes[0]["success"])
		and other_run.outcomes.size() == 1 and not bool(other_run.outcomes[0]["success"]),
		"%d and %d outcomes" % [sure_run.outcomes.size(), other_run.outcomes.size()])
	Onboarding.end()
	TestFixtures.check(res, "after the script no posting reads sure",
		not ContractManager.is_sure(sure_run), "sure")


#A warmer of its own steps the cold chained trips of the open postings of the released onboarding board in route
#passes, its settle jobs left out so settling afterwards counts every walk the passes missed; then a sliced round
#runs a step per frame while a second warmer waits with a walk it parked.
static func _case_warm_passes(res: Dictionary, host: Node) -> void:
	await _fresh_onboarding()
	GuildBuild.apply_loadout({GuildBuild.PART_STABLES: 1, GuildBuild.PART_STATION: 1})
	Onboarding.set_flag(&"foot_only", false)
	await _warm_frames(host, 0)
	var open: Array[BoardEntry] = GameState.board.available()
	RouteMeasure.reset()
	var warmer := TripWarmer.new(host.get_tree())
	warmer.queue_board(GameState.board)
	var trip_jobs: Array[Dictionary] = []
	for job: Dictionary in warmer._queue:
		if job.has("key") and String(job["key"]) != "":
			trip_jobs.append(job)
	warmer._queue = trip_jobs
	var frames: int = 0
	var parked: int = 0
	while not warmer.is_warm() and frames < PASS_FRAMES:
		await host.get_tree().process_frame
		frames += 1
		parked += 1 if RouteMeasure.parked() else 0
	var searched: int = RouteMeasure.walk_searches()
	var held: Array[Dictionary] = []
	for entry: BoardEntry in open:
		DispatchTravel.settle(entry)
		warmer.settled(entry)
		for key: String in DispatchTravel.chained_keys(entry):
			held.append(GenPosting.chain_trip(entry, key))
	var settle_searches: int = RouteMeasure.walk_searches() - searched
	RouteMeasure.reset()
	var same: int = 0
	var k: int = 0
	for entry: BoardEntry in open:
		for key: String in DispatchTravel.chained_keys(entry):
			same += 1 if GenPosting.chain_trip(entry, key) == held[k] else 0
			k += 1
	TestFixtures.check(res, "trip warmer: stepped warm trips fill the trip memo with the values chain_trip gives, and "
		+ "settled() then searches no walk", warmer.is_warm() and not held.is_empty() and same == held.size()
		and settle_searches == 0, "%d of %d trips equal, walk searches at settle %d, %d frames, %d with a parked walk"
		% [same, held.size(), settle_searches, frames, parked])
	await _round_beside_warmer(res, host)
	_end_onboarding()


#A warmer of its own on a board of daily rounds and on the onboarding board: the exempt jobs queue behind every normal
#job, the preferred posting keeps its exempt jobs first across rebuilds, drain(all false) leaves the exempt jobs
#queued, and stepped exempt trips equal chain_trip of a fresh memo and leave a send nothing to search.
static func _case_warm_exempt(res: Dictionary, host: Node) -> void:
	await _warm_onboarding(host)
	var board: ContractBoard = _round_board(4)
	await _warm_drain_normal(res, host, board)
	_warm_order(res, board)
	await _warm_exempt_trips(res, host)
	_end_onboarding()


static func _warm_onboarding(host: Node) -> void:
	await _fresh_onboarding()
	GuildBuild.apply_loadout({GuildBuild.PART_STABLES: 1, GuildBuild.PART_STATION: 1})
	Onboarding.set_flag(&"foot_only", false)
	await _warm_frames(host, 0)
	await GameState.trip_warmer.drain(LoadPace.new(), true)


static func _warm_order(res: Dictionary, board: ContractBoard) -> void:
	var open: Array[BoardEntry] = _chained_open(board)
	if open.size() < 2:
		TestFixtures.check(res, "trip warmer: the round board offers two postings with chained trips", false,
			"%d postings" % open.size())
		return
	var warmer := TripWarmer.new(null)
	warmer.queue_board(board)
	var last_normal: int = -1
	var first_exempt: int = warmer._queue.size()
	var exempt_jobs: int = 0
	for i: int in warmer._queue.size():
		if warmer._queue[i].has("hall"):
			continue
		if bool(warmer._queue[i]["exempt"]):
			first_exempt = mini(first_exempt, i)
			exempt_jobs += 1
		else:
			last_normal = i
	var chained: int = 0
	for entry: BoardEntry in board.available():
		chained += DispatchTravel.chained_keys(entry).size()
	TestFixtures.check(res, "trip warmer: normal jobs of every posting run before any exempt job of a posting that is "
		+ "not preferred", last_normal >= 0 and last_normal < first_exempt and exempt_jobs > 0 and exempt_jobs == chained,
		"last normal job %d, first exempt job %d, %d exempt jobs of %d chained keys" % [last_normal, first_exempt,
		exempt_jobs, chained])
	var picked: BoardEntry = open[open.size() - 1]
	var keys: Array[String] = DispatchTravel.chained_keys(picked)
	var size: int = warmer._queue.size()
	warmer.prefer(picked)
	var front: Array[String] = _front_exempt(warmer, picked)
	TestFixtures.check(res, "trip warmer: prefer puts the exempt jobs of the posting in front and queues none twice",
		front == keys and warmer._queue.size() == size and _unique_jobs(warmer), "front %s of %s, %d of %d jobs"
		% [str(front), str(keys), warmer._queue.size(), size])
	warmer.queue_board(board)
	front = _front_exempt(warmer, picked)
	TestFixtures.check(res, "trip warmer: a queue_board after prefer keeps the posting's exempt jobs in front",
		front == keys and warmer.preferred() == picked and warmer._queue.size() == size and _unique_jobs(warmer),
		"front %s of %s, %d of %d jobs" % [str(front), str(keys), warmer._queue.size(), size])
	warmer.prefer(null)
	warmer.queue_board(board)
	var cleared: bool = warmer.preferred() == null and not bool(warmer._queue[0]["exempt"])
	warmer.prefer(picked)
	board.reject(picked.id)
	warmer.queue_board(board)
	var left: bool = warmer.preferred() == null and not warmer._queue.is_empty() \
		and not bool(warmer._queue[0]["exempt"])
	TestFixtures.check(res, "trip warmer: prefer(null) and a preferred posting that left the board put no exempt job "
		+ "in front", cleared and left, "cleared %s, left the board %s" % [cleared, left])


static func _warm_drain_normal(res: Dictionary, host: Node, board: ContractBoard) -> void:
	var warmer := TripWarmer.new(host.get_tree())
	warmer.queue_board(board)
	var queued: Array = _exempt_jobs(warmer)
	await warmer.drain(LoadPace.new(), false)
	var held: bool = not board.available().is_empty()
	for entry: BoardEntry in board.available():
		held = held and warmer._settled_now(entry)
		for key: String in DispatchTravel.chained_keys(entry):
			held = held and RouteMeasure.trip_memoized(key,
				LocationPoint.trip_start(entry.resolved_location.img_px, key), entry.resolved_location.img_px)
	var connected: bool = host.get_tree().process_frame.is_connected(warmer._step)
	var left: Array = _exempt_jobs(warmer)
	TestFixtures.check(res, "trip warmer: drain with all false runs every normal job, leaves every exempt job queued "
		+ "and the frame step connected", held and not queued.is_empty() and left == queued
		and warmer._queue.size() == queued.size() and connected, "normal held %s, %d of %d exempt jobs kept, %d jobs, "
		% [held, left.size(), queued.size(), warmer._queue.size()] + "connected %s" % connected)
	warmer._queue.clear()
	warmer._stop()


static func _warm_exempt_trips(res: Dictionary, host: Node) -> void:
	var open: Array[BoardEntry] = _chained_open(GameState.board)
	RouteMeasure.reset()
	var warmer := TripWarmer.new(host.get_tree())
	warmer.pops = PASS_POPS
	warmer.queue_board(GameState.board)
	var exempt_jobs: Array[Dictionary] = []
	for job: Dictionary in warmer._queue:
		if bool(job["exempt"]) and not job.has("hall"):
			exempt_jobs.append(job)
	var jobs: int = exempt_jobs.size()
	warmer._queue = exempt_jobs
	var minutes: Array[Dictionary] = []
	for entry: BoardEntry in open:
		minutes.append(entry.mode_minutes.duplicate())
	var frames: int = 0
	var parked: int = 0
	while not warmer.is_warm() and frames < PASS_FRAMES:
		await host.get_tree().process_frame
		frames += 1
		parked += 1 if RouteMeasure.parked() else 0
	var kept: int = 0
	for i: int in open.size():
		kept += 1 if open[i].mode_minutes == minutes[i] else 0
	TestFixtures.check(res, "trip warmer: an exempt job writes no entry minutes", warmer.is_warm() and not open.is_empty()
		and jobs > 0 and kept == open.size(), "%d of %d postings kept, %d jobs, %d frames, %d parked"
		% [kept, open.size(), jobs, frames, parked])
	var searched: int = RouteMeasure.walk_searches()
	var held: Array[Dictionary] = []
	for entry: BoardEntry in open:
		var stored: Dictionary = entry.mode_minutes.duplicate()
		for key: String in DispatchTravel.chained_keys(entry):
			Reachability.entry_minutes(entry, key, true)
			held.append(GenPosting.settle_trip(entry, key, true))
			Reachability.entry_back_minutes(entry, key, true)
		entry.mode_minutes.clear()
		entry.mode_minutes.merge(stored)
	var send_searches: int = RouteMeasure.walk_searches() - searched
	TestFixtures.check(res, "trip warmer: after the queue drains an exempt settle of every open posting searches no walk",
		not held.is_empty() and send_searches == 0, "%d walk searches over %d trips" % [send_searches, held.size()])
	RouteMeasure.reset()
	var same: int = 0
	var k: int = 0
	for entry: BoardEntry in open:
		for key: String in DispatchTravel.chained_keys(entry):
			same += 1 if GenPosting.chain_trip(entry, key, true) == held[k] else 0
			k += 1
	TestFixtures.check(res, "trip warmer: stepped exempt trips equal GenPosting.chain_trip(entry, key, true) of a fresh "
		+ "memo", not held.is_empty() and same == held.size() and k == held.size(), "%d of %d trips equal"
		% [same, held.size()])
	_owed_after_clear(res, warmer, open)
	_search_not_open(res, warmer, open[0] if not open.is_empty() else null)
	RouteMeasure.reset()


#The walks home of a trip are read from the entry and walk memos, which clear on their own at the memo cap.
static func _owed_after_clear(res: Dictionary, warmer: TripWarmer, open: Array[BoardEntry]) -> void:
	RouteMeasure._walk_memo.clear()
	RouteMeasure._entry_memo.clear()
	var memoized: bool = not open.is_empty()
	var owed: int = 0
	var pairs: int = 0
	for entry: BoardEntry in open:
		for key: String in DispatchTravel.chained_keys(entry):
			memoized = memoized and RouteMeasure.trip_memoized(key,
				LocationPoint.trip_start(entry.resolved_location.img_px, key), entry.resolved_location.img_px, true)
			var steps: int = 0
			while warmer.search(entry, key, true) and steps < PASS_FRAMES:
				steps += 1
			owed += 1 if steps > 0 else 0
			pairs += 1
	TestFixtures.check(res, "trip warmer: after a walk and entry memo clear with the trip memo kept, search() still "
		+ "reports a step owed", memoized and owed > 0, "trip memo held %s, %d of %d trips owed a step" % [memoized, owed, pairs])


static func _search_not_open(res: Dictionary, warmer: TripWarmer, entry: BoardEntry) -> void:
	if entry == null:
		TestFixtures.check(res, "trip warmer: search steps run for an entry that is not open", false, "no posting")
		return
	var status: String = entry.status
	entry.status = BoardEntry.STATUS_ACTIVE
	RouteMeasure.reset()
	var before: int = RouteMeasure.walk_searches()
	var passes: int = 0
	for key: String in DispatchTravel.chained_keys(entry):
		passes += 1
		while warmer.search(entry, key, true) and passes < PASS_FRAMES:
			passes += 1
	var walked: int = RouteMeasure.walk_searches() - before
	var closed: bool = not entry.is_open()
	entry.status = status
	TestFixtures.check(res, "trip warmer: search steps run for an entry that is not open", closed and walked > 0,
		"%d steps, %d walk searches" % [passes, walked])


#Building the dispatch window prefers its posting in the trip warmer; the window leaving the tree drops the preference.
static func _case_warm_window(res: Dictionary, host: Node) -> void:
	await _warm_onboarding(host)
	var viewer: ContractViewer = _viewer(host)
	await host.get_tree().process_frame
	var view: ContractView = _first_open(viewer)
	if view == null:
		TestFixtures.check(res, "dispatch window: building the window prefers its posting", false, "no posting")
		await _drop_viewer(viewer, host)
		GuildHallSetup.reset()
		return
	RouteMeasure.reset()
	GameState.trip_warmer.queue_board(GameState.board)
	var window: DispatchWindow = await _open_window(viewer, view, host)
	var waited: int = 0
	while window != null and not window.is_built() and waited < ACCEPT_FRAMES:
		await host.get_tree().process_frame
		waited += 1
	var entry: BoardEntry = window.board_entry() if window != null else null
	var warmer: TripWarmer = GameState.trip_warmer
	var front: Array[String] = _front_exempt(warmer, entry)
	var queued: int = 0
	for job: Dictionary in warmer._queue:
		queued += 1 if bool(job["exempt"]) and is_same(job.get("entry"), entry) else 0
	TestFixtures.check(res, "dispatch window: building the window prefers its posting", entry != null
		and warmer.preferred() == entry and queued > 0 and front.size() == queued, "built %s, preferred %s, %d of %d exempt jobs in front"
		% [window != null and window.is_built(), warmer.preferred() == entry, front.size(), queued])
	await _drop_viewer(viewer, host)
	TestFixtures.check(res, "dispatch window: the window leaving the tree drops its preference",
		warmer.preferred() == null, "preferred %s" % str(warmer.preferred()))
	warmer.queue_board(null)
	RouteMeasure.reset()
	GuildHallSetup.reset()


#A full board of daily rounds in both walk classes, drained from an empty memo: the walk and trip memo keys stay under
#the memo cap. Prints the key counts and the walk searches of each class.
static func _case_warm_board_keys(res: Dictionary, host: Node) -> void:
	await _warm_onboarding(host)
	var board: ContractBoard = _round_board(BOARD_POSTINGS)
	var open: Array[BoardEntry] = board.available()
	for i: int in range(BOARD_POSTINGS, open.size()):
		board.reject(open[i].id)
	open = board.available()
	RouteMeasure.reset()
	var warmer := TripWarmer.new(null)
	warmer.queue_board(board)
	var start: int = RouteMeasure.walk_searches()
	var clock: int = Time.get_ticks_msec()
	await warmer.drain(LoadPace.new(), false)
	var normal_ms: int = Time.get_ticks_msec() - clock
	var normal_searches: int = RouteMeasure.walk_searches() - start
	var normal_walks: int = RouteMeasure._walk_memo.size()
	var normal_trips: int = RouteMeasure._trip_memo.size()
	clock = Time.get_ticks_msec()
	await warmer.drain(LoadPace.new(), true)
	var exempt_ms: int = Time.get_ticks_msec() - clock
	var exempt_searches: int = RouteMeasure.walk_searches() - start - normal_searches
	var walks: int = RouteMeasure._walk_memo.size()
	var trips: int = RouteMeasure._trip_memo.size()
	TestFixtures.check(res, "trip warmer: a full board in both walk classes keeps the walk and trip memo keys under the "
		+ "memo cap", open.size() == BOARD_POSTINGS and warmer.is_warm() and exempt_searches > 0
		and trips > normal_trips and walks < RouteMeasure.MEMO_CAP and trips < RouteMeasure.MEMO_CAP,
		"%d postings, walk keys %d (normal class %d), trip keys %d (normal class %d), cap %d; " % [open.size(), walks,
		normal_walks, trips, normal_trips, RouteMeasure.MEMO_CAP] + "walk searches normal %d in %d ms, exempt %d in %d ms"
		% [normal_searches, normal_ms, exempt_searches, exempt_ms])
	RouteMeasure.reset()
	_end_onboarding()


#A board filled by daily rounds until it offers count postings or BOARD_ROUNDS rounds ran.
static func _round_board(count: int) -> ContractBoard:
	var board := ContractBoard.new()
	var ctx: Dictionary = ContractFixtures.round_ctx(count, true)
	var rng: RandomNumberGenerator = GenTests._seeded(51)
	var day: int = 0
	while board.available().size() < count and day < BOARD_ROUNDS:
		DailyContractRound.run_with(ctx, board, GenTests.ROUND_NOW + day * CampaignClock.MINUTES_PER_DAY, rng)
		day += 1
	return board


static func _chained_open(board: ContractBoard) -> Array[BoardEntry]:
	var out: Array[BoardEntry] = []
	for entry: BoardEntry in board.available():
		if not DispatchTravel.chained_keys(entry).is_empty():
			out.append(entry)
	return out


#The keys of the exempt jobs of entry at the front of the warmer queue, in queue order.
static func _front_exempt(warmer: TripWarmer, entry: BoardEntry) -> Array[String]:
	var keys: Array[String] = []
	for job: Dictionary in warmer._queue:
		if job.has("hall"):
			continue
		if not bool(job["exempt"]) or not is_same(job.get("entry"), entry):
			break
		keys.append(String(job["key"]))
	return keys


#The queued exempt jobs as [entry id, key] pairs, in queue order.
static func _exempt_jobs(warmer: TripWarmer) -> Array:
	var out: Array = []
	for job: Dictionary in warmer._queue:
		if bool(job["exempt"]) and not job.has("hall"):
			out.append([(job["entry"] as BoardEntry).id, String(job["key"])])
	return out


static func _unique_jobs(warmer: TripWarmer) -> bool:
	var seen: Dictionary = {}
	for job: Dictionary in warmer._queue:
		if job.has("hall"):
			seen[[-1, str(job["gates"]), bool(job["exempt"])]] = true
			continue
		seen[[(job["entry"] as BoardEntry).id, String(job["key"]), bool(job["exempt"])]] = true
	return seen.size() == warmer._queue.size()


static func _round_beside_warmer(res: Dictionary, host: Node) -> void:
	RouteMeasure.reset()
	var warmer := TripWarmer.new(host.get_tree())
	warmer.pops = PASS_POPS
	warmer.queue_board(GameState.board)
	var frames: int = 0
	while not RouteMeasure.parked() and not warmer.is_warm() and frames < PASS_FRAMES:
		await host.get_tree().process_frame
		frames += 1
	var key: Array = (RouteMeasure._park.get("key", []) as Array).duplicate()
	var queued: int = warmer._queue.size()
	var hall_parked: bool = queued > 0 and warmer._queue[0].has("hall") and bool(warmer._queue[0].get("again", false))
	var ctx: Dictionary = ContractFixtures.round_ctx(5, true)
	ctx["rates"] = {"overall": 1.0, "recent": 1.0, "blended": 1.0}
	var board := ContractBoard.new()
	var rng: RandomNumberGenerator = GenTests._seeded(51)
	var steps := DailyContractRound.Steps.new()
	steps.sliced = true
	steps.pops = PASS_POPS
	steps.start(ctx, board, GenTests.ROUND_NOW, rng)
	var claimed: bool = true
	var waited: bool = true
	var busy: bool = true
	var round_frames: int = 0
	while busy and round_frames < PASS_FRAMES:
		busy = steps.step()
		await host.get_tree().process_frame
		round_frames += 1
		claimed = claimed and RouteMeasure.round_claimed()
		waited = waited and warmer._queue.size() == queued
	var finished: bool = not key.is_empty() and RouteMeasure._walk_memo.has(key)
	var sliced_signs: Array = _round_signs(board)
	var sliced_state: int = rng.state
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var ended: bool = not RouteMeasure.round_claimed()
	var drain_frames: int = 0
	while not warmer.is_warm() and drain_frames < PASS_FRAMES:
		await host.get_tree().process_frame
		drain_frames += 1
	RouteMeasure.reset()
	var whole := ContractBoard.new()
	var whole_rng: RandomNumberGenerator = GenTests._seeded(51)
	DailyContractRound.run_with(ctx, whole, GenTests.ROUND_NOW, whole_rng)
	var equal: bool = sliced_signs == _round_signs(whole) and sliced_state == whole_rng.state
	TestFixtures.check(res, "two clients: while a sliced round steps, the trip warmer starts no pass, and the board equals "
		+ "the run_with board", not key.is_empty() and queued > 0 and not busy and claimed and waited and finished
		and equal, "parked key %s, %d jobs queued, %d round frames, claimed %s, waited %s, finished %s, equal %s"
		% [str(key), queued, round_frames, claimed, waited, finished, equal])
	TestFixtures.check(res, "hall jobs: while a sliced round steps the hall job does no route work, and the board equals "
		+ "the run_with board", hall_parked and claimed and waited and equal, "hall job parked %s, claimed %s, waited %s, "
		% [hall_parked, claimed, waited] + "equal %s" % equal)
	TestFixtures.check(res, "two clients: two process frames after the last round step the claim has ended and the "
		+ "warmer queue drains", ended and warmer.is_warm(), "ended %s, warm %s after %d frames" % [ended,
		warmer.is_warm(), drain_frames])
	RouteMeasure.reset()


static func _round_signs(board: ContractBoard) -> Array:
	var out: Array = []
	for entry: BoardEntry in board.pool.entries:
		out.append(GenTests.posting_sign(entry))
	return out


#Hall jobs of a warmer of its own at the onboarding hall: their place in the queue, a stepped warm against warm_start,
#and the jobs each hall change queues.
static func _case_hall_jobs(res: Dictionary, host: Node) -> void:
	await _warm_onboarding(host)
	if not MapData.has_bake() or MapData.routes() == null or not GuildHallState.is_placed():
		TestFixtures.skip(res, "hall jobs", "no bake, network or placed hall")
		_end_onboarding()
		return
	var p: Vector2 = LocationPoint.home().img_px
	var sets: Array[int] = [0]
	if MapWallGates.bits() != 0:
		sets.append(MapWallGates.bits())
	RouteMeasure.reset()
	var warmer := TripWarmer.new(null)
	warmer.queue_board(GameState.board)
	var order: Array = _hall_order(warmer)
	for gates: int in sets:
		RouteMeasure.warm_start(p, false, gates)
		RouteMeasure.warm_start(p, true, gates)
	warmer.queue_board(GameState.board)
	var none: bool = _hall_count(warmer) == 0
	TestFixtures.check(res, "hall jobs: queue_board puts the normal hall job first and the exempt hall job first among "
		+ "the exempt jobs, and none when start_warm holds", bool(order[0]) and bool(order[1]) and none,
		"normal first %s, exempt first %s, none when warm %s" % [order[0], order[1], none])
	RouteMeasure.reset()
	var stepped := TripWarmer.new(host.get_tree())
	stepped.pops = PASS_POPS
	stepped.queue_hall()
	var jobs: int = _hall_count(stepped)
	var frames: int = 0
	while not stepped.is_warm() and frames < PASS_FRAMES:
		await host.get_tree().process_frame
		frames += 1
	var searched0: int = RouteMeasure.walk_searches()
	var lists: Array = FootRouteTests._hall_lists(p)
	var searched: int = RouteMeasure.walk_searches() - searched0
	RouteMeasure.reset()
	RouteMeasure.warm_start(p, false, 0)
	RouteMeasure.warm_start(p, true, 0)
	var same: bool = lists == FootRouteTests._hall_lists(p)
	TestFixtures.check(res, "hall jobs: a stepped warm with pops %d fills the entry memo with the lists warm_start gives"
		% PASS_POPS, stepped.is_warm() and jobs == 2 * sets.size() and searched == 0 and same,
		"%d jobs, %d frames, %d searches after, same %s" % [jobs, frames, searched, same])
	RouteMeasure.reset()
	var loaded := TripWarmer.new(null)
	loaded.queue_hall()
	var queued: int = _hall_count(loaded)
	await loaded.drain(LoadPace.new())
	var searched1: int = RouteMeasure.walk_searches()
	FootRouteTests._hall_lists(p)
	var after: int = RouteMeasure.walk_searches() - searched1
	TestFixtures.check(res, "hall jobs: a loading drain with all false searches the hall jobs of both classes",
		queued == 2 * sets.size() and _hall_count(loaded) == 0 and after == 0,
		"%d queued, %d left, %d searches after" % [queued, _hall_count(loaded), after])
	_hall_changes(res, sets.size())
	_end_onboarding()


#[normal hall job first, exempt hall job ahead of every other exempt job] of the queue of warmer.
static func _hall_order(warmer: TripWarmer) -> Array:
	var q: Array[Dictionary] = warmer._queue
	var normal_first: bool = not q.is_empty() and q[0].has("hall") and not bool(q[0]["exempt"])
	var exempt_first: bool = false
	for job: Dictionary in q:
		if bool(job["exempt"]):
			exempt_first = job.has("hall")
			break
	return [normal_first, exempt_first]


static func _hall_count(warmer: TripWarmer) -> int:
	var n: int = 0
	for job: Dictionary in warmer._queue:
		n += 1 if job.has("hall") else 0
	return n


#A freed warmer takes its own hook out of GuildHallState.changed_hooks, leaves the hook of another warmer, and no hook
#left there is invalid.
static func _case_hall_hook_freed(res: Dictionary) -> void:
	var before: int = GuildHallState.changed_hooks.size()
	var kept: TripWarmer = TripWarmer.new(null)
	var warmer: TripWarmer = TripWarmer.new(null)
	var added: int = GuildHallState.changed_hooks.size() - before
	var kept_ref: WeakRef = kept._hall_ref
	var freed_ref: WeakRef = warmer._hall_ref
	warmer = null
	var left: int = GuildHallState.changed_hooks.size() - before
	var invalid: int = 0
	var own: int = 0
	var gone: int = 0
	for hook: Callable in GuildHallState.changed_hooks:
		invalid += 0 if hook.is_valid() else 1
		var bound: Array = hook.get_bound_arguments()
		own += 1 if bound.size() == 1 and is_same(bound[0], kept_ref) else 0
		gone += 1 if bound.size() == 1 and is_same(bound[0], freed_ref) else 0
	TestFixtures.check(res, "hall jobs: a freed warmer takes only its own hook out of the guild hall change hooks",
		added == 2 and left == 1 and invalid == 0 and own == 1 and gone == 0,
		"added %d, left %d, invalid %d, kept %d, freed %d" % [added, left, invalid, own, gone])
	kept = null


#A save restored from a cold walk memo at the onboarding hall and at the FAR_HALL hall into a warmer with no frame
#search: driven, the restore drains the hall jobs and the normal trips; inline, the hall jobs stay queued; a strict
#failure drains nothing. Prints the driven and undriven drain time of each hall.
static func _case_restore_drain(res: Dictionary, host: Node) -> void:
	_restore_step_order(res)
	for hall: String in ["", FAR_HALL]:
		await _warm_onboarding(host)
		if not hall.is_empty():
			_found_hall(GuildSites.nation_id(hall))
		if not MapData.has_bake() or MapData.routes() == null or not GuildHallState.is_placed():
			TestFixtures.skip(res, "restore drain", "no bake, network or placed hall")
			_end_restore_drain(host)
			return
		await _restore_drain_at(res, host, hall)
	await _restore_failed_drain(res, host)
	_end_restore_drain(host)


static func _end_restore_drain(host: Node) -> void:
	RouteMeasure.reset()
	GameState.trip_warmer = TripWarmer.new(host.get_tree())
	_end_onboarding()


static func _restore_step_order(res: Dictionary) -> void:
	var steps: Array[LoadStep] = GameState.restore_steps({})
	var loaded: int = _restore_step_at(steps, &"_restore_loaded")
	var trips: int = _restore_step_at(steps, &"_restore_trips")
	var end: int = _restore_step_at(steps, &"_restore_end")
	TestFixtures.check(res, "restore drain: the trips step runs after game_loaded and before the restore ends",
		loaded >= 0 and trips == loaded + 1 and end == trips + 1, "loaded %d, trips %d, end %d" % [loaded, trips, end])


#The index of the restore step whose job work is method; -1 when none is.
static func _restore_step_at(steps: Array[LoadStep], method: StringName) -> int:
	for i: int in steps.size():
		var bound: Array = steps[i].work.get_bound_arguments()
		if not bound.is_empty() and bound[-1] is Callable and (bound[-1] as Callable).get_method() == method:
			return i
	return -1


#[hall jobs, normal class posting jobs] queued in warmer.
static func _restore_left(warmer: TripWarmer) -> Vector2i:
	var left := Vector2i.ZERO
	for job: Dictionary in warmer._queue:
		if job.has("hall"):
			left.x += 1
		elif not bool(job["exempt"]):
			left.y += 1
	return left


static func _restore_gate_sets() -> Array[int]:
	var sets: Array[int] = [0]
	if MapWallGates.bits() != 0:
		sets.append(MapWallGates.bits())
	return sets


#hall is the nation the hall was founded in; empty for the onboarding hall.
static func _restore_drain_at(res: Dictionary, host: Node, hall: String) -> void:
	var place: String = GuildHallState.nation_name()
	var at_hall: bool = hall.is_empty() or place == hall
	var parts: Dictionary = SAVE_CASES._pack_all()
	var probe := TripWarmer.new(null)
	GameState.trip_warmer = probe
	RouteMeasure.reset()
	var marks: Array[int] = []
	var pace := LoadPace.new(host.get_tree())
	pace.step_started.connect(func(_i: int, _n: int, _row: StringName) -> void: marks.append(Time.get_ticks_usec()))
	var steps: Array[LoadStep] = GameState.restore_steps({"parts": parts})
	var at: int = _restore_step_at(steps, &"_restore_trips")
	await pace.run(steps)
	var driven_ms: float = float(marks[at + 1] - marks[at]) / 1000.0 if at >= 0 and marks.size() > at + 1 else -1.0
	var left: Vector2i = _restore_left(probe)
	var p: Vector2 = LocationPoint.home().img_px
	var sets: Array[int] = _restore_gate_sets()
	var cold: Array[String] = []
	for gates: int in sets:
		for exempt: bool in [false, true]:
			if not RouteMeasure.start_warm(p, exempt, gates):
				cold.append("gates %d exempt %s" % [gates, exempt])
	TestFixtures.check(res, "restore drain: a driven restore at the %s hall leaves no hall job and no normal trip queued "
		% place + "and the hall walks warm", at_hall and GameState.restored and left == Vector2i.ZERO and cold.is_empty(),
		"hall at %s, restored %s, %d hall jobs, %d normal jobs, cold %s, driven drain %.0f ms" % [place,
		GameState.restored, left.x, left.y, str(cold), driven_ms])
	RouteMeasure.reset()
	GameState.restore_campaign(parts)
	var queued: Vector2i = _restore_left(probe)
	var t0: int = Time.get_ticks_usec()
	await probe.drain(LoadPace.new())
	var undriven_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	TestFixtures.check(res, "restore drain: an inline restore at the %s hall leaves the hall jobs queued" % place,
		GameState.restored and queued.x == 2 * sets.size(), "%d hall jobs of %d, undriven drain %.0f ms"
		% [queued.x, 2 * sets.size(), undriven_ms])


#A strict restore that fails on a refused section skips the trips step: the hall and board jobs queued before it stay
#queued.
static func _restore_failed_drain(res: Dictionary, host: Node) -> void:
	await _warm_onboarding(host)
	var parts: Dictionary = SAVE_CASES._pack_all()
	SaveParts.register(&"restore_probe", func(_ctx: SaveContext) -> Dictionary: return {}, SAVE_CASES._probe_reader)
	parts[&"restore_probe"] = {&"restore_probe": {}}
	var probe := TripWarmer.new(null)
	GameState.trip_warmer = probe
	RouteMeasure.reset()
	probe.queue_hall()
	probe.queue_board(GameState.board)
	var before: Vector2i = _restore_left(probe)
	var size_before: int = probe._queue.size()
	var strict: bool = GameState.strict_restore
	GameState.strict_restore = true
	var pace := LoadPace.new(host.get_tree())
	await pace.run(GameState.restore_steps({"parts": parts}))
	_drop_save_part(&"restore_probe")
	GameState.strict_restore = strict
	var after: Vector2i = _restore_left(probe)
	var size_after: int = probe._queue.size()
	TestFixtures.check(res, "restore drain: a failed driven restore leaves the queue unchanged",
		not GameState.restored and before.x > 0 and before.y > 0 and after == before and size_after == size_before,
		"%d hall jobs, %d normal jobs, %d queued before; %d, %d, %d after" % [before.x, before.y, size_before, after.x,
		after.y, size_after])


static func _drop_save_part(id: StringName) -> void:
	var at: int = SaveParts._find(id)
	if at >= 0:
		SaveParts._entries.remove_at(at)


static func _hall_changes(res: Dictionary, sets: int) -> void:
	var warmer := TripWarmer.new(null)
	var counts: PackedInt32Array = []
	GuildHallState.clear()
	warmer._queue.clear()
	GuildHallSetup.found(GuildHallSetup.default_site(), GuildHallSetup.LOADOUT_DEFAULT)
	counts.append(_hall_count(warmer))
	warmer._queue.clear()
	GuildHallState.set_paths(GuildHallState.paths())
	counts.append(_hall_count(warmer))
	warmer._queue.clear()
	GuildHallState.set_link(GuildHallState.link())
	counts.append(_hall_count(warmer))
	var whole: int = 0
	for c: int in counts:
		whole += 1 if c == 2 * sets else 0
	TestFixtures.check(res, "hall jobs: founding the hall, set_paths and set_link each queue the hall jobs with no repeats",
		whole == counts.size(), "%s jobs, %d per change" % [str(counts), 2 * sets])
