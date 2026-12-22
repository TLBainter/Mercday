class_name MapAmbienceTable extends RefCounted
#Ambience loop rows from MapAmbience.tsv: Class, Nation (short name, blank = all), Place (region key or settlement id),
#Night (Yes, No, Any), Climate (Any, Cold, Warm; blank is Any), File, Volume dB, Category (a MapAudioBuses ambience
#bus; blank takes the class category) and
#Priority (1 to PRIORITY_MAX, higher first; blank is DEFAULT_PRIORITY) and Creature (1 for a creature loop, which a
#paused clock quiets further; 0 or blank for none) and Stack (1 for an overlay, 0 or blank for a normal row). An overlay
#never competes with normal rows: pick_stack chooses it on its own and it plays on top of the normal row of the same
#class where that row plays. A row with a Place and no Class covers every
#class at that place and names its Category; a settlement sample carries only its settlement id, so a region Place row
#never covers it.

const TSV_PATH: String = "res://TSVs/MapAmbience.tsv"
const SOUND_DIR: String = "res://Sound/SFX/Map/Ambience/"
const DEFAULT_CLASS: String = "default"
const SNOW_CLASS: String = "snow"
const MOUNTAIN_CLASS: String = "mountain"
const NIGHT_ANY: int = -1
const SCORE_PLACE: int = 8
const SCORE_NATION: int = 4
const SCORE_NIGHT: int = 1
const SCORE_CLIMATE: int = 2
const CLIMATE_ANY: int = -1
const DEFAULT_PRIORITY: int = 5
const PRIORITY_MAX: int = 10
const PICK_MEMO_MAX: int = 4096
#Class a missing class falls back to before DEFAULT_CLASS.
const PARENT: Dictionary = {
	"river_forest": "river", "river_mountain": "river", "river_mouth": "river", "lakeside": "lake",
	"temple": "city", "station": "city",
}

#Each row: {class, nation, place, night (-1 any, 0 day, 1 night), climate (-1 any, 0 warm, 1 cold), creature, stack,
#path, volume_db, category, priority, line}.
var rows: Array[Dictionary] = []
var errors: PackedStringArray = PackedStringArray()
#pick results by argument set.
var _memo: Dictionary = {}


static func load_default() -> MapAmbienceTable:
	return from_rows(TsvReader.header_rows(TsvReader.load_tsv(TSV_PATH), TSV_PATH.get_file(), _has_file))


static func _has_file(d: Dictionary) -> bool:
	return String(d.get("File", "")) != ""


static func from_rows(raw: Array[Dictionary]) -> MapAmbienceTable:
	var out: MapAmbienceTable = MapAmbienceTable.new()
	for d: Dictionary in raw:
		var line: int = int(d.get("_row", 0))
		var cls: String = String(d.get("Class", "")).to_lower()
		var place: String = String(d.get("Place", "")).to_lower()
		var nation_name: String = String(d.get("Nation", ""))
		var nation: int = nation_id(nation_name)
		var night: int = night_of(String(d.get("Night", "")))
		var climate: int = climate_of(String(d.get("Climate", "")))
		if cls.is_empty() and place.is_empty():
			out.errors.append("line %d: a row needs a Class or a Place" % line)
			continue
		if nation < 0:
			out.errors.append("line %d: unknown nation %s" % [line, nation_name])
			continue
		if night == -2:
			out.errors.append("line %d: Night must be Yes, No or Any" % line)
			continue
		if climate == -2:
			out.errors.append("line %d: Climate must be Cold, Warm or Any" % line)
			continue
		var category: StringName = MapAudioBuses.category_named(String(d.get("Category", "")))
		if category == &"?":
			out.errors.append("line %d: unknown category %s" % [line, String(d.get("Category", ""))])
			continue
		if category.is_empty():
			if cls.is_empty():
				out.errors.append("line %d: a Place row needs a Category" % line)
				continue
			category = MapAudioBuses.category_of(cls)
		var prio_text: String = String(d.get("Priority", "")).strip_edges()
		var priority: int = int(prio_text) if prio_text.is_valid_int() else DEFAULT_PRIORITY
		if not prio_text.is_empty() and (not prio_text.is_valid_int() or priority < 1 or priority > PRIORITY_MAX):
			out.errors.append("line %d: Priority must be a whole number from 1 to %d" % [line, PRIORITY_MAX])
			continue
		var creature: int = creature_of(String(d.get("Creature", "")))
		if creature < 0:
			out.errors.append("line %d: Creature must be 0 or 1" % line)
			continue
		var stack: int = creature_of(String(d.get("Stack", "")))
		if stack < 0:
			out.errors.append("line %d: Stack must be blank, 0 or 1" % line)
			continue
		var vol: String = String(d.get("Volume dB", ""))
		out.rows.append({"class": cls, "nation": nation, "place": place, "night": night,
			"climate": climate, "creature": creature == 1, "stack": stack == 1,
			"path": SOUND_DIR + String(d.get("File", "")), "volume_db": float(vol) if vol.is_valid_float() else 0.0,
			"category": category, "priority": priority, "line": line})
	return out


#Nation id of a short or full nation name; 0 for blank and -1 for an unknown name.
static func nation_id(name: String) -> int:
	if name.strip_edges().is_empty():
		return 0
	var key: String = name.strip_edges().to_lower()
	for id: int in range(1, MapNations.COUNT + 1):
		if MapNations.short_name_of(id).to_lower() == key or MapNations.name_of(id).to_lower() == key:
			return id
	return -1


static func night_of(s: String) -> int:
	match s.strip_edges().to_lower():
		"", "any":
			return NIGHT_ANY
		"yes":
			return 1
		"no":
			return 0
	return -2


#Climate of a Climate cell: -1 for blank and Any, 0 Warm, 1 Cold; -2 for anything else.
static func climate_of(s: String) -> int:
	match s.strip_edges().to_lower():
		"", "any":
			return CLIMATE_ANY
		"warm":
			return 0
		"cold":
			return 1
	return -2


#Creature or Stack cell: 1 for set, 0 or blank for unset; -1 for anything else.
static func creature_of(s: String) -> int:
	match s.strip_edges():
		"", "0":
			return 0
		"1":
			return 1
	return -1


#True when a row with Night night_row and Climate climate_row (as stored) plays at night or by day on a cold or warm cell.
static func row_suits(night_row: int, climate_row: int, night: bool, cold: bool) -> bool:
	return (night_row == NIGHT_ANY or night_row == int(night)) and (climate_row == CLIMATE_ANY or climate_row == int(cold))


#True when a row of rows suits night and cold; false for none.
static func rows_suit(rows: Array[Dictionary], night: bool, cold: bool) -> bool:
	for row: Dictionary in rows:
		if row_suits(int(row["night"]), int(row.get("climate", CLIMATE_ANY)), night, cold):
			return true
	return false


#Class chain tried in order: the class, its parent, the snow class on a cold cell, then DEFAULT_CLASS.
static func chain(cls: String, cold: bool = false) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray([cls])
	if PARENT.has(cls):
		out.append(String(PARENT[cls]))
	if cold and cls != SNOW_CLASS:
		out.append(SNOW_CLASS)
	if cls != DEFAULT_CLASS:
		out.append(DEFAULT_CLASS)
	return out


#Rows for a sample; the first class in the chain with any match wins, then the highest score: a place match beats a
#nation match, which beats a generic row, and an exact Night or Climate beats Any. A row whose Night or Climate does not
#suit the sample never matches; on a cold sample the class chain ends in the snow class before DEFAULT_CLASS. Several rows
#on the top score are alternates. Stack rows never match.
#A category other than &"" keeps only the rows of that category. Results are kept per argument set (PICK_MEMO_MAX), so
#callers must not change the returned array.
func pick(cls: String, nation: int, places: PackedStringArray, night: bool, category: StringName = &"",
		cold: bool = false) -> Array[Dictionary]:
	var memo_key: String = "%s/%d/%s/%d/%s/%d" % [cls, nation, "|".join(places), int(night), category, int(cold)]
	var kept: Variant = _memo.get(memo_key)
	if kept != null:
		return kept
	if _memo.size() >= PICK_MEMO_MAX:
		_memo.clear()
	var got: Array[Dictionary] = _pick(chain(cls, cold), nation, places, night, category, cold, false)
	_memo[memo_key] = got
	return got


#Stack rows over a normal row of class cls (blank for a Place row) scored like pick() with no class chain: the top score
#are alternates. Kept per argument set like pick().
func pick_stack(cls: String, nation: int, places: PackedStringArray, night: bool, category: StringName = &"",
		cold: bool = false) -> Array[Dictionary]:
	var memo_key: String = "+%s/%d/%s/%d/%s/%d" % [cls, nation, "|".join(places), int(night), category, int(cold)]
	var kept: Variant = _memo.get(memo_key)
	if kept != null:
		return kept
	if _memo.size() >= PICK_MEMO_MAX:
		_memo.clear()
	var got: Array[Dictionary] = _pick(PackedStringArray([cls]), nation, places, night, category, cold, true)
	_memo[memo_key] = got
	return got


func _pick(classes: PackedStringArray, nation: int, places: PackedStringArray, night: bool, category: StringName,
		cold: bool, stack: bool) -> Array[Dictionary]:
	var first: bool = true
	for c: String in classes:
		var best: Array[Dictionary] = []
		var best_score: int = -1
		for row: Dictionary in rows:
			if bool(row["stack"]) != stack or (not category.is_empty() and row["category"] != category):
				continue
			var score: int = _score(row, c, first, nation, places, night, cold)
			if score < 0 or score < best_score:
				continue
			if score > best_score:
				best.clear()
				best_score = score
			best.append(row)
		if not best.is_empty():
			return best
		first = false
	return []


static func _score(row: Dictionary, cls: String, first: bool, nation: int, places: PackedStringArray, night: bool,
		cold: bool) -> int:
	var rc: String = row["class"]
	var place: String = row["place"]
	if rc.is_empty():
		if not first:
			return -1
	elif rc != cls:
		return -1
	var score: int = 0
	if not place.is_empty():
		if not places.has(place):
			return -1
		score += SCORE_PLACE
	var rn: int = row["nation"]
	if rn != 0:
		if rn != nation:
			return -1
		score += SCORE_NATION
	if not row_suits(int(row["night"]), int(row["climate"]), night, cold):
		return -1
	if int(row["night"]) != NIGHT_ANY:
		score += SCORE_NIGHT
	if int(row["climate"]) != CLIMATE_ANY:
		score += SCORE_CLIMATE
	return score


#True when class cls has a generic row (no Nation, no Place) that plays on a cold or warm cell by day or at night.
func class_suits(cls: String, cold: bool) -> bool:
	for row: Dictionary in rows:
		var generic: bool = row["class"] == cls and int(row["nation"]) == 0 and String(row["place"]).is_empty() \
			and not bool(row["stack"])
		if generic and (int(row["climate"]) == CLIMATE_ANY or int(row["climate"]) == int(cold)):
			return true
	return false


#Places named by a normal Place row of category, no Class.
func place_keys(category: StringName) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		var place: String = row["place"]
		if String(row["class"]).is_empty() and row["category"] == category and not bool(row["stack"]) \
				and not out.has(place):
			out.append(place)
	return out


#Every distinct class named by a row.
func classes() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		var c: String = row["class"]
		if not c.is_empty() and not out.has(c):
			out.append(c)
	return out


#Every distinct file path, in row order.
func paths() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		if not out.has(String(row["path"])):
			out.append(String(row["path"]))
	return out
