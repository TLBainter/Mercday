class_name MapBridgeClaims extends RefCounted
#Disc claims of moving parties: which discs a leg may not stop on or must take in turn, the windows a plan spends
#inside a disc, the rank that orders two claims and the earliest conflict among claims and covers.
#A claim or window: {disc, id, leg, pass, enter, leave}; a cover adds nothing else. Pure: no node, no clock.

#True: no-stop and claim discs come from the lone span and point lists; false: from the merged wait zones.
const USE_SPAN_LISTS: bool = true
#Largest speed of a refitted leg part, as a multiple of the normal pace of that leg.
const FIT_MAX: float = 3.0
#Awake minutes of one day; a span that takes longer on foot is entered at dawn and walked through the night.
const LONG_SPAN_MIN: float = float(MapVehicleConst.NIGHT_HALT_FROM - MapVehicleConst.NIGHT_HALT_TO)
#Most conflicts one rebuild resolves.
const SWEEP_GUARD: int = 4096
const TOUCH: float = 1e-3

#Vector3(x, y, radius + clear) per disc of z, shifted by offset; bridges only selects the zones holding a bridge.
static func discs_of(z: MapVehicleZones, clear: float, offset: Vector2, bridges_only: bool = false) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if z == null:
		return out
	for i: int in z.count():
		if not bridges_only or z.has_kind(i, MapVehicleZones.Kind.BRIDGE):
			var c: Vector2 = z.center(i)
			out.append(Vector3(c.x + offset.x, c.y + offset.y, z.radius_of(i) + clear))
	return out

#No-stop discs of a party: spans plus points widened by clear, else (switch off or a list missing) the wait zone discs.
static func stop_discs(spans: MapVehicleZones, points: MapVehicleZones, zones: MapVehicleZones, clear: float,
		offset: Vector2) -> PackedVector3Array:
	if USE_SPAN_LISTS and spans != null and points != null:
		var out: PackedVector3Array = discs_of(spans, clear, offset)
		out.append_array(discs_of(points, clear, offset))
		return out
	return zones.stop_discs(clear, offset) if zones != null else PackedVector3Array()

#Discs two parties take in turn: the spans, else (switch off or the list missing) the wait zones holding a bridge.
static func claim_discs(spans: MapVehicleZones, zones: MapVehicleZones, offset: Vector2) -> PackedVector3Array:
	if USE_SPAN_LISTS and spans != null:
		return discs_of(spans, 0.0, offset)
	return discs_of(zones, 0.0, offset, true)

#Passes of a path through discs in path w: [disc, pass, wa, wb, wa_clear] per pass, wa_clear the w where the path comes
#within clear of the disc; chords of one disc that touch merge into one pass.
static func passes(path: Dictionary, cum: PackedFloat32Array, discs: PackedVector3Array,
		clear: float) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	var pts: PackedVector2Array = path["pts"]
	var w: PackedFloat32Array = path["w"]
	for k: int in discs.size():
		var d: Vector3 = discs[k]
		var iv: Array[Vector2] = MapVehicleZones.disc_intervals(pts, cum, PackedVector3Array([d]))
		var wide: Array[Vector2] = MapVehicleZones.disc_intervals(pts, cum,
			PackedVector3Array([Vector3(d.x, d.y, d.z + clear)]))
		var merged: Array[Vector2] = _merge(iv)
		for p: int in merged.size():
			var a: float = merged[p].x
			for v: Vector2 in _merge(wide):
				if v.x <= a + TOUCH and v.y >= a - TOUCH:
					a = minf(a, v.x)
			out.append(PackedFloat32Array([k, p, _px_w(cum, w, merged[p].x), _px_w(cum, w, merged[p].y),
				_px_w(cum, w, maxf(a, 0.0))]))
	return out

static func _merge(iv: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for v: Vector2 in iv:
		if not out.is_empty() and v.x <= out[out.size() - 1].y + TOUCH:
			out[out.size() - 1] = Vector2(out[out.size() - 1].x, maxf(out[out.size() - 1].y, v.y))
		else:
			out.append(v)
	return out

static func _px_w(cum: PackedFloat32Array, w: PackedFloat32Array, s: float) -> float:
	var j: int = clampi(cum.bsearch(s, true), 1, mini(cum.size(), w.size()) - 1)
	var span: float = cum[j] - cum[j - 1]
	return lerpf(w[j - 1], w[j], clampf((s - cum[j - 1]) / span, 0.0, 1.0) if span > 0.0 else 1.0)

#First minute the plan quads (t0, t1, w0, w1) reach w x; INF when they never do.
static func time_at(q: PackedVector4Array, x: float) -> float:
	for e: Vector4 in q:
		if e.z >= x:
			return e.x
		if e.w >= x and e.w > e.z:
			return e.x + (x - e.z) / (e.w - e.z) * (e.y - e.x)
	return INF

#Path w of the plan quads at minute t.
static func w_at(q: PackedVector4Array, t: float) -> float:
	if q.is_empty():
		return 0.0
	for e: Vector4 in q:
		if t < e.y:
			return e.z if t <= e.x or e.y <= e.x else lerpf(e.z, e.w, (t - e.x) / (e.y - e.x))
	return q[q.size() - 1].w

#Quads of q up to minute t, the last one ending at t on w.
static func cut(q: PackedVector4Array, t: float, w: float) -> PackedVector4Array:
	var out: PackedVector4Array = PackedVector4Array()
	for e: Vector4 in q:
		if e.y <= t:
			out.append(e)
			continue
		if e.x < t:
			out.append(Vector4(e.x, t, e.z, w))
		break
	return out

#Windows of plan q on the passes ps (enter when w passes wa, leave when it reaches wb), for entry id and leg.
static func windows(q: PackedVector4Array, ps: Array[PackedFloat32Array], id: int, leg: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: PackedFloat32Array in ps:
		var enter: float = time_at(q, p[2] + TOUCH) if p[2] > 0.0 else (q[0].x if not q.is_empty() else INF)
		var leave: float = time_at(q, p[3])
		if enter < INF and leave < INF:
			out.append({"disc": int(p[0]), "pass": int(p[1]), "id": id, "leg": leg, "enter": enter,
				"leave": maxf(leave, enter), "wa": p[2], "wb": p[3], "wa_clear": p[4]})
	return out

#Claim rank of a link: urgency, reward, odds stamps, each higher first.
static func rank(link: Dictionary) -> Vector3i:
	return Vector3i(int(link.get("urgency", 0)), int(link.get("reward", 0)), int(link.get("odds", 0)))

#Entry id that goes first of a and b: the higher rank, else the coin of the two ids in ascending order.
static func winner(a: int, b: int, rank_a: Vector3i, rank_b: Vector3i) -> int:
	for i: int in 3:
		if rank_a[i] != rank_b[i]:
			return a if rank_a[i] > rank_b[i] else b
	return coin(a, b)

static func coin(a: int, b: int) -> int:
	var lo: int = mini(a, b)
	var hi: int = maxi(a, b)
	return lo if (hash([lo, hi]) & 1) == 0 else hi

static func overlaps(a: Dictionary, b: Dictionary) -> bool:
	return float(a["enter"]) < float(b["leave"]) - TOUCH and float(b["enter"]) < float(a["leave"]) - TOUCH

#Earliest conflict as {minute, order (0 train cover, 1 bridge claim), held (the window that waits), until}; empty when
#none. Train covers come first at one minute, then bridge overlaps; ties go by the held entry id ascending. ranks maps
#entry id to rank; skip holds "id:leg:disc:pass" keys of windows that cannot wait.
static func first_conflict(claims: Array[Dictionary], point_wins: Array[Dictionary], covers: Array[Dictionary],
		ranks: Dictionary, skip: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	for w: Dictionary in point_wins:
		if skip.has(key_of(w)):
			continue
		for c: Dictionary in covers:
			if int(c["disc"]) == int(w["disc"]) and overlaps(w, c):
				best = _earlier(best, {"minute": maxf(float(w["enter"]), float(c["enter"])), "order": 0, "held": w,
					"until": float(c["leave"])})
	for i: int in claims.size():
		var a: Dictionary = claims[i]
		for j: int in range(i + 1, claims.size()):
			var b: Dictionary = claims[j]
			if int(a["disc"]) != int(b["disc"]) or int(a["id"]) == int(b["id"]) or not overlaps(a, b):
				continue
			var ia: int = int(a["id"])
			var ib: int = int(b["id"])
			var first: int = winner(ia, ib, ranks.get(ia, Vector3i.ZERO), ranks.get(ib, Vector3i.ZERO))
			var held: Dictionary = b if first == ia else a
			if skip.has(key_of(held)):
				continue
			best = _earlier(best, {"minute": maxf(float(a["enter"]), float(b["enter"])), "order": 1, "held": held,
				"until": float((a if first == ia else b)["leave"])})
	return best

static func key_of(w: Dictionary) -> String:
	return "%d:%d:%d:%d" % [int(w["id"]), int(w["leg"]), int(w["disc"]), int(w["pass"])]

static func _earlier(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.is_empty():
		return b
	var ka: Array = [snappedf(float(a["minute"]), 1e-4), int(a["order"]), int(a["held"]["id"]), int(a["held"]["disc"])]
	var kb: Array = [snappedf(float(b["minute"]), 1e-4), int(b["order"]), int(b["held"]["id"]), int(b["held"]["disc"])]
	for i: int in ka.size():
		if ka[i] != kb[i]:
			return a if ka[i] < kb[i] else b
	return a
