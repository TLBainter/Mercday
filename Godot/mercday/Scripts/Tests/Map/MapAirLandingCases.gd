class_name MapAirLandingCases extends RefCounted
#Baked airship landings (air_landings): file shape, clearance oracle, free mask, dock landings, rebuild, foot reach
#and the reader.

const KEY: String = "air_landings"
const HOME_NATION: int = 10
const SET: String = MapAirLandings.SET_ALL
const EDGE_SAMPLE: int = 64
const FOOT_PER_CLASS: int = 6
const CROSS_PER_SET: int = 4
const CLEAR_PAIRS: int = 300
const FILE_CAP_BYTES: int = 1048576
const EPS: float = 0.001


static func run(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, KEY):
		return
	var path: String = MapData.BAKED_DIR + MapAirLandings.FILE
	var bytes: int = FileAccess.get_file_as_bytes(path).size()
	TestFixtures.check(res, "air landings file under 1 MiB", bytes > 0 and bytes < FILE_CAP_BYTES, "%d bytes" % bytes)
	var t0: int = Time.get_ticks_msec()
	var air: MapAirLandings = MapAirLandings.load_baked()
	var load_ms: int = Time.get_ticks_msec() - t0
	var s: MapAirLandings.AirSet = air.air_set(SET) if air != null else null
	var shaped: bool = s != null and not s.landings.is_empty() and not s.vertices.is_empty() and not s.rows.is_empty()
	shaped = shaped and s.adj.size() == s.vertices.size()
	TestFixtures.check(res, "air landings load with landings, vertices and rows for the set", shaped,
		"set %s; load %d ms" % [SET, load_ms])
	if not shaped:
		return
	var nat_img: Image = MapData.baked_image(&"block_nation")
	var nat: PackedByteArray = SettlementGrid.bytes_of(nat_img)
	_case_oracle(res, s, SET, nat, nat_img.get_width())
	_case_free(res, s, SET)
	_case_docks(res, s)
	_case_rebuild(res, nat, nat_img.get_width())
	_case_foot(res, air)
	_case_reader(res, air)


#Every landing names a dock row and lies in the footprint of that row, outside the MapNoFly nations, one landing per
#dock; the guild no-fly list names the MapNoFly nations; nearest_dock picks a free dock and steps past a no-fly one.
static func _case_docks(res: Dictionary, s: MapAirLandings.AirSet) -> void:
	var ms: MapSettlements = MapSettlements.load_default()
	var hit: Image = MapData.baked_image(MapDocks.HIT_KEY)
	var outside: Array[String] = []
	var banned: Array[String] = []
	var seen: Dictionary = {}
	var ids: Dictionary = {}
	for i: int in MapDocks.docks(ms, hit):
		ids[String(ms.record(i).get("id", ""))] = i
	for l: Dictionary in s.landings:
		var at: Vector2 = l["pos"]
		var i: int = MapDocks.dock_of(at, hit, ms)
		if String(l["kind"]) != "dock" or i < 0 or int(ids.get(str(l["ref"]), -1)) != i:
			outside.append("%s %s dock %d" % [l["kind"], str(l["ref"]), i])
		if MapNoFly.NATIONS.has(MapData.nation_at_img(at)):
			banned.append(str(l["ref"]))
		seen[str(l["ref"])] = true
	var guild: Array[int] = []
	for id: int in range(1, MapNations.COUNT + 1):
		if GuildBuild.NO_AIRSHIP_NATIONS.has(MapNations.short_name_of(id)):
			guild.append(id)
	MapTestFixtures.rows(res, [
		["docks: city and capital rows of settlements.json", MapDocks.docks(ms).size() > 0, true],
		["docks: every landing names a dock and lies inside the footprint of that dock", outside, []],
		["docks: no landing lies in a MapNoFly nation", banned, []],
		["docks: one landing per dock", seen.size(), s.landings.size()],
		["docks: the guild no-fly list and MapNoFly hold the same nation ids", guild, MapNoFly.NATIONS],
		["docks: nearest_dock of a free dock point and of a no-fly dock point", _nearest_picks(ms, hit), [true, true]]])


#[a free dock is the nearest dock to its own point, the nearest dock to the point of a no-fly dock is the nearest
#free dock by a scan over every dock].
static func _nearest_picks(ms: MapSettlements, hit: Image) -> Array[bool]:
	var free_i: int = -1
	var banned_i: int = -1
	for i: int in MapDocks.docks(ms, hit):
		var banned: bool = MapNoFly.NATIONS.has(ms.nation_of(i))
		if banned and banned_i < 0:
			banned_i = i
		elif not banned and free_i < 0:
			free_i = i
	var out: Array[bool] = [free_i >= 0 and MapDocks.nearest_dock(MapDocks.pos_of(free_i, ms), MapNoFly.NATIONS, ms,
		hit) == free_i, false]
	if banned_i < 0:
		return out
	var p: Vector2 = MapDocks.pos_of(banned_i, ms)
	var want: int = -1
	var want_d: float = INF
	for i: int in MapDocks.docks(ms, hit):
		var d: float = MapDocks.pos_of(i, ms).distance_squared_to(p)
		if not MapNoFly.NATIONS.has(ms.nation_of(i)) and d < want_d:
			want = i
			want_d = d
	out[1] = want >= 0 and MapDocks.nearest_dock(p, MapNoFly.NATIONS, ms, hit) == want
	return out


static func _case_oracle(res: Dictionary, s: MapAirLandings.AirSet, key: String, nat: PackedByteArray, w: int) -> void:
	var spots: PackedVector2Array = PackedVector2Array()
	for l: Dictionary in s.landings:
		var m: Vector2 = MapSpace.img_to_map(l["pos"] as Vector2)
		spots.append_array(PackedVector2Array([m, m]))
	var segs: PackedVector2Array = PackedVector2Array()
	var at: int = 0
	for i: int in s.vertices.size():
		for j: int in s.adj[i]:
			if j > i:
				if at % EDGE_SAMPLE == 0:
					segs.append_array(PackedVector2Array([MapSpace.img_to_map(s.vertices[i]),
						MapSpace.img_to_map(s.vertices[j])]))
				at += 1
	var least: float = BakeAirLandings.least_clear()
	var low: float = BakeAirLandings.lowest(spots, nat, w, MapNoFly.avoided(0))
	var low_edge: float = BakeAirLandings.lowest(segs, nat, w, MapNoFly.avoided(0))
	TestFixtures.check(res, "%s: every landing and every %dth edge clear the avoided nations by %.1f px" % [key,
		EDGE_SAMPLE, least], low >= least and low_edge >= least and not segs.is_empty(),
		"landings %.2f px over %d, edges %.2f px over %d" % [low, s.landings.size(), low_edge, segs.size() >> 1])


static func _case_free(res: Dictionary, s: MapAirLandings.AirSet, key: String) -> void:
	var off: Array[String] = []
	for l: Dictionary in s.landings:
		if not s.free_at(l["pos"] as Vector2) or s.comp_at(l["pos"] as Vector2) != int(l["comp"]):
			off.append("%s %s" % [l["kind"], str(l["ref"])])
	TestFixtures.check(res, "%s: every landing lies on a free mask cell of its component" % key, off.is_empty(),
		TestFixtures.detail(off, s.landings.size(), "landings"))


static func _case_rebuild(res: Dictionary, nat: PackedByteArray, w: int) -> void:
	var net: RouteNetwork = RouteNetwork.load_baked()
	var level: Image = MapData.baked_image(&"block_level")
	var sl: Variant = MapData.read_json(MapData.BAKED_DIR + MapSettlements.JSON_FILE)
	if net == null or level == null or not (sl is Dictionary):
		TestFixtures.check(res, "route network, block level and settlements load for the landing rebuild", false, "")
		return
	var grids: Dictionary = {}
	for key: String in WalkGround.KEYS:
		var img: Image = MapData.baked_image(StringName(key))
		if img != null and img.get_size() == level.get_size() and not BakeAirLandings.SKIP_GRIDS.has(key):
			grids[key] = img.get_data()
	var ground: WalkGround = WalkGround.new(grids, level.get_width(), level.get_height())
	var snap: WalkGround = BakeAirLandings.snap_ground(ground)
	if snap == null:
		TestFixtures.check(res, "route measure walk ground matches the baked grids for the landing rebuild", false, "")
		return
	var reach: PackedInt32Array = BakeAirLandings.reach_blocks(snap)
	var rows: Array = (sl as Dictionary).get("settlements", [])
	var sets: Dictionary = {}
	var hit: Image = MapData.baked_image(MapDocks.HIT_KEY)
	sets[SET] = BakeAirLandings.build(net, snap, rows, hit, nat, w, MapNoFly.avoided(0), reach)
	var text: String = FileAccess.get_file_as_string(MapData.BAKED_DIR + MapAirLandings.FILE)
	TestFixtures.check(res, "landing build over the baked inputs matches the baked file byte for byte",
		JSON.stringify(BakeAirLandings.document(sets), "", false, true) == text, "%d bytes" % text.length())


static func _case_foot(res: Dictionary, air: MapAirLandings) -> void:
	var home: Vector2 = LocationPointCases.home_px()
	var bad: Array[String] = []
	var tried: int = 0
	var ls: Array[Dictionary] = air.landings(SET)
	for flag: bool in [true, false]:
		var pick: Array[Dictionary] = []
		for l: Dictionary in ls:
			if String(l["kind"]) == "dock" and bool(l["reach"]) == flag:
				pick.append(l)
		var step: int = maxi(1, floori(pick.size() / float(FOOT_PER_CLASS)))
		for k: int in range(0, mini(pick.size(), step * FOOT_PER_CLASS), step):
			var l: Dictionary = pick[k]
			var r: Dictionary = RouteMeasure.foot(l["pos"] as Vector2, home)
			var found: bool = bool(r["ok"]) and String(r["reason"]) == ""
			tried += 1
			if found != flag:
				bad.append("%s dock %s %s" % [SET, str(l["ref"]), String(r["reason"])])
	TestFixtures.check(res, "foot reach flags agree with a foot search to the home point", home.x >= 0.0
		and bad.is_empty() and tried > 0, TestFixtures.detail(bad, tried, "landings"))
	_case_crossing(res, air, home)


#The contour vertex nearest each rail crossing disc, at most CROSS_PER_SET per set, keeps the reach flag of a foot
#search to the home point.
static func _case_crossing(res: Dictionary, air: MapAirLandings, home: Vector2) -> void:
	var discs: PackedVector3Array = RouteMeasure.crossing_discs(MapVehicleZones.load_points())
	var bad: Array[String] = []
	var tried: int = 0
	var s: MapAirLandings.AirSet = air.air_set(SET)
	var picked: Dictionary = {}
	for d: Vector3 in discs:
		if picked.size() >= CROSS_PER_SET:
			break
		var c: Vector2 = MapSpace.map_to_img(Vector2(d.x, d.y))
		var best: int = -1
		var best_d: float = INF
		for i: int in s.vertices.size():
			var dd: float = c.distance_squared_to(s.vertices[i])
			if dd < best_d:
				best = i
				best_d = dd
		if best < 0 or picked.has(best):
			continue
		picked[best] = true
		var r: Dictionary = RouteMeasure.foot(s.vertices[best], home)
		tried += 1
		if (bool(r["ok"]) and String(r["reason"]) == "") != (s.vertex_reach[best] != 0):
			bad.append("%s %d %s" % [SET, best, String(r["reason"])])
	TestFixtures.check(res, "reach flags of the contour vertices nearest the rail crossings agree with a foot search",
		home.x >= 0.0 and bad.is_empty() and tried > 0, TestFixtures.detail(bad, tried, "landings"))


static func _case_reader(res: Dictionary, air: MapAirLandings) -> void:
	var s: MapAirLandings.AirSet = air.air_set("all")
	var ls: Array[Dictionary] = s.landings
	var differ: Array[String] = []
	for k: int in CLEAR_PAIRS:
		var a: Vector2 = ls[(k * 37) % ls.size()]["pos"]
		var b: Vector2 = ls[(k * 91 + 5) % ls.size()]["pos"]
		if air.clear("all", a, b) != BakeAirLandings.plain_clear(s, a, b):
			differ.append("%d" % k)
	var a0: Dictionary = ls[0]
	var far: Dictionary = a0
	for l: Dictionary in ls:
		if int(l["comp"]) == int(a0["comp"]) and not air.clear("all", a0["pos"], l["pos"]) \
				and (l["pos"] as Vector2).distance_to(a0["pos"]) > (far["pos"] as Vector2).distance_to(a0["pos"]):
			far = l
	var path: PackedVector2Array = air.air_path("all", a0["pos"], far["pos"])
	var span: float = 0.0
	var blocked: int = 0
	for i: int in range(1, path.size()):
		span += path[i - 1].distance_to(path[i])
		if not air.clear("all", path[i - 1], path[i]):
			blocked += 1
	var home: Vector2 = LocationPointCases.home_px()
	var row: PackedInt32Array = air.hall_row("all", home)
	var plain: PackedInt32Array = PackedInt32Array()
	var c: int = s.comp_at(home)
	for i: int in s.vertices.size():
		if s.vertex_comp[i] == c and BakeAirLandings.plain_clear(s, home, s.vertices[i]):
			plain.append(i)
	MapTestFixtures.rows(res, [
		["reader: set key for the home nation and for another nation", [air.set_key(HOME_NATION), air.set_key(3)],
			["all", "all"]],
		["reader: clear line agrees with the mask walk on %d landing pairs" % CLEAR_PAIRS, differ.size(), 0],
		["reader: air path round a blocked line ends at both landings, bends, no shorter than the line, every leg clear",
			[path.size() > 2 and path[0] == a0["pos"] and path[path.size() - 1] == far["pos"],
			span + EPS >= (a0["pos"] as Vector2).distance_to(far["pos"]), blocked], [true, true, 0]],
		["reader: home hall row equals the mask walk row", [row == plain, row.is_empty()], [true, false]]])
