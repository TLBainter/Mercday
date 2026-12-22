class_name MapDebugReadout extends RefCounted
#F6 ambience overlay (MapAmbienceDebug), F7 foliage kit readout, F8 water quality cycle and F9 frame readout for a map
#view; each label is built on its key's first press.

const KIT_KEY: Key = KEY_F7
const QUALITY_KEY: Key = KEY_F8
const FRAME_KEY: Key = KEY_F9
const AMBIENCE_KEY: Key = KEY_F6
const QUALITY_SHOW_SECS: float = 2.0
const WORST_WINDOW_USEC: int = 1000000

var _view: Control = null
var _picker: MapPicker = null
var _kit_label: Label = null
var _kit_readout: MapKitReadout = null
var _quality_label: Label = null
var _quality_timer: Timer = null
var _frame_label: Label = null
var _instances: Array[MapInstanceLayer] = []
var _last_usec: int = 0
var _win_start: int = 0
var _win_worst: float = 0.0
var _worst: float = 0.0


func _init(view: Control, picker: MapPicker) -> void:
	_view = view
	_picker = picker


#True when keycode is a debug key; the readout labels go on the view.
func press(keycode: Key) -> bool:
	if keycode == KIT_KEY:
		_toggle_kit()
	elif keycode == QUALITY_KEY:
		_cycle_quality()
	elif keycode == FRAME_KEY:
		_toggle_frame()
	elif keycode == AMBIENCE_KEY and _view is MapView:
		MapAmbienceDebug.toggle(_view as MapView)
	else:
		return false
	return true


func frame_label() -> Label:
	return _frame_label


func _toggle_frame() -> void:
	if _frame_label == null:
		_frame_label = _debug_label(48.0)
		for n: Node in _view.find_children("*", "MapInstanceLayer", true, false):
			_instances.append(n as MapInstanceLayer)
	_frame_label.visible = not _frame_label.visible
	var tree: SceneTree = _view.get_tree()
	if _frame_label.visible:
		MapTickTiming.start()
		_last_usec = Time.get_ticks_usec()
		_win_start = _last_usec
		_win_worst = 0.0
		_worst = 0.0
		if not tree.process_frame.is_connected(_on_frame):
			tree.process_frame.connect(_on_frame)
		show_frame(0.0)
	else:
		MapTickTiming.stop()
		if tree.process_frame.is_connected(_on_frame):
			tree.process_frame.disconnect(_on_frame)


func _on_frame() -> void:
	if not is_instance_valid(_frame_label) or not _frame_label.visible:
		return
	var now: int = Time.get_ticks_usec()
	var ms: float = (now - _last_usec) / 1000.0
	_last_usec = now
	_win_worst = maxf(_win_worst, ms)
	if now - _win_start >= WORST_WINDOW_USEC:
		_worst = _win_worst
		_win_worst = 0.0
		_win_start = now
	show_frame(ms)


#Fills the F9 label: frame ms and the worst of the last second, draw calls, resident chunks, drawn instances and the
#longest phase of the last clock tick.
func show_frame(ms: float) -> void:
	var chunks: int = 0
	var view: MapView = _view as MapView
	if view != null:
		for layer: MapLayer in view.layers():
			chunks += layer.resident_count()
	var drawn: int = 0
	for layer: MapInstanceLayer in _instances:
		if is_instance_valid(layer):
			drawn += layer.visible_count()
	var calls: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tick: Array = MapTickTiming.longest()
	_frame_label.text = "frame %.1f ms  worst %.1f ms\ndraw calls %d\nchunks %d\ninstances %d\ntick %s %.1f ms" % [
		ms, maxf(_worst, _win_worst), calls, chunks, drawn, str(tick[0]) if str(tick[0]) != "" else "none", float(tick[1])]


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
	GameSettings.set_map_water_quality((GameSettings.map_water_quality + 1) % GameSettings.QUALITY_NAMES.size())
	if _quality_label == null:
		_quality_label = _debug_label(28.0)
		_quality_timer = Timer.new()
		_quality_timer.one_shot = true
		_quality_timer.wait_time = QUALITY_SHOW_SECS
		_quality_timer.timeout.connect(_quality_label.hide)
		_view.add_child(_quality_timer)
	_quality_label.text = "water quality " + GameSettings.QUALITY_NAMES[GameSettings.map_water_quality]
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
