class_name MoveGoal

#Picks the cell a Move heads for and settles it against the mover's reach.

const _CONFIG := preload("res://Scripts/Actions/Resources/BattleConfig.tres")


static func compute_move_position(
		merc: Battler,
		move_target: Battler,
		action_name: String,
		state: BattleState,
		flank_ally: Battler = null,
		stop_dist_override: int = -1,
		enemies: Array[Battler] = []) -> Vector3i:
	if action_name == "Move Far":
		return PathTargeter.best_retreat_cell(merc, enemies, state, move_target)
	#A ranged unit that scored a roof post walks to its foot instead of closing on the enemy.
	var post: Vector3i = RoofPostScore.goal_cell(merc, state)
	if post != PathTargeter.NO_CELL and state.get_enemies(merc).has(move_target):
		return post
	return PathTargeter.best_approach_cell(merc, move_target, state, flank_ally, stop_dist_override, true)


#Goal cell the mover can actually reach, with the reachability map the path search reuses.
static func _resolve_goal(merc: Battler, state: BattleState, field: BattlefieldArea,
		goal: Vector3i, old_pos: Vector3i, fall_tolerance: float, can_climb: bool,
		move_size: int, flying: bool, altitude: int) -> Dictionary:
	var _raw_goal := goal
	#Run for its effect: it sets this mover's door surcharge and grows its flood to two turns of Pace.
	ReachCache.reachable_for(merc, state)
	#The goal and the window nearest_passable_to scans are grown past the two-turn bound.
	var _reach: Dictionary = ReachCache.reachable_around_for(merc, state, _raw_goal)
	var _mover := {"fall_tolerance": fall_tolerance, "can_climb": can_climb, "merc_size": move_size,
		"flying": flying, "altitude": altitude, "state": state, "merc": merc}
	goal = PathHelper.nearest_passable_to(_raw_goal, field, _mover, {}, _reach, old_pos,
		PathTargeter.JUMP_COST_OFFSET - 1)
	if goal != _raw_goal and EncounterLogger.is_active():
		EncounterLogger.log_verbose("MOVE GOAL ADJUST: (%d,%d)->(%d,%d) reason=%s" % [
			_raw_goal.x, _raw_goal.y, goal.x, goal.y,
			MoveDiagnostics.goal_adjust_reason(_raw_goal, field, state, merc)])
	if MoveBlocks._blocked_path_goals.has(goal):
		if (MoveBlocks._blocked_path_goals[goal] as int) >= state.round_number:
			var _excl: Dictionary = {}
			for _bg: Vector3i in MoveBlocks._blocked_path_goals:
				if (MoveBlocks._blocked_path_goals[_bg] as int) >= state.round_number:
					_excl[_bg] = true
			#The goal itself is excluded here, so the cells around it are grown to.
			_reach = ReachCache.reachable_around_for(merc, state, _raw_goal, true)
			var _alt: Vector3i = PathHelper.nearest_passable_to(_raw_goal, field, _mover, _excl,
				_reach, old_pos, PathTargeter.JUMP_COST_OFFSET - 1)
			if _alt != goal:
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("MOVE GOAL ADJUST: (%d,%d)->(%d,%d) reason=blocked" % [
						goal.x, goal.y, _alt.x, _alt.y])
				goal = _alt
				state.move_goals[merc] = goal
			else:
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("MOVE BLOCKED: %s goal=(%d,%d) no alt" % [merc.merc_name, goal.x, goal.y])
				return {"goal": goal, "raw_goal": _raw_goal, "reach": _reach, "abort": true}
		else:
			MoveBlocks._blocked_path_goals.erase(goal)
	return {"goal": goal, "raw_goal": _raw_goal, "reach": _reach, "abort": false}


#Picks the cell the Move heads for; false when the Move ends here, with ctx.move_lines as its result.
static func _move_goal(ctx: MovementExecutor.WalkContext, flank_ally: Battler, stop_dist_override: int,
		enemies: Array[Battler], goal_cell: Vector3i) -> bool:
	var merc := ctx.merc
	var state := ctx.state
	var action_name := ctx.action_name
	var move_target := ctx.move_target
	var old_pos := state.pos3(merc)
	ctx.old_pos = old_pos
	ctx.drag_from = old_pos
	#Routing may cross a shut door this mover can open, a locked one it can pick or unlock, and water is priced per mover.
	MoverRouting.set_mover_doors(merc, state)
	state.pending_interact.erase(merc)
	#The executor must plan with the same capabilities the targeter scored with.
	var flying := merc.is_flying()
	ctx.flying = flying
	#Paces above the surface of the mover's own cell; always 0 for a walker.
	var altitude := state.get_height(merc)
	ctx.altitude = altitude
	ctx.known_enemies = merc.last_known_enemy_positions.duplicate()
	var goal := goal_cell
	if goal == PathTargeter.NO_CELL:
		goal = compute_move_position(merc, move_target, action_name, state, flank_ally, stop_dist_override, enemies)
	if goal == PathTargeter.NO_CELL:
		MoveBlocks._mark_blocked(merc, move_target, state)
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("MOVE BLOCKED: %s no reachable cell near %s" % [merc.merc_name, move_target.merc_name])
		return false
	ctx.goal = goal
	if goal == old_pos:
		var skip_field := state.battlefield
		var skip_size := merc.unit_size()
		#A flyer that is already in place may still pay pace to rise within reach of its target or to see it.
		var skip_want := -1
		var skip_blind := false
		if flying and skip_field != null and move_target != null:
			skip_want = FlyAltitude.reach_goal(merc, state, skip_field, old_pos, altitude, move_target)
			skip_blind = not (LineOfSight.check_from(state, old_pos, altitude, skip_size, move_target)["visible"] as bool)
		if skip_want >= 0 or skip_blind:
			var skip_h := state.get_height(merc)
			var skip_budget := state.get_pace_pool(merc)
			var skip_found := _skip_altitude(merc, state, old_pos, skip_h, skip_budget, move_target, skip_want)
			if (skip_found < 0 or skip_found < skip_want) \
					and state.can_afford(merc, state.get_cost(merc, action_name, _CONFIG.move_base_ap)):
				var bought := _skip_altitude(merc, state, old_pos, skip_h,
					skip_budget + PaceBudget.pace_per_move(merc), move_target, skip_want)
				if bought >= 0 and bought != skip_found:
					PaceBudget.buy_move(merc, state, action_name)
					skip_budget = state.get_pace_pool(merc)
					skip_found = bought
			if skip_found >= 0:
				var skip_abs := state.absolute_height(merc)
				state.set_height(merc, skip_found)
				state.set_pace_pool(merc, maxi(0, skip_budget - absi(skip_found - skip_h)))
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("ALTITUDE: %s h%d -> h%d reason=%s" % [
						merc.merc_name, skip_abs, state.absolute_height(merc), "reach" if skip_want >= 0 else "los"])
					EncounterLogger.log_verbose("MOVE ALTITUDE: %s at (%d,%d) h%d -> h%d pool=%d" % [
						merc.merc_name, old_pos.x, old_pos.y, skip_abs, state.absolute_height(merc),
						state.get_pace_pool(merc)])
				ctx.move_lines.append("  %s changes altitude ([color=orange]h%d -> h%d[/color])" % [
					BattleState.colored_name(merc, state), skip_abs, state.absolute_height(merc)])
				return false
		#A melee-only walker whose best cell is its own cannot reach a target standing above melee reach.
		if goal_cell == PathTargeter.NO_CELL and not flying and MoveBlocks._melee_only(merc) \
				and not state.get_allies(merc).has(move_target):
			var up_reach := WeaponArmorPerkLibrary.melee_reach(merc)
			var up_dz := state.absolute_height(move_target) - state.absolute_height(merc)
			if up_dz > up_reach:
				MoveBlocks._mark_unreachable(merc, move_target, state, up_reach, state.distance_to(merc, move_target))
				return false
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("MOVE SKIP: %s already at goal (%d,%d)" % [merc.merc_name, goal.x, goal.y])
		return false
	ctx.new_pos = goal
	return true


#Height a flyer staying on pos takes with budget paces: toward reach when want >= 0, else to open line of sight.
static func _skip_altitude(merc: Battler, state: BattleState, pos: Vector3i, cur_h: int, budget: int,
		target: Battler, want: int) -> int:
	if want >= 0:
		return FlyAltitude._reach_altitude(merc, state, state.battlefield, pos, cur_h, budget, target)
	return FlyAltitude._los_altitude(merc, state, state.battlefield, pos, cur_h, budget, target)
