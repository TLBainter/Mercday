class_name MapRegionWeather extends RefCounted
#Place weather rows from TSVs/MapRegionWeather.tsv: Region (comma list of region keys or categories, blank = all),
#Nation (short name, blank = all), Season (Any, Spring, Summer, Autumn, Winter), Time (Any, Day, Night), one ambient
#weight column per weather kind, Ambient Chance (chance per hour that the ambient weather re-rolls), Storm Rate
#(system spawn chance per try at full suitability), Storm Kinds (system kinds that may spawn), Temperature (C offset),
#Moisture (0..1), Wind (speed multiplier) and the storm response multipliers Storm Feed (Middle and Heighten phase
#weight), Storm Drag (Fade weight), Storm Kill (End weight), Storm Speed, Storm Split (split chance) and Storm Charge
#(charge target), 1 when no row sets them. Matching rows merge from least to most specific (region key, category,
#nation, season, time): a blank cell keeps the less specific value, and the kind weights replace as one block when any
#weight cell is set. A merged row's precip_share is the weight share of kinds with rain or snow. The STORM_KINDS
#columns load as 0, since those kinds come only from moving storms.

const PATH: String = "res://TSVs/MapRegionWeather.tsv"
const SEASONS: PackedStringArray = ["spring", "summer", "autumn", "winter"]
const RANK_KEY: int = 16
const RANK_CATEGORY: int = 8
const RANK_NATION: int = 4
const RANK_SEASON: int = 2
const RANK_TIME: int = 1
const SCALARS: Dictionary = {"Ambient Chance": "ambient_chance", "Storm Rate": "storm_rate", "Temperature": "temp",
	"Moisture": "moisture", "Wind": "wind", "Storm Feed": "storm_feed", "Storm Drag": "storm_drag", "Storm Kill": "storm_kill",
	"Storm Speed": "storm_speed", "Storm Split": "storm_split", "Storm Charge": "storm_charge"}
const DEFAULTS: Dictionary = {"ambient_chance": 0.12, "storm_rate": 0.3, "temp": 0.0, "moisture": 0.5, "wind": 1.0,
	"storm_feed": 1.0, "storm_drag": 1.0, "storm_kill": 1.0, "storm_speed": 1.0, "storm_split": 1.0, "storm_charge": 1.0}
const STORM_RESPONSE: PackedStringArray = ["storm_feed", "storm_drag", "storm_kill", "storm_speed", "storm_split",
	"storm_charge"]
const STORM_KINDS: Array[StringName] = [&"heavy_rain", &"thunderstorm", &"blizzard", &"sandstorm", &"seastorm"]

#Kind ids in weight order, from MapWeatherKinds.
var kind_ids: Array[StringName] = []
#1 per kind id with rain or snow.
var precip: PackedByteArray = PackedByteArray()
#1 per kind id that drops snow.
var snowing: PackedByteArray = PackedByteArray()
#1 per kind id in STORM_KINDS.
var storm: PackedByteArray = PackedByteArray()
#Each row: {regions PackedStringArray, nation, season ("" any), night (-1 any, 0 day, 1 night), weights
#(PackedFloat32Array or empty), scalars {field: float}, storm_kinds (Array of StringName or null when blank), line}.
var rows: Array[Dictionary] = []
var errors: PackedStringArray = PackedStringArray()
var _merged: Dictionary = {}


static func load_default(kinds: MapWeatherKinds = null) -> MapRegionWeather:
	return from_rows(TsvReader.header_rows(TsvReader.load_tsv(PATH), PATH.get_file(), _not_blank),
		kinds if kinds != null else MapWeatherKinds.shared())


static func _not_blank(d: Dictionary) -> bool:
	for k: Variant in d:
		if String(d[k]).strip_edges() != "":
			return true
	return false


static func from_rows(raw: Array[Dictionary], kinds: MapWeatherKinds) -> MapRegionWeather:
	var out: MapRegionWeather = MapRegionWeather.new()
	for id: Variant in kinds.ids():
		out.kind_ids.append(id as StringName)
		var look: Dictionary = kinds.profile(id as StringName)
		out.precip.append(int(float(look["rain"]) > 0.0 or float(look["snow"]) > 0.0))
		out.snowing.append(int(float(look["snow"]) > 0.0))
		out.storm.append(int(STORM_KINDS.has(id as StringName)))
	for d: Dictionary in raw:
		var line: int = int(d.get("_row", 0))
		var nation_name: String = String(d.get("Nation", ""))
		var nation: int = MapAmbienceTable.nation_id(nation_name)
		var season: String = String(d.get("Season", "")).strip_edges().to_lower()
		var night: int = _night_of(String(d.get("Time", "")))
		if nation < 0:
			out.errors.append("line %d: unknown nation %s" % [line, nation_name])
			continue
		if season == "any":
			season = ""
		if not season.is_empty() and not SEASONS.has(season):
			out.errors.append("line %d: Season must be Any, Spring, Summer, Autumn or Winter" % line)
			continue
		if night == -2:
			out.errors.append("line %d: Time must be Any, Day or Night" % line)
			continue
		var weights: PackedFloat32Array = PackedFloat32Array()
		var any_weight: bool = false
		for k: int in out.kind_ids.size():
			var raw_w: String = String(d.get(String(kinds.profile(out.kind_ids[k])["name"]), "")).strip_edges()
			any_weight = any_weight or not raw_w.is_empty()
			weights.append(maxf(0.0, raw_w.to_float()) if raw_w.is_valid_float() and out.storm[k] == 0 else 0.0)
		var scalars: Dictionary = {}
		for col: String in SCALARS:
			var raw_s: String = String(d.get(col, "")).strip_edges()
			if raw_s.is_valid_float():
				scalars[SCALARS[col]] = raw_s.to_float()
			elif not raw_s.is_empty():
				out.errors.append("line %d: %s is not a number" % [line, col])
		var storm: Variant = null
		var raw_k: String = String(d.get("Storm Kinds", "")).strip_edges()
		if not raw_k.is_empty():
			var ids: Array[StringName] = []
			for part: String in TsvReader.split_field(raw_k):
				ids.append(MapWeatherKinds.id_of(part))
			storm = ids
		var regions: PackedStringArray = PackedStringArray(TsvReader.split_field(String(d.get("Region", "")).to_lower()))
		out.rows.append({"regions": regions, "nation": nation,
			"season": season, "night": night, "weights": weights if any_weight else PackedFloat32Array(),
			"scalars": scalars, "storm_kinds": storm, "line": line})
	return out


static func _night_of(s: String) -> int:
	match s.strip_edges().to_lower():
		"", "any":
			return -1
		"day":
			return 0
		"night":
			return 1
	return -2


#Specificity of row for a place, or -1 when it does not match.
static func rank_of(row: Dictionary, key: String, category: String, nation: int, season: String, night: bool) -> int:
	var rank: int = 0
	var regions: PackedStringArray = row["regions"]
	if not regions.is_empty():
		if not key.is_empty() and regions.has(key):
			rank += RANK_KEY
		elif not category.is_empty() and regions.has(category):
			rank += RANK_CATEGORY
		else:
			return -1
	if int(row["nation"]) != 0:
		if int(row["nation"]) != nation:
			return -1
		rank += RANK_NATION
	if not String(row["season"]).is_empty():
		if row["season"] != season:
			return -1
		rank += RANK_SEASON
	if int(row["night"]) >= 0:
		if int(row["night"]) != int(night):
			return -1
		rank += RANK_TIME
	return rank


#Highest region rank any row gives the place (RANK_KEY, RANK_CATEGORY or 0).
func region_rank(key: String, category: String) -> int:
	var best: int = 0
	for row: Dictionary in rows:
		var regions: PackedStringArray = row["regions"]
		if not key.is_empty() and regions.has(key):
			return RANK_KEY
		if not category.is_empty() and regions.has(category):
			best = RANK_CATEGORY
	return best


#Merged row for a place: {weights, precip_share, ambient_chance, storm_rate, storm_kinds, temp, moisture, wind and the
#STORM_RESPONSE multipliers}; cached.
func row_for(key: String, category: String, nation: int, season: String, night: bool) -> Dictionary:
	var cache_key: String = "%s|%s|%d|%s|%d" % [key, category, nation, season, int(night)]
	if _merged.has(cache_key):
		return _merged[cache_key]
	var hits: Array = []
	for row: Dictionary in rows:
		var r: int = rank_of(row, key, category, nation, season, night)
		if r >= 0:
			hits.append([r, int(row["line"]), row])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Dictionary = DEFAULTS.duplicate()
	var weights: PackedFloat32Array = PackedFloat32Array()
	weights.resize(kind_ids.size())
	weights[0] = 1.0
	var storm: Array[StringName] = []
	for hit: Array in hits:
		var row: Dictionary = hit[2]
		if not (row["weights"] as PackedFloat32Array).is_empty():
			weights = row["weights"]
		for f: String in row["scalars"]:
			out[f] = row["scalars"][f]
		if row["storm_kinds"] != null:
			storm = row["storm_kinds"]
	out["weights"] = weights
	out["precip_share"] = precip_share(weights)
	out["storm_kinds"] = storm
	out["ambient_chance"] = clampf(out["ambient_chance"], 0.0, 1.0)
	out["moisture"] = clampf(out["moisture"], 0.0, 1.0)
	out["wind"] = maxf(0.0, out["wind"])
	for f: String in STORM_RESPONSE:
		out[f] = maxf(0.0, out[f])
	_merged[cache_key] = out
	return out


#0..1 share of weights on kinds with rain or snow.
func precip_share(weights: PackedFloat32Array) -> float:
	var total: float = 0.0
	var wet: float = 0.0
	for k: int in weights.size():
		total += weights[k]
		if k < precip.size() and precip[k] == 1:
			wet += weights[k]
	return wet / total if total > 0.0 else 0.0
