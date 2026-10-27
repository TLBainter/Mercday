@tool
class_name ContractListPanel extends PanelContainer

#Read-only Contracts.tsv rows in a framed panel: sort and Descending on top, one ContractModule per row, and the
#Contract Type legend under the list. A click on a module with a name emits contract_picked.

signal contract_picked(title: String)

const PANEL_WIDTH: float = 460.0
const TITLE: String = "Existing contracts"
const SORT_WIDTH: float = 180.0
const BAR_GAP: int = 8
const MODULE_GAP: int = 6
const LEGEND_SWATCH: Vector2 = Vector2(10.0, 10.0)
const SUMMARY_LABELS: Dictionary = {"name": "Name", "level": "Avg Level", "difficulty": "Avg Difficulty",
	"issuer_type": "Issuer Type", "type": "Contract Type"}
const DESC_TEXT: String = "Descending"

var sort_dropdown: ToolOptionDropdown = null
var desc_row: ToolFilterCheckRow = null
var scroll: ScrollContainer = null
var box: VBoxContainer = null
var legend: HFlowContainer = null
var sort_key: String = "name"
var descending: bool = false
#The contract the last refresh framed; a re-sort frames it again.
var _selected: StringName = &""


func _init() -> void:
	name = "ListPanel"
	theme_type_variation = &"InsetPanel"
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", BuilderPage.ITEM_GAP)
	add_child(column)
	column.add_child(_label(TITLE, &"CaptionLabel"))
	var sort_row: HBoxContainer = HBoxContainer.new()
	sort_row.add_theme_constant_override(&"separation", BuilderPage.ITEM_GAP)
	column.add_child(sort_row)
	sort_dropdown = ToolOptionDropdown.make_tool(Vector2(SORT_WIDTH, BuilderPage.ROW_HEIGHT))
	sort_row.add_child(sort_dropdown)
	var opts: Array[Dictionary] = []
	for key: String in ContractBuilderData.SUMMARY_KEYS:
		opts.append({"key": StringName(key), "label": String(SUMMARY_LABELS[key])})
	sort_dropdown.options = opts
	sort_dropdown.selected = StringName(sort_key)
	sort_dropdown.option_selected.connect(_on_sort)
	desc_row = ToolFilterCheckRow.make_row(DESC_TEXT, false)
	desc_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	desc_row.toggled.connect(_on_desc)
	sort_row.add_child(desc_row)
	scroll = ScrollContainer.new()
	scroll.name = "ListScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var pad: MarginContainer = MarginContainer.new()
	pad.name = "ListPad"
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override(&"margin_right", BAR_GAP)
	scroll.add_child(pad)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", MODULE_GAP)
	pad.add_child(box)
	legend = HFlowContainer.new()
	legend.add_theme_constant_override(&"h_separation", BuilderPage.ITEM_GAP)
	column.add_child(legend)
	for kind: String in ContractModule.TYPE_COLORS:
		legend.add_child(_legend_entry(kind, ContractModule.type_color(kind)))


#Shows the sorted rows with the module named selected framed. Modules are reused in place, so a re-sort keeps the
#nodes and only the rows past the summary count are freed.
func refresh(selected: StringName) -> void:
	_selected = selected
	var summaries: Array[Dictionary] = ContractBuilderData.sorted_summaries(sort_key, descending)
	while box.get_child_count() > summaries.size():
		var spare: Node = box.get_child(box.get_child_count() - 1)
		box.remove_child(spare)
		spare.queue_free()
	for i: int in range(summaries.size()):
		var module: ContractModule = null
		if i < box.get_child_count():
			module = box.get_child(i) as ContractModule
		else:
			module = ContractModule.make_module()
			module.pressed.connect(_on_module_pressed.bind(module))
			box.add_child(module)
		module.show_summary(summaries[i])
		module.selected = module.summary_name() != "" and StringName(module.summary_name()) == selected


#Frames the module named picked and no other.
func frame(picked: StringName) -> void:
	for child: Node in box.get_children():
		var other: ContractModule = child as ContractModule
		other.selected = other.summary_name() != "" and StringName(other.summary_name()) == picked


static func _label(text: String, variation: StringName) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	return label


static func _legend_entry(text: String, tint: Color) -> HBoxContainer:
	var entry: HBoxContainer = HBoxContainer.new()
	entry.add_theme_constant_override(&"separation", MODULE_GAP)
	var swatch: ColorRect = ColorRect.new()
	swatch.color = tint
	swatch.custom_minimum_size = LEGEND_SWATCH
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	entry.add_child(swatch)
	entry.add_child(_label(text, &"DescriptionLabel"))
	return entry


func _on_sort(key: StringName) -> void:
	sort_key = String(key)
	refresh(_selected)


func _on_desc(now_on: bool) -> void:
	descending = now_on
	refresh(_selected)


func _on_module_pressed(module: ContractModule) -> void:
	if module.summary_name() != "":
		contract_picked.emit(module.summary_name())
