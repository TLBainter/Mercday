@tool
class_name RouteScatter extends MapBakeStep

#Trailside props along the painted lines (R4 R10-R11, MC:852-855); points come from RoutePaint.samples.

const STAGE := 5
const HELPER_REV := 1
const KITS: Array[String] = ["p_trpeb", "p_trstone", "p_trtuft", "p_trtuftd", "p_trwheel", "p_trsack",
	"p_trplank", "p_cart", "p_milestone"]
const STONE_EVERY: int = 9
const TUFT_EVERY: int = 5
const WHEEL_EVERY: int = 320
const CART_EVERY: int = 110
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y

var _lv: PackedByteArray = PackedByteArray()
var _occ: PackedByteArray = PackedByteArray()
var _paint: PackedByteArray = PackedByteArray()
var _rail: PackedByteArray = PackedByteArray()
var _river: PackedByteArray = PackedByteArray()
var _deck: PackedByteArray = PackedByteArray()
var _trail: PackedByteArray = PackedByteArray()
var _nat: PackedByteArray = PackedByteArray()
var _grp: PackedByteArray = PackedByteArray()
var _tocc: PackedByteArray = PackedByteArray()
var _sg: ScatterGrid = null
var _ps: MapPlacementSet = null
var _acc: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
var _placed: int = 0

func _init() -> void:
	step_name = &"RouteScatter"
	stage = STAGE
	inputs = PackedStringArray(["trail_mask", "route_lines", "block_level", "settle_level", "route_level", "occupancy",
		"bridge_occ", "block_nation", "river_mask", BakeCellColor.LAND_KEY, BakePalette.LAND_KEY])
	optional = PackedStringArray(["paint", "rail_mask"])
	outputs = PackedStringArray(["place_trail", "trail_occ"])

func run(ctx: MapBakeContext) -> bool:
	var lines_v: Variant = ctx.get_value("route_lines")
	if not (lines_v is Dictionary):
		return ctx.fail("RouteScatter: route_lines missing")
	for key: String in ["trail_mask", "block_level", "block_nation", "bridge_occ", "river_mask", "occupancy"]:
		var img: Image = ctx.get_image(key)
		if img == null or img.get_width() != RW or img.get_height() != RH:
			return ctx.fail("RouteScatter: %s missing or not %dx%d" % [key, RW, RH])
	_lv = RouteLand.levels(ctx, true)
	_occ = SettlementGrid.bytes_of(ctx.get_image("occupancy"))
	_paint = SettlementGrid.bytes_of(ctx.get_image("paint"))
	_rail = SettlementGrid.bytes_of(ctx.get_image("rail_mask"))
	_river = SettlementGrid.bytes_of(ctx.get_image("river_mask"))
	_deck = SettlementGrid.bytes_of(ctx.get_image("bridge_occ"))
	_trail = SettlementGrid.bytes_of(ctx.get_image("trail_mask"))
	_nat = SettlementGrid.bytes_of(ctx.get_image("block_nation"))
	_grp = RouteLand.groups(RouteLand.land_index(ctx), RouteLand.class_names(ctx))
	if _grp.size() != RW * RH:
		return ctx.fail("RouteScatter: land groups unavailable")
	_tocc = PackedByteArray()
	_tocc.resize(RW * RH)
	_sg = ScatterGrid.new()
	for id: String in KITS:
		if _sg.kit_of(StringName(id)).is_empty():
			return ctx.fail("RouteScatter: kit %s missing" % id)
	_ps = MapPlacementSet.new()
	_acc = PackedInt32Array([0, 0, 0, 0])
	_placed = 0
	var lines: Array = (lines_v as Dictionary).get("lines", [])
	for li: int in lines.size():
		var ln: Dictionary = lines[li]
		var s: PackedFloat32Array = RoutePaint.samples(ln, _lv, RouteHash.hh(li, 7) * TAU, RW)
		for i: int in s.size() >> 2:
			_point(s[i * 4], s[i * 4 + 1], s[i * 4 + 2], s[i * 4 + 3], bool(ln.get("dark", false)))
	ctx.put_resource("place_trail", _ps)
	ctx.put_image("trail_occ", Image.create_from_data(RW, RH, false, Image.FORMAT_R8, _tocc), true)
	ctx.log("trail props %d" % _placed)
	return true

#The four accumulators run in line order and are shared by every line (acc2, acc3, acc4, acc of MC:845-855).
func _point(x: float, z: float, nx: float, nz: float, dark: bool) -> void:
	var rx: int = int(MapRng.jround(x))
	var rz: int = int(MapRng.jround(z))
	_acc[0] += 1
	if _acc[0] >= STONE_EVERY:
		_acc[0] = 0
		var g: int = _group(rx, rz)
		var v3: float = RouteHash.hh(rx * 3 + 5, rz * 7 + 3)
		if g != 4 and g != 6 and v3 < (0.7 if g == 3 else 0.4):
			var so: float = (RouteHash.hh(rx + 9, rz + 4) - 0.5) * 2.6
			_tprop("p_trstone" if v3 < 0.15 or g == 3 else "p_trpeb", x + nx * so, z + nz * so)
	if dark:
		return
	_acc[1] += 1
	if _acc[1] >= TUFT_EVERY:
		_acc[1] = 0
		var g2: int = _group(rx, rz)
		var v4: float = RouteHash.hh(rx + 17, rz + 29)
		if (g2 == 0 or g2 == 1 or g2 == 5) and v4 < 0.42:
			var sd: float = 3.4 if v4 < 0.21 else -3.4
			_tprop("p_trtuftd" if g2 == 1 else "p_trtuft", x + nx * sd, z + nz * sd)
	_acc[2] += 1
	if _acc[2] >= WHEEL_EVERY:
		var v5: float = RouteHash.hh(rx + 3, rz + 91)
		if _tprop("p_trwheel" if v5 < 0.33 else ("p_trsack" if v5 < 0.66 else "p_trplank"), x + nx * 1.4, z + nz * 1.4):
			_acc[2] = 0
	_acc[3] += 1
	if _acc[3] > CART_EVERY:
		var v: float = RouteHash.hh(rx, rz)
		var side: float = 5.0 if v < 0.5 else -5.0
		if _prop("p_cart" if v < 0.3 else "p_milestone", x + nx * side, z + nz * side):
			_acc[3] = 0

func _group(rx: int, rz: int) -> int:
	var j: int = _cell(float(rx), float(rz))
	return 0 if j < 0 or _grp[j] == RouteLand.NO_GROUP else _grp[j]

func _cell(x: float, z: float) -> int:
	var cx: int = int(MapRng.jround(x)) >> 1
	var cz: int = int(MapRng.jround(z)) >> 1
	return -1 if cx < 0 or cz < 0 or cx >= RW or cz >= RH else cz * RW + cx

func _centre(code: int) -> bool:
	return code == RoutePaint.DIRT or code == RoutePaint.STONE or code == RoutePaint.GRASS or code == RoutePaint.DDIRT

func _dry(j: int) -> bool:
	return _lv[j] >= MapConst.LEVEL_SHORE and _river[j] == 0

#Footprint may be trail edge cells, never a centre code (C24), one level; dropped TR_CARVE on a trail cell (MC:811-817).
func _tprop(id: String, fx: float, fz: float) -> bool:
	var x: int = int(MapRng.jround(fx))
	var z: int = int(MapRng.jround(fz))
	var k: Dictionary = _sg.kit_of(StringName(id))
	var r: Vector4i = ScatterGrid.span(k, x, z)
	var lo: int = 1 << 30
	var hi: int = -1
	var gmin: float = 1.0e9
	for zz: int in range(r.y, r.w + 1):
		for xx: int in range(r.x, r.z + 1):
			if xx < 0 or zz < 0 or xx >= RW or zz >= RH:
				return false
			var j: int = zz * RW + xx
			if not _dry(j) or _occ[j] == 1 or _occ[j] == 3 or _rail[j] == 2 or _deck[j] == 1 or _paint[j] != 0:
				return false
			if _centre(_trail[j]):
				return false
			lo = mini(lo, _lv[j])
			hi = maxi(hi, _lv[j])
			gmin = minf(gmin, MapSpace.level_height(_lv[j]))
	var jc: int = _cell(float(x), float(z))
	if hi - lo > 0 or (jc >= 0 and _centre(_trail[jc])):
		return false
	for zz: int in range(r.y, r.w + 1):
		for xx: int in range(r.x, r.z + 1):
			_tocc[zz * RW + xx] = 1
	var carve: float = MapConst.TR_CARVE * MapConst.TERRACE if jc >= 0 and _trail[jc] != 0 else 0.0
	_place(id, x, z, k, maxf(MapConst.WATER_H + MapConst.TERRACE, roundi(gmin / MapConst.TERRACE) * MapConst.TERRACE) - carve)
	return true

#Cart and milestone: free cells only (dry, no occupancy, paint or trail), level span <= 1, marks the footprint (MC:606-615).
func _prop(id: String, fx: float, fz: float) -> bool:
	var x: int = int(MapRng.jround(fx))
	var z: int = int(MapRng.jround(fz))
	var k: Dictionary = _sg.kit_of(StringName(id))
	var r: Vector4i = ScatterGrid.span(k, x, z)
	var lo: int = 1 << 30
	var hi: int = -1
	var gmin: float = 1.0e9
	for zz: int in range(r.y, r.w + 1):
		for xx: int in range(r.x, r.z + 1):
			if xx < 0 or zz < 0 or xx >= RW or zz >= RH:
				return false
			var j: int = zz * RW + xx
			if not _dry(j) or _occ[j] != 0 or _paint[j] != 0 or _trail[j] != 0 or _rail[j] == 2 or _deck[j] == 1:
				return false
			lo = mini(lo, _lv[j])
			hi = maxi(hi, _lv[j])
			gmin = minf(gmin, MapSpace.level_height(_lv[j]))
	if hi - lo > 1:
		return false
	for zz: int in range(r.y, r.w + 1):
		for xx: int in range(r.x, r.z + 1):
			_occ[zz * RW + xx] = 3
			_tocc[zz * RW + xx] = 1
	_place(id, x, z, k, maxf(MapConst.WATER_H + MapConst.TERRACE, gmin))
	return true

func _place(id: String, x: int, z: int, k: Dictionary, gy: float) -> void:
	var nation: int = _nat[_cell(float(x), float(z))] & MapData.NATION_MASK
	var fd: float = float(k["D"]) * ScatterGrid.K
	var yaw: float = RouteHash.hh(x + 41, z + 13) * TAU
	_ps.add(StringName(id), Vector3(float(x), MapSpace.height_to_y(gy), float(z) + fd / 2.0), yaw, 1.0,
		Vector4i(nation, MapGroupState.Kind.ROUTE, 0, 0))
	_placed += 1
