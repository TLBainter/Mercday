class_name DispatchRoster extends ListPanel

#The Dispatch Window left column: every merc who can still be sent, ordered by the picked key.
#A merc already on the team stays listed, dimmed and tagged; clicking that row frees the slot.
#Mercs still resting after a contract close the list, dimmed and tagged, and cannot be picked.

signal picked(uid: int)
signal remove_requested(uid: int)

enum Sort {BEST, NAME, LEVEL, TRADITION}

const SORT_OPTIONS: Array[String] = ["Best", "Name A-Z", "Level", "Tradition A-Z"]
const ROW_SCENE: PackedScene = preload("res://Scenes/GUI/Contracts/DispatchRosterItem.tscn")
#The count draws one size above the row name.
const COUNT_FONT_SIZE: int = 12
const ODDS_NOTE: String = "%d%% odds as %s"

@onready var sort_button: SortButton = $Pad/Rows/Tools/Sort
@onready var dir_toggle: SortDirToggle = $Pad/Rows/Tools/Dir
@onready var hire: HireButton = $Pad/Rows/Hire

var candidates: Array[MercView] = []
var resting: Array[MercView] = []
var taken: Array[int] = []
#Returns {"chance", "role"}: the team chance with the merc where a click seats them; the Best sort and the stars read it.
var scorer: Callable = Callable()


func _ready() -> void:
	super()
	head.count_label.add_theme_font_size_override("font_size", COUNT_FONT_SIZE)
	sort_button.options = SORT_OPTIONS
	sort_button.selected = Sort.BEST
	dir_toggle.descending = true
	sort_button.sort_changed.connect(func(_i: int) -> void: rebuild())
	dir_toggle.direction_changed.connect(func(_d: bool) -> void: rebuild())
	rebuild()


#rebuild_now false leaves the rows to the caller's next set_taken.
func configure(new_candidates: Array[MercView], new_scorer: Callable,
		new_resting: Array[MercView] = [], rebuild_now: bool = true) -> void:
	candidates = new_candidates
	resting = new_resting
	scorer = new_scorer
	if rebuild_now:
		rebuild()


func set_taken(uids: Array[int]) -> void:
	taken = uids
	rebuild()


#The Hire tile is the last module of the scrolled column and gates itself.
func hire_button() -> HireButton:
	return hire


func row_count() -> int:
	return _rows(false).size() if is_node_ready() else 0


func row_at(index: int) -> DispatchRosterItem:
	var rows: Array[DispatchRosterItem] = _rows(false) if is_node_ready() else []
	return rows[index] if index >= 0 and index < rows.size() else null


func resting_row_at(index: int) -> DispatchRosterItem:
	var rows: Array[DispatchRosterItem] = _rows(true) if is_node_ready() else []
	return rows[index] if index >= 0 and index < rows.size() else null


#The first row not already on the team; null when every listed merc is placed.
func first_free_row() -> DispatchRosterItem:
	if not is_node_ready():
		return null
	for row: DispatchRosterItem in _rows(false):
		if not row.is_assigned():
			return row
	return null


func shown_uids() -> Array[int]:
	return _uids(false)


func shown_resting_uids() -> Array[int]:
	return _uids(true)


#The listed rows of one kind in column order; the Hire tile and any other child are skipped.
func _rows(want_resting: bool) -> Array[DispatchRosterItem]:
	var out: Array[DispatchRosterItem] = []
	for child: Node in items().get_children():
		var row: DispatchRosterItem = child as DispatchRosterItem
		if row != null and row.is_resting() == want_resting:
			out.append(row)
	return out


func _uids(want_resting: bool) -> Array[int]:
	var out: Array[int] = []
	for row: DispatchRosterItem in _rows(want_resting):
		out.append(row.merc_uid())
	return out


#The Hire tile is pulled out before the wipe and seated again under the last row, so it is always
#the module at the foot of the scrolled column.
func rebuild() -> void:
	if not is_node_ready():
		return
	var held: DispatchRosterItem = _held_row()
	if held != null:
		if not held.button_up.is_connected(_rebuild_later):
			held.button_up.connect(_rebuild_later, CONNECT_ONE_SHOT)
		return
	if hire.get_parent() != null:
		hire.get_parent().remove_child(hire)
	clear_items()
	var listed: Array[MercView] = []
	listed.assign(candidates)
	var scores: Dictionary = {}
	var roles: Dictionary = {}
	for view: MercView in listed:
		var price: Dictionary = scorer.call(view) if scorer.is_valid() else {}
		scores[view.uid] = float(price.get("chance", 0.0))
		roles[view.uid] = str(price.get("role", ""))
	listed = _sorted(listed, scores, sort_button.selected, dir_toggle.descending)
	for view: MercView in listed:
		var row: DispatchRosterItem = ROW_SCENE.instantiate()
		items().add_child(row)
		var chance: float = float(scores.get(view.uid, 0.0))
		var role_name: String = String(roles.get(view.uid, ""))
		row.set_merc(view, MatchScore.odds_stars(chance), taken.has(view.uid),
			"" if role_name == "" else ODDS_NOTE % [roundi(chance * 100.0), role_name])
		row.picked.connect(func(uid: int) -> void: picked.emit(uid))
		row.remove_requested.connect(func(uid: int) -> void: remove_requested.emit(uid))
	var waiting: Array[MercView] = []
	waiting.assign(resting)
	waiting.sort_custom(func(a: MercView, b: MercView) -> bool: return a.name < b.name)
	for view: MercView in waiting:
		var row: DispatchRosterItem = ROW_SCENE.instantiate()
		items().add_child(row)
		row.set_merc(view, 0.0, false, "")
		row.set_resting(view.status_time_left_hours, view.status_fraction_left)
	items().add_child(hire)
	head.count_text = "%d" % listed.size()


#A row the mouse holds down; a rebuild waits for its release so the press still lands on it.
func _held_row() -> DispatchRosterItem:
	for row: DispatchRosterItem in _rows(false):
		if row.is_pressed():
			return row
	return null


func _rebuild_later() -> void:
	rebuild.call_deferred()


static func _sorted(source: Array[MercView], scores: Dictionary, mode: int,
		descending: bool) -> Array[MercView]:
	var out: Array[MercView] = []
	out.assign(source)
	out.sort_custom(func(a: MercView, b: MercView) -> bool:
		return _before(a, b, scores, mode, descending))
	return out


static func _before(a: MercView, b: MercView, scores: Dictionary, mode: int,
		descending: bool) -> bool:
	if mode == Sort.NAME or mode == Sort.TRADITION:
		var left: String = a.name if mode == Sort.NAME else a.tradition
		var right: String = b.name if mode == Sort.NAME else b.tradition
		return ListPanel.sorted_before(left, right, descending, a.name, b.name)
	var one: float = float(a.level) if mode == Sort.LEVEL else float(scores.get(a.uid, 0.0))
	var two: float = float(b.level) if mode == Sort.LEVEL else float(scores.get(b.uid, 0.0))
	return ListPanel.sorted_before(one, two, descending, a.name, b.name)
