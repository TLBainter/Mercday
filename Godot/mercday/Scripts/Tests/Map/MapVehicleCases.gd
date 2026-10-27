class_name MapVehicleCases extends RefCounted
#Cases for MapVehicleTests: routes, zones, timetables, yields, rig relink, U-turns, bridges and picks; never writes Baked/.

const B: String = MapData.BAKED_DIR
const SRC: String = "res://Art/Map/Source/map-paths-railroad.json"
const FIX: String = "res://Scripts/Tests/Map/Fixtures/models_vehicles.json"
const CUT: Rect2 = Rect2(1150.0, 1363.0, 190.0, 107.0)
const TRAVEL_MIN: int = 3000


static func run_all(res: Dictionary, host: Node) -> void:
	_units_and_routes(res)
	_station_and_cut_data(res)
	_zones_and_period(res)
	_postman_walk(res)
	_coach_rate_and_clash(res)
	_timetable_poses(res)
	_ambient_yield(res, host)
	await _tick_snap_and_relink(res, host)
	_coach_turns_and_bridges(res)
	_crossing_yield(res, host)
	_zone_wait(res, host)


static func _find(rows: Array, want: String) -> Dictionary:
	for r: Variant in rows:
		if r is Dictionary and String((r as Dictionary).get("id", "")) == want:
			return r as Dictionary
	return {}


static func _units_and_routes(res: Dictionary) -> void:
	TestFixtures.check(res, "km(317.8) is 200", absf(MapConst.km(317.8) - 200.0) <= 0.01, str(MapConst.km(317.8)))
	TestFixtures.check(res, "px_of_km(25) is 39.73", absf(MapConst.px_of_km(25.0) - 39.73) <= 0.01,
		str(MapConst.px_of_km(25.0)))
	var net: RouteNetwork = MapData.routes()
	TestFixtures.check(res, "route network loads", net != null and not net.edges.is_empty(), "")
	if net == null:
		return
	var bad: int = 0
	for e: RouteEdge in net.edges:
		var pts: PackedVector3Array = PackedVector3Array()
		for k: int in (e.curve.point_count if e.curve != null else 0):
			pts.append(e.curve.get_point_position(k))
		var want: float = MapConst.km(RouteBuild.xz_len(pts))
		var tol: float = 1e-4 * maxf(1.0, maxf(absf(want), absf(e.length_km)))
		bad += 1 if pts.size() >= 2 and absf(e.length_km - want) > tol else 0
	TestFixtures.check(res, "every edge length_km is km of its curve", bad == 0,
		"%d of %d edges off" % [bad, net.edges.size()])


static func _station_and_cut_data(res: Dictionary) -> void:
	var kahf: Dictionary = _find(MapTestFixtures.baked_rows(res, "settlements", "settlements"), "stn_Kahfald_Station")
	TestFixtures.check(res, "stn_Kahfald_Station is a station", String(kahf.get("kind", "")) == "station",
		str(kahf.get("kind")))
	var src: Variant = MapTestFixtures.json(SRC)
	var line: Dictionary = _find((src as Dictionary).get("lines", []) if src is Dictionary else [], "E15")
	var baked: Dictionary = _find(MapTestFixtures.baked_rows(res, "rail_lines", "lines"), "E15")
	var note: String = String(line.get("note", ""))
	TestFixtures.check(res, "E15 note is TEMPORARY #990 and E15 is baked", note == "TEMPORARY #990" and not baked.is_empty(),
		note)
	var houses: Array = _find(MapTestFixtures.baked_rows(res, "settle_layout", "sites"), "set_marrigwani").get("buildings", [])
	var inside: int = 0
	var station: bool = false
	for b: Dictionary in houses:
		inside += 1 if CUT.has_point(Vector2(float(b["x"]), float(b["z"]))) else 0
		station = station or (String(b.get("kit", "")) == "station" and int(b["x"]) == 1266 and int(b["z"]) == 1354)
	TestFixtures.check(res, "no Marrigwani building in the cut box", houses.size() >= 120 and inside == 0,
		"%d of %d inside" % [inside, houses.size()])
	TestFixtures.check(res, "Marida station building kept at 1266,1354", station, "")


static func _zones_and_period(res: Dictionary) -> void:
	var zones: MapVehicleZones = MapVehicleZones.load_default() if MapTestFixtures.require_baked(res, "vehicle_zones") else null
	TestFixtures.check(res, "zones load with count > 0", zones != null and zones.count() > 0, "")
	if zones != null and zones.count() > 0:
		var bridges: Array = MapTestFixtures.baked_rows(res, "bridge_list", "bridges")
		var miss: int = 0
		for b: Dictionary in bridges:
			miss += 1 if zones.zone_at(MapSpace.img_to_map(Vector2(float(b["cx"]), float(b["cz"])))) < 0 else 0
		TestFixtures.check(res, "every bridge has a zone", not bridges.is_empty() and miss == 0,
			"%d of %d missing" % [miss, bridges.size()])
		TestFixtures.check(res, "zone_at at a zone centre", zones.zone_at(zones.center(0)) >= 0, "")
		TestFixtures.check(res, "zone_at off the map is -1", zones.zone_at(Vector2(-5000.0, -5000.0)) == -1, "")
	var d: Variant = MapTestFixtures.json(B + "vehicle_routes.json") \
		if MapTestFixtures.require_baked(res, "vehicle_routes") else null
	var doc: Dictionary = d as Dictionary if d is Dictionary else {}
	var rows: Array = doc.get("vehicles", [])
	var n: Vector3i = Vector3i.ZERO
	for r: Dictionary in rows:
		var cyc: int = int(r.get("cycle_min", 0))
		var train: bool = String(r.get("kind", "")) == "train"
		n.x += 0 if train else 1
		n.y += 1 if train else 0
		var seg: Array = r.get("seg", [])
		var e: float = 0.0
		for q: int in range(0, seg.size() - 3, 4): e = float(seg[q + 1]) if float(seg[q + 2]) != float(seg[q + 3]) else e
		n.z += 1 if cyc <= 0 or (not train and (cyc % 1440 != 0 or cyc - e < 1439.99 or cyc - e >= 2880.0)) else 0
	TestFixtures.check(res, "33 vehicles, 31 coach, 2 train", rows.size() == 33 and n.x == 31 and n.y == 2,
		"%d/%d/%d" % [rows.size(), n.x, n.y])
	TestFixtures.check(res, "road coverage 100", float(doc.get("road_covered", 0.0)) >= 99.999,
		str(doc.get("road_covered")))
	var cf: Variant = doc.get("conflicts", null)
	var per_ok: bool = int(doc.get("period_min", 0)) == MapVehicleConst.PERIOD_MIN and MapVehicleConst.PERIOD_MIN == 330 * 1440
	TestFixtures.check(res, "period 475200, every coach cycle is whole days, walk + 1 to 2 rest days", per_ok and n.z == 0,
		"%d bad cycles" % n.z)
	_coach_stand_limit(res, rows, str(cf))

#Longest run of standing minutes per coach row, walking the quads twice so the home rest runs on into the cycle start.
static func _coach_stand_limit(res: Dictionary, rows: Array, cf: String) -> void:
	var worst: Vector2 = Vector2(0.0, -1.0)
	var days: PackedInt32Array = PackedInt32Array()
	for r: Dictionary in rows:
		var seg: Array = r.get("seg", []) if String(r.get("kind", "")) == "coach" else []
		var run: float = 0.0
		for q: int in range(0, seg.size() * 2 - 3, 4):
			var o: int = q % seg.size()
			run = run + float(seg[o + 1]) - float(seg[o]) if float(seg[o + 2]) == float(seg[o + 3]) else 0.0
			worst = Vector2(run, float(r.get("id", -1))) if run > worst.x or worst.y < 0.0 else worst
		if not seg.is_empty(): days.append(floori(int(r.get("cycle_min", 0)) / 1440.0))
	TestFixtures.check(res, "every coach stands at most 2 days 2 h in a row", worst.y >= 0.0 and worst.x <= 3000.0,
		"longest stand %.0f min row %d; cycle days %s; conflicts %s" % [worst.x, worst.y, days, cf])


static func _postman_walk(res: Dictionary) -> void:
	var pts: Array = [Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 0, 100), Vector3(0, 0, 100), Vector3(50, 0, 50)]
	var specs: Array = [[0, 1, 2, 10.0], [1, 2, 2, 10.0], [2, 3, 2, 10.0], [3, 0, 2, 10.0], [0, 4, 2, 7.0], [4, 2, 2, 7.0]]
	var net: RouteNetwork = MapRouteUnitCases._net(pts, specs)
	var walk: PackedInt32Array = VehicleWalks.postman(net, PackedInt32Array([0, 1, 2, 3, 4, 5]), 0)
	var seen: Dictionary = {}
	for eid: int in _walk_edges(net, walk):
		seen[eid] = true
	TestFixtures.check(res, "postman walk closes at the start",
		walk.size() > 6 and walk[0] == 0 and walk[walk.size() - 1] == 0, str(walk))
	TestFixtures.check(res, "postman walk covers every edge", seen.size() == 6, "%d of 6" % seen.size())


#Edge per step of a node walk; parallel edges rotate by least use so each one is ridden.
static func _walk_edges(net: RouteNetwork, walk: PackedInt32Array) -> PackedInt32Array:
	var used: Dictionary = {}
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in range(1, walk.size()):
		var pick: int = -1
		for eid: int in net.graph(RouteEdge.MODE_CARAVAN).edges_at(walk[i - 1]):
			var e: RouteEdge = net.edge(eid)
			if e.other(walk[i - 1]) == walk[i] and (pick < 0 or int(used.get(eid, 0)) < int(used.get(pick, 0))):
				pick = eid
		if pick >= 0:
			used[pick] = int(used.get(pick, 0)) + 1
			out.append(pick)
	return out


static func _route(offset: int) -> Dictionary:
	return {"kind": "coach", "class": "pair", "cycle_min": 1440, "offset_min": offset, "cum_km": [0.0, 62.93, 125.86, 188.79],
		"path": [0.0, 0.0, 100.0, 0.0, 200.0, 0.0, 300.0, 0.0], "seg": [0.0, 300.0, 0.0, 188.79, 300.0, 1440.0, 188.79, 188.79]}


static func _coach_rate_and_clash(res: Dictionary) -> void:
	var cum: PackedFloat32Array = PackedFloat32Array([0.0, 45.0])
	var none: Array[Dictionary] = []
	var kpm: float = MapVehicleConst.km_per_min("coach")
	var seg: PackedFloat32Array = VehicleTimetable.build(cum, none, kpm, true, 0)
	var halt: float = 0.0
	for q: int in VehicleTimetable.holds(seg):
		halt += seg[q * 4 + 1] - seg[q * 4]
	var end: float = VehicleTimetable.end_minute(seg)
	TestFixtures.check(res, "coach rate is 45 km per day", absf(kpm * 1440.0 - 45.0) < 1e-6, str(kpm))
	TestFixtures.check(res, "45 km ends at 1920 with a 480 halt", absf(end - 1920.0) < 0.05 and absf(halt - 480.0) < 0.05,
		"end %.2f halt %.2f" % [end, halt])
	var plain: float = VehicleTimetable.end_minute(VehicleTimetable.build(cum, none, kpm, false, 0))
	TestFixtures.check(res, "without a halt it ends at 1440", absf(plain - 1440.0) < 0.05, str(plain))
	var zones: MapVehicleZones = MapVehicleZones.new()
	zones.add(Vector2(100.0, 0.0), 6.0, MapVehicleZones.Kind.JUNCTION)
	var hit: int = VehicleScheduleCheck.conflicts([_route(0), _route(0)], zones, 2880, 5)
	var clear: int = VehicleScheduleCheck.conflicts([_route(0), _route(720)], zones, 2880, 5)
	TestFixtures.check(res, "planted clash is found", hit > 0, "conflicts %d" % hit)
	TestFixtures.check(res, "offset routes do not clash", clear == 0, "conflicts %d" % clear)


static func _timetable_poses(res: Dictionary) -> void:
	var ok: bool = MapTestFixtures.require_baked(res, "vehicle_routes")
	var t: MapVehicleTimetable = MapVehicleTimetable.load_default() if ok else null
	TestFixtures.check(res, "timetable loads 33 rows", t != null and t.count() == 33, "")
	if t == null:
		return
	var bad: int = 0
	var halted: int = 0
	var trains: int = 0
	for i: int in t.count():
		var off: int = int(t.row(i).get("offset_min", 0))
		var cyc: int = t.cycle_of(i)
		var same: bool = (t.pose_at(i, off)["img"] as Vector2).is_equal_approx(t.pose_at(i, off + cyc)["img"])
		bad += 0 if same and (t.pose_at(i, 0)["img"] as Vector2).is_equal_approx(t.pose_at(i, cyc)["img"]) else 1
		if String(t.row(i).get("kind", "")) != "train":
			continue
		trains += 1
		var seg: Array = t.row(i).get("seg", [])
		for q: int in range(0, seg.size() - 3, 4):
			if float(seg[q + 2]) == float(seg[q + 3]) and float(seg[q + 1]) - float(seg[q]) > 4.0:
				halted += 0 if bool(t.pose_at(i, off + int((float(seg[q]) + float(seg[q + 1])) * 0.5))["moving"]) else 1
				break
	TestFixtures.check(res, "pose at minute 0 and cycle_min match", bad == 0, "%d rows differ" % bad)
	TestFixtures.check(res, "trains mid terminus dwell are not moving", trains == 2 and halted == 2,
		"%d of %d" % [halted, trains])


#The first of the first 120 settlements over 150 px from home that a caravan reaches and returns from.
static func target() -> Vector2:
	var d: Variant = MapTestFixtures.json(B + "settlements.json")
	var rows: Array = (d as Dictionary).get("settlements", []) if d is Dictionary else []
	var home: Vector2 = MapPartyLinks.home_img()
	for r: Dictionary in rows.slice(0, 120):
		var t: Vector2 = Vector2(float(r["x"]), float(r["z"]))
		if t.distance_to(home) > 150.0 and RouteMeasure.measure(home, t, "caravan")["ok"] \
				and RouteMeasure.measure(t, home, "caravan")["ok"]:
			return t
	return Vector2.ZERO


static func pose(mv: MapMercVehicles, minute: int, id: int) -> Dictionary:
	for p: Dictionary in mv.pose_at(minute):
		if int(p["entry_id"]) == id:
			return p
	return {}


static func vehicles(job: ActiveRun, target_img: Vector2, mode: String, placed: bool = true) -> MapMercVehicles:
	var mv: MapMercVehicles = MapMercVehicles.new()
	var links: Array[Dictionary] = [{"entry_id": job.entry_id, "run": job,"target_img": target_img, "mode": mode,
		"return_mode": job.return_mode, "placed": placed, "travel_min": TRAVEL_MIN}]
	mv.rebuild(links)
	return mv

static func _ambient_yield(res: Dictionary, host: Node) -> void:
	var zones: MapVehicleZones = MapVehicleZones.new()
	zones.add(Vector2(100.0, 0.0), 6.0, MapVehicleZones.Kind.JUNCTION)
	var merc: MapTestFixtures.StubMerc = MapTestFixtures.StubMerc.new()
	merc.at = MapSpace.map_to_img(Vector2(100.0, 0.0))
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapTestFixtures.sim_table(), zones, merc)
	merc.active = true
	sim.refresh(0, true)
	sim.refresh(100, true)
	var held: int = sim._delay[0]
	var state: int = int(sim.poses()[0]["state"])
	TestFixtures.check(res, "ambient yields at a merc zone", held > 0 and state == MapVehicleConst.Ambient.YIELDING,
		"delay %d state %d" % [held, state])
	merc.active = false
	sim.refresh(140, true)
	TestFixtures.check(res, "delay holds while moving", sim._delay[0] > 0 and sim._yield[0] == 0,
		"delay %d" % sim._delay[0])
	sim.refresh(400, true)
	state = int(sim.poses()[0]["state"])
	TestFixtures.check(res, "delay drains at the stop", sim._delay[0] == 0 and state != MapVehicleConst.Ambient.YIELDING,
		"delay %d" % sim._delay[0])
	MapTestFixtures.drop(sim)
	var clock: ClockRunner = MapTestFixtures.node(host, ClockRunner.new()) as ClockRunner
	var snap: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	snap.setup(MapTestFixtures.sim_table(), zones, null)
	snap.bind_clock(clock)
	snap.refresh(10, true)
	clock.ticked.emit(10, 40)
	TestFixtures.check(res, "a 30 minute tick eases", snap.is_processing(), "")
	clock.ticked.emit(40, 130)
	var km: float = float(snap.poses()[0]["km"])
	TestFixtures.check(res, "a tick above 60 snaps", not snap.is_processing() and absf(km - 100.0) < 0.01, "km %s" % km)
	snap.unbind_clock()
	MapTestFixtures.drop(snap)
	MapTestFixtures.drop(clock)

static func _tick_snap_and_relink(res: Dictionary, host: Node) -> void:
	var clock: ClockRunner = MapTestFixtures.node(host, ClockRunner.new()) as ClockRunner
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapTestFixtures.sim_table(), null, null)
	sim.bind_clock(clock)
	sim.refresh(0, true)
	clock.ticked.emit(176160, 176165)
	var img: Vector2 = sim.poses()[0]["img"] as Vector2
	TestFixtures.check(res, "a tick from a minute the sim never showed snaps", not sim.is_processing()
			and img.is_equal_approx(MapTestFixtures.sim_table().pose_at(0, 176165)["img"] as Vector2), str(img))
	sim.refresh(176160, true)
	clock.ticked.emit(176160, 176165)
	TestFixtures.check(res, "a tick from the last target still eases", sim.is_processing(), "")
	sim.unbind_clock()
	MapTestFixtures.drop(sim)
	MapTestFixtures.drop(clock)
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var rigs: Array[Node] = view.find_children("VehicleRig", "", true, false)
	var ok: bool = rigs.size() == 1 and GameState.game_started.is_connected((rigs[0] as MapVehicleRig)._relink)
	TestFixtures.check(res, "the rig relinks on GameState.game_started", ok, "%d rigs" % rigs.size())
	view.queue_free()
	await host.get_tree().process_frame

static func _coach_turns_and_bridges(res: Dictionary) -> void:
	var d: Variant = MapTestFixtures.json(B + "vehicle_routes.json") \
		if MapTestFixtures.require_baked(res, "vehicle_routes") else null
	var doc: Dictionary = d as Dictionary if d is Dictionary else {}
	var rows: Array = doc.get("vehicles", [])
	var tips: Array[Rect2] = []
	for t: Vector2 in _pts({"path": doc.get("spur_tips", [])}): tips.append(Rect2(t, Vector2.ZERO))
	var bridges: Array = MapTestFixtures.baked_rows(res, "bridge_list", "bridges")
	var rects: Array[Rect2] = []
	var net: RouteNetwork = RouteNetwork.load_baked()
	var temples: Dictionary = {}
	var shrine: Rect2 = Rect2()
	for s: Dictionary in MapTestFixtures.baked_rows(res, "settlements", "settlements"):
		var q: Array = s.get("rect", [])
		if q.size() == 4: rects.append(Rect2(_img(q), _img(q.slice(2)) - _img(q)))
		var tn: int = net.node_for_settlement(StringName(String(s.get("id", "")))) if net != null else -1
		temples.merge({tn: true} if tn >= 0 and String(s.get("kind", "")) == RouteTemples.KIND else {})
		shrine = rects[rects.size() - 1].grow(5.0) if q.size() == 4 and String(s.get("id", "")) == "tpl_p236" else shrine
	var cut: Dictionary = VehicleWalks.shrine_chains(net, PackedInt32Array(), temples) if net != null else {}
	var inner: Array[Rect2] = []
	var f: Vector4i = Vector4i(0, 0, 0, -1)
	for eid: int in cut:
		var line: PackedVector2Array = VehicleJoins.polyline_edges(net, PackedInt32Array([eid]), net.edge(eid).a)
		for w: Vector2 in line.slice(2, line.size() - 2): inner.append(Rect2(w, Vector2.ZERO))
	f.x = temples.keys().filter(func(t: int) -> bool: return net.edges_of(t, RouteEdge.MODE_CARAVAN).size() == 1).size()
	var bad: Vector2i = Vector2i.ZERO
	var first: Array = [-1, Vector2.ZERO]
	var top: Vector3i = Vector3i(0, -1, 0)
	var pair: Vector3i = Vector3i(-1, 0, -1)
	for r: Dictionary in rows:
		if String(r.get("kind", "")) != "coach": continue
		var id: int = int(r.get("id", -1))
		var p: PackedVector2Array = _pts(r)
		for i: int in p.size():
			f.y += int(i + 1 < p.size() and _site_gap(inner, p[i]) <= 0.5 and _site_gap(inner, p[i + 1]) <= 0.5)
			f.z += int(id in [17, 25] and shrine.has_point(p[i]))
		var here: int = 0
		for i: int in _uturns(p):
			if _site_gap(rects, p[i]) > 56.0 and _site_gap(tips, p[i]) > 1.0:
				here += 1
				first = first if int(first[0]) >= 0 else [id, p[i]]
			bad.y += 1 if i > 0 and not _held(r, i) else 0
		bad.x += here
		var is_pair: bool = str(r.get("class", "")) == "pair" and PackedInt32Array(r.get("nations", [])) == PackedInt32Array([5, 10])
		pair = Vector3i(id, here, pair.z) if is_pair else pair
		for k: int in bridges.size():
			var n: int = _rides(p, bridges[k])
			top = Vector3i(n, id, k) if n > top.x else top
			pair.z = n if is_pair and String(bridges[k]["id"]) == "br_s7_1" else pair.z
			f.w = n if id == 17 and String(bridges[k]["id"]) == "br_s7_1" else f.w
	TestFixtures.check(res, "every coach U-turn lies at a settlement or a spur tip", bad.x == 0,
			"%d off-site, first row %d at %s" % [bad.x, first[0], first[1]])
	var rm: Variant = doc.get("bridge_rides_max", null)
	TestFixtures.check(res, "no coach rides a bridge more than twice per cycle",
		(rm is int or rm is float) and float(rm) >= 0.0
			and float(rm) <= 2.0 and float(rm) == floorf(float(rm)),
		"baked max %s; path passes max %d (row %d, %s)" % [rm, top.x, top.y, bridges[top.z]["id"] if top.x > 0 else ""])
	TestFixtures.check(res, "pair coach 5-10 rides br_s7_1 twice", pair.x >= 0 and pair.y == 0 and pair.z == 2, str(pair))
	TestFixtures.check(res, "every coach U-turn holds 60 min", bad.y == 0, "%d without a hold" % bad.y)
	TestFixtures.check(res, "no coach rides inside a temple dead-end chain", not cut.is_empty() and f.y == 0,
			"%d path points on a chain; %d shrine chains, %d edges, %d interior points" % [f.y, f.x, cut.size(), inner.size()])
	TestFixtures.check(res, "rows 17 and 25 skip the Temple of Shadows, row 17 rides br_s7_1 0 times", shrine.has_area()
			and f.z == 0 and f.w == 0, str(f))

static func _img(a: Array) -> Vector2:
	return MapSpace.img_to_map(Vector2(float(a[0]), float(a[1])))

static func _pts(r: Dictionary) -> PackedVector2Array:
	var flat: Array = r.get("path", [])
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in range(0, flat.size() - 1, 2):
		out.append(Vector2(float(flat[i]), float(flat[i + 1])))
	return out

static func _uturns(p: PackedVector2Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var n: int = p.size()
	var closed: bool = n > 2 and p[0].distance_to(p[n - 1]) < 0.01 and p[1].distance_to(p[n - 2]) < 0.01
	for i: int in range(0 if closed else 1, n - 1):
		if i == 0 or p[i - 1].distance_to(p[i + 1]) < 0.01: out.append(i)
	return out

static func _site_gap(rects: Array[Rect2], p: Vector2) -> float:
	var best: float = INF
	for r: Rect2 in rects:
		best = minf(best, p.distance_to(Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))))
	return best

static func _rides(p: PackedVector2Array, br: Dictionary) -> int:
	var ends: PackedVector2Array = PackedVector2Array([_img(br["a"]), _img(br["b"])])
	var c: Vector2 = _img([br["cx"], br["cz"]])
	var reach: float = float(br.get("len", 0.0)) * 0.5 + 2.0
	var rides: int = 0
	var prev: Vector2i = Vector2i(-1, -1)
	for i: int in p.size():
		var end: int = 0 if p[i].distance_to(ends[0]) <= 0.5 else (1 if p[i].distance_to(ends[1]) <= 0.5 else -1)
		if end < 0: continue
		var inside: bool = prev.x >= 0 and end != prev.y
		for k: int in range(prev.x + 1, i) if inside else range(0):
			inside = inside and p[k].distance_to(c) <= reach
		rides += 1 if inside else 0
		prev = Vector2i(i, end)
	return rides

static func _held(r: Dictionary, i: int) -> bool:
	var seg: Array = r.get("seg", [])
	var km: float = float((r.get("cum_km", []) as Array)[i])
	for q: int in range(0, seg.size() - 3, 4):
		if seg[q + 2] == seg[q + 3] and absf(float(seg[q + 2]) - km) <= 0.01 and float(seg[q + 1]) - float(seg[q]) >= 59.99:
			return true
	return false

static func _crossing_yield(res: Dictionary, host: Node) -> void:
	var mz: MapVehicleZones = MapVehicleZones.new()
	mz.data = PackedFloat32Array([0.0, 0.0, 6.0, 0.625, 0.0, 0.0, 6.0, 2.0])
	TestFixtures.check(res, "mask_of reads the packed mask and falls back to the kind bit", mz.mask_of(0) == 5 and mz.kind_of(0) == 0 and mz.mask_of(1) == 4, "")
	var zones: MapVehicleZones = MapVehicleZones.new()
	zones.add(Vector2(100.0, 0.0), 6.0, MapVehicleZones.Kind.CROSSING)
	var train: Dictionary = {"kind": "train", "livery": "copper", "cycle_min": 1000, "offset_min": 0,
		"cum_km": [0.0, 125.86], "path": [100.0, -100.0, 100.0, 100.0],
		"seg": [0.0, 110.0, 0.0, 125.86, 110.0, 1000.0, 125.86, 125.86]}
	var rows: Array = [MapTestFixtures.sim_table().row(0), train]
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapVehicleTimetable.from_data({"period_min": 1000, "vehicles": rows}), zones, null)
	var near: Vector2i = Vector2i(sim._train_zones(40).size(), sim._train_zones(45).size())
	TestFixtures.check(res, "the engine rule starts 20 px before the crossing", near == Vector2i(0, 1), str(near))
	sim.refresh(0, true)
	for m: int in range(5, 65, 5):
		sim.refresh(m, true)
	var state: int = int(sim.poses()[0]["state"])
	TestFixtures.check(res, "a coach yields at a crossing a moving train holds", sim._delay[0] > 0
			and state == MapVehicleConst.Ambient.YIELDING, "delay %d state %d" % [sim._delay[0], state])
	for m: int in range(65, 115, 5):
		sim.refresh(m, true)
	TestFixtures.check(res, "the hold ends once the last car clears", sim._yield[0] == 0 and sim._delay[0] == 50
			and bool(sim.poses()[0]["moving"]), "delay %d" % sim._delay[0])
	TestFixtures.check(res, "the train never waits", sim._delay[1] == 0, "delay %d" % sim._delay[1])
	MapTestFixtures.drop(sim)

static func _zone_wait(res: Dictionary, host: Node) -> void:
	var zones: MapVehicleZones = MapVehicleZones.new()
	zones.add(Vector2(100.0, 0.0), 12.0, MapVehicleZones.Kind.JUNCTION)
	var rows: Array = []
	for v: Array in [["coach", "wood", 0, 0.0], ["coach", "iron", 10, 0.0], ["train", "copper", 0, 200.0]]:
		rows.append({"kind": v[0], "livery": v[1], "cycle_min": 1000, "offset_min": v[2], "cum_km": [0.0, 188.79],
			"path": [0.0, v[3], 300.0, v[3]], "seg": [0.0, 300.0, 0.0, 188.79, 300.0, 1000.0, 188.79, 188.79]})
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapVehicleTimetable.from_data({"period_min": 1000, "vehicles": rows}), zones, null)
	var train: int = 0
	var at: Array[Vector4i] = []  #first delay, second delay, second yield, second moving at minutes 105 and 195
	for m: int in range(0, 420, 5):
		sim.refresh(m, true)
		train = maxi(train, sim._delay[2])
		if m in [105, 195]: at.append(Vector4i(sim._delay[0], sim._delay[1], sim._yield[1], int(bool(sim.poses()[1]["moving"]))))
	TestFixtures.check(res, "a coach waits at a zone edge while another coach moves through",
			at[0].x == 0 and at[0].y > 0 and at[0].z == 1, str(at))
	TestFixtures.check(res, "the wait ends when the zone clears", at[1] == Vector4i(0, 25, 0, 1) and sim._delay[1] == 0,
		str(at))
	TestFixtures.check(res, "trains never wait for coaches", train == 0, "train delay %d" % train)
	MapTestFixtures.drop(sim)

static func vehicle_pick(res: Dictionary, view: MapView, pk: MapVehiclePicker, at: Vector2, off: Vector2) -> void:
	var want: Vector3i = Vector3i(MapGroupState.Kind.VEHICLE, int(pk.hit_pose(at).get("id", -2)) + 1, 1)
	TestFixtures.check(res, "_pick at a linked vehicle is (VEHICLE, id + 1, 1)",
		want.y > 0 and view.call(&"_pick", at) == want, str(want))
	TestFixtures.check(res, "_pick 30 px away is MapPicker",
		view.call(&"_pick", off) == view.call(&"_vec_of", view.picker().pick(off)), "")
