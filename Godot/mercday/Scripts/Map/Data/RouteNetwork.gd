@tool
class_name RouteNetwork extends Resource
#Baked route nodes and edges; answers route queries headless with no view loaded. Ids equal array indices.

const BAKED_PATH: String = "res://Resources/Map/Baked/route_network.res"
const NEAR_MEMO_CAP: int = 512
const SHORTCUT_TAG: StringName = &"shortcuts"

@export var nodes: Array[RouteNode] = []
@export var edges: Array[RouteEdge] = []

#mode int, or Vector2i(mode, cost) for a weighted graph -> RouteGraph
var _graphs: Dictionary = {}
#StringName settlement key -> node id
var _by_key: Dictionary = {}
#Vector2i(mode, kind) -> [PackedInt32Array ids, PackedVector2Array map px]
var _near_lists: Dictionary = {}
#Vector4(x, z, mode, kind) -> node id
var _near_memo: Dictionary = {}
#tag -> [Array[RouteNode], Array[RouteEdge], PackedInt32Array ends], in the order added; never saved
var _runtime: Dictionary = {}
#Node and edge counts before the first runtime addition; x < 0 while none is applied.
var _base: Vector2i = Vector2i(-1, -1)


#The baked file as loaded; CACHE_MODE_REPLACE reloads the shared cached instance, CACHE_MODE_IGNORE gives a private one.
static func load_baked(cache_mode: ResourceLoader.CacheMode = ResourceLoader.CACHE_MODE_REPLACE) -> RouteNetwork:
	if not ResourceLoader.exists(BAKED_PATH):
		return null
	var net: RouteNetwork = ResourceLoader.load(BAKED_PATH, "", cache_mode) as RouteNetwork
	if net != null:
		net.clear_cache()
	return net


func route(from_id: int, to_id: int, mode: int) -> RoutePath:
	if node(from_id) == null or node(to_id) == null:
		return RoutePath.new(self)
	return graph(mode).find(from_id, to_id)


#pos is map px (x, z); kind -1 matches any kind; with mode != 0 only nodes with an edge of that mode qualify.
#Answers are memoised per pos, mode and kind; the memo empties at NEAR_MEMO_CAP entries.
func nearest_node(pos: Vector2, mode: int = 0, kind: int = -1) -> int:
	var key: Vector4 = Vector4(pos.x, pos.y, mode, kind)
	if _near_memo.has(key):
		return int(_near_memo[key])
	var list: Array = _candidates(mode, kind)
	var ids: PackedInt32Array = list[0]
	var at: PackedVector2Array = list[1]
	var best: int = -1
	var best_d: float = INF
	for j: int in ids.size():
		var d: float = pos.distance_squared_to(at[j])
		if d < best_d:
			best_d = d
			best = ids[j]
	if _near_memo.size() >= NEAR_MEMO_CAP:
		_near_memo.clear()
	_near_memo[key] = best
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


func graph(mode: int, cost: int = RouteGraph.COST_KM) -> RouteGraph:
	var key: Variant = mode if cost == RouteGraph.COST_KM else Vector2i(mode, cost)
	if not _graphs.has(key):
		_graphs[key] = RouteGraph.new(self, mode, cost)
	return _graphs[key]


#Adds the connector rows of a route_shortcuts file as MODE_CUT edges under SHORTCUT_TAG, replacing any earlier set.
#A row whose ends are not baked nodes is skipped. Returns the number of edges added.
func apply_shortcuts(data: Variant) -> int:
	remove_runtime(SHORTCUT_TAG)
	var rows: Variant = (data as Dictionary).get("connectors", []) if data is Dictionary else []
	if not (rows is Array):
		return 0
	var baked: int = _base.x if _base.x >= 0 else nodes.size()
	var add_edges: Array[RouteEdge] = []
	var ends: PackedInt32Array = PackedInt32Array()
	for row: Variant in rows as Array:
		if not (row is Dictionary):
			continue
		var e: RouteEdge = RouteEdge.from_cut(row as Dictionary)
		if e.a < 0 or e.b < 0 or e.a >= baked or e.b >= baked or e.a == e.b:
			continue
		ends.append(e.a)
		ends.append(e.b)
		add_edges.append(e)
	if add_edges.is_empty():
		return 0
	var no_nodes: Array[RouteNode] = []
	add_runtime(SHORTCUT_TAG, no_nodes, add_edges, ends)
	return add_edges.size()


#Appends nodes and edges under tag, replacing any earlier set with that tag; returns the id of the first new node.
#ends holds a and b per edge: a value >= 0 is a network node id, -1 - k is add_nodes[k]. Edge ids are assigned here.
func add_runtime(tag: StringName, add_nodes: Array[RouteNode], add_edges: Array[RouteEdge], ends: PackedInt32Array) -> int:
	remove_runtime(tag)
	if _base.x < 0:
		_base = Vector2i(nodes.size(), edges.size())
	_runtime[tag] = [add_nodes, add_edges, ends]
	var first: int = _append_runtime(tag)
	clear_cache()
	return first


#Drops the set added under tag and renumbers later sets; false when tag has none.
func remove_runtime(tag: StringName) -> bool:
	if not _runtime.has(tag):
		return false
	_runtime.erase(tag)
	for i: int in _base.x:
		var keep: PackedInt32Array = PackedInt32Array()
		for eid: int in nodes[i].edge_ids:
			if eid < _base.y:
				keep.append(eid)
		nodes[i].edge_ids = keep
	nodes.resize(_base.x)
	edges.resize(_base.y)
	for other: StringName in _runtime:
		_append_runtime(other)
	if _runtime.is_empty():
		_base = Vector2i(-1, -1)
	clear_cache()
	return true


#Id of the first node added under tag, or -1.
func runtime_node(tag: StringName) -> int:
	if not _runtime.has(tag):
		return -1
	var list: Array = (_runtime[tag] as Array)[0]
	return (list[0] as RouteNode).id if not list.is_empty() else -1


func clear_cache() -> void:
	_graphs.clear()
	_by_key.clear()
	_near_lists.clear()
	_near_memo.clear()


func _append_runtime(tag: StringName) -> int:
	var rec: Array = _runtime[tag]
	var first: int = nodes.size()
	for n: RouteNode in rec[0]:
		n.id = nodes.size()
		n.edge_ids = PackedInt32Array()
		nodes.append(n)
	var ends: PackedInt32Array = rec[2]
	var k: int = 0
	for e: RouteEdge in rec[1]:
		e.id = edges.size()
		e.a = ends[2 * k] if ends[2 * k] >= 0 else first - 1 - ends[2 * k]
		e.b = ends[2 * k + 1] if ends[2 * k + 1] >= 0 else first - 1 - ends[2 * k + 1]
		k += 1
		edges.append(e)
		for nd: int in ([e.a] if e.a == e.b else [e.a, e.b]):
			nodes[nd].edge_ids.append(e.id)
	return first


#[ids, map px (x, z)] of the nodes nearest_node may answer for mode and kind, in id order; built once per pair.
func _candidates(mode: int, kind: int) -> Array:
	var key: Vector2i = Vector2i(mode, kind)
	if _near_lists.has(key):
		return _near_lists[key]
	var ids: PackedInt32Array = PackedInt32Array()
	var at: PackedVector2Array = PackedVector2Array()
	for i: int in nodes.size():
		var n: RouteNode = nodes[i]
		if n == null or (kind != -1 and n.kind != kind):
			continue
		if mode != 0 and edges_of(i, mode).is_empty():
			continue
		ids.append(i)
		at.append(Vector2(n.pos.x, n.pos.z))
	_near_lists[key] = [ids, at]
	return _near_lists[key]
