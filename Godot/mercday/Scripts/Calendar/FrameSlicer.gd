class_name FrameSlicer
#Spreads the clock's long settles over frames. While armed, a checkpoint that finds BUDGET_USEC of this
#frame's work gone waits for the next frame, so the order of effects stays the same and only their frame moves.

const BUDGET_USEC: int = 6000

#False runs every checkpoint straight through in one frame.
static var enabled: bool = true
#Usec source every reading of the slicer comes from; longest_usec and paused_usec are in its units, so a caller that
#subtracts paused_usec from wall time reads Time.get_ticks_usec only while this default clock is set.
static var clock: Callable = Time.get_ticks_usec
#Longest stretch of armed work one frame held, in usec, since reset_stats.
static var longest_usec: int = 0
#Frames waited since reset_stats.
static var slices: int = 0
#Clock usec spent waiting in pause since the outermost arm.
static var paused_usec: int = 0

static var _depth: int = 0
static var _frame: int = -1
static var _opened: int = 0
static var _mark: int = 0
static var _widest: int = 0


static func arm() -> void:
	if _depth == 0:
		paused_usec = 0
		_widest = 0
		_open()
	_depth += 1


static func disarm() -> void:
	if _depth <= 0:
		return
	_depth -= 1
	if _depth == 0:
		_measure()


#True while a settle is under way, including while it waits out a frame.
static func is_armed() -> bool:
	return _depth > 0


static func reset_stats() -> void:
	longest_usec = 0
	slices = 0


#True when armed, enabled and this frame's work, plus one more stretch as long as the longest since the outermost
#arm (at most half the budget), would pass the budget.
static func due() -> bool:
	if _depth <= 0:
		return false
	var spent: int = _measure()
	var now: int = _now()
	_widest = maxi(_widest, now - _mark)
	_mark = now
	@warning_ignore("integer_division")
	return enabled and spent + mini(_widest, BUDGET_USEC / 2) >= BUDGET_USEC


#Waits out a frame when due; tick timing sections stop across the wait.
static func checkpoint() -> void:
	if not due():
		return
	MapTickTiming.suspend()
	await pause()
	MapTickTiming.resume()


#Waits one frame and opens a fresh slice.
static func pause() -> void:
	slices += 1
	var start: int = _now()
	await (Engine.get_main_loop() as SceneTree).process_frame
	paused_usec += _now() - start
	_open()


static func _open() -> void:
	_frame = Engine.get_process_frames()
	_opened = _now()
	_mark = _opened


#Usec of armed work this frame so far; a new frame reached without a pause starts its own slice.
static func _measure() -> int:
	if Engine.get_process_frames() != _frame:
		_open()
		return 0
	var spent: int = _now() - _opened
	longest_usec = maxi(longest_usec, spent)
	return spent


static func _now() -> int:
	return int(clock.call())
