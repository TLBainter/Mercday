@tool
class_name VehicleTimetable extends RefCounted

#Seg quads (t0, t1, km0, km1) for one vehicle: runs, stops, night rests and, with a cycle_min, a home rest at the
#path end until cycle_min. Inside a zone span a vehicle runs at fast times its speed and never rests; a dusk inside a
#span drives on to the span end; rests happen only at night outside spans. A night rest that falls inside an approach
#span drives on at fast to the approach end when it gets there before 06:00 and rests there.
#Local minute 0 is DEPART_CLOCK on the game clock; a coach offset_min is therefore DEPART_CLOCK mod 1440.
#A stops entry is {at_km, dwell_min} or a zone span {zone_from, zone_to} in km; overlapping spans merge into one.

const DEPART_CLOCK := 720
const DAY := 1440
const EPS := 1e-4
const GUARD_PASSES := 100000


#Quads of one walk over cum_km; spans are crossed at fast (at least 1) times km_per_min with no rest inside them.
#approach holds sorted disjoint [from, to, ...] km runs that end at a town zone; by day they are ordinary road.
#town holds the [from, to] km runs inside a town zone; a night halt on one leaves at 06:00 from its exit edge.
static func build(cum_km: PackedFloat32Array, stops: Array[Dictionary], km_per_min: float, night_halt: bool,
		cycle_min: int, fast: float = 1.0, approach: PackedFloat32Array = PackedFloat32Array(),
		town: PackedVector2Array = PackedVector2Array()) -> PackedFloat32Array:
	var seg: PackedFloat32Array = PackedFloat32Array()
	if cum_km.is_empty() or km_per_min <= 0.0:
		return seg
	fast = maxf(fast, 1.0)
	var total: float = cum_km[cum_km.size() - 1]
	var spans: PackedFloat32Array = merge_spans(stops)
	var dwells: Array = []
	for s: Dictionary in stops:
		if not s.has("zone_from"):
			dwells.append([clampf(float(s.get("at_km", 0.0)), 0.0, total), float(s.get("dwell_min", 0))])
	dwells.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var st: Vector2 = Vector2.ZERO
	for d: Array in dwells:
		st = _run(seg, st, float(d[0]), km_per_min, night_halt, spans, false, fast, approach, town)
		st = _stop(seg, st, float(d[1]))
	st = _run(seg, st, total, km_per_min, night_halt, spans, false, fast, approach, town)
	if cycle_min > 0:
		_stop(seg, st, float(cycle_min) - st.x)
	return seg


#The {zone_from, zone_to} entries of stops sorted by start and merged (max end) as [from, to, from, to, ...].
static func merge_spans(stops: Array[Dictionary]) -> PackedFloat32Array:
	var spans: PackedFloat32Array = PackedFloat32Array()
	var raw: Array[Vector2] = []
	for s: Dictionary in stops:
		if s.has("zone_from"):
			raw.append(Vector2(float(s["zone_from"]), float(s["zone_to"])))
	raw.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	for r: Vector2 in raw:
		if not spans.is_empty() and r.x <= spans[spans.size() - 1] + EPS:
			spans[spans.size() - 1] = maxf(spans[spans.size() - 1], r.y)
		else:
			spans.append_array(PackedFloat32Array([r.x, r.y]))
	return spans


#Train shuttle over stops_km (first and last are the termini): front km in [first + L, last], and the consist
#stands centred on each pass (stand_km). Two equal adjacent stops are a fold: half dwell, a zero-minute jump
#of the front by L (engine run-around), half dwell. Night halts only at stations; pads to whole days.
static func shuttle(stops_km: PackedFloat32Array, kpm: float, dwell_min: float) -> PackedFloat32Array:
	var seg: PackedFloat32Array = PackedFloat32Array()
	var n: int = stops_km.size()
	if n < 2 or kpm <= 0.0:
		return seg
	var hi: float = stops_km[n - 1]
	var lo: float = minf(stops_km[0] + MapConst.km(MapTrainConsist.length_px()), hi)
	var total: float = hi - lo
	var lk: float = lo - stops_km[0]
	var st: Vector2 = Vector2.ZERO
	for back: int in 2:
		var loc: PackedFloat32Array = PackedFloat32Array()
		var at: Vector2 = Vector2(st.x, 0.0)
		var j: int = 1
		while j < n - 1:
			var s: float = stops_km[j if back == 0 else n - 1 - j]
			if j + 1 < n - 1 and stops_km[j + 1 if back == 0 else n - 2 - j] == s: #fold pair
				at = _run(loc, at, s - lo if back == 0 else hi - s - lk, kpm, true, PackedFloat32Array(), true)
				var l: float = minf(lk, total - at.y)
				at = _stop(loc, at, dwell_min * 0.5)
				loc.append_array(PackedFloat32Array([at.x, at.x, at.y, at.y + l]))
				at = _stop(loc, Vector2(at.x, at.y + l), dwell_min * 0.5)
				j += 2
				continue
			var f: float = _fold_window(stops_km, s, MapTrainConsist.stand_km(s, lo, hi), lk)
			var x: float = f - lo if back == 0 else hi - f
			if f >= 0.0 and x > at.y + EPS and x < total - EPS:
				at = _stop(loc, _run(loc, at, x, kpm, true, PackedFloat32Array(), true), dwell_min)
			j += 1
		at = _stop(loc, _run(loc, at, total, kpm, true, PackedFloat32Array(), true), dwell_min)
		for q: int in range(0, loc.size(), 4):
			var k0: float = lo + loc[q + 2] if back == 0 else hi - loc[q + 2]
			var k1: float = lo + loc[q + 3] if back == 0 else hi - loc[q + 3]
			seg.append_array(PackedFloat32Array([loc[q], loc[q + 1], k0, k1]))
		st = at
	var pad: float = ceilf(st.x / DAY) * DAY - st.x
	if pad > EPS:
		seg.append_array(PackedFloat32Array([st.x, st.x + pad, lo, lo]))
	return seg


static func _fold_window(stops: PackedFloat32Array, s: float, f: float, lk: float) -> float:
	for i: int in stops.size() - 1:
		if stops[i] == stops[i + 1]:
			f = minf(f, stops[i]) if s < stops[i] else maxf(f, stops[i] + lk)
			if f == stops[i] or f == stops[i] + lk: return -1.0
	return f


static func end_minute(seg: PackedFloat32Array) -> float:
	return seg[seg.size() - 3] if seg.size() >= 4 else 0.0


#Runs of path points (flat x, z map px) inside one zone as (zone, km0, km1) triples, widened to the last point
#before the run and the first point after it.
static func zone_spans(path: Array, cum_km: Array, zones: MapVehicleZones) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var cur: int = -1
	for i: int in mini(cum_km.size(), path.size() >> 1):
		var z: int = zones.zone_at(Vector2(float(path[i * 2]), float(path[i * 2 + 1])))
		if cur >= 0:
			out[out.size() - 1] = float(cum_km[i])
		if z >= 0 and z != cur:
			out.append_array(PackedFloat32Array([float(z), float(cum_km[maxi(i - 1, 0)]), float(cum_km[i])]))
		cur = z
	return out


#Stops entries {zone_from, zone_to} for build from zone_spans triples.
static func span_stops(spans: PackedFloat32Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(0, spans.size() - 2, 3):
		out.append({"zone_from": spans[i + 1], "zone_to": spans[i + 2]})
	return out


#Stops entries {zone_from, zone_to} in km, one per chord of a BRIDGE or CROSSING disc widened by clear_px on the
#flat path (x, z map px); build merges them.
static func crossing_stops(path: Array, cum_km: Array, zones: MapVehicleZones, clear_px: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in mini(cum_km.size(), path.size() >> 1):
		pts.append(Vector2(float(path[i * 2]), float(path[i * 2 + 1])))
	for v: Vector2 in MapVehicleZones.disc_intervals(pts, cum_km, zones.stop_discs(clear_px)):
		out.append({"zone_from": v.x, "zone_to": v.y})
	return out


#Dwell stops where the path rides straight back (sites only once the gate passes); the cycle wrap is the home pad.
static func turn_stops(path: Array, cum_km: Array, dwell_min: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(1, cum_km.size() - 1):
		if Vector2(path[2 * i - 2], path[2 * i - 1]).distance_to(Vector2(path[2 * i + 2], path[2 * i + 3])) < 0.01:
			out.append({"at_km": float(cum_km[i]), "dwell_min": dwell_min})
	return out


#Seg indices of every stop quad (dwell, night halt, home rest, pad).
static func holds(seg: PackedFloat32Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in floori(seg.size() / 4.0):
		if seg[i * 4 + 2] == seg[i * 4 + 3]:
			out.append(i)
	return out


static func _run(seg: PackedFloat32Array, st: Vector2, target: float, kpm: float, halt: bool,
		spans: PackedFloat32Array, at_stop: bool = false, fast: float = 1.0,
		approach: PackedFloat32Array = PackedFloat32Array(), town: PackedVector2Array = PackedVector2Array()) -> Vector2:
	if st.y >= target - EPS:
		return st
	if not halt:
		return _move(seg, st, target, (target - st.y) / kpm)
	if at_stop:
		return _run_station(seg, st, target, kpm)
	return _run_road(seg, st, target, kpm, spans, fast, approach, town)


#Night halts 22:00 to 06:00 wherever the vehicle is, then one run to target.
static func _run_station(seg: PackedFloat32Array, st: Vector2, target: float, kpm: float) -> Vector2:
	while st.y < target - EPS:
		var clock: float = fposmod(st.x + DEPART_CLOCK, DAY)
		if clock >= MapVehicleConst.NIGHT_HALT_FROM or clock < MapVehicleConst.NIGHT_HALT_TO:
			st = _stop(seg, st, fposmod(MapVehicleConst.NIGHT_HALT_TO - clock, DAY))
			continue
		return _move(seg, st, target, (target - st.y) / kpm)
	return st


#Road run to target: kpm outside spans and kpm * fast inside; at night a vehicle inside a span drives on to the span
#end and judges the clock again, one outside rests to 06:00. A night rest inside an approach run whose end lies within
#target drives there at kpm * fast instead when it arrives before 06:00. A rest on a town run leaves at 06:00 from
#the run exit by a zero-minute quad. Quads split at span ends and at 22:00.
static func _run_road(seg: PackedFloat32Array, st: Vector2, target: float, kpm: float, spans: PackedFloat32Array,
		fast: float, approach: PackedFloat32Array = PackedFloat32Array(),
		town: PackedVector2Array = PackedVector2Array()) -> Vector2:
	var from: float = MapVehicleConst.NIGHT_HALT_FROM
	var to: float = MapVehicleConst.NIGHT_HALT_TO
	var tol: float = MapVehicleConst.NIGHT_TOL_MIN
	var passes: int = 0
	while st.y < target - EPS:
		passes += 1
		if passes > GUARD_PASSES:
			push_error("VehicleTimetable: road run passed %d steps at km %.3f" % [GUARD_PASSES, st.y])
			return _move(seg, st, target, (target - st.y) / kpm)
		var clock: float = fposmod(st.x + DEPART_CLOCK, DAY)
		var sp: int = _span_in(spans, st.y)
		if clock >= from - tol or clock < to - tol:
			if sp >= 0:
				var out_km: float = minf(spans[sp + 1], target)
				st = _move(seg, st, out_km, (out_km - st.y) / (kpm * fast))
			else:
				var dawn: float = fposmod(to - clock, DAY)
				var ap: int = _span_in(approach, st.y)
				var run: float = (approach[ap + 1] - st.y) / (kpm * fast) if ap >= 0 else INF
				if run < dawn and approach[ap + 1] <= target + EPS:
					st = _move(seg, st, approach[ap + 1], run)
				else:
					st = _stop(seg, st, dawn)
					var exit: float = _town_exit(town, spans, st.y, target)
					if exit > st.y + EPS:
						seg.append_array(PackedFloat32Array([st.x, st.x, st.y, exit]))
						st.y = exit
			continue
		var speed: float = kpm * (fast if sp >= 0 else 1.0)
		var goal: float = minf(spans[sp + 1] if sp >= 0 else _next_start(spans, st.y), target)
		var avail: float = from - clock
		var need: float = (goal - st.y) / speed
		if need <= avail:
			st = _move(seg, st, goal, need)
		else:
			var reach: float = st.y + avail * speed
			st = _move(seg, st, goal if goal - reach <= EPS else reach, avail)
	return st


static func _move(seg: PackedFloat32Array, st: Vector2, to_km: float, minutes: float) -> Vector2:
	if absf(to_km - st.y) > EPS:
		seg.append_array(PackedFloat32Array([st.x, st.x + minutes, st.y, to_km]))
	return Vector2(st.x + minutes, to_km)


static func _stop(seg: PackedFloat32Array, st: Vector2, minutes: float) -> Vector2:
	if minutes > EPS:
		seg.append_array(PackedFloat32Array([st.x, st.x + minutes, st.y, st.y]))
	return Vector2(st.x + minutes, st.y)


#Km a rest at km on a town run leaves from at 06:00: the run exit, or the start of the no-rest span holding that exit;
#km when no run holds km or the run reaches target.
static func _town_exit(town: PackedVector2Array, spans: PackedFloat32Array, km: float, target: float) -> float:
	var out: float = MapTownZone.zone_exit(town, km, target)
	if out >= target - MapTownZone.EXIT_SNAP:
		return km
	var sp: int = _span_in(spans, out)
	return spans[sp] if sp >= 0 else out


#Index (even) of the span holding km (start closed, end open), or -1; build merges spans so they are disjoint.
static func _span_in(spans: PackedFloat32Array, km: float) -> int:
	for i: int in range(0, spans.size() - 1, 2):
		if km >= spans[i] - EPS and km < spans[i + 1] - EPS:
			return i
	return -1


#First span start past km, or INF.
static func _next_start(spans: PackedFloat32Array, km: float) -> float:
	for i: int in range(0, spans.size() - 1, 2):
		if spans[i] > km + EPS:
			return spans[i]
	return INF
