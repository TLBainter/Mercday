class_name MapVehicleMotionCases extends RefCounted
#Per-frame vehicle motion: an ease pushes every 60 Hz frame, a push marks the render gate, merc legs read the minute
#fraction on airship, coach and train legs, a long drive lands within LONG_PASS_FRAMES at one slice a frame, a pose
#push or smoke away from the camera leaves the gate clean, and the tick timing sections nest.

const FRAME_S: float = 1.0 / 60.0


static func run_all(res: Dictionary, host: Node) -> void:
	_frame_emits(res, host)
	await _gate_marks(res, host)
	_merc_fraction(res)
	_moving_point(res)
	_night_ticks(res, host)
	_long_drive(res, host)
	_timing_sections(res)


static func _frame_emits(res: Dictionary, host: Node) -> void:
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), null)
	sim.set_window(Rect2())
	sim.refresh(10, true)
	sim._refresh(40, false, 10, INF)
	var emits := TestFixtures.count_signal(sim.poses_changed)
	for f: int in 10:
		sim._process(FRAME_S)
	TestFixtures.check(res, "an ease emits poses on each of 10 frames at 60 Hz", emits.count == 10,
		"emits %d ease_s %.2f k %.3f" % [emits.count, sim._ease_s, sim._k])
	MapTestFixtures.drop(sim)


static func _gate_marks(res: Dictionary, host: Node) -> void:
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var rig: MapVehicleRig = view.find_child("VehicleRig", true, false) as MapVehicleRig
	var gate: MapRenderGate = view.gate()
	TestFixtures.check(res, "the view holds a VehicleRig and a render gate", rig != null and gate != null, "")
	if rig != null and gate != null:
		MapTestFixtures.hush_clocks(host, true)
		var sim: MapVehicleSim = rig.sim()
		rig._cam_rect = Rect2()
		sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), null)
		sim.set_window(Rect2())
		sim.refresh(10, true)
		for f: int in 3:
			await host.get_tree().process_frame
		var emits := TestFixtures.count_signal(sim.poses_changed)
		gate._dirty = false
		sim._refresh(40, false, 10, INF)
		sim._process(FRAME_S)
		TestFixtures.check(res, "an eased pose push marks the render gate dirty", emits.count == 1 and gate.is_dirty(),
			"emits %d dirty %s" % [emits.count, gate.is_dirty()])
		sim._process(2.0)
		var at_end: int = emits.count
		gate._dirty = false
		for f: int in 3:
			sim._process(FRAME_S)
		TestFixtures.check(res, "after the ease ends with no movement the gate stays clean",
			not gate.is_dirty() and emits.count == at_end and not sim.is_processing(),
			"dirty %s emits %d->%d processing %s" % [gate.is_dirty(), at_end, emits.count, sim.is_processing()])
		rig._cam_rect = Rect2(-100000.0, -100000.0, 10.0, 10.0)
		var before: int = emits.count
		gate._dirty = false
		sim._refresh(70, false, 40, INF)
		sim._process(FRAME_S)
		TestFixtures.check(res, "a pose push with no changed pose near the camera leaves the gate clean",
			emits.count > before and not gate.is_dirty(), "emits %d->%d dirty %s changed %s" % [before, emits.count,
			gate.is_dirty(), str(sim.changed_rect())])
		sim._process(2.0)
		var smoke: MapSmoke = rig._smoke
		smoke.set_fires(PackedVector2Array(), false)
		smoke._process(MapSmoke.LIFE_S + 0.1)
		smoke.set_fires(PackedVector2Array([Vector2(100.0, 100.0)]), true, PackedFloat32Array([0.0]))
		smoke._process(FRAME_S)
		gate._dirty = false
		for f: int in 30:
			smoke._process(FRAME_S)
		TestFixtures.check(res, "fire smoke with no anim clock fire frame leaves the gate clean over 30 frames",
			smoke.live() > 0 and not gate.is_dirty(), "live %d dirty %s" % [smoke.live(), gate.is_dirty()])
		smoke.set_fires(PackedVector2Array(), false)
		MapTestFixtures.hush_clocks(host, false)
	view.queue_free()
	await host.get_tree().process_frame


static func _merc_fraction(res: Dictionary) -> void:
	var m: MapMercVehicles = MapMercVehicles.new()
	var run: ActiveRun = ActiveRun.new()
	run.depart_minute = 1000
	run.hours = 10.0
	var path: Dictionary = {"pts": PackedVector2Array([Vector2(0, 0), Vector2(100, 0)]),
		"w": PackedFloat32Array([0.0, 100.0]), "rails": []}
	m._links[3] = {"entry_id": 3, "run": run}
	m._trips[3] = {"key": "", "out": path, "back": path, "plans": {}, "out_min": 100, "back_min": 100,
		"kind_out": &"airship", "kind_back": &"airship"}
	m._slot[3] = MapMercVehicles._pool_lo(&"airship")
	var a: Array[Dictionary] = m.pose_at(1010, 0.0)
	var b: Array[Dictionary] = m.pose_at(1010, 0.5)
	var xa: float = (a[0]["img"] as Vector2).x if a.size() == 1 else -1.0
	var xb: float = (b[0]["img"] as Vector2).x if b.size() == 1 else -1.0
	TestFixtures.check(res, "a merc airship leg moves within the minute: frac 0.5 sits half a minute on",
		is_equal_approx(xa, 10.0) and is_equal_approx(xb, 10.5), "x %.3f vs %.3f" % [xa, xb])
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), m)
	sim.refresh(1010, true)
	sim._from = 1010.0
	sim._to = 1011.0
	var mid: Vector2 = Vector2(-1.0, -1.0)
	for p: Dictionary in sim._build(0.5):
		if String(p.get("livery", "")) == "merc":
			mid = p["img"]
	TestFixtures.check(res, "the sim build at k 0.5 between minutes 1010 and 1011 poses the merc at 10.5",
		is_equal_approx(mid.x, 10.5), str(mid))
	sim.free()
	var start: int = MapVehicleConst.NIGHT_HALT_TO + 60
	for kind: StringName in [&"coach", &"train"]:
		var trip: Dictionary = {"out": path, "back": path}
		if kind == &"coach":
			trip["plans"] = {}
		var p0: Vector3 = MapMercVehicles._leg_prog(trip, 0, kind, start, 200, start + 50, 0.0)
		var p5: Vector3 = MapMercVehicles._leg_prog(trip, 0, kind, start, 200, start + 50, 0.5)
		var p1: Vector3 = MapMercVehicles._leg_prog(trip, 0, kind, start, 200, start + 51, 0.0)
		TestFixtures.check(res, "a merc %s leg moves within the minute: frac 0.5 sits halfway to the next minute" % kind,
			p1.x > p0.x and is_equal_approx(p5.x, (p0.x + p1.x) * 0.5),
			"f %.5f %.5f %.5f" % [p0.x, p5.x, p1.x])


static func _moving_point(res: Dictionary) -> void:
	var table: MapVehicleTimetable = MapTestFixtures.sim_table()
	var bad: PackedStringArray = PackedStringArray()
	var moving: int = 0
	for minute: float in [20.0, 50.37, 99.5, 130.25, 180.0]:
		var pose: Dictionary = table.pose_at(0, minute)
		var at: Vector2 = table.moving_point(0, minute)
		if bool(pose["moving"]):
			moving += 1
		var same: bool = MapSpace.map_to_img(at) == pose["img"] if bool(pose["moving"]) else at == Vector2.INF
		if not same:
			bad.append("%.2f %s %s" % [minute, str(at), str(pose["img"])])
	TestFixtures.check(res, "a moving coach's moving_point is the pose_at point; still, it is INF",
		bad.is_empty() and moving >= 2, "moving %d bad %s" % [moving, str(bad)])


static func _loaded_sim(res: Dictionary, host: Node) -> MapVehicleSim:
	var have: bool = MapTestFixtures.require_baked(res, MapVehicleTimetable.FILE_NAME.get_basename())
	have = MapTestFixtures.require_baked(res, "vehicle_zones") and have
	var table: MapVehicleTimetable = MapVehicleTimetable.load_default() if have else null
	var zones: MapVehicleZones = MapVehicleZones.load_default() if have else null
	if table == null or zones == null:
		return null
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(table, zones, MapMercVehicles.new())
	sim.set_window(Rect2())
	return sim


static func _night_ticks(res: Dictionary, host: Node) -> void:
	var sim: MapVehicleSim = _loaded_sim(res, host)
	if sim == null:
		return
	var day: int = (TrynnCalendar.day_index(TrynnCalendar.START_MINUTE) + 1) * CampaignClock.MINUTES_PER_DAY
	var budget: float = MapVehicleConst.ACCOUNT_BUDGET_MS
	for start: Array in [[ClockRunner.DAY_END, "6:00 PM to 8:00 PM"], [360, "6:00 AM to 8:00 AM"]]:
		var from: int = day + int(start[0])
		var to: int = from + 120
		sim.refresh(from, true)
		sim._refresh(to, false, from, budget)
		var frames: int = 1
		while sim.pass_open() and frames < MapVehicleConst.LONG_PASS_FRAMES:
			sim._pass_frame = -1
			sim._process(FRAME_S)
			frames += 1
		TestFixtures.check(res, "a 120-minute night tick (%s) is no long pass and eases over the tick time" % start[1],
			not sim.pass_open() and not sim._pass_long and sim._acc == to and sim._k < 1.0
			and is_equal_approx(sim._ease_s, sim._tick_s),
			"open %s long %s acc %d to %d k %.2f ease_s %.2f tick_s %.2f" % [sim.pass_open(), sim._pass_long, sim._acc,
			to, sim._k, sim._ease_s, sim._tick_s])
		sim._close_pass()
	MapTestFixtures.drop(sim)


static func _long_drive(res: Dictionary, host: Node) -> void:
	var sim: MapVehicleSim = _loaded_sim(res, host)
	if sim == null:
		return
	var from: int = (TrynnCalendar.day_index(TrynnCalendar.START_MINUTE) + 1) * CampaignClock.MINUTES_PER_DAY \
		+ ClockRunner.DAY_END
	var to: int = from + 840
	sim.refresh(from, true)
	var budget: float = MapVehicleConst.ACCOUNT_BUDGET_MS
	sim._refresh(to, false, from, budget)
	var frames: int = 1
	var budgets: PackedFloat32Array = PackedFloat32Array()
	var same_frame_open: bool = false
	if sim.pass_open():
		var slices: int = sim._pass_slices
		sim._process(FRAME_S)
		same_frame_open = sim._pass_slices == slices
	while sim.pass_open() and frames < MapVehicleConst.LONG_PASS_FRAMES:
		budgets.append(sim._slice_budget(budget))
		sim._pass_frame = -1
		sim._process(FRAME_S)
		frames += 1
	TestFixtures.check(res, "an 840-minute long drive commits within %d frames" % MapVehicleConst.LONG_PASS_FRAMES,
		not sim.pass_open() and frames <= MapVehicleConst.LONG_PASS_FRAMES and sim._acc == to,
		"frames %d open %s acc %d to %d ms/min %.4f" % [frames, sim.pass_open(), sim._acc, to, sim._long_ms_per_min])
	TestFixtures.check(res, "a pass never runs a second slice in the frame it opened", same_frame_open, "")
	TestFixtures.check(res, "the long drive snaps and records its long ms per minute",
		sim._k >= 1.0 and sim._long_ms_per_min > 0.0,
		"k %.2f long ms/min %.4f" % [sim._k, sim._long_ms_per_min])
	var in_cap: bool = true
	for k: int in budgets.size():
		var b: float = budgets[k]
		var last: bool = k == budgets.size() - 1
		if not ((b >= budget and b <= MapVehicleConst.LONG_SLICE_MS) or (last and is_inf(b))):
			in_cap = false
	TestFixtures.check(res, "each later long drive slice runs %.1f to %.1f ms, the slice at the frame cap the rest"
		% [budget, MapVehicleConst.LONG_SLICE_MS], in_cap, "budgets %s" % str(budgets))
	sim._finish(sim._build(1.0))
	sim._refresh(to + 60, false, to, budget)
	TestFixtures.check(res, "a 60-minute day pass keeps the %.1f ms slice budget" % budget,
		not sim._pass_long and is_equal_approx(sim._slice_budget(budget), budget),
		"long %s budget %.2f" % [sim._pass_long, sim._slice_budget(budget)])
	sim._close_pass()
	MapTestFixtures.drop(sim)

static func _timing_sections(res: Dictionary) -> void:
	var was_on: bool = MapTickTiming.enabled()
	MapTickTiming.stop()
	MapTickTiming.enter(&"probe_phase")
	MapTickTiming.leave(&"probe_phase")
	MapTickTiming.mark(&"probe_phase")
	TestFixtures.check(res, "timing off: enter, leave and mark leave no phase or count",
		not MapTickTiming.phases().has(&"probe_phase") and MapTickTiming.count(&"probe_phase") == 0, "")
	MapTickTiming.start()
	MapTickTiming.begin()
	MapTickTiming.enter(MapTickTiming.TICK)
	MapTickTiming.enter(MapTickTiming.PROCESS)
	_spin(2000)
	MapTickTiming.leave(MapTickTiming.PROCESS)
	_spin(500)
	MapTickTiming.leave(MapTickTiming.TICK)
	var ph: Dictionary = MapTickTiming.phases()
	var own: float = MapTickTiming.self_ms(MapTickTiming.TICK)
	var want: float = float(ph.get(MapTickTiming.TICK, 0.0)) - float(ph.get(MapTickTiming.PROCESS, 0.0))
	var top: Array = MapTickTiming.longest()
	TestFixtures.check(res, "timing sections nest: the tick self ms leaves out process_until, the leaf is longest",
		MapTickTiming.ticks() == 1 and absf(own - want) < 0.001 and top[0] == MapTickTiming.PROCESS
		and MapTickTiming.count(MapTickTiming.TICK) == 1,
		"ticks %d self %.3f want %.3f longest %s" % [MapTickTiming.ticks(), own, want, str(top)])
	MapTickTiming.begin()
	TestFixtures.check(res, "a new tick clears the phases of the last", MapTickTiming.phases().is_empty()
		and MapTickTiming.ticks() == 2, "")
	MapTickTiming.enter(MapTickTiming.MAP_CLOCK)
	_spin(300)
	for phase: StringName in [MapTickTiming.ZONES, MapTickTiming.STEP, MapTickTiming.BUILD, MapTickTiming.PUSH]:
		MapTickTiming.enter(phase)
		_spin(400)
		MapTickTiming.leave(phase)
	_spin(300)
	MapTickTiming.leave(MapTickTiming.MAP_CLOCK)
	ph = MapTickTiming.phases()
	var kids: float = 0.0
	for phase: StringName in [MapTickTiming.ZONES, MapTickTiming.STEP, MapTickTiming.BUILD, MapTickTiming.PUSH]:
		kids += float(ph.get(phase, 0.0))
	var held: float = float(MapTickTiming.held().get(MapTickTiming.MAP_CLOCK, 0.0))
	var clock_self: float = MapTickTiming.self_ms(MapTickTiming.MAP_CLOCK)
	TestFixtures.check(res, "map_clock holds zones, step_one, build and push: its self ms leaves all four out",
		kids >= 1.6 and absf(held - kids) < 0.001
		and absf(clock_self - (float(ph.get(MapTickTiming.MAP_CLOCK, 0.0)) - kids)) < 0.001,
		"children %.3f held %.3f self %.3f" % [kids, held, clock_self])
	MapTickTiming.begin()
	MapTickTiming.enter(MapTickTiming.SCHEDULER)
	MapTickTiming.suspend()
	_spin(3000)
	MapTickTiming.resume()
	MapTickTiming.leave(MapTickTiming.SCHEDULER)
	var sched: float = float(MapTickTiming.phases().get(MapTickTiming.SCHEDULER, 0.0))
	TestFixtures.check(res, "a suspended section adds no ms until it resumes", sched < 2.0, "scheduler %.3f" % sched)
	if not was_on:
		MapTickTiming.stop()


static func _spin(usec: int) -> void:
	var t0: int = Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < usec:
		pass
