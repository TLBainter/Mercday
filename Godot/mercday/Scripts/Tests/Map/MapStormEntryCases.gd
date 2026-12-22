class_name MapStormEntryCases extends RefCounted
#Storm entry and motion over the weather sim: entries only from outside the west, north or south edge, eastward motion
#and bounded steer in every latitude band, the ridge turn, the entry hazard against storm count, edge distance and
#season, storm kinds kept out of the ambient zones, the storm wake, the save round trip with an older save, and the
#per step entry cost. Run from --map-weather-sim-tests.

const SOAK_STEPS: int = 5000
const MOTION_STEPS: int = 2000
const SEASON_STEPS: int = 3000
const SEASON_RATIO: float = 1.5
const SEASON_TOL: float = 0.15
const ENTRY_US_MAX: float = 50.0
const ENTRY_CALLS: int = 2000
const STEP_US_MAX: float = 12000.0
const STEP_CALLS: int = 48
const KINDS: String = "Light Rain, Heavy Rain, Thunderstorm, Seastorm, Snow, Blizzard"
const STORM_COLUMNS: Array[String] = ["Heavy Rain", "Thunderstorm", "Blizzard", "Sandstorm", "Seastorm"]


static func run(res: Dictionary) -> void:
	_case_entry_edges(res)
	_case_motion(res)
	_case_ridge(res)
	_case_hazard(res)
	_case_season(res)
	_case_ambient(res)
	_case_wake(res)
	_case_round_trip(res)
	_case_cost(res)


#Tall stormy sim from 75 N to 15 N with sea on its west third.
static func _storm_sim(cols: int = 32, rows: int = 24) -> MapWeatherSim:
	return MapWeatherSimTests._sim(cols, rows, [{"Moisture": "0.75", "Storm Rate": "1", "Light Rain": "1",
		"Storm Kinds": KINDS}], 75.0, 15.0, cols / 3)


static func _size(sim: MapWeatherSim) -> Vector2:
	return Vector2(sim.climate.w, sim.climate.h) * MapClimate.CELL_PX


static func _case_entry_edges(res: Dictionary) -> void:
	var sim: MapWeatherSim = _storm_sim()
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 0))
	var size: Vector2 = _size(sim)
	var bad: Array[String] = []
	var edges: Dictionary = {"W": 0, "N": 0, "S": 0}
	var seen: int = 0
	for k: int in SOAK_STEPS:
		sim.step_once()
		for s: Dictionary in sim.spawned:
			if int(s["step"]) != sim.step:
				continue
			seen += 1
			edges[s["entry"]] = int(edges.get(s["entry"], 0)) + 1
			var p: Vector2 = Vector2(s["x"], s["y"])
			if Rect2(Vector2.ZERO, size).has_point(p) or p.x > size.x:
				bad.append("step %d %s at %s" % [sim.step, s["entry"], p])
	TestFixtures.check(res, "every storm entry begins outside the image and never past the east edge",
		bad.is_empty() and seen > 0, "%s; %d entries %s" % [TestFixtures.detail(bad, seen, "entries"), seen, edges])
	TestFixtures.check(res, "storms enter mostly from the west, some from the north and south",
		int(edges["W"]) > int(edges["N"]) + int(edges["S"]) and int(edges["N"]) > 0 and int(edges["S"]) > 0, str(edges))


#Latitude band of img px p: 0 above 60 N, 1 from 30 N to 60 N, 2 below 30 N.
static func _band(sim: MapWeatherSim, p: Vector2) -> int:
	var la: float = sim.climate.latitude(sim.climate.cell_at(p))
	return 0 if la > 60.0 else (1 if la >= 30.0 else 2)


static func _case_motion(res: Dictionary) -> void:
	var sim: MapWeatherSim = _storm_sim()
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.WINTER_DAY, 0))
	var size: Vector2 = _size(sim)
	var counts: PackedInt32Array = [0, 0, 0]
	var least: PackedFloat32Array = [INF, INF, INF]
	var steer_most: float = 0.0
	var stray: Array[String] = []
	for k: int in MOTION_STEPS:
		sim.step_once()
		for s: Dictionary in sim.systems:
			var p: Vector2 = Vector2(s["x"], s["y"])
			var b: int = _band(sim, p)
			if int(s["age"]) > 0:
				counts[b] += 1
				least[b] = minf(least[b], float(s["vx"]))
			steer_most = maxf(steer_most, absf(float(s["steer"])))
			var r: float = float(s["r"]) + 0.01
			if p.x > size.x + r or p.y < -r or p.y > size.y + r:
				stray.append("step %d id %d at %s" % [sim.step, int(s["id"]), p])
	TestFixtures.check(res, "every storm moves east in every latitude band",
		counts[0] > 0 and counts[1] > 0 and counts[2] > 0 and least[0] > 0.0 and least[1] > 0.0 and least[2] > 0.0,
		"counts %s least vx %s" % [counts, least])
	TestFixtures.check(res, "storm steer stays within the steer clamp",
		steer_most <= sim.tuning.num("Steer Clamp") + 0.0001 and steer_most > 0.0, "%.3f" % steer_most)
	TestFixtures.check(res, "a storm past the east, north or south edge by its radius is gone", stray.is_empty(),
		TestFixtures.detail(stray, MOTION_STEPS, "steps"))


static func _case_ridge(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(16, 12, [{"Moisture": "0.8"}], 45.0, 45.0)
	for y: int in 6:
		for x: int in range(5, 9):
			sim.climate.set_cell(x, y, 0.0, 9.0, "mountains")
	sim.climate.finish()
	sim.step = floori(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 6) / 60.0)
	var id: int = int(sim.add_system(&"light_rain", sim.climate.centre_of(MapWeatherSimTests._cell(sim, 4, 6)), 120.0,
		0.8)["id"])
	sim.step_once()
	var steer: float = float(MapWeatherSimTests._by_id(sim, id).get("steer", 0.0))
	TestFixtures.check(res, "high ground ahead and to the north turns a storm south",
		steer > sim.tuning.num("Ridge Push") - sim.tuning.num("Steer Walk") - 0.0001, "%.3f" % steer)


static func _case_hazard(res: Dictionary) -> void:
	var sim: MapWeatherSim = _storm_sim()
	var cap: int = int(sim.tuning.num("Storm Cap"))
	var falls: bool = true
	for n: int in range(1, cap):
		falls = falls and sim.spawn_chance(n, 1000.0, 0.0) < sim.spawn_chance(n - 1, 1000.0, 0.0)
	TestFixtures.check(res, "entry hazard falls as the storm count rises and is 0 at the cap",
		falls and sim.spawn_chance(cap, 1000.0, 0.0) == 0.0, "n 0 %.3f n 12 %.3f" % [sim.spawn_chance(0, 1000.0, 0.0),
		sim.spawn_chance(12, 1000.0, 0.0)])
	var near: float = sim.spawn_chance(6, 1000.0, 0.0)
	var mid: float = sim.spawn_chance(6, 2848.0, 0.0)
	var far: float = sim.spawn_chance(6, 5000.0, 0.0)
	TestFixtures.check(res, "entry hazard rises as storms move further from their entry edges",
		near < mid and mid < far and is_equal_approx(sim.spawn_chance(6, 400.0, 0.0), near),
		"%.4f %.4f %.4f" % [near, mid, far])
	TestFixtures.check(res, "entry hazard is higher in winter than in summer",
		sim.spawn_chance(6, 2848.0, -1.0) > sim.spawn_chance(6, 2848.0, 1.0) * 1.4)


#Entries counted over steps at the season peak of each year, the storms cleared each step so the count and spacing
#hold still.
static func _season_entries(day: int) -> int:
	var sim: MapWeatherSim = _storm_sim(24, 12)
	var got: int = 0
	for k: int in SEASON_STEPS:
		var year: int = floori(k / 24.0)
		sim.systems.clear()
		sim.step = (year * TrynnCalendar.DAYS_PER_YEAR + day) * 24 + (k % 24) - 1
		sim.step_once()
		got += sim.systems.size()
	return got


static func _case_season(res: Dictionary) -> void:
	var peak: int = int(MapClimate.SUMMER_PEAK_DAY)
	var summer: int = _season_entries(peak)
	var winter: int = _season_entries(peak + TrynnCalendar.DAYS_PER_YEAR / 2)
	var ratio: float = winter / maxf(summer, 1.0)
	TestFixtures.check(res, "winter brings about 1.5 times the storm entries of summer",
		summer > 0 and absf(ratio - SEASON_RATIO) <= SEASON_RATIO * SEASON_TOL, "%d vs %d, %.2f" % [winter, summer, ratio])


static func _case_ambient(res: Dictionary) -> void:
	var set_w: Array[String] = []
	var line: int = 1
	for row: Dictionary in TsvReader.header_rows(TsvReader.load_tsv(MapRegionWeather.PATH), "region weather"):
		line += 1
		for col: String in STORM_COLUMNS:
			if str(row.get(col, "")).strip_edges().to_float() > 0.0:
				set_w.append("row %d %s" % [line, col])
	TestFixtures.check(res, "the region sheet gives the storm kinds no ambient weight", set_w.is_empty(), str(set_w))
	var sim: MapWeatherSim = MapWeatherSimTests._sim(32, 24, [{"Moisture": "0.8", "Wind": "1.5", "Storm Rate": "1",
		"Light Rain": "1", "Heavy Rain": "4", "Thunderstorm": "4", "Snow": "1", "Blizzard": "4", "Sandstorm": "4",
		"Seastorm": "4", "Storm Kinds": KINDS}], 80.0, 15.0, 10)
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.WINTER_DAY, 0))
	var bad: Array[String] = []
	var reads: int = 0
	for k: int in 240:
		sim.step_once()
		for z: int in sim.zones.size():
			var got: Dictionary = sim.weather_at(sim.climate.centre_of(sim.zone_cell(z)))
			var kind: int = sim.climate.table.kind_ids.find(got["kind"])
			reads += 1
			if sim.climate.table.storm[sim.zones[z]] == 1 or (int(got["system"]) < 0 and sim.climate.table.storm[kind] == 1):
				bad.append("step %d zone %d %s" % [sim.step, z, got["kind"]])
	TestFixtures.check(res, "ambient zones never show a storm kind without a storm overhead", bad.is_empty(),
		TestFixtures.detail(bad, reads, "reads"))


static func _case_wake(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(16, 8, [{"Moisture": "0.6", "Ambient Chance": "1"}], 45.0, 45.0)
	sim.step = floori(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 12) / 60.0)
	var c: int = MapWeatherSimTests._cell(sim, 6, 4)
	var z: int = sim.zone_of(c)
	sim.add_system(&"light_rain", sim.climate.centre_of(sim.zone_cell(z)), 200.0, 0.9)
	sim.step_once()
	var under: bool = sim.cover_mask()[z] == 1
	sim.systems.clear()
	sim.step_once()
	var kind: StringName = sim.ambient_kind(z)
	TestFixtures.check(res, "a zone a storm leaves holds overcast or light rain for a wake and is marked wet",
		under and (kind == &"overcast" or kind == &"light_rain") and sim.wake[z] >= 1 and sim.wet[z] == sim.step,
		"under %s kind %s wake %d wet %d step %d" % [under, kind, sim.wake[z], sim.wet[z], sim.step])


static func _case_round_trip(res: Dictionary) -> void:
	var sim: MapWeatherSim = _storm_sim()
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 0))
	sim.advance_to(sim.minute() + 48 * 60)
	var d: Dictionary = sim.to_dict()
	var copy: MapWeatherSim = _storm_sim()
	copy.from_dict(JSON.parse_string(JSON.stringify(d)))
	var fields: Array = ["core", "phase", "phase_age", "steer", "spin", "angle", "shape", "charge", "mass", "entry"]
	var missing: Array = []
	for s: Dictionary in copy.systems:
		for f: String in fields:
			if not s.has(f):
				missing.append(f)
	var same: bool = copy.systems.size() == sim.systems.size() and sim.systems.size() > 0
	for k: int in mini(copy.systems.size(), sim.systems.size()):
		var a: Dictionary = sim.systems[k]
		var b: Dictionary = copy.systems[k]
		same = same and a["core"] == b["core"] and a["entry"] == b["entry"] and int(a["phase"]) == int(b["phase"]) \
			and is_equal_approx(float(a["steer"]), float(b["steer"])) and (a["shape"] as Vector3).is_equal_approx(b["shape"])
	TestFixtures.check(res, "a saved sim keeps the storm fields through JSON", same and missing.is_empty()
		and Array(copy.wake) == Array(sim.wake) and Array(copy.wet) == Array(sim.wet), str(missing))
	var old: Dictionary = {"seed": MapWeatherSim.DEFAULT_SEED, "step": sim.step, "next_id": 3, "zones": [],
		"systems": [{"id": 1, "kind": "light_rain", "x": 300.0, "y": 300.0, "r": 120.0, "r_goal": 150.0, "i": 0.6,
		"vx": -10.0, "vy": 0.0, "dx": 2.0, "dy": -1.0, "age": 3, "life": 20, "home": 0.1}]}
	var aged: MapWeatherSim = _storm_sim()
	aged.from_dict(old)
	var s: Dictionary = aged.systems[0] if aged.systems.size() == 1 else {}
	var ok: bool = not s.is_empty() and s["core"] == &"light_rain" and int(s["phase"]) == MapWeatherSim.PHASE_MIDDLE \
		and float(s["steer"]) == 0.0 and s["shape"] is Vector3 and s["entry"] == "" and not s.has("dx") \
		and float(s["mass"]) > 0.0 and aged.wet.size() == aged.zones.size() and aged.wet[0] == -1
	aged.step_once()
	TestFixtures.check(res, "a save without the storm fields loads with defaults and steps", ok
		and float(MapWeatherSimTests._by_id(aged, 1).get("vx", 0.0)) > 0.0, str(s))


#Mean usec of the hourly entry roll on a full size map holding half the cap, and of a whole step at the cap.
static func _case_cost(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(MapStormWindCases.MAP_COLS, MapStormWindCases.MAP_ROWS,
		[{"Moisture": "0.75", "Storm Rate": "1", "Light Rain": "1", "Storm Kinds": KINDS}], 71.0, 22.0,
		MapStormWindCases.MAP_COLS / 3)
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 6))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2848
	var size: Vector2 = _size(sim)
	sim.systems.clear()
	while sim.systems.size() < MapWeatherSim.MAX_SYSTEMS / 2:
		sim.add_system(&"thunderstorm", Vector2(rng.randf() * size.x, rng.randf() * size.y), 150.0, 0.8)
	var held: int = sim.systems.size()
	var entries: int = 0
	var t0: int = Time.get_ticks_usec()
	for k: int in ENTRY_CALLS:
		sim._rng.seed = hash([sim.world_seed, k])
		sim._spawn()
		if sim.systems.size() > held:
			entries += 1
			sim.systems.resize(held)
	var entry_us: float = (Time.get_ticks_usec() - t0) / float(ENTRY_CALLS)
	TestFixtures.check(res, "storm entry roll costs under %.0f usec per step" % ENTRY_US_MAX, entry_us < ENTRY_US_MAX
		and entries > 0, "%.2f usec, %d entries in %d" % [entry_us, entries, ENTRY_CALLS])
	while sim.systems.size() < MapWeatherSim.MAX_SYSTEMS:
		sim.add_system(&"thunderstorm", Vector2(rng.randf() * size.x, rng.randf() * size.y), 150.0, 0.8)
	var spent: int = 0
	for k: int in STEP_CALLS:
		while sim.systems.size() < MapWeatherSim.MAX_SYSTEMS:
			sim.add_system(&"thunderstorm", Vector2(rng.randf() * size.x, rng.randf() * size.y), 150.0, 0.8)
		var t1: int = Time.get_ticks_usec()
		sim.step_once()
		spent += Time.get_ticks_usec() - t1
	var step_us: float = spent / float(STEP_CALLS)
	TestFixtures.check(res, "a sim step at the storm cap costs under %.0f usec" % STEP_US_MAX, step_us < STEP_US_MAX,
		"%.0f usec" % step_us)
