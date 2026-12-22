@tool
class_name BakeWaterFlow extends MapBakeStep

#RG8 block grid for the river and lake motion in map_terrain. R: flow angle in ANGLE_STEPS steps (0 east, counter
#clockwise on the map) in bits 0-5 and the class in bits 6-7 (NONE, RIVER, LAKE for lakes and ponds, SEA). G: speed,
#SPEED_MOUTH at a mouth falling to SPEED_SOURCE at the farthest source of the same water body, 0 off rivers.
#Downstream is the 8-way breadth first distance from the mouths through river and lake cells that never climbs a level.
#A body with no sea contact, and each part the mouth front cannot reach without climbing, drains to its own lowest
#cells; a river cell with no neighbour nearer the mouth at or below its level is written as still LAKE.

const STAGE := 5
const HELPER_REV := 1
const NONE: int = 0
const RIVER: int = 1
const LAKE: int = 2
const SEA: int = 3
const ANGLE_STEPS: int = 64
const SPEED_MOUTH: int = 255
const SPEED_SOURCE: int = 96
const UNSET: int = 0x7fffffff
#Octant k neighbour offsets and unit vectors; k * 8 is its angle step.
const DX: PackedInt32Array = [1, 1, 0, -1, -1, -1, 0, 1]
const DY: PackedInt32Array = [0, -1, -1, -1, 0, 1, 1, 1]
const UX: PackedFloat32Array = [1.0, 0.70710678, 0.0, -0.70710678, -1.0, -0.70710678, 0.0, 0.70710678]
const UY: PackedFloat32Array = [0.0, -0.70710678, -1.0, -0.70710678, 0.0, 0.70710678, 1.0, 0.70710678]
#Straight neighbours first, so a tie keeps the straight step.
const SCAN: PackedInt32Array = [0, 2, 4, 6, 1, 3, 5, 7]
const STAT_KEYS: PackedStringArray = ["river", "mouths", "still", "inland", "inland_seeds", "isolated", "pooled"]


func _init() -> void:
	inputs = PackedStringArray(["river_mask", "sea_frac", "block_level"])
	optional = PackedStringArray(["pond_mask", "settle_level", "route_level"])
	outputs = PackedStringArray(["water_flow"])


func run(ctx: MapBakeContext) -> bool:
	var river: Image = ctx.get_image("river_mask")
	var sea: Image = ctx.get_image("sea_frac")
	if river == null or sea == null:
		return ctx.fail("BakeWaterFlow: river_mask or sea_frac missing")
	var w: int = river.get_width()
	var h: int = river.get_height()
	var lv: PackedByteArray = RouteLand.levels(ctx, true)
	if sea.get_size() != river.get_size() or lv.size() != w * h:
		return ctx.fail("BakeWaterFlow: block_level missing or its size differs from river_mask and sea_frac")
	var pond: Image = ctx.get_image("pond_mask")
	var pb: PackedByteArray = PackedByteArray()
	if pond != null and pond.get_size() == river.get_size():
		pb = pond.get_data()
		BakeTerrainGreedy.mark_pond(lv, pb)
	var t0: int = Time.get_ticks_msec()
	var stats: Dictionary = {}
	var flow: PackedByteArray = build(classes(river.get_data(), sea.get_data(), pb), lv, w, h, stats)
	ctx.put_image("water_flow", Image.create_from_data(w, h, false, Image.FORMAT_RG8, flow), true)
	var counts: Array = []
	for key: String in STAT_KEYS:
		counts.append(stats[key])
	ctx.log("water_flow: river cells %d, mouth cells %d, no downstream %d, inland basins %d (%d seeds), isolated %d, pooled %d"
		% counts)
	ctx.log("water_flow: %d ms, %d bytes, budget left %d bytes" % [Time.get_ticks_msec() - t0, flow.size(),
		MapConst.BAKED_CAP_BYTES - BakeBudgetCheck.dir_bytes(MapData.BAKED_DIR)])
	return not ctx.failed


#Class byte per cell: SEA where sea_frac reaches MapConst.SEA_BYTE or a shallows block has any sea cover (the coast
#fringe), LAKE for a pond, RIVER for other river_mask water; the map paints its rivers in the lake colours.
static func classes(river: PackedByteArray, sea: PackedByteArray, pond: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(river.size())
	var ponds: bool = pond.size() == river.size()
	for i: int in river.size():
		if sea[i] >= MapConst.SEA_BYTE or (river[i] == BakeHeightRivers.MASK_RIVER and sea[i] > 0):
			out[i] = SEA
		elif ponds and pond[i] != 0:
			out[i] = LAKE
		elif river[i] != 0:
			out[i] = RIVER
	return out


#Octant 0..7 an angle step points into.
static func octant(step: int) -> int:
	return ((step + 4) / 8) % 8


#RG8 bytes for class bytes cls and level codes lv on a w x h grid; stats gains the STAT_KEYS counts.
static func build(cls: PackedByteArray, lv: PackedByteArray, w: int, h: int, stats: Dictionary) -> PackedByteArray:
	var n: int = w * h
	var out: PackedByteArray = PackedByteArray()
	out.resize(n * 2)
	var wet: PackedInt32Array = PackedInt32Array()
	for i: int in n:
		var c: int = cls[i]
		if c != NONE:
			out[i * 2] = c << 6
			if c != SEA:
				wet.append(i)
	var height: PackedFloat32Array = _heights()
	var dist: PackedInt32Array = PackedInt32Array()
	dist.resize(n)
	dist.fill(UNSET)
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(n)
	for key: String in STAT_KEYS:
		stats[key] = 0
	for start: int in wet:
		if seen[start] == 0:
			_flow(_component(start, cls, seen, w, h), cls, lv, height, dist, out, w, h, stats)
	return out


#Mouth distance per cell of each water body holding river cells, UNSET elsewhere; build points the rivers by it.
static func distances(cls: PackedByteArray, lv: PackedByteArray, w: int, h: int) -> PackedInt32Array:
	var height: PackedFloat32Array = _heights()
	var dist: PackedInt32Array = PackedInt32Array()
	dist.resize(w * h)
	dist.fill(UNSET)
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(w * h)
	var stats: Dictionary = {}
	for key: String in STAT_KEYS:
		stats[key] = 0
	for i: int in w * h:
		if seen[i] == 0 and cls[i] == RIVER:
			_body_distances(_component(i, cls, seen, w, h), cls, lv, height, dist, w, h, stats)
	return dist


static func _heights() -> PackedFloat32Array:
	var height: PackedFloat32Array = PackedFloat32Array()
	height.resize(256)
	for l: int in 256:
		height[l] = MapSpace.level_height(l)
	return height


#River and lake cells 8-connected to start, marked in seen.
static func _component(start: int, cls: PackedByteArray, seen: PackedByteArray, w: int, h: int) -> PackedInt32Array:
	var comp: PackedInt32Array = PackedInt32Array([start])
	seen[start] = 1
	var head: int = 0
	while head < comp.size():
		var i: int = comp[head]
		head += 1
		for k: int in 8:
			var j: int = _neighbour(i, k, w, h)
			if j >= 0 and seen[j] == 0 and (cls[j] == RIVER or cls[j] == LAKE):
				seen[j] = 1
				comp.append(j)
	return comp


static func _neighbour(i: int, k: int, w: int, h: int) -> int:
	var x: int = i % w + DX[k]
	var y: int = i / w + DY[k]
	return -1 if x < 0 or y < 0 or x >= w or y >= h else y * w + x


static func _touches(i: int, c: int, cls: PackedByteArray, w: int, h: int) -> bool:
	for k: int in 8:
		var j: int = _neighbour(i, k, w, h)
		if j >= 0 and cls[j] == c:
			return true
	return false


#Distances, angles and speeds for the river cells of one water body; a body without river cells keeps its class only.
static func _flow(comp: PackedInt32Array, cls: PackedByteArray, lv: PackedByteArray, height: PackedFloat32Array,
		dist: PackedInt32Array, out: PackedByteArray, w: int, h: int, stats: Dictionary) -> void:
	var rivers: PackedInt32Array = PackedInt32Array()
	var loc: Dictionary = {}
	for i: int in comp:
		if cls[i] == RIVER:
			loc[i] = rivers.size()
			rivers.append(i)
	if rivers.is_empty():
		return
	stats["river"] += rivers.size()
	var far: int = maxi(_body_distances(comp, cls, lv, height, dist, w, h, stats), 1)
	var rc: int = rivers.size()
	var down: PackedInt32Array = PackedInt32Array()
	down.resize(rc)
	var ux: PackedFloat32Array = PackedFloat32Array()
	ux.resize(rc)
	var uy: PackedFloat32Array = PackedFloat32Array()
	uy.resize(rc)
	var un: PackedInt32Array = PackedInt32Array()
	un.resize(rc)
	for r: int in rc:
		down[r] = _down(rivers[r], cls, lv, height, dist, w, h)
	for r: int in rc:
		var k: int = down[r]
		var q: int = int(loc.get(_neighbour(rivers[r], k, w, h), -1)) if k >= 0 else -1
		if q >= 0:
			ux[q] += UX[k]
			uy[q] += UY[k]
			un[q] += 1
	for r: int in rc:
		var i: int = rivers[r]
		var k: int = down[r]
		if k < 0:
			out[i * 2] = LAKE << 6
			if _touches(i, RIVER, cls, w, h) or _touches(i, LAKE, cls, w, h) or _touches(i, SEA, cls, w, h):
				stats["still"] += 1
			else:
				stats["isolated"] += 1
			continue
		var vx: float = UX[k]
		var vy: float = UY[k]
		var q: int = int(loc.get(_neighbour(i, k, w, h), -1))
		if q >= 0 and down[q] >= 0:
			vx += UX[down[q]]
			vy += UY[down[q]]
		if un[r] > 0:
			vx += ux[r] / un[r]
			vy += uy[r] / un[r]
		var step: int = k * 8
		if vx * vx + vy * vy > 0.01:
			var s: int = posmod(roundi(atan2(-vy, vx) / TAU * ANGLE_STEPS), ANGLE_STEPS)
			if _downstream(i, octant(s), cls, lv, height, dist, w, h):
				step = s
		out[i * 2] = (RIVER << 6) | step
		out[i * 2 + 1] = SPEED_MOUTH - (SPEED_MOUTH - SPEED_SOURCE) * dist[i] / far


#Distances for one water body from its mouths, or its lowest cells without sea contact; each part left unreached then
#drains to its own lowest cells, numbered on past the farthest cell so far. Returns the farthest distance.
static func _body_distances(comp: PackedInt32Array, cls: PackedByteArray, lv: PackedByteArray,
		height: PackedFloat32Array, dist: PackedInt32Array, w: int, h: int, stats: Dictionary) -> int:
	var seeds: PackedInt32Array = PackedInt32Array()
	for i: int in comp:
		if _touches(i, SEA, cls, w, h):
			seeds.append(i)
	stats["mouths"] += seeds.size()
	if seeds.is_empty():
		seeds = _low_cells(comp, cls, lv, height)
		stats["inland"] += 1
		stats["inland_seeds"] += seeds.size()
	var far: int = _distances(seeds, 0, cls, lv, height, dist, w, h)
	var left: PackedInt32Array = _unreached(comp, dist)
	stats["pooled"] += left.size()
	while not left.is_empty():
		far = maxi(far, _distances(_low_cells(left, cls, lv, height), far + 1, cls, lv, height, dist, w, h))
		left = _unreached(left, dist)
	return far


#Lowest cells of a body with no sea contact; its lake cells among them when it has any.
static func _low_cells(comp: PackedInt32Array, cls: PackedByteArray, lv: PackedByteArray,
		height: PackedFloat32Array) -> PackedInt32Array:
	var low: float = INF
	for i: int in comp:
		low = minf(low, height[lv[i]])
	var all: PackedInt32Array = PackedInt32Array()
	var lakes: PackedInt32Array = PackedInt32Array()
	for i: int in comp:
		if height[lv[i]] <= low:
			all.append(i)
			if cls[i] == LAKE:
				lakes.append(i)
	return lakes if not lakes.is_empty() else all


#Breadth first distance from seeds at base, stepping only onto unset river and lake cells at or above the current
#height. Returns the largest distance set.
static func _distances(seeds: PackedInt32Array, base: int, cls: PackedByteArray, lv: PackedByteArray,
		height: PackedFloat32Array, dist: PackedInt32Array, w: int, h: int) -> int:
	var queue: PackedInt32Array = seeds.duplicate()
	for i: int in seeds:
		dist[i] = base
	var far: int = base
	var head: int = 0
	while head < queue.size():
		var a: int = queue[head]
		head += 1
		var ha: float = height[lv[a]]
		for k: int in 8:
			var j: int = _neighbour(a, k, w, h)
			if j < 0 or dist[j] != UNSET or (cls[j] != RIVER and cls[j] != LAKE) or height[lv[j]] < ha:
				continue
			dist[j] = dist[a] + 1
			far = maxi(far, dist[j])
			queue.append(j)
	return far


static func _unreached(cells: PackedInt32Array, dist: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in cells:
		if dist[i] == UNSET:
			out.append(i)
	return out


#Octant of the lowest-distance neighbour downstream of cell i and not above its level (sea counts -1); a sink cell of
#an inland body may point into a lake cell of the same distance. -1 when no neighbour qualifies.
static func _down(i: int, cls: PackedByteArray, lv: PackedByteArray, height: PackedFloat32Array, dist: PackedInt32Array,
		w: int, h: int) -> int:
	var own: int = dist[i]
	var best: int = -1
	var best_d: int = own
	var hi: float = height[lv[i]]
	for k: int in SCAN:
		var j: int = _neighbour(i, k, w, h)
		if j < 0:
			continue
		var d: int = UNSET
		if cls[j] == SEA:
			d = -1
		elif (cls[j] == RIVER or cls[j] == LAKE) and height[lv[j]] <= hi:
			d = dist[j]
		if d == UNSET:
			continue
		if d < best_d or (best < 0 and own == 0 and d == 0 and cls[j] == LAKE):
			best = k
			best_d = d
	return best


#True when octant k of cell i is sea, or a river or lake cell no farther from the mouth than i and not above its level.
static func _downstream(i: int, k: int, cls: PackedByteArray, lv: PackedByteArray, height: PackedFloat32Array,
		dist: PackedInt32Array, w: int, h: int) -> bool:
	var j: int = _neighbour(i, k, w, h)
	if j < 0:
		return false
	if cls[j] == SEA:
		return true
	return (cls[j] == RIVER or cls[j] == LAKE) and dist[j] <= dist[i] and height[lv[j]] <= height[lv[i]]
