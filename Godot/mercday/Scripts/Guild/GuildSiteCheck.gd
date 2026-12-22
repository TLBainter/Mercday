class_name GuildSiteCheck
extends RefCounted

#Tests one guild reserve (81 x 90 image px) against the baked map. Cells are 2 px blocks. A cell code is the first
#blocker found: 1 water, 2 town or landmark, 3 railway, 4 road or trail, 5 outside the reserve nation or its lift group,
#6 steep (a reserve level more than MAX_STEPS terraces from its median). The layer dictionary holds equal sized byte
#arrays; lift is block_lift, so every reserve block rises with one hover lift group.

const RESERVE_PX: Vector2i = Vector2i(81, 90)
const MAX_STEPS: int = 2
const LEVEL_MASK: int = 63
const POND_BIT: int = 128
const NATION_MASK: int = 127
const CODE_OK: int = 0
const CODE_WATER: int = 1
const CODE_TOWN: int = 2
const CODE_RAIL: int = 3
const CODE_ROAD: int = 4
const CODE_NATION: int = 5
const CODE_STEEP: int = 6
const REASONS: PackedStringArray = [
	"Clear ground", "Water in the way", "A town or landmark is too close", "A railway is too close",
	"A road or trail crosses it", "Outside the guild lands of one nation", "The ground is too steep"]
const LAYER_FILES: Dictionary = {
	&"river": "river_mask.res", &"rail": "rail_mask.res", &"town": "settle_owner.res", &"trail": "trail_mask.res"}

static var _baked: Dictionary = {}


#Layers read from the baked map; empty when a file is missing. Cached until reset().
static func baked_layers() -> Dictionary:
	if not _baked.is_empty():
		return _baked
	var level: Image = MapData.block_level()
	var nation: Image = MapData.block_nation()
	var lift: Image = MapData.block_lift()
	if level == null or nation == null or lift == null or lift.get_size() != level.get_size():
		return {}
	var imgs: Dictionary = {}
	for key: StringName in LAYER_FILES:
		var path: String = MapData.BAKED_DIR + String(LAYER_FILES[key])
		var img: Image = null
		if ResourceLoader.exists(path):
			img = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Image
		if img == null or img.get_size() != level.get_size():
			return {}
		imgs[key] = img.get_data()
	_baked = make_layers(level.get_data(), nation.get_data(), imgs[&"river"], imgs[&"rail"], imgs[&"town"],
		imgs[&"trail"], level.get_width(), level.get_height(), lift.get_data())
	return _baked


static func reset() -> void:
	_baked = {}


static func make_layers(level: PackedByteArray, nation: PackedByteArray, river: PackedByteArray, rail: PackedByteArray,
		town: PackedByteArray, trail: PackedByteArray, w: int, h: int,
		lift: PackedByteArray = PackedByteArray()) -> Dictionary:
	return {"w": w, "h": h, "level": level, "nation": nation, "river": river, "rail": rail, "town": town, "trail": trail,
		"lift": lift if not lift.is_empty() else nation}


#The cells a reserve at origin covers; the caller tests the map bounds.
static func cell_rect(origin: Vector2i) -> Rect2i:
	var x0: int = origin.x >> 1
	var y0: int = origin.y >> 1
	return Rect2i(x0, y0, ((origin.x + RESERVE_PX.x - 1) >> 1) - x0 + 1, ((origin.y + RESERVE_PX.y - 1) >> 1) - y0 + 1)


static func cell_code(lv: PackedByteArray, river: PackedByteArray, town: PackedByteArray, rail: PackedByteArray,
		trail: PackedByteArray, nat: PackedByteArray, i: int, nation: int, lift: PackedByteArray, group: int) -> int:
	var v: int = lv[i]
	if (v & LEVEL_MASK) <= MapConst.LEVEL_RIVER_FLOOR or (v & POND_BIT) != 0 or river[i] != 0:
		return CODE_WATER
	if town[i] != 0:
		return CODE_TOWN
	if rail[i] != 0:
		return CODE_RAIL
	if trail[i] != 0:
		return CODE_ROAD
	if (nat[i] & NATION_MASK) != nation or BakeLiftGroups.lift_class(lift[i]) != group:
		return CODE_NATION
	return CODE_OK


#Largest distance in terraces between the median level of the cells in rect and any level in it.
static func steps_off(level: PackedByteArray, w: int, rect: Rect2i) -> int:
	var hist: PackedInt32Array = PackedInt32Array()
	hist.resize(LEVEL_MASK + 1)
	var lo: int = LEVEL_MASK
	var hi: int = 0
	for y: int in range(rect.position.y, rect.end.y):
		var row: int = y * w
		for x: int in range(rect.position.x, rect.end.x):
			var v: int = level[row + x] & LEVEL_MASK
			hist[v] += 1
			lo = mini(lo, v)
			hi = maxi(hi, v)
	var half: int = (rect.size.x * rect.size.y + 1) >> 1
	var acc: int = 0
	var median: int = lo
	for v: int in range(lo, hi + 1):
		acc += hist[v]
		if acc >= half:
			median = v
			break
	return maxi(hi - median, median - lo)


#{ok, code, reason, nation, group, diff, lo, hi}; nation and group (lift class) are read under the reserve centre.
#layers defaults to the baked map.
static func check(origin: Vector2i, layers: Dictionary = {}) -> Dictionary:
	var l: Dictionary = layers if not layers.is_empty() else baked_layers()
	var out: Dictionary = {"ok": false, "code": CODE_NATION, "reason": REASONS[CODE_NATION], "nation": 0, "group": 0,
		"diff": 0, "lo": 0, "hi": 0}
	if l.is_empty():
		out["reason"] = "Map data is missing"
		return out
	var w: int = l["w"]
	var h: int = l["h"]
	var r: Rect2i = cell_rect(origin)
	if r.position.x < 0 or r.position.y < 0 or r.end.x > w or r.end.y > h:
		return out
	var lv: PackedByteArray = l["level"]
	var nat: PackedByteArray = l["nation"]
	var river: PackedByteArray = l["river"]
	var town: PackedByteArray = l["town"]
	var rail: PackedByteArray = l["rail"]
	var trail: PackedByteArray = l["trail"]
	var lift: PackedByteArray = l.get("lift", nat)
	var centre: int = (r.position.y + (r.size.y >> 1)) * w + r.position.x + (r.size.x >> 1)
	var nation: int = nat[centre] & NATION_MASK
	var group: int = BakeLiftGroups.lift_class(lift[centre])
	var seen: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0])
	var lo: int = LEVEL_MASK
	var hi: int = 0
	for y: int in range(r.position.y, r.end.y):
		var row: int = y * w
		for x: int in range(r.position.x, r.end.x):
			var i: int = row + x
			seen[cell_code(lv, river, town, rail, trail, nat, i, nation, lift, group)] += 1
			var v: int = lv[i] & LEVEL_MASK
			lo = mini(lo, v)
			hi = maxi(hi, v)
	out["nation"] = nation
	out["group"] = group
	out["diff"] = GuildSites.difficulty(nation)
	out["lo"] = lo
	out["hi"] = hi
	var code: int = CODE_OK
	for c: int in range(CODE_WATER, CODE_STEEP):
		if seen[c] > 0:
			code = c
			break
	if code == CODE_OK and not GuildSites.is_legal(nation):
		code = CODE_NATION
	if code == CODE_OK and steps_off(lv, w, r) > MAX_STEPS:
		code = CODE_STEEP
	out["code"] = code
	out["reason"] = REASONS[code]
	out["ok"] = code == CODE_OK
	return out
