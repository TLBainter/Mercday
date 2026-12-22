class_name GuildRailLink
extends RefCounted

#The guild hall's own rail branch: a spur from the hall station onto the nearest trunk. plan() is pure, reserve()
#stores a plan without track, build() lays it: terrain cut, track meshes and a station joined to the route network.

const TAG: StringName = &"guild_hall"
const STATION_NAME: String = "Guild Hall Station"
const STATION_KEY: StringName = &"stn_guild_hall"
#Station platform in reserve tiles; the track runs along x through the middle row.
const STATION_TILES: Rect2i = Rect2i(7, 2, 10, 4)
const TILE_PX: int = 3
const REACH_PX: float = RailSpur.SEARCH_R
#Longest run of wet samples a timber trestle may carry.
const TRESTLE_PX: int = 24
#Samples before the join where a settlement rect does not reject the branch.
const JOIN_FREE_PX: int = 20
const LINE_ID: String = "guild_hall"

static var _trunks: Array = []
static var _profiles: Dictionary = {}
static var _stations: Array = []
static var _rects: Array[Rect2] = []
static var _foot: PackedVector3Array = PackedVector3Array()
static var _loaded: bool = false
static var _plans: Dictionary = {}
static var _sync_rev: int = -1
static var _sync_net: int = 0
static var _sync_node: int = -1


#True when the nation has a rail station to branch from.
static func eligible(nation_id: int) -> bool:
	if nation_id <= 0:
		return false
	_load()
	for st: Dictionary in _stations:
		if int(st.get("nation", 0)) == nation_id:
			return true
	var net: RouteNetwork = MapData.routes()
	if net == null:
		return false
	for n: RouteNode in net.nodes:
		if n != null and n.kind == RouteNode.Kind.STATION and n.nation == nation_id \
				and not net.edges_of(n.id, RouteEdge.MODE_TRAIN).is_empty() and n.settlement_key != STATION_KEY:
			return true
	return false


#Branch plan for a reserve; site is a Vector2i origin or {origin, lo, hi, nation}. Cached per origin and level.
#{ok, reason, built: false, origin, level, station_img, station_y, join_line, join_i, to_station, other_station,
#pts, y, br, length_px, max_grade, cut_lines}; arrays are plain so the record saves as it is.
static func plan(site: Variant) -> Dictionary:
	var s: Dictionary = _site(site)
	var origin: Vector2i = s["origin"]
	var g: int = maxi(MapTerrainPatch.MIN_LEVEL, (int(s["lo"]) + int(s["hi"]) + 1) >> 1)
	var key: String = "%d,%d,%d" % [origin.x, origin.y, g]
	if not _plans.has(key):
		_plans[key] = _make_plan(origin, g, int(s["nation"]))
	return (_plans[key] as Dictionary).duplicate(true)


#Stores the plan for the placed hall with no track laid; returns whether the plan is ok.
static func reserve() -> bool:
	if not GuildHallState.is_placed():
		return false
	var p: Dictionary = plan(_state_site())
	GuildHallState.set_link(p)
	sync(MapData.routes())
	return bool(p["ok"])


#Lays the branch for the placed hall: the terrain patch cuts the bed and the network gains the hall station.
static func build() -> bool:
	if not GuildHallState.is_placed():
		return false
	var p: Dictionary = plan(_state_site())
	if not bool(p["ok"]):
		return false
	p["built"] = true
	GuildHallState.set_link(p)
	sync(MapData.routes())
	return true


#Takes the track up again; the plan stays as a reservation.
static func remove() -> void:
	var link: Dictionary = GuildHallState.link().duplicate(true)
	if bool(link.get("built", false)):
		link["built"] = false
		GuildHallState.set_link(link)
	sync(MapData.routes())


static func is_built() -> bool:
	var link: Dictionary = GuildHallState.link()
	return GuildHallState.is_placed() and bool(link.get("built", false)) and bool(link.get("ok", false))


#Network node of the hall station, or -1; applies or drops the runtime station so net matches the hall state.
static func hall_station(net: RouteNetwork) -> int:
	return sync(net)


#True when img lies on the hall reserve, so a train from there boards at the hall station.
static func serves(img: Vector2) -> bool:
	return is_built() and Rect2(Vector2(GuildHallState.origin()), Vector2(MapTerrainPatch.RESERVE_PX)).has_point(img)


static func sync(net: RouteNetwork) -> int:
	if net == null:
		return -1
	var rev: int = GuildHallState.revision()
	if rev == _sync_rev and net.get_instance_id() == _sync_net and net.runtime_node(TAG) == _sync_node:
		return _sync_node
	_sync_rev = rev
	_sync_net = net.get_instance_id()
	net.remove_runtime(TAG)
	_sync_node = _apply(net, GuildHallState.link()) if is_built() else -1
	RouteMeasure.reset()
	return _sync_node


#Track meshes of the built branch, one per map chunk it crosses, tagged with the hall lift group.
static func chunk_meshes() -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	if not is_built():
		return out
	var link: Dictionary = GuildHallState.link()
	var pts: PackedFloat32Array = PackedFloat32Array(link["pts"])
	var br: Array = link["br"]
	var n: int = pts.size() >> 1
	var group: int = GuildHallState.group_id()
	var pieces: Array = []
	var i0: int = 0
	for i: int in range(1, n):
		if i == n - 1 or (int(br[i]) != 0) != (int(br[i0]) != 0):
			pieces.append({"i0": i0, "i1": i, "nation": group, "deck": int(br[i0]) != 0})
			i0 = i
	var profile: Array = [{"id": LINE_ID, "pts": pts, "y": PackedFloat32Array(link["y"])}]
	var lines: Array = [{"id": LINE_ID, "pieces": pieces, "stops": [0]}]
	var chunks: Dictionary = {}
	for i: int in n:
		chunks[Vector2i(floori(pts[2 * i] / MapConst.CHUNK_PX), floori(pts[2 * i + 1] / MapConst.CHUNK_PX))] = true
	for c: Vector2i in chunks:
		var mesh: ArrayMesh = PixelKitRail.build_chunk(c, profile, lines, [])
		if mesh.get_surface_count() > 0:
			out.append(mesh)
	return out


static func reset() -> void:
	_trunks = []
	_profiles = {}
	_stations = []
	_rects = []
	_foot = PackedVector3Array()
	_loaded = false
	_plans = {}
	_sync_rev = -1


static func _state_site() -> Dictionary:
	return {"origin": GuildHallState.origin(), "lo": GuildHallState.level_lo(), "hi": GuildHallState.level_hi(),
		"nation": GuildHallState.nation_id()}


static func _site(site: Variant) -> Dictionary:
	var d: Dictionary = site as Dictionary if site is Dictionary else {"origin": site as Vector2i}
	var origin: Vector2i = d.get("origin", Vector2i.ZERO) as Vector2i
	var mid: Vector2 = Vector2(origin) + Vector2(MapTerrainPatch.RESERVE_PX) * 0.5
	var lo: int = int(d.get("lo", MapData.level_at_img(mid)))
	return {"origin": origin, "lo": lo, "hi": int(d.get("hi", lo)), "nation": int(d.get("nation", MapData.nation_at_img(mid)))}


static func _fail(reason: String, origin: Vector2i, g: int) -> Dictionary:
	return {"ok": false, "reason": reason, "built": false, "origin": [origin.x, origin.y], "level": g}


static func _make_plan(origin: Vector2i, g: int, nation: int) -> Dictionary:
	if not eligible(nation):
		return _fail("no_track", origin, g)
	var raw: Image = MapData.baked_image(&"block_raw")
	if raw == null:
		raw = MapData.block_level()
	var sea: Image = MapData.baked_image(&"sea_frac")
	var river: Image = MapData.baked_image(&"river_mask")
	if raw == null or sea == null or river == null or sea.get_size() != raw.get_size() or river.get_size() != raw.get_size():
		return _fail("no_bake", origin, g)
	var w: int = raw.get_width()
	var h: int = raw.get_height()
	var codes: PackedByteArray = raw.get_data()
	var sea_b: PackedByteArray = sea.get_data()
	var river_b: PackedByteArray = river.get_data()
	var lvl: Callable = func(x: float, z: float) -> int:
		var j: int = clampi(int(MapRng.jround(z)) >> 1, 0, h - 1) * w + clampi(int(MapRng.jround(x)) >> 1, 0, w - 1)
		return -1 if sea_b[j] >= MapConst.SEA_BYTE or river_b[j] != 0 else codes[j]
	var row_y: float = origin.y + (STATION_TILES.position.y + STATION_TILES.size.y * 0.5) * TILE_PX
	var x0: float = origin.x + STATION_TILES.position.x * TILE_PX
	var x1: float = origin.x + STATION_TILES.end.x * TILE_PX
	var names: Dictionary = {}
	for st: Dictionary in _stations:
		var t: Array = st.get("track", [st["x"], st["z"]]) as Array
		names[String(st["name"])] = Vector2(float(t[0]), float(t[1]))
	var cands: Array = []
	for dir: float in [1.0, -1.0]:
		var start: Vector2 = Vector2(x1 if dir > 0.0 else x0, row_y)
		for end_name: String in _end_names(start):
			var line: Dictionary = {"id": LINE_ID, "from": STATION_NAME, "to": end_name,
				"points": [[start.x, start.y], [start.x + dir, start.y]]}
			var got: Dictionary = RailSpur.place(line, names, _trunks, lvl, _foot)
			if not got.is_empty():
				var rec: Dictionary = got["rec"]
				cands.append([(rec["pts"] as Array).size(), cands.size(), rec, dir])
	if cands.is_empty():
		return _fail("no_join", origin, g)
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var station_y: float = maxi(RailGrade.MIN_TERRACE, RouteGrid.terrace_of(g)) * RailGrade.T_W
	var reason: String = ""
	for cd: Array in cands:
		var r: Dictionary = _grade(cd[2], float(cd[3]), Vector2(x0, row_y), Vector2(x1, row_y), station_y, codes, sea_b,
			river_b, w, h)
		if not bool(r.get("ok", false)):
			reason = String(r["reason"]) if reason == "" else reason
			continue
		r["origin"] = [origin.x, origin.y]
		r["level"] = g
		return r
	return _fail(reason, origin, g)


#End stations of trunks with a sample within REACH_PX of start.
static func _end_names(start: Vector2) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for tr: Dictionary in _trunks:
		if tr.has("junction") or tr.has("join"):
			continue
		var f: Array = tr["pts"]
		for k: int in range(0, f.size() - 1, 2):
			if start.distance_to(Vector2(float(f[k]), float(f[k + 1]))) <= REACH_PX:
				for nm: String in [String(tr["from"]), String(tr["to"])]:
					if not out.has(nm):
						out.append(nm)
				break
	return out


#Profiles one placed branch and checks water, settlements and grade; {"reason"} on a failure, else the plan record.
static func _grade(rec: Dictionary, dir: float, west: Vector2, east: Vector2, station_y: float, codes: PackedByteArray,
		sea: PackedByteArray, river: PackedByteArray, w: int, h: int) -> Dictionary:
	var trunk: Dictionary = _profiles.get(String(rec["join"]["line"]), {})
	var ji: int = int(rec["join"]["i"])
	if trunk.is_empty() or ji < 0 or ji >= (trunk["y"] as Array).size():
		return {"reason": "no_join"}
	var branch: PackedFloat32Array = PackedFloat32Array(rec["pts"])
	var n: int = branch.size() >> 1
	var p: Dictionary = RailGrade.profile(branch, codes, sea, river, w, h)
	var wet: PackedByteArray = p["wet"]
	var run: int = 0
	for i: int in n:
		run = run + 1 if wet[i] != 0 else 0
		if run > TRESTLE_PX:
			return {"reason": "water"}
	for i: int in maxi(0, n - JOIN_FREE_PX):
		var q: Vector2 = Vector2(branch[2 * i], branch[2 * i + 1])
		if q.distance_to(Vector2(branch[0], branch[1])) > REACH_PX + 1.0:
			return {"reason": "reach"}
		for r: Rect2 in _rects:
			if r.has_point(q):
				return {"reason": "settlement"}
	var y: PackedFloat32Array = p["y"]
	y[0] = station_y
	y[n - 1] = float(trunk["y"][ji])
	RailGrade.clamp_grade(y, RailGrade.MAX_GRADE, n)
	var max_g: float = 0.0
	for i: int in range(1, n):
		max_g = maxf(max_g, absf(y[i] - y[i - 1]))
	if max_g > RailGrade.MAX_GRADE + 1e-4:
		return {"reason": "grade"}
	var a: Vector2 = east if dir > 0.0 else west
	var b: Vector2 = west if dir > 0.0 else east
	var steps: int = roundi(a.distance_to(b))
	var pts: Array = []
	var ys: Array = []
	var br: Array = []
	for k: int in steps:
		var s: Vector2 = b.lerp(a, float(k) / float(steps))
		pts.append_array([s.x, s.y])
		ys.append(station_y)
		br.append(0)
	pts.append_array(Array(branch))
	ys.append_array(Array(y))
	br.append_array(Array(p["br"]))
	var tr: Dictionary = _trunk(String(rec["join"]["line"]))
	var other: String = String(tr["from"]) if String(tr["to"]) == String(rec["to"]) else String(tr["to"])
	var mid: Vector2 = (west + east) * 0.5
	return {"ok": true, "reason": "", "built": false, "station_img": [mid.x, mid.y], "station_y": station_y,
		"join_line": String(rec["join"]["line"]), "join_i": ji, "to_station": String(rec["to"]), "other_station": other,
		"pts": pts, "y": ys, "br": br, "length_px": (pts.size() >> 1) - 1, "max_grade": max_g,
		"cut_lines": [{"pts": pts, "y": ys, "br": br}]}


#Adds the hall station and one train edge to each end station of the joined trunk; returns the station node id.
static func _apply(net: RouteNetwork, link: Dictionary) -> int:
	var tr: Dictionary = _trunk(String(link.get("join_line", "")))
	var prof: Dictionary = _profiles.get(String(link.get("join_line", "")), {})
	if tr.is_empty() or prof.is_empty():
		return -1
	var nation: int = GuildHallState.nation_id()
	var si: Array = link["station_img"]
	var st: RouteNode = RouteNode.new()
	st.kind = RouteNode.Kind.STATION
	st.pos = MapSpace.img_to_world(Vector2(float(si[0]), float(si[1])), float(link["station_y"]))
	st.settlement_key = STATION_KEY
	st.nation = nation
	var add_nodes: Array[RouteNode] = [st]
	var add_edges: Array[RouteEdge] = []
	var ends: PackedInt32Array = PackedInt32Array()
	var ji: int = int(link["join_i"])
	var tp: Array = tr["pts"]
	var ty: Array = prof["y"]
	var last: int = mini(tp.size() >> 1, ty.size()) - 1
	for toward_to: bool in [true, false]:
		var end_name: String = String(tr["to"] if toward_to else tr["from"])
		var end_id: int = _station_node(net, end_name)
		if end_id < 0:
			continue
		var pts: PackedVector3Array = PackedVector3Array()
		var lp: Array = link["pts"]
		var ly: Array = link["y"]
		for k: int in ly.size():
			pts.append(Vector3(float(lp[2 * k]), float(ly[k]), float(lp[2 * k + 1])))
		var ks: Array = range(ji + 1, last + 1) if toward_to else range(ji - 1, -1, -1)
		for k: int in ks:
			pts.append(Vector3(float(tp[2 * k]), float(ty[k]), float(tp[2 * k + 1])))
		add_edges.append(_edge(pts, nation))
		ends.append_array([-1, end_id])
	if add_edges.is_empty():
		return -1
	return net.add_runtime(TAG, add_nodes, add_edges, ends)


static func _edge(pts: PackedVector3Array, nation: int) -> RouteEdge:
	var e: RouteEdge = RouteEdge.new()
	e.curve = Curve3D.new()
	e.curve.bake_interval = 1.0
	var px: float = 0.0
	for k: int in pts.size():
		e.curve.add_point(MapSpace.img_to_world(Vector2(pts[k].x, pts[k].z), pts[k].y))
		if k > 0:
			px += Vector2(pts[k].x, pts[k].z).distance_to(Vector2(pts[k - 1].x, pts[k - 1].z))
	e.mode_mask = RouteEdge.MODE_TRAIN
	e.length_km = MapConst.km(px)
	e.nation = nation
	e.surface = -1
	e.bridge_id = -1
	return e


#Network STATION node of a station name: by its settlement key, else the nearest train station to its track point.
static func _station_node(net: RouteNetwork, station_name: String) -> int:
	for st: Dictionary in _stations:
		if String(st["name"]) != station_name:
			continue
		var id: int = net.node_for_settlement(StringName(String(st.get("key", ""))))
		if id >= 0 and not net.edges_of(id, RouteEdge.MODE_TRAIN).is_empty():
			return id
		var t: Array = st.get("track", [st["x"], st["z"]]) as Array
		return net.nearest_node(MapSpace.img_to_map(Vector2(float(t[0]), float(t[1]))), RouteEdge.MODE_TRAIN,
			RouteNode.Kind.STATION)
	return -1


static func _trunk(id: String) -> Dictionary:
	_load()
	for tr: Dictionary in _trunks:
		if String(tr["id"]) == id:
			return tr
	return {}


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var aligned: Variant = MapData.read_json(MapData.BAKED_DIR + "rail_aligned.json")
	_trunks = aligned as Array if aligned is Array else []
	var prof: Variant = MapData.read_json(MapData.BAKED_DIR + "rail_profile.json")
	for lp: Variant in ((prof as Dictionary).get("lines", []) if prof is Dictionary else []):
		_profiles[String((lp as Dictionary)["id"])] = lp
	var stl: Variant = MapData.read_json(MapData.BAKED_DIR + "station_list.json")
	var have: Dictionary = {}
	for tr: Dictionary in _trunks:
		if not tr.has("junction"):
			have[String(tr["from"])] = true
			have[String(tr["to"])] = true
	for st: Variant in ((stl as Dictionary).get("stations", []) if stl is Dictionary else []):
		if have.has(String((st as Dictionary).get("name", ""))):
			_stations.append(st)
	var sets: Variant = MapData.read_json(MapData.BAKED_DIR + "settlements.json")
	for row: Variant in ((sets as Dictionary).get("settlements", []) if sets is Dictionary else []):
		var d: Dictionary = row
		var kind: String = String(d.get("kind", ""))
		var rc: Array = d.get("rect", []) as Array
		if kind != "station" and rc.size() == 4:
			_rects.append(Rect2(float(rc[0]), float(rc[1]), float(rc[2]) - float(rc[0]), float(rc[3]) - float(rc[1])))
		if RailSpur.FOOT_R.has(kind):
			_foot.append(Vector3(float(d["x"]), float(d["z"]), float(RailSpur.FOOT_R[kind])))
