@tool
class_name MapSettlements extends RefCounted

#Settlement lookup from baked data only: settle_hit.res (R8, 0 none, else owner id) and settlements.json.
#Indices are 0-based positions in settlements.json; the owner id every runtime byte carries is index + 1.

const HIT_FILE: String = "settle_hit.res"
const JSON_FILE: String = "settlements.json"
const ID_PREFIX: String = "set_"

static var _cached: MapSettlements = null

var _rows: Array = []
#StringName key -> row index or -1
var _by_key: Dictionary = {}
var _hit: Image = null
var _hit_read: bool = false
#Mask bytes and owner byte -> 1 for a city or capital.
var _hit_bytes: PackedByteArray = PackedByteArray()
var _town_byte: PackedByteArray = PackedByteArray()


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


#Index of the city or capital whose settle_hit owner texel lies under image px p, else -1; the mask loads once.
func town_at(p: Vector2) -> int:
	if _mask() == null:
		return -1
	var w: int = _hit.get_width()
	var x: int = floori(p.x * float(w) / float(MapConst.IMG_W))
	var y: int = floori(p.y * float(_hit.get_height()) / float(MapConst.IMG_H))
	if x < 0 or y < 0 or x >= w or y >= _hit.get_height():
		return -1
	var b: int = _hit_bytes[y * w + x]
	return index_from_pick(b) if _town_byte[b] != 0 else -1


#The settle_hit mask, read once with its byte copy and owner byte table; null when it is not baked.
func _mask() -> Image:
	if _hit_read:
		return _hit
	_hit_read = true
	var path: String = MapData.BAKED_DIR + HIT_FILE
	if ResourceLoader.exists(path):
		_hit = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Image
	if _hit == null:
		return null
	var r8: Image = _hit
	if r8.get_format() != Image.FORMAT_R8:
		r8 = _hit.duplicate() as Image
		r8.convert(Image.FORMAT_R8)
	_hit_bytes = r8.get_data()
	_town_byte.resize(256)
	for b: int in range(1, 256):
		var kind: String = String(record(index_from_pick(b)).get("kind", ""))
		_town_byte[b] = 1 if MapClimate.CITY_KINDS.has(kind) else 0
	return _hit


#Record id of row i, empty for an unknown index.
func id_of(i: int) -> String:
	return String(record(i).get("id", ""))


func index_of_id(id: String) -> int:
	for i: int in _rows.size():
		if String((_rows[i] as Dictionary).get("id", "")) == id:
			return i
	return -1


#Matches the lower case id with its set_ prefix removed, else the lower case name; first row in file order wins.
#Answers are memoised per key for the life of this lookup.
func index_of_key(key: StringName) -> int:
	if not _by_key.has(key):
		_by_key[key] = _scan_key(String(key).to_lower())
	return int(_by_key[key])


func _scan_key(k: String) -> int:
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
	var parsed: Variant = MapData.read_json(path)
	if parsed is Dictionary:
		out._rows = (parsed as Dictionary).get("settlements", [])
	return out
