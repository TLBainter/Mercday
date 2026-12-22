class_name MapDayNight extends Node
#Night, daylight and late night uniforms from the campaign minute. A clock tick of INTERP_MAX_MIN minutes or fewer
#walks the curves from the shown minute to the new one over TICK_S, so each frame shows a fractional minute; a longer
#jump, or a tick while that ease runs, eases the night and daylight values over NIGHT_EASE_SEC instead.
#_process runs only while either moves.

const NIGHT_EASE_SEC: float = 0.8
const TICK_S: float = 1.0
const INTERP_MAX_MIN: float = 180.0
const EASE_DONE: float = 0.001
const FIRE_TOKEN: StringName = &"fire"

var _anim: MapAnimClock = null
var _sprites: MapInstanceLayer = null
var _clock: ClockRunner = null
var _target: float = 0.0
var _shown: float = 0.0
var _vel: float = 0.0
var _written: float = -1.0
var _day_target: Vector3 = Vector3.ONE
var _day_shown: Vector3 = Vector3.ONE
var _day_vel: Vector3 = Vector3.ZERO
var _day_written: Vector3 = -Vector3.ONE
var _held: bool = false
var _has_minute: bool = false
var _easing: bool = false
var _from_min: float = 0.0
var _to_min: float = 0.0
var _tick_t: float = 1.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_process(false)


#Minute of day, fraction kept, of a fractional campaign minute.
static func of_day(minute: float) -> float:
	var whole: float = floorf(minute)
	return float(TrynnCalendar.minute_of_day(int(whole))) + (minute - whole)


#1 at night, 0 by day; the dusk and dawn ramps follow a smoothstep over NIGHT_RAMP_MIN and pass 0.5 at their middle.
static func night_at(minute_of_day: float) -> float:
	var m: float = fposmod(minute_of_day, 1440.0)
	var dusk: float = float(MapConst.NIGHT_START_MIN - MapConst.NIGHT_RAMP_MIN)
	var ramp: float = float(MapConst.NIGHT_RAMP_MIN)
	if m >= MapConst.NIGHT_START_MIN or m < MapConst.NIGHT_END_MIN:
		return 1.0
	if m >= dusk and m < MapConst.NIGHT_START_MIN:
		return smoothstep(0.0, 1.0, (m - dusk) / ramp)
	if m >= MapConst.NIGHT_END_MIN and m < MapConst.NIGHT_END_MIN + MapConst.NIGHT_RAMP_MIN:
		return 1.0 - smoothstep(0.0, 1.0, (m - MapConst.NIGHT_END_MIN) / ramp)
	return 0.0


#Share of window light gone out: rises from LATE_RISE_MIN to LATE_FULL_MIN, holds, falls back by LATE_END_MIN.
#Key minutes past 1440 fall after midnight.
static func night_late_at(minute_of_day: float) -> float:
	var m: float = fposmod(minute_of_day, 1440.0)
	if m < MapConst.LATE_RISE_MIN:
		m += 1440.0
	if m <= MapConst.LATE_FULL_MIN:
		return clampf((m - MapConst.LATE_RISE_MIN) / float(MapConst.LATE_FULL_MIN - MapConst.LATE_RISE_MIN), 0.0, 1.0)
	if m <= MapConst.LATE_HOLD_MIN:
		return 1.0
	return clampf((MapConst.LATE_END_MIN - m) / float(MapConst.LATE_END_MIN - MapConst.LATE_HOLD_MIN), 0.0, 1.0)


static func daylight_at(minute_of_day: float) -> Vector3:
	var m: float = fposmod(minute_of_day, 1440.0)
	var keys: Array[Vector4] = MapConst.DAYLIGHT_KEYS
	for i: int in range(1, keys.size()):
		if m <= keys[i].x:
			var a: Vector4 = keys[i - 1]
			var b: Vector4 = keys[i]
			var t: float = (m - a.x) / (b.x - a.x)
			return Vector3(lerpf(a.y, b.y, t), lerpf(a.z, b.z, t), lerpf(a.w, b.w, t))
	var last: Vector4 = keys[keys.size() - 1]
	return Vector3(last.y, last.z, last.w)


func bind(anim: MapAnimClock, sprites: MapInstanceLayer) -> void:
	if _sprites != null and is_instance_valid(_sprites) and _sprites.visible_changed.is_connected(_apply_token):
		_sprites.visible_changed.disconnect(_apply_token)
	_set_held(false)
	_anim = anim
	_sprites = sprites
	if _sprites != null:
		_sprites.visible_changed.connect(_apply_token)
	_apply_token()


func bind_clock(clock: ClockRunner) -> void:
	unbind_clock()
	_clock = clock
	if _clock != null:
		_clock.ticked.connect(_on_ticked)
	refresh(CampaignClock.now(), true)


func unbind_clock() -> void:
	if _clock != null and is_instance_valid(_clock) and _clock.ticked.is_connected(_on_ticked):
		_clock.ticked.disconnect(_on_ticked)
	_clock = null
	_set_held(false)


func refresh(minute: int, snap: bool = false) -> void:
	var to: float = float(minute)
	var cur: float = shown_minute()
	var od: float = of_day(to)
	_target = night_at(od)
	_day_target = daylight_at(od)
	var walk: bool = not snap and _has_minute and not _easing and absf(to - cur) <= INTERP_MAX_MIN
	_has_minute = true
	if walk:
		_from_min = cur
		_to_min = to
		_vel = 0.0
		_day_vel = Vector3.ZERO
		var moves: bool = not _curves_equal(of_day(cur), od) or not _curves_equal(of_day((cur + to) * 0.5), od)
		_tick_t = 0.0 if moves else 1.0
		set_process(moves)
		if not moves:
			_eval(to)
		_commit()
		return
	_from_min = to
	_to_min = to
	_tick_t = 1.0
	_write_late(od)
	if snap or _is_settled():
		_snap()
	else:
		_easing = true
		set_process(true)
	_commit()


#The campaign minute the curves show, fractional while a tick walks.
func shown_minute() -> float:
	return lerpf(_from_min, _to_min, _tick_t)


func target() -> float:
	return _target


func day_last_written() -> Vector3:
	return _day_written


func shown() -> float:
	return _shown


func last_written() -> float:
	return _written


func _process(delta: float) -> void:
	if not _easing:
		_tick_t = minf(1.0, _tick_t + delta / TICK_S)
		_eval(shown_minute())
		var arrived: bool = _tick_t >= 1.0
		if arrived:
			set_process(false)
		_commit(arrived)
		return
	var v: Vector2 = MapEase.smooth_damp(_shown, _target, _vel, NIGHT_EASE_SEC, delta)
	_shown = v.x
	_vel = v.y
	for axis: int in 3:
		var d: Vector2 = MapEase.smooth_damp(_day_shown[axis], _day_target[axis], _day_vel[axis], NIGHT_EASE_SEC, delta)
		_day_shown[axis] = d.x
		_day_vel[axis] = d.y
	var done: bool = _is_settled()
	if done:
		_snap()
	_commit(done)


func _is_settled() -> bool:
	return absf(_shown - _target) <= EASE_DONE and _day_shown.distance_to(_day_target) <= EASE_DONE


func _eval(minute: float) -> void:
	var od: float = of_day(minute)
	_shown = night_at(od)
	_day_shown = daylight_at(od)
	_write_late(od)


func _write_late(minute_of_day: float) -> void:
	MapUniforms.set_night_late(snappedf(night_late_at(minute_of_day), MapConst.LATE_DIRTY_STEP))


static func _curves_equal(a: float, b: float) -> bool:
	return night_at(a) == night_at(b) and daylight_at(a) == daylight_at(b) 		and snappedf(night_late_at(a), MapConst.LATE_DIRTY_STEP) == snappedf(night_late_at(b), MapConst.LATE_DIRTY_STEP)


func _snap() -> void:
	_easing = false
	_shown = _target
	_vel = 0.0
	_day_shown = _day_target
	_day_vel = Vector3.ZERO
	set_process(false)


func _commit(final: bool = false) -> void:
	var edge: bool = _shown != _written and (_shown == 0.0 or _shown == 1.0)
	if _written < 0.0 or absf(_shown - _written) >= MapConst.NIGHT_DIRTY_STEP or edge or (final and _shown != _written):
		MapUniforms.set_night(_shown)
		_written = _shown
	var diff: Vector3 = (_day_shown - _day_written).abs()
	var moved: float = maxf(diff.x, maxf(diff.y, diff.z))
	if _day_written.x < 0.0 or moved >= MapConst.DAYLIGHT_DIRTY_STEP or (final and moved > 0.0):
		MapUniforms.set_daylight(_day_shown)
		_day_written = _day_shown
	_apply_token()


func _apply_token(_count: int = 0) -> void:
	var seen: bool = _sprites != null and is_instance_valid(_sprites) and _sprites.visible_count() > 0
	_set_held(_written >= 0.5 and seen)


func _set_held(want: bool) -> void:
	if _anim == null or not is_instance_valid(_anim):
		_held = false
	elif want != _held:
		_held = want
		(_anim.acquire if want else _anim.release).call(FIRE_TOKEN)


func _on_ticked(_from_minute: int, to_minute: int) -> void:
	MapTickTiming.enter(MapTickTiming.MAP_CLOCK)
	refresh(to_minute)
	MapTickTiming.leave(MapTickTiming.MAP_CLOCK)
