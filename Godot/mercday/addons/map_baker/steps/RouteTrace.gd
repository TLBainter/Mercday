@tool
class_name RouteTrace extends MapBakeStep

#Routes every pair over route_cost, then bridge links, orphan towns, detours, prune and runs (R1 rules 15-25).

const STAGE := 5
const HELPER_REV := 3
const CORRIDOR_CELLS: int = 5
const NATIONS_KEY := "src/map-nations.json"
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const MANUAL_SNAP_CELLS: int = RouteNodes.MANUAL_SNAP_PX >> 1

func _init() -> void:
	step_name = &"RouteTrace"
	stage = STAGE
	inputs = PackedStringArray(["route_pairs", "route_cost", "block_level", "settle_level", "occupancy", "settle_owner",
		"settlements", "bridge_list", "block_nation", "river_mask", NATIONS_KEY, "fort_layout"])
	outputs = PackedStringArray(["route_raw", "route_trace_report"])

func run(ctx: MapBakeContext) -> bool:
	var t0: int = Time.get_ticks_msec()
	var rp: Variant = ctx.get_value("route_pairs")
	var sets: Variant = ctx.get_value("settlements")
	var blist: Variant = ctx.get_value("bridge_list")
	var cimg: Image = ctx.get_image("route_cost")
	if not (rp is Dictionary) or not (sets is Dictionary) or not (blist is Dictionary) or cimg == null \
			or cimg.get_size() != Vector2i(RW, RH):
		return ctx.fail("RouteTrace: route_pairs, settlements, bridge_list or route_cost missing or of the wrong size")
	var fl: Variant = ctx.get_value("fort_layout")
	if not (fl is Dictionary):
		return ctx.fail("RouteTrace: fort_layout missing")
	var temples: Dictionary = RouteTemples.rects(fl)
	var bad_id: String = RouteTemples.bad_keep(temples)
	if not bad_id.is_empty():
		return ctx.fail("RouteTrace: temple %s has no keep rect" % bad_id)
	var t: Dictionary = _state(ctx, cimg.get_data().to_float32_array(), (blist as Dictionary).get("bridges", []))
	t.merge({"temples": temples, "temple_fallback": [], "temple_n": 0}, true)
	var nodes: Array = (rp as Dictionary).get("nodes", [])
	var raw_pairs: Array = (rp as Dictionary).get("pairs", [])
	var rows: Array = (sets as Dictionary).get("settlements", [])
	var pairs: Array = order_pairs(raw_pairs, nodes)
	_nodes(t, nodes, pairs, rows, (rp as Dictionary).get("no_auto_owners", []))
	var fallback: Array = t["temple_fallback"]
	for id: String in fallback:
		ctx.log("RouteTrace: temple %s has no edge cell" % id)
	ctx.log("RouteTrace: temples %d edge %d fallback %d" % [int(t["temple_n"]), int(t["temple_n"]) - fallback.size(),
		fallback.size()])
	var skipped: int = 0
	var unrouted: Array = []
	for p: Dictionary in pairs:
		var path: PackedInt32Array = route_pair(t, p)
		var na: String = String((nodes[int(p["a"])] as Dictionary)["name"])
		var nb: String = String((nodes[int(p["b"])] as Dictionary)["name"])
		if bool(t["skip"]):
			skipped += 1
			continue
		if path.is_empty():
			if not bool(p.get("auto", false)):
				return ctx.fail("RouteTrace: authored route %d (%s to %s) has no path" % [int(p.get("route", -1)), na, nb])
			unrouted.append({"a": na, "b": nb, "auto": true})
			continue
		if bool(p.get("manual", false)):
			t["anchors"][path[0]] = 1
			t["anchors"][path[path.size() - 1]] = 1
		RouteLinks.add_run(t, path, int(p["index"]))
	var links: int = RouteLinks.unused_bridges(t)
	var orphans: int = RouteLinks.orphans(t)
	var detours: int = RouteLinks.detours(t)
	RouteThin.prune(t)
	var runs: Array[Dictionary] = RouteThin.runs(t)
	ctx.put_json("route_raw", {"version": 1, "runs": runs})
	var n: int = pairs.size() - skipped
	var routed: int = n - unrouted.size()
	for own: int in t["orphan_fail"] as Array:
		var row: Array = rows.filter(func(r: Variant) -> bool: return r is Dictionary and (r as Dictionary).get("owner") == own)
		unrouted.append({"a": String(row[0]["name"]) if not row.is_empty() else str(own), "b": "(orphan)", "auto": true})
	var ms: int = Time.get_ticks_msec() - t0
	ctx.put_json("route_trace_report", {"version": 1, "pairs": n, "routed": routed, "unrouted": unrouted,
		"squeezed": t["sq_n"], "links": links, "orphans": orphans, "detours": detours, "runs": runs.size(), "ms": ms})
	ctx.log("trace routed %d of %d unrouted %d squeezed %d links %d orphans %d detours %d ms %d" % [routed, n,
		unrouted.size(), t["sq_n"], links, orphans, detours, ms])
	return not ctx.failed

#Copies with "index" (position in route_pairs): manual last, then chord px ascending, then names, then index.
static func order_pairs(pairs: Array, nodes: Array) -> Array:
	var out: Array = []
	for i: int in pairs.size():
		var p: Dictionary = (pairs[i] as Dictionary).duplicate()
		p["index"] = i
		out.append(p)
	out.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return _before(p, q, nodes))
	return out

#Cell path for pair p (sources first), or empty; sets T.skip (same town) and counts squeeze hits in T.sq_n.
static func route_pair(t: Dictionary, p: Dictionary) -> PackedInt32Array:
	t["skip"] = false
	var a: int = int(p["a"])
	var b: int = int(p["b"])
	var nodes: Array = t["nodes"]
	var own_a: int = int((nodes[a] as Dictionary).get("owner", 0))
	if own_a > 0 and own_a == int((nodes[b] as Dictionary).get("owner", 0)):
		t["skip"] = true
		return PackedInt32Array()
	var ta: int = _town(t, nodes[a])
	var tb: int = _town(t, nodes[b])
	var ca: int = _end_cell(t, a)
	var cb: int = _end_cell(t, b)
	if ca < 0 or cb < 0:
		return PackedInt32Array()
	var towns: Dictionary = t["towns"]
	var src: PackedInt32Array = towns[ta] if ta > 0 else PackedInt32Array([ca])
	var gm: PackedByteArray = (t["gm"] as PackedByteArray) if tb > 0 else PackedByteArray()
	if tb > 0:
		for j: int in towns[tb] as PackedInt32Array:
			gm[j] = 1
	var search: RouteSearch = t["search"]
	var path: PackedInt32Array = PackedInt32Array()
	if bool(p.get("manual", false)) and ta == 0 and tb == 0:
		path = search.find(src, cb, gm, t["used"], -1, _corridor(ca, cb))
	if path.is_empty():
		path = search.find(src, cb, gm, t["used"])
	if path.is_empty():
		path = _squeeze_search(t).find(src, cb, gm, t["used"])
		t["sq_n"] = int(t["sq_n"]) + (0 if path.is_empty() else 1)
	if tb > 0:
		gm.fill(0)
	return path

static func _state(ctx: MapBakeContext, cost: PackedFloat32Array, bridges: Array) -> Dictionary:
	var n: int = RW * RH
	var levels: PackedByteArray = RouteLand.levels(ctx, false)
	var terr: PackedByteArray = RouteGrid.terrace(levels)
	var occ: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("occupancy"))
	var owner: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("settle_owner"))
	var edges: PackedInt32Array = RouteGrid.bridge_edges(bridges, cost)
	var search: RouteSearch = RouteSearch.new(cost, terr, RW, RH)
	search.set_bridges(edges)
	var used: PackedByteArray = PackedByteArray()
	used.resize(n)
	var net: PackedByteArray = used.duplicate()
	var streets: PackedByteArray = used.duplicate()
	var keys: PackedInt64Array = PackedInt64Array()
	for j: int in n:
		if occ[j] == SettlementGrid.OCC_STREET:
			net[j] = 1
			streets[j] = 1 if owner[j] != 0 else 0
			if owner[j] != 0 and cost[j] < RouteSearch.BLOCKED:
				keys.append(owner[j] * n + j)
	keys.sort()
	var towns: Dictionary = {}
	var cur: PackedInt32Array = PackedInt32Array()
	for i: int in keys.size():
		cur.append(keys[i] % n)
		if i == keys.size() - 1 or floori(keys[i + 1] / float(n)) != floori(keys[i] / float(n)):
			towns[floori(keys[i] / float(n))] = cur
			cur = PackedInt32Array()
	var nd: PackedInt32Array = PackedInt32Array()
	nd.resize(n)
	nd.fill(-1)
	return {"cost": cost, "terr": terr, "occ": occ, "owner": owner, "used": used, "search": search, "edges": edges,
		"bridges": bridges, "towns": towns, "nodes": [], "node_cell": PackedInt32Array(), "pieces": [],
		"anchors": used.duplicate(), "no_auto": PackedInt32Array(), "net": net, "streets": streets,
		"mask": used.duplicate(), "gm": used.duplicate(), "bridge_used": used.slice(0, bridges.size()), "nd": nd, "orphan_fail": [],
		"levels": levels, "nat": SettlementGrid.bytes_of(ctx.get_image("block_nation")), "skip": false,
		"river": SettlementGrid.bytes_of(ctx.get_image("river_mask")), "bad": BakeBridges.bad_nation(ctx.get_value(NATIONS_KEY)),
		"sq_n": 0}

#Snaps every node (towns, and pois inside a settlement rect such as Marida, prefer its streets); counts pair uses.
#Temples take their ring edge cell (RouteTemples), else the snap.
static func _nodes(t: Dictionary, nodes: Array, pairs: Array, rows: Array, owners: Array) -> void:
	var towns: Dictionary = t["towns"]
	var cells: PackedInt32Array = PackedInt32Array()
	var uses: PackedInt32Array = PackedInt32Array()
	uses.resize(nodes.size())
	var no_auto: PackedInt32Array = PackedInt32Array(owners)
	for nd: Dictionary in nodes:
		var x: int = int(nd["x"])
		var z: int = int(nd["z"])
		var own: int = int(nd.get("owner", 0))
		if own == 0 and String(nd.get("kind", "")) != "point":
			for r: Variant in rows:
				var rect: Array = (r as Dictionary).get("rect", []) if r is Dictionary else []
				if rect.size() >= 4 and x >= int(rect[0]) and z >= int(rect[1]) and x <= int(rect[2]) and z <= int(rect[3]):
					own = int((r as Dictionary).get("owner", 0))
					break
		var c: int = -1
		if String(nd.get("kind", "")) == RouteTemples.KIND:
			var kr: Rect2i = (t["temples"] as Dictionary).get(String(nd.get("key", "")), Rect2i())
			c = RouteTemples.edge_cell(t["cost"], kr, RouteTemples.toward(kr, cells.size(), nodes, pairs), RW, RH)
			t["temple_n"] = int(t["temple_n"]) + 1
			if c < 0:
				(t["temple_fallback"] as Array).append(String(nd.get("key", "")))
		cells.append(c if c >= 0 else RouteNodes.snap(t["cost"], x, z, towns.get(own, PackedInt32Array())))
		if bool(nd.get("no_auto", false)) and int(nd.get("owner", 0)) > 0 and not no_auto.has(int(nd["owner"])):
			no_auto.append(int(nd["owner"]))
	for p: Variant in pairs:
		for side: String in ["a", "b"]:
			uses[int((p as Dictionary)[side])] += 1
	t.merge({"nodes": nodes, "node_cell": cells, "uses": uses, "no_auto": no_auto}, true)

#Node cell; an "@" end used by one pair moves to the nearest passable trail or street cell around its raw point.
static func _end_cell(t: Dictionary, i: int) -> int:
	var c: int = (t["node_cell"] as PackedInt32Array)[i]
	if c < 0 or (t["uses"] as PackedInt32Array)[i] != 1 or not String((t["nodes"][i] as Dictionary)["name"]).begins_with("@"):
		return c
	var x: int = int((t["nodes"][i] as Dictionary)["x"]) >> 1
	var z: int = int((t["nodes"][i] as Dictionary)["z"]) >> 1
	var best: int = c
	var bd: int = 1 << 30
	for dz: int in range(-MANUAL_SNAP_CELLS, MANUAL_SNAP_CELLS + 1):
		for dx: int in range(-MANUAL_SNAP_CELLS, MANUAL_SNAP_CELLS + 1):
			var k: int = (z + dz) * RW + x + dx
			if x + dx < 0 or z + dz < 0 or x + dx >= RW or z + dz >= RH or dx * dx + dz * dz >= bd:
				continue
			if (t["net"] as PackedByteArray)[k] != 0 and (t["cost"] as PackedFloat32Array)[k] < RouteSearch.BLOCKED:
				bd = dx * dx + dz * dz
				best = k
	t["node_cell"][i] = best
	return best

#Owner whose street cells stand for node nd (town kind with streets), else 0.
static func _town(t: Dictionary, nd: Dictionary) -> int:
	var own: int = int(nd.get("owner", 0))
	return own if String(nd.get("kind", "")) == "town" and (t["towns"] as Dictionary).has(own) else 0

#Mask of cells within CORRIDOR_CELLS (Euclidean) of the clamped segment a to b (MC:716-717).
static func _corridor(a: int, b: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(RW * RH)
	var pa: Vector2 = Vector2(a % RW, floori(a / float(RW)))
	var pb: Vector2 = Vector2(b % RW, floori(b / float(RW)))
	for zz: int in range(maxi(0, int(minf(pa.y, pb.y)) - CORRIDOR_CELLS), mini(RH, int(maxf(pa.y, pb.y)) + CORRIDOR_CELLS + 1)):
		for xx: int in range(maxi(0, int(minf(pa.x, pb.x)) - CORRIDOR_CELLS), mini(RW, int(maxf(pa.x, pb.x)) + CORRIDOR_CELLS + 1)):
			var p: Vector2 = Vector2(xx, zz)
			out[zz * RW + xx] = 1 if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pa, pb)) <= CORRIDOR_CELLS else 0
	return out

#Search over RouteGrid.squeeze cost, built on first use.
static func _squeeze_search(t: Dictionary) -> RouteSearch:
	if not t.has("sq"):
		var sq: PackedFloat32Array = RouteGrid.squeeze(t["cost"], t["levels"], t["nat"], t["river"], t["occ"],
			int(t["bad"]))
		RouteTemples.block(sq, (t.get("temples", {}) as Dictionary).values(), RW, RH)
		var s: RouteSearch = RouteSearch.new(sq, t["terr"], RW, RH)
		s.set_bridges(t["edges"])
		t["sq"] = s
	return t["sq"]

static func _before(p: Dictionary, q: Dictionary, nodes: Array) -> bool:
	if bool(p.get("manual", false)) != bool(q.get("manual", false)):
		return bool(q.get("manual", false))
	var kp: Array = _key(p, nodes)
	var kq: Array = _key(q, nodes)
	if kp[0] != kq[0]:
		return float(kp[0]) < float(kq[0])
	return String(kp[1]) < String(kq[1]) if kp[1] != kq[1] else int(p["index"]) < int(q["index"])

static func _key(p: Dictionary, nodes: Array) -> Array:
	var a: Dictionary = nodes[int(p["a"])]
	var b: Dictionary = nodes[int(p["b"])]
	return [Vector2(float(a["x"]), float(a["z"])).distance_squared_to(Vector2(float(b["x"]), float(b["z"]))),
		String(a["name"]) + "\n" + String(b["name"])]
