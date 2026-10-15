@tool
class_name MapRouteTempleCases extends RefCounted
#Temple trail cases (#904): TP1-TP6 on small grids (RouteTemples, RouteTrace._nodes), TP7-TP10 on the baked routes.

const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const TEMPLES: int = 11
const KEYS: Array[String] = ["fort_layout", "route_cost", "route_pairs", "route_raw", "route_lines",
	"route_trace_report", "route_network"]

static func run(res: Dictionary) -> void:
	_block_case(res)
	_rects_case(res)
	_edge_case(res)
	_nodes_case(res)
	if not KEYS.map(func(key: String) -> bool: return MapTestFixtures.require_baked(res, key)).has(false):
		var m: Dictionary = _baked()
		_ring_case(res, m)
		_sample_case(res, m)

static func _open(w: int, h: int) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(w * h)
	out.fill(1.0)
	return out

#Cells of r (clipped to w x h) whose grid value is at least at: BLOCKED on a cost grid, 1 on a byte mask.
static func _in(grid: Variant, r: Rect2i, w: int, h: int, at: float) -> int:
	var g: Rect2i = r.intersection(Rect2i(0, 0, w, h))
	var n: int = 0
	for z: int in range(g.position.y, g.end.y):
		for x: int in range(g.position.x, g.end.x):
			n += 1 if float(grid[z * w + x]) >= at else 0
	return n

static func _json(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + name + ".json")) as Dictionary

#TP1: a 12 x 10 grid with one keep cell already blocked, the grid corner, bad input and a squeeze copy (D8).
static func _block_case(res: Dictionary) -> void:
	var b: float = RouteTemples.BLOCKED
	var r: Rect2i = Rect2i(4, 3, 3, 2)
	var cost: PackedFloat32Array = _open(12, 10)
	cost[3 * 12 + 5] = b
	var c2: PackedFloat32Array = _open(12, 10)
	var whole: Rect2i = Rect2i(0, 0, 12, 10)
	var n: Array = [RouteTemples.block(cost, [r], 12, 10), _in(cost, r.grow(1), 12, 10, b), _in(cost, whole, 12, 10, b),
		RouteTemples.block(c2, [Rect2i(0, 0, 2, 2)], 12, 10), _in(c2, Rect2i(0, 0, 3, 3), 12, 10, b), _in(c2, whole, 12, 10, b),
		RouteTemples.block(PackedFloat32Array([1.0]), [r], 12, 10), RouteTemples.block(_open(12, 10), [Rect2i()], 12, 10)]
	TestFixtures.check(res,
		"TP1 block sets a keep plus MARGIN_CELLS to BLOCKED, counts open cells only and clips at the edge",
		RouteTemples.MARGIN_CELLS == 1 and n == [19, 20, 20, 9, 9, 9, -1, 0],
		"n %d blocked %d, edge n %d blocked %d" % [n[0], n[2], n[3], n[5]])
	var zero: PackedByteArray = PackedByteArray()
	zero.resize(120)
	var lv: PackedByteArray = zero.duplicate()
	lv.fill(MapConst.LEVEL_SHORE)
	var sq: PackedFloat32Array = RouteGrid.squeeze(cost, lv, zero, zero, PackedByteArray(), 0)
	var opened: bool = sq[3 * 12 + 5] == RouteGrid.SQUEEZE
	var m: int = RouteTemples.block(sq, [r], 12, 10)
	TestFixtures.check(res, "TP1 a squeeze copy opens the temple cells and block closes all 20 again",
		opened and m == 20 and _in(sq, r.grow(1), 12, 10, b) == 20, "m %d" % m)

static func _rects_case(res: Dictionary) -> void:
	var layout: Dictionary = {"elements": [{"id": "tpl_a", "kind": "temple", "keep": [10.0, 20.0, 18.0, 28.0]},
		{"id": "cas_b", "kind": "castle", "keep": [30, 30, 40, 40]}, {"id": "tpl_c", "kind": "temple", "keep": [1, 2, 3]},
		{"id": "tpl_d", "kind": "temple", "keep": [9, 9, 8, 12]}, {"id": "lm_e", "kind": "landmark"}]}
	var by_id: Dictionary = RouteTemples.rects(layout)
	TestFixtures.check(res, "TP2 rects keeps temples only, reads JSON floats, and bad_keep names the first bad keep by id",
		by_id.keys() == ["tpl_a", "tpl_c", "tpl_d"] and by_id.get("tpl_a") == Rect2i(10, 20, 9, 9)
		and by_id.get("tpl_c") == Rect2i() and by_id.get("tpl_d") == Rect2i() and RouteTemples.bad_keep(by_id) == "tpl_c"
		and RouteTemples.bad_keep({"tpl_a": Rect2i(10, 20, 9, 9)}) == "" and RouteTemples.rects(42).is_empty()
		and RouteTemples.rects({}).is_empty() and RouteTemples.centre(Rect2i(10, 20, 9, 9)) == Vector2(29, 49), str(by_id))

#TP3-TP5: keep cells 12..16 in a 30 x 30 grid (centre px 29, 29; ring 10..18); TP5: A 72 px, B 32 px, same-owner C 4 px.
static func _edge_case(res: Dictionary) -> void:
	var g: PackedFloat32Array = _open(30, 30)
	var r: Rect2i = Rect2i(12, 12, 5, 5)
	var e: int = RouteTemples.edge_cell(g, r, Vector2(59, 29), 30, 30)
	var n: int = RouteTemples.edge_cell(g, r, Vector2(29, 0), 30, 30)
	var ne: int = RouteTemples.edge_cell(g, r, Vector2(59, -1), 30, 30)
	TestFixtures.check(res,
		"TP3 edge_cell takes the ring cell on the segment to the partner: east, north and north-east corner",
		e == 438 and n == 314 and ne == 318, "%d %d %d" % [e, n, ne])
	g[14 * 30 + 18] = RouteTemples.BLOCKED
	e = RouteTemples.edge_cell(g, r, Vector2(59, 29), 30, 30)
	TestFixtures.check(res, "TP4 edge_cell skips a blocked ring cell and breaks the tie on the lower cell index", e == 408,
		"%d (east cell 18, 14 blocked: 18, 13 and 18, 15 tie at d 4.0)" % e)
	g.fill(1.0)
	var nodes: Array = [{"name": "T", "owner": 5, "x": 29, "z": 29}, {"name": "A", "x": 101, "z": 29},
		{"name": "B", "x": 29, "z": 61}, {"name": "C", "owner": 5, "x": 29, "z": 33}]
	var ordered: Array = RouteTrace.order_pairs([{"a": 0, "b": 1}, {"a": 2, "b": 0}, {"a": 0, "b": 3}], nodes)
	var to_b: Vector2 = RouteTemples.toward(r, 0, nodes, ordered)
	var south: Vector2 = RouteTemples.toward(r, 0, nodes, [])
	var r4: Rect2i = Rect2i(12, 12, 4, 4)
	var even: int = RouteTemples.edge_cell(g, r4, RouteTemples.toward(r4, 0, nodes, []), 30, 30)
	TestFixtures.check(res,
		"TP5 toward skips a same-owner pair and takes the next; with no pair it is the south edge midpoint",
		int(ordered[0]["index"]) == 2 and to_b == Vector2(29, 61) and south == Vector2(29, 29 + RouteTemples.SOUTH_PX)
		and RouteTemples.edge_cell(g, r, to_b, 30, 30) == 554 and RouteTemples.edge_cell(g, r, south, 30, 30) == 554
		and even == 523, "%s %s %d" % [to_b, south, even])

#TP6: keep cells 1000..1008 x 500..508 (centre px 2009, 1009), partner P due south; then keep, margin and ring closed.
static func _nodes_case(res: Dictionary) -> void:
	var cost: PackedFloat32Array = _open(RW, RH)
	var r: Rect2i = Rect2i(1000, 500, 9, 9)
	var nodes: Array = [{"name": "T", "key": "tpl_t", "kind": "temple", "owner": 7, "x": 2009, "z": 1018, "no_auto": false},
		{"name": "P", "key": "p", "kind": "town", "owner": 8, "x": 2009, "z": 1209, "no_auto": false}]
	var t: Dictionary = {"towns": {}, "cost": cost, "temples": {"tpl_t": r}, "temple_fallback": [], "temple_n": 0}
	RouteTrace._nodes(t, nodes, [{"a": 0, "b": 1}], [], [])
	var c: int = (t["node_cell"] as PackedInt32Array)[0]
	TestFixtures.check(res, "TP6 _nodes puts a temple node on its ring edge cell facing the partner", c == 510 * RW + 1004
		and (t["temple_fallback"] as Array).is_empty() and int(t["temple_n"]) == 1, "cell %d" % c)
	RouteTemples.block(cost, [r.grow(RouteTemples.MARGIN_CELLS)], RW, RH)
	t = {"towns": {}, "cost": cost, "temples": {"tpl_t": r}, "temple_fallback": [], "temple_n": 0}
	RouteTrace._nodes(t, nodes, [{"a": 0, "b": 1}], [], [])
	c = (t["node_cell"] as PackedInt32Array)[0]
	TestFixtures.check(res,
		"TP6 a temple with no open ring cell falls back to RouteNodes.snap past the ring and records its id",
		c == RouteNodes.snap(cost, 2009, 1018, PackedInt32Array()) and c == 511 * RW + 1004
		and t["temple_fallback"] == ["tpl_t"] and int(t["temple_n"]) == 1, "cell %d fallback %s" % [c, t["temple_fallback"]])

#Baked data for TP7-TP10: keeps, route_cost, ordered pairs, raw and keep masks, first temple node per id, routed nodes.
static func _baked() -> Dictionary:
	var by_id: Dictionary = RouteTemples.rects(_json("fort_layout"))
	var rp: Dictionary = _json("route_pairs")
	var nodes: Array = rp["nodes"]
	var raw: PackedByteArray = PackedByteArray()
	raw.resize(RW * RH)
	var keep: PackedByteArray = raw.duplicate()
	for seg: Variant in _json("route_raw")["runs"]:
		for c: Variant in (seg as Dictionary)["cells"]:
			raw[int(c)] = 1
	for r: Rect2i in by_id.values():
		for z: int in range(r.position.y, r.end.y):
			for x: int in range(r.position.x, r.end.x):
				keep[z * RW + x] = 1
	var cut: Array = _json("route_trace_report")["unrouted"].map(func(u: Variant) -> String: return "%s|%s" % [u["a"], u["b"]])
	var index: Dictionary = {}
	for k: int in nodes.size():
		if String(nodes[k]["kind"]) == RouteTemples.KIND and not index.has(String(nodes[k]["key"])):
			index[String(nodes[k]["key"])] = k
	var routed: Dictionary = {}
	for p: Variant in rp["pairs"]:
		var a: int = int((p as Dictionary)["a"])
		var b: int = int((p as Dictionary)["b"])
		var oa: int = int((nodes[a] as Dictionary).get("owner", 0))
		if not (oa > 0 and oa == int((nodes[b] as Dictionary).get("owner", 0))) \
				and not cut.has(String(nodes[a]["name"]) + "|" + String(nodes[b]["name"])):
			routed.merge({a: true, b: true}, true)
	var cost: PackedFloat32Array = (load(MapData.BAKED_DIR + "route_cost.res") as Image).get_data().to_float32_array()
	return {"by_id": by_id, "nodes": nodes, "ordered": RouteTrace.order_pairs(rp["pairs"], nodes), "raw": raw,
		"keep": keep, "index": index, "routed": routed, "cost": cost}

#TP9, then TP7 and TP10 (C10, C-RB) per id; an id whose node has no routed pair counts in none and is skipped (D16).
static func _ring_case(res: Dictionary, m: Dictionary) -> void:
	var by_id: Dictionary = m["by_id"]
	var ids: Array = by_id.keys()
	ids.sort()
	var found: int = ids.filter(func(id: String) -> bool: return (m["index"] as Dictionary).has(id)).size()
	TestFixtures.check(res, "TP9 fort_layout has 11 temples with valid keeps, each with one route_pairs temple node",
		by_id.size() == TEMPLES and RouteTemples.bad_keep(by_id) == "" and found == TEMPLES,
		"%d temples, bad keep '%s', %d nodes" % [by_id.size(), RouteTemples.bad_keep(by_id), found])
	var net: RouteNetwork = RouteNetwork.load_baked()
	var bad: Array[String] = []
	var lost: Array[String] = []
	var inside: int = 0
	var none: int = 0
	for id: String in ids:
		var r: Rect2i = by_id[id]
		var i: int = (m["index"] as Dictionary).get(id, -1)
		inside += _in(m["raw"], r.grow(RouteTemples.MARGIN_CELLS), RW, RH, 1.0)
		if i >= 0 and not (m["routed"] as Dictionary).has(i):
			none += 1
			continue
		var e: int = -1 if i < 0 else RouteTemples.edge_cell(m["cost"], r, RouteTemples.toward(r, i, m["nodes"],
			m["ordered"]), RW, RH)
		var n: int = net.node_for_settlement(StringName(id)) if net != null and i >= 0 else -1
		if e < 0 or m["raw"][e] == 0: bad.append(id)
		if i >= 0 and (n < 0 or net.edges_of(n).is_empty()): lost.append(id)
	TestFixtures.check(res,
		"TP7 each routed temple node is its ring edge cell on route_raw; no route_raw cell in a keep or margin",
		bad.is_empty() and inside == 0, "%d bad (first %s), %d raw cells in keep or margin, %d without a routed pair"
		% [bad.size(), "" if bad.is_empty() else bad[0], inside, none])
	TestFixtures.check(res, "TP10 every routed temple settlement node has at least one route_network edge",
		net != null and lost.is_empty(), "route_network did not load" if net == null
		else "%d bad (first %s), %d without a routed pair" % [lost.size(), "" if lost.is_empty() else lost[0], none])

#TP8: samples via RouteShape.cell_of; manual lines are skipped (D4). On a fail report the line, never loosen the mask.
static func _sample_case(res: Dictionary, m: Dictionary) -> void:
	var lines: Array = _json("route_lines")["lines"]
	var hit: Dictionary = {}
	for li: int in lines.size():
		var pts: Array = [] if bool(lines[li].get("manual", false)) else lines[li].get("pts", [])
		for k: int in range(0, pts.size() - 1, 2):
			var j: int = RouteShape.cell_of(Vector2(float(pts[k]), float(pts[k + 1])))
			if j >= 0 and m["keep"][j] == 1: hit[li] = int(hit.get(li, 0)) + 1
	TestFixtures.check(res, "TP8 no sample of a non-manual route_lines line lies in a temple keep cell", hit.is_empty(),
		"%d samples on %d lines, first line %d" % [hit.values().reduce(func(s: int, v: int) -> int: return s + v, 0),
		hit.size(), -1 if hit.is_empty() else hit.keys()[0]])
