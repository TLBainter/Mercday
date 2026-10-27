class_name CityGates

#The tests that gate every outdoor object of a city block map: where an object may stand and where a
#blocking one keeps the open ground in one piece.

const RING_X: Array[int] = [0, 1, 1, 1, 0, -1, -1, -1]
const RING_Y: Array[int] = [-1, -1, 0, 1, 1, 1, 0, -1]
const GAP_WALK := 3
const GAP_RUN := 2


static func is_open(area: BattlefieldArea, cell: Vector2i) -> bool:
	return CityAccess.is_ground(area, cell) and not area.is_obstacle(cell, 0)


static func can_hold(area: BattlefieldArea, cell: Vector2i) -> bool:
	if not area.in_bounds_xy(cell.x, cell.y):
		return false
	if area.building_id_at.has(cell):
		return false
	if area._obs_map.has(Vector3i(cell.x, cell.y, 0)):
		return false
	if CityGrid.is_carriage(CityGrid.surf(area, cell.x, cell.y)):
		return false
	var access: Dictionary = area.city.get("access", {})
	if (access.get("protected", {}) as Dictionary).has(cell):
		return false
	return not (area.spawn_zone_a.has(cell) or area.spawn_zone_b.has(cell))


static func can_block(area: BattlefieldArea, cell: Vector2i) -> bool:
	if not can_hold(area, cell):
		return false
	if narrow_gap(area, cell):
		return false
	if not ring_safe(area, cell):
		return false
	if CityGrid.surf(area, cell.x, cell.y) != BattlefieldArea.SURF_ALLEY:
		return true
	return _alley_wide(area, cell)


static func narrow_gap(area: BattlefieldArea, cell: Vector2i) -> bool:
	for a: int in range(2):
		var dx: int = 1 if a == 0 else 0
		var dy: int = 1 - dx
		var lo: int = _gap_walk(area, cell, -dx, -dy)
		if lo % 2 == 0:
			continue
		var hi: int = _gap_walk(area, cell, dx, dy)
		if hi % 2 == 0:
			continue
		if 1 + (lo >> 1) + (hi >> 1) <= GAP_RUN:
			return true
	return false


#Ground cells within GAP_WALK of cell in one direction, doubled, plus 1 when a building stopped the walk.
static func _gap_walk(area: BattlefieldArea, cell: Vector2i, dx: int, dy: int) -> int:
	var run: int = 0
	for k: int in range(1, GAP_WALK + 1):
		var c := Vector2i(cell.x + dx * k, cell.y + dy * k)
		if not area.in_bounds_xy(c.x, c.y):
			return run << 1
		if area.building_id_at.has(c):
			return (run << 1) + 1
		run += 1
	return run << 1


#False when a blocking object here would split the open neighbours of the cell into two runs.
static func ring_safe(area: BattlefieldArea, cell: Vector2i) -> bool:
	var bits: int = 0
	for i: int in range(8):
		if is_open(area, Vector2i(cell.x + RING_X[i], cell.y + RING_Y[i])):
			bits |= 1 << i
	if bits == 255:
		return true
	var orth: int = 0
	for j: int in range(0, 8, 2):
		if ((bits >> j) & 1) == 1:
			orth += 1
	if orth <= 1:
		return true
	var base: int = 0
	for k: int in range(8):
		if ((bits >> k) & 1) == 0:
			base = k
			break
	var run: int = -1
	var want: int = -2
	for s: int in range(8):
		var idx: int = (base + s) % 8
		if ((bits >> idx) & 1) == 0:
			run = -1
			continue
		if run < 0:
			run = s
		if idx % 2 != 0:
			continue
		if want == -2:
			want = run
		elif want != run:
			return false
	return true


static func _is_alley(area: BattlefieldArea, cell: Vector2i) -> bool:
	return CityGrid.surf(area, cell.x, cell.y) == BattlefieldArea.SURF_ALLEY


#True when an open alley cell lies across the run of the alley, so the lane keeps a free cell.
static func _alley_wide(area: BattlefieldArea, cell: Vector2i) -> bool:
	var west := Vector2i(cell.x - 1, cell.y)
	var east := Vector2i(cell.x + 1, cell.y)
	var north := Vector2i(cell.x, cell.y - 1)
	var south := Vector2i(cell.x, cell.y + 1)
	var along_x: bool = _is_alley(area, west) or _is_alley(area, east)
	var along_y: bool = _is_alley(area, north) or _is_alley(area, south)
	var cross: Array[Vector2i] = [west, east, north, south]
	if along_x and not along_y:
		cross = [north, south]
	elif along_y and not along_x:
		cross = [west, east]
	for c: Vector2i in cross:
		if _is_alley(area, c) and is_open(area, c):
			return true
	return false
