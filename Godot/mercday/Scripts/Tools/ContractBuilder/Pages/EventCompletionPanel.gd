@tool
class_name EventCompletionPanel extends VBoxContainer

#The Completion page's event Style: an Events.tsv event with its Event Config, Time and Consequence.
#The panel keeps Time and Consequence under every Style; CompletionPage decides what load() gets.

#A pick changed the Completion cell to cell.
signal picked(cell: String)
#Event Config, Time or Consequence changed; a config change clears the page note.
signal edited(clears_note: bool)

const PLANNED_LABEL: String = "%s (planned)"
const EVENT_UNKNOWN_TEXT: String = "Event %s is not in Events.tsv"
const PLANNED_TEXT: String = "The Events.tsv row for event %s does not exist yet"
const CONFIG_TEXT: String = "Event Config for %s: %s"
const TIME_TEXT: String = "Time %d minutes cannot be shown in the Time row; it is kept until the row changes"
const CONSEQUENCE_TEXT: String = "Consequence: bad token %s; the cell is kept until a stepper changes"

var _event_dropdown: ToolOptionDropdown = null
var _config_panel: EventConfigPanel = null
var _duration: ToolDuration = null
var _steppers: ConsequenceSteppers = null
var _cell: String = ""
var _event: String = ""
var _config: String = ""
var _time: int = 0
var _consequence: String = ""
var _event_names: Array[String] = []
var _loading: bool = false


func _init() -> void:
	name = "EventPanel"
	add_theme_constant_override(&"separation", BuilderPage.ROW_GAP)
	visible = false
	var event_row: HBoxContainer = BuilderPage._row(self, "Event")
	_event_dropdown = BuilderPage._dropdown(event_row, BuilderPage.TEXT_WIDTH, true)
	_event_dropdown.option_selected.connect(_on_event_picked)
	_config_panel = EventConfigPanel.new()
	_config_panel.visible = false
	_config_panel.changed.connect(_on_config_changed)
	add_child(_config_panel)
	var time_row: HBoxContainer = BuilderPage._row(self, "Time")
	_duration = ToolDuration.new()
	_duration.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_duration.changed.connect(_on_duration_changed)
	time_row.add_child(_duration)
	var consequence_row: HBoxContainer = BuilderPage._row(self, "Consequence")
	_steppers = ConsequenceSteppers.new()
	_steppers.changed.connect(_on_steppers_changed)
	consequence_row.add_child(_steppers)


#cell_value is the Completion cell under event Style, else ""; nothing emits.
func load(cell_value: String, config: String, time: int, consequence: String) -> void:
	_loading = true
	_cell = cell_value
	_config = config
	_time = time
	_consequence = consequence
	_event = ""
	if _cell.begins_with(CompletionPage.EVENT_PREFIX):
		_event = _cell.substr(CompletionPage.EVENT_PREFIX.length()).strip_edges()
	#The duration cannot show 0, so an event row with no time takes the default the row then shows.
	if _event != "" and _time <= 0:
		_time = CheckSheet.TIME_DEFAULT
	_event_names = ContractBuilderData.event_names()
	#The widgets are set before the status, which compares the minutes the duration shows with _time.
	_duration.set_minutes(_time)
	_steppers.set_values(CheckSheet.parse_consequence(_consequence))
	_steppers.set_scopes(CheckSheet.parse_consequence_scopes(_consequence))
	_refresh()
	_loading = false


#The Completion cell: event:<name> with the name trimmed, else the cell as loaded.
func cell() -> String:
	return CompletionPage.EVENT_PREFIX + _event if _event != "" else _cell


func is_complete() -> bool:
	return _event != "" and EventConfig.validate(_event, _config) == "" and _bad_token() == ""


func event_dropdown() -> ToolOptionDropdown:
	return _event_dropdown


func config_panel() -> EventConfigPanel:
	return _config_panel


func duration() -> ToolDuration:
	return _duration


func steppers() -> ConsequenceSteppers:
	return _steppers


func event_text() -> String:
	return _event


func config_text() -> String:
	return _config


func time_minutes() -> int:
	return _time


func consequence_text() -> String:
	return _consequence


func pick_event(key: StringName) -> void:
	_event_dropdown.select(key, true)


#Sheet and planned events are keyed by the plain name, so an Events.tsv row named none shares the key of the (none) option.
func _refresh() -> void:
	var opts: Array[Dictionary] = event_options()
	var key: StringName = _event_key()
	if _is_unknown_event():
		opts.append({"key": key, "label": CompletionPage.MISSING_LABEL % _event})
	_event_dropdown.set_options(opts)
	_event_dropdown.select(key, false)
	_config_panel.show_event(_event, _config)
	_config_panel.visible = _event != ""


#NONE, the sheet events and the planned events; each caller appends its own loaded unknown name.
func event_options() -> Array[Dictionary]:
	var opts: Array[Dictionary] = [{"key": CompletionPage.NONE_KEY, "label": CompletionPage.NONE_LABEL}]
	for sheet_name: String in _event_names:
		opts.append({"key": StringName(sheet_name), "label": sheet_name})
	for planned: String in EventConfig.PLANNED:
		if not _event_names.has(planned):
			opts.append({"key": StringName(planned), "label": PLANNED_LABEL % planned})
	return opts


func _event_key() -> StringName:
	if _event == "":
		return CompletionPage.NONE_KEY
	if _is_unknown_event():
		return StringName(CompletionPage.UNKNOWN_PREFIX + _event)
	return StringName(_event)


#Decided by the name lists, so an Events.tsv row named unknown:X keeps its plain key and shows no status line.
func _is_unknown_event() -> bool:
	return _event != "" and not _event_names.has(_event) and not EventConfig.PLANNED.has(_event)


#Unknown and planned events count as complete; a loaded Event Config the event cannot take or a bad Consequence does not.
func lines() -> Array[String]:
	var out: Array[String] = []
	if _event == "" and _cell != "":
		out.append(ContractRowWriter.EVENT_COMPLETION_EXPECTED % _cell)
	elif _is_unknown_event():
		out.append(EVENT_UNKNOWN_TEXT % _event)
	elif _event != "" and not _event_names.has(_event):
		out.append(PLANNED_TEXT % _event)
	var reason: String = EventConfig.validate(_event, _config) if _event != "" else ""
	if reason != "":
		out.append(CONFIG_TEXT % [_event, reason])
	if _time > 0 and _duration.minutes() != _time:
		out.append(TIME_TEXT % _time)
	var token: String = _bad_token()
	if token != "":
		out.append(CONSEQUENCE_TEXT % token)
	return out


#The first Consequence token ContractRowWriter refuses, else ""; the steppers cannot show such a token.
func _bad_token() -> String:
	for token: String in TsvReader.split_field(_consequence):
		if not CheckSheet.consequence_token_ok(token):
			return token
	return ""


#Time and Consequence stay as they are on every pick; a new event starts from its default Event Config.
func _on_event_picked(key: StringName) -> void:
	if _loading or key == _event_key():
		return
	var picked_name: String = String(key)
	if key == CompletionPage.NONE_KEY:
		_event = ""
		_config = ""
		_cell = ""
	elif _event_names.has(picked_name) or EventConfig.PLANNED.has(picked_name):
		_event = picked_name
		_cell = CompletionPage.EVENT_PREFIX + picked_name
		_config = EventConfig.default_cell(picked_name)
		if _time <= 0:
			_time = _duration.minutes()
	else:
		return
	_refresh()
	picked.emit(_cell)


func _on_config_changed() -> void:
	if _loading:
		return
	_config = _config_panel.config()
	edited.emit(true)


func _on_duration_changed() -> void:
	if _loading:
		return
	_time = _duration.minutes()
	edited.emit(false)


func _on_steppers_changed() -> void:
	if _loading:
		return
	_consequence = CheckSheet.format_consequence(_steppers.values(), _steppers.scopes())
	edited.emit(false)
