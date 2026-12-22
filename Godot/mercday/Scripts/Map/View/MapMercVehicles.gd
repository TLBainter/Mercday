class_name MapMercVehicles extends RefCounted
#Merc party vehicles: per link the out and back route polylines in image px and the pose at a campaign minute.
#Pool ids per MapMoverKinds row: coaches 0..MERC_COACH_CAP-1, trains after them, airships after the trains, foot
#parties after the airships. A trip holds one slot per distinct kind of its parts; overflow rides with the nearest
#target of its kind (shared += 1 on the host slot). A trip side without chain legs is one part; a side with legs has
#one part per leg. Plans, holds, late marks and covers are keyed by seg = side + 2 x part (0 out, 1 back for one part).

const DAY_MIN: int = HaltPlan.DAY_MIN
const CAMP_PULL_MIN: float = 15.0
#Night plan tolerances of HaltPlan.
const W_EPS: float = HaltPlan.W_EPS
const T_EPS: float = HaltPlan.T_EPS
const W_SNAP: float = HaltPlan.W_SNAP
#Sample step in image px along a foot path over the rail mask.
const RAIL_STEP_PX: float = 0.5
#Path px between the camp anchors a halt inside a rail-only span slides through, scaled by MapCardSpec.WALKER_SCALE.
const RAIL_SLIDE_STEP_PX: float = 4.0
#Most camp anchors one halt inside a rail-only span lays; nearer anchors come first, so the cap drops the farthest.
const RAIL_SLIDE_MAX: int = 24
#Leg minute for a return not yet known; the largest minute a Vector4i holds.
const LEG_NEVER: int = 0x7fffffff
#Leg minutes one cover_step samples at most.
const COVER_STEP_MIN: int = 60

static var _zones: MapVehicleZones = null
static var _zones_read: bool = false
var _links: Dictionary = {}   #entry_id -> link
var _trips: Dictionary = {}   #entry_id -> {key, out, back, out_min, back_min, kind_out, kind_back, parts}
var _slot: Dictionary = {}    #entry_id -> pool id of the first kind of the trip, hosts only
var _slot_back: Dictionary = {}  #entry_id -> pool id of the second kind of the trip, hosts only
var _host: Dictionary = {}    #entry_id -> host entry_id, overflow only
var _host_back: Dictionary = {}  #entry_id -> host entry_id of the second kind slot, overflow only
var _slot_more: Array[Dictionary] = []  #per third and later kind of a trip: entry_id -> pool id, hosts only
var _host_more: Array[Dictionary] = []  #per third and later kind of a trip: entry_id -> host entry_id, overflow only
var _shared: Dictionary = {}  #host pool id -> guest count
var _last_minute: int = -1
#Window bookkeeping of crossing_windows: live windows by key, retired windows, first-seen minute by key.
var _live: Dictionary = {}
var _retired: Array[Dictionary] = []
var _seen: Dictionary = {}
var _cross: Array[Dictionary] = []
var _rebuild_min: int = -1
var _rekeyed: Dictionary = {}  #entry_id -> true when this rebuild replaced a trip of another key
#Counts of the last rebuild: claims, bridge holds, train holds, late legs, sweep passes, conflicts left unheld.
var stats: Dictionary = {}

static var _side_lists: Array[MapVehicleZones] = []
static var _side_read: bool = false
static var _side_discs: Array[PackedVector3Array] = []
static var _cycle_max: int = -1

func rebuild(links: Array[Dictionary]) -> void:
	var order: Array[int] = _take_links(links)
	_assign(order)
	var ids: Array[int] = order.duplicate()
	ids.sort()
	_plan_all(ids)
	_refresh_windows()

#Night plans and holds of links as rebuild makes them, without pool slots or crossing windows.
func plan_trips(links: Array[Dictionary]) -> void:
	var ids: Array[int] = _take_links(links)
	ids.sort()
	_plan_all(ids)

#Takes links as the links in hand, keeping the trip of an id whose key matches; entry ids in link order.
func _take_links(links: Array[Dictionary]) -> Array[int]:
	var fresh: Dictionary = {}
	var trips: Dictionary = {}
	var order: Array[int] = []
	var synced: int = -1
	_rekeyed.clear()
	for link: Dictionary in links:
		var id: int = int(link.get("entry_id", -1))
		if id < 0 or fresh.has(id) or not (link.get("run", null) is ActiveRun):
			continue
		fresh[id] = link
		order.append(id)
		synced = maxi(synced, int(link.get("synced_min", -1)))
		var key: String = _trip_key(link)
		var old: String = str((_trips.get(id, {}) as Dictionary).get("key", ""))
		trips[id] = _trips[id] if old == key else _make_trip(link, key)
		if old != key and _trips.has(id):
			_rekeyed[id] = true
	_trips = trips
	_links = fresh
	_rebuild_min = synced if synced >= 0 else _rebuild_min
	return order

func link_count() -> int:
	return _links.size()

#Entry ids of the links in hand, in link order.
func link_ids() -> Array[int]:
	var out: Array[int] = []
	out.assign(_links.keys())
	return out

#Stores the halt lists of fresh (entry id to {out, back, built}, as MapPartyLinks.entry_halts gives) on the links of
#their ids; a side whose built bit changed drops the cached hide spans of its legs. Ids without a link are skipped.
func take_halts(fresh: Dictionary) -> void:
	for id: int in fresh:
		if not _links.has(id):
			continue
		var link: Dictionary = _links[id]
		var halts: Dictionary = fresh[id]
		var changed: int = int((link.get("halts", {}) as Dictionary).get("built", 0)) ^ int(halts.get("built", 0))
		link["halts"] = halts
		if changed == 0 or not _trips.has(id):
			continue
		var hide: Dictionary = (_trips[id] as Dictionary).get("hide", {})
		for leg: int in hide.keys():
			if (changed & (1 << (leg % 2))) != 0:
				hide.erase(leg)

#Key of the trip a link asks for; a rebuild keeps the trip of an id whose key matches the stored one.
static func _trip_key(link: Dictionary) -> String:
	var start: Variant = link.get("start_img", MapPartyLinks.home_img())
	return "%s|%s|%s|%s|%s|%s|%d|%d|%s|%s|%s" % [start, link.get("home_img", start),
			link.get("target_img", Vector2.ZERO), link.get("mode", ""),
			link.get("return_mode", ""), link.get("placed", false), int(link.get("travel_min", -1)),
			int(link.get("back_min", -1)), bool(link.get("foot_exempt", false)),
			_legs_key(link.get("out_legs", [])), _legs_key(link.get("back_legs", []))]

#Leg count and summed minutes of a chain side, for the trip key.
static func _legs_key(legs: Array) -> String:
	var minutes: int = 0
	for leg: Dictionary in legs:
		minutes += int(leg.get("minutes", 0))
	return "%d:%d" % [legs.size(), minutes]

#Baked wait zones read once (null when unbaked: then only bridge edges make no-stop spans).
static func zones() -> MapVehicleZones:
	if not _zones_read:
		_zones = MapVehicleZones.load_default()
		_zones_read = true
	return _zones

#Lone bridge span discs and lone crossing point discs, read once (null when unbaked).
static func spans() -> MapVehicleZones:
	_read_side()
	return _side_lists[0]

static func points() -> MapVehicleZones:
	_read_side()
	return _side_lists[1]

static func _read_side() -> void:
	if _side_read:
		return
	var off: Vector2 = MapSpace.map_to_img(Vector2.ZERO)
	_side_lists = [MapVehicleZones.load_spans(), MapVehicleZones.load_points()]
	_side_discs = [MapBridgeClaims.claim_discs(_side_lists[0], zones(), off),
			MapBridgeClaims.discs_of(_side_lists[1], 0.0, off)]
	_side_read = true

#Discs two merc parties take in turn, image px.
static func _claim_discs() -> PackedVector3Array:
	_read_side()
	return _side_discs[0]

#Crossing point discs at their baked radius, image px.
static func _point_discs() -> PackedVector3Array:
	_read_side()
	return _side_discs[1]

static func _long_min(kind: StringName) -> float:
	return HaltPlan.long_span_min(kind)

#Minutes the out and back poses run to: the leg ends, or later where a part of a side runs late past them (the out
#leg stops at the return start).
static func _stops(trip: Dictionary, t: Vector4i) -> Vector2i:
	var back: int = t.w if t.w >= LEG_NEVER else maxi(t.w, _side_late(trip, 1))
	return Vector2i(mini(maxi(t.y, _side_late(trip, 0)), t.z), back)

#Largest late mark over the parts of side; 0 when no part of it runs late.
static func _side_late(trip: Dictionary, side: int) -> int:
	var late: Dictionary = trip.get("late", {})
	var out: int = 0
	for s: Variant in late:
		if int(s) % 2 == side:
			out = maxi(out, int(late[s]))
	return out

#Chain parts of side (0 out, 1 back); empty for a side without legs.
static func _parts(trip: Dictionary, side: int) -> Array:
	var all: Array = trip.get("parts", [])
	return all[side] if all.size() > side else []

#{kind, path} of the part of seg; a side without legs is one part with the kind and path of the trip side.
static func _part(trip: Dictionary, seg: int) -> Dictionary:
	var side: int = seg % 2
	var parts: Array = _parts(trip, side)
	if parts.is_empty():
		return {"kind": StringName(trip.get("kind_back" if side == 1 else "kind_out", &"")),
				"path": trip["back" if side == 1 else "out"]}
	return parts[seg >> 1]

#Segs of the trip: the parts out, then the parts back.
static func _segs(trip: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for side: int in 2:
		for i: int in maxi(1, _parts(trip, side).size()):
			out.append(side + 2 * i)
	return out

static func _last_seg(trip: Dictionary, side: int) -> int:
	return side + 2 * (maxi(1, _parts(trip, side).size()) - 1)

#Start and end minute of each part of side between the side ends a and b: part i ends where the minutes of the parts
#through i run out on the field clock (Reachability.arrival_minute); the last part ends at b. A part held past its end
#moves the start of the next part to its late mark and the later parts count from there. Cached per side ends.
static func _part_bounds(trip: Dictionary, side: int, a: int, b: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var parts: Array = _parts(trip, side)
	if parts.is_empty():
		out.append(Vector2i(a, b))
		return out
	var cache: Dictionary = trip.get("bounds", {})
	if cache.has(side) and cache[side][0] == Vector2i(a, b):
		out.assign(cache[side][1])
		return out
	var known: bool = a < LEG_NEVER and b < LEG_NEVER
	var late: Dictionary = trip.get("late", {})
	var used: int = 0
	var at: int = a
	var base: int = a
	for i: int in parts.size():
		var held: int = int(late.get(side + 2 * (i - 1), -1)) if i > 0 and known else -1
		if held > at:
			at = mini(held, b)
			base = at
			used = 0
		used += int(parts[i]["minutes"])
		var end: int = b if i == parts.size() - 1 or not known else clampi(Reachability.arrival_minute(base, used), at, b)
		out.append(Vector2i(at, end))
		at = end
	cache[side] = [Vector2i(a, b), out.duplicate()]
	trip["bounds"] = cache
	return out

#Seg of the part in hand at minute: the side by the return start, then the last part begun by minute; a part that runs
#late stays in hand until its late mark.
static func _seg_at(trip: Dictionary, t: Vector4i, minute: int) -> int:
	var side: int = 0 if minute < t.z else 1
	var bounds: Array[Vector2i] = _part_bounds(trip, side, t.x if side == 0 else t.z, t.y if side == 0 else t.w)
	var i: int = 0
	while i + 1 < bounds.size() and bounds[i + 1].x <= minute:
		i += 1
	var late: Dictionary = trip.get("late", {})
	while i > 0 and int(late.get(side + 2 * (i - 1), -1)) > minute:
		i -= 1
	return side + 2 * i

#Kind, start, span and path of seg leg of entry id; span 0 when the leg is not known yet.
func _leg_of(id: int, leg: int) -> Dictionary:
	var trip: Dictionary = _trips[id]
	var t: Vector4i = _legs(id)
	var side: int = leg % 2
	var ab: Vector2i = _part_bounds(trip, side, t.x if side == 0 else t.z, t.y if side == 0 else t.w)[leg >> 1]
	var ok: bool = ab.x < LEG_NEVER and ab.y < LEG_NEVER and ab.y > ab.x
	var part: Dictionary = _part(trip, leg)
	return {"kind": StringName(part["kind"]), "start": ab.x, "span": ab.y - ab.x if ok else 0, "path": part["path"]}

#Planned legs of entry id in seg order: {seg, kind, start, span, path, plan} per part that holds a night plan, plan the
#quads of its night plan; empty for an id without a trip.
func planned_legs(id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var trip: Dictionary = _trips.get(id, {})
	if trip.is_empty():
		return out
	var plans: Dictionary = trip.get("plans", {})
	for seg: int in _segs(trip):
		var plan: Array = plans.get(seg, [])
		if plan.is_empty():
			continue
		var l: Dictionary = _leg_of(id, seg)
		out.append({"seg": seg, "kind": l["kind"], "start": int(l["start"]), "span": int(l["span"]), "path": l["path"],
			"plan": plan[1]})
	return out

#Night plans of every foot and coach leg, then the holds: the earliest conflict (a merc train cover on a crossing point,
#then two merc parties on one claim disc) holds its party at the approach until it clears and refits the rest of the leg,
#until no conflict is left.
func _plan_all(ids: Array[int]) -> void:
	var ranks: Dictionary = {}
	stats = {"claims": 0, "bridge_holds": 0, "train_holds": 0, "late": 0, "passes": 0, "unheld": 0}
	for id: int in ids:
		ranks[id] = MapBridgeClaims.rank(_links[id])
		var trip: Dictionary = _trips[id]
		trip["plans"] = {}
		trip["late"] = {}
		trip["holds"] = {}
		trip["hide"] = {}
		trip.erase("bounds")
		for leg: int in _segs(trip):
			_plan_leg(id, leg)
	var covers: Array[Dictionary] = _all_covers(ids)
	var skip: Dictionary = {}
	var claims: Array[Dictionary] = _party_windows(ids, "claim_ps")
	stats["claims"] = claims.size()
	while int(stats["passes"]) < MapBridgeClaims.SWEEP_GUARD:
		var c: Dictionary = MapBridgeClaims.first_conflict(claims, _party_windows(ids, "point_ps"), covers, ranks, skip)
		if c.is_empty():
			break
		stats["passes"] += 1
		if _hold(c["held"], ceili(float(c["until"]))):
			stats["train_holds" if int(c["order"]) == 0 else "bridge_holds"] += 1
		else:
			skip[MapBridgeClaims.key_of(c["held"])] = true
			stats["unheld"] += 1
		claims = _party_windows(ids, "claim_ps")
		covers = _all_covers(ids)
	for id: int in ids:
		stats["late"] += (_trips[id]["late"] as Dictionary).size()

#Covers of every merc train part of ids on the point discs, from the part bounds after the late marks.
func _all_covers(ids: Array[int]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: int in ids:
		for leg: int in _segs(_trips[id]):
			out.append_array(_leg_covers(id, leg, _point_discs()))
	return out

#Night plan of seg leg of id from its bounds; no plan for a leg not known yet or of a kind without night plans.
func _plan_leg(id: int, leg: int) -> void:
	var trip: Dictionary = _trips[id]
	(trip["plans"] as Dictionary).erase(leg)
	(trip.get("hide", {}) as Dictionary).erase(leg)
	var l: Dictionary = _leg_of(id, leg)
	if int(l["span"]) <= 0 or not MapMoverKinds.night_plan(l["kind"]):
		return
	trip["plans"][leg] = [Vector2i(int(l["start"]), int(l["span"])),
		HaltPlan.leg_plan(l["path"], l["kind"], int(l["start"]), int(l["span"]))]

#Windows of every planned foot and coach leg on the passes stored under ps_key of its path.
func _party_windows(ids: Array[int], ps_key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: int in ids:
		var plans: Dictionary = _trips[id]["plans"]
		for leg: int in plans:
			var path: Dictionary = _part(_trips[id], leg)["path"]
			var ps: Array[PackedFloat32Array] = []
			ps.assign(path.get(ps_key, []))
			out.append_array(MapBridgeClaims.windows(plans[leg][1], ps, id, leg))
	return out

#Holds the leg of window h at its approach (outside the disc by the clearance, before any no-stop span) until minute
#until and refits the rest of the leg at no more than FIT_MAX times its normal pace; false when it cannot wait there.
func _hold(h: Dictionary, until: int) -> bool:
	var id: int = int(h["id"])
	var leg: int = int(h["leg"])
	var trip: Dictionary = _trips[id]
	var plan: Array = trip["plans"][leg]
	var q: PackedVector4Array = plan[1]
	var path: Dictionary = _part(trip, leg)["path"]
	var no_stop: PackedVector2Array = path.get("no_stop", PackedVector2Array())
	var w_h: float = float(h["wa_clear"])
	for s: Vector2 in no_stop:
		if w_h > s.x + W_EPS and w_h < s.y:
			w_h = s.x
	var t_h: float = MapBridgeClaims.time_at(q, w_h)
	if (w_h <= W_EPS and float(h["wa"]) <= W_EPS) or t_h >= float(until) - T_EPS:
		return false
	var start: int = (plan[0] as Vector2i).x
	var end_t: int = start + (plan[0] as Vector2i).y
	var w: PackedFloat32Array = path["w"]
	var total: float = w[w.size() - 1]
	var awake: float = HaltPlan.moved_f(end_t) - HaltPlan.moved_f(start)
	var kind: StringName = StringName(_part(trip, leg)["kind"])
	var mult: float = MapMoverKinds.cross_mult(kind)
	var pace: float = HaltPlan.pace(no_stop, total, mult) / (awake if awake > T_EPS else float(end_t - start))
	var nq: PackedVector4Array = MapBridgeClaims.cut(q, t_h, w_h)
	nq.append(Vector4(t_h, until, w_h, w_h))
	nq.append_array(HaltPlan.night_plan(total, no_stop, until, end_t - until, mult, w_h, MapBridgeClaims.FIT_MAX * pace,
		_long_min(kind), path.get("rail_only", PackedVector2Array()), path.get("approach", PackedVector2Array()),
		path.get("zone", PackedVector2Array())))
	trip["plans"][leg] = [plan[0], nq]
	(trip.get("hide", {}) as Dictionary).erase(leg)
	var kept: Array = []
	for e: Vector3 in (trip["holds"] as Dictionary).get(leg, []):
		if e.x < t_h:
			kept.append(e)
	kept.append(Vector3(t_h, until, w_h))
	(trip["holds"] as Dictionary)[leg] = kept
	var reach: float = MapBridgeClaims.time_at(nq, total - W_SNAP)
	var was: int = int((trip["late"] as Dictionary).get(leg, -1))
	if reach < INF and reach > float(end_t) + 0.5:
		trip["late"][leg] = ceili(reach)
	else:
		(trip["late"] as Dictionary).erase(leg)
	if int((trip["late"] as Dictionary).get(leg, -1)) != was:
		_replan_after(id, leg)
	return true

#Plans again the parts after seg leg on its side from bounds that start at the late marks; their holds are dropped.
func _replan_after(id: int, leg: int) -> void:
	var trip: Dictionary = _trips[id]
	var later: Array[int] = []
	for s: int in _segs(trip):
		if s % 2 == leg % 2 and s > leg:
			later.append(s)
	if later.is_empty():
		return
	for s: int in later:
		(trip["late"] as Dictionary).erase(s)
		(trip["holds"] as Dictionary).erase(s)
	trip.erase("bounds")
	for s: int in later:
		_plan_leg(id, s)

#Minutes a merc train leg covers each disc: {disc, id, leg, pass, enter, leave} per run of covered minutes, sampled at
#1 minute; covered while the engine tip is within CROSS_ENGINE_PX of the rim or a car centre within CROSS_CAR_PX of
#the centre. Cached per leg start and span for the point discs.
func _leg_covers(id: int, leg: int, discs: PackedVector3Array) -> Array[Dictionary]:
	var run: Dictionary = _cover_run(id, leg, discs)
	_cover_minutes(run, LEG_NEVER)
	return _cover_end(run)

#Stepped covers of the train parts of link on the point discs for cover_step; link becomes the only link in hand.
func cover_job(link: Dictionary) -> Dictionary:
	var segs: Array[Vector2i] = []
	for id: int in _take_links([link]):
		for leg: int in _segs(_trips[id]):
			if _leg_of(id, leg)["kind"] == &"train":
				segs.append(Vector2i(id, leg))
	return {"segs": segs, "at": 0, "run": {}}

#One step of a cover job: the disc scan of its next train part, or at most COVER_STEP_MIN minutes of the part in hand,
#whose covers go to the trip cache when its last minute is sampled; false when the job is done.
func cover_step(job: Dictionary) -> bool:
	var segs: Array[Vector2i] = job["segs"]
	var run: Dictionary = job["run"]
	if run.is_empty():
		var at: int = int(job["at"])
		if at >= segs.size():
			return false
		job["at"] = at + 1
		job["run"] = _cover_run(segs[at].x, segs[at].y, _point_discs())
		return true
	if not _cover_minutes(run, COVER_STEP_MIN):
		_cover_end(run)
		job["run"] = {}
	return int(job["at"]) < segs.size() or not (job["run"] as Dictionary).is_empty()

#Cover run of seg leg of id on discs: the covers in "done" for a leg that is no merc train leg or is cached, else the
#discs within reach of its rails and the sampling state from the leg start.
func _cover_run(id: int, leg: int, discs: PackedVector3Array) -> Dictionary:
	var l: Dictionary = _leg_of(id, leg)
	var path: Dictionary = l["path"]
	if l["kind"] != &"train" or int(l["span"]) <= 0 or (path.get("rails", []) as Array).is_empty():
		return {"done": []}
	var trip: Dictionary = _trips[id]
	var key: Vector2i = Vector2i(int(l["start"]), int(l["span"]))
	var cached: bool = discs == _point_discs()
	var store: Dictionary = trip.get("covers", {})
	if cached and store.has(leg) and store[leg][0] == key:
		return {"done": store[leg][1]}
	var near: PackedInt32Array = PackedInt32Array()
	var reach: float = MapVehicleConst.CROSS_ENGINE_PX + MapTrainConsist.length_px() + 4.0
	for k: int in discs.size():
		var c: Vector2 = Vector2(discs[k].x, discs[k].y)
		for r: Dictionary in path["rails"]:
			for p: Vector2 in r["pts"]:
				if p.distance_to(c) <= discs[k].z + reach:
					near.append(k)
					break
			if near.has(k):
				break
	var out: Array[Dictionary] = []
	return {"id": id, "leg": leg, "path": path, "trip": trip, "key": key, "discs": discs, "cached": cached, "near": near,
		"reach": reach, "m": key.x, "f": NAN, "hits": PackedByteArray(), "open": {}, "out": out}

#Samples at most count minutes of run, one per minute; a minute whose fraction equals that of the minute before keeps
#its disc hits. False when no minute of the leg is left.
func _cover_minutes(run: Dictionary, count: int) -> bool:
	if run.has("done"):
		return false
	var key: Vector2i = run["key"]
	var end: int = key.x + key.y
	var m: int = int(run["m"])
	var stop: int = mini(end, m + count - 1)
	var id: int = int(run["id"])
	var leg: int = int(run["leg"])
	var trip: Dictionary = run["trip"]
	var near: PackedInt32Array = run["near"]
	var open: Dictionary = run["open"]
	var out: Array[Dictionary] = run["out"]
	var hits: PackedByteArray = run["hits"]
	var prev: float = float(run["f"])
	while m <= stop:
		var f: float = _leg_prog(trip, leg, &"train", key.x, key.y, m).x
		if f != prev:
			hits = _cover_hits(run["path"], f, run["discs"], near, float(run["reach"]))
			prev = f
		for i: int in near.size():
			var k: int = near[i]
			var hit: bool = hits[i] != 0
			if hit and not open.has(k):
				open[k] = out.size()
				out.append({"disc": k, "id": id, "leg": leg, "pass": 0, "enter": float(m), "leave": float(m + 1)})
			elif hit:
				out[int(open[k])]["leave"] = float(m + 1)
			elif open.has(k):
				open.erase(k)
		m += 1
	run["m"] = m
	run["f"] = prev
	run["hits"] = hits
	return m <= end

#Per disc of near (1 or 0): the engine tip within CROSS_ENGINE_PX of the rim or a car centre within CROSS_CAR_PX of the
#centre with the train at fraction f of path.
static func _cover_hits(path: Dictionary, f: float, discs: PackedVector3Array, near: PackedInt32Array,
		reach: float) -> PackedByteArray:
	var hits: PackedByteArray = PackedByteArray()
	hits.resize(near.size())
	hits.fill(0)
	var at: Vector3 = _along(path, f)
	var rail: Dictionary = {}
	var railed: bool = false
	for i: int in near.size():
		var k: int = near[i]
		var c: Vector2 = Vector2(discs[k].x, discs[k].y)
		if Vector2(at.x, at.y).distance_to(c) > discs[k].z + reach:
			continue
		if not railed:
			rail = _on_rail(path, f, false)
			railed = true
		if rail.is_empty():
			continue
		var tip: Vector3 = rail["tip"]
		var hit: bool = Vector2(tip.x, tip.y).distance_to(c) <= discs[k].z + MapVehicleConst.CROSS_ENGINE_PX
		for car: Vector3 in rail["cars"]:
			hit = hit or Vector2(car.x, car.y).distance_to(c) <= MapVehicleConst.CROSS_CAR_PX
		hits[i] = 1 if hit else 0
	return hits

#Covers of a finished cover run with their pass numbers per disc; a run on the point discs goes to the trip cache.
func _cover_end(run: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if run.has("done"):
		out.assign(run["done"])
		return out
	out = run["out"]
	var passes: Dictionary = {}
	for w: Dictionary in out:
		w["pass"] = int(passes.get(w["disc"], 0))
		passes[w["disc"]] = int(w["pass"]) + 1
	if bool(run["cached"]):
		var trip: Dictionary = run["trip"]
		var store: Dictionary = trip.get("covers", {})
		store[int(run["leg"])] = [run["key"], out.duplicate()]
		trip["covers"] = store
	return out

#Windows of the merc parties of kinds on the discs of z (rows of z), from the plans after holds: {zone, enter, leave,
#entry_id, known_from, retired_at, kind, leg, pass}; a merc train window is a cover. Sorted by (enter, entry_id, zone).
func disc_windows(z: MapVehicleZones, kinds: Array[StringName]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if z == null:
		return out
	var discs: PackedVector3Array = MapBridgeClaims.discs_of(z, 0.0, MapSpace.map_to_img(Vector2.ZERO))
	var ids: Array = _trips.keys()
	ids.sort()
	for id: int in ids:
		for leg: int in _segs(_trips[id]):
			var l: Dictionary = _leg_of(id, leg)
			if not kinds.has(l["kind"]) or int(l["span"]) <= 0:
				continue
			var wins: Array[Dictionary] = []
			if l["kind"] == &"train":
				wins = _leg_covers(id, leg, _point_discs() if z == points() else discs)
			elif (_trips[id]["plans"] as Dictionary).has(leg):
				var path: Dictionary = l["path"]
				var ps: Array[PackedFloat32Array] = MapBridgeClaims.passes(path, _cum_of(path), discs, 0.0)
				wins = MapBridgeClaims.windows(_trips[id]["plans"][leg][1], ps, id, leg)
			for w: Dictionary in wins:
				var enter: int = floori(float(w["enter"]))
				out.append({"zone": int(w["disc"]), "enter": enter, "leave": maxi(ceili(float(w["leave"])), enter + 1),
					"entry_id": id, "known_from": _known_base(id, leg), "retired_at": MapVehicleConst.NEVER_MIN,
					"kind": l["kind"], "leg": leg, "pass": int(w["pass"])})
	out.sort_custom(_window_before)
	return out

#Windows of foot, coach and train merc parties on the crossing points, with the retired windows still kept; built at
#each rebuild.
func crossing_windows() -> Array[Dictionary]:
	return _cross

static func _window_before(a: Dictionary, b: Dictionary) -> bool:
	if int(a["enter"]) != int(b["enter"]):
		return int(a["enter"]) < int(b["enter"])
	if int(a["entry_id"]) != int(b["entry_id"]):
		return int(a["entry_id"]) < int(b["entry_id"])
	return int(a["zone"]) < int(b["zone"])

#Minute a window of leg of id is first known: the dispatch (else depart) minute out, the back_start stamp back, the
#rebuild minute for a trip whose key changed at this rebuild.
func _known_base(id: int, leg: int) -> int:
	if _rekeyed.has(id) and _rebuild_min >= 0:
		return _rebuild_min
	var run: ActiveRun = (_links[id] as Dictionary)["run"] as ActiveRun
	if leg % 2 == 1:
		return int((_links[id] as Dictionary).get("back_start", -1))
	return run.dispatched_minute if run.dispatched_minute >= 0 else run.depart_minute

static func _wkey(w: Dictionary) -> String:
	return "%d:%d:%d:%d" % [int(w["entry_id"]), int(w["leg"]), int(w["zone"]), int(w["pass"])]

func _refresh_windows() -> void:
	var kinds: Array[StringName] = [&"foot", &"coach", &"train"]
	var live: Array[Dictionary] = disc_windows(points(), kinds)
	var now: Dictionary = {}
	for w: Dictionary in live:
		var k: String = _wkey(w)
		var old: Dictionary = _live.get(k, {})
		if not _seen.has(k) or (not old.is_empty() and (int(old["enter"]) != int(w["enter"])
				or int(old["leave"]) != int(w["leave"]))):
			_seen[k] = _rebuild_min
		w["known_from"] = maxi(int(w["known_from"]), int(_seen[k]))
		now[k] = w
	for k: String in _live:
		var old: Dictionary = _live[k]
		if not now.has(k) or int(now[k]["enter"]) != int(old["enter"]) or int(now[k]["leave"]) != int(old["leave"]):
			var r: Dictionary = old.duplicate()
			r["retired_at"] = _rebuild_min
			_retired.append(r)
			if not now.has(k):
				_seen.erase(k)
	var kept: Array[Dictionary] = []
	for r: Dictionary in _retired:
		if _rebuild_min <= int(r["leave"]) + DAY_MIN + _cycle_limit():
			kept.append(r)
	_retired = kept
	_live = now
	_cross = live.duplicate()
	_cross.append_array(_retired)
	_cross.sort_custom(_window_before)

#Largest timetable cycle in minutes, read once (0 when unbaked).
static func _cycle_limit() -> int:
	if _cycle_max < 0:
		_cycle_max = 0
		var table: MapVehicleTimetable = MapVehicleTimetable.load_default()
		for i: int in (table.count() if table != null else 0):
			_cycle_max = maxi(_cycle_max, table.cycle_of(i))
	return _cycle_max

#Drawn vehicles only: {entry_id, kind, img, heading, moving, state, shared, id}; DONE, hidden and undrawn modes are
#left out. _pose also carries camp_k and hidden (true while a party is out of sight in a town). A chain run whose party
#is off its airship also poses the airship in its airship slot while it hovers or ferries home (air_state, a
#AirshipTimeline.State); a hidden party never hides it. An airship standing at its target with the party aboard carries
#air_state hover too.
#frac in [0, 1) moves linear legs between whole minutes.
func pose_at(minute: int, frac: float = 0.0) -> Array[Dictionary]:
	_last_minute = minute
	var out: Array[Dictionary] = []
	for id: int in _slot_ids():
		var t: Vector4i = _legs(id)
		var seg: int = _seg_at(_trips[id], t, minute)
		var p: Dictionary = _pose_seg(id, minute, frac, t, seg)
		var slot_id: int = _slot_at(id, seg)
		var kind: StringName = StringName(p["kind"])
		if not (kind == &"" or slot_id < 0 or bool(p["hidden"])
				or (not MapMoverKinds.draws_waiting(kind) and _waits(int(p["state"])))):
			p["id"] = slot_id
			p["shared"] = int(_shared.get(slot_id, 0))
			out.append(p)
		var air: Dictionary = _air_pose(id, minute, frac, t, seg)
		if not air.is_empty():
			var air_slot: int = _slot_at(id, int(air["seg"]))
			if air_slot >= 0:
				air.erase("seg")
				air["id"] = air_slot
				air["shared"] = int(_shared.get(air_slot, 0))
				out.append(air)
	return out

#Airship of a chain run while its party is off it, from AirshipTimeline on the run's legs: hovering at the dock between
#landing and the return flight, else flying home empty along the out flight. The timeline is set so the landing and the
#return flight start on the minutes of the party's air parts. Empty otherwise; seg is the out air part.
func _air_pose(id: int, minute: int, frac: float, t: Vector4i, seg: int) -> Dictionary:
	var trip: Dictionary = _trips[id]
	if StringName(_part(trip, seg)["kind"]) == &"airship":
		return {}
	var link: Dictionary = _links[id]
	var out_legs: Array = link.get("out_legs", [])
	var back_legs: Array = link.get("back_legs", [])
	var a: int = AirshipTimeline.air_index(out_legs)
	var parts: Array = _parts(trip, 0)
	if a < 0 or a >= parts.size() or StringName(parts[a]["kind"]) != &"airship":
		return {}
	var land: int = _part_bounds(trip, 0, t.x, t.y)[a].y
	var span: int = int(parts[a]["minutes"])
	var back_depart: int = t.z
	var b: int = AirshipTimeline.air_index(back_legs)
	if b >= 0 and b < _parts(trip, 1).size():
		back_depart = _part_bounds(trip, 1, t.z, t.w)[b].x - _legs_minutes(back_legs, b)
	var tl: Dictionary = AirshipTimeline.at(out_legs, back_legs, land - span - _legs_minutes(out_legs, a), back_depart,
			minute)
	var state: int = int(tl["state"])
	var path: Dictionary = parts[a]["path"]
	var f: float = 1.0
	if state == AirshipTimeline.State.FERRY:
		f = 1.0 - clampf((float(minute - land) + frac) / float(span), 0.0, 1.0) if span > 0 else 0.0
	elif state != AirshipTimeline.State.HOVER:
		return {}
	var at: Vector3 = _along(path, f)
	var ferry: bool = state == AirshipTimeline.State.FERRY
	var img: Vector2 = Vector2(at.x, at.y) if ferry else tl["pos"] as Vector2
	var prof: Variant = path.get("alt_profile", null)
	var alt: float = FlightProfile.value_at(prof, 1.0, f) if prof is PackedFloat32Array else MapVehicleConst.AIRSHIP_ALT_Y
	return {"entry_id": id, "kind": &"airship", "img": img, "heading": at.z + PI if ferry else at.z, "moving": ferry,
			"state": MapVehicleConst.State.BACK if ferry else MapVehicleConst.State.AT_TARGET, "shared": 0, "camp_k": 0.0,
			"hidden": false, "alt_y": alt, "air_state": state, "seg": 2 * a}

#Summed minutes of the first n legs.
static func _legs_minutes(legs: Array, n: int) -> int:
	var total: int = 0
	for k: int in mini(n, legs.size()):
		total += int((legs[k] as Dictionary).get("minutes", 0))
	return total

#Where the party of entry_id is at the last posed minute (else now); a shared run reads its host; absent = home.
func img_of(entry_id: int) -> Vector2:
	var minute: int = _last_minute if _last_minute >= 0 else CampaignClock.now()
	var pos: int = 0
	if _trips.has(entry_id) and _links.has(entry_id):
		pos = maxi(_kinds(entry_id).find(_kind_at(entry_id, minute)), 0)
	var id: int = int(_pool_maps(pos)[1].get(entry_id, entry_id))
	if not _trips.has(id) or not _links.has(id):
		return MapPartyLinks.home_img()
	return _pose(id, minute)["img"]

#True for the states before departure (at the hall or waiting for dawn), where a kind without draws_waiting draws nothing.
static func _waits(state: int) -> bool:
	return state == MapVehicleConst.State.AT_HALL or state == MapVehicleConst.State.WAIT_DAWN

#Entry ids holding any slot, ascending.
func _slot_ids() -> Array:
	var ids: Array = _slot.keys()
	for slots: Dictionary in [_slot_back] + _slot_more:
		for id: int in slots:
			if not ids.has(id):
				ids.append(id)
	ids.sort()
	return ids

#Pool id of the kind of part seg of id; -1 when that kind holds no slot (a guest or an undrawn kind).
func _slot_at(id: int, seg: int) -> int:
	var trip: Dictionary = _trips[id]
	var kind: StringName = StringName(_part(trip, seg)["kind"])
	var kinds: Array = trip["kinds"] if trip.has("kinds") else _trip_kinds(trip)
	return int(_pool_maps(maxi(kinds.find(kind), 0))[0].get(id, -1))

#Kind of the part of id in hand at minute.
func _kind_at(id: int, minute: int) -> StringName:
	var trip: Dictionary = _trips[id]
	return StringName(_part(trip, _seg_at(trip, _legs(id), minute))["kind"])

#Earliest minute at or after minute when a posed vehicle can be moving: minute while one is on a leg or departs on
#the clock, else the next leg start; NEVER_MIN with no links, every trip done, or every party at its target with no
#return minute yet. Links without slots answer minute.
func next_move(minute: int) -> int:
	if _slot_ids().is_empty():
		return minute if link_count() > 0 else MapVehicleConst.NEVER_MIN
	var best: int = MapVehicleConst.NEVER_MIN
	for id: int in _slot_ids():
		var run: ActiveRun = (_links[id] as Dictionary)["run"] as ActiveRun
		if run.depart_minute < 0 and run.dispatched_minute < 0:
			return minute
		var t: Vector4i = _legs(id)
		var stops: Vector2i = _stops(_trips[id], t)
		if bool(_air_pose(id, minute, 0.0, t, _seg_at(_trips[id], t, minute)).get("moving", false)):
			return minute
		if minute < t.x:
			best = mini(best, t.x)
		elif minute < stops.x or (minute >= t.z and minute < stops.y):
			return minute
		elif minute < t.z and t.z < LEG_NEVER:
			best = mini(best, t.z)
	return best

#Leg minutes of entry id: depart, out end, return start, back end; a run with no depart or dispatch departs at the
#synced_min stamp of its link, else now.
#Both ends walk the field clock (Reachability.arrival_minute); return start and back end are LEG_NEVER until the link
#holds the minute the party turned for home.
func _legs(id: int) -> Vector4i:
	var link: Dictionary = _links[id]
	var run: ActiveRun = link["run"] as ActiveRun
	var trip: Dictionary = _trips[id]
	var depart: int = run.depart_minute if run.depart_minute >= 0 else run.dispatched_minute
	depart = depart if depart >= 0 else int(link.get("synced_min", -1))
	depart = depart if depart >= 0 else CampaignClock.now()
	var out_end: int = Reachability.arrival_minute(depart, int(trip["out_min"]))
	var back_start: int = int(link.get("back_start", -1))
	if back_start < 0:
		return Vector4i(depart, out_end, LEG_NEVER, LEG_NEVER)
	var ret: int = maxi(back_start, out_end)
	return Vector4i(depart, out_end, ret, Reachability.arrival_minute(ret, int(trip["back_min"])))

func _pose(id: int, minute: int, frac: float = 0.0) -> Dictionary:
	var t: Vector4i = _legs(id)
	return _pose_seg(id, minute, frac, t, _seg_at(_trips[id], t, minute))

#Pose of id at minute with leg minutes t and seg, the part in hand at minute.
func _pose_seg(id: int, minute: int, frac: float, t: Vector4i, seg: int) -> Dictionary:
	var run: ActiveRun = (_links[id] as Dictionary)["run"] as ActiveRun
	var trip: Dictionary = _trips[id]
	var depart: int = t.x
	var ret: int = t.z
	var stops: Vector2i = _stops(trip, t)
	var out_end: int = stops.x
	var back_end: int = stops.y
	var leg: int = seg
	var side: int = leg % 2
	var last: bool = leg == _last_seg(trip, side)
	var part: Dictionary = _part(trip, leg)
	var ab: Vector2i = _part_bounds(trip, side, t.x if side == 0 else t.z, t.y if side == 0 else t.w)[leg >> 1]
	var kind: StringName = StringName(part["kind"]) if minute < back_end else &""
	var prog: Vector3 = Vector3(0.0 if minute < out_end else 1.0, 0.0, 0.0)
	var state: int = MapVehicleConst.State.AT_TARGET
	if minute < depart:
		var night: bool = run.dispatched_minute >= 0 and depart > run.dispatched_minute
		state = MapVehicleConst.State.WAIT_DAWN if night else MapVehicleConst.State.AT_HALL
	elif minute < out_end:
		prog = _leg_prog(trip, leg, kind, ab.x, ab.y - ab.x, minute, frac)
		state = MapVehicleConst.State.AT_TARGET if last and prog.x >= 1.0 and prog.y <= 0.0 else MapVehicleConst.State.OUT
	elif minute >= back_end:
		state = MapVehicleConst.State.DONE
	elif minute >= ret:
		prog = _leg_prog(trip, leg, kind, ab.x, ab.y - ab.x, minute, frac)
		state = MapVehicleConst.State.DONE if last and prog.x >= 1.0 and prog.y <= 0.0 else MapVehicleConst.State.BACK
		kind = &"" if state == MapVehicleConst.State.DONE else kind
	var path: Dictionary = part["path"]
	var at: Vector3 = _along(path, prog.x, kind == &"coach")
	var rail: Dictionary = _on_rail(path, prog.x) if kind == &"train" else {}
	var out: Dictionary = {"entry_id": id, "kind": &"coach" if kind == &"train" and rail.is_empty() else kind,
			"img": Vector2(at.x, at.y), "heading": at.z, "moving": prog.y > 0.0, "state": state, "shared": 0, "camp_k": prog.z,
			"hidden": _hidden(trip, leg, kind, state, float(minute) + frac, (_links[id] as Dictionary).get("halts", {}))}
	if kind == &"airship" and path.has("alt_profile"):
		out["alt_y"] = FlightProfile.value_at(path["alt_profile"], 1.0, clampf(prog.x, 0.0, 1.0))
	if kind == &"airship" and state == MapVehicleConst.State.AT_TARGET:
		out["air_state"] = AirshipTimeline.State.HOVER
	if prog.y <= 0.0 and MapMoverKinds.night_plan(kind):
		var pw: PackedFloat32Array = path["w"]
		var only: PackedVector2Array = path.get("rail_only", PackedVector2Array())
		var held: int = _span_of(only, prog.x * pw[pw.size() - 1])
		out["rail_camp"] = held >= 0
		if held >= 0 and kind == &"foot":
			out["rail_slide"] = _rail_slide(path, only[held], prog.x)
	if kind == &"foot":
		_foot_keys(out, run, path, prog.x)
	if not rail.is_empty():
		var tip: Vector3 = rail["tip"]
		out["img"] = Vector2(tip.x, tip.y)
		out["heading"] = tip.z
		out["cars"] = rail["cars"]
		out["bogies"] = rail.get("bogies", PackedVector4Array())
	return out

#True while a foot party or coach is out of sight in a city or capital: through a night halt on a zone run of its path
#(within MapTownZone.ZONE_PX of an element, or a band stretch joining two runs), the dawn move after it and a hold at
#the leg end that move reaches, and at a target inside one until the return starts. With a stored halt list for the
#side of leg in halts (a link's "halts") the list decides the night halts in place of the zone rule (_stored_spans).
static func _hidden(trip: Dictionary, leg: int, kind: StringName, state: int, minute: float,
		halts: Dictionary = {}) -> bool:
	if not MapMoverKinds.night_plan(kind):
		return false
	var path: Dictionary = _part(trip, leg)["path"]
	var pts: PackedVector2Array = path["pts"]
	if state == MapVehicleConst.State.AT_TARGET:
		return not pts.is_empty() and MapSettlements.load_default().town_at(pts[pts.size() - 1]) >= 0
	var plan: Array = (trip.get("plans", {}) as Dictionary).get(leg, [])
	if plan.is_empty() or (state != MapVehicleConst.State.OUT and state != MapVehicleConst.State.BACK):
		return false
	if not trip.has("hide"):
		trip["hide"] = {}
	var hide: Dictionary = trip["hide"]
	if not hide.has(leg):
		var bounds: Vector2i = plan[0]
		hide[leg] = _hide_spans(plan[1], path, stored_halts(halts, leg % 2), float(bounds.x + bounds.y))
	for s: Vector2 in hide[leg] as PackedVector2Array:
		if minute >= s.x and minute < s.y:
			return true
	return false

#Minute spans (from, to) of plan q on path out of sight: each halt or yield hold holding a night minute whose path w
#lies in a zone run of the path (its "zone" spans, or HaltPlan.zone_runs when it has none) and each dawn move, from its start
#to its end; touching spans merge. A non-empty stored halt list nights gives _stored_spans up to the logic arrival
#arrive instead.
static func _hide_spans(q: PackedVector4Array, path: Dictionary, nights: Array[Dictionary] = [],
		arrive: float = INF) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var w: PackedFloat32Array = path["w"]
	if w.size() < 2 or w.size() != (path["pts"] as PackedVector2Array).size():
		return out
	if not nights.is_empty():
		return _stored_spans(q, nights, arrive)
	var total: float = w[w.size() - 1]
	var zone: PackedVector2Array = path["zone"] if path.has("zone") \
		else HaltPlan.zone_runs(MapTownZone.load_default(), path["pts"], w)[1]
	for i: int in q.size():
		var e: Vector4 = q[i]
		var hide: bool = i > 0 and HaltPlan.dawn_move(q[i - 1], e)
		if absf(e.w - e.z) <= W_EPS and e.z < total - W_SNAP and HaltPlan.night_in(e.x, e.y):
			hide = MapTownZone.in_run(zone, e.z)
		if hide:
			_add_span(out, e)
	return out

#Minute spans of plan q out of sight by the stored halt list nights ({night, town, w} per 22:00): each night halt
#holding a minute of a night whose entry names a town and the dawn move after such a halt; touching spans merge. Quads
#from the logic arrival arrive on are left out, as HaltPlan.halts_of leaves them out of the list.
static func _stored_spans(q: PackedVector4Array, nights: Array[Dictionary], arrive: float = INF) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var town: bool = false
	for i: int in q.size():
		var e: Vector4 = q[i]
		if e.x >= arrive - T_EPS:
			continue
		var hide: bool = false
		if absf(e.w - e.z) <= W_EPS and HaltPlan.night_in(e.x, e.y):
			town = _town_night(nights, e)
			hide = town
		elif i > 0 and HaltPlan.dawn_move(q[i - 1], e):
			hide = town
		if hide:
			_add_span(out, e)
	return out

#True when halt e holds a minute of a night, 22:00 to 06:00, whose entry in nights names a town.
static func _town_night(nights: Array[Dictionary], e: Vector4) -> bool:
	var rest: float = float(DAY_MIN - MapVehicleConst.NIGHT_HALT_FROM + MapVehicleConst.NIGHT_HALT_TO)
	for h: Dictionary in nights:
		var night: float = float(int(h.get("night", 0)))
		if str(h.get("town", "")) != "" and minf(e.y, night + rest) - maxf(e.x, night) > T_EPS:
			return true
	return false

#The stored halt list of side (0 out, 1 home) in halts, a link's "halts"; empty while that list is not built or holds
#no night, and the zone rule decides.
static func stored_halts(halts: Dictionary, side: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if (int(halts.get("built", 0)) & (1 << side)) != 0:
		out.assign(halts.get("back" if side == 1 else "out", []))
	return out

#Adds the minutes of quad e to spans out, merged into the last span when they touch it.
static func _add_span(out: PackedVector2Array, e: Vector4) -> void:
	if not out.is_empty() and e.x <= out[out.size() - 1].y + T_EPS:
		out[out.size() - 1] = Vector2(out[out.size() - 1].x, maxf(out[out.size() - 1].y, e.y))
	else:
		out.append(Vector2(e.x, e.y))

#Clock helpers of HaltPlan.
static func _night_at(minute: float) -> bool:
	return HaltPlan.night_at(minute)

static func _night_in(from: float, to: float) -> bool:
	return HaltPlan.night_in(from, to)

#Foot party keys on pose out at fraction f of path: members (Vector3 img x, img y, heading per merc, leader first,
#trailing at MapMoverKinds.FOOT_SPACING_PX), uids, count, leader_uid; img and heading are the leader's.
static func _foot_keys(out: Dictionary, run: ActiveRun, path: Dictionary, f: float) -> void:
	var uids: Array[int] = run.uids()
	var lead: int = run.leader_uid()
	if uids.has(lead):
		uids.erase(lead)
		uids.push_front(lead)
	var pts: PackedVector2Array = path["pts"]
	var cum: PackedFloat32Array = _cum_of(path)
	var members: PackedVector3Array = MapFormation.place(pts, cum, _px_at(path, cum, f), uids.size(),
			MapMoverKinds.FOOT_SPACING_PX)
	if not members.is_empty():
		out["img"] = Vector2(members[0].x, members[0].y)
		out["heading"] = members[0].z
	out["members"] = members
	out["uids"] = PackedInt32Array(uids)
	out["count"] = uids.size()
	out["leader_uid"] = lead if uids.has(lead) else (uids[0] if not uids.is_empty() else 0)

#Cumulative px of path pts: the cached cum when it matches, else measured.
static func _cum_of(path: Dictionary) -> PackedFloat32Array:
	var pts: PackedVector2Array = path["pts"]
	var cum: PackedFloat32Array = path.get("cum", PackedFloat32Array())
	if cum.size() == pts.size():
		return cum
	cum = PackedFloat32Array([0.0])
	for j: int in range(1, pts.size()):
		cum.append(cum[j - 1] + pts[j - 1].distance_to(pts[j]))
	return cum

#Arc length in px at fraction f of the weighted path.
static func _px_at(path: Dictionary, cum: PackedFloat32Array, f: float) -> float:
	var w: PackedFloat32Array = path["w"]
	if w.size() < 2 or cum.size() != w.size():
		return 0.0
	var goal: float = clampf(f, 0.0, 1.0) * w[w.size() - 1]
	var j: int = clampi(w.bsearch(goal, true), 1, w.size() - 1)
	var span: float = w[j] - w[j - 1]
	return lerpf(cum[j - 1], cum[j], clampf((goal - w[j - 1]) / span, 0.0, 1.0) if span > 0.0 else 1.0)

#{cars, tip} for a train trip whose fraction f falls on a rail leg, else empty: the road legs ride a coach.
#The consist centres on both stations like ambient trains (stand_km); front in [L, curve end]: cars stay on rail.
#bogies false leaves out the bogies entry.
static func _on_rail(path: Dictionary, f: float, bogies: bool = true) -> Dictionary:
	var w: PackedFloat32Array = path["w"]
	var goal: float = clampf(f, 0.0, 1.0) * w[w.size() - 1]
	for r: Dictionary in path.get("rails", []):
		var w0: float = w[int(r["ia"])]
		var w1: float = w[int(r["ib"])]
		if w1 <= w0 or goal < w0 - 1e-4 or goal > w1 + 1e-4:
			continue
		var sp: PackedVector2Array = r["pts"]
		var cum: PackedFloat32Array = r["cum"]
		var ln: float = MapTrainConsist.length_px()
		var fa: float = clampf(float(r["sa"]) + ln * 0.5, ln, cum[cum.size() - 1])
		var fb: float = clampf(float(r["sb"]) + ln * 0.5, ln, cum[cum.size() - 1])
		var s: float = lerpf(fa, fb, clampf((goal - w0) / (w1 - w0), 0.0, 1.0))
		var out: Dictionary = {"cars": MapTrainConsist.place(sp, cum, s, 1.0, Vector2.ZERO)}
		if bogies:
			out["bogies"] = MapTrainConsist.bogies(sp, cum, s, 1.0, Vector2.ZERO)
		out["tip"] = MapTrainConsist.place(sp, cum, s + MapTrainConsist.offset_px(0), 1.0, Vector2.ZERO)[0]
		return out
	return {}

#Rail leg record: the curve points only (no station chords), cumulative px, the two station projections, w indices.
static func _rail_span(sp: PackedVector2Array, a: Vector2, b: Vector2, ia: int, ib: int) -> Dictionary:
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	for j: int in range(1, sp.size()):
		cum.append(cum[j - 1] + sp[j - 1].distance_to(sp[j]))
	return {"pts": sp, "cum": cum, "sa": MapTrainConsist.near(sp, cum, a), "sb": MapTrainConsist.near(sp, cum, b),
			"ia": ia, "ib": ib}

#(fraction, moving, camp_k) at minute: a leg whose MapMoverKinds row has night_plan (coach, foot) reads its night
#plan, cached per leg until start or span change; trains halt 22:00-06:00 with the speed stretched to keep arrival;
#other kinds run linear; camp_k 1.0 off plan and 0.0 while a party holds at a disc approach.
static func _leg_prog(trip: Dictionary, leg: int, kind: StringName, start: int, span: int, minute: int,
		frac: float = 0.0) -> Vector3:
	if span <= 0:
		return Vector3(1.0, 0.0, 1.0)
	if MapMoverKinds.night_plan(kind) and trip.has("plans"):
		var path: Dictionary = _part(trip, leg)["path"]
		var w: PackedFloat32Array = path["w"]
		var c: Array = (trip["plans"] as Dictionary).get(leg, [])
		if c.is_empty() or c[0] != Vector2i(start, span):
			c = [Vector2i(start, span), HaltPlan.leg_plan(path, kind, start, span)]
			trip["plans"][leg] = c
			(trip.get("hide", {}) as Dictionary).erase(leg)
		var at: Vector3 = _plan_at(c[1], w[w.size() - 1], float(minute) + frac)
		for h: Vector3 in (trip.get("holds", {}) as Dictionary).get(leg, []):
			if float(minute) + frac >= h.x and float(minute) + frac <= h.y:
				at.z = 0.0
		return at
	var total: int = _moved(start + span) - _moved(start)
	if kind != &"train" or total <= 0:
		return Vector3(clampf((float(minute - start) + frac) / float(span), 0.0, 1.0), 1.0, 1.0)
	var day_part: int = posmod(minute, DAY_MIN)
	var awake: bool = day_part >= MapVehicleConst.NIGHT_HALT_TO and day_part < MapVehicleConst.NIGHT_HALT_FROM
	var moved: float = lerpf(float(_moved(minute)), float(_moved(minute + 1)), frac)
	var f: float = clampf((moved - float(_moved(start))) / float(total), 0.0, 1.0)
	return Vector3(f, 1.0 if awake else 0.0, 1.0)

#Non-halt minutes from minute 0 to t.
static func _moved(t: int) -> int:
	return int(HaltPlan.moved_f(float(t)))

static func _moved_f(t: float) -> float:
	return HaltPlan.moved_f(t)

static func _pace(spans: PackedVector2Array, w: float, mult: float) -> float:
	return HaltPlan.pace(spans, w, mult)

#Index of the span w lies strictly inside, clear of both ends; -1 when none holds it.
static func _span_of(spans: PackedVector2Array, w: float) -> int:
	for i: int in spans.size():
		if w > spans[i].x + W_EPS and w < spans[i].y - W_EPS:
			return i
	return -1

#Camp anchors (img x, img y, heading) of a halt at fraction f inside the rail-only span sp: every
#RAIL_SLIDE_STEP_PX (times MapCardSpec.WALKER_SCALE) of path px from the halt toward both span ends, nearer first and
#ahead first on a tie, strictly inside the span, at most RAIL_SLIDE_MAX of them; the halt point is left out.
static func _rail_slide(path: Dictionary, sp: Vector2, f: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var w: PackedFloat32Array = path["w"]
	var cum: PackedFloat32Array = _cum_of(path)
	var total: float = w[w.size() - 1] if not w.is_empty() else 0.0
	if total <= 0.0 or cum.size() != w.size():
		return out
	var step: float = RAIL_SLIDE_STEP_PX * MapCardSpec.WALKER_SCALE
	var s0: float = _px_at(path, cum, f)
	var lo: float = _px_at(path, cum, sp.x / total)
	var hi: float = _px_at(path, cum, sp.y / total)
	var k: int = 1
	while s0 + step * k < hi or s0 - step * k > lo:
		for d: float in [step * k, -step * k]:
			if s0 + d < hi and s0 + d > lo:
				out.append(_along(path, _px_w(cum, w, s0 + d) / total))
				if out.size() >= RAIL_SLIDE_MAX:
					return out
		k += 1
	return out

#Vector3(fraction, moving, camp_k) at minute; camp_k ramps over CAMP_PULL_MIN at both ends of a night halt.
static func _plan_at(q: PackedVector4Array, total: float, minute: float) -> Vector3:
	if q.is_empty() or total <= 0.0:
		return Vector3(1.0, 0.0, 0.0)
	var e: Vector4 = q[clampi(q.bsearch(Vector4(minute, INF, INF, INF), true) - 1, 0, q.size() - 1)]
	if e.z != e.w:
		var g: float = clampf((minute - e.x) / maxf(e.y - e.x, 0.001), 0.0, 1.0)
		return Vector3(lerpf(e.z, e.w, g) / total, 1.0 if minute >= e.x and minute < e.y else 0.0, 0.0)
	var ck: float = clampf(minf(minute - e.x, e.y - minute) / CAMP_PULL_MIN, 0.0, 1.0)
	return Vector3(e.z / total, 0.0, 0.0 if e.z >= total - 0.0001 else ck)

func _make_trip(link: Dictionary, key: String) -> Dictionary:
	var job: Dictionary = trip_job(link)
	while trip_step(job):
		pass
	return _trip_of(job, key)

#Work list of the trip of link for trip_step: the route measure and dressing of each side without legs whose bit is set
#in sides (1 out, 2 back), then one chain part per leg of each side with legs. A side without legs left out keeps an
#unrouted path, so the trip does not draw it. The trip leaves from the link's start_img (the home point without one) and
#its leg home ends at the link's home_img (start_img without one).
static func trip_job(link: Dictionary, sides: int = 3) -> Dictionary:
	var steps: Array[Vector2i] = []
	var home: Vector2 = link.get("start_img", MapPartyLinks.home_img())
	var end: Vector2 = link.get("home_img", home)
	var target: Vector2 = link.get("target_img", home)
	var paths: Array = [{}, {}]
	for side: int in 2:
		var legs: Array = link.get("back_legs" if side == 1 else "out_legs", [])
		if legs.is_empty() and (sides & (1 << side)) != 0:
			steps.append_array([Vector2i(side, -2), Vector2i(side, -1)])
		elif legs.is_empty():
			var unrouted: Dictionary = RouteMeasure.make_result(false, "unrouted", [] as Array[Dictionary])
			paths[side] = _path_of(unrouted, target if side == 1 else home, end if side == 1 else target)
		for i: int in legs.size():
			steps.append(Vector2i(side, i))
	return {"link": link, "home": home, "end": end, "steps": steps, "at": 0, "paths": paths, "parts": [[], []]}

#Route measures of the sides without legs (out_route, back_route) and the stamp they were measured under, as
#measured_routes gives them; trip_step reads a carried route in place of a measure while route_fresh holds.
const ROUTE_KEYS: Array[String] = ["out_route", "back_route", "route_stamp"]

#Set once per process without drawing from the global random stream; a stamp of another process is checked only on
#the values that outlast a process.
static var _route_session: int = hash([OS.get_process_id(), Time.get_unix_time_from_system(), Time.get_ticks_usec()])

#[session, wall gate bits, hall revision, route patch revisions, hall point hash] of the routes measured now.
static func route_stamp() -> Array:
	return [_route_session, MapWallGates.bits(), GuildHallState.revision(), RouteMeasure.revisions(),
		hash([GuildHallState.is_placed(), GuildHallState.origin()])]

#True when the gate bits and the hall point of stamp equal those now and, for a stamp of this process, the hall and
#route patch revisions do as well.
static func route_fresh(stamp: Array) -> bool:
	var now: Array = route_stamp()
	if stamp.size() != now.size() or stamp[1] != now[1] or stamp[4] != now[4]:
		return false
	return stamp[0] != now[0] or (stamp[2] == now[2] and stamp[3] == now[3])

#Route measures of the sides of link without legs, as the measure step of trip_step makes them, under out_route and
#back_route with route_stamp; empty when both sides hold legs.
static func measured_routes(link: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var home: Vector2 = link.get("start_img", MapPartyLinks.home_img())
	var end: Vector2 = link.get("home_img", home)
	var target: Vector2 = link.get("target_img", home)
	var exempt: bool = bool(link.get("foot_exempt", false))
	for side: int in 2:
		if not (link.get("back_legs" if side == 1 else "out_legs", []) as Array).is_empty():
			continue
		var mode: String = str(link.get("return_mode", "foot") if side == 1 else link.get("mode", ""))
		out[ROUTE_KEYS[side]] = RouteMeasure.measure(target if side == 1 else home, end if side == 1 else target, mode,
			exempt).duplicate(true)
	if not out.is_empty():
		out[ROUTE_KEYS[2]] = route_stamp()
	return out

#The carried route of side of link when it holds legs and its stamp is fresh; empty otherwise.
static func carried_route(link: Dictionary, side: int) -> Dictionary:
	var route: Variant = link.get(ROUTE_KEYS[side], null)
	if not (route is Dictionary) or not (route as Dictionary).has("legs"):
		return {}
	var stamp: Variant = link.get(ROUTE_KEYS[2], [])
	return route if stamp is Array and route_fresh(stamp) else {}

#Runs the next step of job: a route measure (-2), a dressing (-1) or a chain part (leg index) of a side; false once
#every step has run. Each step is one bounded piece of work a caller may put a frame between. The measure step takes
#the carried route of the side when the link holds a fresh one.
static func trip_step(job: Dictionary) -> bool:
	var steps: Array[Vector2i] = job["steps"]
	var at: int = int(job["at"])
	if at >= steps.size():
		return false
	job["at"] = at + 1
	var st: Vector2i = steps[at]
	var link: Dictionary = job["link"]
	var home: Vector2 = job["home"]
	var target: Vector2 = link.get("target_img", home)
	var mode: String = str(link.get("return_mode", "foot") if st.x == 1 else link.get("mode", ""))
	var legs: Array = link.get("back_legs" if st.x == 1 else "out_legs", [])
	if st.y == -2:
		var from: Vector2 = target if st.x == 1 else home
		var to: Vector2 = job["end"] if st.x == 1 else target
		var carried: Dictionary = carried_route(link, st.x)
		job["paths"][st.x] = _path_of(carried, from, to) if not carried.is_empty() else _path(from, to, mode,
			bool(link.get("foot_exempt", false)))
	elif st.y == -1:
		_dress(job["paths"][st.x], MapPartyLinks.kind_of(mode))
	else:
		(job["parts"][st.x] as Array).append(_chain_part(legs[st.y]))
	return at + 1 < steps.size()

#Trip of a finished job under key.
static func _trip_of(job: Dictionary, key: String) -> Dictionary:
	var link: Dictionary = job["link"]
	var mode: String = str(link.get("mode", ""))
	var back_mode: String = str(link.get("return_mode", "foot"))
	var out_legs: Array = link.get("out_legs", [])
	var back_legs: Array = link.get("back_legs", [])
	var out_path: Dictionary = job["paths"][0] if out_legs.is_empty() else _chain_sum(out_legs)
	var back_path: Dictionary = job["paths"][1] if back_legs.is_empty() else _chain_sum(back_legs)
	var placed: bool = bool(link.get("placed", false)) and bool(out_path["ok"])
	var travel: int = int(link.get("travel_min", -1))
	var travel_back: int = int(link.get("back_min", -1))
	travel_back = travel_back if travel_back > 0 else travel
	var drawn_back: bool = placed and bool(back_path["ok"])
	var parts: Array = [_drawn_parts(job["parts"][0], placed), _drawn_parts(job["parts"][1], drawn_back)]
	var kinds: Array[StringName] = [MapPartyLinks.kind_of(mode), MapPartyLinks.kind_of(back_mode)]
	for side: int in 2:
		if not (parts[side] as Array).is_empty():
			kinds[side] = StringName(parts[side][0]["kind"])
	var trip: Dictionary = {"key": key, "out": out_path, "back": back_path, "plans": {}, "parts": parts,
			"out_min": travel if travel > 0 else int(out_path["minutes"]),
			"back_min": travel_back if travel_back > 0 else int(back_path["minutes"]),
			"kind_out": kinds[0] if placed else &"",
			"kind_back": kinds[1] if drawn_back else &""}
	trip["kinds"] = _trip_kinds(trip)
	return trip

#No-stop spans of path p for a mover of kind, its claim and point passes and its city approach and zone spans for a
#foot or coach, and the flight heights of an airship path.
static func _dress(p: Dictionary, kind: StringName) -> void:
	var clear: float = MapMoverKinds.clear_px(kind)
	if kind == &"foot":
		p["no_stop"] = _no_stop_discs(p, p["flags"], MapBridgeClaims.stop_discs(spans(), points(), zones(), clear,
				MapSpace.map_to_img(Vector2.ZERO)), clear, MapData.baked_image(&"rail_mask"))
	else:
		p["no_stop"] = _no_stop(p, p["flags"], zones(), clear)
	if kind == &"foot" or kind == &"coach":
		p["claim_ps"] = MapBridgeClaims.passes(p, p["cum"], _claim_discs(), clear)
		p["point_ps"] = MapBridgeClaims.passes(p, p["cum"], _point_discs(), clear)
		var runs: Array[PackedVector2Array] = HaltPlan.zone_runs(MapTownZone.load_default(), p["pts"], p["w"])
		p["approach"] = runs[0]
		p["zone"] = runs[1]
	if kind == &"airship" and bool(p["ok"]):
		p["alt_profile"] = _air_profile(p)

#The part of one chain leg: {kind, path, minutes}, the path dressed for the kind of the leg's rate_key.
static func _chain_part(leg: Dictionary) -> Dictionary:
	var kind: StringName = MapMoverKinds.kind_of(str(leg["rate_key"]))
	var path: Dictionary = _chain_path([leg], leg["from_img"], leg["to_img"])
	_dress(path, kind)
	return {"kind": kind, "path": path, "minutes": int(leg["minutes"])}

#The chain parts of a side as drawn: kind empty on each when the side is not drawn.
static func _drawn_parts(parts: Array, drawn: bool) -> Array:
	if not drawn:
		for part: Dictionary in parts:
			part["kind"] = &""
	return parts

#Builds the trip of link from a finished trip_job, so a rebuild with link keeps it and only plans it. The job must be
#routed for every side the instance draws: a side the job left out keeps its unrouted path in the stored trip.
func take_trip(link: Dictionary, job: Dictionary) -> void:
	_trips[int(link.get("entry_id", -1))] = _trip_of(job, _trip_key(link))

#Flight heights along an airship path (FlightProfile) from the home stop at its start to the target stop at its end.
static func _air_profile(path: Dictionary) -> PackedFloat32Array:
	var pts: PackedVector2Array = path["pts"]
	var length: float = 0.0
	for j: int in range(1, pts.size()):
		length += pts[j - 1].distance_to(pts[j])
	return FlightProfile.profile(pts, PackedFloat32Array([0.0, length]), MapData.level_bytes(), MapConst.BLOCKS_X,
		float(MapConst.BLOCK_PX), MapSpace.ground_y_lut(), MapVehicleConst.air_rules(), false)["alt"]

#{pts (image px), w (cumulative leg minutes per point, px when every leg is 0 min), minutes, ok, rails}; exempt picks the
#foot class.
static func _path(from_img: Vector2, to_img: Vector2, mode: String, exempt: bool = false) -> Dictionary:
	return _path_of(RouteMeasure.measure(from_img, to_img, mode, exempt), from_img, to_img)

#{ok, minutes} of a chain side: ok when legs is not empty, minutes summed over the legs; each part holds its own path.
static func _chain_sum(legs: Array) -> Dictionary:
	var minutes: int = 0
	for leg: Dictionary in legs:
		minutes += int(leg["minutes"])
	return {"ok": not legs.is_empty(), "minutes": minutes}

#_path over given chain legs (no route measure); ok when legs is not empty.
static func _chain_path(legs: Array, from_img: Vector2, to_img: Vector2) -> Dictionary:
	var minutes: int = 0
	for leg: Dictionary in legs:
		minutes += int(leg["minutes"])
	var path: Dictionary = _path_of({"legs": legs, "minutes": minutes, "ok": not legs.is_empty()}, from_img, to_img)
	path["cum"] = _cum_of(path)
	return path

#_path of a route result res {legs, minutes, ok}.
static func _path_of(res: Dictionary, from_img: Vector2, to_img: Vector2) -> Dictionary:
	var pts: PackedVector2Array = PackedVector2Array([from_img])
	var w: PackedFloat32Array = PackedFloat32Array([0.0])
	var net: RouteNetwork = MapData.routes()
	var rails: Array[Dictionary] = []
	var flags: PackedByteArray = PackedByteArray()
	for leg: Dictionary in res.get("legs", []):
		var sf: PackedByteArray = PackedByteArray()
		var seg: PackedVector2Array = _leg_points(net, leg, sf)
		var ia: int = pts.size() - 1
		var leg_w: Variant = leg.get("w", null)
		_append(pts, w, seg, float(leg["minutes"]), sf, flags,
				leg_w if leg_w is PackedFloat32Array else PackedFloat32Array())
		if StringName(leg["mode"]) == &"rail" and seg.size() > 3:
			rails.append(_rail_span(seg.slice(1, seg.size() - 1), leg["from_img"], leg["to_img"], ia, pts.size() - 1))
	_append(pts, w, PackedVector2Array([pts[pts.size() - 1], to_img]), 0.0, PackedByteArray(), flags)
	if w[w.size() - 1] <= 0.0:
		for j: int in range(1, pts.size()):
			w[j] = w[j - 1] + pts[j - 1].distance_to(pts[j])
	return {"pts": pts, "w": w, "minutes": int(res.get("minutes", 0)), "ok": bool(res.get("ok", false)), "rails": rails,
			"flags": flags}

#Road and rail legs follow the network edges, rail through the junction curves; off and air legs are straight.
#A leg that carries its own pts (a searched walk) returns them. sf gets 1 per bridge segment, else 0.
static func _leg_points(net: RouteNetwork, leg: Dictionary, sf: PackedByteArray = PackedByteArray()) -> PackedVector2Array:
	var own_v: Variant = leg.get("pts", null)
	var own: PackedVector2Array = own_v if own_v is PackedVector2Array else PackedVector2Array()
	if own.size() >= 2:
		for j: int in own.size() - 1:
			sf.append(0)
		return own
	var a: Vector2 = leg["from_img"]
	var b: Vector2 = leg["to_img"]
	var leg_mode: StringName = StringName(leg["mode"])
	var na: int = int(leg["from_node"])
	var nb: int = int(leg["to_node"])
	var path: RoutePath = null
	if net != null and na >= 0 and nb >= 0 and (leg_mode == &"road" or leg_mode == &"rail"):
		path = net.route(na, nb, RouteEdge.MODE_TRAIN if leg_mode == &"rail" else RouteEdge.mode_of(str(leg["rate_key"])))
	if path == null or path.is_empty():
		sf.append(0)
		return PackedVector2Array([a, b])
	var out: PackedVector2Array = PackedVector2Array([a])
	var cur: int = na
	for e_id: int in path.edge_ids:
		var e: RouteEdge = net.edge(e_id)
		if e == null or e.curve == null:
			continue
		var n: int = e.curve.point_count
		var flip: bool = cur == e.b and e.a != e.b
		for j: int in n:
			var p: Vector3 = e.curve.get_point_position(n - 1 - j if flip else j)
			out.append(MapSpace.map_to_img(Vector2(p.x, p.z)))
			sf.append(1 if j > 0 and e.bridge_id >= 0 else 0)
		cur = e.a if flip else e.b
	if leg_mode == &"rail":
		out = MapRailJunctions.splice(out, MapRailJunctions.load(), Vector2.ZERO, sf)
	out.append(b)
	sf.append(0)
	return out

#Appends seg after pts, minutes spread over its px, or over seg_w (cumulative cost per seg point) when it matches seg
#and ends above 0; a point within 0.01 px of the last is skipped, ORing its flag.
static func _append(pts: PackedVector2Array, w: PackedFloat32Array, seg: PackedVector2Array, minutes: float,
		seg_flags: PackedByteArray = PackedByteArray(), flags: PackedByteArray = PackedByteArray(),
		seg_w: PackedFloat32Array = PackedFloat32Array()) -> void:
	var total: float = 0.0
	for j: int in range(1, seg.size()):
		total += seg[j - 1].distance_to(seg[j])
	var costed: bool = not seg_w.is_empty() and seg_w.size() == seg.size() and seg_w[seg_w.size() - 1] > 0.0
	var base: float = w[w.size() - 1]
	var run_px: float = 0.0
	for j: int in seg.size():
		if j > 0:
			run_px += seg[j - 1].distance_to(seg[j])
		var fl: int = seg_flags[j - 1] if j > 0 and j <= seg_flags.size() else 0
		if seg[j].distance_to(pts[pts.size() - 1]) < 0.01:
			if not flags.is_empty():
				flags[flags.size() - 1] |= fl
			continue
		pts.append(seg[j])
		if costed:
			w.append(base + minutes * seg_w[j] / seg_w[seg_w.size() - 1])
		else:
			w.append(base + (minutes * run_px / total if total > 0.0 else minutes))
		flags.append(fl)

#Merged no-stop spans in w units: flagged bridge segments padded clear px (the mover kind's clear_px) along the path,
#and the chords of BRIDGE and CROSSING discs widened by that clearance, so a halted rig on a curve stays clear of the disc.
static func _no_stop(path: Dictionary, flags: PackedByteArray, z: MapVehicleZones,
		clear: float = MapVehicleConst.CAMP_CLEAR_PX) -> PackedVector2Array:
	var discs: PackedVector3Array = PackedVector3Array()
	if z != null:
		discs = z.stop_discs(clear, MapSpace.map_to_img(Vector2.ZERO))
	return _no_stop_discs(path, flags, discs, clear)

#_no_stop over discs given in image px, each already widened by clear. With a rail mask (2 px cells), each run of the
#path over rail bed is a span padded by clear too; path rail_only holds the merged spans made of rail runs alone.
static func _no_stop_discs(path: Dictionary, flags: PackedByteArray, discs: PackedVector3Array,
		clear: float, rail: Image = null) -> PackedVector2Array:
	var pts: PackedVector2Array = path["pts"]
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	var iv: Array[Vector3] = []
	for j: int in range(1, pts.size()):
		cum.append(cum[j - 1] + pts[j - 1].distance_to(pts[j]))
		if j - 1 < flags.size() and flags[j - 1] != 0:
			iv.append(Vector3(cum[j - 1] - clear, cum[j] + clear, 0.0))
	for v: Vector2 in MapVehicleZones.disc_intervals(pts, cum, discs):
		iv.append(Vector3(v.x, v.y, 0.0))
	for v: Vector2 in _rail_runs(pts, cum, rail):
		iv.append(Vector3(v.x - clear, v.y + clear, 1.0))
	iv.sort()
	path["cum"] = cum
	var m: PackedVector2Array = PackedVector2Array()
	var only: Array[bool] = []
	for v: Vector3 in iv:
		var a: float = _px_w(cum, path["w"], v.x)
		var b: float = _px_w(cum, path["w"], v.y)
		if not m.is_empty() and a <= m[m.size() - 1].y:
			m[m.size() - 1] = Vector2(m[m.size() - 1].x, maxf(m[m.size() - 1].y, b))
			only[only.size() - 1] = only[only.size() - 1] and v.z > 0.0
		else:
			m.append(Vector2(a, b))
			only.append(v.z > 0.0)
	var rail_only: PackedVector2Array = PackedVector2Array()
	for i: int in m.size():
		if only[i]:
			rail_only.append(m[i])
	path["rail_only"] = rail_only
	return m

#Runs (cum from, cum to) of path pts over rail bed cells of the rail mask, sampled every RAIL_STEP_PX image px.
static func _rail_runs(pts: PackedVector2Array, cum: PackedFloat32Array, rail: Image) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if rail == null or pts.size() < 2:
		return out
	var run: Vector2 = Vector2(-1.0, -1.0)
	for j: int in range(1, pts.size()):
		var n: int = maxi(ceili((cum[j] - cum[j - 1]) / RAIL_STEP_PX), 1)
		for k: int in range(0 if j == 1 else 1, n + 1):
			var g: float = float(k) / float(n)
			var on: bool = MapPicker.sample(rail, pts[j - 1].lerp(pts[j], g)) == WalkGround.RAIL_BED
			var s: float = lerpf(cum[j - 1], cum[j], g)
			if on:
				run = Vector2(s if run.x < 0.0 else run.x, s)
			elif run.x >= 0.0:
				out.append(run)
				run = Vector2(-1.0, -1.0)
	if run.x >= 0.0:
		out.append(run)
	return out

static func _px_w(cum: PackedFloat32Array, w: PackedFloat32Array, s: float) -> float:
	var j: int = clampi(cum.bsearch(s, true), 1, mini(cum.size(), w.size()) - 1)
	var span: float = cum[j] - cum[j - 1]
	return lerpf(w[j - 1], w[j], clampf((s - cum[j - 1]) / span, 0.0, 1.0) if span > 0.0 else 1.0)

#x, y = image px at fraction f of the weighted path, z = heading in radians; chord takes the heading from the point
#COACH_BACK px behind along the path cum (_no_stop) (tangent under 1 px), as MapVehicleTimetable.pose_at does.
static func _along(path: Dictionary, f: float, chord: bool = false) -> Vector3:
	var pts: PackedVector2Array = path["pts"]
	var w: PackedFloat32Array = path["w"]
	if pts.size() < 2:
		return Vector3(pts[0].x, pts[0].y, 0.0) if not pts.is_empty() else Vector3.ZERO
	var goal: float = clampf(f, 0.0, 1.0) * w[w.size() - 1]
	var j: int = clampi(w.bsearch(goal, true), 1, pts.size() - 1)
	var span: float = w[j] - w[j - 1]
	var g: float = clampf((goal - w[j - 1]) / span, 0.0, 1.0) if span > 0.0 else 1.0
	var p: Vector2 = pts[j - 1].lerp(pts[j], g)
	var t: Vector2 = pts[j] - pts[j - 1]
	var cum: PackedFloat32Array = path.get("cum", PackedFloat32Array())
	var s: float = maxf(lerpf(cum[j - 1], cum[j], g) - MapCoachTow.COACH_BACK, 0.0) if chord and cum.size() == pts.size() else -1.0
	var k: int = clampi(cum.bsearch(s, true), 1, pts.size() - 1)
	var u: float = clampf((s - cum[k - 1]) / maxf(cum[k] - cum[k - 1], 0.0001), 0.0, 1.0) if s >= 0.0 else 0.0
	var back: Vector2 = pts[k - 1].lerp(pts[k], u) if s >= 0.0 else p
	return Vector3(p.x, p.y, (p - back).angle() if p.distance_to(back) >= 1.0 else atan2(t.y, t.x))

#Keeps the pool ids of runs still present, gives new runs the lowest free id of each kind they draw, else the
#nearest-target host of that kind. The kinds of a trip claim in order of first use, run by run in order.
func _assign(order: Array[int]) -> void:
	var kinds: Dictionary = {}
	var depth: int = 2
	for id: int in order:
		kinds[id] = _kinds(id)
		depth = maxi(depth, (kinds[id] as Array).size())
	var keep: Array[Dictionary] = []
	for pos: int in depth:
		var slots: Dictionary = _pool_maps(pos)[0]
		var kept: Dictionary = {}
		for id: int in order:
			var ks: Array = kinds[id]
			if pos < ks.size() and slots.has(id) and _pool_kind(int(slots[id])) == ks[pos]:
				kept[id] = slots[id]
		keep.append(kept)
	_slot = keep[0]
	_slot_back = keep[1]
	_slot_more.clear()
	_host_more.clear()
	for pos: int in range(2, depth):
		_slot_more.append(keep[pos])
		_host_more.append({})
	_host.clear()
	_host_back.clear()
	_shared.clear()
	for id: int in order:
		var ks: Array = kinds[id]
		for pos: int in ks.size():
			var maps: Array[Dictionary] = _pool_maps(pos)
			_claim(id, ks[pos], maps[0], maps[1])

#[slots, hosts] of the pos-th kind of a trip: _slot and _host, then _slot_back and _host_back, then _slot_more.
func _pool_maps(pos: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = [_slot, _host]
	if pos == 1:
		out = [_slot_back, _host_back]
	elif pos > 1:
		while _slot_more.size() < pos - 1:
			_slot_more.append({})
			_host_more.append({})
		out = [_slot_more[pos - 2], _host_more[pos - 2]]
	return out

#Distinct drawn kinds of the trip of id in order of first use over its parts out, then back; stored on a built trip.
func _kinds(id: int) -> Array[StringName]:
	var out: Array[StringName] = []
	var trip: Dictionary = _trips.get(id, {})
	if trip.has("kinds"):
		out.assign(trip["kinds"])
		return out
	return _trip_kinds(trip)

static func _trip_kinds(trip: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	if trip.is_empty():
		return out
	for leg: int in _segs(trip):
		var kind: StringName = StringName(_part(trip, leg)["kind"])
		if kind != &"" and not out.has(kind):
			out.append(kind)
	return out

#True when any slot map holds pool id slot_id.
func _taken(slot_id: int) -> bool:
	for slots: Dictionary in [_slot, _slot_back] + _slot_more:
		if slots.values().has(slot_id):
			return true
	return false

#Gives id a slot of kind in slots (lowest free pool id), else records the nearest host in hosts; a chained trip with
#no host in slots takes the nearest host of that kind in any slot map.
func _claim(id: int, kind: StringName, slots: Dictionary, hosts: Dictionary) -> void:
	if slots.has(id) or kind == &"":
		return
	var slot_id: int = _pool_lo(kind)
	var hi: int = _pool_lo(kind) + _pool_cap(kind)
	while slot_id < hi and _taken(slot_id):
		slot_id += 1
	if slot_id < hi:
		slots[id] = slot_id
		return
	var from: Dictionary = slots
	var host: int = _nearest_host(id, kind, from)
	var pos: int = 0
	var chained: bool = not _parts(_trips[id], 0).is_empty() or not _parts(_trips[id], 1).is_empty()
	while host < 0 and chained and pos < 2 + _slot_more.size():
		from = _pool_maps(pos)[0]
		host = _nearest_host(id, kind, from)
		pos += 1
	if host >= 0:
		hosts[id] = host
		var pool_id: int = int(from[host])
		_shared[pool_id] = int(_shared.get(pool_id, 0)) + 1

#Nearest entry by target that holds a slot in slots (any slot map) whose pool kind is kind, -1 when none does.
func _nearest_host(id: int, kind: StringName, slots: Dictionary) -> int:
	var at: Vector2 = (_links[id] as Dictionary).get("target_img", Vector2.ZERO)
	var best: int = -1
	var best_d: float = INF
	for other: int in slots:
		var d: float = at.distance_squared_to((_links[other] as Dictionary).get("target_img", Vector2.ZERO))
		if _pool_kind(int(slots[other])) == kind and (d < best_d or (d == best_d and other < best)):
			best_d = d
			best = other
	return best

static func _pool_kind(pool_id: int) -> StringName:
	return MapMoverKinds.pool_kind(pool_id)

#First pool id of kind.
static func _pool_lo(kind: StringName) -> int:
	return MapMoverKinds.pool_lo(kind)

static func _pool_cap(kind: StringName) -> int:
	return MapMoverKinds.pool_cap(kind)
