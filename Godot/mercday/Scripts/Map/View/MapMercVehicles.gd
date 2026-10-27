class_name MapMercVehicles extends RefCounted
#Merc party vehicles: per link the out and back route polylines in image px and the pose at a campaign minute.
#Pool ids: coaches 0..MERC_COACH_CAP-1, trains after them; overflow rides with the nearest target (shared += 1).

const DAY_MIN: int = 1440
const CAMP_PULL_MIN: float = 15.0
const CAMP_CLEAR_PX: float = 19.0

static var _zones: MapVehicleZones = null
static var _zones_read: bool = false
var _links: Dictionary = {}   #entry_id -> link
var _trips: Dictionary = {}   #entry_id -> {key, out, back, out_min, back_min, kind_out, kind_back}
var _slot: Dictionary = {}    #entry_id -> pool id, hosts only
var _host: Dictionary = {}    #entry_id -> host entry_id, overflow only
var _shared: Dictionary = {}  #host entry_id -> guest count
var _last_minute: int = -1

func rebuild(links: Array[Dictionary]) -> void:
	var fresh: Dictionary = {}
	var trips: Dictionary = {}
	var order: Array[int] = []
	for link: Dictionary in links:
		var id: int = int(link.get("entry_id", -1))
		if id < 0 or fresh.has(id) or not (link.get("run", null) is ActiveRun):
			continue
		fresh[id] = link
		order.append(id)
		var key: String = "%s|%s|%s|%s|%d" % [link.get("target_img", Vector2.ZERO), link.get("mode", ""),
				link.get("return_mode", ""), link.get("placed", false), int(link.get("travel_min", -1))]
		trips[id] = _trips[id] if str((_trips.get(id, {}) as Dictionary).get("key", "")) == key else _make_trip(link, key)
	_trips = trips
	_links = fresh
	_assign(order)

func link_count() -> int:
	return _links.size()

#Baked wait zones read once (null when unbaked: then only bridge edges make no-stop spans).
static func zones() -> MapVehicleZones:
	if not _zones_read:
		_zones = MapVehicleZones.load_default()
		_zones_read = true
	return _zones

#Drawn vehicles only: {entry_id, kind, img, heading, moving, state, shared, id}; DONE and undrawn modes are left out.
func pose_at(minute: int) -> Array[Dictionary]:
	_last_minute = minute
	var out: Array[Dictionary] = []
	var ids: Array = _slot.keys()
	ids.sort()
	for id: int in ids:
		var p: Dictionary = _pose(id, minute)
		if StringName(p["kind"]) == &"":
			continue
		p["id"] = int(_slot[id])
		p["shared"] = int(_shared.get(id, 0))
		out.append(p)
	return out

#Where the party of entry_id is at the last posed minute (else now); a shared run reads its host; absent = home.
func img_of(entry_id: int) -> Vector2:
	var id: int = int(_host.get(entry_id, entry_id))
	if not _trips.has(id) or not _links.has(id):
		return MapPartyLinks.home_img()
	return _pose(id, _last_minute if _last_minute >= 0 else CampaignClock.now())["img"]

func _pose(id: int, minute: int) -> Dictionary:
	var run: ActiveRun = (_links[id] as Dictionary)["run"] as ActiveRun
	var trip: Dictionary = _trips[id]
	var depart: int = run.depart_minute if run.depart_minute >= 0 else run.dispatched_minute
	depart = depart if depart >= 0 else CampaignClock.now()
	var out_end: int = depart + int(trip["out_min"])
	var back_end: int = maxi(run.return_minute(), out_end)
	var ret: int = maxi(back_end - int(trip["back_min"]), out_end)
	var kind: StringName = StringName(trip["kind_out"] if minute < ret else trip["kind_back"]) if minute < back_end else &""
	var prog: Vector3 = Vector3(0.0 if minute < out_end else 1.0, 0.0, 0.0)
	var state: int = MapVehicleConst.State.AT_TARGET
	if minute < depart:
		var night: bool = run.dispatched_minute >= 0 and depart > run.dispatched_minute
		state = MapVehicleConst.State.WAIT_DAWN if night else MapVehicleConst.State.AT_HALL
	elif minute < out_end:
		state = MapVehicleConst.State.OUT
		prog = _leg_prog(trip, 0, kind, depart, out_end - depart, minute)
	elif minute >= back_end:
		state = MapVehicleConst.State.DONE
	elif minute >= ret:
		state = MapVehicleConst.State.BACK
		prog = _leg_prog(trip, 1, kind, ret, back_end - ret, minute)
	var path: Dictionary = trip["out"] if minute < ret else trip["back"]
	var at: Vector3 = _along(path, prog.x, kind == &"coach")
	var rail: Dictionary = _on_rail(path, prog.x) if kind == &"train" else {}
	var out: Dictionary = {"entry_id": id, "kind": &"coach" if kind == &"train" and rail.is_empty() else kind,
			"img": Vector2(at.x, at.y), "heading": at.z, "moving": prog.y > 0.0, "state": state, "shared": 0, "camp_k": prog.z}
	if not rail.is_empty():
		var tip: Vector3 = rail["tip"]
		out["img"] = Vector2(tip.x, tip.y)
		out["heading"] = tip.z
		out["cars"] = rail["cars"]
		out["bogies"] = rail.get("bogies", PackedVector4Array())
	return out

#{cars, tip} for a train trip whose fraction f falls on a rail leg, else empty: the road legs ride a coach.
#The consist centres on both stations like ambient trains (stand_km); front in [L, curve end]: cars stay on rail.
static func _on_rail(path: Dictionary, f: float) -> Dictionary:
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
		return {"cars": MapTrainConsist.place(sp, cum, s, 1.0, Vector2.ZERO),
				"bogies": MapTrainConsist.bogies(sp, cum, s, 1.0, Vector2.ZERO),
				"tip": MapTrainConsist.place(sp, cum, s + MapTrainConsist.offset_px(0), 1.0, Vector2.ZERO)[0]}
	return {}

#Rail leg record: the curve points only (no station chords), cumulative px, the two station projections, w indices.
static func _rail_span(sp: PackedVector2Array, a: Vector2, b: Vector2, ia: int, ib: int) -> Dictionary:
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	for j: int in range(1, sp.size()):
		cum.append(cum[j - 1] + sp[j - 1].distance_to(sp[j]))
	return {"pts": sp, "cum": cum, "sa": MapTrainConsist.near(sp, cum, a), "sb": MapTrainConsist.near(sp, cum, b),
			"ia": ia, "ib": ib}

#(fraction, moving, camp_k) at minute: a coach leg reads its night plan, cached per leg until start or span
#change; trains halt 22:00-06:00 with the speed stretched to keep arrival; other kinds run linear; camp_k 1.0 off plan.
static func _leg_prog(trip: Dictionary, leg: int, kind: StringName, start: int, span: int, minute: int) -> Vector3:
	if span <= 0:
		return Vector3(1.0, 0.0, 1.0)
	if kind == &"coach" and trip.has("plans"):
		var path: Dictionary = trip["back" if leg == 1 else "out"]
		var w: PackedFloat32Array = path["w"]
		var c: Array = (trip["plans"] as Dictionary).get(leg, [])
		if c.is_empty() or c[0] != Vector2i(start, span):
			c = [Vector2i(start, span), _night_plan(w[w.size() - 1], path.get("no_stop", PackedVector2Array()), start, span)]
			trip["plans"][leg] = c
		return _plan_at(c[1], w[w.size() - 1], minute)
	var total: int = _moved(start + span) - _moved(start)
	if kind != &"train" or total <= 0:
		return Vector3(clampf(float(minute - start) / float(span), 0.0, 1.0), 1.0, 1.0)
	var day_part: int = posmod(minute, DAY_MIN)
	var awake: bool = day_part >= MapVehicleConst.NIGHT_HALT_TO and day_part < MapVehicleConst.NIGHT_HALT_FROM
	var f: float = clampf(float(_moved(minute) - _moved(start)) / float(total), 0.0, 1.0)
	return Vector3(f, 1.0 if awake else 0.0, 1.0)

#Non-halt minutes from minute 0 to t.
static func _moved(t: int) -> int:
	var day: int = floori(float(t) / float(DAY_MIN))
	var awake: int = MapVehicleConst.NIGHT_HALT_FROM - MapVehicleConst.NIGHT_HALT_TO
	return day * awake + clampi(t - day * DAY_MIN - MapVehicleConst.NIGHT_HALT_TO, 0, awake)

#Quads (t0, t1, w0, w1) in minutes and path w; w0 == w1 halts. A halt (or a night start) inside a no-stop span moves on
#to the span end, or before the span when that end comes after end_t; no halt that night past wake.
static func _night_plan(total: float, no_stop: PackedVector2Array, start: int, span: int) -> PackedVector4Array:
	var q: PackedVector4Array = PackedVector4Array()
	var end_t: int = start + span
	var t: int = start
	var w: float = 0.0
	while t < end_t and w < total:
		var dp: int = posmod(t, DAY_MIN)
		var v: float = (total - w) / float(maxi(_moved(end_t) - _moved(t), 1))
		var halt: int = t + maxi(MapVehicleConst.NIGHT_HALT_FROM - dp, 0) * int(dp >= MapVehicleConst.NIGHT_HALT_TO)
		var wake: int = mini(halt + posmod(MapVehicleConst.NIGHT_HALT_TO - posmod(halt, DAY_MIN), DAY_MIN), end_t)
		var stop: Vector2 = Vector2(halt, w + v * (halt - t))
		var fin: bool = halt >= end_t or stop.y >= total - 0.0001
		for s: Vector2 in no_stop:
			if not fin and stop.y >= s.x and stop.y <= s.y:
				var tb: int = halt + ceili((s.y - stop.y) / v)
				fin = s.y >= total or (tb >= end_t and s.x <= w)
				stop = Vector2(tb, s.y) if tb < end_t else Vector2(mini(halt, t + ceili((s.x - w) / v)), s.x)
		stop = Vector2(mini(end_t, t + maxi(1, ceili((total - w) / v - 0.001))), total) if fin else stop
		if int(stop.x) > t:
			q.append(Vector4(t, stop.x, w, stop.y))
		t = int(stop.x)
		w = stop.y
		if t < wake and w < total:
			q.append(Vector4(t, wake, w, w))
			t = wake
	if t < end_t:
		q.append(Vector4(t, end_t, w, w))
	return q

#Vector3(fraction, moving, camp_k) at minute; camp_k ramps over CAMP_PULL_MIN at both ends of a night halt.
static func _plan_at(q: PackedVector4Array, total: float, minute: int) -> Vector3:
	if q.is_empty() or total <= 0.0:
		return Vector3(1.0, 0.0, 0.0)
	var e: Vector4 = q[clampi(q.bsearch(Vector4(minute, INF, INF, INF), true) - 1, 0, q.size() - 1)]
	if e.z != e.w:
		var g: float = clampf((minute - e.x) / maxf(e.y - e.x, 0.001), 0.0, 1.0)
		return Vector3(lerpf(e.z, e.w, g) / total, 1.0 if minute >= e.x and minute < e.y else 0.0, 0.0)
	var ck: float = clampf(minf(minute - e.x, e.y - minute) / CAMP_PULL_MIN, 0.0, 1.0)
	return Vector3(e.z / total, 0.0, 0.0 if e.z >= total - 0.0001 else ck)

func _make_trip(link: Dictionary, key: String) -> Dictionary:
	var home: Vector2 = MapPartyLinks.home_img()
	var target: Vector2 = link.get("target_img", home)
	var mode: String = str(link.get("mode", ""))
	var back_mode: String = str(link.get("return_mode", "foot"))
	var out_path: Dictionary = _path(home, target, mode)
	var back_path: Dictionary = _path(target, home, back_mode)
	var placed: bool = bool(link.get("placed", false)) and bool(out_path["ok"])
	var travel: int = int(link.get("travel_min", -1))
	for p: Dictionary in [out_path, back_path]:
		p["no_stop"] = _no_stop(p, p["flags"], zones())
	return {"key": key, "out": out_path, "back": back_path, "plans": {},
			"out_min": travel if travel > 0 else int(out_path["minutes"]), "back_min": int(back_path["minutes"]),
			"kind_out": MapPartyLinks.kind_of(mode) if placed else &"",
			"kind_back": MapPartyLinks.kind_of(back_mode) if placed and bool(back_path["ok"]) else &""}

#{pts (image px), w (cumulative leg minutes per point, px when every leg is 0 min), minutes, ok, rails}.
static func _path(from_img: Vector2, to_img: Vector2, mode: String) -> Dictionary:
	var pts: PackedVector2Array = PackedVector2Array([from_img])
	var w: PackedFloat32Array = PackedFloat32Array([0.0])
	var res: Dictionary = RouteMeasure.measure(from_img, to_img, mode)
	var net: RouteNetwork = MapData.routes()
	var rails: Array[Dictionary] = []
	var flags: PackedByteArray = PackedByteArray()
	for leg: Dictionary in res.get("legs", []):
		var sf: PackedByteArray = PackedByteArray()
		var seg: PackedVector2Array = _leg_points(net, leg, sf)
		var ia: int = pts.size() - 1
		_append(pts, w, seg, float(leg["minutes"]), sf, flags)
		if StringName(leg["mode"]) == &"rail" and seg.size() > 3:
			rails.append(_rail_span(seg.slice(1, seg.size() - 1), leg["from_img"], leg["to_img"], ia, pts.size() - 1))
	_append(pts, w, PackedVector2Array([pts[pts.size() - 1], to_img]), 0.0, PackedByteArray(), flags)
	if w[w.size() - 1] <= 0.0:
		for j: int in range(1, pts.size()):
			w[j] = w[j - 1] + pts[j - 1].distance_to(pts[j])
	return {"pts": pts, "w": w, "minutes": int(res.get("minutes", 0)), "ok": bool(res.get("ok", false)), "rails": rails,
			"flags": flags}

#Road and rail legs follow the network edges, rail through the junction curves; off and air legs are straight.
#sf gets 1 per bridge segment, else 0.
static func _leg_points(net: RouteNetwork, leg: Dictionary, sf: PackedByteArray = PackedByteArray()) -> PackedVector2Array:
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

#Appends seg after pts, minutes spread over its px; a point within 0.01 px of the last is skipped, ORing its flag.
static func _append(pts: PackedVector2Array, w: PackedFloat32Array, seg: PackedVector2Array, minutes: float,
		seg_flags: PackedByteArray = PackedByteArray(), flags: PackedByteArray = PackedByteArray()) -> void:
	var total: float = 0.0
	for j: int in range(1, seg.size()):
		total += seg[j - 1].distance_to(seg[j])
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
		w.append(base + (minutes * run_px / total if total > 0.0 else minutes))
		flags.append(fl)

#Merged no-stop spans in w units: bridge segments and path px in BRIDGE or CROSSING discs, padded CAMP_CLEAR_PX.
static func _no_stop(path: Dictionary, flags: PackedByteArray, z: MapVehicleZones) -> PackedVector2Array:
	var pts: PackedVector2Array = path["pts"]
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	var iv: Array[Vector2] = []
	for j: int in range(1, pts.size()):
		cum.append(cum[j - 1] + pts[j - 1].distance_to(pts[j]))
		if j - 1 < flags.size() and flags[j - 1] != 0:
			iv.append(Vector2(cum[j - 1], cum[j]))
		for k: int in (ceili(cum[j] - cum[j - 1]) + 1 if z != null else 0):
			var i: int = z.zone_at(MapSpace.img_to_map(pts[j - 1].move_toward(pts[j], k)))
			if i >= 0 and (z.mask_of(i) & 6) != 0:
				iv.append(Vector2(cum[j - 1] + k - 1, cum[j - 1] + k + 1))
	iv.sort()
	path["cum"] = cum
	var m: PackedVector2Array = PackedVector2Array()
	for v: Vector2 in iv:
		var a: float = _px_w(cum, path["w"], v.x - CAMP_CLEAR_PX)
		var b: float = _px_w(cum, path["w"], v.y + CAMP_CLEAR_PX)
		if not m.is_empty() and a <= m[m.size() - 1].y:
			m[m.size() - 1] = Vector2(m[m.size() - 1].x, maxf(m[m.size() - 1].y, b))
		else:
			m.append(Vector2(a, b))
	return m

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

#Keeps the pool ids of runs still present, gives new runs the lowest free id, else the nearest-target host.
func _assign(order: Array[int]) -> void:
	var keep: Dictionary = {}
	for id: int in order:
		if _slot.has(id) and _pool_kind(int(_slot[id])) == _trip_kind(id):
			keep[id] = _slot[id]
	_slot = keep
	_host.clear()
	_shared.clear()
	for id: int in order:
		var kind: StringName = _trip_kind(id)
		if _slot.has(id) or kind == &"":
			continue
		var slot_id: int = 0 if kind == &"coach" else MapVehicleConst.MERC_COACH_CAP
		var hi: int = MapVehicleConst.MERC_COACH_CAP + (0 if kind == &"coach" else MapVehicleConst.MERC_TRAIN_CAP)
		while slot_id < hi and _slot.values().has(slot_id):
			slot_id += 1
		if slot_id < hi:
			_slot[id] = slot_id
			continue
		var host: int = _nearest_host(id, kind)
		if host >= 0:
			_host[id] = host
			_shared[host] = int(_shared.get(host, 0)) + 1

func _nearest_host(id: int, kind: StringName) -> int:
	var at: Vector2 = (_links[id] as Dictionary).get("target_img", Vector2.ZERO)
	var best: int = -1
	var best_d: float = INF
	for other: int in _slot:
		var d: float = at.distance_squared_to((_links[other] as Dictionary).get("target_img", Vector2.ZERO))
		if _pool_kind(int(_slot[other])) == kind and (d < best_d or (d == best_d and other < best)):
			best_d = d
			best = other
	return best

func _trip_kind(id: int) -> StringName:
	var trip: Dictionary = _trips.get(id, {})
	var kind: StringName = trip.get("kind_out", &"")
	return kind if kind != &"" else StringName(trip.get("kind_back", &""))

static func _pool_kind(pool_id: int) -> StringName:
	return &"train" if pool_id >= MapVehicleConst.MERC_COACH_CAP else &"coach"
