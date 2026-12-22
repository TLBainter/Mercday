@tool
class_name MonsterMovementPage extends BuilderPage

#Walk, Swim, Fly, Climb and Burrow flags, Size 0 to 30 with the battle footprint the Size covers in paces, and the
#hours the kind sleeps.

const STEPPER_WIDTH: float = 140.0
const FLAG_WIDTH: float = 110.0
const SLEEP_WIDTH: float = 200.0
const SLEEP_OPTIONS: Array[Dictionary] = [{"key": &"nocturnal", "label": "Nocturnal"},
	{"key": &"diurnal", "label": "Diurnal"}, {"key": &"none", "label": "No sleep"}]

const ROOTED_TEXT: String = "%s: 0 Paces"
const BAND_TEXT: String = "Size band %s"

var flag_rows: Dictionary = {}
var rooted_check: ToolFilterCheckRow = null
var size_stepper: ToolQuantityStepper = null
var paces_label: Label = null
var band_label: Label = null
var footprint: MonsterFootprintPreview = null
var sleep_dropdown: ToolOptionDropdown = null

var _loading: bool = false
#The draft's start states; store_draft adds or drops only Rooted and keeps the rest in order.
var _states: Array[String] = []


func _init() -> void:
	page_title = "Movement and Size"
	summary = "How the monster moves and how much of the battle grid it covers. A monster with no Walk, Swim, Fly or " \
		+ "Climb walks. A nocturnal kind sleeps by day, a diurnal kind by night."


func _build() -> void:
	var flag_row: HBoxContainer = _row(body, "Movement")
	for column: String in MonsterRowParser.MOVEMENT_COLUMNS:
		var check: ToolFilterCheckRow = ToolFilterCheckRow.make_row(column, false)
		check.custom_minimum_size.x = FLAG_WIDTH
		check.toggled.connect(_on_flag_toggled)
		flag_row.add_child(check)
		flag_rows[column] = check
	rooted_check = ToolFilterCheckRow.make_row(ConstStates.ROOTED, false)
	rooted_check.custom_minimum_size.x = FLAG_WIDTH
	rooted_check.toggled.connect(_on_rooted_toggled)
	flag_row.add_child(rooted_check)
	var size_row: HBoxContainer = _row(body, "Size")
	size_stepper = ToolQuantityStepper.make(MonsterRowParser.SIZE_MIN, MonsterRowParser.SIZE_MAX, MonsterDraft.DEFAULT_SIZE)
	size_stepper.custom_minimum_size.x = STEPPER_WIDTH
	size_stepper.value_changed.connect(_on_size_changed)
	size_row.add_child(size_stepper)
	paces_label = _label("", &"DescriptionLabel")
	paces_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	size_row.add_child(paces_label)
	band_label = _label("", &"DescriptionLabel")
	band_label.name = "SizeBand"
	band_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	size_row.add_child(band_label)
	var preview_row: HBoxContainer = _row(body, "Footprint")
	footprint = MonsterFootprintPreview.new()
	preview_row.add_child(footprint)
	var sleep_row: HBoxContainer = _row(body, "Sleep")
	sleep_dropdown = _dropdown(sleep_row, SLEEP_WIDTH)
	sleep_dropdown.options = SLEEP_OPTIONS
	sleep_dropdown.selected = &"none"
	sleep_dropdown.option_selected.connect(_on_sleep_selected)
	_refresh()


func is_complete() -> bool:
	return true


func load_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	_loading = true
	for column: String in flag_rows:
		(flag_rows[column] as ToolFilterCheckRow).on = bool(draft.movement.get(column, false))
	size_stepper.set_value_silent(clampi(draft.size, MonsterRowParser.SIZE_MIN, MonsterRowParser.SIZE_MAX))
	sleep_dropdown.selected = StringName(draft.sleep) if MonsterDef.SLEEP_VALUES.has(draft.sleep) else &"none"
	_states = draft.states.duplicate()
	rooted_check.on = _states.has(ConstStates.ROOTED)
	_loading = false
	_refresh()


func store_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	for column: String in flag_rows:
		draft.movement[column] = (flag_rows[column] as ToolFilterCheckRow).on
	draft.size = size_stepper.value
	draft.sleep = String(sleep_dropdown.selected)
	draft.states = states_with_rooted(_states, rooted_check.on)


#states with Rooted appended when on and absent, or removed when off; every other name keeps its place.
static func states_with_rooted(states: Array[String], on: bool) -> Array[String]:
	var out: Array[String] = states.filter(func(entry: String) -> bool:
		return ConstStates.state_from_token(entry) != ConstStates.ROOTED)
	var at: int = states.find(ConstStates.ROOTED)
	if on:
		out.insert(at if at >= 0 else out.size(), ConstStates.ROOTED)
	return out


func _refresh() -> void:
	var across: int = MonsterFootprint.paces(size_stepper.value)
	paces_label.text = "%d pace%s across, %d cells" % [across, "" if across == 1 else "s",
		BattleFootprint.offsets(across).size()]
	if rooted_check.on:
		paces_label.text = ROOTED_TEXT % ConstStates.ROOTED
	band_label.text = BAND_TEXT % MonsterPreview.size_band(size_stepper.value)
	footprint.paces = across


func _on_flag_toggled(_now_on: bool) -> void:
	if not _loading:
		notify_changed()


func _on_rooted_toggled(_now_on: bool) -> void:
	if _loading:
		return
	_refresh()
	notify_changed()


func _on_size_changed(_new_value: int) -> void:
	if _loading:
		return
	_refresh()
	notify_changed()


func _on_sleep_selected(_key: StringName) -> void:
	if not _loading:
		notify_changed()
