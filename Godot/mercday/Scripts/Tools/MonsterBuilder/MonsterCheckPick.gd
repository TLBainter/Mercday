@tool
class_name MonsterCheckPick extends VBoxContainer

#A captioned open button over a summary of the checked entries. The button opens a popup with one tab per option group
#and a check row per option; a click adds or removes the entry at once. An amount box beside each row carries an
#integer, and a text panel beside the tabs shows the description of the row under the pointer.

signal edited

const DIALOG_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolModalDialog.tscn")
const OPEN_SIZE: Vector2 = Vector2(110.0, 30.0)
const AMOUNT_SIZE: Vector2 = Vector2(60.0, 24.0)
const ROW_GAP: int = 4
const BODY_GAP: int = 16
const TAB_WIDTH: float = 420.0
const TEXT_WIDTH: float = 380.0
const BODY_HEIGHT: float = 380.0
const NONE_TEXT: String = "None"
const DONE_TEXT: String = "Done"
const DEFAULT_AMOUNT: int = 1
const HINT_TEXT: String = "Point at a row to read about it."

var caption: String = ""
var open_button: ToolBevelButton = null
var summary_label: Label = null

var _with_amount: bool = false
var _with_text: bool = false
var _groups: Array[Dictionary] = []
var _order: Array[String] = []
var _labels: Dictionary = {}
var _texts: Dictionary = {}
var _tab_of: Dictionary = {}
var _checked: Dictionary = {}
var _rows: Dictionary = {}
var _amount_edits: Dictionary = {}
var _boxes: Array[VBoxContainer] = []
var _built: Array[bool] = []
var _dialog: ToolModalDialog = null
var _tabs: TabContainer = null
var _text_label: Label = null
var _last_key: String = ""
var _syncing: bool = false


static func make(caption_text: String, width: float, with_amount: bool = false, with_text: bool = false) -> MonsterCheckPick:
	var pick: MonsterCheckPick = MonsterCheckPick.new()
	pick.caption = caption_text
	pick.name = caption_text.replace(" ", "")
	pick._with_amount = with_amount
	pick._with_text = with_text
	pick.custom_minimum_size.x = width
	pick.add_theme_constant_override(&"separation", ROW_GAP)
	pick.add_child(BuilderPage._label(caption_text, &"CaptionLabel"))
	pick.open_button = ToolBevelButton.make_tool("Choose", &"blue", OPEN_SIZE)
	pick.open_button.name = "ChooseButton"
	pick.open_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pick.open_button.pressed.connect(pick.open)
	pick.add_child(pick.open_button)
	pick.summary_label = BuilderPage._label(NONE_TEXT, &"DescriptionLabel")
	pick.add_child(pick.summary_label)
	return pick


#Groups of {title, options}; an option is {key, label} and may carry text for the text panel. Each group is a tab.
func set_groups(groups: Array[Dictionary]) -> void:
	_groups = groups.duplicate(true)
	_order.clear()
	_labels.clear()
	_texts.clear()
	_tab_of.clear()
	for i: int in range(_groups.size()):
		for opt: Dictionary in _groups[i]["options"]:
			var key: String = String(opt["key"])
			if _tab_of.has(key):
				continue
			_order.append(key)
			_labels[key] = String(opt["label"])
			_texts[key] = String(opt.get("text", ""))
			_tab_of[key] = i
	if _dialog != null:
		_dialog.queue_free()
		_dialog = null
		_tabs = null
		_text_label = null
	_rows.clear()
	_amount_edits.clear()
	_boxes.clear()
	_built.clear()
	_refresh_summary()


#Entries are keys, or key:amount when the pick has amounts; a key no option names is kept as it is.
func set_entries(list: Array[String]) -> void:
	_checked.clear()
	for entry: String in list:
		var key: String = entry.strip_edges()
		var amount: int = DEFAULT_AMOUNT
		if _with_amount:
			var parts: PackedStringArray = key.rsplit(":", true, 1)
			if parts.size() == 2 and parts[1].strip_edges().trim_prefix("+").is_valid_int():
				key = parts[0].strip_edges()
				amount = _amount_of(parts[1])
		if key != "":
			_checked[key] = amount
	_syncing = true
	for key: String in _rows:
		(_rows[key] as ToolFilterCheckRow).on = _checked.has(key)
	for key: String in _amount_edits:
		(_amount_edits[key] as LineEdit).text = ("%+d" % int(_checked[key])) if _checked.has(key) else ""
	_syncing = false
	_refresh_summary()


#Checked entries in option order, then any entry no option names.
func entries() -> Array[String]:
	var out: Array[String] = []
	for key: String in _checked_keys():
		out.append(("%s:%d" % [key, int(_checked[key])]) if _with_amount else key)
	return out


#Unchecks key; true when it was checked.
func remove_entry(key: String) -> bool:
	if not _checked.has(key):
		return false
	_set_key(key, false)
	return true


func open() -> void:
	if _ensure_dialog():
		_dialog.present()


func close() -> void:
	if _dialog != null and _dialog.is_open():
		_dialog.close()


func is_open() -> bool:
	return _dialog != null and _dialog.is_open()


#Toggles an entry as a click on its row would.
func set_checked(key: String, on_now: bool) -> void:
	_set_key(key, on_now)


func is_checked(key: String) -> bool:
	return _checked.has(key)


func row_for(key: String) -> ToolFilterCheckRow:
	if not _ensure_dialog() or not _tab_of.has(key):
		return null
	_build_tab(int(_tab_of[key]))
	return _rows.get(key) as ToolFilterCheckRow


func amount_edit_for(key: String) -> LineEdit:
	if row_for(key) == null:
		return null
	return _amount_edits.get(key) as LineEdit


func text_panel() -> Label:
	_ensure_dialog()
	return _text_label


func tab_container() -> TabContainer:
	_ensure_dialog()
	return _tabs


func select_tab(title: String) -> void:
	if not _ensure_dialog():
		return
	for i: int in range(_groups.size()):
		if String(_groups[i]["title"]) == title:
			_tabs.current_tab = i
			_build_tab(i)


func summary_lines() -> Array[String]:
	var out: Array[String] = []
	for key: String in _checked_keys():
		var line: String = String(_labels.get(key, key))
		out.append(("%s %+d" % [line, int(_checked[key])]) if _with_amount else line)
	return out


func _checked_keys() -> Array[String]:
	var out: Array[String] = []
	for key: String in _order:
		if _checked.has(key):
			out.append(key)
	for key: Variant in _checked:
		if not _tab_of.has(String(key)):
			out.append(String(key))
	return out


func _set_key(key: String, on_now: bool) -> void:
	if _checked.has(key) == on_now:
		return
	if on_now:
		var edit: LineEdit = _amount_edits.get(key) as LineEdit
		_checked[key] = _amount_of(edit.text) if edit != null else DEFAULT_AMOUNT
	else:
		_checked.erase(key)
	_last_key = key
	var row: ToolFilterCheckRow = _rows.get(key) as ToolFilterCheckRow
	if row != null and row.on != on_now:
		_syncing = true
		row.on = on_now
		_syncing = false
	_changed()


func _changed() -> void:
	_refresh_summary()
	_show_text(_last_key)
	edited.emit()


func _refresh_summary() -> void:
	var lines: Array[String] = summary_lines()
	summary_label.text = NONE_TEXT if lines.is_empty() else "\n".join(lines)


func _show_text(key: String) -> void:
	if _text_label != null:
		var text: String = String(_texts.get(key, ""))
		_text_label.text = HINT_TEXT if text == "" else text


#A blank, non-integer or zero amount reads as DEFAULT_AMOUNT.
static func _amount_of(text: String) -> int:
	var clean: String = text.strip_edges().trim_prefix("+")
	if not clean.is_valid_int() or int(clean) == 0:
		return DEFAULT_AMOUNT
	return int(clean)


#Keeps digits and one leading sign.
static func _digits_only(text: String) -> String:
	var kept: String = ""
	for i: int in range(text.length()):
		var ch: String = text[i]
		if ch.is_valid_int() or (i == 0 and (ch == "+" or ch == "-")):
			kept += ch
	return kept


func _ensure_dialog() -> bool:
	if _dialog != null:
		return true
	if not is_inside_tree() or _groups.is_empty():
		return false
	_dialog = DIALOG_SCENE.instantiate() as ToolModalDialog
	_dialog.title = caption
	_dialog.cancel_text = ""
	_dialog.confirm_text = DONE_TEXT
	_dialog.show_close = true
	_dialog.box_width = 0.0
	add_child(_dialog)
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", BODY_GAP)
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(TAB_WIDTH, BODY_HEIGHT)
	for group: Dictionary in _groups:
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.name = String(group["title"])
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var box: VBoxContainer = VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override(&"separation", ROW_GAP)
		scroll.add_child(box)
		_tabs.add_child(scroll)
		_boxes.append(box)
		_built.append(false)
	_tabs.tab_changed.connect(_build_tab)
	body.add_child(_tabs)
	if _with_text:
		_text_label = Label.new()
		_text_label.name = "TextPanel"
		_text_label.theme_type_variation = &"DescriptionLabel"
		_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_text_label.custom_minimum_size = Vector2(TEXT_WIDTH, 0.0)
		_text_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		body.add_child(_text_label)
	_dialog.rows.add_child(body)
	_dialog.rows.move_child(_dialog.button_row, _dialog.rows.get_child_count() - 1)
	_build_tab(0)
	_show_text(_last_key)
	return true


func _build_tab(index: int) -> void:
	if index < 0 or index >= _boxes.size() or _built[index]:
		return
	_built[index] = true
	for opt: Dictionary in _groups[index]["options"]:
		var key: String = String(opt["key"])
		if _rows.has(key) or int(_tab_of.get(key, -1)) != index:
			continue
		_boxes[index].add_child(_make_row(key))


func _make_row(key: String) -> Control:
	var check: ToolFilterCheckRow = ToolFilterCheckRow.make_row(String(_labels[key]), _checked.has(key))
	check.name = "Row"
	check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	check.toggled.connect(_on_row_toggled.bind(key))
	if _with_text:
		check.mouse_entered.connect(_show_text.bind(key))
		check.mouse_exited.connect(func() -> void: _show_text(_last_key))
	_rows[key] = check
	if not _with_amount:
		return check
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", BODY_GAP)
	line.add_child(check)
	var edit: LineEdit = LineEdit.new()
	edit.custom_minimum_size = AMOUNT_SIZE
	edit.placeholder_text = "+%d" % DEFAULT_AMOUNT
	edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	edit.text = ("%+d" % int(_checked[key])) if _checked.has(key) else ""
	edit.text_changed.connect(_on_amount_changed.bind(key, edit))
	line.add_child(edit)
	_amount_edits[key] = edit
	return line


func _on_row_toggled(now_on: bool, key: String) -> void:
	if not _syncing:
		_set_key(key, now_on)


func _on_amount_changed(new_text: String, key: String, edit: LineEdit) -> void:
	var clean: String = _digits_only(new_text)
	if clean != new_text:
		edit.text = clean
		edit.caret_column = clean.length()
	if _checked.has(key):
		_checked[key] = _amount_of(clean)
		_last_key = key
		_changed()
	elif clean != "":
		_set_key(key, true)
