class_name FurniturePlacer

#Furniture pass of interior and dungeon rooms: per-room cell grid, placement prefs, door reach kept.

const OFF4: Array[Vector3i] = [Vector3i(-1, 0, 0), Vector3i(1, 0, 0), Vector3i(0, -1, 0), Vector3i(0, 1, 0)]


#Cell flags of one room for the furniture pass; index = (x - rect.position.x) * h + (y - rect.position.y).
class FurnGrid:
	var rect: Rect2i = Rect2i()
	var f: int = 0
	var w: int = 0
	var h: int = 0
	var walk: PackedByteArray = PackedByteArray()
	var free: PackedByteArray = PackedByteArray()
	var entry: PackedByteArray = PackedByteArray()
	var ap: PackedByteArray = PackedByteArray()
	var walk_count: int = 0
	var free_count: int = 0
	var ap_fresh: bool = false
	var accessible: bool = false


#Builds the flags from _obs_map; the furniture pass keeps them in step through _grid_mark.
static func _furn_grid(area: BattlefieldArea, rect: Rect2i, f: int) -> FurnGrid:
	var g := FurnGrid.new()
	g.rect = rect
	g.f = f
	g.w = maxi(0, rect.size.x)
	g.h = maxi(0, rect.size.y)
	var n: int = g.w * g.h
	var walk := _zeroed(n)
	var free := _zeroed(n)
	var entry := _zeroed(n)
	var ap := _zeroed(n)
	var i: int = 0
	for ix: int in range(rect.position.x, rect.end.x):
		for iy: int in range(rect.position.y, rect.end.y):
			var p3 := Vector3i(ix, iy, f)
			var ct: String = area.cell_type_at(p3)
			var near_door: bool = false
			for off: Vector3i in OFF4:
				if area.cell_type_at(p3 + off) == "door" \
						or area.gate_cells.has(p3 + off):
					near_door = true
					break
			if not ct in ["wall", "fence", "furniture", "reserved"]:
				walk[i] = 1
				g.walk_count += 1
				if near_door:
					entry[i] = 1
			if not near_door and not area._obs_map.has(p3) and not area.reserved_corridor_cells.has(Vector2i(ix, iy)):
				free[i] = 1
				g.free_count += 1
			i += 1
	g.walk = walk
	g.free = free
	g.entry = entry
	g.ap = ap
	return g


#A byte array of n zeros.
static func _zeroed(n: int) -> PackedByteArray:
	var a := PackedByteArray()
	a.resize(n)
	a.fill(0)
	return a


#Free cells in x then y order, the order the furniture shuffles depend on.
static func _grid_free_list(g: FurnGrid, skip_ap: bool) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var free: PackedByteArray = g.free
	var ap: PackedByteArray = g.ap
	var i: int = 0
	for ix: int in range(g.rect.position.x, g.rect.end.x):
		for iy: int in range(g.rect.position.y, g.rect.end.y):
			if free[i] == 1 and not (skip_ap and ap[i] == 1):
				out.append(Vector3i(ix, iy, g.f))
			i += 1
	return out


#Sets or clears a furniture footprint; every cell of it was free, so it was walkable too.
static func _grid_mark(g: FurnGrid, pos: Vector3i, pw: int, ph: int, value: int) -> void:
	var walk: PackedByteArray = g.walk
	var free: PackedByteArray = g.free
	for dx: int in range(pw):
		for dy: int in range(ph):
			var i: int = (pos.x + dx - g.rect.position.x) * g.h + (pos.y + dy - g.rect.position.y)
			walk[i] = value
			free[i] = value
	g.walk = walk
	g.free = free
	var cells: int = pw * ph
	if value == 1:
		g.walk_count += cells
		g.free_count += cells
	else:
		g.walk_count -= cells
		g.free_count -= cells


#Walk cells reached from the seeds over 4-neighbours.
static func _grid_flood(g: FurnGrid, seeds: PackedInt32Array) -> int:
	var n: int = g.w * g.h
	var h: int = g.h
	var walk: PackedByteArray = g.walk
	var seen := PackedByteArray()
	seen.resize(n)
	seen.fill(0)
	var stack := PackedInt32Array()
	var reached: int = 0
	for s: int in seeds:
		if seen[s] == 0:
			seen[s] = 1
			stack.push_back(s)
			reached += 1
	var push := func(v: int) -> int:
		if walk[v] == 1 and seen[v] == 0:
			seen[v] = 1
			stack.push_back(v)
			return 1
		return 0
	while not stack.is_empty():
		var top: int = stack.size() - 1
		var u: int = stack[top]
		stack.remove_at(top)
		var row: int = u % h
		if u + h < n:
			reached += push.call(u + h) as int
		if u - h >= 0:
			reached += push.call(u - h) as int
		if row != h - 1:
			reached += push.call(u + 1) as int
		if row != 0:
			reached += push.call(u - 1) as int
	return reached


#Every walk cell is reached from the door cells, and parts touching only a shared door force one region.
static func _grid_accessible(g: FurnGrid) -> bool:
	if g.walk_count == 0:
		return true
	var walk: PackedByteArray = g.walk
	var entry: PackedByteArray = g.entry
	var first: int = -1
	var entries := PackedInt32Array()
	for i: int in range(g.w * g.h):
		if walk[i] == 0:
			continue
		if first < 0:
			first = i
		if entry[i] == 1:
			entries.push_back(i)
	var one := PackedInt32Array([first])
	if entries.is_empty():
		return _grid_flood(g, one) == g.walk_count
	if _grid_flood(g, entries) != g.walk_count:
		return false
	return _grid_flood(g, one) == g.walk_count


#Articulation points of the walk cells, written to g.ap.
static func _grid_articulation(g: FurnGrid) -> void:
	var n: int = g.w * g.h
	var h: int = g.h
	var walk: PackedByteArray = g.walk
	var ap := PackedByteArray()
	ap.resize(n)
	ap.fill(0)
	var disc := PackedInt32Array()
	disc.resize(n)
	disc.fill(-1)
	var low := PackedInt32Array()
	low.resize(n)
	low.fill(0)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var next_dir := PackedByteArray()
	next_dir.resize(n)
	next_dir.fill(0)
	var stack := PackedInt32Array()
	var timer: int = 0
	for root: int in range(n):
		if walk[root] == 0 or disc[root] != -1:
			continue
		disc[root] = timer
		low[root] = timer
		timer += 1
		var root_children: int = 0
		stack.push_back(root)
		while not stack.is_empty():
			var top: int = stack.size() - 1
			var u: int = stack[top]
			var dir: int = next_dir[u]
			if dir < 4:
				next_dir[u] = dir + 1
				var v: int = -1
				if dir == 0:
					if u + h < n:
						v = u + h
				elif dir == 1:
					if u - h >= 0:
						v = u - h
				elif dir == 2:
					if u % h != h - 1:
						v = u + 1
				elif u % h != 0:
					v = u - 1
				if v < 0 or walk[v] == 0:
					continue
				if disc[v] == -1:
					parent[v] = u
					disc[v] = timer
					low[v] = timer
					timer += 1
					if u == root:
						root_children += 1
					stack.push_back(v)
				elif v != parent[u] and disc[v] < low[u]:
					low[u] = disc[v]
			else:
				stack.remove_at(top)
				var p: int = parent[u]
				if p >= 0:
					if low[u] < low[p]:
						low[p] = low[u]
					if p != root and low[u] >= disc[p]:
						ap[p] = 1
		if root_children > 1:
			ap[root] = 1
	g.ap = ap
	g.ap_fresh = true


static func place_furniture_in_rooms(area: BattlefieldArea, room_list: Array[Dictionary]) -> void:
	var total_cells: int = 0
	for entry: Dictionary in room_list:
		total_cells += (entry["rect"] as Rect2i).size.x * (entry["rect"] as Rect2i).size.y
	var s_min: int = maxi(1, floori(float(total_cells) / 40.0))
	var s_max: int = maxi(s_min + 1, floori(float(total_cells) / 15.0))
	var scatter_left: int = randi_range(s_min, s_max)

	for entry: Dictionary in room_list:
		var room: ObstacleData = entry["room"] as ObstacleData
		var rect: Rect2i = entry["rect"] as Rect2i
		var f: int = entry.get("floor", 0) as int

		var g: FurnGrid = _furn_grid(area, rect, f)
		g.accessible = _grid_accessible(g)

		var base_free: Array[Vector3i] = _grid_free_list(g, false)
		var wadj: Dictionary = _wall_adj_set(area, base_free)
		var corners: Dictionary = _corner_set(area, base_free, wadj)
		var wadjwin: Dictionary = _window_adj_set(area, base_free)

		var obj_adj: Dictionary = {}
		var placed_alike: Dictionary = {}

		for sname: String in room.guaranteed_structures:
			var pfree: Array[Vector3i] = _free_non_articulation(g)
			pfree.shuffle()
			_place_pref(area, sname, pfree, g, wadj, corners, wadjwin, obj_adj, placed_alike)

		if not room.possible_structures.is_empty():
			var avail: int = g.free_count
			for _i: int in range(maxi(0, floori(float(avail) / 3.0))):
				var pfree: Array[Vector3i] = _free_non_articulation(g)
				pfree.shuffle()
				var sname: String = room.possible_structures[randi() % room.possible_structures.size()]
				_place_pref(area, sname, pfree, g, wadj, corners, wadjwin, obj_adj, placed_alike)

		if room.possible_scatter.is_empty() or scatter_left <= 0:
			continue

		var free2_init: Array[Vector3i] = _free_non_articulation(g)
		if free2_init.is_empty():
			continue

		var room_total: int = rect.size.x * rect.size.y
		var free_ratio: float = float(free2_init.size()) / float(maxi(1, room_total))
		var room_max: int = maxi(0, roundi(float(free2_init.size()) * free_ratio * 0.4))
		var count: int = mini(room_max, scatter_left)
		if count <= 0:
			continue

		var wadj2: Dictionary = _wall_adj_set(area, free2_init)
		var corners2: Dictionary = _corner_set(area, free2_init, wadj2)
		var wadjwin2: Dictionary = _window_adj_set(area, free2_init)

		for _s: int in range(count):
			var free2: Array[Vector3i] = _free_non_articulation(g)
			if free2.is_empty():
				break
			free2.shuffle()
			var sname: String = room.possible_scatter[randi() % room.possible_scatter.size()]
			if _place_pref(area, sname, free2, g, wadj2, corners2, wadjwin2, obj_adj, placed_alike):
				scatter_left -= 1
			if scatter_left <= 0:
				break


#Free cells minus the articulation points; the point set is reused until a placement changes the room.
static func _free_non_articulation(g: FurnGrid) -> Array[Vector3i]:
	if not g.ap_fresh:
		_grid_articulation(g)
	return _grid_free_list(g, true)


static func _wall_adj_set(area: BattlefieldArea, free: Array[Vector3i]) -> Dictionary:
	var result: Dictionary = {}
	for p: Vector3i in free:
		for off: Vector3i in OFF4:
			if area.cell_type_at(p + off) == "wall":
				result[p] = true
				break
	return result


static func _corner_set(area: BattlefieldArea, free: Array[Vector3i], wadj: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for p: Vector3i in free:
		if not wadj.has(p):
			continue
		var has_nx: bool = area.cell_type_at(p + Vector3i(-1, 0, 0)) == "wall"
		var has_px: bool = area.cell_type_at(p + Vector3i(1, 0, 0)) == "wall"
		var has_ny: bool = area.cell_type_at(p + Vector3i(0, -1, 0)) == "wall"
		var has_py: bool = area.cell_type_at(p + Vector3i(0, 1, 0)) == "wall"
		if (has_nx or has_px) and (has_ny or has_py):
			result[p] = true
	return result


static func _window_adj_set(area: BattlefieldArea, free: Array[Vector3i]) -> Dictionary:
	var result: Dictionary = {}
	for p: Vector3i in free:
		for off: Vector3i in OFF4:
			var e: Dictionary = area._obs_map.get(p + off, {}) as Dictionary
			var d2: ObstacleData = e.get("data", null)
			if d2 != null and d2.obstacle_name == "Window":
				result[p] = true
				break
	return result


static func room_accessible_from_doors(area: BattlefieldArea, rect: Rect2i, f: int) -> bool:
	return _grid_accessible(_furn_grid(area, rect, f))


static func _footprint_free(g: FurnGrid, origin: Vector3i, pw: int, ph: int) -> bool:
	for dx: int in range(pw):
		for dy: int in range(ph):
			var lx: int = origin.x + dx - g.rect.position.x
			var ly: int = origin.y + dy - g.rect.position.y
			if lx < 0 or ly < 0 or lx >= g.w or ly >= g.h:
				return false
			var i: int = lx * g.h + ly
			if g.free[i] == 0 or g.ap[i] == 1:
				return false
	return true


#Wall hugging footprints for one furniture size; restrict, when non empty, limits the cells scanned.
static func _wall_candidates(area: BattlefieldArea, g: FurnGrid, free: Array[Vector3i], ceil_x: int,
		ceil_y: int, kinds: Array, restrict: Dictionary) -> Array:
	var out: Array = []
	var pw_wide: int = maxi(ceil_x, ceil_y)
	var ph_wide: int = mini(ceil_x, ceil_y)
	var limited: bool = not restrict.is_empty()
	for p: Vector3i in free:
		if limited and not restrict.has(p):
			continue
		var has_ny: bool = area.cell_type_at(p + Vector3i(0, -1, 0)) in kinds
		var has_py: bool = area.cell_type_at(p + Vector3i(0, 1, 0)) in kinds
		var has_nx: bool = area.cell_type_at(p + Vector3i(-1, 0, 0)) in kinds
		var has_px: bool = area.cell_type_at(p + Vector3i(1, 0, 0)) in kinds
		if has_ny:
			var o := Vector3i(p.x, p.y, p.z)
			if _footprint_free(g, o, pw_wide, ph_wide):
				out.append([o, pw_wide, ph_wide])
		if has_py:
			var o := Vector3i(p.x, p.y - ph_wide + 1, p.z)
			if _footprint_free(g, o, pw_wide, ph_wide):
				out.append([o, pw_wide, ph_wide])
		if has_nx:
			var o := Vector3i(p.x, p.y, p.z)
			if _footprint_free(g, o, ph_wide, pw_wide):
				out.append([o, ph_wide, pw_wide])
		if has_px:
			var o := Vector3i(p.x - ph_wide + 1, p.y, p.z)
			if _footprint_free(g, o, ph_wide, pw_wide):
				out.append([o, ph_wide, pw_wide])
	return out


#Every free cell whose w by h footprint is clear, as [origin, w, h] in the order of free.
static func _any_footprint(free: Array[Vector3i], g: FurnGrid, w: int, h: int) -> Array:
	var out: Array = []
	for p: Vector3i in free:
		if _footprint_free(g, p, w, h):
			out.append([p, w, h])
	return out


#Footprints [origin, pw, ph] that suit one preferred position, before the any cell fallback.
static func _candidates_for(pref: String, area: BattlefieldArea, obs_name: String, free: Array[Vector3i], g: FurnGrid,
		ceil_x: int, ceil_y: int, force_wall: bool, wadj: Dictionary, corners: Dictionary, wadjwin: Dictionary,
		obj_adj: Dictionary, placed_alike: Dictionary) -> Array:
	var rect: Rect2i = g.rect
	var orient_list: Array = [[ceil_x, ceil_y]] if ceil_x == ceil_y else [[ceil_x, ceil_y], [ceil_y, ceil_x]]
	var candidates: Array = []

	match pref:
		"Corner":
			for p: Vector3i in free:
				if not corners.has(p):
					continue
				var has_nx: bool = area.cell_type_at(p + Vector3i(-1, 0, 0)) == "wall"
				var has_ny: bool = area.cell_type_at(p + Vector3i(0, -1, 0)) == "wall"
				for orient in orient_list:
					var pw: int = orient[0] as int
					var ph: int = orient[1] as int
					var ox: int = p.x if has_nx else (p.x - pw + 1)
					var oy: int = p.y if has_ny else (p.y - ph + 1)
					var origin := Vector3i(ox, oy, p.z)
					if _footprint_free(g, origin, pw, ph):
						candidates.append([origin, pw, ph])
		"Any Wall":
			candidates = _wall_candidates(area, g, free, ceil_x, ceil_y, ["wall"], wadj)
		"Window":
			for p: Vector3i in free:
				if not wadjwin.has(p):
					continue
				for orient in orient_list:
					var pw: int = orient[0] as int
					var ph: int = orient[1] as int
					if _footprint_free(g, p, pw, ph):
						candidates.append([p, pw, ph])
						break
		"By Object", "On Object":
			for p: Vector3i in free:
				if not obj_adj.has(p):
					continue
				var src: Dictionary = obj_adj[p] as Dictionary if obj_adj[p] is Dictionary else {}
				var src_pw: int = src.get("pw", 1) as int
				var src_ph: int = src.get("ph", 1) as int
				var orders: Array
				if ceil_x == ceil_y:
					orders = [[ceil_x, ceil_y]]
				elif src_pw > src_ph:
					orders = [[maxi(ceil_x, ceil_y), mini(ceil_x, ceil_y)], [mini(ceil_x, ceil_y), maxi(ceil_x, ceil_y)]]
				elif src_ph > src_pw:
					orders = [[mini(ceil_x, ceil_y), maxi(ceil_x, ceil_y)], [maxi(ceil_x, ceil_y), mini(ceil_x, ceil_y)]]
				else:
					orders = [[ceil_x, ceil_y], [ceil_y, ceil_x]]
				for orient in orders:
					var pw: int = orient[0] as int
					var ph: int = orient[1] as int
					if _footprint_free(g, p, pw, ph):
						candidates.append([p, pw, ph])
						break
		"Align Alike":
			if not placed_alike.has(obs_name):
				candidates = _any_footprint(free, g, ceil_x, ceil_y)
			else:
				var cset: Dictionary = {}
				for entry in (placed_alike[obs_name] as Array):
					var pp: Vector3i = (entry as Array)[0] as Vector3i
					var epw: int = (entry as Array)[1] as int
					var eph: int = (entry as Array)[2] as int
					var mx: int = rect.position.x + rect.end.x - pp.x - epw
					var my: int = rect.position.y + rect.end.y - pp.y - eph
					cset[Vector3i(mx, pp.y, pp.z)] = [epw, eph]
					cset[Vector3i(pp.x, my, pp.z)] = [epw, eph]
					cset[Vector3i(mx, my, pp.z)] = [epw, eph]
				for p: Vector3i in free:
					if cset.has(p):
						var dims: Array = cset[p] as Array
						var pw: int = dims[0] as int
						var ph: int = dims[1] as int
						if _footprint_free(g, p, pw, ph):
							candidates.append([p, pw, ph])
		_:
			if force_wall:
				candidates = _wall_candidates(area, g, free, ceil_x, ceil_y, ["wall", "fence"], {})
			else:
				candidates = _any_footprint(free, g, ceil_x, ceil_y)
	return candidates


static func _place_pref(
	area: BattlefieldArea,
	obs_name: String,
	free: Array[Vector3i],
	g: FurnGrid,
	wadj: Dictionary,
	corners: Dictionary,
	wadjwin: Dictionary,
	obj_adj: Dictionary,
	placed_alike: Dictionary
) -> bool:
	var d: ObstacleData = DataManager.get_obstacle_by_name(obs_name)
	if d == null:
		return false
	var rect: Rect2i = g.rect
	var pref: String = d.preferred_position
	var ceil_x: int = ceili(d.size_x)
	var ceil_y: int = ceili(d.size_y)
	var no_fallback: bool = pref == "Align Alike" and placed_alike.has(obs_name)
	var narrow_short: int = mini(rect.size.x, rect.size.y) - 2
	var force_wall: bool = (pref == "Anywhere" or pref == "") and (mini(ceil_x, ceil_y) >= maxi(1, narrow_short))
	#An open shell has no wall to hug.
	if force_wall and String(area.building_plan.get("shell", "")) == "Open":
		force_wall = false
	var candidates: Array = _candidates_for(pref, area, obs_name, free, g, ceil_x, ceil_y, force_wall, wadj, corners,
		wadjwin, obj_adj, placed_alike)

	if candidates.is_empty():
		if no_fallback or force_wall:
			return false
		candidates = _any_footprint(free, g, ceil_x, ceil_y)
		if candidates.is_empty():
			return false

	candidates.shuffle()
	for cand: Array in candidates:
		if not _try_place(area, g, cand, d):
			continue
		var pos: Vector3i = cand[0] as Vector3i
		var pw: int = cand[1] as int
		var ph: int = cand[2] as int
		_mark_adjacent(obj_adj, pos, pw, ph)
		if pref == "Align Alike":
			if not placed_alike.has(obs_name):
				placed_alike[obs_name] = []
			(placed_alike[obs_name] as Array).append([pos, pw, ph])
		return true
	return false


#Adds one furniture piece at cand and keeps it only while every free cell of the room stays reachable.
static func _try_place(area: BattlefieldArea, g: FurnGrid, cand: Array, d: ObstacleData) -> bool:
	var pos: Vector3i = cand[0] as Vector3i
	var pw: int = cand[1] as int
	var ph: int = cand[2] as int
	var obs := {"pos": pos, "size": pw * ph, "data": d, "cell_type": "furniture", "pw": pw, "ph": ph, "floor": pos.z}
	area.add_obstacle(obs, pos)
	var extra_cells: Array[Vector3i] = []
	for dx: int in range(pw):
		for dy: int in range(ph):
			if dx == 0 and dy == 0:
				continue
			var extra := Vector3i(pos.x + dx, pos.y + dy, pos.z)
			if not area._obs_map.has(extra):
				area._obs_map[extra] = {"cell_type": "reserved", "floor": pos.z}
				extra_cells.append(extra)
	_grid_mark(g, pos, pw, ph, 0)
	var fits: bool = true
	#A lone cell that is no articulation point cannot split a room that was whole.
	if pw * ph > 1 or not g.accessible:
		fits = _grid_accessible(g)
	if not fits:
		_grid_mark(g, pos, pw, ph, 1)
		area.obstacles.pop_back()
		area._obs_map.erase(pos)
		for ep: Vector3i in extra_cells:
			area._obs_map.erase(ep)
		return false
	g.accessible = true
	g.ap_fresh = false
	return true


#Records the size of a placed footprint on every cell bordering it, corners included, for By Object pieces.
static func _mark_adjacent(obj_adj: Dictionary, pos: Vector3i, pw: int, ph: int) -> void:
	for dx: int in range(-1, pw + 1):
		obj_adj[Vector3i(pos.x + dx, pos.y - 1, pos.z)] = {"pw": pw, "ph": ph}
		obj_adj[Vector3i(pos.x + dx, pos.y + ph, pos.z)] = {"pw": pw, "ph": ph}
	for dy: int in range(ph):
		obj_adj[Vector3i(pos.x - 1, pos.y + dy, pos.z)] = {"pw": pw, "ph": ph}
		obj_adj[Vector3i(pos.x + pw, pos.y + dy, pos.z)] = {"pw": pw, "ph": ph}
