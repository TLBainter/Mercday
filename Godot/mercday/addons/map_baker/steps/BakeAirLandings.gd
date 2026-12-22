@tool
class_name BakeAirLandings extends MapBakeStep

#Air landings to Baked/air_landings.json, one set over the avoided nations MapNoFly.avoided(0), keyed "all". A mask
#cell (image px, inside PLAY_RECT inset by INSET_PX) is free when it lies in no avoided nation and its centre keeps
#MapNoFly.MARGIN_PX less TOLERANCE_PX of clearance from their border blocks, measured as
#BakeVehicleRoutes.air_clearance measures it. Landings are the free docks (MapDocks.is_dock_row rows that own a
#settle_hit texel), each at its settlement node or else at its settlement point; each carries its free
#component and whether a foot walk joins it to the main road network. The set also holds the vertices of the
#free-region contour, their visibility graph and one visibility row per landing (MapAirLandings reads and codes them).

const STAGE := 9
const HELPER_REV := 4
const OUT_KEY := "air_landings"
const INSET_PX := 24
const TOLERANCE_PX := 0.0
const CENTRE_SLACK_PX := 0.71
const CONTOUR_EPS_PX := 1.2
#Every EDGE_STRIDE-th graph edge is checked against air_clearance; every PLAIN_STRIDE-th vertex row is checked
#against a walk that samples every step without the tile boxes.
const EDGE_STRIDE := 8
const PLAIN_STRIDE := 50
const SNAP := 0.001
#Overlay grids that are not part of the walk components here; the runtime walk ground reads them from disk, so they
#are declared as inputs and a change to either bakes this step again.
const SKIP_GRIDS: Array[String] = ["settle_level", "route_level"]
const CHUNKS := 32


func _init() -> void:
	inputs = PackedStringArray(["route_network", "block_level", "block_nation", "settlements", MapDocks.HIT_KEY])
	var opt: PackedStringArray = PackedStringArray()
	for key: String in WalkGround.KEYS:
		if not inputs.has(key):
			opt.append(key)
	optional = opt
	outputs = PackedStringArray([OUT_KEY])


func run(ctx: MapBakeContext) -> bool:
	var net: RouteNetwork = ctx.get_value("route_network") as RouteNetwork
	var level: Image = ctx.get_image("block_level")
	var nat_img: Image = ctx.get_image("block_nation")
	var sl: Variant = ctx.get_value("settlements")
	var hit: Image = ctx.get_image(MapDocks.HIT_KEY)
	if net == null or level == null or nat_img == null or hit == null or not (sl is Dictionary):
		return ctx.fail("BakeAirLandings: route_network, block_level, block_nation, settle_hit or settlements missing")
	var grids: Dictionary = {}
	for key: String in WalkGround.KEYS:
		var img: Image = ctx.get_image(key)
		if img != null and img.get_size() == level.get_size() and not SKIP_GRIDS.has(key):
			grids[key] = img.get_data()
	var ground: WalkGround = WalkGround.new(grids, level.get_width(), level.get_height())
	var nat: PackedByteArray = SettlementGrid.bytes_of(nat_img)
	var settlements: Array = (sl as Dictionary).get("settlements", [])
	var t0: int = Time.get_ticks_msec()
	var snap: WalkGround = snap_ground(ground)
	if snap == null:
		RouteMeasure.reset()
		return ctx.fail("BakeAirLandings: the route measure walk ground is missing or its walkable blocks differ")
	var reach: PackedInt32Array = reach_blocks(snap)
	ctx.log("air landings: foot walk components over %d blocks in %d ms" % [reach.size() - reach.count(0),
		Time.get_ticks_msec() - t0])
	var sets: Dictionary = {}
	var key: String = MapAirLandings.SET_ALL
	var avoid: Array[int] = MapNoFly.avoided(0)
	var stats: Dictionary = {}
	var t1: int = Time.get_ticks_msec()
	var doc: Dictionary = build(net, snap, settlements, hit, nat, nat_img.get_width(), avoid, reach, stats)
	var ms: int = Time.get_ticks_msec() - t1
	ctx.log(("air landings %s: %d ms, vertices %d, docks %d, at a node %d, skipped not free %d, free components %d,"
		+ " edges %d, row entries %d, border blocks %d") % [key, ms, stats["vertices"], stats["docks"], stats["at_node"],
		stats["not_free"], stats["comps"], stats["edges"], stats["row_entries"], stats["border"]])
	if not _verify(ctx, key, doc, nat, nat_img.get_width(), avoid):
		RouteMeasure.reset()
		return false
	sets[key] = doc
	RouteMeasure.reset()
	ctx.put_json(OUT_KEY, document(sets))
	return not ctx.failed


#The air_landings document over the stored sets, keyed by set key.
static func document(sets: Dictionary) -> Dictionary:
	return {"version": 1, "margin_px": MapNoFly.MARGIN_PX, "tolerance_px": TOLERANCE_PX,
		"step_px": MapAirLandings.STEP_PX, "sets": sets}


#One stored set for the avoided nations avoid over the settlements.json rows settlements and their settle_hit image
#hit, with reach flags snapped on snap (snap_ground); stats receives the counts.
static func build(net: RouteNetwork, snap: WalkGround, settlements: Array, hit: Image, nat: PackedByteArray, w: int,
		avoid: Array[int], reach: PackedInt32Array, stats: Dictionary = {}) -> Dictionary:
	var origin: Vector2i = MapConst.PLAY_RECT.position + Vector2i(INSET_PX, INSET_PX)
	var size: Vector2i = MapConst.PLAY_RECT.size - Vector2i(INSET_PX, INSET_PX) * 2
	var border: PackedInt32Array = PackedInt32Array()
	var blocked: PackedByteArray = blocked_cells(nat, w, avoid, origin, size, border)
	var s: MapAirLandings.AirSet = MapAirLandings.mask_set(origin, size, free_runs(blocked, size))
	var cells: PackedInt32Array = contour(s)
	var xy: PackedInt32Array = PackedInt32Array()
	var vcomp: PackedInt32Array = PackedInt32Array()
	var vreach: PackedInt32Array = PackedInt32Array()
	var feet: Dictionary = foot_main(net)
	for c: int in cells:
		var cy: int = floori(c / float(size.x))
		var v: Vector2 = Vector2(s.origin) + Vector2(c % size.x + 0.5, cy + 0.5)
		xy.append_array(PackedInt32Array([c % size.x, cy]))
		s.vertices.append(v)
		vcomp.append(s.comp_at(v))
		vreach.append(reach_of(net, snap, reach, feet, v))
	s.vertex_comp = vcomp
	var graph: Array[PackedInt32Array] = _graph(s)
	var rows: Array = []
	var vis: Array[PackedInt32Array] = []
	var at: PackedVector2Array = PackedVector2Array()
	var not_free: int = 0
	var at_node: int = 0
	for i: int in settlements.size():
		var d: Dictionary = settlements[i]
		if not MapDocks.is_dock_row(d) or not MapDocks.owns(i, d, hit):
			continue
		var key: String = String(d.get("id", ""))
		var node: int = net.node_for_settlement(StringName(key))
		var raw: Vector2 = RouteShortcuts.node_img(net, node) if node >= 0 else Vector2(float(d.get("x", 0)),
			float(d.get("z", 0)))
		var p: Vector2 = Vector2(snappedf(raw.x, SNAP), snappedf(raw.y, SNAP))
		if not s.free_at(p):
			not_free += 1
			continue
		if node >= 0:
			at_node += 1
		rows.append(["dock", p.x, p.y, s.comp_at(p), reach_of(net, snap, reach, feet, p), key])
		at.append(p)
	vis.resize(at.size())
	_each(_vis_row.bind(s, at, vis), at.size())
	var edges: int = 0
	for row: PackedInt32Array in graph:
		edges += row.size()
	var entries: int = 0
	for row: PackedInt32Array in vis:
		entries += row.size()
	stats.merge({"vertices": cells.size(), "docks": rows.size(), "at_node": at_node, "not_free": not_free,
		"comps": s.comps, "edges": edges, "row_entries": entries, "border": border.size() >> 1},
		true)
	return {"avoid": avoid, "origin": [origin.x, origin.y], "size": [size.x, size.y], "mask": _pack_mask(s.runs),
		"vertices": MapAirLandings.pack(xy), "vertex_comp": MapAirLandings.pack(vcomp),
		"vertex_reach": MapAirLandings.pack(vreach), "graph": MapAirLandings.pack_rows(graph), "landings": rows,
		"rows": MapAirLandings.pack_rows(vis)}


#Mask bytes over size cells from origin (image px): 255 where a cell lies in a nation of avoid or its centre lies
#within MARGIN_PX less TOLERANCE_PX of clearance from one of their border blocks, else 0. border receives the
#border blocks as x, y pairs.
static func blocked_cells(nat: PackedByteArray, w: int, avoid: Array[int], origin: Vector2i, size: Vector2i,
		border: PackedInt32Array) -> PackedByteArray:
	var bp: int = MapConst.BLOCK_PX
	var reach_px: float = MapNoFly.MARGIN_PX - TOLERANCE_PX + bp * 0.5
	var half: int = ceili(reach_px)
	var pad: int = ceili(float(half) / bp) + 1
	var h: int = floori(nat.size() / float(maxi(w, 1)))
	var lut: PackedByteArray = PackedByteArray()
	lut.resize(256)
	for v: int in 256:
		lut[v] = 1 if avoid.has(v & MapData.NATION_MASK) else 0
	var bx0: int = floori(origin.x / float(bp))
	var by0: int = floori(origin.y / float(bp))
	var bw: int = floori(size.x / float(bp))
	var bh: int = floori(size.y / float(bp))
	var inside: PackedByteArray = PackedByteArray()
	inside.resize(bw * bh)
	for by: int in range(maxi(0, by0 - pad), mini(h, by0 + bh + pad)):
		for bx: int in range(maxi(0, bx0 - pad), mini(w, bx0 + bw + pad)):
			var j: int = by * w + bx
			if lut[nat[j]] == 0:
				continue
			if bx >= bx0 and by >= by0 and bx < bx0 + bw and by < by0 + bh:
				inside[(by - by0) * bw + bx - bx0] = 255
			var id: int = nat[j] & MapData.NATION_MASK
			var edge: bool = bx == 0 or by == 0 or bx == w - 1 or by == h - 1
			if not edge:
				edge = (nat[j - 1] & MapData.NATION_MASK) != id or (nat[j + 1] & MapData.NATION_MASK) != id \
					or (nat[j - w] & MapData.NATION_MASK) != id or (nat[j + w] & MapData.NATION_MASK) != id
			if edge:
				border.append_array(PackedInt32Array([bx, by]))
	var img: Image = Image.create_from_data(bw, bh, false, Image.FORMAT_L8, inside)
	img.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
	var side: int = half * 2
	var src: Image = Image.create(side, side, false, Image.FORMAT_L8)
	src.fill(Color.WHITE)
	var disc: Image = Image.create(side, side, false, Image.FORMAT_LA8)
	for k: int in side:
		for l: int in side:
			var dx: float = k - half + 0.5
			var dy: float = l - half + 0.5
			if dx * dx + dy * dy < reach_px * reach_px:
				disc.set_pixel(k, l, Color.WHITE)
	for i: int in range(0, border.size(), 2):
		var at: Vector2i = Vector2i(border[i] * bp + (bp >> 1) - half, border[i + 1] * bp + (bp >> 1) - half) - origin
		img.blit_rect_mask(src, disc, Rect2i(0, 0, side, side), at)
	return img.get_data()


#Free runs (x0, x1 pairs) of each row of the mask bytes.
static func free_runs(blocked: PackedByteArray, size: Vector2i) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	for y: int in size.y:
		var row: PackedInt32Array = PackedInt32Array()
		var start: int = y * size.x
		var end: int = start + size.x
		var x: int = start
		while x < end:
			var f: int = blocked.find(0, x)
			if f < 0 or f >= end:
				break
			var b: int = blocked.find(255, f)
			if b < 0 or b > end:
				b = end
			row.append_array(PackedInt32Array([f - start, b - start]))
			x = b
		out.append(row)
	return out


#Mask cells (y * width + x, ascending) of the contour vertices: the outlines of the free components and of the
#blocked components that touch no mask edge, approximated within CONTOUR_EPS_PX, each corner moved to the first
#free cell beside it.
static func contour(s: MapAirLandings.AirSet) -> PackedInt32Array:
	var full: Rect2i = Rect2i(Vector2i.ZERO, s.size)
	var fb: BitMap = BitMap.new()
	fb.create(s.size)
	var bb: BitMap = BitMap.new()
	bb.create(s.size)
	bb.set_bit_rect(full, true)
	for y: int in s.runs.size():
		var row: PackedInt32Array = s.runs[y]
		for i: int in range(0, row.size(), 2):
			fb.set_bit_rect(Rect2i(row[i], y, row[i + 1] - row[i], 1), true)
			bb.set_bit_rect(Rect2i(row[i], y, row[i + 1] - row[i], 1), false)
	var polys: Array[PackedVector2Array] = fb.opaque_to_polygons(full, CONTOUR_EPS_PX)
	for poly: PackedVector2Array in bb.opaque_to_polygons(full, CONTOUR_EPS_PX):
		var edge: bool = false
		for v: Vector2 in poly:
			edge = edge or v.x <= 0.0 or v.y <= 0.0 or v.x >= s.size.x or v.y >= s.size.y
		if not edge:
			polys.append(poly)
	var seen: Dictionary = {}
	for poly: PackedVector2Array in polys:
		for v: Vector2 in poly:
			var cx: int = roundi(v.x)
			var cy: int = roundi(v.y)
			for o: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
				var x: int = cx + o.x
				var y: int = cy + o.y
				if x >= 0 and y >= 0 and x < s.size.x and y < s.size.y and s.cells[y * s.size.x + x] != 0:
					seen[y * s.size.x + x] = true
					break
	var out: PackedInt32Array = PackedInt32Array(seen.keys())
	out.sort()
	return out


#Rows of the vertex visibility graph: for each vertex the higher vertices of its component it sees.
static func _graph(s: MapAirLandings.AirSet) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	var by_comp: Dictionary = {}
	for i: int in s.vertices.size():
		var c: int = s.vertex_comp[i]
		var part: PackedInt32Array = by_comp.get(c, PackedInt32Array())
		part.append(i)
		by_comp[c] = part
	out.resize(s.vertices.size())
	_each(_graph_row.bind(s, by_comp, out), s.vertices.size())
	return out


static func _graph_row(i: int, s: MapAirLandings.AirSet, by_comp: Dictionary, out: Array[PackedInt32Array]) -> void:
	var row: PackedInt32Array = PackedInt32Array()
	var verts: PackedVector2Array = s.vertices
	var p: Vector2 = verts[i]
	for j: int in by_comp[s.vertex_comp[i]]:
		if j > i and s.clear(p, verts[j]):
			row.append(j)
	out[i] = row


#Calls fn(i) for i in 0..count-1 on the worker pool and waits for all of them.
static func _each(fn: Callable, count: int) -> void:
	if count > 0:
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(fn, count))


static func _vis_row(i: int, s: MapAirLandings.AirSet, pts: PackedVector2Array, out: Array[PackedInt32Array]) -> void:
	out[i] = s.row_of(pts[i])


#Ids of the nodes of the largest caravan component, ascending; the lowest first id wins a tie.
static func main_nodes(net: RouteNetwork, mode: int = RouteEdge.MODE_CARAVAN) -> PackedInt32Array:
	var seen: Dictionary = {}
	var best: PackedInt32Array = PackedInt32Array()
	for n: RouteNode in net.nodes:
		if n == null or seen.has(n.id) or net.edges_of(n.id, mode).is_empty():
			continue
		var part: PackedInt32Array = PackedInt32Array([n.id])
		seen[n.id] = true
		var at: int = 0
		while at < part.size():
			var u: int = part[at]
			at += 1
			for e: RouteEdge in net.edges_of(u, mode):
				var v: int = e.b if e.a == u else e.a
				if not seen.has(v):
					seen[v] = true
					part.append(v)
		if part.size() > best.size():
			best = part
	best.sort()
	return best


#Per block the walk component of an 8-neighbour foot walk over ground (the GridWalkSearch steps: a diagonal needs
#both orthogonal cells, a step needs a finite ground.step_cost), numbered from 1 in block order; 0 off walkable ground.
static func reach_blocks(ground: WalkGround) -> PackedInt32Array:
	var w: int = ground.w
	var n: int = ground.w * ground.h
	var walk: PackedByteArray = PackedByteArray()
	walk.resize(n)
	for j: int in n:
		if ground.walkable(j):
			walk[j] = 1
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(n)
	var queue: PackedInt32Array = PackedInt32Array()
	queue.resize(n)
	var dx: PackedInt32Array = GridWalkSearch.DX
	var dy: PackedInt32Array = GridWalkSearch.DY
	var label: int = 0
	for start: int in n:
		if walk[start] == 0 or out[start] != 0:
			continue
		label += 1
		out[start] = label
		queue[0] = start
		var head: int = 0
		var tail: int = 1
		while head < tail:
			var j: int = queue[head]
			head += 1
			var x: int = j % w
			var y: int = floori(j / float(w))
			for k: int in 8:
				var nx: int = x + dx[k]
				var ny: int = y + dy[k]
				if nx < 0 or ny < 0 or nx >= w or ny >= ground.h:
					continue
				var o: int = ny * w + nx
				if out[o] != 0 or walk[o] == 0:
					continue
				if k >= 4 and (walk[y * w + nx] == 0 or walk[ny * w + x] == 0):
					continue
				if is_inf(ground.step_cost(j, o)):
					continue
				out[o] = label
				queue[tail] = o
				tail += 1
	return out


#Node ids of the largest foot component of net (RouteMeasure.FOOT_MASK edges), as keys.
static func foot_main(net: RouteNetwork) -> Dictionary:
	var out: Dictionary = {}
	for id: int in main_nodes(net, RouteMeasure.FOOT_MASK):
		out[id] = true
	return out


#1 when a foot search from the image px point p walks to one of the nearest foot nodes it tries and that node lies
#in main and its block shares the walk component of p in labels; else 0. Ends snap on ground.
static func reach_of(net: RouteNetwork, ground: WalkGround, labels: PackedInt32Array, main: Dictionary,
		p: Vector2) -> int:
	var b: Vector2i = _measure_snap(ground, p)
	if b.x < 0:
		return 0
	var own: int = labels[b.y * ground.w + b.x]
	if own == 0:
		return 0
	for id: int in _measure_feet(net, p):
		if not main.has(id):
			continue
		var q: Vector2 = RouteShortcuts.node_img(net, id)
		var nb: Vector2i = _measure_snap(ground, q)
		if nb.x >= 0 and labels[nb.y * ground.w + nb.x] == own:
			return 1
	return 0


#RouteMeasure.walk_ground() reset and rebuilt from the files on disk, or null when it is missing or its walkable
#blocks differ from those of ground. reach_of snaps on it.
static func snap_ground(ground: WalkGround) -> WalkGround:
	RouteMeasure.reset()
	var snap: WalkGround = RouteMeasure.walk_ground()
	if snap == null or snap.w != ground.w or snap.h != ground.h:
		return null
	var same: bool = true
	for j: int in snap.w * snap.h:
		if snap.walkable(j) != ground.walkable(j):
			same = false
			break
	return snap if same else null


#RouteMeasure's own block snap and nearest foot nodes, so landings join the walk where a foot measure does. Both read
#the RouteMeasure static caches: the stub grids snap_ground sets up, and the foot node list of the last net asked.
static func _measure_snap(ground: WalkGround, p: Vector2) -> Vector2i:
	return RouteMeasure._snap(ground, p)


static func _measure_feet(net: RouteNetwork, p: Vector2) -> PackedInt32Array:
	return RouteMeasure._nearest_foot_nodes(net, p)


static func _pack_mask(runs: Array[PackedInt32Array]) -> String:
	var flat: PackedInt32Array = PackedInt32Array()
	for row: PackedInt32Array in runs:
		flat.append(row.size() >> 1)
		var x: int = 0
		for i: int in range(0, row.size(), 2):
			flat.append_array(PackedInt32Array([row[i] - x, row[i + 1] - row[i]]))
			x = row[i + 1]
	return MapAirLandings.pack(flat)


#Least clearance a landing or edge keeps: the mask distance less CENTRE_SLACK_PX, as a sample point may sit up to
#half a cell diagonal off the free cell centre the mask tests.
static func least_clear() -> float:
	return MapNoFly.MARGIN_PX - TOLERANCE_PX - CENTRE_SLACK_PX


#Fails the bake when a landing or a sampled edge comes under least_clear() of clearance
#(BakeVehicleRoutes.air_clearance) or a sampled vertex row differs from the plain walk.
static func _verify(ctx: MapBakeContext, key: String, doc: Dictionary, nat: PackedByteArray, w: int,
		avoid: Array[int]) -> bool:
	var s: MapAirLandings.AirSet = MapAirLandings.decode_set(JSON.parse_string(JSON.stringify(doc)) as Dictionary)
	var least: float = least_clear()
	var t0: int = Time.get_ticks_msec()
	var spots: PackedVector2Array = PackedVector2Array()
	for l: Dictionary in s.landings:
		var m: Vector2 = MapSpace.img_to_map(l["pos"] as Vector2)
		spots.append_array(PackedVector2Array([m, m]))
	var low: float = lowest(spots, nat, w, avoid)
	var segs: PackedVector2Array = PackedVector2Array()
	var at: int = 0
	for i: int in s.vertices.size():
		for j: int in s.adj[i]:
			if j > i:
				if at % EDGE_STRIDE == 0:
					segs.append_array(PackedVector2Array([MapSpace.img_to_map(s.vertices[i]),
						MapSpace.img_to_map(s.vertices[j])]))
				at += 1
	var checked: int = segs.size() >> 1
	var low_edge: float = lowest(segs, nat, w, avoid)
	var t1: int = Time.get_ticks_msec()
	var picks: PackedInt32Array = PackedInt32Array(range(0, s.vertices.size(), PLAIN_STRIDE))
	var rows: int = picks.size()
	var counts: Array[int] = []
	counts.resize(rows)
	_each(_plain_row.bind(s, picks, counts), rows)
	var mismatch: int = 0
	for c: int in counts:
		mismatch += c
	ctx.log(("air landings %s: least clearance px landings %.2f edges %.2f (%d of %d, stride %d) in %d ms; plain walk"
		+ " rows %d stride %d mismatches %d in %d ms") % [key, low, low_edge, checked, at, EDGE_STRIDE, t1 - t0, rows,
		PLAIN_STRIDE, mismatch, Time.get_ticks_msec() - t1])
	if low < least or low_edge < least:
		return ctx.fail("BakeAirLandings: %s clearance %.2f px under %.1f" % [key, minf(low, low_edge), least])
	if mismatch > 0:
		return ctx.fail("BakeAirLandings: %s %d visibility pairs differ from the plain walk" % [key, mismatch])
	return true


#Least air_clearance over the segments of segs (point pairs, map space), in CHUNKS parallel parts; INF when empty.
static func lowest(segs: PackedVector2Array, nat: PackedByteArray, w: int, avoid: Array[int]) -> float:
	var lows: Array[float] = []
	lows.resize(CHUNKS)
	lows.fill(INF)
	_each(_lowest_part.bind(segs, nat, w, avoid, lows), CHUNKS)
	var out: float = INF
	for v: float in lows:
		out = minf(out, v)
	return out


static func _lowest_part(part: int, segs: PackedVector2Array, nat: PackedByteArray, w: int, avoid: Array[int],
		lows: Array[float]) -> void:
	var cells: Dictionary = {}
	var low: float = INF
	for k: int in range(part, segs.size() >> 1, CHUNKS):
		low = minf(low, _least(BakeVehicleRoutes.air_clearance(segs, 2 * k, 2 * k + 1, nat, w, avoid, cells)))
	lows[part] = low


static func _plain_row(k: int, s: MapAirLandings.AirSet, picks: PackedInt32Array, counts: Array[int]) -> void:
	var i: int = picks[k]
	var n: int = 0
	var verts: PackedVector2Array = s.vertices
	var row: PackedInt32Array = s.adj[i]
	for j: int in verts.size():
		if j != i and plain_clear(s, verts[i], verts[j]) != row.has(j):
			n += 1
	counts[k] = n


#Least clearance over the nations of an air_clearance result; INF when none is near.
static func _least(clr: Dictionary) -> float:
	var out: float = INF
	for id: Variant in clr:
		out = minf(out, float(clr[id][0]))
	return out


#True when every sample of the image px line a..b taken every STEP_PX lies on a free mask cell, sampled one by one.
static func plain_clear(s: MapAirLandings.AirSet, a: Vector2, b: Vector2) -> bool:
	var p: Vector2 = a - Vector2(s.origin)
	var q: Vector2 = b - Vector2(s.origin)
	var n: int = maxi(1, ceili(p.distance_to(q) / MapAirLandings.STEP_PX))
	var cells: PackedByteArray = s.cells
	var sx: int = s.size.x
	var sy: int = s.size.y
	for k: int in n + 1:
		var c: Vector2 = p.lerp(q, float(k) / n)
		var x: int = floori(c.x)
		var y: int = floori(c.y)
		if x < 0 or y < 0 or x >= sx or y >= sy or cells[y * sx + x] == 0:
			return false
	return true
