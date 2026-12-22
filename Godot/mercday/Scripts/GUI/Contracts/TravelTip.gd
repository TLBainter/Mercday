class_name TravelTip extends TooltipPanel

#The hover card above a travel tile: the mode, how long the leg takes, what it costs and, on a barred
#tile, why. One card serves a whole selector, so it floats free of the row and parks itself over the
#hovered tile.

const WIDTH: int = 200
const FILL: Color = GuiColors.BLUE_LO
const RING: Color = GuiColors.SKY
const RING_PX: int = 3
const PAD_PX: float = 10.0
const AFFORD: Color = GuiColors.GREEN
const OVER_BUDGET: Color = GuiColors.RED
const REASON_COLOR: Color = GuiColors.RED
const REASON_FONT: FontVariation = preload("res://Resources/GUI/Theme/Fonts/SilkscreenBold.tres")
const REASON_FONT_SIZE: int = 11
const LEG_FONT: FontVariation = REASON_FONT
const LEG_FONT_SIZE: int = 11
const LEG_COLOR: Color = GuiColors.CREAM
const LEG_ICON_PX: int = 16
const LEG_GAP_PX: int = 6
const LEG_ROW_GAP_PX: int = 2
const LEG_KM_PX: float = 58.0

@onready var rows: VBoxContainer = $Rows
@onready var cost_label: Label = $Rows/Cost/Number
@onready var glyph: NoteIcon = $Rows/Cost/Glyph

#Built here rather than in the scene; it sits under the cost and hides on an open tile.
var reason_label: Label = null
#Built here as well; one row per chain leg under the hours, hidden on a tile without chain legs.
var legs_box: VBoxContainer = null

var _leg_lines: Array[String] = []
var _leg_icons: Array[String] = []


func _ready() -> void:
	super()
	custom_minimum_size.x = float(WIDTH)
	add_theme_stylebox_override(&"panel", GuiStyle.flat(FILL, RING_PX, RING, PAD_PX))
	reason_label = Label.new()
	reason_label.name = "Reason"
	reason_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	#Held at the inner width of the card, so the reason wraps there and the card measures true on its first show.
	reason_label.custom_minimum_size.x = float(WIDTH) - get_theme_stylebox(&"panel").get_minimum_size().x
	reason_label.add_theme_font_override(&"font", REASON_FONT)
	reason_label.add_theme_font_size_override(&"font_size", REASON_FONT_SIZE)
	reason_label.add_theme_color_override(&"font_color", REASON_COLOR)
	reason_label.hide()
	rows.add_child(reason_label)
	legs_box = VBoxContainer.new()
	legs_box.name = "Legs"
	legs_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legs_box.add_theme_constant_override(&"separation", LEG_ROW_GAP_PX)
	legs_box.hide()
	rows.add_child(legs_box)
	rows.move_child(legs_box, body_label.get_index() + 1)


#legs, when any, are the chain legs of the hovered tile, one row each in trip order under the hours.
func show_for(button: TravelButton, legs: Array = []) -> void:
	if button == null or not is_node_ready():
		return
	_fill(button.mode, button.minutes_value(), button.cost_value(), button.is_affordable(),
		button.reason_text())
	_fill_legs(legs)
	show()
	reset_size()
	#top_level skips the popup's UI scale, so the card borrows the scale of the tile it points at
	scale = button.get_global_transform().get_scale()
	place(button.get_global_rect())


#Parks the card on side of the tile rect anchor_rect, centred on it along the row and kept inside bounds (the visible
#viewport when empty). The rect is kept, so a later resize of the card re-places it over the same tile.
func place(anchor_rect: Rect2, bounds: Rect2 = Rect2()) -> void:
	_anchor_rect = anchor_rect
	_bounds = bounds
	if bounds.size == Vector2.ZERO:
		bounds = get_viewport().get_visible_rect()
	_settle_wrap()
	var span: Vector2 = get_combined_minimum_size() * scale
	var over := Rect2(anchor_rect.get_center().x - span.x / 2.0, anchor_rect.position.y, span.x, anchor_rect.size.y)
	global_position = tip_position(over, span, bounds.grow(-edge_pad), side)


func mode_text() -> String:
	return title_label.text if is_node_ready() else ""


func cost_text() -> String:
	return cost_label.text if is_node_ready() else ""


#The barred line under the cost; empty when the hovered tile is open.
func reason_text() -> String:
	if reason_label == null or not reason_label.visible:
		return ""
	return reason_label.text


#One line per listed leg: travel type, km and duration; empty while the leg rows are hidden.
func legs_text() -> Array[String]:
	var out: Array[String] = []
	if legs_box != null and legs_box.visible:
		out.assign(_leg_lines)
	return out


#The atlas icon id of each listed leg in trip order; empty while the leg rows are hidden.
func legs_icons() -> Array[String]:
	var out: Array[String] = []
	if legs_box != null and legs_box.visible:
		out.assign(_leg_icons)
	return out


func _fill_legs(legs: Array) -> void:
	if legs_box == null:
		return
	for old: Node in legs_box.get_children():
		legs_box.remove_child(old)
		old.queue_free()
	_leg_lines.clear()
	_leg_icons.clear()
	for leg: Dictionary in legs:
		var mode: Dictionary = GuiTypes.travel_mode(String(leg.get("rate_key", "")))
		var km: String = "%d km" % roundi(float(leg.get("km", 0.0)))
		var span: String = ContractPreview.days_text(int(leg.get("minutes", 0)) / 60.0)
		_leg_lines.append("%s %s %s" % [str(mode.get("label", "")), km, span])
		_leg_icons.append(str(mode.get("icon", "")))
		legs_box.add_child(_leg_row(_leg_icons[-1], km, span))
	legs_box.visible = not legs.is_empty()
	var inner: float = float(WIDTH) - get_theme_stylebox(&"panel").get_minimum_size().x
	reason_label.custom_minimum_size.x = maxf(inner, legs_box.get_combined_minimum_size().x) if legs_box.visible else inner


func _leg_row(icon_id: String, km: String, span: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LEG_GAP_PX)
	var slot := TextureRect.new()
	slot.name = "Icon"
	slot.texture = Icons.tex(icon_id)
	slot.custom_minimum_size = Vector2(LEG_ICON_PX, LEG_ICON_PX)
	slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	slot.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	slot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(slot)
	var km_label: Label = _leg_label("Km", km)
	km_label.custom_minimum_size.x = LEG_KM_PX
	row.add_child(km_label)
	row.add_child(_leg_label("Time", span))
	return row


func _leg_label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override(&"font", LEG_FONT)
	label.add_theme_font_size_override(&"font_size", LEG_FONT_SIZE)
	label.add_theme_color_override(&"font_color", LEG_COLOR)
	return label


func _fill(mode: Dictionary, minutes: int, cost: int, affordable: bool, reason: String = "") -> void:
	title_label.text = "BY " + str(mode.get("label", "")).to_upper()
	body_label.text = ContractPreview.days_text(minutes / 60.0)
	cost_label.text = "%d" % cost
	cost_label.add_theme_color_override(&"font_color", AFFORD if affordable else OVER_BUDGET)
	if reason_label != null:
		reason_label.text = reason
		reason_label.visible = reason != ""
