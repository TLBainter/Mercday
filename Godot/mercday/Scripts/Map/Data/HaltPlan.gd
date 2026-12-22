class_name HaltPlan extends RefCounted
#Night halt plan of a night-planned mover over one leg as quads (t0, t1, w0, w1) in minutes and path w, the zone run
#walk it reads, and its clock helpers. Static and headless: the merc vehicle view and game logic share it.

const DAY_MIN: int = 1440
#Path w and minutes treated as equal, and the w gap a last awake pass closes to its goal.
const W_EPS: float = 1e-4
const T_EPS: float = 1e-4
const W_SNAP: float = 0.01
#Most passes one plan takes before it stops with an error.
const PLAN_GUARD: int = 100000


#[approach spans, zone spans] of pts with minutes w as MapTownZone.approach_spans and zone_spans give them (zone runs
#joined across stretches that stay within BAND_PX when MapTownZone.joins holds for their two sides), from one walk over
#the same 1 px samples that reads the exact distance only where the block gap leaves the zone or band open, and steps
#over the samples the block gap keeps past the band.
static func zone_runs(tz: MapTownZone, pts: PackedVector2Array, w: PackedFloat32Array) -> Array[PackedVector2Array]:
	var ap: PackedVector2Array = PackedVector2Array()
	var zn: PackedVector2Array = PackedVector2Array()
	if pts.is_empty() or w.size() != pts.size():
		return [ap, zn]
	var a0: float = NAN
	var z0: float = NAN
	var z1: float = 0.0
	var from: float = NAN
	var zp: Vector2 = Vector2.ZERO
	var bs: float = float(MapConst.BLOCK_PX)
	var far_px: float = float(MapTownZone.CAP_BLOCKS) * bs
	var skip: int = 0
	for i: int in pts.size():
		var j: int = maxi(i - 1, 0)
		var a: Vector2 = pts[j]
		var b: Vector2 = pts[i]
		var steps: int = maxi(1, ceili(a.distance_to(b)))
		var k: int = 1
		while k <= steps:
			if skip > 0:
				var take: int = mini(skip, steps - k + 1)
				k += take
				skip -= take
				continue
			var t: float = float(k) / float(steps)
			k += 1
			var p: Vector2 = a.lerp(b, t)
			var z: float = lerpf(w[j], w[i], t)
			var bx: int = floori(p.x / bs)
			var by: int = floori(p.y / bs)
			var g: int = tz.gap_blocks(bx, by)
			var on: bool = bx >= 0 and by >= 0 and bx < tz.width and by < tz.height
			var d: float = INF
			if on and float(g) * bs * sqrt(2.0) <= MapTownZone.ZONE_PX:
				d = 0.0
			elif not on or (g != MapTownZone.FAR and float(g - 1) * bs <= MapTownZone.BAND_PX):
				d = tz.dist_px(p)
			if d <= MapTownZone.ZONE_PX:
				if not is_nan(a0):
					ap.append(Vector2(a0, z))
				elif not is_nan(from) and not tz.joins(zp, p):
					ap.append(Vector2(from, z))
					zn.append(Vector2(z0, z1))
					z0 = NAN
				a0 = NAN
				from = NAN
				z0 = z if is_nan(z0) else z0
				z1 = z
				zp = p
				continue
			if d <= MapTownZone.BAND_PX:
				if is_nan(z0):
					a0 = z if is_nan(a0) else a0
				else:
					from = z if is_nan(from) else from
				continue
			if not is_nan(z0):
				zn.append(Vector2(z0, z1))
				z0 = NAN
			a0 = NAN
			from = NAN
			if on:
				var lo: float = far_px if g == MapTownZone.FAR else float(g - 1) * bs
				skip = maxi(ceili(lo - MapTownZone.BAND_PX) - 1, 0)
	if not is_nan(z0):
		zn.append(Vector2(z0, z1))
	return [ap, zn]


#True when move e is the dawn move after halt h: DAWN_MOVE_MIN minutes from the halt point, ending at 06:00.
static func dawn_move(h: Vector4, e: Vector4) -> bool:
	return absf(h.w - h.z) <= W_EPS and absf(e.z - h.z) <= W_EPS and e.w > e.z + W_EPS and absf(e.x - h.y) <= T_EPS \
		and absf(e.y - e.x - MapVehicleConst.DAWN_MOVE_MIN) <= T_EPS \
		and absf(fposmod(e.y, DAY_MIN) - MapVehicleConst.NIGHT_HALT_TO) <= T_EPS


static func night_at(minute: float) -> bool:
	var clock: float = fposmod(minute, DAY_MIN)
	return clock >= MapVehicleConst.NIGHT_HALT_FROM or clock < MapVehicleConst.NIGHT_HALT_TO


#True when minutes [from, to) hold any night minute.
static func night_in(from: float, to: float) -> bool:
	if night_at(from):
		return true
	return from + fposmod(MapVehicleConst.NIGHT_HALT_FROM - fposmod(from, DAY_MIN), DAY_MIN) < to


#Non-halt minutes from minute 0 to t.
static func moved_f(t: float) -> float:
	var day: float = floorf(t / DAY_MIN)
	var awake: float = MapVehicleConst.NIGHT_HALT_FROM - MapVehicleConst.NIGHT_HALT_TO
	return day * awake + clampf(t - day * DAY_MIN - MapVehicleConst.NIGHT_HALT_TO, 0.0, awake)


#Leg minutes at the base speed to reach w: a minute of w inside a span costs 1 / mult.
static func pace(spans: PackedVector2Array, w: float, mult: float) -> float:
	var inside: float = 0.0
	for s: Vector2 in spans:
		inside += maxf(minf(s.y, w) - s.x, 0.0)
	return w - (1.0 - 1.0 / mult) * inside


#Index of the span holding w (start closed, end open), or -1.
static func span_idx(spans: PackedVector2Array, w: float) -> int:
	for i: int in spans.size():
		if w >= spans[i].x - W_EPS and w < spans[i].y - W_EPS:
			return i
	return -1


#Start of the first span that begins past w, INF when none does.
static func next_start(spans: PackedVector2Array, w: float) -> float:
	for s: Vector2 in spans:
		if s.x > w + W_EPS:
			return s.x
	return INF


#Quads (t0, t1, w0, w1) in minutes and path w; w0 == w1 halts. Inside a no-stop span the party runs at
#mult times its speed and never halts; a dusk inside a span drives on to the span end, however long,
#then halts only if the clock still reads night. Rests run 22:00 to 06:00 outside spans. The base speed is recomputed
#each pass from the pace left over the awake minutes left, so w reaches total by end_t; a leg that reaches total early
#holds there until end_t. The plan starts at path w w0. The base speed is capped at v_max; a leg the cap cannot fit runs
#on at the cap past end_t. A span that takes longer than long_min minutes is entered at 06:00 after a halt at its start,
#unless one rest interval covers it (a rail run): that span is walked in daylight and halts at dusk inside it.
#A night rest due inside an approach span runs on at mult times the speed to the span end when it gets there before
#06:00, and rests there; otherwise it rests in place. A night rest inside a zone stretch ends DAWN_MOVE_MIN early with a
#move to the stretch end, unless the stretch runs to the leg end: then it rests to 06:00 and travels on by day. Both
#apply only outside no-stop spans; with no approach and zone spans neither does.
static func night_plan(total: float, no_stop: PackedVector2Array, start: int, span: int, mult: float, w0: float = 0.0,
		v_max: float = INF, long_min: float = INF, rest: PackedVector2Array = PackedVector2Array(),
		approach: PackedVector2Array = PackedVector2Array(), zone: PackedVector2Array = PackedVector2Array()
		) -> PackedVector4Array:
	var q: PackedVector4Array = PackedVector4Array()
	var from: float = MapVehicleConst.NIGHT_HALT_FROM
	var to: float = MapVehicleConst.NIGHT_HALT_TO
	var tol: float = MapVehicleConst.NIGHT_TOL_MIN
	var sorted: Array[Vector2] = []
	for s: Vector2 in no_stop:
		sorted.append(s)
	sorted.sort()
	var spans: PackedVector2Array = PackedVector2Array()
	for s: Vector2 in sorted:
		if not spans.is_empty() and s.x <= spans[spans.size() - 1].y + W_EPS:
			spans[spans.size() - 1] = Vector2(spans[spans.size() - 1].x, maxf(spans[spans.size() - 1].y, s.y))
		else:
			spans.append(s)
	var end_t: float = float(start + span)
	var t: float = float(start)
	var w: float = w0
	var restful: Array[bool] = []
	var camp_of: Array[int] = []
	for s: Vector2 in spans:
		var hit: bool = false
		for r: Vector2 in rest:
			hit = hit or (r.x <= s.x + W_EPS and r.y >= s.y - W_EPS)
		restful.append(hit)
		camp_of.append(-1)
	var pace_total: float = pace(spans, total, mult)
	var passes: int = 0
	while w < total - W_EPS and (t < end_t or v_max < INF):
		passes += 1
		if passes > PLAN_GUARD:
			push_error("HaltPlan: night plan passed %d steps at w %.3f" % [PLAN_GUARD, w])
			break
		var late: bool = v_max < INF and t >= end_t - T_EPS
		var clock: float = fposmod(t, DAY_MIN)
		var left: float = INF if late else end_t - t
		var awake: float = INF if late else moved_f(end_t) - moved_f(t)
		if clock >= to - tol and clock < to and not late:
			awake += minf(to - clock, left)
		var last_light: bool = clock >= from - tol and clock < from and awake <= from - clock + T_EPS
		var night: bool = (clock >= from - tol and not last_light) or clock < to - tol
		var sp: int = span_idx(spans, w)
		var v: float = v_max if late else minf((pace_total - pace(spans, w, mult)) / (awake if awake > T_EPS else left),
			v_max)
		if sp >= 0 and restful[sp] and camp_of[sp] < 0:
			camp_of[sp] = 1 if (spans[sp].y - spans[sp].x) / (mult * v) > long_min else 0
		var camp_in: bool = sp >= 0 and camp_of[sp] == 1
		if sp >= 0 and not camp_in and absf(w - spans[sp].x) <= W_EPS and absf(clock - to) > T_EPS \
				and (spans[sp].y - spans[sp].x) / (mult * v) > long_min:
			var dawn: float = minf(t + fposmod(to - clock, DAY_MIN), INF if late else end_t)
			q.append(Vector4(t, dawn, w, w))
			t = dawn
			continue
		if night and sp >= 0 and not camp_in:
			var out: float = minf(spans[sp].y, total)
			if total - out <= W_EPS:
				out = total
			var dt: float = (out - w) / (mult * v)
			q.append(Vector4(t, t + dt, w, out))
			t += dt
			w = out
			continue
		if night:
			var wake: float = minf(t + fposmod(to - clock, DAY_MIN), INF if late else end_t)
			var ap: int = span_idx(approach, w) if sp < 0 else -1
			if ap >= 0:
				var b: float = total if total - approach[ap].y <= W_EPS else approach[ap].y
				var run: float = (b - w) / (mult * v)
				if t + run <= wake - tol:
					q.append(Vector4(t, t + run, w, b))
					t += run
					w = b
					continue
			var w_out: float = MapTownZone.zone_exit(zone, w, total) if sp < 0 else w
			if w_out > w + W_EPS and w_out < total - W_SNAP and wake - t > MapVehicleConst.DAWN_MOVE_MIN \
					and absf(fposmod(wake, DAY_MIN) - to) <= T_EPS:
				q.append(Vector4(t, wake - MapVehicleConst.DAWN_MOVE_MIN, w, w))
				q.append(Vector4(wake - MapVehicleConst.DAWN_MOVE_MIN, wake, w, w_out))
				t = wake
				w = w_out
				continue
			q.append(Vector4(t, wake, w, w))
			t = wake
			continue
		var speed: float = v * (mult if sp >= 0 else 1.0)
		var goal: float = minf(spans[sp].y if sp >= 0 else next_start(spans, w), total)
		if total - goal <= W_EPS:
			goal = total
		var avail: float = minf(from - clock, left)
		var need: float = (goal - w) / speed
		if need <= avail:
			q.append(Vector4(t, t + need, w, goal))
			t += need
			w = goal
		else:
			var reach: float = w + avail * speed
			var last: bool = awake - avail <= T_EPS or left - avail <= T_EPS
			if goal - reach <= (W_SNAP if last else W_EPS):
				reach = goal
			q.append(Vector4(t, t + avail, w, reach))
			t += avail
			w = reach
	if t < end_t - T_EPS:
		q.append(Vector4(t, end_t, w, w))
	return q


#Night halt list of a leg of kind over path from minute start for span minutes, from its night plan.
static func halts(path: Dictionary, kind: StringName, start: int, span: int) -> Array[Dictionary]:
	if span <= 0 or not MapMoverKinds.night_plan(kind) or not path.has("w"):
		return []
	var w: PackedFloat32Array = path["w"]
	if w.is_empty():
		return []
	return halts_of(leg_plan(path, kind, start, span), path, start, span)


#Night plan of a leg of kind over its dressed path from minute start for span minutes, unheld: the one argument list
#the map view and the halt lists plan a leg with.
static func leg_plan(path: Dictionary, kind: StringName, start: int, span: int) -> PackedVector4Array:
	var w: PackedFloat32Array = path["w"]
	return night_plan(w[w.size() - 1], path.get("no_stop", PackedVector2Array()), start, span,
		MapMoverKinds.cross_mult(kind), 0.0, INF, long_span_min(kind), path.get("rail_only", PackedVector2Array()),
		path.get("approach", PackedVector2Array()), path.get("zone", PackedVector2Array()))


#The long_min of night_plan for a mover of kind: a longer no-stop span is entered at 06:00; INF for every kind but foot.
static func long_span_min(kind: StringName) -> float:
	return MapBridgeClaims.LONG_SPAN_MIN if kind == &"foot" else INF


#One entry {night, town, w} per logic night of the leg (each 22:00 from the night holding start up to the arrival at
#start + span). The halt quad of plan q holding most of the night minutes up to 06:00 decides: its path w lies in a zone
#run of path and the town zone owner of that run is a settlement, so town is its settlement id; otherwise town is "" (open
#ground, or no halt that night). Quads from the arrival on are ignored.
static func halts_of(q: PackedVector4Array, path: Dictionary, start: int, span: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var end_t: float = float(start + span)
	var night: int = start - posmod(start - MapVehicleConst.NIGHT_HALT_FROM, DAY_MIN)
	if not night_at(float(start)):
		night += DAY_MIN
	var zone: PackedVector2Array = path.get("zone", PackedVector2Array())
	while float(night) < end_t:
		var from: float = maxf(float(night), float(start))
		var wake: float = minf(float(night - MapVehicleConst.NIGHT_HALT_FROM + DAY_MIN + MapVehicleConst.NIGHT_HALT_TO),
			end_t)
		var best: float = 0.0
		var at: float = NAN
		for e: Vector4 in q:
			if e.x >= end_t - T_EPS or absf(e.w - e.z) > W_EPS:
				continue
			var held: float = minf(e.y, wake) - maxf(e.x, from)
			if held > T_EPS and held >= best - T_EPS:
				best = held
				at = e.z
		var town: String = ""
		if not is_nan(at) and MapTownZone.in_run(zone, at):
			town = _owner_id(path, zone, at)
		out.append({"night": night, "town": town, "w": 0.0 if is_nan(at) else at})
		night += DAY_MIN
	return out


#Settlement id of the town zone owner at path w, else of the ends of the zone run holding w; "" when none has one.
static func _owner_id(path: Dictionary, zone: PackedVector2Array, w: float) -> String:
	var tz: MapTownZone = MapTownZone.load_default()
	if tz == null:
		return ""
	var probes: Array[float] = [w]
	for s: Vector2 in zone:
		if w >= s.x - MapTownZone.EXIT_EPS and w <= s.y + MapTownZone.EXIT_EPS:
			probes.append_array([s.x, s.y])
	for p: float in probes:
		var o: int = tz.owner_at(point_at(path, p))
		if o >= 0:
			return MapSettlements.load_default().id_of(o)
	return ""


#Image px of path at path w, interpolated between its points.
static func point_at(path: Dictionary, at: float) -> Vector2:
	var pts: PackedVector2Array = path.get("pts", PackedVector2Array())
	var w: PackedFloat32Array = path.get("w", PackedFloat32Array())
	if pts.is_empty() or w.size() != pts.size():
		return Vector2.ZERO
	if pts.size() == 1:
		return pts[0]
	var j: int = clampi(w.bsearch(at, true), 1, pts.size() - 1)
	var dw: float = w[j] - w[j - 1]
	return pts[j - 1].lerp(pts[j], clampf((at - w[j - 1]) / dw, 0.0, 1.0) if dw > 0.0 else 1.0)


#Night halt lists of the trip trip_in describes (the packable fields of a map party link and its depart minute): side 0
#the leg out, side 1 the leg home from back_start. Each part of the side with a night plan adds its nights, and a night
#two parts share keeps the later part's entry; a trip the map cannot place gives none. The leg out routes only its own
#side; the leg home routes both, since the trip is placed by its route out.
static func trip_halts(trip_in: Dictionary, side: int, back_start: int = -1) -> Array[Dictionary]:
	var link: Dictionary = _trip_link(trip_in, side, back_start)
	if link.is_empty():
		return []
	var job: Dictionary = MapMercVehicles.trip_job(link, _routed_sides(side))
	while MapMercVehicles.trip_step(job):
		pass
	return _planned_halts(_job_vehicles(link, job), link, side)


#trip_halts with a FrameSlicer checkpoint after each map table the build reads is loaded, after each route measure,
#dressing and chain part of the trip, after each cover step of its merc train parts and before its night plans, so an
#armed caller spreads the build over frames; the list equals trip_halts.
static func trip_halts_sliced(trip_in: Dictionary, side: int, back_start: int = -1) -> Array[Dictionary]:
	var link: Dictionary = _trip_link(trip_in, side, back_start)
	if link.is_empty():
		return []
	var loads: Array[Callable] = [func() -> void: MapTownZone.load_default(), func() -> void: MapSettlements.load_default(),
		func() -> void: MapMercVehicles.zones(), func() -> void: MapMercVehicles.spans(),
		func() -> void: MapMercVehicles.points(), func() -> void: MapData.routes(),
		func() -> void: MapData.baked_image(&"rail_mask")]
	for load_table: Callable in loads:
		await FrameSlicer.checkpoint()
		load_table.call()
	var job: Dictionary = MapMercVehicles.trip_job(link, _routed_sides(side))
	await FrameSlicer.checkpoint()
	while MapMercVehicles.trip_step(job):
		await FrameSlicer.checkpoint()
	await FrameSlicer.checkpoint()
	var mv: MapMercVehicles = _job_vehicles(link, job)
	var covers: Dictionary = mv.cover_job(link)
	while mv.cover_step(covers):
		await FrameSlicer.checkpoint()
	await FrameSlicer.checkpoint()
	return _planned_halts(mv, link, side)


#Route sides (MapMercVehicles.trip_job bits) the halt list of side needs.
static func _routed_sides(side: int) -> int:
	return 1 if side == 0 else 3


#Map vehicles holding the trip of the finished trip job of link.
static func _job_vehicles(link: Dictionary, job: Dictionary) -> MapMercVehicles:
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.take_trip(link, job)
	return mv


#Halt list of side from the night plans of link on mv.
static func _planned_halts(mv: MapMercVehicles, link: Dictionary, side: int) -> Array[Dictionary]:
	mv.plan_trips([link])
	return side_halts(mv.planned_legs(0), side)


#Halt list of side from planned legs (MapMercVehicles.planned_legs): the nights of each leg of the side in seg order,
#and a night two legs share keeps the entry of the later leg, the one the party is on when that night settles.
static func side_halts(legs: Array[Dictionary], side: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Dictionary in legs:
		if int(l["seg"]) % 2 != side:
			continue
		for h: Dictionary in halts_of(l["plan"], l["path"], int(l["start"]), int(l["span"])):
			if not out.is_empty() and int(out[out.size() - 1]["night"]) == int(h["night"]):
				out[out.size() - 1] = h
			else:
				out.append(h)
	return out


#Map party link of the trip trip_in describes under entry id 0 for side; empty when trip_in has no depart minute or
#side 1 has no back_start.
static func _trip_link(trip_in: Dictionary, side: int, back_start: int) -> Dictionary:
	if trip_in.is_empty() or (side == 1 and back_start < 0) or int(trip_in.get("depart", -1)) < 0:
		return {}
	var run: ActiveRun = ActiveRun.new()
	run.depart_minute = int(trip_in.get("depart", -1))
	var link: Dictionary = trip_in.duplicate()
	link["mode"] = String(trip_in.get("travel_mode", ""))
	link["entry_id"] = 0
	link["run"] = run
	link["back_start"] = back_start if side == 1 else -1
	return link
