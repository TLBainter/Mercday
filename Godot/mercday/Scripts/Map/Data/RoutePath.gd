@tool
class_name RoutePath extends RefCounted
#One found route: node and edge ids in travel order, length, travel days and positions along it.

var net: RouteNetwork
var node_ids: PackedInt32Array = PackedInt32Array()
var edge_ids: PackedInt32Array = PackedInt32Array()
var length_km: float = 0.0


func _init(network: RouteNetwork = null) -> void:
	net = network


func is_empty() -> bool:
	return node_ids.is_empty()


#Days for a GuiTypes travel mode key; 0.0 for a mode with no travel time, -1.0 for an unknown key.
func days(mode_key: String) -> float:
	var m: Dictionary = GuiTypes.travel_mode(mode_key)
	if m.is_empty():
		push_warning("RoutePath: unknown travel mode '%s'" % mode_key)
		return -1.0
	var per_day: float = float(m["km_per_day"])
	if per_day <= 0.0:
		return 0.0
	return length_km / per_day


func position_at(km: float) -> Vector3:
	if node_ids.is_empty() or net == null:
		return Vector3.ZERO
	if km <= 0.0:
		return _node_pos(0)
	var left: float = km
	for i: int in edge_ids.size():
		var e: RouteEdge = net.edge(edge_ids[i])
		if e == null:
			continue
		if left <= e.length_km:
			return e.point_at(left, node_ids[i])
		left -= e.length_km
	return _node_pos(node_ids.size() - 1)


func _node_pos(i: int) -> Vector3:
	var n: RouteNode = net.node(node_ids[i])
	return n.pos if n != null else Vector3.ZERO
