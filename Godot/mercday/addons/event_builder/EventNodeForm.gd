@tool
class_name EventNodeForm extends VBoxContainer

#Edits one event node and the text, data and notes cells of the row it shows. rows maps a row id to its cells
#{kind, text, data, notes}; an edit writes into that dictionary and the node. The data cell is edited key by key
#and rebuilt with EventCell.format; a text that is not ASCII or holds a tab is refused and its field outlined.

signal node_edited
signal row_edited(id: StringName)
signal refused(text: String)

const MODES: Array[StringName] = [&"", &"onb"]
const LINK_FIELDS: Array[StringName] = [&"go", &"to", &"good", &"mid", &"low", &"ok", &"fail", &"scold", &"resume"]
const PICK_SIZE: Vector2 = Vector2(180.0, 24.0)
const CAPTION_W: float = 90.0
const ADD_SIZE: Vector2 = Vector2(56.0, 24.0)
const REFUSED_COLOR: Color = Color("#d04040")
const KEY_REFUSED: String = "a new key needs a name the row does not hold and no ; or = in it"
const VALUE_REFUSED: String = "a data value holds no ;"

var node: EventNode = null
var rows: Dictionary = {}
var id_pick: ToolOptionDropdown = null
var fx_edit: LineEdit = null
var only_pick: ToolOptionDropdown = null
var pos_pick: ToolOptionDropdown = null
var link_picks: Dictionary = {}
var label_edit: LineEdit = null
var cam_edit: LineEdit = null
var branches_edit: LineEdit = null
var text_edit: LineEdit = null
var notes_edit: LineEdit = null
var data_edits: Dictionary = {}
var key_edit: LineEdit = null
var value_edit: LineEdit = null
var shake_slider: ToolPixelSlider = null
var once_box: CheckBox = null
var last_box: CheckBox = null
var kind_label: Label = null
var labels: Array[StringName] = []


func show_node(shown: EventNode, sheet_rows: Dictionary, script_labels: Array[StringName]) -> void:
	node = shown
	rows = sheet_rows
	labels = script_labels
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	link_picks.clear()
	data_edits.clear()
	text_edit = null
	notes_edit = null
	pos_pick = null
	shake_slider = null
	kind_label = null
	key_edit = null
	value_edit = null
	if node == null:
		return
	id_pick = _pick("Row", _keys(_blank_first(_row_ids()), node.id), node.id, _on_id)
	label_edit = _edit("Label", String(node.label), func(t: String) -> void: _set_node(&"label", StringName(t)))
	fx_edit = _edit("Fx", String(node.fx), func(t: String) -> void: _set_node(&"fx", StringName(t)))
	only_pick = _pick("Only", _keys(MODES, node.only), node.only, func(k: StringName) -> void: _set_node(&"only", k))
	for field: StringName in LINK_FIELDS:
		var value: StringName = node.get(field)
		link_picks[field] = _pick(String(field).capitalize(), _keys(_blank_first(labels), value), value,
			func(k: StringName) -> void: _set_node(field, k))
	cam_edit = _edit("Cam", String(node.cam), func(t: String) -> void: _set_node(&"cam", StringName(t)))
	branches_edit = _edit("Branches", EventCell.format(node.branches), _on_branches)
	once_box = _check("Once", node.once, func(on: bool) -> void: _set_node(&"once", on))
	last_box = _check("Last", node.last, func(on: bool) -> void: _set_node(&"last", on))
	_row_fields()


func row() -> Dictionary:
	return rows.get(String(node.id), {}) as Dictionary if node != null else {}


#The data cell of the shown row from its key fields, keys in sheet order.
func data_cell() -> String:
	var d: Dictionary = EventCell.parse(String(row().get("data", "")))
	d["pos"] = String(pos_pick.selected)
	d["shake"] = int(shake_slider.value)
	for key: String in data_edits:
		d[key] = (data_edits[key] as LineEdit).text
	return EventCell.format(d, EventDevPanel.DEFAULTS)


static func ascii_ok(text: String) -> bool:
	for i: int in range(text.length()):
		var code: int = text.unicode_at(i)
		if code > 127 or code == 9 or code == 10 or code == 13:
			return false
	return true


func _row_fields() -> void:
	kind_label = Label.new()
	add_child(kind_label)
	var cells: Dictionary = row()
	kind_label.text = "Row kind: %s" % String(cells.get("kind", "none"))
	if cells.is_empty():
		return
	text_edit = _edit("Text", String(cells.get("text", "")), func(t: String) -> void: _set_cell("text", t))
	notes_edit = _edit("Notes", String(cells.get("notes", "")), func(t: String) -> void: _set_cell("notes", t))
	var data: Dictionary = EventCell.parse(String(cells.get("data", "")))
	var pos: StringName = StringName(String(data.get("pos", EventDevPanel.DEFAULTS["pos"])))
	var pos_keys: Array[StringName] = []
	pos_keys.append_array(EventDevPanel.NAMED)
	pos_keys.append_array(CardPlacement.ANCHORS)
	pos_pick = _pick("Pos", _keys(pos_keys, pos), pos, func(_k: StringName) -> void: _set_cell("data", data_cell()))
	var line: HBoxContainer = _line("Shake")
	shake_slider = ToolPixelSlider.make(0.0, float(ScreenShake.MAX_LEVEL), 1.0)
	shake_slider.set_value_silent(float(String(data.get("shake", "0")).to_int()))
	shake_slider.value_changed.connect(func(_v: float) -> void: _set_cell("data", data_cell()))
	line.add_child(shake_slider)
	for key: Variant in data:
		if EventDevPanel.DEFAULTS.has(key):
			continue
		data_edits[String(key)] = _entry(_line(String(key)), String(data[key]),
			func(_t: String) -> void: _set_cell("data", data_cell()), ";")
	var adder: HBoxContainer = _line("New key")
	key_edit = _entry(adder, "")
	value_edit = _entry(adder, "")
	var add: ToolBevelButton = ToolBevelButton.make_tool("Add", &"blue", ADD_SIZE)
	add.pressed.connect(add_key)
	adder.add_child(add)


#Adds the typed key and value to the data cell of the shown row and shows the row again with its field.
func add_key() -> void:
	var key: String = key_edit.text.strip_edges()
	var value: String = value_edit.text.strip_edges()
	if key == "" or EventDevPanel.DEFAULTS.has(key) or data_edits.has(key) or (key + value).contains(";") or key.contains("="):
		refused.emit(KEY_REFUSED)
		return
	var d: Dictionary = EventCell.parse(data_cell())
	d[key] = value
	_set_cell("data", EventCell.format(d, EventDevPanel.DEFAULTS))
	show_node(node, rows, labels)


func _blank_first(names: Array[StringName]) -> Array[StringName]:
	var out: Array[StringName] = [&""]
	out.append_array(names)
	return out


func _row_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: Variant in rows:
		out.append(StringName(str(id)))
	return out


func _keys(names: Array[StringName], current: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var all: Array[StringName] = names.duplicate()
	if not all.has(current):
		all.append(current)
	for key: StringName in all:
		out.append({"key": key, "label": String(key) if key != &"" else "(none)"})
	return out


func _line(caption: String) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	var label: Label = Label.new()
	label.text = caption
	label.custom_minimum_size.x = CAPTION_W
	line.add_child(label)
	add_child(line)
	return line


func _pick(caption: String, options: Array[Dictionary], current: StringName, on_pick: Callable) -> ToolOptionDropdown:
	var dropdown: ToolOptionDropdown = ToolOptionDropdown.make_tool(PICK_SIZE)
	dropdown.label = caption
	dropdown.options = options
	dropdown.selected = current
	dropdown.option_selected.connect(on_pick)
	add_child(dropdown)
	return dropdown


func _edit(caption: String, text: String, on_text: Callable) -> LineEdit:
	return _entry(_line(caption), text, on_text)


#An ASCII guarded field that also refuses the characters in barred; on_text gets each accepted text.
func _entry(line: HBoxContainer, text: String, on_text: Callable = Callable(), barred: String = "") -> LineEdit:
	var edit: LineEdit = LineEdit.new()
	edit.text = text
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.set_meta(&"good", text)
	edit.text_changed.connect(func(t: String) -> void: _on_text(edit, t, on_text, barred))
	line.add_child(edit)
	return edit


func _check(caption: String, on: bool, on_toggle: Callable) -> CheckBox:
	var box: CheckBox = CheckBox.new()
	box.text = caption
	box.button_pressed = on
	box.toggled.connect(on_toggle)
	add_child(box)
	return box


func _on_text(edit: LineEdit, text: String, on_text: Callable, barred: String) -> void:
	var bad: bool = false
	for c: String in barred:
		bad = bad or text.contains(c)
	if bad or not ascii_ok(text):
		edit.text = String(edit.get_meta(&"good", ""))
		var outline: StyleBoxFlat = StyleBoxFlat.new()
		outline.draw_center = false
		outline.set_border_width_all(2)
		outline.border_color = REFUSED_COLOR
		edit.add_theme_stylebox_override(&"normal", outline)
		refused.emit(VALUE_REFUSED if bad else "only ASCII characters without tabs fit a sheet cell")
		return
	edit.remove_theme_stylebox_override(&"normal")
	edit.set_meta(&"good", text)
	if on_text.is_valid():
		on_text.call(text)


func _on_id(id: StringName) -> void:
	_set_node(&"id", id)
	show_node.call_deferred(node, rows, labels)


func _on_branches(text: String) -> void:
	var branches: Dictionary = {}
	var parsed: Dictionary = EventCell.parse(text)
	for choice: Variant in parsed:
		branches[choice] = StringName(str(parsed[choice]))
	_set_node(&"branches", branches)


func _set_node(field: StringName, value: Variant) -> void:
	if node == null:
		return
	node.set(field, value)
	node_edited.emit()


func _set_cell(column: String, value: String) -> void:
	var cells: Dictionary = row()
	if cells.is_empty():
		return
	cells[column] = value
	row_edited.emit(node.id)
