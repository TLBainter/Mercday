class_name MapStormMergeCases extends RefCounted
#Storm interaction, merge, split, caps and campaign seeding over the weather sim: any two cores merge, a near pair
#pulls closer and orbits before it merges, both split rules and their skips at the storm and quadrant caps, a full size
#soak at a fast entry rate holding the caps with merges, splits and overflow fades, seeding over many world seeds, no
#seeding without the request, and the pair check cost at the storm cap. Run from --map-weather-sim-tests.

const SOAK_STEPS: int = 5000
#Entry hazard base hours of the cap soak, low so the storm and quadrant caps are reached.
const SOAK_G_BASE: float = 0.5
const SEED_WORLDS: int = 50
const PAIR_US_MAX: float = 100.0
const PAIR_ROUNDS: int = 400
const STEP_ROUNDS: int = 48


static func run(res: Dictionary) -> void:
	_case_merge(res)
	_case_interaction(res)
	_case_mass_split(res)
	_case_ridge_split(res)
	_case_split_caps(res)
	_case_overflow(res)
	_case_soak(res)
	_case_seed(res)
	_case_no_seed(res)
	_case_cost(res)


#Tuning with the sheet values except the given keys.
static func _tuned(over: Dictionary) -> MapStormTuning:
	var rows: Array[Dictionary] = []
	for key: String in over:
		rows.append({"Key": key, "Value": str(over[key])})
	var t: MapStormTuning = MapStormTuning.from_rows(rows)
	for key: String in MapStormTuning.shared().params:
		if not over.has(key):
			t.params[key] = MapStormTuning.shared().params[key]
	return t


static func _flat_sim(cols: int = 12, rows: int = 6) -> MapWeatherSim:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(cols, rows, [{"Moisture": "0.8", "Wind": "0"}], 45.0, 30.0)
	sim.step = floori(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 14) / 60.0)
	sim.climate.set_time(sim.step * MapWeatherSim.STEP_MINUTES)
	sim.tally = {}
	return sim


static func _dist(a: Dictionary, b: Dictionary) -> float:
	return Vector2(a["x"], a["y"]).distance_to(Vector2(b["x"], b["y"]))


static func _case_merge(res: Dictionary) -> void:
	var sim: MapWeatherSim = _flat_sim()
	var at: Vector2 = sim.climate.centre_of(MapWeatherSimTests._cell(sim, 4, 3))
	var rain: Dictionary = sim.add_system(&"thunderstorm", at, 150.0, 0.9)
	var snow: Dictionary = sim.add_system(&"snow", at + Vector2(60.0, 0.0), 120.0, 0.5)
	rain["charge"] = 0.8
	snow["charge"] = 0.0
	var ma: float = float(rain["mass"])
	var mb: float = float(snow["mass"])
	var want_i: float = minf(1.0, 0.9 + MapWeatherSim.MERGE_KEEP * 0.5)
	var top: float = float(sim.systems_table.record(&"thunderstorm")["radius"].y)
	var want_r: float = minf(MapWeatherSim.MERGE_GROWTH * sqrt(150.0 * 150.0 + 120.0 * 120.0),
		MapWeatherSim.MERGE_RADIUS_CAP * top)
	sim.merge_systems()
	var m: Dictionary = sim.systems[0] if sim.systems.size() == 1 else {}
	TestFixtures.check(res, "storms of any two cores merge into one in Heighten with the larger mass core",
		not m.is_empty() and m["core"] == &"thunderstorm" and int(m["phase"]) == MapWeatherSim.PHASE_HEIGHTEN
		and int(m["phase_age"]) == 0 and is_equal_approx(float(m["i"]), want_i)
		and is_equal_approx(float(m["r"]), want_r), str(m))
	var want_c: float = 0.8 * ma / (ma + mb)
	TestFixtures.check(res, "a merge weights charge by mass and counts in the tally", not m.is_empty()
		and absf(float(m["charge"]) - want_c) < 0.001 and int(sim.tally.get("merge", 0)) == 1,
		"charge %.3f want %.3f" % [float(m.get("charge", -1.0)), want_c])
	var big: MapWeatherSim = _flat_sim()
	big.add_system(&"thunderstorm", at, 300.0, 1.0)
	big.add_system(&"thunderstorm", at + Vector2(10.0, 0.0), 300.0, 1.0)
	big.merge_systems()
	TestFixtures.check(res, "a merged radius holds at %.0f core Radius Max" % MapWeatherSim.MERGE_RADIUS_CAP,
		big.systems.size() == 1 and is_equal_approx(float(big.systems[0]["r"]), MapWeatherSim.MERGE_RADIUS_CAP * top),
		str(big.systems[0]["r"]) if big.systems.size() == 1 else str(big.systems.size()))


static func _case_interaction(res: Dictionary) -> void:
	var sim: MapWeatherSim = _flat_sim()
	var at: Vector2 = sim.climate.centre_of(MapWeatherSimTests._cell(sim, 4, 3))
	var a: Dictionary = sim.add_system(&"heavy_rain", at, 120.0, 0.9)
	var b: Dictionary = sim.add_system(&"light_rain", at + Vector2(240.0, 0.0), 100.0, 0.4)
	var before: float = _dist(a, b)
	var a0: Vector2 = Vector2(a["x"], a["y"])
	var b0: Vector2 = Vector2(b["x"], b["y"])
	sim.interact()
	sim.merge_systems()
	var after: float = _dist(a, b) if sim.systems.size() == 2 else -1.0
	var a_moved: float = a0.distance_to(Vector2(a["x"], a["y"]))
	var b_moved: float = b0.distance_to(Vector2(b["x"], b["y"]))
	TestFixtures.check(res, "a pair within interaction reach pulls closer before it merges",
		sim.systems.size() == 2 and after < before and after > 0.6 * 220.0 and a_moved < b_moved,
		"%.1f to %.1f px, moved %.2f and %.2f" % [before, after, a_moved, b_moved])
	var turn: float = (b0 - a0).cross(Vector2(b["x"], b["y"]) - Vector2(a["x"], a["y"]))
	TestFixtures.check(res, "an interacting pair orbits counterclockwise on the map", turn < 0.0, "%.2f" % turn)
	var far: MapWeatherSim = _flat_sim()
	var c: Dictionary = far.add_system(&"heavy_rain", at, 100.0, 0.9)
	var d: Dictionary = far.add_system(&"heavy_rain", at + Vector2(320.0, 0.0), 100.0, 0.9)
	far.interact()
	TestFixtures.check(res, "storms beyond interaction reach do not move", is_equal_approx(_dist(c, d), 320.0),
		"%.2f" % _dist(c, d))
	var join: MapWeatherSim = _flat_sim()
	var e: Dictionary = join.add_system(&"heavy_rain", at, 120.0, 0.9)
	var f: Dictionary = join.add_system(&"light_rain", at + Vector2(180.0, 0.0), 100.0, 0.4)
	var steps: int = 0
	while join.systems.size() == 2 and steps < 200:
		join.interact()
		join.merge_systems()
		steps += 1
	TestFixtures.check(res, "an interacting pair left alone merges", join.systems.size() == 1,
		"%d steps, %d systems" % [steps, join.systems.size()])


#A storm over Split Mass in Middle at the given place.
static func _heavy(sim: MapWeatherSim, at: Vector2) -> Dictionary:
	var top: float = float(sim.systems_table.record(&"heavy_rain")["radius"].y)
	var s: Dictionary = sim.add_system(&"heavy_rain", at, top * 1.5, 1.0)
	s["phase"] = MapWeatherSim.PHASE_MIDDLE
	s["vx"] = 20.0
	return s


static func _case_mass_split(res: Dictionary) -> void:
	var sim: MapWeatherSim = _flat_sim()
	sim.tuning = _tuned({"Mass Split": 1.0})
	var at: Vector2 = sim.climate.centre_of(MapWeatherSimTests._cell(sim, 4, 1))
	var s: Dictionary = _heavy(sim, at)
	var r: float = float(s["r"])
	sim.split_systems()
	var child: Dictionary = sim.systems[1] if sim.systems.size() == 2 else {}
	TestFixtures.check(res, "a heavy Middle storm sheds a Start child half its size on its south flank and fades",
		not child.is_empty() and int(child["phase"]) == MapWeatherSim.PHASE_START
		and int(s["phase"]) == MapWeatherSim.PHASE_FADE and is_equal_approx(float(child["r"]), r * 0.5)
		and is_equal_approx(float(child["y"]) - float(s["y"]), r * 0.5) and int(child["id"]) != int(s["id"])
		and int(sim.tally.get("split", 0)) == 1, str(child))
	sim.merge_systems()
	TestFixtures.check(res, "a Start child does not merge back into the storm that shed it", sim.systems.size() == 2
		and int(s["phase"]) == MapWeatherSim.PHASE_FADE, "%d storms" % sim.systems.size())
	if not child.is_empty():
		child["phase"] = MapWeatherSim.PHASE_MIDDLE
	sim.merge_systems()
	TestFixtures.check(res, "a split child past Start does not merge back before it parts from the storm that shed it",
		sim.systems.size() == 2 and not bool(child.get("parted", true)), "%d storms" % sim.systems.size())
	var light: MapWeatherSim = _flat_sim()
	light.tuning = _tuned({"Mass Split": 1.0})
	var small: Dictionary = light.add_system(&"heavy_rain", at, 150.0, 1.0)
	small["vx"] = 20.0
	light.split_systems()
	TestFixtures.check(res, "a storm at or under Split Mass does not shed", light.systems.size() == 1,
		"mass %.2f" % float(small["mass"]))


static func _case_ridge_split(res: Dictionary) -> void:
	var cl: MapClimate = MapClimate.from_grids(12, 6, MapWeatherSimTests._table([{"Moisture": "0.8", "Wind": "0"}]),
		45.0, 30.0)
	for y: int in 6:
		for x: int in range(6, 12):
			cl.set_cell(x, y, 0.0, 7.0)
	cl.finish()
	var sim: MapWeatherSim = MapWeatherSim.create(cl)
	sim.tuning = _tuned({"Ridge Split": 1.0})
	sim.tally = {}
	var at: Vector2 = cl.centre_of(MapWeatherSimTests._cell(sim, 4, 3))
	var s: Dictionary = sim.add_system(&"heavy_rain", at, 150.0, 0.8)
	s["phase"] = MapWeatherSim.PHASE_START
	s["vx"] = 20.0
	sim.split_systems()
	var twin: Dictionary = sim.systems[1] if sim.systems.size() == 2 else {}
	var gap: float = absf(float(twin.get("steer", 0.0)) - float(s["steer"]))
	TestFixtures.check(res, "a storm crossing a ridge parts into two halves either side of its track",
		not twin.is_empty() and is_equal_approx(float(twin["r"]), 150.0 * MapWeatherSim.SPLIT_SHRINK)
		and is_equal_approx(float(s["r"]), 150.0 * MapWeatherSim.SPLIT_SHRINK)
		and absf(float(twin["y"]) - float(s["y"])) > 100.0 and is_equal_approx(gap, sim.tuning.num("Split Steer")),
		str(twin))
	var flat: MapWeatherSim = _flat_sim()
	flat.tuning = _tuned({"Ridge Split": 1.0})
	var f: Dictionary = flat.add_system(&"heavy_rain", at, 150.0, 0.8)
	f["phase"] = MapWeatherSim.PHASE_START
	f["vx"] = 20.0
	flat.split_systems()
	TestFixtures.check(res, "a storm on flat ground does not part", flat.systems.size() == 1)


static func _case_split_caps(res: Dictionary) -> void:
	var sim: MapWeatherSim = _flat_sim(89, 47)
	sim.tuning = _tuned({"Mass Split": 1.0})
	var size: Vector2 = Vector2(sim.climate.w, sim.climate.h) * MapClimate.CELL_PX
	var at: Vector2 = Vector2(size.x * 0.25, size.y * 0.25)
	_heavy(sim, at)
	var k: int = 0
	while sim.systems.size() < MapWeatherSim.MAX_SYSTEMS:
		sim.add_system(&"light_rain", Vector2(size.x * (0.55 + 0.02 * (k % 20)), size.y * (0.1 + 0.4 * (k / 20))), 60.0,
			0.3)
		k += 1
	sim.split_systems()
	TestFixtures.check(res, "a split skips at the storm cap", sim.systems.size() == MapWeatherSim.MAX_SYSTEMS,
		str(sim.systems.size()))
	var full: MapWeatherSim = _flat_sim(89, 47)
	full.tuning = _tuned({"Mass Split": 1.0})
	var parent: Dictionary = _heavy(full, at)
	var child_q: int = full.quadrant_of(at + Vector2(0.0, float(parent["r"]) * 0.5))
	for j: int in int(full.tuning.num("Quadrant Cap")) - 1:
		full.add_system(&"light_rain", Vector2(size.x * (0.05 + 0.05 * j), size.y * 0.1), 60.0, 0.3)
	full.split_systems()
	TestFixtures.check(res, "a split skips when the child's quadrant is full",
		full.quadrant_counts()[child_q] == int(full.tuning.num("Quadrant Cap")) and full.systems.size() == 6
		and int(parent["phase"]) == MapWeatherSim.PHASE_MIDDLE, "%s" % full.quadrant_counts())


static func _case_overflow(res: Dictionary) -> void:
	var sim: MapWeatherSim = _flat_sim(89, 47)
	var size: Vector2 = Vector2(sim.climate.w, sim.climate.h) * MapClimate.CELL_PX
	var small: Dictionary = {}
	for j: int in 7:
		var s: Dictionary = sim.add_system(&"heavy_rain", Vector2(size.x * (0.05 + 0.06 * j), size.y * 0.2),
			80.0 + 20.0 * j, 0.7)
		if j == 0:
			small = s
	sim.call("_overflow")
	var crowded: Array = sim.systems.filter(func(s: Dictionary) -> bool: return s["crowd"])
	TestFixtures.check(res, "a 7th storm in a quadrant crowds out the smallest mass one into Fade",
		crowded.size() == 1 and crowded[0] == small and int(small["phase"]) == MapWeatherSim.PHASE_FADE
		and int(sim.tally.get("overflow", 0)) == 1, str(crowded.size()))
	var c: int = sim.climate.cell_at(Vector2(small["x"], small["y"]))
	var f: Vector3 = sim.phase_inputs(small, c)
	small["crowd"] = false
	var g: Vector3 = sim.phase_inputs(small, c)
	TestFixtures.check(res, "a crowded storm rolls with no feed and End times Overflow End",
		f.x == 0.0 and is_equal_approx(f.z, g.z * sim.tuning.num("Overflow End")), "%s vs %s" % [f, g])
	small["crowd"] = true
	sim.systems.erase(sim.systems[6])
	sim.call("_overflow")
	TestFixtures.check(res, "the crowd mark lifts once the quadrant is back at the cap", not small["crowd"])


static func _case_soak(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapStormEntryCases._storm_sim(MapStormWindCases.MAP_COLS, MapStormWindCases.MAP_ROWS)
	sim.tuning = _tuned({"G Base": SOAK_G_BASE})
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.WINTER_DAY, 0))
	var size: Vector2 = Vector2(sim.climate.w, sim.climate.h) * MapClimate.CELL_PX
	var qcap: int = int(sim.tuning.num("Quadrant Cap"))
	var most: int = 0
	var over_steps: int = 0
	var run: int = 0
	var longest: int = 0
	var bad: Array[String] = []
	var interior: Array[String] = []
	var seen: Dictionary = {}
	for s: Dictionary in sim.systems:
		seen[int(s["id"])] = true
	for k: int in SOAK_STEPS:
		var splits: int = int(sim.tally["split"])
		sim.step_once()
		most = maxi(most, sim.systems.size())
		var born_inside: int = 0
		for s: Dictionary in sim.systems:
			var id: int = int(s["id"])
			if not seen.has(id):
				seen[id] = true
				born_inside += int(Rect2(Vector2.ZERO, size).has_point(Vector2(s["x"], s["y"])))
		if born_inside > int(sim.tally["split"]) - splits and interior.size() < 5:
			interior.append("step %d: %d inside" % [sim.step, born_inside])
		var counts: PackedInt32Array = sim.quadrant_counts()
		var over: bool = false
		for q: int in 4:
			if counts[q] <= qcap:
				continue
			over = true
			var crowd: int = 0
			for s: Dictionary in sim.systems:
				if sim.quadrant_of(Vector2(s["x"], s["y"])) == q and s["crowd"] \
						and int(s["phase"]) >= MapWeatherSim.PHASE_FADE:
					crowd += 1
			if crowd != counts[q] - qcap and bad.size() < 5:
				bad.append("step %d q%d: %d storms, %d crowded" % [sim.step, q, counts[q], crowd])
		over_steps += int(over)
		run = run + 1 if over else 0
		longest = maxi(longest, run)
	var t: Dictionary = sim.tally
	TestFixtures.check(res, "full size soak: never over %d storms" % MapWeatherSim.MAX_SYSTEMS,
		most <= MapWeatherSim.MAX_SYSTEMS, "most %d" % most)
	TestFixtures.check(res, "full size soak: a quadrant over the cap always has its excess crowded into Fade",
		bad.is_empty(), "%s; %d steps over, longest %d" % [bad, over_steps, longest])
	TestFixtures.check(res, "full size soak: merges, splits and overflow fades each happen",
		int(t["merge"]) > 0 and int(t["split"]) > 0 and int(t["overflow"]) > 0, "%s, most %d" % [t, most])
	TestFixtures.check(res, "full size soak: a storm is born inside the map only as a split child", interior.is_empty(),
		str(interior))


static func _case_seed(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapStormEntryCases._storm_sim(MapStormWindCases.MAP_COLS, MapStormWindCases.MAP_ROWS)
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 6))
	var per_q: int = int(sim.tuning.num("Seed Per Quadrant"))
	var gap: float = sim.tuning.num("Seed Gap")
	var bad: Array[String] = []
	var counts: Dictionary = {}
	for w: int in SEED_WORLDS:
		sim.world_seed = 9100 + w
		sim.systems.clear()
		var n: int = sim.seed_storms()
		counts[n] = int(counts.get(n, 0)) + 1
		var why: String = ""
		if n < int(sim.tuning.num("Seed Min")) or n > int(sim.tuning.num("Seed Max")) or n != sim.systems.size():
			why = "count %d" % n
		var q: PackedInt32Array = sim.quadrant_counts()
		for v: int in q:
			if v > per_q:
				why = "quadrants %s" % q
		for a: int in n:
			var sa: Dictionary = sim.systems[a]
			var phase: int = int(sa["phase"])
			if phase != MapWeatherSim.PHASE_MIDDLE and phase != MapWeatherSim.PHASE_HEIGHTEN:
				why = "phase %d" % phase
			var c: int = sim.climate.cell_at(Vector2(sa["x"], sa["y"]))
			if sim.spawn_score(sa["core"], c) < MapWeatherSim.SPAWN_MIN_SUIT or sa["entry"] != "":
				why = "suit %.2f" % sim.spawn_score(sa["core"], c)
			for b: int in range(a + 1, n):
				var sb: Dictionary = sim.systems[b]
				var top: float = maxf(float(sim.core_record(sa)["radius"].y), float(sim.core_record(sb)["radius"].y))
				if _dist(sa, sb) < gap * top:
					why = "gap %.0f under %.0f" % [_dist(sa, sb), gap * top]
		if not why.is_empty() and bad.size() < 5:
			bad.append("world %d %s" % [sim.world_seed, why])
	TestFixtures.check(res, "a new campaign seeds 3 to 5 storms, spaced and at most 2 per quadrant, over %d worlds"
		% SEED_WORLDS, bad.is_empty(), "%s; counts %s" % [bad, counts])


static func _case_no_seed(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapStormEntryCases._storm_sim(MapStormWindCases.MAP_COLS, MapStormWindCases.MAP_ROWS)
	var m: int = MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 6)
	sim.start(m)
	var plain: int = int(sim.tally["seed"])
	var placed: int = 0
	for s: Dictionary in sim.systems:
		placed += int(s["entry"] == "")
	sim.start(m, true)
	var seeded: int = int(sim.tally["seed"])
	TestFixtures.check(res, "a start without the seed request seeds no storm, a requested one seeds 3 to 5",
		plain == 0 and placed == 0 and seeded >= 3 and seeded <= 5, "plain %d placed %d seeded %d" % [plain, placed, seeded])


static func _case_cost(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapStormEntryCases._storm_sim(MapStormWindCases.MAP_COLS, MapStormWindCases.MAP_ROWS)
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.WINTER_DAY, 6))
	var size: Vector2 = Vector2(sim.climate.w, sim.climate.h) * MapClimate.CELL_PX
	sim.systems.clear()
	for k: int in MapWeatherSim.MAX_SYSTEMS:
		sim.add_system(&"thunderstorm", Vector2(size.x * (k % 6 + 0.5) / 6.0, size.y * (k / 6 + 0.5) / 4.0), 150.0, 0.8)
	var t0: int = Time.get_ticks_usec()
	for k: int in PAIR_ROUNDS:
		sim.interact()
		sim.merge_systems()
	var us: float = (Time.get_ticks_usec() - t0) / float(PAIR_ROUNDS)
	var steps: int = 0
	var t1: int = Time.get_ticks_usec()
	for k: int in STEP_ROUNDS:
		sim.step_once()
		steps += 1
	var step_us: float = (Time.get_ticks_usec() - t1) / float(steps)
	TestFixtures.check(res, "276 pair checks at the storm cap cost under %.0f usec per step" % PAIR_US_MAX,
		us < PAIR_US_MAX and sim.systems.size() > 0, "%.1f usec, step_once %.0f usec" % [us, step_us])
