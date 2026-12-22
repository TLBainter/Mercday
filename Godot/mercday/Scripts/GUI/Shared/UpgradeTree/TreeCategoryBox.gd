class_name TreeCategoryBox extends Control

#One branch label of an upgrade tree: the category name, its icon lit by how much of the branch is owned, and
#the total line under it. A finished branch turns green and glows on the tree pulse.

const BG: Color = GuiColors.ROW_HOVER
const DONE_BG: Color = GuiColors.DONE_GREEN_BG
const NAME_COLOR: Color = GuiColors.SKY
const TOTAL_COLOR: Color = GuiColors.CREAM
const RING_WIDTH: float = 2.0
const ICON_SCALE: int = 2
const PAD: float = 10.0
const NAME_FONT: FontVariation = GuiStyle.SILK
const TOTAL_FONT: FontVariation = GuiStyle.SILK_BOLD
const NAME_SIZE: int = 11
const TOTAL_SIZE: int = 12

@export var cat: String = ""
@export var progress: float = 0.0:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()
#The colour of the line coming in from the root: the ring of an unfinished box takes it.
@export var lit: Color = GuiColors.ORANGE

var model: UpgradeTreeModel = null
var _have: int = 0
var _total: int = 0
var _total_text: String = ""
var _total_cost: bool = false
var _glow: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = box_size()
	size = box_size()
	if model.pulse != null:
		model.pulse.pulse.connect(_on_pulse)


func setup(tree_model: UpgradeTreeModel, id: String) -> void:
	model = tree_model
	cat = id
	queue_redraw()


func refresh() -> void:
	var s: TreeCategoryState = model.cat(cat)
	_have = s.have
	_total = s.total
	_total_text = s.total_text
	_total_cost = s.total_cost
	progress = s.progress
	lit = model.lit
	queue_redraw()


func box_size() -> Vector2:
	return TreeMetrics.DEFAULT_CAT_BOX if model == null else model.def.metrics.cat_box


func cat_def() -> TreeCategoryDef:
	var c: TreeCategoryDef = null if model == null else model.def.category(cat)
	return TreeCategoryDef.new() if c == null else c


func name_text() -> String:
	var t: String = cat_def().title
	return cat if t == "" else t


func desc_text() -> String:
	return cat_def().desc


func total_text() -> String:
	return _total_text


#The words after the notes glyph on a cost total; "" for a plain total.
func total_suffix() -> String:
	return model.def.cost_suffix if _total_cost else ""


func progress_text() -> String:
	return str(_have) + "/" + str(_total)


func is_complete() -> bool:
	return _total > 0 and _have >= _total


func bg_color() -> Color:
	return DONE_BG if is_complete() else BG


func ring_color() -> Color:
	return GuiColors.cat_color(1.0) if is_complete() else lit


func icon_color() -> Color:
	return GuiColors.cat_color(progress)


func glow_factor() -> float:
	if not is_complete():
		return 1.0
	return 1.0 if model.pulse == null else model.pulse.glow_of(_glow)


func _on_pulse(g: float, _sweep: PackedFloat32Array) -> void:
	if not is_complete():
		return
	_glow = g
	queue_redraw()


func _draw() -> void:
	var dims: Vector2 = box_size()
	var box: Rect2 = Rect2(Vector2.ZERO, dims)
	draw_rect(box, bg_color())
	draw_rect(box, ring_color(), false, RING_WIDTH)
	var side: float = 16.0 * float(ICON_SCALE)
	var icon_id: String = cat_def().icon_id
	if icon_id != "":
		Icons.draw(self, icon_id, Vector2(PAD, (dims.y - side) / 2.0), ICON_SCALE,
			GuiColors.brighter(icon_color(), glow_factor()), false)
	var text_x: float = PAD + side + 8.0
	draw_string(NAME_FONT, Vector2(text_x, dims.y / 2.0 + float(NAME_SIZE) / 2.0 - 1.0), name_text(),
		HORIZONTAL_ALIGNMENT_LEFT, dims.x - text_x - PAD, NAME_SIZE, NAME_COLOR)
	_draw_total(dims)


#A cost total reads as one centred run: the amount, the notes tile and glyph, then the cost suffix.
func _draw_total(dims: Vector2) -> void:
	var at_y: float = total_baseline(model.def.metrics)
	if not _total_cost:
		draw_string(TOTAL_FONT, Vector2(0.0, at_y), _total_text, HORIZONTAL_ALIGNMENT_CENTER, dims.x, TOTAL_SIZE,
			TOTAL_COLOR)
		return
	NoteIcon.draw_run(self, TOTAL_FONT, TOTAL_SIZE, _total_text, model.def.cost_suffix, dims.x / 2.0, at_y,
		TOTAL_COLOR)


#The total sits centred in the gap between the box stub and the resumed line.
static func total_baseline(metrics: TreeMetrics = null) -> float:
	var m: TreeMetrics = TreeMetrics.new() if metrics == null else metrics
	var gap_top: float = m.cat_box.y + m.cat_stub
	var gap_bottom: float = m.cat_box.y / 2.0 + m.cat_total_drop
	var mid: float = (gap_top + gap_bottom) / 2.0
	return mid + (TOTAL_FONT.get_ascent(TOTAL_SIZE) - TOTAL_FONT.get_descent(TOTAL_SIZE)) / 2.0
