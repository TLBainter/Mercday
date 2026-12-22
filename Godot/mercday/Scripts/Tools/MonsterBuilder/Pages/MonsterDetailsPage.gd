@tool
class_name MonsterDetailsPage extends BuilderPage

#Loads an existing Monsters.tsv row or starts a new one; Name, creature Types, Level Min and Max, Description
#and Traits. A loaded row replaces the whole draft when the page stores it; over a draft that holds anything the
#author first chooses Keep or Discard.

const NEW_KEY: StringName = &""
const NEW_LABEL: String = "New monster"
const NAME_WIDTH: float = 300.0
const LEVEL_WIDTH: float = 70.0
const DESCRIPTION_HEIGHT: float = 90.0
const LIST_WIDTH: float = 420.0
const TYPE_ROW_WIDTH: float = 120.0
const DROP_SIZE: Vector2 = Vector2(90.0, 30.0)
const UNKNOWN_TEXT: String = "Not in the creature types list: %s. Review lists it until it is dropped."
const DISCARD_QUESTION: String = "Discard this monster draft and load the chosen row?"
const DISCARD_ACTIONS: Array[Array] = [["Keep", "keep"], ["Discard", "discard"]]
const STEPPER_WIDTH: float = 140.0
const PACK_CAP: int = 99
const PACK_NOTE: String = "0 leaves the cell blank: Pack Min reads 1, Pack Max reads Pack Min."

var load_dropdown: ToolOptionDropdown = null
var name_edit: LineEdit = null
var type_rows: Dictionary = {}
var min_edit: LineEdit = null
var max_edit: LineEdit = null
var description_edit: TextEdit = null
var trait_list: MonsterCheckPick = null
var art_edit: LineEdit = null
var habitat_list: MonsterPickList = null
var pack_min_stepper: ToolQuantityStepper = null
var pack_max_stepper: ToolQuantityStepper = null
var unknown_label: Label = null
var drop_button: ToolBevelButton = null
var discard_dialog: AcceptDialog = null

var _loading: bool = false
var _pending_row: Dictionary = {}
var _pending_new: bool = false
#Draft types that match no check row; kept in the row so the validator reports them.
var _unknown_types: Array[String] = []
var _draft: MonsterDraft = null
var _shown_key: StringName = NEW_KEY
var _asked_key: StringName = NEW_KEY


func _init() -> void:
	page_title = "Details"
	summary = "Name, creature types and level range. Load an existing row to edit it; a new name writes a new row."


func _build() -> void:
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 24)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)
	var left: VBoxContainer = VBoxContainer.new()
	left.add_theme_constant_override(&"separation", ROW_GAP)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	var load_row: HBoxContainer = _row(left, "Load existing")
	load_dropdown = _dropdown(load_row, NAME_WIDTH)
	load_dropdown.option_selected.connect(_on_load_selected)
	var name_row: HBoxContainer = _row(left, "Name")
	name_edit = _edit(name_row, NAME_WIDTH, "Monster name")
	name_edit.text_changed.connect(_on_name_changed)
	var level_row: HBoxContainer = _row(left, "Level Min / Max")
	min_edit = _edit(level_row, LEVEL_WIDTH, "any")
	min_edit.text_changed.connect(_on_level_changed.bind(true))
	max_edit = _edit(level_row, LEVEL_WIDTH, "any")
	max_edit.text_changed.connect(_on_level_changed.bind(false))
	var type_row: HBoxContainer = _row(left, "Types")
	var flow: HFlowContainer = HFlowContainer.new()
	flow.name = "TypeFlow"
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override(&"h_separation", ITEM_GAP)
	flow.add_theme_constant_override(&"v_separation", 6)
	type_row.add_child(flow)
	for type_name: String in MonsterBuilderData.creature_types():
		var check: ToolFilterCheckRow = ToolFilterCheckRow.make_row(type_name, false)
		check.custom_minimum_size.x = TYPE_ROW_WIDTH
		check.toggled.connect(_on_type_toggled)
		flow.add_child(check)
		type_rows[type_name] = check
	var unknown_row: HBoxContainer = _row(left, "")
	unknown_label = _label("", &"StrongLabel")
	unknown_label.name = "UnknownTypes"
	unknown_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	unknown_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unknown_row.add_child(unknown_label)
	drop_button = ToolBevelButton.make_tool("Drop", &"stop", DROP_SIZE)
	drop_button.name = "DropUnknownButton"
	drop_button.pressed.connect(drop_unknown_types)
	unknown_row.add_child(drop_button)
	var description_row: HBoxContainer = _row(left, "Description")
	description_edit = TextEdit.new()
	description_edit.custom_minimum_size = Vector2(0.0, DESCRIPTION_HEIGHT)
	description_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	description_edit.placeholder_text = "One line shown in the bestiary"
	description_edit.text_changed.connect(_on_description_changed)
	description_row.add_child(description_edit)
	var art_row: HBoxContainer = _row(left, "Art")
	art_edit = _edit(art_row, NAME_WIDTH, "Sprite id")
	art_edit.text_changed.connect(_on_art_changed)
	var pack_row: HBoxContainer = _row(left, "Pack Min / Max")
	pack_min_stepper = _pack_stepper(pack_row)
	pack_max_stepper = _pack_stepper(pack_row)
	var note_row: HBoxContainer = _row(left, "")
	var pack_note: Label = _label(PACK_NOTE, &"DescriptionLabel")
	pack_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pack_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_row.add_child(pack_note)
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size.x = LIST_WIDTH
	columns.add_child(right)
	trait_list = MonsterCheckPick.make("Traits", LIST_WIDTH, false, true)
	trait_list.set_groups(MonsterBuilderData.trait_groups())
	trait_list.edited.connect(notify_changed)
	right.add_child(trait_list)
	habitat_list = MonsterPickList.make("Habitat", "No habitat: any terrain.", LIST_WIDTH)
	habitat_list.set_options(MonsterBuilderData.habitat_options())
	habitat_list.edited.connect(notify_changed)
	right.add_child(habitat_list)
	discard_dialog = AcceptDialog.new()
	discard_dialog.name = "DiscardDialog"
	discard_dialog.title = "Replace draft"
	discard_dialog.dialog_text = DISCARD_QUESTION
	discard_dialog.get_ok_button().hide()
	for pair: Array in DISCARD_ACTIONS:
		discard_dialog.add_button(String(pair[0]), true, String(pair[1]))
	discard_dialog.custom_action.connect(choose_load)
	discard_dialog.canceled.connect(choose_load.bind("keep"))
	add_child(discard_dialog)
	_refresh_load_options("")
	_refresh_unknown()


func is_complete() -> bool:
	if not _pending_row.is_empty():
		return true
	var low: int = _level_value(min_edit.text)
	var high: int = _level_value(max_edit.text)
	var has_type: bool = type_rows.values().any(func(check: ToolFilterCheckRow) -> bool: return check.on)
	return name_edit.text.strip_edges() != "" and has_type and (low < 0 or high < 0 or low <= high)


func load_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	_loading = true
	_draft = draft
	_pending_row = {}
	_pending_new = false
	_unknown_types = []
	for picked: String in draft.types:
		if not type_rows.keys().any(func(type_name: String) -> bool: return type_name.to_lower() == picked.to_lower()):
			_unknown_types.append(picked)
	_refresh_unknown()
	name_edit.text = draft.monster_name
	min_edit.text = str(draft.level_min) if draft.level_min >= 0 else ""
	max_edit.text = str(draft.level_max) if draft.level_max >= 0 else ""
	for type_name: String in type_rows:
		(type_rows[type_name] as ToolFilterCheckRow).on = draft.types.any(
			func(picked: String) -> bool: return picked.to_lower() == type_name.to_lower())
	description_edit.text = draft.description
	trait_list.set_entries(draft.traits)
	art_edit.text = draft.art
	habitat_list.set_entries(draft.habitat)
	pack_min_stepper.set_value_silent(clampi(draft.pack_min, 0, PACK_CAP))
	pack_max_stepper.set_value_silent(clampi(draft.pack_max, 0, PACK_CAP))
	_refresh_load_options(draft.source_name)
	_loading = false


func store_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	if _pending_new or not _pending_row.is_empty():
		var kept_page: int = draft.page
		if _pending_new:
			draft.clear()
		else:
			draft.from_cells(_pending_row)
		draft.page = kept_page
		load_draft(draft)
		return
	draft.monster_name = name_edit.text.strip_edges()
	draft.level_min = _level_value(min_edit.text)
	draft.level_max = _level_value(max_edit.text)
	var types: Array[String] = []
	for type_name: String in type_rows:
		if (type_rows[type_name] as ToolFilterCheckRow).on:
			types.append(type_name)
	types.append_array(_unknown_types)
	draft.types = types
	draft.description = description_edit.text.strip_edges()
	draft.traits = trait_list.entries()
	draft.art = art_edit.text.strip_edges()
	draft.habitat = habitat_list.entries()
	draft.pack_min = pack_min_stepper.value
	draft.pack_max = pack_max_stepper.value


func _pack_stepper(row: HBoxContainer) -> ToolQuantityStepper:
	var stepper: ToolQuantityStepper = ToolQuantityStepper.make(0, PACK_CAP, 0)
	stepper.custom_minimum_size.x = STEPPER_WIDTH
	stepper.value_changed.connect(_on_pack_changed)
	row.add_child(stepper)
	return stepper


static func _level_value(text: String) -> int:
	var cell: String = text.strip_edges()
	return int(cell) if cell.is_valid_int() and int(cell) >= MonsterRowParser.LEVEL_MIN else -1


func _refresh_load_options(source: String) -> void:
	var opts: Array[Dictionary] = [{"key": NEW_KEY, "label": NEW_LABEL}]
	var chosen: StringName = NEW_KEY
	for monster_name: String in MonsterBuilderData.names():
		opts.append({"key": StringName(monster_name), "label": monster_name})
		if monster_name.to_lower() == source.to_lower() and source != "":
			chosen = StringName(monster_name)
	load_dropdown.options = opts
	load_dropdown.selected = chosen
	_shown_key = chosen


#True when the draft or the fields on this page hold anything a load would replace.
func has_content() -> bool:
	if name_edit.text.strip_edges() != "" or description_edit.text.strip_edges() != "":
		return true
	if type_rows.values().any(func(check: ToolFilterCheckRow) -> bool: return check.on):
		return true
	if not trait_list.entries().is_empty() or not _unknown_types.is_empty() or art_edit.text.strip_edges() != "":
		return true
	return _draft != null and _draft.cells() != MonsterDraft.new().cells()


func drop_unknown_types() -> void:
	_unknown_types = []
	_refresh_unknown()
	notify_changed()


#"discard" loads the asked row or a new monster; any other action keeps the draft and puts the dropdown back.
func choose_load(action: String) -> void:
	discard_dialog.hide()
	if action == "discard":
		_apply_load(_asked_key)
		return
	_loading = true
	load_dropdown.selected = _shown_key
	_loading = false


func _refresh_unknown() -> void:
	unknown_label.text = UNKNOWN_TEXT % ", ".join(_unknown_types)
	unknown_label.get_parent().visible = not _unknown_types.is_empty()


func _can_popup() -> bool:
	return is_inside_tree() and DisplayServer.get_name() != "headless"


func _on_load_selected(key: StringName) -> void:
	if _loading:
		return
	if not has_content() or not _can_popup():
		_apply_load(key)
		return
	_asked_key = key
	discard_dialog.popup_centered()


func _apply_load(key: StringName) -> void:
	if key == NEW_KEY:
		_shown_key = key
		_pending_new = true
		_pending_row = {}
		notify_changed()
		return
	var found: Dictionary = MonsterBuilderData.row(String(key))
	if found.is_empty():
		return
	_shown_key = key
	_pending_row = found
	_pending_new = false
	notify_changed()


#Tabs, CR and LF would break the row, and a double quote is refused like the other builders.
func _on_name_changed(new_text: String) -> void:
	if _loading:
		return
	_filter_edit(name_edit, new_text, false)
	notify_changed()


func _on_level_changed(new_text: String, is_min: bool) -> void:
	if _loading:
		return
	_filter_edit(min_edit if is_min else max_edit, new_text, true)
	notify_changed()


func _on_art_changed(new_text: String) -> void:
	if _loading:
		return
	_filter_edit(art_edit, new_text, false)
	notify_changed()


func _on_pack_changed(_new_value: int) -> void:
	if not _loading:
		notify_changed()


func _on_type_toggled(_now_on: bool) -> void:
	if not _loading:
		notify_changed()


func _on_description_changed() -> void:
	if _loading:
		return
	var kept: String = BuilderDraft.keep_chars(description_edit.text, false)
	if kept != description_edit.text:
		var line: int = description_edit.get_caret_line()
		description_edit.text = kept
		description_edit.set_caret_line(mini(line, description_edit.get_line_count() - 1))
	notify_changed()
