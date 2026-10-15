@tool
class_name WeightSlider extends HBoxContainer

#An integer weight from MIN to MAX on an exponential slider, so low values get most of the travel, with the value
#printed beside it.

signal changed(value: int)

const MIN: int = 1
const MAX: int = 100
const DEFAULT: int = 10
const LABEL_WIDTH: int = 30
const SLIDER_WIDTH: int = 60
const DIM_ALPHA: float = 0.4

var _slider: HSlider = null
var _label: Label = null


func _init() -> void:
	_slider = HSlider.new()
	_slider.min_value = MIN
	_slider.max_value = MAX
	_slider.step = 1.0
	_slider.exp_edit = true
	_slider.size_flags_horizontal = SIZE_EXPAND_FILL
	_slider.size_flags_vertical = SIZE_SHRINK_CENTER
	_slider.custom_minimum_size.x = SLIDER_WIDTH
	_slider.set_value_no_signal(DEFAULT)
	_slider.value_changed.connect(_on_value)
	add_child(_slider)
	_label = Label.new()
	_label.clip_text = true
	_label.custom_minimum_size.x = LABEL_WIDTH
	_label.text = str(DEFAULT)
	add_child(_label)


func value() -> int:
	return int(round(_slider.value))


func set_value_silent(v: int) -> void:
	var clamped: int = clampi(v, MIN, MAX)
	_slider.set_value_no_signal(clamped)
	_label.text = str(clamped)


func set_editable(on: bool) -> void:
	_slider.editable = on
	_label.modulate.a = 1.0 if on else DIM_ALPHA


func is_editable() -> bool:
	return _slider.editable


func _on_value(_v: float) -> void:
	_label.text = str(value())
	changed.emit(value())
