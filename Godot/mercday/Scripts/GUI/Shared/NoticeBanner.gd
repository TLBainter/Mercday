class_name NoticeBanner extends PanelContainer

#A one-line banner in the colour of its news. flash shows a line and holds it for hold_seconds; a hold of zero or less
#keeps it up until clear. A new flash replaces the old one and restarts the hold; the banner never takes the mouse.

const MIN_HOLD: float = 0.01

@export var hold_seconds: float = 3.2
@export var fill: Color = GuiColors.ROW_FILL
@export var ring_px: int = 3
@export var pad_x: float = 14.0
@export var pad_y: float = 8.0
#Zero keeps the theme font size.
@export var text_size: int = 14
@export var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER
@export var wrap: bool = false
@export var tint: Color = GuiColors.GREEN

var _body: Label = null
var _timer: Timer = null
var _box: StyleBoxFlat = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = GuiStyle.flat(fill, ring_px, tint, pad_y)
	_box.content_margin_left = pad_x
	_box.content_margin_right = pad_x
	add_theme_stylebox_override(&"panel", _box)
	_body = Label.new()
	_body.name = "Text"
	if text_size > 0:
		GuiStyle.paint(_body, GuiStyle.BODY, text_size, tint)
	else:
		_body.add_theme_color_override(&"font_color", tint)
	_body.horizontal_alignment = align
	_body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap:
		_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(clear)
	add_child(_timer)
	hide()


func flash(body: String, color: Color) -> void:
	if _body == null or _timer == null:
		return
	tint = color
	_body.text = body
	_body.add_theme_color_override(&"font_color", color)
	_box.border_color = color
	show()
	_timer.stop()
	if hold_seconds > 0.0:
		_timer.start(maxf(MIN_HOLD, hold_seconds))


func text() -> String:
	return "" if _body == null else _body.text


func color() -> Color:
	return tint


func showing() -> bool:
	return visible


func clear() -> void:
	if _timer != null:
		_timer.stop()
	if _body != null:
		_body.text = ""
	hide()
