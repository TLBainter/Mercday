class_name MapRouteUnitCases extends RefCounted

const HASH_FIXTURE: String = "res://Scripts/Tests/Map/Fixtures/route_hash.json"
const TRAIL_KITS: String = "p_trpeb p_trstone p_trtuft p_trtuftd p_trwheel p_trsack p_trplank p_cart p_milestone"
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y


static func run(res: Dictionary) -> void:
	_search_cases(res)
	_graph_cases(res)
	_fit_case(res)
	_name_cases(res)
	_land_cases(res)
	_grid_cases(res)
	_misc_cases(res)


static func _fill(w: int, h: int, v: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(w * h)
	out.fill(v)
	return out


static func _bytes(n: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(n)
	return out


static func _img(w: int, data: Array) -> Image:
	return Image.create_from_data(w, 1, false, Image.FORMAT_R8, PackedByteArray(data))


static func _near(a: Vector3, b: Vector3) -> bool:
	return (a - b).length() < 0.05


#pts are node positions; specs are [a, b, mode_mask, length_km] and each edge gets a straight two point curve.
static func _net(pts: Array, specs: Array) -> RouteNetwork:
	var net: RouteNetwork = RouteNetwork.new()
	for i: int in pts.size():
		var n: RouteNode = RouteNode.new()
		n.id = i
		n.pos = pts[i]
		net.nodes.append(n)
	for i: int in specs.size():
		var s: Array = specs[i]
		var e: RouteEdge = RouteEdge.new()
		e.id = i
		e.a = int(s[0])
		e.b = int(s[1])
		e.mode_mask = int(s[2])
		e.length_km = float(s[3])
		e.curve = Curve3D.new()
		e.curve.add_point(pts[e.a])
		e.curve.add_point(pts[e.b])
		net.edges.append(e)
		net.nodes[e.a].edge_ids.append(i)
		net.nodes[e.b].edge_ids.append(i)
	return net


static func _search_cases(res: Dictionary) -> void:
	var w: int = 40
	var h: int = 30
	var cost: PackedFloat32Array = _fill(w, h, 1.0)
	for z: int in h:
		if z != 15:
			cost[z * w + 20] = INF
	var src: int = 5 * w + 2
	var goal: int = 25 * w + 37
	var none: PackedByteArray = PackedByteArray()
	var path: PackedInt32Array = RouteSearch.new(cost, _bytes(w * h), w, h).find(PackedInt32Array([src]), goal, none, none)
	var walled: bool = false
	for j: int in path:
		walled = walled or cost[j] >= 1.0e30
	TestFixtures.check(res, "ends match", path.size() > 1 and path[0] == src and path[path.size() - 1] == goal,
		str(path.size()))
	TestFixtures.check(res, "no INF cell and the path crosses the gap", not walled and path.has(15 * w + 20), str(walled))
	var sw: int = 21
	var sh: int = 9
	var terr: PackedByteArray = _bytes(sw * sh)
	for z: int in sh:
		for x: int in sw:
			var t: int = 3 if x >= 10 else 0
			if z >= 4 and x >= 7 and x <= 10:
				t = x - 7
			terr[z * sw + x] = t
	var goal_mask: PackedByteArray = _bytes(sw * sh)
	goal_mask[20] = 1
	path = RouteSearch.new(_fill(sw, sh, 1.0), terr, sw, sh).find(PackedInt32Array([0]), -1, goal_mask, none)
	var jump: bool = false
	var low: bool = false
	for i: int in path.size():
		low = low or path[i] >= 4 * sw
		jump = jump or (i > 0 and absi(terr[path[i]] - terr[path[i - 1]]) >= 2)
	TestFixtures.check(res, "dl 2+ step avoided when a 1-level detour exists", path.size() > 1 and low and not jump,
		str(path.size()))
	var lw: int = 11
	var lc: PackedFloat32Array = _fill(lw, 5, INF)
	for x: int in lw:
		lc[x] = 0.9
		lc[4 * lw + x] = 1.0
	for z: int in range(1, 4):
		lc[z * lw] = 1.0
		lc[z * lw + 10] = 1.0
	var lmask: PackedByteArray = _bytes(lw * 5)
	lmask[2 * lw + 10] = 1
	var used: PackedByteArray = _bytes(lw * 5)
	for x: int in range(1, 10):
		used[4 * lw + x] = 1
	var plain: PackedInt32Array = RouteSearch.new(lc, _bytes(lw * 5), lw, 5).find(PackedInt32Array([2 * lw]), -1, lmask, none)
	var reuse: PackedInt32Array = RouteSearch.new(lc, _bytes(lw * 5), lw, 5).find(PackedInt32Array([2 * lw]), -1, lmask, used)
	TestFixtures.check(res, "used mask lowers a reused path cost",
		plain.has(5) and reuse.has(4 * lw + 5) and not reuse.has(5),
		"%d vs %d cells" % [plain.size(), reuse.size()])
	var ec: PackedFloat32Array = _fill(20, 20, 1.0)
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx != 0 or dz != 0:
				ec[(15 + dz) * 20 + 15 + dx] = INF
	var closed: PackedInt32Array = RouteSearch.new(ec, _bytes(400), 20, 20).find(PackedInt32Array([42]), 315, none, none)
	TestFixtures.check(res, "enclosed goal returns empty", closed.is_empty(), str(closed.size()))
	var capped: RouteSearch = RouteSearch.new(_fill(w, h, 1.0), _bytes(w * h), w, h)
	capped.max_expansions = 10
	var cut: PackedInt32Array = capped.find(PackedInt32Array([0]), 29 * w + 39, none, none)
	TestFixtures.check(res, "max_expansions 10 returns empty", cut.is_empty() and capped.expansions == 11,
		str(capped.expansions))


static func _graph_cases(res: Dictionary) -> void:
	var pts: Array = [Vector3(0, 0, 0), Vector3(6, 0, 0), Vector3(12, 0, 0), Vector3(18, 0, 0), Vector3(0, 0, 50)]
	var net: RouteNetwork = _net(pts, [[0, 1, 3, 7], [1, 2, 3, 7], [0, 2, 4, 12], [2, 3, 3, 6]])
	var any: RoutePath = net.route(0, 3, 0)
	var foot: RoutePath = net.route(0, 3, RouteEdge.MODE_FOOT)
	TestFixtures.check(res, "shortest by length_km",
		any.edge_ids == PackedInt32Array([2, 3]) and is_equal_approx(any.length_km, 18.0),
		str(any.edge_ids))
	TestFixtures.check(res, "mode filter drops the TRAIN-only edge", foot.edge_ids == PackedInt32Array([0, 1, 3])
		and is_equal_approx(foot.length_km, 20.0), str(foot.edge_ids))
	TestFixtures.check(res, "unreachable and unknown nodes give an empty path", net.route(0, 4, 0).is_empty()
		and net.route(0, 99, 0).is_empty() and net.route(2, 2, 0).node_ids.size() == 1, "")
	var one: RouteNetwork = _net([Vector3(0, 0, 0), Vector3(10, 0, 0)], [[0, 1, 3, 10]])
	var e: RouteEdge = one.edges[0]
	TestFixtures.check(res, "RouteEdge.other", e.other(0) == 1 and e.other(1) == 0 and e.other(5) == -1, "")
	TestFixtures.check(res, "RouteEdge.allows", e.allows(0) and e.allows(1) and e.allows(2) and not e.allows(4), "")
	TestFixtures.check(res, "RouteEdge.point_at ends",
		_near(e.point_at(0.0, 0), Vector3.ZERO) and _near(e.point_at(10.0, 0), Vector3(10, 0, 0))
		and _near(e.point_at(0.0, 1), Vector3(10, 0, 0)) and _near(e.point_at(99.0, 0), Vector3(10, 0, 0)), "")
	TestFixtures.check(res, "RouteEdge.mode_of table", RouteEdge.mode_of("foot") == 1 and RouteEdge.mode_of("caravan") == 2
		and RouteEdge.mode_of("horse") == 2 and RouteEdge.mode_of("train") == 4 and RouteEdge.mode_of("teleport") == 0
		and RouteEdge.mode_of("") == 0, "")
	var two: RouteNetwork = _net([Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(10, 0, 10)], [[0, 1, 3, 10], [2, 1, 3, 10]])
	var path: RoutePath = two.route(0, 2, 0)
	TestFixtures.check(res, "two edge path with a reversed edge", path.edge_ids == PackedInt32Array([0, 1])
		and is_equal_approx(path.length_km, 20.0), str(path.edge_ids))
	TestFixtures.check(res, "position_at inside each edge", _near(path.position_at(5.0), Vector3(5, 0, 0))
		and _near(path.position_at(14.0), Vector3(10, 0, 4)), str(path.position_at(14.0)))
	TestFixtures.check(res, "position_at clamps at both ends", _near(path.position_at(100.0), Vector3(10, 0, 10))
		and _near(path.position_at(-3.0), Vector3.ZERO), str(path.position_at(100.0)))
	var rng: MapRng = MapRng.mulberry32(MapRng.hstr("route_heap_cases"))
	var order: Array[int] = []
	for i: int in 100:
		order.append(i)
	for i: int in range(99, 0, -1):
		var k: int = mini(i, int(rng.next() * float(i + 1)))
		var keep: int = order[i]
		order[i] = order[k]
		order[k] = keep
	var heap: RouteHeap = RouteHeap.new()
	for v: int in order:
		heap.push(float(v), v)
	var sorted: bool = not heap.is_empty() and is_zero_approx(heap.keys[0])
	for want: int in 100:
		sorted = sorted and heap.pop() == want
	TestFixtures.check(res, "100 shuffled keys pop ascending",
		sorted and heap.is_empty() and (order[0] != 0 or order[99] != 99), "")


static func _fit_case(res: Dictionary) -> void:
	var lvl: PackedByteArray = _bytes(RW * RH)
	lvl.fill(5)
	for cz: int in RH:
		for cx: int in range(1000, 1005):
			lvl[cz * RW + cx] = MapConst.LEVEL_WATER
	var b: Dictionary = {"id": "u8", "a": [1990.0, 600.0], "b": [2020.0, 600.0]}
	var rec: Dictionary = BridgeFit.fit(b, lvl, PackedFloat32Array())
	TestFixtures.check(res, "fit finds the synthetic river with walk_level 5",
		not rec.is_empty() and int(rec["walk_level"]) == 5,
		str(rec.get("walk_level", "none")))
	if rec.is_empty():
		return
	var ax: float = float((rec["a"] as Array)[0])
	var bx: float = float((rec["b"] as Array)[0])
	TestFixtures.check(res, "deck spans the 10 px wet band", ax < 1999.5 and bx > 2009.5 and float(rec["len"]) < 40.0,
		"%s %s" % [ax, bx])
	var lit: int = BridgeFit.torches(rec)
	rec["no_fire"] = true
	TestFixtures.check(res, "torches are even and 0 when no_fire", lit > 0 and lit % 2 == 0 and BridgeFit.torches(rec) == 0,
		str(lit))


static func _name_cases(res: Dictionary) -> void:
	TestFixtures.check(res, "parse_at good", RouteNodes.parse_at("@12,34") == Vector2i(12, 34), "")
	var bad: bool = true
	for s: String in ["", "12,34", "@12", "@a,b", "@-1,5", "@1,2,3"]:
		bad = bad and RouteNodes.parse_at(s) == Vector2i(-1, -1)
	TestFixtures.check(res, "parse_at bad input is (-1, -1)", bad, "")
	var rows: Dictionary = RouteNodes.row_index([
		{"name": "Alpha", "index": 3, "id": "set_late", "kind": "city", "owner": 4, "x": 1, "z": 2},
		{"name": "Alpha", "index": 1, "id": "set_alpha", "kind": "capital", "owner": 5, "x": 10, "z": 20, "label_x": 11,
			"label_z": 21}])
	var labels: Dictionary = {"Alpha": {"key": "lab_alpha", "x": 7, "z": 8}, "Spring": {"key": "lab_spring", "x": 70, "z": 80}}
	var lit: Dictionary = RouteNodes.resolve("@12,34", rows, labels)
	var row: Dictionary = RouteNodes.resolve("Alpha", rows, labels)
	var lab: Dictionary = RouteNodes.resolve("Spring", rows, labels)
	TestFixtures.check(res, "resolve: @ literal first",
		lit.get("kind") == "point" and lit.get("x") == 12 and lit.get("z") == 34, str(lit))
	TestFixtures.check(res, "resolve: lowest index row beats a label",
		row.get("key") == "set_alpha" and row.get("kind") == "town"
		and row.get("x") == 11 and row.get("owner") == 5, str(row))
	TestFixtures.check(res, "resolve: label text last, unknown empty",
		lab.get("key") == "lab_spring" and lab.get("kind") == "poi"
		and RouteNodes.resolve("Nowhere", rows, labels).is_empty(), str(lab))
	var fx: Variant = JSON.parse_string(FileAccess.get_file_as_string(HASH_FIXTURE))
	var worst: float = 0.0 if fx is Dictionary else 1.0
	if fx is Dictionary:
		for r: Variant in (fx as Dictionary).get("hh", []):
			worst = maxf(worst, absf(MapRng.hh(int(r[0]), int(r[1])) - float(r[2])))
		for r: Variant in (fx as Dictionary).get("vq", []):
			worst = maxf(worst, absf(RouteHash.vq(float(r[0]), float(r[1])) - float(r[2])))
	TestFixtures.check(res, "RouteHash matches the pins within 1e-9", fx is Dictionary and worst <= 1.0e-9, str(worst))


static func _land_cases(res: Dictionary) -> void:
	var names: PackedStringArray = PackedStringArray(["Grass", "Dark rock", "Snow", "Sand dunes", "Mud flats", "Lava field",
		"Wheat dry", ""])
	var land: PackedByteArray = PackedByteArray()
	for cls: int in 9:
		land.append(cls * 4 + 1)
	land.append(255)
	var g: PackedByteArray = RouteLand.groups(land, names)
	TestFixtures.check(res, "groups fold Dark rock into 3",
		g[1] == 3 and g[0] == 0 and g[2] == 4 and g[3] == 2 and g[4] == 5
		and g[5] == 6 and g[6] == 1, str(g))
	TestFixtures.check(res, "groups: empty name, unknown class and 255 stay 255",
		g[7] == 255 and g[8] == 255 and g[9] == 255, str(g))
	var ctx: MapTestFixtures.MemoryCtx = MapTestFixtures.MemoryCtx.new()
	ctx.put_image("block_level", _img(4, [5, 5, 5, 5]), false)
	ctx.put_image("settle_level", _img(4, [0, 8, 9, 0]), false)
	ctx.put_image("route_level", _img(4, [0, 0, 10, 0]), false)
	TestFixtures.check(res, "levels merge settle then route", RouteLand.levels(ctx, true) == PackedByteArray([5, 7, 9, 5])
		and RouteLand.levels(ctx, false) == PackedByteArray([5, 7, 8, 5]), str(RouteLand.levels(ctx, true)))
	var region: PackedByteArray = _bytes(400)
	region[5 * 20 + 5] = 7
	var rocks: PackedByteArray = _bytes(400)
	rocks.fill(255)
	for j: int in [5 * 20 + 6, 5 * 20 + 7, 15 * 20 + 15]:
		rocks[j] = 24
	var out: PackedByteArray = RouteAvoid.build(region, rocks, 7, 6, 20, 20)
	var seed_only: PackedByteArray = RouteAvoid.build(region, rocks, 7, -1, 20, 20)
	TestFixtures.check(res, "seed plus connected rock, padded by 6", out[5 * 20 + 13] == 1 and out[5 * 20 + 14] == 0
		and out[11 * 20 + 5] == 1 and out[12 * 20 + 5] == 0 and out[0] == 1, "")
	TestFixtures.check(res, "detached rock left out; no rock class pads the seed only", out[15 * 20 + 15] == 0
		and seed_only[5 * 20 + 11] == 1 and seed_only[5 * 20 + 12] == 0
		and not RouteAvoid.build(region, rocks, 0, 6, 20, 20).has(1), "")


static func _grid_cases(res: Dictionary) -> void:
	var codes: PackedByteArray = PackedByteArray()
	var same: bool = true
	for c: int in range(3, 20):
		codes.append(c)
		same = same and RouteGrid.terrace_of(c) == roundi(MapSpace.level_height(c) / MapConst.TERRACE)
	var table: PackedByteArray = RouteGrid.terrace(codes)
	for i: int in codes.size():
		same = same and table[i] == RouteGrid.terrace_of(codes[i])
	TestFixtures.check(res, "terrace_of matches level_height / TERRACE for codes 3-19", same, "")
	var cost: PackedFloat32Array = PackedFloat32Array([INF, INF, INF, 1.0, INF, INF])
	var levels: PackedByteArray = PackedByteArray([6, 1, 6, 6, 6, 3])
	var nat: PackedByteArray = PackedByteArray([1, 1, 2, 1, 1, 1])
	var river: PackedByteArray = PackedByteArray([0, 0, 0, 0, 1, 0])
	var sq: PackedFloat32Array = RouteGrid.squeeze(cost, levels, nat, river, 2)
	TestFixtures.check(res, "squeeze: blocked dry cells cost SQUEEZE",
		sq[0] == RouteGrid.SQUEEZE and sq[5] == RouteGrid.SQUEEZE
		and sq[3] == 1.0, str(sq))
	TestFixtures.check(res, "squeeze keeps water, river and the bad nation blocked", sq[1] >= RouteSearch.BLOCKED
		and sq[2] >= RouteSearch.BLOCKED and sq[4] >= RouteSearch.BLOCKED and cost[0] == INF, str(sq))
	var w: int = 40
	var h: int = 5
	var base: PackedByteArray = _bytes(w * h)
	for z: int in h:
		for x: int in w:
			base[z * w + x] = 6 if x < 20 else 8
	var pts: Array = []
	for x: int in w:
		pts.append(float(2 * x))
		pts.append(4.0)
	var lines: Array = [{"pts": pts}]
	var free: PackedByteArray = base.duplicate()
	var changed: int = RouteRamp._ramp(free, lines, _bytes(w * h), w, h).x
	var steep: bool = false
	for x: int in range(1, w):
		steep = steep or absi(RouteGrid.terrace_of(free[2 * w + x]) - RouteGrid.terrace_of(free[2 * w + x - 1])) >= 2
	var fenced: PackedByteArray = base.duplicate()
	var block: PackedByteArray = _bytes(w * h)
	block[2 * w + 18] = 1
	RouteRamp._ramp(fenced, lines, block, w, h)
	TestFixtures.check(res, "ramp removes a 2-level step on a straight line", changed > 0 and not steep,
		"%d cells" % changed)
	TestFixtures.check(res, "ramp never touches a blocked cell", free[2 * w + 18] != 6 and fenced[2 * w + 18] == 6, "")


static func _misc_cases(res: Dictionary) -> void:
	var keys: PackedStringArray = RouteTrailColor.keys()
	var slots: Dictionary = BakePalette.trail_slots(100)
	var order: bool = slots.size() == 22
	var seen: Dictionary = {}
	for i: int in keys.size():
		order = order and int(slots.get(keys[i], -1)) == 100 - i
		seen[int(slots.get(keys[i], -1))] = true
	TestFixtures.check(res, "22 trail keys map to distinct top - i", order and seen.size() == 22 and keys.size() == 22,
		str(slots.size()))
	var ids: PackedStringArray = PixelKitBuilder.ids()
	var missing: Array[String] = []
	for kit: String in TRAIL_KITS.split(" "):
		if not ids.has(kit):
			missing.append(kit)
	TestFixtures.check(res, "the nine trail kit ids are in PixelKitBuilder.ids()", missing.is_empty(), str(missing))
	var lowered: float = MapSpace.level_height(6) - MapConst.TR_CARVE * MapConst.TERRACE
	TestFixtures.check(res, "level_height(6 | TRAIL_BIT) is lowered by TR_CARVE terraces",
		absf(MapSpace.level_height(6 | MapConst.TRAIL_BIT) - lowered) <= 1.0e-9, str(lowered))
