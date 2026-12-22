@tool
class_name BakeVehicleRoutes extends MapBakeStep

#Ambient vehicle timetables to Baked/vehicle_routes.json: two nation coaches per road nation (two road halves), one
#pair coach per pair of nations sharing a caravan edge, two station shuttle trains and one airship loop. A coach
#repeats its walk every cycle: the walk rounded up to whole days plus a home rest. Conflicts are informational; coaches
#yield at runtime.
#Coaches turn only at sites (towns, stations, spur tips) with a dwell and ride a bridge at most twice, else fail.

const STAGE := 9
const HELPER_REV := 20
const DAY := 1440
const TURN_DWELL_MIN := 60
#Speed factor of an ambient coach inside a no-rest span.
const AMBIENT_CROSSING_SPEED_MULT: float = 2.0
#Halvings that place an approach span start on the band or zone edge.
const CROSSING_STEPS := 20
const ROUND_DAYS := 1
const REST_DAYS := 1
const TRAINS: Array = [["copper", "stn_Ushoroba_Station", "stn_Majii_Junction", "stn_Cypress_Junction",
	"stn_Bayoubend_Station", "stn_Cypress_Junction", "stn_Majii_Junction", "poi_marida_station"],
	["slate", "stn_Canopy_Junction", "stn_Alcazar_Central_Station", "stn_Sierra_Station"]]
const KEYS: PackedStringArray = ["id", "kind", "class", "nations", "livery", "path", "cum_km", "cycle_min",
	"offset_min", "seg", "holds"]
#The airship loop by city name; each city is the station whose name starts with it (a city row of that name wins).
const AIR_LOOP: PackedStringArray = ["Alcazar", "Voidela", "Loebleu", "Lavanta", "Canopy", "Anadol", "Fenwyn",
	"Bayoubend", "Cypress", "Majii", "Ushoroba", "Marida", "Sierra", "Bardsborough", "Dukstalon"]
const AIR_START_CLOCK := 360
#Turning arcs are sampled at most this many degrees apart and skipped under the smaller heading change.
const AIR_ARC_STEP_DEG := 10.0
const AIR_ARC_MIN_DEG := 2.0
#Flight corners (map px) by departure city: the leg out of that city turns through them in order on its way to the next
#stop, so the loop passes the flight check against the MapNoFly nations.
const AIR_CORNERS: Dictionary = {
	"Voidela": [Vector2(3292, 621)],
	"Loebleu": [Vector2(3049, 485), Vector2(2888, 304), Vector2(2777, 245), Vector2(2609, 237)],
	"Lavanta": [Vector2(2245, 554)],
	"Anadol": [Vector2(1911, 331)],
	"Fenwyn": [Vector2(1679, 586)],
	"Bayoubend": [Vector2(1278, 470), Vector2(1369, 591)],
	"Cypress": [Vector2(1100, 715)],
	"Marida": [Vector2(575, 875), Vector2(979, 715), Vector2(1100, 715), Vector2(1266, 779), Vector2(1666, 727),
		Vector2(1758, 767), Vector2(1839, 890), Vector2(1998, 964)],
	"Sierra": [Vector2(2063, 1372)],
	"Dukstalon": [Vector2(2235, 2006), Vector2(2478, 2028), Vector2(2582, 1981), Vector2(2651, 1890), Vector2(2651, 1763),
		Vector2(2502, 1286), Vector2(2661, 1083), Vector2(2569, 972), Vector2(2342, 885)],
}
#The flight check samples every AIR_CHECK_STEP_PX and passes AIR_CHECK_SLACK_PX inside the margin, which a fillet cuts.
const AIR_CHECK_STEP_PX := 0.5
const AIR_CHECK_SLACK_PX := 2.0
#Clearances past AIR_SEARCH_PX are not measured; border blocks are gathered in squares of AIR_CELL_BLOCKS a side.
const AIR_SEARCH_PX := 64.0
const AIR_CELL_BLOCKS := 16


func _init() -> void:
	inputs = PackedStringArray(["route_network", "vehicle_zones", "rail_lines", "station_list", "bridge_list",
		"settlements", "rail_junctions", "block_level", "settle_level", "route_level", "river_mask", "block_nation",
		"occupancy", "settle_owner", "fort_occ"])
	outputs = PackedStringArray(["vehicle_routes"])


func run(ctx: MapBakeContext) -> bool:
	for key: String in inputs:
		if ctx.get_value(key) == null:
			return ctx.fail("BakeVehicleRoutes: %s missing" % key)
	var lv: PackedByteArray = RouteLand.levels(ctx, true)
	var wet: PackedByteArray = VehicleJoins.wet_grid(lv, ctx.get_image("river_mask"))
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
	var occ: Image = ctx.get_image("occupancy")
	var owner: Image = ctx.get_image("settle_owner")
	var fort: Image = ctx.get_image("fort_occ")
	if occ == null or owner == null or fort == null:
		return ctx.fail("BakeVehicleRoutes: occupancy, settle_owner or fort_occ is not an image")
	var town: MapTownZone = MapTownZone.build(occ.get_data(), owner.get_data(), fort.get_data(), occ.get_width(),
		occ.get_height(), MapTownZone.city_table((sets as Dictionary).get("settlements", [])))
	var clashes: int = _schedule(routes, zones, town)
	if clashes < 0:
		return ctx.fail("BakeVehicleRoutes: a coach has no walk")
	var trains: int = routes.size() - coaches
	var loop: PackedVector2Array = air_stops((ctx.get_value("station_list") as Dictionary).get("stations", []),
		(sets as Dictionary).get("settlements", []))
	if loop.size() < AIR_LOOP.size():
		return ctx.fail("BakeVehicleRoutes: no station for airship city %s" % AIR_LOOP[loop.size()])
	var ship: Dictionary = _airship(routes, loop, lv, ctx.get_image("block_level").get_width())
	if int(ship["tight"]) > 0:
		return ctx.fail("BakeVehicleRoutes: %d airship corners leave no room for their turn" % int(ship["tight"]))
	if not _air_check(ctx, ship, ctx.get_image("block_nation")):
		return false
	for eid: int in shrine: covered.erase(eid)
	var pct: float = 100.0 * covered.size() / float(maxi(caravan, 1))
	var tips: Array = []
	for t: Vector2 in VehicleWalks.tips(net): tips.append_array([snappedf(t.x, 0.001), snappedf(t.y, 0.001)])
	ctx.put_json("vehicle_routes", {"version": 1, "km_per_px": MapConst.KM_PER_PX, "bridge_rides_max": rides,
		"period_min": MapVehicleConst.PERIOD_MIN, "vehicles": routes.map(_out), "zones": zones.count(),
		"conflicts": clashes, "road_covered": snappedf(pct, 0.01), "spur_edges": spur.size(), "spur_tips": tips})
	ctx.log(("vehicle routes %d coaches %d trains %d conflicts %d road_covered %.1f%% period_days %d off_site_turns %d"
		+ " bridge_rides_max %d") % [routes.size(), coaches, trains, clashes, pct,
		floori(MapVehicleConst.PERIOD_MIN / float(DAY)), bad, rides])
	_air_log(ctx, ship, loop.size())
	if not spur.is_empty():
		ctx.log("coach spurs %d dead-end road edges ridden to the tip" % spur.size())
	var one: Callable = func(t: int) -> bool: return net.edges_of(t, RouteEdge.MODE_CARAVAN).size() == 1
	ctx.log("vehicle routes: shrine chains %d edges %d" % [temples.keys().filter(one).size(), shrine.size()])
	if covered.size() < caravan:
		return ctx.fail("BakeVehicleRoutes: coverage %.1f" % pct)
	return not ctx.failed


#Builds each coach walk, sets its cycle to the walk in whole ROUND_DAYS plus REST_DAYS at home, solves offsets
#and returns the conflict count; -1 when a coach has no walk. Zone runs and the chords of bridge and crossing discs
#widened by CAMP_CLEAR_PX are crossed at AMBIENT_CROSSING_SPEED_MULT with no rest inside them. The town approach
#spans of each walk let a night rest in the band run on into the town zone; a night rest on a town zone run leaves
#at 06:00 from the run's exit edge. Coach path and cum_km are snapped to 0.001 first, as the stored rows are.
static func _schedule(routes: Array[Dictionary], zones: MapVehicleZones, town: MapTownZone = null) -> int:
	var kpm: float = MapVehicleConst.km_per_min("coach")
	var fast: float = AMBIENT_CROSSING_SPEED_MULT
	for r: Dictionary in routes:
		if r["kind"] != "coach":
			continue
		for key: String in ["path", "cum_km"]:
			r[key] = Array(r[key]).map(func(v: float) -> float: return snappedf(v, 0.001))
		var stops: Array[Dictionary] = VehicleTimetable.span_stops(
			VehicleTimetable.zone_spans(r["path"], r["cum_km"], zones))
		stops.append_array(VehicleTimetable.crossing_stops(r["path"], r["cum_km"], zones, MapVehicleConst.CAMP_CLEAR_PX))
		stops.append_array(VehicleTimetable.turn_stops(r["path"], r["cum_km"], TURN_DWELL_MIN))
		var cum: PackedFloat32Array = PackedFloat32Array(r["cum_km"])
		var runs: Array = _town_spans(r["path"], cum, town)
		var approach: PackedFloat32Array = runs[0]
		var zone: PackedVector2Array = runs[1]
		var walk: PackedFloat32Array = VehicleTimetable.build(cum, stops, kpm, true, 0, fast, approach, zone)
		if walk.is_empty():
			return -1
		var e: float = VehicleTimetable.end_minute(walk)
		var cycle: int = (ceili(e / float(ROUND_DAYS * DAY)) * ROUND_DAYS + REST_DAYS) * DAY
		r["seg"] = VehicleTimetable.build(cum, stops, kpm, true, cycle, fast, approach, zone)
		r["cycle_min"] = cycle
		r["holds"] = VehicleTimetable.holds(r["seg"])
	VehicleScheduleCheck.solve(routes, zones)
	return VehicleScheduleCheck.conflicts(routes, zones, MapVehicleConst.PERIOD_MIN, MapVehicleConst.STEP_CHECK_MIN)


#[approach spans as [from, to, ...] km, town zone runs as [from, to] km] of a coach path (flat x, z map px); both empty
#without a town zone. approach_spans reads the path at samples up to 1 px apart, so each start moves back to the edge
#it crosses: the band edge; each end is the first sample inside the zone. A zone run ends at its last sample inside
#the zone, and two runs joined by a stretch within BAND_PX are one run. Every span widens outward to the 0.001 km grid
#the stored seg uses, so a halt at a run start keeps its run once stored.
static func _town_spans(path: Array, cum: PackedFloat32Array, town: MapTownZone) -> Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	if town == null:
		return [out, PackedVector2Array()]
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(0, path.size() - 1, 2):
		pts.append(MapSpace.map_to_img(Vector2(float(path[i]), float(path[i + 1]))))
	for v: Vector2 in town.approach_spans(pts, cum):
		var from: float = _crossing(pts, cum, town, v.x, MapTownZone.BAND_PX)
		out.append_array(PackedFloat32Array([floorf(from * 1000.0) / 1000.0, ceilf(v.y * 1000.0) / 1000.0]))
	return [out, MapTownZone.snap_out(town.zone_spans(pts, cum), 1000.0)]


#First km before sample km w, within one sample step, whose distance to the town is at most px; w when the point one
#step back already is.
static func _crossing(pts: PackedVector2Array, cum: PackedFloat32Array, town: MapTownZone, w: float, px: float) -> float:
	var i: int = clampi(cum.bsearch(w), 1, cum.size() - 1)
	var seg_px: float = pts[i - 1].distance_to(pts[i])
	var lo: float = cum[i - 1]
	if seg_px > 1.0:
		lo = maxf(lo, w - (cum[i] - cum[i - 1]) / seg_px)
	if town.dist_px(_path_at(pts, cum, lo)) <= px:
		return w
	var hi: float = w
	for _k: int in CROSSING_STEPS:
		var mid: float = (lo + hi) * 0.5
		if town.dist_px(_path_at(pts, cum, mid)) <= px:
			hi = mid
		else:
			lo = mid
	return hi


static func _path_at(pts: PackedVector2Array, cum: PackedFloat32Array, w: float) -> Vector2:
	var i: int = clampi(cum.bsearch(w), 1, cum.size() - 1)
	var span: float = cum[i] - cum[i - 1]
	return pts[i - 1].lerp(pts[i], clampf((w - cum[i - 1]) / span, 0.0, 1.0) if span > 0.0 else 1.0)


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
	if r.has("alt_y"):
		out["alt_y"] = r["alt_y"]
	if r.has("alt_profile"):
		out["alt_profile"] = _stored_profile(r["alt_profile"])
	if r.has("arcs"):
		out["arcs"] = (r["arcs"] as Array).map(func(leg: Array) -> Array: return leg.map(
			func(t: Array) -> Array: return [snappedf(t[0], 0.001), snappedf(t[1], 0.001), t[2]]))
	return out


#A flight profile as the row stores it: every value rounded up to 0.1.
static func _stored_profile(alt: PackedFloat32Array) -> Array:
	return Array(alt).map(func(v: float) -> float: return float(ceilf(v * 10.0) / 10.0))


#Map px stop of each AIR_LOOP city in order from station_list stations and settlement rows; stops at the first city
#with no station, so a short result names the missing one.
static func air_stops(stations: Array, settlements: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for city: String in AIR_LOOP:
		var at: Variant = null
		for s: Variant in stations:
			var label: String = String((s as Dictionary).get("name", "")) if s is Dictionary else ""
			if at == null and (label == city or label.begins_with(city + " ")):
				at = Vector2(float(s["x"]), float(s["z"]))
		for row: Variant in settlements:
			var d: Dictionary = row as Dictionary if row is Dictionary else {}
			if at != null and String(d.get("name", "")) == city and String(d.get("kind", "")) != "station":
				at = Vector2(float(d["x"]), float(d["z"]))
		if at == null:
			return out
		out.append(MapSpace.img_to_map(at))
	return out


#Airship row over the stops and back to the first along air_path through AIR_CORNERS, flown along alt_profile
#(FlightProfile) with alt_y its rounded up top. "arcs" holds per leg the [km_from, km_to, sign] of each turn; "stops"
#(path index of each stop), "tight" (corners with no room for their fillet) and "alt_fit" (the FlightProfile result)
#feed the bake check and log and stay out of the output.
static func _airship(routes: Array[Dictionary], stops: PackedVector2Array, lv: PackedByteArray, width: int) -> Dictionary:
	var air: Dictionary = air_path(stops, air_corners())
	var pts: PackedVector2Array = air["path"]
	var r: Dictionary = _add(routes, "airship", ["airship", [], "copper"], pts)
	var cum: Array = r["cum_km"]
	var arcs: Array = []
	for leg: Array in air["turns"]:
		arcs.append(leg.map(func(t: Array) -> Array: return [float(cum[t[0]]), float(cum[t[1]]), t[2]]))
	r["arcs"] = arcs
	r["stops"] = air["stops"]
	r["tight"] = air["tight"]
	r["seg"] = air_seg(PackedFloat32Array(r["cum_km"]), air["stops"], MapVehicleConst.km_per_min("airship"),
		MapVehicleConst.AIRSHIP_DWELL_MIN)
	r["cycle_min"] = ceili(VehicleTimetable.end_minute(r["seg"]))
	r["offset_min"] = AIR_START_CLOCK
	r["holds"] = VehicleTimetable.holds(r["seg"])
	var pts_img := PackedVector2Array()
	for p: Vector2 in pts:
		pts_img.append(MapSpace.map_to_img(p))
	var stop_px := PackedFloat32Array()
	for idx: int in air["stops"]:
		stop_px.append(float(cum[idx]) / MapConst.KM_PER_PX)
	var fp: Dictionary = FlightProfile.profile(pts_img, stop_px, lv, width, float(MapConst.BLOCK_PX),
		MapSpace.ground_y_lut(), MapVehicleConst.air_rules(), true)
	var alt: PackedFloat32Array = fp["alt"]
	var top: float = -INF
	for v: float in alt:
		top = maxf(top, v)
	r["alt_profile"] = alt
	r["alt_fit"] = fp
	r["alt_y"] = mini(ceili(top), int(MapVehicleConst.AIRSHIP_ALT_MAX))
	return r


#AIR_CORNERS per leg of AIR_LOOP; empty for a city without corners.
static func air_corners() -> Array:
	var out: Array = []
	for city: String in AIR_LOOP:
		out.append(PackedVector2Array(AIR_CORNERS.get(city, [])))
	return out


#Closed airship path over stops: {path, stops (path index of each stop, the first repeated at the end), turns (per leg
#[path index from, path index to, sign] of each turn), tight}. After each stop an air_arc turns from the parked heading
#toward the first corner of corners[k] (or the next stop), an air_fillet rounds each corner and a straight line enters
#the stop; the first stop parks with the heading the last leg arrives with, found by repeating the loop until it stops
#changing. tight counts the corners whose fillet overruns the line before or after it.
static func air_path(stops: PackedVector2Array, corners: Array = []) -> Dictionary:
	var n: int = stops.size()
	var h0: float = (stops[0] - stops[n - 1]).angle()
	var out: Dictionary = {}
	for _pass: int in 8:
		var path: PackedVector2Array = PackedVector2Array([stops[0]])
		var at: PackedInt32Array = PackedInt32Array([0])
		var turns: Array = []
		var tight: int = 0
		var h: float = h0
		for k: int in n:
			var q: Vector2 = stops[(k + 1) % n]
			var way: PackedVector2Array = PackedVector2Array(corners[k]) if k < corners.size() else PackedVector2Array()
			way.append(q)
			var leg: Array = []
			var p: Vector2 = path[path.size() - 1]
			var arc: PackedVector2Array = air_arc(p, h, way[0])
			if not arc.is_empty():
				var from: int = path.size() - 1
				_air_append(path, arc)
				leg.append([from, path.size() - 1, 1.0 if Vector2.from_angle(h).cross(way[0] - p) >= 0.0 else -1.0])
			for c: int in way.size() - 1:
				var prev: Vector2 = path[path.size() - 1]
				var fil: PackedVector2Array = air_fillet(prev, way[c], way[c + 1])
				if fil.size() > 1:
					var cut: float = way[c].distance_to(fil[0])
					tight += 1 if cut > prev.distance_to(way[c]) + 1e-3 or cut > way[c].distance_to(way[c + 1]) + 1e-3 else 0
					var from: int = path.size() - 1 if fil[0].distance_to(prev) < 1e-3 else path.size()
					_air_append(path, fil)
					leg.append([from, path.size() - 1, signf((way[c] - prev).cross(way[c + 1] - way[c]))])
				else:
					_air_append(path, fil)
			h = (q - path[path.size() - 1]).angle()
			path.append(q)
			at.append(path.size() - 1)
			turns.append(leg)
		out = {"path": path, "stops": at, "turns": turns, "tight": tight}
		var done: bool = absf(wrapf(h - h0, -PI, PI)) < 1e-6
		h0 = h
		if done:
			break
	return out


#Points after p of a circle of AIRSHIP_TURN_RADIUS_PX tangent to heading h at p, on the side of q, up to the tangent
#point toward q, at most AIR_ARC_STEP_DEG apart; empty when q lies inside the circle or the turn is under AIR_ARC_MIN_DEG.
static func air_arc(p: Vector2, h: float, q: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var rad: float = MapVehicleConst.AIRSHIP_TURN_RADIUS_PX
	var to_q: Vector2 = q - p
	if absf(wrapf(to_q.angle() - h, -PI, PI)) < deg_to_rad(AIR_ARC_MIN_DEG):
		return out
	var s: float = 1.0 if Vector2.from_angle(h).cross(to_q) >= 0.0 else -1.0
	var c: Vector2 = p + Vector2.from_angle(h + s * PI / 2.0) * rad
	var dist: float = c.distance_to(q)
	if dist <= rad:
		return out
	var a0: float = h - s * PI / 2.0
	var beta: float = (q - c).angle() - s * atan2(sqrt(dist * dist - rad * rad), rad)
	var sweep: float = fposmod(s * (beta - a0), TAU)
	var steps: int = ceili(sweep / deg_to_rad(AIR_ARC_STEP_DEG))
	for k: int in range(1, steps + 1):
		out.append(c + Vector2.from_angle(a0 + s * sweep * k / steps) * rad)
	return out


#Fillet of radius AIRSHIP_TURN_RADIUS_PX at corner c between the lines a-c and c-b: the tangent point on a-c, then
#points at most AIR_ARC_STEP_DEG apart up to the tangent point on c-b; [c] alone when the turn is under AIR_ARC_MIN_DEG.
static func air_fillet(a: Vector2, c: Vector2, b: Vector2) -> PackedVector2Array:
	var u: Vector2 = (c - a).normalized()
	var v: Vector2 = (b - c).normalized()
	var turn: float = u.angle_to(v)
	if absf(turn) < deg_to_rad(AIR_ARC_MIN_DEG):
		return PackedVector2Array([c])
	var rad: float = MapVehicleConst.AIRSHIP_TURN_RADIUS_PX
	var t1: Vector2 = c - u * rad * tan(absf(turn) * 0.5)
	var centre: Vector2 = t1 + u.rotated(signf(turn) * PI / 2.0) * rad
	var a0: float = (t1 - centre).angle()
	var steps: int = ceili(absf(turn) / deg_to_rad(AIR_ARC_STEP_DEG))
	var out: PackedVector2Array = PackedVector2Array([t1])
	for k: int in range(1, steps + 1):
		out.append(centre + Vector2.from_angle(a0 + turn * k / steps) * rad)
	return out


#Appends pts to path, dropping each point within 1e-3 px of the point before it.
static func _air_append(path: PackedVector2Array, pts: PackedVector2Array) -> void:
	for p: Vector2 in pts:
		if path.is_empty() or path[path.size() - 1].distance_to(p) >= 1e-3:
			path.append(p)


#Fails the bake when a leg of the airship row passes over a MapNoFly nation or within MapNoFly.MARGIN_PX less
#AIR_CHECK_SLACK_PX of one; logs the least clearance of each leg that comes within AIR_SEARCH_PX of one.
static func _air_check(ctx: MapBakeContext, ship: Dictionary, nat_img: Image) -> bool:
	var nat: PackedByteArray = SettlementGrid.bytes_of(nat_img)
	var pts: PackedVector2Array = MapSpace.pairs(PackedFloat32Array(ship["path"]))
	var at: PackedInt32Array = ship["stops"]
	var cells: Dictionary = {}
	var least: float = MapNoFly.MARGIN_PX - AIR_CHECK_SLACK_PX
	for k: int in at.size() - 1:
		var leg: String = "%s>%s" % [AIR_LOOP[k], AIR_LOOP[(k + 1) % AIR_LOOP.size()]]
		var clr: Dictionary = air_clearance(pts, at[k], at[k + 1], nat, nat_img.get_width(), MapNoFly.NATIONS, cells)
		var parts: PackedStringArray = PackedStringArray()
		for id: int in MapNoFly.NATIONS:
			if not clr.has(id):
				continue
			var d: float = clr[id][0]
			var s: Vector2 = clr[id][1]
			if d < least:
				return ctx.fail("BakeVehicleRoutes: airship leg %s sample (%.1f, %.1f) %s nation %d, clearance %.1f px under %.1f"
					% [leg, s.x, s.y, "over" if d <= 0.0 else "near", id, d, least])
			parts.append("n%d %.1f" % [id, d])
		if not parts.is_empty():
			ctx.log("airship leg %s clearance px %s" % [leg, ", ".join(parts)])
	return true


#Least clearance in map px from the path points a..b to each nation of ids on the block nation bytes nat (width w):
#{id: [px, map px point on the path]} for each nation within AIR_SEARCH_PX; px is 0.0 when a sample taken every
#AIR_CHECK_STEP_PX lies over the nation. cells caches the border blocks per square between calls.
static func air_clearance(pts: PackedVector2Array, a: int, b: int, nat: PackedByteArray, w: int, ids: Array[int],
		cells: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var h: int = nat.size() / maxi(w, 1)
	var bp: float = float(MapConst.BLOCK_PX)
	var cpx: float = AIR_CELL_BLOCKS * bp
	var every: int = maxi(1, floori(cpx * 0.5 / AIR_CHECK_STEP_PX))
	for s: int in range(a + 1, b + 1):
		var p: Vector2 = MapSpace.map_to_img(pts[s - 1])
		var q: Vector2 = MapSpace.map_to_img(pts[s])
		var n: int = maxi(1, ceili(p.distance_to(q) / AIR_CHECK_STEP_PX))
		var near: Dictionary = {}
		for k: int in n + 1:
			var c: Vector2 = p.lerp(q, float(k) / n)
			var bx: int = floori(c.x / bp)
			var by: int = floori(c.y / bp)
			var id: int = int(nat[by * w + bx]) & MapData.NATION_MASK if bx >= 0 and by >= 0 and bx < w and by < h else 0
			if ids.has(id) and not (out.has(id) and float(out[id][0]) <= 0.0):
				out[id] = [0.0, MapSpace.img_to_map(c)]
			if k % every != 0 and k != n:
				continue
			for gy: int in range(floori((c.y - AIR_SEARCH_PX) / cpx), floori((c.y + AIR_SEARCH_PX) / cpx) + 1):
				for gx: int in range(floori((c.x - AIR_SEARCH_PX) / cpx), floori((c.x + AIR_SEARCH_PX) / cpx) + 1):
					near[Vector2i(gx, gy)] = true
		for g: Vector2i in near:
			if not cells.has(g):
				cells[g] = _air_edges(nat, w, h, g, ids)
			var e: PackedInt32Array = cells[g]
			for j: int in range(0, e.size(), 3):
				var o: Vector2 = Vector2(e[j] + 0.5, e[j + 1] + 0.5) * bp
				var on: Vector2 = Geometry2D.get_closest_point_to_segment(o, p, q)
				var d: float = maxf(0.0, o.distance_to(on) - bp * 0.5)
				if d <= AIR_SEARCH_PX and (not out.has(e[j + 2]) or d < float(out[e[j + 2]][0])):
					out[e[j + 2]] = [d, MapSpace.img_to_map(on)]
	return out


#Blocks of the square g (AIR_CELL_BLOCKS a side) that belong to a nation of ids and touch a block of another nation,
#as flat [x, y, id] triples.
static func _air_edges(nat: PackedByteArray, w: int, h: int, g: Vector2i, ids: Array[int]) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for y: int in range(maxi(0, g.y * AIR_CELL_BLOCKS), mini(h, (g.y + 1) * AIR_CELL_BLOCKS)):
		for x: int in range(maxi(0, g.x * AIR_CELL_BLOCKS), mini(w, (g.x + 1) * AIR_CELL_BLOCKS)):
			var j: int = y * w + x
			var id: int = int(nat[j]) & MapData.NATION_MASK
			if not ids.has(id):
				continue
			var edge: bool = x == 0 or y == 0 or x == w - 1 or y == h - 1
			if not edge:
				for o: int in [j - 1, j + 1, j - w, j + w]:
					edge = edge or o < 0 or o >= nat.size() or int(nat[o]) & MapData.NATION_MASK != id
			if edge:
				out.append_array(PackedInt32Array([x, y, id]))
	return out


#Seg quads from local minute 0 (06:00) at the first stop over the stop path indices at: a dwell at each stop, held to
#06:00 when the arrival falls in the night halt, flying on through the night; the last arrival holds to the next 06:00
#so the cycle is whole days.
static func air_seg(cum: PackedFloat32Array, at: PackedInt32Array, kpm: float, dwell: float) -> PackedFloat32Array:
	var seg: PackedFloat32Array = PackedFloat32Array()
	var t: float = 0.0
	for k: int in at.size() - 1:
		var a: float = cum[at[k]]
		var b: float = cum[at[k + 1]]
		var clock: float = fposmod(t + AIR_START_CLOCK, DAY)
		var night: bool = clock >= MapVehicleConst.NIGHT_HALT_FROM or clock < MapVehicleConst.NIGHT_HALT_TO
		var leave: float = maxf(t + dwell, ceilf(t / DAY) * DAY if night else 0.0)
		seg.append_array(PackedFloat32Array([t, leave, a, a]))
		t = leave + (b - a) / kpm
		seg.append_array(PackedFloat32Array([leave, t, a, b]))
	var end: float = ceilf(t / DAY) * DAY
	var last: float = cum[at[at.size() - 1]]
	if end > t + VehicleTimetable.EPS:
		seg.append_array(PackedFloat32Array([t, end, last, last]))
	return seg


#One summary line for the airship profile, then one line per stop with a FlightProfile flag.
static func _air_log(ctx: MapBakeContext, ship: Dictionary, stop_count: int) -> void:
	var fp: Dictionary = ship["alt_fit"]
	var alt: PackedFloat32Array = fp["alt"]
	var ground: PackedVector2Array = fp["ground"]
	var rows: PackedVector4Array = fp["stops"]
	var stop_h: PackedFloat32Array = fp["stop_h"]
	var stop_ground: PackedVector2Array = fp["stop_ground"]
	var cum: Array = ship["cum_km"]
	var length: float = float(cum.back()) / MapConst.KM_PER_PX
	var spacing: float = length / float(maxi(alt.size() - 1, 1))
	var floor_y: float = MapVehicleConst.AIRSHIP_FLOOR_Y
	var sea_y: float = MapSpace.height_to_y(MapConst.WATER_H)
	var lo: float = INF
	var hi: float = -INF
	var total: float = 0.0
	var over: float = 0.0
	var clear: float = INF
	var floors: int = 0
	var seas: int = 0
	var slope: float = 0.0
	var stored: Array = _stored_profile(alt)
	for k: int in alt.size():
		lo = minf(lo, alt[k])
		hi = maxf(hi, alt[k])
		total += alt[k]
		over += alt[k] - ground[k].x
		clear = minf(clear, alt[k] - ground[k].y)
		floors += 1 if alt[k] - ground[k].y - floor_y < 0.01 else 0
		seas += 1 if absf(ground[k].x - sea_y) < 0.01 else 0
		if k > 0:
			slope = maxf(slope, absf(float(stored[k]) - float(stored[k - 1])) / spacing)
	var counts: PackedInt32Array = [0, 0, 0]
	for row: Vector4 in rows:
		var fl: int = int(row.w)
		counts[0] += 1 if fl & FlightProfile.FLAG_SLOPE else 0
		counts[1] += 1 if fl & FlightProfile.FLAG_CLIPPED else 0
		counts[2] += 1 if fl & FlightProfile.FLAG_RAISED else 0
	var n: float = float(maxi(alt.size(), 1))
	ctx.log(("airship stops %d path_points %d loop_km %.1f cycle_days %d alt_y %d alt_samples %d alt_min %.1f"
		+ " alt_max %.1f alt_mean %.1f mean_over_ground %.1f min_clear %.1f floor_samples %d sea_samples %d"
		+ " max_slope %.3f slope_stops %d clipped_stops %d raised_stops %d") % [stop_count,
		(ship["path"] as Array).size() >> 1, float(cum.back()), floori(ship["cycle_min"] / float(DAY)), ship["alt_y"],
		alt.size(), lo, hi, total / n, over / n, clear, floors, seas, slope, counts[0], counts[1], counts[2]])
	var at: PackedInt32Array = ship["stops"]
	for m: int in rows.size():
		var row: Vector4 = rows[m]
		if int(row.w) == 0:
			continue
		ctx.log("airship stop %s px %.1f stop_y %.1f point_y %.1f approach_px %.1f depart_px %.1f raise %.1f" % [
			AIR_LOOP[m % AIR_LOOP.size()], float(cum[at[m]]) / MapConst.KM_PER_PX, stop_h[m],
			stop_ground[m].y + floor_y, row.x, row.y, row.z])


static func _start(net: RouteNetwork, half: PackedInt32Array, capital: int) -> int:
	var best: int = -1
	for eid: int in half:
		for n: int in [net.edge(eid).a, net.edge(eid).b]:
			if n == capital:
				return capital
			if net.node(n).kind == RouteNode.Kind.SETTLEMENT and (best < 0 or n < best):
				best = n
	return best if best >= 0 else (net.edge(half[0]).a if not half.is_empty() else capital)
