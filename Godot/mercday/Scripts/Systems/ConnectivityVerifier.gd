class_name ConnectivityVerifier

static func spawns_connected(area: BattlefieldArea) -> bool:
	var seeds: Array[Vector2i] = []
	for seed_cell: Vector2i in area.spawn_zone_a.keys():
		if not area.is_obstacle(seed_cell) and _spawn_cell_has_exit(area, seed_cell, PathCost.DIRS8):
			seeds.append(seed_cell)
	var step_ok := func(curr: Vector2i, nxt: Vector2i) -> bool:
		return _spawn_step_ok(area, curr, nxt) \
			and (area.spawn_zone_b.has(nxt) or _spawn_cell_has_exit(area, nxt, PathCost.DIRS8))
	var in_b := func(cell: Vector2i) -> bool: return area.spawn_zone_b.has(cell)
	return _flood(area, seeds, step_ok, PathCost.DIRS8, in_b).keys().any(in_b)


static func carve_corridor(area: BattlefieldArea) -> void:
	var max_carve: int = (area.width + area.length) * 4
	var passes := 0
	var connected: bool = spawns_connected(area)
	while not connected and passes < max_carve:
		var step_log: Array[String] = _carve_spawn_corridor_step(area)
		for entry: String in step_log:
			area.generation_log.append("Carve step %d: %s" % [passes + 1, entry.strip_edges()])
		passes += 1
		connected = spawns_connected(area)
	if not connected:
		push_warning("Hard guarantee pass: direct corridor carve between spawns")
		connected = _carve_direct_corridor(area, area.spawn_center_a, area.spawn_center_b)
	area.generation_log.append("Connectivity: %s after %d carve step(s)" % [
		"CONNECTED" if connected else "DISCONNECTED", passes])


static func remove_pockets(area: BattlefieldArea) -> void:
	var step_ok := func(from: Vector2i, to: Vector2i) -> bool:
		return _spawn_step_ok(area, from, to)
	var reachable: Dictionary = _flood(area, _open_cells(area, area.spawn_zone_a), step_ok)

	var pockets: Array[Vector2i] = []
	for y: int in range(area.length):
		for x: int in range(area.width):
			var pos := Vector2i(x, y)
			if area._in_spawn_zone(pos):
				continue
			if not area.is_obstacle(pos) and not reachable.has(pos) \
					and not area.building_interiors.has(pos) and not area.jagged_cells.has(pos):
				pockets.append(pos)

	if pockets.is_empty():
		area.generation_log.append("Pocket check: no isolated walkable cells")
		return

	var carved := 0
	for pc: Vector2i in pockets:
		if reachable.has(pc):
			continue
		var best: Vector2i = _nearest(reachable, pc)
		if best == Vector2i(-1, -1):
			continue
		for step: Vector2i in _walk(best, pc):
			_erase_cell(area, step)
			area.terrain_heights[step] = 0.0
			area.reserved_corridor_cells[step] = true
			reachable[step] = true
			carved += 1
		reachable[pc] = true

	area.generation_log.append("Pocket check: %d pocket cell(s) found, %d cell(s) carved to connect" % [pockets.size(), carved])


static func _spawn_step_ok(area: BattlefieldArea, from: Vector2i, to: Vector2i) -> bool:
	if not area.in_bounds(to):
		return false
	if area.jagged_cells.has(to):
		return false
	var obs: Dictionary = area.get_obs(to, 0)
	if not obs.is_empty():
		var ct: String = obs.get("cell_type", "")
		if ct == "wall":
			return false
		if ct == "door":
			if not OpenCloseState.is_open(obs):
				return false
		else:
			var d_data: ObstacleData = obs.get("data") as ObstacleData
			if d_data != null and not d_data.passthrough and not d_data.ramp:
				return false
	return not _step_blocked(area, from, to)


static func _spawn_cell_has_exit(area: BattlefieldArea, cell: Vector2i, dirs: Array[Vector2i]) -> bool:
	for d: Vector2i in dirs:
		if _spawn_step_ok(area, cell, cell + d):
			return true
	return false


#Breadth-first flood over dirs from the seeds; step_ok(from, to) admits a step. Keys keep the visit order.
#A valid stop(cell) ends the flood at the first visited cell it accepts.
static func _flood(area: BattlefieldArea, seeds: Array[Vector2i], step_ok: Callable,
		dirs: Array[Vector2i] = PathCost.DIRS8, stop: Callable = Callable()) -> Dictionary:
	var reached: Dictionary = {}
	var queue: Array[Vector2i] = []
	for s: Vector2i in seeds:
		if not reached.has(s):
			reached[s] = true
			queue.append(s)
	var qi := 0
	while qi < queue.size():
		var curr: Vector2i = queue[qi]
		qi += 1
		if stop.is_valid() and bool(stop.call(curr)):
			break
		for d: Vector2i in dirs:
			var nxt: Vector2i = curr + d
			if not area.in_bounds(nxt) or reached.has(nxt):
				continue
			if not step_ok.call(curr, nxt):
				continue
			reached[nxt] = true
			queue.append(nxt)
	return reached


#Zone cells that hold no obstacle, in key order.
static func _open_cells(area: BattlefieldArea, zone: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in zone.keys():
		if not area.is_obstacle(c):
			out.append(c)
	return out


static func _carve_spawn_corridor_step(area: BattlefieldArea) -> Array[String]:
	var spawn_a: Vector2i = area.spawn_center_a
	var spawn_b: Vector2i = area.spawn_center_b

	var seeds: Array[Vector2i] = [spawn_a]
	var step_ok := func(from: Vector2i, to: Vector2i) -> bool:
		return _spawn_step_ok(area, from, to) and _spawn_cell_has_exit(area, to, PathCost.DIRS8)
	var visited: Dictionary = _flood(area, seeds, step_ok)

	var best_pos := Vector2i(-1, -1)
	var best_score := INF

	for y: int in range(area.length):
		for x: int in range(area.width):
			var pos := Vector2i(x, y)
			var obs: Dictionary = area.get_obs(pos, 0)
			var is_blocking: bool = _blocking_type(obs) != ""
			if not is_blocking:
				if not _spawn_cell_has_exit(area, pos, PathCost.DIRS8):
					is_blocking = true
				elif _terrain_blocks(area, pos):
					is_blocking = true
				if not is_blocking:
					continue

			var adj_to_frontier := false
			for d: Vector2i in PathCost.DIRS8:
				if visited.has(pos + d):
					adj_to_frontier = true
					break
			if not adj_to_frontier:
				continue

			var cheby_b: float = float(maxi(absi(x - spawn_b.x), absi(y - spawn_b.y)))

			var ax := float(spawn_a.x)
			var ay := float(spawn_a.y)
			var bx := float(spawn_b.x)
			var by_ := float(spawn_b.y)
			var px := float(x)
			var py := float(y)
			var seg_len := Vector2(bx - ax, by_ - ay).length()
			var perp_dist: float
			if seg_len < 0.001:
				perp_dist = Vector2(px - ax, py - ay).length()
			else:
				perp_dist = absf((by_ - ay) * px - (bx - ax) * py + bx * ay - by_ * ax) / seg_len

			var score := cheby_b * 10.0 + perp_dist
			if score < best_score:
				best_score = score
				best_pos = pos

	var carved_log: Array[String] = []
	if best_pos == Vector2i(-1, -1):
		return carved_log

	var perp: Vector2i = _perp(spawn_b - spawn_a)
	var half_w: int = area.path_width >> 1
	var carve_candidates: Array[Vector2i] = _widen(best_pos, perp, half_w)

	for cp: Vector2i in carve_candidates:
		if not area.in_bounds(cp):
			continue
		if area.jagged_cells.has(cp):
			continue
		var cp_obs: Dictionary = area.get_obs(cp, 0)
		var cp_label: String = _blocking_type(cp_obs)
		var cp_blocking: bool = cp_label != ""
		var cp_prev_type: String = cp_label if cp_blocking else "terrain"
		if not cp_blocking:
			if not _spawn_cell_has_exit(area, cp, PathCost.DIRS8) or _terrain_blocks(area, cp):
				cp_blocking = true
				cp_prev_type = "steep-terrain"
		if not cp_blocking:
			continue

		_erase_cell(area, cp)
		if cp_prev_type == "steep-terrain":
			var matched := false
			for d: Vector2i in PathCost.DIRS4:
				var nb: Vector2i = cp + d
				if visited.has(nb):
					area.terrain_heights[cp] = area.terrain_heights.get(nb, 0.0)
					matched = true
					break
			if not matched:
				area.terrain_heights[cp] = 0.0
		else:
			area.terrain_heights[cp] = 0.0
		area.reserved_corridor_cells[cp] = true
		var label := "center" if cp == best_pos else ("wing+%d,%d" % [cp.x - best_pos.x, cp.y - best_pos.y])
		carved_log.append("  carve (%d,%d) [%s] prev=%s" % [cp.x, cp.y, label, cp_prev_type])

	return carved_log


#Carves an x-first corridor from "from" to "to"; returns whether the spawns connect afterwards.
static func _carve_direct_corridor(area: BattlefieldArea, from: Vector2i, to: Vector2i) -> bool:
	var half_w: int = area.path_width >> 1
	var perp: Vector2i = _perp(to - from)
	var centers: Array[Vector2i] = [from]
	centers.append_array(_walk(from, to))
	for center: Vector2i in centers:
		for cell: Vector2i in _widen(center, perp, half_w):
			if not area.in_bounds(cell):
				continue
			if area.jagged_cells.has(cell):
				continue
			_erase_cell(area, cell)
			area.terrain_heights[cell] = area.terrain_heights.get(from, 0.0)
			area.reserved_corridor_cells[cell] = true
			area.generation_log.append("Direct corridor carve (%d,%d)" % [cell.x, cell.y])

	var final_connected: bool = spawns_connected(area)
	area.generation_log.append("Direct corridor result: %s" % ["CONNECTED" if final_connected else "STILL DISCONNECTED"])
	if not final_connected:
		push_warning("_carve_direct_corridor: spawns STILL disconnected after hard guarantee pass")
	return final_connected


static func verify_spawn_approaches(area: BattlefieldArea) -> void:
	var total_carved := 0
	var zone_pairs: Array[Array] = [
		[area.spawn_zone_a, area.spawn_zone_b],
		[area.spawn_zone_b, area.spawn_zone_a],
	]
	for pair: Array in zone_pairs:
		var source_zone: Dictionary = pair[0] as Dictionary
		var target_zone: Dictionary = pair[1] as Dictionary
		var pace_ok := func(from: Vector2i, to: Vector2i) -> bool:
			return PathCost.cell_pace_cost(Vector3i(from.x, from.y, 0), Vector3i(to.x, to.y, 0),
				area, {}, 1.0, false, true, 1) >= 0
		var reachable: Dictionary = _flood(area, _open_cells(area, source_zone), pace_ok)
		for cell: Vector2i in target_zone.keys():
			if area.is_obstacle(cell):
				continue
			var has_reachable_nb := false
			for d: Vector2i in PathCost.DIRS8:
				if reachable.has(cell + d):
					has_reachable_nb = true
					break
			if has_reachable_nb:
				continue
			var best_nb := Vector2i(-1, -1)
			var best_rc := Vector2i(-1, -1)
			var best_dist := 9999
			for d: Vector2i in PathCost.DIRS8:
				var nb: Vector2i = cell + d
				if not area.in_bounds(nb):
					continue
				if area.jagged_cells.has(nb):
					continue
				var rc: Vector2i = _nearest(reachable, nb)
				if rc == Vector2i(-1, -1):
					continue
				var cheby := maxi(absi(nb.x - rc.x), absi(nb.y - rc.y))
				if cheby < best_dist:
					best_dist = cheby
					best_nb = nb
					best_rc = rc
			if best_rc == Vector2i(-1, -1):
				continue
			var carve_h: float = area.terrain_heights.get(best_rc, 0.0)
			for step: Vector2i in _walk(best_rc, best_nb):
				if not area.jagged_cells.has(step) and not reachable.has(step):
					_erase_cell(area, step)
					area.terrain_heights[step] = carve_h
					area.reserved_corridor_cells[step] = true
					total_carved += 1
				reachable[step] = true
	area.generation_log.append("Spawn approach check: %d cell(s) carved" % total_carved)


#Reachable cell nearest to from, counting diagonals as one step; first found on ties, (-1,-1) when none.
static func _nearest(reachable: Dictionary, from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 9999
	for rc: Vector2i in reachable.keys():
		var cheby: int = maxi(absi(from.x - rc.x), absi(from.y - rc.y))
		if cheby < best_d:
			best_d = cheby
			best = rc
	return best


#Clears one cell: obstacle map entry, obstacle array entries and building interior flag.
static func _erase_cell(area: BattlefieldArea, pos: Vector2i) -> void:
	area.clear_cell(pos)
	area.building_interiors.erase(pos)


#One carve point widened across "perp", centre first so the carve loop keeps its visit order.
static func _widen(center: Vector2i, perp: Vector2i, half_w: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = [center]
	for w: int in range(1, half_w + 1):
		out.append(center + perp * w)
		out.append(center - perp * w)
	if half_w == 0:
		out.append(center + perp)
		out.append(center - perp)
	return out


#Cells of the x-first walk from "from" to "to", without "from" and with "to".
static func _walk(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c := from
	while c != to:
		if c.x != to.x:
			c.x += signi(to.x - c.x)
		else:
			c.y += signi(to.y - c.y)
		out.append(c)
	return out


#Widening axis for a carve heading along delta.
static func _perp(delta: Vector2i) -> Vector2i:
	if absi(delta.y) >= absi(delta.x):
		return Vector2i(1, 0)
	return Vector2i(0, 1)


#Blocking label for an obstacle dict, or "" when the obstacle does not block movement.
static func _blocking_type(obs: Dictionary) -> String:
	if obs.is_empty():
		return ""
	var ct: String = obs.get("cell_type", "")
	if ct == "wall" or ct == "door":
		return ct
	if ct == "furniture":
		return ""
	var d_data: ObstacleData = obs.get("data") as ObstacleData
	if d_data != null and not d_data.passthrough and not d_data.ramp:
		return d_data.obstacle_name
	return ""


#True when the height step to any orthogonal neighbour is impassable.
static func _terrain_blocks(area: BattlefieldArea, pos: Vector2i) -> bool:
	for d: Vector2i in PathCost.DIRS4:
		var nb: Vector2i = pos + d
		if not area.in_bounds(nb):
			continue
		if _step_blocked(area, nb, pos):
			return true
	return false


#True when the height step from "from" to "to" is impassable.
static func _step_blocked(area: BattlefieldArea, from: Vector2i, to: Vector2i) -> bool:
	var h_diff: float = area.get_terrain_height(to) - area.get_terrain_height(from)
	if h_diff > 0.5:
		return true
	if h_diff <= -1.0:
		if int(floor(-h_diff)) >= 4:
			return true
	elif absf(h_diff) > 0.25 and not area.has_stairs_at(to):
		return true
	return false
