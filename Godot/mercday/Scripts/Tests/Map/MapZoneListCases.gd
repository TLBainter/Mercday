class_name MapZoneListCases extends RefCounted
#Cases for the baked crossing points and bridge spans: lone kinds, no overlap, match with vehicle_zones, freshness
#against the baker and train passes over the points; never writes Baked/.

const B: String = MapData.BAKED_DIR


static func run_all(res: Dictionary) -> void:
	var ok: bool = MapTestFixtures.require_baked(res, "crossing_points")
	ok = MapTestFixtures.require_baked(res, "bridge_spans") and ok
	ok = MapTestFixtures.require_baked(res, "vehicle_zones") and ok
	var points: MapVehicleZones = MapVehicleZones.load_points() if ok else null
	var spans: MapVehicleZones = MapVehicleZones.load_spans() if ok else null
	TestFixtures.check(res, "load_points and load_spans return rows", points != null and points.count() > 0
		and spans != null and spans.count() > 0, "")
	if points == null or spans == null or points.count() == 0 or spans.count() == 0:
		return
	var zones: MapVehicleZones = MapVehicleZones.load_default()
	_lone_kind(res, points, MapVehicleZones.Kind.CROSSING, "points")
	_lone_kind(res, spans, MapVehicleZones.Kind.BRIDGE, "spans")
	_no_overlap(res, points, "points")
	_no_overlap(res, spans, "spans")
	_match_zones(res, points, zones, MapVehicleZones.Kind.CROSSING, "points")
	_match_zones(res, spans, zones, MapVehicleZones.Kind.BRIDGE, "spans")
	_fresh(res, points, spans)
	_train_passes(res, points)


static func _lone_kind(res: Dictionary, list: MapVehicleZones, kind: int, label: String) -> void:
	var bad: int = 0
	for i: int in list.count():
		bad += 0 if list.kind_of(i) == kind and list.mask_of(i) == 1 << kind else 1
	TestFixtures.check(res, "every row of the %s list is a lone kind %d" % [label, kind], bad == 0,
		"%d of %d rows off" % [bad, list.count()])


static func _no_overlap(res: Dictionary, list: MapVehicleZones, label: String) -> void:
	var worst: float = INF
	for i: int in list.count():
		for j: int in range(i + 1, list.count()):
			var gap: float = list.center(i).distance_to(list.center(j)) - list.radius_of(i) - list.radius_of(j)
			worst = minf(worst, gap)
	TestFixtures.check(res, "no two discs of the %s list overlap" % label, worst >= -0.01, "smallest gap %.3f" % worst)


#Every list centre lies in a zone with the kind bit and every zone with the bit holds a list centre.
static func _match_zones(res: Dictionary, list: MapVehicleZones, zones: MapVehicleZones, kind: int,
		label: String) -> void:
	if zones == null:
		TestFixtures.check(res, "vehicle zones load for the %s match" % label, false, "")
		return
	var outside: int = 0
	var held: Dictionary = {}
	for i: int in list.count():
		var found: bool = false
		for z: int in zones.count():
			if zones.has_kind(z, kind) and list.center(i).distance_to(zones.center(z)) <= zones.radius_of(z) + 0.001:
				found = true
				held[z] = true
		outside += 0 if found else 1
	var empty: int = 0
	for z: int in zones.count():
		empty += 1 if zones.has_kind(z, kind) and not held.has(z) else 0
	TestFixtures.check(res, "every %s centre lies in a vehicle zone of its kind" % label, outside == 0,
		"%d of %d outside" % [outside, list.count()])
	TestFixtures.check(res, "every vehicle zone of kind %d holds a %s centre" % [kind, label], empty == 0,
		"%d zones empty" % empty)


static func _fresh(res: Dictionary, points: MapVehicleZones, spans: MapVehicleZones) -> void:
	var net: RouteNetwork = null
	if MapTestFixtures.require_baked(res, "route_network"):
		net = ResourceLoader.load(B + "route_network.res", "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as RouteNetwork
	var d: Variant = MapTestFixtures.json(B + "bridge_list.json") if MapTestFixtures.require_baked(res, "bridge_list") else null
	TestFixtures.check(res, "raw route_network and bridge_list load", net != null and d is Dictionary, "")
	if net == null or not (d is Dictionary):
		return
	_same_list(res, BakeVehicleZones.crossing_points(net), points, "crossing_points")
	_same_list(res, BakeVehicleZones.bridge_spans(d as Dictionary), spans, "bridge_spans")


static func _same_list(res: Dictionary, got: MapVehicleZones, baked: MapVehicleZones, label: String) -> void:
	var off: int = 0
	if got.count() == baked.count():
		for i: int in got.count():
			var far: bool = got.center(i).distance_to(baked.center(i)) > 0.001
			off += 1 if far or absf(got.radius_of(i) - baked.radius_of(i)) > 0.001 else 0
	TestFixtures.check(res, "baker reproduces baked %s" % label, got.count() == baked.count() and off == 0,
		"count %d baked %d, %d rows off" % [got.count(), baked.count(), off])


static func _train_passes(res: Dictionary, points: MapVehicleZones) -> void:
	var table: MapVehicleTimetable = MapVehicleTimetable.load_default()
	TestFixtures.check(res, "timetable loads for the point passes", table != null, "")
	if table == null:
		return
	var tc: MapTrainCrossings = MapTrainCrossings.new(table, points)
	var off: int = 0
	var kms: Array[PackedFloat32Array] = tc.km_lists()
	var ids: Array[PackedInt32Array] = tc.zone_lists()
	for k: int in tc.row_count():
		var r: Dictionary = table.row(tc.row_of(k))
		var pts: PackedVector2Array = MapSpace.pairs(PackedFloat32Array(r.get("path", []) as Array))
		var cum: PackedFloat32Array = PackedFloat32Array(r.get("cum_km", []) as Array)
		for p: int in ids[k].size():
			var z: int = ids[k][p]
			off += 0 if _at_km(pts, cum, kms[k][p]).distance_to(points.center(z)) <= points.radius_of(z) + 0.05 else 1
	TestFixtures.check(res, "point passes exist and each lies on its row path", tc.pass_count() > 0 and off == 0,
		"%d passes, %d off" % [tc.pass_count(), off])


#Position on pts at km by cum (cum[j] the km at pts[j]).
static func _at_km(pts: PackedVector2Array, cum: PackedFloat32Array, km: float) -> Vector2:
	var n: int = mini(pts.size(), cum.size())
	for j: int in range(1, n):
		if km <= cum[j] or j == n - 1:
			var span: float = cum[j] - cum[j - 1]
			var t: float = clampf((km - cum[j - 1]) / span, 0.0, 1.0) if span > 0.0 else 0.0
			return pts[j - 1].lerp(pts[j], t)
	return pts[0] if n > 0 else Vector2.INF
