class_name TreeGate extends Control

#One requirement gate sitting on a line: how many prior levels a block still wants. It keeps full opacity while
#the line out of it stays dim; a met requirement glows on the tree clock.

const OUTLINE: float = 5.0
const INK: Color = GuiColors.INK
const BOX: Color = GuiColors.ROW_HOVER
const RING_WIDTH: float = 2.0
const FONT: FontVariation = GuiStyle.SILK_BOLD
const FONT_SIZE: int = 11

@export var have: int = 0:
	set(value):
		have = value
		queue_redraw()
@export var need: int = 1:
	set(value):
		need = value
		queue_redraw()
@export var upgrade_id: String = ""
@export var box_size: Vector2 = TreeMetrics.DEFAULT_GATE_BOX

#The clock a met gate glows to; null holds it steady.
var clock: GlowClock
var _glow: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = box_size
	size = box_size
	if clock != null:
		clock.pulse.connect(_on_pulse)


func setup(id: String, owned: int, wanted: int) -> void:
	upgrade_id = id
	need = maxi(1, wanted)
	have = clampi(owned, 0, need)


func fraction() -> float:
	return 1.0 if need <= 0 else float(mini(have, need)) / float(need)


func is_met() -> bool:
	return have >= need


func gate_color() -> Color:
	return GuiColors.gate_color(fraction())


func text_value() -> String:
	return str(have) + "/" + str(need)


#Brightness of the whole gate: flat until the requirement is met, then on the tree pulse.
func glow_factor() -> float:
	if not is_met():
		return 1.0
	return 1.0 if clock == null else clock.glow_of(_glow)


func _on_pulse(g: float, _sweep: PackedFloat32Array) -> void:
	if not is_met():
		return
	_glow = g
	queue_redraw()


func _draw() -> void:
	var box: Rect2 = Rect2(Vector2.ZERO, box_size)
	draw_rect(box.grow(OUTLINE), INK)
	draw_rect(box, BOX)
	var ring: Color = GuiColors.brighter(gate_color(), glow_factor())
	draw_rect(box, ring, false, RING_WIDTH)
	var text: String = text_value()
	var width: float = FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x
	var at: Vector2 = Vector2((box_size.x - width) / 2.0, box_size.y / 2.0 + float(FONT_SIZE) / 2.0 - 1.0)
	draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, ring)
