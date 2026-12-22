@tool
class_name MonsterReviewPage extends BuilderPage

#The validator's messages, plain notes, a preview of the row in play and the row Confirm writes. Confirm stays off
#while any message is listed; notes never block it. Keep loaded values accepts the cells a loaded row could not keep.

const WRITE_NEW: String = "Write: new row"
const WRITE_REPLACE: String = "Write: replace row %s"
const WRITE_RENAMED: String = "Write: new row %s; row %s stays"
const NO_PROBLEMS: String = "The row passes every sheet check."
const CELL_LINE: String = "%s: %s"
const ACCEPT_SIZE: Vector2 = Vector2(180.0, 30.0)

var problems_label: Label = null
var notes_label: Label = null
var preview_label: Label = null
var row_label: Label = null
var accept_button: ToolBevelButton = null

var _problems: Array[String] = []
var _draft: MonsterDraft = null


func _init() -> void:
	page_title = "Review"
	summary = "The sheet checks, notes, a preview and the full row. Confirm writes it to Monsters.tsv."


func _build() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", ROW_GAP)
	scroll.add_child(column)
	column.add_child(_label("Checks", &"HeadingLabel"))
	problems_label = _label(NO_PROBLEMS, &"")
	problems_label.name = "Problems"
	problems_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problems_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(problems_label)
	accept_button = ToolBevelButton.make_tool("Keep loaded values", &"neutral", ACCEPT_SIZE)
	accept_button.name = "AcceptLoadButton"
	accept_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	accept_button.visible = false
	accept_button.pressed.connect(accept_load_notes)
	column.add_child(accept_button)
	notes_label = _wrapped_label("Notes")
	column.add_child(notes_label)
	column.add_child(_label("Preview", &"HeadingLabel"))
	preview_label = _wrapped_label("Preview")
	column.add_child(preview_label)
	column.add_child(_label("Row", &"HeadingLabel"))
	row_label = _label("", &"")
	row_label.name = "Row"
	row_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(row_label)


func is_complete() -> bool:
	return _problems.is_empty()


func load_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	_draft = draft
	_problems = MonsterBuilderData.problems(draft)
	accept_button.visible = not draft.open_load_notes().is_empty()
	problems_label.text = NO_PROBLEMS if _problems.is_empty() else "\n".join(_problems)
	problems_label.theme_type_variation = &"" if _problems.is_empty() else &"StrongLabel"
	var notes: Array[String] = MonsterBuilderData.notes(draft)
	notes_label.text = "\n".join(notes)
	notes_label.visible = not notes.is_empty()
	preview_label.text = "\n".join(MonsterPreview.lines(draft, MonsterBuilderData.action_rows()))
	row_label.text = review_text(draft)


func _wrapped_label(node_name: String) -> Label:
	var label: Label = _label("", &"")
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func accept_load_notes() -> void:
	if _draft == null:
		return
	_draft.load_notes = []
	load_draft(_draft)
	notify_changed()


#The write line, a blank line, then one "Column: cell" line per sheet column in sheet order.
static func review_text(draft: MonsterDraft) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append(write_line(draft))
	lines.append("")
	var cells: Dictionary = draft.cells()
	for column: String in MonsterSheet.COLUMNS:
		lines.append(CELL_LINE % [column, String(cells.get(column, ""))])
	return "\n".join(lines)


static func write_line(draft: MonsterDraft) -> String:
	var title: String = draft.monster_name.strip_edges()
	var source: String = draft.source_name
	if source == "" or MonsterBuilderData.row(source).is_empty():
		return WRITE_NEW
	if title.to_lower() == source.to_lower():
		return WRITE_REPLACE % source
	return WRITE_RENAMED % [title, source]
