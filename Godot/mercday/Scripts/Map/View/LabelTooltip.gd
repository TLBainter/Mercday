@tool
class_name LabelTooltip extends TooltipPanel

#Tooltip of one hovered or pinned map label: title, type line, region, nation and the placeholder body.

const WIDTH: float = 240.0
const TITLE_SIZE: int = 20
const LEAD_SIZE: int = 10
const NO_VALUE: String = "-"

var _lead_label: Label = null
var _region_label: Label = null
var _nation_label: Label = null
var _divider: HSeparator = null
var _last_record: int = -1


func _ready() -> void:
	super._ready()
	side = &"right"
	custom_minimum_size.x = WIDTH
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GuiStyle.paint(title_label, GuiStyle.SILK_BOLD, TITLE_SIZE, MapConst.SETTLEMENT_TINT)
	_lead_label = GuiStyle.label("", GuiStyle.SILK, LEAD_SIZE, MapLabelStyle.WATER_COLOR)
	_region_label = _row_label()
	_nation_label = _row_label()
	_divider = HSeparator.new()
	var rows: Node = title_label.get_parent()
	var at: int = title_label.get_index() + 1
	for node: Control in [_lead_label, _region_label, _nation_label, _divider]:
		rows.add_child(node)
		rows.move_child(node, at)
		at += 1
	for c: Node in find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_record(label_set: MapLabelSet, i: int, region_name: String, nation_name: String,
		anchor: Rect2, bounds: Rect2, avoid: Array[Rect2] = []) -> void:
	var lead: String = label_set.leads[i].strip_edges()
	var title: String = ("%s %s" % [lead, label_set.texts[i]]).strip_edges()
	set_text(title, label_set.bodies[i])
	var kind: String = label_set.types[i]
	if kind == "":
		kind = label_set.categories[i]
	_lead_label.text = kind.to_upper()
	_lead_label.visible = kind != ""
	_region_label.text = "Region: %s" % (region_name if region_name != "" else NO_VALUE)
	_nation_label.text = "Nation: %s" % (nation_name if nation_name != "" else NO_VALUE)
	reset_size()
	if i != _last_record:
		_last_side = &""
		_last_record = i
	place_clear(anchor, _floored(bounds), avoid)
	show()


#Whole px, so the pixel font does not shimmer while the tip follows a moving label.
func place(anchor_rect: Rect2, bounds: Rect2 = Rect2()) -> void:
	super.place(anchor_rect, bounds)
	global_position = global_position.round()


func _floored(bounds: Rect2) -> Rect2:
	return floored(bounds, float(MapConst.TOOLTIP_TOP_MIN))


static func _row_label() -> Label:
	var made: Label = Label.new()
	made.theme_type_variation = TooltipPanel.LINE_VARIATION
	return made
