@tool
class_name FlightProfile extends RefCounted
#Height profile of a flight over a height grid: clear of the ground, slope limited, eased, landing at stops.
#The grid holds one code per cell; a 256-entry table maps a code to its ground height. Heights grow upward.
#Constraint priority: floor and slope first, then the stop height, then the target.
#Floor proof: every easing tap lies within ease / 2 of its sample and the look-ahead max covers look on each side,
#so with ease <= 2 x look the eased value never drops under the floor of its own sample.


class Rules extends RefCounted:
	var clear: float
	var skew: float
	var floor_clear: float
	var radius: float
	var step: float
	var slope: float
	var look: float
	var ease: float
	var stop_ease: float
	var cap: float


const FLAG_SLOPE := 1
const FLAG_CLIPPED := 2
const FLAG_RAISED := 4
const FLAG_LOW := 8
const EPS := 1e-3
const GUARD := 256


static func samples(pts: PackedVector2Array, step: float) -> PackedVector2Array:
	var cum: PackedFloat64Array = _cum(pts)
	var length: float = cum[cum.size() - 1] if cum.size() > 0 else 0.0
	var out := PackedVector2Array()
	if pts.is_empty():
		return out
	if length <= 0.0:
		out.append(pts[0])
		return out
	var n: int = ceili(length / step) + 1
	for k in n:
		out.append(_point_at(pts, cum, float(k) * length / float(n - 1)))
	return out


#x = mean and y = highest lut value over the cells whose centre lies within radius of center; off-grid cells read code 0.
static func disc(center: Vector2, grid: PackedByteArray, width: int, cell: float, lut: PackedFloat32Array,
		radius: float) -> Vector2:
	var total: float = 0.0
	var top: float = -INF
	var count: int = 0
	var size: int = grid.size()
	var r2: float = radius * radius
	for by in range(floori((center.y - radius) / cell), floori((center.y + radius) / cell) + 1):
		var cy: float = (float(by) + 0.5) * cell - center.y
		for bx in range(floori((center.x - radius) / cell), floori((center.x + radius) / cell) + 1):
			var cx: float = (float(bx) + 0.5) * cell - center.x
			if cx * cx + cy * cy > r2:
				continue
			var code: int = 0
			if bx >= 0 and by >= 0 and bx < width:
				var i: int = by * width + bx
				if i < size:
					code = grid[i]
			var y: float = lut[code]
			total += y
			top = maxf(top, y)
			count += 1
	if count == 0:
		var y0: float = lut[0]
		return Vector2(y0, y0)
	return Vector2(total / float(count), top)


#ground: (mean, top) per sample; stops: (px along the path, top at the stop point) sorted by px.
static func plan(ground: PackedVector2Array, length: float, stops: PackedVector2Array, rules: Rules,
		closed: bool) -> Dictionary:
	var n: int = ground.size()
	var t := PackedFloat32Array()
	var f := PackedFloat32Array()
	t.resize(n)
	f.resize(n)
	for k in n:
		t[k] = ground[k].x + rules.skew * (ground[k].y - ground[k].x) + rules.clear
		f[k] = ground[k].y + rules.floor_clear
		assert(rules.cap >= f[k], "FlightProfile cap under the floor")
	assert(rules.ease <= 2.0 * rules.look, "FlightProfile ease wider than twice the look-ahead")
	var rows := PackedVector4Array()
	var stop_h := PackedFloat32Array()
	if n <= 1 or length <= 0.0:
		var one := PackedFloat32Array()
		if n > 0:
			one.append(minf(maxf(t[0], f[0]), rules.cap))
		for st in stops:
			var top0: float = st.y if n == 0 else maxf(st.y, ground[0].y)
			rows.append(Vector4.ZERO)
			stop_h.append(minf(top0 + rules.floor_clear, rules.cap))
		return {"alt": one, "stops": rows, "stop_h": stop_h}
	var d: float = length / float(n - 1)
	var q: float = rules.slope * d
	var v := PackedFloat32Array()
	v.resize(n)
	for k in n:
		v[k] = maxf(t[k], f[k])
	var a_n: int = floori(rules.look / d)
	var c := PackedFloat32Array()
	c.resize(n)
	for k in n:
		var m: float = v[k]
		for j in range(maxi(0, k - a_n), mini(n - 1, k + a_n) + 1):
			m = maxf(m, v[j])
		c[k] = m
	var u: PackedFloat32Array = _limit(c, q)
	var e: PackedFloat32Array = _ease(u, floori(rules.ease / (2.0 * d)))
	var p: PackedFloat32Array = e.duplicate()
	var pad_p: float = d
	var sc: int = stops.size()
	for m in sc:
		var top: float = stops[m].y
		for k in _pad(stops[m].x, d, n):
			top = maxf(top, ground[k].y)
		stop_h.append(minf(top + rules.floor_clear, rules.cap))
	if closed and sc >= 2:
		var hj: float = maxf(stop_h[0], stop_h[sc - 1])
		stop_h[0] = hj
		stop_h[sc - 1] = hj
	#Side arrays hold the approach of stop m at index m and its departure at sc + m.
	var side_d := PackedFloat32Array()
	var side_a := PackedFloat32Array()
	var side_lim := PackedFloat32Array()
	var side_clip := PackedByteArray()
	var flags := PackedInt32Array()
	flags.resize(sc)
	side_d.resize(2 * sc)
	side_a.resize(2 * sc)
	side_lim.resize(2 * sc)
	side_clip.resize(2 * sc)
	for m in sc:
		var s_m: float = stops[m].x
		var h: float = stop_h[m]
		for si in 2:
			var side: float = -1.0 if si == 0 else 1.0
			var lim: float
			if si == 0:
				lim = (s_m - stops[m - 1].x) * 0.5 if m > 0 else s_m
			else:
				lim = (stops[m + 1].x - s_m) * 0.5 if m < sc - 1 else length - s_m
			side_lim[si * sc + m] = lim
			if lim <= pad_p:
				continue
			var dd: float = rules.stop_ease
			var clipped: bool = false
			for _g in GUARD:
				var a: float = value_at(e, length, s_m + side * dd)
				#A smoothstep over D - P peaks at slope 1.5 x gap / (D - P), so the window stretches until that meets slope.
				var need: float = maxf(rules.stop_ease, pad_p + 1.5 * absf(a - h) / rules.slope)
				if need > lim:
					clipped = true
					break
				if need <= dd + EPS:
					break
				dd = need
			if clipped:
				side_clip[si * sc + m] = 1
			else:
				side_d[si * sc + m] = dd
				side_a[si * sc + m] = value_at(e, length, s_m + side * dd)
				if dd > rules.stop_ease + EPS:
					flags[m] |= FLAG_SLOPE
	for m in sc:
		for si in 2:
			if side_clip[si * sc + m] == 0:
				continue
			flags[m] |= FLAG_CLIPPED
			var o: int = m - 1 if si == 0 else m + 1
			if o < 0 or o >= sc:
				var lim_e: float = side_lim[si * sc + m]
				var r_e: float = (lim_e - pad_p) * rules.slope / 1.5
				var end_s: float = 0.0 if si == 0 else length
				side_d[si * sc + m] = lim_e
				side_a[si * sc + m] = clampf(value_at(e, length, end_s), stop_h[m] - r_e, stop_h[m] + r_e)
				continue
			var half: float = absf(stops[o].x - stops[m].x) * 0.5
			var r: float = (half - pad_p) * rules.slope / 1.5
			var hm: float = stop_h[m]
			var hn: float = stop_h[o]
			var lo: float = maxf(hm, hn) - r
			var hi: float = minf(hm, hn) + r
			var mid: float = value_at(e, length, (stops[o].x + stops[m].x) * 0.5)
			var a_star: float = clampf(mid, lo, hi) if lo <= hi else (hm + hn) * 0.5
			var so: int = 1 - si
			side_d[si * sc + m] = half
			side_a[si * sc + m] = a_star
			side_d[so * sc + o] = half
			side_a[so * sc + o] = a_star
			if side_clip[so * sc + o] == 0:
				flags[o] |= FLAG_CLIPPED
				side_clip[so * sc + o] = 1
	for m in sc:
		var s_m: float = stops[m].x
		var h: float = stop_h[m]
		for si in 2:
			var dd: float = side_d[si * sc + m]
			if dd <= pad_p:
				continue
			var side: float = -1.0 if si == 0 else 1.0
			var a: float = side_a[si * sc + m]
			var near: float = s_m + side * pad_p
			var far: float = s_m + side * dd
			var k0: int = clampi(floori(minf(near, far) / d) - 1, 0, n - 1)
			var k1: int = clampi(ceili(maxf(near, far) / d) + 1, 0, n - 1)
			for k in range(k0, k1 + 1):
				var off: float = side * (float(k) * d - s_m)
				if off > pad_p and off <= dd:
					p[k] = h + (a - h) * smoothstep(0.0, 1.0, (off - pad_p) / (dd - pad_p))
	var pad_v := PackedFloat32Array()
	pad_v.resize(n)
	pad_v.fill(-INF)
	for m in sc:
		for k in _pad(stops[m].x, d, n):
			pad_v[k] = maxf(pad_v[k], stop_h[m])
	for k in n:
		if pad_v[k] > -INF:
			p[k] = pad_v[k]
	for k in n:
		p[k] = maxf(p[k], f[k])
	p = _limit(p, q)
	if closed:
		var j: float = maxf(p[0], p[n - 1])
		p[0] = j
		p[n - 1] = j
		p = _limit(p, q)
	for k in n:
		p[k] = minf(p[k], rules.cap)
	for m in sc:
		var z: float = value_at(p, length, stops[m].x) - stop_h[m]
		if z > 0.01:
			flags[m] |= FLAG_RAISED
		elif z < -0.01:
			flags[m] |= FLAG_LOW
		rows.append(Vector4(side_d[m], side_d[sc + m], z, float(flags[m])))
	return {"alt": p, "stops": rows, "stop_h": stop_h}


#Samples the polyline every rules.step px at most, reads a disc per sample and per stop point, then plans the flight.
static func profile(pts: PackedVector2Array, stops_px: PackedFloat32Array, grid: PackedByteArray, width: int,
		cell: float, lut: PackedFloat32Array, rules: Rules, closed: bool) -> Dictionary:
	var cum: PackedFloat64Array = _cum(pts)
	var length: float = cum[cum.size() - 1] if cum.size() > 0 else 0.0
	var ground := PackedVector2Array()
	for s in samples(pts, rules.step):
		ground.append(disc(s, grid, width, cell, lut, rules.radius))
	var stops := PackedVector2Array()
	var stop_ground := PackedVector2Array()
	for px in stops_px:
		var g := Vector2(lut[0], lut[0])
		if not pts.is_empty():
			g = disc(_point_at(pts, cum, px), grid, width, cell, lut, rules.radius)
		stop_ground.append(g)
		stops.append(Vector2(px, g.y))
	var out: Dictionary = plan(ground, length, stops, rules, closed)
	out["ground"] = ground
	out["stop_ground"] = stop_ground
	return out


#Profile value at path distance s of a path of the given length; only s / length is used.
static func value_at(alt: PackedFloat32Array, length: float, s: float) -> float:
	if alt.is_empty():
		return NAN
	if alt.size() == 1 or length <= 0.0:
		return alt[0]
	var u: float = clampf(s / length, 0.0, 1.0) * float(alt.size() - 1)
	var i: int = mini(floori(u), alt.size() - 2)
	return lerpf(alt[i], alt[i + 1], u - float(i))


static func _cum(pts: PackedVector2Array) -> PackedFloat64Array:
	var cum := PackedFloat64Array()
	var acc: float = 0.0
	for i in pts.size():
		if i > 0:
			acc += pts[i - 1].distance_to(pts[i])
		cum.append(acc)
	return cum


static func _point_at(pts: PackedVector2Array, cum: PackedFloat64Array, s: float) -> Vector2:
	var last: int = pts.size() - 1
	if last <= 0 or s <= 0.0:
		return pts[0]
	if s >= cum[last]:
		return pts[last]
	var i: int = clampi(cum.bsearch(s, true), 1, last)
	var seg: float = cum[i] - cum[i - 1]
	var w: float = (s - cum[i - 1]) / seg if seg > 0.0 else 0.0
	return pts[i - 1].lerp(pts[i], w)


#Two-pass limiter that only raises: the result is >= x and changes by at most q between neighbours.
static func _limit(x: PackedFloat32Array, q: float) -> PackedFloat32Array:
	var u: PackedFloat32Array = x.duplicate()
	for k in range(1, u.size()):
		u[k] = maxf(u[k], u[k - 1] - q)
	for k in range(u.size() - 2, -1, -1):
		u[k] = maxf(u[k], u[k + 1] - q)
	return u


#Weighted mean over |i| <= h with weights 1 - (i / (h + 1))^2, the discrete smoothstep derivative.
static func _ease(u: PackedFloat32Array, h: int) -> PackedFloat32Array:
	if h <= 0:
		return u.duplicate()
	var w := PackedFloat32Array()
	var sum: float = 0.0
	for i in range(-h, h + 1):
		var r: float = float(i) / float(h + 1)
		w.append(1.0 - r * r)
		sum += 1.0 - r * r
	var n: int = u.size()
	var e := PackedFloat32Array()
	e.resize(n)
	for k in n:
		var acc: float = 0.0
		for i in range(-h, h + 1):
			acc += w[i + h] * u[clampi(k + i, 0, n - 1)]
		e[k] = acc / sum
	return e


#Samples within one spacing of path distance s (with both neighbours when s sits on a sample).
static func _pad(s: float, d: float, n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in range(maxi(0, floori(s / d) - 1), mini(n - 1, ceili(s / d) + 1) + 1):
		if absf(float(k) * d - s) <= d + EPS:
			out.append(k)
	return out
