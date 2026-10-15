@tool
class_name CheckBuilder extends ToolModalDialog

#Page 4's new-check modal: one Checks.tsv row built through the CheckSheet formatters; check_built carries the cells.
#Fills under _loading stay silent, so only user edits emit changed. Edit CheckBuilder.tscn as text, never in the editor.
#New... opens a nested builder of this scene, made by load() at first use since a preload of its own scene is cyclic.

signal check_built(cells: Array[String])
signal opposed_check_built(cells: PackedStringArray)
signal changed

const BUTTON_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolBevelButton.tscn")
const DROPDOWN_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolOptionDropdown.tscn")
const SCENE_PATH: String = "res://Scenes/Tools/CheckBuilder.tscn"
const NESTED_TITLE: String = "New opposed check"
const MODE_LABELS: Dictionary = {"no": "No", "same": "Same check", "different": "Different check"}
const PICK_NONE: StringName = &""
const PICK_NONE_LABEL: String = "(pick a check)"
const NEW_TEXT: String = "New..."
const UNSAVORY_TEXT: String = "%d%%"
const FALLBACK_ATTRIBUTES: Array[String] = ["Cognition", "Dexterity", "Vigor", "Wile"]
const CAPTION_WIDTH: float = 150.0
const ROW_HEIGHT: float = 30.0
const ROW_GAP: int = 10
const ITEM_GAP: int = 8
const COLUMN_GAP: int = 24
const LEFT_WIDTH: float = 560.0
const ITEMS_HEIGHT: float = 480.0
const ATTRIBUTE_SIZE: Vector2 = Vector2(120.0, 20.0)
const GRID_H_GAP: int = 12
const GRID_V_GAP: int = 4
const CELL_GAP: int = 4
const TRADITION_LABEL_WIDTH: float = 90.0
const TRADITION_VALUE_WIDTH: float = 36.0
const SLIDER_SIZE: Vector2 = Vector2(120.0, 21.0)
const MULTIPLIER_SIZE: Vector2 = Vector2(240.0, 21.0)
const MODE_WIDTH: float = 140.0
const PICK_WIDTH: float = 160.0
const NEW_SIZE: Vector2 = Vector2(64.0, 30.0)
const UNSAVORY_SIZE: Vector2 = Vector2(240.0, 21.0)
const LIST_HEIGHT: float = 130.0

var items: ScrollContainer = null
var status_label: Label = null
var name_edit: LineEdit = null
var multiplier_slider: ToolPixelSlider = null
var duration: ToolDuration = null
var opposed_dropdown: ToolOptionDropdown = null
var opposed_picker: ToolOptionDropdown = null
var new_button: BevelButton = null
var unsavory_slider: ToolPixelSlider = null
var consequences: ConsequenceSteppers = null
var circumstance_list: PercentPickList = null
var knowledge_list: PercentPickList = null
var tool_list: PercentPickList = null

var _attributes: Array[String] = []
var _traditions: Array[String] = []
var _taken: Array[String] = []
var _editing: String = ""
var _step_rule: bool = false
var _loading: bool = false
var _attribute_box: HBoxContainer = null
var _attribute_rows: Array[ToolFilterCheckRow] = []
var _tradition_grid: GridContainer = null
var _tradition_sigils: Array[ToolTraditionSigil] = []
var _tradition_sliders: Array[ToolPixelSlider] = []
var _tradition_value_labels: Array[Label] = []
var _multiplier_value: Label = null
var _unsavory_label: Label = null
var _check_names: Array[String] = []
var _rival: String = ""
var _nested: bool = false
var _nested_builder: CheckBuilder = null
var _circumstance_rows: Array[Dictionary] = []
var _knowledge_rows: Array[Dictionary] = []
var _tool_rows: Array[Dictionary] = []


func _ready() -> void:
	super()
	_ensure_form()
	rows.add_child(items)
	rows.add_child(status_label)
	rows.move_child(button_row, rows.get_child_count() - 1)


#Empty names fall back to FALLBACK_ATTRIBUTES; the rebuilt rows start off.
func set_attributes(names: Array[String]) -> void:
	_ensure_form()
	_attributes.assign(names if not names.is_empty() else FALLBACK_ATTRIBUTES)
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


func set_traditions(names: Array[String]) -> void:
	_ensure_form()
	_traditions.assign(names)
	_rebuild_traditions()


#On when CompletionPage opens the builder from a timeline step: the name may not break the step name rule (D140).
func set_extra_name_rule(on: bool) -> void:
	_step_rule = on


#The Checks.tsv names a new check may not take; compared case-insensitively.
func set_taken_names(names: Array[String]) -> void:
	_taken.clear()
	for taken_name: String in names:
		_taken.append(taken_name.strip_edges().to_lower())


#The checks Different check offers; a loaded or built pick that is not among them is offered as well.
func set_check_names(names: Array[String]) -> void:
	_ensure_form()
	_check_names.clear()
	for check_name: String in names:
		var trimmed: String = check_name.strip_edges()
		if trimmed != "" and not _check_names.has(trimmed):
			_check_names.append(trimmed)
	_refresh_picker()


#A nested builder has no New..., so opposed checks go one level deep.
func set_nested(on: bool) -> void:
	_ensure_form()
	_nested = on
	_refresh_opposed()


func reset() -> void:
	_ensure_form()
	var was_loading: bool = _loading
	_loading = true
	_editing = ""
	name_edit.text = ""
	for row: ToolFilterCheckRow in _attribute_rows:
		_set_check_silent(row, false)
	for slider: ToolPixelSlider in _tradition_sliders:
		slider.set_value_silent(0.0)
	multiplier_slider.set_value_silent(1.0)
	duration.set_minutes(CheckSheet.TIME_DEFAULT)
	_set_opposed(CheckSheet.MODE_NO, "")
	unsavory_slider.set_value_silent(0.0)
	consequences.clear()
	circumstance_list.clear()
	knowledge_list.clear()
	tool_list.clear()
	_show_groups()
	_set_status("")
	_refresh_labels()
	_loading = was_loading


#Prefills through the CheckSheet parsers; cells[0] is the name being edited, which the uniqueness rule skips.
func load_cells(cells: Array[String]) -> void:
	reset()
	var was_loading: bool = _loading
	_loading = true
	var row: Array[String] = []
	row.assign(cells)
	while row.size() < CheckSheet.WIDTH:
		row.append("")
	_editing = row[CheckSheet.NAME].strip_edges()
	name_edit.text = _editing
	var on_names: Array[String] = CheckSheet.parse_names(row[CheckSheet.ATTRIBUTES])
	for i: int in range(_attribute_rows.size()):
		_set_check_silent(_attribute_rows[i], on_names.has(_attributes[i]))
	circumstance_list.set_picked(CheckSheet.parse_percents(row[CheckSheet.CIRCUMSTANCES]))
	knowledge_list.set_picked(CheckSheet.parse_percents(row[CheckSheet.KNOWLEDGES]))
	tool_list.set_picked(CheckSheet.parse_percents(row[CheckSheet.TOOLS]))
	#After the picks, so a loaded circumstance of an off attribute is switched off as well (D57).
	_show_groups()
	for entry: Dictionary in CheckSheet.parse_signed(row[CheckSheet.TRADITIONS]):
		var t: int = _traditions.find(String(entry.get("name", "")))
		if t >= 0:
			_tradition_sliders[t].set_value_silent(float(int(entry.get("value", 0))))
	multiplier_slider.set_value_silent(CheckSheet.parse_multiplier(row[CheckSheet.MULTIPLIER]))
	duration.set_minutes(CheckSheet.parse_time(row[CheckSheet.TIME]))
	var rival: String = row[CheckSheet.OPPOSED_CHECK].strip_edges()
	if not CheckSheet.parse_opposed(row[CheckSheet.OPPOSED]):
		_set_opposed(CheckSheet.MODE_NO, "")
	elif rival == "":
		_set_opposed(CheckSheet.MODE_SAME, "")
	else:
		_set_opposed(CheckSheet.MODE_DIFFERENT, rival)
	unsavory_slider.set_value_silent(float(CheckSheet.parse_unsavory(row[CheckSheet.UNSAVORY])))
	consequences.set_values(CheckSheet.parse_consequence(row[CheckSheet.CONSEQUENCE]))
	consequences.set_scopes(CheckSheet.parse_consequence_scopes(row[CheckSheet.CONSEQUENCE]))
	_refresh_labels()
	_loading = was_loading


#The first failing rule in the D64 order, or "" when the form can be added.
func check_error() -> String:
	var check_name: String = name_edit.text.strip_edges()
	if check_name == "":
		return "Check Name is empty"
	if not CheckSheet.is_ascii(check_name) or check_name.contains("\t"):
		return "Check Name must be ASCII"
	var lowered: String = check_name.to_lower()
	if lowered != _editing.to_lower() and _taken.has(lowered):
		return "Check %s already exists in Checks.tsv" % check_name
	if _step_rule and TimelineGrammar.name_reason(check_name) != "":
		return "Check Name %s cannot be a step: %s" % [check_name, TimelineGrammar.name_reason(check_name)]
	if _on_attributes().is_empty():
		return "Pick at least one Attribute"
	if opposed_mode() == CheckSheet.MODE_DIFFERENT and _rival == "":
		return "Pick the opposed check"
	return ""


func built_cells() -> Array[String]:
	var out: Array[String] = CheckSheet.blank_row()
	out[CheckSheet.NAME] = name_edit.text.strip_edges()
	out[CheckSheet.ATTRIBUTES] = CheckSheet.format_names(_on_attributes())
	out[CheckSheet.CIRCUMSTANCES] = CheckSheet.format_percents(circumstance_list.picked())
	out[CheckSheet.KNOWLEDGES] = CheckSheet.format_percents(knowledge_list.picked())
	out[CheckSheet.TOOLS] = CheckSheet.format_percents(tool_list.picked())
	var amounts: Array[int] = tradition_values()
	var signed: Array[Dictionary] = []
	for i: int in range(_traditions.size()):
		signed.append({"name": _traditions[i], "value": amounts[i]})
	out[CheckSheet.TRADITIONS] = CheckSheet.format_signed(signed)
	out[CheckSheet.MULTIPLIER] = CheckSheet.format_multiplier(multiplier_slider.value)
	out[CheckSheet.TIME] = CheckSheet.format_time(duration.minutes())
	var opposed: Array[String] = CheckSheet.format_opposed_cells(opposed_mode(), _rival)
	out[CheckSheet.OPPOSED] = opposed[0]
	out[CheckSheet.OPPOSED_CHECK] = opposed[1]
	out[CheckSheet.CONSEQUENCE] = CheckSheet.format_consequence(consequences.values(), consequences.scopes())
	out[CheckSheet.UNSAVORY] = CheckSheet.format_unsavory(roundi(unsavory_slider.value))
	return out


func attribute_row(attribute_name: String) -> ToolFilterCheckRow:
	var i: int = _attributes.find(attribute_name)
	if i < 0 or i >= _attribute_rows.size():
		return null
	return _attribute_rows[i]


func tradition_slider(tradition_name: String) -> ToolPixelSlider:
	var i: int = _traditions.find(tradition_name)
	if i < 0 or i >= _tradition_sliders.size():
		return null
	return _tradition_sliders[i]


func tradition_sigil(tradition_name: String) -> ToolTraditionSigil:
	var i: int = _traditions.find(tradition_name)
	if i < 0 or i >= _tradition_sigils.size():
		return null
	return _tradition_sigils[i]


#Slider values in tradition sheet order.
func tradition_values() -> Array[int]:
	var out: Array[int] = []
	for slider: ToolPixelSlider in _tradition_sliders:
		out.append(roundi(slider.value))
	return out


#CheckSheet.MODE_NO, MODE_SAME or MODE_DIFFERENT.
func opposed_mode() -> String:
	var mode: String = String(opposed_dropdown.selected)
	return mode if MODE_LABELS.has(mode) else CheckSheet.MODE_NO


#The picked rival check under Different check, "" while none is picked.
func opposed_check() -> String:
	return _rival


func nested_builder() -> CheckBuilder:
	return _nested_builder


func press_new() -> void:
	new_button.pressed.emit()


func status_text() -> String:
	return status_label.text


func editing_name() -> String:
	return _editing


func _on_confirm() -> bool:
	var problem: String = check_error()
	_set_status(problem)
	if problem != "":
		return false
	check_built.emit(built_cells())
	return true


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
	_attributes.assign(FALLBACK_ATTRIBUTES)
	_rebuild_attributes()
	_refresh_labels()


func _build_left(left: VBoxContainer) -> void:
	var name_row: HBoxContainer = _row(left, "Check Name")
	name_edit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.max_length = CheckSheet.NAME_MAX
	name_edit.placeholder_text = "Check name"
	name_edit.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_edit.text_changed.connect(_on_name_changed)
	name_row.add_child(name_edit)
	_attribute_box = _row(left, "Attributes")
	var tradition_row: HBoxContainer = _row(left, "Traditions")
	_tradition_grid = GridContainer.new()
	_tradition_grid.name = "Traditions"
	_tradition_grid.columns = 2
	_tradition_grid.add_theme_constant_override(&"h_separation", GRID_H_GAP)
	_tradition_grid.add_theme_constant_override(&"v_separation", GRID_V_GAP)
	tradition_row.add_child(_tradition_grid)
	var multiplier_row: HBoxContainer = _row(left, "Multiplier")
	var stops: Array[float] = []
	var span: float = CheckSheet.MULTIPLIER_MAX - CheckSheet.MULTIPLIER_MIN
	for s: int in range(roundi(span / CheckSheet.MULTIPLIER_STEP) + 1):
		stops.append(CheckSheet.MULTIPLIER_MIN + CheckSheet.MULTIPLIER_STEP * s)
	multiplier_slider = _slider(CheckSheet.MULTIPLIER_MIN, CheckSheet.MULTIPLIER_MAX, CheckSheet.MULTIPLIER_STEP, stops)
	multiplier_slider.custom_minimum_size = MULTIPLIER_SIZE
	multiplier_slider.set_value_silent(1.0)
	multiplier_slider.value_changed.connect(_on_multiplier_moved)
	multiplier_row.add_child(multiplier_slider)
	_multiplier_value = _label("", &"DescriptionLabel")
	_multiplier_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	multiplier_row.add_child(_multiplier_value)
	var time_row: HBoxContainer = _row(left, "Time")
	duration = ToolDuration.new()
	duration.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	duration.changed.connect(_on_form_changed)
	time_row.add_child(duration)
	var opposed_row: HBoxContainer = _row(left, "Opposed")
	opposed_dropdown = _dropdown(opposed_row, MODE_WIDTH)
	var modes: Array[Dictionary] = []
	for mode: String in MODE_LABELS:
		modes.append({"key": StringName(mode), "label": String(MODE_LABELS[mode])})
	opposed_dropdown.set_options(modes)
	opposed_dropdown.select(StringName(CheckSheet.MODE_NO), false)
	opposed_dropdown.option_selected.connect(_on_opposed_mode_picked)
	opposed_picker = _dropdown(opposed_row, PICK_WIDTH)
	opposed_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opposed_picker.option_selected.connect(_on_opposed_check_picked)
	new_button = BUTTON_SCENE.instantiate() as BevelButton
	new_button.text = NEW_TEXT
	new_button.kind = &"blue"
	new_button.min_size = NEW_SIZE
	new_button.custom_minimum_size = NEW_SIZE
	new_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	new_button.pressed.connect(_on_new_pressed)
	opposed_row.add_child(new_button)
	var consequence_row: HBoxContainer = _row(left, "Consequence")
	consequences = ConsequenceSteppers.new()
	consequences.changed.connect(_on_form_changed)
	consequence_row.add_child(consequences)
	var unsavory_row: HBoxContainer = _row(left, "Unsavory")
	unsavory_slider = ToolPixelSlider.make()
	unsavory_slider.min_value = 0.0
	unsavory_slider.max_value = float(CheckSheet.UNSAVORY_MAX)
	unsavory_slider.step = 1.0
	unsavory_slider.curve = UnsavoryCurve.new()
	unsavory_slider.custom_minimum_size = UNSAVORY_SIZE
	unsavory_slider.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	unsavory_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	unsavory_slider.set_value_silent(0.0)
	unsavory_slider.value_changed.connect(_on_unsavory_moved)
	unsavory_row.add_child(unsavory_slider)
	_unsavory_label = _label("", &"DescriptionLabel")
	_unsavory_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	unsavory_row.add_child(_unsavory_label)
	_refresh_picker()
	_refresh_opposed()


func _build_right(right: VBoxContainer) -> void:
	circumstance_list = _pick_list(right, "Circumstances")
	knowledge_list = _pick_list(right, "Knowledges")
	tool_list = _pick_list(right, "Tools")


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


func _pick_list(parent: VBoxContainer, caption: String) -> PercentPickList:
	parent.add_child(_label(caption, &"CaptionLabel"))
	var made: PercentPickList = PercentPickList.new()
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.set_list_height(LIST_HEIGHT)
	made.changed.connect(_on_form_changed)
	parent.add_child(made)
	return made


func _slider(low: float, high: float, stride: float, marks: Array[float]) -> ToolPixelSlider:
	var slider: ToolPixelSlider = ToolPixelSlider.make()
	slider.step = stride
	slider.min_value = low
	slider.max_value = high
	slider.markers = marks
	slider.size_flags_horizontal = Control.SIZE_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return slider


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


#Fills the two grid columns top to bottom: the first half of the sheet order on the left, the rest on the right.
func _rebuild_traditions() -> void:
	for child: Node in _tradition_grid.get_children():
		_tradition_grid.remove_child(child)
		child.queue_free()
	_tradition_sigils.clear()
	_tradition_sliders.clear()
	_tradition_value_labels.clear()
	var cells: Array[HBoxContainer] = []
	for i: int in range(_traditions.size()):
		cells.append(_tradition_cell(i))
	var half: int = ceili(cells.size() / 2.0)
	for r: int in range(half):
		_tradition_grid.add_child(cells[r])
		if r + half < cells.size():
			_tradition_grid.add_child(cells[r + half])
	_refresh_labels()


func _tradition_cell(i: int) -> HBoxContainer:
	var cell: HBoxContainer = HBoxContainer.new()
	cell.add_theme_constant_override(&"separation", CELL_GAP)
	var sigil: ToolTraditionSigil = ToolTraditionSigil.make(_traditions[i])
	sigil.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(sigil)
	var caption: Label = _label(_traditions[i], &"DescriptionLabel")
	caption.custom_minimum_size = Vector2(TRADITION_LABEL_WIDTH, 0)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(caption)
	var marks: Array[float] = []
	for v: int in range(CheckSheet.TRADITION_MIN, CheckSheet.TRADITION_MAX + 1, CheckSheet.TRADITION_STEP):
		marks.append(float(v))
	var slider: ToolPixelSlider = _slider(CheckSheet.TRADITION_MIN, CheckSheet.TRADITION_MAX, CheckSheet.TRADITION_STEP, marks)
	slider.custom_minimum_size = SLIDER_SIZE
	slider.set_value_silent(0.0)
	slider.value_changed.connect(_on_tradition_moved.bind(i))
	cell.add_child(slider)
	var shown: Label = _label("0", &"DescriptionLabel")
	shown.custom_minimum_size = Vector2(TRADITION_VALUE_WIDTH, 0)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(shown)
	_tradition_sigils.append(sigil)
	_tradition_sliders.append(slider)
	_tradition_value_labels.append(shown)
	return cell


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


func _set_opposed(mode: String, rival: String) -> void:
	opposed_dropdown.select(StringName(mode), false)
	_rival = rival.strip_edges()
	_refresh_picker()
	_refresh_opposed()


#The picker and New... show only under Different check; a nested builder never shows New....
func _refresh_opposed() -> void:
	var different: bool = opposed_mode() == CheckSheet.MODE_DIFFERENT
	opposed_picker.visible = different
	new_button.visible = different and not _nested


func _refresh_picker() -> void:
	var opts: Array[Dictionary] = [{"key": PICK_NONE, "label": PICK_NONE_LABEL}]
	for check_name: String in _check_names:
		opts.append({"key": StringName(check_name), "label": check_name})
	if _rival != "" and not _check_names.has(_rival):
		opts.append({"key": StringName(_rival), "label": _rival})
	opposed_picker.set_options(opts)
	opposed_picker.select(StringName(_rival), false)


func _set_status(message: String) -> void:
	status_label.text = message
	status_label.visible = message != ""


func _refresh_labels() -> void:
	for i: int in range(_tradition_sliders.size()):
		var amount: int = roundi(_tradition_sliders[i].value)
		_tradition_value_labels[i].text = "%+d" % amount if amount != 0 else "0"
	_multiplier_value.text = "x" + CheckSheet.format_multiplier(multiplier_slider.value)
	_unsavory_label.text = UNSAVORY_TEXT % roundi(unsavory_slider.value)


func _on_name_changed(_new_text: String) -> void:
	_on_form_changed()


func _on_form_changed() -> void:
	if not _loading:
		changed.emit()


func _on_attribute_toggled(_now_on: bool) -> void:
	if _loading:
		return
	_show_groups()
	changed.emit()


#The other entries on the moved side give way (TraditionBalance); the result is applied silently as one change.
func _on_tradition_moved(_new_value: float, i: int) -> void:
	if _loading:
		return
	var current: Array[int] = tradition_values()
	var balanced: Array[int] = TraditionBalance.rebalance(current, i, CheckSheet.SIDE_CAP, CheckSheet.TRADITION_STEP)
	for t: int in range(balanced.size()):
		if balanced[t] != current[t]:
			_tradition_sliders[t].set_value_silent(float(balanced[t]))
	_refresh_labels()
	changed.emit()


func _on_multiplier_moved(_new_value: float) -> void:
	_refresh_labels()
	_on_form_changed()


func _on_unsavory_moved(_new_value: float) -> void:
	_refresh_labels()
	_on_form_changed()


func _on_opposed_mode_picked(_key: StringName) -> void:
	_refresh_opposed()
	_on_form_changed()


func _on_opposed_check_picked(key: StringName) -> void:
	_rival = String(key)
	_on_form_changed()


#Taken names for the nested builder: this builder's taken names, every offered check, this check's name and its original.
func _on_new_pressed() -> void:
	if _nested:
		return
	_ensure_nested()
	if _nested_builder.is_open():
		return
	var taken: Array[String] = []
	taken.assign(_taken)
	taken.append_array(_check_names)
	taken.append(name_edit.text.strip_edges())
	taken.append(_editing)
	_nested_builder.set_taken_names(taken)
	_nested_builder.set_extra_name_rule(false)
	_nested_builder.set_attributes(_attributes)
	_nested_builder.set_circumstances(_circumstance_rows)
	_nested_builder.set_knowledges(_knowledge_rows)
	_nested_builder.set_tools(_tool_rows)
	_nested_builder.set_traditions(_traditions)
	_nested_builder.set_check_names(_check_names)
	_nested_builder.reset()
	_nested_builder.present()
	new_button.release_focus()


func _ensure_nested() -> void:
	if _nested_builder != null:
		return
	var scene: PackedScene = load(SCENE_PATH) as PackedScene
	_nested_builder = scene.instantiate() as CheckBuilder
	_nested_builder.title = NESTED_TITLE
	_nested_builder.set_nested(true)
	_nested_builder.check_built.connect(_on_nested_built)
	add_child(_nested_builder)


#The new check joins the offered names and becomes the pick; the owner keeps its row through opposed_check_built.
func _on_nested_built(cells: Array[String]) -> void:
	var built_name: String = cells[CheckSheet.NAME].strip_edges()
	if built_name == "":
		return
	if not _check_names.has(built_name):
		_check_names.append(built_name)
	_set_opposed(CheckSheet.MODE_DIFFERENT, built_name)
	opposed_check_built.emit(PackedStringArray(cells))
	_on_form_changed()
