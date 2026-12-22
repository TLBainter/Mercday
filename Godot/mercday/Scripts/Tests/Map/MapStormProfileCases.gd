class_name MapStormProfileCases extends RefCounted
#Storm eye profile and kind mix: the profile shape, the flash cut, the 0 C band, dust over dry desert, the liquid and
#frozen ladders, a continuous mix across two overlapping storms, and the share bake cost on the baked climate.

const RAIN_SLOTS: Array[int] = [MapStormKindMix.K_LIGHT, MapStormKindMix.K_HEAVY, MapStormKindMix.K_THUNDER,
	MapStormKindMix.K_SEA]
const SNOW_SLOTS: Array[int] = [MapStormKindMix.K_SNOW, MapStormKindMix.K_BLIZZARD]
#Largest change of any mix value over one STEP_PX step along a line through two overlapping storms.
const STEP_PX: float = 0.25
const STEP_TOL: float = 0.1
const BAKE_MS: float = 2.0
#Timed rounds over the hours on one climate, run until the mean of each hour's fastest reading is under BAKE_MS or
#BAKE_ROUNDS rounds have run.
const BAKE_ROUNDS: int = 40
const BAKE_HOURS: int = 6
#Cells baked and smoothed cells evaluated per hour of the share bake check on the baked map.
const BAKE_CELLS: int = 2210
const BAKE_SMOOTHED: int = 594


static func run(res: Dictionary) -> void:
	_case_profile(res)
	_case_flash(res)
	_case_freezing_band(res)
	_case_desert(res)
	_case_ladders(res)
	_case_overlap(res)
	_case_bake_cost(res)


static func _case_profile(res: Dictionary) -> void:
	var flat: bool = true
	for k: int in 13:
		flat = flat and is_equal_approx(MapWeatherSim.profile(MapWeatherSim.EYE * k / 12.0), 1.0)
	var mono: bool = true
	var last: float = 1.0
	for k: int in 241:
		var f: float = MapWeatherSim.profile(k / 200.0)
		mono = mono and f <= last + 1e-6 and f >= 0.0
		last = f
	TestFixtures.check(res, "eye profile is 1 inside 0.12 radii, 0 at the radius and never rises outward",
		flat and is_zero_approx(MapWeatherSim.profile(1.0)) and is_zero_approx(MapWeatherSim.profile(1.3)) and mono
		and MapWeatherSim.profile(0.5) > 0.0 and MapWeatherSim.profile(0.5) < 1.0, "f(0.5) %.3f" % MapWeatherSim.profile(0.5))
	var back: float = MapWeatherSim.profile(MapWeatherSim.profile_reach(0.4))
	TestFixtures.check(res, "profile_reach inverts the profile", absf(back - 0.4) < 0.001, "%.4f" % back)


static func _case_flash(res: Dictionary) -> void:
	var beyond: bool = true
	for d: float in [0.6, 0.65, 0.8, 1.0, 1.2]:
		beyond = beyond and MapStormKindMix.flash_shape(1.0, d) < 1e-6
	var mix: MapStormKindMix = MapWeatherSimTests._sim(4, 4, [{}], 45.0, 45.0).climate.kind_mix()
	mix.begin()
	mix.add(MapStormKindMix.CORE_PRECIP, 1.0, 1.0, 1.0, 0.65)
	mix.resolve()
	var far: float = mix.flash
	mix.begin()
	mix.add(MapStormKindMix.CORE_PRECIP, 1.0, 1.0, 1.0, 0.0)
	mix.resolve()
	TestFixtures.check(res, "flash is 0 beyond 0.6 radii and full at a strong eye", beyond and far == 0.0
		and is_equal_approx(mix.flash, 1.0) and MapStormKindMix.flash_shape(0.4, 0.0) == 0.0,
		"far %.3f eye %.3f" % [far, mix.flash])


static func _rain_snow(mix: MapStormKindMix) -> Vector2:
	var out: Vector2 = Vector2.ZERO
	for k: int in RAIN_SLOTS:
		out.x += mix.weights[k]
	for k: int in SNOW_SLOTS:
		out.y += mix.weights[k]
	return out


#A tall grid across the 0 C line: a rain core shows rain alone well above 0 C, snow alone well below and both where the
#cell sits in the band.
static func _case_freezing_band(res: Dictionary) -> void:
	var cl: MapClimate = MapClimate.from_grids(2, 48, MapWeatherSimTests._table([{}]), 85.0, 0.0)
	cl.finish()
	cl.set_time(MapWeatherSimTests._at(MapWeatherSimTests.WINTER_DAY, 12))
	var mix: MapStormKindMix = cl.kind_mix()
	var warm_ok: bool = true
	var cold_ok: bool = true
	var warm: int = 0
	var cold: int = 0
	var both: int = 0
	var rows: Array[String] = []
	for y: int in cl.h:
		var c: int = y * cl.w
		var t: float = cl.temperature(c)
		mix.sample(cl.centre_of(c))
		mix.begin()
		mix.add(MapStormKindMix.CORE_PRECIP, 0.6, 0.6, 0.1, 0.0)
		mix.resolve()
		var rs: Vector2 = _rain_snow(mix)
		if t > 4.0:
			warm += 1
			warm_ok = warm_ok and rs.y < 0.01 and rs.x > 0.5
		elif t < -3.0:
			cold += 1
			cold_ok = cold_ok and rs.x < 0.01 and rs.y > 0.5
		elif rs.x > 0.1 and rs.y > 0.1:
			both += 1
			rows.append("%.1f C rain %.2f snow %.2f" % [t, rs.x, rs.y])
	TestFixtures.check(res, "0 C band: rain on the warm side, snow on the cold side, both inside the band",
		warm > 0 and cold > 0 and both > 0 and warm_ok and cold_ok,
		"warm %d cold %d both %d %s" % [warm, cold, both, rows])


#A rain core and a dust core over hot desert under 0.3 moisture show Sandstorm or Dust Haze.
static func _case_desert(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._hot_dry_sim()
	sim.climate.set_time(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 12))
	var mix: MapStormKindMix = sim.climate.kind_mix()
	var got: Array = []
	var dry: bool = true
	for c: int in [MapWeatherSimTests._cell(sim, 1, 1), MapWeatherSimTests._cell(sim, 2, 3), MapWeatherSimTests._cell(sim, 3, 4)]:
		dry = dry and sim.climate.moisture(c) < 0.3
		for core: int in [MapStormKindMix.CORE_PRECIP, MapStormKindMix.CORE_DUST]:
			for st: float in [0.3, 0.8]:
				mix.sample(sim.climate.centre_of(c))
				mix.begin()
				mix.add(core, st, st, 0.1, 0.0)
				mix.resolve()
				got.append(mix.top_kind())
	var ok: bool = got.all(func(k: StringName) -> bool: return k == &"sandstorm" or k == &"dust_haze")
	TestFixtures.check(res, "rain and dust cores over desert under 0.3 moisture show Sandstorm or Dust Haze", dry and ok,
		str(got))


static func _top_at(mix: MapStormKindMix, shares: Array, st: float, charge: float) -> StringName:
	for k: int in MapStormKindMix.SHARES:
		mix.at[k] = shares[k]
	mix.begin()
	mix.add(MapStormKindMix.CORE_PRECIP, st, st, charge, 0.0)
	mix.resolve()
	return mix.top_kind()


#Shares are frozen, dust, sea, warm, wind, forest.
static func _case_ladders(res: Dictionary) -> void:
	var mix: MapStormKindMix = MapWeatherSimTests._sim(4, 4, [{}], 45.0, 45.0).climate.kind_mix()
	var got: Array = [_top_at(mix, [0, 0, 1, 1, 1, 0], 0.8, 0.6), _top_at(mix, [0, 0, 0, 1, 1, 0], 0.8, 0.6),
		_top_at(mix, [0, 0, 0, 0, 1, 0], 0.8, 0.6), _top_at(mix, [0, 0, 0, 0, 0, 0], 0.2, 0.1),
		_top_at(mix, [1, 0, 0, 0, 1, 0], 0.8, 0.6), _top_at(mix, [1, 0, 0, 0, 0, 0], 0.8, 0.6),
		_top_at(mix, [0, 0, 0, 0, 0, 0], 0.05, 0.1)]
	TestFixtures.check(res, "ladders: windy sea seastorm, warm land thunderstorm, cool heavy rain, weak light rain, "
		+ "windy frozen blizzard, calm frozen snow, faint overcast", got == [&"seastorm", &"thunderstorm", &"heavy_rain",
		&"light_rain", &"blizzard", &"snow", &"overcast"], str(got))


#A light rain storm and a thunderstorm overlapping by half a radius: along the line through both centres no mix value
#jumps; kind weights count as shown weight, faded in over the first SYSTEM_WINS of cloud strength.
static func _case_overlap(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(16, 6, [{"Moisture": "0.8"}], 45.0, 45.0)
	sim.step = floori(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 12) / 60.0)
	sim.climate.set_time(sim.minute())
	var y: float = 3.0 * MapClimate.CELL_PX
	sim.add_system(&"light_rain", Vector2(380.0, y), 120.0, 0.6)
	sim.add_system(&"thunderstorm", Vector2(560.0, y), 120.0, 0.8)
	var mix: MapStormKindMix = sim.climate.kind_mix()
	var prev: PackedFloat32Array = PackedFloat32Array()
	var worst: float = 0.0
	var at_x: float = 0.0
	var x: float = 200.0
	while x <= 740.0:
		sim.mix_at(Vector2(x, y))
		var now: PackedFloat32Array = mix.weights.duplicate()
		var shown: float = smoothstep(0.0, MapWeatherSim.SYSTEM_WINS, mix.s_c)
		for k: int in now.size():
			now[k] *= shown
		now.append(mix.s)
		now.append(mix.s_c)
		now.append(mix.flash)
		if prev.size() == now.size():
			for k: int in now.size():
				if absf(now[k] - prev[k]) > worst:
					worst = absf(now[k] - prev[k])
					at_x = x
		prev = now
		x += STEP_PX
	TestFixtures.check(res, "the mix stays continuous across two overlapping storms", worst < STEP_TOL,
		"largest step %.4f at x %.2f" % [worst, at_x])


#Shares read after an hour change on the baked climate at every kind mix lattice point of a world field build, as if
#storms covered the whole map; the cells under them bake on first read. Each round times BAKE_HOURS hours on one
#climate (every set_time leaves all cells cold); rounds stop once the mean of each hour's fastest reading is under
#BAKE_MS, or after BAKE_ROUNDS rounds.
static func _case_bake_cost(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "region_id.res"):
		return
	var cl: MapClimate = MapClimate.from_baked()
	if cl == null:
		TestFixtures.check(res, "baked climate builds for the share bake", false)
		return
	var mix: MapStormKindMix = cl.kind_mix()
	mix.prepare()
	var box: Rect2 = Rect2(Vector2.ZERO, Vector2(cl.w, cl.h) * MapClimate.CELL_PX)
	var cell: float = box.size.x / MapWeatherField.GRID
	var pts: PackedVector2Array = PackedVector2Array()
	for b: int in MapWeatherField.LATTICE:
		for a: int in MapWeatherField.LATTICE:
			pts.append(box.position + Vector2(2 * a + 0.5, 2 * b + 0.5) * cell)
	var fastest: PackedFloat32Array = PackedFloat32Array()
	fastest.resize(BAKE_HOURS)
	fastest.fill(INF)
	var slowest: float = 0.0
	var baked: PackedInt32Array = PackedInt32Array()
	var smoothed: PackedInt32Array = PackedInt32Array()
	var mean: float = INF
	var rounds: int = 0
	while rounds < BAKE_ROUNDS and mean >= BAKE_MS:
		rounds += 1
		for hour: int in BAKE_HOURS:
			cl.set_time(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, hour))
			for c: int in cl.w * cl.h:
				cl.temperature(c)
				cl.moisture(c)
				cl.wind(c)
			MapStormKindMix.reset_counts()
			var t0: int = Time.get_ticks_usec()
			for p: Vector2 in pts:
				mix.sample(p)
			var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
			baked.append(MapStormKindMix.baked_cells)
			smoothed.append(MapStormKindMix.smoothed_cells)
			fastest[hour] = minf(fastest[hour], ms)
			slowest = maxf(slowest, ms)
		mean = 0.0
		for hour: int in BAKE_HOURS:
			mean += fastest[hour]
		mean /= BAKE_HOURS
	print("STORMSHARES\tpoints %d\trounds %d\tbake_mean_fastest_ms %.3f\tbake_max_fastest_ms %.3f\tbake_max_ms %.3f"
		% [pts.size(), rounds, mean, _top(fastest), slowest])
	print("STORMSHARES_COUNTS\tbaked %s\tsmoothed %s" % [_spread(baked), _spread(smoothed)])
	TestFixtures.check(res, "every hour of the share bake bakes %d cells and smooths %d" % [BAKE_CELLS, BAKE_SMOOTHED],
		_all_equal(baked, BAKE_CELLS) and _all_equal(smoothed, BAKE_SMOOTHED),
		"baked %s, smoothed %s over %d hours" % [_spread(baked), _spread(smoothed), baked.size()])
	TestFixtures.check(res, "share reads of a world field build stay under 2 ms per hour", mean < BAKE_MS,
		"%.3f ms mean of the fastest of %d rounds per hour over %d points" % [mean, rounds, pts.size()])


static func _all_equal(v: PackedInt32Array, want: int) -> bool:
	for x: int in v:
		if x != want:
			return false
	return not v.is_empty()


#Smallest to largest of v as "a..b", or "a" when all are equal.
static func _spread(v: PackedInt32Array) -> String:
	if v.is_empty():
		return "none"
	var lo: int = v[0]
	var hi: int = v[0]
	for x: int in v:
		lo = mini(lo, x)
		hi = maxi(hi, x)
	return str(lo) if lo == hi else "%d..%d" % [lo, hi]


static func _top(v: PackedFloat32Array) -> float:
	var out: float = 0.0
	for x: float in v:
		out = maxf(out, x)
	return out
