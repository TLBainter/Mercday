class_name ChargeMover

#A charge: a straight-line move toward one target that leaves Charging at a severity equal to the Paces moved.


#Paces a charge may cover: half the Pace of one Move, at least 1, and 0 while the mover cannot move at all.
static func max_paces(mover: Battler) -> int:
	var pace: int = PaceBudget.pace_per_move(mover)
	if pace <= 0:
		return 0
	return maxi(1, floori(pace / 2.0))


#{"cells": Array[Vector3i], "paces": int, "stop": String} for the line from the mover toward the target.
#The line ends before a shut door, a floor change, a climb or roof jump step, a drop, an occupied cell or the
#target, and is cut back to the last cell the mover can stand on.
static func plan(mover: Battler, target: Battler, state: BattleState) -> Dictionary:
	var out: Dictionary = {"cells": [] as Array[Vector3i], "paces": 0, "stop": "pace"}
	if state == null or state.battlefield == null or target == null:
		out["stop"] = "target"
		return out
	var budget: int = max_paces(mover)
	if budget <= 0:
		return out
	var field: BattlefieldArea = state.battlefield
	var start: Vector3i = state.pos3(mover)
	var goal: Vector2i = state.get_position(target)
	var flying: bool = mover.is_flying()
	var tolerance: float = mover.fall_tolerance()
	var merc_size: int = int(mover.stats.get("size", 1))
	var alt: int = state.get_height(mover)
	var passable: Dictionary = state.ally_passable_3d(mover)
	var path: Array[Vector3i] = [start]
	var stop: String = "pace"
	var spent: int = 0
	for step: Dictionary in LineOfSight.line_steps(Vector2i(start.x, start.y), goal):
		var c: Vector2i = step["c"]
		var cell := Vector3i(c.x, c.y, start.z)
		var from_cell: Vector3i = path[path.size() - 1]
		if c == goal:
			stop = "target"
			break
		stop = _block_reason(mover, from_cell, cell, state, flying, tolerance, merc_size)
		if stop != "":
			break
		path.append(cell)
		var cost: int = int(MoveWalk._step_price(state, field, path, path.size() - 1, alt, passable, tolerance,
			flying, false, merc_size, mover)["cost"])
		if cost < 0:
			path.pop_back()
			stop = "blocked"
			break
		if spent + cost > budget:
			path.pop_back()
			stop = "pace"
			break
		spent += cost
		if flying:
			alt = PathCost.fly_arrival_altitude(from_cell, cell, field, alt, merc_size)
	var cells: Array[Vector3i] = []
	for i: int in range(1, path.size()):
		cells.append(path[i])
	while not cells.is_empty() and not MoveWalk.can_end_on(cells[cells.size() - 1], field, merc_size, flying):
		cells.pop_back()
	out["cells"] = cells
	out["paces"] = cells.size()
	out["stop"] = stop
	return out


static func _block_reason(mover: Battler, from_cell: Vector3i, cell: Vector3i, state: BattleState, flying: bool,
		tolerance: float, merc_size: int) -> String:
	var field: BattlefieldArea = state.battlefield
	if cell.z != from_cell.z:
		return "floor"
	if PathCost.is_shut_door(field, cell):
		return "door"
	if not PathCost.climb_step(from_cell, cell, field, flying, tolerance, merc_size).is_empty() \
			or not PathJump.roof_jump_step(from_cell, cell, field, flying, merc_size).is_empty():
		return "climb"
	if not flying and PathCost.walk_h_diff(from_cell, cell, field) <= -1.0:
		return "drop"
	if state.is_position_occupied(Vector2i(cell.x, cell.y), mover, cell.z):
		return "occupied"
	return ""


#Moves the mover along the planned line one cell at a time with the walk's reaction hooks, stopping when it
#drops; returns the Paces moved. One Pace or more leaves Charging at that severity. A disguised mover is revealed.
static func execute(mover: Battler, target: Battler, state: BattleState, lines: Array[String]) -> int:
	var m := mover as Monster
	if m != null and ShapeshiftSystem.is_disguised(m):
		ShapeshiftSystem.reveal(m, lines)
	var planned: Dictionary = plan(mover, target, state)
	var cells: Array[Vector3i] = planned["cells"]
	var moved: int = 0
	for cell: Vector3i in cells:
		var from3: Vector3i = state.pos3(mover)
		var from2 := Vector2i(from3.x, from3.y)
		var to2 := Vector2i(cell.x, cell.y)
		var height: int = state.get_height(mover)
		lines.append_array(MovementExecutor.advantage_attacks(mover, state, from2, to2, 0))
		if mover.is_dead or mover.current_hp <= 0:
			break
		state.set_position(mover, to2)
		moved += 1
		lines.append_array(ReactionHooks.enemy_enters_reach(mover, from3, height, state, 0))
		if mover.is_dead or mover.current_hp <= 0:
			break
	if moved > 0:
		mover.aim_active = false
		StateCascade.apply_state(mover, ConstStates.CHARGING, null, "", "engine:charge")
		StateInfliction.set_severity(mover, ConstStates.CHARGING, moved)
	lines.append("CHARGE: %s %d paces toward %s (stop %s)" % [mover.merc_name, moved, target.merc_name,
		String(planned["stop"])])
	return moved


#Charging lasts until the mover's next action: any action other than the charge itself ends it.
static func after_action(mover: Battler, action: ActionData) -> void:
	if action != null and action.charge:
		return
	clear(mover)


static func clear(mover: Battler) -> void:
	if ConstStates.has_state(mover, ConstStates.CHARGING):
		StateCascade.remove_state(mover, ConstStates.CHARGING)
