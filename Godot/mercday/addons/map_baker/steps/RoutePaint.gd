@tool
class_name RoutePaint extends MapBakeStep

#Rasterises trail lines into trail_mask codes (R4 R1-R4, MC:770-772 and 845-857). Never reads cell colour or palette (D3).

const STAGE := 5
const HELPER_REV := 1
const NATIONS_KEY := "src/map-nations.json"
const WOBBLE_PX: float = 1.0
const WOBBLE_PERIOD: float = 55.0
const TAPER_PTS: int = 16
const RUT_OFFSET_PX: float = 2.0
const NONE := 0
const DIRT := 1
const RUT := 2
const STONE := 3
const GRASS := 4
const DDIRT := 5
const DRUT := 6
const STONE_V: float = 0.07
const GRASS_V: float = 0.13
const DISC_R2: int = 7
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y

func _init() -> void:
	step_name = &"RoutePaint"
	stage = STAGE
	inputs = PackedStringArray(["route_lines", "block_level", "settle_level", "route_level", "block_nation", "bridge_occ",
		"river_mask", "occupancy", NATIONS_KEY])
	optional = PackedStringArray(["paint", "rail_mask"])
	outputs = PackedStringArray(["trail_mask"])

func run(ctx: MapBakeContext) -> bool:
	var lines_v: Variant = ctx.get_value("route_lines")
	if not (lines_v is Dictionary):
		return ctx.fail("RoutePaint: route_lines missing")
	for key: String in ["block_level", "block_nation", "bridge_occ", "river_mask", "occupancy"]:
		var img: Image = ctx.get_image(key)
		if img == null or img.get_width() != RW or img.get_height() != RH:
			return ctx.fail("RoutePaint: %s missing or not %dx%d" % [key, RW, RH])
	var lv: PackedByteArray = RouteLand.levels(ctx, true)
	var nat: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("block_nation"))
	var river: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("river_mask"))
	var occ: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("occupancy"))
	var deck: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("bridge_occ"))
	var rail: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("rail_mask"))
	var paint: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("paint"))
	var bad: int = BakeBridges.bad_nation(ctx.get_value(NATIONS_KEY))
	var ok: PackedByteArray = PackedByteArray()
	ok.resize(RW * RH)
	for j: int in RW * RH:
		var good: bool = lv[j] >= MapConst.LEVEL_SHORE and river[j] == 0 and (bad == 0 or (nat[j] & MapData.NATION_MASK) != bad)
		if good and occ[j] != 1 and occ[j] != 3 and rail[j] != 2 and deck[j] != 1 and paint[j] == 0:
			ok[j] = 1
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(RW * RH)
	var lines: Array = (lines_v as Dictionary).get("lines", [])
	var cells: int = 0
	for ln_v: Variant in lines:
		cells += _discs(mask, ln_v as Dictionary, ok)
	for li: int in lines.size():
		var ln: Dictionary = (lines[li] as Dictionary).duplicate()
		var phase: float = RouteHash.hh(li, 7) * TAU
		ln["samples"] = samples(ln, lv, phase, RW)
		cells += paint_line(mask, ln, ok, phase)
	ctx.put_image("trail_mask", Image.create_from_data(RW, RH, false, Image.FORMAT_R8, mask), true)
	ctx.log("trail cells %d" % cells)
	return true

#Cells newly painted by one line; mask codes are NONE..DRUT. ln may carry "samples" (see samples) and "rw".
static func paint_line(mask: PackedByteArray, ln: Dictionary, ok: PackedByteArray, phase: float) -> int:
	var rw: int = int(ln.get("rw", RW))
	var s: PackedFloat32Array = ln["samples"] if ln.has("samples") else samples(ln, PackedByteArray(), phase, rw)
	var dark: bool = bool(ln.get("dark", false))
	var own: Dictionary = {}
	var painted: int = 0
	for i: int in s.size() >> 2:
		var x: float = s[i * 4]
		var z: float = s[i * 4 + 1]
		var nx: float = s[i * 4 + 2] * RUT_OFFSET_PX
		var nz: float = s[i * 4 + 3] * RUT_OFFSET_PX
		var v: float = RouteHash.hh(int(MapRng.jround(x)), int(MapRng.jround(z)))
		var code: int = DDIRT if dark else (STONE if v < STONE_V else (GRASS if v < GRASS_V else DIRT))
		painted += _put(mask, ok, own, x, z, code, rw)
		painted += _put(mask, ok, own, x + nx, z + nz, DRUT if dark else RUT, rw)
		painted += _put(mask, ok, own, x - nx, z - nz, DRUT if dark else RUT, rw)
	return painted

#Flat x, z, nx, nz per point: the wobbled centre and the unit normal (MC:847-849). An empty lv accepts every wobble.
static func samples(ln: Dictionary, lv: PackedByteArray, phase: float, rw: int) -> PackedFloat32Array:
	var pts: Array = ln["pts"]
	var n: int = pts.size() >> 1
	var head: int = int(ln.get("stub_a", 0))
	var tail: int = int(ln.get("stub_b", 0))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n * 4)
	for i: int in n:
		var ia: int = maxi(0, i - 2) * 2
		var ib: int = mini(n - 1, i + 2) * 2
		var dx: float = float(pts[ib]) - float(pts[ia])
		var dz: float = float(pts[ib + 1]) - float(pts[ia + 1])
		var dl: float = maxf(sqrt(dx * dx + dz * dz), 1.0e-9)
		var nx: float = -dz / dl
		var nz: float = dx / dl
		var x: float = float(pts[i * 2])
		var z: float = float(pts[i * 2 + 1])
		var taper: float = maxf(0.0, minf(1.0, minf(float(i - head), float(n - 1 - i - tail)) / float(TAPER_PTS)))
		var o: float = taper * WOBBLE_PX * sin(float(i) / WOBBLE_PERIOD + phase)
		if o != 0.0 and (lv.is_empty() or _level_ok(lv, rw, x, z, x + nx * o, z + nz * o)):
			x += nx * o
			z += nz * o
		out[i * 4] = x
		out[i * 4 + 1] = z
		out[i * 4 + 2] = nx
		out[i * 4 + 3] = nz
	return out

#Wobble target stays on the level of the source cell and leaves an edge cell only from an edge cell (okAt, MC:773).
static func _level_ok(lv: PackedByteArray, rw: int, x0: float, z0: float, x1: float, z1: float) -> bool:
	var rh: int = floori(float(lv.size()) / float(rw))
	var j0: int = _cell(x0, z0, rw, rh)
	var j1: int = _cell(x1, z1, rw, rh)
	if j0 < 0 or j1 < 0 or lv[j0] != lv[j1]:
		return false
	return _edge(lv, rw, rh, j1) <= _edge(lv, rw, rh, j0)

static func _edge(lv: PackedByteArray, rw: int, rh: int, j: int) -> int:
	var x: int = j % rw
	var z: int = floori(float(j) / float(rw))
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if lv[clampi(z + dz, 0, rh - 1) * rw + clampi(x + dx, 0, rw - 1)] != lv[j]:
				return 1
	return 0

static func _cell(x: float, z: float, rw: int, rh: int) -> int:
	var cx: int = int(MapRng.jround(x)) >> 1
	var cz: int = int(MapRng.jround(z)) >> 1
	return -1 if cx < 0 or cz < 0 or cx >= rw or cz >= rh else cz * rw + cx

#One cell of paint (pnt, MC:770-772): ok cells only, cells held by an earlier line stay, ruts never cover dirt.
static func _put(mask: PackedByteArray, ok: PackedByteArray, own: Dictionary, x: float, z: float, code: int, rw: int) -> int:
	var j: int = _cell(x, z, rw, floori(float(mask.size()) / float(rw)))
	if j < 0 or ok[j] == 0:
		return 0
	var cur: int = mask[j]
	if cur != NONE and not own.has(j):
		return 0
	if (code == RUT or code == DRUT) and (cur == DIRT or cur == DDIRT):
		return 0
	mask[j] = code
	own[j] = true
	return 1 if cur == NONE else 0

#Junction discs at flagged line ends (radius ~2.6 px), drawn before any line so they keep their cells.
static func _discs(mask: PackedByteArray, ln: Dictionary, ok: PackedByteArray) -> int:
	var pts: Array = ln["pts"]
	var code: int = DDIRT if bool(ln.get("dark", false)) else DIRT
	var painted: int = 0
	for e: int in 2:
		if not bool(ln.get("jb" if e == 1 else "ja", false)) or pts.size() < 2:
			continue
		var k: int = pts.size() - 2 if e == 1 else 0
		for dz: int in range(-3, 4):
			for dx: int in range(-3, 4):
				if dx * dx + dz * dz <= DISC_R2:
					painted += _put(mask, ok, {}, float(pts[k]) + dx, float(pts[k + 1]) + dz, code, RW)
	return painted
