@tool
class_name MapSettlements extends RefCounted

#Settlement lookup from baked data only: settle_hit.res (R8, 0 none, else owner id) and settlements.json.
#Indices are 0-based positions in settlements.json; the owner id every runtime byte carries is index + 1.

const HIT_FILE: String = "settle_hit.res"
const JSON_FILE: String = "settlements.json"
const ID_PREFIX: String = "set_"

static var _cached: MapSettlements = null

var _rows: Array = []


static func load_default() -> MapSettlements:
	if _cached == null:
		_cached = _read()
	return _cached


#Drops the cached lookup so the next call reads the files again (after a bake).
static func reset() -> void:
	_cached = null


static func register(picker: MapPicker) -> bool:
	var path: String = MapData.BAKED_DIR + HIT_FILE
	if picker == null or not ResourceLoader.exists(path):
		return false
	var hit: Image = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Image
	if hit == null:
		return false
	picker.register_mask(MapGroupState.Kind.SETTLEMENT, hit, MapConst.SETTLE_HIT_PRIORITY)
	return true


#Owner id to index: byte_id - 1, and -1 for byte 0.
static func index_from_pick(byte_id: int) -> int:
	return byte_id - 1 if byte_id > 0 else -1


func count() -> int:
	return _rows.size()


func record(i: int) -> Dictionary:
	if i < 0 or i >= _rows.size():
		return {}
	return _rows[i] as Dictionary


#Nation id of a settlement; 0 for an unknown index.
func nation_of(i: int) -> int:
	return int(record(i).get("nation", 0))


func name_of(i: int) -> String:
	return String(record(i).get("name", ""))


func index_of_id(id: String) -> int:
	for i: int in _rows.size():
		if String((_rows[i] as Dictionary).get("id", "")) == id:
			return i
	return -1


#Matches the lower case id with its set_ prefix removed, else the lower case name; first row in file order wins.
func index_of_key(key: StringName) -> int:
	var k: String = String(key).to_lower()
	if k.is_empty():
		return -1
	for i: int in _rows.size():
		var row: Dictionary = _rows[i] as Dictionary
		if String(row.get("id", "")).to_lower().trim_prefix(ID_PREFIX) == k or String(row.get("name", "")).to_lower() == k:
			return i
	return -1


static func _read() -> MapSettlements:
	var out: MapSettlements = MapSettlements.new()
	var path: String = MapData.BAKED_DIR + JSON_FILE
	if not FileAccess.file_exists(path):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		out._rows = (parsed as Dictionary).get("settlements", [])
	return out
