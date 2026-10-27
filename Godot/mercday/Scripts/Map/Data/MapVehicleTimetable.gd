class_name MapVehicleTimetable extends RefCounted
#Ambient vehicle timetable read from B/vehicle_routes.json: pose and zone lookups per vehicle at a campaign minute.
#Paths are map px with cum_km per point; seg quads are [t0, t1, km0, km1]; km0 == km1 is a stop, km1 < km0 a reverse run.

const FILE_NAME: String = "vehicle_routes.json"
const AHEAD_PX: float = 4.0
const AHEAD_STEPS: int = 3

static var _cached: MapVehicleTimetable = null
static var _tried: bool = false

var period_min: int = 0
var _rows: Array[Dictionary] = []
var _paths: Array[PackedVector2Array] = []
var _cums: Array[PackedFloat32Array] = []
var _segs: Array[PackedFloat32Array] = []
var _cycles: PackedInt32Array = PackedInt32Array()
var _offsets: PackedInt32Array = PackedInt32Array()
#Scratch written by _locate and _at so a lookup allocates nothing.
var _q: int = -1
var _s: float = 0.0
var _km: float = 0.0
var _dir: float = 0.0
var _moving: bool = false
var _pt: Vector2 = Vector2.ZERO
var _tan: Vector2 = Vector2.RIGHT

static func load_default() -> MapVehicleTimetable:
	if not _tried:
		_tried = true
		var file_path: String = MapData.BAKED_DIR + FILE_NAME
		var parsed: Variant = MapData.read_json(file_path)
		_cached = from_data(parsed as Dictionary) if parsed is Dictionary else null
	return _cached

static func reset() -> void:
	_cached = null
	_tried = false

#Builds a table from the parsed JSON layout; null when it has no vehicles list.
static func from_data(d: Dictionary) -> MapVehicleTimetable:
	if not (d.get("vehicles", null) is Array):
		return null
	var out: MapVehicleTimetable = MapVehicleTimetable.new()
	out.period_min = int(d.get("period_min", 0))
	for item: Variant in d["vehicles"] as Array:
		var v: Dictionary = item as Dictionary if item is Dictionary else {}
		var pts: PackedVector2Array = MapSpace.pairs(PackedFloat32Array(v.get("path", []) as Array))
		out._rows.append(v)
		out._paths.append(pts)
		out._cums.append(PackedFloat32Array(v.get("cum_km", []) as Array))
		out._segs.append(PackedFloat32Array(v.get("seg", []) as Array))
		out._cycles.append(int(v.get("cycle_min", 0)))
		out._offsets.append(int(v.get("offset_min", 0)))
	return out

func count() -> int:
	return _rows.size()

func row(i: int) -> Dictionary:
	return _rows[i] if i >= 0 and i < _rows.size() else {}

#{img (image px), heading (radians from +x toward +img y, flipped on a coach reverse run), moving, km}; a train
#adds "cars" (MapTrainConsist.place) and "bogies" (MapTrainConsist.bogies); the engine leads in the travel
#direction: when back (km falling) img is the low-km end and heading turns by PI. km stays the
#high-km end. Its heading is the engine car's.
func pose_at(i: int, minute: int) -> Dictionary:
	if not _locate(i, minute):
		return {"img": Vector2.ZERO, "heading": 0.0, "moving": false, "km": 0.0}
	var train: bool = str(_rows[i].get("kind", "")) == "train"
	var back: bool = train and _dir < 0.0
	_at(i, _km - MapConst.km(MapTrainConsist.length_px()) if back else _km)
	var heading: float = atan2(_tan.y, _tan.x) + (PI if (_dir < 0.0 and not train) or back else 0.0)
	var out: Dictionary = {"img": MapSpace.map_to_img(_pt), "heading": heading, "moving": _moving, "km": _km}
	if not train:
		var head: Vector2 = _pt
		_at(i, _km - signf(_dir) * MapConst.km(MapCoachTow.COACH_BACK))
		if head.distance_to(_pt) >= 1.0:
			out["heading"] = (head - _pt).angle()
	else:
		var cars: PackedVector3Array = MapTrainConsist.place(_paths[i], _cums[i], _km, MapConst.KM_PER_PX,
				MapSpace.map_to_img(Vector2.ZERO), back)
		out["cars"] = cars
		out["bogies"] = MapTrainConsist.bogies(_paths[i], _cums[i], _km, MapConst.KM_PER_PX,
				MapSpace.map_to_img(Vector2.ZERO), back)
		out["heading"] = cars[0].z
	return out

#The first zone other than the current one a few px ahead of the lead end on a moving segment; -1 none or stopped.
func zone_ahead(i: int, minute: int, zones: MapVehicleZones) -> int:
	if zones == null or not _locate(i, minute) or not _moving:
		return -1
	var lead: float = MapConst.km(MapTrainConsist.length_px()) if _dir < 0.0 and str(_rows[i].get("kind", "")) == "train" else 0.0
	var start_km: float = _km - lead
	var end_km: float = _segs[i][_q * 4 + 3] - lead
	var dkm: float = MapConst.km(AHEAD_PX) * signf(_dir)
	_at(i, start_km)
	var cur: int = zones.zone_at(_pt)
	var k: float = start_km
	for _n: int in AHEAD_STEPS:
		k += dkm
		if (dkm > 0.0 and k > end_km) or (dkm < 0.0 and k < end_km):
			k = end_km
		_at(i, k)
		var z: int = zones.zone_at(_pt)
		if z >= 0 and z != cur:
			return z
		if k == end_km:
			break
	return -1

#Minutes left in the stop segment the vehicle stands in at minute; 0 while it moves.
func stop_left(i: int, minute: int) -> int:
	if not _locate(i, minute) or _moving or _q < 0:
		return 0
	var t1: float = _segs[i][_q * 4 + 1]
	return maxi(0, ceili(t1 - _s))

func cycle_of(i: int) -> int:
	return _cycles[i] if i >= 0 and i < _cycles.size() else 0

#Fills _q, _s, _km, _dir and _moving for vehicle i at minute; false for a bad index or an empty row.
func _locate(i: int, minute: int) -> bool:
	if i < 0 or i >= _rows.size() or _paths[i].size() < 2:
		return false
	var cycle: int = _cycles[i]
	_s = float(posmod(minute - _offsets[i], cycle)) if cycle > 0 else float(minute - _offsets[i])
	var seg: PackedFloat32Array = _segs[i]
	var n: int = seg.size() >> 2
	_q = -1
	_moving = false
	_dir = 0.0
	if n == 0:
		_km = _cums[i][0] if not _cums[i].is_empty() else 0.0
		return true
	var lo: int = 0
	var hi: int = n - 1
	while lo < hi:
		var mid: int = (lo + hi + 1) >> 1
		if seg[mid * 4] <= _s:
			lo = mid
		else:
			hi = mid - 1
	_q = lo
	var t0: float = seg[_q * 4]
	var t1: float = seg[_q * 4 + 1]
	var k0: float = seg[_q * 4 + 2]
	var k1: float = seg[_q * 4 + 3]
	var f: float = clampf((_s - t0) / (t1 - t0), 0.0, 1.0) if t1 > t0 else 1.0
	_km = lerpf(k0, k1, f)
	_moving = k1 != k0 and _s >= t0 and _s < t1
	_dir = k1 - k0
	if _dir == 0.0:
		for d: int in range(1, n + 1):
			var o: int = ((_q + d) % n) * 4
			if seg[o + 1] > seg[o] and seg[o + 3] != seg[o + 2]:
				_dir = seg[o + 3] - seg[o + 2]
				break
	if _dir == 0.0:
		_dir = seg[((_q + 1) % n) * 4 + 3] - seg[((_q + 1) % n) * 4 + 2]
	if _dir == 0.0:
		_dir = seg[((_q + n - 1) % n) * 4 + 3] - seg[((_q + n - 1) % n) * 4 + 2]
	return true

#Fills _pt (map px) and _tan for vehicle i at km k along its path.
func _at(i: int, k: float) -> void:
	var cum: PackedFloat32Array = _cums[i]
	var pts: PackedVector2Array = _paths[i]
	var last: int = mini(cum.size(), pts.size()) - 1
	if last < 1:
		_pt = pts[0] if not pts.is_empty() else Vector2.ZERO
		_tan = Vector2.RIGHT
		return
	var j: int = clampi(cum.bsearch(k, true), 1, last)
	var span: float = cum[j] - cum[j - 1]
	var f: float = clampf((k - cum[j - 1]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	_pt = pts[j - 1].lerp(pts[j], f)
	_tan = pts[j] - pts[j - 1]
	if _tan == Vector2.ZERO:
		_tan = Vector2.RIGHT
