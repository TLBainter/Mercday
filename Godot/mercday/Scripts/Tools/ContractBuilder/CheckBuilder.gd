@tool
class_name CheckBuilder extends BuilderModal

#Page 4's new-check modal: one Checks.tsv row built through the CheckSheet formatters; check_built carries the cells.
#Fills under _loading stay silent, so only user edits emit changed. Edit CheckBuilder.tscn as text, never in the editor.
#New... opens a nested builder of this scene, made by load() at first use since a preload of its own scene is cyclic.

signal check_built(cells: Array[String])
signal opposed_check_built(cells: PackedStringArray)

const BUTTON_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolBevelButton.tscn")
const SCENE_PATH: String = "res://Scenes/Tools/CheckBuilder.tscn"
const NESTED_TITLE: String = "New opposed check"
const MODE_LABELS: Dictionary = {"no": "No", "same": "Same check", "different": "Different check"}
const PICK_NONE: StringName = &""
const PICK_NONE_LABEL: String = "(pick a check)"
const NEW_TEXT: String = "New..."
const UNSAVORY_TEXT: String = "%d%%"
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

var name_edit: LineEdit = null
var multiplier_slider: ToolPixelSlider = null
var duration: ToolDuration = null
var opposed_dropdown: ToolOptionDropdown = null
var opposed_picker: ToolOptionDropdown = null
var new_button: BevelButton = null
var unsavory_slider: ToolPixelSlider = null
var consequences: ConsequenceSteppers = null

var _traditions: Array[String] = []
var _step_rule: bool = false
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


func set_traditions(names: Array[String]) -> void:
	_ensure_form()
	_traditions.assign(names)
	_rebuild_traditions()


#On when CompletionPage opens the builder from a timeline step: the name may not break the step name rule.
func set_extra_name_rule(on: bool) -> void:
	_step_rule = on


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
	var on_names: Array[String] = TsvReader.split_field(row[CheckSheet.ATTRIBUTES])
	for i: int in range(_attribute_rows.size()):
		_set_check_silent(_attribute_rows[i], on_names.has(_attributes[i]))
	circumstance_list.set_picked(CheckSheet.parse_entries(row[CheckSheet.CIRCUMSTANCES]))
	knowledge_list.set_picked(CheckSheet.parse_entries(row[CheckSheet.KNOWLEDGES]))
	tool_list.set_picked(CheckSheet.parse_entries(row[CheckSheet.TOOLS]))
	#After the picks, so a loaded circumstance of an off attribute is switched off as well.
	_show_groups()
	for entry: Dictionary in CheckSheet.parse_entries(row[CheckSheet.TRADITIONS], "value"):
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


#The first failing rule in the order below, or "" when the form can be added.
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


func _emit_built() -> void:
	check_built.emit(built_cells())


func _build_left(left: VBoxContainer) -> void:
	var name_row: HBoxContainer = _row(left, "Check Name")
	name_edit = _line_edit("NameEdit", "Check name", CheckSheet.NAME_MAX)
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
	multiplier_slider.value_changed.connect(_on_slider_moved)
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
	unsavory_slider.value_changed.connect(_on_slider_moved)
	unsavory_row.add_child(unsavory_slider)
	_unsavory_label = _label("", &"DescriptionLabel")
	_unsavory_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	unsavory_row.add_child(_unsavory_label)
	_refresh_picker()
	_refresh_opposed()
	_refresh_labels()


func _build_right(right: VBoxContainer) -> void:
	circumstance_list = _pick_list(right, "Circumstances", false)
	knowledge_list = _pick_list(right, "Knowledges", false)
	tool_list = _pick_list(right, "Tools", false)


func _slider(low: float, high: float, stride: float, marks: Array[float]) -> ToolPixelSlider:
	var slider: ToolPixelSlider = ToolPixelSlider.make()
	slider.step = stride
	slider.min_value = low
	slider.max_value = high
	slider.markers = marks
	slider.size_flags_horizontal = Control.SIZE_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return slider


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


func _refresh_labels() -> void:
	for i: int in range(_tradition_sliders.size()):
		var amount: int = roundi(_tradition_sliders[i].value)
		_tradition_value_labels[i].text = "%+d" % amount if amount != 0 else "0"
	_multiplier_value.text = "x" + CheckSheet.format_multiplier(multiplier_slider.value)
	_unsavory_label.text = UNSAVORY_TEXT % roundi(unsavory_slider.value)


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


func _on_slider_moved(_new_value: float) -> void:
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
