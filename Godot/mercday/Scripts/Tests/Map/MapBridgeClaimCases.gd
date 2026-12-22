class_name MapBridgeClaimCases extends RefCounted
#Cases for MapVehicleTests: merc parties taking bridge and crossing discs in turn, holds, arrival fit and the window
#query; never writes under Baked/.
const S := MapVehicleConst.State
const AT: Vector2 = Vector2(500.0, 500.0)
const DISC: Vector3 = Vector3(1000.0, 500.0, 20.0)
const FLEET: int = 32
#Largest pose shift of a party under way when a rebuild adds a claim that holds it.
const SHIFT_MAX_PX: float = 64.0

static func run_all(res: Dictionary) -> void:
	_claim_order(res)
	_kinds_take_turns(res)
	_train_cover_hold(res)
	_refit_run_on(res)
	if not (MapTestFixtures.require_baked(res, "bridge_spans") and MapTestFixtures.require_baked(res, "crossing_points")
			and MapTestFixtures.require_baked(res, "vehicle_zones")):
		return
	var links: Array[Dictionary] = _fleet()
	TestFixtures.check(res, "fleet of merc parties over the real map", links.size() >= FLEET / 2, str(links.size()))
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild(links)
	_span_sets(res, mv)
	_no_halt_on_disc(res, mv)
	_fleet_fit(res, mv)
	_purity(res, links, mv)
	_windows(res, links)
	_cost(res, links)

#A yield hold by day refits the rest of the leg and keeps the dusk run on into a city zone and the dawn move.
static func _refit_run_on(res: Dictionary) -> void:
	var m: MapMercVehicles = _pair({1: &"foot"})
	var trip: Dictionary = m._trips[1]
	trip["out_min"] = 1920
	trip["holds"] = {}
	trip["late"] = {}
	m._plan_leg(1, 0)
	var until: int = ceili(MapBridgeClaims.time_at(trip["plans"][0][1], 200.0)) + 120
	var h: Dictionary = {"id": 1, "leg": 0, "wa_clear": 200.0, "wa": 200.0}
	m._hold(h, until)
	var dusk: Vector4 = Vector4.ZERO
	for e: Vector4 in trip["plans"][0][1] as PackedVector4Array:
		if e.z == e.w and MapMercVehicles._night_in(e.x, e.y) and dusk == Vector4.ZERO:
			dusk = e
	var wd: float = dusk.z
	var path: Dictionary = trip["out"]
	path["approach"] = PackedVector2Array([Vector2(wd - 10.0, wd + 20.0)])
	path["zone"] = PackedVector2Array([Vector2(wd + 20.0, wd + 60.0)])
	trip["holds"] = {}
	m._plan_leg(1, 0)
	var held: bool = m._hold(h, until)
	var q: PackedVector4Array = trip["plans"][0][1]
	var mult: float = MapMoverKinds.cross_mult(&"foot")
	var day: float = 0.0
	var run: Vector4 = Vector4.ZERO
	var dawn: Vector4 = Vector4.ZERO
	for i: int in q.size():
		var e: Vector4 = q[i]
		if e.x < dusk.x and e.w > e.z:
			day = (e.w - e.z) / (e.y - e.x)
		if e.z == wd and absf(e.w - (wd + 20.0)) <= 0.01 and e.x == dusk.x:
			run = e
		if absf(e.z - (wd + 20.0)) <= 0.01 and absf(e.w - (wd + 60.0)) <= 0.01:
			dawn = e
	TestFixtures.check(res, "refit after a yield hold keeps the dusk run on at the crossing speed and the dawn move",
		held and wd > 200.0 and run != Vector4.ZERO and absf((run.w - run.z) / (run.y - run.x) / day - mult) <= 0.01 * mult
		and dawn.is_equal_approx(Vector4(dusk.y - MapVehicleConst.DAWN_MOVE_MIN, dusk.y, wd + 20.0, wd + 60.0)),
		"held %s dusk %s run %s day %.3f dawn %s" % [held, dusk, run, day, dawn])

#Entry ids on one 1000 px straight road both ways with DISC as the only claim disc at w 500; kinds per id.
static func _pair(kinds: Dictionary, stamps: Dictionary = {}, depart: int = 1440 * 10 + 360) -> MapMercVehicles:
	var m: MapMercVehicles = MapMercVehicles.new()
	for id: int in kinds:
		var kind: StringName = kinds[id]
		var run: ActiveRun = ActiveRun.new()
		run.entry_id = id
		run.depart_minute = depart
		run.team = MapVehicleCases.party(4)
		var path: Dictionary = {"pts": PackedVector2Array([AT, AT + Vector2(1000.0, 0.0)]),
			"w": PackedFloat32Array([0.0, 1000.0]), "rails": [], "no_stop": PackedVector2Array()}
		var cum: PackedFloat32Array = MapMercVehicles._cum_of(path)
		path["claim_ps"] = MapBridgeClaims.passes(path, cum, PackedVector3Array([DISC]), MapMoverKinds.clear_px(kind))
		m._links[id] = ({"entry_id": id, "run": run, "back_start": -1} as Dictionary).merged(stamps.get(id, {}), true)
		m._trips[id] = {"key": "", "out": path, "back": path.duplicate(), "plans": {}, "out_min": 600, "back_min": 600,
			"kind_out": kind, "kind_back": kind}
		m._slot[id] = MapMercVehicles._pool_lo(kind)
	return m

static func _ids(m: MapMercVehicles) -> Array[int]:
	var ids: Array[int] = []
	ids.assign(m._trips.keys())
	ids.sort()
	return ids

#Entry id whose claim window on DISC opens first, or -1 when two windows overlap.
static func _first(m: MapMercVehicles) -> int:
	var w: Array[Dictionary] = m._party_windows(_ids(m), "claim_ps")
	for i: int in w.size():
		for j: int in range(i + 1, w.size()):
			if MapBridgeClaims.overlaps(w[i], w[j]):
				return -1
	w.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["enter"]) < float(b["enter"]))
	return int(w[0]["id"]) if w.size() >= 2 else -1

#Fit of every planned leg of m: [legs off the leg end, largest step over the normal pace (w inside a no-stop span, or
#inside an approach span in a night minute, counts at one over the crossing multiplier, w inside a zone span in a night
#minute not at all), overlapping windows of two parties on one disc among claims].
static func _fit(m: MapMercVehicles, claims: Array[Dictionary]) -> Array:
	var off: int = 0
	var ratio: float = 0.0
	var early: int = 0
	for id: int in _ids(m):
		var trip: Dictionary = m._trips[id]
		for leg: int in (trip["plans"] as Dictionary):
			var plan: Array = trip["plans"][leg]
			var span: Vector2i = plan[0]
			var q: PackedVector4Array = plan[1]
			var path: Dictionary = trip["back" if leg == 1 else "out"]
			var w: PackedFloat32Array = path["w"]
			var total: float = w[w.size() - 1]
			var no_stop: PackedVector2Array = path.get("no_stop", PackedVector2Array())
			var ap: PackedVector2Array = path.get("approach", PackedVector2Array())
			var zn: PackedVector2Array = path.get("zone", PackedVector2Array())
			var awake: float = MapMercVehicles._moved_f(span.x + span.y) - MapMercVehicles._moved_f(span.x)
			var cross: float = MapMoverKinds.cross_mult(StringName(MapMercVehicles._part(trip, leg)["kind"]))
			var pace: float = MapMercVehicles._pace(no_stop, total, cross) / maxf(awake, 1.0)
			if not (trip["late"] as Dictionary).has(leg) and MapBridgeClaims.w_at(q, float(span.x + span.y)) < total - 0.02:
				off += 1
			var prev: float = MapBridgeClaims.w_at(q, float(span.x))
			for t: int in range(span.x + 1, span.x + span.y + 1):
				var cur: float = MapBridgeClaims.w_at(q, float(t))
				var night: bool = MapMercVehicles._night_at(float(t - 1))
				var inside: float = _span_len(no_stop, prev, cur) + (_span_len(ap, prev, cur) if night else 0.0)
				var hid: float = _span_len(zn, prev, cur) if night else 0.0
				ratio = maxf(ratio, (cur - prev - inside - hid + inside / cross) / pace)
				prev = cur
	for i: int in claims.size():
		for j: int in range(i + 1, claims.size()):
			var a: Dictionary = claims[i]
			var b: Dictionary = claims[j]
			if int(a["disc"]) == int(b["disc"]) and int(a["id"]) != int(b["id"]) and MapBridgeClaims.overlaps(a, b):
				early += 1
	return [off, ratio, early]

#Path w of a to b that lies inside spans.
static func _span_len(spans: PackedVector2Array, a: float, b: float) -> float:
	var sum: float = 0.0
	for s: Vector2 in spans:
		sum += maxf(minf(b, s.y) - maxf(a, s.x), 0.0)
	return sum

#Urgency, then reward, then odds orders two parties on one bridge; a tie goes to the coin, stable across rebuilds.
static func _claim_order(res: Dictionary) -> void:
	var foot: Dictionary = {3: &"foot", 4: &"foot"}
	var cases: Array = [["urgency", {4: {"urgency": 2}, 3: {"urgency": 1, "reward": 9, "odds": 9}}, 4],
		["reward", {3: {"urgency": 1, "reward": 5}, 4: {"urgency": 1, "reward": 2, "odds": 9}}, 3],
		["odds", {3: {"odds": 1}, 4: {"odds": 7}}, 4],
		["coin", {}, MapBridgeClaims.coin(3, 4)]]
	var bad: String = ""
	var ratio: float = 0.0
	for c: Array in cases:
		var m: MapMercVehicles = _pair(foot, c[1])
		m._plan_all(_ids(m))
		var got: int = _first(m)
		var fit: Array = _fit(m, m._party_windows(_ids(m), "claim_ps"))
		ratio = maxf(ratio, float(fit[1]))
		if got != int(c[2]) or int(m.stats["bridge_holds"]) != 1 or int(fit[0]) != 0 or int(fit[2]) != 0 \
				or float(fit[1]) > MapBridgeClaims.FIT_MAX + 0.01:
			bad += "%s first %d stats %s fit %s; " % [c[0], got, m.stats, fit]
	TestFixtures.check(res, "two parties, one bridge: no overlap; urgency, reward, odds, then the coin decides; on time",
		bad == "", "%s largest fit ratio %.3f" % [bad, ratio])
	var a: MapMercVehicles = _pair(foot)
	a._plan_all([3, 4])
	var b: MapMercVehicles = _pair(foot)
	b._plan_all([4, 3])
	var again: String = str(a._party_windows([3, 4], "claim_ps"))
	a._plan_all([3, 4])
	TestFixtures.check(res, "coin order is the same on a second rebuild and with the order reversed",
		again == str(a._party_windows([3, 4], "claim_ps")) and again == str(b._party_windows([3, 4], "claim_ps")), again)

#A foot party and a merc coach take the bridge in turn; only merc parties make claims, so a lone party is never held.
static func _kinds_take_turns(res: Dictionary) -> void:
	var m: MapMercVehicles = _pair({3: &"foot", 4: &"coach"})
	m._plan_all(_ids(m))
	var lone: MapMercVehicles = _pair({3: &"foot"})
	lone._plan_all([3])
	var held: int = (m._trips[3]["holds"] as Dictionary).size() + (m._trips[4]["holds"] as Dictionary).size()
	TestFixtures.check(res, "foot party and merc coach take turns on one bridge; only merc parties claim, a lone one is unheld",
		_first(m) == MapBridgeClaims.coin(3, 4) and held == 1 and int(lone.stats["bridge_holds"]) == 0
		and (lone._trips[3]["holds"] as Dictionary).is_empty(), "%s %s" % [m.stats, lone.stats])

#A party reaching a crossing point while a merc train covers it holds outside the disc until the cover ends.
static func _train_cover_hold(res: Dictionary) -> void:
	var m: MapMercVehicles = _pair({3: &"foot"})
	m._plan_all([3])
	var path: Dictionary = m._trips[3]["out"]
	var ps: Array[PackedFloat32Array] = MapBridgeClaims.passes(path, MapMercVehicles._cum_of(path), PackedVector3Array([DISC]),
		MapMoverKinds.clear_px(&"foot"))
	var wins: Array[Dictionary] = MapBridgeClaims.windows(m._trips[3]["plans"][0][1], ps, 3, 0)
	var enter: float = float(wins[0]["enter"])
	var cover: Dictionary = {"disc": 0, "id": 99, "leg": 0, "pass": 0, "enter": enter - 30.0, "leave": enter + 90.0}
	var c: Dictionary = MapBridgeClaims.first_conflict([], wins, [cover], {}, {})
	var ok: bool = not c.is_empty() and int(c["order"]) == 0 and m._hold(c["held"], ceili(float(c["until"])))
	var inside: int = 0
	var halted: bool = false
	for t: int in range(int(cover["enter"]), int(cover["leave"]) + 1):
		var p: Dictionary = MapVehicleCases.pose(m, t, 3)
		inside += 1 if (p["img"] as Vector2).distance_to(Vector2(DISC.x, DISC.y)) <= DISC.z else 0
		halted = halted or not bool(p["moving"])
	var lg: Vector4i = m._legs(3)
	var end: Dictionary = MapVehicleCases.pose(m, lg.y, 3)
	var after: Array[Dictionary] = MapBridgeClaims.windows(m._trips[3]["plans"][0][1], ps, 3, 0)
	after.append(cover)
	var fit: Array = _fit(m, after)
	TestFixtures.check(res, "merc train on a crossing point: the party holds outside the disc until the cover ends, on time",
		ok and halted and inside == 0 and int(fit[0]) == 0 and int(fit[2]) == 0
		and float(fit[1]) <= MapBridgeClaims.FIT_MAX + 0.01
		and is_equal_approx((end["img"] as Vector2).x, AT.x + 1000.0), "%s inside %d fit %s" % [c, inside, fit])

#Up to FLEET merc parties from the hall to real settlements by foot, caravan and train, departures close together.
static func _fleet() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + "settlements.json"))
	var home: Vector2 = MapPartyLinks.home_img()
	var day0: int = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1440
	var id: int = 10
	for r: Dictionary in (((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array):
		var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
		if t.distance_to(home) <= 60.0:
			continue
		for mode: String in ["foot", "caravan", "train"]:
			var mo: Dictionary = RouteMeasure.measure(home, t, mode)
			if not bool(mo["ok"]) or int(mo["minutes"]) <= 0 or int(mo["minutes"]) > 9000:
				continue
			for k: int in (2 if mode == "foot" else 1):
				var run: ActiveRun = ActiveRun.new()
				run.entry_id = id
				run.travel_mode = mode
				run.return_mode = mode
				run.depart_minute = day0 + 480 + (id % 3) * 4
				run.team = MapVehicleCases.party(3)
				out.append({"entry_id": id, "run": run, "target_img": t, "mode": mode, "return_mode": mode, "placed": true,
					"travel_min": int(mo["minutes"]), "back_min": -1, "synced_min": day0,
					"back_start": run.depart_minute + int(mo["minutes"]) * 2 + 300, "urgency": id % 2})
				id += 1
				if out.size() >= FLEET:
					return out
	return out

#With span lists a foot leg over a span has a no-stop interval covering the span disc; without them the discs are the
#wait zone discs.
static func _span_sets(res: Dictionary, mv: MapMercVehicles) -> void:
	var off: Vector2 = MapSpace.map_to_img(Vector2.ZERO)
	var zs: MapVehicleZones = MapMercVehicles.zones()
	var clear: float = MapMoverKinds.clear_px(&"foot")
	var bad: String = ""
	var differ: int = 0
	var covered: int = 0
	for id: int in _ids(mv):
		for leg: String in ["out", "back"]:
			if StringName(mv._trips[id]["kind_" + leg]) != &"foot":
				continue
			var path: Dictionary = mv._trips[id][leg]
			var ns: PackedVector2Array = path["no_stop"]
			var vz: PackedVector2Array = MapMercVehicles._no_stop(path.duplicate(), path["flags"], zs, clear)
			var same: bool = vz.size() == ns.size()
			for i: int in (ns.size() if same else 0):
				same = same and ns[i].distance_to(vz[i]) <= 0.01
			differ += 0 if same else 1
			var cum: PackedFloat32Array = path["cum"]
			for iv: Vector2 in MapVehicleZones.disc_intervals(path["pts"], cum,
					MapBridgeClaims.discs_of(MapMercVehicles.spans(), clear, off)):
				var a: float = MapBridgeClaims._px_w(cum, path["w"], iv.x)
				var b: float = MapBridgeClaims._px_w(cum, path["w"], iv.y)
				var hit: bool = false
				for s: Vector2 in ns:
					hit = hit or (s.x <= a + 0.01 and s.y >= b - 0.01)
				covered += 1
				if not hit:
					bad += "%d %s %.2f..%.2f; " % [id, leg, a, b]
	var fallback: bool = MapBridgeClaims.stop_discs(null, null, zs, clear, off) == zs.stop_discs(clear, off)
	TestFixtures.check(res, "foot no-stop sets cover every span disc; without span lists they are the wait zone discs",
		bad == "" and fallback and MapBridgeClaims.USE_SPAN_LISTS, "%s changed %d span passes %d" % [bad, differ, covered])

#No halted foot pose of the fleet lies inside a span or point disc (every 5th minute of every leg), no foot or coach pose
#inside a hold does, and halted coach poses inside one outside holds match the count with no holds applied.
static func _no_halt_on_disc(res: Dictionary, mv: MapMercVehicles) -> void:
	var off: Vector2 = MapSpace.map_to_img(Vector2.ZERO)
	var discs: PackedVector3Array = MapBridgeClaims.stop_discs(MapMercVehicles.spans(), MapMercVehicles.points(),
		MapMercVehicles.zones(), 0.0, off)
	var bad: String = ""
	var count: Vector2i = Vector2i.ZERO
	var held: int = 0
	for id: int in _ids(mv):
		for leg: int in (mv._trips[id]["holds"] as Dictionary):
			for h: Vector3 in mv._trips[id]["holds"][leg]:
				held += 1
				for t: int in range(ceili(h.x), floori(h.y) + 1):
					var img: Vector2 = mv._pose(id, t)["img"]
					if _inside(img, discs):
						bad += "%d@%d hold %s; " % [id, t, img]
	var coach_hits: int = _halted_inside(mv, discs, &"coach")
	count.x = _halted_inside(mv, discs, &"foot", -1)
	var foot_hits: int = _halted_inside(mv, discs, &"foot")
	var bare: MapMercVehicles = MapMercVehicles.new()
	bare.rebuild(_fleet())
	for id: int in _ids(bare):
		bare._trips[id]["plans"] = {}
		bare._trips[id]["holds"] = {}
		bare._trips[id]["late"] = {}
	var bare_hits: int = _halted_inside(bare, discs, &"coach")
	TestFixtures.check(res, "no halted merc foot pose and no held foot or coach pose lies inside a span or point disc",
		bad == "" and foot_hits == 0 and count.x > 0 and held > 0 and coach_hits == bare_hits,
		"foot halts %d holds %d foot inside %d coach inside %d with no holds %d %s" % [count.x, held, foot_hits,
			coach_hits, bare_hits, bad.left(400)])

#Halted kind poses of mv under way (every 5th minute of every leg) inside one of discs, or all of them when inside is -1.
static func _halted_inside(mv: MapMercVehicles, discs: PackedVector3Array, kind: StringName, inside: int = 1) -> int:
	var out: int = 0
	for id: int in _ids(mv):
		var lg: Vector4i = mv._legs(id)
		var stops: Vector2i = MapMercVehicles._stops(mv._trips[id], lg)
		for t: int in range(lg.x, stops.y if stops.y < MapMercVehicles.LEG_NEVER else stops.x, 5):
			var p: Dictionary = mv._pose(id, t)
			if StringName(p.get("kind", &"")) != kind or bool(p["moving"]):
				continue
			if int(p["state"]) != S.OUT and int(p["state"]) != S.BACK:
				continue
			out += 1 if inside < 0 or _inside(p["img"], discs) else 0
	return out

static func _inside(img: Vector2, discs: PackedVector3Array) -> bool:
	for d: Vector3 in discs:
		if img.distance_to(Vector2(d.x, d.y)) < d.z - 0.01:
			return true
	return false

#Fleet holds refit to the leg end, no step over FIT_MAX times the normal pace, no hold ending before its claim clears and
#no foot or coach point window inside a merc train cover, unheld windows aside.
static func _fleet_fit(res: Dictionary, mv: MapMercVehicles) -> void:
	var fit: Array = _fit(mv, mv._party_windows(_ids(mv), "claim_ps"))
	var covers: Array[Dictionary] = []
	for id: int in _ids(mv):
		for leg: int in 2:
			covers.append_array(mv._leg_covers(id, leg, MapMercVehicles._point_discs()))
	var crossed: int = 0
	for w: Dictionary in mv._party_windows(_ids(mv), "point_ps"):
		for c: Dictionary in covers:
			crossed += 1 if int(c["disc"]) == int(w["disc"]) and MapBridgeClaims.overlaps(w, c) else 0
	TestFixtures.check(res, "fleet arrival fit: leg ends on time unless late, steps within FIT_MAX, holds clear claims and covers",
		int(fit[0]) == 0 and float(fit[1]) <= MapBridgeClaims.FIT_MAX + 0.01
		and int(fit[2]) + crossed <= int(mv.stats["unheld"]) and not covers.is_empty()
		and int(mv.stats["passes"]) < MapBridgeClaims.SWEEP_GUARD, "%s %s covers %d crossed %d" % [fit, mv.stats,
			covers.size(), crossed])

static func _poses(mv: MapMercVehicles, minute: int) -> Dictionary:
	var out: Dictionary = {}
	for id: int in _ids(mv):
		out[id] = mv._pose(id, minute)["img"]
	return out

static func _plans(mv: MapMercVehicles) -> Dictionary:
	var out: Dictionary = {}
	for id: int in _ids(mv):
		out[id] = str(mv._trips[id]["plans"])
	return out

static func _live_of(mv: MapMercVehicles, id: int) -> String:
	var out: Array[Dictionary] = []
	for w: Dictionary in mv.crossing_windows():
		if int(w["entry_id"]) == id and int(w["retired_at"]) == MapVehicleConst.NEVER_MIN:
			out.append(w)
	return str(out)

#Two rebuilds of the same links agree; one link added keeps the windows of parties whose plans did not change.
static func _purity(res: Dictionary, links: Array[Dictionary], mv: MapMercVehicles) -> void:
	var other: MapMercVehicles = MapMercVehicles.new()
	other.rebuild(links)
	var now: int = int(links[0]["synced_min"]) + 1440
	var same: bool = _plans(mv) == _plans(other) and str(mv.crossing_windows()) == str(other.crossing_windows())
	for t: int in range(now - 1440, now + 4320, 60):
		same = same and str(_poses(mv, t)) == str(_poses(other, t))
	TestFixtures.check(res, "two rebuilds of the same links give equal plans, poses and crossing windows", same, "")
	var plans: Dictionary = _plans(other)
	var live: Dictionary = {}
	for id: int in _ids(other):
		live[id] = _live_of(other, id)
	var foot: int = -1
	for id: int in _ids(other):
		var ps: Array = (other._trips[id]["out"] as Dictionary).get("claim_ps", [])
		foot = id if foot < 0 and StringName(other._trips[id]["kind_out"]) == &"foot" and not ps.is_empty() else foot
	var src: Dictionary = links[0]
	for l: Dictionary in links:
		src = l if int(l["entry_id"]) == foot else src
	var more: Array[Dictionary] = links.duplicate()
	var add: Dictionary = src.duplicate()
	add["entry_id"] = 90
	add["urgency"] = int(src.get("urgency", 0)) + 1
	var run: ActiveRun = ActiveRun.new()
	run.entry_id = 90
	run.depart_minute = (src["run"] as ActiveRun).depart_minute
	run.team = MapVehicleCases.party(3)
	add["run"] = run
	more.append(add)
	other.rebuild(more)
	var bad: String = ""
	var shift: float = 0.0
	for id: int in plans:
		if str(other._trips[id]["plans"]) == plans[id] and _live_of(other, id) != live[id]:
			bad += "%d; " % id
	var lg: Vector4i = mv._legs(foot) if foot >= 0 else Vector4i.ZERO
	for t: int in range(lg.x, lg.y + 1):
		shift = maxf(shift, (mv._pose(foot, t)["img"] as Vector2).distance_to(other._pose(foot, t)["img"]))
	var held: bool = foot >= 0 and not (other._trips[foot]["holds"] as Dictionary).is_empty()
	TestFixtures.check(res, "a link added keeps the crossing windows of every party whose plan is equal", bad == "", bad)
	TestFixtures.check(res, "a foot link that outranks a party under way holds it; the pose shift at the rebuild stays small",
		held and shift <= SHIFT_MAX_PX, "party %d held %s shift %.3f px" % [foot, held, shift])

#Crossing windows open before they close inside their leg, are known no later than they open, retire with a dropped link
#and are purged past retention.
static func _windows(res: Dictionary, links: Array[Dictionary]) -> void:
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild(links)
	var bad: String = ""
	var drop: int = -1
	for w: Dictionary in mv.crossing_windows():
		var id: int = int(w["entry_id"])
		var lg: Vector4i = mv._legs(id)
		var stops: Vector2i = MapMercVehicles._stops(mv._trips[id], lg)
		var a: int = lg.x if int(w["leg"]) == 0 else lg.z
		var b: int = stops.x if int(w["leg"]) == 0 else stops.y
		if int(w["enter"]) >= int(w["leave"]) or int(w["enter"]) < a or int(w["leave"]) > b + 1 \
				or int(w["known_from"]) > int(w["enter"]):
			bad += "%s; " % w
		drop = id if drop < 0 and StringName(w["kind"]) != &"train" else drop
	var count: int = mv.crossing_windows().size()
	var kept: Array[Dictionary] = []
	var last: int = 0
	for l: Dictionary in links:
		if int(l["entry_id"]) != drop:
			kept.append(l.merged({"synced_min": int(l["synced_min"]) + 1}, true))
	for w: Dictionary in mv.crossing_windows():
		last = maxi(last, int(w["leave"]))
	mv.rebuild(kept)
	var retired: int = 0
	var live_left: int = 0
	for w: Dictionary in mv.crossing_windows():
		if int(w["entry_id"]) == drop:
			retired += 1 if int(w["retired_at"]) == int(links[0]["synced_min"]) + 1 else 0
			live_left += 1 if int(w["retired_at"]) == MapVehicleConst.NEVER_MIN else 0
	var purge: int = last + 1440 + MapMercVehicles._cycle_limit() + 1
	var late: Array[Dictionary] = []
	for l: Dictionary in kept:
		late.append(l.merged({"synced_min": purge}, true))
	mv.rebuild(late)
	var gone: bool = true
	for w: Dictionary in mv.crossing_windows():
		gone = gone and int(w["entry_id"]) != drop
	TestFixtures.check(res, "crossing windows: enter before leave inside the leg, known by enter, retired on drop, purged",
		bad == "" and drop >= 0 and retired > 0 and live_left == 0 and gone, "%s drop %d retired %d live %d gone %s"
		% [bad.left(300), drop, retired, live_left, gone])

#Twenty rebuilds of the fleet with every trip kept stay under 200 ms each.
static func _cost(res: Dictionary, links: Array[Dictionary]) -> void:
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild(links)
	var t0: int = Time.get_ticks_usec()
	for i: int in 20:
		mv.rebuild(links)
	var ms: float = float(Time.get_ticks_usec() - t0) / 20000.0
	TestFixtures.check(res, "a fleet rebuild with every trip kept takes under 200 ms", ms < 200.0, "%.2f ms" % ms)
