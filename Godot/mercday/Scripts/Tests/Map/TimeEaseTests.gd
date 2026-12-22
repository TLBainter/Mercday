class_name TimeEaseTests extends RefCounted
#TimeEase convergence, overshoot, wrap, teleport snap, step size and frame rate invariance, value types, and the per
#frame step of a weather mass at the slowest and fastest clock speeds.
#Run: godot --headless --path . -- --time-ease-tests

const FRAME_STEP_PX: float = 6.0
const RUN_S: float = 3.4


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_converge(res)
	_case_no_overshoot(res)
	_case_same_target(res)
	_case_wrap(res)
	_case_snap(res)
	_case_window(res)
	_case_speed_reset(res)
	_case_step_invariance(res)
	_case_frame_invariance(res)
	_case_types(res)
	await _case_mass_steps(res, host)
	return TestFixtures.summarize(res, "TIME EASE")


static func _walk(e: TimeEase, seconds: float, dt: float) -> void:
	var left: float = seconds
	while left > 0.0:
		e.step(minf(dt, left))
		left -= dt


static func _case_converge(res: Dictionary) -> void:
	var e: TimeEase = TimeEase.new(0.0)
	e.set_target(10.0, 1000)
	TestFixtures.check(res, "a new target is not shown at once", is_zero_approx(float(e.value())) and not e.is_settled())
	_walk(e, 1.0, 1.0 / 60.0)
	TestFixtures.check(res, "the value reaches the target and settles", is_equal_approx(float(e.value()), 10.0)
		and e.is_settled(), str(e.value()))


static func _case_no_overshoot(res: Dictionary) -> void:
	var e: TimeEase = TimeEase.new(0.0)
	var ok: bool = true
	var prev: float = 0.0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	e.set_target(10.0, 0)
	for k: int in 200:
		var v: float = float(e.step(rng.randf_range(0.001, 0.2)))
		ok = ok and v >= prev - 0.000001 and v <= 10.0
		prev = v
	TestFixtures.check(res, "uneven frames never overshoot or go back", ok, str(prev))


static func _case_same_target(res: Dictionary) -> void:
	var e: TimeEase = TimeEase.new(0.0)
	e.set_target(10.0, 0)
	e.step(0.5)
	var mid: float = float(e.value())
	e.set_target(10.0, 400)
	e.step(0.25)
	TestFixtures.check(res, "the same target again keeps the walk going", float(e.value()) > mid and float(e.value()) < 10.0,
		str(e.value()))


static func _case_wrap(res: Dictionary) -> void:
	var e: TimeEase = TimeEase.new(350.0)
	e.wrap = 360.0
	e.set_target(10.0, 1000)
	var in_range: bool = true
	var crossed: bool = false
	var far: float = 0.0
	for k: int in 60:
		var v: float = float(e.step(1.0 / 60.0))
		in_range = in_range and v >= 0.0 and v < 360.0
		far = maxf(far, minf(absf(v - 350.0), 360.0 - absf(v - 350.0)))
		crossed = crossed or v < 5.0
	TestFixtures.check(res, "a wrapped angle takes the short way round", in_range and crossed and far <= 20.0001,
		"%s %s" % [far, e.value()])
	TestFixtures.check(res, "a wrapped angle ends on the target", is_equal_approx(float(e.value()), 10.0), str(e.value()))
	e.set_target(10.0 + 360.0, 2000)
	TestFixtures.check(res, "a target one period away is the same target", e.is_settled())


static func _case_snap(res: Dictionary) -> void:
	var e: TimeEase = TimeEase.new(Vector2.ZERO)
	e.snap_dist = 100.0
	e.set_target(Vector2(30.0, 0.0), 0)
	TestFixtures.check(res, "a step under the snap distance eases", not e.is_settled() and e.value() == Vector2.ZERO)
	_walk(e, 1.0, 0.1)
	e.set_target(Vector2(5000.0, 0.0), 1000)
	TestFixtures.check(res, "a jump over the snap distance shows at once", e.value() == Vector2(5000.0, 0.0)
		and e.is_settled(), str(e.value()))
	e.set_target(Vector2(5010.0, 0.0), 2000)
	TestFixtures.check(res, "the walk after a snap works", not e.is_settled())


static func _case_window(res: Dictionary) -> void:
	var e: TimeEase = TimeEase.new(0.0)
	e.set_target(1.0, 0)
	_walk(e, 1.0, 0.05)
	e.set_target(2.0, 5000)
	_walk(e, 1.9, 0.05)
	var held: bool = not e.is_settled()
	_walk(e, 0.2, 0.05)
	TestFixtures.check(res, "a long gap walks over max_s", held and e.is_settled())
	e.set_target(3.0, 5100)
	_walk(e, 0.2, 0.05)
	var early: bool = not e.is_settled()
	_walk(e, 0.1, 0.05)
	TestFixtures.check(res, "a short gap walks over min_s", early and e.is_settled())
	e.window_s = 0.5
	e.set_target(4.0, 9000)
	_walk(e, 0.45, 0.05)
	var fixed: bool = not e.is_settled()
	_walk(e, 0.1, 0.05)
	TestFixtures.check(res, "window_s fixes the walk length", fixed and e.is_settled())


static func _case_speed_reset(res: Dictionary) -> void:
	var e: TimeEase = TimeEase.new(0.0)
	e.set_target(1.0, 0)
	_walk(e, 1.0, 0.05)
	e.set_target(2.0, 500)
	e.on_speed_changed()
	e.set_target(3.0, 600)
	_walk(e, 0.9, 0.05)
	var held: bool = not e.is_settled()
	_walk(e, 0.2, 0.05)
	TestFixtures.check(res, "a speed change restarts the gap measure at default_s", held and e.is_settled())


static func _track(step_size: float, dt: float) -> PackedFloat32Array:
	var e: TimeEase = TimeEase.new(0.0)
	var out: PackedFloat32Array = PackedFloat32Array()
	var ms: int = 0
	for tick: int in 6:
		e.set_target(step_size * float(tick + 1), ms)
		var t: float = 0.0
		while t < 1.0 - 0.000001:
			e.step(dt)
			t += dt
		out.append(float(e.value()))
		ms += 1000
	return out


static func _case_step_invariance(res: Dictionary) -> void:
	var a: PackedFloat32Array = _track(1.0, 0.05)
	var b: PackedFloat32Array = _track(120.0, 0.05)
	var ok: bool = true
	for k: int in a.size():
		ok = ok and absf(b[k] - a[k] * 120.0) < 0.001
	TestFixtures.check(res, "the same progress per tick at any step size", ok, "%s %s" % [a, b])


static func _case_frame_invariance(res: Dictionary) -> void:
	var a: PackedFloat32Array = _track(60.0, 1.0 / 30.0)
	var b: PackedFloat32Array = _track(60.0, 1.0 / 144.0)
	var ok: bool = true
	for k: int in a.size():
		ok = ok and absf(b[k] - a[k]) < 0.5
	TestFixtures.check(res, "the same progress at any frame rate", ok, "%s %s" % [a, b])


static func _case_types(res: Dictionary) -> void:
	var c: TimeEase = TimeEase.new(Color(0.0, 0.0, 0.0, 1.0))
	c.set_target(Color(1.0, 0.5, 0.0, 1.0), 0)
	c.step(0.5)
	var mid: Color = c.value()
	_walk(c, 1.0, 0.1)
	TestFixtures.check(res, "a Color eases between its ends", mid.r > 0.0 and mid.r < 1.0
		and c.value() == Color(1.0, 0.5, 0.0, 1.0), str(mid))
	var v: TimeEase = TimeEase.new(Vector4.ZERO)
	v.set_target(Vector4(10.0, 20.0, 30.0, 40.0), 0)
	_walk(v, 1.0, 0.1)
	TestFixtures.check(res, "a Vector4 reaches its target", v.value() == Vector4(10.0, 20.0, 30.0, 40.0), str(v.value()))


static func _case_mass_steps(res: Dictionary, host: Node) -> void:
	var saved: int = GameSettings.map_weather
	GameSettings.set_map_weather(GameSettings.MapQuality.AVERAGE, false)
	var sim: MapWeatherSim = MapWeather.sim()
	if sim == null:
		TestFixtures.check(res, "weather simulation available for the mass step cases", false, "no baked climate")
		GameSettings.set_map_weather(saved, false)
		return
	var vp: SubViewport = MapCameraTests._rig(host)
	var cam: MapCamera = vp.get_node("Camera") as MapCamera
	var holder: Control = Control.new()
	host.add_child(holder)
	var weather: MapWeather = MapWeather.new()
	weather._view = holder
	weather._camera = cam
	weather._gate = vp.get_node("Gate") as MapRenderGate
	weather.masses = MapWeatherMasses.new()
	vp.add_child(weather.masses)
	host.add_child(weather)
	await host.get_tree().process_frame
	var t: Vector2 = cam.target()
	var keep: Array[Dictionary] = sim.systems.duplicate()
	for minutes: int in [1, 120]:
		sim.systems.clear()
		var sys: Dictionary = sim.add_system(&"thunderstorm", t, 400.0, 1.0, 100000)
		sys["dx"] = 30.0
		sys["vx"] = 30.0
		weather.snap()
		var worst: float = 0.0
		var jump: float = 0.0
		var minute: int = sim.minute()
		var last_ms: int = Time.get_ticks_msec()
		var begin: int = last_ms
		var prev: Vector2 = _pos_of(weather, int(sys["id"]))
		while Time.get_ticks_msec() - begin < int(RUN_S * 1000.0):
			await host.get_tree().process_frame
			var now_ms: int = Time.get_ticks_msec()
			if now_ms - last_ms >= 1000:
				last_ms = now_ms
				var before: Vector2 = sim.centre_at(sys, minute)
				minute += minutes
				weather._on_ticked(minute - minutes, minute)
				jump = maxf(jump, sim.centre_at(sys, minute).distance_to(before))
			var at: Vector2 = _pos_of(weather, int(sys["id"]))
			worst = maxf(worst, at.distance_to(prev))
			prev = at
		TestFixtures.check(res, "a mass moves under %s px a frame at %d min a tick" % [FRAME_STEP_PX, minutes],
			worst < FRAME_STEP_PX, "worst %s tick jump %s" % [worst, jump])
		if minutes > 1:
			TestFixtures.check(res, "the tick itself moves it farther than the frame limit", jump > FRAME_STEP_PX,
				str(jump))
	var walker: TimeEase = null if weather._mass_ease.is_empty() else weather._mass_ease.values()[0]
	if walker != null:
		walker._measured = true
		weather._on_speed_changed(1)
		TestFixtures.check(res, "a speed change forgets the measured gap", not walker._measured)
	sim.systems = keep
	GameSettings.set_map_weather(saved, false)
	MapTestFixtures.drop(weather)
	MapTestFixtures.drop(holder)
	MapTestFixtures.drop(vp)


static func _pos_of(weather: MapWeather, id: int) -> Vector2:
	for e: Dictionary in weather._entries:
		if int(e["id"]) == id:
			return e["pos"]
	return Vector2.INF
