@tool
class_name MapVehicleZones extends Resource

#Wait zones baked by BakeVehicleZones, STRIDE floats each: x, z, radius (map px), min Kind + kind mask / 8.

enum Kind {JUNCTION, BRIDGE, CROSSING}

const BAKED_PATH: String = "res://Resources/Map/Baked/vehicle_zones.res"
#Lone CROSSING discs (road-rail intersections) and lone BRIDGE discs, each kind merged only with itself.
const POINTS_PATH: String = "res://Resources/Map/Baked/crossing_points.res"
const SPANS_PATH: String = "res://Resources/Map/Baked/bridge_spans.res"
const STRIDE: int = 4
const CELL: float = 32.0

@export var data: PackedFloat32Array = PackedFloat32Array()

var _grid: Dictionary = {}
var _grid_size: int = -1


static func load_default() -> MapVehicleZones:
	return _load_baked(BAKED_PATH)


static func load_points() -> MapVehicleZones:
	return _load_baked(POINTS_PATH)


static func load_spans() -> MapVehicleZones:
	return _load_baked(SPANS_PATH)


static func _load_baked(path: String) -> MapVehicleZones:
	if not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as MapVehicleZones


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


#Vector3(x, y, radius + clear) per BRIDGE or CROSSING zone, the centre shifted by offset.
func stop_discs(clear: float, offset: Vector2 = Vector2.ZERO) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in count():
		if (mask_of(i) & 6) != 0:
			var c: Vector2 = center(i)
			out.append(Vector3(c.x + offset.x, c.y + offset.y, radius_of(i) + clear))
	return out


#Chords of the discs on each path segment in cum units (cum[j] the length at pts[j]), sorted by start, not merged.
static func disc_intervals(pts: PackedVector2Array, cum, discs: PackedVector3Array) -> Array[Vector2]:
	var iv: Array[Vector2] = []
	for j: int in range(1, pts.size()):
		var a: Vector2 = pts[j - 1]
		var ln: float = a.distance_to(pts[j])
		if ln <= 0.0:
			continue
		var c0: float = float(cum[j - 1])
		var kpp: float = (float(cum[j]) - c0) / ln
		var u: Vector2 = (pts[j] - a) / ln
		for dsc: Vector3 in discs:
			var c: Vector2 = Vector2(dsc.x, dsc.y)
			if absf(c.x - a.x) > ln + dsc.z or absf(c.y - a.y) > ln + dsc.z:
				continue
			var t: float = (c - a).dot(u)
			var h2: float = dsc.z * dsc.z - (c - a - u * t).length_squared()
			if h2 > 0.0 and t + sqrt(h2) >= 0.0 and t - sqrt(h2) <= ln:
				iv.append(Vector2(c0 + maxf(t - sqrt(h2), 0.0) * kpp, c0 + minf(t + sqrt(h2), ln) * kpp))
	iv.sort()
	return iv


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
