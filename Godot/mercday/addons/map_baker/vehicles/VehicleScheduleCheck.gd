@tool
class_name VehicleScheduleCheck extends RefCounted

#Conflicts: two moving ambient vehicles in one zone at one sample. Coaches run over period_min; trains meet
#only trains over the longest train cycle. solve steps every offset by whole days from DEPART_CLOCK (best effort).

const TRIES := 2000
const CLASS_ORDER: PackedStringArray = ["train", "pair", "nation"]


#(zone, first, last sample) triples per step_min of moving quads only; span bounds are outside points except at km 0
#and the path end.
static func occupancy(route: Dictionary, zones: MapVehicleZones, step_min: int) -> PackedInt32Array:
	var cum: Array = route.get("cum_km", [])
	var top: float = float(cum[-1]) - VehicleTimetable.EPS if not cum.is_empty() else 0.0
	var sp: PackedFloat32Array = VehicleTimetable.zone_spans(route.get("path", []), cum, zones)
	var seg: PackedFloat32Array = PackedFloat32Array(route.get("seg", []))
	var out: PackedInt32Array = PackedInt32Array()
	for q: int in range(0, seg.size() - 3, 4):
		if seg[q + 1] <= seg[q] or seg[q + 2] == seg[q + 3]: continue
		var k: Vector2 = Vector2(seg[q + 2], seg[q + 3])
		for s: int in range(0, sp.size() - 2, 3):
			var a: float = maxf(minf(k.x, k.y), sp[s + 1] + (VehicleTimetable.EPS if sp[s + 1] > 0.0 else 0.0))
			var b: float = minf(maxf(k.x, k.y), sp[s + 2] - (VehicleTimetable.EPS if sp[s + 2] < top else 0.0))
			if a > b: continue
			var f: Vector2 = Vector2((a - k.x) / (k.y - k.x), (b - k.x) / (k.y - k.x))
			var s0: int = ceili((seg[q] + minf(f.x, f.y) * (seg[q + 1] - seg[q])) / step_min)
			var s1: int = floori((seg[q] + maxf(f.x, f.y) * (seg[q + 1] - seg[q])) / step_min)
			if s1 >= s0: out.append_array(PackedInt32Array([int(sp[s]), s0, s1]))
	return out


static func conflicts(routes: Array[Dictionary], zones: MapVehicleZones, period_min: int, step_min: int) -> int:
	var lists: Dictionary = {}
	var wins: Vector2i = Vector2i(floori(period_min / float(step_min)), _train_window(routes, step_min))
	for v: int in routes.size():
		var train: bool = routes[v].get("kind", "") == "train"
		var cells: PackedInt32Array = _unroll(occupancy(routes[v], zones, step_min), routes[v], step_min, wins, train)
		for i: int in range(0, cells.size() - 2, 3):
			(lists.get_or_add(cells[i] * 2 + int(train), []) as Array).append(Vector3i(cells[i + 1], cells[i + 2], v))
	var n: int = 0
	for key: int in lists:
		var row: Array = lists[key]
		row.sort_custom(func(x: Vector3i, y: Vector3i) -> bool: return x.x < y.x)
		for i: int in row.size():
			var j: int = i + 1
			while j < row.size() and (row[j] as Vector3i).x <= (row[i] as Vector3i).y:
				n += 1 if (row[j] as Vector3i).z != (row[i] as Vector3i).z else 0
				j += 1
	return n


#Sets offset_min per route, trains first, then pair and nation coaches; keeps the first clash-free offset.
static func solve(routes: Array[Dictionary], zones: MapVehicleZones) -> void:
	var dt: int = MapVehicleConst.STEP_CHECK_MIN
	var wins: Vector2i = Vector2i(floori(MapVehicleConst.PERIOD_MIN / float(dt)), _train_window(routes, dt))
	var rank: PackedInt32Array = PackedInt32Array(routes.map(
		func(r: Dictionary) -> int: return CLASS_ORDER.find(String(r.get("class", "")))))
	var order: Array = range(routes.size())
	order.sort_custom(func(x: int, y: int) -> bool: return rank[x] < rank[y] or (rank[x] == rank[y] and x < y))
	var placed: Dictionary = {}
	for v: int in order:
		var r: Dictionary = routes[v]
		var train: bool = r.get("kind", "") == "train"
		var occ: PackedInt32Array = occupancy(r, zones, dt)
		var stride: int = VehicleTimetable.DAY
		var base: int = VehicleTimetable.DEPART_CLOCK
		var best: Vector2i = Vector2i(0, 1 << 30)
		for k: int in mini(TRIES, maxi(1, ceili(int(r.get("cycle_min", 0)) / float(stride)))):
			r["offset_min"] = base + k * stride
			var hits: int = _hits(placed, _unroll(occ, r, dt, wins, train), train)
			if hits < best.y: best = Vector2i(k, hits)
			if hits == 0: break
		r["offset_min"] = base + best.x * stride
		var cells: PackedInt32Array = _unroll(occ, r, dt, wins, train)
		for i: int in range(0, cells.size() - 2, 3):
			var row: Array = placed.get(cells[i] * 2 + int(train), [PackedInt32Array(), PackedInt32Array()])
			var starts: PackedInt32Array = row[0]
			var max_end: PackedInt32Array = row[1]
			var at: int = starts.bsearch(cells[i + 1])
			starts.insert(at, cells[i + 1])
			max_end.insert(at, maxi(cells[i + 2], max_end[at - 1] if at > 0 else -1))
			for j: int in range(at + 1, max_end.size()): max_end[j] = maxi(max_end[j], cells[i + 2])
			placed[cells[i] * 2 + int(train)] = [starts, max_end]


#Absolute (zone, s0, s1) cells over the window (wins.x coaches, wins.y trains), cycle copies from one before the offset:
#a copy outside the window drops, one crossing an edge clips (no wrap).
static func _unroll(occ: PackedInt32Array, r: Dictionary, dt: int, wins: Vector2i, train: bool) -> PackedInt32Array:
	var cyc: int = maxi(1, floori(int(r.get("cycle_min", 0)) / float(dt)))
	var off: int = floori(int(r.get("offset_min", 0)) / float(dt))
	var win: int = wins.y if train else wins.x
	var out: PackedInt32Array = PackedInt32Array()
	for rep: int in range(-1, ceili(win / float(cyc)) + 1):
		for i: int in range(0, occ.size() - 2, 3):
			var a: int = occ[i + 1] + off + rep * cyc
			var b: int = occ[i + 2] + off + rep * cyc
			if a >= win or b < 0: continue
			out.append_array(PackedInt32Array([occ[i], maxi(a, 0), mini(b, win - 1)]))
	return out


#A placed row is [starts ascending, running max of ends], so one bsearch finds any overlap.
static func _hits(placed: Dictionary, cells: PackedInt32Array, train: bool) -> int:
	var n: int = 0
	for i: int in range(0, cells.size() - 2, 3):
		var row: Array = placed.get(cells[i] * 2 + int(train), [])
		if row.is_empty(): continue
		var at: int = (row[0] as PackedInt32Array).bsearch(cells[i + 2] + 1) - 1
		n += 1 if at >= 0 and (row[1] as PackedInt32Array)[at] >= cells[i + 1] else 0
	return n


static func _train_window(routes: Array[Dictionary], dt: int) -> int:
	var w: int = 1
	for r: Dictionary in routes:
		if r.get("kind", "") == "train": w = maxi(w, floori(int(r.get("cycle_min", 0)) / float(dt)))
	return w
