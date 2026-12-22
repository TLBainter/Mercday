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
var _tans: Array[PackedFloat32Array] = []  #airship heading per path point (_air_tangents); empty for other rows
var _arcs: Array[PackedFloat32Array] = []  #airship [km_from, km_to, sign] per turn in km order; empty for other rows
var _alts: Array[PackedFloat32Array] = []  #airship alt_profile (FlightProfile); empty for other rows and without one
#Scratch written by _locate and _at so a lookup allocates nothing.
var _q: int = -1
var _j: int = 1
var _f: float = 0.0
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
		var cum: PackedFloat32Array = PackedFloat32Array(v.get("cum_km", []) as Array)
		var seg: PackedFloat32Array = PackedFloat32Array(v.get("seg", []) as Array)
		out._rows.append(v)
		out._paths.append(pts)
		out._cums.append(cum)
		out._segs.append(seg)
		var air: bool = str(v.get("kind", "")) == "airship"
		var tans: PackedFloat32Array = _air_tangents(pts, cum, seg) if air else PackedFloat32Array()
		out._tans.append(tans)
		out._arcs.append(_air_arcs(cum, seg, tans, v.get("arcs")) if air else PackedFloat32Array())
		out._alts.append(PackedFloat32Array(v.get("alt_profile", []) as Array) if air else PackedFloat32Array())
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
#high-km end. Its heading is the engine car's. An airship adds alt_y (from the row profile) and bank (_air_pose).
func pose_at(i: int, minute: float) -> Dictionary:
	if not _locate(i, minute):
		return {"img": Vector2.ZERO, "heading": 0.0, "moving": false, "km": 0.0}
	var train: bool = str(_rows[i].get("kind", "")) == "train"
	var back: bool = train and _dir < 0.0
	_at(i, _km - MapConst.km(MapTrainConsist.length_px()) if back else _km)
	var heading: float = atan2(_tan.y, _tan.x) + (PI if (_dir < 0.0 and not train) or back else 0.0)
	var out: Dictionary = {"img": MapSpace.map_to_img(_pt), "heading": heading, "moving": _moving, "km": _km}
	if str(_rows[i].get("kind", "")) == "airship":
		_air_pose(i, out)
	elif not train:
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

#Map px of row i at minute while it moves, the point pose_at shows for a coach or airship; INF while still.
func moving_point(i: int, minute: float) -> Vector2:
	if not _locate(i, minute) or not _moving:
		return Vector2.INF
	_at(i, _km)
	return _pt

#Car centres of train row i at minute while it moves, as pose_at places them; empty while still. last_km reads its km.
func moving_cars(i: int, minute: float) -> PackedVector3Array:
	if not _locate(i, minute) or not _moving:
		return PackedVector3Array()
	return MapTrainConsist.place(_paths[i], _cums[i], _km, MapConst.KM_PER_PX, MapSpace.map_to_img(Vector2.ZERO),
			_dir < 0.0)

#Path km of row i at minute, the km of pose_at; 0.0 for a bad index or an empty row.
func km_at(i: int, minute: float) -> float:
	return _km if _locate(i, minute) else 0.0

#Path km of the last moving_point, moving_cars or km_at call that located its row.
func last_km() -> float:
	return _km

#Airship rows: alt_y follows the row alt_profile at the pose km (the row alt_y, else AIRSHIP_ALT_Y, without one), the
#heading blended between the point headings of the path segment, and while flying inside a turn [km_from, km_to] a
#bank of AIRSHIP_BANK toward the turn, eased in after km_from and out before km_to over AIRSHIP_BANK_RAMP_PX each; 0
#while stopped and outside every turn.
func _air_pose(i: int, out: Dictionary) -> void:
	var alts: PackedFloat32Array = _alts[i]
	if not alts.is_empty() and not _cums[i].is_empty():
		out["alt_y"] = FlightProfile.value_at(alts, _cums[i][_cums[i].size() - 1], _km)
	else:
		out["alt_y"] = float(_rows[i].get("alt_y", MapVehicleConst.AIRSHIP_ALT_Y))
	out["bank"] = 0.0
	var tans: PackedFloat32Array = _tans[i]
	if _j >= tans.size():
		return
	var d: float = wrapf(tans[_j] - tans[_j - 1], -PI, PI)
	out["heading"] = wrapf(tans[_j - 1] + d * _f + (PI if _dir < 0.0 else 0.0), -PI, PI)
	var arcs: PackedFloat32Array = _arcs[i]
	if not _moving or arcs.is_empty():
		return
	var lo: int = 0
	var hi: int = arcs.size() / 3 - 1
	while lo < hi:
		var mid: int = (lo + hi + 1) >> 1
		if arcs[mid * 3] <= _km:
			lo = mid
		else:
			hi = mid - 1
	var k0: float = arcs[lo * 3]
	var k_end: float = arcs[lo * 3 + 1]
	if _km < k0 or _km > k_end or k_end <= k0:
		return
	var ramp: float = MapConst.km(MapVehicleConst.AIRSHIP_BANK_RAMP_PX)
	out["bank"] = MapVehicleConst.AIRSHIP_BANK * arcs[lo * 3 + 2] * smoothstep(0.0, 1.0, (_km - k0) / ramp) \
		* smoothstep(0.0, 1.0, (k_end - _km) / ramp)

#Turns of an airship row as flat [km_from, km_to, sign] in km order: the baked per leg lists when the row has them,
#else one per flight quad from its start to the tangent point that ends the arc after the start stop, signed by the
#heading change across it; a quad with no arc points has none.
static func _air_arcs(cum: PackedFloat32Array, seg: PackedFloat32Array, tans: PackedFloat32Array, baked: Variant = null) \
		-> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	if baked is Array:
		for leg: Variant in baked as Array:
			for t: Variant in (leg as Array if leg is Array else []):
				var a: Array = t as Array if t is Array else []
				if a.size() >= 3:
					out.append_array(PackedFloat32Array([float(a[0]), float(a[1]), float(a[2])]))
		return out
	for q: int in seg.size() >> 2:
		var k0: float = seg[q * 4 + 2]
		var v0: int = _point_at(cum, k0, tans.size())
		var v1: int = _point_at(cum, seg[q * 4 + 3], tans.size())
		if seg[q * 4 + 3] <= k0 or v0 < 0 or v1 - 1 <= v0:
			continue
		var turn: float = 0.0
		for v: int in range(v0 + 1, v1):
			turn += wrapf(tans[v] - tans[v - 1], -PI, PI)
		if turn != 0.0:
			out.append_array(PackedFloat32Array([k0, cum[v1 - 1], signf(turn)]))
	return out

#Index below n of the first path point within 1e-3 km of k; -1 when there is none.
static func _point_at(cum: PackedFloat32Array, k: float, n: int) -> int:
	var v: int = cum.bsearch(k - 1e-3, true)
	return v if v < n and absf(cum[v] - k) < 1e-3 else -1

#Heading per airship path point: a stop (a point where a seg quad stands, and both ends) keeps the heading of the
#leg arriving there, the last leg for the first point; the point before a stop takes the straight leg into it;
#other points (sampled arcs) take the mean of their two segment headings.
static func _air_tangents(pts: PackedVector2Array, cum: PackedFloat32Array, seg: PackedFloat32Array) -> PackedFloat32Array:
	var n: int = mini(pts.size(), cum.size())
	var out: PackedFloat32Array = PackedFloat32Array()
	if n < 2:
		return out
	var stop: PackedByteArray = PackedByteArray()
	stop.resize(n)
	stop.fill(0)
	stop[0] = 1
	stop[n - 1] = 1
	for q: int in range(0, seg.size() - 3, 4):
		if seg[q + 2] != seg[q + 3]:
			continue
		var v: int = _point_at(cum, seg[q + 2], n)
		if v >= 0:
			stop[v] = 1
	out.resize(n)
	for v: int in n:
		var h_in: float = (pts[v] - pts[v - 1]).angle() if v > 0 else (pts[n - 1] - pts[n - 2]).angle()
		if stop[v] == 1:
			out[v] = h_in
			continue
		var h_out: float = (pts[v + 1] - pts[v]).angle()
		out[v] = h_out if stop[v + 1] == 1 else h_in + wrapf(h_out - h_in, -PI, PI) * 0.5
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

#The stop row i stands in at minute: x is the first minute past it, cut at the cycle wrap and at the start of the first
#segment; y is minute + stop_left. Both are minute while it moves. Every minute in [minute, x) stands still with
#stop_left y - that minute.
func still_until(i: int, minute: int) -> Vector2i:
	var left: int = stop_left(i, minute)
	if left <= 0:
		return Vector2i(minute, minute)
	var span: int = left
	if _cycles[i] > 0:
		span = mini(span, _cycles[i] - int(_s))
	var t0: float = _segs[i][_q * 4]
	if _s < t0:
		span = mini(span, ceili(t0 - _s))
	return Vector2i(minute + span, minute + left)

func cycle_of(i: int) -> int:
	return _cycles[i] if i >= 0 and i < _cycles.size() else 0

#Fills _q, _s, _km, _dir and _moving for vehicle i at a fractional minute; false for a bad index or an empty row.
func _locate(i: int, minute: float) -> bool:
	if i < 0 or i >= _rows.size() or _paths[i].size() < 2:
		return false
	var cycle: int = _cycles[i]
	var local: float = minute - float(_offsets[i])
	_s = fposmod(local, float(cycle)) if cycle > 0 else local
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
	_j = 1
	_f = 0.0
	if last < 1:
		_pt = pts[0] if not pts.is_empty() else Vector2.ZERO
		_tan = Vector2.RIGHT
		return
	var j: int = clampi(cum.bsearch(k, true), 1, last)
	var span: float = cum[j] - cum[j - 1]
	var f: float = clampf((k - cum[j - 1]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	_j = j
	_f = f
	_pt = pts[j - 1].lerp(pts[j], f)
	_tan = pts[j] - pts[j - 1]
	if _tan == Vector2.ZERO:
		_tan = Vector2.RIGHT
