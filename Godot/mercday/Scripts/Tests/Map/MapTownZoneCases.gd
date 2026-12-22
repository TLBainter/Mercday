class_name MapTownZoneCases extends RefCounted
#Town zone cases: synthetic block grids for the zone, band and span rules, then the baked map counts and build times.

const SIDE: int = 64
#Baked map counts: element blocks, fort ground element blocks, building or street blocks outside a city owner within
#BAND_PX of an element, and blocks whose centre lies in the zone and in the band.
const MAP_ELEMENTS: int = 122762
const MAP_FORT_GROUND: int = 805
const MAP_OWNER_COVERAGE: int = 391
const MAP_ZONE_BLOCKS: int = 282842
const MAP_BAND_BLOCKS: int = 21580
const ABSENT_BAKED: String = MapData.BAKED_DIR + "town_zone_absent.res"
const SCAN_DIRS: PackedStringArray = ["res://Scripts", "res://addons"]
const KINDS: Array[String] = ["capital", "city", "station", "temple", "landmark"]


static func run_all(res: Dictionary) -> void:
	_case_thresholds(res)
	_case_elements(res)
	_case_spans(res)
	_case_crossing(res)
	_case_gap(res)
	_case_gap_owner(res)
	_case_owner_at(res)
	_case_map(res)
	_case_no_caller(res)


#Owner bytes 1 to 5 are a capital, a city, a station, a temple and a landmark.
static func _table() -> PackedByteArray:
	var rows: Array = []
	for k: String in KINDS:
		rows.append({"kind": k})
	return MapTownZone.city_table(rows)


#cells: [x, y, occupancy, owner, fort] rows on a SIDE x SIDE block grid.
static func _grid(cells: Array) -> MapTownZone:
	var n: int = SIDE * SIDE
	var occ: PackedByteArray = PackedByteArray()
	var own: PackedByteArray = PackedByteArray()
	var fort: PackedByteArray = PackedByteArray()
	occ.resize(n)
	own.resize(n)
	fort.resize(n)
	for c: Array in cells:
		var j: int = int(c[1]) * SIDE + int(c[0])
		occ[j] = int(c[2])
		own[j] = int(c[3])
		fort[j] = int(c[4])
	return MapTownZone.build(occ, own, fort, SIDE, SIDE, _table())


static func _case_thresholds(res: Dictionary) -> void:
	var z: MapTownZone = _grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0]])
	var s: MapTownZone = _grid([[30, 30, WalkGround.OCC_STREET, 2, 0]])
	var corner: Vector2 = Vector2(62.0, 62.0)
	var diag11: Vector2 = corner + Vector2.ONE.normalized() * 11.0
	TestFixtures.check(res, "town zone: a building block and a street block are in the zone at 0 px",
		z.dist_px(Vector2(61.0, 61.0)) == 0.0 and s.zone(Vector2(61.0, 61.0)), str(z.dist_px(Vector2(61.0, 61.0))))
	TestFixtures.check(res, "town zone: 10 px off a block side is in the zone, 11 px is not",
		z.zone(Vector2(72.0, 61.0)) and not z.zone(Vector2(73.0, 61.0)) and is_equal_approx(z.dist_px(Vector2(73.0,
		61.0)), 11.0), "%.3f %.3f" % [z.dist_px(Vector2(72.0, 61.0)), z.dist_px(Vector2(73.0, 61.0))])
	TestFixtures.check(res, "town zone: 10 px off a block corner on the diagonal is in the zone, 11 px is not",
		z.zone(corner + Vector2(6.0, 8.0)) and not z.zone(diag11), "%.3f" % z.dist_px(diag11))
	var band_ok: bool = z.band(Vector2(73.0, 61.0)) and z.band(Vector2(74.0, 61.0)) and z.band(diag11)
	TestFixtures.check(res, "town zone: band holds 11 and 12 px, not 13 px, not the zone",
		band_ok and not z.band(Vector2(75.0, 61.0)) and not z.band(Vector2(72.0, 61.0)) and not z.band(Vector2(61.0,
		61.0)), str(band_ok))
	TestFixtures.check(res, "town zone: wide band holds 22 px, not 23 px",
		z.wide_band(Vector2(84.0, 61.0)) and not z.wide_band(Vector2(85.0, 61.0)), "%.3f" % z.dist_px(Vector2(85.0,
		61.0)))
	var cap: float = float(MapTownZone.CAP_BLOCKS * MapConst.BLOCK_PX)
	TestFixtures.check(res, "town zone: dist_px is exact 1 px inside the cap and INF 1 px past it and far off",
		is_equal_approx(z.dist_px(Vector2(61.0 + cap, 61.0)), cap - 1.0) and z.dist_px(Vector2(63.0 + cap, 61.0)) == INF
		and z.dist_px(Vector2(5.0, 5.0)) == INF, "%.3f" % z.dist_px(Vector2(61.0 + cap, 61.0)))
	TestFixtures.check(res, "town zone: dist_px reads the cap exactly at the cap off a block side",
		z.dist_px(Vector2(62.0 + cap, 61.0)) == cap, "%.3f" % z.dist_px(Vector2(62.0 + cap, 61.0)))


static func _case_elements(res: Dictionary) -> void:
	var t: PackedByteArray = _table()
	TestFixtures.check(res, "town zone: city_table marks capital and city owner bytes only",
		t[1] == 1 and t[2] == 1 and t[3] == 0 and t[4] == 0 and t[5] == 0 and t[0] == 0 and t[6] == 0,
		str(t.slice(0, 7)))
	var p: Vector2 = Vector2(61.0, 61.0)
	var bad: PackedStringArray = []
	var never: Array = [["reserved lot", WalkGround.OCC_RESERVED, 1, 0], ["station", WalkGround.OCC_BUILDING, 3, 0],
		["temple", WalkGround.OCC_BUILDING, 4, 0], ["landmark", WalkGround.OCC_STREET, 5, 0],
		["unowned building", WalkGround.OCC_BUILDING, 0, 0], ["fort ground with no owner", 0, 0, 1]]
	for row: Array in never:
		var z: MapTownZone = _grid([[30, 30, row[1], row[2], row[3]]])
		if z.dist_px(p) != INF or z.element_count != 0:
			bad.append(String(row[0]))
	TestFixtures.check(res, "town zone: reserved lots, stations, temples, landmarks, unowned buildings and unowned fort"
		+ " ground never count", bad.is_empty(), ", ".join(bad))
	var f: MapTownZone = _grid([[30, 30, 0, 1, 1]])
	TestFixtures.check(res, "town zone: fort ground with a city owner counts as fort ground",
		f.zone(p) and f.element_count == 1 and f.fort_count == 1, "%d %d" % [f.element_count, f.fort_count])


static func _case_spans(res: Dictionary) -> void:
	var z: MapTownZone = _grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0]])
	var road: PackedVector2Array = [Vector2(61.0, 101.0), Vector2(61.0, 20.0)]
	var w: PackedFloat32Array = [0.0, 81.0]
	var ap: PackedVector2Array = z.approach_spans(road, w)
	TestFixtures.check(res, "town zone: a straight road into a city gives one approach span ending at the first zone point",
		ap.size() == 1 and is_equal_approx(ap[0].x, 27.0) and is_equal_approx(ap[0].y, 29.0), str(ap))
	var skirt: PackedVector2Array = [Vector2(20.0, 90.0), Vector2(61.0, 73.0), Vector2(100.0, 90.0)]
	var sw: PackedFloat32Array = [0.0, 1.0, 2.0]
	TestFixtures.check(res, "town zone: a road that skirts the band and turns away gives no span",
		z.approach_spans(skirt, sw).is_empty() and z.zone_spans(skirt, sw).is_empty(), str(z.approach_spans(skirt, sw)))
	var zs: PackedVector2Array = z.zone_spans(road, w)
	TestFixtures.check(res, "town zone: zone_spans covers the zone run of the road",
		zs.size() == 1 and is_equal_approx(zs[0].x, 29.0) and is_equal_approx(zs[0].y, 51.0), str(zs))
	var scaled: PackedVector2Array = z.zone_spans(road, PackedFloat32Array([10.0, 172.0]))
	TestFixtures.check(res, "town zone: w interpolates exactly along a 2-point path",
		scaled.size() == 1 and scaled[0].is_equal_approx(Vector2(68.0, 112.0)), str(scaled))
	var runs: PackedVector2Array = [Vector2(10.0, 20.0), Vector2(30.0, 49.995)]
	var exits: PackedFloat32Array = [MapTownZone.zone_exit(runs, 10.0, 50.0), MapTownZone.zone_exit(runs, 15.0, 50.0),
		MapTownZone.zone_exit(runs, 20.0, 50.0), MapTownZone.zone_exit(runs, 25.0, 50.0),
		MapTownZone.zone_exit(runs, 35.0, 50.0), MapTownZone.zone_exit(runs, 35.0, 60.0),
		MapTownZone.zone_exit(PackedVector2Array(), 12.0, 50.0)]
	TestFixtures.check(res, "town zone: zone_exit is the end of the closed run holding w, the path end within the snap,"
		+ " and w outside every run", exits == PackedFloat32Array([20.0, 20.0, 20.0, 25.0, 50.0, 49.995, 12.0]), str(exits))


#BakeVehicleRoutes moves an approach span start back to the band edge it crosses, on a road into the town and on a
#road that leaves the zone past the band and turns back; _path_at reads the point at a path w.
static func _case_crossing(res: Dictionary) -> void:
	var z: MapTownZone = _grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0]])
	var got: String = ""
	var ok: bool = true
	var roads: Array = [PackedVector2Array([Vector2(61.0, 100.6), Vector2(61.0, 20.0)]),
		PackedVector2Array([Vector2(61.0, 61.0), Vector2(61.0, 80.6), Vector2(61.0, 61.0)])]
	for pts: PackedVector2Array in roads:
		var cum: PackedFloat32Array = _cum(pts)
		var ap: PackedVector2Array = z.approach_spans(pts, cum)
		if ap.size() != 1:
			ok = false
			got += " spans %s" % ap
			continue
		var from: float = BakeVehicleRoutes._crossing(pts, cum, z, ap[0].x, MapTownZone.BAND_PX)
		var at: Vector2 = BakeVehicleRoutes._path_at(pts, cum, from)
		ok = ok and from < ap[0].x and absf(z.dist_px(at) - MapTownZone.BAND_PX) <= 0.01 and absf(at.x - 61.0) <= 1e-4
		got += " span %s from %.4f at %s px %.4f" % [ap[0], from, at, z.dist_px(at)]
	TestFixtures.check(res, "town zone: an approach span start sits within 0.01 px of the band edge", ok, got)
	var back: PackedVector2Array = [Vector2(61.0, 61.0), Vector2(61.0, 72.6), Vector2(61.0, 61.0)]
	var bw: PackedFloat32Array = _cum(back)
	var zs: PackedVector2Array = z.zone_spans(back, bw)
	TestFixtures.check(res, "town zone: a road that leaves the zone into the band and turns back is one zone run with no "
		+ "approach span", z.approach_spans(back, bw).is_empty() and zs.size() == 1 and is_equal_approx(zs[0].x, 0.0)
		and is_equal_approx(zs[0].y, bw[bw.size() - 1]), str(zs))


#Cumulative px along pts.
static func _cum(pts: PackedVector2Array) -> PackedFloat32Array:
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	for j: int in range(1, pts.size()):
		cum.append(cum[j - 1] + pts[j - 1].distance_to(pts[j]))
	return cum


#Two element blocks 22 px apart (a gap of 11 px at most between their zone runs) and 26 px apart (13 px at most) on a
#road along y 61 sampled at whole px with w = x - 40: the first pair joins into one zone run with one approach span,
#the second stays two runs with an approach span into the second; HaltPlan.zone_runs agrees, zone_exit of a w in the
#gap is the joined run end, and a night halt in the gap hides.
static func _case_gap(res: Dictionary) -> void:
	var road: PackedVector2Array = PackedVector2Array()
	var w: PackedFloat32Array = PackedFloat32Array()
	for x: int in range(40, 111):
		road.append(Vector2(float(x), 61.0))
		w.append(float(x - 40))
	var near: MapTownZone = _grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0], [42, 30, WalkGround.OCC_BUILDING, 1, 0]])
	var far: MapTownZone = _grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0], [44, 30, WalkGround.OCC_BUILDING, 1, 0]])
	var nz: PackedVector2Array = near.zone_spans(road, w)
	var na: PackedVector2Array = near.approach_spans(road, w)
	var gap_px: float = near.dist_px(Vector2(73.0, 61.0))
	TestFixtures.check(res, "town zone: a gap of %.1f px between two zone runs joins them; one approach span" % gap_px,
		gap_px > MapTownZone.ZONE_PX and gap_px <= MapTownZone.BAND_PX and nz == PackedVector2Array([Vector2(10.0, 56.0)])
		and na == PackedVector2Array([Vector2(8.0, 10.0)]), "zone %s approach %s" % [nz, na])
	var fz: PackedVector2Array = far.zone_spans(road, w)
	var fa: PackedVector2Array = far.approach_spans(road, w)
	var peak: float = far.dist_px(Vector2(75.0, 61.0))
	TestFixtures.check(res, "town zone: a gap with one sample at %.1f px keeps two zone runs and an approach span into the"
		% peak + " second", peak > MapTownZone.BAND_PX and fz == PackedVector2Array([Vector2(10.0, 32.0), Vector2(38.0, 60.0)])
		and fa == PackedVector2Array([Vector2(8.0, 10.0), Vector2(36.0, 38.0)]), "zone %s approach %s" % [fz, fa])
	var runs_ok: bool = true
	for tz: MapTownZone in [near, far]:
		var runs: Array[PackedVector2Array] = HaltPlan.zone_runs(tz, road, w)
		runs_ok = runs_ok and runs[0] == tz.approach_spans(road, w) and runs[1] == tz.zone_spans(road, w)
	TestFixtures.check(res, "town zone: the merc path zone walk gives the same joined runs and approach spans", runs_ok,
		str(HaltPlan.zone_runs(near, road, w)))
	TestFixtures.check(res, "town zone: zone_exit of a w in a joined gap is the end of the joined run",
		is_equal_approx(MapTownZone.zone_exit(nz, 33.0, 70.0), 56.0) and is_equal_approx(MapTownZone.zone_exit(fz, 35.0,
		70.0), 35.0), "%.3f %.3f" % [MapTownZone.zone_exit(nz, 33.0, 70.0), MapTownZone.zone_exit(fz, 35.0, 70.0)])
	var day: float = 1440.0 * 3.0
	var halt: Vector4 = Vector4(day + 1320.0, day + 1440.0 + 360.0 - MapVehicleConst.DAWN_MOVE_MIN, 33.0, 33.0)
	var move: Vector4 = Vector4(halt.y, day + 1440.0 + 360.0, 33.0, 56.0)
	var q: PackedVector4Array = [Vector4(day + 1200.0, halt.x, 13.0, 33.0), halt, move]
	var hid: PackedVector2Array = MapMercVehicles._hide_spans(q, {"pts": road, "w": w, "zone": nz})
	var kept: PackedVector4Array = [q[0], Vector4(halt.x, move.y, 33.0, 33.0)]
	var shown: PackedVector2Array = MapMercVehicles._hide_spans(kept, {"pts": road, "w": w, "zone": fz})
	TestFixtures.check(res, "town zone: a night halt in a joined gap hides with its dawn move; with the gap open it shows",
		hid == PackedVector2Array([Vector2(halt.x, move.y)]) and shown.is_empty(), "%s %s" % [hid, shown])
	var nights: Array[Dictionary] = [{"night": int(halt.x), "town": "", "w": 33.0}]
	var open: PackedVector2Array = MapMercVehicles._hide_spans(q, {"pts": road, "w": w, "zone": nz}, nights)
	nights[0]["town"] = "listed"
	var listed: PackedVector2Array = MapMercVehicles._hide_spans(q, {"pts": road, "w": w, "zone": fz}, nights)
	var listed_kept: PackedVector2Array = MapMercVehicles._hide_spans(kept, {"pts": road, "w": w, "zone": fz}, nights)
	TestFixtures.check(res, "town zone: a stored halt list decides over the zone; an open night shows a halt in a joined gap,"
		+ " a town night hides a halt off the zone with its dawn move", open.is_empty()
		and listed == PackedVector2Array([Vector2(halt.x, move.y)]) and listed_kept == listed,
		"%s %s %s" % [open, listed, listed_kept])


static func _case_map(res: Dictionary) -> void:
	MapTownZone.reset()
	var t0: int = Time.get_ticks_msec()
	var z: MapTownZone = MapTownZone.load_default()
	var cold: int = Time.get_ticks_msec() - t0
	var fresh: MapTownZone = MapTownZone.build_from_map()
	if z.width == 0 or fresh.width == 0:
		TestFixtures.check(res, "town zone: the baked map loads and builds", false, "width %d built width %d elements %d %d"
			% [z.width, fresh.width, z.element_count, fresh.element_count])
		return
	TestFixtures.check(res, "town zone: from_map reads the baked gap grid when the file is present",
		z.baked and ResourceLoader.exists(MapTownZone.BAKED_PATH), "baked %s cold ms %d" % [z.baked, cold])
	var back: MapTownZone = MapTownZone.from_map(ABSENT_BAKED)
	TestFixtures.check(res, "town zone: from_map builds from the block grids when the baked file is absent",
		not back.baked and back.gap_grid() == fresh.gap_grid() and back.element_count == fresh.element_count,
		"baked %s elements %d %d" % [back.baked, back.element_count, fresh.element_count])
	var off_px: PackedStringArray = []
	var probe: RandomNumberGenerator = RandomNumberGenerator.new()
	probe.seed = 7
	for i: int in 2000:
		var q: Vector2 = Vector2(probe.randf() * float(z.width * MapConst.BLOCK_PX),
			probe.randf() * float(z.height * MapConst.BLOCK_PX))
		if fresh.gap_blocks(floori(q.x / MapConst.BLOCK_PX), floori(q.y / MapConst.BLOCK_PX)) == MapTownZone.FAR:
			q = _near_element(fresh, probe)
		var brute: float = _brute_dist(fresh, q)
		if not ((brute == INF and z.dist_px(q) == INF) or absf(z.dist_px(q) - brute) <= 1e-4):
			off_px.append("%s %.3f %.3f" % [q, z.dist_px(q), brute])
	TestFixtures.check(res, "town zone: the baked grid equals a fresh build: gap bytes and counts; dist_px samples equal a "
		+ "brute force scan of element blocks",
		z.gap_grid() == fresh.gap_grid() and z.element_count == fresh.element_count and z.fort_count == fresh.fort_count
		and off_px.is_empty(), "elements %d %d fort %d %d off %s" % [z.element_count, fresh.element_count, z.fort_count,
		fresh.fort_count, ", ".join(off_px.slice(0, 4))])
	_case_bad_baked(res, fresh)
	var parsed: Variant = MapData.read_json(MapData.BAKED_DIR + MapSettlements.JSON_FILE)
	if not (parsed is Dictionary):
		TestFixtures.check(res, "town zone: settlements.json reads as a dictionary", false, type_string(typeof(parsed)))
		return
	var occ: PackedByteArray = MapData.baked_image(MapTownZone.OCC_FILE).get_data()
	var own: PackedByteArray = MapData.baked_image(MapTownZone.OWNER_FILE).get_data()
	var rows: Array = (parsed as Dictionary).get("settlements", [])
	var city: PackedByteArray = MapTownZone.city_table(rows)
	var present: int = 0
	var off: PackedStringArray = []
	for b: int in range(1, 256):
		if own.find(b) < 0:
			continue
		present += 1
		var i: int = MapSettlements.index_from_pick(b)
		if i >= rows.size() or not (rows[i] is Dictionary) or int((rows[i] as Dictionary).get("owner", -1)) != b:
			off.append(str(b))
	TestFixtures.check(res, "town zone: every settle_owner byte b names settlements.json row b - 1 with owner b",
		off.is_empty(), "%d bytes; off %s" % [present, ",".join(off)])
	var counts: Vector3i = _near_counts(z, occ, own, city)
	var halts: PackedStringArray = []
	for h: Vector2 in MapCampCases.CAPITAL_EDGE_HALTS:
		halts.append("%.2f" % z.dist_px(h))
	var info: String = ("elements %d fort ground %d owner coverage %d zone blocks %d band blocks %d owner bytes %d"
		+ " baked cold ms %d (load %d) build ms %d (load %d pass %d) capital edge halts px %s") % [z.element_count,
		z.fort_count, counts.z, counts.x, counts.y, present, cold, z.load_ms, fresh.load_ms + fresh.pass_ms,
		fresh.load_ms, fresh.pass_ms, ", ".join(halts)]
	TestFixtures.check(res, "town zone: baked map element, fort ground, owner coverage, zone and band block counts",
		z.element_count == MAP_ELEMENTS and z.fort_count == MAP_FORT_GROUND and counts.z == MAP_OWNER_COVERAGE
		and counts.x == MAP_ZONE_BLOCKS and counts.y == MAP_BAND_BLOCKS, info)
	MapTownZone.reset()


#A random point within a block of an element block of z.
static func _near_element(z: MapTownZone, probe: RandomNumberGenerator) -> Vector2:
	var gap: PackedByteArray = z.gap_grid()
	var j: int = gap.find(0, probe.randi_range(0, gap.size() - 1))
	if j < 0:
		j = gap.find(0)
	var s: float = float(MapConst.BLOCK_PX)
	return Vector2((float(j % z.width) + probe.randf_range(-1.0, 2.0)) * s,
		(float(floori(float(j) / float(z.width))) + probe.randf_range(-1.0, 2.0)) * s)


#Image px from q to the nearest element block of z (a block whose gap byte is 0) by a scan of every block within the
#cap plus one block; INF past the cap.
static func _brute_dist(z: MapTownZone, q: Vector2) -> float:
	var s: float = float(MapConst.BLOCK_PX)
	var cap: float = float(MapTownZone.CAP_BLOCKS) * s
	var r: int = MapTownZone.CAP_BLOCKS + 2
	var bx: int = floori(q.x / s)
	var by: int = floori(q.y / s)
	var gap: PackedByteArray = z.gap_grid()
	var best: float = INF
	for y: int in range(maxi(by - r, 0), mini(by + r + 1, z.height)):
		for x: int in range(maxi(bx - r, 0), mini(bx + r + 1, z.width)):
			if gap[y * z.width + x] != 0:
				continue
			var rect: Rect2 = Rect2(float(x) * s, float(y) * s, s, s)
			var near: Vector2 = q.clamp(rect.position, rect.end)
			best = minf(best, q.distance_to(near))
	return best if best <= cap else INF


#A copy of the baked gap image with the wrong cap, the wrong format or the wrong size reads as no baked grid: from_baked
#is null and from_map builds from the block grids.
static func _case_bad_baked(res: Dictionary, z: MapTownZone) -> void:
	var path: String = "user://town_zone_bad.res"
	var bad: PackedStringArray = []
	if ResourceSaver.save(z.to_image(), path) != OK:
		bad.append("control not saved")
	else:
		var good: MapTownZone = MapTownZone.from_baked(path)
		var loaded: MapTownZone = MapTownZone.from_map(path)
		if good == null or not loaded.baked:
			bad.append("control from_baked %s from_map baked %s" % [good != null, loaded.baked])
	for kind: String in ["cap", "format", "size"]:
		var img: Image = z.to_image()
		if kind == "cap":
			img.set_meta(MapTownZone.META_CAP, MapTownZone.CAP_BLOCKS - 1)
		elif kind == "format":
			img.convert(Image.FORMAT_LA8)
		else:
			img.crop(img.get_width() - 1, img.get_height())
		if ResourceSaver.save(img, path) != OK:
			bad.append(kind + " not saved")
			continue
		var read: MapTownZone = MapTownZone.from_baked(path)
		var built: MapTownZone = MapTownZone.from_map(path)
		if read != null or built.baked:
			bad.append("%s from_baked %s from_map baked %s" % [kind, read != null, built.baked])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	TestFixtures.check(res, "town zone: an unmodified baked gap image loads, one with the wrong cap, format or size "
		+ "is refused and rebuilt",
		bad.is_empty() and not FileAccess.file_exists(path), ", ".join(bad))


#(zone blocks, band blocks, building or street blocks outside a city owner within BAND_PX of an element) over the
#block centres; only tile runs whose gap bytes hold a value within reach of the band are walked.
static func _near_counts(z: MapTownZone, occ: PackedByteArray, own: PackedByteArray, city: PackedByteArray) -> Vector3i:
	var out: Vector3i = Vector3i.ZERO
	var s: float = float(MapConst.BLOCK_PX)
	var near: int = ceili(MapTownZone.BAND_PX / s) + 1
	var gap: PackedByteArray = z.gap_grid()
	var tile: int = MapTownZone.TILE
	for y: int in z.height:
		var a: int = y * z.width
		var line: PackedByteArray = gap.slice(a, a + z.width)
		if line.count(MapTownZone.FAR) == z.width:
			continue
		for x0: int in range(0, z.width, tile):
			var x1: int = mini(x0 + tile, z.width)
			var cell: PackedByteArray = line.slice(x0, x1)
			var hit: bool = false
			for g: int in near + 1:
				if cell.has(g):
					hit = true
					break
			if not hit:
				continue
			for x: int in range(x0, x1):
				if line[x] > near:
					continue
				var d: float = z.dist_px(Vector2((float(x) + 0.5) * s, (float(y) + 0.5) * s))
				if d <= MapTownZone.ZONE_PX:
					out.x += 1
				elif d <= MapTownZone.BAND_PX:
					out.y += 1
				var o: int = occ[a + x]
				if (o == WalkGround.OCC_BUILDING or o == WalkGround.OCC_STREET) and city[own[a + x]] == 0 \
						and d <= MapTownZone.BAND_PX:
					out.z += 1
	return out


#The near pair of _case_gap with element blocks of one owner (the city row) and of two owners (the capital row, then the
#city row): one owner joins the band stretch into one zone run; two owners keep two runs, and the band stretch before
#the second run is an approach span into it. HaltPlan.zone_runs gives the same runs in both cases.
static func _case_gap_owner(res: Dictionary) -> void:
	var road: PackedVector2Array = PackedVector2Array()
	var w: PackedFloat32Array = PackedFloat32Array()
	for x: int in range(40, 111):
		road.append(Vector2(float(x), 61.0))
		w.append(float(x - 40))
	var one: MapTownZone = _grid([[30, 30, WalkGround.OCC_BUILDING, 2, 0], [42, 30, WalkGround.OCC_BUILDING, 2, 0]])
	var two: MapTownZone = _grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0], [42, 30, WalkGround.OCC_BUILDING, 2, 0]])
	var oz: PackedVector2Array = one.zone_spans(road, w)
	var tz: PackedVector2Array = two.zone_spans(road, w)
	var owners: PackedInt32Array = [two.owner_at(Vector2(72.0, 61.0)), two.owner_at(Vector2(74.0, 61.0)),
		one.owner_at(Vector2(72.0, 61.0)), one.owner_at(Vector2(74.0, 61.0))]
	TestFixtures.check(res, "town zone: a band stretch between runs of two owners keeps two zone runs",
		owners == PackedInt32Array([0, 1, 1, 1]) and tz == PackedVector2Array([Vector2(10.0, 32.0), Vector2(34.0, 56.0)]),
		"zone %s owners %s" % [tz, owners])
	TestFixtures.check(res, "town zone: a band stretch between runs of one owner joins them",
		oz == PackedVector2Array([Vector2(10.0, 56.0)]) and one.approach_spans(road, w) == PackedVector2Array([Vector2(8.0,
		10.0)]), "zone %s approach %s" % [oz, one.approach_spans(road, w)])
	var ta: PackedVector2Array = two.approach_spans(road, w)
	TestFixtures.check(res, "town zone: approach spans of the two-owner case enter each run",
		ta == PackedVector2Array([Vector2(8.0, 10.0), Vector2(33.0, 34.0)]), "approach %s" % ta)
	var hp_two: Array[PackedVector2Array] = HaltPlan.zone_runs(two, road, w)
	var hp_one: Array[PackedVector2Array] = HaltPlan.zone_runs(one, road, w)
	TestFixtures.check(res, "town zone: the merc path zone walk keeps the owner rule of the one-owner and two-owner cases",
		hp_two[0] == ta and hp_two[1] == tz and hp_one[0] == one.approach_spans(road, w) and hp_one[1] == oz,
		"two %s one %s" % [hp_two, hp_one])


#A capital block at (30, 30), a city street block at (40, 30) and a station block at (50, 50).
static func _case_owner_at(res: Dictionary) -> void:
	var z: MapTownZone = _grid([[30, 30, WalkGround.OCC_BUILDING, 1, 0], [40, 30, WalkGround.OCC_STREET, 2, 0],
		[50, 50, WalkGround.OCC_BUILDING, 3, 0]])
	var got: PackedInt32Array = [z.owner_at(Vector2(61.0, 61.0)), z.owner_at(Vector2(66.0, 61.0)),
		z.owner_at(Vector2(81.0, 61.0)), z.owner_at(Vector2(76.0, 61.0)), z.owner_at(Vector2(101.0, 101.0)),
		z.owner_at(Vector2(73.0, 50.0))]
	TestFixtures.check(res, "town zone: owner_at names the row of the nearest element block, -1 on a station block and "
		+ "outside the zone", got == PackedInt32Array([0, 0, 1, 1, -1, -1]), str(got))
	TestFixtures.check(res, "town zone: owner_at of a zone with no grids is -1", MapTownZone.new().owner_at(Vector2.ONE) == -1)


#MapTownZone appears in its own file, this file, its bake step, the vehicle sim, the vehicle route bake and timetable,
#the merc vehicles, the halt plan and its case file, the location point and its case file, their camp and vehicle case
#files and the one registration line of the vehicle suite only.
static func _case_no_caller(res: Dictionary) -> void:
	var hits: PackedStringArray = []
	var own: PackedStringArray = ["MapTownZone.gd", "MapTownZoneCases.gd", "BakeTownZone.gd", "MapVehicleSim.gd",
		"BakeVehicleRoutes.gd", "VehicleTimetable.gd", "MapMercVehicles.gd", "MapCampCases.gd", "MapVehicleCases.gd",
		"HaltPlan.gd", "HaltPlanCases.gd", "LocationPoint.gd", "LocationPointCases.gd"]
	for dir: String in SCAN_DIRS:
		for path: String in _gd_files(dir):
			if own.has(path.get_file()):
				continue
			var text: String = FileAccess.get_file_as_string(path)
			if not text.contains("MapTownZone"):
				continue
			for line: String in text.split("\n"):
				if line.contains("MapTownZone") and line.strip_edges() != "MapTownZoneCases.run_all(res)":
					hits.append(path)
	TestFixtures.check(res, "town zone: no caller outside its own file, its case file, its bake step, the vehicle sim, "
		+ "the vehicle route bake and timetable, the merc vehicles, the location point, their case files and the suite "
		+ "registration",
		hits.is_empty(),
		", ".join(hits))


static func _gd_files(dir: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var d: DirAccess = DirAccess.open(dir)
	if d == null:
		return out
	for sub: String in d.get_directories():
		out.append_array(_gd_files(dir.path_join(sub)))
	for f: String in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	return out
