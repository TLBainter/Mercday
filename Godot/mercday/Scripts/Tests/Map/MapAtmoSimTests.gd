class_name MapAtmoSimTests extends RefCounted
#Atmosphere patch layer: the rules table loads, meadow fog keeps its night window and clears by mid morning, haar rises
#off the sea edge and backs off as it fades, kept out areas stay clear, pollen keeps to open land, land only patches stay
#off the sea, precip stands on the lifted ground, storms clear patches, the patch cap holds, dust
#haze fills Kathaya in winter, rainforest mist keeps to derived rainforest cells, runs repeat by seed and round trip,
#every ground hugging draw rides the nation lift while sky layers stay level, and each ground hugging row has its own
#mist look (MapAtmoLookCases).
#Run: godot --headless --path . -- --map-atmo-sim-tests

const SUMMER_DAY: int = 120
const WINTER_DAY: int = 290
const CALM_ROW: Dictionary = {"Overcast": "0", "Wind": "0.2", "Temperature": "15", "Moisture": "0.8"}
const STEP_LIMIT_MS: float = 1.0
const PATCH_LIMIT_MS: float = 0.2


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_table(res)
	_case_meadow(res)
	_case_haar(res)
	_case_kept_out(res)
	_case_pollen_where(res)
	_case_land_only(res)
	_case_storm(res)
	_case_cap(res)
	_case_dust_haze(res)
	_case_rainforest(res)
	_case_repeat(res)
	_case_perf(res)
	_case_lift(res)
	MapAtmoLookCases.run(res)
	return TestFixtures.summarize(res, "MAP ATMO SIM")


#Every ground hugging draw rides the nation lift as the terrain does; sky layers stay level.
static func _case_lift(res: Dictionary) -> void:
	var sh: String = "res://Scripts/Map/Shaders/"
	MapTestFixtures.shader_calls(res, "fog sheets stand on the lifted ground; clouds keep base_y",
		sh + "map_weather_common.gdshaderinc", ["follow_ground ? weather_ground_y(img) + ground_lift(img) : base_y"])
	MapTestFixtures.shader_calls(res, "the Cyfrolaef canopy rides the hover lift", sh + "map_cyf_canopy.gdshader",
		["float lf = cyf_lift_at(v_img);", "w.y += lf;", "VERTEX.y += lf - planet_drop(w.xz);"])
	MapTestFixtures.shader_calls(res, "Cyfrolaef puffs stand on the lifted block ground",
		sh + "map_cyf_puff.gdshader", ["cyf_ground_at(v_img).y", "cyf_block_y(img)"])
	MapTestFixtures.shader_calls(res, "Cyfrolaef tendrils stand on the lifted block ground",
		sh + "map_cyf_tendril.gdshader", ["cyf_block_y(v_img)"])
	MapTestFixtures.shader_calls(res, "heat shimmer finds its ground from the drawn depth, so it follows the lift",
		sh + "map_weather_shimmer.gdshader", ["depth_tex", "INV_VIEW_MATRIX", "land_at(img)"])
	MapTestFixtures.shader_calls(res, "heat shimmer reads the land under the unbent depth point",
		sh + "map_weather_shimmer.gdshader", ["planet_unplace((INV_VIEW_MATRIX"])
	MapTestFixtures.shader_calls(res, "clouds read the scene behind them at the unbent depth point",
		sh + "map_cloud.gdshader", ["planet_unplace((INV_VIEW_MATRIX"])
	MapTestFixtures.shader_calls(res, "cloud masses and curtains bend with the world per vertex",
		sh + "map_weather_mass.gdshader", ["planet_place(wv) - wv"])
	var level: PackedStringArray = PackedStringArray()
	for f: String in ["map_cloud.gdshader", "map_weather_mass.gdshader", "map_weather_flash.gdshader"]:
		if FileAccess.get_file_as_string(sh + f).contains("ground_lift("):
			level.append(f)
	TestFixtures.check(res, "clouds, cloud masses and the lightning flash never read the ground lift", level.is_empty(),
		", ".join(level))
	var pools: String = FileAccess.get_file_as_string("res://Scripts/Map/View/MapWeatherPools.gd")
	TestFixtures.check(res, "only the fog sheets follow the ground among the quad pools",
		pools.count("\"follow_ground\", true") == 1, str(pools.count("\"follow_ground\", true")))


static func _at(day: int, hour: int) -> int:
	return (day * 24 + hour) * 60


#Sim over a cols x rows grid of one land category, sea_cols sea columns on the west edge, optional nation id.
static func _sim(cols: int, rows: int, overs: Array, lat_n: float, lat_s: float, cat: String, sea_cols: int = 0,
		nation: int = 0, rules: MapAtmosphereRules = null) -> MapWeatherSim:
	var cl: MapClimate = MapClimate.from_grids(cols, rows, MapWeatherSimTests._table(overs), lat_n, lat_s)
	for y: int in rows:
		for x: int in cols:
			if x < sea_cols:
				cl.set_cell(x, y, 1.0, 0.0, "sea", "", nation)
			else:
				cl.set_cell(x, y, 0.0, 1.0, cat, "", nation)
	cl.finish()
	var sim: MapWeatherSim = MapWeatherSim.create(cl)
	if rules != null:
		sim.atmo = MapAtmoSim.create(sim, rules)
	return sim


#One rule row over the MapAtmospheres columns; blank columns take the table defaults.
static func _rules(over: Dictionary) -> MapAtmosphereRules:
	var d: Dictionary = {"Name": "Test Fog", "Kind": "Fog", "Draw": "Field", "Where": "any", "Season": "Any", "Hours": "",
		"Needs": "", "Chance": "1", "Motion": "Still", "Speed": "0", "Reach": "0", "Radius Min": "200", "Radius Max": "200",
		"Peak": "0.8", "Grow H": "1", "Hold Min": "48", "Hold Max": "48", "Fade H": "2", "Clears": "", "_row": 2}
	d.merge(over, true)
	var rows: Array[Dictionary] = [d]
	return MapAtmosphereRules.from_rows(rows, MapWeatherKinds.shared())


#Runs sim hour by hour over days from day0; calls look(sim) after each hour.
static func _run(sim: MapWeatherSim, day0: int, days: int, look: Callable) -> void:
	sim.start(_at(day0, 0))
	for k: int in days * 24:
		sim.advance_to(_at(day0, 0) + (k + 1) * 60)
		look.call(sim)


static func _case_table(res: Dictionary) -> void:
	var t: MapAtmosphereRules = MapAtmosphereRules.shared()
	var bad: Array = []
	for r: Dictionary in t.rules:
		if not MapWeatherKinds.shared().ids().has(r["kind"]):
			bad.append(r["name"])
	TestFixtures.check(res, "the atmosphere rules table loads clean with a known kind on every row",
		t.errors.is_empty() and t.count() == 16 and bad.is_empty(), "%s %d %s" % [str(t.errors), t.count(), str(bad)])
	var b: MapAtmosphereRules = _rules({"Hours": "x-y", "Needs": "soggy"})
	var said: String = " ".join(b.errors)
	TestFixtures.check(res, "a row with a bad hour span and an unknown need reports both", said.contains("Hours")
		and said.contains("soggy"), said)


static func _case_meadow(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(16, 12, [CALM_ROW], 46.0, 44.0, "plains")
	var ri: int = sim.atmo.table.find("Meadow Fog")
	var seen: Dictionary = {}
	var births: Array = []
	var late: Array = []
	_run(sim, SUMMER_DAY, 20, func(s: MapWeatherSim) -> void:
		var h: int = int(s.climate.hour)
		for p: Dictionary in s.atmo.patches:
			if int(p["rule"]) != ri:
				continue
			if not seen.has(p["id"]):
				seen[p["id"]] = true
				births.append(h)
			if h >= 10 and float(p["i"]) > 0.0:
				late.append(h))
	var off: Array = births.filter(func(h: int) -> bool: return h < 2 or h > 6)
	TestFixtures.check(res, "meadow fog is born only between 02 and 06", births.size() > 0 and off.is_empty(),
		"%d births, off window %s" % [births.size(), str(off)])
	TestFixtures.check(res, "meadow fog is gone by 10", late.is_empty(), str(late.slice(0, 8)))


static func _case_haar(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(16, 12, [{"Overcast": "0", "Wind": "0.2", "Temperature": "20", "Moisture": "0.8"}],
		46.0, 44.0, "plains", 6)
	var ri: int = sim.atmo.table.find("Haar")
	var cl: MapClimate = sim.climate
	var seen: Dictionary = {}
	var bad: Array = []
	var fades: Array = [0, 0]
	_run(sim, SUMMER_DAY, 20, func(s: MapWeatherSim) -> void:
		for p: Dictionary in s.atmo.patches:
			if int(p["rule"]) != ri:
				continue
			if not seen.has(p["id"]):
				seen[p["id"]] = true
				var c: int = cl.cell_at(Vector2(p["x"], p["y"]))
				if not cl.is_sea(c) or cl.coast[c] > MapAtmoSim.SHORE_CELLS:
					bad.append(c)
			if int(p["phase"]) == MapAtmoSim.FADE and float(p["vx"]) != 0.0:
				fades[0] += 1
				if float(p["vx"]) < 0.0:
					fades[1] += 1)
	TestFixtures.check(res, "haar is born on sea cells by the shore", seen.size() > 0 and bad.is_empty(),
		"%d born, %d off shore" % [seen.size(), bad.size()])
	TestFixtures.check(res, "fading haar backs off toward the sea", fades[0] > 0 and fades[1] == fades[0],
		"%d of %d fading moves seaward" % [fades[1], fades[0]])


static func _case_kept_out(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(16, 12, [CALM_ROW], 46.0, 44.0, "plains", 0, 0, _rules({}))
	var a: MapAtmoSim = sim.atmo
	a.mist_areas.append({"centre": Vector2(512.0, 384.0), "radii": Vector2(2000.0, 2000.0)})
	a.bake()
	var n: int = 0
	_run(sim, SUMMER_DAY, 2, func(s: MapWeatherSim) -> void: n += s.atmo.patches.size())
	TestFixtures.check(res, "no patch is born inside a fixed mist area", n == 0 and a.eligible(0).is_empty(), str(n))
	a.mist_areas.clear()
	a.use_cyfrolaef = true
	var box: Rect2 = MapCyfrolaefTable.bbox()
	TestFixtures.check(res, "a patch over the Cyfrolaef box is blocked and one far from it is not",
		a.blocked(box.get_center(), 300.0) and not a.blocked(box.position - Vector2(2000.0, 2000.0), 300.0), str(box))
	a.use_cyfrolaef = false
	a.bake()
	_run(sim, SUMMER_DAY, 1, func(_s: MapWeatherSim) -> void: pass)
	TestFixtures.check(res, "the same rule fills the grid once the area is gone", a.patches.size() > 0,
		str(a.patches.size()))


static func _case_pollen_where(res: Dictionary) -> void:
	var t: MapAtmosphereRules = MapAtmosphereRules.shared()
	var ri: int = t.find("Pollen")
	var where: PackedStringArray = t.rules[ri]["where"] if ri >= 0 else PackedStringArray()
	var wooded: Array = Array(where).filter(func(w: String) -> bool:
		for bad: String in ["forest", "wood", "pine", "taiga", "boreal", "jungle", "rainforest"]:
			if w.contains(bad):
				return true
		return false)
	TestFixtures.check(res, "pollen keeps to open flowering land and names no woodland", ri >= 0 and where.has("meadow")
		and where.has("grassland") and where.has("plains") and wooded.is_empty(), str(where))


static func _case_land_only(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(16, 12, [CALM_ROW], 46.0, 44.0, "plains", 6, 0, _rules({"Where": "plains, town"}))
	var a: MapAtmoSim = sim.atmo
	var cl: MapClimate = sim.climate
	var cells: PackedInt32Array = a.eligible(0)
	var wet: Array = []
	for k: int in range(1, cells.size(), 2):
		if cl.is_sea(cells[k]):
			wet.append(cells[k])
	TestFixtures.check(res, "a land only rule takes no sea birth cell", MapAtmoSim.land_only(a.table.rules[0])
		and cells.size() > 0 and wet.is_empty(), "%d pairs, sea %s" % [cells.size() / 2, str(wet)])
	var born_wet: Array = []
	_run(sim, SUMMER_DAY, 2, func(s: MapWeatherSim) -> void:
		for p: Dictionary in s.atmo.patches:
			if cl.is_sea(cl.cell_at(Vector2(p["x"], p["y"]))):
				born_wet.append(p["id"]))
	TestFixtures.check(res, "land only patches never sit over sea", a.patches.size() > 0 and born_wet.is_empty(),
		"%d patches, over sea %s" % [a.patches.size(), str(born_wet.slice(0, 8))])
	var sea_at: Vector2 = cl.centre_of(0)
	var land_at: Vector2 = cl.centre_of(cl.w - 1 + cl.w * 6)
	TestFixtures.check(res, "a land only patch fits deep inland and not over sea", not a.fits_land(a.table.rules[0],
		sea_at, 200.0) and a.fits_land(a.table.rules[0], land_at, 100.0) and a.land_share(sea_at, 100.0) < 0.5)
	var wet_sim: MapWeatherSim = _sim(16, 12, [CALM_ROW], 46.0, 44.0, "plains", 6, 0, _rules({"Where": "sea"}))
	var sea_cells: PackedInt32Array = wet_sim.atmo.eligible(0)
	TestFixtures.check(res, "a sea rule still takes sea birth cells", not MapAtmoSim.land_only(wet_sim.atmo.table.rules[0])
		and sea_cells.size() > 0 and wet_sim.climate.is_sea(sea_cells[1]), str(sea_cells.size()))
	var precip: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_weather_precip.gdshaderinc")
	TestFixtures.check(res, "rain, snow, dust and pollen columns stand on the lifted ground",
		precip.contains("level_top_y(level)) + ground_lift(img)"))


static func _case_storm(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(16, 12, [CALM_ROW], 46.0, 44.0, "plains", 0, 0, _rules({"Chance": "0",
		"Clears": "storm"}))
	sim.start(_at(SUMMER_DAY, 0))
	var p: Dictionary = sim.atmo.spawn_at(0, Vector2(512.0, 384.0), 200.0)
	var far: Dictionary = sim.atmo.spawn_at(0, Vector2(60.0, 60.0), 50.0)
	sim.atmo.step_once()
	var held: bool = int(p["phase"]) != MapAtmoSim.FADE
	sim.add_system(&"heavy_rain", Vector2(512.0, 384.0), 300.0, 1.0)
	sim.step_once()
	TestFixtures.check(res, "a storm over a patch turns it to fade", held and int(p["phase"]) == MapAtmoSim.FADE,
		MapAtmoSim.phase_name(p))
	TestFixtures.check(res, "a patch outside the storm holds", int(far["phase"]) != MapAtmoSim.FADE,
		MapAtmoSim.phase_name(far))


static func _case_cap(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(64, 16, [CALM_ROW], 46.0, 44.0, "plains", 0, 0, _rules({"Radius Min": "20",
		"Radius Max": "20"}))
	var most: Array = [0]
	_run(sim, SUMMER_DAY, 1, func(s: MapWeatherSim) -> void: most[0] = maxi(most[0], s.atmo.patches.size()))
	TestFixtures.check(res, "live patches never pass the cap", most[0] == MapAtmoSim.MAX_PATCHES,
		"%d of %d zones" % [most[0], sim.zones.size()])


static func _case_dust_haze(res: Dictionary) -> void:
	var kathaya: int = MapAmbienceTable.nation_id("Kathaya")
	var dry: Dictionary = {"Overcast": "0", "Wind": "0.4", "Temperature": "12", "Moisture": "0.2"}
	var counts: Array = []
	for day: int in [WINTER_DAY, SUMMER_DAY]:
		var sim: MapWeatherSim = _sim(16, 12, [dry], 40.0, 38.0, "plains", 0, kathaya)
		var ri: int = sim.atmo.table.find("Dust Haze")
		var n: Array = [0]
		_run(sim, day, 30, func(s: MapWeatherSim) -> void:
			for p: Dictionary in s.atmo.patches:
				if int(p["rule"]) == ri:
					n[0] += 1)
		counts.append(n[0])
	TestFixtures.check(res, "dust haze fills Kathaya in winter and not in summer",
		kathaya > 0 and counts[0] > 0 and counts[1] == 0, "nation %d, patch hours %s" % [kathaya, str(counts)])


static func _case_rainforest(res: Dictionary) -> void:
	var wet: Dictionary = {"Overcast": "0", "Wind": "0.2", "Temperature": "27", "Moisture": "0.9"}
	var hot: MapWeatherSim = _sim(16, 12, [wet], 4.0, 2.0, "forest", 5)
	var cold: MapWeatherSim = _sim(16, 12, [{"Temperature": "5", "Moisture": "0.9"}], 60.0, 58.0, "forest", 5)
	var land: int = 2 * hot.climate.w + 8
	TestFixtures.check(res, "hot wet forest is rainforest by climate and cold forest is not",
		hot.atmo.rainforest_at(land) and not cold.atmo.rainforest_at(land))
	var counts: Array = []
	for sim: MapWeatherSim in [hot, cold]:
		var ri: int = sim.atmo.table.find("Coastal Mist")
		var n: Array = [0, 0]
		_run(sim, SUMMER_DAY, 10, func(s: MapWeatherSim) -> void:
			for p: Dictionary in s.atmo.patches:
				if int(p["rule"]) == ri and int(p["age"]) == 0:
					n[0] += 1
					if not s.atmo.rainforest_at(s.climate.cell_at(Vector2(p["x"], p["y"]))):
						n[1] += 1)
		counts.append(n)
	TestFixtures.check(res, "coastal mist is born on derived rainforest cells only",
		counts[0][0] > 0 and counts[0][1] == 0 and counts[1][0] == 0, str(counts))
	var cl: MapClimate = hot.climate
	var pairs: PackedInt32Array = hot.atmo._eligible[hot.atmo.table.find("Coastal Mist")]
	var off: Array = []
	for e: int in pairs.size() / 2:
		var best: int = MapClimate.COAST_FAR
		for q: int in cl.count():
			if hot.zone_of(q) == pairs[e * 2] and not cl.is_sea(q):
				best = mini(best, cl.coast[q])
		if cl.coast[pairs[e * 2 + 1]] != best:
			off.append("zone %d coast %d of %d" % [pairs[e * 2], cl.coast[pairs[e * 2 + 1]], best])
	TestFixtures.check(res, "coastal mist births sit on the zone's land cell nearest the sea", pairs.size() > 0
		and off.is_empty(), str(off))


static func _case_repeat(res: Dictionary) -> void:
	var rules: MapAtmosphereRules = _rules({"Chance": "0.3", "Hold Min": "2", "Hold Max": "6"})
	var a: MapWeatherSim = _sim(16, 12, [CALM_ROW], 46.0, 44.0, "plains", 4, 0, rules)
	var b: MapWeatherSim = _sim(16, 12, [CALM_ROW], 46.0, 44.0, "plains", 4, 0, rules)
	_run(a, SUMMER_DAY, 3, func(_s: MapWeatherSim) -> void: pass)
	_run(b, SUMMER_DAY, 3, func(_s: MapWeatherSim) -> void: pass)
	var da: Dictionary = a.atmo.to_dict()
	TestFixtures.check(res, "two runs from one seed leave the same patches", (da["patches"] as Array).size() > 0
		and str(da) == str(b.atmo.to_dict()), str((da["patches"] as Array).size()))
	var c: MapWeatherSim = _sim(16, 12, [CALM_ROW], 46.0, 44.0, "plains", 4, 0, rules)
	c.from_dict(a.to_dict())
	TestFixtures.check(res, "the patch layer round trips through to_dict", str(c.atmo.to_dict()) == str(da))
	var end: int = a.minute() + 12 * 60
	a.advance_to(end)
	c.advance_to(end)
	TestFixtures.check(res, "a restored run carries on as the original", str(c.atmo.to_dict()) == str(a.atmo.to_dict()))


static func _case_perf(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "region_id.res"):
		return
	var cl: MapClimate = MapClimate.from_baked()
	if cl == null:
		TestFixtures.check(res, "baked climate builds", false)
		return
	var sim: MapWeatherSim = MapWeatherSim.create(cl)
	sim.start(_at(SUMMER_DAY, 0))
	var spent: int = 0
	var most: int = 0
	var hours: int = 96
	for k: int in hours:
		sim.step_once()
		var t0: int = Time.get_ticks_usec()
		sim.atmo.step_once()
		spent += Time.get_ticks_usec() - t0
		most = maxi(most, sim.atmo.patches.size())
	var step_ms: float = spent / 1000.0 / hours
	TestFixtures.check(res, "atmosphere step stays under 1 ms per hour on the baked map", step_ms < STEP_LIMIT_MS,
		"%.3f ms, %d patches at most" % [step_ms, most])
	var box: Rect2 = Rect2(Vector2.ZERO, Vector2(cl.w, cl.h) * MapClimate.CELL_PX)
	var keep: Array[Dictionary] = sim.atmo.patches.duplicate()
	var none: Array[Dictionary] = []
	var reps: int = 40
	var spent_with: int = 0
	var spent_bare: int = 0
	MapWeatherField.grid_values(sim, box, sim.minute(), 1.0)
	for k: int in reps:
		sim.atmo.patches = keep
		var t1: int = Time.get_ticks_usec()
		MapWeatherField.grid_values(sim, box, sim.minute(), 1.0)
		spent_with += Time.get_ticks_usec() - t1
		sim.atmo.patches = none
		var t2: int = Time.get_ticks_usec()
		MapWeatherField.grid_values(sim, box, sim.minute(), 1.0)
		spent_bare += Time.get_ticks_usec() - t2
	sim.atmo.patches = keep
	var with_ms: float = spent_with / 1000.0 / reps
	var bare_ms: float = spent_bare / 1000.0 / reps
	TestFixtures.check(res, "the patch layer adds under 0.2 ms to a field build", with_ms - bare_ms < PATCH_LIMIT_MS,
		"%.3f ms with %d patches, %.3f ms bare" % [with_ms, keep.size(), bare_ms])
