class_name GuildSites
extends RefCounted

#Building areas: where a guild hall may stand. Read from the map bake; the areas list per legal nation the reserve
#origins (image px) that pass the strict ground test, and the mask marks the cells around their centres. Each legal
#nation offers one to three build sites picked from those origins, spaced as far apart as the reserves allow.

const FILE: String = "guild_sites.json"
const MASK_FILE: String = "guild_mask.res"
const RESERVE_CENTRE: Vector2i = Vector2i(40, 45)
const LABEL_OFFSET: Vector2 = Vector2(39.0, 30.0)
const MAX_SITES: int = 3
const LETTERS: String = "ABC"
const SITE_TEXT: String = "Site %s (near %s)"
const LABELS_FILE: String = "labels.tres"
#Legal hall nations with their difficulty in stars.
const DIFFICULTY: Dictionary = {
	"Kathaya": 1, "Suorr": 1, "Aerdis": 2, "Copari": 2, "Aldurstein": 3, "Buern": 4, "Zukei": 4,
	"Vaernebo": 5, "Rossade": 4, "Miliim": 3}

static var _data: Dictionary = {}
static var _mask: Image = null
static var _loaded: bool = false
static var _ids: Dictionary = {}
#World seed -> nation -> picked sites without their shown names.
static var _sites: Dictionary = {}
static var _labels: MapLabelSet = null
static var _regions: MapRegion = null


static func nation_id(short_name: String) -> int:
	if _ids.is_empty():
		for i: int in range(1, MapNations.COUNT + 1):
			_ids[MapNations.short_name_of(i)] = i
	return int(_ids.get(short_name, 0))


static func legal_ids() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for short_name: String in DIFFICULTY:
		out.append(nation_id(short_name))
	return out


static func is_legal(nation: int) -> bool:
	return legal_ids().has(nation) and nation > 0


static func difficulty(nation: int) -> int:
	return int(DIFFICULTY.get(MapNations.short_name_of(nation), 0))


#Every area, or those of one nation: {nation, rung, count, centre: Vector2i, bounds: Rect2i, origins: Array[Vector2i]}.
static func areas(nation: int = -1) -> Array[Dictionary]:
	_load()
	var out: Array[Dictionary] = []
	for row: Variant in _data.get("areas", []):
		var a: Dictionary = _area(row as Dictionary)
		if nation < 0 or int(a["nation"]) == nation:
			out.append(a)
	return out


#{id, nation, origin, img, area, name, lo, hi, group} per build site; [] for a nation that is not legal.
static func sites(nation: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_legal(nation):
		return out
	var seed_value: int = GuildHallState.hall_seed()
	if not _sites.has(seed_value):
		_sites[seed_value] = {}
	var by_nation: Dictionary = _sites[seed_value]
	if not by_nation.has(nation):
		by_nation[nation] = _pick_sites(nation)
	var picked: Array = by_nation[nation]
	for i: int in picked.size():
		var row: Dictionary = (picked[i] as Dictionary).duplicate()
		row["name"] = SITE_TEXT % [LETTERS[i], near_name(Vector2(Vector2i(row["origin"]) + RESERVE_CENTRE), nation)]
		out.append(row)
	return out


#The site of id "<nation>_<index>"; {} for an unknown id.
static func site(id: String) -> Dictionary:
	var parts: PackedStringArray = id.split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return {}
	var list: Array[Dictionary] = sites(parts[0].to_int())
	var index: int = parts[1].to_int()
	return list[index] if index >= 0 and index < list.size() else {}


#The name a place inside nation is known by: the nearest point of interest, else the nearest city, else the region
#under img_p, else the nation name.
static func near_name(img_p: Vector2, nation: int) -> String:
	var labels: MapLabelSet = _label_set()
	if labels != null:
		for tiers: Array in [[MapLabelSet.Tier.POI], [MapLabelSet.Tier.CITY, MapLabelSet.Tier.CAPITAL]]:
			var best: String = ""
			var best_d: float = INF
			for i: int in mini(labels.count(), labels.nations.size()):
				if int(labels.nations[i]) != nation or not tiers.has(int(labels.tiers[i])):
					continue
				var d: float = img_p.distance_squared_to(Vector2(labels.pos[i].x, labels.pos[i].z))
				if d < best_d:
					best_d = d
					best = labels.texts[i]
			if best != "":
				return best
	if _regions == null:
		_regions = MapRegion.load_default()
	if _regions != null:
		var region: String = _regions.name_of(_regions.id_at(img_p))
		if region != "":
			return region
	return MapNations.short_name_of(nation)


#True when the reserve centre of origin lies on an area cell.
static func contains(origin: Vector2i) -> bool:
	_load()
	if _mask == null:
		return false
	var c: Vector2i = (origin + RESERVE_CENTRE) / 2
	if c.x < 0 or c.y < 0 or c.x >= _mask.get_width() or c.y >= _mask.get_height():
		return false
	return _mask.get_pixel(c.x, c.y).r8 > 0


#The Main Hall label point for a reserve at origin.
static func label_point(origin: Vector2i) -> Vector2:
	return Vector2(origin) + LABEL_OFFSET


static func reset() -> void:
	_data = {}
	_mask = null
	_loaded = false
	_sites = {}


#Replaces the areas and mask; data has the layout of the baked file.
static func load_data(data: Dictionary, mask: Image = null) -> void:
	_data = data
	_mask = mask
	_loaded = true
	_sites = {}


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = MapData.read_json(MapData.BAKED_DIR + FILE)
	_data = parsed as Dictionary if parsed is Dictionary else {}
	var path: String = MapData.BAKED_DIR + MASK_FILE
	if ResourceLoader.exists(path):
		_mask = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Image


static func _area(row: Dictionary) -> Dictionary:
	var o: Array = row.get("origins", []) as Array
	var points: Array[Vector2i] = []
	for i: int in range(0, o.size() - 1, 2):
		points.append(Vector2i(int(o[i]), int(o[i + 1])))
	var c: Array = row.get("centre", [0, 0]) as Array
	var b: Array = row.get("bounds", [0, 0, 0, 0]) as Array
	return {"nation": int(row.get("nation", 0)), "rung": int(row.get("rung", 0)), "count": int(row.get("count", 0)),
		"centre": Vector2i(int(c[0]), int(c[1])),
		"bounds": Rect2i(int(b[0]), int(b[1]), int(b[2]) - int(b[0]), int(b[3]) - int(b[1])), "origins": points}


#First the passing origin nearest the centre of the largest area, then each time the passing origin farthest from the
#sites kept whose reserve overlaps none of them. Origins are checked only when they come up.
static func _pick_sites(nation: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = areas(nation)
	var pool: Array[Dictionary] = []
	var centre: Vector2 = Vector2.ZERO
	var largest: int = -1
	for a: int in list.size():
		if int(list[a]["count"]) > largest:
			largest = int(list[a]["count"])
			centre = Vector2(list[a]["centre"])
		for o: Vector2i in list[a]["origins"]:
			pool.append({"origin": o, "area": a})
	var kept: Array[Dictionary] = []
	while kept.size() < MAX_SITES and not pool.is_empty():
		var best: int = -1
		var best_d: float = -INF
		for i: int in pool.size():
			var d: float = _spread(Vector2i(pool[i]["origin"]), kept, centre)
			if d > best_d:
				best_d = d
				best = i
		if best < 0:
			break
		var pick: Dictionary = pool[best]
		pool.remove_at(best)
		var info: Dictionary = GuildSiteCheck.check(pick["origin"])
		if not bool(info["ok"]) or int(info["nation"]) != nation:
			continue
		var o: Vector2i = pick["origin"]
		kept.append({"id": "%d_%d" % [nation, kept.size()], "nation": nation, "origin": o, "img": label_point(o),
			"area": int(pick["area"]), "lo": int(info["lo"]), "hi": int(info["hi"]), "group": int(info["group"])})
	return kept


#How well origin spreads the kept sites: the smallest distance to them, or nearness to centre for the first; -INF
#when its reserve overlaps a kept one.
static func _spread(origin: Vector2i, kept: Array[Dictionary], centre: Vector2) -> float:
	if kept.is_empty():
		return -Vector2(origin).distance_squared_to(centre)
	var box: Rect2i = Rect2i(origin, GuildSiteCheck.RESERVE_PX)
	var nearest: float = INF
	for k: Dictionary in kept:
		var o: Vector2i = k["origin"]
		if box.intersects(Rect2i(o, GuildSiteCheck.RESERVE_PX)):
			return -INF
		nearest = minf(nearest, Vector2(origin).distance_squared_to(Vector2(o)))
	return nearest


static func _label_set() -> MapLabelSet:
	if _labels == null and ResourceLoader.exists(MapData.BAKED_DIR + LABELS_FILE):
		_labels = ResourceLoader.load(MapData.BAKED_DIR + LABELS_FILE) as MapLabelSet
	return _labels
