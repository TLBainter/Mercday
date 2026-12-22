class_name MapRouteTests extends RefCounted
#Route bake outputs and the RouteNetwork API on the baked data; MapRouteUnitCases runs first.
#Run: godot --headless --path . -- --map-route-tests

const B: String = MapData.BAKED_DIR
const NATIONS: String = "res://Art/Map/Source/map-nations.json"
const KEYS: Array[String] = ["route_pairs", "route_trace_report", "bridge_list", "fire_sources_bridges", "route_network",
	"trail_mask", "bridge_occ", "settlements", "block_level", "block_nation", "settle_level", "route_level", "river_mask",
	"occupancy", "settle_owner", "props/routes/index.tres", "route_shortcuts",
	"air_landings"]


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var before: Dictionary = MapTestFixtures.baked_listing()
	MapRouteUnitCases.run(res)
	MapRouteFixCases.run(res)
	MapRouteApronCases.run(res)
	MapRouteTempleCases.run(res)
	_case_town(res)
	var ready: bool = true
	for key: String in KEYS:
		ready = MapTestFixtures.require_baked(res, key) and ready
	if ready:
		var bl: Dictionary = MapTestFixtures.baked_json("bridge_list")
		var rows: Array = MapTestFixtures.baked_json("settlements")["settlements"]
		_case_pairs(res, MapTestFixtures.baked_json("route_pairs"),
			MapTestFixtures.baked_json("route_trace_report"), rows)
		_case_bridges(res, bl, MapTestFixtures.json(B + "fire_sources_bridges.json") as Array)
		var net: RouteNetwork = RouteNetwork.load_baked()
		if net != null:
			_case_edges(res, net, bl)
			_case_api(res, net, rows)
			_case_island(res, net, rows)
			_case_isle(res, net, rows)
		TestFixtures.check(res, "MapData.routes loads with no MapView and is cached", MapData.routes() != null
			and MapData.routes() == MapData.routes(), "")
		_case_trail(res)
		_case_index(res)
		MapShortcutCases.run(res)
		MapAirLandingCases.run(res)
	var after: Dictionary = MapTestFixtures.baked_listing()
	TestFixtures.check(res, "Baked listing unchanged by the suite", after == before, "%d entries" % before.size())
	return TestFixtures.summarize(res, "Route")


static func _case_pairs(res: Dictionary, pp: Dictionary, rep: Dictionary, rows: Array) -> void:
	var pairs: Array = pp["pairs"]
	var nodes: Array = pp["nodes"]
	var owners: Array = pp["no_auto_owners"]
	var sk: Array = rows.filter(func(r: Variant) -> bool: return String((r as Dictionary)["id"]) == "set_skolot")
	var bad: int = 0
	for p: Variant in pairs:
		for end: String in ["a", "b"]:
			var n: Dictionary = nodes[int((p as Dictionary)[end])]
			bad += 1 if bool(p["auto"]) and (n["name"] == "Skolot" or owners.has(n["owner"]) or bool(n.get("no_auto", false))) else 0
	TestFixtures.check(res, "pair count in 255-270", pairs.size() >= 255 and pairs.size() <= 270, str(pairs.size()))
	TestFixtures.check(res, "no misses, no dropped, Skolot owner in no_auto_owners, no auto pair on a Skolot or no_auto end",
		(pp["misses"] as Array).is_empty() and (pp["dropped"] as Array).is_empty() and bad == 0 and sk.size() == 1
		and owners.has((sk[0] as Dictionary)["owner"]), "bad ends %d" % bad)
	var unrouted: Array = rep["unrouted"]
	var all_auto: bool = true
	for u: Variant in unrouted:
		all_auto = all_auto and bool((u as Dictionary).get("auto", false) if u is Dictionary else pairs[int(u)]["auto"])
	TestFixtures.check(res, "every pair routed or counted, unrouted <= 1",
		int(rep["routed"]) + unrouted.size() == int(rep["pairs"])
		and int(rep["pairs"]) == pairs.size() and unrouted.size() <= 1, "%s routed" % rep["routed"])
	TestFixtures.check(res, "each unrouted pair is auto", all_auto, str(unrouted.size()))


static func _case_bridges(res: Dictionary, bl: Dictionary, fire: Array) -> void:
	var list: Array = bl["bridges"]
	var occ: PackedByteArray = MapTestFixtures.baked_bytes("bridge_occ")
	var torches: int = 0
	var kinds: bool = true
	var unfenced: int = 0
	var lit_no_fire: int = 0
	var no_fire: Dictionary = {}
	for b: Variant in list:
		var d: Dictionary = b
		torches += int(d["torches"])
		kinds = kinds and is_finite(float(d["deck_y"]))
		no_fire[d["id"]] = bool(d["no_fire"])
		unfenced += 0 if occ[BridgeFit.cell(float(d["cx"]), float(d["cz"]))] == 1 else 1
	for f: Variant in fire:
		kinds = kinds and String((f as Dictionary)["kind"]) == "TORCH"
		lit_no_fire += 1 if bool(no_fire.get((f as Dictionary)["bridge_id"], false)) else 0
	TestFixtures.check(res, "placed + dropped == 45, dropped <= 2", list.size() + (bl["dropped"] as Array).size() == 45
		and (bl["dropped"] as Array).size() <= 2, "%d placed" % list.size())
	TestFixtures.check(res, "deck_y finite, torch kind, none on a no_fire bridge",
		kinds and not list.is_empty() and lit_no_fire == 0, "")
	TestFixtures.check(res, "torch sources match torches_total, sum and range 200-360",
		fire.size() == int(bl["torches_total"])
		and fire.size() == torches and torches >= 200 and torches <= 360, "%d, %d" % [fire.size(), torches])
	TestFixtures.check(res, "bridge_occ is 1 under every deck midpoint", unfenced == 0, "%d wrong" % unfenced)


static func _case_edges(res: Dictionary, net: RouteNetwork, bl: Dictionary) -> void:
	var worst: float = 0.0
	var curves: bool = true
	var ids: bool = true
	var masks: bool = true
	var spread_ok: bool = true
	var named: Array = []
	for i: int in net.nodes.size():
		named.append([])
		ids = ids and net.nodes[i].id == i
		spread_ok = spread_ok and (net.nodes[i].kind != RouteNode.Kind.BRIDGE or net.nodes[i].bridge_id >= 0)
	for i: int in net.edges.size():
		var e: RouteEdge = net.edges[i]
		ids = ids and e.id == i and e.a >= 0 and e.a < net.nodes.size() and e.b >= 0 and e.b < net.nodes.size()
		masks = masks and (e.mode_mask == 3 or e.mode_mask == RouteEdge.MODE_TRAIN)
		curves = curves and e.length_km > 0.0 and e.curve != null and e.curve.point_count >= 2
		if not curves or not ids: continue
		worst = maxf(worst, absf(e.length_km - MapConst.km(RouteEdge.xz_length(e.curve))) / e.length_km)
		spread_ok = spread_ok and (e.bridge_id >= 0 or e.length_km > MapConst.km(RouteBuild.JUNCTION_PX)
			or RouteNode.Kind.BRIDGE not in [net.nodes[e.a].kind, net.nodes[e.b].kind])
		(named[e.a] as Array).append(i)
		(named[e.b] as Array).append(i)
		if e.bridge_id >= 0:
			var lo: float = INF
			var hi: float = -INF
			for k: int in e.curve.point_count:
				lo = minf(lo, e.curve.get_point_position(k).y)
				hi = maxf(hi, e.curve.get_point_position(k).y)
			spread_ok = spread_ok and e.bridge_id < (bl["bridges"] as Array).size() \
				and hi - lo <= 1.0e-4 + float((bl["bridges"][e.bridge_id] as Dictionary)["hump_max"])
	var match_ok: bool = ids and curves
	for i: int in net.nodes.size() if match_ok else 0:
		var have: Array = Array(net.nodes[i].edge_ids)
		have.sort()
		match_ok = match_ok and have == (named[i] as Array)
	TestFixtures.check(res, "length_km > 0, two curve points, within 1% of the xz length; mode_mask 3 or TRAIN",
		curves and masks
		and worst <= 0.01, "worst %s" % worst)
	TestFixtures.check(res, "ids equal indices and edge_ids match the edges naming the node", ids and match_ok, "")
	TestFixtures.check(res,
		"BRIDGE nodes carry bridge_id and bridge edges stay flat; no foot edge under 4 px at a bridge node",
		spread_ok, "")


static func _case_api(res: Dictionary, net: RouteNetwork, rows: Array) -> void:
	var first: Dictionary = RouteNodes.row_index(rows)
	var by_id: Dictionary = {}
	for r: Variant in rows:
		by_id[String((r as Dictionary)["id"])] = r
	var cities: int = 0
	var isolated: Array[String] = []
	var towns: Array[int] = []
	var seen: Dictionary = {}
	for n: RouteNode in net.nodes:
		seen[Vector2(n.pos.x, n.pos.z)] = int(seen.get(Vector2(n.pos.x, n.pos.z), 0)) + 1
		if n.kind != RouteNode.Kind.SETTLEMENT: continue
		var key: String = String(n.settlement_key)
		if not net.edges_of(n.id).is_empty(): towns.append(n.id)
		var row: Dictionary = by_id.get(key, {})
		if not row.is_empty() and ["city", "capital"].has(row["kind"]) and first[row["name"]] == row:
			cities += 1
			if net.edges_of(n.id).is_empty(): isolated.append(key)
	TestFixtures.check(res, "every first-index city and capital has an edge", cities > 0 and isolated.is_empty(),
		str(isolated))
	var sk: Dictionary = by_id.get("set_skolot", {"rect": [0, 0, 0, 0], "owner": -1})
	var sid: int = net.node_for_settlement(&"set_skolot")
	var occ: PackedByteArray = MapTestFixtures.baked_bytes("occupancy")
	var own: PackedByteArray = MapTestFixtures.baked_bytes("settle_owner")
	var snap: bool = false
	for p: Vector2 in net.edges_of(sid).map(func(e: RouteEdge) -> Vector2: return MapSpace.world_to_img(e.point_at(0.0, sid))):
		snap = snap or (sk["rect"][0] <= p.x and sk["rect"][2] >= p.x and sk["rect"][1] <= p.y and sk["rect"][3] >= p.y)
		for k: int in 25:
			var c: Vector2i = MapSpace.img_to_block(p) + Vector2i(k % 5 - 2, floori(k / 5.0) - 2)
			var j: int = c.y * MapConst.BLOCKS_X + c.x
			snap = snap or (occ[j] == SettlementGrid.OCC_STREET and own[j] == int(sk["owner"]))
	TestFixtures.check(res, "Skolot node edge end snaps into the set_skolot rect or 2 cells of its street", snap,
		str(sk["rect"]))
	var routed: RoutePath = null
	var sym: bool = true
	for i: int in 10 if towns.size() >= 2 else 0:
		var a: int = towns[(i * 7) % towns.size()]
		var b: int = towns[(i * 13 + 5) % towns.size()]
		var ab: RoutePath = net.route(a, b, RouteEdge.MODE_FOOT)
		sym = sym and absf(ab.length_km - net.route(b, a, RouteEdge.MODE_FOOT).length_km) <= 1.0e-4
		routed = ab if routed == null and not ab.is_empty() and ab.length_km > 0.0 else routed
	TestFixtures.check(res, "foot routes are symmetric and at least one pair routes", sym and routed != null,
		str(towns.size()))
	var d_ok: bool = routed != null and is_equal_approx(routed.days("foot"), routed.length_km / 30.0) \
		and is_equal_approx(routed.days("caravan"), routed.length_km / 45.0) \
		and routed.days("teleport") == 0.0 and routed.days("bogus") == -1.0
	TestFixtures.check(res, "days per mode key", d_ok, "")
	var near: int = 0
	var miss: int = 0
	var bridge_id: int = net.nearest_node(Vector2(2600.0, 1950.0), 0, RouteNode.Kind.BRIDGE)
	for n: RouteNode in net.nodes:
		var p: Vector2 = Vector2(n.pos.x, n.pos.z)
		if n.kind == RouteNode.Kind.SETTLEMENT and int(seen[p]) == 1:
			near += 1
			miss += 0 if net.nearest_node(p) == n.id else 1
	TestFixtures.check(res, "nearest_node returns the own id; kind filter honoured",
		near > 0 and miss == 0 and bridge_id >= 0
		and net.nodes[bridge_id].kind == RouteNode.Kind.BRIDGE, "%d of %d" % [miss, near])
	var tr_ok: bool = net.edges.filter(func(e: RouteEdge) -> bool: return e.mode_mask == RouteEdge.MODE_TRAIN).size() == 14
	var foot_ok: bool = true
	for n: RouteNode in net.nodes:
		var want: int = net.edges_of(n.id).filter(func(e: RouteEdge) -> bool: return bool(e.mode_mask & RouteEdge.MODE_FOOT)).size()
		tr_ok = tr_ok and (n.kind == RouteNode.Kind.STATION or net.edges_of(n.id, RouteEdge.MODE_TRAIN).is_empty())
		foot_ok = foot_ok and net.edges_of(n.id, RouteEdge.MODE_FOOT).size() == want
	TestFixtures.check(res, "exactly 14 TRAIN edges, at STATION nodes only; FOOT equals the mask filter", tr_ok and foot_ok,
		"")


static func _case_town(res: Dictionary) -> void:
	var rb: RouteBuild = RouteBuild.new()
	rb._rows = [{"rect": [0, 0, 100, 100]}, {"rect": [40, 40, 120, 120]}]
	rb._row_node = PackedInt32Array([0, 1])
	rb._node_pt = PackedVector2Array([Vector2(50, 50), Vector2(100, 100)])
	var got: Array = [rb._town(Vector2(95, 95), true), rb._town(Vector2(10, 10), true), rb._town(Vector2(75, 75), true),
		rb._town(Vector2(200, 200), true)]
	TestFixtures.check(res, "an end in two town rects takes the nearer label, a tie the lower row, none -1",
		got == [1, 0, 0, -1], str(got))


static func _case_island(res: Dictionary, net: RouteNetwork, rows: Array) -> void:
	var cap: int = net.node_for_settlement(&"set_flykst")
	var cut: Array[String] = []
	for r: Variant in rows:
		var row: Dictionary = r
		var n: int = net.node_for_settlement(StringName(String(row["id"])))
		if int(row["nation"]) == 11 and n >= 0 and n != cap and net.route(cap, n, RouteEdge.MODE_CARAVAN).is_empty():
			cut.append(String(row["id"]))
	TestFixtures.check(res, "Flykst reaches every nation 11 place by caravan and has 4 caravan edges", cap >= 0
		and cut.is_empty() and net.edges_of(cap, RouteEdge.MODE_CARAVAN).size() == 4, str(cut))


static func _case_isle(res: Dictionary, net: RouteNetwork, rows: Array) -> void:
	var want: Dictionary = {"set_skolot": 3, "set_skolot_isle0": 2, "set_skolot_isle1": 1, "set_skolot_isle2": 0,
		"set_cipex_isle0": 0}
	var got: Dictionary = {}
	var moved: Array = []
	var bad: Array = []
	var leave: Array = []
	for r: Variant in rows:
		var row: Dictionary = r
		var id: String = String(row["id"])
		var n: int = net.node_for_settlement(StringName(id))
		var ends: Array = net.edges_of(n).map(func(e: RouteEdge) -> Vector2: return MapSpace.world_to_img(
			e.curve.get_point_position(0 if e.a == n else e.curve.point_count - 1)))
		if want.has(id): got[id] = net.edges_of(n, RouteEdge.MODE_CARAVAN).size()
		if id.begins_with("set_skolot_isle") and not ends.all(func(p: Vector2) -> bool: return _in(row["rect"], p)):
			leave.append(id)
		if ends.is_empty() or net.nodes[n].kind != RouteNode.Kind.SETTLEMENT \
				or _in(row["rect"], Vector2(float(row["label_x"]), float(row["label_z"]))): continue
		var at: Vector2 = MapSpace.world_to_img(net.nodes[n].pos)
		moved.append(id)
		if not _in(row["rect"], at) or not ends.any(func(p: Vector2) -> bool: return p.distance_to(at) <= 1e-3): bad.append(id)
	TestFixtures.check(res, "caravan edges at Skolot 3, isle0 2, isle1 1, isle2 0, Cipex isle0 0", got == want, str(got))
	TestFixtures.check(res, "a node whose label is outside its rect sits on one of its edge ends inside the rect",
		moved.has("set_skolot_isle1") and bad.is_empty(), "moved %s, bad %s" % [moved, bad])
	TestFixtures.check(res, "every Skolot isle node edge end lies inside the isle rect", leave.is_empty(), str(leave))


static func _in(r: Array, p: Vector2) -> bool:
	return p.clamp(Vector2(float(r[0]), float(r[1])), Vector2(float(r[2]), float(r[3]))).distance_to(p) <= 1e-3


static func _case_trail(res: Dictionary) -> void:
	var bad: int = BakeBridges.bad_nation(JSON.parse_string(FileAccess.get_file_as_string(NATIONS)))
	var tm: PackedByteArray = MapTestFixtures.baked_bytes("trail_mask")
	var blk: PackedByteArray = MapTestFixtures.baked_bytes("block_level")
	var st: PackedByteArray = MapTestFixtures.baked_bytes("settle_level")
	var rt: PackedByteArray = MapTestFixtures.baked_bytes("route_level")
	var nat: PackedByteArray = MapTestFixtures.baked_bytes("block_nation")
	var river: PackedByteArray = MapTestFixtures.baked_bytes("river_mask")
	var cells: int = 0
	var on_bad: int = 0
	var wet: int = 0
	for j: int in tm.size():
		if tm[j] == 0: continue
		var lv: int = rt[j] - 1 if rt[j] > 0 else (st[j] - 1 if st[j] > 0 else blk[j])
		cells += 1
		on_bad += 1 if bad > 0 and (nat[j] & 0x7F) == bad else 0
		wet += 1 if (lv & 63) < MapConst.LEVEL_SHORE or river[j] != 0 else 0
	TestFixtures.check(res, "trail_mask has cells, none on the bad nation or off dry land",
		bad > 0 and cells > 0 and on_bad == 0
		and wet == 0, "%d cells, %d bad nation, %d wet" % [cells, on_bad, wet])


static func _case_index(res: Dictionary) -> void:
	var idx: MapChunkIndex = load(B + "props/routes/index.tres") as MapChunkIndex
	var cap: int = BakeBudgetCheck.cap_for(&"routes")
	var over: int = 0
	for i: int in idx.vert_counts.size() if idx != null else 0:
		for n: int in idx.surfaces_of(i):
			over += 1 if n > cap else 0
	TestFixtures.check(res, "routes index loads and every surface is within the cap",
		idx != null and not idx.vert_counts.is_empty()
		and over == 0, "%d over %d" % [over, cap])
