class_name MapTrainHaltCases extends RefCounted
#Cases for MapVehicleTests: train frames over every hold, on rail, halt and resume, relink, night halts, yield.
const DT: float = MapVehicleConst.POSE_DT
const DW: float = MapVehicleConst.DWELL_TRAIN_MIN * 1.0
const NAMES: Array[String] = ["step", "rail", "order", "still", "resume", "centre"]
class Run extends RefCounted:  #frame checks for baked row i; ex: minutes mod cycle exempt from the step and resume checks
	var t: MapVehicleTimetable = null
	var i: int = 0
	var grid: Dictionary = {}
	var ex: Dictionary = {}
	var folds: Array[float] = []
	var bad: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0])
	var first: Array[String] = ["", "", "", "", "", ""]
	var pp: Dictionary = {}
	var ref: Dictionary = {}
	var bound: int = 1
	var n: Vector3i = Vector3i.ZERO
	var hold: Vector2i = Vector2i(-1, -2)
	var mp: float = 0.0
	var armed: bool = false
	var span: Vector2i = Vector2i(1 << 30, -1)  #first and last frame minute
	var cl: float = MapTrainCases.engine_chord()
	func fault(k: int, m: float, what: String) -> void:
		bad[k] += 1
		first[k] = "%s minute %.2f %s" % [t.row(i)["livery"], m, what] if first[k] == "" else first[k]
	func drive(sim: MapVehicleSim, a: int, b: int, s: int) -> void:
		sim.refresh(a, true)
		pp = sim.poses()[i]
		mp = a
		armed = false
		for m: int in range(a, b, s):
			sim._on_ticked(m, m + s)
			sim._pass_frame = -1
			bound = ceili(absf(sim._to - sim._from) * MapVehicleConst.POSE_DT / sim._ease_s) + 1
			var f: int = 0
			while f == 0 or (sim.is_processing()
					and f <= ceili(sim._ease_s / MapVehicleConst.POSE_DT) + 1 + MapVehicleConst.LONG_PASS_FRAMES):
				if f > 0:
					sim._process(MapVehicleConst.POSE_DT)
				frame(sim.poses()[i], lerpf(sim._eff_from[i], sim._eff_to[i], sim._k), f == 0 and not sim.is_processing())
				f += 1
	func frame(p: Dictionary, m: float, snap: bool = false) -> void:
		var o: Vector2 = MapSpace.map_to_img(Vector2.ZERO)
		var img: Vector2 = p["img"]
		var x: bool = false
		var step: float = img.distance_to(pp["img"])
		var dm: float = absf(m - mp)
		var k: float = float(p["km"])
		for e: int in range(floori(minf(m, mp)) + 1, ceili(maxf(m, mp)) + 1):
			x = x or ex.has(posmod(e - t._offsets[i], t.cycle_of(i)))
		var sn: bool = snap and not bool(p["moving"]) and not bool(pp["moving"])  #nothing moves at either end: the tick snaps
		if not (x or sn) and (step > 0.28 * dm + 0.01 or (step > 0.01 and dm > bound and bool(p["moving"]))):
			fault(0, m, "step %.2f px over %.2f min (bound %d)" % [step, dm, bound])
		var cs: PackedVector3Array = p["cars"]
		var bs: PackedVector4Array = p["bogies"]
		var tp: PackedVector2Array = t._paths[i]
		for c: int in cs.size():
			var mid: Vector2 = (Vector2(bs[c].x, bs[c].y) + Vector2(bs[c].z, bs[c].w)) * 0.5 - o
			var d: float = MapTrainCases._dist(grid, mid, 3) if minf(mid.distance_to(tp[0]),
				mid.distance_to(tp[-1])) > cl else 0.0
			d = maxf(d, MapTrainCases._dist(grid, Vector2(cs[c].x, cs[c].y) - o, 3))  #A chord mid at a terminus is exempt
			if not (d <= 1.0):
				fault(1, m, "car %d %.2f px off the rail" % [c, d])
		var lo: float = k - MapConst.km(MapTrainConsist.length_px() + 1.0)
		var hi: float = k + MapConst.km(1.0)
		var fd: bool = folds.any(func(f: float) -> bool: return f >= lo and f <= hi)
		n += Vector3i(1, int(x or sn), int(fd))  #frames, exempt frames, car order skips with a fold in the consist window
		if not fd:
			t._locate(i, m)
			var sg: float = 1.0 if t._dir < 0.0 else -1.0
			var pk: Array = Array(cs).map(func(v: Vector3) -> float: return _proj(Vector2(v.x, v.y) - o, lo, hi))
			for c: int in cs.size() - 1:
				var want: float = sg * (MapTrainConsist.offset_px(c + 1) - MapTrainConsist.offset_px(c))
				var sp: float = (float(pk[c + 1]) - float(pk[c])) / MapConst.KM_PER_PX
				if absf(sp - want) > 0.05:
					fault(2, m, "cars %d-%d %.2f px apart, want %.2f" % [c, c + 1, sp, want])
		var inh: bool = m >= hold.x and m <= hold.y
		var go: bool = armed and m > hold.y and (x or bool(p["moving"]))
		var ri: Vector2 = ref.get("img", img)
		var r: float = img.distance_to(ri)
		if inh and not (img.is_equal_approx(ri) and is_equal_approx(float(p["heading"]), float(ref["heading"]))):
			fault(3, m, "moved %.3f px inside the hold" % r)
		if go and not x and r > 0.29 * maxf(1.0, m - hold.y):
			fault(4, m, "resume step %.2f px after minute %d" % [r, hold.y])
		armed = (armed and not go) or inh
		pp = p
		mp = m
		span = Vector2i(mini(span.x, floori(m)), maxi(span.y, ceili(m)))
	func _proj(q: Vector2, lo: float, hi: float) -> float:
		var pts: PackedVector2Array = t._paths[i]
		var cum: PackedFloat32Array = t._cums[i]
		var best: float = INF
		var out: float = lo
		for j: int in range(maxi(1, cum.bsearch(lo)), mini(mini(cum.size(), pts.size()), cum.bsearch(hi, false) + 1)):
			var ab: Vector2 = pts[j] - pts[j - 1]
			var f: float = clampf((q - pts[j - 1]).dot(ab) / ab.length_squared(), 0.0, 1.0) if ab != Vector2.ZERO else 0.0
			if q.distance_squared_to(pts[j - 1] + ab * f) < best:
				best = q.distance_squared_to(pts[j - 1] + ab * f)
				out = lerpf(cum[j - 1], cum[j], f)
		return out
static func run_all(res: Dictionary, host: Node) -> void:
	_busy_relink(res, host)
	_departure_yield(res, host)
	_empty_crossings(res)
	MapTrainYieldCases.run_all(res, host)
	var need: Array = ["vehicle_routes", "rail_aligned", "station_list"]
	if not need.all(func(k: String) -> bool: return MapTestFixtures.require_baked(res, k)):
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + "vehicle_routes.json"))
	var vs: Array = d.get("vehicles", [])
	var rows: Array = vs.filter(func(v: Variant) -> bool: return v is Dictionary and str(v.get("kind", "")) == "train")
	TestFixtures.check(res, "baked vehicle_routes has 2 train rows", rows.size() == 2, "%d rows" % rows.size())
	if rows.size() != 2:
		return
	var t: MapVehicleTimetable = MapVehicleTimetable.from_data({"period_min": int(d.get("period_min", 0)), "vehicles": rows})
	var grid: Dictionary = MapTrainCases.rail_grid([])
	var sl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + "station_list.json"))
	_station_holds(res, t)
	_train_holds(res, host, t, grid, sl.get("stops", []))
	if MapTestFixtures.require_baked(res, "vehicle_zones"):
		_crossing_cases(res, host)
static func _train_holds(res: Dictionary, host: Node, t: MapVehicleTimetable, grid: Dictionary, sl: Array) -> void:
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(t, MapVehicleZones.new(), null)
	var runs: Array[Run] = []
	var lkm: float = MapConst.km(MapTrainConsist.length_px())
	var mo: float = 0.0  #mean car centre px behind the tip (46.2)
	for c: int in MapTrainConsist.CARS.size():
		mo += MapTrainConsist.offset_px(c) / MapTrainConsist.CARS.size()
	for i: int in 2:
		var cx: Run = Run.new()
		cx.t = t
		cx.i = i
		cx.grid = grid
		runs.append(cx)
		var r: Dictionary = t.row(i)
		var off: int = t._offsets[i]
		var cyc: int = t.cycle_of(i)
		var sq: PackedFloat32Array = t._segs[i]
		var sa: Array = Array(sq)
		for w: Vector4 in MapTrainCases._jumps(sq):
			cx.ex[posmod(ceili(sq[int(w.x)]), cyc)] = true
		var mv: Array = range(0, sq.size(), 4).filter(func(q: int) -> bool: return sq[q + 1] > sq[q] and sq[q + 2] != sq[q + 3])
		for k: int in mv.size():  #a run whose next run reverses ends at a terminus or the fold: the engine changes ends
			var q: int = mv[k]
			var q2: int = mv[(k + 1) % mv.size()]
			if signf(sq[q + 3] - sq[q + 2]) != signf(sq[q2 + 3] - sq[q2 + 2]):
				cx.ex[posmod(ceili(sq[q + 1]), cyc)] = true
		cx.folds = MapTrainCases.folds(t, i)
		var st: Array = MapTrainCases.stands(r, sl, lkm)
		var far: Vector3 = Vector3.ZERO
		for h: int in VehicleTimetable.holds(sq):
			var q: int = h * 4
			var k0: float = sq[q + 2]
			var hs: int = off + ceili(sq[q])
			var he: int = MapTrainCases.dwell_end(sa, q, off + floori(sq[q + 1]))
			if he < hs or sq[q + 1] <= sq[q]:
				continue
			cx.hold = Vector2i(hs, he)
			cx.ref = t.pose_at(i, hs)
			var mean: Vector2 = Vector2.ZERO
			for b: Vector4 in cx.ref["bogies"] as PackedVector4Array:
				mean += (Vector2(b.x, b.y) + Vector2(b.z, b.w)) * 0.1
			t._locate(i, hs)
			t._at(i, k0 - (lkm - MapConst.km(mo) if t._dir < 0.0 else MapConst.km(mo)))
			var sd: float = float(st.map(func(s: float) -> float: return absf(s - k0)).min()) / MapConst.KM_PER_PX
			if absf(sq[q + 1] - sq[q] - DW) <= 0.01 and sd > 1.0:
				cx.fault(5, hs, "dwell km %.3f %.2f px off a stand km" % [k0, sd])
			far = Vector3(far.x + float(sd > 20.0), maxf(far.y, sd), maxf(far.z, MapSpace.map_to_img(t._pt).distance_to(mean)))
			for s: int in [1, 5, 15, 60]:
				var w: int = 3 if s == 1 else 2 * s
				var g0: int = hs if s == 1 else floori(hs / float(s)) * s
				var g1: int = he if s == 1 else ceili(he / float(s)) * s
				var two: bool = g1 - w > g0 + w
				cx.drive(sim, g0 - w, (g0 if two else g1) + w, s)
				if two:
					cx.drive(sim, g1 - w, g1 + w, s)
		for d: int in range(floori(off / 1440.0) * 1440, off + cyc + 1, 1440):
			cx.drive(sim, d + 1080, d + 1920, 120)
		print("NOTE %s %d hold frames, %d fold/snap exempt, %d fold order skips; %d holds over 20 px off a station (max %.1f)"
			% [r["livery"], cx.n.x, cx.n.y, cx.n.z, int(far.x), far.y] + ", chord mid mean max %.2f px off the stand" % far.z)
	MapTestFixtures.drop(sim)
	_check(res, runs, "engine step <= 0.28 px per eased min over every hold, ticks 1/5/15/60/120, 18:00 to 08:00 "
		+ "included (fold jumps and snaps exempt)", [0])
	_check(res, runs, "cars and chord mids (terminus ends exempt) within 1 px of the rail; car order by offset_px "
		+ "+-0.05 px", [1, 2])
	_check(res, runs, "holds still, resume <= 0.29 px/min, 60 min dwell km within 1 px of a station stand", [3, 4, 5])
static func _check(res: Dictionary, runs: Array[Run], title: String, ks: Array) -> void:
	var out: PackedStringArray = PackedStringArray()
	var nb: int = 0
	for cx: Run in runs:
		for k: int in ks:
			nb += cx.bad[k]
			out.append("%s %s %d of %d frames, minutes %d-%d%s" % [cx.t.row(cx.i)["livery"], NAMES[k],
				cx.bad[k], cx.n.x, cx.span.x, cx.span.y, "" if cx.first[k] == "" else ", first " + cx.first[k]])
	TestFixtures.check(res, title, nb == 0, "; ".join(out))
static func _stop_row(path: Array) -> Dictionary:
	var kpm: float = MapVehicleConst.km_per_min("train")
	var lkm: float = MapConst.km(MapTrainConsist.length_px())
	var r1: float = (90.0 - lkm) / kpm
	var r2: float = r1 + 60.0 + (125.86 - 90.0) / kpm
	return {"kind": "train", "livery": "copper", "cycle_min": 1000, "offset_min": 0, "cum_km": [0.0, 125.86], "path": path,
		"seg": [0.0, r1, lkm, 90.0, r1, r1 + 60.0, 90.0, 90.0, r1 + 60.0, r2, 90.0, 125.86, r2, 1000.0, 125.86, 125.86]}
static func _busy_relink(res: Dictionary, host: Node) -> void:
	var t: MapVehicleTimetable = MapVehicleTimetable.from_data({"period_min": 1000,
		"vehicles": [_stop_row([100.0, -100.0, 100.0, 100.0])]})
	var clock: ClockRunner = MapTestFixtures.node(host, ClockRunner.new()) as ClockRunner
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(t, MapVehicleZones.new(), null)
	sim.bind_clock(clock)
	var rig: MapVehicleRig = MapVehicleRig.new()
	rig._merc = MapMercVehicles.new()
	rig._sim = sim
	var was: ClockRunner = GameState.clock
	var now: int = CampaignClock.minutes
	GameState.clock = clock
	var ok: bool = true
	var got: PackedStringArray = PackedStringArray()
	var note: PackedStringArray = PackedStringArray()
	for ab: Vector2i in [Vector2i(60, 120), Vector2i(1080, 1200)]:
		sim.refresh(ab.x, true)
		var p0: Vector2 = sim.poses()[0]["img"]
		CampaignClock.minutes = ab.y
		clock.busy = true
		rig._relink()
		clock.ticked.emit(ab.x, ab.y)
		clock.busy = false
		var eased: bool = sim.is_processing()
		var bound: int = ceili((ab.y - ab.x) * DT / sim._ease_s) + 1
		sim._pass_frame = -1
		sim._process(DT)
		var m: float = lerpf(sim._eff_from[0], sim._eff_to[0], sim._k)
		var step: float = (sim.poses()[0]["img"] as Vector2).distance_to(p0)
		ok = ok and eased and m - ab.x <= bound and step <= 0.28 * (m - ab.x) + 0.01
		sim._finish(sim._build(1.0))
		got.append("copper minute %d to %d eased %s, frame 1 minute %.2f step %.2f px" % [ab.x, ab.y, eased, m, step])
		var half: Vector2 = t.pose_at(0, roundi((ab.x + ab.y) * 0.5))["img"]
		note.append("%d to %d %.2f px" % [ab.x, ab.y, half.distance_to(t.pose_at(0, ab.y)["img"])])
	GameState.clock = was
	CampaignClock.minutes = now
	print("NOTE a snap at k 0.5 would jump %s" % ", ".join(note))
	TestFixtures.check(res, "relink in a busy tick keeps the ease", ok, "; ".join(got))
	sim.unbind_clock()
	rig.free()
	MapTestFixtures.drop(sim)
	MapTestFixtures.drop(clock)
static func _station_holds(res: Dictionary, t: MapVehicleTimetable) -> void:
	var bad: Array[String] = []
	var long: PackedStringArray = PackedStringArray()  #holds of 400 min or more checked
	for i: int in t.count():
		var seg: PackedFloat32Array = t._segs[i]
		var lv: String = str(t.row(i)["livery"])
		var off: int = t._offsets[i]
		var sk: Array[float] = []
		var lo: float = INF
		var hi: float = -INF  #Station km: dwells, fold halves, termini
		for q: int in range(0, seg.size() - 3, 4):
			lo = min(lo, seg[q + 2], seg[q + 3])
			hi = max(hi, seg[q + 2], seg[q + 3])
			var dur: float = seg[q + 1] - seg[q]
			if seg[q + 2] == seg[q + 3] and (absf(dur - DW) <= 0.01 or absf(dur - DW * 0.5) <= 0.01):
				sk.append(seg[q + 2])
		sk.append_array([lo, hi])
		var n: Vector3i = Vector3i.ZERO
		var lm: Vector2 = Vector2(-1.0, 0.0)  #first, current leg min
		var dw: int = MapVehicleConst.NIGHT_HALT_FROM - MapVehicleConst.NIGHT_HALT_TO  #a leg over the day window runs the night
		for q: int in range(0, seg.size() - 3, 4):  #n: holds, long holds, legs through the night
			var dur: float = seg[q + 1] - seg[q]
			var k0: float = seg[q + 2]
			if seg[q + 2] != seg[q + 3]:
				lm.y += maxf(dur, 0.0)
			elif dur > 0.0:
				n += Vector3i(1, int(dur >= 400.0), int(lm.x >= 0.0 and lm.y > dw))
				lm = Vector2(lm.y if lm.x < 0.0 else lm.x, 0.0)
				if dur >= 400.0:
					long.append("%s minute %d" % [lv, off + ceili(seg[q])])
				if dur >= 400.0 and not sk.any(func(k: float) -> bool: return absf(k - k0) <= MapConst.km(1.0)):
					bad.append("%s minute %d km %.3f for %d min" % [lv, off + ceili(seg[q]), k0, roundi(dur)])
		n.z += int(lm.y + maxf(lm.x, 0.0) > dw)
		if t.cycle_of(i) % 1440 != 0:
			bad.append("%s cycle %d min" % [lv, t.cycle_of(i)])
		print("NOTE %s %d holds, %d of 400 min+, %d legs over the day window, cycle %d" % [lv, n.x, n.y, n.z, t.cycle_of(i)])
	TestFixtures.check(res, "every train hold of 400 min or more stands at a station km and cycles are whole days",
		bad.is_empty(), TestFixtures.detail(bad, long.size() + 2, "long holds and cycles") + "; holds " + ", ".join(long))
static func _departure_yield(res: Dictionary, host: Node) -> void:
	var zones: MapVehicleZones = MapVehicleZones.new()
	var train: Dictionary = _stop_row([0.0, 50.0, 200.0, 50.0])
	zones.add(Vector2(90.0 / MapConst.KM_PER_PX + 6.0, 50.0), 3.0, MapVehicleZones.Kind.CROSSING)
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	var tt: Array = [MapTestFixtures.sim_table().row(0), train]
	sim.setup(MapVehicleTimetable.from_data({"period_min": 1000, "vehicles": tt}), zones, null)
	var held: PackedInt32Array = PackedInt32Array([0])
	var none: PackedInt32Array = PackedInt32Array()
	var mm: int = floori(float(train["seg"][1])) - 3
	var ms: int = ceili(float(train["seg"][5])) - 2
	sim._acc = mm
	sim._step_one(1, 5, held, none, none)
	var mv: Vector2i = Vector2i(sim._delay[1], sim._yield[1])
	sim._acc = ms
	sim._step_one(1, 5, held, none, none)
	var at: Vector2i = Vector2i(sim._delay[1], sim._yield[1])
	sim._acc = ms + 5
	sim._step_one(1, 5, none, none, none)
	TestFixtures.check(res, "a train yields only while stopped at departure: moving keeps 0, stop end waits 5",
		mv == Vector2i.ZERO and at == Vector2i(5, 1) and sim._delay[1] == 5, "copper minute %d delay %d yield %d; minute %d"
		% [mm, mv.x, mv.y, ms] + " delay %d yield %d; minute %d empty held delay %d" % [at.x, at.y, ms + 5, sim._delay[1]])
	MapTestFixtures.drop(sim)
static func _empty_crossings(res: Dictionary) -> void:
	var empty: MapVehicleTimetable = MapVehicleTimetable.from_data({"period_min": 1000, "vehicles": []})
	var cs: Array[MapTrainCrossings] = [MapTrainCrossings.new(), MapTrainCrossings.new(null, MapVehicleZones.new()),
		MapTrainCrossings.new(empty, MapVehicleZones.new())]
	var bad: Array[String] = []
	for i: int in cs.size():
		var c: MapTrainCrossings = cs[i]
		if c.row_count() != 0 or c.pass_count() != 0 or c.held(0, 100) or c.clear_from(0, 100, 30) != 100:
			bad.append("table %d rows %d passes %d" % [i, c.row_count(), c.pass_count()])
	TestFixtures.check(res, "a null or empty timetable gives an empty crossing table, never held, clear at once",
		bad.is_empty(), "; ".join(bad))
static func _crossing_cases(res: Dictionary, host: Node) -> void:
	var t: MapVehicleTimetable = MapVehicleTimetable.load_default()
	var zones: MapVehicleZones = MapVehicleZones.load_default()
	var c: MapTrainCrossings = MapTrainCrossings.new(t, zones)
	_crossing_rows(res, t, zones, c)
	_crossing_held(res, host, t, zones, c)
	_crossing_clear(res, t, zones, c)
#Reference table: every segment of every train row against every CROSSING zone, sorted by zone index, then segment.
static func _crossing_rows(res: Dictionary, t: MapVehicleTimetable, zones: MapVehicleZones, c: MapTrainCrossings) -> void:
	var want_rows: PackedInt32Array = PackedInt32Array()
	var want: Array = []
	for i: int in t.count():
		var r: Dictionary = t.row(i)
		if str(r.get("kind", "")) != "train":
			continue
		var p: Array = r.get("path", [])
		var cum: Array = r.get("cum_km", [])
		var hits: Array = []
		for j: int in range(1, mini(p.size() >> 1, cum.size())):
			var a: Vector2 = Vector2(p[2 * j - 2], p[2 * j - 1])
			var b: Vector2 = Vector2(p[2 * j], p[2 * j + 1])
			for z: int in zones.count():
				if not zones.has_kind(z, MapVehicleZones.Kind.CROSSING):
					continue
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(zones.center(z), a, b)
				if q.distance_to(zones.center(z)) > zones.radius_of(z):
					continue
				var f: float = a.distance_to(q) / maxf(a.distance_to(b), 0.001)
				hits.append([z, j, float(cum[j - 1]) + (float(cum[j]) - float(cum[j - 1])) * f])
		if hits.is_empty():
			continue
		hits.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
		want_rows.append(i)
		want.append(hits)
	var bad: Array[String] = []
	var kms: Array[PackedFloat32Array] = c.km_lists()
	var ids: Array[PackedInt32Array] = c.zone_lists()
	var imgs: Array[PackedVector2Array] = c.img_lists()
	if c.rows() != want_rows:
		bad.append("rows %s want %s" % [c.rows(), want_rows])
	for k: int in mini(want.size(), c.row_count()):
		var hits: Array = want[k]
		if ids[k].size() != hits.size():
			bad.append("row %d passes %d want %d" % [want_rows[k], ids[k].size(), hits.size()])
			continue
		var ref_km: PackedFloat32Array = PackedFloat32Array(hits.map(func(h: Array) -> float: return h[2]))
		for m: int in hits.size():
			var z: int = hits[m][0]
			if ids[k][m] != z or absf(kms[k][m] - ref_km[m]) > 1e-3 \
					or imgs[k][m].distance_to(MapSpace.map_to_img(zones.center(z))) > 1e-3:
				bad.append("row %d pass %d zone %d km %.4f want zone %d km %.4f" % [want_rows[k], m, ids[k][m], kms[k][m],
					z, ref_km[m]])
	TestFixtures.check(res, "the crossing table matches a segment by segment reference: rows, zones, km, centres",
		bad.is_empty() and c.row_count() > 0, "%d rows, %d passes; " % [c.row_count(), c.pass_count()]
		+ TestFixtures.detail(bad, c.pass_count(), "passes"))
#held at delay 0 equals the zones the sim scan returns, every minute of one cycle and every scan minute of the next; a
#held zone has a moving train near its pass by an independent distance check.
static func _crossing_held(res: Dictionary, host: Node, t: MapVehicleTimetable, zones: MapVehicleZones,
		c: MapTrainCrossings) -> void:
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(t, zones, null)
	var cycle: int = 0
	for i: int in c.rows():
		cycle = maxi(cycle, t.cycle_of(i))
	var zs: PackedInt32Array = c.crossing_zones()
	var bad: Array[String] = []
	var sampled: int = 0
	var busy: int = 0
	var runs: Dictionary = {}
	var shortest: int = MapVehicleConst.NEVER_MIN
	var far: int = 0
	var m: int = 0
	while m < 2 * cycle:
		var got: PackedInt32Array = sim._train_zones(m)
		sampled += 1
		var any: bool = false
		for z: int in zs:
			var h: bool = c.held(z, m)
			any = any or h
			if h != got.has(z):
				bad.append("minute %d zone %d held %s" % [m, z, h])
			if h and not _near_pass(t, c, z, m):
				far += 1
				bad.append("minute %d zone %d held with no moving train near its pass" % [m, z])
			if m >= cycle:
				continue
			if h:
				runs[z] = int(runs.get(z, 0)) + 1
			elif int(runs.get(z, 0)) > 0:
				if m - int(runs[z]) > 0:
					shortest = mini(shortest, int(runs[z]))
				runs[z] = 0
		busy += 1 if any else 0
		m += 1 if m < cycle else MapVehicleConst.STEP_CHECK_MIN
	MapTestFixtures.drop(sim)
	TestFixtures.check(res, "held matches the sim crossing scan at delay 0 and a moving train is near the pass",
		bad.is_empty() and busy > 0, "%d minutes, %d with a held crossing, %d far, shortest cover %d min; "
		% [sampled, busy, far, shortest] + TestFixtures.detail(bad, sampled * zs.size(), "zone minutes"))
#True when a row passing zone moves at minute with a car centre within CROSS_CAR_PX of the zone centre or its path km
#within CROSS_ENGINE_PX plus the consist length of the pass km.
static func _near_pass(t: MapVehicleTimetable, c: MapTrainCrossings, zone: int, minute: int) -> bool:
	var ids: Array[PackedInt32Array] = c.zone_lists()
	var kms: Array[PackedFloat32Array] = c.km_lists()
	var imgs: Array[PackedVector2Array] = c.img_lists()
	var reach: float = MapConst.km(MapVehicleConst.CROSS_ENGINE_PX + MapTrainConsist.length_px()) + 1e-3
	for k: int in ids.size():
		for j: int in ids[k].size():
			if ids[k][j] != zone:
				continue
			var cars: PackedVector3Array = t.moving_cars(c.row_of(k), minute)
			if cars.is_empty():
				continue
			if absf(t.km_at(c.row_of(k), minute) - kms[k][j]) <= reach:
				return true
			for car: Vector3 in cars:
				if Vector2(car.x, car.y).distance_to(imgs[k][j]) <= MapVehicleConst.CROSS_CAR_PX:
					return true
	return false
#clear_from against a brute force over the held answers at its scan minutes.
static func _crossing_clear(res: Dictionary, t: MapVehicleTimetable, zones: MapVehicleZones, c: MapTrainCrossings) -> void:
	var step: int = MapVehicleConst.STEP_CHECK_MIN
	var ks: Array[PackedInt32Array] = c.zone_lists()
	var bad: Array[String] = []
	var asked: int = 0
	var fallback: int = 0
	for z: int in c.crossing_zones():
		var bound: int = 0
		for k: int in ks.size():
			if ks[k].has(z):
				bound = maxi(bound, t.cycle_of(c.row_of(k)))
		for m: int in [0, 37, 503, 1201, (bound >> 1) + 3]:
			var free: Array[bool] = []
			for s: int in range(m, m + 2 * bound + step + 1, step):
				free.append(not c.held(z, s))
			for need: int in [7, 10, 30, 60, bound]:
				asked += 1
				var span: int = ceili(need / float(step))
				var want: int = -1
				for i: int in range(0, floori(bound / float(step)) + 1):
					if free.slice(i, i + span + 1).all(func(f: bool) -> bool: return f):
						want = m + i * step
						break
				var got: int = c.clear_from(z, m, need)
				fallback += 1 if got < 0 else 0
				if got != want or (need == bound and free.has(false) and got != -1):
					bad.append("zone %d minute %d need %d got %d want %d" % [z, m, need, got, want])
	var none: int = zones.count() + 7
	if c.clear_from(none, 211, 60) != 211 or c.held(none, 211):
		bad.append("zone %d with no pass: %d" % [none, c.clear_from(none, 211, 60)])
	TestFixtures.check(res, "clear_from gives the first free scan minute in one cycle, -1 past it, minute with no pass",
		bad.is_empty(), "%d asks, %d with no free window; " % [asked, fallback] + TestFixtures.detail(bad, asked, "asks"))
