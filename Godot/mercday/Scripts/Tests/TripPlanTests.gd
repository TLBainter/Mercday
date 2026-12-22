class_name TripPlanTests
extends RefCounted
#Chained trips of RouteMeasure.trip on the baked map: leg sums and joins, network pairs against measure, the train chain
#toward the Flykst outskirts, a head into a station that is no road node, walk legs clear of walls and water, the road
#then foot shape of caravan and horse, modes without a row, the memo, the trip home of TripPlanner.back, the per-type
#chain fare, the posting minutes and the settled trip GenPosting stores for chained modes.
#Run: godot --headless --path . -- --trip-tests

const MODES: PackedStringArray = ["train", "caravan", "horse"]
const AIR: String = "airship"
const TRIP_MODES: PackedStringArray = ["train", "caravan", "horse", "airship"]
const AIR_REASONS: PackedStringArray = ["no_takeoff", "no_landing"]
const ZUKEI: int = 10
const AIR_END_TOL_PX: float = 0.01
const GROUND_TARGETS: Array[Vector2] = [Vector2(4531, 771), Vector2(4074, 960), Vector2(4045, 1891), Vector2(4390, 792),
	Vector2(4351, 1335), Vector2(4509, 791)]
const FLYKST_OUTSKIRTS: Vector2 = Vector2(4509, 791)
const FLYKST_MINUTES: int = 17870
const FLYKST_TOL: float = 0.05
#Depart minute, work minutes and leg end tolerance of the edge start case.
const EDGE_DEPART: int = 360
const EDGE_WORK_MIN: int = 600
const EDGE_END_TOL_PX: float = 0.01
#Night halts out and home of the Flykst outskirts foot trip from its edge start.
const EDGE_OUT_NIGHTS: int = 49
const EDGE_HOME_NIGHTS: int = 50
const FLYKST_RATES: PackedStringArray = ["caravan", "train", "caravan", "foot"]
const COLD_BOUND_MS: float = 120000.0
const MINUTES_OF_BOUND_MS: float = 60000.0
const MINUTES_OF_WARM_BOUND_MS: float = 1000.0
const POSTING_TARGETS: int = 48
const AIR_COLD_BOUND_MS: float = 150000.0
const AIR_TRIP_BOUND_MS: float = 35000.0
const FAILED_MAX: int = 3
const FARE_CHAIN: int = 730
const FLYKST_ROAD_RAIL_FARE: int = 714
const RAISE: int = 1000
const FLYKST_FIRST_ROAD_KM: float = 59.0
const FLYKST_RAIL_KM: float = 754.0
const LOEBLEU_STATION_PX: Vector2 = Vector2(4118, 1050)
const NEAR_STATION_STEPS: Array[Vector2] = [Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30)]
const HALL_TARGETS: int = 12
const HALL_NATIONS: PackedStringArray = ["Miliim", "Vaernebo"]
const HALL_SITES: int = 3
#Named targets on a region record point, whose trips are compared with the trip access table off.
const RECORD_TARGETS: PackedStringArray = ["Effarswyd impact scar", "Ridge Mpevan mountains"]
const NAMED_TARGETS: Array = [
	["Flykst capital", Vector2(4390, 792)], ["Flykst outskirts", Vector2(4509, 791)],
	["Norromberg city", Vector2(4074, 960)], ["Avala's Rest mountains", Vector2(4189, 829)],
	["Lugnaf Boreal forest", Vector2(4531, 771)], ["Rasaido city", Vector2(4105, 1404)],
	["Plains of Ushu", Vector2(4351, 1335)], ["Moru Thicket", Vector2(4045, 1891)],
	["Kitazu Peninsula coast", Vector2(4753, 1023)], ["Westville city", Vector2(1647, 1874)],
	["Westreach mountains", Vector2(1809, 2057)], ["Esther Savannah", Vector2(2367, 2019)],
	["Sidara's Edge city", Vector2(2728, 1733)], ["Rebnok city", Vector2(1533, 907)],
	["Vaern Pass", Vector2(1383, 879)], ["Batalkan mountains", Vector2(1273, 677)],
	["Effarswyd impact scar", Vector2(1545, 1522)], ["Ridge Mpevan mountains", Vector2(1035, 1403)],
	["Divine Reach mountains", Vector2(1899, 1573)], ["Yrspholahs landmark", Vector2(1175, 1680)],
	["Cathistii capital", Vector2(2927, 2094)], ["Marrigwani city", Vector2(1247, 1317)],
	["wild point 40 px from Madijara", Vector2(3165, 1289)],
	["wild point 20 px from Voidela Station", Vector2(3733, 1285)],
]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_modes(res)
	_case_fares(res)
	var home: Vector2 = LocationPointCases.home_px()
	if not MapData.has_bake() or MapData.routes() == null or home.x < 0.0:
		TestFixtures.skip(res, "trips on the baked map", "no bake, network or guild home")
		return TestFixtures.summarize(res, "TRIP")
	if GuildHallState.is_placed():
		TestFixtures.skip(res, "trips on the baked map", "a guild hall is placed")
		return TestFixtures.summarize(res, "TRIP")
	var targets: Array = NAMED_TARGETS.duplicate()
	var catalog: Array[Vector2] = FootRouteTests._catalog_targets(home)
	for i: int in catalog.size():
		targets.append(["catalog %d" % i, catalog[i]])
	var done: Dictionary = _case_targets(res, home, targets)
	var cold: Dictionary = done["cold"]
	_case_record_targets(res, home, cold)
	_case_air_line(res, home, cold)
	_case_air_nations(res, home, cold)
	_case_air_zukei(res)
	_case_air_docks(res, home, cold)
	_case_timeline(res)
	_case_air_ground(res, home)
	_case_flykst(res, home)
	_case_exempt_chain(res)
	_case_network_pair(res, home)
	_case_copy(res, home)
	_case_rail_only_start(res, home)
	_case_readers(res, targets)
	_case_edge_start(res)
	_case_train_pays(res, catalog)
	_case_air_timing(res, home, int(done["air_ms"]), done["air_slow"])
	_case_posting_exact(res, targets)
	_case_hall_minutes(res)
	_case_bounded_trips(res)
	_case_walk_home(res)
	_case_slow_closed(res)
	TripAccessCases.run(res)
	return TestFixtures.summarize(res, "TRIP")


static func _case_modes(res: Dictionary) -> void:
	var bad: Array[String] = []
	for mode: String in ["foot", "teleport", "nope"]:
		var r: Dictionary = RouteMeasure.trip(mode, Vector2(100, 100), Vector2(200, 200))
		if bool(r["ok"]) or String(r["reason"]) != "mode" or not (r["legs"] as Array).is_empty():
			bad.append(mode)
	TestFixtures.check(res, "a mode other than train, caravan, horse and airship is ok false with reason mode",
		bad.is_empty(), str(bad))
	var air: Dictionary = RouteMeasure.trip("airship", Vector2(100, 100), Vector2(200, 200))
	TestFixtures.check(res, "the airship has a chain row and its trip never gives reason mode",
		TripPlanner.has_mode("airship") and String(air["reason"]) != "mode", String(air["reason"]))
	var tele: Dictionary = RouteMeasure.measure(Vector2(100, 100), Vector2(400, 500), "teleport")
	var tele_legs: Array = tele.get("legs", [])
	TestFixtures.check(res, "the teleport measure is one air leg of the straight km in 0 minutes",
		bool(tele["ok"]) and tele_legs.size() == 1 and StringName((tele_legs[0] as Dictionary)["mode"]) == &"air"
		and int(tele["minutes"]) == 0 and is_equal_approx(float(tele["km"]), MapConst.km(500.0)),
		"%s %d min %.3f km" % [String(tele["reason"]), int(tele["minutes"]), float(tele["km"])])


#chain_fare on hand-built legs: each rate key billed once on its summed km (foot on its summed minutes).
static func _case_fares(res: Dictionary) -> void:
	var chain: Array = [_fare_leg("caravan", 59.0, 79), _fare_leg("train", 754.0, 4343), _fare_leg("caravan", 183.0, 585),
		_fare_leg("foot", 64.0, 4500)]
	var got: int = DispatchLogic.chain_fare(chain, 4, 1)
	TestFixtures.check(res, "a caravan, train, caravan, foot chain for 4 mercs bills 14 + 700 + 16 = %d notes" % FARE_CHAIN,
		got == FARE_CHAIN, "%d" % got)
	var caravan: int = DispatchLogic.chain_fare([_fare_leg("caravan", 59.0, 79), _fare_leg("caravan", 60.0, 80)], 4, 1)
	var foot: int = DispatchLogic.chain_fare([_fare_leg("foot", 10.0, 300), _fare_leg("foot", 12.0, 400)], 4, 1)
	TestFixtures.check(res, "legs of one type bill once on their sum: caravan 59 + 60 km is 7, foot 700 min is 4",
		caravan == 7 and foot == 4, "%d %d" % [caravan, foot])
	var parts: Array = []
	for key: String in ["train", "foot", "caravan"]:
		parts.append(DispatchLogic.chain_fare([_fare_leg(key, 100.0, 600)], 2, 3))
	TestFixtures.check(res, "merc_min 3 over a team of 2 bills 3 on train and foot and 1 on caravan",
		parts == [75, 3, 7], str(parts))
	var single: Array[String] = []
	for key: String in ["foot", "caravan", "horse", "train"]:
		var one: int = DispatchLogic.chain_fare([_fare_leg(key, 250.0, 2000)], 4, 1)
		var want: int = DispatchLogic.travel_cost(GuiTypes.travel_mode(key), 4, 1, 250, 2000 if key == "foot" else -1)
		if one != want:
			single.append("%s %d/%d" % [key, one, want])
	TestFixtures.check(res, "no legs bill 0 and a one-leg chain bills travel_cost of its mode and km",
		DispatchLogic.chain_fare([], 4, 1) == 0 and single.is_empty(), str(single))
	var short: int = DispatchLogic.chain_fare([_fare_leg("caravan", 0.3, 1)], 4, 1)
	TestFixtures.check(res, "a 0.3 km caravan leg bills the one-leg minimum of 7 notes", short == 7, "%d" % short)
	TestFixtures.check(res, "the foot leg home key equals back_key of foot",
		Reachability.FOOT_BACK == Reachability.back_key(Reachability.FOOT), Reachability.FOOT_BACK)


static func _fare_leg(rate_key: String, km_value: float, minutes: int) -> Dictionary:
	return {"mode": &"off" if rate_key == "foot" else &"road", "rate_key": rate_key, "km": km_value, "minutes": minutes}


#The chain fare of legs for 4 mercs split by rate key.
static func _fare_parts(legs: Array) -> Dictionary:
	var by_key: Dictionary = {}
	for leg: Dictionary in legs:
		var key: String = String(leg["rate_key"])
		if not by_key.has(key):
			by_key[key] = []
		(by_key[key] as Array).append(leg)
	var out: Dictionary = {}
	for key: String in by_key:
		out[key] = DispatchLogic.chain_fare(by_key[key], 4, 1)
	return out


#Returns {cold: [mode, target] to trip, air_ms: ms of the cold airship trips, air_slow: [name, ms] of the slowest one}.
static func _case_targets(res: Dictionary, home: Vector2, targets: Array) -> Dictionary:
	RouteMeasure.reset()
	var ground: WalkGround = RouteMeasure.walk_ground()
	var cold: Dictionary = {}
	var cold_ms: int = 0
	var air_ms: int = 0
	var air_slow: Array = ["", 0]
	for row: Variant in targets:
		var t: Vector2 = (row as Array)[1]
		for mode: String in TRIP_MODES:
			var tq: int = Time.get_ticks_msec()
			cold[[mode, t]] = RouteMeasure.trip(mode, home, t)
			tq = Time.get_ticks_msec() - tq
			if mode == AIR:
				air_ms += tq
				if tq > int(air_slow[1]):
					air_slow = [String((row as Array)[0]), tq]
			else:
				cold_ms += tq
	var warm_bad: Array[String] = []
	for row: Variant in targets:
		var t: Vector2 = (row as Array)[1]
		for mode: String in TRIP_MODES:
			if not RouteMeasure.trip_memoized(mode, home, t) or RouteMeasure.trip(mode, home, t) != cold[[mode, t]]:
				warm_bad.append("%s %s" % [mode, str(t)])
	var sums: Array[String] = []
	var joins: Array[String] = []
	var walks: Array[String] = []
	var crossed: Array[String] = []
	var shapes: Array[String] = []
	var failed: Array[String] = []
	var air_failed: Array[String] = []
	for row: Variant in targets:
		var label: String = (row as Array)[0]
		var t: Vector2 = (row as Array)[1]
		for mode: String in TRIP_MODES:
			var r: Dictionary = cold[[mode, t]]
			var tag: String = "%s %s" % [mode, label]
			if not bool(r["ok"]):
				(air_failed if mode == AIR else failed).append("%s %s" % [tag, String(r["reason"])])
				continue
			var why: String = _sum_fault(r)
			if why != "":
				sums.append("%s %s" % [tag, why])
			why = _join_fault(r["legs"], home, t)
			if why != "":
				joins.append("%s %s" % [tag, why])
			for leg: Dictionary in (r["legs"] as Array):
				if String(leg["rate_key"]) != TripPlanner.WALK_KEY:
					continue
				why = FootRouteTests._walk_leg_fault(leg)
				if why != "":
					walks.append("%s %s" % [tag, why])
				elif FootRouteTests._crosses_wall_or_water(ground, leg["pts"]):
					crossed.append(tag)
			if mode == AIR:
				if not _air_then_ground(r["legs"]):
					shapes.append("%s %s" % [tag, _rates(r["legs"])])
			elif mode != "train" and not _road_then_foot(r["legs"], mode):
				shapes.append("%s %s" % [tag, _rates(r["legs"])])
	var off_reason: bool = false
	for f: String in failed:
		off_reason = off_reason or not f.ends_with(" no_walk")
	TestFixtures.check(res, "at most %d trips fail and each failed trip has reason no_walk" % FAILED_MAX,
		failed.size() <= FAILED_MAX and not off_reason, str(failed))
	TestFixtures.check(res, "leg km and minutes of every trip sum to the result", sums.is_empty(), str(sums))
	TestFixtures.check(res, "every trip starts at the start, ends at the target and each leg starts where the last ends",
		joins.is_empty(), str(joins))
	TestFixtures.check(res, "every foot leg is a searched walk with matching pts, w and cost", walks.is_empty(),
		str(walks))
	TestFixtures.check(res, "no foot leg samples a wall, water or rail bed cell outside a crossing", crossed.is_empty(),
		str(crossed))
	var air_reason: bool = true
	for f: String in air_failed:
		air_reason = air_reason and AIR_REASONS.has(f.get_slice(" ", f.get_slice_count(" ") - 1))
	TestFixtures.check(res, "every failed airship trip has reason no_takeoff or no_landing (%d failed)" % air_failed.size(),
		air_reason, str(air_failed))
	TestFixtures.check(res, "caravan and horse trips are foot, road legs at their own rate, then foot; airship trips are "
		+ "air, then caravan road legs and foot", shapes.is_empty(), str(shapes))
	TestFixtures.check(res, "the warm repeat of every trip is memoized and equals the cold result", warm_bad.is_empty(),
		str(warm_bad))
	TestFixtures.check(res, "the cold train, caravan and horse trips finish within %d ms" % int(COLD_BOUND_MS),
		float(cold_ms) < COLD_BOUND_MS, "%d ms" % cold_ms)
	_case_back(res, ground, home, targets, cold)
	var t_first: Vector2 = (targets[0] as Array)[1]
	RouteMeasure.reset()
	TestFixtures.check(res, "reset() clears the trip memo", not RouteMeasure.trip_memoized("train", home, t_first))
	return {"cold": cold, "air_ms": air_ms, "air_slow": air_slow}


static func _case_flykst(res: Dictionary, home: Vector2) -> void:
	var r: Dictionary = RouteMeasure.trip("train", home, FLYKST_OUTSKIRTS)
	var rates: PackedStringArray = _rates(r["legs"])
	var modes: PackedStringArray = PackedStringArray()
	for leg: Dictionary in (r["legs"] as Array):
		modes.append(String(leg["mode"]))
	TestFixtures.check(res, "the train trip to the Flykst outskirts is road, rail, road, foot", bool(r["ok"])
		and rates == FLYKST_RATES and modes == PackedStringArray(["road", "rail", "road", "off"]),
		"%s %s %s" % [String(r["reason"]), str(rates), str(modes)])
	var station: int = MapData.routes().nearest_node(MapSpace.img_to_map(LOEBLEU_STATION_PX), RouteEdge.MODE_TRAIN,
		RouteNode.Kind.STATION)
	var rail_to: int = -1
	for leg: Dictionary in (r["legs"] as Array):
		if StringName(leg["mode"]) == &"rail":
			rail_to = int(leg["to_node"])
	TestFixtures.check(res, "the Flykst outskirts train trip leaves the rail at the Loebleu station",
		station >= 0 and rail_to == station, "%d/%d" % [rail_to, station])
	var minutes: int = int(r["minutes"])
	TestFixtures.check(res, "the Flykst outskirts train trip is within 5 percent of %d minutes" % FLYKST_MINUTES,
		absf(float(minutes - FLYKST_MINUTES)) <= FLYKST_TOL * float(FLYKST_MINUTES), "%d min" % minutes)
	var legs: Array = r["legs"]
	var km_got: Array[float] = [-1.0, -1.0]
	for leg: Dictionary in legs:
		if StringName(leg["mode"]) == &"road" and km_got[0] < 0.0:
			km_got[0] = float(leg["km"])
		elif StringName(leg["mode"]) == &"rail":
			km_got[1] = float(leg["km"])
	TestFixtures.check(res, "the Flykst outskirts first road leg is within 5 percent of %d km and the rail leg of %d km"
		% [int(FLYKST_FIRST_ROAD_KM), int(FLYKST_RAIL_KM)],
		absf(km_got[0] - FLYKST_FIRST_ROAD_KM) <= FLYKST_TOL * FLYKST_FIRST_ROAD_KM
		and absf(km_got[1] - FLYKST_RAIL_KM) <= FLYKST_TOL * FLYKST_RAIL_KM, str(km_got))
	var parts: Dictionary = _fare_parts(legs)
	var road_rail: int = int(parts.get("caravan", 0)) + int(parts.get("train", 0))
	TestFixtures.check(res, "the caravan and train fares of the Flykst outskirts train trip for 4 mercs sum to %d notes"
		% FLYKST_ROAD_RAIL_FARE, road_rail == FLYKST_ROAD_RAIL_FARE, str(parts))


#TripPlanner.back of every ok trip in cold: legs join from the target to home and sum, network legs mirror the legs
#out, walks home are searched walks clear of walls and water; at most FAILED_MAX trips find no walk home.
static func _case_back(res: Dictionary, ground: WalkGround, home: Vector2, targets: Array, cold: Dictionary) -> void:
	var faults: Array[String] = []
	var mirrors: Array[String] = []
	var walks: Array[String] = []
	var no_walk: Array[String] = []
	for row: Variant in targets:
		var label: String = (row as Array)[0]
		var t: Vector2 = (row as Array)[1]
		for mode: String in TRIP_MODES:
			var out: Dictionary = cold[[mode, t]]
			if not bool(out["ok"]):
				continue
			var tag: String = "%s %s" % [mode, label]
			var b: Dictionary = TripPlanner.back(out, false)
			if not bool(b["ok"]):
				no_walk.append("%s %s" % [tag, String(b["reason"])])
				continue
			for why: String in [_sum_fault(b), _join_fault(b["legs"], t, home)]:
				if why != "":
					faults.append("%s %s" % [tag, why])
			var out_legs: Array = out["legs"]
			var back_legs: Array = b["legs"]
			if out_legs.size() != back_legs.size():
				mirrors.append("%s %d/%d legs" % [tag, back_legs.size(), out_legs.size()])
				continue
			for i: int in back_legs.size():
				var o: Dictionary = out_legs[out_legs.size() - 1 - i]
				var h: Dictionary = back_legs[i]
				if StringName(o["mode"]) == &"air":
					var air_why: String = _air_mirror_fault(o, h)
					if air_why != "":
						mirrors.append("%s leg %d %s" % [tag, i, air_why])
					continue
				if String(o["rate_key"]) == TripPlanner.WALK_KEY:
					var why: String = FootRouteTests._walk_leg_fault(h) if h.has("pts") else "no pts"
					if why != "" or String(h["rate_key"]) != TripPlanner.WALK_KEY:
						walks.append("%s leg %d %s" % [tag, i, why])
					elif FootRouteTests._crosses_wall_or_water(ground, h["pts"]):
						walks.append("%s leg %d crosses" % [tag, i])
				elif h["mode"] != o["mode"] or h["rate_key"] != o["rate_key"] or float(h["km"]) != float(o["km"]) \
						or int(h["minutes"]) != int(o["minutes"]) or int(h["from_node"]) != int(o["to_node"]) \
						or int(h["to_node"]) != int(o["from_node"]) or Vector2(h["from_img"]) != Vector2(o["to_img"]) \
						or Vector2(h["to_img"]) != Vector2(o["from_img"]):
					mirrors.append("%s leg %d" % [tag, i])
	TestFixtures.check(res, "at most %d trips home find no walk, each with reason no_walk" % FAILED_MAX,
		no_walk.size() <= FAILED_MAX and no_walk.all(func(s: String) -> bool: return s.ends_with(" no_walk")),
		str(no_walk))
	TestFixtures.check(res, "every trip home starts at the target, ends at home, joins and sums", faults.is_empty(),
		str(faults))
	TestFixtures.check(res, "every network and air leg home mirrors its leg out with the ends swapped, air pts reversed",
		mirrors.is_empty(), str(mirrors))
	TestFixtures.check(res, "every walk home is a searched foot walk clear of walls and water", walks.is_empty(),
		str(walks))


#mode_minutes_of for the Flykst outskirts point stores the trip minutes of each chained mode from its trip start and no
#trip home; settle_trip then stores the trip and trip home, and the entry readers return them.
static func _case_readers(res: Dictionary, targets: Array) -> void:
	var point: ResolvedLocation = ResolvedLocation.new()
	point.img_px = FLYKST_OUTSKIRTS
	var stored: Dictionary = GenPosting.mode_minutes_of(point)
	var bad: Array[String] = []
	for mode: String in TRIP_MODES:
		var want: int = _closed_trip_minutes(FLYKST_OUTSKIRTS, mode)
		if int(stored.get(mode, -2)) != want or stored.has(Reachability.back_key(mode)):
			bad.append("%s %d/%d" % [mode, int(stored.get(mode, -2)), want])
	TestFixtures.check(res, "mode_minutes_of stores the trip minutes of train, caravan, horse and airship and no trip home",
		bad.is_empty(), str(bad))
	var entry: BoardEntry = BoardEntry.new()
	entry.resolved_location = point
	entry.mode_minutes = stored.duplicate()
	entry.distance_km = GenPosting.measured_km(point)
	var settled: Array[String] = []
	for mode: String in TRIP_MODES:
		var out: Dictionary = RouteMeasure.trip(mode, LocationPoint.trip_start(FLYKST_OUTSKIRTS, mode), FLYKST_OUTSKIRTS)
		var want: int = int(out["minutes"]) if bool(out["ok"]) else -1
		var want_back: int = want
		if bool(out["ok"]):
			var b: Dictionary = TripPlanner.back(out, false)
			want_back = int(b["minutes"]) if bool(b["ok"]) else want
		var got: Dictionary = GenPosting.settle_trip(entry, mode)
		var got_out: int = Reachability.entry_minutes(entry, mode)
		var got_back: int = Reachability.entry_back_minutes(entry, mode)
		if got.is_empty() or got_out != want or got_back != want_back or int((got["out"] as Dictionary)["minutes"]) \
				!= int(out["minutes"]):
			settled.append("%s %d/%d back %d/%d" % [mode, got_out, want, got_back, want_back])
	TestFixtures.check(res, "settle_trip stores the trip and the trip home of train, caravan, horse and airship and the "
		+ "readers return them", settled.is_empty(), str(settled))
	var exempt_out: Dictionary = RouteMeasure.trip("train", LocationPoint.trip_start(FLYKST_OUTSKIRTS, "train"),
		FLYKST_OUTSKIRTS, true)
	var exempt_got: Dictionary = GenPosting.settle_trip(entry, "train", true)
	TestFixtures.check(res, "settle_trip with an exempt party stores the exempt trip minutes",
		not exempt_got.is_empty() and int((exempt_got["out"] as Dictionary)["minutes"]) == int(exempt_out["minutes"])
			and Reachability.entry_minutes(entry, "train") == (int(exempt_out["minutes"]) if bool(exempt_out["ok"]) else -1),
		"exempt %d" % int(exempt_out["minutes"]))
	var local: BoardEntry = BoardEntry.new()
	local.resolved_location = point
	TestFixtures.check(res, "settle_trip stores nothing for an entry without travel or a mode without a chain",
		GenPosting.settle_trip(local, "train").is_empty() and GenPosting.settle_trip(entry, "foot").is_empty()
		and local.mode_minutes.is_empty(), str(local.mode_minutes))
	var fixed: BoardEntry = BoardEntry.new()
	fixed.distance_km = entry.distance_km
	for mode: String in Reachability.MODES:
		fixed.mode_minutes[mode] = 750
	TestFixtures.check(res, "travel_hours reads 750 stored minutes of the tier mode as 12.5 hours",
		is_equal_approx(fixed.travel_hours(), 12.5), "%.3f" % fixed.travel_hours())
	var repeats: Array[String] = []
	var max_ms: int = 0
	var slowest: String = ""
	for row: Variant in targets:
		var p: ResolvedLocation = ResolvedLocation.new()
		p.img_px = (row as Array)[1]
		var start: int = Time.get_ticks_msec()
		var first: Dictionary = GenPosting.mode_minutes_of(p)
		var ms: int = Time.get_ticks_msec() - start
		if ms > max_ms:
			max_ms = ms
			slowest = String((row as Array)[0])
		if GenPosting.mode_minutes_of(p) != first:
			repeats.append(String((row as Array)[0]))
	TestFixtures.check(res, "the first mode_minutes_of of each target finishes within %d ms" % int(MINUTES_OF_BOUND_MS),
		float(max_ms) < MINUTES_OF_BOUND_MS, "slowest %s %d ms" % [slowest, max_ms])
	TestFixtures.check(res, "a repeated mode_minutes_of of every target returns the same minutes", repeats.is_empty(),
		str(repeats))


#mode_minutes_of offers the train only where its trip takes no more minutes than the caravan trip; caravan and horse
#keep their trip minutes. Each mode travels from its trip start with every gate closed.
static func _case_train_pays(res: Dictionary, catalog: Array[Vector2]) -> void:
	var points: Array[Vector2] = catalog.duplicate()
	points.append(FLYKST_OUTSKIRTS)
	var slow: Array[String] = []
	var fast: Array[String] = []
	var bad: Array[String] = []
	var kept: int = -2
	for p: Vector2 in points:
		var exact: Dictionary = {}
		for mode: String in MODES:
			exact[mode] = _closed_trip_minutes(p, mode)
		var point: ResolvedLocation = ResolvedLocation.new()
		point.img_px = p
		var stored: Dictionary = GenPosting.mode_minutes_of(point)
		var train: int = int(exact["train"])
		var caravan: int = int(exact["caravan"])
		var hides: bool = train >= 0 and caravan >= 0 and train > caravan
		if int(stored["caravan"]) != caravan or int(stored["horse"]) != int(exact["horse"]) \
				or int(stored["train"]) != (-1 if hides else train):
			bad.append("%s %s/%s" % [str(p), str(stored), str(exact)])
		if hides:
			slow.append(str(p))
		elif train >= 0:
			fast.append(str(p))
		if p == FLYKST_OUTSKIRTS:
			kept = int(stored["train"])
	TestFixtures.check(res, "posting: train is offered only when exact train minutes beat or equal exact caravan minutes",
		not slow.is_empty() and not fast.is_empty() and bad.is_empty(),
		"slower %s faster %s bad %s" % [str(slow), str(fast), str(bad)])
	TestFixtures.check(res, "train_pays keeps a train of equal minutes and drops one a minute slower",
		GenPosting.train_pays({"ok": true, "minutes": 900}, {"ok": true, "minutes": 900})
		and not GenPosting.train_pays({"ok": true, "minutes": 901}, {"ok": true, "minutes": 900}), "")
	TestFixtures.check(res, "train_pays keeps the train when the caravan route fails",
		GenPosting.train_pays({"ok": true, "minutes": 9000}, {"ok": false, "minutes": 100}), "")
	TestFixtures.check(res, "the Flykst outskirts posting keeps the train", kept >= 0, "train %d" % kept)


#Minutes of the RouteMeasure.trip of mode from its trip start to p with every gate closed; -1 when the trip fails.
static func _closed_trip_minutes(p: Vector2, mode: String) -> int:
	var trip: Dictionary = RouteMeasure.trip(mode, LocationPoint.trip_start(p, mode), p, false, -1, 0)
	return int(trip["minutes"]) if bool(trip["ok"]) else -1


#mode_minutes_of of every target stores the trip minutes of each chained mode, the train -1 where it is slower than the
#caravan. With the access table loaded and the memos warm, a repeated call of each target stays in bound; the cost of a
#first call after a memo reset is printed without a cap.
static func _case_posting_exact(res: Dictionary, targets: Array) -> void:
	var bad: Array[String] = []
	for row: Variant in targets:
		var p: Vector2 = (row as Array)[1]
		var point: ResolvedLocation = ResolvedLocation.new()
		point.img_px = p
		var stored: Dictionary = GenPosting.mode_minutes_of(point)
		var want: Dictionary = {}
		for mode: String in TRIP_MODES:
			want[mode] = _closed_trip_minutes(p, mode)
		if int(want["train"]) > int(want["caravan"]) and int(want["caravan"]) >= 0:
			want["train"] = -1
		for mode: String in TRIP_MODES:
			if int(stored.get(mode, -2)) != int(want[mode]):
				bad.append("%s %s %d/%d" % [String((row as Array)[0]), mode, int(stored.get(mode, -2)), int(want[mode])])
	TestFixtures.check(res, "posting: stored minutes of every chained mode equal RouteMeasure.trip minutes (%d targets)"
		% POSTING_TARGETS, targets.size() == POSTING_TARGETS and bad.is_empty(),
		"%d targets %s" % [targets.size(), str(bad)])
	var table: bool = RouteMeasure.trip_access() != null
	var warm: Array = _posting_costs(targets)
	RouteMeasure.reset()
	RouteMeasure.walk_ground()
	var cold: Array = _posting_costs(targets)
	TestFixtures.check(res, "posting: mode_minutes_of with a warm table stays under %d ms" % int(MINUTES_OF_WARM_BOUND_MS),
		table and float(warm[0]) < MINUTES_OF_WARM_BOUND_MS,
		"table %s, warm slowest %d ms; cold slowest %d ms, cold at %d ms or more %s" % [str(table), int(warm[0]),
		int(cold[0]), int(MINUTES_OF_WARM_BOUND_MS), str(cold[1])])


#[slowest ms, labels with their ms at MINUTES_OF_WARM_BOUND_MS or more] of one mode_minutes_of per target.
static func _posting_costs(targets: Array) -> Array:
	var max_ms: int = 0
	var over: Array[String] = []
	for row: Variant in targets:
		var point: ResolvedLocation = ResolvedLocation.new()
		point.img_px = (row as Array)[1]
		var start: int = Time.get_ticks_msec()
		GenPosting.mode_minutes_of(point)
		var ms: int = Time.get_ticks_msec() - start
		max_ms = maxi(max_ms, ms)
		if float(ms) >= MINUTES_OF_WARM_BOUND_MS:
			over.append("%s %d" % [String((row as Array)[0]), ms])
	return [max_ms, over]


#With the stored minutes raised above the trip, an exempt party's readers of train, caravan and horse to the Flykst
#outskirts read the exempt trip out and home; an entry with no point and a call that is not exempt read the stored minutes.
static func _case_exempt_chain(res: Dictionary) -> void:
	var point: ResolvedLocation = ResolvedLocation.new()
	point.img_px = FLYKST_OUTSKIRTS
	var entry: BoardEntry = BoardEntry.new()
	entry.resolved_location = point
	entry.mode_minutes = GenPosting.mode_minutes_of(point)
	entry.distance_km = GenPosting.measured_km(point)
	var bare: BoardEntry = BoardEntry.new()
	bare.distance_km = entry.distance_km
	var bad: Array[String] = []
	var plain: Array[String] = []
	for mode: String in MODES:
		GenPosting.settle_trip(entry, mode, false)
		var settled: int = int(entry.mode_minutes.get(mode, -1))
		var stored: int = settled + RAISE
		var stored_back: int = int(entry.mode_minutes.get(Reachability.back_key(mode), settled)) + RAISE
		entry.mode_minutes[mode] = stored
		entry.mode_minutes[Reachability.back_key(mode)] = stored_back
		var trip: Dictionary = GenPosting.chain_trip(entry, mode, true)
		var got: int = Reachability.entry_minutes(entry, mode, true)
		var got_back: int = Reachability.entry_back_minutes(entry, mode, true)
		var out: Dictionary = trip.get("out", {})
		var home: Dictionary = trip.get("back", {})
		var want: int = int(out.get("minutes", -1)) if bool(out.get("ok", false)) else -1
		var want_back: int = int(home.get("minutes", -1)) if bool(home.get("ok", false)) else -1
		if settled < 0 or want < 0 or want_back < 0 or got != want or got_back != want_back or got >= stored \
				or got_back >= stored_back:
			bad.append("%s %d/%d stored %d back %d/%d stored %d" % [mode, got, want, stored, got_back, want_back,
				stored_back])
		if Reachability.entry_minutes(entry, mode) != stored or Reachability.entry_back_minutes(entry, mode) != stored_back:
			plain.append(mode)
		bare.mode_minutes[mode] = stored
		bare.mode_minutes[Reachability.back_key(mode)] = stored_back
		if Reachability.entry_minutes(bare, mode, true) != stored \
				or Reachability.entry_back_minutes(bare, mode, true) != stored_back:
			plain.append("bare " + mode)
	TestFixtures.check(res, "an exempt party reads the exempt train, caravan and horse trips to the Flykst outskirts out "
		+ "and home, never above the stored minutes", bad.is_empty(), str(bad))
	TestFixtures.check(res, "a call that is not exempt and an entry with no point read the stored chained minutes",
		plain.is_empty(), str(plain))


#Two caravan nodes of one network: the trip equals measure for caravan and horse to the minute, as one road leg.
static func _case_network_pair(res: Dictionary, home: Vector2) -> void:
	var net: RouteNetwork = MapData.routes()
	var a: int = net.nearest_node(MapSpace.img_to_map(home), RouteEdge.MODE_CARAVAN)
	var b: int = net.nearest_node(MapSpace.img_to_map(Vector2(4390, 792)), RouteEdge.MODE_CARAVAN)
	var a_img: Vector2 = RouteMeasure.node_img(a)
	var b_img: Vector2 = RouteMeasure.node_img(b)
	var bad: Array[String] = []
	for mode: String in ["caravan", "horse"]:
		var m: Dictionary = RouteMeasure.measure(a_img, b_img, mode)
		var r: Dictionary = RouteMeasure.trip(mode, a_img, b_img)
		if not bool(r["ok"]) or int(r["minutes"]) != int(m["minutes"]) or (r["legs"] as Array).size() != 1:
			bad.append("%s %d/%d legs %d" % [mode, int(r["minutes"]), int(m["minutes"]), (r["legs"] as Array).size()])
	TestFixtures.check(res, "a trip between two road nodes equals measure to the minute", a >= 0 and b >= 0
		and a != b and bad.is_empty(), "%d %d %s" % [a, b, str(bad)])


static func _case_copy(res: Dictionary, home: Vector2) -> void:
	var held: Dictionary = RouteMeasure.trip("train", home, FLYKST_OUTSKIRTS)
	var want: int = int(held["minutes"])
	held["minutes"] = want + 1
	(held["legs"] as Array).clear()
	var later: Dictionary = RouteMeasure.trip("train", home, FLYKST_OUTSKIRTS)
	TestFixtures.check(res, "editing a returned trip leaves the memoized trip intact",
		int(later["minutes"]) == want and not (later["legs"] as Array).is_empty(), "%d min" % int(later["minutes"]))


#A train boarding at a station that is no road node with the head walk on: the trip joins and sums, boards there, and
#its head takes no more minutes than the direct walk into the station; a start on the station has no head legs.
static func _case_rail_only_start(res: Dictionary, home: Vector2) -> void:
	var net: RouteNetwork = MapData.routes()
	var sa: int = -1
	for id: int in net.nodes.size():
		var n: RouteNode = net.node(id)
		if n != null and n.kind == RouteNode.Kind.STATION and not net.edges_of(id, RouteEdge.MODE_TRAIN).is_empty() \
				and net.edges_of(id, RouteEdge.MODE_CARAVAN).is_empty():
			sa = id
			break
	if sa < 0:
		TestFixtures.skip(res, "a train boarding at a station that is no road node", "no such station")
		return
	var sa_img: Vector2 = RouteMeasure.node_img(sa)
	var from_img: Vector2 = Vector2(-1, -1)
	var direct: Dictionary = {}
	for step: Vector2 in NEAR_STATION_STEPS:
		direct = RouteMeasure.point_walk(sa_img + step, sa_img, -1, sa, false)
		if not direct.is_empty():
			from_img = sa_img + step
			break
	var bad: Array[String] = []
	if from_img.x < 0.0:
		bad.append("no walk into station %d" % sa)
	else:
		var r: Dictionary = TripPlanner.plan("train", net, from_img, home, false, sa, true)
		var legs: Array = r["legs"]
		var head_min: int = 0
		var boards: int = -1
		for leg: Dictionary in legs:
			if StringName(leg["mode"]) == &"rail":
				boards = int(leg["from_node"])
				break
			head_min += int(leg["minutes"])
		if not bool(r["ok"]):
			bad.append("from %s %s" % [str(from_img), String(r["reason"])])
		else:
			for why: String in [_sum_fault(r), _join_fault(legs, from_img, home)]:
				if why != "":
					bad.append(why)
			if boards != sa or head_min > int(direct["minutes"]):
				bad.append("boards %d head %d direct %d" % [boards, head_min, int(direct["minutes"])])
	var on: Dictionary = TripPlanner.plan("train", net, sa_img, home, false, sa, true)
	var on_legs: Array = on["legs"]
	if not bool(on["ok"]) or on_legs.is_empty() or StringName((on_legs[0] as Dictionary)["mode"]) != &"rail" \
			or _join_fault(on_legs, sa_img, home) != "":
		bad.append("on the station %s" % str(_rates(on_legs)))
	TestFixtures.check(res, "a train boarding at station %d, which is no road node, walks in within the direct walk" % sa,
		bad.is_empty(), str(bad))


static func _sum_fault(r: Dictionary) -> String:
	var km_value: float = 0.0
	var minutes: int = 0
	for leg: Dictionary in (r["legs"] as Array):
		km_value += float(leg["km"])
		minutes += int(leg["minutes"])
	if not is_equal_approx(km_value, float(r["km"])) or minutes != int(r["minutes"]):
		return "%.3f/%.3f %d/%d" % [km_value, float(r["km"]), minutes, int(r["minutes"])]
	return ""


static func _join_fault(legs: Array, from_img: Vector2, to_img: Vector2) -> String:
	if legs.is_empty():
		return "no legs"
	var at: Vector2 = from_img
	for i: int in legs.size():
		var leg: Dictionary = legs[i]
		if Vector2(leg["from_img"]) != at:
			return "leg %d starts %s, last ended %s" % [i, str(leg["from_img"]), str(at)]
		at = leg["to_img"]
	return "" if at == to_img else "ends %s" % str(at)


#True when legs read: foot walks, then at least one road leg at the rate of mode, then foot walks.
static func _road_then_foot(legs: Array, mode: String) -> bool:
	var stage: int = 0
	for leg: Dictionary in legs:
		var rate: String = leg["rate_key"]
		if rate == TripPlanner.WALK_KEY and leg.has("pts"):
			if stage == 1:
				stage = 2
			continue
		if rate != mode or StringName(leg["mode"]) != &"road" or stage == 2:
			return false
		stage = 1
	return stage >= 1


static func _rates(legs: Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for leg: Dictionary in legs:
		out.append(String(leg["rate_key"]))
	return out


#The first named target inside a dock with a clear line from home in the full set: one air leg of the airship measure
#minutes.
static func _case_air_line(res: Dictionary, home: Vector2, cold: Dictionary) -> void:
	var s: MapAirLandings.AirSet = _air_set(MapAirLandings.SET_ALL)
	if s == null:
		TestFixtures.skip(res, "an airship trip on a clear line", "no air landings")
		return
	var label: String = ""
	var t: Vector2 = Vector2(-1, -1)
	for row: Variant in NAMED_TARGETS:
		var p: Vector2 = (row as Array)[1]
		if MapDocks.dock_of(p) >= 0 and s.free_at(p) and s.comp_at(p) == s.comp_at(home) and s.clear(home, p):
			label = (row as Array)[0]
			t = p
			break
	if label == "":
		TestFixtures.skip(res, "an airship trip on a clear line", "no named target has a clear line from home")
		return
	var r: Dictionary = cold[[AIR, t]]
	var m: Dictionary = RouteMeasure.measure(home, t, AIR)
	var legs: Array = r["legs"]
	TestFixtures.check(res, "the airship trip on the clear line to %s is one air leg of the measure minutes" % label,
		bool(r["ok"]) and legs.size() == 1 and StringName((legs[0] as Dictionary)["mode"]) == &"air"
		and (legs[0] as Dictionary)["pts"] == PackedVector2Array([home, t]) and int(r["minutes"]) == int(m["minutes"]),
		"%s %d/%d min %d legs" % [String(r["reason"]), int(r["minutes"]), int(m["minutes"]), legs.size()])
	RouteMeasure.reset()
	RouteMeasure.trip(AIR, home, t)
	var line_trees: int = RouteMeasure.air_tree_count()
	RouteMeasure.trip(AIR, home, FLYKST_OUTSKIRTS)
	TestFixtures.check(res, "a cold clear-line airship trip builds no air tree and the blocked Flykst trip builds one",
		line_trees == 0 and RouteMeasure.air_tree_count() == 1, "trees %d then %d" % [line_trees,
		RouteMeasure.air_tree_count()])
	var tree: Dictionary = TripPlanner.air_tree(s, home)
	var ref: Dictionary = _air_tree_ref(s, home)
	var differ: Array[String] = []
	for key: String in ["row", "dist", "par", "land", "order"]:
		if tree[key] != ref[key]:
			differ.append(key)
	TestFixtures.check(res, "the air tree of home equals the plain search in row, dist, par, land and order",
		differ.is_empty(), "differ: %s" % str(differ))


#Air tree of from_img over s by one plain search: a heap search over the vertices, then for every reach landing of the
#component the best vertex of its row against the clear straight line.
static func _air_tree_ref(s: MapAirLandings.AirSet, from_img: Vector2) -> Dictionary:
	var row: PackedInt32Array = s.row_of(from_img)
	var nv: int = s.vertices.size()
	var dist: PackedFloat64Array = PackedFloat64Array()
	dist.resize(nv)
	dist.fill(INF)
	var par: PackedInt32Array = PackedInt32Array()
	par.resize(nv)
	par.fill(-1)
	var heap: RouteHeap = RouteHeap.new()
	for v: int in row:
		dist[v] = from_img.distance_to(s.vertices[v])
		heap.push(dist[v], v)
	var done: PackedByteArray = PackedByteArray()
	done.resize(nv)
	while not heap.is_empty():
		var u: int = heap.pop()
		if done[u] != 0:
			continue
		done[u] = 1
		for v: int in s.adj[u]:
			var w: float = dist[u] + s.vertices[u].distance_to(s.vertices[v])
			if w < dist[v]:
				dist[v] = w
				par[v] = u
				heap.push(w, v)
	var comp: int = s.comp_at(from_img)
	var land: PackedFloat64Array = PackedFloat64Array()
	land.resize(s.landings.size())
	land.fill(INF)
	var keyed: Array = []
	for i: int in s.landings.size():
		var l: Dictionary = s.landings[i]
		if not bool(l["reach"]) or int(l["comp"]) != comp:
			continue
		var pos: Vector2 = l["pos"]
		var best: float = INF
		for v: int in s.rows[i]:
			best = minf(best, dist[v] + s.vertices[v].distance_to(pos))
		if s.clear(from_img, pos):
			best = minf(best, from_img.distance_to(pos))
		land[i] = best
		if not is_inf(best):
			keyed.append([best, i])
	keyed.sort_custom(TripPlanner._by_px)
	var order: PackedInt32Array = PackedInt32Array()
	for e: Array in keyed:
		order.append(int(e[1]))
	return {"row": row, "dist": dist, "par": par, "land": land, "order": order}


#An airship trip from home to a target inside each avoided nation flies clear of them, lands on a reach landing and
#ends on the ground; the Flykst outskirts trip goes on from the border by a caravan road leg.
#cold holds the airship trips from home to the named targets.
static func _case_air_nations(res: Dictionary, home: Vector2, cold: Dictionary) -> void:
	var s: MapAirLandings.AirSet = _air_set(MapAirLandings.SET_ALL)
	if s == null:
		TestFixtures.skip(res, "airship trips into the avoided nations", "no air landings")
		return
	var nat_img: Image = MapData.baked_image(&"block_nation")
	var nat: PackedByteArray = SettlementGrid.bytes_of(nat_img)
	var bad: Array[String] = []
	for id: int in MapNoFly.NATIONS:
		var label: String = ""
		var t: Vector2 = Vector2(-1, -1)
		for row: Variant in NAMED_TARGETS:
			if MapData.nation_at_img((row as Array)[1]) == id:
				label = (row as Array)[0]
				t = (row as Array)[1]
				break
		if label == "":
			bad.append("no named target in nation %d" % id)
			continue
		var why: String = _air_landing_fault(cold[[AIR, t]], s, nat, nat_img.get_width(),
			MapNoFly.avoided(0))
		if why != "":
			bad.append("%s %s" % [label, why])
	TestFixtures.check(res, "an airship trip into each avoided nation flies clear of them, lands on a reach landing and "
		+ "ends on the ground", bad.is_empty(), str(bad))
	var r: Dictionary = cold[[AIR, FLYKST_OUTSKIRTS]]
	var road: bool = false
	for leg: Dictionary in (r["legs"] as Array):
		road = road or (StringName(leg["mode"]) == &"road" and String(leg["rate_key"]) == TripPlanner.ROAD_KEY)
	var why_f: String = _air_landing_fault(r, s, nat, nat_img.get_width(), MapNoFly.avoided(0))
	TestFixtures.check(res, "the airship trip to the Flykst outskirts lands at the border and goes on by a caravan road leg",
		why_f == "" and road, "%s %s" % [why_f, str(_rates(r["legs"]))])


#A Zukei hall flies from the full set: its start lies in a no-fly nation and the airship cannot take off.
static func _case_air_zukei(res: Dictionary) -> void:
	var air: MapAirLandings = RouteMeasure.air_landings()
	var from: Vector2 = Vector2(-1, -1)
	for row: Variant in NAMED_TARGETS:
		if MapData.nation_at_img((row as Array)[1]) == ZUKEI:
			from = (row as Array)[1]
			break
	if air == null or from.x < 0.0:
		TestFixtures.skip(res, "airship trips from a Zukei hall", "no air landings or no Zukei target")
		return
	RouteMeasure.reset()
	var r: Dictionary = RouteMeasure.trip(AIR, from, FLYKST_OUTSKIRTS, false, ZUKEI)
	TestFixtures.check(res, "a Zukei hall flies from the full set and its airship cannot take off",
		air.set_key(ZUKEI) == MapAirLandings.SET_ALL and String(r["reason"]) == "no_takeoff",
		"%s %s" % [air.set_key(ZUKEI), String(r["reason"])])


#An airship trip from home to a city target outside the no-fly nations lands inside that city; a trip to a target in
#no dock flies to the reach landing nearest the target, then goes on by ground legs.
static func _case_air_docks(res: Dictionary, home: Vector2, cold: Dictionary) -> void:
	var s: MapAirLandings.AirSet = _air_set(MapAirLandings.SET_ALL)
	if s == null:
		TestFixtures.skip(res, "airship trips to docks", "no air landings")
		return
	var city: String = ""
	var wild: String = ""
	var bad: Array[String] = []
	var tree: Dictionary = RouteMeasure.air_tree(MapAirLandings.SET_ALL, home)
	for row: Variant in NAMED_TARGETS:
		var label: String = (row as Array)[0]
		var t: Vector2 = (row as Array)[1]
		var r: Dictionary = cold[[AIR, t]]
		if not bool(r["ok"]) or String(r["reason"]) != "":
			continue
		var legs: Array = r["legs"]
		var air_end: Vector2 = Vector2(-1, -1)
		var air_n: int = 0
		for leg: Dictionary in legs:
			if StringName(leg["mode"]) == &"air":
				air_end = (leg["pts"] as PackedVector2Array)[-1]
				air_n += 1
		var dock: bool = MapDocks.dock_of(t) >= 0
		if dock and city == "" and t.distance_to(home) > 1.0 and not MapNoFly.NATIONS.has(MapData.nation_at_img(t)):
			city = label
			if air_n != 1 or MapDocks.dock_of(air_end) != MapDocks.dock_of(t):
				bad.append("%s %s" % [label, str(_rates(legs))])
		elif not dock and wild == "":
			wild = label
			var near: int = TripPlanner._nearest_landing(s, tree, t)
			var at: Vector2 = s.landings[near]["pos"] if near >= 0 else Vector2(-1, -1)
			if air_n != 1 or air_end.distance_to(at) > TripPlanner.STATION_LAND_PX or legs.size() < 2:
				bad.append("%s end %s nearest %s %s" % [label, str(air_end), str(at), str(_rates(legs))])
	TestFixtures.check(res, "an airship trip to the city %s lands inside it; one to %s lands at the dock nearest it"
		% [city, wild], city != "" and wild != "" and bad.is_empty(), str(bad))


#AirshipTimeline on fixed legs: out flight, hover at the dock until the return, the return flight, a ferry home with no
#return, the same pose for the same minute, and a fetch flight that reaches the dock as the return starts.
static func _case_timeline(res: Dictionary) -> void:
	var hall: Vector2 = Vector2(0, 0)
	var dock: Vector2 = Vector2(100, 0)
	var out: Array = [{"mode": &"air", "minutes": 100, "from_img": hall, "to_img": dock},
		{"mode": &"road", "minutes": 50, "from_img": dock, "to_img": Vector2(120, 0)}]
	var back: Array = [{"mode": &"road", "minutes": 50, "from_img": Vector2(120, 0), "to_img": dock},
		{"mode": &"air", "minutes": 100, "from_img": dock, "to_img": hall}]
	var walk: Array = [{"mode": &"road", "minutes": 150, "from_img": hall, "to_img": Vector2(120, 0)}]
	var cases: Array = [
		["out flight at minute 50", AirshipTimeline.at(out, back, 0, 1000, 50), AirshipTimeline.State.OUT, Vector2(50, 0)],
		["hover at the dock between landing and return", AirshipTimeline.at(out, back, 0, 1000, 500),
			AirshipTimeline.State.HOVER, dock],
		["return flight at minute 1100", AirshipTimeline.at(out, back, 0, 1000, 1100),
			AirshipTimeline.State.BACK, Vector2(50, 0)],
		["home after the return", AirshipTimeline.at(out, back, 0, 1000, 1200), AirshipTimeline.State.HOME, hall],
		["ferry home with no return", AirshipTimeline.at(out, [], 0, 0, 150), AirshipTimeline.State.FERRY, Vector2(50, 0)],
		["home after the ferry", AirshipTimeline.at(out, [], 0, 0, 250), AirshipTimeline.State.HOME, hall],
		["fetch flight under way", AirshipTimeline.at(walk, back, 0, 1000, 1000), AirshipTimeline.State.OUT, Vector2(50, 0)],
		["fetch flight at the dock as the return starts", AirshipTimeline.at(walk, back, 0, 1000, 1050),
			AirshipTimeline.State.BACK, dock],
		["home before the fetch flight", AirshipTimeline.at(walk, back, 0, 1000, 900), AirshipTimeline.State.HOME, hall]]
	var bad: Array[String] = []
	for c: Array in cases:
		var pose: Dictionary = c[1]
		if int(pose["state"]) != int(c[2]) or (pose["pos"] as Vector2).distance_to(c[3]) > AIR_END_TOL_PX:
			bad.append("%s: %s" % [c[0], str(pose)])
	if AirshipTimeline.at(out, back, 0, 1000, 500) != AirshipTimeline.at(out, back, 0, 1000, 500):
		bad.append("same minute differs")
	TestFixtures.check(res, "airship timeline gives out, hover, return, ferry and fetch poses on fixed legs",
		bad.is_empty(), str(bad))


#On six fixed targets an air trip that leaves the dock pair lands at the landing nearest the target and rides the
#searched ground of that landing to the target.
static func _case_air_ground(res: Dictionary, home: Vector2) -> void:
	var s: MapAirLandings.AirSet = _air_set(MapAirLandings.SET_ALL)
	if s == null:
		TestFixtures.skip(res, "the ground of the nearest landing", "no air landings")
		return
	var tree: Dictionary = RouteMeasure.air_tree(MapAirLandings.SET_ALL, home)
	var net: RouteNetwork = MapData.routes()
	var bad: Array[String] = []
	var landed: int = 0
	for t: Vector2 in GROUND_TARGETS:
		var a: Dictionary = TripPlanner.air_plan(s, net, tree, home, t, false, AIR)
		var legs: Array = a.get("legs", [])
		if not bool(a["ok"]) or legs.size() < 2:
			continue
		landed += 1
		var only: int = TripPlanner._nearest_landing(s, tree, t)
		var ends: Array[Dictionary] = RouteMeasure.entry_walks(t, false, false, TripPlanner.ROAD_MASK)
		var g: Dictionary = TripPlanner._landing_ground(net, s.landings[only], t, ends, false)
		var same: bool = not g.is_empty() and var_to_str(legs.slice(1)) == var_to_str(g["legs"])
		if not same or (legs[0]["to_img"] as Vector2) != (g["at"] as Vector2):
			bad.append("%s landing %d %s" % [str(t), only, _rates(legs)])
	TestFixtures.check(res, "%d air trips land at the landing nearest the target and ride its searched ground" % landed,
		landed > 0 and bad.is_empty(), str(bad))
	var off: Array[String] = []
	for i: int in s.landings.size():
		var node: int = TripPlanner._landing_node(net, s.landings[i])
		if node < 0:
			continue
		var px: float = RouteMeasure.node_img(node).distance_to(s.landings[i]["pos"] as Vector2)
		if px > TripPlanner.STATION_LAND_PX:
			off.append("landing %d node %d %.2f px" % [i, node, px])
	TestFixtures.check(res, "every dock landing with a node lies within %.1f px of it" % TripPlanner.STATION_LAND_PX,
		off.is_empty(), str(off))
	_case_air_stations(res, s, net, home)


#Each dock landing taken as the landing of a flight from home to the nearest named target: the air leg ends where the
#first ground leg starts and the legs join from home to the target; a landing with no ground to the target takes its
#settlement node as the start of an empty ground part, and the flight ends on that node.
static func _case_air_stations(res: Dictionary, s: MapAirLandings.AirSet, net: RouteNetwork, home: Vector2) -> void:
	var bad: Array[String] = []
	var count: int = 0
	for i: int in s.landings.size():
		var l: Dictionary = s.landings[i]
		if String(l["kind"]) != "dock":
			continue
		var pos: Vector2 = l["pos"]
		var t: Vector2 = Vector2(-1, -1)
		for row: Variant in NAMED_TARGETS:
			var p: Vector2 = (row as Array)[1]
			if t.x < 0.0 or p.distance_to(pos) < t.distance_to(pos):
				t = p
		var ends: Array[Dictionary] = RouteMeasure.entry_walks(t, false, false, TripPlanner.ROAD_MASK)
		var g: Dictionary = TripPlanner._landing_ground(net, l, t, ends, false)
		if g.is_empty():
			var node: int = net.node_for_settlement(StringName(str(l["ref"])))
			if node < 0:
				bad.append("landing %d no ground to %s and no settlement node" % [i, str(t)])
				continue
			g = {"legs": [] as Array[Dictionary], "at": RouteMeasure.node_img(node), "node": node}
			t = g["at"]
		count += 1
		var legs: Array[Dictionary] = TripPlanner.landed_legs(s, PackedVector2Array([home, pos]), g, AIR)
		var why: String = _join_fault(legs, home, t)
		if why != "":
			bad.append("landing %d %s" % [i, why])
	if count == 0 and bad.is_empty():
		TestFixtures.skip(res, "a flight forced onto a dock landing", "no dock landing")
		return
	TestFixtures.check(res, "a flight forced onto each of %d dock landings ends where its ground legs start" % count,
		bad.is_empty(), str(bad))


#Air landing load, the cold air tree of home and the cold airship trips of the target loop (air_ms in total, air_slow the
#[name, ms] of the slowest single trip).
static func _case_air_timing(res: Dictionary, home: Vector2, air_ms: int, air_slow: Array) -> void:
	var t0: int = Time.get_ticks_msec()
	var loaded: MapAirLandings = MapAirLandings.load_baked()
	var load_ms: int = Time.get_ticks_msec() - t0
	RouteMeasure.reset()
	t0 = Time.get_ticks_msec()
	var tree: Dictionary = RouteMeasure.air_tree(RouteMeasure.air_key(-1), home)
	var tree_ms: int = Time.get_ticks_msec() - t0
	TestFixtures.check(res, "the air landings load, the home air tree is searched and the cold airship trips finish "
		+ "within %d ms" % int(AIR_COLD_BOUND_MS), loaded != null and not tree.is_empty()
		and float(air_ms) < AIR_COLD_BOUND_MS, "load %d ms tree %d ms cold %d ms" % [load_ms, tree_ms, air_ms])
	TestFixtures.check(res, "the slowest cold airship trip finishes within %d ms" % int(AIR_TRIP_BOUND_MS),
		float(air_slow[1]) < AIR_TRIP_BOUND_MS, "%s %d ms" % [String(air_slow[0]), int(air_slow[1])])


static func _air_set(key: String) -> MapAirLandings.AirSet:
	var air: MapAirLandings = RouteMeasure.air_landings()
	return air.air_set(key) if air != null else null


#Empty when r is ok, starts with air legs whose pts stay clear in s and clear the nations of avoid by least_clear, lands
#within AIR_END_TOL_PX of a reach landing (the node of a road or station landing) and ends on the ground.
static func _air_landing_fault(r: Dictionary, s: MapAirLandings.AirSet, nat: PackedByteArray, w: int,
		avoid: Array[int]) -> String:
	if not bool(r["ok"]):
		return String(r["reason"])
	var legs: Array = r["legs"]
	if legs.is_empty() or StringName((legs[0] as Dictionary)["mode"]) != &"air":
		return "starts %s" % str(_rates(legs))
	if StringName((legs[legs.size() - 1] as Dictionary)["mode"]) == &"air":
		return "ends in the air"
	var segs: PackedVector2Array = PackedVector2Array()
	var end: Vector2 = Vector2.ZERO
	for leg: Dictionary in legs:
		if StringName(leg["mode"]) != &"air":
			break
		var pts: PackedVector2Array = leg["pts"]
		for i: int in range(1, pts.size()):
			if not s.clear(pts[i - 1], pts[i]):
				return "segment %s %s not clear" % [str(pts[i - 1]), str(pts[i])]
			segs.append_array(PackedVector2Array([MapSpace.img_to_map(pts[i - 1]), MapSpace.img_to_map(pts[i])]))
		end = leg["to_img"]
	var low: float = BakeAirLandings.lowest(segs, nat, w, avoid)
	if low < BakeAirLandings.least_clear():
		return "clearance %.2f px" % low
	var net: RouteNetwork = MapData.routes()
	var near: float = INF
	for l: Dictionary in s.landings:
		if not bool(l["reach"]):
			continue
		var node: int = TripPlanner._landing_node(net, l)
		var at: Vector2 = RouteMeasure.node_img(node) if node >= 0 else l["pos"]
		near = minf(near, at.distance_to(end))
	if near > AIR_END_TOL_PX:
		return "lands %.3f px from a reach landing" % near
	for i: int in range(1, legs.size()):
		if Vector2((legs[i - 1] as Dictionary)["to_img"]) != Vector2((legs[i] as Dictionary)["from_img"]):
			return "leg %d ends %s, leg %d starts %s" % [i - 1, str((legs[i - 1] as Dictionary)["to_img"]), i,
				str((legs[i] as Dictionary)["from_img"])]
	return ""


#True when legs read: air legs, then caravan road legs and foot walks.
static func _air_then_ground(legs: Array) -> bool:
	var air: bool = true
	for leg: Dictionary in legs:
		if StringName(leg["mode"]) == &"air":
			if not air or String(leg["rate_key"]) != AIR or not leg.has("pts"):
				return false
			continue
		air = false
		var rate: String = leg["rate_key"]
		if not ((rate == TripPlanner.ROAD_KEY and StringName(leg["mode"]) == &"road")
				or (rate == TripPlanner.WALK_KEY and leg.has("pts"))):
			return false
	return not legs.is_empty()


#Empty when the air leg home h mirrors the leg out o: ends and nodes swapped, km and minutes kept, pts reversed and w
#the km flown from the far end.
static func _air_mirror_fault(o: Dictionary, h: Dictionary) -> String:
	if StringName(h["mode"]) != &"air" or h["rate_key"] != o["rate_key"] or float(h["km"]) != float(o["km"]) \
			or int(h["minutes"]) != int(o["minutes"]) or int(h["from_node"]) != int(o["to_node"]) \
			or int(h["to_node"]) != int(o["from_node"]) or Vector2(h["from_img"]) != Vector2(o["to_img"]) \
			or Vector2(h["to_img"]) != Vector2(o["from_img"]):
		return "ends"
	var pts: PackedVector2Array = (o["pts"] as PackedVector2Array).duplicate()
	pts.reverse()
	var w_out: PackedFloat32Array = o["w"]
	var w_home: PackedFloat32Array = h["w"]
	if h["pts"] != pts or w_home.size() != w_out.size():
		return "pts"
	var n: int = w_out.size()
	for i: int in n:
		if not is_equal_approx(w_home[i], w_out[n - 1] - w_out[n - 1 - i]):
			return "w"
	return ""

#A foot trip to the Flykst outskirts from its edge start: the map trip leaves from the stored start point and its leg
#home ends there, and the halt lists of the stored trip inputs equal those of a full map view rebuild of the same link.
static func _case_edge_start(res: Dictionary) -> void:
	var hall: Vector2 = LocationPoint.home().img_px
	var start: Vector2 = LocationPoint.trip_start(FLYKST_OUTSKIRTS, "foot")
	var trip_in: Dictionary = {"depart": EDGE_DEPART, "start_img": start, "target_img": FLYKST_OUTSKIRTS,
		"travel_mode": "foot", "return_mode": "foot", "placed": true, "foot_exempt": false, "out_legs": [],
		"back_legs": [], "travel_min": -1, "back_min": -1}
	var job: Dictionary = MapMercVehicles.trip_job(_edge_link(trip_in, -1))
	while MapMercVehicles.trip_step(job):
		pass
	var out_pts: PackedVector2Array = job["paths"][0]["pts"]
	var back_pts: PackedVector2Array = job["paths"][1]["pts"]
	var back_end: Vector2 = back_pts[back_pts.size() - 1] if not back_pts.is_empty() else hall
	TestFixtures.check(res, "an edge start trip leaves from the start point and its leg home ends at the same point",
		start != hall and not out_pts.is_empty() and out_pts[0] == start and back_end.distance_to(start) < EDGE_END_TOL_PX,
		"hall %s start %s back end %s" % [hall, start, back_end])
	var back_start: int = EDGE_DEPART + int(job["paths"][0]["minutes"]) + EDGE_WORK_MIN
	var stored: Array = [HaltPlan.trip_halts(trip_in, 0), HaltPlan.trip_halts(trip_in, 1, back_start)]
	var full: Array = []
	for side: int in 2:
		var mv: MapMercVehicles = MapMercVehicles.new()
		mv.rebuild([_edge_link(trip_in, back_start if side == 1 else -1)])
		full.append(HaltPlan.side_halts(mv.planned_legs(0), side))
	print("EDGE START HALTS: out %d home %d" % [(stored[0] as Array).size(), (stored[1] as Array).size()])
	TestFixtures.check(res, "an edge start trip holds the pinned nights and its halt lists equal a full map view rebuild",
		(stored[0] as Array).size() == EDGE_OUT_NIGHTS and (stored[1] as Array).size() == EDGE_HOME_NIGHTS
			and stored[0] == full[0] and stored[1] == full[1],
		"stored %d/%d full %d/%d" % [(stored[0] as Array).size(), (stored[1] as Array).size(),
		(full[0] as Array).size(), (full[1] as Array).size()])


#Map party link of trip_in under entry id 0 with its leg home started at back_start (-1: not started).
static func _edge_link(trip_in: Dictionary, back_start: int) -> Dictionary:
	var run: ActiveRun = ActiveRun.new()
	run.depart_minute = int(trip_in["depart"])
	var link: Dictionary = trip_in.duplicate()
	link["mode"] = String(trip_in["travel_mode"])
	link["entry_id"] = 0
	link["run"] = run
	link["back_start"] = back_start
	return link


#The cold trips to the record point targets equal the trips with the trip access table off; prints the grid walks each
#trip searches with the table on and off, the caches reset before each.
static func _case_record_targets(res: Dictionary, home: Vector2, cold: Dictionary) -> void:
	var diffs: Array[String] = []
	var counts: Array[String] = []
	for row: Variant in NAMED_TARGETS:
		var label: String = (row as Array)[0]
		if not RECORD_TARGETS.has(label):
			continue
		var t: Vector2 = (row as Array)[1]
		for mode: String in TRIP_MODES:
			var on: Array = _trip_searches(mode, home, t, true)
			var off: Array = _trip_searches(mode, home, t, false)
			var a: Dictionary = cold[[mode, t]]
			var b: Dictionary = off[1]
			if bool(a["ok"]) != bool(b["ok"]) or String(a["reason"]) != String(b["reason"]) \
					or int(a["minutes"]) != int(b["minutes"]) or not is_equal_approx(float(a["km"]), float(b["km"])) \
					or (a["legs"] as Array).size() != (b["legs"] as Array).size() or on[1] != a:
				diffs.append("%s %s %s/%s min %d/%d" % [mode, label, String(a["reason"]), String(b["reason"]),
					int(a["minutes"]), int(b["minutes"])])
			counts.append("%s %s on %d off %d" % [mode, label, int(on[0]), int(off[0])])
	RouteMeasure.reset()
	TestFixtures.check(res, "the trips to Ridge Mpevan and Effarswyd equal the trips with the trip access table off",
		diffs.is_empty() and counts.size() == RECORD_TARGETS.size() * TRIP_MODES.size(), "%s; walk searches %s" % [
		str(diffs), ", ".join(counts)])


#[grid walks searched, result] of one trip from home to t with the caches reset; on switches the trip access table.
static func _trip_searches(mode: String, home: Vector2, t: Vector2, on: bool) -> Array:
	RouteMeasure.use_trip_access(on)
	RouteMeasure.reset()
	var before: int = RouteMeasure.walk_searches()
	var r: Dictionary = RouteMeasure.trip(mode, home, t)
	var n: int = RouteMeasure.walk_searches() - before
	RouteMeasure.use_trip_access(true)
	return [n, r]


#mode_minutes_of of the first HALL_TARGETS named targets, each after a reset alone and all after a reset and the warm of
#the hall side, at the default hall and the first site of each of HALL_NATIONS; prints the warm time per class and
#the narrow skips of the cold pass.
static func _case_hall_minutes(res: Dictionary) -> void:
	var sites: Array[Dictionary] = [GuildHallSetup.default_site()]
	for nation_name: String in HALL_NATIONS:
		var list: Array[Dictionary] = GuildSites.sites(GuildSites.nation_id(nation_name))
		if not list.is_empty():
			sites.append(list[0])
	var points: Array[ResolvedLocation] = []
	for i: int in mini(HALL_TARGETS, NAMED_TARGETS.size()):
		var pt: ResolvedLocation = ResolvedLocation.new()
		pt.img_px = (NAMED_TARGETS[i] as Array)[1]
		points.append(pt)
	var equal: int = 0
	var total: int = 0
	var notes: PackedStringArray = []
	for site: Dictionary in sites:
		FootRouteTests._place_hall(site)
		var cold: Array[Dictionary] = []
		var skips0: int = RouteMeasure.narrow_skips()
		for pt: ResolvedLocation in points:
			RouteMeasure.reset()
			cold.append(GenPosting.mode_minutes_of(pt))
		var skips: int = RouteMeasure.narrow_skips() - skips0
		RouteMeasure.reset()
		var home: Vector2 = LocationPoint.home().img_px
		var bits: int = MapWallGates.bits()
		var warm_ms: PackedInt32Array = []
		for exempt: bool in [false, true]:
			var t0: int = Time.get_ticks_usec()
			RouteMeasure.warm_start(home, exempt, 0)
			if bits != 0:
				RouteMeasure.warm_start(home, exempt, bits)
			warm_ms.append(int((Time.get_ticks_usec() - t0) / 1000))
		for i: int in points.size():
			total += 1
			equal += 1 if GenPosting.mode_minutes_of(points[i]) == cold[i] else 0
		notes.append("hall %s: warm %d ms normal, %d ms exempt, %d narrow skips over %d targets" % [str(home),
			warm_ms[0], warm_ms[1], skips, points.size()])
	FootRouteTests._clear_hall()
	TestFixtures.check(res, "hall warm: mode_minutes_of after reset and warm equals mode_minutes_of after reset alone",
		sites.size() == HALL_SITES and total == HALL_SITES * HALL_TARGETS and equal == total,
		"%d of %d; %s" % [equal, total, "; ".join(notes)])


#Trips of every row of TRIP_MODES and their trips back from each bound hall to its targets, both classes, gate bits 0
#and every gate open: after the hall warm (the target lists asked bounded) against trips in which every target list is
#asked whole first, so no ask is bounded.
static func _case_bounded_trips(res: Dictionary) -> void:
	var open: int = (1 << MapWallGates.count()) - 1
	var total: int = 0
	var equal: int = 0
	var notes: PackedStringArray = []
	for h: int in FootRouteTests.BOUND_HALLS.size():
		var site: Dictionary = FootRouteTests._bound_site(FootRouteTests.BOUND_HALLS[h])
		if site.is_empty():
			continue
		FootRouteTests._place_hall(site)
		var home: Vector2 = LocationPoint.home().img_px
		var targets: Array = FootRouteTests.BOUND_TARGETS[h]
		var diff: PackedStringArray = []
		for exempt: bool in [false, true]:
			for gates: int in [0, open]:
				RouteMeasure.reset()
				RouteMeasure.warm_start(home, exempt, gates)
				var got: Array[Dictionary] = []
				for t: Vector2 in targets:
					for mode: String in TRIP_MODES:
						var out: Dictionary = RouteMeasure.trip(mode, home, t, exempt, -1, gates)
						got.append(out)
						got.append(_back_under(out, exempt, gates))
				RouteMeasure.reset()
				var i: int = 0
				for t: Vector2 in targets:
					for mode: String in TRIP_MODES:
						RouteMeasure._entry_memo.clear()
						RouteMeasure._trip_memo.clear()
						RouteMeasure._foot_memo.clear()
						RouteMeasure.entry_walks(t, false, exempt, TripPlanner.ROAD_MASK, -1, {}, gates)
						var out: Dictionary = RouteMeasure.trip(mode, home, t, exempt, -1, gates)
						var back: Dictionary = _back_under(out, exempt, gates)
						for pair: Array in [[out, got[i]], [back, got[i + 1]]]:
							total += 1
							equal += 1 if pair[0] == pair[1] else 0
							if pair[0] != pair[1] and diff.size() < FAILED_MAX:
								diff.append("%s %s %s %d" % [mode, str(t), str(exempt), gates])
						i += 2
		var hall: String = FootRouteTests.BOUND_HALLS[h] if FootRouteTests.BOUND_HALLS[h] != "" else "default"
		notes.append("%s: %s" % [hall, ", ".join(diff)])
	FootRouteTests._clear_hall()
	var want: int = 0
	for targets: Array in FootRouteTests.BOUND_TARGETS:
		want += targets.size() * TRIP_MODES.size() * 8
	TestFixtures.check(res, "bounded list: caravan, horse, train and airship trips and their trips back equal those of "
		+ "a fresh unbounded state", total == want and equal == total, "%d of %d; %s" % [equal, total,
		"; ".join(notes)])


#TripPlanner.back of out with the gate bits gates in force.
static func _back_under(out: Dictionary, exempt: bool, gates: int) -> Dictionary:
	var prev: int = RouteMeasure._gate_enter(gates)
	var back: Dictionary = TripPlanner.back(out, exempt)
	RouteMeasure._gate_leave(prev)
	return back


#A walk leg between point and node as TripPlanner legs carry it, out of the point when outward.
static func _walk_leg(point: Vector2, node: int, outward: bool) -> Dictionary:
	var n_img: Vector2 = RouteMeasure.node_img(node)
	return {"from_node": -1 if outward else node, "to_node": node if outward else -1,
		"from_img": point if outward else n_img, "to_img": n_img if outward else point}


#Walks home of legs at the Miliim hall: a node beyond DIRECT_BLOCKS, a node outside the nearest list, and an anchor
#whose road list has kept and skipped rows.
static func _case_walk_home(res: Dictionary) -> void:
	var net: RouteNetwork = MapData.routes()
	var site: Dictionary = FootRouteTests._bound_site(FootRouteTests.HALL_MILIIM)
	if site.is_empty():
		TestFixtures.check(res, "bounded list: the walk home of a leg to a node beyond the direct range equals the entry "
			+ "walk of that node", false, "no Miliim site")
		return
	FootRouteTests._place_hall(site)
	var far: Array = []
	for t: Vector2 in FootRouteTests.BOUND_TARGETS[0]:
		for id: int in RouteMeasure.nearest_foot_nodes(net, t, TripPlanner.ROAD_MASK):
			var gap: float = Vector2(RouteMeasure.snap_block(t) - RouteMeasure.snap_block(RouteMeasure.node_img(id))).length()
			if far.is_empty() and gap > RouteMeasure.DIRECT_BLOCKS:
				far = [t, id]
	var home_leg: Dictionary = {}
	var listed: Dictionary = {}
	if not far.is_empty():
		RouteMeasure.reset()
		home_leg = TripPlanner._walk_home(_walk_leg(far[0], int(far[1]), false), false)
		RouteMeasure.reset()
		for e: Dictionary in RouteMeasure.entry_walks(far[0], true, false, TripPlanner.ROAD_MASK):
			if int(e["node"]) == int(far[1]):
				listed = e["leg"]
	TestFixtures.check(res, "bounded list: the walk home of a leg to a node beyond the direct range equals the entry "
		+ "walk of that node", not far.is_empty() and not listed.is_empty() and home_leg == listed,
		"%s; listed %s, equal %s" % [str(far), not listed.is_empty(), home_leg == listed])
	var outside: int = -1
	var t0: Vector2 = FootRouteTests.BOUND_TARGETS[0][0]
	var near: PackedInt32Array = RouteMeasure.nearest_foot_nodes(net, t0, TripPlanner.ROAD_MASK)
	for id: int in net.nodes.size():
		var gap: float = Vector2(RouteMeasure.snap_block(t0) - RouteMeasure.snap_block(RouteMeasure.node_img(id))).length()
		if outside < 0 and not near.has(id) and gap > RouteMeasure.DIRECT_BLOCKS \
				and TripPlanner.is_road_node(net, id):
			outside = id
	var none: Dictionary = TripPlanner._walk_home(_walk_leg(t0, outside, false), false) if outside >= 0 else {"x": 1}
	TestFixtures.check(res, "bounded list: the walk home of a leg whose node is outside the nearest list of the point "
		+ "comes from the point walk and is empty beyond 128 blocks", outside >= 0 and none.is_empty(),
		"node %d, empty %s" % [outside, none.is_empty()])
	var t: TripAccess = RouteMeasure.trip_access()
	var mixed: Array = []
	if t != null:
		for a: int in t.anchors.size():
			if not mixed.is_empty():
				break
			var p: Vector2 = t.anchors[a]
			var kept: int = -1
			var skipped: int = 0
			for id: int in RouteMeasure.nearest_foot_nodes(net, p, TripPlanner.ROAD_MASK):
				if RouteMeasure.node_img(id) == p:
					continue
				var r: int = t.entry_row(a, id, true, false)
				if r >= 0 and RouteMeasure.access_row_kept(t, r):
					kept = id if kept < 0 else kept
				else:
					skipped += 1
			if kept >= 0 and skipped > 0:
				mixed = [p, kept]
	var mixed_leg: Dictionary = {}
	var mixed_ref: Dictionary = {}
	if not mixed.is_empty():
		RouteMeasure.reset()
		mixed_leg = TripPlanner._walk_home(_walk_leg(mixed[0], int(mixed[1]), false), false)
		RouteMeasure.reset()
		for e: Dictionary in RouteMeasure.entry_walks(mixed[0], true, false, TripPlanner.ROAD_MASK):
			if int(e["node"]) == int(mixed[1]):
				mixed_ref = e["leg"]
	FootRouteTests._clear_hall()
	TestFixtures.check(res, "bounded list: at an anchor whose list has one kept and one skipped row, the walk home "
		+ "equals the searched leg of a fresh unbounded state", not mixed.is_empty() and not mixed_ref.is_empty()
		and mixed_leg == mixed_ref, "%s; equal %s" % [str(mixed), mixed_leg == mixed_ref])


#Walk searches and closed cells of a posting to each slow Miliim target after the hall warm.
static func _case_slow_closed(res: Dictionary) -> void:
	var site: Dictionary = FootRouteTests._bound_site(FootRouteTests.HALL_MILIIM)
	if site.is_empty():
		TestFixtures.check(res, "bounded list: after the hall warm, a posting to each of the two slow Miliim targets "
			+ "closes no walk search of more than %d cells" % FootRouteTests.CLOSED_BAR, false, "no Miliim site")
		return
	FootRouteTests._place_hall(site)
	var home: Vector2 = LocationPoint.home().img_px
	var bits: int = MapWallGates.bits()
	RouteMeasure.reset()
	for exempt: bool in [false, true]:
		RouteMeasure.warm_start(home, exempt, 0)
		if bits != 0:
			RouteMeasure.warm_start(home, exempt, bits)
	var most: int = 0
	var searched: int = 0
	var notes: PackedStringArray = []
	for img: Vector2 in FootRouteTests.MILIIM_SLOW:
		var pt: ResolvedLocation = ResolvedLocation.new()
		pt.img_px = img
		RouteMeasure.take_closed_peak()
		var s0: int = RouteMeasure.walk_searches()
		var c0: int = RouteMeasure.walk_closed()
		GenPosting.mode_minutes_of(pt)
		var peak: int = RouteMeasure.take_closed_peak()
		most = maxi(most, peak)
		searched += 1 if RouteMeasure.walk_searches() > s0 else 0
		notes.append("%s: %d searches, %d cells closed, most %d in one" % [str(img), RouteMeasure.walk_searches() - s0,
			RouteMeasure.walk_closed() - c0, peak])
	FootRouteTests._clear_hall()
	TestFixtures.check(res, "bounded list: after the hall warm, a posting to each of the two slow Miliim targets closes "
		+ "no walk search of more than %d cells" % FootRouteTests.CLOSED_BAR, most <= FootRouteTests.CLOSED_BAR
		and searched == FootRouteTests.MILIIM_SLOW.size(), "; ".join(notes))
