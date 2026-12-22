class_name MapTrainCrossings extends RefCounted
#Passes of timetable train rows over CROSSING zones and the crossings a train covers at a minute.
#A pass is a path segment of the row whose closest point to the zone centre lies inside the zone disc; index k of every
#list matches rows()[k]. held and clear_from read the timetable alone, with no delay.

var _table: MapVehicleTimetable = null
var _rows: PackedInt32Array = PackedInt32Array()
var _km: Array[PackedFloat32Array] = []
var _zone: Array[PackedInt32Array] = []
var _img: Array[PackedVector2Array] = []
var _by_zone: Dictionary = {}  #zone -> PackedInt32Array of the k that pass it
var _reach: float = 0.0
var _tail: float = 0.0
var _covers: Dictionary = {}  #row -> cover_intervals result

func _init(table: MapVehicleTimetable = null, zones: MapVehicleZones = null) -> void:
	_table = table
	_reach = MapConst.km(MapVehicleConst.CROSS_ENGINE_PX)
	_tail = MapConst.km(MapTrainConsist.length_px())
	if table == null or zones == null:
		return
	for i: int in table.count():
		var r: Dictionary = table.row(i)
		if str(r.get("kind", "coach")) == "train":
			_index(i, r, zones)

func _index(i: int, r: Dictionary, zones: MapVehicleZones) -> void:
	var flat: PackedFloat32Array = PackedFloat32Array(r.get("path", []) as Array)
	var cum: PackedFloat32Array = PackedFloat32Array(r.get("cum_km", []) as Array)
	var n: int = mini(flat.size() >> 1, cum.size())
	var kms: PackedFloat32Array = PackedFloat32Array()
	var ids: PackedInt32Array = PackedInt32Array()
	var imgs: PackedVector2Array = PackedVector2Array()
	for z: int in zones.count():
		if not zones.has_kind(z, MapVehicleZones.Kind.CROSSING):
			continue
		var c: Vector2 = zones.center(z)
		for j: int in range(1, n):
			var a: Vector2 = Vector2(flat[j * 2 - 2], flat[j * 2 - 1])
			var b: Vector2 = Vector2(flat[j * 2], flat[j * 2 + 1])
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(c, a, b)
			if q.distance_to(c) <= zones.radius_of(z):
				kms.append(lerpf(cum[j - 1], cum[j], a.distance_to(q) / maxf(a.distance_to(b), 0.001)))
				ids.append(z)
				imgs.append(MapSpace.map_to_img(c))
	if ids.is_empty():
		return
	var k: int = _rows.size()
	_rows.append(i)
	_km.append(kms)
	_zone.append(ids)
	_img.append(imgs)
	for z: int in ids:
		var ks: PackedInt32Array = _by_zone.get(z, PackedInt32Array())
		if not ks.has(k):
			ks.append(k)
		_by_zone[z] = ks

func row_count() -> int:
	return _rows.size()

func row_of(k: int) -> int:
	return _rows[k]

func rows() -> PackedInt32Array:
	return _rows.duplicate()

func km_lists() -> Array[PackedFloat32Array]:
	return _km.duplicate()

func zone_lists() -> Array[PackedInt32Array]:
	return _zone.duplicate()

func img_lists() -> Array[PackedVector2Array]:
	return _img.duplicate()

func pass_count() -> int:
	var n: int = 0
	for ids: PackedInt32Array in _zone:
		n += ids.size()
	return n

#CROSSING zones with at least one pass, in first-seen order.
func crossing_zones() -> PackedInt32Array:
	return PackedInt32Array(_by_zone.keys())

#Appends to out the zones row k covers at effective minute e while it moves: a car centre within CROSS_CAR_PX, or the
#engine front within CROSS_ENGINE_PX before the crossing along its run (front = km rising, km - L falling). Zones
#already in out are not added again. Nothing while the train stands still.
func cover_row(k: int, e: int, out: PackedInt32Array) -> void:
	var t: int = _rows[k]
	var cars: PackedVector3Array = _table.moving_cars(t, e)
	if cars.is_empty():
		return
	var km: float = _table.last_km()
	var dir: float = signf(_table.km_at(t, e + 1) - km)
	var front: float = km if dir > 0.0 else km - _tail
	for m: int in _zone[k].size():
		var z: int = _zone[k][m]
		var ahead: float = (_km[k][m] - front) * dir
		var hit: bool = dir != 0.0 and ahead >= 0.0 and ahead <= _reach
		var c: Vector2 = _img[k][m]
		for car: Vector3 in cars:
			if hit or Vector2(car.x, car.y).distance_to(c) <= MapVehicleConst.CROSS_CAR_PX:
				hit = true
				break
		if hit and not out.has(z):
			out.append(z)

#Timetable rows that pass the zone.
func rows_on(zone: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for k: int in _by_zone.get(zone, PackedInt32Array()):
		out.append(_rows[k])
	return out

#True when timetable row i covers zone at effective minute e. A moving train covers by the cover_row rule; a standing
#consist (a timetable stop, or standing set by the caller) covers a zone when a car centre lies within CROSS_CAR_PX.
func covers_at(i: int, e: int, zone: int, standing: bool = false) -> bool:
	return _cover_set(_rows.find(i), e, standing).has(zone)

#Zones timetable row i covers at effective minute e, by the covers_at rule.
func covered(i: int, e: int, standing: bool = false) -> PackedInt32Array:
	return _cover_set(_rows.find(i), e, standing)

func _cover_set(k: int, e: int, standing: bool) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if k < 0:
		return out
	if not standing and not _table.moving_cars(_rows[k], e).is_empty():
		cover_row(k, e, out)
		return out
	var cars: PackedVector3Array = _table.pose_at(_rows[k], float(e)).get("cars", PackedVector3Array())
	for m: int in _zone[k].size():
		var c: Vector2 = _img[k][m]
		for car: Vector3 in cars:
			if Vector2(car.x, car.y).distance_to(c) <= MapVehicleConst.CROSS_CAR_PX:
				if not out.has(_zone[k][m]):
					out.append(_zone[k][m])
				break
	return out

#Covers of timetable row i over one cycle as (zone, c0, c1): local minutes from the row offset, c0 in [0, cycle), c1
#exclusive and past the cycle for a cover that runs over the wrap. Scanned at STEP_CHECK_MIN steps with each edge found
#to the minute; built at first use and kept.
func cover_intervals(i: int) -> PackedVector3Array:
	if _covers.has(i):
		return _covers[i]
	var out: PackedVector3Array = PackedVector3Array()
	var k: int = _rows.find(i)
	var cyc: int = _table.cycle_of(i) if k >= 0 else 0
	if cyc <= 0:
		_covers[i] = out
		return out
	var off: int = int(_table.row(i).get("offset_min", 0))
	var step: int = MapVehicleConst.STEP_CHECK_MIN
	var open: Dictionary = {}  #zone -> cover start, -1 for a cover open at local 0
	var heads: Dictionary = {}  #zone -> end of the cover open at local 0
	var prev: PackedInt32Array = _cover_set(k, off, false)
	for z: int in prev:
		open[z] = -1
	var lo: int = 0
	while lo < cyc:
		var s: int = mini(lo + step, cyc)
		var cur: PackedInt32Array = _cover_set(k, off + s, false)
		for z: int in _zone_union(prev, cur):
			if prev.has(z) == cur.has(z):
				continue
			var edge: int = s
			for u: int in range(lo + 1, s):
				if _cover_set(k, off + u, false).has(z) == cur.has(z):
					edge = u
					break
			if cur.has(z):
				open[z] = edge
			elif open.has(z):
				if int(open[z]) < 0:
					heads[z] = edge
				else:
					out.append(Vector3(z, open[z], edge))
				open.erase(z)
		prev = cur
		lo = s
	for z: int in open:
		var st: int = int(open[z])
		out.append(Vector3(z, maxi(st, 0), cyc + int(heads.get(z, 0)) if st >= 0 else cyc))
		heads.erase(z)
	for z: int in heads:
		out.append(Vector3(z, 0, heads[z]))
	_covers[i] = out
	return out

static func _zone_union(a: PackedInt32Array, b: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = a.duplicate()
	for z: int in b:
		if not out.has(z):
			out.append(z)
	return out

#True when a moving timetable train covers the crossing zone at minute, by the cover_row rule. A standing train never
#holds a crossing, also with its cars on it during a station stop. A zone with no pass is never held.
func held(zone: int, minute: int) -> bool:
	var ks: PackedInt32Array = _by_zone.get(zone, PackedInt32Array())
	var got: PackedInt32Array = PackedInt32Array()
	for k: int in ks:
		cover_row(k, minute, got)
		if got.has(zone):
			return true
	return false

#The first scan minute m from minute, in STEP_CHECK_MIN steps, with held false at every scan minute from m through
#m + need_min rounded up to a STEP_CHECK_MIN multiple; a need of 0 or less asks for one free scan minute. m stays within
#the longest cycle of the rows that pass the zone, counted from minute; -1 when no such m exists. A zone with no pass
#returns minute.
func clear_from(zone: int, minute: int, need_min: int) -> int:
	var ks: PackedInt32Array = _by_zone.get(zone, PackedInt32Array())
	if ks.is_empty():
		return minute
	var bound: int = 0
	for k: int in ks:
		bound = maxi(bound, _table.cycle_of(_rows[k]))
	var step: int = MapVehicleConst.STEP_CHECK_MIN
	var need: int = maxi(need_min, 0)
	var span: int = ceili(need / float(step)) * step
	var start: int = minute
	var s: int = minute
	while start <= minute + bound:
		if held(zone, s):
			start = s + step
		elif s - start >= span:
			return start
		s += step
	return -1
