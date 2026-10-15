@tool
class_name RouteGrid extends MapBakeStep

const STAGE := 5
const HELPER_REV := 2
const NATIONS_KEY := "src/map-nations.json"
const BLOCKED: float = 1e30
const STREET: float = 0.35
const FLOOR: float = 0.5
const NOISE: float = 1.2
const NOISE_F: float = 9.0
const TOWN: float = 6.0
const EDGE1: float = 6.0
const EDGE2: float = 2.5
const DROP: float = 22.0
const MOUNTAIN: float = 8.0
const PASS: float = -0.5
const FOREST_REG: float = 1.5
const FOREST: float = 2.5
const FOREST_DARK: float = 1.5
const ROCK: float = 14.0
const RAIL: float = 10.0
const NEAR_RAIL: float = 3.0
const AVOID: float = 40.0
const BANK: float = 6.0
const SQUEEZE: float = 30.0
const BANK_EXEMPT_CELLS: int = 7
const AVOID_REGION_KEY := "muhl_flats"
const ROCK_CLASS_NAME := "Rock"
const MOUNTAIN_CAT: Array[String] = ["mountains", "mountain", "ridge", "highlands", "rocks"]
const PASS_CAT: Array[String] = ["pass", "canyon"]
const FOREST_CAT: Array[String] = ["forest", "wood", "thicket", "boreal forest", "taiga", "pines"]
const FOREST_CLASSES: Array[int] = [2, 3, 4]
const ROCK_CLASSES: Array[int] = [6, 7, 14]
const STUB_PX: int = 10
const BRIDGE_COST_SCALE: float = 0.8
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y


func _init() -> void:
	step_name = &"RouteGrid"
	stage = STAGE
	inputs = PackedStringArray(["block_level", "settle_level", "block_nation", "river_mask", "region_id", "regions",
		"occupancy", "settle_owner", "bridge_list", BakeCellColor.LAND_KEY, BakePalette.LAND_KEY, NATIONS_KEY,
		"fort_layout"])
	optional = PackedStringArray(["rail_mask"])
	outputs = PackedStringArray(["route_cost"])


func run(ctx: MapBakeContext) -> bool:
	var t0: int = Time.get_ticks_msec()
	for key: String in ["block_level", "block_nation", "river_mask", "region_id", "occupancy", "settle_owner"]:
		if ctx.get_image(key) == null:
			return ctx.fail("RouteGrid: %s missing" % key)
	var regions: Variant = ctx.get_value("regions")
	var blist: Variant = ctx.get_value("bridge_list")
	if not (regions is Dictionary) or not (blist is Dictionary):
		return ctx.fail("RouteGrid: regions or bridge_list missing")
	var fl: Variant = ctx.get_value("fort_layout")
	if not (fl is Dictionary):
		return ctx.fail("RouteGrid: fort_layout missing")
	var temples: Dictionary = RouteTemples.rects(fl)
	var bad_id: String = RouteTemples.bad_keep(temples)
	if not bad_id.is_empty():
		return ctx.fail("RouteGrid: temple %s has no keep rect" % bad_id)
	var land: PackedByteArray = RouteLand.land_index(ctx)
	if ctx.failed:
		return false
	var levels: PackedByteArray = RouteLand.levels(ctx, false)
	var nat: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("block_nation"))
	var river: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("river_mask"))
	var region: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("region_id"))
	var occ: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("occupancy"))
	var owner: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("settle_owner"))
	var rail: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("rail_mask"))
	var bad: int = BakeBridges.bad_nation(ctx.get_value(NATIONS_KEY))
	var reg_add: PackedFloat32Array = PackedFloat32Array()
	reg_add.resize(256)
	var avoid_byte: int = 0
	for row: Dictionary in (regions as Dictionary).get("regions", []):
		var b: int = clampi(int(row.get("index", -1)) + 1, 0, 255)
		var cat: String = String(row.get("category", ""))
		reg_add[b] = ((MOUNTAIN if MOUNTAIN_CAT.has(cat) else 0.0) + (PASS if PASS_CAT.has(cat) else 0.0)
			+ (FOREST_REG if FOREST_CAT.has(cat) else 0.0)) if b > 0 else 0.0
		avoid_byte = b if String(row.get("key", "")) == AVOID_REGION_KEY else avoid_byte
	var land_add: PackedFloat32Array = PackedFloat32Array()
	land_add.resize(256)
	for code: int in 255:
		land_add[code] = ((FOREST + (FOREST_DARK if (code & 3) == 2 else 0.0) if FOREST_CLASSES.has(code >> 2) else 0.0)
			+ (ROCK if ROCK_CLASSES.has(code >> 2) else 0.0))
	var avoid: PackedByteArray = RouteAvoid.build(region, land, avoid_byte,
		RouteLand.class_names(ctx).find(ROCK_CLASS_NAME), RW, RH)
	var terr: PackedByteArray = terrace(levels)
	var wet: PackedByteArray = PackedByteArray()
	wet.resize(RW * RH)
	for j: int in RW * RH:
		wet[j] = 1 if levels[j] < MapConst.LEVEL_SHORE or river[j] != 0 else 0
	var mn1: PackedByteArray = _win(terr, false)
	var mx1: PackedByteArray = _win(terr, true)
	var mn2: PackedByteArray = _win(mn1, false)
	var mx2: PackedByteArray = _win(mx1, true)
	var wet1: PackedByteArray = _win(wet, true)
	var wet3: PackedByteArray = _win(_win(wet1, true), true)
	var bridges: Array = (blist as Dictionary).get("bridges", [])
	var exempt: PackedByteArray = _bridge_exempt(bridges)
	var noise: PackedFloat64Array = _noise()
	var cost: PackedFloat32Array = PackedFloat32Array()
	cost.resize(RW * RH)
	var banks: int = 0
	for z: int in RH:
		for x: int in RW:
			var j: int = z * RW + x
			var oc: int = occ[j]
			if oc == 1 or oc == 3 or wet[j] != 0 or (bad > 0 and (nat[j] & 0x7F) == bad):
				cost[j] = BLOCKED
				continue
			var c: float = STREET if oc == 2 else maxf(FLOOR, 1.0 + noise[j] + (TOWN if owner[j] != 0 else 0.0)
				+ (EDGE1 if mx1[j] > mn1[j] else (EDGE2 if mx2[j] > mn2[j] else 0.0)) + reg_add[region[j]] + land_add[land[j]]
				+ (DROP if x > 0 and z > 0 and x < RW - 1 and z < RH - 1 and terr[j] - mn1[j] >= 2 else 0.0))
			c += (RAIL if rail[j] == 2 else (NEAR_RAIL if rail[j] == 1 else 0.0)) + (AVOID if avoid[j] != 0 else 0.0)
			if oc != 2 and exempt[j] == 0 and z >= 3 and z < RH - 3 and x >= 3 and x < RW - 3:
				banks += 1 if wet1[j] != 0 else 0
				c = BLOCKED if wet1[j] != 0 else (c + BANK if wet3[j] != 0 else c)
			cost[j] = c
	var blocked: int = RouteTemples.block(cost, temples.values(), RW, RH)
	var linked: int = bridge_edges(bridges, cost).size() >> 2
	ctx.put_image("route_cost", Image.create_from_data(RW, RH, false, Image.FORMAT_RF, cost.to_byte_array()), true)
	ctx.log("RouteGrid: route_cost ms %d banks %d avoid %d bridges %d of %d" % [Time.get_ticks_msec() - t0,
		banks, avoid.count(1), linked, bridges.size()])
	ctx.log("RouteGrid: temples %d blocked %d" % [temples.size(), blocked])
	return not ctx.failed


static func terrace_of(code: int) -> int:
	return roundi(MapSpace.level_height(code) / MapConst.TERRACE)


static func terrace(levels: PackedByteArray) -> PackedByteArray:
	var table: PackedByteArray = PackedByteArray()
	table.resize(256)
	for code: int in 256:
		table[code] = clampi(terrace_of(code), 0, 255)
	var out: PackedByteArray = PackedByteArray()
	out.resize(levels.size())
	for j: int in levels.size():
		out[j] = table[levels[j]]
	return out


#Copy of cost where blocked dry cells outside the bad nation cost SQUEEZE (MC:721); water stays blocked.
static func squeeze(cost: PackedFloat32Array, levels: PackedByteArray, nat: PackedByteArray, river:
		PackedByteArray, _occ: PackedByteArray, bad: int) -> PackedFloat32Array:
	var out: PackedFloat32Array = cost.duplicate()
	for j: int in out.size():
		if out[j] >= BLOCKED and levels[j] >= MapConst.LEVEL_SHORE and river[j] == 0 and not (bad > 0 and (nat[j] & 0x7F) == bad):
			out[j] = SQUEEZE
	return out


#Quads [cell_a, cell_b, cost_milli, bridge index]; approach = first passable point STUB_PX..2 px outward (MC:665-668).
static func bridge_edges(bridges: Array, cost: PackedFloat32Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for b: Dictionary in bridges:
		var pa: PackedFloat64Array = _approach(b["a"], -float(b["ux"]), -float(b["uz"]), cost)
		var pb: PackedFloat64Array = _approach(b["b"], float(b["ux"]), float(b["uz"]), cost)
		if pa.is_empty() or pb.is_empty():
			continue
		var milli: int = roundi(sqrt((pb[0] - pa[0]) ** 2 + (pb[1] - pa[1]) ** 2) / 2.0 * BRIDGE_COST_SCALE * 1000.0)
		out.append_array(PackedInt32Array([_cell(pa[0], pa[1]), _cell(pb[0], pb[1]), milli, int(b["index"])]))
	return out


static func _approach(e: Array, ux: float, uz: float, cost: PackedFloat32Array) -> PackedFloat64Array:
	for s: int in range(STUB_PX, 1, -2):
		var p: PackedFloat64Array = PackedFloat64Array([float(e[0]) + ux * float(s), float(e[1]) + uz * float(s)])
		var c: int = _cell(p[0], p[1])
		if c >= 0 and c < cost.size() and cost[c] < BLOCKED:
			return p
	return PackedFloat64Array()


static func _cell(x: float, z: float) -> int:
	var cx: int = int(MapRng.jround(x)) >> 1
	var cz: int = int(MapRng.jround(z)) >> 1
	return cz * RW + cx if cx >= 0 and cz >= 0 and cx < RW and cz < RH else -1


static func _win(src: PackedByteArray, want_max: bool) -> PackedByteArray:
	var out: PackedByteArray = src.duplicate()
	for step: int in [1, RW]:
		var cur: PackedByteArray = out.duplicate()
		for j: int in cur.size():
			var at: int = j % RW if step == 1 else j
			var a: int = cur[j - step] if at >= step else cur[j]
			var b: int = cur[j + step] if at + step < (RW if step == 1 else cur.size()) else cur[j]
			out[j] = maxi(maxi(a, b), cur[j]) if want_max else mini(mini(a, b), cur[j])
	return out


static func _bridge_exempt(bridges: Array) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(RW * RH)
	for b: Dictionary in bridges:
		for e: Array in [b["a"], b["b"]]:
			var cx: int = int(MapRng.jround(float(e[0]))) >> 1
			var cz: int = int(MapRng.jround(float(e[1]))) >> 1
			for zz: int in range(maxi(cz - BANK_EXEMPT_CELLS, 0), mini(cz + BANK_EXEMPT_CELLS, RH - 1) + 1):
				for xx: int in range(maxi(cx - BANK_EXEMPT_CELLS, 0), mini(cx + BANK_EXEMPT_CELLS, RW - 1) + 1):
					out[zz * RW + xx] = 1
	return out


#NOISE * RouteHash.vq(cx / NOISE_F, cz / NOISE_F) per cell with the lattice hashes cached (smoothstep = MC sm).
static func _noise() -> PackedFloat64Array:
	var lw: int = int(float(RW) / NOISE_F) + 2
	var lat: PackedFloat64Array = PackedFloat64Array()
	for k: int in lw * (int(float(RH) / NOISE_F) + 2):
		lat.append(RouteHash.hh(k % lw, floori(float(k) / float(lw))))
	var out: PackedFloat64Array = PackedFloat64Array()
	out.resize(RW * RH)
	for j: int in RW * RH:
		var vx: float = float(j % RW) / NOISE_F
		var vz: float = floorf(float(j) / float(RW)) / NOISE_F
		var k: int = floori(vz) * lw + floori(vx)
		var fx: float = smoothstep(0.0, 1.0, vx - floorf(vx))
		var fz: float = smoothstep(0.0, 1.0, vz - floorf(vz))
		out[j] = NOISE * ((lat[k] * (1.0 - fx) + lat[k + 1] * fx) * (1.0 - fz)
			+ (lat[k + lw] * (1.0 - fx) + lat[k + lw + 1] * fx) * fz)
	return out
