class_name GuildRailLinkCases

#Hall rail branch: nations without track, plans near trunks in three nations, reserve-only, build, the train
#measure from the hall, removal, the Train Station completion, the hall marker and the untouched baked network file.

#Reserve origins near a trunk; a nation's nearest legal area origin within SEARCH_TRIES stands in when one fails.
const FIXTURES: Dictionary = {"Kathaya": Vector2i(3144, 1404), "Suorr": Vector2i(1982, 832), "Aerdis": Vector2i(3154, 1758)}
const SEARCH_TRIES: int = 24
const NO_TRACK: Array[String] = ["Vaernebo", "Buern", "Zukei"]
const FAR_STATION: String = "Dukstalon Memorial Station"


static func run(res: Dictionary) -> void:
	GuildHallState.clear()
	GuildRailLink.reset()
	var net: RouteNetwork = MapData.routes()
	if net == null or MapData.block_level() == null:
		TestFixtures.check(res, "the rail link has a baked network and levels to work on", false, "no bake")
		return
	var md5: String = FileAccess.get_md5(RouteNetwork.BAKED_PATH)
	_case_eligible(res)
	var sites: Dictionary = _case_plans(res)
	if sites.has("Kathaya"):
		_case_build(res, sites["Kathaya"])
		_case_found(res, sites["Kathaya"])
		_case_station(res, sites["Kathaya"])
	GuildHallState.clear()
	GuildRailLink.sync(MapData.routes())
	MapTerrainPatch.clear()
	TestFixtures.check(res, "route_network.res stays byte identical through build and remove",
		FileAccess.get_md5(RouteNetwork.BAKED_PATH) == md5, md5)


static func _case_eligible(res: Dictionary) -> void:
	var bad: PackedStringArray = PackedStringArray()
	for short_name: String in NO_TRACK:
		if GuildRailLink.eligible(GuildSites.nation_id(short_name)):
			bad.append(short_name)
	for short_name: String in FIXTURES:
		if not GuildRailLink.eligible(GuildSites.nation_id(short_name)):
			bad.append("not " + short_name)
	TestFixtures.check(res, "eligible is false without track and true in Kathaya, Suorr and Aerdis", bad.is_empty(),
		", ".join(bad))


#Plans at the fixture sites; returns nation name -> site that planned ok.
static func _case_plans(res: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for short_name: String in FIXTURES:
		var nation: int = GuildSites.nation_id(short_name)
		var site: Dictionary = _find_site(nation, FIXTURES[short_name])
		var p: Dictionary = GuildRailLink.plan(site) if not site.is_empty() else {"ok": false, "reason": "no site"}
		var ok: bool = bool(p["ok"]) and float(p.get("max_grade", INF)) <= RailGrade.MAX_GRADE + 1e-4
		TestFixtures.check(res, "plan is ok in %s within the grade limit" % short_name, ok,
			"origin %s join %s i %s len %s grade %.3f reason %s" % [str(site.get("origin")), str(p.get("join_line")),
			str(p.get("join_i")), str(p.get("length_px")), float(p.get("max_grade", -1.0)), str(p["reason"])])
		if ok:
			out[short_name] = site
	return out


static func _find_site(nation: int, near: Vector2i) -> Dictionary:
	var origins: Array[Vector2i] = [near]
	for a: Dictionary in GuildSites.areas(nation):
		origins.append_array(a["origins"])
	origins.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return x.distance_squared_to(near) < y.distance_squared_to(near))
	for i: int in mini(SEARCH_TRIES, origins.size()):
		var site: Dictionary = _site(origins[i], nation)
		if bool(GuildRailLink.plan(site)["ok"]):
			return site
	return _site(near, nation)


static func _site(origin: Vector2i, nation: int) -> Dictionary:
	var mid: Vector2 = Vector2(origin) + Vector2(MapTerrainPatch.RESERVE_PX) * 0.5
	var lv: int = MapData.level_at_img(mid)
	return {"origin": origin, "img": mid, "lo": lv, "hi": lv, "nation": nation}


static func _case_build(res: Dictionary, site: Dictionary) -> void:
	GuildHallState.clear()
	GuildHallState.place(site)
	var net: RouteNetwork = MapData.routes()
	var counts: Vector2i = Vector2i(net.nodes.size(), net.edges.size())
	var degree: int = _degree_sum(net)
	GuildRailLink.reserve()
	var reserved: bool = net.nodes.size() == counts.x and net.edges.size() == counts.y \
		and GuildRailLink.hall_station(net) < 0 and not bool(GuildHallState.link().get("built", true)) \
		and GuildRailLink.chunk_meshes().is_empty()
	TestFixtures.check(res, "reserve-only (built false) builds nothing", reserved,
		"nodes %d edges %d" % [net.nodes.size(), net.edges.size()])
	var built: bool = GuildRailLink.build()
	var hall: int = GuildRailLink.hall_station(MapData.routes())
	TestFixtures.check(res, "build adds the hall station and its train edges", built and hall >= 0
		and net.nodes.size() == counts.x + 1 and net.edges.size() > counts.y
		and not net.edges_of(hall, RouteEdge.MODE_TRAIN).is_empty() and not GuildRailLink.chunk_meshes().is_empty(),
		"hall %d nodes %d edges %d" % [hall, net.nodes.size(), net.edges.size()])
	var far: int = net.node_for_settlement(&"stn_Dukstalon_Memorial_Station")
	var far_img: Vector2 = MapSpace.map_to_img(Vector2(net.node(far).pos.x, net.node(far).pos.z)) if far >= 0 else Vector2.ZERO
	var m: Dictionary = RouteMeasure.measure(GuildHallState.img(), far_img, "train")
	var rail: Dictionary = {}
	for leg: Dictionary in m.get("legs", []):
		if leg["mode"] == &"rail":
			rail = leg
			break
	TestFixtures.check(res, "a train from the hall boards at the hall station", far >= 0 and bool(m["ok"])
		and not rail.is_empty() and int(rail["from_node"]) == hall,
		"to %s ok %s reason %s rail from %s" % [FAR_STATION, str(m["ok"]), str(m["reason"]), str(rail.get("from_node"))])
	var path: RoutePath = net.route(hall, far, RouteEdge.MODE_TRAIN) if far >= 0 and hall >= 0 else null
	TestFixtures.check(res, "the hall station routes onto the trunk network", path != null and not path.is_empty(),
		"km %.1f" % (path.length_km if path != null else -1.0))
	GuildRailLink.remove()
	TestFixtures.check(res, "remove restores the node and edge counts and the station edge lists",
		net.nodes.size() == counts.x and net.edges.size() == counts.y and _degree_sum(net) == degree
		and GuildRailLink.hall_station(net) < 0, "nodes %d edges %d" % [net.nodes.size(), net.edges.size()])


#Founding lays the branch only when the loadout has a Train Station.
static func _case_found(res: Dictionary, site: Dictionary) -> void:
	var net: RouteNetwork = MapData.routes()
	GuildHallState.clear()
	var founded: bool = GuildHallSetup.found(site, GuildHallSetup.LOADOUT_ONBOARDING)
	TestFixtures.check(res, "founding without a Train Station reserves the corridor and lays no track",
		founded and GuildHallState.is_placed() and bool(GuildHallState.link().get("ok", false))
		and not GuildRailLink.is_built() and GuildRailLink.hall_station(net) < 0, "%s" % [GuildHallState.link().get("reason")])
	GuildHallState.clear()
	founded = GuildHallSetup.found(site, GuildHallSetup.LOADOUT_DEFAULT)
	var hall: int = GuildRailLink.hall_station(net)
	TestFixtures.check(res, "founding with the Train Station lays the branch at once",
		founded and GuildRailLink.is_built() and hall >= 0 and not net.edges_of(hall, RouteEdge.MODE_TRAIN).is_empty(),
		"hall %d" % hall)
	GuildHallState.clear()
	GuildRailLink.sync(net)


#An onboarding hall shows its box and no track until the Train Station completes; a new game takes both away.
static func _case_station(res: Dictionary, site: Dictionary) -> void:
	var net: RouteNetwork = MapData.routes()
	GuildHallState.clear()
	GuildRailLink.sync(net)
	var holder: Node3D = Node3D.new()
	var layer: GuildRailLayer = GuildRailLayer.new()
	var marker: GuildHallMarker = GuildHallMarker.new()
	holder.add_child(layer)
	holder.add_child(marker)
	layer._ready()
	marker._ready()
	var counts: Vector2i = Vector2i(net.nodes.size(), net.edges.size())
	GuildHallSetup.found(site, GuildHallSetup.LOADOUT_ONBOARDING)
	TestFixtures.check(res, "onboarding founding shows the hall box and adds no track nodes, edges or layer meshes",
		marker.box() != null and layer.get_child_count() == 0 and GuildRailLink.hall_station(net) < 0
		and net.nodes.size() == counts.x and net.edges.size() == counts.y and not GuildRailLink.is_built(),
		"layer %d nodes %d" % [layer.get_child_count(), net.nodes.size()])
	var built: bool = GuildHallSetup.on_station_completed()
	var hall: int = GuildRailLink.hall_station(net)
	TestFixtures.check(res, "the Train Station completing lays the branch, its station and its layer meshes",
		built and GuildRailLink.is_built() and hall >= 0 and layer.get_child_count() > 0
		and GuildHallSetup.part_level(GuildHallSetup.PART_STATION) == 1, "hall %d layer %d" % [hall, layer.get_child_count()])
	TestFixtures.check(res, "a second Train Station completion keeps one branch",
		GuildHallSetup.on_station_completed() and net.nodes.size() == counts.x + 1, "nodes %d" % net.nodes.size())
	GuildHallSetup.reset()
	TestFixtures.check(res, "a new game removes the hall box, the track and the hall station",
		marker.box() == null and layer.get_child_count() == 0 and GuildRailLink.hall_station(net) < 0
		and net.nodes.size() == counts.x and net.edges.size() == counts.y, "nodes %d" % net.nodes.size())
	TestFixtures.check(res, "a Train Station completion with no hall placed does nothing",
		not GuildHallSetup.on_station_completed() and GuildHallState.link().is_empty(), "")
	GuildHallSetup.found(site, GuildHallSetup.LOADOUT_DEFAULT)
	TestFixtures.check(res, "default founding builds the branch and the layer meshes at once",
		GuildRailLink.is_built() and layer.get_child_count() > 0 and marker.box() != null, "")
	layer._exit_tree()
	marker._exit_tree()
	holder.free()
	GuildHallState.clear()
	GuildRailLink.sync(net)


static func _degree_sum(net: RouteNetwork) -> int:
	var total: int = 0
	for n: RouteNode in net.nodes:
		total += n.edge_ids.size() if n != null else 0
	return total
