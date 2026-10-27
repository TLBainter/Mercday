@tool
class_name RouteTemples extends RefCounted
#Temple keeps from fort_layout: the blocked keep plus margin in route_cost and the ring edge cell a temple node takes.

const KIND: String = "temple"
const MARGIN_CELLS: int = 1
const SOUTH_PX: float = 4096.0


#Element id to keep Rect2i (cells) for every temple in element order; a malformed keep maps to Rect2i().
static func rects(layout: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (layout is Dictionary) or not ((layout as Dictionary).get("elements") is Array):
		return out
	for e: Variant in (layout as Dictionary)["elements"] as Array:
		if not (e is Dictionary) or String((e as Dictionary).get("kind", "")) != KIND:
			continue
		var k: Variant = (e as Dictionary).get("keep")
		var r: Rect2i = Rect2i()
		if k is Array and (k as Array).size() == 4 \
				and (k as Array).all(func(v: Variant) -> bool: return v is int or v is float):
			var a: Array = k
			var q: Rect2i = Rect2i(int(a[0]), int(a[1]), int(a[2]) - int(a[0]) + 1, int(a[3]) - int(a[1]) + 1)
			r = q if q.position.x >= 0 and q.position.y >= 0 and q.size.x > 0 and q.size.y > 0 else Rect2i()
		out[String((e as Dictionary).get("id", ""))] = r
	return out


#First id in sorted order whose keep has zero size, else "".
static func bad_keep(by_id: Dictionary) -> String:
	var ids: Array = by_id.keys()
	ids.sort()
	for id: Variant in ids:
		var r: Rect2i = by_id[id]
		if r.size.x <= 0 or r.size.y <= 0:
			return String(id)
	return ""


#Keep centre in image px.
static func centre(r: Rect2i) -> Vector2:
	return Vector2(r.position + r.end)


#Sets each keep grown by MARGIN_CELLS (clipped) to BLOCKED; returns the cells that were open, or -1 on a size mismatch.
static func block(cost: PackedFloat32Array, list: Array, w: int, h: int) -> int:
	if cost.size() != w * h:
		return -1
	var n: int = 0
	for v: Variant in list:
		var r: Rect2i = v
		if r.size.x <= 0 or r.size.y <= 0:
			continue
		var g: Rect2i = r.grow(MARGIN_CELLS).intersection(Rect2i(0, 0, w, h))
		for z: int in range(g.position.y, g.end.y):
			for x: int in range(g.position.x, g.end.x):
				n += 1 if cost[z * w + x] < RouteSearch.BLOCKED else 0
				cost[z * w + x] = RouteSearch.BLOCKED
	return n


#Raw px of the partner in the first pair naming node i (same-owner pairs skipped), else due south of the keep.
static func toward(r: Rect2i, i: int, nodes: Array, pairs: Array) -> Vector2:
	for p: Variant in pairs:
		var a: int = int((p as Dictionary)["a"])
		var b: int = int((p as Dictionary)["b"])
		if a != i and b != i:
			continue
		var oa: int = int((nodes[a] as Dictionary).get("owner", 0))
		if oa > 0 and oa == int((nodes[b] as Dictionary).get("owner", 0)):
			continue
		var o: Dictionary = nodes[b if a == i else a]
		return Vector2(float(o["x"]), float(o["z"]))
	return centre(r) + Vector2(0.0, SOUTH_PX)


#Open cell on the border of the keep grown by MARGIN_CELLS + 1 nearest the segment centre to toward_px, else -1.
static func edge_cell(cost: PackedFloat32Array, r: Rect2i, toward_px: Vector2, w: int, h: int) -> int:
	if r.size.x <= 0 or r.size.y <= 0 or cost.size() != w * h:
		return -1
	var g: Rect2i = r.grow(MARGIN_CELLS + 1)
	var c: Vector2 = centre(r)
	var best: int = -1
	var best_d: float = INF
	for z: int in range(maxi(g.position.y, 0), mini(g.end.y, h)):
		for x: int in range(maxi(g.position.x, 0), mini(g.end.x, w)):
			var ring: bool = z == g.position.y or z == g.end.y - 1 or x == g.position.x or x == g.end.x - 1
			if not ring or cost[z * w + x] >= RouteSearch.BLOCKED:
				continue
			var p: Vector2 = Vector2(2 * x + 1, 2 * z + 1)
			var d: float = p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, c, toward_px))
			if d < best_d:
				best_d = d
				best = z * w + x
	return best
