class_name MapAnimClock extends Node

#Fire frame clock that also steps the MINIMAL water loop. Runs only while a token is held; idle otherwise.
#_t wraps at WATER_LOW_LOOP_S, a whole number of fire cycles, so both frames repeat exactly.

var _tokens: Dictionary = {}
var _t: float = 0.0
var _frame: int = -1
var _water_frame: int = -1


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_process(not _tokens.is_empty())


func acquire(token: StringName) -> void:
	_tokens[token] = true
	set_process(true)


func release(token: StringName) -> void:
	if not _tokens.has(token):
		return
	_tokens.erase(token)
	if _tokens.is_empty():
		set_process(false)


func is_running() -> bool:
	return not _tokens.is_empty()


func holds(token: StringName) -> bool:
	return _tokens.has(token)


func frame() -> int:
	return int(_t * float(MapConst.FIRE_FPS)) % MapConst.FIRE_FRAMES


func water_frame() -> int:
	return int(_t * float(MapConst.FIRE_FPS)) % MapConst.WATER_LOW_FRAMES


func last_frame() -> int:
	return _frame


func _process(delta: float) -> void:
	step(delta)


#Advances the clock by delta and writes the fire and water frames that changed.
func step(delta: float) -> void:
	_t = fmod(_t + delta, MapConst.WATER_LOW_LOOP_S)
	var f: int = frame()
	if f != _frame:
		_frame = f
		MapUniforms.set_anim_frame(f)
	var w: int = water_frame()
	if w != _water_frame:
		_water_frame = w
		MapUniforms.set_water_frame(w)
