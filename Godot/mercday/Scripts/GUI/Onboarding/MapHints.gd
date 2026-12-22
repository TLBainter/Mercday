class_name MapHints extends CenterContainer
#Map input hint on a NoticeBanner that holds until the hinted input: a drag for &"drag", a wheel notch for &"zoom".
#A hint shown with a next hint gives way to that hint once its input arrives.

const ROW_PREFIX: String = "sys_hint_"
const DRAG: StringName = &"drag"
const ZOOM: StringName = &"zoom"

@export var banner_path: NodePath

var _banner: NoticeBanner = null
var _hint: StringName = &""
var _next: StringName = &""


func _ready() -> void:
	_banner = get_node(banner_path) as NoticeBanner


func show_hint(id: StringName, next: StringName = &"") -> void:
	_hint = id
	_next = next
	_banner.flash(EventBook.text(StringName(ROW_PREFIX + id)), _banner.color())


func hint() -> StringName:
	return _hint


func clear() -> void:
	_hint = &""
	_next = &""
	_banner.clear()


func _input(event: InputEvent) -> void:
	if _hint == &"":
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	var wheel: InputEventMouseButton = event as InputEventMouseButton
	var dragged: bool = motion != null and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	var zoomed: bool = wheel != null and wheel.pressed \
		and (wheel.button_index == MOUSE_BUTTON_WHEEL_UP or wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN)
	if (_hint == DRAG and dragged) or (_hint == ZOOM and zoomed):
		var next: StringName = _next
		clear()
		if next != &"":
			show_hint(next)
