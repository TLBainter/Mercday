@tool
class_name BakeVehicleZones extends MapBakeStep

#Vehicle wait zones to Baked/vehicle_zones.res: caravan junctions, bridges and road-rail crossings in map px.
#Zones closer than the sum of their radii merge: mean centre, radius enclosing every member disc (centre distance
#plus member radius), min kind plus mask / 8 (member kind bits), so every bridge span stays inside its zone.
#A road meeting a rail line only at a node both edges share (a station) is no crossing.
#No camp zones are stored; VehicleTimetable keeps night halts off every zone.
#Baked/crossing_points.res holds the crossing discs and Baked/bridge_spans.res the bridge discs, each kind merged only
#with itself.

const STAGE := 9
const HELPER_REV := 3
const JUNCTION_DEGREE := 3
const JUNCTION_R := 6.0
const BRIDGE_PAD := 4.0
const CROSSING_R := 6.0
const CELL := 32.0


func _init() -> void:
	inputs = PackedStringArray(["route_network", "rail_lines", "bridge_list", "settlements"])
	outputs = PackedStringArray(["vehicle_zones", "crossing_points", "bridge_spans"])


func run(ctx: MapBakeContext) -> bool:
	for key: String in inputs:
		if ctx.get_value(key) == null:
			return ctx.fail("BakeVehicleZones: %s missing" % key)
	var net: RouteNetwork = ctx.get_value("route_network") as RouteNetwork
	var bl: Variant = ctx.get_value("bridge_list")
	if net == null or not (bl is Dictionary):
		return ctx.fail("BakeVehicleZones: route_network or bridge_list unreadable")
	var raw: Array[Vector4] = []
	for n: RouteNode in net.nodes:
		if net.edges_of(n.id, RouteEdge.MODE_CARAVAN).size() >= JUNCTION_DEGREE:
			raw.append(Vector4(n.pos.x, n.pos.z, JUNCTION_R, MapVehicleZones.Kind.JUNCTION))
	var bridges: Array[Vector4] = _bridge_discs(bl as Dictionary)
	var crossings: Array[Vector4] = _crossings(net)
	raw.append_array(bridges)
	raw.append_array(crossings)
	var zones: MapVehicleZones = _zone_list(raw)
	var mixed: int = 0
	for i: int in zones.count():
		mixed += int(not (zones.mask_of(i) in [1, 2, 4]))
	var points: MapVehicleZones = _zone_list(crossings)
	var spans: MapVehicleZones = _zone_list(bridges)
	ctx.put_resource("vehicle_zones", zones)
	ctx.put_resource("crossing_points", points)
	ctx.put_resource("bridge_spans", spans)
	ctx.log("vehicle zones %d junctions %d bridges %d crossings %d mixed %d points %d spans %d" % [zones.count(),
		zones.count_kind(MapVehicleZones.Kind.JUNCTION), zones.count_kind(MapVehicleZones.Kind.BRIDGE),
		zones.count_kind(MapVehicleZones.Kind.CROSSING), mixed, points.count(), spans.count()])
	return not ctx.failed


#Crossing discs of net merged among themselves, as baked to Baked/crossing_points.res.
static func crossing_points(net: RouteNetwork) -> MapVehicleZones:
	return _zone_list(_crossings(net))


#Bridge discs of bridge_list merged among themselves, as baked to Baked/bridge_spans.res.
static func bridge_spans(bridge_list: Dictionary) -> MapVehicleZones:
	return _zone_list(_bridge_discs(bridge_list))


#One BRIDGE disc per bridge: map px centre, radius half the length plus BRIDGE_PAD.
static func _bridge_discs(bridge_list: Dictionary) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for b: Variant in bridge_list.get("bridges", []):
		var d: Dictionary = b
		var c: Vector2 = MapSpace.img_to_map(Vector2(float(d["cx"]), float(d["cz"])))
		out.append(Vector4(c.x, c.y, float(d["len"]) * 0.5 + BRIDGE_PAD, MapVehicleZones.Kind.BRIDGE))
	return out


static func _zone_list(raw: Array[Vector4]) -> MapVehicleZones:
	var zones: MapVehicleZones = MapVehicleZones.new()
	for z: Vector4 in _merge(raw):
		zones.data.append_array(PackedFloat32Array([z.x, z.y, z.z, z.w]))
	return zones


#One CROSSING zone per point where a caravan edge segment meets a train edge segment.
static func _crossings(net: RouteNetwork) -> Array[Vector4]:
	var grid: Dictionary = {}
	var rail: Array[Vector4] = []
	var rail_edge: PackedInt32Array = PackedInt32Array()
	for e: RouteEdge in net.edges:
		if e.allows(RouteEdge.MODE_TRAIN) and not e.allows(RouteEdge.MODE_CARAVAN) and e.curve != null:
			for i: int in range(1, e.curve.point_count):
				var p: Vector3 = e.curve.get_point_position(i - 1)
				var q: Vector3 = e.curve.get_point_position(i)
				rail.append(Vector4(p.x, p.z, q.x, q.z))
				rail_edge.append(e.id)
				for cell: Vector2i in _cells(Vector2(p.x, p.z), Vector2(q.x, q.z)):
					var row: PackedInt32Array = grid.get(cell, PackedInt32Array())
					row.append(rail.size() - 1)
					grid[cell] = row
	var out: Array[Vector4] = []
	for e: RouteEdge in net.edges:
		if not e.allows(RouteEdge.MODE_CARAVAN) or e.curve == null:
			continue
		for i: int in range(1, e.curve.point_count):
			var p3: Vector3 = e.curve.get_point_position(i - 1)
			var q3: Vector3 = e.curve.get_point_position(i)
			var p: Vector2 = Vector2(p3.x, p3.z)
			var q: Vector2 = Vector2(q3.x, q3.z)
			var seen: Dictionary = {}
			for cell: Vector2i in _cells(p, q):
				for k: int in grid.get(cell, PackedInt32Array()):
					if seen.has(k):
						continue
					seen[k] = true
					var hit: Variant = Geometry2D.segment_intersects_segment(p, q, Vector2(rail[k].x, rail[k].y),
						Vector2(rail[k].z, rail[k].w))
					if hit is Vector2 and not _at_shared_node(net, e, net.edge(rail_edge[k]), hit as Vector2):
						out.append(Vector4((hit as Vector2).x, (hit as Vector2).y, CROSSING_R, MapVehicleZones.Kind.CROSSING))
	return out


static func _at_shared_node(net: RouteNetwork, road: RouteEdge, rail: RouteEdge, h: Vector2) -> bool:
	for n: int in [road.a, road.b]:
		var pos: Vector3 = net.node(n).pos
		if (n == rail.a or n == rail.b) and h.distance_to(Vector2(pos.x, pos.z)) <= CROSSING_R:
			return true
	return false


static func _cells(p: Vector2, q: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for gx: int in range(floori(minf(p.x, q.x) / CELL), floori(maxf(p.x, q.x) / CELL) + 1):
		for gz: int in range(floori(minf(p.y, q.y) / CELL), floori(maxf(p.y, q.y) / CELL) + 1):
			out.append(Vector2i(gx, gz))
	return out


#Merges clusters of touching zones until no two zones are closer than the sum of their radii.
#Each zone keeps its raw members so a later pass unions raw centres, never an earlier mean.
static func _merge(raw: Array[Vector4]) -> Array[Vector4]:
	var zs: Array[Vector4] = raw.duplicate()
	var held: Array = raw.map(func(v: Vector4) -> Array: return [v])
	var before: int = -1
	while zs.size() != before:
		before = zs.size()
		var parent: PackedInt32Array = PackedInt32Array(range(zs.size()))
		for i: int in zs.size():
			for j: int in range(i + 1, zs.size()):
				var d: float = Vector2(zs[i].x, zs[i].y).distance_to(Vector2(zs[j].x, zs[j].y))
				if d < zs[i].z + zs[j].z:
					parent[_root(parent, j)] = _root(parent, i)
		var groups: Dictionary = {}
		for i: int in zs.size():
			var row: Array = groups.get(_root(parent, i), [])
			row.append_array(held[i])
			groups[_root(parent, i)] = row
		var next: Array[Vector4] = []
		var nh: Array = []
		for key: int in groups.keys():
			next.append(_union(groups[key]))
			nh.append(groups[key])
		zs = next
		held = nh
	return zs


static func _union(members: Array) -> Vector4:
	var c: Vector2 = Vector2.ZERO
	for m: Vector4 in members:
		c += Vector2(m.x, m.y) / float(members.size())
	var radius: float = 0.0
	var kind: float = INF
	var mask: int = 0
	for m: Vector4 in members:
		radius = maxf(radius, c.distance_to(Vector2(m.x, m.y)) + m.z)
		kind = minf(kind, m.w)
		mask |= 1 << int(m.w)
	return Vector4(c.x, c.y, radius, kind + float(mask) / 8.0)


static func _root(parent: PackedInt32Array, i: int) -> int:
	var r: int = i
	while parent[r] != r:
		r = parent[r]
	return r
