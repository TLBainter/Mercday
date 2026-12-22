class_name MovePathSelect

#Picks the path a Move walks and keeps each mover's route for the turn.

static var _turn_path_cache: Dictionary = {}


#The route this merc is following this turn, from the cell it now stands on onward.
static func turn_path(merc: Battler) -> Array[Vector3i]:
	var entry: Variant = _turn_path_cache.get(merc)
	if entry == null:
		return [] as Array[Vector3i]
	var full: Array[Vector3i] = (entry as Dictionary).get("path", []) as Array[Vector3i]
	var idx: int = (entry as Dictionary).get("idx", 0)
	var rest: Array[Vector3i] = []
	for i: int in range(idx, full.size()):
		rest.append(full[i])
	return rest


static func forget_turn_path(merc: Battler) -> void:
	_turn_path_cache.erase(merc)


#Path the walk follows and the index it starts from; blocked is true when no step is possible.
static func _select_path(merc: Battler, state: BattleState, field: BattlefieldArea,
		move_target: Battler, old_pos: Vector3i, goal: Vector3i, raw_goal: Vector3i,
		reach: Dictionary, seeking: bool, ally_passable: Dictionary, fall_tolerance: float,
		flying: bool, can_climb: bool, jump_stat: int, move_size: int, altitude: int,
		known_enemies: Dictionary) -> Dictionary:
	var blocked := false
	var path: Array[Vector3i] = []
	var path_start_idx := 0
	if not seeking:
		var _cached_tp: Variant = _turn_path_cache.get(merc)
		if _cached_tp != null:
			var _ctp := _cached_tp as Dictionary
			if (_ctp.get("goal") as Vector3i) == goal:
				var _cpath: Array[Vector3i] = _ctp.get("path", []) as Array[Vector3i]
				var _cidx: int = _ctp.get("idx", 0)
				for _cj in range(_cidx, _cpath.size()):
					if _cpath[_cj] == old_pos:
						path = _cpath
						path_start_idx = _cj
						break
				#A route walked to its last cell has no step left; a fresh path is planned instead.
				if not path.is_empty() and path_start_idx >= path.size() - 1:
					path = []
					path_start_idx = 0
					_turn_path_cache.erase(merc)
	if path.is_empty():
		var _flank_blocked := PathTargeter.flanked_cells(old_pos, goal, field, known_enemies)
		#The flood's own walk path serves unless it crosses a flanked cell; A* stays for the blocked and empty cases.
		var _flood_path := ReachCache.walk_path_for(merc, state, old_pos, goal)
		if not _flank_blocked.is_empty():
			var _crosses := _flood_path.is_empty()
			for _fc: Vector3i in _flood_path:
				if _flank_blocked.has(_fc):
					_crosses = true
					break
			if _crosses:
				path = Pathfinder.find_path(old_pos, goal, field, ally_passable, fall_tolerance, flying, can_climb, move_size, altitude, _flank_blocked)
			else:
				path = _flood_path
		if path.is_empty():
			path = _flood_path
		if path.is_empty():
			path = Pathfinder.find_path(old_pos, goal, field, ally_passable, fall_tolerance, flying, can_climb, move_size, altitude)
		if path.is_empty():
			if seeking:
				var seek_path := PathHelper.find_path_toward(old_pos, goal, field, ally_passable, fall_tolerance, flying, can_climb, jump_stat, move_size, altitude)
				if not seek_path.is_empty():
					path = seek_path
					if EncounterLogger.is_active():
						EncounterLogger.log_verbose("SEEK MOVE: partial path (%d,%d)->(%d,%d) advancing to (%d,%d)" % [
							old_pos.x, old_pos.y, goal.x, goal.y,
							seek_path[-1].x, seek_path[-1].y])
				else:
					blocked = true
					MoveBlocks._blocked_path_goals[goal] = state.round_number
					if EncounterLogger.is_active():
						EncounterLogger.log_verbose("SEEK MOVE BLOCKED: no reachable cell toward (%d,%d)" % [goal.x, goal.y])
			else:
				var toward_path := PathHelper.find_path_toward(old_pos, goal, field, ally_passable, fall_tolerance, flying, can_climb, jump_stat, move_size, altitude)
				if not toward_path.is_empty():
					path = toward_path
					if EncounterLogger.is_active():
						EncounterLogger.log_verbose("MOVE PARTIAL: no exact path (%d,%d)->(%d,%d), advancing to (%d,%d) reason=%s" % [
							old_pos.x, old_pos.y, goal.x, goal.y,
							toward_path[-1].x, toward_path[-1].y,
							MoveDiagnostics.partial_reason(goal, reach)])
				else:
					var _alt_path: Array[Vector3i] = []
					var _alt_best_dist := 999999
					for _ag: Vector3i in MoveBlocks._ring8(raw_goal, field):
						if MoveBlocks._blocked_path_goals.has(_ag) and (MoveBlocks._blocked_path_goals[_ag] as int) >= state.round_number:
							continue
						var _ap: Array[Vector3i] = PathHelper.find_path_toward(old_pos, _ag, field, ally_passable, fall_tolerance, flying, can_climb, jump_stat, move_size, altitude)
						if not _ap.is_empty():
							var _ad_dist := maxi(abs(_ap[-1].x - raw_goal.x), abs(_ap[-1].y - raw_goal.y))
							if _ad_dist < _alt_best_dist:
								_alt_best_dist = _ad_dist
								_alt_path = _ap
					if not _alt_path.is_empty():
						path = _alt_path
						if EncounterLogger.is_active():
							EncounterLogger.log_verbose("MOVE REROUTED: (%d,%d)->(%d,%d) blocked, advancing via (%d,%d)" % [
								old_pos.x, old_pos.y, goal.x, goal.y, _alt_path[-1].x, _alt_path[-1].y])
					else:
						blocked = true
						var _static_path := PathHelper.find_path_toward(
							old_pos, raw_goal, field, state.nav_passable_3d(),
							fall_tolerance, flying, can_climb, jump_stat, move_size, altitude)
						MoveBlocks._blocked_path_goals[goal] = state.round_number + (1000 if _static_path.is_empty() else 0)
						if _static_path.is_empty():
							MoveBlocks._mark_blocked(merc, move_target, state)
						if EncounterLogger.is_active():
							EncounterLogger.log_verbose("MOVE BLOCKED: no path (%d,%d)->(%d,%d)" % [
								old_pos.x, old_pos.y, goal.x, goal.y])
		if not path.is_empty() and goal.z != old_pos.z and EncounterLogger.is_active():
			EncounterLogger.log_verbose("MOVE ROUTE: %s len=%d door_pen=%d %s" % [
				merc.merc_name, path.size(), MoverRouting.door_pace_penalty, MoveDiagnostics.route_summary(path, field)])
		if not path.is_empty() and not seeking:
			_turn_path_cache[merc] = {"goal": goal, "path": path, "idx": 0}
	return {"path": path, "start_idx": path_start_idx, "blocked": blocked}


#Settles the goal against the mover's reach and picks its path; false when the Move aborts.
static func _move_plan(ctx: MovementExecutor.WalkContext) -> bool:
	var merc := ctx.merc
	var state := ctx.state
	var field := ctx.field
	var fall_tolerance := merc.fall_tolerance()
	ctx.fall_tolerance = fall_tolerance
	var jump_stat: int = int(merc.stats.get("jump", 0))
	var move_size: int = int(merc.stats.get("size", 1))
	var rg: Dictionary = MoveGoal._resolve_goal(merc, state, field, ctx.goal, ctx.old_pos, fall_tolerance,
		ctx.can_climb, move_size, ctx.flying, ctx.altitude)
	if rg["abort"] as bool:
		return false
	ctx.goal = rg["goal"] as Vector3i
	var raw_goal: Vector3i = rg["raw_goal"] as Vector3i
	var reach: Dictionary = rg["reach"] as Dictionary
	var ally_passable: Dictionary = state.ally_passable_3d(merc)
	ctx.ally_passable = ally_passable
	var sp: Dictionary = _select_path(merc, state, field, ctx.move_target, ctx.old_pos, ctx.goal, raw_goal,
		reach, ctx.seeking, ally_passable, fall_tolerance, ctx.flying, ctx.can_climb, jump_stat, move_size,
		ctx.altitude, ctx.known_enemies)
	ctx.path = sp["path"] as Array[Vector3i]
	ctx.path_start_idx = sp["start_idx"] as int
	if sp["blocked"] as bool:
		ctx.new_pos = ctx.old_pos
	return true
