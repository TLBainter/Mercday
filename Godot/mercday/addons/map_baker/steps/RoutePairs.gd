@tool
class_name RoutePairs extends MapBakeStep

#Resolves the trade route names to nodes and lists the pairs in MC order: authored, then nearest-neighbour auto pairs.

const STAGE := 5
const HELPER_REV := 1
const TJ_KEY := "src/map-paths-trade.json"
const NATIONS_KEY := "src/map-nations.json"
const BAD_NATION_NAME := "Cyfrolaef"
const KNN: int = 2
const KNN_PX: float = 520.0


func _init() -> void:
	step_name = &"RoutePairs"
	stage = STAGE
	inputs = PackedStringArray([TJ_KEY, "settlements", "labels", "block_nation", NATIONS_KEY])
	outputs = PackedStringArray(["route_pairs"])


func run(ctx: MapBakeContext) -> bool:
	var tj: Variant = ctx.get_value(TJ_KEY)
	var sets: Variant = ctx.get_value("settlements")
	var labels: Variant = ctx.get_value("labels")
	var nat: Image = ctx.get_image("block_nation")
	if not (tj is Dictionary) or not (sets is Dictionary) or not (labels is MapLabelSet) or nat == null \
			or nat.get_size() != Vector2i(MapConst.BLOCKS_X, MapConst.BLOCKS_Y):
		return ctx.fail("RoutePairs: trade json, settlements, labels or block_nation missing or of the wrong size")
	var routes: Array = (tj as Dictionary).get("routes", [])
	var no_auto: Array = (tj as Dictionary).get("noAuto", [])
	var rows: Dictionary = RouteNodes.row_index((sets as Dictionary).get("settlements", []))
	var labs: Dictionary = RouteNodes.label_index(labels as Resource)
	var bad: int = _bad_id(ctx.get_value(NATIONS_KEY))
	var nat_data: PackedByteArray = nat.get_data()
	var nodes: Array = []
	var by_name: Dictionary = {}
	var by_key: Dictionary = {}
	var misses: PackedStringArray = PackedStringArray()
	var dropped: PackedStringArray = PackedStringArray()
	var ends: Array = []
	for ri: int in routes.size():
		var pair_ix: Array = []
		for side: String in ["a", "b"]:
			var name: String = String((routes[ri] as Dictionary).get(side, ""))
			if name.begins_with("@") and RouteNodes.parse_at(name).x < 0:
				return ctx.fail("RoutePairs: route %d has a bad point '%s'" % [ri, name])
			if not by_name.has(name):
				by_name[name] = _add_node(name, rows, labs, nodes, by_key, misses, dropped, bad, nat_data, no_auto)
			pair_ix.append(by_name[name])
		ends.append(pair_ix)
	if not misses.is_empty():
		return ctx.fail("RoutePairs: %d unresolved names: %s" % [misses.size(), ", ".join(misses)])
	var pairs: Array = []
	var seen: Dictionary = {}
	for ri: int in ends.size():
		var a: int = ends[ri][0]
		var b: int = ends[ri][1]
		if a < 0 or b < 0 or a == b or seen.has(_key(a, b)):
			continue
		seen[_key(a, b)] = true
		pairs.append(_pair(nodes, a, b, false, ri))
	var authored: int = pairs.size()
	for p: Vector2i in knn_pairs(nodes, KNN, KNN_PX):
		if seen.has(_key(p.x, p.y)) or (nodes[p.x] as Dictionary)["no_auto"] or (nodes[p.y] as Dictionary)["no_auto"]:
			continue
		seen[_key(p.x, p.y)] = true
		pairs.append(_pair(nodes, p.x, p.y, true, -1))
	var manual: int = pairs.filter(func(p: Dictionary) -> bool: return p["manual"]).size()
	var na_misses: Array = []
	var na_owners: Array = no_auto_owners(no_auto, rows, na_misses)
	ctx.put_json("route_pairs", {"version": 1, "nodes": nodes, "pairs": pairs, "misses": Array(misses),
		"dropped": Array(dropped), "no_auto_owners": na_owners, "no_auto_misses": na_misses})
	ctx.log("RoutePairs: pairs %d authored %d auto %d manual %d misses %d dropped %d no_auto %d" % [pairs.size(),
		authored, pairs.size() - authored, manual, misses.size(), dropped.size(), na_owners.size()])
	return not ctx.failed


#Owner ids (> 0, unique, ascending) of the settlement rows the TJ noAuto names resolve to; unknown names join misses.
static func no_auto_owners(names: Array, rows: Dictionary, misses: Array) -> Array:
	var out: Array = []
	for nm: Variant in names:
		if not rows.has(String(nm)):
			misses.append(String(nm))
			continue
		var own: int = int((rows[String(nm)] as Dictionary).get("owner", 0))
		if own > 0 and not out.has(own):
			out.append(own)
	out.sort()
	return out


#Each non-point node pairs with its k nearest non-point nodes closer than max_px; a < b, unique, ascending.
static func knn_pairs(nodes: Array, k: int, max_px: float) -> Array[Vector2i]:
	var seen: Dictionary = {}
	for i: int in nodes.size():
		var ni: Dictionary = nodes[i]
		if String(ni["kind"]) == "point":
			continue
		var near: Array = []
		for o: int in nodes.size():
			var no: Dictionary = nodes[o]
			if o == i or String(no["kind"]) == "point":
				continue
			var d: float = Vector2(float(int(no["x"]) - int(ni["x"])), float(int(no["z"]) - int(ni["z"]))).length()
			if d < max_px:
				near.append([d, o])
		near.sort_custom(func(u: Array, v: Array) -> bool: return u[0] < v[0] or (u[0] == v[0] and u[1] < v[1]))
		for n: int in mini(k, near.size()):
			var o: int = near[n][1]
			seen[Vector2i(mini(i, o), maxi(i, o))] = true
	var out: Array[Vector2i] = []
	for p: Vector2i in seen:
		out.append(p)
	out.sort_custom(func(u: Vector2i, v: Vector2i) -> bool: return u.x < v.x or (u.x == v.x and u.y < v.y))
	return out


#Node index for a name, -1 when dropped, -2 when unresolved (the name joins misses).
func _add_node(name: String, rows: Dictionary, labs: Dictionary, nodes: Array, by_key: Dictionary,
		misses: PackedStringArray, dropped: PackedStringArray, bad: int, nat: PackedByteArray, no_auto: Array) -> int:
	var n: Dictionary = RouteNodes.resolve(name, rows, labs)
	if n.is_empty():
		misses.append(name)
		return -2
	var cell: int = clampi(int(n["z"]) >> 1, 0, MapConst.BLOCKS_Y - 1) * MapConst.BLOCKS_X \
			+ clampi(int(n["x"]) >> 1, 0, MapConst.BLOCKS_X - 1)
	if bad > 0 and (nat[cell] & 0x7F) == bad:
		dropped.append(name)
		return -1
	if by_key.has(n["key"]):
		return by_key[n["key"]]
	n["no_auto"] = no_auto.has(name)
	by_key[n["key"]] = nodes.size()
	nodes.append(n)
	return nodes.size() - 1


static func _pair(nodes: Array, a: int, b: int, auto: bool, route: int) -> Dictionary:
	var manual: bool = String((nodes[a] as Dictionary)["name"]).begins_with("@") \
			or String((nodes[b] as Dictionary)["name"]).begins_with("@")
	return {"a": a, "b": b, "auto": auto, "manual": manual, "route": route}


static func _key(a: int, b: int) -> int:
	return mini(a, b) * 100000 + maxi(a, b)


static func _bad_id(nations: Variant) -> int:
	if not (nations is Dictionary):
		return 0
	for n: Variant in (nations as Dictionary).get("nations", []):
		if String((n as Dictionary).get("name", "")).contains(BAD_NATION_NAME):
			return int((n as Dictionary).get("id", 0))
	return 0
