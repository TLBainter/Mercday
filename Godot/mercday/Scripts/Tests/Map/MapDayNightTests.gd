class_name MapDayNightTests extends RefCounted
#Day and night curve, write guard, ease, tick walk, fire clock token and anim frame step; file and view cases are in
#MapDayNightCases.
#Run: godot --headless --path . -- --map-daynight-tests

const D0: int = TrynnCalendar.START_MINUTE - 480


class GateSpy extends MapRenderGate:
	var dirty: int = 0

	func _ready() -> void:
		set_process(false)

	func acquire(_who: StringName) -> void:
		pass

	func release(_who: StringName) -> void:
		pass

	func mark_dirty() -> void:
		dirty += 1


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var clock_was: int = CampaignClock.minutes
	_night_curve(res)
	_refresh_snap(res, host)
	_write_guard(res, host)
	_clock_binding(res, host)
	_fire_clock_view(res, host)
	_anim_tokens(res, host)
	_anim_frame_step(res, host)
	_night_ease(res, host)
	_daylight_curve(res, host)
	_tick_walk(res, host)
	await MapDayNightCases.run_all(res, host)
	MapShotCases.run(res, host)
	MapUniforms.set_gate(null)
	MapUniforms.set_night(0.0)
	MapUniforms.set_daylight(Vector3.ONE)
	MapUniforms.set_anim_frame(0)
	CampaignClock.minutes = clock_was
	return TestFixtures.summarize(res, "MAP DAYNIGHT")


static func near(a: float, b: float) -> bool:
	return absf(a - b) <= 1e-4 * maxf(1.0, maxf(absf(a), absf(b)))


static func _night_curve(res: Dictionary) -> void:
	var minutes: Array[int] = [0, 240, 300, 360, 420, 720, 1140, 1200, 1260, 1439]
	var want: Array[float] = [1.0, 1.0, 1.0, 0.5, 0.0, 0.0, 0.0, 0.5, 1.0, 1.0]
	var ok: bool = true
	var why: String = ""
	for i: int in minutes.size():
		var got: float = MapDayNight.night_at(minutes[i])
		if not near(got, want[i]):
			ok = false
			why += " m%d=%.4f(want %.1f)" % [minutes[i], got, want[i]]
	TestFixtures.check(res, "night curve samples", ok, why)
	var in_range: bool = true
	for m: int in 1440:
		var v: float = MapDayNight.night_at(m)
		in_range = in_range and v >= 0.0 and v <= 1.0
	TestFixtures.check(res, "night_at every minute in 0..1", in_range, "")
	var up: bool = near(MapDayNight.night_at(1140), 0.0) and near(MapDayNight.night_at(1260), 1.0)
	for m: int in range(1141, 1261):
		up = up and MapDayNight.night_at(m) >= MapDayNight.night_at(m - 1)
	TestFixtures.check(res, "dusk ramp non-decreasing 0 to 1", up, "")
	var down: bool = near(MapDayNight.night_at(300), 1.0) and near(MapDayNight.night_at(420), 0.0)
	for m: int in range(301, 421):
		down = down and MapDayNight.night_at(m) <= MapDayNight.night_at(m - 1)
	TestFixtures.check(res, "dawn ramp non-increasing 1 to 0", down, "")


static func _refresh_snap(res: Dictionary, host: Node) -> void:
	var day: MapDayNight = MapTestFixtures.node(host, MapDayNight.new()) as MapDayNight
	day.refresh(D0 + 960 + 1440, true)
	day.refresh(D0 + 720, true)
	TestFixtures.check(res, "noon target 0", day.target() == 0.0, "target %.4f" % day.target())
	TestFixtures.check(res, "noon last_written 0", day.last_written() == 0.0, "written %.4f" % day.last_written())
	TestFixtures.check(res, "minute wrap", TrynnCalendar.minute_of_day(D0 + 1500) == 60, "")
	day.refresh(D0 + 1440, true)
	TestFixtures.check(res, "midnight written 1", day.last_written() == 1.0, "written %.4f" % day.last_written())
	TestFixtures.check(res, "midnight target 1", day.target() == 1.0, "target %.4f" % day.target())
	MapTestFixtures.drop(day)
	MapUniforms.set_night(0.0)


static func _write_guard(res: Dictionary, host: Node) -> void:
	MapUniforms.set_night(0.0)
	var spy: GateSpy = GateSpy.new()
	MapUniforms.set_gate(spy)
	var day: MapDayNight = MapTestFixtures.node(host, MapDayNight.new()) as MapDayNight
	day.refresh(D0 + 1200, true)
	TestFixtures.check(res, "first write is 0.5", near(day.last_written(), 0.5), "written %.4f" % day.last_written())
	var n0: int = spy.dirty
	day.refresh(D0 + 1201)
	day._process(0.01)
	var sub: bool = day.shown() > 0.5 and day.shown() - 0.5 < MapConst.NIGHT_DIRTY_STEP and near(day.last_written(), 0.5)
	TestFixtures.check(res, "sub-step change not written", sub, "shown %.5f written %.4f" % [day.shown(), day.last_written()])
	TestFixtures.check(res, "sub-step change adds no dirty", spy.dirty == n0, "dirty %d to %d" % [n0, spy.dirty])
	day.refresh(D0 + 1202, true)
	TestFixtures.check(res, "step change written", near(day.last_written(), MapDayNight.night_at(1202)),
		"written %.4f" % day.last_written())
	TestFixtures.check(res, "step change adds dirty", spy.dirty > n0, "dirty %d to %d" % [n0, spy.dirty])
	MapUniforms.set_gate(null)
	MapTestFixtures.drop(day)
	spy.free()
	MapUniforms.set_night(0.0)


static func _clock_binding(res: Dictionary, host: Node) -> void:
	var day: MapDayNight = MapTestFixtures.node(host, MapDayNight.new()) as MapDayNight
	var clock: ClockRunner = MapTestFixtures.node(host, ClockRunner.new()) as ClockRunner
	day.bind_clock(clock)
	clock.ticked.emit(D0 + 600, D0 + 1200)
	TestFixtures.check(res, "ticked drives target", near(day.target(), 0.5), "target %.4f" % day.target())
	day.unbind_clock()
	clock.ticked.emit(D0 + 600, D0 + 720)
	TestFixtures.check(res, "unbound ignores ticks", near(day.target(), 0.5), "target %.4f" % day.target())
	MapTestFixtures.drop(day)
	MapTestFixtures.drop(clock)
	MapUniforms.set_night(0.0)


static func _fire_clock_view(res: Dictionary, host: Node) -> void:
	var day: MapDayNight = MapTestFixtures.node(host, MapDayNight.new()) as MapDayNight
	var anim: MapAnimClock = MapTestFixtures.node(host, MapAnimClock.new()) as MapAnimClock
	var layer: MapInstanceLayer = MapTestFixtures.node(host, MapInstanceLayer.new()) as MapInstanceLayer
	layer.setup({&"fire": QuadMesh.new()}, ShaderMaterial.new())
	var at: Vector3 = MapSpace.img_to_world(Vector2(2000, 1000), 100.0)
	var xforms: Array[Transform3D] = [Transform3D(Basis.IDENTITY, at), Transform3D(Basis.IDENTITY, at),
		Transform3D(Basis.IDENTITY, at)]
	layer.set_static(&"fire", xforms)
	layer.set_window(Rect2(1900, 900, 200, 200))
	day.bind(anim, layer)
	day.refresh(D0 + 720, true)
	TestFixtures.check(res, "noon clock idle", not anim.is_running(), "")
	day.refresh(D0 + 1440, true)
	TestFixtures.check(res, "midnight with fire in view runs", anim.is_running(), "visible %d" % layer.visible_count())
	layer.set_window(Rect2(10, 10, 20, 20))
	TestFixtures.check(res, "fire out of view stops", not anim.is_running() and layer.visible_count() == 0,
		"visible %d" % layer.visible_count())
	layer.set_window(Rect2(1900, 900, 200, 200))
	day.refresh(D0 + 720, true)
	TestFixtures.check(res, "back to noon stops", not anim.is_running(), "")
	MapTestFixtures.drop(day)
	MapTestFixtures.drop(layer)
	MapTestFixtures.drop(anim)
	MapUniforms.set_night(0.0)


static func _anim_tokens(res: Dictionary, host: Node) -> void:
	var anim: MapAnimClock = MapTestFixtures.node(host, MapAnimClock.new()) as MapAnimClock
	TestFixtures.check(res, "fresh clock idle", not anim.is_running() and not anim.is_processing(), "")
	anim.acquire(&"a")
	TestFixtures.check(res, "acquire runs", anim.is_running() and anim.is_processing(), "")
	anim.acquire(&"b")
	anim.release(&"a")
	TestFixtures.check(res, "second token keeps running", anim.is_running() and anim.is_processing(), "")
	anim.release(&"b")
	TestFixtures.check(res, "last release stops", not anim.is_running() and not anim.is_processing(), "")
	anim.release(&"zz")
	TestFixtures.check(res, "unknown release is harmless", not anim.is_running() and not anim.is_processing(), "")
	MapTestFixtures.drop(anim)


static func _anim_frame_step(res: Dictionary, host: Node) -> void:
	var anim: MapAnimClock = MapTestFixtures.node(host, MapAnimClock.new()) as MapAnimClock
	TestFixtures.check(res, "starts at frame 0", anim.frame() == 0, "frame %d" % anim.frame())
	anim.acquire(&"a")
	var dt: float = 1.0 / float(MapConst.FIRE_FPS) + 0.001
	anim._process(dt)
	TestFixtures.check(res, "one step is frame 1", anim.frame() == 1, "frame %d" % anim.frame())
	anim._process(dt)
	anim._process(dt)
	TestFixtures.check(res, "three steps is frame 3", anim.frame() == 3, "frame %d" % anim.frame())
	anim._process(dt)
	TestFixtures.check(res, "fourth step wraps to 0", anim.frame() == 0, "frame %d" % anim.frame())
	anim.release(&"a")
	MapTestFixtures.drop(anim)
	MapUniforms.set_anim_frame(0)


static func _night_ease(res: Dictionary, host: Node) -> void:
	var day: MapDayNight = MapTestFixtures.node(host, MapDayNight.new()) as MapDayNight
	day.refresh(D0 + 720, true)
	day.refresh(D0 + 1440, false)
	TestFixtures.check(res, "ease starts processing", day.is_processing() and day.target() == 1.0,
		"processing %s target %.4f" % [day.is_processing(), day.target()])
	var prev: float = day.last_written()
	var monotonic: bool = true
	var between: bool = false
	var steps: int = 0
	while day.is_processing() and steps < 400:
		day._process(0.05)
		steps += 1
		var w: float = day.last_written()
		monotonic = monotonic and w >= prev
		between = between or (w > 0.0 and w < 1.0)
		prev = w
	TestFixtures.check(res, "written never decreases", monotonic, "")
	TestFixtures.check(res, "passes through an intermediate value", between, "")
	var done: bool = day.last_written() == 1.0 and day.shown() == 1.0 and not day.is_processing()
	TestFixtures.check(res, "ends at 1 and stops", done,
		"written %.4f shown %.4f steps %d" % [day.last_written(), day.shown(), steps])
	MapTestFixtures.drop(day)
	MapUniforms.set_night(0.0)


static func _daylight_curve(res: Dictionary, host: Node) -> void:
	var white: bool = MapDayNight.daylight_at(720).is_equal_approx(Vector3.ONE)
	TestFixtures.check(res, "noon daylight is white", white, str(MapDayNight.daylight_at(720)))
	var dawn: Vector3 = MapDayNight.daylight_at(390)
	TestFixtures.check(res, "dawn is golden", dawn.x > dawn.y and dawn.y > dawn.z, str(dawn))
	var dusk_purple: Vector3 = MapDayNight.daylight_at(1230)
	TestFixtures.check(res, "late dusk is purple", dusk_purple.z > dusk_purple.y and dusk_purple.x > dusk_purple.y,
		str(dusk_purple))
	var night: Vector3 = MapDayNight.daylight_at(0)
	TestFixtures.check(res, "night is blue", night.z > night.x, str(night))
	TestFixtures.check(res, "daylight day wraps", MapDayNight.daylight_at(1440).is_equal_approx(MapDayNight.daylight_at(0)), "")
	var in_range: bool = true
	var smooth: bool = true
	var prev: Vector3 = MapDayNight.daylight_at(0)
	for m: int in range(1, 1440):
		var c: Vector3 = MapDayNight.daylight_at(m)
		in_range = in_range and minf(c.x, minf(c.y, c.z)) >= 0.0 and maxf(c.x, maxf(c.y, c.z)) <= 1.0
		smooth = smooth and c.distance_to(prev) < 0.05
		prev = c
	TestFixtures.check(res, "daylight_at every minute in 0..1", in_range, "")
	TestFixtures.check(res, "no jump between minutes", smooth, "")
	var day: MapDayNight = MapTestFixtures.node(host, MapDayNight.new()) as MapDayNight
	day.refresh(D0 + 720, true)
	day.refresh(D0 + 390, true)
	TestFixtures.check(res, "snap writes the target", day.day_last_written().is_equal_approx(MapDayNight.daylight_at(390)),
		str(day.day_last_written()))
	TestFixtures.check(res, "uniform holds the written value", MapUniforms.last(&"map_daylight") == day.day_last_written(),
		"")
	day.refresh(D0 + 1230, false)
	var steps: int = 0
	while day.is_processing() and steps < 400:
		day._process(0.05)
		steps += 1
	TestFixtures.check(res, "ease ends exact and stops",
		day.day_last_written().is_equal_approx(MapDayNight.daylight_at(1230)) and not day.is_processing(),
		"written %s steps %d" % [day.day_last_written(), steps])
	MapTestFixtures.drop(day)
	MapUniforms.set_night(0.0)
	MapUniforms.set_daylight(Vector3.ONE)


#A 120 minute clock tick across the dusk ramp walks the night value over TICK_S at 60 frames per second.
static func _tick_walk(res: Dictionary, host: Node) -> void:
	var day: MapDayNight = MapTestFixtures.node(host, MapDayNight.new()) as MapDayNight
	day.refresh(D0 + 1140, true)
	day.refresh(D0 + 1260)
	var prev: float = day.shown()
	var monotonic: bool = true
	var worst: float = 0.0
	var frames: int = 0
	while day.is_processing() and frames < 120:
		day._process(1.0 / 60.0)
		frames += 1
		monotonic = monotonic and day.shown() >= prev
		worst = maxf(worst, day.shown() - prev)
		prev = day.shown()
	var limit: float = 1.5 * 120.0 / 60.0 / float(MapConst.NIGHT_RAMP_MIN) + 1e-4
	TestFixtures.check(res, "a long tick walks the night up each frame", monotonic and worst <= limit,
		"worst %.4f limit %.4f frames %d" % [worst, limit, frames])
	TestFixtures.check(res, "the walk ends on the tick minute and stops",
		day.last_written() == 1.0 and not day.is_processing() and is_equal_approx(day.shown_minute(), float(D0 + 1260)),
		"written %.4f minute %.2f" % [day.last_written(), day.shown_minute()])
	day.refresh(D0 + 1260 + 600)
	TestFixtures.check(res, "a jump past INTERP_MAX_MIN eases instead of walking", day._easing or not day.is_processing(), "")
	MapTestFixtures.drop(day)
	MapUniforms.set_night(0.0)
