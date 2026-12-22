@tool
class_name ToolDualSlider extends DualSlider

#DualSlider for editor tools, made in code by make() with the PixelSlider.tscn root properties.
#The editor has no UiSfx autoload, so there _sounds_on skips the slider sound.


static func make(low_value: float = 0.0, high_value: float = 100.0, stride: float = 1.0,
		wanted: Vector2 = ToolPixelSlider.MAKE_SIZE, h_flag: Control.SizeFlags = Control.SIZE_EXPAND_FILL) -> ToolDualSlider:
	var slider: ToolDualSlider = ToolDualSlider.new()
	ToolPixelSlider.shape(slider, low_value, high_value, stride, wanted, h_flag, [])
	return slider


func _sounds_on() -> bool:
	return not Engine.is_editor_hint()
