@tool
class_name RouteGraph extends RefCounted
#Dijkstra over the edges of one travel mode; adjacency is built once per graph. COST_KM weighs an edge by its km;
#COST_FOOT and COST_FOOT_EXEMPT weigh it by FootCost.price of its parts in the walked direction, and the path
#length_km stays the walked km while cost_of gives the weighted total.

const TIE: float = 1e-9
const COST_KM: int = 0
const COST_FOOT: int = 1
const COST_FOOT_EXEMPT: int = 2

#Weak so the network caching this graph is not kept alive by a reference cycle.
var _net: WeakRef
var _mode: int = 0
var _cost: int = COST_KM
var _adj: Array[PackedInt32Array] = []


func _init(net: RouteNetwork, mode: int, cost: int = COST_KM) -> void:
	_net = weakref(net) if net != null else WeakRef.new()
	_mode = mode
	_cost = cost
	var n: int = net.nodes.size() if net != null else 0
	_adj.resize(n)
	for i: int in n:
		_adj[i] = PackedInt32Array()
	if net == null:
		return
	for e: RouteEdge in net.edges:
		if e == null or not e.allows(mode):
			continue
		if e.a < 0 or e.a >= n or e.b < 0 or e.b >= n:
			continue
		_adj[e.a].append(e.id)
		if e.b != e.a:
			_adj[e.b].append(e.id)


#Edge ids at node_id in edge order; a self loop is listed once.
func edges_at(node_id: int) -> PackedInt32Array:
	return _adj[node_id]


func neighbours(node_id: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if node_id < 0 or node_id >= _adj.size():
		return out
	var net: RouteNetwork = _net.get_ref() as RouteNetwork
	if net == null:
		return out
	for eid: int in _adj[node_id]:
		out.append(net.edges[eid].other(node_id))
	return out


func find(from_id: int, to_id: int) -> RoutePath:
	var net: RouteNetwork = _net.get_ref() as RouteNetwork
	var path: RoutePath = RoutePath.new(net)
	var n: int = _adj.size()
	if net == null or from_id < 0 or to_id < 0 or from_id >= n or to_id >= n:
		return path
	if from_id == to_id:
		path.node_ids = PackedInt32Array([from_id])
		return path
	var run: Array = _search(net, from_id, to_id)
	var g: PackedFloat64Array = run[0]
	var via: PackedInt32Array = run[1]
	if g[to_id] == INF:
		return path
	var nodes_rev: PackedInt32Array = PackedInt32Array([to_id])
	var edges_rev: PackedInt32Array = PackedInt32Array()
	var at: int = to_id
	while at != from_id:
		var eid: int = via[at]
		edges_rev.append(eid)
		at = net.edges[eid].other(at)
		nodes_rev.append(at)
	nodes_rev.reverse()
	edges_rev.reverse()
	path.node_ids = nodes_rev
	path.edge_ids = edges_rev
	path.length_km = g[to_id]
	if _cost != COST_KM:
		path.length_km = 0.0
		for eid: int in edges_rev:
			path.length_km += net.edges[eid].length_km
	return path


#Summed edge weight of path under this graph's cost, walked in node order; INF for an empty path.
func cost_of(path: RoutePath) -> float:
	var net: RouteNetwork = _net.get_ref() as RouteNetwork
	if net == null or path == null or path.node_ids.is_empty():
		return INF
	var total: float = 0.0
	for i: int in path.edge_ids.size():
		total += weight(net.edges[path.edge_ids[i]], path.node_ids[i])
	return total


#Weight of edge e entered from from_node.
func weight(e: RouteEdge, from_node: int) -> float:
	if _cost == COST_KM:
		return e.length_km
	return FootCost.price(e.foot_parts(from_node), _cost == COST_FOOT_EXEMPT)


#Weight from from_id to every node, INF where unreached; each entry equals cost_of(find(from_id, node)).
func distances(from_id: int) -> PackedFloat64Array:
	var net: RouteNetwork = _net.get_ref() as RouteNetwork
	if net == null or from_id < 0 or from_id >= _adj.size():
		return PackedFloat64Array()
	return _search(net, from_id, -1)[0]


#[g weight, via edge] of a search from from_id that stops when stop_id is popped; stop_id -1 settles every node.
func _search(net: RouteNetwork, from_id: int, stop_id: int) -> Array:
	var n: int = _adj.size()
	var g: PackedFloat64Array = PackedFloat64Array()
	g.resize(n)
	g.fill(INF)
	var via: PackedInt32Array = PackedInt32Array()
	via.resize(n)
	via.fill(-1)
	var closed: PackedByteArray = PackedByteArray()
	closed.resize(n)
	var heap: RouteHeap = RouteHeap.new()
	g[from_id] = 0.0
	heap.push(from_id * TIE, from_id)
	while not heap.is_empty():
		var cur: int = heap.pop()
		if closed[cur] == 1:
			continue
		if cur == stop_id:
			break
		closed[cur] = 1
		for eid: int in _adj[cur]:
			var e: RouteEdge = net.edges[eid]
			var nb: int = e.other(cur)
			if nb < 0 or nb >= n or closed[nb] == 1:
				continue
			var ng: float = g[cur] + (e.length_km if _cost == COST_KM else weight(e, cur))
			if ng < g[nb]:
				g[nb] = ng
				via[nb] = eid
				heap.push(ng + nb * TIE, nb)
	return [g, via]
