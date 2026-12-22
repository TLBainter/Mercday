class_name HaltPlanCases extends RefCounted
#Night halt plan cases on real trips from the hall, the town zone owner lookup on the baked map, and settlement ids.

#Trips per mode: the first settlements in file order the mode reaches from the hall and back.
const SAMPLES: int = 3
const HOME_CLEAR_PX: float = 60.0
#Per mode over its SAMPLES out legs: plan quads, halt quads, quad minutes from the leg start summed, quad path w summed
#in tenths.
const PLAN_FOOT: Vector4i = Vector4i(380, 164, 29491738, 247955079)
const PLAN_HORSE: Vector4i = Vector4i(120, 38, 2143186, 16973563)
const PLAN_CARAVAN: Vector4i = Vector4i(261, 106, 12836591, 108577903)
#Per mode over its SAMPLES out legs: logic nights, nights spent in a town.
const NIGHTS_FOOT: Vector2i = Vector2i(166, 77)
const NIGHTS_HORSE: Vector2i = Vector2i(38, 22)
const NIGHTS_CARAVAN: Vector2i = Vector2i(106, 50)
#Path px either side of the city label on the probe path of the night rule cases, one path w per px.
const PROBE_PX: float = 40.0
#Baked map: element blocks, element blocks whose centre owner_at and the settlement mask name differently, and
#settlements.json rows.
const OWNER_BLOCKS: int = 122762
const OWNER_MASK_MISS: int = 181
const SETTLEMENT_ROWS: int = 137
#Every OUTSIDE_STRIDE-th block with no element within the gap cap is probed for an owner.
const OUTSIDE_STRIDE: int = 97
#Settlements in file order tried for the train trip of the train cases.
const TRAIN_TRIES: int = 40

static var _train: Dictionary = {}


static func run_all(res: Dictionary) -> void:
	_case_night_rules(res)
	_case_plans(res)
	_case_owner(res)
	_case_ids(res)
	_case_home_point(res)
	_case_stored_halts(res)
	_case_arrival_bound(res)
	_case_carried_routes(res)
	_case_carried_stamps(res)
	_case_carried_chain(res)
	_case_plan_trips(res)
	_case_train_covers(res)
	_case_train_halts(res)


#The first settlement in file order past HOME_CLEAR_PX from the hall whose foot trip start lies off the hall and that
#foot reaches from there and back; Vector2.INF when none does.
static func foot_target() -> Vector2:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + MapSettlements.JSON_FILE)
	var rows: Array = ((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array
	var hall: Vector2 = MapPartyLinks.home_img()
	for r: Dictionary in rows:
		var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
		var edge: Vector2 = LocationPoint.trip_start(t, "foot")
		if t.distance_to(hall) <= HOME_CLEAR_PX or edge == hall:
			continue
		if bool(RouteMeasure.measure(edge, t, "foot")["ok"]) and bool(RouteMeasure.measure(t, edge, "foot")["ok"]):
			return t
	return Vector2.INF


#A trip out by train from the hall with a foot leg home: the leg home the halt lists are built from runs from the
#target to the home point of the trip inputs, and inputs without a home point end it at the start point.
static func _case_home_point(res: Dictionary) -> void:
	var t: Vector2 = foot_target()
	var start: Vector2 = LocationPoint.trip_start(t, "train")
	var home: Vector2 = LocationPoint.trip_start(t, "foot")
	var trip_in: Dictionary = {"depart": TrynnCalendar.START_MINUTE, "start_img": start, "home_img": home,
		"target_img": t, "travel_mode": "train", "return_mode": "foot", "placed": true, "foot_exempt": false,
		"out_legs": [], "back_legs": [], "travel_min": -1, "back_min": -1}
	var found: bool = t != Vector2.INF and start != home
	var mixed: Vector4 = _home_ends(trip_in) if found else Vector4.INF
	trip_in.erase("home_img")
	var bare: Vector4 = _home_ends(trip_in) if found else Vector4.INF
	TestFixtures.check(res, "halt lists: the leg home of a mixed-mode trip ends at the home point",
		found and Vector2(mixed.x, mixed.y) == t and Vector2(mixed.z, mixed.w) == home,
		"target %s start %s home %s ends %s" % [t, start, home, mixed])
	TestFixtures.check(res, "halt lists: a trip_in without a home point ends at the start point",
		found and Vector2(bare.x, bare.y) == t and Vector2(bare.z, bare.w) == start,
		"target %s start %s ends %s" % [t, start, bare])


#First and last point of the routed leg home of the halt list link of trip_in; Vector4.INF when it does not route.
static func _home_ends(trip_in: Dictionary) -> Vector4:
	var link: Dictionary = HaltPlan._trip_link(trip_in, 1, TrynnCalendar.START_MINUTE + HaltPlan.DAY_MIN)
	var job: Dictionary = MapMercVehicles.trip_job(link, 2)
	while MapMercVehicles.trip_step(job):
		pass
	var path: Dictionary = job["paths"][1]
	var pts: PackedVector2Array = path.get("pts", PackedVector2Array())
	if not bool(path.get("ok", false)) or pts.is_empty():
		return Vector4.INF
	return Vector4(pts[0].x, pts[0].y, pts[pts.size() - 1].x, pts[pts.size() - 1].y)


#A foot trip to foot_target planned with no stored list: a halt list handed to the view after the link is made decides
#the next night halt the zone rule leaves in sight, and a list with the same built bits keeps the cached hide spans.
static func _case_stored_halts(res: Dictionary) -> void:
	var t: Vector2 = foot_target()
	var run: ActiveRun = ActiveRun.new()
	run.entry_id = 5
	run.team = MapVehicleCases.party(4)
	run.depart_minute = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, HaltPlan.DAY_MIN) \
		+ HaltPlan.DAY_MIN + 480
	var none: Array[Dictionary] = []
	var link: Dictionary = {"entry_id": 5, "run": run, "target_img": t, "start_img": LocationPoint.trip_start(t, "foot"),
		"mode": "foot", "return_mode": "foot", "placed": true, "back_start": -1,
		"halts": {"out": none, "back": none.duplicate(), "built": 0}}
	var mv: MapMercVehicles = MapMercVehicles.new()
	if t != Vector2.INF:
		mv.rebuild([link])
	var trip: Dictionary = mv._trips.get(5, {})
	var plan: Array = (trip.get("plans", {}) as Dictionary).get(0, [])
	var q: PackedVector4Array = plan[1] if plan.size() == 2 else PackedVector4Array()
	var at: float = NAN
	var night: int = 0
	for e: Vector4 in q:
		var mid: float = (e.x + e.y) * 0.5
		if absf(e.w - e.z) > HaltPlan.W_EPS or not HaltPlan.night_at(mid):
			continue
		if not MapMercVehicles._hidden(trip, 0, &"foot", MapVehicleConst.State.OUT, mid, link["halts"]):
			at = mid
			night = int(mid) - posmod(int(mid) - MapVehicleConst.NIGHT_HALT_FROM, HaltPlan.DAY_MIN)
			break
	var listed: Array[Dictionary] = [{"night": night, "town": "listed", "w": 0.0}]
	var found: bool = not is_nan(at)
	mv.take_halts({5: {"out": listed, "back": none.duplicate(), "built": 1}})
	var held: Dictionary = mv._links.get(5, {}).get("halts", {})
	var hidden: bool = found and MapMercVehicles._hidden(trip, 0, &"foot", MapVehicleConst.State.OUT, at, held)
	TestFixtures.check(res, "stored halts: a list built after the link is made hides the next town night without a rebuild",
		found and hidden and held.get("out", []) == listed and is_same(mv._trips.get(5, {}), trip),
		"night %d at %.1f hidden %s" % [night, at, hidden])
	var cached: PackedVector2Array = (trip.get("hide", {}) as Dictionary).get(0, PackedVector2Array())
	var open: Array[Dictionary] = [{"night": night, "town": "", "w": 0.0}]
	mv.take_halts({5: {"out": open, "back": none.duplicate(), "built": 1}})
	var kept: Dictionary = mv._links.get(5, {}).get("halts", {})
	TestFixtures.check(res, "stored halts: unchanged built bits keep the cached hide spans",
		hidden and not cached.is_empty() and kept.get("out", []) == open
		and (trip.get("hide", {}) as Dictionary).get(0, PackedVector2Array()) == cached
		and MapMercVehicles._hidden(trip, 0, &"foot", MapVehicleConst.State.OUT, at, kept),
		"cached %s" % cached)


#A halt quad that starts at or after the logic arrival of the leg is not hidden by the last listed night, as halts_of
#leaves such quads out; a halt before the arrival on that night still is.
static func _case_arrival_bound(res: Dictionary) -> void:
	var n: float = float(TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, HaltPlan.DAY_MIN)
		+ MapVehicleConst.NIGHT_HALT_FROM)
	var q: PackedVector4Array = PackedVector4Array([Vector4(n - 120.0, n, 0.0, 10.0), Vector4(n, n + 60.0, 10.0, 10.0),
		Vector4(n + 60.0, n + 120.0, 10.0, 20.0), Vector4(n + 120.0, n + 480.0, 20.0, 20.0)])
	var nights: Array[Dictionary] = [{"night": int(n), "town": "listed", "w": 10.0}]
	var bound: PackedVector2Array = MapMercVehicles._stored_spans(q, nights, n + 120.0)
	var open: PackedVector2Array = MapMercVehicles._stored_spans(q, nights)
	TestFixtures.check(res, "stored halts: a halt quad from the logic arrival on is not hidden by the last listed night",
		bound == PackedVector2Array([Vector2(n, n + 60.0)]) and open.size() == 2 and open[1] == Vector2(n + 120.0, n + 480.0),
		"bound %s open %s" % [bound, open])


static func _case_plans(res: Dictionary) -> void:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + MapSettlements.JSON_FILE)
	var rows: Array = ((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array
	var home: Vector2 = MapPartyLinks.home_img()
	var day0: int = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, HaltPlan.DAY_MIN) + HaltPlan.DAY_MIN
	var pins: Dictionary = {"foot": PLAN_FOOT, "horse": PLAN_HORSE, "caravan": PLAN_CARAVAN}
	var nights_pin: Dictionary = {"foot": NIGHTS_FOOT, "horse": NIGHTS_HORSE, "caravan": NIGHTS_CARAVAN}
	for mode: String in pins:
		var kind: StringName = MapMoverKinds.kind_of(mode)
		var job: ActiveRun = ActiveRun.new()
		job.entry_id = 3
		job.team = MapVehicleCases.party(4)
		job.return_mode = mode
		job.depart_minute = day0 + 480
		var trips: int = 0
		var same: bool = true
		var shape: Vector4i = Vector4i.ZERO
		var mins: float = 0.0
		var ws: float = 0.0
		var lists: bool = true
		var nights: Vector2i = Vector2i.ZERO
		var changed: int = 0
		var accessor: bool = true
		var home_same: bool = true
		var cost: Vector2i = Vector2i.ZERO
		for r: Dictionary in rows:
			if trips >= SAMPLES:
				break
			var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
			if t.distance_to(home) <= HOME_CLEAR_PX:
				continue
			var mo: Dictionary = RouteMeasure.measure(home, t, mode)
			if not bool(mo["ok"]) or not bool(RouteMeasure.measure(t, home, mode)["ok"]):
				continue
			var links: Array[Dictionary] = [{"entry_id": 3, "run": job, "target_img": t, "mode": mode,
				"return_mode": mode, "placed": true, "travel_min": int(mo["minutes"]), "back_start": -1}]
			var mv: MapMercVehicles = MapMercVehicles.new()
			mv.rebuild(links)
			mv._pose(3, mv._legs(3).x)
			var trip: Dictionary = mv._trips[3]
			if StringName(trip["kind_out"]) != kind or not (trip["plans"] as Dictionary).has(0):
				continue
			trips += 1
			var c: Array = trip["plans"][0]
			var q: PackedVector4Array = c[1]
			var leg: Vector2i = c[0]
			var path: Dictionary = MapMercVehicles._part(trip, 0)["path"]
			var w: PackedFloat32Array = path["w"]
			var again: PackedVector4Array = HaltPlan.night_plan(w[w.size() - 1],
				path.get("no_stop", PackedVector2Array()), leg.x, leg.y, MapMoverKinds.cross_mult(kind), 0.0, INF,
				MapMercVehicles._long_min(kind), path.get("rail_only", PackedVector2Array()),
				path.get("approach", PackedVector2Array()), path.get("zone", PackedVector2Array()))
			same = same and again == q
			var planned: Array[Dictionary] = mv.planned_legs(3)
			accessor = accessor and not planned.is_empty() and int(planned[0]["seg"]) == 0 and planned[0]["plan"] == q \
				and Vector2i(int(planned[0]["start"]), int(planned[0]["span"])) == leg and planned[0]["path"] == path
			for e: Vector4 in q:
				shape.x += 1
				shape.y += 1 if absf(e.w - e.z) <= HaltPlan.W_EPS else 0
				mins += e.x + e.y - 2.0 * float(leg.x)
				ws += e.z + e.w
			var list: Array[Dictionary] = HaltPlan.halts(path, kind, leg.x, leg.y)
			lists = lists and list == HaltPlan.halts_of(q, path, leg.x, leg.y) and _list_matches(list, q, path, leg)
			var trip_in: Dictionary = {"depart": job.depart_minute, "target_img": t, "travel_mode": mode,
				"return_mode": mode, "placed": true, "foot_exempt": false, "out_legs": [], "back_legs": [],
				"travel_min": int(mo["minutes"]), "back_min": -1}
			var mark: int = Time.get_ticks_usec()
			var stored: Array[Dictionary] = HaltPlan.trip_halts(trip_in, 0)
			cost.x = maxi(cost.x, Time.get_ticks_usec() - mark)
			var back_start: int = job.depart_minute + int(mo["minutes"]) + HaltPlan.DAY_MIN
			mark = Time.get_ticks_usec()
			var home_list: Array[Dictionary] = HaltPlan.trip_halts(trip_in, 1, back_start)
			cost.y = maxi(cost.y, Time.get_ticks_usec() - mark)
			var home_link: Dictionary = links[0].duplicate()
			home_link["back_start"] = back_start
			var home_view: MapMercVehicles = MapMercVehicles.new()
			home_view.rebuild([home_link])
			home_same = home_same and not home_list.is_empty() \
				and home_list == HaltPlan.side_halts(home_view.planned_legs(3), 1)
			var rebaked: Dictionary = path.duplicate()
			rebaked["zone"] = PackedVector2Array()
			var moved: Array[Dictionary] = HaltPlan.halts_of(q, rebaked, leg.x, leg.y)
			lists = lists and stored == list
			for i: int in list.size():
				nights.x += 1
				nights.y += 0 if String(list[i]["town"]).is_empty() else 1
				if (i < stored.size() and i < moved.size() and not String(stored[i]["town"]).is_empty()
						and String(moved[i]["town"]).is_empty()):
					changed += 1
		shape.z = roundi(mins)
		shape.w = roundi(ws * 10.0)
		TestFixtures.check(res, ("halt plan (%s): halts and trip_halts give one entry per logic night from the plan quads,"
			+ " a town only where the halt lies in a zone run") % mode, trips == SAMPLES and lists,
			"nights %s longest build ms out %.1f home %.1f" % [nights, cost.x / 1000.0, cost.y / 1000.0])
		TestFixtures.check(res, "halt plan (%s): trip_halts of the leg home equals the nights a full rebuild plans" % mode,
			trips == SAMPLES and home_same, "trips %d same %s" % [trips, home_same])
		TestFixtures.check(res, "halt plan (%s): nights and town nights stay at the pinned %s" % [mode, nights_pin[mode]],
			nights == nights_pin[mode], str(nights))
		TestFixtures.check(res, "halt plan (%s): a stored list keeps its towns when a rebake changes the zone input" % mode,
			lists and nights.y > 0 and changed == nights.y, "town nights %d changed by the new input %d" % [nights.y, changed])
		TestFixtures.check(res, "halt plan (%s): %d trips, the stored plan equals HaltPlan.night_plan on the view arguments"
			% [mode, SAMPLES],
			trips == SAMPLES and same, "trips %d same %s" % [trips, same])
		TestFixtures.check(res, "halt plan (%s): planned_legs gives the leg out with its stored plan, bounds and path" % mode,
			trips == SAMPLES and accessor, "trips %d accessor %s" % [trips, accessor])
		TestFixtures.check(res, "halt plan (%s): quads, halts, minute sum and w sum stay at the pinned %s"
			% [mode, pins[mode]], shape == pins[mode], str(shape))


#True when list holds one entry per 22:00 the leg runs into, each on the halt quad of q holding most of that night and
#named a town only when that halt lies in a zone run of path.
static func _list_matches(list: Array[Dictionary], q: PackedVector4Array, path: Dictionary, leg: Vector2i) -> bool:
	var zone: PackedVector2Array = path.get("zone", PackedVector2Array())
	var due: int = 0
	for m: int in range(leg.x, leg.x + leg.y):
		due += 1 if posmod(m, HaltPlan.DAY_MIN) == MapVehicleConst.NIGHT_HALT_FROM else 0
	if HaltPlan.night_at(float(leg.x)) and posmod(leg.x, HaltPlan.DAY_MIN) != MapVehicleConst.NIGHT_HALT_FROM:
		due += 1
	if list.size() != due:
		return false
	for h: Dictionary in list:
		var w: float = float(h["w"])
		var on_halt: bool = false
		for e: Vector4 in q:
			on_halt = on_halt or (absf(e.w - e.z) <= HaltPlan.W_EPS and absf(e.z - w) <= HaltPlan.W_EPS
				and e.y > float(int(h["night"])) and e.x < float(leg.x + leg.y))
		var town: bool = not String(h["town"]).is_empty()
		if town and (not on_halt or not MapTownZone.in_run(zone, w)):
			return false
	return true


#The night rules on a probe path through a city: an approach run-on, a no-stop span ending before 06:00, a dawn move
#and a rest at the leg end name the city; a no-stop span past 06:00, a halt outside the zone and a halt after the
#arrival give open ground.
static func _case_night_rules(res: Dictionary) -> void:
	var tz: MapTownZone = MapTownZone.load_default()
	var ms: MapSettlements = MapSettlements.load_default()
	var city: int = -1
	var at: Vector2 = Vector2.ZERO
	for i: int in ms.count():
		var rec: Dictionary = ms.record(i)
		at = Vector2(float(rec.get("label_x", 0)), float(rec.get("label_z", 0)))
		if MapClimate.CITY_KINDS.has(String(rec.get("kind", ""))) and tz.owner_at(at) == i:
			city = i
			break
	var id: String = ms.id_of(city)
	var path: Dictionary = {"pts": PackedVector2Array([at - Vector2(PROBE_PX, 0.0), at, at + Vector2(PROBE_PX, 0.0)]),
		"w": PackedFloat32Array([0.0, PROBE_PX, 2.0 * PROBE_PX]), "zone": PackedVector2Array([Vector2(PROBE_PX - 5.0,
		PROBE_PX + 5.0)])}
	var total: float = 2.0 * PROBE_PX
	var d: int = 10 * HaltPlan.DAY_MIN
	var night: int = d + MapVehicleConst.NIGHT_HALT_FROM
	var wake: int = d + HaltPlan.DAY_MIN + MapVehicleConst.NIGHT_HALT_TO
	var start: int = d + 480
	var span: int = 2 * HaltPlan.DAY_MIN
	var dawn: float = float(wake) - MapVehicleConst.DAWN_MOVE_MIN
	var cases: Array = [
		["an approach run-on rests in the zone after the run", [Vector4(start, night, 0.0, 30.0),
			Vector4(night, night + 30, 30.0, PROBE_PX), Vector4(night + 30, wake, PROBE_PX, PROBE_PX)], span, id],
		["a no-stop span that ends before 06:00 rests on the halt after it", [Vector4(start, night + 60, 0.0, PROBE_PX),
			Vector4(night + 60, wake, PROBE_PX, PROBE_PX)], span, id],
		["a no-stop span that runs past 06:00 has no halt that night", [Vector4(start, wake + 60, 0.0, total)], span, ""],
		["a dawn move rests in the zone and moves to the stretch end", [Vector4(start, night, 0.0, PROBE_PX),
			Vector4(night, dawn, PROBE_PX, PROBE_PX), Vector4(dawn, wake, PROBE_PX, PROBE_PX + 5.0)], span, id],
		["a halt outside the zone is open ground", [Vector4(start, night, 0.0, 10.0), Vector4(night, wake, 10.0, 10.0)],
			span, ""],
		["a halt after the logic arrival is ignored", [Vector4(start, night + 60, 0.0, PROBE_PX),
			Vector4(night + 60, wake, PROBE_PX, PROBE_PX)], night + 60 - start, ""],
	]
	for c: Array in cases:
		var got: Array[Dictionary] = HaltPlan.halts_of(PackedVector4Array(c[1]), path, start, int(c[2]))
		TestFixtures.check(res, "halt rule: %s" % c[0], city >= 0 and not got.is_empty()
			and int(got[0]["night"]) == night and String(got[0]["town"]) == String(c[3]), str(got))
	var end_path: Dictionary = path.duplicate()
	end_path["w"] = PackedFloat32Array([0.0, PROBE_PX, PROBE_PX + 0.005])
	end_path["zone"] = PackedVector2Array([Vector2(PROBE_PX - 5.0, PROBE_PX + 0.005)])
	var end_q: PackedVector4Array = PackedVector4Array([Vector4(start, night, 0.0, PROBE_PX),
		Vector4(night, wake, PROBE_PX, PROBE_PX), Vector4(wake, start + span, PROBE_PX, PROBE_PX + 0.005)])
	var end_got: Array[Dictionary] = HaltPlan.halts_of(end_q, end_path, start, span)
	TestFixtures.check(res, "halt rule: a rest with the dawn move skipped at the leg end names the town of the leg end",
		city >= 0 and not end_got.is_empty() and String(end_got[0]["town"]) == id, str(end_got))
	var first_end: int = night + 60
	var legs: Array[Dictionary] = [
		{"seg": 0, "start": start, "span": first_end - start, "path": path,
			"plan": PackedVector4Array([Vector4(start, night, 0.0, 10.0), Vector4(night, first_end, 10.0, 10.0)])},
		{"seg": 1, "start": start, "span": span, "path": path,
			"plan": PackedVector4Array([Vector4(start, night, 0.0, 10.0), Vector4(night, wake, 10.0, 10.0)])},
		{"seg": 2, "start": first_end, "span": wake + 600 - first_end, "path": path,
			"plan": PackedVector4Array([Vector4(first_end, wake, PROBE_PX, PROBE_PX),
				Vector4(wake, wake + 600, PROBE_PX, total)])}]
	var shared: Array[Dictionary] = HaltPlan.side_halts(legs, 0)
	TestFixtures.check(res, ("halt rule: a night two parts of one side share keeps the later part's entry, the part the"
		+ " party is on when the night settles"), city >= 0 and shared.size() == 1 and int(shared[0]["night"]) == night
		and String(shared[0]["town"]) == id and HaltPlan.side_halts(legs, 1).size() == 2, str(shared))
	TestFixtures.check(res, "halt rule: a leg with no night plan kind has no halt list",
		HaltPlan.halts(path, &"train", start, span).is_empty() and HaltPlan.trip_halts({}, 0).is_empty())


static func _case_owner(res: Dictionary) -> void:
	var tz: MapTownZone = MapTownZone.load_default()
	var ms: MapSettlements = MapSettlements.load_default()
	var gap: PackedByteArray = tz.gap_grid()
	var s: float = float(MapConst.BLOCK_PX)
	var blocks: int = 0
	var miss: int = 0
	var not_city: int = 0
	var j: int = gap.find(0)
	while j >= 0:
		var p: Vector2 = _centre(j, tz.width, s)
		var o: int = tz.owner_at(p)
		blocks += 1
		miss += 1 if o != ms.town_at(p) else 0
		not_city += 0 if MapClimate.CITY_KINDS.has(String(ms.record(o).get("kind", ""))) else 1
		j = gap.find(0, j + 1)
	var probed: int = 0
	var owned: int = 0
	for k: int in range(0, gap.size(), OUTSIDE_STRIDE):
		if gap[k] <= MapTownZone.CAP_BLOCKS:
			continue
		probed += 1
		owned += 1 if tz.owner_at(_centre(k, tz.width, s)) != -1 else 0
	TestFixtures.check(res, "halt plan: owner_at names a city or capital row on each of the %d element blocks"
		% OWNER_BLOCKS, blocks == OWNER_BLOCKS and not_city == 0, "blocks %d not a city %d" % [blocks, not_city])
	TestFixtures.check(res, "halt plan: owner_at and the settlement mask differ on %d element block centres"
		% OWNER_MASK_MISS, miss == OWNER_MASK_MISS, str(miss))
	TestFixtures.check(res, "halt plan: owner_at is -1 on blocks with no element within the gap cap",
		probed > 0 and owned == 0, "probed %d owned %d" % [probed, owned])


static func _centre(j: int, width: int, s: float) -> Vector2:
	return Vector2((float(posmod(j, width)) + 0.5) * s, (float(floori(float(j) / float(width))) + 0.5) * s)


static func _case_ids(res: Dictionary) -> void:
	var ms: MapSettlements = MapSettlements.load_default()
	var seen: Dictionary = {}
	var bad: PackedStringArray = []
	for i: int in ms.count():
		var id: String = ms.id_of(i)
		if id.is_empty() or seen.has(id) or ms.index_of_id(id) != i:
			bad.append("%d %s" % [i, id])
		seen[id] = true
	TestFixtures.check(res, "halt plan: the %d settlement ids are unique and not empty, and index_of_id(id_of(i)) is i"
		% SETTLEMENT_ROWS, ms.count() == SETTLEMENT_ROWS and bad.is_empty(), "rows %d bad %s" % [ms.count(), bad])
	TestFixtures.check(res, "halt plan: id_of an index off the table is empty and an unknown id has index -1",
		ms.id_of(-1).is_empty() and ms.id_of(ms.count()).is_empty() and ms.index_of_id("set_absent_row") == -1)


#Trip inputs of a foot trip both ways from the foot trip start of t, departing at the calendar start.
static func foot_trip_in(t: Vector2) -> Dictionary:
	return {"depart": TrynnCalendar.START_MINUTE, "start_img": LocationPoint.trip_start(t, "foot"), "target_img": t,
		"travel_mode": "foot", "return_mode": "foot", "placed": true, "foot_exempt": false, "out_legs": [],
		"back_legs": [], "travel_min": -1, "back_min": -1}


#A foot trip to foot_target with its measured routes carried builds the halt lists of the same trip without them; after
#a memo reset the carried build searches no walk while the plain build does.
static func _case_carried_routes(res: Dictionary) -> void:
	var t: Vector2 = foot_target()
	var found: bool = t != Vector2.INF
	var plain: Dictionary = foot_trip_in(t) if found else {}
	var back: int = TrynnCalendar.START_MINUTE + HaltPlan.DAY_MIN
	var carried: Dictionary = plain.duplicate()
	if found:
		RouteMeasure.reset()
		carried.merge(MapMercVehicles.measured_routes(HaltPlan._trip_link(plain, 1, back)))
	var want: Array = [HaltPlan.trip_halts(plain, 0), HaltPlan.trip_halts(plain, 1, back)] if found else [[], []]
	var got: Array = [HaltPlan.trip_halts(carried, 0), HaltPlan.trip_halts(carried, 1, back)] if found else [[], []]
	var keyed: bool = true
	for key: String in MapMercVehicles.ROUTE_KEYS:
		keyed = keyed and carried.has(key)
	TestFixtures.check(res, "carried route: a foot trip_in with carried routes gives the halt lists of the same trip_in"
		+ " without them, both sides",
		found and keyed and not (want[0] as Array).is_empty() and not (want[1] as Array).is_empty() and got == want,
		"nights out %d back %d carried out %d back %d" % [(want[0] as Array).size(), (want[1] as Array).size(),
		(got[0] as Array).size(), (got[1] as Array).size()])
	var walks: Vector2i = Vector2i(-1, -1)
	if found:
		RouteMeasure.reset()
		var before: int = RouteMeasure.walk_searches()
		HaltPlan.trip_halts(carried, 0)
		HaltPlan.trip_halts(carried, 1, back)
		walks.x = RouteMeasure.walk_searches() - before
		RouteMeasure.reset()
		before = RouteMeasure.walk_searches()
		HaltPlan.trip_halts(plain, 0)
		HaltPlan.trip_halts(plain, 1, back)
		walks.y = RouteMeasure.walk_searches() - before
	TestFixtures.check(res, "carried route: after RouteMeasure.reset() a foot build with fresh carried routes searches no walk",
		found and walks.x == 0 and walks.y > 0, "walk searches carried %d plain %d" % [walks.x, walks.y])


#A straight carried route out under a stamp is used when the out path of the build has two points; a stamp of other gate
#bits, of another hall or patch revision in this process, or of another hall point is ignored and the side measures.
static func _case_carried_stamps(res: Dictionary) -> void:
	var t: Vector2 = foot_target()
	var found: bool = t != Vector2.INF
	var link: Dictionary = HaltPlan._trip_link(foot_trip_in(t), 0, -1) if found else {}
	var now: Array = MapMercVehicles.route_stamp()
	var gates: Array = now.duplicate()
	gates[1] = int(gates[1]) ^ 1
	var hall: Array = now.duplicate()
	hall[2] = int(hall[2]) + 1
	var patch: Array = now.duplicate()
	patch[3] = (patch[3] as Vector2i) + Vector2i(1, 0)
	var other: Array = now.duplicate()
	other[0] = int(other[0]) + 1
	other[2] = int(other[2]) + 1
	other[3] = (other[3] as Vector2i) + Vector2i(1, 1)
	var other_point: Array = other.duplicate()
	other_point[4] = int(other_point[4]) + 1
	var n: PackedInt32Array = PackedInt32Array()
	for stamp: Array in [now, gates, hall, patch, other, other_point]:
		n.append(_carried_out_points(link, stamp) if found else -1)
	TestFixtures.check(res, "carried route: a stamp of other gate bits is ignored and the build measures",
		found and n[0] == 2 and n[1] > 2, "points fresh %d gates %d" % [n[0], n[1]])
	TestFixtures.check(res, "carried route: a stamp of another hall revision or patch revision in this session is ignored",
		found and n[0] == 2 and n[2] > 2 and n[3] > 2, "points fresh %d hall %d patch %d" % [n[0], n[2], n[3]])
	TestFixtures.check(res, "carried route: a stamp of another session with equal gate bits and hall point is used",
		found and n[4] == 2 and n[5] > 2, "points other session %d other hall point %d" % [n[4], n[5]])


#Points of the out path link builds with a straight carried route out under stamp.
static func _carried_out_points(link: Dictionary, stamp: Array) -> int:
	var l: Dictionary = link.duplicate()
	l[MapMercVehicles.ROUTE_KEYS[0]] = RouteMeasure.make_result(true, "", [] as Array[Dictionary])
	l[MapMercVehicles.ROUTE_KEYS[2]] = stamp
	var job: Dictionary = MapMercVehicles.trip_job(l, 1)
	while MapMercVehicles.trip_step(job):
		pass
	return (job["paths"][0]["pts"] as PackedVector2Array).size()


#measured_routes carries the route of a side without legs only: a foot trip with a chain leg out carries the route home,
#and one with chain legs both ways carries none.
static func _case_carried_chain(res: Dictionary) -> void:
	var t: Vector2 = foot_target()
	var found: bool = t != Vector2.INF
	var link: Dictionary = HaltPlan._trip_link(foot_trip_in(t), 0, -1) if found else {}
	var leg: Dictionary = RouteMeasure.make_leg(&"road", "caravan", 10.0, -1, -1, Vector2.ZERO, Vector2(10.0, 0.0))
	link["out_legs"] = [leg]
	var one: Dictionary = MapMercVehicles.measured_routes(link) if found else {}
	link["back_legs"] = [leg.duplicate()]
	var both: Dictionary = MapMercVehicles.measured_routes(link) if found else {"none": true}
	TestFixtures.check(res, "carried route: a side with chain legs carries no route",
		found and not one.has("out_route") and one.has("back_route") and one.has("route_stamp") and both.is_empty(),
		"one way %s both ways %s" % [one.keys(), both.keys()])


#Train trip of the train cases: {trip_in, back} of the first of TRAIN_TRIES settlements in file order past
#HOME_CLEAR_PX whose chained train trip both ways from its train trip start has merc train covers on the point discs
#and night halts on both sides; empty when none does. Found once per process.
static func train_trip() -> Dictionary:
	if _train.has("searched"):
		return _train.get("found", {})
	_train["searched"] = true
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + MapSettlements.JSON_FILE)
	var rows: Array = ((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array
	var hall: Vector2 = MapPartyLinks.home_img()
	var depart: int = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, HaltPlan.DAY_MIN) \
		+ HaltPlan.DAY_MIN + 480
	for r: Dictionary in rows.slice(0, TRAIN_TRIES):
		var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
		if t.distance_to(hall) <= HOME_CLEAR_PX:
			continue
		var s: Vector2 = LocationPoint.trip_start(t, "train")
		var o: Dictionary = RouteMeasure.trip("train", s, t, false)
		var b: Dictionary = TripPlanner.back(o, false)
		if not bool(o["ok"]) or not bool(b["ok"]) or (o["legs"] as Array).is_empty():
			continue
		var trip_in: Dictionary = {"depart": depart, "start_img": s, "home_img": s, "target_img": t, "travel_mode": "train",
			"return_mode": "train", "placed": true, "foot_exempt": false, "out_legs": (o["legs"] as Array).duplicate(true),
			"back_legs": (b["legs"] as Array).duplicate(true), "travel_min": int(o["minutes"]), "back_min": int(b["minutes"])}
		var back: int = depart + int(o["minutes"]) + HaltPlan.DAY_MIN
		var link: Dictionary = HaltPlan._trip_link(trip_in, 1, back)
		var mv: MapMercVehicles = HaltPlan._job_vehicles(link, done_job(link, 3))
		mv.plan_trips([link])
		if mv._all_covers([0]).is_empty():
			continue
		if HaltPlan.trip_halts(trip_in, 0).is_empty() or HaltPlan.trip_halts(trip_in, 1, back).is_empty():
			continue
		_train["found"] = {"trip_in": trip_in, "back": back}
		break
	return _train.get("found", {})


#Trip job of link over sides, run to the end.
static func done_job(link: Dictionary, sides: int) -> Dictionary:
	var job: Dictionary = MapMercVehicles.trip_job(link, sides)
	while MapMercVehicles.trip_step(job):
		pass
	return job


#Train segs of entry 0 on mv.
static func _train_segs(mv: MapMercVehicles) -> Array[int]:
	var out: Array[int] = []
	for leg: int in MapMercVehicles._segs(mv._trips[0]):
		if mv._leg_of(0, leg)["kind"] == &"train":
			out.append(leg)
	return out


#plan_trips plans the legs rebuild plans for a train, a caravan and a foot link both ways, and builds no crossing windows.
static func _case_plan_trips(res: Dictionary) -> void:
	var train: Dictionary = train_trip()
	var t: Vector2 = foot_target()
	var cases: Dictionary = {}
	if not train.is_empty():
		cases["train"] = HaltPlan._trip_link(train["trip_in"], 1, int(train["back"]))
	if t != Vector2.INF:
		var back: int = TrynnCalendar.START_MINUTE + HaltPlan.DAY_MIN
		cases["foot"] = HaltPlan._trip_link(foot_trip_in(t), 1, back)
		var caravan: Dictionary = foot_trip_in(t)
		caravan["start_img"] = LocationPoint.trip_start(t, "caravan")
		caravan["travel_mode"] = "caravan"
		caravan["return_mode"] = "caravan"
		cases["caravan"] = HaltPlan._trip_link(caravan, 1, back)
	var same: PackedStringArray = PackedStringArray()
	var windows: Vector2i = Vector2i(-1, -1)
	for mode: String in cases:
		var link: Dictionary = cases[mode]
		var job: Dictionary = done_job(link, 3)
		var full: MapMercVehicles = HaltPlan._job_vehicles(link, job)
		full.rebuild([link])
		var planned: MapMercVehicles = HaltPlan._job_vehicles(link, job)
		planned.plan_trips([link])
		var legs: Array[Dictionary] = planned.planned_legs(0)
		if not legs.is_empty() and legs == full.planned_legs(0) and planned.stats == full.stats:
			same.append(mode)
		if mode == "train":
			windows = Vector2i(full.crossing_windows().size(), planned.crossing_windows().size())
	TestFixtures.check(res, "plan_trips: planned_legs equal those of rebuild for a train, a caravan and a foot link",
		same.size() == 3, "equal for %s" % [same])
	TestFixtures.check(res, "plan_trips: builds no crossing windows", windows.x > 0 and windows.y == 0,
		"train windows rebuild %d plan_trips %d" % [windows.x, windows.y])


#Covers of every train seg of the train trip, as _leg_covers gives them, by cover steps and by an untrimmed scan; a
#minute whose fraction equals that of the minute before takes the disc hits of the minute before.
static func _case_train_covers(res: Dictionary) -> void:
	var train: Dictionary = train_trip()
	var found: bool = not train.is_empty()
	var link: Dictionary = HaltPlan._trip_link(train["trip_in"], 1, int(train["back"])) if found else {}
	var job: Dictionary = done_job(link, 3) if found else {}
	var one: MapMercVehicles = HaltPlan._job_vehicles(link, job) if found else MapMercVehicles.new()
	var segs: Array[int] = []
	if found:
		one._take_links([link])
		segs = _train_segs(one)
	var discs: PackedVector3Array = MapMercVehicles._point_discs()
	var covers: int = 0
	var equal: bool = found and not segs.is_empty()
	var want: Dictionary = {}
	for leg: int in segs:
		want[leg] = _untrimmed_covers(one, leg, discs)
		covers += (want[leg] as Array).size()
		equal = equal and one._leg_covers(0, leg, discs) == want[leg]
	TestFixtures.check(res, "train covers: the covers of a train leg equal an untrimmed reference scan",
		equal and covers > 0, "train segs %d covers %d" % [segs.size(), covers])
	var stepped: MapMercVehicles = HaltPlan._job_vehicles(link, job) if found else MapMercVehicles.new()
	var calls: int = 0
	var same: bool = found and not segs.is_empty()
	if found:
		var cj: Dictionary = stepped.cover_job(link)
		calls = 1
		while stepped.cover_step(cj):
			calls += 1
		var store: Dictionary = stepped._trips[0].get("covers", {})
		for leg: int in segs:
			same = same and store.has(leg) and store[leg][1] == want[leg]
	TestFixtures.check(res, "cover steps: stepped covers equal _leg_covers in one call",
		same and calls > 2 * segs.size() + 1, "steps %d train segs %d" % [calls, segs.size()])
	var reuse: Vector4i = _reuse_probe(HaltPlan._job_vehicles(link, job), link, segs) if found else -Vector4i.ONE
	TestFixtures.check(res, "train covers: a night halt minute gives the cover of the minute before",
		reuse.w > 0 and reuse.x == reuse.w and reuse.y == reuse.z and reuse.z < reuse.w,
		"near discs %d windows from the kept hits %d after a fresh sample %d sampled hits %d"
		% [reuse.w, reuse.x, reuse.y, reuse.z])


#One cover minute on mv at the first minute of a train seg with discs in reach whose fraction equals the minute before,
#every near disc marked hit for the minute before: x windows opened with that fraction kept, y with no minute before,
#z the near discs the train hits at that fraction, w the near discs. -1 each when no train seg has such a minute.
static func _reuse_probe(mv: MapMercVehicles, link: Dictionary, segs: Array[int]) -> Vector4i:
	mv._take_links([link])
	var trip: Dictionary = mv._trips[0]
	for leg: int in segs:
		var l: Dictionary = mv._leg_of(0, leg)
		var a: int = int(l["start"])
		var span: int = int(l["span"])
		for m: int in range(a + 1, a + span + 1):
			var f: float = MapMercVehicles._leg_prog(trip, leg, &"train", a, span, m).x
			var before: float = MapMercVehicles._leg_prog(trip, leg, &"train", a, span, m - 1).x
			if f != before:
				continue
			var opened: PackedInt32Array = PackedInt32Array()
			var run: Dictionary = {}
			for k: int in 2:
				run = mv._cover_run(0, leg, MapMercVehicles._point_discs())
				if run.has("done"):
					return -Vector4i.ONE
				var all: PackedByteArray = PackedByteArray()
				all.resize((run.get("near", PackedInt32Array()) as PackedInt32Array).size())
				all.fill(1)
				run["m"] = m
				run["f"] = before if k == 0 else NAN
				run["hits"] = all
				mv._cover_minutes(run, 1)
				opened.append((run["out"] as Array).size())
			var near: PackedInt32Array = run.get("near", PackedInt32Array())
			if near.is_empty():
				break
			var sampled: PackedByteArray = MapMercVehicles._cover_hits(l["path"], f, MapMercVehicles._point_discs(), near,
				float(run["reach"]))
			return Vector4i(opened[0], opened[1], sampled.count(1), near.size())
	return -Vector4i.ONE


#Covers of seg leg of entry 0 on mv by a full scan of every disc and every leg minute, the bogies placed, no cache.
static func _untrimmed_covers(mv: MapMercVehicles, leg: int, discs: PackedVector3Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var l: Dictionary = mv._leg_of(0, leg)
	var path: Dictionary = l["path"]
	if l["kind"] != &"train" or int(l["span"]) <= 0 or (path.get("rails", []) as Array).is_empty():
		return out
	var trip: Dictionary = mv._trips[0]
	var key: Vector2i = Vector2i(int(l["start"]), int(l["span"]))
	var reach: float = MapVehicleConst.CROSS_ENGINE_PX + MapTrainConsist.length_px() + 4.0
	var near: Array[int] = []
	for k: int in discs.size():
		for r: Dictionary in path["rails"]:
			for p: Vector2 in r["pts"]:
				if p.distance_to(Vector2(discs[k].x, discs[k].y)) <= discs[k].z + reach and not near.has(k):
					near.append(k)
	var open: Dictionary = {}
	for m: int in range(key.x, key.x + key.y + 1):
		var f: float = MapMercVehicles._leg_prog(trip, leg, &"train", key.x, key.y, m).x
		var at: Vector3 = MapMercVehicles._along(path, f)
		var rail: Dictionary = {}
		for k: int in near:
			var c: Vector2 = Vector2(discs[k].x, discs[k].y)
			var hit: bool = false
			if Vector2(at.x, at.y).distance_to(c) <= discs[k].z + reach:
				rail = MapMercVehicles._on_rail(path, f) if rail.is_empty() else rail
			if not rail.is_empty() and Vector2(at.x, at.y).distance_to(c) <= discs[k].z + reach:
				var tip: Vector3 = rail["tip"]
				hit = Vector2(tip.x, tip.y).distance_to(c) <= discs[k].z + MapVehicleConst.CROSS_ENGINE_PX
				for car: Vector3 in rail["cars"]:
					hit = hit or Vector2(car.x, car.y).distance_to(c) <= MapVehicleConst.CROSS_CAR_PX
			if hit and not open.has(k):
				open[k] = out.size()
				out.append({"disc": k, "id": 0, "leg": leg, "pass": 0, "enter": float(m), "leave": float(m + 1)})
			elif hit:
				out[int(open[k])]["leave"] = float(m + 1)
			elif open.has(k):
				open.erase(k)
	var passes: Dictionary = {}
	for w: Dictionary in out:
		w["pass"] = int(passes.get(w["disc"], 0))
		passes[w["disc"]] = int(w["pass"]) + 1
	return out


#The halt lists of the train trip both ways equal the nights a full rebuild of the finished trip job plans.
static func _case_train_halts(res: Dictionary) -> void:
	var train: Dictionary = train_trip()
	var found: bool = not train.is_empty()
	var got: Array = [[], []]
	var want: Array = [[], []]
	for side: int in 2:
		if not found:
			break
		var back: int = int(train["back"]) if side == 1 else -1
		var link: Dictionary = HaltPlan._trip_link(train["trip_in"], side, back)
		var mv: MapMercVehicles = HaltPlan._job_vehicles(link, done_job(link, HaltPlan._routed_sides(side)))
		mv.rebuild([link])
		want[side] = HaltPlan.side_halts(mv.planned_legs(0), side)
		got[side] = HaltPlan.trip_halts(train["trip_in"], side, back)
	TestFixtures.check(res, "halt plan (train): trip_halts equals the nights a full rebuild plans, both sides",
		found and not (want[0] as Array).is_empty() and not (want[1] as Array).is_empty() and got == want,
		"nights out %d back %d trip_halts out %d back %d" % [(want[0] as Array).size(), (want[1] as Array).size(),
		(got[0] as Array).size(), (got[1] as Array).size()])
