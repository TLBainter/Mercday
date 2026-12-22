class_name LoadPace
extends RefCounted

#The hand a LoadStep works through. Built with a SceneTree it is driven: frame() gives the screen a frame, due() says when
#a slice has used its time, and run() puts one frame after every step. Built with none it is inline: frame() never waits,
#due() is false and run_inline() runs the steps back to back, so a node that builds itself in _ready is whole when add_child
#returns.

signal step_started(index: int, count: int, row: StringName)
signal progressed(fraction: float)
signal _resume

#Milliseconds of work a slice may use before due() asks for a frame.
const SLICE_MSEC: float = 20.0

var driven: bool = false
#True after stop(): frame() and drawn() return at once and run() returns after the running step.
var stopped: bool = false
#Bar weight by row; a row it does not name weighs nothing in progress().
var weights: Dictionary = {}
#The least weight progress() divides by, for a run whose later steps are not expected yet; 0 divides by the expected rows.
var floor_total: float = 0.0
#One {row, work, msec} entry per step that has run, in order; work is the script file and function of the step and msec is
#the longest stretch of the step that ran without a frame.
var timings: Array[Dictionary] = []
var _tree: SceneTree = null
var _slice_from: int = 0
var _step_longest: float = 0.0
#Steps per row over every run so far, steps of each row ended, and the row and fraction of the running step.
var _row_steps: Dictionary = {}
var _row_done: Dictionary = {}
var _row: StringName = &""
var _fraction: float = 0.0
var _best: float = 0.0
var _expected: Dictionary = {}


func _init(tree: SceneTree = null) -> void:
	_tree = tree
	driven = tree != null
	_slice_from = Time.get_ticks_usec()


#fraction 0 to 1 through the current step.
func report(fraction: float) -> void:
	_fraction = clampf(fraction, 0.0, 1.0)
	progressed.emit(_fraction)


#True when driven and the slice has used SLICE_MSEC; a looping step awaits frame() when it is.
func due() -> bool:
	return driven and _slice_msec() >= SLICE_MSEC


#Driven: waits for the next process frame and starts a new slice. Inline: returns at once.
func frame() -> void:
	if not driven or stopped:
		return
	_close_slice()
	await _wait(_tree.process_frame)
	_slice_from = Time.get_ticks_usec()


#Driven: waits until the frame after the next presented one, or one frame while the window cannot draw (headless,
#minimized). Inline: returns at once.
func drawn() -> void:
	if not driven or stopped:
		return
	_close_slice()
	if DisplayServer.window_can_draw():
		await _wait(RenderingServer.frame_post_draw)
		if stopped:
			return
	await _wait(_tree.process_frame)
	_slice_from = Time.get_ticks_usec()


#Ends a driven run that will not see its frames, as when its tree closes: the pending wait returns now, the running step
#goes on with frames that return at once, and run() returns after it, so no wait outlives the run.
func stop() -> void:
	stopped = true
	if not driven:
		return
	for sig: Signal in [_tree.process_frame, RenderingServer.frame_post_draw]:
		if sig.is_connected(_wake):
			sig.disconnect(_wake)
	_resume.emit()


#Counts the steps into progress() ahead of their run, so the bar knows every row a later run adds; a step counts once.
func expect(steps: Array[LoadStep]) -> void:
	for step: LoadStep in steps:
		if not _expected.has(step):
			_expected[step] = true
			_row_steps[step.row] = int(_row_steps.get(step.row, 0)) + 1


#0 to 1 over every expected step: each row holds its weight's share and fills by its steps ended plus the fraction of
#its running step. It never goes back, even when expect() adds rows, and it is 1.0 only once every step has ended.
func progress() -> float:
	var total: float = 0.0
	var done: float = 0.0
	var open: bool = false
	for row: StringName in _row_steps:
		var weight: float = float(weights.get(row, 0.0))
		var count: int = int(_row_steps[row])
		var ended: float = float(_row_done.get(row, 0))
		if ended < count:
			open = true
		if row == _row and ended < count:
			ended += _fraction
		total += weight
		done += weight * ended / float(count)
	total = maxf(total, floor_total)
	var ratio: float = done / total if total > 0.0 else 0.0
	_best = maxf(_best, minf(ratio, 0.999 if open else 1.0))
	return _best


#Runs the steps in order with a frame after each one; the caller awaits it.
func run(steps: Array[LoadStep]) -> void:
	expect(steps)
	for i: int in steps.size():
		_begin(i, steps.size(), steps[i])
		await steps[i].work.call(self)
		_end(steps[i])
		if stopped:
			return
		await frame()


#Runs the steps in order with no frame between them; only for a pace built with no tree.
func run_inline(steps: Array[LoadStep]) -> void:
	expect(steps)
	for i: int in steps.size():
		_begin(i, steps.size(), steps[i])
		steps[i].work.call(self)
		_end(steps[i])


#The slowest step so far as {row, msec}; empty before the first step ends.
func slowest() -> Dictionary:
	var worst: Dictionary = {}
	for t: Dictionary in timings:
		if worst.is_empty() or float(t["msec"]) > float(worst["msec"]):
			worst = t
	return worst


#A work that wraps another callable bound to it, as a gate does, is named by the callable it wraps.
func _work_name(step: LoadStep) -> String:
	var work: Callable = step.work
	var inner: Callable = work
	while inner.is_valid():
		work = inner
		inner = Callable()
		for arg: Variant in work.get_bound_arguments():
			if arg is Callable:
				inner = arg
	var source: Object = work.get_object()
	var script: Script = source as Script if source is Script else null
	if script == null and source != null:
		script = source.get_script() as Script
	var file: String = script.resource_path.get_file() if script != null else ""
	return "%s:%s" % [file, work.get_method()]


func _wait(sig: Signal) -> void:
	sig.connect(_wake, CONNECT_ONE_SHOT)
	await _resume


func _wake() -> void:
	_resume.emit()


func _slice_msec() -> float:
	return float(Time.get_ticks_usec() - _slice_from) / 1000.0


func _close_slice() -> void:
	_step_longest = maxf(_step_longest, _slice_msec())


func _begin(index: int, count: int, step: LoadStep) -> void:
	_row = step.row
	_fraction = 0.0
	step_started.emit(index, count, step.row)
	report(0.0)
	_slice_from = Time.get_ticks_usec()
	_step_longest = 0.0


func _end(step: LoadStep) -> void:
	_close_slice()
	timings.append({"row": step.row, "work": _work_name(step), "msec": _step_longest})
	_row_done[step.row] = int(_row_done.get(step.row, 0)) + 1
	_row = &""
	report(1.0)
