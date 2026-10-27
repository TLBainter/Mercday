@tool
class_name BuilderModal extends ToolModalDialog

#Shared body of CheckBuilder and MishapBuilder: the two-column form, the attribute rows gating the circumstances,
#the pick lists and the status line. Subclasses fill _build_left/_build_right and give check_error and _emit_built.

signal changed

const DROPDOWN_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolOptionDropdown.tscn")
const CAPTION_WIDTH: float = 150.0
const ROW_HEIGHT: float = 30.0
const ROW_GAP: int = 10
const ITEM_GAP: int = 8
const COLUMN_GAP: int = 24
const LEFT_WIDTH: float = 560.0
const ITEMS_HEIGHT: float = 480.0
const ATTRIBUTE_SIZE: Vector2 = Vector2(120.0, 20.0)
const LIST_HEIGHT: float = 130.0

var items: ScrollContainer = null
var status_label: Label = null
var circumstance_list: PercentPickList = null
var knowledge_list: PercentPickList = null
var tool_list: PercentPickList = null

var _attributes: Array[String] = []
var _taken: Array[String] = []
var _editing: String = ""
var _loading: bool = false
var _attribute_box: HBoxContainer = null
var _attribute_rows: Array[ToolFilterCheckRow] = []
var _circumstance_rows: Array[Dictionary] = []
var _knowledge_rows: Array[Dictionary] = []
var _tool_rows: Array[Dictionary] = []


func _ready() -> void:
	super()
	_ensure_form()
	rows.add_child(items)
	rows.add_child(status_label)
	rows.move_child(button_row, rows.get_child_count() - 1)


#Empty names fall back to ContractBuilderData.CORE_STATS_FALLBACK; the rebuilt rows start off.
func set_attributes(names: Array[String]) -> void:
	_ensure_form()
	_attributes.assign(names if not names.is_empty() else ContractBuilderData.CORE_STATS_FALLBACK)
	_rebuild_attributes()


#Rows {name, stat, rarity}: each entry reads "Attack (Dexterity)" and shows only while its stat is an on attribute.
#The stat is the entry category, so the list sorts by it; the attribute rows already gate it, so it is not hideable.
func set_circumstances(circumstances: Array[Dictionary]) -> void:
	_ensure_form()
	_circumstance_rows = circumstances.duplicate(true)
	var entries: Array[Dictionary] = []
	var seen: Dictionary = {}
	for circumstance: Dictionary in circumstances:
		var circumstance_name: String = String(circumstance.get("name", "")).strip_edges()
		var stat: String = String(circumstance.get("stat", "")).strip_edges()
		var key: String = "%s (%s)" % [circumstance_name, stat] if stat != "" else circumstance_name
		if circumstance_name == "" or seen.has(key):
			continue
		seen[key] = true
		entries.append({"key": key, "label": key, "group": stat, "category": stat,
			"rarity": String(circumstance.get("rarity", "")).strip_edges()})
	circumstance_list.set_category_caption("Stat", false)
	circumstance_list.set_entries(entries)
	_show_groups()


#Rows {name, category, rarity} from ContractBuilderData.knowledge_rows().
func set_knowledges(rows_in: Array[Dictionary]) -> void:
	_ensure_form()
	_knowledge_rows = rows_in.duplicate(true)
	knowledge_list.set_entries(_row_entries(rows_in))


#Rows {name, category, rarity} from ContractBuilderData.tool_rows().
func set_tools(rows_in: Array[Dictionary]) -> void:
	_ensure_form()
	_tool_rows = rows_in.duplicate(true)
	tool_list.set_entries(_row_entries(rows_in))


#The sheet names a new row may not take; compared case-insensitively.
func set_taken_names(names: Array[String]) -> void:
	_taken.clear()
	for taken_name: String in names:
		_taken.append(taken_name.strip_edges().to_lower())


#The first failing rule, or "" when the form can be added.
func check_error() -> String:
	return ""


func attribute_row(attribute_name: String) -> ToolFilterCheckRow:
	var i: int = _attributes.find(attribute_name)
	if i < 0 or i >= _attribute_rows.size():
		return null
	return _attribute_rows[i]


func status_text() -> String:
	return status_label.text


func editing_name() -> String:
	return _editing


func _on_confirm() -> bool:
	var problem: String = check_error()
	_set_status(problem)
	if problem != "":
		return false
	_emit_built()
	return true


func _emit_built() -> void:
	pass


#Builds the Items subtree once; _ready places it in Rows, so the setters work before the dialog enters the tree.
func _ensure_form() -> void:
	if items != null:
		return
	items = ScrollContainer.new()
	items.name = "Items"
	items.custom_minimum_size = Vector2(0, ITEMS_HEIGHT)
	items.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var columns: HBoxContainer = HBoxContainer.new()
	columns.name = "Columns"
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", COLUMN_GAP)
	items.add_child(columns)
	var left: VBoxContainer = _column("Left")
	left.custom_minimum_size = Vector2(LEFT_WIDTH, 0)
	columns.add_child(left)
	var right: VBoxContainer = _column("Right")
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	status_label = _label("", &"DescriptionLabel")
	status_label.name = "Status"
	status_label.add_theme_color_override(&"font_color", GuiColors.RED)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.visible = false
	_build_left(left)
	_build_right(right)
	_attributes.assign(ContractBuilderData.CORE_STATS_FALLBACK)
	_rebuild_attributes()


func _build_left(_left: VBoxContainer) -> void:
	pass


func _build_right(_right: VBoxContainer) -> void:
	pass


func _column(node_name: String) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.name = node_name
	column.add_theme_constant_override(&"separation", ROW_GAP)
	return column


func _row(parent: VBoxContainer, caption: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", ITEM_GAP)
	parent.add_child(row)
	var label: Label = _label(caption, &"CaptionLabel")
	label.custom_minimum_size = Vector2(CAPTION_WIDTH, ROW_HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(label)
	return row


func _line_edit(node_name: String, hint: String, max_length: int) -> LineEdit:
	var edit: LineEdit = LineEdit.new()
	edit.name = node_name
	edit.max_length = max_length
	edit.placeholder_text = hint
	edit.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	edit.text_changed.connect(_on_text_changed)
	return edit


#Plain lists name their entries without percents.
func _pick_list(parent: VBoxContainer, caption: String, plain: bool) -> PercentPickList:
	parent.add_child(_label(caption, &"CaptionLabel"))
	var made: PercentPickList = PercentPickList.new()
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.set_list_height(LIST_HEIGHT)
	if plain:
		made.set_plain(true)
	made.changed.connect(_on_form_changed)
	parent.add_child(made)
	return made


#The toggle is widened before the dropdown enters the tree, as CompletionPage does.
func _dropdown(row: HBoxContainer, width: float) -> ToolOptionDropdown:
	var dropdown: ToolOptionDropdown = DROPDOWN_SCENE.instantiate() as ToolOptionDropdown
	var toggle: Control = dropdown.get_node(^"Toggle") as Control
	toggle.custom_minimum_size = Vector2(width, ROW_HEIGHT)
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dropdown.custom_minimum_size = Vector2(width, 0)
	dropdown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dropdown)
	return dropdown


static func _label(caption: String, variation: StringName) -> Label:
	var label: Label = Label.new()
	label.text = caption
	label.theme_type_variation = variation
	return label


#Blank names and repeated keys are skipped.
static func _row_entries(rows_in: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	for row: Dictionary in rows_in:
		var key: String = String(row.get("name", "")).strip_edges()
		if key == "" or seen.has(key):
			continue
		seen[key] = true
		out.append({"key": key, "label": key, "group": "", "category": String(row.get("category", "")).strip_edges(),
			"rarity": String(row.get("rarity", "")).strip_edges()})
	return out


func _rebuild_attributes() -> void:
	for row: ToolFilterCheckRow in _attribute_rows:
		_attribute_box.remove_child(row)
		row.queue_free()
	_attribute_rows.clear()
	for attribute: String in _attributes:
		var row: ToolFilterCheckRow = ToolFilterCheckRow.make_row(attribute, false)
		row.custom_minimum_size = ATTRIBUTE_SIZE
		row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.toggled.connect(_on_attribute_toggled)
		_attribute_box.add_child(row)
		_attribute_rows.append(row)
	_show_groups()


func _on_attributes() -> Array[String]:
	var out: Array[String] = []
	for i: int in range(_attribute_rows.size()):
		if _attribute_rows[i].button_pressed:
			out.append(_attributes[i])
	return out


#Hides and switches off the circumstances of stats that are off; that switch-off is part of the edit, not a second one.
func _show_groups() -> void:
	var was_loading: bool = _loading
	_loading = true
	circumstance_list.set_groups_visible(_on_attributes())
	_loading = was_loading


func _set_check_silent(row: ToolFilterCheckRow, on_now: bool) -> void:
	row.set_pressed_no_signal(on_now)
	row.on = on_now


func _set_status(message: String) -> void:
	status_label.text = message
	status_label.visible = message != ""


func _on_text_changed(_new_text: String) -> void:
	_on_form_changed()


func _on_form_changed() -> void:
	if not _loading:
		changed.emit()


func _on_attribute_toggled(_now_on: bool) -> void:
	if _loading:
		return
	_show_groups()
	changed.emit()
