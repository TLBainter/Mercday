@tool
class_name RouteShape extends MapBakeStep

const STAGE := 5
const HELPER_REV := 1
const SMOOTH_R: int = 14
const SMOOTH_PASSES: int = 10
const DESPIKE_PX: float = 2.6
const DESPIKE_PASSES: int = 6
const KINK_DEG: float = 55.0
const UNKINK_R_MIN: int = 8
const UNKINK_R_MAX: int = 64
const UNKINK_STEP: int = 4
const UNKINK_ARC_RATIO: float = 1.5
const UNKINK_PASSES: int = 6
const GAP_PX: float = 1.5
const LEDGE_PX: float = 7.0
const HOOK_COS: float = -0.2
const HOOK_PASSES: int = 8
const MIN_EXTENT_PX: float = 4.0
const TRIM_PX: float = 16.0
const TRIM_MAX: int = 40
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const OPEN_COST: float = 1.0e29
const SNAP_CELLS: int = 5
const DECK_PX: int = 3

func _init() -> void:
	inputs = PackedStringArray(["route_raw", "route_cost", "block_level", "settle_level", "occupancy", "bridge_occ",
		"bridge_list", "river_mask", "route_pairs"])
	outputs = PackedStringArray(["route_shaped"])

func run(ctx: MapBakeContext) -> bool:
	for key: String in ["route_cost", "block_level", "occupancy", "river_mask"]:
		var img: Image = ctx.get_image(key)
		if img == null or img.get_width() != RW or img.get_height() != RH:
			return ctx.fail("RouteShape: %s missing or not %dx%d" % [key, RW, RH])
	var raw: Variant = ctx.get_value("route_raw")
	var blist: Variant = ctx.get_value("bridge_list")
	var rp: Variant = ctx.get_value("route_pairs")
	if not (raw is Dictionary) or not (blist is Dictionary) or not (rp is Dictionary):
		return ctx.fail("RouteShape: route_raw, bridge_list or route_pairs missing")
	var prs: Array = (rp as Dictionary).get("pairs", [])
	var runs: Array = (raw as Dictionary).get("runs", [])
	var g: Dictionary = _grid(ctx, runs, (blist as Dictionary).get("bridges", []))
	var lines: Array = []
	for run_v: Variant in runs:
		var rw: Dictionary = run_v
		var flat: PackedFloat32Array = shape_run(rw, g)
		if flat.is_empty():
			continue
		var pts: Array = []
		for v: float in flat:
			pts.append(roundf(v * 1000.0) / 1000.0)
		var stub: Vector2i = g["stub"]
		var ln: Dictionary = {"pts": pts, "ja": rw.get("ja", false), "jb": rw.get("jb", false), "stub_a": stub.x,
			"stub_b": stub.y, "bridge_a": rw.get("bridge_a", -1), "bridge_b": rw.get("bridge_b", -1),
			"dark": rw.get("dark", false)}
		var pi: int = int(rw.get("pair", -1))
		if pi >= 0 and pi < prs.size() and bool((prs[pi] as Dictionary).get("manual", false)):
			ln["manual"] = true
		lines.append(ln)
	ctx.put_json("route_shaped", {"version": 1, "lines": lines})
	ctx.log("shape lines %d dropped %d" % [lines.size(), runs.size() - lines.size()])
	return true

func _grid(ctx: MapBakeContext, runs: Array, bridges: Array) -> Dictionary:
	var codes: PackedByteArray = RouteLand.levels(ctx, false)
	var used: PackedByteArray = PackedByteArray()
	used.resize(RW * RH)
	var deck: PackedByteArray = used.duplicate()
	for r: Variant in runs:
		for c: Variant in (r as Dictionary)["cells"]:
			used[int(c)] = 1
	var bends: PackedVector2Array = PackedVector2Array()
	for b: Variant in bridges:
		var pts: Array = (b as Dictionary)["pts"]
		bends.append(Vector2(float(pts[0]), float(pts[1])))
		bends.append(Vector2(float(pts[pts.size() - 2]), float(pts[pts.size() - 1])))
		for k: int in range(0, pts.size() - 1, 2):
			for dz: int in range(-DECK_PX, DECK_PX + 1):
				for dx: int in range(-DECK_PX, DECK_PX + 1):
					var j: int = cell_of(Vector2(float(pts[k]) + dx, float(pts[k + 1]) + dz))
					if j >= 0:
						deck[j] = 1
	var cl: PackedVector2Array = PackedVector2Array()
	cl.resize(RW * RH)
	cl.fill(Vector2(-1.0, -1.0))
	return {"cost": ctx.get_image("route_cost").get_data().to_float32_array(), "levels": RouteGrid.terrace(codes),
		"codes": codes, "occ": ctx.get_image("occupancy").get_data(), "river": ctx.get_image("river_mask").get_data(),
		"used": used, "deck": deck, "bends": bends, "cl": cl, "stub": Vector2i.ZERO}

#Flat x, z px of one run; empty when the run collapses. g["stub"] receives the final head and tail point counts.
static func shape_run(rn: Dictionary, g: Dictionary) -> PackedFloat32Array:
	var cells: Array = rn["cells"]
	var sa: int = int(rn["stub_a"])
	var sb: int = int(rn["stub_b"])
	g["stub"] = Vector2i.ZERO
	if cells.size() - sa - sb < 1:
		return PackedFloat32Array()
	var raw: PackedVector2Array = centres(cells)
	if rn.get("ja", false):
		raw[sa] = snap_end(raw[sa], g)
	if rn.get("jb", false):
		raw[raw.size() - sb - 1] = snap_end(raw[raw.size() - sb - 1], g)
	var head: PackedVector2Array = RouteShapeOps.resample(raw.slice(0, sa), 1.0) if sa > 0 else PackedVector2Array()
	var tail: PackedVector2Array = RouteShapeOps.resample(raw.slice(raw.size() - sb), 1.0) if sb > 0 else PackedVector2Array()
	var line: PackedVector2Array = head + RouteShapeOps.smooth(raw.slice(sa, raw.size() - sb), g) + tail
	line = RouteShapeOps.despike(line)
	line = RouteShapeOps.unkink(line, g)
	line = RouteShapeOps.fill(line)
	line = RouteShapeOps.ledge(line, raw.slice(sa, raw.size() - sb), g)
	line = RouteShapeOps.hooks(line)
	line = RouteShapeOps.fill(line)
	var cl: PackedVector2Array = g["cl"]
	var ext: float = 0.0
	for p: Vector2 in line:
		if cell_of(p) >= 0:
			cl[cell_of(p)] = p
		ext = maxf(ext, p.distance_to(line[0]))
	if ext < MIN_EXTENT_PX and line[0].distance_to(line[line.size() - 1]) < MIN_EXTENT_PX:
		return PackedFloat32Array()
	line = RouteShapeOps.trim(line, g)
	var na: int = stub_len(line, PackedInt32Array(cells.slice(0, sa)), false)
	var nb: int = stub_len(line, PackedInt32Array(cells.slice(cells.size() - sb)), true)
	g["stub"] = Vector2i(na, mini(nb, line.size() - na))
	var out: PackedFloat32Array = PackedFloat32Array()
	for p: Vector2 in line:
		out.append(p.x)
		out.append(p.y)
	return out

#Points at one end of line whose cell is a stub cell, counted until the first that is not.
static func stub_len(line: PackedVector2Array, stub_cells: PackedInt32Array, from_end: bool) -> int:
	var n: int = 0
	while n < line.size() and stub_cells.has(cell_of(line[line.size() - 1 - n if from_end else n])):
		n += 1
	return n

static func row_of(j: int) -> int:
	return floori(float(j) / float(RW))

static func cell_of(p: Vector2) -> int:
	return MapConst.cell(p.x, p.y)

static func is_open(g: Dictionary, j: int) -> bool:
	if j < 0:
		return false
	var occ: int = (g["occ"] as PackedByteArray)[j]
	var passable: bool = (g["cost"] as PackedFloat32Array)[j] < OPEN_COST and occ != 1 and occ != 3
	return (g["used"] as PackedByteArray)[j] == 1 or passable

static func level_at(g: Dictionary, p: Vector2) -> int:
	var j: int = cell_of(p)
	return 0 if j < 0 else (g["levels"] as PackedByteArray)[j]

static func is_deck(g: Dictionary, p: Vector2) -> bool:
	var j: int = cell_of(p)
	return j >= 0 and (g["deck"] as PackedByteArray)[j] == 1

#True when any 8-neighbour of cell j sits on another level.
static func is_edge(g: Dictionary, j: int) -> bool:
	return j >= 0 and level_edge(g["levels"], RW, RH, j)

#True when any 8-neighbour of cell j in an rw x rh level grid sits on another level.
static func level_edge(lv: PackedByteArray, rw: int, rh: int, j: int) -> bool:
	var x: int = j % rw
	var z: int = floori(float(j) / float(rw))
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if lv[clampi(z + dz, 0, rh - 1) * rw + clampi(x + dx, 0, rw - 1)] != lv[j]:
				return true
	return false

static func ok_at(g: Dictionary, p: Vector2, l0: int, e0: bool) -> bool:
	var j: int = cell_of(p)
	return is_open(g, j) and (g["levels"] as PackedByteArray)[j] == l0 and (e0 or not is_edge(g, j))

static func centres(cells: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for c: Variant in cells:
		out.append(Vector2(float((int(c) % RW) * 2 + 1), float(row_of(int(c)) * 2 + 1)))
	return out

#Nearest drawn centre line point of an earlier run within SNAP_CELLS cells, else p.
static func snap_end(p: Vector2, g: Dictionary) -> Vector2:
	var cl: PackedVector2Array = g["cl"]
	var cx: int = int(MapRng.jround(p.x)) >> 1
	var cz: int = int(MapRng.jround(p.y)) >> 1
	var best: float = 1.0e9
	var hit: Vector2 = p
	for z: int in range(maxi(0, cz - SNAP_CELLS), mini(RH, cz + SNAP_CELLS + 1)):
		for x: int in range(maxi(0, cx - SNAP_CELLS), mini(RW, cx + SNAP_CELLS + 1)):
			var q: Vector2 = cl[z * RW + x]
			if q.x >= 0.0 and p.distance_squared_to(q) < best:
				best = p.distance_squared_to(q)
				hit = q
	return hit
