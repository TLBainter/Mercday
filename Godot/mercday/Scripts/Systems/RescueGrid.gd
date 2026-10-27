class_name RescueGrid extends RefCounted

#Cell geometry and sight queries the rescue scripts share.

const FLOOR_PENALTY := 8
const ROUTE_RADIUS := 8
const SHELTER_SIGHT := 12
const HIDE_SCAN := 80


static func cell_free(field: BattlefieldArea, state: BattleState, cell: Vector3i,
		exclude: MercenaryData) -> bool:
	if field == null:
		return false
	var flat := Vector2i(cell.x, cell.y)
	if not field.has_walkable_surface(flat, cell.z):
		return false
	if not field.get_obs(flat, cell.z).is_empty():
		return false
	if state != null and state.is_position_occupied(flat, exclude, cell.z):
		return false
	return true


static func free_cells(field: BattlefieldArea, state: BattleState, rect: Rect2i, f: int,
		exclude: MercenaryData) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for x: int in range(rect.position.x, rect.position.x + rect.size.x):
		for y: int in range(rect.position.y, rect.position.y + rect.size.y):
			var cell := Vector3i(x, y, f)
			if cell_free(field, state, cell, exclude):
				out.append(cell)
	return out


#Free cell beside the gate, outside the cell itself, nearest the merc.
static func approach_cell(merc: MercenaryData, state: BattleState) -> Vector3i:
	var target: Vector3i = RescueSystem.free_target_cell(state)
	if target == PathTargeter.NO_CELL:
		return PathTargeter.NO_CELL
	return RescueGrid.adjacent_free_cell(state, target, merc, state.rescue["cell_rect"] as Rect2i)


#True when both cells share a floor and lie within r cells of each other on both axes.
static func near(a: Vector3i, b: Vector3i, r: int) -> bool:
	return a.z == b.z and maxi(absi(a.x - b.x), absi(a.y - b.y)) <= r


static func is_adjacent(a: Vector3i, b: Vector3i) -> bool:
	return near(a, b, 1)


#Distance in cells along the longer axis, plus a penalty for every floor between the cells.
static func spread(a: Vector3i, b: Vector3i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y)) + absi(a.z - b.z) * FLOOR_PENALTY


static func cell_seers(state: BattleState, cell: Vector3i, merc: MercenaryData) -> Dictionary:
	var out: Dictionary = {}
	var p_size: int = merc.unit_size()
	for enemy: MercenaryData in RescueSystem.enemy_team(state):
		if not BattleState._is_alive(enemy):
			continue
		if bool(LineOfSight.check_cell(state, enemy, cell, p_size).get("visible", false)):
			out[enemy] = true
	return out


#Free neighbour of the target nearest the merc, skipping the avoid rect; NO_CELL when the ring is shut.
static func adjacent_free_cell(state: BattleState, target: Vector3i, merc: MercenaryData,
		avoid: Rect2i = Rect2i()) -> Vector3i:
	var own: Vector3i = state.pos3(merc)
	var best: Vector3i = PathTargeter.NO_CELL
	var best_dist: int = 1 << 24
	for d: Vector2i in PathCost.DIRS8:
		var cell := Vector3i(target.x + d.x, target.y + d.y, target.z)
		if avoid.size.x > 0 and avoid.has_point(Vector2i(cell.x, cell.y)):
			continue
		if not RescueGrid.cell_free(state.battlefield, state, cell, merc):
			continue
		var dist: int = RescueGrid.spread(cell, own)
		if dist < best_dist:
			best_dist = dist
			best = cell
	return best


static func enemy_near(cell: Vector3i, state: BattleState, r: int) -> int:
	var n: int = 0
	for e: MercenaryData in RescueSystem.enemy_team(state):
		if BattleState._is_alive(e) and RescueGrid.near(state.pos3(e), cell, r):
			n += 1
	return n


#Walk steps from a cell to the exit, -1 when the map never reached it.
static func exit_steps(state: BattleState, cell: Vector3i) -> int:
	return int((state.rescue["exit_dist"] as Dictionary).get(cell, -1))


static func gate_steps(state: BattleState, cell: Vector3i) -> int:
	return int((state.rescue["gate_dist"] as Dictionary).get(cell, -1))


static func adjacent_enemies(merc: MercenaryData, state: BattleState) -> int:
	var own: Vector3i = state.pos3(merc)
	var n: int = 0
	for e: MercenaryData in RescueSystem.enemy_team(state):
		if BattleState._is_alive(e) and RescueGrid.is_adjacent(state.pos3(e), own):
			n += 1
	return n


#True when no living enemy stands within ROUTE_RADIUS of the merc or of any cell on its walk to the goal.
static func route_safe(merc: MercenaryData, state: BattleState, goal: Vector3i) -> bool:
	if merc == null or goal == PathTargeter.NO_CELL:
		return false
	var own: Vector3i = state.pos3(merc)
	if enemy_near(own, state, ROUTE_RADIUS) > 0:
		return false
	if own == goal:
		return true
	var path: Array[Vector3i] = ReachCache.walk_path_for(merc, state, own, goal)
	if path.is_empty():
		return false
	for cell: Vector3i in path:
		if enemy_near(cell, state, ROUTE_RADIUS) > 0:
			return false
	return true


#True when a living enemy stands beside the cell or sees it from within SHELTER_SIGHT.
static func threatened(state: BattleState, merc: MercenaryData, cell: Vector3i) -> bool:
	if enemy_near(cell, state, 1) > 0:
		return true
	for key: Variant in RescueGrid.cell_seers(state, cell, merc).keys():
		var e: MercenaryData = key as MercenaryData
		if e != null and RescueGrid.spread(state.pos3(e), cell) <= SHELTER_SIGHT:
			return true
	return false


#Nearest walkable free cell no enemy threatens; NO_CELL when the scan finds none.
static func hide_cell(merc: MercenaryData, state: BattleState) -> Vector3i:
	var reach: Dictionary = ReachCache.reachable_for(merc, state)
	#Packed as (cost, floor, x, y) so the plain sort ranks by walk cost and settles ties the same every run.
	var order: Array[Vector4i] = []
	for key: Variant in reach.keys():
		var cell: Vector3i = key as Vector3i
		var cost: int = int(reach[key])
		if cost > 0 and cost < PathTargeter.JUMP_COST_OFFSET:
			order.append(Vector4i(cost, cell.z, cell.x, cell.y))
	order.sort()
	var scanned: int = 0
	for packed: Vector4i in order:
		if scanned >= HIDE_SCAN:
			break
		var cell := Vector3i(packed.z, packed.w, packed.y)
		if not RescueGrid.cell_free(state.battlefield, state, cell, merc):
			continue
		scanned += 1
		if not threatened(state, merc, cell):
			return cell
	return PathTargeter.NO_CELL


#Free cell inside the prison cell when the walk there is safe; NO_CELL otherwise or when already inside.
static func cell_refuge(merc: MercenaryData, state: BattleState, safe_cell: bool = false) -> Vector3i:
	var rescue: Dictionary = state.rescue
	var rect: Rect2i = rescue["cell_rect"] as Rect2i
	var f: int = int(rescue["cell_floor"])
	var own: Vector3i = state.pos3(merc)
	if own.z == f and rect.has_point(Vector2i(own.x, own.y)):
		return PathTargeter.NO_CELL
	var best: Vector3i = PathTargeter.NO_CELL
	var best_dist: int = 1 << 24
	for cell: Vector3i in RescueGrid.free_cells(state.battlefield, state, rect, f, merc):
		var dist: int = RescueGrid.spread(own, cell)
		if dist < best_dist:
			best_dist = dist
			best = cell
	if best == PathTargeter.NO_CELL or not route_safe(merc, state, best):
		return PathTargeter.NO_CELL
	if not safe_cell and threatened(state, merc, best):
		return PathTargeter.NO_CELL
	return best
