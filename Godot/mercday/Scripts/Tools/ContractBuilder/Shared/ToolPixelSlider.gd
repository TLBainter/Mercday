@tool
class_name ToolPixelSlider extends PixelSlider

#PixelSlider for editor tools, made in code by make() with the PixelSlider.tscn root properties.
#The editor has no UiSfx autoload, so there _sounds_on skips the slider sound.


const MAKE_SIZE: Vector2 = Vector2(120, 21)


static func make(low: float = 0.0, high: float = 100.0, stride: float = 1.0, wanted: Vector2 = MAKE_SIZE,
		h_flag: Control.SizeFlags = Control.SIZE_EXPAND_FILL, marks: Array[float] = []) -> ToolPixelSlider:
	var slider: ToolPixelSlider = ToolPixelSlider.new()
	shape(slider, low, high, stride, wanted, h_flag, marks)
	return slider


#The PixelSlider.tscn root properties, with the step set before the bounds so they snap to it.
static func shape(slider: PixelSlider, low: float, high: float, stride: float, wanted: Vector2,
		h_flag: Control.SizeFlags, marks: Array[float]) -> void:
	slider.step = stride
	slider.min_value = low
	slider.max_value = high
	slider.markers = marks
	slider.custom_minimum_size = wanted
	slider.size_flags_horizontal = h_flag
	slider.mouse_filter = Control.MOUSE_FILTER_PASS


func _sounds_on() -> bool:
	return not Engine.is_editor_hint()
