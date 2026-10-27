class_name MapAnimClock extends Node

#Fire frame clock. Runs only while a token is held; idle otherwise.

var _tokens: Dictionary = {}
var _t: float = 0.0
var _frame: int = -1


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


func frame() -> int:
	return int(_t * float(MapConst.FIRE_FPS)) % MapConst.FIRE_FRAMES


func last_frame() -> int:
	return _frame


func _process(delta: float) -> void:
	_t = fmod(_t + delta, float(MapConst.FIRE_FRAMES) / float(MapConst.FIRE_FPS))
	var f: int = frame()
	if f == _frame:
		return
	_frame = f
	MapUniforms.set_anim_frame(f)
