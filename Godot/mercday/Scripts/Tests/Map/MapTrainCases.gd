class_name MapTrainCases extends RefCounted
#Cases for MapVehicleTests: rail, dwells, fold, night halt, junction curves.
const CELL: float = 4.0
const TOL: float = 0.01
const DW: float = MapVehicleConst.DWELL_TRAIN_MIN * 1.0
static func run_all(res: Dictionary, host: Node) -> void:
	var kpm: float = MapVehicleConst.km_per_min("train"); var lkm: float = MapConst.km(MapTrainConsist.length_px())
	var halt: MapVehicleTimetable = _line(PackedFloat32Array([0.0, lkm * 0.5 + 570.0 * kpm, lkm + 670.0 * kpm]), kpm)
	var long: MapVehicleTimetable = _line(PackedFloat32Array([0.0, lkm + 1000.0 * kpm]), kpm)
	_night_halt(res, halt, long, lkm + 570.0 * kpm); _merc_rail_leg(res); _sound(res, host)
	_sim_ease(res, host, long); _stand_fold_and_return(res, long, kpm, lkm)
	if not ["vehicle_routes", "rail_aligned", "rail_junctions", "route_network", "vehicle_zones", "station_list",
			"settle_layout"].all(func(k: String) -> bool: return MapTestFixtures.require_baked(res, k)):
		return
	var t: MapVehicleTimetable = MapVehicleTimetable.load_default()
	var ends: Array[Vector2] = []
	var grid: Dictionary = rail_grid(ends)
	var net: RouteNetwork = RouteNetwork.load_baked()
	var rows: Array = range(t.count()).filter(func(i: int) -> bool: return str(t.row(i).get("kind", "")) == "train")
	TestFixtures.check(res, "baked timetable has 2 train rows", rows.size() == 2 and net != null, "%d" % rows.size())
	if rows.size() == 2 and net != null:
		_baked_cars_and_dwells(res, t, rows, grid, lkm); _train_curve_ends(res, net, grid, ends)
		_zones_not_shared(res, t, rows)
		_station_holds(res, t, rows, lkm); _engine_steps_and_chords(res, t, rows, grid, ends)
		_junction_curves(res, t, rows, net)
#Straight train row along +x from map px 0 over stops (km), or out to top / 2 and back when fold; minute 0 is DEPART_CLOCK.
static func _line(stops: PackedFloat32Array, kpm: float, fold: bool = false) -> MapVehicleTimetable:
	var seg: PackedFloat32Array = VehicleTimetable.shuttle(stops, kpm, MapVehicleConst.DWELL_TRAIN_MIN)
	var top: float = stops[stops.size() - 1]; var x: float = top / MapConst.KM_PER_PX
	var cyc: int = ceili(VehicleTimetable.end_minute(seg))
	var row: Dictionary = {"kind": "train", "livery": "copper", "cycle_min": cyc, "offset_min": VehicleTimetable.DEPART_CLOCK,
		"cum_km": [0.0, top * 0.5, top] if fold else [0.0, top],
		"path": [0.0, 0.0, x * 0.5, 0.0, 0.0, 0.0] if fold else [0.0, 0.0, x, 0.0], "seg": Array(seg)}
	return MapVehicleTimetable.from_data({"period_min": cyc, "vehicles": [row]})
#px from map point q to the nearest rail_aligned segment in the grid; INF past r cells, then retried at far cells.
static func _dist(g: Dictionary, q: Vector2, far: int = 1, r: int = 1) -> float:
	var c: Vector2i = Vector2i((q / CELL).floor()) - Vector2i(r, r); var best: float = INF
	for d: int in (2 * r + 1) * (2 * r + 1):
		var list: PackedVector2Array = g.get(c + Vector2i(d % (2 * r + 1), floori(d / (2.0 * r + 1.0))), PackedVector2Array())
		for k: int in range(0, list.size() - 1, 2):
			best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, list[k], list[k + 1])))
	return best if is_finite(best) or r >= far else _dist(g, q, far, far)
#rail_aligned segment pairs keyed by the CELL of their mid in map px; line ends (not junction lines) go to ends.
static func rail_grid(ends: Array[Vector2]) -> Dictionary:
	var aligned: Array = JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + "rail_aligned.json"))
	var grid: Dictionary = {}
	for line: Dictionary in aligned:
		var p: PackedVector2Array = Transform2D(0.0, MapSpace.img_to_map(Vector2.ZERO)) * RouteRail.flat_pts(
			line.get("pts", []))
		ends.append_array([p[0], p[p.size() - 1]] if not p.is_empty() and not line.has("junction") else [])
		for k: int in range(1, p.size()):
			var key: Vector2i = Vector2i(((p[k - 1] + p[k]) * 0.5 / CELL).floor())
			grid[key] = (grid.get(key, PackedVector2Array()) as PackedVector2Array) + PackedVector2Array([p[k - 1], p[k]])
	return grid
static func _baked_cars_and_dwells(res: Dictionary, t: MapVehicleTimetable, rows: Array, grid: Dictionary, lkm: float) -> void:
	var o: Vector2 = MapSpace.map_to_img(Vector2.ZERO)
	var worst: float = 0.0
	var n: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])  #flips, dwells off a station, dwells, spikes
	var sl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + "station_list.json"))
	for i: int in rows:
		var r: Dictionary = t.row(i); var off: int = int(r.get("offset_min", 0))
		for m: int in range(off, off + t.cycle_of(i), 5):
			for c: Vector3 in t.pose_at(i, m).get("cars", PackedVector3Array()):
				worst = maxf(worst, _dist(grid, Vector2(c.x, c.y) - o))
		var st: Array = stands(r, sl.get("stops", []), lkm)
		var seg: Array = r.get("seg", [])
		for q: int in range(0, seg.size() - 3, 4):
			var t0: int = off + ceili(float(seg[q])); var t1: int = off + floori(float(seg[q + 1]))
			if float(seg[q + 2]) != float(seg[q + 3]) or t1 < t0: continue
			var e: int = dwell_end(seg, q, t1)
			var h: float = float(t.pose_at(i, e)["heading"])
			var turn: float = absf(angle_difference(h, float(t.pose_at(i, t1 + 1)["heading"]))) if e == t1 else 0.0
			n[0] += int(not (t.pose_at(i, t0)["img"] as Vector2).is_equal_approx(t.pose_at(i, e)["img"])
				or absf(angle_difference(
				float(t.pose_at(i, t0)["heading"]), h)) > 1e-4 or turn > 0.5)
			if absf(float(seg[q + 1]) - float(seg[q]) - DW) > 0.01: continue
			n[1] += int(not st.any(func(s: float) -> bool: return absf(float(seg[q + 2]) - s) <= MapConst.km(1.0)))
			n[2] += 1
		var p: PackedFloat32Array = PackedFloat32Array(r.get("path", []) as Array)
		for j: int in range(2, p.size() - 3, 2):
			var u: Vector2 = Vector2(p[j] - p[j - 2], p[j + 1] - p[j - 1])
			var v: Vector2 = Vector2(p[j + 2] - p[j], p[j + 3] - p[j + 1])
			n[3] += int(u != Vector2.ZERO and v != Vector2.ZERO and absf(u.angle_to(v)) > deg_to_rad(120.0)
				and not Vector2(p[j - 2], p[j - 1]).is_equal_approx(Vector2(p[j + 2], p[j + 3])))
	TestFixtures.check(res, "car centres within 1 px of rail_aligned all cycle", worst <= 1.0, "worst %.3f px" % worst)
	TestFixtures.check(res, "no move and no heading change in any dwell, to the minute before a fold jump", n[0] == 0,
		"%d dwells" % n[0])
	TestFixtures.check(res, "each 60 min dwell centres the consist on a station pass or holds a terminus, both runs",
		n[1] == 0 and n[2] >= 4, "%d of %d dwells off a station" % [n[1], n[2]])
	TestFixtures.check(res, "no vertex turn over 120 deg on either train path (fold vertex exempt)", n[3] == 0,
		"%d spikes" % n[3])
static func _own(r: Dictionary) -> PackedStringArray:  #station keys of the TRAINS row of r's livery, none when absent
	var lv: String = str(r.get("livery", ""))
	return PackedStringArray((BakeVehicleRoutes.TRAINS.filter(func(t: Array) -> bool: return t[0] == lv) + [[lv]])[0].slice(1))
#Stand km of each stop of row r over the station records stops, for a consist lkm long.
static func stands(r: Dictionary, stops: Array, lkm: float) -> Array:
	var ks: Array = Array(MapTrainConsist.stops_km(r, stops, _own(r)))
	return ks.map(func(s: float) -> float: return MapTrainConsist.stand_km(s, ks[0] + lkm, ks.back()))
#Last minute t1 of the hold quad at q, one earlier when a zero-minute jump follows it.
static func dwell_end(seg: Array, q: int, t1: int) -> int:
	return t1 - int(q + 7 < seg.size() and seg[q + 5] <= seg[q + 4] and seg[q + 6] != seg[q + 7])
static func _night_halt(res: Dictionary, halt: MapVehicleTimetable, long: MapVehicleTimetable, at_km: float) -> void:
	var o: Vector2 = MapSpace.map_to_img(Vector2.ZERO); var bad: Vector3i = Vector3i.ZERO
	var h: Dictionary = halt.pose_at(0, 1295); var k: float = float(h["km"]); var night: Dictionary = long.pose_at(0, 1795)
	for m: int in range(1200, 1925, 5):
		for c: Vector3 in halt.pose_at(0, m)["cars"] + long.pose_at(0, m)["cars"]:
			bad.x += int(absf(c.y - o.y) > 1.0 or c.x < o.x - 1.0)
		if m >= 1320 and m < 1800:
			bad.y += int(not (halt.pose_at(0, m)["img"] as Vector2).is_equal_approx(h["img"]))
			var p: Dictionary = long.pose_at(0, m)
			var mv: bool = p["moving"]
			var lo: bool = float(p["km"]) < long._cums[0][1] - TOL
			bad.z += int(mv != lo or (m == 1320 and not mv)
				or (not mv and not (p["img"] as Vector2).is_equal_approx(night["img"])))
	TestFixtures.check(res, "21:30 arrival stands at the station 22:00-06:00 and resumes from that pose; cars on the line",
		bad.x + bad.y == 0 and absf(k - at_km) <= MapConst.km(1.0),
		"off %d moved %d km %.3f want %.3f" % [bad.x, bad.y, k, at_km])
	TestFixtures.check(res, "22:00 between stations: runs on to the next station, then stands to 06:00", bad.z == 0
		and absf(float(night["km"]) - long._cums[0][1]) <= TOL, "off %d stand km %.3f" % [bad.z, night["km"]])
#Merc trip: a 30 min road leg to station a, then a 600 min rail leg on an L curve to the station at (100, 102).
static func _merc_rail_leg(res: Dictionary) -> void:
	var a: Vector2 = Vector2(10.0, 0.0)
	var curve: PackedVector2Array = PackedVector2Array([a])
	for k: int in range(3, 51): curve.append(Vector2(minf(k * 4.0, 100.0), maxf(k * 4.0 - 100.0, 0.0)))
	curve.append(Vector2(100.0, 102.0))
	var pts: PackedVector2Array = PackedVector2Array([Vector2.ZERO]); var w: PackedFloat32Array = PackedFloat32Array([0.0])
	MapMercVehicles._append(pts, w, PackedVector2Array([Vector2.ZERO, a]), 30.0)
	var ia: int = pts.size() - 1
	MapMercVehicles._append(pts, w, curve, 600.0)
	var path: Dictionary = {"pts": pts, "w": w, "rails": [MapMercVehicles._rail_span(curve.slice(1, curve.size() - 1), a,
		curve[curve.size() - 1], ia, pts.size() - 1)]}
	var bad: Vector2i = Vector2i.ZERO; var rl: Dictionary = path["rails"][0]; var cm: PackedFloat32Array = rl["cum"]
	for n: int in 101:
		var r: Dictionary = MapMercVehicles._on_rail(path, float(n) / 100.0)
		bad.y += int(r.is_empty())
		for c: Vector3 in r.get("cars", PackedVector3Array()):
			bad.x += int(minf(absf(c.y), absf(c.x - 100.0)) > 1.0 or c.x < 11.0 or c.y > 101.0)
	var tip: Vector3 = MapMercVehicles._on_rail(path, 1.0).get("tip", Vector3.INF); var ln: float = MapTrainConsist.length_px()
	var want: Vector2 = MapTrainConsist._point(rl["pts"], cm, clampf(float(rl["sb"]) + ln * 0.5, ln, cm[cm.size() - 1]))
	TestFixtures.check(res, "merc rail leg: cars on the rail at every g, road leg on a coach, consist centred on the station",
		bad == Vector2i(0, 5) and Vector2(tip.x, tip.y).distance_to(want) <= 1.0, "off %d road %d tip %s" % [bad.x, bad.y, tip])
static func _sim_ease(res: Dictionary, host: Node, long: MapVehicleTimetable) -> void:
	var clock: ClockRunner = MapTestFixtures.node(host, ClockRunner.new()) as ClockRunner
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	var snap: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(long, MapVehicleZones.new(), null)
	snap.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), null)
	for s: MapVehicleSim in [sim, snap]: s.bind_clock(clock)
	var tick: Callable = func(s: MapVehicleSim, a: int, b: int) -> bool:
		s.refresh(a, true)
		clock.ticked.emit(a, b)
		return s.is_processing()
	var settle: Callable = func() -> void:
		sim._pass_frame = -1
		sim._process(MapVehicleSim.EASE_MAX_S * 2.0)
	var got: Array[bool] = [tick.call(sim, 700, 760), tick.call(sim, 1080, 1200)]
	settle.call()
	for a: int in range(1200, 1920, 120):
		clock.ticked.emit(a, a + 120)
		settle.call()
	got.append((sim.poses()[0]["img"] as Vector2).is_equal_approx(long.pose_at(0, 1920)["img"]) and not sim.is_processing())
	got.append_array([tick.call(sim, 1200, 1320), tick.call(snap, 10, 40) and not tick.call(snap, 40, 190)])
	TestFixtures.check(res, "departure eases; seven 120 minute ticks from 18:00 to 08:00 ease and land on the target pose",
		got[0] and got[1] and got[2], "depart, ease, land %s" % [got.slice(0, 3)])
	TestFixtures.check(res, "ticked(1200, 1320) eases from 20:00; ticked(40, 190), a tick above 120, still snaps",
		got[3] and got[4], "night ease, snap %s" % [got.slice(3)])
	for s: MapVehicleSim in [sim, snap]: s.unbind_clock()
	for n: Node in [snap, sim, clock]: MapTestFixtures.drop(n)
static func _train_curve_ends(res: Dictionary, net: RouteNetwork, grid: Dictionary, ends: Array[Vector2]) -> void:
	var at: Dictionary = {}; var bad: Vector3i = Vector3i.ZERO
	for e: RouteEdge in net.edges:
		var n: int = e.curve.point_count if e.mode_mask == RouteEdge.MODE_TRAIN and e.curve != null else 0
		for k: int in n:
			var q: Vector2 = Vector2(e.curve.get_point_position(k).x, e.curve.get_point_position(k).z)
			bad.y += int(_dist(grid, q) > 0.5)
			var node: int = e.a if k == 0 else (e.b if k == n - 1 else -1)
			if node < 0: continue
			bad.x += int(ends.all(func(s: Vector2) -> bool: return s.distance_to(q) > 0.01))
			bad.z += int((at.get(node, q) as Vector2).distance_to(q) > 0.01)
			at[node] = at.get(node, q)
	TestFixtures.check(res, "TRAIN curve ends on rail_aligned end samples, points within 0.5 px, one end point per station",
		bad == Vector3i.ZERO and not at.is_empty(), "ends off %d points off %d stations split %d" % [bad.x, bad.y, bad.z])
static func _zones_not_shared(res: Dictionary, t: MapVehicleTimetable, rows: Array) -> void:
	var zones: MapVehicleZones = MapVehicleZones.load_default(); var seen: Array[Dictionary] = [{}, {}]
	for n: int in (2 if zones != null else 0):
		var sp: PackedFloat32Array = VehicleTimetable.zone_spans(t.row(rows[n])["path"], t.row(rows[n])["cum_km"], zones)
		for k: int in range(0, sp.size() - 2, 3): seen[n][int(sp[k])] = true
	var both: int = seen[0].keys().filter(func(z: int) -> bool: return seen[1].has(z)).size()
	TestFixtures.check(res, "no zone is touched by both ambient trains", zones != null and both == 0, "shared %d" % both)
#Zero-minute jump quads with a quad each side as (seg offset, km0, km1, 1 when both sides are DW / 2 holds).
static func _jumps(s: PackedFloat32Array) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for q: int in range(4, s.size() - 7, 4):
		if s[q + 1] <= s[q] and s[q + 2] != s[q + 3]: out.append(Vector4(q, s[q + 2], s[q + 3], float(s[q - 2] == s[q - 1]
			and s[q + 6] == s[q + 7] and absf(s[q - 3] - s[q - 4] - DW * 0.5) <= 0.01
			and absf(s[q + 5] - s[q + 4] - DW * 0.5) <= 0.01)))
	return out
#Path km of each fold vertex of row i, where the path comes back on itself.
static func folds(t: MapVehicleTimetable, i: int) -> Array[float]:
	var out: Array[float] = []
	var pts: PackedVector2Array = t._paths[i]
	for j: int in range(1, mini(pts.size(), t._cums[i].size()) - 1):
		if pts[j - 1].is_equal_approx(pts[j + 1]):
			out.append(t._cums[i][j])
	return out
#px between the engine's bogies.
static func engine_chord() -> float:
	return float(MapTrainConsist.LEN[&"engine"]) * MapTrainConsist.KP * MapTrainConsist.BOGIE
static func _station_holds(res: Dictionary, t: MapVehicleTimetable, rows: Array, lkm: float) -> void:
	var lay: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + "settle_layout.json"))
	var sl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + "station_list.json"))
	var kits: Array = (sl.get("stations", []) as Array).filter(func(s: Dictionary) -> bool:
		return s.get("source", "") == "label")
	for s: Dictionary in [{"buildings": lay.get("stations", [])}] + (lay.get("sites", []) as Array):
		for b: Dictionary in (s.get("buildings", []) as Array).filter(func(e: Dictionary) -> bool:
				return e.get("gen") == "station"):
			kits.append({"x": float(b["x"]), "z": float(b["z"]) - float(b["d"]) / 2.0})
	var bad: Vector4i = Vector4i.ZERO  #passes failed, passes, terminus holds off the kit, terminus holds
	var cop: Vector4i = Vector4i(-1, -1, -1, 0)  #jumps of L, fold vertices, cycle_min, straddles
	var own_bad: Vector2i = Vector2i.ZERO  #stations failed, own stations checked
	for i: int in rows:
		var seg: PackedFloat32Array = t._segs[i]
		var ks: PackedFloat32Array = MapTrainConsist.stops_km(t.row(i), kits)
		var hi: float = ks[ks.size() - 1]
		var hs: Array[Vector3] = []  #front km, minutes and start minute of each hold (after tf on the back run)
		for q: int in VehicleTimetable.holds(seg):
			hs.append(Vector3(seg[q * 4 + 2], seg[q * 4 + 1] - seg[q * 4], seg[q * 4]))
		var tf: float = hs.reduce(func(a: float, h: Vector3) -> float:
			return minf(a, h.z if absf(h.x - hi) <= TOL else INF), INF)
		var fk: Array[float] = folds(t, i)
		var kk: Array[float] = []
		for rec: Dictionary in kits:
			var p: Vector2 = MapSpace.img_to_map(Vector2(float(rec["x"]), float(rec["z"])))
			t._at(i, MapTrainConsist.near(t._paths[i], t._cums[i], p))
			if t._pt.distance_to(p) <= MapTrainConsist.STOP_PX:
				kk.append(MapTrainConsist.near(t._paths[i], t._cums[i], p))
		var js: Array[Vector4] = _jumps(seg)
		for at: int in range(1, ks.size() - 1):
			if ks[at] == ks[at - 1]:
				continue
			var k: float = ks[at]
			var f: float = MapTrainConsist.stand_km(k, lkm, hi)
			var g: Array = fk.filter(func(e: float) -> bool: return (k <= e and f >= e - TOL) or (k > e and f <= e + lkm + TOL))
			var ok: bool = hs.any(func(h: Vector3) -> bool: return absf(h.x - f) <= TOL and h.y >= DW - 0.01)
			if not g.is_empty():
				ok = (js.filter(func(w: Vector4) -> bool: return (w.w == 1.0 and absf(minf(w.y, w.z) - float(g[0]))
					<= TOL)).size() == 2 and kk.any(func(e: float) -> bool: return absf(e - float(g[0])) <= lkm + 0.5))
			elif f > lkm + TOL and f < hi - TOL:
				ok = hs.reduce(func(a: int, h: Vector3) -> int: return a | (int(absf(h.y - DW)
					<= 0.01 and absf(h.x - lkm * 0.5 - k) <= lkm * 0.25) << int(h.z > tf)), 0) == 3
			bad += Vector4i(int(not ok), 1, 0, 0)
		for h: Vector3 in hs.filter(func(v: Vector3) -> bool: return absf(v.x - lkm) <= TOL or absf(v.x - hi) <= TOL):
			bad += Vector4i(0, 0, int(not kk.any(func(e: float) -> bool: return e >= h.x - lkm - 0.5 and e <= h.x + 0.5)), 1)
		var own: PackedStringArray = _own(t.row(i))
		var base: int = MapTrainConsist.stops_km(t.row(i), [], own).size()  #0, fold vertices twice, total
		for rec: Dictionary in sl.get("stops", []):
			var p: Vector2 = MapSpace.img_to_map(Vector2(float(rec["x"]), float(rec["z"])))
			var kn: float = MapTrainConsist.near(t._paths[i], t._cums[i], p)
			t._at(i, kn)
			var d: float = t._pt.distance_to(p)
			var mine: bool = own.has(str(rec.get("key", "")))
			if (d > (MapTrainConsist.OWN_PX if mine else INF) or (not mine and d <= MapTrainConsist.STOP_PX)
					or (mine and fk.any(func(v: float) -> bool: return absf(kn - v) <= lkm))):
				continue
			var c: int = MapTrainConsist.stops_km(t.row(i), [rec], own).size()
			var mh: Array = hs.filter(func(h: Vector3) -> bool:
				return h.y >= DW - 0.01 and kn >= h.x - lkm - 0.5 and kn <= h.x + 0.5)
			var hb: int = mh.reduce(func(a: int, h: Vector3) -> int: return (a | int(h.z <= tf or absf(h.x - lkm) <= TOL)
				| (int(h.z >= tf) << 1)), 0)
			own_bad += Vector2i(int((c != base) if not mine else (hb != 3 or (c == base and kn > MapTrainConsist.EPS
				and kn < hi - MapTrainConsist.EPS))), int(mine))
		if str(t.row(i).get("livery", "")) != "copper":
			continue
		cop = Vector4i(js.size() if js.all(func(w: Vector4) -> bool: return absf(absf(w.z - w.y) - lkm) <= TOL) else -1,
			fk.size(), t.cycle_of(i) if t.cycle_of(i) == ceili(VehicleTimetable.end_minute(seg)) else -1, 0)
		for m: int in (range(t._offsets[i], t._offsets[i] + cop.z, 1) if fk.size() == 1 else []):
			cop.w += int(float(t.pose_at(i, m)["km"]) > fk[0] + TOL and float(t.pose_at(i, m)["km"]) - lkm < fk[0] - TOL)
	TestFixtures.check(res, "each station within 20 px holds 60 min out and back inside the consist", bad.x == 0
		and bad.y > 0 and DW == 60.0, "%d of %d station passes without a 60 min hold out and back" % [bad.x, bad.y])
	TestFixtures.check(res, "every terminus hold stands over its end station kit", bad.z == 0 and bad.w > 0,
		"%d of %d terminus holds off the kit" % [bad.z, bad.w])
	TestFixtures.check(res, "copper fold: 2 jumps of L, whole-day cycle, one fold vertex, no straddle",
		cop == Vector4i(2, 1, cop.z, 0) and cop.z > 0 and cop.z % 1440 == 0, "jumps, folds, cycle, straddles %s" % [cop])
	TestFixtures.check(res, "own stations within OWN_PX hold 60 min out and back; no other station past STOP_PX stops",
		own_bad.x == 0 and own_bad.y > 0, "%d stations failed, %d own stations checked" % [own_bad.x, own_bad.y])
static func _engine_steps_and_chords(res: Dictionary, t: MapVehicleTimetable, rows: Array, grid: Dictionary,
		ends: Array[Vector2]) -> void:
	var o: Vector2 = MapSpace.map_to_img(Vector2.ZERO)
	var bad: Vector2i = Vector2i.ZERO  #steps or turns over the limit, cars unmeasured or over 1 px near a node or overall
	var chord: float = engine_chord()
	var lkm: float = MapConst.km(MapTrainConsist.length_px())
	var first: String = "none"
	var trail: Vector2i = Vector2i.ZERO  #minutes with the engine trailing, minutes checked
	for i: int in rows:
		var top: Vector4 = Vector4.ZERO  #max step, minute, map x, map y; per car the same with the chord offset
		var cars: Array[Vector4] = []
		cars.resize(MapTrainConsist.CARS.size())
		var near: Array[Vector4] = []  #per car max within 40 px of a node: offset, minute, map x, map y
		near.assign(cars.map(func(_v: Vector4) -> Vector4: return Vector4(-1.0, 0.0, 0.0, 0.0)))
		var tp: PackedVector2Array = t._paths[i]
		var pass_ends: Array = ends.filter(func(e: Vector2) -> bool: return minf(e.distance_to(tp[0]),
			e.distance_to(tp[tp.size() - 1])) > 1.0)  #termini have no corner; their trunk bends are mid-line
		var jm: Array = _jumps(t._segs[i]).map(func(w: Vector4) -> int: return t._offsets[i] + ceili(t._segs[i][int(w.x)]))
		var ne: int = 0  #exempt minutes: fold jumps and terminus arrivals
		var prev: Dictionary = t.pose_at(i, t._offsets[i] - 1)
		for m: int in range(t._offsets[i], t._offsets[i] + t.cycle_of(i)):
			var p: Dictionary = t.pose_at(i, m)
			var jump: float = (p["img"] as Vector2).distance_to(prev["img"])
			var turn: float = absf(angle_difference(float(prev["heading"]), float(p["heading"])))
			var ex: bool = jm.has(m) or (bool(prev["moving"]) and not bool(p["moving"]) and turn > PI / 2.0)
			ne += int(ex)
			bad.x += int(not ex and (jump > 3.0 or turn > PI / 2.0))
			var cs: PackedVector3Array = prev["cars"]
			var sv: Vector3 = (p["cars"] as PackedVector3Array)[0] - cs[0]
			var st: Vector2 = Vector2(sv.x, sv.y)
			if bool(prev["moving"]) and bool(p["moving"]) and st.length() >= 0.1:
				var dk: float = float(p["km"]) - float(prev["km"])
				t._at(i, float(prev["km"]) - (lkm if dk < 0.0 else 0.0) + signf(dk) * MapConst.km(1.0))
				var ds: Array = Array(cs).map(func(v: Vector3) -> float:
					return MapSpace.map_to_img(t._pt).distance_to(Vector2(v.x, v.y)))
				var lag: bool = cos(angle_difference(cs[0].z, st.angle())) <= 0.0 or ds.min() < ds[0]
				first = "%s minute %d" % [t.row(i)["livery"], m - 1] if lag and trail.x == 0 else first
				trail += Vector2i(int(lag), 1)
			prev = p
			if jump > top.x and not ex:
				top = Vector4(jump, m, (p["img"] as Vector2).x - o.x, (p["img"] as Vector2).y - o.y)
			var bs: PackedVector4Array = p["bogies"]
			for c: int in mini(bs.size(), cars.size()):
				var mid: Vector2 = (Vector2(bs[c].x, bs[c].y) + Vector2(bs[c].z, bs[c].w)) * 0.5 - o
				var d: float = _dist(grid, mid, 3)
				#A chord mid within one chord of a terminus end is exempt.
				var clear: bool = minf(mid.distance_to(tp[0]), mid.distance_to(tp[tp.size() - 1])) > chord
				if clear and not (d <= cars[c].x):
					cars[c] = Vector4(d, m, mid.x, mid.y)
				if not (d <= near[c].x) and pass_ends.any(func(e: Vector2) -> bool: return e.distance_to(mid) <= 40.0):
					near[c] = Vector4(d, m, mid.x, mid.y)
		print("NOTE %s engine max step %.2f px at minute %d map (%d,%d); %d exempt minutes" % [t.row(i)["livery"], top.x, top.y,
			top.z, top.w, ne])
		for c: int in cars.size():
			bad.y += int(near[c].x < 0.0 or not (near[c].x <= 1.0) or not (cars[c].x <= 1.0))
	TestFixtures.check(res, "engine never steps over 3 px or turns over 90 deg between minutes, both rows"
		+ " (fold jumps and terminus arrivals exempt)",
		bad.x == 0, "%d faults" % bad.x)
	TestFixtures.check(res, "chord mid within 1 px of the rail near nodes and overall, per car",
		bad.y == 0, "%d cars off" % bad.y)
	TestFixtures.check(res, "the engine leads every moving minute of one cycle, both rows",
		trail.x == 0 and trail.y > 0, "%d of %d minutes trailing, first %s" % [trail.x, trail.y, first])
#Train paths ride the junction curves clear of the nodes, length within 2% of the walk; then the merc rail legs.
static func _junction_curves(res: Dictionary, t: MapVehicleTimetable, rows: Array, net: RouteNetwork) -> void:
	var cs: Array[Dictionary] = MapRailJunctions.parse(MapRailJunctions.load(), MapSpace.map_to_img(Vector2.ZERO))
	var want: Dictionary = {"copper": {"Majii": 2, "Cypress": 2}, "slate": {"Alcazar": 1}}
	var bad: int = 0
	for i: int in rows:
		var lv: String = str(t.row(i)["livery"])
		var p: Array = Array(t._paths[i]); var g: Dictionary = {"near": INF}
		for c: Dictionary in cs:
			for s: String in want.get(lv, {}).keys().filter(func(w: String) -> bool: return w in str(c["node"])):
				g[s] = int(g.get(s, 0)) + _rides(p, c)
				g["near"] = p.reduce(func(a: float, v: Vector2) -> float: return minf(a, v.distance_to(c["at"])), g["near"])
		var lp: float = _len(t._paths[i]) / _len(BakeVehicleRoutes.train_walk(net,
			BakeVehicleRoutes.TRAINS[int(lv != "copper")]))
		bad += int(not want.has(lv) or not want[lv].keys().all(func(w: String) -> bool: return g.get(w, 0) == want[lv][w])
			or g["near"] <= 2.0 or absf(lp - 1.0) > 0.02)
		print("NOTE %s junction passes and nearest vertex to those nodes %s length %.4f of the unspliced walk" % [lv, g, lp])
	TestFixtures.check(res, "trains ride junction curves clear of nodes, length within 2%", bad == 0, "%d off" % bad)
	var n: Array = ["stn_Ushoroba_Station", "stn_Cypress_Junction", "stn_Fenwyn_Memorial_Station", "stn_Lavanta_Station"].map(
		func(k: String) -> int: return net.node_for_settlement(StringName(k)))
	var a: Array = Array(_merc_leg(net, n[0], n[1]))
	var on: Array = MapRailJunctions.parse(MapRailJunctions.load()).filter(func(e: Dictionary) -> bool: return (e["a"] + e["b"]
		in ["E01E03", "E03E01"] and _rides(a, e) > 0 and a.all(func(v: Vector2) -> bool: return v.distance_to(e["at"]) > 2.0)))
	var b: Vector2i = Vector2i(_merc_leg(net, n[2], n[3]).size(),
		int((Array(net.route(n[2], n[3], RouteEdge.MODE_TRAIN).edge_ids)
		if mini(n[2], n[3]) >= 0 else []).reduce(func(s: int, e: int) -> int: return s + net.edge(e).curve.point_count, 2)))
	TestFixtures.check(res, "merc rail leg rides the Majii E01/E03 curve clear of the node;"
		+ " Fenwyn to Lavanta keeps its plain edge points",
		on.size() == 1 and b.x == b.y and b.y > 2, "curves %d plain %d of %d points" % [on.size(), b.x, b.y])
	var turns: Array[String] = []  #station pairs whose merc rail leg turns over 100 deg: a reversal pair, no curve
	for x: int in net.nodes.size():
		for y: int in (range(x + 1, net.nodes.size()) if str(net.node(x).settlement_key).begins_with("stn_") else []):
			var lg: PackedVector2Array = _merc_leg(net, x, y if str(net.node(y).settlement_key).begins_with("stn_") else -1)
			if range(8, lg.size() - 8).any(func(k: int) -> bool: return absf((lg[k] - lg[k - 8]).angle_to(lg[k + 8]
					- lg[k])) > deg_to_rad(100.0)):
				turns.append("%s/%s" % [net.node(x).settlement_key, net.node(y).settlement_key])
	print("NOTE %d merc rail legs turn over 100 deg at a reversal pair: %s" % [turns.size(), turns])
static func _rides(p: Array, c: Dictionary) -> int:
	var cp: Array = Array(c["pts"])
	var on: bool = cp.all(func(q: Vector2) -> bool: return p.any(func(v: Vector2) -> bool: return v.distance_to(q) <= 1.0))
	return p.filter(func(v: Vector2) -> bool: return on and v.distance_to(cp[cp.size() >> 1]) <= 0.5).size()
static func _merc_leg(net: RouteNetwork, na: int, nb: int) -> PackedVector2Array:
	var img: Callable = func(k: int) -> Vector2: return MapSpace.map_to_img(Vector2(net.node(k).pos.x, net.node(k).pos.z))
	return PackedVector2Array() if mini(na, nb) < 0 else MapMercVehicles._leg_points(net, {"from_img": img.call(na),
		"to_img": img.call(nb), "mode": "rail", "from_node": na, "to_node": nb, "rate_key": "rail"})
static func _len(p: PackedVector2Array) -> float:
	return range(1, p.size()).reduce(func(s: float, k: int) -> float: return s + p[k - 1].distance_to(p[k]), 0.0)
static func _stand_fold_and_return(res: Dictionary, long: MapVehicleTimetable, kpm: float, lkm: float) -> void:
	var off: int = VehicleTimetable.DEPART_CLOCK; var n: Vector2i = Vector2i.ZERO
	var ks: Array = [0.0, lkm * 0.4, lkm * 0.8, lkm * 1.5, lkm * 2.2, lkm * 2.6, lkm * 3.0]
	var seg: PackedFloat32Array = VehicleTimetable.shuttle(PackedFloat32Array(ks), kpm, DW)
	for q: int in VehicleTimetable.holds(seg):
		if absf(seg[q * 4 + 1] - seg[q * 4] - DW) <= 0.01: n += Vector2i(1, int(not ks.any(func(k: float) -> bool: return absf(
			seg[q * 4 + 2] - clampf(k + lkm * 0.5, lkm, lkm * 3.0)) <= TOL)))
	TestFixtures.check(res, "stand rule: 8 holds of 60 min, 0.4 L stops merge into the termini, the rest centred",
		n == Vector2i(8, 0), "%d holds %d off centre" % [n.x, n.y])
	var big: float = lkm + 200.0 * kpm
	var ft: MapVehicleTimetable = _line(PackedFloat32Array([0.0, big, big, big * 2.0]), kpm, true)
	var fs: PackedFloat32Array = ft._segs[0]; var js: Array[Vector4] = _jumps(fs)
	var tip: Vector2 = MapSpace.map_to_img(Vector2(big / MapConst.KM_PER_PX, 0.0))
	var bad: int = int(js.size() != 2 or absf(js[0].z - js[0].y - lkm) > TOL or absf(js[1].y - js[1].z - lkm) > TOL)
	for w: Vector4 in js:
		var q: int = int(w.x)
		var a: Dictionary = ft.pose_at(0, off + ceili(fs[q]) - 1); var b: Dictionary = ft.pose_at(0, off + ceili(fs[q]))
		var e: Vector2 = a["img"]  #engine tip of a
		bad += int(w.w != 1.0 or VehicleTimetable.holds(fs).has(q >> 2) or e.distance_to(tip) > 1.0
			or absf(angle_difference(float(a["heading"]) + PI, float(b["heading"]))) > 0.05)
		for c: int in MapTrainConsist.CARS.size():
			var ca: Vector3 = (a["cars"] as PackedVector3Array)[c]; var cb: Vector3 = (b["cars"] as PackedVector3Array)[c]
			bad += int(absf(e.distance_to(Vector2(ca.x, ca.y)) - MapTrainConsist.offset_px(c)) > 0.05 or absf(e.distance_to(
				Vector2(cb.x, cb.y)) - MapTrainConsist.length_px() + MapTrainConsist.offset_px(c)) > 0.05)
		for m: int in range(ceili(fs[q - 4]), ceili(fs[q + 5])): bad += int(bool(ft.pose_at(0, off + m)["moving"]))
	TestFixtures.check(res, "fold: 2 zero-minute jumps of +L and -L between 30 min holds reverse the cars in place",
		bad == 0, "%d faults over %d jumps" % [bad, js.size()])
	var ls: PackedFloat32Array = long._segs[0]
	var fe: Vector2i = Vector2i(-1, -1)  #seg offsets of the far terminus hold and the next hold at lo
	for h: int in VehicleTimetable.holds(ls):
		if fe.x < 0 and absf(ls[h * 4 + 2] - long._cums[0][1]) <= TOL: fe.x = h * 4
		elif fe.x >= 0 and fe.y < 0 and absf(ls[h * 4 + 2] - lkm) <= TOL: fe.y = h * 4
	bad = int(fe.y < 0); var rq: int = maxi(fe.x, 0) + 4  #first run quad after the far terminus hold
	while rq + 4 < ls.size() and ls[rq + 2] == ls[rq + 3]: rq += 4
	for m: int in (range(off + ceili(ls[fe.x]), off + ceili(ls[fe.y]), 5) if bad == 0 else []):
		var p: Dictionary = long.pose_at(0, m)
		var want: Vector2 = MapSpace.map_to_img(Vector2((float(p["km"]) - lkm) / MapConst.KM_PER_PX, 0.0))
		bad += int((p["img"] as Vector2).distance_to(want) > 1.0 or absf(angle_difference(float(p["heading"]), PI)) > 1e-4)
	var mz: int = off + floori((ls[rq] + ls[rq + 1]) * 0.5)
	var zones: MapVehicleZones = MapVehicleZones.new()
	zones.add(Vector2((long.pose_at(0, mz)["km"] - lkm) / MapConst.KM_PER_PX - 8.0, 0.0), 2.0, MapVehicleZones.Kind.CROSSING)
	TestFixtures.check(res, "return run: engine at the low-km end, heading + PI, zone_ahead from the lead end",
		bad == 0 and bool(long.pose_at(0, mz)["moving"]) and long.zone_ahead(0, mz, zones) == 0, "%d bad samples" % bad)
	var r0: float = float(MapVehicleConst.NIGHT_HALT_FROM - off) * kpm
	seg = PackedFloat32Array()
	VehicleTimetable._run(seg, Vector2.ZERO, r0 + 200.0 * kpm, kpm, true,
		PackedFloat32Array([r0 - 20.0 * kpm, r0 + 20.0 * kpm]))
	var at: float = seg[VehicleTimetable.holds(seg)[0] * 4 + 2] if not VehicleTimetable.holds(seg).is_empty() else -1.0
	TestFixtures.check(res, "a 22:00 reach inside a no-stop span runs to the span end, then halts",
		absf(at - r0 - 20.0 * kpm) <= TOL, "halt at %.3f km, span end %.3f" % [at, r0 + 20.0 * kpm])
static func _sound_train(img: Vector2, moving: bool, id: int = 7) -> Dictionary:
	return {"img": img, "moving": moving, "kind": &"train", "id": id, "entry_id": -1}
#One train sound step: offer, then the step's tweens land.
static func _sound_step(ts: MapTrainSound, poses: Array, rect: Rect2, running: bool, cursor: Vector2) -> void:
	var dt: float = 1.0 / MapTrainSoundTuning.shared().step_hz
	ts.offer(poses, rect, 1.0, running, dt, cursor); ts.advance(dt)
#Train loop on the Vehicle bus: hearing, sine steps bounded by the rise and fall shares, horn level, cutoff rate, silence.
static func _sound(res: Dictionary, host: Node) -> void:
	_sound_tuning(res)
	var tn: MapTrainSoundTuning = MapTrainSoundTuning.shared()
	var rect: Rect2 = Rect2(0.0, 0.0, 400.0, 200.0); var c: Vector2 = rect.get_center()
	var centre: Dictionary = MapTrainSound.hearing(c, rect, 1.0, c)
	var no_hover: Dictionary = MapTrainSound.hearing(c, rect, 1.0)
	TestFixtures.check(res, "a train is full only centred under the cursor at full zoom, Low Gain without the cursor",
		is_equal_approx(float(centre["gain"]), 1.0) and is_equal_approx(float(no_hover["gain"]), tn.low_gain)
			and is_zero_approx(float(MapTrainSound.hearing(c, rect, 0.9, c)["gain"])), "%s %s" % [centre, no_hover])
	var ts: MapTrainSound = MapTrainSound.new(); host.add_child(ts); ts.rng.seed = 41
	var dt: float = 1.0 / MapTrainSoundTuning.shared().step_hz; var steps: int = int(ceil(tn.fade_in_sec / dt)) + 2
	var worst_in: float = 0.0; var prev: float = 0.0
	for i: int in steps:
		_sound_step(ts, [_sound_train(c, true)], rect, true, c)
		worst_in = maxf(worst_in, absf(ts.level() - prev))
		prev = ts.level()
	var full_lin: float = ts.player().volume_linear
	TestFixtures.check(res, "a hovered train rises by at most one Fade In Sec share per step to full gain under 0.65",
		ts.player().playing and is_equal_approx(ts.level(), 1.0) and worst_in <= 1.0 / (4.0 * tn.fade_in_sec) + 0.0001
			and is_equal_approx(full_lin, db_to_linear(tn.gain_db)) and full_lin < 0.65
			and ts.player().bus == MapAudioBuses.VEHICLE, "level %.2f worst %.3f vol %.3f" % [ts.level(), worst_in, full_lin])
	var worst_out: float = 0.0; prev = ts.level()
	for i: int in steps:
		_sound_step(ts, [_sound_train(c, true)], rect, true, MapTrainSound.NO_CURSOR)
		worst_out = maxf(worst_out, absf(ts.level() - prev)); prev = ts.level()
	TestFixtures.check(res, "hover out falls by at most one Fade Out Sec share per step to Low Gain",
		is_equal_approx(ts.level(), tn.low_gain) and worst_out <= dt / tn.fade_out_sec + 0.0001
			and worst_out > dt / tn.fade_in_sec, "level %.2f worst %.3f" % [ts.level(), worst_out])
	for i: int in steps:
		_sound_step(ts, [_sound_train(c, false)], rect, true, c)
	var stopped: bool = not ts.player().playing and is_zero_approx(ts.level())
	ts.offer([_sound_train(c, true)], rect, 1.0, true, dt, c)
	var horn_start: float = ts.horn_player().volume_linear; var horn_on: bool = ts.horn_player().playing
	ts.advance(tn.horn_rise_sec)
	var horn: float = ts.horn_player().volume_linear
	TestFixtures.check(res, "pulling away sounds a horn that rises from silence to Horn Db under the loop floor",
		stopped and horn_on and is_zero_approx(horn_start)
			and is_equal_approx(horn, tn.horn_floor * db_to_linear(tn.horn_db)),
		"stopped %s horn %s start %.3f at %.3f" % [stopped, horn_on, horn_start, horn])
	var loud: Array[String] = []
	for d: float in [0.3, 0.5, 0.75, 1.0]:
		for lv: float in [0.0, 0.25, 0.5, 1.0]:
			if linear_to_db(MapTrainSound.horn_volume(d, lv)) > linear_to_db(d * db_to_linear(tn.gain_db)) + 6.0:
				loud.append("%.2f/%.2f" % [d, lv])
	TestFixtures.check(res, "the horn is never louder than the loop level at departure plus 6 dB", loud.is_empty(), str(loud))
	ts.horn_player().stop()
	for i: int in steps:
		_sound_step(ts, [_sound_train(c, true)], rect, false, c)
	var paused: bool = not ts.player().playing
	for i: int in steps:
		_sound_step(ts, [{"img": c, "moving": true, "kind": &"coach", "id": 3, "entry_id": -1}], rect, true, c)
	TestFixtures.check(res, "a paused train or a coach is silent", paused and not ts.player().playing, "paused %s" % paused)
	ts.queue_free()
	var low: MapTrainSound = MapTrainSound.new(); host.add_child(low)
	_sound_step(low, [_sound_train(c, false, 9)], rect, true, MapTrainSound.NO_CURSOR)
	_sound_step(low, [_sound_train(c, true, 9)], rect, true, MapTrainSound.NO_CURSOR)
	TestFixtures.check(res, "a departure under Horn Min Depart gain sounds no horn", not low.horn_player().playing,
		str(low.horn_player().playing))
	var far: Vector2 = Vector2(rect.position.x + rect.size.x * 0.9, c.y); var worst_oct: float = 0.0
	var was: float = MapAudioBuses.cutoff(MapAudioBuses.VEHICLE)
	var blend: Tween = low._blend; var seen: Dictionary = low._seen; var moving: Dictionary = low._was_moving
	for i: int in steps:
		_sound_step(low, [_sound_train(far, true, 9)], rect, true, far)
		var now: float = MapAudioBuses.cutoff(MapAudioBuses.VEHICLE)
		worst_oct = maxf(worst_oct, absf(log(now / was) / log(2.0))); was = now
	TestFixtures.check(res, "the Vehicle cutoff moves at most Cutoff Octaves Per Sec per second",
		worst_oct <= tn.cutoff_octaves_per_sec * dt + 0.001 and was < MapAudioBuses.OPEN_HZ - 1.0,
		"worst %.3f oct, cutoff %.0f Hz" % [worst_oct, was])
	TestFixtures.check(res, "train steps reuse one blend tween and the same seen sets",
		blend != null and low._blend == blend and is_same(low._seen, seen)
			and is_same(low._was_moving, moving), "blend %s" % [low._blend == blend])
	low.horn_player().stop(); low.queue_free()
	var edge: Vector2 = c + Vector2(rect.size.x * 0.5 * tn.near, 0.0)
	var k: float = float(MapTrainSound.hearing(edge, rect, 1.0)["k"])
	TestFixtures.check(res, "a train at Near takes Far Depth of the low-pass, Far Hz at full depth",
		is_equal_approx(k, tn.far_depth) and (tn.far_depth < 1.0 or absf(MapTrainSound.cutoff_of(k) - tn.far_hz) <= 1.0),
		"k %.3f depth %.2f cutoff %.0f Hz" % [k, tn.far_depth, MapTrainSound.cutoff_of(k)])
#The train sound tuning sheet loads clean with every key; bad rows report errors and values clamp.
static func _sound_tuning(res: Dictionary) -> void:
	var rows: Array[Dictionary] = TsvReader.load_header_rows(MapTrainSoundTuning.TSV_PATH)
	var keys: Array = rows.map(func(d: Dictionary) -> String: return str(d.get("Key", "")).strip_edges())
	var t: MapTrainSoundTuning = MapTrainSoundTuning.from_rows(rows)
	var absent: Array = MapTrainSoundTuning.DEFAULTS.keys().filter(func(k: String) -> bool: return not keys.has(k))
	var same: Array = MapTrainSoundTuning.DEFAULTS.keys().filter(func(k: String) -> bool:
		return not is_equal_approx(float(t.params[k]), float(MapTrainSoundTuning.DEFAULTS[k])))
	TestFixtures.check(res, "the train sound tuning sheet loads clean, names every key and matches the defaults",
		t.errors.is_empty() and absent.is_empty() and same.is_empty(), "%s missing %s differ %s" % [t.errors, absent, same])
	var bad: MapTrainSoundTuning = MapTrainSoundTuning.from_rows([{"Key": "Low Gain", "Value": "3"},
		{"Key": "Bogus", "Value": "1"}, {"Key": "Fade In Sec", "Value": "x"}, {"Key": "Wrap Fade Sec", "Value": "2"}])
	TestFixtures.check(res, "bad train sound tuning rows report errors, values clamp and the wrap lead adds one step",
		bad.errors.size() == 2 and bad.low_gain == 1.0 and bad.fade_in_sec == 4.0 and is_equal_approx(bad.wrap_lead(4.0), 2.25),
		"%s gain %s fade %s lead %s" % [bad.errors, bad.low_gain, bad.fade_in_sec, bad.wrap_lead(4.0)])
