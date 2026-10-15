@tool
class_name MapRegion extends RefCounted

#Region lookup from baked data only: region_id.res (R8, 0 none, else index + 1) and regions.json.
#Ids are 0-based indices into regions.json; -1 means no region.

var _ids: PackedByteArray = PackedByteArray()
var _w: int = 0
var _h: int = 0
var _rows: Array = []
var _water: Array = []


static func load_default() -> MapRegion:
	var path: String = MapData.BAKED_DIR + "region_id.res"
	var json_path: String = MapData.BAKED_DIR + "regions.json"
	if not ResourceLoader.exists(path) or not FileAccess.file_exists(json_path):
		return null
	var img: Image = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Image
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if img == null or not (parsed is Dictionary):
		return null
	var out: MapRegion = MapRegion.new()
	out._ids = img.get_data()
	out._w = img.get_width()
	out._h = img.get_height()
	out._rows = (parsed as Dictionary).get("regions", [])
	out._water = (parsed as Dictionary).get("water", [])
	return out


func count() -> int:
	return _rows.size()


func id_at(img: Vector2) -> int:
	var b: Vector2i = MapSpace.img_to_block(img)
	if b.x < 0 or b.y < 0 or b.x >= _w or b.y >= _h:
		return -1
	return int(_ids[b.y * _w + b.x]) - 1


func name_of(id: int) -> String:
	return String(record(id).get("name", ""))


func category_of(id: int) -> String:
	return String(record(id).get("category", ""))


func record(id: int) -> Dictionary:
	if id < 0 or id >= _rows.size():
		return {}
	return _rows[id] as Dictionary


#Nearest of the baked open water seeds; empty when none are baked.
func water_name(img: Vector2) -> String:
	var best: String = ""
	var best_d: float = INF
	for row: Variant in _water:
		var d: Dictionary = row
		var dist: float = img.distance_squared_to(Vector2(float(d.get("x", 0)), float(d.get("z", 0))))
		if dist < best_d:
			best_d = dist
			best = String(d.get("name", ""))
	return best
