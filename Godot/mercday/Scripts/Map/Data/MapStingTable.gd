class_name MapStingTable extends RefCounted
#Music sting collections by nation short name from TSVs/MapStings.tsv (Nation, File, Weight, Volume dB).
#File is relative to MUSIC_DIR; a blank or non-positive Weight reads as 1, a blank Volume dB as 0.

const PATH: String = "res://TSVs/MapStings.tsv"
const MUSIC_DIR: String = "res://Sound/SFX/Map/Music/"

#short name -> Array of {"file": res path, "weight": float, "db": float}, in sheet order.
var _by_nation: Dictionary = {}


static func load_default() -> MapStingTable:
	return from_rows(TsvReader.load_header_rows(PATH))


static func from_rows(rows: Array[Dictionary]) -> MapStingTable:
	var t: MapStingTable = MapStingTable.new()
	for d: Dictionary in rows:
		var nation: String = str(d.get("Nation", "")).strip_edges()
		var file: String = str(d.get("File", "")).strip_edges()
		if nation.is_empty() or file.is_empty():
			continue
		var w_raw: String = str(d.get("Weight", ""))
		var w: float = float(w_raw) if w_raw.is_valid_float() and float(w_raw) > 0.0 else 1.0
		var db_raw: String = str(d.get("Volume dB", ""))
		var db: float = float(db_raw) if db_raw.is_valid_float() else 0.0
		if not t._by_nation.has(nation):
			t._by_nation[nation] = []
		(t._by_nation[nation] as Array).append({"file": MUSIC_DIR + file, "weight": w, "db": db})
	return t


func nations() -> PackedStringArray:
	return PackedStringArray(_by_nation.keys())


#Empty for a nation without stings.
func collection(nation: String) -> Array:
	return _by_nation.get(nation, [])
