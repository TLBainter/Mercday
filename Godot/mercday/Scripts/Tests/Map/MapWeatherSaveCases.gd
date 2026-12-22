class_name MapWeatherSaveCases extends RefCounted
#The campaign save path on the baked map: GameState.weather_state stored and read back with restore_weather resumes
#the same storms and patches step for step, a JSON text save loads the same storms, a load places no opening storms,
#an empty or old dict loads and steps, and only the new game seed request places the opening storms.

const RESUME_STEPS: int = 200
const MID_STORM_STEPS: int = 48
const TEXT_PX: float = 0.01


static func run(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "region_id.res"):
		return
	var kept: MapWeatherSim = MapWeather._sim
	var kept_seed: bool = MapWeather._seed_wanted
	MapWeather._sim = null
	_case_resume(res)
	_case_empty(res)
	MapWeather._sim = kept
	MapWeather._seed_wanted = kept_seed
	MapWeather._saved = {}
	MapWeather._loading = false


#d as store_var writes and get_var reads it back: every float bit kept.
static func _stored(d: Dictionary) -> Dictionary:
	return bytes_to_var(var_to_bytes(d)) as Dictionary


#d through JSON text, where floats come back within a few ulps and every number as a float.
static func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d, "", true, true)) as Dictionary


#Path of the first value that differs between a and b under at, empty when they match.
static func _diff(a: Variant, b: Variant, at: String) -> String:
	if a is Dictionary and b is Dictionary:
		for key: Variant in a:
			var d: String = _diff(a[key], (b as Dictionary).get(key), "%s %s" % [at, key]) if b.has(key) \
				else "%s %s missing" % [at, key]
			if not d.is_empty():
				return d
		return "" if a.size() == b.size() else "%s size %d vs %d" % [at, a.size(), b.size()]
	if a is Array and b is Array:
		for k: int in mini(a.size(), b.size()):
			var d: String = _diff(a[k], b[k], "%s [%d]" % [at, k])
			if not d.is_empty():
				return d
		return "" if a.size() == b.size() else "%s size %d vs %d" % [at, a.size(), b.size()]
	return "" if a == b else "%s %s vs %s" % [at, a, b]


static func _case_resume(res: Dictionary) -> void:
	MapWeather.request_seed()
	var a: MapWeatherSim = MapWeather.sim()
	if a == null:
		TestFixtures.check(res, "save: the baked sim builds", false)
		return
	var seeded: int = int(a.tally["seed"])
	TestFixtures.check(res, "save: a new campaign seeds 3 to 5 opening storms", seeded >= 3 and seeded <= 5,
		str(a.tally))
	a.advance_to(a.minute() + MID_STORM_STEPS * MapWeatherSim.STEP_MINUTES)
	var saved: Dictionary = _stored(GameState.weather_state())
	var text: Dictionary = _json(saved)
	MapWeather._sim = null
	GameState.restore_weather(saved)
	var held: bool = MapWeather.state() == saved
	var b: MapWeatherSim = MapWeather.sim()
	TestFixtures.check(res, "save: a load resumes the saved storms and places no opening storms", held
		and b != a and int(b.tally.get("seed", 0)) == 0 and b.step == a.step and b.systems.size() == a.systems.size()
		and a.systems.size() > 0 and b.atmo.patches.size() == a.atmo.patches.size(),
		"%d of %d storms, %d of %d patches" % [b.systems.size(), a.systems.size(), b.atmo.patches.size(),
		a.atmo.patches.size()])
	var from_text: MapWeatherSim = MapWeatherSim.create(a.climate)
	from_text.from_dict(text)
	var drift: float = 0.0 if from_text.systems.size() == a.systems.size() else INF
	for k: int in mini(from_text.systems.size(), a.systems.size()):
		var s: Dictionary = a.systems[k]
		var t: Dictionary = from_text.systems[k]
		drift = maxf(drift, Vector2(float(s["x"]) - float(t["x"]), float(s["y"]) - float(t["y"])).length())
		drift = maxf(drift, INF if s["kind"] != t["kind"] or int(s["phase"]) != int(t["phase"]) else 0.0)
	TestFixtures.check(res, "save: a JSON text save loads every storm and phase within %.2f px" % TEXT_PX, drift < TEXT_PX
		and from_text.atmo.patches.size() == a.atmo.patches.size(), "drift %.4f px" % drift)
	var split: String = ""
	for k: int in RESUME_STEPS:
		a.step_once()
		b.step_once()
		if split.is_empty():
			split = _diff(a.to_dict(), b.to_dict(), "hour %d" % (k + 1))
	TestFixtures.check(res, "save: a loaded sim steps identically for %d hours" % RESUME_STEPS, split.is_empty()
		and a.systems.size() > 0, split)
	var old: Dictionary = {"seed": a.world_seed, "step": a.step, "next_id": 2, "systems": [{"id": 1,
		"kind": "light_rain", "x": 900.0, "y": 900.0, "r": 120.0, "r_goal": 150.0, "i": 0.6, "vx": -10.0, "vy": 0.0,
		"age": 3, "life": 20, "home": 0.1}]}
	GameState.restore_weather(old)
	var aged: MapWeatherSim = MapWeather.sim()
	var ok: bool = aged == b and aged.systems.size() == 1 and aged.atmo.patches.is_empty()
	aged.step_once()
	TestFixtures.check(res, "save: an old dict without the storm and atmosphere fields loads into a built sim and steps",
		ok and aged.step == a.step + 1, str(aged.systems.size()))


static func _case_empty(res: Dictionary) -> void:
	MapWeather._sim = null
	GameState.restore_weather({})
	var s: MapWeatherSim = MapWeather.sim()
	TestFixtures.check(res, "save: an empty dict starts at the clock with no opening storms",
		s.tally["seed"] == 0 and s.minute() == floori(CampaignClock.now() / float(MapWeatherSim.STEP_MINUTES))
		* MapWeatherSim.STEP_MINUTES, str(s.tally))
	MapWeather._sim = null
	var plain: MapWeatherSim = MapWeather.sim()
	TestFixtures.check(res, "save: a build with no seed request and no load places no opening storms",
		int(plain.tally["seed"]) == 0, str(plain.tally))
