class_name MapTickTiming extends RefCounted
#Phase ms and call counts of the last clock tick while timing is on (start); off, every call returns at once.
#ClockRunner.tick opens a tick; timed sections add to it until the next tick opens, so LABELS also holds refreshes queued
#by camera moves after the tick and ZONES/STEP hold accounting slices of later frames. A section opened while another
#runs is held by it: held ms counts toward the holder's phase ms and self_ms leaves it out. suspend and resume stop the
#open sections across an awaited frame, so each frame holds only its own ms. The F9 readout, the --map-tick-timing
#and --hud-tick-timing probes read it.

const TICK: StringName = &"tick"
const PROCESS: StringName = &"process_until"
const POSTING: StringName = &"posting"
const HIRE: StringName = &"hire"
const SCHEDULER: StringName = &"scheduler"
const MANAGERS: StringName = &"managers"
const VIEWS: StringName = &"views"
const TICKED: StringName = &"ticked"
const DAY: StringName = &"day_changed"
const MAP_CLOCK: StringName = &"map_clock"
const ZONES: StringName = &"zones"
const STEP: StringName = &"step_one"
const BUILD: StringName = &"build"
const PUSH: StringName = &"push"
const LABELS: StringName = &"labels"
const CAMP_UPLOAD: StringName = &"camp_upload"

static var _on: bool = false
static var _ms: Dictionary = {}
static var _held: Dictionary = {}
static var _n: Dictionary = {}
static var _ticks: int = 0
#Phase -> self ms since start, kept across ticks so a frame that opens a tick still reads its whole work.
static var _self_tot: Dictionary = {}
#Open sections, bottom first: phase, the phase that held it when it opened (&"" none), and the usec its running
#segment started (-1 while suspended).
static var _open: Array[StringName] = []
static var _par: Array[StringName] = []
static var _seg: PackedInt64Array = PackedInt64Array()


#Turns timing on with no tick open.
static func start() -> void:
	_on = true
	_ticks = 0
	_self_tot = {}
	_clear()


static func stop() -> void:
	_on = false


static func enabled() -> bool:
	return _on


#Opens a tick: clears the phases and open sections of the last one.
static func begin() -> void:
	if not _on:
		return
	_ticks += 1
	_clear()


static func _clear() -> void:
	_ms = {}
	_held = {}
	_n = {}
	_open.clear()
	_par.clear()
	_seg.clear()


#Ticks opened since start.
static func ticks() -> int:
	return _ticks


#Opens a section of phase, held by the innermost running section.
static func enter(phase: StringName) -> void:
	if not _on:
		return
	var top: int = _open.size() - 1
	_par.append(_open[top] if top >= 0 and _seg[top] >= 0 else &"")
	_open.append(phase)
	_seg.append(Time.get_ticks_usec())


#Closes the innermost open section of phase, adds its running ms and counts one call; no open section, no-op.
static func leave(phase: StringName) -> void:
	if not _on:
		return
	var k: int = _open.rfind(phase)
	if k < 0:
		return
	_credit(k, Time.get_ticks_usec())
	_n[phase] = int(_n.get(phase, 0)) + 1
	_open.remove_at(k)
	_par.remove_at(k)
	_seg.remove_at(k)


#Adds the ms since the running segment of open section k began to its phase and to its holder's held ms.
static func _credit(k: int, now: int) -> void:
	if _seg[k] < 0:
		return
	var ms: float = (now - _seg[k]) / 1000.0
	_ms[_open[k]] = float(_ms.get(_open[k], 0.0)) + ms
	_self_tot[_open[k]] = float(_self_tot.get(_open[k], 0.0)) + ms
	if _par[k] != &"":
		_held[_par[k]] = float(_held.get(_par[k], 0.0)) + ms
		_self_tot[_par[k]] = float(_self_tot.get(_par[k], 0.0)) - ms
	_seg[k] = now


#Adds the running ms of every open section and stops their clocks before an awaited frame; sections opened until
#resume have no holder.
static func suspend() -> void:
	if not _on:
		return
	var now: int = Time.get_ticks_usec()
	for k: int in _open.size():
		_credit(k, now)
		_seg[k] = -1


#Restarts the clocks suspend stopped.
static func resume() -> void:
	if not _on:
		return
	var now: int = Time.get_ticks_usec()
	for k: int in _open.size():
		if _seg[k] < 0:
			_seg[k] = now


#Counts one call of phase with no time.
static func mark(phase: StringName) -> void:
	if _on:
		_n[phase] = int(_n.get(phase, 0)) + 1


static func phases() -> Dictionary:
	return _ms.duplicate()


#Phase -> ms of the sections it held.
static func held() -> Dictionary:
	return _held.duplicate()


#Phase -> self ms since start; the difference of two reads is the self ms of each phase between them.
static func self_totals() -> Dictionary:
	return _self_tot.duplicate()


#Timed calls of phase since the tick opened.
static func count(phase: StringName) -> int:
	return int(_n.get(phase, 0))


#Ms of phase less the ms of the sections it held, never below 0.
static func self_ms(phase: StringName) -> float:
	return maxf(float(_ms.get(phase, 0.0)) - float(_held.get(phase, 0.0)), 0.0)


#[phase, self ms] of the longest phase of the last tick; [&"", 0.0] before the first tick.
static func longest() -> Array:
	var best: Array = [&"", 0.0]
	for phase: StringName in _ms:
		var ms: float = self_ms(phase)
		if ms > float(best[1]):
			best = [phase, ms]
	return best
