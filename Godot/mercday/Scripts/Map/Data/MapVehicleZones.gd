@tool
class_name MapVehicleZones extends Resource

#Wait zones baked by BakeVehicleZones, STRIDE floats each: x, z, radius (map px), min Kind + kind mask / 8.

enum Kind {JUNCTION, BRIDGE, CROSSING}

const BAKED_PATH: String = "res://Resources/Map/Baked/vehicle_zones.res"
const STRIDE: int = 4
const CELL: float = 32.0

@export var data: PackedFloat32Array = PackedFloat32Array()

var _grid: Dictionary = {}
var _grid_size: int = -1


static func load_default() -> MapVehicleZones:
	if not ResourceLoader.exists(BAKED_PATH):
		return null
	return ResourceLoader.load(BAKED_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as MapVehicleZones


func count() -> int:
	return floori(data.size() / float(STRIDE))


func add(c: Vector2, radius: float, kind: int) -> void:
	data.append_array(PackedFloat32Array([c.x, c.y, radius, float(kind)]))
	_grid_size = -1


func center(i: int) -> Vector2:
	return Vector2(data[i * STRIDE], data[i * STRIDE + 1])


func radius_of(i: int) -> float:
	return data[i * STRIDE + 2]


func kind_of(i: int) -> int:
	return int(data[i * STRIDE + 3])


#Kind bits of zone i: JUNCTION 1, BRIDGE 2, CROSSING 4; a zone without a mask holds 1 << kind_of(i).
func mask_of(i: int) -> int:
	var m: int = roundi(fposmod(data[i * STRIDE + 3], 1.0) * 8.0)
	return m if m != 0 else 1 << kind_of(i)


func has_kind(i: int, kind: int) -> bool:
	return (mask_of(i) & (1 << kind)) != 0


#Index of the first zone whose disc holds p (map px), or -1.
func zone_at(p: Vector2) -> int:
	if _grid_size != data.size():
		_build_grid()
	var key: Vector2i = Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var best: int = -1
	for i: int in _grid.get(key, PackedInt32Array()):
		var r: float = radius_of(i)
		if p.distance_squared_to(center(i)) <= r * r and (best < 0 or i < best):
			best = i
	return best


func count_kind(kind: int) -> int:
	var n: int = 0
	for i: int in count():
		n += 1 if kind_of(i) == kind else 0
	return n


func _build_grid() -> void:
	_grid.clear()
	for i: int in count():
		var c: Vector2 = center(i)
		var r: float = radius_of(i)
		for gx: int in range(floori((c.x - r) / CELL), floori((c.x + r) / CELL) + 1):
			for gz: int in range(floori((c.y - r) / CELL), floori((c.y + r) / CELL) + 1):
				var cell: PackedInt32Array = _grid.get(Vector2i(gx, gz), PackedInt32Array())
				cell.append(i)
				_grid[Vector2i(gx, gz)] = cell
	_grid_size = data.size()
