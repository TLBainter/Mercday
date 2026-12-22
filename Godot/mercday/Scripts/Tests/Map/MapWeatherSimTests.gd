class_name MapWeatherSimTests extends RefCounted
#Regional weather simulation: table coverage and row precedence, sea warmth, orographic lift and rain shadow, freezing
#line and the kind mix ladders (MapStormProfileCases), sandstorm only where hot and dry, seastorm only at sea, fronts
#and continuity, season, the day cycle, determinism, the system cap and hidden catch-up, the baked map climate, partly
#cloudy, storms crossing into drier or wetter regions, each region type's long run rain and snow share, the storm wind,
#storm entry and motion, the storm phases with the region storm response, storm interaction, merge, split, caps and
#seeding, the campaign save and load path, and the look around preset (MapStormShowcaseCases).
#Run: godot --headless --path . -- --map-weather-sim-tests

const SUMMER_DAY: int = 120
const WINTER_DAY: int = 290
const SHARE_DAYS: Array = [30, SUMMER_DAY, 200, WINTER_DAY]
const SHARE_HOURS: int = 168
const SHARE_TOL: float = 0.03
#Region type: category, nation, latitude, water, the 0..1 band its yearly ambient rain and snow share sits in, and an
#optional long run tolerance in place of SHARE_TOL; the storm kinds come from moving storms on top of it. Taiga storms are all
#rain and snow kinds while its fog forms as local patches, so its long run share sits up to 6 points over the table.
const SHARE_TYPES: Array = [["forest", "", 45.0, 0.0, 0.08, 0.14], ["sea", "", 42.0, 1.0, 0.09, 0.2],
	["plains", "", 50.0, 0.0, 0.06, 0.14], ["savanna", "", 40.0, 0.0, 0.05, 0.15], ["desert", "", 30.0, 0.0, 0.01, 0.03],
	["mountain", "", 50.0, 0.0, 0.12, 0.2], ["taiga", "", 60.0, 0.0, 0.08, 0.16, 0.06], ["tundra", "", 64.0, 0.0, 0.06, 0.16],
	["forest", "Cyfrolaef", 45.0, 0.0, 0.08, 0.25]]
const BASE_ROW: Dictionary = {"Region": "", "Nation": "", "Season": "Any", "Time": "Any", "Clear": "1", "Overcast": "1",
	"Ambient Chance": "0.2", "Storm Rate": "0", "Storm Kinds": "", "Temperature": "0", "Moisture": "0.7", "Wind": "1"}


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_tables(res)
	_case_precedence(res)
	_case_sea_warmth(res)
	_case_orographic(res)
	_case_temperature(res)
	_case_sandstorm(res)
	_case_seastorm(res)
	_case_fronts(res)
	_case_season(res)
	_case_diurnal(res)
	_case_determinism(res)
	_case_caps(res)
	_case_baked(res)
	_case_partly_cloudy(res)
	_case_storm_transition(res)
	_case_precip_shares(res)
	_case_snow_limit(res)
	MapStormWindCases.run(res)
	MapStormEntryCases.run(res)
	MapStormPhaseCases.run(res)
	MapStormMergeCases.run(res)
	MapStormProfileCases.run(res)
	MapWeatherSaveCases.run(res)
	MapStormShowcaseCases.run(res)
	return TestFixtures.summarize(res, "MAP WEATHER SIM")


#Over a year of steps at the busy sim's cold and warm latitudes no cell reads snow or blizzard while it is over Freeze C
#plus Snow Band C.
static func _case_snow_limit(res: Dictionary) -> void:
	var sim: MapWeatherSim = _busy_sim()
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var limit: float = t.freeze_c + t.snow_band_c
	var bad: Array[String] = []
	var snow_seen: int = 0
	var reads: int = 0
	for day: int in range(0, 360, 6):
		for hour: int in [4, 16]:
			sim.advance_to(_at(day, hour))
			for c: int in sim.climate.w * sim.climate.h:
				var kind: StringName = sim.weather_at(sim.climate.centre_of(c))["kind"]
				var k: int = sim.climate.table.kind_ids.find(kind)
				reads += 1
				if k < 0 or sim.climate.table.snowing[k] == 0:
					continue
				snow_seen += 1
				if sim.climate.temperature(c) > limit:
					bad.append("day %d hour %d cell %d %s" % [day, hour, c, kind])
	TestFixtures.check(res, "no snow or blizzard falls over a cell above the snow limit", bad.is_empty() and snow_seen > 0,
		"%s; snow reads %d of %d" % [TestFixtures.detail(bad, reads, "reads"), snow_seen, reads])


static func _at(day: int, hour: int) -> int:
	return (day * 24 + hour) * 60


#Table from override rows laid over BASE_ROW; the first row is the global row.
static func _table(overs: Array) -> MapRegionWeather:
	var rows: Array[Dictionary] = []
	for i: int in overs.size():
		var d: Dictionary = BASE_ROW.duplicate() if i == 0 else {"Region": "", "Nation": "", "Season": "Any", "Time": "Any"}
		d.merge(overs[i], true)
		d["_row"] = i + 2
		rows.append(d)
	return MapRegionWeather.from_rows(rows, MapWeatherKinds.shared())


static func _sim(cols: int, rows: int, overs: Array, lat_n: float, lat_s: float, sea_cols: int = 0) -> MapWeatherSim:
	var cl: MapClimate = MapClimate.from_grids(cols, rows, _table(overs), lat_n, lat_s)
	for y: int in rows:
		for x: int in sea_cols:
			cl.set_cell(x, y, 1.0, 0.0, "sea")
	cl.finish()
	return MapWeatherSim.create(cl)


static func _cell(sim: MapWeatherSim, x: int, y: int) -> int:
	return y * sim.climate.w + x


static func _by_id(sim: MapWeatherSim, id: int) -> Dictionary:
	for s: Dictionary in sim.systems:
		if int(s["id"]) == id:
			return s
	return {}


static func _case_tables(res: Dictionary) -> void:
	var kinds: MapWeatherKinds = MapWeatherKinds.shared()
	TestFixtures.check(res, "sandstorm and seastorm are weather kinds", kinds.has(&"sandstorm") and kinds.has(&"seastorm"))
	var table: MapRegionWeather = MapRegionWeather.load_default()
	TestFixtures.check(res, "region weather table loads without errors", table.errors.is_empty() and table.rows.size() > 0,
		str(table.errors))
	var header: Array[Dictionary] = TsvReader.load_header_rows(MapRegionWeather.PATH)
	var cols: Array = kinds.ids().map(func(k: StringName) -> String: return String(kinds.profile(k)["name"]))
	var local: Array = []
	for r: Dictionary in MapAtmosphereRules.shared().rules:
		local.append(String(kinds.profile(r["kind"])["name"]))
	var missing: Array = cols.filter(func(c: String) -> bool:
		return (header.is_empty() or not header[0].has(c)) and not local.has(c))
	TestFixtures.check(res, "region weather table has a weight column per ambient kind", missing.is_empty(), str(missing))
	var systems: MapWeatherSystems = MapWeatherSystems.load_default()
	var unknown: Array = systems.ids().filter(func(k: StringName) -> bool: return not kinds.has(k))
	TestFixtures.check(res, "system table loads and names only known kinds", systems.errors.is_empty()
		and systems.ids().size() >= 7 and unknown.is_empty(), "%s %s" % [systems.errors, unknown])
	var nations: Array = []
	for row: Dictionary in table.rows:
		if int(row["nation"]) > 0 and not nations.has(int(row["nation"])):
			nations.append(int(row["nation"]))
	TestFixtures.check(res, "every nation has a row", nations.size() == MapNations.COUNT, str(nations))
	if not MapTestFixtures.require_baked(res, "regions.json"):
		return
	var parsed: Variant = MapData.read_json(MapData.BAKED_DIR + "regions.json")
	var bare: Array = []
	for rec: Variant in (parsed as Dictionary).get("regions", []):
		var d: Dictionary = rec as Dictionary
		if table.region_rank(String(d.get("key", "")), String(d.get("category", ""))) == 0:
			bare.append(d.get("key", ""))
	TestFixtures.check(res, "every region is covered by its key or category", bare.is_empty(), str(bare))


static func _case_precedence(res: Dictionary) -> void:
	var t: MapRegionWeather = _table([{"Moisture": "0.5"}, {"Region": "forest", "Moisture": "0.8"},
		{"Nation": "Buern", "Temperature": "3"}, {"Region": "dark_wood", "Storm Rate": "0.9", "Fog": "4"},
		{"Region": "forest", "Season": "Winter", "Temperature": "-4"}])
	var r: Dictionary = t.row_for("dark_wood", "forest", 4, "winter", false)
	var fog: int = t.kind_ids.find(&"fog")
	TestFixtures.check(res, "key beats category beats nation beats global; blank cells fall through",
		is_equal_approx(r["moisture"], 0.8) and is_equal_approx(r["storm_rate"], 0.9) and is_equal_approx(r["temp"], -4.0)
		and is_equal_approx(r["wind"], 1.0) and r["weights"][fog] == 4.0 and r["weights"][0] == 0.0, str(r))
	var plain: Dictionary = t.row_for("other_wood", "forest", 4, "summer", false)
	TestFixtures.check(res, "a nation row applies where no season row does", is_equal_approx(plain["temp"], 3.0)
		and plain["weights"][0] == 1.0, str(plain))


static func _case_sea_warmth(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(8, 4, [{"Moisture": "0.4", "Wind": "0"}], 30.0, 30.0, 4)
	sim.climate.set_time(_at(SUMMER_DAY, 15))
	var sea: int = _cell(sim, 1, 2)
	var land: int = _cell(sim, 6, 2)
	TestFixtures.check(res, "sea warmth: storms suit the sea over dry land",
		sim.suit(&"thunderstorm", sea) > sim.suit(&"thunderstorm", land),
		"%.2f vs %.2f" % [sim.suit(&"thunderstorm", sea), sim.suit(&"thunderstorm", land)])
	sim.step = floori(_at(SUMMER_DAY, 14) / 60.0)
	var a: int = int(sim.add_system(&"thunderstorm", sim.climate.centre_of(sea), 100.0, 0.5)["id"])
	var b: int = int(sim.add_system(&"thunderstorm", sim.climate.centre_of(land), 100.0, 0.5)["id"])
	for k: int in 3:
		sim.step_once()
	var ia: float = float(_by_id(sim, a).get("i", 0.0))
	var ib: float = float(_by_id(sim, b).get("i", 0.0))
	TestFixtures.check(res, "sea warmth: a storm grows at sea and weakens over dry land", ia > 0.5 and ib < 0.5,
		"sea %.2f land %.2f" % [ia, ib])
	var wet: MapWeatherSim = _sim(8, 4, [{"Moisture": "0.95", "Wind": "0"}], 30.0, 30.0, 4)
	wet.step = sim.step - 3
	var c: int = int(wet.add_system(&"thunderstorm", wet.climate.centre_of(land), 100.0, 0.5)["id"])
	for k: int in 3:
		wet.step_once()
	var ic: float = float(_by_id(wet, c).get("i", 0.0))
	TestFixtures.check(res, "sea warmth: moist land holds a storm better than dry land", ic > ib, "%.2f vs %.2f" % [ic, ib])


static func _case_orographic(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(12, 3, [{"Moisture": "0.7"}], 45.0, 45.0)
	for y: int in 3:
		sim.climate.set_cell(6, y, 0.0, 14.0, "mountains")
	sim.climate.finish()
	sim.climate.set_time(_at(SUMMER_DAY, 12))
	var plain: int = _cell(sim, 3, 1)
	var ridge: int = _cell(sim, 6, 1)
	var lee: int = _cell(sim, 7, 1)
	var cl: MapClimate = sim.climate
	TestFixtures.check(res, "westerlies blow east at mid latitude", cl.wind(plain).x > 0.0, str(cl.wind(plain)))
	TestFixtures.check(res, "orographic lift on the windward slope, rain shadow in the lee",
		cl.oro(ridge) > 1.3 and cl.oro(lee) < 0.8, "ridge %.2f lee %.2f" % [cl.oro(ridge), cl.oro(lee)])
	TestFixtures.check(res, "the lee is drier and rains less than the windward slope",
		cl.moisture(lee) < cl.moisture(plain) and sim.suit(&"light_rain", ridge) > sim.suit(&"light_rain", lee),
		"moist %.2f/%.2f rain %.2f/%.2f" % [cl.moisture(plain), cl.moisture(lee), sim.suit(&"light_rain", ridge),
		sim.suit(&"light_rain", lee)])
	TestFixtures.check(res, "high ground is colder", cl.temperature(ridge) < cl.temperature(plain) - 5.0,
		"%.1f vs %.1f" % [cl.temperature(ridge), cl.temperature(plain)])


static func _case_temperature(res: Dictionary) -> void:
	var cold: MapWeatherSim = _sim(4, 4, [{"Moisture": "0.8", "Wind": "1.5"}], 70.0, 70.0)
	cold.step = floori(_at(WINTER_DAY, 2) / 60.0)
	var id: int = int(cold.add_system(&"light_rain", cold.climate.centre_of(_cell(cold, 2, 2)), 120.0, 0.6)["id"])
	cold.step_once()
	var first: StringName = _by_id(cold, id).get("kind", &"")
	cold.step_once()
	var second: StringName = _by_id(cold, id).get("kind", &"")
	var snowy: Array[StringName] = [&"snow", &"blizzard"]
	TestFixtures.check(res, "rain turns to the snow group below freezing",
		snowy.has(first) and snowy.has(second), "%s then %s at %.1f C wind %.2f" % [first, second,
		cold.climate.temperature(_cell(cold, 2, 2)), cold.wind_strength(_cell(cold, 2, 2))])
	var warm: MapWeatherSim = _sim(4, 4, [{"Moisture": "0.8"}], 30.0, 30.0)
	warm.step = floori(_at(SUMMER_DAY, 12) / 60.0)
	var sid: int = int(warm.add_system(&"snow", warm.climate.centre_of(_cell(warm, 2, 2)), 120.0, 0.6)["id"])
	warm.step_once()
	TestFixtures.check(res, "snow turns to the rain group above freezing",
		warm.systems_table.group_of(_by_id(warm, sid).get("kind", &"")) == &"rain", str(_by_id(warm, sid).get("kind", &"")))
	var grid: MapClimate = MapClimate.from_grids(2, 8, _table([{}]), 71.0, 22.0)
	grid.set_time(_at(SUMMER_DAY, 12))
	TestFixtures.check(res, "north is colder than south", grid.temperature(0) < grid.temperature(14) - 10.0,
		"%.1f vs %.1f" % [grid.temperature(0), grid.temperature(14)])


static func _hot_dry_sim() -> MapWeatherSim:
	var sim: MapWeatherSim = _sim(12, 6, [{"Moisture": "0.7", "Wind": "1.3", "Storm Rate": "1",
		"Storm Kinds": "Sandstorm, Light Rain, Thunderstorm"}, {"Region": "desert", "Temperature": "6", "Moisture": "0.08",
		"Wind": "1.5", "Sandstorm": "1"}], 25.0, 25.0)
	for y: int in 6:
		for x: int in 6:
			sim.climate.set_cell(x, y, 0.0, 3.0, "desert")
	sim.climate.finish()
	return sim


static func _case_sandstorm(res: Dictionary) -> void:
	var sim: MapWeatherSim = _hot_dry_sim()
	sim.start(_at(SUMMER_DAY, 0))
	var sand: int = 0
	var bad: Array = []
	var zone_bad: Array = []
	for k: int in 72:
		sim.step_once()
		for s: Dictionary in sim.spawned:
			if int(s["step"]) == sim.step and s["kind"] == &"sandstorm":
				sand += 1
				if float(s["temp"]) < MapWeatherSystems.HOT_C or float(s["moisture"]) > 0.3 or float(s["water"]) >= 0.5:
					bad.append(s)
		for z: int in sim.zones.size():
			var c: int = sim.zone_cell(z)
			if sim.ambient_kind(z) == &"sandstorm" and (sim.climate.categories[c] != "desert"
					or sim.climate.temperature(c) < MapWeatherSystems.HOT_C):
				zone_bad.append(z)
	TestFixtures.check(res, "sandstorms form only where hot, dry and on land", sand > 0 and bad.is_empty(),
		"%d spawned, bad %s" % [sand, bad])
	TestFixtures.check(res, "ambient sandstorm only over hot desert", zone_bad.is_empty(), str(zone_bad))
	var off: MapWeatherSim = _hot_dry_sim()
	off.step = floori(_at(SUMMER_DAY, 12) / 60.0)
	var id: int = int(off.add_system(&"sandstorm", off.climate.centre_of(_cell(off, 10, 3)), 120.0, 0.6)["id"])
	for k: int in off.phases.min_hours[MapWeatherSim.PHASE_MIDDLE] + 1:
		off.step_once()
	TestFixtures.check(res, "dust fades off the desert", float(_by_id(off, id).get("i", 0.0)) < 0.3,
		str(_by_id(off, id).get("i", 0.0)))


static func _case_seastorm(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(12, 6, [{"Moisture": "0.6", "Wind": "1.2", "Storm Rate": "1",
		"Storm Kinds": "Seastorm, Light Rain, Heavy Rain, Thunderstorm"}], 35.0, 35.0, 6)
	sim.start(_at(SUMMER_DAY, 0))
	var sea: int = 0
	var bad: Array = []
	for k: int in 168:
		sim.step_once()
		for s: Dictionary in sim.spawned:
			if int(s["step"]) == sim.step and s["kind"] == &"seastorm":
				sea += 1
				if float(s["water"]) < 0.5:
					bad.append(s)
	TestFixtures.check(res, "seastorms form only at sea", sea > 0 and bad.is_empty(), "%d spawned, bad %s" % [sea, bad])
	var land: MapWeatherSim = _sim(12, 6, [{"Moisture": "0.6", "Wind": "0"}], 35.0, 35.0, 6)
	land.step = floori(_at(SUMMER_DAY, 12) / 60.0)
	var id: int = int(land.add_system(&"seastorm", land.climate.centre_of(_cell(land, 9, 3)), 150.0, 0.7)["id"])
	land.step_once()
	var landed: StringName = _by_id(land, id).get("kind", &"")
	TestFixtures.check(res, "a seastorm reaching land becomes a rain group land kind",
		landed != &"seastorm" and land.systems_table.group_of(landed) == &"rain", str(landed))


static func _case_fronts(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(16, 4, [{"Moisture": "0.8"}], 45.0, 45.0)
	sim.step = floori(_at(SUMMER_DAY, 6) / 60.0)
	var start: Vector2 = sim.climate.centre_of(_cell(sim, 3, 2))
	var id: int = int(sim.add_system(&"light_rain", start, 120.0, 0.6)["id"])
	for k: int in 3:
		sim.step_once()
	var s: Dictionary = _by_id(sim, id)
	var now: Vector2 = Vector2(s.get("x", 0.0), s.get("y", 0.0))
	var here: Dictionary = sim.weather_at(now, sim.minute())
	TestFixtures.check(res, "a system rides the wind and carries its rain to the next place",
		now.x > start.x + 40.0 and sim.systems_table.group_of(s.get("kind", &"")) == &"rain" and here["system"] == id,
		"%s -> %s %s" % [start, now, here])
	var lead: Vector2 = sim.centre_at(s, sim.minute() + 30)
	TestFixtures.check(res, "centres move smoothly between steps", lead.is_equal_approx(now + Vector2(s["vx"], s["vy"]) * 0.5))
	var c: int = _cell(sim, 10, 2)
	var before: float = sim.spawn_score(&"heavy_rain", c)
	var wv: Vector2 = sim.climate.wind(c).normalized()
	sim.add_system(&"heavy_rain", sim.climate.centre_of(c) - wv * MapWeatherSim.UPWIND_PX, 150.0, 0.8)
	var after: float = sim.spawn_score(&"heavy_rain", c)
	TestFixtures.check(res, "a storm upwind raises the chance of the same weather rolling in", after > before,
		"%.2f -> %.2f" % [before, after])
	var flow: MapWeatherSim = _sim(24, 12, [{"Moisture": "0.7", "Fog": "1", "Windy": "1", "Light Rain": "1",
		"Ambient Chance": "0.15"}], 55.0, 45.0)
	flow.start(_at(SUMMER_DAY, 0))
	var changes: int = 0
	for k: int in 24:
		var last: PackedInt32Array = flow.zones.duplicate()
		flow.step_once()
		for z: int in last.size():
			changes += int(last[z] != flow.zones[z])
	var rate: float = changes / float(flow.zones.size() * 24)
	TestFixtures.check(res, "ambient weather persists rather than flickering", rate < 0.3, "%.0f%% changes per hour" % (rate * 100.0))


static func _case_season(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(4, 4, [{"Moisture": "0.8"}], 50.0, 50.0)
	var c: int = _cell(sim, 2, 2)
	sim.climate.set_time(_at(SUMMER_DAY, 3))
	var t_summer: float = sim.climate.temperature(c)
	var snow_summer: float = sim.suit(&"snow", c)
	sim.climate.set_time(_at(WINTER_DAY, 3))
	var t_winter: float = sim.climate.temperature(c)
	var snow_winter: float = sim.suit(&"snow", c)
	TestFixtures.check(res, "season: summer is warmer than winter", t_summer > t_winter + 10.0,
		"%.1f vs %.1f" % [t_summer, t_winter])
	TestFixtures.check(res, "season: the snow line comes south in winter", snow_winter > 0.0 and snow_summer == 0.0,
		"%.2f vs %.2f" % [snow_winter, snow_summer])
	var wind_winter: float = _day_wind(sim, c, WINTER_DAY)
	var wind_summer: float = _day_wind(sim, c, SUMMER_DAY)
	TestFixtures.check(res, "season: winter winds are stronger", wind_winter > wind_summer * 1.1,
		"%.3f vs %.3f" % [wind_winter, wind_summer])
	var table: MapRegionWeather = MapRegionWeather.load_default()
	var summer: Dictionary = table.row_for("", "plains", 0, "summer", false)
	var winter: Dictionary = table.row_for("", "plains", 0, "winter", false)
	TestFixtures.check(res, "season rows: more storms in summer than winter", summer["storm_rate"] > winter["storm_rate"],
		"%s vs %s" % [summer["storm_rate"], winter["storm_rate"]])
	var fog: int = table.kind_ids.find(&"fog")
	var foggier: Array = []
	for category: String in ["", "coast", "lake", "forest"]:
		var su: PackedFloat32Array = table.row_for("", category, 0, "summer", false)["weights"]
		var au: PackedFloat32Array = table.row_for("", category, 0, "autumn", false)["weights"]
		if au[fog] / _sum(au) <= su[fog] / _sum(su):
			foggier.append(category)
	TestFixtures.check(res, "season rows: autumn is foggier than summer", fog >= 0 and foggier.is_empty(), str(foggier))


#Mean wind strength at cell c over the 24 hours of day.
static func _day_wind(sim: MapWeatherSim, c: int, day: int) -> float:
	var t: float = 0.0
	for hr: int in 24:
		sim.climate.set_time(_at(day, hr))
		t += sim.climate.wind(c).length()
	return t / 24.0


static func _case_diurnal(res: Dictionary) -> void:
	var rules: MapAtmosphereRules = MapAtmosphereRules.shared()
	var meadow: Dictionary = rules.rules[rules.find("Meadow Fog")] if rules.find("Meadow Fog") >= 0 else {}
	var dawn: bool = not meadow.is_empty() and MapAtmosphereRules.in_window(meadow, "summer", 4.0)
	var dusk: bool = not meadow.is_empty() and MapAtmosphereRules.in_window(meadow, "summer", 18.0)
	TestFixtures.check(res, "diurnal: meadow fog forms before dawn, not at dusk", dawn and not dusk, "%s %s" % [dawn, dusk])
	var hot: MapWeatherSim = _sim(4, 4, [{"Moisture": "0.8"}], 30.0, 30.0)
	var c: int = _cell(hot, 2, 2)
	hot.climate.set_time(_at(SUMMER_DAY, 15))
	var ts_noon: float = hot.suit(&"thunderstorm", c)
	var t_noon: float = hot.climate.temperature(c)
	hot.climate.set_time(_at(SUMMER_DAY, 3))
	TestFixtures.check(res, "diurnal: storms build in the afternoon heat", ts_noon > hot.suit(&"thunderstorm", c)
		and t_noon > hot.climate.temperature(c), "%.2f vs %.2f" % [ts_noon, hot.suit(&"thunderstorm", c)])
	var dry: MapWeatherSim = _sim(4, 4, [{"Moisture": "0.2"}], 30.0, 30.0)
	dry.climate.set_time(_at(SUMMER_DAY, 13))
	var day: PackedFloat32Array = dry.ambient_weights(0)
	dry.climate.set_time(_at(SUMMER_DAY, 1))
	var night: PackedFloat32Array = dry.ambient_weights(0)
	TestFixtures.check(res, "diurnal: dry nights clear", night[0] / _sum(night) > day[0] / _sum(day),
		"%s vs %s" % [night, day])


static func _sum(a: PackedFloat32Array) -> float:
	var t: float = 0.0
	for v: float in a:
		t += v
	return maxf(t, 0.0001)


static func _busy_sim(world: int = MapWeatherSim.DEFAULT_SEED) -> MapWeatherSim:
	var cl: MapClimate = MapClimate.from_grids(24, 12, _table([{"Moisture": "0.7", "Storm Rate": "1", "Fog": "1",
		"Light Rain": "1", "Storm Kinds": "Light Rain, Heavy Rain, Thunderstorm, Seastorm, Snow, Blizzard, Fog"}]), 60.0, 30.0)
	for y: int in 12:
		for x: int in 10:
			cl.set_cell(x, y, 1.0, 0.0, "sea")
	cl.finish()
	return MapWeatherSim.create(cl, null, world)


static func _case_determinism(res: Dictionary) -> void:
	var m: int = _at(SUMMER_DAY, 0)
	var a: MapWeatherSim = _busy_sim()
	var b: MapWeatherSim = _busy_sim()
	a.start(m)
	b.start(m)
	TestFixtures.check(res, "determinism: the same start gives the same weather", a.to_dict() == b.to_dict())
	a.advance_to(m + 30 * 60)
	for k: int in 30:
		b.step_once()
	TestFixtures.check(res, "determinism: catch-up equals hour by hour", a.to_dict() == b.to_dict()
		and a.systems.size() > 0, "%d systems" % a.systems.size())
	var c: MapWeatherSim = _busy_sim()
	c.from_dict(a.to_dict())
	a.advance_to(m + 40 * 60)
	c.advance_to(m + 40 * 60)
	TestFixtures.check(res, "determinism: saved state continues identically", a.to_dict() == c.to_dict())
	var other: MapWeatherSim = _busy_sim(MapWeatherSim.DEFAULT_SEED + 1)
	other.start(m)
	other.advance_to(m + 40 * 60)
	TestFixtures.check(res, "determinism: another world seed gives other weather", other.to_dict() != a.to_dict())


static func _case_caps(res: Dictionary) -> void:
	var sim: MapWeatherSim = _busy_sim()
	var m: int = _at(SUMMER_DAY, 0)
	sim.start(m)
	var most: int = 0
	for k: int in 120:
		sim.step_once()
		most = maxi(most, sim.systems.size())
	TestFixtures.check(res, "system count stays within the cap", most <= MapWeatherSim.MAX_SYSTEMS and most > 0,
		"most %d" % most)
	var ran: int = sim.advance_to(sim.minute() + 500 * 60)
	TestFixtures.check(res, "hidden catch-up runs at most the step cap", ran == MapWeatherSim.CATCHUP_STEPS, str(ran))
	TestFixtures.check(res, "a past or current minute runs no step", sim.advance_to(sim.minute()) == 0
		and sim.advance_to(sim.minute() - 600) == 0)


static func _case_baked(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "region_id.res"):
		return
	var cl: MapClimate = MapClimate.from_baked()
	if cl == null:
		TestFixtures.check(res, "baked climate builds", false)
		return
	cl.set_time(_at(SUMMER_DAY, 15))
	var desert: int = cl.keys.find("abmar_desert")
	var ice: int = cl.keys.find("belameir_icefield")
	var sea: int = cl.keys.find("marric_sea")
	TestFixtures.check(res, "baked: the named regions are found", desert >= 0 and ice >= 0 and sea >= 0,
		"%d %d %d" % [desert, ice, sea])
	if desert < 0 or ice < 0 or sea < 0:
		return
	TestFixtures.check(res, "baked: the desert is hot and dry, the icefield cold, the sea wet",
		cl.temperature(desert) >= MapWeatherSystems.HOT_C and cl.moisture(desert) <= 0.3
		and cl.temperature(ice) < 5.0 and cl.water[sea] >= 0.5,
		"desert %.1f C %.2f, ice %.1f C" % [cl.temperature(desert), cl.moisture(desert), cl.temperature(ice)])
	var sim: MapWeatherSim = MapWeatherSim.create(cl)
	sim.start(_at(SUMMER_DAY, 0))
	var bad: Array = []
	for k: int in 48:
		sim.step_once()
		for s: Dictionary in sim.spawned:
			if int(s["step"]) != sim.step:
				continue
			if s["kind"] == &"sandstorm" and (float(s["temp"]) < MapWeatherSystems.HOT_C or float(s["moisture"]) > 0.3):
				bad.append(s)
			if s["kind"] == &"seastorm" and float(s["water"]) < 0.5:
				bad.append(s)
	TestFixtures.check(res, "baked: systems stay in the cap and form only where they may",
		sim.systems.size() <= MapWeatherSim.MAX_SYSTEMS and bad.is_empty(), "%d systems, bad %s" % [sim.systems.size(), bad])


static func _case_partly_cloudy(res: Dictionary) -> void:
	var table: MapRegionWeather = MapRegionWeather.load_default()
	var pc: int = table.kind_ids.find(&"partly_cloudy")
	var behind: Array = []
	for season: String in MapRegionWeather.SEASONS:
		var w: PackedFloat32Array = table.row_for("", "forest", 0, season, false)["weights"]
		for k: int in w.size():
			if pc < 0 or (k != pc and w[k] >= w[pc]):
				behind.append(season)
				break
	TestFixtures.check(res, "partly cloudy is the most common temperate day kind in every season", behind.is_empty(),
		str(behind))
	var kinds: MapWeatherKinds = MapWeatherKinds.shared()
	var cover: float = float(kinds.profile(&"partly_cloudy")["cloud"])
	var deck: int = MapAtmosphere.cloud_count(3, float(kinds.profile(&"overcast")["cloud"]))
	var some: int = MapAtmosphere.cloud_count(3, cover)
	TestFixtures.check(res, "partly cloudy keeps a bright ground under scattered clouds",
		kinds.profile(&"partly_cloudy")["grade"] == MapAtmosphere.IDENTITY_GRADE and some > 0 and some < deck,
		"%d of %d clouds" % [some, deck])


static func _case_storm_transition(res: Dictionary) -> void:
	var cl: MapClimate = MapClimate.from_grids(16, 8, _table([{"Moisture": "0.3", "Wind": "0"},
		{"Region": "forest", "Clear": "1", "Overcast": "0", "Light Rain": "4"},
		{"Region": "desert", "Clear": "9", "Overcast": "0", "Light Rain": "1"}]), 45.0, 45.0)
	for y: int in 8:
		for x: int in 16:
			cl.set_cell(x, y, 0.0, 0.0, "forest" if x < 4 else ("desert" if x >= 12 else "plains"))
	cl.finish()
	var sim: MapWeatherSim = MapWeatherSim.create(cl)
	sim.step = floori(_at(SUMMER_DAY, 12) / 60.0)
	cl.set_time(sim.minute())
	var wet_c: int = _cell(sim, 1, 1)
	var dry_c: int = _cell(sim, 14, 1)
	var stay: Dictionary = sim.add_system(&"light_rain", cl.centre_of(wet_c), 60.0, 0.6)
	var dried: Dictionary = sim.add_system(&"light_rain", cl.centre_of(dry_c), 60.0, 0.6)
	dried["home"] = stay["home"]
	var soaked: Dictionary = sim.add_system(&"light_rain", cl.centre_of(_cell(sim, 2, 6)), 60.0, 0.6)
	soaked["home"] = float(cl.row(dry_c)["precip_share"])
	TestFixtures.check(res, "a storm drying out where the place is drier than its home and holding where it is wetter",
		sim.drying(dried, dry_c) > 0.0 and sim.drying(stay, wet_c) == 0.0 and sim.drying(soaked, wet_c) < 0.0,
		"%.2f %.2f %.2f" % [sim.drying(dried, dry_c), sim.drying(stay, wet_c), sim.drying(soaked, wet_c)])
	var fade: Array = [dried, stay, soaked].map(func(d: Dictionary) -> float:
		return sim.phase_weights(d)[MapWeatherSim.PHASE_FADE])
	TestFixtures.check(res, "a storm crossing into a drier region fades sooner and into a wetter one lasts longer",
		fade[0] > fade[1] and fade[1] > fade[2], str(fade))


#Long run over one region type filling a map sized grid: {measured, expected, partly} as 0..1 shares of zone hours.
static func _share_run(table: MapRegionWeather, category: String, nation: String, lat: float, wet: float) -> Dictionary:
	var cols: int = ceili(MapConst.IMG_W / float(MapClimate.CELL_PX))
	var rows: int = ceili(MapConst.IMG_H / float(MapClimate.CELL_PX))
	var cl: MapClimate = MapClimate.from_grids(cols, rows, table, lat + 1.0, lat - 1.0)
	var nation_id: int = MapAmbienceTable.nation_id(nation)
	for y: int in rows:
		for x: int in cols:
			cl.set_cell(x, y, wet, 0.0, category, "", nation_id)
	cl.finish()
	var sim: MapWeatherSim = MapWeatherSim.create(cl)
	var pc: int = table.kind_ids.find(&"partly_cloudy")
	var got: float = 0.0
	var want: float = 0.0
	var partly: float = 0.0
	var n: int = 0
	for day: int in SHARE_DAYS:
		sim.start(_at(day, 0))
		for k: int in SHARE_HOURS:
			sim.step_once()
			for z: int in sim.zones.size():
				var c: int = sim.zone_cell(z)
				var kind: int = table.kind_ids.find(sim.weather_at(cl.centre_of(c))["kind"])
				got += table.precip[kind]
				partly += int(kind == pc)
				want += float(cl.row(c)["precip_share"])
				n += 1
	return {"measured": got / n, "expected": want / n, "partly": partly / n}


static func _case_precip_shares(res: Dictionary) -> void:
	var table: MapRegionWeather = MapRegionWeather.load_default()
	var off: Array = []
	var out_band: Array = []
	var report: Array = []
	var partly: float = 0.0
	for t: Array in SHARE_TYPES:
		var r: Dictionary = _share_run(table, t[0], t[1], t[2], t[3])
		var name: String = "%s %s" % [t[1], t[0]] if not String(t[1]).is_empty() else String(t[0])
		report.append("%s %.1f/%.1f" % [name, r["measured"] * 100.0, r["expected"] * 100.0])
		if absf(r["measured"] - r["expected"]) > (float(t[6]) if t.size() > 6 else SHARE_TOL):
			off.append(name)
		if r["expected"] < t[4] or r["expected"] > t[5]:
			out_band.append(name)
		if t[0] == "forest" and String(t[1]).is_empty():
			partly = r["partly"]
	TestFixtures.check(res, "each region type's table rain and snow share sits in its climate band", out_band.is_empty(),
		"%s; %s" % [out_band, report])
	TestFixtures.check(res, "long run rain and snow share lands within 3 points of the region's table share, taiga 6",
		off.is_empty(), "%s; %s" % [off, report])
	TestFixtures.check(res, "partly cloudy turns up in a temperate long run", partly > 0.15, "%.0f%%" % (partly * 100.0))
	var winter: PackedFloat32Array = table.row_for("", "taiga", 0, "winter", false)["weights"]
	var snow: float = winter[table.kind_ids.find(&"snow")] + winter[table.kind_ids.find(&"blizzard")]
	var rain: float = winter[table.kind_ids.find(&"light_rain")] + winter[table.kind_ids.find(&"heavy_rain")]
	TestFixtures.check(res, "taiga winters fall as snow", snow > 0.0 and rain == 0.0, "%.0f snow, %.0f rain" % [snow, rain])
