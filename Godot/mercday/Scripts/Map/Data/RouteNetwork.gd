@tool
class_name RouteNetwork extends Resource
#Baked route nodes and edges; answers route queries headless with no view loaded. Ids equal array indices.

const BAKED_PATH: String = "res://Resources/Map/Baked/route_network.res"

@export var nodes: Array[RouteNode] = []
@export var edges: Array[RouteEdge] = []

#mode int -> RouteGraph
var _graphs: Dictionary = {}
#StringName settlement key -> node id
var _by_key: Dictionary = {}


static func load_baked() -> RouteNetwork:
	if not ResourceLoader.exists(BAKED_PATH):
		return null
	var net: RouteNetwork = ResourceLoader.load(BAKED_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as RouteNetwork
	if net != null:
		net.clear_cache()
	return net


func route(from_id: int, to_id: int, mode: int) -> RoutePath:
	if node(from_id) == null or node(to_id) == null:
		return RoutePath.new(self)
	return graph(mode).find(from_id, to_id)


#pos is map px (x, z); kind -1 matches any kind; with mode != 0 only nodes with an edge of that mode qualify.
func nearest_node(pos: Vector2, mode: int = 0, kind: int = -1) -> int:
	var best: int = -1
	var best_d: float = INF
	for i: int in nodes.size():
		var n: RouteNode = nodes[i]
		if n == null or (kind != -1 and n.kind != kind):
			continue
		if mode != 0 and edges_of(i, mode).is_empty():
			continue
		var d: float = pos.distance_squared_to(Vector2(n.pos.x, n.pos.z))
		if d < best_d:
			best_d = d
			best = i
	return best


func edges_of(node_id: int, mode: int = 0) -> Array[RouteEdge]:
	var out: Array[RouteEdge] = []
	var n: RouteNode = node(node_id)
	if n == null:
		return out
	for eid: int in n.edge_ids:
		var e: RouteEdge = edge(eid)
		if e != null and e.allows(mode):
			out.append(e)
	return out


func node(id: int) -> RouteNode:
	return nodes[id] if id >= 0 and id < nodes.size() else null


func edge(id: int) -> RouteEdge:
	return edges[id] if id >= 0 and id < edges.size() else null


func node_for_settlement(key: StringName) -> int:
	if _by_key.is_empty():
		for i: int in nodes.size():
			var n: RouteNode = nodes[i]
			if n != null and n.settlement_key != &"" and not _by_key.has(n.settlement_key):
				_by_key[n.settlement_key] = i
	return int(_by_key.get(key, -1))


func graph(mode: int) -> RouteGraph:
	if not _graphs.has(mode):
		_graphs[mode] = RouteGraph.new(self, mode)
	return _graphs[mode]


func clear_cache() -> void:
	_graphs.clear()
	_by_key.clear()
