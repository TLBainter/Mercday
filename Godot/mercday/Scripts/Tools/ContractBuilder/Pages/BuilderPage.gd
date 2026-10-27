@tool
class_name BuilderPage extends Control

#One page of the Contract Builder. The shell enables Next while is_complete() is true, calls load_draft
#when the page shows and store_draft when it leaves, and autosaves when the page calls notify_changed after an edit.

signal changed

const CAPTION_WIDTH: float = 150.0
const ROW_HEIGHT: float = 30.0
const ROW_GAP: int = 10
const ITEM_GAP: int = 8
const TEXT_WIDTH: float = 260.0
const RADIO_SIZE: Vector2 = Vector2(150.0, 30.0)

var page_title: String = ""
var summary: String = ""
var body: VBoxContainer = null


func _ready() -> void:
	body = VBoxContainer.new()
	body.name = "Body"
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_theme_constant_override(&"separation", 8)
	add_child(body)
	body.add_child(_label(page_title, &"HeadingLabel"))
	var line: Label = _label(summary, &"DescriptionLabel")
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(line)
	_build()


#Subclasses add their controls to body here.
func _build() -> void:
	pass


func is_complete() -> bool:
	return true


func load_draft(_draft: ContractDraft) -> void:
	pass


func store_draft(_draft: ContractDraft) -> void:
	pass


func notify_changed() -> void:
	changed.emit()


static func _label(text: String, variation: StringName) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	return label


#A hidden panel of rows under parent; the page shows it when its choice is picked.
static func _panel(parent: VBoxContainer, title: String) -> VBoxContainer:
	var panel: VBoxContainer = VBoxContainer.new()
	panel.name = title
	panel.add_theme_constant_override(&"separation", ROW_GAP)
	panel.visible = false
	parent.add_child(panel)
	return panel


static func _row(parent: VBoxContainer, caption: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", ITEM_GAP)
	parent.add_child(row)
	var label: Label = _label(caption, &"CaptionLabel")
	label.custom_minimum_size = Vector2(CAPTION_WIDTH, ROW_HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(label)
	return row


static func _edit(parent: Control, width: float, hint: String) -> LineEdit:
	var edit: LineEdit = LineEdit.new()
	edit.custom_minimum_size = Vector2(width, ROW_HEIGHT)
	edit.placeholder_text = hint
	edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(edit)
	return edit


static func _radio(row: HBoxContainer, text: String, group: ButtonGroup) -> BevelButton:
	var radio: BevelButton = ToolBevelButton.make_radio(text, group, RADIO_SIZE)
	row.add_child(radio)
	return radio


#fill widens the dropdown and its toggle over the rest of the row.
static func _dropdown(row: HBoxContainer, width: float = TEXT_WIDTH, fill: bool = false) -> ToolOptionDropdown:
	var dropdown: ToolOptionDropdown = ToolOptionDropdown.make_tool(Vector2(width, ROW_HEIGHT))
	if fill:
		(dropdown.get_node(^"Toggle") as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dropdown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(dropdown)
	return dropdown


#A whole-number range over low..high with both thumbs at the ends.
static func _dual_slider(row: HBoxContainer, low: int, high: int, width: float, handler: Callable) -> ToolDualSlider:
	var slider: ToolDualSlider = ToolDualSlider.make(float(low), float(high), 1.0,
		Vector2(width, ToolPixelSlider.MAKE_SIZE.y), Control.SIZE_SHRINK_BEGIN)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.set_range_silent(float(low), float(high))
	slider.range_changed.connect(handler)
	row.add_child(slider)
	return slider


#Drops the characters the rule refuses and keeps the caret after the same typed character.
static func _filter_edit(edit: LineEdit, new_text: String, digits_only: bool) -> String:
	var kept: String = ContractDraft.keep_chars(new_text, digits_only)
	if kept == new_text:
		return new_text
	var caret: int = edit.caret_column
	var before: String = new_text.left(caret)
	edit.text = kept
	edit.caret_column = caret - (before.length() - ContractDraft.keep_chars(before, digits_only).length())
	return kept
