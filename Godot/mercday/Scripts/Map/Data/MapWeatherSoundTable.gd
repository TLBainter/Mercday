class_name MapWeatherSoundTable extends RefCounted
#Weather sound layers from TSVs/MapWeatherSounds.tsv: Layer, Source (a look key, or far_flash for storms heard from
#outside their footprint), From (the source value at which the row takes over its layer, blank 0), Full At (the source
#value that plays the row at full volume), Over (Any, Water or Land under the camera), Class (the ambience class under
#the camera, blank for any), Nation (the nation under the camera, blank for any), File (under MapAmbienceTable.SOUND_DIR, blank when the sound is still missing), Volume dB.
#Rows sharing a Layer are one layer. Among the rows whose source is above 0 and at or over From, the highest From wins,
#then a Class row over a blank one, then the earlier row; a Nation row that applies beats every row with no Nation. Rows equal
#in Layer, Source, From, Over, Class and Nation are alternates.

const PATH: String = "res://TSVs/MapWeatherSounds.tsv"
const SOURCES: PackedStringArray = ["rain", "snow", "dust", "sea", "wind_push", "flash_rate", "cloud", "far_flash"]
const OVER_ANY: int = 0
const OVER_WATER: int = 1
const OVER_LAND: int = 2
#Share of Full At under From that the playing group keeps before a lower band takes over.
const HOLD: float = 0.1

#Each row: {layer, source, from, full, over, class, nation, path ("" when missing), volume_db, line, group}; group is the index
#of the first row of its alternates.
var rows: Array[Dictionary] = []
var errors: PackedStringArray = PackedStringArray()


static func load_default() -> MapWeatherSoundTable:
	return from_rows(TsvReader.load_header_rows(PATH))


static func from_rows(raw: Array[Dictionary]) -> MapWeatherSoundTable:
	var out: MapWeatherSoundTable = MapWeatherSoundTable.new()
	for d: Dictionary in raw:
		var line: int = int(d.get("_row", 0))
		var source: String = String(d.get("Source", "")).strip_edges().to_lower()
		var full: String = String(d.get("Full At", "")).strip_edges()
		var from: String = String(d.get("From", "")).strip_edges()
		var over: int = ["any", "water", "land"].find(String(d.get("Over", "")).strip_edges().to_lower())
		if not SOURCES.has(source):
			out.errors.append("line %d: Source must be one of %s" % [line, ", ".join(SOURCES)])
			continue
		if not full.is_valid_float() or float(full) <= 0.0:
			out.errors.append("line %d: Full At must be a number above 0" % line)
			continue
		if not from.is_empty() and (not from.is_valid_float() or float(from) < 0.0):
			out.errors.append("line %d: From must be blank or a number of 0 or more" % line)
			continue
		if over < 0:
			out.errors.append("line %d: Over must be Any, Water or Land" % line)
			continue
		var nation: int = MapAmbienceTable.nation_id(String(d.get("Nation", "")))
		if nation < 0:
			out.errors.append("line %d: unknown nation %s" % [line, String(d.get("Nation", ""))])
			continue
		var file: String = String(d.get("File", "")).strip_edges()
		var vol: String = String(d.get("Volume dB", "")).strip_edges()
		var row: Dictionary = {"layer": String(d.get("Layer", "")).strip_edges(), "source": source,
			"from": float(from) if not from.is_empty() else 0.0, "full": float(full), "over": over,
			"class": String(d.get("Class", "")).strip_edges().to_lower(), "nation": nation,
			"path": MapAmbienceTable.SOUND_DIR + file if not file.is_empty() else "",
			"volume_db": float(vol) if vol.is_valid_float() else 0.0, "line": line}
		row["group"] = out.rows.size()
		for other: Dictionary in out.rows:
			if _same_group(other, row):
				row["group"] = other["group"]
				break
		out.rows.append(row)
	return out


static func _same_group(a: Dictionary, b: Dictionary) -> bool:
	return a["layer"] == b["layer"] and a["source"] == b["source"] and is_equal_approx(float(a["from"]), float(b["from"])) \
		and a["over"] == b["over"] and a["class"] == b["class"] and a["nation"] == b["nation"]


#Distinct layer names in row order.
func layers() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		if not out.has(String(row["layer"])):
			out.append(row["layer"])
	return out


#Layers whose rows name no file.
func missing() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for layer: String in layers():
		if rows.all(func(r: Dictionary) -> bool: return r["layer"] != layer or String(r["path"]).is_empty()):
			out.append(layer)
	return out


#Every distinct file path, in row order.
func paths() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		if not String(row["path"]).is_empty() and not out.has(String(row["path"])):
			out.append(row["path"])
	return out


#Alternate rows the layer plays for look with cls and nation under the camera; empty when no row applies. keep is the
#group now playing, which holds until its source falls HOLD of Full At under its From.
func pick(layer: String, look: Dictionary, cls: String, keep: int = -1, nation: int = 0) -> Array[Dictionary]:
	var best: Dictionary = {}
	for row: Dictionary in rows:
		if row["layer"] != layer or not (String(row["class"]).is_empty() or row["class"] == cls):
			continue
		if int(row["nation"]) != 0 and int(row["nation"]) != nation:
			continue
		var v: float = float(look.get(row["source"], 0.0))
		var floor_at: float = float(row["from"]) - (HOLD * float(row["full"]) if int(row["group"]) == keep else 0.0)
		if v <= 0.0 or v < floor_at:
			continue
		var from: float = float(row["from"])
		if best.is_empty() or _beats(row, best):
			best = row
	var out: Array[Dictionary] = []
	if not best.is_empty():
		for row: Dictionary in rows:
			if row["group"] == best["group"]:
				out.append(row)
	return out


static func _beats(row: Dictionary, best: Dictionary) -> bool:
	if (int(row["nation"]) != 0) != (int(best["nation"]) != 0):
		return int(row["nation"]) != 0
	var from: float = float(row["from"])
	return from > float(best["from"]) or (is_equal_approx(from, float(best["from"]))
		and String(best["class"]).is_empty() and not String(row["class"]).is_empty())


#0..1 share of full volume for row under look, with water the 0..1 water share under the camera.
static func weight(row: Dictionary, look: Dictionary, water: float) -> float:
	var w: float = clampf(float(look.get(row["source"], 0.0)) / float(row["full"]), 0.0, 1.0)
	match int(row["over"]):
		OVER_WATER:
			w *= clampf(water, 0.0, 1.0)
		OVER_LAND:
			w *= 1.0 - clampf(water, 0.0, 1.0)
	return w
