@tool
class_name MapLightsTable extends RefCounted
#Night light rows from TSVs/MapLights.tsv, one per placed building type. Type is a kit base id, or a prefix ending in
#* (the longest match wins). Source sets the emitter shape: hearth and forge glow from the front door, lamp from the
#model origin, none is dark, every other source lights from the whole footprint. Strength 0..1, Radius in
#image px, Tone 0 fire orange to 1 pale white, Late the share of the light that goes out late at night.

const PATH: String = "res://TSVs/MapLights.tsv"
const COLUMNS: PackedStringArray = ["Type", "Source", "Strength", "Radius", "Tone", "Late"]
const SHAPE_RECT: int = 0
const SHAPE_DOOR: int = 1
const SHAPE_POINT: int = 2
const DOOR_SOURCES: PackedStringArray = ["hearth", "forge"]
const POINT_SOURCES: PackedStringArray = ["lamp"]
const DARK_SOURCE: String = "none"

#type or prefix -> {"source", "shape", "strength", "radius", "tone", "late"}.
var _exact: Dictionary = {}
var _prefix: Dictionary = {}
var errors: PackedStringArray = PackedStringArray()


static func from_file() -> MapLightsTable:
	return from_rows(TsvReader.load_header_rows(PATH))


static func from_rows(rows: Array[Dictionary]) -> MapLightsTable:
	var t: MapLightsTable = MapLightsTable.new()
	for d: Dictionary in rows:
		var type: String = str(d.get("Type", "")).strip_edges()
		if type.is_empty():
			continue
		var source: String = str(d.get("Source", "")).strip_edges().to_lower()
		var row: Dictionary = {
			"source": source,
			"shape": SHAPE_DOOR if DOOR_SOURCES.has(source) else (SHAPE_POINT if POINT_SOURCES.has(source) else SHAPE_RECT),
			"strength": _num(t, d, "Strength", 0.0, 2.0),
			"radius": _num(t, d, "Radius", 0.0, 64.0),
			"tone": _num(t, d, "Tone", 0.0, 1.0),
			"late": _num(t, d, "Late", 0.0, 1.0),
		}
		if source == DARK_SOURCE:
			row["strength"] = 0.0
		var into: Dictionary = t._prefix if type.ends_with("*") else t._exact
		var key: String = type.trim_suffix("*")
		if into.has(key):
			t.errors.append("MapLights: repeated type " + type)
		into[key] = row
	return t


static func _num(t: MapLightsTable, d: Dictionary, col: String, lo: float, hi: float) -> float:
	var s: String = str(d.get(col, "")).strip_edges()
	if not s.is_valid_float():
		t.errors.append("MapLights row %s: %s '%s' is not a number" % [d.get("_row", "?"), col, s])
		return 0.0
	return clampf(s.to_float(), lo, hi)


#Row for a placed model id (variant, nation and pose suffixes are ignored); empty when no row covers it.
func row_for(model: String) -> Dictionary:
	var base: String = PixelLitSwap.base_id(model)
	if _exact.has(base):
		return _exact[base]
	var best: String = ""
	for p: String in _prefix:
		if base.begins_with(p) and p.length() > best.length():
			best = p
	return _prefix.get(best, {}) if best != "" else {}


func emits(model: String) -> bool:
	var row: Dictionary = row_for(model)
	return not row.is_empty() and float(row["strength"]) > 0.0 and float(row["radius"]) > 0.0
