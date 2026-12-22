@tool
class_name CompletionPage extends BuilderPage

#Page 4: the Completion cell by Style. Check picks a Checks.tsv check or builds a new one in the CheckBuilder modal;
#event is EventCompletionPanel; timeline is TimelineCompletionPanel, whose check steps build in the same CheckBuilder.

const BUTTON_SIZE: Vector2 = Vector2(150.0, 30.0)
const CHECK_STYLE: String = ContractRowWriter.CHECK_STYLE
const CHECK_PREFIX: String = ContractRowWriter.CHECK_PREFIX
const EVENT_STYLE: String = ContractRowWriter.EVENT_STYLE
const EVENT_PREFIX: String = ContractRowWriter.EVENT_PREFIX
const TIMELINE_STYLE: String = ContractRowWriter.TIMELINE_STYLE
const NONE_KEY: StringName = &"none"
const SHEET_PREFIX: String = "sheet:"
const NEW_PREFIX: String = "new:"
const UNKNOWN_PREFIX: String = "unknown:"
const NONE_LABEL: String = "(none)"
const NEW_LABEL: String = "%s (new)"
const MISSING_LABEL: String = "%s (not in sheet)"
const BUILD_TEXT: String = "Build new"
const EDIT_TEXT: String = "Edit new"
const EDIT_SHEET_TEXT: String = "Edit"
const EDITED_LABEL: String = "%s (edited)"
const RENAMED_LABEL: String = "%s (edited, was %s)"
const EDITED_TEXT: String = "Check %s will be replaced in Checks.tsv on Confirm."
const RENAMED_TEXT: String = "Check %s will be renamed to %s in Checks.tsv on Confirm; contracts and opposed checks that name it follow."
const NO_STYLE_TEXT: String = "Pick a Style on page 1. Completion stays blank."
const CLEARED_TEXT: String = "Completion cleared: Style is %s"
const DROPPED_TEXT: String = "New check %s dropped"
const UNKNOWN_TEXT: String = "Check %s is not in Checks.tsv"
const CASE_TEXT: String = "Check %s is not in Checks.tsv; the sheet has %s, which differs only in letter case"
const PENDING_TEXT: String = "New check %s will be added to Checks.tsv on Confirm."
const CONFIG_CLEARED_TEXT: String = "Event Config, Time and Consequence cleared: Style is %s"
const TIME_DEFAULT: int = CheckSheet.TIME_DEFAULT
const TIMELINE_EMPTY_TEXT: String = "Add steps: a timeline needs at least 2 steps."
const TIMELINE_BAD_TEXT: String = "Completion %s cannot be read: %s. It is kept until you press Start over."
const TIMELINE_ERROR_TEXT: String = "Timeline: %s"
const STEP_EVENT_UNKNOWN_TEXT: String = "Step %s: event %s is not in Events.tsv"
const STEP_PLANNED_TEXT: String = "Step %s: the Events.tsv row for event %s does not exist yet"
const STEP_CHECK_UNKNOWN_TEXT: String = "Step %s: check %s is not in Checks.tsv"
const STALE_ROLE_TEXT: String = "Step %s: role %s is not a contract role on page 1; pick another role."
const STEP_TIME_TEXT: String = "Step %s: Time %d minutes cannot be shown in the Time row; it is kept until the row changes"
const LAST_STEP_TEXT: String = "%s is the last step; if it fails, the contract fails."
const MOVE_REFUSED_TEXT: String = "Step %s waits on %s; it cannot move above it."
const LAST_IF_REFUSED_TEXT: String = "Step %s waits on %s; it cannot become the last step."
const FAIL_REFUSED_TEXT: String = "Step %s waits on %s.failure; change its When before %s can fail the contract."
const REMOVED_TEXT: String = "Removed %s; steps that waited on it now run always."
const LAST_MOVED_TEXT: String = "Removed %s; %s is now the last step; if it fails, the contract fails."
const BRANCH_END_TEXT: String = "Step %s is the last step waiting on %s; it cannot move further down."
const MOVE_EDGE_TEXT: String = "Step %s has no step to pass moving %s."
const LAST_STAYS_TEXT: String = "Step %s must stay the last step."
const PROMOTED_TEXT: String = "%s removed, children promoted"
const BRANCH_REMOVED_TEXT: String = "%s and its branch removed"
const TIDIED_TEXT: String = "steps reordered to tree order"
const DROP_REFUSED_TEXT: String = "%s cannot move there"
const STEP_MOVED_TEXT: String = "%s moved"
const RENUMBERED_TEXT: String = "(%s is now %s)"
const ID_REFUSED_TEXT: String = "Id %s refused: %s. Step %s keeps its id."
const TIMELINE_CLEARED_TEXT: String = "Timeline cleared: Style is %s"
const ROW_CLEARED_TEXT: String = "Time and Consequence cleared: Style is timeline (each step carries its own)"

var check_panel: VBoxContainer = null
var event_panel: EventCompletionPanel = null
var timeline_panel: TimelineCompletionPanel = null
var check_dropdown: ToolOptionDropdown = null
var build_button: BevelButton = null
var pending_label: Label = null

var _status: Label = null
var _builder: CheckBuilder = null
var _style: String = ""
var _completion: String = ""
var _pending: Array[String] = []
var _existing: Array[String] = []
var _note: String = ""
var _loading: bool = false
var _timeline: TimelineEditor = null
#Sheet checks this draft edits: the Checks.tsv name -> the edited cells; picks keep them, Confirm writes them all.
var _edited: Dictionary = {}
#The Checks.tsv name of the sheet check the open builder edits; "" while no sheet edit is open.
var _edit_original: String = ""
#Checks.tsv rows the builder's New... made for Different check; Confirm adds those a written row names.
var _opposed_checks: Array = []


func _init() -> void:
	page_title = "Completion"
	summary = "By Style: a check from Checks.tsv, an event with Event Config, Time and Consequence, or a timeline."


func _build() -> void:
	_status = _wrapped("")
	_status.visible = false
	body.add_child(_status)
	check_panel = _panel(body, "CheckPanel")
	var row: HBoxContainer = _row(check_panel, "Check")
	check_dropdown = _dropdown(row, TEXT_WIDTH, true)
	check_dropdown.option_selected.connect(_on_check_picked)
	build_button = ToolBevelButton.make_tool(BUILD_TEXT, &"blue", BUTTON_SIZE)
	build_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	build_button.pressed.connect(_on_build_pressed)
	row.add_child(build_button)
	pending_label = _wrapped("")
	pending_label.visible = false
	check_panel.add_child(pending_label)
	event_panel = EventCompletionPanel.new()
	event_panel.picked.connect(_on_event_picked)
	event_panel.edited.connect(_on_event_edited)
	body.add_child(event_panel)
	timeline_panel = TimelineCompletionPanel.new()
	timeline_panel.row_built.connect(_on_timeline_row_built)
	body.add_child(timeline_panel)
	_timeline = timeline_panel.editor()
	_timeline.edited.connect(_on_timeline_edited)
	_timeline.noted.connect(_on_timeline_noted)
	_timeline.build_requested.connect(_on_timeline_build)
	#GuiModal._ready makes the builders top_level and hides them, so the body does not lay them out.
	#Loaded here, not preloaded: a preload compiles CheckBuilder inside this script's load and crashes the exit.
	_builder = (load(CheckBuilder.SCENE_PATH) as PackedScene).instantiate() as CheckBuilder
	_builder.check_built.connect(_on_check_built)
	_builder.opposed_check_built.connect(_on_opposed_check_built)
	_builder.cancelled.connect(_on_builder_cancelled)
	body.add_child(_builder)
	body.add_child(timeline_panel.mishap_builder())
	load_draft(ContractDraft.new())


#An unknown name is kept from a loaded row so a hand-authored row can be re-saved; picks and the modal never make one.
func is_complete() -> bool:
	if _style == CHECK_STYLE:
		return _pick_key() != NONE_KEY
	if _style == EVENT_STYLE:
		return event_panel.is_complete()
	if _style == TIMELINE_STYLE:
		return timeline_panel.is_complete(_completion)
	return true


#The clear under another Style reaches the draft at the next store_draft; load_draft never notifies.
func load_draft(builder_draft: BuilderDraft) -> void:
	var draft: ContractDraft = builder_draft as ContractDraft
	if body == null:
		return
	_loading = true
	_note = ""
	_style = draft.style.strip_edges()
	_completion = draft.completion.strip_edges()
	var config: String = draft.event_config.strip_edges()
	var time: int = draft.time
	var consequence: String = draft.consequence.strip_edges()
	_pending.clear()
	if draft.check_row.size() == CheckSheet.WIDTH:
		_pending.assign(draft.check_row)
	timeline_panel.load_rows(draft.timeline_checks, draft.timeline_mishaps, draft.roles)
	_opposed_checks = draft.opposed_checks.duplicate(true)
	_edited = draft.edited_checks.duplicate(true)
	_edit_original = ""
	var shown_style: String = _style if _style != "" else "blank"
	if _style != TIMELINE_STYLE and _timeline_shaped(_completion):
		_completion = ""
		timeline_panel.clear_rows()
		_note = TIMELINE_CLEARED_TEXT % shown_style
	if _style != CHECK_STYLE and (_completion.begins_with(CHECK_PREFIX) or not _pending.is_empty()):
		_completion = ""
		_pending.clear()
		_note = CLEARED_TEXT % shown_style
	#A stray Event Config under another Style goes with Time and Consequence, and a check pick stays.
	if _style != EVENT_STYLE and (_completion.begins_with(EVENT_PREFIX) or config != ""):
		if _completion.begins_with(EVENT_PREFIX):
			_completion = ""
			_note = CLEARED_TEXT % shown_style
		elif _note == "":
			_note = CONFIG_CLEARED_TEXT % shown_style
		config = ""
		time = 0
		consequence = ""
	#Under timeline each step carries its own Time and Consequence; the check clause above clears neither.
	if _style == TIMELINE_STYLE and (time > 0 or consequence != ""):
		time = 0
		consequence = ""
		if _note == "":
			_note = ROW_CLEARED_TEXT
	event_panel.load(_completion if _style == EVENT_STYLE else "", config, time, consequence)
	if _style == EVENT_STYLE:
		_completion = event_panel.cell()
	_existing = ContractBuilderData.check_names()
	_sync_timeline()
	_timeline.load(_completion if _style == TIMELINE_STYLE else "")
	_show_style()
	_refresh_check_panel()
	_loading = false


func store_draft(builder_draft: BuilderDraft) -> void:
	var draft: ContractDraft = builder_draft as ContractDraft
	if body == null:
		return
	draft.completion = _completion
	draft.check_row = _pending.duplicate()
	draft.event_config = event_panel.config_text()
	draft.time = event_panel.time_minutes()
	draft.consequence = event_panel.consequence_text()
	var cell: String = _completion if _style == TIMELINE_STYLE else ""
	draft.timeline_checks = timeline_panel.kept_rows("check", cell)
	draft.timeline_mishaps = timeline_panel.kept_rows("mishap", cell)
	draft.opposed_checks = _opposed_checks.duplicate(true)
	draft.edited_checks = _edited.duplicate(true)


func pick(key: StringName) -> void:
	_on_check_picked(key)


func press_build() -> void:
	build_button.pressed.emit()


#Selects the first mishap step and opens its builder as the step's button does; false when no step is a mishap.
func open_first_mishap_builder() -> bool:
	var steps: Array = _timeline.steps()
	for i: int in range(steps.size()):
		if (steps[i] as TimelineGrammar.Step).kind == "mishap":
			_timeline.select_step(i)
			_on_timeline_build(i)
			return timeline_panel.mishap_builder().is_open()
	return false


func builder() -> CheckBuilder:
	return _builder


func pending() -> Array[String]:
	return _pending.duplicate()


func completion_text() -> String:
	return _completion


func status_text() -> String:
	return _status.text if _status != null else ""


func edited_checks() -> Dictionary:
	return _edited.duplicate(true)


func _show_style() -> void:
	check_panel.visible = _style == CHECK_STYLE
	event_panel.visible = _style == EVENT_STYLE
	timeline_panel.visible = _style == TIMELINE_STYLE
	_show_status()


func _refresh_check_panel() -> void:
	var opts: Array[Dictionary] = [{"key": NONE_KEY, "label": NONE_LABEL}]
	for check_name: String in _existing:
		opts.append({"key": StringName(SHEET_PREFIX + check_name), "label": _sheet_label(check_name)})
	for original: String in _edited:
		if not _existing.has(original):
			opts.append({"key": StringName(SHEET_PREFIX + original), "label": MISSING_LABEL % original})
	var pending_name: String = _pending_name()
	if not _pending.is_empty():
		opts.append({"key": StringName(NEW_PREFIX + pending_name), "label": NEW_LABEL % pending_name})
	var key: StringName = _pick_key()
	if String(key).begins_with(UNKNOWN_PREFIX):
		opts.append({"key": key, "label": MISSING_LABEL % _check_name()})
	check_dropdown.set_options(opts)
	check_dropdown.select(key, false)
	var sheet_pick: String = _sheet_pick()
	build_button.text = BUILD_TEXT
	if not _pending.is_empty():
		build_button.text = EDIT_TEXT
	elif sheet_pick != "":
		build_button.text = EDIT_SHEET_TEXT
	var shown: String = ""
	var shown_cells: Array[String] = []
	if not _pending.is_empty():
		shown = PENDING_TEXT % pending_name
		shown_cells = _pending
	elif _edited.has(sheet_pick):
		shown_cells.assign(_edited[sheet_pick])
		var new_name: String = _edited_name(sheet_pick)
		shown = EDITED_TEXT % sheet_pick if new_name == sheet_pick else RENAMED_TEXT % [sheet_pick, new_name]
	var lines: String = CheckSheet.summary(shown_cells) if not shown_cells.is_empty() else ""
	if lines != "":
		shown += "\n" + lines
	pending_label.text = shown
	pending_label.visible = shown != ""
	_show_status()


func _show_status() -> void:
	var lines: Array[String] = []
	if _note != "":
		lines.append(_note)
	if _style == CHECK_STYLE:
		if String(_pick_key()).begins_with(UNKNOWN_PREFIX):
			lines.append(_unknown_text(_check_name()))
	elif _style == EVENT_STYLE:
		lines.append_array(event_panel.lines())
	elif _style == TIMELINE_STYLE:
		lines.append_array(_timeline.lines())
		if lines.is_empty():
			lines.append(TIMELINE_EMPTY_TEXT if _completion == "" else LAST_STEP_TEXT % _timeline.last_id())
	else:
		lines.append(NO_STYLE_TEXT)
	_status.text = "\n".join(lines)
	_status.visible = not lines.is_empty()


#Sheet names are keyed under SHEET_PREFIX, so a row named none, new:X or unknown:X keeps an option of its own.
#The pending check wins over a Checks.tsv row of the same name; the modal refuses taken names, so only a sheet edit does that.
func _pick_key() -> StringName:
	var check_name: String = _check_name()
	if check_name == "":
		return NONE_KEY
	if not _pending.is_empty() and check_name == _pending_name():
		return StringName(NEW_PREFIX + check_name)
	var original: String = _edit_source(check_name)
	if original != "":
		return StringName(SHEET_PREFIX + original)
	return StringName(UNKNOWN_PREFIX + check_name)


#The SHEET_PREFIX name of the dropdown pick, "" when the pick is no sheet check.
func _sheet_pick() -> String:
	var key: String = String(_pick_key())
	return key.substr(SHEET_PREFIX.length()) if key.begins_with(SHEET_PREFIX) else ""


#The Checks.tsv name behind check_name: the original of the edit that renamed a check to it, else check_name when the
#sheet holds it or an edit keeps it; "" otherwise.
func _edit_source(check_name: String) -> String:
	for original: String in _edited:
		if _edited_name(original) == check_name:
			return original
	if _existing.has(check_name) or _edited.has(check_name):
		return check_name
	return ""


func _edited_name(original: String) -> String:
	if not _edited.has(original):
		return original
	var cells: Array = _edited[original]
	return String(cells[CheckSheet.NAME]).strip_edges()


func _sheet_label(check_name: String) -> String:
	if not _edited.has(check_name):
		return check_name
	var new_name: String = _edited_name(check_name)
	return EDITED_LABEL % check_name if new_name == check_name else RENAMED_LABEL % [new_name, check_name]


#The sheet names a step may pick, with each rename's new name, and every name an edit touches.
func _sync_timeline() -> void:
	var sheet: Array[String] = _existing.duplicate()
	var touched: Array[String] = []
	for original: String in _edited:
		var new_name: String = _edited_name(original)
		if not sheet.has(new_name):
			sheet.append(new_name)
		touched.append(original)
		touched.append(new_name)
	timeline_panel.set_sources(event_panel.event_options(), sheet, touched)


#The names a sheet edit of original may not take: every sheet name but its own, the other edits' new names and extra.
func _edit_taken(original: String, extra: Array[String]) -> Array[String]:
	var taken: Array[String] = []
	for check_name: String in _existing:
		if check_name != original:
			taken.append(check_name)
	for other: String in _edited:
		if other != original:
			taken.append(_edited_name(other))
	taken.append_array(extra)
	return taken


func _edit_row(original: String) -> Array[String]:
	var row: Array[String] = []
	if _edited.has(original):
		row.assign(_edited[original])
	else:
		row = ContractBuilderData.check_row(original)
	return row


func _check_name() -> String:
	if not _completion.begins_with(CHECK_PREFIX):
		return ""
	return _completion.substr(CHECK_PREFIX.length()).strip_edges()


func _pending_name() -> String:
	return _pending[CheckSheet.NAME].strip_edges() if not _pending.is_empty() else ""


#Checks.tsv names match exactly, as _existing holds them; a name that differs only in letter case points at the sheet row.
func _unknown_text(check_name: String) -> String:
	var lowered: String = check_name.to_lower()
	for sheet_name: String in _existing:
		if sheet_name.to_lower() == lowered:
			return CASE_TEXT % [check_name, sheet_name]
	return UNKNOWN_TEXT % check_name


func _on_check_picked(key: StringName) -> void:
	if _loading or key == _pick_key():
		return
	var picked: String = String(key)
	var sheet_name: String = picked.substr(SHEET_PREFIX.length()) if picked.begins_with(SHEET_PREFIX) else ""
	var note: String = ""
	if key == NONE_KEY:
		_completion = ""
	elif not _pending.is_empty() and picked == NEW_PREFIX + _pending_name():
		_completion = CHECK_PREFIX + _pending_name()
	elif sheet_name != "" and (_existing.has(sheet_name) or _edited.has(sheet_name)):
		_completion = CHECK_PREFIX + _edited_name(sheet_name)
		if not _pending.is_empty():
			note = DROPPED_TEXT % _pending_name()
			_pending.clear()
	else:
		return
	_note = note
	_refresh_check_panel()
	notify_changed()


func _on_event_picked(cell: String) -> void:
	_completion = cell
	_note = ""
	_show_status()
	notify_changed()


func _on_event_edited(clears_note: bool) -> void:
	if _loading:
		return
	if clears_note:
		_note = ""
	_show_status()
	notify_changed()


#A press while the modal is open does nothing, and the button gives up focus so Enter or Space behind the modal cannot reach it.
func _on_build_pressed() -> void:
	if _builder.is_open():
		return
	var original: String = _sheet_pick() if _pending.is_empty() else ""
	_edit_original = original
	if original != "":
		_present_builder(_edit_taken(original, []), _edit_row(original), false)
	else:
		_present_builder(_edit_taken("", []), _pending, false)
	build_button.release_focus()


#A step's Build new or Edit new: taken names are the sheet names and every other pending timeline check.
func _on_timeline_build(index: int) -> void:
	if _builder.is_open() or timeline_panel.mishap_builder().is_open() or index < 0 or index >= _timeline.steps().size():
		return
	var step: TimelineGrammar.Step = _timeline.steps()[index]
	var step_name: String = step.name
	if step.kind == "mishap":
		_edit_original = ""
		timeline_panel.open_mishap_builder(index, step_name)
		return
	var build_old: String = step_name if timeline_panel.check_names().has(step_name) else ""
	_edit_original = _edit_source(step_name) if build_old == "" and step_name != "" else ""
	if _edit_original != "":
		timeline_panel.begin_build(index, step_name)
		_present_builder(_edit_taken(_edit_original, timeline_panel.check_names()), _edit_row(_edit_original), true)
		return
	timeline_panel.begin_build(index, build_old)
	var taken: Array[String] = _edit_taken("", [])
	_present_builder(taken, timeline_panel.own_check_row(taken), true)


func _present_builder(taken: Array[String], row: Array[String], step_rule: bool) -> void:
	_builder.set_taken_names(taken)
	_builder.set_extra_name_rule(step_rule)
	_feed_sources(_builder)
	_builder.set_traditions(ContractBuilderData.tradition_names())
	var own: Array[String] = [_edit_original]
	if row.size() == CheckSheet.WIDTH:
		own.append(row[CheckSheet.NAME].strip_edges())
	_builder.set_check_names(_offered_checks(own))
	if row.size() == CheckSheet.WIDTH:
		_builder.load_cells(row)
	else:
		_builder.reset()
	_builder.present()


#CheckBuilder and MishapBuilder both take these sheet sources.
static func _feed_sources(builder_ref: Variant) -> void:
	builder_ref.set_attributes(ContractBuilderData.attribute_names())
	builder_ref.set_circumstances(ContractBuilderData.circumstance_rows())
	builder_ref.set_knowledges(ContractBuilderData.knowledge_rows())
	builder_ref.set_tools(ContractBuilderData.tool_rows())


#Different check offers the sheet checks, edited names, the pending, timeline and opposed rows, minus own names.
func _offered_checks(own: Array[String]) -> Array[String]:
	var names: Array[String] = []
	names.append_array(_existing)
	for original: String in _edited:
		names.append(_edited_name(original))
	names.append(_pending_name())
	names.append_array(timeline_panel.check_names())
	for row: Variant in _opposed_checks:
		names.append(String((row as Array)[CheckSheet.NAME]).strip_edges())
	var out: Array[String] = []
	for check_name: String in names:
		if check_name != "" and not own.has(check_name) and not out.has(check_name):
			out.append(check_name)
	return out


#A row of a name already built replaces it; nothing notifies, as the opposed row counts only once a row names it.
func _on_opposed_check_built(cells: PackedStringArray) -> void:
	if cells.size() != CheckSheet.WIDTH:
		return
	var row: Array[String] = []
	row.assign(Array(cells))
	var check_name: String = row[CheckSheet.NAME].strip_edges()
	for i: int in range(_opposed_checks.size()):
		if String((_opposed_checks[i] as Array)[CheckSheet.NAME]).strip_edges() == check_name:
			_opposed_checks[i] = row
			return
	_opposed_checks.append(row)


func opposed_checks() -> Array:
	return _opposed_checks.duplicate(true)


#Under timeline the built row goes to the pending timeline checks and the step; _pending and a check: cell stay as they are.
func _on_check_built(cells: Array[String]) -> void:
	if cells.size() != CheckSheet.WIDTH:
		return
	if _edit_original != "":
		_on_sheet_check_built(cells)
		return
	if _style == TIMELINE_STYLE:
		_on_timeline_check_built(cells)
		return
	_pending.assign(cells)
	_completion = CHECK_PREFIX + _pending_name()
	_note = ""
	_refresh_check_panel()
	notify_changed()


#A sheet edit rides on _edited; under timeline a rename renames the steps, which notifies through edited.
func _on_sheet_check_built(cells: Array[String]) -> void:
	var original: String = _edit_original
	_edit_original = ""
	_edited[original] = cells.duplicate()
	var new_name: String = cells[CheckSheet.NAME].strip_edges()
	if _style == TIMELINE_STYLE:
		_sync_timeline()
		if not timeline_panel.rename_built(new_name):
			notify_changed()
		_show_status()
		return
	_completion = CHECK_PREFIX + new_name
	_note = ""
	_refresh_check_panel()
	notify_changed()


func _on_timeline_check_built(cells: Array[String]) -> void:
	timeline_panel.add_check(cells)


func _on_timeline_row_built() -> void:
	_sync_timeline()
	_show_status()


func _on_timeline_edited(cell: String, note: String) -> void:
	if _loading:
		return
	_completion = cell
	_note = note
	_show_status()
	notify_changed()


func _on_timeline_noted(note: String) -> void:
	if _loading:
		return
	_note = note
	_show_status()


#Not blank, holds "=" and ":", and starts with neither check: nor event:.
static func _timeline_shaped(cell: String) -> bool:
	if cell == "" or cell.begins_with(CHECK_PREFIX) or cell.begins_with(EVENT_PREFIX):
		return false
	return cell.contains("=") and cell.contains(":")


#Cancel, the close button and Esc keep the completion and the pending check; nothing notifies.
func _on_builder_cancelled() -> void:
	_edit_original = ""


func _wrapped(text: String) -> Label:
	var label: Label = _label(text, &"DescriptionLabel")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
