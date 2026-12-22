class_name MenuRow
extends BevelButton

#One row of a menu list: a caret, the big label and the bracketed sub label beside it.
#rise shifts the whole row down by that many px, so a list can slide rows in while its container keeps the layout.
#A press lands on the drawn row: the hit area moves with the drawing.

const BIG_SIZE: int = 20
const SUB_SIZE: int = 15
const GAP: float = 10.0
const CARET_ID: String = "caret_right"

@export var big: String = "":
	set(v):
		big = v
		queue_redraw()
@export var sub: String = "":
	set(v):
		sub = v
		queue_redraw()

var rise: float = 0.0:
	set(v):
		rise = v
		queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(0.0, rise))
	super()


func _has_point(point: Vector2) -> bool:
	return super(point - Vector2(0.0, rise))


func _draw_face(rect: Rect2) -> void:
	var left: float = rect.position.x + pad_x * 2.0
	var mid: float = rect.position.y + rect.size.y / 2.0
	var tint: Color = text_color
	if disabled:
		tint.a *= DISABLED_TEXT_ALPHA
	var caret_id: String = Icons.pick(CARET_ID, "")
	if caret_id != "":
		var caret: Texture2D = Icons.tex(caret_id)
		draw_texture(caret, Vector2(left, mid - caret.get_size().y / 2.0), tint)
		left += caret.get_size().x + GAP
	left += _draw_text(big, GuiStyle.SILK_BOLD, BIG_SIZE, left, mid, tint) + GAP
	if sub != "":
		_draw_text("[%s]" % sub, GuiStyle.BODY, SUB_SIZE, left, mid, tint)


func _draw_text(line_text: String, face: Font, face_size: int, left: float, mid: float, tint: Color) -> float:
	if line_text == "":
		return 0.0
	var line: TextLine = TextLine.new()
	line.add_string(line_text, face, face_size)
	line.draw(get_canvas_item(), Vector2(left, mid - line.get_size().y / 2.0), tint)
	return line.get_size().x
