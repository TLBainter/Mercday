@tool
class_name EventBuilder extends Control

#Edits the event scripts of events_dir and the text, data and notes cells of their sheet rows. The builder keeps
#its own edit state, a copy of the open script and the changed rows; Save writes both and reloads, Revert reloads.
#Save is refused while the check holds an error. Play saves, then starts a child game on the open script.

signal close_ready

const SCRIPT_EXT: String = ".tres"
const TARGETS_FILE: String = "targets.tres"
const NAME_CHARS: String = "^[a-z0-9_]+$"
const KEY_COLUMN: int = 0
const EDITED_COLUMNS: Array[String] = ["text", "data", "notes"]
const BUTTON_SIZE: Vector2 = Vector2(96.0, 28.0)
const DIALOG_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolModalDialog.tscn")

@export var events_dir: String = "res://Resources/Mercdave/Events"
@export var sheet_path: String = EventBook.TSV_PATH
@export var script_list_path: NodePath
@export var name_edit_path: NodePath
@export var new_row_path: NodePath
@export var bar_path: NodePath
@export var graph_path: NodePath
@export var findings_path: NodePath
@export var form_path: NodePath
@export var status_path: NodePath

var hosted: bool = false
var script_names: Array[String] = []
var targets: EventTargetSet = null
var open_name: String = ""
var edit_script: EventScript = null
var rows: Dictionary = {}
var changed_rows: Dictionary = {}
var dirty: bool = false
var selected: int = -1
var findings: Array[Dictionary] = []
var new_button: ToolBevelButton = null
var revert_button: ToolBevelButton = null
var play_button: ToolBevelButton = null
var save_button: ToolBevelButton = null
var close_dialog: ToolModalDialog = null

var _header: PackedStringArray = PackedStringArray()
var _cells: Dictionary = {}
var _after_answer: Callable = Callable()

@onready var script_list: ItemList = get_node(script_list_path) as ItemList
@onready var name_edit: LineEdit = get_node(name_edit_path) as LineEdit
@onready var graph: EventGraphView = get_node(graph_path) as EventGraphView
@onready var finding_list: ItemList = get_node(findings_path) as ItemList
@onready var form: EventNodeForm = get_node(form_path) as EventNodeForm
@onready var status: Label = get_node(status_path) as Label


func _ready() -> void:
	new_button = _button(get_node(new_row_path), "New", &"blue", _on_new)
	var bar: Node = get_node(bar_path)
	revert_button = _button(bar, "Revert", &"blue", revert)
	play_button = _button(bar, "Play", &"blue", play)
	save_button = _button(bar, "Save", &"orange", save)
	script_list.item_selected.connect(_on_script_picked)
	finding_list.item_selected.connect(_on_finding_picked)
	graph.node_picked.connect(select_node)
	graph.node_dropped.connect(_on_node_dropped)
	graph.edited.connect(_on_graph_edited)
	graph.refused.connect(_say)
	form.node_edited.connect(_on_node_edited)
	form.row_edited.connect(_on_row_edited)
	form.refused.connect(_say)
	if hosted:
		reload()


func reload() -> void:
	script_names.clear()
	script_list.clear()
	targets = null
	var dir: DirAccess = DirAccess.open(events_dir)
	var files: PackedStringArray = dir.get_files() if dir != null else PackedStringArray()
	files.sort()
	for file: String in files:
		if not file.ends_with(SCRIPT_EXT):
			continue
		var loaded: Resource = ResourceLoader.load(_path_of(file), "", ResourceLoader.CACHE_MODE_REPLACE)
		if loaded is EventScript:
			script_names.append(file.get_basename())
			script_list.add_item(file.get_basename())
		elif loaded is EventTargetSet and file == TARGETS_FILE:
			targets = loaded as EventTargetSet
			var at: int = script_list.add_item("%s (read only, %d rows)" % [file.get_basename(), targets.rows.size()])
			script_list.set_item_selectable(at, false)
	_load_sheet()
	if open_name != "" and script_names.has(open_name):
		open_script(open_name)
	else:
		_refresh()


func open_script(script_name: String) -> void:
	var loaded: EventScript = ResourceLoader.load(_path_of(script_name + SCRIPT_EXT), "",
		ResourceLoader.CACHE_MODE_REPLACE) as EventScript
	open_name = script_name if loaded != null else ""
	edit_script = _copy(loaded)
	changed_rows.clear()
	dirty = false
	selected = -1
	_load_sheet()
	graph.show_script(edit_script, rows)
	form.show_node(null, rows, [])
	_mark_open()
	_refresh()


#"" when the empty script was written, else why the name is refused.
func new_script(script_name: String) -> String:
	var refused: String = name_refusal(script_name)
	if refused != "":
		return refused
	var made: Error = ResourceSaver.save(EventScript.new(), _path_of(script_name + SCRIPT_EXT))
	if made != OK:
		return "cannot write %s: %s" % [script_name, error_string(made)]
	open_name = script_name
	reload()
	return ""


#"" when new_script would accept the name, else why it is refused.
func name_refusal(script_name: String) -> String:
	var rx: RegEx = RegEx.create_from_string(NAME_CHARS)
	if rx.search(script_name) == null:
		return "a name uses only a to z, 0 to 9 and _"
	if FileAccess.file_exists(_path_of(script_name + SCRIPT_EXT)):
		return "%s already exists" % script_name
	return ""


func save() -> bool:
	if edit_script == null:
		return false
	check()
	if EventScriptCheck.has_error(findings):
		_say("fix the errors before saving")
		return false
	var made: Error = ResourceSaver.save(edit_script, _path_of(open_name + SCRIPT_EXT))
	if made != OK:
		_say("cannot write %s: %s" % [open_name, error_string(made)])
		return false
	for id: Variant in changed_rows.keys():
		var written: Dictionary = TsvRowWriter.replace_row(sheet_path, KEY_COLUMN, String(id), row_cells(String(id)))
		if not bool(written["ok"]):
			_say("%s saved, sheet rows left unsaved from %s: %s" % [open_name, id, written["error"]])
			return false
		changed_rows.erase(id)
	var keep: int = selected
	open_script(open_name)
	select_node(keep)
	_say("saved %s" % open_name)
	return true


func revert() -> void:
	if open_name != "":
		open_script(open_name)


func check() -> Array[Dictionary]:
	findings = EventScriptCheck.check(edit_script, rows, targets)
	return findings


#The full sheet line of a row with the edited text, data and notes cells laid over the loaded ones.
func row_cells(id: String) -> Array[String]:
	var cells: Array[String] = []
	cells.assign(_cells.get(id, []))
	var edited: Dictionary = rows.get(id, {}) as Dictionary
	for column: String in EDITED_COLUMNS:
		var at: int = _header.find(column)
		if at >= 0 and at < cells.size():
			cells[at] = String(edited.get(column, cells[at]))
	return cells


func select_node(index: int) -> void:
	if edit_script == null or index < 0 or index >= edit_script.nodes.size():
		return
	selected = index
	graph.reselect(index)
	form.show_node(edit_script.nodes[index], rows, labels())


func labels() -> Array[StringName]:
	var out: Array[StringName] = []
	if edit_script != null:
		for node: EventNode in edit_script.nodes:
			if node != null and node.label != &"" and not out.has(node.label):
				out.append(node.label)
	return out


func play() -> void:
	var args: PackedStringArray = play_args()
	if not args.is_empty():
		OS.create_process(OS.get_executable_path(), args)


#Saves unsaved edits first; empty when there is nothing to play or the save failed.
func play_args() -> PackedStringArray:
	if open_name == "" or (dirty and not save()):
		return PackedStringArray()
	var label: StringName = &""
	if selected >= 0 and selected < edit_script.nodes.size():
		label = edit_script.nodes[selected].label
	return preview_args(open_name, label)


static func preview_args(script_name: String, label: StringName) -> PackedStringArray:
	var args: PackedStringArray = PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--"])
	if HarnessHook.GUI_FLAGS.has("--play"):
		args.append("--play")
	args.append("--event-play=%s" % script_name)
	if label != &"":
		args.append("--event-from=%s" % label)
	args.append("--event-dev")
	return args


#Asks Discard or Save while edits are unsaved; close_ready goes out once the builder may close.
func request_close() -> void:
	_ask(close_ready.emit)


#Runs then at once when nothing is unsaved, else after Discard or a Save that succeeds; a dismissal keeps the edits.
func _ask(then: Callable) -> void:
	if not dirty:
		then.call()
		return
	if close_dialog == null:
		close_dialog = DIALOG_SCENE.instantiate() as ToolModalDialog
		close_dialog.cancel_text = "Discard"
		close_dialog.confirm_text = "Save"
		close_dialog.show_close = false
		add_child(close_dialog)
		close_dialog.cancel_button.pressed.connect(_on_discard)
		close_dialog.confirmed.connect(_on_ask_save)
	close_dialog.title = "Save the changes to %s?" % open_name
	_after_answer = then
	close_dialog.present()


func _on_discard() -> void:
	revert()
	_after_answer.call()


func _on_ask_save() -> void:
	if save():
		_after_answer.call()


func _load_sheet() -> void:
	rows.clear()
	_cells.clear()
	var table: Dictionary = TsvRowWriter.read_table(sheet_path)
	if not bool(table["ok"]):
		_say(String(table["error"]))
		return
	var lines: PackedStringArray = table["lines"]
	_header = lines[0].split("\t") if lines.size() > 0 else PackedStringArray()
	for i: int in range(1, lines.size()):
		var cells: PackedStringArray = lines[i].split("\t")
		var id: String = cells[0].strip_edges()
		if id == "" or rows.has(id):
			continue
		_cells[id] = Array(cells)
		var row: Dictionary = {}
		for column: String in ["kind"] + EDITED_COLUMNS:
			var at: int = _header.find(column)
			row[column] = cells[at] if at >= 0 and at < cells.size() else ""
		rows[id] = row


func _copy(source: EventScript) -> EventScript:
	if source == null:
		return null
	var copy: EventScript = EventScript.new()
	for node: EventNode in source.nodes:
		var twin: EventNode = node.duplicate() as EventNode if node != null else EventNode.new()
		twin.branches = twin.branches.duplicate()
		copy.nodes.append(twin)
	return copy


func _refresh() -> void:
	finding_list.clear()
	if edit_script != null:
		check()
		for finding: Dictionary in findings:
			var at: int = finding_list.add_item("%s node %d: %s" % [finding["level"], finding["node"], finding["text"]])
			finding_list.set_item_metadata(at, finding["node"])
	else:
		findings.clear()
	save_button.disabled = edit_script == null or EventScriptCheck.has_error(findings)
	play_button.disabled = edit_script == null
	revert_button.disabled = edit_script == null


func _on_edited() -> void:
	dirty = true
	_refresh()


func _on_node_edited() -> void:
	_redraw()
	_on_edited()


func _on_row_edited(id: StringName) -> void:
	changed_rows[String(id)] = true
	_redraw()
	_on_edited()


func _redraw() -> void:
	graph.refresh()
	graph.reselect(selected)


func _on_graph_edited() -> void:
	_on_edited()
	select_node(selected)


func _on_node_dropped(index: int) -> void:
	if index != selected:
		return
	selected = -1
	form.show_node(null, rows, [])


func _on_new() -> void:
	var typed: String = name_edit.text.strip_edges()
	var refused: String = name_refusal(typed)
	if refused != "":
		_say(refused)
		return
	_ask(func() -> void:
		var reason: String = new_script(typed)
		_say(reason if reason != "" else "made %s" % open_name))


func _on_script_picked(at: int) -> void:
	var picked: String = script_list.get_item_text(at)
	if script_names.has(picked) and picked != open_name:
		_ask(open_script.bind(picked))
		_mark_open()


#Highlights the open script row, or none when no script is open.
func _mark_open() -> void:
	script_list.deselect_all()
	for row: int in script_list.item_count:
		if open_name != "" and script_list.get_item_text(row) == open_name:
			script_list.select(row)


func _on_finding_picked(at: int) -> void:
	select_node(int(finding_list.get_item_metadata(at)))


func _path_of(file: String) -> String:
	return events_dir.path_join(file)


func _button(parent: Node, text: String, kind: StringName, on_press: Callable) -> ToolBevelButton:
	var button: ToolBevelButton = ToolBevelButton.make_tool(text, kind, BUTTON_SIZE)
	button.pressed.connect(on_press)
	parent.add_child(button)
	return button


func _say(text: String) -> void:
	status.text = text
