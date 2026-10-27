class_name MapDayNight extends Node

const NIGHT_EASE_SEC: float = 0.8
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


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_process(false)


static func night_at(minute_of_day: int) -> float:
	var m: int = posmod(minute_of_day, 1440)
	var dusk: int = MapConst.NIGHT_START_MIN - MapConst.NIGHT_RAMP_MIN
	var ramp: float = float(MapConst.NIGHT_RAMP_MIN)
	if m >= MapConst.NIGHT_START_MIN or m < MapConst.NIGHT_END_MIN:
		return 1.0
	if m >= dusk and m < MapConst.NIGHT_START_MIN:
		return float(m - dusk) / ramp
	if m >= MapConst.NIGHT_END_MIN and m < MapConst.NIGHT_END_MIN + MapConst.NIGHT_RAMP_MIN:
		return 1.0 - float(m - MapConst.NIGHT_END_MIN) / ramp
	return 0.0


static func daylight_at(minute_of_day: int) -> Vector3:
	var m: float = float(posmod(minute_of_day, 1440))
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
	var minute_of_day: int = TrynnCalendar.minute_of_day(minute)
	_target = night_at(minute_of_day)
	_day_target = daylight_at(minute_of_day)
	if snap or _is_settled():
		_snap()
	else:
		set_process(true)
	_commit()


func target() -> float:
	return _target


func day_last_written() -> Vector3:
	return _day_written


func shown() -> float:
	return _shown


func last_written() -> float:
	return _written


func _process(delta: float) -> void:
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


func _snap() -> void:
	_shown = _target
	_vel = 0.0
	_day_shown = _day_target
	_day_vel = Vector3.ZERO
	set_process(false)


func _commit(final: bool = false) -> void:
	var edge: bool = _shown != _written and (_shown == 0.0 or _shown == 1.0)
	if _written < 0.0 or absf(_shown - _written) >= MapConst.NIGHT_DIRTY_STEP or edge:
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
	refresh(to_minute)
