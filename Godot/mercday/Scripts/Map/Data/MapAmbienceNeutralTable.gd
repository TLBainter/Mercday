class_name MapAmbienceNeutralTable extends RefCounted
#Neutral loops a bus plays as an underlay, from TSVs/MapAmbienceNeutral.tsv: Category (an ambience bus), Night (Yes, No,
#Any), Climate (Any, Cold, Warm), Nation (short name, blank = all), File, Volume dB and Creature (1 for a creature loop,
#0 or blank for none). A row with a Night or Climate
#other than Any covers only that time or cold or warm cell, and a row with a Nation only that nation. A nation match
#ranks first, then an exact Climate, then an exact Night. Each row reads as a MapAmbienceTable row of priority 1.

const TSV_PATH: String = "res://TSVs/MapAmbienceNeutral.tsv"
const SCORE_NATION: int = 32
const SCORE_NIGHT: int = 1
const SCORE_CLIMATE: int = 2

static var _shared: MapAmbienceNeutralTable = null

#Each row: {category, night (-1 any, 0 day, 1 night), climate (-1 any, 0 warm, 1 cold), nation, creature, path,
#volume_db, priority, line}.
var rows: Array[Dictionary] = []
var errors: PackedStringArray = PackedStringArray()


static func shared() -> MapAmbienceNeutralTable:
	if _shared == null:
		_shared = from_rows(TsvReader.load_header_rows(TSV_PATH))
	return _shared


static func from_rows(raw: Array[Dictionary]) -> MapAmbienceNeutralTable:
	var out: MapAmbienceNeutralTable = MapAmbienceNeutralTable.new()
	for d: Dictionary in raw:
		var line: int = int(d.get("_row", 0))
		var cat_text: String = String(d.get("Category", ""))
		var category: StringName = MapAudioBuses.category_named(cat_text)
		if category.is_empty() or category == &"?":
			out.errors.append("MapAmbienceNeutral line %d: unknown category %s" % [line, cat_text])
			continue
		var file: String = String(d.get("File", "")).strip_edges()
		if file.is_empty():
			out.errors.append("MapAmbienceNeutral line %d: a row needs a File" % line)
			continue
		var night: int = MapAmbienceTable.night_of(String(d.get("Night", "")))
		if night == -2:
			out.errors.append("MapAmbienceNeutral line %d: Night must be Yes, No or Any" % line)
			continue
		var climate: int = MapAmbienceTable.climate_of(String(d.get("Climate", "")))
		if climate == -2:
			out.errors.append("MapAmbienceNeutral line %d: Climate must be Cold, Warm or Any" % line)
			continue
		var nation_name: String = String(d.get("Nation", ""))
		var nation: int = MapAmbienceTable.nation_id(nation_name)
		if nation < 0:
			out.errors.append("MapAmbienceNeutral line %d: unknown nation %s" % [line, nation_name])
			continue
		var creature: int = MapAmbienceTable.creature_of(String(d.get("Creature", "")))
		if creature < 0:
			out.errors.append("MapAmbienceNeutral line %d: Creature must be 0 or 1" % line)
			continue
		var vol: String = String(d.get("Volume dB", "")).strip_edges()
		out.rows.append({"category": category, "night": night, "climate": climate, "nation": nation,
			"creature": creature == 1,
			"path": MapAmbienceTable.SOUND_DIR + file, "volume_db": float(vol) if vol.is_valid_float() else 0.0,
			"priority": 1, "line": line})
	return out


#Rows of the neutral loop on bus inside nation (0 for none) at night or by day on a cold or warm cell: a nation row
#first, then an exact Climate, then an exact Night; empty when none.
func pick(bus: StringName, nation: int = 0, night: bool = false, cold: bool = false) -> Array[Dictionary]:
	var best: Array[Dictionary] = []
	var best_score: int = 0
	for row: Dictionary in rows:
		if row["category"] != bus:
			continue
		var score: int = _score(row, nation, night, cold)
		if score <= 0 or score < best_score:
			continue
		if score > best_score:
			best.clear()
			best_score = score
		best.append(row)
	return best


static func _score(row: Dictionary, nation: int, night: bool, cold: bool) -> int:
	var rn: int = row["nation"]
	if rn != 0 and rn != nation:
		return 0
	var rnight: int = row["night"]
	var rclimate: int = row["climate"]
	if not MapAmbienceTable.row_suits(rnight, rclimate, night, cold):
		return 0
	var night_score: int = SCORE_NIGHT if rnight != MapAmbienceTable.NIGHT_ANY else 0
	var climate_score: int = SCORE_CLIMATE if rclimate != MapAmbienceTable.CLIMATE_ANY else 0
	return 1 + (SCORE_NATION if rn != 0 else 0) + night_score + climate_score


#Every distinct file path, in row order.
func paths() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		if not out.has(String(row["path"])):
			out.append(String(row["path"]))
	return out
