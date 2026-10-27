@tool
class_name MapTrainConsist extends RefCounted
#Train consist layout along a rail polyline: car order, lengths, station stops and car poses.
#Out the engine leads toward higher cum; at a terminus the consist swaps ends (place back).

const KP: float = MapConst.TEXEL_K
const GAP: float = 1.2
const CARS: Array[StringName] = [&"engine", &"passenger", &"boxcar", &"flatcar", &"caboose"]
const LEN: Dictionary = {&"engine": 13.0, &"passenger": 13.0, &"boxcar": 11.0, &"flatcar": 11.0, &"caboose": 10.0}
const EPS: float = 0.001
const BOGIE: float = 0.8
const MAX_PITCH: float = 0.6
const STOP_PX: float = 20.0
const OWN_PX: float = 48.0

#Front tip of the engine to the rear of the caboose in px (87.92).
static func length_px() -> float:
	var sum: float = 0.0
	for car: StringName in CARS:
		sum += float(LEN[car])
	return (sum + GAP * float(CARS.size() - 1)) * KP

#Distance in px from the front tip of the engine back to the centre of car i.
static func offset_px(i: int) -> float:
	var acc: float = 0.0
	for k: int in i:
		acc += float(LEN[CARS[k]]) + GAP
	return (acc + float(LEN[CARS[i]]) / 2.0) * KP

#cum value at the nearest-point projection of q onto pts.
static func near(pts: PackedVector2Array, cum: PackedFloat32Array, q: Vector2) -> float:
	var n: int = mini(pts.size(), cum.size())
	if n == 0:
		return 0.0
	var best: float = INF
	var out: float = cum[0]
	for j: int in range(1, n):
		var t: float = MapSpace.seg_t(q, pts[j - 1], pts[j])
		var d: float = q.distance_squared_to(pts[j - 1] + (pts[j] - pts[j - 1]) * t)
		if d < best:
			best = d
			out = lerpf(cum[j - 1], cum[j], t)
	return out

#Stop km along row: 0, one km per pass (a run of segments within STOP_PX of a stop record, OWN_PX for a key in own,
#the stations the TRAINS row names; x and z image px; km of the closest point), passes merged within
#km(STOP_PX), then the total. Each fold vertex km is written twice.
static func stops_km(row: Dictionary, stops: Array, own: PackedStringArray = PackedStringArray()) -> PackedFloat32Array:
	var cum: PackedFloat32Array = PackedFloat32Array(row.get("cum_km", []) as Array)
	var pts: PackedVector2Array = MapSpace.pairs(PackedFloat32Array(row.get("path", []) as Array))
	var total: float = cum[cum.size() - 1] if not cum.is_empty() else 0.0
	var n: int = mini(pts.size(), cum.size())
	var folds: Array[float] = []
	for j: int in range(1, n - 1):
		if pts[j - 1].is_equal_approx(pts[j + 1]):
			folds.append(cum[j])
	var ks: Array[float] = []
	for rec: Dictionary in stops:
		var q: Vector2 = MapSpace.img_to_map(Vector2(float(rec["x"]), float(rec["z"])))
		var lim: float = OWN_PX if own.has(str(rec.get("key", ""))) else STOP_PX
		var best: float = INF
		var bk: float = 0.0
		for j: int in range(1, n + 1):
			var c: Vector2 = Geometry2D.get_closest_point_to_segment(q, pts[j - 1], pts[j]) if j < n else Vector2.INF
			var d: float = q.distance_to(c)
			if d <= lim and d < best:
				best = d
				bk = lerpf(cum[j - 1], cum[j], pts[j - 1].distance_to(c) / maxf(pts[j - 1].distance_to(pts[j]), EPS))
			elif d > lim and best < INF:
				ks.append(bk)
				best = INF
	ks.sort()
	var gap: float = MapConst.km(STOP_PX)
	var prev: float = -INF
	var mids: Array[float] = folds.duplicate()
	mids.append_array(folds)
	for k: float in ks:
		if k - prev >= gap:
			prev = k
			if k > EPS and k < total - EPS and folds.all(func(f: float) -> bool: return absf(k - f) >= gap):
				mids.append(k)
	mids.sort()
	var out: PackedFloat32Array = PackedFloat32Array([0.0])
	out.append_array(PackedFloat32Array(mids))
	out.append(total)
	return out

#Front km that centres the consist on stop km k, clamped to the shuttle front range [lo, hi].
static func stand_km(k: float, lo: float, hi: float) -> float:
	return clampf(k + MapConst.km(length_px()) * 0.5, lo, hi)

#Car centres (x, y, heading; lower cum if back), engine front at cum value front; per_px converts px to cum.
#Each centre is clamped onto the polyline and shifted by shift; nothing extends past the path ends.
static func place(pts: PackedVector2Array, cum: PackedFloat32Array, front: float, per_px: float,
		shift: Vector2, back: bool = false) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var last: int = mini(pts.size(), cum.size()) - 1
	for i: int in CARS.size():
		if last < 1:
			var p0: Vector2 = (pts[0] if not pts.is_empty() else Vector2.ZERO) + shift
			out.append(Vector3(p0.x, p0.y, 0.0))
			continue
		var o: float = (length_px() - offset_px(i)) if back else offset_px(i)
		var sf: Vector2 = _seg(cum, last, front - o * per_px)
		var j: int = int(sf.x)
		var p: Vector2 = pts[j - 1].lerp(pts[j], sf.y) + shift
		var dir_v: Vector2 = pts[j] - pts[j - 1]
		out.append(Vector3(p.x, p.y, (atan2(dir_v.y, dir_v.x) if dir_v != Vector2.ZERO else 0.0) + (PI if back else 0.0)))
	return out

#Two bogie points per car, BOGIE of its length apart about the place() centre: (fx, fy, bx, by) with f on the side the
#car heads; the same front, per_px, shift and back as place().
static func bogies(pts: PackedVector2Array, cum: PackedFloat32Array, front: float, per_px: float,
		shift: Vector2, back: bool = false) -> PackedVector4Array:
	var out: PackedVector4Array = PackedVector4Array()
	for i: int in CARS.size():
		var o: float = (length_px() - offset_px(i)) if back else offset_px(i)
		var s: float = front - o * per_px
		var half: float = float(LEN[CARS[i]]) * KP * BOGIE * 0.5 * per_px
		var f: Vector2 = _point(pts, cum, s - half if back else s + half) + shift
		var b: Vector2 = _point(pts, cum, s + half if back else s - half) + shift
		out.append(Vector4(f.x, f.y, b.x, b.y))
	return out

#Point at cum value s, clamped onto the polyline (the place() rule).
static func _point(pts: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Vector2:
	var last: int = mini(pts.size(), cum.size()) - 1
	if last < 1:
		return pts[0] if not pts.is_empty() else Vector2.ZERO
	var sf: Vector2 = _seg(cum, last, s)
	return pts[int(sf.x) - 1].lerp(pts[int(sf.x)], sf.y)

#Segment index (x) and fraction (y) at cum value s, clamped onto the polyline; zero-length segments are skipped.
static func _seg(cum: PackedFloat32Array, last: int, s: float) -> Vector2:
	var c: float = clampf(s, cum[0], cum[last])
	var j: int = clampi(cum.bsearch(c, true), 1, last)
	while j < last and cum[j] - cum[j - 1] <= 0.0:
		j += 1
	var span: float = cum[j] - cum[j - 1]
	return Vector2(j, clampf((c - cum[j - 1]) / span, 0.0, 1.0) if span > 0.0 else 0.0)
