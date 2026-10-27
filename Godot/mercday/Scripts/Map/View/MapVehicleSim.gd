class_name MapVehicleSim extends Node
#Ambient and merc vehicle poses at the clock minute: eased over a tick of <= EASE_MAX_STEP minutes, snapped above,
#except the after-hours jump to DAY_START. _process runs only while easing a mover in the window; else no work, no emit.
#Ambient vehicles yield at a zone that holds a moving merc vehicle; the delay drains at their next stop segment.
#Coaches also hold at a CROSSING a moving train holds; trains wait only while already stopped.
#Coaches also wait at a zone a moving ambient coach holds. The dawn slide eases over EASE_DAWN_S.

signal poses_changed

const EASE_S: float = 1.0
const EASE_DAWN_S: float = 3.0
#A jump longer than this, or backwards, clears every delay instead of stepping through it.
const RESET_MIN: int = 1440

var _table: MapVehicleTimetable = null
var _zones: MapVehicleZones = null
var _merc: MapMercVehicles = null
var _clock: ClockRunner = null
var _kinds: Array[StringName] = []
var _liveries: PackedStringArray = PackedStringArray()
var _delay: PackedInt32Array = PackedInt32Array()
var _yield: PackedByteArray = PackedByteArray()
var _eff_from: PackedFloat32Array = PackedFloat32Array()
var _eff_to: PackedFloat32Array = PackedFloat32Array()
var _trains: PackedInt32Array = PackedInt32Array()  #train rows with a crossing; index k matches the two lists below
var _cross_km: Array[PackedFloat32Array] = []
var _cross_zone: Array[PackedInt32Array] = []
var _acc: int = -1
var _from: float = 0.0
var _to: float = -1.0
var _k: float = 1.0
var _ease_s: float = EASE_S
var _push_t: float = 0.0
var _tail_moving: bool = false
var _poses: Array[Dictionary] = []
var _seen: Array[Dictionary] = [{}]  #window poses of the last emit; [{}] matches no pose list, so the first push emits
var _window: Rect2 = Rect2()

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	set_process(false)

func setup(table: MapVehicleTimetable, zones: MapVehicleZones, merc: MapMercVehicles) -> void:
	_table = table
	_zones = zones
	_merc = merc
	var n: int = table.count() if table != null else 0
	_kinds.clear()
	_liveries.clear()
	_trains.clear()
	_cross_km.clear()
	_cross_zone.clear()
	for i: int in n:
		var r: Dictionary = table.row(i)
		_kinds.append(StringName(str(r.get("kind", "coach"))))
		_liveries.append(str(r.get("livery", "")))
		if _kinds[i] == &"train":
			_index_crossings(i)
	_delay.resize(n)
	_delay.fill(0)
	_yield.resize(n)
	_yield.fill(0)
	_eff_from.resize(n)
	_eff_to.resize(n)
	_acc = -1
	_to = -1.0
	set_process(false)

#Passes of train row i over CROSSING zones: km where a path segment meets the zone disc, with the zone id.
func _index_crossings(i: int) -> void:
	if _zones == null:
		return
	var r: Dictionary = _table.row(i)
	var flat: PackedFloat32Array = PackedFloat32Array(r.get("path", []) as Array)
	var cum: PackedFloat32Array = PackedFloat32Array(r.get("cum_km", []) as Array)
	var n: int = mini(flat.size() >> 1, cum.size())
	var kms: PackedFloat32Array = PackedFloat32Array()
	var ids: PackedInt32Array = PackedInt32Array()
	for z: int in _zones.count():
		if not _zones.has_kind(z, MapVehicleZones.Kind.CROSSING):
			continue
		var c: Vector2 = _zones.center(z)
		for j: int in range(1, n):
			var a: Vector2 = Vector2(flat[j * 2 - 2], flat[j * 2 - 1])
			var b: Vector2 = Vector2(flat[j * 2], flat[j * 2 + 1])
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(c, a, b)
			if q.distance_to(c) <= _zones.radius_of(z):
				kms.append(lerpf(cum[j - 1], cum[j], a.distance_to(q) / maxf(a.distance_to(b), 0.001)))
				ids.append(z)
	if not ids.is_empty():
		_trains.append(i)
		_cross_km.append(kms)
		_cross_zone.append(ids)

func bind_clock(clock: ClockRunner) -> void:
	unbind_clock()
	_clock = clock
	if _clock != null:
		_clock.ticked.connect(_on_ticked)
		_clock.speed_changed.connect(_on_speed_changed)
	refresh(CampaignClock.now(), true)

func unbind_clock() -> void:
	if _clock != null and is_instance_valid(_clock) and _clock.ticked.is_connected(_on_ticked):
		_clock.ticked.disconnect(_on_ticked)
		_clock.speed_changed.disconnect(_on_speed_changed)
	_clock = null
	set_process(false)

func clock() -> ClockRunner: return _clock

#Moves the display to minute, from the last target minute as the step start (see _refresh).
func refresh(minute: int, snap: bool) -> void:
	_refresh(minute, snap, roundi(_to))

func poses() -> Array[Dictionary]:
	return _poses

func delays() -> PackedInt32Array:
	return _delay.duplicate()

#Image px rect from MapCamera.view_rect_changed grown by the layer train margin TRAIN_MARGIN_PX; an empty rect
#counts as the whole map. Re-pushes when its poses differ.
func set_window(r: Rect2) -> void:
	_window = r.grow(MapVehicleConst.TRAIN_MARGIN_PX) if r.has_area() else Rect2()
	_set_poses(_poses)

func moving_in_window() -> bool:
	return _any_moving(_poses)

func _process(delta: float) -> void:
	_k = minf(1.0, _k + delta / _ease_s)
	_push_t += delta
	if _push_t < MapVehicleConst.POSE_DT and _k < 1.0:
		return
	_push_t = 0.0
	var list: Array[Dictionary] = _build(_k)
	if _k >= 1.0 or not (_any_moving(list) or _tail_moving):
		_finish(list if _k >= 1.0 else _build(1.0))
		return
	_set_poses(list)

func _on_ticked(from_minute: int, to_minute: int) -> void:
	_refresh(to_minute, false, from_minute)

#A pause mid-ease lands on the target minute at once, with at most one emit.
func _on_speed_changed(speed: int) -> void:
	if speed == ClockRunner.Speed.PAUSE and is_processing():
		_finish(_build(1.0))

#Eases from the display minute when minute - from_minute is 0..EASE_MAX_STEP or the after-hours jump to DAY_START;
#snaps when asked, first, when from_minute is not the last target, or nothing moves.
func _refresh(minute: int, snap: bool, from_minute: int) -> void:
	var first: bool = _to < 0.0
	var start: float = float(minute) if first else lerpf(_from, _to, _k)
	for i: int in _delay.size():
		_eff_from[i] = lerpf(_eff_from[i], _eff_to[i], _k) if not first else float(minute)
	_account(minute)
	for i: int in _delay.size():
		_eff_to[i] = float(minute - _delay[i])
	var was_moving: bool = moving_in_window()
	var shown: int = roundi(_to)
	_from = start
	_to = float(minute)
	var target: Array[Dictionary] = _build(1.0)
	_tail_moving = _any_moving(target)
	var dawn: bool = ClockRunner.is_after_hours(from_minute) and minute - from_minute <= 840 \
			and TrynnCalendar.minute_of_day(minute) == ClockRunner.DAY_START
	var jump: bool = minute < from_minute or shown != from_minute \
			or (minute - from_minute > MapVehicleConst.EASE_MAX_STEP and not dawn)
	if snap or first or jump or not (was_moving or _tail_moving):
		_finish(target)
		return
	var left: float = (1.0 - _k) * _ease_s if is_processing() and _k < 1.0 else 0.0
	_k = 0.0
	_push_t = 0.0
	_ease_s = maxf(EASE_DAWN_S if dawn else EASE_S, left)
	set_process(true)

func _finish(list: Array[Dictionary]) -> void:
	_k = 1.0
	set_process(false)
	_set_poses(list)

func _any_moving(list: Array[Dictionary]) -> bool:
	var whole: bool = not _window.has_area()
	for p: Dictionary in list:
		if bool(p["moving"]) and (whole or _window.has_point(p["img"])):
			return true
	return false

#Ambient poses at the eased effective minutes plus merc poses at the eased clock minute.
func _build(k: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n: int = _delay.size()
	for i: int in n:
		var p: Dictionary = _table.pose_at(i, roundi(lerpf(_eff_from[i], _eff_to[i], k)))
		var yielding: bool = _yield[i] != 0 and (k >= 1.0 or _eff_from[i] == _eff_to[i])
		if yielding:
			p["moving"] = false
		var state: int = MapVehicleConst.Ambient.MOVING if bool(p["moving"]) else MapVehicleConst.Ambient.STOPPED
		p["state"] = MapVehicleConst.Ambient.YIELDING if yielding else state
		p["id"] = i
		p["kind"] = _kinds[i]
		p["livery"] = _liveries[i]
		p["entry_id"] = -1
		p["shared"] = 0
		out.append(p)
	if _merc != null:
		for p: Dictionary in _merc.pose_at(roundi(lerpf(_from, _to, k))):
			p["id"] = n + int(p.get("id", 0))
			p["livery"] = "merc"
			out.append(p)
	return out

#Stores list; emits poses_changed only when a pose in the window (or one that left it) differs in any field.
func _set_poses(list: Array[Dictionary]) -> void:
	_poses = list
	var whole: bool = not _window.has_area()
	var seen: Array[Dictionary] = []
	for p: Dictionary in list:
		if whole or _window.has_point(p["img"]):
			seen.append(p)
	if seen == _seen:
		return
	_seen = seen
	poses_changed.emit()

#Steps the yield delays to minute in STEP_CHECK_MIN substeps.
func _account(minute: int) -> void:
	if _acc < 0 or minute < _acc or minute - _acc > RESET_MIN or _table == null:
		_delay.fill(0)
		_yield.fill(0)
		_acc = minute
		return
	while _acc < minute:
		var dt: int = mini(MapVehicleConst.STEP_CHECK_MIN, minute - _acc)
		var held: PackedInt32Array = _merc_zones(_acc + dt)
		var trains: PackedInt32Array = _train_zones(_acc + dt)
		var coaches: PackedInt32Array = _coach_zones(_acc)
		if held.is_empty() and trains.is_empty() and coaches.is_empty() and _yield.count(1) == 0 \
				and _delay.count(0) == _delay.size():
			_acc += dt
			continue
		for i: int in _delay.size():
			_step_one(i, dt, held, trains, coaches)
		_acc += dt

#One substep for ambient vehicle i: hold still before a merc zone, or (coaches only) a train-held crossing or a zone a
#moving coach holds, else advance and drain at a stop. Trains hold only while already stopped: the zone ahead
#at departure, read at the substep end.
func _step_one(i: int, dt: int, held: PackedInt32Array, trains: PackedInt32Array, coaches: PackedInt32Array) -> void:
	var e: int = _acc - _delay[i]
	var train: bool = _kinds[i] == &"train"
	var none: bool = held.is_empty() and (train or (trains.is_empty() and coaches.is_empty()))
	var z: int = -1 if none or (train and _table.stop_left(i, e) == 0) else _table.zone_ahead(i, e + dt if train else e, _zones)
	if z >= 0 and (held.has(z) or (not train and (trains.has(z) or coaches.has(z)))):
		_delay[i] += dt
		_yield[i] = 1
		return
	_yield[i] = 0
	if _delay[i] > 0:
		var left: int = _table.stop_left(i, e + dt)
		_delay[i] -= mini(_delay[i], left)

#Zones that hold a moving merc vehicle at minute.
func _merc_zones(minute: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if _merc == null or _zones == null or _merc.link_count() == 0:
		return out
	for p: Dictionary in _merc.pose_at(minute):
		if not bool(p["moving"]):
			continue
		var z: int = _zones.zone_at(MapSpace.img_to_map(p["img"]))
		if z >= 0 and not out.has(z):
			out.append(z)
	return out

#Zones that hold an ambient coach moving at its effective minute and not yielding; a yielding coach frees its
#zone. Taken at the substep start, the minute zone_ahead reads, so a coach never holds itself.
func _coach_zones(minute: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if _zones == null:
		return out
	for j: int in _kinds.size():
		if _kinds[j] == &"train" or _yield[j] != 0 or _table.stop_left(j, minute - _delay[j]) > 0:
			continue
		var p: Dictionary = _table.pose_at(j, minute - _delay[j])
		if not bool(p["moving"]):
			continue
		var z: int = _zones.zone_at(MapSpace.img_to_map(p["img"]))
		if z >= 0 and not out.has(z):
			out.append(z)
	return out

#CROSSING zones a moving train holds at minute: a car centre within CROSS_CAR_PX, or the engine front within
#CROSS_ENGINE_PX before the crossing along its run (front = km rising, km - L falling).
func _train_zones(minute: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var reach: float = MapConst.km(MapVehicleConst.CROSS_ENGINE_PX)
	var tail: float = MapConst.km(MapTrainConsist.length_px())
	for k: int in _trains.size():
		var t: int = _trains[k]
		var e: int = minute - _delay[t]
		var p: Dictionary = _table.pose_at(t, e)
		if not bool(p["moving"]):
			continue
		var km: float = float(p["km"])
		var dir: float = signf(float(_table.pose_at(t, e + 1)["km"]) - km)
		var front: float = km if dir > 0.0 else km - tail
		var cars: PackedVector3Array = p.get("cars", PackedVector3Array())
		for m: int in _cross_zone[k].size():
			var z: int = _cross_zone[k][m]
			var ahead: float = (_cross_km[k][m] - front) * dir
			var hit: bool = dir != 0.0 and ahead >= 0.0 and ahead <= reach
			var c: Vector2 = MapSpace.map_to_img(_zones.center(z))
			for car: Vector3 in cars:
				hit = hit or Vector2(car.x, car.y).distance_to(c) <= MapVehicleConst.CROSS_CAR_PX
			if hit and not out.has(z):
				out.append(z)
	return out
