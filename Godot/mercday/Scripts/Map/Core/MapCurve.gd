@tool
class_name MapCurve extends RefCounted
#Render curvature: the world bends down as y = -k d^2 around center, k = 1 / (2 R), 0 = flat, and leans each point by its
#height above MapConst.CURVE_REF_Y along the surface normal; mirrors planet_drop, planet_up, planet_place, planet_unplace
#and edge_fade in map_common.gdshaderinc. The camera writes center and the fade distances, MapWorld writes k.

const RAY_REFINE: int = 4

static var center: Vector2 = Vector2(MapConst.PLAY_W, MapConst.PLAY_H) * 0.5
static var k: float = MapConst.CURVE_K
#Label fade start and end distances from center, the end at the chunk load edge or the horizon, whichever is nearer;
#MapConst.FADE_DEFAULT until the camera applies.
static var fade_start: float = MapConst.FADE_DEFAULT.x
static var fade_end: float = MapConst.FADE_DEFAULT.y


#Curvature a in 0..1 scales the bend: 0.5 is CURVE_K, 1 twice that; off or 0 is flat.
static func set_amount(on: bool, a: float) -> void:
	k = MapConst.CURVE_K * 2.0 * clampf(a, 0.0, 1.0) if on else 0.0
	MapUniforms.set_curve_k(k)


#World units the surface at world xz sits below its unbent height.
static func drop(xz: Vector2) -> float:
	return drop_about(xz, center)


static func drop_about(xz: Vector2, c: Vector2) -> float:
	return xz.distance_squared_to(c) * k


#Bent world point of unbent world point w: dropped, then leaned about CURVE_REF_Y; w when flat; mirrors planet_place.
static func bend(w: Vector3) -> Vector3:
	return bend_about(w, center)


static func bend_about(w: Vector3, c: Vector2) -> Vector3:
	var xz: Vector2 = Vector2(w.x, w.z)
	return Vector3(w.x, w.y - drop_about(xz, c), w.z) + (w.y - MapConst.CURVE_REF_Y) * (up_about(xz, c) - Vector3.UP)


#Unbent world point of bent world point p, the inverse of bend by Newton steps on e; p when flat; mirrors planet_unplace.
static func unbend(p: Vector3) -> Vector3:
	return unbend_about(p, center)


static func unbend_about(p: Vector3, c: Vector2) -> Vector3:
	if k == 0.0:
		return p
	var a: Vector2 = Vector2(p.x, p.z) - c
	var aa: float = a.length_squared()
	var e0: float = p.y - MapConst.CURVE_REF_Y
	var e: float = e0 + k * aa
	for _i: int in 5:
		var s: float = 1.0 + 2.0 * k * e
		e -= (e - e0 - k * aa / (s * s)) / (1.0 + 4.0 * k * k * aa / (s * s * s))
	var u: Vector2 = a / (1.0 + 2.0 * k * e)
	return Vector3(c.x + u.x, MapConst.CURVE_REF_Y + e * sqrt(1.0 + 4.0 * k * k * u.length_squared()), c.y + u.y)


#Unit normal of the bent surface at world xz; UP at the centre, leaning away from it.
static func up(xz: Vector2) -> Vector3:
	return up_about(xz, center)


static func up_about(xz: Vector2, c: Vector2) -> Vector3:
	var g: Vector2 = 2.0 * k * (xz - c)
	return Vector3(g.x, 1.0, g.y).normalized()


#World offset of a point at world y over xz from its dropped spot; mirrors planet_lean_y.
static func lean(y: float, xz: Vector2) -> Vector3:
	return (y - MapConst.CURVE_REF_Y) * (up(xz) - Vector3.UP)


#Rotation taking UP to up(xz); mirrors planet_tilt.
static func tilt_basis(xz: Vector2) -> Basis:
	return Basis(Quaternion(Vector3.UP, up(xz)))


#Bent world point of offset above pivot, the offset turned onto up; mirrors the vehicle vertex code.
static func place(pivot: Vector3, offset: Vector3) -> Vector3:
	return bend(pivot) + tilt_basis(Vector2(pivot.x, pivot.z)) * offset


#Tangent distance to the horizon from height h above the bent surface; MapConst.FLAT_HORIZON when flat.
static func horizon_dist(h: float) -> float:
	if k <= 0.0:
		return MapConst.FLAT_HORIZON
	return sqrt(maxf(h, 0.0) / k)


#0 near center and inside the play rect, 1 at fade_end or the image edge; the shaders take edge_fade only.
static func fade(xz: Vector2) -> float:
	var h: float = smoothstep(fade_start, maxf(fade_end, fade_start + 1.0), xz.distance_to(center))
	return maxf(h, edge_fade(xz + Vector2(MapConst.PAD_L, MapConst.PAD_T)))


#0 inside PLAY_RECT, 1 at the image edge and past it, over each pad band; corners rounded; mirrors edge_fade.
static func edge_fade(img: Vector2) -> float:
	var ex: float = maxf(1.0 - smoothstep(0.0, MapConst.PAD_L, img.x),
		smoothstep(MapConst.IMG_W - MapConst.PAD_R, MapConst.IMG_W, img.x))
	var ey: float = maxf(1.0 - smoothstep(0.0, MapConst.PAD_T, img.y),
		smoothstep(MapConst.IMG_H - MapConst.PAD_B, MapConst.IMG_H, img.y))
	return minf(1.0, Vector2(ex, ey).length())


#Image px of the unbent point at height y whose bent point the ray o + d * t meets first; null when none.
static func ray_hit(o: Vector3, d: Vector3, y: float) -> Variant:
	return ray_hit_about(o, d, y, center)


#ray_hit with the bend centred on world xz c in place of center.
static func ray_hit_about(o: Vector3, d: Vector3, y: float, c: Vector2) -> Variant:
	var t: float = _quad_t(o, d, y, c, k)
	if k == 0.0:
		return null if t <= 0.0 or not is_finite(t) else MapSpace.world_to_img(o + d * t)
	var s1: float = maxf(1.0 + 2.0 * k * (y - MapConst.CURVE_REF_Y), 1e-3)
	t = _quad_t(o, d, y, c, k / s1)
	if t <= 0.0 or not is_finite(t):
		return null
	var t0: float = t
	var f0: float = unbend_about(o + d * t0, c).y - y
	var t1: float = t0 * 1.001 + 0.01
	var f1: float = unbend_about(o + d * t1, c).y - y
	for _i: int in RAY_REFINE:
		if absf(f1) < 1e-4 or f1 == f0:
			break
		var t2: float = t1 - f1 * (t1 - t0) / (f1 - f0)
		t0 = t1
		f0 = f1
		t1 = t2
		f1 = unbend_about(o + d * t1, c).y - y
	if t1 <= 0.0 or not is_finite(t1):
		return null
	var u: Vector3 = unbend_about(o + d * t1, c)
	return MapSpace.world_to_img(Vector3(u.x, y, u.z))


#First t > 0 where the ray meets the parabola y - kk |xz - c|^2; -1 when it never does.
static func _quad_t(o: Vector3, d: Vector3, y: float, c: Vector2, kk: float) -> float:
	var a: Vector2 = Vector2(o.x, o.z) - c
	var b: Vector2 = Vector2(d.x, d.z)
	var qa: float = b.length_squared() * kk
	var qb: float = 2.0 * kk * a.dot(b) + d.y
	var qc: float = a.length_squared() * kk + o.y - y
	var t: float = -1.0
	if qa < 1e-9:
		if absf(qb) > 1e-12:
			t = -qc / qb
	else:
		var disc: float = qb * qb - 4.0 * qa * qc
		if disc < 0.0:
			return -1.0
		var q: float = -0.5 * (qb + signf(qb) * sqrt(disc)) if qb != 0.0 else sqrt(-qa * qc)
		var t1: float = q / qa
		var t2: float = qc / q if q != 0.0 else -1.0
		t = minf(t1, t2) if t1 > 0.0 and t2 > 0.0 else maxf(t1, t2)
	return t


#Viewport px of the bent world point w, or null when it lies behind the camera.
static func screen_point(cam: Camera3D, w: Vector3) -> Variant:
	var p: Vector3 = bend(w)
	if cam.is_position_behind(p):
		return null
	return cam.unproject_position(p)
