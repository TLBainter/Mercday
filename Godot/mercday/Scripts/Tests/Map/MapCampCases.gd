class_name MapCampCases extends RefCounted
#Cases for MapVehicleTests: coach night camps, coach tow and no-stop spans; never writes under Baked/.
const S := MapVehicleConst.State
const AT: Vector2 = Vector2(500.0, 500.0)
const SIDE: float = 13.0
const TOWN_STEP: float = 2.0
const BRIDGE_CAMPS: int = 3
#Environment variable naming the text file the party camp sweep writes its halt list to; unset, SWEEP_OUT_DEFAULT.
const SWEEP_OUT_ENV: String = "MAP_CAMP_SWEEP_OUT"
const SWEEP_OUT_DEFAULT: String = "user://map_camp_sweep.txt"
const SWEEP_NO_SPOT_MAX: int = 293
#Most party fires of the sweep within MapTownZone.ZONE_PX of a city element.
const SWEEP_ZONE_FIRES_MAX: int = 1
#Most px the farthest camp of the sweep lies from its halt, and the camps of halts that lie inside a rail run.
const SWEEP_FAR_CAMP_PX_MAX: float = 56.0
const SWEEP_RAIL_HALTS: int = 9
#Per kind, the night halt sweep's most halts with no camp spot and its early arrival at the leg end by a dawn move, in
#minutes summed over all trips and for one trip.
const NIGHT_SWEEP_NO_SPOT_MAX: Dictionary = {&"foot": 163, &"coach": 7}
const NIGHT_SWEEP_EARLY_SUM_MIN: Dictionary = {&"foot": 0, &"coach": 0}
const NIGHT_SWEEP_EARLY_MAX_MIN: Dictionary = {&"foot": 0, &"coach": 0}
#Night halt sweep sums over its trips: travel_min of the links and the minutes from the first plan quad start to the
#last plan quad end.
const NIGHT_SWEEP_TRAVEL_SUM: Dictionary = {&"foot": 6584908, &"coach": 4341906}
const NIGHT_SWEEP_PLAN_SUM: Dictionary = {&"foot": 9853228, &"coach": 6489426}
#Minute step of the coach camp sweep over one timetable period, its most halts with no camp, the compact tier index.
const COACH_SWEEP_STEP: int = 60
const COACH_SWEEP_SKIPPED_HALTS: int = 9
const COACH_SWEEP_SKIPPED_POSES: int = 577
#Ambient coach night halts of the sweep hidden in or beside a city or capital.
const COACH_SWEEP_HIDDEN: int = 344
const COMPACT_TIER: int = 2
#World px halts at two capital edges of the baked map the party camp sweep checks for a camp drawn inside the capital,
#and how near a sweep halt must lie to count as one.
const CAPITAL_EDGE_HALTS: PackedVector2Array = [Vector2(1577.6, 928.7), Vector2(1754.6, 1126.6)]
const CAPITAL_EDGE_NEAR: float = 3.0
#Foot trip from the hall, out at 08:00 of the first full day, through a city whose zone runs a band stretch joins:
#a path point in that stretch, the exit point of the joined run and the px tolerance.
const GAP_TRIP_TARGET: String = "Majii Junction"
const GAP_TRIP_GAP: Vector2 = Vector2(1759.0, 1139.65)
const GAP_TRIP_DAWN_END: Vector2 = Vector2(1763.7, 1149.7)
const GAP_TRIP_NEAR: float = 0.5
#Town id the stored halt cases write into a halt list.
const STORED_TOWN: String = "listed"
#Foot trips of the stored halt parity check, and the nights and town nights of their legs out on the baked map.
const PARITY_TRIPS: int = 6
const PARITY_NIGHTS: int = 251
const PARITY_TOWN_NIGHTS: int = 91
class CampMerc extends MapMercVehicles:
	var at: Vector2 = Vector2.ZERO
	var moving: bool = false
	func link_count() -> int: return 1
	func pose_at(_minute: int, _frac: float = 0.0) -> Array[Dictionary]:
		var out: Array[Dictionary] = [MapCampCases._p(0, MapVehicleConst.State.OUT, moving, 9).merged({"img": at}, true)]
		return out
#Row 0 stands still over [a, b) in effective minutes and moves elsewhere.
class HaltTable extends MapVehicleTimetable:
	var a: int = 0
	var b: int = 0
	func stop_left(_i: int, minute: int) -> int: return b - minute if minute >= a and minute < b else 0
static func run_all(res: Dictionary, host: Node) -> void:
	_camp_state_and_pool(res)
	_tow_and_night_plan(res)
	_night_legs(res)
	_no_stop_halts(res)
	_long_span(res)
	_rail_runs(res)
	_ambient_night_halt(res)
	_merc_span_pace(res)
	_merc_day_exit(res)
	_night_plan_sweep(res)
	_plain_plan(res)
	_merc_no_stop(res)
	_zone_plans(res)
	_foot_camp_and_deck(res)
	_town_hide(res)
	_ambient_town_hide(res)
	_zone_nights(res)
	_stored_halt_hide(res)
	if MapTestFixtures.require_baked(res, "vehicle_kits/hashes"):
		_camp_layer(res, host)
		_compact_tier(res, host)
		_party_search(res, host)
		_rail_camp(res, host)
		var sweep_out: String = OS.get_environment(SWEEP_OUT_ENV)
		_party_camp_sweep(res, host, sweep_out if sweep_out != "" else SWEEP_OUT_DEFAULT)
		_coach_camp_sweep(res, host, sweep_out if sweep_out != "" else SWEEP_OUT_DEFAULT)
		_night_halt_sweep(res, host)
		_gap_halt_trip(res)
		_stored_halt_parity(res)
		_camps_clear_of_bridges(res, host)
		_first_at_target_modes(res)
		_camp_overlap(res, host)
		_camp_stable(res, host)
		_camp_prune(res, host)
		_camp_real_map(res, host)
		_camp_site_bend(res, host)
		_trip_survey(res)
		await _night_camp_rig(res, host)
#A foot party with a stored halt list on a road with no zone: a night the list names a town hides its halt and an open
#night shows it; a list not built or empty keeps the zone rule; a party held at a bridge keeps the list.
static func _stored_halt_hide(res: Dictionary) -> void:
	var day0: int = 1440 * 10
	var m: MapMercVehicles = _foot_road(day0 + 480, 2400)
	(m._trips[3]["out"] as Dictionary)["zone"] = PackedVector2Array()
	MapVehicleCases.pose(m, day0 + 480, 3)
	var plan: Array = (m._trips[3]["plans"] as Dictionary).get(0, [])
	if plan.is_empty():
		TestFixtures.check(res, "stored halts: the foot leg out has a night plan", false, "")
		return
	var lb: Vector2i = plan[0]
	var q: PackedVector4Array = plan[1]
	var path: Dictionary = MapMercVehicles._part(m._trips[3], 0)["path"]
	var nights: Array[Dictionary] = HaltPlan.halts_of(q, path, lb.x, lb.y)
	var want: String = ""
	for i: int in nights.size():
		nights[i]["town"] = STORED_TOWN if i % 2 == 1 else ""
		want += "1" if i % 2 == 1 else "0"
	var none: Array[Dictionary] = []
	var stored: Dictionary = {"out": nights, "back": none, "built": 1}
	var got: String = _night_hides(m, nights, stored)
	var unbuilt: String = _night_hides(m, nights, {"out": nights, "back": none, "built": 0})
	var empty: String = _night_hides(m, nights, {"out": none, "back": none, "built": 1})
	TestFixtures.check(res, "stored halts: a town night hides the halt and an open night shows it; a list not built or empty"
		+ " keeps the zone rule", nights.size() == 2 and got == want and unbuilt == "00" and empty == "00",
		"nights %d got %s want %s not built %s empty %s" % [nights.size(), got, want, unbuilt, empty])
	var mv_q: Vector4 = Vector4.INF
	for e: Vector4 in q:
		if e.x >= float(day0 + 1440 + 360) and e.w > e.z + HaltPlan.W_EPS:
			mv_q = e
			break
	m._trips[3]["holds"] = {}
	m._trips[3]["late"] = {}
	var w_h: float = (mv_q.z + mv_q.w) * 0.5
	var held: bool = mv_q != Vector4.INF and m._hold({"id": 3, "leg": 0, "wa_clear": w_h, "wa": w_h},
		ceili(MapBridgeClaims.time_at(q, w_h)) + 120)
	var after: String = _night_hides(m, nights, stored)
	TestFixtures.check(res, "stored halts: a party held at a bridge keeps the stored list", held
		and (m._trips[3]["plans"][0][1] as PackedVector4Array) != q and after == want,
		"held %s got %s want %s" % [held, after, want])
#Per night of nights, "1" when entry 3 of m is hidden at 02:00 of that night with halts on its link, else "0".
static func _night_hides(m: MapMercVehicles, nights: Array[Dictionary], halts: Dictionary) -> String:
	m._links[3]["halts"] = halts
	m._trips[3].erase("hide")
	var s: String = ""
	for h: Dictionary in nights:
		s += "1" if bool(m._pose(3, int(h["night"]) + 240).get("hidden", false)) else "0"
	return s
#Foot trips from the hall to PARITY_TRIPS evenly spaced settlements. The stored list of the leg out comes from
#HaltPlan.trip_halts, the path the scheduler takes, and equals the view's own list of the same trip entry by entry; with
#it on the link each night halt of a night the list names a town is hidden and each other one shown, by the hide spans
#and by the pose.
static func _stored_halt_parity(res: Dictionary) -> void:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + "settlements.json")
	var rows: Array = ((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array
	var home: Vector2 = MapPartyLinks.home_img()
	var n: Dictionary = {"trips": 0, "nights": 0, "towns": 0, "halts": 0, "bad": 0, "pose_bad": 0, "zone_differ": 0,
		"same": 0}
	var step: int = maxi(rows.size() / PARITY_TRIPS, 1)
	var none: Array[Dictionary] = []
	for k: int in PARITY_TRIPS:
		if k * step >= rows.size():
			break
		var r: Dictionary = rows[k * step]
		var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
		var mo: Dictionary = RouteMeasure.measure(home, t, "foot")
		if not bool(mo["ok"]):
			continue
		var job: ActiveRun = _job()
		job.team = MapVehicleCases.party(4)
		job.return_mode = "foot"
		job.depart_minute = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1440 + 480
		var links: Array[Dictionary] = [{"entry_id": 3, "run": job, "start_img": home, "target_img": t, "mode": "foot",
			"return_mode": "foot", "placed": true, "travel_min": int(mo["minutes"]), "back_start": -1}]
		var trip_in: Dictionary = {"depart": job.depart_minute, "start_img": home, "target_img": t, "travel_mode": "foot",
			"return_mode": "foot", "placed": true, "foot_exempt": false, "out_legs": [], "back_legs": [],
			"travel_min": int(mo["minutes"]), "back_min": -1}
		var nights: Array[Dictionary] = HaltPlan.trip_halts(trip_in, 0)
		var mv: MapMercVehicles = MapMercVehicles.new()
		mv.rebuild(links)
		n["same"] += 1 if nights == HaltPlan.side_halts(mv.planned_legs(3), 0) else 0
		links[0]["halts"] = {"out": nights, "back": none, "built": 1}
		mv.rebuild(links)
		n["trips"] += 1
		n["nights"] += nights.size()
		for h: Dictionary in nights:
			n["towns"] += 0 if str(h["town"]) == "" else 1
		for l: Dictionary in mv.planned_legs(3):
			if int(l["seg"]) % 2 == 0:
				_parity_leg(mv, l, nights, n)
	var line: String = ("trips %d nights %d town nights %d night halts %d wrong %d pose wrong %d zone rule differs %d"
		+ " logic list equal %d") % [n["trips"], n["nights"], n["towns"], n["halts"], n["bad"], n["pose_bad"],
		n["zone_differ"], n["same"]]
	TestFixtures.check(res, "stored halts: the logic list equals the view list on %d real foot trips" % PARITY_TRIPS,
		int(n["trips"]) == PARITY_TRIPS and int(n["same"]) == PARITY_TRIPS, line)
	TestFixtures.check(res, "stored halts: the view hides a night halt on real foot trips exactly when the stored list names a"
		+ " town; %d trips, %d nights, %d in a town" % [PARITY_TRIPS, PARITY_NIGHTS, PARITY_TOWN_NIGHTS],
		int(n["trips"]) == PARITY_TRIPS and int(n["halts"]) > 0
		and int(n["bad"]) == 0 and int(n["pose_bad"]) == 0 and int(n["nights"]) == PARITY_NIGHTS
		and int(n["towns"]) == PARITY_TOWN_NIGHTS, line)
#Counts into n the night halts of planned leg l of entry 3 of mv against nights: hidden where the list does not expect,
#a pose on the leg out that disagrees, and a zone rule hide that differs from the stored one.
static func _parity_leg(mv: MapMercVehicles, l: Dictionary, nights: Array[Dictionary], n: Dictionary) -> void:
	var q: PackedVector4Array = l["plan"]
	var stored: PackedVector2Array = MapMercVehicles._hide_spans(q, l["path"], nights)
	var zone: PackedVector2Array = MapMercVehicles._hide_spans(q, l["path"])
	var end_t: float = float(int(l["start"]) + int(l["span"]))
	var rest: float = float(HaltPlan.DAY_MIN - MapVehicleConst.NIGHT_HALT_FROM + MapVehicleConst.NIGHT_HALT_TO)
	for h: Dictionary in nights:
		var night: float = float(int(h["night"]))
		for e: Vector4 in q:
			if absf(e.w - e.z) > HaltPlan.W_EPS:
				continue
			var a: float = maxf(e.x, night)
			var b: float = minf(minf(e.y, night + rest), end_t)
			if b - a <= HaltPlan.T_EPS:
				continue
			var mid: float = (a + b) * 0.5
			var hid: bool = _in_spans(stored, mid)
			n["halts"] += 1
			n["bad"] += 0 if hid == (str(h["town"]) != "") else 1
			n["zone_differ"] += 0 if hid == _in_spans(zone, mid) else 1
			var p: Dictionary = mv._pose(3, int(mid))
			if int(p.get("state", -1)) == S.OUT:
				n["pose_bad"] += 0 if bool(p.get("hidden", false)) == hid else 1
#Entry 3 on a 1000 px straight road both ways, out_min awake minutes each way; back_start -1 keeps it out.
static func _road(depart: int, out_min: int, back_start: int = -1, no_stop: PackedVector2Array = PackedVector2Array()
		) -> MapMercVehicles:
	var m: MapMercVehicles = MapMercVehicles.new()
	var run: ActiveRun = ActiveRun.new()
	run.entry_id = 3
	run.depart_minute = depart
	var path: Dictionary = {"pts": PackedVector2Array([AT, AT + Vector2(1000.0, 0.0)]),
		"w": PackedFloat32Array([0.0, 1000.0]), "rails": [], "no_stop": no_stop}
	m._links[3] = {"entry_id": 3, "run": run, "back_start": back_start}
	m._trips[3] = {"key": "", "out": path, "back": path.duplicate(), "plans": {}, "out_min": out_min,
		"back_min": out_min, "kind_out": &"coach", "kind_back": &"coach"}
	m._slot[3] = MapMercVehicles._pool_lo(&"coach")
	return m
#_road walked by a party of four both ways.
static func _foot_road(depart: int, out_min: int) -> MapMercVehicles:
	var m: MapMercVehicles = _road(depart, out_min)
	(m._links[3]["run"] as ActiveRun).team = MapVehicleCases.party(4)
	m._trips[3]["kind_out"] = &"foot"
	m._trips[3]["kind_back"] = &"foot"
	m._slot[3] = MapMercVehicles._pool_lo(&"foot")
	return m
#A foot party camps at 00:00 of its first night on the night plan, and on a bridge it stands at deck y.
static func _foot_camp_and_deck(res: Dictionary) -> void:
	var day0: int = 1440 * 20
	var night: Dictionary = MapVehicleCases.pose(_foot_road(day0 + 480, 1000), day0 + 1440, 3)
	TestFixtures.check(res, "foot party camps at 00:00", StringName(night.get("kind", &"")) == &"foot"
		and int(night.get("state", -1)) == S.OUT and not bool(night.get("moving", true))
		and float(night.get("camp_k", 0.0)) > 0.0, _brief(night) if not night.is_empty() else "no pose")
	var decks: MapVehicleGround = MapVehicleGround.from_docs({}, {"bridges": [{"pts": [AT.x + 10.0, AT.y, AT.x + 70.0, AT.y],
		"ux": 1.0, "uz": 0.0, "len": 60.0, "deck_y": 30.0, "hump_max": 4.0}]})
	var on: Dictionary = MapVehicleCases.pose(_foot_road(day0 + 480, 1000), day0 + 520, 3)
	var bad: String = "no pose" if on.is_empty() else ""
	for v: Vector3 in on.get("members", PackedVector3Array()):
		var img: Vector2 = Vector2(v.x, v.y)
		var y: float = MapVehicleGround.lift(decks, img, &"foot", 0.0)
		if decks.deck_y(img) <= 0.0 or absf(y - decks.deck_y(img)) > 0.0001 or y != decks.y_at(img, &"coach", 0.0):
			bad += "(%.1f, %.1f) y %.2f deck %.2f " % [img.x, img.y, y, decks.deck_y(img)]
	TestFixtures.check(res, "foot party on a bridge stands at deck y", bad == "" and int(on.get("count", 0)) == 4, bad)
#The minute a ContractScheduler travel phase of minutes started at depart comes due, camps and wakes included.
static func _sched_arrive(depart: int, minutes: int) -> int:
	var keep: int = CampaignClock.minutes
	var s: ContractScheduler = ContractScheduler.new()
	CampaignClock.minutes = depart
	s.phase = ContractScheduler.Phase.TRAVEL_OUT
	s.next_minute = depart + minutes
	if ContractScheduler.is_night_minute(depart):
		s._suspend()
	for guard: int in 10000:
		CampaignClock.minutes = s.next_due()
		if s._should_camp():
			s._suspend()
		elif s.phase == ContractScheduler.Phase.NIGHT:
			s.phase = s.resume_phase
			s.next_minute = CampaignClock.minutes + s.resume_minutes
		else:
			break
	var at: int = CampaignClock.minutes
	CampaignClock.minutes = keep
	return at
static func _brief(p: Dictionary) -> String:
	if p.is_empty():
		return "not drawn"
	return "img (%.1f, %.1f) moving %s state %d camp_k %.2f camp %s" % [(p["img"] as Vector2).x, (p["img"] as Vector2).y,
		p["moving"], int(p.get("state", -1)), float(p.get("camp_k", 0.0)), MapVehicleLayer.is_camp(p)]
#Entry 3 of kind on a straight road of TOWN_STEP px steps from a to b, out_min awake minutes out; a 06:00 depart with
#out_min 1920 halts at 22:00 on the midpoint.
static func _town_road(a: Vector2, b: Vector2, kind: StringName, depart: int, out_min: int) -> MapMercVehicles:
	var m: MapMercVehicles = _foot_road(depart, out_min) if kind == &"foot" else _road(depart, out_min)
	var n: int = maxi(ceili(a.distance_to(b) / TOWN_STEP), 1)
	var pts: PackedVector2Array = PackedVector2Array()
	var w: PackedFloat32Array = PackedFloat32Array()
	for k: int in n + 1:
		pts.append(a.lerp(b, float(k) / float(n)))
		w.append(a.distance_to(b) * float(k) / float(n))
	var back: PackedVector2Array = pts.duplicate()
	back.reverse()
	m._trips[3]["out"] = {"pts": pts, "w": w, "rails": [], "no_stop": PackedVector2Array()}
	m._trips[3]["back"] = {"pts": back, "w": w.duplicate(), "rails": [], "no_stop": PackedVector2Array()}
	return m
#Distance from p along dir to the first point whose town_at differs from the one at p, in 0.5 px steps.
static func _reach(towns: MapSettlements, p: Vector2, dir: Vector2) -> float:
	var idx: int = towns.town_at(p)
	for k: int in 1000:
		if towns.town_at(p + dir * 0.5 * float(k)) != idx:
			return 0.5 * float(k)
	return 500.0
#First route point of out path of m past w whose town_at differs from idx; Vector2.INF when none.
static func _edge_pt(m: MapMercVehicles, towns: MapSettlements, w0: float, idx: int) -> Vector2:
	var path: Dictionary = m._trips[3]["out"]
	var w: PackedFloat32Array = path["w"]
	for j: int in (path["pts"] as PackedVector2Array).size():
		if w[j] > w0 and towns.town_at(path["pts"][j]) != idx:
			return path["pts"][j]
	return Vector2.INF
#Night halts of merc parties and coaches inside a city or capital footprint hide them; other halts camp.
static func _town_hide(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "settle_hit"):
		return
	var towns: MapSettlements = MapSettlements.load_default()
	towns.town_at(Vector2.ZERO)
	var centre: Dictionary = {}
	for i: int in towns.count():
		var r: Dictionary = towns.record(i)
		var c: Vector2 = Vector2(float(r.get("x", 0.0)), float(r.get("z", 0.0)))
		var k: String = String(r.get("kind", ""))
		if not centre.has(k) and towns._hit != null and MapSettlements.index_from_pick(MapPicker.sample(towns._hit, c)) == i:
			centre[k] = Vector3(c.x, c.y, float(i))
	var probe: String = ""
	var want: String = ""
	for k: String in ["capital", "city", "station", "temple", "landmark"]:
		var v: Vector3 = centre.get(k, Vector3(-9.0, -9.0, -2.0))
		probe += " %s %d" % [k, towns.town_at(Vector2(v.x, v.y))]
		want += " %s %d" % [k, int(v.z) if k == "capital" or k == "city" else -1]
	TestFixtures.check(res, "town_at names a capital and a city centre and ignores station, temple and landmark centres",
		centre.size() == 5 and probe == want, "got%s want%s" % [probe, want])
	if centre.size() < 5:
		return
	var day0: int = 1440 * 20
	var dep: int = day0 + 360
	var mid: int = day0 + 1440
	var bad: String = ""
	for k: String in ["capital", "city", "station", "temple", "landmark"]:
		var v: Vector3 = centre[k]
		var at: Vector2 = Vector2(v.x, v.y)
		var half: float = _reach(towns, at, Vector2.RIGHT) + _reach(towns, at, Vector2.LEFT) + 30.0
		var kind: StringName = &"foot" if k == "capital" or k == "station" else &"coach"
		var m: MapMercVehicles = _town_road(at + Vector2.LEFT * half, at + Vector2.RIGHT * half, kind, dep, 1920)
		var p: Dictionary = m._pose(3, mid)
		var shown: Dictionary = MapVehicleCases.pose(m, mid, 3)
		var town: bool = k == "capital" or k == "city"
		var ok: bool = (bool(p["hidden"]) and shown.is_empty()) if town else (not bool(p["hidden"])
				and not shown.is_empty() and (MapVehicleLayer.is_camp(shown) or MapVehicleLayer.is_party_camp(shown))
				and float(shown.get("camp_k", 0.0)) > 0.0)
		bad += "" if ok and (p["img"] as Vector2).distance_to(at) < 1.0 else " %s %s: %s" % [k, kind, _brief(p)]
	TestFixtures.check(res, "night halt in a capital (foot) or city (coach) is hidden with no camp; station, temple and "
		+ "landmark halts camp", bad == "", bad)
	var cv: Vector3 = centre["city"]
	var city: Vector2 = Vector2(cv.x, cv.y)
	var ci: int = int(cv.z)
	var tz: MapTownZone = MapTownZone.load_default()
	var far_px: float = MapTownZone.BAND_PX + 2.0
	var h: Vector2 = _zone_px_at(tz, city, Vector2.LEFT, far_px)
	var sm: MapMercVehicles = _town_road(h + Vector2.LEFT * 40.0, h + Vector2.RIGHT * 40.0, &"coach", dep, 1920)
	var sp: Dictionary = MapVehicleCases.pose(sm, mid, 3)
	TestFixtures.check(res, "coach halt %.0f px from a city element camps" % far_px,
		tz.dist_px(h) >= far_px - 0.5 and MapVehicleLayer.is_camp(sp)
		and not bool(sm._pose(3, mid)["hidden"]), "halt (%.1f, %.1f) %.1f px off; %s" % [h.x, h.y, tz.dist_px(h),
		_brief(sp)])
	var near_px: float = MapTownZone.ZONE_PX - 1.0
	for kind: StringName in [&"foot", &"coach"]:
		var hn: Vector2 = _zone_px_at(tz, city, Vector2.LEFT, near_px)
		var nm: MapMercVehicles = _town_road(hn + Vector2.LEFT * 40.0, hn + Vector2.RIGHT * 40.0, kind, dep, 1920)
		var np: Dictionary = nm._pose(3, mid)
		TestFixtures.check(res, "%s night halt %.0f px from a city element is hidden with no camp" % [kind, near_px],
			absf(tz.dist_px(hn) - near_px) <= 0.5 and bool(np["hidden"])
			and MapVehicleCases.pose(nm, mid, 3).is_empty() and (np["img"] as Vector2).distance_to(hn) < 1.0,
			"halt (%.1f, %.1f) %.1f px off; %s" % [hn.x, hn.y, tz.dist_px(hn), _brief(np)])
	var half_c: float = _reach(towns, city, Vector2.RIGHT) + _reach(towns, city, Vector2.LEFT) + 30.0
	var cm: MapMercVehicles = _town_road(city + Vector2.LEFT * half_c, city + Vector2.RIGHT * half_c, &"coach", dep, 1920)
	var lg: Vector4i = cm._legs(3)
	var vis: int = -1
	for t: int in range(mid, lg.y + 1):
		if not bool(cm._pose(3, t)["hidden"]):
			vis = t
			break
	var edge: Vector2 = _edge_pt(cm, towns, half_c, ci)
	var at_vis: Vector2 = cm._pose(3, maxi(vis, 0))["img"]
	var halt_at: Vector2 = cm._pose(3, mid)["img"]
	var path: Dictionary = cm._trips[3]["out"]
	var total: float = (path["w"] as PackedFloat32Array)[(path["w"] as PackedFloat32Array).size() - 1]
	var fresh: PackedVector4Array = HaltPlan.night_plan(total, PackedVector2Array(), lg.x, lg.y - lg.x,
		MapMoverKinds.cross_mult(&"coach"), 0.0, INF, MapMercVehicles._long_min(&"coach"))
	TestFixtures.check(res, "city halt: hidden at 23:00, seen at the halt point when the halt ends and at 07:00, arrival "
		+ "on schedule", bool(cm._pose(3, day0 + 1380)["hidden"]) and vis == day0 + 1800
		and at_vis.distance_to(halt_at) <= 1.0 and not MapVehicleCases.pose(cm, day0 + 1860, 3).is_empty()
		and lg.y == _sched_arrive(dep, 1920) and cm._trips[3]["plans"][0][1] == fresh
		and not MapVehicleCases.pose(cm, lg.y, 3).is_empty(),
		"seen %d img (%.1f, %.1f) halt (%.1f, %.1f) arrive %d want %d" % [vis, at_vis.x, at_vis.y, halt_at.x, halt_at.y,
		lg.y, _sched_arrive(dep, 1920)])
	var pv: Vector3 = centre["capital"]
	var cap: Vector2 = Vector2(pv.x, pv.y)
	var tm: MapMercVehicles = _town_road(cap + Vector2.LEFT * (_reach(towns, cap, Vector2.LEFT) + 4.0), cap, &"foot", dep,
		1920)
	var back: int = tm._legs(3).y + 600
	tm._links[3]["back_start"] = back
	TestFixtures.check(res, "target inside a capital: hidden at 23:00 of the halt night, seen at 07:00, drawn on the return",
		bool(tm._pose(3, day0 + 1380)["hidden"]) and not bool(tm._pose(3, day0 + 1860)["hidden"])
		and not MapVehicleCases.pose(tm, day0 + 1860, 3).is_empty() and not MapVehicleCases.pose(tm, back + 1, 3).is_empty(),
		"23:00 %s; 07:00 %s; return %s" % [_brief(tm._pose(3, day0 + 1380)), _brief(MapVehicleCases.pose(tm, day0 + 1860, 3)),
		_brief(MapVehicleCases.pose(tm, back + 1, 3))])
	for kind: StringName in [&"foot", &"coach"]:
		_town_nights(res, towns, city, kind, day0)
	var hm: MapMercVehicles = _town_road(city + Vector2.LEFT * half_c, city + Vector2.RIGHT * half_c, &"coach", dep, 1920)
	hm._trips[3]["holds"] = {}
	hm._trips[3]["late"] = {}
	hm._plan_leg(3, 0)
	var we: float = half_c + (edge - city).length()
	var wx: float = 0.5 * (half_c + we)
	var th: float = MapBridgeClaims.time_at(hm._trips[3]["plans"][0][1], wx)
	var until: int = ceili(th) + 120
	var held: bool = hm._hold({"id": 3, "leg": 0, "wa_clear": wx, "wa": wx}, until)
	var hp: Dictionary = hm._pose(3, until - 1)
	TestFixtures.check(res, "yield hold by day in a city after its night halt is seen, halted, until the claim clears",
		held and not bool(hm._pose(3, ceili(th) + 60)["hidden"]) and not bool(hp["hidden"]) and not bool(hp["moving"])
		and not MapVehicleCases.pose(hm, hm._legs(3).y, 3).is_empty(),
		"held %s at %.1f until %d: %s" % [held, th, until, _brief(hp)])
	var cpath: Dictionary = cm._trips[3]["out"]
	var starts: String = ""
	for hr: Vector2 in [Vector2(480.0, 1800.0), Vector2(1320.0, 1860.0), Vector2(480.0, 1200.0)]:
		var t0: float = float(day0) + hr.x
		var t1: float = float(day0) + hr.y
		var q: PackedVector4Array = PackedVector4Array([Vector4(float(dep), t0, 0.0, half_c), Vector4(t0, t1, half_c, half_c),
			Vector4(t1, t1 + 600.0, half_c, total)])
		var hs: PackedVector2Array = MapMercVehicles._hide_spans(q, cpath)
		starts += " %d" % (int(hs[0].x) - day0 if hs.size() == 1 else -hs.size())
	TestFixtures.check(res, "city halts from 08:00 to 06:00 and 22:00 to 07:00 hide from their start; 08:00 to 20:00 does not",
		starts == " 480 1320 0", "hide starts%s" % starts)
	var sim: MapVehicleSim = MapVehicleSim.new()
	var tab: HaltTable = HaltTable.new()
	tab.a = day0 + 1260
	tab.b = day0 + 1800
	sim._table = tab
	var plain: Dictionary = _halt_k(sim, mid)
	var inside: Dictionary = {"kind": &"coach", "moving": false, "entry_id": -1, "state": MapVehicleConst.Ambient.STOPPED,
		"img": city}
	sim.free()
	var city_sim: MapVehicleSim = MapVehicleSim.new()
	city_sim._table = tab
	city_sim._night_halt(0, mid, inside)
	TestFixtures.check(res, "ambient coach halting inside a city is hidden", bool(inside.get("hidden", false))
		and float(inside.get("camp_k", 0.0)) == float(plain.get("camp_k", -1.0)) and not plain.has("hidden"),
		"inside %s plain %s" % [inside, plain])
	city_sim.free()
	var pm: MapMercVehicles = _town_road(city + Vector2.LEFT * half_c, city + Vector2.RIGHT * half_c, &"coach", dep, 1920)
	var same: bool = true
	var off: String = ""
	for t: int in [mid, maxi(vis, mid), lg.y]:
		var cold: MapMercVehicles = _town_road(city - Vector2(half_c, 0.0), city + Vector2(half_c, 0.0), &"coach", dep, 1920)
		var first: String = str(cold.pose_at(t))
		pm.pose_at(lg.y + mid - t)
		var ok: bool = first == str(pm.pose_at(t)) and first == str(cold.pose_at(t))
		ok = ok and str(pm._pose(3, t)) == str(cold._pose(3, t))
		if not ok:
			off += " %d" % t
		same = same and ok
	TestFixtures.check(res, "pose_at matches a fresh instance whatever minute was asked before", same, "off at" + off)
	var ym: MapMercVehicles = _town_road(city + Vector2.LEFT * half_c, city + Vector2.RIGHT * half_c, &"coach", dep, 1920)
	ym._trips[3]["holds"] = {}
	ym._trips[3]["late"] = {}
	ym._plan_leg(3, 0)
	var wy: float = 0.5 * half_c
	while wy < 2.0 * half_c and not MapTownZone.load_default().zone(city + Vector2.LEFT * (half_c - wy)):
		wy += 1.0
	var ty: float = MapBridgeClaims.time_at(ym._trips[3]["plans"][0][1], wy)
	var yheld: bool = ym._hold({"id": 3, "leg": 0, "wa_clear": wy, "wa": wy}, day0 + 1380)
	var y_hid: bool = yheld and bool(ym._pose(3, day0 + 1350)["hidden"]) and bool(ym._pose(3, ceili(ty) + 30)["hidden"])
	TestFixtures.check(res, "a yield hold in a city zone running into the night hides from its start",
		ty < float(day0 + 1290) and y_hid, "held %s from %.1f: %s" % [yheld, ty, _brief(ym._pose(3, day0 + 1350))])
#Image px from q to the nearest city or capital texel of settle_hit within 32 px (999 when none), scanned with town_at
#at texel centres.
static func _town_px(towns: MapSettlements, q: Vector2) -> float:
	var sx: float = float(towns._hit.get_width()) / float(MapConst.IMG_W)
	var sy: float = float(towns._hit.get_height()) / float(MapConst.IMG_H)
	var best: float = 999.0
	for y: int in range(floori((q.y - 32.0) * sy), floori((q.y + 32.0) * sy) + 1):
		for x: int in range(floori((q.x - 32.0) * sx), floori((q.x + 32.0) * sx) + 1):
			if towns.town_at(Vector2((float(x) + 0.5) / sx, (float(y) + 0.5) / sy)) < 0:
				continue
			var r: Rect2 = Rect2(float(x) / sx, float(y) / sy, 1.0 / sx, 1.0 / sy)
			best = minf(best, Vector2(maxf(maxf(r.position.x - q.x, 0.0), q.x - r.end.x),
				maxf(maxf(r.position.y - q.y, 0.0), q.y - r.end.y)).length())
	return best
#First point along dir from the town edge _reach finds from p, in 0.25 px steps, whose texel distance to a city
#reaches px.
static func _at_town_px(towns: MapSettlements, p: Vector2, dir: Vector2, px: float) -> Vector2:
	var from: Vector2 = p + dir * maxf(_reach(towns, p, dir) - 1.0, 0.0)
	var q: Vector2 = from
	for k: int in 400:
		q = from + dir * 0.25 * float(k)
		if _town_px(towns, q) >= px:
			return q
	return q
#A party of kind on a road inside the city footprint halts there two nights: hidden at 23:00 of each night and drawn
#at 07:00 of each next morning.
static func _town_nights(res: Dictionary, towns: MapSettlements, city: Vector2, kind: StringName, day0: int) -> void:
	var a: float = 0.4 * minf(_reach(towns, city, Vector2.LEFT), _reach(towns, city, Vector2.RIGHT))
	var m: MapMercVehicles = _town_road(city + Vector2.LEFT * a, city + Vector2.RIGHT * a, kind, day0 + 360, 3000)
	var got: String = ""
	for t: int in [day0 + 1380, day0 + 1860, day0 + 2820, day0 + 3300]:
		var night: bool = posmod(t, 1440) == 1380
		var p: Dictionary = m._pose(3, t)
		var drawn: bool = not MapVehicleCases.pose(m, t, 3).is_empty()
		got += " m%d state %d hidden %s drawn %s" % [t - day0, int(p.get("state", -1)), bool(p["hidden"]), drawn]
		if bool(p["hidden"]) != night or drawn == night or towns.town_at(p["img"]) < 0:
			got += " bad"
	TestFixtures.check(res, "%s in a city: hidden at 23:00, seen at 07:00, hidden again at 23:00 the next night" % kind,
		not got.contains("bad"), got)
#Vector2i(samples, moving samples) at 22:30, 23:30 .. 05:30 of every night from from_m to to_m.
static func _night_moves(m: MapMercVehicles, from_m: int, to_m: int) -> Vector2i:
	var n: Vector2i = Vector2i.ZERO
	var dusk: int = from_m - posmod(from_m, 1440) - 1440 + MapVehicleConst.NIGHT_HALT_FROM + 30
	while dusk < to_m:
		for h: int in 8:
			var t: int = dusk + h * 60
			if t >= from_m and t < to_m:
				var p: Dictionary = MapVehicleCases.pose(m, t, 3)
				n += Vector2i(1, 1 if bool(p.get("moving", false)) else 0)
		dusk += 1440
	return n
static func _night_legs(res: Dictionary) -> void:
	var day0: int = 1440 * 10
	var sh: MapMercVehicles = _road(day0 + 1080, 300)
	var p0: Dictionary = MapVehicleCases.pose(sh, day0 + 1440, 3)
	TestFixtures.check(res, "300 awake min from 18:00: OUT camp at 00:00 with camp_k 1, AT_TARGET from 07:00",
		sh._legs(3).y == day0 + 1860 and MapVehicleLayer.is_camp(p0) and float(p0["camp_k"]) == 1.0
		and int(MapVehicleCases.pose(sh, day0 + 1859, 3)["state"]) == S.OUT
		and int(MapVehicleCases.pose(sh, day0 + 1860, 3)["state"]) == S.AT_TARGET, "%s %s" % [sh._legs(3), _brief(p0)])
	var bad: String = ""
	for h: int in range(6, 22):
		for mins: int in [300, 3000]:
			var d: int = day0 + h * 60 + 7
			var out_end: int = _sched_arrive(d, mins)
			var bs: int = out_end + 600
			var lg: Vector4i = _road(d, mins, bs)._legs(3)
			var held: Vector4i = _road(d, mins)._legs(3)
			if lg != Vector4i(d, out_end, bs, _sched_arrive(bs, mins)) or held.z != MapMercVehicles.LEG_NEVER:
				bad += " %d/%d %s" % [h, mins, lg]
	TestFixtures.check(res, "legs match the scheduler out arrival and back arrival for departs 06:07 to 21:07; none before",
		bad == "", bad)
	var fn: MapMercVehicles = _road(day0 + 360, 1080)
	var c: Dictionary = MapVehicleCases.pose(fn, day0 + 1380, 3)
	TestFixtures.check(res, "out leg ending 08:00: OUT camp at 23:00 the night before, moving at 07:00, AT_TARGET at 08:00",
		fn._legs(3).y == day0 + 1920 and int(c["state"]) == S.OUT and MapVehicleLayer.is_camp(c)
		and float(c["camp_k"]) == 1.0 and bool(MapVehicleCases.pose(fn, day0 + 1860, 3)["moving"])
		and int(MapVehicleCases.pose(fn, day0 + 1920, 3)["state"]) == S.AT_TARGET, _brief(c))
	var bk: MapMercVehicles = _road(day0 + 360, 300, day0 + 1200)
	var b: Dictionary = MapVehicleCases.pose(bk, day0 + 1440, 3)
	TestFixtures.check(res, "turned for home at 20:00: BACK camp at 00:00, home and DONE at 09:00",
		int(b["state"]) == S.BACK and MapVehicleLayer.is_camp(b) and bk._legs(3).w == day0 + 1980
		and MapVehicleCases.pose(bk, day0 + 1980, 3).is_empty(), _brief(b))
#Long no-stop spans at dusk: the coach drives on to the next stop and halts there until 06:00.
static func _no_stop_halts(res: Dictionary) -> void:
	var day0: int = 1440 * 10
	var ahead: MapMercVehicles = _road(day0 + 360, 1080, -1, PackedVector2Array([Vector2(550, 990)]))
	var on: MapMercVehicles = _road(day0 + 360, 1080, -1, PackedVector2Array([Vector2(0, 984)]))
	var a: Dictionary = MapVehicleCases.pose(ahead, day0 + 1430, 3)
	var o: Dictionary = MapVehicleCases.pose(on, day0 + 1350, 3)
	var na: Vector2i = _night_moves(ahead, day0 + 360, day0 + 1920)
	var no: Vector2i = _night_moves(on, day0 + 360, day0 + 1920)
	TestFixtures.check(res, "long span ahead at dusk: drives on to w 990 and halts there to 06:00",
		not bool(a["moving"]) and is_equal_approx((a["img"] as Vector2).x, AT.x + 990.0) and MapVehicleLayer.is_camp(a)
		and bool(MapVehicleCases.pose(ahead, day0 + 1320, 3)["moving"])
		and bool(MapVehicleCases.pose(ahead, day0 + 1420, 3)["moving"]) and na.y > 0
		and bool(MapVehicleCases.pose(ahead, day0 + 1860, 3)["moving"]), "%s %s" % [_brief(a), na])
	TestFixtures.check(res, "on a long span at 22:00: off it by 22:30 at w 984, halted to 06:00",
		not bool(o["moving"]) and is_equal_approx((o["img"] as Vector2).x, AT.x + 984.0) and MapVehicleLayer.is_camp(o)
		and bool(MapVehicleCases.pose(on, day0 + 1335, 3)["moving"]) and no.y == 0, "%s %s" % [_brief(o), no])
	var tg: MapMercVehicles = _road(day0 + 360, 1080, -1, PackedVector2Array([Vector2(0, 1000)]))
	var dr: Dictionary = MapVehicleCases.pose(tg, day0 + 1380, 3)
	var last: Dictionary = MapVehicleCases.pose(tg, day0 + 1450, 3)
	TestFixtures.check(res, "span to the target at dusk: drives on, AT_TARGET after arrival",
		int(dr.get("state", -1)) == S.OUT and bool(dr.get("moving", false))
		and int(last.get("state", -1)) == S.AT_TARGET and is_equal_approx((last["img"] as Vector2).x, AT.x + 1000.0)
		and not MapVehicleLayer.is_camp(last) and tg._legs(3).y == _sched_arrive(day0 + 360, 1080),
		"%s / %s %s" % [_brief(dr), _brief(last), tg._legs(3)])
	var home: MapMercVehicles = _road(day0 + 360, 300, day0 + 1080, PackedVector2Array([Vector2(0, 1000)]))
	var hb: Dictionary = MapVehicleCases.pose(home, day0 + 1335, 3)
	var hd: Dictionary = MapVehicleCases.pose(home, day0 + 1380, 3)
	TestFixtures.check(res, "back span to home at 22:00: moving BACK at 22:15, home and DONE (not drawn) by 23:00",
		int(hb.get("state", -1)) == S.BACK and bool(hb["moving"]) and hd.is_empty() and home._legs(3).w > day0 + 1380,
		"%s %s %s" % [_brief(hb), hd, home._legs(3)])
#A foot span longer than one awake day: camped before it, entered at 06:00, walked through without a halt, on time.
static func _long_span(res: Dictionary) -> void:
	var day0: int = 1440 * 10
	var m: MapMercVehicles = _foot_road(day0 + 360, 6000)
	m._trips[3]["out"]["no_stop"] = PackedVector2Array([Vector2(100, 900)])
	var lg: Vector4i = m._legs(3)
	var enter: int = -1
	var leave: int = -1
	var held_before: bool = false
	var inside_halt: int = 0
	for t: int in range(lg.x, lg.y + 1):
		var p: Dictionary = MapVehicleCases.pose(m, t, 3)
		var w: float = (p["img"] as Vector2).x - AT.x
		if w <= 100.01 and not bool(p["moving"]) and t > lg.x + 60:
			held_before = true
		if w > 100.01 and enter < 0:
			enter = t - 1
		if w >= 899.99 and leave < 0:
			leave = t
		if w > 100.01 and w < 899.99 and not bool(p["moving"]):
			inside_halt += 1
	var end: Dictionary = MapVehicleCases.pose(m, lg.y, 3)
	TestFixtures.check(res, "foot span longer than an awake day: camped before it, entered at 06:00, no halt inside, on time",
		held_before and posmod(enter, 1440) == MapVehicleConst.NIGHT_HALT_TO and inside_halt == 0
		and leave - enter > int(MapBridgeClaims.LONG_SPAN_MIN) and lg.y == _sched_arrive(day0 + 360, 6000)
		and is_equal_approx((end["img"] as Vector2).x, AT.x + 1000.0)
		and (m._trips[3].get("late", {}) as Dictionary).is_empty(),
		"enter %d leave %d halts %d legs %s end %s" % [enter, leave, inside_halt, lg, _brief(end)])
#A half-resolution rail mask with rail bed from AT.x + x0 to AT.x + x1 on rows AT.y - 2 to AT.y + 2 (image px).
static func _rail_img(x0: float, x1: float) -> Image:
	var m: Image = Image.create_empty(int(MapConst.IMG_W / 2.0), int(MapConst.IMG_H / 2.0), false, Image.FORMAT_L8)
	var bed: int = WalkGround.RAIL_BED
	m.fill_rect(Rect2i(floori((AT.x + x0) / 2.0), floori((AT.y - 2.0) / 2.0), ceili((x1 - x0) / 2.0), 2),
		Color8(bed, bed, bed))
	return m
#_road walked on foot with the no-stop spans and rail-only spans of a rail bed from w x0 to x1, no discs.
static func _rail_road(depart: int, out_min: int, x0: float, x1: float) -> MapMercVehicles:
	var m: MapMercVehicles = _foot_road(depart, out_min)
	for leg: String in ["out", "back"]:
		var path: Dictionary = m._trips[3][leg]
		path["no_stop"] = MapMercVehicles._no_stop_discs(path, PackedByteArray([0]), PackedVector3Array(),
			MapMoverKinds.clear_px(&"foot"), _rail_img(x0, x1))
	return m
static func _near_spans(a: PackedVector2Array, b: PackedVector2Array, tol: float) -> bool:
	if a.size() != b.size():
		return false
	for i: int in a.size():
		if absf(a[i].x - b[i].x) > tol or absf(a[i].y - b[i].y) > tol:
			return false
	return true
#Rail bed runs of a foot walk: no-stop spans padded by the clearance, merged with a touching crossing disc; a short
#run is walked through at dusk, a run longer than an awake day halts at dusk inside it.
static func _rail_runs(res: Dictionary) -> void:
	var clear: float = MapMoverKinds.clear_px(&"foot")
	var path: Dictionary = {"pts": PackedVector2Array([AT, AT + Vector2(1000.0, 0.0)]),
		"w": PackedFloat32Array([0.0, 1000.0])}
	var rail: Image = _rail_img(100.0, 900.0)
	var lone: PackedVector2Array = MapMercVehicles._no_stop_discs(path, PackedByteArray([0]),
		PackedVector3Array([Vector3(AT.x + 950.0, AT.y, 5.0)]), clear, rail)
	var only: PackedVector2Array = path.get("rail_only", PackedVector2Array())
	var want: PackedVector2Array = PackedVector2Array([Vector2(100.0 - clear, 900.0 + clear), Vector2(945.0, 955.0)])
	var joined: PackedVector2Array = MapMercVehicles._no_stop_discs(path, PackedByteArray([0]),
		PackedVector3Array([Vector3(AT.x + 915.0, AT.y, 5.0)]), clear, rail)
	TestFixtures.check(res, "rail bed run of a foot walk is a no-stop span padded by the clearance; a crossing disc it "
		+ "touches merges with it",
		_near_spans(lone, want, 0.6) and _near_spans(only, want.slice(0, 1), 0.6)
		and _near_spans(joined, PackedVector2Array([Vector2(100.0 - clear, 920.0)]), 0.6)
		and (path.get("rail_only", PackedVector2Array()) as PackedVector2Array).is_empty(),
		"%s only %s joined %s" % [lone, only, joined])
	var day0: int = 1440 * 10
	var short: MapMercVehicles = _rail_road(day0 + 360, 1080, 700.0, 900.0)
	var dusk: Dictionary = MapVehicleCases.pose(short, day0 + 1323, 3)
	var after: Dictionary = MapVehicleCases.pose(short, day0 + 1380, 3)
	var ns: PackedVector2Array = short._trips[3]["out"]["no_stop"]
	var end_w: float = ns[0].y if ns.size() == 1 else -1.0
	TestFixtures.check(res, "short rail run at dusk: walked through to the span end, halted past it",
		bool(dusk.get("moving", false)) and (dusk["img"] as Vector2).x - AT.x > 700.0 - clear
		and not bool(after.get("moving", true)) and absf((after["img"] as Vector2).x - AT.x - end_w) <= 0.01
		and MapVehicleLayer.is_party_camp(after) and not bool(after.get("rail_camp", true)),
		"%s / %s spans %s" % [_brief(dusk), _brief(after), ns])
	var long: MapMercVehicles = _rail_road(day0 + 360, 6000, 100.0, 900.0)
	var lg: Vector4i = long._legs(3)
	var halts: int = 0
	var bad: String = ""
	for t: int in range(lg.x, lg.y + 1, 30):
		var p: Dictionary = MapVehicleCases.pose(long, t, 3)
		var w: float = (p["img"] as Vector2).x - AT.x
		if w > 100.0 and w < 900.0 and not bool(p["moving"]) and MapVehicleLayer.is_party_camp(p):
			halts += 1
			var c: float = fposmod(float(t), 1440.0)
			bad += "" if c >= MapVehicleConst.NIGHT_HALT_FROM or c < MapVehicleConst.NIGHT_HALT_TO else " t%d" % t
	TestFixtures.check(res, "rail run longer than an awake day: night halts inside it, at night only, arrival on time",
		halts > 0 and bad == "" and lg.y == _sched_arrive(day0 + 360, 6000)
		and (long._trips[3].get("late", {}) as Dictionary).is_empty(), "halts %d%s legs %s" % [halts, bad, lg])
	var mixed: String = ""
	var kinds: Vector2i = Vector2i.ZERO
	var foot: float = MapMoverKinds.cross_mult(&"foot")
	for v_max: float in [INF, 0.35]:
		for ln: int in range(200, 1160, 20):
			var rail_span: PackedVector2Array = PackedVector2Array([Vector2(20.0, 20.0 + ln)])
			var q: PackedVector4Array = HaltPlan.night_plan(1200.0, rail_span, day0 + 360, 4320, foot, 0.0, v_max,
				MapBridgeClaims.LONG_SPAN_MIN, rail_span)
			var stay: Vector2i = _span_nights(q, rail_span[0])
			kinds += Vector2i(1 if stay.x > 0 else 0, 1 if stay.y > 0 else 0)
			mixed += " %s/%d" % [v_max, ln] if stay.x > 0 and stay.y > 0 else ""
	TestFixtures.check(res, "rail runs around an awake day, on time and late: each run either halts at night inside or is "
		+ "walked through, never both", mixed == "" and kinds.x > 0 and kinds.y > 0,
		"camping %d walked %d mixed%s" % [kinds.x, kinds.y, mixed])
	var flips: String = ""
	var refits: int = 0
	var start: int = day0 + 360
	var end_t: int = start + 4320
	var awake: float = HaltPlan.moved_f(end_t) - HaltPlan.moved_f(start)
	for ln: int in range(200, 1160, 40):
		var rs: PackedVector2Array = PackedVector2Array([Vector2(20.0, 20.0 + ln)])
		var q0: PackedVector4Array = HaltPlan.night_plan(1200.0, rs, start, 4320, foot, 0.0, INF,
			MapBridgeClaims.LONG_SPAN_MIN, rs)
		var pace: float = HaltPlan.pace(rs, 1200.0, foot) / awake
		for e: Vector4 in q0:
			if e.z == e.w or e.z <= rs[0].x + 1.0 or e.z >= rs[0].y - 1.0 or ceili(e.x) >= end_t:
				continue
			for v_max: float in [MapBridgeClaims.FIT_MAX * pace, pace]:
				var at: int = ceili(e.x)
				var nq: PackedVector4Array = MapBridgeClaims.cut(q0, e.x, e.z)
				nq.append(Vector4(e.x, float(at), e.z, e.z))
				nq.append_array(HaltPlan.night_plan(1200.0, rs, at, end_t - at, foot, e.z, v_max,
					MapBridgeClaims.LONG_SPAN_MIN, rs))
				var stay: Vector2i = _span_nights(nq, rs[0])
				refits += 1
				flips += " %d@%.0f/%.2f" % [ln, e.z, v_max] if stay.x > 0 and stay.y > 0 else ""
	TestFixtures.check(res, "rail run plan refit from a point inside the run with a capped pace keeps the first choice: "
		+ "never both a night halt inside and a night walk through", flips == "" and refits > 0,
		"refits %d flips%s" % [refits, flips])
#Night plan q inside span s: x = halts strictly inside, y = minutes moved at night (clock clear of the night bounds).
static func _span_nights(q: PackedVector4Array, s: Vector2) -> Vector2i:
	var out: Vector2i = Vector2i.ZERO
	for e: Vector4 in q:
		if e.z == e.w and e.z > s.x + 0.01 and e.z < s.y - 0.01 and e.y - e.x > 1.0:
			out.x += 1
		elif e.z != e.w and e.z >= s.x - 0.01 and e.w <= s.y + 0.01:
			for t: int in range(ceili(e.x), floori(e.y)):
				var c: float = fposmod(float(t) + 0.5, 1440.0)
				out.y += 1 if c > MapVehicleConst.NIGHT_HALT_FROM + 1.0 or c < MapVehicleConst.NIGHT_HALT_TO - 1.0 else 0
	return out
#Shortest distance from q to the rail cells of _rail_img(x0, x1).
static func _rail_gap(q: Vector2, x0: float, x1: float) -> float:
	var r: Rect2 = Rect2(AT.x + x0, AT.y - 2.0, x1 - x0, 4.0)
	var d: Vector2 = Vector2(maxf(maxf(r.position.x - q.x, 0.0), q.x - r.end.x), maxf(maxf(r.position.y - q.y, 0.0),
		q.y - r.end.y))
	return d.length()
#A party halted inside a long rail run camps beside the track: fire and every seat at least the rail margin off it.
static func _rail_camp(res: Dictionary, host: Node) -> void:
	var day0: int = 1440 * 10
	var long: MapMercVehicles = _rail_road(day0 + 360, 6000, 100.0, 900.0)
	var lg: Vector4i = long._legs(3)
	var p: Dictionary = {}
	for t: int in range(lg.x, lg.y + 1, 30):
		var q: Dictionary = MapVehicleCases.pose(long, t, 3)
		var w: float = (q["img"] as Vector2).x - AT.x
		if w > 120.0 and w < 880.0 and MapVehicleLayer.is_party_camp(q):
			p = q
			break
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	_flat(layer)
	layer.rail = _rail_img(100.0, 900.0)
	var place: Dictionary = layer._party_place(p) if not p.is_empty() else {}
	var margin: float = MapVehicleLayer.RAIL_CAMP_MARGIN_PX * MapCardSpec.WALKER_SCALE
	var gap: float = INF
	if not place.is_empty():
		var n: int = (p["members"] as PackedVector3Array).size()
		gap = _rail_gap(place["fire"], 100.0, 900.0)
		for i: int in n:
			gap = minf(gap, _rail_gap(MapWalkerSource.seat_of(place["fire"], i, n, float(p["heading"])), 100.0, 900.0))
	TestFixtures.check(res, "halt inside a long rail run camps beside the track, fire and seats the rail margin off it",
		not p.is_empty() and bool(p.get("rail_camp", false)) and not place.is_empty() and gap >= margin - 0.001
		and not place.has("trail"),
		"gap %.2f margin %.2f %s %s" % [gap, margin, _brief(p) if not p.is_empty() else "no halt", place])
	var anchors: PackedVector3Array = p.get("rail_slide", PackedVector3Array())
	var step: float = MapMercVehicles.RAIL_SLIDE_STEP_PX * MapCardSpec.WALKER_SCALE
	var only: PackedVector2Array = (long._trips[3]["out"] as Dictionary).get("rail_only", PackedVector2Array())
	var span: Vector2 = Vector2(AT.x + only[0].x, AT.x + only[0].y) if only.size() == 1 else Vector2.ZERO
	var halt_x: float = (p.get("img", AT) as Vector2).x
	var want: PackedFloat32Array = PackedFloat32Array()
	var s: int = 1
	while halt_x + step * s < span.y or halt_x - step * s > span.x:
		for d: float in [step * s, -step * s]:
			if halt_x + d < span.y and halt_x + d > span.x:
				want.append(halt_x + d)
		s += 1
	if want.size() > MapMercVehicles.RAIL_SLIDE_MAX:
		want.resize(MapMercVehicles.RAIL_SLIDE_MAX)
	var laid: bool = not p.is_empty() and anchors.size() == want.size() and want.size() > 2
	for i: int in mini(anchors.size(), want.size()):
		laid = laid and absf(anchors[i].x - want[i]) <= 0.01 and absf(anchors[i].y - AT.y) <= 0.01
		laid = laid and absf(anchors[i].z) <= 0.0001
	TestFixtures.check(res, "halt inside a long rail run lays slide anchors along its span at the slide step, nearer first, "
		+ "ahead first on a tie, inside the span ends", laid,
		"%d of %d anchors from %.1f: %s" % [anchors.size(), want.size(), halt_x, str(anchors).left(160)])
	TestFixtures.check(res, "halt inside a long rail run lays no more slide anchors than the cap, nearest kept",
		anchors.size() == MapMercVehicles.RAIL_SLIDE_MAX,
		"%d anchors, cap %d" % [anchors.size(), MapMercVehicles.RAIL_SLIDE_MAX])
	MapTestFixtures.drop(layer)
#Ambient coach night halts inside the town zone (MapTownZone.ZONE_PX of a city element) are hidden for the whole stop
#when it holds a night minute; the coach shows again once it rolls on.
static func _ambient_town_hide(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "settle_hit"):
		return
	var towns: MapSettlements = MapSettlements.load_default()
	var city: Vector2 = Vector2.INF
	for i: int in towns.count():
		var r: Dictionary = towns.record(i)
		var c: Vector2 = Vector2(float(r.get("x", 0.0)), float(r.get("z", 0.0)))
		if String(r.get("kind", "")) == "city" and towns.town_at(c) >= 0:
			city = c
			break
	if city == Vector2.INF:
		TestFixtures.check(res, "ambient town hide: a city centre on a city texel", false, "none")
		return
	var day: int = 1440 * 10
	var t: HaltTable = HaltTable.new()
	t.a = day + 1260
	t.b = day + 1500
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim._table = t
	var tz: MapTownZone = MapTownZone.load_default()
	var at: PackedVector2Array = [city, _at_town_px(towns, city, Vector2.LEFT, 7.0),
		_zone_px_at(tz, city, Vector2.LEFT, 7.0), _at_town_px(towns, city, Vector2.LEFT, 12.0)]
	var got: String = ""
	var want: String = ""
	var px: String = ""
	for i: int in at.size():
		var p: Dictionary = {"kind": &"coach", "moving": false, "entry_id": -1, "img": at[i],
			"state": MapVehicleConst.Ambient.STOPPED}
		sim._night_halt(i, day + 1440, p)
		got += " %s/%s" % [bool(p.get("night_halt", false)), bool(p.get("hidden", false))]
		want += " true/%s" % [i == 0 or i == 2 or (i == 1 and tz.zone(at[i]))]
		px += " %.2f px (zone %.2f)" % [_town_px(towns, at[i]), tz.dist_px(at[i])]
	sim.free()
	TestFixtures.check(res, "ambient night halt on a city texel is hidden, 7 px off it hidden only inside the town zone, "
		+ "7 px from a city element is hidden, 12 px off a city texel is not", got == want and got.begins_with(" true/true") and got.ends_with(" true/false"),
		got + " want" + want + px)
	var row: HaltTable = HaltTable.new()
	row.a = day + 1260
	row.b = day + 1500
	var km: float = MapConst.km(100.0)
	row._rows.append({"kind": "coach", "livery": ""})
	var mid: Vector2 = MapSpace.img_to_map(city)
	row._paths.append(PackedVector2Array([mid + Vector2.LEFT * 20.0, mid + Vector2.RIGHT * 20.0]))
	row._cums.append(PackedFloat32Array([0.0, km]))
	row._segs.append(PackedFloat32Array([0.0, row.a, 0.0, km * 0.5, row.a, row.b, km * 0.5, km * 0.5,
		row.b, row.b + 600, km * 0.5, km]))
	row._tans.append(PackedFloat32Array())
	row._arcs.append(PackedFloat32Array())
	row._cycles.append(0)
	row._offsets.append(0)
	var live: MapVehicleSim = MapVehicleSim.new()
	live.setup(row, null, null)
	var seen: String = ""
	for m: int in [day + 1290, day + 1325, day + 1440, day + 1495, day + 1530]:
		live.refresh(m, true)
		var p: Dictionary = live.poses()[0] if live.poses().size() == 1 else {}
		seen += " %s/%s" % ["moving" if bool(p.get("moving", true)) else "halt", bool(p.get("hidden", false))]
	live.free()
	TestFixtures.check(res,
		"ambient coach halted in a city over the night hides at 21:30, 22:05, 00:00, 00:55, shows rolling at 01:30",
		seen == " halt/true halt/true halt/true halt/true moving/false", seen)
static func _halt_k(sim: MapVehicleSim, e: int) -> Dictionary:
	var p: Dictionary = {"kind": &"coach", "moving": false, "entry_id": -1, "state": MapVehicleConst.Ambient.STOPPED}
	sim._night_halt(0, e, p)
	return p
static func _ambient_night_halt(res: Dictionary) -> void:
	var day: int = 1440 * 10
	var t: HaltTable = HaltTable.new()
	t.a = day + 1260
	t.b = day + 1800
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim._table = t
	var ks: Vector4 = Vector4(float(_halt_k(sim, day + 1325).get("camp_k", -1.0)),
		float(_halt_k(sim, day + 1440).get("camp_k", -1.0)), float(_halt_k(sim, day + 1795).get("camp_k", -1.0)),
		float(_halt_k(sim, day + 1290).get("camp_k", -1.0)))
	t.a = day + 1340
	t.b = day + 1810
	var late: Dictionary = _halt_k(sim, day + 1345)
	t.a = day + 1360
	t.b = day + 1800
	var k40: Vector3 = Vector3(float(_halt_k(sim, day + 1365).get("camp_k", -1.0)),
		float(_halt_k(sim, day + 1375).get("camp_k", -1.0)), float(_halt_k(sim, day + 1350).get("camp_k", -1.0)))
	t.a = day + 1260
	t.b = day + 1920
	var layover: float = float(_halt_k(sim, day + 1795).get("camp_k", -1.0))
	TestFixtures.check(res,
		"ambient night halt: camp_k 1/3, 1, 1/3 at 22:05, 00:00, 05:55; none at 21:30; ramps from 22:20 and from 22:40",
		ks.is_equal_approx(Vector4(1.0 / 3, 1.0, 1.0 / 3, -1.0)) and bool(late.get("night_halt", false))
		and is_equal_approx(float(late["camp_k"]), 1.0 / 3) and MapVehicleLayer.is_camp(late)
		and k40.is_equal_approx(Vector3(1.0 / 3, 1.0, -1.0)), "%s %s %s" % [ks, late, k40])
	TestFixtures.check(res, "ambient stop running past 06:00: camp_k 1/3 at 05:55", is_equal_approx(layover, 1.0 / 3),
		str(layover))
	t.a = day - 1440 * 20
	t.b = day + 1800
	var long_k: float = float(_halt_k(sim, day + 1440).get("camp_k", -1.0))
	var long_start: int = sim._stop_start(0, day + 1440, t.b)
	TestFixtures.check(res, "ambient stop longer than eight days: probe start inside the stop, camp_k in 0..1",
		long_start >= t.a and long_start <= day + 1440 and long_k >= 0.0 and long_k <= 1.0,
		"start %d from %d k %s" % [long_start, t.a, long_k])
	sim.free()
	var row: HaltTable = HaltTable.new()
	row.a = day + 1260
	row.b = day + 1500
	var km: float = MapConst.km(100.0)
	row._rows.append({"kind": "coach", "livery": ""})
	row._paths.append(PackedVector2Array([Vector2(400.0, 400.0), Vector2(500.0, 400.0)]))
	row._cums.append(PackedFloat32Array([0.0, km]))
	row._segs.append(PackedFloat32Array([0.0, row.a, 0.0, km * 0.5, row.a, row.b, km * 0.5, km * 0.5,
		row.b, row.b + 600, km * 0.5, km]))
	row._tans.append(PackedFloat32Array())
	row._arcs.append(PackedFloat32Array())
	row._cycles.append(0)
	row._offsets.append(0)
	var live: MapVehicleSim = MapVehicleSim.new()
	live.setup(row, null, null)
	live.refresh(day + 1440, true)
	var halt: Dictionary = live.poses()[0] if live.poses().size() == 1 else {}
	live._yield_shown[0] = 1
	var held: Dictionary = live._build(1.0)[0]
	live.refresh(day + 1530, true)
	var rolling: Dictionary = live.poses()[0] if live.poses().size() == 1 else {}
	TestFixtures.check(res, "sim build: coach stopped at 00:00 is a night-halt camp; yielding or moving at 01:30 is not",
		bool(halt.get("night_halt", false)) and float(halt.get("camp_k", 0.0)) > 0.0 and MapVehicleLayer.is_camp(halt)
		and not held.has("night_halt") and bool(rolling.get("moving", false)) and not rolling.has("night_halt"),
		"%s / %s / %s" % [halt, held, rolling])
	live.free()
static func _trip_survey(res: Dictionary) -> void:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + "settlements.json")
	var home: Vector2 = MapPartyLinks.home_img()
	var day0: int = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1440
	var job: ActiveRun = _job()
	job.return_mode = "caravan"
	var worst: int = 0
	var trips: int = 0
	var acc: Dictionary = {"samples": 0, "moving": 0, "bad": "", "rim": INF, "drive": 0.0, "early": 0.0}
	var zs: MapVehicleZones = MapMercVehicles.zones()
	var discs: PackedVector3Array = zs.stop_discs(0.0, MapSpace.map_to_img(Vector2.ZERO)) if zs != null else PackedVector3Array()
	var shown: String = ""
	for r: Dictionary in (((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array):
		var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
		if trips >= 30 or t.distance_to(home) <= 60.0:
			continue
		var mo: Dictionary = RouteMeasure.measure(home, t, "caravan")
		if not bool(mo["ok"]) or not bool(RouteMeasure.measure(t, home, "caravan")["ok"]):
			continue
		var mins: int = int(mo["minutes"])
		var links: Array[Dictionary] = [{"entry_id": 3, "run": job, "target_img": t, "mode": "caravan",
			"return_mode": "caravan", "placed": true, "travel_min": mins, "back_start": -1}]
		var mv: MapMercVehicles = MapMercVehicles.new()
		mv.rebuild(links)
		if StringName(mv._trips[3]["kind_out"]) != &"coach":
			continue
		trips += 1
		for clock: int in [360, 480, 720, 960, 1200]:
			job.depart_minute = day0 + clock
			links[0]["back_start"] = -1
			var out_end: int = _sched_arrive(job.depart_minute, mins)
			worst = maxi(worst, absi(mv._legs(3).y - out_end))
			links[0]["back_start"] = out_end + 600
			var lg: Vector4i = mv._legs(3)
			worst = maxi(worst, absi(lg.w - _sched_arrive(lg.z, mins)))
			_night_survey(mv, lg, discs, acc)
			if shown == "" and clock == 720:
				shown = "merc 23:00 %s; 06:30 %s" % [_brief(MapVehicleCases.pose(mv, day0 + 1380, 3)),
					_brief(MapVehicleCases.pose(mv, day0 + 1830, 3))]
	TestFixtures.check(res, "30 caravan trips x departs 06/08/12/16/20:00: map leg ends equal the scheduler arrivals",
		trips == 30 and worst == 0, "trips %d worst %d min; scheduler next_due/_suspend walk per leg, back from out end + 600"
		% [trips, worst])
	TestFixtures.check(res, "merc coaches move at night only inside no-stop and approach spans (22:30..05:30 hourly, "
		+ "every round trip) and reach the leg end by end_t; the first L fire stays off the stop discs",
		acc["samples"] > 0 and acc["moving"] > 0 and acc["bad"] == "" and acc["rim"] < INF and acc["rim"] >= 0.45
		and float(acc.get("late", 0.0)) <= 0.5,
		("samples %d night moving %d; longest night drive-on %.2f min; largest early arrival %.2f min; latest %.2f min; "
		+ "fire to rim %.3f px%s; %s") % [acc["samples"], acc["moving"], acc["drive"], acc["early"],
		float(acc.get("late", 0.0)), acc["rim"], str(acc["bad"]).left(300), shown])
	var table: MapVehicleTimetable = MapVehicleTimetable.load_default()
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim._table = table
	var amb: Vector2i = Vector2i.ZERO
	var first: int = -1
	var rows: String = ""
	var unflagged: int = 0
	for i: int in (table.count() if table != null else 0):
		if str(table.row(i).get("kind", "")) != "coach":
			continue
		first = i if first < 0 else first
		var rm: int = 0
		for m: int in range(day0 + 1350, day0 + 1771, 5):
			var p: Dictionary = table.pose_at(i, m)
			amb.x += 1
			if bool(p["moving"]):
				rm += 1
				continue
			sim._night_halt(i, m, p)
			unflagged += 0 if bool(p.get("night_halt", false)) else 1
		amb.y += rm
		rows += " %d:%d" % [i, rm] if rm > 0 else ""
	var pa: Array[Dictionary] = []
	for m: int in [day0 + 1380, day0 + 1830]:
		var p: Dictionary = table.pose_at(first, m) if first >= 0 else {"img": Vector2.ZERO, "moving": true}
		p["kind"] = &"coach"
		p["entry_id"] = -1
		if first >= 0 and not bool(p["moving"]):
			sim._night_halt(first, m, p)
		pa.append(p)
	TestFixtures.check(res, "every ambient coach stopped at 22:30..05:30 (5 min samples, one night) is a night-halt camp",
		first >= 0 and amb.x > amb.y and unflagged == 0,
		"samples %d moving %d (row:samples%s) unflagged %d; ambient row %d 23:00 %s; 06:30 %s"
		% [amb.x, amb.y, rows, unflagged, first, _brief(pa[0]), _brief(pa[1])])
	sim.free()
#Entry 3, leaving at 08:00 on the day after the campaign starts.
static func _job() -> ActiveRun:
	var job: ActiveRun = ActiveRun.new()
	job.entry_id = 3
	job.depart_minute = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1920
	return job
static func _p(id: int, state: int, moving: bool, entry: int = 3, kind: StringName = &"coach") -> Dictionary:
	return {"entry_id": entry, "kind": kind, "img": AT, "heading": 0.0, "moving": moving, "state": state, "shared": 0,
		"id": id, "livery": "merc"}
static func _camp_state_and_pool(res: Dictionary) -> void:
	var bad: String = ""
	for w: Array in [[_p(4, S.OUT, false), true], [_p(4, S.BACK, false), true], [_p(4, S.OUT, true), false],
			[_p(4, S.WAIT_DAWN, false), false], [_p(4, S.AT_TARGET, false), false], [_p(4, S.OUT, false, 3, &"train"), false],
			[_p(4, MapVehicleConst.Ambient.YIELDING, false, -1), false],
			[_p(4, MapVehicleConst.Ambient.STOPPED, false, -1).merged({"night_halt": true}), true],
			[_p(4, MapVehicleConst.Ambient.STOPPED, true, -1).merged({"night_halt": true}), false],
			[_p(4, MapVehicleConst.Ambient.STOPPED, false, -1, &"train").merged({"night_halt": true}), false]]:
		bad += "" if MapVehicleLayer.is_camp(w[0]) == bool(w[1]) else " %s" % str(w[0])
	TestFixtures.check(res, "is_camp: halted OUT/BACK merc coaches and night-halted ambient coaches only", bad == "", bad)
	var job: ActiveRun = _job()
	var mv: MapMercVehicles = MapVehicleCases.vehicles(job, MapVehicleCases.target(), "caravan")
	var at: Callable = func(t: int) -> Dictionary: return mv._pose(3, job.depart_minute + t)
	var m: int = 900 if MapVehicleLayer.is_camp(at.call(900)) else (2340 if MapVehicleLayer.is_camp(at.call(2340)) else -1)
	TestFixtures.check(res,
		"a real coach run halts at 23:00 on its first clear night, not at 06:00, hidden only inside a city zone, and a "
		+ "seen halt keeps its img at 05:59 and 06:00",
		m > 0 and not MapVehicleLayer.is_camp(at.call(m + 420))
		and (bool(at.call(m)["hidden"]) or at.call(m + 419).get("img", Vector2.INF) == at.call(m + 420).get("img"))
		and bool(at.call(m)["hidden"]) == MapTownZone.load_default().zone(at.call(m)["img"]),
		"minute %d hidden %s" % [m, at.call(m).get("hidden", null) if m > 0 else null])
	var base: Image = Image.create_empty(16, 16, false, Image.FORMAT_RG8)
	base.fill(Color8(20, 0, 0))
	base.set_pixel(5, 4, Color8(20, 255, 0))
	var raw: PackedByteArray = base.get_data()
	var pool: MapCampPool = MapCampPool.new()
	var on: bool = pool.setup(ImageTexture.create_from_image(base), base)
	TestFixtures.check(res, "pool setup on an RG8 fixture; off without a texture",
		on and not MapCampPool.new().setup(null, base), "")
	if not on: return
	var first: bool = pool.set_camps(PackedVector2Array([Vector2(9.0, 9.0)]))
	var img: Image = pool.image()
	TestFixtures.check(res, "camp splat: R 255 at its block, base 3 blocks away, ruin block kept",
		first and img.get_pixel(4, 4).r8 == 255
		and img.get_pixel(7, 4).r8 == 20 and img.get_pixel(5, 4).r8 == 20 and img.get_pixel(5, 4).g8 == 255, "")
	TestFixtures.check(res, "the same set again uploads nothing",
		not pool.set_camps(PackedVector2Array([Vector2(9.0, 9.0)])), "")
	TestFixtures.check(res, "an empty set restores the base",
		pool.set_camps(PackedVector2Array()) and pool.image().get_data() == raw, "")
static func _row(layer: MapVehicleLayer, model: StringName) -> Vector3:
	var a: Array = layer._bufs.get(model, [])
	return Vector3(float(a[3]), float(a[7]), float(a[11])) if a.size() >= 16 else Vector3.INF
#Lengths of the x, y and z basis columns of the first instance of a model.
static func _scales(layer: MapVehicleLayer, model: StringName) -> Vector3:
	var a: Array = layer._bufs.get(model, [])
	if a.size() < 16:
		return Vector3.ZERO
	return Vector3(Vector3(float(a[0]), float(a[4]), float(a[8])).length(),
		Vector3(float(a[1]), float(a[5]), float(a[9])).length(), Vector3(float(a[2]), float(a[6]), float(a[10])).length())
static func _side(layer: MapVehicleLayer, p: Dictionary) -> float:
	layer.push([p])
	return _row(layer, &"vh_coach|merc").z - MapSpace.img_to_world(AT, 0.0).z
static func _shown(layer: MapVehicleLayer, node: String, model: StringName) -> int:
	var inst: MapInstanceLayer = layer.get_node_or_null(node) as MapInstanceLayer
	var n: Variant = inst._nodes.get(model) if inst != null else null
	return (n as MultiMeshInstance3D).multimesh.visible_instance_count if n is MultiMeshInstance3D else -1
#Transform floats the layer holds for coach models over every livery.
static func _coach_floats(layer: MapVehicleLayer) -> int:
	var total: int = 0
	for model: StringName in layer._bufs:
		if String(model).begins_with("vh_coach"):
			total += (layer._bufs[model] as Array).size()
	return total
static func _none(layer: MapVehicleLayer) -> bool:
	return layer.camps().is_empty() and layer.camps_all().is_empty() and not _row(layer, &"campfire|camp").is_finite()
static func _camp_layer(res: Dictionary, host: Node) -> void:
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	_flat(layer)
	var a: float = _side(layer, _p(4, S.OUT, false))
	var b: float = _side(layer, _p(5, S.OUT, false))
	TestFixtures.check(res, "ids 4 and 5 camp in an L on opposite sides of the road", absf(absf(a) - SIDE) < 0.01
		and absf(absf(b) - SIDE) < 0.01 and a * b < 0.0, "%.3f %.3f" % [a, b])
	var z: float = _side(layer, _p(4, S.OUT, false).merged({"camp_k": 0.5}, true))
	TestFixtures.check(res, "camp_k 0.5: head half way out, no camp, kit or fire",
		absf(absf(z) - 0.5 * SIDE) < 0.01 and _none(layer)
		and not _row(layer, &"fire_brazier").is_finite(), "%.3f" % z)
	var water: float = MapSpace.height_to_y(MapConst.WATER_H)
	layer.ground = func(q: Vector2) -> float: return water if q.y > AT.y + 1.0 else water + 3.0
	layer.clear_camp_cache()
	TestFixtures.check(res, "water on the + side: camp on the - side", absf(_side(layer, _p(4, S.OUT, false)) + SIDE) < 0.01
		and layer.camps_all().size() == 1 and layer.camps_all()[0].y < AT.y, str(layer.camps_all()))
	layer.ground = func(q: Vector2) -> float: return water + 3.0 if absf(q.y - AT.y) < 1.0 else water
	layer.clear_camp_cache()
	TestFixtures.check(res, "water both sides: no camp, on the road",
		absf(_side(layer, _p(6, S.OUT, false))) < 0.01 and _none(layer), "")
	layer.ground = func(q: Vector2) -> float: return water + 3.0 + q.x * 0.01 + q.y * 0.02
	layer.clear_camp_cache()
	TestFixtures.check(res, "camp draws one campfire kit and one fire card off the road",
		absf(_side(layer, _p(4, S.OUT, false))) > 1.0
		and _shown(layer, "Instances", &"campfire|camp") == 1 and _shown(layer, "CampFires", &"fire_brazier") == 1, "")
	var off: Vector3 = _row(layer, &"fire_brazier") - _row(layer, &"campfire|camp") - layer._flame.get_center() * Vector3(1, 0, 1)
	TestFixtures.check(res, "fire card centres on the kit flame at the kit ground y; card y scale 1",
		layer._flame.has_volume()
		and off.length() < 0.01 and float(layer._bufs[&"fire_brazier"][5]) == 1.0, "%s" % off)
	layer.push([_p(4, S.OUT, true)])
	TestFixtures.check(res, "a moving pose drops kit and card; 19 meshes", _shown(layer, "Instances", &"campfire|camp") == 0
		and _shown(layer, "CampFires", &"fire_brazier") == 0 and layer._meshes.size() == 19, "")
	layer.push([_p(8, S.OUT, true)])
	layer.push([])
	layer.push([_p(8, S.OUT, true).merged({"img": AT + Vector2(0.0, 5.0)}, true)])
	var o: Vector3 = _row(layer, &"vh_coach|merc") - MapSpace.img_to_world(AT + Vector2(-MapCoachTow.COACH_BACK, 5.0), 0.0)
	TestFixtures.check(res, "an id left out of one push reseeds straight 5 px on", Vector2(o.x, o.z).length() < 0.01,
		str(o))
	layer.ground = func(_q: Vector2) -> float: return water + 3.0
	layer.clear_camp_cache()
	layer.push([_p(4, MapVehicleConst.Ambient.STOPPED, false, -1).merged({"night_halt": true, "camp_k": 1.0}, true)])
	TestFixtures.check(res, "a night-halted ambient coach camps off the road with one kit and one fire card",
		layer.camps().size() == 1 and _shown(layer, "Instances", &"campfire|camp") == 1
		and _shown(layer, "CampFires", &"fire_brazier") == 1, str(layer.camps()))
	var rail: Image = Image.create_empty(int(MapConst.IMG_W / 4.0), int(MapConst.IMG_H / 4.0), false, Image.FORMAT_L8)
	rail.fill_rect(Rect2i(0, int(AT.y / 4.0), rail.get_width(), 7), Color8(255, 255, 255))
	layer.rail = rail
	layer.clear_camp_cache()
	var rs: float = _side(layer, _p(4, S.OUT, false))
	TestFixtures.check(res, "rail beside the road on the + side: camp on the - side",
		absf(rs + SIDE) < 0.01 and layer.camps_all().size() == 1 and layer.camps_all()[0].y < AT.y,
		"%.3f %s" % [rs, layer.camps_all()])
	layer.rail = null
	layer.clear_camp_cache()
	MapTestFixtures.drop(layer)
#Compact camp tier: a halt with ponds close on both road sides camps with its coach on the shoulder and keeps its head.
static func _compact_tier(res: Dictionary, host: Node) -> void:
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	_flat(layer)
	var shape: Dictionary = MapCoachTow.camp_shape()
	var tiers: Array = shape["tiers"]
	var all: int = 0
	for t: int in tiers.size():
		all += MapCampLayout.count(shape, t)
	var open: Dictionary = layer._camp_place(_p(4, S.OUT, false))
	TestFixtures.check(res, "compact tier: open ground keeps tier 0 and candidate 0",
		tiers.size() == 3 and not open.is_empty() and int(open["tier"]) == 0 and int(open["k"]) == 0, str(open).left(200))
	var overlaps: String = ""
	for t: int in tiers.size():
		overlaps += _fire_overlaps(shape.merged(tiers[t], true), t)
	TestFixtures.check(res, "compact tier: on every tier the fire disc and kit box stay outside the team box",
		overlaps == "", overlaps)
	layer.trail = _band(-3.0, 3.0, 255)
	layer.pond = _band(14.0, 40.0, 255, _band(-40.0, -14.0, 255))
	layer.clear_camp_cache()
	var p: Dictionary = _p(4, S.OUT, false)
	var lay: Dictionary = layer._camp_place(p)
	var found: Dictionary = MapCampLayout.find(AT, 0.0, 1.0, shape, layer._camp_clear.bind(0.0),
		layer._camp_clear_on_trail.bind(0.0))
	var bad: String = ""
	var on_trail: int = 0
	if not lay.is_empty():
		var pts: PackedVector2Array = lay["points"]
		for j: int in pts.size():
			var coach: bool = j >= int(lay["coach_from"])
			var trail_hit: bool = MapPicker.sample(layer.trail, pts[j]) != 0
			on_trail += 1 if coach and trail_hit else 0
			if MapPicker.sample(layer.pond, pts[j]) != 0 or (trail_hit and not coach):
				bad += " %d %s" % [j, pts[j]]
	TestFixtures.check(res, "compact tier: ponds 14 px out on both sides camp on the compact tier with the coach box on the trail",
		not lay.is_empty() and int(lay["tier"]) == COMPACT_TIER and bad == "" and on_trail > 0
		and int(found["tried"]) > MapCampLayout.count(shape, 0) + MapCampLayout.count(shape, 1),
		"%s on trail %d tried %d%s" % [str(lay).left(160), on_trail, int(found.get("tried", 0)), bad.left(200)])
	layer.push([p])
	var head: Vector2 = p["img"]
	TestFixtures.check(res, "compact tier: the head stays on the road and the camp shows one fire",
		head == AT and layer.camps().size() == 1 and _shown(layer, "CampFires", &"fire_brazier") == 1,
		"%s %s" % [head, layer.camps()])
	TestFixtures.check(res, "compact tier: a compact camp decodes as tier 3",
		not lay.is_empty() and _decode(lay, 4).begins_with("tier 3 "), _decode(lay, 4) if not lay.is_empty() else "")
	layer.pond = _band(4.0, 40.0, 255, _band(-40.0, -4.0, 255))
	layer.clear_camp_cache()
	var none: Dictionary = MapCampLayout.find(AT, 0.0, 1.0, shape, layer._camp_clear.bind(0.0),
		layer._camp_clear_on_trail.bind(0.0))
	TestFixtures.check(res, "compact tier: water over the shoulder too skips the camp after every candidate of all three tiers",
		layer._camp_place(_p(4, S.OUT, false)).is_empty() and (none["place"] as Dictionary).is_empty()
		and int(none["tried"]) == all, "tried %d of %d" % [int(none["tried"]), all])
	MapTestFixtures.drop(layer)
#Tier sizes in the coach frame (u along the coach, r toward the team side): the fire disc and kit box against the team
#box, one entry per overlap.
static func _fire_overlaps(sz: Dictionary, tier: int) -> String:
	var hitch: float = float(sz["hitch"])
	var arm: float = float(sz["arm"])
	var th: float = float(sz["team_half"])
	var kit: Vector2 = sz["kit_half"]
	var fire: Vector2 = Vector2(float(sz["fire_along"]), float(sz["fire_in"]))
	var fr: float = float(sz["fire_r"])
	var box: Rect2 = Rect2(hitch - th, arm - float(sz["team_back"]), 2.0 * th,
		float(sz["team_back"]) + float(sz["team_front"]))
	var out: String = ""
	if box.intersects(Rect2(fire - kit, 2.0 * kit)):
		out += " tier %d kit in team box" % tier
	if fire.distance_to(fire.clamp(box.position, box.end)) < fr:
		out += " tier %d fire in team box" % tier
	return out
#A camped foot party of three at AT heading east.
static func _party_pose(id: int) -> Dictionary:
	var sp: float = MapMoverKinds.FOOT_SPACING_PX
	return {"kind": &"foot", "id": id, "entry_id": 3, "img": AT, "heading": 0.0, "moving": false, "camp_k": 1.0,
		"state": S.OUT, "members": PackedVector3Array([Vector3(AT.x, AT.y, 0.0), Vector3(AT.x - sp, AT.y, 0.0),
		Vector3(AT.x - 2.0 * sp, AT.y, 0.0)]), "uids": PackedInt32Array([1, 2, 3]), "count": 3, "leader_uid": 1}
#Rail slide anchors of a halt at AT heading east: n each way at the slide step, nearer first, ahead first on a tie.
static func _slide_anchors(n: int) -> PackedVector3Array:
	var step: float = MapMercVehicles.RAIL_SLIDE_STEP_PX * MapCardSpec.WALKER_SCALE
	var out: PackedVector3Array = PackedVector3Array()
	for s: int in range(1, n + 1):
		for d: float in [step * s, -step * s]:
			out.append(Vector3(AT.x + d, AT.y, 0.0))
	return out
#A half-resolution mask with value v on rows AT.y + a to AT.y + b (image px).
static func _band(a: float, b: float, v: int, into: Image = null) -> Image:
	var m: Image = into
	if m == null:
		m = Image.create_empty(int(MapConst.IMG_W / 2.0), int(MapConst.IMG_H / 2.0), false, Image.FORMAT_L8)
	var y0: int = floori((AT.y + a) / 2.0)
	m.fill_rect(Rect2i(0, y0, m.get_width(), floori((AT.y + b) / 2.0) - y0 + 1), Color8(v, v, v))
	return m
#The fire and every seat of a found party place sample 0 on mask.
static func _place_off(place: Dictionary, p: Dictionary, mask: Image) -> bool:
	if place.is_empty():
		return false
	var fire: Vector2 = place["fire"]
	var n: int = (p["members"] as PackedVector3Array).size()
	var ok: bool = MapPicker.sample(mask, fire) == 0
	for i: int in n:
		ok = ok and MapPicker.sample(mask, MapWalkerSource.seat_of(fire, i, n, float(p["heading"]))) == 0
	return ok
#Party camp search: nearest candidates first out to 16 px, never on rail 1 or 2, trail only as a fallback.
static func _party_search(res: Dictionary, host: Node) -> void:
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	_flat(layer)
	var k: float = MapCardSpec.WALKER_SCALE
	var offs: PackedVector2Array = MapVehicleLayer.party_fire_offsets(1.0)
	var sorted: bool = true
	for i: int in range(1, offs.size()):
		sorted = sorted and offs[i].length() >= offs[i - 1].length() - 0.0001
	TestFixtures.check(res, "party camp: candidates run nearest first from 6 to 16 px across and 4 px along, times the scale",
		sorted and offs.size() == 36 and offs[0] == Vector2(6.0 * k, 0.0) and offs[1] == Vector2(-6.0 * k, 0.0)
		and is_equal_approx(offs[offs.size() - 1].length(), Vector2(16.0, 4.0).length() * k), str(offs).left(200))
	var p: Dictionary = _party_pose(40)
	var clear: Dictionary = layer._party_place(p)
	TestFixtures.check(res, "party camp: open ground takes the nearest spot on the first side, no trail flag",
		not clear.is_empty() and (clear["fire"] as Vector2).is_equal_approx(AT + Vector2(0.0, 6.0 * k))
		and not clear.has("trail"), str(clear))
	var reach: float = 8.0 * k + 2.0
	layer.pond = _band(-reach, reach, 255)
	layer.clear_camp_cache()
	var head_y: float = layer._ground_y(AT)
	var near_ok: bool = false
	for d: float in [6.0 * k, 8.0 * k, -6.0 * k, -8.0 * k]:
		var f: Vector2 = AT + Vector2(0.0, d)
		var ok: bool = layer._camp_clear(f, head_y)
		for i: int in 3:
			ok = ok and layer._camp_clear(MapWalkerSource.seat_of(f, i, 3, 0.0), head_y)
		near_ok = near_ok or ok
	var wide: Dictionary = layer._party_place(p)
	var across: float = absf((wide.get("fire", AT) as Vector2).y - AT.y)
	TestFixtures.check(res, "party camp: with 6 and 8 px blocked a spot further out is found",
		not near_ok and not wide.is_empty() and across > 8.0 * k and across <= 16.0 * k + 0.001
		and _place_off(wide, p, layer.pond) and not wide.has("trail"), "across %.2f %s" % [across, wide])
	layer.pond = null
	var trail: Image = _band(-60.0, 60.0, 255)
	layer.trail = trail
	layer.clear_camp_cache()
	var fall: Dictionary = layer._party_place(p)
	TestFixtures.check(res, "party camp: trail on every candidate falls back to the nearest trail spot and flags it",
		not fall.is_empty() and bool(fall.get("trail", false))
		and (fall["fire"] as Vector2).is_equal_approx(AT + Vector2(0.0, 6.0 * k)), str(fall))
	layer.trail = _band(-3.0, 3.0, 255)
	layer.clear_camp_cache()
	var narrow: Dictionary = layer._party_place(p)
	TestFixtures.check(res, "party camp: a clear spot beside a trail band takes no fallback",
		not narrow.is_empty() and not narrow.has("trail") and _place_off(narrow, p, layer.trail), str(narrow))
	layer.trail = trail
	var rail: Image = _band(-60.0, 0.0, 1)
	_band(0.0, 60.0, 2, rail)
	layer.rail = rail
	layer.clear_camp_cache()
	var on_rail: Dictionary = layer._party_place(p)
	layer.rail = _band(-60.0, 0.0, 2)
	layer.clear_camp_cache()
	var half: Dictionary = layer._party_place(p)
	TestFixtures.check(res, "party camp: rail values 1 and 2 are never taken, not even by the trail fallback",
		on_rail.is_empty() and not half.is_empty() and (half["fire"] as Vector2).y > AT.y
		and _place_off(half, p, layer.rail), "%s %s" % [on_rail, half])
	layer.trail = null
	layer.rail = _band(-3.0, 3.0, 2)
	layer.clear_camp_cache()
	var margin: float = MapVehicleLayer.RAIL_CAMP_MARGIN_PX * k
	var band: Vector2 = Vector2(floorf((AT.y - 3.0) / 2.0) * 2.0, floorf((AT.y + 3.0) / 2.0) * 2.0 + 2.0)
	var run_p: Dictionary = _party_pose(42)
	run_p["rail_camp"] = true
	var kept: Dictionary = layer._party_place(run_p)
	var gap: float = INF
	if not kept.is_empty():
		for i: int in range(-1, 3):
			var q: Vector2 = kept["fire"] if i < 0 else MapWalkerSource.seat_of(kept["fire"], i, 3, 0.0)
			gap = minf(gap, maxf(maxf(band.x - q.y, q.y - band.y), 0.0))
	TestFixtures.check(res, "party camp: a halt inside a rail run keeps fire and every seat the rail margin off a rail band",
		not kept.is_empty() and gap >= margin - 0.001, "gap %.2f margin %.2f %s" % [gap, margin, kept])
	var plain: Dictionary = layer._party_place(p)
	TestFixtures.check(res, "party camp: a halt outside a rail run beside a rail band takes no rail margin",
		not plain.is_empty() and not kept.is_empty() and _place_off(plain, p, layer.rail)
		and (plain["fire"] as Vector2).distance_to(AT) <= (kept["fire"] as Vector2).distance_to(AT) + 0.001,
		"%s / %s" % [plain, kept])
	layer.rail = null
	var reach_all: float = 16.0 * k + 2.0
	layer.pond = _band(-reach_all, reach_all, 255)
	layer.clear_camp_cache()
	var far: Dictionary = layer._party_place(run_p)
	var out: float = absf((far.get("fire", AT) as Vector2).y - AT.y)
	var base_only: Dictionary = layer._party_place(p)
	TestFixtures.check(res, "party camp: with the whole base ring blocked a halt inside a rail run finds a spot on the wider "
		+ "ring out to 24 px, a halt outside one has no camp",
		not far.is_empty() and out > 16.0 * k and out <= 24.0 * k + 0.001 and _place_off(far, run_p, layer.pond)
		and not far.has("trail") and base_only.is_empty(), "across %.2f %s / %s" % [out, far, base_only])
	layer.pond = null
	layer.trail = _band(-reach_all, reach_all, 255)
	layer.clear_camp_cache()
	var off_trail: Dictionary = layer._party_place(run_p)
	var off_out: float = absf((off_trail.get("fire", AT) as Vector2).y - AT.y)
	TestFixtures.check(res, "party camp: trail over the whole base ring takes a clear spot of the wider ring before a trail "
		+ "spot inside a rail run", not off_trail.is_empty() and not off_trail.has("trail") and off_out > 16.0 * k
		and _place_off(off_trail, run_p, layer.trail), "across %.2f %s" % [off_out, off_trail])
	layer.trail = null
	var stripes: Image = _band(-80.0, -79.0, 2)
	for i: int in range(-9, 11):
		_band(8.0 * i, 8.0 * i + 1.0, 2, stripes)
	layer.rail = stripes
	layer.clear_camp_cache()
	var gap_pt: Vector2 = AT + Vector2(0.0, 5.0)
	var packed: Dictionary = layer._party_place(run_p)
	TestFixtures.check(res, "party camp: with no spot the rail margin off rail stripes a halt inside a rail run has no camp",
		packed.is_empty() and layer._camp_clear(gap_pt, head_y) and not layer._camp_clear(gap_pt, head_y, false, margin),
		str(packed))
	var slide_p: Dictionary = run_p.duplicate()
	slide_p["rail_slide"] = _slide_anchors(30)
	layer.clear_camp_cache()
	var striped: Dictionary = layer._party_place(slide_p)
	TestFixtures.check(res, "party camp: rail stripes over the whole span leave a halt sliding along it with no camp",
		striped.is_empty(), str(striped))
	var junction: Image = Image.create_empty(int(MapConst.IMG_W / 2.0), int(MapConst.IMG_H / 2.0), false, Image.FORMAT_L8)
	for i: int in range(-10, 11):
		junction.fill_rect(Rect2i(floori((AT.x - 60.0) / 2.0), floori((AT.y + 8.0 * i) / 2.0), 60, 1), Color8(2, 2, 2))
	layer.rail = junction
	layer.clear_camp_cache()
	var slid: Dictionary = layer._party_place(slide_p)
	var fire: Vector2 = slid.get("fire", AT)
	var cards: Array[Dictionary] = MapWalkerSource.cards_of(slide_p, fire)
	var seated: bool = not slid.is_empty() and cards.size() == 3 and layer._camp_clear(fire, head_y, false, margin)
	for i: int in cards.size():
		var c: Dictionary = cards[i]
		var seat: Vector2 = MapWalkerSource.seat_of(fire, i, 3, 0.0)
		seated = seated and bool(c.get("seated", false)) and layer._camp_clear(c["img"], head_y, false, margin)
		seated = seated and (c["img"] as Vector2).is_equal_approx(seat)
	TestFixtures.check(res, "party camp: a halt at a rail junction with no spot on either ring slides along the span to a "
		+ "clear anchor, fire and every card seat the rail margin off rail",
		seated and bool(slid.get("slid", false)) and (slid.get("anchor", AT) as Vector2).x > AT.x + 60.0
		and not slid.has("trail"), str(slid))
	layer.rail = null
	layer.clear_camp_cache()
	var unslid: Dictionary = layer._party_place(slide_p)
	layer.clear_camp_cache()
	var at_halt: Dictionary = layer._party_place(run_p)
	TestFixtures.check(res, "party camp: a halt inside a rail run with a clear base ring camps at the halt without a slide",
		not unslid.is_empty() and not unslid.has("slid") and not unslid.has("anchor") and unslid == at_halt,
		"%s / %s" % [unslid, at_halt])
	layer.rail = null
	layer.trail = null
	layer.clear_camp_cache()
	layer.push([p] as Array[Dictionary])
	var fire_s: Vector3 = _scales(layer, &"fire_brazier")
	var kit_s: Vector3 = _scales(layer, &"campfire|camp")
	TestFixtures.check(res, "party camp: kit and fire card scale with the walker card on all three axes",
		fire_s.is_equal_approx(Vector3.ONE * k) and kit_s.is_equal_approx(Vector3.ONE * k),
		"fire %s kit %s scale %.3f" % [fire_s, kit_s, k])
	MapTestFixtures.drop(layer)
#Foot trips from the hall to every settlement and back on the real map: each night halt with no party camp spot or
#with only a trail spot, one line each, written to path.
static func _party_camp_sweep(res: Dictionary, host: Node, path: String) -> void:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + "settlements.json")
	var home: Vector2 = MapPartyLinks.home_img()
	var day0: int = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1440
	var layer: MapVehicleLayer = _real_layer(host)
	var job: ActiveRun = _job()
	job.team = MapVehicleCases.party(4)
	job.return_mode = "foot"
	job.depart_minute = day0 + 480
	var lines: PackedStringArray = PackedStringArray()
	var count: Vector4i = Vector4i.ZERO
	var slid: int = 0
	var longest: float = 0.0
	var most_anchors: int = 0
	var far_px: float = 0.0
	var far_what: String = "no camp"
	var rail_halts: int = 0
	var towns: MapSettlements = MapSettlements.load_default()
	var tz: MapTownZone = MapTownZone.load_default()
	var hidden: Dictionary = {}
	var near: Vector3i = Vector3i.ZERO
	var near_bad: String = ""
	var shows: PackedStringArray = PackedStringArray()
	shows.resize(CAPITAL_EDGE_HALTS.size())
	var edge_near: PackedVector3Array = PackedVector3Array()
	edge_near.resize(CAPITAL_EDGE_HALTS.size())
	edge_near.fill(Vector3(0.0, 0.0, INF))
	var rows: Array = ((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array
	for idx: int in rows.size():
		var r: Dictionary = rows[idx]
		var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
		if t.distance_to(home) <= 60.0:
			continue
		var mo: Dictionary = RouteMeasure.measure(home, t, "foot")
		if not bool(mo["ok"]) or not bool(RouteMeasure.measure(t, home, "foot")["ok"]):
			continue
		var mins: int = int(mo["minutes"])
		var links: Array[Dictionary] = [{"entry_id": 3, "run": job, "target_img": t, "mode": "foot",
			"return_mode": "foot", "placed": true, "travel_min": mins, "back_start": -1}]
		var mv: MapMercVehicles = MapMercVehicles.new()
		mv.rebuild(links)
		if StringName(mv._trips[3]["kind_out"]) != &"foot":
			continue
		links[0]["back_start"] = _sched_arrive(job.depart_minute, mins) + 600
		var lg: Vector4i = mv._legs(3)
		count.x += 1
		var place_name: String = str(r.get("name", idx))
		var seen: Dictionary = {}
		for m: int in range(job.depart_minute, lg.w + 1, 30):
			var raw: Dictionary = mv._pose(3, m)
			var halt_hid: bool = bool(raw.get("hidden", false)) and int(raw.get("state", -1)) != S.AT_TARGET
			if halt_hid and MapVehicleLayer.is_party_camp(raw) and float(raw["camp_k"]) >= 1.0:
				var hi: Vector2 = raw["img"]
				hidden[Vector3i(idx, roundi(hi.x), roundi(hi.y))] = true
				_edge_halt_mark(shows, hi, "hidden")
				_edge_nearest(edge_near, hi)
			var p: Dictionary = MapVehicleCases.pose(mv, m, 3)
			if p.is_empty() or not MapVehicleLayer.is_party_camp(p) or float(p.get("camp_k", 0.0)) < 1.0:
				continue
			var img: Vector2 = p["img"]
			var key: Vector2i = Vector2i(roundi(img.x), roundi(img.y))
			if seen.has(key):
				continue
			seen[key] = true
			count.y += 1
			_edge_nearest(edge_near, img)
			var place: Dictionary = layer._party_place(p)
			if not place.is_empty():
				var off_px: float = img.distance_to(place["fire"])
				rail_halts += int(bool(p.get("rail_camp", false)))
				if off_px > far_px:
					far_px = off_px
					far_what = "%s night %d halt %.1f,%.1f fire %.1f,%.1f rail run %s slid %s" % [place_name,
						floori(float(m - job.depart_minute) / 1440.0) + 1, img.x, img.y, (place["fire"] as Vector2).x,
						(place["fire"] as Vector2).y, bool(p.get("rail_camp", false)), place.has("slid")]
				var pts: PackedVector2Array = [place["fire"]]
				for c: Dictionary in MapWalkerSource.cards_of(p, place["fire"]):
					pts.append(c["img"])
				var in_town: bool = false
				for q: Vector2 in pts:
					in_town = in_town or towns.town_at(q) >= 0
				near.x += 1 if tz.zone(pts[0]) else 0
				near.y += 1 if tz.dist_px(pts[0]) <= MapTownZone.WIDE_BAND_PX else 0
				near.z += 1 if in_town else 0
				if in_town:
					near_bad = "%s halt %.1f,%.1f fire %s" % [place_name, img.x, img.y, place["fire"]]
				_edge_halt_mark(shows, img, "fire on a town texel" if towns.town_at(pts[0]) >= 0 else "camp clear")
			else:
				_edge_halt_mark(shows, img, "no spot")
			most_anchors = maxi(most_anchors, (p.get("rail_slide", PackedVector3Array()) as PackedVector3Array).size())
			if place.has("slid"):
				slid += 1
				longest = maxf(longest, img.distance_to(place["anchor"]))
			var what: String = "no spot" if place.is_empty() else ("trail fallback" if place.has("trail") else "")
			if what == "":
				continue
			if place.is_empty():
				count.z += 1
			else:
				count.w += 1
			lines.append("%s | %s minute %d | map px %.1f,%.1f | %s" % [place_name, "out" if m < lg.z else "back",
				m - day0, img.x - MapConst.PAD_L, img.y - MapConst.PAD_T, what])
	lines.insert(0, ("trips %d halts %d hidden %d no spot %d trail fallback %d slid %d longest slide %.1f px most anchors %d"
		+ " fires within %.0f px %d within %.0f px %d camps with a seat or fire in a town %d")
		% [count.x, count.y, hidden.size(), count.z, count.w, slid, longest, most_anchors, MapTownZone.ZONE_PX, near.x,
		MapTownZone.WIDE_BAND_PX,
		near.y, near.z])
	var written: bool = _write_lines(path, lines)
	TestFixtures.check(res, "party camp sweep: every foot trip from the hall walked and its halt list written",
		written and count.x > 0 and count.y > 0, lines[0])
	TestFixtures.check(res, "party camp sweep: halts with no camp spot stay at or under %d" % SWEEP_NO_SPOT_MAX,
		count.z <= SWEEP_NO_SPOT_MAX, lines[0])
	TestFixtures.check(res, "party camp sweep: no party fire or seat lies on a city or capital texel", near.z == 0,
		"%d camps; last %s" % [near.z, near_bad])
	TestFixtures.check(res, "party camp sweep: party fires within %.0f px of a city element stay at or under %d"
		% [MapTownZone.ZONE_PX, SWEEP_ZONE_FIRES_MAX], near.x <= SWEEP_ZONE_FIRES_MAX, lines[0])
	var reach: float = _camp_reach_px()
	TestFixtures.check(res, "party camp sweep: the farthest camp lies within the slide reach of its halt, %.1f px" % reach,
		far_px > 0.0 and far_px <= reach and far_px <= SWEEP_FAR_CAMP_PX_MAX and rail_halts == SWEEP_RAIL_HALTS,
		"farthest %.1f px: %s; %d camps of halts inside a rail run" % [far_px, far_what, rail_halts])
	var show_ok: bool = true
	var named: PackedStringArray = []
	for i: int in shows.size():
		var st: String = shows[i]
		show_ok = show_ok and (st == "hidden" or st == "camp clear" or st == "no spot")
		named.append("%s (nearest halt %.1f,%.1f at %.1f px)" % [st if st != "" else "no halt", edge_near[i].x,
			edge_near[i].y, edge_near[i].z])
	TestFixtures.check(res, "party camp sweep: the halts at the two capital edges draw no camp inside the capital",
		show_ok, " | ".join(named))
	MapTestFixtures.drop(layer)
#Night halts of the outbound plan of every foot and caravan trip from the hall, per kind: halts, hidden, run on into a
#city zone, moved by the dawn move, rested inside an approach span (the run on would not reach the zone before 06:00),
#no camp spot, halts 10 to 22 px from a city element, halts whose dawn move would end at the leg end and so is not made,
#holds at the leg end that hide, and dawn moves that end at the leg end with the minutes they arrive early (summed and
#most); with the day speed in px per minute and the plan time.
static func _night_halt_sweep(res: Dictionary, host: Node) -> void:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + "settlements.json")
	var home: Vector2 = MapPartyLinks.home_img()
	var day0: int = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1440
	var layer: MapVehicleLayer = _real_layer(host)
	var tz: MapTownZone = MapTownZone.load_default()
	var rows: Array = ((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array
	for mode: String in ["foot", "caravan"]:
		var kind: StringName = MapMoverKinds.kind_of(mode)
		var job: ActiveRun = _job()
		job.team = MapVehicleCases.party(4)
		job.return_mode = mode
		job.depart_minute = day0 + 480
		var n: Dictionary = {"trips": 0, "halts": 0, "hidden": 0, "run on": 0, "dawn move": 0, "in band": 0,
			"no spot": 0, "10 to 22 px": 0, "at leg end": 0, "skipped at leg end": 0, "leg end hidden": 0,
			"travel min": 0, "plan min": 0}
		var arrive: Vector2 = Vector2.ZERO
		var usec: int = 0
		var speed: Vector2 = Vector2.ZERO
		var bad: String = ""
		for r: Dictionary in rows:
			var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
			if t.distance_to(home) <= 60.0:
				continue
			var mo: Dictionary = RouteMeasure.measure(home, t, mode)
			if not bool(mo["ok"]) or not bool(RouteMeasure.measure(t, home, mode)["ok"]):
				continue
			var links: Array[Dictionary] = [{"entry_id": 3, "run": job, "target_img": t, "mode": mode,
				"return_mode": mode, "placed": true, "travel_min": int(mo["minutes"]), "back_start": -1}]
			var t0: int = Time.get_ticks_usec()
			var mv: MapMercVehicles = MapMercVehicles.new()
			mv.rebuild(links)
			var lg: Vector4i = mv._legs(3)
			mv._pose(3, lg.x)
			usec += Time.get_ticks_usec() - t0
			if StringName(mv._trips[3]["kind_out"]) != kind or not (mv._trips[3]["plans"] as Dictionary).has(0):
				continue
			n["trips"] += 1
			var path: Dictionary = MapMercVehicles._part(mv._trips[3], 0)["path"]
			var pts: PackedVector2Array = path["pts"]
			var w: PackedFloat32Array = path["w"]
			var total: float = w[w.size() - 1]
			var cum: PackedFloat32Array = MapMercVehicles._cum_of(path)
			var ap: PackedVector2Array = tz.approach_spans(pts, w)
			if ap != path.get("approach", PackedVector2Array()) or tz.zone_spans(pts, w) != path.get("zone", ap):
				bad += " spans %d" % n["trips"]
			var q: PackedVector4Array = mv._trips[3]["plans"][0][1]
			n["travel min"] += int(mo["minutes"])
			n["plan min"] += roundi(q[q.size() - 1].y - q[0].x) if not q.is_empty() else 0
			var hs: PackedVector2Array = MapMercVehicles._hide_spans(q, path)
			for i: int in q.size():
				var e: Vector4 = q[i]
				if e.z != e.w:
					if i > 0 and _dawn_pair(q[i - 1], e) and e.w >= total - HaltPlan.W_SNAP:
						var early: float = q[q.size() - 1].y - e.y
						n["at leg end"] += 1
						arrive += Vector2(early, 0.0)
						arrive.y = maxf(arrive.y, early)
						bad += " dawn move to the leg end %.1f" % e.y
					if not _is_night(e.x) and not _in_spans(path["no_stop"], e.z) and e.y > e.x:
						speed += Vector2(MapMercVehicles._px_at(path, cum, e.w / total)
							- MapMercVehicles._px_at(path, cum, e.z / total), e.y - e.x)
					continue
				if e.z >= total - HaltPlan.W_SNAP:
					var end_hid: bool = Array(hs).any(
						func(s: Vector2) -> bool: return s.x < e.y - 0.01 and s.y > e.x + 0.01)
					n["leg end hidden"] += 1 if end_hid else 0
					continue
				if not HaltPlan.night_in(e.x, e.y):
					continue
				n["halts"] += 1
				var to_end: float = MapTownZone.zone_exit(path["zone"], e.z, total)
				if not (i + 1 < q.size() and _dawn_pair(e, q[i + 1])) and to_end >= total - HaltPlan.W_SNAP \
						and to_end > e.z + 0.01 and e.y - e.x > MapVehicleConst.DAWN_MOVE_MIN \
						and absf(fposmod(e.y, 1440.0) - float(MapVehicleConst.NIGHT_HALT_TO)) <= 0.01:
					n["skipped at leg end"] += 1
				var hid: bool = Array(hs).any(func(s: Vector2) -> bool: return s.x <= e.x + 0.01 and s.y >= e.y - 0.01)
				n["hidden"] += 1 if hid else 0
				var prev: Vector4 = q[i - 1] if i > 0 else Vector4.ZERO
				var ran: bool = prev.z != prev.w and _is_night(prev.x) and Array(ap).any(
					func(s: Vector2) -> bool: return prev.z >= s.x - 0.01 and prev.z < s.y and absf(prev.w - s.y) <= 0.01)
				n["run on"] += 1 if ran else 0
				if ran and not hid:
					bad += " w %.1f" % e.z
				n["dawn move"] += 1 if i + 1 < q.size() and _dawn_pair(e, q[i + 1]) else 0
				n["in band"] += 1 if _in_spans(ap, e.z) else 0
				var img: Vector2 = _img_at(path, e.z / total)
				n["10 to 22 px"] += 1 if tz.wide_band(img) else 0
				if hid:
					continue
				var p: Dictionary = MapVehicleCases.pose(mv, int(ceilf(0.5 * (e.x + e.y))), 3)
				if p.is_empty() or float(p.get("camp_k", 0.0)) < 1.0:
					continue
				var place: Dictionary = layer._party_place(p) if kind == &"foot" else layer._camp_place(p)
				n["no spot"] += 1 if place.is_empty() else 0
		var line: String = "%s: %s; early at leg end %.1f min summed, %.1f most; day speed %.4f px per min; plan %d ms" % [
			kind, str(n), arrive.x, arrive.y, speed.x / maxf(speed.y, 1.0), usec / 1000]
		TestFixtures.check(res, "night halt sweep (%s): every run on rests hidden in a city zone, no dawn move ends at the "
			% kind + "leg end and no hold at the leg end hides; path spans match the zone walk",
			int(n["trips"]) > 0 and int(n["halts"]) > 0 and int(n["run on"]) > 0 and int(n["dawn move"]) > 0 and bad == ""
			and int(n["at leg end"]) == 0 and int(n["leg end hidden"]) == 0, line + bad.left(200))
		TestFixtures.check(res, "night halt sweep (%s): halts with no camp spot stay at or under %d" % [kind,
			NIGHT_SWEEP_NO_SPOT_MAX[kind]], int(n["no spot"]) <= int(NIGHT_SWEEP_NO_SPOT_MAX[kind]), line)
		TestFixtures.check(res, "night halt sweep (%s): early arrival at the leg end by a dawn move stays at or under %.0f "
			% [kind, NIGHT_SWEEP_EARLY_SUM_MIN[kind]] + "min summed and %.0f min for one trip" % NIGHT_SWEEP_EARLY_MAX_MIN[kind],
			arrive.x <= float(NIGHT_SWEEP_EARLY_SUM_MIN[kind]) and arrive.y <= float(NIGHT_SWEEP_EARLY_MAX_MIN[kind]), line)
		TestFixtures.check(res, "night halt sweep (%s): the trips sum to %d travel minutes and %d plan minutes from the first "
			% [kind, NIGHT_SWEEP_TRAVEL_SUM[kind], NIGHT_SWEEP_PLAN_SUM[kind]] + "quad start to the last quad end",
			int(n["travel min"]) == int(NIGHT_SWEEP_TRAVEL_SUM[kind]) and int(n["plan min"]) == int(NIGHT_SWEEP_PLAN_SUM[kind]), line)
	MapTestFixtures.drop(layer)
#The GAP_TRIP_TARGET foot trip passes GAP_TRIP_GAP, a point in the band between two zone runs of a city: the path w
#there lies in one joined zone run whose exit is at GAP_TRIP_DAWN_END, every night halt on that run hides and moves at
#dawn to that exit, and every night halt of the trip that lies over ZONE_PX from a city element on a zone run hides.
static func _gap_halt_trip(res: Dictionary) -> void:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + "settlements.json")
	var rows: Array = ((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array
	var t: Vector2 = Vector2.INF
	for r: Dictionary in rows:
		if str(r.get("name", "")) == GAP_TRIP_TARGET:
			t = Vector2(float(r["x"]), float(r["z"]))
	var home: Vector2 = MapPartyLinks.home_img()
	var mo: Dictionary = RouteMeasure.measure(home, t, "foot") if t != Vector2.INF else {"ok": false}
	TestFixtures.check(res, "gap halt trip: the foot route from the hall to %s measures" % GAP_TRIP_TARGET,
		bool(mo["ok"]), "home %s target %s" % [home, t])
	if not bool(mo["ok"]):
		return
	var job: ActiveRun = _job()
	job.team = MapVehicleCases.party(4)
	job.return_mode = "foot"
	job.depart_minute = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1440 + 480
	var links: Array[Dictionary] = [{"entry_id": 3, "run": job, "target_img": t, "mode": "foot", "return_mode": "foot",
		"placed": true, "travel_min": int(mo["minutes"]), "back_start": -1}]
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild(links)
	mv._pose(3, mv._legs(3).x)
	var plans: Dictionary = mv._trips[3]["plans"]
	if not plans.has(0):
		TestFixtures.check(res, "gap halt trip: the out leg has a night plan", false, "")
		return
	var path: Dictionary = MapMercVehicles._part(mv._trips[3], 0)["path"]
	var pts: PackedVector2Array = path["pts"]
	var w: PackedFloat32Array = path["w"]
	var total: float = w[w.size() - 1]
	var zone: PackedVector2Array = path["zone"]
	var tz: MapTownZone = MapTownZone.load_default()
	var w_gap: float = 0.0
	var off: float = INF
	for j: int in range(1, pts.size()):
		var c: Vector2 = Geometry2D.get_closest_point_to_segment(GAP_TRIP_GAP, pts[j - 1], pts[j])
		var seg: float = pts[j - 1].distance_to(pts[j])
		if c.distance_to(GAP_TRIP_GAP) < off:
			off = c.distance_to(GAP_TRIP_GAP)
			w_gap = lerpf(w[j - 1], w[j], pts[j - 1].distance_to(c) / seg if seg > 0.0 else 1.0)
	var gap_px: float = tz.dist_px(GAP_TRIP_GAP)
	var w_exit: float = MapTownZone.zone_exit(zone, w_gap, total)
	var at_exit: Vector2 = _img_at(path, w_exit / total)
	var q: PackedVector4Array = plans[0][1]
	var hs: PackedVector2Array = MapMercVehicles._hide_spans(q, path)
	var on_run: int = 0
	var bad: int = 0
	var gaps: int = 0
	for i: int in q.size():
		var e: Vector4 = q[i]
		if absf(e.w - e.z) > HaltPlan.W_EPS or e.z >= total - HaltPlan.W_SNAP or not HaltPlan.night_in(e.x, e.y):
			continue
		var hid: bool = Array(hs).any(func(s: Vector2) -> bool: return s.x <= e.x + 0.01 and s.y >= e.y - 0.01)
		if not MapTownZone.in_run(zone, e.z):
			continue
		if tz.dist_px(_img_at(path, e.z / total)) > MapTownZone.ZONE_PX:
			gaps += 1
			bad += 0 if hid else 1
		if absf(MapTownZone.zone_exit(zone, e.z, total) - w_exit) > 0.01:
			continue
		on_run += 1
		var moved: bool = i + 1 < q.size() and _dawn_pair(e, q[i + 1]) and absf(q[i + 1].w - w_exit) <= 0.01
		bad += 0 if hid and moved else 1
	var line: String = ("gap point %.2f px off the path at w %.2f, %.2f px from a city element; run exit w %.2f at %.2f,%.2f;"
		+ " night halts on the run %d, off the zone on a run %d, not hidden or not moved to the exit %d; trip %d min") % [
		off, w_gap, gap_px, w_exit, at_exit.x, at_exit.y, on_run, gaps, bad, int(mo["minutes"])]
	TestFixtures.check(res, "gap halt trip: the band stretch at %s joins two zone runs; its halts hide and move at dawn to "
		% GAP_TRIP_GAP + "the run exit at %s" % GAP_TRIP_DAWN_END, off <= GAP_TRIP_NEAR and gap_px > MapTownZone.ZONE_PX
		and gap_px <= MapTownZone.BAND_PX and MapTownZone.in_run(zone, w_gap) and w_exit > w_gap \
		and at_exit.distance_to(GAP_TRIP_DAWN_END) <= GAP_TRIP_NEAR and on_run > 0 and bad == 0, line)
#True when move e is the dawn move after halt h: a DAWN_MOVE_MIN move from the halt point that ends at 06:00.
static func _dawn_pair(h: Vector4, e: Vector4) -> bool:
	return h.z == h.w and e.z == h.z and e.w > e.z and absf(e.x - h.y) <= 0.01 \
		and absf(e.y - e.x - MapVehicleConst.DAWN_MOVE_MIN) <= 0.01 \
		and absf(fposmod(e.y, 1440.0) - float(MapVehicleConst.NIGHT_HALT_TO)) <= 0.01
#Image px point at fraction f of path.
static func _img_at(path: Dictionary, f: float) -> Vector2:
	var at: Vector3 = MapMercVehicles._along(path, f)
	return Vector2(at.x, at.y)
#Night plans with approach and zone spans: a dusk inside an approach span runs on into the zone at the crossing speed and
#rests there, then moves to the zone end in the last minute before 06:00; a run on that cannot reach the zone before
#06:00 rests in place.
static func _zone_plans(res: Dictionary) -> void:
	var d0: int = 1440 * 10 + 360
	var none: PackedVector2Array = PackedVector2Array()
	for kind: StringName in [&"foot", &"coach"]:
		var mult: float = MapMoverKinds.cross_mult(kind)
		var lm: float = MapMercVehicles._long_min(kind)
		var q0: PackedVector4Array = HaltPlan.night_plan(1200.0, none, d0, 4320, mult, 0.0, INF, lm)
		var dusk: Vector4 = _first_night_halt(q0)
		var wd: float = dusk.z
		var ap: PackedVector2Array = PackedVector2Array([Vector2(wd - 10.0, wd + 20.0)])
		var zn: PackedVector2Array = PackedVector2Array([Vector2(wd + 20.0, wd + 70.0)])
		var q: PackedVector4Array = HaltPlan.night_plan(1200.0, none, d0, 4320, mult, 0.0, INF, lm, none, ap, zn)
		var day: float = _slope(q0[0])
		var run: Vector4 = Vector4.ZERO
		var rest: Vector4 = Vector4.ZERO
		var dawn: Vector4 = Vector4.ZERO
		for i: int in q.size():
			if q[i].z == wd and absf(q[i].w - (wd + 20.0)) <= 0.01 and _is_night(q[i].x):
				run = q[i]
				rest = q[i + 1] if i + 1 < q.size() else rest
				dawn = q[i + 2] if i + 2 < q.size() else dawn
		var wake: float = dusk.y
		var reach: float = MapBridgeClaims.time_at(q, 1200.0 - HaltPlan.W_SNAP)
		TestFixtures.check(res, "%s dusk in an approach span runs on into the zone at %.0fx and rests there; the dawn move "
			% [kind, mult] + "takes the last minute before 06:00 to the zone end; arrival by end_t",
			run != Vector4.ZERO and absf(_slope(run) / day - mult) <= 0.01 * mult and run.y <= wake - 1.0
			and rest.is_equal_approx(Vector4(run.y, wake - MapVehicleConst.DAWN_MOVE_MIN, wd + 20.0, wd + 20.0))
			and dawn.is_equal_approx(Vector4(wake - MapVehicleConst.DAWN_MOVE_MIN, wake, wd + 20.0, wd + 70.0))
			and reach <= float(d0 + 4320) + 0.5,
			"dusk %s run %s speed %.3f of day %.3f rest %s dawn %s reach %.1f end %d" % [dusk, run, _slope(run), day, rest,
			dawn, reach, d0 + 4320])
		var q1: PackedVector4Array = HaltPlan.night_plan(1200.0, none, d0, 8640, mult, 0.0, INF, lm)
		var d1: Vector4 = _first_night_halt(q1)
		var skirt: PackedVector2Array = PackedVector2Array([Vector2(d1.z - 10.0, 1150.0)])
		var q2: PackedVector4Array = HaltPlan.night_plan(1200.0, none, d0, 8640, mult, 0.0, INF, lm, none, skirt,
			PackedVector2Array([Vector2(1150.0, 1190.0)]))
		TestFixtures.check(res, "%s long skirt whose run on cannot reach the zone before 06:00 rests in place" % kind,
			_first_night_halt(q2) == d1 and (1150.0 - d1.z) / (mult * _slope(q1[0])) > d1.y - d1.x,
			"halt %s want %s" % [_first_night_halt(q2), d1])
		var day_ap: PackedVector2Array = PackedVector2Array([Vector2(100.0, 150.0)])
		TestFixtures.check(res, "%s approach span passed by day leaves the plan as it is" % kind,
			HaltPlan.night_plan(1200.0, none, d0, 4320, mult, 0.0, INF, lm, none, day_ap, none) == q0, "")
		var to_end: PackedVector2Array = PackedVector2Array([Vector2(wd + 20.0, 1200.0)])
		var qe: PackedVector4Array = HaltPlan.night_plan(1200.0, none, d0, 4320, mult, 0.0, INF, lm, none, ap, to_end)
		var e_rest: Vector4 = Vector4.ZERO
		var e_next: Vector4 = Vector4.ZERO
		var dawns: int = 0
		for i: int in qe.size():
			if i > 0 and _dawn_pair(qe[i - 1], qe[i]):
				dawns += 1
			if i > 0 and qe[i - 1].z == wd and absf(qe[i - 1].w - (wd + 20.0)) <= 0.01 and _is_night(qe[i - 1].x):
				e_rest = qe[i]
				e_next = qe[i + 1] if i + 1 < qe.size() else e_next
		var e_reach: float = MapBridgeClaims.time_at(qe, 1200.0 - HaltPlan.W_SNAP)
		TestFixtures.check(res, "%s run on into a zone stretch that ends at the leg end rests there to 06:00 with no dawn "
			% kind + "move and travels on by day; arrival by end_t",
			dawns == 0 and e_rest.is_equal_approx(Vector4(e_rest.x, wake, wd + 20.0, wd + 20.0)) and e_rest.x < wake
			and absf(e_next.x - wake) <= 0.01 and absf(e_next.z - (wd + 20.0)) <= 0.01 and e_next.w > e_next.z
			and e_reach <= float(d0 + 4320) + 0.5,
			"rest %s next %s dawn moves %d reach %.1f end %d" % [e_rest, e_next, dawns, e_reach, d0 + 4320])
#First night halt of q (a quad holding w over a night minute), zero when none.
static func _first_night_halt(q: PackedVector4Array) -> Vector4:
	for e: Vector4 in q:
		if e.z == e.w and HaltPlan.night_in(e.x, e.y):
			return e
	return Vector4.ZERO
#First point walked out from p along dir in 0.25 px steps whose distance to a city element reaches px.
static func _zone_px_at(tz: MapTownZone, p: Vector2, dir: Vector2, px: float) -> Vector2:
	var q: Vector2 = p
	for k: int in 2400:
		q = p + dir * 0.25 * float(k)
		if tz.dist_px(q) >= px:
			return q
	return q
#Entry 3 of kind on the polyline pts (densified to TOWN_STEP) out and back, with its approach and zone spans.
static func _zone_road(pts: PackedVector2Array, kind: StringName, depart: int, out_min: int) -> MapMercVehicles:
	var m: MapMercVehicles = _foot_road(depart, out_min) if kind == &"foot" else _road(depart, out_min)
	var dense: PackedVector2Array = PackedVector2Array([pts[0]])
	for j: int in range(1, pts.size()):
		var n: int = maxi(ceili(pts[j - 1].distance_to(pts[j]) / TOWN_STEP), 1)
		for k: int in range(1, n + 1):
			dense.append(pts[j - 1].lerp(pts[j], float(k) / float(n)))
	var tz: MapTownZone = MapTownZone.load_default()
	for side: String in ["out", "back"]:
		var sp: PackedVector2Array = dense.duplicate()
		if side == "back":
			sp.reverse()
		var w: PackedFloat32Array = PackedFloat32Array([0.0])
		for j: int in range(1, sp.size()):
			w.append(w[j - 1] + sp[j - 1].distance_to(sp[j]))
		m._trips[3][side] = {"pts": sp, "w": w, "rails": [], "no_stop": PackedVector2Array(),
			"approach": tz.approach_spans(sp, w), "zone": tz.zone_spans(sp, w)}
	return m
#Halts at 9, 11 and 14 px from a city element on an out-and-back road; a dusk in an approach span runs on into the city
#zone, hides, and leaves from the zone end at 06:00.
static func _zone_nights(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "settle_hit"):
		return
	var towns: MapSettlements = MapSettlements.load_default()
	var tz: MapTownZone = MapTownZone.load_default()
	var city: Vector2 = Vector2.INF
	for i: int in towns.count():
		var r: Dictionary = towns.record(i)
		var c: Vector2 = Vector2(float(r.get("x", 0.0)), float(r.get("z", 0.0)))
		if String(r.get("kind", "")) == "city" and towns.town_at(c) == i and tz.zone(c):
			city = c
			break
	TestFixtures.check(res, "a city centre lies in the city zone", city != Vector2.INF, "")
	if city == Vector2.INF:
		return
	var day0: int = 1440 * 20
	var dep: int = day0 + 360
	var mid: int = day0 + 1320
	var bad: String = ""
	for kind: StringName in [&"foot", &"coach"]:
		for px: float in [9.0, 11.0, 14.0]:
			var h: Vector2 = _zone_px_at(tz, city, Vector2.LEFT, px)
			var far: Vector2 = h + Vector2.LEFT * 40.0
			var m: MapMercVehicles = _zone_road(PackedVector2Array([far, h, far]), kind, dep, 1920)
			var p: Dictionary = m._pose(3, mid + 60)
			var hide: bool = px <= MapTownZone.ZONE_PX
			var shown: bool = not MapVehicleCases.pose(m, mid + 60, 3).is_empty()
			var ok: bool = bool(p["hidden"]) == hide and shown != hide and (p["img"] as Vector2).distance_to(h) < 1.0
			ok = ok and absf(tz.dist_px(h) - px) <= 0.5
			bad += "" if ok else " %s %.0f px (%.1f): %s" % [kind, px, tz.dist_px(h), _brief(p)]
	TestFixtures.check(res, "foot and coach halts 9 px from a city element hide; 11 px (a band run that turns away) and "
		+ "14 px camp in place, seen", bad == "", bad)
	var h11: Vector2 = _zone_px_at(tz, city, Vector2.LEFT, 11.0)
	var c_out: Vector2 = city + Vector2.RIGHT * (_reach(towns, city, Vector2.RIGHT) + 40.0)
	var a: Vector2 = h11 + Vector2.LEFT * (h11.distance_to(city) + city.distance_to(c_out))
	for kind: StringName in [&"foot", &"coach"]:
		var m: MapMercVehicles = _zone_road(PackedVector2Array([a, h11, city, c_out]), kind, dep, 1920)
		var path: Dictionary = m._trips[3]["out"]
		var w: PackedFloat32Array = path["w"]
		var total: float = w[w.size() - 1]
		m._pose(3, dep)
		var lg: Vector4i = m._legs(3)
		var q: PackedVector4Array = m._trips[3]["plans"][0][1]
		var fresh: PackedVector4Array = HaltPlan.night_plan(total, PackedVector2Array(), lg.x, lg.y - lg.x,
			MapMoverKinds.cross_mult(kind), 0.0, INF, MapMercVehicles._long_min(kind), PackedVector2Array(), path["approach"],
			path["zone"])
		var run: Vector4 = Vector4.ZERO
		for e: Vector4 in q:
			if e.z != e.w and _is_night(e.x) and run == Vector4.ZERO:
				run = e
		var w_out: float = MapTownZone.zone_exit(path["zone"], run.w, total)
		var at6: Vector2 = m._pose(3, day0 + 1800)["img"]
		var out_at: Vector3 = MapMercVehicles._along(path, w_out / total)
		var day: float = _slope(q[0])
		var info: String = "%s run %s x%.2f w_out %.1f of %.1f; 23:00 %s; 05:59 %s; 06:00 %s want (%.1f, %.1f); 06:01 %s" % [
			kind, run, _slope(run) / day, w_out, total, _brief(m._pose(3, day0 + 1380)), _brief(m._pose(3, day0 + 1799)),
			_brief(m._pose(3, day0 + 1800)), out_at.x, out_at.y, _brief(MapVehicleCases.pose(m, day0 + 1801, 3))]
		TestFixtures.check(res, "%s dusk 11 px from a city runs on into the zone at the crossing speed, hides through the "
			% kind + "night and the dawn move, sits at the zone end at 06:00 and is seen at 06:01; arrival on schedule",
			q == fresh and run != Vector4.ZERO and absf(run.x - float(day0 + 1320)) <= 0.01 and tz.zone(_img_at(path, run.w / total))
			and absf(_slope(run) / day - MapMoverKinds.cross_mult(kind)) <= 0.01 * MapMoverKinds.cross_mult(kind)
			and bool(m._pose(3, day0 + 1380)["hidden"]) and bool(m._pose(3, day0 + 1799)["hidden"])
			and w_out > run.w and at6.distance_to(Vector2(out_at.x, out_at.y)) < 1.0
			and not MapVehicleCases.pose(m, day0 + 1801, 3).is_empty() and lg.y == _sched_arrive(dep, 1920)
			and MapBridgeClaims.time_at(q, total - HaltPlan.W_SNAP) <= float(lg.y) + 0.5, info)
#Sets the state of the capital edge halt within CAPITAL_EDGE_NEAR of img; a drawn camp state is kept over hidden and no spot.
static func _edge_halt_mark(shows: PackedStringArray, img: Vector2, state: String) -> void:
	for i: int in CAPITAL_EDGE_HALTS.size():
		if img.distance_to(CAPITAL_EDGE_HALTS[i]) > CAPITAL_EDGE_NEAR:
			continue
		if shows[i] == "" or shows[i] == "hidden" or shows[i] == "no spot" or state == "fire on a town texel":
			shows[i] = state
#Keeps in near[i] (x, y, px) the halt closest to CAPITAL_EDGE_HALTS[i] among those seen so far.
static func _edge_nearest(near: PackedVector3Array, img: Vector2) -> void:
	for i: int in CAPITAL_EDGE_HALTS.size():
		var px: float = img.distance_to(CAPITAL_EDGE_HALTS[i])
		if px < near[i].z:
			near[i] = Vector3(img.x, img.y, px)
#Farthest a party fire can lie from its halt: every slide anchor of a rail-only span laid on one side of the halt, plus the
#longest offset of the wide ring.
static func _camp_reach_px() -> float:
	var ring: float = 0.0
	for o: Vector2 in MapVehicleLayer.party_wide_offsets(1.0):
		ring = maxf(ring, o.length())
	return float(MapMercVehicles.RAIL_SLIDE_MAX) * MapMercVehicles.RAIL_SLIDE_STEP_PX * MapCardSpec.WALKER_SCALE + ring
#Writes lines to path one per line; false when the file does not open.
static func _write_lines(path: String, lines: PackedStringArray) -> bool:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("\n".join(lines) + "\n")
	f.close()
	return true
#Every ambient coach row walked over one timetable period every COACH_SWEEP_STEP minutes; each night halt pose searches
#its camp on a real layer and the halts left with no camp go to the coach sweep file beside path.
static func _coach_camp_sweep(res: Dictionary, host: Node, path: String) -> void:
	var label: String = "coach camp sweep: every ambient coach night halt over one period searched and its list written"
	var table: MapVehicleTimetable = MapVehicleTimetable.load_default()
	if table == null or table.period_min <= 0 or not MapTestFixtures.has_baked("block_level"):
		TestFixtures.check(res, label, true, "no bake")
		return
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim._table = table
	var layer: MapVehicleLayer = _real_layer(host)
	var t0: int = Time.get_ticks_msec()
	var count: Vector4i = Vector4i.ZERO
	var compact: int = 0
	var halts: Dictionary = {}
	var hidden: Dictionary = {}
	var hidden_pose: Dictionary = {}
	var lines: PackedStringArray = PackedStringArray()
	for i: int in table.count():
		if str(table.row(i).get("kind", "")) != "coach":
			continue
		for m: int in range(COACH_SWEEP_STEP, table.period_min + 1, COACH_SWEEP_STEP):
			var p: Dictionary = table.pose_at(i, m)
			if bool(p.get("moving", true)):
				continue
			p["kind"] = &"coach"
			p["entry_id"] = -1
			p["id"] = i
			sim._night_halt(i, m, p)
			if not MapVehicleLayer.is_camp(p) or float(p.get("camp_k", 1.0)) < 1.0:
				continue
			count.x += 1
			var img: Vector2 = p["img"]
			var key: Vector3 = Vector3(i, snappedf(img.x, 0.5), snappedf(img.y, 0.5))
			if bool(p.get("hidden", false)):
				if not hidden.has(key):
					hidden[key] = true
					count.y += 1
				if hidden_pose.is_empty():
					hidden_pose = p
				continue
			var lay: Dictionary = layer._camp_place(p)
			if not halts.has(key):
				halts[key] = false
				count.y += 1
				compact += 1 if int(lay.get("tier", 0)) == COMPACT_TIER else 0
			if not lay.is_empty():
				continue
			count.z += 1
			if bool(halts[key]):
				continue
			halts[key] = true
			count.w += 1
			lines.append("row %d | map px %.1f,%.1f | minute %d" % [i, img.x - MapConst.PAD_L, img.y - MapConst.PAD_T, m])
	sim.free()
	var ms: int = Time.get_ticks_msec() - t0
	lines.insert(0, "coach camp sweep: poses %d halts %d hidden %d skipped poses %d skipped halts %d" % [count.x, count.y,
		hidden.size(), count.z, count.w])
	var ok: bool = _write_lines(path.get_basename() + "_coach." + path.get_extension(), lines)
	var info: String = "%s compact %d in %d ms" % [lines[0], compact, ms]
	TestFixtures.check(res, label, ok and count.x > 0 and count.y > 0, info)
	TestFixtures.check(res, "coach camp sweep: %d night halts over %d poses get no camp" % [COACH_SWEEP_SKIPPED_HALTS,
		COACH_SWEEP_SKIPPED_POSES], count.w == COACH_SWEEP_SKIPPED_HALTS and count.z == COACH_SWEEP_SKIPPED_POSES, info)
	TestFixtures.check(res, "coach camp sweep: %d night halts lie in or beside a city and are hidden" % COACH_SWEEP_HIDDEN,
		hidden.size() == COACH_SWEEP_HIDDEN, info)
	var drawn: Vector2i = Vector2i(-1, -1)
	var hid: Vector2i = Vector2i(-1, -1)
	if not hidden_pose.is_empty():
		var plain: Dictionary = hidden_pose.duplicate()
		plain.erase("hidden")
		var one: Array[Dictionary] = [plain]
		layer.push(one)
		drawn = Vector2i(_coach_floats(layer), layer.camps_all().size())
		one = [hidden_pose]
		layer.push(one)
		hid = Vector2i(_coach_floats(layer), layer.camps_all().size())
	TestFixtures.check(res, "coach camp sweep: a hidden halt draws neither its coach nor its camp",
		drawn.x > 0 and drawn.y > 0 and hid == Vector2i.ZERO,
		"%s shown coach/camp %s hidden %s" % [str(hidden_pose.get("img", "none")), str(drawn), str(hid)])
	MapTestFixtures.drop(layer)
static func _night_camp_rig(res: Dictionary, host: Node) -> void:
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var rigs: Array[Node] = view.find_children("VehicleRig", "", true, false)
	var rig: MapVehicleRig = rigs[0] as MapVehicleRig if rigs.size() == 1 else null
	TestFixtures.check(res, "the view holds one VehicleRig", rig != null, "")
	if rig != null:
		MapTestFixtures.hush_clocks(host, true)
		var merc: CampMerc = CampMerc.new()
		merc.at = MapPartyLinks.home_img()
		rig._layer.ground = Callable()
		_flat(rig._layer)
		view.camera().start_zoom = 1.5
		view.camera().set_target(merc.at)
		view.camera().settle()
		MapUniforms.set_night(1.0)
		rig._sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), merc)
		rig._sim.refresh(CampaignClock.now(), true)
		rig._on_poses()
		var lit: int = rig._sprites.window_points().size() if rig._sprites != null else 0
		TestFixtures.check(res, "night camp: smoke fires = sprite points + 1, camp token held",
			rig._layer.camps().size() == 1
			and rig._smoke._fires.size() == lit + 1 and rig._anim._tokens.has(MapVehicleRig.CAMP_TOKEN),
			"camps %d fires %d lit %d" % [rig._layer.camps().size(), rig._smoke._fires.size(), lit])
		MapUniforms.set_night(0.0)
		rig._fires()
		var day: bool = not rig._anim._tokens.has(MapVehicleRig.CAMP_TOKEN)
		MapUniforms.set_night(1.0)
		rig._fires()
		merc.moving = true
		rig._sim.refresh(CampaignClock.now(), true)
		rig._on_poses()
		TestFixtures.check(res, "day and a moving pose release the camp token",
			day and not rig._anim._tokens.has(MapVehicleRig.CAMP_TOKEN), "")
		MapTestFixtures.hush_clocks(host, false)
	view.queue_free()
	await host.get_tree().process_frame
#[team off, coach off, link error, max heading step deg] walking pts in 0.6 px steps; segment 1 is an unscored lead in.
static func _tow_run(pts: PackedVector2Array) -> PackedFloat32Array:
	var tow: MapCoachTow = MapCoachTow.new()
	var r: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var prev: Vector2 = Vector2.ZERO
	for j: int in range(1, pts.size()):
		for k: int in range(1, ceili(pts[j - 1].distance_to(pts[j]) / 0.6) + 1):
			var h: Vector2 = pts[j - 1].move_toward(pts[j], k * 0.6)
			var lay: Dictionary = tow.step(0, h, (pts[j] - pts[j - 1]).angle(), true)
			var tm: Vector2 = lay["team"]
			var hd: Vector2 = Vector2(float(lay["team_heading"]), float(lay["coach_heading"]))
			if j > 1:
				r[0] = maxf(r[0], _off(pts, tm))
				r[1] = maxf(r[1], _off(pts, lay["coach"]))
				var gap: float = absf(tm.distance_to(lay["coach"]) - MapCoachTow.LC)
				r[2] = maxf(r[2], maxf(absf(h.distance_to(tm) - MapCoachTow.TEAM_BACK), gap))
				r[3] = maxf(r[3], rad_to_deg(maxf(absf(angle_difference(prev.x, hd.x)), absf(angle_difference(prev.y, hd.y)))))
			prev = hd
	return r
static func _off(pts: PackedVector2Array, q: Vector2) -> float:
	var best: float = INF
	for j: int in range(1, pts.size()):
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, pts[j - 1], pts[j])))
	return best
static func _tow_and_night_plan(res: Dictionary) -> void:
	var lead: PackedVector2Array = PackedVector2Array([Vector2(-40.0, 0.0), Vector2.ZERO])
	var arc: PackedVector2Array = lead.duplicate()
	var stair: PackedVector2Array = lead.duplicate()
	for k: int in range(1, 97):
		arc.append(Vector2(0.0, 30.0) + Vector2.from_angle(PI * (k / 96.0 - 0.5)) * 30.0)
		if k < 25: stair.append(Vector2(4.0 * ceili(k / 2.0), 4.0 * floori(k / 2.0)))
	var r: Array = [_tow_run(lead + PackedVector2Array([Vector2(100, 0), Vector2(100, 100)])), _tow_run(arc), _tow_run(stair)]
	TestFixtures.check(res,
		"L turn (coach 1.5, team 2.0 px off, step 10.5 deg), R 30 arc (coach 1.5 px), 4 px stair (step 10.5 deg)",
		r[0][1] <= 1.5 and r[0][0] <= 2.0 and r[0][2] <= 0.01 and r[0][3] <= 10.5 and r[1][1] <= 1.5 and r[1][2] <= 0.01
		and r[2][3] <= 10.5, str(r))
	var tow: MapCoachTow = MapCoachTow.new()
	tow.step(0, Vector2.ZERO, 0.0, true)
	var jump: Dictionary = tow.step(0, Vector2(0.0, 50.0), 0.0, true)
	var rev: Dictionary = tow.step(0, Vector2(0.0, 50.0), PI, false)
	TestFixtures.check(res, "a 50 px head jump reseeds straight; a stopped heading turn of PI reseeds on it",
		jump == tow.reseed(0, Vector2(0.0, 50.0), 0.0) and rev == tow.reseed(0, Vector2(0.0, 50.0), PI), str([jump, rev]))
	var d0: int = 1440 * 10 + 360
	var foot: float = MapMoverKinds.cross_mult(&"foot")
	var coach: float = MapMoverKinds.cross_mult(&"coach")
	var q: PackedVector4Array = HaltPlan.night_plan(1200.0, PackedVector2Array([Vector2(370, 470)]), d0, 4320, foot)
	var bad: String = ""
	for k: int in q.size():
		if q[k].w < q[k].z or (k > 0 and (q[k].x != q[k - 1].y or q[k].z != q[k - 1].w)): bad += " seam %d" % k
		if q[k].z == q[k].w and q[k].z < 1200.0 and posmod(int(q[k].y), 1440) != 360: bad += " halt %d" % k
	TestFixtures.check(res,
		"span ahead at 22:00: drives on through it to w 470, rests to 06:00; quads contiguous, w monotone, last at total",
		bad == "" and _span_ahead_ok(q, d0) and q[-1].y == d0 + 4320 and q[-1].w == 1200.0, "%s%s" % [q, bad])
	var q2: PackedVector4Array = HaltPlan.night_plan(1200.0, PackedVector2Array([Vector2(380, 1000)]), d0, 4320,
		coach)
	var q3: PackedVector4Array = HaltPlan.night_plan(1200.0, PackedVector2Array([Vector2(250, 1200)]), d0, 4320,
		coach)
	var q4: PackedVector4Array = HaltPlan.night_plan(1200.0, PackedVector2Array(), d0 + 1020, 4320, coach)
	TestFixtures.check(res,
		"long spans: rest short of the span at 22:00, drive on through it past the next 22:00, rest after; a 23:00 start halts",
		q2.size() > 5 and MapVehicleCases._near4(q2[1], Vector4(d0 + 960, d0 + 1440, 227.78, 227.78), 0.02)
		and MapVehicleCases._near4(q2[4], Vector4(d0 + 2400, d0 + 2517.07, 833.33, 1000.0), 0.02)
		and MapVehicleCases._near4(q2[5], Vector4(d0 + 2517.07, d0 + 2880, 1000.0, 1000.0), 0.02)
		and q3.size() == 6 and MapVehicleCases._near4(q3[1], Vector4(d0 + 960, d0 + 1440, 136.11, 136.11), 0.02)
		and MapVehicleCases._near4(q3[4], Vector4(d0 + 2400, d0 + 3360, 383.33, 1200.0), 0.02)
		and MapVehicleCases._near4(q3[5], Vector4(d0 + 3360, d0 + 4320, 1200.0, 1200.0), 0.02) and not q4.is_empty()
		and q4[0] == Vector4(d0 + 1020, d0 + 1440, 0.0, 0.0), "%s %s %s" % [q2, q3, q4])
	var h: PackedVector4Array = PackedVector4Array([Vector4(0, 100, 0, 50), Vector4(100, 460, 50, 50), Vector4(460, 600, 50, 100)])
	var ks: Vector4 = Vector4(MapMercVehicles._plan_at(h, 100.0, 100).z, MapMercVehicles._plan_at(h, 100.0, 105).z,
		MapMercVehicles._plan_at(h, 100.0, 115).z, MapMercVehicles._plan_at(h, 100.0, 455).z)
	TestFixtures.check(res, "camp_k 0, 1/3, 1, 1/3 at halt + 0, 5, 15 and wake - 5 min",
		ks.is_equal_approx(Vector4(0, 1.0 / 3, 1, 1.0 / 3))
		and MapMercVehicles._plan_at(h, 100.0, 50) == Vector3(0.25, 1.0, 0.0), str(ks))
#"" when each of qs (image px) is outside every BRIDGE or CROSSING disc and not beside a bridge segment of leg.
static func _clear(qs: PackedVector2Array, leg: Dictionary, zs: MapVehicleZones) -> String:
	var pts: PackedVector2Array = leg["pts"]
	var fl: PackedByteArray = leg["flags"]
	var bad: String = ""
	for n: int in qs.size():
		var q: Vector2 = qs[n]
		for i: int in (zs.count() if zs != null else 0):
			var dz: float = q.distance_to(MapSpace.map_to_img(zs.center(i)))
			if (zs.mask_of(i) & 6) != 0 and dz < zs.radius_of(i):
				bad += " zone %d part %d %.2f/%.2f" % [i, n, dz, zs.radius_of(i)]
		for j: int in range(1, mini(pts.size(), fl.size() + 1)):
			var cp: Vector2 = Geometry2D.get_closest_point_to_segment(q, pts[j - 1], pts[j])
			if fl[j - 1] != 0 and cp != pts[j - 1] and cp != pts[j] and q.distance_to(cp) <= 7.5: bad += " bridge %d" % j
	return bad
#Nights on which entry 3 of mv shows a lit camp at 00:00, out or back.
static func _shown_camps(mv: MapMercVehicles) -> int:
	var n: int = 0
	var w: int = mv._legs(3).w
	for m: int in range(mv._legs(3).x - posmod(mv._legs(3).x, 1440) + 1440, w, 1440):
		var p: Dictionary = MapVehicleCases.pose(mv, m, 3)
		n += int(not p.is_empty() and MapVehicleLayer.is_camp(p) and float(p.get("camp_k", 0.0)) >= 1.0)
	return n
static func _camps_clear_of_bridges(res: Dictionary, host: Node) -> void:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + "settlements.json")
	var job: ActiveRun = _job()
	job.return_mode = "caravan"
	var mv: MapMercVehicles = null
	var trip: Dictionary = {}
	for r: Dictionary in (((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array).slice(0, 120):
		mv = MapVehicleCases.vehicles(job, Vector2(float(r["x"]), float(r["z"])), "caravan")
		trip = mv._trips.get(3, {})
		if (str(trip.get("kind_out", "")) + str(trip.get("kind_back", "")) == "coachcoach" and Vector2(float(r["x"]),
				float(r["z"])).distance_to(MapPartyLinks.home_img()) > 150.0 and not Array(trip["out"]["no_stop"]).is_empty()):
			(mv._links[3] as Dictionary)["back_start"] = Reachability.arrival_minute(job.depart_minute, int(trip["out_min"])) + 60
			if _shown_camps(mv) >= BRIDGE_CAMPS:
				break
		trip = {}
	TestFixtures.check(res, "a caravan trip with an OUT no-stop span and %d shown camps" % BRIDGE_CAMPS, not trip.is_empty(), "")
	if trip.is_empty(): return
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	var bad: String = ""
	var heads: Dictionary = {}
	var backs: int = 0
	for m: int in range(job.depart_minute, mv._legs(3).w, MapVehicleConst.STEP_CHECK_MIN):
		var p: Dictionary = MapVehicleCases.pose(mv, m, 3)
		if p.is_empty() or (posmod(m, 1440) < MapVehicleConst.NIGHT_HALT_FROM and posmod(m, 1440) >= MapVehicleConst.NIGHT_HALT_TO):
			continue
		layer.push([p])
		var leg: Dictionary = trip["out" if int(p["state"]) == S.OUT else "back"]
		var camp: bool = MapVehicleLayer.is_camp(p) and float(p.get("camp_k", 0.0)) >= 1.0
		backs += int(int(p["state"]) == S.BACK and (camp or bool(p["moving"])))
		var lay: Dictionary = layer.camp_layout(p)
		if camp and not lay.is_empty() and not heads.has(lay["fire"]):
			heads[lay["fire"]] = true
			var hit: String = _clear(PackedVector2Array([lay["fire"], lay["team"], lay["coach"]]), leg, MapMercVehicles.zones())
			bad += "" if hit == "" else " m%d %s%s" % [m, S.keys()[int(p["state"])], hit]
		elif bool(p["moving"]) and int(p["state"]) in [S.OUT, S.BACK]:
			var wt: float = (leg["w"] as PackedFloat32Array)[-1]
			var pw: float = MapMercVehicles._plan_at(trip["plans"][0 if int(p["state"]) == S.OUT else 1][1], wt, m).x * wt
			var ins: bool = (Array(leg["no_stop"]) + Array(leg.get("approach", PackedVector2Array()))).any(
				func(v: Vector2) -> bool: return pw >= v.x - 0.01 and pw <= v.y + 0.01)
			bad += "" if ins else " move %d w %.1f" % [m, pw]
	TestFixtures.check(res, "night camps clear of bridges and crossings; night moves inside no-stop or approach spans",
		heads.size() >= BRIDGE_CAMPS and backs > 0 and bad == "",
		"camps %d back samples %d spans %s%s" % [heads.size(), backs, (trip["out"] as Dictionary)["no_stop"], bad.left(300)])
	var tp: Dictionary = mv._pose(3, Reachability.arrival_minute(job.depart_minute, int(trip["out_min"])))
	var at: Vector3 = MapMercVehicles._along(trip["out"], 1.0, true)
	var in_town: bool = MapSettlements.load_default().town_at(Vector2(at.x, at.y)) >= 0
	TestFixtures.check(res, "first AT_TARGET minute: out end on the chord heading, halted, camp_k 0, hidden in a town",
		int(tp.get("state", -1)) == S.AT_TARGET and bool(tp["hidden"]) == in_town
		and tp["img"] == Vector2(at.x, at.y) and float(tp["heading"]) == at.z and not bool(tp["moving"])
		and float(tp["camp_k"]) == 0.0, str(tp))
	MapTestFixtures.drop(layer)
#The first minute of the final stretch of entry 3 on which it poses AT_TARGET, found by stepping back from out_end;
#out_end when the minute before is not AT_TARGET.
static func _first_at_target(mv: MapMercVehicles, out_end: int) -> int:
	var m: int = out_end
	while m > out_end - 1440 and int(mv._pose(3, m - 1).get("state", -1)) == S.AT_TARGET:
		m -= 1
	return m
#True when the pose of entry 3 at minute m is AT_TARGET of kind, halted at the end of the out path with camp_k 0, hidden
#exactly when that end lies in a town and kind is not the airship, and the pose a minute earlier is on the way out.
static func _halted_at_out_end(mv: MapMercVehicles, m: int, kind: StringName) -> bool:
	var tp: Dictionary = mv._pose(3, m)
	var path: Dictionary = MapMercVehicles._part(mv._trips[3], MapMercVehicles._last_seg(mv._trips[3], 0))["path"]
	var at: Vector3 = MapMercVehicles._along(path, 1.0)
	var in_town: bool = MapSettlements.load_default().town_at(Vector2(at.x, at.y)) >= 0
	var want_hidden: bool = in_town and kind != &"airship"
	return int(tp.get("state", -1)) == S.AT_TARGET and StringName(tp["kind"]) == kind and bool(tp["hidden"]) == want_hidden \
		and tp["img"] == Vector2(at.x, at.y) and float(tp["heading"]) == at.z and not bool(tp["moving"]) \
		and float(tp["camp_k"]) == 0.0 and int(mv._pose(3, m - 1).get("state", -1)) == S.OUT
#A foot trip of more than two days and an airship trip over the baked map: at the first AT_TARGET minute the party
#stands at the end of its out path and the airship sits at the dock, neither moving.
static func _first_at_target_modes(res: Dictionary) -> void:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + "settlements.json")
	var home: Vector2 = MapPartyLinks.home_img()
	var job: ActiveRun = _job()
	job.team = MapVehicleCases.party(4)
	job.return_mode = "foot"
	var mv: MapMercVehicles = null
	var place_name: String = ""
	for r: Dictionary in (((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array).slice(0, 120):
		var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
		var mo: Dictionary = RouteMeasure.measure(home, t, "foot") if t.distance_to(home) > 150.0 else {"ok": false}
		if not bool(mo["ok"]) or int(mo["minutes"]) < 2 * 1440:
			continue
		var links: Array[Dictionary] = [{"entry_id": 3, "run": job, "target_img": t, "mode": "foot", "return_mode": "foot",
			"placed": true, "travel_min": int(mo["minutes"]), "back_start": -1}]
		mv = MapMercVehicles.new()
		mv.rebuild(links)
		var foot: Dictionary = mv._trips[3]
		if StringName(foot.get("kind_out", &"")) == &"foot":
			place_name = str(r.get("name", ""))
			break
		mv = null
	TestFixtures.check(res, "a foot trip of more than two days from the hall", mv != null, "")
	if mv != null:
		var out_end: int = mv._legs(3).y
		var first: int = _first_at_target(mv, out_end)
		var tp: Dictionary = mv._pose(3, first)
		TestFixtures.check(res, "first AT_TARGET minute of a foot trip: halted at the out end, camp_k 0, hidden in a town",
			first == out_end and _halted_at_out_end(mv, first, &"foot"),
			"%s minute %d of %d: %s" % [place_name, first, out_end, str(tp)])
	var air_job: ActiveRun = _job()
	air_job.travel_mode = "airship"
	air_job.return_mode = "airship"
	var air: MapMercVehicles = MapVehicleCases.vehicles(air_job, home + Vector2(600.0, 0.0), "airship")
	var trip: Dictionary = air._trips.get(3, {})
	TestFixtures.check(res, "an airship trip over the baked map with a flight profile",
		StringName(trip.get("kind_out", &"")) == &"airship" and (trip["out"] as Dictionary).has("alt_profile"),
		str(trip.get("kind_out", "no trip")))
	if StringName(trip.get("kind_out", &"")) != &"airship":
		return
	var air_end: int = air._legs(3).y
	var air_first: int = _first_at_target(air, air_end)
	var ap: Dictionary = air._pose(3, air_first)
	var profile: Variant = (trip["out"] as Dictionary).get("alt_profile", null)
	TestFixtures.check(res, "first AT_TARGET minute of an airship trip: halted at the dock, not moving, not hidden, dock height",
		air_first == air_end and _halted_at_out_end(air, air_first, &"airship") and profile is PackedFloat32Array
		and float(ap.get("alt_y", -1.0)) == FlightProfile.value_at(profile, 1.0, 1.0), "minute %d of %d: %s" % [air_first,
		air_end, str(ap)])
#Synthetic site at AT: land everywhere, no rail, river or deck, and the camp cache empty.
static func _flat(layer: MapVehicleLayer) -> void:
	layer.level = func(_q: Vector2) -> int: return 10
	layer.rail = null
	layer.trail = null
	layer.pond = null
	layer._river = null
	layer.decks = null
	layer.clear_camp_cache()
#A flat layer with a trail band along the road at AT and a pond on its + side.
static func _band_layer(host: Node) -> MapVehicleLayer:
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	_flat(layer)
	var trail: Image = Image.create_empty(int(MapConst.IMG_W / 2.0), int(MapConst.IMG_H / 2.0), false, Image.FORMAT_L8)
	var y0: int = int((AT.y - 3.0) / 2.0)
	trail.fill_rect(Rect2i(0, y0, trail.get_width(), int((AT.y + 3.0) / 2.0) - y0 + 1), Color8(255, 255, 255))
	var pond: Image = Image.create_empty(int(MapConst.IMG_W / 2.0), int(MapConst.IMG_H / 2.0), false, Image.FORMAT_L8)
	pond.fill_rect(Rect2i(int((AT.x - 30.0) / 2.0), int((AT.y + 4.0) / 2.0), 20, 9), Color8(255, 255, 255))
	layer.trail = trail
	layer.pond = pond
	return layer
static func _masks_clear(lay: Dictionary, masks: Array[Image]) -> bool:
	for q: Vector2 in lay["points"] as PackedVector2Array:
		for m: Image in masks:
			if m != null and MapPicker.sample(m, q) != 0:
				return false
	return true
static func _camp_overlap(res: Dictionary, host: Node) -> void:
	var layer: MapVehicleLayer = _band_layer(host)
	var bad: String = ""
	for id: int in range(20, 28):
		var p: Dictionary = _p(id, S.OUT, false).merged({"camp_k": 1.0}, true)
		layer.push([p])
		var lay: Dictionary = layer.camp_layout(p)
		if lay.is_empty() or not _masks_clear(lay, [layer.trail, layer.pond]) or (lay["coach"] as Vector2).y >= AT.y:
			bad += " id %d %s" % [id, "skipped" if lay.is_empty() else str(lay["coach"])]
	TestFixtures.check(res, "a camp L clears a road band and a pond beside it", bad == "", bad)
	MapTestFixtures.drop(layer)
static func _camp_stable(res: Dictionary, host: Node) -> void:
	var layer: MapVehicleLayer = _band_layer(host)
	var p: Dictionary = _p(21, S.OUT, false).merged({"camp_k": 1.0}, true)
	layer.push([p])
	var a: Dictionary = layer.camp_layout(p)
	layer.push([p])
	var b: Dictionary = layer.camp_layout(p)
	layer.clear_camp_cache()
	layer.push([p])
	var c: Dictionary = layer.camp_layout(p)
	TestFixtures.check(res, "the same camp gets the same L across pushes and after a cache clear",
		not a.is_empty() and a == b and a == c, "k %s" % str(a.get("k", -1)))
	MapTestFixtures.drop(layer)
static func _camp_prune(res: Dictionary, host: Node) -> void:
	var layer: MapVehicleLayer = _band_layer(host)
	layer.camp_cache_max = 2
	var pose: Callable = func(id: int, dy: float) -> Dictionary:
		return _p(id, S.OUT, false).merged({"img": AT + Vector2(0.0, dy), "camp_k": 1.0}, true)
	var set_a: Array[Dictionary] = [pose.call(30, 100.0), pose.call(31, 200.0), pose.call(32, 300.0)]
	var set_b: Array[Dictionary] = [pose.call(33, 400.0), pose.call(34, 500.0), pose.call(35, 600.0)]
	var cached: Callable = func(poses: Array[Dictionary]) -> int:
		return poses.filter(func(q: Dictionary) -> bool: return layer.camp_cached(q)).size()
	layer.push(set_a)
	var kept: Array = set_a.map(func(q: Dictionary) -> Dictionary: return layer.camp_layout(q))
	var same: Callable = func() -> bool:
		return set_a.map(func(q: Dictionary) -> Dictionary: return layer.camp_layout(q)) == kept
	layer.push(set_b)
	var bn: Vector2i = Vector2i(cached.call(set_a), cached.call(set_b))
	layer.push(set_a)
	var an: Vector2i = Vector2i(cached.call(set_a), cached.call(set_b))
	var a_same: bool = same.call()
	var both: Array[Dictionary] = set_a + set_b
	layer.push(both)
	var all: int = cached.call(both)
	TestFixtures.check(res, "a full camp cache drops only keys of camps absent from the push",
		bn == Vector2i(0, 3) and an == Vector2i(3, 0) and a_same and all == 6 and same.call()
		and not (kept[0] as Dictionary).is_empty(), "after B %s after A %s both %d" % [bn, an, all])
	MapTestFixtures.drop(layer)
#A real map layer: baked masks from setup, block level ground and bridge decks.
static func _real_layer(host: Node) -> MapVehicleLayer:
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	var pk: MapPicker = MapPicker.new()
	pk.levels = MapData.block_level()
	layer.ground = pk.surface_y
	layer.decks = MapVehicleGround.load_default()
	layer.clear_camp_cache()
	return layer
#The camp clear terms sampled from the layer masks, level bytes, ground and decks; on_trail skips the trail mask.
static func _camp_point_ok(layer: MapVehicleLayer, q: Vector2, head_y: float, on_trail: bool = false) -> bool:
	for m: Image in [null if on_trail else layer.trail, layer.pond, layer._river, layer.rail]:
		if m != null and MapPicker.sample(m, q) != 0:
			return false
	if (MapData.level_at_img(q) & 63) < MapConst.LEVEL_SHORE:
		return false
	var y: float = layer._ground_y(q)
	if y <= MapSpace.height_to_y(MapConst.WATER_H) + 0.05 or absf(y - head_y) > MapVehicleLayer.CAMP_DY_MAX:
		return false
	return layer.decks == null or layer.decks.deck_y(q) == -INF
#Tier (1-based), side, end, offset, turn and slide of a placement, decoded from its k.
static func _decode(lay: Dictionary, id: int) -> String:
	var t: Dictionary = (MapCoachTow.camp_shape()["tiers"] as Array)[int(lay["tier"])]
	var sizes: Array[int] = [(t["slides"] as PackedFloat32Array).size(), (t["turns_deg"] as PackedFloat32Array).size(),
		(t["offsets"] as PackedFloat32Array).size(), 2]
	var k: int = int(lay["k"])
	var idx: Array[int] = []
	for n: int in sizes:
		idx.append(k % n)
		k = floori(float(k) / n)
	var side: float = (1.0 if (id & 1) == 0 else -1.0) * (1.0 if k == 0 else -1.0)
	return "tier %d side %+d end %+d offset %.0f turn %.0f slide %.0f" % [int(lay["tier"]) + 1, int(side),
		1 if idx[3] == 0 else -1, t["offsets"][idx[2]], t["turns_deg"][idx[1]], t["slides"][idx[0]]]
static func _camp_real_map(res: Dictionary, host: Node) -> void:
	var label: String = "every night camp at 23:00 on day 122 clears roads, rails, rivers, ponds, bridges and water"
	if not MapTestFixtures.has_baked("block_level"):
		TestFixtures.check(res, label, true, "no bake")
		return
	var m: int = 177060
	var table: MapVehicleTimetable = MapVehicleTimetable.load_default()
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim._table = table
	var poses: Array[Dictionary] = []
	var hidden: int = 0
	for i: int in (table.count() if table != null else 0):
		if str(table.row(i).get("kind", "")) != "coach":
			continue
		var p: Dictionary = table.pose_at(i, m)
		p["kind"] = &"coach"
		p["entry_id"] = -1
		p["id"] = i
		if not bool(p.get("moving", true)):
			sim._night_halt(i, m, p)
		if bool(p.get("hidden", false)):
			hidden += 1
		elif MapVehicleLayer.is_camp(p) and float(p.get("camp_k", 1.0)) >= 1.0:
			poses.append(p)
	sim.free()
	var layer: MapVehicleLayer = _real_layer(host)
	var t0: int = Time.get_ticks_usec()
	layer.push(poses)
	var cold: float = (Time.get_ticks_usec() - t0) / 1000.0
	var keys: int = layer._camp_cache.size()
	var zs: MapVehicleZones = MapMercVehicles.zones()
	var discs: PackedVector3Array = zs.stop_discs(0.0, MapSpace.map_to_img(Vector2.ZERO)) if zs != null else PackedVector3Array()
	var placed: int = 0
	var bad: String = ""
	var rim: float = INF
	var rows: String = ""
	var kept: Array[Dictionary] = []
	for p: Dictionary in poses:
		var lay: Dictionary = layer.camp_layout(p)
		kept.append(lay)
		if lay.is_empty():
			continue
		placed += 1
		var hy: float = layer._ground_y(p["img"])
		var pts: PackedVector2Array = lay["points"]
		var trail_from: int = int(lay["coach_from"]) if int(lay["tier"]) == COMPACT_TIER else pts.size()
		for j: int in pts.size():
			if not _camp_point_ok(layer, pts[j], hy, j >= trail_from):
				bad += " row %d at %s" % [int(p["id"]), str(pts[j])]
				break
		for dsc: Vector3 in discs:
			rim = minf(rim, (lay["fire"] as Vector2).distance_to(Vector2(dsc.x, dsc.y)) - dsc.z)
		if int(p["id"]) in [1, 10]:
			rows += "; row %d %s fire map %s" % [int(p["id"]), _decode(lay, int(p["id"])),
				str(MapSpace.img_to_map(lay["fire"]))]
	layer.push(poses)
	var again: bool = layer._camp_cache.size() == keys
	for i: int in poses.size():
		again = again and layer.camp_layout(poses[i]) == kept[i]
	var skipped: int = poses.size() - placed
	TestFixtures.check(res, label, poses.size() >= 15 and skipped == 0 and bad == "" and again,
		"camps %d hidden %d placed %d skipped %d cold %.1f ms cache keys %d fire rim %.3f px repeat %s%s%s" % [poses.size(),
		hidden, placed, skipped, cold, keys, rim, again, rows, bad.left(300)])
	MapTestFixtures.drop(layer)
static func _camp_site_bend(res: Dictionary, host: Node) -> void:
	var label: String = "the coach halted at 1639, 829 heading 2.95 camps in an L off the road"
	if not MapTestFixtures.has_baked("trail_mask"):
		TestFixtures.check(res, label, true, "no bake")
		return
	var layer: MapVehicleLayer = _real_layer(host)
	var p: Dictionary = _p(10, MapVehicleConst.Ambient.STOPPED, false, -1).merged({"img": MapSpace.map_to_img(
		Vector2(1639.0, 829.0)), "heading": 2.95, "camp_k": 1.0, "night_halt": true}, true)
	layer.push([p])
	var lay: Dictionary = layer.camp_layout(p)
	var img: Vector2 = p["img"]
	var ok: bool = not lay.is_empty() and _masks_clear(lay, [layer.trail, layer.pond]) and layer.trail != null \
		and layer.pond != null and img.distance_to(lay["fire"]) < img.distance_to(lay["coach"])
	TestFixtures.check(res, label, ok, "skipped" if lay.is_empty() else "%s fire map %s coach map %s" % [_decode(lay, 10),
		str(MapSpace.img_to_map(lay["fire"])), str(MapSpace.img_to_map(lay["coach"]))])
	MapTestFixtures.drop(layer)
#True when q holds the pinned quads of a 1200 w leg from d0 (06:00) with the span (380, 470) ahead at 22:00.
static func _span_ahead_ok(q: PackedVector4Array, d0: int) -> bool:
	return (q.size() > 3 and MapVehicleCases._near4(q[0], Vector4(d0, d0 + 947.2, 0, 370), 0.02)
		and absf(q[1].y - (d0 + 960)) <= 0.02 and absf(q[1].z - 370.0) <= 0.02 and absf(q[1].w - 390.0) <= 0.02
		and MapVehicleCases._near4(q[2], Vector4(d0 + 960, d0 + 1011.2, 390, 470), 0.02)
		and MapVehicleCases._near4(q[3], Vector4(d0 + 1011.2, d0 + 1440, 470, 470), 0.02))
static func _slope(e: Vector4) -> float:
	return (e.w - e.z) / (e.y - e.x)
static func _is_night(minute: float) -> bool:
	var c: float = fposmod(minute, 1440.0)
	return c >= MapVehicleConst.NIGHT_HALT_FROM - MapVehicleConst.NIGHT_TOL_MIN \
		or c < MapVehicleConst.NIGHT_HALT_TO - MapVehicleConst.NIGHT_TOL_MIN
static func _in_spans(spans: PackedVector2Array, w: float) -> bool:
	return Array(spans).any(func(s: Vector2) -> bool: return s.y > s.x and w >= s.x and w < s.y - 0.001)
#Faults of one night plan against the plan properties; "" when it holds them all.
static func _plan_faults(q: PackedVector4Array, total: float, spans: PackedVector2Array, start: int, span: int,
		mult: float) -> String:
	var bad: String = ""
	var end_t: float = float(start + span)
	var tol: float = MapVehicleConst.NIGHT_TOL_MIN
	var reached: float = -1.0
	for k: int in q.size():
		var e: Vector4 = q[k]
		if k > 0 and (e.x != q[k - 1].y or e.z != q[k - 1].w):
			bad += " seam %d" % k
		if e.y > end_t + 0.02:
			bad += " late %d" % k
		if reached < 0.0 and e.w >= total - 0.01:
			reached = e.y
		if e.z != e.w:
			if k > 0 and q[k - 1].z != q[k - 1].w and not _is_night(e.x) and not _is_night(q[k - 1].x) \
					and e.w < total - 0.01 and e.y < end_t - 0.02 \
					and _in_spans(spans, (e.z + e.w) * 0.5) != _in_spans(spans, (q[k - 1].z + q[k - 1].w) * 0.5):
				var fast: bool = _in_spans(spans, (e.z + e.w) * 0.5)
				var r: float = _slope(e) / _slope(q[k - 1]) if fast else _slope(q[k - 1]) / _slope(e)
				var step: float = absf(e.y) * 1.2e-7 * 4.0 * (1.0 / (e.y - e.x) + 1.0 / (q[k - 1].y - q[k - 1].x))
				bad += " ratio %d %.6f" % [k, r] if absf(r / mult - 1.0) > 1e-4 + step else ""
			continue
		var closing: bool = k == q.size() - 1 and e.z >= total - 0.01
		if closing:
			continue
		bad += " halt in span %d" % k if _in_spans(spans, e.z) else ""
		var at_end: bool = absf(e.y - end_t) <= 0.02
		if not at_end and absf(fposmod(e.y, 1440.0) - MapVehicleConst.NIGHT_HALT_TO) > 0.02:
			bad += " wake %d" % k
		if not at_end and e.y - e.x < tol:
			bad += " short %d" % k
		var dusk: bool = absf(fposmod(e.x, 1440.0) - MapVehicleConst.NIGHT_HALT_FROM) <= tol + 0.02
		var after_drive: bool = k > 0 and q[k - 1].z != q[k - 1].w and _is_night(q[k - 1].x)
		if k > 0 and not dusk and not after_drive:
			bad += " rest start %d" % k
	if q.is_empty() or absf(q[q.size() - 1].w - total) > 0.01 or reached < 0.0 or reached > end_t + 0.02:
		bad += " total"
	return bad
static func _merc_span_pace(res: Dictionary) -> void:
	var d0: int = 1440 * 10 + 360
	var r: Vector2 = Vector2(-1.0, -1.0)
	for i: int in 2:
		var q: PackedVector4Array = HaltPlan.night_plan(1200.0, PackedVector2Array([Vector2(200, 300)]), d0, 4320,
			MapMoverKinds.cross_mult([&"foot", &"coach"][i]))
		for k: int in range(1, q.size()):
			if r[i] < 0.0 and q[k].z >= 199.99 and q[k].w <= 300.01 and q[k].w > q[k].z and q[k - 1].w > q[k - 1].z:
				r[i] = _slope(q[k]) / _slope(q[k - 1])
	TestFixtures.check(res, "merc span quads run at 4.0 times the neighbouring speed on foot and 6.0 times by coach",
		absf(r.x - 4.0) <= 1e-3 and absf(r.y - 6.0) <= 1e-3, "ratios %.6f %.6f" % [r.x, r.y])
static func _merc_day_exit(res: Dictionary) -> void:
	var d0: int = 1440 * 10 + 360
	var q: PackedVector4Array = HaltPlan.night_plan(1200.0, PackedVector2Array([Vector2(380, 1100)]), d0, 4320,
		MapMoverKinds.cross_mult(&"foot"))
	var e: int = -1
	for k: int in q.size():
		e = k if e < 0 and q[k].z != q[k].w and absf(q[k].w - 1100.0) <= 0.01 else e
	var c: float = fposmod(q[e].y, 1440.0) if e >= 0 else -1.0
	TestFixtures.check(res, "a merc drive-on past 06:00 keeps driving",
		e >= 0 and e + 1 < q.size() and c >= MapVehicleConst.NIGHT_HALT_TO and c < MapVehicleConst.NIGHT_HALT_FROM
		and q[e + 1].w > q[e + 1].z, "exit clock %.2f %s" % [c, q])
static func _night_plan_sweep(res: Dictionary) -> void:
	var bad: String = ""
	var plans: int = 0
	for mult: float in [MapMoverKinds.cross_mult(&"foot"), MapMoverKinds.cross_mult(&"coach")]:
		for base: int in [1440 * 10, 177480 - 360]:
			for s0: float in [0.0, 100.0, 380.0, 600.0, 1000.0]:
				for ln: float in [5.0, 90.0, 400.0, 1200.0]:
					for clock: int in [360, 720, 1290, 1380, 180]:
						for span: int in [600, 1440, 4320]:
							var sp: PackedVector2Array = PackedVector2Array([Vector2(s0, s0 + ln)])
							var q: PackedVector4Array = HaltPlan.night_plan(1200.0, sp, base + clock, span, mult)
							var f: String = _plan_faults(q, 1200.0, sp, base + clock, span, mult)
							plans += 1
							bad += "" if f == "" else " [x%s %d %s+%s %d %d:%s]" % [mult, base, s0, ln, clock, span, f]
	var d1: int = 177480
	var late: PackedVector4Array = HaltPlan.night_plan(1200.0, PackedVector2Array([Vector2(370, 470)]), d1, 4320,
		MapMoverKinds.cross_mult(&"foot"))
	TestFixtures.check(res, "night plans are contiguous, never halt inside a span, rest from dusk or a span end",
		plans == 1200 and bad == "" and _span_ahead_ok(late, d1), "plans %d late %s%s" % [plans, late.slice(0, 4), bad.left(300)])
static func _plain_plan(res: Dictionary) -> void:
	var bad: String = ""
	for st: int in [1440 * 10 + 360, 1440 * 10 + 500, 1440 * 10 + 1380, 1440 * 10 + 1200]:
		for span: int in [600, 3000]:
			var q: PackedVector4Array = HaltPlan.night_plan(1200.0, PackedVector2Array(), st, span,
				MapMoverKinds.cross_mult(&"foot"))
			var awake: float = HaltPlan.moved_f(st + span) - HaltPlan.moved_f(st)
			for e: Vector4 in q:
				var want: float = 1200.0 * (HaltPlan.moved_f(e.y) - HaltPlan.moved_f(st)) / awake
				bad += " %d/%d %s" % [st, span, e] if absf(e.w - want) > 1e-3 else ""
	TestFixtures.check(res, "without spans the plan follows the awake minutes",
		bad == "" and MapMercVehicles._moved(360) == 0 and MapMercVehicles._moved(1320) == 960
		and MapMercVehicles._moved(1440) == 960 and MapMercVehicles._moved(2760) == 1920, bad.left(300))
static func _merc_no_stop(res: Dictionary) -> void:
	var z: MapVehicleZones = MapVehicleZones.new()
	z.add(Vector2(200.0, 0.0), 6.0, MapVehicleZones.Kind.BRIDGE)
	z.add(Vector2(400.0, 0.0), 5.0, MapVehicleZones.Kind.JUNCTION)
	z.add(Vector2(600.0, 0.0), 4.0, MapVehicleZones.Kind.CROSSING)
	var path: Dictionary = {"pts": PackedVector2Array([Vector2(800, 500), Vector2(1700, 500), Vector2(1750, 500),
		Vector2(1800, 500)]), "w": PackedFloat32Array([0.0, 900.0, 950.0, 1000.0])}
	var m: PackedVector2Array = MapMercVehicles._no_stop(path, PackedByteArray([0, 1, 0, 0]), z)
	var want: PackedVector2Array = PackedVector2Array([Vector2(181, 219), Vector2(583, 617), Vector2(887, 963)])
	var off: float = INF
	if m.size() == want.size():
		off = 0.0
		for i: int in m.size():
			off = maxf(off, maxf(absf(m[i].x - want[i].x), absf(m[i].y - want[i].y)))
	TestFixtures.check(res, "no-stop spans pad stop discs and bridge segments 13 px",
		off <= 0.01 and (path.get("cum", PackedFloat32Array()) as PackedFloat32Array).size() == 4, "%s off %.4f" % [m, off])
#Hourly 22:30..05:30 samples of entry 3 over both coach legs of lg into acc: samples, moving, moving samples off the
#leg no_stop and approach spans (bad), the smallest camp fire distance to a disc rim, the longest night drive-on, the
#largest early arrival and the latest arrival of the real plan past the leg end.
static func _night_survey(mv: MapMercVehicles, lg: Vector4i, discs: PackedVector3Array, acc: Dictionary) -> void:
	var trip: Dictionary = mv._trips[3]
	for leg: int in 2:
		if StringName(trip["kind_back" if leg == 1 else "kind_out"]) != &"coach":
			continue
		var a: int = lg.x if leg == 0 else lg.z
		var b: int = lg.y if leg == 0 else lg.w
		var path: Dictionary = trip["back" if leg == 1 else "out"]
		var wt: float = (path["w"] as PackedFloat32Array)[-1]
		var dusk: int = a - posmod(a, 1440) - 1440 + MapVehicleConst.NIGHT_HALT_FROM + 30
		while dusk < b:
			for h: int in 8:
				var t: int = dusk + h * 60
				if t < a or t >= b:
					continue
				var p: Dictionary = MapVehicleCases.pose(mv, t, 3)
				acc["samples"] += 1
				if bool(p.get("moving", false)):
					acc["moving"] += 1
					var pw: float = MapMercVehicles._plan_at(trip["plans"][leg][1], wt, t).x * wt
					var ins: bool = (Array(path["no_stop"]) + Array(path.get("approach", PackedVector2Array()))).any(
						func(v: Vector2) -> bool: return pw >= v.x - 0.01 and pw <= v.y + 0.01)
					acc["bad"] += "" if ins else " t%d w %.1f" % [t, pw]
				elif MapVehicleLayer.is_camp(p):
					for side: float in [1.0, -1.0]:
						var fire: Vector2 = MapCampLayout.place(p["img"], float(p["heading"]), side, 0, MapCoachTow.camp_shape(),
							0)["fire"]
						for dsc: Vector3 in discs:
							acc["rim"] = minf(acc["rim"], fire.distance_to(Vector2(dsc.x, dsc.y)) - dsc.z)
			dusk += 1440
		var q: PackedVector4Array = HaltPlan.night_plan(wt, path["no_stop"], a, b - a,
			MapMoverKinds.cross_mult(&"coach"))
		var reached: float = -1.0
		for e: Vector4 in q:
			if e.z != e.w and _is_night(e.x):
				acc["drive"] = maxf(acc["drive"], e.y - e.x)
			if reached < 0.0 and e.w >= wt - 0.01:
				reached = e.y
		acc["early"] = maxf(acc["early"], float(b) - reached) if reached >= 0.0 else acc["early"]
		acc["late"] = maxf(float(acc.get("late", 0.0)),
			MapBridgeClaims.time_at(trip["plans"][leg][1], wt - HaltPlan.W_SNAP) - float(b))
