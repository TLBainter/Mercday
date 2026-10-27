@tool
class_name MishapBuilder extends BuilderModal

#A timeline mishap step's new-mishap modal: one Events.tsv Mishap row built through EventSheet; mishap_built carries it.
#Fills under _loading stay silent, so only user edits emit changed.

signal mishap_built(cells: Array[String])

const SCENE_PATH: String = "res://Scenes/Tools/MishapBuilder.tscn"
const RESOLUTION_CHECK: StringName = &"check"
const RESOLUTION_BATTLE: StringName = &"battle"
const BATTLE_REASON: String = "Waits on the battle builder"
const RESPITE_TEXT: String = "Fires after a wilderness respite"
const FORMULA_HINT: String = "optional modifier, e.g. team.escort - 10"
const RESOLUTION_WIDTH: float = 140.0

var _name_edit: LineEdit = null
var _resolution: ToolOptionDropdown = null
var _formula_edit: LineEdit = null
var _respite_row: ToolFilterCheckRow = null


func reset() -> void:
	_ensure_form()
	var was_loading: bool = _loading
	_loading = true
	_editing = ""
	_name_edit.text = ""
	_resolution.select(RESOLUTION_CHECK, false)
	for row: ToolFilterCheckRow in _attribute_rows:
		_set_check_silent(row, false)
	_formula_edit.text = ""
	_set_check_silent(_respite_row, false)
	circumstance_list.clear()
	knowledge_list.clear()
	tool_list.clear()
	_show_groups()
	_set_status("")
	_loading = was_loading


#Prefills through the EventSheet parsers; a row of another width only resets. cells[0] is the name being edited.
func load_cells(cells: Array[String]) -> void:
	reset()
	if cells.size() != EventSheet.WIDTH:
		return
	var was_loading: bool = _loading
	_loading = true
	_editing = cells[EventSheet.NAME].strip_edges()
	_name_edit.text = _editing
	var on_names: Array[String] = TsvReader.split_field(cells[EventSheet.STATS])
	for i: int in range(_attribute_rows.size()):
		_set_check_silent(_attribute_rows[i], on_names.has(_attributes[i]))
	circumstance_list.set_picked(_plain_picks(cells[EventSheet.CIRCUMSTANCES]))
	knowledge_list.set_picked(_plain_picks(cells[EventSheet.KNOWLEDGES]))
	tool_list.set_picked(_plain_picks(cells[EventSheet.TOOLS]))
	#After the picks, so a loaded circumstance of an off attribute is switched off as well.
	_show_groups()
	_formula_edit.text = cells[EventSheet.FORMULA].strip_edges()
	var trigger: String = cells[EventSheet.TRIGGER].strip_edges().to_lower()
	_set_check_silent(_respite_row, trigger == EventSheet.TRIGGER_RESPITE)
	_loading = was_loading


#The first failing rule, or "" when the form can be added.
func check_error() -> String:
	var mishap_name: String = _name_edit.text.strip_edges()
	var reason: String = EventSheet.name_reason(mishap_name)
	if reason != "":
		return reason
	var lowered: String = mishap_name.to_lower()
	if lowered != _editing.to_lower() and _taken.has(lowered):
		return "Mishap %s already exists in Events.tsv" % mishap_name
	var step_reason: String = TimelineGrammar.name_reason(mishap_name)
	if step_reason != "":
		return "Mishap Name %s cannot be a step: %s" % [mishap_name, step_reason]
	if _on_attributes().is_empty():
		return "Pick at least one Attribute"
	return EventSheet.formula_reason(_formula_edit.text)


func built_cells() -> Array[String]:
	return EventSheet.mishap_row(_name_edit.text, _respite_row.button_pressed, _on_attributes(),
		_picked_names(circumstance_list), _picked_names(knowledge_list), _picked_names(tool_list), _formula_edit.text)


func name_edit() -> LineEdit:
	return _name_edit


func resolution_dropdown() -> ToolOptionDropdown:
	return _resolution


func formula_edit() -> LineEdit:
	return _formula_edit


func respite_row() -> ToolFilterCheckRow:
	return _respite_row


func _emit_built() -> void:
	mishap_built.emit(built_cells())


func _build_left(left: VBoxContainer) -> void:
	var name_row: HBoxContainer = _row(left, "Mishap Name")
	_name_edit = _line_edit("NameEdit", "Mishap name", EventSheet.NAME_MAX)
	name_row.add_child(_name_edit)
	var resolution_row: HBoxContainer = _row(left, "Resolution")
	_resolution = _dropdown(resolution_row, RESOLUTION_WIDTH)
	var choices: Array[Dictionary] = [{"key": RESOLUTION_CHECK, "label": "Check"},
		{"key": RESOLUTION_BATTLE, "label": "Battle", "enabled": false, "reason": BATTLE_REASON}]
	_resolution.set_options(choices)
	_resolution.select(RESOLUTION_CHECK, false)
	_resolution.option_selected.connect(_on_resolution_picked)
	_attribute_box = _row(left, "Attributes")
	var formula_row: HBoxContainer = _row(left, "Formula")
	_formula_edit = _line_edit("FormulaEdit", FORMULA_HINT, 0)
	formula_row.add_child(_formula_edit)
	var trigger_row: HBoxContainer = _row(left, "Trigger")
	_respite_row = ToolFilterCheckRow.make_row(RESPITE_TEXT, false)
	_respite_row.name = "Respite"
	_respite_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_respite_row.toggled.connect(_on_respite_toggled)
	trigger_row.add_child(_respite_row)
	circumstance_list = _pick_list(left, "Circumstances", true)


#Plain lists: an Events.tsv row names knowledges and tools without percents. Circumstances sit left, under their attributes.
func _build_right(right: VBoxContainer) -> void:
	knowledge_list = _pick_list(right, "Knowledges", true)
	tool_list = _pick_list(right, "Tools", true)


static func _plain_picks(cell: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: String in TsvReader.split_field(cell):
		out.append({"name": entry, "percent": 0})
	return out


static func _picked_names(list: PercentPickList) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in list.picked():
		out.append(String(entry.get("name", "")))
	return out


func _on_resolution_picked(_key: StringName) -> void:
	_on_form_changed()


func _on_respite_toggled(_now_on: bool) -> void:
	_on_form_changed()
