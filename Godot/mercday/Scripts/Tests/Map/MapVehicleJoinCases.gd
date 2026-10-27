class_name MapVehicleJoinCases extends RefCounted
#A wet coach settlement join takes the shortest dry block path; baked coach segments stay dry off the decks.
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
static func run_all(res: Dictionary, _host: Node) -> void:
	_synthetic_join(res)
	var rows: Array = MapTestFixtures.baked_rows(res, "vehicle_routes", "vehicles")
	var decks: Array = MapTestFixtures.baked_rows(res, "bridge_list", "bridges")
	var wet: PackedByteArray = _grid(res)
	TestFixtures.check(res, "block grid: merged levels and river_mask give one byte per block", wet.size() == RW * RH,
		"size %d" % wet.size())
	for id: String in ["Skolot join needs", "coach segment check needs"] if rows.is_empty() else []:
		TestFixtures.check(res, id + " baked coach rows", false, "no coach rows")
	if wet.size() != RW * RH or rows.is_empty():
		return
	_skolot_join(res, rows, wet)
	_junction_dry(res, rows, decks, wet)
static func _grid(res: Dictionary) -> PackedByteArray:
	var g: Array[Image] = []
	for k: String in ["block_level", "settle_level", "route_level", "river_mask"]:
		g.append(load(MapData.BAKED_DIR + k + ".res") as Image if MapTestFixtures.require_baked(res, k) else null)
	var lv: PackedByteArray = PackedByteArray() if g.has(null) else MapData.merge_levels(g[0].get_data(), g[1].get_data())
	return VehicleJoins.wet_grid(MapData.merge_levels(lv, g[2].get_data()), g[3]) if lv.size() > 0 else lv
static func _pts(row: Variant) -> PackedVector2Array:
	var p: Array = (row as Dictionary).get("path", []) if row is Dictionary and str(row.get("kind", "")) == "coach" else []
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in range(0, p.size() - 1, 2):
		out.append(Vector2(float(p[i]), float(p[i + 1])))
	return out
static func _join(wet: PackedByteArray, a: Vector2, q: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([a])
	VehicleJoins.join(RouteNetwork.new(), out, q, wet)
	return out
static func _synthetic_join(res: Dictionary) -> void:
	var wet: PackedByteArray = PackedByteArray()
	wet.resize(RW * RH)
	wet.fill(0)
	var a: Vector2 = Vector2(100, 100)
	var q: Vector2 = Vector2(140, 100)
	var dry: PackedVector2Array = _join(wet, a, q)
	for j: int in 36:
		wet[(294 + j % 12) * RW + 459 + floori(j / 12.0)] = 1
	var hop: PackedVector2Array = _join(wet, a, q)
	var ok: bool = hop.size() > 1
	for i: int in hop.size():
		ok = ok and not VehicleJoins._wet(wet, hop[i], hop[i + 1] if i + 1 < hop.size() else q)
	for j: int in 41 * 21:
		wet[(290 + floori(j / 41.0)) * RW + 440 + j % 41] = 0 if j == 420 or j == 440 else 1
	var box: PackedVector2Array = _join(wet, a, q)
	TestFixtures.check(res,
		"synthetic: a wet stripe across a 40 px join gets a dry detour; dry or all-wet box keeps the straight",
		dry == PackedVector2Array([a]) and ok and box == PackedVector2Array([a]), "dry %s stripe %s box %s" % [dry, hop, box])
static func _skolot_join(res: Dictionary, rows: Array, wet: PackedByteArray) -> void:
	var ends: PackedVector2Array = PackedVector2Array([Vector2(867, 185), Vector2(817, 123)])
	var hit: Array = [-1, 0, 0]
	for r: int in rows.size():
		var p: PackedVector2Array = _pts(rows[r])
		var ia: Array = []
		var ib: Array = []
		for i: int in p.size():
			if p[i].distance_to(ends[0]) <= 0.5:
				ia.append(i)
			if p[i].distance_to(ends[1]) <= 0.5:
				ib.append(i)
		for i: int in ia:
			for k: int in ib:
				hit = [r, mini(i, k), maxi(i, k)] if hit[0] < 0 or absi(k - i) < hit[2] - hit[1] else hit
	var p: PackedVector2Array = _pts(rows[hit[0]]) if hit[0] >= 0 else PackedVector2Array()
	var length: float = 0.0
	var dry: bool = hit[0] >= 0
	for i: int in range(hit[1], hit[2]):
		length += p[i].distance_to(p[i + 1])
		dry = dry and not VehicleJoins._wet(wet, p[i], p[i + 1])
	TestFixtures.check(res, "Skolot join (1667,685)-(1617,623): 3+ interior points, 80-90 px, every 1 px sample dry", dry
		and hit[2] - hit[1] >= 4 and length >= 80.0 and length <= 90.0, "row/i/k %s length %.2f dry %s" % [hit, length, dry])
static func _junction_dry(res: Dictionary, rows: Array, decks: Array, wet: PackedByteArray) -> void:
	var segs: int = 0
	var bad: int = 0
	var at: String = ""
	for r: int in rows.size():
		var p: PackedVector2Array = _pts(rows[r])
		for i: int in maxi(p.size() - 1, 0):
			if p[i].distance_to(p[i + 1]) <= RouteBuild.JUNCTION_PX:
				continue
			segs += 1
			for k: int in ceili(p[i].distance_to(p[i + 1])) + 1:
				var s: Vector2 = MapSpace.map_to_img(p[i].move_toward(p[i + 1], k))
				if wet[RouteBuild._j(s)] == 0 or not _off_deck(s, decks):
					continue
				at += "" if bad > 0 else " first row %d seg %d img %s" % [r, i, s]
				bad += 1
	TestFixtures.check(res, "coach segments over JUNCTION_PX: no 1 px sample over 6 px off a deck is wet",
		segs > 0 and bad == 0,
		"segments %d wet %d%s" % [segs, bad, at])
static func _off_deck(s: Vector2, decks: Array) -> bool:
	for d: Variant in decks:
		var a: Vector2 = Vector2(d["a"][0], d["a"][1])
		var b: Vector2 = Vector2(d["b"][0], d["b"][1])
		if s.distance_to(Geometry2D.get_closest_point_to_segment(s, a, b)) <= 6.0:
			return false
	return true
