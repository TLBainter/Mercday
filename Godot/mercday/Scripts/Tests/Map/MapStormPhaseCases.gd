class_name MapStormPhaseCases extends RefCounted
#Storm phases and the region storm response: the phase table loads with every row summing to 1, a heavy storm ends far
#less often than a light one, desert rows shorten storm life against sea rows, Cyfrolaef rows take the storm response
#of the category under them, charge eases and dust never spins, a full size soak keeps storm life inside 2 to 6 game
#days with End entered only from Fade or Middle, Fade turning back to Heighten and storms leaving by the east edge, and
#the per storm phase roll cost. Run from --map-weather-sim-tests.

const ROLLS: int = 20000
const WALKS: int = 4000
const WALK_CAP: int = 2000
const HEAVY_MASS: float = 1.5
const LIGHT_MASS: float = 0.3
const END_RATIO_MAX: float = 0.25
const DESERT: Vector3 = Vector3(0.5, 1.6, 2.0)
const SEA: Vector3 = Vector3(1.4, 0.7, 0.5)
const SOAK_STEPS: int = 3000
const LIFE_DAYS_MIN: float = 2.0
const LIFE_DAYS_MAX: float = 6.0
const COST_US_MAX: float = 20.0
const COST_ROUNDS: int = 200
const CATEGORIES: Array[String] = ["desert", "sea", "mountains", "plains", "forest", "tundra", "savanna"]
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]


static func run(res: Dictionary) -> void:
	_case_table(res)
	_case_mass(res)
	_case_desert(res)
	_case_cyfrolaef(res)
	_case_charge_spin(res)
	_case_soak(res)
	_case_cost(res)


static func _case_table(res: Dictionary) -> void:
	var p: MapStormPhases = MapStormPhases.shared()
	var off: Array[String] = []
	for k: int in MapStormPhases.NAMES.size():
		if absf(p.row_sum(k) - 1.0) > 0.001:
			off.append("%s %.3f" % [MapStormPhases.NAMES[k], p.row_sum(k)])
	TestFixtures.check(res, "storm phase table loads with every row summing to 1", p.errors.is_empty() and off.is_empty(),
		"%s %s" % [p.errors, off])
	TestFixtures.check(res, "only Fade and Middle rows can reach End",
		p.chances[MapStormPhases.START][MapStormPhases.END] == 0.0
		and p.chances[MapStormPhases.HEIGHTEN][MapStormPhases.END] == 0.0
		and p.chances[MapStormPhases.FADE][MapStormPhases.END] > 0.0, str(p.chances))


static func _case_mass(res: Dictionary) -> void:
	var p: MapStormPhases = MapStormPhases.shared()
	var heavy: int = _ends(p, HEAVY_MASS)
	var light: int = _ends(p, LIGHT_MASS)
	TestFixtures.check(res, "a mass %.1f storm ends under a quarter as often as a mass %.1f one" % [HEAVY_MASS, LIGHT_MASS],
		light > 0 and heavy < light * END_RATIO_MAX, "%d vs %d in %d rolls" % [heavy, light, ROLLS])


#End rolls out of ROLLS from Fade at mass.
static func _ends(p: MapStormPhases, mass: float) -> int:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5150
	var n: int = 0
	for k: int in ROLLS:
		if p.next_phase(MapStormPhases.FADE, 99, 1.0, 1.0, 1.0, mass, rng.randf()) == MapStormPhases.END:
			n += 1
	return n


static func _case_desert(res: Dictionary) -> void:
	var p: MapStormPhases = MapStormPhases.shared()
	var desert: float = _mean_life(p, DESERT)
	var sea: float = _mean_life(p, SEA)
	TestFixtures.check(res, "desert storm response shortens storm life against sea rows", desert < sea * 0.75,
		"desert %.1f h sea %.1f h" % [desert, sea])


#Mean hours from Start to End of a phase walk with inputs f (feed, drag, kill) at mass 0.5.
static func _mean_life(p: MapStormPhases, f: Vector3) -> float:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7311
	var total: int = 0
	for w: int in WALKS:
		var phase: int = MapStormPhases.START
		var age: int = 0
		var hours: int = 0
		while phase != MapStormPhases.END and hours < WALK_CAP:
			age += 1
			hours += 1
			var next: int = p.next_phase(phase, age, f.x, f.y, f.z, 0.5, rng.randf())
			if next != phase:
				phase = next
				age = 0
		total += hours
	return total / float(WALKS)


static func _case_cyfrolaef(res: Dictionary) -> void:
	var rw: MapRegionWeather = MapRegionWeather.load_default()
	var cyf: int = MapAmbienceTable.nation_id("Cyfrolaef")
	var bad: Array[String] = []
	for cat: String in CATEGORIES:
		for season: String in SEASONS:
			var base: Dictionary = rw.row_for("", cat, 0, season, false)
			var dark: Dictionary = rw.row_for("", cat, cyf, season, false)
			for f: String in MapRegionWeather.STORM_RESPONSE:
				if not is_equal_approx(float(base[f]), float(dark[f])):
					bad.append("%s %s %s %.2f vs %.2f" % [cat, season, f, base[f], dark[f]])
	var sands: Dictionary = rw.row_for("pretan_sands", "desert", cyf, "summer", false)
	var desert: Dictionary = rw.row_for("", "desert", 0, "summer", false)
	for f: String in MapRegionWeather.STORM_RESPONSE:
		if not is_equal_approx(float(sands[f]), float(desert[f])):
			bad.append("pretan_sands %s %.2f vs %.2f" % [f, sands[f], desert[f]])
	TestFixtures.check(res, "Cyfrolaef rows take the storm response of the category under them",
		cyf != 0 and bad.is_empty() and float(desert["storm_kill"]) > 1.0, TestFixtures.detail(bad, 0, "fields"))


static func _case_charge_spin(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(12, 6, [{"Moisture": "0.6"}], 30.0, 30.0)
	sim.step = floori(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 14) / 60.0)
	sim.climate.set_time(sim.step * MapWeatherSim.STEP_MINUTES)
	var at: Vector2 = sim.climate.centre_of(MapWeatherSimTests._cell(sim, 3, 3))
	var storm: Dictionary = sim.add_system(&"thunderstorm", at, 120.0, 0.8)
	var dust: Dictionary = sim.add_system(&"sandstorm", at + Vector2(80.0, 0.0), 120.0, 0.8)
	var goal: float = sim.charge_target(storm, sim.climate.cell_at(at))
	sim.step_once()
	var now: Dictionary = MapWeatherSimTests._by_id(sim, int(storm["id"]))
	var charge: float = float(now.get("charge", -1.0))
	TestFixtures.check(res, "storm charge eases toward its target by at most the charge ease per hour",
		goal > MapWeatherSim.CHARGE_EASE and is_equal_approx(charge, MapWeatherSim.CHARGE_EASE),
		"goal %.2f charge %.3f" % [goal, charge])
	TestFixtures.check(res, "a thunderstorm spins and a sandstorm never does",
		float(now.get("spin", 0.0)) > 0.0 and float(dust["spin"]) == 0.0, "%s %s" % [now.get("spin"), dust["spin"]])


static func _case_soak(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(MapStormWindCases.MAP_COLS, MapStormWindCases.MAP_ROWS,
		[{"Moisture": "0.75", "Storm Rate": "1", "Light Rain": "1", "Storm Kinds": MapStormEntryCases.KINDS}], 71.0, 22.0,
		MapStormWindCases.MAP_COLS / 3)
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 6))
	var wide: float = sim.climate.w * MapClimate.CELL_PX
	var last: Dictionary = {}
	var ended: int = 0
	var east: int = 0
	var lives: int = 0
	var life_sum: int = 0
	var returns: int = 0
	var bad_end: Array[String] = []
	for k: int in SOAK_STEPS:
		sim.step_once()
		var now: Dictionary = {}
		for s: Dictionary in sim.systems:
			var id: int = int(s["id"])
			now[id] = s
			var was: Dictionary = last.get(id, {})
			if was.is_empty() or not was.has("phase"):
				continue
			var from: int = int(was["phase"])
			var to: int = int(s["phase"])
			if from == MapWeatherSim.PHASE_FADE and to == MapWeatherSim.PHASE_HEIGHTEN:
				returns += 1
			if to == MapWeatherSim.PHASE_END and from != to and from != MapWeatherSim.PHASE_FADE \
					and from != MapWeatherSim.PHASE_MIDDLE and bad_end.size() < 6:
				bad_end.append("id %d from %d" % [id, from])
		for id: int in last:
			if now.has(id):
				continue
			var gone: Dictionary = last[id]
			if gone.has("x") and float(gone["x"]) > wide * 0.75 and int(gone["phase"]) != MapWeatherSim.PHASE_END:
				east += 1
			else:
				ended += 1
			lives += 1
			life_sum += int(gone["age"])
		last = {}
		for id: int in now:
			var s: Dictionary = now[id]
			last[id] = {"phase": s["phase"], "x": s["x"], "age": s["age"]}
	var days: float = life_sum / float(maxi(lives, 1)) / 24.0
	TestFixtures.check(res, "full size soak: mean storm life is %.0f to %.0f game days" % [LIFE_DAYS_MIN, LIFE_DAYS_MAX],
		lives > 0 and days >= LIFE_DAYS_MIN and days <= LIFE_DAYS_MAX,
		"%.2f days over %d storms, %d ended, %d left east" % [days, lives, ended, east])
	TestFixtures.check(res, "full size soak: storms still leave by the east edge", east > 0, "%d of %d" % [east, lives])
	TestFixtures.check(res, "full size soak: End only from Fade or Middle", bad_end.is_empty(), str(bad_end))
	TestFixtures.check(res, "full size soak: Fade turns back to Heighten", returns > 0, "%d returns" % returns)


static func _case_cost(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(MapStormWindCases.MAP_COLS, MapStormWindCases.MAP_ROWS,
		[{"Moisture": "0.75", "Storm Rate": "1", "Light Rain": "1", "Storm Kinds": MapStormEntryCases.KINDS}], 71.0, 22.0,
		MapStormWindCases.MAP_COLS / 3)
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 6))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 6061
	var size: Vector2 = Vector2(sim.climate.w, sim.climate.h) * MapClimate.CELL_PX
	sim.systems.clear()
	while sim.systems.size() < MapWeatherSim.MAX_SYSTEMS:
		sim.add_system(&"thunderstorm", Vector2(rng.randf() * size.x, rng.randf() * size.y), 150.0, 0.8)
	for s: Dictionary in sim.systems:
		sim.phase_inputs(s, sim.climate.cell_at(Vector2(s["x"], s["y"])))
	var sink: int = 0
	var t0: int = Time.get_ticks_usec()
	for k: int in COST_ROUNDS:
		for s: Dictionary in sim.systems:
			var c: int = sim.climate.cell_at(Vector2(s["x"], s["y"]))
			var f: Vector3 = sim.phase_inputs(s, c)
			sink += sim.phases.next_phase(int(s["phase"]), 99, f.x, f.y, f.z, float(s["mass"]), rng.randf())
	var us: float = (Time.get_ticks_usec() - t0) / float(COST_ROUNDS * sim.systems.size())
	TestFixtures.check(res, "phase roll and region lookup cost under %.0f usec per storm" % COST_US_MAX,
		us < COST_US_MAX and sink >= 0, "%.2f usec" % us)
