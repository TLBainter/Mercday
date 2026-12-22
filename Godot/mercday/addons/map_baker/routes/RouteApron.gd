@tool
class_name RouteApron extends RefCounted

#Bridge end pads, a graded road bed apron and a map-wide despike on the RouteRamp levels.

const PAD_LEN: int = 12
const PAD_HALF: int = 5
const PAD_ONTO: int = 2
const APRON_FLAT: int = 2
const APRON_GRADE: int = 2
const APRON_REACH: int = 6
const APRON_MAX_RAISE: int = 2
const CAP_PASSES: int = 4
const SPIKE_STEP: int = 1
const SPIKE_MIN_NB: int = 6
const SPIKE_PASSES: int = 4
const FAR: int = 255
#block values from RouteRamp: 0 free, 1 blocked, 2 deck, 3 bridge end pad only (bridge_occ 2, nothing else).
const BLOCK_PAD: int = 3
const PADSTEP_MIN: int = 2

#[pad cells changed, apron cells changed, despike cells changed, despike passes, padstep cells]; levels edited in place.
static func apply(levels: PackedByteArray, lines: Array, block: PackedByteArray, settle: PackedByteArray,
		river: PackedByteArray, bridges: Array, rw: int, rh: int) -> PackedInt32Array:
	var pads: PackedInt32Array = PackedInt32Array()
	var n_pad: int = pad(levels, block, settle, bridges, pads, rw, rh)
	var reach: Dictionary = pad_reach(levels, pads, rw, rh)
	var dist: PackedByteArray = PackedByteArray()
	dist.resize(rw * rh)
	dist.fill(FAR)
	var seeds: PackedInt32Array = _seeds(levels, lines, block, river, pads, reach, rw, rh)
	var n_apron: int = apron(levels, seeds, block, settle, river, dist, rw, rh)
	var sp: Vector2i = despike(levels, block, settle, river, dist, rw, rh)
	return PackedInt32Array([n_pad, n_apron, sp.x, sp.y, int(reach["dropped"])])

#Cells changed. Bridges in index order, ends a then b; overlaps keep the higher walk_level. Pad cells go to out.
static func pad(levels: PackedByteArray, block: PackedByteArray, settle: PackedByteArray, bridges: Array,
		out: PackedInt32Array, rw: int, rh: int) -> int:
	var lv: PackedByteArray = PackedByteArray()
	lv.resize(rw * rh)
	for rec_v: Variant in bridges:
		var rec: Dictionary = rec_v
		var wl: int = int(rec.get("walk_level", -1))
		if wl < MapConst.LEVEL_SHORE or wl > 254:
			continue
		var ux: float = float(rec["ux"])
		var uz: float = float(rec["uz"])
		for e: int in 2:
			var p: Array = rec["a"] if e == 0 else rec["b"]
			var sg: float = -1.0 if e == 0 else 1.0
			for d: int in range(-PAD_ONTO, PAD_LEN + 1):
				for w: int in range(-PAD_HALF, PAD_HALF + 1):
					var j: int = BridgeFit.cell(float(p[0]) + sg * ux * d - uz * w, float(p[1]) + sg * uz * d + ux * w, rw, rh)
					if j < 0 or (block[j] != 0 and block[j] != BLOCK_PAD) or settle[j] != 0:
						continue
					if lv[j] == 0:
						out.append(j)
					lv[j] = maxi(lv[j], wl + 1)
	var changed: int = 0
	for j: int in out:
		if levels[j] != lv[j] - 1:
			levels[j] = lv[j] - 1
			changed += 1
	return changed

#{"level": pad terrace + 1 per cell, 0 unreached; "dist": chebyshev steps}: BFS to APRON_REACH, first pad wins.
static func pad_reach(levels: PackedByteArray, pads: PackedInt32Array, rw: int, rh: int) -> Dictionary:
	var lv: PackedByteArray = PackedByteArray()
	lv.resize(rw * rh)
	var dist: PackedByteArray = lv.duplicate()
	dist.fill(FAR)
	for j: int in pads:
		lv[j] = RouteGrid.terrace_of(levels[j]) + 1
	_flood(pads, lv, dist, rw, rh)
	return {"level": lv, "dist": dist}

#Centre-line cells in line order (wet and deck cells skipped), then pad cells; duplicates keep the first. A line cell
#PADSTEP_MIN+ terraces off its reach level is dropped; reach["dropped"] = distinct cells dropped.
static func _seeds(levels: PackedByteArray, lines: Array, block: PackedByteArray, river: PackedByteArray,
		pads: PackedInt32Array, reach: Dictionary, rw: int, rh: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var plv: PackedByteArray = reach["level"]
	var gone: Dictionary = {}
	for ln_v: Variant in lines:
		var pts: Array = (ln_v as Dictionary)["pts"]
		for k: int in range(0, pts.size() - 1, 2):
			var cx: int = int(MapRng.jround(float(pts[k]))) >> 1
			var cz: int = int(MapRng.jround(float(pts[k + 1]))) >> 1
			var j: int = cz * rw + cx if cx >= 0 and cz >= 0 and cx < rw and cz < rh else -1
			if j >= 0 and block[j] != 2 and levels[j] >= MapConst.LEVEL_SHORE and river[j] == 0:
				if plv[j] != 0 and absi(RouteGrid.terrace_of(levels[j]) + 1 - plv[j]) >= PADSTEP_MIN:
					gone[j] = true
				else:
					out.append(j)
	reach["dropped"] = gone.size()
	out.append_array(pads)
	return out

#Cells changed. 8-way BFS to APRON_REACH from the seeds fills dist (chebyshev steps) and each cell's seed level;
#free cells take that level within APRON_FLAT, then +-1 per APRON_GRADE cells; raise <= APRON_MAX_RAISE, none by wet.
#Raised cells are then capped one terrace above every neighbour the apron did not raise (see _cap).
static func apron(levels: PackedByteArray, seeds: PackedInt32Array, block: PackedByteArray, settle: PackedByteArray,
		river: PackedByteArray, dist: PackedByteArray, rw: int, rh: int) -> int:
	var tl: PackedByteArray = levels.duplicate()
	var raised: Dictionary = {}
	var changed: int = 0
	for j: int in _flood(seeds, tl, dist, rw, rh):
		var d: int = dist[j]
		if d == 0 or block[j] != 0 or settle[j] != 0:
			continue
		var l: int = levels[j]
		var a: int = maxi(0, ceili(float(d - APRON_FLAT) / float(APRON_GRADE)))
		var v: int = mini(clampi(l, tl[j] - a, tl[j] + a), l + APRON_MAX_RAISE)
		if v > l and _near_wet(levels, river, j, rw, rh):
			v = l
		v = maxi(v, mini(l, MapConst.LEVEL_SHORE + 1))
		if v > l:
			raised[j] = l
		if v != l:
			levels[j] = v
			changed += 1
	return changed - _cap(levels, raised, rw, rh)

#Cells put back to their own level. raised maps each raised cell to its level before the apron. A raised cell ends at most
#one terrace above each 8-neighbour not above its own level before the apron (near wet, blocked, held, unreached or
#unraised), never below its own level; repeated to a fixpoint within CAP_PASSES passes.
static func _cap(levels: PackedByteArray, raised: Dictionary, rw: int, rh: int) -> int:
	for pass_i: int in CAP_PASSES:
		var moved: bool = false
		for j: int in raised:
			var x: int = j % rw
			var z: int = floori(float(j) / float(rw))
			var lo: int = FAR
			for dz: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var nb: int = j + dz * rw + dx
					if (dx != 0 or dz != 0) and x + dx >= 0 and z + dz >= 0 and x + dx < rw and z + dz < rh \
							and levels[nb] <= int(raised.get(nb, levels[nb])):
						lo = mini(lo, levels[nb])
			var top: int = maxi(lo + 1 if lo > MapConst.LEVEL_SHORE else lo, int(raised[j]))
			if levels[j] > top:
				levels[j] = top
				moved = true
		if not moved:
			break
	var back: int = 0
	for j: int in raised:
		back += 1 if levels[j] == int(raised[j]) else 0
	return back

#Reached cells in BFS order: seeds still FAR in dist get 0, then 8-way to APRON_REACH; a cell copies tl of its claimer.
static func _flood(seeds: PackedInt32Array, tl: PackedByteArray, dist: PackedByteArray, rw: int, rh: int) -> PackedInt32Array:
	var q: PackedInt32Array = PackedInt32Array()
	for j: int in seeds:
		if dist[j] == FAR:
			dist[j] = 0
			q.append(j)
	var head: int = 0
	while head < q.size() and dist[q[head]] < APRON_REACH:
		var j: int = q[head]
		head += 1
		var x: int = j % rw
		var z: int = floori(float(j) / float(rw))
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				if x + dx >= 0 and z + dz >= 0 and x + dx < rw and z + dz < rh and dist[j + dz * rw + dx] == FAR:
					var nb: int = j + dz * rw + dx
					dist[nb] = dist[j] + 1
					tl[nb] = tl[j]
					q.append(nb)
	return q

#Vector2i(cells changed, passes run). Jacobi passes; pass 1 scans the whole grid, later passes the dirty ring.
static func despike(levels: PackedByteArray, block: PackedByteArray, settle: PackedByteArray, river: PackedByteArray,
		dist: PackedByteArray, rw: int, rh: int) -> Vector2i:
	var mark: PackedByteArray = PackedByteArray()
	mark.resize(rw * rh)
	var seen: PackedByteArray = mark.duplicate()
	var scan: PackedInt32Array = PackedInt32Array()
	var total: int = 0
	var passes: int = 0
	for pass_i: int in SPIKE_PASSES:
		var hits: PackedInt32Array = PackedInt32Array()
		if pass_i == 0:
			for z: int in range(1, rh - 1):
				for j: int in range(z * rw + 1, z * rw + rw - 1):
					if levels[j] > mini(mini(levels[j - 1], levels[j + 1]), levels[j - rw]):
						_spike(levels, block, settle, river, dist, j, rw, hits)
		else:
			for j: int in scan:
				_spike(levels, block, settle, river, dist, j, rw, hits)
		if hits.is_empty():
			break
		passes += 1
		scan = PackedInt32Array()
		for k: int in range(0, hits.size(), 2):
			var j: int = hits[k]
			levels[j] = hits[k + 1]
			if seen[j] == 0:
				seen[j] = 1
				total += 1
			var x: int = j % rw
			var z: int = floori(float(j) / float(rw))
			for dz: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var nb: int = j + dz * rw + dx
					if x + dx >= 1 and z + dz >= 1 and x + dx < rw - 1 and z + dz < rh - 1 and mark[nb] != pass_i + 1:
						mark[nb] = pass_i + 1
						scan.append(nb)
		scan.sort()
	return Vector2i(total, passes)

#New code for an interior cell that sits >= SPIKE_STEP above SPIKE_MIN_NB dry neighbours: the upper median of its 8,
#never below LEVEL_SHORE + 1, appended to hits as j, code.
static func _spike(levels: PackedByteArray, block: PackedByteArray, settle: PackedByteArray, river: PackedByteArray,
		dist: PackedByteArray, j: int, rw: int, hits: PackedInt32Array) -> void:
	var v: int = levels[j]
	if v < MapConst.LEVEL_SHORE + 2 or block[j] != 0 or settle[j] != 0 or dist[j] <= APRON_FLAT:
		return
	var low: int = 0
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var l: int = levels[j + dz * rw + dx]
			if v - l >= SPIKE_STEP and l >= MapConst.LEVEL_SHORE and river[j + dz * rw + dx] == 0:
				low += 1
	if low < SPIKE_MIN_NB:
		return
	var nbs: PackedInt32Array = PackedInt32Array([levels[j - rw - 1], levels[j - rw], levels[j - rw + 1], levels[j - 1],
		levels[j + 1], levels[j + rw - 1], levels[j + rw], levels[j + rw + 1]])
	nbs.sort()
	hits.append_array(PackedInt32Array([j, maxi(nbs[4], MapConst.LEVEL_SHORE + 1)]))

static func _near_wet(levels: PackedByteArray, river: PackedByteArray, j: int, rw: int, rh: int) -> bool:
	var x: int = j % rw
	var z: int = floori(float(j) / float(rw))
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if x + dx < 0 or z + dz < 0 or x + dx >= rw or z + dz >= rh:
				continue
			var nb: int = j + dz * rw + dx
			if levels[nb] < MapConst.LEVEL_SHORE or river[nb] != 0:
				return true
	return false
