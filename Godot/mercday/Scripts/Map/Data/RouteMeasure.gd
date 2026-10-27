class_name RouteMeasure extends RefCounted
#Measured travel between two image px points over the baked route network, as legs with km and minutes per mode.
#Headless: reads MapData.routes() and the nation blocks only; network km cached until reset().
#Train: connectors at caravan rate plus a rail leg between two different stations.

#Multiplier on straight-line km for legs off the network.
const OFF_NET_MULT: float = 1.0
const CONNECTOR_KEY: String = "caravan"

static var _cache: Dictionary = {}
static var _warned: bool = false


static func measure(from_img: Vector2, to_img: Vector2, mode_key: String) -> Dictionary:
	if GuiTypes.travel_mode(mode_key).is_empty():
		return _result(false, "mode", [])
	if from_img == to_img:
		return _result(true, "", [])
	var net: RouteNetwork = MapData.routes()
	if net == null:
		if not _warned:
			_warned = true
			push_warning("RouteMeasure: no route network baked; distances fall back")
		return _result(false, "no_network", [])
	var mask: int = RouteEdge.mode_of(mode_key)
	if mask == 0:
		return _result(true, "", [_off_leg(&"air", mode_key, from_img, to_img, -1, -1)])
	if mask == RouteEdge.MODE_TRAIN:
		return _train(net, from_img, to_img, mode_key)
	var road: Dictionary = _road_legs(net, from_img, to_img, mask, mode_key)
	return _result(true, "straight" if bool(road["straight"]) else "", road["legs"])


static func minutes_for(km_value: float, mode_key: String) -> int:
	var m: Dictionary = GuiTypes.travel_mode(mode_key)
	if m.is_empty():
		return 0
	var rate: float = float(m.get("km_per_day", 0))
	if rate <= 0.0:
		return 0
	return roundi(km_value / rate * 1440.0)


static func reset() -> void:
	_cache.clear()
	_warned = false


#Nation id of the station a train to to_img arrives at; -1 when no network or no station.
static func train_nation(to_img: Vector2) -> int:
	var net: RouteNetwork = MapData.routes()
	if net == null:
		return -1
	var sb: int = net.nearest_node(MapSpace.img_to_map(to_img), RouteEdge.MODE_TRAIN, RouteNode.Kind.STATION)
	return MapData.nation_at_img(_node_img(net, sb)) if sb >= 0 else -1


static func _train(net: RouteNetwork, from_img: Vector2, to_img: Vector2, mode_key: String) -> Dictionary:
	var sa: int = net.nearest_node(MapSpace.img_to_map(from_img), RouteEdge.MODE_TRAIN, RouteNode.Kind.STATION)
	var sb: int = net.nearest_node(MapSpace.img_to_map(to_img), RouteEdge.MODE_TRAIN, RouteNode.Kind.STATION)
	if sa < 0 or sb < 0:
		return _result(false, "no_station", [])
	if sa == sb:
		return _result(false, "no_rail", [])
	var rail_km: float = _network_km(net, sa, sb, RouteEdge.MODE_TRAIN)
	if rail_km < 0.0:
		return _result(false, "no_rail", [])
	var sa_img: Vector2 = _node_img(net, sa)
	var sb_img: Vector2 = _node_img(net, sb)
	var legs: Array[Dictionary] = _connector(net, from_img, sa_img)
	legs.append(_leg(&"rail", mode_key, rail_km, sa, sb, sa_img, sb_img))
	legs.append_array(_connector(net, sb_img, to_img))
	return _result(true, "", legs)


static func _connector(net: RouteNetwork, a_img: Vector2, b_img: Vector2) -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	var off: Dictionary = _off_leg(&"off", CONNECTOR_KEY, a_img, b_img, -1, -1)
	if float(off["km"]) <= 0.0:
		return legs
	var road: Array[Dictionary] = _road_legs(net, a_img, b_img, RouteEdge.MODE_CARAVAN, CONNECTOR_KEY)["legs"]
	if road.is_empty() or _sum_km(road) <= float(off["km"]):
		return road
	legs.append(off)
	return legs


#Off leg to the nearest node of mask, the network path, off leg out; one straight off leg when no path joins them.
static func _road_legs(net: RouteNetwork, from_img: Vector2, to_img: Vector2, mask: int, rate_key: String) -> Dictionary:
	var a: int = net.nearest_node(MapSpace.img_to_map(from_img), mask)
	var b: int = net.nearest_node(MapSpace.img_to_map(to_img), mask)
	var path_km: float = _network_km(net, a, b, mask) if a >= 0 and b >= 0 else -1.0
	var legs: Array[Dictionary] = []
	if path_km < 0.0:
		legs.append(_off_leg(&"off", rate_key, from_img, to_img, -1, -1))
		return {"legs": legs, "straight": true}
	var a_img: Vector2 = _node_img(net, a)
	var b_img: Vector2 = _node_img(net, b)
	_append_off(legs, rate_key, from_img, a_img, -1, a)
	if a != b:
		legs.append(_leg(&"road", rate_key, path_km, a, b, a_img, b_img))
	_append_off(legs, rate_key, b_img, to_img, b, -1)
	return {"legs": legs, "straight": false}


#Network km between two nodes for mask, cached; -1.0 when no path joins them.
static func _network_km(net: RouteNetwork, a: int, b: int, mask: int) -> float:
	if a == b:
		return 0.0
	var key: String = "%d:%d:%d" % [a, b, mask]
	if not _cache.has(key):
		var path: RoutePath = net.route(a, b, mask)
		_cache[key] = -1.0 if path == null or path.is_empty() else path.length_km
	return float(_cache[key])


static func _append_off(legs: Array[Dictionary], rate_key: String, p: Vector2, q: Vector2, na: int, nb: int) -> void:
	var leg: Dictionary = _off_leg(&"off", rate_key, p, q, na, nb)
	if float(leg["km"]) > 0.0:
		legs.append(leg)


static func _off_leg(mode: StringName, rate_key: String, p: Vector2, q: Vector2, na: int, nb: int) -> Dictionary:
	return _leg(mode, rate_key, MapConst.km(p.distance_to(q)) * OFF_NET_MULT, na, nb, p, q)


static func _leg(mode: StringName, rate_key: String, km_value: float, na: int, nb: int, p: Vector2,
		q: Vector2) -> Dictionary:
	return {"mode": mode, "rate_key": rate_key, "km": km_value, "minutes": minutes_for(km_value, rate_key),
		"from_node": na, "to_node": nb, "from_img": p, "to_img": q}


static func _node_img(net: RouteNetwork, id: int) -> Vector2:
	var n: RouteNode = net.node(id)
	return MapSpace.map_to_img(Vector2(n.pos.x, n.pos.z)) if n != null else Vector2.ZERO


static func _sum_km(legs: Array[Dictionary]) -> float:
	var total: float = 0.0
	for leg: Dictionary in legs:
		total += float(leg["km"])
	return total


static func _result(ok: bool, reason: String, legs: Array[Dictionary]) -> Dictionary:
	var minutes: int = 0
	for leg: Dictionary in legs:
		minutes += int(leg["minutes"])
	return {"ok": ok, "reason": reason, "km": _sum_km(legs), "minutes": minutes, "legs": legs}
