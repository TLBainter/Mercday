class_name LocationPoint extends RefCounted
#Resolves a contract location name to one concrete map point from baked data; static and headless.
#Settlement, station, dungeon, poi and sea results draw nothing and are cached per name until reset().

const LOCAL_KM: float = 25.0
const ALIASES: Dictionary = {"Abmahr Desert": "Abmar Desert"}
const WATER_REGIONS: int = 22  #regions.json rows 0-21 are water
const TRIES: int = 64
const BIT_WILD: int = 1
const BIT_LAND: int = 2
const BIT_COAST: int = 4
const BIT_LOOSE: int = 8
const COAST_STEP: int = 8
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
#Modes whose trips start on the home city zone edge.
const EDGE_MODES: PackedStringArray = ["foot", "caravan", "horse"]
const START_CAP: int = 4096
#Most home element blocks whose edge points a trip start tries, the closest one included.
const EDGE_TRIES: int = 64
#Image px of float slack when an edge point is tested against the zone distance.
const EDGE_SLACK: float = 0.01
#Result of a point search that found none.
const NO_POINT: Vector2 = Vector2(-1.0, -1.0)
#Most blocks the home city flood visits.
const FLOOD_CAP: int = 200000

static var _cache: Dictionary = {}
static var _shut: Dictionary = {}
static var _loaded: bool = false
static var _region: MapRegion = null
static var _wild: PackedByteArray = PackedByteArray()
static var _ids: PackedByteArray = PackedByteArray()
static var _bboxes: Array = []
static var _home: ResolvedLocation = null
static var _home_of: MapSettlements = null
static var _home_rev: int = -1
static var _starts: Dictionary = {}
static var _home_blocks: Array[Vector2i] = []
static var _edge_zone: MapTownZone = null
static var _edge_sites: MapSettlements = null
static var _edge_rev: int = -1
static var _edge_ground: WalkGround = null
#Wild pool per land region, [points, tiers], read once from the trip access table and kept across reset().
static var _pools: Dictionary = {}
static var _pools_loaded: bool = false

static func resolve(loc_name: String, rng: RandomNumberGenerator, pool_hint: String = "") -> ResolvedLocation:
	var home_name: String = GuildHallState.place_name()
	if rng == null and loc_name != "" and loc_name != home_name:
		push_error("LocationPoint: resolve('%s') called without an rng" % loc_name)
	if rng == null or loc_name == "" or loc_name == home_name:
		return home()
	var row_name: String = String(ALIASES.get(loc_name, loc_name))
	var data: LocationData = DataManager.locations.get(row_name) as LocationData
	if data == null or data.location_type == "Domain":
		return null
	var out: ResolvedLocation = null
	if data.location_type != "Country" and _cache.has(row_name):
		out = (_cache[row_name] as ResolvedLocation).copy()
	elif data.location_type != "Country" and _shut.has(row_name):
		return null
	else:
		var r: int = -1 if data.location_type == "Country" else _region_index(row_name)
		var drawn: bool = data.location_type == "Country" or r >= WATER_REGIONS
		var draws: int = TRIES if drawn else 1
		var closed_row: bool = GenLocation.is_closed_place(row_name)
		for _i: int in draws:
			out = _point_of(row_name, data, r, rng, pool_hint)
			if out == null or not _shut_out(closed_row, out):
				break
		if out == null:
			return null
		if _shut_out(closed_row, out):
			if not drawn:
				_shut[row_name] = true
			return null
		if not drawn:
			_cache[row_name] = out.copy()
	out.loc_name = loc_name
	return out

#True for a name outside the walled nation whose fixed point lies inside it; resolve() gives such a name null.
static func shut_out_fixed(loc_name: String) -> bool:
	var row_name: String = String(ALIASES.get(loc_name, loc_name))
	var data: LocationData = DataManager.locations.get(row_name) as LocationData
	if data == null or data.location_type == "Country" or data.location_type == "Domain" or _cache.has(row_name):
		return false
	if _shut.has(row_name):
		return true
	var r: int = _region_index(row_name)
	if r >= WATER_REGIONS:
		return false
	var out: ResolvedLocation = _point_of(row_name, data, r, null, "")
	if out == null:
		return false
	if _shut_out(GenLocation.is_closed_place(row_name), out):
		_shut[row_name] = true
		return true
	_cache[row_name] = out.copy()
	return false

#A point inside the walled nation for a name that lies outside it.
static func _shut_out(closed_row: bool, out: ResolvedLocation) -> bool:
	return not closed_row and MapData.nation_at_img(out.img_px) == MapCyfrolaefTable.NATION

static func _region_index(row_name: String) -> int:
	_load()
	if _region != null:
		for i: int in _region.count():
			if _region.name_of(i) == row_name:
				return i
	return -1

#One draw for a Country row or a wild region, else the fixed point of the row.
static func _point_of(row_name: String, data: LocationData, r: int, rng: RandomNumberGenerator,
		pool_hint: String) -> ResolvedLocation:
	if data.location_type == "Country":
		return _country(row_name, rng, pool_hint)
	var out: ResolvedLocation = _wild_point(r, rng) if r >= WATER_REGIONS else _fixed(row_name, data, r)
	if out != null:
		out.name = row_name
	return out

#A copy of the hall point from GuildHallState (the anchor settlement before placement), built once per
#settlement lookup and hall revision.
static func home() -> ResolvedLocation:
	var ms: MapSettlements = MapSettlements.load_default()
	if _home == null or _home_of != ms or _home_rev != GuildHallState.revision():
		if GuildHallState.is_placed():
			_home = ResolvedLocation.new()
			_home.img_px = GuildHallState.img()
			_home.nation = GuildHallState.nation_id()
		else:
			_home = _settlement(ms.index_of_key(GuildHallState.ANCHOR_PLACE), false)
		_home.kind = &"home"
		_home.name = GuildHallState.place_name()
		_home.loc_name = _home.name
		_home.local = true
		_home_of = ms
		_home_rev = GuildHallState.revision()
	return _home.copy()

static func reset() -> void:
	_cache.clear()
	_shut.clear()
	_loaded = false
	_home = null
	_home_of = null
	_home_rev = -1
	_starts.clear()
	_home_blocks.clear()
	_edge_zone = null
	_edge_sites = null
	_edge_rev = -1
	_pools.clear()
	_pools_loaded = false
	_edge_ground = null

#The point a trip of mode_key to to_img starts from and its leg home ends at. Train: the hall point. Airship: the label
#point of the home city, the hall point when no takeoff is free there. Foot, caravan and horse: zone_edge(to_img)
#moved to the walk block RouteMeasure.snap_block gives when its own block cannot be walked; when no walk block is near
#that point, the next closest edge point (see _next_edge_start). The hall point when the home city has no zone, the
#target lies inside it or no edge point has a walk block near it. Other modes start at the hall point.
static func trip_start(to_img: Vector2, mode_key: String) -> Vector2:
	var hall: Vector2 = home().img_px
	if mode_key == "airship":
		return _air_start(hall)
	if not EDGE_MODES.has(mode_key):
		return hall
	_sync_edge()
	if _starts.has(to_img):
		return _starts[to_img]
	var edge: Vector2 = zone_edge(to_img)
	var out: Vector2 = hall
	if edge != hall:
		var walk: Vector2 = _walk_point(edge)
		out = walk if walk != NO_POINT else _next_edge_start(to_img, hall)
	if _starts.size() >= START_CAP:
		_starts.clear()
	_starts[to_img] = out
	return out


#The point on the home city's zone edge (MapTownZone.ZONE_PX from its element blocks) closest to to_img by straight
#distance; the hall point when the home city has no element block or to_img lies inside its zone.
static func zone_edge(to_img: Vector2) -> Vector2:
	_sync_edge()
	var hall: Vector2 = home().img_px
	var best: float = INF
	var near: Vector2 = to_img
	for b: Vector2i in _home_blocks:
		var q: Vector2 = _rect_point(b, to_img)
		var d: float = q.distance_squared_to(to_img)
		if d < best:
			best = d
			near = q
	if best == INF or sqrt(best) <= MapTownZone.ZONE_PX:
		return hall
	return near + (to_img - near).normalized() * MapTownZone.ZONE_PX


#The point p when its own block can be walked, the center of the block RouteMeasure.snap_block gives when it cannot,
#NO_POINT when no walk block is near p.
static func _walk_point(p: Vector2) -> Vector2:
	var snapped: Vector2i = RouteMeasure.snap_block(p)
	if snapped == MapSpace.img_to_block(p):
		return p
	if snapped.x >= 0:
		return (Vector2(snapped) + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX)
	return NO_POINT


#The walk point of the first edge point after the closest one that has one, hall when none has. The edge points are the
#EDGE_TRIES - 1 home element blocks next nearest to to_img, each pushed ZONE_PX outward toward to_img from the point of
#its rectangle closest to to_img; a point that lies in the zone of another block (nearer than ZONE_PX to it) is skipped.
static func _next_edge_start(to_img: Vector2, hall: Vector2) -> Vector2:
	var order: Array[int] = []
	var dists: PackedFloat64Array = PackedFloat64Array()
	for i: int in _home_blocks.size():
		var d: float = _rect_point(_home_blocks[i], to_img).distance_squared_to(to_img)
		if order.size() >= EDGE_TRIES and d >= dists[dists.size() - 1]:
			continue
		var at: int = dists.bsearch(d, false)
		dists.insert(at, d)
		order.insert(at, i)
		if order.size() > EDGE_TRIES:
			dists.resize(EDGE_TRIES)
			order.resize(EDGE_TRIES)
	for k: int in range(1, order.size()):
		var near: Vector2 = _rect_point(_home_blocks[order[k]], to_img)
		var p: Vector2 = near + (to_img - near).normalized() * MapTownZone.ZONE_PX
		if _edge_zone.dist_px(p) < MapTownZone.ZONE_PX - EDGE_SLACK:
			continue
		var walk: Vector2 = _walk_point(p)
		if walk != NO_POINT:
			return walk
	return hall


#Element blocks of the home city, sorted: the element blocks of the zone blocks joined to the hall block whose nearest
#element belongs to home_city(); empty when the hall point lies outside that city's zone.
static func home_blocks() -> Array[Vector2i]:
	_sync_edge()
	return _home_blocks.duplicate()


#Point of the rectangle of block b closest to p.
static func _rect_point(b: Vector2i, p: Vector2) -> Vector2:
	var s: float = float(MapConst.BLOCK_PX)
	return Vector2(clampf(p.x, float(b.x) * s, float(b.x + 1) * s), clampf(p.y, float(b.y) * s, float(b.y + 1) * s))


static func _air_start(hall: Vector2) -> Vector2:
	var idx: int = home_city()
	if idx < 0:
		return hall
	var at: Vector2 = _label_px(MapSettlements.load_default().record(idx))
	var air: MapAirLandings = RouteMeasure.air_landings()
	var s: MapAirLandings.AirSet = air.air_set(RouteMeasure.air_key(-1)) if air != null else null
	return at if s == null or s.free_at(at) else hall


#Settlement index of the home city: the zone owner at the hall point, else the hall place row; -1 when neither.
static func home_city() -> int:
	var zone: MapTownZone = MapTownZone.load_default()
	var at: int = zone.owner_at(home().img_px) if zone != null else -1
	return at if at >= 0 else _settlement_index(GuildHallState.place_name())


static func _sync_edge() -> void:
	var zone: MapTownZone = MapTownZone.load_default()
	var ground: WalkGround = RouteMeasure.walk_ground()
	if _edge_ground != ground:
		_edge_ground = ground
		_starts.clear()
	if _edge_zone == zone and _edge_rev == GuildHallState.revision() and _edge_sites == MapSettlements.load_default():
		return
	_edge_zone = zone
	_edge_rev = GuildHallState.revision()
	_edge_sites = MapSettlements.load_default()
	_starts.clear()
	_home_blocks.clear()
	if zone == null:
		return
	var idx: int = home_city()
	var hall: Vector2 = home().img_px
	var first: Vector2i = MapSpace.img_to_block(hall)
	if idx < 0 or zone.owner_at(hall) != idx:
		return
	var seen: Dictionary = {first: true}
	var queue: Array[Vector2i] = [first]
	var s: float = float(MapConst.BLOCK_PX)
	while not queue.is_empty() and seen.size() < FLOOD_CAP:
		var b: Vector2i = queue.pop_back()
		if zone.gap_blocks(b.x, b.y) == 0:
			_home_blocks.append(b)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var c: Vector2i = b + step
			if seen.has(c):
				continue
			seen[c] = true
			if zone.owner_at((Vector2(c) + Vector2(0.5, 0.5)) * s) == idx:
				queue.append(c)
	_home_blocks.sort()

static func _fixed(row_name: String, data: LocationData, r: int) -> ResolvedLocation:
	if r >= 0 or row_name == GenConstants.OPEN_WATER:
		return _sea(r, r + 1) if r >= 0 else _sea(0, WATER_REGIONS)
	var is_town: bool = LocationData.is_settlement_type(data.location_type)
	var idx: int = _settlement_index(row_name) if is_town else -1
	if idx >= 0:
		return _settlement(idx)
	var p: LocationData = data.parent
	var town: String = "" if p == null else (p.location_name if p.location_type != "Country" else \
		String(GenLocation.CAPITALS.get(p.location_name, "")))
	var pidx: int = _settlement_index(town) if town != "" else -1
	var under: ResolvedLocation = _settlement(pidx) if pidx >= 0 else null
	var dungeon: bool = data.environment.strip_edges() in ["Dungeon", "Cavern"]
	var lpath: String = MapData.BAKED_DIR + "labels.tres"
	var labels: MapLabelSet = load(lpath) as MapLabelSet if ResourceLoader.exists(lpath) and not dungeon else null
	for prefix: String in ["poi_", "water_"]:
		var li: int = labels.index_of_key(prefix + row_name.to_lower().replace(" ", "_")) if labels != null else -1
		if li >= 0:
			var out: ResolvedLocation = ResolvedLocation.new()
			out.kind = &"station" if is_town else &"poi"
			out.img_px = Vector2(labels.pos[li].x, labels.pos[li].z)
			out.nation = MapData.nation_at_img(out.img_px)
			return out
	if under != null and (dungeon or not is_town):
		under.kind = &"dungeon" if dungeon else &"poi"
		under.local = false
	return under

static func _country(country: String, rng: RandomNumberGenerator, pool_hint: String) -> ResolvedLocation:
	var ms: MapSettlements = MapSettlements.load_default()
	var capital: String = String(GenLocation.CAPITALS.get(country, ""))
	var cap_idx: int = _settlement_index(capital) if capital != "" else -1
	var nation: int = ms.nation_of(cap_idx) if cap_idx >= 0 else 0
	if cap_idx < 0:
		for i: int in range(1, MapNations.COUNT + 1):
			if MapNations.short_name_of(i) == country:
				nation = i
				break
	var pool: Array[int] = []
	if pool_hint == ContractTerrain.URBAN:
		for i: int in ms.count():
			if ms.nation_of(i) == nation and _plain_town(ms.record(i)):
				pool.append(i)
	var out: ResolvedLocation = _settlement(pool[rng.randi_range(0, pool.size() - 1)]) if not pool.is_empty() else null
	_load()
	if out == null and nation > 0 and _region != null:
		var any: Array[int] = []
		var h: String = pool_hint.to_lower()
		for r: int in range(WATER_REGIONS, _region.count()):
			var c: String = _region.category_of(r).to_lower()
			if int(_region.record(r).get("nation", 0)) == nation:
				any.append(r)
				if h != "" and c != "" and (c.contains(h) or h.contains(c)):
					pool.append(r)
		pool = pool if not pool.is_empty() else any
		out = _wild_point(pool[rng.randi_range(0, pool.size() - 1)], rng) if not pool.is_empty() else null
	if out == null:
		out = _settlement(cap_idx) if cap_idx >= 0 else home()
		out.tier = out.tier if cap_idx >= 0 else 4
	out.via_country = true
	return out

#Uses the wild pool of table in place of the baked one until the next reset(); null reads the baked index again.
static func use_pool(table: TripAccess) -> void:
	_pools.clear()
	_pools_loaded = table != null
	if table != null:
		_fill_pools(table)


static func _fill_pools(table: TripAccess) -> void:
	for k: int in table.pool_count():
		var r: int = table.pool[k * TripAccess.POOL_NUMS]
		if not _pools.has(r):
			_pools[r] = [table.pool_points(r), table.pool_tiers(r)]


#[points, tiers] of the wild pool of region r; empty arrays when the baked index has no pool for it. Reads the index of
#the trip access table only, never a shard.
static func _pool_of(r: int) -> Array:
	if not _pools_loaded:
		_pools_loaded = true
		var t: TripAccess = TripAccess.load_index()
		if t != null:
			_fill_pools(t)
	return _pools.get(r, [PackedVector2Array(), PackedInt32Array()])


#Wild point ladder: a pool point of the region (wild blocks, then loose blocks), the region anchor, the nearest town of
#its nation, then home().
static func _wild_point(r: int, rng: RandomNumberGenerator) -> ResolvedLocation:
	_load()
	var rec: Dictionary = _region.record(r) if _region != null else {}
	var out: ResolvedLocation = ResolvedLocation.new()
	out.kind = &"region"
	out.region_index = r
	out.name = String(rec.get("name", ""))
	out.tier = -1
	var box: Array = _bboxes[r] if r < _bboxes.size() else []
	var pool: Array = _pool_of(r)
	var pts: PackedVector2Array = pool[0] as PackedVector2Array
	if not pts.is_empty():
		var k: int = rng.randi_range(0, pts.size() - 1)
		out.img_px = pts[k]
		out.tier = (pool[1] as PackedInt32Array)[k]
	var anchor: Vector2 = Vector2(float(rec.get("x", 0)), float(rec.get("z", 0)))
	if out.tier < 0 and _region != null and _region.id_at(anchor) == r:
		out.img_px = anchor
		out.tier = 2
	var ms: MapSettlements = MapSettlements.load_default()
	var best_d: float = INF
	if out.tier < 0 and box.size() == 4:
		for i: int in ms.count():
			var d: float = (Vector2(float(box[0]) + float(box[2]), float(box[1]) + float(box[3])) * 0.5).distance_squared_to(
				_label_px(ms.record(i)))
			if ms.nation_of(i) == int(rec.get("nation", 0)) and _plain_town(ms.record(i)) and d < best_d:
				best_d = d
				out.img_px = _label_px(ms.record(i))
				out.tier = 3
	if out.tier < 0:
		out = home()
		out.tier = 4
		out.region_index = r
		return out
	out.nation = MapData.nation_at_img(out.img_px)
	return out

#Coast block of regions a..b-1 nearest the hall, stepped to the nearest land block; no coast keeps the anchor of a.
static func _sea(a: int, b: int) -> ResolvedLocation:
	_load()
	var out: ResolvedLocation = ResolvedLocation.new()
	out.kind = &"sea"
	out.region_index = a
	var rec: Dictionary = _region.record(a) if _region != null else {}
	out.img_px = Vector2(float(rec.get("x", 0)), float(rec.get("z", 0)))
	var lo: Vector2i = Vector2i(RW, RH)
	var hi: Vector2i = Vector2i(-1, -1)
	for bb: Array in _bboxes.slice(a, b):
		if bb.size() == 4:
			lo = lo.min(Vector2i(int(bb[0]) >> 1, int(bb[1]) >> 1))
			hi = hi.max(Vector2i(int(bb[2]) >> 1, int(bb[3]) >> 1)).min(Vector2i(RW - 1, RH - 1))
	if _wild.size() != RW * RH or _ids.size() != RW * RH or hi.x < lo.x or hi.y < lo.y:
		return out
	var hb: Vector2i = MapSpace.img_to_block(home().img_px)
	var zc: int = clampi(hb.y, lo.y, hi.y)
	var cb: Vector2i = Vector2i(-1, -1)
	var best: int = 1 << 62
	for d: int in maxi(zc - lo.y, hi.y - zc) + 1:
		if (absi(zc - hb.y) + d) * (absi(zc - hb.y) + d) >= best:
			break
		for z: int in ([zc] if d == 0 else [zc - d, zc + d]):
			if z < lo.y or z > hi.y:
				continue
			for x: int in range(lo.x, hi.x + 1):
				var j: int = z * RW + x
				if _ids[j] > a and _ids[j] <= b and (_wild[j] & BIT_COAST) != 0 and Vector2i(x, z).distance_squared_to(hb) < best:
					best = Vector2i(x, z).distance_squared_to(hb)
					cb = Vector2i(x, z)
	if cb.x < 0:
		return out
	out.region_index = _ids[cb.y * RW + cb.x] - 1
	var land: Vector2i = cb
	var land_d2: int = 1 << 62
	for dz: int in range(-COAST_STEP, COAST_STEP + 1):
		for dx: int in range(-COAST_STEP, COAST_STEP + 1):
			var q: Vector2i = cb + Vector2i(dx, dz)
			if Rect2i(0, 0, RW, RH).has_point(q) and (_wild[q.y * RW + q.x] & BIT_LAND) != 0 and dx * dx + dz * dz < land_d2:
				land_d2 = dx * dx + dz * dz
				land = q
	out.img_px = Vector2(land.x * 2 + 1, land.y * 2 + 1)
	out.nation = MapData.nation_at_img(out.img_px)
	return out

static func _settlement(idx: int, measure: bool = true) -> ResolvedLocation:
	var rec: Dictionary = MapSettlements.load_default().record(idx)
	var out: ResolvedLocation = ResolvedLocation.new()
	out.kind = &"station" if String(rec.get("kind", "")) == "station" else &"settlement"
	out.name = String(rec.get("name", ""))
	out.img_px = _label_px(rec)
	out.settlement_index = idx
	out.nation = int(rec.get("nation", 0))
	if measure and out.kind == &"settlement":
		var m: Dictionary = RouteMeasure.measure(home().img_px, out.img_px, "caravan")
		out.local = bool(m["ok"]) and float(m["km"]) <= LOCAL_KM
	return out

static func _settlement_index(town: String) -> int:
	var ms: MapSettlements = MapSettlements.load_default()
	var first: int = -1
	for i: int in ms.count():
		if ms.name_of(i) == town and not String(ms.record(i).get("id", "")).contains("_isle"):
			return i
		first = i if first < 0 and ms.name_of(i) == town else first
	return first

static func _plain_town(rec: Dictionary) -> bool:
	return not bool(rec.get("ruin", false)) and String(rec.get("kind", "")) != "station"

static func _label_px(rec: Dictionary) -> Vector2:
	return Vector2(float(rec.get("label_x", 0)), float(rec.get("label_z", 0)))

#Image px of the label point of settlement record rec.
static func label_px(rec: Dictionary) -> Vector2:
	return _label_px(rec)

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_region = MapRegion.load_default()
	_wild = _bytes("wild_mask.res")
	_ids = _bytes("region_id.res")
	var path: String = MapData.BAKED_DIR + "wild_regions.json"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var rows: Array = (parsed as Dictionary).get("regions", []) if parsed is Dictionary else []
	_bboxes = rows.map(func(row: Variant) -> Variant: return (row as Dictionary).get("bbox_img", []))

static func _bytes(file: String) -> PackedByteArray:
	var path: String = MapData.BAKED_DIR + file
	var img: Image = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Image \
		if ResourceLoader.exists(path) else null
	return img.get_data() if img != null else PackedByteArray()
