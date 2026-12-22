class_name DisplayConfig
extends RefCounted
#Monitor, window size, window mode and vsync of the game window. Every call does nothing under the headless display
#server. A size of Vector2i.ZERO means the full monitor (Maximum).

const PRESETS: Array[Vector2i] = [Vector2i(3840, 2160), Vector2i(2560, 1600), Vector2i(2560, 1440),
	Vector2i(1920, 1200), Vector2i(1920, 1080), Vector2i(1680, 1050), Vector2i(1600, 900), Vector2i(1440, 900),
	Vector2i(1366, 768), Vector2i(1280, 800), Vector2i(1280, 720)]
const MIN_SIZE: Vector2i = Vector2i(640, 360)


static func headless() -> bool:
	return DisplayServer.get_name() == "headless"


#{index, name, size} per connected monitor.
static func monitors() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if headless():
		return out
	for i: int in DisplayServer.get_screen_count():
		out.append({index = i, name = "Monitor %d" % (i + 1), size = DisplayServer.screen_get_size(i)})
	return out


#The presets that fit on monitor, largest first.
static func sizes_for(monitor: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if headless():
		return out
	var limit: Vector2i = DisplayServer.screen_get_size(_screen(monitor))
	for size: Vector2i in PRESETS:
		if size.x <= limit.x and size.y <= limit.y:
			out.append(size)
	return out


#A blank or zero size reads MIN_SIZE; each side is held between MIN_SIZE and the monitor size.
static func clamp_size(size: Vector2i, monitor: int) -> Vector2i:
	if size.x <= 0 or size.y <= 0:
		return MIN_SIZE
	var limit: Vector2i = Vector2i(1 << 20, 1 << 20) if headless() else DisplayServer.screen_get_size(_screen(monitor))
	return Vector2i(clampi(size.x, MIN_SIZE.x, maxi(limit.x, MIN_SIZE.x)),
		clampi(size.y, MIN_SIZE.y, maxi(limit.y, MIN_SIZE.y)))


#Two whole numbers split by x, X, a comma or spaces; any other text reads MIN_SIZE.
static func parse_size(text: String) -> Vector2i:
	var regex: RegEx = RegEx.create_from_string("^\\s*(\\d+)\\s*(?:[xX,]|\\s)\\s*(\\d+)\\s*$")
	var hit: RegExMatch = regex.search(text)
	if hit == null:
		return MIN_SIZE
	return Vector2i(hit.get_string(1).to_int(), hit.get_string(2).to_int())


#mode is &"windowed", &"borderless" or &"fullscreen". A size that does not fit the monitor reads as Maximum; a
#windowed Maximum is the maximized window.
static func apply(monitor: int, size: Vector2i, mode: StringName, vsync: bool) -> void:
	if headless():
		return
	var screen: int = _screen(monitor)
	var limit: Vector2i = DisplayServer.screen_get_size(screen)
	var too_big: bool = size == Vector2i.ZERO or size.x > limit.x or size.y > limit.y
	var target: Vector2i = limit if too_big else clamp_size(size, monitor)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var current: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	var same_screen: bool = DisplayServer.window_get_current_screen() == screen
	if mode == &"fullscreen" and current == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN and same_screen:
		return
	if current != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_current_screen(screen)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, mode == &"borderless")
	match mode:
		&"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		&"borderless":
			_place(screen, target, limit)
		_:
			if target == limit:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
			else:
				_place(screen, target, limit)


static func _place(screen: int, size: Vector2i, limit: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(DisplayServer.screen_get_position(screen) + (limit - size) / 2)


static func _screen(monitor: int) -> int:
	return clampi(monitor, 0, maxi(DisplayServer.get_screen_count() - 1, 0))
