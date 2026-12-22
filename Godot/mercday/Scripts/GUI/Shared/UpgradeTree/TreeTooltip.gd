class_name TreeTooltip extends PanelContainer

#The hover card of an upgrade tree. A category, the root block and a requirement gate show the plain card (kind,
#name, description, one closing line); a block shows the rich card with its owned line and the next level. The
#card builds its own rows.

const WIDTH: float = 320.0
const PAD: int = 10
const GAP: int = 4
const PLAIN_HEIGHT: float = 150.0
const RICH_HEIGHT: float = 260.0
const MAXED_HEIGHT: float = 190.0
const TOP_MIN: float = 4.0
#The cursor image reaches this far below and right of its hotspot; the card clears it.
const POINTER_GAP: float = 12.0
const STYLE: StyleBox = preload("res://Resources/GUI/Theme/Styles/tree_tooltip.tres")
const KIND_FONT: FontVariation = GuiStyle.SILK
const NAME_FONT: FontVariation = GuiStyle.SILK_BOLD
const BODY_FONT: FontVariation = GuiStyle.BODY
const KIND_COLOR: Color = GuiColors.ORANGE
const NAME_COLOR: Color = GuiColors.CREAM
const BODY_COLOR: Color = GuiColors.SKY
const NEXT_COLOR: Color = GuiColors.PALE_SKY
const COST_COLOR: Color = GuiColors.RAMP_YELLOW
const NOTE_COLOR: Color = GuiColors.RED
const OWNED_COLOR: Color = GuiColors.CREAM
const GLYPH_SCALE: int = 1
const ICON_SCALE: int = 2

var model: UpgradeTreeModel = null
var _rich: bool = false
var _height: float = PLAIN_HEIGHT
var _frame: Rect2 = Rect2()
var _icon: IconRect = null
var _kind: Label = null
var _name: Label = null
var _desc: Label = null
var _close: Label = null
var _stat: HBoxContainer = null
var _stat_amount: Label = null
var _stat_suffix: Label = null
var _next_head: Label = null
var _next: Label = null
var _next_cost: HBoxContainer = null
var _next_cost_amount: Label = null
var _next_cost_suffix: Label = null
var _note: Label = null


func _ready() -> void:
	z_index = TooltipPanel.TOOLTIP_Z
	custom_minimum_size = Vector2(WIDTH, 0.0)
	add_theme_stylebox_override("panel", STYLE)
	_build()
	GuiNodes.ignore_mouse(self)
	hide()


#The card of one hovered thing: kind is "cat", "base", "gate" or "block" and key names it.
func show_for(kind: String, key: String, view: Vector2) -> void:
	if kind == "":
		hide_tip()
		return
	if kind == "cat":
		_fill_cat(key)
	elif kind == "gate":
		_fill_gate(key)
	elif model.def.is_root(key):
		_fill_base(key)
	else:
		_fill_block(key)
	_frame = Rect2(Vector2.ZERO, view)
	show()


func hide_tip() -> void:
	hide()


#Below and right of the pointer; the card flips above or to the left where it would leave the view.
func place_at_pointer(pointer: Vector2, view: Rect2) -> void:
	var wanted: Vector2 = Vector2(WIDTH, _height)
	var cursor: Rect2 = Rect2(pointer, Vector2(POINTER_GAP, POINTER_GAP))
	var inner: Rect2 = view.grow(-TOP_MIN)
	var beside: Vector2 = TooltipPanel.tip_position(cursor, wanted, inner, &"right")
	var under: Vector2 = TooltipPanel.tip_position(cursor, wanted, inner, &"below")
	position = Vector2(beside.x, under.y)


#Keeps a shown card at the pointer as it moves inside the frame the card was shown for.
func follow(pointer: Vector2) -> void:
	if visible:
		place_at_pointer(pointer, _frame)


func is_rich() -> bool:
	return _rich


func tip_height() -> float:
	return _height


func kind_text() -> String:
	return _kind.text


func name_text() -> String:
	return _name.text


func desc_text() -> String:
	return _desc.text


func close_text() -> String:
	return _close.text


func stat_text() -> String:
	return _stat_amount.text + _stat_suffix.text


func next_text() -> String:
	return _next.text


func next_cost_text() -> String:
	return _next_cost_amount.text + _next_cost_suffix.text


func note_text() -> String:
	return _note.text


func req_text(id: String) -> String:
	return model.node(id).requirement_text


func _node_def(id: String) -> TreeNodeDef:
	var n: TreeNodeDef = model.def.node(id)
	return TreeNodeDef.new() if n == null else n


func _fill_cat(cat: String) -> void:
	var c: TreeCategoryDef = model.def.category(cat)
	if c == null:
		c = TreeCategoryDef.new()
	var s: TreeCategoryState = model.cat(cat)
	_set_icon(c.icon_id, KIND_COLOR, Icons.MODE_PLAIN)
	_plain(model.def.cat_kind, c.title, c.desc, str(s.have) + "/" + str(s.total) + model.def.owned_suffix, OWNED_COLOR)


func _fill_base(id: String) -> void:
	var n: TreeNodeDef = _node_def(id)
	_set_icon(n.icon_id, NAME_COLOR, Icons.MODE_GRAY)
	_plain(n.kind, n.title, n.desc, "", BODY_COLOR)


func _fill_gate(id: String) -> void:
	_icon.visible = false
	_plain(model.def.gate_kind, _node_def(id).title, req_text(id), "", BODY_COLOR)


func _fill_block(id: String) -> void:
	var n: TreeNodeDef = _node_def(id)
	var s: TreeNodeState = model.node(id)
	_set_icon(n.icon_id, NAME_COLOR, Icons.MODE_PLAIN)
	var maxed: bool = s.level >= s.max_level
	var suffix: String = model.def.cost_suffix
	_rich = true
	_height = MAXED_HEIGHT if maxed else RICH_HEIGHT
	_kind.text = n.kind
	_name.text = n.title
	_desc.text = n.desc
	_close.text = ""
	_close.visible = false
	_stat_amount.text = s.tip_stat
	_stat_suffix.text = suffix if s.tip_stat_cost else ""
	_stat.get_node("Glyph").visible = s.tip_stat_cost
	_wrap_amount(_stat_amount, not s.tip_stat_cost)
	_stat.visible = true
	_next_head.text = model.def.next_label
	_next_head.visible = not maxed
	_next.visible = not maxed
	_next_cost.visible = not maxed
	_next.text = "" if maxed else n.level_text(s.level + 1)
	_next_cost_amount.text = "" if maxed else s.tip_next_cost
	_next_cost_suffix.text = "" if maxed or not s.tip_next_glyph else suffix
	_next_cost.get_node("Glyph").visible = s.tip_next_glyph
	_wrap_amount(_next_cost_amount, not s.tip_next_glyph)
	_note.text = req_text(id) if s.gated else s.tip_note
	_note.visible = _note.text != ""
	_fit()


func _plain(kind: String, label: String, body: String, closing: String, tint: Color) -> void:
	_rich = false
	_height = PLAIN_HEIGHT
	_kind.text = kind
	_name.text = label
	_desc.text = body
	_close.text = closing
	_close.visible = closing != ""
	_close.add_theme_color_override("font_color", tint)
	_stat.visible = false
	_next_head.visible = false
	_next.visible = false
	_next_cost.visible = false
	_note.visible = false
	_fit()


#A wrapping row reads tall until it has its width, so the card shrinks to its rows again once layout has run.
func _fit() -> void:
	reset_size()
	reset_size.call_deferred()


func _build() -> void:
	var pad: MarginContainer = MarginContainer.new()
	pad.name = "Pad"
	GuiStyle.margins(pad, PAD)
	add_child(pad)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", GAP)
	pad.add_child(rows)
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "Head"
	head.add_theme_constant_override("separation", GAP)
	rows.add_child(head)
	_icon = IconRect.new()
	_icon.name = "Icon"
	_icon.pixel_scale = ICON_SCALE
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_icon)
	var text_box: VBoxContainer = VBoxContainer.new()
	text_box.name = "Text"
	text_box.add_theme_constant_override("separation", GAP)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(text_box)
	var head_width: float = WIDTH - float(PAD * 2) - 32.0 - float(GAP)
	_kind = _row(text_box, "Kind", KIND_FONT, 10, KIND_COLOR, head_width)
	_name = _row(text_box, "Name", NAME_FONT, 14, NAME_COLOR, head_width)
	_desc = _row(rows, "Desc", BODY_FONT, 14, BODY_COLOR)
	_close = _row(rows, "Close", BODY_FONT, 13, BODY_COLOR)
	_stat = _cost_row(rows, "Stat", NAME_FONT, 12, NAME_COLOR)
	_stat_amount = _stat.get_node("Amount") as Label
	_stat_suffix = _stat.get_node("Suffix") as Label
	_next_head = _row(rows, "NextHead", NAME_FONT, 9, KIND_COLOR)
	_next = _row(rows, "Next", BODY_FONT, 13, NEXT_COLOR)
	_next_cost = _cost_row(rows, "NextCost", BODY_FONT, 12, COST_COLOR)
	_next_cost_amount = _next_cost.get_node("Amount") as Label
	_next_cost_suffix = _next_cost.get_node("Suffix") as Label
	_note = _row(rows, "Note", BODY_FONT, 12, NOTE_COLOR)


#A plain amount fills the row and wraps inside the card; a cost amount keeps one line beside its glyph and suffix.
func _wrap_amount(amount: Label, plain: bool) -> void:
	amount.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if plain else TextServer.AUTOWRAP_OFF
	amount.custom_minimum_size = Vector2(WIDTH - float(PAD * 2) if plain else 0.0, 0.0)
	amount.get_parent().get_node("Suffix").visible = not plain


#A cost row: the amount, the notes tile and the suffix, so every cost carries the glyph.
func _cost_row(rows: VBoxContainer, label: String, font: FontVariation, size_px: int,
		tint: Color) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.name = label
	line.custom_minimum_size = Vector2(WIDTH - float(PAD * 2), 0.0)
	line.add_theme_constant_override("separation", 2)
	line.add_child(GuiStyle.label("", font, size_px, tint, "Amount"))
	var glyph: NoteIcon = NoteIcon.new()
	glyph.name = "Glyph"
	glyph.pixel_scale = GLYPH_SCALE
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(glyph)
	line.add_child(GuiStyle.label("", font, size_px, tint, "Suffix"))
	rows.add_child(line)
	return line


func _row(rows: VBoxContainer, label: String, font: FontVariation, size_px: int, tint: Color,
		width: float = WIDTH - float(PAD * 2)) -> Label:
	var out: Label = Label.new()
	out.name = label
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.custom_minimum_size = Vector2(width, 0.0)
	GuiStyle.paint(out, font, size_px, tint)
	rows.add_child(out)
	return out


#The head icon of the hovered thing; "" when the card shows no icon.
func icon_id() -> String:
	return _icon.icon_id if _icon != null and _icon.visible else ""


func _set_icon(id: String, tint: Color, mode: StringName) -> void:
	_icon.visible = id != ""
	if id == "":
		return
	_icon.tint = tint
	_icon.set_id(id, ICON_SCALE, mode)
