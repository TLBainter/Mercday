class_name MapVehicleCases extends RefCounted
#Cases for MapVehicleTests: routes, zones, timetables, yields, rig relink, U-turns, bridges and picks; never writes Baked/.

const B: String = MapData.BAKED_DIR
const FIX: String = "res://Scripts/Tests/Map/Fixtures/models_vehicles.json"
const CUT: Rect2 = Rect2(1150.0, 1363.0, 190.0, 107.0)
const TRAVEL_MIN: int = 3000
const FLYKST: Vector2 = Vector2(4509.0, 791.0)
#Baked ambient coach night halts over one walk of every coach, and the schedule conflicts of the bake.
const BAKED_NIGHT_HALTS: int = 1026
const BAKED_HIDDEN_HALTS: int = 353
const BAKED_RUN_ON_HALTS: int = 21
const BAKED_CONFLICTS_MAX: int = 50
#Band stretches on the baked coach paths between two zone runs of different owners.
const BAKED_OWNER_SPLITS: int = 5
#Baked zero-minute coach quads, each a 06:00 jump from a night halt to the exit edge of its town zone run.
const BAKED_EDGE_JUMPS: int = 260
#Baked night halts in a town run that keep the departure from the halt, and edge jumps that stop at a span start.
const BAKED_JUMPS_KEPT: int = 93
const BAKED_JUMPS_AT_SPAN: int = 69
#Approach span ends of a baked row match within this; baked km are snapped to 0.001.
const SPAN_TOL_KM: float = 0.005
#Widest step between two zone walk samples (MapTownZone._walk) in image px.
const ZONE_SAMPLE_PX: float = 1.0
#Kind, state and rounded image point of each pose at four sample minutes of a link without legs, per mode.
const PLAIN_POSES: Dictionary = {
	"caravan": "coach/2/3481,1291;coach/2/3905,1131;coach/4/4029,1028;",
	"train": "train/2/3552,1331;coach/2/4194,1027;coach/2/4377,844;coach/4/4297,1003;",
	"foot": "foot/2/3517,1307;foot/4/4215,1026;"}


static func run_all(res: Dictionary, host: Node) -> void:
	_units_and_routes(res)
	_station_and_cut_data(res)
	_zones_and_period(res)
	MapZoneListCases.run_all(res)
	_postman_walk(res)
	_coach_rate_and_clash(res)
	_crossing_pace(res)
	_dusk_span(res)
	_day_exit(res)
	_long_span(res)
	_no_early_halt(res)
	_approach_run_on(res)
	_town_exit_jump(res)
	_timetable_sweep(res)
	_stop_discs(res)
	_baked_spans(res)
	_span_dwell(res)
	_timetable_poses(res)
	_foot_party(res)
	_foot_pools(res)
	_chain_poses(res)
	_empty_legs(res)
	_held_part(res)
	_held_first_part(res)
	_airship_part(res)
	_airship_hover(res, host)
	await _hover_token(res, host)
	_unknown_kind(res)
	_ambient_yield(res, host)
	await _tick_snap_and_relink(res, host)
	_coach_turns_and_bridges(res)
	_crossing_yield(res, host)
	_zone_wait(res, host)
	_merc_train_livery(res, host)
	_zone_hide_sim(res)
	_joined_gap_hide(res)
	_jump_sim(res)
	_real_night_halts(res)
	_link_halts(res)
	await _train_sliced_halts(res)


#The halt lists of the train trip of HaltPlanCases built over frames by an armed FrameSlicer equal trip_halts.
static func _train_sliced_halts(res: Dictionary) -> void:
	var train: Dictionary = HaltPlanCases.train_trip()
	var found: bool = not train.is_empty()
	var got: Array = [[], []]
	var want: Array = [[], []]
	var slices: int = 0
	for side: int in 2:
		if not found:
			break
		var back: int = int(train["back"]) if side == 1 else -1
		want[side] = HaltPlan.trip_halts(train["trip_in"], side, back)
		FrameSlicer.reset_stats()
		FrameSlicer.arm()
		got[side] = await HaltPlan.trip_halts_sliced(train["trip_in"], side, back)
		FrameSlicer.disarm()
		slices += FrameSlicer.slices
	TestFixtures.check(res, "halt plan (train): trip_halts_sliced equals trip_halts both sides, over frames",
		found and not (want[0] as Array).is_empty() and not (want[1] as Array).is_empty() and got == want and slices > 0,
		"nights out %d back %d sliced out %d back %d frames %d" % [(want[0] as Array).size(), (want[1] as Array).size(),
		(got[0] as Array).size(), (got[1] as Array).size(), slices])


#A map party link carries the halt lists of its run's scheduler, the bits of the lists built and the back leg start;
#a run without a board entry carries empty lists and no bits.
static func _link_halts(res: Dictionary) -> void:
	var board: ContractBoard = ContractBoard.new()
	var entry: BoardEntry = BoardEntry.new()
	entry.id = 7
	var sched: ContractScheduler = ContractScheduler.new()
	sched.out_halts.assign([{"night": 1320, "town": "listed", "w": 12.0}, {"night": 2760, "town": "", "w": 40.0}])
	sched.halts_built = 1
	sched.back_start_minute = 4000
	entry.scheduler = sched
	board.entries.append(entry)
	var run: ActiveRun = ActiveRun.new()
	run.entry_id = 7
	var lone: ActiveRun = ActiveRun.new()
	lone.entry_id = 8
	var links: Array[Dictionary] = MapPartyLinks.new().sync([run, lone], board)
	var h: Dictionary = links[0].get("halts", {}) if links.size() == 2 else {}
	var none: Dictionary = links[1].get("halts", {}) if links.size() == 2 else {}
	TestFixtures.check(res, "party link: the halt lists, built bits and back leg start of the scheduler ride on the link",
		h.get("out", []) == sched.out_halts and (h.get("back", [-1]) as Array).is_empty() and int(h.get("built", 0)) == 1
		and int(links[0].get("back_start", -1)) == 4000 and (none.get("out", [-1]) as Array).is_empty()
		and (none.get("back", [-1]) as Array).is_empty() and int(none.get("built", -1)) == 0, "%s | %s" % [h, none])


#Merc source with one train pose and one coach pose far from every zone.
class TrainCoachMerc extends MapMercVehicles:
	func link_count() -> int:
		return 1

	func pose_at(_minute: int, _frac: float = 0.0) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for i: int in 2:
			out.append({"entry_id": 9, "kind": [&"train", &"coach"][i], "img": Vector2(4000.0 + 100.0 * i, 4000.0),
				"heading": 0.0, "moving": true, "state": 2, "shared": 0, "id": i})
		return out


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
		if String(r.get("kind", "")) == "airship": continue
		n.x += 0 if train else 1
		n.y += 1 if train else 0
		var seg: Array = r.get("seg", [])
		var e: float = 0.0
		for q: int in range(0, seg.size() - 3, 4): e = float(seg[q + 1]) if float(seg[q + 2]) != float(seg[q + 3]) else e
		n.z += 1 if cyc <= 0 or (not train and (cyc % 1440 != 0 or cyc - e < 1439.99 or cyc - e >= 2880.0)) else 0
	TestFixtures.check(res, "34 vehicles, 31 coach, 2 train, 1 airship", rows.size() == 34 and n.x == 31 and n.y == 2,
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


static func _quads(seg: Array) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for i: int in range(0, seg.size() - 3, 4):
		out.append(Vector4(float(seg[i]), float(seg[i + 1]), float(seg[i + 2]), float(seg[i + 3])))
	return out


#Quads of a 0..target km coach walk from minute 0 (12:00) with the given spans, crossed at fast.
static func _span_walk(target: float, spans: Array[Vector2], fast: float,
		dwells: Array[Dictionary] = []) -> Array[Vector4]:
	var stops: Array[Dictionary] = dwells.duplicate()
	for s: Vector2 in spans:
		stops.append({"zone_from": s.x, "zone_to": s.y})
	return _quads(Array(VehicleTimetable.build(PackedFloat32Array([0.0, target]), stops,
		MapVehicleConst.km_per_min("coach"), true, 0, fast)))


static func _near4(a: Vector4, b: Vector4, tol: float) -> bool:
	return absf(a.x - b.x) <= tol and absf(a.y - b.y) <= tol and absf(a.z - b.z) <= tol and absf(a.w - b.w) <= tol


static func _first_hold(qs: Array[Vector4]) -> int:
	for k: int in qs.size():
		if qs[k].z == qs[k].w:
			return k
	return -1


static func _crossing_pace(res: Dictionary) -> void:
	var kpm: float = MapVehicleConst.km_per_min("coach")
	var stops: Array[Dictionary] = [{"zone_from": 5.0, "zone_to": 10.0}]
	var cum: PackedFloat32Array = PackedFloat32Array([0.0, 100.0])
	var off: Vector2 = Vector2.ZERO
	for k: int in 2:
		var seg: PackedFloat32Array = VehicleTimetable.build(cum, stops, kpm, true, 0,
			BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT) \
			if k == 0 else VehicleTimetable.build(cum, stops, kpm, true, 0)
		for q: Vector4 in _quads(Array(seg)):
			if q.z == q.w:
				continue
			var mid: float = (q.z + q.w) * 0.5
			var want: float = kpm * (BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT if k == 0 and mid > 5.0 and mid < 10.0 else 1.0)
			off[k] = maxf(off[k], absf((q.w - q.z) / (q.y - q.x) - want))
	TestFixtures.check(res, "spans run at twice the coach speed", off.x <= 1e-6 and off.y <= 1e-6,
		"slope off %.8f with fast, %.8f with fast omitted" % [off.x, off.y])


static func _dusk_span(res: Dictionary) -> void:
	var qs: Array[Vector4] = _span_walk(100.0, [Vector2(17.0, 25.0)], BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT)
	var h: int = _first_hold(qs)
	TestFixtures.check(res, "dusk inside a span drives on to its end, then rests to 06:00",
		qs.size() > 3 and _near4(qs[1], Vector4(544, 600, 17, 20.5), 0.01) and _near4(qs[2], Vector4(600, 672, 20.5, 25), 0.01)
		and h >= 0 and _near4(qs[h], Vector4(672, 1080, 25, 25), 0.01), str(qs.slice(0, 5)))


static func _day_exit(res: Dictionary) -> void:
	var kpm: float = MapVehicleConst.km_per_min("coach")
	var qs: Array[Vector4] = _span_walk(100.0, [Vector2(17.0, 52.0)], BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT)
	var e: int = -1
	for k: int in qs.size():
		e = k if e < 0 and absf(qs[k].w - 52.0) <= 0.001 else e
	var h: int = _first_hold(qs)
	var nx: Vector4 = qs[e + 1] if e >= 0 and e + 1 < qs.size() else Vector4.ZERO
	TestFixtures.check(res, "a drive-on that leaves after 06:00 keeps driving",
		e >= 0 and absf(qs[e].y - 1104.0) <= 0.05 and nx.w > nx.z and absf((nx.w - nx.z) / (nx.y - nx.x) / kpm - 1.0) <= 1e-5
		and h >= 0 and absf(qs[h].x - 2040.0) <= 0.05 and absf(qs[h].z - 81.25) <= 0.01, str(qs.slice(0, 6)))


static func _long_span(res: Dictionary) -> void:
	var qs: Array[Vector4] = _span_walk(320.0, [Vector2(17.0, 300.0)], BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT)
	var rests: int = 0
	var exit_t: float = -1.0
	for q: Vector4 in qs:
		rests += 1 if q.z == q.w and q.z >= 17.0 and q.z < 300.0 else 0
		exit_t = q.y if exit_t < 0.0 and absf(q.w - 300.0) <= 0.001 else exit_t
	TestFixtures.check(res, "a span of several days never rests", rests == 0 and absf(exit_t - 5072.0) <= 0.05,
		"rests in span %d exit %.2f" % [rests, exit_t])


static func _no_early_halt(res: Dictionary) -> void:
	var qs: Array[Vector4] = _span_walk(100.0, [Vector2(19.75, 30.0)], BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT)
	var at: Vector2 = Vector2(-1.0, -1.0)
	for q: Vector4 in qs:
		at.x = q.y if at.x < 0.0 and q.z != q.w and absf(q.w - 19.75) <= 0.001 else at.x
		at.y = q.y if at.y < 0.0 and q.z != q.w and absf(q.w - 30.0) <= 0.001 else at.y
	var h: int = _first_hold(qs)
	TestFixtures.check(res, "a span past the dusk reach does not halt early",
		h >= 0 and _near4(qs[h], Vector4(600, 1080, 18.75, 18.75), 0.01) and absf(at.x - 1112.0) <= 0.01
		and absf(at.y - 1276.0) <= 0.01, "%s km 19.75 at %.2f, 30 at %.2f" % [qs.slice(0, 4), at.x, at.y])


static func _timetable_sweep(res: Dictionary) -> void:
	var kpm: float = MapVehicleConst.km_per_min("coach")
	var tol: float = MapVehicleConst.NIGHT_TOL_MIN
	var bad: String = ""
	var walks: int = 0
	var fast: int = 0
	for a: float in [0.0, 5.0, 17.0, 18.75, 40.0]:
		for ln: float in [0.5, 3.0, 30.0, 200.0]:
			for target: float in [18.75, 25.0, 60.0, 400.0]:
				var b: float = a + ln
				var qs: Array[Vector4] = _span_walk(target, [Vector2(a, b)], BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT)
				walks += 1
				for k: int in qs.size():
					var q: Vector4 = qs[k]
					var tag: String = " %s+%s/%s q%d" % [a, ln, target, k]
					if k > 0 and (absf(q.x - qs[k - 1].y) > 0.01 or absf(q.z - qs[k - 1].w) > 0.01):
						bad += tag + " seam"
					if q.z == q.w:
						var c0: float = fposmod(q.x + VehicleTimetable.DEPART_CLOCK, 1440.0)
						var c1: float = fposmod(q.y + VehicleTimetable.DEPART_CLOCK, 1440.0)
						if q.z > a + 0.01 and q.z < b - 0.01:
							bad += tag + " rest in span"
						if absf(c0 - MapVehicleConst.NIGHT_HALT_FROM) > 0.01 and absf(q.z - b) > 0.01:
							bad += tag + " rest start"
						if absf(c1 - MapVehicleConst.NIGHT_HALT_TO) > 0.01 or q.y - q.x < tol:
							bad += tag + " rest end"
						continue
					var mid: float = (q.z + q.w) * 0.5
					var inside: bool = mid > a and mid < b
					fast += 1 if inside else 0
					var want: float = kpm * (BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT if inside else 1.0)
					if absf((q.w - q.z) / (q.y - q.x) / want - 1.0) > 1e-5:
						bad += tag + " slope"
	TestFixtures.check(res, "timetable quads are contiguous, one speed each, dusk and dawn exact",
		walks == 80 and fast > 0 and bad == "", "walks %d in-span quads %d%s" % [walks, fast, bad.left(300)])


static func _stop_discs(res: Dictionary) -> void:
	var z: MapVehicleZones = MapVehicleZones.new()
	z.add(Vector2(100.0, 0.0), 5.0, MapVehicleZones.Kind.JUNCTION)
	z.add(Vector2(300.0, 0.0), 6.0, MapVehicleZones.Kind.BRIDGE)
	z.add(Vector2(500.0, 0.0), 4.0, MapVehicleZones.Kind.CROSSING)
	z.add(Vector2(520.0, 0.0), 4.0, MapVehicleZones.Kind.CROSSING)
	var k: float = MapConst.KM_PER_PX
	var path: Array = []
	var cum: Array = []
	for x: int in 1001:
		path.append_array([float(x), 0.0])
		cum.append(x * k)
	var cs: Array[Dictionary] = VehicleTimetable.crossing_stops(path, cum, z, MapVehicleConst.CAMP_CLEAR_PX)
	var lone: PackedFloat32Array = VehicleTimetable.merge_spans(cs)
	var junction: int = cs.filter(func(s: Dictionary) -> bool: return float(s["zone_from"]) < 150.0 * k).size()
	var all: Array[Dictionary] = VehicleTimetable.span_stops(VehicleTimetable.zone_spans(path, cum, z))
	all.append_array(cs)
	var m: PackedFloat32Array = VehicleTimetable.merge_spans(all)
	var want_lone: PackedFloat32Array = PackedFloat32Array([281.0 * k, 319.0 * k, 483.0 * k, 537.0 * k])
	var want_all: PackedFloat32Array = PackedFloat32Array([94.0 * k, 106.0 * k, 281.0 * k, 319.0 * k, 483.0 * k, 537.0 * k])
	var off: float = 0.0
	for i: int in (want_lone.size() if lone.size() == want_lone.size() else 0):
		off = maxf(off, absf(lone[i] - want_lone[i]))
	for i: int in (want_all.size() if m.size() == want_all.size() else 0):
		off = maxf(off, absf(m[i] - want_all[i]))
	TestFixtures.check(res, "crossing_stops pads bridge and crossing discs 13 px and merge_spans joins them",
		lone.size() == 4 and m.size() == 6 and off <= 1e-3 and junction == 0 and VehicleTimetable._span_in(m, 483.0 * k) == 4
		and VehicleTimetable._span_in(m, 536.9 * k) == 4 and VehicleTimetable._span_in(m, 537.0 * k) == -1,
		"crossing %s merged %s off %.8f junction chords %d" % [lone, m, off, junction])


static func _span_dwell(res: Dictionary) -> void:
	var qs: Array[Vector4] = _span_walk(100.0, [Vector2(17.0, 25.0)], BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT,
		[{"at_km": 20.0, "dwell_min": 60}])
	var at: Array[Vector4] = qs.filter(func(q: Vector4) -> bool: return q.z == q.w and absf(q.z - 20.0) <= 0.001)
	TestFixtures.check(res, "a dwell inside a span is kept", at.size() == 1 and absf(at[0].y - at[0].x - 60.0) <= 0.01,
		str(qs.slice(0, 5)))


#Rebuilds each baked coach row's span set and walks its quads; the detail carries the schedule figures.
static func _baked_spans(res: Dictionary) -> void:
	var label: String = "baked coach rows never rest inside a span and cross it at twice the speed"
	var zones: MapVehicleZones = MapVehicleZones.load_default() if MapTestFixtures.has_baked("vehicle_zones") else null
	var d: Variant = MapTestFixtures.json(B + "vehicle_routes.json") if MapTestFixtures.has_baked("vehicle_routes") else null
	if zones == null or not (d is Dictionary):
		TestFixtures.check(res, label, false, "needs the baked vehicle_zones and vehicle_routes")
		return
	var rows: Array = (d as Dictionary).get("vehicles", [])
	var kpm: float = MapVehicleConst.km_per_min("coach")
	var mult: float = BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT
	var night_from: float = MapVehicleConst.NIGHT_HALT_FROM - MapVehicleConst.NIGHT_TOL_MIN
	var night_to: float = MapVehicleConst.NIGHT_HALT_TO - MapVehicleConst.NIGHT_TOL_MIN
	var bad: String = ""
	var others: Array[String] = []
	var n: Dictionary = {"span_rows": 0, "spans": 0, "in_quads": 0, "rest_in": 0, "dwell_in": 0, "drives": 0, "day_end": 0,
		"holds": 0, "days": 0, "max_days": 0, "run_on": 0, "jumps": 0}
	var km: Vector2 = Vector2.ZERO
	var longest_span: float = 0.0
	var longest_drive: Vector3 = Vector3(0.0, -1.0, 0.0)
	var holds: Array[int] = []
	var zone: MapTownZone = MapTownZone.load_default()
	for r: Dictionary in rows:
		var kind: String = str(r.get("kind", ""))
		if kind != "coach":
			others.append("%s %d at %d" % [kind, int(r.get("cycle_min", 0)), int(r.get("offset_min", 0))])
			continue
		var id: int = int(r.get("id", -1))
		var path: Array = r["path"]
		var cum: Array = r["cum_km"]
		var stops: Array[Dictionary] = VehicleTimetable.span_stops(VehicleTimetable.zone_spans(path, cum, zones))
		stops.append_array(VehicleTimetable.crossing_stops(path, cum, zones, MapVehicleConst.CAMP_CLEAR_PX))
		var sp: PackedFloat32Array = VehicleTimetable.merge_spans(stops)
		var tips: Array[Dictionary] = VehicleTimetable.turn_stops(path, cum, 0)
		n["span_rows"] += 1 if sp.size() > 0 else 0
		n["spans"] += sp.size() >> 1
		km.y += float(cum[cum.size() - 1])
		for i: int in range(0, sp.size() - 1, 2):
			km.x += sp[i + 1] - sp[i]
			longest_span = maxf(longest_span, sp[i + 1] - sp[i])
		var cyc: int = floori(int(r.get("cycle_min", 0)) / 1440.0)
		n["days"] += cyc
		n["max_days"] = maxi(n["max_days"], cyc)
		holds.append((r.get("holds", []) as Array).size())
		var qs: Array[Vector4] = _quads(r["seg"])
		var app: PackedVector2Array = _row_spans(zone, r)[0]
		var runs: PackedVector2Array = _zone_runs(zone, r)
		for k: int in qs.size():
			var q: Vector4 = qs[k]
			if k > 0 and absf(q.x - qs[k - 1].y) > 0.01:
				bad += " row %d seam %d" % [id, k]
			if q.x == q.y and q.z != q.w:
				var edge: bool = _edge_jump(qs, k, runs, sp, _next_dwell(tips, q.z, float(cum[cum.size() - 1])))
				n["jumps"] += 1 if edge else 0
				bad += "" if edge else " row %d zero-minute quad %d km %.3f to %.3f" % [id, k, q.z, q.w]
				continue
			if q.z == q.w:
				if k == qs.size() - 1:
					continue
				var dwell: bool = tips.any(func(s: Dictionary) -> bool: return absf(float(s["at_km"]) - q.z) <= 0.01)
				var inner: bool = false
				for i: int in range(0, sp.size() - 1, 2):
					inner = inner or (q.z > sp[i] + 0.01 and q.z < sp[i + 1] - 0.01)
				n["dwell_in"] += 1 if dwell and inner else 0
				n["rest_in"] += 1 if inner and not dwell else 0
				bad += " row %d hold %d km %.2f" % [id, k, q.z] if inner and not dwell else ""
				continue
			var lo: float = minf(q.z, q.w)
			var hi: float = maxf(q.z, q.w)
			var s: int = VehicleTimetable._span_in(sp, (lo + hi) * 0.5)
			if s < 0 and _bake_night(q.x) and _span_of(app, lo) >= 0 and absf(hi - lo - kpm * mult * (q.y - q.x)) <= 0.003:
				n["run_on"] += 1
				continue
			for i: int in sp.size():
				bad += " row %d straddle %d" % [id, k] if sp[i] > lo + 0.01 and sp[i] < hi - 0.01 else ""
			var want: float = kpm * (mult if s >= 0 else 1.0) * (q.y - q.x)
			bad += " row %d speed %d km %.3f to %.3f clock %.1f app %d" % [id, k, lo, hi, _bake_clock(q.x),
				_span_of(app, lo)] if absf(hi - lo - want) > 0.003 else ""
			n["in_quads"] += 1 if s >= 0 else 0
			var c0: float = fposmod(q.x + VehicleTimetable.DEPART_CLOCK, 1440.0)
			if c0 >= night_from or c0 < night_to:
				var c1: float = fposmod(q.y + VehicleTimetable.DEPART_CLOCK, 1440.0)
				n["drives"] += 1
				n["day_end"] += 1 if c1 >= MapVehicleConst.NIGHT_HALT_TO and c1 < night_from else 0
				longest_drive = Vector3(q.y - q.x, id, c1) if q.y - q.x > longest_drive.x else longest_drive
	others.sort()
	var want_others: Array[String] = ["airship 34560 at 360", "train 21600 at 720", "train 5760 at 720"]
	TestFixtures.check(res, label,
		rows.size() == 34 and bad == "" and n["span_rows"] > 0 and n["in_quads"] > 0 and n["rest_in"] == 0
		and n["jumps"] == BAKED_EDGE_JUMPS and others == want_others,
		("rows %d; coach rows with a span %d; spans %d %.1f km of %.1f route km (%.1f%%); longest span %.1f km %.1f h at 2x;"
		+ " cycle days sum %d max %d; holds per row %s; holds inside a span %d; dwells inside a span %d; in-span quads %d;"
		+ " drive-ons %d, %d end after 06:00, longest %.1f min row %d end clock %.1f; approach run-ons %d; edge jumps %d;"
		+ " others %s%s") % [rows.size(), n["span_rows"], n["spans"], km.x, km.y, 100.0 * km.x / maxf(km.y, 1.0),
		longest_span, longest_span / (2.0 * kpm) / 60.0, n["days"], n["max_days"], holds, n["rest_in"], n["dwell_in"],
		n["in_quads"], n["drives"], n["day_end"], longest_drive.x, int(longest_drive.y), longest_drive.z, n["run_on"],
		n["jumps"], others, bad.left(300)])


static func _timetable_poses(res: Dictionary) -> void:
	var ok: bool = MapTestFixtures.require_baked(res, "vehicle_routes")
	var t: MapVehicleTimetable = MapVehicleTimetable.load_default() if ok else null
	TestFixtures.check(res, "timetable loads 34 rows", t != null and t.count() == 34, "")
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


static func vehicles(job: ActiveRun, target_img: Vector2, mode: String, placed: bool = true,
		back_start: int = -1) -> MapMercVehicles:
	var mv: MapMercVehicles = MapMercVehicles.new()
	var links: Array[Dictionary] = [{"entry_id": job.entry_id, "run": job,"target_img": target_img, "mode": mode,
		"return_mode": job.return_mode, "placed": placed, "travel_min": TRAVEL_MIN, "back_start": back_start}]
	mv.rebuild(links)
	return mv

#n team members with uids 101 and up; the third (else the last) leads.
static func party(n: int) -> Array[TeamMember]:
	var out: Array[TeamMember] = []
	for i: int in n:
		var member: TeamMember = TeamMember.new()
		member.merc_uid = 101 + i
		member.role = ContractResultData.ROLE_LEADER if i == mini(2, n - 1) else "Member"
		out.append(member)
	return out

#A foot run of entry id leaving at depart, both ways on foot, with a party of n.
static func foot_job(id: int, depart: int, n: int) -> ActiveRun:
	var job: ActiveRun = ActiveRun.new()
	job.travel_mode = "foot"
	job.return_mode = "foot"
	job.entry_id = id
	job.dispatched_minute = depart
	job.depart_minute = depart
	job.team = party(n)
	return job

#count links of mode to target_img, entry ids from first_id, each a fresh run of three leaving at depart.
static func links(count: int, first_id: int, mode: String, target_img: Vector2, depart: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in count:
		var job: ActiveRun = foot_job(first_id + i, depart, 3)
		job.travel_mode = mode
		job.return_mode = mode
		out.append({"entry_id": first_id + i, "run": job, "target_img": target_img, "mode": mode, "return_mode": mode,
			"placed": true, "travel_min": TRAVEL_MIN, "back_start": -1})
	return out

static func _depart() -> int:
	return TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1440 + 480

static func _foot_party(res: Dictionary) -> void:
	var t: Vector2 = target()
	if t == Vector2.ZERO:
		return
	var d: int = _depart()
	var job: ActiveRun = foot_job(3, d, 5)
	var fv: MapMercVehicles = vehicles(job, t, "foot")
	var m: int = d + 240
	var p: Dictionary = pose(fv, m, 3)
	var members: PackedVector3Array = p.get("members", PackedVector3Array())
	var uids: PackedInt32Array = p.get("uids", PackedInt32Array())
	var lead: Vector3 = members[0] if not members.is_empty() else Vector3.ZERO
	var at_lead: bool = not p.is_empty() and (p["img"] as Vector2).distance_to(Vector2(lead.x, lead.y)) < 0.001 \
		and absf(float(p["heading"]) - lead.z) < 0.001
	TestFixtures.check(res, "foot pose: count is the party size, leader first, img and heading of the leader",
		StringName(p.get("kind", &"")) == &"foot" and int(p.get("count", -1)) == 5 and members.size() == 5
		and uids.size() == 5 and uids[0] == job.leader_uid() and int(p.get("leader_uid", -1)) == job.leader_uid()
		and at_lead and int(p.get("id", -1)) == MapMoverKinds.pool_lo(&"foot") and bool(p.get("moving", false)),
		str(p).left(300))
	var lo: float = INF
	var hi: float = 0.0
	for i: int in range(1, members.size()):
		var gap: float = Vector2(members[i].x, members[i].y).distance_to(Vector2(members[i - 1].x, members[i - 1].y))
		lo = minf(lo, gap)
		hi = maxf(hi, gap)
	TestFixtures.check(res, "foot members trail the leader at the spacing", members.size() == 5
		and hi <= MapMoverKinds.FOOT_SPACING_PX + 0.001 and lo >= MapMoverKinds.FOOT_SPACING_PX * 0.5,
		"min %.3f max %.3f" % [lo, hi])
	var first: String = str(pose(fv, m, 3))
	fv.pose_at(m + 600)
	fv.pose_at(m - 100, 0.5)
	TestFixtures.check(res, "foot pose is a pure function of the minute", str(pose(fv, m, 3)) == first
		and str(pose(vehicles(job, t, "foot"), m, 3)) == first, "")

#A train trip to the Flykst outskirts and its trip home: [out, back].
static func _chain_trip() -> Array[Dictionary]:
	var out: Dictionary = RouteMeasure.trip("train", MapPartyLinks.home_img(), FLYKST)
	return [out, TripPlanner.back(out, false)]

#A placed train link of entry id leaving at depart with the legs of trip out and home, turning home an hour after
#arrival.
static func _chain_link(id: int, depart: int, trip: Array[Dictionary]) -> Dictionary:
	var job: ActiveRun = foot_job(id, depart, 3)
	job.travel_mode = "train"
	job.return_mode = "train"
	job.out_legs.assign(trip[0]["legs"])
	job.back_legs.assign(trip[1]["legs"])
	var out_min: int = int(trip[0]["minutes"])
	return {"entry_id": id, "run": job, "target_img": FLYKST, "mode": "train", "return_mode": "train", "placed": true,
		"travel_min": out_min, "back_min": int(trip[1]["minutes"]),
		"back_start": Reachability.arrival_minute(depart, out_min) + 60,
		"out_legs": job.out_legs, "back_legs": job.back_legs}

static func _collapse(seq: Array[StringName], kind: StringName) -> void:
	if kind != &"" and (seq.is_empty() or seq[seq.size() - 1] != kind):
		seq.append(kind)

static func _path_px(path: Dictionary) -> float:
	var pts: PackedVector2Array = path["pts"]
	var length: float = 0.0
	for j: int in range(1, pts.size()):
		length += pts[j - 1].distance_to(pts[j])
	return length

#Image points a pose covers: its img, then each car of a train consist.
static func _covered(p: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = [p["img"] as Vector2]
	for car: Variant in p.get("cars", []):
		var at: Vector3 = car
		out.append(Vector2(at.x, at.y))
	return out

#Shortest distance between the points two poses cover.
static func _nearest(a: Dictionary, b: Dictionary) -> float:
	var best: float = INF
	for p: Vector2 in _covered(a):
		for q: Vector2 in _covered(b):
			best = minf(best, p.distance_to(q))
	return best

#Distance from the station point between part i - 1 and part i to the nearest rail point of either part; 0 off rail.
static func _track_off(parts: Array, i: int) -> float:
	var pts: PackedVector2Array = ((parts[i] as Dictionary)["path"] as Dictionary)["pts"]
	var best: float = INF
	for k: int in [i - 1, i]:
		for r: Dictionary in ((parts[k] as Dictionary)["path"] as Dictionary).get("rails", []):
			for q: Vector2 in (r["pts"] as PackedVector2Array):
				best = minf(best, q.distance_to(pts[0]))
	return 0.0 if best == INF else best

static func _chain_poses(res: Dictionary) -> void:
	var trip: Array[Dictionary] = _chain_trip()
	TestFixtures.check(res, "the train chain to the Flykst outskirts is found out and home",
		bool(trip[0]["ok"]) and bool(trip[1]["ok"]) and not (trip[0]["legs"] as Array).is_empty(),
		"%s / %s" % [str(trip[0]["reason"]), str(trip[1].get("reason", ""))])
	if not bool(trip[0]["ok"]) or not bool(trip[1]["ok"]):
		return
	var d: int = _depart()
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild([_chain_link(500, d, trip)])
	var t: Vector4i = mv._legs(500)
	var want: Array[StringName] = []
	for leg: Dictionary in trip[0]["legs"]:
		_collapse(want, MapMoverKinds.kind_of(str(leg["rate_key"])))
	var seen: Array[StringName] = []
	for m: int in range(t.x, t.y):
		_collapse(seen, mv._kind_at(500, m))
	var bounds: Array[Vector2i] = MapMercVehicles._part_bounds(mv._trips[500], 0, t.x, t.y)
	TestFixtures.check(res, "the parts of a train chain out follow its legs in order",
		seen == want and bounds.size() == (trip[0]["legs"] as Array).size(), "%s want %s" % [str(seen), str(want)])
	var worst: float = 0.0
	var over: int = 0
	var parts: Array = MapMercVehicles._parts(mv._trips[500], 0)
	for i: int in range(1, bounds.size()):
		var b: int = bounds[i].x
		var gap: float = _nearest(mv._pose(500, b - 1), mv._pose(500, b))
		var pace: float = 0.0
		for k: int in [i - 1, i]:
			var span: int = maxi(1, bounds[k].y - bounds[k].x)
			pace = maxf(pace, _path_px((parts[k] as Dictionary)["path"]) / float(span))
		worst = maxf(worst, gap)
		over += 1 if gap > 3.0 + pace + _track_off(parts, i) else 0
	TestFixtures.check(res, "the pose of a train chain is continuous across each part boundary", over == 0,
		"over %d largest %.2f" % [over, worst])
	var home: Dictionary = mv._pose(500, t.z + 1)
	TestFixtures.check(res, "the trip home of a train chain starts on foot",
		StringName(home["kind"]) == &"foot" and mv._kind_at(500, t.z + 1) == &"foot", str(home["kind"]))
	var kinds: Array[StringName] = mv._kinds(500)
	var pools: Array[StringName] = []
	for pos: int in kinds.size():
		var slots: Dictionary = mv._pool_maps(pos)[0]
		pools.append(MapMoverKinds.pool_kind(int(slots.get(500, -1))) if slots.has(500) else &"")
	TestFixtures.check(res, "a train chain holds one coach, one train and one foot slot",
		kinds.size() == 3 and pools == kinds and kinds.has(&"coach") and kinds.has(&"train") and kinds.has(&"foot"),
		"kinds %s pools %s" % [str(kinds), str(pools)])
	var many: Array[Dictionary] = []
	for i: int in 40:
		many.append(_chain_link(600 + i, d, trip))
	var fleet: MapMercVehicles = MapMercVehicles.new()
	fleet.rebuild(many)
	var lost: int = 0
	for i: int in 40:
		for pos: int in fleet._kinds(600 + i).size():
			var maps: Array[Dictionary] = fleet._pool_maps(pos)
			lost += 0 if maps[0].has(600 + i) or maps[1].has(600 + i) else 1
	TestFixtures.check(res, "40 train chains all resolve each kind to a slot or a host", lost == 0, "lost %d" % lost)

#Links whose legs fields are empty pose exactly as links without them.
static func _empty_legs(res: Dictionary) -> void:
	var t: Vector2 = target()
	if t == Vector2.ZERO:
		return
	var d: int = _depart()
	for mode: String in ["caravan", "train", "foot"]:
		var plain: Array[Dictionary] = links(1, 70, mode, t, d)
		plain[0]["back_start"] = Reachability.arrival_minute(d, TRAVEL_MIN) + 60
		var bare: Array[Dictionary] = [plain[0].duplicate()]
		bare[0]["out_legs"] = []
		bare[0]["back_legs"] = []
		var b: MapMercVehicles = MapMercVehicles.new()
		b.rebuild(bare)
		var sig: String = ""
		for k: int in 16:
			var m: int = d + k * (2 * TRAVEL_MIN + 240) / 15
			sig += _pose_sig(b.pose_at(m)) if k % 4 == 2 else ""
		TestFixtures.check(res, "a %s link with empty legs keeps its pinned poses" % mode, sig == PLAIN_POSES[mode], sig)

static func _pose_sig(poses: Array[Dictionary]) -> String:
	var out: String = ""
	for p: Dictionary in poses:
		var img: Vector2 = p["img"]
		out += "%s/%d/%d,%d;" % [str(p["kind"]), int(p["state"]), roundi(img.x), roundi(img.y)]
	return out

#A middle part of a train chain held past its end hands over to the next part at its late mark without a jump.
static func _held_part(res: Dictionary) -> void:
	var trip: Array[Dictionary] = _chain_trip()
	if not bool(trip[0]["ok"]) or not bool(trip[1]["ok"]) or (trip[0]["legs"] as Array).size() < 3:
		TestFixtures.check(res, "a held middle part hands over without a jump", false, "no chain of three legs")
		return
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild([_chain_link(500, _depart(), trip)])
	var t: Vector4i = mv._legs(500)
	var tr: Dictionary = mv._trips[500]
	var before: Array[Vector2i] = MapMercVehicles._part_bounds(tr, 0, t.x, t.y)
	var late: int = before[1].y + 90
	(tr["late"] as Dictionary)[2] = late
	tr.erase("bounds")
	var bounds: Array[Vector2i] = MapMercVehicles._part_bounds(tr, 0, t.x, t.y)
	var parts: Array = MapMercVehicles._parts(tr, 0)
	var pace: float = 0.0
	for k: int in [1, 2]:
		pace = maxf(pace, _path_px((parts[k] as Dictionary)["path"]) / float(maxi(1, bounds[k].y - bounds[k].x)))
	var gap: float = _nearest(mv._pose(500, late - 1), mv._pose(500, late))
	TestFixtures.check(res, "a held middle part hands over without a jump", bounds[2].x == late
		and mv._kind_at(500, late - 1) == StringName(parts[1]["kind"]) and gap <= 3.0 + pace + _track_off(parts, 2),
		"start %d late %d gap %.2f" % [bounds[2].x, late, gap])

#A first part of a train chain held until it runs late moves the train part to its late mark: the train covers and the
#plans of the later parts start from the shifted bounds.
static func _held_first_part(res: Dictionary) -> void:
	var trip: Array[Dictionary] = _chain_trip()
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild([_chain_link(500, _depart(), trip)])
	var tr: Dictionary = mv._trips[500]
	if not bool(trip[0]["ok"]) or (trip[0]["legs"] as Array).size() < 3 or not (tr["plans"] as Dictionary).has(0):
		TestFixtures.check(res, "a held first part moves the train part and its covers", false, "no planned first part")
		return
	var t: Vector4i = mv._legs(500)
	var before: Array[Vector2i] = MapMercVehicles._part_bounds(tr, 0, t.x, t.y)
	var old_covers: Array[Dictionary] = mv._all_covers([500])
	var plan: Vector2i = tr["plans"][0][0]
	var path: Dictionary = MapMercVehicles._part(tr, 0)["path"]
	var w: PackedFloat32Array = path["w"]
	var half: float = w[w.size() - 1] * 0.5
	var t_h: float = MapBridgeClaims.time_at(tr["plans"][0][1], half)
	var until: int = ceili(t_h + (float(plan.x + plan.y) - t_h) * 0.95)
	var held: bool = mv._hold({"id": 500, "leg": 0, "wa": half, "wa_clear": half}, until)
	var late: int = int((tr["late"] as Dictionary).get(0, -1))
	var bounds: Array[Vector2i] = MapMercVehicles._part_bounds(tr, 0, t.x, t.y)
	var covers: Array[Dictionary] = mv._all_covers([500])
	var early: int = 0
	for c: Dictionary in covers:
		early += 1 if int(c["leg"]) == 2 and float(c["enter"]) < float(late) else 0
	var moved: bool = old_covers.is_empty() or covers.is_empty() or float(covers[0]["enter"]) != float(old_covers[0]["enter"])
	var plans: Dictionary = tr["plans"]
	var starts: int = 0
	for s: int in plans:
		if s % 2 == 0 and s > 0:
			starts += 0 if (plans[s][0] as Vector2i).x == bounds[s >> 1].x else 1
	TestFixtures.check(res, "a held first part moves the train part and its covers", held and late > before[0].y
		and bounds[1].x == late and early == 0 and moved and starts == 0,
		"held %s late %d end %d train start %d early %d moved %s off %d covers %d/%d" % [str(held), late, before[0].y,
		bounds[1].x, early, str(moved), starts, old_covers.size(), covers.size()])

#A run of entry id flying out on one air leg from home to to, leaving at d; the party stays aboard to the target.
static func _air_only(id: int, d: int, to: Vector2) -> MapMercVehicles:
	var home: Vector2 = MapPartyLinks.home_img()
	var km: float = MapConst.km(home.distance_to(to))
	var leg: Dictionary = {"mode": "air", "rate_key": "airship", "km": km, "minutes": 240, "from_node": -1,
		"to_node": -1, "from_img": home, "to_img": to, "pts": PackedVector2Array([home, to]),
		"w": PackedFloat32Array([0.0, km])}
	var job: ActiveRun = foot_job(id, d, 3)
	job.travel_mode = "caravan"
	job.out_legs.append(leg)
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild([{"entry_id": id, "run": job, "target_img": to, "mode": "caravan", "return_mode": "foot",
		"placed": true, "travel_min": 240, "back_start": -1, "out_legs": job.out_legs, "back_legs": []}])
	return mv

#An airship leg poses as an airship part that carries a flight height.
static func _airship_part(res: Dictionary) -> void:
	var to: Vector2 = MapPartyLinks.home_img() + Vector2(120.0, -40.0)
	var mv: MapMercVehicles = _air_only(80, _depart(), to)
	var p: Dictionary = mv._pose(80, _depart() + 120)
	var part: Dictionary = MapMercVehicles._part(mv._trips[80], 0)
	TestFixtures.check(res, "an airship leg poses as an airship part with a flight height",
		StringName(p["kind"]) == &"airship" and p.has("alt_y") and (part["path"] as Dictionary).has("alt_profile"),
		"kind %s keys %s" % [str(p["kind"]), str(p.keys())])

#An airship at a dock: a hover pose is queued as both prop frames on the hover material, a flight and the ferry home as
#one frame on the plain one, the pose stays on the dock point, and the layer counts the hovering airships in its window.
static func _airship_hover(res: Dictionary, host: Node) -> void:
	_hover_constants(res)
	_hover_sim(res, host)
	if not MapTestFixtures.has_baked("vehicle_kits/hashes"):
		TestFixtures.skip(res, "airship hover cases", "needs the vehicle kit bake")
		return
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(B + "vehicle_kits/")
	var home: Vector2 = MapPartyLinks.home_img()
	var dock: Vector2 = home + Vector2(120.0, -40.0)
	var d: int = _depart()
	var id: int = MapAirHoverCases.ID
	var back: int = Reachability.arrival_minute(d, MapAirHoverCases.AIR_MIN + MapAirHoverCases.TAIL_MIN) + 180
	var mv: MapMercVehicles = MapAirHoverCases._vehicles(home, dock, dock + Vector2(20.0, 10.0), d, back)
	var legs: Vector4i = mv._legs(id)
	var land: int = MapMercVehicles._part_bounds(mv._trips[id], 0, legs.x, legs.y)[0].y
	var hover: Dictionary = _air_pose(mv, land + 10, id)
	var queued: Dictionary = _queued(layer, [hover])
	TestFixtures.check(res, "a hovering airship queues both prop frames on the hover material",
		hover.get("air_state", -1) == AirshipTimeline.State.HOVER and queued.size() == 2 and _frames(layer, queued) == [0, 1]
		and _counts(queued) == [1, 1], "%s %s" % [str(queued), str(_frames(layer, queued))])
	var world: Vector3 = MapSpace.img_to_world(dock, float(hover["alt_y"]))
	var off: float = 0.0
	for model: String in queued:
		var b: Array = layer._bufs[StringName(model)]
		off = maxf(off, Vector3(float(b[3]), float(b[7]), float(b[11])).distance_to(world))
	TestFixtures.check(res, "the hover pose stays on the dock point",
		(hover["img"] as Vector2).distance_to(dock) < 0.01 and off < 1e-3, "off %.4f" % off)
	var flying: Dictionary = {"id": 0, "kind": &"airship", "livery": "merc", "img": dock, "heading": 0.3, "moving": true,
		"alt_y": 260.0, "bank": 0.0, "entry_id": -1, "air_state": AirshipTimeline.State.OUT}
	var flown: Dictionary = _queued(layer, [flying])
	var inconsistent: Dictionary = _queued(layer, [flying.merged({"air_state": AirshipTimeline.State.HOVER}, true)])
	TestFixtures.check(res, "a flying airship queues one prop frame and no hover",
		flown.size() == 1 and _frames(layer, flown) == [-1] and inconsistent.size() == 1
		and _frames(layer, inconsistent) == [-1], "%s %s" % [str(flown), str(inconsistent)])
	var ferry: MapMercVehicles = MapAirHoverCases._vehicles(home, dock, dock + Vector2(20.0, 10.0), d, -1)
	var free: Vector4i = ferry._legs(id)
	var landed: int = MapMercVehicles._part_bounds(ferry._trips[id], 0, free.x, free.y)[0].y
	var home_run: Dictionary = _air_pose(ferry, landed + 10, id)
	var ferried: Dictionary = _queued(layer, [home_run])
	TestFixtures.check(res, "a ferrying airship is moving and has no hover",
		home_run.get("air_state", -1) == AirshipTimeline.State.FERRY and bool(home_run["moving"]) and ferried.size() == 1
		and _frames(layer, ferried) == [-1], "%s %s" % [str(home_run.get("air_state", -1)), str(ferried)])
	_hover_aboard(res, layer)
	_hover_count(res, layer, hover, flying)
	MapTestFixtures.drop(layer)

#The pose of entry id at minute that carries an air_state (its airship slot); empty when none.
static func _air_pose(mv: MapMercVehicles, minute: int, id: int) -> Dictionary:
	for p: Dictionary in mv.pose_at(minute):
		if int(p["entry_id"]) == id and p.has("air_state"):
			return p
	return {}

#Instance count per queued model key after pushing poses; keys with no instance are left out.
static func _queued(layer: MapVehicleLayer, poses: Array[Dictionary]) -> Dictionary:
	layer.push(poses)
	var out: Dictionary = {}
	for model: StringName in layer._bufs:
		var n: int = (layer._bufs[model] as Array).size() >> 4
		if n > 0:
			out[String(model)] = n
	return out

static func _counts(queued: Dictionary) -> Array:
	var out: Array = queued.values()
	out.sort()
	return out

#Sorted hover frame of the material each queued model draws with; -1 is the plain material, -99 a model without one.
static func _frames(layer: MapVehicleLayer, queued: Dictionary) -> Array:
	var out: Array = []
	for model: String in queued:
		var mat: ShaderMaterial = layer._inst._model_mats.get(StringName(model)) as ShaderMaterial
		out.append(int(mat.get_shader_parameter(&"air_hover_frame")) if mat != null else -99)
	out.sort()
	return out

#The party aboard a flight that ends at the target: the pose hovers at the target and carries no hover in flight.
static func _hover_aboard(res: Dictionary, layer: MapVehicleLayer) -> void:
	var to: Vector2 = MapPartyLinks.home_img() + Vector2(120.0, -40.0)
	var d: int = _depart()
	var mv: MapMercVehicles = _air_only(81, d, to)
	var out_end: int = Reachability.arrival_minute(d, 240)
	var mid: Dictionary = pose(mv, d + 120, 81)
	var at: Dictionary = pose(mv, out_end + 30, 81)
	var queued: Dictionary = _queued(layer, [at])
	var flown: Dictionary = _queued(layer, [mid])
	TestFixtures.check(res, "an airship standing at its target with the party aboard hovers, in flight it does not",
		StringName(at["kind"]) == &"airship" and not bool(at["moving"]) and (at["img"] as Vector2).distance_to(to) < 0.01
		and queued.size() == 2 and _frames(layer, queued) == [0, 1] and bool(mid["moving"]) and not mid.has("air_state")
		and flown.size() == 1 and _frames(layer, flown) == [-1],
		"at %s mid %s %s" % [str(at.get("air_state", -1)), str(mid.keys()), str(flown)])

#hovers() counts the hover poses inside the window of the last push and no flight.
static func _hover_count(res: Dictionary, layer: MapVehicleLayer, hover: Dictionary, flying: Dictionary) -> void:
	var at: Vector2 = hover["img"]
	var second: Dictionary = hover.merged({"id": int(hover["id"]) + 1, "img": at + Vector2(0.0, 10.0)}, true)
	layer.set_window(Rect2(at - Vector2(50.0, 50.0), Vector2(100.0, 100.0)))
	layer.push([hover, second, flying.merged({"img": at}, true)])
	var inside: int = layer.hovers()
	layer.push([hover])
	var one: int = layer.hovers()
	layer.set_window(Rect2(at + Vector2(2000.0, 0.0), Vector2(100.0, 100.0)))
	layer.push([hover, second])
	var outside: int = layer.hovers()
	TestFixtures.check(res, "the layer counts the hovering airships in its window",
		inside == 2 and one == 1 and outside == 0, "in %d one %d out %d" % [inside, one, outside])

#The hover constants: the prop turns slower than a flight at the play clock speed, the sway stays inside the pick radius,
#the loop holds whole flips, bobs and drift circles, and the shader carries the same numbers.
static func _hover_constants(res: Dictionary) -> void:
	var play: float = float(ClockRunner.STEPS[ClockRunner.Speed.PLAY])
	var slow: float = float(ClockRunner.STEPS[ClockRunner.Speed.SLOW])
	var per_min: float = MapVehicleConst.AIRSHIP_KM_PER_DAY / 1440.0 / MapConst.KM_PER_PX / MapVehicleLayer.PROP_PX
	var rate: float = MapVehicleConst.AIRSHIP_HOVER_PROP_HZ
	TestFixtures.check(res, "hover constants: prop rate below the flight rate at play speed, drift within the pick radius",
		rate > 0.0 and rate < play * per_min and MapVehicleConst.AIRSHIP_HOVER_DRIFT_PX > 0.0
		and MapVehicleConst.AIRSHIP_HOVER_DRIFT_PX <= 2.0 and MapVehicleConst.AIRSHIP_HOVER_BOB_PX > 0.0
		and MapVehicleConst.AIRSHIP_HOVER_DRIFT_PX + MapVehicleConst.AIRSHIP_HOVER_BOB_PX < MapVehicleConst.HIT_PX_AIRSHIP,
		"prop %.2f flips/s, flight %.2f at play and %.2f at slow, drift %.1f px, bob %.1f px, loop %.1f s"
		% [rate, play * per_min, slow * per_min, MapVehicleConst.AIRSHIP_HOVER_DRIFT_PX, MapVehicleConst.AIRSHIP_HOVER_BOB_PX,
		MapConst.WATER_LOW_LOOP_S])
	var frames: int = MapConst.WATER_LOW_FRAMES
	TestFixtures.check(res, "hover constants: the anim loop holds whole prop flips, bobs and drift circles",
		frames % (2 * MapVehicleConst.AIRSHIP_HOVER_FLIP_FRAMES) == 0 and frames % MapVehicleConst.AIRSHIP_HOVER_BOB_CYCLES == 0
		and frames % MapVehicleConst.AIRSHIP_HOVER_DRIFT_CYCLES == 0
		and is_equal_approx(rate, float(MapConst.FIRE_FPS) / MapVehicleConst.AIRSHIP_HOVER_FLIP_FRAMES),
		"%d frames, %d per flip" % [frames, MapVehicleConst.AIRSHIP_HOVER_FLIP_FRAMES])
	MapTestFixtures.shader_calls(res, "the vehicle shader carries the hover constants", MapVehicleLayer.SHADER, [
		"const int AIR_HOVER_LOOP_FRAMES = %d;" % frames,
		"const int AIR_HOVER_FLIP_FRAMES = %d;" % MapVehicleConst.AIRSHIP_HOVER_FLIP_FRAMES,
		"const float AIR_HOVER_BOB_PX = %.1f;" % MapVehicleConst.AIRSHIP_HOVER_BOB_PX,
		"const float AIR_HOVER_DRIFT_PX = %.1f;" % MapVehicleConst.AIRSHIP_HOVER_DRIFT_PX,
		"const float AIR_HOVER_BOB_CYCLES = %.1f;" % MapVehicleConst.AIRSHIP_HOVER_BOB_CYCLES,
		"const float AIR_HOVER_DRIFT_CYCLES = %.1f;" % MapVehicleConst.AIRSHIP_HOVER_DRIFT_CYCLES,
		"uniform int air_hover_frame = -1;"])

#A hover pose of the merc source reaches the sim and stays the same pose at later minutes, so a still hover adds no push.
static func _hover_sim(res: Dictionary, host: Node) -> void:
	var home: Vector2 = MapPartyLinks.home_img()
	var dock: Vector2 = home + Vector2(120.0, -40.0)
	var d: int = _depart()
	var id: int = MapAirHoverCases.ID
	var back: int = Reachability.arrival_minute(d, MapAirHoverCases.AIR_MIN + MapAirHoverCases.TAIL_MIN) + 180
	var mv: MapMercVehicles = MapAirHoverCases._vehicles(home, dock, dock + Vector2(20.0, 10.0), d, back)
	var legs: Vector4i = mv._legs(id)
	var land: int = MapMercVehicles._part_bounds(mv._trips[id], 0, legs.x, legs.y)[0].y
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), mv)
	sim.refresh(land + 10, true)
	var first: Dictionary = _air_of(sim.poses())
	var emits := TestFixtures.count_signal(sim.poses_changed)
	sim.refresh(land + 10, true)
	var same: int = emits.count
	sim.refresh(land + 40, true)
	var later: Dictionary = _air_of(sim.poses())
	TestFixtures.check(res, "a hover adds no pose push while the clock stands still",
		not first.is_empty() and same == 0 and not sim.is_processing() and str(first) == str(later),
		"emits %d first %s later %s" % [same, str(first.keys()), str(later.keys())])
	MapTestFixtures.drop(sim)

#The rig holds the anim clock while an airship hovers in the window of its layer and lets it go when none does.
static func _hover_token(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.has_baked("vehicle_kits/hashes"):
		TestFixtures.skip(res, "hover token cases", "needs the vehicle kit bake")
		return
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var rigs: Array[Node] = view.find_children("VehicleRig", "", true, false)
	var rig: MapVehicleRig = rigs[0] as MapVehicleRig if rigs.size() == 1 else null
	TestFixtures.check(res, "the view holds one VehicleRig for the hover token", rig != null, "")
	if rig != null:
		var at: Vector2 = MapPartyLinks.home_img()
		var hover: Dictionary = {"id": 0, "kind": &"airship", "livery": "merc", "img": at, "heading": 0.3, "moving": false,
			"alt_y": 260.0, "bank": 0.0, "entry_id": -1, "air_state": AirshipTimeline.State.HOVER}
		rig._layer.set_window(Rect2(at - Vector2(50.0, 50.0), Vector2(100.0, 100.0)))
		rig._layer.push([hover])
		rig._token()
		var held: bool = rig._anim._tokens.has(MapVehicleRig.HOVER_TOKEN)
		var counted: int = rig._layer.hovers()
		rig._layer.push([])
		rig._token()
		var released: bool = not rig._anim._tokens.has(MapVehicleRig.HOVER_TOKEN)
		TestFixtures.check(res, "the rig holds a token while an airship hovers in the window and releases it after",
			counted == 1 and held and released, "hovers %d held %s released %s" % [counted, str(held), str(released)])
	view.queue_free()
	await host.get_tree().process_frame

#The first pose of poses that carries an air_state; empty when none.
static func _air_of(poses: Array[Dictionary]) -> Dictionary:
	for p: Dictionary in poses:
		if p.has("air_state"):
			return p
	return {}

static func _foot_pools(res: Dictionary) -> void:
	var t: Vector2 = target()
	if t == Vector2.ZERO:
		return
	var d: int = _depart()
	var m: int = d + 240
	var coach_links: Array[Dictionary] = links(20, 10, "caravan", t, d)
	var alone: MapMercVehicles = MapMercVehicles.new()
	alone.rebuild(coach_links)
	var mixed: MapMercVehicles = MapMercVehicles.new()
	var both: Array[Dictionary] = coach_links.duplicate()
	both.append_array(links(20, 40, "foot", t, d))
	mixed.rebuild(both)
	var coaches: Array = [_kind_ids(alone.pose_at(m), &"coach"), _kind_ids(mixed.pose_at(m), &"coach")]
	TestFixtures.check(res, "coach poses are the same with 20 foot parties", coaches[0] == coaches[1]
		and coaches[0].size() == MapVehicleConst.MERC_COACH_CAP and _kind_ids(mixed.pose_at(m), &"foot").size() == 20,
		"%s / %s" % coaches)
	var fv: MapMercVehicles = MapMercVehicles.new()
	fv.rebuild(links(40, 100, "foot", t, d))
	var top: int = -1
	var lost: int = 0
	var off: int = 0
	for id: int in range(100, 140):
		if fv._slot.has(id):
			top = maxi(top, int(fv._slot[id]))
			off += 0 if MapMoverKinds.pool_kind(int(fv._slot[id])) == &"foot" else 1
		elif not fv._host.has(id):
			lost += 1
	var foot_hi: int = MapMoverKinds.pool_lo(&"foot") + MapVehicleConst.MERC_FOOT_CAP - 1
	TestFixtures.check(res, "40 foot parties all resolve to a foot slot", lost == 0 and off == 0 and top == foot_hi,
		"top %d lost %d off %d" % [top, lost, off])
	var split: MapMercVehicles = MapMercVehicles.new()
	var one: Array[Dictionary] = links(1, 7, "caravan", t, d)
	one[0]["return_mode"] = "foot"
	var out_end: int = Reachability.arrival_minute(d, TRAVEL_MIN)
	one[0]["back_start"] = out_end + 60
	split.rebuild(one)
	var go: Dictionary = pose(split, d + 60, 7)
	var back: Dictionary = pose(split, out_end + 120, 7)
	TestFixtures.check(res, "a coach out, foot back trip holds a coach slot out and a foot slot back",
		StringName(go.get("kind", &"")) == &"coach" and int(go.get("id", -1)) == 0
		and StringName(back.get("kind", &"")) == &"foot" and int(back.get("id", -1)) == MapMoverKinds.pool_lo(&"foot"),
		"%s / %s" % [str(go).left(120), str(back).left(120)])

static func _kind_ids(poses: Array[Dictionary], kind: StringName) -> Array:
	var out: Array = []
	for p: Dictionary in poses:
		if StringName(p.get("kind", &"")) == kind:
			out.append(Vector2i(int(p["entry_id"]), int(p["id"])))
	return out

static func _unknown_kind(res: Dictionary) -> void:
	var t: Vector2 = target()
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild(links(1, 5, "teleport", t if t != Vector2.ZERO else Vector2(10.0, 10.0), _depart()))
	TestFixtures.check(res, "an unknown mover kind draws nothing", mv.pose_at(_depart() + 60).is_empty()
		and MapPartyLinks.kind_of("teleport") == &"" and MapPartyLinks.kind_of("foot") == &"foot"
		and not MapMoverKinds.has(&"boat") and MapMoverKinds.pool_cap(&"boat") == 0
		and MapMoverKinds.hit_px(&"boat") == 0.0 and MapMoverKinds.pool_kind(-1) == &""
		and not MapMoverKinds.holds_zones(&"foot") and MapMoverKinds.holds_zones(&"coach"), "")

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
	clock.ticked.emit(40, 190)
	var km: float = float(snap.poses()[0]["km"])
	TestFixtures.check(res, "a tick above %d snaps" % MapVehicleConst.EASE_MAX_STEP, not snap.is_processing() and is_equal_approx(km, float(MapTestFixtures.sim_table().pose_at(0, 190)["km"])), "km %s" % km)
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

static func _merc_train_livery(res: Dictionary, host: Node) -> void:
	var train: Dictionary = {"kind": "train", "livery": "copper", "cycle_min": 1000, "offset_min": 0,
		"cum_km": [0.0, 125.86], "path": [100.0, -100.0, 100.0, 100.0],
		"seg": [0.0, 110.0, 0.0, 125.86, 110.0, 1000.0, 125.86, 125.86]}
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapVehicleTimetable.from_data({"period_min": 1000, "vehicles": [train]}), MapVehicleZones.new(),
		TrainCoachMerc.new())
	sim.refresh(0, true)
	var got: Dictionary = {}
	for p: Dictionary in sim.poses():
		got["%s/%d" % [String(p.get("kind", &"")), int(p.get("id", -1))]] = str(p.get("livery", ""))
	TestFixtures.check(res, "a merc train pose takes merc_train, a merc coach merc, an ambient train its baked livery",
		got == {"train/0": "copper", "train/1": "merc_train", "coach/2": "merc"}, str(got))
	MapTestFixtures.drop(sim)


#Quads of a 0..target km coach walk from minute 0 (12:00) at the crossing multiplier with approach spans [a, b, ...].
static func _approach_walk(target: float, approach: PackedFloat32Array,
		dwells: Array[Dictionary] = []) -> Array[Vector4]:
	return _quads(Array(VehicleTimetable.build(PackedFloat32Array([0.0, target]), dwells,
		MapVehicleConst.km_per_min("coach"), true, 0, BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT, approach)))


static func _approach_run_on(res: Dictionary) -> void:
	var kpm: float = MapVehicleConst.km_per_min("coach")
	var fit: Array[Vector4] = _approach_walk(100.0, PackedFloat32Array([17.0, 19.5]))
	TestFixtures.check(res, "a night stop inside an approach span runs on at the crossing speed and camps at the zone",
		fit.size() > 3 and _near4(fit[0], Vector4(0, 600, 0, 18.75), 0.01) and _near4(fit[1], Vector4(600, 612, 18.75, 19.5), 0.01)
		and _near4(fit[2], Vector4(612, 1080, 19.5, 19.5), 0.01), str(fit.slice(0, 4)))
	var long: Array[Vector4] = _approach_walk(100.0, PackedFloat32Array([10.0, 60.0]))
	TestFixtures.check(res, "an approach run that cannot reach the zone before 06:00 camps in place",
		long.size() > 2 and _near4(long[1], Vector4(600, 1080, 18.75, 18.75), 0.01), str(long.slice(0, 3)))
	var turn: Array[Dictionary] = [{"at_km": 19.0, "dwell_min": 60}]
	var away: Array[Vector4] = _approach_walk(100.0, PackedFloat32Array([17.0, 19.5]), turn)
	TestFixtures.check(res, "an approach run that turns before the zone camps in place",
		away.size() > 2 and _near4(away[1], Vector4(600, 1080, 18.75, 18.75), 0.01), str(away.slice(0, 3)))
	var day: Array[Vector4] = _approach_walk(100.0, PackedFloat32Array([5.0, 10.0]))
	var off: float = 0.0
	for q: Vector4 in day:
		if q.z != q.w and q.z < 10.0 and q.w > 5.0:
			off = maxf(off, absf((q.w - q.z) / (q.y - q.x) - kpm))
	TestFixtures.check(res, "by day an approach span is crossed at the coach speed",
		off <= 1e-6 and str(day) == str(_approach_walk(100.0, PackedFloat32Array())), "slope off %.8f" % off)
	var fixtures: Array = [[100.0, [Vector2(17.0, 25.0)]], [100.0, [Vector2(17.0, 52.0)]],
		[320.0, [Vector2(17.0, 300.0)]], [100.0, [Vector2(19.75, 30.0)]], [45.0, []]]
	var same: int = 0
	for f: Array in fixtures:
		var stops: Array[Dictionary] = []
		for s: Vector2 in f[1]:
			stops.append({"zone_from": s.x, "zone_to": s.y})
		var cum: PackedFloat32Array = PackedFloat32Array([0.0, float(f[0])])
		var fast: float = BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT
		same += 1 if VehicleTimetable.build(cum, stops, kpm, true, 0, fast) \
			== VehicleTimetable.build(cum, stops, kpm, true, 0, fast, PackedFloat32Array()) else 0
	TestFixtures.check(res, "an empty approach input gives the same quads", same == fixtures.size(),
		"%d of %d fixtures" % [same, fixtures.size()])


#Quads of a 0..target km coach walk from minute 0 (12:00) at the crossing multiplier with approach spans, town zone
#runs and stops (dwells and {zone_from, zone_to} spans).
static func _town_walk(target: float, approach: PackedFloat32Array, town: PackedVector2Array,
		stops: Array[Dictionary] = []) -> Array[Vector4]:
	return _quads(Array(VehicleTimetable.build(PackedFloat32Array([0.0, target]), stops,
		MapVehicleConst.km_per_min("coach"), true, 0, BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT, approach, town)))


static func _jump_count(qs: Array[Vector4]) -> int:
	var n: int = 0
	for q: Vector4 in qs:
		n += 1 if q.x == q.y else 0
	return n


static func _town_exit_jump(res: Dictionary) -> void:
	var none: PackedFloat32Array = PackedFloat32Array()
	var run: Array[Vector4] = _town_walk(100.0, none, PackedVector2Array([Vector2(18.0, 25.0)]))
	TestFixtures.check(res, "a night halt inside a town run leaves at 06:00 from the run end by one zero-minute quad",
		run.size() > 4 and _near4(run[1], Vector4(600, 1080, 18.75, 18.75), 0.01)
		and _near4(run[2], Vector4(1080, 1080, 18.75, 25.0), 0.01) and absf(run[3].x - 1080.0) <= 0.01
		and absf(run[3].z - 25.0) <= 0.01 and run[3].y > run[3].x and _jump_count(run) == 1, str(run.slice(0, 5)))
	var seg: PackedFloat32Array = VehicleTimetable.build(PackedFloat32Array([0.0, 100.0]), [],
		MapVehicleConst.km_per_min("coach"), true, 0, BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT, none,
		PackedVector2Array([Vector2(18.0, 25.0)]))
	TestFixtures.check(res, "the town exit jump is not a hold", not VehicleTimetable.holds(seg).has(2),
		str(VehicleTimetable.holds(seg)))
	var on: Array[Vector4] = _town_walk(100.0, PackedFloat32Array([17.0, 19.5]), PackedVector2Array([Vector2(19.5, 25.0)]))
	TestFixtures.check(res, "a run-on halt at the zone edge leaves at 06:00 from the far edge of the town run",
		on.size() > 4 and _near4(on[2], Vector4(612, 1080, 19.5, 19.5), 0.01)
		and _near4(on[3], Vector4(1080, 1080, 19.5, 25.0), 0.01), str(on.slice(0, 5)))
	var dwell: Array[Dictionary] = [{"at_km": 22.0, "dwell_min": 60}]
	var turn: Array[Vector4] = _town_walk(100.0, none, PackedVector2Array([Vector2(18.0, 25.0)]), dwell)
	var tail: Array[Vector4] = _town_walk(30.0, none, PackedVector2Array([Vector2(18.0, 29.995)]))
	TestFixtures.check(res, "a town run that holds the next dwell or the walk end keeps the departure from the halt",
		_jump_count(turn) == 0 and _jump_count(tail) == 0 and turn.size() > 2 and absf(turn[2].z - 18.75) <= 0.01
		and tail.size() > 2 and absf(tail[2].z - 18.75) <= 0.01, str(turn.slice(0, 3)) + " " + str(tail.slice(0, 3)))
	var inside: Array[Dictionary] = [{"at_km": 22.0, "dwell_min": 60}, {"zone_from": 20.0, "zone_to": 23.0}]
	var held: Array[Vector4] = _town_walk(100.0, none, PackedVector2Array([Vector2(18.0, 25.0)]), inside)
	TestFixtures.check(res, "a town run that holds the next dwell inside a no-rest span keeps the departure from the halt",
		_jump_count(held) == 0 and held.size() > 2 and _near4(held[2], Vector4(1080, 1120, 18.75, 20.0), 0.01),
		str(held.slice(0, 4)))
	var runs: PackedVector2Array = PackedVector2Array([Vector2(18.0, 25.0)])
	var to_span: Array[Vector4] = [Vector4(0, 600, 0, 18.75), Vector4(600, 1080, 18.75, 18.75),
		Vector4(1080, 1080, 18.75, 20.0)]
	var to_end: Array[Vector4] = [Vector4(0, 600, 0, 18.75), Vector4(600, 1080, 18.75, 18.75),
		Vector4(1080, 1080, 18.75, 25.0)]
	var edge: String = "%s %s %s" % [_edge_jump(to_span, 2, runs, PackedFloat32Array([20.0, 23.0]), 22.0),
		_edge_jump(to_span, 2, runs, PackedFloat32Array([20.0, 27.0]), 100.0),
		_edge_jump(to_end, 2, runs, PackedFloat32Array(), 100.0)]
	TestFixtures.check(res, "an edge jump to a span start is bad when the town run holds the next dwell",
		edge == "false true true", edge)
	var span: Array[Dictionary] = [{"zone_from": 24.0, "zone_to": 27.0}]
	var pull: Array[Vector4] = _town_walk(100.0, none, PackedVector2Array([Vector2(18.0, 25.0)]), span)
	TestFixtures.check(res, "a town run whose end lies in a no-rest span jumps to the span start only",
		pull.size() > 4 and _near4(pull[2], Vector4(1080, 1080, 18.75, 24.0), 0.01)
		and _near4(pull[3], Vector4(1080, 1128, 24.0, 27.0), 0.01), str(pull.slice(0, 5)))
	var band: Array[Vector4] = _town_walk(100.0, PackedFloat32Array([10.0, 60.0]), PackedVector2Array([Vector2(60.0, 70.0)]))
	var later: int = band.find(Vector4(2520, 2520, 60, 70))
	TestFixtures.check(res, "a halt in the band outside the town run makes no jump; the next halt in the run does",
		band.size() > 2 and _near4(band[1], Vector4(600, 1080, 18.75, 18.75), 0.01) and band[2].x < band[2].y
		and absf(band[2].z - 18.75) <= 0.01 and _jump_count(band) == 1 and later > 0
		and _near4(band[later - 1], Vector4(2220, 2520, 60, 60), 0.01), str(band.slice(0, 3)) + " jump at %d" % later)
	var fixtures: Array = [[100.0, [Vector2(17.0, 25.0)]], [100.0, [Vector2(17.0, 52.0)]],
		[320.0, [Vector2(17.0, 300.0)]], [100.0, [Vector2(19.75, 30.0)]], [45.0, []]]
	var same: int = 0
	var jumped: int = 0
	for f: Array in fixtures:
		var stops: Array[Dictionary] = []
		for s: Vector2 in f[1]:
			stops.append({"zone_from": s.x, "zone_to": s.y})
		var cum: PackedFloat32Array = PackedFloat32Array([0.0, float(f[0])])
		var fast: float = BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT
		var kpm: float = MapVehicleConst.km_per_min("coach")
		var plain: PackedFloat32Array = VehicleTimetable.build(cum, stops, kpm, true, 0, fast)
		same += 1 if plain == VehicleTimetable.build(cum, stops, kpm, true, 0, fast, none, PackedVector2Array()) else 0
		var town: PackedVector2Array = PackedVector2Array([Vector2(0.0, float(f[0]) * 0.9)])
		var cut: Array[Vector4] = _quads(Array(VehicleTimetable.build(cum, stops, kpm, true, 0, fast, none, town)))
		jumped += 1 if _jump_count(cut) > 0 else 0
	TestFixtures.check(res, "an empty town input gives the same quads; a town run over the walk adds a jump",
		same == fixtures.size() and jumped > 0, "%d of %d fixtures same, %d jump" % [same, fixtures.size(), jumped])


#A coach walk built over a city element whose night halt lies 9 px from it: one town exit jump, the coach hidden
#through the halt and drawn moving at the last zone sample of its run from 06:00.
static func _jump_sim(res: Dictionary) -> void:
	var zone: MapTownZone = MapTownZone.load_default()
	var pts: PackedVector2Array = _zone_points(zone, PackedFloat32Array([9.0, 10.0]))
	if pts.size() != 2:
		TestFixtures.check(res, "town exit jump: a city element with clear ground 10 px to its right", false,
			"elements %d" % zone.element_count)
		return
	var kpm: float = MapVehicleConst.km_per_min("coach")
	var a: Vector2 = pts[0] - Vector2(30.0, 0.0)
	var b: Vector2 = pts[0] + Vector2(40.0, 0.0)
	var cum: PackedFloat32Array = PackedFloat32Array([0.0, 600.0 * kpm * 70.0 / 30.0])
	var town: PackedVector2Array = zone.zone_spans(PackedVector2Array([a, b]), cum)
	var seg: PackedFloat32Array = VehicleTimetable.build(cum, [], kpm, true, 2880,
		BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT, PackedFloat32Array(), town)
	var qs: Array[Vector4] = _quads(Array(seg))
	var exit: Vector2 = a.lerp(b, qs[2].w / cum[1]) if qs.size() > 2 else a
	var ma: Vector2 = MapSpace.img_to_map(a)
	var mb: Vector2 = MapSpace.img_to_map(b)
	var row: Dictionary = {"kind": "coach", "livery": "wood", "cycle_min": 2880, "offset_min": VehicleTimetable.DEPART_CLOCK,
		"cum_km": [0.0, cum[1]], "path": [ma.x, ma.y, mb.x, mb.y], "seg": Array(seg)}
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim.setup(MapVehicleTimetable.from_data({"period_min": 2880, "vehicles": [row]}), null, null)
	var got: String = ""
	for t: int in [1380, 1795, 1799, 1800]:
		sim.refresh(t, true)
		var poses: Array[Dictionary] = sim.poses()
		if poses.size() != 1:
			got += "none | "
			continue
		var p: Dictionary = poses[0]
		var at: Vector2 = p["img"]
		var spot: String = "halt" if at.distance_to(pts[0]) <= 0.05 \
			else ("exit" if at.distance_to(exit) <= 0.05 else "%s" % at)
		got += "%s/%s/%s | " % ["moving" if bool(p.get("moving", false)) else "halt", bool(p.get("hidden", false)), spot]
	sim.free()
	var step: float = exit.x - pts[0].x
	TestFixtures.check(res, "town exit jump: hidden through the halt and drawn moving at the exit edge from 06:00",
		got == "halt/true/halt | halt/true/halt | halt/true/halt | moving/false/exit | " and _jump_count(qs) == 1
		and step >= 0.5 and zone.dist_px(exit) <= MapTownZone.ZONE_PX + 0.01,
		"%s jumps %d exit %.3f px past the halt, %.3f px from the element" % [got, _jump_count(qs), step, zone.dist_px(exit)])


#Image points right of a city element block's right edge whose distance to the nearest element is exactly each of ds.
static func _zone_points(zone: MapTownZone, ds: PackedFloat32Array) -> PackedVector2Array:
	var gap: PackedByteArray = zone.gap_grid()
	var s: float = float(MapConst.BLOCK_PX)
	var j: int = gap.find(0)
	while j >= 0:
		var out: PackedVector2Array = PackedVector2Array()
		var edge: Vector2 = Vector2(float(j % zone.width + 1) * s, (float(floori(j / float(zone.width))) + 0.5) * s)
		for d: float in ds:
			if absf(zone.dist_px(edge + Vector2(d, 0.0)) - d) <= 0.01:
				out.append(edge + Vector2(d, 0.0))
		if out.size() == ds.size():
			return out
		j = gap.find(0, j + 1)
	return PackedVector2Array()


static func _zone_hide_sim(res: Dictionary) -> void:
	var zone: MapTownZone = MapTownZone.load_default()
	var pts: PackedVector2Array = _zone_points(zone, PackedFloat32Array([9.0, 11.0, 14.0]))
	if pts.size() != 3:
		TestFixtures.check(res, "zone hide: a city element with clear ground 14 px to its right", false,
			"elements %d" % zone.element_count)
		return
	var km: float = MapConst.km(200.0)
	var rows: Array = []
	for p: Vector2 in pts:
		var m: Vector2 = MapSpace.img_to_map(p)
		rows.append({"kind": "coach", "livery": "wood", "cycle_min": 2880, "offset_min": 0, "cum_km": [0.0, km],
			"path": [m.x, m.y, m.x + 200.0, m.y], "seg": [0.0, 1800.0, 0.0, 0.0, 1800.0, 2400.0, 0.0, km,
			2400.0, 2880.0, km, km]})
	var c: Vector2 = MapSpace.img_to_map(pts[0] - Vector2(9.0 + float(MapConst.BLOCK_PX) * 0.5, 0.0))
	rows.append({"kind": "coach", "livery": "wood", "cycle_min": 2880, "offset_min": 0, "cum_km": [0.0, km],
		"path": [c.x - 80.0, c.y, c.x + 120.0, c.y], "seg": [0.0, 1300.0, 0.0, 0.0, 1300.0, 1500.0, 0.0, km,
		1500.0, 2880.0, km, km]})
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim.setup(MapVehicleTimetable.from_data({"period_min": 2880, "vehicles": rows}), null, null)
	var got: String = ""
	var through: String = ""
	for m: int in [600, 1380, 1795, 2000]:
		sim.refresh(m, true)
		var poses: Array[Dictionary] = sim.poses()
		for i: int in mini(poses.size(), 3):
			got += "%s/%s " % ["moving" if bool(poses[i].get("moving", false)) else "halt", bool(poses[i].get("hidden", false))]
		if m == 1380 and poses.size() == 4:
			through = "%s/%s/%s" % [bool(poses[3].get("moving", false)), bool(poses[3].get("hidden", false)),
				zone.zone(poses[3]["img"])]
		got += "| "
	sim.free()
	var halt: String = "halt/true halt/false halt/false | "
	TestFixtures.check(res, "a coach stopped over the night 9 px from a city element is hidden all stop, 11 and 14 px shown",
		got == halt + halt + halt + "moving/false moving/false moving/false | ", got)
	TestFixtures.check(res, "a coach moving through the zone at night is drawn", through == "true/false/true", through)


#A coach row along the road of MapTownZoneCases._case_gap with km = image x - 40, stopped over a night at km w (image x
#w + 40) under zone tz: true when the sim hides the stop.
static func _gap_stop_hidden(tz: MapTownZone, w: float) -> bool:
	var path: Array = []
	var cum: Array = []
	for x: int in range(40, 111):
		var m: Vector2 = MapSpace.img_to_map(Vector2(float(x), 61.0))
		path.append_array([m.x, m.y])
		cum.append(float(x - 40))
	var day: int = 1440 * 10
	var t: MapCampCases.HaltTable = MapCampCases.HaltTable.new()
	t.a = day + 1260
	t.b = day + 1500
	t._rows.append({"kind": "coach", "livery": "", "path": path, "cum_km": cum})
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim._table = t
	sim.town_zone = tz
	var p: Dictionary = {"kind": &"coach", "moving": false, "entry_id": -1, "img": Vector2(w + 40.0, 61.0), "km": w,
		"state": MapVehicleConst.Ambient.STOPPED}
	sim._night_halt(0, day + 1440, p)
	sim.free()
	return bool(p.get("hidden", false))


#Synthetic zones of MapTownZoneCases._case_gap: a night halt in the band stretch of a joined run hides though its point
#lies outside the zone; the same point between two runs of two owners, and between runs a stretch past BAND_PX splits,
#shows.
static func _joined_gap_hide(res: Dictionary) -> void:
	var near: MapTownZone = MapTownZoneCases._grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0],
		[42, 30, WalkGround.OCC_BUILDING, 1, 0]])
	var two: MapTownZone = MapTownZoneCases._grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0],
		[42, 30, WalkGround.OCC_BUILDING, 2, 0]])
	var far: MapTownZone = MapTownZoneCases._grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0],
		[44, 30, WalkGround.OCC_BUILDING, 1, 0]])
	var got: String = "%s/%s/%s/%s" % [near.zone(Vector2(73.0, 61.0)), _gap_stop_hidden(near, 33.0),
		_gap_stop_hidden(two, 33.0), _gap_stop_hidden(far, 35.0)]
	TestFixtures.check(res, "ambient coach: a night halt in a joined band stretch is hidden", got == "false/true/false/false",
		"point in zone/joined/two owners/split %s" % got)


#Band stretches of the path pts with w between two zone samples whose nearest element blocks have different owners.
static func _owner_splits(zone: MapTownZone, pts: PackedVector2Array, w: PackedFloat32Array) -> int:
	var splits: int = 0
	var last: int = -1
	var gap: bool = false
	for s: Vector3 in MapTownZone._walk(pts, w):
		var p: Vector2 = Vector2(s.x, s.y)
		var d: float = zone.dist_px(p)
		if d <= MapTownZone.ZONE_PX:
			var o: int = zone.owner_at(p)
			splits += 1 if gap and o != last else 0
			last = o
			gap = false
		elif d > MapTownZone.BAND_PX:
			last = -1
			gap = false
		elif last >= 0:
			gap = true
	return splits


#Ambient coach night halts of the baked timetables against the town zone, quad by quad.
static func _real_night_halts(res: Dictionary) -> void:
	var d: Variant = MapTestFixtures.json(B + "vehicle_routes.json") \
		if MapTestFixtures.require_baked(res, "vehicle_routes") else null
	var doc: Dictionary = d as Dictionary if d is Dictionary else {}
	var zone: MapTownZone = MapTownZone.load_default()
	var table: MapVehicleTimetable = MapVehicleTimetable.from_data(doc)
	if table == null or zone.element_count == 0:
		TestFixtures.check(res, "baked night halts: timetable and town zone load", false, "elements %d" % zone.element_count)
		return
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim.setup(table, null, null)
	var speed: float = MapVehicleConst.km_per_min("coach") * BakeVehicleRoutes.AMBIENT_CROSSING_SPEED_MULT
	var n: Dictionary = {"halts": 0, "hidden": 0, "run_on": 0, "run_on_out": 0, "too_long": 0, "turned": 0, "fits": 0,
		"band": 0, "wide": 0, "drawn": 0, "day_clock": 0, "town": 0, "jumps": 0, "kept": 0, "pulled": 0, "sim_hidden": 0,
		"hidden_off": 0, "splits": 0, "off_run": 0, "off_run_far": 0}
	var fit_rows: Array[String] = []
	var drawn_rows: Array[String] = []
	var rows: Array = doc.get("vehicles", [])
	for i: int in rows.size():
		var r: Dictionary = rows[i]
		if String(r.get("kind", "")) != "coach":
			continue
		var both: Array[PackedVector2Array] = _row_spans(zone, r)
		var app: PackedVector2Array = both[0]
		var qs: Array[Vector4] = _quads(r.get("seg", []))
		var off: int = int(r.get("offset_min", 0))
		var cum: Array = r.get("cum_km", [0.0])
		var img: PackedVector2Array = PackedVector2Array()
		var flat: Array = r.get("path", [])
		for j: int in range(0, flat.size() - 1, 2):
			img.append(MapSpace.map_to_img(Vector2(float(flat[j]), float(flat[j + 1]))))
		n["splits"] += _owner_splits(zone, img, PackedFloat32Array(cum))
		for k: int in qs.size():
			var q: Vector4 = qs[k]
			if q.z != q.w or not _bake_holds_night(q.x, q.y):
				continue
			n["halts"] += 1
			var sp: Dictionary = table.pose_at(i, float(off) + (q.x + q.y) * 0.5)
			sim._night_halt(i, floori(float(off) + (q.x + q.y) * 0.5), sp)
			n["sim_hidden"] += 1 if bool(sp.get("hidden", false)) else 0
			var in_run: bool = _span_of(both[1], q.z) >= 0 or _span_end(both[1], q.z)
			n["hidden_off"] += 1 if bool(sp.get("hidden", false)) != in_run else 0
			if in_run:
				n["town"] += 1
				var jumped: bool = k + 1 < qs.size() and qs[k + 1].x == qs[k + 1].y and qs[k + 1].w > q.z
				n["jumps"] += 1 if jumped else 0
				n["kept"] += 0 if jumped else 1
				n["pulled"] += 1 if jumped and absf(qs[k + 1].w - MapTownZone.zone_exit(both[1], q.z,
					float(cum[cum.size() - 1]))) > SPAN_TOL_KM else 0
			var mid: float = float(off) + (q.x + q.y) * 0.5
			var p: Dictionary = table.pose_at(i, mid)
			var dist: float = zone.dist_px(p["img"])
			var night: bool = MapVehicleSim._holds_night(off + ceili(q.x), off + floori(q.y))
			if in_run and night:
				sim._night_halt(i, floori(mid), p)
				if not bool(p.get("hidden", false)):
					n["drawn"] += 1
					drawn_rows.append("row %d quad %d km %.3f at %.2f px" % [i, k, q.z, dist])
			if dist <= MapTownZone.ZONE_PX and not in_run:
				n["off_run"] += 1
				n["off_run_far"] += 1 if dist <= MapTownZone.ZONE_PX - ZONE_SAMPLE_PX else 0
			if dist <= MapTownZone.ZONE_PX:
				n["hidden"] += 1
				n["day_clock"] += 0 if night else 1
			elif dist <= MapTownZone.WIDE_BAND_PX:
				n["wide"] += 1
				n["band"] += 1 if dist <= MapTownZone.BAND_PX else 0
			if k > 0 and qs[k - 1].z != qs[k - 1].w and _bake_night(qs[k - 1].x) and _span_end(app, q.z):
				n["run_on"] += 1
				n["run_on_out"] += 1 if dist > MapTownZone.ZONE_PX else 0
			var a: int = _span_of(app, q.z)
			if a < 0 or not _bake_night(q.x) or dist <= MapTownZone.ZONE_PX:
				continue
			var reach: bool = true
			for j: int in range(k + 1, qs.size()):
				if qs[j].z >= app[a].y - 1e-3:
					break
				if qs[j].z == qs[j].w:
					reach = false
					break
			var fits: bool = (app[a].y - q.z) / speed < fposmod(MapVehicleConst.NIGHT_HALT_TO - _bake_clock(q.x), 1440.0)
			var key: String = "too_long" if not fits else ("fits" if reach else "turned")
			n[key] += 1
			if key == "fits":
				fit_rows.append("row %d quad %d km %.3f in %.3f to %.3f clock %.1f at %.2f px" % [i, k, q.z, app[a].x,
					app[a].y, _bake_clock(q.x), dist])
	MapTestFixtures.drop(sim)
	var line: String = ("night halts %d hidden %d run on %d (outside the zone %d) camped in an approach span: too long %d"
		+ " turned %d fits %d; 10 to 12 px %d, 10 to 22 px %d; hidden on a day clock %d; in a town run %d: exit jumps %d"
		+ " (to a span start %d), kept at the halt %d; conflicts %s") % [n["halts"], n["hidden"], n["run_on"],
		n["run_on_out"], n["too_long"], n["turned"], n["fits"], n["band"], n["wide"], n["day_clock"], n["town"],
		n["jumps"], n["pulled"], n["kept"], str(doc.get("conflicts"))]
	TestFixtures.check(res, "baked night halts: none stays in an approach span when its run-on reaches the zone before 06:00",
		n["halts"] > 0 and n["fits"] == 0, line + "; " + ", ".join(fit_rows))
	TestFixtures.check(res, "baked night halts: every night halt in a town zone run is hidden by the sim", n["drawn"] == 0,
		line + "; drawn %d %s" % [n["drawn"], ", ".join(drawn_rows.slice(0, 8))])
	TestFixtures.check(res, "baked night halts: a halt within ZONE_PX outside every zone run lies within one walk sample of"
		+ " the zone edge", n["off_run_far"] == 0, line + "; outside every run %d, over a sample inside %d" % [n["off_run"],
		n["off_run_far"]])
	TestFixtures.check(res, "baked night halts: every run on rests inside the zone", n["run_on_out"] == 0, line)
	TestFixtures.check(res, "baked night halts: schedule conflicts at or under %d" % BAKED_CONFLICTS_MAX,
		int(doc.get("conflicts", 999)) <= BAKED_CONFLICTS_MAX, line)
	TestFixtures.check(res, "baked night halts: %d halts, %d hidden, %d run on" % [BAKED_NIGHT_HALTS, BAKED_HIDDEN_HALTS,
		BAKED_RUN_ON_HALTS], n["halts"] == BAKED_NIGHT_HALTS and n["hidden"] == BAKED_HIDDEN_HALTS
		and n["run_on"] == BAKED_RUN_ON_HALTS, line)
	TestFixtures.check(res, "ambient coach: baked town halts equal the hidden halts of the sweep",
		n["sim_hidden"] == BAKED_HIDDEN_HALTS and n["sim_hidden"] == n["town"] and n["hidden_off"] == 0,
		line + "; sim hidden %d, hidden flag off the run %d" % [n["sim_hidden"], n["hidden_off"]])
	TestFixtures.check(res, "baked night halts: %d band joins between zone runs of two owners on the coach paths"
		% BAKED_OWNER_SPLITS, n["splits"] == BAKED_OWNER_SPLITS, line + "; owner splits %d" % n["splits"])
	TestFixtures.check(res, "baked night halts: %d kept at the halt in a town run, %d jumps to a span start" % [
		BAKED_JUMPS_KEPT, BAKED_JUMPS_AT_SPAN], n["kept"] == BAKED_JUMPS_KEPT and n["pulled"] == BAKED_JUMPS_AT_SPAN, line)


#[approach spans, town zone runs] of a baked coach row, both as [from, to] km.
static func _row_spans(zone: MapTownZone, r: Dictionary) -> Array[PackedVector2Array]:
	var got: Array = BakeVehicleRoutes._town_spans(r.get("path", []), PackedFloat32Array(r.get("cum_km", []) as Array), zone)
	var flat: PackedFloat32Array = got[0]
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in range(0, flat.size() - 1, 2):
		out.append(Vector2(flat[k], flat[k + 1]))
	return [out, got[1] as PackedVector2Array]


#True when quad k of qs is a town exit jump: zero minutes from the km of a night halt ending at 06:00 that lies in a
#town run of runs ending short of target (the next dwell or the walk end), to that run's end, or to the start of the
#no-rest span of sp holding that end.
static func _edge_jump(qs: Array[Vector4], k: int, runs: PackedVector2Array, sp: PackedFloat32Array, target: float) -> bool:
	var q: Vector4 = qs[k]
	if k == 0 or q.x != q.y or q.w <= q.z:
		return false
	var h: Vector4 = qs[k - 1]
	if h.z != h.w or absf(h.z - q.z) > 1e-4 or absf(h.y - q.x) > 0.01 \
			or absf(_bake_clock(q.x) - MapVehicleConst.NIGHT_HALT_TO) > 0.01:
		return false
	var exit: float = INF
	for s: Vector2 in runs:
		if q.z >= s.x - SPAN_TOL_KM and q.z <= s.y + SPAN_TOL_KM:
			exit = s.y
			break
	if exit >= target - MapTownZone.EXIT_SNAP:
		return false
	for i: int in range(0, sp.size() - 1, 2):
		if exit >= sp[i] - SPAN_TOL_KM and exit < sp[i + 1] - SPAN_TOL_KM:
			exit = sp[i]
			break
	return exit > q.z + 1e-4 and absf(q.w - exit) <= SPAN_TOL_KM


#[from, to] km runs of a baked row path inside the town zone, read straight from the zone samples.
static func _zone_runs(zone: MapTownZone, r: Dictionary) -> PackedVector2Array:
	var path: Array = r.get("path", [])
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(0, path.size() - 1, 2):
		pts.append(MapSpace.map_to_img(Vector2(float(path[i]), float(path[i + 1]))))
	return zone.zone_spans(pts, PackedFloat32Array(r.get("cum_km", []) as Array))


#Km of the first dwell in tips past km, or total.
static func _next_dwell(tips: Array[Dictionary], km: float, total: float) -> float:
	var out: float = total
	for s: Dictionary in tips:
		var at: float = float(s["at_km"])
		if at > km + SPAN_TOL_KM and at < out:
			out = at
	return out


static func _bake_clock(t: float) -> float:
	return fposmod(t + float(VehicleTimetable.DEPART_CLOCK), 1440.0)


static func _bake_night(t: float) -> bool:
	var c: float = _bake_clock(t)
	var tol: float = MapVehicleConst.NIGHT_TOL_MIN
	return c >= MapVehicleConst.NIGHT_HALT_FROM - tol or c < MapVehicleConst.NIGHT_HALT_TO - tol


static func _bake_holds_night(t0: float, t1: float) -> bool:
	return _bake_night(t0) or t0 + fposmod(MapVehicleConst.NIGHT_HALT_FROM - _bake_clock(t0), 1440.0) < t1


static func _span_of(spans: PackedVector2Array, km: float) -> int:
	for k: int in spans.size():
		if km >= spans[k].x - SPAN_TOL_KM and km < spans[k].y - SPAN_TOL_KM:
			return k
	return -1


static func _span_end(spans: PackedVector2Array, km: float) -> bool:
	for s: Vector2 in spans:
		if absf(km - s.y) <= SPAN_TOL_KM:
			return true
	return false
