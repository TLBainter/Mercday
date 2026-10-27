@tool
class_name VehicleJoins extends RefCounted
#Edge walk polylines, and coach settlement joins from the last point of out to q (appended by polyline_edges):
#the deck splice, then a shortest dry path over 2 px blocks in the join box grown by GROW_PX when the straight is wet.

const GAP_BAND := 16.0
const GROW_PX := 16.0
const RW: int = MapConst.BLOCKS_X
const TOP: Vector2i = Vector2i(MapConst.BLOCKS_X - 1, MapConst.BLOCKS_Y - 1)

#Byte per 2 px block in the RouteBuild._j layout: 1 when the merged level is at or under LEVEL_WATER or river_mask is set.
static func wet_grid(lv: PackedByteArray, river: Image) -> PackedByteArray:
	var rv: PackedByteArray = SettlementGrid.bytes_of(river)
	var out: PackedByteArray = lv.duplicate()
	for j: int in lv.size():
		out[j] = 1 if lv[j] <= MapConst.LEVEL_WATER or (j < rv.size() and rv[j] != 0) else 0
	return out

#Map px polyline of an edge walk from start (any mode), curves joined end to start; junction node spikes dropped.
static func polyline_edges(net: RouteNetwork, ids: PackedInt32Array, start: int,
		wet: PackedByteArray = PackedByteArray()) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var cur: int = start
	var last: int = -1
	for eid: int in ids:
		var e: RouteEdge = net.edge(eid)
		var fwd: bool = cur == e.a
		var spike: bool = eid != last and last >= 0 and cur >= 0 and net.node(cur).kind == RouteNode.Kind.JUNCTION
		cur = e.other(cur)
		last = eid
		for k: int in (e.curve.point_count if e.curve != null else 0):
			var p: Vector3 = e.curve.get_point_position(k if fwd else e.curve.point_count - 1 - k)
			var q: Vector2 = Vector2(p.x, p.z)
			if wet.size() > 0 and k == 0 and not out.is_empty() and out[out.size() - 1].distance_to(q) > RouteBuild.JUNCTION_PX:
				join(net, out, q, wet)
			if spike and k == 1 and out.size() >= 3 and out[out.size() - 2].distance_squared_to(q) <= 1e-6:
				out.resize(out.size() - 1)
			if out.is_empty() or out[out.size() - 1].distance_squared_to(q) > 1e-6: out.append(q)
	return out

static func join(net: RouteNetwork, out: PackedVector2Array, q: Vector2, wet: PackedByteArray) -> void:
	_deck_gap(net, out, q)
	if wet.size() == RW * (TOP.y + 1) and _wet(wet, out[out.size() - 1], q):
		out.append_array(_dry(wet, out[out.size() - 1], q))

#Splices the caravan bridge decks a straight settlement join to q crosses: nearest end first, end to
#end; a deck counts when its interior (1 px in from each end) lies within GAP_BAND of the straight and its far end
#is nearer q than from is; each deck once per gap.
static func _deck_gap(net: RouteNetwork, out: PackedVector2Array, q: Vector2) -> void:
	var used: Dictionary = {}
	while true:
		var from: Vector2 = out[out.size() - 1]
		var pick: Array = [INF, null, false]
		for e: RouteEdge in net.edges:
			if e.bridge_id < 0 or not e.allows(RouteEdge.MODE_CARAVAN) or used.has(e.id) or e.curve == null: continue
			var a: Vector3 = e.curve.get_point_position(0)
			var b: Vector3 = e.curve.get_point_position(e.curve.point_count - 1)
			var w: PackedVector2Array = PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z)])
			var u: Vector2 = (w[1] - w[0]).normalized()
			var d: Vector2 = Vector2(from.distance_to(w[0]), from.distance_to(w[1]))
			if (minf(d.x, d.y) < float(pick[0]) and (w[1] if d.x <= d.y else w[0]).distance_to(q) < from.distance_to(q)
					and (w[0] + u).distance_to(Geometry2D.get_closest_point_to_segment(w[0] + u, from, q)) <= GAP_BAND
					and (w[1] - u).distance_to(Geometry2D.get_closest_point_to_segment(w[1] - u, from, q)) <= GAP_BAND):
				pick = [minf(d.x, d.y), e, d.y < d.x]
		if pick[1] == null: return
		var c: Curve3D = (pick[1] as RouteEdge).curve
		used[(pick[1] as RouteEdge).id] = true
		for k: int in c.point_count:
			var p: Vector3 = c.get_point_position(c.point_count - 1 - k if bool(pick[2]) else k)
			if out[out.size() - 1].distance_to(Vector2(p.x, p.z)) > 1e-6: out.append(Vector2(p.x, p.z))

#True when any of the max(1, int(dist)) + 1 evenly spaced samples of the map px straight a-b lies on a wet block.
static func _wet(wet: PackedByteArray, a: Vector2, b: Vector2) -> bool:
	var n: int = maxi(1, int(a.distance_to(b)))
	for k: int in n + 1:
		if wet[RouteBuild._j(MapSpace.map_to_img(a.lerp(b, float(k) / n)))] != 0: return true
	return false

#Interior map px points of the 8-neighbour Dijkstra path over dry blocks a-b, string-pulled; empty if an end is wet.
static func _dry(wet: PackedByteArray, a: Vector2, b: Vector2) -> PackedVector2Array:
	var ia: Vector2 = MapSpace.map_to_img(a); var ib: Vector2 = MapSpace.map_to_img(b)
	var lo: Vector2i = Vector2i(((ia.min(ib) - Vector2.ONE * GROW_PX) / 2.0).floor()).clamp(Vector2i.ZERO, TOP)
	var hi: Vector2i = Vector2i(((ia.max(ib) + Vector2.ONE * GROW_PX) / 2.0).floor()).clamp(Vector2i.ZERO, TOP)
	var s: int = RouteBuild._j(ia); var t: int = RouteBuild._j(ib)
	if s == t or wet[s] != 0 or wet[t] != 0: return PackedVector2Array()
	var best: Dictionary = {s: [0.0, -1]}
	var heap: RouteHeap = RouteHeap.new()
	heap.push(0.0, s)
	while not heap.is_empty():
		var u: int = heap.pop()
		var d: float = float(best[u][0])
		for k: int in 9:
			var o: Vector2 = Vector2(floori(k / 3.0) - 1, k % 3 - 1)
			var v: Vector2i = Vector2i(u % RW, floori(float(u) / RW)) + Vector2i(o)
			var vi: int = v.y * RW + v.x
			if k == 4 or v.clamp(lo, hi) != v or wet[vi] != 0 or d + o.length() >= float(best.get(vi, [INF])[0]): continue
			best[vi] = [d + o.length(), u]
			heap.push(d + o.length(), vi)
	if not best.has(t): return PackedVector2Array()
	var pts: PackedVector2Array = PackedVector2Array([b])
	var c: int = t
	while c != s:
		c = best[c][1]
		pts.append(a if c == s else MapSpace.img_to_map(Vector2(c % RW * 2 + 1, floori(float(c) / RW) * 2 + 1)))
	var out: PackedVector2Array = PackedVector2Array()
	var i: int = pts.size() - 1
	while i > 0:
		var j: int = 0
		while j < i - 1 and _wet(wet, pts[i], pts[j]): j += 1
		if j > 0: out.append(pts[j])
		i = j
	return out
