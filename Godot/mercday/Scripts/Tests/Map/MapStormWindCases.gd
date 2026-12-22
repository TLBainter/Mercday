class_name MapStormWindCases extends RefCounted
#Surface wind over the weather sim (MapStormWind): easterly bands away from storms, the counterclockwise inward turn and
#its speed profile near a spinning core, dust outflow, the veer at a point south of a passing track, continuity across
#zone borders and the per call cost at MAX_SYSTEMS storms. Run from --map-weather-sim-tests.

const RING: int = 16
const CALL_US_MAX: float = 5.0
const CALLS: int = 20000
const MAP_COLS: int = 89
const MAP_ROWS: int = 47
const BORDER_STEP_DEG: float = 5.0
const VEER_MIN_DEG: float = 45.0


static func run(res: Dictionary) -> void:
	_case_easterly(res)
	_case_spin(res)
	_case_dust(res)
	_case_veer(res)
	_case_continuity(res)
	_case_cost(res)


static func _sim(cols: int, rows: int, lat_n: float, lat_s: float) -> MapWeatherSim:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(cols, rows, [{}], lat_n, lat_s)
	sim.climate.set_time(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 12))
	return sim


#Compass bearing in degrees the wind w blows from, north 0 and east 90 (image y runs south).
static func from_bearing(w: Vector2) -> float:
	return fposmod(rad_to_deg(atan2(-w.x, w.y)), 360.0)


#The storm part of the wind at p: the wind with the systems less the wind without them, over the roughness.
static func _storm_part(sim: MapWeatherSim, p: Vector2) -> Vector2:
	var with: Vector2 = sim.wind_at(p)
	var held: Array[Dictionary] = sim.systems.duplicate()
	sim.systems.clear()
	var without: Vector2 = sim.wind_at(p)
	sim.systems.assign(held)
	return (with - without) / maxf(sim.climate.roughness(sim.climate.cell_at(p)), 0.0001)


static func _case_easterly(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(20, 30, 80.0, 10.0)
	var centre: Vector2 = sim.climate.centre_of(MapWeatherSimTests._cell(sim, 10, 15))
	sim.add_system(&"seastorm", centre, 150.0, 1.0)
	var bad: Array[String] = []
	var seen: int = 0
	for c: int in sim.climate.count():
		var la: float = sim.climate.latitude(c)
		var p: Vector2 = sim.climate.centre_of(c)
		if (la < 62.0 and la > 28.0) or p.distance_to(centre) <= 150.0 * MapStormWind.REACH:
			continue
		seen += 1
		var w: Vector2 = sim.wind_at(p)
		if not (w.x < 0.0 and absf(rad_to_deg(w.angle_to(Vector2.LEFT))) < 45.0):
			bad.append("cell %d lat %.1f wind %s" % [c, la, w])
	TestFixtures.check(res, "easterly rows above 60 N and below 30 N point west away from storms",
		bad.is_empty() and seen > 100, TestFixtures.detail(bad, seen, "cells"))


#Around a seastorm the storm part runs counterclockwise turned INFLOW_RAD inward, V d / r inside r and V (r / d)^1.5
#outside, nothing past REACH radii; at full strength on the ring at r the whole wind winds once round.
static func _case_spin(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(30, 20, 46.0, 44.0)
	var r: float = 160.0
	var centre: Vector2 = Vector2(960.0, 640.0)
	var s: Dictionary = sim.add_system(&"seastorm", centre, r, 1.0)
	var v: float = MapStormWind.CORE_SPEED * sim.systems_table.wind_gain(&"seastorm")
	var want_turn: float = -(PI * 0.5 + MapStormWind.INFLOW_RAD)
	var worst_turn: float = 0.0
	var worst_speed: float = 0.0
	for u: float in [0.5, 1.0, 2.0]:
		for k: int in RING:
			var rel: Vector2 = Vector2.from_angle(TAU * k / RING)
			var b: Vector2 = _storm_part(sim, centre + rel * r * u)
			worst_turn = maxf(worst_turn, absf(rad_to_deg(angle_difference(rel.angle() + want_turn, b.angle()))))
			var speed: float = v * (u if u < 1.0 else pow(1.0 / u, 1.5))
			worst_speed = maxf(worst_speed, absf(b.length() - speed) / speed)
	TestFixtures.check(res, "near a spinning storm the wind turns counterclockwise and 25 deg inward",
		worst_turn < 1.0, "worst %.3f deg" % worst_turn)
	TestFixtures.check(res, "storm wind runs V d / r inside r and V (r / d)^1.5 outside", worst_speed < 0.02,
		"worst %.4f" % worst_speed)
	var far: Vector2 = _storm_part(sim, centre + Vector2(r * (MapStormWind.REACH + 0.1), 0.0))
	TestFixtures.check(res, "no storm wind past 3 r", far.length() < 1e-4, str(far))
	var turned: float = 0.0
	var last: Vector2 = sim.wind_at(centre + Vector2.RIGHT * r)
	for k: int in range(1, RING + 1):
		var w: Vector2 = sim.wind_at(centre + Vector2.from_angle(TAU * k / RING) * r)
		turned += last.angle_to(w)
		last = w
	TestFixtures.check(res, "the whole wind on the ring at r winds once round", absf(turned - TAU) < 0.01,
		"%.3f rad, storm %d" % [turned, int(s["id"])])


#A sandstorm core does not spin: its storm wind blows straight out inside r and stops at r.
static func _case_dust(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(30, 20, 46.0, 44.0)
	var centre: Vector2 = Vector2(960.0, 640.0)
	sim.add_system(&"sandstorm", centre, 160.0, 1.0)
	var worst: float = 0.0
	for k: int in RING:
		var rel: Vector2 = Vector2.from_angle(TAU * k / RING)
		worst = maxf(worst, absf(rad_to_deg(rel.angle_to(_storm_part(sim, centre + rel * 80.0)))))
	var past: float = _storm_part(sim, centre + Vector2(200.0, 0.0)).length()
	TestFixtures.check(res, "a dust core blows outward near the core and not past r", worst < 1.0 and past < 1e-4,
		"worst %.3f deg past %.5f" % [worst, past])


#A storm passing east north of a fixed point: its storm wind there comes from the south, then the west, then the
#northwest, and the whole wind veers clockwise all the way by VEER_MIN_DEG or more.
static func _case_veer(res: Dictionary) -> void:
	var sim: MapWeatherSim = _sim(30, 10, 46.0, 44.0)
	var r: float = 160.0
	var p: Vector2 = Vector2(960.0, 400.0)
	var s: Dictionary = sim.add_system(&"seastorm", p, r, 1.0)
	var part: PackedFloat32Array = PackedFloat32Array()
	var whole: PackedFloat32Array = PackedFloat32Array()
	for k: int in 9:
		s["x"] = p.x + r * (-0.9 + 0.225 * k)
		s["y"] = p.y - 0.5 * r
		sim.storm_wind().invalidate()
		whole.append(from_bearing(sim.wind_at(p)))
		part.append(from_bearing(_storm_part(sim, p)))
	var veers: bool = true
	for k: int in range(1, whole.size()):
		veers = veers and whole[k] > whole[k - 1] and part[k] > part[k - 1]
	TestFixtures.check(res, "a point south of a passing track veers S to W to NW", veers and part[0] >= 135.0
		and part[0] <= 225.0 and part[4] >= 225.0 and part[4] <= 290.0 and part[8] >= 290.0 and part[8] <= 340.0
		and whole[8] - whole[0] >= VEER_MIN_DEG, "storm part %s whole %s" % [part, whole])


#Points 1 px either side of every zone border under a busy sim: no heading step over BORDER_STEP_DEG.
static func _case_continuity(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._busy_sim()
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 6))
	var span: float = MapWeatherSim.ZONE_CELLS * MapClimate.CELL_PX
	var size: Vector2 = Vector2(sim.climate.w, sim.climate.h) * MapClimate.CELL_PX
	var worst: float = 0.0
	var pairs: int = 0
	var where: String = ""
	for axis: int in 2:
		var across: float = size.x if axis == 0 else size.y
		var along: float = size.y if axis == 0 else size.x
		var b: float = span
		while b < across:
			var t: float = 8.0
			while t < along:
				var a: Vector2 = Vector2(b - 1.0, t) if axis == 0 else Vector2(t, b - 1.0)
				var c: Vector2 = Vector2(b + 1.0, t) if axis == 0 else Vector2(t, b + 1.0)
				var wa: Vector2 = sim.wind_at(a)
				var wc: Vector2 = sim.wind_at(c)
				if wa.length() > 0.05 and wc.length() > 0.05:
					pairs += 1
					var step: float = absf(rad_to_deg(wa.angle_to(wc)))
					if step > worst:
						worst = step
						where = str(a)
				t += 16.0
			b += span
	TestFixtures.check(res, "wind is continuous across zone borders", pairs > 100 and worst <= BORDER_STEP_DEG,
		"worst %.3f deg at %s over %d pairs, %d storms" % [worst, where, pairs, sim.systems.size()])


#wind_at on a map sized grid with MAX_SYSTEMS storms of the sheet radius range stays under CALL_US_MAX per call once
#the climate cells of the hour are filled.
static func _case_cost(res: Dictionary) -> void:
	var sim: MapWeatherSim = MapWeatherSimTests._sim(MAP_COLS, MAP_ROWS, [{}], 71.0, 22.0, MAP_COLS / 3)
	sim.start(MapWeatherSimTests._at(MapWeatherSimTests.SUMMER_DAY, 6))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4111
	var size: Vector2 = Vector2(sim.climate.w, sim.climate.h) * MapClimate.CELL_PX
	var kinds: Array = sim.systems_table.ids()
	while sim.systems.size() < MapWeatherSim.MAX_SYSTEMS:
		var kind: StringName = kinds[rng.randi_range(0, kinds.size() - 1)]
		var span: Vector2 = sim.systems_table.record(kind)["radius"]
		sim.add_system(kind, Vector2(rng.randf() * size.x, rng.randf() * size.y), rng.randf_range(span.x, span.y), 0.8)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in CALLS:
		pts.append(Vector2(rng.randf() * size.x, rng.randf() * size.y))
	var minute: int = sim.minute() + 20
	for q: Vector2 in pts:
		sim.wind_at(q, minute)
	var t0: int = Time.get_ticks_usec()
	for q: Vector2 in pts:
		sim.wind_at(q, minute)
	var us: float = (Time.get_ticks_usec() - t0) / float(CALLS)
	TestFixtures.check(res, "wind_at under 5 usec per call at 24 storms", us < CALL_US_MAX,
		"%.3f usec, %d storms" % [us, sim.systems.size()])
