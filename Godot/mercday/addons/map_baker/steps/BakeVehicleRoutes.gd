@tool
class_name BakeVehicleRoutes extends MapBakeStep

#Ambient vehicle timetables to Baked/vehicle_routes.json: two nation coaches per road nation (two road halves), one
#pair coach per pair of nations sharing a caravan edge, two station shuttle trains. A coach repeats its walk every
#cycle: the walk rounded up to whole days plus a home rest. Conflicts are informational; coaches yield at runtime.
#Coaches turn only at sites (towns, stations, spur tips) with a dwell and ride a bridge at most twice, else fail.

const STAGE := 9
const HELPER_REV := 9
const DAY := 1440
const TURN_DWELL_MIN := 60
const ROUND_DAYS := 1
const REST_DAYS := 1
const TRAINS: Array = [["copper", "stn_Ushoroba_Station", "stn_Majii_Junction", "stn_Cypress_Junction",
	"stn_Bayoubend_Station", "stn_Cypress_Junction", "stn_Majii_Junction", "poi_marida_station"],
	["slate", "stn_Canopy_Junction", "stn_Alcazar_Central_Station", "stn_Sierra_Station"]]
const KEYS: PackedStringArray = ["id", "kind", "class", "nations", "livery", "path", "cum_km", "cycle_min",
	"offset_min", "seg", "holds"]


func _init() -> void:
	inputs = PackedStringArray(["route_network", "vehicle_zones", "rail_lines", "station_list", "bridge_list",
		"settlements", "rail_junctions", "block_level", "settle_level", "route_level", "river_mask"])
	outputs = PackedStringArray(["vehicle_routes"])


func run(ctx: MapBakeContext) -> bool:
	for key: String in inputs:
		if ctx.get_value(key) == null:
			return ctx.fail("BakeVehicleRoutes: %s missing" % key)
	var wet: PackedByteArray = VehicleJoins.wet_grid(RouteLand.levels(ctx, true), ctx.get_image("river_mask"))
	var net: RouteNetwork = ctx.get_value("route_network") as RouteNetwork
	var zones: MapVehicleZones = ctx.get_value("vehicle_zones") as MapVehicleZones
	var sets: Variant = ctx.get_value("settlements")
	if net == null or zones == null or not (sets is Dictionary):
		return ctx.fail("BakeVehicleRoutes: route_network, vehicle_zones or settlements unreadable")
	var caps: Dictionary = {}
	var temples: Dictionary = {}
	for row: Variant in (sets as Dictionary).get("settlements", []):
		var d: Dictionary = row
		var node: int = net.node_for_settlement(StringName(String(d.get("id", ""))))
		if String(d.get("kind", "")) == "capital" and node >= 0:
			caps[int(d.get("nation", 0))] = node
		if String(d.get("kind", "")) == RouteTemples.KIND and node >= 0: temples[node] = true
	var own: PackedInt32Array = VehicleWalks.owners(net, caps)
	var spur: Dictionary = VehicleWalks.spurs(net)
	var shrine: Dictionary = VehicleWalks.shrine_chains(net, PackedInt32Array(), temples)
	var groups: Dictionary = {}
	var caravan: int = 0
	for e: RouteEdge in net.edges:
		if (e.mode_mask & RouteEdge.MODE_CARAVAN) == 0 or shrine.has(e.id):
			continue
		caravan += 1
		var lo: int = mini(own[e.a], own[e.b])
		if lo == 0: return ctx.fail("BakeVehicleRoutes: caravan edge %d reaches no nation capital by road" % e.id)
		var key: int = lo if lo == maxi(own[e.a], own[e.b]) else lo * 100 + maxi(own[e.a], own[e.b])
		var row: PackedInt32Array = groups.get(key, PackedInt32Array())
		row.append(e.id)
		groups[key] = row
	var routes: Array[Dictionary] = []
	var covered: Dictionary = {}
	var keys: Array = groups.keys()
	keys.sort()
	for n: int in keys:
		if caps.has(n):
			var tint: String = "#" + MapNations.label_color(n).to_html(false)
			for half: PackedInt32Array in VehicleWalks.split_halves(net, groups[n]):
				_coach(net, routes, covered, half, _start(net, half, caps[n]), ["nation", [n], tint], temples, wet)
	for key: int in keys:
		var pa: int = floori(key / 100.0)
		var pb: int = key % 100
		if key >= 100 and caps.has(pa) and caps.has(pb):
			var req: PackedInt32Array = VehicleWalks.pair_req(net, groups[key], caps[pa], caps[pb])
			_coach(net, routes, covered, req, caps[pa], ["pair", [pa, pb], "wood"], temples, wet)
	var coaches: int = routes.size()
	var bad: int = routes.reduce(func(s: int, r: Dictionary) -> int: return s + int(r.get("bad_turns", 0)), 0)
	var rides: int = routes.reduce(func(s: int, r: Dictionary) -> int: return maxi(s, int(r.get("rides", 0))), 0)
	if bad > 0 or rides > 2:
		return ctx.fail("BakeVehicleRoutes: %d coach U-turns off a site, a bridge ridden %d times" % [bad, rides])
	var rj: Variant = ctx.get_value("rail_junctions")
	var curves: Array = (rj as Dictionary).get("curves", []) if rj is Dictionary else []
	for t: Array in TRAINS:
		if not _train(net, routes, t, (ctx.get_value("station_list") as Dictionary).get("stops", []), curves):
			return ctx.fail("BakeVehicleRoutes: no rail path for the %s train" % t[0])
	var clashes: int = _schedule(routes, zones)
	if clashes < 0:
		return ctx.fail("BakeVehicleRoutes: a coach has no walk")
	for eid: int in shrine: covered.erase(eid)
	var pct: float = 100.0 * covered.size() / float(maxi(caravan, 1))
	var tips: Array = []
	for t: Vector2 in VehicleWalks.tips(net): tips.append_array([snappedf(t.x, 0.001), snappedf(t.y, 0.001)])
	ctx.put_json("vehicle_routes", {"version": 1, "km_per_px": MapConst.KM_PER_PX, "bridge_rides_max": rides,
		"period_min": MapVehicleConst.PERIOD_MIN, "vehicles": routes.map(_out), "zones": zones.count(),
		"conflicts": clashes, "road_covered": snappedf(pct, 0.01), "spur_edges": spur.size(), "spur_tips": tips})
	ctx.log(("vehicle routes %d coaches %d trains %d conflicts %d road_covered %.1f%% period_days %d off_site_turns %d"
		+ " bridge_rides_max %d") % [routes.size(), coaches, routes.size() - coaches, clashes, pct,
		floori(MapVehicleConst.PERIOD_MIN / float(DAY)), bad, rides])
	if not spur.is_empty():
		ctx.log("coach spurs %d dead-end road edges ridden to the tip" % spur.size())
	var one: Callable = func(t: int) -> bool: return net.edges_of(t, RouteEdge.MODE_CARAVAN).size() == 1
	ctx.log("vehicle routes: shrine chains %d edges %d" % [temples.keys().filter(one).size(), shrine.size()])
	if covered.size() < caravan:
		return ctx.fail("BakeVehicleRoutes: coverage %.1f" % pct)
	return not ctx.failed


#Builds each coach walk, sets its cycle to the walk in whole ROUND_DAYS plus REST_DAYS at home, solves offsets
#and returns the conflict count; -1 when a coach has no walk.
static func _schedule(routes: Array[Dictionary], zones: MapVehicleZones) -> int:
	var kpm: float = MapVehicleConst.km_per_min("coach")
	for r: Dictionary in routes:
		if r["kind"] != "coach":
			continue
		var stops: Array[Dictionary] = VehicleTimetable.span_stops(
			VehicleTimetable.zone_spans(r["path"], r["cum_km"], zones))
		stops.append_array(VehicleTimetable.turn_stops(r["path"], r["cum_km"], TURN_DWELL_MIN))
		var cum: PackedFloat32Array = PackedFloat32Array(r["cum_km"])
		var walk: PackedFloat32Array = VehicleTimetable.build(cum, stops, kpm, true, 0)
		if walk.is_empty():
			return -1
		var e: float = VehicleTimetable.end_minute(walk)
		var cycle: int = (ceili(e / float(ROUND_DAYS * DAY)) * ROUND_DAYS + REST_DAYS) * DAY
		r["seg"] = VehicleTimetable.build(cum, stops, kpm, true, cycle)
		r["cycle_min"] = cycle
		r["holds"] = VehicleTimetable.holds(r["seg"])
	VehicleScheduleCheck.solve(routes, zones)
	return VehicleScheduleCheck.conflicts(routes, zones, MapVehicleConst.PERIOD_MIN, MapVehicleConst.STEP_CHECK_MIN)


#Postman walk over req from start, temple dead-end chains cut; marks the caravan edges ridden, appends the row.
static func _coach(net: RouteNetwork, routes: Array[Dictionary], covered: Dictionary, req: PackedInt32Array, start: int,
		info: Array, temples: Dictionary, wet: PackedByteArray) -> void:
	var ids: PackedInt32Array = VehicleWalks.postman_edges(net, req, start, temples)
	for eid: int in ids:
		covered[eid] = true
	var f: Vector2i = VehicleWalks.faults(net, ids, start)
	_add(routes, "coach", info, VehicleJoins.polyline_edges(net, ids, start, wet)).merge({"bad_turns": f.x, "rides": f.y})


#Train shuttle over its rail walk spliced through the junction curves, dwelling at each station it passes.
static func _train(net: RouteNetwork, routes: Array[Dictionary], t: Array, stops: Array, curves: Array) -> bool:
	var walk: PackedVector2Array = train_walk(net, t)
	if walk.is_empty(): return false
	var r: Dictionary = _add(routes, "train", ["train", [], t[0]],
		MapRailJunctions.splice(walk, curves, MapSpace.map_to_img(Vector2.ZERO)))
	var seg: PackedFloat32Array = VehicleTimetable.shuttle(MapTrainConsist.stops_km(r, stops, PackedStringArray(t.slice(1))),
		MapVehicleConst.km_per_min("train"), MapVehicleConst.DWELL_TRAIN_MIN)
	r["seg"] = seg
	r["cycle_min"] = ceili(VehicleTimetable.end_minute(seg))
	r["holds"] = VehicleTimetable.holds(seg)
	return true


#Unspliced rail polyline (map px) of a TRAINS row over its legs; empty when a leg has no rail path.
static func train_walk(net: RouteNetwork, t: Array) -> PackedVector2Array:
	var ids: PackedInt32Array = PackedInt32Array()
	for i: int in range(2, t.size()):
		var p: RoutePath = net.route(net.node_for_settlement(StringName(t[i - 1])),
			net.node_for_settlement(StringName(t[i])), RouteEdge.MODE_TRAIN)
		if p.is_empty():
			return PackedVector2Array()
		ids.append_array(p.edge_ids)
	return VehicleJoins.polyline_edges(net, ids, net.node_for_settlement(StringName(t[1])))


static func _add(routes: Array[Dictionary], kind: String, info: Array, pts: PackedVector2Array) -> Dictionary:
	var path: Array = []
	var cum: Array = []
	for i: int in pts.size():
		path.append_array([pts[i].x, pts[i].y])
		cum.append(0.0 if i == 0 else float(cum[i - 1]) + MapConst.km(pts[i].distance_to(pts[i - 1])))
	var r: Dictionary = {"id": routes.size(), "kind": kind, "class": info[0], "nations": info[1], "livery": info[2],
		"path": path, "cum_km": cum, "cycle_min": 0, "offset_min": 0, "seg": PackedFloat32Array(), "holds": []}
	routes.append(r)
	return r


static func _out(r: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in KEYS:
		out[key] = r[key]
	for key: String in ["path", "cum_km", "seg"]:
		out[key] = Array(r[key]).map(func(v: float) -> float: return snappedf(v, 0.001))
	out["holds"] = Array(r["holds"])
	return out


static func _start(net: RouteNetwork, half: PackedInt32Array, capital: int) -> int:
	var best: int = -1
	for eid: int in half:
		for n: int in [net.edge(eid).a, net.edge(eid).b]:
			if n == capital:
				return capital
			if net.node(n).kind == RouteNode.Kind.SETTLEMENT and (best < 0 or n < best):
				best = n
	return best if best >= 0 else (net.edge(half[0]).a if not half.is_empty() else capital)
