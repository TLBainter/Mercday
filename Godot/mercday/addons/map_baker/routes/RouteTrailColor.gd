@tool
class_name RouteTrailColor extends RefCounted

#Trail palette slot keys, slot colours and the per-block slot choice (R4 R5-R7, MC:257-258 and 287-305, D41-D43).

const BLUR_R: int = 3
const BAYER: int = 4
const BAY: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
const VARIANTS: PackedStringArray = ["base", "bright", "rut"]
const PUDDLE_KEY := "trail:puddle"
const PUDDLE_RGB: Vector3 = Vector3(92.0, 112.0, 124.0)
const PUDDLE_MIX: float = 0.55
const BRIGHT_MUL: float = 1.12
const MIN_CONTRAST: float = 20.0
const RUT_BROKEN_H: float = 0.2
const PUDDLE_H: float = 0.975
const BRIGHT_H: float = 0.06
const DARK_H: float = 0.11
#MC trail record per group 0-6: surface colour (zero when derived from the land colour), a, ar, rd, wet.
const T_REC: Array[Vector3] = [Vector3(134, 104, 70), Vector3(160, 128, 84), Vector3.ZERO, Vector3.ZERO,
	Vector3(184, 182, 180), Vector3.ZERO, Vector3(70, 58, 54)]
const REC_A: Array[float] = [0.86, 0.84, 1.0, 1.0, 0.85, 1.0, 0.8]
const REC_AR: Array[float] = [0.96, 0.94, 1.0, 1.0, 0.92, 1.0, 0.85]
const REC_RD: Array[float] = [0.8, 0.8, 0.86, 0.8, 0.8, 0.76, 0.8]
const REC_WET: Array[bool] = [true, false, false, false, true, true, false]


static func keys() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for g: int in RouteLand.GROUPS:
		for v: String in VARIANTS:
			out.append("trail:%d:%s" % [g, v])
	out.append(PUDDLE_KEY)
	return out


#Slot colours in keys() order from the palette json classes and the class names by id.
static func slot_colors(land_table: Array, class_names: PackedStringArray) -> Array[Color]:
	var ids: PackedByteArray = PackedByteArray(range(class_names.size()).map(func(i: int) -> int: return i * 4 + 1))
	var of_id: PackedByteArray = RouteLand.groups(ids, class_names)
	var sums: Array[Vector3] = []
	sums.resize(RouteLand.GROUPS)
	var counts: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0])
	for c: Variant in land_table:
		var id: int = int((c as Dictionary).get("id", -1))
		if id < 0 or id >= of_id.size() or of_id[id] == RouteLand.NO_GROUP:
			continue
		var col: Color = Color(String((c as Dictionary).get("base", "#808080")))
		sums[of_id[id]] += Vector3(col.r8, col.g8, col.b8)
		counts[of_id[id]] += 1
	var out: Array[Color] = []
	var wet: Vector3 = Vector3.ZERO
	for g: int in RouteLand.GROUPS:
		var land: Vector3 = sums[g] / float(counts[g]) if counts[g] > 0 else Vector3(128.0, 128.0, 128.0)
		var tone: Vector3 = _surface(g, land)
		var base: Vector3 = land.lerp(tone, REC_A[g])
		var rut: Vector3 = land.lerp(tone, REC_AR[g]) * REC_RD[g]
		for v: Vector3 in [base, base * BRIGHT_MUL, rut]:
			out.append(_rgb(v))
		wet += rut if REC_WET[g] else Vector3.ZERO
	out.append(_rgb((wet / float(REC_WET.count(true))).lerp(PUDDLE_RGB, PUDDLE_MIX)))
	return out


#Recolours the trail blocks of idx in place and returns their count; grass and cells with kept != 0 keep their index.
static func apply(idx: PackedByteArray, trail: PackedByteArray, groups: PackedByteArray, slots: Dictionary,
		width: int = MapConst.BLOCKS_X, kept: PackedByteArray = PackedByteArray()) -> int:
	if groups.size() != trail.size():
		return 0
	var rgb: Dictionary = {}
	for hx: Variant in slots.get("hex", {}):
		var c: Color = Color(String(hx))
		rgb[int(slots["hex"][hx])] = Vector3(c.r8, c.g8, c.b8)
	var own: PackedByteArray = PackedByteArray()
	own.resize(trail.size())
	var cells: PackedInt32Array = PackedInt32Array()
	for j: int in trail.size():
		if trail[j] == RoutePaint.NONE or trail[j] == RoutePaint.GRASS or (not kept.is_empty() and kept[j] != 0):
			continue
		var g: int = 6 if trail[j] >= RoutePaint.DDIRT else (int(groups[j]) if groups[j] != RouteLand.NO_GROUP else 0)
		own[j] = g + 1
		cells.append(j)
	var votes: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0])
	var done: int = 0
	for j: int in cells:
		var cx: int = j % width
		var cy: int = j / width
		var dark: bool = trail[j] >= RoutePaint.DDIRT
		votes.fill(0)
		for y: int in range(maxi(cy - BLUR_R, 0), mini(cy + BLUR_R + 1, trail.size() / width)):
			for x: int in range(maxi(cx - BLUR_R, 0), mini(cx + BLUR_R + 1, width)):
				var k: int = y * width + x
				if own[k] != 0 and (trail[k] >= RoutePaint.DDIRT) == dark:
					votes[own[k] - 1] += 1
		var g: int = own[j] - 1
		if BAY[(cy & (BAYER - 1)) * BAYER + (cx & (BAYER - 1))] >= 8:
			for v: int in RouteLand.GROUPS:
				g = v if votes[v] > votes[g] else g
		var slot: int = int(slots.get(_key(g, trail[j], RouteHash.hh(cx, cy), rgb.get(int(idx[j]), Vector3.INF)), -1))
		if slot >= 0:
			idx[j] = slot
			done += 1
	return done


static func _key(g: int, code: int, h: float, land: Vector3 = Vector3.INF) -> String:
	var variant: String = "base"
	if code == RoutePaint.RUT or code == RoutePaint.DRUT:
		if h > PUDDLE_H and REC_WET[g]:
			return PUDDLE_KEY
		variant = "rut" if h >= RUT_BROKEN_H else "base"
	elif code == RoutePaint.STONE or h < BRIGHT_H:
		var lit: Color = _rgb(land.lerp(_surface(g, land), REC_A[g]) * BRIGHT_MUL) if land.is_finite() else Color.BLACK
		variant = "base" if land.is_finite() and Vector3(lit.r8, lit.g8, lit.b8).distance_to(land) < MIN_CONTRAST else "bright"
	elif h < DARK_H:
		variant = "rut"
	return "trail:%d:%s" % [g, variant]


static func mark_carve(lv: PackedByteArray, trail: PackedByteArray, width: int, rect: Rect2i, pad: int) -> void:
	var pw: int = rect.size.x + 2 * pad
	for i: int in lv.size():
		var x: int = rect.position.x - pad + i % pw
		var j: int = (rect.position.y - pad + i / pw) * width + x
		if x >= 0 and x < width and j >= 0 and j < trail.size() and trail[j] != 0 and lv[i] >= MapConst.LEVEL_SHORE:
			lv[i] |= MapConst.TRAIL_BIT if lv[i] < MapConst.POND_BIT else 0


static func _surface(g: int, land: Vector3) -> Vector3:
	if g == 2:
		return Vector3(land.x * 0.84 + 10.0, land.y * 0.8 + 6.0, land.z * 0.74)
	if g == 3:
		return Vector3(land.x * 0.5 + 84.0, land.y * 0.5 + 79.0, land.z * 0.5 + 70.0)
	if g == 5:
		return Vector3(land.x * 0.82, land.y * 0.8, land.z * 0.78)
	return T_REC[g]


static func _rgb(v: Vector3) -> Color:
	return Color8(clampi(roundi(v.x), 0, 255), clampi(roundi(v.y), 0, 255), clampi(roundi(v.z), 0, 255))
