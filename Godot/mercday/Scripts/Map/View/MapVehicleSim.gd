class_name MapVehicleSim extends Node
#Ambient and merc vehicle poses at the clock minute: eased over a tick of <= EASE_MAX_STEP minutes, snapped above.
#Eases run over the real time between the last two unsnapped ticks, clamped to EASE_MIN_S..EASE_MAX_S; EASE_S before the
#second and after a speed change. Snap refreshes are not measured. A tick opens a yield accounting pass, one slice per
#frame (account_budget_ms; a pass longer than EASE_MAX_STEP up to LONG_SLICE_MS, ending within LONG_PASS_FRAMES); the
#display moves once it completes.
#_process runs only while easing a mover in the window or while a pass is open; else no emit.
#Ambient vehicles yield at a zone that holds a moving merc vehicle; the delay drains at their next stop segment.
#Coaches also hold at a CROSSING a moving train holds and at a zone a moving coach holds; trains wait only when stopped.

signal poses_changed

const EASE_S: float = 1.0
const EASE_MIN_S: float = 0.25
const EASE_MAX_S: float = 2.0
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
var _yield_shown: PackedByteArray = PackedByteArray()  #_yield as of the last completed pass; the poses read it
#Per row stop cache in effective minutes: [from, to) stands still with stop_left end - minute.
var _still_from: PackedInt32Array = PackedInt32Array()
var _still_to: PackedInt32Array = PackedInt32Array()
var _still_end: PackedInt32Array = PackedInt32Array()
#Row -> Vector3i(stop end, stop start, 1 when the stop holds a night minute and lies in or beside a town) of the last
#coach stop found.
var _halt_from: Dictionary = {}
#Row -> town zone runs of its path (town_runs), built at the first night stop of the row.
var _town_runs: Dictionary = {}
#Town zone the night stops are tested against; MapTownZone.load_default() when null.
var town_zone: MapTownZone = null
var _eff_from: PackedFloat32Array = PackedFloat32Array()
var _eff_to: PackedFloat32Array = PackedFloat32Array()
var _crossings: MapTrainCrossings = MapTrainCrossings.new()
var _yield_plan: MapTrainYield = null
var _dl_from: PackedFloat32Array = PackedFloat32Array()
var _dl_to: PackedFloat32Array = PackedFloat32Array()
var _coach_wins: Array[Dictionary] = []  #merc coach windows on the vehicle zones, from relink_windows
var _z_near: PackedInt32Array = PackedInt32Array()  #zones a merc coach enters within YIELD_AHEAD_MIN
var _acc: int = -1
var _from: float = 0.0
var _to: float = -1.0
var _k: float = 1.0
var _ease_s: float = EASE_S
var _tick_s: float = EASE_S
var _last_ms: int = -1
var _push_t: float = 0.0
var _tail_moving: bool = false
var _poses: Array[Dictionary] = []
var _seen: Array[Dictionary] = [{}]  #window poses of the last emit; [{}] matches no pose list, so the first push emits
var _changed: Rect2 = Rect2(Vector2.INF, Vector2.ZERO)
var _window: Rect2 = Rect2()
#Wall ms per frame for a clock tick's accounting pass; INF runs every pass in one call.
var account_budget_ms: float = MapVehicleConst.ACCOUNT_BUDGET_MS
#Open accounting pass: target minute, snap and from minute for the commit, the vehicle cursor in the substep at _acc
#(-1 before its zone scans) and that substep's zone lists.
var _pass_open: bool = false
var _pass_min: int = 0
var _pass_snap: bool = false
var _pass_from: int = 0
var _pass_long: bool = false
var _pass_slices: int = 0
var _pass_acc0: int = 0
var _pass_usec: int = 0
var _pass_frame: int = -1  #process frame the pass opened in; _process slices only in later frames
#Wall ms per accounted minute of the last completed pass of at most EASE_MAX_STEP minutes; negative before one.
var _ms_per_min: float = -1.0
#Wall ms per accounted minute of the last completed longer pass; negative before one.
var _long_ms_per_min: float = -1.0
var _cur: int = -1
var _z_merc: PackedInt32Array = PackedInt32Array()
var _z_train: PackedInt32Array = PackedInt32Array()
var _z_coach: PackedInt32Array = PackedInt32Array()
#Each zone list stays empty below its quiet clock minute, so its scan is skipped; a pass opening clears the windows and
#a delay or yield change of a coach or train clears that kind's. Off scans every substep; zone_scans counts scans run.
var scan_skip: bool = true
var zone_scans: int = 0
var _merc_quiet: int = -1
var _train_quiet: int = -1
var _coach_quiet: int = -1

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
	for i: int in n:
		var r: Dictionary = table.row(i)
		_kinds.append(StringName(str(r.get("kind", "coach"))))
		_liveries.append(str(r.get("livery", "")))
	_crossings = MapTrainCrossings.new(table, zones)
	_delay.resize(n)
	_delay.fill(0)
	_yield.resize(n)
	_yield.fill(0)
	_yield_shown = _yield.duplicate()
	_still_from.resize(n)
	_still_from.fill(0)
	_still_to = _still_from.duplicate()
	_still_end = _still_from.duplicate()
	_halt_from.clear()
	_town_runs.clear()
	_eff_from.resize(n)
	_eff_to.resize(n)
	_dl_from.resize(n)
	_dl_to.resize(n)
	_acc = -1
	_to = -1.0
	_tick_s = EASE_S
	_last_ms = -1
	_pass_open = false
	_cur = -1
	set_process(false)

#The crossing table built from the timetable and zones of the last setup.
func crossings() -> MapTrainCrossings:
	return _crossings

#Warps the train rows by plan (null: every row runs its timetable).
func set_yield_plan(plan: MapTrainYield) -> void:
	_yield_plan = plan

func yield_plan() -> MapTrainYield:
	return _yield_plan

#Reads the merc coach windows on the vehicle zones again, after a merc rebuild.
func relink_windows() -> void:
	_coach_wins.clear()
	if _merc != null and _zones != null:
		_coach_wins = _merc.disc_windows(_zones, [&"coach"] as Array[StringName])
	_merc_quiet = -1

#Effective minute of ambient row i at campaign minute m: the warped timetable minute of a planned train, less the delay.
func _eff(i: int, m: int) -> int:
	if _yield_plan != null and _yield_plan.has_knots(i):
		return floori(_yield_plan.eff(i, float(m))) - _delay[i]
	return m - _delay[i]

func _warped(i: int) -> bool:
	return _yield_plan != null and _yield_plan.has_knots(i)

func bind_clock(runner: ClockRunner) -> void:
	unbind_clock()
	_clock = runner
	if _clock != null:
		_clock.ticked.connect(_on_ticked)
		_clock.speed_changed.connect(_on_speed_changed)
	refresh(CampaignClock.now(), true)

func unbind_clock() -> void:
	if _clock != null and is_instance_valid(_clock) and _clock.ticked.is_connected(_on_ticked):
		_clock.ticked.disconnect(_on_ticked)
		_clock.speed_changed.disconnect(_on_speed_changed)
	_clock = null
	_close_pass()
	set_process(false)

func clock() -> ClockRunner: return _clock

#Moves the display to minute, from the last target minute as the step start (see _refresh), in one call.
func refresh(minute: int, snap: bool) -> void:
	_close_pass()
	_refresh(minute, snap, roundi(_to), INF)

#True while a clock tick's accounting pass waits for later frames.
func pass_open() -> bool:
	return _pass_open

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
	if _k < 1.0:
		_ease(delta)
	if _pass_open:
		if Engine.get_process_frames() != _pass_frame:
			_slice(account_budget_ms)
	elif _k >= 1.0:
		set_process(false)

func _ease(delta: float) -> void:
	_k = minf(1.0, _k + delta / _ease_s)
	_push_t += delta
	if _push_t < MapVehicleConst.POSE_DT and _k < 1.0:
		return
	_push_t = 0.0
	MapTickTiming.enter(MapTickTiming.BUILD)
	var list: Array[Dictionary] = _build(_k)
	if _k >= 1.0 or not (_any_moving(list) or _tail_moving):
		list = list if _k >= 1.0 else _build(1.0)
		MapTickTiming.leave(MapTickTiming.BUILD)
		_finish(list)
		return
	MapTickTiming.leave(MapTickTiming.BUILD)
	_set_poses(list)

func _on_ticked(from_minute: int, to_minute: int) -> void:
	MapTickTiming.enter(MapTickTiming.MAP_CLOCK)
	_close_pass()
	_refresh(to_minute, false, from_minute, account_budget_ms)
	MapTickTiming.leave(MapTickTiming.MAP_CLOCK)

#A pause finishes an open pass and lands a mid-ease display on the target minute at once, with at most one emit.
#Any speed change restarts the tick measure, so the first tick after it eases over EASE_S.
func _on_speed_changed(speed: int) -> void:
	_last_ms = -1
	_tick_s = EASE_S
	if speed != ClockRunner.Speed.PAUSE:
		return
	_close_pass()
	if _k < 1.0:
		_finish(_build(1.0))

#Opens an accounting pass to minute and runs its first budget_ms; the display moves once the pass completes.
func _refresh(minute: int, snap: bool, from_minute: int, budget_ms: float) -> void:
	if not snap:
		_measure(Time.get_ticks_msec())
	_pass_open = true
	_pass_min = minute
	_pass_snap = snap
	_pass_from = from_minute
	_cur = -1
	_merc_quiet = -1
	_train_quiet = -1
	_coach_quiet = -1
	if _acc < 0 or minute < _acc or minute - _acc > RESET_MIN or _table == null:
		_delay.fill(0)
		_yield.fill(0)
		_acc = minute
	_pass_long = minute - _acc > MapVehicleConst.EASE_MAX_STEP
	_pass_slices = 0
	_pass_acc0 = _acc
	_pass_usec = 0
	_pass_frame = Engine.get_process_frames()
	_slice(budget_ms)

func _close_pass() -> void:
	if _pass_open:
		_slice(INF)

func _slice(budget_ms: float) -> void:
	var t0: int = Time.get_ticks_usec()
	var done: bool = _account(_slice_budget(budget_ms))
	_pass_usec += Time.get_ticks_usec() - t0
	_pass_slices += 1
	if not done:
		set_process(true)
		return
	if _acc > _pass_acc0:
		var rate: float = _pass_usec / 1000.0 / float(_acc - _pass_acc0)
		if _pass_long:
			_long_ms_per_min = rate
		else:
			_ms_per_min = rate
	_pass_open = false
	_commit(_pass_min, _pass_snap, _pass_from)

#budget_ms for a pass of at most EASE_MAX_STEP minutes. A longer one splits its estimated rest evenly over the fewest
#frames left that fit it at LONG_SLICE_MS a slice, at least budget_ms; the slice at LONG_PASS_FRAMES runs the rest.
#The rate is this pass so far, else the last long pass ms per minute, else LONG_RATE_SEED of the day rate.
func _slice_budget(budget_ms: float) -> float:
	if not _pass_long or is_inf(budget_ms):
		return budget_ms
	var left: int = MapVehicleConst.LONG_PASS_FRAMES - _pass_slices
	if left <= 1:
		return INF
	var rate: float = _long_ms_per_min
	if _acc > _pass_acc0:
		rate = _pass_usec / 1000.0 / float(_acc - _pass_acc0)
	elif rate <= 0.0:
		rate = _ms_per_min * MapVehicleConst.LONG_RATE_SEED
	if rate <= 0.0:
		return MapVehicleConst.LONG_SLICE_MS
	var rest: float = rate * float(_pass_min - _acc)
	var frames: int = clampi(ceili(rest / MapVehicleConst.LONG_SLICE_MS), 1, left)
	return clampf(rest / float(frames), budget_ms, MapVehicleConst.LONG_SLICE_MS)

#Eases from the display minute when minute - from_minute is 0..EASE_MAX_STEP;
#snaps when asked, first, when from_minute is not the last target, or nothing moves.
func _commit(minute: int, snap: bool, from_minute: int) -> void:
	var first: bool = _to < 0.0
	var start: float = float(minute) if first else lerpf(_from, _to, _k)
	for i: int in _delay.size():
		_eff_from[i] = lerpf(_eff_from[i], _eff_to[i], _k) if not first else float(minute)
		_dl_from[i] = lerpf(_dl_from[i], _dl_to[i], _k) if not first else float(_delay[i])
	_yield_shown = _yield.duplicate()
	for i: int in _delay.size():
		_eff_to[i] = float(_eff(i, minute))
		_dl_to[i] = float(_delay[i])
	var was_moving: bool = moving_in_window()
	var shown: int = roundi(_to)
	_from = start
	_to = float(minute)
	MapTickTiming.enter(MapTickTiming.BUILD)
	var target: Array[Dictionary] = _build(1.0)
	MapTickTiming.leave(MapTickTiming.BUILD)
	_tail_moving = _any_moving(target)
	var jump: bool = minute < from_minute or shown != from_minute \
			or minute - from_minute > MapVehicleConst.EASE_MAX_STEP
	if snap or first or jump or not (was_moving or _tail_moving):
		_finish(target)
		return
	var left: float = (1.0 - _k) * _ease_s if _k < 1.0 else 0.0
	_k = 0.0
	_push_t = 0.0
	_ease_s = maxf(_tick_s, left)
	set_process(true)

#Records a refresh at now_ms; from the second on, _tick_s is the time since the one before, clamped.
func _measure(now_ms: int) -> void:
	if _last_ms >= 0:
		_tick_s = clampf((now_ms - _last_ms) / 1000.0, EASE_MIN_S, EASE_MAX_S)
	_last_ms = now_ms

func _finish(list: Array[Dictionary]) -> void:
	_k = 1.0
	set_process(_pass_open)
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
	var mk: float = lerpf(_from, _to, k)
	for i: int in n:
		var warped: bool = _warped(i)
		var e: float = lerpf(_eff_from[i], _eff_to[i], k)
		if warped:
			e = _yield_plan.eff(i, mk) - lerpf(_dl_from[i], _dl_to[i], k)
		var p: Dictionary = _table.pose_at(i, e)
		var yielding: bool = _yield_shown[i] != 0 and (k >= 1.0 or _eff_from[i] == _eff_to[i])
		if yielding or (warped and _yield_plan.standing(i, mk)):
			p["moving"] = false
		var state: int = MapVehicleConst.Ambient.MOVING if bool(p["moving"]) else MapVehicleConst.Ambient.STOPPED
		p["state"] = MapVehicleConst.Ambient.YIELDING if yielding else state
		p["id"] = i
		p["kind"] = _kinds[i]
		p["livery"] = _liveries[i]
		p["entry_id"] = -1
		p["shared"] = 0
		if _kinds[i] == &"coach" and not bool(p["moving"]) and not yielding:
			_night_halt(i, floori(lerpf(_eff_from[i], _eff_to[i], k)), p)
		out.append(p)
	if _merc != null:
		var m: float = lerpf(_from, _to, k)
		for p: Dictionary in _merc.pose_at(floori(m), m - floori(m)):
			p["id"] = n + int(p.get("id", 0))
			p["livery"] = MapVehicleConst.merc_livery(StringName(p.get("kind", &"")))
			out.append(p)
	return out

#Marks pose p of stopped coach row i at effective minute e. A stop that holds a minute of 22:00-06:00 and lies in a town
#zone run of the row path (_near_town) is hidden from its start to its end, tested once per stop by its first pose with
#an image point; a moving coach is never hidden by it. Inside 22:00-06:00 the pose is a night halt: night_halt true and
#camp_k ramping over CAMP_PULL_MIN from the later of the stop start and that 22:00 up to the stop end or 06:00.
func _night_halt(i: int, e: int, p: Dictionary) -> void:
	var end: int = e + _table.stop_left(i, e)
	if end <= e:
		return
	var memo: Vector3i = _halt_from.get(i, Vector3i(-1, -1, 0))
	if memo.x != end or memo.y > e:
		var start: int = _stop_start(i, e, end)
		var placed: bool = p.get("img") is Vector2
		memo = Vector3i(end, start, 1 if placed and _holds_night(start, end) and _near_town(i, p) else 0)
		if placed:
			_halt_from[i] = memo
	if memo.z != 0:
		p["hidden"] = true
	var dp: int = posmod(e, MapMercVehicles.DAY_MIN)
	if dp < MapVehicleConst.NIGHT_HALT_FROM and dp >= MapVehicleConst.NIGHT_HALT_TO:
		return
	var dusk: int = e - dp + MapVehicleConst.NIGHT_HALT_FROM
	dusk -= MapMercVehicles.DAY_MIN if dp < MapVehicleConst.NIGHT_HALT_TO else 0
	var first: int = maxi(memo.y, dusk)
	p["night_halt"] = true
	var dawn: int = dusk + MapMercVehicles.DAY_MIN - MapVehicleConst.NIGHT_HALT_FROM + MapVehicleConst.NIGHT_HALT_TO
	p["camp_k"] = clampf(minf(float(e - first), float(mini(end, dawn) - e)) / MapMercVehicles.CAMP_PULL_MIN, 0.0, 1.0)

#First minute of the stop row i stands in at minute e, which ends at end: probes back in doubling steps, then halves.
func _stop_start(i: int, e: int, end: int) -> int:
	var inside: int = e
	var step: int = 1
	var out: int = e - step
	while out + _table.stop_left(i, out) == end:
		inside = out
		step *= 2
		if step > MapMercVehicles.DAY_MIN * 8:
			return inside
		out = e - step
	while out + 1 < inside:
		var mid: int = (out + inside) >> 1
		if mid + _table.stop_left(i, mid) == end:
			inside = mid
		else:
			out = mid
	return inside

#True when [start, end) holds a minute of 22:00-06:00.
static func _holds_night(start: int, end: int) -> bool:
	var ds: int = posmod(start, MapMercVehicles.DAY_MIN)
	return ds < MapVehicleConst.NIGHT_HALT_TO or start - ds + MapVehicleConst.NIGHT_HALT_FROM < end

#True when pose p of row i lies in a town zone run of the row path at the pose km. A row without a path, or a pose
#without a km, tests the pose point against the zone (MapTownZone.zone: within ZONE_PX of a city or capital element).
func _near_town(i: int, p: Dictionary) -> bool:
	if not (p.get("img") is Vector2):
		return false
	var tz: MapTownZone = town_zone if town_zone != null else MapTownZone.load_default()
	var r: Dictionary = _table.row(i)
	var path: Array = r.get("path", []) as Array if r.get("path") is Array else []
	if not p.has("km") or path.size() < 4 or not (r.get("cum_km") is Array):
		return tz.zone(p["img"])
	if not _town_runs.has(i):
		_town_runs[i] = town_runs(tz, path, PackedFloat32Array(r["cum_km"] as Array))
	return MapTownZone.in_run(_town_runs[i], float(p["km"]))

#Town zone runs in km of a flat map px path with cum_km per point: the zone runs of HaltPlan.zone_runs (as
#MapTownZone.zone_spans gives them) over the path in image px, widened to the 0.001 km grid of the stored rows.
static func town_runs(tz: MapTownZone, path: Array, cum: PackedFloat32Array) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for k: int in range(0, path.size() - 1, 2):
		pts.append(MapSpace.map_to_img(Vector2(float(path[k]), float(path[k + 1]))))
	return MapTownZone.snap_out(HaltPlan.zone_runs(tz, pts, cum)[1], 1000.0)

#Stores list; emits poses_changed only when a pose in the window (or one that left it) differs in any field, with
#changed_rect bounding the old and new image px of the window poses that differ.
func _set_poses(list: Array[Dictionary]) -> void:
	_poses = list
	var whole: bool = not _window.has_area()
	var seen: Array[Dictionary] = []
	for p: Dictionary in list:
		if whole or _window.has_point(p["img"]):
			seen.append(p)
	var differs: bool = seen.size() != _seen.size()
	_changed = Rect2(Vector2.INF, Vector2.ZERO)
	for j: int in maxi(seen.size(), _seen.size()):
		var now: Dictionary = seen[j] if j < seen.size() else {}
		var was: Dictionary = _seen[j] if j < _seen.size() else {}
		if now == was:
			continue
		differs = true
		_grow_changed(now)
		_grow_changed(was)
	if not differs:
		return
	_seen = seen
	poses_changed.emit()

func _grow_changed(p: Dictionary) -> void:
	if not p.has("img"):
		return
	var img: Vector2 = p["img"]
	_changed = Rect2(img, Vector2.ZERO) if _changed.position == Vector2.INF else _changed.expand(img)

#Image px bounds of the window poses the last poses_changed moved or changed; position INF when none had a pose.
func changed_rect() -> Rect2:
	return _changed

#Steps the yield delays toward the pass minute in STEP_CHECK_MIN substeps, one vehicle at a time, until budget_ms of
#wall time is spent (at least one scan or step runs); true once _acc reaches the pass minute.
func _account(budget_ms: float) -> bool:
	var end_usec: int = Time.get_ticks_usec() + (int(budget_ms * 1000.0) if not is_inf(budget_ms) else 1 << 62)
	while _acc < _pass_min:
		var dt: int = mini(MapVehicleConst.STEP_CHECK_MIN, _pass_min - _acc)
		if _cur < 0:
			MapTickTiming.enter(MapTickTiming.ZONES)
			_z_merc = _merc_zones(_acc + dt)
			_z_train = _train_zones(_acc + dt)
			_z_coach = _coach_zones(_acc)
			MapTickTiming.leave(MapTickTiming.ZONES)
			_cur = 0
			if _z_merc.is_empty() and _z_near.is_empty() and _z_train.is_empty() and _z_coach.is_empty() \
					and _yield.count(1) == 0 and _delay.count(0) == _delay.size():
				_cur = _delay.size()
		MapTickTiming.enter(MapTickTiming.STEP)
		while _cur < _delay.size():
			var d0: int = _delay[_cur]
			var y0: int = _yield[_cur]
			_step_one(_cur, dt, _z_merc, _z_train, _z_coach)
			if _delay[_cur] != d0 or _yield[_cur] != y0:
				if _kinds[_cur] == &"train":
					_train_quiet = -1
				else:
					_coach_quiet = -1
			_cur += 1
			if Time.get_ticks_usec() >= end_usec:
				break
		MapTickTiming.leave(MapTickTiming.STEP)
		if _cur < _delay.size():
			return false
		_cur = -1
		_acc += dt
		if Time.get_ticks_usec() >= end_usec and _acc < _pass_min:
			return false
	return true

#One substep for ambient vehicle i: hold still before a merc zone, or (coaches only) a train-held crossing or a zone a
#moving coach holds, else advance and drain at a stop. Trains hold only while already stopped: the zone ahead
#at departure, read at the substep end. An airship never holds.
func _step_one(i: int, dt: int, held: PackedInt32Array, trains: PackedInt32Array, coaches: PackedInt32Array) -> void:
	if _kinds[i] == &"airship":
		_yield[i] = 0
		return
	var train: bool = _kinds[i] == &"train"
	var e: int = _eff(i, _acc) if train else _acc - _delay[i]
	var e1: int = _eff(i, _acc + dt) if train else e + dt
	var planned: bool = train and _yield_plan != null and _yield_plan.in_span(i, float(_acc))
	var none: bool = planned or (held.is_empty() and (train or (trains.is_empty() and coaches.is_empty())
			and _z_near.is_empty()))
	var z: int = -1 if none or (train and not _stopped(i, e)) else _zone_ahead(i, e1 if train else e)
	if z >= 0 and (held.has(z) or (not train and (trains.has(z) or coaches.has(z) or _z_near.has(z)))):
		_delay[i] += e1 - e
		_yield[i] = 1
		return
	_yield[i] = 0
	if _delay[i] > 0:
		var left: int = _still_end[i] - e1 if _stopped(i, e1) else 0
		_delay[i] -= mini(_delay[i], left)

#True when row i stands still at effective minute e; the timetable stop it finds is cached, so later minutes in it
#skip the timetable.
func _stopped(i: int, e: int) -> bool:
	if e >= _still_from[i] and e < _still_to[i]:
		return true
	var s: Vector2i = _table.still_until(i, e)
	if s.x <= e:
		return false
	_still_from[i] = e
	_still_to[i] = s.x
	_still_end[i] = s.y
	return true

#MapVehicleTimetable.zone_ahead, which is -1 for a vehicle standing still.
func _zone_ahead(i: int, e: int) -> int:
	return -1 if _stopped(i, e) else _table.zone_ahead(i, e, _zones)

#Zones that hold a moving merc mover whose MapMoverKinds row holds zones (coach and train) at minute. _z_near holds the
#zones a merc coach window enters within YIELD_AHEAD_MIN; the quiet minute stops at the next window edge, so the
#list stays true over skipped minutes.
func _merc_zones(minute: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if _merc == null or _zones == null or _merc.link_count() == 0:
		_z_near = PackedInt32Array()
		return out
	if scan_skip and minute < _merc_quiet:
		return out
	zone_scans += 1
	_z_near = PackedInt32Array()
	_merc_quiet = _merc.next_move(minute)
	for w: Dictionary in _coach_wins:
		var z: int = int(w.get("zone", -1))
		var near: int = int(w.get("enter", 0)) - MapVehicleConst.YIELD_AHEAD_MIN
		var leave: int = int(w.get("leave", 0))
		if minute >= near and minute < leave and z >= 0 and not _z_near.has(z):
			_z_near.append(z)
		if near > minute:
			_merc_quiet = mini(_merc_quiet, near)
		elif leave > minute:
			_merc_quiet = mini(_merc_quiet, leave)
	if _merc_quiet > minute:
		return out
	for p: Dictionary in _merc.pose_at(minute):
		if not bool(p["moving"]) or not MapMoverKinds.holds_zones(StringName(p.get("kind", &""))):
			continue
		var z: int = _zones.zone_at(MapSpace.img_to_map(p["img"]))
		if z >= 0 and not out.has(z):
			out.append(z)
	return out

#Zones that hold an ambient coach moving at its effective minute and not yielding; a yielding coach frees its
#zone. Taken at the substep start, the minute zone_ahead reads, so a coach never holds itself.
func _coach_zones(minute: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if _zones == null or (scan_skip and minute < _coach_quiet):
		return out
	zone_scans += 1
	var quiet: int = MapVehicleConst.NEVER_MIN
	for j: int in _kinds.size():
		if _kinds[j] == &"train" or _kinds[j] == &"airship" or _yield[j] != 0:
			continue
		if _stopped(j, minute - _delay[j]):
			quiet = mini(quiet, _still_to[j] + _delay[j])
			continue
		quiet = minute
		var at: Vector2 = _table.moving_point(j, minute - _delay[j])
		if at == Vector2.INF:
			continue
		var z: int = _zones.zone_at(at)
		if z >= 0 and not out.has(z):
			out.append(z)
	_coach_quiet = quiet
	return out

#CROSSING zones a moving train holds at minute, by MapTrainCrossings.cover_row at each row's delayed minute.
func _train_zones(minute: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if scan_skip and minute < _train_quiet:
		return out
	zone_scans += 1
	var quiet: int = MapVehicleConst.NEVER_MIN
	for k: int in _crossings.row_count():
		var t: int = _crossings.row_of(k)
		var e: int = _eff(t, minute)
		if _warped(t) and _yield_plan.standing(t, float(minute)):
			quiet = mini(quiet, ceili(_yield_plan.standing_until(t, float(minute))))
			continue
		if _stopped(t, e):
			var end: int = _still_to[t] + _delay[t]
			quiet = mini(quiet, ceili(_yield_plan.real_at(t, float(end))) if _warped(t) else end)
			continue
		quiet = minute
		_crossings.cover_row(k, e, out)
	_train_quiet = quiet
	return out
