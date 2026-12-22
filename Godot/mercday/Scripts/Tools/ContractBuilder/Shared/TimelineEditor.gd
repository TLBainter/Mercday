@tool
class_name TimelineEditor extends VBoxContainer

#The completion page under Style timeline: the step list on the left, the selected step's details on the right.
#load stays silent; every user change stores the cell and emits edited once; a refusal emits noted only.

signal edited(cell: String, note: String)
signal noted(note: String)
signal build_requested(index: int)

const INTRO_TEXT: String = ("Steps run top to bottom. A waiting step runs only on that outcome. "
	+ "If the last step fails, the contract fails.")
const GAP: int = 10
const COLUMN_GAP: int = 20
const ITEM_GAP: int = 8
const ROW_HEIGHT: float = 30.0
const LIST_WIDTH: float = 720.0
const DETAILS_WIDTH: float = 480.0
const SCROLL_MIN: float = 120.0
const CAPTION_WIDTH: float = 150.0
const ID_EDIT_WIDTH: float = 140.0
const ROLE_WIDTH: float = 260.0
const BUTTON_SIZE: Vector2 = Vector2(130.0, 30.0)
const KIND_SIZE: Vector2 = Vector2(64.0, 30.0)
const UNSAVORY_SIZE: Vector2 = Vector2(240.0, 21.0)
const PERCENT_TEXT: String = "%d%%"
const CHANCE_DEFAULT: int = 25
const FAIL_TEXT: String = "fails contract"
const ALWAYS_KEY: StringName = &"always"
const ANY_KEY: StringName = &"any"
const IF_PREFIX: String = "if:"
const INVALID_PREFIX: String = "invalid:"
const STALE_PREFIX: String = "stale:"
const ALWAYS_LABEL: String = "Always"
const ANY_LABEL: String = "Any (best suited)"
const SUCCEEDS_LABEL: String = "%s succeeds"
const FAILS_LABEL: String = "%s fails"
const INVALID_LABEL: String = "%s (invalid)"
const STALE_LABEL: String = "%s (not on page 1)"
const BLOCKED_LABEL: String = "%s (cannot be a step)"
const BLOCKED_REASON: String = "Cannot be a step: %s"
const ID_HINT: String = "(blank = auto)"
const TITLE_TEXT: String = "STEP %s"
const REMOVE_TEXT: String = "Remove step"
const UP_TEXT: String = "Move up"
const DOWN_TEXT: String = "Move down"
const START_TEXT: String = "Start over"
const BRANCH_TEXT: String = "Add branch"
const ADD_TEXT: String = "Add step"
const TIDY_TEXT: String = "Tidy order"
const TIDY_QUESTION: String = ("Reorder the steps to match the tree? "
	+ "This changes when fail steps skip later steps.")
const TIDY_DONE_TIP: String = "already in tree order"
const DELETE_QUESTION: String = "Steps wait on %s. Promote them to its place, or delete the whole branch?"
const REMOVE_QUESTION: String = "Remove step %s?"
const MOVED_TEXT: String = "Moved %s %s"
const ALREADY_TEXT: String = "Already there"
const BRANCH_MIN_TIP: String = "%d steps min"
const ORPHAN_TEXT: String = "(waits on %s: invalid)"
const RUNS_CAPTION: String = "Runs"
const CHECK_CAPTION: String = "Check"
const MISHAP_CAPTION: String = "Mishap"
const REWARD_NONE_KEY: StringName = &"none"
const REWARD_LAST_TIP: String = "the final step has no later step"
#Custom dialog buttons as [label, action], in row order: positive options on the right.
const DELETE_ACTIONS: Array[Array] = [["Cancel", "cancel"], ["Delete branch", "branch"], ["Promote children", "promote"]]
const TIDY_ACTIONS: Array[Array] = [["Cancel", "cancel"], ["Reorder", "reorder"]]
const REMOVE_ACTIONS: Array[Array] = [["Cancel", "cancel"], ["Remove", "remove"]]

var _steps: Array = []
var _cell: String = ""
var _bad: String = ""
var _fresh: bool = true
var _selected: int = 0
var _quiet: bool = false
var _made: int = 0
var _config_key: String = ""
var _event_options: Array[Dictionary] = []
var _check_names: Array[String] = []
var _mishap_names: Array[String] = []
var _pending_names: Array[String] = []
var _pending_mishap_names: Array[String] = []
#Sheet check names this draft edits, the original and the new name; their rows read EDITED_LABEL.
var _edited_names: Array[String] = []
var _roles: Array[String] = []
var _tree: StepTree = null
var _title: Label = null
var _runs_dropdown: ToolOptionDropdown = null
var _details: VBoxContainer = null
var _id_edit: LineEdit = null
var _kind_buttons: Dictionary = {}
var _name_dropdown: ToolOptionDropdown = null
var _fail_box: CheckBox = null
var _role_dropdown: ToolOptionDropdown = null
var _reward_row: HBoxContainer = null
var _reward_dropdown: ToolOptionDropdown = null
var _unsavory_row: HBoxContainer = null
var _unsavory_slider: ToolPixelSlider = null
var _unsavory_label: Label = null
var _chance_row: HBoxContainer = null
var _chance_slider: ToolPixelSlider = null
var _chance_label: Label = null
var _config_panel: EventConfigPanel = null
var _time_row: HBoxContainer = null
var _duration: ToolDuration = null
var _cons_row: HBoxContainer = null
var _steppers: ConsequenceSteppers = null
var _check_row: HBoxContainer = null
var _check_label: Label = null
var _build_button: BevelButton = null
var _tidy_button: BevelButton = null
var _delete_dialog: AcceptDialog = null
var _branch_choice: Button = null
var _tidy_dialog: AcceptDialog = null
var _remove_dialog: AcceptDialog = null
var _pending_remove: int = -1
var _remove_button: BevelButton = null
var _up_button: BevelButton = null
var _down_button: BevelButton = null
var _start_button: BevelButton = null
var _branch_button: BevelButton = null
var _add_button: BevelButton = null


func _init() -> void:
	add_theme_constant_override(&"separation", GAP)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var intro: Label = _text(INTRO_TEXT, &"DescriptionLabel")
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(intro)
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", COLUMN_GAP)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)
	_build_list(columns)
	_build_detail_head(columns)
	_build_step_rows()
	_build_slider_rows()
	_build_event_rows()
	_build_buttons()
	_build_dialogs()
	_set_fresh()


#The step tree in the left column.
func _build_list(columns: HBoxContainer) -> void:
	var left: VBoxContainer = _column(columns, LIST_WIDTH)
	_tree = StepTree.new()
	_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var step_scroll: ScrollContainer = _scroll(left, "StepScroll")
	step_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	step_scroll.add_child(_tree)
	_unique(_tree, "Steps")
	_tree.plus_pressed.connect(_on_plus)
	_tree.selected.connect(select_step)
	_tree.double_clicked.connect(_on_double_clicked)
	_tree.dropped.connect(_on_dropped)


#The right column: the step title, its Build button and the scrolling details box.
func _build_detail_head(columns: HBoxContainer) -> void:
	var right: VBoxContainer = _column(columns, DETAILS_WIDTH)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "DetailHeader"
	head.add_theme_constant_override(&"separation", ITEM_GAP)
	right.add_child(head)
	_title = _text("", &"CaptionLabel")
	_title.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_build_button = _button(head, CompletionPage.BUILD_TEXT, &"blue", _on_build_pressed, "BuildButton")
	_details = VBoxContainer.new()
	_details.name = "Details"
	_details.add_theme_constant_override(&"separation", GAP)
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll(right, "DetailScroll").add_child(_details)


#Kind, Name, Fail, Id, Runs, Role and Reward.
func _build_step_rows() -> void:
	var kind_row: HBoxContainer = _detail_row("Kind")
	var group: ButtonGroup = ButtonGroup.new()
	for kind: String in TimelineGrammar.KINDS:
		var toggle: BevelButton = ToolBevelButton.make_radio(kind.capitalize(), group, KIND_SIZE)
		toggle.toggled.connect(_on_kind_toggled.bind(kind))
		kind_row.add_child(toggle)
		_unique(toggle, "Kind" + kind.capitalize())
		_kind_buttons[kind] = toggle
	_name_dropdown = _dropdown(_detail_row("Name"), ROLE_WIDTH, "NameDropdown")
	_name_dropdown.option_selected.connect(_on_name_picked)
	_fail_box = CheckBox.new()
	_fail_box.text = FAIL_TEXT
	_fail_box.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	_fail_box.toggled.connect(_on_fail_toggled)
	_detail_row("Fail").add_child(_fail_box)
	_unique(_fail_box, "FailBox")
	var id_row: HBoxContainer = _detail_row("Id")
	_id_edit = LineEdit.new()
	_id_edit.max_length = TimelineGrammar.ID_MAX
	_id_edit.custom_minimum_size = Vector2(ID_EDIT_WIDTH, ROW_HEIGHT)
	_id_edit.text_submitted.connect(_on_id_submitted)
	_id_edit.focus_exited.connect(_on_id_focus_exited)
	id_row.add_child(_id_edit)
	_unique(_id_edit, "IdEdit")
	var hint: Label = _text(ID_HINT, &"DescriptionLabel")
	hint.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	id_row.add_child(hint)
	_runs_dropdown = _dropdown(_detail_row(RUNS_CAPTION), ROLE_WIDTH, "RunsDropdown")
	_runs_dropdown.option_selected.connect(_on_runs_picked)
	_role_dropdown = _dropdown(_detail_row("Role"), ROLE_WIDTH, "RoleDropdown")
	_role_dropdown.option_selected.connect(_on_role_picked)
	_reward_row = _detail_row("Reward")
	_reward_dropdown = _dropdown(_reward_row, ROLE_WIDTH, "RewardDropdown")
	_reward_dropdown.option_selected.connect(_on_reward_picked)


#Unsavory and Chance, each a slider with its percent label.
func _build_slider_rows() -> void:
	_unsavory_row = _detail_row("Unsavory")
	_unsavory_slider = ToolPixelSlider.make(0.0, float(CheckSheet.UNSAVORY_MAX), 1.0, UNSAVORY_SIZE, Control.SIZE_SHRINK_BEGIN)
	_unsavory_slider.curve = UnsavoryCurve.new()
	_unsavory_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_unsavory_slider.set_value_silent(0.0)
	_unsavory_slider.value_changed.connect(_on_unsavory_moved)
	_unsavory_row.add_child(_unsavory_slider)
	_unique(_unsavory_slider, "UnsavorySlider")
	_unsavory_label = _text(PERCENT_TEXT % 0, &"DescriptionLabel")
	_unsavory_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_unsavory_row.add_child(_unsavory_label)
	_chance_row = _detail_row("Chance")
	_unique(_chance_row, "ChanceRow")
	_chance_slider = ToolPixelSlider.make(1.0, float(TimelineGrammar.CHANCE_MAX), 1.0, UNSAVORY_SIZE, Control.SIZE_SHRINK_BEGIN)
	_chance_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chance_slider.set_value_silent(float(CHANCE_DEFAULT))
	_chance_slider.value_changed.connect(_on_chance_moved)
	_chance_row.add_child(_chance_slider)
	_unique(_chance_slider, "ChanceSlider")
	_chance_label = _text(PERCENT_TEXT % CHANCE_DEFAULT, &"DescriptionLabel")
	_chance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_chance_row.add_child(_chance_label)


#The event config panel, Time, Consequence and the check row.
func _build_event_rows() -> void:
	_config_panel = EventConfigPanel.new()
	_config_panel.visible = false
	_config_panel.changed.connect(_on_config_changed)
	_details.add_child(_config_panel)
	_unique(_config_panel, "ConfigPanel")
	_time_row = _detail_row("Time")
	_duration = ToolDuration.new()
	_duration.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_duration.changed.connect(_on_duration_changed)
	_time_row.add_child(_duration)
	_unique(_duration, "Duration")
	_cons_row = _detail_row("Consequence")
	_steppers = ConsequenceSteppers.new()
	_steppers.changed.connect(_on_steppers_changed)
	_cons_row.add_child(_steppers)
	_unique(_steppers, "Steppers")
	_check_row = _detail_row(CHECK_CAPTION)
	_check_label = _text("", &"DescriptionLabel")
	_check_label.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	_check_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_check_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_check_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_check_row.add_child(_check_label)
	_unique(_check_label, "CheckLabel")


#The step list buttons under both columns.
func _build_buttons() -> void:
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", ITEM_GAP)
	add_child(buttons)
	_remove_button = _button(buttons, REMOVE_TEXT, &"danger", _on_remove_pressed, "RemoveButton")
	_up_button = _button(buttons, UP_TEXT, &"neutral", _on_up_pressed, "UpButton")
	_down_button = _button(buttons, DOWN_TEXT, &"neutral", _on_down_pressed, "DownButton")
	_tidy_button = _button(buttons, TIDY_TEXT, &"neutral", _on_tidy_pressed, "TidyButton")
	_start_button = _button(buttons, START_TEXT, &"neutral", _on_start_pressed, "StartButton")
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	_branch_button = _button(buttons, BRANCH_TEXT, &"blue", _on_branch_pressed, "BranchButton")
	_add_button = _button(buttons, ADD_TEXT, &"blue", _on_add_pressed, "AddButton")


func _build_dialogs() -> void:
	_delete_dialog = _dialog(REMOVE_TEXT, DELETE_ACTIONS, _on_delete_choice, "DeleteDialog")
	_branch_choice = _delete_dialog.get_meta(&"branch") as Button
	_tidy_dialog = _dialog(TIDY_TEXT, TIDY_ACTIONS, _on_tidy_choice, "TidyDialog")
	_tidy_dialog.dialog_text = TIDY_QUESTION
	_remove_dialog = _dialog(REMOVE_TEXT, REMOVE_ACTIONS, _on_remove_choice, "RemoveDialog")


func _ready() -> void:
	_refresh()


#The CompletionPage event option list, the Checks.tsv names, this draft's pending timeline check names, the offered roles and
#the Events.tsv Mishap names.
func set_sources(event_options: Array[Dictionary], check_names: Array[String], pending_names: Array[String],
		roles: Array[String], mishap_names: Array[String] = []) -> void:
	_event_options = event_options.duplicate(true)
	_mishap_names = mishap_names.duplicate()
	_check_names = check_names.duplicate()
	_pending_names = pending_names.duplicate()
	_roles = roles.duplicate()
	_refresh()


#This draft's pending mishap names, offered to the mishap steps beside the Events.tsv ones; set_sources refreshes.
func set_pending_mishap_names(names: Array[String]) -> void:
	_pending_mishap_names = names.duplicate()


#Takes effect at the next set_sources, which CompletionPage calls right after.
func set_edited_names(names: Array[String]) -> void:
	_edited_names = names.duplicate()


#Silent. A blank cell shows two unnamed steps and stores nothing until the first change; a parsable cell is
#kept verbatim until the first edit; an unparsable one is kept, with no steps, until Start over.
func load(cell_value: String) -> void:
	var old_count: int = _steps.size()
	_cell = cell_value.strip_edges()
	_bad = ""
	_config_key = ""
	if _cell == "":
		_set_fresh()
	else:
		_fresh = false
		_bad = TimelineGrammar.syntax_error(_cell)
		_steps = TimelineGrammar.parse(_cell)
		for step: TimelineGrammar.Step in _steps:
			if step.kind != "check" and step.name != "" and step.time <= 0:
				step.time = CompletionPage.TIME_DEFAULT
	if _steps.size() != old_count or _selected < 0 or _selected >= _steps.size():
		_selected = 0
	_refresh()


func cell() -> String:
	return _cell


#After CompletionPage built or edited a pending check or mishap for the step at index; an edit renames every step of the
#same kind that named old_name (exact compare). One store, one edited.
func apply_built(index: int, check_name: String, old_name: String) -> void:
	if _bad != "" or index < 0 or index >= _steps.size():
		return
	var step: TimelineGrammar.Step = _steps[index]
	if not _buildable(step):
		return
	if old_name != "":
		for other: TimelineGrammar.Step in _steps:
			if other.kind == step.kind and other.name == old_name:
				other.name = check_name
	step.name = check_name
	_selected = index
	_commit("")


#The 4.5 timeline lines in order: the unreadable cell, else the rule error, then per step unknown or planned names,
#stale roles and unshown times. The fresh two steps are not checked.
func lines() -> Array[String]:
	var out: Array[String] = []
	if _bad != "":
		out.append(CompletionPage.TIMELINE_BAD_TEXT % [_cell, _bad])
		return out
	if _fresh:
		return out
	var rule: String = TimelineGrammar.error(_cell)
	if rule != "":
		out.append(CompletionPage.TIMELINE_ERROR_TEXT % rule)
	for step: TimelineGrammar.Step in _steps:
		if step.name != "" and step.kind != "check":
			if not _event_names_of(step).has(step.name):
				out.append(CompletionPage.STEP_EVENT_UNKNOWN_TEXT % [step.id, step.name])
			elif step.kind == "event" and EventConfig.PLANNED.has(step.name) and not _sheet_event(step.name):
				out.append(CompletionPage.STEP_PLANNED_TEXT % [step.id, step.name])
		elif step.name != "" and step.kind == "check" and not _known_check(step.name):
			out.append(CompletionPage.STEP_CHECK_UNKNOWN_TEXT % [step.id, step.name])
		if step.role != "" and not _roles.has(step.role):
			out.append(CompletionPage.STALE_ROLE_TEXT % [step.id, step.role])
		if step.kind != "check" and step.time > 0 and not ToolDuration.can_show(step.time):
			out.append(CompletionPage.STEP_TIME_TEXT % [step.id, step.time])
	return out


func last_id() -> String:
	return (_steps.back() as TimelineGrammar.Step).id if not _steps.is_empty() else ""


func steps() -> Array:
	return _steps


func is_fresh() -> bool:
	return _fresh


func selected_index() -> int:
	return _selected


func select_step(index: int) -> void:
	if index < 0 or index >= _steps.size() or index == _selected:
		return
	_commit_id(_id_edit.text)
	_selected = index
	_refresh()


func _set_fresh() -> void:
	_fresh = true
	_steps = [_new_step(), _new_step()]
	(_steps[0] as TimelineGrammar.Step).id = "a"
	(_steps[1] as TimelineGrammar.Step).id = "b"
	(_steps[1] as TimelineGrammar.Step).fail = true


#A new step holds a placeholder id no reference names, so renumber never maps "" to its new id.
func _new_step() -> TimelineGrammar.Step:
	var step: TimelineGrammar.Step = TimelineGrammar.Step.new()
	_made += 1
	step.id = "_%d" % _made
	step.kind = "event"
	return step


func _has_step() -> bool:
	return _bad == "" and _selected >= 0 and _selected < _steps.size()


#The editor invariants, then renumbering; a note is built after this, from the new ids.
func _settle() -> void:
	_fresh = false
	if not _steps.is_empty():
		var last: TimelineGrammar.Step = _steps.back()
		last.fail = true
		last.reward = ""
		last.if_id = ""
		last.if_outcome = ""
	TimelineGrammar.renumber(_steps)
	_selected = clampi(_selected, 0, maxi(_steps.size() - 1, 0))


func _store(note: String) -> void:
	_cell = TimelineGrammar.format(_steps)
	_refresh()
	edited.emit(_cell, note)


func _commit(note: String) -> void:
	_settle()
	_store(note)


func _refresh() -> void:
	if _tree == null:
		return
	_quiet = true
	_tree.visible = _bad == ""
	if _bad == "":
		_tree.show_tree(_views(), _steps, _selected)
	_show_details()
	_show_buttons()
	_quiet = false


func _views() -> Array[Dictionary]:
	var up: Array[int] = TimelineTree.parents(_steps)
	var out: Array[Dictionary] = []
	for i: int in range(_steps.size()):
		var step: TimelineGrammar.Step = _steps[i]
		var names: Dictionary = _name_options(step)
		out.append({"id": step.id, "kind": step.kind, "name_key": names["key"], "name_options": names["options"],
			"fail": step.fail, "role": step.role, "reward": step.reward, "time": step.time,
			"unsavory": step.unsavory, "chance": step.chance,
			"orphan_text": ORPHAN_TEXT % step.if_id if step.if_id != "" and up[i] < 0 else ""})
	return out


func _show_details() -> void:
	var shown: bool = _has_step()
	_details.visible = shown
	_title.text = TITLE_TEXT % (_steps[_selected] as TimelineGrammar.Step).id if shown else ""
	_build_button.visible = false
	if not shown:
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	var last: bool = _selected == _steps.size() - 1
	for kind: String in _kind_buttons:
		(_kind_buttons[kind] as BaseButton).set_pressed_no_signal(kind == step.kind)
	var names: Dictionary = _name_options(step)
	_set_dropdown(_name_dropdown, names["options"], names["key"], false)
	_fail_box.set_pressed_no_signal(step.fail)
	_fail_box.disabled = last
	_fail_box.tooltip_text = CompletionPage.LAST_STEP_TEXT % step.id if last else ""
	_id_edit.text = step.id
	var whens: Dictionary = _when_options(_selected)
	_set_dropdown(_runs_dropdown, whens["options"], whens["key"], last)
	var roles: Dictionary = _role_options(step)
	_set_dropdown(_role_dropdown, roles["options"], roles["key"], false)
	var event: bool = step.kind != "check"
	_reward_row.visible = not event
	var reward_key: StringName = REWARD_NONE_KEY if last or step.reward == "" else StringName(step.reward)
	var rewards: Array[Dictionary] = [{"key": REWARD_NONE_KEY, "label": "None"},
		{"key": &"next", "label": "+x dice next step"}, {"key": &"forward", "label": "+x dice going forward"}]
	_set_dropdown(_reward_dropdown, rewards, reward_key, last)
	if last:
		(_reward_dropdown.get_node(^"Toggle") as Button).tooltip_text = REWARD_LAST_TIP
	_unsavory_row.visible = not event
	if roundi(_unsavory_slider.value) != step.unsavory:
		_unsavory_slider.set_value_silent(float(step.unsavory))
	_unsavory_label.text = PERCENT_TEXT % step.unsavory
	_chance_row.visible = step.kind == "mishap"
	if step.kind == "mishap" and roundi(_chance_slider.value) != step.chance:
		_chance_slider.set_value_silent(float(step.chance))
	_chance_label.text = PERCENT_TEXT % step.chance
	var shown_event: String = step.name if event else ""
	var key: String = _key_of(shown_event, step.cfg)
	if key != _config_key:
		_config_panel.show_event(shown_event, step.cfg)
		_config_key = key
	_config_panel.visible = shown_event != "" and _config_panel.has_fields()
	_time_row.visible = event
	_cons_row.visible = event
	if _duration.minutes() != step.time:
		_duration.set_minutes(step.time)
	_steppers.set_values(CheckSheet.parse_consequence(step.cons))
	_steppers.set_scopes(CheckSheet.parse_consequence_scopes(step.cons))
	var buildable: bool = _buildable(step)
	_check_row.visible = buildable
	(_check_row.get_child(0) as Label).text = MISHAP_CAPTION if step.kind == "mishap" else CHECK_CAPTION
	_check_label.text = _check_shown(step)
	_build_button.visible = buildable
	_build_button.text = CompletionPage.BUILD_TEXT
	if step.kind == "mishap":
		if _pending_mishap_names.has(step.name):
			_build_button.text = CompletionPage.EDIT_TEXT
	elif _pending_names.has(step.name):
		_build_button.text = CompletionPage.EDIT_TEXT
	elif step.name != "" and _check_names.has(step.name):
		_build_button.text = CompletionPage.EDIT_SHEET_TEXT


func _show_buttons() -> void:
	var ok: bool = _bad == ""
	var count: int = _steps.size()
	_add_button.disabled = not ok or count >= TimelineGrammar.MAX_STEPS
	_branch_button.disabled = not ok or count >= TimelineGrammar.MAX_STEPS or _selected >= count - 1
	_remove_button.disabled = not ok or count <= TimelineGrammar.MIN_STEPS
	var up: bool = ok and _can_move(true)
	var down: bool = ok and _can_move(false)
	_up_button.disabled = not up
	_down_button.disabled = not down
	_up_button.tooltip_text = _move_tip(true) if ok and not up else ""
	_down_button.tooltip_text = _move_tip(false) if ok and not down else ""
	var tidy: bool = ok and _in_tree_order()
	_tidy_button.disabled = not ok or tidy
	_tidy_button.tooltip_text = TIDY_DONE_TIP if tidy else ""
	_start_button.visible = not ok


#A dry run of the Move up or Move down on a copy of the step list.
func _can_move(up: bool) -> bool:
	return _has_step() and TimelineTree.move_subtree(_steps.duplicate(), _selected, up)


#Why a move with a sibling to pass is refused: the last step stays last. Empty when there is no sibling that way.
func _move_tip(up: bool) -> String:
	if not _has_step():
		return ""
	var near: Array[int] = TimelineTree.siblings(_steps, _selected)
	var other: int = near.find(_selected) + (-1 if up else 1)
	return CompletionPage.LAST_STAYS_TEXT % last_id() if other >= 0 and other < near.size() else ""


static func _buildable(step: TimelineGrammar.Step) -> bool:
	return step.kind == "check" or step.kind == "mishap"


func _check_shown(step: TimelineGrammar.Step) -> String:
	var check_name: String = step.name
	if check_name == "":
		return CompletionPage.NONE_LABEL
	if step.kind == "mishap":
		if _pending_mishap_names.has(check_name):
			return CompletionPage.NEW_LABEL % check_name
		if not _mishap_names.has(check_name):
			return CompletionPage.MISSING_LABEL % check_name
		return check_name
	if _pending_names.has(check_name):
		return CompletionPage.NEW_LABEL % check_name
	if not _check_names.has(check_name):
		return CompletionPage.MISSING_LABEL % check_name
	if _edited_names.has(check_name):
		return CompletionPage.EDITED_LABEL % check_name
	return check_name


#{"options", "key"}: the kind's names that break the step name rule disabled, and a loaded unknown or offending name under its
#own prefixed key, never the plain key of a disabled option.
func _name_options(step: TimelineGrammar.Step) -> Dictionary:
	var opts: Array[Dictionary] = [{"key": CompletionPage.NONE_KEY, "label": CompletionPage.NONE_LABEL}]
	if step.kind == "check":
		for check_name: String in _check_names:
			opts.append(_named(CompletionPage.SHEET_PREFIX + check_name, check_name, check_name))
		for check_name: String in _pending_names:
			opts.append(_named(CompletionPage.NEW_PREFIX + check_name, CompletionPage.NEW_LABEL % check_name, check_name))
	elif step.kind == "mishap":
		for mishap: String in _mishap_names:
			opts.append(_named(mishap, mishap, mishap))
		for mishap: String in _pending_mishap_names:
			opts.append(_named(CompletionPage.NEW_PREFIX + mishap, CompletionPage.NEW_LABEL % mishap, mishap))
	else:
		for opt: Dictionary in _event_options:
			var key: StringName = StringName(opt.get("key", &""))
			if key != CompletionPage.NONE_KEY:
				opts.append(_named(String(key), String(opt.get("label", "")), String(key)))
	var picked: StringName = _name_key(step)
	if String(picked).begins_with(CompletionPage.UNKNOWN_PREFIX):
		var form: String = BLOCKED_LABEL if TimelineGrammar.name_reason(step.name) != "" else CompletionPage.MISSING_LABEL
		opts.append({"key": picked, "label": form % step.name})
	return {"options": opts, "key": picked}


func _named(key: String, label: String, item_name: String) -> Dictionary:
	var reason: String = TimelineGrammar.name_reason(item_name)
	if reason == "":
		return {"key": StringName(key), "label": label}
	return {"key": StringName(key), "label": label, "enabled": false, "reason": BLOCKED_REASON % reason}


func _name_key(step: TimelineGrammar.Step) -> StringName:
	if step.name == "":
		return CompletionPage.NONE_KEY
	var known: bool = _known_check(step.name) if step.kind == "check" else _event_names_of(step).has(step.name)
	if not known or TimelineGrammar.name_reason(step.name) != "":
		return StringName(CompletionPage.UNKNOWN_PREFIX + step.name)
	if step.kind == "check":
		var prefix: String = CompletionPage.NEW_PREFIX if _pending_names.has(step.name) else CompletionPage.SHEET_PREFIX
		return StringName(prefix + step.name)
	if step.kind == "mishap" and _pending_mishap_names.has(step.name):
		return StringName(CompletionPage.NEW_PREFIX + step.name)
	return StringName(step.name)


#The name a picked key stands for; the step's own name for a key that is no pick (its loaded unknown option).
func _picked_name(step: TimelineGrammar.Step, key: StringName) -> String:
	if key == CompletionPage.NONE_KEY:
		return ""
	var text: String = String(key)
	if step.kind == "mishap" and text.begins_with(CompletionPage.NEW_PREFIX):
		var pending: String = text.substr(CompletionPage.NEW_PREFIX.length())
		if _pending_mishap_names.has(pending) and TimelineGrammar.name_reason(pending) == "":
			return pending
		return step.name
	if step.kind != "check":
		if _event_names_of(step).has(text) and TimelineGrammar.name_reason(text) == "":
			return text
		return step.name
	var check_name: String = ""
	if text.begins_with(CompletionPage.NEW_PREFIX):
		check_name = text.substr(CompletionPage.NEW_PREFIX.length())
		if not _pending_names.has(check_name):
			return step.name
	elif text.begins_with(CompletionPage.SHEET_PREFIX):
		check_name = text.substr(CompletionPage.SHEET_PREFIX.length())
		if not _check_names.has(check_name):
			return step.name
	if check_name == "" or TimelineGrammar.name_reason(check_name) != "":
		return step.name
	return check_name


func _when_options(index: int) -> Dictionary:
	var step: TimelineGrammar.Step = _steps[index]
	var opts: Array[Dictionary] = [{"key": ALWAYS_KEY, "label": ALWAYS_LABEL}]
	for j: int in range(index):
		var earlier: TimelineGrammar.Step = _steps[j]
		opts.append({"key": _if_key(IF_PREFIX, earlier.id, "success"), "label": SUCCEEDS_LABEL % earlier.id})
		if not earlier.fail:
			opts.append({"key": _if_key(IF_PREFIX, earlier.id, "failure"), "label": FAILS_LABEL % earlier.id})
	var picked: StringName = ALWAYS_KEY
	if step.if_id != "":
		picked = _if_key(IF_PREFIX, step.if_id, step.if_outcome)
		if not _has_key(opts, picked):
			picked = _if_key(INVALID_PREFIX, step.if_id, step.if_outcome)
			var shown: String = (SUCCEEDS_LABEL if step.if_outcome == "success" else FAILS_LABEL) % step.if_id
			opts.append({"key": picked, "label": INVALID_LABEL % shown})
	return {"options": opts, "key": picked}


static func _if_key(prefix: String, id: String, outcome: String) -> StringName:
	return StringName("%s%s.%s" % [prefix, id, outcome])


func _role_options(step: TimelineGrammar.Step) -> Dictionary:
	var opts: Array[Dictionary] = [{"key": ANY_KEY, "label": ANY_LABEL}]
	for role: String in _roles:
		opts.append({"key": StringName(role), "label": role})
	var picked: StringName = ANY_KEY
	if step.role != "":
		picked = StringName(step.role)
		if not _roles.has(step.role):
			picked = StringName(STALE_PREFIX + step.role)
			opts.append({"key": picked, "label": STALE_LABEL % step.role})
	return {"options": opts, "key": picked}


static func _has_key(opts: Array[Dictionary], key: StringName) -> bool:
	for opt: Dictionary in opts:
		if StringName(opt.get("key", &"")) == key:
			return true
	return false


#The names a non-check step may take: the event options for an event step, the Mishap rows and this draft's pending
#mishaps for a mishap step.
func _event_names_of(step: TimelineGrammar.Step) -> Array[String]:
	if step.kind != "mishap":
		return _event_keys()
	var out: Array[String] = _mishap_names.duplicate()
	out.append_array(_pending_mishap_names)
	return out


func _event_keys() -> Array[String]:
	var out: Array[String] = []
	for opt: Dictionary in _event_options:
		var key: StringName = StringName(opt.get("key", &""))
		if key != CompletionPage.NONE_KEY:
			out.append(String(key))
	return out


#A sheet event's option shows its plain name; a planned one shows the planned label.
func _sheet_event(event_name: String) -> bool:
	for opt: Dictionary in _event_options:
		if String(opt.get("key", &"")) == event_name:
			return String(opt.get("label", "")) == event_name
	return false


func _known_check(check_name: String) -> bool:
	return _check_names.has(check_name) or _pending_names.has(check_name)


#OptionDropdown._refresh resets the toggle tooltip on every set, so the full label goes back on after each one.
func _set_dropdown(dropdown: ToolOptionDropdown, opts: Array[Dictionary], key: StringName, off: bool) -> void:
	dropdown.set_options(opts)
	dropdown.disabled = off
	dropdown.select(key, false)
	_tip(dropdown)


static func _tip(dropdown: OptionDropdown) -> void:
	var toggle: Button = dropdown.get_node_or_null(^"Toggle") as Button
	if toggle != null:
		toggle.tooltip_text = toggle.text


func _column(parent: HBoxContainer, width: float) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", GAP)
	column.custom_minimum_size = Vector2(width, 0.0)
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	return column


func _scroll(parent: VBoxContainer, title: String) -> ScrollContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = title
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0.0, SCROLL_MIN)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	parent.add_child(scroll)
	return scroll


func _detail_row(caption: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", ITEM_GAP)
	_details.add_child(row)
	var label: Label = _text(caption, &"CaptionLabel")
	label.custom_minimum_size = Vector2(CAPTION_WIDTH, ROW_HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(label)
	return row


#Built at the row widths, not through CP._dropdown, which widens to 260.
func _dropdown(parent: HBoxContainer, width: float, unique: String) -> ToolOptionDropdown:
	var dropdown: ToolOptionDropdown = ToolOptionDropdown.make_tool(Vector2(width, ROW_HEIGHT))
	parent.add_child(dropdown)
	_unique(dropdown, unique)
	return dropdown


func _button(parent: HBoxContainer, label: String, look: StringName, handler: Callable, unique: String) -> BevelButton:
	var button: BevelButton = ToolBevelButton.make_tool(label, look, BUTTON_SIZE)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(handler)
	parent.add_child(button)
	_unique(button, unique)
	return button


#The editor owns the name, so callers reach the widget as %unique.
func _unique(child: Node, unique: String) -> void:
	child.name = unique
	child.owner = self
	child.unique_name_in_owner = true


func _dialog(title: String, actions: Array[Array], handler: Callable, unique: String) -> AcceptDialog:
	var dialog: AcceptDialog = AcceptDialog.new()
	dialog.title = title
	dialog.get_ok_button().hide()
	for pair: Array in actions:
		dialog.set_meta(StringName(pair[1]), dialog.add_button(String(pair[0]), true, String(pair[1])))
	dialog.custom_action.connect(handler)
	add_child(dialog)
	_unique(dialog, unique)
	return dialog


static func _text(shown: String, variation: StringName) -> Label:
	var label: Label = Label.new()
	label.text = shown
	label.theme_type_variation = variation
	return label


#The selected step's event and config, so the config panel rebuilds only when one of them changes.
func _key_of(event_name: String, cfg: String) -> String:
	return "%d|%s|%s" % [_selected, event_name, cfg]


func _take() -> bool:
	return not _quiet and _bad == "" and _selected < _steps.size()


func _on_kind_toggled(on: bool, kind: String) -> void:
	if not on or not _take():
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	if step.kind == kind:
		_refresh()
		return
	step.kind = kind
	step.name = ""
	step.time = 0
	step.unsavory = 0
	step.chance = CHANCE_DEFAULT if kind == "mishap" else 0
	step.cons = ""
	step.cfg = ""
	step.reward = ""
	_commit("")


func _on_name_picked(key: StringName) -> void:
	if not _take():
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	var picked: String = _picked_name(step, key)
	if picked == step.name:
		_refresh()
		return
	step.name = picked
	if step.kind != "check":
		step.cfg = ""
		if picked != "" and step.time <= 0:
			step.time = CompletionPage.TIME_DEFAULT
	_commit("")


func _on_runs_picked(key: StringName) -> void:
	if not _quiet and _has_step() and _selected < _steps.size() - 1:
		_on_when_picked(key)


func _on_when_picked(key: StringName) -> void:
	if not _take():
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	var text: String = String(key)
	var wanted_id: String = ""
	var wanted_outcome: String = ""
	if text.begins_with(IF_PREFIX):
		var target: String = text.substr(IF_PREFIX.length())
		var dot: int = target.rfind(".")
		wanted_id = target.left(dot)
		wanted_outcome = target.substr(dot + 1)
	elif key != ALWAYS_KEY:
		_refresh()
		return
	if wanted_id == step.if_id and wanted_outcome == step.if_outcome:
		_refresh()
		return
	step.if_id = wanted_id
	step.if_outcome = wanted_outcome
	_commit("")


func _on_fail_toggled(now_on: bool) -> void:
	if not _take():
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	if _selected == _steps.size() - 1 or step.fail == now_on:
		_refresh()
		return
	if now_on:
		for waiter: TimelineGrammar.Step in _steps:
			if waiter.if_id == step.id and waiter.if_outcome == "failure":
				_refresh()
				noted.emit(CompletionPage.FAIL_REFUSED_TEXT % [waiter.id, step.id, step.id])
				return
	step.fail = now_on
	_commit("")


func _on_role_picked(key: StringName) -> void:
	if _quiet or not _has_step():
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	var wanted: String = step.role
	if key == ANY_KEY:
		wanted = ""
	elif _roles.has(String(key)):
		wanted = String(key)
	if wanted == step.role:
		return
	step.role = wanted
	_commit("")


func _on_reward_picked(key: StringName) -> void:
	if _quiet or not _has_step() or _selected >= _steps.size() - 1:
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	var wanted: String = String(key) if TimelineGrammar.REWARD_SCOPES.has(String(key)) else ""
	if step.kind != "check" or wanted == step.reward:
		return
	step.reward = wanted
	_commit("")


func _on_config_changed() -> void:
	if _quiet or not _has_step():
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	if step.kind == "check" or step.name == "":
		return
	var shown: String = _config_panel.config()
	step.cfg = "" if shown == EventConfig.default_cell(step.name) else shown
	_settle()
	_config_key = _key_of(step.name, step.cfg)
	_store("")


func _on_duration_changed() -> void:
	if _quiet or not _has_step():
		return
	(_steps[_selected] as TimelineGrammar.Step).time = _duration.minutes()
	_commit("")


func _on_unsavory_moved(_v: float) -> void:
	if _quiet or not _has_step():
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	step.unsavory = roundi(_unsavory_slider.value)
	_unsavory_label.text = PERCENT_TEXT % step.unsavory
	_commit("")


func _on_chance_moved(_v: float) -> void:
	if _quiet or not _has_step():
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	if step.kind != "mishap":
		return
	step.chance = roundi(_chance_slider.value)
	_chance_label.text = PERCENT_TEXT % step.chance
	_commit("")


func _on_steppers_changed() -> void:
	if _quiet or not _has_step():
		return
	(_steps[_selected] as TimelineGrammar.Step).cons = CheckSheet.format_consequence(_steppers.values(), _steppers.scopes())
	_commit("")


func _on_id_submitted(text: String) -> void:
	_commit_id(text)


func _on_id_focus_exited() -> void:
	_commit_id(_id_edit.text)


#A commit equal to the held id, or blank on an automatic id, does nothing; a refusal notes and shows the held id.
func _commit_id(text: String) -> void:
	if _quiet or not _has_step():
		return
	var step: TimelineGrammar.Step = _steps[_selected]
	var held: String = step.id
	var wanted: String = text.strip_edges()
	if wanted == held or (wanted == "" and not step.typed):
		_id_edit.text = held
		return
	var reason: String = TimelineGrammar.set_id(_steps, _selected, wanted)
	if reason != "":
		_id_edit.text = held
		noted.emit(CompletionPage.ID_REFUSED_TEXT % [wanted, reason, held])
		return
	_commit("")


#Before the last step, so the last step stays last and keeps its fail.
func _on_add_pressed() -> void:
	if _bad != "" or _steps.size() >= TimelineGrammar.MAX_STEPS:
		return
	_selected = TimelineOps.add(_steps, _new_step())
	_commit("")


#After the selected step's subtree; failure, or success when it carries fail.
func _on_branch_pressed() -> void:
	if _bad != "" or _steps.size() >= TimelineGrammar.MAX_STEPS or _selected >= _steps.size() - 1:
		return
	var parent: TimelineGrammar.Step = _steps[_selected]
	var step: TimelineGrammar.Step = _new_step()
	step.if_id = parent.id
	step.if_outcome = "success" if parent.fail else "failure"
	_selected = TimelineOps.insert_after(_steps, _selected, step)
	_commit("")


#where: "ok" and "slot_ok" add a success child, "fail" and "slot_fail" a failure child, "spine" a step after the subtree.
func _on_plus(index: int, where: String) -> void:
	if _bad != "" or index < 0 or index >= _steps.size() - 1 or _steps.size() >= TimelineGrammar.MAX_STEPS:
		return
	var parent: TimelineGrammar.Step = _steps[index]
	var step: TimelineGrammar.Step = _new_step()
	if where == "ok" or where == "slot_ok":
		step.if_id = parent.id
		step.if_outcome = "success"
	elif where == "fail" or where == "slot_fail":
		if parent.fail:
			return
		step.if_id = parent.id
		step.if_outcome = "failure"
	elif where != "spine":
		return
	var held: TimelineGrammar.Step = _steps[_selected] if _has_step() else null
	var old_id: String = held.id if held != null else ""
	TimelineOps.insert_after(_steps, index, step)
	_settle()
	_selected = _steps.find(step)
	var note: String = ""
	if held != null and held.id != old_id:
		note = CompletionPage.RENUMBERED_TEXT % [old_id, held.id]
	_store(note)


func _on_double_clicked(index: int) -> void:
	select_step(index)
	_focus_name.call_deferred(index)


func _focus_name(index: int) -> void:
	if index != _selected:
		return
	var toggle: Control = _name_dropdown.get_node_or_null(^"Toggle") as Control
	if toggle != null and toggle.is_inside_tree() and toggle.is_visible_in_tree():
		toggle.grab_focus()


func _on_remove_pressed() -> void:
	if _has_step():
		_request_remove(_selected)


#Every removal asks first: Remove for a step nothing waits on, else Promote children or Delete branch.
func _request_remove(index: int) -> void:
	if _bad != "" or index < 0 or index >= _steps.size() or _steps.size() <= TimelineGrammar.MIN_STEPS:
		return
	_pending_remove = index
	if TimelineTree.children_of(_steps, index).is_empty():
		_remove_dialog.dialog_text = REMOVE_QUESTION % (_steps[index] as TimelineGrammar.Step).id
		if _can_popup():
			_remove_dialog.popup_centered()
		return
	var left: int = _steps.size() - 1 - TimelineTree.descendants(_steps, index).size()
	_branch_choice.disabled = left < TimelineGrammar.MIN_STEPS
	_branch_choice.tooltip_text = BRANCH_MIN_TIP % TimelineGrammar.MIN_STEPS if _branch_choice.disabled else ""
	_delete_dialog.dialog_text = DELETE_QUESTION % (_steps[index] as TimelineGrammar.Step).id
	if _can_popup():
		_delete_dialog.popup_centered()


func _remove_selected() -> void:
	var gone: TimelineGrammar.Step = _steps[_selected]
	var was_last: bool = _selected == _steps.size() - 1
	var reset: bool = TimelineOps.remove(_steps, _selected)
	_settle()
	if was_last:
		_store(CompletionPage.LAST_MOVED_TEXT % [gone.id, last_id()])
	else:
		_store(CompletionPage.REMOVED_TEXT % gone.id if reset else "")


func _on_remove_choice(action: String) -> void:
	_remove_dialog.hide()
	var index: int = _pending_remove
	_pending_remove = -1
	if action != "remove" or _bad != "" or index < 0 or index >= _steps.size():
		return
	if _steps.size() <= TimelineGrammar.MIN_STEPS:
		return
	if index != _selected:
		_commit_id(_id_edit.text)
	_selected = index
	_remove_selected()


func _on_delete_choice(action: String) -> void:
	_delete_dialog.hide()
	var index: int = _pending_remove
	_pending_remove = -1
	if _bad != "" or index < 0 or index >= _steps.size():
		return
	var gone: TimelineGrammar.Step = _steps[index]
	var was_last: bool = index == _steps.size() - 1
	var note: String = ""
	if action == "promote":
		if _steps.size() <= TimelineGrammar.MIN_STEPS:
			return
		TimelineOps.promote(_steps, index)
		note = CompletionPage.PROMOTED_TEXT % gone.id
	elif action == "branch":
		if not TimelineOps.remove_branch(_steps, index):
			return
		note = CompletionPage.BRANCH_REMOVED_TEXT % gone.id
	else:
		return
	_selected = mini(index, _steps.size() - 1)
	_settle()
	_store(CompletionPage.LAST_MOVED_TEXT % [gone.id, last_id()] if was_last else note)


func _on_up_pressed() -> void:
	if _has_step() and _selected > 0:
		_move(true)


func _on_down_pressed() -> void:
	if _has_step() and _selected < _steps.size() - 1:
		_move(false)


#Moves the selected step with its subtree past the neighbouring sibling subtree (TimelineTree.move_subtree).
func _move(up: bool) -> void:
	var step: TimelineGrammar.Step = _steps[_selected]
	if TimelineTree.move_subtree(_steps, _selected, up):
		_settle()
		_selected = _steps.find(step)
		_store(MOVED_TEXT % [step.name if step.name != "" else step.id, "up" if up else "down"])
		return
	var near: Array[int] = TimelineTree.siblings(_steps, _selected)
	var other: int = near.find(_selected) + (-1 if up else 1)
	var parent: int = TimelineTree.parents(_steps)[_selected]
	if other >= 0 and other < near.size():
		noted.emit(CompletionPage.LAST_STAYS_TEXT % last_id())
	elif parent >= 0:
		var parent_id: String = (_steps[parent] as TimelineGrammar.Step).id
		noted.emit((CompletionPage.MOVE_REFUSED_TEXT if up else CompletionPage.BRANCH_END_TEXT) % [step.id, parent_id])
	else:
		noted.emit(CompletionPage.MOVE_EDGE_TEXT % [step.id, "up" if up else "down"])


func _in_tree_order() -> bool:
	var order: Array[int] = TimelineTree.tree_order(_steps)
	for i: int in range(order.size()):
		if order[i] != i:
			return false
	return true


func _on_tidy_pressed() -> void:
	if _bad == "" and not _in_tree_order() and _can_popup():
		_tidy_dialog.popup_centered()


func _on_tidy_choice(action: String) -> void:
	_tidy_dialog.hide()
	if action != "reorder" or _bad != "" or _in_tree_order():
		return
	var held: Variant = _steps[_selected] if _has_step() else null
	TimelineOps.tidy(_steps)
	_settle()
	if held != null:
		_selected = _steps.find(held)
	_store(CompletionPage.TIDIED_TEXT)


#The dragged subtree at from drops on index (TimelineOps.drop); a refused or unchanged drop notes only.
func _on_dropped(from: int, index: int, where: String) -> void:
	if _bad != "" or from < 0 or from >= _steps.size() or index < 0 or index >= _steps.size():
		return
	var step: TimelineGrammar.Step = _steps[from]
	var result: TimelineOps.Drop = TimelineOps.drop(_steps, from, index, where)
	if result == TimelineOps.Drop.REFUSED:
		noted.emit(CompletionPage.DROP_REFUSED_TEXT % step.id)
		return
	if result == TimelineOps.Drop.SAME:
		noted.emit(ALREADY_TEXT)
		return
	if result == TimelineOps.Drop.IGNORED:
		return
	_settle()
	_selected = _steps.find(step)
	_store(CompletionPage.STEP_MOVED_TEXT % step.id)


#The dialogs only open on screen; tests call the choice handlers directly.
func _can_popup() -> bool:
	return is_inside_tree() and DisplayServer.get_name() != "headless"


func _on_start_pressed() -> void:
	if _bad == "":
		return
	_bad = ""
	_cell = ""
	_selected = 0
	_config_key = ""
	_set_fresh()
	_refresh()
	edited.emit("", "")


#CompletionPage owns the one CheckBuilder and the one MishapBuilder; the button gives up focus so Enter behind the
#modal cannot reach it.
func _on_build_pressed() -> void:
	if not _has_step() or not _buildable(_steps[_selected] as TimelineGrammar.Step):
		return
	build_requested.emit(_selected)
	_build_button.release_focus()
