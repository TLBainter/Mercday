@tool
class_name MonsterActionsPage extends BuilderPage

#The monster's actions: Actions.tsv set ids and action rows, plus New action, which opens the action builder and lists
#the action it saves. Below them the breath series, the form link and the weapon pool.

signal form_row_made(cells: Dictionary)

const LIST_WIDTH: float = 480.0
const NEW_SIZE: Vector2 = Vector2(140.0, 30.0)
const ROLE_WIDTH: float = 240.0
const PARTNER_WIDTH: float = 220.0
const STEPPER_WIDTH: float = 140.0
const MAKE_SIZE: Vector2 = Vector2(150.0, 30.0)
const FORM_HINT: String = "Start health %"

var action_list: MonsterPickList = null
var new_button: ToolBevelButton = null
var builder: ActionBuilder = null
#Breath column title -> MonsterPickList.
var series_lists: Dictionary = {}
var role_dropdown: ToolOptionDropdown = null
var partner_dropdown: ToolOptionDropdown = null
var start_stepper: ToolQuantityStepper = null
var harmless_check: ToolFilterCheckRow = null
var make_button: ToolBevelButton = null
var form_status: Label = null
var pool_list: MonsterPickList = null

var _loading: bool = false
var _draft: MonsterDraft = null
var _own_name: String = ""


func _init() -> void:
	page_title = "Actions"
	summary = "Pick action sets or single actions from the actions sheet, or make a new action for this monster."


func _build() -> void:
	action_list = _pick_list("Actions", "No actions. A monster with none can only move.")
	action_list.set_options(MonsterBuilderData.action_options())
	var bar: HBoxContainer = HBoxContainer.new()
	bar.custom_minimum_size.x = LIST_WIDTH
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(bar)
	new_button = ToolBevelButton.make_tool("New action", &"go", NEW_SIZE)
	new_button.name = "NewActionButton"
	new_button.pressed.connect(open_builder)
	bar.add_child(new_button)
	for column: String in MonsterRowParser.SERIES_CATEGORIES:
		var list: MonsterPickList = _pick_list(column, "No %s series." % column.to_lower())
		list.set_options(MonsterBuilderData.series_options(column))
		series_lists[column] = list
	var form_row: HBoxContainer = _row(body, "Form")
	role_dropdown = _dropdown(form_row, ROLE_WIDTH)
	role_dropdown.options = MonsterBuilderData.FORM_ROLES
	role_dropdown.selected = &""
	role_dropdown.option_selected.connect(_on_form_edited)
	partner_dropdown = _dropdown(form_row, PARTNER_WIDTH)
	partner_dropdown.option_selected.connect(_on_form_edited)
	start_stepper = ToolQuantityStepper.make(0, 100, 0)
	start_stepper.custom_minimum_size.x = STEPPER_WIDTH
	start_stepper.tooltip_text = FORM_HINT
	start_stepper.value_changed.connect(_on_form_edited)
	form_row.add_child(start_stepper)
	harmless_check = ToolFilterCheckRow.make_row("Harmless form", false)
	harmless_check.toggled.connect(_on_form_edited)
	form_row.add_child(harmless_check)
	var make_row: HBoxContainer = _row(body, "")
	make_button = ToolBevelButton.make_tool("Make form row", &"go", MAKE_SIZE)
	make_button.name = "MakeFormRowButton"
	make_button.pressed.connect(make_form_row)
	make_row.add_child(make_button)
	form_status = _label("", &"DescriptionLabel")
	form_status.name = "FormStatus"
	make_row.add_child(form_status)
	pool_list = _pick_list("Weapon pool", "No weapon pool.")
	pool_list.set_options(MonsterBuilderData.pool_options())
	_refresh_form()


func is_complete() -> bool:
	return true


func load_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	_loading = true
	_draft = draft
	_own_name = draft.monster_name.strip_edges()
	action_list.set_entries(draft.actions)
	(series_lists["Elemental"] as MonsterPickList).set_entries(draft.elemental)
	(series_lists["Esoteric"] as MonsterPickList).set_entries(draft.esoteric)
	pool_list.set_entries(draft.pool)
	var parts: Dictionary = MonsterBuilderData.form_parts(draft.form)
	_set_partner_options(String(parts["partner"]))
	role_dropdown.selected = StringName(String(parts["role"]))
	start_stepper.set_value_silent(int(parts["start"]))
	harmless_check.on = bool(parts["harmless"])
	form_status.text = ""
	_loading = false
	_refresh_series()
	_refresh_form()


func store_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	draft.actions = action_list.entries()
	draft.elemental = (series_lists["Elemental"] as MonsterPickList).entries()
	draft.esoteric = (series_lists["Esoteric"] as MonsterPickList).entries()
	draft.pool = pool_list.entries()
	draft.form = form_text()


#The Form cell the form row holds.
func form_text() -> String:
	return MonsterBuilderData.form_cell(String(role_dropdown.selected), String(partner_dropdown.selected),
		start_stepper.value, harmless_check.on)


#Opens a blank action builder; a saved action joins the list.
func open_builder() -> ActionBuilder:
	if builder == null:
		builder = (load(ActionBuilder.SCENE_PATH) as PackedScene).instantiate() as ActionBuilder
		builder.action_saved.connect(_on_action_saved)
		body.add_child(builder)
		builder.load_sheets()
	builder.reset()
	builder.present()
	return builder


#Writes this row and its form partner; on success form_row_made carries the partner's cells. "" when written.
func make_form_row() -> String:
	if _draft == null:
		return ""
	store_draft(_draft)
	var made: Dictionary = MonsterBuilderData.make_form_row(_draft)
	form_status.text = String(made["error"])
	if String(made["error"]) == "":
		form_row_made.emit(made["cells"])
	return String(made["error"])


func _pick_list(caption_text: String, empty_text: String) -> MonsterPickList:
	var list: MonsterPickList = MonsterPickList.make(caption_text, empty_text, LIST_WIDTH)
	list.custom_minimum_size.x = LIST_WIDTH
	list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	list.edited.connect(_on_edited)
	body.add_child(list)
	return list


#Monster names of the sheet without this row's own; a partner not on the sheet stays as a typed value.
func _set_partner_options(partner: String) -> void:
	var opts: Array[Dictionary] = []
	for monster_name: String in MonsterBuilderData.names():
		if monster_name.to_lower() != _own_name.to_lower():
			opts.append({"key": StringName(monster_name), "label": monster_name})
	if partner != "" and not opts.any(func(opt: Dictionary) -> bool: return String(opt["key"]) == partner):
		opts.append({"key": StringName(partner), "label": partner})
	partner_dropdown.options = opts
	if partner != "":
		partner_dropdown.selected = StringName(partner)
	else:
		partner_dropdown.selected = opts[0]["key"] if not opts.is_empty() else &""


func _refresh_series() -> void:
	var live: Array[String] = MonsterBuilderData.breath_columns(action_list.entries())
	for column: String in series_lists:
		(series_lists[column] as MonsterPickList).set_enabled(live.has(column))


func _refresh_form() -> void:
	var role: String = String(role_dropdown.selected)
	partner_dropdown.visible = role != ""
	start_stepper.visible = role == "alt"
	harmless_check.visible = role == "of"
	make_button.disabled = role == "" or String(partner_dropdown.selected) == ""


func _on_action_saved(action_name: String) -> void:
	ActionSheet.reset()
	action_list.set_options(MonsterBuilderData.action_options())
	action_list.add_entry(action_name)


func _on_form_edited(_value: Variant) -> void:
	if _loading:
		return
	_refresh_form()
	notify_changed()


func _on_edited() -> void:
	if _loading:
		return
	_refresh_series()
	notify_changed()
