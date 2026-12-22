class_name MoveWalk

#Walks a Move's planned path: pace per cell, doors, bodies, drops, push-backs and the one re-plan.

const _SCAN_DEAD := 0
const _SCAN_DEPOSED := 1
const _SCAN_ALLY := 2


#AP the shut doors within `paces` of path[idx] and before the goal need for their Interact.
static func _door_reserve_ahead(merc: Battler, state: BattleState, field: BattlefieldArea,
		path: Array[Vector3i], idx: int, goal: Vector3i, paces: int) -> int:
	if field == null:
		return 0
	var doors := 0
	for j: int in range(idx, path.size()):
		if path[j] == goal or j - idx > paces:
			break
		if PathCost.is_shut_door(field, path[j]):
			doors += 1
	if doors <= 0:
		return 0
	return doors * state.get_cost(merc, "Interact", 2)


#Refunds the pace paid for cells past kept, trims the walk records and marks the dropped cells.
static func _trim_to(kept: int, traversed: Array, cost_at: Array, harm_at: Array, body_at: Array,
		path_harms: Array, body_traverse_lines: Array, rejected: Dictionary) -> int:
	if kept < 0 or kept >= traversed.size() - 1:
		return 0
	var refunded := 0
	for pk: int in range(kept + 1, traversed.size()):
		refunded += int(cost_at[pk])
		rejected[traversed[pk]] = true
	cost_at.resize(kept + 1)
	traversed.resize(kept + 1)
	for h: int in range(harm_at.size() - 1, -1, -1):
		if int(harm_at[h]) > kept:
			path_harms.remove_at(h)
			harm_at.remove_at(h)
	for b: int in range(body_at.size() - 1, -1, -1):
		if int(body_at[b]) > kept:
			body_traverse_lines.remove_at(b)
			body_at.remove_at(b)
	return refunded


#A walker ends a move on a standable cell; a flyer may also hover over a flyover cell.
static func can_end_on(cell: Vector3i, field: BattlefieldArea, merc_size: int, flying: bool) -> bool:
	if PathHelper.is_standable(cell, field, merc_size):
		return true
	return flying and PathCost.is_flyover_cell(cell, field)


#First merc on pos other than merc in the scanned pool: a dead body or a live Deposed merc among all placed mercs
#(_SCAN_DEAD, _SCAN_DEPOSED), or a live standing ally of merc (_SCAN_ALLY).
static func _occupant_at(pos: Vector3i, state: BattleState, mode: int, merc: Battler = null) -> Battler:
	var pool: Array
	if mode == _SCAN_ALLY:
		pool = state.get_allies(merc)
	else:
		pool = state.positions.keys()
	for m: Battler in pool:
		var hit: bool
		if mode == _SCAN_DEAD:
			hit = m.is_dead
		elif mode == _SCAN_DEPOSED:
			hit = BattleState._is_alive(m) and ConstStates.has_state(m, ConstStates.DEPOSED)
		else:
			hit = BattleState._is_alive(m) and not ConstStates.has_state(m, ConstStates.DEPOSED)
		if hit and m != merc and state.pos3(m) == pos:
			return m
	return null


static func _get_standing_ally_at(pos: Vector3i, merc: Battler, state: BattleState) -> Battler:
	return _occupant_at(pos, state, _SCAN_ALLY, merc)


#Extra pace for passing over a body or a prone merc at least the mover's size.
static func _surcharge(dead_body: Battler, deposed_merc: Battler, merc_size: int) -> int:
	var extra := 0
	if dead_body != null and int(dead_body.stats.get("size", 1)) >= merc_size:
		extra += 1
	if deposed_merc != null and int(deposed_merc.stats.get("size", 1)) >= merc_size:
		extra += 1
	return extra


static func _log_ledge_drop(merc: Battler, drop_taken: Dictionary, old_z: int, new_pos: Vector3i) -> void:
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("LEDGE DROP: %s %s F%d->F%d (%d,%d) paces=%d" % [
			merc.merc_name, str(drop_taken["kind"]), old_z, new_pos.z, new_pos.x, new_pos.y,
			int(drop_taken["paces"])])


#Opens a shut door standing on the path so the walk can carry on through it. The Interact
#costs its own AP and its narration rides with the cell the mover opened it from.
static func _open_door_in_stride(
		merc: Battler,
		state: BattleState,
		field: BattlefieldArea,
		cell: Vector3i,
		traversed: Array[Vector3i],
		body_at: Array[int],
		body_traverse_lines: Array[String]) -> bool:
	var obs: Dictionary = field.get_obs(Vector2i(cell.x, cell.y), cell.z)
	if obs.is_empty() or not PathCost.is_interactable_door(obs):
		return false
	if not state.can_afford(merc, state.get_cost(merc, "Interact", 2)):
		return false
	var door_lines: Array[String] = []
	if not InteractionSystem.perform(merc, obs, cell, state, door_lines, " during move"):
		return false
	for dl: String in door_lines:
		body_traverse_lines.append(dl)
		body_at.append(traversed.size() - 1)
	return true


#The single re-plan a Move may take: a fresh route from `from_cell` that avoids `blocked`.
#`require_goal` refuses the route unless it reaches the goal on the pace left.
static func _replan_move(ctx: MovementExecutor.WalkContext, reason: String, from_cell: Vector3i, blocked: Dictionary,
		budget: int, start_alt: int, require_goal: bool, rejected: Dictionary) -> Dictionary:
	var res: Dictionary = {
		"ran": false,
		"budget": budget,
		"end": from_cell,
		"pushed": 0,
		"drop_taken": {},
		"drop_cell": PathTargeter.NO_CELL,
		"floor_change": PathTargeter.NO_CELL,
	}
	if budget <= 0 or from_cell == ctx.goal:
		return res
	var rp_path := Pathfinder.find_path(from_cell, ctx.goal, ctx.field, ctx.ally_passable, ctx.fall_tolerance,
		ctx.flying, ctx.can_climb, ctx.merc_size, start_alt, blocked)
	for rj: int in range(1, rp_path.size()):
		if blocked.has(rp_path[rj]):
			rp_path.resize(rj)
			break
	if rp_path.size() <= 1:
		return res
	if require_goal and rp_path[rp_path.size() - 1] != ctx.goal:
		return res
	#The pace left must reach a cell beyond this walk's trail, or the re-plan is left untaken.
	var rp_reach := from_cell
	var rp_need := 0
	var rp_alt := start_alt
	for rk: int in range(1, rp_path.size()):
		var c := int(_step_price(ctx.state, ctx.field, rp_path, rk, rp_alt, ctx.ally_passable, ctx.fall_tolerance,
			ctx.flying, ctx.can_climb, ctx.merc_size, ctx.merc)["cost"])
		if c < 0:
			break
		rp_need += c
		if rp_need > budget:
			break
		if ctx.flying:
			rp_alt = PathCost.fly_arrival_altitude(rp_path[rk - 1], rp_path[rk], ctx.field, rp_alt, ctx.merc_size)
		rp_reach = rp_path[rk]
	if require_goal and rp_reach != ctx.goal:
		return res
	if ctx.traversed.has(rp_reach):
		return res
	var rp_kept := ctx.traversed.size() - 1
	var rp_lines := ctx.body_traverse_lines.size()
	var rp_walk := _walk(ctx, rp_path, 0, budget, from_cell, start_alt,
		PathTargeter.is_flanked_by_known(from_cell, ctx.known_enemies))
	var rp_budget := rp_walk["budget"] as int
	var rp_drop := rp_walk["drop_taken"] as Dictionary
	var rp_drop_cell := rp_walk["drop_cell"] as Vector3i
	#The first walk already narrated leaving the cell the re-plan starts on.
	for dl: int in range(ctx.body_traverse_lines.size() - 1, rp_lines - 1, -1):
		if ctx.body_at[dl] == rp_kept:
			ctx.body_traverse_lines.remove_at(dl)
			ctx.body_at.remove_at(dl)
	var rp_end := from_cell
	for k2: int in range(ctx.traversed.size() - 1, rp_kept, -1):
		var t2: Vector3i = ctx.traversed[k2]
		if ctx.state.is_position_occupied(Vector2i(t2.x, t2.y), ctx.merc, t2.z):
			continue
		if not can_end_on(t2, ctx.field, ctx.merc_size, ctx.flying):
			continue
		rp_end = t2
		break
	var end_idx := ctx.traversed.find(rp_end)
	var pushed := _trim_to(end_idx, ctx.traversed, ctx.cost_at, ctx.harm_at, ctx.body_at, ctx.path_harms,
		ctx.body_traverse_lines, rejected)
	rp_budget += pushed
	_keep_spot_lines(ctx, rp_walk)
	if not rp_drop.is_empty() and rp_end != rp_drop_cell:
		rp_drop = {}
	res["ran"] = true
	res["budget"] = rp_budget
	res["end"] = rp_end
	res["pushed"] = pushed
	res["drop_taken"] = rp_drop
	res["drop_cell"] = rp_drop_cell
	res["floor_change"] = rp_walk["floor_change"] as Vector3i
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("MOVE REPLAN: %s from (%d,%d) budget=%d reason=%s -> (%d,%d)" % [
			ctx.merc.merc_name, from_cell.x, from_cell.y, budget, reason, rp_end.x, rp_end.y])
	return res


#Price of the step onto path[i] plus what it passes over: {"cost", "door", "body", "deposed"}.
#The planner's door surcharge stands in for the Interact the walk pays in AP once funded; mover is never its own body.
static func _step_price(state: BattleState, field: BattlefieldArea, path: Array[Vector3i], i: int,
		alt: int, ally_passable: Dictionary, fall_tolerance: float, flying: bool, can_climb: bool,
		merc_size: int, mover: Battler = null) -> Dictionary:
	var from_cell: Vector3i = path[i - 1]
	var cell: Vector3i = path[i]
	var door := PathCost.is_shut_door(field, cell)
	var cost := PathCost.cell_pace_cost(from_cell, cell, field, ally_passable, fall_tolerance,
		flying, can_climb, merc_size, alt)
	var dead_body := _occupant_at(from_cell, state, _SCAN_DEAD, mover)
	var deposed_merc := _occupant_at(from_cell, state, _SCAN_DEPOSED, mover)
	if cost >= 0:
		if door:
			cost -= MoverRouting.door_pace_penalty
		cost += _surcharge(dead_body, deposed_merc, merc_size)
	return {"cost": cost, "door": door, "body": dead_body, "deposed": deposed_merc}


#Cell the walk would end on with the pool and the Moves it may still buy; the start cell when it would not move.
static func _dry_walk_end(ctx: MovementExecutor.WalkContext, path: Array[Vector3i], path_start_idx: int, budget: int,
		start_cell: Vector3i, cur_alt: int, start_flanked: bool) -> Vector3i:
	var sim: Dictionary = ctx.buy.duplicate()
	sim["dry"] = true
	var end := start_cell
	var alt := cur_alt
	var occ_seen := false
	for i: int in range(path_start_idx + 1, path.size()):
		var from_cell: Vector3i = path[i - 1]
		var cell: Vector3i = path[i]
		#The Climb action takes the link, so the walk it is planned into ends on the foot cell.
		if not PathCost.climb_step(from_cell, cell, ctx.field, ctx.flying, ctx.fall_tolerance,
				ctx.merc_size).is_empty():
			break
		#The Jump action takes the roof leap, so the walk it is planned into ends on the take-off cell.
		if not PathJump.roof_jump_step(from_cell, cell, ctx.field, ctx.flying, ctx.merc_size).is_empty():
			break
		var price := _step_price(ctx.state, ctx.field, path, i, alt, ctx.ally_passable, ctx.fall_tolerance,
			ctx.flying, ctx.can_climb, ctx.merc_size, ctx.merc)
		var cost := int(price["cost"])
		var door: bool = price["door"]
		if cost < 0:
			break
		if cell != ctx.goal and not start_flanked and PathTargeter.is_flanked_by_known(cell, ctx.known_enemies):
			break
		if budget < cost:
			sim["door_reserve"] = _door_reserve_ahead(ctx.merc, ctx.state, ctx.field, path, i, ctx.goal,
				PaceBudget.purchase_reach(ctx.merc, budget, cost))
			var need := PaceBudget.fund_need(ctx.merc, ctx.state, sim, budget, cost)
			if need < 0:
				break
			budget += need * PaceBudget.pace_per_move(ctx.merc)
			sim["bought"] = int(sim["bought"]) + need
			sim["left"] = int(sim["left"]) - need
			sim["sim_ap"] = int(sim.get("sim_ap", 0)) + int(sim.get("need_ap", 0))
		#The Interact of a door opened in stride comes out of the AP the walk has left.
		if door:
			var interact := ctx.state.get_cost(ctx.merc, "Interact", 2)
			if ctx.merc.current_ap + ctx.merc.excess_ap - int(sim.get("sim_ap", 0)) < interact:
				sim["why"] = "door_ap"
				break
			sim["sim_ap"] = int(sim.get("sim_ap", 0)) + interact
		budget -= cost
		if ctx.flying:
			alt = PathCost.fly_arrival_altitude(from_cell, cell, ctx.field, alt, ctx.merc_size)
		if can_end_on(cell, ctx.field, ctx.merc_size, ctx.flying):
			if ctx.state.is_position_occupied(Vector2i(cell.x, cell.y), ctx.merc, cell.z):
				occ_seen = true
			else:
				end = cell
		if from_cell.z != cell.z and not PathCost.drop_link(from_cell, cell, ctx.field).is_empty():
			break
	var dry_why := str(sim.get("why", ""))
	if dry_why.is_empty() and end == start_cell:
		dry_why = "occupied" if occ_seen else "no_step"
	ctx.buy["dry_why"] = dry_why
	return end


#Walks one planned path, charging pace per cell and collecting harms, narration and any
#drop taken. Shared by the first walk and by the re-plan that follows a push-back.
static func _walk(ctx: MovementExecutor.WalkContext, path: Array[Vector3i], path_start_idx: int, budget: int,
		start_cell: Vector3i, cur_alt: int, start_flanked: bool) -> Dictionary:
	var last := start_cell
	var drop_taken: Dictionary = {}
	var drop_cell := PathTargeter.NO_CELL
	var floor_change_cell := PathTargeter.NO_CELL
	#The walk halted because the pace pool could pay no further step.
	var _pool_stop := false
	var _band_stop := false
	var _band_budget := 0
	#Flyover cells of the band the walk could not cross, for the band re-plan.
	var _band_cells: Array[Vector3i] = []
	var _flanked_abort_fired := false
	var _flanked_abort_cell := PathTargeter.NO_CELL
	#Shut door the walk halted in front of; the mover opens it with the Interact action.
	var _door_stop := PathTargeter.NO_CELL
	#The mover sank into a pool on this walk and stops where it stands.
	var _sank := false
	#Climb link the walk halted at the foot of, with that foot cell; the Climb action takes it.
	var _climb_route: Dictionary = {}
	#Roof leap the walk halted at the take-off of, with that cell; the Jump action takes it.
	var _jump_route: Dictionary = {}
	#Narration of the hunted monster spotting the mover; the walk ends on that cell.
	var _spot_lines: Array[String] = []
	var _spotted := false
	var _is_free := func(c: Vector3i) -> bool:
		return not ctx.state.is_position_occupied(Vector2i(c.x, c.y), ctx.merc, c.z)
	for i: int in range(path_start_idx + 1, path.size()):
		var from_cell: Vector3i = path[i - 1]
		var cell: Vector3i = path[i]
		var climb_here: Dictionary = PathCost.climb_step(from_cell, cell, ctx.field, ctx.flying, ctx.fall_tolerance,
			ctx.merc_size)
		if not climb_here.is_empty():
			climb_here["foot"] = from_cell
			_climb_route = climb_here
			break
		var jump_here: Dictionary = PathJump.roof_jump_step(from_cell, cell, ctx.field, ctx.flying, ctx.merc_size)
		if not jump_here.is_empty():
			jump_here["foot"] = from_cell
			_jump_route = jump_here
			break
		var price := _step_price(ctx.state, ctx.field, path, i, cur_alt, ctx.ally_passable, ctx.fall_tolerance,
			ctx.flying, ctx.can_climb, ctx.merc_size, ctx.merc)
		var cost := int(price["cost"])
		var door: bool = price["door"]
		var dead_body: Battler = price["body"]
		var deposed_merc: Battler = price["deposed"]
		if cost < 0:
			break
		if cell != ctx.goal and not start_flanked and PathTargeter.is_flanked_by_known(cell, ctx.known_enemies):
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("[MOVE] flanked-abort: %s at (%d,%d)" % [
					ctx.merc.merc_name, cell.x, cell.y])
			_flanked_abort_cell = cell
			_flanked_abort_fired = true
			break
		if budget < cost:
			ctx.buy["door_reserve"] = _door_reserve_ahead(ctx.merc, ctx.state, ctx.field, path, i, ctx.goal,
				PaceBudget.purchase_reach(ctx.merc, budget, cost))
		var funded := PaceBudget.fund_step(ctx.merc, ctx.state, ctx.buy, budget, cost)
		if funded < 0:
			_pool_stop = true
			break
		budget = funded
		if door and not _open_door_in_stride(ctx.merc, ctx.state, ctx.field, cell, ctx.traversed, ctx.body_at,
				ctx.body_traverse_lines):
			_door_stop = cell
			break
		#A flyer may hover mid-band, but never where the path holds no standable cell ahead.
		if ctx.flying and not PathHelper.is_standable(cell, ctx.field, ctx.merc_size):
			var _la_need := FlyAltitude.fly_band_paces(path, i, cost, ctx.field, ctx.ally_passable,
				ctx.fall_tolerance, ctx.can_climb, ctx.merc_size, cur_alt, _is_free)
			if _la_need < 0:
				_band_stop = true
				_band_budget = budget
				for _bj: int in range(i, path.size()):
					if PathHelper.is_standable(path[_bj], ctx.field, ctx.merc_size) \
							and (_is_free.call(path[_bj]) as bool):
						break
					_band_cells.append(path[_bj])
				break
		budget -= cost
		if ctx.flying:
			cur_alt = PathCost.fly_arrival_altitude(from_cell, cell, ctx.field, cur_alt, ctx.merc_size)
		if dead_body != null and int(dead_body.stats.get("size", 1)) >= ctx.merc_size:
			ctx.body_traverse_lines.append("  %s moves through the body of %s." % [
				BattleState.colored_name(ctx.merc, ctx.state), dead_body.merc_name])
			ctx.body_at.append(ctx.traversed.size() - 1)
		if deposed_merc != null:
			ctx.body_traverse_lines.append("  %s steps over the prone %s." % [
				BattleState.colored_name(ctx.merc, ctx.state), deposed_merc.merc_name])
			ctx.body_at.append(ctx.traversed.size() - 1)
		var traversed_ally := _get_standing_ally_at(from_cell, ctx.merc, ctx.state)
		if traversed_ally != null:
			ctx.body_traverse_lines.append("  %s passes through %s's position." % [
				BattleState.colored_name(ctx.merc, ctx.state), traversed_ally.merc_name])
			ctx.body_at.append(ctx.traversed.size() - 1)
		last = cell
		ctx.traversed.append(cell)
		ctx.cost_at.append(cost)
		if ctx.field.is_cavern:
			var cavern_lines: Array[String] = []
			var sank := CavernRules.on_enter_cell(ctx.merc, Vector2i(from_cell.x, from_cell.y),
				Vector2i(cell.x, cell.y), ctx.state, cavern_lines)
			for cl: String in cavern_lines:
				ctx.body_traverse_lines.append(cl)
				ctx.body_at.append(ctx.traversed.size() - 1)
			if sank:
				_sank = true
				break
		if MonsterHunt.is_unspotted(ctx.state):
			var hunt_lines: Array[String] = []
			var spotted: bool = HuntNotice.check_cell(ctx.merc, cell, cur_alt, ctx.state, hunt_lines,
				ctx.get_instance_id())
			for hl: String in hunt_lines:
				ctx.body_traverse_lines.append(hl)
				ctx.body_at.append(ctx.traversed.size() - 1)
			if spotted:
				_spot_lines = hunt_lines
				_spotted = true
				break
		if from_cell.z != cell.z and floor_change_cell == PathTargeter.NO_CELL:
			floor_change_cell = cell
		var path_obs: Dictionary = ctx.field.get_obs(Vector2i(cell.x, cell.y), cell.z)
		if not path_obs.is_empty():
			var d: ObstacleData = path_obs.get("data") as ObstacleData
			if d != null and d.passthrough and d.pt_enter_harm > 0 and not MoverRouting.passes_through(ctx.merc):
				ctx.path_harms.append({"damage": d.pt_enter_harm, "type": d.pt_harm_type, "name": d.obstacle_name})
				ctx.harm_at.append(ctx.traversed.size() - 1)
		if from_cell.z != cell.z:
			var _dlk: Dictionary = PathCost.drop_link(from_cell, cell, ctx.field)
			if not _dlk.is_empty():
				drop_taken = _dlk
				drop_cell = cell
				break
	return {
		"budget": budget,
		"last": last,
		"cur_alt": cur_alt,
		"drop_taken": drop_taken,
		"drop_cell": drop_cell,
		"floor_change": floor_change_cell,
		"band_stop": _band_stop,
		"band_budget": _band_budget,
		"band_cells": _band_cells,
		"pool_stop": _pool_stop,
		"flanked_fired": _flanked_abort_fired,
		"flanked_cell": _flanked_abort_cell,
		"door_stop": _door_stop,
		"sank": _sank,
		"climb_route": _climb_route,
		"jump_route": _jump_route,
		"spotted": _spotted,
		"spot_lines": _spot_lines,
	}


#Puts back the spotting narration a push-back trim dropped; the spot already changed the battle.
static func _keep_spot_lines(ctx: MovementExecutor.WalkContext, walk: Dictionary) -> void:
	for sl: String in walk.get("spot_lines", [] as Array[String]) as Array[String]:
		if not ctx.body_traverse_lines.has(sl):
			ctx.body_traverse_lines.append(sl)
			ctx.body_at.append(ctx.traversed.size() - 1)


#Push-back trim, the one re-plan and the pool bookkeeping that close a walk.
#Writes the walk outcome to ctx; true when the Move ends here with nothing to narrate.
static func _finish_walk(ctx: MovementExecutor.WalkContext, walk: Dictionary) -> bool:
	ctx.new_pos = ctx.old_pos
	var _door_no_step := false
	var budget := walk["budget"] as int
	var last := walk["last"] as Vector3i
	ctx.drop_taken = walk["drop_taken"] as Dictionary
	var drop_cell: Vector3i = walk["drop_cell"] as Vector3i
	ctx.floor_change = walk["floor_change"] as Vector3i
	var _band_stop := walk["band_stop"] as bool
	var _band_budget := walk["band_budget"] as int
	var _band_cells: Array[Vector3i] = walk["band_cells"] as Array[Vector3i]
	var _flanked_abort_fired := walk["flanked_fired"] as bool
	var _flanked_abort_cell := walk["flanked_cell"] as Vector3i
	var _door_stop := walk["door_stop"] as Vector3i
	var _pool_stop := walk["pool_stop"] as bool
	#Paces charged on the first walk, for the MOVE PATH line.
	var _planned := ctx.pool_start + int(ctx.buy["bought"]) * PaceBudget.pace_per_move(ctx.merc) - budget
	for k: int in range(ctx.traversed.size() - 1, 0, -1):
		var _tk: Vector3i = ctx.traversed[k]
		if ctx.state.is_position_occupied(Vector2i(_tk.x, _tk.y), ctx.merc, _tk.z):
			continue
		if not can_end_on(_tk, ctx.field, ctx.merc_size, ctx.flying):
			continue
		last = _tk
		break
	ctx.new_pos = last
	if not can_end_on(ctx.new_pos, ctx.field, ctx.merc_size, ctx.flying):
		ctx.new_pos = ctx.old_pos
	#A push-back can leave the mover out of reach of the door it halted at, and
	#only a mover standing next to the door can spend Interact on it.
	if _door_stop != PathTargeter.NO_CELL and ctx.new_pos.z == _door_stop.z \
			and maxi(absi(ctx.new_pos.x - _door_stop.x), absi(ctx.new_pos.y - _door_stop.y)) <= 1:
		ctx.state.pending_interact[ctx.merc] = _door_stop
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("MOVE STOP: %s at (%d,%d) closed door at (%d,%d)" % [
				ctx.merc.merc_name, ctx.new_pos.x, ctx.new_pos.y, _door_stop.x, _door_stop.y])
		#The door is the very next cell, so no step was taken; only a re-plan
		#that routes around it can still earn the Move its AP.
		if ctx.new_pos == ctx.old_pos:
			_door_no_step = true
	if ctx.new_pos == ctx.old_pos:
		ctx.stall_why = "unstandable" if ctx.traversed.size() > 1 else "no_step"
		var _sp: Array[String] = []
		for _spc: Vector3i in ctx.traversed:
			_sp.append("(%d,%d,%d)" % [_spc.x, _spc.y, _spc.z])
		ctx.stall_path = " -> ".join(_sp)
		if _pool_stop:
			ctx.stall_why = "pool_empty"
	#The flyer could not clear the band, so it halts on the last standable cell.
	if _band_stop:
		if ctx.new_pos == ctx.old_pos:
			ctx.stall_why = "band_exceeds_pace band=none"
		elif EncounterLogger.is_active():
			EncounterLogger.log_verbose("MOVE PARTIAL: %s stopped at (%d,%d) reason=band_exceeds_pace band=none budget=%d" % [
				ctx.merc.merc_name, ctx.new_pos.x, ctx.new_pos.y, _band_budget])
	var _kept := ctx.traversed.find(ctx.new_pos)
	#Paces paid for cells the push-back took the mover off; the pool gets them back.
	var _rejected: Dictionary = {}
	var _pushed := _trim_to(_kept, ctx.traversed, ctx.cost_at, ctx.harm_at, ctx.body_at, ctx.path_harms,
		ctx.body_traverse_lines, _rejected)
	budget += _pushed
	_keep_spot_lines(ctx, walk)
	if not ctx.drop_taken.is_empty() and ctx.new_pos != drop_cell:
		ctx.drop_taken = {}
	#Altitude the mover holds on the cell the walk left it on.
	var _rp_alt := ctx.altitude
	if ctx.flying:
		_rp_alt = FlyAltitude._replay_altitude(ctx.traversed, ctx.field, ctx.altitude, ctx.merc_size)
	#One re-plan per Move: whatever halted the walk names the cells the new route
	#must avoid and how much the alternative has to deliver before it is taken.
	var _rp_reason := ""
	var _rp_blocked: Dictionary = {}
	var _rp_require_goal := false
	if _door_stop != PathTargeter.NO_CELL:
		_rp_reason = "door"
		_rp_blocked[_door_stop] = true
		_rp_require_goal = true
	elif _band_stop:
		_rp_reason = "band"
		for _bc: Vector3i in _band_cells:
			_rp_blocked[_bc] = true
		_rp_require_goal = true
	elif _flanked_abort_fired and _flanked_abort_cell != PathTargeter.NO_CELL:
		_rp_reason = "flanked"
		_rp_blocked[_flanked_abort_cell] = true
	elif not ctx.drop_taken.is_empty() and ctx.new_pos == drop_cell:
		_rp_reason = "drop"
	elif _pushed > 0 and ctx.drop_taken.is_empty():
		_rp_reason = "pushback"
		_rp_blocked = _rejected
	#A mover on the bottom of a pool takes no further route this Move.
	if walk.get("sank", false):
		_rp_reason = ""
	#A walk halted at the foot of a climb ends here; the Climb action takes the link next.
	if not (walk.get("climb_route", {}) as Dictionary).is_empty():
		_rp_reason = ""
	#A walk halted on a roof leap take-off cell ends here; the Jump action takes the leap next.
	if not (walk.get("jump_route", {}) as Dictionary).is_empty():
		_rp_reason = ""
	#A mover the hunted monster spotted stops and re-decides with the pace left.
	if walk.get("spotted", false):
		_rp_reason = ""
	if _rp_reason != "" and (budget <= 0 or ctx.new_pos == ctx.goal):
		_rp_reason = ""
	if _rp_reason == "drop":
		#The fall lands before the re-plan so its damage and any Deposed count.
		_log_ledge_drop(ctx.merc, ctx.drop_taken, ctx.old_pos.z, ctx.new_pos)
		MovePathSelect._turn_path_cache.erase(ctx.merc)
		ctx.drop_lines.append_array(FallResolver.resolve_fall(ctx.merc, int(ctx.drop_taken["paces"]), ctx.state))
		ctx.state.set_height(ctx.merc, 0)
		ctx.drop_taken = {}
		_rp_alt = 0
		if not BattleState._is_alive(ctx.merc) or ConstStates.has_state(ctx.merc, ConstStates.DEPOSED):
			_rp_reason = ""
	if _rp_reason != "":
		var _rp_from := ctx.new_pos
		var _rp: Dictionary = _replan_move(ctx, _rp_reason, ctx.new_pos, _rp_blocked, budget, _rp_alt,
			_rp_require_goal, _rejected)
		if _rp["ran"] as bool:
			budget = _rp["budget"] as int
			_pushed += _rp["pushed"] as int
			ctx.drop_taken = _rp["drop_taken"] as Dictionary
			drop_cell = _rp["drop_cell"] as Vector3i
			if ctx.floor_change == PathTargeter.NO_CELL:
				ctx.floor_change = _rp["floor_change"] as Vector3i
			var _rp_end := _rp["end"] as Vector3i
			if _rp_end != _rp_from:
				ctx.new_pos = _rp_end
				MovePathSelect._turn_path_cache.erase(ctx.merc)
				if _rp_reason == "door":
					ctx.state.pending_interact.erase(ctx.merc)
					_door_no_step = false
	#A cell a push-back took the mover off is no goal for anyone this round.
	for _rc: Vector3i in _rejected:
		MoveBlocks._raise_blocked(_rc, ctx.state.round_number)
	#Paces left at a door the mover cannot open are forfeited; no later Move retries the door.
	if budget > 0 and _door_stop != PathTargeter.NO_CELL \
			and ctx.state.pending_interact.get(ctx.merc, PathTargeter.NO_CELL) == _door_stop \
			and not ctx.state.can_afford(ctx.merc, ctx.state.get_cost(ctx.merc, "Interact", 2)):
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("POOL DROPPED: %s %d paces at closed door (%d,%d)" % [
				ctx.merc.merc_name, budget, _door_stop.x, _door_stop.y])
		budget = 0
	ctx.state.set_pace_pool(ctx.merc, maxi(0, budget))
	var _why := str(ctx.buy.get("why", ""))
	if _pool_stop and _why != "moves_spent" and ctx.new_pos != ctx.old_pos and ctx.new_pos != ctx.goal \
			and EncounterLogger.is_active():
		EncounterLogger.log_verbose("MOVE PARTIAL: %s stopped at (%d,%d) reason=pool_empty why=%s pool=%d" % [
			ctx.merc.merc_name, ctx.new_pos.x, ctx.new_pos.y, _why, maxi(0, budget)])
	if _door_no_step and ctx.new_pos == ctx.old_pos:
		return true
	#A flyer that ran out of paces mid-band holds the altitude it crossed it with.
	if ctx.flying and ctx.new_pos != ctx.old_pos and not PathHelper.is_standable(ctx.new_pos, ctx.field, ctx.merc_size):
		ctx.hover_alt = FlyAltitude._replay_altitude(ctx.traversed, ctx.field, ctx.altitude, ctx.merc_size)
	ctx.pace_left = maxi(0, budget)
	if ctx.flying and ctx.new_pos != ctx.old_pos:
		for _fi2: int in range(1, ctx.traversed.size()):
			var _fcell: Vector3i = ctx.traversed[_fi2]
			var _f2d := Vector2i(_fcell.x, _fcell.y)
			if ctx.field.is_stair_cell(_f2d, _fcell.z):
				continue
			var _fobs: Dictionary = ctx.field.get_obs(_f2d, _fcell.z)
			if _fobs.is_empty() or PathCost.is_ground_pass(_fobs):
				continue
			var _ftop: float = ctx.field.cell_base_elevation(_f2d, _fcell.z) + BattlefieldArea.obstacle_height(_fobs)
			if _ftop > ctx.fly_top:
				ctx.fly_top = _ftop
	if _flanked_abort_fired and ctx.new_pos != ctx.old_pos:
		MoveBlocks._raise_blocked(ctx.goal, ctx.state.round_number + 3)
	if _flanked_abort_fired and ctx.new_pos == ctx.old_pos and _flanked_abort_cell != PathTargeter.NO_CELL:
		var _fa_tpos := ctx.state.pos3(ctx.move_target)
		if Vector2i(_fa_tpos.x, _fa_tpos.y) != Vector2i(-1, -1):
			for _fac: Vector3i in MoveBlocks._ring8(_fa_tpos, ctx.field):
				MoveBlocks._raise_blocked(_fac, ctx.state.round_number + 3)
	if MovePathSelect._turn_path_cache.has(ctx.merc):
		var _cti: int = ctx.path_start_idx
		for _ctj in range(ctx.path_start_idx, ctx.path.size()):
			if ctx.path[_ctj] == ctx.new_pos:
				_cti = _ctj
				break
		(MovePathSelect._turn_path_cache[ctx.merc] as Dictionary)["idx"] = _cti
	for _sfi: int in range(1, ctx.traversed.size()):
		if ctx.traversed[_sfi].z != ctx.traversed[_sfi - 1].z:
			continue
		var _sf_drop := -PathCost.walk_h_diff(ctx.traversed[_sfi - 1], ctx.traversed[_sfi], ctx.field)
		if _sf_drop >= 1.0:
			ctx.step_falls.append(int(floor(_sf_drop)))
	if EncounterLogger.is_active() and ctx.traversed.size() > 1:
		var parts: Array[String] = []
		for c: Vector3i in ctx.traversed:
			parts.append("(%d,%d)" % [c.x, c.y])
		var _avail := ctx.pool_start + int(ctx.buy["bought"]) * PaceBudget.pace_per_move(ctx.merc)
		EncounterLogger.log_verbose("MOVE PATH: %s  planned %d, pushed back %d, moved %d of %d pool=%d" % [
			" -> ".join(parts), _planned, _pushed, _avail - budget, _avail, maxi(0, budget)])
	return false


#Walks the planned path; false when the Move ends here with nothing to narrate.
static func _move_walk(ctx: MovementExecutor.WalkContext) -> bool:
	var mplan: Dictionary = ctx.state.move_plan.get(ctx.merc, {}) as Dictionary
	var pool_start := ctx.state.get_pace_pool(ctx.merc)
	ctx.pool_start = pool_start
	#A mover whose paces are capped at 0 never leaves its cell by its own Move and buys no Move.
	if PaceBudget.pace_per_move(ctx.merc) <= 0:
		MovePathSelect._turn_path_cache.erase(ctx.merc)
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("MOVE REFUSED: %s goal=(%d,%d) reason=no_pace pool=%d" % [
				ctx.merc.merc_name, ctx.goal.x, ctx.goal.y, pool_start])
		return false
	#Move purchases this walk may still make, and the AP it holds back for them.
	var buy: Dictionary = {
		"action_name": ctx.action_name,
		"left": maxi(1, int(mplan.get("moves_allowed", 1))),
		"reserve": maxi(0, int(mplan.get("reserve_ap", 0))),
		"bought": 0,
		"pool_start": pool_start,
		"why": "",
	}
	ctx.buy = buy
	ctx.traversed.append(ctx.old_pos)
	ctx.cost_at.append(0)
	ctx.merc_size = int(ctx.merc.stats.get("size", 1))
	#Whether known enemies flank the mover in the cell it leaves.
	var start_flanked := PathTargeter.is_flanked_by_known(ctx.old_pos, ctx.known_enemies)
	#A walk that cannot pay its way to any cell it may end on buys nothing.
	var dry_end := _dry_walk_end(ctx, ctx.path, ctx.path_start_idx, pool_start, ctx.old_pos, ctx.altitude,
		start_flanked)
	if dry_end == ctx.old_pos:
		#The route's first step is the link itself, so the walk hands the foot to the Climb action.
		var foot_climb: Dictionary = PathCost.climb_step(ctx.old_pos, ctx.path[ctx.path_start_idx + 1],
			ctx.field, ctx.flying, ctx.fall_tolerance, ctx.merc_size)
		if not foot_climb.is_empty():
			ctx.state.set_climb_route(ctx.merc, foot_climb["link"] as Dictionary,
				bool(foot_climb["down"]), ctx.old_pos)
			MovePathSelect._turn_path_cache.erase(ctx.merc)
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("MOVE CLIMB FOOT: %s foot=(%d,%d,%d) dir=%s" % [
					ctx.merc.merc_name, ctx.old_pos.x, ctx.old_pos.y, ctx.old_pos.z,
					"down" if bool(foot_climb["down"]) else "up"])
			return false
		#The same handover for a route whose first step is a roof leap.
		var foot_jump: Dictionary = PathJump.roof_jump_step(ctx.old_pos, ctx.path[ctx.path_start_idx + 1],
			ctx.field, ctx.flying, ctx.merc_size)
		if not foot_jump.is_empty():
			ctx.state.set_jump_route(ctx.merc, foot_jump["to"] as Vector3i, ctx.old_pos)
			MovePathSelect._turn_path_cache.erase(ctx.merc)
			if EncounterLogger.is_active():
				var fj: Vector3i = foot_jump["to"] as Vector3i
				EncounterLogger.log_verbose("MOVE JUMP FOOT: %s foot=(%d,%d,%d) land=(%d,%d,%d)" % [
					ctx.merc.merc_name, ctx.old_pos.x, ctx.old_pos.y, ctx.old_pos.z, fj.x, fj.y, fj.z])
			return false
		var dry_why := str(buy.get("dry_why", ""))
		#An AP-short walk whose next cell is a shut door opens it with the Interact action instead.
		var door_first := dry_why != "occupied" and dry_why != "no_step" \
				and PathCost.is_shut_door(ctx.field, ctx.path[ctx.path_start_idx + 1])
		if door_first:
			ctx.state.pending_interact[ctx.merc] = ctx.path[ctx.path_start_idx + 1]
		else:
			MoveBlocks._raise_blocked(ctx.goal, ctx.state.round_number)
		MovePathSelect._turn_path_cache.erase(ctx.merc)
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("MOVE REFUSED: %s goal=(%d,%d) reason=%s pool=%d moves=%d why=%s" % [
				ctx.merc.merc_name, ctx.goal.x, ctx.goal.y, "door_first" if door_first else "pool_short",
				pool_start, int(buy["left"]), dry_why])
			EncounterLogger.log_verbose("MOVE REFUSED STEPS: %s pp=%d ap=%d+%d reserve=%d %s" % [
				ctx.merc.merc_name, PaceBudget.pace_per_move(ctx.merc), ctx.merc.current_ap, ctx.merc.excess_ap,
				int(buy["reserve"]),
				MoveDiagnostics.refused_steps(ctx, ctx.path, ctx.path_start_idx, ctx.altitude)])
		return false
	var walk := _walk(ctx, ctx.path, ctx.path_start_idx, pool_start, ctx.old_pos, ctx.altitude, start_flanked)
	var abort := _finish_walk(ctx, walk)
	var cr: Dictionary = walk["climb_route"] as Dictionary
	if not cr.is_empty() and ctx.new_pos == (cr["foot"] as Vector3i):
		ctx.state.set_climb_route(ctx.merc, cr["link"] as Dictionary, bool(cr["down"]), ctx.new_pos)
	var jr: Dictionary = walk["jump_route"] as Dictionary
	if not jr.is_empty() and ctx.new_pos == (jr["foot"] as Vector3i):
		ctx.state.set_jump_route(ctx.merc, jr["to"] as Vector3i, ctx.new_pos)
	if abort:
		return false
	var drag_idx := ctx.path.find(ctx.new_pos)
	if drag_idx >= 1:
		ctx.drag_from = ctx.path[drag_idx - 1]
	return true
