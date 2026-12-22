class_name MapFormation extends RefCounted
#A file of count markers along a polyline: the first at arc length lead, each next one spacing_px further back,
#held at the polyline start. Heading of each marker is the chord from the point spacing_px behind it.


#Vector3(x, y, heading) per marker, lead first; cum is the cumulative px of pts (same size).
static func place(pts: PackedVector2Array, cum: PackedFloat32Array, lead: float, count: int,
		spacing_px: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if pts.is_empty() or count <= 0:
		return out
	if pts.size() < 2 or cum.size() != pts.size():
		for i: int in count:
			out.append(Vector3(pts[0].x, pts[0].y, 0.0))
		return out
	var lag: float = maxf(spacing_px, 0.5)
	for i: int in count:
		var s: float = maxf(lead - spacing_px * float(i), 0.0)
		var p: Vector3 = point_at(pts, cum, s)
		var b: Vector3 = point_at(pts, cum, maxf(s - lag, 0.0))
		var d: Vector2 = Vector2(p.x - b.x, p.y - b.y)
		out.append(Vector3(p.x, p.y, d.angle() if d.length() >= 0.01 else p.z))
	return out


#Vector3(x, y, segment heading) at arc length s, clamped to the polyline.
static func point_at(pts: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Vector3:
	var goal: float = clampf(s, 0.0, cum[cum.size() - 1])
	var j: int = clampi(cum.bsearch(goal, true), 1, pts.size() - 1)
	var span: float = cum[j] - cum[j - 1]
	var g: float = clampf((goal - cum[j - 1]) / span, 0.0, 1.0) if span > 0.0 else 1.0
	var p: Vector2 = pts[j - 1].lerp(pts[j], g)
	var t: Vector2 = pts[j] - pts[j - 1]
	return Vector3(p.x, p.y, atan2(t.y, t.x))
