class_name TripPlanner extends RefCounted
#Chained trips over the route network as legs. Each row names the rate key of its main legs, the network mask they
#ride and the head key: a row with a head key rides between two stations of its mask, reached by road legs at the head
#rate; a row without one rides road legs from the walks at the start. The tail after the main legs is fixed: road legs
#at ROAD_KEY rate, then searched walks at WALK_KEY rate on every off-network part; a station that is no road node also
#gets the one searched walk between it and the point. Candidates are ranked by total minutes, ties to the lower station
#id, then to the lower entry node ids. A row with air set flies one air leg over a set of baked dock landings: to a
#target inside a dock, straight when the line is clear; else to the dock landing nearest the target, then the road and
#walk tail.

const WALK_KEY: String = "foot"
const ROAD_KEY: String = "caravan"
const ROAD_MASK: int = RouteEdge.MODE_CARAVAN
const STATION_LAND_PX: float = 2.0
const ROWS: Dictionary = {
	"train": {"rate": "train", "mask": RouteEdge.MODE_TRAIN, "head": "caravan"},
	"caravan": {"rate": "caravan", "mask": RouteEdge.MODE_CARAVAN, "head": ""},
	"horse": {"rate": "horse", "mask": RouteEdge.MODE_CARAVAN, "head": ""},
	"airship": {"rate": "airship", "mask": 0, "head": "", "air": true},
}


static func has_mode(top_mode: String) -> bool:
	return ROWS.has(top_mode)


#{ok, reason, km, minutes, legs} of top_mode from from_img to to_img. start_station is the station a row with a head
#key boards at (-1: the station nearest from_img); without head_walk that head is one road leg from from_img. An air
#row flies over the set air with tree, the air_tree of from_img (searched here when empty).
#Reasons when ok is false: mode, no_station, no_rail, no_walk, and for an air row those of air_plan.
static func plan(top_mode: String, net: RouteNetwork, from_img: Vector2, to_img: Vector2, exempt: bool,
		start_station: int, head_walk: bool, air: MapAirLandings.AirSet = null, tree: Dictionary = {}) -> Dictionary:
	if not ROWS.has(top_mode):
		return RouteMeasure.make_result(false, "mode", [])
	var row: Dictionary = ROWS[top_mode]
	if bool(row.get("air", false)):
		return air_plan(air, net, tree, from_img, to_img, exempt, String(row["rate"]))
	if String(row["head"]) == "":
		var tight: bool = RouteMeasure.entries_held(from_img, true, exempt, ROAD_MASK) and not _target_held(to_img, exempt)
		var starts: Array[Dictionary] = RouteMeasure.entry_walks(from_img, true, exempt, ROAD_MASK)
		var floors: Dictionary = _road_floors(net, starts, to_img, String(row["rate"])) if tight else {}
		var road: Dictionary = _best_road(starts, _target_walks(to_img, exempt, floors, tight), String(row["rate"]))
		if road.is_empty():
			return RouteMeasure.make_result(false, "no_walk", [])
		return RouteMeasure.make_result(true, "", road["legs"])
	return _stations(row, net, from_img, to_img, exempt, start_station, head_walk)


#The ROAD_MASK walks into to_img; with tight each node is searched only as far as its floor in floors (node to
#minutes) plus its walk can still reach the lowest total found so far.
static func _target_walks(to_img: Vector2, exempt: bool, floors: Dictionary, tight: bool) -> Array[Dictionary]:
	return RouteMeasure.entry_walks(to_img, false, exempt, ROAD_MASK, -1, floors, -1, tight)


#True when the ROAD_MASK walks into to_img are held with no search, so floors would not bound them.
static func _target_held(to_img: Vector2, exempt: bool) -> bool:
	return RouteMeasure.entries_held(to_img, false, exempt, ROAD_MASK)


#Adds to floors, for each node of the ROAD_MASK list of p, the lowest minutes over starts of base, the start walk and
#the road legs at rate_key to that node, summed as _best_road sums them; nodes no road joins are left out.
static func _road_floors(net: RouteNetwork, starts: Array[Dictionary], p: Vector2, rate_key: String, base: int = 0,
		floors: Dictionary = {}) -> Dictionary:
	for b: int in RouteMeasure.nearest_foot_nodes(net, p, ROAD_MASK):
		for s: Dictionary in starts:
			var a: int = int(s["node"])
			var km_value: float = RouteMeasure.network_km(a, b, ROAD_MASK)
			if km_value < 0.0:
				continue
			var m: int = base + int((s["leg"] as Dictionary).get("minutes", 0))
			if a != b:
				m += int(RouteMeasure.make_leg(&"road", rate_key, km_value, a, b, RouteMeasure.node_img(a),
					RouteMeasure.node_img(b))["minutes"])
			if not floors.has(b) or m < int(floors[b]):
				floors[b] = m
	return floors


#The trip home of the out result: its legs in reverse order, a network leg with its ends swapped, a walk (a WALK_KEY
#leg) searched again toward home (the entry walk of its point end that meets the same node, else the walk between its
#ends), an air leg flown back along its pts. ok false with reason "no_walk" when a walk has no way home; the out result
#when it is not ok.
static func back(out: Dictionary, exempt: bool) -> Dictionary:
	if not bool(out.get("ok", false)):
		return out.duplicate(true)
	var out_legs: Array = out.get("legs", [])
	var legs: Array[Dictionary] = []
	for i: int in range(out_legs.size() - 1, -1, -1):
		var leg: Dictionary = out_legs[i]
		var home: Dictionary = {}
		if StringName(leg["mode"]) == &"air":
			home = _air_home(leg)
		elif String(leg["rate_key"]) == WALK_KEY:
			home = _walk_home(leg, exempt)
		else:
			home = _swapped(leg)
		if home.is_empty():
			return RouteMeasure.make_result(false, "no_walk", [])
		legs.append(home)
	return RouteMeasure.make_result(true, "", legs)


static func _swapped(leg: Dictionary) -> Dictionary:
	var home: Dictionary = leg.duplicate(true)
	home["from_node"] = leg["to_node"]
	home["to_node"] = leg["from_node"]
	home["from_img"] = leg["to_img"]
	home["to_img"] = leg["from_img"]
	return home


#The air leg with its ends swapped, pts reversed and w the km flown from the far end.
static func _air_home(leg: Dictionary) -> Dictionary:
	var home: Dictionary = _swapped(leg)
	var pts_v: Variant = leg.get("pts", null)
	var w_v: Variant = leg.get("w", null)
	if not (pts_v is PackedVector2Array) or not (w_v is PackedFloat32Array):
		return home
	var pts: PackedVector2Array = (pts_v as PackedVector2Array).duplicate()
	pts.reverse()
	var w_out: PackedFloat32Array = w_v
	var n: int = w_out.size()
	var w: PackedFloat32Array = PackedFloat32Array()
	w.resize(n)
	for i: int in n:
		w[i] = w_out[n - 1] - w_out[n - 1 - i]
	home["pts"] = pts
	home["w"] = w
	return home


static func _walk_home(leg: Dictionary, exempt: bool) -> Dictionary:
	var na: int = int(leg["from_node"])
	var nb: int = int(leg["to_node"])
	var p: Vector2 = leg["from_img"]
	var q: Vector2 = leg["to_img"]
	if (na < 0) != (nb < 0):
		var point: Vector2 = q if na >= 0 else p
		var node: int = na if na >= 0 else nb
		var walk: Dictionary = RouteMeasure.entry_walk(point, na >= 0, exempt, ROAD_MASK, node)
		if not walk.is_empty():
			return walk.duplicate(true)
	return RouteMeasure.point_walk(q, p, nb, na, exempt)


static func _stations(row: Dictionary, net: RouteNetwork, from_img: Vector2, to_img: Vector2, exempt: bool,
		start_station: int, head_walk: bool) -> Dictionary:
	var mask: int = int(row["mask"])
	var sa: int = start_station if start_station >= 0 else \
		net.nearest_node(MapSpace.img_to_map(from_img), mask, RouteNode.Kind.STATION)
	if sa < 0:
		return RouteMeasure.make_result(false, "no_station", [])
	var candidates: PackedInt32Array = _candidates(net, sa, mask)
	if candidates.is_empty():
		return RouteMeasure.make_result(false, "no_rail", [])
	var head: Dictionary = _head(net, sa, from_img, exempt, head_walk, String(row["head"]))
	var sa_img: Vector2 = RouteMeasure.node_img(sa)
	var floors: Dictionary = {}
	var tight: bool = not head.is_empty() and not _target_held(to_img, exempt) and _sides_held(net, candidates, exempt)
	if tight:
		var head_min: int = _minutes(head["legs"])
		for c: int in candidates:
			var c_img: Vector2 = RouteMeasure.node_img(c)
			if c_img == to_img:
				continue
			var rail: Dictionary = RouteMeasure.make_leg(&"rail", String(row["rate"]), RouteMeasure.network_km(sa, c, mask),
				sa, c, sa_img, c_img)
			_road_floors(net, _station_side(net, c, true, exempt), to_img, ROAD_KEY, head_min + int(rail["minutes"]),
				floors)
	var ends: Array[Dictionary] = _target_walks(to_img, exempt, floors, tight)
	if head.is_empty():
		return RouteMeasure.make_result(false, "no_walk", [])
	var best: Array[Dictionary] = []
	var best_min: int = -1
	var head_legs: Array[Dictionary] = head["legs"]
	for c: int in candidates:
		var tail: Dictionary = _station_tail(net, c, to_img, ends, exempt)
		if tail.is_empty():
			continue
		var legs: Array[Dictionary] = head_legs.duplicate()
		legs.append(RouteMeasure.make_leg(&"rail", String(row["rate"]), RouteMeasure.network_km(sa, c, mask), sa, c,
			sa_img, RouteMeasure.node_img(c)))
		legs.append_array(tail["legs"])
		var m: int = _minutes(legs)
		if best_min < 0 or m < best_min:
			best_min = m
			best = legs
	if best_min < 0:
		return RouteMeasure.make_result(false, "no_walk", [])
	return RouteMeasure.make_result(true, "", best)


#True when the road side out of every station of candidates is held: a road node, or entry walks that need no search.
static func _sides_held(net: RouteNetwork, candidates: PackedInt32Array, exempt: bool) -> bool:
	for c: int in candidates:
		if not _is_road_node(net, c) and not RouteMeasure.entries_held(RouteMeasure.node_img(c), true, exempt, ROAD_MASK):
			return false
	return true


#Stations other than sa that carry an edge of mask and that the network of mask joins to sa.
static func _candidates(net: RouteNetwork, sa: int, mask: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for id: int in net.nodes.size():
		var n: RouteNode = net.node(id)
		if id != sa and n != null and n.kind == RouteNode.Kind.STATION and not net.edges_of(id, mask).is_empty() \
				and RouteMeasure.network_km(sa, id, mask) >= 0.0:
			out.append(id)
	return out


#Searches what every trip from from_img of a row with a head key reads whatever its target, as plan() would with
#start_station and head_walk: the head and the road side out of each station it may ride to. The results are dropped.
static func warm_head(net: RouteNetwork, from_img: Vector2, exempt: bool, start_station: int, head_walk: bool) -> void:
	for key: String in ROWS:
		var row: Dictionary = ROWS[key]
		if bool(row.get("air", false)) or String(row["head"]) == "":
			continue
		var mask: int = int(row["mask"])
		var sa: int = start_station if start_station >= 0 else \
			net.nearest_node(MapSpace.img_to_map(from_img), mask, RouteNode.Kind.STATION)
		if sa < 0:
			continue
		var candidates: PackedInt32Array = _candidates(net, sa, mask)
		if candidates.is_empty():
			continue
		_head(net, sa, from_img, exempt, head_walk, String(row["head"]))
		for c: int in candidates:
			_station_side(net, c, true, exempt)


#Legs from from_img to station sa as {legs}, empty when no walk joins them; no legs when from_img is the station. Without
#head_walk the head is one road leg from from_img off the road node nearest it; with head_walk, or when that road leg
#does not reach sa, it is walks and road legs at road_key rate; the direct walk into a station that is no road node
#competes with either.
static func _head(net: RouteNetwork, sa: int, from_img: Vector2, exempt: bool, head_walk: bool,
		road_key: String) -> Dictionary:
	var sa_img: Vector2 = RouteMeasure.node_img(sa)
	if from_img == sa_img:
		return {"legs": _no_legs()}
	var into: Array[Dictionary] = _station_side(net, sa, false, exempt)
	if not head_walk:
		var a: int = net.nearest_node(MapSpace.img_to_map(from_img), ROAD_MASK)
		if a >= 0:
			var starts: Array[Dictionary] = [{"node": a, "cost": 0.0, "leg": {}}]
			var road: Dictionary = _best_road(starts, into, road_key)
			var legs: Array[Dictionary] = road.get("legs", _no_legs())
			if not legs.is_empty() and StringName(legs[0]["mode"]) == &"road" and int(legs[0]["from_node"]) == a:
				legs[0]["from_img"] = from_img
				return road if _is_road_node(net, sa) else _with_walk(road, from_img, sa_img, -1, sa, exempt)
	var walked: Dictionary = _best_road(RouteMeasure.entry_walks(from_img, true, exempt, ROAD_MASK), into, road_key)
	if _is_road_node(net, sa):
		return walked
	return _with_walk(walked, from_img, sa_img, -1, sa, exempt)


#Legs from station c to to_img as {legs}: road legs at ROAD_KEY rate then the walk to to_img off the entry nodes in
#ends, or the direct walk out of a station that is no road node; empty when no walk joins them.
static func _station_tail(net: RouteNetwork, c: int, to_img: Vector2, ends: Array[Dictionary],
		exempt: bool) -> Dictionary:
	var c_img: Vector2 = RouteMeasure.node_img(c)
	if c_img == to_img:
		return {"legs": _no_legs()}
	var road: Dictionary = _best_road(_station_side(net, c, true, exempt), ends, ROAD_KEY)
	if _is_road_node(net, c):
		return road
	return _with_walk(road, c_img, to_img, c, -1, exempt)


#The road side of station id: the station itself when it is a road node, else the walks between it and its nearest
#road nodes, out of the station when outward.
static func _station_side(net: RouteNetwork, id: int, outward: bool, exempt: bool) -> Array[Dictionary]:
	if _is_road_node(net, id):
		var out: Array[Dictionary] = [{"node": id, "cost": 0.0, "leg": {}}]
		return out
	return RouteMeasure.entry_walks(RouteMeasure.node_img(id), outward, exempt, ROAD_MASK)


static func _is_road_node(net: RouteNetwork, id: int) -> bool:
	return not net.edges_of(id, ROAD_MASK).is_empty()


#True when node id carries an edge of ROAD_MASK.
static func is_road_node(net: RouteNetwork, id: int) -> bool:
	return _is_road_node(net, id)


#{legs} of the walk from p to q off node na to node nb when it takes no more minutes than road, else road. The walk is
#searched only when the straight km at the on-path cost, its floor, takes no more minutes than road, and stops once it
#takes more than road, since it cannot win then.
static func _with_walk(road: Dictionary, p: Vector2, q: Vector2, na: int, nb: int, exempt: bool) -> Dictionary:
	var road_min: int = _minutes(road["legs"]) if not road.is_empty() else -1
	if road_min >= 0 and RouteMeasure.minutes_for(MapConst.km(p.distance_to(q)), WALK_KEY) > road_min:
		return road
	var walk: Dictionary = RouteMeasure.point_walk(p, q, na, nb, exempt, road_min)
	if walk.is_empty() or (road_min >= 0 and road_min < int(walk["minutes"])):
		return road
	var legs: Array[Dictionary] = [walk]
	return {"legs": legs}


static func _no_legs() -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	return legs


#Start walk, road legs at rate_key over ROAD_MASK and end walk of the pair of starts and ends with the lowest minutes,
#as {legs}, ties to the lower start node, then the lower end node; empty when no road path joins any pair.
static func _best_road(starts: Array[Dictionary], ends: Array[Dictionary], rate_key: String) -> Dictionary:
	var best: Array[Dictionary] = []
	var best_min: int = -1
	var best_ids: Vector2i = Vector2i(-1, -1)
	for s: Dictionary in starts:
		for e: Dictionary in ends:
			var a: int = int(s["node"])
			var b: int = int(e["node"])
			var km_value: float = RouteMeasure.network_km(a, b, ROAD_MASK)
			if km_value < 0.0:
				continue
			var legs: Array[Dictionary] = []
			if not (s["leg"] as Dictionary).is_empty():
				legs.append(s["leg"])
			if a != b:
				legs.append(RouteMeasure.make_leg(&"road", rate_key, km_value, a, b, RouteMeasure.node_img(a),
					RouteMeasure.node_img(b)))
			if not (e["leg"] as Dictionary).is_empty():
				legs.append(e["leg"])
			var m: int = _minutes(legs)
			var ids: Vector2i = Vector2i(a, b)
			if best_min < 0 or m < best_min or (m == best_min and ids < best_ids):
				best_min = m
				best = legs
				best_ids = ids
	return {"legs": best} if best_min >= 0 else {}


static func _minutes(legs: Array[Dictionary]) -> int:
	var total: int = 0
	for leg: Dictionary in legs:
		total += int(leg["minutes"])
	return total


#True when from_img and to_img lie in one free component of s and the line between them is clear: such a flight is
#one straight air leg and needs no air_tree.
static func air_line_clear(s: MapAirLandings.AirSet, from_img: Vector2, to_img: Vector2) -> bool:
	var comp: int = s.comp_at(from_img)
	return comp >= 0 and s.comp_at(to_img) == comp and s.clear(from_img, to_img)


#Air px from from_img over the visibility graph of s, seeded with the contour vertices from_img sees: row (those
#vertices), dist (px to each vertex, INF when unreached), par (the vertex before each, -1 for a seed), land (air px to
#each landing with reach true in the component of from_img, INF for the others: the lower of the clear straight line
#and the best vertex of its row) and order (those landings by ascending air px, then index). dist is empty when
#from_img is off the free mask.
static func air_tree(s: MapAirLandings.AirSet, from_img: Vector2) -> Dictionary:
	var row: PackedInt32Array = s.row_of(from_img)
	var dist: PackedFloat64Array = PackedFloat64Array()
	var par: PackedInt32Array = PackedInt32Array()
	var land: PackedFloat64Array = PackedFloat64Array()
	var order: PackedInt32Array = PackedInt32Array()
	var comp: int = s.comp_at(from_img)
	if comp < 0:
		return {"row": row, "dist": dist, "par": par, "land": land, "order": order}
	var nv: int = s.vertices.size()
	dist.resize(nv)
	dist.fill(INF)
	par.resize(nv)
	par.fill(-1)
	var heap: RouteHeap = RouteHeap.new()
	for v: int in row:
		dist[v] = from_img.distance_to(s.vertices[v])
		heap.push(dist[v], v)
	var done: PackedByteArray = PackedByteArray()
	done.resize(nv)
	while not heap.is_empty():
		var u: int = heap.pop()
		if done[u] != 0:
			continue
		done[u] = 1
		for v: int in s.adj[u]:
			var w: float = dist[u] + s.vertices[u].distance_to(s.vertices[v])
			if w < dist[v]:
				dist[v] = w
				par[v] = u
				heap.push(w, v)
	land.resize(s.landings.size())
	land.fill(INF)
	var keyed: Array = []
	for i: int in s.landings.size():
		var l: Dictionary = s.landings[i]
		if not bool(l["reach"]) or int(l["comp"]) != comp:
			continue
		var pos: Vector2 = l["pos"]
		var best: float = INF
		for v: int in _landing_row(s, i):
			best = minf(best, dist[v] + s.vertices[v].distance_to(pos))
		var straight: float = from_img.distance_to(pos)
		if straight < best and s.clear(from_img, pos):
			best = straight
		land[i] = best
		if not is_inf(best):
			keyed.append([best, i])
	keyed.sort_custom(_by_px)
	for e: Array in keyed:
		order.append(int(e[1]))
	return {"row": row, "dist": dist, "par": par, "land": land, "order": order}


#An air leg at rate_key along pts (image px): km the summed km of its segments x OFF_NET_MULT, w the km flown at each
#point, from_node -1 and to_node the road or station node it lands on (-1 for none).
static func air_leg(pts: PackedVector2Array, rate_key: String, to_node: int = -1) -> Dictionary:
	var w: PackedFloat32Array = PackedFloat32Array()
	w.resize(pts.size())
	var run: float = 0.0
	for i: int in range(1, pts.size()):
		run += MapConst.km(pts[i - 1].distance_to(pts[i])) * RouteMeasure.OFF_NET_MULT
		w[i] = run
	var leg: Dictionary = RouteMeasure.make_leg(&"air", rate_key, run, -1, to_node, pts[0], pts[pts.size() - 1])
	leg["pts"] = pts
	leg["w"] = w
	return leg


#{ok, reason, km, minutes, legs} of the flight at rate_key from from_img to to_img over the set s with tree, the
#air_tree of from_img (searched here when empty). A target inside a dock (MapDocks.dock_of) the flight reaches gets
#one air leg to it, straight when both ends lie in one free component and the line is clear. Any other target gets the
#air leg to the landing of tree["order"] nearest it (_nearest_landing) with its road and walk tail.
#The flight ends where the ground legs of its landing start (see landed_legs).
#Reasons when ok is false: no_network, no_landings (no set), no_takeoff (from_img off the free mask) and no_landing.
static func air_plan(s: MapAirLandings.AirSet, net: RouteNetwork, tree: Dictionary, from_img: Vector2, to_img: Vector2,
		exempt: bool, rate_key: String) -> Dictionary:
	if net == null:
		return RouteMeasure.make_result(false, "no_network", [])
	if s == null:
		return RouteMeasure.make_result(false, "no_landings", [])
	if not s.free_at(from_img):
		return RouteMeasure.make_result(false, "no_takeoff", [])
	var comp: int = s.comp_at(from_img)
	var dock: bool = MapDocks.dock_of(to_img) >= 0
	if dock and air_line_clear(s, from_img, to_img):
		var line: Array[Dictionary] = [air_leg(PackedVector2Array([from_img, to_img]), rate_key)]
		return RouteMeasure.make_result(true, "", line)
	if (tree.get("dist", PackedFloat64Array()) as PackedFloat64Array).is_empty():
		tree = air_tree(s, from_img)
	var land: PackedFloat64Array = tree["land"]
	if dock:
		var target: Dictionary = _target_air(s, tree, to_img, comp, INF)
		if not is_inf(float(target["px"])):
			var flown: Array[Dictionary] = [air_leg(_tree_path(tree, s, from_img, int(target["v"]), to_img), rate_key)]
			return RouteMeasure.make_result(true, "", flown)
	var best_i: int = _nearest_landing(s, tree, to_img)
	if best_i < 0:
		return RouteMeasure.make_result(false, "no_landing", [])
	var ends: Array[Dictionary] = _air_ends(net, s.landings[best_i], to_img, exempt)
	var best_ground: Dictionary = _landing_ground(net, s.landings[best_i], to_img, ends, exempt)
	if best_ground.is_empty():
		return RouteMeasure.make_result(false, "no_landing", [])
	var pos: Vector2 = s.landings[best_i]["pos"]
	var pts: PackedVector2Array = PackedVector2Array([from_img, pos])
	if from_img.distance_to(pos) > land[best_i] or not s.clear(from_img, pos):
		pts = MapAirLandings.path_over(s, from_img, tree["row"], pos, _landing_row(s, best_i))
	if pts.size() < 2:
		return RouteMeasure.make_result(false, "no_landing", [])
	return RouteMeasure.make_result(true, "", landed_legs(s, pts, best_ground, rate_key))


#The air leg over pts and the ground legs of ground ({legs, at, node} of a landing): the flight ends on at, the last
#point moved there when the segment to it is clear, else one more point added, so the ground legs start where it ends.
static func landed_legs(s: MapAirLandings.AirSet, pts: PackedVector2Array, ground: Dictionary,
		rate_key: String) -> Array[Dictionary]:
	var at: Vector2 = ground["at"]
	var n: int = pts.size()
	if at != pts[n - 1]:
		if s.clear(pts[n - 2], at):
			pts[n - 1] = at
		else:
			pts.append(at)
	var legs: Array[Dictionary] = [air_leg(pts, rate_key, int(ground["node"]))]
	legs.append_array(ground["legs"])
	return legs


#{px, v}: the air px from the tree root to to_img through the vertex v of the component comp that sees it, the lowest
#under bound_px; px INF when to_img lies outside comp or no such vertex sees it.
static func _target_air(s: MapAirLandings.AirSet, tree: Dictionary, to_img: Vector2, comp: int,
		bound_px: float) -> Dictionary:
	var out: Dictionary = {"px": INF, "v": -1}
	var dist: PackedFloat64Array = tree["dist"]
	if comp < 0 or s.comp_at(to_img) != comp or dist.is_empty():
		return out
	var keyed: Array = []
	for v: int in s.vertices.size():
		if s.vertex_comp[v] != comp or is_inf(dist[v]):
			continue
		var px: float = dist[v] + s.vertices[v].distance_to(to_img)
		if px < bound_px:
			keyed.append([px, v])
	keyed.sort_custom(_by_px)
	for e: Array in keyed:
		if s.clear(s.vertices[int(e[1])], to_img):
			return {"px": float(e[0]), "v": int(e[1])}
	return out


static func _by_px(a: Array, b: Array) -> bool:
	return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1]))


#Image px points from from_img along the tree parents to vertex v, then to to_img.
static func _tree_path(tree: Dictionary, s: MapAirLandings.AirSet, from_img: Vector2, v: int,
		to_img: Vector2) -> PackedVector2Array:
	var par: PackedInt32Array = tree["par"]
	var chain: PackedVector2Array = PackedVector2Array([to_img])
	var at: int = v
	while at >= 0:
		chain.append(s.vertices[at])
		at = par[at]
	chain.append(from_img)
	chain.reverse()
	return chain


static func _landing_row(s: MapAirLandings.AirSet, i: int) -> PackedInt32Array:
	return s.rows[i]


#Landing of tree["order"] nearest the image px p, ties to the lower index; -1 when the order is empty.
static func _nearest_landing(s: MapAirLandings.AirSet, tree: Dictionary, p: Vector2) -> int:
	var best: int = -1
	var best_d: float = INF
	for i: int in (tree["order"] as PackedInt32Array):
		var d: float = (s.landings[i]["pos"] as Vector2).distance_squared_to(p)
		if d < best_d or (d == best_d and i < best):
			best_d = d
			best = i
	return best


#Node a landing sets down on: the node of its settlement id when it lies within STATION_LAND_PX of the landing, else -1.
static func _landing_node(net: RouteNetwork, l: Dictionary) -> int:
	var node: int = net.node_for_settlement(StringName(str(l["ref"])))
	if node >= 0 and RouteMeasure.node_img(node).distance_to(l["pos"] as Vector2) <= STATION_LAND_PX:
		return node
	return -1


#Node landing l sets down on, -1 when none.
static func landing_node(net: RouteNetwork, l: Dictionary) -> int:
	return _landing_node(net, l)


#The ROAD_MASK walks into to_img for the ground legs off landing l; with the landing side held, each node is searched
#only as far as a road from the landing through it can still reach the lowest total found so far.
static func _air_ends(net: RouteNetwork, l: Dictionary, to_img: Vector2, exempt: bool) -> Array[Dictionary]:
	var node: int = _landing_node(net, l)
	var at: Vector2 = RouteMeasure.node_img(node) if node >= 0 else l["pos"]
	var held: bool = (node >= 0 and _is_road_node(net, node)) or RouteMeasure.entries_held(at, true, exempt, ROAD_MASK)
	if not held or _target_held(to_img, exempt):
		return _target_walks(to_img, exempt, {}, false)
	var starts: Array[Dictionary] = _station_side(net, node, true, exempt) if node >= 0 else \
		RouteMeasure.entry_walks(at, true, exempt, ROAD_MASK)
	return _target_walks(to_img, exempt, _road_floors(net, starts, to_img, ROAD_KEY), true)


#{legs, at, node}: the road legs at ROAD_KEY rate and walks from a landing to to_img, or the direct walk, the lower in
#minutes; at is the point the first leg starts from (the node of a road or station landing); empty when none joins.
static func _landing_ground(net: RouteNetwork, l: Dictionary, to_img: Vector2, ends: Array[Dictionary],
		exempt: bool) -> Dictionary:
	var node: int = _landing_node(net, l)
	var at: Vector2 = RouteMeasure.node_img(node) if node >= 0 else l["pos"]
	var starts: Array[Dictionary] = []
	if node >= 0:
		starts = _station_side(net, node, true, exempt)
	else:
		starts = RouteMeasure.entry_walks(at, true, exempt, ROAD_MASK)
	var ground: Dictionary = _with_walk(_best_road(starts, ends, ROAD_KEY), at, to_img, node, -1, exempt)
	if ground.is_empty():
		return {}
	return {"legs": ground["legs"], "at": at, "node": node}
