@tool
class_name RouteShapeOps extends RefCounted

const KINK_W: int = 6

static func resample(p: PackedVector2Array, step: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([p[0]])
	var carry: float = step
	for k: int in range(1, p.size()):
		var seg: float = p[k - 1].distance_to(p[k])
		var s: float = carry
		while s <= seg:
			out.append(p[k - 1].lerp(p[k], s / seg))
			s += step
		carry = s - seg
	if p[p.size() - 1].distance_to(out[out.size() - 1]) > 0.3:
		out.append(p[p.size() - 1])
	out[out.size() - 1] = p[p.size() - 1]
	return out

#1 px resample, then box smooth; a point moves only onto an open cell of its own level.
static func smooth(raw: PackedVector2Array, g: Dictionary) -> PackedVector2Array:
	var p: PackedVector2Array = resample(raw, 1.0)
	var e0: PackedByteArray = PackedByteArray()
	for pt: Vector2 in p:
		e0.append(1 if RouteShape.is_edge(g, RouteShape.cell_of(pt)) else 0)
	for _pass: int in RouteShape.SMOOTH_PASSES:
		var sx: PackedFloat64Array = PackedFloat64Array([0.0])
		var sz: PackedFloat64Array = PackedFloat64Array([0.0])
		for pt: Vector2 in p:
			sx.append(sx[sx.size() - 1] + pt.x)
			sz.append(sz[sz.size() - 1] + pt.y)
		var q: PackedVector2Array = p.duplicate()
		for i: int in range(1, p.size() - 1):
			var r: int = mini(RouteShape.SMOOTH_R, mini(i, p.size() - 1 - i))
			var m: Vector2 = Vector2(sx[i + r + 1] - sx[i - r], sz[i + r + 1] - sz[i - r]) / float(2 * r + 1)
			if RouteShape.ok_at(g, m, RouteShape.level_at(g, p[i]), e0[i] == 1):
				q[i] = m
		p = q
	return p

#Drops a point that steps back, stands still or sits off the chord of its +-3 neighbours.
static func despike(line: PackedVector2Array) -> PackedVector2Array:
	return _drop_passes(line, RouteShape.DESPIKE_PASSES, 1, func(l: PackedVector2Array, i: int) -> bool:
		var a: Vector2 = l[i] - l[i - 1]
		var b: Vector2 = l[i + 1] - l[i]
		var mid: Vector2 = (l[maxi(0, i - 3)] + l[mini(l.size() - 1, i + 3)]) / 2.0
		return a.dot(b) < 0.0 or absf(a.x) + absf(a.y) < 0.05 or l[i].distance_to(mid) > RouteShape.DESPIKE_PX)

#Up to passes sweeps from start dropping line[i] when test(line, i) holds and its neighbours stay within 3 px.
static func _drop_passes(line: PackedVector2Array, passes: int, start: int, test: Callable) -> PackedVector2Array:
	for _pass: int in passes:
		var n0: int = line.size()
		var i: int = start
		while i < line.size() - start:
			if test.call(line, i) and line[i + 1].distance_to(line[i - 1]) <= 3.0:
				line.remove_at(i)
			else:
				i += 1
		if line.size() == n0:
			break
	return line

static func kink(line: PackedVector2Array, i: int) -> float:
	var a: Vector2 = line[i] - line[i - KINK_W]
	var b: Vector2 = line[i + KINK_W] - line[i]
	return absf(atan2(a.cross(b), a.dot(b)))

#The sharpest point of each corner is replaced by a chord or a curve when every new px is walkable.
static func unkink(line: PackedVector2Array, g: Dictionary) -> PackedVector2Array:
	var th: float = deg_to_rad(RouteShape.KINK_DEG)
	for _pass: int in RouteShape.UNKINK_PASSES:
		var any: bool = false
		var i: int = KINK_W
		while i < line.size() - KINK_W:
			if kink(line, i) <= th:
				i += 1
				continue
			var m: int = i
			for k: int in range(i + 1, mini(line.size() - KINK_W, i + 2 * KINK_W)):
				if kink(line, k) > kink(line, m):
					m = k
			var fix: Dictionary = try_fix(line, m, g)
			if fix.is_empty():
				i += KINK_W + 1
				continue
			var a: int = fix["a"]
			var rep: PackedVector2Array = fix["pts"]
			line = line.slice(0, a) + rep + line.slice(int(fix["b"]) + 1)
			any = true
			i = maxi(KINK_W, a + rep.size() - 1) + 1
		if not any:
			break
	return line

static func try_fix(line: PackedVector2Array, m: int, g: Dictionary) -> Dictionary:
	var lv: PackedByteArray = g["levels"]
	for r: int in range(RouteShape.UNKINK_R_MIN, RouteShape.UNKINK_R_MAX + 1, RouteShape.UNKINK_STEP):
		var a: int = maxi(0, m - r)
		var b: int = mini(line.size() - 1, m + r)
		if m - a < 3 or b - m < 3:
			break
		var own: Dictionary = {}
		var lo: int = 255
		var hi: int = 0
		for k: int in range(a, b + 1):
			var j: int = RouteShape.cell_of(line[k])
			own[j] = true
			if j >= 0:
				lo = mini(lo, lv[j])
				hi = maxi(hi, lv[j])
		var s: PackedVector2Array = PackedVector2Array([line[a], line[b]])
		if float(b - a) <= RouteShape.UNKINK_ARC_RATIO * line[a].distance_to(line[b]):
			s.clear()
			for q: int in 4 * r + 1:
				var u: float = float(q) / float(4 * r)
				s.append(line[a].lerp(line[m], u).lerp(line[m].lerp(line[b], u), u))
		var pts: PackedVector2Array = resample(s, 1.0)
		if fix_ok(pts, own, lo, hi, g):
			return {"a": a, "b": b, "pts": pts}
	return {}

static func fix_ok(pts: PackedVector2Array, own: Dictionary, lo: int, hi: int, g: Dictionary) -> bool:
	var lv: PackedByteArray = g["levels"]
	var deck: PackedByteArray = g["deck"]
	var prev: int = -1
	for p: Vector2 in pts:
		var j: int = RouteShape.cell_of(p)
		if j < 0 or not (RouteShape.is_open(g, j) or deck[j] == 1 or own.has(j)) or lv[j] < lo or lv[j] > hi:
			return false
		if prev >= 0 and absi(lv[j] - lv[prev]) > 1 and deck[j] == 0 and deck[prev] == 0:
			return false
		prev = j
	return pts.size() >= 2

static func fill(line: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = line.slice(0, 1)
	for q: int in range(1, line.size()):
		var m: int = ceili(line[q - 1].distance_to(line[q]) / RouteShape.GAP_PX)
		for s: int in range(1, m):
			out.append(line[q - 1].lerp(line[q], float(s) / float(m)))
		out.append(line[q])
	return out

#A point 2+ levels off its predecessor snaps to the nearest raw cell centre within LEDGE_PX.
static func ledge(line: PackedVector2Array, raw: PackedVector2Array, g: Dictionary) -> PackedVector2Array:
	for i: int in range(1, line.size()):
		var lp: int = RouteShape.level_at(g, line[i - 1])
		var skip: bool = RouteShape.is_deck(g, line[i]) or RouteShape.is_deck(g, line[i - 1])
		if skip or absi(RouteShape.level_at(g, line[i]) - lp) < 2:
			continue
		var best: int = -1
		var bd: float = RouteShape.LEDGE_PX
		for k: int in raw.size():
			if line[i].distance_to(raw[k]) < bd and absi(RouteShape.level_at(g, raw[k]) - lp) < 2:
				bd = line[i].distance_to(raw[k])
				best = k
		if best >= 0:
			line[i] = raw[best]
	return line

static func hooks(line: PackedVector2Array) -> PackedVector2Array:
	return _drop_passes(line, RouteShape.HOOK_PASSES, 2, func(l: PackedVector2Array, i: int) -> bool:
		var a: Vector2 = l[i] - l[i - 2]
		var b: Vector2 = l[i + 2] - l[i]
		return minf(a.length(), b.length()) < 0.001 or a.normalized().dot(b.normalized()) < RouteShape.HOOK_COS)

#Drops a line end that still touches water within TRIM_PX of a bridge end, at most TRIM_MAX points per end.
static func trim(line: PackedVector2Array, g: Dictionary) -> PackedVector2Array:
	var ends: PackedVector2Array = g["bends"]
	for at_end: bool in [false, true]:
		for _step: int in RouteShape.TRIM_MAX:
			if line.size() <= 12: break
			var k: int = line.size() - 1 if at_end else 0
			var near: bool = false
			for b: Vector2 in ends:
				near = near or line[k].distance_to(b) < RouteShape.TRIM_PX
			if not near or not wet(g, line[k]):
				break
			line.remove_at(k)
	return line

static func wet(g: Dictionary, p: Vector2) -> bool:
	var j: int = RouteShape.cell_of(p)
	if j < 0:
		return false
	var x: int = j % RouteShape.RW
	var z: int = RouteShape.row_of(j)
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var n: int = clampi(z + dz, 0, RouteShape.RH - 1) * RouteShape.RW + clampi(x + dx, 0, RouteShape.RW - 1)
			if (g["river"] as PackedByteArray)[n] != 0 or (g["codes"] as PackedByteArray)[n] < MapConst.LEVEL_SHORE:
				return true
	return false
