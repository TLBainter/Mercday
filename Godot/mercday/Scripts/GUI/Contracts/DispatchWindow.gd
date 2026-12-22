class_name DispatchWindow extends Control

#The modal that puts a team on a posting: who goes, how they travel, what it costs and the odds
#that come out of it. It never changes the board by itself; GameState.dispatch does that.

signal dispatched(run: ActiveRun)
signal cancelled
signal failed(entry_id: int)

const SLOT_COUNT: int = 5
const SLOT_SCENE: PackedScene = preload("res://Scenes/GUI/Contracts/TeamSlot.tscn")
const WARN_ODDS: int = 25
const CAUTION_ODDS: int = 50
const SUPPORT_ROLE: String = TeamSlot.DEFAULT_ROLE
const REWARD_UP: Color = GuiColors.GREEN
const REWARD_DOWN: Color = GuiColors.RED
const TIME_COLOR: Color = GuiColors.CREAM

@onready var roster: DispatchRoster = $Margin/Columns/Left
@onready var summary: ContractSummary = $Margin/Columns/Centre/Summary
@onready var venture_selector: TravelSelector = $Margin/Columns/Centre/TravelPanel/Pad/Rows/Venture
@onready var return_selector: TravelSelector = $Margin/Columns/Centre/TravelPanel/Pad/Rows/Return
@onready var slot_row: HBoxContainer = $Margin/Columns/Centre/TeamPanel/Pad/Rows/Slots
@onready var action_bar: ActionBar = $Margin/Columns/Centre/Actions
@onready var preview_panel: ContractPreview = $Margin/Columns/Right
@onready var confirm_dialog: ConfirmDialog = $Confirm
@onready var team_title: Label = $Margin/Columns/Centre/TeamPanel/Pad/Rows/Head/Title
@onready var team_count: Label = $Margin/Columns/Centre/TeamPanel/Pad/Rows/Head/Count
@onready var picker: MercPicker = $Picker
@onready var travel_rows: VBoxContainer = $Margin/Columns/Centre/TravelPanel/Pad/Rows

var contract: ContractView = null
var model: OddsModel = null
var candidates: Array[MercView] = []
var resting_views: Array[MercView] = []
var slots: int = 1
var team: Array[int] = []
var roles: Array[String] = []
var offered_roles: Array[String] = []
#Slots 1..locked_count hold the posting's required roles in order.
var locked_count: int = 0
var venture_mode: Dictionary = {}
var return_mode: Dictionary = {}
#The last optimize_plan result: {team, leader_uid, mode, p, cost}.
var last_plan: Dictionary = {}
#The posting's settled chained trips, mode key -> {out, back} (DispatchTravel.settle); empty off the board.
var trips: Dictionary = {}
#Optimize's vacation screen {pool, pending} while Optimize runs; empty for manual placement.
var _screen: Dictionary = {}

enum Pending { NONE, OPTIMIZE, CLEAR, CANCEL, WARN, CAUTION, FINAL, DONE, FAILED }

var _pending: Pending = Pending.NONE
var _last_run: ActiveRun = null
#The uid each slot held at the last refresh; _build_state seeds it with the empty team, so the opening refresh is silent.
var _slot_uids: Array[int] = []
var _popup: ViewerPopup = null
var _fleet_label: Label = null
#The odds the open recap shows; -1 while no recap is up.
var _recap_odds: int = -1
#Set before the window enters the tree: the posting state is built on the next frame, apart from the scene readies.
var staged: bool = false
var _built: bool = false
var _slots_wired: bool = false
var _sent: bool = false
#The board entry this window asked the trip warmer to search first.
var _warm_entry: BoardEntry = null


func _ready() -> void:
	add_child(TimeHold.new())
	confirm_dialog.cancelled.connect(_on_cancelled)
	confirm_dialog.chosen.connect(_on_chosen)
	action_bar.optimize_pressed.connect(_on_optimize_pressed)
	action_bar.clear_pressed.connect(_on_clear_pressed)
	action_bar.cancel_pressed.connect(_on_cancel_pressed)
	action_bar.dispatch_pressed.connect(_on_dispatch_pressed)
	venture_selector.set_leg(0, "Venture")
	return_selector.set_leg(1, "Return")
	var caption_width: float = maxf(venture_selector.caption_width(),
		return_selector.caption_width())
	venture_selector.set_caption_width(caption_width)
	return_selector.set_caption_width(caption_width)
	venture_selector.mode_selected.connect(pick_travel)
	return_selector.mode_selected.connect(pick_travel)
	roster.picked.connect(_on_roster_picked)
	roster.remove_requested.connect(_on_roster_remove)
	picker.picked.connect(place)
	picker.removed.connect(remove_slot)
	roster.hire_button().pressed.connect(_open_hiring)
	GameState.roster_changed.connect(_resync)
	GameState.views_refreshed.connect(_resync)
	_fleet_label = Label.new()
	_fleet_label.name = "Fleet"
	_fleet_label.add_theme_color_override("font_color", GuiColors.MUTED)
	travel_rows.add_child(_fleet_label)
	GuildBuild.changed_hooks.append(_on_guild_changed)
	action_bar.optimize_button.disabled = true
	if not await _next_stage():
		return
	_build_state()
	_wire_slots()
	_default_travel()
	_built = true
	action_bar.optimize_button.disabled = false
	_refresh()
	if not await _next_stage():
		return
	_grow_slots(SLOT_COUNT)


#A staged window spreads its build over frames; false once the window has left the tree meanwhile.
func _next_stage() -> bool:
	if not staged:
		return true
	await get_tree().process_frame
	return is_inside_tree() and not is_queued_for_deletion()


func is_built() -> bool:
	return _built


func _exit_tree() -> void:
	GuildBuild.changed_hooks.erase(_on_guild_changed)
	if GameState.trip_warmer != null and _warm_entry != null and is_same(GameState.trip_warmer.preferred(), _warm_entry):
		GameState.trip_warmer.prefer(null)


func _on_guild_changed() -> void:
	_refresh()


func fleet_label() -> Label:
	return _fleet_label


func confirm() -> ConfirmDialog:
	return confirm_dialog


func roster_panel() -> DispatchRoster:
	return roster


func preview_of() -> ContractPreview:
	return preview_panel


func popup() -> ViewerPopup:
	return _popup


func slot_at(index: int) -> TeamSlot:
	if index < 0 or index >= slot_row.get_child_count():
		return null
	return slot_row.get_child(index) as TeamSlot


func slot_count() -> int:
	return slots


func team_uids() -> Array[int]:
	var out: Array[int] = []
	for uid: int in team:
		if uid != 0:
			out.append(uid)
	return out


#True when the mercs behind uids walk as the exempt foot class (PartyPace.exempt).
func foot_exempt(uids: Array[int]) -> bool:
	var party: Array = []
	for uid: int in uids:
		party.append(GameState.merc_by_uid(uid))
	return bool(PartyPace.exempt(party)["exempt"])


#The mercs behind uids whose prices a fare reads; a uid with no merc on the roster adds none.
func team_mercs(uids: Array[int]) -> Array:
	var party: Array = []
	for uid: int in uids:
		var merc: MercenaryData = GameState.merc_by_uid(uid)
		if merc != null:
			party.append(merc)
	return party


#The foot minutes out and back for the class of the mercs behind uids: the view's minutes for the normal class, -1 on
#a side without a foot route; a missing way back bills the minutes out.
func foot_pair(uids: Array[int]) -> Vector2i:
	if contract == null:
		return Vector2i(-1, -1)
	var entry: BoardEntry = board_entry()
	var pair: Vector2i = Vector2i(contract.foot_minutes, contract.foot_back_minutes)
	if entry != null and foot_exempt(uids):
		pair = Vector2i(Reachability.entry_minutes(entry, Reachability.FOOT, true),
			Reachability.entry_back_minutes(entry, Reachability.FOOT, true))
	if pair.y < 0:
		pair.y = pair.x
	return pair


#The foot minutes out for the class of the mercs behind uids, as foot_pair's x without measuring the way back.
func foot_out(uids: Array[int]) -> int:
	if contract == null:
		return -1
	var entry: BoardEntry = board_entry()
	if entry != null and foot_exempt(uids):
		return Reachability.entry_minutes(entry, Reachability.FOOT, true)
	return contract.foot_minutes


func filled_count() -> int:
	return team_uids().size()


func team_size() -> int:
	return maxi(1, filled_count())


func place(uid: int, slot: int) -> bool:
	if not _built or slot < 0 or slot >= slots or uid == 0:
		return false
	if _view_of(uid) == null:
		return false
	for i: int in team.size():
		if team[i] == uid:
			team[i] = 0
	team[slot] = uid
	_refresh()
	return true


func remove_slot(slot: int) -> void:
	if slot < 0 or slot >= team.size():
		return
	team[slot] = 0
	_refresh()


#Trades two slots, both mercs and, between support slots, the roles they were given.
#Slot 0 is always the Leader, so a swap that touches it moves the mercs only.
func swap_slots(from_slot: int, to_slot: int) -> void:
	if from_slot < 0 or to_slot < 0 or from_slot >= slots or to_slot >= slots:
		return
	if from_slot == to_slot:
		return
	var uid: int = team[from_slot]
	team[from_slot] = team[to_slot]
	team[to_slot] = uid
	if from_slot > 0 and to_slot > 0 and not is_locked(from_slot) and not is_locked(to_slot):
		var role_name: String = roles[from_slot]
		roles[from_slot] = roles[to_slot]
		roles[to_slot] = role_name
	_refresh()


#Opens the merc picker over a slot; every candidate is listed, the best fit for it first.
func open_picker(slot: int) -> void:
	if picker == null or contract == null or slot < 0 or slot >= slots:
		return
	var scores: Dictionary = scores_for(slot)
	var placed: Dictionary = placed_slots()
	var rows: Array[Dictionary] = []
	for view: MercView in candidates:
		rows.append({"id": view.uid, "name": view.name, "fit": float(scores.get(view.uid, 0.0)),
			"view": view, "where": MercPicker.where_text(view, placed, slot)})
	rows.sort_custom(CrewCandidates.by_fit_then_name)
	for row: Dictionary in rows:
		row["fit"] = MatchScore.odds_stars(float(row["fit"]))
	picker.title = "Select Leader" if slot == 0 else "Select %s" % roles[slot]
	picker.open_for(slot, rows, MercPicker.holds_slot(placed, slot))


#Every placed merc against the slot holding it, for the picker in slot N note.
func placed_slots() -> Dictionary:
	var out: Dictionary = {}
	for i: int in team.size():
		if team[i] != 0:
			out[team[i]] = i
	return out


#Every candidate's team chance with them in that slot, uid to chance; a merc placed elsewhere is moved there.
func scores_for(slot: int) -> Dictionary:
	var out: Dictionary = {}
	if contract == null or slot < 0 or slot >= roles.size():
		return out
	for view: MercView in candidates:
		out[view.uid] = DispatchPricing.chance_in(model, team, roles, view.uid, slot)
	return out


#The line under the Team title: slots filled, slots available and slots the posting demands.
func team_count_text() -> String:
	if contract == null:
		return ""
	return "%d / %d, %d required" % [filled_count(), contract.merc_max, min_count()]


func is_locked(slot: int) -> bool:
	return slot >= 1 and slot <= locked_count


func locked_filled() -> bool:
	for i: int in range(1, mini(locked_count + 1, team.size())):
		if team[i] == 0:
			return false
	return true


#The required count with every locked slot counted, so a view with a low merc_min still waits for them.
func min_count() -> int:
	if contract == null:
		return 1 + locked_count
	return maxi(contract.merc_min, 1 + locked_count)


func set_role(slot: int, role_name: String) -> void:
	if slot <= 0 or slot >= roles.size() or is_locked(slot):
		return
	if not offered_roles.has(role_name):
		return
	roles[slot] = role_name
	var node: TeamSlot = slot_at(slot)
	if node != null:
		node.set_role(role_name)
	_refresh()


func pick_travel(leg: int, key: String) -> void:
	var mode: Dictionary = GuiTypes.travel_mode(key)
	if not _built or mode.is_empty():
		return
	if leg == 0:
		if str(venture_mode.get("key", "")) == key:
			return
		venture_mode = mode
		venture_selector.select_key(key)
	else:
		if str(return_mode.get("key", "")) == key:
			return
		return_mode = mode
		return_selector.select_key(key)
	_refresh()


#Optimize takes one optimize_plan result: the team with its leader in slot 0, the venture and the odds.
func optimize() -> void:
	if contract == null:
		return
	var pair: Vector2i = foot_pair(team_uids())
	var hours: float = ContractPreview.total_hours(contract, venture_mode, return_mode, pair.x, pair.y, out_side(),
		back_side())
	var trip_span: Vector2i = DispatchLogic.trip_days(CampaignClock.now(), hours)
	_screen = DispatchLogic.vacation_screen(candidates, BenefitsManager.book, trip_span.x, trip_span.y)
	var request: Dictionary = optimize_request()
	var pool_uids: Array[int] = []
	for view: MercView in (_screen["pool"] as Array[MercView]):
		pool_uids.append(view.uid)
	var pending: Array[int] = _screen["pending"]
	var plain: Callable = request["chance_fn"]
	request["uids"] = pool_uids
	request["chance_fn"] = DispatchLogic.vacation_odds(plain, pending)
	last_plan = DispatchLogic.optimize_plan(request)
	var picked: Array[int] = last_plan.get("team", [] as Array[int])
	if not pending.is_empty() and not picked.is_empty():
		last_plan["p"] = float(plain.call(picked.duplicate(), int(last_plan["leader_uid"])))
	for i: int in team.size():
		team[i] = 0
		if not is_locked(i):
			roles[i] = SUPPORT_ROLE
	if not roles.is_empty():
		roles[0] = ContractResultData.ROLE_LEADER
	for i: int in mini(picked.size(), slots):
		team[i] = picked[i]
	_fill_to_minimum()
	_screen = {}
	var picked_pair: Vector2i = foot_pair(team_uids())
	var outs: Dictionary = DispatchTravel.sides(board_entry(), trips, false)
	var backs: Dictionary = DispatchTravel.sides(board_entry(), trips, true)
	var trip: Dictionary = DispatchLogic.plan_travel(GuiTypes.TRAVEL_MODES, GameState.bank_notes,
		team_size(), contract.merc_min, contract.distance_km, venture_keys(), return_keys(), picked_pair.x,
		picked_pair.y, DispatchTravel.side_legs(outs), DispatchTravel.side_legs(backs), DispatchTravel.side_minutes(outs),
		DispatchTravel.side_minutes(backs), team_mercs(team_uids()))
	var venture: Dictionary = trip.get("venture", {})
	var chosen: Dictionary = GuiTypes.travel_mode(String(last_plan.get("mode", "")))
	if not chosen.is_empty() and not picked.is_empty():
		venture = chosen
	if venture.is_empty():
		_default_travel()
	else:
		venture_mode = venture
		var ret: Dictionary = trip.get("ret", {})
		return_mode = GuiTypes.travel_mode(Reachability.FOOT) if ret.is_empty() else ret
	_refresh()


#The optimize_plan request for this posting: available candidates, the size bounds and the window's callables.
func optimize_request() -> Dictionary:
	var uids: Array[int] = []
	for view: MercView in candidates:
		uids.append(view.uid)
	var keys: Array[String] = venture_keys()
	var outs: Dictionary = DispatchTravel.sides(board_entry(), trips, false)
	var mode_fn: Callable = func(members: Array[int]) -> Dictionary:
		return DispatchTravel.outbound_for(contract, members.size(), keys, foot_out(members), outs, team_mercs(members))
	return DispatchLogic.build_request(uids, mini(min_count(), slots), slots, contract.entry_id, model,
		contract.contract, _open_postings(), mode_fn, _view_of)


func _open_postings() -> Array[ContractData]:
	var out: Array[ContractData] = []
	if GameState.board == null:
		return out
	for entry: BoardEntry in GameState.board.available():
		if entry != null and entry.contract != null:
			out.append(entry.contract)
	return out


#The posting refuses a team under its required count, so Optimize tops the picks up to that floor.
func _fill_to_minimum() -> void:
	if contract == null:
		return
	var floor_count: int = mini(min_count(), slots)
	while filled_count() < floor_count:
		var slot: int = _first_empty_slot()
		if slot < 0:
			return
		var uid: int = _best_unplaced(slot)
		if uid == 0:
			return
		team[slot] = uid


func _first_empty_slot() -> int:
	for i: int in team.size():
		if team[i] == 0:
			return i
	return -1


#The free merc with the highest chance in the slot, however low; a tie keeps pool order. During Optimize the pool is
#the vacation pool and a pending merc goes only when no other is left. 0 only when the pool has no free merc.
func _best_unplaced(slot: int) -> int:
	var scores: Dictionary = scores_for(slot)
	var placed: Dictionary = placed_slots()
	var pending: Array[int] = _screen.get("pending", [] as Array[int])
	var best_uid: int = 0
	var best_score: float = -INF
	var late_uid: int = 0
	var late_score: float = -INF
	for view: MercView in (_screen.get("pool", candidates) as Array[MercView]):
		if placed.has(view.uid):
			continue
		var value: float = float(scores.get(view.uid, 0.0))
		if pending.has(view.uid):
			if value > late_score:
				late_score = value
				late_uid = view.uid
		elif value > best_score:
			best_score = value
			best_uid = view.uid
	return best_uid if best_uid != 0 else late_uid


func clear_team() -> void:
	for i: int in team.size():
		team[i] = 0
	for i: int in range(1, roles.size()):
		if not is_locked(i):
			roles[i] = SUPPORT_ROLE
	_default_travel()
	_refresh()


func travel_total() -> int:
	if contract == null:
		return 0
	var legs: Vector2i = _leg_costs(foot_pair(team_uids()))
	return legs.x + legs.y


func current_odds() -> int:
	var uids: Array[int] = team_uids()
	if uids.is_empty() or model == null:
		return 0
	return OddsEstimator.odds(model, uids, team[0] if team[0] != 0 else -1, DispatchPricing.role_map(team, roles))


#Dirty means anything sits off the opening state: a filled slot, a leg off foot or a changed role.
func is_dirty() -> bool:
	for uid: int in team:
		if uid != 0:
			return true
	if str(venture_mode.get("key", "")) != Reachability.FOOT:
		return true
	if str(return_mode.get("key", "")) != Reachability.FOOT:
		return true
	for i: int in range(1, roles.size()):
		if not is_locked(i) and roles[i] != SUPPORT_ROLE:
			return true
	return false


func ready_to_dispatch() -> bool:
	if contract == null or team.is_empty():
		return false
	return team[0] != 0 and filled_count() >= min_count() and locked_filled() and fares_ok() \
		and venture_keys().has(str(venture_mode.get("key", ""))) and return_keys().has(str(return_mode.get("key", ""))) \
		and refusals().is_empty()


#Each seated merc that refuses the send at the window odds, as {uid, reason} (DispatchGate).
func refusals() -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	if contract == null:
		return none
	var seated: Array = team_mercs(team_uids())
	for merc: Variant in seated:
		if merc is MercenaryData and (merc as MercenaryData).dispatch_min_odds > 0:
			return DispatchGate.for_odds(contract.contract, current_odds(), seated)
	return none


#The board entry behind the posting, or null when the view is not on the board.
func board_entry() -> BoardEntry:
	if contract == null or GameState.board == null:
		return null
	return GameState.board.entry(contract.entry_id)


func venture_keys() -> Array[String]:
	return DispatchTravel.venture_keys(_gate_entry())


func return_keys() -> Array[String]:
	return DispatchTravel.return_keys(_gate_entry())


func fares_ok() -> bool:
	return contract != null and DispatchTravel.fares_ok(venture_mode, return_mode, _leg_costs(foot_pair(team_uids())),
		GameState.bank_notes)


#The venture and return fares at the price modifiers of the placed team; travel_total, fares_ok, the tiles and the
#preview all read these, and the run is charged their sum.
func _leg_costs(pair: Vector2i) -> Vector2i:
	return DispatchTravel.leg_costs(contract, venture_mode, return_mode, team_size(), pair.x, pair.y, out_side(),
		back_side(), team_mercs(team_uids()))


#The settled out side of the picked venture mode (DispatchTravel.side); empty for a mode without a chained trip.
func out_side() -> Dictionary:
	return DispatchTravel.side(board_entry(), trips, str(venture_mode.get("key", "")), false)


#The settled back side of the picked return mode; empty for a mode without a chained trip.
func back_side() -> Dictionary:
	return DispatchTravel.side(board_entry(), trips, str(return_mode.get("key", "")), true)


func _gate_entry() -> BoardEntry:
	return DispatchTravel.gate_entry(contract, board_entry())


#Builds the run and hands it to GameState; the answer dialog says which way it went.
func commit() -> bool:
	if contract == null or GuildGate.contracts_reason() != "":
		return false
	var run: ActiveRun = ActiveRun.new()
	run.entry_id = contract.entry_id
	run.reward = contract.reward
	run.travel_cost = travel_total()
	run.odds = current_odds()
	run.model = model
	run.travel_mode = str(venture_mode.get("key", Reachability.FOOT))
	run.return_mode = str(return_mode.get("key", Reachability.FOOT))
	run.foot_exempt = foot_exempt(team_uids())
	var pair: Vector2i = foot_pair(team_uids())
	run.hours = roundf(ContractPreview.total_hours(contract, venture_mode, return_mode, pair.x, pair.y, out_side(),
		back_side()))
	run.out_legs = DispatchTravel.run_legs(trips, run.travel_mode, false)
	run.back_legs = DispatchTravel.run_legs(trips, run.return_mode, true)
	var members: Array[TeamMember] = []
	for i: int in team.size():
		if team[i] == 0:
			continue
		var member: TeamMember = TeamMember.new()
		member.merc_uid = team[i]
		member.role = roles[i]
		member.match = _stars_for(i)
		members.append(member)
	run.team = members
	_last_run = run
	var ok: bool = GameState.dispatch(contract.entry_id, run)
	_recap_odds = -1
	if ok:
		_sent = true
		if Onboarding.flag(&"sure_first", false) == true:
			Onboarding.set_flag(&"sure_contract", contract.entry_id)
			Onboarding.set_flag(&"sure_first", false)
		_pending = Pending.DONE
		confirm_dialog.ask_buttons("Team Dispatched!", _dispatched_text(), ["OK"],
			ConfirmDialog.Severity.GREEN, [ConfirmDialog.Kind.GO])
		EventTargets.tag(confirm_dialog.go_button(), &"dispatch_ok")
	else:
		_pending = Pending.FAILED
		UiSfx.reject_press()
		confirm_dialog.ask_buttons("Dispatch failed",
			"The posting closed or a merc is no longer available.", ["OK"],
			ConfirmDialog.Severity.INFO, [ConfirmDialog.Kind.GO])
	return ok


func _build_state() -> void:
	if contract == null:
		return
	var required: Array[String] = []
	if contract.contract != null:
		required = contract.contract.required_roles
	locked_count = mini(required.size(), SLOT_COUNT - 1)
	slots = clampi(maxi(contract.merc_max, 1 + locked_count), 1, SLOT_COUNT)
	team.resize(slots)
	roles.resize(slots)
	for i: int in slots:
		team[i] = 0
		roles[i] = ContractResultData.ROLE_LEADER if i == 0 else SUPPORT_ROLE
		if is_locked(i):
			roles[i] = required[i - 1]
	_slot_uids.assign(team)
	_grow_slots(slots)
	trips = GameState.trip_warmer.settled(board_entry()) if GameState.trip_warmer != null \
		else DispatchTravel.settle(board_entry())
	if GameState.trip_warmer != null:
		_warm_entry = board_entry()
		GameState.trip_warmer.prefer(_warm_entry)
	model = DispatchPricing.prepared_model(contract)
	candidates = _free_views()
	resting_views = _resting_views()
	summary.set_contract(contract)
	roster.configure(candidates, _price_of, resting_views, false)


func _free_views() -> Array[MercView]:
	var out: Array[MercView] = []
	var busy: Array[int] = GameState.busy_uids()
	var only: Array = Onboarding.flag(&"roster", []) as Array
	for view: MercView in GameState.roster:
		if busy.has(view.uid) or view.status != GuiTypes.MercStatus.AVAILABLE:
			continue
		if not only.is_empty() and not only.has(view.uid):
			continue
		out.append(view)
	return out


#Mercs back from a contract and still resting: listed in the roster with their status, never pickable.
func _resting_views() -> Array[MercView]:
	var out: Array[MercView] = []
	for view: MercView in GameState.roster:
		if view.status == GuiTypes.MercStatus.RESTING:
			out.append(view)
	return out


#A hire, a departure, or equipment, states or HP changing while open: the list follows the roster and picks
#still free stay seated. Time is held, so only real changes arrive.
func _resync() -> void:
	if contract == null or _last_run != null or not _built:
		return
	model = DispatchPricing.extend_model(model, contract)
	candidates = _free_views()
	resting_views = _resting_views()
	for i: int in team.size():
		if team[i] != 0 and _view_of(team[i]) == null:
			team[i] = 0
	roster.configure(candidates, _price_of, resting_views, false)
	_refresh()


func _open_hiring() -> void:
	if _popup != null:
		return
	_popup = ViewerPopup.show_hiring(self, FinanceViewer.NO_FIXED,
		contract.contract if contract != null else null)
	if _popup != null:
		_popup.closed.connect(_on_popup_closed)


func _on_popup_closed() -> void:
	_popup = null


#Support always, then the contract's Roles (Guide included) in GuiTypes.ROLES order; the leader is never offered.
static func roles_for(data: ContractData) -> Array[String]:
	if data == null:
		return TeamSlot.slot_roles()
	var out: Array[String] = [SUPPORT_ROLE]
	for role_name: String in GuiTypes.ROLES:
		if role_name != ContractResultData.ROLE_LEADER and not out.has(role_name) and data.roles.has(role_name):
			out.append(role_name)
	return out


func _wire_slots() -> void:
	offered_roles = roles_for(contract.contract if contract != null else null)
	for i: int in range(1, mini(locked_count + 1, roles.size())):
		if not offered_roles.has(roles[i]):
			offered_roles.append(roles[i])
	_slots_wired = true
	for i: int in slot_row.get_child_count():
		_wire_slot(i)


#The scene holds the first slot; the slots the posting takes are added with its state and the hidden rest after it.
func _grow_slots(count: int) -> void:
	for i: int in range(slot_row.get_child_count(), count):
		var node: TeamSlot = SLOT_SCENE.instantiate()
		node.name = "Slot%d" % i
		slot_row.add_child(node)
		if _slots_wired:
			_wire_slot(i)


func _wire_slot(i: int) -> void:
	var node: TeamSlot = slot_at(i)
	if node == null:
		return
	node.set_slot(i, _is_required(i))
	node.visible = i < slots
	node.required = contract != null and i < min_count()
	node.set_offered(offered_roles)
	node.set_locked(roles[i] if is_locked(i) and i < roles.size() else "")
	node.dropped.connect(place)
	node.cleared.connect(remove_slot)
	node.clicked.connect(open_picker)
	node.role_changed.connect(set_role)
	node.swapped.connect(swap_slots)


func _is_required(index: int) -> bool:
	return index == 0 or is_locked(index) or (contract != null and index < min_count())


#Both legs open on foot; a leg with exactly one open mode opens on that mode. No faster default mode is chosen.
func _default_travel() -> void:
	var foot: Dictionary = GuiTypes.travel_mode(Reachability.FOOT)
	venture_mode = foot
	return_mode = foot
	if contract == null:
		return
	var out_keys: Array[String] = venture_keys()
	if out_keys.size() == 1:
		venture_mode = GuiTypes.travel_mode(out_keys[0])
	var back_keys: Array[String] = return_keys()
	if back_keys.size() == 1:
		return_mode = GuiTypes.travel_mode(back_keys[0])


func _refresh() -> void:
	if not _built or contract == null:
		return
	roster.set_taken(team_uids())
	_refresh_slots()
	var crew_size: int = team_size()
	var pair: Vector2i = foot_pair(team_uids())
	var legs: Vector2i = _leg_costs(pair)
	venture_selector.select_key(str(venture_mode.get("key", "")))
	return_selector.select_key(str(return_mode.get("key", "")))
	var entry: BoardEntry = _gate_entry()
	var shown: Array[String] = DispatchTravel.shown_keys(entry)
	var bars: Dictionary = DispatchTravel.bars(entry)
	var return_hold: int = 0 if str(return_mode.get("key", "")) == Reachability.FOOT else legs.y
	var party: Array = team_mercs(team_uids())
	venture_selector.configure(crew_size, contract.merc_min, contract.distance_km,
		GameState.bank_notes, return_hold, shown, venture_keys(), bars, pair.x, -1,
		DispatchTravel.sides(board_entry(), trips, false), party)
	return_selector.configure(crew_size, contract.merc_min, contract.distance_km,
		GameState.bank_notes, legs.x, shown, shown, bars, pair.x, pair.y, DispatchTravel.sides(board_entry(), trips, true),
		party)
	preview_panel.set_preview(ContractPreview.preview(contract, venture_mode, return_mode, crew_size, pair.x, pair.y,
		out_side(), back_side(), party))
	var odds: int = current_odds()
	action_bar.set_odds(odds)
	action_bar.set_hint(_hint())
	action_bar.set_ready(ready_to_dispatch())
	action_bar.set_dirty(is_dirty())
	team_count.text = team_count_text()
	var fleet: String = GuildGate.fleet_line()
	_fleet_label.text = fleet
	_fleet_label.visible = fleet != ""


func _refresh_slots() -> void:
	_play_slot_sound()
	var leader: MercenaryData = _leader_merc()
	for i: int in slots:
		var node: TeamSlot = slot_at(i)
		if node == null:
			continue
		node.set_slot(i, _is_required(i))
		node.set_locked(roles[i] if is_locked(i) else "")
		if team[i] == 0:
			node.clear_member()
			continue
		var view: MercView = _view_of(team[i])
		if view == null:
			node.clear_member()
			continue
		var own: Array[Dictionary] = []
		var shared: Array[Dictionary] = []
		for row: Dictionary in MatchScore.merc_rows(contract.contract, view.merc, leader):
			if bool(row["shared"]):
				shared.append(row)
			else:
				own.append(row)
		node.set_member(view, _stars_for(i), own, shared)
		node.set_role(roles[i])


#A slot that gained a merc plays equip, a swap or a move included; slots that only emptied play unequip.
func _play_slot_sound() -> void:
	var gained: bool = false
	var lost: bool = false
	for i: int in team.size():
		if team[i] != 0 and team[i] != _slot_uids[i]:
			gained = true
		elif team[i] == 0 and _slot_uids[i] != 0:
			lost = true
	_slot_uids.assign(team)
	if gained:
		UiSfx.play_equip()
	elif lost:
		UiSfx.play_unequip()


func _hint() -> String:
	if team.is_empty() or team[0] == 0:
		return "Pick a leader"
	for i: int in range(1, mini(locked_count + 1, team.size())):
		if team[i] == 0:
			return "Fill the %s slot" % roles[i]
	var missing: int = min_count() - filled_count()
	if missing > 0:
		return "Fill %d required slots" % missing
	var in_time: Array[String] = venture_keys()
	if in_time.is_empty():
		return "No venture reaches in time"
	var key: String = str(venture_mode.get("key", ""))
	var back: String = str(return_mode.get("key", ""))
	if not in_time.has(key) or not return_keys().has(back):
		return String(DispatchTravel.bars(_gate_entry()).get(key if not in_time.has(key) else back, TravelSelector.REASON_LATE))
	if not fares_ok():
		return "Travel costs exceed your notes"
	var refused: Array[Dictionary] = refusals()
	if not refused.is_empty():
		return String(refused[0]["reason"])
	return ""


#The merc priced where a click would seat them: their own slot when placed, else the next open slot, else in
#place of the last slot's holder. {"chance", "role"}; the roster stars, its tooltip and the Best sort read it.
func _price_of(view: MercView) -> Dictionary:
	if contract == null or view == null or view.merc == null or team.is_empty():
		return {"chance": 0.0, "role": ""}
	var slot: int = team.find(view.uid)
	if slot < 0:
		slot = _first_empty_slot()
	if slot < 0:
		slot = team.size() - 1
	return {"chance": DispatchPricing.chance_in(model, team, roles, view.uid, slot), "role": roles[slot]}


#Every filled slot shows the same stars: the odds of the team as it stands.
func _stars_for(index: int) -> float:
	if contract == null or _merc_of(team[index]) == null:
		return 0.0
	return MatchScore.odds_stars(DispatchPricing.chance_of(model, team, roles))


func _leader_merc() -> MercenaryData:
	if team.is_empty() or team[0] == 0:
		return null
	return _merc_of(team[0])


func _merc_of(uid: int) -> MercenaryData:
	var view: MercView = _view_of(uid)
	return view.merc if view != null else null


func _view_of(uid: int) -> MercView:
	for view: MercView in candidates:
		if view.uid == uid:
			return view
	return null


func _names_text() -> String:
	var parts: Array[String] = []
	for uid: int in team_uids():
		var view: MercView = _view_of(uid)
		parts.append(view.name if view != null else "Merc %d" % uid)
	return ", ".join(parts)


func _dispatched_text() -> String:
	var text: String = "%s set out for %s." % [_names_text(), contract.name]
	if GameState.queued.has(contract.entry_id):
		text += " They leave at 6:00 AM."
	return text + "\nTime to complete: %s." % span_text()


#An assigned roster row was clicked: the merc leaves whichever slot holds it.
func _on_roster_remove(uid: int) -> void:
	for i: int in team.size():
		if team[i] == uid:
			remove_slot(i)
			return


func _on_roster_picked(uid: int) -> void:
	var slot: int = _first_empty_slot()
	if slot < 0:
		UiSfx.reject_press()
		for i in slot_count():
			var node: TeamSlot = slot_at(i)
			if node != null and node.is_filled():
				node.reject()
		return
	place(uid, slot)


#A clean form has nothing to lose, so Optimize, Clear and Cancel only ask once something has moved.
func _on_optimize_pressed() -> void:
	if not _built:
		return
	if not is_dirty():
		optimize()
		return
	_pending = Pending.OPTIMIZE
	confirm_dialog.ask_buttons("Are you sure?",
		"Optimizing will clear your current configuration. Are you sure?",
		["Go Back", "Continue"], ConfirmDialog.Severity.ORANGE,
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.WARN])


func _on_clear_pressed() -> void:
	if not _built or not is_dirty():
		return
	_pending = Pending.CLEAR
	confirm_dialog.ask_buttons("Are you sure?", "This will clear all changes to this dispatch.",
		["Cancel", "Yes"], ConfirmDialog.Severity.RED,
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.BAD])


func _on_cancel_pressed() -> void:
	if not is_dirty():
		cancelled.emit()
		return
	_pending = Pending.CANCEL
	confirm_dialog.ask_buttons("Are you sure?",
		"Canceling will discard any changes you have made to this dispatch.",
		["Go Back", "Yes"], ConfirmDialog.Severity.RED,
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.BAD])


func _on_dispatch_pressed() -> void:
	if not _built:
		return
	if not ready_to_dispatch():
		UiSfx.reject_press(action_bar.dispatch_button)
		return
	#MercDave speaks the odds while the walkthrough runs, so Dispatch opens the recap with no warning first.
	_ask_next_step(current_odds(), "final" if Onboarding.active() else "")


#The odds of the recap on screen, or -1 when no recap shows.
func recap_odds() -> int:
	return _recap_odds if _pending == Pending.FINAL and confirm_dialog.is_visible_in_tree() else -1


#True once this window has sent its team.
func sent() -> bool:
	return _sent


#Closes an open recap and the window with nobody sent.
func back_out() -> void:
	if _pending == Pending.FINAL and confirm_dialog.visible:
		_pending = Pending.NONE
		_recap_odds = -1
		confirm_dialog.close()
	if not _sent:
		cancelled.emit()


#One warning at most before the recap: red under 25 percent, orange under 50 percent.
func _ask_next_step(odds: int, stage: String) -> void:
	var closed: String = GuildGate.contracts_reason()
	if closed != "":
		_pending = Pending.NONE
		confirm_dialog.ask_buttons(GuildGate.TITLE, closed, ["Go Back"], ConfirmDialog.Severity.ORANGE,
			[ConfirmDialog.Kind.NEUTRAL])
		return
	if stage == "" and odds < WARN_ODDS:
		_pending = Pending.WARN
		confirm_dialog.ask_buttons("Warning",
			"Chances of success are extremely low! This team is unlikely to succeed. Continue?",
			["Go Back", "Continue Anyway"], ConfirmDialog.Severity.RED,
			[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.BAD])
		return
	if stage != "final" and odds < CAUTION_ODDS:
		_pending = Pending.CAUTION
		confirm_dialog.ask_buttons("Caution",
			"Chances of success are low! This team may fail the contract. Continue?",
			["Go Back", "Continue"], ConfirmDialog.Severity.ORANGE,
			[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.WARN])
		return
	_pending = Pending.FINAL
	_recap_odds = odds
	confirm_dialog.ask_recap("Dispatch This Team?", contract.name, recap_team(),
		recap_stats(odds), ["Cancel", "Let's Go!"], ConfirmDialog.Severity.GREEN,
		[ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.GO])
	EventTargets.tag(confirm_dialog.go_button(), &"dispatch_go")


#The recap team block: every member in slot order beside the role it takes.
func recap_team() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in team.size():
		if team[i] == 0:
			continue
		var view: MercView = _view_of(team[i])
		var merc_name: String = view.name if view != null else "Merc %d" % team[i]
		out.append({"name": merc_name, "role": roles[i]})
	return out


#The time the run takes as the recap and the receipt show it.
func span_text() -> String:
	var pair: Vector2i = foot_pair(team_uids())
	return ContractPreview.days_text(ContractPreview.shown_hours(contract, venture_mode, return_mode,
		pair.x, pair.y, out_side(), back_side()))


#The recap number block: the odds, the time it takes and the reward left after travel.
func recap_stats(odds: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if contract == null:
		return out
	var span: String = span_text()
	var net: int = contract.reward - travel_total()
	var tint: Color = REWARD_UP if net >= 0 else REWARD_DOWN
	out.append({"label": "Success Odds", "value": "%d%%" % odds,
		"color": GuiTypes.odds_color(odds), "key": true})
	out.append({"label": "Time to Complete", "value": span, "color": TIME_COLOR})
	out.append({"label": "Expected Final Reward", "value": "%d" % net, "color": tint,
		"glyph": true})
	return out


func _on_cancelled() -> void:
	var kind: Pending = _pending
	_pending = Pending.NONE
	_finish_receipt(kind)


#Every dispatch dialog puts the safe answer first, so only the last button carries the action on.
func _on_chosen(index: int) -> void:
	var kind: Pending = _pending
	_pending = Pending.NONE
	if index < confirm_dialog.button_count() - 1:
		_finish_receipt(kind)
		return
	match kind:
		Pending.OPTIMIZE:
			optimize()
		Pending.CLEAR:
			clear_team()
		Pending.CANCEL:
			cancelled.emit()
		Pending.WARN, Pending.CAUTION:
			_ask_next_step(current_odds(), "final")
		Pending.FINAL:
			commit()
		_:
			_finish_receipt(kind)


#A receipt reports a dispatch that already happened, so Esc closes it the same way its button does.
func _finish_receipt(kind: Pending) -> bool:
	if kind == Pending.DONE and _last_run != null:
		dispatched.emit(_last_run)
		return true
	if kind == Pending.FAILED and contract != null:
		failed.emit(contract.entry_id)
		return true
	return false
