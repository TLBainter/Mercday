class_name MapAmbienceClassifier extends RefCounted
#Ambience class of an image point from baked data: a settlement rect first, then water at the point or on a near ring,
#then the land class: the region category, then terrace height, then the ground palette class of the block
#(GROUND_CLASS), else the default class. On a snowy climate cell (set_climate) a class with no generic Cold or Any row in
#MapAmbience.tsv is snow, and land at terrace Mountain Level or over is mountain; ground painted snow is snow in every
#season. A cell turns snowy when its daily mean temperature falls under Freeze C - Snow Band C and back over
#Freeze C + Snow Band C and keeps its state between. Land with sea on its far ring is coast unless it is snow or lies on
#a snowy cell. Water with no such row is snow land unless a Water place row of MapAmbience.tsv names one of its
#places. Every result carries cold, true on a snowy cell. The nation is Cyfrolaef inside its walled mask, else the
#nation map. Outside a settlement, the label key of each volcano within Volcano Px and on land the At key of each mist
#area (MapMistAreaTable) whose ellipse holds the point join the places. MapAmbienceEmitters
#bakes the snow-free classes (_base) once and resolves them for open and snowy cells (_resolve).

const RING_STEPS: int = 8
const SHORE_FILE: String = "shore_dist.res"
const LABELS_FILE: String = "labels.tres"
#Shore distance past the baked range.
const OPEN_SEA: int = 255
const VOLCANO_TYPE: String = "volcano"
const SETTLE_KIND: Dictionary = {"capital": "city", "city": "city", "temple": "temple", "station": "station"}
const LAND_CATEGORY: Dictionary = {
	"forest": "forest", "wood": "forest", "pines": "forest", "taiga": "forest", "boreal forest": "forest",
	"thicket": "forest", "mountains": "mountain", "mountain": "mountain", "pass": "mountain", "ridge": "mountain",
	"canyon": "mountain", "tundra": "snow", "icefield": "snow", "prairie": "prairie", "plains": "prairie",
	"grassland": "prairie", "savanna": "prairie", "flats": "prairie", "mounds": "prairie", "hills": "prairie",
	"peninsula": "prairie", "desert": "desert", "sands": "desert", "wasteland": "desert", "marsh": "marsh",
	"swamp": "marsh", "bog": "marsh", "fen": "marsh", "wetland": "marsh",
}
#Ambience class of a ground palette class (palette_table.json "classes"); unlisted ground has none.
const GROUND_CLASS: Dictionary = {
	"Forest floor": "forest", "Pine floor": "forest", "Purple forest": "forest", "Snow": "snow", "Glacier ice": "snow",
	"Sea ice": "snow", "Sand": "desert", "Grass": "prairie", "Dry grass": "prairie", "Prairie": "prairie",
	"Wheat field": "prairie", "Marsh": "marsh",
}
const PALETTE_FILE: String = "palette_table.json"
#Palette index where water starts; land index = class id * 4 + tone.
const WATER_INDEX: int = 128
const RIVER_CATEGORY: PackedStringArray = ["river", "waterway"]
const LAKE_CATEGORY: PackedStringArray = ["lake"]

#Ring radii, Coast Cells, Mountain Level, the snow thresholds and the coast, volcano and settlement reaches
#(MapAmbienceTuning).
var _t: MapAmbienceTuning = MapAmbienceTuning.shared()
var _table: MapAmbienceTable = null
var _region: MapRegion = null
var _settlements: MapSettlements = null
var _shore: Image = null
#{key, pos} per volcano label.
var _volcanoes: Array[Dictionary] = []
#{key, centre, radii} per mist area.
var _mists: Array[Dictionary] = []
var _climate: MapClimate = null
#Palette index per block, null without a bake.
var _ground: Image = null
#Ground palette class id -> ambience class.
var _ground_ids: Dictionary = {}
#Climate cell -> true while snowy, and the climate minute that state was read at.
var _snow: Dictionary = {}
var _snow_minute: Dictionary = {}
#Place keys of the Water place rows of MapAmbience.tsv.
var _water_places: PackedStringArray = PackedStringArray()
#settlement_at candidates of the table _settle_of: settlement index, rect grown by Settle Margin Px, centre.
var _settle_of: MapSettlements = null
var _settle_ids: PackedInt32Array = PackedInt32Array()
var _settle_rects: Array[Rect2] = []
var _settle_at: PackedVector2Array = PackedVector2Array()
#RING_STEPS offsets of a ring by radius.
static var _ring_offsets: Dictionary = {}


static func load_default(at_climate: MapClimate = null) -> MapAmbienceClassifier:
	var out: MapAmbienceClassifier = MapAmbienceClassifier.new()
	out.set_climate(at_climate)
	out._region = MapRegion.load_default()
	out._settlements = MapSettlements.load_default()
	var path: String = MapData.BAKED_DIR + SHORE_FILE
	if ResourceLoader.exists(path):
		out._shore = ResourceLoader.load(path) as Image
	out._ground = MapData.cell_color()
	out._table = MapAmbienceTable.load_default()
	out._water_places = out._table.place_keys(MapAudioBuses.WATER)
	var palette: Variant = MapData.read_json(MapData.BAKED_DIR + PALETTE_FILE)
	if palette is Dictionary:
		var classes: Dictionary = (palette as Dictionary).get("classes", {})
		for name: String in classes:
			if GROUND_CLASS.has(name):
				out._ground_ids[int(classes[name]) >> 2] = GROUND_CLASS[name]
	out._volcanoes = volcano_labels()
	for a: Dictionary in MapMistAreaTable.shared().areas:
		out._mists.append({"key": a["key"], "centre": a["centre"], "radii": a["radii"]})
	return out


#{key, pos} in img px per volcano POI label of the baked label set; empty when the map is not baked.
static func volcano_labels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not ResourceLoader.exists(MapData.BAKED_DIR + LABELS_FILE):
		return out
	var labels: MapLabelSet = ResourceLoader.load(MapData.BAKED_DIR + LABELS_FILE) as MapLabelSet
	if labels == null:
		return out
	for i: int in mini(labels.count(), labels.types.size()):
		if labels.types[i] == VOLCANO_TYPE and labels.tiers[i] == MapLabelSet.Tier.POI:
			out.append({"key": labels.keys[i], "pos": Vector2(labels.pos[i].x, labels.pos[i].z)})
	return out


#{class, nation, places}, plus land on land ground; places holds the settlement id under p, else the region key, so
#region place rows never cover a settlement.
func classify(p: Vector2, settlements: bool = true) -> Dictionary:
	return _resolve(_base(p, settlements), snowy(p))


#classify with no snow: land carries its snow-free land class and sea, its far ring points on sea.
func _base(p: Vector2, settlements: bool) -> Dictionary:
	var places: PackedStringArray = PackedStringArray()
	var settle: int = settlement_at(p) if settlements else -1
	if settle >= 0:
		var rec: Dictionary = _settlements.record(settle)
		places.append(String(rec.get("id", "")).to_lower())
		return {"class": SETTLE_KIND[String(rec.get("kind", ""))], "nation": int(rec.get("nation", 0)), "places": places}
	for v: Dictionary in _volcanoes:
		if p.distance_to(v["pos"]) <= _t.volcano_px:
			places.append(v["key"])
	if _is_water(p):
		return _water(p, p, places)
	var near: PackedVector2Array = ring(p, _t.near_ring_px)
	for q: Vector2 in near:
		if _is_water(q):
			return _water(q, p, places)
	_add_region(places, p)
	for a: Dictionary in _mists:
		if ((p - (a["centre"] as Vector2)) / (a["radii"] as Vector2)).length() < 1.0 and not places.has(a["key"]):
			places.append(a["key"])
	var nation: int = nation_at(p)
	var lc: String = _open_land(p)
	var sea: int = 0
	for q: Vector2 in ring(p, _t.far_ring_px):
		if MapData.level_at_img(q) == MapConst.LEVEL_SEA:
			sea += 1
	return {"class": lc, "nation": nation, "places": places, "land": lc, "sea": sea, "high": _is_high(p)}


#Result of a _base classify on a snowy or open cell. On a snowy cell land goes through _cold_class and is never coast, and
#water with no cold row freezes to snow land unless a Water place row names one of its places.
func _resolve(base: Dictionary, snow: bool) -> Dictionary:
	if base.has("sea"):
		var lc: String = String(base["land"])
		if snow:
			lc = _cold_class(lc, bool(base["high"]))
		var coast: bool = int(base["sea"]) >= _t.coast_ring_min and not snow
		return {"class": "coast" if coast else lc, "nation": base["nation"], "places": base["places"], "land": lc,
			"cold": snow}
	if not snow or is_settle_class(String(base["class"])) or _suits_cold(String(base["class"])):
		return _with_cold(base, snow)
	for place: String in base["places"]:
		if _water_places.has(place):
			return _with_cold(base, true)
	return {"class": MapAmbienceTable.SNOW_CLASS, "nation": base["nation"], "places": base["places"],
		"land": MapAmbienceTable.SNOW_CLASS, "cold": true}


func _with_cold(base: Dictionary, cold: bool) -> Dictionary:
	if bool(base.get("cold", false)) == cold:
		return base
	var out: Dictionary = base.duplicate()
	out["cold"] = cold
	return out


#True when cls is the class of a settlement kind.
static func is_settle_class(cls: String) -> bool:
	return SETTLE_KIND.values().has(cls)


#True when land class cls has no generic row for a cold cell, so a snowy cell of it plays snow.
func turns_snow(cls: String) -> bool:
	return not _suits_cold(cls)


#True while class cls has a generic MapAmbience.tsv row that plays on a cold cell; true without a table.
func _suits_cold(cls: String) -> bool:
	return _table == null or _table.class_suits(cls, true)


#Land class cls on a snowy cell: mountain on high ground, else cls while it has a cold row, else snow.
func _cold_class(cls: String, high: bool) -> String:
	if high and _suits_cold(MapAmbienceTable.MOUNTAIN_CLASS):
		return MapAmbienceTable.MOUNTAIN_CLASS
	return cls if _suits_cold(cls) else MapAmbienceTable.SNOW_CLASS


#Ambience nation under p: Cyfrolaef inside its walled mask (Inside Walls), else the nation map.
static func nation_at(p: Vector2) -> int:
	if MapCyfrolaefTable.mask_at(p).r >= MapAmbienceTuning.shared().inside_walls:
		return MapCyfrolaefTable.NATION
	return MapData.nation_at_img(p)


#Climate whose temperature turns open ground to snow; null keeps the category classes. Forgets every snow state.
func set_climate(at_climate: MapClimate) -> void:
	_climate = at_climate
	_snow.clear()
	_snow_minute.clear()


func climate() -> MapClimate:
	return _climate


#True where the climate puts p at or under Freeze C; false without a climate.
func freezing(p: Vector2) -> bool:
	return _climate != null and _climate.temperature(_climate.cell_at(p)) <= _t.freeze_c


#True while the climate cell under p is snowy: it turns snowy under Freeze C - Snow Band C, open over
#Freeze C + Snow Band C, and between them keeps its last state (first seen: at or under Freeze C). Read once per climate
#minute. False without a climate.
func snowy(p: Vector2) -> bool:
	if _climate == null:
		return false
	var cell: int = _climate.cell_at(p)
	if int(_snow_minute.get(cell, -1)) == _climate.minute:
		return _snow[cell]
	var t: float = _climate.mean_temperature(cell)
	var held: bool = snow_state(bool(_snow.get(cell, t <= _t.freeze_c)), t)
	_snow[cell] = held
	_snow_minute[cell] = _climate.minute
	return held


#What snowy(p) returns now, read without touching the held states.
func snowy_peek(p: Vector2) -> bool:
	if _climate == null:
		return false
	var cell: int = _climate.cell_at(p)
	if int(_snow_minute.get(cell, -1)) == _climate.minute:
		return _snow[cell]
	var t: float = _climate.mean_temperature(cell)
	return snow_state(bool(_snow.get(cell, t <= _t.freeze_c)), t)


#Snowy state at t C from the held state: snowy under Freeze C - Snow Band C, open over Freeze C + Snow Band C, else
#held.
static func snow_state(held: bool, t: float) -> bool:
	var k: MapAmbienceTuning = MapAmbienceTuning.shared()
	if t < k.freeze_c - k.snow_band_c:
		return true
	if t > k.freeze_c + k.snow_band_c:
		return false
	return held


#Ambience class of the ground palette class of the block under p; blank for water, slots and unlisted ground.
func ground_class(p: Vector2) -> String:
	if _ground == null:
		return ""
	var b: Vector2i = MapSpace.img_to_block(p)
	if b.x < 0 or b.y < 0 or b.x >= _ground.get_width() or b.y >= _ground.get_height():
		return ""
	var index: int = _ground.get_pixel(b.x, b.y).r8
	return String(_ground_ids.get(index >> 2, "")) if index < WATER_INDEX else ""


#Land class from the region category, else terrace height, else the ground palette, else the default class; on a snowy
#cell it goes through _cold_class.
func land_class(p: Vector2) -> String:
	var cls: String = _open_land(p)
	return _cold_class(cls, _is_high(p)) if snowy(p) else cls


func _is_high(p: Vector2) -> bool:
	return (MapData.level_at_img(p) & ~(MapConst.POND_BIT | MapConst.TRAIL_BIT)) >= _t.mountain_level


#land_class with no snow.
func _open_land(p: Vector2) -> String:
	var cat: String = _category(p)
	var cls: String = MapAmbienceTable.DEFAULT_CLASS
	if LAND_CATEGORY.has(cat):
		cls = LAND_CATEGORY[cat]
	elif _is_high(p):
		cls = MapAmbienceTable.MOUNTAIN_CLASS
	else:
		var ground: String = ground_class(p)
		if not ground.is_empty():
			cls = ground
	return cls


static func ring(p: Vector2, r: float) -> PackedVector2Array:
	var off: PackedVector2Array = _ring_offsets.get(r, PackedVector2Array())
	if off.is_empty():
		for i: int in RING_STEPS:
			off.append(Vector2.from_angle(TAU * float(i) / float(RING_STEPS)) * r)
		_ring_offsets[r] = off
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(RING_STEPS)
	for i: int in RING_STEPS:
		out[i] = p + off[i]
	return out


func _water(w: Vector2, p: Vector2, places: PackedStringArray) -> Dictionary:
	_add_region(places, w)
	var cat: String = _category(w)
	var nation: int = _ring_nation(p)
	var shore: int = _shore_at(w)
	var cls: String = "sea"
	if LAKE_CATEGORY.has(cat):
		cls = "lakeside" if shore <= _t.coast_cells else "lake"
	elif RIVER_CATEGORY.has(cat) or (MapData.level_at_img(w) == MapConst.LEVEL_WATER and cat.is_empty()):
		cls = _river_kind(p)
	elif shore <= _t.coast_cells:
		cls = "coast"
	return {"class": cls, "nation": nation, "places": places}


#River near the sea is a mouth; else the snow-free land the far ring mostly sees picks a forest or mountain river.
func _river_kind(p: Vector2) -> String:
	var counts: Dictionary = {}
	for q: Vector2 in ring(p, _t.far_ring_px):
		var level: int = MapData.level_at_img(q)
		var cat: String = _category(q)
		if level == MapConst.LEVEL_SEA and not RIVER_CATEGORY.has(cat) and not LAKE_CATEGORY.has(cat):
			return "river_mouth"
		if level > MapConst.LEVEL_WATER:
			var c: String = _open_land(q)
			counts[c] = int(counts.get(c, 0)) + 1
	var best: String = ""
	for c: String in ["forest", "mountain"]:
		if int(counts.get(c, 0)) * 2 > RING_STEPS and best.is_empty():
			best = c
	return "river_" + best if not best.is_empty() else "river"


func _is_water(p: Vector2) -> bool:
	return MapData.level_at_img(p) <= MapConst.LEVEL_WATER


func _category(p: Vector2) -> String:
	return _region.category_of(_region.id_at(p)) if _region != null else ""


func _add_region(places: PackedStringArray, p: Vector2) -> void:
	if _region == null:
		return
	var key: String = String(_region.record(_region.id_at(p)).get("key", ""))
	if not key.is_empty() and not places.has(key):
		places.append(key)


#Nation under p, else the most common nation on the far ring; 0 on open sea.
func _ring_nation(p: Vector2) -> int:
	var own: int = nation_at(p)
	if own != 0:
		return own
	var counts: Dictionary = {}
	var best: int = 0
	for q: Vector2 in ring(p, _t.far_ring_px):
		var n: int = nation_at(q)
		if n == 0:
			continue
		counts[n] = int(counts.get(n, 0)) + 1
		if best == 0 or int(counts[n]) > int(counts[best]):
			best = n
	return best


func _shore_at(p: Vector2) -> int:
	if _shore == null:
		return OPEN_SEA
	var b: Vector2i = MapSpace.img_to_block(p)
	if b.x < 0 or b.y < 0 or b.x >= _shore.get_width() or b.y >= _shore.get_height():
		return OPEN_SEA
	return _shore.get_pixel(b.x, b.y).r8


func settlement_table() -> MapSettlements:
	return _settlements


#Settlement indexes with a classed kind and a rect, and their rects grown by Settle Margin Px, in table order; callers
#must not change either.
func settlement_ids() -> PackedInt32Array:
	if _settlements != null and _settle_of != _settlements:
		_index_settlements()
	return _settle_ids


func settlement_rects() -> Array[Rect2]:
	if _settlements != null and _settle_of != _settlements:
		_index_settlements()
	return _settle_rects


#Nearest settlement whose rect, grown by Settle Margin Px, holds p and whose kind has a class; -1 when none.
func settlement_at(p: Vector2) -> int:
	if _settlements == null:
		return -1
	if _settle_of != _settlements:
		_index_settlements()
	var best: int = -1
	var best_d: float = INF
	for k: int in _settle_ids.size():
		if not _settle_rects[k].has_point(p):
			continue
		var d: float = p.distance_squared_to(_settle_at[k])
		if d < best_d:
			best_d = d
			best = _settle_ids[k]
	return best


#Index, grown rect and centre of each settlement with a classed kind and a rect, in table order.
func _index_settlements() -> void:
	_settle_of = _settlements
	_settle_ids.clear()
	_settle_rects.clear()
	_settle_at.clear()
	for i: int in _settlements.count():
		var rec: Dictionary = _settlements.record(i)
		if not SETTLE_KIND.has(String(rec.get("kind", ""))):
			continue
		var r: Array = rec.get("rect", [])
		if r.size() < 4:
			continue
		var corner: Vector2 = Vector2(float(r[0]), float(r[1]))
		var rect: Rect2 = Rect2(corner, Vector2(float(r[2]), float(r[3])) - corner)
		_settle_ids.append(i)
		_settle_rects.append(rect.grow(_t.settle_margin_px))
		_settle_at.append(Vector2(float(rec.get("x", 0)), float(rec.get("z", 0))))
