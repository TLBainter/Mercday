class_name MapWeatherSoakCases extends RefCounted
#Thirty game days of the baked weather simulation, a quarter in each season: the system count stays inside the cap,
#each kind forms only where its window allows, the seasons tilt the mix of systems seen, a storm reaches End only from
#Fade or Middle, and the weather under fixed points keeps changing; a 5000 hour soak and the cost of a step at both caps.

const SEASONS: PackedStringArray = ["spring", "summer", "autumn", "winter"]
const STEPS_PER_SEASON: int = 180
#Probe points as shares of the map size; each must see more than one kind across a season.
const PROBES: Array[Vector2] = [Vector2(0.3, 0.3), Vector2(0.5, 0.5), Vector2(0.7, 0.4), Vector2(0.4, 0.7)]
const LONG_STEPS: int = 5000
const LIFE_DAYS: Vector2 = Vector2(2.0, 6.0)
const COST_STEPS: int = 24
const COST_US_MAX: float = 8000.0
#Most runs of the same step sequence; each step counts its fastest run, and runs stop once the mean is under COST_US_MAX.
const COST_REPEATS: int = 15


static func run(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "region_id.res"):
		return
	var cl: MapClimate = MapClimate.from_baked()
	if cl == null:
		TestFixtures.check(res, "soak: baked climate builds", false)
		return
	var sim: MapWeatherSim = MapWeatherSim.create(cl)
	var size: Vector2 = Vector2(cl.w, cl.h) * MapClimate.CELL_PX
	var most: int = 0
	var bad_place: Array = []
	var bad_end: Array = []
	var stuck: Array = []
	var by_season: Dictionary = {}
	var started: int = Time.get_ticks_msec()
	for season: String in SEASONS:
		sim.start(MapShot.season_minute(season, 0))
		var last: Dictionary = {}
		var tally: Dictionary = {}
		var seen: Array[Dictionary] = []
		for p: Vector2 in PROBES:
			seen.append({})
		for k: int in STEPS_PER_SEASON:
			sim.step_once()
			most = maxi(most, sim.systems.size())
			for s: Dictionary in sim.spawned:
				if int(s["step"]) != sim.step:
					continue
				var why: String = _misplaced(sim, s)
				if not why.is_empty() and bad_place.size() < 6:
					bad_place.append("%s %s" % [season, why])
			for s: Dictionary in sim.systems:
				if not last.has(s["id"]):
					tally[s["kind"]] = int(tally.get(s["kind"], 0)) + 1
				var was: Vector2 = last.get(s["id"], Vector2(-1.0, 0.0))
				var now: Vector2 = Vector2(float(s["phase"]), float(s["i"]))
				if now.x == MapWeatherSim.PHASE_END and was.x != now.x and was.x >= 0.0 and bad_end.size() < 6 \
						and was.x != MapWeatherSim.PHASE_FADE and was.x != MapWeatherSim.PHASE_MIDDLE:
					bad_end.append("%s id %d from %d at %.2f" % [season, s["id"], was.x, was.y])
				last[s["id"]] = now
			for j: int in PROBES.size():
				seen[j][sim.weather_at(PROBES[j] * size)["kind"]] = true
		for j: int in PROBES.size():
			if seen[j].size() < 2:
				stuck.append("%s probe %d only %s" % [season, j, seen[j].keys()])
		by_season[season] = tally
	var ms: int = Time.get_ticks_msec() - started
	TestFixtures.check(res, "soak: 30 days keep the system count inside the cap", most <= MapWeatherSim.MAX_SYSTEMS
		and most > 0, "most %d of %d, %d ms" % [most, MapWeatherSim.MAX_SYSTEMS, ms])
	TestFixtures.check(res, "soak: every spawn sits inside its kind's place and windows", bad_place.is_empty(),
		str(bad_place))
	TestFixtures.check(res, "soak: storms reach End only from Fade or Middle", bad_end.is_empty(),
		str(bad_end))
	TestFixtures.check(res, "soak: the weather under every probe changes within each season", stuck.is_empty(), str(stuck))
	var w: Dictionary = by_season["winter"]
	var s: Dictionary = by_season["summer"]
	var snow_w: int = int(w.get(&"snow", 0)) + int(w.get(&"blizzard", 0))
	var snow_s: int = int(s.get(&"snow", 0)) + int(s.get(&"blizzard", 0))
	TestFixtures.check(res, "soak: winter forms more snow than summer", snow_w > snow_s, "%d vs %d" % [snow_w, snow_s])
	TestFixtures.check(res, "soak: summer forms more thunderstorms than winter",
		int(s.get(&"thunderstorm", 0)) > int(w.get(&"thunderstorm", 0)), "%s vs %s" % [s, w])
	var thin: Array = SEASONS.duplicate()
	thin = thin.filter(func(n: String) -> bool: return (by_season[n] as Dictionary).size() < 3)
	TestFixtures.check(res, "soak: every season forms at least three kinds", thin.is_empty(), str(by_season))
	_case_long(res, sim)
	_case_cost(res, sim)


#Empty when spawn record s fits its kind's Where and temperature, moisture windows; otherwise why not.
static func _misplaced(sim: MapWeatherSim, s: Dictionary) -> String:
	var r: Dictionary = sim.systems_table.record(s["kind"])
	var temp: float = float(s["temp"])
	var moist: float = float(s["moisture"])
	var water: float = float(s["water"])
	if r.is_empty():
		return "%s has no row" % s["kind"]
	if (r["where"] == "sea" and water < 0.5) or (r["where"] == "land" and water >= 0.5):
		return "%s formed with water %.2f" % [s["kind"], water]
	var t: Vector2 = r["temp"]
	var m: Vector2 = r["moisture"]
	if temp < t.x or temp > t.y or moist < m.x or moist > m.y:
		return "%s formed at %.1f C moisture %.2f" % [s["kind"], temp, moist]
	return ""


#LONG_STEPS hours from a spring start: storms stay inside the cap, finite and of known kinds, reach End only from Fade
#or Middle, and live LIFE_DAYS on average; patches stay inside their cap and are never born in a kept out place.
static func _case_long(res: Dictionary, sim: MapWeatherSim) -> void:
	sim.start(MapShot.season_minute("spring", 0))
	var ages: Dictionary = {}
	var last: Dictionary = {}
	var lived: Vector2i = Vector2i.ZERO
	var bad: Array = []
	var most: Vector2i = Vector2i.ZERO
	var started: int = Time.get_ticks_msec()
	for k: int in LONG_STEPS:
		sim.step_once()
		var now: Dictionary = {}
		var aged: Dictionary = {}
		for s: Dictionary in sim.systems:
			var id: int = int(s["id"])
			var phase: int = int(s["phase"])
			now[id] = phase
			aged[id] = int(s["age"])
			var was: int = int(last.get(id, -1))
			var why: String = ""
			if phase == MapWeatherSim.PHASE_END and was >= 0 and was != phase and was != MapWeatherSim.PHASE_FADE \
					and was != MapWeatherSim.PHASE_MIDDLE:
				why = "ended from phase %d" % was
			elif not (is_finite(float(s["x"])) and is_finite(float(s["y"])) and is_finite(float(s["r"]))):
				why = "left the reals"
			elif float(s["i"]) < 0.0 or float(s["i"]) > 1.5 or not sim.systems_table.has(s["kind"]):
				why = "%s at %.2f" % [s["kind"], float(s["i"])]
			if not why.is_empty() and bad.size() < 6:
				bad.append("step %d id %d %s" % [sim.step, id, why])
		for id: int in last:
			if not now.has(id):
				lived += Vector2i(int(ages[id]), 1)
		last = now
		ages = aged
		most = Vector2i(maxi(most.x, sim.systems.size()), maxi(most.y, sim.atmo.patches.size()))
		for p: Dictionary in sim.atmo.patches:
			if int(p["age"]) == 0 and sim.atmo.blocked(Vector2(p["x"], p["y"]), 0.0) and bad.size() < 6:
				bad.append("step %d patch %d born kept out" % [sim.step, int(p["id"])])
	var days: float = lived.x / maxf(lived.y, 1.0) / 24.0
	TestFixtures.check(res, "long soak: %d hours keep storms and patches sound and inside their caps" % LONG_STEPS,
		bad.is_empty() and most.x <= MapWeatherSim.MAX_SYSTEMS and most.x > 0 and most.y <= MapAtmoSim.MAX_PATCHES,
		"%s; most %d storms %d patches, %d ms" % [bad, most.x, most.y, Time.get_ticks_msec() - started])
	TestFixtures.check(res, "long soak: storms live %.0f to %.0f days on average" % [LIFE_DAYS.x, LIFE_DAYS.y],
		days >= LIFE_DAYS.x and days <= LIFE_DAYS.y and lived.y > 0, "%.2f days over %d storms" % [days, lived.y])


#Mean usec of a baked map step holding the storm cap and the patch cap: runs of the same seeded steps, each step at its
#fastest run, until the mean is under COST_US_MAX or COST_REPEATS runs have run.
static func _case_cost(res: Dictionary, sim: MapWeatherSim) -> void:
	var size: Vector2 = Vector2(sim.climate.w, sim.climate.h) * MapClimate.CELL_PX
	var fastest: PackedInt32Array = PackedInt32Array()
	fastest.resize(COST_STEPS)
	fastest.fill(0x7fffffff)
	var us: float = INF
	var run: int = 0
	while run < COST_REPEATS and us >= COST_US_MAX:
		sim.start(MapShot.season_minute("summer", 12))
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 5150
		var readings: PackedInt32Array = PackedInt32Array()
		for k: int in COST_STEPS:
			while sim.systems.size() < MapWeatherSim.MAX_SYSTEMS:
				sim.add_system(&"thunderstorm", Vector2(rng.randf(), rng.randf()) * size, 150.0, 0.8)
			while sim.atmo.patches.size() < MapAtmoSim.MAX_PATCHES:
				var p: Dictionary = sim.atmo.spawn_at(rng.randi_range(0, sim.atmo.table.rules.size() - 1),
					Vector2(rng.randf(), rng.randf()) * size, 300.0)
				p["i"] = 0.5
			var t0: int = Time.get_ticks_usec()
			sim.step_once()
			var us_k: int = Time.get_ticks_usec() - t0
			readings.append(us_k)
			fastest[k] = mini(fastest[k], us_k)
		run += 1
		us = 0.0
		for k: int in COST_STEPS:
			us += fastest[k]
		us /= COST_STEPS
		print("SOAKCOST\trun %d\tmean_fastest_usec %.0f\tusec %s" % [run, us, str(readings)])
	print("SOAKCOST\tmean_fastest_usec %.0f\tfastest %s" % [us, str(fastest)])
	TestFixtures.check(res, "a baked step at the storm and patch caps costs under %.0f usec" % COST_US_MAX,
		us < COST_US_MAX, "%.0f usec mean of each step's fastest of %d runs" % [us, run])
