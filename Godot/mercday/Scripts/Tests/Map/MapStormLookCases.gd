class_name MapStormLookCases extends RefCounted
#Storm looks in the weather field: the eye peak of one storm in the field cells with a WEATHERVIEW eye row and a dump
#of the centre row, a continuous point look across two overlapping storms, and the field cost at 0 and 24 storms.

const STEP_PX: float = 0.25
const STEP_TOL: float = 0.05
const COST_RUNS: int = 8
const COST_STORMS: int = 24


static func run(res: Dictionary) -> void:
	_case_eye_peak(res)
	_case_overlap(res)
	_case_cost(res)


static func _sim(cols: int, rows: int) -> MapWeatherSim:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(cols, rows, [{"Moisture": "0.8"}], 45.0, 45.0)
	sim.step = floori(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 12) / 60.0)
	sim.climate.set_time(sim.minute())
	return sim


#One round heavy storm centred on the field box: the rain and cloud peak sit in the cells within the eye.
static func _case_eye_peak(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(16, 16)
	var c: Vector2 = Vector2(8.0, 8.0) * MapClimate.CELL_PX
	var r: float = 240.0
	var sys: Dictionary = sim.add_system(&"thunderstorm", c, r, 0.9)
	sys["shape"] = Vector3(1.0, 0.0, (sys["shape"] as Vector3).z)
	var box: Rect2 = Rect2(c - Vector2(r, r) * 1.3, Vector2(r, r) * 2.6)
	var vals: PackedVector4Array = MapWeatherField.grid_values(sim, box, sim.minute(), 1.0)
	sim.systems.clear()
	var bare: PackedVector4Array = MapWeatherField.grid_values(sim, box, sim.minute(), 1.0)
	var out_d: float = MapWeatherSim.SKIRT / (1.0 - MapWeatherSim.EDGE_RAG) + 0.02
	var g: int = MapWeatherField.GRID
	var peak: float = 0.0
	var peak_d: float = 0.0
	var eye_low: float = 1.0
	var edge_hi: float = 0.0
	for y: int in g:
		for x: int in g:
			var v: Vector4 = vals[y * g + x]
			var d: float = MapWeatherField.cell_centre(box, x, y).distance_to(c) / r
			if v.x > peak:
				peak = v.x
				peak_d = d
			if d <= MapWeatherSim.EYE:
				eye_low = minf(eye_low, v.x)
			elif d >= out_d:
				edge_hi = maxf(edge_hi, absf(v.x - bare[y * g + x].x))
	var row: PackedStringArray = PackedStringArray()
	for x: int in g:
		row.append("%.2f" % vals[(g / 2) * g + x].x)
	print("WEATHERVIEW\teye\tpeak_rain %.3f\tpeak_d %.3f\teye_low %.3f\tedge_hi %.3f" % [peak, peak_d, eye_low, edge_hi])
	print("WEATHERVIEW\tcells\train\t" + " ".join(row))
	TestFixtures.check(res, "field cells peak inside the eye and match the bare zone look past the ragged skirt",
		peak > 0.3 and peak_d <= MapWeatherSim.EYE + 0.06 and eye_low > peak - 0.02 and edge_hi < 0.001,
		"peak %.3f at %.3f eye low %.3f edge %.3f" % [peak, peak_d, eye_low, edge_hi])


static func _look_row(pl: Dictionary) -> PackedFloat32Array:
	var look: Dictionary = pl["look"]
	var fog: Vector4 = look["fog"]
	var grade: Vector4 = look["grade"]
	return PackedFloat32Array([float(look["rain"]), float(look["snow"]), float(look["cloud"]), float(look["dust"]),
		fog.w, grade.x, grade.y, grade.z, grade.w, float(pl["w"])])


#Two storms overlapping by half a radius: no point look value jumps along the line through both centres.
static func _case_overlap(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(16, 6)
	var y: float = 3.0 * MapClimate.CELL_PX
	sim.add_system(&"light_rain", Vector2(380.0, y), 120.0, 0.6)
	sim.add_system(&"thunderstorm", Vector2(560.0, y), 120.0, 0.8)
	var prev: PackedFloat32Array = PackedFloat32Array()
	var worst: float = 0.0
	var at_x: float = 0.0
	var zones: Dictionary = {}
	var x: float = 200.0
	while x <= 740.0:
		var now: PackedFloat32Array = _look_row(MapWeatherField.point_look(sim, Vector2(x, y), sim.minute(), zones))
		if prev.size() == now.size():
			for k: int in now.size():
				if absf(now[k] - prev[k]) > worst:
					worst = absf(now[k] - prev[k])
					at_x = x
		prev = now
		x += STEP_PX
	TestFixtures.check(res, "the point look stays continuous across two overlapping storms", worst < STEP_TOL,
		"largest step %.4f at x %.2f" % [worst, at_x])


#Field build ms over a box with no storm and with COST_STORMS storms spread over it.
static func _case_cost(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(24, 24)
	var box: Rect2 = Rect2(Vector2(128.0, 128.0), Vector2(1280.0, 1280.0))
	var none: float = _field_ms(sim, box)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	for k: int in COST_STORMS:
		sim.add_system([&"light_rain", &"thunderstorm", &"snow", &"heavy_rain"][k % 4],
			box.position + Vector2(rng.randf(), rng.randf()) * box.size, rng.randf_range(80.0, 220.0), rng.randf_range(0.4, 1.0))
	var full: float = _field_ms(sim, box)
	print("STORMFIELD\tstorms 0 ms %.3f\tstorms %d ms %.3f\tadded_ms %.3f" % [none, sim.systems.size(), full, full - none])
	TestFixtures.check(res, "field build runs with %d storms" % COST_STORMS, sim.systems.size() == COST_STORMS and full > 0.0,
		"%d systems" % sim.systems.size())


static func _field_ms(sim: MapWeatherSim, box: Rect2) -> float:
	MapWeatherField.grid_values(sim, box, sim.minute(), 1.0)
	var t0: int = Time.get_ticks_usec()
	for k: int in COST_RUNS:
		MapWeatherField.grid_values(sim, box, sim.minute(), 1.0)
	return (Time.get_ticks_usec() - t0) / 1000.0 / COST_RUNS
