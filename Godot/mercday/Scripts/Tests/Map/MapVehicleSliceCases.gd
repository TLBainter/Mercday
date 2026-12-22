class_name MapVehicleSliceCases extends RefCounted
#Cases for MapVehicleTests: a yield pass sliced over frames, the stop cache and the zone scan skip match a one-shot pass
#that scans every substep and reads every stop from the timetable.

const TICK_MIN: int = 60
const RUN_MIN: int = 1500
const SLICE_CAP: int = 200000
const ZONE_KM: float = 50.0
const MERC_FROM: int = 30
const MERC_TO: int = 70


#One-shot yield accounting to a minute that scans every zone list each substep and reads every stop and zone from the
#timetable; rows, crossings and zones come from a set-up sim.
class OneShotPath extends RefCounted:
	var table: MapVehicleTimetable = null
	var zones: MapVehicleZones = null
	var merc: MapMercVehicles = null
	var kinds: Array[StringName] = []
	var trains: PackedInt32Array = PackedInt32Array()
	var cross_km: Array[PackedFloat32Array] = []
	var cross_zone: Array[PackedInt32Array] = []
	var delay: PackedInt32Array = PackedInt32Array()
	var yields: PackedByteArray = PackedByteArray()
	var acc: int = -1
	var plan: MapTrainYield = null
	var coach_wins: Array[Dictionary] = []
	var z_near: PackedInt32Array = PackedInt32Array()

	func _init(sim: MapVehicleSim) -> void:
		table = sim._table
		plan = sim._yield_plan
		coach_wins = sim._coach_wins.duplicate(true)
		zones = sim._zones
		merc = sim._merc
		kinds = sim._kinds.duplicate()
		trains = sim.crossings().rows()
		cross_km = sim.crossings().km_lists()
		cross_zone = sim.crossings().zone_lists()
		delay.resize(kinds.size())
		delay.fill(0)
		yields.resize(kinds.size())
		yields.fill(0)

	func account(minute: int) -> void:
		if acc < 0 or minute < acc or minute - acc > MapVehicleSim.RESET_MIN or table == null:
			delay.fill(0)
			yields.fill(0)
			acc = minute
			return
		while acc < minute:
			var dt: int = mini(MapVehicleConst.STEP_CHECK_MIN, minute - acc)
			var held: PackedInt32Array = merc_zones(acc + dt)
			var held_trains: PackedInt32Array = train_zones(acc + dt)
			var held_coaches: PackedInt32Array = coach_zones(acc)
			if held.is_empty() and z_near.is_empty() and held_trains.is_empty() and held_coaches.is_empty() \
					and yields.count(1) == 0 \
					and delay.count(0) == delay.size():
				acc += dt
				continue
			for i: int in delay.size():
				step_one(i, dt, held, held_trains, held_coaches)
			acc += dt

	func eff(i: int, m: int) -> int:
		if plan != null and plan.has_knots(i):
			return floori(plan.eff(i, float(m))) - delay[i]
		return m - delay[i]

	func step_one(i: int, dt: int, held: PackedInt32Array, held_trains: PackedInt32Array,
			held_coaches: PackedInt32Array) -> void:
		if kinds[i] == &"airship":
			yields[i] = 0
			return
		var train: bool = kinds[i] == &"train"
		var e: int = eff(i, acc) if train else acc - delay[i]
		var e1: int = eff(i, acc + dt) if train else e + dt
		var planned: bool = train and plan != null and plan.in_span(i, float(acc))
		var none: bool = planned or (held.is_empty() and (train or (held_trains.is_empty() and held_coaches.is_empty()
				and z_near.is_empty())))
		var stands: bool = table.stop_left(i, e) > 0
		var z: int = -1 if none or (train and not stands) else table.zone_ahead(i, e1 if train else e, zones)
		if z >= 0 and (held.has(z) or (not train and (held_trains.has(z) or held_coaches.has(z) or z_near.has(z)))):
			delay[i] += e1 - e
			yields[i] = 1
			return
		yields[i] = 0
		if delay[i] > 0:
			delay[i] -= mini(delay[i], table.stop_left(i, e1))

	func merc_zones(minute: int) -> PackedInt32Array:
		var out: PackedInt32Array = PackedInt32Array()
		z_near = PackedInt32Array()
		if merc == null or zones == null or merc.link_count() == 0:
			return out
		for w: Dictionary in coach_wins:
			var zw: int = int(w.get("zone", -1))
			if minute >= int(w.get("enter", 0)) - MapVehicleConst.YIELD_AHEAD_MIN and minute < int(w.get("leave", 0)) \
					and zw >= 0 and not z_near.has(zw):
				z_near.append(zw)
		for p: Dictionary in merc.pose_at(minute):
			if not bool(p["moving"]) or StringName(p.get("kind", &"")) == &"airship":
				continue
			var z: int = zones.zone_at(MapSpace.img_to_map(p["img"]))
			if z >= 0 and not out.has(z):
				out.append(z)
		return out

	func coach_zones(minute: int) -> PackedInt32Array:
		var out: PackedInt32Array = PackedInt32Array()
		if zones == null:
			return out
		for j: int in kinds.size():
			if kinds[j] == &"train" or kinds[j] == &"airship" or yields[j] != 0 or table.stop_left(j, minute - delay[j]) > 0:
				continue
			var p: Dictionary = table.pose_at(j, minute - delay[j])
			if not bool(p["moving"]):
				continue
			var z: int = zones.zone_at(MapSpace.img_to_map(p["img"]))
			if z >= 0 and not out.has(z):
				out.append(z)
		return out

	func train_zones(minute: int) -> PackedInt32Array:
		var out: PackedInt32Array = PackedInt32Array()
		var reach: float = MapConst.km(MapVehicleConst.CROSS_ENGINE_PX)
		var tail: float = MapConst.km(MapTrainConsist.length_px())
		for k: int in trains.size():
			var t: int = trains[k]
			var e: int = eff(t, minute)
			if plan != null and plan.standing(t, float(minute)):
				continue
			var p: Dictionary = table.pose_at(t, e)
			if not bool(p["moving"]):
				continue
			var km: float = float(p["km"])
			var dir: float = signf(float(table.pose_at(t, e + 1)["km"]) - km)
			var front: float = km if dir > 0.0 else km - tail
			var cars: PackedVector3Array = p.get("cars", PackedVector3Array())
			for m: int in cross_zone[k].size():
				var z: int = cross_zone[k][m]
				var ahead: float = (cross_km[k][m] - front) * dir
				var hit: bool = dir != 0.0 and ahead >= 0.0 and ahead <= reach
				var c: Vector2 = MapSpace.map_to_img(zones.center(z))
				for car: Vector3 in cars:
					hit = hit or Vector2(car.x, car.y).distance_to(c) <= MapVehicleConst.CROSS_CAR_PX
				if hit and not out.has(z):
					out.append(z)
		return out


#Moving merc coaches at the stub point and at every spot for cycle minutes in [from_min, to_min) of a 1000 minute
#cycle.
class WindowMerc extends MapTestFixtures.StubMerc:
	var from_min: int = MERC_FROM
	var to_min: int = MERC_TO
	var spots: Array[Vector2] = []
	var wins: Array[Dictionary] = []

	func disc_windows(_z: MapVehicleZones, kinds: Array[StringName]) -> Array[Dictionary]:
		return wins.duplicate(true) if kinds.has(&"coach") else [] as Array[Dictionary]

	func link_count() -> int:
		return 1

	func next_move(minute: int) -> int:
		var m: int = posmod(minute, 1000)
		return minute if m >= from_min and m < to_min else minute + posmod(from_min - m, 1000)

	func pose_at(minute: int, frac: float = 0.0) -> Array[Dictionary]:
		var m: int = posmod(minute, 1000)
		active = m >= from_min and m < to_min
		var out: Array[Dictionary] = super.pose_at(minute, frac)
		if not active:
			return out
		for p: Vector2 in spots:
			out.append({"entry_id": 9, "kind": &"coach", "img": p, "heading": 0.0, "moving": true, "state": 2,
				"shared": 0, "id": 0})
		return out


static func run_all(res: Dictionary) -> void:
	_still_until(res)
	_stop_cache(res)
	_budget_cursor(res)
	_scan_skip(res)
	var pair: Array[Variant] = _pair()
	_equal_runs(res, "two coaches held by a merc", pair[0] as MapVehicleTimetable, pair[1] as MapVehicleZones,
		pair[2] as MapMercVehicles, 0, true)
	var near: Array[Variant] = _pair()
	var wm: WindowMerc = near[2] as WindowMerc
	wm.from_min = 900
	wm.to_min = 950
	wm.wins = [{"zone": 0, "enter": 100, "leave": 1400, "entry_id": 9, "known_from": 0,
		"retired_at": MapVehicleConst.NEVER_MIN, "kind": &"coach", "leg": 0, "pass": 0}] as Array[Dictionary]
	_equal_runs(res, "two coaches short of a zone a merc coach enters", near[0] as MapVehicleTimetable,
		near[1] as MapVehicleZones, wm, 0, true)
	_planned_runs(res)
	if not ["vehicle_routes", "vehicle_zones"].all(func(k: String) -> bool: return MapTestFixtures.require_baked(res, k)):
		return
	var zones: MapVehicleZones = MapVehicleZones.load_default()
	var merc: WindowMerc = WindowMerc.new()
	merc.from_min = 0
	merc.to_min = 400
	for z: int in zones.count():
		merc.spots.append(MapSpace.map_to_img(zones.center(z)))
	_equal_runs(res, "the baked timetable with mercs in every zone", MapVehicleTimetable.load_default(), zones, merc,
		TrynnCalendar.START_MINUTE, true)
	_equal_runs(res, "the baked timetable without mercs", MapVehicleTimetable.load_default(), zones,
		MapMercVehicles.new(), TrynnCalendar.START_MINUTE, false)


#The sim table coach with a second copy 20 minutes behind, a zone at ZONE_KM and a merc standing in it.
static func _pair() -> Array[Variant]:
	var a: Dictionary = MapTestFixtures.sim_table().row(0)
	var b: Dictionary = a.duplicate(true)
	b["offset_min"] = 20
	var t: MapVehicleTimetable = MapVehicleTimetable.from_data({"period_min": 1000, "vehicles": [a, b]})
	var at: Vector2 = Vector2(ZONE_KM / 125.86 * 200.0, 0.0)
	var zones: MapVehicleZones = MapVehicleZones.new()
	zones.add(at, 3.0, MapVehicleZones.Kind.CROSSING)
	var merc: WindowMerc = WindowMerc.new()
	merc.at = MapSpace.map_to_img(at)
	return [t, zones, merc]


static func _still_until(res: Dictionary) -> void:
	var t: MapVehicleTimetable = MapTestFixtures.sim_table()
	var got: Array[Vector2i] = [t.still_until(0, 50), t.still_until(0, 110), t.still_until(0, 990), t.still_until(0, 1110)]
	var want: Array[Vector2i] = [Vector2i(50, 50), Vector2i(160, 160), Vector2i(1000, 1000), Vector2i(1160, 1160)]
	TestFixtures.check(res, "still_until is the minute while moving, else the stop end cut at the cycle wrap", got == want,
		"got %s want %s" % [got, want])


static func _stop_cache(res: Dictionary) -> void:
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), null)
	var first: bool = sim._stopped(0, 110)
	var span: Vector3i = Vector3i(sim._still_from[0], sim._still_to[0], sim._still_end[0])
	var later: bool = sim._stopped(0, 150)
	var kept: bool = sim._still_from[0] == 110
	var moving: bool = sim._stopped(0, 160)
	sim.free()
	TestFixtures.check(res, "a stop found at minute 110 covers 110..159 from the cache and minute 160 moves",
		first and span == Vector3i(110, 160, 160) and later and kept and not moving,
		"stopped %s span %s later %s cached %s at 160 %s" % [first, span, later, kept, moving])


static func _budget_cursor(res: Dictionary) -> void:
	var pair: Array[Variant] = _pair()
	var merc: WindowMerc = pair[2] as WindowMerc
	merc.from_min = 0
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim.setup(pair[0] as MapVehicleTimetable, pair[1] as MapVehicleZones, merc)
	sim.refresh(0, true)
	var shown: Array[Dictionary] = sim.poses()
	sim.account_budget_ms = 0.0
	sim._on_ticked(0, TICK_MIN)
	var one: Vector3i = Vector3i(int(sim.pass_open()), sim._cur, sim._acc)
	var held: bool = sim.poses() == shown and sim._to == 0.0
	sim._slice(0.0)
	var two: Vector3i = Vector3i(int(sim.pass_open()), sim._cur, sim._acc)
	var n: int = 2
	while sim.pass_open() and n < SLICE_CAP:
		sim._slice(0.0)
		n += 1
	var done: bool = not sim.pass_open() and sim._acc == TICK_MIN and sim._to == float(TICK_MIN)
	sim.free()
	TestFixtures.check(res, "a zero budget pass steps one vehicle a slice, resumes at the cursor, sets the target at the end",
		one == Vector3i(1, 1, 0) and held and two == Vector3i(1, -1, MapVehicleConst.STEP_CHECK_MIN) and done,
		"first slice open/cursor/acc %s display held %s; second %s; %d slices, done %s" % [one, held, two, n, done])


#Ticks the one-shot path, a one-shot sim, a one-shot sim without the scan skip and a zero budget sim over RUN_MIN in
#TICK_MIN steps; delays, yields and effective minutes must match after every tick, with no more scans under the skip.
static func _equal_runs(res: Dictionary, what: String, t: MapVehicleTimetable, zones: MapVehicleZones,
		merc: MapMercVehicles, start: int, need_delay: bool, plan: MapTrainYield = null) -> void:
	var one: MapVehicleSim = MapVehicleSim.new()
	var full: MapVehicleSim = MapVehicleSim.new()
	var sliced: MapVehicleSim = MapVehicleSim.new()
	full.scan_skip = false
	for sim: MapVehicleSim in [one, full, sliced]:
		sim.setup(t, zones, merc)
		sim.set_yield_plan(plan)
		sim.relink_windows()
		sim.refresh(start, true)
	var ref: OneShotPath = OneShotPath.new(one)
	ref.account(start)
	sliced.account_budget_ms = 0.0
	var bad: Array[String] = []
	var slices: int = 0
	var ticks: int = 0
	var most: int = 0
	for m: int in range(start + TICK_MIN, start + RUN_MIN + 1, TICK_MIN):
		ticks += 1
		ref.account(m)
		one.refresh(m, false)
		full.refresh(m, false)
		sliced._on_ticked(m - TICK_MIN, m)
		var n: int = 1
		while sliced.pass_open() and n < SLICE_CAP:
			sliced._slice(0.0)
			n += 1
		slices += n
		var eff: PackedFloat32Array = PackedFloat32Array()
		for i: int in ref.delay.size():
			most = maxi(most, ref.delay[i])
			eff.append(float(ref.eff(i, m)))
		for sim: MapVehicleSim in [one, full, sliced]:
			var who: String = "one-shot" if sim == one else ("unskipped" if sim == full else "sliced")
			if sim.pass_open() or sim.delays() != ref.delay or sim._yield != ref.yields or sim._eff_to != eff:
				bad.append("%s at %d: delays %s want %s" % [who, m, sim.delays(), ref.delay])
	var scans: Vector2i = Vector2i(one.zone_scans, full.zone_scans)
	for sim: MapVehicleSim in [one, full, sliced]:
		sim.free()
	TestFixtures.check(res, "%s: cached, unskipped and zero budget sliced passes equal the one-shot path" % what,
		bad.is_empty() and slices > ticks and (most > 0 or not need_delay) and scans.x <= scans.y,
		TestFixtures.detail(bad, ticks * 3, "sim ticks off") + "; %d ticks, %d slices, largest delay %d, scans %d of %d"
			% [ticks, slices, most, scans.x, scans.y])


#A train row warped by a slow yield and by an open-line stand, with a merc coach on its crossing: the sliced and
#unskipped passes read the warp as the one-shot path does.
static func _planned_runs(res: Dictionary) -> void:
	var f: Dictionary = MapTrainYieldCases._fixture(MapTrainYieldCases.CROSS_KM / MapConst.KM_PER_PX)
	var a: float = f["a"]
	var zones: MapVehicleZones = f["zones"]
	var muted: bool = MapTrainYield.mute_warnings
	MapTrainYield.mute_warnings = true
	for open: bool in [false, true]:
		var w: Dictionary = MapTrainYieldCases._win(a - 20.0, a + (600.0 if open else 60.0),
			float(f["t_d"]) + 100.0 if open else 0.0)
		var y: MapTrainYield = MapTrainYieldCases._plan(f, [w])
		var merc: WindowMerc = WindowMerc.new()
		merc.at = MapSpace.map_to_img(zones.center(0))
		merc.from_min = posmod(int(a) - 200, 1000)
		merc.to_min = merc.from_min + 40
		_equal_runs(res, "a train warped by %s" % ("an open-line stand" if open else "a slow yield"), f["t"], zones, merc,
			int(f["t_d"]), false, y)
	MapTrainYield.mute_warnings = muted


#Both pair coaches stand still over 130..160 with no merc: the skip scans the coach and train lists once each, the
#unskipped sim at every one of the six substeps, and both end with no delay.
static func _scan_skip(res: Dictionary) -> void:
	var pair: Array[Variant] = _pair()
	var got: Array[int] = []
	for skip: bool in [true, false]:
		var sim: MapVehicleSim = MapVehicleSim.new()
		sim.scan_skip = skip
		sim.setup(pair[0] as MapVehicleTimetable, pair[1] as MapVehicleZones, null)
		sim.refresh(130, true)
		sim.zone_scans = 0
		sim.refresh(160, false)
		got.append(sim.zone_scans)
		got.append(sim.delays().count(0))
		sim.free()
	TestFixtures.check(res, "stopped coaches skip the zone scans until the first stop ends", got == [2, 2, 12, 2],
		"scans and zero delays with skip, then without: %s" % [got])
