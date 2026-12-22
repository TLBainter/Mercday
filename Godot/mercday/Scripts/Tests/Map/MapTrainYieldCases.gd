class_name MapTrainYieldCases extends RefCounted
#Ambient train yield: the warp, its shapes and recovery, fallbacks, rebuilds, and the sim reading it.

const CYC: int = 2880
const STATION_KM: float = 60.0
const CROSS_KM: float = 150.0
const END_PX: float = 500.0
const SHORT_CYC: int = 1300
const SHORT_END_PX: float = 400.0


#Merc coach windows on the vehicle zones from a set list.
class WindowStub extends MapTestFixtures.StubMerc:
	var wins: Array[Dictionary] = []
	var quiet: int = -1  #first minute the merc parties move again; -1 moves at every minute

	func next_move(minute: int) -> int:
		return maxi(minute, quiet) if quiet >= 0 else super(minute)

	func disc_windows(_z: MapVehicleZones, kinds: Array[StringName]) -> Array[Dictionary]:
		return wins.duplicate(true) if kinds.has(&"coach") else [] as Array[Dictionary]


static func run_all(res: Dictionary, host: Node) -> void:
	var muted: bool = MapTrainYield.mute_warnings
	MapTrainYield.mute_warnings = true
	var f: Dictionary = _fixture(CROSS_KM / MapConst.KM_PER_PX)
	_identity(res, f)
	_slow(res, f)
	_fast(res, f)
	_tie(res, f)
	_one_cover(res, f)
	_open_line(res, f)
	_fallback(res, f)
	_rebuild(res, f)
	_later_cover(res)
	_parked(res)
	var dep: Dictionary = _fixture(STATION_KM / MapConst.KM_PER_PX + 18.0)
	_departure(res, dep)
	_sim_reads(res, host, f, dep)
	_coach_approach(res, host)
	_baked(res)
	MapTrainYield.mute_warnings = muted

#One train row: a run to a 60 minute dwell at STATION_KM, a run to the end of the line, a terminal stand to the cycle end;
#one CROSSING point at map x cross_x on the line. a and b bound its last cover in the second cycle.
static func _fixture(cross_x: float, cyc: int = CYC, end_px: float = END_PX) -> Dictionary:
	var kpm: float = MapVehicleConst.km_per_min("train")
	var lkm: float = MapConst.km(MapTrainConsist.length_px())
	var end_km: float = end_px * MapConst.KM_PER_PX
	var t_a: float = (STATION_KM - lkm) / kpm
	var t_d: float = t_a + 60.0
	var t_b: float = t_d + (end_km - STATION_KM) / kpm
	var row: Dictionary = {"kind": "train", "livery": "copper", "cycle_min": cyc, "offset_min": 0, "cum_km": [0.0, end_km],
		"path": [0.0, 50.0, end_px, 50.0], "seg": [0.0, t_a, lkm, STATION_KM, t_a, t_d, STATION_KM, STATION_KM, t_d, t_b,
			STATION_KM, end_km, t_b, float(cyc), end_km, end_km]}
	var t: MapVehicleTimetable = MapVehicleTimetable.from_data({"period_min": cyc, "vehicles": [row]})
	var zones: MapVehicleZones = MapVehicleZones.new()
	zones.add(Vector2(cross_x, 50.0), 3.0, MapVehicleZones.Kind.CROSSING)
	var c: MapTrainCrossings = MapTrainCrossings.new(t, zones)
	var cov: PackedVector3Array = c.cover_intervals(0)
	var last: Vector3 = cov[cov.size() - 1] if not cov.is_empty() else Vector3.ZERO
	var a: float = float(cyc) + last.y
	var b: float = float(cyc) + last.z
	return {"t": t, "zones": zones, "c": c, "a": a, "b": b, "t_a": float(cyc) + t_a, "t_d": float(cyc) + t_d,
		"covers": cov.size()}

static func _win(w0: float, w1: float, kf: float, id: int = 1, ret: int = MapVehicleConst.NEVER_MIN) -> Dictionary:
	return {"zone": 0, "enter": int(w0), "leave": int(w1), "entry_id": id, "known_from": int(kf), "retired_at": ret}

static func _plan(f: Dictionary, wins: Array[Dictionary]) -> MapTrainYield:
	var y: MapTrainYield = MapTrainYield.new(f["t"], f["c"])
	y.build(wins, 0)
	return y

#Minutes in [m0, m1) at which the row covers the point under the warp.
static func _held(y: MapTrainYield, m0: float, m1: float) -> Array[String]:
	var out: Array[String] = []
	for m: int in range(floori(m0), ceili(m1)):
		if y.held_at(0, m):
			out.append(str(m))
	return out

#Knots non-decreasing in m and t, and eff == m from the last knot on.
static func _sound(y: MapTrainYield) -> bool:
	var k: PackedVector2Array = y.knots(0)
	for j: int in range(1, k.size()):
		if k[j].x < k[j - 1].x or k[j].y < k[j - 1].y:
			return false
	return k.is_empty() or absf(k[k.size() - 1].x - k[k.size() - 1].y) < 0.001

#Real minutes each stand of the row lasts under the warp; every stand at least TRAIN_DWELL_FLOOR_MIN or its length.
static func _stands_kept(y: MapTrainYield, f: Dictionary) -> bool:
	var tt: MapVehicleTimetable = f["t"]
	var seg: Array = tt.row(0)["seg"]
	for n: int in 4:
		for q: Array in [[4, 5], [12, 13]]:
			var t0: float = n * CYC + float(seg[q[0]])
			var t1: float = n * CYC + float(seg[q[1]])
			if y.real_at(0, t1) - y.real_at(0, t0) < minf(MapVehicleConst.TRAIN_DWELL_FLOOR_MIN, t1 - t0) - 0.01:
				return false
	return true

static func _identity(res: Dictionary, f: Dictionary) -> void:
	var y: MapTrainYield = _plan(f, [])
	var none: MapTrainYield = MapTrainYield.new()
	var bad: int = 0
	var tt: MapVehicleTimetable = f["t"]
	for m: int in range(0, CYC, 7):
		var km: float = tt.km_at(0, y.eff(0, float(m)))
		if y.eff(0, float(m)) != float(m) or none.eff(0, float(m)) != float(m) or km != tt.km_at(0, float(m)) \
				or y.real_at(0, float(m)) != float(m):
			bad += 1
	TestFixtures.check(res, "a yield with no windows is the identity: eff, real_at and km equal the timetable",
		bad == 0 and not y.has_knots(0) and int(f["covers"]) >= 1, "%d off, %d covers" % [bad, f["covers"]])

static func _slow(res: Dictionary, f: Dictionary) -> void:
	var a: float = f["a"]
	var w: Dictionary = _win(a - 20.0, a + 60.0, 0.0)
	var y: MapTrainYield = _plan(f, [w])
	var hit: Array[String] = _held(y, a - 30.0, a + 70.0)
	TestFixtures.check(res, "a window over the cover start slows the train: the point is clear over the window and margin",
		hit.is_empty() and int(y.counts["slow"]) == 1 and float(y.counts["slope_min"]) >= MapVehicleConst.TRAIN_YIELD_SLOW
		and _sound(y) and y.fallbacks().is_empty(), "held %s, counts %s" % [hit.slice(0, 5), y.counts])
	TestFixtures.check(res, "after a slow yield every stand keeps its floor and the row is back on its timetable",
		_stands_kept(y, f) and y.eff(0, float(4 * CYC)) == float(4 * CYC), "knots %s" % y.knots(0))

static func _fast(res: Dictionary, f: Dictionary) -> void:
	var b: float = f["b"]
	var w: Dictionary = _win(b + 5.0, b + 300.0, 0.0)
	var y: MapTrainYield = _plan(f, [w])
	var hit: Array[String] = _held(y, b - 5.0, b + 310.0)
	TestFixtures.check(res, "a window just after the cover end speeds the train up within the fast cap and clears it",
		hit.is_empty() and int(y.counts["fast"]) == 1 and float(y.counts["slope_max"]) <= MapVehicleConst.TRAIN_YIELD_FAST
		and _sound(y) and _stands_kept(y, f), "held %s, counts %s" % [hit.slice(0, 5), y.counts])

static func _tie(res: Dictionary, f: Dictionary) -> void:
	var a: float = f["a"]
	var b: float = f["b"]
	var x: float = float(ceili(b - a)) + 30.0
	var y: MapTrainYield = _plan(f, [_win(b + 10.0 - x, a - 10.0 + x, 0.0)])
	TestFixtures.check(res, "equal slow and fast shifts pick the slow shape",
		int(y.counts["slow"]) == 1 and int(y.counts["fast"]) == 0 and is_equal_approx(float(y.counts["shift"]), x),
		"counts %s, shift %.1f" % [y.counts, x])

static func _one_cover(res: Dictionary, f: Dictionary) -> void:
	var a: float = f["a"]
	var y: MapTrainYield = _plan(f, [_win(a - 20.0, a + 20.0, 0.0, 1), _win(a + 10.0, a + 50.0, 0.0, 2)])
	var hit: Array[String] = _held(y, a - 30.0, a + 60.0)
	var later: MapTrainYield = _plan(f, [_win(a - 20.0, a + 20.0, 0.0, 1), _win(a + CYC - 20.0, a + CYC + 40.0, 0.0, 2)])
	var hit2: Array[String] = _held(later, a + CYC - 30.0, a + CYC + 50.0)
	TestFixtures.check(res, "two windows on one cover take one episode; windows a cycle apart take one each and all clear",
		hit.is_empty() and int(y.counts["episodes"]) == 1 and hit2.is_empty() and int(later.counts["episodes"]) == 2,
		"held %s / %s, counts %s / %s" % [hit.slice(0, 5), hit2.slice(0, 5), y.counts, later.counts])

static func _open_line(res: Dictionary, f: Dictionary) -> void:
	var a: float = f["a"]
	var w: Dictionary = _win(a - 20.0, a + 600.0, float(f["t_d"]) + 100.0)
	var y: MapTrainYield = _plan(f, [w])
	var stand: float = -1.0
	for m: int in range(int(f["t_d"]), ceili(a) + 700):
		if y.standing(0, float(m)):
			stand = float(m)
			break
	var c: MapTrainCrossings = f["c"]
	var free: bool = stand >= 0.0 and c.covered(0, floori(y.eff(0, stand)), true).is_empty()
	TestFixtures.check(res, "with no stand behind the cover the train stands on the open line short of the point",
		int(y.counts["open"]) == 1 and free and y.real_at(0, a) >= float(w["leave"]) + MapVehicleConst.TRAIN_YIELD_MARGIN_MIN
		and _held(y, a - 30.0, a + 610.0).is_empty() and _sound(y),
		"stand at %.0f, counts %s" % [stand, y.counts])

static func _fallback(res: Dictionary, f: Dictionary) -> void:
	var a: float = f["a"]
	var y: MapTrainYield = _plan(f, [_win(a + 5.0, a + 30.0, a + 5.0, 7)])
	var fb: Array[Dictionary] = y.fallbacks()
	var keys: Array[String] = ["row", "zone", "enter", "leave", "entry_id", "lead", "reason", "cover_len"]
	var full: bool = fb.size() == 1 and keys.all(func(k: String) -> bool: return fb[0].has(k))
	var warned: int = int(y.counts["warnings"])
	y.build([_win(a + 5.0, a + 30.0, a + 5.0, 7)], 0)
	TestFixtures.check(res, "a window inside the cover known at its start is a fallback with every field, warned once",
		full and not y.has_knots(0) and fb[0]["lead"] == 0 and warned == 1 and int(y.counts["warnings"]) == 1
		and y.fallbacks().size() == 1, "fallbacks %s, warnings %d" % [fb, warned])

static func _rebuild(res: Dictionary, f: Dictionary) -> void:
	var a: float = f["a"]
	var r: int = CYC * 2 + 100
	var wa: Dictionary = _win(a - 20.0, a + 60.0, 0.0, 1)
	var wb: Dictionary = _win(a + CYC - 20.0, a + CYC + 200.0, r, 2)
	var ra: Dictionary = wa.duplicate()
	ra["retired_at"] = r
	var y1: MapTrainYield = _plan(f, [wa])
	var y2: MapTrainYield = _plan(f, [wa, wb])
	var y3: MapTrainYield = _plan(f, [ra, wb])
	var off: int = 0
	for m: int in range(0, r + 1):
		var e: float = y1.eff(0, float(m))
		if y2.eff(0, float(m)) != e or y3.eff(0, float(m)) != e:
			off += 1
	TestFixtures.check(res, "a rebuild with a later window or a retired one keeps the warp up to the rebuild minute",
		off == 0 and _held(y2, a + CYC - 30.0, a + CYC + 210.0).is_empty(), "%d minutes off, counts %s" % [off, y2.counts])

#Two covers of one row less than the look-ahead apart with the terminal stand between: window A slows the train at the
#first, window B on the second is known only after A's episode starts and before its release. Both clear, as when both
#are known at one stamp.
static func _later_cover(res: Dictionary) -> void:
	var f: Dictionary = _fixture(CROSS_KM / MapConst.KM_PER_PX, SHORT_CYC, SHORT_END_PX)
	var a: float = f["a"]
	var wa: Dictionary = _win(a - 20.0, a + 60.0, 0.0, 1)
	var ya: MapTrainYield = _plan(f, [wa])
	var rel: float = ya.real_at(0, a)
	var rb: float = ya.real_at(0, a + SHORT_CYC)
	var kb: float = float(floori(rel)) - 20.0
	var late: MapTrainYield = _plan(f, [wa, _win(rb - 20.0, rb + 60.0, kb, 2)])
	var once: MapTrainYield = _plan(f, [wa, _win(rb - 20.0, rb + 60.0, 0.0, 2)])
	var hit: Array[String] = _held(late, a - 30.0, a + 70.0) + _held(late, rb - 30.0, rb + 70.0)
	var hit2: Array[String] = _held(once, a - 30.0, a + 70.0) + _held(once, rb - 30.0, rb + 70.0)
	TestFixtures.check(res, "a window on a later cover known inside an earlier episode keeps that episode and clears both",
		rb - float(MapVehicleConst.TRAIN_YIELD_AHEAD_MIN) < rel and kb > a - 20.0 and hit.is_empty() and hit2.is_empty()
		and late.fallbacks().is_empty() and once.fallbacks().is_empty() and int(late.counts["episodes"]) == 2 and _sound(late),
		"held %s / %s, release %.0f, B at %.0f known %.0f, fallbacks %s, counts %s" % [hit.slice(0, 5), hit2.slice(0, 5), rel,
			rb, kb, late.fallbacks(), late.counts])

static func _parked(res: Dictionary) -> void:
	var near: Dictionary = _fixture(STATION_KM / MapConst.KM_PER_PX - 4.0)
	var far: Dictionary = _fixture(STATION_KM / MapConst.KM_PER_PX + 40.0)
	var m: int = int(near["t_a"]) + 20
	var cn: MapTrainCrossings = near["c"]
	var cf: MapTrainCrossings = far["c"]
	TestFixtures.check(res, "a standing consist covers a point within the car reach and not one beyond it",
		cn.covers_at(0, m, 0, true) and not cf.covers_at(0, m, 0, true), "near %s far %s" % [cn.covered(0, m, true),
			cf.covered(0, m, true)])

static func _departure(res: Dictionary, f: Dictionary) -> void:
	var a: float = f["a"]
	var w: Dictionary = _win(a - 30.0, a + 100.0, float(f["t_a"]) + 10.0)
	var y: MapTrainYield = _plan(f, [w])
	var at_station: bool = true
	var tt: MapVehicleTimetable = f["t"]
	for m: int in range(int(f["t_a"]) + 10, int(w["leave"]) + 10):
		if bool(tt.pose_at(0, y.eff(0, float(m)))["moving"]) and y.eff(0, float(m)) < a - 1.0:
			at_station = false
	TestFixtures.check(res, "a window on the point just past the station keeps the train standing there",
		at_station and y.real_at(0, a) >= float(w["leave"]) + MapVehicleConst.TRAIN_YIELD_MARGIN_MIN
		and _held(y, a - 40.0, a + 110.0).is_empty(), "counts %s knots %s" % [y.counts, y.knots(0)])

static func _sim_reads(res: Dictionary, host: Node, f: Dictionary, dep: Dictionary) -> void:
	var a: float = f["a"]
	var y: MapTrainYield = _plan(f, [_win(a - 20.0, a + 60.0, 0.0)])
	var m0: int = CYC
	var m1: int = CYC + 1440
	var effs: Array[float] = []
	var imgs: Array[Vector2] = []
	for step: int in [1, 5, 120, 1440]:
		var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
		sim.setup(f["t"], f["zones"], null)
		sim.set_yield_plan(y)
		sim.refresh(m0, true)
		for m: int in range(m0 + step, m1 + 1, step):
			sim.refresh(m, true)
		effs.append(sim._eff_to[0])
		imgs.append(sim.poses()[0]["img"])
		MapTestFixtures.drop(sim)
	var want: float = float(floori(y.eff(0, float(m1))))
	TestFixtures.check(res, "passes of 1, 5, 120 and 1440 minutes give the same warped minute and drawn place",
		effs.all(func(e: float) -> bool: return e == want) and imgs.all(func(p: Vector2) -> bool: return p == imgs[0]),
		"eff %s want %.0f" % [effs, want])
	var tt: MapVehicleTimetable = f["t"]
	var draw: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	draw.setup(tt, f["zones"], null)
	draw.set_yield_plan(y)
	var off: Array[String] = []
	for m: int in range(int(a) - 600, int(a) + 200, 37):
		draw.refresh(m, true)
		var p: Dictionary = draw.poses()[0]
		if (p["img"] as Vector2).distance_to(tt.pose_at(0, y.eff(0, float(m)))["img"]) > 0.01:
			off.append(str(m))
	TestFixtures.check(res, "a warped train is drawn where its warped minute puts it", off.is_empty(), "off at %s" % [off])
	MapTestFixtures.drop(draw)
	var yd: MapTrainYield = _plan(dep, [_win(float(dep["a"]) - 30.0, float(dep["a"]) + 100.0, float(dep["t_a"]) + 10.0)])
	var sim2: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim2.setup(dep["t"], dep["zones"], null)
	sim2.set_yield_plan(yd)
	sim2.scan_skip = false
	var ml: int = int(dep["t_d"]) - 3
	sim2._train_zones(ml)
	var quiet: int = ceili(yd.real_at(0, float(sim2._still_to[0] + sim2._delay[0])))
	TestFixtures.check(res, "a stopped warped train restarts at the real minute of its stop end",
		sim2._train_quiet == quiet and quiet > ml, "quiet %d want %d at %d" % [sim2._train_quiet, quiet, ml])
	MapTestFixtures.drop(sim2)
	var near: Dictionary = _fixture(STATION_KM / MapConst.KM_PER_PX + 6.0)
	var mn: int = int(near["t_d"]) - 3
	var span: PackedFloat64Array = PackedFloat64Array([mn - 100.0, mn + 100.0])
	var yk: MapTrainYield = MapTrainYield.new(near["t"], near["c"])
	yk.set_knots(0, span, span)
	var sim3: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim3.setup(near["t"], near["zones"], null)
	sim3.set_yield_plan(yk)
	var held: PackedInt32Array = PackedInt32Array([0])
	var none: PackedInt32Array = PackedInt32Array()
	sim3._acc = mn
	sim3._step_one(0, 5, held, none, none)
	var in_span: Vector2i = Vector2i(sim3._delay[0], sim3._yield[0])
	sim3.set_yield_plan(null)
	sim3._step_one(0, 5, held, none, none)
	var plain: Vector2i = Vector2i(sim3._delay[0], sim3._yield[0])
	sim3._acc += 5
	var e_held: int = sim3._eff(0, sim3._acc)
	TestFixtures.check(res, "the reactive departure hold skips a train inside a knot span and holds with no net advance",
		in_span == Vector2i(0, 0) and plain == Vector2i(5, 1) and e_held == mn, "planned %s plain %s, minute %d of %d"
			% [in_span, plain, e_held, mn])
	MapTestFixtures.drop(sim3)

static func _coach_approach(res: Dictionary, host: Node) -> void:
	var zones: MapVehicleZones = MapVehicleZones.new()
	zones.add(Vector2(100.0, 0.0), 6.0, MapVehicleZones.Kind.JUNCTION)
	var delays: PackedInt32Array = PackedInt32Array()
	for wins: bool in [false, true]:
		var merc: WindowStub = WindowStub.new()
		merc.at = MapSpace.map_to_img(Vector2(900.0, 900.0))
		merc.active = true
		merc.quiet = 90
		if wins:
			merc.wins = [{"zone": 0, "enter": 90, "leave": 130, "entry_id": 9, "known_from": 0,
				"retired_at": MapVehicleConst.NEVER_MIN, "kind": &"coach", "leg": 0, "pass": 0}] as Array[Dictionary]
		var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
		sim.setup(MapTestFixtures.sim_table(), zones, merc)
		sim.relink_windows()
		sim.refresh(0, true)
		sim.refresh(85, true)
		delays.append(sim._delay[0])
		MapTestFixtures.drop(sim)
	TestFixtures.check(res,
		"an ambient coach stops short of a zone a merc coach enters within the look-ahead while every merc party is halted",
		delays[0] == 0 and delays[1] > 0, "delays %s" % delays)

static func _baked(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "vehicle_routes"):
		return
	var t: MapVehicleTimetable = MapVehicleTimetable.load_default()
	var pts: MapVehicleZones = MapMercVehicles.points()
	if t == null or pts == null:
		return
	var t0: int = Time.get_ticks_usec()
	var c: MapTrainCrossings = MapTrainCrossings.new(t, pts)
	var covers: int = 0
	var row_us: int = 0
	var on: Array[Vector3] = []  #(row, zone, absolute cover start at or after minute 2000)
	for i: int in c.rows():
		var r0: int = Time.get_ticks_usec()
		var iv: PackedVector3Array = c.cover_intervals(i)
		row_us = maxi(row_us, Time.get_ticks_usec() - r0)
		covers += iv.size()
		var cyc: int = t.cycle_of(i)
		var off: int = int(t.row(i).get("offset_min", 0))
		for v: Vector3 in iv:
			var c0: int = off + int(v.y)
			on.append(Vector3(i, v.x, c0 + maxi(0, ceili(float(2000 - c0) / float(cyc))) * cyc))
	var cover_us: int = Time.get_ticks_usec() - t0
	var zs: PackedInt32Array = c.crossing_zones()
	var wins: Array[Dictionary] = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for p: int in 32:
		if zs.is_empty():
			break
		var z: int = zs[p % zs.size()]
		var w0: int = 2000 + rng.randi_range(0, 4 * 1440)
		if p % 2 == 1 and not on.is_empty():
			var v: Vector3 = on[rng.randi_range(0, on.size() - 1)]
			z = int(v.y)
			w0 = int(v.z) - rng.randi_range(0, 30)
		var kf: int = maxi(0, w0 - rng.randi_range(0, 2000))
		wins.append({"zone": z, "enter": w0, "leave": w0 + rng.randi_range(5, 90), "entry_id": p,
			"known_from": kf, "retired_at": MapVehicleConst.NEVER_MIN})
	var y: MapTrainYield = MapTrainYield.new(t, c)
	t0 = Time.get_ticks_usec()
	y.build(wins, 0)
	var build_us: int = Time.get_ticks_usec() - t0
	var sound: bool = true
	for i: int in c.rows():
		var k: PackedVector2Array = y.knots(i)
		for j: int in range(1, k.size()):
			sound = sound and k[j].x >= k[j - 1].x and k[j].y >= k[j - 1].y
	var fell: Dictionary = {}
	for fb: Dictionary in y.fallbacks():
		fell["%d:%d:%d" % [int(fb["entry_id"]), int(fb["zone"]), int(fb["enter"])]] = true
	var covered: Array[String] = []
	for w: Dictionary in wins:
		if fell.has("%d:%d:%d" % [int(w["entry_id"]), int(w["zone"]), int(w["enter"])]):
			continue
		for m: int in range(int(w["enter"]), int(w["leave"])):
			if y.held_at(int(w["zone"]), m):
				covered.append("%d@%d" % [int(w["entry_id"]), m])
				break
	TestFixtures.check(res, "32 party windows on the baked crossing points give monotone warps and clear every unlisted window",
		sound and covers > 0 and covered.is_empty() and y.fallbacks().size() == int(y.counts["fallback"])
			and int(y.counts["episodes"]) > 0,
		"covers %d, %d windows, %d episodes, %d fallbacks, held %s, build %.1f ms, cover table %.1f ms, slowest row %.1f ms"
			% [covers, wins.size(), int(y.counts["episodes"]), y.fallbacks().size(), covered.slice(0, 5),
				build_us / 1000.0, cover_us / 1000.0, row_us / 1000.0])
