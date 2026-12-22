@tool
class_name MonsterPickList extends VBoxContainer

#A captioned list of picked entries: a dropdown of the options not yet picked with an Add button, then one row per
#entry with a red Remove button. Every removal asks first; the dialog's choice comes back through choose_remove.

signal edited

const ADD_SIZE: Vector2 = Vector2(90.0, 30.0)
const REMOVE_SIZE: Vector2 = Vector2(90.0, 26.0)
const ROW_GAP: int = 4
const REMOVE_QUESTION: String = "Remove %s from %s?"
const REMOVE_ACTIONS: Array[Array] = [["Cancel", "cancel"], ["Remove", "remove"]]

var caption: String = ""
var dropdown: ToolOptionDropdown = null
var add_button: ToolBevelButton = null
var rows_box: VBoxContainer = null
var empty_label: Label = null

var _options: Array[Dictionary] = []
var _entries: Array[String] = []
var _remove_dialog: AcceptDialog = null
var _pending: String = ""
var _enabled: bool = true


static func make(caption_text: String, empty_text: String, width: float) -> MonsterPickList:
	var list: MonsterPickList = MonsterPickList.new()
	list.caption = caption_text
	list.name = caption_text.replace(" ", "")
	list.add_theme_constant_override(&"separation", ROW_GAP)
	list.add_child(BuilderPage._label(caption_text, &"CaptionLabel"))
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override(&"separation", BuilderPage.ITEM_GAP)
	list.add_child(bar)
	list.dropdown = BuilderPage._dropdown(bar, width - ADD_SIZE.x - BuilderPage.ITEM_GAP)
	list.dropdown.option_selected.connect(list._on_option_selected)
	list.add_button = ToolBevelButton.make_tool("Add", &"blue", ADD_SIZE)
	list.add_button.name = "AddButton"
	list.add_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	list.add_button.pressed.connect(list._on_add_pressed)
	bar.add_child(list.add_button)
	list.rows_box = VBoxContainer.new()
	list.rows_box.name = "Entries"
	list.rows_box.add_theme_constant_override(&"separation", ROW_GAP)
	list.add_child(list.rows_box)
	list.empty_label = BuilderPage._label(empty_text, &"DescriptionLabel")
	list.add_child(list.empty_label)
	list._remove_dialog = AcceptDialog.new()
	list._remove_dialog.name = "RemoveDialog"
	list._remove_dialog.title = "Remove entry"
	list._remove_dialog.get_ok_button().hide()
	for pair: Array in REMOVE_ACTIONS:
		list._remove_dialog.add_button(String(pair[0]), true, String(pair[1]))
	list._remove_dialog.custom_action.connect(list.choose_remove)
	list._remove_dialog.canceled.connect(list.choose_remove.bind("cancel"))
	list.add_child(list._remove_dialog)
	list._refresh()
	return list


#{key, label} per option; a key that is already an entry stays out of the dropdown.
func set_options(opts: Array[Dictionary]) -> void:
	_options = opts.duplicate()
	_refresh()


func set_entries(list: Array[String]) -> void:
	_entries = list.duplicate()
	_refresh()


#A disabled list keeps its entries and refuses Add and Remove.
func set_enabled(on: bool) -> void:
	_enabled = on
	modulate.a = 1.0 if on else 0.5
	_refresh()


func is_enabled() -> bool:
	return _enabled


func entries() -> Array[String]:
	return _entries.duplicate()


#Adds key unless it is blank or already listed; true when added.
func add_entry(key: String) -> bool:
	var entry: String = key.strip_edges()
	if entry == "" or _entries.has(entry):
		return false
	_entries.append(entry)
	_refresh()
	edited.emit()
	return true


func request_remove(key: String) -> void:
	if not _entries.has(key):
		return
	_pending = key
	_remove_dialog.dialog_text = REMOVE_QUESTION % [label_for(key), caption.to_lower()]
	if is_inside_tree() and is_visible_in_tree():
		_remove_dialog.popup_centered()


func pending_remove() -> String:
	return _pending


#"remove" drops the pending entry; any other action keeps it.
func choose_remove(action: String) -> void:
	var key: String = _pending
	_pending = ""
	_remove_dialog.hide()
	if action == "remove" and _entries.has(key):
		_entries.erase(key)
		_refresh()
		edited.emit()


#The option label of key, or key itself when no option names it.
func label_for(key: String) -> String:
	for opt: Dictionary in _options:
		if String(opt["key"]) == key:
			return String(opt["label"])
	return key


func _refresh() -> void:
	var free_opts: Array[Dictionary] = []
	for opt: Dictionary in _options:
		if not _entries.has(String(opt["key"])):
			free_opts.append(opt)
	dropdown.options = free_opts
	var keep: bool = free_opts.any(func(opt: Dictionary) -> bool: return opt["key"] == dropdown.selected)
	if not keep:
		dropdown.selected = free_opts[0]["key"] if not free_opts.is_empty() else &""
	add_button.disabled = dropdown.selected == &"" or not _enabled
	for child: Node in rows_box.get_children():
		rows_box.remove_child(child)
		child.queue_free()
	for entry: String in _entries:
		rows_box.add_child(_entry_row(entry))
	empty_label.visible = _entries.is_empty()


func _entry_row(entry: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Entry"
	row.add_theme_constant_override(&"separation", BuilderPage.ITEM_GAP)
	var text: Label = BuilderPage._label(label_for(entry), &"DescriptionLabel")
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.clip_text = true
	row.add_child(text)
	var remove: ToolBevelButton = ToolBevelButton.make_tool("Remove", &"danger", REMOVE_SIZE)
	remove.name = "RemoveButton"
	remove.disabled = not _enabled
	remove.pressed.connect(request_remove.bind(entry))
	row.add_child(remove)
	return row


func _on_option_selected(_key: StringName) -> void:
	add_button.disabled = dropdown.selected == &"" or not _enabled


func _on_add_pressed() -> void:
	add_entry(String(dropdown.selected))
