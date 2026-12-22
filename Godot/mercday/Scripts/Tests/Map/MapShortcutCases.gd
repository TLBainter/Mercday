class_name MapShortcutCases extends RefCounted
#Baked foot connectors (route_shortcuts) and their MODE_CUT overlay on MapData.routes(); run from MapRouteTests.

const KEY: String = "route_shortcuts"
const NATIONS: String = "res://Art/Map/Source/map-nations.json"
const BAD_NATION_ID: int = 3
const EPS: float = 0.01


static func run(res: Dictionary) -> void:
	_case_weighted(res)
	if not MapTestFixtures.require_baked(res, KEY):
		return
	var doc: Dictionary = MapTestFixtures.baked_json(KEY)
	var rows: Array = doc.get("connectors", []) as Array
	var net: RouteNetwork = RouteNetwork.load_baked()
	var ground: WalkGround = WalkGround.from_map()
	if net == null or ground == null:
		TestFixtures.check(res, "route network and walk ground load for the connector cases", false, "")
		return
	TestFixtures.check(res, "connector file: version 1, count matches, at least one connector",
		int(doc.get("version", 0)) == 1 and int(doc.get("count", -1)) == rows.size() and not rows.is_empty(),
		"%d connectors" % rows.size())
	_case_ground(res, rows, ground)
	_case_saving(res, rows, net)
	_case_overlay(res, rows, net)
	_case_rebuild(res, net, ground)


static func _cells(row: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var flat: Array = row["pts"]
	for i: int in flat.size() >> 1:
		out.append(MapSpace.img_to_block(Vector2(float(flat[2 * i]), float(flat[2 * i + 1]))))
	return out


static func _case_ground(res: Dictionary, rows: Array, ground: WalkGround) -> void:
	var wall: PackedByteArray = MapTestFixtures.baked_bytes("wall_occ")
	var river: PackedByteArray = MapTestFixtures.baked_bytes("river_mask")
	var deck: PackedByteArray = MapTestFixtures.baked_bytes("bridge_occ")
	var bad_nation: int = BakeBridges.bad_nation(MapData.read_json(NATIONS))
	var unwalked: Array[String] = []
	var crossed: Array[String] = []
	var excluded: Array[String] = []
	for row: Variant in rows:
		var r: Dictionary = row
		var tag: String = "%d-%d" % [int(r["a"]), int(r["b"])]
		var cells: Array[Vector2i] = _cells(r)
		for i: int in cells.size():
			var j: int = cells[i].y * ground.w + cells[i].x
			var on_deck: bool = j < deck.size() and deck[j] == WalkGround.DECK
			if not ground.walkable(j) or (i > 0 and maxi(absi(cells[i].x - cells[i - 1].x),
					absi(cells[i].y - cells[i - 1].y)) != 1):
				unwalked.append(tag)
			if (j < wall.size() and wall[j] == WalkGround.WALL_CELL) or (not on_deck and j < river.size() and river[j] != 0):
				crossed.append(tag)
			if ground.nation_of(j) == bad_nation or (on_deck and i > 0 and i < cells.size() - 1):
				excluded.append(tag)
	TestFixtures.check(res, "every connector is a walkable 8-neighbour chain under WalkGround", unwalked.is_empty(),
		TestFixtures.detail(unwalked, rows.size(), "connectors"))
	TestFixtures.check(res, "no connector cell on a wall or river water", crossed.is_empty(),
		TestFixtures.detail(crossed, rows.size(), "connectors"))
	TestFixtures.check(res, "no connector cell in the excluded nation or inside a bridge deck",
		excluded.is_empty() and bad_nation == BAD_NATION_ID, "nation %d, %s" % [bad_nation,
		TestFixtures.detail(excluded, rows.size(), "connectors")])


static func _case_saving(res: Dictionary, rows: Array, net: RouteNetwork) -> void:
	var foot: RouteGraph = net.graph(RouteEdge.MODE_FOOT)
	var short: Array[String] = []
	var unpriced: Array[String] = []
	for row: Variant in rows:
		var r: Dictionary = row
		var tag: String = "%d-%d" % [int(r["a"]), int(r["b"])]
		var ab: Dictionary = r["ab"]
		var ba: Dictionary = r["ba"]
		var road: float = foot.find(int(r["a"]), int(r["b"])).length_km
		var worst: float = maxf(FootCost.price(ab, false), FootCost.price(ba, false))
		if is_inf(road) or road - worst < RouteShortcuts.MIN_SAVING_KM - EPS \
				or absf(road - worst - float(r["saving_km"])) > EPS:
			short.append(tag)
		var keys_ok: bool = true
		for kind: String in FootCost.PARTS:
			keys_ok = keys_ok and ab.has(kind) and ba.has(kind)
		if not keys_ok or float(ab[FootCost.UP]) != float(ba[FootCost.DOWN]) \
				or float(ab[FootCost.DOWN]) != float(ba[FootCost.UP]) or float(ab[FootCost.FLAT]) != float(ba[FootCost.FLAT]) \
				or FootCost.price(ab, false) <= 0.0 or FootCost.price(ab, true) > FootCost.price(ab, false):
			unpriced.append(tag)
	TestFixtures.check(res, "every connector saves at least 20 km-eq on the road route in both directions",
		short.is_empty(), TestFixtures.detail(short, rows.size(), "connectors"))
	TestFixtures.check(res, "every connector is priced both ways with up and down swapped", unpriced.is_empty(),
		TestFixtures.detail(unpriced, rows.size(), "connectors"))


static func _case_overlay(res: Dictionary, rows: Array, net: RouteNetwork) -> void:
	var live: RouteNetwork = MapData.routes()
	var baked_cut: int = 0
	for e: RouteEdge in net.edges:
		baked_cut += 1 if (e.mode_mask & RouteEdge.MODE_CUT) != 0 else 0
	var added: int = 0
	for e: RouteEdge in live.edges:
		added += 1 if e.mode_mask == RouteEdge.MODE_CUT and e.pts.size() >= 2 else 0
	TestFixtures.check(res, "the baked network holds no MODE_CUT edge; the overlay adds one per connector",
		baked_cut == 0 and live.nodes.size() >= net.nodes.size() and live.edges.size() >= net.edges.size() + rows.size()
		and added == rows.size(), "nodes %d edges %d + %d" % [net.nodes.size(), net.edges.size(), added])
	var seen: int = 0
	for mode: int in [0, RouteEdge.MODE_FOOT, RouteEdge.MODE_CARAVAN, RouteEdge.MODE_TRAIN]:
		for n: int in live.nodes.size():
			for eid: int in live.graph(mode).edges_at(n):
				seen += 1 if (live.edges[eid].mode_mask & RouteEdge.MODE_CUT) != 0 else 0
			seen += live.edges_of(n, mode).filter(func(e: RouteEdge) -> bool:
				return (e.mode_mask & RouteEdge.MODE_CUT) != 0).size()
	var cut_seen: int = 0
	for n: int in live.nodes.size():
		cut_seen += live.edges_of(n, RouteEdge.MODE_FOOT | RouteEdge.MODE_CUT).filter(func(e: RouteEdge) -> bool:
			return e.mode_mask == RouteEdge.MODE_CUT).size()
	TestFixtures.check(res, "MODE_CUT edges are invisible to masks 0 to 4 and seen by mask 9",
		seen == 0 and cut_seen == 2 * rows.size(), "%d seen, %d ends" % [seen, cut_seen])
	var pairs: Array[Vector2i] = []
	for row: Variant in rows:
		pairs.append(Vector2i(int((row as Dictionary)["a"]), int((row as Dictionary)["b"])))
	var n_all: int = net.nodes.size()
	for i: int in range(0, n_all, 7):
		pairs.append(Vector2i(i, (i * 37 + 11) % n_all))
	var differ: Array[String] = []
	for p: Vector2i in pairs:
		for mode: int in [RouteEdge.MODE_FOOT, RouteEdge.MODE_CARAVAN, RouteEdge.MODE_TRAIN]:
			var x: RoutePath = net.route(p.x, p.y, mode)
			var y: RoutePath = live.route(p.x, p.y, mode)
			if x.node_ids != y.node_ids or x.edge_ids != y.edge_ids or x.length_km != y.length_km:
				differ.append("%d-%d/%d" % [p.x, p.y, mode])
	TestFixtures.check(res, "foot, caravan and train routes identical with and without the overlay", differ.is_empty(),
		TestFixtures.detail(differ, pairs.size() * 3, "routes"))
	var worse: Array[String] = []
	for row: Variant in rows:
		var r: Dictionary = row
		var g: RouteGraph = live.graph(RouteEdge.MODE_FOOT | RouteEdge.MODE_CUT, RouteGraph.COST_FOOT)
		var path: RoutePath = g.find(int(r["a"]), int(r["b"]))
		var cost: float = g.cost_of(path)
		if path.is_empty() or cost > FootCost.price(r["ab"], false) + EPS \
				or absf(cost - g.distances(int(r["a"]))[int(r["b"])]) > EPS:
			worse.append("%d-%d" % [int(r["a"]), int(r["b"])])
	TestFixtures.check(res, "the weighted mask 9 graph prices each connector pair at or under its connector",
		worse.is_empty(), TestFixtures.detail(worse, rows.size(), "connectors"))


#Same walk model at run time: the connector build over the loaded map grids gives the baked file byte for byte.
static func _case_rebuild(res: Dictionary, net: RouteNetwork, ground: WalkGround) -> void:
	var doc: Dictionary = RouteShortcuts.build(net, ground, MapTestFixtures.baked_bytes("bridge_occ"),
		BakeBridges.bad_nation(MapData.read_json(NATIONS)))
	var text: String = FileAccess.get_file_as_string(MapData.BAKED_DIR + KEY + ".json")
	TestFixtures.check(res, "connector build over the loaded grids matches the baked file byte for byte",
		JSON.stringify(doc, "", false, true) == text, "%d bytes" % text.length())


static func _node(id: int) -> RouteNode:
	var n: RouteNode = RouteNode.new()
	n.id = id
	n.pos = Vector3(10.0 * float(id), 0.0, 0.0)
	return n


static func _road(net: RouteNetwork, a: int, b: int, km: float) -> void:
	var e: RouteEdge = RouteEdge.new()
	e.id = net.edges.size()
	e.a = a
	e.b = b
	e.mode_mask = RouteEdge.MODE_FOOT | RouteEdge.MODE_CARAVAN
	e.length_km = km
	net.edges.append(e)
	net.nodes[a].edge_ids.append(e.id)
	net.nodes[b].edge_ids.append(e.id)


#Three nodes on a 10 + 10 km road with a 5 km connector from 0 to 2 (4 km flat, 1 km up from 0).
static func _case_weighted(res: Dictionary) -> void:
	var net: RouteNetwork = RouteNetwork.new()
	for i: int in 3:
		net.nodes.append(_node(i))
	_road(net, 0, 1, 10.0)
	_road(net, 1, 2, 10.0)
	var row: Dictionary = {"a": 0, "b": 2, "length_km": 5.0, "pts": [0.0, 0.0, 10.0, 0.0], "ys": [0.0, 1.0],
		"ab": {"on": 0.0, "flat": 4.0, "up": 1.0, "down": 0.0}, "ba": {"on": 0.0, "flat": 4.0, "up": 0.0, "down": 1.0}}
	var bad: Dictionary = {"a": 0, "b": 7, "length_km": 1.0, "pts": [], "ab": {}, "ba": {}}
	var added: int = net.apply_shortcuts({"connectors": [row, bad]})
	var std: RouteGraph = net.graph(RouteEdge.MODE_FOOT | RouteEdge.MODE_CUT, RouteGraph.COST_FOOT)
	var ex: RouteGraph = net.graph(RouteEdge.MODE_FOOT | RouteEdge.MODE_CUT, RouteGraph.COST_FOOT_EXEMPT)
	var there: RoutePath = std.find(0, 2)
	var back: RoutePath = std.find(2, 0)
	MapTestFixtures.rows(res, [
		["weighted: one valid connector added", [added, net.nodes.size(), net.edges.size()], [1, 3, 3]],
		["weighted: standard 0 to 2 takes the connector at 16 km-eq over 5 km",
			[Array(there.edge_ids), std.cost_of(there), there.length_km], [[2], 16.0, 5.0]],
		["weighted: standard 2 to 0 pays down at 12 km-eq", [Array(back.edge_ids), std.cost_of(back)], [[2], 12.0]],
		["weighted: exempt 0 to 2 at 10 km-eq", ex.cost_of(ex.find(0, 2)), 10.0],
		["weighted: distances match cost_of", [std.distances(0)[2], std.distances(2)[0]], [16.0, 12.0]],
		["weighted: km graph and masks 0 to 2 keep the road", [net.route(0, 2, 0).length_km,
			net.route(0, 2, RouteEdge.MODE_FOOT).length_km, net.route(0, 2, RouteEdge.MODE_CARAVAN).length_km],
			[20.0, 20.0, 20.0]],
		["weighted: a second apply replaces the set", [net.apply_shortcuts({"connectors": [row]}), net.edges.size()],
			[1, 3]],
		["weighted: an empty file removes the set", [net.apply_shortcuts(null), net.edges.size()], [0, 2]]])
