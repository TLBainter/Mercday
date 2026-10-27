@tool
class_name PixelKitTruss extends RefCounted

#Truss panels and piers of one rail span, plus the box and shade helpers PixelKitRail shares.

const OFF: float = 5.05
const TRUSS_H: float = 14.6
const LIFT: float = 0.3
const BED_H: float = 1.0
const PIER_HALF_ALONG: float = 0.9
const PIER_HALF_ACROSS: float = 3.0
const PIER: Color = Color("#7a4126")
const R_END: Rect2i = Rect2i(106, 0, 8, 7)
const R_MID: Rect2i = Rect2i(93, 0, 12, 7)
const TEXEL_PX: float = 1.2


#clip = (c0, c1) in line sample units: the panels keep the whole-span layout and UVs; only the part inside is emitted.
#A pier goes to the clip holding its s (c0 <= s < c1, or s <= c1 at the span end).
static func add_span(b: PixelMeshBuilder, span: Dictionary, line: Dictionary, clip: Vector2) -> void:
	var pts: PackedFloat32Array = PackedFloat32Array(line["pts"])
	var ys: PackedFloat32Array = PackedFloat32Array(line["y"])
	var a0: float = float(span["i0"])
	var a1: float = a0 + float(span["len"])
	var nm: int = int(span["n_mid"])
	var ew: float = R_END.size.x * TEXEL_PX if nm > 0 else float(span["len"]) / 2.0
	var mw: float = (float(span["len"]) - 2.0 * R_END.size.x * TEXEL_PX) / float(nm) if nm > 0 else 0.0
	_panel(b, pts, ys, a0, a0 + ew, R_END, false, clip)
	for k: int in nm:
		_panel(b, pts, ys, a0 + ew + k * mw, a0 + ew + (k + 1) * mw, R_MID, false, clip)
	_panel(b, pts, ys, a1 - ew, a1, R_END, true, clip)
	for pr: Dictionary in span["piers"]:
		var s: float = float(pr["s"])
		if s < clip.x or s > clip.y or (s == clip.y and clip.y < a1):
			continue
		var f: Vector4 = frame_at(pts, s)
		box(b, float(pr["x"]), float(pr["z"]), Vector2(f.w, -f.z), PIER_HALF_ALONG, Vector2(f.z, f.w), PIER_HALF_ACROSS,
			float(pr["bottom"]), float(pr["top"]), PIER, PIER)


static func owner_chunk(span: Dictionary, line: Dictionary) -> Vector2i:
	var pts: PackedFloat32Array = PackedFloat32Array(line["pts"])
	var f: Vector4 = frame_at(pts, float(span["i0"]) + float(span["len"]) / 2.0)
	return Vector2i(floori(f.x / MapConst.CHUNK_PX), floori(f.y / MapConst.CHUNK_PX))


#Point and unit normal (x, z, nx, nz) at sample i from the samples i - r and i + r, clipped to the line.
static func frame(pts: PackedFloat32Array, i: int, r: int) -> Vector4:
	var n: int = pts.size() >> 1
	var lo: int = maxi(0, i - r)
	var hi: int = mini(n - 1, i + r)
	var dx: float = pts[2 * hi] - pts[2 * lo]
	var dz: float = pts[2 * hi + 1] - pts[2 * lo + 1]
	var dist: float = sqrt(dx * dx + dz * dz)
	if dist == 0.0:
		dist = 1.0
	return Vector4(pts[2 * i], pts[2 * i + 1], -dz / dist, dx / dist)


static func frame_at(pts: PackedFloat32Array, a: float) -> Vector4:
	var k: int = clampi(floori(a), 0, (pts.size() >> 1) - 2)
	return frame(pts, k, 2).lerp(frame(pts, k + 1, 2), a - k)


static func shade(nx: float, nz: float) -> float:
	return nz * nz * (0.62 if nz > 0.0 else 0.45) + nx * nx * (0.5 if nx > 0.0 else 0.78)


static func mul(c: Color, f: float) -> Color:
	return Color(minf(1.0, c.r * f), minf(1.0, c.g * f), minf(1.0, c.b * f), 1.0)


#One quad; an empty rect draws the atlas white at the tint.
static func face(b: PixelMeshBuilder, p: Array[Vector3], rect: Rect2i, tint: Color, wq: float = 1.0, hq: float = 1.0,
		uv0: Vector2 = Vector2.ZERO) -> void:
	if rect.size == Vector2i.ZERO:
		b.emit_quad(p, 0, b.rect_for({}), tint, 1.0, 1.0)
	else:
		b.emit_quad(p, 0, rect, tint, wq, hq, uv0)


#Five-face box in image px (no bottom): u along with half hu, v across with half hv, y0 to y1 world; rects texture it.
static func box(b: PixelMeshBuilder, cx: float, cz: float, u: Vector2, hu: float, v: Vector2, hv: float, y0: float,
		y1: float, top: Color, side: Color, rt: Rect2i = Rect2i(), rs: Rect2i = Rect2i()) -> void:
	var c: Array[Vector2] = []
	for su: int in [-1, 1]:
		for sv: int in [-1, 1]:
			c.append(Vector2(cx, cz) + u * (su * hu) + v * (sv * hv))
	face(b, PixelPrim.quad4(_w(c[0], y1), _w(c[1], y1), _w(c[2], y1), _w(c[3], y1)), rt, top, rt.size.x, rt.size.y)
	for e: Array in [[c[0], c[1], -u], [c[2], c[3], u], [c[0], c[2], -v], [c[1], c[3], v]]:
		var sh: float = shade((e[2] as Vector2).x, (e[2] as Vector2).y)
		var tint: Color = mul(Color.WHITE if rs.size != Vector2i.ZERO else side, sh)
		face(b, PixelPrim.quad4(_w(e[0], y1), _w(e[0], y0), _w(e[1], y1), _w(e[1], y0)), rs, tint, rs.size.x, rs.size.y)


static func _w(p: Vector2, y: float) -> Vector3:
	return MapSpace.img_to_world(p, y)


static func _at(pts: PackedFloat32Array, ys: PackedFloat32Array, a: float, across: float) -> Vector3:
	var k: int = clampi(floori(a), 0, (pts.size() >> 1) - 2)
	var f: Vector4 = frame_at(pts, a)
	var y: float = lerpf(ys[k], ys[k + 1], a - k) + BED_H
	return _w(Vector2(f.x + f.z * across, f.y + f.w * across), y)


static func _panel(b: PixelMeshBuilder, pts: PackedFloat32Array, ys: PackedFloat32Array, a0: float, a1: float, r: Rect2i,
		mirror: bool, clip: Vector2) -> void:
	var s0: float = maxf(a0, clip.x)
	var s1: float = minf(a1, clip.y)
	if a1 - a0 < 0.05 or s1 <= s0:
		return
	var st: PackedFloat32Array = PackedFloat32Array([s0])
	for k: int in range(floori(s0) + 1, ceili(s1)):
		if k > s0 and k < s1:
			st.append(float(k))
	st.append(s1)
	var w: float = float(r.size.x)
	for sg: int in [-1, 1]:
		for q: int in st.size() - 1:
			var ua: float = w * (st[q] - a0) / (a1 - a0)
			var ub: float = w * (st[q + 1] - a0) / (a1 - a0)
			if mirror:
				ua = w - ua
				ub = w - ub
			var pa: Vector3 = _at(pts, ys, st[q], sg * OFF)
			var pb: Vector3 = _at(pts, ys, st[q + 1], sg * OFF)
			var lo: Vector3 = Vector3(0.0, LIFT - TRUSS_H, 0.0)
			var hi: Vector3 = Vector3(0.0, LIFT, 0.0)
			b.emit_quad(PixelPrim.quad4(pa + hi, pa + lo, pb + hi, pb + lo), 0, r, Color.WHITE, ub - ua, float(r.size.y),
				Vector2(ua, 0.0))
