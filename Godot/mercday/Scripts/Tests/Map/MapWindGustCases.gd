class_name MapWindGustCases extends RefCounted
#MapWind smoothing and gusts: calm clear air keeps the gust and heading jitter small, each frame turns the heading no
#more than the ease allows at a slow and a fast clock, and one wind step stays within STEP_MS_MAX.
#Run from --map-weather-view-tests.

const FRAME_S: float = 1.0 / 60.0
const CALM_SECONDS: int = 60
const TURN_FRAMES: int = 600
const COST_STEPS: int = 4000
const STEP_MS_MAX: float = 0.05


static func run(res: Dictionary, host: Node) -> void:
	var minutes_was: int = CampaignClock.minutes
	var held: Array = [MapUniforms.last(&"map_wind"), MapUniforms.last(&"map_wind_dir")]
	var wind: MapWind = MapTestFixtures.node(host, MapWind.new()) as MapWind
	_case_calm(res, wind)
	_case_ease(res, wind, 1)
	_case_ease(res, wind, 120)
	_case_cost(res, wind)
	CampaignClock.minutes = minutes_was
	MapTestFixtures.drop(wind)
	if held[0] is float:
		MapUniforms.set_wind(held[0])
	if held[1] is Vector2:
		MapUniforms.set_wind_dir(held[1])


static func _case_calm(res: Dictionary, wind: MapWind) -> void:
	wind.set_goal(Vector2.ZERO)
	wind.set_goal(Vector2.from_angle(0.3) * 0.35, 0.0)
	var lo: float = INF
	var hi: float = -INF
	var jitter: float = 0.0
	for i: int in roundi(CALM_SECONDS / MapVehicleConst.WIND_DT):
		wind.advance(MapVehicleConst.WIND_DT)
		lo = minf(lo, wind.wind())
		hi = maxf(hi, wind.wind())
		jitter = maxf(jitter, absf(rad_to_deg(wind.heading().angle_to(wind.direction()))))
	var amp: float = (hi - lo) * 0.5 / wind.strength()
	TestFixtures.check(res, "calm clear gusts stay under 2% and the heading jitter under 1 deg", amp < 0.02 and amp > 0.0
		and jitter < 1.0 and jitter > 0.0, "gust %.4f jitter %.3f deg k %.2f" % [amp, jitter,
		MapWind.gust_k(0.0, wind.strength())])


#A 120 deg goal turn with the clock moving minutes_per_frame each frame: no frame turns the heading more than
#ease_k of what is left.
static func _case_ease(res: Dictionary, wind: MapWind, minutes_per_frame: int) -> void:
	wind.set_goal(Vector2.ZERO)
	wind.set_goal(Vector2.RIGHT * 0.7, 0.5)
	var goal: Vector2 = Vector2.from_angle(deg_to_rad(120.0))
	wind.set_goal(goal * 0.7, 0.5)
	var worst: float = 0.0
	var start: int = CampaignClock.minutes
	for i: int in TURN_FRAMES:
		CampaignClock.minutes = start + (i + 1) * minutes_per_frame
		var left: float = absf(wind.heading().angle_to(goal))
		var was: Vector2 = wind.heading()
		wind.advance(FRAME_S)
		var allow: float = left * MapWind.ease_k(FRAME_S, minutes_per_frame) + 0.0005
		worst = maxf(worst, absf(was.angle_to(wind.heading())) - allow)
	var floor_k: float = 1.0 - exp(-FRAME_S / MapWind.EASE_REAL_S)
	var binds: bool = minutes_per_frame < 60 or is_equal_approx(MapWind.ease_k(FRAME_S, minutes_per_frame), floor_k)
	TestFixtures.check(res, "heading change per frame bounded by the ease at %d game min a frame" % minutes_per_frame,
		worst <= 0.0 and binds, "worst excess %.6f rad, k %.5f" % [worst, MapWind.ease_k(FRAME_S, minutes_per_frame)])


static func _case_cost(res: Dictionary, wind: MapWind) -> void:
	wind.set_goal(Vector2.from_angle(1.0) * 0.8, 0.6)
	var t0: int = Time.get_ticks_usec()
	for i: int in COST_STEPS:
		wind.advance(FRAME_S)
	var ms: float = (Time.get_ticks_usec() - t0) / 1000.0 / COST_STEPS
	TestFixtures.check(res, "MapWind step cost within the weather view budget", ms < STEP_MS_MAX,
		"%.5f ms a step, limit %.3f" % [ms, STEP_MS_MAX])
	wind.set_goal(Vector2.ZERO)
