class_name ContractViewer extends Control

#The Contract Viewer screen: the board on the left, the selected posting on the right.
#It owns the modal popup that carries the Dispatch Window and the merc view, and the one dialog
#that asks before a rejection or a called off dispatch.

const DISPATCH_SCENE: PackedScene = preload("res://Scenes/GUI/Contracts/DispatchWindow.tscn")
const MERC_SCENE: String = "res://Scenes/GUI/Mercs/MercViewer.tscn"
const MISSING_MERC_TEXT: String = "Merc viewer not available"
#The results panel belongs to the Results screen; the viewer only hosts it over itself.
const RESULTS_SCENE: String = "res://Scenes/GUI/Results/ContractResults.tscn"
const RESULT_ROW_ID: StringName = &"result_row"
const NOTES_ID: StringName = &"notes_earned"
#Every range key opened up, so revealing a posting is never undone by a stale slider.
const OPEN_RANGES: Dictionary = {"difficulty_min": 0.0, "difficulty_max": ContractList.DIFFICULTY_MAX, "reward_min": 0}
#Without the list the screen is as wide as the popup that hosts it.
const NO_LIST_WIDTH: float = ViewerPopup.CONTRACT_WIDTH

#The Client Viewer opens this screen on one posting and keeps its own list.
@export var hide_list: bool = false:
	set(value):
		hide_list = value
		_apply_list_mode()

@onready var margin_box: MarginContainer = $Margin
@onready var list_panel: ContractList = $Margin/Columns/Left
@onready var detail_panel: ContractDetail = $Margin/Columns/Right
@onready var popup: SubWindow = $Popup
@onready var confirm_dialog: ConfirmDialog = $Confirm

var selected_id: int = -1
#The Guild Ads campaign whose postings the board lists; 0 lists the whole board.
var campaign_filter: int = 0

#The scene's own minimum, which the screen keeps while the list shows.
var _list_minimum: Vector2 = Vector2.ZERO
enum Pending { NONE, REJECT, CANCEL }

var _pending: Pending = Pending.NONE
var _pending_id: int = -1
#Overrides RESULTS_SCENE when set; the suites hand in a stub panel.
var results_scene: PackedScene = null
var _results_panel: Control = null


func _ready() -> void:
	list_panel.selected.connect(select_entry)
	detail_panel.accept_requested.connect(_on_accept)
	detail_panel.reject_requested.connect(_on_reject)
	detail_panel.cancel_requested.connect(_on_cancel_dispatch)
	detail_panel.merc_picked.connect(_on_merc_picked)
	confirm_dialog.confirmed.connect(_on_confirmed)
	confirm_dialog.cancelled.connect(_on_cancelled)
	GameState.contracts_changed.connect(_rebuild)
	GameState.roster_changed.connect(_rebuild)
	GameState.results_recorded.connect(_on_results_changed)
	GameState.results_seen.connect(_on_results_changed)
	visibility_changed.connect(func() -> void: _mark_viewed(selected_id))
	_list_minimum = custom_minimum_size
	margin_box.minimum_size_changed.connect(update_minimum_size)
	_apply_list_mode()
	if not hide_list:
		var wanted: Dictionary = GameState.take_contract_filter()
		campaign_filter = int(wanted.get("campaign", campaign_filter))
	if campaign_filter > 0:
		show_campaign(campaign_filter)
	else:
		_rebuild()


#Without the list the screen narrows to NO_LIST_WIDTH and reports the height its detail needs, so a
#popup can fit itself to it; with the list it keeps the scene minimum.
func _apply_list_mode() -> void:
	if not is_node_ready():
		return
	list_panel.visible = not hide_list
	custom_minimum_size = Vector2(NO_LIST_WIDTH, 0.0) if hide_list else _list_minimum
	update_minimum_size()


func _get_minimum_size() -> Vector2:
	if hide_list and margin_box != null:
		return margin_box.get_combined_minimum_size()
	return Vector2.ZERO


#Shows one posting whatever the filter hides, and opens its results when nobody has read them.
func select_entry(entry_id: int) -> void:
	_show(entry_id, true)


func _exit_tree() -> void:
	if NotificationCenter.open_contract_id == selected_id:
		NotificationCenter.set_open_contract(-1)


#Lists only one Guild Ads campaign's postings, every status shown and every range open, and selects
#the first of them. 0 goes back to the whole board.
func show_campaign(campaign_id: int) -> void:
	campaign_filter = maxi(0, campaign_id)
	if not is_node_ready():
		return
	list_panel.set_views(_source())
	var panel: ContractFilterPanel = list_panel.filter_panel
	var rules: Dictionary = panel.filter()
	for key: Variant in ContractList.STATUS_KEYS.values():
		rules[String(key)] = true
	rules[ContractList.UNCLAIMED_KEY] = true
	_open_ranges(rules, panel)
	panel.set_filter(rules)
	selected_id = -1
	NotificationCenter.set_open_contract(-1)
	_rebuild()


func _show(entry_id: int, may_open: bool) -> void:
	selected_id = entry_id
	NotificationCenter.set_open_contract(entry_id)
	if entry_id >= 0 and not list_panel.has_id(entry_id):
		_reveal(entry_id)
	list_panel.select(entry_id)
	detail_panel.set_view(_view_of(entry_id))
	_mark_viewed(entry_id)
	if may_open:
		open_results(entry_id)
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree != null and not tree.process_frame.is_connected(_warm_model):
		tree.process_frame.connect(_warm_model, CONNECT_ONE_SHOT)


#The frame after a selection prepares the open posting's odds model, so Accept opens the window on it.
func _warm_model() -> void:
	var view: ContractView = _view_of(selected_id)
	if view != null and view.status == GuiTypes.ContractStatus.AVAILABLE and popup.current() == null:
		DispatchPricing.warm_model(view)


#A posting shown in the detail panel counts as viewed, on the board and in the one-posting view alike.
func _mark_viewed(entry_id: int) -> void:
	if entry_id >= 0 and is_node_ready() and is_visible_in_tree():
		GameState.mark_posting_seen(entry_id)


#Turns the posting's own filter option on and opens every range back up.
func _reveal(entry_id: int) -> void:
	var view: ContractView = _view_of(entry_id)
	if view == null:
		return
	var panel: ContractFilterPanel = list_panel.filter_panel
	var rules: Dictionary = panel.filter()
	rules[ContractList.filter_key(view)] = true
	_open_ranges(rules, panel)
	panel.set_filter(rules)


#Opens every range in rules back up to the panel's own caps.
func _open_ranges(rules: Dictionary, panel: ContractFilterPanel) -> void:
	rules.merge(OPEN_RANGES, true)
	rules["reward_max"] = panel.caps["reward_max"]
	rules["max_distance"] = panel.caps["max_distance"]


#Opens the results panel over the viewer for a settled posting nobody has read yet. Without that
#scene on disk the posting is simply marked read, so the board never keeps a row nobody can open.
#The entry is claimed the moment the panel opens, so the X and Esc
#cannot leave a posting nobody can open again.
func open_results(entry_id: int) -> bool:
	if entry_id < 0 or not GameState.is_unclaimed(entry_id):
		return false
	var result: ContractResultData = GameState.result_of(entry_id)
	var scene: PackedScene = _results_scene()
	if result != null and scene != null:
		var node: Node = scene.instantiate()
		if node is Control and node.has_method("show_result"):
			_host_results(node as Control)
			if node.has_signal("finished"):
				node.connect("finished", _on_results_finished)
			node.call("show_result", result)
			_tag_results(node)
			GameState.mark_seen(entry_id)
			return true
		node.free()
	GameState.mark_seen(entry_id)
	_on_results_changed(entry_id)
	return false


#The first merc row and the notes earned box answer to the event ids the results lines point at.
static func _tag_results(panel: Node) -> void:
	var results: ContractResults = panel as ContractResults
	if results == null or not results.is_node_ready():
		return
	var rows: Node = results.rows_box
	if rows != null:
		var first: Array[Node] = rows.find_children("*", "ResultRow", false, false)
		if not first.is_empty():
			EventTargets.tag(first[0] as Control, RESULT_ROW_ID)
	var notes: Control = results.notes_box
	if notes != null:
		EventTargets.tag(notes, NOTES_ID)


#The panel is its own modal frame: top level over the whole band above the bottom bar, one rung
#above the window that hosts the viewer. Its root stops the mouse, so nothing under it is clickable.
func _host_results(panel: Control) -> void:
	close_results()
	panel.top_level = true
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_bottom = -GuiFrameStack.bottom_reserve
	GuiFrameStack.push(panel)
	_results_panel = panel


func results_panel() -> Control:
	if _results_panel != null and not is_instance_valid(_results_panel):
		_results_panel = null
	return _results_panel


#Drops the open results panel without a report; the entry was claimed when it opened.
func close_results() -> void:
	var panel: Control = results_panel()
	if panel == null:
		return
	_results_panel = null
	panel.hide()
	GuiFrameStack.remove(panel)
	panel.queue_free()


func _results_scene() -> PackedScene:
	if results_scene != null:
		return results_scene
	if ResourceLoader.exists(RESULTS_SCENE):
		return load(RESULTS_SCENE) as PackedScene
	return null


func _on_results_finished(entry_id: int) -> void:
	close_results()
	_on_results_changed(entry_id)


#Claiming a result never touches the filter. The claimed posting leaves Unclaimed Results
#and, with its own option off, leaves the list, so _rebuild() falls back to first_id().
func _on_results_changed(entry_id: int) -> void:
	_rebuild()


func selected() -> ContractView:
	return _view_of(selected_id)


func list() -> ContractList:
	return list_panel


func detail() -> ContractDetail:
	return detail_panel


func window() -> SubWindow:
	return popup


func confirm() -> ConfirmDialog:
	return confirm_dialog


func _rebuild() -> void:
	if not is_node_ready():
		return
	list_panel.set_views(_source())
	if not list_panel.has_id(selected_id):
		selected_id = _opening_id()
	_show(selected_id, false)


#The guided first posting while the new-game script asks for solo work and lists it, else the top row.
func _opening_id() -> int:
	var guided: int = GameState.guide_first_id
	if Onboarding.flag(&"solo_contracts", false) == true and guided >= 0 and list_panel.has_id(guided):
		return guided
	return list_panel.first_id()


func _view_of(entry_id: int) -> ContractView:
	for view: ContractView in _source():
		if view.entry_id == entry_id:
			return view
	return null


#The postings the board lists: one campaign's while campaign_filter is set, else every listed one. While the new-game
#script asks for solo work only postings one merc can take on foot are listed.
func _source() -> Array[ContractView]:
	var views: Array[ContractView] = GameState.contracts
	if campaign_filter > 0:
		views = GameState.campaign_contracts(campaign_filter)
	if Onboarding.flag(&"solo_contracts", false) != true:
		return views
	var solo: Array[ContractView] = []
	for view: ContractView in views:
		if GameState.is_solo(view):
			solo.append(view)
	return solo


func _on_accept(entry_id: int) -> void:
	var view: ContractView = _view_of(entry_id)
	if view == null:
		return
	var window_node: DispatchWindow = popup.open(DISPATCH_SCENE,
		func(node: Node) -> void:
			(node as DispatchWindow).contract = view
			(node as DispatchWindow).staged = true) as DispatchWindow
	if window_node == null:
		return
	window_node.dispatched.connect(_on_dispatched)
	window_node.cancelled.connect(popup.close)
	window_node.failed.connect(_on_dispatch_failed)


func _on_dispatched(run: ActiveRun) -> void:
	popup.close()
	select_entry(run.entry_id)


#The posting could not be taken: it stays on the board, the team stays free and the viewer moves on.
#Nothing is refunded because nothing was charged.
func _on_dispatch_failed(entry_id: int) -> void:
	var next_id: int = next_available(entry_id)
	if next_id < 0:
		next_id = next_available(-1)
	popup.close()
	if next_id < 0 or not list_panel.has_id(next_id):
		next_id = list_panel.first_id()
	select_entry(next_id)


#The first AVAILABLE posting listed after this one, or -1 when there is none; -1 searches the whole list.
func next_available(entry_id: int) -> int:
	var ids: Array[int] = list_panel.listed_ids()
	var at: int = ids.find(entry_id)
	for i: int in range(at + 1, ids.size()):
		if _is_available(ids[i]):
			return ids[i]
	return -1


func _is_available(entry_id: int) -> bool:
	var view: ContractView = _view_of(entry_id)
	return view != null and view.status == GuiTypes.ContractStatus.AVAILABLE


func _on_reject(entry_id: int) -> void:
	_pending = Pending.REJECT
	_pending_id = entry_id
	confirm_dialog.ask("Are you sure?", "This posting will be removed.", "Yes", "Cancel",
		ConfirmDialog.Severity.RED)


func _on_cancel_dispatch(entry_id: int) -> void:
	_pending = Pending.CANCEL
	_pending_id = entry_id
	confirm_dialog.ask("Are you sure?", "The travel money comes back and the posting reopens.",
		"Yes", "Cancel", ConfirmDialog.Severity.RED)


func _on_confirmed() -> void:
	var kind: Pending = _pending
	var entry_id: int = _pending_id
	_pending = Pending.NONE
	_pending_id = -1
	if kind == Pending.REJECT:
		GameState.reject(entry_id)
	elif kind == Pending.CANCEL:
		GameState.cancel_dispatch(entry_id)


func _on_cancelled() -> void:
	_pending = Pending.NONE
	_pending_id = -1


#The merc view belongs to another screen; it may be missing, so the popup falls back to a note.
#A merc off the roster (held, or dead once the results are out) is skipped: the merc view would fall back to another
#merc. A death on a running contract keeps the merc on the roster, so that tile stays clickable.
func _on_merc_picked(uid: int) -> void:
	if BenefitsManager.view_of(uid) == null:
		return
	if ResourceLoader.exists(MERC_SCENE):
		var scene: PackedScene = load(MERC_SCENE)
		var node: Node = popup.open(scene, func(n: Node) -> void: n.set("hide_roster", true))
		if node != null and node.has_method("show_merc"):
			node.call("show_merc", uid)
			return
	popup.open(SubWindow.placeholder(MISSING_MERC_TEXT))

