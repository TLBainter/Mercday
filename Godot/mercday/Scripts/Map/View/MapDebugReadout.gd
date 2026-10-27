class_name MapDebugReadout extends RefCounted
#F7 foliage kit readout and F8 map quality cycle for a map view; each label is built on its key's first press.

const KIT_KEY: Key = KEY_F7
const QUALITY_KEY: Key = KEY_F8
const QUALITY_SHOW_SECS: float = 2.0

var _view: Control = null
var _picker: MapPicker = null
var _kit_label: Label = null
var _kit_readout: MapKitReadout = null
var _quality_label: Label = null
var _quality_timer: Timer = null


func _init(view: Control, picker: MapPicker) -> void:
	_view = view
	_picker = picker


#True when keycode is a debug key; the readout labels go on the view.
func press(keycode: Key) -> bool:
	if keycode == KIT_KEY:
		_toggle_kit()
	elif keycode == QUALITY_KEY:
		_cycle_quality()
	else:
		return false
	return true


func hover(band_px: Vector2) -> void:
	if _kit_label != null and _kit_label.visible:
		_show_kit(_picker.band_to_img(band_px))


func _toggle_kit() -> void:
	if _kit_label == null:
		_kit_readout = MapKitReadout.new()
		_kit_label = _debug_label(8.0)
	_kit_label.visible = not _kit_label.visible
	if _kit_label.visible:
		_show_kit(_picker.band_to_img(_view.get_local_mouse_position()))


func _cycle_quality() -> void:
	GameSettings.set_map_quality((GameSettings.map_quality + 1) % GameSettings.QUALITY_NAMES.size())
	if _quality_label == null:
		_quality_label = _debug_label(28.0)
		_quality_timer = Timer.new()
		_quality_timer.one_shot = true
		_quality_timer.wait_time = QUALITY_SHOW_SECS
		_quality_timer.timeout.connect(_quality_label.hide)
		_view.add_child(_quality_timer)
	_quality_label.text = "map quality " + GameSettings.QUALITY_NAMES[GameSettings.map_quality]
	_quality_label.show()
	_quality_timer.start()


func _debug_label(y: float) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = Vector2(8.0, y)
	label.add_theme_font_size_override("font_size", 12)
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.0, 0.0, 0.0, 0.75)
	bg.set_content_margin_all(4.0)
	label.add_theme_stylebox_override("normal", bg)
	label.visible = false
	_view.add_child(label)
	return label


func _show_kit(img: Vector2) -> void:
	var hit: Dictionary = _kit_readout.nearest(img)
	if hit.is_empty():
		_kit_label.text = "no foliage within %d px" % int(MapKitReadout.MAX_DIST)
		return
	var px: Vector2 = hit["px"]
	_kit_label.text = "kit %s  px %d,%d  dist %.1f" % [hit["model"], int(px.x), int(px.y), float(hit["dist"])]
