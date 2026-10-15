@tool
class_name ConnectorLine extends Control

#The indent left of a step tree node: one line per ancestor level and an elbow into the node; dotted on a rejoin.

const ROW_HEIGHT: float = 30.0
const DASH: float = 3.0

var depth: int = 0
var last_in_slot: bool = false
var dotted: bool = false
var line_color: Color = Color(0.55, 0.55, 0.55)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	_fit()


func set_line(new_depth: int, last: bool, is_dotted: bool) -> void:
	depth = new_depth
	last_in_slot = last
	dotted = is_dotted
	_fit()
	queue_redraw()


func _fit() -> void:
	custom_minimum_size = Vector2(depth * TimelineLayout.INDENT, ROW_HEIGHT)


func _draw() -> void:
	if depth <= 0:
		return
	var height: float = size.y
	for level: int in range(1, depth):
		_vertical(level * TimelineLayout.INDENT - 10.0, 0.0, height, false)
	var x: float = depth * TimelineLayout.INDENT - 10.0
	_vertical(x, 0.0, height * 0.5 if last_in_slot else height, dotted)
	draw_line(Vector2(x, height * 0.5), Vector2(size.x, height * 0.5), line_color)


func _vertical(x: float, from: float, to: float, dashed: bool) -> void:
	if not dashed:
		draw_line(Vector2(x, from), Vector2(x, to), line_color)
		return
	var y: float = from
	while y < to:
		draw_line(Vector2(x, y), Vector2(x, minf(y + DASH, to)), line_color)
		y += DASH * 2.0
