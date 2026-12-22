class_name MapWaterClockCases extends RefCounted
#MapWaterClock wrap, continuity under a MapWind heading turn, period, small steps near the period, the tide cycle, the
#LOW water loop on MapAnimClock and the water clock shader needles; run inside MapWaterCases.

const SHADER: String = "res://Scripts/Map/Shaders/map_water.gdshader"
const INC: String = "res://Scripts/Map/Shaders/map_common.gdshaderinc"
const GLOBALS: Dictionary = {&"map_water_phase": "float", &"map_water_drift": "vec2", &"map_water_frame": "int",
	&"map_water_tide": "float"}
#Shader swell fades as full constant to off constant; each must rise from full to off.
const SWELL_FADES: Dictionary = {
	"WATER_SWELL_FP_FULL": "WATER_SWELL_FP_OFF",
	"WATER_SWELL_SHORE_IN": "WATER_SWELL_SHORE_OUT",
	"WATER_SWELL_STEP_FULL": "WATER_SWELL_STEP_OFF",
}
#Every map_water_frame read in the shader, each periodic in WATER_LOW_FRAMES.
const LOW_FRAME_READS: Array[String] = [
	"float(map_water_frame) / float(WATER_LOW_FRAMES) * WAVE_LEN",
	"TAU * float(map_water_frame) / float(WATER_LOW_FRAMES)",
]
#Shader reads that move without map_water_frame, and the functions that reach them.
const TIME_READS: Array[String] = ["map_water_drift", "map_water_phase", "map_water_tide", "map_wind_dir", "map_wind",
	"map_anim_frame", "TIME", "drift_noise\\(", "water_q\\("]
#Every allowed form holding a TIME_READS match: [form, gate open, gate close]. An empty gate marks a LOW ternary or a
#definition; otherwise the form sits between the last gate open before it and the first gate close after that.
const NON_LOW: String = "if (lit > 0.0 && !low) {"
const NON_LOW_END: String = "} else if (lit > 0.0) {"
#The sea storm block, which LOW skips (sea is 0 there).
const SEA_STORM: String = "if (sea > 0.0) {"
const SEA_STORM_END: String = "col = mix(col * (1.0 + WATER_CAP_LIGHT * level)"
const TIME_FORMS: Array = [
	["low ? vec2(0.0) : map_water_drift", "", ""],
	["low ? float(map_water_frame) / float(WATER_LOW_FRAMES) * WAVE_LEN : map_water_phase", "", ""],
	["low ? phase / WAVE_LEN : map_water_tide", "", ""],
	["vec2 water_q(vec2 img)", "", ""],
	["float drift_noise(vec2 img", "", ""],
	["img * WATER_NOISE_SCALE - map_water_drift * 0.5", "vec2 water_q(vec2 img) {", "}"],
	["water_q(img)", "float drift_noise(vec2 img", "return water_noise(q, octaves);"],
	["drift_noise(v_img, map_water_drift, map_water_tide, 2, warp, q)", "if (map_water_quality >= 4) {",
		"VERTEX.y -= planet_drop"],
	["drift_noise(v_img, drift, tide, octaves, warp, q)", NON_LOW, NON_LOW_END],
	["dot(dn, map_wind_dir)", NON_LOW, NON_LOW_END],
	["water_noise(q + map_wind_dir * WATER_SLOPE_EPS, octaves)", NON_LOW, NON_LOW_END],
	["length(map_wind_dir) > 0.001 ? normalize(map_wind_dir) : vec2(1.0, 0.0)", SEA_STORM, SEA_STORM_END],
]
const TEN_HOURS_S: float = 36000.0
const LONG_STEP_S: float = 10.0
const TURN_FRAMES: int = 100
const FRAME_S: float = 1.0 / 60.0
const FAST_FRAME_S: float = 1.0 / 240.0
const SMALL_FRAMES: int = 600
#1e-4 plus one float32 step at WATER_NOISE_PERIOD, since the Vector2 readout rounds each offset to single precision.
const STEP_SLACK: float = 1e-4 + MapConst.WATER_NOISE_PERIOD / 8388608.0
const PERIOD_WRAPS: float = 3.0
const PERIOD_CHUNKS: int = 200


static func run(res: Dictionary, host: Node) -> void:
	_case_wrap(res, host)
	_case_turn(res, host)
	_case_wind_turn(res, host)
	_case_period(res, host)
	_case_small_steps(res, host)
	_case_tide(res, host)
	_case_low_loop(res, host)
	_case_needles(res)


static func _clock(host: Node) -> MapWaterClock:
	return MapTestFixtures.node(host, MapWaterClock.new()) as MapWaterClock


static func _in_period(v: Vector2) -> bool:
	var p: float = MapConst.WATER_NOISE_PERIOD
	return v.x >= 0.0 and v.x <= p and v.y >= 0.0 and v.y <= p


#Shortest step between two wrapped offsets.
static func _wrapped(d: Vector2) -> Vector2:
	var p: float = MapConst.WATER_NOISE_PERIOD
	return d - (d / p).round() * p


static func _restore_wind(held: Array) -> void:
	if held[0] is float:
		MapUniforms.set_wind(float(held[0]))
	if held[1] is Vector2:
		MapUniforms.set_wind_dir(held[1] as Vector2)


static func _case_wrap(res: Dictionary, host: Node) -> void:
	var clock: MapWaterClock = _clock(host)
	var ok: bool = true
	var t: float = 0.0
	while t < TEN_HOURS_S:
		var dir: Vector2 = Vector2.RIGHT.rotated(t * 0.001)
		clock.step(LONG_STEP_S, dir, 1.0)
		t += LONG_STEP_S
		ok = ok and _in_period(clock.drift)
		ok = ok and clock.phase >= 0.0 and clock.phase <= 2.0 * MapConst.WATER_WAVE_LEN
	var wrote: Variant = MapUniforms.last(&"map_water_drift")
	TestFixtures.check(res, "water clock stays in its period after 10 h at full wind",
		ok and wrote is Vector2 and (wrote as Vector2) == clock.drift,
		"drift %s phase %.3f" % [clock.drift, clock.phase])
	clock.reset()
	TestFixtures.check(res, "water clock reset zeroes the state and the uniforms",
		clock.drift == Vector2.ZERO and clock.phase == 0.0 and MapUniforms.last(&"map_water_drift") == Vector2.ZERO
		and is_equal_approx(float(MapUniforms.last(&"map_water_phase")), 0.0), "")
	MapTestFixtures.drop(clock)


static func _case_turn(res: Dictionary, host: Node) -> void:
	var clock: MapWaterClock = _clock(host)
	clock.drift = Vector2(MapConst.WATER_NOISE_PERIOD - 0.5, MapConst.WATER_NOISE_PERIOD - 0.5)
	var speed: float = MapWaterClock.speed_at(1.0)
	var worst: float = 0.0
	for i: int in TURN_FRAMES:
		var before: Vector2 = clock.drift
		var dir: Vector2 = Vector2.RIGHT.rotated(PI * 0.5 * float(i) / float(TURN_FRAMES - 1))
		clock.step(FRAME_S, dir, 1.0)
		worst = maxf(worst, _wrapped(clock.drift - before).length())
	TestFixtures.check(res, "a 90 deg wind turn over 100 frames moves the drift at most speed * delta a frame",
		worst <= speed * FRAME_S + STEP_SLACK, "worst %.6f limit %.6f" % [worst, speed * FRAME_S + STEP_SLACK])
	MapTestFixtures.drop(clock)


#Game minutes step one a frame while MapWind eases a 90 deg heading turn, so it writes map_wind_dir many times; the
#clock reads that heading and every frame moves the drift at most the live speed times the frame.
static func _case_wind_turn(res: Dictionary, host: Node) -> void:
	var minutes_was: int = CampaignClock.minutes
	var held: Array = [MapUniforms.last(&"map_wind"), MapUniforms.last(&"map_wind_dir")]
	var wind: MapWind = MapTestFixtures.node(host, MapWind.new()) as MapWind
	var clock: MapWaterClock = _clock(host)
	clock.wind = wind
	var start: int = minutes_was
	CampaignClock.minutes = start
	wind.set_goal(wind.heading() * 0.8)
	wind.set_goal(wind.heading().rotated(PI * 0.5) * 0.8)
	wind.advance(0.0)
	var dir_writes: int = 0
	var worst: float = -1.0
	var heading_off: float = 0.0
	for i: int in TURN_FRAMES:
		CampaignClock.minutes = start + i + 1
		var dir_was: Variant = MapUniforms.last(&"map_wind_dir")
		wind.advance(FRAME_S)
		if MapUniforms.last(&"map_wind_dir") != dir_was:
			dir_writes += 1
		var before: Vector2 = clock.drift
		clock.advance(FRAME_S)
		var moved: Vector2 = _wrapped(clock.drift - before)
		worst = maxf(worst, moved.length() - MapWaterClock.speed_at(wind.wind()) * FRAME_S)
		heading_off = maxf(heading_off, absf(moved.angle_to(wind.direction())))
	TestFixtures.check(res, "a MapWind heading turn writes map_wind_dir and each frame moves the drift at most speed * delta",
		dir_writes >= 10 and worst <= STEP_SLACK and heading_off < 0.01,
		"%d heading writes over %d frames from minute %d, worst excess %.6f slack %.6f, heading off %.5f rad"
		% [dir_writes, TURN_FRAMES, start, worst, STEP_SLACK, heading_off])
	CampaignClock.minutes = minutes_was
	MapTestFixtures.drop(clock)
	MapTestFixtures.drop(wind)
	_restore_wind(held)
	MapUniforms.set_water_drift(Vector2.ZERO)


#A whole drift period on the axis heading returns the drift; under a live non-axis MapWind heading every wrapped
#value matches its unwrapped sum modulo its period after several wraps.
static func _case_period(res: Dictionary, host: Node) -> void:
	var clock: MapWaterClock = _clock(host)
	clock.drift = Vector2(17.25, 301.5)
	var start: Vector2 = clock.drift
	clock.advance(MapConst.WATER_NOISE_PERIOD / MapWaterClock.speed_at(0.0))
	var gap: float = _wrapped(clock.drift - start).length()
	TestFixtures.check(res, "advance(period / speed) brings the drift back to the same wrapped offset", gap < 0.01,
		"gap %.5f drift %s" % [gap, clock.drift])
	var minutes_was: int = CampaignClock.minutes
	var held: Array = [MapUniforms.last(&"map_wind"), MapUniforms.last(&"map_wind_dir")]
	var wind: MapWind = MapTestFixtures.node(host, MapWind.new()) as MapWind
	wind.set_goal(Vector2.from_angle(deg_to_rad(40.0)) * 0.6)
	clock.wind = wind
	var dir: Vector2 = wind.direction()
	var w: float = wind.wind()
	clock.drift = Vector2(17.25, 301.5)
	clock.phase = 1.0
	var total: float = PERIOD_WRAPS * MapConst.WATER_NOISE_PERIOD / MapWaterClock.speed_at(w)
	for i: int in PERIOD_CHUNKS:
		clock.advance(total / float(PERIOD_CHUNKS))
	var move: float = MapWaterClock.speed_at(w) * total
	var p: float = MapConst.WATER_NOISE_PERIOD
	var want: Vector2 = Vector2(fposmod(17.25 + dir.x * move, p), fposmod(301.5 + dir.y * move, p))
	var worst: float = _wrapped(clock.drift - want).length()
	var band: float = 2.0 * MapConst.WATER_WAVE_LEN
	var phase_want: float = fposmod(1.0 + MapConst.WATER_WAVE_SPEED * total, band)
	var phase_gap: float = absf(clock.phase - phase_want)
	phase_gap = minf(phase_gap, band - phase_gap)
	TestFixtures.check(res, "after several wraps on a live non-axis heading every offset matches its unwrapped sum",
		absf(dir.x) > 0.1 and absf(dir.y) > 0.1 and worst < 0.001 and phase_gap < 0.001,
		"heading %s over %.1f s, worst offset gap %.6f, phase gap %.6f" % [dir, total, worst, phase_gap])
	var shader_period: bool = MapConst.WATER_NOISE_PERIOD / MapConst.WATER_HASH_PERIOD == 8.0
	TestFixtures.check(res, "the clock wrap is a multiple of the lattice period at the 1/8 coast offset", shader_period,
		"%.1f / %.1f" % [MapConst.WATER_NOISE_PERIOD, MapConst.WATER_HASH_PERIOD])
	CampaignClock.minutes = minutes_was
	MapTestFixtures.drop(clock)
	MapTestFixtures.drop(wind)
	_restore_wind(held)
	MapUniforms.set_water_drift(Vector2.ZERO)


#Near the top of the period one float32 step is 2.4e-4 cells; per frame moves smaller than that still add up in full.
static func _case_small_steps(res: Dictionary, host: Node) -> void:
	var clock: MapWaterClock = _clock(host)
	var dir: Vector2 = Vector2(0.03, 1.0).normalized()
	clock.drift = Vector2(3000.0, 3000.0)
	for i: int in SMALL_FRAMES:
		clock.step(FAST_FRAME_S, dir, 0.0)
	var want: Vector2 = dir * MapWaterClock.speed_at(0.0) * FAST_FRAME_S * float(SMALL_FRAMES)
	var got: Vector2 = clock.drift - Vector2(3000.0, 3000.0)
	TestFixtures.check(res, "drift steps under one float32 step near the period still add up at 240 fps",
		(got - want).length() < 0.002 and got.x > want.x * 0.5,
		"moved %s want %s" % [got, want])
	MapTestFixtures.drop(clock)
	MapUniforms.set_water_drift(Vector2.ZERO)


#A quarter tide period reads 0.25; frame steps over several periods stay in 0..1, wrap once a period and add up.
static func _case_tide(res: Dictionary, host: Node) -> void:
	var clock: MapWaterClock = _clock(host)
	clock.step(MapConst.WATER_TIDE_S * 0.25, Vector2.RIGHT, 0.0)
	TestFixtures.check(res, "a quarter tide period moves the tide to 0.25 and writes map_water_tide",
		is_equal_approx(clock.tide, 0.25) and is_equal_approx(float(MapUniforms.last(&"map_water_tide")), clock.tide),
		"tide %.5f" % clock.tide)
	var frames: int = roundi(PERIOD_WRAPS * MapConst.WATER_TIDE_S / FRAME_S)
	var in_range: bool = true
	var wraps: int = 0
	var worst: float = 0.0
	for i: int in frames:
		var before: float = clock.tide
		clock.step(FRAME_S, Vector2.RIGHT, 0.0)
		in_range = in_range and clock.tide >= 0.0 and clock.tide < 1.0
		if clock.tide < before:
			wraps += 1
		worst = maxf(worst, absf(fposmod(clock.tide - before, 1.0) - FRAME_S / MapConst.WATER_TIDE_S))
	var gap: float = absf(clock.tide - 0.25)
	TestFixtures.check(res, "the tide wraps once a period and moves dt / WATER_TIDE_S a frame",
		in_range and wraps == int(PERIOD_WRAPS) and worst < 1e-6 and gap < 1e-4,
		"%d wraps over %d frames, worst step error %.8f, end %.5f" % [wraps, frames, worst, clock.tide])
	clock.reset()
	TestFixtures.check(res, "water clock reset zeroes the tide and its uniform",
		clock.tide == 0.0 and float(MapUniforms.last(&"map_water_tide")) == 0.0, "")
	MapTestFixtures.drop(clock)
	MapUniforms.set_water_drift(Vector2.ZERO)


static func _case_low_loop(res: Dictionary, host: Node) -> void:
	var anim: MapAnimClock = MapTestFixtures.node(host, MapAnimClock.new()) as MapAnimClock
	var dt: float = 1.0 / float(MapConst.FIRE_FPS) + 0.0001
	var first: int = anim.water_frame()
	var water: Array = []
	var fire: Array = []
	var wrote: Array = []
	for i: int in MapConst.WATER_LOW_FRAMES:
		anim.step(dt)
		water.append(anim.water_frame())
		fire.append(anim.frame())
		wrote.append(MapUniforms.last(&"map_water_frame"))
	var want_water: Array = range(1, MapConst.WATER_LOW_FRAMES) + [0]
	var want_fire: Array = want_water.map(func(f: int) -> int: return f % MapConst.FIRE_FRAMES)
	var whole: bool = is_equal_approx(fmod(MapConst.WATER_LOW_LOOP_S * MapConst.FIRE_FPS, MapConst.FIRE_FRAMES), 0.0)
	MapTestFixtures.rows(res, [
		["LOW water frame runs 1..23 then 0", water, want_water],
		["fire frame keeps its 4 frame cycle", fire, want_fire],
		["each water frame change is written", wrote, want_water],
		["LOW loop holds a whole number of fire cycles and 24 frames", [whole,
			roundi(MapConst.WATER_LOW_LOOP_S * MapConst.FIRE_FPS)], [true, MapConst.WATER_LOW_FRAMES]],
		["LOW water frame 24 is frame 0", [first, water[MapConst.WATER_LOW_FRAMES - 1]], [0, 0]],
	])
	var code: String = _code_of(FileAccess.get_file_as_string(SHADER))
	var reads: int = 0
	for r: String in LOW_FRAME_READS:
		reads += code.count(r)
	TestFixtures.check(res, "MINIMAL shader reads map_water_frame only in forms periodic in WATER_LOW_FRAMES",
		code.count("map_water_frame") == reads and reads == LOW_FRAME_READS.size(),
		"%d reads, %d periodic" % [code.count("map_water_frame"), reads])
	var leaks: Array[String] = _low_time_leaks(code)
	TestFixtures.check(res, "MINIMAL shader paths read no drift, phase, wind or time, so frame 24 draws as frame 0",
		leaks.is_empty(), str(leaks))
	MapTestFixtures.drop(anim)
	MapUniforms.set_anim_frame(0)
	MapUniforms.set_water_frame(0)


static func _case_needles(res: Dictionary) -> void:
	var src: String = FileAccess.get_file_as_string(SHADER)
	var inc: String = FileAccess.get_file_as_string(INC)
	var project: String = FileAccess.get_file_as_string("res://project.godot").replace("\r", "")
	var missing: Array[String] = []
	for g: StringName in GLOBALS:
		var type: String = GLOBALS[g]
		if not MapUniforms.NAMES.has(g):
			missing.append("NAMES " + g)
		if not project.contains("\n%s={\n\"type\": \"%s\"" % [g, type]):
			missing.append("project " + g)
		if not inc.contains("global uniform %s %s;" % [type, g]):
			missing.append("inc " + g)
	TestFixtures.check(res, "water clock globals in NAMES, project.godot and map_common", missing.is_empty(), str(missing))
	TestFixtures.check(res, "map_water.gdshader never reads TIME", not src.is_empty() and not src.contains("TIME"), "")
	var twins: Array[String] = [
		"const float WATER_HASH_PERIOD = %.1f;" % MapConst.WATER_HASH_PERIOD,
		"const int WATER_LOW_FRAMES = %d;" % MapConst.WATER_LOW_FRAMES,
		"const float WAVE_LEN = %.1f;" % MapConst.WATER_WAVE_LEN,
		"const float WATER_LIFT = %.1f;" % MapConst.WATER_LIFT,
		"const float WATER_HEIGHT = %.1f;" % MapConst.WATER_HEIGHT,
		"mod(floor(p), WATER_HASH_PERIOD)",
		"instance uniform float water_fine",
		"instance uniform vec2 water_focus",
	]
	var off: Array[String] = []
	for t: String in twins:
		if not src.contains(t):
			off.append(t)
	TestFixtures.check(res, "shader twins match MapConst and the lattice wraps", off.is_empty(), str(off))
	TestFixtures.check(res, "map_water.gdshader and its include hold no water_lattice and no map_particles",
		not src.is_empty() and not inc.is_empty() and not (src + inc).contains("water_lattice")
		and not (src + inc).contains("map_particles"), "")
	var order: Array[String] = []
	for full: String in SWELL_FADES:
		var off_name: String = SWELL_FADES[full]
		var lo: float = shader_const(src, full)
		var hi: float = shader_const(src, off_name)
		if is_nan(lo) or is_nan(hi) or lo >= hi:
			order.append("%s %s %s %s" % [full, lo, off_name, hi])
	TestFixtures.check(res, "swell fade constants rise from full to off", order.is_empty(), str(order))
	var top: float = MapWorldBind.water_position().y + MapConst.WATER_LIFT + MapConst.WATER_HEIGHT
	var floor_y: float = MapSpace.height_to_y(MapSpace.level_height(MapConst.LEVEL_RIVER_FLOOR))
	TestFixtures.check(res, "ULTRA swell stays under the river floor and shore tops", top < floor_y,
		"swell top %.3f river floor %.3f margin %.3f" % [top, floor_y, floor_y - top])


#Value of a "const float NAME = V;" or "const int NAME = V;" line in src; NAN when it is missing.
static func shader_const(src: String, name: String) -> float:
	var re: RegEx = RegEx.create_from_string("const (?:float|int) %s = ([-0-9.eE]+);" % name)
	var m: RegExMatch = re.search(src)
	return float(m.get_string(1)) if m != null else NAN


#src without its // comments.
static func _code_of(src: String) -> String:
	var kept: PackedStringArray = PackedStringArray()
	for line: String in src.split("\n"):
		var cut: int = line.find("//")
		kept.append(line if cut < 0 else line.substr(0, cut))
	return "\n".join(kept)


#Each TIME_READS pattern whose match count in code differs from its count inside the gated TIME_FORMS.
static func _low_time_leaks(code: String) -> Array[String]:
	var allowed: Dictionary = {}
	for f: Array in TIME_FORMS:
		var form: String = f[0]
		var open: String = f[1]
		var close: String = f[2]
		var at: int = code.find(form)
		while at >= 0:
			var gate: int = code.rfind(open, at) if not open.is_empty() else 0
			var gated: bool = open.is_empty() or (gate >= 0 and code.find(close, gate + open.length()) >= at + form.length())
			if gated:
				for p: String in TIME_READS:
					allowed[p] = int(allowed.get(p, 0)) + _matches(form, p)
			at = code.find(form, at + form.length())
	var leaks: Array[String] = []
	for p: String in TIME_READS:
		var total: int = _matches(code, p)
		if total != int(allowed.get(p, 0)):
			leaks.append("%s %d reads, %d gated" % [p, total, int(allowed.get(p, 0))])
	return leaks


static func _matches(text: String, pattern: String) -> int:
	return RegEx.create_from_string("\\b" + pattern + ("" if pattern.ends_with("(") else "\\b")).search_all(text).size()
