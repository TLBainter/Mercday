@tool
class_name RouteRamp extends MapBakeStep

#Smooths level steps along trail lines into ramps (R1 rules 32-33, MC:830-835), then RouteApron adds bridge pads,
#the road bed apron and a map-wide despike; all written as the route_level overlay.

const STAGE := 5
const HELPER_REV := 3
const RAMP_PX: Array[int] = [3, 5, 7, 9]
const PASSES: int = 4
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y

func _init() -> void:
	step_name = &"RouteRamp"
	stage = STAGE
	inputs = PackedStringArray(["route_lines", "block_level", "settle_level", "occupancy", "settle_owner", "bridge_occ",
		"river_mask", "bridge_list"])
	optional = PackedStringArray(["rail_mask"])
	outputs = PackedStringArray(["route_level"])

func run(ctx: MapBakeContext) -> bool:
	var lines_v: Variant = ctx.get_value("route_lines")
	var blist: Variant = ctx.get_value("bridge_list")
	if not (lines_v is Dictionary) or not (blist is Dictionary):
		return ctx.fail("RouteRamp: route_lines or bridge_list missing")
	for key: String in ["block_level", "settle_level", "occupancy", "settle_owner", "bridge_occ", "river_mask"]:
		var img: Image = ctx.get_image(key)
		if img == null or img.get_width() != RW or img.get_height() != RH:
			return ctx.fail("RouteRamp: %s missing or not %dx%d" % [key, RW, RH])
	var levels: PackedByteArray = RouteLand.levels(ctx, false)
	var base: PackedByteArray = levels.duplicate()
	var occ: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("occupancy"))
	var owner: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("settle_owner"))
	var deck: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("bridge_occ"))
	var river: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("river_mask"))
	var rail: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("rail_mask"))
	var block: PackedByteArray = PackedByteArray()
	block.resize(RW * RH)
	for j: int in RW * RH:
		var hard: bool = occ[j] >= 1 and occ[j] <= 3 or owner[j] != 0 or rail[j] == 2 \
			or levels[j] < MapConst.LEVEL_SHORE or river[j] != 0
		if hard or deck[j] != 0:
			block[j] = 2 if deck[j] == 1 else (1 if hard or deck[j] != 2 else RouteApron.BLOCK_PAD)
	var lines: Array = (lines_v as Dictionary).get("lines", [])
	var res: Vector2i = _ramp(levels, lines, block, RW, RH)
	var settle: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("settle_level"))
	var bridges: Array = (blist as Dictionary).get("bridges", [])
	var ap: PackedInt32Array = RouteApron.apply(levels, lines, block, settle, river, bridges, RW, RH)
	var unstep: int = _unstep(levels, lines, block, settle, bridges, RW, RH)
	var out: PackedByteArray = PackedByteArray()
	out.resize(RW * RH)
	for j: int in RW * RH:
		out[j] = levels[j] + 1 if levels[j] != base[j] else 0
	ctx.put_image("route_level", Image.create_from_data(RW, RH, false, Image.FORMAT_R8, out), true)
	ctx.log("ramp cells %d passes %d" % [res.x, res.y])
	ctx.log("pad cells %d apron cells %d despike cells %d passes %d unstep cells %d padstep %d" % [ap[0], ap[1], ap[2],
		ap[3], unstep, ap[4]])
	return true

#Cells changed. levels is edited in place; block != 0 cells never change, block 2 (deck) also skips the step.
static func ramp(levels: PackedByteArray, lines: Array, block: PackedByteArray, rw: int, rh: int) -> int:
	return _ramp(levels, lines, block, rw, rh).x

#Vector2i(cells changed, passes run).
static func _ramp(levels: PackedByteArray, lines: Array, block: PackedByteArray, rw: int, rh: int) -> Vector2i:
	var ter: PackedByteArray = _ter()
	var orig: Dictionary = {}
	var total: int = 0
	var passes: int = 0
	for pass_i: int in PASSES:
		var before: int = total
		for cs: PackedInt32Array in _line_cells(lines, rw, rh):
			var n: int = cs.size()
			var i: int = 1
			while i < n:
				var ja: int = cs[i - 1]
				var jb: int = cs[i]
				var a: int = ter[levels[ja]] if ja >= 0 else 0
				var b: int = ter[levels[jb]] if jb >= 0 else 0
				if absi(b - a) < 2 or (ja >= 0 and block[ja] == 2) or (jb >= 0 and block[jb] == 2):
					i += 1
					continue
				var w: int = ceili(float(RAMP_PX[pass_i] * (maxi(a, b) - mini(a, b))))
				var i0: int = maxi(0, i - w)
				var i1: int = mini(n - 1, i + w)
				var l0: int = ter[levels[cs[i0]]] if cs[i0] >= 0 else 0
				var l1: int = ter[levels[cs[i1]]] if cs[i1] >= 0 else 0
				total += 1
				for k: int in range(i0, i1 + 1):
					var tgt: int = roundi(float(l0) + float(l1 - l0) * (float(k - i0) / float(maxi(1, i1 - i0))))
					for q: int in 9 if cs[k] >= 0 else 0:
						var nb: int = _nb(cs[k], q, rw, rh)
						var hn: int = ter[levels[nb]] if nb >= 0 else 0
						if nb >= 0 and (q == 4 or absi(hn - tgt) > 1):
							_set_cell(levels, block, orig, ter, nb, tgt if q == 4 else (tgt + 1 if hn > tgt else tgt - 1))
				i = i1 + 1
		if total == before:
			break
		passes += 1
	return Vector2i(orig.keys().filter(func(j: int) -> bool: return levels[j] != int(orig[j])).size(), passes)

#Cells changed. While a dry centre cell has a free 8-neighbour 2+ terraces above it (B18), the higher cell drops to
#one terrace above it; a held higher cell (bridge end pad, block 3) makes the lower cell rise instead.
static func _unstep(levels: PackedByteArray, lines: Array, block: PackedByteArray, settle: PackedByteArray,
		bridges: Array, rw: int, rh: int) -> int:
	var ter: PackedByteArray = _ter()
	var st: PackedByteArray = block.duplicate()
	for j: int in rw * rh:
		st[j] = 2 if settle[j] != 0 or (st[j] != 0 and st[j] != RouteApron.BLOCK_PAD) else mini(st[j], 1)
	var pads: PackedInt32Array = PackedInt32Array()
	RouteApron.pad(levels.duplicate(), block, settle, bridges, pads, rw, rh)
	for j: int in pads:
		st[j] = 1
	var orig: Dictionary = {}
	for round_i: int in PASSES * 4:
		var snap: PackedByteArray = levels.duplicate()
		for cs: PackedInt32Array in _line_cells(lines, rw, rh):
			for c: int in cs:
				for q: int in 9 if c >= 0 and st[c] < 2 else 0:
					var nb: int = _nb(c, q, rw, rh)
					if nb < 0 or q == 4 or st[nb] == 2 or ter[levels[nb]] - ter[levels[c]] < 2:
						continue
					var j: int = nb if st[nb] == 0 else c
					_set_cell(levels, st, orig, ter, j, ter[levels[c]] + 1 if j == nb else ter[levels[nb]] - 1)
		if levels == snap:
			break
	return orig.keys().filter(func(j: int) -> bool: return levels[j] != int(orig[j])).size()

#Cell q (0..8, row-major, 4 = c) of the 3x3 block around c, or -1 off the grid.
static func _nb(c: int, q: int, rw: int, rh: int) -> int:
	var x: int = c % rw + q % 3 - 1
	var z: int = floori(float(c) / float(rw)) + floori(q / 3.0) - 1
	return -1 if x < 0 or z < 0 or x >= rw or z >= rh else z * rw + x

static func _ter() -> PackedByteArray:
	var ter: PackedByteArray = PackedByteArray()
	for code: int in 256:
		ter.append(clampi(RouteGrid.terrace_of(code), 0, 255))
	return ter

static func _line_cells(lines: Array, rw: int, rh: int) -> Array:
	var cells: Array = []
	for ln_v: Variant in lines:
		var pts: Array = (ln_v as Dictionary)["pts"]
		var cs: PackedInt32Array = PackedInt32Array()
		for k: int in range(0, pts.size() - 1, 2):
			var cx: int = int(MapRng.jround(float(pts[k]))) >> 1
			var cz: int = int(MapRng.jround(float(pts[k + 1]))) >> 1
			cs.append(-1 if cx < 0 or cz < 0 or cx >= rw or cz >= rh else cz * rw + cx)
		cells.append(cs)
	return cells

#Writes the code of terrace l to cell j when its terrace differs; never below LEVEL_SHORE + 1 or above 254.
static func _set_cell(levels: PackedByteArray, block: PackedByteArray, orig: Dictionary, ter: PackedByteArray, j: int,
		l: int) -> void:
	var code: int = clampi(l - MapConst.LEVEL_TERRACE_OFFSET, MapConst.LEVEL_SHORE + 1, 254)
	if block[j] != 0 or ter[levels[j]] == l or levels[j] == code:
		return
	orig[j] = orig.get(j, levels[j])
	levels[j] = code
