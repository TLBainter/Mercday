class_name MapRouteTests extends RefCounted
#Route bake outputs and the RouteNetwork API on the baked data; MapRouteUnitCases runs first.
#Run: godot --headless --path . -- --map-route-tests

const B: String = MapData.BAKED_DIR
const NATIONS: String = "res://Art/Map/Source/map-nations.json"
const KEYS: Array[String] = ["route_pairs", "route_trace_report", "bridge_list", "fire_sources_bridges", "route_network",
	"trail_mask", "bridge_occ", "settlements", "block_level", "block_nation", "settle_level", "route_level", "river_mask",
	"occupancy", "settle_owner", "props/routes/index.tres"]


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var before: Dictionary = _listing(B)
	MapRouteUnitCases.run(res)
	MapRouteFixCases.run(res)
	MapRouteApronCases.run(res)
	MapRouteTempleCases.run(res)
	var ready: bool = true
	for key: String in KEYS:
		ready = MapTestFixtures.require_baked(res, key) and ready
	if ready:
		var bl: Dictionary = _json("bridge_list") as Dictionary
		var rows: Array = (_json("settlements") as Dictionary)["settlements"]
		_case_pairs(res, _json("route_pairs") as Dictionary, _json("route_trace_report") as Dictionary, rows)
		_case_bridges(res, bl, _json("fire_sources_bridges") as Array)
		var net: RouteNetwork = RouteNetwork.load_baked()
		if net != null:
			_case_edges(res, net, bl)
			_case_api(res, net, rows)
		_check(res, "B13 MapData.routes loads with no MapView and is cached", MapData.routes() != null
			and MapData.routes() == MapData.routes(), "")
		_case_trail(res)
		_case_index(res)
	_check(res, "B16 Baked listing unchanged by the suite", _listing(B) == before, "%d files" % before.size())
	return TestFixtures.summarize(res, "Route")


static func _check(res: Dictionary, label: String, ok: bool, why: String) -> void: TestFixtures.check(res, label, ok, why)


static func _json(name: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(B + name + ".json"))


static func _bytes(key: String) -> PackedByteArray:
	return SettlementGrid.bytes_of(load(B + key + ".res") as Image)


static func _listing(path: String) -> Dictionary:
	var out: Dictionary = {}
	var d: DirAccess = DirAccess.open(path)
	if d == null: return out
	for f: String in d.get_files():
		out[path + f] = FileAccess.open(path + f, FileAccess.READ).get_length()
	for sub: String in d.get_directories():
		out.merge(_listing(path + sub + "/"))
	return out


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
	_check(res, "B1 pair count in 255-270", pairs.size() >= 255 and pairs.size() <= 270, str(pairs.size()))
	_check(res, "B1 no misses, no dropped, Skolot owner in no_auto_owners, no auto pair on a Skolot or no_auto end",
		(pp["misses"] as Array).is_empty() and (pp["dropped"] as Array).is_empty() and bad == 0 and sk.size() == 1
		and owners.has((sk[0] as Dictionary)["owner"]), "bad ends %d" % bad)
	var unrouted: Array = rep["unrouted"]
	var all_auto: bool = true
	for u: Variant in unrouted:
		all_auto = all_auto and bool((u as Dictionary).get("auto", false) if u is Dictionary else pairs[int(u)]["auto"])
	_check(res, "B2 every pair routed or counted, unrouted <= 1", int(rep["routed"]) + unrouted.size() == int(rep["pairs"])
		and int(rep["pairs"]) == pairs.size() and unrouted.size() <= 1, "%s routed" % rep["routed"])
	_check(res, "B2 each unrouted pair is auto", all_auto, str(unrouted.size()))


static func _case_bridges(res: Dictionary, bl: Dictionary, fire: Array) -> void:
	var list: Array = bl["bridges"]
	var occ: PackedByteArray = _bytes("bridge_occ")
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
	_check(res, "B3 placed + dropped == 45, dropped <= 2", list.size() + (bl["dropped"] as Array).size() == 45
		and (bl["dropped"] as Array).size() <= 2, "%d placed" % list.size())
	_check(res, "B3 deck_y finite, torch kind, none on a no_fire bridge", kinds and not list.is_empty() and lit_no_fire == 0, "")
	_check(res, "B3 torch sources match torches_total, sum and range 200-360", fire.size() == int(bl["torches_total"])
		and fire.size() == torches and torches >= 200 and torches <= 360, "%d, %d" % [fire.size(), torches])
	_check(res, "B3 bridge_occ is 1 under every deck midpoint", unfenced == 0, "%d wrong" % unfenced)


static func _case_edges(res: Dictionary, net: RouteNetwork, bl: Dictionary) -> void:
	var list: Array = bl["bridges"]
	var worst: float = 0.0
	var curves: bool = true
	var ids: bool = true
	var masks: bool = true
	var bridge_nodes: bool = true
	var spread_ok: bool = true
	var named: Array = []
	for i: int in net.nodes.size():
		named.append([])
		ids = ids and net.nodes[i].id == i
		bridge_nodes = bridge_nodes and (net.nodes[i].kind != RouteNode.Kind.BRIDGE or net.nodes[i].bridge_id >= 0)
	for i: int in net.edges.size():
		var e: RouteEdge = net.edges[i]
		ids = ids and e.id == i and e.a >= 0 and e.a < net.nodes.size() and e.b >= 0 and e.b < net.nodes.size()
		masks = masks and (e.mode_mask == 3 or e.mode_mask == RouteEdge.MODE_TRAIN)
		curves = curves and e.length_km > 0.0 and e.curve != null and e.curve.point_count >= 2
		if not curves or not ids: continue
		worst = maxf(worst, absf(e.length_km - RouteEdge.xz_length(e.curve)) / e.length_km)
		(named[e.a] as Array).append(i)
		(named[e.b] as Array).append(i)
		if e.bridge_id >= 0:
			var lo: float = INF
			var hi: float = -INF
			for k: int in e.curve.point_count:
				lo = minf(lo, e.curve.get_point_position(k).y)
				hi = maxf(hi, e.curve.get_point_position(k).y)
			spread_ok = spread_ok and e.bridge_id < list.size() \
				and hi - lo <= 1.0e-4 + float((list[e.bridge_id] as Dictionary)["hump_max"])
	var match_ok: bool = ids and curves
	for i: int in net.nodes.size() if match_ok else 0:
		var have: Array = Array(net.nodes[i].edge_ids)
		have.sort()
		match_ok = match_ok and have == (named[i] as Array)
	_check(res, "B4 length_km > 0, two curve points, within 1% of the xz length; B6 mode_mask 3 or TRAIN", curves and masks
		and worst <= 0.01, "worst %s" % worst)
	_check(res, "B5 ids equal indices and edge_ids match the edges naming the node", ids and match_ok, "")
	_check(res, "B7 BRIDGE nodes carry bridge_id and bridge edges stay flat", bridge_nodes and spread_ok, "")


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
	_check(res, "B8 every first-index city and capital has an edge", cities > 0 and isolated.is_empty(), str(isolated))
	var sk: Dictionary = by_id.get("set_skolot", {"rect": [0, 0, 0, 0], "owner": -1})
	var sid: int = net.node_for_settlement(&"set_skolot")
	var occ: PackedByteArray = _bytes("occupancy")
	var own: PackedByteArray = _bytes("settle_owner")
	var snap: bool = false
	for p: Vector2 in net.edges_of(sid).map(func(e: RouteEdge) -> Vector2: return MapSpace.world_to_img(e.point_at(0.0, sid))):
		snap = snap or (sk["rect"][0] <= p.x and sk["rect"][2] >= p.x and sk["rect"][1] <= p.y and sk["rect"][3] >= p.y)
		for k: int in 25:
			var c: Vector2i = MapSpace.img_to_block(p) + Vector2i(k % 5 - 2, floori(k / 5.0) - 2)
			var j: int = c.y * MapConst.BLOCKS_X + c.x
			snap = snap or (occ[j] == SettlementGrid.OCC_STREET and own[j] == int(sk["owner"]))
	_check(res, "B8 Skolot node edge end snaps by D50: in the set_skolot rect or 2 cells of its street", snap, str(sk["rect"]))
	var routed: RoutePath = null
	var sym: bool = true
	for i: int in 10 if towns.size() >= 2 else 0:
		var a: int = towns[(i * 7) % towns.size()]
		var b: int = towns[(i * 13 + 5) % towns.size()]
		var ab: RoutePath = net.route(a, b, RouteEdge.MODE_FOOT)
		sym = sym and absf(ab.length_km - net.route(b, a, RouteEdge.MODE_FOOT).length_km) <= 1.0e-4
		routed = ab if routed == null and not ab.is_empty() and ab.length_km > 0.0 else routed
	_check(res, "B9 foot routes are symmetric and at least one pair routes", sym and routed != null, str(towns.size()))
	var d_ok: bool = routed != null and is_equal_approx(routed.days("foot"), routed.length_km / 30.0) \
		and is_equal_approx(routed.days("caravan"), routed.length_km / 45.0) \
		and routed.days("teleport") == 0.0 and routed.days("bogus") == -1.0
	_check(res, "B10 days per mode key", d_ok, "")
	var near: int = 0
	var miss: int = 0
	var bridge_id: int = net.nearest_node(Vector2(2600.0, 1950.0), 0, RouteNode.Kind.BRIDGE)
	for n: RouteNode in net.nodes:
		var p: Vector2 = Vector2(n.pos.x, n.pos.z)
		if n.kind == RouteNode.Kind.SETTLEMENT and int(seen[p]) == 1:
			near += 1
			miss += 0 if net.nearest_node(p) == n.id else 1
	_check(res, "B11 nearest_node returns the own id; kind filter honoured", near > 0 and miss == 0 and bridge_id >= 0
		and net.nodes[bridge_id].kind == RouteNode.Kind.BRIDGE, "%d of %d" % [miss, near])
	var tr_ok: bool = net.edges.filter(func(e: RouteEdge) -> bool: return e.mode_mask == RouteEdge.MODE_TRAIN).size() == 14
	var foot_ok: bool = true
	for n: RouteNode in net.nodes:
		var want: int = net.edges_of(n.id).filter(func(e: RouteEdge) -> bool: return bool(e.mode_mask & RouteEdge.MODE_FOOT)).size()
		tr_ok = tr_ok and (n.kind == RouteNode.Kind.STATION or net.edges_of(n.id, RouteEdge.MODE_TRAIN).is_empty())
		foot_ok = foot_ok and net.edges_of(n.id, RouteEdge.MODE_FOOT).size() == want
	_check(res, "B12 exactly 14 TRAIN edges, at STATION nodes only; FOOT equals the mask filter", tr_ok and foot_ok, "")


static func _case_trail(res: Dictionary) -> void:
	var bad: int = BakeBridges.bad_nation(JSON.parse_string(FileAccess.get_file_as_string(NATIONS)))
	var tm: PackedByteArray = _bytes("trail_mask")
	var blk: PackedByteArray = _bytes("block_level")
	var st: PackedByteArray = _bytes("settle_level")
	var rt: PackedByteArray = _bytes("route_level")
	var nat: PackedByteArray = _bytes("block_nation")
	var river: PackedByteArray = _bytes("river_mask")
	var cells: int = 0
	var on_bad: int = 0
	var wet: int = 0
	for j: int in tm.size():
		if tm[j] == 0: continue
		var lv: int = rt[j] - 1 if rt[j] > 0 else (st[j] - 1 if st[j] > 0 else blk[j])
		cells += 1
		on_bad += 1 if bad > 0 and (nat[j] & 0x7F) == bad else 0
		wet += 1 if (lv & 63) < MapConst.LEVEL_SHORE or river[j] != 0 else 0
	_check(res, "B14 trail_mask has cells, none on the bad nation or off dry land", bad > 0 and cells > 0 and on_bad == 0
		and wet == 0, "%d cells, %d bad nation, %d wet" % [cells, on_bad, wet])


static func _case_index(res: Dictionary) -> void:
	var idx: MapChunkIndex = load(B + "props/routes/index.tres") as MapChunkIndex
	var cap: int = BakeBudgetCheck.cap_for(&"routes")
	var over: int = 0
	for i: int in idx.vert_counts.size() if idx != null else 0:
		for n: int in idx.surfaces_of(i):
			over += 1 if n > cap else 0
	_check(res, "B15 routes index loads and every surface is within the cap", idx != null and not idx.vert_counts.is_empty()
		and over == 0, "%d over %d" % [over, cap])
