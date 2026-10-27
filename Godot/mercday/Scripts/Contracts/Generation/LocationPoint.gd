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

static var _cache: Dictionary = {}
static var _loaded: bool = false
static var _region: MapRegion = null
static var _wild: PackedByteArray = PackedByteArray()
static var _ids: PackedByteArray = PackedByteArray()
static var _bboxes: Array = []

static func resolve(loc_name: String, rng: RandomNumberGenerator, pool_hint: String = "") -> ResolvedLocation:
	if rng == null and loc_name != "" and loc_name != GenConstants.GUILD_HOME:
		push_error("LocationPoint: resolve('%s') called without an rng" % loc_name)
	if rng == null or loc_name == "" or loc_name == GenConstants.GUILD_HOME:
		return home()
	var row_name: String = String(ALIASES.get(loc_name, loc_name))
	var data: LocationData = DataManager.locations.get(row_name) as LocationData
	if data == null or data.location_type == "Domain":
		return null
	var out: ResolvedLocation = null
	if data.location_type == "Country":
		out = _country(row_name, rng, pool_hint)
	elif _cache.has(row_name):
		out = (_cache[row_name] as ResolvedLocation).copy()
	else:
		_load()
		var r: int = -1
		if _region != null:
			for i: int in _region.count():
				if _region.name_of(i) == row_name:
					r = i
					break
		out = _wild_point(r, rng) if r >= WATER_REGIONS else _fixed(row_name, data, r)
		if out == null:
			return null
		out.name = row_name
		if r < WATER_REGIONS:
			_cache[row_name] = out.copy()
	out.loc_name = loc_name
	return out

static func home() -> ResolvedLocation:
	var out: ResolvedLocation = _settlement(MapSettlements.load_default().index_of_key(GenConstants.GUILD_HOME), false)
	out.kind = &"home"
	out.name = GenConstants.GUILD_HOME
	out.loc_name = GenConstants.GUILD_HOME
	out.local = true
	return out

static func reset() -> void:
	_cache.clear()
	_loaded = false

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

#Wild point ladder: wild blocks, loose wild blocks, the region anchor, the nearest town of its nation, then home().
static func _wild_point(r: int, rng: RandomNumberGenerator) -> ResolvedLocation:
	_load()
	var rec: Dictionary = _region.record(r) if _region != null else {}
	var out: ResolvedLocation = ResolvedLocation.new()
	out.kind = &"region"
	out.region_index = r
	out.name = String(rec.get("name", ""))
	out.tier = -1
	var box: Array = _bboxes[r] if r < _bboxes.size() else []
	if _wild.size() == RW * RH and _ids.size() == RW * RH and box.size() == 4:
		for i: int in TRIES * 2:
			var bx: int = rng.randi_range(int(box[0]) >> 1, int(box[2]) >> 1)
			var bz: int = rng.randi_range(int(box[1]) >> 1, int(box[3]) >> 1)
			var j: int = bz * RW + bx
			if _ids[j] == r + 1 and (_wild[j] & (BIT_WILD if i < TRIES else BIT_LOOSE)) != 0:
				out.img_px = Vector2(bx * 2 + rng.randf() * 2.0, bz * 2 + rng.randf() * 2.0)
				out.tier = 0 if i < TRIES else 1
				break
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
