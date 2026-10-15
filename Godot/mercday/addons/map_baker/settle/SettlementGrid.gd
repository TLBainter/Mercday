@tool
class_name SettlementGrid extends RefCounted

#Shared half-res settlement grid (C2, MC:532-545): one cell per 2 px block, rect tests, fairness and snapshots.

const RW: int = 2848
const RH: int = 1480
const OCC_FREE := 0
const OCC_BLD := 1
const OCC_STREET := 2
const OCC_RES := 3
const LVL_MIN: int = MapConst.LEVEL_SHORE + 1
const NATION_MASK: int = 0x7F

var dry0: PackedByteArray = PackedByteArray()
var wet: PackedByteArray = PackedByteArray()
var nat: PackedByteArray = PackedByteArray()
var lvl: PackedByteArray = PackedByteArray()
var occ: PackedByteArray = PackedByteArray()
var paint: PackedByteArray = PackedByteArray()
var owner: PackedByteArray = PackedByteArray()
var rail: PackedByteArray = PackedByteArray()
var bridge: PackedByteArray = PackedByteArray()
#MC:496 EL.railGap: cells within 8 px of a rail_aligned point; JS dry = dry0 and not gap.
var gap: PackedByteArray = PackedByteArray()
#x, z, ux, uz per point from rail_aligned
var track: PackedFloat32Array = PackedFloat32Array()
var paint_codes: Array[Dictionary] = []
#settlement-sites.json "pals": {style: {"street": "#rrggbb", "plaza": "#rrggbb"}}
var pals: Dictionary = {}

#Null when block_level, block_nation, river_mask or rail_mask is missing.
static func from_ctx(ctx: MapBakeContext, with_forts: bool) -> SettlementGrid:
	var level: Image = ctx.get_image("block_level")
	var nation: Image = ctx.get_image("block_nation")
	var river: Image = ctx.get_image("river_mask")
	var rails: Image = ctx.get_image("rail_mask")
	if level == null or nation == null or river == null or rails == null:
		return null
	var fort: Image = ctx.get_image("fort_occ") if with_forts else null
	var g: SettlementGrid = from_images(level, nation, river, rails, ctx.get_image("mound_level"), fort)
	var lines: Variant = ctx.get_value("rail_aligned")
	if lines is Array:
		g.track = track_of(lines as Array)
		g.gap = rail_gap(lines as Array)
	var bo: Image = ctx.get_image("bridge_occ")
	if bo != null:
		g.bridge = bytes_of(bo)
	var ss: Variant = ctx.get_value("src/settlement-sites.json")
	if ss is Dictionary and (ss as Dictionary).get("pals") is Dictionary:
		g.pals = (ss as Dictionary)["pals"]
	return g

#mound and fort may be null.
static func from_images(level: Image, nation: Image, river: Image, rails: Image, mound: Image, fort: Image) -> SettlementGrid:
	var g: SettlementGrid = SettlementGrid.new()
	var lv: PackedByteArray = bytes_of(level)
	var rv: PackedByteArray = bytes_of(river)
	var mo: PackedByteArray = bytes_of(mound)
	g.nat = bytes_of(nation)
	g.rail = bytes_of(rails)
	g.occ = bytes_of(fort)
	g.lvl = lv.duplicate()
	g.dry0 = bytes_of(null)
	g.wet = bytes_of(null)
	g.paint = bytes_of(null)
	g.owner = bytes_of(null)
	for j: int in RW * RH:
		g.nat[j] = g.nat[j] & NATION_MASK
		g.dry0[j] = 1 if lv[j] >= MapConst.LEVEL_SHORE and rv[j] == 0 else 0
		g.wet[j] = 1 if lv[j] <= MapConst.LEVEL_WATER and rv[j] == 0 else 0
		if mo[j] > 0:
			g.lvl[j] = mo[j] - 1
	return g

#R8 bytes of RW x RH; a smaller image (test fixture) is copied into the top-left corner; null gives zeros.
static func bytes_of(img: Image) -> PackedByteArray:
	if img == null:
		var out: PackedByteArray = PackedByteArray()
		out.resize(RW * RH)
		return out
	var c: Image = img
	if img.get_format() != Image.FORMAT_R8:
		c = img.duplicate() as Image
		c.convert(Image.FORMAT_R8)
	if c.get_width() == RW and c.get_height() == RH:
		return c.get_data()
	var full: Image = Image.create_empty(RW, RH, false, Image.FORMAT_R8)
	full.blit_rect(c, Rect2i(Vector2i.ZERO, c.get_size()), Vector2i.ZERO)
	return full.get_data()

#Extractor railGap: every rail_aligned point offset by -8..8 px in 2 px steps, rounded, clamped to the grid.
static func rail_gap(lines: Array) -> PackedByteArray:
	var out: PackedByteArray = bytes_of(null)
	for line: Variant in lines:
		var p: Array = (line as Dictionary).get("pts", []) if line is Dictionary else []
		for i: int in p.size() >> 1:
			for oz: int in range(-8, 9, 2):
				for ox: int in range(-8, 9, 2):
					var x: int = clampi(int(MapRng.jround(float(p[i * 2]) + ox)) >> 1, 0, RW - 1)
					var z: int = clampi(int(MapRng.jround(float(p[i * 2 + 1]) + oz)) >> 1, 0, RH - 1)
					out[z * RW + x] = 1
	return out

#Direction from the points two before and two after, as MC:540.
static func track_of(lines: Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for line: Variant in lines:
		if not (line is Dictionary):
			continue
		var p: Array = (line as Dictionary).get("pts", [])
		var n: int = p.size() >> 1
		for i: int in n:
			var a: int = maxi(0, i - 2) * 2
			var b: int = mini(n - 1, i + 2) * 2
			var dx: float = float(p[b]) - float(p[a])
			var dz: float = float(p[b + 1]) - float(p[a + 1])
			var dd: float = sqrt(dx * dx + dz * dz)
			if dd == 0.0:
				dd = 1.0
			out.append_array([float(p[i * 2]), float(p[i * 2 + 1]), dx / dd, dz / dd])
	return out

func idx(x: int, z: int) -> int:
	if x < 0 or z < 0 or x >= RW * 2 or z >= RH * 2:
		return -1
	return (z >> 1) * RW + (x >> 1)

func blocked(j: int) -> bool:
	return j < bridge.size() and bridge[j] != 0

func dry(j: int) -> bool:
	return dry0[j] == 1 and occ[j] == OCC_FREE and not (j < gap.size() and gap[j] == 1) and not blocked(j)

#JS g.dry: static dry land outside the rail gap.
func dry_land(j: int) -> bool:
	return dry0[j] == 1 and not (j < gap.size() and gap[j] == 1) and not blocked(j)

func land(j: int, nation: int) -> bool:
	return j >= 0 and dry(j) and nat[j] == nation

#Cells floor(x0 / 2) - margin .. ceil(x1 / 2) - 1 + margin (MS:161-165). Inner cells: dry, free, one nation, off
#rail_hard; margin cells only must not hold a building. nation < 0 takes the first inner cell's nation.
func rect_ok(x0: int, z0: int, x1: int, z1: int, nation: int, max_lv: int, margin: int) -> bool:
	var a: int = (x0 >> 1) - margin
	var b: int = ((x1 + 1) >> 1) - 1 + margin
	var c: int = (z0 >> 1) - margin
	var d: int = ((z1 + 1) >> 1) - 1 + margin
	var n0: int = nation
	var lo: int = 255
	var hi: int = -1
	for cz: int in range(c, d + 1):
		for cx: int in range(a, b + 1):
			var out: bool = cx < 0 or cz < 0 or cx >= RW or cz >= RH
			var j: int = -1 if out else cz * RW + cx
			if cx < a + margin or cx > b - margin or cz < c + margin or cz > d - margin:
				if j >= 0 and (occ[j] == OCC_BLD or blocked(j)):
					return false
				continue
			if j < 0 or not dry(j) or rail_hard(j):
				return false
			if n0 < 0:
				n0 = nat[j]
			if nat[j] != n0:
				return false
			lo = mini(lo, lvl[j])
			hi = maxi(hi, lvl[j])
	return hi - lo <= max_lv

func mark(x0: int, z0: int, x1: int, z1: int, code: int) -> void:
	_fill(occ, x0, z0, x1, z1, code)

func set_paint(x0: int, z0: int, x1: int, z1: int, code: int) -> void:
	_fill(paint, x0, z0, x1, z1, code)

func _fill(arr: PackedByteArray, x0: int, z0: int, x1: int, z1: int, code: int) -> void:
	for cz: int in range(maxi(0, z0 >> 1), mini(RH - 1, ((z1 + 1) >> 1) - 1) + 1):
		for cx: int in range(maxi(0, x0 >> 1), mini(RW - 1, ((x1 + 1) >> 1) - 1) + 1):
			arr[cz * RW + cx] = code

#1-based; one code per (style, kind); the colour falls back to the buern pair as MC:542.
func paint_code(style: StringName, kind: StringName) -> int:
	for i: int in paint_codes.size():
		if paint_codes[i]["style"] == String(style) and paint_codes[i]["kind"] == String(kind):
			return i + 1
	var pal: Variant = pals.get(String(style), pals.get("buern", {}))
	var rgb: String = String((pal as Dictionary).get(String(kind), "")) if pal is Dictionary else ""
	paint_codes.append({"style": String(style), "kind": String(kind), "rgb": rgb})
	return paint_codes.size()

func rail_hard(j: int) -> bool:
	return rail[j] == 2

func rail_near(j: int) -> bool:
	return rail[j] >= 1

#MS:184: the point must be at least gap px nearer the own centre than every neighbour.
static func fair(x: float, z: float, ox: float, oz: float, nb: PackedVector2Array, gp: float) -> bool:
	var d0: float = Vector2(x - ox, z - oz).length()
	for n: Vector2 in nb:
		if Vector2(x - n.x, z - n.y).length() - d0 < gp:
			return false
	return true

func snapshot() -> Dictionary:
	return {"occ": occ.duplicate(), "paint": paint.duplicate()}

func restore(s: Dictionary) -> void:
	occ = (s["occ"] as PackedByteArray).duplicate()
	paint = (s["paint"] as PackedByteArray).duplicate()

#MC:576: unowned, non keep_out cells inside box whose occ or paint is now nonzero and differs from before.
func claim_diff(before: Dictionary, box: Rect2i, owner_id: int, keep_out: PackedByteArray) -> int:
	var b_occ: PackedByteArray = before["occ"]
	var b_paint: PackedByteArray = before["paint"]
	var keep: bool = keep_out.size() == RW * RH
	var n: int = 0
	for cz: int in range(maxi(0, box.position.y >> 1), mini(RH - 1, box.end.y >> 1) + 1):
		for cx: int in range(maxi(0, box.position.x >> 1), mini(RW - 1, box.end.x >> 1) + 1):
			var j: int = cz * RW + cx
			if owner[j] != 0 or (keep and keep_out[j] == 1):
				continue
			if (occ[j] != 0 and occ[j] != b_occ[j]) or (paint[j] != 0 and paint[j] != b_paint[j]):
				owner[j] = owner_id
				n += 1
	return n
