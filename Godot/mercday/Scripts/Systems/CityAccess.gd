class_name CityAccess

#Ground access of a city block map: the protected footpath of every door and the painted back lanes.


#Doors, protected cells, back lanes and the object counts; call once before any outdoor object exists.
static func build(area: BattlefieldArea) -> void:
	CityObjects.reset(area)
	var doors: Array[Dictionary] = []
	var protected: Dictionary = {}
	var access: Dictionary = {"doors": doors, "protected": protected, "reach0": PackedByteArray()}
	area.city["access"] = access
	for rec: Dictionary in area.buildings:
		_building(area, rec, doors, protected)
	access["reach0"] = CityGrid.flood(area, CityGrid.main_start(area), false)


static func _building(area: BattlefieldArea, rec: Dictionary, doors: Array[Dictionary],
		protected: Dictionary) -> void:
	var id: int = int(rec.get("id", -1))
	var front: String = String(rec.get("front", ""))
	var fd: Vector3i = rec.get("front_door", Vector3i(-1, -1, 0))
	var bd: Vector3i = rec.get("back_door", Vector3i(-1, -1, 0))
	if String(rec.get("shell", "")) == "Open":
		_protect_ring(area, rec.get("rect", Rect2i()), protected)
	if fd.x >= 0:
		_door(area, id, "front", fd, Vector2i(fd.x, fd.y) - BuildingLayouts.inward_step(front), doors, protected)
	if bd.x >= 0:
		_door(area, id, "back", bd, Vector2i(bd.x, bd.y) - BuildingLayouts.inward_step(BuildingLayouts.opposite(front)),
			doors, protected)


static func _door(area: BattlefieldArea, id: int, kind: String, door: Vector3i, outside: Vector2i,
		doors: Array[Dictionary], protected: Dictionary) -> void:
	var entry: Dictionary = {"building": id, "kind": kind, "door": door, "outside": outside, "lane": -1}
	doors.append(entry)
	if not is_ground(area, outside):
		var gap: Vector2i = _yard_exit(area, id, outside)
		if gap.x < 0:
			return
		outside = gap
		entry["outside"] = gap
		entry["yard"] = true
	protected[outside] = true
	var path: Array[Vector2i] = _path_to_street(area, outside)
	for c: Vector2i in path:
		protected[c] = true
	if kind == "back":
		entry["lane"] = _lane(area, path, id)


#A door that opens onto a fenced yard of its own building: the ground cell past the yard gap, or (-1, -1).
static func _yard_exit(area: BattlefieldArea, id: int, start: Vector2i) -> Vector2i:
	if int(area.building_id_at.get(start, -1)) != id or area.is_obstacle(start, 0):
		return Vector2i(-1, -1)
	if area.footprint_cells.has(Vector3i(start.x, start.y, 0)):
		return Vector2i(-1, -1)
	var seen: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for d: int in range(4):
			var n: Vector2i = c + CityGrid.DIRS4[d]
			if seen.has(n) or not area.in_bounds_xy(n.x, n.y):
				continue
			seen[n] = true
			if area.is_obstacle(n, 0):
				continue
			if is_ground(area, n):
				return n
			if int(area.building_id_at.get(n, -1)) != id or area.footprint_cells.has(Vector3i(n.x, n.y, 0)):
				continue
			queue.append(n)
	return Vector2i(-1, -1)


static func _protect_ring(area: BattlefieldArea, rect: Rect2i, protected: Dictionary) -> void:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	var big: Rect2i = rect.grow(1)
	for y: int in range(big.position.y, big.end.y):
		for x: int in range(big.position.x, big.end.x):
			var c := Vector2i(x, y)
			if rect.has_point(c):
				continue
			if is_ground(area, c):
				protected[c] = true


static func is_ground(area: BattlefieldArea, cell: Vector2i) -> bool:
	if not area.in_bounds_xy(cell.x, cell.y):
		return false
	return not area.building_id_at.has(cell)


#Shortest ground path from start to the first street cell, start and that cell included; [] when none.
static func _path_to_street(area: BattlefieldArea, start: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not is_ground(area, start):
		return out
	var w: int = area.width
	var n: int = w * area.length
	var si: int = start.y * w + start.x
	if CityGrid.is_street(area.surface_grid[si]):
		out.append(start)
		return out
	var prev := PackedInt32Array()
	prev.resize(n)
	prev.fill(-1)
	var seen := PackedByteArray()
	seen.resize(n)
	seen.fill(0)
	seen[si] = 1
	var queue := PackedInt32Array()
	queue.append(si)
	var head: int = 0
	var goal: int = -1
	while head < queue.size() and goal < 0:
		var i: int = queue[head]
		head += 1
		var x: int = i % w
		var y: int = int(i / float(w))
		for d: int in range(4):
			var nx: int = x + CityGrid.DIRS4[d].x
			var ny: int = y + CityGrid.DIRS4[d].y
			if nx < 0 or ny < 0 or nx >= w or ny >= area.length:
				continue
			var ni: int = ny * w + nx
			if seen[ni] == 1:
				continue
			seen[ni] = 1
			if area.building_id_at.has(Vector2i(nx, ny)):
				continue
			prev[ni] = i
			if CityGrid.is_street(area.surface_grid[ni]):
				goal = ni
				break
			queue.append(ni)
	if goal < 0:
		return out
	var cur: int = goal
	while cur >= 0:
		var cy: int = int(cur / float(w))
		out.append(Vector2i(cur % w, cy))
		cur = prev[cur]
	out.reverse()
	return out


#Paints the ground part of a back door path as a 1-wide dead-end alley; the new street id, or -1.
static func _lane(area: BattlefieldArea, path: Array[Vector2i], bid: int) -> int:
	if path.size() < 2:
		return -1
	var mouth: Vector2i = path[path.size() - 1]
	var cells: Array[Vector2i] = []
	for i: int in range(path.size() - 2, -1, -1):
		var c: Vector2i = path[i]
		var s: int = CityGrid.surf(area, c.x, c.y)
		if s != BattlefieldArea.SURF_NATURE:
			area.generation_log.append("[CITY] back lane skipped: building %d cell %d,%d surface %d"
				% [bid, c.x, c.y, s])
			return -1
		cells.append(c)
	var streets: Array = area.city["streets"]
	var id: int = streets.size()
	for c2: Vector2i in cells:
		CityGrid.paint_alley(area, c2, id)
	var segments: Array[Dictionary] = lane_segments(cells)
	CityGrid.add_street(streets, "alley", String((segments[0] as Dictionary)["axis"]), segments, true,
		-1, mouth, {"back_door": bid})
	return id


#Maximal straight runs of a 1-wide lane, mouth end first; a corner cell belongs to the earlier run.
static func lane_segments(cells: Array[Vector2i]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if cells.is_empty():
		return out
	var run_start: int = 0
	var dir := Vector2i.ZERO
	for i: int in range(1, cells.size()):
		var step: Vector2i = cells[i] - cells[i - 1]
		if dir == Vector2i.ZERO:
			dir = step
			continue
		if step == dir:
			continue
		out.append(_lane_seg(cells[run_start], cells[i - 1]))
		run_start = i
		dir = Vector2i.ZERO
	out.append(_lane_seg(cells[run_start], cells[cells.size() - 1]))
	return out


static func _lane_seg(a: Vector2i, b: Vector2i) -> Dictionary:
	var lo := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var hi := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	var rect := Rect2i(lo, hi - lo + Vector2i.ONE)
	var axis: String = "x"
	if rect.size.y > rect.size.x:
		axis = "y"
	return {"rect": rect, "axis": axis, "width": 1}
