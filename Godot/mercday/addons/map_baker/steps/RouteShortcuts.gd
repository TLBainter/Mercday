@tool
class_name RouteShortcuts extends MapBakeStep

#Foot connectors between nearby road nodes: the WalkGround search between two nodes that no road edge joins, kept when its
#standard foot price in each direction beats the road route by MIN_SAVING_KM. The gate hook stays unset, so walls are closed;
#rail beds are path ground on the level. A connector never touches a deck cell between its ends or a block of the nation
#named in BakeBridges.BAD_NATION_NAME, so every connector holds whatever state the gates are in.

const STAGE := 5
const HELPER_REV := 4
const OUT_KEY := "route_shortcuts"
const NATIONS_KEY := "src/map-nations.json"
const MIN_SAVING_KM: float = 20.0
const MAX_SPAN_KM: float = 75.0
const SNAP: float = 0.001


func _init() -> void:
	inputs = PackedStringArray(["route_network", "block_level"])
	var opt: PackedStringArray = PackedStringArray([NATIONS_KEY])
	for key: String in WalkGround.KEYS:
		if key != "block_level":
			opt.append(key)
	optional = opt
	outputs = PackedStringArray([OUT_KEY])


func run(ctx: MapBakeContext) -> bool:
	var net: RouteNetwork = ctx.get_value("route_network") as RouteNetwork
	var level: Image = ctx.get_image("block_level")
	if net == null or level == null:
		return ctx.fail("RouteShortcuts: route_network or block_level missing")
	var grids: Dictionary = {}
	for key: String in WalkGround.KEYS:
		var img: Image = ctx.get_image(key)
		if img != null and img.get_size() == level.get_size():
			grids[key] = img.get_data()
	var ground: WalkGround = WalkGround.new(grids, level.get_width(), level.get_height())
	var deck: PackedByteArray = grids.get("bridge_occ", PackedByteArray()) as PackedByteArray
	var t0: int = Time.get_ticks_msec()
	var doc: Dictionary = build(net, ground, deck, BakeBridges.bad_nation(ctx.get_value(NATIONS_KEY)))
	ctx.put_json(OUT_KEY, doc)
	var stats: Vector3 = saving_stats(doc)
	ctx.log("shortcuts %d in %d ms, saving km min %.1f mean %.1f max %.1f" % [int(doc["count"]),
		Time.get_ticks_msec() - t0, stats.x, stats.y, stats.z])
	return true


#The route_shortcuts document for net over ground; deck is the bridge_occ bytes, bad_nation 0 excludes no nation.
static func build(net: RouteNetwork, ground: WalkGround, deck: PackedByteArray, bad_nation: int) -> Dictionary:
	var foot: RouteGraph = net.graph(RouteEdge.MODE_FOOT)
	var search: GridWalkSearch = ground.search()
	var ends: PackedInt32Array = road_nodes(net, ground)
	var rows: Array = []
	for i: int in ends.size():
		var u: int = ends[i]
		var road: PackedFloat64Array = foot.distances(u)
		var near: PackedInt32Array = foot.neighbours(u)
		var pu: Vector2 = node_img(net, u)
		for k: int in range(i + 1, ends.size()):
			var v: int = ends[k]
			if is_inf(road[v]) or near.has(v):
				continue
			var pv: Vector2 = node_img(net, v)
			var span: float = MapConst.km(pu.distance_to(pv))
			if span > MAX_SPAN_KM or road[v] - span < MIN_SAVING_KM:
				continue
			var row: Dictionary = connector(search, ground, deck, bad_nation, u, v, pu, pv)
			if row.is_empty():
				continue
			var saving: float = road[v] - maxf(FootCost.price(row["ab"], false), FootCost.price(row["ba"], false))
			if saving < MIN_SAVING_KM:
				continue
			row["saving_km"] = snappedf(saving, SNAP)
			rows.append(row)
	return {"version": 1, "count": rows.size(), "min_saving_km": MIN_SAVING_KM, "connectors": rows}


#Foot nodes off bridges, one per block in id order.
static func road_nodes(net: RouteNetwork, ground: WalkGround) -> PackedInt32Array:
	var seen: Dictionary = {}
	var out: PackedInt32Array = PackedInt32Array()
	for n: RouteNode in net.nodes:
		if n == null or n.kind == RouteNode.Kind.BRIDGE or net.edges_of(n.id, RouteEdge.MODE_FOOT).is_empty():
			continue
		var cell: Vector2i = MapSpace.img_to_block(node_img(net, n.id))
		if not on_grid(ground, cell) or seen.has(cell):
			continue
		seen[cell] = true
		out.append(n.id)
	return out


#The walk from node u to node v as a route_shortcuts row, or {} when no walk exists or it touches an excluded block.
static func connector(search: GridWalkSearch, ground: WalkGround, deck: PackedByteArray, bad_nation: int, u: int,
		v: int, pu: Vector2, pv: Vector2) -> Dictionary:
	var walk: Dictionary = search.find(MapSpace.img_to_block(pu), MapSpace.img_to_block(pv))
	if not bool(walk["ok"]):
		return {}
	var cells: PackedVector2Array = walk["pts"]
	var lut: PackedFloat32Array = MapSpace.ground_y_lut()
	var flat: Array = []
	var ys: Array = []
	var km: float = 0.0
	var prev: Vector2 = pu
	for i: int in cells.size():
		var p: Vector2 = pu if i == 0 else (pv if i == cells.size() - 1 else cells[i])
		var b: Vector2i = MapSpace.img_to_block(cells[i])
		var j: int = b.y * ground.w + b.x
		if bad_nation > 0 and ground.nation_of(j) == bad_nation:
			return {}
		if i > 0 and i < cells.size() - 1 and j < deck.size() and deck[j] == WalkGround.DECK:
			return {}
		km += MapConst.km(prev.distance_to(p))
		prev = p
		flat.append(snappedf(p.x, SNAP))
		flat.append(snappedf(p.y, SNAP))
		ys.append(snappedf(lut[ground.level_of(j)], SNAP))
	var ab: Dictionary = snap_parts(walk["parts"] as Dictionary)
	var ba: Dictionary = ab.duplicate()
	ba[FootCost.UP] = ab[FootCost.DOWN]
	ba[FootCost.DOWN] = ab[FootCost.UP]
	return {"a": u, "b": v, "length_km": snappedf(km, SNAP), "pts": flat, "ys": ys, "ab": ab, "ba": ba}


#Every FootCost part key with its km, snapped.
static func snap_parts(parts: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for kind: String in FootCost.PARTS:
		out[kind] = snappedf(float(parts.get(kind, 0.0)), SNAP)
	return out


static func on_grid(ground: WalkGround, b: Vector2i) -> bool:
	return b.x >= 0 and b.y >= 0 and b.x < ground.w and b.y < ground.h


static func node_img(net: RouteNetwork, id: int) -> Vector2:
	var n: RouteNode = net.node(id)
	return MapSpace.map_to_img(Vector2(n.pos.x, n.pos.z)) if n != null else Vector2.ZERO


#Smallest, mean and largest saving_km of a route_shortcuts document; zero when it has no connector.
static func saving_stats(doc: Dictionary) -> Vector3:
	var rows: Array = doc.get("connectors", []) as Array
	if rows.is_empty():
		return Vector3.ZERO
	var lo: float = INF
	var hi: float = -INF
	var sum: float = 0.0
	for row: Variant in rows:
		var s: float = float((row as Dictionary)["saving_km"])
		lo = minf(lo, s)
		hi = maxf(hi, s)
		sum += s
	return Vector3(lo, sum / float(rows.size()), hi)
