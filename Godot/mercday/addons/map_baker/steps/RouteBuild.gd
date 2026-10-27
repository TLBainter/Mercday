@tool
class_name RouteBuild extends MapBakeStep
const STAGE := 5
const HELPER_REV := 8
const END_BRIDGE_PX: float = 12.0
const JUNCTION_PX: float = 4.0
const TOWN_CELLS: int = 2
const MARIDA_KEY := "poi_marida_station"
const BUCKET_PX: float = 16.0
const BUSY: int = -2
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y

var _nodes: Array[RouteNode] = []
var _node_pt: PackedVector2Array = PackedVector2Array()
var _lines: Array[PackedVector2Array] = []
var _splits: Array[Array] = []
var _end: PackedInt32Array = PackedInt32Array()
var _buckets: Dictionary = {}
var _rows: Array = []
var _row_node: PackedInt32Array = PackedInt32Array()
var _owner_node: Dictionary = {}
var _bpts: Array[PackedVector2Array] = []
var _deck: PackedFloat32Array = PackedFloat32Array()
var _lv: PackedByteArray
var _g: Array[PackedByteArray] = []
var _grp: PackedByteArray

func _init() -> void:
	inputs = PackedStringArray(["route_lines", "bridge_list", "settlements", "labels", "block_level", "settle_level",
		"route_level", "block_nation", "occupancy", "settle_owner", "bridge_occ", BakeCellColor.LAND_KEY,
		BakePalette.LAND_KEY, "rail_aligned", "station_list"])
	outputs = PackedStringArray(["route_network"])
func run(ctx: MapBakeContext) -> bool:
	var rl: Variant = ctx.get_value("route_lines")
	var bl: Variant = ctx.get_value("bridge_list")
	var sets: Variant = ctx.get_value("settlements")
	var rail_in: Array = [ctx.get_value("rail_aligned"), ctx.get_value("station_list")]
	var labels: MapLabelSet = ctx.get_value("labels") as MapLabelSet
	var marida: int = labels.keys.find(MARIDA_KEY) if labels != null else -1
	var imgs: Array = ["block_nation", "occupancy", "settle_owner", "bridge_occ"].map(
		func(k: String) -> Image: return ctx.get_image(k))
	_lv = RouteLand.levels(ctx, true)
	_grp = RouteLand.groups(RouteLand.land_index(ctx), RouteLand.class_names(ctx))
	if ctx.failed or not (rl is Dictionary and bl is Dictionary and sets is Dictionary) or marida < 0 or imgs.has(null) \
			or _lv.size() != RW * RH or _grp.size() != RW * RH or not (rail_in[0] is Array and rail_in[1] is Dictionary):
		return ctx.fail("RouteBuild: an input or the %s label is missing, or a grid is not %dx%d" % [MARIDA_KEY, RW, RH])
	_g.assign(imgs.map(func(im: Image) -> PackedByteArray: return SettlementGrid.bytes_of(im)))
	var bridges: Array = (bl as Dictionary).get("bridges", [])
	_bpts.assign(bridges.map(func(b: Variant) -> PackedVector2Array: return RouteRail.flat_pts((b as Dictionary)["pts"])))
	_deck = PackedFloat32Array(bridges.map(func(b: Variant) -> float: return float((b as Dictionary)["deck_y"])))
	_nodes.clear()
	_node_pt.clear()
	_add_rows((sets as Dictionary).get("settlements", []))
	_add_node(RouteNode.Kind.STATION, Vector2(labels.pos[marida].x, labels.pos[marida].z), NAN, StringName(MARIDA_KEY), -1)
	for i: int in bridges.size() * 2:
		var e: Array = (bridges[i >> 1] as Dictionary)["a" if (i & 1) == 0 else "b"]
		_add_node(RouteNode.Kind.BRIDGE, Vector2(float(e[0]), float(e[1])), _deck[i >> 1], &"", i >> 1)
	_load_lines((rl as Dictionary).get("lines", []))
	for e: int in _end.size(): _resolve(e)
	_snap_rows()
	var edges: Array[RouteEdge] = []
	for li: int in _lines.size():
		_cross(li)
		_piece_edges(li, edges)
	var base: int = _rows.size() + 1
	for i: int in bridges.size(): _add_edge(edges, base + 2 * i, base + 2 * i + 1, _drape(_bpts[i], 0.0, INF, _deck[i]), i)
	var rail: Dictionary = RouteRail.edges(rail_in[0], (rail_in[1] as Dictionary).get("stations", []))
	if rail["error"] != "": return ctx.fail("RouteBuild: " + String(rail["error"]))
	var stn: Array = _nodes.map(
		func(n: RouteNode) -> String: return str(n.settlement_key) if n.kind == RouteNode.Kind.STATION else "")
	for sp: Dictionary in rail["specs"]:
		if not (sp["a"] in stn and sp["b"] in stn): return ctx.fail("RouteBuild: no STATION node for %s or %s" % [sp["a"], sp["b"]])
		_add_edge(edges, stn.find(sp["a"]), stn.find(sp["b"]), _drape(sp["pts"], 0.0, INF, NAN), -1, RouteEdge.MODE_TRAIN)
	var net: RouteNetwork = RouteNetwork.new()
	net.nodes = _nodes.duplicate()
	net.edges = edges
	ctx.put_resource("route_network", net)
	ctx.log("route nodes %d edges %d junctions %d bridges %d train %d" % [_nodes.size(), edges.size(),
		_nodes.size() - base - 2 * bridges.size(), bridges.size(), (rail["specs"] as Array).size()])
	return not ctx.failed
static func xz_len(pts: PackedVector3Array) -> float:
	var total: float = 0.0
	for i: int in range(1, pts.size()):
		total += Vector2(pts[i].x, pts[i].z).distance_to(Vector2(pts[i - 1].x, pts[i - 1].z))
	return total
func _add_rows(rows: Array) -> void:
	_rows = rows
	_row_node.resize(rows.size())
	_owner_node.clear()
	for i: int in rows.size():
		var row: Dictionary = rows[i]
		var p: Vector2 = Vector2(float(row.get("label_x", 0)), float(row.get("label_z", 0)))
		var kind: int = RouteNode.Kind.STATION if String(row.get("kind", "")) == "station" else RouteNode.Kind.SETTLEMENT
		_add_node(kind, p, NAN, StringName(String(row.get("id", ""))), -1)
		_row_node[i] = i
		for j: int in range(i - 1, -1, -1): _row_node[i] = _row_node[j] if _touch(rows[j], row) else _row_node[i]
		if int(row.get("owner", 0)) != 0: _owner_node.get_or_add(int(row.get("owner", 0)), _row_node[i])
static func _touch(u: Dictionary, w: Dictionary) -> bool:
	var a: Array = u.get("rect", []) + w.get("rect", [])
	return a.size() == 8 and String(u.get("name", "")) == String(w.get("name", "")) and float(a[0]) <= float(a[6]) \
		and float(a[4]) <= float(a[2]) and float(a[1]) <= float(a[7]) and float(a[5]) <= float(a[3])
#A row node whose label lies outside its rect moves onto its resolved line end nearest the label.
func _snap_rows() -> void:
	for i: int in _rows.size():
		var r: PackedFloat32Array = PackedFloat32Array((_rows[i] as Dictionary).get("rect", []))
		if _row_node[i] != i or r.size() < 4 or _node_pt[i].clamp(Vector2(r[0], r[1]), Vector2(r[2], r[3])) == _node_pt[i]:
			continue
		var p: Vector2 = Vector2.INF
		for e: int in _end.size():
			var q: Vector2 = _lines[e >> 1][0] if (e & 1) == 0 else _lines[e >> 1][_lines[e >> 1].size() - 1]
			p = q if _end[e] == i and _node_pt[i].distance_to(q) < _node_pt[i].distance_to(p) else p
		if p == Vector2.INF: continue
		_node_pt[i] = p
		_nodes[i].pos = MapSpace.img_to_world(p, _y(p))
		_nodes[i].nation = _g[0][_j(p)] & 0x7F
func _load_lines(lines: Array) -> void:
	_lines.clear()
	_splits.clear()
	_buckets.clear()
	_end.clear()
	for ln: Variant in lines:
		var pts: PackedVector2Array = RouteRail.flat_pts((ln as Dictionary).get("pts", []))
		if pts.size() < 2 or _cum(pts)[pts.size() - 1] <= 1e-6: continue
		_lines.append(pts)
		_splits.append([])
		for s: int in 2:
			var bi: int = int((ln as Dictionary).get("bridge_b" if s == 1 else "bridge_a", -1)) * 2 + _rows.size() + 1
			_end.append(_near_node(pts[0 if s == 0 else pts.size() - 1], END_BRIDGE_PX, bi, bi + 2) if bi > _rows.size() else -1)
		for k: int in pts.size() - 1:
			for q: Vector2 in [pts[k], pts[k + 1]]:
				var key: Vector2i = Vector2i(floori(q.x / BUCKET_PX), floori(q.y / BUCKET_PX))
				(_buckets.get_or_add(key, []) as Array).append(((_lines.size() - 1) << 20) | k)
#Own bridge_a/b end (preset in _load_lines), then temple ring rect, town rect or streets, bridge end, node, line, free.
func _resolve(e: int) -> int:
	if _end[e] != -1: return _end[e]
	_end[e] = BUSY
	var p: Vector2 = _lines[e >> 1][0] if (e & 1) == 0 else _lines[e >> 1][_lines[e >> 1].size() - 1]
	var n: int = _temple(p)
	n = n if n >= 0 else _town(p)
	n = n if n >= 0 else _near_node(p, END_BRIDGE_PX, _rows.size() + 1, _rows.size() + 1 + 2 * _deck.size())
	n = n if n >= 0 else _near_node(p, JUNCTION_PX, 0, _nodes.size())
	n = n if n >= 0 else _on_line(e >> 1, p)
	_end[e] = n if n >= 0 else _add_node(RouteNode.Kind.JUNCTION, p, NAN, &"", -1)
	return _end[e]
#Row node of the temple whose rect grown by (MARGIN_CELLS + 1) * 2 + 1 px holds p (ring ends), else -1.
func _temple(p: Vector2) -> int:
	var g: float = float((RouteTemples.MARGIN_CELLS + 1) * 2 + 1)
	for i: int in _rows.size():
		var row: Dictionary = _rows[i]
		var r: Array = row.get("rect", [])
		if String(row.get("kind", "")) == RouteTemples.KIND and r.size() >= 4 and p.x >= float(r[0]) - g \
				and p.x <= float(r[2]) + g and p.y >= float(r[1]) - g and p.y <= float(r[3]) + g:
			return _row_node[i]
	return -1
#Town row node: the containing rect with the nearest label (ties keep the lower row), else streets.
func _town(p: Vector2, rect_only: bool = false) -> int:
	var hit: int = -1
	for i: int in _rows.size():
		var r: Array = (_rows[i] as Dictionary).get("rect", [])
		if r.size() >= 4 and p.x >= float(r[0]) and p.x <= float(r[2]) and p.y >= float(r[1]) and p.y <= float(r[3]) \
				and (hit < 0 or p.distance_squared_to(_node_pt[i]) < p.distance_squared_to(_node_pt[hit])): hit = i
	if hit >= 0 or rect_only: return _row_node[hit] if hit >= 0 else -1
	var best: int = -1
	var best_d: int = 2 * TOWN_CELLS * TOWN_CELLS + 1
	for dz: int in range(-TOWN_CELLS, TOWN_CELLS + 1):
		for dx: int in range(-TOWN_CELLS, TOWN_CELLS + 1):
			var j: int = _j(p + Vector2(dx * 2, dz * 2))
			if dx * dx + dz * dz < best_d and _g[1][j] == SettlementGrid.OCC_STREET and _owner_node.has(int(_g[2][j])):
				best_d = dx * dx + dz * dz
				best = int(_owner_node[int(_g[2][j])])
	return best
func _near_node(p: Vector2, r: float, from: int, to: int) -> int:
	var best: int = -1
	for i: int in range(from, mini(to, _nodes.size())):
		if p.distance_to(_node_pt[i]) <= r and (best < 0 or p.distance_to(_node_pt[i]) < p.distance_to(_node_pt[best])):
			best = i
	return best
func _on_line(own: int, p: Vector2) -> int:
	var hit: Array = []
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			for code: int in _buckets.get(Vector2i(floori(p.x / BUCKET_PX) + dx, floori(p.y / BUCKET_PX) + dz), []):
				var li: int = code >> 20
				var k: int = code & 0xFFFFF
				var foot: Vector2 = Geometry2D.get_closest_point_to_segment(p, _lines[li][k], _lines[li][k + 1])
				if li != own and p.distance_to(foot) <= JUNCTION_PX and (hit.is_empty() or p.distance_to(foot) < hit[0]):
					hit = [p.distance_to(foot), li, k, foot]
	if hit.is_empty(): return -1
	var tl: PackedVector2Array = _lines[int(hit[1])]
	var q: Vector2 = hit[3]
	if minf(q.distance_to(tl[0]), q.distance_to(tl[tl.size() - 1])) <= JUNCTION_PX:
		var te: int = int(hit[1]) * 2 + (0 if q.distance_to(tl[0]) <= q.distance_to(tl[tl.size() - 1]) else 1)
		return -1 if _end[te] == BUSY else _resolve(te)
	var n: int = _add_node(RouteNode.Kind.JUNCTION, q, NAN, &"", -1)
	_splits[int(hit[1])].append([_cum(tl)[int(hit[2])] + tl[int(hit[2])].distance_to(q), n])
	return n
func _cross(li: int) -> void:
	var pts: PackedVector2Array = _lines[li]
	var cum: PackedFloat64Array = _cum(pts)
	var hit: Dictionary = {}
	for k: int in range(1, pts.size() - 1):
		var n: int = _town(pts[k], true) if minf(cum[k], cum[cum.size() - 1] - cum[k]) > JUNCTION_PX else -1
		if n >= 0 and String((_rows[n] as Dictionary).get("kind", "")) in ["city", "capital"] and n not in [_end[li * 2],
				_end[li * 2 + 1]] and (not hit.has(n) or pts[k].distance_to(_node_pt[n]) < pts[hit[n]].distance_to(_node_pt[n])):
			hit[n] = k
	for n: int in hit: _splits[li].append([cum[int(hit[n])], n])
func _piece_edges(li: int, edges: Array[RouteEdge]) -> void:
	var cuts: Array = _splits[li].duplicate()
	cuts.sort_custom(func(u: Array, w: Array) -> bool: return float(u[0]) < float(w[0]))
	cuts = [[0.0, _end[li * 2]]] + cuts + [[INF, _end[li * 2 + 1]]]
	for i: int in cuts.size() - 1:
		var pts: PackedVector3Array = _drape(_lines[li], float(cuts[i][0]), float(cuts[i + 1][0]), NAN)
		for side: int in 2:
			var n: RouteNode = _nodes[int(cuts[i + side][1])]
			var v: Vector3 = pts[side * (pts.size() - 1)]
			if n.kind in [RouteNode.Kind.JUNCTION, RouteNode.Kind.BRIDGE]:
				var np: Vector2 = _node_pt[n.id]
				var d: float = np.distance_to(Vector2(v.x, v.z))
				if d > JUNCTION_PX or pts.size() < 2: pts.insert(side * pts.size(), Vector3(np.x, n.pos.y, np.y))
				else: pts[side * (pts.size() - 1)] = Vector3(np.x, n.pos.y, np.y)
				var adj: int = side * (pts.size() - 3) + 1
				if pts.size() > 2 and np.distance_to(Vector2(pts[adj].x, pts[adj].z)) <= 1e-2: pts.remove_at(adj)
		if int(cuts[i][1]) != int(cuts[i + 1][1]) or _nodes[int(cuts[i][1])].kind == RouteNode.Kind.JUNCTION:
			_add_edge(edges, int(cuts[i][1]), int(cuts[i + 1][1]), pts, -1)
func _add_edge(edges: Array[RouteEdge], na: int, nb: int, pts: PackedVector3Array, bridge: int,
		mode: int = RouteEdge.MODE_FOOT | RouteEdge.MODE_CARAVAN) -> void:
	var e: RouteEdge = RouteEdge.new()
	e.curve = Curve3D.new()
	e.curve.bake_interval = 1.0
	var count: Array = range(RouteLand.GROUPS + 1).map(func(_i: int) -> int: return 0)
	for v: Vector3 in pts:
		e.curve.add_point(MapSpace.img_to_world(Vector2(v.x, v.z), v.y))
		count[mini(_grp[_j(Vector2(v.x, v.z))], RouteLand.GROUPS)] += 1
	e.id = edges.size()
	e.a = na
	e.b = nb
	e.mode_mask = mode
	e.length_km = MapConst.km(xz_len(pts))
	e.bridge_id = bridge
	e.nation = _g[0][_j(Vector2(pts[pts.size() >> 1].x, pts[pts.size() >> 1].z))] & 0x7F
	count.resize(RouteLand.GROUPS)
	e.surface = -1 if bridge >= 0 or mode == RouteEdge.MODE_TRAIN or int(count.max()) == 0 else count.find(count.max())
	for nd: int in ([na] if na == nb else [na, nb]):
		_nodes[nd].edge_ids.append(e.id)
	edges.append(e)
func _add_node(kind: int, p: Vector2, y: float, key: StringName, bridge: int) -> int:
	var n: RouteNode = RouteNode.new()
	n.id = _nodes.size()
	n.kind = kind
	n.pos = MapSpace.img_to_world(p, _y(p) if is_nan(y) else y)
	n.settlement_key = key
	n.nation = _g[0][_j(p)] & 0x7F
	n.bridge_id = bridge
	_nodes.append(n)
	_node_pt.append(p)
	return n.id
func _y(p: Vector2) -> float:
	var base: int = _rows.size() + 1
	return MapSpace.level_to_y(_lv[_j(p)]) if _g[3][_j(p)] != 1 or _nodes.size() < base + 2 * _deck.size() \
		or _deck.is_empty() else _deck[(_near_node(p, INF, base, base + 2 * _deck.size()) - base) >> 1]
func _drape(pts: PackedVector2Array, s0: float, s1: float, deck: float) -> PackedVector3Array:
	var cum: PackedFloat64Array = _cum(pts)
	var stop: float = minf(s1, cum[cum.size() - 1])
	var out: PackedVector3Array = PackedVector3Array()
	while s0 < stop + MapConst.CURVE_BAKE_INTERVAL - 1e-4:
		var k: int = clampi(cum.bsearch(minf(s0, stop), false) - 1, 0, pts.size() - 2)
		var q: Vector2 = pts[k].lerp(pts[k + 1], clampf((minf(s0, stop) - cum[k]) / maxf(cum[k + 1] - cum[k], 1e-9), 0.0, 1.0))
		out.append(Vector3(q.x, _y(q) if is_nan(deck) else deck, q.y))
		s0 += MapConst.CURVE_BAKE_INTERVAL
	return out
static func _cum(pts: PackedVector2Array) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array([0.0])
	for i: int in range(1, pts.size()):
		out.append(out[i - 1] + pts[i].distance_to(pts[i - 1]))
	return out
static func _j(p: Vector2) -> int:
	return clampi(floori(p.y / 2.0), 0, RH - 1) * RW + clampi(floori(p.x / 2.0), 0, RW - 1)
