@tool
class_name StepNode extends VBoxContainer

#One step of the step tree: a fixed-grid module row, the success and failure slots that hold child nodes, and the ghost
#"+" rows for its open branch points. Every edit happens in the details column.
#StepTree pools one node per step index and re-parents it on every rebuild; every signal carries the step index.

signal plus_pressed(index: int, where: String)
signal selected(index: int)
signal double_clicked(index: int)
signal collapse_toggled(index: int, collapsed: bool)
signal dropped(from_index: int, index: int, where: String)

#A slot box that takes a dropped step as a child under its outcome.
class Slot extends VBoxContainer:
	var node: StepNode = null
	var outcome: String = ""

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		StepNode.clear_line()
		return node.accepts(data)

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		node.drop(data, outcome)


#The drop line over the module row, at the half a dragged step would land on.
class DropEdge extends Control:
	var node: StepNode = null

	func _draw() -> void:
		if node == null or node.drop_half == "":
			return
		var y: float = 0.0 if node.drop_half == "before" else size.y - StepNode.EDGE_WIDTH
		draw_rect(Rect2(0.0, y, size.x, StepNode.EDGE_WIDTH), ListRow.PICKED_EDGE)


const ROW_HEIGHT: float = ToolListRow.ROW_HEIGHT
const ITEM_GAP: int = 4
const CARET_WIDTH: float = 16.0
const HANDLE_WIDTH: float = 16.0
const ID_WIDTH: float = 56.0
const BADGE_WIDTH: float = 32.0
const KIND_WIDTH: float = 48.0
const NAME_MIN: float = 60.0
const GHOST_MIN: float = 120.0
const GHOST_ALPHA: float = 0.6
#BevelButton has no ghost kind; neutral is the flat grey one.
const GHOST_KIND: StringName = &"neutral"
const EDGE_WIDTH: float = 2.0
const TAG_GAP: String = "  "
const OK_COLOR: Color = Color(0.35, 0.75, 0.4)
const FAIL_COLOR: Color = Color(0.85, 0.35, 0.35)
const ORPHAN_COLOR: Color = Color(0.9, 0.55, 0.2)
const OK_CAPTION: String = "IF %s SUCCEEDS"
const FAIL_CAPTION: String = "IF %s FAILS"
const OK_FOOT: String = "+ another if %s succeeds"
const FAIL_FOOT: String = "+ another if %s fails"
const OK_GHOST: String = "+ if %s succeeds"
const FAIL_GHOST: String = "+ if %s fails"
const SPINE_TEXT: String = "+ step"
const FAIL_TIP: String = "fail: the contract fails if this step fails"
const ROLE_TIP: String = "role: %s"
const REWARD_TIP: String = "reward: %s"
const TIME_TIP: String = "time: %d min"
const UNSAVORY_TIP: String = "unsavory: %d%%"
const UNSAVORY_TAG: String = "unsavory %d%%"
const CAP_TIP: String = "%d steps max"
const PAYLOAD_KEY: String = "step_index"

#The one node showing a drop line, so a hover anywhere else can clear it.
static var _lined: StepNode = null

var index: int = -1
#"before" or "after" while a dragged step hovers the upper or lower half of the module row, else "".
var drop_half: String = ""
var connector: ConnectorLine = null
var header: HBoxContainer = null
var caret: ToolIconRect = null
var handle: ToolIconRect = null
var id_label: Label = null
var badge_label: Label = null
var kind_label: Label = null
var name_label: Label = null
var orphan_label: Label = null
var tags_label: Label = null
var ok_slot: Slot = null
var fail_slot: Slot = null
var _row: ToolListRow = null
var _grid: HBoxContainer = null
var _edge: DropEdge = null
var _plus: Dictionary = {}
var _ghost_labels: Dictionary = {}
var _ghost_lines: Dictionary = {}
var _ghost_indents: Dictionary = {}
var _captions: Dictionary = {}
var _indents: Dictionary = {}
var _children_boxes: Dictionary = {}
var _depth: int = 0
var _collapsed: bool = false


func _init() -> void:
	ToolIcons.prime()
	add_theme_constant_override(&"separation", 2)
	header = _line(self)
	header.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	connector = ConnectorLine.new()
	header.add_child(connector)
	_row = ToolListRow.make_row()
	_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.focus_mode = Control.FOCUS_NONE
	#Selecting rebuilds the tree, which drops the mouse focus; on release no drag can still be starting.
	_row.pressed.connect(func() -> void: selected.emit(index))
	_row.gui_input.connect(_on_row_input)
	_row.mouse_exited.connect(_set_half.bind(""))
	_row.set_drag_forwarding(_row_drag, _can_drop_data, _drop_data)
	header.add_child(_row)
	_grid = _grid_in(_row)
	caret = _icon(_cell(_grid, CARET_WIDTH), "caret_down")
	caret.gui_input.connect(_on_caret_input)
	#"grab" is a cursor sheet id, not an icon cell; "bars" is the closest atlas glyph for a drag handle.
	handle = _icon(_cell(_grid, HANDLE_WIDTH), "bars")
	handle.mouse_default_cursor_shape = Control.CURSOR_DRAG
	id_label = _label(_grid, ID_WIDTH)
	id_label.clip_text = true
	id_label.mouse_filter = Control.MOUSE_FILTER_PASS
	badge_label = _label(_grid, BADGE_WIDTH)
	kind_label = _label(_grid, KIND_WIDTH)
	name_label = _label(_grid, NAME_MIN)
	name_label.clip_text = true
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	orphan_label = _label(_grid, 0.0)
	orphan_label.add_theme_color_override(&"font_color", ORPHAN_COLOR)
	tags_label = _label(_grid, 0.0)
	tags_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tags_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_edge = DropEdge.new()
	_edge.node = self
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_edge)
	_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ok_slot = _slot("success", OK_COLOR, "slot_ok")
	_plus["ok"] = _ghost_line("ok")
	fail_slot = _slot("failure", FAIL_COLOR, "slot_fail")
	_plus["fail"] = _ghost_line("fail")
	_plus["spine"] = _ghost_line("spine")
	(_plus["ok"] as Control).set_drag_forwarding(Callable(), _can_drop_plus, _drop_on_plus.bind("success"))
	(_plus["fail"] as Control).set_drag_forwarding(Callable(), _can_drop_plus, _drop_on_plus.bind("failure"))


#view: {"id", "kind", "name_key", "name_options", "fail", "role", "reward", "time", "unsavory", "orphan_text"}; record from
#TimelineLayout.build. StepTree then calls set_lead with the widest lead_need so the later columns line up.
func show_step(view: Dictionary, record: Dictionary, is_selected: bool, collapsed: bool, at_cap: bool) -> void:
	index = int(record.get("index", -1))
	_collapsed = collapsed
	var id: String = String(view.get("id", ""))
	var final: bool = bool(record.get("final", false))
	var fail: bool = bool(view.get("fail", false))
	var ok_children: Array = record.get("ok_children", [])
	var fail_children: Array = record.get("fail_children", [])
	_depth = int(record.get("depth", 0))
	connector.set_line(_depth, bool(record.get("last_in_slot", false)), bool(record.get("rejoin", false)))
	caret.visible = not ok_children.is_empty() or not fail_children.is_empty()
	caret.set_id("caret_right" if collapsed else "caret_down")
	_row.selected = is_selected
	id_label.text = id
	id_label.tooltip_text = id
	id_label.theme_type_variation = &"CaptionLabel" if is_selected else &"DescriptionLabel"
	badge_label.text = "#%d" % int(record.get("badge", index + 1))
	kind_label.text = String(view.get("kind", "check"))
	name_label.text = _name_text(view)
	name_label.tooltip_text = name_label.text
	var orphan_text: String = String(view.get("orphan_text", ""))
	orphan_label.text = orphan_text
	orphan_label.visible = orphan_text != ""
	tags_label.text = _tags(view)
	tags_label.tooltip_text = _tag_tip(view)
	set_lead(lead_need())
	var child_depth: int = mini(int(record.get("raw_depth", _depth)) + 1, TimelineLayout.DEPTH_CAP)
	var caption_indent: float = float(child_depth * TimelineLayout.INDENT)
	var open: Dictionary = {
		"ok": not final and ok_children.is_empty(),
		"fail": not final and not fail and fail_children.is_empty(),
		"spine": int(record.get("parent", -1)) < 0 and not final,
	}
	for where: String in open:
		(_plus[where] as Control).visible = open[where]
		(_ghost_lines[where] as Control).visible = open[where]
		var indent: float = float(_depth * TimelineLayout.INDENT) if where == "spine" else caption_indent
		(_ghost_indents[where] as Control).custom_minimum_size = Vector2(indent, 0.0)
	(_ghost_labels["ok"] as Label).text = OK_GHOST % id
	(_ghost_labels["fail"] as Label).text = FAIL_GHOST % id
	(_ghost_labels["spine"] as Label).text = SPINE_TEXT
	for outcome: String in TimelineGrammar.OUTCOMES:
		var box: Slot = slot(outcome)
		var filled: bool = not (ok_children if outcome == "success" else fail_children).is_empty()
		box.visible = filled and not collapsed and not final
		(_captions[outcome] as Label).text = (OK_CAPTION if outcome == "success" else FAIL_CAPTION) % id
		for spacer: Variant in _indents[outcome]:
			(spacer as Control).custom_minimum_size = Vector2(caption_indent, 0.0)
		var foot: String = "slot_ok" if outcome == "success" else "slot_fail"
		(_ghost_labels[foot] as Label).text = (OK_FOOT if outcome == "success" else FAIL_FOOT) % id
	for where: String in _plus:
		var ghost: BevelButton = _plus[where]
		var label: Label = _ghost_labels[where]
		ghost.disabled = at_cap
		ghost.tooltip_text = CAP_TIP % TimelineGrammar.MAX_STEPS if at_cap else label.text
		label.modulate.a = BevelButton.DISABLED_TEXT_ALPHA if at_cap else 1.0


#The indent plus the id text this row needs before the badge column; a long id clips at ID_WIDTH.
func lead_need() -> float:
	var font: Font = id_label.get_theme_font(&"font")
	var font_size: int = id_label.get_theme_font_size(&"font_size")
	var text_width: float = ceilf(font.get_string_size(id_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x)
	text_width += id_label.get_theme_stylebox(&"normal").get_minimum_size().x
	return float(_depth * TimelineLayout.INDENT) + minf(text_width, ID_WIDTH)


#Sizes the id column so the badge starts at lead past the tree's left edge, whatever this row's depth.
func set_lead(lead: float) -> void:
	id_label.custom_minimum_size.x = maxf(lead - float(_depth * TimelineLayout.INDENT), 0.0)
	_row.custom_minimum_size = Vector2(_grid.get_combined_minimum_size().x + GuiStyle.ROW_MARGIN * 2.0, ROW_HEIGHT)


func row() -> ToolListRow:
	return _row


func tags_text() -> String:
	return tags_label.text


#The kind toggles moved to the details column; kept so old callers get null instead of an error.
func kind_button(_kind: String) -> BevelButton:
	return null


#where: "ok", "fail", "slot_ok", "slot_fail" or "spine".
func plus_button(where: String) -> BevelButton:
	return _plus.get(where) as BevelButton


#outcome: "success" or "failure".
func slot(outcome: String) -> Slot:
	return ok_slot if outcome == "success" else fail_slot


#The box StepTree fills with the child nodes of outcome.
func children_box(outcome: String) -> VBoxContainer:
	return _children_boxes[outcome] as VBoxContainer


func is_collapsed() -> bool:
	return _collapsed


func accepts(data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).has(PAYLOAD_KEY) and int(data[PAYLOAD_KEY]) != index


func drop(data: Variant, where: String) -> void:
	clear_line()
	if accepts(data):
		dropped.emit(int(data[PAYLOAD_KEY]), index, where)


static func clear_line() -> void:
	if is_instance_valid(_lined):
		_lined._set_half("")
	_lined = null


#A drop on the module lands before this node in its upper half, after it in its lower half.
func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	var ok: bool = accepts(data)
	_set_half(_half(at_position) if ok else "")
	return ok


func _drop_data(at_position: Vector2, data: Variant) -> void:
	drop(data, _half(at_position))


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_set_half("")


static func _half(at_position: Vector2) -> String:
	return "before" if at_position.y < ROW_HEIGHT * 0.5 else "after"


func _set_half(half: String) -> void:
	if half != "":
		if is_instance_valid(_lined) and _lined != self:
			_lined._set_half("")
		_lined = self
	if half == drop_half:
		return
	drop_half = half
	_edge.queue_redraw()


func _can_drop_plus(_at_position: Vector2, data: Variant) -> bool:
	clear_line()
	return accepts(data)


func _drop_on_plus(_at_position: Vector2, data: Variant, where: String) -> void:
	drop(data, where)


func _row_drag(_at_position: Vector2) -> Variant:
	if index < 0:
		return null
	#A preview is only legal inside a real drag; tests call this directly.
	if is_inside_tree() and get_viewport().gui_is_dragging():
		var preview: Label = Label.new()
		preview.text = "%s %s" % [id_label.text, name_label.text]
		set_drag_preview(preview)
	return {PAYLOAD_KEY: index}


func _on_row_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.double_click and click.button_index == MOUSE_BUTTON_LEFT:
		double_clicked.emit(index)


func _on_caret_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and caret.visible:
		caret.accept_event()
		collapse_toggled.emit(index, not _collapsed)


static func _name_text(view: Dictionary) -> String:
	var key: StringName = StringName(view.get("name_key", &""))
	for opt: Variant in view.get("name_options", []):
		var entry: Dictionary = opt
		if StringName(entry.get("key", &"")) == key:
			return String(entry.get("label", ""))
	return String(key)


static func _tags(view: Dictionary) -> String:
	var words: PackedStringArray = PackedStringArray()
	if bool(view.get("fail", false)):
		words.append("fail")
	if String(view.get("role", "")) != "":
		words.append("role")
	if String(view.get("reward", "")) != "":
		words.append("reward")
	if int(view.get("time", 0)) > 0:
		words.append("time")
	if int(view.get("unsavory", 0)) > 0:
		words.append(UNSAVORY_TAG % int(view["unsavory"]))
	return TAG_GAP.join(words)


static func _tag_tip(view: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray()
	if bool(view.get("fail", false)):
		lines.append(FAIL_TIP)
	if String(view.get("role", "")) != "":
		lines.append(ROLE_TIP % String(view["role"]))
	if String(view.get("reward", "")) != "":
		lines.append(REWARD_TIP % String(view["reward"]))
	if int(view.get("time", 0)) > 0:
		lines.append(TIME_TIP % int(view["time"]))
	if int(view.get("unsavory", 0)) > 0:
		lines.append(UNSAVORY_TIP % int(view["unsavory"]))
	return "\n".join(lines)


func _slot(outcome: String, color: Color, foot_where: String) -> Slot:
	var box: Slot = Slot.new()
	box.node = self
	box.outcome = outcome
	box.add_theme_constant_override(&"separation", 2)
	add_child(box)
	var caption_row: HBoxContainer = _line(box)
	var caption: Label = Label.new()
	caption.theme_type_variation = &"CaptionLabel"
	caption.add_theme_color_override(&"font_color", color)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var spacer: Control = Control.new()
	caption_row.add_child(spacer)
	caption_row.add_child(caption)
	var children: VBoxContainer = VBoxContainer.new()
	children.add_theme_constant_override(&"separation", 2)
	box.add_child(children)
	var foot_row: HBoxContainer = _line(box)
	var foot_spacer: Control = Control.new()
	foot_row.add_child(foot_spacer)
	var foot: BevelButton = _ghost(foot_row, foot_where)
	foot.set_drag_forwarding(Callable(), _can_drop_plus, _drop_on_plus.bind(outcome))
	_plus[foot_where] = foot
	_captions[outcome] = caption
	_indents[outcome] = [spacer, foot_spacer]
	_children_boxes[outcome] = children
	box.visible = false
	return box


func _line(parent: Control) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", ITEM_GAP)
	parent.add_child(line)
	return line


#One ghost on its own line: an indent spacer, then the ghost, so its x follows the same rule as a module row.
func _ghost_line(where: String) -> BevelButton:
	var line: HBoxContainer = _line(self)
	var spacer: Control = Control.new()
	line.add_child(spacer)
	_ghost_lines[where] = line
	_ghost_indents[where] = spacer
	return _ghost(line, where)


#The module grid laid over a row: children only paint, the row takes the clicks, drags and drops.
func _grid_in(host: Control) -> HBoxContainer:
	var grid: HBoxContainer = HBoxContainer.new()
	grid.add_theme_constant_override(&"separation", ITEM_GAP)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(grid)
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.offset_left = GuiStyle.ROW_MARGIN
	grid.offset_right = -GuiStyle.ROW_MARGIN
	return grid


#A fixed-width grid column; an icon inside keeps it from following the icon's own size.
func _cell(grid: HBoxContainer, width: float) -> Control:
	var cell: Control = Control.new()
	cell.custom_minimum_size = Vector2(width, 0.0)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_child(cell)
	return cell


func _icon(cell: Control, id: String) -> ToolIconRect:
	var icon: ToolIconRect = ToolIconRect.new()
	icon.set_id(id)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.add_child(icon)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return icon


func _label(grid: HBoxContainer, width: float) -> Label:
	var label: Label = Label.new()
	label.theme_type_variation = &"DescriptionLabel"
	label.custom_minimum_size = Vector2(width, 0.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_child(label)
	return label


#A faded module-height row on the module grid: the "+" lines up with the handle column.
func _ghost(parent: Control, where: String) -> BevelButton:
	var ghost: ToolListRow = ToolListRow.make_row()
	ghost.kind = GHOST_KIND
	ghost.modulate.a = GHOST_ALPHA
	ghost.custom_minimum_size = Vector2(GHOST_MIN, ROW_HEIGHT)
	ghost.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ghost.pressed.connect(func() -> void: plus_pressed.emit(index, where))
	var grid: HBoxContainer = _grid_in(ghost)
	_cell(grid, CARET_WIDTH)
	var label: Label = _label(grid, 0.0)
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ghost_labels[where] = label
	parent.add_child(ghost)
	return ghost
